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

    switch action
        case "mode"
            display.(modeProperty) = string(request.value);
        case "color"
            name = string(request.value);
            if intensity
                [~,rgb] = matlabx.image.normalizeComponentColor(name);
                channel.setColor(rgb);
                project.markDirty();
            else
                maps.(domain+"Color") = name;
            end
        case "lut"
            name = string(request.value.name);
            category = string(request.value.category);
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
            case {"reset","auto","limits"}
                switch action
                    case "reset", value = ranges.Reset;
                    case "auto", value = ranges.Auto;
                    otherwise, value = reshape(double(request.value),1,[]);
                end
                value = max(native(1),min(native(2),value));
                if primary, value = oops.render.normalizeIntensityDisplayRange(image,value); end
                if numel(value) == 2 && all(isfinite(value)) && value(1) < value(2)
                    if isempty(assignment)
                        image.setDisplayRange(domain,value);
                    else
                        image.setAuxiliaryDisplayRange(id,value);
                    end
                    setPolicy("KeepAuto",false);
                    if policy.Lock, setPolicy("LockedRange",value); end
                end
            case "keepAuto"
                setPolicy("KeepAuto",~policy.KeepAuto);
            case "lock"
                if ~policy.Lock, setPolicy("LockedRange",limits); end
                setPolicy("Lock",~policy.Lock);
            case "method"
                setPolicy("AutoScaleMethod",string(request.value));
        end
        if action ~= "read"
            policy = readPolicy();
            [limits,bounds] = readLimits();
        end
        if bounds(1) >= bounds(2), bounds(2) = bounds(1)+1; end
        if limits(1) >= limits(2), limits = bounds; end
        if action == "read"
            histogram = struct('Counts',histcounts(double(values),linspace(bounds(1),bounds(2),65)), ...
                'Domain',bounds);
        end
    end

    result = struct('Appearance',appearance,'Limits',limits,'Range',bounds,'NativeRange',native, ...
        'Histogram',histogram,'Available',available,'Integer',integral,'Policy',policy);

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
