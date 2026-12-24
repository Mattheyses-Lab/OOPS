% Object-Oriented Polarization Software (OOPS)
% SPDX-License-Identifier: GPL-3.0-or-later

function [page,objects] = objectGalleryPage(images,project,source,pageNumber)
%OBJECTGALLERYPAGE Render a bounded page of crops in project order.
    columns = 6;
    pageSize = 24;
    tileSize = 112;
    counts = arrayfun(@(image) numel(image.Objects),images);
    ends = cumsum(counts);
    total = sum(counts);
    pageCount = max(1,ceil(total/pageSize));
    pageNumber = max(1,min(pageCount,round(pageNumber)));
    first = (pageNumber-1)*pageSize+1;
    last = min(total,first+pageSize-1);
    objects = oops.model.Object.empty(0,1);
    rows = cell(1,max(0,last-first+1));
    height = max(1,ceil(numel(rows)/columns));
    atlas = zeros(height*tileSize,columns*tileSize,3,'uint8');
    position = 0;
    active = project.ActiveObject;
    activeID = "";
    if ~isempty(active), activeID = active.ID; end
    settings = project.Settings;
    for index = reshape(find(ends >= first & ends-counts < last),1,[])
        image = images(index);
        before = ends(index)-counts(index);
        indices = max(1,first-before):min(counts(index),last-before);
        imageObjects = image.Objects(indices);
        objects = [objects;imageObjects(:)]; %#ok<AGROW>
        if source == "Mask"
            map = gray(256);
            limits = [0 1];
            available = true;
        else
            [stack,info] = oops.render.source(image,source,settings);
            available = info.Available;
            if available
                values = stack.getPlane(1,1,1);
                map = oops.app.html.componentMap(info,1,source);
                limits = info.CLim;
            end
        end
        for object = reshape(imageObjects,1,[])
            position = position+1;
            label = object.Label;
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
                geometry = object.getCropGeometry(Margin=3,Square=true);
                crop = geometry.extract(values);
            end
            pixels = imresize(crop,[tileSize tileSize],"nearest");
            rgb = oops.app.html.channelComposite({pixels},{map},{limits});
            tileRow = floor((position-1)/columns)*tileSize+(1:tileSize);
            tileColumn = mod(position-1,columns)*tileSize+(1:tileSize);
            atlas(tileRow,tileColumn,:) = im2uint8(rgb);
        end
    end
    frame = struct('PNG',"");
    if any(cellfun(@(row) row.Available,rows))
        frame = oops.app.html.encodeFrame(frame,atlas,[],[],false);
    end
    page = struct('Rows',{rows},'PNG',frame.PNG,'Columns',columns,'AtlasRows',height, ...
        'Page',pageNumber,'PageCount',pageCount,'First',min(first,total),'Last',last, ...
        'Total',total,'ActiveID',activeID);
end
