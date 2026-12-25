function frame = encodeFrame(frame,pixels,map,limits,live,maxSide)
%ENCODEFRAME Color and encode full-resolution pixels or a sampled live preview.

    if nargin < 6, maxSide = 512; end
    if live
        % Use the adapter's nearest-neighbor grid for both display preview sizes.
        purpose = "scalar-drag";
        if maxSide == 256, purpose = "navigation"; end
        pixels = matlabx.ui.html.image5DPreview(pixels,purpose);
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

        % One lookup table index per scalar pixel.
        indices = oops.render.displayIndices(pixels,limits,size(map,1));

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
