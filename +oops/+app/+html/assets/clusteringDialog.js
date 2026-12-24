/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Build the clustering form, run a preview, and show the returned evaluation tables.
function mountOopsClusteringDialog({body,footer,payload,node,select,labeled,button,send,array,number,accept,bus,table,status}) {
    const tabs = createWorkspaceDialogTabs(body,["Data","Clustering","Results"]);
    const data = tabs.panes.get("Data");
    const fields = tabs.panes.get("Clustering");
    fields.classList.add("menu-form");
    const scope = labeled(data,"Object scope",select(["Project","Active group","Active image","Checked objects"],
        ["Project","Group","Image","Checked"]));
    const scaling = labeled(fields,"Feature scaling",select(["Z-score","Robust","None"]));
    const distance = labeled(fields,"Distance",select(["Squared Euclidean","City block"],["sqeuclidean","cityblock"]));
    const mode = labeled(fields,"Cluster count mode",select(["Auto","Manual"]));
    const numeric = (label,value)=>labeled(fields,label,Object.assign(node("input"),{value,inputMode:"numeric"}));
    const k = numeric("Cluster count / maximum k","10");
    const replicates = numeric("Replicates","10");
    const seed = numeric("Random seed","6");
    const variables = node("fieldset");
    variables.append(node("legend","Measurements"));
    const checklist = node("div");
    checklist.className = "cluster-checklist";

    // Feature checkboxes whose values are the measurement IDs sent to the fitter.
    const checks = array(payload.Names).map((name,index)=>labeled(checklist,array(payload.Labels)[index],
        Object.assign(node("input"),{type:"checkbox",value:name,checked:index === 0})));
    variables.append(checklist);
    const actions = node("div");
    actions.className = "cluster-checklist-actions";

    for (const [caption,checked] of [["Select all",true],["Deselect all",false]]) {
        actions.append(button(caption,()=>{
            checks.forEach(input=>{ input.checked = checked; });
            invalidate();
        }));
    }
    data.append(variables,actions);
    const results = tabs.panes.get("Results");
    const apply = accept("Apply labels",()=>true);

    // Mark the previous clustering result stale when its inputs change.
    function invalidate() {
        apply.disabled = true;
        results.replaceChildren(node("p","Run clustering to preview the label assignments."));
        status.textContent = "";
    }
    invalidate();

    for (const control of body.querySelectorAll("select,input")) control.addEventListener("change",invalidate);
    body.addEventListener("input",invalidate);
    const run = button("Run",()=>{
        try {
            invalidate();

            // Measurement IDs explicitly checked in the Data tab.
            const features = checks.filter(input=>input.checked).map(input=>input.value);

            if (!features.length) throw Error("Choose at least one measurement.");
            const whole = (input,label,min,max)=>{
                const value = number(input,label);

                if (!Number.isInteger(value) || value < min || value > max) throw Error("Invalid "+label+".");
                return value;
            };

            // Object scope, feature scaling, and validated numeric controls sent to MATLAB for this run.
            const options = {Scope:scope.value,Scaling:scaling.value,Distance:distance.value,Mode:mode.value,
                K:whole(k,"cluster count",2,Infinity),Replicates:whole(replicates,"replicate count",1,Infinity),
                Seed:whole(seed,"random seed",0,2**32-1),Features:features};
            run.disabled = true;
            body.inert = true;
            status.textContent = "Running k-means…";
            send("preview",options);
        } catch (error) {
            status.textContent = error.message;
        }
    });
    footer.prepend(run);
    bus.addEventListener("preview",event=>{
        run.disabled = false;
        body.inert = false;
        apply.disabled = false;
        status.textContent = event.Data.Message;
        results.replaceChildren();
        tabs.select("Results",true);
        table(results,"Cluster means",event.Data.Clusters);
        table(results,"Candidate evaluation",event.Data.Scores);
        table(results,"Objects by group",event.Data.Groups);
    });
    bus.addEventListener("status",event=>{
        run.disabled = false;
        body.inert = false;
        status.textContent = event.Data;
    });
}
