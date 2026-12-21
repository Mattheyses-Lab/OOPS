function paths = orientationPath(image,indices,settings)
%ORIENTATIONPATH Batch axial segments by stroke color in parent pixel coordinates.
    style = settings.AzimuthDisplay;
    order = image.Order;
    azimuth = image.Azimuth;
    paths = {};
    if isempty(order) || isempty(azimuth), return; end

    step = style.ScaleDownFactor;
    if isequal(indices,true)
        % Unmasked full-image field. Generate only coordinates on the configured grid.
        rows = (1:step:size(order,1)).';
        columns = 1:step:size(order,2);
        indices = reshape(rows+(columns-1)*size(order,1),[],1);
    else
        indices = indices(:);
    end
    [y,x] = ind2sub(size(order),indices);
    angle = azimuth(indices);
    magnitude = order(indices);
    keep = isfinite(angle) & isfinite(magnitude) & magnitude > 0 & ...
        mod(x-1,step) == 0 & mod(y-1,step) == 0;
    if ~any(keep), return; end
    angle = angle(keep);
    magnitude = magnitude(keep);
    x = x(keep)-0.5;
    y = y(keep)-0.5;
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
    palette = round(fraction*(size(map,1)-1))+1;
    [palette,sorted] = sort(palette);
    starts = [1; find(diff(palette) ~= 0)+1; numel(palette)+1];
    paths = cell(1,numel(starts)-1);
    for k = 1:numel(paths)
        first = starts(k);
        select = sorted(first:starts(k+1)-1);
        segments = [x(select)-dx(select),y(select)+dy(select),x(select)+dx(select),y(select)-dy(select)];
        paths{k} = struct('Path',sprintf('M%.6g %.6gL%.6g %.6g ',segments.'), ...
            'Color',sprintf('#%02X%02X%02X',round(255*map(palette(first),:))));
    end
end
