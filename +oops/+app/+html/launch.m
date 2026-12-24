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
    recentLimit = 10;
    recentProjects = string(oops.Preferences.get("RecentProjects",strings(0,1)));
    recentProjects = recentProjects(:);
    recentProjects = recentProjects(strlength(recentProjects) > 0);
    recentProjects = recentProjects(1:min(end,recentLimit));
    project = options.Project;
    ownsProject = isempty(project);
    if options.File ~= ""
        if ~isempty(project)
            error('oops:html:ConflictingProject','Supply a project or a project file.');
        end
        project = oops.io.project.load(options.File);
        rememberProject(project.SourcePath);
    end

    appSettings = oops.config.Settings.load();
    revision = 0;
    displayRevision = 0;
    objectRevision = 0;
    geometryRevision = 0;
    boundaryRevision = 0;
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
    lastRender = [];
    displayReads = struct();
    sourceCatalog = sources();
    presetCatalog = presets();
    logger = oops.Log.get();
    ready = false;
    projectListeners = event.listener.empty();
    membership = [];
    dialogHandler = [];
    dialogID = 0;
    settings = currentSettings();
    theme = settings.Theme.resolve();
    assetFolder = fileparts(mfilename('fullpath'));
    definitions = oops.app.viewPresets();
    themes = matlabx.ui.themes.Registry.catalog();
    themeItems = arrayfun(@(item) struct('ID',item.ID,'Name',item.Name),themes);
    luts = struct('Name',{},'Category',{});
    for category = reshape(string(matlabx.colors.maps.Registry.categories()),1,[])
        for name = reshape(matlabx.colors.maps.Registry.names(category),1,[])
            luts(end+1) = struct('Name',name,'Category',category); %#ok<AGROW>
        end
    end
    colors = matlabx.image.componentColorNames();
    catalog = struct('Presets',{cellstr([definitions.Name])},'Themes',themeItems, ...
        'LUTs',luts,'Colors',{cellstr(colors)},'RecentProjectLimit',recentLimit);
    commonScript = "const workspaceCatalog = " + string(jsonencode(catalog)) + ";" + newline + ...
        string(fileread(fullfile(assetFolder,'popovers.js'))) + newline + ...
        string(fileread(fullfile(assetFolder,'treeActions.js'))) + newline + ...
        string(fileread(fullfile(assetFolder,'collectionTree.js'))) + newline;
    styles = string(fileread(fullfile(assetFolder,'workspace.css'))) + newline + ...
        string(fileread(fullfile(assetFolder,'channelImport.css')));
    script = commonScript;
    for asset = ["displayPanel","settingsPanel","segmentationPanel","collectionManager","channelImport","menuDialogs","workspaceDialogs","workspace"]
        script = script + newline + string(fileread(fullfile(assetFolder,asset+".js")));
    end
    markup = string(fileread(fullfile(assetFolder,'workspace.html')));
    importTemplate = string(fileread(fullfile(assetFolder,'channelImport.html')));
    markup = replace(markup,"</body>",importTemplate+newline+"</body>");
    source = matlabx.ui.html.document(markup,Styles=styles,Scripts=script,IncludePlotly=true,Theme=theme);

    fig = uifigure(Name="OOPS Workspace",Position=[100 100 1450 850],Visible="off");
    try
        matlabx.ui.themes.applyWindow(fig,theme);
        grid = uigridlayout(fig,[1 1],Padding=0,RowHeight={'1x'},ColumnWidth={'1x'});
        browser = uihtml(grid,HTMLSource=source,HTMLEventReceivedFcn=@onEvent);
        subscription = addlistener(logger,'EntryAdded',@appendLog);
        fig.DeleteFcn = @release;
        fig.CloseRequestFcn = @closeWindow;
        watchProjectState();
        reconcile();
        publish(true);
        oops.app.centerDialog(fig);
        fig.Visible = options.Visible;
        if fig.Visible == "on", fig.WindowState = "maximized"; end
    catch exception
        delete(fig);
        if ownsProject && ~isempty(project) && isvalid(project), delete(project); end
        rethrow(exception);
    end

    function onEvent(origin,event)
    %ONEVENT Dispatch browser actions to the existing OOPS model and workflows.
        data = event.HTMLEventData;
        name = string(event.HTMLEventName);
        if isempty(project) && ~ismember(name,["ready","command","render","workspaceDialog"]), return; end
        try
            if name == "workspaceDialog"
                if ~isempty(dialogHandler) && data.ID == dialogID
                    dialogHandler(string(data.Event),data.Payload);
                end
                return;
            end
            if ~isempty(dialogHandler) && name == "command", return; end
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
                    treeCommand(data);
                case "segmentationEdit"
                    editSegmentation(data);
                case "render"
                    render(data);
                case "compositePrefetch"
                    prefetchComposite(data);
                case "pixel"
                    replyPixel(data);
                case "inspect"
                    inspectImage(data.action);
                case "inspectImage"
                    image = oops.model.internal.resolve(imagesIn("Project"),string(data));
                    if ~isempty(image)
                        info = image.infoStruct();
                        info.Metadata = image.Input.AllMetadata;
                        showInspector(image.Name+" — Info",info,struct(),"properties");
                    end
                case "summaries"
                    sendSummaries(string(data));
                case "labelObjects"
                    labelObjects(data);
                case "palette"
                    editPalette(data);
                case "swarmSummary"
                    showSwarmSummary(data);
                case "displayEditor"
                    domain = string(data.domain);
                    action = string(data.action);
                    readKey = string(jsonencode({data.image,data.channel,revision,displayRevision}));
                    if action == "read" && isfield(displayReads,domain) && displayReads.(domain).Key == readKey
                        result = displayReads.(domain).Result;
                    else
                        result = oops.app.html.displayEditor(project,data,@readAuxiliaryPlane);
                        if action == "read" && ~isempty(result)
                            displayReads.(domain) = struct('Key',readKey,'Result',result);
                        elseif ~ismember(action,["readAdjustment","adjustmentLUT"]) && isfield(displayReads,domain)
                            displayReads = rmfield(displayReads,domain);
                        end
                    end
                    if ~isempty(result)
                        result.Request = data.request;
                        result.Domain = string(data.domain);
                        if ismember(action,["limits","scale","mode","color","lut","adjust"])
                            lastRender = [];
                            cropBundle = [];
                            result.LimitsChanged = true;
                            result.ImageID = string(data.image);
                            result.ChannelID = string(data.channel);
                            result.ModeChanged = action == "mode" || (action == "adjust" && isfield(data.value,'Mode'));
                            result.AppearanceChanged = result.ModeChanged || ismember(action,["color","lut"]) || ...
                                (action == "adjust" && (isfield(data.value,'Color') || isfield(data.value,'LUT')));
                            if result.Available && ~result.AppearanceChanged
                                updateCompositeLimits(result);
                            end
                        end
                        send("displayEditor",scalarText(result));
                        if result.Domain == "Intensity" && ...
                                (action == "color" || (action == "adjust" && isfield(data.value,'Color')))
                            channel = project.Channels.findByID(string(data.channel));
                            if ~isempty(channel), send("channelAppearance",scalarText(collectionItems(channel,false))); end
                        end
                        if result.Domain == "Azimuth" && isfield(result,'AppearanceChanged') && result.AppearanceChanged
                            orientationRevision = orientationRevision+1;
                            send("orientationRevision",orientationRevision);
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
                case "boundaryGeometry"
                    requestBoundaryGeometry(data);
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
                case "workspaceError"
                    oops.Log.WARN(string(data));
                case "graphicOutput"
                    filename = oops.app.withDialogFocus(fig,@matlabx.ui.html.outputGraphic,data,Owner=fig);
                    if string(data.action) == "copy"
                        oops.Log.INFO("Graphic copied.");
                    elseif filename ~= ""
                        oops.Log.INFO("Exported " + filename);
                    end
                case "deleteViewportObjects"
                    [objects,~] = treeScope("object",string(data.image));
                    if ~isempty(objects)
                        selected = objects(ismember(oops.model.internal.ids(objects),string(data.ids)));
                        if ~isempty(selected), deleteTreeRows("object",selected,string(data.image)); end
                    end
            end
        catch exception
            oops.Log.EXCEPTION(exception);
            if string(event.HTMLEventName) == "render"
                response = emptyFrame(data);
                response.Message = string(exception.message);
                send("frame",response);
            elseif name == "segmentationEdit"
                publish(true,false,true);
            elseif name == "treeEdit"
                sendEventToHTMLSource(origin,"treeEdited",struct('Request',data.request,'Error',exception.message));
            elseif isvalid(origin) && origin ~= browser
                sendEventToHTMLSource(origin,"status",string(exception.message));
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
            lastRender = [];
        end
        hasProject = ~isempty(project);
        settings = currentSettings();
        data = struct('Name',"No project",'HasProject',hasProject,'CanSave',false, ...
            'Revision',revision,'Presets',presetCatalog, ...
            'RecentProjects',{cellstr(recentProjects)}, ...
            'Themes',themeItems,'ThemeID',settings.Theme.ThemeID, ...
            'ThemeCustom',~isempty(fieldnames(settings.Theme.Overrides)), ...
            'SourcePath',"",'Dirty',false,'Version',oops.Info.Version,'ImageCount',0,'HasImages',false,'ProjectObjectCount',0,'ProjectCheckedCount',0,'GroupObjectCount',0,'GroupCheckedCount',0, ...
            'DisplayChannels',[],'AuxiliaryChannelIDs',strings(1,0), ...
            'DisplayRevision',displayRevision,'PrimaryChannelID',"", ...
            'Sources',sourceCatalog,'Groups',[],'GroupID',"", ...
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
        counts = membershipCounts();
        data.Name = project.Name;
        updateDirtyTitle();
        data.SourcePath = project.SourcePath;
        data.Dirty = project.HasUnsavedChanges;
        data.ImageCount = counts.ImageCount;
        data.HasImages = counts.ImageCount > 0;
        data.CanSave = counts.CanSave;
        data.ProjectObjectCount = sum(counts.Objects);
        data.ProjectCheckedCount = sum(counts.Checked);
        activeGroup = counts.GroupIDs == project.ActiveGroupID;
        data.GroupObjectCount = sum(counts.Objects(activeGroup));
        data.GroupCheckedCount = sum(counts.Checked(activeGroup));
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
                objects = oops.app.html.imageLayers(image,false);
                imageMask = cacheMask(imageMask,image.ID,image.Mask);
                geometryRevision = geometryRevision+1;
                layerPatch = struct('ImageID',image.ID,'Revision',geometryRevision,'HasRings',false);
                if ~sameImage
                    imageLayers = struct('ImageID',image.ID);
                end
                if ~sameImage || ~isequal(imageLayers.Objects,objects)
                    imageLayers.Objects = objects;
                    boundaryRevision = boundaryRevision+1;
                    imageLayers.BoundaryRevision = boundaryRevision;
                    layerPatch.Objects = objects;
                    layerPatch.BoundaryRevision = boundaryRevision;
                end
                if ~sameImage || imageLayers.Mask.Key ~= imageMask.Payload.Key
                    imageLayers.Mask = imageMask.Payload;
                    layerPatch.Mask = imageLayers.Mask;
                end
                imageLayers.HasRings = false;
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
        publish(changed,changed,false,false);
    end

    function requestBoundaryGeometry(data)
        if isempty(imageLayers) || imageLayers.HasRings || ...
                imageLayers.ImageID ~= string(data.image) || geometryRevision ~= data.revision
            return;
        end
        imageLayers.Objects = oops.app.html.imageLayers(project.ActiveImage);
        imageLayers.HasRings = true;
        boundaryRevision = boundaryRevision+1;
        imageLayers.BoundaryRevision = boundaryRevision;
        send("imageLayers",scalarText(struct('ImageID',imageLayers.ImageID, ...
            'Revision',geometryRevision,'HasRings',true, ...
            'BoundaryRevision',boundaryRevision,'Objects',imageLayers.Objects)));
    end

    function publishLabels()
        if ~isempty(imageLayers) && ~isempty(project.ActiveImage) && ...
                imageLayers.ImageID == project.ActiveImage.ID
            objects = project.ActiveImage.Objects;
            records = imageLayers.Objects;
            changes = {};
            for k = 1:numel(objects)
                label = objects(k).Label;
                color = "";
                if ~isempty(label), color = string(sprintf('#%02X%02X%02X',round(255*label.Color))); end
                if records(k).LabelColor == color, continue; end
                records(k).LabelColor = color;
                changes{end+1} = struct('ID',objects(k).ID,'Color',color); %#ok<AGROW>
            end
            if ~isempty(changes)
                imageLayers.Objects = records;
                boundaryRevision = boundaryRevision+1;
                imageLayers.BoundaryRevision = boundaryRevision;
                send("boundaryColors",scalarText(struct('ImageID',imageLayers.ImageID, ...
                    'Revision',geometryRevision,'BoundaryRevision',boundaryRevision,'Changes',{changes})));
            end
        end
        lastRender = [];
        publish(false,false,false,true);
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
            counts = membershipCounts();
            data.ProjectCheckedCount = sum(counts.Checked);
            data.GroupCheckedCount = sum(counts.Checked(counts.GroupIDs == project.ActiveGroupID));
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
        if isempty(project) && ~ismember(parts(1),["new","open","recent","theme","styles","saveDefaults","loadDefaults"])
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
            case "recent"
                openRecentProject(str2double(parts(2)));
            case {"groups","labels","channels"}
                kind = upper(extractBefore(id,2))+extractAfter(id,1);
                if oops.app.manageProjectCollection(project,fig,kind, ...
                        Dialog=@showCollectionDraft,Confirm=@confirmCollectionDraft)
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
            case {"selectProperty","labelProperty","deleteProperty"}
                applyPropertyFilters(parts(1));
            case "cluster"
                clusterObjects();
            case "summary"
                [progress,cleaner] = browserProgress("Exporting summary tables"); %#ok<NASGU>
                oops.export.Exporter.exportSummaryTables(project,Owner=fig,Progress=progress);
            case "images"
                exportImages();
            case "run"
                runAnalysis(parts(2));
            case "objects"
                changeObjectSelection(parts(2),parts(3));
            case "fit"
                configurePlot("IntensityFit",true);
            case "scan"
                configurePlot("MidlineScan",true);
            case "gallery"
                openObjectGallery();
            case "montage"
                objectImageView("Montage");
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
                applyTheme(destination.Theme.resolve());
                publish(true);
            case "runtime"
                status = oops.runtime.cacheStatus(project);
                status.Summary.AuxiliaryPlaneMiB = sum(arrayfun(@(entry) ...
                    oops.runtime.CacheManager.valueBytes(entry.Pixels),auxiliaryPlanes))/(1024^2);
                runBrowserDialog("runtime","Runtime status",struct( ...
                    'Summary',status.Summary,'Cache',status.Cache,'Images',tablePayload(status.Images), ...
                    'Calibrations',tablePayload(status.Calibrations)),@(~,~) uiresume(fig));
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

    function runBrowserDialog(kind,title,payload,handler)
    %RUNBROWSERDIALOG Wait for one scoped modal in the existing browser.
        dialogID = dialogID+1;
        id = dialogID;
        dialogHandler = handler;
        cleanup = onCleanup(@closeDialog);
        send("openWorkspaceDialog",scalarText(struct('ID',id,'Kind',kind,'Title',title,'Payload',payload)));
        uiwait(fig);
        clear cleanup

        function closeDialog()
            dialogHandler = [];
            send("closeWorkspaceDialog",id);
        end
    end

    function [sink,cleanup] = browserProgress(title)
    %BROWSERPROGRESS Open the progress modal on the first actual update.
        sink = @(message,fraction) updateBrowserProgress(title,message,fraction);
        cleanup = onCleanup(@() send("menuProgress",[]));
    end

    function updateBrowserProgress(title,message,fraction)
        send("menuProgress",scalarText(struct('Title',title,'Message',message,'Fraction',fraction)));
        drawnow limitrate nocallbacks
    end

    function emitDialog(name,payload)
    %EMITDIALOG Send a reply only to the modal whose callback issued it.
        send("workspaceDialogReply",scalarText(struct('ID',dialogID,'Event',name,'Payload',payload)));
    end

    function plan = reviewChannels(kind,inputs,targets,names,mappings,registry,averagePreview)
        send("menuProgress",[]);
        plan = oops.app.html.channelImportDialog(kind,inputs,targets,names,mappings,registry, ...
            averagePreview,@runBrowserDialog,@emitDialog,@() uiresume(fig));
    end

    function accepted = confirmCollectionDraft(message,canApply)
    %CONFIRMCOLLECTIONDRAFT Ask for confirmation outside the closed draft modal.
        accepted = false;
        if canApply
            accepted = choose("Apply collection changes",message,["Cancel","Apply"]) == "Apply";
        else
            choose("Channels are in use",message,"Close");
        end
    end

    function applied = showCollectionDraft(~,title,original,actions,varargin)
    %SHOWCOLLECTIONDRAFT Keep edits local to the browser modal until Apply.
        kind = extractAfter(title,"Edit ");
        kind = extractBefore(kind,strlength(kind));
        applied = false;
        submit = false;
        draft = original;
        keys = "row-" + string((1:height(draft)).');
        checked = strings(0,1);
        active = "";
        while true
            submit = false;
            runBrowserDialog("collection",title,struct('Kind',kind,'Draft',draftSnapshot()),@draftEvent);
            if ~submit, return; end
            try
                applied = actions.Apply(original,draft,fig);
                if applied, return; end
            catch exception
                choose("Unable to apply changes",exception.message,"Close");
            end
        end

        function snapshot = draftSnapshot()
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
            snapshot = struct('HasProject',true,'Items',rows,'Active',active,'Checked',checked, ...
                'Calibrations',items(project.Calibrations));
        end

        function draftEvent(name,data)
            try
                index = [];
                if isstruct(data) && isfield(data,'id'), index = find(keys == string(data.id),1); end
                revealed = "";
                switch name
                    case "cancelCollection"
                        uiresume(fig);
                        return;
                    case "applyCollection"
                        submit = true;
                        uiresume(fig);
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
                        emitDialog("treeEdited",struct('Request',data.request,'Error',''));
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
                emitDialog("draft",draftSnapshot());
                if revealed ~= ""
                    emitDialog("treeCreated",struct('Kind',char(kind),'ID',char(revealed)));
                end
            catch exception
                oops.Log.EXCEPTION(exception);
                if name == "treeEdit"
                    emitDialog("treeEdited",struct('Request',data.request,'Error',exception.message));
                else
                    emitDialog("status",exception.message);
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
        reply = choose("Merge labels", ...
            "Merge " + numel(ids) + " selected labels and update their object assignments?", ...
            ["Cancel","Merge"]);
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
        publishLabels();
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
                    [progress,cleanup] = browserProgress("Updating group calibration");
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
        if kind == "label"
            publishLabels();
        else
            publish(kind == "channel" || calibrationChanged,kind == "channel" || calibrationChanged, ...
                calibrationChanged,true);
        end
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

    function treeCommand(data)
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
                deleteTreeRows(kind,remove,parent);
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

    function deleteTreeRows(kind,members,parent)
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
        reply = choose("Delete " + kind,prompt,["Cancel","Delete"]);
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
            reply = choose("Delete selected objects",sprintf('Delete %d objects?',count), ...
                ["Cancel","Delete"]);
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
        [progress,cleaner] = browserProgress("Processing images"); %#ok<NASGU>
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
        [progress,cleaner] = browserProgress(title);
        inputs = matlabx.image.Image5D.empty(0,1);
        inputNames = strings(0,1);
        for k = 1:numel(files)
            oops.runtime.updateProgress(progress,"Opening " + names(k),(k-1)/numel(files));
            try
                input = oops.io.readInput(files(k));
                inputs(end+1,1) = input; %#ok<AGROW>
                inputNames(end+1,1) = names(k); %#ok<AGROW>
            catch exception
                oops.Log.EXCEPTION(exception);
            end
        end
        clear cleaner;
        if isempty(inputs), return; end
        if calibration
            checked = project.SelectedGroupIDs;
            if isempty(checked), checked = project.ActiveGroupID; end
            groups = items(project.Groups);
            result = prompt("calibration-groups","Import calibration stacks",struct( ...
                'Groups',groups,'Checked',{cellstr(checked)}));
            if isempty(result), return; end
            ids = strings(numel(inputs),1);
            for k = 1:numel(inputs)
                calibrationSource = project.addCalibration(inputs(k),inputNames(k));
                ids(k) = calibrationSource.ID;
            end
            selected = project.Groups(ismember(oops.model.internal.ids(project.Groups),string(result.IDs)));
            if ~isempty(selected)
                [progress,assignment] = browserProgress("Assigning calibrations");
                oops.analysis.Analyzer.assignCalibrations(project,selected(:),unique(ids,'stable'),Progress=progress);
                clear assignment;
            end
            reconcile();
            publish(true);
            return;
        end
        [progress,preparation] = browserProgress("Preparing channel import");
        plan = oops.app.withDialogFocus(fig,@oops.app.primaryChannelImportDialog,fig,inputs,inputNames, ...
            project.Channels,ReviewFcn=@reviewChannels, ...
            Progress=progress);
        clear preparation;
        if isempty(plan), return; end
        group = project.ActiveGroup;
        if isempty(group), group = project.addGroup("Group " + (numel(project.Groups)+1)); end
        channels = oops.model.ChannelDefinition.empty(0,1);
        for k = 1:numel(plan)
            channels(k,1) = project.Channels.findOrAdd(plan(k).ChannelName,plan(k).ChannelColor);
        end
        [progress,cleaner] = browserProgress("Preparing imported images"); %#ok<NASGU>
        images = group.addImages(vertcat(plan.Input),string({plan.ImageName})',channels);
        project.setActiveImage(images(1));
        oops.analysis.Analyzer.correctImages(images,Progress=progress,RawAverages={plan.RawAverage});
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
        [progress,preparation] = browserProgress("Preparing channel import");
        plan = oops.app.withDialogFocus(fig,@oops.app.auxiliaryChannelImportDialog,fig,targets,files, ...
            project.Channels,ReviewFcn=@reviewChannels, ...
            Progress=progress);
        clear preparation;
        if isempty(plan), return; end
        project.Settings.IO.DefaultFolder = string(folder);
        channelIDs = strings(numel(plan),1);
        importedImages = [plan.Image];
        for k = 1:numel(plan)
            channel = project.Channels.findOrAdd(plan(k).ChannelName,plan(k).ChannelColor);
            plan(k).Image.addAuxiliaryChannel(channel.ID,plan(k).Input,plan(k).ComponentIndex);
            channelIDs(k) = channel.ID;
        end
        for image = reshape(targets,1,[])
            changed = channelIDs(importedImages == image);
            if ~isempty(changed)
                oops.analysis.Analyzer.measureAuxiliaryObjects(image,ChannelIDs=changed);
            end
        end
        project.setActiveImage(plan(1).Image);
        publish(true,true,false);
    end

    function pairing = matchMasks(targets,names)
    %MATCHMASKS Review the one-to-one file assignment in the workspace.
        pairing = [];
        payload = struct('Targets',{cellstr([targets.Name])},'Files',{cellstr(names)});
        runBrowserDialog("mask-pairing","Match masks to images",payload,@accept);

        function accept(name,data)
            if name == "apply"
                indices = double(data(:));
                if ~isequal(sort(indices),(1:numel(names)).')
                    emitDialog("status","Assign each mask file to one image.");
                    return;
                end
                pairing = indices;
            elseif name ~= "cancel"
                return;
            end
            uiresume(fig);
        end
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
            pairing = matchMasks(targets,names);
            if isempty(pairing), return; end
            names = names(pairing);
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
            reply = choose("Replace objects?", ...
                "Importing masks replaces existing objects and their labels.",["Cancel","Import"]);
            if reply ~= "Import", return; end
        end
        for k = 1:numel(targets)
            oops.analysis.Analyzer.importMask(targets(k),masks{k},sources{k},project.Settings);
        end
        project.Settings.IO.DefaultFolder = string(folder);
        reconcile();
        publish(true);
    end

    function result = prompt(kind,title,payload)
    %PROMPT Collect an accepted value from an in-window modal.
        result = [];
        runBrowserDialog(kind,title,payload,@accept);

        function accept(name,data)
            if name == "apply", result = data; end
            uiresume(fig);
        end
    end

    function reply = choose(title,message,choices)
        reply = string(prompt("choice",title,struct('Message',message,'Choices',{cellstr(choices)})));
        if isempty(reply), reply = "Cancel"; end
    end

    function id = chooseLabel(title,allowNew)
        labels = project.Labels.labels();
        fields = menuField("Label","Label",labels(1).ID,{labels.Name},{labels.ID});
        if allowNew
            fields.Labels{end+1} = "New…";
            fields.Choices{end+1} = "__new__";
        end
        values = prompt("form",title,struct('Fields',{{fields}},'Action',"Apply"));
        id = "";
        if isempty(values), return; end
        id = string(values.Label);
        if id == "__new__"
            values = prompt("form","New label",struct( ...
                'Fields',{{menuField("Name","Name","")}},'Action',"Create"));
            id = "";
            if isempty(values), return; end
            name = strip(string(values.Name));
            if strlength(name) > 0, id = project.addLabel(name); end
        end
    end

    function labelSelected()
        id = chooseLabel("Label selected objects",false);
        if id == "", return; end
        for image = reshape(imagesIn("Project"),1,[])
            image.setObjectLabels(image.SelectedObjectIDs,id);
        end
        publishLabels();
    end

    function applyPropertyFilters(action)
        names = oops.model.ObjectMeasurements.plottableNames(project);
        labels = oops.model.ObjectMeasurements.labels(names,project);
        titles = struct('selectProperty',"Select by property",'labelProperty',"Label by property", ...
            'deleteProperty',"Delete by property");
        filters = prompt("filters",titles.(action),struct( ...
            'Names',{cellstr(names)},'Labels',{cellstr(labels)}));
        if isempty(filters), return; end
        images = imagesIn("Project");
        [ids,count] = oops.app.filterObjectIDs(images,filters);
        if count == 0
            choose(titles.(action),"No objects matched the filters.","Close");
            return;
        end
        switch action
            case "selectProperty"
                for k = 1:numel(images)
                    images(k).setSelectedObjects(unique([images(k).SelectedObjectIDs;ids{k}],'stable'));
                end
                publishObjectState(false,true);
                oops.Log.INFO(sprintf('Property filters matched %d objects.',count));
            case "labelProperty"
                id = chooseLabel(sprintf('Label %d matching objects',count),true);
                if id == "", return; end
                for k = 1:numel(images), images(k).setObjectLabels(ids{k},id); end
                publishLabels();
            case "deleteProperty"
                if choose("Delete matching objects",sprintf('Delete %d objects?',count), ...
                        ["Cancel","Delete"]) ~= "Delete", return; end
                for k = 1:numel(images), images(k).removeObjects(ids{k}); end
                reconcile();
                publish(true);
        end
    end

    function clusterObjects()
        names = oops.model.ObjectMeasurements.plottableNames(project);
        % Axial means wrap at 180 degrees and are unsuitable as scalar distances.
        names = names(~ismember(names,["AzimuthMean","MidlineRelativeAzimuthMean", ...
            "NormalRelativeAzimuthMean","MidlineOrientationMean"]));
        labels = oops.model.ObjectMeasurements.labels(names,project);
        result = [];
        apply = false;
        runBrowserDialog("clustering","Label using k-means",struct( ...
            'Names',{cellstr(names)},'Labels',{cellstr(labels)}),@clusterEvent);
        if ~apply, return; end

        labels = project.Labels.labels();
        used = string({labels.Name});
        images = imagesIn("Project");
        for k = 1:result.K
            base = "Cluster " + k;
            name = base;
            suffix = 2;
            while any(strcmpi(used,name))
                name = base + " (" + suffix + ")";
                suffix = suffix+1;
            end
            label = project.addLabel(name);
            used(end+1) = name;
            ids = result.ObjectIDs(result.Assignments == k);
            for image = reshape(images,1,[])
                image.setObjectLabels(intersect(oops.model.internal.ids(image.Objects),ids,'stable'),label);
            end
        end
        publishLabels();
        oops.Log.INFO(sprintf('Labeled %d objects in %d k-means clusters (%d excluded).', ...
            numel(result.ObjectIDs),result.K,nnz(~result.Eligible)));

        function clusterEvent(event,data)
            switch event
                case "cancel"
                    uiresume(fig);
                case "apply"
                    apply = ~isempty(result);
                    uiresume(fig);
                case "preview"
                    result = [];
                    try
                        options = data;
                        options.Scaling = string(data.Scaling);
                        options.Mode = string(data.Mode);
                        options.Distance = string(data.Distance);
                        options.Features = string(data.Features);
                        scope = string(data.Scope);
                        images = imagesIn(scope);
                        [values,ids,groupNames] = oops.app.clusteringData(images,scope == "Checked",options.Features);
                        result = oops.analysis.clustering.fit(values,ids,options,@(~,~,~) true);
                        counts = accumarray(result.Assignments(:),1,[result.K 1]);
                        means = zeros(result.K,size(result.RawValues,2));
                        for k = 1:result.K
                            means(k,:) = mean(result.RawValues(result.Assignments == k,:),1);
                        end
                        headers = ["Cluster","Objects",reshape(oops.model.ObjectMeasurements.labels(options.Features,project),1,[])];
                        summary = array2table([(1:result.K)',counts,means]);
                        [groups,~,groupIndex] = unique(groupNames,'stable');
                        included = accumarray(groupIndex,double(result.Eligible));
                        excluded = accumarray(groupIndex,double(~result.Eligible));
                        groupSummary = table(groups,included,excluded,VariableNames=["Group","Included","Excluded"]);
                        emitDialog("preview",struct('Message',sprintf('%d objects in %d clusters · %d excluded', ...
                            numel(result.ObjectIDs),result.K,nnz(~result.Eligible)), ...
                            'Clusters',tablePayload(summary,headers),'Scores',tablePayload(result.Scores), ...
                            'Groups',tablePayload(groupSummary)));
                    catch exception
                        result = [];
                        emitDialog("status",exception.message);
                    end
            end
        end
    end

    function exportImages()
        types = ["average-intensity","mask","order","azimuth","auxiliary-individual","channels", ...
            "intensity-weighted-order","intensity-weighted-azimuth","azimuth-order-intensity-hsv"];
        labels = ["Average intensity","Mask","Order","Azimuth","Individual auxiliary channels","Channels", ...
            "Intensity-weighted order","Intensity-weighted azimuth","Azimuth-order-intensity HSV"];
        requested = prompt("image-export","Export images",struct( ...
            'Names',{cellstr(types)},'Labels',{cellstr(labels)}));
        if isempty(requested), return; end
        rows = requested.Recipes(:);
        recipes = table(string({rows.ImageType})',string({rows.Format})', ...
            string({rows.Scaling})',string({rows.AutoMethod})', ...
            VariableNames=["ImageType","Format","Scaling","AutoMethod"]);
        recipes.ApplyMask = reshape(logical([rows.ApplyMask]),[],1);
        options = struct('Recipes',recipes,'ImageFolders',requested.ImageFolders);
        folder = oops.app.withDialogFocus(fig,@uigetdir,pwd,'Export images');
        if isequal(folder,0), return; end
        [progress,cleaner] = browserProgress("Exporting images"); %#ok<NASGU>
        oops.export.Exporter.exportImages(project,string(folder),options, ...
            ResolveCollision=@exportCollision,Progress=progress);
    end

    function action = exportCollision(count)
        action = lower(choose("Existing export files", ...
            sprintf('%d export destination(s) already exist.',count),["Cancel","Skip","Overwrite"]));
    end

    function settings = currentSettings()
        settings = appSettings;
        if ~isempty(project), settings = project.Settings; end
    end

    function editTheme(parts)
        settings = currentSettings();
        if parts(1) == "theme" && parts(2) ~= "custom"
            values = struct('ThemeID',parts(2),'Overrides',struct());
        else
            values = editThemeDialog(settings.Theme);
        end
        if isempty(values), return; end
        settings.Theme.fromStruct(values);
        applyTheme(settings.Theme.resolve());
        publish(false);
    end

    function values = editThemeDialog(selection)
    %EDITTHEMEDIALOG Preview a shared theme without mutating project settings.
        draft = selection.toStruct();
        values = [];
        restore = onCleanup(@restorePreview); %#ok<NASGU>
        runBrowserDialog("theme","GUI theme",themePayload(),@themeEvent);

        function restorePreview()
            if isempty(values), applyTheme(selection.resolve()); end
        end

        function data = themePayload()
            theme = matlabx.ui.themes.Registry.get(draft.ThemeID,draft.Overrides);
            colors = theme.HTMLColors;
            names = string(fieldnames(colors));
            fields = cell(1,numel(names));
            for k = 1:numel(names)
                name = names(k);
                field = menuField(name,spacedName(erase(name,"Color")),colors.(name));
                field.Overridden = isfield(draft.Overrides,name);
                fields{k} = field;
            end
            native = "";
            if isfield(draft.Overrides,'MATLABTheme'), native = theme.MATLABTheme; end
            data = struct('Fields',{fields},'Selected',draft.ThemeID,'Native',native, ...
                'IDs',{cellstr([themes.ID])},'Names',{cellstr([themes.Name])});
        end

        function themeEvent(event,data)
            switch event
                case "theme"
                    draft.ThemeID = string(data);
                case "preview"
                    name = string(data.Name);
                    if isfield(data,'Reset') && data.Reset
                        if isfield(draft.Overrides,name), draft.Overrides = rmfield(draft.Overrides,name); end
                    else
                        draft.Overrides.(name) = data.Value;
                    end
                case "apply"
                    values = draft;
                    uiresume(fig);
                    return;
                case "cancel"
                    uiresume(fig);
                    return;
            end
            applyTheme(matlabx.ui.themes.Registry.get(draft.ThemeID,draft.Overrides));
            emitDialog("theme",themePayload());
        end
    end

    function applyTheme(theme)
        matlabx.ui.themes.applyWindow(fig,theme);
        send("theme",scalarText(matlabx.ui.html.themeData(theme)));
    end

    function updateCompositeLimits(result)
    %UPDATECOMPOSITELIMITS Synchronize cached inputs when the browser handles the commit.
        for k = 1:numel(frames)
            if isempty(frames(k).CompositeInputs) || frames(k).Frame.LinkKey ~= result.ImageID, continue; end
            if frames(k).Key ~= "Channels" && result.Domain == "Intensity" && ...
                    result.ChannelID ~= project.ActiveImage.PrimaryChannelID, continue; end
            parameters = compositeLimits(frames(k).CompositeInputs.Parameters, ...
                result.Domain,result.ChannelID,result.Limits);
            frames(k).CompositeInputs.Parameters = parameters;
        end
    end

    function parameters = compositeLimits(parameters,domain,channel,limits)
        if isfield(parameters,'Channels')
            if domain ~= "Intensity", return; end
            for k = 1:numel(parameters.Channels)
                if parameters.Channels{k}.ID == channel
                    parameters.Channels{k}.Limits = limits;
                end
            end
        elseif isfield(parameters,domain+"Limits") && ~isempty(parameters.(domain+"Limits"))
            parameters.(domain+"Limits") = limits;
        end
    end

    function prefetchComposite(request)
    %PREFETCHCOMPOSITE Send one bounded block of the current pane's source planes.
        reply = struct('Pane',request.pane,'Key',request.key,'Row',request.row);
        image = project.ActiveImage;
        cached = frames(request.pane);
        scalarPreview = isfield(cached.Frame,'ScalarPreview');
        rasterPreview = isfield(cached.Frame,'RasterPreview') && cached.Frame.RasterPreview;
        if request.revision == revision && ~isempty(image) && ...
                (scalarPreview || rasterPreview || ~isempty(cached.CompositeInputs)) && ...
                ismember(cached.Frame.LinkKey,[image.ID,"calibration:"+image.ID]) && ...
                image.ID == string(request.image) && cached.Key == string(request.source) && ...
                (~startsWith(cached.Key,"Crop") || ...
                    (request.objectRevision == objectRevision && cached.ObjectRevision == objectRevision)) && ...
                isequal(cached.Frame.Indices,reshape(double(request.indices),1,3))
            if scalarPreview
                names = {'Scalar'};
            elseif rasterPreview
                names = {'Red','Green','Blue'};
            else
                planes = cached.CompositeInputs.Planes;
                names = fieldnames(planes);
                names = names(~structfun(@isempty,planes));
            end
            [width,height] = deal(cached.Frame.SourceSize(1),cached.Frame.SourceSize(2));
            % Budget the unencoded payload using the class sent for each plane.
            if rasterPreview
                bytesPerPixel = 3;
            elseif scalarPreview
                sample = oops.app.html.scalarDisplaySamples(cached.Pixels(1),cached.Key);
                info = whos('sample');
                bytesPerPixel = info.bytes;
            else
                bytesPerPixel = 0;
                for k = 1:numel(names)
                    values = planes.(names{k});
                    sample = oops.app.html.scalarDisplaySamples(values(1),cached.Key);
                    info = whos('sample');
                    bytesPerPixel = bytesPerPixel + info.bytes;
                end
            end
            rowsPerBlock = max(1,floor(256*1024/(bytesPerPixel*width)));
            rows = request.row:min(height,request.row+rowsPerBlock-1);
            block = struct();
            for k = 1:numel(names)
                name = names{k};
                if scalarPreview
                    samples = oops.app.html.scalarDisplaySamples(cached.Pixels(rows,:),cached.Key);
                elseif rasterPreview
                    samples = im2uint8(cached.Pixels(rows,:,k));
                else
                    values = planes.(name);
                    samples = oops.app.html.scalarDisplaySamples(values(rows,:),cached.Key);
                end
                block.(name) = samples;
            end
            reply.Planes = oops.app.html.renderedPlanes(block,revision);
            reply.NextRow = rows(end)+1;
            reply.Height = height;
        end
        send("compositePrefetch",scalarText(reply));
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
        cached = frames(index);
        samePlane = ~request.live && cached.Key == sourceID && cached.Token ~= 0 && ...
            ~isempty(project.ActiveImage) && cached.Frame.LinkKey == project.ActiveImage.ID && ...
            isequal(cached.Frame.Indices,reshape(double(request.indices),1,3)) && ...
            (~crop || cached.ObjectRevision == objectRevision);
        request.reuseScalar = samePlane && ~request.composite && ...
            isfield(request,'scalarToken') && cached.Token == request.scalarToken && ...
            (isfield(cached.Frame,'ScalarLimits') || isfield(cached.Frame,'ScalarPreview'));
        if request.reuseScalar, request.cachedPixels = cached.Pixels; end
        request.fullComposite = isfield(request,'fullComposite') && request.fullComposite;
        renderKey = "";
        if ~request.live && ~request.reuseScalar
            renderKey = string(jsonencode({sourceID,request.indices,request.composite, ...
                revision,objectRevision,measurementRevision,plotScopeRevision,request.plotRevision,request.fullComposite}));
            if ~isempty(lastRender) && lastRender.Key == renderKey
                response = lastRender.Response;
                response.Pane = index;
                response.Request = request.request;
                if lastRender.Pixels.Token ~= 0, frames(index) = lastRender.Pixels; end
                send("frame",response);
                return;
            end
        end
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
                if ~isempty(cached.CompositeInputs) && cached.Frame.LinkKey == project.ActiveImage.ID && ...
                        (sourceID ~= "Channels" || request.composite)
                    inputs = cached.CompositeInputs;
                    inputs.Parameters = compositeLimits(inputs.Parameters,domain,channel,limits);
                    rgb = oops.app.html.compositeRGB(sourceID,inputs,256);
                    response = oops.app.html.encodeFrame(response,rgb,[],[],false);
                elseif ~isempty(cached.Map) && cached.Frame.DisplayDomain == domain && cached.Frame.DisplayChannel == channel
                    response = oops.app.html.encodeFrame(response,cached.Pixels,cached.Map,limits,true);
                end
            end
        elseif measurementPlot || ismember(sourceID,["IntensityFit","MidlineScan"])
            corrected = [];
            if sourceID == "IntensityFit" && ~isempty(project.ActiveObject)
                corrected = objectStack();
            end
            response.Plot = scalarText(oops.app.html.plotSpec(project,sourceID,corrected,@readAuxiliaryPlane));
            response.PlotKey = string(sourceRevision);
            if isfield(request,'plotRevision'), response.PlotKey = response.PlotKey + ":" + request.plotRevision; end
            if objectSource, response.PlotKey = response.PlotKey + ":" + objectRevision; end
        else
            bundle = [];
            if crop && ~isempty(project.ActiveObject), bundle = prepareCrop(); end
            [response,pixels,map,compositeInputs] = oops.app.html.imageFrame(project,sourceID,request,response,bundle,@readAuxiliaryPlane);
            if ~isempty(pixels)
                token = token+1;
                response.Token = token;
                cachedFrame = response;
                cachedFrame.PNG = "";
                if isfield(cachedFrame,'ScalarPlane'), cachedFrame = rmfield(cachedFrame,'ScalarPlane'); end
                frames(index) = struct('Token',token,'Pixels',pixels,'Map',map, ...
                    'Key',sourceID,'ObjectRevision',objectRevision,'Frame',cachedFrame, ...
                    'CompositeInputs',compositeInputs);
            end
        end
        if renderKey ~= "" && (response.Token ~= 0 || ~isempty(response.Plot))
            cached = emptyPlane();
            if response.Token ~= 0, cached = frames(index); end
            lastRender = struct('Key',renderKey,'Response',response,'Pixels',cached);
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
                x > frame.Frame.SourceSize(1) || y > frame.Frame.SourceSize(2)
            return;
        end
        % Map full-image coordinates onto the navigation preview if it was sampled.
        extent = [size(frame.Pixels,2),size(frame.Pixels,1)];
        sample = 1+round(([x y]-1).*(extent-1)./max(1,frame.Frame.SourceSize-1));
        value = join(compose("%.6g",reshape(double(frame.Pixels(sample(2),sample(1),:)),[],1)),", ");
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
            oops.Log.EXCEPTION(exception);
            send("plotSetting",scalarText(struct('Domain',domain,'Settings',options.toStruct(),'Rejected',true)));
            return;
        end
        if domain == "AzimuthDisplay"
            orientationRevision = orientationRevision+1;
            publish(false,false,false);
        elseif domain == "ObjectSelection"
            publish(false,false,false);
        else
            lastRender = [];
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
            publishLabels();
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

    function configurePlot(sourceID,show)
        if nargin < 2, show = false; end
        object = project.ActiveObject;
        if show && isempty(object), return; end
        if sourceID == "MidlineScan"
            title = "Midline scan";
            settings = project.Settings.ObjectMidlineScan;
            if show && ~oops.analysis.hasUsableMidline(object.Midline)
                message = "Midline scan unavailable for "+object.Name+": no usable midline.";
                oops.Log.WARN(message);
                choose("Midline scan unavailable",message,"Close");
                return;
            end
        else
            title = "Intensity fit";
            settings = project.Settings.ObjectIntensityProfile;
        end
        draft = settings.toStruct();
        names = string(fieldnames(draft));
        fields = cell(1,numel(names));
        for k = 1:numel(names)
            name = names(k);
            choices = strings(0,1);
            if endsWith(name,"Style"), choices = ["-","--",":","-."]; end
            if name == "Source", choices = ["Order","Intensity","Order and Intensity","Auxiliary","Auxiliary + order"]; end
            if name == "Interpolation", choices = ["linear","nearest","cubic"]; end
            fields{k} = menuField(name,spacedName(name),draft.(name),cellstr(choices),cellstr(choices));
        end
        action = "Apply";
        if show, action = "Plot"; end
        values = prompt("form",title,struct('Fields',{fields},'Action',action,'SourceID',sourceID));
        if isempty(values), return; end
        settings.fromStruct(values);
        lastRender = [];
        if sourceID == "IntensityFit", domain = "ObjectIntensityProfile"; else, domain = "ObjectMidlineScan"; end
        send("plotSetting",scalarText(struct('Domain',domain,'Settings',settings.toStruct())));
        if show
            spec = oops.app.html.plotSpec(project,sourceID,[],@readAuxiliaryPlane);
            runBrowserDialog("plot-view",title+" — "+object.Name,spec,@(~,~) uiresume(fig));
        end
    end

    function openObjectGallery()
    %OPENOBJECTGALLERY Browse fixed scopes while activation follows the open project.
        scopes = struct('Image',imagesIn("Image"),'Group',imagesIn("Group"), ...
            'Project',imagesIn("Project"));
        shownObjects = oops.model.Object.empty(0,1);
        scope = "Image";
        if isempty(scopes.Image) || isempty(scopes.Image.Objects), scope = "Group"; end
        if scope == "Group" && ~any(arrayfun(@(image) ~isempty(image.Objects),scopes.Group))
            scope = "Project";
        end
        runBrowserDialog("object-gallery","Object gallery",struct('Scope',scope),@galleryEvent);

        function galleryEvent(action,data)
            switch action
                case "cancel"
                    uiresume(fig);
                case "page"
                    source = string(data.source);
                    scopeID = string(data.scope);
                    if ~ismember(scopeID,["Image","Group","Project"]) || ...
                            ~ismember(source,["AverageIntensity","Order","Azimuth","Mask"])
                        return;
                    end
                    try
                        [page,pageObjects] = oops.app.html.objectGalleryPage( ...
                            scopes.(scopeID),project,source,data.page);
                        if page.Page == 1
                            shownObjects = pageObjects;
                        else
                            shownObjects = [shownObjects;pageObjects];
                        end
                        page.Request = data.request;
                        emitDialog("page",page);
                    catch exception
                        oops.Log.EXCEPTION(exception);
                        emitDialog("pageError",struct('Request',data.request,'Message',exception.message));
                    end
                case {"activate","check"}
                    object = oops.model.internal.resolve(shownObjects,string(data.id));
                    if isempty(object), return; end
                    image = object.Parent;
                    if action == "activate"
                        activatePlottedObject(object.ID);
                    else
                        ids = image.SelectedObjectIDs;
                        if data.checked
                            ids = union(ids,object.ID,'stable');
                        else
                            ids = ids(ids ~= object.ID);
                        end
                        image.setSelectedObjects(ids);
                        if image == project.ActiveImage
                            publishObjectState(false,true);
                        else
                            publish(false,false,false,false);
                        end
                    end
                    activeID = "";
                    if ~isempty(project.ActiveObject), activeID = project.ActiveObject.ID; end
                    emitDialog("state",struct('ActiveID',activeID,'ID',object.ID, ...
                        'Checked',ismember(object.ID,image.SelectedObjectIDs)));
            end
        end
    end

    function objectImageView(kind)
        methods = ["Data range","Light contrast","Medium contrast","Strong contrast","Zero to max"];
        fields = {choiceField("Scaling","Scaling method",methods), ...
            choiceField("Appearance","Coloring",["Current LUT","Tint"]), ...
            menuField("Tint","Tint color",[1 1 1])};
        if kind == "Montage"
            title = "Intensity montage";
            fields = [{choiceField("Stack","Stack",["Corrected","Raw","Pixel-normalized"])},fields];
        else
            title = "Tiled overview";
            fields = [{choiceField("GroupBy","Group by",["Label","Image","Group"]), ...
                choiceField("Domain","Tile source",["Average intensity","Order","Azimuth","Mask"]), ...
                choiceField("Scope","Scaling scope",["Shared","Per tile"])},fields, ...
                {menuField("Square","Square output",true),menuField("Columns","Tiles per row",6)}];
        end
        values = prompt("form",title,struct('Fields',{fields},'Action',"Show"));
        if isempty(values), return; end
        oops.app.openObjectImageView(project,kind,fig,values,@presentObjectImage);
    end

    function presentObjectImage(title,pixels,dividers,groups,renderGroup,map,limits,~,~)
    %PRESENTOBJECTIMAGE Show the existing tiled scalar data in a shared HTML viewport.
        payload = imageViewPayload(pixels,dividers,map,limits,title);
        payload.Groups = cellstr(string(groups));
        if ~isempty(project.ActiveImage)
            scale = project.ActiveImage.PixelSize;
            payload.Calibration = struct('Value',scale.X,'Unit',scale.UnitX);
        end
        runBrowserDialog("image-view",title,payload,@changeTileGroup);

        function changeTileGroup(event,index)
            if event == "group" && ~isempty(renderGroup)
                [pixels,dividers] = renderGroup(index);
                next = imageViewPayload(pixels,dividers,map,limits,string(groups(index)));
                if isfield(payload,'Calibration'), next.Calibration = payload.Calibration; end
                emitDialog("image",next);
            else
                uiresume(fig);
            end
        end
    end

    function sendSummaries(requested)
    %SENDSUMMARIES Build summaries only while their sidebar is visible.
        members = {project,project.ActiveGroup,project.ActiveImage,project.ActiveObject};
        names = ["Project","Group","Image","Object"];
        data = struct();
        for k = find(ismember(names,requested))
            nodes = {};
            if ~isempty(members{k})
                summary = members{k}.SummaryTable;
                nodes = cell(1,height(summary));
                for row = 1:height(summary)
                    value = summary{row,1};
                    if iscell(value), value = value{1}; end
                    nodes{row} = struct('Label',summary.Properties.RowNames{row}, ...
                        'Text',statusCell(value),'Children',{{}});
                end
            end
            data.(names(k)) = nodes;
        end
        send("summaries",scalarText(data));
    end

    function labelObjects(data)
        id = string(data.id);
        label = project.Labels.getByID(id);
        if isempty(label), return; end
        images = imagesIn("Project");
        action = string(data.action);
        targets = cell(size(images));
        for k = 1:numel(images)
            image = images(k);
            if action == "apply"
                targets{k} = image.SelectedObjectIDs;
            else
                objects = image.Objects;
                targets{k} = oops.model.internal.ids(objects(string({objects.LabelID}) == id));
            end
        end
        if action == "delete"
            count = sum(cellfun(@numel,targets));
            if count == 0 || choose("Delete labeled objects",sprintf('Delete %d objects?',count), ...
                    ["Cancel","Delete"]) ~= "Delete", return; end
        end
        for k = 1:numel(images)
            image = images(k);
            ids = targets{k};
            switch action
                case "select"
                    image.setSelectedObjects(unique([image.SelectedObjectIDs;ids],'stable'));
                case "apply"
                    image.setObjectLabels(ids,id);
                case "delete"
                    if ~isempty(ids), image.removeObjects(ids); end
            end
        end
        reconcile();
        if action == "apply"
            publishLabels();
        else
            publish(action == "delete",false,action == "delete",action == "delete");
        end
    end

    function editPalette(data)
        kind = string(data.kind);
        if ~ismember(kind,["Group","Label"]), return; end
        palettes = project.Settings.Palettes;
        rows = {};
        for category = reshape(matlabx.colors.palettes.Registry.categories(),1,[])
            for name = reshape(matlabx.colors.palettes.Registry.names(category),1,[])
                colors = matlabx.colors.palettes.Registry.colors(name,category);
                rows{end+1} = struct('Name',name,'Category',category, ...
                    'Colors',{cellstr(compose("#%02x%02x%02x",round(255*colors)))}); %#ok<AGROW>
            end
        end
        result = prompt("palette",kind+" palette",struct('Rows',{rows}, ...
            'Name',palettes.(kind),'Category',palettes.(kind+"Category"),'Anchor',data.anchor));
        if isempty(result), return; end
        name = string(result.Name);
        category = string(result.Category);
        colors = matlabx.colors.palettes.Registry.colors(name,category);
        if palettes.(kind) ~= name || palettes.(kind+"Category") ~= category || result.Recolor
            palettes.(kind) = name;
            palettes.(kind+"Category") = category;
            palettes.(kind+"Next") = 1;
        end
        if result.Recolor
            if kind == "Group"
                members = project.Groups;
            else
                members = project.Labels.labels();
                members = members(string({members.ID}) ~= "unlabeled");
            end
            for k = 1:numel(members)
                color = colors(mod(k-1,size(colors,1))+1,:);
                if kind == "Group"
                    members(k).setProperties(members(k).Name,color);
                else
                    project.Labels.edit(members(k).ID,Color=color);
                end
            end
            palettes.(kind+"Next") = numel(members)+1;
        end
        if result.Recolor && kind == "Label"
            publishLabels();
        else
            publish(false,false,false,result.Recolor);
        end
    end

    function showSwarmSummary(~)
        [~,names,series] = oops.app.html.measurementPlot(project,struct(),true,true);
        label = oops.model.ObjectMeasurements.label(project.Settings.SwarmPlot.YVariable,project);
        [data,tsv] = oops.plot.groupSummaryData(names,label,series);
        runBrowserDialog("swarm-summary","Swarmplot summary statistics",tablePayload(data),@summaryEvent);

        function summaryEvent(event,~)
            switch event
                case "copy"
                    clipboard('copy',char(tsv));
                    oops.Log.INFO("Copied summary statistics.");
                case "export"
                    [file,path] = oops.app.withDialogFocus(fig,@uiputfile, ...
                        '*.xlsx','Export swarmplot summary','swarmplot-summary.xlsx');
                    if ~isequal(file,0)
                        writetable(data,fullfile(path,file),WriteMode="replacefile");
                        oops.Log.INFO("Exported "+string(fullfile(path,file))+".");
                    end
                otherwise
                    uiresume(fig);
            end
        end
    end

    function inspectImage(section)
        image = project.ActiveImage;
        if isempty(image), return; end
        if string(section) == "metadata"
            showInspector(image.Name + " — Metadata",struct(),image.Input.AllMetadata,"metadata");
        else
            showInspector(image.Name + " — Properties",image.infoStruct(),struct(),"properties");
        end
    end

    function showInspector(title,properties,metadata,section)
    %SHOWINSPECTOR Open the shared expandable tree in the existing workspace.
        if section == "metadata", value = metadata; else, value = properties; end
        nodes = oops.app.html.inspectorNodes(value);
        send("inspector",scalarText(struct('Title',title,'Nodes',{nodes})));
    end

    function openRecentProject(index)
    %OPENRECENTPROJECT Resolve a recent slot before invoking the shared open workflow.
        if ~ismember(index,1:numel(recentProjects)), return; end
        filename = recentProjects(index);
        if isfile(filename)
            openProject(filename);
            return;
        end
        reply = choose("Project file not found",filename,["Cancel","Remove from list","Locate…"]);
        if reply == "Remove from list"
            recentProjects(recentProjects == filename) = [];
            saveRecentProjects();
            publish(false);
        elseif reply == "Locate…"
            [file,path] = oops.app.withDialogFocus(fig,@uigetfile,'*.oops.mat','Locate OOPS project');
            if ~isequal(file,0), openProject(string(fullfile(path,file)),filename); end
        end
    end

    function rememberProject(filename,replaced)
    %REMEMBERPROJECT Keep one entry per path in most-recent-first order.
        if nargin > 1, recentProjects(recentProjects == replaced) = []; end
        if filename == "", return; end
        [found,attributes] = fileattrib(filename);
        if found, filename = string(attributes.Name); end
        recentProjects = [filename;recentProjects(recentProjects ~= filename)];
        recentProjects = recentProjects(1:min(end,recentLimit));
        saveRecentProjects();
    end

    function saveRecentProjects()
        try
            oops.Preferences.set("RecentProjects",recentProjects);
        catch exception
            oops.Log.WARN("Could not save recent projects: " + string(exception.message));
        end
    end

    function openProject(filename,replaced)
        if nargin < 1
            [file,path] = oops.app.withDialogFocus(fig,@uigetfile,'*.oops.mat','Open OOPS project');
            if isequal(file,0), return; end
            filename = string(fullfile(path,file));
        end
        if nargin < 2, replaced = ""; end
        if ~confirmClose(), return; end
        try
            resolution = loadProject(filename,"",replaced);
        catch exception
            if ~strcmp(exception.identifier,'oops:project:MissingSources'), rethrow(exception); end
            if choose("Missing project sources",string(exception.message)+newline+ ...
                    "Choose a folder to search recursively for moved files?",["Cancel","Choose Folder"]) ~= "Choose Folder"
                return;
            end
            folder = oops.app.withDialogFocus(fig,@uigetdir,fileparts(filename),'Locate project image files');
            if isequal(folder,0), return; end
            resolution = loadProject(filename,string(folder),replaced);
        end
        if isfield(resolution,'Relinked') && ~isempty(resolution.Relinked)
            choose("Project sources relinked",sprintf('%d source(s) relinked. Save the project to retain their new paths.', ...
                numel(resolution.Relinked)),"Close");
        end
    end

    function resolution = loadProject(filename,searchRoot,replaced)
        [progress,cleaner] = browserProgress("Opening project"); %#ok<NASGU>
        [next,resolution] = oops.io.project.load(filename,SearchRoot=searchRoot,Progress=progress);
        progress("Updating workspace…",[]);
        rememberProject(next.SourcePath,replaced);
        replaceProject(next);
    end

    function watchProjectState()
        delete(projectListeners);
        projectListeners = event.listener.empty();
        membership = [];
        if isempty(project), return; end
        projectListeners(end+1) = addlistener(project,'DirtyStateChanged',@(~,~) dirtyStateChanged());
        for eventName = ["GroupAdded","GroupRemoved","ImagesAdded","ImagesRemoved","ObjectsChanged"]
            projectListeners(end+1) = addlistener(project,char(eventName),@(~,~) invalidateMembership()); %#ok<AGROW>
        end
        projectListeners(end+1) = addlistener(project,'NavigationChanged',@(~,evt) checkSelection(evt));
    end

    function invalidateMembership()
        membership = [];
    end

    function checkSelection(event)
        if event.Name == "SelectedObjectIDs", invalidateMembership(); end
    end

    function counts = membershipCounts()
        if isempty(membership)
            groups = project.Groups;
            membership = struct('GroupIDs',oops.model.internal.ids(groups), ...
                'Objects',zeros(numel(groups),1),'Checked',zeros(numel(groups),1), ...
                'ImageCount',0,'CanSave',true);
            for k = 1:numel(groups)
                images = groups(k).Images;
                [membership.Objects(k),membership.Checked(k)] = countObjects(images);
                membership.ImageCount = membership.ImageCount+numel(images);
                membership.CanSave = membership.CanSave && all(arrayfun(@(image) image.Input.IsFileBacked,images));
            end
        end
        counts = membership;
    end

    function updateDirtyTitle()
        if isempty(project) || ~isvalid(fig), return; end
        suffix = "";
        if project.HasUnsavedChanges, suffix = "*"; end
        title = "OOPS — " + project.Name + suffix;
        if string(fig.Name) ~= title, fig.Name = title; end
    end

    function dirtyStateChanged()
        updateDirtyTitle();
        if ready && ~isempty(project), send("dirtyState",project.HasUnsavedChanges); end
    end

    function replaceProject(next)
        releaseObjectStack();
        displayReads = struct();
        auxiliaryPlanes = auxiliaryPlanes([]);
        auxiliaryImageID = "";
        imageLayers = [];
        cropLayers = [];
        cropBundle = [];
        if ownsProject, delete(project); end
        project = next;
        watchProjectState();
        ownsProject = true;
        imageMask = emptyMask();
        cropMask = emptyMask();
        reconcile();
        settings = currentSettings();
        applyTheme(settings.Theme.resolve());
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
        rememberProject(project.SourcePath);
        saved = true;
        publish(false);
    end

    function accepted = confirmClose()
        accepted = true;
        if ~isempty(project) && project.HasUnsavedChanges && browser.Data.CanSave
            reply = choose("Unsaved changes","Save changes to this project?",["Cancel","Discard","Save"]);
            accepted = reply == "Discard" || (reply == "Save" && saveProject(false));
        end
    end

    function closeWindow(~,~)
        if ~isempty(dialogHandler), return; end
        if confirmClose(), delete(fig); end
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
        delete(projectListeners);
        delete(appSettings);
        if ownsProject && ~isempty(project) && isvalid(project), delete(project); end
    end
end


function field = menuField(name,label,value,labels,choices)
%MENUFIELD Describe one typed control in a menu dialog.
    if nargin < 4, labels = {}; choices = {}; end
    field = struct('Name',name,'Label',label,'Value',value,'Labels',{labels},'Choices',{choices});
end

function field = choiceField(name,label,choices)
    field = menuField(name,label,choices(1),cellstr(choices),cellstr(choices));
end

function label = spacedName(name)
    label = regexprep(name,'([a-z])([A-Z])','$1 $2');
end

function result = imageViewPayload(pixels,dividers,map,limits,title)
    result = oops.app.html.encodeFrame(struct(),pixels,map,limits,false);
    result.Title = title;
    result.SourceSize = [size(pixels,2),size(pixels,1)];
    % Convert half-pixel edges from MATLAB coordinates to the SVG viewbox.
    points = dividers-0.5;
    starts = find(all(isfinite(points(1:3:end,:)),2))*3-2;
    parts = strings(1,numel(starts));
    for k = 1:numel(starts)
        n = starts(k);
        parts(k) = sprintf('M %g %g L %g %g',points(n,:),points(n+1,:));
    end
    result.Path = join(parts," ");
end

function data = tablePayload(values,headers)
%TABLEPAYLOAD Keep row and column structure through uihtml serialization.
    if nargin < 2
        headers = regexprep(string(values.Properties.VariableNames),'([a-z])([A-Z])','$1 $2');
        headers = regexprep(headers,'\s*MiB$',' (MiB)');
    end
    rows = cell(1,height(values));
    for k = 1:height(values)
        row = table2cell(values(k,:));
        rows{k} = cellfun(@statusCell,row,'UniformOutput',false);
    end
    data = struct('Headers',{cellstr(headers)},'Rows',{rows});
end

function value = statusCell(value)
    if isnumeric(value)
        value = sprintf('%.6g',value);
    elseif islogical(value)
        value = char(string(value));
    else
        value = char(join(string(value)," · "));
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
    plane = struct('Token',0,'Pixels',[],'Map',[],'Key',"",'ObjectRevision',0,'Frame',[],'CompositeInputs',[]);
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
