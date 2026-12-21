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

// Box-Muller transform for the demo distributions.
function normalSample() {
    return Math.sqrt(-2 * Math.log(1 - Math.random())) * Math.cos(2 * Math.PI * Math.random());
}

function generatePlotData(mode, options) {
    if (mode === "histogram") {
        const counts = Array(options.bins).fill(0);
        for (let i = 0; i < options.count; i++) {
            const value = options.distribution === "uniform" ? Math.random() :
                Math.max(0, Math.min(1, 0.5 + 0.16 * normalSample()));
            counts[Math.min(counts.length - 1, Math.floor(value * counts.length))]++;
        }
        return counts;
    }
    if (mode === "polar") {
        const counts = Array(options.bins).fill(0);
        for (let i = 0; i < options.count; i++) {
            const orientation = options.distribution === "uniform" ? 180 * Math.random() :
                options.angle + options.spread * normalSample();
            const first = ((orientation % 180) + 180) % 180;
            // Treat orientations as axial by counting both directions.
            for (const angle of [first, first + 180]) {
                counts[Math.min(counts.length - 1, Math.floor(angle / 360 * counts.length))]++;
            }
        }
        return counts;
    }
    return Array.from({ length: options.groups }, (_, group) => {
        const x = [];
        const y = [];
        const ids = [];
        for (let i = 0; i < options.count; i++) {
            const sample = normalSample();
            const noise = normalSample();
            x.push(group * options.separation + sample);
            const value = mode === "scatter"
                ? options.correlation * sample + Math.sqrt(1 - options.correlation ** 2) * noise
                : options.distribution === "bimodal" ? noise * 0.45 + (Math.random() < 0.5 ? -0.85 : 0.85) : noise;
            y.push(group * options.separation + value * options.spread);
            ids.push(group * options.count + i);
        }
        // Keep jitter fixed until regeneration so styling does not move points.
        const jitter = mode === "violin" ? y.map(() => 2 * Math.random() - 1) : [];
        return { x, y, ids, jitter };
    });
}

function groupColor(index, fallback) {
    return index === 0 ? fallback : `hsl(${(26 + (index - 1) * 137.508) % 360}, 64%, 48%)`;
}

function scatterTraces(groups, style, selection) {
    const selected = new Set(selection);
    return groups.map(({ x, y, ids }, index) => ({
        type: "scatter", mode: "markers", x, y, customdata: ids,
        name: `Group ${index + 1}`,
        opacity: style.opacity,
        marker: { color: groupColor(index, style.color), size: style.markerSize, symbol: style.symbol,
            line: { color: style.markerOutline, width: style.markerOutlineWidth } },
        selectedpoints: selected.size ? ids.flatMap((id, i) => selected.has(id) ? [i] : []) : undefined
    }));
}

function polarPlot(counts, style) {
    const step = 2 * Math.PI / counts.length;
    const point = (angle, radius) => [radius * Math.cos(angle), radius * Math.sin(angle)];
    // Color editors supply six-digit hex colors. Keep opacity on each
    // wedge's fill and outline so it survives ungrouping the SVG traces.
    const withOpacity = color => {
        const rgb = /^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})$/i.exec(color);
        return rgb ? `rgba(${rgb.slice(1).map(channel => parseInt(channel,16)).join(",")},${style.opacity})` : color;
    };
    const traces = counts.flatMap((radius, index) => {
        if (!radius) return [];
        const a = point(index * step, radius);
        const b = point((index + 1) * step, radius);
        const center = (index + 0.5) * step;
        const period = (center / Math.PI) % 1;
        const label = `${Math.round(index * 360 / counts.length)}–${Math.round((index + 1) * 360 / counts.length)}° · ${radius} counts`;
        return [{
            type: "scatter", mode: "lines", fill: "toself", hoveron: "fills",
            x: [0, a[0], b[0], 0], y: [0, a[1], b[1], 0],
            name: label, hovertemplate: `${label}<extra></extra>`,
            // Filled traces also supply a separate name label in Plotly.
            hoverlabel: { namelength: 0 },
            fillcolor: style.angleColors ? `hsla(${period * 360}, 72%, 49%, ${style.opacity})` : withOpacity(style.color),
            showlegend: false,
            line: { color: withOpacity(style.wedgeOutline), width: style.wedgeOutlineWidth }
        }];
    });

    const peak = Math.max(1, ...counts);
    const stepScale = 10 ** Math.floor(Math.log10(peak / 4));
    const spacing = [1, 2, 5, 10].find(value => value * stepScale >= peak / 4) * stepScale;
    const radius = Math.ceil(peak / spacing) * spacing;
    const bound = 1.18 * radius;
    const circle = (r, color, width, fillcolor = "transparent") => ({
        type: "circle", layer: "below", x0: -r, x1: r, y0: -r, y1: r,
        fillcolor, line: { color, width }
    });
    const shapes = [circle(radius, style.circleColor, style.circleWidth, style.circleFill)];
    if (style.rings) {
        for (let r = spacing; r < radius - spacing / 2; r += spacing) {
            shapes.push(circle(r, style.gridColor, style.gridWidth));
        }
    }
    if (style.spokes) {
        for (let i = 0; i < 6; i++) {
            const [x, y] = point(i * Math.PI / 6, radius);
            shapes.push({ type: "line", layer: "below", x0: -x, x1: x, y0: -y, y1: y,
                line: { color: style.gridColor, width: style.gridWidth } });
        }
    }
    // Place the inward edge or corner of the label a fixed CSS-pixel gap
    // beyond the outline. Plotly reuses that gap when it lays out exports.
    const labelGap = 5 + style.circleWidth/2;
    const annotations = style.angleLabels ? Array.from({ length: 12 }, (_, i) => {
        const angle = i * Math.PI / 6;
        const [dx,dy] = point(angle,1);
        return {
            x:dx*radius, y:dy*radius, xshift:dx*labelGap, yshift:dy*labelGap,
            xanchor:i % 6 === 3 ? "center" : dx > 0 ? "left" : "right",
            yanchor:i % 6 === 0 ? "middle" : dy > 0 ? "bottom" : "top",
            borderpad:0, text:`${i * 30}°`, showarrow:false,
            font:{ color:style.angleColor, size:style.labelSize }
        };
    }) : [];
    // Reserve room for labels at small sizes even though the plot axes are hidden.
    const side = style.angleLabels ? Math.ceil(2.5*style.labelSize + labelGap) : 12;
    const bottom = style.angleLabels ? Math.ceil(1.25*style.labelSize + labelGap) : 12;
    // Anchor the title to the circle so unused pane height stays outside the artwork.
    // Leave clearance for the top angle label when it is visible.
    const titleOffset = (style.angleLabels ? bottom : style.circleWidth/2) + 8;
    annotations.push({
        x:0, y:radius, yshift:titleOffset, xanchor:"center", yanchor:"bottom",
        borderpad:0, text:style.title, showarrow:false, font:{ size:style.titleSize }
    });
    // Reserve space for the title and angle label when the circle fills the pane vertically.
    const top = Math.ceil(titleOffset + 1.25*style.titleSize + 2);
    return { traces, layout: {
        shapes, annotations, showlegend: false,
        xaxis: { visible: false, fixedrange: true, range: [-bound, bound], constrain: "domain" },
        yaxis: { visible: false, fixedrange: true, range: [-bound, bound], scaleanchor: "x", scaleratio: 1, constrain: "domain" },
        margin: { l:side, r:side, t:top, b:bottom }
    } };
}

