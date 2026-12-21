% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function fig = launch(options)
%LAUNCH Open an empty HTML workspace or attach an explicitly supplied project.

    arguments
        options.Project oops.model.Project = oops.model.Project.empty()
        options.File (1,1) string = ""
        options.Visible (1,1) matlab.lang.OnOffSwitchState = "on"
    end
    oops.setup.setupSearchPath();
    oops.setup.matlabx(UI=false);
    project = options.Project;
    ownsProject = isempty(project);
    if options.File ~= ""
        if ~isempty(project)
            error('oops:html:ConflictingProject','Supply a project or a project file.');
        end
        project = oops.io.project.load(options.File);
    end

    appSettings = oops.config.Settings.load();
    revision = 0;
    displayRevision = 0;
    objectRevision = 0;
    geometryRevision = 0;
    plotScopeRevision = 0;
    measurementRevision = 0;
    orientationRevision = 0;
    imageLayers = [];
    cropLayers = [];
    cropBundle = [];
    pinnedImage = "";
    pinnedCalibration = strings(0,1);
    showingObjectViews = false;
    showingChannels = false;
    auxiliaryPlanes = struct('Assignment',{},'Pixels',{});
    auxiliaryImageID = "";
    token = 0;
    maskToken = 0;
    imageMask = emptyMask();
    cropMask = emptyMask();
    frames = repmat(emptyPlane(),1,6);
    logger = oops.Log.get();
    ready = false;
    inspector = [];
    inspectorView = [];
    settings = currentSettings();
    theme = oops.config.themes.Preset.sharedTheme(settings.GUIStyle);
    assetFolder = fileparts(mfilename('fullpath'));
    definitions = oops.app.viewPresets();
    themes = oops.config.themes.Preset.catalog();
    themeItems = arrayfun(@(item) struct('ID',item.ID,'Name',item.Name),themes);
    luts = struct('Name',{},'Category',{});
    for category = reshape(string(matlabx.colors.maps.Registry.categories()),1,[])
        for name = reshape(matlabx.colors.maps.Registry.names(category),1,[])
            luts(end+1) = struct('Name',name,'Category',category); %#ok<AGROW>
        end
    end
    colors = matlabx.image.componentColorNames();
    catalog = struct('Presets',{cellstr([definitions.Name])},'Themes',themeItems, ...
        'LUTs',luts,'Colors',{cellstr(colors)});
    iconFolder = fullfile(assetFolder,'..','..','..','assets','icons','html');
    for name = ["navigation","labels","layers","edit","drag-grip","sliders","mask","boundaries","scatter","swarm","polar","sinusoid","dual-line-plot","orientation"]
        catalog.RailIcons.(replace(name,"-","_")) = string(fileread(fullfile(iconFolder,name+".svg")));
    end
    commonScript = "const workspaceCatalog = " + string(jsonencode(catalog)) + ";" + newline + ...
        string(fileread(fullfile(assetFolder,'popovers.js'))) + newline + ...
        string(fileread(fullfile(assetFolder,'treeActions.js'))) + newline + ...
        string(fileread(fullfile(assetFolder,'collectionTree.js'))) + newline;
    styles = string(fileread(fullfile(assetFolder,'workspace.css')));
    managerScript = commonScript + string(fileread(fullfile(assetFolder,'collectionManager.js')));
    script = commonScript + string(fileread(fullfile(assetFolder,'displayPanel.js'))) + newline + ...
        string(fileread(fullfile(assetFolder,'settingsPanel.js'))) + newline + ...
        string(fileread(fullfile(assetFolder,'segmentationPanel.js'))) + newline + ...
        string(fileread(fullfile(assetFolder,'workspace.js')));
    source = matlabx.ui.html.document(string(fileread(fullfile(assetFolder,'workspace.html'))), ...
        Styles=styles,Scripts=script,IncludePlotly=true,Theme=theme);

    fig = uifigure(Name="OOPS Workspace",Position=[100 100 1450 850],Visible="off");
    try
        matlabx.ui.themes.applyWindow(fig,theme);
        grid = uigridlayout(fig,[1 1],Padding=0,RowHeight={'1x'},ColumnWidth={'1x'});
        browser = uihtml(grid,HTMLSource=source,HTMLEventReceivedFcn=@onEvent);
        subscription = addlistener(logger,'EntryAdded',@appendLog);
        fig.DeleteFcn = @release;
        fig.CloseRequestFcn = @closeWindow;
        reconcile();
        publish(true);
        oops.app.centerDialog(fig);
        fig.Visible = options.Visible;
    catch exception
        delete(fig);
        if ownsProject && ~isempty(project) && isvalid(project), delete(project); end
        rethrow(exception);
    end

    function onEvent(origin,event)
    %ONEVENT Dispatch browser actions to the existing OOPS model and workflows.
        data = event.HTMLEventData;
        name = string(event.HTMLEventName);
        if isempty(project) && ~ismember(name,["ready","command","render"]), return; end
        try
            switch name
                case "ready"
                    ready = true;
                    entries = logger.Entries;
                    send("logHistory",arrayfun(@matlabx.ui.html.logRecord,entries(max(1,end-199):end)));
                    if ~isempty(imageLayers), send("imageLayers",imageLayers); end
                    if ~isempty(cropLayers), send("cropLayers",scalarText(cropLayers)); end
                case "objectViews"
                    showingObjectViews = logical(data);
                    if ~showingObjectViews
                        releaseObjectStack();
                        cropBundle = [];
                    end
                case "channelView"
                    showingChannels = logical(data);
                    if ~showingChannels
                        auxiliaryPlanes = auxiliaryPlanes([]);
                        auxiliaryImageID = "";
                        [frames.CompositePreview] = deal([]);
                    end
                case "command"
                    runCommand(string(data));
                case "activate"
                    navigate(data,false);
                case "toggle"
                    navigate(data,true);
                case "treeEdit"
                    editTreeRow(data,origin);
                case "treeCreate"
                    createTreeRow(string(data.kind),origin);
                case "treeMergeLabels"
                    mergeCheckedLabels(origin);
                case "treeMove"
                    moveTreeRow(data);
                case "treeCommand"
                    treeCommand(data,ancestor(origin,'figure'));
                case "segmentationEdit"
                    editSegmentation(data);
                case "render"
                    render(data);
                case "pixel"
                    replyPixel(data);
                case "inspect"
                    inspectImage(data.action);
                case "displayEditor"
                    result = oops.app.html.displayEditor(project,data);
                    if ~isempty(result)
                        result.Request = data.request;
                        result.Domain = string(data.domain);
                        action = string(data.action);
                        if ismember(action,["limits","reset","auto","keepAuto","lock","method"])
                            % Crop sources cache their display metadata along with pixels.
                            cropBundle = [];
                            result.LimitsChanged = true;
                            result.ImageID = string(data.image);
                            result.ChannelID = string(data.channel);
                        end
                        send("displayEditor",scalarText(result));
                        if ismember(action,["mode","color","lut"])
                            orientationRevision = orientationRevision+1;
                            publish(true,false,false);
                        end
                    end
                case "plotObject"
                    activatePlottedObject(string(data));
                case "labelHotkey"
                    labelHotkey(data);
                case "setting"
                    editWorkspaceSetting(data);
                case "orientationField"
                    requestOrientationField(data);
                case "boundaryState"
                    setBoundaryState(data);
                case "lutPreviews"
                    previews = cell(1,numel(data));
                    for k = 1:numel(data)
                        name = string(data(k).Name);
                        category = string(data(k).Category);
                        map = matlabx.colors.maps.Registry.map(name,category);
                        rgb = round(255*map(round(linspace(1,size(map,1),16)),:));
                        previews{k} = struct('Name',char(name),'Category',char(category), ...
                            'Colors',{cellstr(compose("rgb(%d,%d,%d)",rgb))});
                    end
                    send("lutPreviews",previews);
                case "configurePlot"
                    configurePlot(string(data));
                case "copySVG"
                    clipboard('copy',char(data));
                    send("status","SVG source copied.");
                case "saveSVG"
                    saveSVG(data);
            end
        catch exception
            oops.Log.EXCEPTION(exception);
            if string(event.HTMLEventName) == "render"
                response = emptyFrame(data);
                response.Message = string(exception.message);
                send("frame",response);
            elseif name == "segmentationEdit"
                publish(true,false,true);
                send("status",string(exception.message));
            elseif name == "treeEdit"
                sendEventToHTMLSource(origin,"treeEdited",struct('Request',data.request,'Error',exception.message));
            else
                if isvalid(origin), sendEventToHTMLSource(origin,"status",string(exception.message)); end
            end
        end
    end

    function publish(renderChanged,displayChanged,geometryChanged,refreshMeasurementPlots)
        if nargin < 2, displayChanged = renderChanged; end
        if nargin < 3, geometryChanged = renderChanged; end
        if nargin < 4, refreshMeasurementPlots = renderChanged; end
        if refreshMeasurementPlots, measurementRevision = measurementRevision+1; end
        if displayChanged, displayRevision = displayRevision+1; end
        if renderChanged
            revision = revision+1;
            frames = repmat(emptyPlane(),1,6);
        end
        hasProject = ~isempty(project);
        settings = currentSettings();
        data = struct('Name',"No project",'HasProject',hasProject,'CanSave',false, ...
            'Revision',revision,'Presets',presets(), ...
            'Themes',themeItems,'ThemeID',oops.config.themes.Preset.match(settings.GUIStyle.toStruct(),themes), ...
            'ProjectObjectCount',0,'ProjectCheckedCount',0,'GroupObjectCount',0,'GroupCheckedCount',0, ...
            'DisplayChannels',[],'AuxiliaryChannelIDs',strings(1,0), ...
            'DisplayRevision',displayRevision,'PrimaryChannelID',"", ...
            'Sources',sources(),'Groups',[],'GroupID',"", ...
            'Images',[],'ImageID',"",'Objects',[],'ObjectID',"", ...
            'Labels',[],'LabelID',"",'CheckedLabels',[],'Channels',[],'OrientationAvailable',false, ...
            'PlotScopeRevision',plotScopeRevision,'MeasurementRevision',measurementRevision,'OrientationRevision',orientationRevision, ...
            'PlotSettings',struct(),'PlotVariables',[], ...
            'CheckedGroups',[],'CheckedImages',[],'CheckedObjects',[], ...
            'Calibrations',[], ...
            'GeometryRevision',geometryRevision,'ObjectRevision',objectRevision,'Location',"No active image");
        if ~hasProject
            fig.Name = "OOPS — No project";
            browser.Data = data;
            return;
        end
        group = project.ActiveGroup;
        image = project.ActiveImage;
        object = project.ActiveObject;
        allImages = imagesIn("Project");
        groupImages = imagesIn("Group");
        data.Name = project.Name;
        fig.Name = "OOPS — " + project.Name;
        data.CanSave = all(arrayfun(@(im) im.Input.IsFileBacked,allImages));
        [data.ProjectObjectCount,data.ProjectCheckedCount] = countObjects(allImages);
        [data.GroupObjectCount,data.GroupCheckedCount] = countObjects(groupImages);
        data.Groups = collectionItems(project.Groups,false);
        for k = 1:numel(project.Groups)
            data.Groups(k).CalibrationIDs = project.Groups(k).CalibrationIDs;
        end
        data.Calibrations = items(project.Calibrations);
        data.Labels = collectionItems(project.Labels.labels(),true);
        data.LabelID = project.Labels.ActiveLabelID;
        data.CheckedLabels = project.Labels.SelectedLabelIDs;
        variables = oops.model.ObjectMeasurements.plottableNames(project);
        names = oops.model.ObjectMeasurements.labels(variables,project);
        data.PlotVariables = arrayfun(@(k) struct('ID',variables(k),'Name',names(k)),1:numel(variables));
        data.PlotSettings = scalarText(workspaceSettings(settings));
        data.CheckedGroups = project.SelectedGroupIDs;
        data.DisplayChannels = items(displayChannels(project,image));
        definitions = project.Channels.Channels;
        data.Channels = collectionItems(definitions,false);
        data.AuxiliaryChannelIDs = [definitions([definitions.IsAuxiliary]).ID];
        if ~isempty(group)
            data.GroupID = group.ID;
            data.Images = items(group.Images);
            data.CheckedImages = group.SelectedImageIDs;
            data.Location = group.Name;
        end
        layerPatch = [];
        if isempty(image) || image.ID ~= auxiliaryImageID
            auxiliaryPlanes = auxiliaryPlanes([]);
            auxiliaryImageID = "";
        else
            % Drop entries whose assignment was removed or replaced.
            assignments = image.AuxiliaryChannels;
            auxiliaryPlanes = auxiliaryPlanes(arrayfun(@(entry) isvalid(entry.Assignment) && ...
                any(assignments == entry.Assignment),auxiliaryPlanes));
        end
        if ~isempty(image)
            data.ImageID = image.ID;
            data.PrimaryChannelID = image.PrimaryChannelID;
            data.CheckedObjects = image.SelectedObjectIDs;
            data.Location = data.Location + " › " + image.Name;
            data.Objects = items(image.Objects);
            data.OrientationAvailable = ~isempty(image.Azimuth) && ~isempty(image.Order);
            sameImage = ~isempty(imageLayers) && imageLayers.ImageID == image.ID;
            if geometryChanged || ~sameImage
                objects = oops.app.html.imageLayers(image);
                imageMask = cacheMask(imageMask,image.ID,image.Mask);
                geometryRevision = geometryRevision+1;
                layerPatch = struct('ImageID',image.ID,'Revision',geometryRevision);
                if ~sameImage
                    imageLayers = struct('ImageID',image.ID);
                end
                if ~sameImage || ~isequal(imageLayers.Objects,objects)
                    imageLayers.Objects = objects;
                    imageLayers.BoundaryRevision = geometryRevision;
                    layerPatch.Objects = objects;
                    layerPatch.BoundaryRevision = geometryRevision;
                end
                if ~sameImage || imageLayers.Mask.Key ~= imageMask.Payload.Key
                    imageLayers.Mask = imageMask.Payload;
                    layerPatch.Mask = imageLayers.Mask;
                end
                imageLayers.Revision = geometryRevision;
                cropLayers = [];
            end
        else
            imageLayers = [];
            cropLayers = [];
        end
        if pinnedImage ~= "" && pinnedImage ~= data.ImageID, releaseObjectStack(); end
        if ~isempty(object)
            data.ObjectID = object.ID;
            data.Location = data.Location + " › " + object.Name;
        end
        data.Segmentation = scalarText(segmentationSnapshot(settings.Segmentation,image));
        data.GeometryRevision = geometryRevision;
        browser.Data = data;
        if ~isempty(layerPatch) && ready, send("imageLayers",layerPatch); end
    end


    function navigate(data,toggle)
        id = string(data.id);
        image = project.ActiveImage;
        oldImageID = "";
        if ~isempty(image), oldImageID = image.ID; end
        switch string(data.kind)
            case "group"
                if ~toggle && id == project.ActiveGroupID, return; end
                plotScopeRevision = plotScopeRevision+1;
                if toggle
                    project.setSelectedGroups(toggleID(project.SelectedGroupIDs,id));
                else
                    project.setActiveGroup(id);
                    reconcile();
                end
            case "label"
                if toggle
                    project.Labels.setSelectedByID(toggleID(project.Labels.SelectedLabelIDs,id));
                else
                    project.Labels.setActiveByID(id);
                end
                plotScopeRevision = plotScopeRevision+1;
            case "image"
                if ~toggle && id == oldImageID, return; end
                group = project.ActiveGroup;
                if toggle
                    group.setSelectedImages(toggleID(group.SelectedImageIDs,id));
                else
                    project.setActiveImage(id);
                    reconcile();
                end
            case "object"
                if isempty(image) || (isfield(data,'image') && string(data.image) ~= image.ID), return; end
                if toggle
                    image.setSelectedObjects(toggleID(image.SelectedObjectIDs,id));
                elseif id ~= image.ActiveObjectID
                    image.setActiveObject(id);
                else
                    return;
                end
                publishObjectState(~toggle,toggle);
                return;
        end
        image = project.ActiveImage;
        newImageID = "";
        if ~isempty(image), newImageID = image.ID; end
        changed = oldImageID ~= newImageID;
        publish(changed,changed,false);
    end

    function publishObjectState(moved,selectionChanged)
    %PUBLISHOBJECTSTATE Update bookmarks without invalidating unrelated frames.
        image = project.ActiveImage;
        if isempty(image), return; end
        if moved
            objectRevision = objectRevision+1;
            cropBundle = [];
            cropLayers = [];
        end
        location = project.ActiveGroup.Name + " › " + image.Name;
        object = image.ActiveObject;
        if ~isempty(object), location = location + " › " + object.Name; end
        data = struct('ImageID',image.ID,'ObjectID',image.ActiveObjectID, ...
            'CheckedObjects',{cellstr(image.SelectedObjectIDs)},'Location',location, ...
            'ObjectRevision',objectRevision,'GeometryRevision',geometryRevision);
        if selectionChanged
            [~,data.ProjectCheckedCount] = countObjects(imagesIn("Project"));
            [~,data.GroupCheckedCount] = countObjects(imagesIn("Group"));
        end
        send("objectState",scalarText(data));
    end

    function reconcile()
        if isempty(project), return; end
        if isempty(project.ActiveGroup) && ~isempty(project.Groups)
            project.setActiveGroup(project.Groups(1));
        end
        group = project.ActiveGroup;
        if isempty(group), return; end
        if isempty(project.ActiveImage) && ~isempty(group.Images)
            project.setActiveImage(group.Images(1));
        end
        image = project.ActiveImage;
        if ~isempty(image) && isempty(image.ActiveObject) && ~isempty(image.Objects)
            image.setActiveObject(image.Objects(1));
        end
    end

    function runCommand(id)
    %RUNCOMMAND Route shell menu actions to the existing workflows.
        parts = split(id,":");
        if isempty(project) && ~ismember(parts(1),["new","open","theme","styles","saveDefaults","loadDefaults"])
            return;
        end
        switch parts(1)
            case "new"
                if confirmClose()
                    settings = oops.config.Settings();
                    original = currentSettings();
                    settings.fromStruct(original.toStruct());
                    replaceProject(oops.model.Project("Untitled",settings));
                end
            case "open"
                openProject();
            case {"groups","labels","channels"}
                kind = upper(extractBefore(id,2))+extractAfter(id,1);
                if oops.app.withDialogFocus(fig,@oops.app.manageProjectCollection, ...
                        project,fig,kind,Dialog=@showCollectionDraft)
                    reconcile();
                    publish(true);
                end
            case "close"
                if confirmClose()
                    appSettings.fromStruct(project.Settings.toStruct());
                    replaceProject(oops.model.Project.empty());
                end
            case "save"
                saveProject(false);
            case "saveAs"
                saveProject(true);
            case {"importPolarization","importCalibration"}
                importStacks(id);
            case "importAuxiliary"
                importAuxiliary();
            case "importMasks"
                importMasks();
            case "labelSelected"
                labelSelected();
            case "summary"
                oops.export.Exporter.exportSummaryTables(project,Owner=fig);
            case "images"
                exportImages();
            case "run"
                runAnalysis(parts(2));
            case "objects"
                changeObjectSelection(parts(2),parts(3));
            case {"fit","scan"}
                settings = project.Settings.ObjectIntensityProfile;
                kind = "Fit";
                if id == "scan"
                    kind = "Scan";
                    settings = project.Settings.ObjectMidlineScan;
                end
                oops.app.openObjectPlot(project.ActiveObject,kind,settings,fig,project.Settings.GUIStyle);
            case "overview"
                oops.app.openObjectImageView(project,"Overview",fig);
            case "montage"
                oops.app.openObjectImageView(project,"Montage",fig);
            case {"theme","styles"}
                editTheme(parts);
            case "saveDefaults"
                settings = currentSettings();
                settings.save();
            case "loadDefaults"
                settings = oops.config.Settings.load();
                cleaner = onCleanup(@() delete(settings)); %#ok<NASGU>
                destination = currentSettings();
                destination.fromStruct(settings.toStruct());
                applyTheme(destination.GUIStyle);
                publish(true);
            case "runtime"
                showInspector("OOPS Runtime Status",oops.runtime.cacheStatus(project),struct(),"properties");
        end
    end

    function images = imagesIn(scope)
    %IMAGESIN Resolve a selection scope in the model's order.
        groups = project.Groups;
        if scope == "Image"
            images = project.ActiveImage;
            return;
        elseif scope == "Group"
            groups = project.ActiveGroup;
        end
        images = oops.model.Image.empty(0,1);
        for group = reshape(groups,1,[])
            images = [images;group.Images(:)]; %#ok<AGROW>
        end
    end

    function applied = showCollectionDraft(~,title,original,actions,varargin)
    %SHOWCOLLECTIONDRAFT Reuse the inline tree editor with a window-local draft.
        kind = extractAfter(title,"Edit ");
        kind = extractBefore(kind,strlength(kind));
        applied = false;
        draft = original;
        keys = "row-" + string((1:height(draft)).');
        checked = strings(0,1);
        active = "";
        window = uifigure(Name=title,Visible="off",Position=[100 100 440 510],WindowStyle="modal");
        cleanup = onCleanup(@() delete(window)); %#ok<NASGU>
        window.CloseRequestFcn = @(source,~) uiresume(source);
        matlabx.ui.themes.applyWindow(window,theme);
        grid = uigridlayout(window,[1 1],Padding=0);
        markup = "<!doctype html><html lang='en'><head><meta charset='utf-8'></head><body>" + ...
            "<main class='collection-manager' data-kind='"+kind+"'><header>"+title+"</header>" + ...
            "<ul class='check-tree' role='tree' aria-label='"+kind+"s'></ul>" + ...
            "<div role='status'></div><footer><button type='button' data-new>New "+kind+"</button>" + ...
            "<div><button type='button' data-cancel>Cancel</button> " + ...
            "<button type='button' data-apply>Apply</button></div></footer></main></body></html>";
        document = matlabx.ui.html.document(markup,Styles=styles,Scripts=managerScript,Theme=theme);
        view = uihtml(grid,HTMLSource=document,HTMLEventReceivedFcn=@draftEvent);
        publishDraft();
        oops.app.centerDialog(window);
        window.Visible = "on";
        uiwait(window);
        clear cleanup

        function publishDraft()
            rows = repmat(struct('ID',"",'EditID',"",'Name',"",'Color',"", ...
                'Hotkey',"",'Protected',false,'CalibrationIDs',[]),height(draft),1);
            for k = 1:height(draft)
                rows(k).ID = keys(k);
                rows(k).EditID = draft.ID(k);
                rows(k).Name = draft.Name(k);
                rows(k).Color = string(sprintf('#%02X%02X%02X',round(255*draft.Color(k,:))));
                rows(k).Hotkey = draft.Hotkey(k);
                rows(k).Protected = draft.Protected(k);
                if kind == "group", rows(k).CalibrationIDs = draft.CalibrationIDs{k}; end
            end
            view.Data = struct('HasProject',true,'Items',rows,'Active',active,'Checked',checked, ...
                'Calibrations',items(project.Calibrations));
        end

        function draftEvent(~,event)
            name = string(event.HTMLEventName);
            data = event.HTMLEventData;
            try
                index = [];
                if isstruct(data) && isfield(data,'id'), index = find(keys == string(data.id),1); end
                revealed = "";
                switch name
                    case "cancelCollection"
                        uiresume(window);
                        return;
                    case "applyCollection"
                        applied = actions.Apply(original,draft,window);
                        if applied, uiresume(window); end
                        return;
                    case "treeCreate"
                        draft = [draft; actions.New(draft)];
                        revealed = matlabx.utils.text.uniqueID();
                        keys(end+1,1) = revealed;
                    case "activate"
                        if isempty(index), return; end
                        active = keys(index);
                    case "toggle"
                        if isempty(index), return; end
                        checked = toggleID(checked,keys(index));
                    case "treeEdit"
                        if isempty(index), return; end
                        draft.Name(index) = strtrim(string(data.value.Name));
                        draft.Color(index,:) = reshape(double(data.value.Color),1,3);
                        if kind == "label"
                            if ~draft.Protected(index), draft.ID(index) = strtrim(string(data.value.ID)); end
                            draft.Hotkey(index) = lower(strtrim(string(data.value.Hotkey)));
                        elseif kind == "group"
                            draft.CalibrationIDs{index} = reshape(string(data.value.CalibrationIDs),[],1);
                        end
                        sendEventToHTMLSource(view,"treeEdited",struct('Request',data.request,'Error',''));
                    case "treeMove"
                        if isempty(index) || draft.Protected(index), return; end
                        before = string(data.before);
                        if before == keys(index), return; end
                        order = (1:height(draft)).';
                        order(index) = [];
                        anchor = find(keys(order) == before,1);
                        if isempty(anchor), anchor = numel(order)+1; end
                        if anchor == 1 && any(draft.Protected), return; end
                        order = [order(1:anchor-1);index;order(anchor:end)];
                        draft = draft(order,:);
                        keys = keys(order);
                    case "treeCommand"
                        switch string(data.action)
                            case "Select", checked = keys;
                            case "Clear", checked = strings(0,1);
                            case "Invert", checked = keys(~ismember(keys,checked));
                            case "Delete", removeDraftRows(index);
                            case "DeleteSelected", removeDraftRows(find(ismember(keys,checked)));
                        end
                    case "treeMergeLabels"
                        indices = find(ismember(keys,checked));
                        if numel(indices) < 2 || any(draft.Protected(indices)), return; end
                        merged = actions.Merge(draft,indices);
                        removeDraftRows(indices);
                        draft = [draft;merged];
                        revealed = matlabx.utils.text.uniqueID();
                        keys(end+1,1) = revealed;
                    otherwise
                        return;
                end
                publishDraft();
                if revealed ~= ""
                    sendEventToHTMLSource(view,"treeCreated",struct('Kind',char(kind),'ID',char(revealed)));
                end
            catch exception
                oops.Log.EXCEPTION(exception);
                if name == "treeEdit"
                    sendEventToHTMLSource(view,"treeEdited",struct('Request',data.request,'Error',exception.message));
                else
                    sendEventToHTMLSource(view,"status",exception.message);
                end
            end
        end

        function removeDraftRows(indices)
            indices(draft.Protected(indices)) = [];
            checked = checked(~ismember(checked,keys(indices)));
            if ismember(active,keys(indices)), active = ""; end
            keys(indices) = [];
            draft(indices,:) = [];
        end
    end

    function createTreeRow(kind,origin)
    %CREATETREEROW Create the entry first so the editor has a stable row ID.
        if ~ismember(kind,["group","label","channel"]), return; end
        [members,~] = treeScope(kind,"");
        prefix = upper(extractBefore(kind,2))+extractAfter(kind,1);
        number = numel(members)+1-double(kind=="label");
        names = string({members.Name});
        name = prefix+" "+number;
        while any(strcmpi(name,names))
            number = number+1;
            name = prefix+" "+number;
        end
        switch kind
            case "group"
                item = project.addGroup(name);
                id = item.ID;
                reconcile();
            case "label"
                id = project.addLabel(name);
            case "channel"
                item = project.Channels.add(name);
                id = item.ID;
        end
        plotScopeRevision = plotScopeRevision+1;
        publish(kind == "channel",kind == "channel",false);
        if isvalid(origin), sendEventToHTMLSource(origin,"treeCreated",struct('Kind',char(kind),'ID',char(id))); end
    end

    function mergeCheckedLabels(origin)
    %MERGECHECKEDLABELS Reassign objects using the same model merge as the native app.
        ids = project.Labels.SelectedLabelIDs;
        if numel(ids) < 2 || any(ids == "unlabeled"), return; end
        original = project;
        owner = ancestor(origin,'figure');
        reply = oops.app.withDialogFocus(owner,@uiconfirm,owner, ...
            "Merge " + numel(ids) + " selected labels and update their object assignments?", ...
            "Merge labels",Options=["Merge","Cancel"],DefaultOption=2,CancelOption=2,Icon="warning");
        if reply ~= "Merge" || isempty(project) || ~isvalid(original) || project ~= original || ...
                ~all(ismember(ids,project.Labels.ids())), return; end
        labels = project.Labels.labels();
        names = string({labels.Name});
        name = "Merged";
        number = 2;
        while any(strcmpi(name,names))
            name = "Merged "+number;
            number = number+1;
        end
        first = project.Labels.getByID(ids(1));
        id = project.mergeLabels(ids(:),name,Color=first.Color);
        plotScopeRevision = plotScopeRevision+1;
        publish(true,false,true);
        if isvalid(origin), sendEventToHTMLSource(origin,"treeCreated",struct('Kind','label','ID',char(id))); end
    end

    function editTreeRow(data,origin)
    %EDITTREEROW Commit one inline editor through the model's collection APIs.
        kind = string(data.kind);
        if ~ismember(kind,["group","label","channel"]), return; end
        id = string(data.id);
        [members,~] = treeScope(kind,"");
        ids = oops.model.internal.ids(members);
        item = members(ids == id);
        if isempty(item)
            error('oops:app:MissingTreeItem','This item is no longer in the project.');
        end
        value = data.value;
        name = strtrim(string(value.Name));
        color = reshape(double(value.Color),1,3);
        calibrationChanged = false;
        switch kind
            case "group"
                if name == ""
                    error('oops:model:EmptyGroupName','Group name cannot be empty.');
                end
                mustBeFinite(color);
                mustBeInRange(color,0,1);
                assigned = reshape(string(value.CalibrationIDs),[],1);
                calibrationChanged = ~isequal(sort(assigned),sort(item.CalibrationIDs(:)));
                if calibrationChanged
                    owner = ancestor(origin,'figure');
                    progress = uiprogressdlg(owner,Title="OOPS",Message="Updating group calibration…");
                    cleanup = onCleanup(@() oops.app.withDialogFocus(owner,@delete,progress));
                    oops.analysis.Analyzer.assignCalibrations(project,item,assigned,Progress=progress);
                    clear cleanup
                    if ~isempty(project.ActiveGroup) && item == project.ActiveGroup, releaseObjectStack(); end
                end
                item.setProperties(name,color);
            case "label"
                newID = "unlabeled";
                if id ~= "unlabeled", newID = strtrim(string(value.ID)); end
                project.editLabel(id,Name=name,ID=newID, ...
                    Hotkey=lower(strtrim(string(value.Hotkey))),Color=color);
            case "channel"
                project.Channels.edit(id,name,color);
        end
        sendEventToHTMLSource(origin,"treeEdited",struct('Request',data.request,'Error',''));
        plotScopeRevision = plotScopeRevision+1;
        publish(kind ~= "group" || calibrationChanged,kind == "channel" || calibrationChanged, ...
            kind == "label" || calibrationChanged);
    end

    function moveTreeRow(data)
    %MOVETREEROW Insert a group or label before a stable ID using adjacent moves.
        kind = string(data.kind);
        if ~ismember(kind,["group","label","channel"]), return; end
        [members,~] = treeScope(kind,"");
        ids = oops.model.internal.ids(members);
        from = find(ids == string(data.id),1);
        before = string(data.before);
        if isempty(from) || before == string(data.id), return; end
        if before == ""
            target = numel(ids);
        else
            anchor = find(ids == before,1);
            if isempty(anchor), return; end
            target = anchor-double(from < anchor);
        end
        if kind == "label" && (ids(from) == "unlabeled" || target < 2), return; end
        direction = sign(target-from);
        if direction == 0, return; end
        for step = 1:abs(target-from)
            switch kind
                case "group", project.moveGroup(ids(from),direction);
                case "label", project.Labels.move(ids(from),direction);
                case "channel", project.Channels.move(ids(from),direction);
            end
        end
        plotScopeRevision = plotScopeRevision+1;
        channel = kind == "channel";
        publish(channel,channel,false);
    end

    function [members,checked] = treeScope(kind,parent)
    %TREESCOPE Reject stale commands for a tree whose owner has changed.
        members = [];
        checked = strings(0,1);
        switch kind
            case "group"
                members = project.Groups;
                checked = project.SelectedGroupIDs;
            case "label"
                members = project.Labels.labels();
                checked = project.Labels.SelectedLabelIDs;
            case "channel"
                members = project.Channels.Channels;
            case "image"
                group = project.ActiveGroup;
                if ~isempty(group) && group.ID == parent
                    members = group.Images;
                    checked = group.SelectedImageIDs;
                end
            case "object"
                image = project.ActiveImage;
                if ~isempty(image) && image.ID == parent
                    members = image.Objects;
                    checked = image.SelectedObjectIDs;
                end
        end
    end

    function treeCommand(data,dialogOwner)
    %TREECOMMAND Apply collection-scoped selection and confirmed deletions.
        kind = string(data.kind);
        action = string(data.action);
        parent = string(data.parent);
        [members,checked] = treeScope(kind,parent);
        if isempty(members), return; end
        ids = oops.model.internal.ids(members);
        switch action
            case "Select"
                next = ids;
            case "Clear"
                next = strings(0,1);
            case "Invert"
                next = ids(~ismember(ids,checked));
            case {"Delete","DeleteSelected"}
                targets = checked;
                if action == "Delete", targets = string(data.id); end
                if kind == "label", targets(targets == "unlabeled") = []; end
                remove = members(ismember(ids,targets));
                if isempty(remove), return; end
                deleteTreeRows(kind,remove,parent,dialogOwner);
                return;
            otherwise
                return;
        end
        switch kind
            case "group"
                project.setSelectedGroups(next);
                plotScopeRevision = plotScopeRevision+1;
            case "label"
                project.Labels.setSelectedByID(next);
                plotScopeRevision = plotScopeRevision+1;
            case "image"
                project.ActiveGroup.setSelectedImages(next);
            case "object"
                project.ActiveImage.setSelectedObjects(next);
                publishObjectState(false,true);
                return;
        end
        publish(false,false,false);
    end

    function deleteTreeRows(kind,members,parent,dialogOwner)
    %DELETETREEROWS Confirm the project effects before detaching any member.
        owner = project;
        targets = oops.model.internal.ids(members);
        count = numel(members);
        prompt = "Delete " + count + " " + kind;
        if count ~= 1, prompt = prompt + "s"; end
        prompt = prompt + "?";
        switch kind
            case "group"
                imageCount = sum(arrayfun(@(group) numel(group.Images),members));
                if imageCount == 1
                    prompt = prompt + newline + "This also removes one image and its objects.";
                elseif imageCount > 1
                    prompt = prompt + newline + "This also removes " + imageCount + " images and their objects.";
                end
            case "image"
                prompt = prompt + newline + "Their objects will also be removed from the project.";
            case "label"
                prompt = prompt + newline + "Objects using these labels will be reassigned to Unlabeled.";
            case "channel"
                [primary,auxiliary] = oops.app.channelReferenceCounts(project,targets);
                if primary
                    error('oops:app:PrimaryChannelInUse','This channel is assigned as a primary channel and cannot be deleted.');
                end
                if auxiliary
                    prompt = prompt + newline + "This will unlink " + auxiliary + " auxiliary channel assignments.";
                end
        end
        reply = oops.app.withDialogFocus(dialogOwner,@uiconfirm,dialogOwner,prompt,"Delete " + kind, ...
            Options=["Delete","Cancel"],DefaultOption=2,CancelOption=2,Icon="warning");
        if reply ~= "Delete" || isempty(project) || ~isvalid(owner) || project ~= owner, return; end
        % Revalidate after the modal dialog in case queued browser actions ran.
        [current,~] = treeScope(kind,parent);
        currentIDs = oops.model.internal.ids(current);
        if ~all(ismember(targets,currentIDs)), return; end
        members = current(ismember(currentIDs,targets));
        switch kind
            case "group"
                if ismember(project.ActiveGroupID,targets), releaseObjectStack(); end
                for group = reshape(members,1,[])
                    images = group.Images;
                    project.removeGroup(group);
                    delete(images);
                    delete(group);
                end
            case "image"
                if ismember(project.ActiveGroup.ActiveImageID,targets), releaseObjectStack(); end
                project.ActiveGroup.removeImages(members(:));
                delete(members);
            case "label"
                for id = reshape(targets,1,[])
                    project.removeLabel(id);
                end
            case "channel"
                [primary,~] = oops.app.channelReferenceCounts(project,targets);
                if primary, return; end
                for image = reshape(imagesIn("Project"),1,[])
                    image.removeAuxiliaryChannel(targets);
                end
                project.Channels.remove(targets);
            case "object"
                project.ActiveImage.removeObjects(targets);
        end
        reconcile();
        publish(true);
    end

    function changeObjectSelection(action,scope)
        images = imagesIn(scope);
        if action == "Delete"
            [~,count] = countObjects(images);
            if count == 0, return; end
            reply = oops.app.withDialogFocus(fig,@uiconfirm,fig,sprintf('Delete %d selected objects?',count), ...
                "Delete objects",Options=["Delete","Cancel"],DefaultOption=2,CancelOption=2);
            if reply ~= "Delete", return; end
        end
        for image = reshape(images,1,[])
            checked = image.SelectedObjectIDs;
            switch action
                case "Select"
                    image.setSelectedObjects(oops.model.internal.ids(image.Objects));
                case "Clear"
                    image.setSelectedObjects(strings(0,1));
                case "Invert"
                    ids = oops.model.internal.ids(image.Objects);
                    image.setSelectedObjects(ids(~ismember(ids,checked)));
                case "Delete"
                    image.removeObjects(checked);
            end
        end
        if action == "Delete"
            reconcile();
            publish(true);
        else
            publishObjectState(false,true);
        end
    end

    function runAnalysis(stage)
        images = imagesIn("Project");
        selected = arrayfun(@(image) ismember(image.ID,image.Parent.SelectedImageIDs),images);
        if ~any(selected)
            selected = arrayfun(@(image) ismember(image.Parent.ID,project.SelectedGroupIDs),images);
        end
        images = images(selected);
        if isempty(images), images = project.ActiveImage; end
        if isempty(images), return; end
        stages = stage;
        if stage == "All", stages = ["Polarization","ObjectDetection"]; end
        progress = uiprogressdlg(fig,Title="OOPS",Message="Preparing analysis…");
        cleaner = onCleanup(@() oops.app.withDialogFocus(fig,@delete,progress)); %#ok<NASGU>
        oops.analysis.Analyzer.processImages(images,project.Settings,stages, ...
            Progress=progress,SkipCurrentPolarization=stage == "All");
        reconcile();
        publish(true);
    end

    function editSegmentation(edit)
    %EDITSEGMENTATION Apply defaults and adjust only the active image's recipe.
        image = project.ActiveImage;
        id = "";
        if ~isempty(image), id = image.ID; end
        settings = project.Settings.Segmentation;
        if id ~= string(edit.image) || settings.Algorithm ~= string(edit.algorithm), return; end
        name = string(edit.name);
        filters = ["Connectivity","MinimumArea","MaxObjects","BorderWidth"];
        if name == "Algorithm" || ismember(name,filters)
            settings.(name) = edit.value;
            if name == "Algorithm" || isempty(image) || isempty(image.SegmentationParameters)
                publish(false,false,false);
                return;
            end
        elseif isempty(image) || isempty(image.SegmentationParameters) || ...
                image.SegmentationParameters.Algorithm ~= settings.Algorithm || ...
                ~isAdjustableSegmentationParameter(settings.Algorithm,name)
            return;
        end
        oops.analysis.Analyzer.adjustSegmentation(image,name,edit.value,project.Settings);
        reconcile();
        publish(true,false,true);
    end

    function importStacks(command)
    %IMPORTSTACKS Use the HTML review dialog for polarization inputs.
        calibration = command == "importCalibration";
        title = "Select four-angle inputs";
        if calibration, title = "Select calibration stacks"; end
        [files,folder] = oops.app.withDialogFocus(fig,@matlabx.image.io.uigetimagefile,[],char(title), ...
            char(project.Settings.IO.DefaultFolder),MultiSelect="on");
        if isequal(files,0), return; end
        project.Settings.IO.DefaultFolder = string(folder);
        files = fullfile(string(folder),reshape(string(files),[],1));
        [~,names] = fileparts(files);
        progress = uiprogressdlg(fig,Title="OOPS",Message="Opening four-angle stacks…");
        cleaner = onCleanup(@() oops.app.withDialogFocus(fig,@delete,progress));
        inputs = matlabx.image.Image5D.empty(0,1);
        inputNames = strings(0,1);
        for k = 1:numel(files)
            oops.runtime.updateProgress(progress,"Opening " + names(k),(k-1)/numel(files));
            try
                input = oops.io.readInput(files(k));
                if calibration
                    project.addCalibration(input,names(k));
                else
                    inputs(end+1,1) = input; %#ok<AGROW>
                    inputNames(end+1,1) = names(k); %#ok<AGROW>
                end
            catch exception
                oops.Log.EXCEPTION(exception);
            end
        end
        clear cleaner;
        if calibration
            publish(true);
            return;
        end
        if isempty(inputs), return; end
        plan = oops.app.withDialogFocus(fig,@oops.app.primaryChannelImportDialog,fig,inputs,inputNames, ...
            project.Channels,project.Settings.GUIStyle,UseHTML=true);
        if isempty(plan), return; end
        group = project.ActiveGroup;
        if isempty(group), group = project.addGroup("Group " + (numel(project.Groups)+1)); end
        channels = oops.model.ChannelDefinition.empty(0,1);
        for k = 1:numel(plan)
            channels(k,1) = project.Channels.findOrAdd(plan(k).ChannelName,plan(k).ChannelColor);
        end
        progress = uiprogressdlg(fig,Title="OOPS",Message="Preparing imported images…");
        cleaner = onCleanup(@() oops.app.withDialogFocus(fig,@delete,progress)); %#ok<NASGU>
        images = group.addImages(vertcat(plan.Input),string({plan.ImageName})',channels);
        project.setActiveImage(images(1));
        oops.analysis.Analyzer.correctImages(images,Progress=progress);
        publish(true);
    end

    function setBoundaryState(data)
    %SETBOUNDARYSTATE Mirror the viewport's independent active and selected IDs.
        image = project.ActiveImage;
        if isempty(image) || image.ID ~= string(data.image), return; end
        available = oops.model.internal.ids(image.Objects);
        active = string(data.active);
        if isempty(active), active = ""; end
        if active ~= "" && ~ismember(active,available), return; end
        selected = reshape(string(data.selected),[],1);
        selected = selected(ismember(selected,available));
        moved = active ~= image.ActiveObjectID;
        checked = available(ismember(available,selected));
        selectionChanged = ~isequal(image.SelectedObjectIDs,checked);
        if moved, image.setActiveObject(active); end
        if selectionChanged, image.setSelectedObjects(checked); end
        if moved || selectionChanged, publishObjectState(moved,selectionChanged); end
    end

    function cached = cacheMask(cached,id,mask)
    %CACHEMASK Reuse alpha PNG bytes while geometry and mask pixels match.
        if cached.ID == id && isequal(cached.Mask,mask), return; end
        maskToken = maskToken+1;
        png = "";
        if ~isempty(mask), png = matlabx.ui.html.encodeMask(mask); end
        cached = struct('ID',id,'Mask',mask,'Payload', ...
            struct('Key',maskToken,'PNG',png,'Size',[size(mask,2) size(mask,1)]));
    end

    function targets = importTargets()
    %IMPORTTARGETS Resolve checked images in the active group with active fallback.
        targets = imagesIn("Group");
        if ~isempty(targets)
            targets = targets(ismember(oops.model.internal.ids(targets),project.ActiveGroup.SelectedImageIDs));
        end
        if isempty(targets), targets = project.ActiveImage; end
    end

    function importAuxiliary()
        targets = importTargets();
        if isempty(targets), return; end
        [names,folder] = oops.app.withDialogFocus(fig,@matlabx.image.io.uigetimagefile,[], ...
            sprintf('Select %d auxiliary files',numel(targets)), ...
            char(project.Settings.IO.DefaultFolder),MultiSelect="on");
        if isequal(names,0), return; end
        files = fullfile(string(folder),reshape(string(names),[],1));
        if numel(files) ~= numel(targets)
            error('oops:html:AuxiliaryFileCount','Select one auxiliary file per target image.');
        end
        plan = oops.app.withDialogFocus(fig,@oops.app.auxiliaryChannelImportDialog,fig,targets,files, ...
            project.Channels,project.Settings.GUIStyle,UseHTML=true);
        if isempty(plan), return; end
        project.Settings.IO.DefaultFolder = string(folder);
        for k = 1:numel(plan)
            channel = project.Channels.findOrAdd(plan(k).ChannelName,plan(k).ChannelColor);
            plan(k).Image.addAuxiliaryChannel(channel.ID,plan(k).Input,plan(k).ComponentIndex);
        end
        for image = reshape(targets,1,[])
            oops.analysis.Analyzer.measureAuxiliaryObjects(image);
        end
        project.setActiveImage(plan(1).Image);
        publish(true,true,false);
    end

    function importMasks()
        targets = importTargets();
        if isempty(targets), return; end
        [names,folder] = oops.app.withDialogFocus(fig,@uigetfile,{'*.tif;*.tiff;*.png;*.bmp','Mask images'}, ...
            sprintf('Select %d mask files',numel(targets)), ...
            char(project.Settings.IO.DefaultFolder),MultiSelect="on");
        if isequal(names,0), return; end
        names = reshape(string(names),[],1);
        if numel(names) ~= numel(targets)
            error('oops:html:MaskFileCount','Select one mask file per target image.');
        end
        if numel(names) > 1
            fields = cell(1,numel(names));
            for k = 1:numel(names)
                fields{k} = {char("Mask"+k),char(targets(k).Name),'choice',names(k),names};
            end
            pairing = oops.app.withDialogFocus(fig,@matlabx.app.ParamsDialog.prompt,'Match masks to images',fields{:},Owner=fig);
            if isempty(pairing), return; end
            for k = 1:numel(names), names(k) = string(pairing.("Mask"+k)); end
            if numel(unique(names)) ~= numel(names)
                error('oops:html:DuplicateMask','Assign each mask file to one image.');
            end
        end
        masks = cell(size(names));
        sources = cell(size(names));
        for k = 1:numel(names)
            file = fullfile(string(folder),names(k));
            values = oops.io.readMaskPlane(file);
            input = targets(k).Input;
            if ~isequal(size(values),[input.SizeY,input.SizeX])
                error('oops:html:InvalidMask','Mask dimensions must match %s.',targets(k).Name);
            end
            masks{k} = values ~= 0;
            sources{k} = struct('FilePath',file,'Connectivity',4, ...
                'ForegroundRule',"Nonzero",'PixelClass',string(class(values)));
        end
        if any(arrayfun(@(image) ~isempty(image.Objects),targets))
            reply = oops.app.withDialogFocus(fig,@uiconfirm,fig,"Importing masks replaces existing objects and their labels.", ...
                "Replace objects?",Options=["Import","Cancel"],DefaultOption=2,CancelOption=2);
            if reply ~= "Import", return; end
        end
        for k = 1:numel(targets)
            oops.analysis.Analyzer.importMask(targets(k),masks{k},sources{k},project.Settings);
        end
        project.Settings.IO.DefaultFolder = string(folder);
        reconcile();
        publish(true);
    end

    function labelSelected()
        labels = project.Labels.labels();
        names = [labels.Name];
        options = oops.app.withDialogFocus(fig,@matlabx.app.ParamsDialog.prompt,'Label selected objects', ...
            {'Label','Label','choice',names(1),names},Owner=fig);
        if isempty(options), return; end
        label = labels(names == string(options.Label));
        for image = reshape(imagesIn("Project"),1,[])
            image.setObjectLabels(image.SelectedObjectIDs,label);
        end
        publish(true,false,true);
    end

    function exportImages()
        options = oops.app.withDialogFocus(fig,@oops.app.imageExportDialog,fig,project.Settings.GUIStyle);
        if isempty(options), return; end
        folder = oops.app.withDialogFocus(fig,@uigetdir,pwd,'Export images');
        if isequal(folder,0), return; end
        progress = uiprogressdlg(fig,Title="OOPS",Message="Preparing image export…");
        cleaner = onCleanup(@() oops.app.withDialogFocus(fig,@delete,progress)); %#ok<NASGU>
        oops.export.Exporter.exportImages(project,string(folder),options,Progress=progress, ...
            ResolveCollision=@(count) lower(string(oops.app.withDialogFocus(fig,@uiconfirm,fig, ...
            sprintf('%d export destination(s) already exist.',count), ...
            "Existing export files",Options=["Overwrite","Skip","Cancel"], ...
            DefaultOption="Cancel",CancelOption="Cancel",Icon="warning"))));
    end

    function settings = currentSettings()
        settings = appSettings;
        if ~isempty(project), settings = project.Settings; end
    end

    function editTheme(parts)
        settings = currentSettings();
        style = settings.GUIStyle;
        custom = numel(parts) > 1 && parts(2) == "custom";
        if parts(1) == "theme" && ~custom
            preset = themes([themes.ID] == parts(2));
            values = preset.Palette;
        else
            values = oops.app.withDialogFocus(fig,@oops.app.guiStyleDialog,style,@applyTheme,custom);
        end
        if ~isempty(values), style.fromStruct(values); end
        applyTheme(style);
        publish(false);
    end

    function applyTheme(style)
        if isstruct(style)
            draft = oops.config.GUIStyle();
            draft.fromStruct(style);
            cleaner = onCleanup(@() delete(draft)); %#ok<NASGU>
            style = draft;
        end
        theme = oops.config.themes.Preset.sharedTheme(style);
        matlabx.ui.themes.applyWindow(fig,theme);
        send("theme",scalarText(matlabx.ui.html.themeData(theme)));
    end

    function render(request)
        response = emptyFrame(request);
        sourceID = string(request.source);
        crop = startsWith(sourceID,"Crop");
        objectSource = crop || ismember(sourceID,["IntensityFit","MidlineScan"]);
        measurementPlot = ismember(sourceID,["Scatterplot","Swarmplot","PolarHistogram"]);
        sourceRevision = revision;
        if measurementPlot, sourceRevision = measurementRevision; end
        if isempty(project) || request.revision ~= sourceRevision || ~ismember(request.pane,1:numel(frames)) || ...
                (objectSource && request.objectRevision ~= objectRevision)
            send("frame",response);
            return;
        end
        index = request.pane;
        if request.live
            cached = frames(index);
            if isfield(request,'segmentation')
                preview = request.segmentation;
                image = project.ActiveImage;
                if sourceID == "Mask" && cached.Key == sourceID && cached.Token ~= 0 && ...
                        ~isempty(image) && image.ID == string(preview.image) && ...
                        project.Settings.Segmentation.Algorithm == string(preview.algorithm) && ...
                        ~isempty(image.SegmentationParameters) && ...
                        image.SegmentationParameters.Algorithm == string(preview.algorithm)
                    definition = oops.analysis.segment.algorithms(string(preview.algorithm));
                    parameter = definition.ParameterDefinitions;
                    if ~isempty(definition.PreviewFcn) && any([parameter.Adjustable] & [parameter.Name] == string(preview.name))
                        % Preview threshold and filtering without changing committed objects.
                        oops.analysis.Analyzer.ensureSegmentationCache(image);
                        recipe = image.SegmentationParameters.withParameter(string(preview.name),preview.value);
                        candidate = definition.PreviewFcn(image.Results.Segmentation,recipe);
                        mask = oops.analysis.segment.filter(candidate,image.Results.AverageIntensity,recipe);
                        response = cached.Frame;
                        response.Request = request.request;
                        response = oops.app.html.encodeFrame(response,mask,cached.Map,[0 1],true);
                    end
                end
                send("frame",response);
                return;
            end
            limits = reshape(double(request.limits),1,[]);
            if cached.Token ~= 0 && cached.Key == sourceID && ...
                    (~objectSource || cached.ObjectRevision == objectRevision) && ...
                    isequal(cached.Frame.Indices,reshape(double(request.indices),1,[])) && ...
                    numel(limits) == 2 && all(isfinite(limits)) && limits(1) < limits(2)
                domain = string(request.domain);
                channel = string(request.channel);
                response = cached.Frame;
                response.Request = request.request;
                if domain == "Intensity" && ~isempty(cached.CompositePreview) && request.composite
                    preview = cached.CompositePreview;
                    component = find(preview.ChannelIDs == channel,1);
                    if ~isempty(component)
                        preview.Limits{component} = limits;
                        rgb = oops.app.html.channelComposite(preview.Planes,preview.Maps,preview.Limits);
                        response = oops.app.html.encodeFrame(response,rgb,[],[],false);
                    end
                elseif cached.Frame.DisplayDomain == domain && cached.Frame.DisplayChannel == channel && ~isempty(cached.Map)
                    response = oops.app.html.encodeFrame(response,cached.Pixels,cached.Map,limits,true);
                elseif ismember(sourceID,["IntensityWeightedOrder","IntensityWeightedAzimuth","AzimuthOrderIntensityHSV"])
                    image = project.ActiveImage;
                    argumentsForLimits = {};
                    if domain == "Intensity" && channel == image.PrimaryChannelID
                        argumentsForLimits = {'IntensityLimits',limits};
                    elseif domain == "Order" && sourceID ~= "IntensityWeightedAzimuth"
                        argumentsForLimits = {'OrderLimits',limits};
                    end
                    if ~isempty(argumentsForLimits)
                        rgb = oops.render.derivedVisualization(image,sourceID,project.Settings, ...
                            argumentsForLimits{:},MaxSide=512);
                        response = oops.app.html.encodeFrame(response,rgb,[],[],false);
                    end
                end
            end
        elseif measurementPlot || ismember(sourceID,["IntensityFit","MidlineScan"])
            corrected = [];
            if sourceID == "IntensityFit" && ~isempty(project.ActiveObject)
                corrected = objectStack();
            end
            response.Plot = scalarText(oops.app.html.plotSpec(project,sourceID,corrected));
            response.PlotKey = string(sourceRevision);
            if isfield(request,'plotRevision'), response.PlotKey = response.PlotKey + ":" + request.plotRevision; end
            if objectSource, response.PlotKey = response.PlotKey + ":" + objectRevision; end
        else
            bundle = [];
            if crop && ~isempty(project.ActiveObject), bundle = prepareCrop(); end
            [response,pixels,map,compositePreview] = oops.app.html.imageFrame(project,sourceID,request,response,bundle,@readAuxiliaryPlane);
            if ~isempty(pixels)
                token = token+1;
                response.Token = token;
                cachedFrame = response;
                cachedFrame.PNG = "";
                frames(index) = struct('Token',token,'Pixels',pixels,'Map',map, ...
                    'Key',sourceID,'ObjectRevision',objectRevision,'Frame',cachedFrame, ...
                    'CompositePreview',compositePreview);
            end
        end
        send("frame",response);
    end

    function pixels = readAuxiliaryPlane(assignment)
    %READAUXILIARYPLANE Retain only assignments used by the visible Channels view.
        if ~showingChannels
            pixels = assignment.getPlane();
            return;
        end
        id = project.ActiveImage.ID;
        if auxiliaryImageID ~= id
            auxiliaryPlanes = auxiliaryPlanes([]);
            auxiliaryImageID = id;
        end
        index = find(arrayfun(@(entry) isvalid(entry.Assignment) && entry.Assignment == assignment,auxiliaryPlanes),1);
        if isempty(index)
            pixels = assignment.getPlane();
            auxiliaryPlanes(end+1) = struct('Assignment',assignment,'Pixels',pixels);
        else
            pixels = auxiliaryPlanes(index).Pixels;
        end
    end

    function bundle = prepareCrop()
    %PREPARECROP Share one aligned crop bundle across the displayed quadrants.
        object = project.ActiveObject;
        display = project.Settings.ObjectDisplay;
        layerKey = string(geometryRevision) + ":" + object.ID + ":" + display.CropMargin + ":" + string(display.SquareCrop);
        key = string(revision) + ":" + layerKey;
        if isempty(cropBundle) || cropBundle.Key ~= key
            [sources,info,mask,geometry] = oops.render.objectSources( ...
                object,project.Settings,Corrected=objectStack());
            cropBundle = struct('Key',key,'Sources',{sources},'Info',info,'Geometry',geometry);
            oops.Log.DEBUG("Built object viewer crops for " + object.Name + ".");
            if isempty(cropLayers) || cropLayers.Key ~= layerKey
                cropMask = cacheMask(cropMask,layerKey,mask);
                midline = "";
                if oops.analysis.hasUsableMidline(object.Midline)
                    points = object.Midline-0.5;
                    midline = string(sprintf('M%.5g %.5g%s',points(1,:),sprintf('L%.5g %.5g',points(2:end,:).')));
                end
                cropLayers = struct('Key',layerKey,'ImageID',object.Parent.ID,'ObjectID',object.ID, ...
                    'GeometryRevision',geometryRevision,'ObjectRevision',objectRevision, ...
                    'Mask',cropMask.Payload,'MidlinePath',midline);
                send("cropLayers",scalarText(cropLayers));
            end
        end
        bundle = cropBundle;
    end

    function corrected = objectStack()
        image = project.ActiveImage;
        ids = image.Parent.CalibrationIDs;
        cache = project.CacheManager;
        corrected = oops.analysis.Analyzer.correctedStack(image);
        if showingObjectViews && ~cache.isCorrectedPinned(image.ID,ids)
            cache.pinCorrected(image.ID,ids,corrected);
            pinnedImage = image.ID;
            pinnedCalibration = ids;
        end
    end

    function releaseObjectStack()
        if pinnedImage ~= "" && ~isempty(project) && ...
                project.CacheManager.isCorrectedPinned(pinnedImage,pinnedCalibration)
            project.CacheManager.releasePinnedCorrected();
        end
        pinnedImage = "";
        pinnedCalibration = strings(0,1);
    end

    function replyPixel(request)
        if ~ismember(request.pane,1:numel(frames)), return; end
        frame = frames(request.pane);
        x = request.x;
        y = request.y;
        if frame.Token ~= request.token || isempty(frame.Pixels) || ...
                x ~= fix(x) || y ~= fix(y) || x < 1 || y < 1 || ...
                x > size(frame.Pixels,2) || y > size(frame.Pixels,1)
            return;
        end
        value = join(compose("%.6g",reshape(double(frame.Pixels(y,x,:)),[],1)),", ");
        send("pixel",struct('Pane',request.pane,'Token',request.token,'X',x,'Y',y,'Value',value));
    end

    function requestOrientationField(data)
    %REQUESTORIENTATIONFIELD Build only the field requested by an enabled viewport.
        image = project.ActiveImage;
        if isempty(image) || image.ID ~= string(data.image) || ...
                data.geometry ~= geometryRevision || data.style ~= orientationRevision, return; end
        if string(data.object) ~= ""
            object = project.ActiveObject;
            if isempty(object) || object.ID ~= string(data.object), return; end
            indices = object.PixelIdxList;
        elseif project.Settings.AzimuthDisplay.ObjectMask
            indices = find(image.Mask);
        else
            indices = true;
        end
        paths = oops.app.html.orientationPath(image,indices,project.Settings);
        style = project.Settings.AzimuthDisplay;
        send("orientationField",scalarText(struct('Key',string(data.key),'Paths',{paths}, ...
            'Width',style.LineWidth,'Alpha',style.LineAlpha)));
    end

    function editWorkspaceSetting(data)
    %EDITWORKSPACESETTING Apply a project setting through its existing setter.
        domain = string(data.domain);
        property = string(data.property);
        editable = workspaceSettings(project.Settings);
        if ~isfield(editable,domain) || ~isfield(editable.(domain),property), return; end
        options = project.Settings.(domain);
        try
            if isstring(options.(property))
                options.(property) = string(data.value);
            else
                options.(property) = data.value;
            end
        catch exception
            send("status",string(exception.message));
            send("plotSetting",scalarText(struct('Domain',domain,'Settings',options.toStruct(),'Rejected',true)));
            return;
        end
        if domain == "AzimuthDisplay"
            orientationRevision = orientationRevision+1;
            publish(false,false,false);
        elseif domain == "ObjectSelection"
            publish(false,false,false);
        else
            send("plotSetting",scalarText(struct('Domain',domain,'Settings',options.toStruct())));
        end
    end

    function labelHotkey(data)
    %LABELHOTKEY Apply the registered label to checked objects in the active image.
        image = project.ActiveImage;
        if isempty(image) || string(data.image) ~= image.ID, return; end
        label = project.Labels.getByHotkey(string(data.key));
        if isempty(label), return; end
        project.Labels.setActiveByID(label.ID);
        if isempty(image.SelectedObjectIDs)
            plotScopeRevision = plotScopeRevision+1;
            publish(false,false,false);
        else
            image.setObjectLabels(image.SelectedObjectIDs,label.ID);
            plotScopeRevision = plotScopeRevision+1;
            publish(true,false,true);
        end
    end

    function activatePlottedObject(id)
    %ACTIVATEPLOTTEDOBJECT Follow the stable object ID across image and group scope.
        for image = reshape(imagesIn("Project"),1,[])
            if ~ismember(id,oops.model.internal.ids(image.Objects)), continue; end
            if image == project.ActiveImage
                if image.ActiveObjectID ~= id
                    image.setActiveObject(id);
                    publishObjectState(true,false);
                end
            else
                project.setActiveImage(image);
                image.setActiveObject(id);
                % Navigation from a measurement plot must leave its data and zoom in place.
                publish(true,true,false,false);
            end
            return;
        end
    end

    function configurePlot(sourceID)
        switch sourceID
            case "IntensityFit"
                kind = "Fit";
                settings = project.Settings.ObjectIntensityProfile;
            case "MidlineScan"
                kind = "Scan";
                settings = project.Settings.ObjectMidlineScan;
            otherwise
                return;
        end
        draft = settings.toStruct();
        values = oops.app.withDialogFocus(fig,@oops.app.objectPlotDialog,kind,draft,project.Settings.GUIStyle);
        if ~isempty(values)
            settings.fromStruct(values);
            publish(true,false,false);
        end
    end

    function inspectImage(section)
        image = project.ActiveImage;
        if isempty(image), return; end
        showInspector(image.Name + " — Image details",image.infoStruct(),image.Input.Metadata,string(section));
    end

    function showInspector(title,properties,metadata,section)
    %SHOWINSPECTOR Reuse the viewer demo's expandable property tree in a separate window.
        if isempty(inspector) || ~isvalid(inspector)
            inspector = uifigure(Name="Image details",Position=[100 100 560 620]);
            inspector.CloseRequestFcn = @(src,~) oops.app.withDialogFocus(fig,@delete,src);
            matlabx.ui.themes.applyWindow(inspector,theme);
            oops.app.centerDialog(inspector);
            grid = uigridlayout(inspector,[1 1],Padding=0);
            markup = "<html><head></head><body class='inspector-document image-inspector'>" + ...
                "<details id='image-properties'><summary>Properties</summary><div id='image-properties-tree'></div></details>" + ...
                "<details id='image-metadata'><summary>Metadata</summary><div id='image-metadata-tree'></div></details></body></html>";
            script = "function setup(c) {const draw = () => {if(c.Data?.Section) renderImageInspectorSections(c.Data);};" + ...
                "c.addEventListener('DataChanged',draw); draw();}";
            inspectorView = uihtml(grid,HTMLSource=matlabx.ui.html.document(markup,Theme=theme,Scripts=script));
        end
        inspector.Name = title;
        inspectorView.Data = struct('Properties',{oops.app.html.inspectorNodes(properties)}, ...
            'Metadata',{oops.app.html.inspectorNodes(metadata)},'Section',section);
        focus(inspector);
    end

    function openProject()
        [file,path] = oops.app.withDialogFocus(fig,@uigetfile,'*.oops.mat','Open OOPS project');
        if isequal(file,0) || ~confirmClose(), return; end
        next = oops.io.project.load(fullfile(path,file));
        replaceProject(next);
    end

    function replaceProject(next)
        releaseObjectStack();
        auxiliaryPlanes = auxiliaryPlanes([]);
        auxiliaryImageID = "";
        imageLayers = [];
        cropLayers = [];
        cropBundle = [];
        if ~isempty(inspector) && isvalid(inspector), delete(inspector); end
        if ownsProject, delete(project); end
        project = next;
        ownsProject = true;
        imageMask = emptyMask();
        cropMask = emptyMask();
        reconcile();
        settings = currentSettings();
        applyTheme(settings.GUIStyle);
        publish(true);
    end

    function saved = saveProject(forcePicker)
        saved = false;
        if ~browser.Data.CanSave, return; end
        if forcePicker || project.SourcePath == ""
            [file,path] = oops.app.withDialogFocus(fig,@uiputfile,'*.oops.mat','Save OOPS project',project.Name+".oops.mat");
            if isequal(file,0), return; end
            target = string(fullfile(path,file));
        else
            target = project.SourcePath;
        end
        oops.io.project.save(project,target);
        saved = true;
        publish(false);
    end

    function accepted = confirmClose()
        accepted = true;
        if ~isempty(project) && project.HasUnsavedChanges && browser.Data.CanSave
            reply = oops.app.withDialogFocus(fig,@uiconfirm,fig,"Save changes to this project?","OOPS", ...
                Options=["Save","Discard","Cancel"],DefaultOption=1,CancelOption=3);
            accepted = reply == "Discard" || (reply == "Save" && saveProject(false));
        end
    end

    function closeWindow(~,~)
        if confirmClose(), delete(fig); end
    end

    function saveSVG(svg)
        [file,path] = oops.app.withDialogFocus(fig,@uiputfile,'*.svg','Export plot',"OOPS plot.svg");
        if isequal(file,0), return; end
        writelines(string(svg),fullfile(path,file),Encoding="UTF-8");
        send("status","SVG exported.");
    end

    function appendLog(~,event)
        if ready && isvalid(browser), send("logEntry",matlabx.ui.html.logRecord(event.Entry)); end
    end

    function send(name,data)
        if isvalid(browser), sendEventToHTMLSource(browser,name,data); end
    end

    function release(~,~)
        releaseObjectStack();
        delete(subscription);
        delete(appSettings);
        if ~isempty(inspector) && isvalid(inspector), delete(inspector); end
        if ownsProject && ~isempty(project) && isvalid(project), delete(project); end
    end
end


function value = scalarText(value)
%SCALARTEXT Preserve scalar strings in nested uihtml event data.
    if isstring(value) && isscalar(value)
        value = char(value);
    elseif isstruct(value) && isscalar(value)
        for name = string(fieldnames(value)).'
            value.(name) = scalarText(value.(name));
        end
    elseif iscell(value)
        value = cellfun(@scalarText,value,'UniformOutput',false);
    end
end

function data = emptyFrame(request)
    data = struct('Pane',request.pane,'Request',request.request,'Message',"",'Title',"", ...
        'PNG',"",'Counts',[1 1 1],'Indices',[1 1 1],'Token',0, ...
        'SourceSize',[],'Origin',[0 0],'LinkKey',"",'Plot',[],'PlotKey',"");
end

function out = items(values)
    out = arrayfun(@(value) struct('ID',value.ID,'Name',value.Name),values);
end

function out = collectionItems(values,showHotkeys)
%COLLECTIONITEMS Represent registry colors and optional label shortcuts in the tree.
    out = items(values);
    for k = 1:numel(values)
        out(k).Color = string(sprintf('#%02X%02X%02X',round(255*values(k).Color)));
        if showHotkeys
            out(k).Hotkey = values(k).Hotkey;
        end
    end
end

function data = workspaceSettings(settings)
%WORKSPACESETTINGS Serialize only settings owned by the appearance rails.
    domains = ["ScatterPlot","SwarmPlot","PolarHistogram","ObjectIntensityProfile","ObjectMidlineScan"];
    data = struct();
    for domain = [domains,domains+"Axes","AzimuthDisplay"]
        data.(domain) = settings.(domain).toStruct();
    end
    % The HTML overlay exposes shared base, selection, and hover styles.
    boundary = settings.ObjectSelection.toStruct();
    data.ObjectSelection = rmfield(boundary,{'ActiveColorMode', ...
        'ActiveColor','ActiveLineWidth','ShowActiveWhenSelected'});
end

function ids = toggleID(ids,id)
    if ismember(id,ids)
        ids(ids == id) = [];
    else
        ids(end+1,1) = id;
    end
end

function out = presets()
    definitions = oops.app.viewPresets();
    out = repmat(struct('Name',"",'Layout',"side-by-side",'Sources',[]),size(definitions));
    for k = 1:numel(definitions)
        out(k).Name = definitions(k).Name;
        out(k).Sources = [definitions(k).Left.Source,definitions(k).Right.Source];
        if out(k).Name == "Objects"
            out(k).Layout = "left-stacked-right-grid";
            out(k).Sources = ["MidlineScan","IntensityFit","CropCorrected", ...
                "CropOrder","CropMask","CropAzimuth"];
        end
    end
end

function out = sources()
    ids = ["Input","Calibration","Corrected","AverageIntensity","Mask","Order","Azimuth", ...
        "Channels","IntensityWeightedOrder","IntensityWeightedAzimuth","AzimuthOrderIntensityHSV", ...
        "IntensityFit","MidlineScan","Scatterplot","Swarmplot","PolarHistogram", ...
        "CropCorrected","CropOrder","CropMask","CropAzimuth"];
    labels = ["Input","Calibration","Corrected","Average intensity","Mask","Order","Azimuth", ...
        "Channels","Intensity-weighted order","Intensity-weighted azimuth","Azimuth-order-intensity HSV", ...
        "Intensity fit","Midline scan","Scatterplot","Swarmplot","Polar histogram", ...
        "Object corrected","Object order","Object mask","Object azimuth"];
    out = arrayfun(@(k) struct('ID',ids(k),'Label',labels(k)),1:numel(ids));
end

function [total,checked] = countObjects(images)
    total = sum(arrayfun(@(image) numel(image.Objects),images));
    checked = sum(arrayfun(@(image) numel(image.SelectedObjectIDs),images));
end

function channels = displayChannels(project,image)
%DISPLAYCHANNELS List project primary definitions and auxiliaries on the active image.
    channels = project.Channels.Channels;
    auxiliaryIDs = strings(0,1);
    if ~isempty(image), auxiliaryIDs = reshape(string({image.AuxiliaryChannels.ChannelID}),[],1); end
    ids = reshape(oops.model.internal.ids(channels),[],1);
    primary = reshape([channels.IsPrimary],[],1);
    channels = channels(primary | ismember(ids,auxiliaryIDs));
end

function plane = emptyPlane()
    plane = struct('Token',0,'Pixels',[],'Map',[],'Key',"",'ObjectRevision',0,'Frame',[],'CompositePreview',[]);
end

function value = emptyMask()
    value = struct('ID',"",'Mask',[],'Payload',[]);
end

function data = segmentationSnapshot(settings,image)
%SEGMENTATIONSNAPSHOT Describe the selected algorithm and the active recipe.
    definitions = oops.analysis.segment.algorithms();
    data = settings.toStruct();
    data.Algorithms = arrayfun(@(definition) struct('ID',definition.ID,'Name',definition.Label),definitions);
    data.Parameters = [];
    data.Status = "";
    data.Ready = false;
    definition = definitions([definitions.ID] == settings.Algorithm);
    adjustable = definition.ParameterDefinitions;
    adjustable = adjustable([adjustable.Adjustable]);
    if isempty(adjustable), return; end
    data.Parameters = arrayfun(@(parameter) struct('Name',parameter.Name,'Label',parameter.Label, ...
        'Limits',parameter.Limits,'Value',mean(parameter.Limits)),adjustable);
    data.Status = "Run segmentation to adjust parameters.";
    if isempty(image) || isempty(image.SegmentationParameters), return; end
    recipe = image.SegmentationParameters;
    if recipe.Algorithm ~= settings.Algorithm, return; end
    data.Ready = true;
    data.Mode = lower(recipe.Mode);
    for k = 1:numel(adjustable)
        data.Parameters(k).Value = recipe.Values.(adjustable(k).Name);
    end
    retained = numel(image.Objects);
    diagnostics = image.MaskProvenance.Diagnostics;
    if isfield(diagnostics,'CandidateCount')
        data.Status = sprintf('%s: %d of %d objects retained',recipe.Mode,retained,diagnostics.CandidateCount);
    else
        data.Status = sprintf('%s: %d objects retained',recipe.Mode,retained);
    end
end

function yes = isAdjustableSegmentationParameter(algorithm,name)
%ISADJUSTABLESEGMENTATIONPARAMETER Validate a recipe edit against its catalog.
    definition = oops.analysis.segment.algorithms(algorithm);
    parameters = definition.ParameterDefinitions;
    yes = name == "Automatic" || any([parameters.Adjustable] & [parameters.Name] == name);
end
