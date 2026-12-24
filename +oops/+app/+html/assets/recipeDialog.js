/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Edit and validate the ordered property filters or export recipes in this dialog.
function mountOopsRecipeDialog({kind,body,footer,payload,node,select,labeled,button,array,number,accept,dropdowns,dialog}) {
    const exports = kind === "image-export";

    // Draft entries in display order. Each entry contains its row and a function to read its current controls.
    const rows = [];
    body.classList.add("menu-recipe-body");
    const grid = node("div");
    grid.className = "menu-recipe-grid";
    const entries = node("div");
    entries.className = "menu-recipe-rows";
    const headings = exports
        ? ["Image type","Format","Scaling","Auto method","Apply mask","Actions"]
        : ["Property","Comparison","Value","Actions"];
    const header = node("div");
    header.className = "menu-recipe-row menu-recipe-heading";
    header.append(...headings.map(heading=>node("span",heading)));
    grid.append(header,entries);
    body.append(grid);

    // Place one control in its grid column for the export recipe row.
    function addCell(row,column,control) {
        const label = headings[column];
        control.setAttribute("aria-label",label);
        row.append(control);

        if (control.tagName === "SELECT") dropdowns.set(control,ownWorkspaceControl(dialog,createHTMLDropdown(control,label)));
    }
    const folders = node("input");
    folders.type = "checkbox";

    if (exports) labeled(body,"Use a folder for each image",folders);
    else body.prepend(node("p","Objects must match every filter."));

    // Create one output recipe and initialize its source, format, and scaling controls.
    function addRow(defaults={}) {
        const row = node("div");
        row.className = "menu-recipe-row";
        const type = select(array(payload.Labels),array(payload.Names),defaults.type);
        addCell(row,0,type);

        // Function that converts the current row controls to the payload MATLAB expects.
        let read;

        if (exports) {
            const format = select(["OME-TIFF","PNG"],["ome-tiff","png"],defaults.format);
            const scaling = select(["Unscaled","User scaled","Auto scaled"],["unscaled","user","auto"],defaults.scaling);
            const method = select(["Light contrast","Medium contrast","Strong contrast","Zero to max","Data range"],undefined,defaults.method);
            addCell(row,1,format);
            addCell(row,2,scaling);
            addCell(row,3,method);
            const mask = Object.assign(node("input"),{type:"checkbox",checked:Boolean(defaults.mask)});
            addCell(row,4,mask);

            // Restrict the dependent recipe choices after an image type or output format
            // changes.
            function reconcile() {
                // Whether this output is a rendered composite that requires PNG.
                const derived = /^(intensity-weighted|azimuth-order)/.test(type.value);
                format.querySelector('[value="ome-tiff"]').disabled = derived;

                if (derived) format.value = "png";
                format.disabled = derived;

                // Whether this output must use its fixed scaling or unscaled representation.
                const fixed = format.value === "ome-tiff" || ["mask","azimuth"].includes(type.value);

                if (fixed) scaling.value = "unscaled";
                scaling.disabled = fixed;
                method.disabled = scaling.value !== "auto";
                mask.disabled = format.value !== "png" || type.value === "mask";

                for (const control of [format,scaling,method]) {
                    dropdowns.get(control).refresh();
                }
            }
            for (const control of [type,format,scaling]) control.addEventListener("change",reconcile);
            reconcile();
            read = ()=>({ImageType:type.value,Format:format.value,Scaling:scaling.value,AutoMethod:method.value,ApplyMask:!mask.disabled && mask.checked});
        } else {
            const comparison = select([">","≥","=","≠","≤","<"],[">",">=","==","~=","<=","<"]);
            const value = node("input");
            value.value = "0";
            value.inputMode = "decimal";
            addCell(row,1,comparison);
            addCell(row,2,value);
            read = ()=>({Property:type.value,Operator:comparison.value,Value:number(value,"Filter value")});
        }
        const entry = {row,read};
        rows.push(entry);
        const actions = node("div");
        actions.className = "menu-row-actions";

        if (exports) actions.append(button("Duplicate",()=>{
            const values = read();
            addRow({type:values.ImageType,format:values.Format,scaling:values.Scaling,method:values.AutoMethod,mask:values.ApplyMask});
            entries.scrollTop = entries.scrollHeight;
        }));
        actions.append(button("Remove",()=>{
            rows.splice(rows.indexOf(entry),1);

            for (const select of row.querySelectorAll("select")) disposeWorkspaceControl(dialog,dropdowns.get(select));
            row.remove();
        }));
        row.append(actions);
        entries.append(row);
    }
    if (exports) array(payload.Names).slice(0,6).forEach(type=>addRow({type}));
    else addRow();
    footer.prepend(button(exports ? "Add output" : "Add filter",()=>{
        addRow();
        entries.scrollTop = entries.scrollHeight;
    }));
    accept(exports ? "Continue" : "Apply",()=>{
        if (!rows.length) throw Error(exports ? "Add at least one output." : "Add at least one filter.");
        const values = rows.map(row=>row.read());

        if (!exports) return values;

        // Recipe identities used to reject duplicate outputs. Ignore the auto method when scaling is fixed or manual.
        const keys = values.map(v=>[v.ImageType,v.Format,v.Scaling,v.Scaling === "auto" ? v.AutoMethod : "",v.ApplyMask].join("|"));

        if (new Set(keys).size !== keys.length) throw Error("Remove duplicate outputs before continuing.");
        return {Recipes:values,ImageFolders:folders.checked};
    });
}
