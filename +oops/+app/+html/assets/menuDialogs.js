/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Build tab buttons and their content panels inside a shared modal.
function createWorkspaceDialogTabs(body,names) {
    const list = document.createElement("div");
    list.className = "menu-tab-list";
    list.setAttribute("role","tablist");
    list.setAttribute("aria-label","Settings sections");
    body.classList.add("menu-tab-body");
    body.append(list);

    // Tab name to pane element lookup used when adding fields to a dialog section.
    const panes = new Map();
    const tabs = names.map((name,index)=>{
        const tab = document.createElement("button");
        tab.type = "button";
        tab.id = "menu-tab-"+index;
        tab.textContent = name;
        tab.setAttribute("role","tab");
        const pane = document.createElement("section");
        pane.id = "menu-tab-panel-"+index;
        pane.className = "menu-tab-panel";
        pane.setAttribute("role","tabpanel");
        pane.setAttribute("aria-labelledby",tab.id);
        tab.setAttribute("aria-controls",pane.id);
        list.append(tab);
        body.append(pane);
        panes.set(name,pane);
        tab.onclick = ()=>select(name);
        tab.addEventListener("keydown",event=>{
            const keys = {ArrowLeft:(index+names.length-1)%names.length,
                ArrowRight:(index+1)%names.length,Home:0,End:names.length-1};
            if (!Object.hasOwn(keys,event.key)) return;
            event.preventDefault();
            select(names[keys[event.key]],true);
        });
        return tab;
    });

    // Show the selected panel and update focus and ARIA state.
    function select(name,focus=false) {
        tabs.forEach((tab,index)=>{
            const active = names[index] === name;
            tab.setAttribute("aria-selected",String(active));
            tab.tabIndex = active ? 0 : -1;
            panes.get(names[index]).hidden = !active;

            if (active && focus) tab.focus();
        });
    }
    select(names[0]);
    return {panes,select};
}

