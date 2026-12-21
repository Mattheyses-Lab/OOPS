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

/**
 * Mount an image viewport with browser-local navigation and overlays.
 * Plane and pixel callbacks request MATLAB data; the app returns frames via
 * showImage and replies via showPixel. Callbacks are optional for static
 * images. onAction receives properties, metadata, color, lut, activate,
 * decorationChanged, and maskChanged. Plane requests include {composite} as their second
 * argument. options.onViewChange receives normalized views, and
 * options.onBoundaryStateChange receives registered boundary IDs.
 * options.imageRendering selects "auto", "pixelated", or "smooth".
 * options.contextActions supplies additional actions for the image menu.
 */
function createImageViewport(parent, onPlaneChange = () => {}, onPixel = () => {},
    onAction = () => {}, options = {}) {
    const root = document.createElement("div");
    root.className = "image-viewport";
    root.innerHTML = `
        <div class="image-viewport-toolbar" role="group" aria-label="Image navigation">
            <div data-group="view"></div>
            <button data-action="pan" class="viewport-icon-button" title="Pan" aria-label="Pan" aria-pressed="false"><span aria-hidden="true" data-icon="toolbar-pan"></span></button>
            <div data-group="selection"></div>
            <div data-group="drawing"></div>
            <div data-group="decorations"></div>
            <button type="button" data-action="mask" class="viewport-icon-button" aria-label="Mask" aria-pressed="false" hidden><span data-icon="toolbar-mask" aria-hidden="true"></span></button>
        </div>
        <output class="image-viewport-top-info" hidden></output>
        <div class="image-viewport-body">
            <div class="image-viewport-scroll" aria-label="Image viewport" tabindex="0">
                <div class="image-viewport-stage">
                    <img class="image-viewport-picture" alt="" draggable="false" hidden>
                    <svg class="image-viewport-rois" aria-label="Image overlays"></svg>
                </div>
            </div>
            <p class="image-viewport-message" role="status"></p>
            <output class="image-viewport-bottom-info" hidden></output>
            <div class="image-viewport-overlays" hidden>
                <div class="image-viewport-map" aria-hidden="true">
                    <div class="image-viewport-bounds"><div class="image-viewport-visible"></div></div>
                </div>
                <div class="image-viewport-colorbar" aria-label="Intensity colorbar" hidden>
                    <div class="image-viewport-labels"><span></span><span></span></div>
                    <div class="image-viewport-gradient"></div>
                </div>
                <div class="image-scale-bar" hidden aria-label="Physical scale">
                    <span></span><div></div>
                </div>
            </div>
        </div>
        <div class="image-context-menu menu-popup" role="menu" aria-label="Image actions" hidden></div>`;
    parent.append(root);
    const find = selector => root.querySelector(selector);
    const scroll = find(".image-viewport-scroll");
    const body = find(".image-viewport-body");
    const toolbar = find(".image-viewport-toolbar");
    const drawingLayer = find(".image-viewport-rois");
    // App-owned layers share the image viewBox beneath the editable ROI layer.
    const layers = new Map();
    const image = find("img");
    const message = find(".image-viewport-message");
    const overlays = find(".image-viewport-overlays");
    const bounds = find(".image-viewport-bounds");
    const visible = find(".image-viewport-visible");
    const colorbar = find(".image-viewport-colorbar");
    const topInfo = find(".image-viewport-top-info");
    const bottomInfo = find(".image-viewport-bottom-info");
    const map = find(".image-viewport-map");
    const scaleBar = find(".image-scale-bar");
    const panButton = find('[data-action="pan"]');
    let activeTool = "select";
    const selectTools = [["marquee","Marquee","toolbar-marquee"],["lasso","Lasso","toolbar-lasso"]];
    const drawTools = [["line","Line","toolbar-line"],["rect","Rectangle","toolbar-rectangle"],["circle","Circle","toolbar-circle"],
        ["polygon","Polygon","toolbar-polygon"],["point","Point","toolbar-point"],["square","Square","toolbar-square"]];
    const contextMenu = find(".image-context-menu");
    // Keep the flyout beside its parent popup so it can extend beyond the menu bounds.
    const contextSubmenu = document.createElement("div");
    contextSubmenu.className = "image-context-menu menu-popup";
    contextSubmenu.setAttribute("role","menu");
    contextSubmenu.hidden = true;
    contextMenu.after(contextSubmenu);
    let submenuTrigger = null;
    const maskButton = find('[data-action="mask"]');
    let contextActions = options.contextActions;
    let maskURL;
    let maskPNG;
    let maskRevision = 0;
    let maskEnabled = true;
    let maskToolVisible = true;

    let size = [0, 0];
    let scale = 1;
    let fit = true;
    let imageRendering = "auto";
    let space = false;
    let pan = false;
    let drag;
    let cancelLoad = () => {};
    let planeNavigation = false;
    let compositeAvailable = false;
    let composite = false;
    let frame = {};
    let pixel;
    let sample;
    let pendingPixel;
    let requestedPixel;
    let planePending = false;
    let roiNeedsLayout = false;
    const decorations = { colorbar: true, info: true, indicator: true, scale: false };
    let decorationTool = "colorbar";
    let decorationStyle = {};
    let nextLookup = 0;
    let lookupTimer;
    const coordinates = [1, 1, 1];
    const counts = [1, 1, 1];
    const roi = createImageOverlays(drawingLayer,scroll,image,() => pan || space,options.onBoundaryStateChange);
    let publishedView;
    let viewFrame;

    function getView() {
        const picture = image.getBoundingClientRect();
        if (image.hidden || !picture.width || !picture.height || !scroll.clientWidth || !scroll.clientHeight) return;
        const bounds = scroll.getBoundingClientRect();
        const normalized = value => Math.min(1,Math.max(0,value));
        return { fit, scale, center:[
            normalized((bounds.left + scroll.clientWidth/2 - picture.left)/picture.width),
            normalized((bounds.top + scroll.clientHeight/2 - picture.top)/picture.height)
        ] };
    }

    function publishView() {
        const state = getView();
        if (!state) return;
        const key = JSON.stringify(state);
        if (key !== publishedView) {
            publishedView = key;
            options.onViewChange?.(state);
        }
    }

    function setView(state, notify = false) {
        if (!getView()) return;
        const { fit: useFit, scale: next, center } = state;
        if (!Number.isFinite(next) || next <= 0 || !center?.every(Number.isFinite) || center.length !== 2) return;
        setZoom(next,Boolean(useFit));
        if (!useFit) {
            const picture = image.getBoundingClientRect();
            const bounds = scroll.getBoundingClientRect();
            scroll.scrollLeft += picture.left + center[0]*picture.width - bounds.left - scroll.clientWidth/2;
            scroll.scrollTop += picture.top + center[1]*picture.height - bounds.top - scroll.clientHeight/2;
        }
        updateIndicator();
        if (!notify) publishedView = JSON.stringify(getView());
    }

    function setLayer(id, element) {
        layers.get(id)?.remove();
        layers.delete(id);
        if (!element) return;
        element.classList.add("image-viewport-layer");
        element.setAttribute("viewBox",`0 0 ${size[0]} ${size[1]}`);
        drawingLayer.before(element);
        layers.set(id,element);
    }

    function activate() { onAction("activate"); }

    function updateMask() {
        const shown = Boolean(maskURL && maskEnabled);
        // Apply alpha only to the displayed image. ROI and layer geometry stay in source space.
        image.style.maskImage = shown ? `url("${maskURL}")` : "";
        maskButton.hidden = !maskURL || !maskToolVisible;
        maskButton.title = shown ? "Hide mask" : "Show mask";
        maskButton.setAttribute("aria-pressed",shown);
        updateIndicator();
    }

    function setMaskVisible(visible) {
        maskEnabled = Boolean(visible);
        updateMask();
    }

    function toggleMask() {
        setMaskVisible(!maskEnabled);
        onAction("maskChanged");
    }
    maskButton.addEventListener("click",() => {
        toggleMask();
        focusFromPointer();
    });

    function replaceMask(url, png) {
        const previous = maskURL;
        maskURL = url;
        maskPNG = png;
        updateMask();
        if (previous) URL.revokeObjectURL(previous);
    }

    async function setMask(png) {
        const revision = ++maskRevision;
        if (!png) {
            replaceMask(undefined);
            return true;
        }
        if (image.hidden) throw new Error("Display an image before setting its mask.");
        // Decode before replacing the current mask, and reject mismatched geometry.
        const bytes = Uint8Array.from(atob(png),byte => byte.charCodeAt(0));
        const url = URL.createObjectURL(new Blob([bytes],{ type:"image/png" }));
        try {
            const mask = new Image();
            mask.src = url;
            await mask.decode();
            if (revision !== maskRevision) return false;
            if (mask.naturalWidth !== size[0] || mask.naturalHeight !== size[1]) {
                throw new RangeError("Mask dimensions must match the source image.");
            }
            replaceMask(url,png);
            return true;
        } finally {
            if (maskURL !== url) URL.revokeObjectURL(url);
        }
    }

    for (const node of root.querySelectorAll("[data-icon]")) setHTMLIcon(node,node.dataset.icon);

    const groups = [];
    function toolGroup(node, label, tools, apply) {
        node.className = "viewport-tool-group";
        const primary = document.createElement("button");
        const toggle = document.createElement("button");
        const menu = document.createElement("div");
        primary.className = "viewport-icon-button";
        toggle.className = "viewport-menu-toggle";
        toggle.type = primary.type = "button";
        toggle.setAttribute("aria-label",label);
        toggle.setAttribute("aria-haspopup","menu");
        const chevron = document.createElement("span");
        setHTMLIcon(chevron,"toolbar-open-options");
        toggle.append(chevron);
        menu.className = "viewport-tool-menu";
        menu.setAttribute("role","menu");
        let current = tools[0];
        function paint(button, item, withLabel) {
            const icon = document.createElement("span");
            icon.setAttribute("aria-hidden","true");
            if (item[2] instanceof Node) {
                icon.dataset.icon = "";
                icon.append(item[2].cloneNode(true));
            } else setHTMLIcon(icon,item[2]);
            button.replaceChildren(icon);
            if (withLabel) button.append(item[1]);
            button.title = item[1];
            button.setAttribute("aria-label",item[1]);
        }
        function open(value) {
            menu.hidden = !value;
            toggle.setAttribute("aria-expanded",value);
        }
        function use(item) {
            current = item;
            paint(primary,item,false);
            open(false);
            apply(item[0]);
            focusFromPointer();
        }
        for (const item of tools) {
            const row = document.createElement("button");
            row.type = "button";
            row.setAttribute("role","menuitem");
            row.dataset.toolOption = item[0];
            paint(row,item,true);
            row.addEventListener("click",() => use(item));
            menu.append(row);
        }
        node.append(primary,toggle,menu);
        paint(primary,current,false);
        open(false);
        toggle.addEventListener("click",() => {
            const show = menu.hidden;
            groups.forEach(group => group.close());
            open(show);
            if (show) menu.firstElementChild.focus();
        });
        primary.addEventListener("click",() => use(current));
        menu.addEventListener("keydown",event => {
            if (event.key === "Escape") { open(false); toggle.focus(); event.preventDefault(); }
            if (!["ArrowUp","ArrowDown"].includes(event.key)) return;
            const rows = Array.from(menu.children);
            const index = rows.indexOf(document.activeElement);
            rows[(index + rows.length + (event.key === "ArrowUp" ? -1 : 1)) % rows.length].focus();
            event.preventDefault();
        });
        document.addEventListener("pointerdown",event => { if (!node.contains(event.target)) open(false); });
        const group = {
            close: () => open(false),
            update(value, pressed) {
                const item = tools.find(entry => entry[0] === value);
                if (item) {
                    current = item;
                    paint(primary,item,false);
                }
                primary.setAttribute("aria-pressed",pressed);
            }
        };
        groups.push(group);
        return group;
    }

    const viewGroup = toolGroup(find('[data-group="view"]'),"Zoom presets",
        [["fit","Fit image","toolbar-fit-image"],["actual","Actual size","toolbar-actual-size"]],
        value => setZoom(value === "fit" ? scale : 1,value === "fit"));
    const selectGroup = toolGroup(find('[data-group="selection"]'),"Selection tools",selectTools,chooseTool);
    const drawGroup = toolGroup(find('[data-group="drawing"]'),"Drawing tools",drawTools,chooseTool);
    const decorationTools = [["colorbar","Colorbar","toolbar-colorbar"],["info","Pixel Info","toolbar-pixel-info"],
        ["indicator","Viewport indicator","toolbar-viewport-indicator"],["scale","Scale bar","toolbar-scale-bar"]];
    const decorationGroup = toolGroup(find('[data-group="decorations"]'),"Decorations",decorationTools,toggleDecoration);

    function setDecoration(name,value) {
        decorations[name] = value;
        decorationTool = name;
        decorationGroup.update(name,value);
        syncDecorationChecks();
        setColorbar(frame.colorbar);
        updateIndicator();
        if (!decorations.info) clearPixel();
        onAction("decorationChanged");
    }

    function toggleDecoration(name) {
        setDecoration(name,!decorations[name]);
    }

    function syncDecorationChecks() {
        const menu = toolbar.querySelector('[data-group="decorations"] .viewport-tool-menu');
        for (const row of menu.children) {
            row.setAttribute("role","menuitemcheckbox");
            row.setAttribute("aria-checked",decorations[row.dataset.toolOption]);
        }
    }

    function setDecorationStyle(options) {
        decorationStyle = options;
        const variables = {
            "--indicator-width": `${options.indicatorSize}px`,
            "--viewport-indicator-background": options.indicatorBackground,
            "--colorbar-width": `${options.colorbarWidth}px`,
            "--viewport-colorbar-background": options.colorbarBackground,
            "--viewport-info-background": options.infoBackground,
            "--viewport-info-color": options.infoColor,
            "--viewport-info-size": `${options.infoSize}px`,
            "--viewport-scale-color": options.scaleColor,
            "--viewport-scale-width": `${options.scaleWidth}px`
        };
        for (const [name,value] of Object.entries(variables)) root.style.setProperty(name,value);
        updateIndicator();
    }

    function calibration() {
        if (decorationStyle.pixelSize > 0 && decorationStyle.pixelUnit) {
            return { Value: decorationStyle.pixelSize, Unit: decorationStyle.pixelUnit };
        }
        return frame.calibration;
    }

    function updateScaleBar(visibleWidth) {
        const calibrationData = calibration();
        scaleBar.hidden = !decorations.scale || !calibrationData?.Value || !calibrationData.Unit;
        if (scaleBar.hidden) return;
        const available = Math.max(0, Math.min(150, visibleWidth * 0.35));
        const maxLength = available / scale * calibrationData.Value;
        if (!maxLength) { scaleBar.hidden = true; return; }
        const power = 10 ** Math.floor(Math.log10(maxLength));
        const automatic = power * ([5,2,1].find(value => value*power <= maxLength) || 1);
        const length = decorationStyle.scaleLength > 0 ? decorationStyle.scaleLength : automatic;
        const width = length / calibrationData.Value * scale;
        scaleBar.hidden = width > visibleWidth-12;
        scaleBar.style.width = `${width}px`;
        scaleBar.firstElementChild.textContent = `${Number(length.toPrecision(5))} ${calibrationData.Unit}`;
    }

    function chooseTool(value) {
        activeTool = value;
        pan = false;
        roi.setMode(value);
        syncCursor();
    }

    function closeSubmenu() {
        submenuTrigger?.setAttribute("aria-expanded","false");
        submenuTrigger = null;
        contextSubmenu.hidden = true;
    }

    function closeContext(restoreFocus = false) {
        closeSubmenu();
        contextMenu.hidden = true;
        if (restoreFocus) focusFromPointer();
    }
    scroll.addEventListener("contextmenu", event => {
        event.preventDefault();
        const boundaryID = event.target.closest("[data-boundary]")?.dataset.boundary ?? null;
        activate();
        if (image.hidden) return;
        // Describe the displayed frame and the hit target before opening the menu.
        const picture = image.getBoundingClientRect();
        const point = picture.width && picture.height
            ? [(event.clientX-picture.left)*size[0]/picture.width,(event.clientY-picture.top)*size[1]/picture.height]
            : null;
        const context = {
            file:frame.file, indices:[...(frame.indices ?? coordinates)], composite:Boolean(frame.composite),
            boundaryID,
            imagePoint:point && point.every((value,index) => value >= 0 && value < size[index]) ? point : null
        };
        const sections = [
            ["Image", []],
            ["View", [["Fit image", () => setZoom(scale,true)], ["Actual size", () => setZoom(1,false)],
                [toolbar.parentElement === body ? "Dock toolbar above viewport" : "Place toolbar on image",
                    () => setToolbarPlacement(toolbar.parentElement === body ? "docked" : "overlay")],
                [pan ? "Disable pan" : "Enable pan", () => panButton.click()],
                ...(maskURL ? [[maskEnabled ? "Hide mask" : "Show mask",toggleMask]] : []),
                ...decorationTools.map(([value,label]) =>
                    [`${decorations[value] ? "Hide" : "Show"} ${label.toLowerCase()}`, () => toggleDecoration(value)])]],
            ["Select", selectTools.map(([value,label]) => [label, () => chooseTool(value)])],
            ["Draw", drawTools.map(([value,label]) => [label, () => chooseTool(value)])],
            ["Overlays", [["Select all",roi.selectAll], ["Deselect all",roi.clearSelection],
                ["Invert selection",roi.invertSelection], ["Delete selected",roi.deleteSelected,roi.canDeleteSelected()],
                ["Delete all",roi.deleteAll,roi.canDeleteAll()]]],
            ["Channel display", [
                ...(compositeAvailable ? [[composite ? "Show single channel" : "Show composite (⌘⇧M)",
                    () => setComposite(!composite)]] : []),
                ["Use channel color", () => onAction("color")], ["Use LUT", () => onAction("lut")]
            ]]
        ];
        // Resolve context-specific actions at open time, then retain this hit
        // context for the command even if focus moves before it runs.
        const contributions = typeof contextActions === "function" ? contextActions(context) : contextActions;
        for (const { label,run,section = "Actions",enabled = true,visible = true } of contributions ?? []) {
            if (!visible) continue;
            // Keep contributions targeting the previous built-in group names in their corresponding flyouts.
            const titleForSection = { Selection:"Select", Drawing:"Draw", Decorations:"View" };
            const target = Object.hasOwn(titleForSection,section) ? titleForSection[section] : section;
            let group = sections.find(([title]) => title === target);
            if (!group) {
                group = [target,[]];
                sections.push(group);
            }
            group[1].push([label,() => run(context),enabled]);
        }
        closeSubmenu();
        // Keep image information directly accessible at the bottom of the menu.
        const [,imageActions] = sections[0];
        const command = ([label,run,enabled = true]) => {
            const button = document.createElement("button");
            button.type = "button";
            button.setAttribute("role","menuitem");
            button.disabled = !enabled;
            button.textContent = label;
            button.addEventListener("click", () => { closeContext(true); run(); });
            return button;
        };
        const direct = [...imageActions,
            ...output.menuActions,
            ["Properties", () => onAction("properties")],
            ["Metadata", () => onAction("metadata")]
        ].map(command);
        for (const button of direct) {
            button.addEventListener("pointerenter", event => {
                if (event.pointerType !== "touch") closeSubmenu();
            });
        }
        const branches = sections.slice(1).map(([title,actions]) => {
            const button = document.createElement("button");
            button.type = "button";
            button.setAttribute("role","menuitem");
            button.setAttribute("aria-haspopup","menu");
            button.setAttribute("aria-expanded","false");
            button.textContent = title;
            const show = focus => {
                if (submenuTrigger !== button) {
                    closeSubmenu();
                    submenuTrigger = button;
                    button.setAttribute("aria-expanded","true");
                    contextSubmenu.setAttribute("aria-label",title);
                    contextSubmenu.replaceChildren(...actions.map(command));
                    contextSubmenu.hidden = false;
                    // Overlap the parent border so the pointer can cross without a gap.
                    const bounds = contextMenu.getBoundingClientRect();
                    const right = bounds.right - 1;
                    const x = right + contextSubmenu.offsetWidth <= document.documentElement.clientWidth
                        ? right : bounds.left - contextSubmenu.offsetWidth + 1;
                    positionPopup(contextSubmenu,x,button.getBoundingClientRect().top);
                }
                if (focus) contextSubmenu.querySelector("button:not(:disabled)")?.focus();
            };
            button.addEventListener("pointerenter", event => {
                if (event.pointerType !== "touch") show(false);
            });
            button.addEventListener("click", () => show(true));
            button.addEventListener("keydown", event => {
                if (event.key !== "ArrowRight") return;
                event.preventDefault();
                show(true);
            });
            return button;
        });
        contextMenu.replaceChildren(...branches,...direct);
        const rect = scroll.getBoundingClientRect();
        contextMenu.hidden = false;
        positionPopup(contextMenu,event.clientX || rect.left + 12,event.clientY || rect.top + 12);
        contextMenu.querySelector("button:not(:disabled)")?.focus();
    });

    // Keep arrow navigation in the focused popup and return to the trigger on Left or Escape.
    for (const popup of [contextMenu,contextSubmenu]) {
        popup.addEventListener("keydown", event => {
            const inSubmenu = popup === contextSubmenu;
            if (inSubmenu && ["ArrowLeft","Escape"].includes(event.key)) {
                const trigger = submenuTrigger;
                closeSubmenu();
                trigger?.focus();
            } else if (event.key === "Escape") {
                closeContext(true);
            } else if (["ArrowUp","ArrowDown","Home","End"].includes(event.key)) {
                const buttons = Array.from(popup.querySelectorAll("button:not(:disabled)"));
                const index = buttons.indexOf(document.activeElement);
                const next = event.key === "Home" ? buttons[0] : event.key === "End" ? buttons.at(-1)
                    : buttons[(index + buttons.length + (event.key === "ArrowUp" ? -1 : 1)) % buttons.length];
                if (!inSubmenu) closeSubmenu();
                next?.focus();
            } else return;
            event.preventDefault();
            event.stopPropagation();
        });
    }
    function dismissContext(event) {
        if (contextMenu.hidden) return;
        if (!contextMenu.contains(event.target) && !contextSubmenu.contains(event.target)) closeContext();
    }
    document.addEventListener("pointerdown",dismissContext);
    document.addEventListener("focusin",dismissContext);

    // Move the existing toolbar so its controls and listeners survive a placement change.
    function setToolbarPlacement(placement) {
        if (placement === "overlay") body.append(toolbar);
        else root.prepend(toolbar);
        toolbar.classList.toggle("is-overlay", placement === "overlay");
        if (image.hidden) updateIndicator();
        else refreshSize();
    }

    function updateIndicator() {
        const floatingToolbar = toolbar.parentElement === body;
        toolbar.hidden = floatingToolbar && image.hidden;
        output.setVisible(!image.hidden);
        overlays.hidden = image.hidden;
        topInfo.hidden = image.hidden;
        bottomInfo.hidden = image.hidden || !decorations.info;
        map.hidden = !decorations.indicator;
        if (overlays.hidden) {
            publishedView = undefined;
            return;
        }
        if (options.onViewChange && viewFrame === undefined) {
            viewFrame = requestAnimationFrame(() => {
                viewFrame = undefined;
                publishView();
            });
        }
        const picture = image.getBoundingClientRect();
        const view = scroll.getBoundingClientRect();
        if (!picture.width || !picture.height) return;

        // Anchor overlays to the intersection of the displayed image and the viewport.
        const left = Math.max(view.left, picture.left);
        const top = Math.max(view.top, picture.top);
        const right = Math.min(picture.right, view.left + scroll.clientWidth);
        const bottom = Math.min(picture.bottom, view.top + scroll.clientHeight);
        if (floatingToolbar) {
            toolbar.style.top = `${top - view.top + 4}px`;
            const desiredLeft = right - view.left - toolbar.offsetWidth - 4;
            toolbar.style.left = `${Math.max(0,desiredLeft)}px`;
        }
        overlays.style.setProperty("--image-toolbar-height", floatingToolbar ? `${toolbar.offsetHeight}px` : "0px");
        Object.assign(overlays.style, {
            left: `${left - view.left}px`, top: `${top - view.top}px`,
            width: `${Math.max(0,right - left)}px`, height: `${Math.max(0,bottom - top)}px`
        });
        const x = (left - picture.left) / picture.width;
        const y = (top - picture.top) / picture.height;
        const w = Math.max(0,right - left) / picture.width;
        const h = Math.max(0,bottom - top) / picture.height;
        const mapWidth = decorationStyle.indicatorSize || 66;
        const miniature = Math.min((mapWidth - 10) / size[0], (mapWidth - 24) / size[1]);
        updateScaleBar(right-left);
        bounds.style.width = `${size[0] * miniature}px`;
        bounds.style.height = `${size[1] * miniature}px`;
        Object.assign(visible.style, {
            left: `${100 * x}%`, top: `${100 * y}%`,
            width: `${100 * w}%`, height: `${100 * h}%`
        });
    }

    function updateImageRendering() {
        const pixelated = imageRendering === "pixelated" ||
            (imageRendering === "auto" && !fit && scale >= 2);
        image.classList.toggle("is-pixelated", pixelated);
    }

    function setImageRendering(mode) {
        if (!["auto","pixelated","smooth"].includes(mode)) {
            throw new RangeError(`Unknown image rendering mode: ${mode}`);
        }
        imageRendering = mode;
        updateImageRendering();
    }

    function refreshSize() {
        if (!size[0] || !scroll.clientWidth || !scroll.clientHeight) return;
        if (fit) scale = Math.min(scroll.clientWidth / size[0], scroll.clientHeight / size[1]);
        const width = `${scale * size[0]}px`;
        const height = `${scale * size[1]}px`;
        const resized = image.style.width !== width || image.style.height !== height;
        if (resized) {
            image.style.width = width;
            image.style.height = height;
        }
        updateImageRendering();
        updateBottomInfo();
        viewGroup.update(fit ? "fit" : scale === 1 ? "actual" : "",fit || scale === 1);
        if (resized || roiNeedsLayout) {
            roi.render();
            roiNeedsLayout = false;
        }
        updateIndicator();
    }

    function setZoom(next, useFit, clientX, clientY) {
        if (image.hidden) {
            fit = useFit;
            scale = next;
            scroll.classList.toggle("is-fit", fit);
            viewGroup.update(fit ? "fit" : scale === 1 ? "actual" : "",fit || scale === 1);
            return;
        }
        const view = scroll.getBoundingClientRect();
        const targetX = clientX ?? view.left + scroll.clientWidth / 2;
        const targetY = clientY ?? view.top + scroll.clientHeight / 2;
        const before = image.getBoundingClientRect();
        const x = Math.max(0, Math.min(1, (targetX - before.left) / before.width));
        const y = Math.max(0, Math.min(1, (targetY - before.top) / before.height));

        fit = useFit;
        scale = next;
        scroll.classList.toggle("is-fit", fit);
        refreshSize();
        if (!fit) {
            const after = image.getBoundingClientRect();
            scroll.scrollLeft += after.left + x * after.width - targetX;
            scroll.scrollTop += after.top + y * after.height - targetY;
        }
        updateIndicator();
    }

    scroll.classList.add("is-fit");
    let resizeFrame;
    new ResizeObserver(() => {
        cancelAnimationFrame(resizeFrame);
        resizeFrame = requestAnimationFrame(refreshSize);
    }).observe(scroll);
    scroll.addEventListener("scroll", updateIndicator, { passive: true });

    scroll.addEventListener("wheel", event => {
        if (image.hidden || (!event.altKey && !event.shiftKey)) return;
        const mode = event.deltaMode;
        const unit = mode === 1 ? 16 : mode === 2 ? scroll.clientHeight : 1;
        if (event.altKey) {
            event.preventDefault();
            const delta = Math.max(-500, Math.min(500, event.deltaY * unit));
            setZoom(Math.max(0.02, Math.min(64, scale * Math.exp(-delta * 0.003))),
                false, event.clientX, event.clientY);
        } else if (scroll.scrollWidth > scroll.clientWidth) {
            event.preventDefault();
            scroll.scrollLeft += (event.deltaX || event.deltaY) * unit;
        }
    }, { passive: false });

    function syncCursor() {
        scroll.classList.toggle("can-pan", pan || space);
        scroll.classList.toggle("is-panning", Boolean(drag));
        scroll.classList.toggle("is-drawing", !pan && !space && activeTool !== "select");
        panButton.setAttribute("aria-pressed", pan);
        selectGroup.update(activeTool,!pan && selectTools.some(item => item[0] === activeTool));
        drawGroup.update(activeTool,!pan && drawTools.some(item => item[0] === activeTool));
        updateBottomInfo();
    }
    panButton.addEventListener("click", () => {
        pan = !pan;
        syncCursor();
        scroll.focus({ preventScroll: true });
    });

    function focusFromPointer() {
        // Track how focus was acquired so keyboard users retain a focus indicator.
        scroll.dataset.pointerFocus = "";
        if (document.activeElement !== scroll && contextMenu.hidden) scroll.focus({ preventScroll: true });
        activate();
    }
    scroll.addEventListener("pointerenter", event => {
        if (event.pointerType !== "touch" && !event.buttons) focusFromPointer();
    });
    scroll.addEventListener("pointerdown", event => {
        focusFromPointer();
        if (event.button !== 0 || !(space || pan) || image.hidden) return;
        event.preventDefault();
        drag = { x: event.clientX, y: event.clientY, left: scroll.scrollLeft, top: scroll.scrollTop };
        scroll.setPointerCapture(event.pointerId);
        syncCursor();
    });
    scroll.addEventListener("pointermove", event => {
        if (event.pointerType !== "touch" && !event.buttons && document.activeElement !== scroll) {
            focusFromPointer();
        }
        if (!drag) return;
        scroll.scrollLeft = drag.left + drag.x - event.clientX;
        scroll.scrollTop = drag.top + drag.y - event.clientY;
    });
    function endDrag() { drag = undefined; syncCursor(); }
    for (const event of ["pointerup", "pointercancel", "lostpointercapture"]) {
        scroll.addEventListener(event, endDrag);
    }
    function clearSpace() { space = false; endDrag(); }
    scroll.addEventListener("blur", () => {
        delete scroll.dataset.pointerFocus;
        clearSpace();
    });
    window.addEventListener("blur", clearSpace);

    function updateTopInfo() {
        const indices = frame.indices || coordinates;
        const dimensions = frame.dimensions || counts;
        const axes = ["C", "Z", "T"].flatMap((name, i) => dimensions[i] > 1 ? [`${name} ${indices[i]}/${dimensions[i]}`] : []);
        const channel = frame.composite ? "Composite" : frame.channel;
        topInfo.value = [frame.name, `${size[0]} × ${size[1]}`, frame.type, channel, ...axes].filter(Boolean).join(" · ");
    }

    function updateBottomInfo() {
        // Keep each returned value paired with its own coordinates while the cursor moves.
        const position = sample ? `(${sample.X}, ${sample.Y}) ${sample.Value}`
            : pixel ? `(${pixel[0]}, ${pixel[1]})` : "";
        const hints = {
            select: "Shift-click to select multiple overlays",
            polygon: "Click vertices · Enter to finish",
            marquee: "Drag a rectangle · Shift to add",
            lasso: "Drag around overlays · Shift to add"
        };
        const hint = pan || space ? "Click and drag to pan" : hints[activeTool];
        bottomInfo.value = [position, `Zoom ${Math.round(100 * scale)}%`, hint].filter(Boolean).join(" · ");
    }

    function updateNavigation(dimensions, enabled, indices = coordinates) {
        dimensions.forEach((value, i) => {
            counts[i] = value;
            coordinates[i] = Math.min(indices[i], value);
        });
        planeNavigation = enabled;
        updateTopInfo();
    }

    function setCoordinate(index, value) {
        const next = Math.max(1, Math.min(counts[index], value));
        if (next === coordinates[index]) return;
        coordinates[index] = next;
        requestPlane();
    }

    function requestPlane() {
        planePending = true;
        clearPixel();
        onPlaneChange(coordinates.slice(),{ composite });
    }

    function setComposite(enabled, notify = true) {
        const next = Boolean(enabled) && compositeAvailable;
        if (next === composite) return;
        composite = next;
        if (notify) requestPlane();
    }

    function clearPixel() {
        pixel = undefined;
        sample = undefined;
        pendingPixel = undefined;
        clearTimeout(lookupTimer);
        lookupTimer = undefined;
        updateBottomInfo();
    }

    function requestPixel() {
        lookupTimer = undefined;
        if (!pendingPixel || requestedPixel) return;
        nextLookup = performance.now() + 40;
        requestedPixel = pendingPixel;
        pendingPixel = undefined;
        onPixel(requestedPixel);
    }

    function schedulePixel() {
        if (pendingPixel && !requestedPixel && lookupTimer === undefined) {
            lookupTimer = setTimeout(requestPixel, Math.max(0, nextLookup - performance.now()));
        }
    }

    scroll.addEventListener("pointermove", event => {
        if (image.hidden || !frame.token || drag || bottomInfo.hidden || planePending) return;
        const picture = image.getBoundingClientRect();
        const x = Math.floor((event.clientX - picture.left) * size[0] / picture.width) + 1;
        const y = Math.floor((event.clientY - picture.top) * size[1] / picture.height) + 1;
        if (x < 1 || x > size[0] || y < 1 || y > size[1]) { clearPixel(); return; }
        if (pixel?.[0] === x && pixel?.[1] === y) return;
        pixel = [x, y];
        updateBottomInfo();
        pendingPixel = { token: frame.token, x, y };
        schedulePixel();
    });
    scroll.addEventListener("pointerleave", clearPixel);
    scroll.addEventListener("scroll", clearPixel, { passive: true });

    root.addEventListener("keydown", event => {
        if (event.metaKey && event.shiftKey && !event.altKey && !event.ctrlKey &&
            event.code === "KeyM" && compositeAvailable && !image.hidden) {
            event.preventDefault();
            if (!event.repeat) setComposite(!composite);
            return;
        }
        if (event.key === "Escape") {
            clearSpace();
            chooseTool("select");
            groups.forEach(group => group.close());
        }
    });
    scroll.addEventListener("keydown", event => {
        if (event.code === "Space") {
            event.preventDefault();
            space = true;
            syncCursor();
        } else if (planeNavigation) {
            const index = event.key === "ArrowLeft" || event.key === "ArrowRight" ? event.shiftKey ? 2 : 0
                : event.key === "ArrowUp" || event.key === "ArrowDown" ? 1 : -1;
            if (index < 0) return;
            event.preventDefault();
            setCoordinate(index, coordinates[index] + (["ArrowUp", "ArrowRight"].includes(event.key) ? 1 : -1));
        }
    });
    scroll.addEventListener("keyup", event => {
        if (event.code === "Space") { space = false; syncCursor(); }
    });

    function showMessage(text) {
        message.textContent = text;
        message.hidden = !text;
    }

    function setColorbar(style) {
        colorbar.hidden = !style?.colors?.length || !decorations.colorbar;
        if (!style?.colors?.length) return;
        find(".image-viewport-gradient").style.background = `linear-gradient(to top,${style.colors.join(",")})`;
        const [high, low] = colorbar.querySelectorAll(".image-viewport-labels span");
        const format = value => frame.integer ? String(Math.round(value)) : String(Number(value.toPrecision(6)));
        high.textContent = format(style.limits[1]);
        low.textContent = format(style.limits[0]);
    }

    async function showImage(data) {
        cancelLoad();
        planePending = true;
        requestedPixel = undefined;
        clearPixel();
        if (!data.png) {
            frame = {};
            image.removeAttribute("src");
            image.hidden = true;
            setMask(null);
            setColorbar(null);
            showMessage(data.message || "");
            updateIndicator();
            planePending = false;
            return "empty";
        }
        let url;
        try {
            const bytes = Uint8Array.from(atob(data.png), byte => byte.charCodeAt(0));
            url = URL.createObjectURL(new Blob([bytes], { type: "image/png" }));
        } catch (error) {
            showMessage(`Could not prepare the image: ${error.message}`);
            planePending = false;
            return "error";
        }

        let active = true;
        const timer = setTimeout(() => showMessage("The browser is taking longer than expected to load this image."), 10000);
        cancelLoad = () => {
            active = false;
            clearTimeout(timer);
            URL.revokeObjectURL(url);
        };
        showMessage(image.hidden ? "Loading image…" : "");
        // Load away from layout before swapping the displayed source.
        const preview = new Image();
        preview.src = url;
        try {
            await preview.decode();
            if (!active) return "stale";
            const sourceSize = data.sourceSize?.length ? data.sourceSize : [preview.naturalWidth, preview.naturalHeight];
            const changedSize = size[0] !== sourceSize[0] || size[1] !== sourceSize[1];
            if (changedSize || frame.file !== data.file) {
                setMask(null);
                roiNeedsLayout = true;
            }
            size = sourceSize;
            image.src = url;
            image.alt = data.name || "Selected image";
            image.hidden = false;
            frame = data;
            roi.setImage(data.file, size[0], size[1]);
            for (const layer of layers.values()) layer.setAttribute("viewBox",`0 0 ${size[0]} ${size[1]}`);
            setColorbar(data.colorbar);
            updateTopInfo();
            if (changedSize) {
                scroll.scrollTop = 0;
                scroll.scrollLeft = 0;
            }
            refreshSize();
            showMessage("");
            return "ready";
        } catch {
            if (!active) return "stale";
            showMessage("The browser could not display this image.");
            return "error";
        } finally {
            clearTimeout(timer);
            if (active) planePending = false;
        }
    }

    // Resolve visibility from the displayed decorations, including unavailable
    // calibration or colorbar data. Omitted output options follow the viewport.
    function exportDecorations(included = {}) {
        const entry = (key, label, element) => ({
            label, element, visible:included[key] !== false && !overlays.hidden && !element.hidden
        });
        return {
            indicator:entry("indicator","Viewport indicator",map),
            colorbar:{ ...entry("colorbar","Colorbar",colorbar), colors:frame.colorbar?.colors },
            scale:entry("scale","Scale bar",scaleBar)
        };
    }

    const output = createSVGOutput(toolbar,(outputSize,physicalScale,included) => viewportSVG(image,scroll,frame,size,
        [...layers.values(),drawingLayer],maskEnabled ? maskPNG : undefined,outputSize,physicalScale,
        exportDecorations(included)),{
        ...options,
        getExportSize:() => viewportExportBounds(image,scroll,frame,size),
        lockExportAspectRatio:() => true,
        exportDecorations
    },"image");
    output.setVisible(false);
    setImageRendering(options.imageRendering ?? "auto");
    syncCursor();
    decorationGroup.update(decorationTool,decorations[decorationTool]);
    syncDecorationChecks();
    const toolbarTools = addToolbarCollapse(toolbar,() => {
        groups.forEach(group => group.close());
        updateIndicator();
    });
    return {
        decorations, setDecoration, setDecorationStyle, calibration,
        toSVG:output.toSVG, copySVG:output.copySVG, exportSVG:output.exportSVG, exportGraphic:output.exportGraphic,
        setToolbarPlacement, setImageRendering, getView, setView, setLayer, setComposite, setMask, setMaskVisible,
        get maskVisible() { return Boolean(maskURL && maskEnabled); },
        setContextActions(actions) {
            contextActions = actions;
            if (!contextMenu.hidden) closeContext(true);
        },
        get composite() { return composite; },
        setCompositeAvailable(available) {
            compositeAvailable = Boolean(available);
            if (!compositeAvailable) setComposite(false,false);
        },
        setToolMode(mode) {
            if (mode === "pan") {
                pan = true;
                syncCursor();
            } else if (mode === "select" || [...selectTools,...drawTools].some(([id]) => id === mode)) {
                chooseTool(mode);
            } else throw new RangeError(`Unknown viewport tool: ${mode}`);
        },
        setLayerVisible(id,visible) {
            layers.get(id)?.classList.toggle("is-hidden",!visible);
        },
        setToolGroupVisible(name,visible) {
            if (name === "mask") {
                maskToolVisible = Boolean(visible);
                updateMask();
                return;
            }
            const group = [...toolbarTools.children].find(node => node.dataset.group === name || node.dataset.action === name);
            if (group) group.hidden = !visible;
            groups.forEach(group => group.close());
            updateIndicator();
        },
        addToolbarButton({ label, icon, onClick }) {
            const button = document.createElement("button");
            button.type = "button";
            button.className = "viewport-icon-button";
            button.title = label;
            button.setAttribute("aria-label",label);
            button.append(icon ?? label);
            button.addEventListener("click",() => onClick?.(button));
            toolbarTools.append(button);
            updateIndicator();
            return button;
        },
        addToolbarGroup({ id, label, tools, onSelect }) {
            if (!id || [...toolbarTools.children].some(node => node.dataset.group === id || node.dataset.action === id)) {
                throw new RangeError(`Invalid or reserved viewport toolbar group ID: ${id}`);
            }
            if (!tools?.length || new Set(tools.map(tool => tool.id)).size !== tools.length) {
                throw new RangeError("A toolbar group requires tools with unique IDs.");
            }
            // Use the same split-button implementation as the built-in tools.
            const node = document.createElement("div");
            node.dataset.group = id;
            const entries = tools.map(tool => [tool.id,tool.label,
                tool.icon instanceof Node ? tool.icon : document.createTextNode(tool.icon ?? tool.label.slice(0,1))]);
            const group = toolGroup(node,label,entries,value => onSelect?.(value));
            toolbarTools.append(node);
            updateIndicator();
            return group;
        },
        image, scroll, coordinates, updateNavigation, showImage, refreshSize, roi,
        setChannel(c) { setCoordinate(0,c); },
        showPixel(result) {
            if (requestedPixel?.token !== result.Token || requestedPixel.x !== result.X || requestedPixel.y !== result.Y) return;
            requestedPixel = undefined;
            if (frame.token === result.Token && pixel && !planePending && result.Value !== "") {
                sample = result;
                updateBottomInfo();
            }
            schedulePixel();
        },
        setFilter(value) { image.style.filter = value; }
    };
}

