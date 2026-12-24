function frame = encodeFrame(frame,pixels,map,limits,live,maxSide)
%ENCODEFRAME Color and encode full-resolution pixels or a sampled live preview.

    if nargin < 6, maxSide = 512; end
    if live
        % Measure the input raster in MATLAB row/column order.
        [height,width,~] = size(pixels);

        % Use one scale factor for both dimensions and leave small images at their original size.
        scale = min(1,maxSide/max(height,width));

        if scale < 1
            % Pick evenly spaced source rows and columns using nearest-neighbor sampling.
            rows = round(linspace(1,height,max(1,round(height*scale))));
            columns = round(linspace(1,width,max(1,round(width*scale))));
            pixels = pixels(rows,columns,:);
        end
    end

    % An indexed PNG can store one 8-bit palette index per pixel if the LUT fits.
    indexed = ~isempty(map) && size(map,1) <= 256;

    if isempty(map)
        % Convert RGB or already scaled grayscale samples to the byte range used by the preview.
        rgb = im2uint8(pixels);
    else
        % Sample the LUT at 24 points to describe the viewport colorbar.
        stops = round(255*map(round(linspace(1,size(map,1),24)),:));
        frame.Colorbar = struct('colors',{cellstr(compose("rgb(%d,%d,%d)",stops))},'limits',limits);

        % Map the lower and upper display limits to 0 and 1 before choosing palette entries.
        scaled = (double(pixels)-limits(1))/diff(limits);
        scaled(~isfinite(scaled)) = 0;

        % Clip out-of-range samples and compute MATLAB’s one-based LUT row index.
        indices = 1+round(max(0,min(1,scaled))*(size(map,1)-1));

        if indexed
            % PNG can carry the LUT directly and compress one byte per pixel.
            indices = uint8(indices-1);
        else
            % For a larger LUT, expand the selected colors into three byte planes.
            rgb = reshape(im2uint8(map(indices(:),:)),size(pixels,1),size(pixels,2),3);
        end
    end

    % Write the encoded PNG to a temporary path and remove it after returning the bridge payload.
    file = string(tempname) + ".png";
    cleanup = onCleanup(@() delete(file)); %#ok<NASGU>
    if indexed
        imwrite(indices,im2double(im2uint8(map)),file);
    else
        imwrite(rgb,file);
    end

    % Read the PNG as raw bytes and encode them as Base64 for uihtml.
    id = fopen(file,'rb');
    closeFile = onCleanup(@() fclose(id)); %#ok<NASGU>
    frame.PNG = string(matlab.net.base64encode(fread(id,Inf,'*uint8')));
end
