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
 * Route SVG or PNG to the app's output handler and install toolbar tools.
 * The handler receives an action and the rendered payload. Export requests
 * can also include a format and a destination filename.
 */
function createSVGOutput(toolbar, toSVG, options, label) {
    const { signal } = options;
    async function send(request, filename) {
        if (signal?.aborted) return;
        if (!options.onOutput) throw new Error("Configure onOutput to use the output commands.");
        if (filename != null) request.filename = filename;
        return options.onOutput(request);
    }

    async function exportGraphic(settings) {
        if (signal?.aborted) return;
        // A plot snapshot measures the artwork after removing Plotly's paper.
        const snapshot = options.prepareExport ? await options.prepareExport() : undefined;
        if (signal?.aborted) return;
        const fullSize = snapshot?.size ?? options.getExportSize();
        // Measure the visible area only when the dialog or caller can use it.
        const visibleSize = (!settings || settings.visibleAreaOnly) ? options.getVisibleExportSize?.() : undefined;
        const lock = options.lockExportAspectRatio?.() ?? false;
        const choice = settings ?? await showGraphicExportDialog(label,fullSize,lock,options.exportTheme,
            options.exportDecorations?.(),signal,visibleSize);
        if (!choice) return;
        const { format = "svg", filename } = choice;
        const locked = lock || choice.lockAspectRatio;
        const sourceSize = choice.visibleAreaOnly && visibleSize ? visibleSize : fullSize;
        const size = graphicExportSize(sourceSize,choice,locked);
        const dpi = choice.dpi ?? 96;
        const physicalScale = format === "png" && choice.preservePhysicalStyle ? dpi/96 : undefined;
        const svg = snapshot ? await snapshot.render(size,locked,physicalScale) : await toSVG(size,physicalScale,choice.decorations,Boolean(choice.visibleAreaOnly));
        if (format === "svg") {
            return send({action:"export",format,svg:applySVGUnits(svg,size,choice.units)},filename);
        }
        if (format !== "png") throw new RangeError(`Unsupported export format: ${format}`);
        const png = await rasterizeSVG(svg,size,dpi);
        return send({action:"export",format,png},filename);
    }

    const output = {
        toSVG,
        copySVG: async () => !signal?.aborted && send({action:"copy",svg:await toSVG()}),
        exportSVG: async filename => !signal?.aborted && send({action:"export",svg:await toSVG(undefined,undefined,undefined,false)},filename),
        exportGraphic
    };
    const buttons = [];
    const menuActions = [];
    if (options.onOutput) {
        for (const [action,menuLabel,title,run] of [
            ["copy","Copy",`Copy ${label} as SVG`,output.copySVG],
            ["export","Export",`Export ${label}`,() => output.exportGraphic()]
        ]) {
            const button = document.createElement("button");
            button.type = "button";
            button.className = "viewport-icon-button";
            button.title = title;
            button.setAttribute("aria-label",title);
            const artwork = document.createElement("span");
            setHTMLIcon(artwork,action);
            button.append(artwork);
            // Both UI entry points share the in-flight guard and error handler.
            const invoke = async () => {
                if (signal?.aborted || button.disabled) return;
                button.disabled = true;
                try {
                    await run();
                } catch (error) {
                    if (!signal?.aborted) {
                        if (options.onOutputError) options.onOutputError(error);
                        else console.error(error);
                    }
                } finally {
                    button.disabled = false;
                }
            };
            button.addEventListener("click",invoke,{ signal });
            menuActions.push([action,menuLabel,invoke]);
            toolbar.append(button);
            buttons.push(button);
        }
    }
    return { ...output, menuActions, setVisible(visible) { for (const button of buttons) button.hidden = !visible; } };
}

// Physical units use CSS pixels for SVG and the selected resolution for PNG.
function exportPixelsPerUnit(units, dpi) {
    const unitsPerInch = { in:1, cm:2.54, mm:25.4, pt:72 };
    if (units === "px") return 1;
    if (!Object.hasOwn(unitsPerInch,units)) throw new RangeError("Unknown export units.");
    return dpi / unitsPerInch[units];
}

