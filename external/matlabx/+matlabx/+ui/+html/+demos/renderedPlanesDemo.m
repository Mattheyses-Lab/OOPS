function fig = renderedPlanesDemo(options)
%RENDEREDPLANESDEMO Blend cached scalar planes in an HTML image viewport.
%   FIG = RENDEREDPLANESDEMO() opens a viewer with two synthetic sources.
%   Use the slider to blend two cached planes, and switch sources to try a
%   different pair. Use the viewport tools to test masked copy and export.
%   Theme accepts a MATLABX theme, registry ID, or theme override struct.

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
        options.Theme = []
    end

    % Make space for the viewer and its display controls.
    fig = uifigure(Name="Rendered plane demo",Position=[100 100 900 700]);
    movegui(fig,"center");
    layout = uigridlayout(fig,[1 1],Padding=[0 0 0 0]);
    theme = matlabx.ui.themes.resolve(fig,options.Theme);
    matlabx.ui.themes.applyWindow(fig,theme);

    % Keep the demo separate from the scalar and PNG preview pipelines.
    folder = fileparts(mfilename('fullpath'));
    script = string(fileread(fullfile(folder,'renderedPlanesDemo.js')));
    markup = [
        "<!doctype html><html><head><meta charset=""utf-8""></head><body>"
        "<header class=""header""><label>Source <select id=""blend-source"">"
        "<option value=""rings"">Rings and gradient</option><option value=""waves"">Waves</option></select></label>"
        "<label for=""blend"">Blend</label><input id=""blend"" type=""range"" min=""0"" max=""100"" value=""50"">"
        "<output id=""blend-value"" for=""blend""></output></header>"
        "<main id=""blend-viewport""></main><footer id=""blend-status"" class=""footer"" role=""status""></footer>"
        "</body></html>"
    ];
    styles = "body { grid-template-rows: auto minmax(0,1fr) auto; } " + ...
        "#blend-viewport { min-width:0; min-height:0; } #blend-value { min-width: 4ch; }";
    source = matlabx.ui.html.document(join(markup,newline),Styles=styles,Scripts=script, ...
        ColorScheme=string(fig.Theme.BaseColorStyle),Theme=theme);
    uihtml(layout,HTMLSource=source,HTMLEventReceivedFcn=@handleOutput);

    function handleOutput(~,event)
    %HANDLEOUTPUT Send the viewport's rendered graphic to the clipboard or a file.
        if string(event.HTMLEventName) ~= "graphicOutput", return; end
        try
            matlabx.ui.html.outputGraphic(event.HTMLEventData,Owner=fig);
        catch exception
            uialert(fig,exception.message,"Graphic Output Failed");
        end
    end
end
