function nodes = inspectorNodes(value)
%INSPECTORNODES Convert image information to the MATLABX expandable tree format.

    if isa(value,'matlabx.image.ImageMetadata')
        % Copy each normalized image metadata property to a plain struct for recursive inspection.
        record = struct();

        for name = string(properties(value)).'
            record.(name) = value.(name);
        end

        value = record;
    end

    % Accumulate the top-level inspector records in display order.
    nodes = {};

    if isstruct(value) && isscalar(value)
        % Use structure field names as the labels shown beside their nested values.
        names = fieldnames(value);
        nodes = cellfun(@(name) entry(name,value.(name)),names(:).','UniformOutput',false);
    elseif iscell(value) || isstruct(value)
        for k = 1:numel(value)
            if iscell(value), child = value{k}; else, child = value(k); end
            nodes{end+1} = entry("Item " + k,child); %#ok<AGROW>
        end
    end
end

function node = entry(label,value)
%ENTRY Convert one named value into a leaf or expandable inspector node.

    % Build any descendant nodes before deciding how to display this value.
    children = oops.app.html.inspectorNodes(value);

    % Only leaf nodes contain a textual value. Container nodes expand to their children.
    text = "";

    if isempty(children) && ~isempty(value)
        if ischar(value) || isstring(value)
            % Preserve line breaks in text metadata such as the OME XML description.
            lines = string(value);
            text = join(lines(:),newline);
        elseif isjava(value)
            text = string(class(value));
        elseif (isnumeric(value) || islogical(value)) && numel(value) > 32
            text = join(string(size(value))," × ") + " " + class(value);
        else
            text = strtrim(string(evalc('disp(value)')));
        end
    end

    node = struct('Label',string(label),'Text',text,'Children',{children});
end
