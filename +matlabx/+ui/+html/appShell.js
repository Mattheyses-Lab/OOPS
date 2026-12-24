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
 * options.menuBar supplies menus, onCommand and an optional accessible label.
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

    const menuBar = options.menuBar
        ? createAppMenuBar(root.querySelector(".menu-bar"),options.menuBar)
        : undefined;
    return { setLayout, sidebars, menuBar, get layout() { return activeLayout; } };
}

/**
 * Mount application commands in a horizontal menu bar. Each definition has
 * a unique id and label, plus optional enabled, visible, and checked states.
 * A definition with items opens a submenu. Leaf items dispatch their ID to
 * onCommand; the app owns the action and any checked state.
 * A separator in an items array is declared as {separator:true}.
 */
function createAppMenuBar(bar, { menus, onCommand, label = "Application menu" }) {
    const items = new Map();
    // One open branch per depth, starting with a top-level menu.
    const open = [];
    const doc = bar.ownerDocument;
    bar.classList.add("menu-bar");
    bar.setAttribute("role","menubar");
    bar.setAttribute("aria-label",label);

    function applyState(item, state) {
        const { button, text } = item;
        if ("label" in state) text.textContent = state.label;
        if ("enabled" in state) button.disabled = !state.enabled;
        if ("visible" in state) button.hidden = !state.visible;
        if ("checked" in state && !item.menu) {
            button.setAttribute("role",typeof state.checked === "boolean" ? "menuitemcheckbox" : "menuitem");
            if (typeof state.checked === "boolean") button.setAttribute("aria-checked",state.checked);
            else button.removeAttribute("aria-checked");
        }
    }

    function makeItems(definitions, parent = null) {
        return definitions.map(definition => {
            if (parent && definition.separator) return { divider:contextMenuSeparator(doc) };
            const { id,label,items: children } = definition;
            if (items.has(id)) throw new Error(`Duplicate menu item ID: ${id}`);
            const button = doc.createElement("button");
            const text = doc.createElement("span");
            const item = { id,button,text,parent,depth:parent ? parent.depth+1 : 0 };
            button.type = "button";
            button.tabIndex = -1;
            button.setAttribute("role","menuitem");
            button.append(text);
            items.set(id,item);
            if (children) {
                const menu = doc.createElement("div");
                menu.className = "app-menu-popup menu-popup";
                // Menus are siblings. Keep each nested popup above its ancestors.
                menu.style.zIndex = item.depth + 1;
                menu.setAttribute("role","menu");
                menu.setAttribute("aria-label",label);
                menu.hidden = true;
                button.setAttribute("aria-haspopup","menu");
                button.setAttribute("aria-expanded","false");
                item.menu = menu;
                item.children = makeItems(children,item);
                menu.append(...item.children.map(child => child.button ?? child.divider));
                updateSeparators(item.children);
                bar.append(menu);
            }
            applyState(item,definition);
            if (parent) button.addEventListener("pointerenter",event => {
                if (event.pointerType === "touch" || open[item.depth-1] !== parent || open[item.depth] === item) return;
                if (item.menu && !button.disabled) show(item,{ focus:false });
                else closeFrom(item.depth);
            });
            button.addEventListener("click",() => activate(item));
            button.addEventListener("keydown",event => navigate(item,event));
            return item;
        });
    }

    const top = makeItems(menus);
    bar.prepend(...top.map(item => item.button));

    function available(group) {
        return group.filter(({ button }) => button && !button.hidden && !button.disabled);
    }

    function updateSeparators(group) {
        // Hold one divider until a following visible command confirms it belongs.
        let seenCommand = false;
        let pending;
        for (const { button,divider } of group) {
            if (divider) {
                divider.hidden = true;
                if (seenCommand) pending ??= divider;
            } else if (!button.hidden) {
                if (pending) pending.hidden = false;
                pending = undefined;
                seenCommand = true;
            }
        }
    }

    function focusTop(item) {
        for (const entry of top) entry.button.tabIndex = entry === item ? 0 : -1;
        item?.button.focus();
    }

    function closeFrom(depth = 0) {
        while (open.length > depth) {
            const item = open.pop();
            item.menu.hidden = true;
            item.button.setAttribute("aria-expanded","false");
        }
    }

    function show(item, { last = false, focus = true } = {}) {
        closeFrom(item.depth);
        const { menu,button,parent } = item;
        menu.hidden = false;
        button.setAttribute("aria-expanded","true");
        const bounds = button.getBoundingClientRect();
        const parentBounds = parent?.menu.getBoundingClientRect();
        const { clientWidth: width } = doc.documentElement;
        // Overlap the parent's border by one pixel for a continuous hover path.
        let x = bounds.left;
        if (parentBounds) {
            const right = parentBounds.right - 1;
            x = right + menu.offsetWidth <= width ? right : parentBounds.left - menu.offsetWidth + 1;
        }
        positionPopup(menu,x,parent ? bounds.top : bounds.bottom);
        open.push(item);
        const children = available(item.children);
        if (focus) (last ? children.at(-1) : children[0])?.button.focus();
    }

    function activate(item) {
        if (item.button.disabled || item.button.hidden) return;
        if (!item.parent) focusTop(item);
        if (item.menu) {
            if (!item.parent && open[item.depth] === item) closeFrom(item.depth);
            else show(item);
        } else {
            const root = open[0];
            closeFrom();
            focusTop(root);
            onCommand?.(item.id);
        }
    }

    function navigate(item,event) {
        const { key } = event;
        const { parent } = item;
        const peers = available(parent ? parent.children : top);
        const index = peers.indexOf(item);
        const sibling = step => peers[(index+step+peers.length)%peers.length];
        if (key === "Escape" && open.length) {
            const branch = parent ?? open[0];
            closeFrom(branch.depth);
            branch.button.focus();
        } else if (!parent && ["ArrowLeft","ArrowRight","Home","End"].includes(key)) {
            const next = key === "Home" ? peers[0] : key === "End" ? peers.at(-1) : sibling(key === "ArrowLeft" ? -1 : 1);
            const wasOpen = open.length > 0;
            closeFrom();
            focusTop(next);
            if (wasOpen && next.menu) show(next);
        } else if (!parent && item.menu && ["ArrowDown","ArrowUp"].includes(key)) {
            show(item,{ last:key === "ArrowUp" });
        } else if (parent && ["ArrowDown","ArrowUp","Home","End"].includes(key)) {
            closeFrom(item.depth);
            const next = key === "Home" ? peers[0] : key === "End" ? peers.at(-1) : sibling(key === "ArrowUp" ? -1 : 1);
            next.button.focus();
        } else if (parent && key === "ArrowRight" && item.menu) {
            show(item);
        } else if (parent && key === "ArrowLeft") {
            closeFrom(parent.depth);
            parent.button.focus();
        } else return;
        event.preventDefault();
    }

    function dismissOutside(event) {
        if (!bar.contains(event.target)) closeFrom();
    }
    doc.addEventListener("pointerdown",dismissOutside);
    doc.addEventListener("focusin",dismissOutside);
    doc.defaultView.addEventListener("resize",() => closeFrom());

    function updateTabStop() {
        const entries = available(top);
        if (!entries.some(item => item.button.tabIndex === 0)) {
            for (const item of top) item.button.tabIndex = item === entries[0] ? 0 : -1;
        }
    }
    updateTabStop();
    return {
        setItem(id,state) {
            const item = items.get(id);
            if (!item) throw new RangeError(`Unknown menu item: ${id}`);
            const focused = item.button === doc.activeElement;
            const branchOpen = open.includes(item);
            applyState(item,state);
            if (item.parent && "visible" in state) updateSeparators(item.parent.children);
            if (item.button.hidden || item.button.disabled) {
                if (branchOpen) closeFrom(item.depth);
                if (focused || branchOpen) {
                    if (item.parent) (available(item.parent.children)[0] ?? item.parent).button.focus();
                    else focusTop(available(top)[0]);
                }
            }
            if (item.menu && "label" in state) item.menu.setAttribute("aria-label",state.label);
            updateTabStop();
        },
        close() { closeFrom(); }
    };
}

