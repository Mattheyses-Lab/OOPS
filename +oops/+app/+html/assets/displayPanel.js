/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Mount per-domain controls and synchronize their values with MATLAB display policy.
function createOopsDisplayPanel(parent,send,onPreview,onFinish) {
    // Build one section per display domain. Only the intensity editor includes a semantic channel
    // selector.
    const domains = ["Intensity","Order","Azimuth","Mask"];

    // Keep the shared control instance and the last MATLAB reply for each domain.
    const editors = new Map();

    // Cache the colors used to draw each LUT swatch.
    const lutPreviews = new Map();

    // Track LUT keys already requested so reopening a dropdown does not send duplicate work.
    const pendingPreviews = new Set();

    // Use the category together with the LUT name as the cache key.
    const lutKey = ({Category,Name}) => JSON.stringify([Category,Name]);

    // Request LUT swatches for the catalog entries missing from the browser cache.
    function requestPreviews(entries) {
        // Catalog entries whose LUT swatches are neither cached nor already requested.
        const missing = entries.filter(entry=>{
            const key = lutKey(entry);

            if (lutPreviews.has(key) || pendingPreviews.has(key)) return false;
            pendingPreviews.add(key);
            return true;
        });

        if (missing.length) send("lutPreviews",missing);
    }

    const list = value => Array.isArray(value) ? value : value ? [value] : [];

    // Track the active image, its display revision, the request counter, and the selected channel.
    // The serialized choices detect registry changes; the read flag is set when the panel needs a
    // refresh.
    let imageID = "", revision, serial = 0, selectedID = "", channelItems = "", needsRead = false;

    // Observe the sidebar’s visibility so hidden controls do not read image histograms.
    const panel = parent.closest("aside");

    // Store the active viewport adjustment session while its controls preview uncommitted edits.
    let adjustment;
    new MutationObserver(refresh).observe(panel,{attributes:true,attributeFilter:["hidden"]});

    for (const domain of domains) {
        // Accordion section, caption, and mount point for the shared controls of this domain.
        const pane = document.createElement("details");
        const heading = document.createElement("summary");
        heading.textContent = domain;
        const host = document.createElement("div");
        pane.open = true;
        pane.append(heading,host);
        parent.append(pane);

        // Give every generated control an ID scoped to its display domain.
        const prefix = "oops-display-"+domain.toLowerCase();

        // Only intensity and order expose adjustable limits and a histogram.
        const scaled = domain === "Intensity" || domain === "Order";

        // Store the committed reply and pending request number for this editor.
        const editor = {state:null, pending:0, domain};

        // Shared MATLABX editor. OOPS gives it one component at a time.
        const control = createImageDisplayControls(host,{
            idPrefix:prefix,
            sections:{channel:false,limits:scaled},
            onStyle:(_,live) => {
                if (!editor.state) return;

                // Read the control’s proposed display state for its single configured component.
                const style = control.settings(1);

                if (adjustment?.editor === editor) {
                    editAdjustment(adjustment,style);
                    return;
                }

                // Compare the proposed colors and limits with the last committed MATLAB reply.
                const previous = editor.state.Appearance;

                // Whether the proposed limits differ from the two saved limits for this component.
                const changedLimits = style.limits?.length === 2 &&
                    style.limits.some((value,i) => value !== editor.state.Limits[i]);
                // Project channel ID for intensity edits. Other domains have one shared editor.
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

                    if (!changedLimits) loadPolicy(editor,editor.state);
                }

                // Send only fields whose appearance values differ from the committed state.
                const changes = {};

                if (style.mode !== viewMode(previous.Mode)) changes.Mode = style.mode === "color" ? "colors" : "luts";

                if (style.mode === "color" && style.color !== previous.Color) changes.Color = style.color;

                if (style.mode === "lut" && style.lut &&
                    (style.lut !== previous.LUT || style.category !== previous.Category)) {
                    changes.LUT = style.lut;
                    changes.Category = style.category;
                }
                if (Object.keys(changes).length) {
                    request(editor,"adjust",changes);
                } else if (changedLimits) {
                    request(editor,"limits",style.limits);
                }
            },
            onPolicy: policy => queueScale(editor,policy),
            onAuto: (_,method) => queueScale(editor,control.getPolicy(),method),
            requestPreviews
        });

        // Look up an element generated by the shared editor using its domain-scoped ID.
        const field = name => host.querySelector("#"+prefix+"-"+name);
        const fieldset = field("scalar-controls");
        fieldset.querySelector("legend").textContent = domain;
        pane.addEventListener("toggle",()=>{
            if (!pane.open) control.closePopups();
        });

        // Color and limits containers, plus a message shown when the source has no samples.
        const appearance = host.querySelector('[data-display-section="color"]');
        const limits = host.querySelector('[data-display-section="limits"]');
        const unavailable = document.createElement("p");
        unavailable.className = "display-unavailable";

        if (scaled) {
            unavailable.textContent = domain === "Order" ? "Order data are unavailable." :
                "This channel has no intensity data on the active image.";
            limits.before(unavailable);
        }
        Object.assign(editor,{host,control,scaled,limits,unavailable,appearance});

        if (domain === "Intensity") {
            // Semantic channel picker backed by project channel IDs.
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
        editors.set(domain,editor);
    }

    // Load committed limits, lock mode, and auto method into the shared display controls.
    function loadPolicy(editor,data) {
        const {Policy:policy} = data;
        editor.control.setPolicy({mode:policy.KeepAuto ? "auto" : policy.Lock ? "lock" : "",
            method:policy.AutoScaleMethod,limits:policy.LockedRange?.length ? policy.LockedRange : data.Limits});
    }

    // Coalesce related scale events in one microtask before sending the resulting policy.
    function queueScale(editor,policy,automaticMethod) {
        // Current adjustment draft if this editor is mounted in a viewport popover.
        const session = adjustment?.editor === editor ? adjustment : null;
        const data = session ? session.draft : editor.state;

        if (!data?.Available) return;

        // A manual drag clears Keep auto in the shared control. Persist that
        // with the final limit edit, after the foreground preview has settled.
        const limits = editor.control.settings(1).limits;

        if (!automaticMethod && data.Policy.KeepAuto && policy.mode === "" &&
            limits?.length === 2 && !same(limits,data.Limits)) return;
        // Keep auto and the method menu can emit a policy change and an
        // autoscale request in the same gesture. Send a single model update.
        if (editor.scaleEdit) {
            editor.scaleEdit = {policy,automaticMethod,session,data};
            return;
        }
        editor.scaleEdit = {policy,automaticMethod,session,data};
        queueMicrotask(()=>{
            // Latest scaling policy, autoscale method, and target draft or committed state.
            const edit = editor.scaleEdit;
            editor.scaleEdit = null;

            if (edit.session) {
                if (adjustment === edit.session) changeAdjustment(edit.session,edit.policy,edit.automaticMethod);
            } else if (!adjustment && editor.state === edit.data) {
                request(editor,"scale",{mode:edit.policy.mode,method:edit.policy.method,
                    limits:edit.policy.limits,automaticMethod:edit.automaticMethod});
            }
        });
    }

    // Map the saved plural mode name to the shared selector’s singular mode.
    function viewMode(value) { return value === "colors" ? "color" : "lut"; }
    // Send a display edit with its domain, channel ID, and active image.
    function request(editor,action,value=null) {
        editor.pending = ++serial;
        editor.pendingAction = action;
        const channel = editor.domain === "Intensity" ? selectedID : "";
        send("displayEditor",{domain:editor.domain,channel,image:imageID,action,value,request:editor.pending});
    }

    // Choose the controls and channel values appropriate for the latest project state.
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

        // IDs available in the menu, used to retain the current choice when possible.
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

    // Read the visible editors for the active image and selected intensity channel.
    function refresh() {
        if (adjustment) return;

        if (panel.hidden) {
            for (const editor of editors.values()) {
                editor.control.closePopups();
            }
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

    // Apply a settings reply if it belongs to the current editor or adjustment session.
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
        const style = editor.control.settings(1);
        const appearance = data.Appearance;
        const acknowledgedAppearance = ["mode","color","lut","adjust"].includes(editor.pendingAction) &&
            style.mode === viewMode(appearance.Mode) &&
            (style.mode === "color" ? style.color === appearance.Color :
                style.lut === appearance.LUT && style.category === appearance.Category);
        drawEditor(editor,data,acknowledgedAppearance);
    }

    // Paint one editor from a MATLAB display snapshot.
    function drawEditor(editor,data,keepAppearance=false) {
        const appearance = data.Appearance;
        const hasChannel = editor.domain !== "Intensity" || Boolean(selectedID);

        // Component descriptor containing range and histogram data consumed by MATLABX.
        const record = {Scalar:true,Integer:Boolean(data.Integer),Range:data.Range,
            NativeRange:data.NativeRange,Limits:data.Limits,Color:appearance.Color};
        const style = {mode:viewMode(appearance.Mode),color:appearance.Color,category:appearance.Category,
            lut:appearance.LUT,limits:data.Limits,manual:false};
        if (!keepAppearance) editor.control.load([record],workspaceCatalog.LUTs,workspaceCatalog.Colors,{},[style]);
        editor.appearance.hidden = !hasChannel;
        editor.limits.hidden = !editor.scaled || !data.Available;

        if (editor.scaled) {
            editor.unavailable.hidden = Boolean(data.Available) || !hasChannel;
            loadPolicy(editor,data);
            editor.control.result(1,data.Limits,undefined,false,undefined,data.Histogram);
        }
    }

    // Translate a viewport color-mode command into the matching sidebar domain edit.
    function mode(source,value) {
        const name = source.replace(/^Crop/,"");
        const domain = ["Order","Azimuth","Mask"].includes(name) ? name : "Intensity";
        request(editors.get(domain),"mode",value === "color" ? "colors" : "luts");
    }

    // Store received LUT swatches and refresh any visible picker that uses them.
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

    // Apply a temporary color or limit change during a viewport adjustment.
    function editAdjustment(session,style) {
        const draft = session.draft;

        if (!draft) return;

        if (session.editor.scaled && draft.Available && style.limits?.length === 2 &&
            !same(style.limits,draft.Limits)) {
            draft.Limits = session.manual = style.limits.slice();
            draft.Policy.KeepAuto = false;

            if (draft.Policy.Lock) draft.Policy.LockedRange = draft.Limits;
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

    // Ask MATLAB for new limits using the adjustment’s scaling policy.
    function changeAdjustment(session,state,automaticMethod) {
        const draft = session.draft;

        if (!draft?.Available) return;
        const {Policy:policy,AdjustmentRanges:ranges} = draft;
        policy.AutoScaleMethod = state.method;
        policy.KeepAuto = state.mode === "auto";
        policy.Lock = state.mode === "lock";

        if (policy.Lock && state.limits?.length === 2) policy.LockedRange = state.limits;
        const method = policy.KeepAuto ? state.method : automaticMethod;
        const automatic = ranges.Auto[ranges.Methods.indexOf(method)];

        if (automatic && !policy.KeepAuto) session.manual = automatic;
        draft.Limits = policy.KeepAuto && automatic ? automatic :
            policy.Lock && policy.LockedRange?.length === 2 ? policy.LockedRange : session.manual || ranges.Local;
        drawEditor(session.editor,draft);
        session.preview(draft.Limits,session.lut);
    }

    // Collect changed fields for Apply while leaving omitted fields untouched.
    function adjustmentChanges(session) {
        // Original reply and edited copy. Compare them to build the Apply request.
        const {base,draft} = session;

        // Send only fields whose appearance values differ from the committed state.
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

    // Create a local adjustment session and connect its preview, Apply, and Cancel paths.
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

        // Placeholder for moving the shared editor back to the sidebar when the popover closes.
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

    // Resolve the active color mode for the requested image source.
    function modeFor(source) {
        const name = source.replace(/^Crop/,"");
        const domain = ["Order","Azimuth","Mask"].includes(name) ? name : "Intensity";
        const appearance = editors.get(domain)?.state?.Appearance;
        return appearance ? viewMode(appearance.Mode) : undefined;
    }
    return {update,result,mode,previews,openAdjustment,modeFor};
}
