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
    const labeled = (parent,label,control,options)=>{
        const field = node("label",label);
        field.append(control);
        parent.append(field);

        if (control.tagName === "SELECT") dropdowns.set(control,ownWorkspaceControl(dialog,createHTMLDropdown(control,label,options)));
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
        mountOopsObjectGallery({body,footer,payload,node,button,labeled,select,send,bus,array,status,dialog,
            refreshSelect:control=>dropdowns.get(control).refresh()});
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
        mountOopsSettingsDialog({body,payload,node,select,labeled,dialog,intensityFit,array,number,accept});
    } else if (kind === "filters" || kind === "image-export") {
        mountOopsRecipeDialog({kind,body,footer,payload,node,select,labeled,button,array,number,accept,dropdowns,dialog});
    } else if (kind === "clustering") {
        mountOopsClusteringDialog({body,footer,payload,node,select,labeled,button,send,array,number,accept,bus,table,status});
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
