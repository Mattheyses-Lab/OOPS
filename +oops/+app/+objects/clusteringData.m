function [values,ids,groups] = clusteringData(images,checkedOnly,features)
%CLUSTERINGDATA Gather scalar measurements and aligned object IDs in model order.

    % Cell array of candidate object handles for each image.
    byImage = cell(numel(images),1);

    % Parent group captions aligned to the objects in each image cell.
    groupNames = cell(numel(images),1);

    for k = 1:numel(images)
        % Image whose objects are being considered for the clustering fit.
        image = images(k);

        % Candidate objects in this image, narrowed to checked IDs when requested.
        objects = image.Objects(:);

        if checkedOnly
            objects = objects(ismember(oops.model.internal.ids(objects),image.SelectedObjectIDs));
        end

        byImage{k} = objects;
        groupNames{k} = repmat(image.Parent.Name,numel(objects),1);
    end

    % All candidates in model order, with the same row order as the feature matrix.
    objects = vertcat(oops.model.Object.empty(0,1),byImage{:});

    % Group caption for each candidate row.
    groups = vertcat(strings(0,1),groupNames{:});

    % Stable object ID for each candidate row, used to apply the fitted labels later.
    ids = oops.model.internal.ids(objects);

    % Feature matrix with one object per row and one requested measurement per column.
    values = NaN(numel(objects),numel(features));

    for k = 1:numel(features)
        values(:,k) = oops.app.objects.objectValues(objects,features(k));
    end
end