// Preserve tool state while hiding the controls behind a disclosure button.
function addToolbarCollapse(toolbar, onToggle) {
    const tools = document.createElement("div");
    tools.className = "toolbar-tools";
    tools.append(...toolbar.children);
    const button = document.createElement("button");
    button.className = "viewport-icon-button toolbar-collapse";
    button.type = "button";
    const icon = document.createElement("span");
    button.append(icon);
    function setExpanded(expanded) {
        setHTMLIcon(icon,expanded ? "toolbar-collapse-toolbar" : "toolbar-expand-toolbar");
        tools.hidden = !expanded;
        const label = expanded ? "Collapse toolbar" : "Expand toolbar";
        button.title = label;
        button.setAttribute("aria-label",label);
        button.setAttribute("aria-expanded",expanded);
    }
    button.addEventListener("click",() => {
        setExpanded(tools.hidden);
        onToggle?.();
    });
    setExpanded(true);
    toolbar.append(tools,button);
    return tools;
}


// Place a catalog symbol in a decorative icon slot. The surrounding control owns its label.
function setHTMLIcon(slot, name) {
    const namespace = "http://www.w3.org/2000/svg";
    const svg = document.createElementNS(namespace,"svg");
    const use = document.createElementNS(namespace,"use");
    use.setAttribute("href",`#html-icon-${name}`);
    svg.append(use);
    slot.dataset.icon = name;
    slot.setAttribute("aria-hidden","true");
    slot.replaceChildren(svg);
}
