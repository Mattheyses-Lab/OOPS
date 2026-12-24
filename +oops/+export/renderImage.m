% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function rgb = renderImage(image,type,scaling,autoMethod,settings,assignment,channel)
%RENDERIMAGE Render one source-resolution RGB export using OOPS display policy.

arguments
    image (1,1) oops.model.Image
    type (1,1) string
    scaling (1,1) string
    autoMethod (1,1) string
    settings (1,1) oops.config.Settings
    assignment = []
    channel = []
end

switch type
    case "average-intensity"
        values = oops.analysis.Analyzer.ensureAverageIntensity(image);
        limits = primaryLimits(image,scaling,autoMethod);
        map = oops.render.channelMap(image.PrimaryChannel,settings.Display.IntensityColorMode);
        rgb = applyMap(values,limits,map);
    case "mask"
        rgb = applyMap(image.Mask,[0 1],oops.render.domainMap(settings,"Mask"));
    case "order"
        limits = orderLimits(image,scaling,autoMethod);
        rgb = applyMap(image.Order,limits,oops.render.domainMap(settings,"Order"));
    case "azimuth"
        % Axial orientation is always mapped over one 180-degree cycle.
        axial = mod(image.Azimuth,pi)./pi;
        rgb = applyMap(axial,[0 1],oops.render.domainMap(settings,"Azimuth"));
    case "auxiliary"
        values = assignment.getPlane();
        limits = auxiliaryLimits(assignment,values,scaling,autoMethod);
        rgb = applyMap(values,limits,oops.render.channelMap(channel,settings.Display.IntensityColorMode));
    case "channels"
        project = image.Parent.Parent;
        definitions = project.Channels.Channels;
        definitions = definitions([definitions.IsAuxiliary]);
        rgb = oops.export.renderImage(image,"average-intensity",scaling, ...
            autoMethod,settings);
        for itemChannel = reshape(definitions,1,[])
            assignment = image.getAuxiliaryChannel(itemChannel.ID);
            if isempty(assignment), continue; end
            layer = oops.export.renderImage(image,"auxiliary",scaling,autoMethod, ...
                settings,assignment,itemChannel);
            rgb = max(rgb,layer);
        end
    case {"intensity-weighted-order","intensity-weighted-azimuth", ...
            "azimuth-order-intensity-hsv"}
        intensityLimits = primaryLimits(image,scaling,autoMethod);
        orderRange = orderLimits(image,scaling,autoMethod);
        switch type
            case "intensity-weighted-order", source = "IntensityWeightedOrder";
            case "intensity-weighted-azimuth", source = "IntensityWeightedAzimuth";
            case "azimuth-order-intensity-hsv", source = "AzimuthOrderIntensityHSV";
        end
        rgb = oops.render.derivedVisualization(image,source,settings, ...
            IntensityLimits=intensityLimits,OrderLimits=orderRange);
    otherwise
        error('oops:export:UnknownImageType','Unknown image export type: %s',type);
end

rgb(~isfinite(rgb)) = 0;
rgb = min(max(rgb,0),1);
end

function limits = primaryLimits(image,scaling,method)
statistics = image.getDisplayStatistics("Intensity");
fallback = [statistics.Minimum statistics.Maximum];
switch scaling
    case "unscaled"
        limits = fallback;
    case "user"
        limits = image.IntensityDisplayRange;
        if isempty(limits), limits = fallback; end
    case "auto"
        limits = oops.render.automaticDisplayRange(statistics,method,fallback);
end
limits = validRange(limits,fallback);
end

function limits = orderLimits(image,scaling,method)
fallback = [0 1];
switch scaling
    case "unscaled"
        limits = fallback;
    case "user"
        limits = image.OrderDisplayRange;
    case "auto"
        limits = oops.render.automaticDisplayRange( ...
            image.getDisplayStatistics("Order"),method,fallback);
end
limits = validRange(limits,fallback);
end

function limits = auxiliaryLimits(assignment,values,scaling,method)
statistics = assignment.getDisplayStatistics(values);
fallback = [statistics.Minimum statistics.Maximum];
switch scaling
    case "unscaled"
        limits = fallback;
    case "user"
        limits = assignment.DisplayRange;
        if isempty(limits), limits = fallback; end
    case "auto"
        limits = oops.render.automaticDisplayRange(statistics,method,fallback);
end
limits = validRange(limits,fallback);
end

function limits = validRange(limits,fallback)
if isempty(limits) || any(~isfinite(limits)) || limits(2) <= limits(1)
    limits = fallback;
end
if any(~isfinite(limits)) || limits(2) <= limits(1)
    limits = [0 1];
end
end

function rgb = applyMap(values,limits,map)
indices = oops.render.displayIndices(values,limits,size(map,1));
rgb = reshape(map(indices(:),:),size(values,1),size(values,2),3);
end
