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

const image5DBlendModes = ["alpha","additive","intensity-weighted","hsv","difference","screen"];

/** Build a renderer with per-channel transforms that survive display edits. */
function createImage5DBlend(blend) {
    if (!image5DBlendModes.includes(blend)) throw new RangeError("Unknown Image5D blend mode.");
    const transforms = new Map();
    const ramp = Array.from({length:256},(_,index) => index/255);
    const gray = ramp.map(value => [value,value,value]);
    const defaultLimits = [0,1];

    function unit(value, limits = defaultLimits) {
        if (!Number.isFinite(value) || limits[0] === limits[1]) return 0;
        return Math.min(1,Math.max(0,(value-limits[0])/(limits[1]-limits[0])));
    }

    function samplesFor(planes, name) {
        if (!Object.hasOwn(planes,name)) throw new RangeError(`Unknown Image5D plane: ${name}`);
        return planes[name];
    }

    function palette(spec) {
        const validColor = color => Array.isArray(color) && color.length === 3 &&
            color.every(value => Number.isFinite(value) && value >= 0 && value <= 1);
        if (spec.lut !== undefined) {
            if (!Array.isArray(spec.lut) || !spec.lut.length || !spec.lut.every(validColor)) {
                throw new RangeError("A blend LUT must contain RGB rows in [0, 1].");
            }
            return spec.lut;
        }
        if (spec.color !== undefined) {
            if (!validColor(spec.color)) throw new RangeError("A blend color must be an RGB triple in [0, 1].");
            return ramp.map(value => spec.color.map(component => component*value));
        }
        return gray;
    }

    function limitsOf(spec) {
        const limits = spec.limits ?? defaultLimits;
        if (limits.length !== 2 || !limits.every(Number.isFinite) || limits[0] > limits[1]) {
            throw new RangeError("Blend limits must have finite, nondecreasing endpoints.");
        }
        return limits;
    }

    function mapped(planes, spec, slot) {
        const input = samplesFor(planes,spec.plane);
        const [low,high] = limitsOf(spec);
        const lut = palette(spec);
        const last = lut.length-1;
        const previous = transforms.get(slot);
        let indices = previous?.indices;
        if (!previous || previous.input !== input || previous.low !== low ||
            previous.high !== high || previous.last !== last) {
            const Index = last <= 255 ? Uint8Array : Uint32Array;
            const limits = [low,high];
            indices = Index.from(input,value => Math.round(unit(value,limits)*last));
            transforms.set(slot,{input,low,high,last,indices});
        }
        return (index,component) => lut[indices[index]][component];
    }

    function layer(planes, spec, slot) {
        if (!spec.rgb) return mapped(planes,spec,slot);
        if (spec.rgb.length !== 3) throw new RangeError("An RGB layer must name three planes.");
        const components = spec.rgb.map(name => samplesFor(planes,name));
        const limits = limitsOf(spec);
        return (index,component) => unit(components[component][index],limits);
    }

    function normalized(planes, spec, slot, wrap = false) {
        const input = samplesFor(planes,spec.plane);
        const [low,high] = limitsOf(spec);
        const previous = transforms.get(slot);
        if (previous?.input === input && previous.low === low && previous.high === high) return previous.values;
        const limits = [low,high];
        const values = Float64Array.from(input,value => {
            if (!wrap) return unit(value,limits);
            const t = (value-low)/(high-low);
            return Number.isFinite(t) ? t-Math.floor(t) : 0;
        });
        transforms.set(slot,{input,low,high,values});
        return values;
    }

    function componentReader(planes, p) {
        switch (blend) {
            case "alpha": {
                const foreground = layer(planes,p.foreground,"foreground");
                const background = layer(planes,p.background,"background");
                const alpha = p.alpha == null ? undefined : samplesFor(planes,p.alpha);
                const opacity = unit(p.opacity ?? 1);
                return (i,c) => {
                    const a = alpha ? unit(alpha[i]) : opacity;
                    return foreground(i,c)*a + background(i,c)*(1-a);
                };
            }
            case "additive":
            case "screen": {
                const specs = Array.isArray(p.channels) ? p.channels : p.channels ? [p.channels] : [];
                if (!specs.length) throw new RangeError("Supply at least one Image5D blend channel.");
                const channels = specs.map((spec,index) => mapped(planes,spec,index));
                // Drop transforms for channels removed from this mount.
                for (const key of transforms.keys()) if (key >= channels.length) transforms.delete(key);
                if (blend === "additive") return (i,c) => {
                    // Keep one float32 addition per channel in input order.
                    let total = 0;
                    for (const channel of channels) total = Math.fround(total+Math.fround(channel(i,c)));
                    return total;
                };
                return (i,c) => {
                    let remaining = 1;
                    for (const channel of channels) remaining *= 1-channel(i,c);
                    return 1-remaining;
                };
            }
            case "intensity-weighted": {
                const color = mapped(planes,p.color,"color");
                const weight = normalized(planes,p.weight,"weight");
                return (i,c) => color(i,c)*weight[i];
            }
            case "hsv": {
                const hue = normalized(planes,p.h,"hue",true);
                const saturation = normalized(planes,p.s,"saturation");
                const value = normalized(planes,p.v,"value");
                const phases = [5,3,1];
                return (i,c) => {
                    const k = (phases[c]+6*hue[i])%6;
                    return value[i]*(1-saturation[i]*Math.max(0,Math.min(k,4-k,1)));
                };
            }
            case "difference": {
                const a = samplesFor(planes,p.a);
                const b = samplesFor(planes,p.b);
                const lut = palette(p);
                const last = lut.length-1;
                const limits = limitsOf(p);
                // Typed-array indexing returns Numbers, so unsigned inputs never saturate.
                return (i,c) => lut[Math.round(unit(Math.abs(a[i]-b[i]),limits)*last)][c];
            }
        }
    }

    return ({ planes,parameters,rgba }) => {
        const component = componentReader(planes,parameters);
        for (let i=0,offset=0; offset<rgba.length; i++,offset+=4) {
            for (let c=0;c<3;c++) rgba[offset+c] = Math.round(255*unit(component(i,c)));
            rgba[offset+3] = 255;
        }
    };
}

function image5DBlendReadout({samples}) {
    return Object.entries(samples).map(([name,value]) => `${name}: ${value}`).join(" · ");
}