// Keep a fixed-position menu popup within its document viewport.
function positionPopup(popup, x, y) {
    const { clientWidth, clientHeight } = popup.ownerDocument.documentElement;
    popup.style.left = `${Math.max(0,Math.min(x,clientWidth-popup.offsetWidth))}px`;
    popup.style.top = `${Math.max(0,Math.min(y,clientHeight-popup.offsetHeight))}px`;
}

// Filter menu items by stable ID and keep separators only between visible items.
function visibleContextMenuEntries(entries, hidden, preceded = false) {
    const visible = [];
    let separator = false;
    for (const entry of entries) {
        if (!entry) {
            separator = preceded || visible.length > 0;
        } else if (!hidden.has(entry[0])) {
            if (separator) visible.push(null);
            visible.push(entry);
            separator = false;
        }
    }
    return visible;
}

function contextMenuSeparator(doc = document) {
    const divider = doc.createElement("hr");
    divider.setAttribute("role","separator");
    divider.className = "menu-separator";
    return divider;
}

// Anchor an interactive panel to a control or to a point supplied by the caller.
function createHTMLPopover(panel, { focusTarget = panel, onClose = () => {}, host = document.body } = {}) {
    const controller = new AbortController();
    const { signal } = controller;
    let anchor;
    let getBounds;
    panel.hidden = true;
    host.append(panel);

    function position() {
        if (!anchor) return;
        if (!anchor.isConnected || !anchor.getClientRects().length) { close(false); return; }
        const bounds = getBounds();
        const gap = 4;
        const below = innerHeight-bounds.bottom-gap;
        const above = bounds.top-gap;
        const top = below >= panel.offsetHeight || below >= above
            ? bounds.bottom+gap : bounds.top-panel.offsetHeight-gap;
        positionPopup(panel,bounds.left,top);
    }

    function close(restoreFocus = true) {
        if (!anchor) return;
        const previous = anchor;
        anchor = getBounds = undefined;
        panel.hidden = true;
        previous.removeAttribute("aria-expanded");
        onClose();
        if (restoreFocus && previous.isConnected) previous.focus({ preventScroll:true });
    }

    document.addEventListener("pointerdown",event => {
        if (anchor && !panel.contains(event.target) && !anchor.contains(event.target)) close(false);
    },{ signal });
    panel.addEventListener("keydown",event => {
        if (anchor && event.key === "Escape" && !event.defaultPrevented) {
            close();
            event.preventDefault();
        }
    },{ signal });
    document.addEventListener("scroll",event => {
        if (anchor && !panel.contains(event.target)) position();
    },{ capture:true,signal });
    window.addEventListener("resize",position,{ signal });

    return {
        open(target, bounds = () => target.getBoundingClientRect()) {
            if (signal.aborted) return;
            if (anchor && anchor !== target) close(false);
            anchor = target;
            getBounds = bounds;
            anchor.setAttribute("aria-expanded","true");
            panel.hidden = false;
            position();
            if (anchor) focusTarget.focus({ preventScroll:true });
        },
        close,
        get isOpen() { return Boolean(anchor); },
        dispose() {
            if (signal.aborted) return;
            controller.abort();
            close(false);
            panel.remove();
        }
    };
}
