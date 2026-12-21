function plan = buildChannelImportPlan(kind,inputs,targets,names,mappings,pairs,registry)
%BUILDCHANNELIMPORTPLAN Validate reviewed channel mappings before importing.
    if kind == "primary"
        plan = struct('Input',{},'ImageName',{},'ChannelName',{},'ChannelColor',{});
        for k = 1:numel(inputs)
            row = mappings{k};
            name = strtrim(row.Name(1));
            if name == ""
                error('oops:app:MissingChannelName','Every primary channel needs a name.');
            end
            [~,color] = matlabx.image.normalizeComponentColor(string(row.Color(1)));
            if row.ProjectChannel(1) == "New channel..."
                definition = registry.findByName(name);
            else
                definition = registry.findByName(row.ProjectChannel(1));
            end
            if ~isempty(definition)
                name = definition.Name;
                color = definition.Color;
            end
            plan(end+1,1) = struct('Input',inputs(k),'ImageName',names(k), ...
                'ChannelName',name,'ChannelColor',color); %#ok<AGROW>
        end
    else
        plan = struct('Image',{},'Input',{},'ComponentIndex',{},'ChannelName',{},'ChannelColor',{});
        for k = 1:numel(targets)
            source = inputs(pairs(k));
            rows = mappings{pairs(k)};
            selected = find(rows.Import);
            channelNames = strtrim(rows.ProjectChannel(selected));
            if any(channelNames == "")
                error('oops:app:MissingChannelName','Every imported component needs a project channel name.');
            end
            if numel(unique(lower(channelNames))) ~= numel(channelNames)
                error('oops:app:DuplicateChannelMapping', ...
                    'A target image cannot map two components to the same project channel.');
            end
            for index = 1:numel(selected)
                row = selected(index);
                name = channelNames(index);
                colorName = string(rows.Color(row));
                definition = registry.findByName(name);
                if ~isempty(definition)
                    expected = matlabx.ui.axes.ImageAxes.canonicalComponentColorName( ...
                        matlabx.colors.names.fromRGB(definition.Color,"Palette","MATLAB"));
                    if ~strcmpi(colorName,expected)
                        error('oops:app:ChannelColorMismatch','%s is already registered with the color %s.',name,expected);
                    end
                end
                component = source.getComponent(row);
                if ~component.IsScalar || component.SizeZ ~= 1 || component.SizeT ~= 1
                    error('oops:app:UnsupportedChannelShape','%s must resolve to one scalar Z/T plane.',rows.SourceChannel(row));
                end
                if component.SizeY ~= targets(k).Input.SizeY || component.SizeX ~= targets(k).Input.SizeX
                    error('oops:app:ChannelSizeMismatch','%s does not match the target image dimensions.',rows.SourceChannel(row));
                end
                [~,color] = matlabx.image.normalizeComponentColor(colorName);
                plan(end+1) = struct('Image',targets(k),'Input',source,'ComponentIndex',row, ...
                    'ChannelName',name,'ChannelColor',color); %#ok<AGROW>
            end
        end
    end
    channelNames = lower(string({plan.ChannelName}));
    for name = unique(channelNames)
        matching = channelNames == name;
        if size(unique(vertcat(plan(matching).ChannelColor),'rows'),1) > 1
            error('oops:app:ChannelColorMismatch','%s must use one project color.',plan(find(matching,1)).ChannelName);
        end
    end
end
