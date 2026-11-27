function [distance,profiles] = objectMidlineScan(object,sources,settings)
%OBJECTMIDLINESCAN Sample object-only order and intensity along its midline.

points = object.Midline;
if size(points,1) < 2 || any(~isfinite(points),'all')
    error('oops:plot:NoMidline','The active object has no usable midline.');
end
points = points([true;any(diff(points,1,1) ~= 0,2)],:);
image = object.Parent;
[mask,geometry] = object.getMask(Margin=5,Square=true);
local = geometry.toLocal(points(:,[2 1]));
planes = cell(1,numel(sources));

for k = 1:numel(sources)
    switch sources(k)
        case "Order"
            values = image.Order;
        case "Intensity"
            values = [];
            if isfield(image.Results,'AverageIntensity')
                values = image.Results.AverageIntensity;
            end
    end
    if isempty(values)
        error('oops:plot:MissingScanData','%s data is unavailable for this object.',sources(k));
    end
    plane = double(object.getCrop(values,Margin=5,Square=true));
    plane(~mask) = NaN;
    planes{k} = plane;
end

[distance,profiles] = oops.analysis.curveScan(planes,local(:,[2 1]), ...
    AlongStep=settings.AlongStep,CrossStep=settings.CrossStep, ...
    Width=settings.Width,InterpMethod=string(settings.Interpolation));

for k = 1:numel(profiles)
    y = profiles{k};
    valid = isfinite(y);
    if settings.Smoothing > 1
        y = movmean(y,settings.Smoothing,'omitnan');
        y(~valid) = NaN;
    end
    if settings.Normalize && any(valid)
        low = min(y(valid));
        span = max(y(valid))-low;
        y(valid) = (y(valid)-low)/max(span,eps);
    end
    profiles{k} = y;
end
end
