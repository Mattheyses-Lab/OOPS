function objects = imageLayers(image,includeRings)
%IMAGELAYERS Describe overlays in full-image pixel-edge coordinates.

    if nargin < 2, includeRings = true; end
    % Preallocate one browser record per object. Keep the geometry separate from active and
    % checked state.
    objects = repmat(struct('ID',"",'Name',"",'Box',[],'LabelColor',"",'Rings',{{}}),size(image.Objects));

    for k = 1:numel(image.Objects)
        % Read the current object’s label and stable ID for the overlay record.
        object = image.Objects(k);

        % Resolve the label registry entry to a display color if one is assigned.
        label = object.Label;
        color = "";

        if ~isempty(label)
            color = string(sprintf('#%02X%02X%02X',round(255*label.Color)));
        end

        % Leave polygon geometry empty for a lightweight update until the viewport requests
        % outlines.
        rings = {};

        if includeRings, rings = boundaryRings(object.getBoundaryVertices()); end
        objects(k) = struct('ID',object.ID,'Name',object.Name, ...
            'Box',object.BoundingBox - [0.5 0.5 0 0],'LabelColor',color, ...
            'Rings',{rings});
    end
end

function rings = boundaryRings(vertices)
%BOUNDARYRINGS Translate MATLAB pixel centers to viewport pixel edges.

    % Finite vertex runs form separate rings. Nonfinite rows mark gaps between runs.
    valid = all(isfinite(vertices),2);

    % Pad both ends before detecting transitions so rings at either matrix edge are included.
    starts = find(diff([false;valid;false]) == 1);
    stops = find(diff([false;valid;false]) == -1)-1;

    % Leave polygon geometry empty for a lightweight update until the viewport requests outlines.
    rings = {};

    for k = 1:numel(starts)
        % Shift the ring to viewport coordinates and discard runs with fewer than three vertices.
        xy = vertices(starts(k):stops(k),:)-0.5;

        if size(xy,1) >= 3, rings{end+1} = xy; end %#ok<AGROW>
    end
end
