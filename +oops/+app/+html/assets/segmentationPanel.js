/* Object-Oriented Polarization Software (OOPS)
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
// Build the mask recipe controls and connect slider previews to the active image.
function createSegmentationPanel(root,send,preview,restore) {
    const find = suffix => root.querySelector("#segmentation-"+suffix);
    const algorithm = find("algorithm");
    const connectivity = find("connectivity");
    const adjustments = find("adjustments");
    const status = find("status");
    const reset = find("reset");

    // Find the number fields bound to common object-filtering parameters.
    // Controls whose data-filter keys identify fields in the segmentation settings.
    const filters = [...root.querySelectorAll("[data-filter]")];
    const algorithmDropdown = createHTMLDropdown(algorithm,"Algorithm");
    const connectivityDropdown = createHTMLDropdown(connectivity,"Connectivity");

    // Keep the current recipe, active image ID, and latest drag edit waiting for the preview
    // timer.
    let settings, image = "", timer, pending;

    // Memoize the parameter definition list so switching images does not rebuild identical
    // controls.
    let catalogKey = "";

    // Address a segmentation edit to the active image and algorithm.
    function action(name,value) {
        return {name,value,image,algorithm:String(settings.Algorithm)};
    }

    // Clear the pending slider preview before applying a committed change.
    function clearPreview() {
        clearTimeout(timer);
        timer = undefined;
        pending = undefined;
    }

    // Send the chosen segmentation value to the model.
    function commit(name,value) {
        clearPreview();
        send("segmentationEdit",action(name,value));
    }

    // Throttle drag updates before rendering temporary mask previews.
    function queuePreview(name,value) {
        pending = action(name,value);

        if (timer !== undefined) return;
        timer = setTimeout(()=>{
            // Read the newest drag value before clearing the scheduled preview slot.
            // Most recent parameter edit waiting to be sent, including the image it targets.
            const edit = pending;
            clearPreview();
            preview(edit);
        },40);
    }

    algorithm.onchange = ()=>commit("Algorithm",algorithm.value);
    connectivity.onchange = ()=>commit("Connectivity",Number(connectivity.value));
    reset.onclick = ()=>commit("Automatic",[]);

    for (const input of filters) {
        input.onchange = ()=>{
            // Validate the numeric edit before forwarding the filter name and value to MATLAB.
            const value = Number(input.value);

            // Use the data attribute to find the corresponding field in the published settings.
            const name = input.dataset.filter;

            if (!input.value.trim() || !Number.isSafeInteger(value) || value < Number(input.dataset.min)) {
                input.value = settings[name];
                return;
            }
            commit(name,value);
        };
    }

    // Create the appropriate field or slider from the algorithm parameter definition.
    function parameterControl(parameter) {
        // Create a control row for the adjustable algorithm parameter and its current value.
        const row = document.createElement("div");
        row.className = "display-fields";

        // Associate the label with the range input’s generated ID.
        const caption = document.createElement("label");

        // Set the slider’s range from the algorithm parameter definition.
        const slider = document.createElement("input");
        slider.type = "range";
        slider.id = "segmentation-parameter-"+parameter.Name;
        slider.min = parameter.Limits[0];
        slider.max = parameter.Limits[1];
        slider.step = "any";
        slider.value = parameter.Value;
        slider.disabled = !settings.Ready;
        caption.htmlFor = slider.id;
        caption.textContent = parameter.Label+(settings.Ready ? " ("+settings.Mode+")" : "");
        const controls = document.createElement("div");
        controls.className = "settings-input";
        const input = document.createElement("input");
        input.type = "text";
        input.inputMode = "decimal";
        input.setAttribute("aria-label",parameter.Label+" value");
        input.disabled = slider.disabled;
        input.value = Number(slider.value).toFixed(2);
        slider.oninput = ()=>{
            input.value = Number(slider.value).toFixed(2);
            queuePreview(String(parameter.Name),Number(slider.value));
        };
        slider.onchange = ()=>commit(String(parameter.Name),Number(slider.value));
        slider.onpointercancel = ()=>{
            clearPreview();
            slider.value = parameter.Value;
            input.value = Number(slider.value).toFixed(2);
            restore();
        };
        input.onchange = ()=>{
            // Validate the numeric edit before forwarding the filter name and value to MATLAB.
            const value = Number(input.value);

            if (!input.value.trim() || !Number.isFinite(value) || value < Number(slider.min) || value > Number(slider.max)) {
                input.value = Number(slider.value).toFixed(2);
                return;
            }
            commit(String(parameter.Name),value);
        };
        controls.append(slider,input);
        row.append(caption,controls);
        return row;
    }

    return {
        update(next,imageID) {
            clearPreview();
            settings = next;
            image = imageID;

            if (!settings) return;

            // Algorithm definitions serialized to detect changes in the available choices.
            const key = JSON.stringify(settings.Algorithms);

            if (key !== catalogKey) {
                catalogKey = key;
                algorithm.replaceChildren(...settings.Algorithms.map(entry=>new Option(entry.Name,entry.ID)));
            }
            algorithm.value = settings.Algorithm;
            connectivity.value = settings.Connectivity;
            algorithmDropdown.refresh();
            connectivityDropdown.refresh();

            for (const input of filters) input.value = settings[input.dataset.filter];

            // Current algorithm parameters normalized to an array for rendering.
            const parameters = Array.isArray(settings.Parameters) ? settings.Parameters : [settings.Parameters];
            adjustments.replaceChildren(...parameters.map(parameterControl));
            adjustments.hidden = status.hidden = reset.hidden = !parameters.length;
            status.textContent = settings.Status;
            reset.disabled = !settings.Ready;
        }
    };
}
