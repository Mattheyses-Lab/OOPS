function [ids,count] = filterObjectIDs(images,filters)
%FILTEROBJECTIDS Group objects matching all scalar filters by their parent image.
    ids = cell(size(images));
    for k = 1:numel(images)
        objects = images(k).Objects;
        keep = true(numel(objects),1);
        for filter = reshape(filters,1,[])
            values = oops.app.objectValues(objects,string(filter.Property));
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
    count = sum(cellfun(@numel,ids));
end
