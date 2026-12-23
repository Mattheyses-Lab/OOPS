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
with this program. If not, see <https:/**
 * Mount a Plotly renderer and MATLABX toolbar in a pane-owned element.
 * setSource(id, build) installs a synchronous provider returning {traces,
 * layout, config?, interactions?, interactionRevision?, toolbar?,
 * toolbarPlacement?, lockExportAspectRatio?, contextActions?}. The provider receives {revision},
 * a reset token that can be included in per-axis uirevision values.
 * A stable source ID preserves navigation across refreshes. Reset increments
 * the token without writing limits back to the provider.
 *
 * options.onEvent(name,event) receives native Plotly click, hover, selection
 * and relayout payloads. options.onToolbarPlacement(value) can persist
 * placement externally. Without it, the host keeps a pane-local override.
 */
function createPlotHost(view, options = {}) {
    const listeners = new AbortController();
    const { signal } = listeners;
    view.classList.add("plot-view");
    view.innerHTML = '<div class="plot-frame"><div class="plot"></div></div><p class="plot-status" aria-live="polite"></p>';
    const graph = view.querySelector(".plot");
    const frame = view.querySelector(".plot-frame");
    const status = view.querySelector(".plot-status");
    let source;
    let current;
    const hiddenContextActions = new Set(options.hiddenContextActions);
    let placementOverride;
    let pending = false;
    let drawFrame;
    let queued = false;
    let modeRevision = 0;
    let viewRevision = 0;
    let dragOverride;

    // Keep toolbar interactions local to this pane.
    const toolbar = document.createElement("div");
    toolbar.className = "plot-toolbar";
    toolbar.setAttribute("role","group");
    toolbar.setAttribute("aria-label","Plot navigation");
    const tools = [
        ["zoom","Zoom","toolbar-zoom"], ["pan","Pan","toolbar-pan"], ["select","Box select","toolbar-marquee"],
        ["lasso","Lasso select","toolbar-lasso"], ["reset","Reset view","toolbar-reset-view"]
    ];
    function runTool(action) {
        if (action === "reset") viewRevision++;
        else dragOverride = { mode:action, revision:current.interactionRevision };
        request();
    }

    function supportsTool(action) {
        return action === "reset" || (current?.interactions ?? ["zoom","pan"]).includes(action);
    }

    function dragMode() {
        const mode = dragOverride?.revision === current.interactionRevision ? dragOverride?.mode : undefined;
        return mode ?? current.layout?.dragmode ?? false;
    }

    function toolbarPlacement() {
        return placementOverride ?? current?.toolbarPlacement ?? "docked";
    }

    const buttons = tools.map(([action,label,icon]) => {
        const button = document.createElement("button");
        button.type = "button";
        button.className = "viewport-icon-button";
        button.title = label;
        button.setAttribute("aria-label",label);
        const artwork = document.createElement("span");
        setHTMLIcon(artwork,icon);
        button.append(artwork);
        button.addEventListener("click", () => runTool(action));
        toolbar.append(button);
        return button;
    });
    function getExportSize() {
        if (signal.aborted || !source || typeof graph.on !== "function") throw new Error("No plot is ready to export.");
        return { width:graph.layout.width, height:graph.layout.height };
    }

    async function renderPlotSVG(size = getExportSize()) {
        signal.throwIfAborted();
        const url = await Plotly.toImage(graph,{ format:"svg", ...size });
        signal.throwIfAborted();
        const comma = url.indexOf(",");
        const payload = url.slice(comma+1);
        const markup = url.slice(0,comma).endsWith(";base64")
            ? new TextDecoder().decode(Uint8Array.from(atob(payload),byte => byte.charCodeAt(0)))
            : decodeURIComponent(payload);
        const svg = new DOMParser().parseFromString(markup,"image/svg+xml").documentElement;
        // Plotly inserts an unclassified, full-canvas paper rectangle first.
        // Remove that object while retaining the separate axes fill and clipping.
        const paper = svg.firstElementChild;
        if (paper?.localName === "rect" && !paper.hasAttribute("class") &&
            paper.getAttribute("x") === "0" && paper.getAttribute("y") === "0" &&
            paper.getAttribute("width") === svg.getAttribute("width") &&
            paper.getAttribute("height") === svg.getAttribute("height")) {
            paper.remove();
        }
        // Hidden axes can leave move-only paths at the canvas origin. Illustrator
        // imports these as selectable anchors and includes them in the bounds.
        for (const axis of svg.querySelectorAll("path.xlines-above, path.ylines-above, path.xlines-below, path.ylines-below")) {
            const geometry = axis.getAttribute("d")?.trim();
            if (!geometry || geometry === "M0,0") axis.remove();
        }
        return { svg, bounds:measurePlotArtwork(svg) };
    }

    async function prepareExport() {
        const canvas = getExportSize();
        const base = await renderPlotSVG(canvas);
        const size = { width:Math.max(1,Math.ceil(base.bounds.width)), height:Math.max(1,Math.ceil(base.bounds.height)) };
        return {
            size,
            async render(target, locked, physicalScale) {
                if (physicalScale !== undefined) {
                    // Plotly lays out typography at 96 CSS px per inch. Resize
                    // that layout first, then scale it only for the output DPI.
                    const logical = { width:target.width/physicalScale,height:target.height/physicalScale };
                    const frame = {
                        width:Math.max(10,Math.min(16384,Math.floor(logical.width+canvas.width-size.width))),
                        height:Math.max(10,Math.min(16384,Math.floor(logical.height+canvas.height-size.height)))
                    };
                    for (let attempt=0; attempt<5; attempt++) {
                        const artwork = await renderPlotSVG(frame);
                        const excessWidth = artwork.bounds.width-logical.width;
                        const excessHeight = artwork.bounds.height-logical.height;
                        if (excessWidth <= 0.05 && excessHeight <= 0.05) {
                            return sizePlotArtwork(artwork,target,locked,physicalScale);
                        }
                        const width = Math.max(10,frame.width-Math.ceil(Math.max(0,excessWidth)));
                        const height = Math.max(10,frame.height-Math.ceil(Math.max(0,excessHeight)));
                        if (width === frame.width && height === frame.height) break;
                        Object.assign(frame,{ width,height });
                    }
                    throw new RangeError("The plot does not fit at these dimensions with physical style sizes preserved.");
                }
                // Locked exports scale the measured artwork as a whole. For
                // free sizing, lay out the axes again at the requested aspect.
                const artwork = locked || (target.width === size.width && target.height === size.height)
                    ? base : await renderPlotSVG({
                        width:Math.max(1,Math.min(16384,target.width + canvas.width-size.width)),
                        height:Math.max(1,Math.min(16384,target.height + canvas.height-size.height))
                    });
                return sizePlotArtwork(artwork,target,locked);
            }
        };
    }

    const output = createSVGOutput(toolbar,async () => {
        const snapshot = await prepareExport();
        return snapshot.render(snapshot.size,true);
    },{
        ...options, signal, prepareExport,
        lockExportAspectRatio:() => current?.lockExportAspectRatio ?? options.lockExportAspectRatio ?? false
    },"plot");
    const toolbarStrip = addScrollableToolbar(toolbar,{ signal });
    view.prepend(toolbar);

    // Keep the popup outside the pane so it can extend past the plot bounds.
    const menu = document.createElement("div");
    menu.className = "plot-context-menu menu-popup";
    menu.setAttribute("role","menu");
    menu.setAttribute("aria-label","Plot actions");
    menu.hidden = true;
    document.body.append(menu);
    frame.tabIndex = 0;
    frame.setAttribute("aria-label","Plot area");

    function closeMenu(restoreFocus = false) {
        menu.hidden = true;
        if (restoreFocus) frame.focus({ preventScroll:true });
    }

    function openMenu(event) {
        if (!current) return;
        event.preventDefault();
        const placement = toolbarPlacement();
        const actions = tools.filter(([action]) => supportsTool(action))
            .map(([action,label]) => [action,label, () => runTool(action),
                action === "reset" ? undefined : action === dragMode()]);
        actions.unshift(...output.menuActions,null);
        const placementChoices = [
            ["toolbarAbovePlot","Toolbar above plot","docked"],
            ["toolbarOnPlot","Toolbar on plot","overlay"]
        ];
        actions.push(null,...placementChoices.map(([id,label,value]) => [id,label, () => {
            if (toolbarPlacement() === value) return;
            if (options.onToolbarPlacement) options.onToolbarPlacement(value);
            else placementOverride = value;
            request();
        },placement === value]));
        for (const { id,label,run,separator,visible = true } of current.contextActions ?? []) {
            if (visible) actions.push(separator ? null : [id,label,run]);
        }
        const entries = visibleContextMenuEntries(actions,hiddenContextActions);
        if (!entries.length) { closeMenu(); return; }
        menu.replaceChildren(...entries.map(entry => {
            if (!entry) return contextMenuSeparator();
            const [id,label,run,checked] = entry;
            const button = document.createElement("button");
            button.type = "button";
            button.setAttribute("role",checked === undefined ? "menuitem" : "menuitemradio");
            if (checked !== undefined) button.setAttribute("aria-checked",checked);
            if (id) button.dataset.menuId = id;
            button.textContent = label;
            button.addEventListener("click", () => { closeMenu(true); run(); });
            return button;
        }));
        menu.hidden = false;
        const bounds = frame.getBoundingClientRect();
        const x = event.clientX || bounds.left + 12;
        const y = event.clientY || bounds.top + 12;
        menu.style.left = `${Math.max(0,Math.min(x,innerWidth-menu.offsetWidth))}px`;
        menu.style.top = `${Math.max(0,Math.min(y,innerHeight-menu.offsetHeight))}px`;
        menu.firstElementChild.focus();
    }
    frame.addEventListener("contextmenu",openMenu,{ capture:true,signal });
    document.addEventListener("pointerdown",event => {
        if (!menu.contains(event.target)) closeMenu();
    },{ signal });
    menu.addEventListener("focusout",event => {
        if (!menu.contains(event.relatedTarget)) closeMenu();
    });
    menu.addEventListener("keydown",event => {
        if (event.key === "Escape") { event.preventDefault(); closeMenu(true); }
        if (!["ArrowUp","ArrowDown"].includes(event.key)) return;
        const items = [...menu.querySelectorAll("button:not(:disabled)")];
        const index = items.indexOf(document.activeElement);
        const step = event.key === "ArrowUp" ? -1 : 1;
        items[(index + step + items.length) % items.length].focus();
        event.preventDefault();
    });

    function updateToolbar() {
        const floating = toolbarPlacement() === "overlay";
        toolbar.classList.toggle("is-hover", current.toolbar === "hover");
        toolbar.hidden = current.toolbar === "hide";
        buttons.forEach((button,index) => {
            const action = tools[index][0];
            button.hidden = !supportsTool(action);
            if (action !== "reset") button.setAttribute("aria-pressed",action === dragMode());
        });
        toolbarStrip.setOverlay(floating);
    }

    function request() {
        if (signal.aborted || queued) return;
        queued = true;
        if (!pending) drawFrame = requestAnimationFrame(draw);
    }

    async function draw() {
        drawFrame = undefined;
        queued = false;
        if (signal.aborted || !source || !frame.clientWidth || !frame.clientHeight) return;
        if (!window.Plotly) {
            status.textContent = "The plot renderer could not load.";
            return;
        }

        pending = true;
        try {
            const revision = `${modeRevision}:${viewRevision}`;
            const spec = source.build({ revision });
            if (signal.aborted) return;
            current = spec;
            updateToolbar();
            const style = getComputedStyle(view);
            const foreground = style.getPropertyValue("--plot-foreground").trim() || "#262626";
            const background = style.getPropertyValue("--plot-background").trim() || "#fff";
            const layout = current.layout ?? {};
            view.style.backgroundColor = layout.paper_bgcolor ?? background;
            status.textContent = "";
            const initialized = typeof graph.on === "function";
            await Plotly.react(graph,current.traces ?? [],{
                // A named font keeps text editable in desktop SVG importers.
                font:{ color:foreground, family:"Arial" },
                paper_bgcolor:background, plot_bgcolor:background,
                margin:{ l:52, r:18, t:56, b:46 },
                uirevision:revision,
                ...layout,
                width:frame.clientWidth, height:frame.clientHeight,
                dragmode:dragMode()
            },{ ...current.config, displaylogo:false, displayModeBar:false });
            if (!signal.aborted && !initialized) {
                for (const name of ["click","hover","unhover","selected","deselect","relayout"]) {
                    graph.on(`plotly_${name}`,event => { if (!signal.aborted) options.onEvent?.(name,event); });
                }
            }
        } catch (error) {
            if (!signal.aborted) status.textContent = `Could not draw plot: ${error.message}`;
        } finally {
            pending = false;
            // An in-flight Plotly render can still attach resources to the graph.
            if (signal.aborted) purge();
            else if (queued) drawFrame = requestAnimationFrame(draw);
        }
    }

    const observer = new ResizeObserver(request);
    observer.observe(frame);

    function purge() {
        window.Plotly?.purge(graph);
    }

    function dispose() {
        if (signal.aborted) return;
        listeners.abort();
        observer.disconnect();
        cancelAnimationFrame(drawFrame);
        queued = false;
        source = current = undefined;
        menu.remove();
        toolbar.remove();
        frame.remove();
        status.remove();
        if (!pending) purge();
    }
    return {
        request, dispose,
        setContextActionVisible(id, visible) {
            if (visible) hiddenContextActions.delete(id);
            else hiddenContextActions.add(id);
            if (!menu.hidden) closeMenu(true);
        },
        setSource(id, build) {
            if (signal.aborted) return;
            if (id !== source?.id) {
                closeMenu();
                current = undefined;
                dragOverride = undefined;
                placementOverride = undefined;
                modeRevision++;
            }
            source = build ? { id, build } : undefined;
            toolbar.hidden = !source;
            request();
        },
        resetView() { viewRevision++; request(); },
        toSVG:output.toSVG, copySVG:output.copySVG, exportSVG:output.exportSVG, exportGraphic:output.exportGraphic,
        // Export the last completed render using Plotly's format and size options.
        toImage(options) { return Plotly.toImage(graph,options); }
    };
}