function graphicExportSize(source, choice, locked) {
    const maxDimension = 16384;
    const dpi = choice.format === "png" ? choice.dpi ?? 96 : 96;
    if (!Number.isInteger(dpi) || dpi < 1 || dpi > 2400) throw new RangeError("Enter a DPI from 1 to 2400.");
    const units = choice.units ?? "px";
    const factor = exportPixelsPerUnit(units,dpi);
    let width = (choice.width ?? source.width/factor)*factor;
    let height = (choice.height ?? source.height/factor)*factor;
    if (locked) {
        const longest = choice.longest === undefined ? Math.max(width,height) : choice.longest*factor;
        const scale = longest / Math.max(source.width,source.height);
        width = source.width*scale;
        height = source.height*scale;
    }
    if (![width,height].every(value => Number.isFinite(value) && value > 0 && Math.round(value) <= maxDimension)) {
        throw new RangeError(`Choose dimensions that produce at most ${maxDimension} pixels per side.`);
    }
    return { width:Math.max(1,Math.round(width)), height:Math.max(1,Math.round(height)) };
}

function applySVGUnits(svg, size, units = "px") {
    if (units === "px") return svg;
    const root = new DOMParser().parseFromString(svg,"image/svg+xml").documentElement;
    const factor = exportPixelsPerUnit(units,96);
    for (const axis of ["width","height"]) root.setAttribute(axis,`${size[axis]/factor}${units}`);
    return new XMLSerializer().serializeToString(root);
}

/**
 * Collect export options in the owning HTML document. Native dialog focus
 * and Escape handling keep the workspace inactive until the user closes it.
 */
