% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function [canvas,dividers,map,limits] = objectMontage(object,settings,options)
%OBJECTMONTAGE Prepare a scalar four-angle intensity montage.

if string(options.Stack) == "Raw"
    input = object.Parent.Input;
    stack = cast(oops.io.readStack(input),input.getComponentClass(1));
else
    stack = oops.analysis.Analyzer.correctedStack(object.Parent);
end

[crop,~,mask,valid] = object.getCrop(stack);

if string(options.Stack) == "Pixel-normalized"
    crop = double(crop);
    crop = crop ./ (sum(crop,3)/2);
end

samples = crop(repmat(mask,1,1,4));

if isfloat(crop), crop(~repmat(valid,1,1,4)) = NaN; end
limits = displayRange(samples,string(options.Scaling));
map = colorMap(settings,options);
[height,width,count] = size(crop);

if numel(crop) > 50e6
    error('oops:render:MontageTooLarge','This object crop is too large to display as a montage.');
end

canvas = reshape(crop,height,width*count);

% Pixel centers are integers, so shared edges lie at half-pixel coordinates.
x = width*(1:count-1)+0.5;
dividers = nan(3*numel(x),2);
dividers(1:3:end,:) = [x(:),0.5*ones(numel(x),1)];
dividers(2:3:end,:) = [x(:),(height+0.5)*ones(numel(x),1)];
end

function limits = displayRange(values,method)
values = double(values(isfinite(values)));

if isempty(values), limits = [0 1]; return; end
low = min(values);
high = max(values);

switch method
    case "Data range", limits = [low high];
    case "Zero to max", limits = [0 high];
    case "Light contrast", limits = prctile(values,[.5 99.95]);
    case "Medium contrast", limits = prctile(values,[.5 99.9]);
    case "Strong contrast", limits = prctile(values,[1 99.5]);
end

if limits(2) <= limits(1), limits = [low high]; end
if limits(2) <= limits(1)
    limits = [min(0,low),max(1,high)];
end
end

function map = colorMap(settings,options)
if string(options.Appearance) == "Tint"
    map = linspace(0,1,256)'.*reshape(options.Tint,1,3);
else
    map = oops.render.colormap(settings.Colormaps,"Intensity");
end
end
