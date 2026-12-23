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
 * Replace a select's visible UI with the MATLABX disclosure and listbox.
 * The original select retains the value, options, and change event.
 * Call refresh() after changing options or values programmatically.
 * Use fitOptions to fit the widest option and anchor to position the popup
 * relative to a composite control such as a split button.
 */
function createHTMLDropdown(select, label, {
    fitOptions = select.matches("[data-content]"), anchor
} = {}) {
    const listeners = new AbortController();
    const { signal } = listeners;
    const wasHidden = select.hidden;
    const originalLabelFor = select.labels?.[0]?.htmlFor;
    // A disclosure button can toggle the menu even when it is already open.
    const wrapper = document.createElement("div");
    const button = document.createElement("button");
    const menu = document.createElement("div");
    wrapper.className = "display-dropdown";
    menu.className = "display-dropdown-menu";
    menu.setAttribute("role","listbox");
    button.type = "button";
    if (select.id) button.id = select.id + "-button";
    button.setAttribute("aria-label",label);
    button.setAttribute("aria-haspopup","listbox");
    const fieldLabel = select.labels?.[0];
    if (fieldLabel && button.id) fieldLabel.htmlFor = button.id;
    select.hidden = true;
    select.after(wrapper);
    wrapper.append(button,menu);
    function open(value) {
        menu.hidden = !value;
        button.setAttribute("aria-expanded",value);
        if (value) {
            // Keep the popup clear of scrolling panes and accordion clipping.
            const bounds = (anchor ?? button).getBoundingClientRect();
            const below = innerHeight - bounds.bottom;
            const above = bounds.top;
            const openAbove = below < 120 && above > below;
            menu.style.left = `${bounds.left}px`;
            menu.style.width = fitOptions ? "max-content" : `${bounds.width}px`;
            menu.style.minWidth = `${bounds.width}px`;
            menu.style.maxWidth = fitOptions ? (anchor ? `${innerWidth - bounds.left}px` : "100vw") : "";
            menu.style.maxHeight = `${Math.min(200,openAbove ? above : below)}px`;
            menu.style.top = openAbove ? "auto" : `${bounds.bottom}px`;
            menu.style.bottom = openAbove ? `${innerHeight - bounds.top}px` : "auto";
        }
    }
    function refresh() {
        if (signal.aborted) return;
        const selection = select.selectedOptions[0]?.textContent;
        button.textContent = selection || label;
        if (anchor) button.setAttribute("aria-label",selection ? `${label}, ${selection}` : label);
        button.disabled = select.disabled;
        if (menu.hidden) return;
        menu.replaceChildren(...Array.from(select.options,option => {
            const row = document.createElement("button");
            row.type = "button";
            row.textContent = option.textContent;
            row.disabled = option.disabled;
            row.setAttribute("role","option");
            row.setAttribute("aria-selected",option.selected);
            row.addEventListener("click",() => {
                select.value = option.value;
                open(false);
                select.dispatchEvent(new Event("change"));
                button.focus();
            });
            return row;
        }));
        if (fitOptions && !anchor) {
            const left = button.getBoundingClientRect().left;
            menu.style.left = `${Math.max(0,Math.min(left,innerWidth - menu.offsetWidth))}px`;
        }
    }
    button.addEventListener("click",() => {
        open(menu.hidden);
        refresh();
    },{ signal });
    select.addEventListener("change",refresh,{ signal });
    document.addEventListener("pointerdown",event => {
        if (!wrapper.contains(event.target)) open(false);
    },{ signal });
    document.addEventListener("scroll",event => {
        if (!menu.contains(event.target)) open(false);
    },{ capture:true,signal });
    window.addEventListener("resize",() => open(false),{ signal });
    wrapper.addEventListener("focusout",event => {
        if (!wrapper.contains(event.relatedTarget)) open(false);
    },{ signal });
    wrapper.addEventListener("keydown",event => {
        if (event.key === "Escape" && !menu.hidden) {
            open(false);
            button.focus();
            event.preventDefault();
        } else if (["ArrowDown","ArrowUp"].includes(event.key)) {
            if (menu.hidden) { open(true); refresh(); }
            const options = Array.from(menu.querySelectorAll("button:not(:disabled)"));
            const current = options.indexOf(document.activeElement);
            const next = current < 0 ? 0 : (current + options.length + (event.key === "ArrowDown" ? 1 : -1)) % options.length;
            options[next]?.focus();
            event.preventDefault();
        }
    },{ signal });
    open(false);
    refresh();
    return {
        trigger:button, refresh, close:() => open(false),
        dispose() {
            if (signal.aborted) return;
            listeners.abort();
            open(false);
            wrapper.remove();
            select.hidden = wasHidden;
            if (fieldLabel?.htmlFor === button.id) fieldLabel.htmlFor = originalLabelFor;
        }
    };
}
