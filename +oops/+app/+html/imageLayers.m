function objects = imageLayers(image,includeRings)
%IMAGELAYERS Describe overlays in full-image pixel-edge coordinates.
    if nargin < 2, includeRings = true; end
    objects = repmat(struct('ID',"",'Name',"",'Box',[],'LabelColor',"",'Rings',{{}}),size(image.Objects));
    for k = 1:numel(image.Objects)
        object = image.Objects(k);
        label = object.Label;
        color = "";
        if ~isempty(label)
            color = string(sprintf('#%02X%02X%02X',round(255*label.Color)));
        end
        rings = {};
        if includeRings, rings = boundaryRings(object.getBoundaryVertices()); end
        objects(k) = struct('ID',object.ID,'Name',object.Name, ...
            'Box',object.BoundingBox - [0.5 0.5 0 0],'LabelColor',color, ...
            'Rings',{rings});
    end
end

function rings = boundaryRings(vertices)
%BOUNDARYRINGS Translate MATLAB pixel centers to viewport pixel edges.
    valid = all(isfinite(vertices),2);
    starts = find(diff([false;valid;false]) == 1);
    stops = find(diff([false;valid;false]) == -1)-1;
    rings = {};
    for k = 1:numel(starts)
        xy = vertices(starts(k):stops(k),:)-0.5;
        if size(xy,1) >= 3, rings{end+1} = xy; end %#ok<AGROW>
    end
end
