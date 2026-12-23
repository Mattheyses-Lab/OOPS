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

    const list = value => Array.isArray(value) ? value : value ? [value] : [];
    let imageID = "", revision, serial = 0, selectedID = "", channelItems = "", needsRead = false;
    const panel = parent.closest("aside");
    let adjustment;
    new MutationObserver(refresh).observe(panel,{attributes:true,attributeFilter:["hidden"]});

    for (const domain of domains) {
        const host = document.createElement("div");
        parent.append(host);
        const prefix = "oops-display-"+domain.toLowerCase();
        const scaled = domain === "Intensity" || domain === "Order";
        const editor = {state:null, pending:0, domain};
        const control = createImageDisplayControls(host,{
            idPrefix:prefix,
            lutPopover:true,
            sections:{channel:false,limits:scaled},
            onStyle:(_,live) => {
                if (!editor.state) return;
                const style = control.settings(1);
                if (adjustment?.editor === editor) {
                    editAdjustment(adjustment,style);
                    return;
                }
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
        Object.assign(editor,{host,control,field,scaled,limits,unavailable,syncing:false});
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
                editor.control.closePopups();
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
                    if (adjustment?.editor === editor) changeAdjustment(adjustment,action);
                    else request(editor,action);
                },true);
            }
            field("auto").addEventListener("change",() => {
                if (editor.syncing) return;
                const method = field("auto").value;
                if (adjustment?.editor === editor) changeAdjustment(adjustment,"method",method);
                else request(editor,"method",method);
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
        if (adjustment && imageID !== model.ImageID) adjustment.dismiss();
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
        if (adjustment) return;
        if (panel.hidden) {
            for (const editor of editors.values()) editor.control.closePopups();
            return;
        }
        if (!needsRead) return;
        needsRead = false;
        for (const editor of editors.values()) {
            editor.control.closePopups();
            editor.state = null;
            editor.dragging = false;
            request(editor,"read");
        }
    }

    function result(data) {
        const editor = editors.get(String(data.Domain));
        if (!editor || editor.pending !== data.Request) return;
        if (data.PreviewLUT) {
            const session = adjustment;
            if (session?.editor === editor && session.draft) {
                session.lut = data.PreviewLUT;
                session.preview(session.draft.Limits,session.lut);
            }
            return;
        }
        if (adjustment?.editor === editor && !adjustment.draft) {
            adjustment.base = data;
            adjustment.draft = {...data,Appearance:{...data.Appearance},Policy:{...data.Policy}};
            editor.host.style.visibility = "";
            adjustment.applyButton.disabled = false;
        }
        if (!data.Histogram?.Counts) data.Histogram = editor.state?.Histogram;
        editor.state = data;
        drawEditor(editor,data);
    }

    function drawEditor(editor,data) {
        const appearance = data.Appearance;
        const hasChannel = editor.domain !== "Intensity" || Boolean(selectedID);
        const record = {Scalar:true,Integer:Boolean(data.Integer),Range:data.Range,
            NativeRange:data.NativeRange,Limits:data.Limits,Color:appearance.Color};
        const style = {mode:viewMode(appearance.Mode),color:appearance.Color,category:appearance.Category,
            lut:appearance.LUT,limits:data.Limits,manual:false};
        editor.control.load([record],workspaceCatalog.LUTs,workspaceCatalog.Colors,{},[style]);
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
        }
    }
    const same = (left,right) => JSON.stringify(left) === JSON.stringify(right);

    function editAdjustment(session,style) {
        const draft = session.draft;
        if (!draft) return;
        if (session.editor.scaled && draft.Available && style.limits?.length === 2 &&
            !same(style.limits,draft.Limits)) {
            draft.Limits = session.manual = style.limits.slice();
            draft.Policy.KeepAuto = false;
            if (draft.Policy.Lock) draft.Policy.LockedRange = draft.Limits;
            session.editor.field("keep-auto").setAttribute("aria-pressed","false");
            session.preview(draft.Limits,session.lut);
        }
        const appearance = {
            Mode:style.mode === "color" ? "colors" : "luts",
            Color:style.color,LUT:style.lut,Category:style.category
        };
        if (!same(appearance,draft.Appearance)) {
            draft.Appearance = appearance;
            request(session.editor,"adjustmentLUT",appearance);
        }
    }

    function changeAdjustment(session,action,value) {
        const draft = session.draft;
        if (!draft?.Available) return;
        const {Policy:policy,AdjustmentRanges:ranges} = draft;
        if (action === "method") policy.AutoScaleMethod = value;
        const automatic = ranges.Auto[ranges.Methods.indexOf(policy.AutoScaleMethod)];
        if (action === "reset" || action === "auto") {
            session.manual = action === "reset" ? ranges.Reset : automatic;
            policy.KeepAuto = false;
            if (policy.Lock) policy.LockedRange = session.manual;
        } else if (action === "keepAuto") {
            policy.KeepAuto = !policy.KeepAuto;
            if (policy.KeepAuto) policy.Lock = false;
        } else if (action === "lock") {
            policy.Lock = !policy.Lock;
            if (policy.Lock) {
                policy.KeepAuto = false;
                policy.LockedRange = draft.Limits;
            }
        }
        draft.Limits = policy.KeepAuto ? automatic : policy.Lock && policy.LockedRange?.length === 2
            ? policy.LockedRange : session.manual || ranges.Local;
        drawEditor(session.editor,draft);
        session.preview(draft.Limits,session.lut);
    }

    function adjustmentChanges(session) {
        const {base,draft} = session;
        const changes = {};
        for (const key of ["Mode","Color","LUT","Category"]) {
            if (base.Appearance[key] !== draft.Appearance[key]) changes[key] = draft.Appearance[key];
        }
        if ("Category" in changes) changes.LUT = draft.Appearance.LUT;
        if ("LUT" in changes) changes.Category = draft.Appearance.Category;
        for (const key of ["KeepAuto","Lock","LockedRange","AutoScaleMethod"]) {
            if (!same(base.Policy[key],draft.Policy[key])) changes[key] = draft.Policy[key];
        }
        if (session.manual) changes.Limits = session.manual;
        return changes;
    }

    function openAdjustment(domain,channel,dismiss,preview,isCurrent) {
        adjustment?.dismiss();
        const editor = editors.get(domain);
        if (domain === "Intensity" && channel !== selectedID) {
            selectedID = channel;
            editor.select.value = channel;
            editor.dropdown.refresh();
            editor.state = null;
        }
        const panel = document.createElement("div");
        panel.className = "image-adjust-panel oops-adjust-panel";
        panel.tabIndex = -1;
        const header = document.createElement("header");
        header.className = "image-adjust-header";
        header.textContent = "Adjust image";
        const footer = document.createElement("footer");
        footer.className = "image-adjust-footer";
        const marker = document.createComment("display editor");
        editor.host.before(marker);
        editor.control.closePopups();
        const session = {editor,dismiss,preview,apply:false};
        editor.host.style.visibility = "hidden";
        adjustment = session;
        for (const [name,apply] of [["Cancel",false],["Apply",true]]) {
            const button = document.createElement("button");
            button.type = "button";
            button.textContent = name;
            if (apply) {
                button.dataset.apply = "";
                button.disabled = true;
                session.applyButton = button;
            }
            button.onclick = ()=>{
                session.apply = apply;
                dismiss();
            };
            footer.append(button);
        }
        panel.append(header,editor.host,footer);
        request(editor,"readAdjustment");
        return {
            element:panel,
            close() {
                if (adjustment !== session) return;
                adjustment = undefined;
                editor.control.closePopups();
                marker.replaceWith(editor.host);
                editor.host.style.visibility = "";
                session.preview();
                if (session.base) drawEditor(editor,session.base);
                if (session.apply && session.draft && isCurrent()) {
                    const changes = adjustmentChanges(session);
                    if (Object.keys(changes).length) request(editor,"adjust",changes);
                }
                refresh();
            }
        };
    }
    function modeFor(source) {
        const name = source.replace(/^Crop/,"");
        const domain = ["Order","Azimuth","Mask"].includes(name) ? name : "Intensity";
        const appearance = editors.get(domain)?.state?.Appearance;
        return appearance ? viewMode(appearance.Mode) : undefined;
    }
    return {update,result,mode,previews,openAdjustment,modeFor};
}
