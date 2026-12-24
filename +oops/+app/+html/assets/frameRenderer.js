/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Own progressive sample transfer and composite rendering for the workspace panes.
function createOopsFrameRenderer({component,panes,send,getModel,isVisible,planeKey,sourceRevision,
    compositeSampleKey,compositeLimits,viewportFrameMetadata,renderLayers,frameIsCurrent,plotSources,
    clearRegions,updateTools,list,plotVector,applyViewportDecorationDefaults,frameMask,dispatch}) {
    // Keep completed, reusable samples for the current image revision only. Settings and
    // rendered pixels stay pane-local. One transfer at a time lets later panes reuse its data.
    const sharedSamples = new Map();
    let sharedSampleRevision;
    let prefetchOwner;

    function reset() {
        sharedSamples.clear();
        prefetchOwner = undefined;
    }

    function sampleIdentities(pane) {
        const source = pane.source;
        if (pane.frame.ScalarPreview) {
            return {Scalar:source === "Order" ? "Order" : pane.compositeSamples.key+":Scalar"};
        }
        if (pane.frame.RasterPreview) {
            return Object.fromEntries(["Red","Green","Blue"].map(name=>[name,pane.compositeSamples.key+":"+name]));
        }
        if (pane.frame.CompositeParameters?.Channels) {
            return Object.fromEntries(pane.frame.CompositeParameters.Channels.map(({Name})=>
                [Name,pane.compositeSamples.key+":"+Name]));
        }

        // Derived sources have identical float32 intensity, order, and radian azimuth samples
        // wherever those planes participate. Standalone azimuth uses degrees and a different key.
        const keys = {Intensity:"DerivedIntensity"};
        if (source !== "IntensityWeightedAzimuth") keys.Order = "Order";
        if (source !== "IntensityWeightedOrder") keys.Azimuth = "DerivedAzimuth";
        return keys;
    }

    // Initialize a row-by-row transfer for the current full-resolution source.
    function prefetchComposite(pane) {
        if (!pane.frame?.ScalarPreview && !pane.frame?.RasterPreview && !pane.frame?.CompositeParameters) return;

        const key = compositeSampleKey(pane);
        if (pane.compositeSamples?.key === key) {
            if (pane.frame.ScalarPreview && pane.compositeSamples.complete) mountPrefetchedScalar(pane,pane.compositeSamples);
            return;
        }

        const cache = {key,row:1,planes:{},parameters:pane.frame.CompositeParameters,complete:false};
        pane.compositeSamples = cache;
        scheduleCompositeBlock(pane,cache,300);
    }

    function validPrefetch(pane,cache) {
        return pane.compositeSamples === cache && cache.key === compositeSampleKey(pane) &&
            isVisible(pane.number);
    }

    // Foreground requests win between blocks. The owner retains its slot until its
    // source has finished or been superseded.
    function scheduleCompositeBlock(pane,cache,delay=8) {
        setTimeout(()=>{
            if (!validPrefetch(pane,cache)) return;
            if (prefetchOwner && !validPrefetch(prefetchOwner.pane,prefetchOwner.cache)) prefetchOwner = undefined;
            if ((prefetchOwner && prefetchOwner.cache !== cache) ||
                panes.some(entry=>entry.inFlight || entry.queued)) {
                scheduleCompositeBlock(pane,cache);
                return;
            }

            if (!cache.names) {
                const revision = JSON.stringify([getModel().ImageID,getModel().Revision]);
                if (sharedSampleRevision !== revision) {
                    sharedSamples.clear();
                    sharedSampleRevision = revision;
                }
                cache.identities = sampleIdentities(pane);
                cache.names = Object.keys(cache.identities).filter(name=>{
                    const samples = sharedSamples.get(cache.identities[name]);
                    if (!samples) return true;
                    cache.planes[name] = samples;
                    return false;
                });
                if (!cache.names.length) {
                    completeCompositePrefetch(pane,cache);
                    return;
                }
            }

            prefetchOwner = {pane,cache};
            send("compositePrefetch",{pane:pane.number,key:cache.key,row:cache.row,names:cache.names,
                image:getModel().ImageID,revision:sourceRevision(pane),
                source:pane.source,indices:pane.indices,objectRevision:getModel().ObjectRevision});
        },delay);
    }

    component.addEventListener("compositePrefetch",event=>{
        const data = event.Data;
        const pane = panes[data.Pane-1];
        const cache = prefetchOwner?.cache;

        if (!cache || prefetchOwner.pane !== pane || cache.key !== String(data.Key) || cache.row !== data.Row) return;
        if (!validPrefetch(pane,cache) || !data.Planes) {
            prefetchOwner = undefined;
            if (pane.compositeSamples === cache) pane.compositeSamples = null;
            return;
        }

        // Decode the requested rows directly into their named full-image buffers.
        const records = data.Planes;
        const [width,count] = Object.values(records)[0].sourceSize;
        for (const [name,record] of Object.entries(records)) {
            const block = scalarPlaneSamples(String(record.samples),String(record.sampleType),width*count);
            cache.planes[name] ??= new block.constructor(width*data.Height);
            cache.planes[name].set(block,(cache.row-1)*width);
        }

        cache.row = data.NextRow;
        if (cache.row <= data.Height) {
            scheduleCompositeBlock(pane,cache);
        } else {
            prefetchOwner = undefined;

            // Only globally reusable analytical planes outlive their pane's transfer.
            for (const name of cache.names) {
                const identity = cache.identities[name];
                if (["Order","DerivedIntensity","DerivedAzimuth"].includes(identity)) {
                    sharedSamples.set(identity,cache.planes[name]);
                }
            }
            completeCompositePrefetch(pane,cache);
        }
    });

    function completeCompositePrefetch(pane,cache) {
        cache.complete = true;
        if (pane.frame?.ScalarPreview) {
            mountPrefetchedScalar(pane,cache);
        } else if (pane.compositePreview) {
            discardCompositeLiveRequests(pane);
            drawCompositePreview(pane);
        } else if (pane.compositeCommitKey !== planeKey(pane) &&
            !pane.inFlight?.job.fullComposite && !pane.queued?.job.fullComposite &&
            !pane.frame?.CompositeFullResolution) {
            settleComposite(pane);
        }
    }

    // Replace the quick raster preview with the assembled scalar plane.
    function mountPrefetchedScalar(pane,cache) {
        const frame = pane.frame;

        // Committed display limits and lookup table attached to the temporary scalar preview.
        const {Limits:limits,LUT:lut} = frame.ScalarPreview;

        // If an active drag still targets this source, install its most recent limits with the
        // assembled plane.
        const live = pane.latest?.key === planeKey(pane) && pane.latest.job.live ? pane.latest.job : null;
        discardCompositeLiveRequests(pane);

        // Viewport status after replacing the preview with the assembled scalar samples.
        const outcome = pane.viewport.showScalarPlane({...viewportFrameMetadata(pane,frame),
            samples:cache.planes.Scalar,limits:live?.limits ?? limits,
            lut:live?.lut ?? (lut?.length ? lut : undefined)});
        if (outcome !== "ready") return;
        frame.ScalarLimits = limits;
        frame.ScalarLUT = lut;
        delete frame.ScalarPreview;
        renderLayers(pane);
    }

    // Drop queued MATLAB drag previews once the browser can render the cached planes.
    function discardCompositeLiveRequests(pane) {
        if (pane.queued?.job.live) pane.queued = null;

        if (pane.latest?.job.live) pane.latest = null;
    }

    // Apply the latest temporary limits to an assembled set of browser planes.
    function drawCompositePreview(pane) {
        // Latest drag edit, including the domain, channel ID, limits, and frame key it targets.
        const drag = pane.compositePreview;
        const cache = pane.compositeSamples;

        if (!drag || drag.key !== planeKey(pane) || cache?.key !== compositeSampleKey(pane) ||
            !cache.complete) return;
        showCompositeCanvas(pane,cache,compositeLimits(pane,cache.parameters,drag.domain,drag.channel,drag.limits));
    }

    // Display the full-resolution composite using its committed parameters.
    function settleComposite(pane) {
        const cache = pane.compositeSamples;

        if (!pane.frame || cache?.key !== compositeSampleKey(pane) || !cache.complete) return false;
        discardCompositeLiveRequests(pane);

        if (!showCompositeCanvas(pane,cache,cache.parameters)) return false;
        pane.frame.CompositeFullResolution = true;
        pane.frameKey = pane.completedKey = planeKey(pane);
        return true;
    }

    // Mount named source planes once and reuse them for subsequent style changes.
    function showCompositeCanvas(pane,cache,parameters) {
        parameters ??= {};

        // Mount once, then let the viewport coalesce full-resolution redraws.
        if (pane.viewport.setRenderParameters(parameters,cache.key)) return true;

        // Named plane descriptors for the viewport. Each carries typed samples and a source revision.
        const planes = Object.fromEntries(Object.entries(cache.planes).map(([name,samples])=>[
            name,{key:name,revision:sourceRevision(pane),samples}
        ]));

        // Reuse one RGBA pixel when the viewport asks for a composite hover value.
        const pixel = new Uint8ClampedArray(4);
        const source = pane.source;
        // Lookup indices and wrapped hues belong to this render mount. Hover reads one
        // pixel directly, without allocating or updating full-plane caches.
        const memo = new WeakMap();
        const paint = pane.frame.RasterPreview ? paintOopsRaster :
            (args,start)=>paintOopsComposite(source,args,start,start === undefined ? memo : undefined);
        const outcome = pane.viewport.showRenderedPlanes({...viewportFrameMetadata(pane,pane.frame),sourceKey:cache.key,
            planes,parameters,render:paint,
            readPixel:({planes,parameters,index})=>{
                paint({planes,parameters,rgba:pixel},index);
                return `RGB (${pixel[0]}, ${pixel[1]}, ${pixel[2]})`;
            }});
        return outcome === "ready";
    }

    component.addEventListener("frame",async event => {
        // Read the serialized MATLAB payload before applying the matching state or render update.
        const data = event.Data;

        // Convert the MATLAB pane number to the browser’s zero-based array index.
        const pane = panes[data.Pane-1];

        // Original render request for the reply. Its identity determines whether the pane can still use it.
        const pending = pane?.inFlight;

        if (!pending || data.Request !== pending.job.request) return;

        try {
            if (!frameIsCurrent(pane,pending)) return;

            // uihtml events may encode MATLAB strings as singleton arrays.
            for (const name of ["LinkKey","ViewportKey","Title","PNG","DisplayDomain","DisplayChannel"]) {
                data[name] = String(data[name] || "");
            }
            const live = pending.job.live;

            if (live && !data.PNG) return;
            pane.message.textContent = data.Message || "";
            const plot = plotSources.has(pane.source);
            pane.image.classList.toggle("object-viewport",pane.source.startsWith("Crop"));
            pane.image.hidden = plot;
            pane.plot.hidden = !plot;

            if (plot) {
                pane.frame = null;
                clearRegions(pane);
                updateTools(pane);

                if (data.Plot && !Array.isArray(data.Plot)) {
                    // Plotly traces and layout returned by MATLAB for this pane.
                    const spec = data.Plot;
                    pane.mountPlot().setSource(pane.source,({revision}) => ({
                        ...spec,
                        interactions:pane.source === "PolarHistogram" ? [] : ["zoom","pan"],
                        // The host resets from the current OOPS spec, including later axes edits.
                        config:{...spec.config,doubleClick:false},
                        lockExportAspectRatio:pane.source === "PolarHistogram",
                        contextActions:["IntensityFit","MidlineScan"].includes(pane.source) ?
                            [{label:"Plot settings…",run:()=>send("configurePlot",pane.source)}] :
                            pane.source === "Swarmplot" ? [{label:"Show summary stats…",run:()=>send("swarmSummary",pane.number)}] : [],
                        traces:list(spec.traces).map(trace=>({...trace,x:plotVector(trace.x),y:plotVector(trace.y)})),
                        // Plotly mutates axis ranges during gestures. Keep the source spec intact.
                        layout:{...structuredClone(spec.layout),uirevision:`${revision}:${data.PlotKey}`}
                    }));
                } else pane.host?.setSource("",undefined);
                pane.completedKey = pending.key;
                return;
            }
            pane.host?.setSource("",undefined);
            pane.mountImage();
            applyViewportDecorationDefaults(pane);
            pane.viewport.setImageRendering(pane.source.startsWith("Crop") ? "pixelated" : "auto");

            const frame = viewportFrameMetadata(pane,data);
            const available = Boolean(data.PNG || data.ScalarLimits);
            const previous = pane.frame;
            const sameSource = previous?.ViewportKey === data.ViewportKey &&
                previous.SourceSize.every((size,i) => size === data.SourceSize[i]);
            const mask = frameMask(data);

            // Reuse the installed alpha image on an upgrade of the same source. Send null
            // for a new unmasked source so the old mask is cleared with the frame.
            const maskOption = sameSource && mask.key === pane.maskKey ? undefined : mask.png;
            let outcome;

            if (data.ScalarLimits) {
                const lut = data.ScalarLUT?.length ? data.ScalarLUT : null;

                if (data.ScalarPlane) {
                    outcome = await pane.viewport.showFrame({...data.ScalarPlane,...frame,
                        samples:String(data.ScalarPlane.samples),sampleType:String(data.ScalarPlane.sampleType),
                        limits:data.ScalarLimits,lut:lut ?? undefined},{type:"scalar",mask:maskOption});
                } else {
                    outcome = pane.viewport.setScalarDisplay({limits:data.ScalarLimits,lut}) ? "ready" : "empty";
                }
            } else if (data.PNG) {
                outcome = await pane.viewport.showFrame({...frame,png:data.PNG},{type:"png",mask:maskOption});
            } else {
                outcome = await pane.viewport.showImage({...frame,message:data.Message});
            }
            if (!frameIsCurrent(pane,pending) || outcome === "stale" || outcome === "error") return;
            if (live) {
                if (outcome === "ready") pane.maskKey = mask.key;
                return;
            }

            pane.viewport.setCompositeAvailable(Boolean(data.CompositeAvailable));
            pane.viewport.updateNavigation(data.Counts,available,data.Indices);

            // Clear app overlays only after the new frame has been presented. The viewport
            // has already installed or cleared the mask as part of that presentation.
            if (!sameSource || data.LinkKey !== getModel().ImageID || !available) clearRegions(pane,false);
            if (data.PNG || data.ScalarPlane) pane.maskKey = mask.key;
            pane.indices = data.Indices;
            pane.composite = Boolean(data.Composite);
            delete data.PNG;
            delete data.ScalarPlane;
            pane.frame = outcome === "ready" ? data : null;
            pane.frameKey = planeKey(pane);
            pane.completedKey = pane.frameKey;

            if (data.CompositeParameters?.Channels) {
                data.CompositeParameters.Channels = list(data.CompositeParameters.Channels).map(entry=>({
                    ...entry,ID:String(entry.ID),Name:String(entry.Name)
                }));
            }
            if (pane.compositeSamples?.key === compositeSampleKey(pane) && data.CompositeParameters) {
                pane.compositeSamples.parameters = data.CompositeParameters;
            }
            prefetchComposite(pane);

            if (pane.frame) renderLayers(pane);
            else updateTools(pane);
        } finally {
            pane.inFlight = null;
            dispatch(pane);
        }
    });

    return {reset,prefetchComposite,discardCompositeLiveRequests,drawCompositePreview,settleComposite};
}

