/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
function createTreeActions(send,getModel,editRow,host=document.body) {
    const menu = document.createElement("div");
    menu.className = "menu-popup tree-context-menu";
    menu.setAttribute("role","menu");
    menu.hidden = true;
    host.append(menu);
    const listener = new AbortController();
    if (host instanceof HTMLDialogElement) host.addEventListener("close",()=>listener.abort(),{once:true});
    let drag, indicator, menuOwner;

    function closeMenu(restoreFocus=false) {
        menu.hidden = true;
        if (restoreFocus) menuOwner?.focus({preventScroll:true});
        menuOwner = undefined;
    }

    function clearIndicator() {
        indicator?.row.classList.remove("drop-before","drop-after");
        indicator = undefined;
    }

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

    function bind(tree,kind,selectable=kind !== "channel") {
        const moveable = ["group","label","channel"].includes(kind);
        const rows = () => [...tree.children];
        const deletable = row => row && row.dataset.protected !== "true";
        const context = () => {
            const model = getModel();
            return {kind,parent:kind === "image" ? model.GroupID : kind === "object" ? model.ImageID : ""};
        };
        const move = (row,before) => send("treeMove",{...context(),id:row.dataset.id,before});
        const command = (action,row) => send("treeCommand",{...context(),action,id:row?.dataset.id || ""});

        function open(event,row,x,y) {
            if (!getModel()?.HasProject) return;
            event.preventDefault();
            const all = rows();
            const selected = all.filter(item=>item.getAttribute("aria-checked") === "true");
            const index = all.indexOf(row);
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
            const all = rows();
            const row = all.find(item=>event.clientY < item.getBoundingClientRect().bottom) || all.at(-1);
            if (!row) return;
            const box = row.getBoundingClientRect();
            const after = !deletable(row) || event.clientY >= (box.top+box.bottom)/2;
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