function showGraphicExportDialog(label, fullSize, locked, theme, decorations, signal, visibleSize) {
    const dialog = document.createElement("dialog");
    dialog.className = "html-export-dialog";
    dialog.setAttribute("aria-label",`Export ${label}`);
    dialog.innerHTML = `
        <form method="dialog">
            <h2></h2>
            <div class="export-size-fields">
                <label>Format <select name="format"><option value="svg">SVG (vector)</option><option value="png">PNG (image)</option></select></label>
                <label>Units <select name="units"><option value="px">Pixels</option><option value="in">Inches</option><option value="cm">Centimeters</option><option value="mm">Millimeters</option><option value="pt">Points</option></select></label>
                <label data-dpi hidden>Resolution (DPI) <input name="dpi" type="number" value="96" min="1" max="2400" step="1" required disabled></label>
                <label data-physical-style hidden><input name="preservePhysicalStyle" type="checkbox" disabled> Preserve physical style sizes</label>
                <label data-aspect><input name="lockAspectRatio" type="checkbox"> Lock aspect ratio</label>
                <label data-visible-area hidden><input name="visibleAreaOnly" type="checkbox" disabled> Visible area only</label>
                <label data-longest>Longest side <input name="longest" type="number" min="0" step="any" required></label>
                <label>Width <input name="width" type="number" min="0" step="any" required></label>
                <label>Height <input name="height" type="number" min="0" step="any" required></label>
            </div>
            <output class="export-size-summary" aria-live="polite"></output>
            <div class="export-dialog-actions">
                <button type="button" data-cancel>Cancel</button>
                <button type="submit" value="export">Continue</button>
            </div>
        </form>`;
    dialog.querySelector("h2").textContent = `Export ${label}`;
    const form = dialog.querySelector("form");
    const summary = dialog.querySelector("output");
    // Viewports offer only decorations that are currently displayed.
    const decorationInputs = Object.entries(decorations ?? {}).map(([key,{ label,visible }]) => {
        const row = document.createElement("label");
        const input = document.createElement("input");
        input.type = "checkbox";
        input.checked = visible;
        input.disabled = !visible;
        row.append(input,label);
        return [key,input,row];
    });
    if (decorationInputs.length) {
        const group = document.createElement("fieldset");
        group.className = "export-decoration-options";
        const legend = document.createElement("legend");
        legend.textContent = "Include decorations";
        group.append(legend,...decorationInputs.map(([, ,row]) => row));
        summary.before(group);
    }
    const { format,units,dpi,preservePhysicalStyle,lockAspectRatio,visibleAreaOnly,longest,width,height } = form.elements;
    visibleAreaOnly.disabled = !visibleSize;
    visibleAreaOnly.closest("label").hidden = !visibleSize;
    let source = fullSize;
    let longestEdited = false;
    width.value = source.width;
    height.value = source.height;
    longest.value = Math.max(source.width,source.height);
    lockAspectRatio.checked = locked;
    lockAspectRatio.disabled = locked;
    let previousUnits = units.value;

    function choice() {
        return { format:format.value, units:units.value, dpi:dpi.valueAsNumber,
            preservePhysicalStyle:!preservePhysicalStyle.disabled && preservePhysicalStyle.checked,
            visibleAreaOnly:visibleAreaOnly.checked,
            lockAspectRatio:lockAspectRatio.checked, width:width.valueAsNumber,height:height.valueAsNumber,
            ...(lockAspectRatio.checked ? { longest:longest.valueAsNumber } : {}),
            ...(decorationInputs.length ? {
                decorations:Object.fromEntries(decorationInputs.map(([key,input]) => [key,input.checked]))
            } : {}) };
    }

    function refresh() {
        const png = format.value === "png";
        dpi.disabled = !png;
        dpi.closest("label").hidden = !png;
        preservePhysicalStyle.disabled = !png;
        preservePhysicalStyle.closest("label").hidden = !png;
        longest.disabled = !lockAspectRatio.checked;
        longest.closest("label").hidden = longest.disabled;
        width.readOnly = height.readOnly = lockAspectRatio.checked;
        if (lockAspectRatio.checked && longest.valueAsNumber > 0) {
            const ratio = longest.valueAsNumber / Math.max(source.width,source.height);
            const display = value => units.value === "px" ? Math.max(1,Math.round(value)) : Number(value.toPrecision(10));
            width.value = display(source.width*ratio);
            height.value = display(source.height*ratio);
        }
        try {
            const size = graphicExportSize(source,choice(),lockAspectRatio.checked);
            summary.textContent = `${size.width} × ${size.height} px`;
            form.querySelector('[type="submit"]').disabled = false;
        } catch (error) {
            summary.textContent = error.message;
            form.querySelector('[type="submit"]').disabled = true;
        }
    }
    units.addEventListener("change",() => {
        const resolution = format.value === "png" && dpi.checkValidity() ? dpi.valueAsNumber : 96;
        const ratio = exportPixelsPerUnit(previousUnits,resolution) / exportPixelsPerUnit(units.value,resolution);
        for (const input of [width,height,longest]) {
            if (Number.isFinite(input.valueAsNumber)) input.value = Number((input.valueAsNumber*ratio).toPrecision(10));
        }
        previousUnits = units.value;
        refresh();
    });
    lockAspectRatio.addEventListener("change",() => {
        if (lockAspectRatio.checked) longest.value = Math.max(width.valueAsNumber || 0,height.valueAsNumber || 0);
        refresh();
    });
    visibleAreaOnly.addEventListener("change",() => {
        source = visibleAreaOnly.checked ? visibleSize : fullSize;
        if (!longestEdited) {
            const resolution = format.value === "png" && dpi.checkValidity() ? dpi.valueAsNumber : 96;
            longest.value = Number((Math.max(source.width,source.height) /
                exportPixelsPerUnit(units.value,resolution)).toPrecision(10));
        }
        refresh();
    });
    longest.addEventListener("input",() => { longestEdited = true; });
    for (const input of [dpi,longest,width,height]) input.addEventListener("input",refresh);
    format.addEventListener("change",refresh);
    refresh();
    if (theme) applyHTMLTheme(dialog,theme);
    document.body.append(dialog);
    return new Promise(resolve => {
        const cancel = () => finish(false);
        function finish(accepted) {
            signal?.removeEventListener("abort",cancel);
            const result = accepted ? choice() : undefined;
            dialog.close();
            dialog.remove();
            resolve(result);
        }
        dialog.querySelector("form").addEventListener("submit",event => {
            event.preventDefault();
            finish(true);
        });
        dialog.querySelector("[data-cancel]").addEventListener("click",() => finish(false));
        dialog.addEventListener("cancel",event => {
            event.preventDefault();
            finish(false);
        });
        signal?.addEventListener("abort",cancel,{ once:true });
        dialog.showModal();
    });
}

// Rasterize the final SVG so PNG and SVG exports use the same plot and overlays.
async function rasterizeSVG(svg, { width,height }, dpi) {
    const url = URL.createObjectURL(new Blob([svg],{ type:"image/svg+xml;charset=utf-8" }));
    try {
        const image = new Image();
        image.src = url;
        await image.decode();
        const canvas = document.createElement("canvas");
        canvas.width = width;
        canvas.height = height;
        canvas.getContext("2d").drawImage(image,0,0,width,height);
        const blob = await new Promise(resolve => canvas.toBlob(resolve,"image/png"));
        if (!blob) throw new Error("The requested PNG size could not be rendered.");
        const png = await pngWithResolution(blob,dpi);
        return new Promise((resolve,reject) => {
            const reader = new FileReader();
            reader.onload = () => resolve(reader.result.split(",")[1]);
            reader.onerror = () => reject(reader.error);
            reader.readAsDataURL(png);
        });
    } finally {
        URL.revokeObjectURL(url);
    }
}

