/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Build plot and overlay controls from the settings domains published by MATLAB.
function createWorkspaceSettings(roots,send) {
    // Allowed dropdown choices keyed by the MATLAB settings property name.
    const options = {
        ColorMode: ["Group","Label","Magnitude"],
        GroupsIncluded: ["All","Current","Selected"],
        LabelsIncluded: ["All","Current","Selected"],
        DataTipDetail: ["Compact","Verbose"],
        MarkerMode: ["single","multi","auto"],
        MarkerFaceColorMode: ["Auto","Custom"],
        MarkerEdgeColorMode: ["Auto","Custom"],
        HullType: ["concave","convex"],
        CentralStatistic: ["mean","median"],
        ErrorStatistic: ["std","sem","iqr"],
        DataSource: ["Group","Image"],
        BinCount: [12,24,48,96],
        WedgeFaceColorMode: ["flat","interp","custom"],
        WedgeEdgeColorMode: ["flat","interp","custom"],
        Source: ["Order","Intensity","Order and Intensity","Auxiliary","Auxiliary + order"],
        Interpolation: ["linear","nearest","cubic"],
        TickDirection: ["in","out","both","none"],
        FontUnits: ["points","pixels"],
        BoxType: ["Boundary","Box"],
        LegendVisible: ["default","on","off"]
    };
    const axes = ["BackgroundColor","AxesColor","ForegroundColor","FontName","FontSize","FontUnits",
        "TitleVisible","TitleFontSize","LabelFontSize","GridVisible","BoxVisible",
        "AxisLineWidth","TickDirection","XLimits","YLimits","RightYLimits","XTickInterval","YTickInterval",
        "RightYTickInterval","LeftYColor","RightYColor","LegendVisible"];
    const orientationLabels = {LineAlpha:"Line opacity",LineScale:"Length scale",
        ScaleDownFactor:"Pixel spacing",ObjectMask:"Object pixels only"};
    const angular = ["AzimuthMean","MidlineRelativeAzimuthMean","NormalRelativeAzimuthMean","MidlineOrientationMean"];
    const data = ["XVariable","YVariable","GroupingType","ColorMode","GroupsIncluded","LabelsIncluded",
        "DataSource","Variable","BinCount","Source","IncludeAuxiliary","AlongStep","CrossStep",
        "Width","Interpolation","Smoothing","Normalize"];
    const dataSetting = name => data.includes(name);

    // Property groups used to build the collapsible plot controls for each settings domain.
    const plotSections = {
        ScatterPlot: [
            ["Data",dataSetting],["Points",/^(Marker|DataTip)/],["Hulls",/^Hull/]
        ],
        SwarmPlot: [
            ["Data",dataSetting],["Points",/^(Marker|DataTip|PointsVisible|XJitter)/],
            ["Violins",/^Violin/],["Error bars",/^(Error|CentralStat)/]
        ],
        PolarHistogram: [
            ["Data",dataSetting],["Wedges",/^Wedge/],["Circle and grid",/^(Circle|Gridlines|LabelsColor|BackgroundColor)/]
        ],
        ObjectIntensityProfile: [
            ["Pixel fits",/^(ShowPixels|PixelLines)/],["Mean fit",/^FitLine/],
            ["Peak markers",/^(ShowPeaks|AzimuthLines)/],["Annotations",/^(ShowAnnotations|Annotations)/],
            ["Plot colors",/^(BackgroundColor|ForegroundColor)$/]
        ],
        ObjectMidlineScan: [
            ["Sampling",dataSetting],["Order line",/^Order/],["Intensity line",/^Intensity/]
        ]
    };

    // Mounted controls indexed by settings domain and property name.
    const fields = new Map();
    let values = {}, variables = [];

    // Convert a MATLAB property name to a readable control label.
    function label(name) {
        if (name === "LabelFontSize") return "Axis label font size";

        if (name === "BoxType") return "Shape";

        if (name === "WedgeFaceAlpha") return "Wedge opacity";

        if (Object.hasOwn(orientationLabels,name)) return orientationLabels[name];

        // Property name split into words for its default display caption.
        const words = name.replace(/([A-Z])([A-Z][a-z])/g,"$1 $2").replace(/([a-z])([A-Z])/g,"$1 $2");
        return words.split(" ").map((word,i)=>i === 0 || word.length === 1 ? word : word.toLowerCase()).join(" ");
    }

    // Create an expandable settings section in the target sidebar.
    function section(parent,title,expanded=true) {
        const panel = document.createElement("details");
        panel.open = expanded;
        const heading = document.createElement("summary");
        heading.textContent = title;
        const controls = document.createElement("div");
        controls.className = "display-fields";
        panel.append(heading,controls);
        parent.append(panel);
        return controls;
    }

    // Resolve the available entries for a categorical property.
    function choices(domain,name) {
        if (name === "XVariable" || name === "YVariable") return variables;

        if (name === "Variable") return variables.filter(item=>angular.includes(item.ID));
        let list = options[name];

        if (domain === "ObjectSelection" && name === "ColorMode") list = ["Label","Custom"];

        if (domain === "AzimuthDisplay" && name === "ColorMode") list = ["Direction","Magnitude","Mono"];

        if (name === "GroupingType") list = domain === "SwarmPlot" ? ["Group","Label","Both"] : ["Group","Label"];

        if (!list && name.endsWith("ColorMode")) list = ["auto","Custom"];

        if (name.endsWith("Style")) list = ["-","--",":","-."];
        return list?.map(value=>({ID:value,Name:String(value)}));
    }

    // Convert normalized RGB values into a CSS color.
    function hex(color) {
        return "#"+color.map(v=>Math.round(v*255).toString(16).padStart(2,"0")).join("");
    }

    // Build the toggle used to switch between a manual value and automatic behavior.
    function autoButton(labelText,action) {
        const button = document.createElement("button");
        button.type = "button";
        button.className = "settings-auto";
        button.textContent = "Auto";
        button.setAttribute("aria-label","Automatic "+labelText.toLowerCase());
        button.addEventListener("click",action);
        return button;
    }

    // Build a paired limit field or interval control with its Auto toggle.
    function axisField(parent,domain,name) {
        const axis = label(name);

        // Whether the setting needs a pair of minimum and maximum inputs. Tick intervals use one input.
        const limits = name.endsWith("Limits");
        const id = "setting-"+domain+"-"+name;
        const caption = document.createElement("label");
        caption.htmlFor = id;
        caption.textContent = axis;
        const row = document.createElement("div");
        row.className = "settings-input";
        const inputs = Array.from({length:limits ? 2 : 1},(_,index)=>{
            const input = document.createElement("input");
            input.type = "text";
            input.inputMode = "decimal";
            input.id = index ? id+"-max" : id;
            const part = limits ? (index ? "Maximum" : "Minimum") : "";
            input.placeholder = part || "Interval";
            input.setAttribute("aria-label",axis+(part ? " "+part.toLowerCase() : ""));
            return input;
        });

        // Last manual value retained while Auto is enabled.
        let manual;

        // Whether an input is being edited before a valid manual value is ready to save.
        let drafting = false;
        const auto = autoButton(axis,()=>{
            if (auto.getAttribute("aria-pressed") === "false") {
                commit([]);
            } else if (manual !== undefined) {
                commit(manual);
            } else {
                drafting = true;
                auto.setAttribute("aria-pressed","false");
                inputs[0].focus();
            }
        });
        row.append(...inputs,auto);
        parent.append(caption,row);

        // Display the currently committed axis value and enable its manual controls when needed.
        function paint() {
            // Last committed setting from MATLAB. An empty array represents automatic sizing.
            const saved = values[domain][name];
            const automatic = Array.isArray(saved) && saved.length === 0;

            if (!automatic) manual = saved;
            auto.setAttribute("aria-pressed",String(automatic && !drafting));

            if (drafting) return;
            inputs.forEach((input,index)=>{
                input.value = automatic ? "" : limits ? saved[index] : saved;
                input.setCustomValidity("");
            });
        }

        // Package edited control values for the corresponding MATLAB setting.
        function commit(next) {
            drafting = false;
            values[domain][name] = next;
            paint();
            send("setting",{domain,property:name,value:next});
        }
        for (const input of inputs) {
            input.addEventListener("input",()=>{
                drafting = true;
                auto.setAttribute("aria-pressed","false");
                inputs.forEach(field=>field.setCustomValidity(""));
            });
            input.addEventListener("change",()=>{
                const text = inputs.map(field=>field.value.trim());

                if (text.every(value=>!value)) { commit([]); return; }
                if (text.some(value=>!value)) return;

                // Parsed editfield values, validated before sending the manual setting.
                const numbers = text.map(Number);

                if (!numbers.every(Number.isFinite) || (limits ? numbers[0] >= numbers[1] : numbers[0] <= 0)) {
                    input.setCustomValidity(limits ? "Enter a minimum smaller than the maximum." : "Enter a positive interval.");
                    input.reportValidity();
                    return;
                }
                commit(limits ? numbers : numbers[0]);
            });
        }
        fields.set(domain+"."+name,paint);
        paint();
    }

    // Choose a control type and connect it to a single settings property.
    function field(parent,domain,name) {
        const value = values[domain][name];
        const labelText = domain === "ObjectSelection" && name === "ColorMode" ? "Color by" : label(name);
        const items = choices(domain,name);
        const color = name.endsWith("Color");
        const optional = domain.endsWith("Axes") && color;
        const boundaryBaseColor = domain === "ObjectSelection" && name === "Color";
        const orientationColor = domain === "AzimuthDisplay" && name === "Color";
        const mode = color && !boundaryBaseColor && !orientationColor && Object.hasOwn(values[domain],name+"Mode") ? name+"Mode" : "";
        const automaticModes = mode ? choices(domain,mode).filter(item=>String(item.ID).toLowerCase() !== "custom") : [];
        const customMode = mode && choices(domain,mode).find(item=>String(item.ID).toLowerCase() === "custom")?.ID;
        let lastAutomatic = automaticModes[0]?.ID;
        let lastColor;
        const input = document.createElement(items ? "select" : "input");
        input.id = "setting-"+domain+"-"+name;
        const caption = document.createElement("label");
        caption.htmlFor = input.id;
        caption.textContent = labelText;
        const checkbox = typeof value === "boolean";

        if (!items) {
            input.type = color ? "hidden" : checkbox ? "checkbox" : "text";

            if (typeof value === "number") input.inputMode = "decimal";
        }
        const reset = optional || mode ? autoButton(labelText,()=>{
            if (mode) {
                const next = reset.getAttribute("aria-pressed") === "true" ? customMode : lastAutomatic;
                commit(next,mode);
            } else if (reset.getAttribute("aria-pressed") === "true") {
                commit(lastColor || defaultAxisColor());
            } else {
                commit([]);
            }
        }) : null;

        // Resolve the displayed color while the axis uses its automatic setting.
        function defaultAxisColor() {
            const plot = values[domain.slice(0,-4)];

            if (name.endsWith("BackgroundColor") || name === "AxesColor") {
                return plot?.BackgroundColor || [1,1,1];
            }
            if ((name === "LeftYColor" || name === "RightYColor") && values[domain].ForegroundColor?.length) {
                return values[domain].ForegroundColor;
            }
            return plot?.ForegroundColor || plot?.LabelsColor || [0,0,0];
        }
        let automaticSelect, automaticDropdown, automaticContainer;

        if (checkbox) {
            caption.className = "overlay-check";
            caption.prepend(input);
            parent.append(caption);
        } else {
            const controls = document.createElement("div");
            controls.className = "settings-input";
            controls.append(input);

            if (reset) controls.append(reset);
            parent.append(caption,controls);

            if (automaticModes.length > 1) {
                // Polar wedges support both flat and interpolated automatic colors.
                automaticSelect = document.createElement("select");
                automaticSelect.append(...automaticModes.map(item=>new Option(item.Name,item.ID)));
                automaticContainer = document.createElement("div");
                automaticContainer.append(automaticSelect);
                parent.append(automaticContainer);
                automaticDropdown = createHTMLDropdown(automaticSelect,labelText+" mapping");
                automaticSelect.addEventListener("change",()=>commit(automaticSelect.value,mode));
            }
        }
        let dropdown, colorTrigger;
        let painting = false;
        let previousOptions;

        if (items) dropdown = createHTMLDropdown(input,labelText);

        if (color) {
            input.value = "#000000";
            colorTrigger = mountWorkspaceColorPicker(input,caption);
        }
        const paint = () => {
            const current = values[domain][name];

            if (items) {
                const list = choices(domain,name);
                const entries = list.some(item=>String(item.ID) === String(current)) ? list :
                    [...list,{ID:current,Name:String(current)}];
                const key = JSON.stringify(entries);

                if (key !== previousOptions) {
                    previousOptions = key;
                    input.replaceChildren(...entries.map(item=>new Option(item.Name,item.ID)));
                }
            }
            if (color) {
                if (optional && current?.length === 3) lastColor = current;
                const next = current?.length === 3 ? hex(current) :
                    optional ? hex(defaultAxisColor()) : "#000000";
                if (next !== input.value) {
                    painting = true;
                    input.value = next;
                    input.dispatchEvent(new Event("input"));
                    painting = false;
                }
                if (boundaryBaseColor) colorTrigger.disabled = values[domain].ColorMode === "Label";

                if (orientationColor) colorTrigger.disabled = values[domain].ColorMode !== "Mono";

                if (reset) {
                    const automatic = mode ? String(values[domain][mode]).toLowerCase() !== "custom" : !current?.length;
                    reset.setAttribute("aria-pressed",String(automatic));

                    if (mode) {
                        if (automatic) lastAutomatic = values[domain][mode];
                        colorTrigger.disabled = automatic;

                        if (automaticSelect) {
                            automaticContainer.hidden = !automatic;
                            automaticSelect.value = lastAutomatic;
                            automaticDropdown.refresh();
                        }
                    }
                }
            } else if (checkbox) input.checked = Boolean(current);
            else input.value = Array.isArray(current) ? current.join(", ") : current;
            dropdown?.refresh();
        };

        // Package edited control values for the corresponding MATLAB setting.
        function commit(next,property=name) {
            values[domain][property] = next;
            paint();

            if (domain === "AzimuthDisplay" && property === "ColorMode") fields.get(domain+".Color")?.();
            send("setting",{domain,property,value:next});
        }
        input.addEventListener(color ? "input" : "change",() => {
            if (painting) return;
            let next = input.value;

            if (items && typeof value === "number") next = Number(next);
            else if (color) next = [1,3,5].map(i=>parseInt(next.slice(i,i+2),16)/255);
            else if (input.type === "checkbox") next = input.checked;
            else if (typeof value === "number") {
                next = Number(next);

                if (!Number.isFinite(next)) { paint(); return; }
            }
            input.setCustomValidity("");
            commit(next);
        });
        input.addEventListener("input",()=>input.setCustomValidity(""));
        fields.set(domain+"."+name,paint);
        paint();
    }

    // Refresh the fields and available measurement choices from MATLAB.
    function update(settings,items) {
        if (!Object.keys(settings).length) return;
        variables = items;
        values = structuredClone(settings);

        // Keep existing pickers and their document-level popovers across project changes.
        if (fields.size) {
            for (const refresh of fields.values()) refresh();
            return;
        }
        for (const root of roots) {
            const domain = root.dataset.settingsDomain;

            if (domain === "ObjectSelection") {
                const groups = [
                    ["Outline",["BoxType","ColorMode","Color","LineWidth"]],
                    ["Selected",["SelectedColor","SelectedLineWidth"]],
                    ["Hover",["HoverColor","HoverLineWidth"]]
                ];

                for (const [title,names] of groups) {
                    const pane = section(root,title);

                    for (const name of names) field(pane,domain,name);
                }
                continue;
            }
            if (domain === "AzimuthDisplay") {
                const pane = section(root,"Line appearance");

                for (const name of ["ObjectMask","ScaleDownFactor","LineScale","LineWidth","LineAlpha","ColorMode","Color"]) {
                    field(pane,domain,name);
                }
                continue;
            }
            const remaining = [...data,...Object.keys(values[domain]).filter(name=>!data.includes(name))]
                .filter(name=>Object.hasOwn(values[domain],name) &&
                    !(name.endsWith("ColorMode") && Object.hasOwn(values[domain],name.replace(/Mode$/,""))));
            for (const [title,match] of plotSections[domain]) {
                const names = remaining.filter(name=>match instanceof RegExp ? match.test(name) : match(name));

                if (!names.length) continue;
                const pane = section(root,title,!root.childElementCount);

                for (const name of names) {
                    field(pane,domain,name);
                    remaining.splice(remaining.indexOf(name),1);
                }
            }
            if (remaining.length) {
                const pane = section(root,"Plot appearance",false);

                for (const name of remaining) field(pane,domain,name);
            }
            const style = domain+"Axes";
            const axisNames = axes.filter(name=>Object.hasOwn(values[style],name) &&
                // Polar axes are hidden and own their range and aspect ratio.
                (domain !== "PolarHistogram" || ["BackgroundColor","ForegroundColor","FontName","FontSize",
                    "FontUnits","TitleVisible","TitleFontSize","LabelFontSize"].includes(name)));
            const rangeField = name => /Limits$|TickInterval$/.test(name);
            const grid = section(root,"Axes appearance",false);

            for (const name of axisNames.filter(name=>!rangeField(name))) field(grid,style,name);
            const ranges = axisNames.filter(rangeField);

            if (ranges.length) {
                const pane = section(root,"Axis limits and ticks",false);

                for (const name of ranges) axisField(pane,style,name);
            }
        }
    }

    // Apply the settings returned by MATLAB after a successful or rejected edit.
    function result(domain,next) {
        values[domain] = structuredClone(next);

        for (const name of Object.keys(next)) fields.get(domain+"."+name)?.();
    }

    return {update,result};
}
