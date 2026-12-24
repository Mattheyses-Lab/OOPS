% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function rgb = derivedVisualization(image,sourceID,settings,opts)
%DERIVEDVISUALIZATION Render RGB views derived from polarization outputs.

arguments
    image (1,1) oops.model.Image
    sourceID (1,1) string {mustBeMember(sourceID,[ ...
        "IntensityWeightedOrder","IntensityWeightedAzimuth", ...
        "AzimuthOrderIntensityHSV"])}
    settings (1,1) oops.config.Settings
    opts.IntensityLimits double = []
    opts.OrderLimits double = []
    opts.MaxSide (1,1) double {mustBePositive} = Inf
end

[planes,parameters] = oops.render.derivedVisualizationInputs(image,sourceID,settings, ...
    opts.IntensityLimits,opts.OrderLimits);
rgb = oops.render.derivedRGB(sourceID,planes,parameters,opts.MaxSide);
end
