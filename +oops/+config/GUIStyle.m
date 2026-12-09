% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef GUIStyle < handle
%GUISTYLE Configure the appearance of OOPS windows and controls.
% The constructor palette is also the shipped Default (dark) preset.
% Settings store literal colors and the MATLAB figure theme.

    properties
        MATLABTheme (1,1) string {mustBeMember(MATLABTheme,["light","dark"])} = "dark"
        BorderColor (1,3) double {mustBeFinite,mustBeInRange(BorderColor,0,1)} = [0.49019607843137253 0.49019607843137253 0.49019607843137253]
        BackgroundColor (1,3) double {mustBeFinite,mustBeInRange(BackgroundColor,0,1)} = [0.07058823529411765 0.07058823529411765 0.07058823529411765]
        LeftPaneBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(LeftPaneBackgroundColor,0,1)} = [0.12941176470588237 0.12941176470588237 0.12941176470588237]
        RightPaneBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(RightPaneBackgroundColor,0,1)} = [0.2 0.2 0.2]
        PanelTitleBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(PanelTitleBackgroundColor,0,1)} = [0.2 0.2 0.2]
        PanelBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(PanelBackgroundColor,0,1)} = [0.0784313725490196 0.0784313725490196 0.0784313725490196]
        AccordionTitleBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(AccordionTitleBackgroundColor,0,1)} = [0.12941176470588237 0.12941176470588237 0.12941176470588237]
        AccordionPaneBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(AccordionPaneBackgroundColor,0,1)} = [0.07058823529411765 0.07058823529411765 0.07058823529411765]
        ButtonBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(ButtonBackgroundColor,0,1)} = [0.2 0.2 0.2]
        EditfieldBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(EditfieldBackgroundColor,0,1)} = [0.07058823529411765 0.07058823529411765 0.07058823529411765]
        DialogBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(DialogBackgroundColor,0,1)} = [.12 .12 .12]
        DialogTitleBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(DialogTitleBackgroundColor,0,1)} = [.12 .12 .12]
        DialogContentBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(DialogContentBackgroundColor,0,1)} = [.18 .18 .18]
        DialogPrimaryButtonBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(DialogPrimaryButtonBackgroundColor,0,1)} = [.18 .42 .68]
        FooterBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(FooterBackgroundColor,0,1)} = [0.2 0.2 0.2]
        FooterFontColor (1,3) double {mustBeFinite,mustBeInRange(FooterFontColor,0,1)} = [0.9 0.9 0.9]
        PanelTitleFontColor (1,3) double {mustBeFinite,mustBeInRange(PanelTitleFontColor,0,1)} = [0.9 0.9 0.9]
        AccordionCollapsedTitleFontColor (1,3) double {mustBeFinite,mustBeInRange(AccordionCollapsedTitleFontColor,0,1)} = [.72 .72 .72]
        AccordionTitleFontColor (1,3) double {mustBeFinite,mustBeInRange(AccordionTitleFontColor,0,1)} = [0.9 0.9 0.9]
        AccordionHoverTitleBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(AccordionHoverTitleBackgroundColor,0,1)} = [43 43 43]/255
        EditfieldFontColor (1,3) double {mustBeFinite,mustBeInRange(EditfieldFontColor,0,1)} = [.9 .9 .9]
        DropdownBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(DropdownBackgroundColor,0,1)} = [0.2 0.2 0.2]
        DropdownFontColor (1,3) double {mustBeFinite,mustBeInRange(DropdownFontColor,0,1)} = [.9 .9 .9]
        ListboxBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(ListboxBackgroundColor,0,1)} = [0.07058823529411765 0.07058823529411765 0.07058823529411765]
        ListboxFontColor (1,3) double {mustBeFinite,mustBeInRange(ListboxFontColor,0,1)} = [.9 .9 .9]
        TreeBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(TreeBackgroundColor,0,1)} = [0.07058823529411765 0.07058823529411765 0.07058823529411765]
        TreeFontColor (1,3) double {mustBeFinite,mustBeInRange(TreeFontColor,0,1)} = [.9 .9 .9]
        LabelFontColor (1,3) double {mustBeFinite,mustBeInRange(LabelFontColor,0,1)} = [0.9 0.9 0.9]
        ButtonFontColor (1,3) double {mustBeFinite,mustBeInRange(ButtonFontColor,0,1)} = [.9 .9 .9]
        DialogTitleFontColor (1,3) double {mustBeFinite,mustBeInRange(DialogTitleFontColor,0,1)} = [0.9 0.9 0.9]
        DialogPrimaryButtonFontColor (1,3) double {mustBeFinite,mustBeInRange(DialogPrimaryButtonFontColor,0,1)} = [0.9 0.9 0.9]
        LogBackgroundColor (1,3) double {mustBeFinite,mustBeInRange(LogBackgroundColor,0,1)} = [0.07058823529411765 0.07058823529411765 0.07058823529411765]
        LogFontColor (1,3) double {mustBeFinite,mustBeInRange(LogFontColor,0,1)} = [.9 .9 .9]
    end

    events
        Changed
        GUIStyleChanged
    end

    methods
        function values = toStruct(obj)
        %TOSTRUCT Snapshot the palette for settings persistence and preset matching.

            values = struct();
            for name = string(properties(obj)).'
                values.(name) = obj.(name);
            end
        end

        function fromStruct(obj,values)
        %FROMSTRUCT Apply recognized fields through their validated setters.

            for name = string(properties(obj)).'
                if isfield(values,name)
                    % JSON may decode RGB vectors as columns.
                    obj.(name) = reshape(values.(name),1,[]);
                end
            end
        end

        function set.MATLABTheme(obj,value)
        %SET.MATLABTHEME Store the MATLAB figure theme and notify settings listeners.

            old = obj.MATLABTheme;
            obj.MATLABTheme = value;
            obj.emitChange("MATLABTheme",old,obj.MATLABTheme);
        end

        function set.BorderColor(obj,value)
            old = obj.BorderColor;
            obj.BorderColor = value;
            obj.emitChange("BorderColor",old,obj.BorderColor);
        end

        function set.BackgroundColor(obj,value)
            old = obj.BackgroundColor;
            obj.BackgroundColor = value;
            obj.emitChange("BackgroundColor",old,obj.BackgroundColor);
        end

        function set.LeftPaneBackgroundColor(obj,value)
            old = obj.LeftPaneBackgroundColor;
            obj.LeftPaneBackgroundColor = value;
            obj.emitChange("LeftPaneBackgroundColor",old,obj.LeftPaneBackgroundColor);
        end

        function set.RightPaneBackgroundColor(obj,value)
            old = obj.RightPaneBackgroundColor;
            obj.RightPaneBackgroundColor = value;
            obj.emitChange("RightPaneBackgroundColor",old,obj.RightPaneBackgroundColor);
        end

        function set.PanelTitleBackgroundColor(obj,value)
            old = obj.PanelTitleBackgroundColor;
            obj.PanelTitleBackgroundColor = value;
            obj.emitChange("PanelTitleBackgroundColor",old,obj.PanelTitleBackgroundColor);
        end

        function set.PanelBackgroundColor(obj,value)
            old = obj.PanelBackgroundColor;
            obj.PanelBackgroundColor = value;
            obj.emitChange("PanelBackgroundColor",old,obj.PanelBackgroundColor);
        end

        function set.AccordionTitleBackgroundColor(obj,value)
            old = obj.AccordionTitleBackgroundColor;
            obj.AccordionTitleBackgroundColor = value;
            obj.emitChange("AccordionTitleBackgroundColor",old,obj.AccordionTitleBackgroundColor);
        end

        function set.AccordionPaneBackgroundColor(obj,value)
            old = obj.AccordionPaneBackgroundColor;
            obj.AccordionPaneBackgroundColor = value;
            obj.emitChange("AccordionPaneBackgroundColor",old,obj.AccordionPaneBackgroundColor);
        end

        function set.ButtonBackgroundColor(obj,value)
            old = obj.ButtonBackgroundColor;
            obj.ButtonBackgroundColor = value;
            obj.emitChange("ButtonBackgroundColor",old,obj.ButtonBackgroundColor);
        end

        function set.EditfieldBackgroundColor(obj,value)
            old = obj.EditfieldBackgroundColor;
            obj.EditfieldBackgroundColor = value;
            obj.emitChange("EditfieldBackgroundColor",old,obj.EditfieldBackgroundColor);
        end

        function set.DialogBackgroundColor(obj,value)
            old = obj.DialogBackgroundColor;
            obj.DialogBackgroundColor = value;
            obj.emitChange("DialogBackgroundColor",old,obj.DialogBackgroundColor);
        end

        function set.DialogTitleBackgroundColor(obj,value)
            old = obj.DialogTitleBackgroundColor;
            obj.DialogTitleBackgroundColor = value;
            obj.emitChange("DialogTitleBackgroundColor",old,obj.DialogTitleBackgroundColor);
        end

        function set.DialogContentBackgroundColor(obj,value)
            old = obj.DialogContentBackgroundColor;
            obj.DialogContentBackgroundColor = value;
            obj.emitChange("DialogContentBackgroundColor",old,obj.DialogContentBackgroundColor);
        end

        function set.DialogPrimaryButtonBackgroundColor(obj,value)
            old = obj.DialogPrimaryButtonBackgroundColor;
            obj.DialogPrimaryButtonBackgroundColor = value;
            obj.emitChange("DialogPrimaryButtonBackgroundColor",old,obj.DialogPrimaryButtonBackgroundColor);
        end

        function set.FooterBackgroundColor(obj,value)
            old = obj.FooterBackgroundColor;
            obj.FooterBackgroundColor = value;
            obj.emitChange("FooterBackgroundColor",old,obj.FooterBackgroundColor);
        end

        function set.FooterFontColor(obj,value)
            old = obj.FooterFontColor;
            obj.FooterFontColor = value;
            obj.emitChange("FooterFontColor",old,obj.FooterFontColor);
        end

        function set.PanelTitleFontColor(obj,value)
            old = obj.PanelTitleFontColor;
            obj.PanelTitleFontColor = value;
            obj.emitChange("PanelTitleFontColor",old,obj.PanelTitleFontColor);
        end

        function set.AccordionCollapsedTitleFontColor(obj,value)
            old = obj.AccordionCollapsedTitleFontColor;
            obj.AccordionCollapsedTitleFontColor = value;
            obj.emitChange("AccordionCollapsedTitleFontColor",old,obj.AccordionCollapsedTitleFontColor);
        end

        function set.AccordionTitleFontColor(obj,value)
            old = obj.AccordionTitleFontColor;
            obj.AccordionTitleFontColor = value;
            obj.emitChange("AccordionTitleFontColor",old,obj.AccordionTitleFontColor);
        end

        function set.AccordionHoverTitleBackgroundColor(obj,value)
            old = obj.AccordionHoverTitleBackgroundColor;
            obj.AccordionHoverTitleBackgroundColor = value;
            obj.emitChange("AccordionHoverTitleBackgroundColor",old,obj.AccordionHoverTitleBackgroundColor);
        end

        function set.EditfieldFontColor(obj,value)
            old = obj.EditfieldFontColor;
            obj.EditfieldFontColor = value;
            obj.emitChange("EditfieldFontColor",old,obj.EditfieldFontColor);
        end

        function set.DropdownBackgroundColor(obj,value)
            old = obj.DropdownBackgroundColor;
            obj.DropdownBackgroundColor = value;
            obj.emitChange("DropdownBackgroundColor",old,obj.DropdownBackgroundColor);
        end

        function set.DropdownFontColor(obj,value)
            old = obj.DropdownFontColor;
            obj.DropdownFontColor = value;
            obj.emitChange("DropdownFontColor",old,obj.DropdownFontColor);
        end

        function set.ListboxBackgroundColor(obj,value)
            old = obj.ListboxBackgroundColor;
            obj.ListboxBackgroundColor = value;
            obj.emitChange("ListboxBackgroundColor",old,obj.ListboxBackgroundColor);
        end

        function set.ListboxFontColor(obj,value)
            old = obj.ListboxFontColor;
            obj.ListboxFontColor = value;
            obj.emitChange("ListboxFontColor",old,obj.ListboxFontColor);
        end

        function set.TreeBackgroundColor(obj,value)
            old = obj.TreeBackgroundColor;
            obj.TreeBackgroundColor = value;
            obj.emitChange("TreeBackgroundColor",old,obj.TreeBackgroundColor);
        end

        function set.TreeFontColor(obj,value)
            old = obj.TreeFontColor;
            obj.TreeFontColor = value;
            obj.emitChange("TreeFontColor",old,obj.TreeFontColor);
        end

        function set.LabelFontColor(obj,value)
            old = obj.LabelFontColor;
            obj.LabelFontColor = value;
            obj.emitChange("LabelFontColor",old,obj.LabelFontColor);
        end

        function set.ButtonFontColor(obj,value)
            old = obj.ButtonFontColor;
            obj.ButtonFontColor = value;
            obj.emitChange("ButtonFontColor",old,obj.ButtonFontColor);
        end

        function set.DialogTitleFontColor(obj,value)
            old = obj.DialogTitleFontColor;
            obj.DialogTitleFontColor = value;
            obj.emitChange("DialogTitleFontColor",old,obj.DialogTitleFontColor);
        end

        function set.DialogPrimaryButtonFontColor(obj,value)
            old = obj.DialogPrimaryButtonFontColor;
            obj.DialogPrimaryButtonFontColor = value;
            obj.emitChange("DialogPrimaryButtonFontColor",old,obj.DialogPrimaryButtonFontColor);
        end

        function set.LogBackgroundColor(obj,value)
            old = obj.LogBackgroundColor;
            obj.LogBackgroundColor = value;
            obj.emitChange("LogBackgroundColor",old,obj.LogBackgroundColor);
        end

        function set.LogFontColor(obj,value)
            old = obj.LogFontColor;
            obj.LogFontColor = value;
            obj.emitChange("LogFontColor",old,obj.LogFontColor);
        end

    end

    methods (Access=private)
        function emitChange(obj,name,old,value)
        %EMITCHANGE Notify settings listeners only when a palette value changes.

            if ~isequal(old,value)
                event = oops.config.ChangeEvent("GUIStyle",name,old,value);
                notify(obj,'GUIStyleChanged',event);
                notify(obj,'Changed',event);
            end
        end
    end
end