// Measure painted geometry in SVG coordinates, limiting clipped marks to
// the rectangular clip regions Plotly uses for its Cartesian subplots.
function measurePlotArtwork(svg) {
    const width = Number(svg.getAttribute("width"));
    const height = Number(svg.getAttribute("height"));
    const canvas = { left:0,top:0,right:width,bottom:height };
    Object.assign(svg.style,{ position:"fixed",left:"0",top:"0",opacity:"0",pointerEvents:"none" });
    document.body.append(svg);
    try {
        const inverse = svg.getScreenCTM().inverse();
        let bounds;

        function extent(box, matrix, padding = 0) {
            const corners = [
                [box.x-padding,box.y-padding], [box.x+box.width+padding,box.y-padding],
                [box.x-padding,box.y+box.height+padding], [box.x+box.width+padding,box.y+box.height+padding]
            ].map(([x,y]) => new DOMPoint(x,y).matrixTransform(matrix));
            return { left:Math.min(...corners.map(p => p.x)), top:Math.min(...corners.map(p => p.y)),
                right:Math.max(...corners.map(p => p.x)), bottom:Math.max(...corners.map(p => p.y)) };
        }
        function intersect(a,b) {
            return { left:Math.max(a.left,b.left),top:Math.max(a.top,b.top),
                right:Math.min(a.right,b.right),bottom:Math.min(a.bottom,b.bottom) };
        }

        function clipRectangle(element, style) {
            const id = /#([^)"']+)/.exec(style.clipPath)?.[1];
            if (!id) return null;
            const region = svg.querySelector(`clipPath#${CSS.escape(id)} > rect:only-child`);
            if (!region || region.parentElement.getAttribute("clipPathUnits") === "objectBoundingBox") return null;
            return extent(region.getBBox(),inverse.multiply(element.getScreenCTM()));
        }

        // Illustrator can count clip rectangles toward placement bounds. A
        // polar plot can have redundant clips on both the circle and the wedges.
        for (const group of svg.querySelectorAll(".shape-group[clip-path], .overplot .xy[clip-path]")) {
            const clip = clipRectangle(group,getComputedStyle(group));
            const paths = [...group.querySelectorAll("path")];
            if (!clip || !paths.length || group.querySelector("rect,circle,ellipse,line,polyline,polygon,text,image,use")) continue;
            const contained = paths.every(path => {
                const style = getComputedStyle(path);
                if (style.vectorEffect === "non-scaling-stroke" || style.filter !== "none" ||
                    [style.markerStart,style.markerMid,style.markerEnd].some(marker => marker !== "none")) return false;
                const padding = style.stroke === "none" ? 0 :
                    (parseFloat(style.strokeWidth) || 0)*Math.max(1,parseFloat(style.strokeMiterlimit) || 1)/2;
                const box = extent(path.getBBox(),inverse.multiply(path.getScreenCTM()),padding);
                return box.left >= clip.left && box.top >= clip.top && box.right <= clip.right && box.bottom <= clip.bottom;
            });
            if (contained) {
                group.removeAttribute("clip-path");
            }
        }
        const markup = svg.outerHTML;
        for (const clip of svg.querySelectorAll("clipPath.plotclip, clipPath.axesclip")) {
            if (!markup.includes(`#${clip.id}`)) clip.remove();
        }

        function visit(element, clip) {
            if (element.matches("defs, clipPath, mask, style, metadata")) return;
            const style = getComputedStyle(element);
            if (style.display === "none" || style.visibility === "hidden" || Number(style.opacity) === 0) return;
            const region = clipRectangle(element,style);
            if (region) clip = intersect(clip,region);
            if (element.matches("path, rect, circle, ellipse, line, polyline, polygon, text, image, use")) {
                const stroke = style.stroke !== "none" && Number(style.strokeOpacity) > 0;
                const fill = style.fill !== "none" && Number(style.fillOpacity) > 0;
                if (!stroke && !fill && !element.matches("image, use")) return;
                const box = intersect(clip,extent(element.getBBox(),inverse.multiply(element.getScreenCTM()),
                    stroke ? (parseFloat(style.strokeWidth) || 0)/2 : 0));
                if (box.right <= box.left || box.bottom <= box.top) return;
                bounds = bounds ? { left:Math.min(bounds.left,box.left),top:Math.min(bounds.top,box.top),
                    right:Math.max(bounds.right,box.right),bottom:Math.max(bounds.bottom,box.bottom) } : box;
            } else for (const child of element.children) visit(child,clip);
        }

        for (const child of svg.children) visit(child,canvas);
        const { left,top,right,bottom } = bounds ?? canvas;
        return { x:left,y:top,width:right-left,height:bottom-top };
    } finally {
        svg.remove();
        for (const property of ["position","left","top","opacity","pointer-events"]) svg.style.removeProperty(property);
    }
}

// Write the artwork transform explicitly so imported path dimensions agree
// with the output size even in editors that discard empty canvas margins.
function sizePlotArtwork({ svg,bounds }, size, locked, physicalScale) {
    const { width,height } = size;
    let sx = width/bounds.width, sy = height/bounds.height;
    if (physicalScale !== undefined) sx = sy = physicalScale;
    else if (locked) sx = sy = Math.min(sx,sy);
    const x = (width-bounds.width*sx)/2 - bounds.x*sx;
    const y = (height-bounds.height*sy)/2 - bounds.y*sy;
    const artwork = document.createElementNS(svg.namespaceURI,"g");
    artwork.setAttribute("transform",`matrix(${sx} 0 0 ${sy} ${x} ${y})`);
    // Clone the snapshot so repeatedly saving it cannot compound transforms.
    const output = svg.cloneNode(false);
    artwork.append(...[...svg.childNodes].map(node => node.cloneNode(true)));
    output.append(artwork);
    output.setAttribute("width",width);
    output.setAttribute("height",height);
    output.setAttribute("viewBox",`0 0 ${width} ${height}`);
    return new XMLSerializer().serializeToString(output);
}
