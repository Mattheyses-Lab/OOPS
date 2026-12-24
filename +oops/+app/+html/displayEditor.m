function result = displayEditor(project,request,readAuxiliaryPlane)
%DISPLAYEDITOR Read and edit the model-backed appearance of an image domain.
    if nargin < 3, readAuxiliaryPlane = @(assignment) assignment.getPlane(); end
    domain = string(request.domain);
    if ~ismember(domain,["Intensity","Order","Azimuth","Mask"])
        error('oops:html:UnknownDisplayDomain','Unknown image display domain.');
    end
    id = string(request.channel);
    image = project.ActiveImage;
    channel = project.Channels.findByID(id);
    settings = project.Settings;
    display = settings.Display;
    maps = settings.Colormaps;
    modeProperty = domain+"ColorMode";
    intensity = domain == "Intensity";
    action = string(request.action);

    if action ~= "read"
        target = string(request.image);
        if (~isempty(image) && image.ID ~= target) || (isempty(image) && target ~= "")
            result = [];
            return;
        end
    end

    changes = struct();
    if action == "adjustmentLUT"
        style = request.value;
        if string(style.Mode) == "colors"
            [~,rgb] = matlabx.image.normalizeComponentColor(string(style.Color));
            map = linspace(0,1,256).'*rgb;
        elseif domain == "Azimuth"
            previewMaps = oops.config.Colormaps();
            previewMaps.setMap(domain,string(style.LUT),string(style.Category));
            map = oops.render.azimuthImageColormap(previewMaps);
        else
            map = matlabx.colors.maps.Registry.map(string(style.LUT),string(style.Category));
        end
        result = struct('PreviewLUT',map);
        return;
    elseif action == "adjust"
        changes = request.value;
    elseif action == "mode"
        changes.Mode = request.value;
    elseif action == "color"
        changes.Color = request.value;
    elseif action == "lut"
        changes.LUT = request.value.name;
        changes.Category = request.value.category;
    end
    if intensity && isempty(channel) && ~isempty(fieldnames(changes)), result = []; return; end
    if isfield(changes,'Mode'), display.(modeProperty) = string(changes.Mode); end
    if isfield(changes,'Color')
        name = string(changes.Color);
        if intensity
            [~,rgb] = matlabx.image.normalizeComponentColor(name);
            channel.setColor(rgb);
            project.markDirty();
        else
            maps.(domain+"Color") = name;
        end
    end
    if isfield(changes,'LUT')
        name = string(changes.LUT);
        category = string(changes.Category);
        if intensity
            channel.setColormap(name,category);
            project.markDirty();
        else
            maps.setMap(domain,name,category);
        end
    end

    appearance = struct('Mode',display.(modeProperty),'Color',"gray",'LUT',"gray",'Category',"MATLAB");
    if intensity && ~isempty(channel)
        color = oops.render.canonicalComponentColor(channel.Color);
        if color ~= "", appearance.Color = color; end
        appearance.LUT = channel.Colormap;
        appearance.Category = channel.ColormapCategory;
    elseif ~intensity
        appearance.Color = maps.(domain+"Color");
        appearance.LUT = maps.(domain);
        appearance.Category = maps.(domain+"Category");
    end

    assignment = [];
    primary = false;
    values = [];
    if ~isempty(image)
        if intensity && ~isempty(channel)
            primary = isequal(id,image.PrimaryChannelID);
            if primary
                values = oops.analysis.Analyzer.ensureAverageIntensity(image);
            else
                assignment = image.getAuxiliaryChannel(id);
                if ~isempty(assignment), values = readAuxiliaryPlane(assignment); end
            end
        elseif domain == "Order"
            values = image.Order;
        end
    end

    policy = struct('KeepAuto',false,'Lock',false,'LockedRange',[],'AutoScaleMethod',"Light contrast");
    limits = [0 1];
    bounds = limits;
    native = [-realmax realmax];
    integral = false;
    histogram = [];
    available = ~isempty(values);
    adjustmentRanges = struct();
    if available
        if primary
            [detector,~] = oops.analysis.detectorRange(image.Input);
            if ~isempty(detector), native = detector; integral = true; end
        elseif domain == "Order"
            native = [0 1];
        elseif isinteger(values) || islogical(values)
            integral = true;
            native = [0 1];
            if isinteger(values)
                native = [double(intmin(class(values))) double(intmax(class(values)))];
            end
        end
        policy = readPolicy();
        [limits,bounds,ranges] = readLimits();
        switch action
            case "adjust"
                % Store image-local limits separately from the domain policy.
                if isfield(changes,'Limits'), storeLimits(changes.Limits); end
                for property = ["AutoScaleMethod","KeepAuto","LockedRange","Lock"]
                    if isfield(changes,property)
                        setPolicy(property,changes.(property));
                    end
                end
            case "scale"
                selection = request.value;
                mode = string(selection.mode);
                mustBeMember(mode,["","auto","lock"]);
                setPolicy("AutoScaleMethod",string(selection.method));
                setPolicy("KeepAuto",mode == "auto");
                setPolicy("Lock",mode == "lock");
                if mode == "lock"
                    setPolicy("LockedRange",bounded(selection.limits));
                elseif mode == "" && isfield(selection,'automaticMethod')
                    range = oops.render.automaticDisplayRange( ...
                        readStatistics(),string(selection.automaticMethod),ranges.Reset);
                    storeLimits(range);
                end
            case "limits"
                value = bounded(request.value);
                if storeLimits(value)
                    setPolicy("KeepAuto",false);
                    if policy.Lock, setPolicy("LockedRange",value); end
                end
        end
        if ~ismember(action,["read","readAdjustment"])
            policy = readPolicy();
            [limits,bounds] = readLimits();
        end
        if bounds(1) >= bounds(2), bounds(2) = bounds(1)+1; end
        if limits(1) >= limits(2), limits = bounds; end
        if ismember(action,["read","readAdjustment"])
            histogram = struct('Counts',histcounts(double(values),linspace(bounds(1),bounds(2),65)), ...
                'Domain',bounds);
        end
    end

    if available && action == "readAdjustment"
        if isempty(assignment)
            localRange = image.getDisplayRange(domain);
        else
            localRange = assignment.DisplayRange;
        end
        methods = ["Light contrast","Medium contrast","Strong contrast","Zero to max","Data range"];
        reset = bounded(ranges.Reset);
        if reset(1) >= reset(2), reset = limits; end
        statistics = readStatistics();
        automatic = zeros(numel(methods),2);
        for index = 1:numel(methods)
            automatic(index,:) = bounded(oops.render.automaticDisplayRange(statistics,methods(index),reset));
            if automatic(index,1) >= automatic(index,2), automatic(index,:) = reset; end
        end
        if isempty(localRange), localRange = reset; end
        localRange = bounded(localRange);
        if localRange(1) >= localRange(2), localRange = reset; end
        adjustmentRanges = struct('Methods',{cellstr(methods)},'Auto',automatic, ...
            'Local',localRange);
    end
    result = struct('AdjustmentRanges',adjustmentRanges,'Appearance',appearance,'Limits',limits,'Range',bounds,'NativeRange',native, ...
        'Histogram',histogram,'Available',available,'Integer',integral,'Policy',policy);

    function statistics = readStatistics()
        if isempty(assignment)
            statistics = image.getDisplayStatistics(domain);
        else
            statistics = assignment.getDisplayStatistics(values);
        end
    end

    function value = bounded(value)
        value = reshape(double(value),1,[]);
        value = max(native(1),min(native(2),value));
        if primary, value = oops.render.normalizeIntensityDisplayRange(image,value); end
    end

    function stored = storeLimits(value)
        value = bounded(value);
        stored = numel(value) == 2 && all(isfinite(value)) && value(1) < value(2);
        if ~stored, return; end
        if isempty(assignment)
            image.setDisplayRange(domain,value);
        else
            image.setAuxiliaryDisplayRange(id,value);
        end
    end

    function value = readPolicy()
        if ~isempty(assignment)
            value = display.auxiliaryPolicy(id);
        else
            value = struct('KeepAuto',display.("KeepAutoDisplay"+domain), ...
                'Lock',display.("LockDisplay"+domain),'LockedRange',display.("LockedDisplayRange"+domain), ...
                'AutoScaleMethod',display.(domain+"AutoScaleMethod"));
        end
    end

    function [value,range,actions] = readLimits()
        if ~isempty(assignment)
            [value,range,actions] = oops.render.auxiliaryDisplayLimits(assignment,settings,values);
        else
            [value,range,actions] = oops.render.displayLimits(image,domain,settings);
        end
    end

    function setPolicy(name,value)
        if ~isempty(assignment)
            display.setAuxiliaryPolicy(id,name,value);
            return;
        end
        switch name
            case "KeepAuto", property = "KeepAutoDisplay"+domain;
            case "Lock", property = "LockDisplay"+domain;
            case "LockedRange", property = "LockedDisplayRange"+domain;
            otherwise, property = domain+"AutoScaleMethod";
        end
        display.(property) = value;
    end
end
