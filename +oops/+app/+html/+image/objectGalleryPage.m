% Object-Oriented Polarization Software (OOPS)
% SPDX-License-Identifier: GPL-3.0-or-later

function [page,objects] = objectGalleryPage(images,project,source,pageNumber)
%OBJECTGALLERYPAGE Render a bounded page of crops in project order.

    % Pack six thumbnails per row in the encoded image atlas. The browser lays out the cards
    % independently.
    columns = 6;

    % Build at most 24 visible or upcoming thumbnails for each scroll request.
    pageSize = 24;

    % Render each square thumbnail at this pixel resolution before copying it to the atlas.
    tileSize = 112;

    % Count each image’s objects in project order without opening its pixel data.
    counts = arrayfun(@(image) numel(image.Objects),images);

    % Compute the last global object index belonging to each image.
    ends = cumsum(counts);

    % Use the total to clamp requested batches and display progress in the gallery.
    total = sum(counts);

    % Retain one empty batch for an empty scope so the browser can clear the previous gallery.
    pageCount = max(1,ceil(total/pageSize));
    pageNumber = max(1,min(pageCount,round(pageNumber)));

    % Convert the requested batch number to inclusive global object indices.
    first = (pageNumber-1)*pageSize+1;

    % Limit the final batch to the objects remaining in the scope.
    last = min(total,first+pageSize-1);

    % Accumulate the handles for the returned cards so later actions can resolve a clicked ID.
    objects = oops.model.Object.empty(0,1);

    % Allocate one metadata record per object without allocating a separate PNG for every card.
    rows = cell(1,max(0,last-first+1));

    % Compute the number of atlas rows needed for this batch.
    height = max(1,ceil(numel(rows)/columns));

    % Allocate the RGB atlas with unused tiles initialized to black.
    atlas = zeros(height*tileSize,columns*tileSize,3,'uint8');

    % Count cards in batch order to place their metadata and pixels in corresponding slots.
    position = 0;

    % Capture the active object once so the browser can highlight the matching card.
    active = project.ActiveObject;

    % Use an empty ID when the project has no active object.
    activeID = "";

    if ~isempty(active), activeID = active.ID; end
    % Read the same display settings used by the full-image viewers.
    settings = project.Settings;

    % Visit only images whose object-index spans intersect the requested batch.
    for index = reshape(find(ends >= first & ends-counts < last),1,[])
        image = images(index);

        % Subtract the number of objects in earlier images to obtain indices local to this image.
        before = ends(index)-counts(index);

        % Clip the global batch endpoints to the valid object indices of this image.
        indices = max(1,first-before):min(counts(index),last-before);

        % Get the handles for this image’s contribution to the batch in model order.
        imageObjects = image.Objects(indices);
        objects = [objects;imageObjects(:)]; %#ok<AGROW>
        if source == "Mask"
            % Use grayscale and fixed limits for a thumbnail made from the object’s own binary
            % mask.
            map = gray(256);
            limits = [0 1];
            available = true;
        else
            % Resolve one full-image source for all thumbnails from this parent image.
            [stack,info] = oops.render.source(image,source,settings);
            available = info.Available;

            if available
                % Read the parent plane once, then extract several small crops from that raster.
                values = stack.getPlane(1,1,1);
                map = oops.render.componentMap(info,1,source);
                limits = info.CLim;
            end
        end

        for object = reshape(imageObjects,1,[])
            position = position+1;

            % Resolve the label name and swatch independently of the thumbnail availability.
            label = object.Label;

            % Include each card’s stable ID, captions, and checked state even when the selected
            % source is unavailable.
            row = struct('ID',object.ID,'Name',object.Name,'Image',image.Name, ...
                'Group',image.Parent.Name,'Label',"",'Color',"", ...
                'Checked',ismember(object.ID,image.SelectedObjectIDs),'Available',available);
            if ~isempty(label)
                row.Label = label.Name;
                row.Color = string(sprintf('#%02X%02X%02X',round(255*label.Color)));
            end

            rows{position} = row;

            if ~available, continue; end
            if source == "Mask"
                crop = object.getMask(Margin=3,Square=true);
            else
                % Make a square crop with three pixels of context around the object bounds.
                geometry = object.getCropGeometry(Margin=3,Square=true);
                crop = geometry.extract(values);
            end

            % Resample the crop to the atlas tile dimensions without smoothing its pixels.
            pixels = imresize(crop,[tileSize tileSize],"nearest");

            % Apply the image’s display range and LUT to create its RGB thumbnail.
            rgb = oops.render.channelComposite({pixels},{map},{limits});

            % Translate the one-based card position to its row and column spans in the atlas.
            tileRow = floor((position-1)/columns)*tileSize+(1:tileSize);
            tileColumn = mod(position-1,columns)*tileSize+(1:tileSize);
            atlas(tileRow,tileColumn,:) = im2uint8(rgb);
        end
    end

    % Encode the entire batch as one PNG only when at least one thumbnail has pixels.
    frame = struct('PNG',"");

    if any(cellfun(@(row) row.Available,rows))
        frame = oops.app.html.image.encodeFrame(frame,atlas,[],[],false);
    end

    page = struct('Rows',{rows},'PNG',frame.PNG,'Columns',columns,'AtlasRows',height, ...
        'Page',pageNumber,'PageCount',pageCount,'First',min(first,total),'Last',last, ...
        'Total',total,'ActiveID',activeID);
end
