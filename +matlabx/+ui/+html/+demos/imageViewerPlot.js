/*
matlabx - MATLAB utilities for app building, image display, and analysis.
Copyright (C) 2026 William Dean

This program is free software; you can redistribute it and/or modify it
under the terms of the GNU General Public License as published by the Free
Software Foundation; either version 2 of the License, or (at your option)
any later version.

This program is distributed in the hope that it will be useful, but WITHOUT
ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
FOR A PARTICULAR PURPOSE. See the GNU General Public License for more
details.

You should have received a copy of the GNU General Public License along
with this program. If not, see <https://www.gnu.org/licenses/>.
*/

// Each plot type shares appearance settings across panes. Each instance
// keeps its own zoom, selection, and interaction state.
function setupViewerPlots(htmlComponent) {
    const foreground = "#262626";
    const clients = [];
    const titles = { histogram: "Image Histogram", polar: "Polar Histogram",
        scatter: "Scatter", violin: "Violin + Swarm" };
    let counts = [];

    const field = {
        text: (key, label, value, placeholder = "") => ({ key, label, value, placeholder, type: "text" }),
        number: (key, label, value, min, max, placeholder = "") =>
            ({ key, label, value, min, max, placeholder, type: "number" }),
        integer: (key, label, value, min, max) => ({ key, label, value, min, max, type: "number", step: 1 }),
        color: (key, label, value) => ({ key, label, value, type: "color" }),
        check: (key, label, value) => ({ key, label, value, type: "checkbox" }),
        choice: (key, label, value, options) => ({ key, label, value, options, type: "select" })
    };

    const common = [
        field.color("color", "Series color", "#5898e8"),
        field.color("background", "Pane background", "#ffffff"),
        field.color("axesBackground", "Axes background", "#ffffff"),
        field.number("opacity", "Opacity", 1, 0, 1),
        field.text("title", "Plot title", ""),
        field.number("titleSize", "Plot title size", 16, 8, 36),
        field.choice("toolbar", "Toolbar", "show", [["hover", "On hover"], ["show", "Always visible"], ["hide", "Hidden"]]),
        field.choice("toolbarPlacement", "Toolbar placement", "docked",
            [["docked", "Above plot"], ["overlay", "On plot"]]),
        field.check("hoverTips", "Show data tips", true),
        field.choice("drag", "Drag mode", "zoom", [["zoom", "Zoom"], ["pan", "Pan"]]),
        field.check("wheel", "Scroll to zoom", false)
    ];

    const modeFields = {
        histogram: [field.number("bargap", "Bar gap", 0, 0, 1),
            field.color("outline", "Bar outline color", "#264669"),
            field.number("outlineWidth", "Bar outline width", 0, 0, 8)],
        polar: [field.check("angleColors", "Color by angle", true),
            field.color("wedgeOutline", "Wedge outline color", "#262626"),
            field.number("wedgeOutlineWidth", "Wedge outline width", 1, 0, 8)],
        scatter: [field.number("markerSize", "Marker size", 7, 1, 30),
            field.choice("symbol", "Marker shape", "circle", [["circle", "Circle"], ["square", "Square"], ["diamond", "Diamond"], ["cross", "Cross"], ["x", "X"]]),
            field.color("markerOutline", "Marker outline color", "#262626"),
            field.number("markerOutlineWidth", "Marker outline width", 0, 0, 8)],
        violin: [field.check("violin", "Show violins", true), field.check("swarm", "Show swarm", true),
            field.number("bandwidth", "Density bandwidth multiplier", 1, 0.25, 4),
            field.color("violinOutline", "Violin outline color", "#262626"),
            field.number("violinOutlineWidth", "Violin outline width", 1, 0, 8),
            field.choice("pointPlacement", "Point placement", "jitter",
                [["jitter", "Jitter"], ["packed", "Pack to avoid overlap"], ["centered", "Centered"]]),
            field.number("pointSpread", "Horizontal spread", 0.16, 0, 0.45),
            field.number("markerSize", "Swarm marker size", 5, 1, 18),
            field.number("pointOpacity", "Swarm opacity", 0.8, 0, 1)]
    };

    const randomFields = {
        histogram: [field.integer("count", "Sample count", 800, 2, 20000),
            field.integer("bins", "Bins", 32, 4, 128),
            field.choice("distribution", "Distribution", "normal", [["normal", "Normal"], ["uniform", "Uniform"]])],
        polar: [field.integer("count", "Sample count", 600, 2, 20000),
            field.integer("bins", "Bins", 24, 4, 144),
            field.choice("distribution", "Distribution", "clustered", [["clustered", "Clustered"], ["uniform", "Uniform"]]),
            field.number("angle", "Peak orientation (°)", 40, 0, 180),
            field.number("spread", "Angular spread (°)", 25, 1, 90)],
        scatter: [field.integer("count", "Points per group", 120, 2, 5000),
            field.integer("groups", "Groups", 3, 1, 8),
            field.number("separation", "Group separation", 2, 0, 10),
            field.number("correlation", "Correlation", 0.65, -1, 1),
            field.number("spread", "Y spread", 1, 0.1, 10)],
        violin: [field.integer("count", "Samples per group", 60, 2, 240),
            field.integer("groups", "Groups", 3, 1, 8),
            field.number("separation", "Group separation", 0.8, 0, 10),
            field.number("spread", "Spread", 1, 0.1, 10),
            field.choice("distribution", "Distribution", "normal", [["normal", "Normal"], ["bimodal", "Bimodal"]])]
    };

    const polarAxisFields = [
        field.check("angleLabels", "Show angle labels", true),
        field.color("angleColor", "Angle label color", foreground),
        field.number("labelSize", "Angle label size", 12, 8, 36),
        field.color("circleFill", "Circle background", "#ffffff"),
        field.color("circleColor", "Circle outline color", "#262626"),
        field.number("circleWidth", "Circle outline width", 1.5, 0, 8),
        field.check("rings", "Show radial rings", false),
        field.check("spokes", "Show angle spokes", false),
        field.color("gridColor", "Grid color", "#c4c4c4"),
        field.number("gridWidth", "Grid width", 0.5, 0, 8)
    ];

    function axisFields(direction, title) {
        const sides = direction === "x" ? [["bottom", "Bottom"], ["top", "Top"]] : [["left", "Left"], ["right", "Right"]];
        return [
            field.text("title", "Axis title", title),
            field.number("titleSize", "Title size", 13, 8, 36),
            field.choice("type", "Scale", "linear", [["linear", "Linear"], ["log", "Log"]]),
            field.number("min", "Minimum", "", undefined, undefined, "Auto"),
            field.number("max", "Maximum", "", undefined, undefined, "Auto"),
            field.check("reverse", "Reverse direction", false),
            field.check("fixedrange", "Lock zoom and pan", false),
            field.check("visible", "Show axis", true),
            field.choice("side", "Axis side", sides[0][0], sides),
            field.check("mirror", "Mirror axis and ticks", false),
            field.check("showline", "Show axis line", true),
            field.color("linecolor", "Axis line color", foreground),
            field.number("linewidth", "Axis line width", 1, 0, 8),
            field.check("showticklabels", "Show tick labels", true),
            field.color("labelColor", "Label and title color", foreground),
            field.number("tickSize", "Tick label size", 12, 8, 36),
            field.number("tickangle", "Tick label angle", "", -180, 180, "Auto"),
            field.text("tickformat", "Number format", "", "e.g. .2f"),
            field.text("tickprefix", "Tick prefix", ""),
            field.text("ticksuffix", "Tick suffix", ""),
            field.number("dtick", "Tick interval", "", 0.000001, undefined, "Auto"),
            field.number("tick0", "Tick origin", "", undefined, undefined, "Auto"),
            field.choice("ticks", "Tick direction", "outside", [["", "None"], ["inside", "Inside"], ["outside", "Outside"]]),
            field.color("tickcolor", "Tick color", foreground),
            field.number("ticklen", "Tick length", 4, 0, 24),
            field.number("tickwidth", "Tick width", 1, 0, 8),
            field.check("showgrid", "Show grid", false),
            field.color("gridcolor", "Grid color", "#61646c"),
            field.number("gridwidth", "Grid width", 1, 0, 8),
            field.choice("griddash", "Grid line style", "solid", [["solid", "Solid"], ["dash", "Dashed"], ["dot", "Dotted"]]),
            field.check("minorGrid", "Show minor grid", false),
            field.check("zeroline", "Show zero line", false),
            field.color("zerolinecolor", "Zero line color", foreground),
            field.number("zerolinewidth", "Zero line width", 1, 0, 8)
        ];
    }

    function addAccordion(parent, title, expanded = false) {
        const details = document.createElement("details");
        const summary = document.createElement("summary");
        const body = document.createElement("div");
        details.open = expanded;
        summary.textContent = title;
        body.className = "style-fields";
        details.append(summary, body);
        parent.append(details);
        return body;
    }

    function addFields(parent, fields, mode, group, changed) {
        const editors = {};
        for (const item of fields) {
            const label = document.createElement("label");
            const input = document.createElement(item.type === "select" ? "select" : "input");
            const name = document.createElement("span");
            name.textContent = item.label;
            input.id = `${mode}-${group}-${item.key}`;

            if (item.type === "select") {
                for (const [value, text] of item.options) input.add(new Option(text, value));
            } else {
                input.type = item.type;
                if (item.type === "number") {
                    input.step = item.step ?? "any";
                    if (item.min !== undefined) input.min = item.min;
                    if (item.max !== undefined) input.max = item.max;
                }
                if (item.placeholder) input.placeholder = item.placeholder;
            }

            if (item.type === "checkbox") {
                input.checked = item.value;
                label.append(input, name);
            } else {
                input.value = item.value;
                label.append(name, input);
            }
            input.addEventListener(item.type === "color" ? "input" : "change", () => {
                input.setCustomValidity("");
                if (input.reportValidity()) changed(item.key);
            });
            parent.append(label);
            if (item.type === "select") createHTMLDropdown(input,item.label);
            editors[item.key] = input;
        }
        return editors;
    }

    function values(editors) {
        return Object.fromEntries(Object.entries(editors).map(([key, input]) => [
            key, input.type === "checkbox" ? input.checked :
                input.type === "number" ? Number.isFinite(input.valueAsNumber) ? input.valueAsNumber : undefined :
                    input.value
        ]));
    }

    function refreshMode(mode) {
        clients.filter(client => client.mode === mode).forEach(client => client.request());
    }

    function settingsPanel(mode, panel, titles) {
        const container = document.querySelector(`#${panel} .plot-controls`);
        const state = { axisRevision: { x: 0, y: 0 }, interactionRevision: 0, dataRevision: 0 };
        const style = addAccordion(container, "Plot Style", true);
        const styleFields = [...common, ...modeFields[mode]].flatMap(item => {
            if (mode === "polar" && ["drag", "wheel"].includes(item.key)) return [];
            if ((mode === "scatter" || mode === "violin") && item.key === "drag") {
                return { ...item, options: [...item.options, ["select", "Box select"], ["lasso", "Lasso select"]] };
            }
            if (item.key === "opacity" && mode === "polar") return { ...item, value: 0.75 };
            if (item.key === "opacity" && mode === "violin") return { ...item, value: 0.42 };
            return item;
        });
        state.style = addFields(style, styleFields, mode, "style", key => {
            if (key === "drag") state.interactionRevision++;
            refreshMode(mode);
        });

        const data = addAccordion(container, "Random Data");
        const dataEditors = addFields(data, randomFields[mode], mode, "data", () => {});
        const generate = document.createElement("button");
        generate.id = `${mode}-generate`;
        generate.textContent = "Generate data";
        generate.addEventListener("click", () => {
            if (!Object.values(dataEditors).every(input => input.reportValidity() && input.value !== "")) return;
            state.data = generatePlotData(mode, values(dataEditors));
            state.dataRevision++;
            clients.filter(client => client.mode === mode).forEach(client => client.clearSelection());
            refreshMode(mode);
        });
        data.append(generate);
        if (mode === "histogram") {
            const source = document.createElement("button");
            source.textContent = "Use selected image";
            source.addEventListener("click", () => {
                state.data = null;
                state.dataRevision++;
                refreshMode(mode);
            });
            data.append(source);
        } else {
            state.data = generatePlotData(mode, values(dataEditors));
        }

        if (mode === "polar") {
            const polar = addAccordion(container, "Polar Axes");
            state.polar = addFields(polar, polarAxisFields, mode, "polar", () => refreshMode(mode));
            return state;
        }

        for (const direction of ["x", "y"]) {
            const body = addAccordion(container, `${direction.toUpperCase()} Axis`);
            const fields = addFields(body, axisFields(direction, titles[direction]), mode, direction, key => {
                const axis = values(fields);
                fields.max.setCustomValidity(axis.min !== undefined && axis.max !== undefined && axis.min >= axis.max
                    ? "Maximum must be greater than minimum." : "");
                if (!fields.max.reportValidity()) return;
                if (["min", "max", "type", "reverse"].includes(key)) state.axisRevision[direction]++;
                refreshMode(mode);
            });
            const reset = document.createElement("button");
            reset.textContent = "Reset limits";
            reset.addEventListener("click", () => {
                fields.min.value = "";
                fields.max.value = "";
                fields.max.setCustomValidity("");
                state.axisRevision[direction]++;
                refreshMode(mode);
            });
            body.append(reset);
            state[direction] = fields;
        }
        return state;
    }

    const settings = {
        histogram: settingsPanel("histogram", "histogram-panel", { x: "Intensity", y: "Pixel count" }),
        polar: settingsPanel("polar", "polar-panel"),
        scatter: settingsPanel("scatter", "scatter-panel", { x: "X", y: "Y" }),
        violin: settingsPanel("violin", "violin-panel", { x: "Group", y: "Value" })
    };

    function axisLayout(axis, revision) {
        const { title, titleSize, labelColor, tickSize, min, max, reverse, mirror, minorGrid, ...layout } = axis;
        layout.title = { text: title, font: { size: titleSize, color: labelColor } };
        layout.tickfont = { size: tickSize, color: labelColor };
        layout.mirror = mirror ? "allticks" : false;
        layout.minor = { showgrid: minorGrid, gridcolor: layout.gridcolor, griddash: "dot" };
        layout.automargin = true;
        layout.uirevision = revision;
        if (layout.dtick !== undefined) layout.tickmode = "linear";

        // Plotly stores logarithmic range endpoints as base-10 exponents.
        const endpoint = value => layout.type === "log"
            ? value > 0 ? Math.log10(value) : null : value ?? null;
        const lower = endpoint(min);
        const upper = endpoint(max);
        if (lower !== null || upper !== null) {
            layout.range = reverse ? [upper, lower] : [lower, upper];
            layout.autorange = lower === null ? reverse ? "min reversed" : "min"
                : upper === null ? reverse ? "max reversed" : "max" : false;
        } else {
            layout.autorange = reverse ? "reversed" : true;
        }
        return layout;
    }

    // Supply data and chart-specific settings to the shared host.
    function createPlot(view, pane) {
        let mode = "";
        let selection;
        const supportsSelection = () => mode === "scatter" || mode === "violin";
        const host = createPlotHost(view,{
            onOutput: request => htmlComponent.sendEventToMATLAB("svgOutput",request),
            onOutputError: error => { view.querySelector(".plot-status").textContent = error.message; },
            onToolbarPlacement(value) {
                const placement = settings[mode].style.toolbarPlacement;
                placement.value = value;
                placement.dispatchEvent(new Event("change"));
            },
            onEvent(name,event) {
                if (!supportsSelection()) return;
                if (name === "selected") publishSelection(event?.points.map(point => point.customdata).filter(Number.isInteger));
                else if (name === "deselect") publishSelection(undefined);
            }
        });

        function publishSelection(indices) {
            selection = indices;
            htmlComponent.sendEventToMATLAB("plotSelection",{ pane, indices:indices?.map(index => index+1) || [] });
        }

        function buildPlot({ revision: hostRevision }) {
            const state = settings[mode];
            const style = values(state.style);
            // Resolve the title once for both native and polar plot layouts.
            const title = style.title || titles[mode];
            const dataRevision = `${hostRevision}:${state.dataRevision}`;
            const revision = direction => `${dataRevision}:${state.axisRevision[direction]}`;
            const histogram = state.data ?? counts;
            let traces;
            let specialLayout = {};
            switch (mode) {
                case "polar": {
                    const polar = polarPlot(state.data, { ...style, ...values(state.polar), title });
                    traces = polar.traces;
                    specialLayout = polar.layout;
                    break;
                }
                case "scatter":
                    traces = scatterTraces(state.data, style, selection);
                    break;
                case "violin":
                    traces = violinTraces(state.data, style, selection);
                    break;
                default:
                    traces = histogram.length ? [{
                        type: "bar", x: histogram.map((_, index) => (index + 0.5) / histogram.length), y: histogram,
                        opacity: style.opacity, marker: { color: style.color, line: { color: style.outline, width: style.outlineWidth } },
                        hovertemplate: "%{x:.3f}: %{y} counts<extra></extra>"
                    }] : [];
            }
            const xaxis = state.x ? axisLayout(values(state.x), revision("x")) : {};
            const yaxis = state.y ? axisLayout(values(state.y), revision("y")) : {};
            if (mode === "violin" && xaxis.type === "linear" && xaxis.tickmode !== "linear") {
                xaxis.tickmode = "array";
                xaxis.tickvals = state.data.map((_, i) => i + 1);
                xaxis.ticktext = state.data.map((_, i) => `Group ${i + 1}`);
            }
            return {
                traces,
                lockExportAspectRatio:mode === "polar",
                interactions:mode === "polar" ? [] : supportsSelection() ? ["zoom","pan","select","lasso"] : ["zoom","pan"],
                interactionRevision:state.interactionRevision,
                toolbar:style.toolbar,
                toolbarPlacement:style.toolbarPlacement,
                config:{ scrollZoom:style.wheel || false },
                layout:{
                    title:mode === "polar" ? { text:"" } : { text:title, font:{ size:style.titleSize } },
                    font:{ color:foreground, family:"Arial" },
                    paper_bgcolor:style.background, plot_bgcolor:style.axesBackground,
                    hovermode:style.hoverTips ? "closest" : false,
                    dragmode:style.drag || false,
                    uirevision:`${dataRevision}:${state.interactionRevision}`,
                    xaxis, yaxis, bargap:style.bargap || 0,
                    showlegend:supportsSelection(),
                    ...specialLayout
                }
            };
        }

        const client = {
            get mode() { return mode; },
            request:host.request,
            clearSelection() {
                if (selection?.length) publishSelection(undefined);
            },
            setMode(value) {
                if (mode === value) return;
                client.clearSelection();
                mode = value;
                host.setSource(value,value ? buildPlot : undefined);
            }
        };
        clients.push(client);
        return client;
    }

    return {
        createPlot,
        setHistogram(values) {
            counts = values;
            refreshMode("histogram");
        }
    };
}
