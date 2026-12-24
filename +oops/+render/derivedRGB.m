% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function rgb = derivedRGB(sourceID,planes,parameters,maxSide)
%DERIVEDRGB Apply the polarization composite recipe to resolved source planes.

average = planes.Intensity;
order = planes.Order;
azimuth = planes.Azimuth;

% Sample source pixels before scaling or building any RGB intermediates.
scale = maxSide/max(size(average));
if scale < 1
    rows = round(linspace(1,size(average,1),max(1,round(scale*size(average,1)))));
    columns = round(linspace(1,size(average,2),max(1,round(scale*size(average,2)))));
    average = average(rows,columns);
    if sourceID ~= "IntensityWeightedAzimuth", order = order(rows,columns); end
    if sourceID ~= "IntensityWeightedOrder", azimuth = azimuth(rows,columns); end
end

intensity = scaleToUnit(average,parameters.IntensityLimits);
if sourceID ~= "IntensityWeightedAzimuth"
    scaledOrder = scaleToUnit(order,parameters.OrderLimits);
end

switch sourceID
    case "IntensityWeightedOrder"
        rgb = applyMap(scaledOrder,parameters.Map);
        rgb = rgb .* intensity;

    case "IntensityWeightedAzimuth"
        axial = mod(azimuth,pi)./pi;
        axial(~isfinite(axial)) = 0;
        rgb = applyMap(axial,parameters.Map);
        rgb = rgb .* intensity;

    case "AzimuthOrderIntensityHSV"
        hue = mod(azimuth,pi)./pi;
        hue(~isfinite(hue)) = 0;
        rgb = hsv2rgb(cat(3,hue,scaledOrder,intensity));
end

rgb(~isfinite(rgb)) = 0;
rgb = min(max(rgb,0),1);
end

function values = scaleToUnit(values,limits)
%SCALETOUNIT Apply display limits and clip into the unit interval.

values = (double(values)-limits(1))./(limits(2)-limits(1));
values(~isfinite(values)) = 0;
values = min(max(values,0),1);
end

function rgb = applyMap(values,map)
%APPLYMAP Convert unit scalar values to an RGB image through a lookup table.

indices = 1+round(values.*(size(map,1)-1));
indices = min(max(indices,1),size(map,1));
rgb = reshape(map(indices(:),:),size(values,1),size(values,2),3);
end
