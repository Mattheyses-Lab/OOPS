function group = tabGroupDemo()
%TABGROUPDEMO Open a tab group using the default dark palette.
%   Use Options to change the tab colors, pane background, and borders.
%   Switch tabs after editing the display name to see its value persist.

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
% with this program; if not, see <https://www.gnu.org/licenses/>.

    % Open a dark figure and give the tab group a full-size layout cell.
    fig = uifigure(Name="Tab group demo",Position=[100 100 480 300],Theme="dark");
    layout = uigridlayout(fig,[1 1]);
    group = matlabx.ui.container.TabGroup(layout);

    % Use fit-width labels so each editor gets the remaining pane width.
    displayPane = group.addTab("Display");
    displayPane.RowHeight = {'fit'};
    displayPane.ColumnWidth = {'fit','1x'};
    uilabel(displayPane,Text="Display name");
    uieditfield(displayPane,'text',Value="Sample");

    % Bind the appearance controls directly to the tab group properties.
    optionsPane = group.addTab("Options");
    optionsPane.RowHeight = repmat({'fit'},1,5);
    optionsPane.ColumnWidth = {'fit','1x'};
    % Match each picker caption to the property it edits.
    colorProperties = ["TabColor","SelectedTabColor","PaneBackgroundColor","BorderColor"];
    captions = ["Tab color","Selected tab color","Pane background","Border color"];
    for index = 1:numel(colorProperties)
        % Capture one property name so the callback updates its own color.
        property = colorProperties(index);
        uilabel(optionsPane,Text=captions(index));
        uicolorpicker(optionsPane,Value=group.(property),Tag=property, ...
            ValueChangedFcn=@(source,~) set(group,property,source.Value));
    end
    % Keep the width editable while documenting the unit in the label.
    uilabel(optionsPane,Text="Border width (px)");
    uieditfield(optionsPane,'numeric',Value=group.BorderWidth,Limits=[0 Inf], ...
        Tag="BorderWidth",ValueChangedFcn=@(source,~) set(group,'BorderWidth',source.Value));
    group.SelectedTab = "Options";
end
