/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
function createAnchoredPopover(panel,focusTarget,allowOutside=()=>false,onClose=()=>{},host=document.body) {
    let anchor, placement;
    panel.classList.add("oops-popover");
    panel.hidden = true;
    host.append(panel);
    const listener = new AbortController();
    if (host instanceof HTMLDialogElement) host.addEventListener("close",()=>listener.abort(),{once:true});

    function position() {
        if (!anchor) return;
        if (!anchor.isConnected || !anchor.getClientRects().length) { close(false); return; }
        const bounds = placement.getBoundingClientRect();
        const gap = 4;
        panel.style.minWidth = Math.min(bounds.width,innerWidth-2*gap)+"px";
        const left = Math.max(gap,Math.min(bounds.left,innerWidth-panel.offsetWidth-gap));
        const below = innerHeight-bounds.bottom-gap;
        const above = bounds.top-gap;
        const top = below >= panel.offsetHeight || below >= above ?
            bounds.bottom+gap : bounds.top-panel.offsetHeight-gap;
        panel.style.left = left+"px";
        panel.style.top = Math.max(gap,Math.min(top,innerHeight-panel.offsetHeight-gap))+"px";
    }

    function close(restoreFocus=true) {
        const previous = anchor;
        anchor = undefined;
        placement = undefined;
        panel.hidden = true;
        previous?.setAttribute("aria-expanded","false");
        if (previous) onClose();
        if (restoreFocus && previous?.isConnected) previous.focus({preventScroll:true});
    }

    function open(target,alignTo=target) {
        if (anchor && anchor !== target) close(false);
        anchor = target;
        placement = alignTo;
        panel.hidden = false;
        anchor.setAttribute("aria-expanded","true");
        position();
        if (anchor) focusTarget.focus({preventScroll:true});
    }

    document.addEventListener("pointerdown",event=>{
        if (anchor && !panel.contains(event.target) && !anchor.contains(event.target) && !allowOutside(event.target)) close(false);
    },{signal:listener.signal});
    document.addEventListener("keydown",event=>{
        if (anchor && event.key === "Escape" && !event.defaultPrevented && !allowOutside(event.target,event)) {
            close();
            event.preventDefault();
        }
    },{signal:listener.signal});
    document.addEventListener("scroll",position,{capture:true,signal:listener.signal});
    window.addEventListener("resize",position,{signal:listener.signal});
    return {open,close,get isOpen() { return Boolean(anchor); }};
}

function mountWorkspaceColorPicker(input,label,host=document.body) {
    // The shared picker uses the input only as a value store. A hidden input
    // has no native picker and cannot be activated by a label.
    if (!input.id) input.id = "workspace-color-"+(++mountWorkspaceColorPicker.serial);
    // MATLABX reads input.labels during setup. A type=hidden input returns null.
    input.type = "text";
    createHTMLColorPicker(input);
    input.type = "hidden";
    const trigger = input.nextElementSibling;
    label.htmlFor = trigger.id;
    trigger.setAttribute("aria-label",label.textContent.trim());

    // Native modal dialogs make body-owned popups inert.
    const popup = document.body.lastElementChild;
    if (host !== document.body) {
        host.append(popup);
        host.addEventListener("keydown",event=>{
            if (event.key !== "Escape" || popup.hidden) return;
            event.preventDefault();
            event.stopPropagation();
            trigger.click();
            trigger.focus();
        },true);
    }
    return trigger;
}
mountWorkspaceColorPicker.serial = 0;