// Write PNG's physical-pixels chunk without re-encoding the image data.
async function pngWithResolution(blob, dpi) {
    const bytes = new Uint8Array(await blob.arrayBuffer());
    const data = new DataView(bytes.buffer);
    const chunk = new Uint8Array(21);
    const fields = new DataView(chunk.buffer);
    fields.setUint32(0,9);
    fields.setUint32(4,0x70485973); // pHYs
    const pixelsPerMeter = Math.round(dpi / 0.0254);
    fields.setUint32(8,pixelsPerMeter);
    fields.setUint32(12,pixelsPerMeter);
    chunk[16] = 1;
    let crc = 0xffffffff;
    for (const byte of chunk.subarray(4,17)) {
        crc ^= byte;
        for (let bit = 0; bit < 8; bit++) crc = (crc >>> 1) ^ (crc & 1 ? 0xedb88320 : 0);
    }
    fields.setUint32(17,crc ^ 0xffffffff);
    for (let offset = 8; offset+12 <= bytes.length;) {
        const length = data.getUint32(offset)+12;
        const type = data.getUint32(offset+4);
        if (type === 0x70485973 || type === 0x49444154) { // pHYs or first IDAT
            const end = type === 0x70485973 ? offset+length : offset;
            return new Blob([bytes.subarray(0,offset),chunk,bytes.subarray(end)],{ type:"image/png" });
        }
        offset += length;
    }
    throw new Error("Could not set the PNG resolution.");
}

/**
 * Serialize a viewport frame as SVG in source pixel coordinates. The bitmap
 * remains raster, while visible overlay paths and text retain SVG geometry.
 */
function viewportExportBounds(picture, scroll, frame, size, visibleAreaOnly = true) {
    if (picture.hidden || (!frame.png && picture.localName !== "canvas")) throw new Error("Display an image before exporting it.");
    const rect = picture.getBoundingClientRect();
    const pane = scroll.getBoundingClientRect();
    if (!rect.width || !rect.height || !scroll.clientWidth || !scroll.clientHeight) {
        throw new Error("Make the image pane visible before exporting it.");
    }
    const [width,height] = size;
    if (!visibleAreaOnly) return { x:0,y:0,w:width,h:height,width,height };

    const left = Math.max(rect.left,pane.left);
    const top = Math.max(rect.top,pane.top);
    const locked = scroll.classList.contains("is-aspect-locked");
    const right = Math.min(rect.right,locked ? pane.right : pane.left+scroll.clientWidth);
    const bottom = Math.min(rect.bottom,locked ? pane.bottom : pane.top+scroll.clientHeight);
    // Snap edges that coincide with the plane to avoid needless re-encoding
    // when browser layout rounds a fitted image by a fraction of a CSS pixel.
    const x = left === rect.left ? 0 : (left-rect.left)*width/rect.width;
    const y = top === rect.top ? 0 : (top-rect.top)*height/rect.height;
    const w = (right === rect.right ? width : (right-rect.left)*width/rect.width)-x;
    const h = (bottom === rect.bottom ? height : (bottom-rect.top)*height/rect.height)-y;
    if (w <= 0 || h <= 0) throw new Error("No image pixels are visible.");

    return { x,y,w,h,width:Math.max(1,Math.round(w)),height:Math.max(1,Math.round(h)) };
}

