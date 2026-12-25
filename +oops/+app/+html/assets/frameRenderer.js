/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

// Map OOPS frame replies and live edits to MATLABX viewport presentations.
function createOopsFrameRenderer({component,panes,send,getModel,isVisible,planeKey,sourceRevision,
    compositeSampleKey,compositeLimits,viewportFrameMetadata,renderLayers,frameIsCurrent,plotSources,
    clearRegions,updateTools,list,plotVector,applyViewportDecorationDefaults,frameMask,dispatch}) {
    // The bridge correlates replies with the originating block request. The adapter
    // owns the transfer schedule, decoded buffers, and cache of equivalent planes.
    const blocks = new Map();
    let blockID = 0;
    const adapter = createImage5DAdapter({
        foregroundBusy:()=>panes.some(pane=>pane.inFlight || pane.queued),
        onError:error=>send("workspaceError",error.message),
        requestBlock:(request,signal)=>new Promise(resolve=>{
            const id = String(++blockID);
            function finish(reply) {
                blocks.delete(id);
                signal.removeEventListener("abort",abort);
                resolve(reply);
            }
            const abort = ()=>finish();
            blocks.set(id,finish);
            signal.addEventListener("abort",abort,{once:true});
            send("compositePrefetch",{...request,key:id});
        })
    });
    component.addEventListener("compositePrefetch",event=>{
        const data = event.Data;
        blocks.get(String(data.Key))?.({planes:data.Planes,nextRow:data.NextRow});
    });

    function reset() {
        adapter.reset();
        for (const pane of panes) pane.sampleKey = null;
    }

    function sampleIdentities(data,source) {
        // Standalone order and derived order share the same float32 plane.
        // All other raster and channel samples here are pane-local.
        if (data.ScalarPreview) return {Scalar:source === "Order" ? "Order" : null};
        if (data.RasterPreview) return {Red:null,Green:null,Blue:null};
        const parameters = data.CompositeParameters;
        if (parameters.Channels) {
            return Object.fromEntries(parameters.Channels.map(({Name})=>[Name,null]));
        }
        const identities = {Intensity:"DerivedIntensity"};
        if (source !== "IntensityWeightedAzimuth") identities.Order = "Order";
        if (source !== "IntensityWeightedOrder") {
            identities.Azimuth = "AxialAzimuth";
        }
        return identities;
    }

    function discardCompositeLiveRequests(pane) {
        if (pane.queued?.job.live) pane.queued = null;
        if (pane.latest?.job.live) pane.latest = null;
    }

    function drawCompositePreview(pane) {
        const drag = pane.compositePreview;
        if (!drag || drag.key !== planeKey(pane) || pane.sampleKey !== compositeSampleKey(pane)) return false;
        const parameters = compositeLimits(pane,pane.frame.CompositeParameters,drag.domain,drag.channel,drag.limits);
        return pane.presentation.update(blendSpec(pane.source,parameters).parameters);
    }

    function settleComposite(pane) {
        if (!pane.frame?.CompositeParameters || pane.sampleKey !== compositeSampleKey(pane)) return false;
        const {parameters} = blendSpec(pane.source,pane.frame.CompositeParameters);
        if (!pane.presentation.update(parameters)) return false;
        discardCompositeLiveRequests(pane);
        pane.frameKey = pane.completedKey = planeKey(pane);
        return true;
    }

    function presentProgressive(pane,data,frame,mask,pending) {
        const key = compositeSampleKey(pane,data.Indices,Boolean(data.Composite));
        const image = getModel().ImageID;
        const revision = sourceRevision(pane);
        const source = pane.source;
        const browser = data.ScalarPreview
            ? {type:"scalar",parameters:{limits:data.ScalarPreview.Limits,lut:data.ScalarPreview.LUT}}
            : data.RasterPreview
                ? {type:"rendered",frame:{render:paintOopsRaster,readPixel:({samples})=>
                    `RGB (${samples.Red}, ${samples.Green}, ${samples.Blue})`}}
                : {type:"rendered",frame:blendSpec(source,data.CompositeParameters)};
        pane.sampleKey = key;
        return pane.presentation.present({
            mode:"browser-progressive",frame:{...frame,png:data.PNG},mask,browser,
            progressive:{
                scope:JSON.stringify([image,getModel().Revision]),key,
                identities:sampleIdentities(data,source),
                request:{pane:pane.number,image,revision,source,indices:data.Indices,
                    objectRevision:getModel().ObjectRevision},
                isCurrent:()=>isVisible(pane.number) && getModel()?.ImageID === image &&
                    (key === compositeSampleKey(pane) || (pane.inFlight === pending && frameIsCurrent(pane,pending))),
                onUpgrade:()=>{
                    discardCompositeLiveRequests(pane);
                    if (data.ScalarPreview) {
                        data.ScalarLimits = data.ScalarPreview.Limits;
                        data.ScalarLUT = data.ScalarPreview.LUT;
                        delete data.ScalarPreview;
                        if (pane.frame === data) renderLayers(pane);
                    }
                }
            }
        });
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
                pane.presentation?.invalidate();
                pane.sampleKey = null;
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
            pane.presentation ??= adapter.attach(pane.viewport);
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

            if (data.CompositeParameters?.Channels) {
                data.CompositeParameters.Channels = list(data.CompositeParameters.Channels).map(entry=>({
                    ...entry,ID:String(entry.ID),Name:String(entry.Name)
                }));
            }
            if (live) {
                outcome = pane.sampleKey === compositeSampleKey(pane) && !pending.job.segmentation
                    ? await pane.presentation.preview({...frame,png:data.PNG},maskOption)
                    : await pane.viewport.showFrame({...frame,png:data.PNG},{mask:maskOption});
            } else if (data.ScalarPreview || data.RasterPreview || data.CompositeParameters) {
                outcome = await presentProgressive(pane,data,frame,maskOption,pending);
            } else if (data.ScalarLimits) {
                const lut = data.ScalarLUT?.length ? data.ScalarLUT : null;
                if (data.ScalarPlane) {
                    pane.sampleKey = null;
                    outcome = await pane.presentation.present({mode:"browser-direct",frame,mask:maskOption,
                        browser:{type:"scalar",frame:{...data.ScalarPlane,
                            samples:String(data.ScalarPlane.samples),sampleType:String(data.ScalarPlane.sampleType),
                            limits:data.ScalarLimits,lut:lut ?? undefined}}});
                } else {
                    outcome = pane.viewport.setScalarDisplay({limits:data.ScalarLimits,lut}) ? "ready" : "empty";
                }
            } else {
                pane.sampleKey = null;
                outcome = await pane.presentation.present({
                    frame:{...frame,png:data.PNG,message:data.Message},mask:maskOption
                });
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

            if (pane.frame) renderLayers(pane);
            else updateTools(pane);
        } finally {
            pane.inFlight = null;
            dispatch(pane);
        }
    });

    return {reset,discardCompositeLiveRequests,drawCompositePreview,settleComposite};
}

// Map OOPS source roles to MATLABX blend descriptors. Channel IDs stay in the
// OOPS parameter record so a display edit can target just one channel.
function blendSpec(source,{Channels,IntensityLimits,OrderLimits,Map}) {
    if (Channels) return {blend:"additive",parameters:{
        channels:Channels.map(({Name,Limits,Map})=>({plane:Name,limits:Limits,lut:Map}))
    }};
    const intensity = {plane:"Intensity",limits:IntensityLimits};
    const order = {plane:"Order",limits:OrderLimits};
    if (source === "AzimuthOrderIntensityHSV") return {blend:"hsv",parameters:{
        h:{plane:"Azimuth"},s:order,v:intensity
    },readPixel:({samples})=>image5DBlendReadout({
        samples:{...samples,Azimuth:samples.Azimuth*180}
    })};
    const color = source === "IntensityWeightedOrder" ? order : {plane:"Azimuth"};
    return {blend:"intensity-weighted",parameters:{color:{...color,lut:Map},weight:intensity},
        readPixel:({samples})=>source === "IntensityWeightedOrder" ? samples.Order : samples.Azimuth*180};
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
