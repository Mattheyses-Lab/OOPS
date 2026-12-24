/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Build the tabbed settings form and collect validated control values on Apply.
function mountOopsSettingsDialog({body,payload,node,select,labeled,dialog,intensityFit,array,number,accept}) {
    const fields = new Map();
    const groups = intensityFit ? [
        ["Display",/^(Background|Foreground)/],
        ["Pixel fits",/^(ShowPixels|PixelLines)/],
        ["Mean fit",/^FitLine/],
        ["Peak markers",/^(ShowPeaks|AzimuthLines)/],
        ["Annotations",/^(ShowAnnotations|Annotations)/]
    ] : payload.SourceID === "MidlineScan" ? [
        ["Sampling",/^(Source|AlongStep|CrossStep|Width|Interpolation|Smoothing|Normalize|IncludeAuxiliary)$/],
        ["Order",/^Order/],
        ["Intensity",/^Intensity/]
    ] : [];
    const tabs = groups.length ? createWorkspaceDialogTabs(body,groups.map(([name])=>name)) : null;

    for (const pane of tabs?.panes.values() ?? [body]) pane.classList.add("menu-form");

    // Color picker triggers keyed by settings property name.
    const colorTriggers = new Map();

    for (const field of array(payload.Fields)) {
        const value = field.Value;
        let control;

        // Whether this setting is a three-component color value rendered by the custom picker.
        const isColor = Array.isArray(value) && value.length === 3;

        if (array(field.Choices).length) control = select(array(field.Labels),array(field.Choices),value);
        else {
            control = node("input");

            if (typeof value === "boolean") {
                control.type = "checkbox";
                control.checked = value;
            } else if (isColor) {
                control.value = "#"+value.map(v=>Math.round(255*v).toString(16).padStart(2,"0")).join("");
            } else {
                control.value = value;

                if (typeof value === "number") control.inputMode = "decimal";
            }
        }
        fields.set(field.Name,[field,control]);
        const group = groups.find(([,match])=>match.test(field.Name))?.[0] ?? groups[0]?.[0];
        labeled(tabs?.panes.get(group) ?? body,field.Label,control);

        if (isColor) {
            colorTriggers.set(field.Name,mountWorkspaceColorPicker(control,control.parentElement,dialog));
        }
    }
    if (fields.has("Appearance") && fields.has("Tint")) {
        const appearance = fields.get("Appearance")[1];
        const tint = fields.get("Tint")[1];
        const update = ()=>{
            tint.disabled = appearance.value !== "Tint";
            colorTriggers.get("Tint").disabled = tint.disabled;
        };
        appearance.addEventListener("change",update);
        update();
    }
    if (fields.has("IncludeAuxiliary")) {
        const source = fields.get("Source")[1];
        const checkbox = fields.get("IncludeAuxiliary")[1];
        const update = ()=>{ checkbox.disabled = !source.value.includes("Intensity"); };
        source.addEventListener("change",update);
        update();
    }
    if (fields.has("Square") && fields.has("Columns")) {
        const square = fields.get("Square")[1];
        const columns = fields.get("Columns")[1];
        const update = ()=>{ columns.disabled = square.checked; };
        square.addEventListener("change",update);
        update();
    }
    accept(payload.Action,()=>Object.fromEntries([...fields].map(([name,[field,input]])=>{
        let value = input.value;

        if (input.type === "checkbox") value = input.checked;
        else if (colorTriggers.has(name)) value = value.slice(1).match(/../g).map(v=>parseInt(v,16)/255);
        else if (typeof field.Value === "number" && input.tagName !== "SELECT") {
            value = input.disabled ? field.Value : number(input,field.Label);

            if ((["Columns","Smoothing"].includes(name) && (!Number.isInteger(value) || value < 1)) ||
                ((name.endsWith("Width") || name.endsWith("Step")) && value <= 0)) {
                throw Error("Invalid "+field.Label+".");
            }
        }
        return [name,value];
    })));
}
