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
 * Return the standard layouts in toolbar order. Each matrix cell names its
 * one-based pane ID. Repeated IDs form a single rectangular pane.
 */
function htmlShellLayouts() {
    const single = [[1,1],[1,1]];
    const stacked = [[1,1],[2,2]];
    const grid = [[1,2],[3,4]];
    const layouts = [
        { id:"single", label:"One pane", tiles:[[1]] },
        { id:"side-by-side", label:"Side by side", tiles:[[1,2]] },
        { id:"stacked", label:"Stacked panes", tiles:[[1],[2]] },
        { id:"grid", label:"Four-pane grid", tiles:grid }
    ];
    const areas = [["single",single],["stacked",stacked],["grid",grid]];
    for (const [leftName,left] of areas) {
        for (const [rightName,right] of areas) {
            if (left === single && right === single) continue;
            const offset = Math.max(...left.flat());
            const tiles = left.map((row,index) => [...row,...right[index].map(id => id + offset)]);
            layouts.push({ id:`left-${leftName}-right-${rightName}`,
                label:`Left: ${leftName}, right: ${rightName}`, tiles });
        }
    }
    return layouts;
}

/**
 * Bind layout controls and resizable rails in an app-owned document or root.
 * The app supplies pane elements in ID order and rail buttons that reference
 * sidebar IDs with aria-controls. Layout changes move only grid areas and
 * visibility, so hidden panes keep their content and listeners.
 *
 * options.layouts supplies {id,label,tiles} records. Without an override,
 * MATLABX offers each standard layout whose pane IDs fit the supplied array.
 * options.onLayoutChange receives {id,visible,revealed} after layout updates.
 * options.sidebars.left/right accept width, minimum and maximum in CSS pixels.
 */
