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


function setup() {
    const root = document.documentElement;
    const roles = document.querySelector("#theme-roles");
    const status = document.querySelector("#theme-status");
    const choices = new Map(demoThemeChoices.map(theme => [`theme:${theme.ID}`,theme]));
    const fields = new Map();
    let selected = "theme:startup";
    let appearance;
    let synchronizing = false;
    let toggleOnOverridden = false;

    // Resolve system colors and CSS mixtures in Startup appearance for the editors.
    const fallback = {
        "--toggle-off-background":"transparent", "--toggle-on-background":"var(--button-background, transparent)",
        "--button-background":"transparent", "--accent-text":"HighlightText",
        "--input-background":"Canvas", "--muted":"CanvasText",
        "--icon":"CanvasText", "--muted-icon":"var(--muted, CanvasText)",
        "--active-icon":"var(--accent, Highlight)"
    };
    const probe = document.createElement("span");
    probe.hidden = true;
    document.body.append(probe);
    const canvas = document.createElement("canvas");
    canvas.width = canvas.height = 1;
    const pixels = canvas.getContext("2d");

    function renderedColor(property) {
        probe.style.color = `var(${property}, ${fallback[property] ?? "CanvasText"})`;
        pixels.clearRect(0,0,1,1);
        pixels.fillStyle = getComputedStyle(probe).color;
        pixels.fillRect(0,0,1,1);
        const [r,g,b,alpha] = pixels.getImageData(0,0,1,1).data;
        return { hex:"#"+[r,g,b].map(value => value.toString(16).padStart(2,"0")).join(""), transparent:alpha === 0 };
    }

    function applyRole(role,input,transparent) {
        if (synchronizing) return;
        const color = transparent.checked ? "transparent" :
            input.value.slice(1).match(/../g).map(value => parseInt(value,16)/255);
        appearance = { ...appearance, ID:appearance.ID || "preview", Colors:{ ...appearance.Colors,[role]:color } };
        if (role === "ToggleButtonOnBackgroundColor") toggleOnOverridden = true;
        if (role === "ButtonBackgroundColor" && !toggleOnOverridden) {
            delete appearance.Colors.ToggleButtonOnBackgroundColor;
        }
        applyHTMLTheme(root,appearance);
        if (role === "ButtonBackgroundColor" && !toggleOnOverridden) {
            synchronizing = true;
            refreshRole(fields.get("ToggleButtonOnBackgroundColor"));
            synchronizing = false;
        }
        status.textContent = choices.get(selected).Name + " · Modified";
    }

    for (const [role,property] of Object.entries(htmlThemeColorRoles)) {
        const row = document.createElement("div");
        row.className = "theme-role";
        const label = document.createElement("label");
        const input = document.createElement("input");
        input.id = "theme-" + role;
        input.type = "color";
        label.htmlFor = input.id;
        label.textContent = role.replace(/([a-z])([A-Z])/g,"$1 $2");
        const actions = document.createElement("div");
        actions.className = "theme-role-actions";
        const transparent = document.createElement("input");
        transparent.type = "checkbox";
        transparent.setAttribute("aria-label",label.textContent + " transparent");
        const caption = document.createElement("label");
        caption.className = "theme-transparent";
        caption.append(transparent,"Transparent");
        actions.append(input,caption);
        row.append(label,actions);
        roles.append(row);
        const picker = createHTMLColorPicker(input);
        fields.set(role,{ property,input,transparent,picker });
        input.addEventListener("input",() => applyRole(role,input,transparent));
        transparent.addEventListener("change",() => {
            picker.trigger.disabled = transparent.checked;
            applyRole(role,input,transparent);
        });
    }

    for (const icon of document.querySelectorAll("[data-icon]")) setHTMLIcon(icon,icon.dataset.icon);
    createHTMLDropdown(document.querySelector("#sample-dropdown"),"Dropdown");
    const previewPane = document.querySelector(".theme-samples");
    const shell = createAppShell(document,[previewPane],{
        layouts:[{ id:"single",label:"Single pane",tiles:[[1]] }],
        menuBar:{
            menus:[{ id:"settings",label:"Settings",items:[
                { id:"themes",label:"Themes",items:[...choices].map(([id,theme]) => ({
                    id,label:theme.Name,checked:id === selected
                })) }
            ] }],
            onCommand:selectTheme
        }
    });
    shell.setLayout("single");

    function refreshRole({ property,input,transparent,picker }) {
        const color = renderedColor(property);
        input.value = color.hex;
        input.dispatchEvent(new Event("input"));
        transparent.checked = color.transparent;
        picker.trigger.disabled = color.transparent;
    }

    function selectTheme(id) {
        const theme = choices.get(id);
        if (!theme) return;
        selected = id;
        appearance = theme.Appearance;
        applyHTMLTheme(root,appearance);
        synchronizing = true;
        toggleOnOverridden = false;
        for (const field of fields.values()) refreshRole(field);
        synchronizing = false;
        for (const key of choices.keys()) shell.menuBar.setItem(key,{ checked:key === id });
        status.textContent = theme.Name;
    }
    selectTheme(selected);
}
