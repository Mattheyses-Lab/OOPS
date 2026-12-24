function plan = channelImportDialog(kind,inputs,targets,names,mappings,registry,averagePreview,showDialog,emit,closeDialog)
%CHANNELIMPORTDIALOG Review input mappings with square, toolbar-free previews.

    % Begin with no accepted plan. Cancel returns this empty value to the caller.
    plan = [];

    % The auxiliary dialog pairs each source file with a project image and can import several
    % checked components.
    auxiliary = kind == "auxiliary";
    title = "Assign primary channels";
    columns = 1+auxiliary;

    % The primary dialog has no target list because each file becomes a new project image.
    targetNames = strings(0,1);

    if auxiliary
        title = "Import auxiliary channels";
        targetNames = [targets.Name];
    end

    % Serialize each registered channel’s name and picker color for the browser controls.
    definitions = arrayfun(@(definition) struct('Name',definition.Name, ...
        'Color',canonicalColor(definition.Color)),registry.Channels);
    % Send the mapping tables as arrays of row records so the browser can edit them independently.
    tables = cellfun(@table2struct,mappings,'UniformOutput',false);
    catalog = struct('Kind',kind,'Files',{cellstr(names)},'Targets',{cellstr(targetNames)}, ...
        'Mappings',{tables},'Definitions',definitions,'Colors',{cellstr(matlabx.image.componentColorNames())});
    % Keep only the last previewed source raster so a color change can reuse it.
    sourcePixels = [];

    % Retain the unrounded primary average for Apply when no calibration is assigned.
    rawAverage = [];

    % Identify the cached preview with its source-file and component indices.
    sourceKey = [];

    % Zero is the sentinel for a target preview that has not been generated.
    targetIndex = 0;

    % Cache the last auxiliary target’s grayscale PNG separately from the source preview.
    targetPNG = "";
    oops.Log.INFO(title+" dialog ready.");
    showDialog("channel-import",title,catalog,@receive);

    function receive(event,data)
    %RECEIVE Handle a preview request, apply reviewed channel mappings, or cancel the dialog.

        try
            switch event
                case "cancel"
                    closeDialog();
                case "preview"
                    % Echo the request number so the dialog can discard an image received after
                    % navigation.
                    final = struct('Request',data.request);

                    if auxiliary && data.targetKnown ~= data.target
                        if targetIndex ~= data.target
                            image = targets(data.target);
                            pixels = oops.render.intensityDisplayValues(image,oops.analysis.Analyzer.ensureAverageIntensity(image));
                            targetPNG = previewPNG(pixels,"gray");
                            targetIndex = data.target;
                        end

                        final.TargetPNG = targetPNG;
                    end

                    % Read a new source only when the selected file or component differs from the
                    % cached preview.
                    key = [data.source data.component];

                    if ~isequal(sourceKey,key)
                        if auxiliary
                            sourcePixels = inputs(data.source).getPlane(data.component,1,1);
                        else
                            [average,rawAverage] = averagePreview(inputs(data.source));
                            sourcePixels = average.getPlane(1,1,1);
                        end

                        sourceKey = key;
                    end

                    final.SourcePNG = previewPNG(sourcePixels,string(data.color));
                    emit("preview",final);
                case "apply"
                    % Decode the reviewed browser table with one mapping list per file and one
                    % pairing entry per target.
                    draft = jsondecode(data);

                    % Start from the original tables so acquisition component names and row order
                    % remain intact.
                    nextMappings = mappings;

                    for k = 1:numel(mappings)
                        rows = draft.mappings(k).Rows;
                        nextMappings{k}.ProjectChannel = string({rows.ProjectChannel}).';
                        nextMappings{k}.Color = string({rows.Color}).';

                        if auxiliary
                            nextMappings{k}.Import = reshape([rows.Import],[],1);
                        else
                            nextMappings{k}.Name = string({rows.Name}).';
                        end
                    end

                    % Flatten the pairing vector to check that it is a permutation of the
                    % available source files.
                    pairs = draft.pairs(:);

                    if ~isequal(sort(pairs),(1:numel(inputs)).')
                        error('oops:app:InvalidImportPairing','Each source file must be assigned to one target.');
                    end

                    % Validate the edited mappings against their model targets before returning
                    % the import plan.
                    plan = oops.app.channelImport.buildChannelImportPlan(kind,inputs,targets,names,nextMappings,pairs,registry);

                    if ~auxiliary && ~isempty(plan)
                        [plan.RawAverage] = deal([]);

                        if ~isempty(sourceKey), plan(sourceKey(1)).RawAverage = rawAverage; end
                    end
                    if isempty(plan) && auxiliary
                        error('oops:app:NoAuxiliaryChannels','Check at least one auxiliary channel to import.');
                    end
                    closeDialog();
            end
        catch exception
            oops.Log.EXCEPTION(exception);
            emit("status",exception.message);
        end
    end
end

function result = previewPNG(pixels,color)
%PREVIEWPNG Render scalar previews with the chosen channel tint.

    % Leave the map empty for a color input that already contains RGB values.
    map = [];

    % Only scalar previews need a numeric range or palette.
    limits = [];

    if size(pixels,3) == 1
        [~,rgb] = matlabx.image.normalizeComponentColor(color);
        map = linspace(0,1,256).'*rgb;

        % Determine the preview range from finite samples so missing values do not affect the
        % contrast.
        finite = double(pixels(isfinite(pixels)));

        if isempty(finite), finite = 0; end
        limits = [min(finite),max(finite)];

        if limits(2) <= limits(1), limits(2) = limits(1)+1; end
    end

    frame = oops.app.html.image.encodeFrame(struct(),pixels,map,limits,true);
    result = char(frame.PNG);
end

function color = canonicalColor(rgb)
%CANONICALCOLOR Convert a project channel color to a preview dropdown name, using gray as the fallback.

    color = oops.render.canonicalComponentColor(rgb);

    if color == "", color = "gray"; end
end
