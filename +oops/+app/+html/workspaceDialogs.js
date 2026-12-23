/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
function createWorkspaceDialogs(component) {
    let current;
    wireWorkspaceProgress(component);

    component.addEventListener("openWorkspaceDialog",event=>{
        const {ID,Kind,Title,Payload} = event.Data;
        const dialog = document.createElement("dialog");
        dialog.className = "oops-workspace-dialog";
        dialog.setAttribute("aria-label",Title);
        const bus = new EventTarget();
        bus.sendEventToMATLAB = (name,data=null)=>component.sendEventToMATLAB("workspaceDialog",{
            ID,Event:name,Payload:data
        });
        const collection = Kind === "collection";
        dialog.addEventListener("cancel",e=>{
            e.preventDefault();
            if (collection && dialog.querySelector(".oops-popover:not([hidden]),.tree-context-menu:not([hidden])")) return;
            bus.sendEventToMATLAB(collection ? "cancelCollection" : "cancel");
        });
        dialog.addEventListener("close",()=>{
            disposeWorkspaceDialog(dialog);
            dialog.remove();
        },{once:true});
        if (collection) {
            dialog.classList.add("collection-dialog");
            dialog.innerHTML = `<main class="collection-manager">
                <header></header><ul class="check-tree" role="tree"></ul>
                <div role="status"></div><footer>
                    <button type="button" data-new></button>
                    <div><button type="button" data-cancel>Cancel</button>
                    <button type="button" data-apply>Apply</button></div>
                </footer></main>`;
            const root = dialog.querySelector("main");
            root.dataset.kind = Payload.Kind;
            root.querySelector("header").textContent = Title;
            root.querySelector("ul").setAttribute("aria-label",Title);
            root.querySelector("[data-new]").textContent = "New "+Payload.Kind;
            bus.Data = Payload.Draft;
            mountCollectionManager(dialog,bus);
        } else if (Kind === "mask-pairing") {
            mountMaskPairing(dialog,Title,Payload,bus);
        } else if (Kind === "channel-import") {
            dialog.classList.add("channel-import-dialog");
            dialog.dataset.columns = Payload.Kind === "auxiliary" ? "2" : "1";
            const heading = document.createElement("h2");
            heading.textContent = Title;
            dialog.append(heading,document.getElementById("channel-import-template").content.cloneNode(true));
        } else {
            mountWorkspaceMenuDialog(dialog,Kind,Title,Payload,bus,component);
        }
        current = {ID,dialog,bus};
        document.body.append(dialog);
        dialog.showModal();
        if (Kind === "channel-import") mountChannelImport(dialog,Payload,bus);
    });
    component.addEventListener("workspaceDialogReply",event=>{
        const {ID,Event:name,Payload} = event.Data;
        if (current?.ID === ID) current.bus.dispatchEvent(Object.assign(new Event(name),{Data:Payload}));
    });
    component.addEventListener("closeWorkspaceDialog",event=>{
        if (current?.ID !== event.Data) return;
        disposeWorkspaceDialog(current.dialog);
        current.dialog.close();
        current = undefined;
    });
}


function mountMaskPairing(dialog,title,payload,bus) {
    dialog.classList.add("collection-dialog");
    const panel = document.createElement("main");
    panel.className = "mask-pairing";
    const header = document.createElement("h2");
    header.textContent = title;
    const fields = document.createElement("div");
    fields.className = "display-fields";
    const selects = payload.Targets.map((target,index)=>{
        const caption = document.createElement("label");
        const input = document.createElement("select");
        input.id = "mask-pairing-"+index;
        caption.htmlFor = input.id;
        caption.textContent = target;
        input.append(...payload.Files.map((name,file)=>new Option(name,file+1)));
        input.value = index+1;
        fields.append(caption,input);
        ownWorkspaceControl(dialog,createHTMLDropdown(input,target));
        return input;
    });
    const status = document.createElement("div");
    status.setAttribute("role","status");
    const actions = document.createElement("footer");
    const cancel = document.createElement("button");
    cancel.textContent = "Cancel";
    cancel.onclick = ()=>bus.sendEventToMATLAB("cancel");
    const apply = document.createElement("button");
    apply.textContent = "Continue";
    apply.dataset.apply = "";
    apply.onclick = ()=>{
        apply.disabled = true;
        bus.sendEventToMATLAB("apply",selects.map(input=>Number(input.value)));
    };
    bus.addEventListener("status",event=>{
        status.textContent = String(event.Data);
        apply.disabled = false;
    });
    actions.append(cancel,apply);
    panel.append(header,fields,status,actions);
    dialog.append(panel);
}