async function viewportSVG(picture, scroll, frame, size, layers, maskPNG, outputSize, physicalScale, decorations, visibleAreaOnly) {
    const bounds = viewportExportBounds(picture,scroll,frame,size,visibleAreaOnly);
    const { x,y,w,h } = bounds;
    const output = outputSize ?? bounds;
    const styleScale = physicalScale === undefined ? 1 :
        physicalScale * picture.getBoundingClientRect().width / size[0] / Math.min(output.width/w,output.height/h);
    const [width,height] = size;

    const namespace = "http://www.w3.org/2000/svg";
    function node(name,attrs) {
        const element = document.createElementNS(namespace,name);
        for (const [key,value] of Object.entries(attrs)) element.setAttribute(key,value);
        return element;
    }
    const xlink = "http://www.w3.org/1999/xlink";
    const svg = node("svg",{ width:output.width,height:output.height,viewBox:`${x} ${y} ${w} ${h}`,overflow:"hidden" });
    svg.setAttributeNS("http://www.w3.org/2000/xmlns/","xmlns:xlink",xlink);
    const imageRendering = getComputedStyle(picture).imageRendering;
    const cropped = x !== 0 || y !== 0 || w !== width || h !== height;
    const pixels = node("image",{ x,y,width:w,height:h,preserveAspectRatio:"none" });
    pixels.style.imageRendering = imageRendering;
    svg.append(pixels);
    // Clip vector overlays explicitly. Some SVG importers ignore the root viewBox crop.
    let overlayRoot = svg;
    if (cropped) {
        const clip = node("clipPath",{ id:"viewport-output-crop" });
        clip.append(node("rect",{ x,y,width:w,height:h }));
        const defs = node("defs",{});
        defs.append(clip);
        overlayRoot = node("g",{"clip-path":"url(#viewport-output-crop)"});
        svg.append(defs,overlayRoot);
    }

    // Snapshot visual styles that normally come from the workspace CSS.
    const properties = ["color","fill","fill-opacity","fill-rule","stroke","stroke-width","stroke-opacity",
        "stroke-linecap","stroke-linejoin","stroke-dasharray","stroke-dashoffset","opacity",
        "visibility","font-family","font-size","font-style","font-weight","text-anchor"];
    function cloneVisible(source) {
        const style = getComputedStyle(source);
        if (style.display === "none" || source.matches("[data-handle], [data-draft-handle], [data-roi-preview]")) return null;
        const copy = source.cloneNode(false);
        for (const property of properties) copy.style.setProperty(property,style.getPropertyValue(property));
        if (physicalScale !== undefined) {
            // Non-scaling strokes already ignore the image-to-output transform.
            const strokeScale = style.vectorEffect === "non-scaling-stroke" ? physicalScale : styleScale;
            if (style.stroke !== "none") copy.style.strokeWidth = `${parseFloat(style.strokeWidth)*strokeScale}px`;
            if (source.matches("text, tspan, textPath")) copy.style.fontSize = `${parseFloat(style.fontSize)*styleScale}px`;
        }
        for (const child of source.childNodes) {
            const content = child.nodeType === Node.ELEMENT_NODE ? cloneVisible(child) : child.cloneNode();
            if (content) copy.append(content);
        }
        return copy;
    }
    for (const layer of layers) {
        const copy = cloneVisible(layer);
        if (!copy) continue;
        copy.setAttribute("x",0);
        copy.setAttribute("y",0);
        copy.setAttribute("width",width);
        copy.setAttribute("height",height);
        overlayRoot.append(copy);
    }
    appendViewportDecorations(overlayRoot,node,picture,width,physicalScale === undefined ? undefined : styleScale,decorations);
    // Crop the embedded raster itself. This keeps the imported image from
    // extending beyond the requested area in editors that ignore the viewBox.
    const source = frame.png ? `data:image/png;base64,${frame.png}` : picture;
    const href = cropped || maskPNG ? await viewportRasterPNG(source,maskPNG,width,height,bounds,imageRendering)
        : typeof source === "string" ? source : source.toDataURL("image/png");
    if (href === "data:,") throw new Error("The image is too large to export.");
    pixels.setAttribute("href",href);
    // Older SVG importers look for the image source in the XLink namespace.
    pixels.setAttributeNS(xlink,"xlink:href",href);
    return new XMLSerializer().serializeToString(svg);
}

// Crop the raster and bake mask alpha against the viewport's black backing.
async function viewportRasterPNG(source, maskPNG, width, height, bounds, imageRendering) {
    const canvas = document.createElement("canvas");
    canvas.width = bounds.width;
    canvas.height = bounds.height;
    const context = canvas.getContext("2d");
    if (!context) throw new Error("Could not render the image for export.");
    context.imageSmoothingEnabled = imageRendering !== "pixelated";

    async function decode(href) {
        const image = new Image();
        image.src = href;
        await image.decode();
        return image;
    }
    function draw(image) {
        const sx = (image.naturalWidth ?? image.width)/width;
        const sy = (image.naturalHeight ?? image.height)/height;
        context.drawImage(image,bounds.x*sx,bounds.y*sy,bounds.w*sx,bounds.h*sy,0,0,canvas.width,canvas.height);
    }
    // Snapshot a live scalar canvas synchronously before waiting for mask decode.
    draw(typeof source === "string" ? await decode(source) : source);
    if (maskPNG) {
        const mask = await decode(`data:image/png;base64,${maskPNG}`);
        context.globalCompositeOperation = "destination-in";
        draw(mask);
        context.globalCompositeOperation = "destination-over";
        context.fillStyle = "#000";
        context.fillRect(0,0,canvas.width,canvas.height);
    }
    return canvas.toDataURL("image/png");
}

