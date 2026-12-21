/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
function setup(component) {
    const root = document.querySelector(".collection-manager");
    const kind = root.dataset.kind;
    const tree = root.querySelector(".check-tree");
    const send = (name,data=null) => component.sendEventToMATLAB(name,data);
    let model = {};
    let snapshot = "";
    const editor = createTreeEditor(send);
    const actions = createTreeActions(send,()=>model,row=>row.querySelector(".tree-edit")?.click());
    actions.bind(tree,kind,true);
    const creation = createTreeCreationHandler(()=>tree);

    function update() {
        model = component.Data;
        if (!model?.HasProject) return;
        const key = JSON.stringify([model.Items,model.Active,model.Checked]);
        if (key !== snapshot) {
            actions.closeMenu();
            snapshot = key;
            renderCollectionTree(tree,kind,model.Items,model.Active,model.Checked,send,()=>model,editor,undefined,true);
        }
        creation.reveal();
    }
    component.addEventListener("DataChanged",update);
    component.addEventListener("treeEdited",event=>editor.result(event.Data));
    component.addEventListener("treeCreated",event=>creation.created(event.Data));
    component.addEventListener("status",event=>{ root.querySelector("[role=status]").textContent = String(event.Data); });
    component.addEventListener("theme",event=>applyHTMLTheme(document.documentElement,event.Data));
    root.querySelector("[data-new]").onclick = ()=>send("treeCreate",{kind});
    root.querySelector("[data-cancel]").onclick = ()=>send("cancelCollection");
    root.querySelector("[data-apply]").onclick = ()=>send("applyCollection");
    update();
}
