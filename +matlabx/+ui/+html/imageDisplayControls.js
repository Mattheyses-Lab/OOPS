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


// Markup shared by image-display editors. IDs are scoped during construction.
let imageDisplayCount = 0;
const imageDisplayMarkup = `
    <div class="display-fields">
        <label for="display-channel">Channel</label><select id="display-channel"></select>
        <fieldset id="display-scalar-controls" class="display-fields">
            <legend>Scalar display</legend>
            <div class="display-fields" data-display-section="color">
                <label for="display-appearance">Color/LUT</label>
                <div class="display-dropdown"><button id="display-appearance" type="button" aria-haspopup="dialog" aria-controls="display-appearance-popup"></button></div>
                <div id="display-appearance-popup" class="display-fields html-control-popover display-appearance-popup" role="dialog" aria-label="Color/LUT" tabindex="-1">
                    <label for="display-mode">Color mode</label>
                    <select id="display-mode"><option value="color">Color</option><option value="lut">LUT</option></select>
                    <div id="display-color-controls" class="display-fields">
                        <label for="display-color">Channel color</label><select id="display-color"></select>
                    </div>
                    <div id="display-lut-controls" class="display-fields" hidden></div>
                </div>
            </div>
            <div class="display-fields" data-display-section="limits">
                <div class="display-limits-heading">
                    <label>Display limits</label>
                    <button id="display-show-histogram" type="button" title="Show or hide histogram" aria-label="Show histogram" aria-controls="display-histogram" aria-pressed="true"><span data-icon="histogram"></span></button>
                    <button id="display-lock" type="button" title="Lock limits" aria-label="Lock limits" aria-pressed="false"><span data-icon="toolbar-lock"></span></button>
                    <button id="display-reset" type="button" title="Reset to data range" aria-label="Reset to data range"><span data-contrast-icon="reset"></span></button>
                </div>
                <svg id="display-histogram" class="display-histogram" viewBox="0 0 200 66" preserveAspectRatio="none" role="group" aria-label="Intensity histogram with draggable minimum and maximum"></svg>
                <div class="dual-range">
                    <input id="display-low" type="range" aria-label="Display minimum">
                    <input id="display-high" type="range" aria-label="Display maximum">
                </div>
                <div class="limit-fields">
                    <label>Minimum <input id="display-min" type="number" step="any"></label>
                    <label>Maximum <input id="display-max" type="number" step="any"></label>
                </div>
                <div class="display-scaling" role="group" aria-label="Contrast controls">
                    <div class="display-auto-split">
                        <button id="display-autoscale" type="button">Auto</button>
                        <select id="display-auto" aria-label="Autoscale method">
                            <option>Light contrast</option><option>Medium contrast</option><option>Strong contrast</option>
                            <option>Zero to max</option><option>Data range</option>
                        </select>
                    </div>
                    <button id="display-keep-auto" type="button" aria-pressed="false">Keep auto</button>
                </div>
            </div>
        </fieldset>
    </div>
`;

/**
 * Paint the shared contrast icons into elements marked data-contrast-icon.
 * The supported keys are auto, keep, lock, and reset. Label the enclosing
 * button with title and aria-label when composing your own controls.
 */
function paintContrastIcons(parent) {
    // Define the contrast glyphs in the same coordinates so their differences read as a set.
    const curve = peak => {
        const shoulder = (20 + peak) / 2;
        return `<path d="M2 20C6 20 7 18 9 ${shoulder}C11 ${shoulder-4} 12 ${peak} 14 ${peak}C16 ${peak} 17 ${shoulder-4} 19 ${shoulder}C21 18 22 20 26 20"/>`;
    };
    const padlock = '<rect x="10" y="12" width="8" height="7" rx="1"/><path d="M12 12V9a2 2 0 0 1 4 0v3"/>';
    const contrast = curve(9) + '<path d="M9 9v13m10-13v13"/>';
    const glyphs = {
        auto: contrast,
        keep: `${contrast}<g transform="translate(16 -2) scale(.6)">${padlock}</g>`,
        lock: padlock,
        reset: '<path d="M5 13a9 9 0 1 1 2 7M5 6v7h7"/>'
    };
    for (const node of parent.querySelectorAll("[data-contrast-icon]")) {
        if (!Object.hasOwn(glyphs,node.dataset.contrastIcon)) continue;
        node.setAttribute("aria-hidden","true");
        node.innerHTML = `<svg viewBox="0 0 28 28" fill="none" stroke="currentColor" stroke-width="1.3" stroke-linecap="round" stroke-linejoin="round">${glyphs[node.dataset.contrastIcon]}</svg>`;
    }
}