// Build the requested modal using its MATLAB payload and scoped event bus.
function mountWorkspaceMenuDialog(dialog,kind,title,payload,bus,component) {
    const node = (tag,text)=>{
        const element = document.createElement(tag);

        if (tag === "input") element.type = "text";

        if (text !== undefined) element.textContent = text;
        return element;
    };
    const send = (name,data)=>bus.sendEventToMATLAB(name,data);
    const button = (text,action,primary=false)=>{
        const result = node("button",text);
        result.type = "button";

        if (primary) result.dataset.apply = "";
        result.onclick = action;
        return result;
    };
    const panel = node("main");
    const body = node("section");
    const footer = node("footer");
    const status = node("div");
    status.setAttribute("role","status");
    const intensityFit = payload.SourceID === "IntensityFit";
    dialog.classList.add("workspace-menu-dialog","menu-"+kind);
    panel.append(node("h2",title),body,status,footer);
    dialog.append(panel);
    footer.append(button("Cancel",()=>send("cancel")));
    const accept = (text,read)=>{
        const action = button(text,()=>{
            try {
                const values = read();
                status.textContent = "";
                send("apply",values);
            } catch (error) {
                status.textContent = error.message;
            }
        },true);
        footer.append(action);
        return action;
    };
    const array = value=>Array.isArray(value) ? value : value == null ? [] : [value];
    const number = (input,label)=>{
        const value = Number(input.value);

        if (!input.value.trim() || !Number.isFinite(value)) throw Error(label+" requires a finite number.");
        return value;
    };
    const select = (labels,values=labels,value)=>{
        const control = node("select");
        control.append(...labels.map((label,i)=>new Option(label,values[i])));

        if (value !== undefined) control.value = value;
        return control;
    };

    // Custom dropdowns keyed by their backing select, so a programmatic value change can refresh the trigger.
    const dropdowns = new WeakMap();
    const labeled = (parent,label,control)=>{
        const field = node("label",label);
        field.append(control);
        parent.append(field);

        if (control.tagName === "SELECT") dropdowns.set(control,ownWorkspaceControl(dialog,createHTMLDropdown(control,label)));
        return control;
    };

    // Build a table from the column headers and rows received from MATLAB.
    function table(section,title,data) {
        const rows = array(data.Rows);
        section.append(node("h3",title));

        if (!rows.length) {
            section.append(node("p","No entries."));
            return;
        }
        const scroller = node("div");
        scroller.className = "menu-table-scroll";
        const element = node("table");
        const headings = element.createTHead().insertRow();

        for (const header of array(data.Headers)) headings.append(node("th",header));
        const contents = element.createTBody();

        for (const row of rows) {
            const target = contents.insertRow();

            for (const value of array(row)) target.append(node("td",value));
        }
        scroller.append(element);
        section.append(scroller);
    }

    if (kind === "choice") {
        body.append(node("p",payload.Message));
        footer.replaceChildren(...array(payload.Choices).map((choice,index,choices)=>
            button(choice,()=>send("apply",choice),index === choices.length-1 && choice !== "Cancel")));
    } else if (kind === "calibration-groups") {
        body.append(node("p","Choose groups to assign the imported calibrations to. Leave all unchecked to import only."));
        const checked = new Set(array(payload.Checked));
        const checks = array(payload.Groups).map(group=>labeled(body,group.Name,Object.assign(node("input"),{
            type:"checkbox",value:group.ID,checked:checked.has(group.ID)
        })));
        accept("Import",()=>({IDs:checks.filter(input=>input.checked).map(input=>input.value)}));
    } else if (kind === "palette") {
        const search = Object.assign(node("input"),{type:"search",placeholder:"Search palettes"});
        search.setAttribute("aria-label","Search palettes");

        // Scrollable recipe or filter rows. The column headings sit outside this element.
        const entries = node("div");
        entries.className = "menu-palette-list";
        const recolor = Object.assign(node("input"),{type:"checkbox"});
        body.append(search,entries);
        labeled(body,"Recolor existing items",recolor);
        const rows = array(payload.Rows);
        let active = rows.find(row=>row.Name === payload.Name && row.Category === payload.Category) || rows[0];
        const anchor = payload.Anchor;
        dialog.style.margin = "0";
        dialog.addEventListener("click",event=>{
            if (event.target !== dialog) return;
            const bounds = dialog.getBoundingClientRect();

            if (event.clientX < bounds.left || event.clientX > bounds.right ||
                event.clientY < bounds.top || event.clientY > bounds.bottom) send("cancel");
        });
        requestAnimationFrame(()=>{
            dialog.style.left = Math.max(8,Math.min(anchor.x,innerWidth-dialog.offsetWidth-8))+"px";
            dialog.style.top = Math.max(8,Math.min(anchor.y,innerHeight-dialog.offsetHeight-8))+"px";
        });

        // Filter the palette catalog and render the matching swatches.
        function paint() {
            const query = search.value.trim().toLowerCase();
            entries.replaceChildren(...rows.filter(row=>(row.Name+" "+row.Category).toLowerCase().includes(query)).map(row=>{
                const item = button(row.Name+" · "+row.Category,()=>{
                    active = row;

                    for (const sibling of entries.children) sibling.setAttribute("aria-pressed",String(sibling === item));
                });
                const swatch = node("span");
                const colors = array(row.Colors);
                swatch.style.background = `linear-gradient(to right,${colors.flatMap((color,i)=>
                    [`${color} ${100*i/colors.length}%`,`${color} ${100*(i+1)/colors.length}%`]).join(",")})`;
                item.prepend(swatch);
                item.setAttribute("aria-pressed",String(row === active));
                return item;
            }));
        }
        search.oninput = paint;
        paint();
        accept("Apply",()=>({Name:active.Name,Category:active.Category,Recolor:recolor.checked}));
    } else if (kind === "object-gallery") {
        const toolbar = node("div");
        toolbar.className = "object-gallery-toolbar";
        const scope = labeled(toolbar,"Scope",select(["Active image","Active group","Project"],
            ["Image","Group","Project"],payload.Scope));
        const source = labeled(toolbar,"Source",select(["Average intensity","Order","Azimuth","Mask"],
            ["AverageIntensity","Order","Azimuth","Mask"]));
        const grid = node("div");
        grid.className = "object-gallery-grid";
        grid.setAttribute("aria-label","Objects");
        const end = node("div");
        end.className = "object-gallery-end";
        grid.append(end);
        body.append(toolbar,grid);
        const cards = new Map();
        let page = 0, request = 0, more = true, loading = false;
        const range = node("span");
        range.setAttribute("aria-live","polite");
        footer.replaceChildren(range,button("Close",()=>send("cancel"),true));

        // Ask MATLAB for the next thumbnail batch without blocking existing rows.
        function loadMore() {
            if (!dialog.open || loading || !more) return;
            loading = true;
            grid.setAttribute("aria-busy","true");
            end.textContent = "Loading objects…";
            send("page",{scope:scope.value,source:source.value,page:page+1,request:++request});
        }

        // Clear the current gallery when its scope or source changes.
        function reset() {
            page = 0;
            more = true;
            loading = false;
            status.textContent = "";
            range.textContent = "";
            cards.clear();
            grid.replaceChildren(end);
            grid.scrollTop = 0;
            loadMore();
        }
        scope.onchange = source.onchange = reset;
        const observer = new IntersectionObserver(entries=>{
            if (entries.some(entry=>entry.isIntersecting)) loadMore();
        },{root:grid,rootMargin:"0px 0px 220px 0px"});
        ownWorkspaceControl(dialog,{dispose:()=>observer.disconnect()});
        observer.observe(end);
        bus.addEventListener("page",event=>{
            const data = event.Data;

            if (data.Request !== request) return;
            page = data.Page;
            more = page < data.PageCount;
            loading = false;
            range.textContent = data.Total ? `${data.Last} of ${data.Total} objects` : "";
            grid.removeAttribute("aria-busy");
            end.textContent = data.Total ? "" : "No objects in this scope.";
            const batch = node("div");
            batch.className = "object-gallery-batch";
            batch.style.setProperty("--gallery-atlas",data.PNG ? `url("data:image/png;base64,${data.PNG}")` : "none");

            for (const [index,item] of array(data.Rows).entries()) {
                const card = node("article");
                const tile = button("",()=>send("activate",{id:item.ID}));
                tile.className = "object-gallery-tile";
                tile.setAttribute("aria-pressed",String(item.ID === data.ActiveID));
                tile.setAttribute("aria-label",`Activate ${item.Name} in ${item.Image}`);
                const thumb = node("span");
                thumb.className = "object-gallery-thumb";

                if (item.Available) {
                    const x = index % data.Columns;
                    const y = Math.floor(index/data.Columns);
                    thumb.style.backgroundImage = "var(--gallery-atlas)";
                    thumb.style.backgroundSize = `${100*data.Columns}% ${100*data.AtlasRows}%`;
                    thumb.style.backgroundPosition = `${100*x/(data.Columns-1)}% ${100*y/Math.max(1,data.AtlasRows-1)}%`;
                } else thumb.textContent = "Unavailable";
                const name = node("strong",item.Name);
                const location = node("span",item.Group+" › "+item.Image);
                location.title = location.textContent;
                tile.append(thumb);
                location.className = "object-gallery-location";
                const caption = node("div");
                caption.className = "object-gallery-caption";
                caption.append(name,location);
                const check = node("input");
                check.type = "checkbox";
                check.checked = item.Checked;
                check.setAttribute("aria-label",`Select ${item.Name} in ${item.Image}`);
                check.onchange = ()=>send("check",{id:item.ID,checked:check.checked});
                const label = node("div");
                label.className = "object-gallery-label";
                const dot = node("span");
                dot.className = "category-color";
                dot.style.backgroundColor = item.Color;

                if (item.Color) label.append(dot);
                const labelName = node("span",item.Label || "Unlabeled");
                labelName.title = labelName.textContent;
                label.append(labelName,check);
                card.append(tile,caption,label);
                cards.set(item.ID,{tile,check});
                batch.append(card);
            }
            grid.insertBefore(batch,end);

            // A short batch may leave the sentinel inside the prefetch region.
            requestAnimationFrame(()=>{
                if (end.getBoundingClientRect().top <= grid.getBoundingClientRect().bottom+220) loadMore();
            });
        });
        bus.addEventListener("pageError",event=>{
            if (event.Data.Request !== request) return;
            grid.removeAttribute("aria-busy");
            loading = false;
            more = false;
            end.textContent = "";
            status.textContent = event.Data.Message;
        });
        bus.addEventListener("state",event=>{
            const {ActiveID,ID,Checked} = event.Data;

            for (const [id,{tile,check}] of cards) {
                tile.setAttribute("aria-pressed",String(id === ActiveID));

                if (id === ID) check.checked = Checked;
            }
        });
        requestAnimationFrame(()=>{ if (dialog.open && !request) loadMore(); });
    } else if (kind === "swarm-summary") {
        table(body,"Descriptive statistics",payload);
        footer.replaceChildren(button("Copy",()=>send("copy")),button("Export…",()=>send("export")),
            button("Close",()=>send("cancel"),true));
        bus.addEventListener("status",event=>{status.textContent = event.Data;});
    } else if (kind === "runtime") {
        const summary = payload.Summary;
        const cache = payload.Cache;
        const mib = value=>Number(value).toLocaleString(undefined,{maximumFractionDigits:2})+" MiB";
        const cached = summary.RawMiB + summary.CorrectedMiB + summary.CalibrationMiB +
            summary.AuxiliaryMiB + summary.AuxiliaryPlaneMiB;
        const totals = node("dl");
        totals.className = "runtime-totals";

        for (const [label,value] of [
            ["Total tracked memory",cached + summary.AnalysisMiB],
            ["Project cache",cached],
            ["Stored analysis arrays",summary.AnalysisMiB]
        ]) {
            const item = node("div");
            item.append(node("dt",label),node("dd",mib(value)));
            totals.append(item);
        }
        body.append(totals,node("p","Snapshot of tracked arrays and buffers. Other viewer buffers and MATLAB process overhead are outside this total."));
        body.append(node("h3","Project cache breakdown"));
        const pairs = node("dl");

        for (const [label,value,details] of [
            ["Raw inputs",summary.RawMiB,`${summary.RawImageCount} of ${summary.ImageCount} images loaded · cache limit ${mib(cache.RawInputLimitMiB)}`],
            ["Corrected stacks",summary.CorrectedMiB,`${summary.CorrectedImageCount} images cached · ${mib(cache.PinnedCorrectedStackMiB)} pinned · evictable limit ${mib(cache.CorrectedStackLimitMiB)}`],
            ["Normalized calibrations",summary.CalibrationMiB,`cache limit ${mib(cache.CalibrationLimitMiB)}`],
            ["Auxiliary sources",summary.AuxiliaryMiB,`${summary.AuxiliarySourceCount} unique loaded sources`],
            ["Auxiliary viewer planes",summary.AuxiliaryPlaneMiB,"active image"]
        ]) {
            const valueCell = node("dd",mib(value));
            valueCell.append(node("span",details));
            pairs.append(node("dt",label),valueCell);
        }
        pairs.className = "runtime-breakdown";
        body.append(pairs);
        table(body,"Images",payload.Images);
        table(body,"Calibrations",payload.Calibrations);
        footer.replaceChildren(button("Close",()=>send("cancel"),true));
    } else if (kind === "plot-view" || kind === "image-view") {
        const output = {
            onOutput: request=>component.sendEventToMATLAB("graphicOutput",request),
            onOutputError: error=>component.sendEventToMATLAB("workspaceError",error.message)
        };
        const view = node("div");
        view.className = "menu-graphic";
        footer.replaceChildren(button("Close",()=>send("cancel"),true));

        if (kind === "plot-view") {
            body.append(view);
            requestAnimationFrame(()=>{
                if (!dialog.open) return;
                const host = ownWorkspaceControl(dialog,createPlotHost(view,{...output,hiddenContextActions:["zoom","pan"]}));
                host.setSource(title,()=>({
                    ...payload,interactions:["zoom","pan"],
                    traces:array(payload.traces).map(trace=>({...trace,x:array(trace.x),y:array(trace.y)}))
                }));
            });
        } else {
            body.append(view);
            const viewport = ownWorkspaceControl(dialog,createImageViewport(view,undefined,undefined,undefined,
                {...output,hiddenContextActions:["draw","select"]}));
            for (const group of ["selection","drawing"]) viewport.setToolGroupVisible(group,false);
            viewport.setImageRendering("pixelated");
            viewport.setDecoration("indicator",false);
            viewport.setDecoration("scale",true);
            let sequence = 0;

            // Mount a montage image and its divider overlay when the most recent reply is ready.
            async function show(frame) {
                const request = ++sequence;
                const state = await viewport.showImage({png:frame.PNG,sourceSize:frame.SourceSize,
                    name:frame.Title,file:frame.Title,token:String(request),indices:[1,1,1],calibration:frame.Calibration,colorbar:frame.Colorbar});
                if (state !== "ready" || request !== sequence) return;
                const svg = document.createElementNS("http://www.w3.org/2000/svg","svg");
                const path = document.createElementNS(svg.namespaceURI,"path");
                path.setAttribute("d",frame.Path);
                path.setAttribute("fill","none");
                path.setAttribute("stroke","white");
                path.setAttribute("stroke-width","1");
                path.setAttribute("vector-effect","non-scaling-stroke");
                svg.append(path);
                viewport.setLayer("tile-dividers",svg);
            }
            requestAnimationFrame(()=>{ if (dialog.open) show(payload); });
        }
    } else if (kind === "theme") {
        const {panes} = createWorkspaceDialogTabs(body,["General","Surfaces","Controls","Text & icons"]);

        for (const pane of panes.values()) pane.classList.add("menu-form");
        const general = panes.get("General");
        const theme = labeled(general,"Base theme",select(array(payload.Names),array(payload.IDs),payload.Selected));
        const native = labeled(general,"MATLAB appearance",
            select(["Use base theme","Dark","Light"],["","dark","light"],payload.Native));
        const colorValue = color=>Array.isArray(color)
            ? "#"+color.map(v=>Math.round(255*v).toString(16).padStart(2,"0")).join("") : "#000000";
        const colors = new Map();
        let syncing = false;

        for (const field of array(payload.Fields)) {
            const name = field.Name;
            const group = /^(Window|Surface|Raised|Header|Border)/.test(name) ? "Surfaces"
                : /Text|Icon/.test(name) ? "Text & icons" : "Controls";
            const input = node("input");
            input.value = colorValue(field.Value);
            labeled(panes.get(group),field.Label,input);
            const fieldLabel = input.parentElement;
            const trigger = mountWorkspaceColorPicker(input,fieldLabel,dialog);
            const row = node("div");
            row.className = "theme-role";
            fieldLabel.before(row);
            row.append(fieldLabel);
            const actions = node("div");
            actions.className = "theme-role-actions";
            const transparent = node("input");
            transparent.type = "checkbox";
            const label = node("label");
            label.append(transparent,"Transparent");
            const reset = node("button");
            reset.type = "button";
            reset.textContent = "Use preset";
            actions.append(label,reset);
            row.append(actions);
            colors.set(name,{input,trigger,transparent,reset});

            // Send the current draft values for live preview.
            function preview() {
                if (syncing) return;
                send("preview",{Name:name,Value:transparent.checked ? "transparent" :
                    input.value.slice(1).match(/../g).map(v=>parseInt(v,16)/255)});
            }
            input.addEventListener("input",preview);
            transparent.addEventListener("change",()=>{
                trigger.disabled = transparent.checked;
                preview();
            });
            reset.addEventListener("click",()=>send("preview",{Name:name,Reset:true}));
        }

        // Update dialog controls from the latest server response.
        function sync(data) {
            theme.value = data.Selected;
            native.value = String(data.Native ?? "");
            syncing = true;

            for (const field of array(data.Fields)) {
                const {input,trigger,transparent,reset} = colors.get(field.Name);
                transparent.checked = String(field.Value) === "transparent";
                trigger.disabled = transparent.checked;
                reset.disabled = !field.Overridden;
                const color = colorValue(field.Value);

                if (!transparent.checked && input.value !== color) {
                    input.value = color;
                    input.dispatchEvent(new Event("input"));
                }
            }
            syncing = false;
            dropdowns.get(theme).refresh();
            dropdowns.get(native).refresh();
        }
        const apply = accept("Apply",()=>true);
        theme.addEventListener("change",()=>{
            apply.disabled = true;
            send("theme",theme.value);
        });
        native.addEventListener("change",()=>send("preview",native.value
            ? {Name:"MATLABTheme",Value:native.value} : {Name:"MATLABTheme",Reset:true}));
        bus.addEventListener("theme",event=>{
            sync(event.Data);
            apply.disabled = false;
        });
        sync(payload);
    } else if (kind === "form") {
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
    } else if (kind === "filters" || kind === "image-export") {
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
    } else if (kind === "clustering") {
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
}

// Display and dismiss the progress overlay from MATLAB progress events.
function wireWorkspaceProgress(component) {
    let dialog;
    component.addEventListener("menuProgress",event=>{
        const data = event.Data;

        if (!data?.Title) {
            dialog?.close();
            dialog?.remove();
            dialog = undefined;
            return;
        }
        if (!dialog) {
            dialog = document.createElement("dialog");
            dialog.className = "oops-workspace-dialog workspace-menu-dialog menu-progress";
            dialog.innerHTML = '<main><h2></h2><section><p role="status"></p><progress max="1"></progress></section></main>';
            dialog.addEventListener("cancel",event=>event.preventDefault());
            document.body.append(dialog);
            dialog.showModal();
        }
        dialog.querySelector("h2").textContent = data.Title;
        dialog.querySelector("p").textContent = data.Message;
        const progress = dialog.querySelector("progress");

        if (typeof data.Fraction === "number") progress.value = data.Fraction;
        else progress.removeAttribute("value");
    });
}
