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


// Render the same property tree in the sidebar and the inspector window.
function renderImageInspector(container, nodes) {
    container.replaceChildren();
    const entries = Array.isArray(nodes) ? nodes : nodes ? [nodes] : [];
    for (const node of entries) {
        if (node.Children?.length) {
            const details = document.createElement("details");
            const title = document.createElement("summary");
            const body = document.createElement("div");
            title.textContent = node.Label;
            body.className = "inspector-children";
            renderImageInspector(body,node.Children);
            details.append(title,body);
            container.append(details);
        } else {
            const row = document.createElement("div");
            const value = document.createElement("span");
            row.className = "inspector-value";
            if (node.Label) {
                const title = document.createElement("strong");
                title.textContent = node.Label;
                row.append(title);
            }
            value.textContent = node.Text || "—";
            row.append(value);
            container.append(row);
        }
    }
    if (!entries.length) container.textContent = "No information available.";
}

function renderImageInspectorSections(data) {
    renderImageInspector(document.getElementById("image-properties-tree"),data.Properties);
    renderImageInspector(document.getElementById("image-metadata-tree"),data.Metadata);
    document.getElementById("image-properties").open = data.Section !== "metadata";
    document.getElementById("image-metadata").open = data.Section === "metadata";
}

// Show an expandable image information tree in a modal within the current window.
function showImageInspectorDialog(title, nodes) {
    const dialog = document.createElement("dialog");
    dialog.className = "html-inspector-dialog";
    dialog.setAttribute("aria-label",title);
    dialog.innerHTML = `
        <h2></h2>
        <div class="image-inspector"></div>
        <form method="dialog" class="export-dialog-actions"><button autofocus>Close</button></form>`;
    dialog.querySelector("h2").textContent = title;
    renderImageInspector(dialog.querySelector(".image-inspector"),nodes);
    // The browser handles Escape and restores focus after closing.
    dialog.addEventListener("close",() => dialog.remove(),{ once:true });
    document.body.append(dialog);
    dialog.showModal();
}
