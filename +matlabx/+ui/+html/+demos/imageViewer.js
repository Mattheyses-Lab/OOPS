/*
matlabx - MATLAB utilities for app building, image display, and analysis.
Copyright (C) 2026 William Dean

This program is free software; you can redistribute it and/or modify it
under the terms of the GNU General Public License as published by the Free
Software Foundation; either version 2 of the License, or (at your option)
any later version.

This program is distributed in the hope that it will be useful, but WITHOUT
ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
FOR A PARTICULAR PURPOSE. See the GNU General Public License for more
details.

You should have received a copy of the GNU General Public License along
with this program. If not, see <https://www.gnu.org/licenses/>.
*/

function setup(htmlComponent) {
    // Use the shared catalog for the demo rails.
    for (const slot of document.querySelectorAll(".rail [data-icon]")) setHTMLIcon(slot,slot.dataset.icon);
    const byId = id => document.getElementById(id);
    const list = byId("image-list");
    const views = byId("views");
    const plots = setupViewerPlots(htmlComponent);
    const renderingModes = new Map([
        ["matlab-direct","MATLAB PNG"],
        ["browser-direct","Browser direct"],
        ["browser-progressive","Browser progressive"]
    ]);
    let renderingMode = imageViewerRenderingMode;
    let nextBlockID = 0;
    const blockReplies = new Map();
    const imageStack = createImage5DAdapter({
        foregroundBusy:() => panes.some(pane => pane.busy),
        requestBlock(request,signal) {
            return new Promise(resolve => {
                if (signal.aborted) { resolve(); return; }
                const id = ++nextBlockID;
                const finish = reply => {
                    blockReplies.delete(id);
                    signal.removeEventListener("abort",abort);
                    resolve(reply);
                };
                const abort = () => finish();
                blockReplies.set(id,finish);
                signal.addEventListener("abort",abort,{once:true});
                htmlComponent.sendEventToMATLAB("sampleBlock",{ ...request,id });
            });
        },
        onError:error => { byId("status").textContent = error.message; }
    });
    htmlComponent.addEventListener("sampleBlock",event => {
        const { ID,Planes,NextRow } = event.Data;
        blockReplies.get(ID)?.({planes:Planes,nextRow:NextRow});
    });
    const imageStyles = new Map();
    let activePane = 1;
    let filePreview = { message: "Open images from the File menu." };
    let adjustment;
    const displayEditor = byId("image-display-controls");
    const displayHome = displayEditor.parentElement;
    const display = createImageDisplayControls(displayEditor,{
        onChannel: c => {
            if (adjustment) adjustment.dirty = true;
            panes[activePane - 1].viewport.setChannel(c);
        },
        onStyle: (c,live = false) => {
            if (adjustment) adjustment.dirty = true;
            panes.filter(pane => pane.viewport.composite || pane.viewport.coordinates[0] === c)
                .forEach(pane => pane.requestPlane("",live));
        },
        onAuto: (c,method) => {
            if (adjustment) adjustment.dirty = true;
            const pane = panes[activePane - 1];
            if (pane.viewport.coordinates[0] === c) pane.requestPlane(method);
        },
        requestPreviews: entries => htmlComponent.sendEventToMATLAB("lutPreviews",entries)
    });
    const adjustPanel = document.createElement("div");
    adjustPanel.className = "image-adjust-panel";
    adjustPanel.tabIndex = -1;
    const adjustHeader = document.createElement("header");
    adjustHeader.className = "image-adjust-header";
    const adjustTitle = document.createElement("strong");
    adjustTitle.textContent = "Adjust image";
    adjustHeader.append(adjustTitle);
    const adjustFooter = document.createElement("footer");
    adjustFooter.className = "image-adjust-footer";
    for (const [label,apply] of [["Cancel",false],["Apply",true]]) {
        const button = document.createElement("button");
        button.type = "button";
        button.textContent = label;
        if (apply) button.dataset.apply = "";
        button.addEventListener("click",() => {
            if (!adjustment) return;
            adjustment.applied = apply;
            adjustment.close();
        });
        adjustFooter.append(button);
    }
    adjustPanel.append(adjustHeader,adjustFooter);
    function openAdjust(pane, close) {
        imageAction(pane,"activate");
        const file = filePreview;
        const viewport = panes[pane - 1].viewport;
        const channel = viewport.coordinates[0];
        const revert = display.beginPreview();
        const session = { close, applied:false, dirty:false };
        adjustment = session;
        // Move the editor so the sidebar and flyout share the same display state.
        adjustFooter.before(displayEditor);
        return {
            element:adjustPanel,
            close() {
                adjustment = undefined;
                display.closePopups();
                displayHome.append(displayEditor);
                if (!session.applied && filePreview === file && revert(session.dirty)) {
                    for (const item of panes) item.discardAdjustmentPreview();
                    const channelChanged = channel !== viewport.coordinates[0];
                    viewport.setChannel(channel);
                    for (const item of panes) {
                        if (!channelChanged || item.viewport !== viewport) item.requestPlane();
                    }
                }
            }
        };
    }

    const overlayFields = document.querySelectorAll("#overlay-panel input, #overlay-panel select");

    const decorationChecks = [...document.querySelectorAll("[data-decoration]")];
    const decorationFields = [...document.querySelectorAll("#decorations-panel input:not([data-decoration])")];

    function imageAction(pane, action) {
        const changed = activePane !== pane;
        activePane = pane;
        display.focusChannel(panes[pane - 1].viewport.coordinates[0]);
        if (changed) {
            panes[pane - 1].restoreDisplay();
            syncDecorationControls();
        }
        switch (action) {
            case "properties":
            case "metadata": {
                // The sidebar and modal use the same image data already in the browser.
                const data = htmlComponent.Data;
                if (data?.Selected) {
                    const properties = action === "properties";
                    showImageInspectorDialog(properties ? "Image properties" : "Image metadata",
                        properties ? data.Properties : data.Metadata);
                }
                break;
            }
            case "color":
            case "lut":
                display.mode(action);
                break;
            case "decorationChanged": syncDecorationControls(); break;
        }
    }

    // Each pane keeps its own viewport and C/Z/T indices.
    const initialContent = ["image", "histogram", "scatter", "violin", "image", "histogram", "scatter", "violin"];
    const panes = initialContent.map((initial, index) => {
        const node = byId("pane-template").content.firstElementChild.cloneNode(true);
        const select = node.querySelector("[data-content]");
        const imageHost = node.querySelector(".image-host");
        const plotView = node.querySelector(".plot-view");
        const pane = index + 1;
        const viewport = createImageViewport(imageHost, coordinates => {
            if (pane === activePane) {
                display.waitForHistogram();
                display.focusChannel(coordinates[0]);
            }
            requestPlane();
        }, pixel => htmlComponent.sendEventToMATLAB("pixelValue", { pane, ...pixel }),
        action => imageAction(pane,action),{
            hiddenContextActions:["channelDisplay.color","channelDisplay.lut"],
            onAdjustImage: (_,close) => openAdjust(pane,close),
            onOutput: request => htmlComponent.sendEventToMATLAB("svgOutput",request),
            getChannelDisplayMode: ({ indices }) => display.settings(indices[0]).mode,
            onOutputError: error => { byId("status").textContent = error.message; }
        });
        const imagePresentation = imageStack.attach(viewport);
        const plot = plots.createPlot(plotView, pane);
        let sequence = 0;
        let inFlight = 0;
        let discardThrough = 0;
        let requestedRevision = 0;
        let queued = false;
        let nextAuto = "";
        let nextLive = false;
        let lastDisplay;
        let requestedMode;
        let requestedLive;
        let activeSampleKey;
        let mountedSampleKey;
        let browserKind;
        let browserParameters;

        function clearSampleSource() {
            imagePresentation.invalidate();
            activeSampleKey = mountedSampleKey = undefined;
            browserKind = browserParameters = undefined;
        }

        function requestPlane(auto = "", live = false) {
            if (select.value !== "image" || node.hidden || !filePreview.dimensions?.length) return;
            if (auto) nextAuto = auto;
            nextLive = live;
            if (inFlight) {
                queued = true;
                return;
            }
            const indices = viewport.coordinates;
            const composite = viewport.composite;
            const sampleKey = JSON.stringify([renderingMode,filePreview.token,indices,composite]);
            if (sampleKey !== activeSampleKey) {
                clearSampleSource();
                activeSampleKey = sampleKey;
            }
            const settings = display.settings(indices[0],nextAuto);
            if (nextLive && !nextAuto && settings.limits?.length === 2 && browserKind) {
                if (browserKind === "scalar" && imagePresentation.update({ limits:settings.limits })) return;
                if (browserKind === "composite") {
                    const focused = "C"+indices[0];
                    const parameters = { ...browserParameters,focused,channels:browserParameters.channels.map(channel =>
                        channel.name === focused ? { ...channel,limits:settings.limits } : channel) };
                    if (imagePresentation.update(parameters)) return;
                }
            }
            requestedMode = renderingMode;
            requestedLive = nextLive;
            inFlight = ++sequence;
            requestedRevision = display.revision(indices[0]);
            htmlComponent.sendEventToMATLAB("filePlane", {
                pane, sequence: inFlight, indices, file: filePreview.file,
                display: { ...settings, live: nextLive },
                renderer:renderingMode, sampleKey, hasSamples:mountedSampleKey === sampleKey,
                composite,
                components: composite ? Array.from({length:filePreview.dimensions[0]},(_,i) =>
                    display.settings(i+1,i+1 === indices[0] ? nextAuto : "")) : []
            });
            nextAuto = "";
            nextLive = false;
        }

        function showFile(preview) {
            clearSampleSource();
            inFlight = 0;
            queued = false;
            nextAuto = "";
            nextLive = false;
            lastDisplay = undefined;
            viewport.setComposite(false,false);
            viewport.setCompositeAvailable(preview.canComposite);
            viewport.updateNavigation(preview.dimensions?.length ? preview.dimensions : [1, 1, 1],
                Boolean(preview.dimensions?.length), [1, 1, 1]);
            return imagePresentation.present({ frame:preview,mask:preview.maskPNG || null }).then(state => {
                if (state === "stale" || filePreview !== preview) return state;
                lastDisplay = { indices: [1, 1, 1], histogram: preview.histogram, colorbar: preview.colorbar,
                    limits: preview.colorbar?.limits, revision: 0, plotHistogram: preview.plotHistogram };
                return state;
            });
        }

        function restoreDisplay() {
            if (select.value !== "image" || !lastDisplay ||
                !lastDisplay.indices.every((value,i) => value === viewport.coordinates[i])) return;
            display.result(lastDisplay.indices[0],lastDisplay.limits,lastDisplay.colorbar,
                lastDisplay.auto,lastDisplay.revision,lastDisplay.histogram);
            plots.setHistogram(lastDisplay.plotHistogram || []);
        }

        function chooseContent() {
            const showImage = select.value === "image";
            imageHost.hidden = !showImage;
            plotView.hidden = showImage;
            plot.setMode(showImage ? "" : select.value);
            if (!showImage) clearSampleSource();
            if (showImage) {
                const preview = filePreview;
                showFile(preview).then(state => {
                    if (filePreview !== preview || state === "stale") return;
                    if (state === "ready" && (display.followsPlane() || renderingMode !== "matlab-direct")) requestPlane();
                    else if (pane === activePane) restoreDisplay();
                });
            }
        }

        select.value = initial;
        select.setAttribute("aria-label", `Pane ${index + 1} content`);
        createHTMLDropdown(select,select.getAttribute("aria-label"));
        node.hidden = index > 0;
        views.append(node);
        select.addEventListener("change", chooseContent);
        chooseContent();
        return {
            node, select, viewport, requestPlane, showFile,
            get busy() { return Boolean(inFlight || queued); },
            switchRenderer() {
                clearSampleSource();
                inFlight = 0;
                queued = false;
                nextAuto = "";
                nextLive = false;
                requestPlane();
            },
            restoreDisplay,
            discardAdjustmentPreview() {
                discardThrough = inFlight;
                nextAuto = "";
            },
            refreshLayout() {
                if (select.value === "image") viewport.refreshSize();
                else plot.request();
            },
            receivePlane(data) {
                if (data.Sequence !== inFlight) return;
                inFlight = 0;
                const refresh = queued;
                queued = false;
                if (select.value !== "image" || data.File !== filePreview.file) return;
                if (data.Sequence <= discardThrough) {
                    if (refresh) requestPlane(nextAuto,nextLive);
                    return;
                }
                const { PNG: png, Colorbar: colorbar, Message: message, Token: token, Indices: indices } = data;
                // Skip superseded planes, but show completed contrast previews of the current plane.
                if (refresh && (Boolean(data.Composite) !== viewport.composite ||
                    !indices.every((value,i) => value === viewport.coordinates[i]))) {
                    requestPlane(nextAuto,nextLive);
                    return;
                }
                const revision = requestedRevision;
                const mode = requestedMode;
                const key = activeSampleKey;
                const live = requestedLive;
                const preview = filePreview;
                const info = display.channel(indices[0]);
                const frame = { png, colorbar, message, token, indices, dimensions:filePreview.dimensions,
                    sourceSize:data.SourceSize, calibration:filePreview.calibration,
                    file:filePreview.file, name:filePreview.name, type:info?.BitDepth, channel:info?.TitleName,
                    channelColor:info?.Scalar ? preview.colorTints?.[display.settings(indices[0]).color] : undefined,
                    integer:info?.Integer, composite:Boolean(data.Composite) };
                const current = () => filePreview === preview && mode === renderingMode &&
                    key === activeSampleKey && select.value === "image" && !node.hidden;
                function stage(name) {
                    byId("status").textContent = `${renderingModes.get(mode)} · ${name}`;
                    htmlComponent.sendEventToMATLAB("renderStage",{mode,stage:name,pane});
                }
                let presentation;
                const kind = String(data.BrowserKind ?? "");
                if (!kind) {
                    presentation = imagePresentation.present({ frame });
                    if (mode !== "matlab-direct") stage(png ? "PNG fallback for this source" : message);
                } else {
                    const parameters = kind === "scalar" ? { limits:data.Limits,lut:data.LUT } :
                        kind === "composite" ? {
                            focused:String(data.BrowserParameters.focused),
                            channels:[data.BrowserParameters.channels].flat().map(channel => ({
                                ...channel,name:String(channel.name)
                            }))
                        } : {};
                    browserKind = kind;
                    browserParameters = parameters;
                    const names = [data.PlaneNames].flat().map(String);
                    if (imagePresentation.update(parameters)) {
                        presentation = Promise.resolve("ready");
                    } else if (mode === "browser-progressive" && live) {
                        presentation = imagePresentation.preview(frame);
                    } else {
                        const browser = kind === "scalar" ? {type:"scalar",parameters} :
                            {type:"rendered",parameters,frame:demoBrowserRenderer(kind,key,parameters)};
                        if (mode === "browser-direct") {
                            const records = data.BrowserPlanes ?? {};
                            const record = name => ({
                                samples:String(records[name]?.samples ?? ""),
                                sampleType:String(records[name]?.sampleType ?? "")
                            });
                            if (kind === "scalar") browser.frame = { ...parameters,...record("Scalar") };
                            else browser.frame.planes = Object.fromEntries(names.map(name =>
                                [name,{key:name,revision:key,...record(name)}]));
                        }
                        const onUpgrade = () => {
                            if (current()) { mountedSampleKey = key; stage("Full resolution"); }
                        };
                        presentation = imagePresentation.present({ mode,frame,browser,
                            progressive:mode === "browser-progressive" ? {
                                scope:String(preview.token),key,identities:Object.fromEntries(names.map(name=>[name,key+":"+name])),
                                request:{pane,file:preview.file,key},isCurrent:current,onUpgrade
                            } : undefined
                        }).then(state => {
                            if (state === "ready" && current()) {
                                if (mode === "browser-direct") onUpgrade();
                                else if (mountedSampleKey !== key) stage("Loading full resolution…");
                            }
                            return state;
                        });
                    }
                }
                presentation.then(state => {
                    if (state === "error" && current()) {
                        stage(imageHost.querySelector(".image-viewport-message").textContent);
                    }
                    if (state === "stale" || state === "error" || !current()) return;
                    lastDisplay = { indices, histogram: data.DisplayHistogram, colorbar, limits: data.Limits,
                        revision, auto: data.Auto, plotHistogram: data.Histogram };
                    if (pane === activePane) { restoreDisplay(); syncDecorationControls(); }
                });
                if (refresh) requestPlane(nextAuto,nextLive);
            }
        };
    });

    function syncDecorationControls() {
        const viewport = panes[activePane - 1].viewport;
        for (const input of decorationChecks) input.checked = viewport.decorations[input.dataset.decoration];
        const calibration = viewport.calibration();
        byId("scale-calibration").value = calibration?.Value
            ? `${Number(calibration.Value.toPrecision(5))} ${calibration.Unit} / px`
            : "No pixel calibration available.";
    }

    function updateDecorationStyle() {
        if (decorationFields.some(input => !input.validity.valid)) return;
        const value = id => byId(id).value;
        const background = (key,opacity) => value(key) + Math.round(Number(value(opacity))*255).toString(16).padStart(2,"0");
        const style = {
            indicatorSize: Number(value("indicator-size")),
            indicatorBackground: background("indicator-background","indicator-opacity"),
            colorbarWidth: Number(value("colorbar-width")),
            colorbarBackground: background("colorbar-background","colorbar-opacity"),
            pixelSize: Number(value("scale-pixel")), pixelUnit: value("scale-unit").trim(),
            scaleLength: Number(value("scale-length")), scaleColor: value("scale-color"),
            scaleWidth: Number(value("scale-width")),
            infoSize: Number(value("info-size")), infoColor: value("info-color"),
            infoBackground: background("info-background","info-opacity")
        };
        panes.forEach(pane => pane.viewport.setDecorationStyle(style));
        syncDecorationControls();
    }

    for (const input of decorationFields) input.addEventListener("input",updateDecorationStyle);
    for (const input of decorationChecks) input.addEventListener("change",() => {
        panes[activePane - 1].viewport.setDecoration(input.dataset.decoration,input.checked);
    });
    updateDecorationStyle();
    createHTMLDropdown(byId("overlay-handle-shape"),"Handle shape");
    for (const input of document.querySelectorAll('input[type="color"]')) createHTMLColorPicker(input);

    htmlComponent.addEventListener("filePlane", event => {
        panes[event.Data.Pane - 1]?.receivePlane(event.Data);
    });
    htmlComponent.addEventListener("pixelValue", event => {
        panes[event.Data.Pane - 1]?.viewport.showPixel(event.Data);
    });
    htmlComponent.addEventListener("lutPreviews",event => display.previews(event.Data));
    for (const input of overlayFields) {
        input.addEventListener("input", () => {
            if (Array.from(overlayFields).some(field => !field.validity.valid || !field.value)) return;
            const value = name => byId(`overlay-${name}`).value;
            const appearance = prefix => ({
                stroke: value(prefix + "stroke"), width: Number(value(prefix + "width")),
                fill: Number(value(prefix + "fill"))
            });
            const style = {
                ...appearance(""), handleSize: Number(value("handle-size")), handleShape: value("handle-shape"),
                handleColor: value("handle-color"), handleBorder: value("handle-border"),
                activateOnSelection: byId("overlay-activate").checked,
                useHoverStyle: byId("overlay-use-hover").checked,
                selected: appearance("selected-"), hover: appearance("hover-")
            };
            for (const pane of panes) pane.viewport.roi.setStyle(style);
        });
    }
    byId("overlay-clear").addEventListener("click", () => panes[activePane - 1].viewport.roi.clearSelection());
    byId("overlay-delete").addEventListener("click", () => panes[activePane - 1].viewport.roi.deleteSelection());

    const themes = new Map(imageViewerThemeMenu.map(theme => [`theme:${theme.ID}`,theme]));
    const shell = createAppShell(document,panes.map(pane => pane.node),{
        menuBar:{
            menus:[{ id:"file", label:"File", items:[
                { id:"open", label:"Open Images…" },
                { separator:true },
                { id:"export", label:"Export", items:[
                    { id:"save", label:"Save Image As…", enabled:false }
                ] }
            ] },{ id:"settings", label:"Settings", items:[
                { id:"image-rendering", label:"Image rendering", items:[...renderingModes].map(([id,label]) => ({
                    id,label,checked:id === renderingMode
                })) },
                { id:"themes", label:"Themes", items:[...themes].flatMap(([id,theme]) => {
                    const choice = { id, label:theme.Name, checked:theme.ID === "startup" };
                    return theme.ID === "startup" ? [choice,{ separator:true }] : [choice];
                }) }
            ] }],
            onCommand(id) {
                if (renderingModes.has(id)) {
                    if (id === renderingMode) return;
                    renderingMode = id;
                    htmlComponent.sendEventToMATLAB("rendererMode",id);
                    imageStack.reset();
                    for (const mode of renderingModes.keys()) shell.menuBar.setItem(mode,{checked:mode === id});
                    byId("status").textContent = renderingModes.get(id);
                    panes.forEach(pane => pane.switchRenderer());
                    return;
                }
                const theme = themes.get(id);
                if (!theme) {
                    htmlComponent.sendEventToMATLAB(id,null);
                    return;
                }
                applyHTMLTheme(document.documentElement,theme.Appearance);
                for (const item of themes.keys()) shell.menuBar.setItem(item,{ checked:item === id });
            }
        },
        onLayoutChange({ visible, revealed }) {
            if (!visible.includes(activePane)) imageAction(visible[0],"activate");
            visible.forEach(id => panes[id-1].refreshLayout());
            if (display.followsPlane() || renderingMode !== "matlab-direct") {
                revealed.forEach(id => panes[id-1].requestPlane());
            }
        }
    });
    shell.setLayout("single");

    list.addEventListener("change", () => {
        display.waitForHistogram();
        htmlComponent.sendEventToMATLAB("select", list.selectedIndex + 1);
    });

    function render() {
        const data = htmlComponent.Data;
        if (!data || !Array.isArray(data.Files)) return;

        list.replaceChildren(...data.Files.map(name => new Option(name)));
        list.selectedIndex = data.Selected - 1;
        const name = data.Files[list.selectedIndex] || "";
        const dimensions = data.Dimensions.join(" × ");
        const saved = imageStyles.get(data.Selected);
        const styles = display.load(data.Channels, data.LUTs, data.ColorNames, data.ColorTints, saved);
        if (data.ImagePNG) imageStyles.set(data.Selected, styles);
        const info = display.channel(1);
        renderImageInspector(byId("image-properties-tree"),data.Properties);
        renderImageInspector(byId("image-metadata-tree"),data.Metadata);
        byId("status").textContent = data.Message || (name ? `${name} · ${dimensions}` : "No image selected");
        byId("count").textContent = `${data.Files.length} ${data.Files.length === 1 ? "image" : "images"}`;
        shell.menuBar.setItem("save",{ enabled:Boolean(data.ImagePNG) });
        const preview = {
            png: data.ImagePNG, maskPNG: data.MaskPNG, name, message: data.Message || "Open images from the File menu.",
            token: data.Token, file: data.Selected, sourceSize:data.Dimensions,
            dimensions: data.PlaneCounts, indices: [1, 1, 1], colorbar: data.Colorbar,
            type: info?.BitDepth, channel: info?.TitleName, integer: info?.Integer, histogram: data.DisplayHistogram,
            channelColor: info?.Scalar ? data.ColorTints?.[info.Color] : undefined, colorTints: data.ColorTints,
            plotHistogram: data.Histogram, calibration: data.Calibration, canComposite:data.CanComposite
        };
        filePreview = preview;
        const visibleImages = panes.filter(pane => !pane.node.hidden && pane.select.value === "image");
        if (!visibleImages.length) {
            display.result(1,info?.Limits,data.Colorbar,false,undefined,data.DisplayHistogram);
            plots.setHistogram(data.Histogram || []);
        } else if (!visibleImages.includes(panes[activePane - 1])) {
            activePane = panes.indexOf(visibleImages[0]) + 1;
        }
        for (const pane of panes.filter(candidate => candidate.select.value === "image")) {
            pane.showFile(preview).then(state => {
                if (state === "stale" || pane.select.value !== "image" || filePreview !== preview) return;
                if ((saved || display.followsPlane() || renderingMode !== "matlab-direct") && state === "ready") pane.requestPlane();
                else if (pane === panes[activePane - 1]) {
                    pane.restoreDisplay();
                    syncDecorationControls();
                }
                // Report the active image pane, since hidden panes also predecode.
                if (pane !== panes[activePane - 1] || pane.node.hidden) return;
                const { image } = pane.viewport;
                const bounds = image.getBoundingClientRect();
                htmlComponent.sendEventToMATLAB("previewStatus", {
                    state, name, selected: data.Selected,
                    imageWidth: image.naturalWidth, imageHeight: image.naturalHeight,
                    displayWidth: bounds.width, displayHeight: bounds.height
                });
            });
        }
    }

    htmlComponent.addEventListener("DataChanged", render);
    render();
    setupViewerLog(htmlComponent);
}

