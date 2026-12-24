/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Mount the paged object gallery and route tile actions through its dialog event bus.
function mountOopsObjectGallery({body,footer,payload,node,button,labeled,select,send,bus,array,status,dialog,refreshSelect,isOpen=()=>dialog.open,closeButton=true}) {
    const toolbar = node("div");
    toolbar.className = "display-fields object-gallery-toolbar";
    const labelControl = (label,control)=>labeled(toolbar,label,control,{fitOptions:true});
    const scope = labelControl("Scope",select(["Active image","Active group","Project"],
        ["Image","Group","Project"],payload.Scope));
    const source = labelControl("Source",select(["Average intensity","Order","Azimuth","Mask"],
        ["AverageIntensity","Order","Azimuth","Mask"]));
    const groupBy = labelControl("Group by",select(["None"],["None"]));
    const jump = labelControl("Jump to section",select(["Choose..."],[""]));
    jump.disabled = true;
    refreshSelect(jump);
    const grid = node("div");
    grid.className = "object-gallery-grid";
    grid.setAttribute("aria-label","Objects");
    grid.tabIndex = 0;
    const scrollHost = node("div");
    scrollHost.className = "object-gallery-scroll";
    const pinnedHeading = node("h3");
    pinnedHeading.className = "object-gallery-heading object-gallery-pinned-heading";
    pinnedHeading.setAttribute("aria-hidden","true");
    pinnedHeading.hidden = true;
    scrollHost.append(grid,pinnedHeading);
    const earlier = node("div");
    earlier.className = "object-gallery-earlier";
    earlier.hidden = true;
    const end = node("div");
    end.className = "object-gallery-end";
    grid.append(earlier,end);
    body.append(toolbar,scrollHost);
    const cards = new Map();
    const batches = new Map();
    let refreshQueue = [];

    // The visible batch range can start at a later section after a direct jump.
    let firstPage = 0, lastPage = 0, pageCount = 0, request = 0, pending;
    let sections = [], pageSize = 24;
    let pinnedSection = "", headingFrame, toolbarFrame, toolbarLayout, queuedArrow, requestedActiveID;
    const range = node("span");
    const objectCount = count=>`${count} ${count === 1 ? "object" : "objects"}`;
    range.setAttribute("aria-live","polite");
    footer.replaceChildren(range);
    if (closeButton) footer.append(button("Close",()=>send("cancel"),true));

    // Find the last section heading to cross the top of the scroll area.
    function updatePinnedHeading() {
        headingFrame = undefined;
        const headings = grid.querySelectorAll("[data-gallery-section]");
        const top = grid.getBoundingClientRect().top;
        let lo = 0, hi = headings.length;
        while (lo < hi) {
            const middle = Math.floor((lo+hi)/2);
            if (headings[middle].getBoundingClientRect().top < top) lo = middle+1;
            else hi = middle;
        }
        const heading = headings[lo-1];
        const section = heading?.dataset.gallerySection || "";
        if (section !== pinnedSection) {
            pinnedSection = section;
            pinnedHeading.replaceChildren(...(heading ? [...heading.childNodes].map(child=>child.cloneNode(true)) : []));
        }
        pinnedHeading.hidden = !heading;
        if (!heading) return;

        // Let the next section push the pinned heading out of the way.
        const next = headings[lo];
        const offset = next ? Math.min(0,next.getBoundingClientRect().top-top-pinnedHeading.offsetHeight) : 0;
        pinnedHeading.style.transform = `translateY(${offset}px)`;
    }

    function schedulePinnedHeading() {
        if (headingFrame === undefined) headingFrame = requestAnimationFrame(updatePinnedHeading);
    }
    // Distribute controls across the fewest rows that fit. Give each row either
    // the same number of fields or one more than the shortest row.
    function balanceToolbar() {
        const fields = [...toolbar.children];
        const {columnGap} = getComputedStyle(toolbar);
        const gap = parseFloat(columnGap);
        const capacity = Math.max(1,Math.floor((toolbar.clientWidth+gap)/(150+gap)));
        const rows = Math.ceil(fields.length/capacity);
        const layout = fields.length+":"+rows;
        if (toolbarLayout === layout) return;
        toolbarLayout = layout;
        const shortRow = Math.floor(fields.length/rows);
        const extra = fields.length % rows;
        const tracks = extra ? shortRow*(shortRow+1) : shortRow;
        toolbar.style.gridTemplateColumns = `repeat(${tracks},minmax(0,1fr))`;
        let index = 0;
        for (let row = 0; row < rows; row++) {
            const count = shortRow + Number(row < extra);
            const span = tracks/count;
            for (let column = 0; column < count; column++) {
                const field = fields[index++];
                field.style.gridRow = String(row+1);
                field.style.gridColumn = `${1+column*span} / span ${span}`;
            }
        }
    }
    grid.addEventListener("scroll",schedulePinnedHeading,{passive:true});
    const resizeObserver = new ResizeObserver(()=>{
        // Defer layout writes until the browser finishes delivering resize
        // notifications. Balancing can change the observed toolbar height.
        if (toolbarFrame === undefined) {
            toolbarFrame = requestAnimationFrame(()=>{
                toolbarFrame = undefined;
                balanceToolbar();
            });
        }
        schedulePinnedHeading();
    });
    resizeObserver.observe(grid);
    resizeObserver.observe(toolbar);
    ownWorkspaceControl(dialog,{dispose:()=>{
        resizeObserver.disconnect();
        grid.removeEventListener("scroll",schedulePinnedHeading);
        if (headingFrame !== undefined) cancelAnimationFrame(headingFrame);
        if (toolbarFrame !== undefined) cancelAnimationFrame(toolbarFrame);
    }});

    function updateGroupingOptions() {
        const value = groupBy.value;
        const choices = ["None"];
        if (scope.value === "Project") choices.push("Group");
        if (scope.value !== "Image") choices.push("Image");
        choices.push("Label");
        groupBy.replaceChildren(...choices.map(choice=>new Option(choice,choice)));
        groupBy.value = choices.includes(value) ? value : "None";
        refreshSelect(groupBy);
    }

    function updateSections(values) {
        sections = array(values);
        jump.replaceChildren(new Option("Choose...",""),...sections.map((section,index)=>
            new Option(section.Name+" ("+section.Count+")",index+1)));
        jump.disabled = !sections.length;
        refreshSelect(jump);
    }

    function loadPage(page,mode,target=0) {
        if (!isOpen() || page < 1) return;
        pending = {mode,target,page};
        grid.setAttribute("aria-busy","true");
        if (mode === "prepend") earlier.textContent = "Loading objects…";
        else if (mode !== "refresh") end.textContent = "Loading objects…";
        send("page",{scope:scope.value,source:source.value,groupBy:groupBy.value,page,
            reset:mode === "reset",jump:mode === "jump",refresh:mode === "refresh",request:++request});
    }

    function loadMore() {
        if (!pending && lastPage < pageCount) loadPage(lastPage+1,"append");
    }

    function loadEarlier() {
        if (!pending && firstPage > 1) loadPage(firstPage-1,"prepend");
    }

    function clearCards() {
        queuedArrow = undefined;
        requestedActiveID = undefined;
        cards.clear();
        batches.clear();
        refreshQueue = [];
        grid.replaceChildren(earlier,end);
        earlier.hidden = true;
        grid.scrollTop = 0;
        firstPage = lastPage = pageCount = 0;
        schedulePinnedHeading();
    }

    // Preserve the selected source and any valid grouping on navigation.
    function reset() {
        status.textContent = "";
        range.textContent = "";
        clearCards();
        updateSections([]);
        loadPage(1,"reset");
    }

    function scrollToSection(index) {
        const heading = grid.querySelector(`[data-gallery-section="${index}"]`);
        if (heading) grid.scrollTop += heading.getBoundingClientRect().top-grid.getBoundingClientRect().top;
    }

    scope.onchange = ()=>{ updateGroupingOptions(); reset(); };
    groupBy.onchange = reset;
    source.onchange = ()=>{
        if (!batches.size) {
            if (pending?.mode === "jump") loadPage(pending.page,"jump",pending.target);
            else reset();
            return;
        }

        // Prioritize batches intersecting the viewport, then refresh the rest.
        // Keep the batch elements and cards mounted throughout the source change.
        const view = grid.getBoundingClientRect();
        const visible = [], offscreen = [];
        for (const [page,batch] of batches) {
            const top = batch.firstElementChild?.getBoundingClientRect().top ?? Infinity;
            const bottom = batch.lastElementChild?.getBoundingClientRect().bottom ?? -Infinity;
            (bottom >= view.top && top <= view.bottom ? visible : offscreen).push(page);
        }
        refreshQueue = [...visible,...offscreen];
        earlier.textContent = end.textContent = "";
        status.textContent = "";
        loadPage(refreshQueue.shift(),"refresh");
    };
    jump.onchange = ()=>{
        const index = Number(jump.value);
        jump.value = "";
        refreshSelect(jump);
        if (!index) return;
        const page = Math.floor((sections[index-1].First-1)/pageSize)+1;

        if (page >= firstPage && page <= lastPage) {
            scrollToSection(index);
        } else {
            clearCards();
            loadPage(page,"jump",index);
        }
    };
    updateGroupingOptions();
    bus.addEventListener("navigation",event=>{
        const {ImageChanged,GroupChanged,Refresh} = event.Data;
        if (Refresh || (scope.value === "Image" && ImageChanged) ||
            (scope.value === "Group" && GroupChanged)) reset();
    });
    const observer = new IntersectionObserver(entries=>{
        for (const entry of entries) {
            if (!entry.isIntersecting) continue;
            if (entry.target === earlier) loadEarlier();
            else loadMore();
        }
    },{root:grid,rootMargin:"220px 0px"});
    ownWorkspaceControl(dialog,{dispose:()=>observer.disconnect()});
    observer.observe(earlier);
    observer.observe(end);
    function updateAtlas(batch,data) {
        batch.style.setProperty("--gallery-atlas",data.PNG ? `url("data:image/png;base64,${data.PNG}")` : "none");
    }

    function updateThumb(thumb,item,index,data) {
        thumb.textContent = item.Available ? "" : "Unavailable";
        thumb.style.backgroundImage = item.Available ? "var(--gallery-atlas)" : "";
        if (!item.Available) return;

        const x = index % data.Columns;
        const y = Math.floor(index/data.Columns);
        thumb.style.backgroundSize = `${100*data.Columns}% ${100*data.AtlasRows}%`;
        thumb.style.backgroundPosition = `${100*x/(data.Columns-1)}% ${100*y/Math.max(1,data.AtlasRows-1)}%`;
    }

    function continueLoading() {
        // A short batch may leave either sentinel inside the prefetch region.
        requestAnimationFrame(()=>{
            const bounds = grid.getBoundingClientRect();
            if (!earlier.hidden && earlier.getBoundingClientRect().bottom >= bounds.top-220) loadEarlier();
            if (end.getBoundingClientRect().top <= bounds.bottom+220) loadMore();
        });
    }

    // Read the card positions after layout so vertical navigation works across
    // changing column counts and full-width section headings.
    function adjacentTile(tile,key) {
        const tiles = [...grid.querySelectorAll(".object-gallery-tile")];
        const index = tiles.indexOf(tile);
        if (index < 0) return tiles[0];
        if (key === "ArrowLeft") return tiles[index-1];
        if (key === "ArrowRight") return tiles[index+1];

        const origin = tile.getBoundingClientRect();
        const center = (origin.left+origin.right)/2;
        const step = key === "ArrowUp" ? -1 : 1;
        let nearest, rowTop, horizontalDistance = Infinity;
        for (let i = index+step; i >= 0 && i < tiles.length; i += step) {
            const bounds = tiles[i].getBoundingClientRect();
            if (Math.abs(bounds.top-origin.top) < 1) continue;
            if (rowTop !== undefined && Math.abs(bounds.top-rowTop) >= 1) break;
            rowTop = bounds.top;
            const distance = Math.abs((bounds.left+bounds.right)/2-center);
            if (distance >= horizontalDistance) continue;
            nearest = tiles[i];
            horizontalDistance = distance;
        }
        return nearest;
    }

    function navigateTile(tile,key) {
        const target = adjacentTile(tile,key);
        if (!target) {
            const backwards = key === "ArrowLeft" || key === "ArrowUp";
            if (backwards ? firstPage <= 1 : lastPage >= pageCount) {
                queuedArrow = undefined;
                return;
            }
            queuedArrow = {tile,key};
            if (backwards) loadEarlier();
            else loadMore();
            return;
        }

        queuedArrow = undefined;
        target.focus({preventScroll:true});
        const card = target.closest("article").getBoundingClientRect();
        const view = grid.getBoundingClientRect();
        const gap = parseFloat(getComputedStyle(grid).rowGap) || 0;
        const top = view.top + (pinnedHeading.hidden ? 0 : pinnedHeading.offsetHeight) + gap;
        const bottom = view.bottom - gap;
        if (card.top < top) grid.scrollTop += card.top-top;
        else if (card.bottom > bottom) grid.scrollTop += card.bottom-bottom;
        activateTile(target);
    }

    // Paint the new active card immediately. MATLAB still owns the bookmark
    // and confirms it through the gallery state event.
    function activateTile(tile) {
        requestedActiveID = tile.dataset.objectID;
        for (const entry of cards.values()) {
            entry.tile.setAttribute("aria-pressed",String(entry.tile === tile));
        }
        send("activate",{id:requestedActiveID});
    }

    grid.addEventListener("keydown",event=>{
        if (!["ArrowLeft","ArrowRight","ArrowUp","ArrowDown"].includes(event.key) ||
            event.altKey || event.ctrlKey || event.metaKey || event.shiftKey ||
            event.target.matches("input")) return;

        const tile = event.target.closest(".object-gallery-tile") ||
            grid.querySelector('.object-gallery-tile[aria-pressed="true"]');
        event.preventDefault();
        navigateTile(tile,event.key);
    });

    bus.addEventListener("page",event=>{
        const data = event.Data;

        if (data.Request !== request || !pending) return;
        const {mode,target} = pending;
        const height = grid.scrollHeight;
        const scrollTop = grid.scrollTop;
        pending = undefined;
        if (mode === "refresh") {
            const batch = batches.get(data.Page);
            updateAtlas(batch,data);
            for (const [index,item] of array(data.Rows).entries()) {
                const thumb = cards.get(item.ID)?.thumb;
                if (thumb) updateThumb(thumb,item,index,data);
            }
            if (refreshQueue.length) loadPage(refreshQueue.shift(),"refresh");
            else {
                grid.removeAttribute("aria-busy");
                if (queuedArrow && grid.contains(document.activeElement)) {
                    navigateTile(queuedArrow.tile,queuedArrow.key);
                }
                continueLoading();
            }
            return;
        }
        pageSize = data.PageSize;
        pageCount = data.PageCount;
        if (Object.hasOwn(data,"Sections")) updateSections(data.Sections);
        if (!firstPage || data.Page < firstPage) firstPage = data.Page;
        lastPage = Math.max(lastPage,data.Page);
        earlier.hidden = firstPage <= 1;
        earlier.textContent = "";
        range.textContent = objectCount(data.Total);
        grid.removeAttribute("aria-busy");
        end.textContent = data.Total ? "" : "No objects in this scope.";
        const batch = node("div");
        batch.className = "object-gallery-batch";
        updateAtlas(batch,data);
        batches.set(data.Page,batch);

        // Merge headings where adjacent batches meet inside the same section.
        const prepend = mode === "prepend";
        const firstCard = grid.querySelector("article");
        let previousSection = prepend ? 0 : Number(end.previousElementSibling?.querySelector("article:last-of-type")?.dataset.section || 0);
        for (const [index,item] of array(data.Rows).entries()) {
            const section = sections[item.Section-1];
            if (section && item.Section !== previousSection) {
                const heading = node("h3");
                heading.className = "object-gallery-heading";
                heading.dataset.gallerySection = item.Section;

                if (section.Color) {
                    const swatch = node("span");
                    swatch.className = "category-color";
                    swatch.style.backgroundColor = section.Color;
                    heading.append(swatch);
                }
                heading.append(node("span",section.Name),node("span",objectCount(section.Count)));
                batch.append(heading);
            }
            previousSection = item.Section;
            const card = node("article");
            card.dataset.section = item.Section;
            const tile = button("",event=>{
                queuedArrow = undefined;
                if (event.shiftKey) {
                    check.checked = !check.checked;
                    send("check",{id:item.ID,checked:check.checked});
                } else activateTile(tile);
            });
            tile.className = "object-gallery-tile";
            tile.dataset.objectID = item.ID;
            tile.setAttribute("aria-pressed",String(item.ID === (requestedActiveID ?? data.ActiveID)));
            tile.setAttribute("aria-label",`Activate ${item.Name} in ${item.Image}`);
            const thumb = node("span");
            thumb.className = "object-gallery-thumb";

            updateThumb(thumb,item,index,data);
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
            cards.set(item.ID,{tile,check,thumb,imageID:item.ImageID});
            batch.append(card);
        }
        if (prepend) {
            if (previousSection && previousSection === Number(firstCard?.dataset.section)) {
                grid.querySelector(`[data-gallery-section="${previousSection}"]`)?.remove();
            }
            earlier.after(batch);
            grid.scrollTop = scrollTop + grid.scrollHeight-height;
        } else {
            grid.insertBefore(batch,end);
        }
        if (target) scrollToSection(target);
        schedulePinnedHeading();
        if (queuedArrow && grid.contains(document.activeElement)) {
            navigateTile(queuedArrow.tile,queuedArrow.key);
        }

        continueLoading();
    });
    bus.addEventListener("pageError",event=>{
        if (event.Data.Request !== request) return;
        queuedArrow = undefined;
        grid.removeAttribute("aria-busy");
        if (pending?.mode === "refresh") {
            pending = undefined;
            status.textContent = event.Data.Message;
            if (refreshQueue.length) loadPage(refreshQueue.shift(),"refresh");
            else continueLoading();
            return;
        }
        if (pending?.mode === "prepend") earlier.hidden = true;
        earlier.textContent = "";
        pending = undefined;
        pageCount = lastPage;
        end.textContent = "";
        status.textContent = event.Data.Message;
    });
    bus.addEventListener("state",event=>{
        const {ActiveID,ID,Checked,ImageID,CheckedObjects} = event.Data;
        const checkedIDs = new Set(array(CheckedObjects));
        if (ID === requestedActiveID) requestedActiveID = undefined;
        const activeID = requestedActiveID ?? ActiveID;

        for (const [id,{tile,check,imageID}] of cards) {
            tile.setAttribute("aria-pressed",String(id === activeID));

            if (id === ID) check.checked = Checked;
            else if (ImageID && imageID === ImageID) check.checked = checkedIDs.has(id);
        }
    });
    requestAnimationFrame(()=>{ if (isOpen() && !request) reset(); });
}


