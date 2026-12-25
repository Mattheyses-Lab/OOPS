% Object-Oriented Polarization Software (OOPS)
% SPDX-License-Identifier: GPL-3.0-or-later

function [page,objects] = objectGalleryPage(images,project,source,pageNumber,order)
%OBJECTGALLERYPAGE Render a bounded page of crops in project order.

    % Pack six thumbnails per row in the encoded image atlas. The browser lays out the cards
    % independently.
    columns = 6;

    % Build at most 24 visible or upcoming thumbnails for each scroll request.
    pageSize = 24;

    % Render each square thumbnail at this pixel resolution before copying it to the atlas.
    tileSize = 112;

    % Slice the ordered handles before rendering thumbnails. Grouping can reorder
    % the cards independently of their source image.
    if nargin < 5, order = oops.app.html.image.objectGalleryOrder(images,project,"None","Project"); end
    total = numel(order.Objects);
    pageCount = max(1,ceil(total/pageSize));
    pageNumber = max(1,min(pageCount,round(pageNumber)));
    first = (pageNumber-1)*pageSize+1;
    last = min(total,first+pageSize-1);
    objects = order.Objects(first:last);
    section = order.Section(first:last);

    % Allocate one metadata record per object without allocating a separate PNG for every card.
    rows = cell(1,max(0,last-first+1));

    % Compute the number of atlas rows needed for this batch.
    height = max(1,ceil(numel(rows)/columns));

    % Allocate the RGB atlas with unused tiles initialized to black.
    atlas = zeros(height*tileSize,columns*tileSize,3,'uint8');

    % Capture the active object once so the browser can highlight the matching card.
    active = project.ActiveObject;

    % Use an empty ID when the project has no active object.
    activeID = "";

    if ~isempty(active), activeID = active.ID; end
    % Read the same display settings used by the full-image viewers.
    settings = project.Settings;

    % Read each source plane once per batch, even when objects from that
    % image occur at different positions in the grouped atlas.
    owners = arrayfun(@(object) object.Parent.ID,objects);
    for id = reshape(unique(owners,'stable'),1,[])
        positions = find(owners == id);
        image = objects(positions(1)).Parent;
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

        for position = reshape(positions,1,[])
            object = objects(position);

            % Resolve the label name and swatch independently of the thumbnail availability.
            label = object.Label;

            % Include each card’s stable ID, captions, and checked state even when the selected
            % source is unavailable.
            row = struct('ID',object.ID,'Name',object.Name,'Image',image.Name,'ImageID',image.ID, ...
                'Group',image.Parent.Name,'Label',"",'Color',"",'Section',section(position), ...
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
            rgb = matlabx.image.compose.mapBlendChannel(pixels,limits,map);

            % Translate the one-based card position to its row and column spans in the atlas.
            tileRow = floor((position-1)/columns)*tileSize+(1:tileSize);
            tileColumn = mod(position-1,columns)*tileSize+(1:tileSize);
            atlas(tileRow,tileColumn,:) = im2uint8(single(rgb));
        end
    end

    % Encode the entire batch as one PNG only when at least one thumbnail has pixels.
    frame = struct('PNG',"");

    if any(cellfun(@(row) row.Available,rows))
        frame = oops.app.html.image.encodeFrame(frame,atlas,[],[],false);
    end

    page = struct('Rows',{rows},'PNG',frame.PNG,'Columns',columns,'AtlasRows',height, ...
        'Page',pageNumber,'PageSize',pageSize,'PageCount',pageCount,'First',min(first,total),'Last',last, ...
        'Total',total,'ActiveID',activeID);
end