// Draw opaque RGB bytes or add LUT-mapped scalar channels in double precision,
// matching the demo's MATLAB merge. Retain indices for unchanged channel limits.
function demoBrowserRenderer(kind,sourceKey,parameters) {
    if (kind === "rgb") return {
        sourceKey, parameters,
        render({planes:{Red,Green,Blue},rgba}) {
            for (let i=0, offset=0; i<Red.length; i++, offset+=4) {
                rgba[offset]=Red[i]; rgba[offset+1]=Green[i]; rgba[offset+2]=Blue[i]; rgba[offset+3]=255;
            }
        },
        readPixel({planes:{Red,Green,Blue},index}) {
            return `[${Red[index]}, ${Green[index]}, ${Blue[index]}]`;
        }
    };

    const indicesFor = createImage5DTransformCache();
    return {
        sourceKey, parameters,
        render({planes,parameters:{channels},rgba}) {
            const mapped = channels.map(({name,limits:[low,high],map})=>({
                map, indices:indicesFor(planes[name],JSON.stringify([low,high,map.length]),samples =>
                    Uint8Array.from(samples,value => {
                        const normalized = (value-low)/(high-low);
                        return Math.round(Math.min(1,Math.max(0,normalized))*(map.length-1)) || 0;
                    }))
            }));
            for (let i=0, offset=0; offset<rgba.length; i++, offset+=4) {
                let red=0, green=0, blue=0;
                for (const {map,indices} of mapped) {
                    const rgb=map[indices[i]];
                    red+=rgb[0]; green+=rgb[1]; blue+=rgb[2];
                }
                rgba[offset]=Math.round(255*Math.min(1,red));
                rgba[offset+1]=Math.round(255*Math.min(1,green));
                rgba[offset+2]=Math.round(255*Math.min(1,blue));
                rgba[offset+3]=255;
            }
        },
        readPixel({planes,parameters,index}) { return planes[parameters.focused]?.[index]; }
    };
}
