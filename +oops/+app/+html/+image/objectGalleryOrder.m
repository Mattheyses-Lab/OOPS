% Object-Oriented Polarization Software (OOPS)
% SPDX-License-Identifier: GPL-3.0-or-later

function order = objectGalleryOrder(images,project,groupBy,scope)
%OBJECTGALLERYORDER Index gallery objects and their sections without reading pixels.

    % Objects in image order, with the owning image index repeated for each object.
    lists = arrayfun(@(image) image.Objects(:),images,'UniformOutput',false);
    objects = vertcat(oops.model.Object.empty(0,1),lists{:});
    owners = repelem((1:numel(images)).',cellfun(@numel,lists(:)));
    section = zeros(numel(objects),1);
    sections = struct('Name',{},'Color',{},'Count',{},'First',{});

    switch groupBy
        case "Group"
            ids = arrayfun(@(image) image.Parent.ID,images);
            keys = ids(owners);
            categories = project.Groups;
        case "Image"
            ids = oops.model.internal.ids(images);
            keys = ids(owners);
            categories = images;
        case "Label"
            keys = reshape(string({objects.LabelID}),[],1);
            categories = project.Labels.labels();
        otherwise
            order = struct('Objects',objects,'Section',section,'Sections',sections);
            return;
    end

    % Match stable IDs in registry order, then sort by section while preserving
    % the original object order inside each section.
    [~,categoryIndex] = ismember(keys,oops.model.internal.ids(categories));
    categoryIndex = categoryIndex(:);
    if isempty(categoryIndex)
        order = struct('Objects',objects,'Section',section,'Sections',sections);
        return;
    end
    counts = accumarray(categoryIndex(categoryIndex > 0),1,[numel(categories) 1]);
    first = 1;

    for index = reshape(find(counts > 0),1,[])
        category = categories(index);
        name = category.Name;
        color = "";
        if groupBy == "Image"
            if scope == "Project", name = category.Parent.Name + " › " + name; end
        else
            color = string(sprintf('#%02X%02X%02X',round(255*category.Color)));
        end
        sections(end+1) = struct('Name',name,'Color',color,'Count',counts(index),'First',first); %#ok<AGROW>
        section(categoryIndex == index) = numel(sections);
        first = first+counts(index);
    end

    if any(categoryIndex == 0)
        count = nnz(categoryIndex == 0);
        sections(end+1) = struct('Name',"Unlabeled",'Color',"",'Count',count,'First',first);
        section(categoryIndex == 0) = numel(sections);
    end

    [section,indices] = sort(section,'ascend');
    order = struct('Objects',objects(indices),'Section',section,'Sections',sections);
end
