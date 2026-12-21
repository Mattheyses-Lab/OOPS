/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
function createOopsDisplayPanel(parent,send,onPreview,onFinish) {
    const domains = ["Intensity","Order","Azimuth","Mask"];
    const editors = new Map();
    const lutPreviews = new Map();
    const pendingPreviews = new Set();
    const lutKey = ({Category,Name}) => JSON.stringify([Category,Name]);

    function requestPreviews(entries) {
        const missing = entries.filter(entry=>{
            const key = lutKey(entry);
            if (lutPreviews.has(key) || pendingPreviews.has(key)) return false;
            pendingPreviews.add(key);
            return true;
        });
        if (missing.length) send("lutPreviews",missing);
    }

    function updateLUTSwatch(editor) {
        const appearance = editor.state?.Appearance;
        if (appearance?.Mode !== "luts" || !appearance.LUT) return;
        const entry = {Name:appearance.LUT,Category:appearance.Category};
        editor.lutPopup.preview(lutPreviews.get(lutKey(entry)));
        requestPreviews([entry]);
    }

    const list = value => Array.isArray(value) ? value : value ? [value] : [];
    let imageID = "", revision, serial = 0, selectedID = "", channelItems = "", needsRead = false;
    const panel = parent.closest("aside");
    new MutationObserver(refresh).observe(panel,{attributes:true,attributeFilter:["hidden"]});

    for (const domain of domains) {
        const host = document.createElement("div");
        parent.append(host);
        const prefix = "oops-display-"+domain.toLowerCase();
        const scaled = domain === "Intensity" || domain === "Order";
        const editor = {state:null, pending:0, domain};
        const control = createImageDisplayControls(host,{
            idPrefix:prefix,
            sections:{channel:false,limits:scaled},
            onStyle:(_,live) => {
                if (!editor.state) return;
                const style = control.settings(1);
                const previous = editor.state.Appearance;
                const changedLimits = style.limits?.length === 2 &&
                    style.limits.some((value,i) => value !== editor.state.Limits[i]);
                const channel = domain === "Intensity" ? selectedID : "";
                if (live) {
                    if (!style.limits?.length || (!changedLimits && !editor.dragging)) return;
                    editor.dragging = true;
                    onPreview(domain,channel,style.limits);
                    return;
                }
                if (editor.dragging) {
                    editor.dragging = false;
                    onFinish(domain,channel,!changedLimits);
                }
                if (style.mode !== viewMode(previous.Mode)) {
                    request(editor,"mode",style.mode === "color" ? "colors" : "luts");
                } else if (style.mode === "color" && style.color !== previous.Color) {
                    request(editor,"color",style.color);
                } else if (style.mode === "lut" && style.lut &&
                    (style.lut !== previous.LUT || style.category !== previous.Category)) {
                    request(editor,"lut",{name:style.lut,category:style.category});
                } else if (changedLimits) {
                    request(editor,"limits",style.limits);
                }
            },
            requestPreviews
        });
        const field = name => host.querySelector("#"+prefix+"-"+name);
        const lutPopup = createLUTPopup(field("lut-controls"));
        const fieldset = field("scalar-controls");
        fieldset.querySelector("legend").textContent = domain;
        const limits = host.querySelector('[data-display-section="limits"]');
        const unavailable = document.createElement("p");
        unavailable.className = "display-unavailable";
        if (scaled) {
            unavailable.textContent = domain === "Order" ? "Order data are unavailable." :
                "This channel has no intensity data on the active image.";
            limits.before(unavailable);
        }
        Object.assign(editor,{host,control,field,scaled,limits,lutPopup,unavailable,syncing:false});
        if (domain === "Intensity") {
            const select = document.createElement("select");
            select.id = prefix+"-semantic-channel";
            const label = document.createElement("label");
            label.htmlFor = select.id;
            label.textContent = "Channel";
            fieldset.querySelector("legend").after(label,select);
            editor.select = select;
            editor.dropdown = createHTMLDropdown(select,"Channel");
            select.addEventListener("change",() => {
                if (editor.dragging) onFinish(domain,selectedID,true);
                editor.dragging = false;
                selectedID = select.value;
                editor.lutPopup.close();
                editor.state = null;
                request(editor,"read");
            });
        }
        if (scaled) {
            // These actions belong to the OOPS model. The visual controls and
            // the range interaction remain in the shared MATLABX component.
            for (const [name,action] of [
                ["autoscale","auto"],["keep-auto","keepAuto"],["lock","lock"],["reset","reset"]
            ]) {
                field(name).addEventListener("click",event => {
                    event.stopImmediatePropagation();
                    request(editor,action);
                },true);
            }
            field("auto").addEventListener("change",() => {
                if (!editor.syncing) request(editor,"method",field("auto").value);
            });
        }
        editors.set(domain,editor);
    }

    function viewMode(value) { return value === "colors" ? "color" : "lut"; }
    function request(editor,action,value=null) {
        editor.pending = ++serial;
        const channel = editor.domain === "Intensity" ? selectedID : "";
        send("displayEditor",{domain:editor.domain,channel,image:imageID,action,value,request:editor.pending});
    }

    function update(model) {
        const items = list(model.DisplayChannels);
        const changed = channelItems !== JSON.stringify(items) || imageID !== model.ImageID ||
            revision !== model.DisplayRevision;
        if (!changed) return;
        imageID = model.ImageID;
        revision = model.DisplayRevision;
        channelItems = JSON.stringify(items);
        const intensity = editors.get("Intensity");
        const ids = items.map(item=>item.ID);
        if (!ids.includes(selectedID)) {
            selectedID = ids.includes(model.PrimaryChannelID) ? model.PrimaryChannelID : ids[0] || "";
        }
        intensity.select.replaceChildren(...(items.length ? items.map(item=>new Option(item.Name,item.ID)) :
            [new Option("No imported channels","")]));
        intensity.select.disabled = !items.length;
        intensity.select.value = selectedID;
        intensity.dropdown.refresh();
        needsRead = true;
        refresh();
    }

    function refresh() {
        if (panel.hidden) {
            for (const editor of editors.values()) editor.lutPopup.close();
            return;
        }
        if (!needsRead) return;
        needsRead = false;
        for (const editor of editors.values()) {
            editor.lutPopup.close();
            editor.state = null;
            editor.dragging = false;
            request(editor,"read");
        }
    }

    function result(data) {
        const editor = editors.get(String(data.Domain));
        if (!editor || editor.pending !== data.Request) return;
        const appearance = data.Appearance;
        const hasChannel = editor.domain !== "Intensity" || Boolean(selectedID);
        const record = {Scalar:true,Integer:Boolean(data.Integer),Range:data.Range,
            NativeRange:data.NativeRange,Limits:data.Limits,Color:appearance.Color};
        const style = {mode:viewMode(appearance.Mode),color:appearance.Color,category:appearance.Category,
            lut:appearance.LUT,limits:data.Limits,manual:false};
        // Range and appearance edits leave the histogram's samples unchanged.
        if (Array.isArray(data.Histogram) && !data.Histogram.length) {
            data.Histogram = editor.state?.Histogram;
        }
        editor.state = data;
        editor.control.load([record],workspaceCatalog.LUTs,workspaceCatalog.Colors,{},[style]);
        editor.lutPopup.update(appearance.LUT,appearance.Category);
        updateLUTSwatch(editor);
        editor.host.querySelector('[data-display-section="color"]').hidden = !hasChannel;
        editor.limits.hidden = !editor.scaled || !data.Available;
        if (editor.scaled) {
            editor.unavailable.hidden = Boolean(data.Available) || !hasChannel;
            const {field} = editor;
            editor.syncing = true;
            field("auto").value = data.Policy.AutoScaleMethod;
            field("auto").dispatchEvent(new Event("change"));
            field("lock").setAttribute("aria-pressed",String(data.Policy.Lock));
            field("keep-auto").setAttribute("aria-pressed",String(data.Policy.KeepAuto));
            editor.syncing = false;
            editor.control.result(1,data.Limits,undefined,false,undefined,data.Histogram);
        }
    }

    function mode(source,value) {
        const name = source.replace(/^Crop/,"");
        const domain = ["Order","Azimuth","Mask"].includes(name) ? name : "Intensity";
        request(editors.get(domain),"mode",value === "color" ? "colors" : "luts");
    }

    function previews(data) {
        const records = list(data).map(entry => ({
            ...entry, Name:String(entry.Name), Category:String(entry.Category)
        }));
        for (const record of records) {
            const key = lutKey(record);
            pendingPreviews.delete(key);
            lutPreviews.set(key,record.Colors);
        }
        for (const editor of editors.values()) {
            editor.control.previews(records);
            updateLUTSwatch(editor);
        }
    }
    return {update,result,mode,previews};
}
