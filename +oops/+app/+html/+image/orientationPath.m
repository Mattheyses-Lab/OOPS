function paths = orientationPath(image,indices,settings)
%ORIENTATIONPATH Batch axial segments by stroke color in parent pixel coordinates.

    % Read the orientation overlay settings and the paired order and azimuth rasters.
    style = settings.AzimuthDisplay;

    % Order controls line length and can also supply its color.
    order = image.Order;

    % Azimuth supplies the axial direction in radians at each pixel.
    azimuth = image.Azimuth;

    % Return an empty set of SVG strokes when either analytical raster is unavailable.
    paths = {};

    if isempty(order) || isempty(azimuth), return; end

    % Retain one pixel per step along each axis to control line density.
    step = style.ScaleDownFactor;

    if isequal(indices,true)
        % Unmasked full-image field. Generate only coordinates on the configured grid.
        rows = (1:step:size(order,1)).';
        columns = 1:step:size(order,2);

        % Convert the row/column sample grid to MATLAB linear indices without allocating an image-
        % sized mask.
        indices = reshape(rows+(columns-1)*size(order,1),[],1);
    else
        indices = indices(:);
    end

    % Recover row and column centers and index both analytical rasters at those coordinates.
    [y,x] = ind2sub(size(order),indices);
    angle = azimuth(indices);
    magnitude = order(indices);

    % Discard undefined or zero-length lines and apply the same sampling stride to masked pixels.
    keep = isfinite(angle) & isfinite(magnitude) & magnitude > 0 & ...
        mod(x-1,step) == 0 & mod(y-1,step) == 0;
    if ~any(keep), return; end
    angle = angle(keep);
    magnitude = magnitude(keep);

    % Translate pixel centers into the SVG layer’s zero-based coordinate system.
    x = x(keep)-0.5;
    y = y(keep)-0.5;

    % Compute each segment’s half-length and its horizontal and vertical projections.
    halfLength = 0.5*style.LineScale*magnitude;
    dx = halfLength.*cos(angle);
    dy = halfLength.*sin(angle);

    switch style.ColorMode
        case "Direction"
            map = oops.render.colormap(settings.Colormaps,"Azimuth");
            fraction = mod(angle,pi)/pi;
        case "Magnitude"
            map = oops.render.colormap(settings.Colormaps,"Order");
            fraction = min(1,max(0,magnitude));
        otherwise
            map = style.Color;
            fraction = zeros(size(angle));
    end

    % Quantize the color value to a row of the lookup table.
    palette = round(fraction*(size(map,1)-1))+1;

    % Bring segments with the same LUT entry together so they can share one SVG path and stroke.
    [palette,sorted] = sort(palette);

    % Record the first index of each color run and an exclusive end marker.
    starts = [1; find(diff(palette) ~= 0)+1; numel(palette)+1];
    paths = cell(1,numel(starts)-1);

    for k = 1:numel(paths)
        first = starts(k);
        select = sorted(first:starts(k+1)-1);

        % Build start and end XY coordinates in browser space, where Y increases downward.
        segments = [x(select)-dx(select),y(select)+dy(select),x(select)+dx(select),y(select)-dy(select)];
        paths{k} = struct('Path',sprintf('M%.6g %.6gL%.6g %.6g ',segments.'), ...
            'Color',sprintf('#%02X%02X%02X',round(255*map(palette(first),:))));
    end
end
