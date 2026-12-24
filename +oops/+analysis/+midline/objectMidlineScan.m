function [distance,profiles] = objectMidlineScan(object,sources,settings,readAuxiliaryPlane)
%OBJECTMIDLINESCAN Sample object-only order and intensity along its midline.

if nargin < 4, readAuxiliaryPlane = @(assignment) assignment.getPlane(); end
% Midline vertices in full-image [x y] pixel coordinates.
points = object.Midline;
if ~oops.analysis.midline.hasUsableMidline(points)
    error('oops:plot:NoMidline','The active object has no usable midline.');
end
% Remove consecutive duplicate vertices before resampling the curve.
points = points([true;any(diff(points,1,1) ~= 0,2)],:);
% Parent image supplying the full-resolution measurement planes.
image = object.Parent;
% Object membership and coordinate origin for the crop shared by all scan planes.
[mask,geometry] = object.getMask(Margin=5,Square=true);
% Midline vertices in crop-local [row column] coordinates. curveScan expects [x y].
local = geometry.toLocal(points(:,[2 1]));
% One masked intensity or order crop per requested source, kept in input order.
planes = cell(1,numel(sources));

for k = 1:numel(sources)
    % Resolve values to a full-image scalar plane before applying the common crop.
    switch sources(k)
        case "Order"
            values = image.Order;
        case "Intensity"
            values = [];
            if isfield(image.Results,'AverageIntensity')
                values = image.Results.AverageIntensity;
            end
        otherwise
            % Link to the imported plane identified by the project channel ID in this source string.
            assignment = image.getAuxiliaryChannel(extractAfter(sources(k),"Auxiliary:"));
            values = readAuxiliaryPlane(assignment);
    end
    if isempty(values)
        error('oops:plot:MissingScanData','%s data is unavailable for this object.',sources(k));
    end
    % Double-precision crop so pixels outside the object can be marked NaN before interpolation.
    plane = double(object.getCrop(values,Margin=5,Square=true));
    plane(~mask) = NaN;
    planes{k} = plane;
end

% Distance along the centerline in pixels and one cross-section-averaged profile per plane.
[distance,profiles] = oops.analysis.midline.curveScan(planes,local(:,[2 1]), ...
    AlongStep=settings.AlongStep,CrossStep=settings.CrossStep, ...
    Width=settings.Width,InterpMethod=string(settings.Interpolation));

for k = 1:numel(profiles)
    % Profile samples for the current channel, with NaNs where no usable data were sampled.
    y = profiles{k};
    % Positions with finite samples. Preserve missing positions even if smoothing fills a gap.
    valid = isfinite(y);
    if settings.Smoothing > 1
        y = movmean(y,settings.Smoothing,'omitnan');
        y(~valid) = NaN;
    end
    if settings.Normalize && any(valid)
        % Finite minimum, used as the zero point for min-max normalization.
        low = min(y(valid));
        % Finite maximum minus minimum. A constant profile maps to zero.
        span = max(y(valid))-low;
        y(valid) = (y(valid)-low)/max(span,eps);
    end
    profiles{k} = y;
end
end
