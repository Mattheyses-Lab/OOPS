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

/**
 * Coordinate the image portion of an Image5D workspace. The app provides
 * rendered previews, named sample planes, display parameters and pixel rules.
 * Use one adapter per workspace and one presentation handle per viewport.
 */
function createImage5DAdapter({ requestBlock, foregroundBusy = () => false, onError = () => {} } = {}) {
    const mounts = new Set();
    const shared = new Map();
    let scope;
    let owner;

    function valid(state) {
        return !state.canceled && state.isCurrent();
    }

    // Match the reference scheduler: one owner until completion, yielding
    // between blocks whenever the app has foreground requests to service.
    function schedule(state, delay = 8) {
        state.timer = setTimeout(async () => {
            if (!valid(state)) { cancel(state); return; }
            if (owner && !valid(owner)) cancel(owner);
            if ((owner && owner !== state) || foregroundBusy() || [...mounts].some(mount => mount.busy)) {
                schedule(state);
                return;
            }
            owner = state;
            try {
                if (!state.missing) {
                    if (scope !== state.scope) {
                        shared.clear();
                        scope = state.scope;
                    }
                    state.missing = Object.keys(state.identities).filter(name => {
                        const identity = state.identities[name];
                        const cached = identity == null ? undefined : shared.get(identity);
                        if (!cached || cached.width !== state.width || cached.height !== state.height) return true;
                        state.samples[name] = cached.samples;
                        return false;
                    });
                }
                if (state.missing.length) {
                    const row = state.row;
                    const block = await requestBlock({ ...state.request, row, names:state.missing.slice() },state.controller.signal);
                    if (!valid(state)) { cancel(state); return; }
                    if (!block?.planes) { cancel(state); return; }
                    appendBlock(state,block);
                    if (state.row <= state.height) {
                        schedule(state);
                        return;
                    }
                    for (const name of state.missing) {
                        const identity = state.identities[name];
                        if (identity != null) shared.set(identity,{
                            width:state.width, height:state.height, samples:state.samples[name]
                        });
                    }
                }
                owner = undefined;
                state.complete = true;
                if (state.shouldUpgrade?.() !== false) state.mount();
            } catch (error) {
                if (valid(state)) onError(error);
                cancel(state);
            }
        },delay);
    }

    function appendBlock(state, { planes, nextRow }) {
        const rows = nextRow-state.row;
        if (!Number.isSafeInteger(nextRow) || rows < 1 || nextRow > state.height+1 ||
            Object.keys(planes).length !== state.missing.length) {
            throw new RangeError("Unexpected Image5D sample block bounds.");
        }
        for (const name of state.missing) {
            const record = planes[name];
            if (!record || record.sourceSize[0] !== state.width || record.sourceSize[1] !== rows) {
                throw new RangeError("Image5D sample block dimensions do not match the request.");
            }
            const values = scalarPlaneSamples(String(record.samples),String(record.sampleType),state.width*rows);
            state.samples[name] ??= new values.constructor(state.width*state.height);
            if (state.samples[name].constructor !== values.constructor) {
                throw new TypeError("Image5D sample type changed during transfer.");
            }
            state.samples[name].set(values,(state.row-1)*state.width);
        }
        state.row = nextRow;
    }

    function cancel(state) {
        if (!state || state.canceled) return;
        state.canceled = true;
        state.controller.abort();
        clearTimeout(state.timer);
        if (owner === state) owner = undefined;
    }

    function attach(viewport) {
        let transfer;
        let direct;
        let generation = 0;
        let disposed = false;
        let latest;
        let queued;
        let inFlight;

        function invalidateTransfer() {
            generation++;
            cancel(transfer);
            transfer = undefined;
            direct = undefined;
        }

        function invalidate() {
            invalidateTransfer();
            latest = queued = undefined;
            viewport.cancelPresentation();
        }

        // Keep only the newest queued foreground job. A completed live
        // preview can paint while a newer live edit targets the same source.
        async function dispatch() {
            if (inFlight || !queued) return;
            const pending = queued;
            queued = undefined;
            if (pending.job.isCurrent?.() === false) return;
            inFlight = pending;
            const current = () => !disposed && pending.job.isCurrent?.() !== false &&
                (latest === pending || (latest?.job.key === pending.job.key && latest.job.live && pending.job.live));
            try {
                const reply = await pending.fetch(pending.job);
                if (current()) await pending.receive(reply,current);
            } catch (error) {
                if (current()) onError(error);
            } finally {
                inFlight = undefined;
                dispatch();
            }
        }

        function mountProgressive(state) {
            const { frame, browser, samples } = state;
            if (queued?.job.live) queued = undefined;
            if (latest?.job.live) latest = undefined;
            let status;
            if (browser.type === "scalar") {
                status = viewport.showScalarPlane({ ...frame,...browser.frame,...state.parameters,samples:samples.Scalar });
            } else {
                const planes = Object.fromEntries(Object.entries(samples).map(([name,samples]) =>
                    [name,{ key:name, revision:state.scope, samples }]));
                status = viewport.showRenderedPlanes({ ...frame,...browser.frame,sourceKey:state.key,
                    file:frame.file ?? state.key,sourceSize:frame.sourceSize,planes,parameters:state.parameters });
            }
            state.mounted = status === "ready";
            if (state.mounted) state.onUpgrade?.();
        }

        function upgrade() {
            if (!transfer?.complete || !valid(transfer)) return false;
            if (!transfer.mounted) mountProgressive(transfer);
            return transfer.mounted;
        }

        return {
            get busy() { return Boolean(inFlight || queued); },
            enqueue(job,fetch,receive) {
                if (disposed) return;
                latest = queued = { job,fetch,receive };
                dispatch();
            },
            /**
             * Submit a direct frame or a capped preview plus a progressive
             * source descriptor. Reusing the same scope/key preserves transfer.
             */
            async present({ mode = "matlab-direct", frame, mask, browser, progressive } = {}) {
                if (disposed || progressive?.isCurrent?.() === false) return "stale";
                if (!["matlab-direct","browser-direct","browser-progressive"].includes(mode)) {
                    throw new TypeError("Unknown Image5D presentation mode.");
                }
                if (mode === "browser-progressive" && (!requestBlock || !progressive || !browser)) {
                    throw new TypeError("Progressive presentation requires browser and sample source descriptors.");
                }
                if (progressive && (typeof progressive.scope !== "string" || typeof progressive.key !== "string" ||
                    !Object.keys(progressive.identities ?? {}).length)) {
                    throw new TypeError("Progressive presentation requires a scope, key and named sample planes.");
                }
                const reusable = mode === "browser-progressive" && transfer && valid(transfer) &&
                    transfer.scope === progressive.scope && transfer.key === progressive.key &&
                    transfer.width === frame.sourceSize[0] && transfer.height === frame.sourceSize[1];
                if (!reusable) invalidateTransfer();
                const revision = ++generation;
                const progressiveFrame = mode === "browser-progressive" ?
                    { ...frame,file:frame.file ?? progressive.key } : frame;
                // Direct MATLAB frames keep the legacy message-only path. Mask
                // changes and prepared scalar/rendered frames use atomic presentation.
                let status;
                if (mode === "browser-direct") {
                    status = await viewport.showFrame({ ...frame,...browser.frame },{ type:browser.type,mask });
                } else if ((mode === "matlab-direct" && mask === undefined) || !progressiveFrame.png) {
                    status = await viewport.showImage(progressiveFrame);
                } else {
                    status = await viewport.showFrame(progressiveFrame,{ mask });
                }
                if (generation !== revision || status === "stale" || progressive?.isCurrent?.() === false) return "stale";
                if (status !== "ready") return status;
                if (mode === "browser-direct") {
                    direct = { type:browser.type,sourceKey:browser.frame.sourceKey ?? frame.sourceKey };
                }
                if (mode !== "browser-progressive") return status;
                const parameters = browser.parameters ?? browser.frame?.parameters;
                if (reusable) {
                    Object.assign(transfer,{ frame:progressiveFrame,browser,parameters,
                        shouldUpgrade:progressive.shouldUpgrade,onUpgrade:progressive.onUpgrade });
                    if (transfer.complete && transfer.shouldUpgrade?.() !== false) mountProgressive(transfer);
                    return status;
                }
                const [width,height] = validatedPlaneSize(frame.sourceSize);
                const state = {
                    frame:progressiveFrame,browser,parameters,width,height,row:1, samples:Object.create(null),
                    scope:progressive.scope,key:progressive.key,identities:progressive.identities,
                    request:progressive.request,isCurrent:progressive.isCurrent ?? (() => true),
                    shouldUpgrade:progressive.shouldUpgrade,onUpgrade:progressive.onUpgrade,controller:new AbortController()
                };
                state.mount = () => mountProgressive(state);
                transfer = state;
                schedule(state,300);
                return status;
            },

            // A late capped drag reply must never replace the full-resolution canvas.
            preview(frame, mask) {
                if (disposed || !transfer || !valid(transfer) || transfer.complete ||
                    (frame.file ?? transfer.key) !== transfer.frame.file) return Promise.resolve("stale");
                return viewport.showFrame({ ...frame,file:transfer.frame.file },{mask});
            },

            // Store the latest drag value even before all samples have arrived.
            // A false return lets the app request its MATLAB-rendered drag preview.
            update(parameters) {
                if (direct) return direct.type === "scalar" ? viewport.setScalarDisplay(parameters) :
                    viewport.setRenderParameters(parameters,direct.sourceKey);
                if (!transfer || !valid(transfer)) return false;
                transfer.parameters = parameters;
                if (!transfer.mounted) return upgrade();
                return transfer.browser.type === "scalar" ? viewport.setScalarDisplay(parameters) :
                    viewport.setRenderParameters(parameters,transfer.key);
            },
            upgrade,
            invalidate,
            dispose() {
                disposed = true;
                invalidate();
                mounts.delete(this);
            }
        };
    }

    return {
        attach(viewport) {
            const handle = attach(viewport);
            mounts.add(handle);
            return handle;
        },
        reset() {
            for (const mount of mounts) mount.invalidate();
            shared.clear();
            scope = undefined;
        }
    };
}

/**
 * Cache the last channel transform for each typed plane in one render mount.
 * Keys describe the app's normalization limits, quantization and other inputs.
 * Hover callbacks can evaluate just the requested sample with the same math.
 */
function createImage5DTransformCache() {
    const transforms = new WeakMap();
    return (samples,key,transform) => {
        const previous = transforms.get(samples);
        if (previous?.key === key) return previous.values;
        const values = transform(samples);
        transforms.set(samples,{ key,values });
        return values;
    };
}