function createTreeEditor(send,host=document.body) {
    const form = document.createElement("form");
    form.className = "tree-editor display-fields";
    form.setAttribute("role","dialog");
    form.innerHTML = `
        <label for="tree-edit-name">Name</label><input id="tree-edit-name" required>
        <div class="display-fields" data-label-id><label for="tree-edit-id">ID</label><input id="tree-edit-id"></div>
        <div class="display-fields" data-hotkey><label for="tree-edit-hotkey">Hotkey</label><input id="tree-edit-hotkey" maxlength="1" pattern="[A-Za-z0-9]"></div>
        <label for="tree-edit-color">Color</label><input id="tree-edit-color" type="hidden" value="#000000">
        <div class="display-fields" data-calibrations hidden>
            <label for="tree-edit-calibrations">Calibrations</label>
            <div class="display-dropdown"><button type="button" id="tree-edit-calibrations" aria-haspopup="dialog" aria-expanded="false"></button></div>
        </div>
        <div class="tree-editor-error" role="alert" hidden></div>
        <div class="tree-editor-buttons"><button type="button" data-cancel>Cancel</button><button type="submit">Apply</button></div>`;
    const name = form.querySelector("#tree-edit-name");
    const id = form.querySelector("#tree-edit-id");
    const hotkey = form.querySelector("#tree-edit-hotkey");
    const color = form.querySelector("#tree-edit-color");
    const error = form.querySelector(".tree-editor-error");
    const apply = form.querySelector('[type="submit"]');
    const calibrationButton = form.querySelector("#tree-edit-calibrations");
    const calibrationSection = form.querySelector("[data-calibrations]");
    if (host !== document.body) {
        for (const label of form.querySelectorAll("label[for]")) label.htmlFor = "modal-"+label.htmlFor;
        for (const field of form.querySelectorAll("[id]")) field.id = "modal-"+field.id;
    }
    const checklist = document.createElement("div");
    checklist.className = "calibration-checklist display-fields";
    checklist.setAttribute("role","dialog");
    checklist.setAttribute("aria-label","Group calibrations");
    checklist.tabIndex = -1;
    const calibrationPopup = createAnchoredPopover(checklist,checklist,undefined,undefined,host);
    const popover = createAnchoredPopover(form,name,(target,event)=>Boolean(
        checklist.contains(target) || target.closest?.(".color-picker-popover") ||
        (event?.key === "Escape" && (calibrationPopup.isOpen ||
            document.querySelector(".color-picker-popover:not([hidden])")))),
        ()=>calibrationPopup.close(false),host);
    calibrationButton.onclick = ()=>calibrationPopup.isOpen ?
        calibrationPopup.close() : calibrationPopup.open(calibrationButton);
    checklist.addEventListener("change",updateCalibrationCaption);
    mountWorkspaceColorPicker(color,form.querySelector('label[for$="tree-edit-color"]'),host);
    let editing, serial = 0;

    function resetError() {
        error.textContent = "";
        error.hidden = true;
    }

    function assignedCalibrations() {
        return [...checklist.querySelectorAll("input:checked")].map(input=>input.value);
    }

    function updateCalibrationCaption() {
        const selected = assignedCalibrations();
        if (!selected.length) calibrationButton.textContent = "None assigned";
        else if (selected.length === 1) {
            calibrationButton.textContent = checklist.querySelector("input:checked").parentElement.textContent;
        } else calibrationButton.textContent = selected.length+" assigned";
    }

    function open(kind,item,button,calibrations) {
        if (button.getAttribute("aria-expanded") === "true") {
            popover.close();
            return;
        }
        resetError();
        editing = {kind,id:String(item.ID),request:0};
        const isLabel = kind === "label";
        calibrationSection.hidden = kind !== "group";
        checklist.replaceChildren();
        if (kind === "group") {
            const assigned = new Set([].concat(item.CalibrationIDs || []).map(String));
            for (const calibration of calibrations) {
                const label = document.createElement("label");
                label.className = "overlay-check";
                const check = document.createElement("input");
                check.type = "checkbox";
                check.value = String(calibration.ID);
                check.checked = assigned.has(check.value);
                label.append(check,String(calibration.Name));
                checklist.append(label);
            }
            if (!calibrations.length) checklist.textContent = "No calibrations imported.";
            updateCalibrationCaption();
        }
        id.parentElement.hidden = !isLabel || item.Protected || editing.id === "unlabeled";
        hotkey.parentElement.hidden = !isLabel;
        id.required = !id.parentElement.hidden;
        name.value = String(item.Name);
        id.value = String(item.EditID ?? editing.id);
        hotkey.value = String(item.Hotkey || "");
        color.value = String(item.Color || "#000000");
        color.dispatchEvent(new Event("input"));
        form.setAttribute("aria-label","Edit "+kind);
        apply.disabled = false;
        popover.open(button,button.closest("li"));
        name.select();
    }

    form.querySelector("[data-cancel]").onclick = ()=>popover.close();
    form.addEventListener("submit",event=>{
        event.preventDefault();
        if (!editing || apply.disabled) return;
        resetError();
        apply.disabled = true;
        editing.request = ++serial;
        const value = {Name:name.value,ID:id.value,Hotkey:hotkey.value,
            Color:color.value.slice(1).match(/../g).map(part=>parseInt(part,16)/255)};
        if (editing.kind === "group") value.CalibrationIDs = assignedCalibrations();
        send("treeEdit",{...editing,value});
    });

    function result(data) {
        if (editing?.request !== data.Request || !popover.isOpen) return;
        if (data.Error) {
            error.textContent = String(data.Error);
            error.hidden = false;
            apply.disabled = false;
        } else {
            popover.close();
        }
    }
    return {open,result};
}

function createLUTPopup(control) {
    // Reuse the MATLABX list and its lazy preview loading inside our dropdown.
    const search = control.querySelector('input[type="search"]');
    const list = control.querySelector(".lut-list");
    const panel = document.createElement("div");
    panel.className = "lut-popover display-fields";
    panel.setAttribute("role","dialog");
    panel.setAttribute("aria-label","Choose lookup table");
    panel.append(search.parentElement,list);
    const button = document.createElement("button");
    button.type = "button";
    button.id = control.id+"-button";
    button.className = "lut-trigger";
    button.setAttribute("aria-haspopup","dialog");
    button.setAttribute("aria-expanded","false");
    const label = document.createElement("label");
    label.textContent = "LUT";
    label.htmlFor = button.id;
    const wrapper = document.createElement("div");
    wrapper.className = "display-dropdown";
    const swatch = document.createElement("span");
    swatch.className = "lut-swatch";
    swatch.setAttribute("aria-hidden","true");
    button.append(swatch);
    wrapper.append(button);
    control.append(label,wrapper);

    function formatRows() {
        for (const row of list.children) {
            if (row.firstChild?.nodeType !== Node.TEXT_NODE) continue;
            const [category,name] = JSON.parse(row.dataset.key);
            row.firstChild.remove();
            const title = document.createElement("span");
            title.className = "lut-option-title";
            const supporting = document.createElement("span");
            supporting.className = "lut-category";
            supporting.textContent = " · "+category;
            title.append(name,supporting);
            // MATLABX updates the gradient on the first element child.
            row.append(title);
        }
    }
    search.addEventListener("input",formatRows);
    const popover = createAnchoredPopover(panel,search);
    button.onclick = ()=>popover.isOpen ? popover.close() : popover.open(button);
    list.addEventListener("click",event=>{
        if (event.target.closest('[role="option"]')) popover.close();
    });
    return {
        update(name,category) {
            const description = name ? name+" · "+category : "Choose lookup table…";
            button.title = description;
            button.setAttribute("aria-label","LUT, "+description);
            formatRows();
            if (control.hidden) popover.close(false);
        },
        preview(colors) {
            swatch.style.background = colors?.length ? `linear-gradient(to right,${colors.join(",")})` : "";
        },
        close:()=>popover.close(false)
    };
}
