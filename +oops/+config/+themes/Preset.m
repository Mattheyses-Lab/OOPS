% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef Preset
%PRESET App-defined MATLAB theme and OOPS color palette.
% Stable IDs identify menu choices; the settings store the palette itself.

    properties (SetAccess=immutable)
        % Stable identifier used by menus and dropdowns.
        ID (1,1) string
        % User-facing theme name.
        Name (1,1) string
        % Complete GUIStyle snapshot, including MATLABTheme.
        Palette (1,1) struct
    end

    methods
        function obj = Preset(id,name,palette)
        %PRESET Create an immutable catalog entry.

            obj.ID = id;
            obj.Name = name;
            obj.Palette = palette;
        end
    end

    methods (Static)
        function presets = catalog()
        %CATALOG Return the shipped presets in menu order.
            themes = matlabx.ui.themes.Registry.catalog();
            presets = arrayfun(@(theme) oops.config.themes.Preset( ...
                theme.ID,theme.Name,oops.config.themes.Preset.fromTheme(theme)),themes);
        end

        function id = match(palette,presets)
        %MATCH Identify a palette by its complete settings, including MATLAB theme.
            id = "custom";
            for preset = presets
                if isequal(orderfields(preset.Palette),orderfields(palette))
                    id = preset.ID;
                    return
                end
            end
        end
        function palette = fromTheme(theme)
        %FROMTHEME Map shared theme roles to OOPS surfaces and editable controls.
            c = theme.Colors;
            palette = struct('ThemeID',theme.ID,'MATLABTheme',theme.MATLABTheme);
            palette = paint(palette,["BackgroundColor","DialogBackgroundColor"],c.WindowBackgroundColor);
            palette = paint(palette,["LeftPaneBackgroundColor","AccordionTitleBackgroundColor", ...
                "DialogTitleBackgroundColor"],c.HeaderBackgroundColor);
            palette = paint(palette,["RightPaneBackgroundColor","PanelTitleBackgroundColor", ...
                "FooterBackgroundColor"],c.RaisedSurfaceColor);
            palette = paint(palette,["PanelBackgroundColor","DialogContentBackgroundColor", ...
                "AccordionPaneBackgroundColor","ListboxBackgroundColor", ...
                "TreeBackgroundColor","LogBackgroundColor"],c.SurfaceColor);
            palette = paint(palette,"EditfieldBackgroundColor",c.InputBackgroundColor);
            palette = paint(palette,["ButtonBackgroundColor","DropdownBackgroundColor"],c.ButtonBackgroundColor);
            palette = paint(palette,"BorderColor",c.BorderColor);
            palette = paint(palette,"AccordionHoverTitleBackgroundColor",c.HoverBackgroundColor);
            palette = paint(palette,"DialogPrimaryButtonBackgroundColor",c.AccentColor);
            palette = paint(palette,"DialogPrimaryButtonFontColor",c.AccentTextColor);
            palette = paint(palette,"AccordionCollapsedTitleFontColor",c.MutedTextColor);
            palette = paint(palette,["FooterFontColor","PanelTitleFontColor","AccordionTitleFontColor", ...
                "EditfieldFontColor","DropdownFontColor","ListboxFontColor","TreeFontColor", ...
                "LabelFontColor","ButtonFontColor","DialogTitleFontColor","LogFontColor"],c.TextColor);
        end

        function theme = sharedTheme(style)
        %SHAREDTHEME Resolve the palette inherited by MATLABX-owned windows.
            palette = struct('MATLABTheme',style.MATLABTheme, ...
                'WindowBackgroundColor',style.DialogBackgroundColor, ...
                'SurfaceColor',style.DialogContentBackgroundColor, ...
                'RaisedSurfaceColor',style.DialogContentBackgroundColor, ...
                'HeaderBackgroundColor',style.DialogTitleBackgroundColor, ...
                'InputBackgroundColor',style.EditfieldBackgroundColor, ...
                'ButtonBackgroundColor',style.ButtonBackgroundColor, ...
                'HoverBackgroundColor',style.AccordionHoverTitleBackgroundColor, ...
                'BorderColor',style.BorderColor,'AccentColor',style.DialogPrimaryButtonBackgroundColor, ...
                'TextColor',style.LabelFontColor,'MutedTextColor',style.AccordionCollapsedTitleFontColor, ...
                'AccentTextColor',style.DialogPrimaryButtonFontColor);
            base = matlabx.ui.themes.Registry.get(style.ThemeID);
            if isequal(style.ButtonBackgroundColor,base.Colors.ButtonBackgroundColor)
                palette.ButtonBackgroundColor = base.HTMLColors.ButtonBackgroundColor;
            end
            theme = matlabx.ui.themes.Registry.get(style.ThemeID,palette);
        end
    end
end

function palette = paint(palette,names,rgb)
%PAINT Assign one shared role to the corresponding OOPS properties.
    for name = reshape(names,1,[])
        palette.(name) = rgb;
    end
end
