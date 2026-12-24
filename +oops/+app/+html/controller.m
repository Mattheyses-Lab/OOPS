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

    % Cache the full-image mask raster separately from the object crop mask.
    imageMask = oops.app.html.image.emptyMask();
    renderer = oops.app.html.image.renderSession(@renderContext,@send);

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

    % Active pane gallery session, scoped to its browser mount ID.
    paneGallery = [];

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
                    renderer.publishCropLayers();
                case "objectViews"
                    renderer.setObjectViews(logical(data));
                case "channelView"
                    renderer.setChannelView(logical(data));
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
                case "paneGallery"
                    updatePaneGallery(data);
                case "segmentationEdit"
                    editSegmentation(data);
                case "render"
                    renderer.render(data);
                case "compositePrefetch"
                    renderer.prefetch(data);
                case "pixel"
                    renderer.replyPixel(data);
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
                        result = oops.app.html.image.displayEditor(project,data,renderer.readAuxiliaryPlane);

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
                            renderer.invalidateReply();
                            renderer.invalidateCrop(false);
                            result.LimitsChanged = true;
                            result.ImageID = string(data.image);
                            result.ChannelID = string(data.channel);
                            result.ModeChanged = action == "mode" || (action == "adjust" && isfield(data.value,'Mode'));
                            result.AppearanceChanged = result.ModeChanged || ismember(action,["color","lut"]) || ...
                                (action == "adjust" && (isfield(data.value,'Color') || isfield(data.value,'LUT')));
                            if result.Available && ~result.AppearanceChanged
                                renderer.updateLimits(result);
                            end
                        end
                        send("displayEditor",oops.app.html.scalarText(result));

                        if result.Domain == "Intensity" && ...
                                (action == "color" || (action == "adjust" && isfield(data.value,'Color')))
                            % Resolve the semantic channel used by this request.
                            channel = project.Channels.findByID(string(data.channel));

                            if ~isempty(channel), send("channelAppearance",oops.app.html.scalarText(collectionItems(channel,false))); end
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
                response = oops.app.html.image.emptyFrame(data);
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

    function publish(renderChanged,displayChanged,geometryChanged,refreshMeasurementPlots,navigationOnly)
    %PUBLISH Build the browser state snapshot and invalidate only the requested caches.

        if nargin < 2, displayChanged = renderChanged; end
        if nargin < 3, geometryChanged = renderChanged; end
        if nargin < 4, refreshMeasurementPlots = renderChanged; end
        if nargin < 5, navigationOnly = false; end
        if refreshMeasurementPlots, measurementRevision = measurementRevision+1; end
        if displayChanged, displayRevision = displayRevision+1; end
        if renderChanged
            revision = revision+1;
            renderer.invalidateFrames();
        end

        % Build a complete snapshot even when there is no open project. The browser can
        % then clear old rows and disable commands.
        hasProject = ~isempty(project);

        % Resolve the settings object used by this operation.
        settings = currentSettings();

        % Navigation carries the active context, revisions, and rows for the active group
        % and image. Catalogs and settings are sent only with a full workspace snapshot.
        data = struct('NavigationOnly',navigationOnly,'Revision',revision, ...
            'DisplayRevision',displayRevision,'GeometryRevision',geometryRevision, ...
            'ObjectRevision',objectRevision,'PlotScopeRevision',plotScopeRevision, ...
            'MeasurementRevision',measurementRevision,'OrientationRevision',orientationRevision, ...
            'GroupID',"",'ImageID',"",'ObjectID',"",'PrimaryChannelID',"", ...
            'Images',[],'Objects',[],'CheckedImages',[],'CheckedObjects',[], ...
            'DisplayChannels',[],'OrientationAvailable',false,'Location',"No active image");

        if ~navigationOnly
            % Include the static catalogs and empty project fields on launch and full updates.
            data.HasProject = hasProject;
            data.ProjectID = "";
            if hasProject, data.ProjectID = project.ID; end
            data.Name = "No project";
            data.CanSave = false;
            data.Presets = presetCatalog;
            data.RecentProjects = cellstr(recentProjects);
            data.Themes = themeItems;
            data.ThemeID = settings.Theme.ThemeID;
            data.ThemeCustom = ~isempty(fieldnames(settings.Theme.Overrides));
            data.SourcePath = "";
            data.Dirty = false;
            data.Version = oops.Info.Version;
            data.ImageCount = 0;
            data.HasImages = false;
            data.ProjectObjectCount = 0;
            data.ProjectCheckedCount = 0;
            data.GroupObjectCount = 0;
            data.GroupCheckedCount = 0;
            data.Sources = sourceCatalog;
            data.Groups = [];
            data.Labels = [];
            data.LabelID = "";
            data.CheckedLabels = [];
            data.Channels = [];
            data.AuxiliaryChannelIDs = strings(1,0);
            data.PlotSettings = struct();
            data.PlotVariables = [];
            data.CheckedGroups = [];
            data.Calibrations = [];
        end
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
        data.LabelID = project.Labels.ActiveLabelID;
        data.CheckedLabels = project.Labels.SelectedLabelIDs;
        data.CheckedGroups = project.SelectedGroupIDs;
        data.DisplayChannels = items(displayChannels(project,image));

        if ~navigationOnly
            data.Groups = collectionItems(project.Groups,false);

            for k = 1:numel(project.Groups)
                data.Groups(k).CalibrationIDs = project.Groups(k).CalibrationIDs;
            end

            data.Calibrations = items(project.Calibrations);
            data.Labels = collectionItems(project.Labels.labels(),true);

            % Send the stable measurement IDs and their readable labels for plot controls.
            variables = oops.model.ObjectMeasurements.plottableNames(project);

            % Collect the ordered names used to label or address the returned values.
            names = oops.model.ObjectMeasurements.labels(variables,project);
            data.PlotVariables = arrayfun(@(k) struct('ID',variables(k),'Name',names(k)),1:numel(variables));
            data.PlotSettings = oops.app.html.scalarText(workspaceSettings(settings));

            % Read the channel registry once for the channel tree and auxiliary component
            % list.
            definitions = project.Channels.Channels;
            data.Channels = collectionItems(definitions,false);
            data.AuxiliaryChannelIDs = [definitions([definitions.IsAuxiliary]).ID];
        end

        if ~isempty(group)
            data.GroupID = group.ID;
            data.Images = items(group.Images);
            data.CheckedImages = group.SelectedImageIDs;
            data.Location = group.Name;
        end

        % Collect changed layer data separately from the main state snapshot to avoid
        % resending masks and SVG paths.
        layerPatch = [];

        renderer.updateImage(image);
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
                imageMask = renderer.cacheMask(imageMask,image.ID,image.Mask);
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
                renderer.clearCropLayers();
            end
        else
            imageLayers = [];
            renderer.clearCropLayers();
        end

        if ~isempty(object)
            data.ObjectID = object.ID;
            data.Location = data.Location + " › " + object.Name;
        end

        data.Segmentation = oops.app.html.scalarText(segmentationSnapshot(settings.Segmentation,image));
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
                    project.setSelectedGroups(oops.app.html.toggleID(project.SelectedGroupIDs,id));
                else
                    project.setActiveGroup(id);
                    reconcile();
                end
            case "label"
                if toggle
                    project.Labels.setSelectedByID(oops.app.html.toggleID(project.Labels.SelectedLabelIDs,id));
                else
                    project.Labels.setActiveByID(id);
                end

                plotScopeRevision = plotScopeRevision+1;
            case "image"
                if ~toggle && id == oldImageID, return; end
                % Resolve the group that owns the requested images or settings.
                group = project.ActiveGroup;

                if toggle
                    group.setSelectedImages(oops.app.html.toggleID(group.SelectedImageIDs,id));
                else
                    project.setActiveImage(id);
                    reconcile();
                end
            case "object"
                if isempty(image) || (isfield(data,'image') && string(data.image) ~= image.ID), return; end
                if toggle
                    image.setSelectedObjects(oops.app.html.toggleID(image.SelectedObjectIDs,id));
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
        publish(changed,changed,false,false,true);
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
        send("imageLayers",oops.app.html.scalarText(struct('ImageID',imageLayers.ImageID, ...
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
                send("boundaryColors",oops.app.html.scalarText(struct('ImageID',imageLayers.ImageID, ...
                    'Revision',geometryRevision,'BoundaryRevision',boundaryRevision,'Changes',{changes})));
            end
        end

        renderer.invalidateReply();
        publish(false,false,false,true);
    end

    function publishObjectState(moved,selectionChanged)
    %PUBLISHOBJECTSTATE Update bookmarks without invalidating unrelated frames.

        image = project.ActiveImage;

        if isempty(image), return; end
        if moved
            objectRevision = objectRevision+1;
            renderer.invalidateCrop(true);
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
        send("objectState",oops.app.html.scalarText(data));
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

                % Bind the editor to the current project and its modal callbacks.
                ui = dialogUI();
                edit = @(title,original,actions) oops.app.html.collectionDraft(title,original,actions,project,fig,ui);
                if oops.app.project.manageProjectCollection(project,kind,edit,@confirmCollectionDraft)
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
            case {"importPolarization","importCalibration","importAuxiliary","importMasks"}
                oops.app.html.importImages(id,project,fig,dialogUI());
            case "labelSelected"
                labelSelected();
            case {"selectProperty","labelProperty","deleteProperty"}
                applyPropertyFilters(parts(1));
            case "cluster"
                clusterObjects();
            case "summary"
                [progress,cleaner] = browserProgress("Exporting summary tables"); %#ok<NASGU>
                oops.app.export.summaryTables(project,Owner=fig,Progress=progress);
            case "images"
                oops.app.export.images(project,fig,@prompt,@choose,@browserProgress);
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
                status.Summary.AuxiliaryPlaneMiB = renderer.auxiliaryMiB();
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
        send("openWorkspaceDialog",oops.app.html.scalarText(struct('ID',id,'Kind',kind,'Title',title,'Payload',payload)));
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

        send("menuProgress",oops.app.html.scalarText(struct('Title',title,'Message',message,'Fraction',fraction)));
        drawnow limitrate nocallbacks
    end

    function emitDialog(name,payload)
    %EMITDIALOG Send a reply only to the modal whose callback issued it.

        send("workspaceDialogReply",oops.app.html.scalarText(struct('ID',dialogID,'Event',name,'Payload',payload)));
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
                    if ~isempty(project.ActiveGroup) && item == project.ActiveGroup, renderer.releaseObjectStack(); end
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
                if ismember(project.ActiveGroupID,targets), renderer.releaseObjectStack(); end
                for group = reshape(members,1,[])
                    images = group.Images;
                    project.removeGroup(group);
                    delete(images);
                    delete(group);
                end
            case "image"
                if ismember(project.ActiveGroup.ActiveImageID,targets), renderer.releaseObjectStack(); end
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

    function ui = dialogUI()
    %DIALOGUI Supply application workflows with this workspace’s modal and update callbacks.

        ui = struct('progress',@browserProgress,'prompt',@prompt,'choose',@choose, ...
            'openDialog',@runBrowserDialog,'emitDialog',@emitDialog, ...
            'send',@send,'publish',@publish,'reconcile',@reconcile);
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
        send("theme",oops.app.html.scalarText(matlabx.ui.html.themeData(theme)));
    end

    function [current,frameRevision,cropRevision,layerRevision,plotRevision,scopeRevision] = renderContext()
    %RENDERCONTEXT Return the project and revisions used to validate frame requests.

        current = project;
        frameRevision = revision;
        cropRevision = objectRevision;
        layerRevision = geometryRevision;
        plotRevision = measurementRevision;
        scopeRevision = plotScopeRevision;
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
        send("orientationField",oops.app.html.scalarText(struct('Key',string(data.key),'Paths',{paths}, ...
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
            send("plotSetting",oops.app.html.scalarText(struct('Domain',domain,'Settings',options.toStruct(),'Rejected',true)));
            return;
        end

        if domain == "AzimuthDisplay"
            orientationRevision = orientationRevision+1;
            publish(false,false,false);
        elseif domain == "ObjectSelection"
            publish(false,false,false);
        else
            renderer.invalidateReply();
            send("plotSetting",oops.app.html.scalarText(struct('Domain',domain,'Settings',options.toStruct())));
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
        renderer.invalidateReply();

        if sourceID == "IntensityFit", domain = "ObjectIntensityProfile"; else, domain = "ObjectMidlineScan"; end
        send("plotSetting",oops.app.html.scalarText(struct('Domain',domain,'Settings',settings.toStruct())));

        if show
            % Build the data and layout specification consumed by the Plotly host.
            spec = oops.app.html.plot.plotSpec(project,sourceID,[],renderer.readAuxiliaryPlane);
            runBrowserDialog("plot-view",title+" — "+object.Name,spec,@(~,~) uiresume(fig));
        end
    end

    function openObjectGallery()
    %OPENOBJECTGALLERY Host the shared gallery in an in-window dialog.

        [scope,handle] = gallerySession(@emitDialog);
        runBrowserDialog("object-gallery","Object gallery",struct('Scope',scope),@receive);

        function receive(action,data)
            if action == "cancel"
                uiresume(fig);
            else
                previousImage = project.ActiveImage;
                previousGroup = project.ActiveGroupID;
                handle(action,data);
                if action == "activate"
                    emitDialog("navigation",struct( ...
                        'ImageChanged',~isequal(previousImage,project.ActiveImage), ...
                        'GroupChanged',previousGroup ~= project.ActiveGroupID));
                end
            end
        end
    end

    function updatePaneGallery(data)
    %UPDATEPANEGALLERY Route requests only to the current gallery mount.

        sessionID = data.session;
        action = string(data.action);

        if action == "open"
            [scope,handle] = gallerySession(@emit);
            paneGallery = struct('ID',sessionID,'Handle',handle);
            emit("open",struct('Scope',scope));
        elseif ~isempty(paneGallery) && paneGallery.ID == sessionID
            if action == "close"
                paneGallery = [];
            else
                paneGallery.Handle(action,data.payload);
            end
        end

        function emit(name,payload)
            send("paneGallery",oops.app.html.scalarText(struct( ...
                'Session',sessionID,'Event',name,'Payload',payload)));
        end
    end

    function [scope,handle] = gallerySession(emit)
    %GALLERYSESSION Share scope, pagination, and selection rules between both gallery hosts.

        % Use the current image and group to choose the initial scope. Page requests
        % resolve the scope again so they follow subsequent navigation.
        image = project.ActiveImage;
        groupImages = imagesIn("Group");
        % Keep the handles for all thumbnail batches already sent to the dialog.
        shownObjects = oops.model.Object.empty(0,1);

        % Resolve the model scope associated with this browser action.
        scope = "Image";

        if isempty(image) || isempty(image.Objects), scope = "Group"; end
        if scope == "Group" && ~any(arrayfun(@(image) ~isempty(image.Objects),groupImages))
            scope = "Project";
        end
        handle = @galleryEvent;
        order = [];
        orderKey = "";

        function galleryEvent(action,data)
        %GALLERYEVENT Supply a thumbnail batch or update the model for a gallery interaction.

            switch action
                case "page"
                    source = string(data.source);
                    scopeID = string(data.scope);

                    if ~ismember(scopeID,["Image","Group","Project"]) || ...
                            ~ismember(source,["AverageIntensity","Order","Azimuth","Mask"])
                        return;
                    end
                    try
                        images = imagesIn(scopeID);
                        images = images(isvalid(images));
                        groupBy = "None";
                        if isfield(data,'groupBy'), groupBy = string(data.groupBy); end
                        valid = groupBy == "None" || groupBy == "Label" || ...
                            (groupBy == "Group" && scopeID == "Project") || ...
                            (groupBy == "Image" && scopeID ~= "Image");
                        if ~valid, return; end

                        key = scopeID + ":" + groupBy;
                        reset = isempty(order) || key ~= orderKey || ...
                            (isfield(data,'reset') && data.reset);
                        if reset
                            order = oops.app.html.image.objectGalleryOrder(images,project,groupBy,scopeID);
                            orderKey = key;
                        end

                        [page,pageObjects] = oops.app.html.image.objectGalleryPage( ...
                            images,project,source,data.page,order);
                        if reset, page.Sections = order.Sections; end
                        if reset || (isfield(data,'jump') && data.jump)
                            shownObjects = pageObjects;
                        elseif ~isfield(data,'refresh') || ~data.refresh
                            shownObjects = [shownObjects;pageObjects];
                        end

                        page.Request = data.request;
                        emit("page",page);
                    catch exception
                        oops.Log.EXCEPTION(exception);
                        emit("pageError",struct('Request',data.request,'Message',exception.message));
                    end
                case {"activate","check"}
                    % Resolve the object model handle so later edits use its stable ID.
                    shownObjects = shownObjects(isvalid(shownObjects));
                    object = oops.model.internal.resolve(shownObjects,string(data.id));

                    if isempty(object) || ~isvalid(object), return; end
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
                    emit("state",struct('ActiveID',activeID,'ID',object.ID, ...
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
        send("summaries",oops.app.html.scalarText(data));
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
        send("inspector",oops.app.html.scalarText(struct('Title',title,'Nodes',{nodes})));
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

        renderer.reset();
        paneGallery = [];
        displayReads = struct();
        imageLayers = [];

        if ownsProject, delete(project); end
        project = next;
        watchProjectState();
        ownsProject = true;
        imageMask = oops.app.html.image.emptyMask();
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

        renderer.releaseObjectStack();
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
        "CropCorrected","CropOrder","CropMask","CropAzimuth","ObjectGallery"];
    labels = ["Intensity fit","Midline scan","Scatterplot","Swarmplot","Polar histogram", ...
        "Object corrected","Object order","Object mask","Object azimuth","Object gallery"];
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