// Copy one or more pixels from planar RGB bytes into an interleaved RGBA buffer.
function paintOopsRaster({planes,rgba},start=0) {
    for (let pixel = start, offset = 0; offset < rgba.length; pixel++, offset += 4) {
        rgba[offset] = planes.Red[pixel];
        rgba[offset+1] = planes.Green[pixel];
        rgba[offset+2] = planes.Blue[pixel];
        rgba[offset+3] = 255;
    }
}

// Normalize a scalar sample using the current display limits. Invalid samples contribute zero.
function compositeUnit(sample,limits) {
    const scaled = (sample-limits[0])/(limits[1]-limits[0]);
    return Number.isFinite(scaled) ? Math.max(0,Math.min(1,scaled)) : 0;
}

// Map an axial angle in radians to one hue cycle.
function compositeHue(angle) {
    if (!Number.isFinite(angle)) return 0;
    const remainder = angle % Math.PI;
    return (remainder < 0 ? remainder+Math.PI : remainder)/Math.PI;
}

// Reuse a transformed plane when its sample buffer and transform parameters still match.
function compositePlane(memo,samples,limits,steps) {
    if (!memo || !samples) return undefined;
    const low = limits?.[0];
    const high = limits?.[1];
    const previous = memo.get(samples);
    if (previous && previous.low === low && previous.high === high && previous.steps === steps) {
        return previous.values;
    }

    // LUT indices are integral. HSV needs double precision to preserve 8-bit rounding.
    const values = steps === undefined ? new Float64Array(samples.length) :
        steps <= 255 ? new Uint8Array(samples.length) : new Uint32Array(samples.length);

    for (let i = 0; i < samples.length; i++) {
        const value = limits ? compositeUnit(samples[i],limits) : compositeHue(samples[i]);
        values[i] = steps === undefined ? value : Math.round(value*steps);
    }
    memo.set(samples,{low,high,steps,values});
    return values;
}

