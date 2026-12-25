/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Position a popover next to its trigger and manage outside clicks and focus.
function createAnchoredPopover(panel,focusTarget,allowOutside=()=>false,onClose=()=>{},host=document.body) {
    // Control owning the popup and element whose rectangle positions it.
    let anchor, placement;
    panel.classList.add("oops-popover");
    panel.hidden = true;
    host.append(panel);

    // Controller for the document listeners installed by this popover.
    const listener = new AbortController();

    if (host instanceof HTMLDialogElement) host.addEventListener("close",()=>listener.abort(),{once:true});

    // Place the popover within the window using the current anchor bounds.
    function position() {
        if (!anchor) return;

        if (!anchor.isConnected || !anchor.getClientRects().length) { close(false); return; }
        // Anchor rectangle in viewport coordinates used to position the popup.
        const bounds = placement.getBoundingClientRect();
        const gap = 4;
        panel.style.minWidth = Math.min(bounds.width,innerWidth-2*gap)+"px";
        const left = Math.max(gap,Math.min(bounds.left,innerWidth-panel.offsetWidth-gap));

        // Available height below and above the anchor, in CSS pixels.
        const below = innerHeight-bounds.bottom-gap;
        const above = bounds.top-gap;
        const top = below >= panel.offsetHeight || below >= above ?
            bounds.bottom+gap : bounds.top-panel.offsetHeight-gap;
        panel.style.left = left+"px";
        panel.style.top = Math.max(gap,Math.min(top,innerHeight-panel.offsetHeight-gap))+"px";
    }

    // Hide the popover and optionally return keyboard focus to its trigger.
    function close(restoreFocus=true) {
        const previous = anchor;
        anchor = undefined;
        placement = undefined;
        panel.hidden = true;
        previous?.setAttribute("aria-expanded","false");

        if (previous) onClose();

        if (restoreFocus && previous?.isConnected) previous.focus({preventScroll:true});
    }

    // Populate the editor with the clicked item and anchor it below its edit button.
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

// Custom controls registered for each dialog so they can be disposed when it closes.
const workspaceDialogControls = new WeakMap();

// Register a control for disposal when its owning dialog closes.
function ownWorkspaceControl(dialog,control) {
    if (!dialog) return control;

    if (!workspaceDialogControls.has(dialog)) workspaceDialogControls.set(dialog,new Set());
    workspaceDialogControls.get(dialog).add(control);
    return control;
}

// Dispose one control and remove it from the dialog registry.
function disposeWorkspaceControl(dialog,control) {
    control?.dispose();
    workspaceDialogControls.get(dialog)?.delete(control);
}

// Release all controls and listeners registered for the closing dialog.
function disposeWorkspaceDialog(dialog) {
    for (const control of workspaceDialogControls.get(dialog) ?? []) control.dispose();
    workspaceDialogControls.delete(dialog);
}

// Replace a native color input with the shared picker and associate its label.
function mountWorkspaceColorPicker(input,label,host=document.body) {
    const picker = createHTMLColorPicker(input,host);
    label.htmlFor = picker.trigger.id;
    picker.trigger.setAttribute("aria-label",label.textContent.trim());
    ownWorkspaceControl(host instanceof HTMLDialogElement ? host : null,picker);
    return picker.trigger;
}

// Build the row editor for editable group, label, and channel properties.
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

    // Open inline edit target and monotonically increasing request ID for matching replies.
    let editing, serial = 0;

    // Clear error feedback when the user starts correcting a rejected edit.
    function resetError() {
        error.textContent = "";
        error.hidden = true;
    }

    // Read the checked calibration IDs from the current group draft.
    function assignedCalibrations() {
        return [...checklist.querySelectorAll("input:checked")].map(input=>input.value);
    }

    // Summarize the assigned calibrations on the picker trigger.
    function updateCalibrationCaption() {
        const selected = checklist.querySelectorAll("input:checked");

        if (!selected.length) calibrationButton.textContent = "None assigned";
        else if (selected.length === 1) calibrationButton.textContent = selected[0].dataset.name;
        else calibrationButton.textContent = selected.length+" assigned";
    }

    // Populate the editor with the clicked item and anchor it below its edit button.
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
            // Calibration IDs already assigned to this group, used to initialize the checklist.
            const assigned = new Set([].concat(item.CalibrationIDs || []).map(String));

            for (const calibration of calibrations) {
                const label = document.createElement("label");
                label.className = "overlay-check";
                const check = document.createElement("input");
                check.type = "checkbox";
                check.value = String(calibration.ID);
                check.checked = assigned.has(check.value);
                check.dataset.name = String(calibration.Name);
                const path = String(calibration.FilePath || "");
                label.append(check,path || check.dataset.name);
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

        // Draft name, color, and collection-specific fields submitted from the inline form.
        const value = {Name:name.value,ID:id.value,Hotkey:hotkey.value,
            Color:color.value.slice(1).match(/../g).map(part=>parseInt(part,16)/255)};
        if (editing.kind === "group") value.CalibrationIDs = assignedCalibrations();
        send("treeEdit",{...editing,value});
    });

    // Match an edit reply to the pending request and show an error or dismiss the editor.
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
