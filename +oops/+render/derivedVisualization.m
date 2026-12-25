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
end

[planes,parameters] = oops.render.derivedVisualizationInputs(image,sourceID,settings, ...
    opts.IntensityLimits,opts.OrderLimits);
% Keep full-resolution RGB values for image sources and exports. The export
% writer quantizes them when it writes the PNG.
switch sourceID
    case "IntensityWeightedOrder"
        rgb = matlabx.image.compose.blendIntensityWeighted(planes.Order,planes.Intensity, ...
            parameters.OrderLimits,parameters.IntensityLimits,parameters.Map);
    case "IntensityWeightedAzimuth"
        % The LUT spans one axial period, so wrap radians and express them in turns.
        axial = mod(double(planes.Azimuth),pi)/pi;
        rgb = matlabx.image.compose.blendIntensityWeighted(axial,planes.Intensity, ...
            [0 1],parameters.IntensityLimits,parameters.Map);
    case "AzimuthOrderIntensityHSV"
        rgb = matlabx.image.compose.blendHSV(planes.Azimuth,planes.Order,planes.Intensity, ...
            [0 pi; parameters.OrderLimits; parameters.IntensityLimits]);
end
end
