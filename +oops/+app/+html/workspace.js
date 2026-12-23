/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
function setup(component) {
    createWorkspaceDialogs(component);
    const byID = id => document.getElementById(id);
    const send = (name, data = null) => component.sendEventToMATLAB(name, data);
    const output = {
        onOutput: request=>send("graphicOutput",request),
        onOutputError: error=>{ byID("status").textContent = error.message; }
    };
    const list = value => Array.isArray(value) ? value : value ? [value] : [];
    // A scalar MATLAB measurement must still be a one-element Plotly vector.
    const plotVector = value => Array.isArray(value) ? value : value === undefined ? [] : [value];
    const svgNS = "http://www.w3.org/2000/svg";
    const viewRoot = document.querySelector(".views");
    const panes = [];
    const plotSources = new Set(["IntensityFit","MidlineScan","Scatterplot","Swarmplot","PolarHistogram"]);
    const measurementSources = new Set(["Scatterplot","Swarmplot","PolarHistogram"]);
    const plotDomains = {Scatterplot:"ScatterPlot",Swarmplot:"SwarmPlot",PolarHistogram:"PolarHistogram",
        IntensityFit:"ObjectIntensityProfile",MidlineScan:"ObjectMidlineScan"};
    const orientationFields = new Map();
    let model, imageLayers, cropLayers, hoveredPane, requestedBoundaryGeometry;
    const objectRows = new Map();
    let showingObjectViews = false;
    let showingChannels = false;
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
        const node = byID("pane-template").content.firstElementChild.cloneNode(true);
        viewRoot.append(node);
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
                if (action === "activate") return;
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

    function activate(number) {
        active = number;
        for (const entry of panes) entry.node.dataset.active = String(entry.number === number);

    }

    function applyPreset(name) {
        const preset = list(model.Presets).find(p => p.Name === name);
        if (!preset) return;
        presetName = name;
        for (const pane of panes) {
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

    function clearPane(pane) {
        pane.source = "";
        pane.composite = false;
        pane.viewport?.setCompositeAvailable(false);
        pane.select.value = "";
        pane.latest = null;
        pane.queued = null;
        pane.completedKey = "";
        pane.frame = null;
        pane.image.hidden = false;
        pane.plot.hidden = true;
        pane.host?.setSource("",undefined);
        clearRegions(pane);
        pane.viewport?.showImage({message:"Choose pane content"});
        updateTools(pane);
    }

    function syncContentChoices() {
        const occupied = visible.map(id => panes[id-1].source).filter(Boolean);
        for (const pane of panes) {
            for (const option of pane.select.options) {
                option.disabled = option.value !== "" && option.value !== pane.source && occupied.includes(option.value);
            }
            pane.dropdown.refresh();
        }
    }

    function syncPresetMenu() {
        if (!model) return;
        for (const preset of list(model.Presets)) {
            const sources = list(preset.Sources);
            shell.menuBar.setItem("preset:"+preset.Name,{
                checked:shell.layout === preset.Layout && sources.every((source,i) => panes[i].source === source)
            });
        }
    }

    function objectPane(pane) {
        return pane.source.startsWith("Crop") || ["IntensityFit","MidlineScan"].includes(pane.source);
    }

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

    function sourceRevision(pane) {
        return measurementSources.has(pane.source) ? model?.MeasurementRevision : model?.Revision;
    }

    function planeKey(pane) {
        return JSON.stringify([sourceRevision(pane),objectPane(pane) ? model?.ObjectRevision : 0,
            pane.source,pane.indices,pane.composite,pane.limitsRevision,
            plotSources.has(pane.source) ? pane.plotRevision : 0,
            measurementSources.has(pane.source) ? pane.scopeRevision : 0]);
    }

    function request(pane,preview,force=false) {
        if (!model?.HasProject || !visible.includes(pane.number) || !pane.source) return;
        const key = planeKey(pane);
        const signature = preview ? JSON.stringify([key,preview]) : key;
        if (preview && pane.latest?.signature === signature) return;
        if (!preview && !force && ((pane.completedKey === key && pane.latest?.signature === signature) ||
            pane.queued?.signature === signature ||
            (pane.inFlight?.signature === signature && pane.latest === pane.inFlight))) return;
        // A single slot retains the newest request while MATLAB renders the last one.
        const job = {pane:pane.number,request:++serial,source:pane.source,
            indices:pane.indices.slice(),composite:pane.composite,revision:sourceRevision(pane),
            objectRevision:model.ObjectRevision,plotRevision:pane.plotRevision,
            scalarToken:pane.frame?.ScalarLimits && pane.frame.LinkKey === model.ImageID ? pane.frame.Token : 0,
            live:Boolean(preview),...preview};
        pane.latest = {key,signature,job};
        pane.queued = pane.latest;
        dispatch(pane);
    }

    function dispatch(pane) {
        if (pane.inFlight || !pane.queued) return;
        const pending = pane.queued;
        pane.queued = null;
        if (pending.key !== planeKey(pane) || !visible.includes(pane.number)) return;
        pane.inFlight = pending;
        send("render",pending.job);
    }

    function matchingDisplay(pane,domain,channel) {
        if (!pane.frame || pane.frame.LinkKey !== model.ImageID || pane.frameKey !== planeKey(pane)) return false;
        if (pane.composite) return pane.source === "Channels" && usesDisplayLimits(pane,domain,channel);
        return (pane.frame.DisplayDomain === domain && pane.frame.DisplayChannel === channel) ||
            (["IntensityWeightedOrder","IntensityWeightedAzimuth","AzimuthOrderIntensityHSV"].includes(pane.source) &&
                usesDisplayLimits(pane,domain,channel));
    }

    function previewLimits(domain,channel,limits) {
        // The shared MATLABX control calls this at most once every 40 ms.
        for (const pane of panes) {
            if (!matchingDisplay(pane,domain,channel)) continue;
            if (pane.frame.ScalarLimits) pane.viewport.setScalarDisplay({limits});
            else request(pane,{domain,channel,limits:limits.slice()});
        }
    }

    function finishLimits(domain,channel,restore) {
        for (const pane of panes) {
            if (!matchingDisplay(pane,domain,channel)) continue;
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

    function frameIsCurrent(pane,pending) {
        const latest = pane.latest;
        if (!latest || latest.key !== pending.key || pending.key !== planeKey(pane) ||
            !visible.includes(pane.number) || !model?.HasProject) return false;
        return latest === pending || (pending.job.live && latest.job.live);
    }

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

    function makeSVG() { return document.createElementNS(svgNS,"svg"); }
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

    function syncMask(pane,mask) {
        const png = String(mask?.PNG || "");
        if (png && !pane.frame.SourceSize.every((size,i) => size === mask.Size[i])) return;
        const key = png ? `${pane.frame.ViewportKey}:${mask.Key}` : "";
        if (key === pane.maskKey) return;
        pane.maskKey = key;
        pane.viewport.setMask(png || null).catch(error => {
            if (pane.maskKey !== key) return;
            pane.maskKey = "";
                byID("status").textContent = error.message;
        });
    }

    function currentImageLayers() {
        return imageLayers?.ImageID === model?.ImageID && imageLayers?.Revision === model?.GeometryRevision ?
            imageLayers : null;
    }

    function currentCropLayers() {
        return cropLayers?.ImageID === model?.ImageID && cropLayers?.ObjectID === model?.ObjectID &&
            cropLayers?.ObjectRevision === model?.ObjectRevision &&
            cropLayers?.GeometryRevision === model?.GeometryRevision ? cropLayers : null;
    }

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

    function boundaryRings(object,shape) {
        if (shape !== "Box") return object.Rings;
        const [x,y,width,height] = object.Box;
        return [[[x,y],[x+width,y],[x+width,y+height],[x,y+height]]];
    }

    function boundaryColor(rgb) {
        return "#" + rgb.map(value=>Math.round(value*255).toString(16).padStart(2,"0")).join("");
    }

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

    function renderLayers(pane) {
        if (!pane.frame || !model || pane.frame.LinkKey !== model.ImageID) return;
        const image = currentImageLayers();
        if (!image) return;
        const crop = pane.source.startsWith("Crop");
        const layers = crop ? currentCropLayers() : image;
        if (!layers || (crop && pane.frame.ViewportKey !== `${model.ImageID}:crop:${model.ObjectID}`)) return;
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
    function updateFooter() {
        byID("location").textContent = model.Location;
        const path = String(model.SourcePath || "");
        byID("project-path").textContent = path;
        byID("project-path").title = path;
        byID("project-counts").textContent = model.HasProject ?
            `${model.ImageCount} images · ${model.ProjectObjectCount} objects · ${model.ProjectCheckedCount} selected · OOPS ${model.Version}` : "";
    }

    function updateModel() {
        const next = component.Data;
        if (!next?.Presets) return;
        const previous = model;
        const first = !previous;
        const projectOpened = next.HasProject && !model?.HasProject;
        const imageChanged = model?.ImageID !== next.ImageID;
        const renderChanged = model?.Revision !== next.Revision ||
            model?.ObjectRevision !== next.ObjectRevision;
        const measurementChanged = next.MeasurementRevision !== previous?.MeasurementRevision;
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
                    send,()=>model,treeEditor,kind === "object" ? objectRows : undefined);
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
        const checked = new Set(list(model.CheckedObjects));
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
        const data = event.Data;
        const pane = panes[data.Pane-1];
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
            pane.viewport.setImageRendering(pane.source.startsWith("Crop") ? "pixelated" : "auto");
            if (!live) {
                pane.viewport.setCompositeAvailable(Boolean(data.CompositeAvailable));
                const available = Boolean(data.PNG || data.ScalarLimits);
                pane.viewport.updateNavigation(data.Counts,available,data.Indices);
                const sameSize = pane.frame?.SourceSize.every((size,i) => size === data.SourceSize[i]);
                if (!sameSize || pane.frame.ViewportKey !== data.ViewportKey || data.LinkKey !== model.ImageID || !available) {
                    clearRegions(pane);
                }
            }
            // The dropdown and footer already identify the source and active item.
            let channel = "";
            if (pane.source === "Channels") {
                channel = String(data.Channel || "");
            } else if (data.DisplayDomain === "Intensity") {
                channel = list(model.Channels).find(item=>String(item.ID) === data.DisplayChannel)?.Name ||
                    (pane.source === "Input" ? String(data.Channel || "") : "");
            }
            const polarization = String(data.ExcitationPolarization || "");
            channel = [channel,polarization].filter(Boolean).join(" · ");
            const frame = {sourceSize:data.SourceSize,token:data.Token,file:data.ViewportKey,
                dimensions:data.Counts,indices:data.Indices,channel,type:String(data.BitDepth || ""),
                calibration:data.Calibration,integer:Boolean(data.Integer),composite:Boolean(data.Composite),
                colorbar:data.Colorbar};
            let outcome;
            if (data.ScalarLimits) {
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
            pane.limitsRevision++;
            request(pane);
        }
    });
    component.addEventListener("inspector",event => showImageInspectorDialog(event.Data.Title,list(event.Data.Nodes)));
    component.addEventListener("status",event => { byID("status").textContent = event.Data; });
    component.addEventListener("logHistory",event => consoleView.setHistory(list(event.Data)));
    component.addEventListener("logEntry",event => consoleView.append(event.Data));
    component.addEventListener("theme",event => applyHTMLTheme(document.documentElement,event.Data));

    function runCommand(id) {
        if (id.startsWith("preset:")) applyPreset(id.slice(7));
        else if (id === "link") {
            linked = !linked;
            shell.menuBar.setItem(id,{checked:linked});
            const pane = panes[active-1];
            if (linked && pane.viewport) linkViews(pane,pane.viewport.getView());
        } else send("command",id);
    }

    function updateMenu() {
        for (const id of ["close","importPolarization","importCalibration","export",
            "edit","groups","labels","channels","run","view","objects","runtime"]) {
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
        for (const id of ["fit","scan","montage"]) shell.menuBar.setItem(id,{enabled:Boolean(model.ObjectID)});
        for (const theme of list(model.Themes)) {
            shell.menuBar.setItem("theme:"+theme.ID,{checked:theme.ID === model.ThemeID});
        }
        shell.menuBar.setItem("theme:custom",{checked:model.ThemeID === "custom"});
    }

    updateModel();
    send("ready");
}


function workspaceMenus() {
    const command = (id,label,enabled=true) => ({id,label,enabled});
    const branch = (id,label,items) => ({id,label,items});
    const scope = (id,label) => branch("scope:"+id,label,["Project","Group","Image"].map(
        name => command(`objects:${id}:${name}`,`In ${name}`,false)));
    // The shell mounts before MATLAB sends project data. The preset and
    // theme catalogs are injected alongside the workspace script.
    return [
        branch("file","File",[
            command("new","New"),command("open","Open…"),command("close","Close"),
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
            command("montage","Intensity montage…",false)
        ]),
        branch("plot","Plot",[branch("objectPlots","Object",[
            command("fit","Intensity fit…",false),command("scan","Midline scan…",false)
        ])]),
        branch("settings","Settings",[
            branch("themes","GUI theme",[
                ...workspaceCatalog.Themes.map(theme => ({id:"theme:"+theme.ID,label:theme.Name,checked:false})),
                {id:"theme:custom",label:"Custom",checked:false},command("styles","Edit GUI styles…")
            ]),
            command("saveDefaults","Save as app defaults"),command("loadDefaults","Load app defaults")
        ]),
        branch("help","Help",[command("runtime","Runtime status…")])
    ];
}
