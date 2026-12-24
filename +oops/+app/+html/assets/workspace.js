/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Mount the OOPS shell, connect the MATLAB bridge, and initialize the pane state.
function setup(component) {
    createWorkspaceDialogs(component);

    // Resolve fixed elements in the OOPS document by their HTML IDs.
    const byID = id => document.getElementById(id);

    // Send one named command or request through the uihtml bridge to the MATLAB controller.
    const send = (name, data = null) => component.sendEventToMATLAB(name, data);

    // Use the same output callbacks for main-view image and plot hosts.
    // Callbacks that forward graphic copy and export requests through the MATLAB bridge.
    const output = {
        onOutput: request=>send("graphicOutput",request),
        onOutputError: error=>send("workspaceError",error.message)
    };

    // A single MATLAB element may arrive as a scalar, so normalize list payloads before iterating.
    const list = value => Array.isArray(value) ? value : value ? [value] : [];

    // A scalar MATLAB measurement must still be a one-element Plotly vector.
    const plotVector = value => Array.isArray(value) ? value : value === undefined ? [] : [value];

    // The viewport overlays contain SVG elements created in this namespace.
    const svgNS = "http://www.w3.org/2000/svg";

    // Find the grid that owns the reusable image and plot pane elements.
    const viewRoot = document.querySelector(".views");

    // Keep one state record per layout slot. Hidden panes can be reused by a later layout.
    const panes = [];

    // These source IDs mount a Plotly host instead of an image viewport.
    const plotSources = new Set(["IntensityFit","MidlineScan","Scatterplot","Swarmplot","PolarHistogram"]);

    // Project measurement plots have their own refresh revision and do not depend on the current
    // image.
    const measurementSources = new Set(["Scatterplot","Swarmplot","PolarHistogram"]);

    // Map the source IDs used by the panes to the MATLAB settings domain names.
    // Settings domain names keyed by the corresponding viewport source ID.
    const plotDomains = {Scatterplot:"ScatterPlot",Swarmplot:"SwarmPlot",PolarHistogram:"PolarHistogram",
        IntensityFit:"ObjectIntensityProfile",MidlineScan:"ObjectMidlineScan"};
    // Cache orientation SVG paths by image, settings, and geometry key.
    const orientationFields = new Map();

    // Store the latest MATLAB snapshot, overlay payloads, hovered pane, and key for the
    // outstanding boundary request.
    let model, imageLayers, cropLayers, hoveredPane, requestedBoundaryGeometry;

    // Index the object tree rows by stable ID so viewport selection updates can check individual
    // rows.
    // Object tree rows indexed by stable object ID for updating active and checked state.
    const objectRows = new Map();

    // The controller uses this flag to retain a corrected stack only during object inspection.
    let showingObjectViews = false;

    // The controller caches auxiliary planes only while a Channels source is visible.
    let showingChannels = false;

    // Track the active slot, visible slots, request counter, linked-zoom flag, and initial layout
    // preset.
    let active = 1, visible = [], serial = 0, linked = true, presetName = "Mask";
    const imageDisplay = createOopsDisplayPanel(byID("display-editors"),send,previewLimits,finishLimits);
    const segmentation = createSegmentationPanel(byID("segmentation-editors"),send,edit=>{
        for (const pane of panes) {
            if (pane.source === "Mask" && pane.frame?.LinkKey === model?.ImageID &&
                pane.frameKey === planeKey(pane)) request(pane,{segmentation:edit});
        }
    },()=>{
        for (const pane of panes) if (pane.source === "Mask") request(pane,undefined,true);
    });
    const workspaceSettings = createWorkspaceSettings(document.querySelectorAll("[data-settings-domain]"),send);
    const treeEditor = createTreeEditor(send);
    const treeActions = createTreeActions(send,()=>model,(row)=>row.querySelector(".tree-edit")?.click());
    component.addEventListener("treeEdited",event=>treeEditor.result(event.Data));
    const creation = createTreeCreationHandler(kind=>{
        const tree = byID({group:"groups",label:"labels",channel:"channels"}[kind]);

        if (!tree) return null;
        shell.sidebars.left.activate(tree.closest("aside").id);
        tree.closest("details").open = true;
        return tree;
    });
    component.addEventListener("treeCreated",event=>creation.created(event.Data));

    for (const [id,kind] of [["groups","group"],["images","image"],["objects","object"],["labels","label"],["channels","channel"]]) {
        treeActions.bind(byID(id),kind);
    }
    const consoleView = createLogConsole(byID("log"), document.querySelector(".log-entries"));

    for (let number = 1; number <= 6; number++) {
        // Clone the reusable pane markup once per slot, before choosing its contents.
        const node = byID("pane-template").content.firstElementChild.cloneNode(true);
        viewRoot.append(node);

        // Track C/Z/T, the desired and outstanding render jobs, and the frame last mounted in this
        // slot.
        const pane = { number, node, source: "", indices: [1,1,1], composite: false, latest: null, inFlight: null, queued: null, frame: null,
            layers: { orientation: false, boundaries: false, midline: false },
            boundaryKey:"", boundaryStyleKey:"", cropBoundaryKey:"", maskKey:"", layerKey:"", orientationKey:"", completedKey:"",
            limitsRevision:0, plotRevision:0, scopeRevision:0, selectionAvailable:false };
        pane.select = node.querySelector("select");
        pane.dropdown = createHTMLDropdown(pane.select,"Pane content");
        pane.image = node.querySelector(".image-host");
        pane.plot = node.querySelector(".plot-view");
        pane.message = node.querySelector(".pane-message");
        pane.mountImage = ()=>{
            if (pane.viewport) return pane.viewport;
            pane.viewport = createImageViewport(pane.image, (indices,{composite}) => {
                pane.indices = indices;
                pane.composite = composite;
                request(pane);
            }, pixel => send("pixel", { pane: number, ...pixel }), action => {
                if (action === "activate" || pane.settingDecorationDefaults) return;
                activate(number);

                if (action === "properties" || action === "metadata") send("inspect", { pane: number, action });

                if (action === "color" || action === "lut") {
                    shell.sidebars.left.activate("display-panel");
                    imageDisplay.mode(pane.source,action);
                }
            }, {
                ...output,
                hiddenContextActions:["draw","adjustImage"],
                getChannelDisplayMode:()=>imageDisplay.modeFor(pane.source),
                onAdjustImage:(_,dismiss)=>{
                    const frame = pane.frame;
                    const isCurrent = ()=>pane.frame === frame && pane.frameKey === planeKey(pane);
                    return imageDisplay.openAdjustment(frame.DisplayDomain,frame.DisplayChannel,dismiss,
                        (limits,lut)=>{
                            if (!isCurrent()) return;
                            pane.viewport.setScalarDisplay({limits:limits ?? frame.ScalarLimits,
                                lut:limits ? lut : frame.ScalarLUT});
                        },isCurrent);
                },
                onViewChange: view => linkViews(pane,view),
                onBoundaryStateChange: ({activeID,selectedIDs}) => {
                    if (!pane.selectionAvailable || !pane.frame || pane.frame.LinkKey !== model?.ImageID) return;
                    send("boundaryState",{image:model.ImageID,active:activeID || "",selected:selectedIDs});
                }
            });

            for (const group of ["selection","drawing"]) pane.viewport.setToolGroupVisible(group,false);
            pane.viewport.setToolGroupVisible("adjustImage",false);
            pane.viewport.setMaskVisible(false);
            setupTools(pane);
            pane.viewport.setContextActions(()=>[{
                label:"Delete selected objects…",section:"Overlays",
                visible:pane.selectionAvailable,
                enabled:pane.viewport.roi.getBoundaryState().selectedIDs.length > 0,
                run:({file})=>send("deleteViewportObjects",{
                    image:file,ids:pane.viewport.roi.getBoundaryState().selectedIDs
                })
            }]);
            return pane.viewport;
        };
        pane.mountPlot = ()=>pane.host ??= createPlotHost(pane.plot, { ...output, hiddenContextActions:["zoom","pan"], onEvent: (name,event) => {
            if (name !== "click") return;
            const id = event?.points?.[0]?.customdata;

            if (typeof id === "string" && id) send("plotObject",id);
        } });

        // Bind after Plotly mounts its event emitter, before it handles the first press.
        function connectPlotReset() {
            // Find the mounted Plotly graph before attaching its double-click event. The host may
            // still be waiting for the first plot reply.
            const graph = pane.plot.querySelector(".js-plotly-plot");

            if (typeof graph?.on !== "function") return;
            pane.plot.removeEventListener("mousedown",connectPlotReset,true);
            graph.on("plotly_doubleclick",()=>{
                if (pane.source !== "PolarHistogram") pane.host.resetView();
            });
        }
        pane.plot.addEventListener("mousedown",connectPlotReset,true);
        node.addEventListener("pointerenter",()=>{ hoveredPane = pane; });
        node.addEventListener("pointerleave",()=>{ if (hoveredPane === pane) hoveredPane = undefined; });
        node.addEventListener("pointerdown", () => activate(number), true);
        pane.select.addEventListener("change", () => {
            pane.source = pane.select.value;
            pane.indices = [1,1,1];
            pane.composite = false;
            pane.viewport?.setCompositeAvailable(false);
            pane.frame = null;

            if (!pane.source) clearPane(pane);
            activate(number);
            syncVisibleSources();
            syncContentChoices();
            syncPresetMenu();
            request(pane);
        });
        panes.push(pane);
    }

    document.addEventListener("keydown",event => {
        if (document.querySelector("dialog[open]") ||
            event.altKey || event.ctrlKey || event.metaKey || event.shiftKey || event.repeat ||
            !/^[a-z0-9]$/i.test(event.key) ||
            event.target.closest("input,select,textarea,.panel,.menu-bar,[contenteditable=true],[role=combobox]")) return;
        const pane = hoveredPane || panes.find(entry=>entry.image.contains(document.activeElement));

        if (!pane?.selectionAvailable || pane.frame?.LinkKey !== model?.ImageID ||
            !visible.includes(pane.number)) return;
        const key = event.key.toLowerCase();

        if (!list(model.Labels).some(label=>label.Hotkey === key)) return;
        event.preventDefault();
        send("labelHotkey",{key,image:model.ImageID});
    });

    for (const button of document.querySelectorAll("[data-rail-icon]")) {
        const slot = document.createElement("span");
        slot.className = "rail-icon";
        setHTMLIcon(slot,button.dataset.railIcon);
        button.append(slot);
    }

    const layouts = htmlShellLayouts().filter(entry => Math.max(...entry.tiles.flat()) <= panes.length);

    const shell = createAppShell(document.body,panes.map(p => p.node),{ layouts,
        menuBar: {menus: workspaceMenus(), onCommand: runCommand, label:"OOPS menu"},
        onLayoutChange: state => {
            const previous = visible;
            visible = state.visible;

            for (const pane of panes) {
                if (!visible.includes(pane.number)) {
                    pane.compositeSamples = null;
                    pane.compositePreview = null;
                }
            }
            const existing = new Set(visible.filter(id => previous.includes(id)).map(id => panes[id-1].source));

            for (const id of state.revealed) {
                const pane = panes[id-1];

                if (pane.source && existing.has(pane.source)) clearPane(pane);
                else existing.add(pane.source);
            }
            if (!visible.includes(active)) active = visible[0];
            activate(active);
            syncVisibleSources();

            for (const pane of panes) if (visible.includes(pane.number)) request(pane);
            syncContentChoices();
            queueMicrotask(syncPresetMenu);
        }
    });

    // Mark one pane as active for focus and linked viewport interactions.
    function activate(number) {
        active = number;

        for (const entry of panes) entry.node.dataset.active = String(entry.number === number);

    }

    // Assign the preset layout and source IDs to its visible pane slots.
    function applyPreset(name) {
        // Resolve the named preset to its layout and ordered pane sources.
        const preset = list(model.Presets).find(p => p.Name === name);

        if (!preset) return;
        presetName = name;

        for (const pane of panes) {
            // Map the one-based layout slot number to its zero-based source-array index.
            const source = list(preset.Sources)[pane.number-1];

            if (!source || source === pane.source) continue;
            pane.source = source;
            pane.select.value = pane.source;
            pane.dropdown.refresh();
            pane.indices = [1,1,1];
            pane.composite = false;
            pane.viewport?.setCompositeAvailable(false);
            pane.frame = null;
        }
        if (shell.layout === preset.Layout) {
            activate(active);
            syncVisibleSources();

            for (const pane of panes) request(pane);
        } else shell.setLayout(preset.Layout);
        syncContentChoices();
        syncPresetMenu();
    }

    // Release the current frame and overlay state when a pane changes purpose.
    function clearPane(pane) {
        pane.source = "";
        pane.composite = false;
        pane.viewport?.setCompositeAvailable(false);
        pane.select.value = "";
        pane.latest = null;
        pane.queued = null;
        pane.completedKey = "";
        pane.frame = null;
        pane.compositeSamples = null;
        pane.compositePreview = null;
        pane.image.hidden = false;
        pane.plot.hidden = true;
        pane.host?.setSource("",undefined);
        clearRegions(pane);
        pane.viewport?.showImage({message:"Choose pane content"});
        updateTools(pane);
    }

    // Update source dropdowns to match the layout and the active project.
    function syncContentChoices() {
        const occupied = visible.map(id => panes[id-1].source).filter(Boolean);

        for (const pane of panes) {
            for (const option of pane.select.options) {
                option.disabled = option.value !== "" && option.value !== pane.source && occupied.includes(option.value);
            }
            pane.dropdown.refresh();
        }
    }

    // Check a preset only while its layout and sources match the current panes.
    function syncPresetMenu() {
        if (!model) return;

        for (const preset of list(model.Presets)) {
            const sources = list(preset.Sources);
            shell.menuBar.setItem("preset:"+preset.Name,{
                checked:shell.layout === preset.Layout && sources.every((source,i) => panes[i].source === source)
            });
        }
    }

    // Identify content that depends on the active object rather than the whole image.
    function objectPane(pane) {
        return pane.source.startsWith("Crop") || ["IntensityFit","MidlineScan"].includes(pane.source);
    }

    // Tell MATLAB whether visible panes need object stacks or auxiliary planes.
    function syncVisibleSources() {
        const shown = Boolean(model?.HasProject && visible.some(id => objectPane(panes[id-1])));

        if (shown !== showingObjectViews) {
            showingObjectViews = shown;
            send("objectViews",shown);
        }
        const channels = Boolean(model?.HasProject && visible.some(id => panes[id-1].source === "Channels"));

        if (channels !== showingChannels) {
            showingChannels = channels;

            if (!channels) {
                for (const pane of panes.filter(pane=>pane.source === "Channels")) {
                    pane.completedKey = "";
                }
            }
            send("channelView",channels);
        }
    }

    // Read the model revision that invalidates this pane’s current content.
    function sourceRevision(pane) {
        return measurementSources.has(pane.source) ? model?.MeasurementRevision : model?.Revision;
    }

    // Combine source identity, indices, and revisions into one comparable render key.
    function planeKey(pane) {
        return JSON.stringify([sourceRevision(pane),objectPane(pane) ? model?.ObjectRevision : 0,
            pane.source,pane.indices,pane.composite,pane.limitsRevision,
            plotSources.has(pane.source) ? pane.plotRevision : 0,
            measurementSources.has(pane.source) ? pane.scopeRevision : 0]);
    }

    // Queue a committed frame or a transient preview for a pane.
    function request(pane,preview,force=false,fullComposite=false) {
        if (!model?.HasProject || !visible.includes(pane.number) || !pane.source) return;

        // Use the current pane state as the identity of the requested frame.
        const key = planeKey(pane);

        if (pane.compositeSamples && pane.compositeSamples.key !== compositeSampleKey(pane)) pane.compositeSamples = null;

        if (pane.compositePreview && pane.compositePreview.key !== key) pane.compositePreview = null;

        // Frame identity including temporary limits and the full-resolution request flag.
        const signature = preview || fullComposite ? JSON.stringify([key,preview,fullComposite]) : key;

        if (preview && pane.latest?.signature === signature) return;

        if (!preview && !force && ((!fullComposite && pane.completedKey === key && !pane.latest?.job.live) ||
            (pane.completedKey === key && pane.latest?.signature === signature) ||
            pane.queued?.signature === signature ||
            (pane.inFlight?.signature === signature && pane.latest === pane.inFlight))) return;
        // A single slot retains the newest request while MATLAB renders the last one.
        // Capture the measurements, image, object, and display revisions at dispatch time. Include
        // a scalar token only when MATLAB can reuse the plane already mounted in the browser.
        const job = {pane:pane.number,request:++serial,source:pane.source,
            indices:pane.indices.slice(),composite:pane.composite,revision:sourceRevision(pane),
            objectRevision:model.ObjectRevision,plotRevision:pane.plotRevision,
            scalarToken:pane.frame?.ScalarLimits && pane.frame.LinkKey === model.ImageID ? pane.frame.Token : 0,
            live:Boolean(preview),fullComposite,...preview};
        pane.latest = {key,signature,job};
        pane.queued = pane.latest;
        dispatch(pane);
    }

    // Send the latest queued job when no other job is in flight for the pane.
    function dispatch(pane) {
        if (pane.inFlight || !pane.queued) return;

        // Take the queued job and clear the slot so newer user input can replace it while MATLAB
        // is busy.
        const pending = pane.queued;
        pane.queued = null;

        if (pending.key !== planeKey(pane) || !visible.includes(pane.number)) return;
        pane.inFlight = pending;
        send("render",pending.job);
    }

    // Check whether an edit affects the visible frame and its current channel.
    function matchingDisplay(pane,domain,channel) {
        if (!pane.frame || pane.frame.LinkKey !== model.ImageID || pane.frameKey !== planeKey(pane)) return false;

        if (pane.composite) return pane.source === "Channels" && usesDisplayLimits(pane,domain,channel);
        return (pane.frame.DisplayDomain === domain && pane.frame.DisplayChannel === channel) ||
            (["IntensityWeightedOrder","IntensityWeightedAzimuth","AzimuthOrderIntensityHSV"].includes(pane.source) &&
                usesDisplayLimits(pane,domain,channel));
    }

    // Copy composite parameters and replace the affected channel or domain limits.
    function compositeLimits(pane,parameters,domain,channel,limits) {
        if (pane.source === "Channels") {
            return {...parameters,Channels:parameters.Channels.map(entry =>
                entry.ID === channel ? {...entry,Limits:limits} : entry)};
        }

        // Parameter name for the limits consumed by this composite renderer.
        const field = domain === "Order" ? "OrderLimits" : "IntensityLimits";
        return {...parameters,[field]:limits};
    }

    // Identify sources that blend several scalar planes in the browser.
    function usesCompositePreview(pane) {
        return pane.source === "Channels" ? pane.composite :
            ["IntensityWeightedOrder","IntensityWeightedAzimuth","AzimuthOrderIntensityHSV"].includes(pane.source);
    }

    // Identify source samples independently of their current display limits.
    function compositeSampleKey(pane) {
        return JSON.stringify([model.ImageID,sourceRevision(pane),pane.source,pane.indices,pane.composite,
            objectPane(pane) ? model.ObjectRevision : 0]);
    }

    // Construct the common title, calibration, and source-size fields for every render path.
    function viewportFrameMetadata(pane,data) {
        // Both the fast preview and the assembled frame use the same header.
        // Text shown in the viewport header for the selected channel and excitation angle.
        let channel = "";

        if (pane.source === "Channels") {
            channel = String(data.Channel || "");
        } else if (data.DisplayDomain === "Intensity") {
            channel = list(model.Channels).find(item=>String(item.ID) === data.DisplayChannel)?.Name ||
                (pane.source === "Input" ? String(data.Channel || "") : "");
        }
        channel = [channel,String(data.ExcitationPolarization || "")].filter(Boolean).join(" · ");
        return {sourceSize:data.SourceSize,token:data.Token,file:data.ViewportKey,
            dimensions:data.Counts,indices:data.Indices,channel,type:String(data.BitDepth || ""),
            calibration:data.Calibration,integer:Boolean(data.Integer),composite:Boolean(data.Composite),
            colorbar:data.Colorbar};
    }

    // Set scale and indicator defaults when the viewport first mounts or switches crop mode.
    function applyViewportDecorationDefaults(pane) {
        // Whether the source shows an object crop. Crop panes start with their indicator hidden.
        const crop = pane.source.startsWith("Crop");
        const previous = pane.decorationCrop;

        if (previous === crop) return;
        pane.decorationCrop = crop;
        pane.settingDecorationDefaults = true;

        try {
            if (previous === undefined) pane.viewport.setDecoration("scale",true);
            pane.viewport.setDecoration("indicator",!crop);
        } finally {
            pane.settingDecorationDefaults = false;
        }
    }

    // Initialize a row-by-row transfer for the current full-resolution source.
    function prefetchComposite(pane) {
        if (!pane.frame?.ScalarPreview && !pane.frame?.RasterPreview && !pane.frame?.CompositeParameters) return;

        // Identify samples by source and plane rather than display limits so contrast changes can
        // reuse the transfer.
        const key = compositeSampleKey(pane);

        if (pane.compositeSamples?.key === key) {
            if (pane.frame.ScalarPreview && pane.compositeSamples.complete) mountPrefetchedScalar(pane,pane.compositeSamples);
            return;
        }

        // Start at MATLAB row one. Store blocks by plane name and retain the render parameters
        // separately.
        const cache = {key,row:1,planes:{},parameters:pane.frame.CompositeParameters,complete:false};
        pane.compositeSamples = cache;
        scheduleCompositeBlock(pane,cache,300);
    }

    // Wait for foreground pane requests before asking MATLAB for another block.
    function scheduleCompositeBlock(pane,cache,delay=8) {
        setTimeout(()=>{
            if (pane.compositeSamples !== cache || cache.key !== compositeSampleKey(pane) ||
                !visible.includes(pane.number)) return;
            if (panes.some(entry=>entry.inFlight || entry.queued)) {
                scheduleCompositeBlock(pane,cache);
                return;
            }
            send("compositePrefetch",{pane:pane.number,key:cache.key,row:cache.row,
                image:model.ImageID,revision:sourceRevision(pane),
                source:pane.source,indices:pane.indices,objectRevision:model.ObjectRevision});
        },delay);
    }

    component.addEventListener("compositePrefetch",event=>{
        // Read the serialized MATLAB payload before applying the matching state or render update.
        const data = event.Data;

        // Convert the MATLAB pane number to the browser’s zero-based array index.
        const pane = panes[data.Pane-1];

        // Find the plane transfer associated with the reply. A missing or different key means
        // navigation has superseded it.
        const cache = pane?.compositeSamples;

        if (!cache || cache.key !== String(data.Key) || cache.key !== compositeSampleKey(pane) ||
            !visible.includes(pane.number) || cache.row !== data.Row || !data.Planes) return;
        // Use the returned record names to place decoded blocks in their respective planes.
        const records = data.Planes;

        // All planes in the block share the same width and row count.
        const [width,count] = Object.values(records)[0].sourceSize;

        for (const [name,record] of Object.entries(records)) {
            // Decode this block into its typed array and copy it into the final row-major buffer.
            const block = scalarPlaneSamples(String(record.samples),String(record.sampleType),width*count);
            cache.planes[name] ??= new block.constructor(width*data.Height);
            cache.planes[name].set(block,(cache.row-1)*width);
        }

        // Advance to the first row MATLAB has not sent yet.
        cache.row = data.NextRow;

        if (cache.row <= data.Height) scheduleCompositeBlock(pane,cache);
        else {
            cache.complete = true;

            if (pane.frame?.ScalarPreview) {
                mountPrefetchedScalar(pane,cache);
            } else if (pane.compositePreview) {
                discardCompositeLiveRequests(pane);
                drawCompositePreview(pane);
            } else if (pane.compositeCommitKey !== planeKey(pane) &&
                !pane.inFlight?.job.fullComposite && !pane.queued?.job.fullComposite &&
                !pane.frame?.CompositeFullResolution) {
                settleComposite(pane);
            }
        }
    });

    // Replace the quick raster preview with the assembled scalar plane.
    function mountPrefetchedScalar(pane,cache) {
        const frame = pane.frame;

        // Committed display limits and lookup table attached to the temporary scalar preview.
        const {Limits:limits,LUT:lut} = frame.ScalarPreview;

        // If an active drag still targets this source, install its most recent limits with the
        // assembled plane.
        const live = pane.latest?.key === planeKey(pane) && pane.latest.job.live ? pane.latest.job.limits : null;
        discardCompositeLiveRequests(pane);

        // Viewport status after replacing the preview with the assembled scalar samples.
        const outcome = pane.viewport.showScalarPlane({...viewportFrameMetadata(pane,frame),
            samples:cache.planes.Scalar,limits:live ?? limits,lut:lut?.length ? lut : undefined});
        if (outcome !== "ready") return;
        frame.ScalarLimits = limits;
        frame.ScalarLUT = lut;
        delete frame.ScalarPreview;
        renderLayers(pane);
    }

    // Drop queued MATLAB drag previews once the browser can render the cached planes.
    function discardCompositeLiveRequests(pane) {
        if (pane.queued?.job.live) pane.queued = null;

        if (pane.latest?.job.live) pane.latest = null;
    }

    // Apply the latest temporary limits to an assembled set of browser planes.
    function drawCompositePreview(pane) {
        // Latest drag edit, including the domain, channel ID, limits, and frame key it targets.
        const drag = pane.compositePreview;
        const cache = pane.compositeSamples;

        if (!drag || drag.key !== planeKey(pane) || cache?.key !== compositeSampleKey(pane) ||
            !cache.complete) return;
        showCompositeCanvas(pane,cache,compositeLimits(pane,cache.parameters,drag.domain,drag.channel,drag.limits));
    }

    // Display the full-resolution composite using its committed parameters.
    function settleComposite(pane) {
        const cache = pane.compositeSamples;

        if (!pane.frame || cache?.key !== compositeSampleKey(pane) || !cache.complete) return false;
        discardCompositeLiveRequests(pane);

        if (!showCompositeCanvas(pane,cache,cache.parameters)) return false;
        pane.frame.CompositeFullResolution = true;
        pane.frameKey = pane.completedKey = planeKey(pane);
        return true;
    }

    // Mount named source planes once and reuse them for subsequent style changes.
    function showCompositeCanvas(pane,cache,parameters) {
        parameters ??= {};

        // Mount once, then let the viewport coalesce full-resolution redraws.
        if (pane.viewport.setRenderParameters(parameters,cache.key)) return true;

        // Named plane descriptors for the viewport. Each carries typed samples and a source revision.
        const planes = Object.fromEntries(Object.entries(cache.planes).map(([name,samples])=>[
            name,{key:name,revision:sourceRevision(pane),samples}
        ]));

        // Reuse one RGBA pixel when the viewport asks for a composite hover value.
        const pixel = new Uint8ClampedArray(4);
        const source = pane.source;
        const paint = pane.frame.RasterPreview ? paintOopsRaster : (args,start)=>paintOopsComposite(source,args,start);
        const outcome = pane.viewport.showRenderedPlanes({...viewportFrameMetadata(pane,pane.frame),sourceKey:cache.key,
            planes,parameters,render:paint,
            readPixel:({planes,parameters,index})=>{
                paint({planes,parameters,rgba:pixel},index);
                return `RGB (${pixel[0]}, ${pixel[1]}, ${pixel[2]})`;
            }});
        return outcome === "ready";
    }

    // Route temporary slider limits to the browser renderer or the MATLAB preview path.
    function previewLimits(domain,channel,limits) {
        // The shared MATLABX control calls this at most once every 40 ms.
        for (const pane of panes) {
            if (!matchingDisplay(pane,domain,channel)) continue;

            if (pane.frame.ScalarLimits) pane.viewport.setScalarDisplay({limits});
            else if (usesCompositePreview(pane)) {
                pane.compositePreview = {key:planeKey(pane),domain,channel,limits:limits.slice()};

                if (pane.compositeSamples?.complete && pane.compositeSamples.key === compositeSampleKey(pane)) drawCompositePreview(pane);
                else {
                    prefetchComposite(pane);
                    request(pane,{domain,channel,limits:limits.slice()});
                }
            } else request(pane,{domain,channel,limits:limits.slice()});
        }
    }

    // Clear drag state and restore or commit the full-resolution display.
    function finishLimits(domain,channel,restore) {
        for (const pane of panes) {
            if (!matchingDisplay(pane,domain,channel)) continue;

            if (usesCompositePreview(pane)) {
                if (!pane.compositePreview) continue;
                pane.compositePreview = null;
                discardCompositeLiveRequests(pane);
                pane.compositeCommitKey = restore ? null : planeKey(pane);

                if (restore && !settleComposite(pane)) request(pane,undefined,true,true);
                continue;
            }
            if (pane.queued?.job.live) pane.queued = null;

            if (pane.latest?.job.live) pane.latest = null;

            // The edit reply refreshes changed limits. An unchanged release
            // still needs to restore full resolution after the live preview.
            if (restore) {
                if (pane.frame.ScalarLimits) pane.viewport.setScalarDisplay({limits:pane.frame.ScalarLimits});
                else request(pane,undefined,true);
            }
        }
    }

    // Identify which sources need refreshing when a display domain or channel changes.
    function usesDisplayLimits(pane,domain,channel) {
        const source = pane.source;

        if (domain === "Order") {
            return ["Order","CropOrder","IntensityWeightedOrder","AzimuthOrderIntensityHSV"].includes(source);
        }
        if (domain !== "Intensity") return false;

        if (source === "Channels") {
            if (pane.composite) return channel === model.PrimaryChannelID || list(model.AuxiliaryChannelIDs).includes(channel);
            const component = pane.indices[0];
            const id = component === 1 ? model.PrimaryChannelID : list(model.AuxiliaryChannelIDs)[component-2];
            return id === channel;
        }
        return channel === model.PrimaryChannelID && ["Input","Corrected","AverageIntensity","CropCorrected",
            "IntensityWeightedOrder","IntensityWeightedAzimuth","AzimuthOrderIntensityHSV"].includes(source);
    }

    // Reject replies for hidden panes or older source and request revisions.
    function frameIsCurrent(pane,pending) {
        const latest = pane.latest;

        if (!latest || latest.key !== pending.key || pending.key !== planeKey(pane) ||
            !visible.includes(pane.number) || !model?.HasProject) return false;
        return latest === pending || (pending.job.live && latest.job.live);
    }

    // Copy zoom and pan only between panes with compatible image coordinates.
    function linkViews(source,view) {
        if (!linked || !source.frame || !view) return;

        for (const target of panes) {
            if (target === source || !visible.includes(target.number) ||
                !target.frame || target.frame.LinkKey !== source.frame.LinkKey) continue;
            const sameExtent = source.frame.SourceSize.every((v,i) =>
                v === target.frame.SourceSize[i] && source.frame.Origin[i] === target.frame.Origin[i]);
            if (view.fit && !sameExtent) continue;
            const center = view.center.map((v,i) =>
                (source.frame.Origin[i] + v*source.frame.SourceSize[i] - target.frame.Origin[i]) /
                target.frame.SourceSize[i]);
            if (center.every(v => v >= 0 && v <= 1)) target.viewport.setView({ ...view,center });
        }
    }

    // Create an SVG root for a viewport overlay.
    function makeSVG() { return document.createElementNS(svgNS,"svg"); }
    // Append one SVG path with a fixed screen-space line width.
    function path(svg,d,stroke,width) {
        const row = document.createElementNS(svgNS,"path");
        row.setAttribute("d",d);
        row.setAttribute("fill","none");
        row.setAttribute("stroke",stroke);
        row.setAttribute("stroke-width",width);
        row.setAttribute("vector-effect","non-scaling-stroke");
        svg.append(row);
        return row;
    }

    // Remove the previous source’s overlays and clear their cache keys.
    function clearRegions(pane) {
        pane.boundaryKey = "";
        pane.cropBoundaryKey = "";
        pane.maskKey = "";
        pane.layerKey = "";
        pane.orientationKey = "";

        if (!pane.viewport) return;
        pane.viewport.roi.setBoundaries([]);
        pane.viewport.setMask(null);

        for (const name of ["boundaries","orientation","midline"]) pane.viewport.setLayer(name,null);
    }

    // Install the mask raster only when its dimensions and cache key match the viewport.
    function syncMask(pane,mask) {
        // An empty encoded raster clears the mask instead of requesting a new overlay.
        const png = String(mask?.PNG || "");

        if (png && !pane.frame.SourceSize.every((size,i) => size === mask.Size[i])) return;
        const key = png ? `${pane.frame.ViewportKey}:${mask.Key}` : "";

        if (key === pane.maskKey) return;
        pane.maskKey = key;
        pane.viewport.setMask(png || null).catch(error => {
            if (pane.maskKey !== key) return;
            pane.maskKey = "";
            send("workspaceError",error.message);
        });
    }

    // Return geometry for the active image and current model revision.
    function currentImageLayers() {
        return imageLayers?.ImageID === model?.ImageID && imageLayers?.Revision === model?.GeometryRevision ?
            imageLayers : null;
    }

    // Return crop overlays for the active object and current crop revision.
    function currentCropLayers() {
        return cropLayers?.ImageID === model?.ImageID && cropLayers?.ObjectID === model?.ObjectID &&
            cropLayers?.ObjectRevision === model?.ObjectRevision &&
            cropLayers?.GeometryRevision === model?.GeometryRevision ? cropLayers : null;
    }

    // Update selection and active IDs on the boundary overlay without redrawing geometry.
    function syncBoundaryState(pane) {
        if (!pane.boundaryKey || pane.frame?.LinkKey !== model.ImageID || pane.source.startsWith("Crop")) return;
        const roi = pane.viewport.roi;
        const state = roi.getBoundaryState();
        const selectedIDs = list(model.CheckedObjects);
        const activeID = model.ObjectID || null;

        if (state.activeID !== activeID || state.selectedIDs.length !== selectedIDs.length ||
            selectedIDs.some(id => !state.selectedIDs.includes(id))) {
            roi.setBoundaryState({activeID,selectedIDs});
        }
    }

    // Resolve the object’s outline or bounding box according to the appearance setting.
    function boundaryRings(object,shape) {
        if (shape !== "Box") return object.Rings;
        const [x,y,width,height] = object.Box;
        return [[[x,y],[x+width,y],[x+width,y+height],[x,y+height]]];
    }

    // Convert an RGB triplet to a CSS stroke color.
    function boundaryColor(rgb) {
        return "#" + rgb.map(value=>Math.round(value*255).toString(16).padStart(2,"0")).join("");
    }

    // Apply the selected styles to the boundary collection and its interaction states.
    function updateBoundaryStyle(pane,appearance,styleKey) {
        if (pane.boundaryStyleKey === styleKey) return;

        // ROI style also supplies drawing defaults and retains the viewport's active accent.
        const custom = boundaryColor(appearance.Color);
        pane.viewport.roi.setStyle({
            stroke:custom,width:appearance.LineWidth,fill:0,
            handleSize:6,handleShape:"square",handleColor:"#ffffff",handleBorder:"#000000",
            activateOnSelection:false,useHoverStyle:true,
            selected:{stroke:appearance.SelectedColorMode === "Custom" ?
                boundaryColor(appearance.SelectedColor) : "#00ffff",width:appearance.SelectedLineWidth,fill:0},
            hover:{stroke:appearance.HoverColorMode === "Custom" ?
                boundaryColor(appearance.HoverColor) : "#41efff",width:appearance.HoverLineWidth,fill:0}
        });
        pane.boundaryStyleKey = styleKey;
    }

    // Update viewport overlays for the displayed image or object crop.
    function renderLayers(pane) {
        if (!pane.frame || !model || pane.frame.LinkKey !== model.ImageID) return;
        const image = currentImageLayers();

        if (!image) return;
        const crop = pane.source.startsWith("Crop");
        const layers = crop ? currentCropLayers() : image;

        if (!layers || (crop && pane.frame.ViewportKey !== `${model.ImageID}:crop:${model.ObjectID}`)) return;

        // Crop origin in the parent image. Subtract it to draw the full-image paths in crop-local coordinates.
        const [ox,oy] = pane.frame.Origin;
        const key = crop ? `${pane.frame.ViewportKey}:${layers.Key}:${pane.source}` : "";
        const appearance = model.PlotSettings.ObjectSelection;

        if (pane.layers.boundaries && appearance.BoxType === "Boundary" && !image.HasRings) {
            const signature = image.ImageID+":"+image.Revision;

            if (requestedBoundaryGeometry !== signature) {
                requestedBoundaryGeometry = signature;
                send("boundaryGeometry",{image:image.ImageID,revision:image.Revision});
            }
        }
        const boundaryGeometryReady = appearance.BoxType !== "Boundary" || image.HasRings;
        const styleKey = JSON.stringify(appearance);
        const cropBoundaryKey = crop ? key + ":" + image.BoundaryRevision + ":" + styleKey : "";

        if (crop && pane.layers.boundaries && boundaryGeometryReady && cropBoundaryKey !== pane.cropBoundaryKey) {
            // Object crops show a passive outline for the one active object.
            const boundary = makeSVG();
            boundary.setAttribute("aria-label","Object boundary");
            const object = list(image.Objects).find(item => item.ID === model.ObjectID);
            const rings = object && boundaryRings(object,appearance.BoxType);

            if (rings?.length) {
                const geometry = rings.map(ring => "M" +
                    ring.map(point => point.join(",")).join("L") + "Z").join("");
                const color = appearance.ColorMode === "Label" && object.LabelColor ?
                    object.LabelColor : boundaryColor(appearance.Color);
                path(boundary,geometry,color,appearance.LineWidth)
                    .setAttribute("transform",`translate(${-ox} ${-oy})`);
            }
            pane.viewport.setLayer("boundaries",boundary);
            pane.viewport.setLayerVisible("boundaries",pane.layers.boundaries);
            pane.cropBoundaryKey = cropBoundaryKey;
        }
        if (crop && key !== pane.layerKey) {
            const midline = makeSVG();

            if (layers.MidlinePath) {
                const color = pane.source === "CropMask" ? "#000" : "#fff";
                path(midline,layers.MidlinePath,color,1.5).setAttribute("transform",`translate(${-ox} ${-oy})`);
            }
            pane.viewport.setLayer("midline",midline);
            pane.viewport.setLayerVisible("midline",pane.layers.midline);
        } else if (!crop) {
            const roi = pane.viewport.roi;
            updateBoundaryStyle(pane,appearance,styleKey);

            // Identity of the registered boundary records, keyed by viewport, boundary revision, shape, and color mode.
            const boundaryKey = pane.frame.ViewportKey + ":" + image.BoundaryRevision + ":" +
                appearance.BoxType + ":" + appearance.ColorMode;
            if (pane.layers.boundaries && boundaryGeometryReady && boundaryKey !== pane.boundaryKey) {
                roi.setBoundaries(list(image.Objects).map(object=>({
                    id:object.ID,rings:boundaryRings(object,appearance.BoxType),
                    stroke:appearance.ColorMode === "Label" ? object.LabelColor || undefined : undefined
                })).filter(object=>object.rings?.length));
                roi.setBoundariesVisible(pane.layers.boundaries);
                pane.boundaryKey = boundaryKey;
            }
            syncBoundaryState(pane);
        }

        pane.layerKey = key;
        syncOrientation(pane);
        syncMask(pane,layers.Mask);
        updateTools(pane);
    }

    // Request or reuse the orientation paths for the current image and settings.
    function syncOrientation(pane) {
        if (!pane.layers.orientation || !model?.OrientationAvailable || pane.frame?.LinkKey !== model.ImageID) return;
        const crop = pane.source.startsWith("Crop");

        if (crop && pane.frame.ViewportKey !== `${model.ImageID}:crop:${model.ObjectID}`) return;
        const object = crop ? model.ObjectID : "";
        const key = JSON.stringify([model.ImageID,model.GeometryRevision,model.OrientationRevision,object]);

        // One pending field per active scope. All compatible panes reuse its path data.
        if (!orientationFields.has(key)) {
            orientationFields.set(key,null);
            send("orientationField",{key,image:model.ImageID,geometry:model.GeometryRevision,
                style:model.OrientationRevision,object});
        }

        // SVG path records for the current image or object. Each has a path and stroke color.
        const field = orientationFields.get(key);

        if (pane.orientationKey === key) return;
        pane.viewport.setLayer("orientation",null);

        if (!field) return;
        const layer = makeSVG();
        const [ox,oy] = pane.frame.Origin;

        for (const segment of list(field.Paths)) {
            const stroke = path(layer,String(segment.Path),String(segment.Color),field.Width);
            stroke.setAttribute("stroke-opacity",field.Alpha);
            stroke.setAttribute("transform",`translate(${-ox} ${-oy})`);
        }
        pane.viewport.setLayer("orientation",layer);
        pane.viewport.setLayerVisible("orientation",true);
        pane.orientationKey = key;
    }

    // Install OOPS-owned overlay toggles once for the viewport.
    function setupTools(pane) {
        const definitions = {
            boundaries:["Object boundaries",""],
            orientation:["Orientation field",""],
            midline:["Object midline","M3 17Q8 17 11 11T21 4"]
        };
        pane.tools = {};

        for (const [key,[label,geometry]] of Object.entries(definitions)) {
            const slot = document.createElement("span");
            slot.className = "oops-viewport-icon";

            if (key === "midline") {
                const svg = makeSVG();
                svg.setAttribute("viewBox","0 0 24 24");
                svg.setAttribute("aria-hidden","true");
                path(svg,geometry,"currentColor",1.5);
                slot.append(svg);
            } else setHTMLIcon(slot,key === "boundaries" ? "boundaries" : "orientation");
            const button = pane.viewport.addToolbarButton({label,icon:slot,onClick:() => {
                pane.layers[key] = !pane.layers[key];

                if (key === "boundaries" && !pane.source.startsWith("Crop")) {
                    if (pane.layers.boundaries) renderLayers(pane);
                    pane.viewport.roi.setBoundariesVisible(pane.layers.boundaries);
                } else {
                    if (key === "boundaries" && pane.layers.boundaries) renderLayers(pane);
                    pane.viewport.setLayerVisible(key,pane.layers[key]);
                }
                if (key === "orientation" && pane.layers.orientation) syncOrientation(pane);
                updateTools(pane);
            }});
            button.hidden = true;
            pane.tools[key] = button;
        }
    }

    // Enable toolbar groups and actions according to the current source and available data.
    function updateTools(pane) {
        if (!pane.viewport) return;
        const adjust = Boolean(pane.frame && !pane.composite &&
            pane.frame.ScalarLimits && pane.frame.DisplayDomain &&
            (pane.frame.DisplayDomain !== "Intensity" || pane.frame.DisplayChannel));
        if (pane.adjustAvailable !== adjust) {
            pane.viewport.setToolGroupVisible("adjustImage",adjust);
            pane.viewport.setContextActionVisible("adjustImage",adjust);
            pane.adjustAvailable = adjust;
        }
        const image = Boolean(pane.frame && pane.frame.LinkKey === model?.ImageID);
        const crop = pane.source.startsWith("Crop");

        if (pane.cropToolsHidden !== crop) {
            for (const group of ["decorations","pan","view"]) {
                pane.viewport.setToolGroupVisible(group,!crop);
            }
            pane.cropToolsHidden = crop;
        }
        const layers = crop ? currentCropLayers() : currentImageLayers();

        // Layer capabilities for this pane, used to enable the corresponding toolbar actions.
        const kinds = {
            boundaries:image && list(model?.Objects).length,
            orientation:image && model.OrientationAvailable,
            midline:image && crop && Boolean(layers?.MidlinePath)
        };
        const selection = Boolean(kinds.boundaries && !crop && pane.layers.boundaries);
        const showSelection = Boolean(kinds.boundaries && !crop);

        if (pane.selectionToolsVisible !== showSelection) {
            pane.viewport.setToolGroupVisible("selection",showSelection);
            pane.selectionToolsVisible = showSelection;
        }
        if (pane.selectionAvailable !== selection) {
            if (!selection) pane.viewport.setToolMode("select");
            pane.selectionAvailable = selection;
        }
        for (const [key,button] of Object.entries(pane.tools)) {
            button.hidden = !kinds[key];
            button.setAttribute("aria-pressed",String(pane.layers[key]));
        }
    }

    const infoPanel = byID("info-panel");

    // Request summary data only for the visible summary panel.
    function refreshSummaries() {
        if (model?.HasProject && !infoPanel.hidden) {
            const sections = [...infoPanel.querySelectorAll("details[open] [data-summary]")];

            if (sections.length) send("summaries",sections.map(section=>section.dataset.summary));
        }
    }
    new MutationObserver(refreshSummaries).observe(infoPanel,{attributes:true,attributeFilter:["hidden"]});
    infoPanel.addEventListener("toggle",refreshSummaries,true);
    component.addEventListener("summaries",event=>{
        for (const block of infoPanel.querySelectorAll("[data-summary]")) {
            if (!Object.hasOwn(event.Data,block.dataset.summary)) continue;
            renderImageInspector(block,event.Data[block.dataset.summary]);

            if (!block.childElementCount) block.textContent = "No active item";
        }
    });

    // Show the project path, active navigation state, and object counts.
    function updateFooter() {
        byID("location").textContent = model.Location;

        // Keep the full project path as the footer text and tooltip; an unsaved project has no
        // path.
        const path = String(model.SourcePath || "");
        byID("project-path").textContent = path;
        byID("project-path").title = path;
        byID("project-counts").textContent = model.HasProject ?
            `${model.ImageCount} images · ${model.ProjectObjectCount} objects · ${model.ProjectCheckedCount} selected · OOPS ${model.Version}` : "";
    }

    // Reconcile the browser controls and panes with a newly published MATLAB snapshot.
    function updateModel() {
        const next = component.Data;

        if (!next?.Presets) return;

        // Last model snapshot, used to compare navigation, revisions, and sidebar contents.
        const previous = model;
        const first = !previous;
        const projectOpened = next.HasProject && !model?.HasProject;
        const imageChanged = model?.ImageID !== next.ImageID;

        // Whether the frame revisions changed and existing pane content may need to be refreshed.
        const renderChanged = model?.Revision !== next.Revision ||
            model?.ObjectRevision !== next.ObjectRevision;
        const measurementChanged = next.MeasurementRevision !== previous?.MeasurementRevision;

        // Compare serialized values of one sidebar field across the old and new snapshots.
        const differs = key=>JSON.stringify(next[key]) !== JSON.stringify(previous?.[key]);

        if (imageChanged || previous?.GeometryRevision !== next.GeometryRevision ||
            previous?.OrientationRevision !== next.OrientationRevision) orientationFields.clear();
        treeActions.closeMenu();
        model = next;

        if (JSON.stringify(next.PlotSettings) !== JSON.stringify(previous?.PlotSettings) ||
            JSON.stringify(next.PlotVariables) !== JSON.stringify(previous?.PlotVariables)) {
            workspaceSettings.update(next.PlotSettings || {},list(next.PlotVariables));
        }
        if (imageChanged || JSON.stringify(next.Segmentation) !== JSON.stringify(previous?.Segmentation)) {
            segmentation.update(next.Segmentation,next.ImageID);
        }
        document.body.classList.toggle("no-project",!next.HasProject);

        if (next.HasProject) imageDisplay.update(next);
        byID("project-name").textContent = model.Name + (model.Dirty ? "*" : "");
        updateMenu();
        updateFooter();
        refreshSummaries();

        for (const [listID,kind,items,current,checked] of [
            ["groups","group","Groups","GroupID","CheckedGroups"],
            ["images","image","Images","ImageID","CheckedImages"],
            ["labels","label","Labels","LabelID","CheckedLabels"],
            ["channels","channel","Channels"],
            ["objects","object","Objects","ObjectID","CheckedObjects"]
        ]) {
            if (first || model[current] !== previous[current] ||
                JSON.stringify(model[items]) !== JSON.stringify(previous[items]) ||
                JSON.stringify(model[checked]) !== JSON.stringify(previous[checked])) {
                renderCollectionTree(byID(listID),kind,model[items],model[current],model[checked],
                    send,()=>model,treeEditor,kind === "object" ? objectRows : undefined,
                    kind !== "channel",["group","image","object"].includes(kind));
            }
        }
        if (first) {
            for (const pane of panes) pane.select.replaceChildren(new Option("Choose content…",""),
                ...list(model.Sources).map(s => new Option(s.Label,s.ID)));
            const initial = ["AverageIntensity","Mask","CropCorrected","CropOrder","CropMask","CropAzimuth"];

            for (const pane of panes) {
                pane.source = initial[pane.number-1];
                pane.select.value = pane.source;
                pane.dropdown.refresh();
            }
        }
        if (!next.HasProject) {
            creation.clear();
            syncVisibleSources();
            imageLayers = undefined;
            cropLayers = undefined;

            for (const pane of panes) {
                pane.frame = null;
                pane.compositeSamples = null;
                pane.compositePreview = null;
                pane.latest = null;
                pane.queued = null;
                pane.completedKey = "";
                clearRegions(pane);
                pane.viewport?.showImage({});
                pane.host?.setSource("",undefined);
            }
            return;
        }
        creation.reveal();

        if (projectOpened) {
            applyPreset(presetName);
            return;
        }
        for (const pane of panes) {
            const measurement = measurementSources.has(pane.source);

            if (imageChanged && !measurement) {
                pane.indices = [1,1,1];
                pane.frame = null;
            }
            renderLayers(pane);
            const settings = model.PlotSettings?.[plotDomains[pane.source]];
            const scopeChanged = pane.source === "PolarHistogram"
                ? differs(settings?.DataSource === "Group" ? "GroupID" : "ImageID")
                : measurement && (settings?.GroupsIncluded === "Current" && differs("GroupID") ||
                    settings?.GroupsIncluded === "Selected" && differs("CheckedGroups") ||
                    settings?.LabelsIncluded === "Current" && differs("LabelID") ||
                    settings?.LabelsIncluded === "Selected" && differs("CheckedLabels"));
            if (scopeChanged) pane.scopeRevision++;

            if (measurement ? measurementChanged || scopeChanged : renderChanged) request(pane);
        }
    }

    component.addEventListener("dirtyState",event=>{
        if (!model?.HasProject) return;
        model.Dirty = Boolean(event.Data);
        byID("project-name").textContent = model.Name + (model.Dirty ? "*" : "");
    });
    component.addEventListener("DataChanged",updateModel);
    component.addEventListener("objectState",event => {
        // Read the serialized MATLAB payload before applying the matching state or render update.
        const data = event.Data;

        if (data.ImageID !== model?.ImageID || data.GeometryRevision !== model.GeometryRevision ||
            data.ObjectRevision < model.ObjectRevision) return;
        const previous = model;

        if (data.ObjectID !== previous.ObjectID) {
            for (const key of orientationFields.keys()) {
                if (JSON.parse(key)[3]) orientationFields.delete(key);
            }
        }
        model = {...model,...data};
        updateFooter();
        refreshSummaries();

        // Set of checked object IDs in the new state. The active object ID is tracked separately.
        const checked = new Set(list(model.CheckedObjects));

        // Rows that might need repainting, including old selections and both active IDs.
        const changed = new Set([...checked,...list(previous.CheckedObjects),model.ObjectID,previous.ObjectID]);

        for (const id of changed) {
            const entry = objectRows.get(id);

            if (!entry) continue;
            entry.row.setAttribute("aria-selected",String(id === model.ObjectID));
            entry.row.setAttribute("aria-checked",String(checked.has(id)));
            entry.check.checked = checked.has(id);

            if (!byID("objects").contains(document.activeElement) && id === model.ObjectID) {
                entry.row.tabIndex = 0;
                const old = objectRows.get(previous.ObjectID);

                if (old && old !== entry) old.row.tabIndex = -1;
            }
        }
        if (data.ProjectCheckedCount !== undefined) updateMenu();

        for (const pane of panes) {
            syncBoundaryState(pane);

            if (previous.ObjectRevision !== model.ObjectRevision && objectPane(pane)) request(pane);
        }
    });
    component.addEventListener("imageLayers",event => {
        // Read the serialized MATLAB payload before applying the matching state or render update.
        const data = event.Data;
        data.ImageID = String(data.ImageID);

        if (imageLayers && data.Revision < imageLayers.Revision) return;

        if (Object.hasOwn(data,"Objects")) {
            data.Objects = list(data.Objects).map(object => ({
                ...object, ID:String(object.ID), LabelColor:String(object.LabelColor || "")
            }));
        }

        // MATLAB sends a complete payload for a new image and field updates
        // for later geometry revisions of that same image.
        imageLayers = imageLayers?.ImageID === data.ImageID ? {...imageLayers,...data} : data;

        for (const pane of panes) if (visible.includes(pane.number)) renderLayers(pane);
    });
    component.addEventListener("boundaryColors",event=>{
        // Read the serialized MATLAB payload before applying the matching state or render update.
        const data = event.Data;

        if (imageLayers?.ImageID !== data.ImageID || imageLayers.Revision !== data.Revision) return;
        const colors = new Map(list(data.Changes).map(change=>[String(change.ID),String(change.Color)]));

        for (const object of list(imageLayers.Objects)) {
            if (colors.has(object.ID)) object.LabelColor = colors.get(object.ID);
        }
        imageLayers.BoundaryRevision = data.BoundaryRevision;

        for (const pane of panes) if (visible.includes(pane.number)) renderLayers(pane);
    });
    component.addEventListener("cropLayers",event => {
        cropLayers = event.Data;

        for (const pane of panes) if (visible.includes(pane.number) && pane.source.startsWith("Crop")) renderLayers(pane);
    });
    component.addEventListener("orientationRevision",event=>{
        if (!model) return;
        model.OrientationRevision = event.Data;
        orientationFields.clear();

        for (const pane of panes) if (visible.includes(pane.number)) syncOrientation(pane);
    });
    component.addEventListener("orientationField",event => {
        const key = String(event.Data.Key);

        if (!orientationFields.has(key)) return;
        orientationFields.set(key,event.Data);

        for (const pane of panes) if (visible.includes(pane.number)) syncOrientation(pane);
    });
    component.addEventListener("plotSetting",event => {
        const domain = String(event.Data.Domain);
        workspaceSettings.result(domain,event.Data.Settings);

        if (event.Data.Rejected) return;

        for (const pane of panes) {
            const setting = plotDomains[pane.source];

            if (setting !== domain && setting+"Axes" !== domain) continue;
            pane.plotRevision++;
            request(pane);
        }
    });
    component.addEventListener("frame",async event => {
        // Read the serialized MATLAB payload before applying the matching state or render update.
        const data = event.Data;

        // Convert the MATLAB pane number to the browser’s zero-based array index.
        const pane = panes[data.Pane-1];

        // Original render request for the reply. Its identity determines whether the pane can still use it.
        const pending = pane?.inFlight;

        if (!pending || data.Request !== pending.job.request) return;

        try {
            if (!frameIsCurrent(pane,pending)) return;

            // uihtml events may encode MATLAB strings as singleton arrays.
            for (const name of ["LinkKey","ViewportKey","Title","PNG","DisplayDomain","DisplayChannel"]) {
                data[name] = String(data[name] || "");
            }
            const live = pending.job.live;

            if (live && !data.PNG) return;
            pane.message.textContent = data.Message || "";
            const plot = plotSources.has(pane.source);
            pane.image.classList.toggle("object-viewport",pane.source.startsWith("Crop"));
            pane.image.hidden = plot;
            pane.plot.hidden = !plot;

            if (plot) {
                pane.frame = null;
                clearRegions(pane);
                updateTools(pane);

                if (data.Plot && !Array.isArray(data.Plot)) {
                    // Plotly traces and layout returned by MATLAB for this pane.
                    const spec = data.Plot;
                    pane.mountPlot().setSource(pane.source,({revision}) => ({
                        ...spec,
                        interactions:pane.source === "PolarHistogram" ? [] : ["zoom","pan"],
                        // The host resets from the current OOPS spec, including later axes edits.
                        config:{...spec.config,doubleClick:false},
                        lockExportAspectRatio:pane.source === "PolarHistogram",
                        contextActions:["IntensityFit","MidlineScan"].includes(pane.source) ?
                            [{label:"Plot settings…",run:()=>send("configurePlot",pane.source)}] :
                            pane.source === "Swarmplot" ? [{label:"Show summary stats…",run:()=>send("swarmSummary",pane.number)}] : [],
                        traces:list(spec.traces).map(trace=>({...trace,x:plotVector(trace.x),y:plotVector(trace.y)})),
                        // Plotly mutates axis ranges during gestures. Keep the source spec intact.
                        layout:{...structuredClone(spec.layout),uirevision:`${revision}:${data.PlotKey}`}
                    }));
                } else pane.host?.setSource("",undefined);
                pane.completedKey = pending.key;
                return;
            }
            pane.host?.setSource("",undefined);
            pane.mountImage();
            applyViewportDecorationDefaults(pane);
            pane.viewport.setImageRendering(pane.source.startsWith("Crop") ? "pixelated" : "auto");

            if (!live) {
                pane.viewport.setCompositeAvailable(Boolean(data.CompositeAvailable));
                const available = Boolean(data.PNG || data.ScalarLimits);
                pane.viewport.updateNavigation(data.Counts,available,data.Indices);

                // Whether the previous frame has the same source dimensions for viewport reuse.
                const sameSize = pane.frame?.SourceSize.every((size,i) => size === data.SourceSize[i]);

                if (!sameSize || pane.frame.ViewportKey !== data.ViewportKey || data.LinkKey !== model.ImageID || !available) {
                    clearRegions(pane);
                }
            }
            const frame = viewportFrameMetadata(pane,data);
            let outcome;

            if (data.ScalarLimits) {
                // Treat an empty MATLAB LUT as the default grayscale ramp.
                const lut = data.ScalarLUT?.length ? data.ScalarLUT : null;

                if (data.ScalarPlane) {
                    outcome = pane.viewport.showScalarPlane({...data.ScalarPlane,...frame,
                        samples:String(data.ScalarPlane.samples),sampleType:String(data.ScalarPlane.sampleType),
                        limits:data.ScalarLimits,lut:lut ?? undefined});
                } else {
                    outcome = pane.viewport.setScalarDisplay({limits:data.ScalarLimits,lut}) ? "ready" : "empty";
                }
            } else {
                outcome = await pane.viewport.showImage({...frame,png:data.PNG});
            }
            if (live || !frameIsCurrent(pane,pending)) return;
            pane.indices = data.Indices;
            pane.composite = Boolean(data.Composite);
            delete data.PNG;
            delete data.ScalarPlane;
            pane.frame = outcome === "ready" ? data : null;
            pane.frameKey = planeKey(pane);
            pane.completedKey = pane.frameKey;

            if (data.CompositeParameters?.Channels) {
                data.CompositeParameters.Channels = list(data.CompositeParameters.Channels).map(entry=>({
                    ...entry,ID:String(entry.ID),Name:String(entry.Name)
                }));
            }
            if (pane.compositeSamples?.key === compositeSampleKey(pane) && data.CompositeParameters) {
                pane.compositeSamples.parameters = data.CompositeParameters;
            }
            prefetchComposite(pane);

            if (pane.frame) renderLayers(pane);
            else updateTools(pane);
        } finally {
            pane.inFlight = null;
            dispatch(pane);
        }
    });
    component.addEventListener("pixel",event => panes[event.Data.Pane-1]?.viewport?.showPixel(event.Data));
    component.addEventListener("lutPreviews",event => imageDisplay.previews(event.Data));
    component.addEventListener("channelAppearance",event=>{
        if (!model?.HasProject) return;
        const changed = event.Data;
        model.Channels = list(model.Channels).map(channel=>channel.ID === changed.ID ? changed : channel);
        renderCollectionTree(byID("channels"),"channel",model.Channels,undefined,undefined,send,()=>model,treeEditor);

        if (list(model.AuxiliaryChannelIDs).includes(changed.ID)) {
            for (const pane of panes) {
                if (pane.source !== "MidlineScan") continue;
                pane.plotRevision++;
                request(pane);
            }
        }
    });
    component.addEventListener("displayEditor",event => {
        // Read the serialized MATLAB payload before applying the matching state or render update.
        const data = event.Data;
        imageDisplay.result(data);

        if (!data.LimitsChanged || String(data.ImageID) !== model?.ImageID) return;
        const domain = String(data.Domain);
        const channel = String(data.ChannelID);
        const appearance = data.AppearanceChanged;

        for (const pane of panes) {
            const source = pane.source;
            const domainAppearance = appearance && (
                domain === "Mask" && ["Mask","CropMask"].includes(source) ||
                domain === "Azimuth" && ["Azimuth","CropAzimuth","IntensityWeightedAzimuth"].includes(source) ||
                domain === "Intensity" && data.ModeChanged && usesDisplayLimits(pane,domain,
                    source === "Channels" && !pane.composite ? pane.frame?.DisplayChannel : model.PrimaryChannelID));
            if (appearance && domain === "Azimuth" && source === "PolarHistogram") {
                pane.scopeRevision++;
                request(pane);
                continue;
            }
            if (!domainAppearance && !usesDisplayLimits(pane,domain,channel)) continue;

            if (usesCompositePreview(pane)) {
                pane.compositeCommitKey = null;
                pane.limitsRevision++;

                if (!appearance && data.Available && pane.compositeSamples?.key === compositeSampleKey(pane)) {
                    const cache = pane.compositeSamples;
                    cache.parameters = compositeLimits(pane,cache.parameters,domain,channel,data.Limits);
                    pane.frame.CompositeParameters = cache.parameters;

                    if (settleComposite(pane)) continue;
                }
                request(pane,undefined,false,true);
                continue;
            }
            pane.limitsRevision++;
            request(pane);
        }
    });
    component.addEventListener("inspector",event => showImageInspectorDialog(event.Data.Title,list(event.Data.Nodes)));
    component.addEventListener("logHistory",event => consoleView.setHistory(list(event.Data)));
    component.addEventListener("logEntry",event => consoleView.append(event.Data));
    component.addEventListener("theme",event => applyHTMLTheme(document.documentElement,event.Data));

    // Apply browser-only commands locally and send project commands to MATLAB.
    function runCommand(id) {
        if (id.startsWith("preset:")) applyPreset(id.slice(7));
        else if (id === "link") {
            linked = !linked;
            shell.menuBar.setItem(id,{checked:linked});
            const pane = panes[active-1];

            if (linked && pane.viewport) linkViews(pane,pane.viewport.getView());
        } else send("command",id);
    }

    // Update command availability and check marks from the current project snapshot.
    function updateMenu() {
        // Resolve the recent-file slots from the current project snapshot, including when no
        // project is open.
        const recent = list(model.RecentProjects).map(String);
        const names = recent.map(path=>path.split(/[\\/]/).at(-1));

        for (let i = 0; i < workspaceCatalog.RecentProjectLimit; i++) {
            const name = names[i];
            const label = name && names.indexOf(name) !== names.lastIndexOf(name) ? recent[i] : name;
            shell.menuBar.setItem(`recent:${i+1}`,{label:label ?? "",visible:Boolean(name)});
        }
        shell.menuBar.setItem("noRecent",{visible:recent.length === 0});

        for (const id of ["close","importPolarization","importCalibration","export",
            "edit","groups","labels","channels","run","view","objects","runtime","gallery"]) {
            shell.menuBar.setItem(id,{enabled:model.HasProject});
        }
        shell.menuBar.setItem("plot",{enabled:Boolean(model.ObjectID)});

        for (const id of ["save","saveAs"]) shell.menuBar.setItem(id,{enabled:model.CanSave});

        for (const id of ["All","ObjectDetection","Polarization"]) {
            shell.menuBar.setItem("run:"+id,{enabled:Boolean(model.ImageID)});
        }
        for (const [scope,count,checked] of [
            ["Project",model.ProjectObjectCount,model.ProjectCheckedCount],
            ["Group",model.GroupObjectCount,model.GroupCheckedCount],
            ["Image",list(model.Objects).length,list(model.CheckedObjects).length]
        ]) {
            for (const action of ["Select","Clear","Invert","Delete"]) {
                shell.menuBar.setItem(`objects:${action}:${scope}`,{
                    enabled:Boolean(["Clear","Delete"].includes(action) ? checked : count)
                });
            }
        }
        shell.menuBar.setItem("importAuxiliary",{enabled:Boolean(model.ImageID)});
        shell.menuBar.setItem("importMasks",{enabled:Boolean(model.ImageID)});

        for (const id of ["selectProperty","labelProperty","deleteProperty","cluster"]) {
            shell.menuBar.setItem(id,{enabled:Boolean(model.ProjectObjectCount)});
        }
        shell.menuBar.setItem("images",{enabled:Boolean(model.HasImages)});
        shell.menuBar.setItem("labelSelected",{enabled:Boolean(model.ProjectCheckedCount)});
        shell.menuBar.setItem("gallery",{enabled:Boolean(model.ProjectObjectCount)});

        for (const id of ["fit","scan","montage"]) shell.menuBar.setItem(id,{enabled:Boolean(model.ObjectID)});

        for (const theme of list(model.Themes)) {
            shell.menuBar.setItem("theme:"+theme.ID,{checked:!model.ThemeCustom && theme.ID === model.ThemeID});
        }
        shell.menuBar.setItem("theme:custom",{checked:Boolean(model.ThemeCustom)});
    }

    updateModel();
    send("ready");
}


