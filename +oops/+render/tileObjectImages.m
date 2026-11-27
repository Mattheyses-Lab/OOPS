function [output,dividers] = tileObjectImages(tiles,limits,columns,square,displayRange)
%TILEOBJECTIMAGES Assemble adjacent crops and return their shared edges.
n = numel(tiles);
if square, columns = ceil(sqrt(n)); end
columns = min(columns,n);
rows = ceil(n/columns);
sizes = cellfun(@(tile) [size(tile,1),size(tile,2)],tiles,'UniformOutput',false);
extent = max(vertcat(sizes{:}),[],1);
canvas = [rows,columns].*extent;
origin = [0 0];
if square
    origin = floor((max(canvas)-canvas)/2);
    canvas(:) = max(canvas);
end
if prod(canvas) > 50e6
    error('oops:render:OverviewTooLarge','This tile grid is too large. Choose a smaller group or tile size.');
end
classes = cellfun(@class,tiles,'UniformOutput',false);
pixelClass = classes{1};
if ~all(strcmp(classes,pixelClass)), pixelClass = 'double'; end
if strcmp(pixelClass,'logical')
    output = false(canvas);
else
    output = zeros(canvas,pixelClass);
end
dividers = nan(6*n,2);
next = 1;
for k = 1:n
    tile = tiles{k};
    if ~isempty(limits)
        % Independent tile scaling must be encoded in the scalar samples
        % because the assembled image has a single display range.
        range = limits(k,:);
        scaled = (double(tile)-range(1))/diff(range);
        valid = isfinite(scaled);
        tile = displayRange(1)+min(max(scaled,0),1)*diff(displayRange);
        if isfloat(output)
            tile(~valid) = NaN;
        else
            tile(~valid) = 0;
        end
    end
    column = mod(k-1,columns);
    cellStart = [floor((k-1)/columns),column].*extent + origin;
    start = cellStart + floor((extent-sizes{k})/2);
    output(start(1)+(1:size(tile,1)),start(2)+(1:size(tile,2))) = tile;

    % Image pixel centers are integers, so shared edges lie at half pixels.
    topLeft = cellStart([2 1]) + 0.5;
    bottomRight = topLeft + extent([2 1]);
    if column+1 < columns && k < n
        dividers(next:next+1,:) = [bottomRight(1),topLeft(2);bottomRight];
        next = next+3;
    end
    if k+columns <= n
        dividers(next:next+1,:) = [topLeft(1),bottomRight(2);bottomRight];
        next = next+3;
    end
end
dividers = dividers(1:next-1,:);
end
