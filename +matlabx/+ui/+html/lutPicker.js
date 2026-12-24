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
 * Display a searchable catalog of named LUTs, with swatches provided by the app.
 * The default trigger opens a popup. Set popup:false for an inline picker.
 */
let htmlLUTPickerCount = 0;
function createHTMLLUTPicker(control, { popup = true, onSelect = () => {}, requestPreviews = () => {} } = {}) {
    const controller = new AbortController();
    const { signal } = controller;
    const fields = document.createElement("div");
    fields.className = "display-fields";
    fields.innerHTML = `
        <div class="lut-search"><input type="search" aria-label="Search colormaps" placeholder="Search colormaps"></div>
        <div class="lut-list" role="listbox" aria-label="Colormaps"></div>`;
    const search = fields.querySelector("input");
    const list = fields.querySelector(".lut-list");
    if (control.id) {
        const prefix = control.id.replace(/-controls$/,"");
        search.id = prefix + "-search";
        list.id = prefix;
    }

    const normalize = value => Array.isArray(value) ? value : value ? [value] : [];
    const keyFor = ({Category,Name}) => JSON.stringify([Category,Name]);
    const previews = new Map();
    const pending = new Map();
    let catalog = [];
    let current;
    let previewTimer;
    let popover;
    let trigger;
    let triggerSwatch;

    if (popup) {
        fields.classList.add("html-control-popover","lut-popover");
        fields.setAttribute("role","dialog");
        fields.setAttribute("aria-label","Choose lookup table");
        const wrapper = document.createElement("div");
        wrapper.className = "display-dropdown";
        trigger = document.createElement("button");
        trigger.type = "button";
        trigger.id = control.id ? control.id + "-button" : `html-lut-picker-${++htmlLUTPickerCount}`;
        trigger.className = "lut-trigger";
        trigger.setAttribute("aria-haspopup","dialog");
        triggerSwatch = document.createElement("span");
        triggerSwatch.className = "lut-swatch";
        triggerSwatch.setAttribute("aria-hidden","true");
        trigger.append(triggerSwatch);
        wrapper.append(trigger);
        const label = document.createElement("label");
        label.textContent = "LUT";
        label.htmlFor = trigger.id;
        control.append(label,wrapper);
        // Mount with the trigger so the picker can live in a dialog or another popover.
        popover = createHTMLPopover(fields,{ host:control,focusTarget:search });
        trigger.addEventListener("click",() => {
            if (popover.isOpen) popover.close();
            else popover.open(trigger);
        },{ signal });
    } else {
        // Keep the list and search nodes accessible to existing inline callers.
        control.append(...fields.children);
    }

    function queuePreview(entry) {
        const key = keyFor(entry);
        if (previews.has(key) || pending.has(key)) return;
        pending.set(key,entry);
        if (previewTimer !== undefined) return;
        previewTimer = setTimeout(() => {
            previewTimer = undefined;
            const queued = [...pending.entries()].filter(([id]) => !previews.has(id));
            pending.clear();
            for (let index=0; index<queued.length; index+=16) {
                const batch = queued.slice(index,index+16);
                batch.forEach(([id]) => previews.set(id,""));
                requestPreviews(batch.map(([,record]) => record));
            }
        },50);
    }

    const inView = new IntersectionObserver(records => {
        if (signal.aborted) return;
        for (const record of records) {
            if (!record.isIntersecting) continue;
            const [Category,Name] = JSON.parse(record.target.dataset.key);
            queuePreview({Category,Name});
            inView.unobserve(record.target);
        }
    },{ root:list });

    function refreshSelection() {
        const selected = current ? keyFor(current) : "";
        for (const row of list.children) row.setAttribute("aria-selected",row.dataset.key === selected);
        if (!trigger) return;
        const description = current ? `${current.Name} · ${current.Category}` : "Choose lookup table…";
        trigger.title = description;
        trigger.setAttribute("aria-label","LUT, " + description);
        triggerSwatch.style.background = previews.get(selected) || "";
        if (current && !control.hidden) queuePreview(current);
    }

    function render() {
        const query = search.value.trim().toLowerCase();
        inView.disconnect();
        list.replaceChildren();
        for (const entry of catalog) {
            if (!`${entry.Name} ${entry.Category}`.toLowerCase().includes(query)) continue;
            const row = document.createElement("button");
            const swatch = document.createElement("span");
            row.type = "button";
            row.dataset.key = keyFor(entry);
            row.setAttribute("role","option");
            swatch.className = "lut-swatch";
            swatch.style.background = previews.get(row.dataset.key) || "";
            if (popup) {
                const title = document.createElement("span");
                const category = document.createElement("span");
                category.className = "lut-category";
                category.textContent = " · " + entry.Category;
                title.append(entry.Name,category);
                row.append(title,swatch);
            } else {
                row.append(`${entry.Name} · ${entry.Category}`,swatch);
            }
            list.append(row);
            if (!previews.has(row.dataset.key)) inView.observe(row);
        }
        refreshSelection();
    }

    search.addEventListener("input",render,{ signal });
    // Search and result rows share keyboard navigation without intercepting Escape.
    function navigate(event) {
        if (!["ArrowDown","ArrowUp"].includes(event.key)) return;
        const rows = Array.from(list.children);
        if (!rows.length) return;
        const index = rows.indexOf(document.activeElement);
        const down = event.key === "ArrowDown";
        const next = index < 0 ? (down ? rows[0] : rows.at(-1)) : rows[index + (down ? 1 : -1)];
        (next ?? search).focus();
        event.preventDefault();
    }
    search.addEventListener("keydown",navigate,{ signal });
    list.addEventListener("keydown",navigate,{ signal });
    list.addEventListener("click",event => {
        const row = event.target.closest("button[data-key]");
        if (!row || !list.contains(row)) return;
        const [Category,Name] = JSON.parse(row.dataset.key);
        current = { Category,Name };
        refreshSelection();
        popover?.close();
        onSelect(current);
    },{ signal });

    return {
        trigger,
        swatchFor(entry) { return previews.get(keyFor(entry)) || ""; },
        setEntries(entries) {
            catalog = normalize(entries);
            render();
        },
        setSelection(entry) {
            current = entry?.Name ? entry : undefined;
            if (control.hidden) popover?.close(false);
            refreshSelection();
        },
        previews(records) {
            for (const record of normalize(records)) {
                if (!record.Colors?.length) continue;
                const key = keyFor(record);
                const gradient = `linear-gradient(to right,${record.Colors.join(",")})`;
                previews.set(key,gradient);
                for (const row of list.children) {
                    if (row.dataset.key === key) row.querySelector(".lut-swatch").style.background = gradient;
                }
            }
            refreshSelection();
        },
        close() { popover?.close(false); },
        dispose() {
            if (signal.aborted) return;
            controller.abort();
            inView.disconnect();
            clearTimeout(previewTimer);
            popover?.dispose();
            control.replaceChildren();
            pending.clear();
            previews.clear();
        }
    };
}