function violinTraces(groups, style, selection) {
    const selected = new Set(selection);
    const allY = groups.flatMap(group => group.y);
    const ySpan = Math.max(...allY) - Math.min(...allY) || 1;
    return groups.flatMap(({ y, ids, jitter }, index) => {
        const traces = [];
        const center = index + 1;
        const name = `Group ${center}`;
        const color = groupColor(index, style.color);
        if (style.violin) {
            // Gaussian KDE, drawn as a closed polygon with a consistent maximum width.
            const mean = y.reduce((sum, value) => sum + value, 0) / y.length;
            const sd = Math.sqrt(y.reduce((sum, value) => sum + (value - mean) ** 2, 0) / y.length);
            const bandwidth = Math.max(0.01, 1.06 * sd * y.length ** (-0.2) * style.bandwidth);
            const start = Math.min(...y) - 2 * bandwidth;
            const end = Math.max(...y) + 2 * bandwidth;
            const heights = Array.from({ length: 65 }, (_, j) => start + (end - start) * j / 64);
            const density = heights.map(height => y.reduce((sum, value) =>
                sum + Math.exp(-0.5 * ((height - value) / bandwidth) ** 2), 0));
            const peak = Math.max(...density);
            const widths = density.map(value => 0.38 * value / peak);
            traces.push({
                type: "scatter", mode: "lines", fill: "toself", hoverinfo: "skip",
                x: [...widths.map(w => center - w), ...widths.map(w => center + w).reverse()],
                y: [...heights, ...heights.slice().reverse()],
                name, legendgroup: name, showlegend: !style.swarm, fillcolor: color, opacity: style.opacity,
                line: { color: style.violinOutline, width: style.violinOutlineWidth }
            });
        }
        if (style.swarm) {
            const offsets = style.pointPlacement === "packed" ? packedOffsets(y, ySpan, style)
                : jitter.map(value => style.pointPlacement === "jitter" ? value * style.pointSpread : 0);
            traces.push({
                type: "scatter", mode: "markers", name, legendgroup: name, customdata: ids,
                x: offsets.map(offset => center + offset), y,
                marker: { color, size: style.markerSize, opacity: style.pointOpacity },
                selectedpoints: selected.size ? ids.flatMap((id, i) => selected.has(id) ? [i] : []) : undefined
            });
        }
        return traces;
    });
}

function packedOffsets(y, ySpan, style) {
    // Move nearby values sideways to avoid overlap without changing their y values.
    const packed = [];
    const offsets = Array(y.length).fill(0);
    const verticalStep = ySpan * style.markerSize / 380;
    const horizontalStep = style.markerSize / 145;
    for (const point of y.map((value, i) => ({ value, i })).sort((a, b) => a.value - b.value)) {
        const near = packed.filter(other => point.value - other.value < verticalStep);
        for (let lane = 0; lane * horizontalStep <= style.pointSpread; lane++) {
            const candidates = lane === 0 ? [0] : [lane * horizontalStep, -lane * horizontalStep];
            const fit = candidates.find(offset => near.every(other =>
                ((offset - other.offset) / horizontalStep) ** 2 +
                ((point.value - other.value) / verticalStep) ** 2 >= 1));
            if (fit !== undefined) {
                offsets[point.i] = fit;
                break;
            }
        }
        packed.push({ value: point.value, offset: offsets[point.i] });
    }
    return offsets;
}
