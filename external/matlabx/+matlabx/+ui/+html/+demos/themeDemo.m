function fig = themeDemo(options)
%THEMEDEMO Preview HTML app shell theme roles and edit their colors live.
%   FIG = THEMEDEMO() opens labeled examples of shared app shell controls.
%   Choose a preset under Settings > Themes, then edit roles in the right
%   sidebar. The preview applies only to this demo window.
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

    % Open the same native figure and HTML shell used by the workspace demos.
    fig = uifigure(Name="HTML Theme Preview",Position=[100 100 1080 760]);
    movegui(fig,"center");
    layout = uigridlayout(fig,[1 1],Padding=[0 0 0 0]);
    theme = [];
    if ~isempty(options.Theme)
        theme = matlabx.ui.themes.resolve(fig,options.Theme);
        matlabx.ui.themes.applyWindow(fig,theme);
    end

    % Bundle the dashboard and the same registry choices as the image viewer.
    colorScheme = string(fig.Theme.BaseColorStyle);
    startup = struct('ColorScheme',colorScheme);
    if ~isempty(theme), startup = matlabx.ui.html.themeData(theme); end
    choices = struct('ID',"startup",'Name',"Startup appearance",'Appearance',startup);
    for preset = matlabx.ui.themes.Registry.catalog()
        choices(end+1) = struct('ID',preset.ID,'Name',preset.Name, ... %#ok<AGROW>
            'Appearance',matlabx.ui.html.themeData(preset));
    end
    folder = fileparts(mfilename('fullpath'));
    markup = string(fileread(fullfile(folder,'themeDemo.html')));
    scripts = ["const demoThemeChoices = " + string(jsonencode(choices)) + ";", ...
        string(fileread(fullfile(folder,'themeDemo.js')))];
    source = matlabx.ui.html.document(markup,Scripts=scripts,ColorScheme=colorScheme,Theme=theme);
    uihtml(layout,HTMLSource=source);
end
