/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Wire an edit dialog to the server-side draft collection.
function mountCollectionManager(dialog,component) {
    const root = dialog.querySelector(".collection-manager");

    // Collection represented by this dialog. The shared tree uses it to choose allowed actions.
    const kind = root.dataset.kind;
    const tree = root.querySelector(".check-tree");
    const send = (name,data=null) => component.sendEventToMATLAB(name,data);

    // Latest collection draft received from MATLAB, used by tree actions.
    let model = {};

    // Serialized rows, active ID, and checked IDs from the last tree update.
    let snapshot = "";
    const editor = createTreeEditor(send,dialog);
    const actions = createTreeActions(send,()=>model,row=>row.querySelector(".tree-edit")?.click(),dialog);
    actions.bind(tree,kind,true);
    const creation = createTreeCreationHandler(()=>tree);

    // Redraw the tree from the latest draft reply without writing project state.
    function update() {
        model = component.Data;

        if (!model?.HasProject) return;

        // Identity of the rows and selection used to skip rebuilding an unchanged draft.
        const key = JSON.stringify([model.Items,model.Active,model.Checked]);

        if (key !== snapshot) {
            actions.closeMenu();
            snapshot = key;
            renderCollectionTree(tree,kind,model.Items,model.Active,model.Checked,send,()=>model,editor,undefined,true);
        }
        creation.reveal();
    }
    component.addEventListener("draft",event=>{ component.Data = event.Data; update(); });
    component.addEventListener("treeEdited",event=>editor.result(event.Data));
    component.addEventListener("treeCreated",event=>creation.created(event.Data));
    const apply = root.querySelector("[data-apply]");
    component.addEventListener("status",event=>{
        root.querySelector("[role=status]").textContent = String(event.Data);
        apply.disabled = false;
    });
    root.querySelector("[data-new]").onclick = ()=>send("treeCreate",{kind});
    root.querySelector("[data-cancel]").onclick = ()=>send("cancelCollection");
    apply.onclick = ()=>{ apply.disabled = true; send("applyCollection"); };
    update();
}
