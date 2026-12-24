% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef Preset
%PRESET Adapt shared theme colors for remaining native OOPS windows.
    methods (Static)
        function palette = fromTheme(theme)
        %FROMTHEME Map shared theme roles to OOPS surfaces and editable controls.
            c = theme.Colors;
            palette = struct('MATLABTheme',theme.MATLABTheme);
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

    end
end

function palette = paint(palette,names,rgb)
%PAINT Assign one shared role to the corresponding OOPS properties.
    for name = reshape(names,1,[])
        palette.(name) = rgb;
    end
end
