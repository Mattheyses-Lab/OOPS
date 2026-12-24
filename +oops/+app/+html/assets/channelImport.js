/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Build preview panes and edit a separate mapping table for each selected source file.
function mountChannelImport(root,catalog,component) {
    // Auxiliary import shows a target and source picker. Primary import only needs the source
    // list.
    const auxiliary = catalog.Kind === "auxiliary";
    const list = value => Array.isArray(value) ? value : value ? [value] : [];
    const byID = id => root.querySelector("#"+id);
    const send = (event,data=null) => component.sendEventToMATLAB(event,data);

    // uihtml can deliver scalar fields inside MATLAB struct arrays as singleton
    // arrays. Normalize before matching names or sending an edited mapping back.
    const mappings = list(catalog.Mappings).map(rows=>list(rows).map(record=>
        Object.fromEntries(Object.entries(record).map(([field,value])=>[
            field,field === "Import" ? Boolean(list(value)[0]) : String(value ?? "")
        ]))));
    // Start with source i assigned to target i. Pairing changes alter this index list without
    // moving the mapping records.
    const pairs = catalog.Files.map((_,index)=>index);

    // Normalize the existing project channels to names and canonical colors for the mapping
    // controls.
    const definitions = list(catalog.Definitions).map(definition=>({
        Name:String(definition.Name),Color:String(definition.Color)
    }));

    // Read the allowed color dropdown options from the same catalog as MATLAB uses.
    const colors = list(catalog.Colors);

    // Use the internal choice string MATLAB expects when a new primary definition is requested.
    const newChannel = "New channel...";

    // Build each file's controls once so the shared dropdown keeps its event handlers.
    const fileRows = new Map();

    // Existing channel definitions indexed by lowercase name for matching typed names.
    const definitionsByName = new Map(definitions.map(definition=>[definition.Name.toLowerCase(),definition]));

    // Cache the target and source selectors and the mapping controls for this dialog instance.
    const targetList = byID("target-list");
    const sourceList = byID("source-list");
    const options = byID("mapping-rows");
    const status = byID("import-status");
    const auto = byID("auto-map");
    const matching = byID("apply-matching");
    const apply = byID("apply-import");

    // Keep the active target index in JavaScript’s zero-based coordinates.
    let target = 0;

    // Keep the component row currently used by the source preview.
    let current = 0;

    // Increment the revision before sending each preview so older replies can be ignored.
    let previewRevision = 0;

    // Store the one-based target index last painted by the browser. Zero requests the initial
    // target preview.
    let targetShown = 0;

    // Retain the animation-frame handle while a preview dispatch is queued.
    let previewFrame;

    root.querySelector("main").dataset.kind = catalog.Kind;
    root.querySelector("main").style.setProperty("--import-columns",auxiliary ? 2 : 1);

    for (const element of root.querySelectorAll(".target")) element.hidden = !auxiliary;
    byID("source-label").textContent = auxiliary ? "Auxiliary source files" : "Primary input images";
    byID("source-title").textContent = auxiliary ? "Source preview" : "Primary intensity preview";
    targetList.append(...catalog.Targets.map((name,index)=>new Option(name,index)));
    sourceList.append(...catalog.Files.map((name,index)=>new Option(name,index)));
    targetList.selectedIndex = auxiliary ? 0 : -1;
    sourceList.selectedIndex = 0;

    // Column captions for the import table, chosen according to the import kind.
    const headers = auxiliary ? ["Source channel","Import","Project channel","Color"] :
        ["Source channel","Project channel","Name","Color"];
    for (const text of headers) {
        const header = document.createElement("th");
        header.scope = "col";
        header.textContent = text;
        byID("mapping-head").append(header);
    }

    // Resolve the source paired with the current target, or the selected file for primary
    // import.
    function sourceIndex() { return auxiliary ? pairs[target] : sourceList.selectedIndex; }

    // Copy one mapping to source components with a matching acquisition name.
    function propagate(source,index) {
        // Draft record for this physical source component, including its project channel mapping.
        const row = mappings[source][index];

        // Predicate comparing acquisition channel names after trimming and lowercasing.
        const same = item=>item.SourceChannel.trim().toLowerCase() === row.SourceChannel.trim().toLowerCase();

        if (mappings[source].filter(same).length !== 1) return 0;

        // Number of mappings copied to other files.
        let count = 0;
        mappings.forEach((rows,file)=>{
            if (file === source) return;

            // Rows with the same acquisition name. Require exactly one match before copying.
            const matches = rows.filter(same);

            if (matches.length !== 1) return;

            // Copy the edited mapping fields while retaining the other file’s acquisition name.
            const record = matches[0];

            for (const field of Object.keys(row)) if (field !== "SourceChannel") record[field] = row[field];
            count++;
        });
        return count;
    }

    // Advance the preview revision and coalesce repeated requests during text and pointer
    // gestures.
    function requestPreview() {
        // Coalesce focus, click and mapping events without crossing the bridge
        // while the browser is still processing a text-selection gesture.
        previewRevision++;

        if (!auxiliary) {
            sendPreview();
        } else if (previewFrame === undefined) {
            previewFrame = requestAnimationFrame(()=>{
                previewFrame = undefined;
                sendPreview();
            });
        }
    }

    // Request the displayed source component and any target preview missing from the browser.
    function sendPreview() {
        // Zero-based file index. Convert it to one-based indexing in the MATLAB event.
        const source = sourceIndex();

        if (!root.isConnected || !mappings[source]?.[current]) return;
        send("preview",{request:previewRevision,target:target+1,targetKnown:targetShown,
            source:source+1,component:current+1,color:mappings[source][current].Color});
    }

    // Mount the cached mapping rows for the source currently selected.
    function renderRows() {
        const source = sourceIndex();

        if (!fileRows.has(source)) {
            fileRows.set(source,mappings[source].map((record,index)=>buildRow(source,record,index)));
        }
        const rows = fileRows.get(source);
        options.replaceChildren(...rows.map(entry=>entry.row));
        rows.forEach(({row,sync},index)=>{
            row.dataset.active = String(index === current);
            sync();
        });
        requestPreview();
    }

    // Build the controls for a component and bind edits to its source-file record.
    function buildRow(source,record,index) {
        const row = document.createElement("tr");
        const fields = auxiliary ? ["SourceChannel","Import","ProjectChannel","Color"] :
            ["SourceChannel","ProjectChannel","Name","Color"];
        row.tabIndex = 0;
        const selectRow = ()=>{
            if (current === index) return;
            current = index;

            for (const peer of options.children) peer.dataset.active = String(peer === row);
            requestPreview();
        };

        // Preview an edit field on click, after the text selection has settled.
        // A drag released outside the row is neither a preview nor a dismissal.
        row.addEventListener("click",selectRow);

        if (auxiliary) row.addEventListener("focus",selectRow);
        else row.addEventListener("focusin",selectRow);
        const controls = {};
        const dropdowns = {};
        fields.forEach((field,column)=>{
            const cell = document.createElement("td");
            row.append(cell);

            if (field === "SourceChannel") {
                cell.textContent = record[field];
                return;
            }
            const choices = field === "Color" ? colors : (!auxiliary && field === "ProjectChannel" ?
                [newChannel,...definitions.map(definition=>definition.Name)] : null);
            const input = document.createElement(choices ? "select" : "input");
            input.setAttribute("aria-label",headers[column]+" for "+record.SourceChannel);

            if (choices) {
                const entries = choices.includes(record[field]) ? choices : [...choices,record[field]];
                input.append(...entries.map(choice=>new Option(choice === newChannel ? "New..." : choice,choice)));
            } else input.type = field === "Import" ? "checkbox" : "text";
            controls[field] = input;
            cell.append(input);

            if (choices) {
                input.dataset.content = "";
                dropdowns[field] = ownWorkspaceControl(root,createHTMLDropdown(input,input.getAttribute("aria-label")));
            }
            input.addEventListener("change",()=>{
                record[field] = field === "Import" ? input.checked : input.value;

                if (!auxiliary) {
                    const name = field === "Name" ? input.value.trim() : input.value;
                    const definition = ["Name","ProjectChannel"].includes(field) && definitionsByName.get(name.toLowerCase());

                    if (definition) {
                        record.ProjectChannel = definition.Name;
                        record.Name = definition.Name;
                        record.Color = definition.Color;
                    } else if (field === "Name" || field === "Color") {
                        record.ProjectChannel = newChannel;
                    }
                }
                if (auto.checked) propagate(source,index);
                sync();

                if (field === "Color" || (!auxiliary && ["ProjectChannel","Name"].includes(field))) {
                    if (index === current) requestPreview();
                    else selectRow();
                }
            });
        });

        // Update the controls after a local or propagated mapping change.
        function sync() {
            for (const [field,input] of Object.entries(controls)) {
                if (field === "Import") input.checked = record.Import;
                else {
                    if (input.value !== record[field]) input.value = record[field];
                    dropdowns[field]?.refresh();
                }
            }
        }
        return {row,sync};
    }

    targetList.onchange = ()=>{
        target = targetList.selectedIndex;
        sourceList.selectedIndex = pairs[target];
        current = 0;
        renderRows();
    };
    sourceList.onchange = ()=>{
        if (auxiliary) {
            const requested = sourceList.selectedIndex;
            const previous = pairs[target];
            const other = pairs.indexOf(requested);

            if (other !== target) pairs[other] = previous;
            pairs[target] = requested;
        }
        current = 0;
        renderRows();
    };
    const syncMatching = ()=>{ matching.disabled = auto.checked || mappings.length < 2; };
    auto.onchange = syncMatching;
    matching.onclick = ()=>{
        const source = sourceIndex();
        let count = 0;
        mappings[source].forEach((_,index)=>{ count += propagate(source,index); });
        status.textContent = "Applied "+count+" matching channel mappings.";
    };
    byID("cancel-import").onclick = ()=>send("cancel");
    apply.onclick = ()=>{
        status.textContent = "";
        apply.disabled = true;
        send("apply",JSON.stringify({mappings:mappings.map(rows=>({Rows:rows})),pairs:pairs.map(index=>index+1)}));
    };
    component.addEventListener("preview",event=>{
        // Read the returned preview rasters and verify they belong to the current preview request.
        const frame = event.Data;

        if (frame.Request !== previewRevision) return;

        // Put the Base64 thumbnail into the matching preview image element.
        function paint(id,png) {
            const img = byID(id);
            img.src = "data:image/png;base64,"+png;
            img.hidden = false;
        }
        paint("source-preview",frame.SourcePNG);

        if (frame.TargetPNG) {
            paint("target-preview",frame.TargetPNG);
            targetShown = target+1;
        }
    });
    component.addEventListener("status",event=>{
        status.textContent = String(event.Data);
        apply.disabled = false;
    });
    syncMatching();
    renderRows();
}
