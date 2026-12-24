/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
function normalizeTreeItems(value) {
    return Array.isArray(value) ? value : value ? [value] : [];
}

function collectionIcon(name) {
    const slot = document.createElement("span");
    setHTMLIcon(slot,name);
    return slot;
}

function renderCollectionTree(tree,kind,items,current,checked,send,getModel,treeEditor,objectRows,selectable=kind !== "channel",activateOnArrow=false) {
    const scrollTop = tree.scrollTop;
    const previous = tree.contains(document.activeElement) ?
        document.activeElement.closest("[data-id]")?.dataset.id : "";
    const rows = normalizeTreeItems(items);
    const editable = ["group","label","channel"].includes(kind);
    const checkedIDs = new Set(normalizeTreeItems(checked));
    const focusID = rows.some(row => row.ID === previous) ? previous : current || rows[0]?.ID;
    const contentKey = JSON.stringify(rows);
    if (tree.collectionContentKey === contentKey) {
        for (const row of tree.children) {
            const id = row.dataset.id;
            if (selectable) {
                const marked = checkedIDs.has(id);
                row.setAttribute("aria-selected",String(id === current));
                row.setAttribute("aria-checked",String(marked));
                row.querySelector('input[type="checkbox"]').checked = marked;
            }
            row.tabIndex = id === focusID ? 0 : -1;
        }
        return;
    }
    tree.collectionContentKey = contentKey;
    const fragment = document.createDocumentFragment();
    objectRows?.clear();
    for (const item of rows) {
        const row = document.createElement("li");
        row.dataset.id = item.ID;
        row.dataset.protected = String(Boolean(item.Protected || (kind === "label" && item.ID === "unlabeled")));
        row.tabIndex = item.ID === focusID ? 0 : -1;
        row.setAttribute("role","treeitem");
        row.setAttribute("aria-label",item.Name);
        if (selectable) {
            row.setAttribute("aria-selected",String(item.ID === current));
            row.setAttribute("aria-checked",String(checkedIDs.has(item.ID)));
        }
        const check = document.createElement("input");
        check.type = "checkbox";
        check.tabIndex = -1;
        check.checked = checkedIDs.has(item.ID);
        check.setAttribute("aria-label",`Check ${item.Name}`);
        const context = ()=>({kind,id:item.ID,image:getModel().ImageID});
        const toggle = () => send("toggle",context());
        const activate = () => {
            row.focus({preventScroll:true});
            if (selectable && row.getAttribute("aria-selected") !== "true") send("activate",context());
        };
        const edit = () => treeEditor.open(kind,item,row.querySelector(".tree-edit"),normalizeTreeItems(getModel().Calibrations));
        check.addEventListener("change",toggle);
        const button = document.createElement("button");
        button.tabIndex = -1;
        if (item.Color) {
            const icon = document.createElement("span");
            icon.className = "category-color";
            icon.setAttribute("aria-hidden","true");
            icon.style.backgroundColor = item.Color;
            button.append(icon);
        }
        const text = item.Hotkey ? item.Name+" ["+item.Hotkey+"]" : item.Name;
        button.append(document.createTextNode(text));
        button.title = text;
        row.addEventListener("click",event => {
            if (event.target !== check && !event.target.closest(".tree-grip,.tree-edit")) activate();
        });
        row.addEventListener("focusin",() => {
            for (const peer of tree.children) peer.tabIndex = peer === row ? 0 : -1;
        });
        row.addEventListener("keydown",event => {
            const activatingArrow = activateOnArrow && ["ArrowUp","ArrowDown"].includes(event.key);
            if (event.target !== row && !activatingArrow) return;
            switch (event.key) {
                case " ": if (selectable) toggle(); break;
                case "F2": if (editable) edit(); break;
                case "Enter": activate(); break;
                case "ArrowUp":
                case "ArrowDown": {
                    const next = event.key === "ArrowUp" ? row.previousElementSibling : row.nextElementSibling;
                    next?.focus();
                    if (activateOnArrow) next?.click();
                    break;
                }
                case "Home": tree.firstElementChild?.focus(); break;
                case "End": tree.lastElementChild?.focus(); break;
                default: return;
            }
            event.preventDefault();
        });
        if (selectable) row.append(check);
        row.append(button);
        if (editable) {
            const pencil = document.createElement("button");
            pencil.type = "button";
            pencil.className = "tree-edit";
            pencil.title = "Edit "+item.Name;
            pencil.setAttribute("aria-label",pencil.title);
            pencil.setAttribute("aria-haspopup","dialog");
            pencil.setAttribute("aria-expanded","false");
            pencil.append(collectionIcon("edit"));
            pencil.addEventListener("click",edit);
            row.append(pencil);
        }
        if (editable && row.dataset.protected !== "true") {
            const grip = document.createElement("span");
            grip.className = "tree-grip";
            grip.append(collectionIcon("drag-grip"));
            grip.title = "Drag to reorder";
            grip.draggable = true;
            grip.setAttribute("aria-hidden","true");
            row.append(grip);
        }
        objectRows?.set(item.ID,{row,check});
        fragment.append(row);
    }
    tree.replaceChildren(fragment);
    tree.scrollTop = scrollTop;
    if (previous) [...tree.children].find(row => row.dataset.id === focusID)?.focus({preventScroll:true});
}

// The new-row response and uihtml DataChanged can arrive in either order.
function createTreeCreationHandler(findTree) {
    let pending;
    function reveal() {
        if (!pending) return;
        const tree = findTree(pending.kind);
        const row = tree && [...tree.children].find(item=>item.dataset.id === pending.id);
        if (!row) return;
        pending = undefined;
        row.scrollIntoView({block:"nearest"});
        row.querySelector(".tree-edit")?.click();
    }
    return {
        created(data) {
            pending = {kind:String(data.Kind),id:String(data.ID)};
            reveal();
        },
        reveal,
        clear:()=>{ pending = undefined; }
    };
}
