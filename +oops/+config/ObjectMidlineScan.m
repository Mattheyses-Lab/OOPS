classdef ObjectMidlineScan < handle
%OBJECTMIDLINESCAN Sampling and line appearance for object midline scans.
    properties (Access=private)
        IncludeAuxiliary_ (1,1) logical = false
        Source_ (1,1) string {mustBeMember(Source_,["Order","Intensity","Order and Intensity","Auxiliary","Auxiliary + order"])} = "Order"
        AlongStep_ (1,1) double {mustBeFinite,mustBePositive} = 0.1
        CrossStep_ (1,1) double {mustBeFinite,mustBePositive} = 0.1
        Width_ (1,1) double {mustBeFinite,mustBePositive} = 5
        Interpolation_ (1,1) string {mustBeMember(Interpolation_,["linear","nearest","cubic"])} = "linear"
        Smoothing_ (1,1) double {mustBeFinite,mustBePositive,mustBeInteger} = 1
        Normalize_ (1,1) logical = false
        OrderColor_ (1,3) double {mustBeFinite,mustBeInRange(OrderColor_,0,1)} = [0 .447 .741]
        OrderWidth_ (1,1) double {mustBeFinite,mustBePositive} = 1.5
        OrderStyle_ (1,1) string {mustBeMember(OrderStyle_,["-","--",":","-."])} = "-"
        IntensityColor_ (1,3) double {mustBeFinite,mustBeInRange(IntensityColor_,0,1)} = [.85 .325 .098]
        IntensityWidth_ (1,1) double {mustBeFinite,mustBePositive} = 1.5
        IntensityStyle_ (1,1) string {mustBeMember(IntensityStyle_,["-","--",":","-."])} = "-"
    end
    properties (Dependent)
        Source
        IncludeAuxiliary
        AlongStep
        CrossStep
        Width
        Interpolation
        Smoothing
        Normalize
        OrderColor
        OrderWidth
        OrderStyle
        IntensityColor
        IntensityWidth
        IntensityStyle
    end
    events
        Changed
        ObjectMidlineScanChanged
    end
    methods
        function v = get.IncludeAuxiliary(obj), v = obj.IncludeAuxiliary_; end
        function set.IncludeAuxiliary(obj,v), obj.setValue("IncludeAuxiliary",v); end
        function v = get.Source(obj), v = obj.Source_; end
        function set.Source(obj,v), obj.setValue("Source",v); end
        function v = get.AlongStep(obj), v = obj.AlongStep_; end
        function set.AlongStep(obj,v), obj.setValue("AlongStep",v); end
        function v = get.CrossStep(obj), v = obj.CrossStep_; end
        function set.CrossStep(obj,v), obj.setValue("CrossStep",v); end
        function v = get.Width(obj), v = obj.Width_; end
        function set.Width(obj,v), obj.setValue("Width",v); end
        function v = get.Interpolation(obj), v = obj.Interpolation_; end
        function set.Interpolation(obj,v), obj.setValue("Interpolation",v); end
        function v = get.Smoothing(obj), v = obj.Smoothing_; end
        function set.Smoothing(obj,v), obj.setValue("Smoothing",v); end
        function v = get.Normalize(obj), v = obj.Normalize_; end
        function set.Normalize(obj,v), obj.setValue("Normalize",v); end
        function v = get.OrderColor(obj), v = obj.OrderColor_; end
        function set.OrderColor(obj,v), obj.setValue("OrderColor",v); end
        function v = get.OrderWidth(obj), v = obj.OrderWidth_; end
        function set.OrderWidth(obj,v), obj.setValue("OrderWidth",v); end
        function v = get.OrderStyle(obj), v = obj.OrderStyle_; end
        function set.OrderStyle(obj,v), obj.setValue("OrderStyle",v); end
        function v = get.IntensityColor(obj), v = obj.IntensityColor_; end
        function set.IntensityColor(obj,v), obj.setValue("IntensityColor",v); end
        function v = get.IntensityWidth(obj), v = obj.IntensityWidth_; end
        function set.IntensityWidth(obj,v), obj.setValue("IntensityWidth",v); end
        function v = get.IntensityStyle(obj), v = obj.IntensityStyle_; end
        function set.IntensityStyle(obj,v), obj.setValue("IntensityStyle",v); end

        function S = toStruct(obj)
            S = struct();
            for name = reshape(string(properties(obj)),1,[])
                S.(name) = obj.(name);
            end
        end

        function fromStruct(obj,S)
            validateattributes(S,{'struct'},{'scalar'});
            for name = reshape(string(properties(obj)),1,[])
                if isfield(S,name), obj.(name) = S.(name); end
            end
        end
    end

    methods (Access=private)
        function setValue(obj,name,value)
            property = name+"_";
            old = obj.(property);
            if endsWith(name,"Color"), value = reshape(value,1,[]); end
            obj.(property) = value;
            value = obj.(property);
            if isequaln(old,value), return; end
            event = oops.config.ChangeEvent("ObjectMidlineScan",name,old,value);
            notify(obj,'ObjectMidlineScanChanged',event);
            notify(obj,'Changed',event);
        end
    end
end
