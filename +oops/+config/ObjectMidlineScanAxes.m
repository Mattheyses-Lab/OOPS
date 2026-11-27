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
        LabelFontSizeMultiplier_ (1,1) double {mustBeFinite,mustBePositive} = 1
        TitleFontSizeMultiplier_ (1,1) double {mustBeFinite,mustBePositive} = 1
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
        BackgroundColor
        AxesColor
        ForegroundColor
        FontName
        FontUnits
        FontSize
        LabelFontSizeMultiplier
        TitleFontSizeMultiplier
        TitleVisible
        GridVisible
        BoxVisible
        AxisLineWidth
        TickLength
        TickDirection
        XLimits
        YLimits
        RightYLimits
        LeftYColor
        RightYColor
        XTickInterval
        YTickInterval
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

        function value = get.LabelFontSizeMultiplier(obj)
            value = obj.LabelFontSizeMultiplier_;
        end

        function set.LabelFontSizeMultiplier(obj,value)
            obj.setValue("LabelFontSizeMultiplier",value);
        end

        function value = get.TitleFontSizeMultiplier(obj)
            value = obj.TitleFontSizeMultiplier_;
        end

        function set.TitleFontSizeMultiplier(obj,value)
            obj.setValue("TitleFontSizeMultiplier",value);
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
                'LabelFontSizeMultiplier',obj.LabelFontSizeMultiplier, ...
                'TitleFontSizeMultiplier',obj.TitleFontSizeMultiplier, ...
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
