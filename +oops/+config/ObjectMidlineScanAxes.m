% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef ObjectMidlineScanAxes < handle
%OBJECTMIDLINESCANAXES Requested axes properties and factory defaults.

    properties (Access=private)
        BackgroundColor_ double = []
        AxesColor_  = []
        ForegroundColor_ double = []
        FontName_ (1,1) string = "Helvetica"
        FontUnits_ (1,1) string {mustBeMember(FontUnits_,["points","pixels"])} = "points"
        FontSize_ (1,1) double {mustBeFinite,mustBePositive} = 12
        LabelFontSize_ (1,1) double {mustBeFinite,mustBePositive} = 12
        TitleFontSize_ (1,1) double {mustBeFinite,mustBePositive} = 12
        TitleVisible_ (1,1) logical = true
        GridVisible_ (1,1) logical = false
        BoxVisible_ (1,1) logical = false
        AxisLineWidth_ (1,1) double {mustBeFinite,mustBePositive} = 0.5
        TickLength_ (1,2) double {mustBeFinite,mustBeNonnegative} = [0.01 0.025]
        TickDirection_ (1,1) string {mustBeMember(TickDirection_,["in","out","both","none"])} = "in"
        XLimits_  = []
        YLimits_  = []
        RightYLimits_ = []
        LeftYColor_ double {mustBeFinite,mustBeInRange(LeftYColor_,0,1)} = []
        RightYColor_ double {mustBeFinite,mustBeInRange(RightYColor_,0,1)} = []
        XTickInterval_  = []
        YTickInterval_  = []
        LegendVisible_ (1,1) string {mustBeMember(LegendVisible_,["default","on","off"])} = "default"
    end

    properties (Dependent)
        % RGB override for the outer plot canvas, empty for the renderer default.
        BackgroundColor
        % RGB override for the surface behind the plot data, empty for the renderer default.
        AxesColor
        % RGB override for axes lines and text, empty for the renderer default.
        ForegroundColor
        % Font family used for the axes text.
        FontName
        % Unit for the tick, label, and title font sizes.
        FontUnits
        % Font size for tick labels.
        FontSize
        % Explicit font size for axis labels.
        LabelFontSize
        % Explicit font size for the plot title.
        TitleFontSize
        % Whether the plot title is displayed.
        TitleVisible
        % Whether grid lines are requested.
        GridVisible
        % Whether an outline is drawn around the plot area.
        BoxVisible
        % Stroke width for the axis lines.
        AxisLineWidth
        % Pair of tick-length settings in the axes property format.
        TickLength
        % Direction of tick marks relative to each axes line.
        TickDirection
        % Manual [minimum maximum] range for X, empty for automatic limits.
        XLimits
        % Manual [minimum maximum] range for primary Y, empty for automatic limits.
        YLimits
        % Manual [minimum maximum] range for secondary Y, empty for automatic limits.
        RightYLimits
        % RGB override for the primary Y axis, empty to inherit the foreground color.
        LeftYColor
        % RGB override for the secondary Y axis, empty to inherit the foreground color.
        RightYColor
        % Spacing between X ticks in axis units, empty for automatic spacing.
        XTickInterval
        % Spacing between primary Y ticks in axis units, empty for automatic spacing.
        YTickInterval
        % Explicit legend visibility or the plot renderer’s default policy.
        LegendVisible
    end

    events
        Changed
        ObjectMidlineScanAxesChanged
    end

    methods
        function value = get.BackgroundColor(obj)
            value = obj.BackgroundColor_;
        end

        function set.BackgroundColor(obj,value)
            obj.setValue("BackgroundColor",value);
        end

        function value = get.AxesColor(obj)
            value = obj.AxesColor_;
        end

        function set.AxesColor(obj,value)
            obj.setValue("AxesColor",value);
        end

        function value = get.ForegroundColor(obj)
            value = obj.ForegroundColor_;
        end

        function set.ForegroundColor(obj,value)
            obj.setValue("ForegroundColor",value);
        end

        function value = get.FontName(obj)
            value = obj.FontName_;
        end

        function set.FontName(obj,value)
            obj.setValue("FontName",value);
        end

        function value = get.FontUnits(obj)
            value = obj.FontUnits_;
        end

        function set.FontUnits(obj,value)
            obj.setValue("FontUnits",value);
        end

        function value = get.FontSize(obj)
            value = obj.FontSize_;
        end

        function set.FontSize(obj,value)
            obj.setValue("FontSize",value);
        end

        function value = get.LabelFontSize(obj)
            value = obj.LabelFontSize_;
        end

        function set.LabelFontSize(obj,value)
            obj.setValue("LabelFontSize",value);
        end

        function value = get.TitleFontSize(obj)
            value = obj.TitleFontSize_;
        end

        function set.TitleFontSize(obj,value)
            obj.setValue("TitleFontSize",value);
        end

        function value = get.TitleVisible(obj)
            value = obj.TitleVisible_;
        end

        function set.TitleVisible(obj,value)
            obj.setValue("TitleVisible",value);
        end

        function value = get.GridVisible(obj)
            value = obj.GridVisible_;
        end

        function set.GridVisible(obj,value)
            obj.setValue("GridVisible",value);
        end

        function value = get.BoxVisible(obj)
            value = obj.BoxVisible_;
        end

        function set.BoxVisible(obj,value)
            obj.setValue("BoxVisible",value);
        end

        function value = get.AxisLineWidth(obj)
            value = obj.AxisLineWidth_;
        end

        function set.AxisLineWidth(obj,value)
            obj.setValue("AxisLineWidth",value);
        end

        function value = get.TickLength(obj)
            value = obj.TickLength_;
        end

        function set.TickLength(obj,value)
            obj.setValue("TickLength",value);
        end

        function value = get.TickDirection(obj)
            value = obj.TickDirection_;
        end

        function set.TickDirection(obj,value)
            obj.setValue("TickDirection",value);
        end

        function value = get.XLimits(obj)
            value = obj.XLimits_;
        end

        function set.XLimits(obj,value)
            obj.setValue("XLimits",value);
        end

        function value = get.YLimits(obj)
            value = obj.YLimits_;
        end

        function set.YLimits(obj,value)
            obj.setValue("YLimits",value);
        end

        function value = get.RightYLimits(obj)
            value = obj.RightYLimits_;
        end

        function set.RightYLimits(obj,value)
            obj.setValue("RightYLimits",value);
        end

        function value = get.LeftYColor(obj)
            value = obj.LeftYColor_;
        end

        function set.LeftYColor(obj,value)
            obj.setValue("LeftYColor",value);
        end

        function value = get.RightYColor(obj)
            value = obj.RightYColor_;
        end

        function set.RightYColor(obj,value)
            obj.setValue("RightYColor",value);
        end

        function value = get.XTickInterval(obj)
            value = obj.XTickInterval_;
        end

        function set.XTickInterval(obj,value)
            obj.setValue("XTickInterval",value);
        end

        function value = get.YTickInterval(obj)
            value = obj.YTickInterval_;
        end

        function set.YTickInterval(obj,value)
            obj.setValue("YTickInterval",value);
        end

        function value = get.LegendVisible(obj)
            value = obj.LegendVisible_;
        end

        function set.LegendVisible(obj,value)
            obj.setValue("LegendVisible",value);
        end

        function S = toStruct(obj)
            S = struct( ...
                'BackgroundColor',obj.BackgroundColor, ...
                'AxesColor',obj.AxesColor, ...
                'ForegroundColor',obj.ForegroundColor, ...
                'FontName',obj.FontName, ...
                'FontUnits',obj.FontUnits, ...
                'FontSize',obj.FontSize, ...
                'LabelFontSize',obj.LabelFontSize, ...
                'TitleFontSize',obj.TitleFontSize, ...
                'TitleVisible',obj.TitleVisible, ...
                'GridVisible',obj.GridVisible, ...
                'BoxVisible',obj.BoxVisible, ...
                'AxisLineWidth',obj.AxisLineWidth, ...
                'TickLength',obj.TickLength, ...
                'TickDirection',obj.TickDirection, ...
                'XLimits',obj.XLimits, ...
                'YLimits',obj.YLimits, ...
                'RightYLimits',obj.RightYLimits, ...
                'LeftYColor',obj.LeftYColor, ...
                'RightYColor',obj.RightYColor, ...
                'XTickInterval',obj.XTickInterval, ...
                'YTickInterval',obj.YTickInterval, ...
                'LegendVisible',obj.LegendVisible);
        end

        function fromStruct(obj,S)
            validateattributes(S,{'struct'},{'scalar'});
            for name = string(fieldnames(obj.toStruct())).'
                if isfield(S,name)
                    obj.(name) = S.(name);
                end
            end
        end
    end

    methods (Access=private)
        function setValue(obj,name,value)
            try
                property = name + "_";
                old = obj.(property);
                if isnumeric(value) && isvector(value)
                    value = reshape(value,1,[]);
                elseif ischar(value)
                    value = string(value);
                end
                obj.(property) = value;
                value = obj.(property);
                if isequaln(old,value), return; end

                event = oops.config.ChangeEvent("ObjectMidlineScanAxes",name,old,value);
                notify(obj,'ObjectMidlineScanAxesChanged',event);
                notify(obj,'Changed',event);
            catch ME
                oops.Log.EXCEPTION(ME);
                rethrow(ME);
            end
        end
    end
end