// Match MATLAB scaling, single-precision accumulation, and axial hue conventions.
function paintOopsComposite(source,{planes,parameters,rgba},start=0,memo) {
    if (parameters.Channels) {
        // Only the channel whose limits changed needs new LUT indices. Accumulate the
        // channels in their original order to keep single-precision rounding identical.
        const channels = parameters.Channels.map(({Name,Limits,Map})=>{
            const samples = planes[Name];
            const steps = Map.length-1;
            const indices = compositePlane(memo,samples,Limits,steps);
            let colors = memo?.get(Map);
            if (!colors && memo) {
                colors = Map.map(rgb=>rgb.map(Math.fround));
                memo.set(Map,colors);
            }
            return {samples,limits:Limits,colors:colors ?? Map,steps,indices};
        });

        for (let pixel = start, offset = 0; offset < rgba.length; pixel++, offset += 4) {
            let red = 0, green = 0, blue = 0;

            for (const {samples,limits,colors,steps,indices} of channels) {
                const index = indices ? indices[pixel] : Math.round(compositeUnit(samples[pixel],limits)*steps);
                const color = colors[index];
                red = Math.fround(red+Math.fround(color[0]));
                green = Math.fround(green+Math.fround(color[1]));
                blue = Math.fround(blue+Math.fround(color[2]));
            }
            rgba[offset] = Math.round(Math.min(red,1)*255);
            rgba[offset+1] = Math.round(Math.min(green,1)*255);
            rgba[offset+2] = Math.round(Math.min(blue,1)*255);
            rgba[offset+3] = 255;
        }
        return;
    }

    const {Intensity,Order,Azimuth} = planes;
    const {IntensityLimits,OrderLimits,Map:map} = parameters;

    if (source === "AzimuthOrderIntensityHSV") {
        // Hue never depends on contrast. Each of the other two planes is rebuilt only
        // when its own limits change.
        const hues = compositePlane(memo,Azimuth);
        const orders = compositePlane(memo,Order,OrderLimits);
        const intensities = compositePlane(memo,Intensity,IntensityLimits);

        for (let pixel = start, offset = 0; offset < rgba.length; pixel++, offset += 4) {
            const intensity = intensities ? intensities[pixel] : compositeUnit(Intensity[pixel],IntensityLimits);
            const order = orders ? orders[pixel] : compositeUnit(Order[pixel],OrderLimits);
            const angle = hues ? hues[pixel] : compositeHue(Azimuth[pixel]);
            rgba[offset] = Math.round(255*oopsHueComponent(angle,order,intensity,5));
            rgba[offset+1] = Math.round(255*oopsHueComponent(angle,order,intensity,3));
            rgba[offset+2] = Math.round(255*oopsHueComponent(angle,order,intensity,1));
            rgba[offset+3] = 255;
        }
        return;
    }

    // Intensity-weighted sources reuse the order or azimuth LUT indices when
    // only the intensity weighting changes.
    const steps = map.length-1;
    const indices = compositePlane(memo,Order ?? Azimuth,Order ? OrderLimits : undefined,steps);

    for (let pixel = start, offset = 0; offset < rgba.length; pixel++, offset += 4) {
        const intensity = compositeUnit(Intensity[pixel],IntensityLimits);
        const index = indices ? indices[pixel] : Math.round(steps*(Order ?
            compositeUnit(Order[pixel],OrderLimits) : compositeHue(Azimuth[pixel])));
        const color = map[index];
        rgba[offset] = Math.round(255*intensity*color[0]);
        rgba[offset+1] = Math.round(255*intensity*color[1]);
        rgba[offset+2] = Math.round(255*intensity*color[2]);
        rgba[offset+3] = 255;
    }
}

// Evaluate one RGB component of the axial HSV representation.
function oopsHueComponent(hue,saturation,value,phase) {
    // Position within the six hue sectors, shifted by the selected RGB component’s phase.
    const k = (phase+6*hue)%6;
    return value*(1-saturation*Math.max(0,Math.min(k,4-k,1)));
}