/**
 * Mount a channel and scalar-display editor into an application element.
 * The caller owns the image and computes histograms, auto limits and LUT
 * previews. onStyle(channel,live) differentiates throttled drag previews
 * from the final full-resolution update. All channel indices are one-based.
 *
 * Pass a unique options.idPrefix for multiple editors or let MATLABX
 * allocate one. options.methods overrides the ordered list of auto methods.
 * options.sections can hide channel, color, or limits independently.
 * onPolicy({mode,method,limits}) reports policy edits. Use setPolicy to
 * load app-owned policy silently and setHistogramVisible to control the plot.
 */
function createImageDisplayControls(parent, options = {}) {
    const { onChannel = () => {}, onStyle = () => {}, onAuto = () => {}, onPolicy = () => {}, requestPreviews = () => {} } = options;
    const lifetime = new AbortController();
    const { signal } = lifetime;
    const prefix = options.idPrefix ?? `image-display-${++imageDisplayCount}`;
    parent.classList.add("image-display-controls");
    // Prefix only IDs and their label references so instances remain independent.
    parent.innerHTML = imageDisplayMarkup.replace(/(id|for|aria-controls)="display-/g, `$1="${prefix}-`);
    const get = name => parent.querySelector(`#${CSS.escape(prefix + "-" + name)}`);
    const sections = options.sections ?? {};
    if (sections.channel === false) {
        parent.querySelector(`label[for="${CSS.escape(prefix + "-channel")}"]`).hidden = true;
        get("channel").hidden = true;
    }
    if (options.methods) get("auto").replaceChildren(...options.methods.map(method => new Option(method)));
    const channel = get("channel");
    const method = get("auto");
    const mode = get("mode");
    const color = get("color");
    const low = get("low");
    const high = get("high");
    const minField = get("min");
    const maxField = get("max");
    const rangeTrack = low.parentElement;
    const histogram = get("histogram");
    const keepAuto = get("keep-auto");
    const lock = get("lock");
    let distribution;
    let histogramPending = false;
    let histogramMarkup = "";
    let draggingLimit;
    let policy = "";
    let lockedLimits;

    let colors = [];
    let colorTints = {};
    const normalize = value => Array.isArray(value) ? value : value ? [value] : [];
    let channels = [];
    let styles = [];
    let catalog = [];
    let selected = 1;
    let updateTimer;
    let nextUpdate = 0;

    const channelDropdown = createHTMLDropdown(channel,"Channel");
    if (sections.channel === false) channel.nextElementSibling.hidden = true;
    if (sections.color === false) parent.querySelector("[data-display-section=color]").hidden = true;
    if (sections.limits === false) parent.querySelector("[data-display-section=limits]").hidden = true;
    const modeDropdown = createHTMLDropdown(mode,"Color mode");
    const colorDropdown = createHTMLDropdown(color,"Channel color");
    const methodDropdown = createHTMLDropdown(method,"Autoscale method",{
        fitOptions:true, anchor:method.parentElement
    });
    const appearance = get("appearance");
    const appearancePanel = get("appearance-popup");
    const appearanceSwatch = document.createElement("span");
    appearanceSwatch.className = "lut-swatch";
    appearanceSwatch.setAttribute("aria-hidden","true");
    const dropdowns = [channelDropdown,modeDropdown,colorDropdown,methodDropdown];
    const lutPicker = createHTMLLUTPicker(get("lut-controls"),{
        requestPreviews,
        onSelect({ Category,Name }) {
            const style = currentStyle();
            if (!style || !channels[selected - 1]?.Scalar) return;
            style.category = Category;
            style.lut = Name;
            updateAppearanceLabel();
            onStyle(selected);
        }
    });
    const appearancePopup = createHTMLPopover(appearancePanel,{
        host:appearancePanel.parentElement, focusTarget:modeDropdown.trigger,
        onClose() {
            modeDropdown.close();
            colorDropdown.close();
            lutPicker.close();
        }
    });
    appearance.addEventListener("click",() => {
        if (appearancePopup.isOpen) appearancePopup.close();
        else appearancePopup.open(appearance);
    },{ signal });
    let dragChannel;
    let dragChanged = false;

    function currentStyle() { return styles[selected - 1]; }
    function syncLUTSelection() {
        const style = currentStyle();
        lutPicker.setSelection(style ? { Category:style.category,Name:style.lut } : undefined);
    }

    function updateAppearanceLabel() {
        const style = currentStyle();
        const showSwatch = style?.mode === "lut" && Boolean(style.lut);
        appearance.classList.toggle("lut-trigger",showSwatch);
        if (showSwatch) {
            const description = `${style.lut} · ${style.category}`;
            appearance.title = description;
            appearance.setAttribute("aria-label","Color/LUT, " + description);
            appearanceSwatch.style.background = lutPicker.swatchFor({ Category:style.category,Name:style.lut });
            appearance.replaceChildren(appearanceSwatch);
        } else {
            appearance.removeAttribute("title");
            appearance.removeAttribute("aria-label");
            appearance.textContent = style?.mode === "lut" ? "Choose lookup table…" : style?.color || "Choose color or LUT";
        }
    }

    function closePopups() {
        appearancePopup.close(false);
        for (const dropdown of dropdowns) dropdown.close();
        lutPicker.close();
    }

    paintContrastIcons(parent);
    const histogramToggle = get("show-histogram");
    setHTMLIcon(histogramToggle.firstElementChild,"histogram");
    setHTMLIcon(lock.firstElementChild,"toolbar-lock");

    function setHistogramVisible(visible) {
        // SVG elements do not reflect the hidden attribute through a property.
        histogram.toggleAttribute("hidden", !visible);
        histogramToggle.setAttribute("aria-pressed",visible);
    }
    histogramToggle.addEventListener("click",() => setHistogramVisible(histogram.hasAttribute("hidden")),{ signal });

    function drawHistogram() {
        if (histogramPending) return;
        const style = currentStyle();
        histogram.style.setProperty("--histogram-tint",style?.mode === "lut" ? "#fff" : colorTints[style?.color] || "CanvasText");
        const counts = distribution?.Counts;
        if (!counts?.length || !style) {
            histogram.replaceChildren();
            histogramMarkup = "";
            return;
        }
        const lowValue = Number(low.value), highValue = Number(high.value);
        const minimum = Number(low.min), maximum = Number(low.max);
        const x = value => Math.max(0,Math.min(200,200*(value-minimum)/(maximum-minimum || 1)));
        const [first,last] = distribution.Domain;
        const peak = Math.max(1,...counts);
        const step = (last-first)/counts.length;
        // Draw one filled staircase so adjacent bins share a seamless edge.
        const staircase = counts.map((count,i) => `V${64-62*count/peak}H${x(first+(i+1)*step)}`).join("");
        const path = `M${x(first)},64${staircase}V64Z`;
        const a = x(lowValue), b = x(highValue);
        const markup = `<rect class="histogram-range-background" x="${a}" y="0" width="${b-a}" height="66"/>
            <path class="histogram-bars" d="${path}"/>
            <path class="histogram-outside-range" d="M0,0H${a}V66H0z M${b},0H200V66H${b}z" opacity=".55"/>
            ${[a,b].map((value,index) => {
                const edge = Math.max(1,Math.min(199,value));
                return `<line x1="${edge}" x2="${edge}" y1="0" y2="66" stroke="Highlight" stroke-width="2" vector-effect="non-scaling-stroke"/>
                    <line x1="${edge}" x2="${edge}" y1="0" y2="66" stroke="transparent" stroke-width="12" vector-effect="non-scaling-stroke" data-limit="${index}"/>`;
            }).join("")}`;
        if (markup !== histogramMarkup) {
            histogram.innerHTML = markup;
            histogramMarkup = markup;
        }
    }

    function getPolicy() {
        return { mode:policy, method:method.value, limits:lockedLimits?.slice() };
    }

    function setPolicy(value) {
        policy = value;
        keepAuto.setAttribute("aria-pressed",policy === "auto");
        lock.setAttribute("aria-pressed",policy === "lock");
    }

    function editLimits(values) {
        const style = currentStyle();
        if (!style || !values.every(Number.isFinite) || values[0] >= values[1]) return false;
        if (values.every((value,index) => value === style.limits[index])) return false;
        const previousPolicy = policy;
        if (policy === "auto") setPolicy("");
        if (policy === "lock") lockedLimits = values.slice();
        style.limits = values;
        style.manual = true;
        style.revision = (style.revision || 0) + 1;
        if (previousPolicy !== policy) onPolicy(getPolicy());
        return true;
    }

    function queueStyle() {
        if (dragChannel === selected) dragChanged = true;
        if (updateTimer !== undefined) return;
        const c = selected;
        // Send periodically during a drag and include the final input.
        updateTimer = setTimeout(() => {
            updateTimer = undefined;
            nextUpdate = performance.now() + 40;
            onStyle(c,dragChannel === c);
        },Math.max(0,nextUpdate-performance.now()));
    }

    function beginDrag(event) {
        if (event.button !== 0 || get("scalar-controls").disabled) return;
        dragChannel = selected;
        dragChanged = false;
    }

    function finishDrag() {
        const c = dragChannel;
        dragChannel = undefined;
        if (!dragChanged) return;
        dragChanged = false;
        clearTimeout(updateTimer);
        updateTimer = undefined;
        onStyle(c,false);
    }

    for (const input of [low,high]) input.addEventListener("pointerdown",beginDrag);
    for (const event of ["pointerup","pointercancel"]) {
        window.addEventListener(event,finishDrag,{ capture:true,signal });
    }
    window.addEventListener("blur",finishDrag,{ signal });

    histogram.addEventListener("pointerdown",event => {
        if (event.button !== 0 || get("scalar-controls").disabled || !event.target.hasAttribute("data-limit")) return;
        beginDrag(event);
        draggingLimit = Number(event.target.dataset.limit);
        if (event.isTrusted) histogram.setPointerCapture(event.pointerId);
        event.preventDefault();
    });
    histogram.addEventListener("pointermove",event => {
        if (draggingLimit === undefined) return;
        const rect = histogram.getBoundingClientRect();
        const start = Number(low.min), end = Number(low.max);
        const offset = Math.max(0,Math.min(1,(event.clientX-rect.left)/rect.width));
        const integral = channels[selected-1]?.Integer;
        const gap = integral ? 1 : Math.max((end-start)*1e-8,Number.EPSILON);
        const values = currentStyle().limits.slice();
        const value = integral ? Math.round(start+(end-start)*offset) : start+(end-start)*offset;
        values[draggingLimit] = draggingLimit === 0 ? Math.min(value,values[1]-gap) : Math.max(value,values[0]+gap);
        if (editLimits(values)) {
            low.value = values[0];
            high.value = values[1];
            showRange();
            queueStyle();
        }
    });
    for (const event of ["pointerup","pointercancel","lostpointercapture"]) {
        histogram.addEventListener(event,() => { draggingLimit = undefined; finishDrag(); });
    }

    function showRange() {
        const a = Number(low.value), b = Number(high.value);
        minField.value = a;
        maxField.value = b;
        const minimum = Number(low.min), span = Number(low.max)-minimum || 1;
        rangeTrack.style.setProperty("--range-start",`${(a-minimum)/span*100}%`);
        rangeTrack.style.setProperty("--range-end",`${(b-minimum)/span*100}%`);
        drawHistogram();
    }

    function updateEditor() {
        const info = channels[selected - 1];
        const style = currentStyle();
        get("scalar-controls").disabled = !info?.Scalar;
        channel.value = selected;
        channelDropdown.refresh();
        updateAppearanceLabel();
        if (!info?.Scalar) closePopups();
        if (!style) return;
        mode.value = style.mode;
        get("color-controls").hidden = mode.value !== "color";
        get("lut-controls").hidden = mode.value !== "lut";
        color.replaceChildren(...colors.map(name => new Option(name,name)));
        color.value = style.color;
        modeDropdown.refresh();
        colorDropdown.refresh();
        syncLUTSelection();
        const range = [Math.min(info.Range[0], style.limits[0]), Math.max(info.Range[1], style.limits[1])];
        for (const input of [low, high]) {
            input.min = range[0];
            input.max = range[1];
            input.step = info.Integer ? "1" : "any";
        }
        low.value = style.limits[0];
        high.value = style.limits[1];
        showRange();
        minField.step = maxField.step = info.Integer ? "1" : "any";
        const shades = { cyan:"#00b8df",magenta:"#d126bf",yellow:"#ae8700",
            red:"#d44646",green:"#3b943d",blue:"#4769dd",gray:"#777" };
        rangeTrack.style.setProperty("--limits-color",style.mode === "lut" ? "Highlight" : shades[style.color] || "Highlight");
    }

    channel.addEventListener("change", () => {
        histogramPending = true;
        selected = Number(channel.value);
        updateEditor();
        onChannel(selected);
    });
    function updateMode(value) {
        const style = currentStyle();
        if (!channels[selected - 1]?.Scalar || !style) return;
        style.mode = value;
        if (value === "lut" && !style.lut && catalog.length) {
            const entry = catalog.find(item => item.Name.toLowerCase() === "gray") || catalog[0];
            style.category = entry.Category;
            style.lut = entry.Name;
        }
        updateEditor();
        onStyle(selected);
    }
    mode.addEventListener("change", () => updateMode(mode.value));
    color.addEventListener("change", () => { currentStyle().color = color.value; updateEditor(); onStyle(selected); });
    for (const input of [low, high]) {
        input.addEventListener("input", () => {
            const a = Number(low.value), b = Number(high.value);
            if (a >= b) {
                input.value = currentStyle().limits[input === low ? 0 : 1];
                return;
            }
            if (!editLimits([a,b])) return;
            showRange();
            queueStyle();
        });
    }
    for (const input of [minField,maxField]) {
        input.addEventListener("change",() => {
            const info = channels[selected-1];
            let values = [minField.valueAsNumber,maxField.valueAsNumber];
            if (info.Integer) {
                const [minimum,maximum] = info.NativeRange;
                values = values.map(value => Math.max(minimum,Math.min(maximum,Math.round(value))));
                if (values[0] >= values[1]) {
                    if (input === minField && values[0] < maximum) values[1] = values[0]+1;
                    else values[0] = Math.max(minimum,values[1]-1);
                    if (values[0] === values[1]) values[1] = Math.min(maximum,values[0]+1);
                }
            }
            if (editLimits(values)) onStyle(selected);
            updateEditor();
        });
    }
    get("autoscale").addEventListener("click", () => {
        if (policy === "lock") {
            setPolicy("");
            onPolicy(getPolicy());
        }
        onAuto(selected,method.value);
    });
    keepAuto.addEventListener("click",() => {
        setPolicy(policy === "auto" ? "" : "auto");
        onPolicy(getPolicy());
        if (policy === "auto") onAuto(selected,method.value);
    });
    lock.addEventListener("click",() => {
        if (policy === "lock") {
            setPolicy("");
        } else if (currentStyle()) {
            lockedLimits = currentStyle().limits.slice();
            setPolicy("lock");
        }
        onPolicy(getPolicy());
    });
    get("reset").addEventListener("click",() => {
        setPolicy("");
        onPolicy(getPolicy());
        onAuto(selected,"Data range");
    });
    method.addEventListener("change",() => {
        onPolicy(getPolicy());
        if (policy === "auto") onAuto(selected,method.value);
    });

    return {
        getPolicy,
        setPolicy({ mode = "", method:methodValue, limits } = {}) {
            if (Array.from(method.options).some(option => option.value === methodValue)) {
                method.value = methodValue;
                methodDropdown.refresh();
            }
            lockedLimits = mode === "lock" ? (limits ?? currentStyle()?.limits)?.slice() : undefined;
            setPolicy(mode === "auto" || (mode === "lock" && lockedLimits) ? mode : "");
        },
        setHistogramVisible,
        beginPreview() {
            const read = () => ({ styles, selected, policy, lockedLimits, method:method.value });
            const before = structuredClone(read());
            const originalStyles = styles;
            const histogramBefore = distribution;
            return function revert(force = false) {
                if (styles !== originalStyles || (!force && JSON.stringify(read()) === JSON.stringify(before))) return false;
                clearTimeout(updateTimer);
                updateTimer = dragChannel = draggingLimit = undefined;
                dragChanged = false;
                // Keep the saved style array shared and invalidate asynchronous preview replies.
                const restored = before.styles.map((style,i) => ({
                    ...style, revision:Math.max(style.revision ?? 0,styles[i]?.revision ?? 0)+1
                }));
                styles.splice(0,styles.length,...restored);
                selected = before.selected;
                lockedLimits = before.lockedLimits;
                setPolicy(before.policy);
                method.value = before.method;
                methodDropdown.refresh();
                distribution = histogramBefore;
                histogramPending = false;
                updateEditor();
                return true;
            };
        },
        load(records, entries, canonicalColors, tints, saved) {
            clearTimeout(updateTimer);
            updateTimer = undefined;
            nextUpdate = 0;
            dragChannel = undefined;
            dragChanged = false;
            catalog = normalize(entries);
            channels = normalize(records);
            colors = normalize(canonicalColors);
            colorTints = tints || {};
            styles = saved || channels.map(info => ({
                mode: "color", color: info.Color, category: "", lut: "",
                limits: info.Limits?.length ? info.Limits : info.Range,
                manual: Boolean(info.Limits?.length)
            }));
            selected = 1;
            histogramPending = true;
            closePopups();
            channel.replaceChildren(...channels.map((info, i) => new Option(info.Name || `C${i + 1}`, i + 1)));
            channel.disabled = !channels.length;
            lutPicker.setEntries(catalog);
            updateEditor();
            return styles;
        },
        focusChannel(c) {
            if (c === selected || !channels[c - 1]) return;
            selected = c;
            updateEditor();
        },
        settings(c, auto) {
            const style = styles[c - 1];
            if (!style) return {};
            const { mode, color, category, lut, limits, manual } = style;
            const scalar = channels[c - 1]?.Scalar;
            return { mode, color, category, lut,
                auto: scalar ? auto || (policy === "auto" ? method.value : "") : "",
                limits: scalar && policy === "lock" ? lockedLimits : manual ? limits : [] };
        },
        followsPlane() { return policy !== ""; },
        revision(c) { return styles[c - 1]?.revision || 0; },
        waitForHistogram() { histogramPending = true; },
        result(c, limits, colorbar, auto, revision = this.revision(c), planeHistogram) {
            histogramPending = false;
            distribution = planeHistogram;
            const style = styles[c - 1];
            if (!style || revision !== this.revision(c)) { drawHistogram(); return; }
            if (limits?.length) style.limits = limits;
            if (auto || policy === "lock") style.manual = true;
            if (style.mode === "lut" && colorbar?.colors?.length) this.previews([{Category:style.category,Name:style.lut,Colors:colorbar.colors}]);
            if (c === selected) updateEditor();
        },
        previews(records) {
            lutPicker.previews(records);
            updateAppearanceLabel();
        },
        closePopups,
        dispose() {
            if (signal.aborted) return;
            lifetime.abort();
            clearTimeout(updateTimer);
            for (const dropdown of dropdowns) dropdown.dispose();
            lutPicker.dispose();
            appearancePopup.dispose();
            parent.replaceChildren();
        },
        channel(c) { return channels[c - 1]; },
        mode: updateMode
    };
}