// Define the shell menu hierarchy using stable command IDs.
function workspaceMenus() {
    const command = (id,label,enabled=true) => ({id,label,enabled});
    const branch = (id,label,items) => ({id,label,items});
    const scope = (id,label) => branch("scope:"+id,label,["Project","Group","Image"].map(
        name => command(`objects:${id}:${name}`,`In ${name}`,false)));
    // The shell mounts before MATLAB sends project data. The preset and
    // theme catalogs are injected alongside the workspace script.
    return [
        branch("file","File",[
            command("new","New"),command("open","Open…"),
            branch("openRecent","Open Recent",[
                command("noRecent","No recent projects",false),
                ...Array.from({length:workspaceCatalog.RecentProjectLimit},(_,i)=>({
                    ...command(`recent:${i+1}`,""),visible:false
                }))
            ]),
            command("close","Close"),
            command("save","Save…",false),command("saveAs","Save As…",false),
            command("importPolarization","Import polarization stacks…"),
            command("importCalibration","Import calibration stacks…"),
            command("importAuxiliary","Import auxiliary channels…",false),
            command("importMasks","Import masks…",false),
            branch("export","Export",[command("summary","Summary tables (.xlsx)…"),command("images","Images…")])
        ]),
        branch("edit","Edit",[
            command("groups","Groups…",false),command("labels","Labels…",false),
            command("channels","Channels…",false)
        ]),
        branch("run","Run",[
            command("run:All","All",false),command("run:ObjectDetection","Object detection",false),
            command("run:Polarization","Polarization analysis",false)
        ]),
        branch("view","View",[
            ...workspaceCatalog.Presets.map(name => ({id:"preset:"+name,label:name,checked:false})),
            {id:"link",label:"Link views",checked:true}
        ]),
        branch("objects","Objects",[
            scope("Select","Select all…"),scope("Clear","Deselect all…"),
            scope("Invert","Invert selection…"),scope("Delete","Delete selected…"),
            command("labelSelected","Label selected…",false),
            command("selectProperty","Select by property…",false),
            command("labelProperty","Label by property…",false),
            command("deleteProperty","Delete by property…",false),
            command("cluster","Label using k-means…",false),
            command("gallery","Object gallery…",false),
            command("montage","Intensity montage…",false)
        ]),
        branch("plot","Plot",[branch("objectPlots","Object",[
            command("fit","Intensity fit…",false),command("scan","Midline scan…",false)
        ])]),
        branch("settings","Settings",[
            branch("themes","GUI theme",[
                ...workspaceCatalog.Themes.map(theme => ({id:"theme:"+theme.ID,label:theme.Name,checked:false})),
                {id:"theme:custom",label:"Custom",checked:false},command("styles","Edit GUI theme…")
            ]),
            command("saveDefaults","Save as app defaults"),command("loadDefaults","Load app defaults")
        ]),
        branch("help","Help",[command("runtime","Runtime status…")])
    ];
}

