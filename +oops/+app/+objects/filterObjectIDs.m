function [ids,count] = filterObjectIDs(images,filters)
%FILTEROBJECTIDS Group objects matching all scalar filters by their parent image.

    % One cell per input image holding the IDs of its matching objects.
    ids = cell(size(images));

    for k = 1:numel(images)
        % Objects owned by the current image.
        objects = images(k).Objects;

        % Logical mask of objects meeting every filter evaluated so far.
        keep = true(numel(objects),1);

        for filter = reshape(filters,1,[])
            % One measurement value per object for the property in the current filter.
            values = oops.app.objects.objectValues(objects,string(filter.Property));

            % Compare the measurement column to the filter threshold to produce the next logical mask.
            switch string(filter.Operator)
                case ">", match = values > filter.Value;
                case ">=", match = values >= filter.Value;
                case "==", match = values == filter.Value;
                case "~=", match = values ~= filter.Value;
                case "<=", match = values <= filter.Value;
                case "<", match = values < filter.Value;
            end

            keep = keep & match;
        end

        ids{k} = oops.model.internal.ids(objects(keep));
    end

    % Total number of matching objects across the input images.
    count = sum(cellfun(@numel,ids));
end
