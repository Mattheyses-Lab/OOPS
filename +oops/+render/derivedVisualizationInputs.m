function [planes,parameters] = derivedVisualizationInputs(image,sourceID,settings,intensityLimits,orderLimits)
%DERIVEDVISUALIZATIONINPUTS Resolve the samples and display parameters shared by both renderers.
    if nargin < 4, intensityLimits = []; end
    if nargin < 5, orderLimits = []; end
    if isempty(intensityLimits)
        intensityLimits = oops.render.displayLimits(image,"Intensity",settings);
    end
    % Full-resolution source arrays used by both the MATLAB and browser renderers.
    % Fill only the order and azimuth inputs that the requested composite consumes.
    planes = struct('Intensity',oops.analysis.Analyzer.ensureAverageIntensity(image), ...
        'Order',[],'Azimuth',[]);
    % Display limits and optional RGB lookup table passed separately from the source pixels.
    parameters = struct('IntensityLimits',intensityLimits, ...
        'OrderLimits',[],'Map',[]);
    if sourceID ~= "IntensityWeightedAzimuth"
        planes.Order = image.Order;
        if isempty(orderLimits), orderLimits = oops.render.displayLimits(image,"Order",settings); end
        parameters.OrderLimits = orderLimits;
    end
    if sourceID ~= "IntensityWeightedOrder", planes.Azimuth = image.Azimuth; end
    switch sourceID
        case "IntensityWeightedOrder"
            parameters.Map = displayMap(settings,"Order");
        case "IntensityWeightedAzimuth"
            parameters.Map = displayMap(settings,"Azimuth");
    end
end

function map = displayMap(settings,domain)
%DISPLAYMAP Resolve the effective LUT or monochromatic component ramp.

if settings.Display.(domain+"ColorMode") == "luts"
    map = oops.render.colormap(settings.Colormaps,domain);
else
    % Unit RGB triplet for the channel color. Multiply it by a linear ramp from black.
    [~,rgb] = matlabx.image.normalizeComponentColor( ...
        settings.Colormaps.(domain+"Color"));
    map = linspace(0,1,256)'.*rgb;
end
end
