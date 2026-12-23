function [values,ids,groups] = clusteringData(images,checkedOnly,features)
%CLUSTERINGDATA Gather scalar measurements and aligned object IDs in model order.
    byImage = cell(numel(images),1);
    groupNames = cell(numel(images),1);
    for k = 1:numel(images)
        image = images(k);
        objects = image.Objects(:);
        if checkedOnly
            objects = objects(ismember(oops.model.internal.ids(objects),image.SelectedObjectIDs));
        end
        byImage{k} = objects;
        groupNames{k} = repmat(image.Parent.Name,numel(objects),1);
    end
    objects = vertcat(oops.model.Object.empty(0,1),byImage{:});
    groups = vertcat(strings(0,1),groupNames{:});
    ids = oops.model.internal.ids(objects);
    values = NaN(numel(objects),numel(features));
    for k = 1:numel(features)
        values(:,k) = oops.app.objectValues(objects,features(k));
    end
end
