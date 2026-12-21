function plan = channelImportDialog(parent,kind,inputs,targets,names,mappings,registry,style,averagePreview)
%CHANNELIMPORTDIALOG Review input mappings with square, toolbar-free previews.
    plan = [];
    auxiliary = kind == "auxiliary";
    title = "Assign primary channels";
    columns = 1+auxiliary;
    targetNames = strings(0,1);
    if auxiliary
        title = "Import auxiliary channels";
        targetNames = [targets.Name];
    end
    definitions = arrayfun(@(definition) struct('Name',definition.Name, ...
        'Color',canonicalColor(definition.Color)),registry.Channels);
    tables = cellfun(@table2struct,mappings,'UniformOutput',false);
    catalog = struct('Kind',kind,'Files',{cellstr(names)},'Targets',{cellstr(targetNames)}, ...
        'Mappings',{tables},'Definitions',definitions,'Colors',{cellstr(matlabx.image.componentColorNames())});
    folder = fileparts(mfilename('fullpath'));
    script = "const importCatalog = " + string(jsonencode(catalog)) + ";" + newline + ...
        string(fileread(fullfile(folder,'channelImport.js')));
    document = matlabx.ui.html.document(string(fileread(fullfile(folder,'channelImport.html'))), ...
        Styles=string(fileread(fullfile(folder,'channelImport.css'))),Scripts=script, ...
        Theme=oops.config.themes.Preset.sharedTheme(style));

    screen = get(groot,'ScreenSize');
    fixedHeight = 327; % List, preview heading, mappings, actions, gaps, and padding.
    side = max(120,floor(min([500,(screen(3)-95)/columns,screen(4)-120-fixedHeight])));
    width = columns*side+10+(columns-1)*5;
    dialog = uifigure(Name=title,Position=[0 0 width side+fixedHeight],Visible="off", ...
        Theme=style.MATLABTheme,WindowStyle="modal",CloseRequestFcn=@(source,~) uiresume(source));
    cleanup = onCleanup(@() delete(dialog)); %#ok<NASGU>
    grid = uigridlayout(dialog,[1 1],Padding=0);
    view = uihtml(grid,HTMLSource=document,HTMLEventReceivedFcn=@receive);
    sourcePixels = [];
    sourceKey = [];
    targetIndex = 0;
    targetPNG = "";
    oops.app.centerDialog(dialog);
    dialog.Visible = "on";
    oops.Log.INFO(title+" dialog ready.");
    uiwait(dialog);
    clear cleanup

    function receive(~,event)
        data = event.HTMLEventData;
        try
            switch string(event.HTMLEventName)
                case "cancel"
                    uiresume(dialog);
                case "preview"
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
                    key = [data.source data.component];
                    if ~isequal(sourceKey,key)
                        if auxiliary
                            sourcePixels = inputs(data.source).getPlane(data.component,1,1);
                        else
                            average = averagePreview(inputs(data.source));
                            sourcePixels = average.getPlane(1,1,1);
                        end
                        sourceKey = key;
                    end
                    final.SourcePNG = previewPNG(sourcePixels,string(data.color));
                    sendEventToHTMLSource(view,"preview",final);
                case "apply"
                    draft = jsondecode(data);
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
                    pairs = draft.pairs(:);
                    if ~isequal(sort(pairs),(1:numel(inputs)).')
                        error('oops:app:InvalidImportPairing','Each source file must be assigned to one target.');
                    end
                    plan = oops.app.buildChannelImportPlan(kind,inputs,targets,names,nextMappings,pairs,registry);
                    if isempty(plan) && auxiliary
                        error('oops:app:NoAuxiliaryChannels','Check at least one auxiliary channel to import.');
                    end
                    uiresume(dialog);
            end
        catch exception
            oops.Log.EXCEPTION(exception);
            sendEventToHTMLSource(view,"status",exception.message);
        end
    end
end

function result = previewPNG(pixels,color)
%PREVIEWPNG Render scalar previews with the chosen channel tint.
    map = [];
    limits = [];
    if size(pixels,3) == 1
        [~,rgb] = matlabx.image.normalizeComponentColor(color);
        map = linspace(0,1,256).'*rgb;
        finite = double(pixels(isfinite(pixels)));
        if isempty(finite), finite = 0; end
        limits = [min(finite),max(finite)];
        if limits(2) <= limits(1), limits(2) = limits(1)+1; end
    end
    frame = oops.app.html.encodeFrame(struct(),pixels,map,limits,true);
    result = char(frame.PNG);
end

function color = canonicalColor(rgb)
    color = oops.render.canonicalComponentColor(rgb);
    if color == "", color = "gray"; end
end
