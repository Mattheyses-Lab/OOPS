% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef GUIStyle < handle
%GUISTYLE Fixed colors for remaining native OOPS windows and controls.

    properties (SetAccess=private)
        MATLABTheme (1,1) string {mustBeMember(MATLABTheme,["light","dark"])} = "dark"
        BorderColor (1,3) double {mustBeFinite,mustBeInRange(BorderColor,0,1)}
        BackgroundColor (1,3) double {mustBeFinite,mustBeInRange(BackgroundColor,0,1)}
        LeftPaneBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(LeftPaneBackgroundColor,0,1)}
        RightPaneBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(RightPaneBackgroundColor,0,1)}
        PanelTitleBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(PanelTitleBackgroundColor,0,1)}
        PanelBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(PanelBackgroundColor,0,1)}
        AccordionTitleBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(AccordionTitleBackgroundColor,0,1)}
        AccordionPaneBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(AccordionPaneBackgroundColor,0,1)}
        ButtonBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(ButtonBackgroundColor,0,1)}
        EditfieldBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(EditfieldBackgroundColor,0,1)}
        DialogBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(DialogBackgroundColor,0,1)}
        DialogTitleBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(DialogTitleBackgroundColor,0,1)}
        DialogContentBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(DialogContentBackgroundColor,0,1)}
        DialogPrimaryButtonBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(DialogPrimaryButtonBackgroundColor,0,1)}
        FooterBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(FooterBackgroundColor,0,1)}
        FooterFontColor (1,3) double {mustBeFinite,mustBeInRange(FooterFontColor,0,1)}
        PanelTitleFontColor (1,3) double {mustBeFinite,mustBeInRange(PanelTitleFontColor,0,1)}
        AccordionCollapsedTitleFontColor (1,3) double {mustBeFinite,mustBeInRange(AccordionCollapsedTitleFontColor,0,1)}
        AccordionTitleFontColor (1,3) double {mustBeFinite,mustBeInRange(AccordionTitleFontColor,0,1)}
        AccordionHoverTitleBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(AccordionHoverTitleBackgroundColor,0,1)}
        EditfieldFontColor (1,3) double {mustBeFinite,mustBeInRange(EditfieldFontColor,0,1)}
        DropdownBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(DropdownBackgroundColor,0,1)}
        DropdownFontColor (1,3) double {mustBeFinite,mustBeInRange(DropdownFontColor,0,1)}
        ListboxBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(ListboxBackgroundColor,0,1)}
        ListboxFontColor (1,3) double {mustBeFinite,mustBeInRange(ListboxFontColor,0,1)}
        TreeBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(TreeBackgroundColor,0,1)}
        TreeFontColor (1,3) double {mustBeFinite,mustBeInRange(TreeFontColor,0,1)}
        LabelFontColor (1,3) double {mustBeFinite,mustBeInRange(LabelFontColor,0,1)}
        ButtonFontColor (1,3) double {mustBeFinite,mustBeInRange(ButtonFontColor,0,1)}
        DialogTitleFontColor (1,3) double {mustBeFinite,mustBeInRange(DialogTitleFontColor,0,1)}
        DialogPrimaryButtonFontColor (1,3) double {mustBeFinite,mustBeInRange(DialogPrimaryButtonFontColor,0,1)}
        LogBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(LogBackgroundColor,0,1)}
        LogFontColor (1,3) double {mustBeFinite,mustBeInRange(LogFontColor,0,1)}
    end

    methods
        function obj = GUIStyle()
        %GUISTYLE Initialize fixed native control colors from the shared dark theme.
            theme = matlabx.ui.themes.Registry.get("dark");
            values = oops.config.themes.Preset.fromTheme(theme);
            for name = string(fieldnames(values)).'
                obj.(name) = values.(name);
            end
        end
    end
end
