/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Normalize an empty or scalar MATLAB list to a JavaScript array.
function normalizeTreeItems(value) {
    return Array.isArray(value) ? value : value ? [value] : [];
}

// Build an inline icon element using the shared icon catalog.
function collectionIcon(name) {
    const slot = document.createElement("span");
    setHTMLIcon(slot,name);
    return slot;
}

// Update a flat list of stable model IDs with independent focus, activation, and check state.
function renderCollectionTree(tree,kind,items,current,checked,send,getModel,treeEditor,objectRows,selectable=kind !== "channel",activateOnArrow=false) {
    // Remember the scroll offset before rebuilding rows.
    // Scroll position to restore after rebuilding the list.
    const scrollTop = tree.scrollTop;
    const previous = tree.contains(document.activeElement) ?
        document.activeElement.closest("[data-id]")?.dataset.id : "";
    // Use a uniform array whether MATLAB sent zero, one, or many tree items.
    const rows = normalizeTreeItems(items);

    // These model collections expose metadata editing on their rows.
    const editable = ["group","label","channel"].includes(kind);

    // Use stable IDs for checkbox membership independently of the active row.
    // IDs marked for batch operations independently of the active row.
    const checkedIDs = new Set(normalizeTreeItems(checked));

    // Keep focus on the same item if it still exists. Otherwise fall back to the active or first
    // row.
    const focusID = rows.some(row => row.ID === previous) ? previous : current || rows[0]?.ID;

    // Compare row content separately from selection so simple navigation can reuse all DOM nodes.
    // Serialized row records used to detect changes to list content.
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

    // Build replacement rows offscreen before swapping them into the tree.
    // Detached container for the rebuilt rows, inserted into the list in one update.
    const fragment = document.createDocumentFragment();
    objectRows?.clear();

    for (const item of rows) {
        // Attach the stable model ID to the row for keyboard, context menu, and selection
        // callbacks.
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

        // The checkbox represents batch selection and has a separate handler from row activation.
        const check = document.createElement("input");
        check.type = "checkbox";
        check.tabIndex = -1;
        check.checked = checkedIDs.has(item.ID);
        check.setAttribute("aria-label",`Check ${item.Name}`);

        // Resolve the current image ID when sending an action so stale object events can be
        // rejected.
        // Collection kind, stable row ID, and parent image ID identifying a tree action.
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
                    // Find the adjacent list row without wrapping at either end.
                    // Adjacent row to focus or activate when handling an arrow key.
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

    // Focus the newly inserted row after its DOM node exists.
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
