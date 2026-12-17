function applyControls(root,theme)
%APPLYCONTROLS Apply a shared theme to controls within a UI hierarchy.
%   Pass a figure to set its native theme and window background as well.
%   App-owned layouts can assign the theme's surface roles to their grids
%   and panels. Standard controls and MATLABX components are styled in place.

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

    arguments
        root (1,1) matlab.graphics.Graphics
        theme (1,1) matlabx.ui.themes.Theme
    end

    colors = theme.Colors;
    if isa(root,'matlab.ui.Figure')
        if string(root.Theme.BaseColorStyle) ~= theme.MATLABTheme || root.ThemeMode ~= "manual"
            root.Theme = theme.MATLABTheme;
        end
        root.Color = colors.WindowBackgroundColor;
    end
    styleControl(root,theme);
end

function styleControl(control,theme)
%STYLECONTROL Style one supported control and visit its public content.
    colors = theme.Colors;
    switch class(control)
        case {'matlab.ui.Figure','matlab.ui.container.GridLayout', ...
                'matlab.ui.container.Panel','matlab.ui.container.ButtonGroup', ...
                'matlab.ui.container.TabGroup','matlab.ui.container.Tab'}
            for child = reshape(control.Children,1,[])
                styleControl(child,theme);
            end
        case 'matlabx.ui.container.TabGroup'
            set(control,TabColor=colors.HeaderBackgroundColor, ...
                SelectedTabColor=colors.SurfaceColor, ...
                PaneBackgroundColor=colors.SurfaceColor,BorderColor=colors.BorderColor);
            for name = control.TabNames
                styleControl(control.getPane(name),theme);
            end
        case 'matlabx.ui.container.Accordion'
            set(control,BackgroundColor=colors.RaisedSurfaceColor,BorderColor=colors.BorderColor);
            for item = reshape(control.Items,1,[])
                set(item,TitleBackgroundColor=colors.HeaderBackgroundColor, ...
                    HoverTitleBackgroundColor=colors.HoverBackgroundColor, ...
                    PaneBackgroundColor=colors.SurfaceColor,BorderColor=colors.BorderColor, ...
                    FontColor=colors.TextColor,CollapsedTitleFontColor=colors.MutedTextColor, ...
                    ExpandedTitleFontColor=colors.TextColor, ...
                    CollapsedChevronColor=colors.MutedTextColor,ExpandedChevronColor=colors.TextColor);
                styleControl(item.Pane,theme);
            end
        case 'matlabx.ui.control.Slider'
            set(control,BackgroundColor=colors.SurfaceColor,FontColor=colors.TextColor, ...
                EditFieldBackgroundColor=colors.InputBackgroundColor,EditFieldFontColor=colors.TextColor);
        case 'matlabx.ui.control.ControlTable'
            set(control,CellBackgroundColor=colors.SurfaceColor, ...
                AlternateRowColor=colors.RaisedSurfaceColor,HoverBackgroundColor=colors.HoverBackgroundColor, ...
                HeaderBackgroundColor=colors.HeaderBackgroundColor,BorderColor=colors.BorderColor, ...
                CellBorderColor=colors.BorderColor,InnerBorderColor=colors.BorderColor, ...
                ControlBackgroundColor=colors.InputBackgroundColor,FontColor=colors.TextColor, ...
                HeaderFontColor=colors.TextColor, ...
                EditFieldBackgroundColor=colors.InputBackgroundColor,EditFieldFontColor=colors.TextColor, ...
                DropdownBackgroundColor=colors.ButtonBackgroundColor,DropdownFontColor=colors.TextColor);
        case {'matlab.ui.control.EditField','matlab.ui.control.NumericEditField', ...
                'matlab.ui.control.TextArea','matlab.ui.control.Spinner', ...
                'matlab.ui.control.ListBox','matlab.ui.container.Tree', ...
                'matlab.ui.container.CheckBoxTree'}
            set(control,BackgroundColor=colors.InputBackgroundColor,FontColor=colors.TextColor);
        case {'matlab.ui.control.DropDown','matlab.ui.control.Button','matlab.ui.control.StateButton'}
            set(control,BackgroundColor=colors.ButtonBackgroundColor,FontColor=colors.TextColor);
        case 'matlab.ui.control.ColorPicker'
            control.BackgroundColor = colors.ButtonBackgroundColor;
        case {'matlab.ui.control.Label','matlab.ui.control.CheckBox', ...
                'matlab.ui.control.RadioButton'}
            control.FontColor = colors.TextColor;
        otherwise
            return
    end
    if ~isempty(theme.FontSize) && isprop(control,'FontSize')
        control.FontSize = theme.FontSize;
    end
end
