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
            % Re-read constructor defaults so the menu never retains an old palette.
            dark = oops.config.GUIStyle();
            dark = dark.toStruct();
            presets = [ ...
                oops.config.themes.Preset("oopsDefaultDark","Default (dark)",dark), ...
                oops.config.themes.Preset("oopsDefaultLight","Default (light)",lightPalette(dark)), ...
                oops.config.themes.Preset("oopsMidnight","Midnight",midnightPalette(dark)), ...
                oops.config.themes.Preset("oopsEmber","Ember",darkPalette(dark, ...
                    Pane=[28 19 21],Sidebar=[41 26 29],Chrome=[53 33 38], ...
                    Controls=[65 42 47],Divider=[105 75 81],Accent=[240 138 98], ...
                    MutedText=[210 180 183])), ...
                oops.config.themes.Preset("oopsForest","Forest",darkPalette(dark, ...
                    Pane=[18 27 22],Sidebar=[27 41 31],Chrome=[36 53 42], ...
                    Controls=[46 65 53],Divider=[74 99 83],Accent=[155 203 142], ...
                    MutedText=[179 200 183])), ...
                oops.config.themes.Preset("oopsAubergine","Aubergine",darkPalette(dark, ...
                    Pane=[25 21 33],Sidebar=[37 32 51],Chrome=[48 40 63], ...
                    Controls=[59 50 76],Divider=[93 79 115],Accent=[184 161 232], ...
                    MutedText=[195 184 214]))];
        end

        function id = match(palette,presets)
        %MATCH Identify a palette by its complete settings, including MATLAB theme.
            id = "custom";
            for preset = presets
                if isequal(preset.Palette,palette)
                    id = preset.ID;
                    return
                end
            end
        end
    end
end

function palette = lightPalette(palette)
%LIGHTPALETTE Build the neutral light preset with dark text.

    palette.MATLABTheme = "light";
    palette = paint(palette,["BackgroundColor","LeftPaneBackgroundColor", ...
        "AccordionTitleBackgroundColor","DialogBackgroundColor"],[242 244 247]);
    palette = paint(palette,["PanelTitleBackgroundColor","RightPaneBackgroundColor", ...
        "FooterBackgroundColor","DialogTitleBackgroundColor"],[230 234 240]);
    palette = paint(palette,["PanelBackgroundColor","AccordionPaneBackgroundColor", ...
        "EditfieldBackgroundColor","ListboxBackgroundColor","TreeBackgroundColor", ...
        "LogBackgroundColor","DialogContentBackgroundColor"],[252 253 255]);
    palette = paint(palette,["ButtonBackgroundColor","DropdownBackgroundColor", ...
        "AccordionHoverTitleBackgroundColor"],[224 230 238]);
    palette = paint(palette,"BorderColor",[174 184 197]);
    palette = paint(palette,"DialogPrimaryButtonBackgroundColor",[30 83 174]);
    fonts = string(fieldnames(palette));
    palette = paint(palette,fonts(endsWith(fonts,"FontColor")),[35 43 55]);
    palette = paint(palette,"AccordionCollapsedTitleFontColor",[78 90 106]);
    palette = paint(palette,"DialogPrimaryButtonFontColor",[255 255 255]);
end

function palette = midnightPalette(palette)
%MIDNIGHTPALETTE Build the navy and slate preset.

    palette = paint(palette,["BackgroundColor","AccordionPaneBackgroundColor", ...
        "LogBackgroundColor","DialogBackgroundColor","ListboxBackgroundColor", ...
        "TreeBackgroundColor"],[18 23 34]);
    palette = paint(palette,["PanelTitleBackgroundColor","RightPaneBackgroundColor", ...
        "FooterBackgroundColor","DialogTitleBackgroundColor"],[32 40 55]);
    palette = paint(palette,["PanelBackgroundColor","EditfieldBackgroundColor"],[15 20 30]);
    palette = paint(palette,["LeftPaneBackgroundColor","AccordionTitleBackgroundColor", ...
        "DialogContentBackgroundColor"],[25 32 45]);
    palette = paint(palette,["ButtonBackgroundColor","DropdownBackgroundColor"],[43 53 73]);
    palette = paint(palette,"AccordionHoverTitleBackgroundColor",[48 58 78]);
    palette = paint(palette,"BorderColor",[67 80 103]);
    palette = paint(palette,"DialogPrimaryButtonBackgroundColor",[159 170 249]);
    palette = paint(palette,"DialogPrimaryButtonFontColor",[21 28 48]);
    palette = paint(palette,"AccordionCollapsedTitleFontColor",[180 191 211]);
end

function palette = darkPalette(palette,colors)
%DARKPALETTE Assign coordinated surfaces and controls for a tinted dark preset.
    arguments
        palette struct
        colors.Pane (1,3) double
        colors.Sidebar (1,3) double
        colors.Chrome (1,3) double
        colors.Controls (1,3) double
        colors.Divider (1,3) double
        colors.Accent (1,3) double
        colors.MutedText (1,3) double
    end

    palette = paint(palette,["BackgroundColor","AccordionPaneBackgroundColor", ...
        "LogBackgroundColor","DialogBackgroundColor","ListboxBackgroundColor", ...
        "TreeBackgroundColor"],colors.Pane);
    palette = paint(palette,["LeftPaneBackgroundColor","AccordionTitleBackgroundColor", ...
        "DialogContentBackgroundColor"],colors.Sidebar);
    palette = paint(palette,["PanelTitleBackgroundColor","RightPaneBackgroundColor", ...
        "FooterBackgroundColor","DialogTitleBackgroundColor"],colors.Chrome);
    palette = paint(palette,["PanelBackgroundColor","EditfieldBackgroundColor"], ...
        colors.Pane-[3 3 3]);
    palette = paint(palette,["ButtonBackgroundColor","DropdownBackgroundColor"],colors.Controls);
    palette = paint(palette,"AccordionHoverTitleBackgroundColor",colors.Controls+[5 5 5]);
    palette = paint(palette,"BorderColor",colors.Divider);
    palette = paint(palette,"DialogPrimaryButtonBackgroundColor",colors.Accent);
    palette = paint(palette,"DialogPrimaryButtonFontColor",colors.Pane);
    palette = paint(palette,"AccordionCollapsedTitleFontColor",colors.MutedText);
end

function palette = paint(palette,names,rgb)
%PAINT Assign one 8-bit RGB color to the specified palette fields.

    for name = reshape(names,1,[])
        palette.(name) = rgb/255;
    end
end