// Give the shared gallery renderer a pane-local host and event bus.
function mountOopsGalleryPane(host,payload,send,bus) {
    const node = (tag,text)=>{
        const element = document.createElement(tag);
        if (text !== undefined) element.textContent = text;
        return element;
    };
    const body = node("div");
    body.className = "gallery-pane-body";
    const status = node("div");
    status.setAttribute("role","status");
    const footer = node("footer");
    host.replaceChildren(body,status,footer);

    const select = (labels,values,value)=>{
        const control = node("select");
        control.append(...labels.map((label,i)=>new Option(label,values[i])));
        if (value !== undefined) control.value = value;
        return control;
    };
    const dropdowns = new WeakMap();
    const labeled = (parent,label,control,options)=>{
        const field = node("label",label);
        field.append(control);
        parent.append(field);
        dropdowns.set(control,ownWorkspaceControl(host,createHTMLDropdown(control,label,options)));
        return control;
    };
    const button = (text,action)=>{
        const control = node("button",text);
        control.type = "button";
        control.onclick = action;
        return control;
    };
    const array = value=>Array.isArray(value) ? value : value == null ? [] : [value];

    mountOopsObjectGallery({body,footer,payload,node,button,labeled,select,send,bus,array,status,
        dialog:host,refreshSelect:control=>dropdowns.get(control).refresh(),isOpen:()=>host.isConnected && !host.hidden,closeButton:false});
}