// Copy one or more pixels from planar RGB bytes into an interleaved RGBA buffer.
function paintOopsRaster({planes,rgba},start=0) {
    for (let pixel = start, offset = 0; offset < rgba.length; pixel++, offset += 4) {
        rgba[offset] = planes.Red[pixel];
        rgba[offset+1] = planes.Green[pixel];
        rgba[offset+2] = planes.Blue[pixel];
        rgba[offset+3] = 255;
    }
}

// Match the MATLAB display recipes so the browser and batch exports use the
// same scaling, LUT sampling, channel accumulation and axial hue conventions.
function paintOopsComposite(source,{planes,parameters,rgba},start=0) {
    // Normalize a scalar sample using the current display limits. Invalid samples contribute zero.
    const unit = (sample,limits)=>{
        const scaled = (sample-limits[0])/(limits[1]-limits[0]);
        return Number.isFinite(scaled) ? Math.max(0,Math.min(1,scaled)) : 0;
    };

    // Map an axial angle in radians to one hue cycle. Angles a half-turn apart have the same hue.
    const hue = angle=>{
        if (!Number.isFinite(angle)) return 0;
        const remainder = angle % Math.PI;
        return (remainder < 0 ? remainder+Math.PI : remainder)/Math.PI;
    };

    if (parameters.Channels) {
        // Per-channel sample buffers, limits, lookup tables, and maximum lookup indices.
        const channels = parameters.Channels.map(({Name,Limits,Map})=>({
            samples:planes[Name],limits:Limits,map:Map,steps:Map.length-1
        }));

        for (let pixel = start, offset = 0; offset < rgba.length; pixel++, offset += 4) {
            // Sum contributions from each channel in single precision, then clip before converting to bytes.
            let red = 0, green = 0, blue = 0;

            for (const {samples,limits,map,steps} of channels) {
                const color = map[Math.round(unit(samples[pixel],limits)*steps)];
                red = Math.fround(red+Math.fround(color[0]));
                green = Math.fround(green+Math.fround(color[1]));
                blue = Math.fround(blue+Math.fround(color[2]));
            }
            rgba[offset] = Math.round(Math.min(red,1)*255);
            rgba[offset+1] = Math.round(Math.min(green,1)*255);
            rgba[offset+2] = Math.round(Math.min(blue,1)*255);
            rgba[offset+3] = 255;
        }
        return;
    }

    // Primary intensity and whichever polarization planes the chosen recipe requires.
    const {Intensity,Order,Azimuth} = planes;

    // Contrast limits and the lookup table used for the intensity-weighted recipes.
    const {IntensityLimits,OrderLimits,Map:map} = parameters;

    // Whether to use azimuth for hue, order for saturation, and intensity for brightness.
    const hsv = source === "AzimuthOrderIntensityHSV";

    for (let pixel = start, offset = 0; offset < rgba.length; pixel++, offset += 4) {
        // Display-normalized intensity and order, plus wrapped azimuth hue, for this source pixel.
        const intensity = unit(Intensity[pixel],IntensityLimits);
        const order = Order ? unit(Order[pixel],OrderLimits) : 0;
        const angle = Azimuth ? hue(Azimuth[pixel]) : 0;

        if (hsv) {
            // HSV chroma at the three RGB phase offsets.
            rgba[offset] = Math.round(255*oopsHueComponent(angle,order,intensity,5));
            rgba[offset+1] = Math.round(255*oopsHueComponent(angle,order,intensity,3));
            rgba[offset+2] = Math.round(255*oopsHueComponent(angle,order,intensity,1));
        } else {
            const color = map[Math.round((Order ? order : angle)*(map.length-1))];
            rgba[offset] = Math.round(255*intensity*color[0]);
            rgba[offset+1] = Math.round(255*intensity*color[1]);
            rgba[offset+2] = Math.round(255*intensity*color[2]);
        }
        rgba[offset+3] = 255;
    }
}

// Evaluate one RGB component of the axial HSV representation.
function oopsHueComponent(hue,saturation,value,phase) {
    // Position within the six hue sectors, shifted by the selected RGB component’s phase.
    const k = (phase+6*hue)%6;
    return value*(1-saturation*Math.max(0,Math.min(k,4-k,1)));
}
