% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function controller(fig,browser,project,appSettings,ownsProject,catalog)
%CONTROLLER Own the running OOPS session and its browser callbacks.

    % Maximum number of project paths to retain in the Open Recent menu and preferences.
    recentLimit = catalog.RecentProjectLimit;

    % Keep the preset IDs and labels from the same catalog used to build the browser menu.
    themeItems = catalog.Themes;

    % Column vector of saved project paths, newest first. New paths are prepended.
    recentProjects = string(oops.Preferences.get("RecentProjects",strings(0,1)));
    recentProjects = recentProjects(:);
    recentProjects = recentProjects(strlength(recentProjects) > 0);
    recentProjects = recentProjects(1:min(end,recentLimit));

    % Start the revision counters at zero. The browser sends the relevant revision back
    % with requests so an old reply cannot overwrite a newer view.
    revision = 0;

    % Revision for display policy changes such as limits and LUTs.
    displayRevision = 0;

    % Revision for the active object used by crops and single-object plots.
    objectRevision = 0;

    % Revision for mask, boundary geometry, and crop layers.
    geometryRevision = 0;

    % Independent revision for boundary records and their label colors.
    boundaryRevision = 0;

    % Revision for group or label changes that affect which measurements are plotted.
    plotScopeRevision = 0;

    % Revision for changes to the plotted project measurements.
    measurementRevision = 0;

    % Revision for orientation line settings that change generated paths.
    orientationRevision = 0;

    % Struct sent to the browser to draw overlays on full-image panes. It holds the active
    % image ID, the encoded segmentation mask, and one record per object with its ID, name,
    % bounding box, label color, and optional boundary rings. Revision fields identify
    % updates to those records. The struct is empty until there is an active image.
    imageLayers = [];

    % Overlay data for the active object's crop panes. It holds the image and object IDs,
    % the encoded crop mask, and an SVG path for the midline when available. The cache key
    % identifies the crop settings and geometry used to build these layers.
    cropLayers = [];

    % Cached crop sources, source metadata, and crop geometry for the active object.
    % The four object panes share this bundle so their crops use the same origin.
    cropBundle = [];

    % ID of the image whose corrected stack has been pinned in the model cache.
    pinnedImage = "";

    % Calibration IDs used to generate the pinned corrected stack.
    pinnedCalibration = strings(0,1);

    % The browser sets this flag while an object crop or plot is visible.
    showingObjectViews = false;

    % The browser sets this flag while a Channels pane needs auxiliary planes.
    showingChannels = false;

    % Cache entries pair an assignment handle with the plane read for that assignment.
    auxiliaryPlanes = struct('Assignment',{},'Pixels',{});

    % ID of the image that owns the cached auxiliary planes.
    auxiliaryImageID = "";

    % Frame token sent with the pixels and echoed by pixel hover requests.
    token = 0;

    % Encoding token used to distinguish changes to a mask raster.
    maskToken = 0;

    % Cache the full-image mask raster separately from the object crop mask.
    imageMask = emptyMask();

    % Cache the cropped mask so the four object panes can reuse its encoded raster.
    cropMask = emptyMask();

    % One entry per viewport slot, holding its latest frame, source pixels for hover
    % readout, and any cached inputs for rendering a composite.
    frames = repmat(emptyPlane(),1,6);

    % Retain the most recent reply for a second pane requesting the same source and
    % indices.
    lastRender = [];

    % Cache read-only display editor replies by domain to avoid rebuilding histograms.
    displayReads = struct();

    % Build the source choices and layout presets sent in the browser state snapshot.
    sourceCatalog = sources();

    % Resolve the ordered view presets and their pane source IDs.
    presetCatalog = presets();

    % Shared OOPS logger whose EntryAdded events feed the browser's log console.
    logger = oops.Log.get();

    % True once the browser has initialized and can receive log entries and overlay patches.
    ready = false;

    % Keep the listener handles so they can be deleted when the project changes.
    % Release subscriptions to the old project before attaching listeners to the new one.
    projectListeners = event.listener.empty();

    % Cached object and checked-object counts by group, project-wide image count, and
    % whether all images are file-backed so the project can be saved.
    membership = [];

    % Callback that handles browser events for the open modal, empty between dialogs.
    dialogHandler = [];

    % Increment the modal ID as each dialog opens so stale replies can be ignored.
    dialogID = 0;

    % Initialize a log listener handle so cleanup is safe if startup fails.
    subscription = event.listener.empty();

    % Bind the release callbacks before publishing initial data. The caller loads the HTML
    % source after this setup returns.
    fig.DeleteFcn = @release;
    fig.CloseRequestFcn = @closeWindow;
    browser.HTMLEventReceivedFcn = @onEvent;
    subscription = addlistener(logger,'EntryAdded',@appendLog);

    if ownsProject && ~isempty(project)
        rememberProject(project.SourcePath);
    end
    watchProjectState();
    reconcile();
    publish(true);

    function onEvent(origin,event)
    %ONEVENT Dispatch browser actions to the existing OOPS model and workflows.

        % Event payload and dispatch name received from the uihtml component.
        data = event.HTMLEventData;
        name = string(event.HTMLEventName);

        % Allow startup and file commands on the empty workspace. Other actions require a
        % project model.
        if isempty(project) && ~ismember(name,["ready","command","render","workspaceDialog"]), return; end
        try
            % Forward a modal reply only if it belongs to the dialog that is currently
            % waiting.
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

                    % Send the most recent log entries when the browser first mounts its
                    % console.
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
                    % Resolve the parent image used to validate the request and locate its
                    % data.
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
                    % Resolve the settings domain that owns this option.
                    domain = string(data.domain);
                    action = string(data.action);
                    readKey = string(jsonencode({data.image,data.channel,revision,displayRevision}));

                    if action == "read" && isfield(displayReads,domain) && displayReads.(domain).Key == readKey
                        result = displayReads.(domain).Result;
                    else
                        result = oops.app.html.image.displayEditor(project,data,@readAuxiliaryPlane);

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
                            % Resolve the semantic channel used by this request.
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

                        % Resolve the lookup table that maps scaled samples to display colors.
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
                    filename = oops.app.window.withDialogFocus(fig,@matlabx.ui.html.outputGraphic,data,Owner=fig);

                    if string(data.action) == "copy"
                        oops.Log.INFO("Graphic copied.");
                    elseif filename ~= ""
                        oops.Log.INFO("Exported " + filename);
                    end
                case "deleteViewportObjects"
                    [objects,~] = treeScope("object",string(data.image));

                    if ~isempty(objects)
                        % Collect the members identified by the checked or confirmed IDs.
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
    %PUBLISH Build the browser state snapshot and invalidate only the requested caches.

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

        % Build a complete snapshot even when there is no open project. The browser can
        % then clear old rows and disable commands.
        hasProject = ~isempty(project);

        % Resolve the settings object used by this operation.
        settings = currentSettings();

        % Initialize the bridge fields before adding project-specific members. IDs are
        % carried separately from their display names.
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

        % Read the active navigation bookmarks before building the tree rows and footer
        % path.
        group = project.ActiveGroup;

        % Resolve the parent image used to validate the request and locate its data.
        image = project.ActiveImage;

        % Resolve the object model handle so later edits use its stable ID.
        object = project.ActiveObject;

        % Reuse project totals until the membership listener reports a change.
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

        % Select the active group’s row in the count arrays for group-scoped commands.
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

        % Send the stable measurement IDs and their readable labels for plot controls.
        variables = oops.model.ObjectMeasurements.plottableNames(project);

        % Collect the ordered names used to label or address the returned values.
        names = oops.model.ObjectMeasurements.labels(variables,project);
        data.PlotVariables = arrayfun(@(k) struct('ID',variables(k),'Name',names(k)),1:numel(variables));
        data.PlotSettings = scalarText(workspaceSettings(settings));
        data.CheckedGroups = project.SelectedGroupIDs;
        data.DisplayChannels = items(displayChannels(project,image));

        % Read the channel registry once for the channel tree and auxiliary component
        % list.
        definitions = project.Channels.Channels;
        data.Channels = collectionItems(definitions,false);
        data.AuxiliaryChannelIDs = [definitions([definitions.IsAuxiliary]).ID];

        if ~isempty(group)
            data.GroupID = group.ID;
            data.Images = items(group.Images);
            data.CheckedImages = group.SelectedImageIDs;
            data.Location = group.Name;
        end

        % Collect changed layer data separately from the main state snapshot to avoid
        % resending masks and SVG paths.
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

            % An image switch requires a fresh layer payload even if both images have the
            % same dimensions.
            sameImage = ~isempty(imageLayers) && imageLayers.ImageID == image.ID;

            if geometryChanged || ~sameImage
                % Collect lightweight object records first. Boundary rings can be
                % requested independently.
                objects = oops.app.html.image.imageLayers(image,false);
                imageMask = cacheMask(imageMask,image.ID,image.Mask);
                geometryRevision = geometryRevision+1;

                % Start an overlay patch identified by the parent image ID and geometry
                % revision.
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

        % Publish the state before its layer patch so JavaScript knows which image and
        % revision to accept.
        browser.Data = data;

        if ~isempty(layerPatch) && ready, send("imageLayers",layerPatch); end
    end


    function navigate(data,toggle)
    %NAVIGATE Resolve a tree row ID and change either its active bookmark or its checked state.

        id = string(data.id);

        % Resolve the parent image used to validate the request and locate its data.
        image = project.ActiveImage;

        % Store the previous image ID so selecting the same image can return without
        % refreshing it.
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
                % Resolve the group that owns the requested images or settings.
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

        % Resolve the active image after the navigation change so the publisher can decide whether
        % to invalidate image geometry.
        newImageID = "";

        if ~isempty(image), newImageID = image.ID; end
        changed = oldImageID ~= newImageID;
        publish(changed,changed,false,false);
    end

    function requestBoundaryGeometry(data)
    %REQUESTBOUNDARYGEOMETRY Build boundary rings for the active image when an outline viewer requests them.

        if isempty(imageLayers) || imageLayers.HasRings || ...
                imageLayers.ImageID ~= string(data.image) || geometryRevision ~= data.revision
            return;
        end

        imageLayers.Objects = oops.app.html.image.imageLayers(project.ActiveImage);
        imageLayers.HasRings = true;
        boundaryRevision = boundaryRevision+1;
        imageLayers.BoundaryRevision = boundaryRevision;
        send("imageLayers",scalarText(struct('ImageID',imageLayers.ImageID, ...
            'Revision',geometryRevision,'HasRings',true, ...
            'BoundaryRevision',boundaryRevision,'Objects',imageLayers.Objects)));
    end

    function publishLabels()
    %PUBLISHLABELS Send the current label tree and update changed boundary strokes in place.

        if ~isempty(imageLayers) && ~isempty(project.ActiveImage) && ...
                imageLayers.ImageID == project.ActiveImage.ID
            % Collect the objects in the requested scope in model order.
            objects = project.ActiveImage.Objects;

            % Copy the records already published to the viewport and update only the changed label
            % colors.
            records = imageLayers.Objects;

            % Accumulate the object ID and replacement color for each changed boundary.
            changes = {};

            for k = 1:numel(objects)
                label = objects(k).Label;

                % Resolve the display color associated with this item.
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

        % Resolve the object model handle so later edits use its stable ID.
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
    %RECONCILE Select the first available descendants when active bookmarks are empty.

        if isempty(project), return; end
        if isempty(project.ActiveGroup) && ~isempty(project.Groups)
            project.setActiveGroup(project.Groups(1));
        end

        % Resolve the group that owns the requested images or settings.
        group = project.ActiveGroup;

        if isempty(group), return; end
        if isempty(project.ActiveImage) && ~isempty(group.Images)
            project.setActiveImage(group.Images(1));
        end

        % Resolve the parent image used to validate the request and locate its data.
        image = project.ActiveImage;

        if ~isempty(image) && isempty(image.ActiveObject) && ~isempty(image.Objects)
            image.setActiveObject(image.Objects(1));
        end
    end

    function runCommand(id)
    %RUNCOMMAND Route shell menu actions to the existing workflows.

        % Separate the menu action from optional arguments such as scope, processing stage, or
        % recent-file slot.
        parts = split(id,":");

        if isempty(project) && ~ismember(parts(1),["new","open","recent","theme","styles","saveDefaults","loadDefaults"])
            return;
        end
        switch parts(1)
            case "new"
                if confirmClose()
                    % Resolve the settings object used by this operation.
                    settings = oops.config.Settings();

                    % Seed the new project from the settings visible before opening it.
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

                if oops.app.project.manageProjectCollection(project,kind,@showCollectionDraft,@confirmCollectionDraft)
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
                openIntensityMontage();
            case {"theme","styles"}
                editTheme(parts);
            case "saveDefaults"
                settings = currentSettings();
                settings.save();
            case "loadDefaults"
                settings = oops.config.Settings.load();

                % Keep the cleanup action alive until this operation leaves its current scope.
                cleaner = onCleanup(@() delete(settings)); %#ok<NASGU>
                destination = currentSettings();
                destination.fromStruct(settings.toStruct());
                applyTheme(destination.Theme.resolve());
                publish(true);
            case "runtime"
                % Collect the project cache breakdown before adding the HTML controller’s
                % auxiliary-plane cache usage.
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

        % Capture this dialog ID in the cleanup callback so a close event targets the correct
        % modal.
        id = dialogID;
        dialogHandler = handler;

        % Always clear the handler and close this modal when the wait ends or throws.
        cleanup = onCleanup(@closeDialog);
        send("openWorkspaceDialog",scalarText(struct('ID',id,'Kind',kind,'Title',title,'Payload',payload)));
        uiwait(fig);
        clear cleanup

        function closeDialog()
        %CLOSEDIALOG Clear the callback before closing its matching browser modal.

            dialogHandler = [];
            send("closeWorkspaceDialog",id);
        end
    end

    function [sink,cleanup] = browserProgress(title)
    %BROWSERPROGRESS Open the progress modal on the first actual update.

        % Translate the analysis progress callback into an HTML progress event with a fixed
        % operation title.
        sink = @(message,fraction) updateBrowserProgress(title,message,fraction);

        % Hide the progress overlay when the operation finishes, returns early, or throws.
        cleanup = onCleanup(@() send("menuProgress",[]));
    end

    function updateBrowserProgress(title,message,fraction)
    %UPDATEBROWSERPROGRESS Send the operation title, current step, and optional completion fraction.

        send("menuProgress",scalarText(struct('Title',title,'Message',message,'Fraction',fraction)));
        drawnow limitrate nocallbacks
    end

    function emitDialog(name,payload)
    %EMITDIALOG Send a reply only to the modal whose callback issued it.

        send("workspaceDialogReply",scalarText(struct('ID',dialogID,'Event',name,'Payload',payload)));
    end

    function plan = reviewChannels(kind,inputs,targets,names,mappings,registry,averagePreview)
    %REVIEWCHANNELS Pass the prepared channel mappings from MATLAB to the HTML import dialog.

        send("menuProgress",[]);

        % Collect the reviewed operations before modifying project data.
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

    function applied = showCollectionDraft(title,original,actions)
    %SHOWCOLLECTIONDRAFT Keep edits local to the browser modal until Apply.

        % Derive the collection kind from the dialog title and remove the plural suffix.
        kind = extractAfter(title,"Edit ");
        kind = extractBefore(kind,strlength(kind));

        % Return false until the draft passes validation and its changes are committed.
        applied = false;

        % Use this flag to distinguish Apply from a canceled modal.
        submit = false;

        % Copy the collection snapshot. Only Apply commits changes to project handles.
        draft = original;

        % Create temporary row keys independent of the IDs users can edit in the draft.
        keys = "row-" + string((1:height(draft)).');

        % Keep checked row keys within the draft instead of changing the project selection.
        checked = strings(0,1);

        % Keep the currently highlighted editor row separate from its checkbox state.
        active = "";

        % Reopen the same draft after a failed validation or a declined confirmation.
        while true
            % Use this flag to distinguish Apply from a canceled modal.
            submit = false;
            runBrowserDialog("collection",title,struct('Kind',kind,'Draft',draftSnapshot()),@draftEvent);

            if ~submit, return; end
            try
                applied = actions.Apply(original,draft);

                if applied, return; end
            catch exception
                choose("Unable to apply changes",exception.message,"Close");
            end
        end

        function snapshot = draftSnapshot()
        %DRAFTSNAPSHOT Convert draft table rows into browser records with stable temporary keys.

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
        %DRAFTEVENT Apply one browser action to the dialog-local draft table.

            try
                % Resolve the temporary row key to the current draft row after inserts and
                % reorders.
                index = [];

                if isstruct(data) && isfield(data,'id'), index = find(keys == string(data.id),1); end
                % Set this key when a new row should be scrolled into view and opened for editing.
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
                        % Read the stable key of the row that should follow the dragged item.
                        before = string(data.before);

                        if before == keys(index), return; end
                        % Build the current row order, then remove the dragged index before
                        % finding its destination.
                        order = (1:height(draft)).';
                        order(index) = [];

                        % Find the drop position in the shortened row list. A missing anchor means
                        % append.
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
                        % Resolve the checked keys to row indices before replacing them with the
                        % merged entry.
                        indices = find(ismember(keys,checked));

                        if numel(indices) < 2 || any(draft.Protected(indices)), return; end
                        % Build the merged label row with its original source IDs so Apply can
                        % reassign objects.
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
        %REMOVEDRAFTROWS Remove editable draft rows and prune their active and checked keys.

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

        % Use the collection kind as the base for a default item name such as Group 2.
        prefix = upper(extractBefore(kind,2))+extractAfter(kind,1);
        number = numel(members)+1-double(kind=="label");

        % Collect existing names so the numbering loop can skip names already in use.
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

        % Read the checked label IDs before asking for confirmation.
        ids = project.Labels.SelectedLabelIDs;

        if numel(ids) < 2 || any(ids == "unlabeled"), return; end
        % Keep the project handle used for the prompt so the reply cannot affect a replacement
        % project.
        original = project;
        reply = choose("Merge labels", ...
            "Merge " + numel(ids) + " selected labels and update their object assignments?", ...
            ["Cancel","Merge"]);
        if reply ~= "Merge" || isempty(project) || ~isvalid(original) || project ~= original || ...
                ~all(ismember(ids,project.Labels.ids())), return; end
        labels = project.Labels.labels();

        % Collect the ordered names used to label or address the returned values.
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

        % Resolve the display color associated with this item.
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

        % Read the stable key of the row that should follow the dragged item.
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
        % Determine the direction of movement in the current collection order.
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

        % Resolve the semantic channel used by this request.
        channel = kind == "channel";
        publish(channel,channel,false);
    end

    function [members,checked] = treeScope(kind,parent)
    %TREESCOPE Reject stale commands for a tree whose owner has changed.

        members = [];

        % Keep checked row keys within the draft instead of changing the project selection.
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
                % Resolve the group that owns the requested images or settings.
                group = project.ActiveGroup;

                if ~isempty(group) && group.ID == parent
                    members = group.Images;
                    checked = group.SelectedImageIDs;
                end
            case "object"
                % Resolve the parent image used to validate the request and locate its data.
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
                % Prepare the replacement value before applying it to the current session.
                next = ids;
            case "Clear"
                next = strings(0,1);
            case "Invert"
                next = ids(~ismember(ids,checked));
            case {"Delete","DeleteSelected"}
                % Collect the target model members in the order reviewed by the user.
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

        % Collect the target model members in the order reviewed by the user.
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
                [primary,auxiliary] = oops.app.project.channelReferenceCounts(project,targets);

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
        % Collect the live model members eligible for this action.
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
                [primary,~] = oops.app.project.channelReferenceCounts(project,targets);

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
    %CHANGEOBJECTSELECTION Apply a bulk check, uncheck, invert, or delete action in the requested scope.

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
    %RUNANALYSIS Process the checked images or the active image using the requested analysis stages.

        images = imagesIn("Project");

        % Collect the members identified by the checked or confirmed IDs.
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
        % Resolve the settings object used by this operation.
        settings = project.Settings.Segmentation;

        if id ~= string(edit.image) || settings.Algorithm ~= string(edit.algorithm), return; end
        name = string(edit.name);

        % Collect the reviewed property conditions before matching objects.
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

        % Choose the heading displayed above the current dialog or plot.
        title = "Select four-angle inputs";

        if calibration, title = "Select calibration stacks"; end
        [files,folder] = oops.app.window.withDialogFocus(fig,@matlabx.image.io.uigetimagefile,[],char(title), ...
            char(project.Settings.IO.DefaultFolder),MultiSelect="on");
        if isequal(files,0), return; end
        project.Settings.IO.DefaultFolder = string(folder);

        % Combine the picker’s folder and file names into a column of paths for the metadata
        % reader.
        files = fullfile(string(folder),reshape(string(files),[],1));
        [~,names] = fileparts(files);
        [progress,cleaner] = browserProgress(title);

        % Collect one file-backed Image5D handle per input that passes four-angle validation.
        inputs = matlabx.image.Image5D.empty(0,1);

        % Collect the display names alongside successful inputs so their rows remain aligned if a
        % file fails.
        inputNames = strings(0,1);

        for k = 1:numel(files)
            oops.runtime.updateProgress(progress,"Opening " + names(k),(k-1)/numel(files));

            try
                % Open the input metadata and validate that it describes a four-angle stack.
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

            % Translate the checked group IDs returned by the calibration dialog to live group
            % handles.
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
        [mappings,preview] = oops.app.channelImport.primaryImportMappings(inputs,inputNames,project.Channels,progress);
        clear preparation;

        % Collect the reviewed operations before modifying project data.
        plan = reviewChannels("primary",inputs,[],inputNames,mappings,project.Channels,preview);

        if isempty(plan), return; end
        % Resolve the group that owns the requested images or settings.
        group = project.ActiveGroup;

        if isempty(group), group = project.addGroup("Group " + (numel(project.Groups)+1)); end
        % Collect the channel definitions in the order consumed by the view or import plan.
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
        % Collect the members identified by the checked or confirmed IDs.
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
        % Read the pane’s cached pixels and frame metadata before answering this request.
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
    %IMPORTAUXILIARY Pair auxiliary files with targets, commit assignments, and update measurements.

        % Take the current batch targets before opening a picker so files are applied to the
        % reviewed images.
        targets = importTargets();

        if isempty(targets), return; end
        [names,folder] = oops.app.window.withDialogFocus(fig,@matlabx.image.io.uigetimagefile,[], ...
            sprintf('Select %d auxiliary files',numel(targets)), ...
            char(project.Settings.IO.DefaultFolder),MultiSelect="on");
        if isequal(names,0), return; end
        files = fullfile(string(folder),reshape(string(names),[],1));

        if numel(files) ~= numel(targets)
            error('oops:html:AuxiliaryFileCount','Select one auxiliary file per target image.');
        end

        [progress,preparation] = browserProgress("Preparing channel import");
        [inputs,inputNames,mappings] = oops.app.channelImport.auxiliaryImportMappings(files,project.Channels,progress);
        clear preparation;

        % Collect the reviewed operations before modifying project data.
        plan = reviewChannels("auxiliary",inputs,targets,inputNames,mappings,project.Channels,[]);

        if isempty(plan), return; end
        project.Settings.IO.DefaultFolder = string(folder);

        % Record the channel IDs changed by the accepted plan so measurement only rereads those
        % assignments.
        channelIDs = strings(numel(plan),1);

        % Keep the target handles in plan order to match each changed channel back to its image.
        importedImages = [plan.Image];

        for k = 1:numel(plan)
            % Resolve the semantic channel used by this request.
            channel = project.Channels.findOrAdd(plan(k).ChannelName,plan(k).ChannelColor);
            plan(k).Image.addAuxiliaryChannel(channel.ID,plan(k).Input,plan(k).ComponentIndex);
            channelIDs(k) = channel.ID;
        end

        for image = reshape(targets,1,[])
            % Collect just the IDs imported or replaced on this particular image.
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

        % Build the data structure for this specific HTML event or dialog.
        payload = struct('Targets',{cellstr([targets.Name])},'Files',{cellstr(names)});
        runBrowserDialog("mask-pairing","Match masks to images",payload,@accept);

        function accept(name,data)
        %ACCEPT Record the dialog reply and release the MATLAB wait when appropriate.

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
    %IMPORTMASKS Match each mask file to a target image, validate it, and import the batch.

        % Take the current batch targets before opening a picker so files are applied to the
        % reviewed images.
        targets = importTargets();

        if isempty(targets), return; end
        [names,folder] = oops.app.window.withDialogFocus(fig,@uigetfile,{'*.tif;*.tiff;*.png;*.bmp','Mask images'}, ...
            sprintf('Select %d mask files',numel(targets)), ...
            char(project.Settings.IO.DefaultFolder),MultiSelect="on");
        if isequal(names,0), return; end
        % Collect the ordered names used to label or address the returned values.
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
        %ACCEPT Record the dialog reply and release the MATLAB wait when appropriate.

            if name == "apply", result = data; end
            uiresume(fig);
        end
    end

    function reply = choose(title,message,choices)
    %CHOOSE Ask the user for one of the supplied button choices.

        reply = string(prompt("choice",title,struct('Message',message,'Choices',{cellstr(choices)})));

        if isempty(reply), reply = "Cancel"; end
    end

    function id = chooseLabel(title,allowNew)
    %CHOOSELABEL Choose an existing label or create a label when the caller permits it.

        labels = project.Labels.labels();

        % Build the form field definitions that will be sent to the browser.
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
    %LABELSELECTED Choose a label and assign it to the checked objects in the project.

        id = chooseLabel("Label selected objects",false);

        if id == "", return; end
        for image = reshape(imagesIn("Project"),1,[])
            image.setObjectLabels(image.SelectedObjectIDs,id);
        end
        publishLabels();
    end

    function applyPropertyFilters(action)
    %APPLYPROPERTYFILTERS Apply property-based selection, labeling, or deletion after reviewing the matching IDs.

        names = oops.model.ObjectMeasurements.plottableNames(project);
        labels = oops.model.ObjectMeasurements.labels(names,project);
        titles = struct('selectProperty',"Select by property",'labelProperty',"Label by property", ...
            'deleteProperty',"Delete by property");
        % Collect the reviewed property conditions before matching objects.
        filters = prompt("filters",titles.(action),struct( ...
            'Names',{cellstr(names)},'Labels',{cellstr(labels)}));
        if isempty(filters), return; end
        images = imagesIn("Project");
        [ids,count] = oops.app.objects.filterObjectIDs(images,filters);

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
    %CLUSTEROBJECTS Build an eligible feature matrix and open the clustering review dialog.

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
        %CLUSTEREVENT Preview a clustering result or assign its reviewed clusters to labels.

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

                        % Resolve the model scope associated with this browser action.
                        scope = string(data.Scope);
                        images = imagesIn(scope);
                        [values,ids,groupNames] = oops.app.objects.clusteringData(images,scope == "Checked",options.Features);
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
    %EXPORTIMAGES Collect export recipes and a destination before running the image exporter.

        types = ["average-intensity","mask","order","azimuth","auxiliary-individual","channels", ...
            "intensity-weighted-order","intensity-weighted-azimuth","azimuth-order-intensity-hsv"];
        labels = ["Average intensity","Mask","Order","Azimuth","Individual auxiliary channels","Channels", ...
            "Intensity-weighted order","Intensity-weighted azimuth","Azimuth-order-intensity HSV"];
        requested = prompt("image-export","Export images",struct( ...
            'Names',{cellstr(types)},'Labels',{cellstr(labels)}));
        if isempty(requested), return; end
        % Collect the ordered rows for the current operation or reply.
        rows = requested.Recipes(:);
        recipes = table(string({rows.ImageType})',string({rows.Format})', ...
            string({rows.Scaling})',string({rows.AutoMethod})', ...
            VariableNames=["ImageType","Format","Scaling","AutoMethod"]);
        recipes.ApplyMask = reshape(logical([rows.ApplyMask]),[],1);
        options = struct('Recipes',recipes,'ImageFolders',requested.ImageFolders);

        % Use the directory selected by the user for this file operation.
        folder = oops.app.window.withDialogFocus(fig,@uigetdir,pwd,'Export images');

        if isequal(folder,0), return; end
        [progress,cleaner] = browserProgress("Exporting images"); %#ok<NASGU>
        oops.export.Exporter.exportImages(project,string(folder),options, ...
            ResolveCollision=@exportCollision,Progress=progress);
    end

    function action = exportCollision(count)
    %EXPORTCOLLISION Resolve existing-file collisions before the export starts writing.

        action = lower(choose("Existing export files", ...
            sprintf('%d export destination(s) already exist.',count),["Cancel","Skip","Overwrite"]));
    end

    function settings = currentSettings()
    %CURRENTSETTINGS Return project settings when a project is open, or the app defaults otherwise.

        settings = appSettings;

        if ~isempty(project), settings = project.Settings; end
    end

    function editTheme(parts)
    %EDITTHEME Apply a preset or open the editor for a custom set of theme roles.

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
        %RESTOREPREVIEW Restore the committed theme if a live preview was canceled.

            if isempty(values), applyTheme(selection.resolve()); end
        end

        function data = themePayload()
        %THEMEPAYLOAD Send each shared theme role, its resolved value, and its override state.

            theme = matlabx.ui.themes.Registry.get(draft.ThemeID,draft.Overrides);
            colors = theme.HTMLColors;

            % Collect the ordered names used to label or address the returned values.
            names = string(fieldnames(colors));

            % Build the form field definitions that will be sent to the browser.
            fields = cell(1,numel(names));

            for k = 1:numel(names)
                % Read the stable property name or the display name required by this
                % operation.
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
        %THEMEEVENT Validate changes to the draft theme and preview or commit the resulting palette.

            switch event
                case "theme"
                    draft.ThemeID = string(data);
                case "preview"
                    % Read the stable property name or the display name required by this
                    % operation.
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
    %APPLYTHEME Apply figure styling in MATLAB and send the HTML color roles to the browser.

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
    %COMPOSITELIMITS Replace one display range in the cached parameters for a composite.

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

        % Resolve the parent image used to validate the request and locate its data.
        image = project.ActiveImage;

        % Read the pane’s cached pixels and frame metadata before answering this request.
        cached = frames(request.pane);

        % A scalar preview requests one plane. An RGB preview requests its three
        % components. A composite uses its named source planes.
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
                % Collect the ordered names used to label or address the returned values.
                names = {'Scalar'};
            elseif rasterPreview
                names = {'Red','Green','Blue'};
            else
                planes = cached.CompositeInputs.Planes;
                names = fieldnames(planes);
                names = names(~structfun(@isempty,planes));
            end

            % Read the full-resolution image dimensions rather than the dimensions of the
            % displayed preview.
            [width,height] = deal(cached.Frame.SourceSize(1),cached.Frame.SourceSize(2));

            % Budget the unencoded payload using the class sent for each plane.
            if rasterPreview
                bytesPerPixel = 3;
            elseif scalarPreview
                sample = oops.app.html.image.scalarDisplaySamples(cached.Pixels(1),cached.Key);
                info = whos('sample');
                bytesPerPixel = info.bytes;
            else
                bytesPerPixel = 0;

                for k = 1:numel(names)
                    values = planes.(names{k});
                    sample = oops.app.html.image.scalarDisplaySamples(values(1),cached.Key);
                    info = whos('sample');
                    bytesPerPixel = bytesPerPixel + info.bytes;
                end
            end

            % Compute how many complete image rows fit in the raw payload budget.
            rowsPerBlock = max(1,floor(256*1024/(bytesPerPixel*width)));

            % Limit the last block to the rows that remain in the image.
            rows = request.row:min(height,request.row+rowsPerBlock-1);

            % Collect each named plane for just these rows before encoding it for the
            % bridge.
            block = struct();

            for k = 1:numel(names)
                % Read the stable property name or the display name required by this
                % operation.
                name = names{k};

                if scalarPreview
                    samples = oops.app.html.image.scalarDisplaySamples(cached.Pixels(rows,:),cached.Key);
                elseif rasterPreview
                    samples = im2uint8(cached.Pixels(rows,:,k));
                else
                    values = planes.(name);
                    samples = oops.app.html.image.scalarDisplaySamples(values(rows,:),cached.Key);
                end

                block.(name) = samples;
            end

            reply.Planes = oops.app.html.image.renderedPlanes(block,revision);
            reply.NextRow = rows(end)+1;
            reply.Height = height;
        end
        send("compositePrefetch",scalarText(reply));
    end

    function render(request)
    %RENDER Answer a pane request with the current plot, image frame, or temporary drag preview.

        response = emptyFrame(request);

        % The source ID distinguishes raw and derived images, object crops, and plots.
        sourceID = string(request.source);

        % Crop sources depend on the active object in addition to the active image.
        crop = startsWith(sourceID,"Crop");

        % Crops and single-object plots must match the current object revision.
        objectSource = crop || ismember(sourceID,["IntensityFit","MidlineScan"]);

        % Project-wide measurement plots use a separate revision from image content.
        measurementPlot = ismember(sourceID,["Scatterplot","Swarmplot","PolarHistogram"]);

        % Use the revision for the requested content when rejecting stale requests.
        sourceRevision = revision;

        if measurementPlot, sourceRevision = measurementRevision; end
        if isempty(project) || request.revision ~= sourceRevision || ~ismember(request.pane,1:numel(frames)) || ...
                (objectSource && request.objectRevision ~= objectRevision)
            send("frame",response);
            return;
        end

        % Look up the cached reply and plane used by the requesting viewport slot.
        index = request.pane;

        % Read the pane’s cached pixels and frame metadata before answering this request.
        cached = frames(index);

        % Compare the cached image, source, indices, and object revision before reusing
        % samples.
        samePlane = ~request.live && cached.Key == sourceID && cached.Token ~= 0 && ...
            ~isempty(project.ActiveImage) && cached.Frame.LinkKey == project.ActiveImage.ID && ...
            isequal(cached.Frame.Indices,reshape(double(request.indices),1,3)) && ...
            (~crop || cached.ObjectRevision == objectRevision);
        % A matching browser token confirms that the pane already holds this scalar plane.
        request.reuseScalar = samePlane && ~request.composite && ...
            isfield(request,'scalarToken') && cached.Token == request.scalarToken && ...
            (isfield(cached.Frame,'ScalarLimits') || isfield(cached.Frame,'ScalarPreview'));
        if request.reuseScalar, request.cachedPixels = cached.Pixels; end
        request.fullComposite = isfield(request,'fullComposite') && request.fullComposite;

        % Build a reusable key only for committed renders that send new data.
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

        % A live drag updates a preview from cached data. The normal path below stores the
        % committed frame and its metadata.
        if request.live
            cached = frames(index);

            if isfield(request,'segmentation')
                % Read the temporary algorithm parameter and the image ID being previewed.
                preview = request.segmentation;

                % Resolve the parent image used to validate the request and locate its data.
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

                        % Copy the committed recipe with the drag value for this preview.
                        recipe = image.SegmentationParameters.withParameter(string(preview.name),preview.value);

                        % Recompute candidate foreground pixels from the retained
                        % segmentation cache.
                        candidate = definition.PreviewFcn(image.Results.Segmentation,recipe);

                        % Apply the same object filtering used for a committed mask.
                        mask = oops.analysis.segment.filter(candidate,image.Results.AverageIntensity,recipe);
                        response = cached.Frame;
                        response.Request = request.request;
                        response = oops.app.html.image.encodeFrame(response,mask,cached.Map,[0 1],true);
                    end
                end
                send("frame",response);
                return;
            end

            % Convert the browser limit pair to a row for scaling the plane.
            limits = reshape(double(request.limits),1,[]);

            if cached.Token ~= 0 && cached.Key == sourceID && ...
                    (~objectSource || cached.ObjectRevision == objectRevision) && ...
                    isequal(cached.Frame.Indices,reshape(double(request.indices),1,[])) && ...
                    numel(limits) == 2 && all(isfinite(limits)) && limits(1) < limits(2)
                % Resolve the settings domain that owns this option.
                domain = string(request.domain);

                % Resolve the semantic channel used by this request.
                channel = string(request.channel);
                response = cached.Frame;
                response.Request = request.request;

                if ~isempty(cached.CompositeInputs) && cached.Frame.LinkKey == project.ActiveImage.ID && ...
                        (sourceID ~= "Channels" || request.composite)
                    % Copy the named planes and change only the display parameters
                    % affected by the drag.
                    inputs = cached.CompositeInputs;
                    inputs.Parameters = compositeLimits(inputs.Parameters,domain,channel,limits);

                    % Draw a capped RGB preview while the browser is still receiving full-
                    % resolution samples.
                    rgb = oops.render.compositeRGB(sourceID,inputs,256);
                    response = oops.app.html.image.encodeFrame(response,rgb,[],[],false);
                elseif ~isempty(cached.Map) && cached.Frame.DisplayDomain == domain && cached.Frame.DisplayChannel == channel
                    response = oops.app.html.image.encodeFrame(response,cached.Pixels,cached.Map,limits,true);
                end
            end
        elseif measurementPlot || ismember(sourceID,["IntensityFit","MidlineScan"])
            % Supply a pinned corrected stack only when the intensity fit needs its four
            % angles.
            corrected = [];

            if sourceID == "IntensityFit" && ~isempty(project.ActiveObject)
                corrected = objectStack();
            end

            response.Plot = scalarText(oops.app.html.plot.plotSpec(project,sourceID,corrected,@readAuxiliaryPlane));
            response.PlotKey = string(sourceRevision);

            if isfield(request,'plotRevision'), response.PlotKey = response.PlotKey + ":" + request.plotRevision; end
            if objectSource, response.PlotKey = response.PlotKey + ":" + objectRevision; end
        else
            % Pass a shared parent-coordinate crop bundle when drawing an object image.
            bundle = [];

            if crop && ~isempty(project.ActiveObject), bundle = prepareCrop(); end
            [response,pixels,map,compositeInputs] = oops.app.html.image.imageFrame(project,sourceID,request,response,bundle,@readAuxiliaryPlane);

            if ~isempty(pixels)
                % Give the new frame its own token before storing samples for later hover
                % or block requests.
                token = token+1;
                response.Token = token;

                % Keep the reply metadata in the pane cache. Drop encoded copies of pixels
                % that can be regenerated.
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
            % Read the numeric plane needed for this render, crop, or pixel query.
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

                if oops.analysis.midline.hasUsableMidline(object.Midline)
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
    %OBJECTSTACK Read the active image stack and pin it while object views need repeated crops.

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
    %RELEASEOBJECTSTACK Release the corrected stack pinned for the previous object image.

        if pinnedImage ~= "" && ~isempty(project) && ...
                project.CacheManager.isCorrectedPinned(pinnedImage,pinnedCalibration)
            project.CacheManager.releasePinnedCorrected();
        end

        pinnedImage = "";
        pinnedCalibration = strings(0,1);
    end

    function replyPixel(request)
    %REPLYPIXEL Read a pixel from the pane frame that requested the hover value.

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
            % Resolve the object model handle so later edits use its stable ID.
            object = project.ActiveObject;

            if isempty(object) || object.ID ~= string(data.object), return; end
            indices = object.PixelIdxList;
        elseif project.Settings.AzimuthDisplay.ObjectMask
            indices = find(image.Mask);
        else
            indices = true;
        end

        paths = oops.app.html.image.orientationPath(image,indices,project.Settings);
        style = project.Settings.AzimuthDisplay;
        send("orientationField",scalarText(struct('Key',string(data.key),'Paths',{paths}, ...
            'Width',style.LineWidth,'Alpha',style.LineAlpha)));
    end

    function editWorkspaceSetting(data)
    %EDITWORKSPACESETTING Apply a project setting through its existing setter.

        domain = string(data.domain);

        % Read the MATLAB property name from the requested setting or filter.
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
    %CONFIGUREPLOT Edit an object plot recipe and optionally display it in a modal.

        if nargin < 2, show = false; end
        % Resolve the object model handle so later edits use its stable ID.
        object = project.ActiveObject;

        if show && isempty(object), return; end
        if sourceID == "MidlineScan"
            % Choose the heading displayed above the current dialog or plot.
            title = "Midline scan";

            % Resolve the settings object used by this operation.
            settings = project.Settings.ObjectMidlineScan;

            if show && ~oops.analysis.midline.hasUsableMidline(object.Midline)
                % Build the status or confirmation text shown for the current operation.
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

        % Collect the ordered names used to label or address the returned values.
        names = string(fieldnames(draft));

        % Build the form field definitions that will be sent to the browser.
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
            % Build the data and layout specification consumed by the Plotly host.
            spec = oops.app.html.plot.plotSpec(project,sourceID,[],@readAuxiliaryPlane);
            runBrowserDialog("plot-view",title+" — "+object.Name,spec,@(~,~) uiresume(fig));
        end
    end

    function openObjectGallery()
    %OPENOBJECTGALLERY Browse fixed scopes while activation follows the open project.

        % Capture the image, group, and project scopes on open. Activating a gallery tile can then
        % change navigation without changing the collection being browsed.
        scopes = struct('Image',imagesIn("Image"),'Group',imagesIn("Group"), ...
            'Project',imagesIn("Project"));
        % Keep the handles for all thumbnail batches already sent to the dialog.
        shownObjects = oops.model.Object.empty(0,1);

        % Resolve the model scope associated with this browser action.
        scope = "Image";

        if isempty(scopes.Image) || isempty(scopes.Image.Objects), scope = "Group"; end
        if scope == "Group" && ~any(arrayfun(@(image) ~isempty(image.Objects),scopes.Group))
            scope = "Project";
        end
        runBrowserDialog("object-gallery","Object gallery",struct('Scope',scope),@galleryEvent);

        function galleryEvent(action,data)
        %GALLERYEVENT Supply a thumbnail batch or update the model for a gallery interaction.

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
                        [page,pageObjects] = oops.app.html.image.objectGalleryPage( ...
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
                    % Resolve the object model handle so later edits use its stable ID.
                    object = oops.model.internal.resolve(shownObjects,string(data.id));

                    if isempty(object), return; end
                    % Resolve the parent image used to validate the request and locate its
                    % data.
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

                    % Send the active object ID separately so highlights can update without
                    % regenerating thumbnails.
                    activeID = "";

                    if ~isempty(project.ActiveObject), activeID = project.ActiveObject.ID; end
                    emitDialog("state",struct('ActiveID',activeID,'ID',object.ID, ...
                        'Checked',ismember(object.ID,image.SelectedObjectIDs)));
            end
        end
    end

    function openIntensityMontage()
    %OPENINTENSITYMONTAGE Choose the four-plane montage settings and display the active object crop.

        methods = ["Data range","Light contrast","Medium contrast","Strong contrast","Zero to max"];

        % Describe the stack, scaling, and appearance controls used by the montage form.
        fields = {choiceField("Stack","Stack",["Corrected","Raw","Pixel-normalized"]), ...
            choiceField("Scaling","Scaling method",methods), ...
            choiceField("Appearance","Coloring",["Current LUT","Tint"]), ...
            menuField("Tint","Tint color",[1 1 1])};
        values = prompt("form","Intensity montage",struct('Fields',{fields},'Action',"Show"));

        if isempty(values), return; end
        % Resolve the object model handle so later edits use its stable ID.
        object = project.ActiveObject;

        if isempty(object), return; end
        [pixels,dividers,map,limits] = oops.app.objects.objectMontage(object,project.Settings,values);

        % Choose the heading displayed above the current dialog or plot.
        title = "Intensity montage — " + object.Name;

        % Build the data structure for this specific HTML event or dialog.
        payload = imageViewPayload(pixels,dividers,map,limits,title);
        scale = object.Parent.PixelSize;
        payload.Calibration = struct('Value',scale.X,'Unit',scale.UnitX);
        runBrowserDialog("image-view",title,payload,@(~,~) uiresume(fig));
    end

    function sendSummaries(requested)
    %SENDSUMMARIES Build summaries only while their sidebar is visible.

        members = {project,project.ActiveGroup,project.ActiveImage,project.ActiveObject};

        % Collect the ordered names used to label or address the returned values.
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
    %LABELOBJECTS Apply a label to stable object IDs, including objects outside the active image.

        id = string(data.id);
        label = project.Labels.getByID(id);

        if isempty(label), return; end
        images = imagesIn("Project");
        action = string(data.action);

        % Collect the target model members in the order reviewed by the user.
        targets = cell(size(images));

        for k = 1:numel(images)
            % Resolve the parent image used to validate the request and locate its data.
            image = images(k);

            if action == "apply"
                targets{k} = image.SelectedObjectIDs;
            else
                % Collect the objects in the requested scope in model order.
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
    %EDITPALETTE Choose the palette for a collection and optionally recolor its existing entries.

        kind = string(data.kind);

        if ~ismember(kind,["Group","Label"]), return; end
        palettes = project.Settings.Palettes;

        % Collect the ordered rows for the current operation or reply.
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
                % Collect the live model members eligible for this action.
                members = project.Groups;
            else
                members = project.Labels.labels();
                members = members(string({members.ID}) ~= "unlabeled");
            end

            for k = 1:numel(members)
                % Resolve the display color associated with this item.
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
    %SHOWSWARMSUMMARY Build a summary table from the exact groups currently plotted by the swarm.

        [~,names,series] = oops.app.html.plot.measurementPlot(project,struct(),true,true);
        label = oops.model.ObjectMeasurements.label(project.Settings.SwarmPlot.YVariable,project);
        [data,tsv] = oops.plot.groupSummaryData(names,label,series);
        runBrowserDialog("swarm-summary","Swarmplot summary statistics",tablePayload(data),@summaryEvent);

        function summaryEvent(event,~)
        %SUMMARYEVENT Copy or export the displayed summary table, or close the dialog.

            switch event
                case "copy"
                    clipboard('copy',char(tsv));
                    oops.Log.INFO("Copied summary statistics.");
                case "export"
                    [file,path] = oops.app.window.withDialogFocus(fig,@uiputfile, ...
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
    %INSPECTIMAGE Choose the active image property or metadata tree for inspection.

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
        % Resolve the chosen recent-file slot before showing a picker or saving the
        % outgoing project.
        % Read the saved path from the menu slot before showing any confirmation or file picker.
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
            [file,path] = oops.app.window.withDialogFocus(fig,@uigetfile,'*.oops.mat','Locate OOPS project');

            if ~isequal(file,0), openProject(string(fullfile(path,file)),filename); end
        end
    end

    function rememberProject(filename,replaced)
    %REMEMBERPROJECT Keep one entry per path in most-recent-first order.

        if nargin > 1, recentProjects(recentProjects == replaced) = []; end
        if filename == "", return; end
        % Resolve an existing file to its full path before checking the list for
        % duplicates.
        [found,attributes] = fileattrib(filename);

        if found, filename = string(attributes.Name); end
        recentProjects = [filename;recentProjects(recentProjects ~= filename)];
        recentProjects = recentProjects(1:min(end,recentLimit));
        saveRecentProjects();
    end

    function saveRecentProjects()
    %SAVERECENTPROJECTS Write the most-recent-first path list to preferences without interrupting project operations.

        try
            oops.Preferences.set("RecentProjects",recentProjects);
        catch exception
            oops.Log.WARN("Could not save recent projects: " + string(exception.message));
        end
    end

    function openProject(filename,replaced)
    %OPENPROJECT Choose a project file if needed, load it, and replace the active project after a successful read.

        if nargin < 1
            [file,path] = oops.app.window.withDialogFocus(fig,@uigetfile,'*.oops.mat','Open OOPS project');

            if isequal(file,0), return; end
            filename = string(fullfile(path,file));
        end

        if nargin < 2, replaced = ""; end
        if ~confirmClose(), return; end
        [next,resolution] = oops.app.project.openProjectFile(filename,@locateProjectSources,@browserProgress);

        if isempty(next), return; end
        rememberProject(next.SourcePath,replaced);
        replaceProject(next);

        if isfield(resolution,'Relinked') && ~isempty(resolution.Relinked)
            choose("Project sources relinked",sprintf('%d source(s) relinked. Save the project to retain their new paths.', ...
                numel(resolution.Relinked)),"Close");
        end
    end

    function folder = locateProjectSources(message,startFolder)
    %LOCATEPROJECTSOURCES Ask the user for a folder that may contain moved image sources.

        folder = "";

        if choose("Missing project sources",message+newline+ ...
                "Choose a folder to search recursively for moved files?",["Cancel","Choose Folder"]) ~= "Choose Folder"
            return;
        end

        % Collect the members identified by the checked or confirmed IDs.
        selected = oops.app.window.withDialogFocus(fig,@uigetdir,startFolder,'Locate project image files');

        if ~isequal(selected,0), folder = string(selected); end
    end

    function watchProjectState()
    %WATCHPROJECTSTATE Replace subscriptions so the controller listens only to the active project.

        delete(projectListeners);

        % Release subscriptions to the old project before attaching listeners to the new one.
        projectListeners = event.listener.empty();

        % Clear the cached count arrays. The next state publication recomputes them from the
        % model.
        membership = [];

        if isempty(project), return; end
        projectListeners(end+1) = addlistener(project,'DirtyStateChanged',@(~,~) dirtyStateChanged());

        for eventName = ["GroupAdded","GroupRemoved","ImagesAdded","ImagesRemoved","ObjectsChanged"]
            projectListeners(end+1) = addlistener(project,char(eventName),@(~,~) invalidateMembership()); %#ok<AGROW>
        end

        projectListeners(end+1) = addlistener(project,'NavigationChanged',@(~,evt) checkSelection(evt));
    end

    function invalidateMembership()
    %INVALIDATEMEMBERSHIP Discard cached project counts after a membership or selection change.

        % Clear the cached count arrays. The next state publication recomputes them from the
        % model.
        membership = [];
    end

    function checkSelection(event)
    %CHECKSELECTION Invalidate checked-object totals only for the relevant model event.

        if event.Name == "SelectedObjectIDs", invalidateMembership(); end
    end

    function counts = membershipCounts()
    %MEMBERSHIPCOUNTS Count objects and images by group and determine whether the project can be saved.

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

        % Return the cached totals shared by the footer, tree commands, and menu availability.
        counts = membership;
    end

    function updateDirtyTitle()
    %UPDATEDIRTYTITLE Append an asterisk to the figure title while the project has unsaved changes.

        if isempty(project) || ~isvalid(fig), return; end
        % Use an empty title suffix until the model reports unsaved edits.
        suffix = "";

        if project.HasUnsavedChanges, suffix = "*"; end
        % Choose the heading displayed above the current dialog or plot.
        title = "OOPS — " + project.Name + suffix;

        if string(fig.Name) ~= title, fig.Name = title; end
    end

    function dirtyStateChanged()
    %DIRTYSTATECHANGED Refresh dirty indicators when the project emits an unsaved-state change.

        updateDirtyTitle();

        if ready && ~isempty(project), send("dirtyState",project.HasUnsavedChanges); end
    end

    function replaceProject(next)
    %REPLACEPROJECT Release outgoing state, listen to the new project, and publish its initial views.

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

        % Resolve the settings object used by this operation.
        settings = currentSettings();
        applyTheme(settings.Theme.resolve());
        publish(true);
    end

    function saved = saveProject(forcePicker)
    %SAVEPROJECT Resolve the output path, save the snapshot, and refresh the title and recent list.

        saved = false;

        if ~browser.Data.CanSave, return; end
        if forcePicker || project.SourcePath == ""
            [file,path] = oops.app.window.withDialogFocus(fig,@uiputfile,'*.oops.mat','Save OOPS project',project.Name+".oops.mat");

            if isequal(file,0), return; end
            % Combine the chosen filename and folder into the project snapshot destination.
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
    %CONFIRMCLOSE Ask how to handle unsaved edits before replacing or closing the current project.

        accepted = true;

        if ~isempty(project) && project.HasUnsavedChanges && browser.Data.CanSave
            reply = choose("Unsaved changes","Save changes to this project?",["Cancel","Discard","Save"]);
            accepted = reply == "Discard" || (reply == "Save" && saveProject(false));
        end
    end

    function closeWindow(~,~)
    %CLOSEWINDOW Close the main figure after its modal and unsaved-change checks.

        if ~isempty(dialogHandler), return; end
        if confirmClose(), delete(fig); end
    end

    function appendLog(~,event)
    %APPENDLOG Send a new logger entry after the browser log console is ready.

        if ready && isvalid(browser), send("logEntry",matlabx.ui.html.logRecord(event.Entry)); end
    end

    function send(name,data)
    %SEND Publish a named event to the live HTML component.

        if isvalid(browser), sendEventToHTMLSource(browser,name,data); end
    end

    function release(~,~)
    %RELEASE Detach listeners, release cached planes, and delete session-owned model handles.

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
    % Keep the internal field name, visible label, and selectable values separate in the form
    % payload.
    field = struct('Name',name,'Label',label,'Value',value,'Labels',{labels},'Choices',{choices});
end

function field = choiceField(name,label,choices)
%CHOICEFIELD Construct a form control whose initial value is the first choice.

    field = menuField(name,label,choices(1),cellstr(choices),cellstr(choices));
end

function label = spacedName(name)
%SPACEDNAME Insert spaces between the words of a MATLAB property name for display.

    label = regexprep(name,'([a-z])([A-Z])','$1 $2');
end

function result = imageViewPayload(pixels,dividers,map,limits,title)
%IMAGEVIEWPAYLOAD Encode the montage and convert its half-pixel divider edges to an SVG path.

    result = oops.app.html.image.encodeFrame(struct(),pixels,map,limits,false);
    result.Title = title;
    result.SourceSize = [size(pixels,2),size(pixels,1)];

    % Convert half-pixel edges from MATLAB coordinates to the SVG viewbox.
    % Convert from MATLAB half-pixel edges to zero-based SVG coordinates.
    points = dividers-0.5;

    % Each divider occupies two rows followed by one NaN separator. Gather the starting row of
    % each segment.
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

    % Collect the ordered rows for the current operation or reply.
    rows = cell(1,height(values));

    for k = 1:height(values)
        % Resolve the current record in the table or list.
        row = table2cell(values(k,:));
        rows{k} = cellfun(@statusCell,row,'UniformOutput',false);
    end

    data = struct('Headers',{cellstr(headers)},'Rows',{rows});
end

function value = statusCell(value)
%STATUSCELL Format one summary-table value as text for transport to the browser.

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
%EMPTYFRAME Initialize the reply envelope before resolving a requested image or plot.

    data = struct('Pane',request.pane,'Request',request.request,'Message',"",'Title',"", ...
        'PNG',"",'Counts',[1 1 1],'Indices',[1 1 1],'Token',0, ...
        'SourceSize',[],'Origin',[0 0],'LinkKey',"",'Plot',[],'PlotKey',"");
end

function out = items(values)
%ITEMS Extract the stable IDs and display names needed by a list.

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
%TOGGLEID Toggle a stable ID in the checked list while preserving existing order.

    if ismember(id,ids)
        ids(ids == id) = [];
    else
        ids(end+1,1) = id;
    end
end

function out = presets()
%PRESETS Convert view definitions to browser layout IDs and ordered pane sources.

    definitions = oops.app.html.viewPresets();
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
%SOURCES List image, crop, and plot choices for the pane source dropdown.

    images = oops.render.imageSources();
    ids = ["IntensityFit","MidlineScan","Scatterplot","Swarmplot","PolarHistogram", ...
        "CropCorrected","CropOrder","CropMask","CropAzimuth"];
    labels = ["Intensity fit","Midline scan","Scatterplot","Swarmplot","Polar histogram", ...
        "Object corrected","Object order","Object mask","Object azimuth"];
    out = [images,struct('ID',cellstr(ids),'Label',cellstr(labels))];
end

function [total,checked] = countObjects(images)
%COUNTOBJECTS Count all objects and checked objects over the supplied images.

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
%EMPTYPLANE Initialize one pane cache before it has a frame or source pixels.

    plane = struct('Token',0,'Pixels',[],'Map',[],'Key',"",'ObjectRevision',0,'Frame',[],'CompositeInputs',[]);
end

function value = emptyMask()
%EMPTYMASK Initialize the mask cache before it has an owner or encoded pixels.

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
