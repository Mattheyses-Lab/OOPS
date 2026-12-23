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


// Draw and hit-test in image coordinates. SVG keeps the geometry aligned on zoom.
function createImageOverlays(svg, viewport, getPicture, panActive, onBoundaryStateChange, signal) {
    const namespace = "http://www.w3.org/2000/svg";
    const listen = (name,handler) => viewport.addEventListener(name,handler,{ signal });
    const documents = new Map();
    let items = [];
    // The app owns these polygons. Their state is scoped to the current image.
    let boundaries = new Map();
    let boundariesVisible = true;
    const boundaryGroup = element("g",{});
    const drawingGroup = element("g",{});
    svg.append(boundaryGroup,drawingGroup);
    let paintedSelection = new Set();
    let paintedActive;
    let paintedHover;
    let reportedBoundaryState = "";
    let key;
    let mode = "select";
    let active;
    let hovered;
    const selected = new Set();
    let gesture;
    let polygon = [];
    let hoverPoint;
    let style = { stroke: "#ffff00", width: 1, fill: 0, handleSize: 6,
        handleShape: "square", handleColor: "#ffffff", handleBorder: "#000000",
        activateOnSelection: false, useHoverStyle: false, selected: { stroke: "#00ffff", width: 1, fill: 0 },
        hover: { stroke: "#41efff", width: 2, fill: 0.2 } };

    function position(event, clamp = false) {
        const r = getPicture().getBoundingClientRect(), box = svg.viewBox.baseVal;
        if (getPicture().hidden || !r.width || !r.height) return;
        let x = (event.clientX-r.left)*box.width/r.width;
        let y = (event.clientY-r.top)*box.height/r.height;
        if (!clamp && (x < 0 || y < 0 || x > box.width || y > box.height)) return;
        x = Math.max(0,Math.min(x,box.width));
        y = Math.max(0,Math.min(y,box.height));
        return [x,y];
    }

    function element(tag, attributes) {
        const node = document.createElementNS(namespace,tag);
        for (const [name,value] of Object.entries(attributes)) node.setAttribute(name,value);
        return node;
    }

    function shape(item) {
        const [a,b] = item.points;
        if (item.type === "point") {
            const scale = getPicture().getBoundingClientRect().width / (svg.viewBox.baseVal.width || 1);
            const [x,y] = a;
            const r = 6/(scale || 1);
            return element("path",{ d:`M${x-r} ${y}h${2*r}M${x} ${y-r}v${2*r}` });
        }
        if (item.type === "circle") return element("circle",{ cx:a[0], cy:a[1], r:Math.hypot(b[0]-a[0],b[1]-a[1]) });
        if (item.type === "line") return element("line",{ x1:a[0], y1:a[1], x2:b[0], y2:b[1] });
        if (item.type === "rect" || item.type === "square") {
            return element("rect",{ x:Math.min(a[0],b[0]), y:Math.min(a[1],b[1]),
                width:Math.abs(a[0]-b[0]), height:Math.abs(a[1]-b[1]) });
        }
        return element(item.type === "polyline" ? "polyline" : "polygon",
            { points:item.points.map(point => point.join(",")).join(" ") });
    }

    function drawShape(item, preview = false, dashed = false, index) {
        const appearance = !preview && style.useHoverStyle && item === hovered ? style.hover
            : selected.has(item) ? style.selected : style;
        const open = ["line","polyline","point"].includes(item.type);
        const attrs = { "vector-effect":"non-scaling-stroke",
            stroke: preview ? "#fff" : appearance.stroke,
            "stroke-width":appearance.width,
            fill: open ? "none" : appearance.stroke, "fill-opacity":appearance.fill };
        const node = shape(item);
        for (const [name,value] of Object.entries(attrs)) node.setAttribute(name,value);
        if (!preview) {
            node.dataset.overlay = index;
            node.setAttribute("pointer-events","all");
        } else {
            node.dataset.roiPreview = "";
            if (dashed) node.setAttribute("stroke-dasharray","5 3");
        }
        drawingGroup.append(node);

        // Provide a generous hit region even when the visible outline is thin.
        if (!preview && ["line","point"].includes(item.type)) {
            const hit = shape(item);
            hit.dataset.overlay = index;
            hit.setAttribute("vector-effect","non-scaling-stroke");
            hit.setAttribute("stroke","transparent");
            hit.setAttribute("stroke-width",Math.max(8,appearance.width));
            hit.setAttribute("pointer-events","stroke");
            drawingGroup.append(hit);
        }
    }

    function extent(points) {
        const [a,b] = points;
        return [Math.min(a[0],b[0]),Math.min(a[1],b[1]),Math.max(a[0],b[0]),Math.max(a[1],b[1])];
    }

    function handles(item) {
        const [a,b] = item.points;
        if (["rect","square"].includes(item.type)) {
            const [left,top,right,bottom] = extent(item.points);
            const x = (left+right)/2, y = (top+bottom)/2;
            return [[left,top],[x,top],[right,top],[right,y],[right,bottom],[x,bottom],[left,bottom],[left,y]];
        }
        if (item.type === "circle") {
            const [x,y] = a;
            const r = Math.hypot(b[0]-x,b[1]-y);
            return [[x,y-r],[x+r,y],[x,y+r],[x-r,y]];
        }
        if (item.type === "line") return [a,b,a.map((value,i) => (value+b[i])/2)];
        return item.points;
    }

    function handleCursor(item,index) {
        if (["rect","square"].includes(item.type)) {
            return ["nwse-resize","ns-resize","nesw-resize","ew-resize",
                "nwse-resize","ns-resize","nesw-resize","ew-resize"][index];
        }
        if (item.type === "circle") return index % 2 ? "ew-resize" : "ns-resize";
        if (item.type === "line" && index !== 2) {
            const [a,b] = item.points;
            const angle = Math.round(Math.atan2(b[1]-a[1],b[0]-a[0])/(Math.PI/4));
            return ["ew-resize","nwse-resize","ns-resize","nesw-resize"][(angle+4)%4];
        }
        return "move";
    }

    function drawHandles(item, draft = false) {
        const scale = getPicture().getBoundingClientRect().width / (svg.viewBox.baseVal.width || 1);
        const radius = style.handleSize / (2 * (scale || 1));
        for (const [index,[x,y]] of handles(item).entries()) {
            const node = style.handleShape === "square"
                ? element("rect",{ x:x-radius,y:y-radius,width:2*radius,height:2*radius })
                : style.handleShape === "diamond"
                    ? element("polygon",{ points:`${x},${y-radius} ${x+radius},${y} ${x},${y+radius} ${x-radius},${y}` })
                    : element("circle",{ cx:x,cy:y,r:radius });
            if (draft) {
                node.dataset.draftHandle = index;
            } else {
                node.dataset.overlay = items.indexOf(item);
                node.dataset.handle = index;
                node.style.cursor = handleCursor(item,index);
            }
            node.setAttribute("vector-effect","non-scaling-stroke");
            node.setAttribute("fill",style.handleColor);
            node.setAttribute("stroke",style.handleBorder);
            node.setAttribute("stroke-width","1");
            node.setAttribute("pointer-events",draft ? "none" : "all");
            drawingGroup.append(node);
        }
    }

    // Boundary nodes stay mounted during image refreshes and drawing gestures.
    function renderDrawing() {
        drawingGroup.replaceChildren();
        items.forEach((item,index) => drawShape(item,false,false,index));
        if (active && active.type !== "boundary") drawHandles(active);
        if (hovered && hovered !== active && hovered.type !== "boundary") drawHandles(hovered);
        if (polygon.length) {
            drawShape({ type:"polyline", points:[...polygon,hoverPoint || polygon.at(-1)] },true);
            drawHandles({ type:"polygon", points:polygon },true);
        }
        if (gesture?.kind === "draw") drawShape({ type:gesture.type, points:[gesture.start,gesture.current] },true);
        if (gesture?.kind === "area") {
            const points = gesture.type === "marquee" ? [gesture.start,gesture.current] : gesture.points;
            drawShape({ type:gesture.type === "marquee" ? "rect" : "polyline", points },true,true);
        }
    }

    function paintBoundary(item) {
        if (!item || item.type !== "boundary") return;
        const override = style.useHoverStyle && item === hovered ? style.hover
            : selected.has(item) ? style.selected : null;
        const appearance = override ?? style;
        // App colors affect the base outline. Hover and selection own their full style.
        const stroke = override ? override.stroke : item.stroke ?? style.stroke;
        const width = Number(appearance.width) + (item === active ? 1 : 0);
        const paint = [stroke,width,appearance.stroke,appearance.fill];
        if (item.paint && paint.every((value,index) => value === item.paint[index])) return;
        item.node.setAttribute("stroke",stroke);
        item.node.setAttribute("stroke-width",width);
        item.node.setAttribute("fill",appearance.stroke);
        item.node.setAttribute("fill-opacity",appearance.fill);
        item.paint = paint;
    }

    function syncBoundaryAppearance() {
        // Only the old and new active, hovered, and changed selected paths need paint.
        const next = new Set([...selected].filter(item => item.type === "boundary"));
        const changed = new Set();
        if (active !== paintedActive) { changed.add(paintedActive); changed.add(active); }
        if (hovered !== paintedHover) { changed.add(paintedHover); changed.add(hovered); }
        for (const item of next) if (!paintedSelection.has(item)) changed.add(item);
        for (const item of paintedSelection) if (!next.has(item)) changed.add(item);
        for (const item of changed) if (item && boundaries.get(item.id) === item) paintBoundary(item);
        paintedActive = active;
        paintedHover = hovered;
        paintedSelection = next;
    }

    function render() {
        syncBoundaryAppearance();
        renderDrawing();
    }

    function isBoundaryVisible(item) { return boundariesVisible && item.visible; }

    function targetItem(node) {
        if (node?.hasAttribute("data-boundary")) {
            const item = boundaries.get(node.dataset.boundary);
            return item?.node === node && isBoundaryVisible(item) ? item : undefined;
        }
        return node ? items[Number(node.dataset.overlay)] : undefined;
    }

    function add(type, points) {
        const item = { type, points };
        items.push(item);
        active = item;
        render();
        publishBoundaryState();
    }
    function finishPolygon() {
        if (polygon.length >= 3) add("polygon",polygon.slice());
        polygon = [];
        render();
    }
    function boundaryState() {
        return {
            activeID:active?.type === "boundary" ? active.id : null,
            selectedIDs:[...selected].filter(item => item.type === "boundary").map(item => item.id)
        };
    }

    function publishBoundaryState() {
        const state = boundaryState();
        const snapshot = JSON.stringify(state);
        if (snapshot === reportedBoundaryState) return;
        reportedBoundaryState = snapshot;
        onBoundaryStateChange?.(state);
    }

    function setBoundaryState({ activeID = null, selectedIDs = [] }) {
        // Replace only the registered state, without echoing model updates.
        const previousActive = active;
        for (const item of selected) if (item.type === "boundary") selected.delete(item);
        for (const id of selectedIDs) if (boundaries.has(id)) selected.add(boundaries.get(id));
        if (boundaries.has(activeID)) active = boundaries.get(activeID);
        else if (active?.type === "boundary") active = undefined;
        reportedBoundaryState = JSON.stringify(boundaryState());
        syncBoundaryAppearance();
        if (previousActive && previousActive.type !== "boundary" && previousActive !== active) renderDrawing();
    }

    function setBoundaries(records = []) {
        const state = boundaryState();
        const next = new Map();
        for (const { id, points, rings = [points], visible = true, stroke } of records) {
            if (typeof id !== "string" || !id || next.has(id) ||
                !rings.length || rings.some(ring => !ring || ring.length < 3 ||
                    ring.some(point => point.length !== 2 || !point.every(Number.isFinite)))) {
                throw new RangeError("Each boundary requires a unique string ID and finite polygon coordinates.");
            }
            next.set(id,{ id,type:"boundary",rings,visible,stroke });
        }
        for (const [id,item] of boundaries) if (!next.has(id)) item.node.remove();
        let position = boundaryGroup.firstChild;
        for (const item of next.values()) {
            const previous = boundaries.get(item.id);
            const path = item.rings.map(ring => "M" + ring.map(point => point.join(",")).join("L") + "Z").join("");
            const node = previous?.node ?? element("path",{
                "data-boundary":item.id, "fill-rule":"evenodd",
                "vector-effect":"non-scaling-stroke", "pointer-events":"all"
            });
            if (node.getAttribute("d") !== path) node.setAttribute("d",path);
            if (previous?.visible !== item.visible) node.style.display = item.visible ? "" : "none";
            if (node !== position) boundaryGroup.insertBefore(node,position);
            position = node.nextSibling;
            item.node = node;
            item.paint = previous?.paint;
        }
        boundaries = next;
        if (hovered?.type === "boundary") {
            const replacement = boundaries.get(hovered.id);
            hovered = replacement && isBoundaryVisible(replacement) ? replacement : undefined;
        }
        if (gesture?.item?.type === "boundary") gesture = undefined;
        setBoundaryState(state);
        // The new records can reuse paths whose previous appearance is now stale.
        for (const item of boundaries.values()) paintBoundary(item);
    }

    function clearSelection() { selected.clear(); render(); publishBoundaryState(); }
    function activateSelected() {
        if (selected.size !== 1) return;
        const item = selected.values().next().value;
        if (item.type === "boundary" && !isBoundaryVisible(item)) return;
        active = item;
        render();
        publishBoundaryState();
    }
    // Match marquee and lasso eligibility. Hidden boundaries retain their selection.
    function selectOverlays(invert = false) {
        const visibleBoundaries = [...boundaries.values()].filter(isBoundaryVisible);
        for (const item of [...items,...visibleBoundaries]) {
            if (invert && selected.has(item)) selected.delete(item);
            else selected.add(item);
        }
        render();
        publishBoundaryState();
    }

    // Drawn overlays belong to this viewport. Registered boundaries belong to the app.
    function deleteDrawings(candidates) {
        const removals = new Set(candidates.filter(item => item && item.type !== "boundary"));
        if (!removals.size) return;
        for (let i=items.length-1;i>=0;i--) if (removals.has(items[i])) items.splice(i,1);
        if (removals.has(active)) active = undefined;
        if (removals.has(hovered)) hovered = undefined;
        if (gesture?.initial?.some(([item]) => removals.has(item)) || removals.has(gesture?.item)) gesture = undefined;
        for (const item of removals) selected.delete(item);
        render();
    }

    function deleteSelection() {
        deleteDrawings(selected.size ? [...selected] : [active]);
    }

    function geometry(item) {
        if (item.type === "circle") {
            const [center, edge] = item.points;
            const r = Math.hypot(edge[0]-center[0],edge[1]-center[1]);
            return Array.from({length:32},(_, i) => {
                const angle = i*Math.PI/16;
                return [center[0]+r*Math.cos(angle),center[1]+r*Math.sin(angle)];
            });
        }
        if (!["rect","square"].includes(item.type)) return item.points;
        const [a,b] = item.points;
        return [a,[b[0],a[1]],b,[a[0],b[1]]];
    }
    function inside(point, ring) {
        let result = false;
        for (let i=0,j=ring.length-1;i<ring.length;j=i++) {
            const [x,y] = ring[i], [u,v] = ring[j];
            if ((y > point[1]) !== (v > point[1]) && point[0] < (u-x)*(point[1]-y)/(v-y)+x) result = !result;
        }
        return result;
    }
    function intersects(a,b,c,d) {
        const cross = (p,q,r) => (q[0]-p[0])*(r[1]-p[1])-(q[1]-p[1])*(r[0]-p[0]);
        return cross(a,b,c)*cross(a,b,d) <= 0 && cross(c,d,a)*cross(c,d,b) <= 0 &&
            [0,1].every(i => Math.max(Math.min(a[i],b[i]),Math.min(c[i],d[i])) <= Math.min(Math.max(a[i],b[i]),Math.max(c[i],d[i])));
    }
    function overlaps(item, region, includeInterior = true) {
        if (item.type === "boundary") {
            // An even-odd interior test keeps holes out of area selection.
            return region.some(point => item.rings.reduce((hit,ring) => hit !== inside(point,ring),false)) ||
                item.rings.some(ring => overlaps({ type:"polygon", points:ring },region,false));
        }
        const points = geometry(item);
        if (points.some(point => inside(point,region))) return true;
        if (points.length === 1) return false;
        const closed = item.type !== "line";
        if (closed && includeInterior && region.some(point => inside(point,points))) return true;
        return points.slice(0, closed ? points.length : points.length-1).some((point,i) =>
            region.some((other,j) => intersects(point,points[(i+1)%points.length],other,region[(j+1)%region.length])));
    }

    function finishArea(action) {
        const region = action.type === "marquee"
            ? geometry({ type:"rect",points:[action.start,action.current] }) : action.points;
        if (!action.extend) selected.clear();
        if (region.length >= 3) {
            for (const item of boundaries.values()) {
                if (isBoundaryVisible(item) && overlaps(item,region)) selected.add(item);
            }
            for (const item of items) if (overlaps(item,region)) selected.add(item);
        }
        if (style.activateOnSelection) activateSelected();
    }

    function clickOverlay(item, extend) {
        if (!extend) {
            active = active === item ? undefined : item;
            return;
        }
        if (selected.delete(item)) {
            if (style.activateOnSelection && active === item) active = undefined;
        } else {
            selected.add(item);
            if (style.activateOnSelection) active = item;
        }
    }

    function constrainedPoint(anchor, point, square) {
        const [dx,dy] = point.map((value,i) => value-anchor[i]);
        if (square) {
            const length = Math.max(Math.abs(dx),Math.abs(dy));
            return [anchor[0] + (dx < 0 ? -length : length), anchor[1] + (dy < 0 ? -length : length)];
        }
        const angle = Math.round(Math.atan2(dy,dx)/(Math.PI/4))*Math.PI/4;
        const length = Math.hypot(dx,dy);
        return [anchor[0]+length*Math.cos(angle),anchor[1]+length*Math.sin(angle)];
    }

    function resize(action, point, event) {
        const { item, points, index } = action;
        if (["rect","square"].includes(item.type)) {
            const keepSquare = item.type === "square" || event.shiftKey;
            const opposite = handles({ type:item.type,points })[(index+4)%8];
            const [left,top,right,bottom] = extent(points);
            const center = [(left+right)/2,(top+bottom)/2];
            const anchor = event.altKey ? center : opposite;
            if (index % 2 === 0) {
                const corner = keepSquare ? constrainedPoint(anchor,point,true) : point;
                item.points = [event.altKey ? anchor.map((value,i) => 2*value-corner[i]) : opposite,corner];
            } else if (index === 1 || index === 5) {
                const reflected = event.altKey ? 2*anchor[1]-point[1] : opposite[1];
                const half = Math.abs(point[1]-reflected)/2;
                item.points = [[keepSquare ? center[0]-half : left,reflected],
                    [keepSquare ? center[0]+half : right,point[1]]];
            } else {
                const reflected = event.altKey ? 2*anchor[0]-point[0] : opposite[0];
                const half = Math.abs(point[0]-reflected)/2;
                item.points = [[reflected,keepSquare ? center[1]-half : top],
                    [point[0],keepSquare ? center[1]+half : bottom]];
            }
            return;
        }
        if (item.type === "circle") {
            const center = points[0];
            const axis = index % 2 ? 0 : 1;
            const radius = Math.abs(point[axis]-center[axis]);
            item.points = [center,[center[0]+radius,center[1]]];
            return;
        }
        if (item.type === "line" && index === 2) {
            const center = points[0].map((value,i) => (value+points[1][i])/2);
            const target = event.shiftKey ? constrainedPoint(center,point,false) : point;
            item.points = points.map(value => value.map((component,i) => component+target[i]-center[i]));
            return;
        }
        const replacement = points.map(value => value.slice());
        if (item.type === "line" && event.shiftKey) {
            const fixed = points[1-index];
            const center = points[0].map((value,i) => (value+points[1][i])/2);
            const axis = points[index].map((value,i) => value-fixed[i]);
            const length = Math.hypot(...axis) || 1;
            const direction = axis.map(value => value/length);
            const anchor = event.altKey ? center : fixed;
            const projected = Math.max(0,point.reduce((sum,value,i) => sum+(value-anchor[i])*direction[i],0));
            replacement[index] = anchor.map((value,i) => value+projected*direction[i]);
            if (event.altKey) replacement[1-index] = center.map((value,i) => value-projected*direction[i]);
        } else {
            replacement[index] = event.shiftKey && item.type !== "line"
                ? constrainedPoint(points[index],point,false) : point;
        }
        item.points = replacement;
    }

    function drawEndpoint(action, point, event) {
        if (!event.shiftKey) return point;
        if (action.type === "rect" || action.type === "line") {
            return constrainedPoint(action.start,point,action.type === "rect");
        }
        return point;
    }

    listen("pointerdown",event => {
        if (mode === "pan" || event.button !== 0 || panActive()) return;
        const point = position(event);
        if (!point) return;
        const hit = event.target.closest("[data-overlay], [data-boundary]");
        const item = targetItem(hit);
        const extend = event.shiftKey || event.metaKey || event.ctrlKey;
        const screen = [event.clientX,event.clientY];
        if (item && hit.hasAttribute("data-handle")) {
            const index = Number(hit.dataset.handle);
            const handle = handles(item)[index];
            gesture = { kind:"resize", item, index, extend, screen, moved:false,
                offset:handle.map((value,i) => value-point[i]),
                points:item.points.map(value => value.slice()) };
            if (event.isTrusted) viewport.setPointerCapture(event.pointerId);
            render();
            return;
        }
        if (mode === "polygon") {
            const first = polygon[0];
            const scale = getPicture().getBoundingClientRect().width / svg.viewBox.baseVal.width;
            if (event.detail > 1 || (polygon.length >= 3 && Math.hypot(point[0]-first[0],point[1]-first[1])*scale < 8)) finishPolygon();
            else { polygon.push(point); hoverPoint = point; render(); }
            return;
        }
        if (mode === "point") { add("point",[point]); return; }
        if (mode === "square") {
            const r = 25;
            add("square",[[point[0]-r,point[1]-r],[point[0]+r,point[1]+r]]);
            return;
        }

        if (mode === "select") {
            if (!item) {
                if (!extend) {
                    active = undefined;
                    selected.clear();
                }
                render();
                publishBoundaryState();
                return;
            }
            const moving = item.type === "boundary" ? []
                : (selected.has(item) ? [...selected] : [item]).filter(current => current.type !== "boundary");
            gesture = { kind:item.type === "boundary" ? "click" : "move",item,extend,start:point,screen,moved:false,
                initial:moving.map(current => [current,current.points.map(p => p.slice())]) };
        } else {
            gesture = { kind:["marquee","lasso"].includes(mode) ? "area" : "draw",
                type:mode,start:point,current:point,points:[point],extend };
        }
        if (event.isTrusted) viewport.setPointerCapture(event.pointerId);
        render();
    });

    listen("pointermove",event => {
        if (!gesture && !polygon.length) {
            const target = mode === "select" && !panActive() ? event.target.closest("[data-overlay], [data-boundary]") : null;
            const next = targetItem(target);
            if (next !== hovered) {
                const previous = hovered;
                hovered = next;
                syncBoundaryAppearance();
                if ((previous && previous.type !== "boundary") || (next && next.type !== "boundary")) renderDrawing();
            }
            return;
        }
        const point = position(event,true);
        if (!point) return;
        if (gesture) {
            gesture.current = drawEndpoint(gesture,point,event);
            if (["resize","move","click"].includes(gesture.kind)) {
                if (!gesture.moved && Math.hypot(event.clientX-gesture.screen[0],event.clientY-gesture.screen[1]) < 4) return;
                gesture.moved = true;
            }
            if (gesture.kind === "resize") {
                if (active !== gesture.item) {
                    active = gesture.item;
                    syncBoundaryAppearance();
                }
                resize(gesture,point.map((value,i) => value+gesture.offset[i]),event);
            } else if (gesture.kind === "move") {
                const [dx,dy] = point.map((value,i) => value-gesture.start[i]);
                for (const [item,positions] of gesture.initial) item.points = positions.map(([x,y]) => [x+dx,y+dy]);
            } else if (gesture.type === "lasso") {
                const last = gesture.points.at(-1);
                if (Math.hypot(last[0]-point[0],last[1]-point[1]) > 1) gesture.points.push(point);
            }
        } else hoverPoint = point;
        if (gesture?.kind !== "click") renderDrawing();
    });

    listen("pointerup",event => {
        if (!gesture) return;
        const action = gesture;
        gesture = undefined;
        const point = position(event,true) || action.current;
        action.current = drawEndpoint(action,point,event);
        if (["move","resize","click"].includes(action.kind) && !action.moved) {
            clickOverlay(action.item,action.extend);
        } else if (action.kind === "resize") {
            resize(action,point.map((value,i) => value+action.offset[i]),event);
        } else if (action.kind === "draw" && Math.hypot(...action.current.map((v,i) => v-action.start[i])) > 0) {
            add(action.type,[action.start,action.current]);
        } else if (action.kind === "area") {
            if (action.type === "lasso") action.points.push(action.current);
            finishArea(action);
        }
        render();
        publishBoundaryState();
    });
    listen("pointerleave",() => {
        if (hovered) { hovered = undefined; render(); }
    });
    for (const name of ["pointercancel","lostpointercapture"]) {
        listen(name, () => { if (gesture) { gesture = undefined; render(); } });
    }
    listen("keydown",event => {
        if (event.key === "Enter") {
            if (polygon.length) { event.preventDefault(); finishPolygon(); }
            else if (mode === "select" && selected.size === 1) { event.preventDefault(); activateSelected(); }
        }
        if (event.key === "Escape") { gesture = undefined; polygon = []; render(); }
        if (event.key === "Delete" || event.key === "Backspace") {
            event.preventDefault();
            deleteSelection();
        }
    });

    return {
        dispose() {
            documents.clear();
            boundaries.clear();
            selected.clear();
            items = [];
            polygon = [];
            gesture = active = hovered = undefined;
            svg.replaceChildren();
        },
        render, clearSelection, deleteSelection, activateSelected, setBoundaries, setBoundaryState, getBoundaryState:boundaryState,
        selectAll:() => selectOverlays(),
        invertSelection:() => selectOverlays(true),
        deleteSelected:() => deleteDrawings([...selected]),
        deleteAll:() => deleteDrawings(items),
        canDeleteSelected:() => [...selected].some(item => item.type !== "boundary"),
        canDeleteAll:() => items.length > 0,
        setBoundariesVisible(visible) {
            const next = Boolean(visible);
            if (next === boundariesVisible) return;
            boundariesVisible = next;
            boundaryGroup.style.display = boundariesVisible ? "" : "none";
            if (!boundariesVisible && hovered?.type === "boundary") hovered = undefined;
            if (!boundariesVisible && gesture?.item?.type === "boundary") gesture = undefined;
            syncBoundaryAppearance();
        },
        setImage(file,width,height) {
            const viewBox = `0 0 ${width} ${height}`;
            if (key === file && svg.getAttribute("viewBox") === viewBox) return;
            svg.setAttribute("viewBox",viewBox);
            if (key !== file) {
                key = file;
                if (!documents.has(file)) documents.set(file,[]);
                items = documents.get(file);
                boundaries.clear();
                boundaryGroup.replaceChildren();
                active = undefined;
                hovered = undefined;
                selected.clear();
                gesture = undefined;
                polygon = [];
                reportedBoundaryState = JSON.stringify(boundaryState());
            }
            render();
        },
        setMode(value) { mode = value; gesture = undefined; polygon = []; hovered = undefined; render(); },
        setStyle(value) {
            style = value;
            for (const item of boundaries.values()) paintBoundary(item);
            renderDrawing();
        }
    };
}
