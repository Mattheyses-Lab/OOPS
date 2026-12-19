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
 * toolbarPlacement?, contextActions?}. The provider receives {revision},
 * a reset token that can be included in per-axis uirevision values.
 * A stable source ID preserves navigation across refreshes. Reset increments
 * the token without writing limits back to the provider.
 *
 * options.onEvent(name,event) receives native Plotly click, hover, selection
 * and relayout payloads. options.onToolbarPlacement(value) can persist
 * placement externally. Without it, the host keeps a pane-local override.
 */
function createPlotHost(view, options = {}) {
    view.classList.add("plot-view");
    view.innerHTML = '<div class="plot-frame"><div class="plot"></div></div><p class="plot-status" aria-live="polite"></p>';
    const graph = view.querySelector(".plot");
    const frame = view.querySelector(".plot-frame");
    const status = view.querySelector(".plot-status");
    let source;
    let current;
    let placementOverride;
    let pending = false;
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
        ["zoom","Zoom","⌕"], ["pan","Pan","✥"], ["select","Box select","□"],
        ["lasso","Lasso select","〰"], ["reset","Reset view","↺"]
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
        button.textContent = icon;
        button.addEventListener("click", () => runTool(action));
        toolbar.append(button);
        return button;
    });
    addToolbarCollapse(toolbar);
    view.prepend(toolbar);

    // Keep the popup outside the pane so it can extend past the plot bounds.
    const menu = document.createElement("div");
    menu.className = "plot-context-menu";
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
        const floating = toolbarPlacement() === "overlay";
        const actions = tools.filter(([action]) => supportsTool(action))
            .map(([action,label]) => [label, () => runTool(action),
                action === "reset" ? undefined : action === dragMode()]);
        actions.push([floating ? "Dock toolbar above plot" : "Place toolbar on plot", () => {
            const value = floating ? "docked" : "overlay";
            if (options.onToolbarPlacement) options.onToolbarPlacement(value);
            else placementOverride = value;
            request();
        }]);
        for (const { label, run } of current.contextActions ?? []) actions.push([label,run]);
        menu.replaceChildren(...actions.map(([label,run,checked]) => {
            const button = document.createElement("button");
            button.type = "button";
            button.setAttribute("role",checked === undefined ? "menuitem" : "menuitemradio");
            if (checked !== undefined) button.setAttribute("aria-checked",checked);
            button.textContent = checked ? `✓ ${label}` : label;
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
    frame.addEventListener("contextmenu",openMenu,true);
    document.addEventListener("pointerdown",event => {
        if (!menu.contains(event.target)) closeMenu();
    });
    menu.addEventListener("focusout",event => {
        if (!menu.contains(event.relatedTarget)) closeMenu();
    });
    menu.addEventListener("keydown",event => {
        if (event.key === "Escape") { event.preventDefault(); closeMenu(true); }
        if (!["ArrowUp","ArrowDown"].includes(event.key)) return;
        const items = [...menu.children];
        const index = items.indexOf(document.activeElement);
        const step = event.key === "ArrowUp" ? -1 : 1;
        items[(index + step + items.length) % items.length].focus();
        event.preventDefault();
    });

    function updateToolbar() {
        const floating = toolbarPlacement() === "overlay";
        toolbar.classList.toggle("is-overlay", floating);
        toolbar.classList.toggle("is-hover", current.toolbar === "hover");
        toolbar.hidden = current.toolbar === "hide";
        buttons.forEach((button,index) => {
            const action = tools[index][0];
            button.hidden = !supportsTool(action);
            if (action !== "reset") button.setAttribute("aria-pressed",action === dragMode());
        });
    }

    function request() {
        if (queued) return;
        queued = true;
        if (!pending) requestAnimationFrame(draw);
    }

    async function draw() {
        queued = false;
        if (!source || !frame.clientWidth || !frame.clientHeight) return;
        if (!window.Plotly) {
            status.textContent = "The plot renderer could not load.";
            return;
        }

        pending = true;
        try {
            const revision = `${modeRevision}:${viewRevision}`;
            current = source.build({ revision });
            updateToolbar();
            const style = getComputedStyle(view);
            const foreground = style.getPropertyValue("--plot-foreground").trim() || "#262626";
            const background = style.getPropertyValue("--plot-background").trim() || "#fff";
            const layout = current.layout ?? {};
            view.style.backgroundColor = layout.paper_bgcolor ?? background;
            status.textContent = "";
            const initialized = typeof graph.on === "function";
            await Plotly.react(graph,current.traces ?? [],{
                font:{ color:foreground, family:"system-ui, sans-serif" },
                paper_bgcolor:background, plot_bgcolor:background,
                margin:{ l:52, r:18, t:56, b:46 },
                uirevision:revision,
                ...layout,
                width:frame.clientWidth, height:frame.clientHeight,
                dragmode:dragMode()
            },{ ...current.config, displaylogo:false, displayModeBar:false });
            if (!initialized) {
                for (const name of ["click","hover","unhover","selected","deselect","relayout"]) {
                    graph.on(`plotly_${name}`,event => options.onEvent?.(name,event));
                }
            }
        } catch (error) {
            status.textContent = `Could not draw plot: ${error.message}`;
        } finally {
            pending = false;
            if (queued) requestAnimationFrame(draw);
        }
    }

    new ResizeObserver(request).observe(frame);
    return {
        request,
        setSource(id, build) {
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
        // Export the last completed render using Plotly's format and size options.
        toImage(options) { return Plotly.toImage(graph,options); }
    };
}
