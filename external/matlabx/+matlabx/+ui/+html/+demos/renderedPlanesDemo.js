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


function setup(component) {
    const sourceSelect = document.querySelector("#blend-source");
    const sourceDropdown = createHTMLDropdown(sourceSelect,"Source");
    const blend = document.querySelector("#blend");
    const blendValue = document.querySelector("#blend-value");
    const status = document.querySelector("#blend-status");
    const width = 640;
    const height = 420;
    let frames = 0;

    const viewport = createImageViewport(document.querySelector("#blend-viewport"),undefined,undefined,undefined,{
        onOutput:request => component.sendEventToMATLAB("graphicOutput",request),
        onOutputError:error => { status.textContent = error.message; }
    });

    function render({ planes,parameters,rgba }) {
        const { first, second } = planes;
        const weight = parameters.blend;
        for (let i=0, j=0; i<first.length; i++, j+=4) {
            const a = first[i]/257*(1-weight);
            const b = second[i]*255*weight;
            rgba[j] = a;
            rgba[j+1] = (a+b)/2;
            rgba[j+2] = b;
            rgba[j+3] = 255;
        }
        status.textContent = `Canvas redraws: ${++frames}`;
    }

    function readPixel({ planes,index }) {
        return `A ${planes.first[index]} · B ${planes.second[index].toFixed(3)}`;
    }

    // Make a source-sized alpha mask and an editable SVG boundary.
    const mask = document.createElement("canvas");
    mask.width = width;
    mask.height = height;
    const context = mask.getContext("2d");
    context.ellipse(width/2,height/2,width*0.44,height*0.43,0,0,2*Math.PI);
    context.fill();
    const maskPNG = mask.toDataURL("image/png").split(",")[1];
    const outline = Array.from({ length:64 },(_,i) => {
        const angle = 2*Math.PI*i/64;
        return [width/2+width*0.35*Math.cos(angle),height/2+height*0.34*Math.sin(angle)];
    });

    function displayParameters() {
        blendValue.value = blend.value + "%";
        return { blend:blend.valueAsNumber/100 };
    }

    function loadSource() {
        const sourceKey = sourceSelect.value;
        const first = new Uint16Array(width*height);
        const second = new Float32Array(width*height);
        // A plane changes only on source selection. Dragging sends parameters alone.
        for (let y=0,i=0; y<height; y++) {
            for (let x=0; x<width; x++,i++) {
                const u = x/width;
                const v = y/height;
                first[i] = 65535*(0.5+0.5*Math.sin(sourceKey === "rings"
                    ? 45*Math.hypot(u-.5,v-.5) : 30*u+15*v));
                second[i] = sourceKey === "rings" ? u : 0.5+0.5*Math.cos(28*v-16*u);
            }
        }
        frames = 0;
        viewport.showRenderedPlanes({
            sourceKey,
            sourceSize:[width,height],
            planes:{
                first:{key:"first",revision:1,samples:first},
                second:{key:"second",revision:1,samples:second}
            },
            name:sourceSelect.selectedOptions[0].textContent,
            parameters:displayParameters(),
            render,readPixel
        });
        viewport.roi.setBoundaries([{ id:"outline",points:outline,stroke:"#fff" }]);
        viewport.setMask(maskPNG).catch(error => { status.textContent = error.message; });
    }

    sourceSelect.addEventListener("change",loadSource);
    blend.addEventListener("input",() => viewport.setRenderParameters(displayParameters(),sourceSelect.value));
    loadSource();
    window.addEventListener("pagehide",() => {
        sourceDropdown.dispose();
        viewport.dispose();
    },{ once:true });
}
