function source = document(markup,options)
%DOCUMENT Bundle a MATLABX HTML workspace as a self-contained uihtml source.
%   SOURCE = matlabx.ui.html.document(MARKUP) inserts the shared CSS and
%   JavaScript before the closing head and body tags of a trusted HTML
%   document. Define setup(htmlComponent) in Scripts to connect the view to
%   MATLAB. IncludePlotly loads the bundled Plotly build for createPlotHost.
%   Theme accepts a theme object, registry ID, or ID/Overrides struct.
%   ColorScheme specifies the native palette when Theme is empty.
%   Styles and Scripts are arrays of trusted app source, loaded last.
%
%   Use plain serializable values over the uihtml bridge. App-provided
%   markup, CSS, and JavaScript are authored source, never user data.

% matlabx - MATLAB utilities for app building, image display, and analysis.
% Copyright (C) 2026 William Dean
%
% This program is free software; you can redistribute it and/or modify it
% under the terms of the GNU General Public License as published by the Free
% Software Foundation; either version 2 of the License, or (at your option)
% any later version.
%
% This program is distributed in the hope that it will be useful, but WITHOUT
% ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
% FOR A PARTICULAR PURPOSE. See the GNU General Public License for more
% details.
%
% You should have received a copy of the GNU General Public License along
% with this program. If not, see <https://www.gnu.org/licenses/>.

    arguments
        markup (1,1) string
        options.Styles string = strings(0,1)
        options.Scripts string = strings(0,1)
        options.IncludePlotly (1,1) logical = false
        options.ColorScheme (1,1) string {mustBeMember(options.ColorScheme,["light","dark"])} = "light"
        options.Theme = []
    end

    % Shared asset paths are independent of the app or current folder.
    folder = fileparts(mfilename('fullpath'));
    styleNames = ["appShell.css","htmlControls.css","imageViewport.css", ...
        "plotHost.css","logConsole.css","htmlInspectors.css"];
    scriptNames = ["theme.js","appShell.js","dropdown.js","imageOverlays.js","image5DBlends.js","imageViewport.js","image5DAdapter.js", ...
        "lutPicker.js","imageDisplayControls.js","svgOutput.js","plotHost.js","logConsole.js","imageInspector.js","colorPicker.js"];
    styles = readAssets(folder,styleNames);
    scripts = readAssets(folder,scriptNames);

    % Apply the initial theme before setup mounts any components.
    appearance = struct('ColorScheme',options.ColorScheme);
    if ~isempty(options.Theme)
        appearance = matlabx.ui.html.themeData(options.Theme);
    end
    themeScript = "applyHTMLTheme(document.documentElement," + string(jsonencode(appearance)) + ");";

    % Load the optional vendor bundle ahead of MATLABX and app code.
    vendor = "";
    if options.IncludePlotly
        path = matlabx.internal.Paths.assets('javascript','plotly-basic-4.1.2.min.js');
        vendor = scriptTag(string(fileread(path)));
    end
    assert(contains(markup,"</head>") && contains(markup,"</body>"), ...
        'matlabx:ui:html:InvalidDocument','Markup requires closing head and body tags.');
    head = "<style>" + newline + join([styles(:); options.Styles(:)],newline) + newline + "</style>";
    body = htmlIconSymbols() + newline + vendor + ...
        scriptTag(join([scripts(:); themeScript; options.Scripts(:)],newline));
    source = replace(markup,"</head>",head + newline + "</head>");
    source = replace(source,"</body>",body + newline + "</body>");
end

function contents = readAssets(folder,names)
%READASSETS Load bundled files in dependency order.
    contents = strings(size(names));
    for i = 1:numel(names)
        contents(i) = string(fileread(fullfile(folder,names(i))));
    end
end

function markup = scriptTag(source)
%SCRIPTTAG Wrap trusted inline JavaScript for the embedded browser.
    markup = "<script>" + newline + source + newline + "</script>" + newline;
end

function symbols = htmlIconSymbols()
%HTMLICONSYMBOLS Bundle the shared, theme-aware workspace artwork.
    % List rail and toolbar artwork separately because names can overlap.
    folder = matlabx.internal.Paths.icons("html");
    toolbar = fullfile(folder,"matlabx-toolbar");
    files = [dir(fullfile(folder,"*.svg")); dir(fullfile(toolbar,"*.svg"))];
    symbols = "<svg width=""0"" height=""0"" aria-hidden=""true"" style=""position:absolute""><defs>";
    for i = 1:numel(files)
        % Match the source viewBox and root presentation attributes.
        [~,name] = fileparts(files(i).name);
        svg = fileread(fullfile(files(i).folder,files(i).name));
        source = regexp(svg,'(?s)<svg([^>]*)>(.*)</svg>','tokens','once');
        attrs = regexp(source{1},'\s(?:viewBox|fill|stroke(?:-[a-z-]+)?)="[^"]*"','match');
        content = string(source{2});
        prefix = "html-icon-" + string(name);
        if string(files(i).folder) == toolbar
            prefix = "html-icon-toolbar-" + string(name);
        end

        % Namespace any internal references so embedded SVGs can coexist.
        ids = regexp(char(content),'id="([^"]+)"','tokens');
        for id = ids
            old = string(id{1});
            content = replace(content,"id=""" + old + """","id=""" + prefix + "-" + old + """");
            content = replace(content,"url(#" + old + ")","url(#" + prefix + "-" + old + ")");
            content = replace(content,"href=""#" + old + """","href=""#" + prefix + "-" + old + """");
        end
        content = regexprep(content,'(?i)(fill|stroke)="#(?:000000|000)"','$1="currentColor"');
        symbols = symbols + "<symbol id=""" + prefix + """" + join(string(attrs),"") + ">" + content + "</symbol>";
    end
    symbols = symbols + "</defs></svg>";
end
