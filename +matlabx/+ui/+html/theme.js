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


const htmlThemeColorRoles = {
    WindowBackgroundColor:"--window", SurfaceColor:"--surface",
    RaisedSurfaceColor:"--raised", HeaderBackgroundColor:"--strip",
    InputBackgroundColor:"--input-background", ButtonBackgroundColor:"--button-background",
    ToggleButtonOffBackgroundColor:"--toggle-off-background", ToggleButtonOnBackgroundColor:"--toggle-on-background",
    HoverBackgroundColor:"--hover", BorderColor:"--border",
    AccentColor:"--accent", ActiveIconColor:"--active-icon", IconColor:"--icon",
    MutedIconColor:"--muted-icon", TextColor:"--text", MutedTextColor:"--muted",
    AccentTextColor:"--accent-text"
};

/**
 * Apply a themeData record to one HTML document. An appearance with only
 * ColorScheme resets the custom roles to the prototype's native defaults.
 * Theme changes update CSS immediately; request() redraws Plotly charts
 * that take their foreground/background from CSS.
 */
function applyHTMLTheme(root, data) {
    root.dataset.theme = data.ColorScheme === "dark" ? "dark" : "light";
    if (data.ID) root.dataset.themeId = data.ID;
    else delete root.dataset.themeId;
    for (const [role,property] of Object.entries(htmlThemeColorRoles)) {
        const color = data.Colors?.[role];
        if (color === "transparent") {
            root.style.setProperty(property,color);
        } else if (Array.isArray(color) && color.length === 3 && color.every(Number.isFinite)) {
            root.style.setProperty(property,`rgb(${color.map(value => Math.round(255*value)).join(",")})`);
        } else root.style.removeProperty(property);
    }
    if (Number.isFinite(data.FontSize)) root.style.fontSize = `${data.FontSize}px`;
    else root.style.removeProperty("font-size");
}
