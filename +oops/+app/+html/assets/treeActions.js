/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Install shared context menu and drag-reorder behavior for the project trees.
function createTreeActions(send,getModel,editRow,host=document.body) {
    // Reuse one menu element for all trees bound through this factory.
    const menu = document.createElement("div");
    menu.className = "menu-popup tree-context-menu";
    menu.setAttribute("role","menu");
    menu.hidden = true;
    host.append(menu);

    // Tie document and window listeners to the owning dialog’s lifetime.
    const listener = new AbortController();

    if (host instanceof HTMLDialogElement) host.addEventListener("close",()=>listener.abort(),{once:true});

    // Track the dragged row, current drop marker, and row that should regain focus when the menu
    // closes.
    // Current reorder gesture, its insertion marker, and the element used to restore menu focus.
    let drag, indicator, menuOwner;

    // Dismiss the row menu and optionally restore focus to its owner.
    function closeMenu(restoreFocus=false) {
        menu.hidden = true;

        if (restoreFocus) menuOwner?.focus({preventScroll:true});
        menuOwner = undefined;
    }

    // Remove the current drop-position marking from the tree.
    function clearIndicator() {
        indicator?.row.classList.remove("drop-before","drop-after");
        indicator = undefined;
    }

    // Clear reorder state and the visual drop indicator.
    function finishDrag() {
        clearIndicator();
        drag?.row.classList.remove("tree-dragging");
        drag = undefined;
    }

    document.addEventListener("pointerdown",event=>{
        if (!menu.contains(event.target)) closeMenu();
    },{signal:listener.signal});
    document.addEventListener("scroll",event=>{
        if (!menu.contains(event.target)) closeMenu();
    },{capture:true,signal:listener.signal});
    window.addEventListener("resize",()=>closeMenu(),{signal:listener.signal});

    // Connect one tree to context actions and stable-ID reordering.
    function bind(tree,kind,selectable=kind !== "channel") {
        // Allow drag reordering only for collections that support a manual order.
        const moveable = ["group","label","channel"].includes(kind);

        // Read the current DOM rows on every action because a model update can replace them.
        const rows = () => [...tree.children];

        // Prevent deletion of a protected row such as the built-in unlabeled entry.
        const deletable = row => row && row.dataset.protected !== "true";
        const context = () => {
            // Read the latest model snapshot when building the action context.
            const model = getModel();
            return {kind,parent:kind === "image" ? model.GroupID : kind === "object" ? model.ImageID : ""};
        };
        const move = (row,before) => send("treeMove",{...context(),id:row.dataset.id,before});
        const command = (action,row) => send("treeCommand",{...context(),action,id:row?.dataset.id || ""});

        // Resolve the context-clicked row and position the applicable menu at the click.
        function open(event,row,x,y) {
            if (!getModel()?.HasProject) return;
            event.preventDefault();

            // Collect the rows and their checked subset before building menu actions.
            const all = rows();

            // Use the checkbox-backed state for bulk commands instead of using the context-clicked
            // row.
            // Checked rows used for batch menu commands.
            const selected = all.filter(item=>item.getAttribute("aria-checked") === "true");

            // Find the position of the menu’s target so reorder commands respect the collection
            // bounds.
            const index = all.indexOf(row);

            // Keep the protected label at position zero when moving other labels upward.
            // First movable index. The protected default label stays at index zero.
            const first = kind === "label" ? 1 : 0;
            menu.replaceChildren();
            menu.setAttribute("aria-label",tree.getAttribute("aria-label")+" actions");
            const add = (title,enabled,action) => {
                const button = document.createElement("button");
                button.type = "button";
                button.textContent = title;
                button.disabled = !enabled;
                button.setAttribute("role","menuitem");
                button.onclick = ()=>{
                    closeMenu(true);
                    action();
                };
                menu.append(button);
            };
            const separator = () => {
                const rule = document.createElement("hr");
                rule.setAttribute("role","separator");
                menu.append(rule);
            };

            if (row && kind === "image" && host === document.body) {
                add("Info…",true,()=>send("inspectImage",row.dataset.id));
                separator();
            }
            if (host === document.body && ["group","label"].includes(kind)) {
                add("Palette…",true,()=>send("palette",{kind:kind === "group" ? "Group" : "Label",anchor:{x,y}}));
            }
            if (host === document.body && row && kind === "label") {
                add("Select objects with this label",true,()=>send("labelObjects",{id:row.dataset.id,action:"select"}));
                add("Apply to selected objects",Boolean(getModel().ProjectCheckedCount),
                    ()=>send("labelObjects",{id:row.dataset.id,action:"apply"}));
                add("Delete objects with this label…",true,()=>send("labelObjects",{id:row.dataset.id,action:"delete"}));
                separator();
            }
            if (moveable) {
                add("New "+kind,true,()=>send("treeCreate",{kind}));

                if (row) add("Edit "+kind+"…",true,()=>editRow(row));

                if (selectable || row) separator();
            }
            if (selectable) {
                add("Select all",selected.length < all.length,()=>command("Select"));
                add("Deselect all",selected.length > 0,()=>command("Clear"));
                add("Invert selection",all.length > 0,()=>command("Invert"));
            }
            if (moveable && deletable(row)) {
                if (selectable) separator();
                add("Move up",index > first,()=>move(row,all[index-1].dataset.id));
                add("Move down",index < all.length-1,()=>move(row,all[index+2]?.dataset.id || ""));
            }
            if (selectable || row) {
                separator();
                add("Delete "+kind+"…",deletable(row),()=>command("Delete",row));

                if (selectable) add("Delete selected…",selected.some(deletable),()=>command("DeleteSelected"));

                if (kind === "label") {
                    add("Merge selected…",selected.length >= 2 && selected.every(deletable),
                        ()=>send("treeMergeLabels",{}));
                }
            }
            if (!menu.childElementCount) return;
            menuOwner = row || all.find(item=>item.tabIndex === 0);
            menu.hidden = false;
            menu.style.left = Math.max(0,Math.min(x,innerWidth-menu.offsetWidth-4))+"px";
            menu.style.top = Math.max(0,Math.min(y,innerHeight-menu.offsetHeight-4))+"px";
            menu.querySelector("button:not(:disabled)")?.focus({preventScroll:true});
        }

        tree.addEventListener("contextmenu",event=>{
            open(event,event.target.closest("li[data-id]"),event.clientX,event.clientY);
        });
        tree.addEventListener("keydown",event=>{
            if (event.key !== "ContextMenu" && !(event.shiftKey && event.key === "F10")) return;
            const row = event.target.closest("li[data-id]");
            const box = (row || tree).getBoundingClientRect();
            open(event,row,box.left,box.bottom);
        });

        if (!moveable) return;

        tree.addEventListener("dragstart",event=>{
            const grip = event.target.closest(".tree-grip");

            if (!grip) { event.preventDefault(); return; }
            const row = grip.closest("li");
            drag = {tree,row};
            row.classList.add("tree-dragging");
            event.dataTransfer.effectAllowed = "move";
            event.dataTransfer.setData("text/plain",row.dataset.id);
        });
        tree.addEventListener("dragover",event=>{
            if (drag?.tree !== tree) return;
            event.preventDefault();
            event.dataTransfer.dropEffect = "move";

            // Collect the rows and their checked subset before building menu actions.
            const all = rows();
            const row = all.find(item=>event.clientY < item.getBoundingClientRect().bottom) || all.at(-1);

            if (!row) return;
            const box = row.getBoundingClientRect();

            // Whether the drop falls in the lower half of the row or must follow a protected row.
            const after = !deletable(row) || event.clientY >= (box.top+box.bottom)/2;

            // ID of the row after the insertion point, or an empty ID for the end of the list.
            const before = (after ? row.nextElementSibling : row)?.dataset.id || "";

            if (indicator?.row === row && indicator.after === after) return;
            clearIndicator();
            indicator = {row,after,before};
            row.classList.add(after ? "drop-after" : "drop-before");
        });
        tree.addEventListener("dragleave",event=>{
            if (drag?.tree === tree && !tree.contains(event.relatedTarget)) clearIndicator();
        });
        tree.addEventListener("drop",event=>{
            if (drag?.tree !== tree) return;
            event.preventDefault();

            if (indicator && drag.row.isConnected) move(drag.row,indicator.before);
            finishDrag();
        });
        tree.addEventListener("dragend",finishDrag);
    }

    menu.addEventListener("keydown",event=>{
        if (event.key === "Escape" || event.key === "Tab") {
            closeMenu(true);

            if (event.key === "Escape") event.preventDefault();
            return;
        }
        if (!["ArrowUp","ArrowDown","Home","End"].includes(event.key)) return;
        const buttons = [...menu.querySelectorAll("button:not(:disabled)")];

        if (!buttons.length) return;
        const index = buttons.indexOf(document.activeElement);
        const target = {ArrowUp:(index+buttons.length-1)%buttons.length,
            ArrowDown:(index+1)%buttons.length,Home:0,End:buttons.length-1}[event.key];
        buttons[target].focus();
        event.preventDefault();
    });

    return {bind,closeMenu};
}