// Translate the visible HTML decorations into SVG primitives in image coordinates.
function appendViewportDecorations(svg, node, picture, imageWidth, styleScale, decorations) {
    const image = picture.getBoundingClientRect();
    const pixelsToImage = imageWidth/image.width;
    // For physical-style PNGs, compensate typography and strokes while keeping
    // the scale bar length and miniature geometry tied to the captured image.
    const paintScale = styleScale ?? pixelsToImage;
    const measure = element => {
        const rect = element.getBoundingClientRect();
        return {
            x:(rect.left-image.left)*pixelsToImage, y:(rect.top-image.top)*pixelsToImage,
            width:rect.width*pixelsToImage, height:rect.height*pixelsToImage
        };
    };

    // Write alpha separately so SVG importers do not interpret rgba fills as opaque.
    function paint(value, attribute) {
        const rgba = /^rgba\((.+),\s*([\d.]+)\)$/.exec(value);
        if (value === "transparent" || (rgba && Number(rgba[2]) === 0)) return { [attribute]:"none" };
        if (!rgba) return { [attribute]:value };
        return { [attribute]:`rgb(${rgba[1]})`, [`${attribute}-opacity`]:rgba[2] };
    }

    function rectangle(group, element, fill, radius = 0) {
        const rect = measure(element);
        const css = getComputedStyle(element);
        const border = parseFloat(css.borderTopWidth);
        const face = paint(fill ?? css.backgroundColor,"fill");
        const edge = paint(border ? css.borderTopColor : "none","stroke");
        // Omit unpainted paths so they do not add invisible bounds in vector editors.
        if (face.fill === "none" && edge.stroke === "none") return;
        const inset = Math.min(border*pixelsToImage/2,rect.width/2,rect.height/2);
        group.append(node("rect",{
            x:rect.x+inset,y:rect.y+inset,width:rect.width-2*inset,height:rect.height-2*inset,
            rx:radius*pixelsToImage,...face,...edge,"stroke-width":border*paintScale
        }));
    }

    function label(group, element, anchor) {
        const rect = measure(element);
        const css = getComputedStyle(element);
        const fontSize = parseFloat(css.fontSize)*paintScale;
        const text = node("text",{
            x:rect.x+rect.width*(anchor === "middle" ? 0.5 : 1),
            y:rect.y+rect.height/2+fontSize*0.34,
            "text-anchor":anchor,fill:css.color,"font-size":fontSize,"font-family":"Arial"
        });
        text.textContent = element.textContent;
        group.append(text);
    }

    for (const [key,{ element,visible }] of Object.entries(decorations ?? {})) {
        if (!visible) continue;
        const group = node("g",{"data-viewport-decoration":key});
        if (key === "indicator") {
            rectangle(group,element,undefined,3);
            rectangle(group,element.firstElementChild);
            rectangle(group,element.firstElementChild.firstElementChild);
        } else if (key === "colorbar") {
            rectangle(group,element);
            const colors = decorations.colorbar.colors;
            const gradient = node("linearGradient",{id:"viewport-output-gradient",x1:0,y1:1,x2:0,y2:0});
            colors.forEach((color,index) => gradient.append(node("stop",{
                offset:index/Math.max(1,colors.length-1),"stop-color":color
            })));
            const defs = node("defs",{});
            defs.append(gradient);
            group.append(defs);
            rectangle(group,element.lastElementChild,"url(#viewport-output-gradient)");
            for (const value of element.querySelectorAll("span")) label(group,value,"end");
        } else if (key === "scale") {
            label(group,element.firstElementChild,"middle");
            const rule = element.lastElementChild;
            const rect = measure(rule);
            const css = getComputedStyle(rule);
            const thickness = parseFloat(css.borderBottomWidth);
            group.append(node("rect",{
                x:rect.x,y:rect.y+rect.height-thickness*paintScale,width:rect.width,
                height:thickness*paintScale,fill:css.borderBottomColor
            }));
        }
        svg.append(group);
    }
}
