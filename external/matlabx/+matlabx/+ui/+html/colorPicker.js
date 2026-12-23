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


// Replace the native picker UI while retaining its value and input event API.
let htmlColorPickerCount = 0;
function createHTMLColorPicker(input, popupHost = input.closest("dialog") ?? input.ownerDocument.body) {
    const listeners = new AbortController();
    const { signal } = listeners;
    const wasHidden = input.hidden;
    const doc = input.ownerDocument;
    const button = document.createElement("button");
    const popover = document.createElement("div");
    // A type=hidden backing input has no labels collection.
    const fallbackLabels = () => [...new Set([
        ...(input.id ? doc.querySelectorAll(`label[for="${CSS.escape(input.id)}"]`) : []),
        input.closest("label")
    ].filter(Boolean))];
    const labels = Array.from(input.labels ?? fallbackLabels(),label => [label,label.htmlFor]);
    button.type = "button";
    button.className = "color-picker-button";
    button.id = input.id ? `${input.id}-button` : `html-color-picker-${++htmlColorPickerCount}`;
    button.setAttribute("aria-label",labels[0]?.[0].textContent || "Choose color");
    button.setAttribute("aria-haspopup","dialog");
    popover.className = "color-picker-popover";
    popover.setAttribute("role","dialog");
    popover.setAttribute("aria-label",button.getAttribute("aria-label"));
    popover.innerHTML = `
        <div class="color-saturation" aria-hidden="true"><span></span></div>
        <label>Hue <input type="range" min="0" max="359" value="0"></label>
        <div class="color-rgb">
            <label>R <input type="number" min="0" max="255" value="0"></label>
            <label>G <input type="number" min="0" max="255" value="0"></label>
            <label>B <input type="number" min="0" max="255" value="0"></label>
        </div>
        <label>Hex <input type="text" maxlength="7"></label>`;
    input.hidden = true;
    input.after(button);
    for (const [label] of labels) label.htmlFor = button.id;
    popupHost.append(popover);
    const saturation = popover.querySelector(".color-saturation");
    const marker = saturation.firstElementChild;
    const hue = popover.querySelector('input[type="range"]');
    const rgbFields = [...popover.querySelectorAll('input[type="number"]')];
    const hex = popover.querySelector('input[type="text"]');
    let hsv = [0, 0, 0];

    function rgbToHsv(rgb) {
        const [r,g,b] = rgb.map(value => value / 255);
        const max = Math.max(r,g,b), min = Math.min(r,g,b), span = max-min;
        let angle = hsv[0];
        if (span) {
            if (max === r) angle = 60 * ((g-b)/span);
            else if (max === g) angle = 60 * (2+(b-r)/span);
            else angle = 60 * (4+(r-g)/span);
        }
        return [(angle+360)%360,max ? span/max : 0,max];
    }

    function hsvToRgb() {
        const [h,s,v] = hsv;
        const sample = n => {
            const k = (n+h/60)%6;
            return Math.round(255*(v-v*s*Math.max(0, Math.min(k,4-k,1))));
        };
        return [sample(5),sample(3),sample(1)];
    }

    function refresh() {
        const rgb = hsvToRgb();
        const value = "#" + rgb.map(channel => channel.toString(16).padStart(2,"0")).join("");
        button.style.setProperty("--picker-color",value);
        button.textContent = value.toUpperCase();
        saturation.style.setProperty("--picker-hue",`hsl(${hsv[0]} 100% 50%)`);
        marker.style.left = `${hsv[1]*100}%`;
        marker.style.top = `${(1-hsv[2])*100}%`;
        hue.value = Math.round(hsv[0])%360;
        rgbFields.forEach((field,i) => {field.value = rgb[i];});
        hex.value = value;
        return value;
    }
    function commit() {
        const value = refresh();
        if (value !== input.value) {
            input.value = value;
            input.dispatchEvent(new Event("input",{bubbles:true}));
        }
    }
    function readInput() {
        const value = /^#[0-9a-f]{6}$/i.test(input.value) ? input.value : "#000000";
        hsv = rgbToHsv(value.slice(1).match(/../g).map(value => parseInt(value,16)));
        refresh();
    }
    function popup(open) {
        popover.hidden = !open;
        button.setAttribute("aria-expanded",open);
        if (open) {
            readInput();
            const box = button.getBoundingClientRect();
            popover.style.left = `${Math.max(0,Math.min(box.left,innerWidth-popover.offsetWidth-6))}px`;
            const below = box.bottom+popover.offsetHeight <= innerHeight;
            popover.style.top = `${Math.max(0,below ? box.bottom+4 : box.top-popover.offsetHeight-4)}px`;
        }
    }
    button.addEventListener("click",() => popup(popover.hidden),{ signal });
    input.addEventListener("click",event => event.preventDefault(),{ signal });
    input.addEventListener("input",() => {
        // External updates synchronize the swatch while HSV drags keep their exact hue.
        if (popover.hidden) readInput();
    },{ signal });
    doc.addEventListener("pointerdown",event => {
        if (!popover.contains(event.target) && !button.contains(event.target)) popup(false);
    },{ signal });
    doc.addEventListener("keydown",event => {
        if (!popover.hidden && event.key === "Escape") {
            event.preventDefault();
            popup(false);
            button.focus();
        }
    },{ signal });
    hue.addEventListener("input",() => { hsv[0] = hue.valueAsNumber; commit(); },{ signal });
    function setSaturation(event) {
        const box = saturation.getBoundingClientRect();
        const clamp = number => Math.min(1,Math.max(0,number));
        hsv[1] = clamp((event.clientX-box.left)/box.width);
        hsv[2] = 1-clamp((event.clientY-box.top)/box.height);
        commit();
    }
    saturation.addEventListener("pointerdown",event => {
        if (event.button !== 0) return;
        if (event.isTrusted) saturation.setPointerCapture(event.pointerId);
        setSaturation(event);
    },{ signal });
    saturation.addEventListener("pointermove",event => {
        if (saturation.hasPointerCapture(event.pointerId)) setSaturation(event);
    },{ signal });
    for (const field of rgbFields) {
        field.addEventListener("change",() => {
            const rgb = rgbFields.map(input => input.valueAsNumber);
            if (rgb.every(Number.isFinite)) hsv = rgbToHsv(rgb.map(value => Math.round(Math.max(0,Math.min(255,value)))));
            commit();
        },{ signal });
    }
    hex.addEventListener("change",() => {
        const valid = /^#?([0-9a-f]{6})$/i.exec(hex.value.trim());
        if (valid) hsv = rgbToHsv(valid[1].match(/../g).map(value => parseInt(value,16)));
        commit();
    },{ signal });
    popup(false);
    readInput();
    button.disabled = input.disabled;
    return {
        trigger:button,
        dispose() {
            if (signal.aborted) return;
            listeners.abort();
            popup(false);
            popover.remove();
            button.remove();
            input.hidden = wasHidden;
            for (const [label,originalFor] of labels) {
                if (label.htmlFor === button.id) label.htmlFor = originalFor;
            }
        }
    };
}
