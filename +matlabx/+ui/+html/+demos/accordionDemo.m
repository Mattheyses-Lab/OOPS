function fig = accordionDemo()
%ACCORDIONDEMO Try an HTML accordion beside native MATLAB controls.
%   Run matlabx.ui.html.demos.accordionDemo from the MATLAB command window.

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

    % Keep the experiment in a standalone window.
    fig = uifigure(Name="HTML accordion",Position=[100 100 720 430]);
    % Reserve a right column for the native style controls.
    layout = uigridlayout(fig,[1 2],ColumnWidth={'1x',235});

    % Use simple content to test expansion, focus, and wrapping.
    sections = struct( ...
        'Title',{'Display','Selection','Export'}, ...
        'Text',{'Expand a header to show its content. Try Tab, Space, and Enter to navigate.', ...
                'Sections expand independently. Resize the figure to see how this text wraps.', ...
                'This section is rendered inside the same HTML component as the other sections.'});
    component = matlabx.ui.html.accordion(layout,sections);

    % Give the demo a starting palette that the color pickers can display.
    colors = struct('BackgroundColor',[.94 .95 .96],'HeaderColor',[.85 .89 .94], ...
        'HoverHeaderColor',[.76 .83 .92],'PaneColor',[1 1 1], ...
        'TextColor',[.13 .17 .22],'BorderColor',[.68 .73 .80]);
    initial = component.Data;
    for name = string(fieldnames(colors)).'
        initial.Style.(name) = colors.(name);
    end
    component.Data = initial;

    % Pair each style label with a native MATLAB editor.
    options = uigridlayout(layout,[12 2],ColumnWidth={'1x',86}, ...
        RowHeight=repmat({'fit'},1,12),Scrollable="on");
    for name = string(fieldnames(colors)).'
        uilabel(options,Text=regexprep(name,'(?<=[a-z])(?=[A-Z])',' '));
        uicolorpicker(options,Tag=name,Value=colors.(name), ...
            ValueChangedFcn=@(source,~) updateStyle(name,source.Value));
    end

    % Use numeric editors for the dimensions, in CSS pixels.
    dimensions = ["FontSize","Padding","SectionSpacing","BorderWidth","BorderRadius"];
    for name = dimensions
        uilabel(options,Text=regexprep(name,'(?<=[a-z])(?=[A-Z])',' '));
        uieditfield(options,"numeric",Tag=name,Value=initial.Style.(name), ...
            Limits=[double(name == "FontSize") 100], ...
            ValueChangedFcn=@(source,~) updateStyle(name,source.Value));
    end

    % Keep a content update in the demo to exercise both uses of the bridge.
    button = uibutton(options,Text="Update first section from MATLAB", ...
        ButtonPushedFcn=@(~,~) updateText());
    button.Layout.Column = [1 2];

    function updateStyle(name,value)
    %UPDATESTYLE Send one appearance change without replacing the sections.
        data = component.Data;
        data.Style.(name) = value;
        component.Data = data;
    end

    function updateText()
    %UPDATETEXT Change the section content without resetting its style.
        data = component.Data;
        data.Sections(1).Text = 'This content was updated from MATLAB.';
        component.Data = data;
    end
end
