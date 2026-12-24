function result = displayEditor(project,request,readAuxiliaryPlane)
%DISPLAYEDITOR Read and edit the model-backed appearance of an image domain.

    if nargin < 3, readAuxiliaryPlane = @(assignment) assignment.getPlane(); end
    % Read the display domain that owns this control. Intensity has per-channel appearance and
    % limits.
    domain = string(request.domain);

    if ~ismember(domain,["Intensity","Order","Azimuth","Mask"])
        error('oops:html:UnknownDisplayDomain','Unknown image display domain.');
    end

    % Read the semantic intensity channel ID from the request rather than relying on a component
    % index.
    id = string(request.channel);

    % Resolve current model objects once. A later active-image check rejects edits from a stale
    % control.
    image = project.ActiveImage;

    % Look up the matching project channel definition. Non-intensity domains use project colormap
    % settings.
    channel = project.Channels.findByID(id);

    % Use the active project settings as the source of display policy.
    settings = project.Settings;

    % The display domain stores color mode, limits policies, and autoscale methods.
    display = settings.Display;

    % The colormap domain supplies colors or LUTs for non-intensity images.
    maps = settings.Colormaps;

    % Construct the setting name used to read or update the domain’s color mode.
    modeProperty = domain+"ColorMode";

    % Handle intensity separately because its display configuration belongs to a channel.
    intensity = domain == "Intensity";

    % Distinguish reads, one-field edits, composite adjustments, and preview-only LUT requests.
    action = string(request.action);

    if action ~= "read"
        % Compare the image named by the control with the active image before applying any edit.
        target = string(request.image);

        if (~isempty(image) && image.ID ~= target) || (isempty(image) && target ~= "")
            result = [];
            return;
        end
    end

    % Collect only the appearance fields supplied by this request before writing to the model.
    changes = struct();

    if action == "adjustmentLUT"
        % Build a temporary preview LUT from the requested style without committing it.
        style = request.value;

        if string(style.Mode) == "colors"
            [~,rgb] = matlabx.image.normalizeComponentColor(string(style.Color));
            map = linspace(0,1,256).'*rgb;
        elseif domain == "Azimuth"
            % Resolve the cyclic azimuth LUT through a temporary configuration so the current
            % project map is preserved.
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
        % Convert the requested color name before updating the channel or domain.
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

        % Resolve LUT names together with their registry category to distinguish maps with the
        % same name.
        category = string(changes.Category);

        if intensity
            channel.setColormap(name,category);
            project.markDirty();
        else
            maps.setMap(domain,name,category);
        end
    end

    % Initialize the appearance reply with grayscale defaults and replace them with the active
    % channel or domain settings.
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

    % An auxiliary channel needs a separate assignment on the active image before there is a plane
    % to display.
    assignment = [];

    % Track whether the selected intensity channel matches this image’s primary polarization
    % channel.
    primary = false;

    % Collect source pixels only for domains that use limits or histograms.
    values = [];

    if ~isempty(image)
        if intensity && ~isempty(channel)
            primary = isequal(id,image.PrimaryChannelID);

            if primary
                values = oops.analysis.Analyzer.ensureAverageIntensity(image);
            else
                % Look up the source assignment by channel ID so channel order can differ between
                % images.
                assignment = image.getAuxiliaryChannel(id);

                if ~isempty(assignment), values = readAuxiliaryPlane(assignment); end
            end
        elseif domain == "Order"
            values = image.Order;
        end
    end

    % Initialize the reply policy for a domain with no applicable pixels. A populated source
    % replaces these values with model settings.
    policy = struct('KeepAuto',false,'Lock',false,'LockedRange',[],'AutoScaleMethod',"Light contrast");

    % Display limits map values to the color ramp. Bounds describe the slider or histogram extent.
    limits = [0 1];

    % Start with the same slider extent until the model returns the source’s actual bounds.
    bounds = limits;

    % Start with the representable double range, then restrict it for integer data or order.
    native = [-realmax realmax];

    % Use continuous controls unless the selected source has an integer detector range.
    integral = false;

    % Only read requests need a new histogram. Edits can reuse the one already displayed.
    histogram = [];

    % Enable limits and autoscaling only when the active image provides samples for this domain.
    available = ~isempty(values);

    % Populate extra ranges only when the viewport opens its temporary adjustment editor.
    adjustmentRanges = struct();

    if available
        if primary
            [detector,~] = oops.io.detectorRange(image.Input);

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

        % Read the effective policy before applying edits so a manual limit change can preserve
        % the existing lock mode.
        policy = readPolicy();

        % Resolve current limits, the slider extent, and the default ranges for Reset and Auto.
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
                % Read the combined scaling mode, method, and optional locked range from the
                % browser.
                selection = request.value;

                % An empty mode means manual limits. Auto and lock are mutually exclusive.
                mode = string(selection.mode);
                mustBeMember(mode,["","auto","lock"]);
                setPolicy("AutoScaleMethod",string(selection.method));
                setPolicy("KeepAuto",mode == "auto");
                setPolicy("Lock",mode == "lock");

                if mode == "lock"
                    setPolicy("LockedRange",bounded(selection.limits));
                elseif mode == "" && isfield(selection,'automaticMethod')
                    % Calculate a one-shot automatic range when the user presses Auto without
                    % selecting Keep Auto.
                    range = oops.render.automaticDisplayRange( ...
                        readStatistics(),string(selection.automaticMethod),ranges.Reset);
                    storeLimits(range);
                end
            case "limits"
                % Clamp the dragged pair to the native range before storing it.
                value = bounded(request.value);

                if storeLimits(value)
                    setPolicy("KeepAuto",false);

                    if policy.Lock, setPolicy("LockedRange",value); end
                end
        end
        if ~ismember(action,["read","readAdjustment"])
            % Read the effective policy before applying edits so a manual limit change can
            % preserve the existing lock mode.
            policy = readPolicy();
            [limits,bounds] = readLimits();
        end

        if bounds(1) >= bounds(2), bounds(2) = bounds(1)+1; end
        if limits(1) >= limits(2), limits = bounds; end
        if ismember(action,["read","readAdjustment"])
            % Bin the data into 64 steps over the same domain shown by the slider.
            histogram = struct('Counts',histcounts(double(values),linspace(bounds(1),bounds(2),65)), ...
                'Domain',bounds);
        end
    end

    if available && action == "readAdjustment"
        if isempty(assignment)
            % Read the image’s last manual range before applying any current lock or auto policy.
            localRange = image.getDisplayRange(domain);
        else
            localRange = assignment.DisplayRange;
        end

        % Provide all supported auto choices to the adjustment popover.
        methods = ["Light contrast","Medium contrast","Strong contrast","Zero to max","Data range"];

        % Compute the reset range within the valid detector or order limits.
        reset = bounded(ranges.Reset);

        if reset(1) >= reset(2), reset = limits; end
        % Reuse source summaries across all requested automatic scaling methods.
        statistics = readStatistics();

        % Allocate one low/high range for each automatic scaling method, in the same order as the
        % names.
        automatic = zeros(numel(methods),2);

        for index = 1:numel(methods)
            automatic(index,:) = bounded(oops.render.automaticDisplayRange(statistics,methods(index),reset));

            if automatic(index,1) >= automatic(index,2), automatic(index,:) = reset; end
        end

        if isempty(localRange), localRange = reset; end
        localRange = bounded(localRange);

        if localRange(1) >= localRange(2), localRange = reset; end
        % Return both the method lookup and the manual limits so the browser can preview local
        % adjustments without writing settings.
        adjustmentRanges = struct('Methods',{cellstr(methods)},'Auto',automatic, ...
            'Local',localRange);
    end

    result = struct('AdjustmentRanges',adjustmentRanges,'Appearance',appearance,'Limits',limits,'Range',bounds,'NativeRange',native, ...
        'Histogram',histogram,'Available',available,'Integer',integral,'Policy',policy);

    function statistics = readStatistics()
    %READSTATISTICS Get the cached statistics for the selected intensity channel or order plane.

        if isempty(assignment)
            statistics = image.getDisplayStatistics(domain);
        else
            statistics = assignment.getDisplayStatistics(values);
        end
    end

    function value = bounded(value)
    %BOUNDED Validate or clamp a proposed display range using the available data bounds.

        value = reshape(double(value),1,[]);
        value = max(native(1),min(native(2),value));

        if primary, value = oops.render.normalizeIntensityDisplayRange(image,value); end
    end

    function stored = storeLimits(value)
    %STORELIMITS Write a manual range to the active image or its auxiliary channel assignment.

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
    %READPOLICY Resolve the auto, lock, and method settings for the selected display domain and channel.

        if ~isempty(assignment)
            value = display.auxiliaryPolicy(id);
        else
            value = struct('KeepAuto',display.("KeepAutoDisplay"+domain), ...
                'Lock',display.("LockDisplay"+domain),'LockedRange',display.("LockedDisplayRange"+domain), ...
                'AutoScaleMethod',display.(domain+"AutoScaleMethod"));
        end
    end

    function [value,range,actions] = readLimits()
    %READLIMITS Return the effective range, data bounds, and available Reset and Auto ranges.

        if ~isempty(assignment)
            [value,range,actions] = oops.render.auxiliaryDisplayLimits(assignment,settings,values);
        else
            [value,range,actions] = oops.render.displayLimits(image,domain,settings);
        end
    end

    function setPolicy(name,value)
    %SETPOLICY Set the selected domain policy on the project or the auxiliary channel entry.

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
