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
 * Bind a collapsible HTML log to an application-owned details element.
 * The entries element holds text records and optional expandable details.
 * No MATLAB events or logger sinks are created here.
 */
function createLogConsole(container, entries, maximumEntries = 200) {
    // Apply the shared frame and entries styles to app-authored markup.
    container.classList.add("log-console");
    entries.classList.add("log-entries");
    function append(record) {
        const hasDetails = Boolean(record.details);
        const row = document.createElement(hasDetails ? "details" : "p");
        const level = String(record.level).toLowerCase();
        if (["debug", "warn", "error"].includes(level)) row.classList.add(`log-${level}`);
        const text = [record.time, record.level, record.source, record.tag]
            .filter(Boolean).map(value => `[${value}]`).join(" ") + " " + record.message;
        if (hasDetails) {
            const summary = document.createElement("summary");
            const details = document.createElement("pre");
            summary.textContent = text;
            details.textContent = record.details;
            row.append(summary, details);
        } else {
            row.textContent = text;
        }
        entries.append(row);
    }

    function scrollToEnd() {
        entries.scrollTop = entries.scrollHeight;
    }

    function trim() {
        while (entries.children.length > maximumEntries) entries.firstElementChild.remove();
    }

    container.addEventListener("toggle",() => {
        if (container.open) scrollToEnd();
    });
    return {
        setHistory(records) {
            const history = Array.isArray(records) ? records : records ? [records] : [];
            entries.replaceChildren();
            history.slice(-maximumEntries).forEach(append);
            scrollToEnd();
        },
        append(record) {
            const wasAtEnd = entries.scrollHeight - entries.scrollTop - entries.clientHeight < 4;
            append(record);
            trim();
            if (wasAtEnd) scrollToEnd();
        }
    };
}