function createAppShell(root, panes, options = {}) {
    const views = root.querySelector(".views");
    const layoutControls = root.querySelector(".layout-controls");
    const layouts = options.layouts ?? htmlShellLayouts().filter(layout => Math.max(...layout.tiles.flat()) <= panes.length);
    const buttonsByLayout = new Map();
    let activeLayout;
    let visible = [];

    function setLayout(id) {
        if (id === activeLayout) return;
        const layout = layouts.find(entry => entry.id === id);
        if (!layout) throw new RangeError(`Unknown workspace layout: ${id}`);
        const { tiles } = layout;
        const next = [...new Set(tiles.flat())].sort((a,b) => a-b);
        const revealed = next.filter(pane => !visible.includes(pane));
        const columns = tiles[0].length;
        const rows = tiles.length;
        views.style.gridTemplateAreas = tiles.map(row => `"${row.map(pane => `pane${pane}`).join(" ")}"`).join(" ");
        views.style.gridTemplateColumns = `repeat(${columns},minmax(${columns > 2 ? 130 : 260}px,1fr))`;
        views.style.gridTemplateRows = `repeat(${rows},minmax(${rows === 1 ? 0 : 160}px,1fr))`;
        panes.forEach((pane,index) => {
            pane.hidden = !next.includes(index+1);
            if (!pane.hidden) pane.style.gridArea = `pane${index+1}`;
        });
        for (const [key,button] of buttonsByLayout) button.setAttribute("aria-pressed",key === id);
        activeLayout = id;
        visible = next;
        options.onLayoutChange?.({ id, visible:[...visible], revealed });
    }

    for (const { id,label,tiles } of layouts) {
        const columns = tiles[0]?.length;
        const rows = tiles.length;
        // CSS grid areas must be rectangular and every ID must name a pane.
        if (!columns || tiles.some(row => row.length !== columns ||
            row.some(pane => !Number.isInteger(pane) || pane < 1 || pane > panes.length))) {
            throw new RangeError(`Invalid pane IDs or grid dimensions for layout: ${id}`);
        }
        for (const pane of new Set(tiles.flat())) {
            const cells = tiles.flatMap((row,y) => row.flatMap((id,x) => id === pane ? [[x,y]] : []));
            const xs = cells.map(([x]) => x), ys = cells.map(([,y]) => y);
            if ((Math.max(...xs)-Math.min(...xs)+1)*(Math.max(...ys)-Math.min(...ys)+1) !== cells.length) {
                throw new RangeError(`Pane ${pane} must occupy a rectangle in layout: ${id}`);
            }
        }
        const button = document.createElement("button");
        button.type = "button";
        button.title = label;
        button.setAttribute("aria-label",label);
        button.setAttribute("aria-pressed","false");
        const lines = [];
        tiles.forEach((row,y) => row.forEach((pane,x) => {
            if (x && pane !== row[x-1]) lines.push(`M${16*x/columns} ${12*y/rows}v${12/rows}`);
            if (y && pane !== tiles[y-1][x]) lines.push(`M${16*x/columns} ${12*y/rows}h${16/columns}`);
        }));
        button.innerHTML = `<svg class="layout-icon" viewBox="0 0 16 12" aria-hidden="true">
            <path d="${lines.join(" ")}" fill="none" stroke="currentColor"/>
        </svg>`;
        button.addEventListener("click",() => setLayout(id));
        layoutControls.append(button);
        buttonsByLayout.set(id,button);
    }

    // Resize each side independently and keep its width when switching panels.
    const workspace = root.querySelector(".workspace");
    const sidebars = {};
    for (const side of ["left","right"]) {
        const rail = workspace.querySelector(`[data-rail="${side}"]`);
        const handle = workspace.querySelector(`[data-resize-side="${side}"]`);
        if (!rail || !handle) continue;
        const direction = side === "left" ? 1 : -1;
        // Sidebar widths are instance-local and are remembered across collapse.
        const { minimum = 180, maximum = 440, width: initialWidth = side === "left" ? 235 : 240 } = options.sidebars?.[side] ?? {};
        let width = initialWidth;
        let resize;
        const buttons = () => [...rail.querySelectorAll("button[aria-controls]")];
        const selected = () => buttons().find(button => button.getAttribute("aria-expanded") === "true");
        function show(button) {
            for (const candidate of buttons()) {
                const visible = candidate === button;
                candidate.setAttribute("aria-expanded",visible);
                const panel = root.querySelector(`#${CSS.escape(candidate.getAttribute("aria-controls"))}`);
                if (panel) panel.hidden = !visible;
            }
            handle.hidden = !button;
        }
        function setWidth(value) {
            width = Math.min(maximum,Math.max(minimum,value));
            workspace.style.setProperty(`--sidebar-${side}-width`,`${width}px`);
            handle.setAttribute("aria-valuenow",Math.round(width));
        }
        function endResize() {
            resize = undefined;
            workspace.classList.remove("is-resizing");
        }
        handle.setAttribute("aria-valuemin",minimum);
        handle.setAttribute("aria-valuemax",maximum);
        setWidth(width);
        show(selected());
        rail.addEventListener("click",event => {
            const button = event.target.closest("button[aria-controls]");
            if (button && rail.contains(button)) show(selected() === button ? undefined : button);
        });
        sidebars[side] = {
            setWidth,
            get width() { return width; },
            activate(id) {
                const button = id == null ? undefined : buttons().find(item => item.getAttribute("aria-controls") === id && !item.hidden);
                show(button);
            },
            setVisible(id, visible) {
                const button = buttons().find(item => item.getAttribute("aria-controls") === id);
                if (!button) return;
                const wasOpen = selected() === button;
                const hadFocus = button.contains(document.activeElement) ||
                    root.querySelector(`#${CSS.escape(id)}`)?.contains(document.activeElement);
                button.hidden = !visible;
                if (!visible && wasOpen) show(undefined);
                if (!visible && hadFocus) {
                    const next = buttons().find(item => !item.hidden);
                    (next || layoutControls.querySelector('[aria-pressed="true"]'))?.focus();
                }
            }
        };
        handle.addEventListener("pointerdown",event => {
            if (event.button !== 0) return;
            resize = { x:event.clientX, width };
            if (event.isTrusted) handle.setPointerCapture(event.pointerId);
            workspace.classList.add("is-resizing");
            event.preventDefault();
        });
        handle.addEventListener("pointermove",event => {
            if (!resize) return;
            const value = resize.width + direction*(event.clientX-resize.x);
            // Keep the panel at minimum width until the pointer reaches the rail.
            const railBounds = rail.getBoundingClientRect();
            const reachedRail = side === "left" ? event.clientX <= railBounds.right : event.clientX >= railBounds.left;
            if (value <= minimum && reachedRail) {
                const button = selected();
                setWidth(resize.width);
                show(undefined);
                endResize();
                button?.focus();
            } else setWidth(value);
        });
        for (const event of ["pointerup","pointercancel","lostpointercapture"]) handle.addEventListener(event,endResize);
        handle.addEventListener("keydown",event => {
            if (event.key === "Enter") { const button = selected(); show(undefined); button?.focus(); }
            else if (["ArrowLeft","ArrowRight"].includes(event.key)) {
                setWidth(width+direction*(event.key === "ArrowLeft" ? -12 : 12));
                event.preventDefault();
            }
        });
    }

    return { setLayout, sidebars, get layout() { return activeLayout; } };
}
