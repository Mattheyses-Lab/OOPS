function frame = encodeFrame(frame,pixels,map,limits,live,maxSide)
%ENCODEFRAME Color and encode full-resolution pixels or a sampled live preview.
    if nargin < 6, maxSide = 512; end
    if live
        [height,width,~] = size(pixels);
        scale = min(1,maxSide/max(height,width));
        if scale < 1
            rows = round(linspace(1,height,max(1,round(height*scale))));
            columns = round(linspace(1,width,max(1,round(width*scale))));
            pixels = pixels(rows,columns,:);
        end
    end

    indexed = ~isempty(map) && size(map,1) <= 256;
    if isempty(map)
        rgb = im2uint8(pixels);
    else
        stops = round(255*map(round(linspace(1,size(map,1),24)),:));
        frame.Colorbar = struct('colors',{cellstr(compose("rgb(%d,%d,%d)",stops))},'limits',limits);
        scaled = (double(pixels)-limits(1))/diff(limits);
        scaled(~isfinite(scaled)) = 0;
        indices = 1+round(max(0,min(1,scaled))*(size(map,1)-1));
        if indexed
            % PNG can carry the LUT directly and compress one byte per pixel.
            indices = uint8(indices-1);
        else
            rgb = reshape(im2uint8(map(indices(:),:)),size(pixels,1),size(pixels,2),3);
        end
    end

    file = string(tempname) + ".png";
    cleanup = onCleanup(@() delete(file)); %#ok<NASGU>
    if indexed
        imwrite(indices,im2double(im2uint8(map)),file);
    else
        imwrite(rgb,file);
    end
    id = fopen(file,'rb');
    closeFile = onCleanup(@() fclose(id)); %#ok<NASGU>
    frame.PNG = string(matlab.net.base64encode(fread(id,Inf,'*uint8')));
end
