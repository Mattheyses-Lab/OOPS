% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef GUI < handle
%GUI First OOPS controller: navigation, settings, two viewers, and session logging.
% The model owns ID state; this controller interprets it and owns all graphics.

    properties (SetAccess=private)
        Project (:,1) oops.model.Project = oops.model.Project.empty(0,1)
        Settings (:,1) oops.config.Settings = oops.config.Settings.empty(0,1)
        Fig (:,1) matlab.ui.Figure = matlab.ui.Figure.empty(0,1)
        SettingsAccordion
        GroupsTree
        ImagesTree
        ObjectsTree
        LabelsTree
        CommandRouter matlabx.ui.interaction.CommandRouter
        SummaryTabs
        SummaryTable
        LeftViewer
        RightViewer
        LeftPlotAxes matlabx.ui.axes.PlotAxes
        RightPlotAxes matlabx.ui.axes.PlotAxes
        ObjectViewerGrid
        ObjectNavigationGrid
        ObjectViewerPanels
        ObjectViewers cell = {}
        ObjectViewerBoundaryContents cell = {}
        ObjectViewerBoundaryTools cell = {}
        ObjectViewerOrientationFields cell = {}
        ObjectViewerOrientationTools cell = {}
        ObjectViewerMidlineContents cell = {}
        ObjectViewerMidlineTools cell = {}
        OrientationFields cell = {}
        OrientationFieldTools cell = {}
        ObjectBoundaryCollections cell = {}
        ScatterRenderer matlabx.ui.axes.plot.ScatterRenderer
        SwarmRenderer oops.plot.SwarmRenderer
        PolarHistogramRenderer oops.plot.PolarHistogramRenderer
        ViewerPanels
        LogTextArea
        ColormapTree
        ColormapDomain
        ColormapChannel
        ColormapMode
        ColormapColor
        ColormapPreview
        ColormapTypeLabel
        ColormapChannelLabel
        ColormapModeLabel
        ColormapAppearanceLabel
        SettingsUI struct = struct()
        SegmentationUI struct = struct()
        DisplayLimitUI struct = struct()
        ImageInfoWindow
        RuntimeStatusWindow
    end

    properties (Access=private)
        Grid
        LeftPane
        CenterPane
        RightPane
        Footer
        FooterLocation
        FooterPath
        FooterCounts
        LeftPaneWidth (1,1) double = 300
        AccordionControlWidth (1,1) double = 130
        RightPaneWidth (1,1) double = 0
        ObjectNavigationButtonSize (1,1) double = 28
        ObjectLabelButtons cell = {}
        FooterHeight (1,1) double = 28
        ObjectPlotGrid
        ObjectPlotPanels
        ObjectPlotHosts cell = {}
        ObjectPlotKey (1,1) string = ""
        ViewerGrids cell = {}
        Listeners event.listener = event.listener.empty()
        Logger
        UICal
        OwnsProject (1,1) logical = false
        OwnsLogger (1,1) logical = false
        Refreshing (1,1) logical = false
        SyncingOverlays (1,1) logical = false
        ApplyingLabelRegistryBatch (1,1) logical = false
        Resizing (1,1) logical = false
        Processing (1,1) logical = false
        MenuUI struct = struct()
        ApplyingGUITheme (1,1) logical = false
        Closing (1,1) logical = false
        ViewerKeys (1,2) string = ["",""]
        PanelContentNames (1,2) string = ["",""]
        CommittingPlotAxesSettings (1,1) logical = false
        ObjectViewerKey (1,1) string = ""
        LabelHotkeys (1,:) string = string.empty(1,0)
        ViewerListeners event.listener = event.listener.empty()
        AccordionListeners event.listener = event.listener.empty()
        SyncingViewerDisplay (1,1) logical = false
        ObjectsTreeDirty (1,1) logical = true
    end

    methods

        function handles = graphicsHandles(obj)
        %GRAPHICSHANDLES Return live GUI handles for interactive inspection.
        % Resize and view changes may reapply the controller's layout settings.

            handles = struct();
            handles.Figure = obj.Fig;
            handles.Grid = obj.Grid;
            handles.LeftPane = obj.LeftPane;
            handles.CenterPane = obj.CenterPane;
            handles.RightPane = obj.RightPane;
            handles.Footer = obj.Footer;
            handles.SettingsAccordion = obj.SettingsAccordion;
            handles.SettingsUI = obj.SettingsUI;
            handles.ViewerPanels = obj.ViewerPanels;
            handles.ViewerGrids = obj.ViewerGrids;
            handles.LeftViewer = obj.LeftViewer;
            handles.RightViewer = obj.RightViewer;
            handles.LeftPlotAxes = obj.LeftPlotAxes;
            handles.RightPlotAxes = obj.RightPlotAxes;
            handles.ObjectViewerGrid = obj.ObjectViewerGrid;
            handles.ObjectViewerPanels = obj.ObjectViewerPanels;
            handles.ObjectViewers = obj.ObjectViewers;
            handles.ObjectNavigationGrid = obj.ObjectNavigationGrid;
            handles.ObjectPlotGrid = obj.ObjectPlotGrid;
            handles.ObjectPlotPanels = obj.ObjectPlotPanels;
            handles.ObjectPlotHosts = obj.ObjectPlotHosts;
            handles.LogTextArea = obj.LogTextArea;
            handles.LogGrid = obj.LogTextArea.Parent;
            handles.LogPanel = handles.LogGrid.Parent;
        end

        function obj = GUI(opts)
        %GUI Construct the controller and bind model/config events after building UI.

            arguments
                opts.Project (:,1) oops.model.Project = oops.model.Project.empty(0,1)
                opts.Visible (1,1) matlab.lang.OnOffSwitchState = 'on'
                opts.WriteLogFile (1,1) logical = true
            end
            try

                if oops.app.hasMainFigure()
                    error('oops:app:AlreadyOpen','Use oops.launch() to focus the existing window.');
                end

                if isempty(opts.Project)
                    obj.Settings = oops.config.Settings.load();
                else
                    validateattributes(opts.Project,{'oops.model.Project'},{'scalar'});
                    obj.Project = opts.Project;
                    obj.Settings = opts.Project.Settings;
                end

                if opts.WriteLogFile
                    obj.Logger = oops.Log.startSession();
                    obj.OwnsLogger = true;
                else
                    obj.Logger = oops.Log.get();
                end

                obj.UICal = matlabx.UICal.get();
                obj.buildWindow();
                oops.app.centerDialog(obj.Fig);
                obj.CommandRouter = matlabx.ui.interaction.CommandRouter('Parent',obj.Fig);
                obj.buildAccordion();
                obj.buildViewers();
                obj.buildObjectViewers();
                obj.buildPlots();
                obj.buildMenus();
                obj.applyGUIStyle(obj.Settings.GUIStyle);
                obj.refreshGUIThemeMenu();
                if ~isempty(obj.Project)
                    obj.bindEvents();
                    obj.reconcileActive();
                    obj.refreshNavigation();
                    obj.refreshViewers(true);
                else
                    obj.refreshEmptyProject();
                end
                obj.Logger.setUISink(@(lines) obj.appendLog(lines));
                obj.Fig.UserData = obj; % retains the controller when launch has no output
                obj.Fig.Visible = opts.Visible;
                drawnow;
                obj.resizeViewers();
                oops.Log.INFO("OOPS is ready. Check nodes for batch selection; highlight one to activate it.");
            catch ME
                oops.Log.EXCEPTION(ME);
                delete(obj);
                rethrow(ME);
            end
        end

        function images = addFiles(obj,files)
        %ADDFILES Import four-angle inputs into the active group without UI interaction.
        % The file chooser is only a thin wrapper around this programmatic method.

            % Column string array of input paths to process in file order.
            files = string(files(:));

            % Imported image handles collected for activation after the file batch.
            images = oops.model.Image.empty(0,1);

            if isempty(files)
                return;
            end

            % Active import destination, created when the project has no active group.
            group = obj.Project.ActiveGroup;

            if isempty(group)
                group = obj.addGroup("Group " + (numel(obj.Project.Groups)+1));
            end

            % Operation progress dialog and its exception-safe cleanup guard.
            [progress,cleanupProgress] = obj.createProgressDialog("Loading four-angle inputs..."); %#ok<ASGLU>

            % Validated sources remain staged until their semantic primary-channel
            % mappings have been reviewed and committed together.
            inputs = matlabx.image.Image5D.empty(0,1);
            imageNames = strings(0,1);

            % Open each chosen input independently so a bad file does not stop later imports.
            for k = 1:numel(files)

                % Filename stem used as the imported image's initial name.
                [~,name] = fileparts(files(k));
                oops.runtime.updateProgress(progress, ...
                    sprintf('Image %d/%d: %s\nLoading four-angle input...',k,numel(files),name), ...
                    (k-1)/numel(files));
                try

                    % Lazy four-angle input opened from the current path.
                    input = oops.io.readInput(files(k));

                    inputs(end+1,1) = input; %#ok<AGROW>
                    imageNames(end+1,1) = string(name); %#ok<AGROW>
                catch ME
                    oops.Log.EXCEPTION(ME);
                    % One invalid file must not prevent importing later valid files.
                end
            end

            if isempty(inputs)
                return;
            end

            % Visible imports let the user distinguish acquisition metadata from
            % the semantic project channel assigned to each polarization input.
            if strcmp(obj.Fig.Visible,'on')
                delete(cleanupProgress);
                plan = oops.app.primaryChannelImportDialog( ...
                    obj.Fig,inputs,imageNames,obj.Project.Channels,obj.Settings.GUIStyle);
            else
                plan = defaultPrimaryChannelPlan( ...
                    inputs,imageNames,obj.Project.Channels);
            end

            if isempty(plan)
                return;
            end

            % Commit model membership and correction as one guarded batch so
            % collection/data events produce one final interface refresh.
            [progress,cleanupProgress] = obj.createProgressDialog( ...
                "Importing primary images..."); %#ok<ASGLU>
            names = string({plan.ImageName})';
            channels = oops.model.ChannelDefinition.empty(0,1);

            for k = 1:numel(plan)
                channels(k,1) = obj.Project.Channels.findOrAdd( ...
                    plan(k).ChannelName,plan(k).ChannelColor);
            end

            obj.Processing = true;
            refreshGuard = onCleanup(@() obj.endProcessing());
            images = group.addImages(vertcat(plan.Input),names,channels);
            oops.analysis.Analyzer.correctImages(images,Progress=progress);
            obj.Project.setActiveImage(images(1));
            oops.runtime.updateProgress(progress,"Updating interface...",1);

        end

        function newProject(obj,name)
        %NEWPROJECT Close the current model and create an empty owned project.

            arguments
                obj
                name (1,1) string = "Untitled"
            end

            settings = obj.Settings;

            if ~isempty(obj.Project)
                if ~obj.closeProject()
                    return;
                end
                settings = obj.Settings;
            end

            settings.Palettes.GroupNext = 1;
            settings.Palettes.LabelNext = 1;
            project = oops.model.Project(name,settings);
            obj.attachProject(project,true);
            oops.Log.INFO("Created project: " + name);
        end

        function closed = closeProject(obj)
        %CLOSEPROJECT Detach the current project while keeping the application open.

            closed = false;

            if isempty(obj.Project)
                closed = true;
                return;
            end

            if ~obj.confirmSaveIfDirty()
                return;
            end

            project = obj.Project;
            owned = obj.OwnsProject;

            if owned
                settings = obj.Settings;
            else
                settings = oops.config.Settings();
                settings.fromStruct(obj.Settings.toStruct());
            end

            delete(obj.Listeners);
            obj.Listeners = event.listener.empty();
            obj.Project = oops.model.Project.empty(0,1);
            obj.OwnsProject = false;
            obj.Settings = settings;
            obj.applyGUIStyle(obj.Settings.GUIStyle);
            obj.refreshGUIThemeMenu();

            if owned
                delete(project);
            end

            obj.refreshEmptyProject();
            closed = true;
            oops.Log.INFO("Closed project.");
        end

        function saved = saveProject(obj,file)
        %SAVEPROJECT Write the current project to an explicitly chosen path.

            saved = false;

            if isempty(obj.Project)
                error('oops:app:NoProject','Create or open a project before saving.');
            end

            oops.io.project.save(obj.Project,string(file));
            obj.updateProjectUIState();
            saved = true;
        end

        function resolution = openProject(obj,file,opts)
        %OPENPROJECT Load a project and replace the current controller model.

            arguments
                obj
                file (1,1) string
                opts.SearchRoot (1,1) string = ""
            end

            % Operation progress dialog retained through model attachment and UI refresh.
            [progress,cleanupProgress] = obj.createProgressDialog("Reading project file..."); %#ok<ASGLU>
            [project,resolution] = oops.io.project.load( ...
                file,SearchRoot=opts.SearchRoot,Progress=progress);
            oops.runtime.updateProgress(progress,"Updating project interface...",.995);
            obj.attachProject(project,true);
            oops.runtime.updateProgress(progress,"Project loaded",1);
        end

        function calibrations = registerCalibrations(obj,files)
        %REGISTERCALIBRATIONS Add reusable files without assigning any group.

            % Operation progress dialog and its exception-safe cleanup guard.
            [progress,cleanupProgress] = obj.createProgressDialog("Importing calibration stacks..."); %#ok<ASGLU>
            calibrations = obj.registerCalibrationFiles(files,progress);
            obj.warnCalibrationState();
        end

        function calibrations = loadCalibrations(obj,files,groups)
        %LOADCALIBRATIONS Register shared files and assign them to target groups.

            % Project whose hierarchy supplies the navigation/operation targets.
            p = obj.Project;

            if nargin < 3
                groups = p.Groups(ismember(oops.model.internal.ids(p.Groups),p.SelectedGroupIDs));
            else
                oops.model.internal.validateIDs(groups,p.Groups,'oops:model:UnknownGroup',false);
            end

            if isempty(groups)
                error('oops:app:NoGroupsSelected','Select at least one group to receive calibration stacks.');
            end

            % Operation progress dialog and its exception-safe cleanup guard.
            [progress,cleanupProgress] = obj.createProgressDialog("Loading calibration stacks..."); %#ok<ASGLU>
            calibrations = obj.registerCalibrationFiles(files,progress);

            if isempty(calibrations)
                return;
            end

            obj.Processing = true;

            % Cleanup guard releasing the temporary refresh/processing state.
            cleaner = onCleanup(@() obj.endProcessing());
            oops.analysis.Analyzer.assignCalibrations(p,groups,oops.model.internal.ids(calibrations),Progress=progress);
            oops.runtime.updateProgress(progress,"Updating viewers...",[]);
            obj.Processing = false;
            obj.refreshNavigation();
            obj.refreshViewers(true);
            obj.warnCalibrationState();
        end

        function group = addGroup(obj,name,color)
        %ADDGROUP Create and activate a user-defined group; leave checked sets alone.

            arguments
                obj
                name (1,1) string
                color double = []
            end

            % Active/target group supplying its owned images and bookmarks.
            if isempty(color)
                group = obj.Project.addGroup(name);
            else
                group = obj.Project.addGroup(name,color);
            end

            obj.Project.setActiveGroup(group.ID);
        end

        function delete(obj)
        %DELETE Detach sinks/listeners before destroying graphics and owned model data.

            % Detach each controller's subscriptions and sinks before destroying its window.
            for k = 1:numel(obj)

                if obj(k).Closing
                    continue;
                end

                obj(k).Closing = true;
                obj(k).clearObjectPlots("No active object");
                delete(obj(k).Listeners);
                delete(obj(k).ViewerListeners);
                delete(obj(k).AccordionListeners);

                % Detach renderers before deleting their independently owned graphics.
                if ~isempty(obj(k).LeftPlotAxes) && isvalid(obj(k).LeftPlotAxes)
                    obj(k).LeftPlotAxes.clear();
                end

                if ~isempty(obj(k).RightPlotAxes) && isvalid(obj(k).RightPlotAxes)
                    obj(k).RightPlotAxes.clear();
                end

                if ~isempty(obj(k).ScatterRenderer) && isvalid(obj(k).ScatterRenderer)
                    delete(obj(k).ScatterRenderer);
                end

                if ~isempty(obj(k).SwarmRenderer) && isvalid(obj(k).SwarmRenderer)
                    delete(obj(k).SwarmRenderer);
                end

                if ~isempty(obj(k).PolarHistogramRenderer) && isvalid(obj(k).PolarHistogramRenderer)
                    delete(obj(k).PolarHistogramRenderer);
                end

                if ~isempty(obj(k).ImageInfoWindow) && isvalid(obj(k).ImageInfoWindow)
                    delete(obj(k).ImageInfoWindow);
                end

                if ~isempty(obj(k).RuntimeStatusWindow) && isvalid(obj(k).RuntimeStatusWindow)
                    delete(obj(k).RuntimeStatusWindow);
                end

                % Application tools unregister their toolbar/menu contributions
                % while the ImageAxes graphics hierarchy is still alive.
                for tool = obj(k).OrientationFieldTools
                    if ~isempty(tool{1}) && isvalid(tool{1})
                        delete(tool{1});
                    end
                end

                % Active-object viewer tools own only application-overlay UI.
                objectViewerTools = [ ...
                    obj(k).ObjectViewerBoundaryTools, ...
                    obj(k).ObjectViewerOrientationTools, ...
                    obj(k).ObjectViewerMidlineTools];

                for tool = objectViewerTools
                    if ~isempty(tool{1}) && isvalid(tool{1})
                        delete(tool{1});
                    end
                end

                % Batched boundary renderers release their logical overlays and
                % shared graphics while the ImageAxes hierarchy is still alive.
                for collection = obj(k).ObjectBoundaryCollections
                    if ~isempty(collection{1}) && isvalid(collection{1})
                        delete(collection{1});
                    end
                end

                % Application-owned content removes its passive mount next.
                for field = obj(k).OrientationFields
                    if ~isempty(field{1}) && isvalid(field{1})
                        delete(field{1});
                    end
                end

                % Passive object-view contents dispose their own primitives.
                objectViewerContents = [ ...
                    obj(k).ObjectViewerBoundaryContents, ...
                    obj(k).ObjectViewerOrientationFields, ...
                    obj(k).ObjectViewerMidlineContents];

                for content = objectViewerContents
                    if ~isempty(content{1}) && isvalid(content{1})
                        delete(content{1});
                    end
                end

                if ~isempty(obj(k).Logger) && isvalid(obj(k).Logger)
                    obj(k).Logger.flush();
                    obj(k).Logger.setUISink(@(~) [],false);

                    if obj(k).OwnsLogger

                        % Logger currently held by the facade, checked before closing the owned
                        % session.
                        active = oops.Log.get();

                        if active == obj(k).Logger
                            oops.Log.close();
                        end

                    end

                end

                if ~isempty(obj(k).Fig) && isvalid(obj(k).Fig)
                    obj(k).Fig.CloseRequestFcn = [];
                    obj(k).Fig.UserData = [];
                    delete(obj(k).Fig);
                end

                if obj(k).OwnsProject
                    settings = obj(k).Settings;
                    delete(obj(k).Project);
                    delete(settings);
                end

                if isempty(obj(k).Project) && ~isempty(obj(k).Settings)
                    delete(obj(k).Settings);
                end

            end

        end

    end

    methods (Static)

        function fig = findGUI()
        %FINDGUI Locate the main window independently of controller construction.

            % Main figure matching the application tag, reduced to the first match.
            fig = findall(groot,'Type','figure','Tag',oops.Info.MainFigureTag);

            if isempty(fig)
                fig = matlab.ui.Figure.empty(0,1);
            else
                fig = fig(1);
            end

        end

    end

    methods (Access=private)

        function attachProject(obj,project,owned)
        %ATTACHPROJECT Replace the model and rebuild its controller subscriptions.

            oldProject = obj.Project;
            oldSettings = obj.Settings;
            oldOwned = obj.OwnsProject;
            delete(obj.Listeners);
            obj.Listeners = event.listener.empty();
            obj.Project = project;
            obj.Settings = project.Settings;
            obj.applyGUIStyle(obj.Settings.GUIStyle);
            obj.refreshGUIThemeMenu();
            obj.OwnsProject = owned;

            if oldOwned && ~isempty(oldProject)
                delete(oldProject);
                delete(oldSettings);
            elseif isempty(oldProject) && ~isempty(oldSettings) && oldSettings ~= obj.Settings
                delete(oldSettings);
            end

            obj.bindEvents();
            obj.rebuildAuxiliaryDisplayLimitControls();
            % Project channels must populate variable dropdowns before saved
            % channel-backed selections are copied into their Value properties.
            obj.refreshMeasurementControls();
            obj.refreshSettingsControls();
            % Image Display owns custom model-backed controls outside SettingsUI;
            % rebuild their channel choices against the newly attached project.
            obj.refreshColormapControls();
            obj.reconcileActive();
            obj.refreshNavigation();
            obj.refreshLabels();
            obj.ViewerKeys(:) = "";
            obj.ObjectViewerKey = "";
            obj.ObjectPlotKey = "";
            obj.PanelContentNames(:) = "";
            obj.refreshViewers(true);
            obj.updateProjectUIState();
        end

        function refreshSettingsControls(obj)
        %REFRESHSETTINGSCONTROLS Copy a newly attached settings tree into bound controls.

            domains = string(fieldnames(obj.SettingsUI));

            for domain = domains'

                if ~isprop(obj.Settings,domain)
                    continue;
                end

                names = string(fieldnames(obj.SettingsUI.(domain)));

                for name = names'
                    control = obj.SettingsUI.(domain).(name);

                    if isvalid(control) && isprop(control,'Value') && ...
                            isprop(obj.Settings.(domain),name)
                        control.Value = obj.Settings.(domain).(name);
                        obj.refreshPairedColorControl(control);
                    end

                end

            end
        end

        function refreshEmptyProject(obj)
        %REFRESHEMPTYPROJECT Clear model-backed controls for an empty application session.

            obj.deleteTreeNodes(obj.GroupsTree.Children);
            obj.deleteTreeNodes(obj.ImagesTree.Children);
            obj.deleteTreeNodes(obj.ObjectsTree.Children);
            obj.deleteTreeNodes(obj.LabelsTree.Children);

            for key = obj.LabelHotkeys
                obj.CommandRouter.removeHotkey(key);
            end

            obj.LabelHotkeys = string.empty(1,0);
            obj.refreshFooter();
            obj.refreshSummary();
            obj.ViewerKeys(:) = "";
            obj.PanelContentNames(:) = "";
            obj.ObjectViewerKey = "";
            obj.refreshColormapControls();
            obj.rebuildAuxiliaryDisplayLimitControls();

            viewers = {obj.LeftViewer,obj.RightViewer};

            for k = 1:numel(viewers)
                viewers{k}.CData = [];
                viewers{k}.ImageVisible = 'off';
                viewers{k}.AxesVisible = 'off';
            end

            for k = 1:numel(obj.ViewerPanels)
                obj.ViewerPanels(k).Title = 'No project';
            end

            obj.updateProjectUIState();
        end

        function updateProjectUIState(obj)
        %UPDATEPROJECTUISTATE Synchronize content, commands, and window title.

            hasProject = ~isempty(obj.Project);
            state = matlab.lang.OnOffSwitchState(hasProject);

            % Match DesmoSTORM's empty-session behavior: retain the figure
            % menubar while hiding all project-specific application content.
            obj.Grid.Visible = state;

            for name = ["Close","Save","SaveAs","LoadImages","Calibration", ...
                    "AuxiliaryChannels","Export","Edit","Run","View","Objects","RuntimeStatus"]

                if isfield(obj.MenuUI,name)
                    obj.MenuUI.(name).Enable = state;
                end

            end

            obj.updateObjectCommands();

            if hasProject
                dirtyMarker = "";

                if obj.Project.HasUnsavedChanges
                    dirtyMarker = "*";
                end

                obj.Fig.Name = char("OOPS — " + obj.Project.Name + dirtyMarker);
                path = obj.Project.SourcePath;
                if path ~= ""
                    [found, attributes] = fileattrib(path);
                    if found && isscalar(attributes)
                        path = string(attributes.Name);
                    end
                end
            else
                obj.Fig.Name = 'OOPS — No project';
                path = "";
            end

            obj.FooterPath.Text = path;
            obj.FooterPath.Tooltip = path;
        end

        function proceed = confirmSaveIfDirty(obj)
        %CONFIRMSAVEIFDIRTY Resolve unsaved project changes before replacement.

            proceed = true;

            if isempty(obj.Project) || ~obj.Project.HasUnsavedChanges
                return;
            end

            % Hidden controller instances cannot present a modal decision. They are
            % used by programmatic workflows that already own their model lifecycle.
            if isempty(obj.Fig) || ~isvalid(obj.Fig) || strcmp(obj.Fig.Visible,'off')
                return;
            end

            answer = uiconfirm(obj.Fig, ...
                "Save changes to " + obj.Project.Name + "?", ...
                'Unsaved project changes', ...
                'Options',{'Save','Discard','Cancel'}, ...
                'DefaultOption','Save','CancelOption','Cancel','Icon','warning');

            switch answer
                case 'Save'
                    proceed = obj.chooseProjectSave(false);
                case 'Discard'
                    proceed = true;
                otherwise
                    proceed = false;
            end
        end

        function requestApplicationClose(obj)
        %REQUESTAPPLICATIONCLOSE Confirm dirty state before destroying the app.

            if obj.confirmSaveIfDirty()
                delete(obj);
            end
        end

        function chooseProject(obj)
        %CHOOSEPROJECT Prompt for a saved project and optionally locate moved sources.

            [file,folder] = uigetfile({'*.oops.mat;*.mat','OOPS projects'}, ...
                'Open OOPS project');
            obj.focusWindow();

            if isequal(file,0)
                return;
            end

            path = string(fullfile(folder,file));

            if ~obj.confirmSaveIfDirty()
                return;
            end

            try
                resolution = obj.openProject(path);
                obj.notifyRelinkedSources(resolution);
            catch ME

                if ~strcmp(ME.identifier,'oops:project:MissingSources')
                    rethrow(ME);
                end

                answer = uiconfirm(obj.Fig, ...
                    string(ME.message) + newline + newline + ...
                    "Choose a folder to search recursively for moved files?", ...
                    'Missing project sources', ...
                    'Options',{'Choose Folder','Cancel'}, ...
                    'DefaultOption','Choose Folder','CancelOption','Cancel');

                if ~strcmp(answer,'Choose Folder')
                    return;
                end

                root = uigetdir(folder,'Locate project image files');
                obj.focusWindow();

                if isequal(root,0)
                    return;
                end

                resolution = obj.openProject(path,SearchRoot=string(root));
                obj.notifyRelinkedSources(resolution);
            end
        end

        function notifyRelinkedSources(obj,resolution)
        %NOTIFYRELINKEDSOURCES Report successful path changes and recommend saving.

            if ~isfield(resolution,'Relinked') || isempty(resolution.Relinked)
                return;
            end

            count = numel(resolution.Relinked);
            message = string(count) + " project source";

            if count ~= 1
                message = message + "s were";
            else
                message = message + " was";
            end

            message = message + " relinked to new file locations." + ...
                newline + newline + ...
                "Save the project to preserve the updated source paths.";

            if ~isempty(obj.Fig) && isvalid(obj.Fig) && strcmp(obj.Fig.Visible,'on')
                uialert(obj.Fig,message,'Project sources relinked','Icon','warning');
            end
        end

        function saved = chooseProjectSave(obj,saveAs)
        %CHOOSEPROJECTSAVE Always confirm the destination before writing a project.

            saved = false;

            if isempty(obj.Project)
                return;
            end

            suggested = obj.Project.Name + ".oops.mat";

            if ~saveAs && obj.Project.SourcePath ~= ""
                suggested = obj.Project.SourcePath;
            elseif obj.Project.SourcePath ~= ""
                suggested = fullfile(fileparts(obj.Project.SourcePath),suggested);
            end

            [file,folder] = uiputfile({'*.oops.mat','OOPS project'}, ...
                'Save OOPS project',char(suggested));
            obj.focusWindow();

            if isequal(file,0)
                return;
            end

            saved = obj.saveProject(string(fullfile(folder,file)));
        end

        function exportSummaryTables(obj)
        %EXPORTSUMMARYTABLES Collect a destination and write the project workbook.

            if isempty(obj.Project)
                return;
            end

            [progress,cleanupProgress] = obj.createProgressDialog( ...
                "Preparing summary-table export..."); %#ok<ASGLU>
            success = oops.export.Exporter.exportSummaryTables( ...
                obj.Project,Progress=progress);
            obj.focusWindow();

            if ~success
                oops.Log.INFO("Summary-table export cancelled.");
            end
        end

        function exportImages(obj)
        %EXPORTIMAGES Collect image recipes and write the resulting manifest.

            if isempty(obj.Project)
                return;
            end

            options = oops.app.imageExportDialog(obj.Fig,obj.Settings.GUIStyle);
            obj.focusWindow();
            if isempty(options)
                oops.Log.INFO("Image export cancelled.");
                return
            end

            folder = pwd;
            if obj.Project.SourcePath ~= ""
                candidate = fileparts(obj.Project.SourcePath);
                if isfolder(candidate), folder = candidate; end
            end
            folder = uigetdir(folder,'Export images');
            obj.focusWindow();
            if isequal(folder,0)
                oops.Log.INFO("Image export cancelled.");
                return
            end

            [progress,cleanupProgress] = obj.createProgressDialog( ...
                "Preparing image export..."); %#ok<ASGLU>
            success = oops.export.Exporter.exportImages( ...
                obj.Project,string(folder),options,Progress=progress, ...
                ResolveCollision=@(count) lower(string(uiconfirm(obj.Fig, ...
                    sprintf('%d export destination(s) already exist.',count), ...
                    'Existing export files','Options',{'Overwrite','Skip','Cancel'}, ...
                    'DefaultOption','Cancel','CancelOption','Cancel','Icon','warning'))));
            obj.focusWindow();

            if ~success
                oops.Log.INFO("Image export cancelled.");
            end
        end

        function updateObjectCommands(obj)
        %UPDATEOBJECTCOMMANDS Enable commands when their targets exist.
            if ~isfield(obj.MenuUI,'MidlineScan'), return; end
            project = obj.Project;
            hasTargets = false;
            hasObjects = false;
            active = [];
            if ~isempty(project)
                group = project.ActiveGroup;
                hasTargets = ~isempty(group) && ...
                    (~isempty(group.SelectedImageIDs) || ~isempty(group.ActiveImage));
                active = project.ActiveObject;
                hasObjects = ~isempty(active);
                if ~hasObjects
                    for group = reshape(project.Groups,1,[])
                        hasObjects = any(arrayfun(@(image) ~isempty(image.Objects),group.Images));
                        if hasObjects, break; end
                    end
                end
            end
            obj.MenuUI.ImportMasks.Enable = matlab.lang.OnOffSwitchState(hasTargets);
            obj.MenuUI.AuxiliaryChannels.Enable = matlab.lang.OnOffSwitchState(hasTargets);
            obj.MenuUI.TiledOverview.Enable = matlab.lang.OnOffSwitchState(hasObjects);
            obj.MenuUI.ClusterObjects.Enable = matlab.lang.OnOffSwitchState(hasObjects);
            obj.MenuUI.IntensityMontage.Enable = matlab.lang.OnOffSwitchState(~isempty(active));
            obj.MenuUI.Plot.Enable = matlab.lang.OnOffSwitchState(~isempty(active));
            obj.MenuUI.MidlineScan.Enable = matlab.lang.OnOffSwitchState(~isempty(active));
        end

        function buildWindow(obj)
        %BUILDWINDOW Use a fixed settings column and a non-scrolling viewer/log grid.

            obj.Fig = uifigure('Name','OOPS','Tag',oops.Info.MainFigureTag, ...
                'Visible','off','Theme',obj.Settings.GUIStyle.MATLABTheme, ...
                'AutoResizeChildren','off','Position',[80 80 1400 850],'Color',[.12 .12 .12], ...
                'CloseRequestFcn',@(~,~) obj.requestApplicationClose());
            paneColor = obj.Settings.GUIStyle.BackgroundColor;
            obj.Grid = uigridlayout(obj.Fig,[2 3],'ColumnWidth',{'fit','1x','fit'}, ...
                'RowHeight',{'1x','fit'},'Padding',[1 1 1 0],'ColumnSpacing',1,'RowSpacing',1, ...
                'BackgroundColor',obj.Settings.GUIStyle.BorderColor);
            obj.LeftPane = uigridlayout(obj.Grid,[1 1],'ColumnWidth',{obj.LeftPaneWidth}, ...
                'RowHeight',{'fit'},'Padding',0,'Scrollable','on', ...
                'BackgroundColor',paneColor);
            obj.LeftPane.Layout.Row = 1;
            obj.LeftPane.Layout.Column = 1;
            obj.CenterPane = uigridlayout(obj.Grid,[2 2],'ColumnWidth',{'1x','1x'}, ...
                'RowHeight',{550,'1x'},'Padding',0,'ColumnSpacing',1,'RowSpacing',1, ...
                'BackgroundColor',obj.Grid.BackgroundColor);
            obj.CenterPane.Layout.Row = 1;
            obj.CenterPane.Layout.Column = 2;
            obj.RightPane = uigridlayout(obj.Grid,[2 1],'ColumnWidth',{0}, ...
                'RowHeight',{0,'1x'},'Padding',0,'RowSpacing',0,'BackgroundColor',paneColor);
            obj.RightPane.Layout.Row = 1;
            obj.RightPane.Layout.Column = 3;
            obj.Footer = uigridlayout(obj.Grid,[1 3],'ColumnWidth',{'1x','1x','1x'}, ...
                'RowHeight',{obj.FooterHeight},'Padding',[8 0 8 0], ...
                'ColumnSpacing',14,'BackgroundColor',paneColor);
            obj.Footer.Layout.Row = 2;
            obj.Footer.Layout.Column = [1 3];
            textColor = [.68 .68 .68];
            obj.FooterLocation = uilabel(obj.Footer,'Text','No project', ...
                'FontSize',11,'FontColor',textColor);
            obj.FooterPath = uilabel(obj.Footer,'Text','', ...
                'HorizontalAlignment','center','FontSize',11,'FontColor',textColor);
            status = uigridlayout(obj.Footer,[1 2],'ColumnWidth',{'1x','fit'}, ...
                'RowHeight',{'1x'},'Padding',0,'ColumnSpacing',14,'BackgroundColor',paneColor);
            status.Layout.Column = 3;
            obj.FooterCounts = uilabel(status,'Text','', ...
                'HorizontalAlignment','right','FontSize',11,'FontColor',textColor);
            uilabel(status,'Text',"OOPS "+oops.Info.Version, ...
                'FontSize',11,'FontColor',textColor);
        end

        function refreshFooter(obj)
        %REFRESHFOOTER Describe the active location and checked objects project-wide.

            project = obj.Project;
            if isempty(project)
                obj.FooterLocation.Text = 'No project';
                obj.FooterLocation.Tooltip = '';
                obj.FooterCounts.Text = '';
                return;
            end

            group = project.ActiveGroup;
            image = project.ActiveImage;
            if isempty(group)
                location = "No active group";
            elseif isempty(image)
                if isempty(group.Images)
                    location = group.Name + " › No images";
                else
                    location = group.Name + " › No active image";
                end
            else
                location = group.Name + " › " + image.Name;
                if ~isempty(image.ActiveObject)
                    location = location + " › " + image.ActiveObject.Name;
                end
            end

            imageCount = 0;
            objectCount = 0;
            selectedCount = 0;
            for group = reshape(project.Groups,1,[])
                imageCount = imageCount + numel(group.Images);
                for image = reshape(group.Images,1,[])
                    objectCount = objectCount + numel(image.Objects);
                    selectedCount = selectedCount + numel(image.SelectedObjectIDs);
                end
            end

            obj.FooterLocation.Text = location;
            obj.FooterLocation.Tooltip = location;
            obj.FooterCounts.Text = sprintf('%d images · %d objects · %d selected', ...
                imageCount,objectCount,selectedCount);
        end

        function buildAccordion(obj)
        %BUILDACCORDION Match DesmoSTORM item styling and compact five-pixel spacing.

            style = obj.Settings.GUIStyle;
            obj.SettingsAccordion = matlabx.ui.container.Accordion(obj.LeftPane, ...
                'ItemSpacing',0,'BorderWidth',0,'BorderColor',style.AccordionPaneBackgroundColor, ...
                'Padding',0,'BackgroundColor',style.LeftPaneBackgroundColor);

            % Ordered item titles for navigation and settings sections.
            titles = ["Groups","Images","Objects","Labels", ...
                "Display Limits","Image Display","View","Object Selection", ...
                "Mask","Scatterplot","Swarmplot","Polar histogram", ...
                "Orientation Lines","Intensity fit","Midline scan","Summary"];

            % Create the accordion items in their intended display order.
            for title = titles
                obj.SettingsAccordion.addItem(Title=title,BorderColor=style.BorderColor, ...
                    TitleBackgroundColor=style.AccordionTitleBackgroundColor,HoverTitleBackgroundColor=style.AccordionHoverTitleBackgroundColor, ...
                    PaneBackgroundColor=style.AccordionPaneBackgroundColor,FontColor=style.AccordionTitleFontColor, ...
                    CollapsedTitleFontColor=style.AccordionCollapsedTitleFontColor, ...
                    CollapsedChevronColor=style.AccordionCollapsedTitleFontColor, ...
                    ExpandedChevronColor=style.AccordionTitleFontColor, ...
                    BorderWidth=0,ExpandedBorderWidth=0,TitlePadding=1);
            end

            obj.GroupsTree = obj.buildTree("Groups",140);
            obj.ImagesTree = obj.buildTree("Images",200);
            obj.ObjectsTree = obj.buildTree("Objects",200);
            objectsItem = obj.SettingsAccordion.getItem("Objects");
            obj.AccordionListeners(end+1) = addlistener(objectsItem,'expanded','PostSet', ...
                @(~,~) obj.runCallback(@() obj.onObjectsAccordionExpanded()));
            obj.buildLabels();
            obj.buildSummary();

            % Object overlay geometry and appearance settings.
            obj.addSetting("Object Selection","Shape","ObjectSelection", ...
                "BoxType",["Boundary","Box"]);
            obj.addModeColorSetting("Object Selection","Base color", ...
                "ObjectSelection","ColorMode","Color", ...
                ["Label","Custom"],"Custom");
            obj.addSetting("Object Selection","Base width", ...
                "ObjectSelection","LineWidth");
            obj.addModeColorSetting("Object Selection","Active color", ...
                "ObjectSelection","ActiveColorMode","ActiveColor", ...
                ["Auto","Custom"],"Custom");
            obj.addSetting("Object Selection","Active width", ...
                "ObjectSelection","ActiveLineWidth");
            obj.addModeColorSetting("Object Selection","Selected color", ...
                "ObjectSelection","SelectedColorMode","SelectedColor", ...
                ["Auto","Custom"],"Custom");
            obj.addSetting("Object Selection","Selected width", ...
                "ObjectSelection","SelectedLineWidth");
            obj.addModeColorSetting("Object Selection","Hover color", ...
                "ObjectSelection","HoverColorMode","HoverColor", ...
                ["Auto","Custom"],"Custom");
            obj.addSetting("Object Selection","Hover width", ...
                "ObjectSelection","HoverLineWidth");
            obj.addSetting("Object Selection","Always show active", ...
                "ObjectSelection","ShowActiveWhenSelected");
            obj.SettingsUI.ObjectSelection.ShowActiveWhenSelected.Tooltip = ...
                "Show the active highlight even when the object is selected.";

            % Axial orientation-field appearance and spatial sampling controls.
            obj.addSetting("Orientation Lines","Color by","AzimuthDisplay", ...
                "ColorMode",["Direction","Magnitude","Mono"]);
            obj.addColorSetting("Orientation Lines","Mono color", ...
                "AzimuthDisplay","Color");
            obj.addSetting("Orientation Lines","Line width", ...
                "AzimuthDisplay","LineWidth");
            obj.addSetting("Orientation Lines","Opacity", ...
                "AzimuthDisplay","LineAlpha");
            obj.addSetting("Orientation Lines","Length scale", ...
                "AzimuthDisplay","LineScale");
            obj.addSetting("Orientation Lines","Sampling interval", ...
                "AzimuthDisplay","ScaleDownFactor");
            obj.addSetting("Orientation Lines","Restrict to objects", ...
                "AzimuthDisplay","ObjectMask");

            % Image source choices supported by both viewer dropdowns.
            sources = oops.config.View.sources();
            obj.addSetting("View","Left","View","LeftSource",sources(sources ~= "Objects"));
            obj.addSetting("View","Right","View","RightSource",sources(sources ~= "ObjectPlots"));
            labels = oops.config.View.sourceLabels(sources);
            obj.SettingsUI.View.LeftSource.Items = cellstr(labels(sources ~= "Objects"));
            obj.SettingsUI.View.RightSource.Items = cellstr(labels(sources ~= "ObjectPlots"));

            % Segmentation catalog used to populate the algorithm selector and controls.
            definitions = oops.analysis.segment.algorithms();
            obj.addSetting("Mask","Algorithm","Segmentation","Algorithm",[definitions.ID]);
            obj.SettingsUI.Segmentation.Algorithm.Items = cellstr([definitions.Label]);
            obj.addSetting("Mask","Connectivity","Segmentation","Connectivity",[4 8]);
            obj.buildSegmentationAdjustments(definitions);
            obj.addSectionLabel("Mask","Object filtering");
            obj.addSetting("Mask","Minimum area","Segmentation","MinimumArea");
            obj.addSetting("Mask","Maximum objects","Segmentation","MaxObjects");
            obj.SettingsUI.Segmentation.MaxObjects.Tooltip = 'Keep the brightest objects by mean input intensity; 0 means unlimited.';
            obj.addSetting("Mask","Border width","Segmentation","BorderWidth");
            obj.buildScatterPlotControls();
            obj.buildSwarmPlotControls();
            obj.buildPolarHistogramControls();
            obj.buildObjectPlotControls();
            obj.buildColormapControls();
            obj.buildDisplayLimits();

            % Expand the three navigation sections for initial use.
            for title = ["Groups","Images","Objects","Labels"]
                obj.SettingsAccordion.getItem(title).expand();
            end

        end

        function buildObjectPlotControls(obj)
            item = "Intensity fit";
            domain = "ObjectIntensityProfile";
            obj.addSetting(item,"Show pixel fits",domain,"ShowPixels");
            obj.addSetting(item,"Show peak markers",domain,"ShowPeaks");
            obj.addSetting(item,"Show mean peak marker",domain,"ShowAnnotations");
            obj.addColorSetting(item,"Pixel color",domain,"PixelLinesColor");
            obj.addSetting(item,"Pixel width",domain,"PixelLinesWidth");
            obj.addSetting(item,"Pixel style",domain,"PixelLinesStyle",["-","--",":","-."]);
            obj.addColorSetting(item,"Mean fit color",domain,"FitLineColor");
            obj.addSetting(item,"Mean fit width",domain,"FitLineWidth");
            obj.addSetting(item,"Mean fit style",domain,"FitLineStyle",["-","--",":","-."]);
            obj.addColorSetting(item,"Peak marker color",domain,"AzimuthLinesColor");
            obj.addSetting(item,"Peak marker width",domain,"AzimuthLinesWidth");
            obj.addSetting(item,"Peak marker style",domain,"AzimuthLinesStyle",["-","--",":","-."]);
            obj.addColorSetting(item,"Annotation color",domain,"AnnotationsColor");
            obj.addSetting(item,"Annotation width",domain,"AnnotationsWidth");
            obj.addSetting(item,"Annotation style",domain,"AnnotationsStyle",["-","--",":","-."]);
            obj.addColorSetting(item,"Background",domain,"BackgroundColor");
            obj.addColorSetting(item,"Foreground",domain,"ForegroundColor");
            item = "Midline scan";
            domain = "ObjectMidlineScan";
            obj.addSetting(item,"Source",domain,"Source",["Order","Intensity","Order and Intensity"]);
            obj.addSetting(item,"Along step (px)",domain,"AlongStep");
            obj.addSetting(item,"Cross step (px)",domain,"CrossStep");
            obj.addSetting(item,"Scan width (px)",domain,"Width");
            obj.addSetting(item,"Interpolation",domain,"Interpolation",["linear","nearest","cubic"]);
            obj.addSetting(item,"Smoothing (samples)",domain,"Smoothing");
            obj.addSetting(item,"Normalize",domain,"Normalize");
            obj.addColorSetting(item,"Order color",domain,"OrderColor");
            obj.addSetting(item,"Order width",domain,"OrderWidth");
            obj.addSetting(item,"Order style",domain,"OrderStyle",["-","--",":","-."]);
            obj.addColorSetting(item,"Intensity color",domain,"IntensityColor");
            obj.addSetting(item,"Intensity width",domain,"IntensityWidth");
            obj.addSetting(item,"Intensity style",domain,"IntensityStyle",["-","--",":","-."]);
        end

        function buildScatterPlotControls(obj)
        %BUILDSCATTERPLOTCONTROLS Bind scatter variables and appearance settings.

            [tabs,dataPane,pointsPane,shapePane] = obj.buildPlotSettingsTabs( ...
                "Scatterplot",["Data","Points","Hulls"]);
            variables = oops.model.ObjectMeasurements.plottableNames(obj.Project);
            obj.addSetting(dataPane,"X variable","ScatterPlot","XVariable",variables);
            obj.addSetting(dataPane,"Y variable","ScatterPlot","YVariable",variables);

            % Show readable labels while retaining model property names as values.
            labels = oops.model.ObjectMeasurements.labels(variables,obj.Project);
            obj.SettingsUI.ScatterPlot.XVariable.Items = cellstr(labels);
            obj.SettingsUI.ScatterPlot.YVariable.Items = cellstr(labels);

            % Data selection and grouping.
            obj.addSetting(dataPane,"Group points by","ScatterPlot","GroupingType",["Group","Label"]);
            obj.addSetting(dataPane,"Color points by","ScatterPlot","ColorMode",["Group","Label","Magnitude"]);
            obj.addSetting(dataPane,"Groups included", ...
                "ScatterPlot","GroupsIncluded",["All","Current","Selected"]);
            obj.addSetting(dataPane,"Labels included", ...
                "ScatterPlot","LabelsIncluded",["All","Current","Selected"]);

            % Point-marker visibility and appearance.
            obj.addSetting(pointsPane,"Marker mode","ScatterPlot","MarkerMode",["single","multi","auto"]);
            obj.addSetting(pointsPane,"Marker size","ScatterPlot","MarkerSize");
            obj.addSetting(pointsPane,"Marker line width","ScatterPlot","MarkerLineWidth");
            obj.addModeColorSetting(pointsPane,"Marker face color","ScatterPlot", ...
                "MarkerFaceColorMode","MarkerFaceColor",["Auto","Custom"],"Custom");
            obj.addSetting(pointsPane,"Marker face alpha","ScatterPlot","MarkerFaceAlpha");
            obj.addModeColorSetting(pointsPane,"Marker edge color","ScatterPlot", ...
                "MarkerEdgeColorMode","MarkerEdgeColor",["Auto","Custom"],"Custom");
            obj.addSetting(pointsPane,"Marker edge alpha","ScatterPlot","MarkerEdgeAlpha");

            % Data-tip detail applies to every plotted point.
            obj.addSetting(pointsPane,"Data-tip detail","ScatterPlot", ...
                "DataTipDetail",["Compact","Verbose"]);

            % Optional group hulls and their appearance.
            obj.addSetting(shapePane,"Show hulls","ScatterPlot","HullVisible");
            obj.addSetting(shapePane,"Hull type","ScatterPlot","HullType",["concave","convex"]);
            obj.addSetting(shapePane,"Hull line width","ScatterPlot","HullLineWidth");
            obj.addModeColorSetting(shapePane,"Hull face color","ScatterPlot", ...
                "HullFaceColorMode","HullFaceColor",["auto","Custom"],"Custom");
            obj.addSetting(shapePane,"Hull face alpha","ScatterPlot","HullFaceAlpha");
            obj.addModeColorSetting(shapePane,"Hull edge color","ScatterPlot", ...
                "HullEdgeColorMode","HullEdgeColor",["auto","Custom"],"Custom");
            obj.addSetting(shapePane,"Hull edge alpha","ScatterPlot","HullEdgeAlpha");
            obj.fitPlotSettingsTabs(tabs);
        end

        function buildSwarmPlotControls(obj)
        %BUILDSWARMPLOTCONTROLS Bind violin grouping, variable, and appearance settings.

            [tabs,dataPane,pointsPane,shapePane,errorPane] = obj.buildPlotSettingsTabs( ...
                "Swarmplot",["Data","Points","Violins","Error bars"]);
            variables = oops.model.ObjectMeasurements.plottableNames(obj.Project);
            obj.addSetting(dataPane,"Y variable","SwarmPlot","YVariable",variables);

            % Show readable labels while retaining model property names as values.
            labels = oops.model.ObjectMeasurements.labels(variables,obj.Project);
            obj.SettingsUI.SwarmPlot.YVariable.Items = cellstr(labels);

            % Data selection and grouping.
            obj.addSetting(dataPane,"Group points by","SwarmPlot","GroupingType",["Group","Label","Both"]);
            obj.addSetting(dataPane,"Color points by","SwarmPlot","ColorMode",["Group","Label","Magnitude"]);
            obj.addSetting(dataPane,"Groups included", ...
                "SwarmPlot","GroupsIncluded",["All","Current","Selected"]);
            obj.addSetting(dataPane,"Labels included", ...
                "SwarmPlot","LabelsIncluded",["All","Current","Selected"]);

            % Point visibility followed by all marker-related appearance.
            obj.addSetting(pointsPane,"Show points","SwarmPlot","PointsVisible");
            obj.addSetting(pointsPane,"Marker size","SwarmPlot","MarkerSize");
            obj.addSetting(pointsPane,"Marker line width","SwarmPlot","MarkerLineWidth");
            obj.addSetting(pointsPane,"Jitter width","SwarmPlot","XJitterWidth");
            obj.addModeColorSetting(pointsPane,"Marker face color","SwarmPlot", ...
                "MarkerFaceColorMode","MarkerFaceColor",["Auto","Custom"],"Custom");
            obj.addSetting(pointsPane,"Marker face alpha","SwarmPlot","MarkerFaceAlpha");
            obj.addModeColorSetting(pointsPane,"Marker edge color","SwarmPlot", ...
                "MarkerEdgeColorMode","MarkerEdgeColor",["Auto","Custom"],"Custom");
            obj.addSetting(pointsPane,"Marker edge alpha","SwarmPlot","MarkerEdgeAlpha");

            % Data-tip detail applies to each visible swarm point.
            obj.addSetting(pointsPane,"Data-tip detail","SwarmPlot", ...
                "DataTipDetail",["Compact","Verbose"]);

            % Violin visibility followed by fill and outline appearance.
            obj.addSetting(shapePane,"Show violins","SwarmPlot","ViolinOutlinesVisible");
            obj.addSetting(shapePane,"Violin line width","SwarmPlot","ViolinLineWidth");
            obj.addModeColorSetting(shapePane,"Violin face color","SwarmPlot", ...
                "ViolinFaceColorMode","ViolinFaceColor",["auto","Custom"],"Custom");
            obj.addSetting(shapePane,"Violin face alpha","SwarmPlot","ViolinFaceAlpha");
            obj.addModeColorSetting(shapePane,"Violin edge color","SwarmPlot", ...
                "ViolinEdgeColorMode","ViolinEdgeColor",["auto","Custom"],"Custom");
            obj.addSetting(shapePane,"Violin edge alpha","SwarmPlot","ViolinEdgeAlpha");

            % Error-bar visibility followed by summary statistics and appearance.
            obj.addSetting(errorPane,"Show error bars","SwarmPlot","ErrorBarsVisible");
            obj.addSetting(errorPane,"Central statistic","SwarmPlot", ...
                "CentralStatistic",["mean","median"]);
            obj.addSetting(errorPane,"Error statistic","SwarmPlot", ...
                "ErrorStatistic",["std","sem","iqr"]);
            obj.addSetting(errorPane,"Central line width","SwarmPlot","CentralStatLineWidth");
            obj.addSetting(errorPane,"Error-bar line width","SwarmPlot","ErrorBarsLineWidth");
            obj.addModeColorSetting(errorPane,"Error-bar color","SwarmPlot", ...
                "ErrorBarsColorMode","ErrorBarsColor",["auto","Custom"],"Custom");
            obj.fitPlotSettingsTabs(tabs);
        end

        function [tabs,varargout] = buildPlotSettingsTabs(obj,title,tabNames)
        %BUILDPLOTSETTINGSTABS Fill the accordion pane with scrollable tab grids.

            pane = obj.SettingsAccordion.getItem(title).Pane;
            set(pane,'ColumnWidth',{'1x'},'Padding',0, ...
                'RowSpacing',0,'ColumnSpacing',0);
            [tabs,varargout] = oops.app.createTabs(pane,tabNames);
            tabs.Layout.Row = 1;
            tabs.Layout.Column = 1;
            for k = 1:numel(varargout)
                varargout{k}.Scrollable = "on";
            end
        end

        function fitPlotSettingsTabs(obj,tabs)
        %FITPLOTSETTINGSTABS Size the accordion row from the active tab's rows.

            tabs.FittedHeightChangedFcn = @(src,~) obj.resizePlotSettingsTabs(src);
            tabs.HeightMode = "fit";
            obj.resizePlotSettingsTabs(tabs);
        end

        function resizePlotSettingsTabs(~,tabs)
        %RESIZEPLOTSETTINGSTABS Fit the accordion to the active tab's natural height.
            tabs.Parent.RowHeight = {tabs.FittedHeight};
        end

        function buildPolarHistogramControls(obj)
        %BUILDPOLARHISTOGRAMCONTROLS Bind scope, angular data, and appearance.

            item = "Polar histogram";
            domain = "PolarHistogram";
            variables = ["AzimuthMean","MidlineRelativeAzimuthMean", ...
                "NormalRelativeAzimuthMean","MidlineOrientationMean"];

            obj.addSetting(item,"Data",domain,"DataSource",["Group","Image"]);
            obj.addSetting(item,"Variable",domain,"Variable",variables);
            obj.SettingsUI.PolarHistogram.Variable.Items = cellstr( ...
                oops.model.ObjectMeasurements.labels(variables));
            obj.addSetting(item,"Number of bins",domain,"BinCount",[12 24 48 96]);

            % Wedge fill followed by wedge outline appearance.
            obj.addModeColorSetting(item,"Face color",domain, ...
                "WedgeFaceColorMode","WedgeFaceColor",["flat","interp","custom"],"custom");
            obj.addSetting(item,"Face alpha",domain,"WedgeFaceAlpha");
            obj.addModeColorSetting(item,"Edge color",domain, ...
                "WedgeEdgeColorMode","WedgeEdgeColor",["flat","interp","custom"],"custom");
            obj.addSetting(item,"Wedge line width",domain,"WedgeLineWidth");

            % Grid, label, circle, and axes appearance.
            obj.addColorSetting(item,"Gridlines",domain,"GridlinesColor");
            obj.addSetting(item,"Gridline width",domain,"GridlinesLineWidth");
            obj.addColorSetting(item,"Labels",domain,"LabelsColor");
            obj.addColorSetting(item,"Circle background",domain,"CircleBackgroundColor");
            obj.addColorSetting(item,"Circle edge",domain,"CircleColor");
            obj.addSetting(item,"Circle edge width",domain,"CircleLineWidth");
            obj.addColorSetting(item,"Background",domain,"BackgroundColor");
        end

        function addColorSetting(obj,title,label,domain,name)
        %ADDCOLORSETTING Add a native RGB picker with the standard config binding.

            pane = obj.SettingsAccordion.getItem(title).Pane;

            if isempty(pane.Children)
                set(pane,'ColumnWidth',{'1x',obj.AccordionControlWidth},'RowHeight',{}, ...
                    'Padding',[5 5 5 5],'ColumnSpacing',5,'RowSpacing',5);
            end

            row = numel(pane.RowHeight)+1;
            pane.RowHeight{row} = 'fit';

            text = uilabel(pane,'Text',label,'FontColor',[.85 .85 .85]);
            text.Layout.Row = row;
            text.Layout.Column = 1;

            control = uicolorpicker(pane, ...
                'Value',obj.Settings.(domain).(name), ...
                'ValueChangedFcn',@(src,~) obj.runCallback(@() obj.onSettingEdited(src)));
            control.Layout.Row = row;
            control.Layout.Column = 2;
            control.UserData = struct('Domain',domain,'Name',name);
            obj.SettingsUI.(domain).(name) = control;
        end

        function addModeColorSetting(obj,title,label,domain,modeName,colorName,choices,customValue)
        %ADDMODECOLORSETTING Place a color mode and its picker on one row.

            if isa(title,'matlab.ui.container.GridLayout')
                pane = title;
            else
                pane = obj.SettingsAccordion.getItem(title).Pane;
            end

            if ~isfield(obj.SettingsUI,domain)
                obj.SettingsUI.(domain) = struct();
            end

            if isempty(pane.Children)
                set(pane,'ColumnWidth',{'1x',obj.AccordionControlWidth},'RowHeight',{}, ...
                    'Padding',[5 5 5 5],'ColumnSpacing',5,'RowSpacing',5);
            end

            % One labeled row whose value cell contains the mode and picker.
            row = numel(pane.RowHeight)+1;
            pane.RowHeight{row} = 'fit';

            text = uilabel(pane,'Text',label,'FontColor',[.85 .85 .85]);
            text.Layout.Row = row;
            text.Layout.Column = 1;

            controls = uigridlayout(pane,[1 2], ...
                'RowHeight',{'fit'},'ColumnWidth',{'1x','fit'}, ...
                'Padding',0,'ColumnSpacing',5,'BackgroundColor',[.18 .18 .18]);
            controls.Layout.Row = row;
            controls.Layout.Column = 2;

            mode = uidropdown(controls, ...
                'Items',cellstr(string(choices)), ...
                'ItemsData',cellstr(string(choices)), ...
                'Value',obj.Settings.(domain).(modeName), ...
                'ValueChangedFcn',@(src,~) obj.runCallback( ...
                    @() obj.onPairedColorModeEdited(src)));
            mode.Layout.Column = 1;
            mode.BackgroundColor = [.3 .3 .3];
            mode.FontColor = [.9 .9 .9];

            color = uicolorpicker(controls, ...
                'Value',obj.Settings.(domain).(colorName), ...
                'ValueChangedFcn',@(src,~) obj.runCallback(@() obj.onSettingEdited(src)));
            color.Layout.Column = 2;

            mode.UserData = struct('Domain',domain,'Name',modeName, ...
                'ColorControl',color,'CustomValue',string(customValue));
            color.UserData = struct('Domain',domain,'Name',colorName);
            obj.SettingsUI.(domain).(modeName) = mode;
            obj.SettingsUI.(domain).(colorName) = color;
            obj.refreshPairedColorControl(mode);
        end

        function buildLabels(obj)
        %BUILDLABELS Display the project label registry and its active shortcut target.

            % Accordion item grid containing the project label list.
            pane = obj.SettingsAccordion.getItem("Labels").Pane;
            set(pane,'RowHeight',{140},'ColumnWidth',{'1x'},'Padding',0);

            % Plain tree selection chooses the active label; object checks remain separate.
            obj.LabelsTree = uitree(pane,'checkbox','Tag','oops.labels', ...
                'BackgroundColor',obj.Settings.GUIStyle.TreeBackgroundColor, ...
                'FontColor',obj.Settings.GUIStyle.TreeFontColor, ...
                'SelectionChangedFcn',@(~,~) obj.runCallback(@() obj.onLabelSelected()), ...
                'CheckedNodesChangedFcn',@(~,~) obj.runCallback(@() obj.onLabelChecksChanged()));
            obj.LabelsTree.Tooltip = ...
                'Highlight to activate a label; check labels for batch operations and plots.';
            obj.LabelsTree.ContextMenu = obj.labelMenu("");
            obj.refreshLabels();
        end

        function tree = buildTree(obj,title,height)
        %BUILDTREE Highlight one active child; check any number of batch children.

            % Accordion item grid that owns the controls being created or updated.
            pane = obj.SettingsAccordion.getItem(title).Pane;
            set(pane,'RowHeight',{height},'ColumnWidth',{'1x'},'Padding',0);

            % Checkbox tree separating highlighted active state from checked batch state.
            tree = uitree(pane,'checkbox','Tag',char("oops."+lower(title)), ...
                'BackgroundColor',obj.Settings.GUIStyle.TreeBackgroundColor, ...
                'FontColor',obj.Settings.GUIStyle.TreeFontColor, ...
                'SelectionChangedFcn',@(src,~) obj.runCallback(@() obj.onTreeChanged(src,title,false)), ...
                'CheckedNodesChangedFcn',@(src,~) obj.runCallback(@() obj.onTreeChanged(src,title,true)));
            tree.Tooltip = 'Highlight to activate; check boxes for batch operations.';
            tree.ContextMenu = obj.navigationMenu(title,"");
        end

        function buildSummary(obj)
        %BUILDSUMMARY Keep domain selection independent of navigation and views.

            % Accordion item grid that owns the controls being created or updated.
            pane = obj.SettingsAccordion.getItem("Summary").Pane;
            set(pane,'ColumnWidth',{'1x'},'RowHeight',{350},'Padding',0);
            [obj.SummaryTabs,panes] = oops.app.createTabs(pane,["Project","Image","Group","Object"]);
            for k = 1:numel(panes)
                grid = panes{k};
                set(grid,Padding=0,RowHeight={'1x'},ColumnWidth={'1x'});
                uitable(grid,'ColumnName',{},'ColumnEditable',false);
            end
            obj.SummaryTabs.SelectionChangedFcn = @(~,~) obj.runCallback(@() obj.refreshSummary());
            obj.refreshSummary();
        end

        function refreshSummary(obj)
        %REFRESHSUMMARY Resolve the active domain and assign only changed table data.
        % This path deliberately does not refresh viewers or navigation controls.

            if obj.Closing || isempty(obj.SummaryTabs) || obj.SummaryTabs.SelectedTab == ""
                return;
            end

            tab = obj.SummaryTabs.SelectedTab;
            pane = obj.SummaryTabs.getPane(tab);
            obj.SummaryTable = pane.Children;
            member = [];
            if ~isempty(obj.Project)
                switch tab
                    case "Project"
                        member = obj.Project;
                    case "Group"
                        member = obj.Project.ActiveGroup;
                    case "Image"
                        member = obj.Project.ActiveImage;
                    case "Object"
                        member = obj.Project.ActiveObject;
                end
            end

            % Summary table for that member, empty when no member is active.
            data = [];

            if ~isempty(member)
                data = member.SummaryTable;
            end

            if ~isequaln(obj.SummaryTable.Data,data)
                obj.SummaryTable.Data = data;
            end

        end

        function addSetting(obj,title,label,domain,name,choices)
        %ADDSETTING Register a typed setting control with a shared edit callback.
        % UserData is the binding; setters and model events remain the source of truth.

            if nargin < 6
                choices = [];
            end

            % Accordion item grid that owns the controls being created or updated.
            if isa(title,'matlab.ui.container.GridLayout')
                pane = title;
            else
                pane = obj.SettingsAccordion.getItem(title).Pane;
            end

            if ~isfield(obj.SettingsUI,domain)
                obj.SettingsUI.(domain) = struct();
            end

            if isempty(pane.Children)
                set(pane,'ColumnWidth',{'1x',obj.AccordionControlWidth},'RowHeight',{},'Padding',[5 5 5 5], ...
                    'ColumnSpacing',5,'RowSpacing',5);
            end

            % Next grid row allocated for this control or label.
            row = numel(pane.RowHeight)+1;
            pane.RowHeight{row} = 'fit';

            % Label displaying the setting's user-facing name.
            text = uilabel(pane,'Text',label,'FontColor',[.85 .85 .85]);
            text.Layout.Row = row;
            text.Layout.Column = 1;

            % Current setting value used to select and initialize the control type.
            value = obj.Settings.(domain).(name);

            % Shared edit callback that resolves the control's stored binding.
            callback = @(src,~) obj.runCallback(@() obj.onSettingEdited(src));

            if ~isempty(choices)

                if isnumeric(choices)

                    % Readable dropdown labels for the supplied choices.
                    items = cellstr(string(choices));

                    % Dropdown item data preserving the choices' numeric/text value types.
                    values = choices;
                else
                    items = cellstr(string(choices));
                    values = cellstr(string(choices));
                end

                % Bound UI component being constructed or synchronized.
                control = uidropdown(pane,'Items',items,'ItemsData',values,'Value',value, ...
                    'ValueChangedFcn',callback);
            elseif islogical(value)
                control = uicheckbox(pane,'Text','','Value',value,'ValueChangedFcn',callback);
            elseif isnumeric(value)
                control = uieditfield(pane,'numeric','Value',value,'ValueChangedFcn',callback);
            else
                control = uieditfield(pane,'text','Value',char(value),'ValueChangedFcn',callback);
            end

            control.Layout.Row = row;
            control.Layout.Column = 2;

            if isprop(control,'BackgroundColor')
                control.BackgroundColor = [.3 .3 .3];
            end

            if isprop(control,'FontColor')
                control.FontColor = [.9 .9 .9];
            end

            control.UserData = struct('Domain',domain,'Name',name);
            obj.SettingsUI.(domain).(name) = control;
        end

        function addSectionLabel(obj,title,label)
        %ADDSECTIONLABEL Separate chronological stages without another nested panel.

            % Accordion item grid that owns the controls being created or updated.
            pane = obj.SettingsAccordion.getItem(title).Pane;

            % Next grid row allocated for this control or label.
            row = numel(pane.RowHeight)+1;
            pane.RowHeight{row} = 'fit';

            % Bound UI component being constructed or synchronized.
            control = uilabel(pane,'Text',label,'FontWeight','bold','FontColor',[.85 .85 .85]);
            control.Layout.Row = row;
            control.Layout.Column = [1 2];
        end

        function buildSegmentationAdjustments(obj,definitions)
        %BUILDSEGMENTATIONADJUSTMENTS Build scalar controls from algorithm metadata.

            % Accordion item grid that owns the controls being created or updated.
            pane = obj.SettingsAccordion.getItem("Mask").Pane;

            % Read each algorithm's control definitions.
            for definitionIndex = 1:numel(definitions)

                definition = definitions(definitionIndex);

                % Valid structure field used only to retain this algorithm's controls.
                algorithmField = matlab.lang.makeValidName(definition.ID);

                % Create a scalar slider for each adjustable algorithm parameter.
                parameters = definition.ParameterDefinitions;

                for k = 1:numel(parameters)
                    parameter = parameters(k);

                    if ~parameter.Adjustable
                        continue;
                    end

                    % Next grid row allocated for this control or label.
                    row = numel(pane.RowHeight)+1;
                    pane.RowHeight{row} = 'fit';

                    % Bound UI component being constructed or synchronized.
                    control = matlabx.ui.control.Slider(pane,'Title',char(parameter.Label), ...
                        'ValueMode','scalar','Limits',parameter.Limits, ...
                        'Value',mean(parameter.Limits),'ValueDisplayFormat','%.2f', ...
                        'FontColor',[.9 .9 .9], ...
                        'BackgroundColor',obj.Settings.GUIStyle.AccordionPaneBackgroundColor, ...
                        'EditFieldBackgroundColor',obj.Settings.GUIStyle.EditfieldBackgroundColor, ...
                        'EditFieldFontColor',obj.Settings.GUIStyle.EditfieldFontColor, ...
                        'ValueChangingFcn',@(src,~) obj.runCallback(@() obj.onSegmentationAdjustment(src,false)), ...
                        'ValueChangedFcn',@(src,~) obj.runCallback(@() obj.onSegmentationAdjustment(src,true)));
                    control.Layout.Row = row;
                    control.Layout.Column = [1 2];
                    control.UserData = struct('Algorithm',definition.ID,'Name',parameter.Name);
                    obj.SegmentationUI.(algorithmField).(parameter.Name) = control;
                end

            end

            row = numel(pane.RowHeight)+1;
            pane.RowHeight{row} = 'fit';

            % Label reporting the committed recipe and retained-object counts.
            status = uilabel(pane,'Text','Run segmentation to adjust parameters.', ...
                'FontColor',[.85 .85 .85]); status.Layout.Row = row; status.Layout.Column = [1 2];
            obj.SegmentationUI.Status = status;
            row = row+1;
            pane.RowHeight{row} = 'fit';

            % Button restoring the algorithm-selected segmentation parameters.
            reset = uibutton(pane,'Text','Reset to automatic', ...
                'ButtonPushedFcn',@(~,~) obj.runCallback(@() obj.resetSegmentationAdjustment()));
            reset.Layout.Row = row;
            reset.Layout.Column = [1 2];
            obj.SegmentationUI.Reset = reset;
        end

        function refreshSegmentationControls(obj)
        %REFRESHSEGMENTATIONCONTROLS Show parameters for the selected algorithm.

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            % Project algorithm currently selected for new segmentation runs.
            algorithm = obj.Settings.Segmentation.Algorithm;

            % Whether the active image has a committed recipe matching that algorithm.
            ready = ~isempty(image) && ~isempty(image.SegmentationParameters) && ...
                image.SegmentationParameters.Algorithm == algorithm;

            % Accordion item grid that owns the controls being created or updated.
            pane = obj.SettingsAccordion.getItem("Mask").Pane;

            % Whether the selected algorithm exposes any adjustable parameters.
            adjustable = false;

            % Synchronize parameter controls for every algorithm in the catalog.
            definitions = oops.analysis.segment.algorithms();

            for definitionIndex = 1:numel(definitions)

                definition = definitions(definitionIndex);

                % Valid structure field containing this algorithm's controls.
                algorithmField = matlab.lang.makeValidName(definition.ID);

                % Show and populate only the selected algorithm's adjustable controls.
                parameters = definition.ParameterDefinitions;

                for k = 1:numel(parameters)
                    parameter = parameters(k);

                    if ~parameter.Adjustable
                        continue;
                    end

                    % Bound UI component being constructed or synchronized.
                    control = obj.SegmentationUI.(algorithmField).(parameter.Name);

                    % Whether this parameter control belongs to the selected algorithm.
                    visible = definition.ID == algorithm;
                    control.Visible = matlab.lang.OnOffSwitchState(visible);

                    if visible
                        pane.RowHeight{control.Layout.Row} = 'fit';
                        adjustable = true;
                    else
                        pane.RowHeight{control.Layout.Row} = 0;
                    end

                    if isprop(control,'Enable')
                        control.Enable = matlab.lang.OnOffSwitchState(ready && visible);
                    end

                    if ready && visible
                        control.Value = image.SegmentationParameters.Values.(parameter.Name);
                        control.Title = char(parameter.Label+" ("+lower(image.SegmentationParameters.Mode)+")");
                    else
                        control.Value = mean(parameter.Limits);
                        control.Title = char(parameter.Label);
                    end

                end

            end

            % Recipe/status label below the adjustment controls.
            status = obj.SegmentationUI.Status;

            % Automatic-parameter reset button paired with the status label.
            reset = obj.SegmentationUI.Reset;

            % Status label and reset button to show/hide together.
            statusControls = {status,reset};

            % Show or hide the status/reset controls together.
            for k = 1:numel(statusControls)
                control = statusControls{k};
                control.Visible = matlab.lang.OnOffSwitchState(adjustable);

                if adjustable
                    pane.RowHeight{control.Layout.Row} = 'fit';
                else
                    pane.RowHeight{control.Layout.Row} = 0;
                end

            end

            reset.Enable = matlab.lang.OnOffSwitchState(ready);

            if ready

                % Image-local segmentation snapshot used for parameter display or adjustment.
                recipe = image.SegmentationParameters;
                retained = numel(image.Objects);

                if isfield(image.MaskProvenance.Diagnostics,'CandidateCount')
                    candidates = ...
                        image.MaskProvenance.Diagnostics.CandidateCount;
                    status.Text = sprintf('%s: %d of %d objects retained', ...
                        recipe.Mode,retained,candidates);
                else
                    status.Text = sprintf('%s: %d objects retained', ...
                        recipe.Mode,retained);
                end
            else
                status.Text = 'Run segmentation to adjust parameters.';
            end

        end

        function onSegmentationAdjustment(obj,control,commit)
        %ONSEGMENTATIONADJUSTMENT Preview without replacing objects; commit on release.

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            % Control metadata identifying the target algorithm and parameter name.
            binding = control.UserData;

            if isempty(image) || isempty(image.SegmentationParameters) || ...
                    image.SegmentationParameters.Algorithm ~= binding.Algorithm
                obj.refreshSegmentationControls();
                return;
            end

            if commit
                obj.commitSegmentationAdjustment(image,binding.Name,control.Value);
            else
                % Current puncta thresholding is cheap on the cached enhanced image.
                % Future adjustable algorithms may provide their own preview path.

                % Saved projects omit reconstructible enhancement arrays. Load the
                % source and rebuild that cache once before the first live preview.
                oops.analysis.Analyzer.ensureSegmentationCache(image);

                % Image-local segmentation snapshot used for parameter display or adjustment.
                recipe = image.SegmentationParameters.withParameter(binding.Name,control.Value);

                % Algorithm metadata defining its implementation and adjustable controls.
                definition = oops.analysis.segment.algorithms(binding.Algorithm);

                if isempty(definition.PreviewFcn)
                    return;
                end

                % Unfiltered preview foreground produced from cached enhancement.
                candidate = definition.PreviewFcn( ...
                    image.Results.Segmentation,recipe);

                % Filtered preview mask displayed without committing model membership.
                preview = oops.analysis.segment.filter(candidate,image.Results.AverageIntensity,recipe);

                % Left and right panel source names in viewer order.
                names = [obj.Settings.View.LeftSource,obj.Settings.View.RightSource];

                % Left and right ImageAxes handles in panel order.
                viewers = {obj.LeftViewer,obj.RightViewer};

                % Replace only mask-viewer data with the preview; leave model objects untouched.
                for k = find(names == "Mask")
                    viewers{k}.ImageData = matlabx.image.Image5D.fromComponents(preview,Names="Mask");
                end

            end

        end

        function resetSegmentationAdjustment(obj)
        %RESETSEGMENTATIONADJUSTMENT Restore automatic values through the headless analyzer.

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            if isempty(image) || isempty(image.SegmentationParameters)
                return;
            end

            obj.commitSegmentationAdjustment(image,"Automatic",[]);
        end

        function commitSegmentationAdjustment(obj,image,name,value)
        %COMMITSEGMENTATIONADJUSTMENT Perform analysis and one focused UI reconciliation.
        % Keep the guard through activation; neither model events nor cleanup
        % should launch another refresh. Numeric intensity/FPM sources are unchanged.

            % Processing-guard state saved for restoration after this operation.
            previous = obj.Processing;
            obj.Processing = true;

            % Cleanup guard restoring the temporary callback/processing state.
            guard = onCleanup(@() obj.restoreProcessing(previous));
            oops.analysis.Analyzer.adjustSegmentation(image,name,value,obj.Settings);
            obj.reconcileActive();

            % Left and right panel source names in viewer order.
            names = [obj.Settings.View.LeftSource,obj.Settings.View.RightSource];
            obj.ViewerKeys(names == "Mask") = "";
            clear guard;

            if ~previous
                oops.Log.INFO("Refreshing segmentation display for " + image.Name + ".");
                obj.refreshNavigation();
                obj.refreshViewers(false,false);
                obj.refreshSegmentationControls();
            end

        end

        function buildDisplayLimits(obj)
        %BUILDDISPLAYLIMITS Group intensity targets above the fixed order block.

            pane = obj.SettingsAccordion.getItem("Display Limits").Pane;
            set(pane,'RowHeight',{'fit'},'ColumnWidth',{'1x'}, ...
                'Padding',[5 5 5 0],'RowSpacing',0,'ColumnSpacing',0);
            container = uigridlayout(pane,[2 1], ...
                'ColumnWidth',{'1x'},'RowHeight',{'fit','fit'}, ...
                'Padding',0,'RowSpacing',8,'ColumnSpacing',0, ...
                'BackgroundColor',[.18 .18 .18]);
            container.Layout.Row = 1;
            container.Layout.Column = 1;

            intensityGrid = uigridlayout(container,[1 1], ...
                'ColumnWidth',{'1x'},'RowHeight',{'fit'}, ...
                'Padding',0,'RowSpacing',8,'ColumnSpacing',0, ...
                'BackgroundColor',[.18 .18 .18]);
            intensityGrid.Layout.Row = 1;
            orderGrid = uigridlayout(container,[1 1], ...
                'ColumnWidth',{'1x'},'RowHeight',{'fit'}, ...
                'Padding',0,'RowSpacing',0,'ColumnSpacing',0, ...
                'BackgroundColor',[.18 .18 .18]);
            orderGrid.Layout.Row = 2;

            primaryTarget = struct('Kind',"Primary",'Domain',"Intensity",'ChannelID',"");
            orderTarget = struct('Kind',"Order",'Domain',"Order",'ChannelID',"");
            obj.DisplayLimitUI.Container = container;
            obj.DisplayLimitUI.IntensityGrid = intensityGrid;
            obj.DisplayLimitUI.Primary = obj.createDisplayLimitBlock( ...
                intensityGrid,"Primary intensity",primaryTarget,1);
            obj.DisplayLimitUI.Order = obj.createDisplayLimitBlock( ...
                orderGrid,"Order",orderTarget,1);
            obj.DisplayLimitUI.Auxiliary = struct([]);
            obj.rebuildAuxiliaryDisplayLimitControls();
        end

        function block = createDisplayLimitBlock(obj,parent,title,target,row)
        %CREATEDISPLAYLIMITBLOCK Build one complete range and policy editor.

            host = uigridlayout(parent,[3 2], ...
                'ColumnWidth',{'1x',obj.AccordionControlWidth},'RowHeight',{'fit','fit','fit'}, ...
                'Padding',0,'RowSpacing',4,'ColumnSpacing',5, ...
                'BackgroundColor',obj.Settings.GUIStyle.AccordionPaneBackgroundColor);
            host.Layout.Row = row;
            slider = matlabx.ui.control.Slider(host,'Title',char(title), ...
                'ValueMode','range','Limits',[0 1],'Value',[0 1], ...
                'ValueDisplayFormat','%.2f','FontColor',[.9 .9 .9], ...
                'BackgroundColor',obj.Settings.GUIStyle.AccordionPaneBackgroundColor, ...
                'ValueChangingFcn',@(src,~) obj.runCallback( ...
                    @() obj.onDisplayLimitsEdited(src,false)), ...
                'ValueChangedFcn',@(src,~) obj.runCallback( ...
                    @() obj.onDisplayLimitsEdited(src,true)));
            slider.EditFieldBackgroundColor = obj.Settings.GUIStyle.EditfieldBackgroundColor;
            slider.EditFieldFontColor = obj.Settings.GUIStyle.EditfieldFontColor;
            slider.UserData = target;
            slider.Layout.Row = 1;
            slider.Layout.Column = [1 2];

            buttonGrid = uigridlayout(host,[1 4], ...
                'ColumnWidth',{'1x','1x','1x','1x'},'RowHeight',{'fit'}, ...
                'ColumnSpacing',4,'Padding',0,'BackgroundColor',obj.Settings.GUIStyle.AccordionPaneBackgroundColor);
            buttonGrid.Layout.Row = 2;
            buttonGrid.Layout.Column = [1 2];
            reset = uibutton(buttonGrid,'push','Text','Reset', ...
                'ButtonPushedFcn',@(~,~) obj.runCallback( ...
                    @() obj.onDisplayLimitAction(target,"Reset")));
            auto = uibutton(buttonGrid,'push','Text','Auto', ...
                'ButtonPushedFcn',@(~,~) obj.runCallback( ...
                    @() obj.onDisplayLimitAction(target,"Auto")));
            keepAuto = uibutton(buttonGrid,'state','Text','Keep Auto', ...
                'ValueChangedFcn',@(src,~) obj.runCallback( ...
                    @() obj.onDisplayLimitModeChanged(target,"KeepAuto",src.Value)));
            lock = uibutton(buttonGrid,'state','Text','Lock', ...
                'ValueChangedFcn',@(src,~) obj.runCallback( ...
                    @() obj.onDisplayLimitModeChanged(target,"Lock",src.Value)));
            set([reset,auto],'BackgroundColor',obj.Settings.GUIStyle.ButtonBackgroundColor,'FontColor',obj.Settings.GUIStyle.ButtonFontColor);
            set([keepAuto,lock],'BackgroundColor',obj.Settings.GUIStyle.ButtonBackgroundColor,'FontColor',obj.Settings.GUIStyle.ButtonFontColor);

            methodLabel = uilabel(host,'Text','Scaling method', ...
                'FontColor',obj.Settings.GUIStyle.LabelFontColor);
            methodLabel.Layout.Row = 3;
            methodLabel.Layout.Column = 1;
            method = uidropdown(host, ...
                'BackgroundColor',obj.Settings.GUIStyle.DropdownBackgroundColor,'FontColor',obj.Settings.GUIStyle.DropdownFontColor, ...
                'Items',{'Light contrast','Medium contrast','Strong contrast', ...
                    'Zero to max','Data range'}, ...
                'Value','Light contrast', ...
                'ValueChangedFcn',@(src,~) obj.runCallback( ...
                    @() obj.onDisplayAutoScaleMethodChanged(target,string(src.Value))));
            method.Layout.Row = 3;
            method.Layout.Column = 2;
            block = struct('Host',host,'Slider',slider, ...
                'Buttons',struct('Reset',reset,'Auto',auto, ...
                    'KeepAuto',keepAuto,'Lock',lock), ...
                'Method',method,'Target',target);
        end

        function rebuildAuxiliaryDisplayLimitControls(obj)
        %REBUILDAUXILIARYDISPLAYLIMITCONTROLS Match rows to semantic channels.

            if ~isfield(obj.DisplayLimitUI,'IntensityGrid') || ...
                    ~isvalid(obj.DisplayLimitUI.IntensityGrid)
                return;
            end

            if isfield(obj.DisplayLimitUI,'Auxiliary')
                for block = reshape(obj.DisplayLimitUI.Auxiliary,1,[])
                    if isvalid(block.Host), delete(block.Host); end
                end
            end

            definitions = oops.model.ChannelDefinition.empty(0,1);
            if ~isempty(obj.Project)
                definitions = obj.Project.Channels.Channels;
                definitions = definitions([definitions.IsAuxiliary]);
            end

            grid = obj.DisplayLimitUI.IntensityGrid;
            grid.RowHeight = repmat({'fit'},1,1+numel(definitions));
            obj.DisplayLimitUI.Primary.Host.Layout.Row = 1;
            blocks = struct([]);

            for k = 1:numel(definitions)
                target = struct('Kind',"Auxiliary",'Domain',"Auxiliary", ...
                    'ChannelID',definitions(k).ID);
                block = obj.createDisplayLimitBlock( ...
                    grid,definitions(k).Name,target,k+1);

                % A fieldless struct([]) cannot accept a subscripted
                % assignment from the first fully defined block.
                if k == 1
                    blocks = block;
                else
                    blocks(k) = block; %#ok<AGROW>
                end
            end
            obj.DisplayLimitUI.Auxiliary = blocks;
        end

        function refreshDisplayLimits(obj)
        %REFRESHDISPLAYLIMITS Show effective limits while preserving stored manual values.

            image = obj.Project.ActiveImage;

            % Use the semantic primary-channel identity just as auxiliary rows
            % use their channel names. The generic label remains useful before
            % an image or channel definition is available.
            primaryTitle = "Primary intensity";
            if ~isempty(image) && ~isempty(image.PrimaryChannel) && ...
                    strlength(strtrim(image.PrimaryChannel.Name)) > 0
                primaryTitle = image.PrimaryChannel.Name;
            end
            if string(obj.DisplayLimitUI.Primary.Slider.Title) ~= primaryTitle
                obj.DisplayLimitUI.Primary.Slider.Title = char(primaryTitle);
            end

            blocks = {obj.DisplayLimitUI.Primary};
            for auxiliaryBlock = reshape(obj.DisplayLimitUI.Auxiliary,1,[])
                blocks{end+1} = auxiliaryBlock; %#ok<AGROW>
            end
            blocks{end+1} = obj.DisplayLimitUI.Order;

            for k = 1:numel(blocks)
                block = blocks{k};
                [ready,value,bounds,integerDisplay,policy] = ...
                    obj.resolveDisplayLimitTarget(image,block.Target);
                state = matlab.lang.OnOffSwitchState(ready);

                % MATLABX Slider currently has no public interaction-state
                % property. Keep this guarded so the surrounding native
                % controls can still reflect availability without preventing
                % GUI construction.
                if isprop(block.Slider,'Enable')
                    block.Slider.Enable = state;
                end

                block.Method.Enable = state;

                for name = ["Reset","Auto","KeepAuto","Lock"]
                    block.Buttons.(name).Enable = state;
                end

                block.Buttons.KeepAuto.Value = policy.KeepAuto;
                block.Buttons.Lock.Value = policy.Lock;
                block.Method.Value = char(policy.AutoScaleMethod);

                if integerDisplay
                    block.Slider.ValueDisplayFormat = '%d';
                    block.Slider.RoundValues = 'on';
                    block.Slider.RoundDigits = 0;
                else
                    block.Slider.ValueDisplayFormat = '%.2f';
                    block.Slider.RoundValues = 'off';
                end

                obj.refreshDisplayLimitColormap(block,image);
                block.Slider.Limits = bounds;
                block.Slider.Value = value;
            end

        end

        function refreshDisplayLimitColormap(obj,block,image)
        %REFRESHDISPLAYLIMITCOLORMAP Show the target's effective color ramp.

            target = block.Target;
            definition = oops.model.ChannelDefinition.empty(0,1);

            if target.Kind == "Primary"
                mode = obj.Settings.Display.IntensityColorMode;
                if ~isempty(image), definition = image.PrimaryChannel; end
                fallbackDomain = "Intensity";
            elseif target.Kind == "Auxiliary"
                mode = obj.Settings.Display.IntensityColorMode;
                if ~isempty(obj.Project)
                    definition = obj.Project.Channels.findByID(target.ChannelID);
                end
                fallbackDomain = "Intensity";
            else
                mode = obj.Settings.Display.OrderColorMode;
                fallbackDomain = "Order";
            end

            if mode == "colors"
                if ~isempty(definition)
                    color = oops.render.canonicalComponentColor(definition.Color);
                    if color == "", color = "gray"; end
                    [~,rgb] = matlabx.image.normalizeComponentColor(color);
                    identity = definition.ID+":"+sprintf('%.17g,',rgb);
                else
                    color = "gray";
                    if fallbackDomain ~= "Intensity"
                        color = obj.Settings.Colormaps.(fallbackDomain+"Color");
                    end
                    [~,rgb] = matlabx.image.normalizeComponentColor( ...
                        color);
                    identity = fallbackDomain+":"+sprintf('%.17g,',rgb);
                end
                map = linspace(0,1,256)'.*rgb;
                key = "colors:"+identity;
            else
                if ~isempty(definition)
                    name = definition.Colormap;
                    category = definition.ColormapCategory;
                    map = matlabx.colors.maps.Registry.map(name,category);
                    identity = definition.ID+":"+category+":"+name;
                else
                    name = obj.Settings.Colormaps.(fallbackDomain);
                    category = obj.Settings.Colormaps.(fallbackDomain+"Category");
                    map = oops.render.colormap( ...
                        obj.Settings.Colormaps,fallbackDomain);
                    identity = fallbackDomain+":"+category+":"+name;
                end
                key = "luts:"+identity;
            end

            % Assigning a Slider colormap updates its filled patch. Avoid that
            % work during routine navigation when appearance is unchanged.
            previousKey = string(block.Host.UserData);
            if isempty(previousKey) || previousKey ~= key
                block.Slider.Colormap = map;
                block.Host.UserData = key;
            end
        end

        function [ready,value,bounds,integerDisplay,policy,ranges] = ...
                resolveDisplayLimitTarget(obj,image,target)
        %RESOLVEDISPLAYLIMITTARGET Resolve data, policy, and formatting for one row.

            ready = ~isempty(image);
            value = [0 1];
            bounds = [0 1];
            integerDisplay = false;
            ranges = struct('Reset',[0 1],'Auto',[0 1]);

            if target.Kind == "Auxiliary"
                policy = obj.Settings.Display.auxiliaryPolicy(target.ChannelID);
                if ready
                    assignment = image.getAuxiliaryChannel(target.ChannelID);
                    ready = ~isempty(assignment);
                end

                if ready
                    [value,bounds,ranges] = oops.render.auxiliaryDisplayLimits( ...
                        assignment,obj.Settings);
                    componentClass = string(assignment.Input.getComponentClass( ...
                        assignment.ComponentIndex));
                    integerDisplay = startsWith(componentClass,"uint") || ...
                        startsWith(componentClass,"int");
                end
                return;
            end

            domain = target.Domain;
            policy = struct( ...
                'KeepAuto',obj.Settings.Display.("KeepAutoDisplay"+domain), ...
                'Lock',obj.Settings.Display.("LockDisplay"+domain), ...
                'LockedRange',obj.Settings.Display.("LockedDisplayRange"+domain), ...
                'AutoScaleMethod',obj.Settings.Display.(domain+"AutoScaleMethod"));

            if ready
                [value,bounds,ranges] = oops.render.displayLimits( ...
                    image,domain,obj.Settings);
                if domain == "Intensity"
                    [detectorLimits,~] = oops.analysis.detectorRange(image.Input);
                    integerDisplay = ~isempty(detectorLimits);
                end
            end
        end

        function onDisplayLimitsEdited(obj,control,commit)
        %ONDISPLAYLIMITSEDITED Preview both viewers; persist only when editing finishes.

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            if isempty(image)
                return;
            end

            target = control.UserData;

            % Range selected by the intensity/order display-limit slider.
            value = control.Value;

            if target.Kind == "Primary"
                value = oops.render.normalizeIntensityDisplayRange(image,value);
            end

            if value(1) >= value(2)
                obj.refreshDisplayLimits();
                return;
            end

            if commit

                % Existing processing state restored after the atomic policy update.
                previous = obj.Processing;
                obj.Processing = true;
                guard = onCleanup(@() obj.restoreProcessing(previous));
                obj.storeDisplayTargetRange(image,target,value);
                obj.setDisplayTargetPolicy(target,"KeepAuto",false);
                policy = obj.displayTargetPolicy(target);
                if policy.Lock, obj.setDisplayTargetPolicy(target,"LockedRange",value); end

                clear guard;

                if ~previous
                    obj.applyDisplayRangeToViewers(target,value);
                    obj.refreshDisplayLimits();
                end
            else
                obj.applyDisplayRangeToViewers(target,value);

            end

        end

        function onDisplayLimitAction(obj,target,action)
        %ONDISPLAYLIMITACTION Apply a one-shot Reset or Auto range to the active image.

            % Active image receiving the newly calculated stored display range.
            image = obj.Project.ActiveImage;

            if isempty(image)
                return;
            end

            [ready,~,~,~,~,ranges] = obj.resolveDisplayLimitTarget(image,target);
            if ~ready, return; end
            value = ranges.(action);

            if target.Kind == "Primary"
                value = oops.render.normalizeIntensityDisplayRange(image,value);
            end

            % Existing processing state restored after the atomic policy update.
            previous = obj.Processing;
            obj.Processing = true;
            guard = onCleanup(@() obj.restoreProcessing(previous));
            obj.storeDisplayTargetRange(image,target,value);
            obj.setDisplayTargetPolicy(target,"KeepAuto",false);
            policy = obj.displayTargetPolicy(target);
            if policy.Lock, obj.setDisplayTargetPolicy(target,"LockedRange",value); end

            clear guard;

            if ~previous
                obj.applyDisplayRangeToViewers(target,value);
                obj.refreshDisplayLimits();
            end

        end

        function onDisplayLimitModeChanged(obj,target,mode,value)
        %ONDISPLAYLIMITMODECHANGED Enable an exclusive navigation scaling policy.

            % Active image supplies the effective range captured when Lock is enabled.
            image = obj.Project.ActiveImage;

            if isempty(image)
                obj.refreshDisplayLimits();
                return;
            end

            % Existing processing state restored after the atomic policy update.
            previous = obj.Processing;
            obj.Processing = true;
            guard = onCleanup(@() obj.restoreProcessing(previous));

            if mode == "Lock" && value
                [ready,current] = obj.resolveDisplayLimitTarget(image,target);
                if ~ready, return; end
                obj.setDisplayTargetPolicy(target,"LockedRange",current);
            end

            obj.setDisplayTargetPolicy(target,mode,logical(value));
            clear guard;

            if ~previous
                [ready,current] = obj.resolveDisplayLimitTarget(image,target);
                if ready
                    obj.applyDisplayRangeToViewers(target,current);
                end
                obj.refreshDisplayLimits();
            end

        end

        function onDisplayAutoScaleMethodChanged(obj,target,value)
        %ONDISPLAYAUTOSCALEMETHODCHANGED Store a method and refresh Keep Auto views.

            previous = obj.Processing;
            obj.Processing = true;
            guard = onCleanup(@() obj.restoreProcessing(previous));
            obj.setDisplayTargetPolicy(target,"AutoScaleMethod",value);
            policy = obj.displayTargetPolicy(target);
            clear guard;

            if ~previous
                if policy.KeepAuto
                    image = obj.Project.ActiveImage;
                    if ~isempty(image)
                        [ready,current] = obj.resolveDisplayLimitTarget(image,target);
                        if ready
                            obj.applyDisplayRangeToViewers(target,current);
                        end
                    end
                    obj.refreshDisplayLimits();
                else
                    obj.refreshDisplayLimits();
                end
            end
        end

        function policy = displayTargetPolicy(obj,target)
        %DISPLAYTARGETPOLICY Return a uniform policy record for any target.

            if target.Kind == "Auxiliary"
                policy = obj.Settings.Display.auxiliaryPolicy(target.ChannelID);
            else
                domain = target.Domain;
                policy = struct( ...
                    'KeepAuto',obj.Settings.Display.("KeepAutoDisplay"+domain), ...
                    'Lock',obj.Settings.Display.("LockDisplay"+domain), ...
                    'LockedRange',obj.Settings.Display.("LockedDisplayRange"+domain), ...
                    'AutoScaleMethod',obj.Settings.Display.(domain+"AutoScaleMethod"));
            end
        end

        function setDisplayTargetPolicy(obj,target,name,value)
        %SETDISPLAYTARGETPOLICY Store one policy field through its settings API.

            if target.Kind == "Auxiliary"
                obj.Settings.Display.setAuxiliaryPolicy(target.ChannelID,name,value);
                return;
            end

            domain = target.Domain;
            switch name
                case {"KeepAuto","Lock"}
                    obj.Settings.Display.(name+"Display"+domain) = value;
                case "LockedRange"
                    obj.Settings.Display.("LockedDisplayRange"+domain) = value;
                case "AutoScaleMethod"
                    obj.Settings.Display.(domain+"AutoScaleMethod") = value;
            end
        end

        function storeDisplayTargetRange(~,image,target,value)
        %STOREDISPLAYTARGETRANGE Commit a manual range to its image-owned location.

            if target.Kind == "Auxiliary"
                image.setAuxiliaryDisplayRange(target.ChannelID,value);
            else
                image.setDisplayRange(target.Domain,value);
            end
        end

        function buildViewers(obj)
        %BUILDVIEWERS Nest each ImageAxes in its own panel/grid; span both columns with log.

            % Panel titles for the two persistent viewer containers.
            panels = gobjects(1,2);

            % Create the left/right panel, nested grid, and persistent ImageAxes.
            for k = 1:2

                % Left/right label identifying the current viewer panel.
                side = ["Left","Right"];
                side = side(k);
                panels(k) = uipanel(obj.CenterPane,'Title',char(side),'FontSize',12, ...
                    'BorderWidth',0, ...
                    'Tag',char("oops."+lower(side)+"Panel"),'BackgroundColor',obj.Settings.GUIStyle.PanelTitleBackgroundColor);
                panels(k).Layout.Row = 1;
                panels(k).Layout.Column = k;

                % Nested grid allocating the ImageAxes inside its panel.
                grid = uigridlayout(panels(k),[1 1],'Padding',0, ...
                    'RowHeight',{'1x'},'ColumnWidth',{'1x'},'BackgroundColor',obj.Settings.GUIStyle.PanelBackgroundColor);
                obj.ViewerGrids{k} = grid;

                % Persistent ImageAxes created for the current panel.
                viewer = matlabx.ui.axes.ImageAxes(grid,'Name',char(side+"Viewer"), ...
                    'CData',[],'Tools',{'Zoom','Mask','Boundaries','RectangleSelect','LassoSelect','Colorbar','DisplayLimits','ExportView'},'Colormap',gray(256), ...
                    'CLim',[0 1],'FontSize',12);
                viewer.Tools.RectangleSelect.TargetTypes = "Boundary";
                viewer.Tools.LassoSelect.TargetTypes = "Boundary";

                % One collection batches all model-object geometry while the
                % native tool owns activation, selection, and deletion gestures.
                collection = viewer.Overlays.createBoundaryCollection();
                boundaryTool = viewer.Tools.Boundaries;
                boundaryTool.BoundaryActivatedFcn = ...
                    @(~,d) obj.runCallback(@() obj.onObjectBoundaryActivated(d));
                boundaryTool.BoundarySelectionChangedFcn = ...
                    @(~,d) obj.runCallback(@() obj.onObjectBoundarySelectionChanged(d));
                boundaryTool.BoundariesDeleteRequestedFcn = ...
                    @(~,d) obj.runCallback(@() obj.onObjectBoundariesDeleteRequested(d));

                % Boundaries start hidden. Turning the collection back on asks
                % OOPS to populate the current image before it is displayed.
                viewer.disableTool("Boundaries");
                obj.ViewerListeners(end+1) = addlistener(collection,'Visible','PostSet', ...
                    @(~,~) obj.runCallback(@() ...
                    obj.onBoundaryCollectionVisibilityChanged(collection)));
                obj.ObjectBoundaryCollections{k} = collection;

                % Passive axial field uses MATLABX's application-overlay layer.
                field = oops.render.OrientationField();
                mount = viewer.mountOverlay(field);
                mount.Visible = 'off';
                tool = oops.ui.axes.tools.OrientationField(viewer,mount);
                tool.RefreshRequestedFcn = @(~,~) obj.runCallback(@() ...
                    obj.refreshOrientationFields([obj.Settings.View.LeftSource, ...
                    obj.Settings.View.RightSource]));
                viewer.installTool(tool);
                obj.OrientationFields{k} = field;
                obj.OrientationFieldTools{k} = tool;

                if k == 1
                    obj.LeftViewer = viewer;
                else
                    obj.RightViewer = viewer;
                end

                obj.ViewerListeners(end+1) = addlistener(viewer,'DisplayStateChanged', ...
                    @(src,e) obj.runCallback(@() obj.onViewerDisplayStateChanged(src,e)));

            end

            obj.ViewerPanels = panels;

            % Log panel spanning the full width beneath the two viewers.
            panel = uipanel(obj.CenterPane,'Title','Log','BorderWidth',0, ...
                'BackgroundColor',obj.Settings.GUIStyle.PanelTitleBackgroundColor);
            panel.Layout.Row = 2;
            panel.Layout.Column = [1 2];
            style = obj.Settings.GUIStyle;
            grid = uigridlayout(panel,[1 1],'Padding',0, ...
                'RowHeight',{'1x'},'ColumnWidth',{'1x'},'BackgroundColor',style.LogBackgroundColor);
            obj.LogTextArea = uitextarea(grid,'Editable','off','Value',{''}, ...
                'BackgroundColor',style.LogBackgroundColor,'FontColor',style.LogFontColor);
            obj.Fig.SizeChangedFcn = @(~,~) obj.runCallback(@() obj.resizeViewers());
        end

        function buildObjectViewers(obj)
        %BUILDOBJECTVIEWERS Create the persistent 2-by-2 active-object display grid.

            % Alternate right-side container occupying the normal right panel's slot.
            objectGrid = uigridlayout(obj.CenterPane,[2 2], ...
                'ColumnWidth',{'1x','1x'},'RowHeight',{'1x','1x'}, ...
                'Padding',0,'ColumnSpacing',1,'RowSpacing',1, ...
                'BackgroundColor',obj.Grid.BackgroundColor,'Visible','off');
            objectGrid.Layout.Row = 1;
            objectGrid.Layout.Column = 2;

            % Fixed quadrant order shared by construction and refresh logic.
            titles = ["Corrected intensity","Order","Mask","Azimuth"];
            panels = gobjects(1,4);
            viewers = cell(1,4);

            for k = 1:4

                % Row and column placing this source in reading order.
                row = ceil(k/2);
                % The four viewers occupy a compact block in the first two columns.
                % Column three is reserved for object navigation controls.
                column = mod(k-1,2)+1;

                % Titled panel and zero-padding host preserve ImageAxes chrome sizing.
                panels(k) = uipanel(objectGrid,'Title',char(titles(k)), ...
                    'FontSize',12,'BorderWidth',0,'BackgroundColor',obj.Settings.GUIStyle.PanelTitleBackgroundColor);
                panels(k).Layout.Row = row;
                panels(k).Layout.Column = column;

                host = uigridlayout(panels(k),[1 1], ...
                    'Padding',0,'RowHeight',{'1x'},'ColumnWidth',{'1x'}, ...
                    'BackgroundColor',obj.Settings.GUIStyle.PanelBackgroundColor);

                % Object viewers need navigation, mask flicker, and display inspection.
                viewers{k} = matlabx.ui.axes.ImageAxes(host, ...
                    'Name',char("Object"+erase(titles(k)," ")), ...
                    'CData',[],'Tools',{'Zoom','Mask','Colorbar','ExportView'}, ...
                    'Colormap',gray(256),'CLim',[0 1],'FontSize',12);

                % Passive boundary content displays only the active object's outline.
                boundary = oops.render.ObjectBoundary();
                boundaryMount = viewers{k}.mountOverlay(boundary);
                boundaryMount.Visible = 'off';
                boundaryTool = oops.ui.axes.tools.OverlayVisibility( ...
                    viewers{k},boundaryMount,"ActiveObjectBoundary", ...
                    Tooltip="Show/Hide Object Boundary", ...
                    MenuLabel="Show object boundary", ...
                    Icon=matlabx.internal.Paths.icons('ObjectsWhiteFGTransparentBG.svg'), ...
                    LightThemeIcon=matlabx.internal.Paths.icons('ObjectsBlackFGTransparentBG.svg'));
                boundaryTool.RefreshRequestedFcn = @(~,~) obj.runCallback(@() ...
                    obj.refreshObjectViewerOverlays());
                viewers{k}.installTool(boundaryTool);

                % Object-restricted orientation segments share the main-view renderer.
                field = oops.render.OrientationField();
                fieldMount = viewers{k}.mountOverlay(field);
                fieldMount.Visible = 'off';
                fieldTool = oops.ui.axes.tools.OrientationField(viewers{k},fieldMount);
                fieldTool.RefreshRequestedFcn = @(~,~) obj.runCallback(@() ...
                    obj.refreshObjectViewerOverlays());
                viewers{k}.installTool(fieldTool);

                % A single passive line displays the computed object midline.
                midline = oops.render.ObjectMidline();
                midlineMount = viewers{k}.mountOverlay(midline);
                midlineMount.Visible = 'off';
                midlineTool = oops.ui.axes.tools.OverlayVisibility( ...
                    viewers{k},midlineMount,"ObjectMidline", ...
                    Tooltip="Show/Hide Object Midline", ...
                    MenuLabel="Show object midline", ...
                    Icon=matlabx.internal.Paths.icons('DrawLineWhiteFGTransparentBG.svg'), ...
                    LightThemeIcon=matlabx.internal.Paths.icons('DrawLineBlackFGTransparentBG.svg'));
                midlineTool.RefreshRequestedFcn = @(~,~) obj.runCallback(@() ...
                    obj.refreshObjectViewerOverlays());
                viewers{k}.installTool(midlineTool);

                obj.ObjectViewerBoundaryContents{k} = boundary;
                obj.ObjectViewerBoundaryTools{k} = boundaryTool;
                obj.ObjectViewerOrientationFields{k} = field;
                obj.ObjectViewerOrientationTools{k} = fieldTool;
                obj.ObjectViewerMidlineContents{k} = midline;
                obj.ObjectViewerMidlineTools{k} = midlineTool;
            end

            obj.ObjectViewerGrid = objectGrid;
            obj.ObjectViewerPanels = panels;
            obj.ObjectViewers = viewers;
            obj.ObjectNavigationGrid = uigridlayout(obj.RightPane,[1 1], ...
                'Padding',[5 5 5 5],'RowSpacing',5,'ColumnSpacing',0, ...
                'Scrollable','on','BackgroundColor',obj.RightPane.BackgroundColor, ...
                'Visible','off');
            obj.ObjectNavigationGrid.Layout.Row = 1;
            obj.ObjectNavigationGrid.Layout.Column = 1;
            obj.rebuildObjectNavigation();
        end

        function rebuildObjectNavigation(obj)
        %REBUILDOBJECTNAVIGATION Rebuild the sidebar in current label order.
            grid = obj.ObjectNavigationGrid;
            if isempty(grid) || ~isvalid(grid), return; end
            delete(grid.Children);
            labels = oops.model.ObjectLabel.empty(1,0);
            if ~isempty(obj.Project), labels = obj.Project.Labels.labels(); end
            sizePx = obj.ObjectNavigationButtonSize;
            grid.ColumnWidth = {sizePx};
            grid.RowHeight = [{sizePx,sizePx,1},repmat({sizePx},1,numel(labels)), ...
                {1,sizePx,'1x'}];

            previous = uibutton(grid,'Text','', ...
                'Icon',char(matlabx.ui.icon.get(Shape="chevron",Direction="up", ...
                    Color=obj.Settings.GUIStyle.ButtonFontColor)), ...
                'Tooltip','Previous object','Tag','oops.objectChevron.up', ...
                'ButtonPushedFcn',@(~,~) obj.runCallback(@() obj.stepActiveObject(-1)));
            previous.Layout.Row = 1;
            next = uibutton(grid,'Text','', ...
                'Icon',char(matlabx.ui.icon.get(Shape="chevron",Direction="down", ...
                    Color=obj.Settings.GUIStyle.ButtonFontColor)), ...
                'Tooltip','Next object','Tag','oops.objectChevron.down', ...
                'ButtonPushedFcn',@(~,~) obj.runCallback(@() obj.stepActiveObject(1)));
            next.Layout.Row = 2;
            obj.ObjectLabelButtons = cell(1,numel(labels));
            for k = 1:numel(labels)
                label = labels(k);
                icon = matlabx.ui.icon.get(Shape="circle",Color=label.Color,Size=16);
                button = uibutton(grid,'state','Text','','Icon',char(icon), ...
                    'Tooltip',char(label.Name),'UserData',label.ID, ...
                    'ValueChangedFcn',@(src,~) obj.runCallback(@() obj.onObjectLabelButton(src)));
                button.Layout.Row = k+3;
                obj.ObjectLabelButtons{k} = button;
            end
            for row = [3,numel(labels)+4]
                divider = uigridlayout(grid,[1 1],'Padding',0, ...
                    'RowHeight',{1},'ColumnWidth',{'1x'}, ...
                    'BackgroundColor',obj.Grid.BackgroundColor);
                divider.Layout.Row = row;
            end
            remove = uibutton(grid,'Text','','Tag','oops.objectTrash', ...
                'Icon',obj.objectTrashIcon(obj.Settings.GUIStyle), ...
                'Tooltip','Delete active object', ...
                'ButtonPushedFcn',@(~,~) obj.runCallback(@() obj.deleteActiveObject()));
            remove.Layout.Row = numel(labels)+5;
            oops.app.styleControls(grid,obj.Settings.GUIStyle);
            obj.syncObjectLabelButtons();
        end

        function icon = objectTrashIcon(~,style)
        %OBJECTTRASHICON Choose a trash icon that contrasts with the button fill.

            foreground = "White";
            if isequal(matlabx.colors.ops.getBWContrastColor(style.ButtonBackgroundColor),[0 0 0])
                foreground = "Black";
            end
            icon = matlabx.internal.Paths.icons(char("Trash"+foreground+"FGTransparentBG.svg"));
        end

        function syncObjectLabelButtons(obj)
            region = [];
            if ~isempty(obj.Project), region = obj.Project.ActiveObject; end
            for k = 1:numel(obj.ObjectLabelButtons)
                button = obj.ObjectLabelButtons{k};
                button.Enable = matlab.lang.OnOffSwitchState(~isempty(region));
                button.Value = ~isempty(region) && button.UserData == region.LabelID;
            end
        end

        function onObjectLabelButton(obj,button)
            cleanup = onCleanup(@() obj.syncObjectLabelButtons());
            if isempty(obj.Project), return; end
            region = obj.Project.ActiveObject;
            if ~isempty(region) && button.UserData ~= region.LabelID
                region.Parent.setObjectLabels(region.ID,button.UserData);
            end
        end

        function buildPlots(obj)
        %BUILDPLOTS Create stable panel hosts and transferable plot renderers.

            % PlotAxes remain attached to their panels for the life of the GUI.
            obj.LeftPlotAxes = matlabx.ui.axes.PlotAxes(obj.ViewerGrids{1}, ...
                'Name',"LeftPlotAxes",'Visible','off');
            obj.LeftPlotAxes.Layout.Row = 1;
            obj.LeftPlotAxes.Layout.Column = 1;

            obj.RightPlotAxes = matlabx.ui.axes.PlotAxes(obj.ViewerGrids{2}, ...
                'Name',"RightPlotAxes",'Visible','off');
            obj.RightPlotAxes.Layout.Row = 1;
            obj.RightPlotAxes.Layout.Column = 1;

            % Renderers own primitive graphics and may transfer between hosts.
            obj.ScatterRenderer = matlabx.ui.axes.plot.ScatterRenderer();
            obj.SwarmRenderer = oops.plot.SwarmRenderer();
            obj.PolarHistogramRenderer = oops.plot.PolarHistogramRenderer();
            obj.ObjectPlotGrid = uigridlayout(obj.CenterPane,[2 1], ...
                'RowHeight',{'1x','1x'},'ColumnWidth',{'1x'},'Padding',0, ...
                'RowSpacing',1,'ColumnSpacing',1,'Visible','off', ...
                'BackgroundColor',obj.CenterPane.BackgroundColor);
            obj.ObjectPlotGrid.Layout.Row = 1;
            obj.ObjectPlotGrid.Layout.Column = 1;
            titles = ["Midline scan","Intensity fit"];
            obj.ObjectPlotPanels = gobjects(1,2);
            for k = 1:2
                panel = uipanel(obj.ObjectPlotGrid,'Title',titles(k), ...
                    'BorderWidth',0,'BackgroundColor',obj.Settings.GUIStyle.PanelTitleBackgroundColor);
                panel.Layout.Row = k;
                grid = uigridlayout(panel,[1 1],'Padding',[0 0 0 1], ...
                    'RowHeight',{'1x'},'ColumnWidth',{'1x'},'BackgroundColor',obj.Grid.BackgroundColor);
                obj.ObjectPlotPanels(k) = panel;
                obj.ObjectPlotHosts{k} = matlabx.ui.axes.PlotAxes(grid);
            end
        end

        function buildMenus(obj)
        %BUILDMENUS Build project, import, processing, and view commands.

            % File menu begins with project lifecycle commands.
            file = uimenu(obj.Fig,'Text','File');
            uimenu(file,'Text','New','MenuSelectedFcn', ...
                @(~,~) obj.runCallback(@() obj.newProject()));
            uimenu(file,'Text','Open...','MenuSelectedFcn', ...
                @(~,~) obj.runCallback(@() obj.chooseProject()));
            obj.MenuUI.Close = uimenu(file,'Text','Close','MenuSelectedFcn', ...
                @(~,~) obj.runCallback(@() obj.closeProject()));
            obj.MenuUI.Save = uimenu(file,'Text','Save...','Separator','on', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.chooseProjectSave(false)));
            obj.MenuUI.SaveAs = uimenu(file,'Text','Save As...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.chooseProjectSave(true)));

            obj.MenuUI.LoadImages = uimenu(file,'Text','Import polarization stacks...','Separator','on', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.chooseFiles()));
            obj.MenuUI.Calibration = uimenu(file,'Text','Import calibration stacks...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.chooseCalibrationFiles()));
            obj.MenuUI.AuxiliaryChannels = uimenu(file, ...
                'Text','Import auxiliary channels...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.chooseAuxiliaryChannels()));
            obj.MenuUI.ImportMasks = uimenu(file,'Text','Import masks...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.importMasks()));
            obj.MenuUI.Export = uimenu(file,'Text','Export','Separator','on');
            uimenu(obj.MenuUI.Export,'Text','Summary tables (.xlsx)...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.exportSummaryTables()));
            uimenu(obj.MenuUI.Export,'Text','Images...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.exportImages()));

            % Edit menu manages ordered project-wide model collections.
            edit = uimenu(obj.Fig,'Text','Edit');
            obj.MenuUI.Edit = edit;
            uimenu(edit,'Text','Groups...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.manageCollection("Groups")));
            uimenu(edit,'Text','Labels...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.manageCollection("Labels")));
            uimenu(edit,'Text','Channels...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.manageCollection("Channels")));

            % Run menu exposing the complete pipeline and its individual stages.
            run = uimenu(obj.Fig,'Text','Run');
            obj.MenuUI.Run = run;
            uimenu(run,'Text','All','MenuSelectedFcn', ...
                @(~,~) obj.runCallback(@() obj.runAnalysis("All")));
            uimenu(run,'Text','Object detection','Separator','on','MenuSelectedFcn', ...
                @(~,~) obj.runCallback(@() obj.runAnalysis("ObjectDetection")));
            uimenu(run,'Text','Polarization analysis','MenuSelectedFcn', ...
                @(~,~) obj.runCallback(@() obj.runAnalysis("Polarization")));

            % View menu populated from the graphics-free preset catalog.
            view = uimenu(obj.Fig,'Text','View');
            obj.MenuUI.View = view;

            % Create one menu entry for each catalog-defined view preset.
            for preset = oops.app.viewPresets()
                % Definitions describe content; the controller owns its graphics.
                uimenu(view,'Text',char(preset.Name),'UserData',preset, ...
                    'MenuSelectedFcn',@(src,~) obj.runCallback(@() obj.applyViewPreset(src.UserData)));
            end

            % Project-wide object selection, labeling, and deletion commands.
            objects = uimenu(obj.Fig,'Text','Objects');
            obj.MenuUI.Objects = objects;
            operations = ["Select all...","Deselect all...", ...
                "Invert selection...","Delete selected..."];
            actions = ["Select","Clear","Invert","Delete"];
            scopes = ["In Project","In Group","In Image"];
            scopeValues = ["Project","Group","Image"];

            for k = 1:numel(operations)
                parent = uimenu(objects,'Text',char(operations(k)));

                if actions(k) == "Delete"
                    parent.Separator = 'on';
                end

                for j = 1:numel(scopes)
                    uimenu(parent,'Text',char(scopes(j)), ...
                        'UserData',struct('Action',actions(k),'Scope',scopeValues(j)), ...
                        'MenuSelectedFcn',@(src,~) obj.runCallback( ...
                            @() obj.applyObjectSelectionAction( ...
                            src.UserData.Action,src.UserData.Scope)));
                end
            end

            uimenu(objects,'Text','Label selected...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.labelSelectedObjects()));

            uimenu(objects,'Text','Select by property...','Separator','on', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.selectByProperty()));
            uimenu(objects,'Text','Label by property...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.labelByProperty()));
            uimenu(objects,'Text','Delete by property...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.deleteByProperty()));

            obj.MenuUI.ClusterObjects = uimenu(objects,'Text','Label using k-means...', ...
                'Separator','on','MenuSelectedFcn', ...
                @(~,~) obj.runCallback(@() obj.clusterObjects()));

            obj.MenuUI.TiledOverview = uimenu(objects,'Text','Tiled overview...','Separator','on', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.openObjectImageView("Overview")));
            obj.MenuUI.IntensityMontage = uimenu(objects,'Text','Intensity montage...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.openObjectImageView("Montage")));

            plots = uimenu(obj.Fig,'Text','Plot');
            obj.MenuUI.Plot = plots;
            objectPlots = uimenu(plots,'Text','Object');
            uimenu(objectPlots,'Text','Intensity fit...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.openObjectPlot("Fit")));
            obj.MenuUI.MidlineScan = uimenu(objectPlots,'Text','Midline scan...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.openObjectPlot("Scan")));

            % Settings menu containing JSON save/load actions.
            settings = uimenu(obj.Fig,'Text','Settings');
            themeMenu = uimenu(settings,'Text','GUI theme');
            obj.MenuUI.GUITheme = themeMenu;
            for preset = oops.config.themes.Preset.catalog()
                uimenu(themeMenu,Text=preset.Name,UserData=preset.ID, ...
                    MenuSelectedFcn=@(src,~) obj.runCallback(@() obj.selectGUITheme(src.UserData)));
            end
            uimenu(themeMenu,Text="Custom",UserData="custom", ...
                MenuSelectedFcn=@(~,~) obj.runCallback(@() obj.editGUIStyle(true)));
            uimenu(themeMenu,Text="Edit GUI styles...",Separator="on", ...
                MenuSelectedFcn=@(~,~) obj.runCallback(@() obj.editGUIStyle(false)));
            uimenu(settings,'Text','Save as app defaults','MenuSelectedFcn', ...
                @(~,~) obj.runCallback(@() obj.Settings.save()));
            uimenu(settings,'Text','Load app defaults','MenuSelectedFcn', ...
                @(~,~) obj.runCallback(@() obj.loadSettings()));

            % Help menu exposes runtime diagnostics without coupling them to a view.
            help = uimenu(obj.Fig,'Text','Help');
            obj.MenuUI.RuntimeStatus = uimenu(help,'Text','Runtime status...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.showRuntimeStatus()));

            obj.updateProjectUIState();
        end

        function applyViewPreset(obj,preset)
        %APPLYVIEWPRESET Set both panel choices before refreshing changed sources once.
        % Settings events still synchronize the accordion during the guarded update.

            % Settings object supplying the values for this operation.
            settings = obj.Settings.View;
            started = tic;
            oops.Log.DEBUG("Applying view preset: " + preset.Name + ...
                " [left=" + preset.Left.Source + ", right=" + preset.Right.Source + "].");

            % Processing-guard state saved for restoration after this operation.
            previous = obj.Processing;
            obj.Processing = true;

            % Cleanup guard restoring the temporary callback/processing state.
            guard = onCleanup(@() obj.restoreProcessing(previous));
            settings.LeftSource = preset.Left.Source;
            settings.RightSource = preset.Right.Source;
            clear guard;

            if ~previous
                obj.refreshViewers(false);
            end

            oops.Log.DEBUG(sprintf('Applied view preset %s in %.3f s.', ...
                preset.Name,toc(started)));

        end

        function restoreProcessing(obj,value)
        %RESTOREPROCESSING Restore a temporary event guard without another refresh.

            obj.Processing = value;
        end

        function bindEvents(obj)
        %BINDEVENTS Keep all settings and model subscriptions in the controller.

            for host = [obj.LeftPlotAxes,obj.RightPlotAxes,obj.ObjectPlotHosts{:}]
                obj.Listeners(end+1) = addlistener(host,'AxesPropertiesCommitted', ...
                    @(src,e) obj.runCallback(@() obj.savePlotAxesSettings(src,e.Settings)));
            end

            % Subscribe once to project collection events used to reconcile navigation.
            for name = ["GroupAdded","GroupRemoved","ImagesRemoved","ObjectsChanged"]
                obj.Listeners(end+1) = addlistener(obj.Project,char(name), ...
                    @(~,~) obj.runCallback(@() obj.onCollectionChanged()));
            end

            obj.Listeners(end+1) = addlistener(obj.Project,'CalibrationChanged', ...
                @(~,e) obj.runCallback(@() obj.onCalibrationChanged(e)));
            obj.Listeners(end+1) = addlistener(obj.Project,'GroupChanged', ...
                @(~,~) obj.runCallback(@() obj.onGroupChanged()));
            obj.Listeners(end+1) = addlistener(obj.Project,'ImagesAdded', ...
                @(~,e) obj.runCallback(@() obj.onImagesAdded(e)));
            obj.Listeners(end+1) = addlistener(obj.Project,'NavigationChanged', ...
                @(~,e) obj.runCallback(@() obj.onNavigationChanged(e)));
            obj.Listeners(end+1) = addlistener(obj.Project,'DataChanged', ...
                @(~,e) obj.runCallback(@() obj.onDataChanged(e)));
            obj.Listeners(end+1) = addlistener(obj.Project,'LabelsChanged', ...
                @(~,~) obj.runCallback(@() obj.onLabelsChanged()));
            obj.Listeners(end+1) = addlistener(obj.Project,'ActiveLabelChanged', ...
                @(~,~) obj.runCallback(@() obj.onActiveLabelChanged()));
            obj.Listeners(end+1) = addlistener(obj.Project,'LabelSelectionChanged', ...
                @(~,~) obj.runCallback(@() obj.onLabelSelectionChanged()));
            obj.Listeners(end+1) = addlistener(obj.Project,'ChannelsChanged', ...
                @(~,~) obj.runCallback(@() obj.onChannelsChanged()));
            obj.Listeners(end+1) = addlistener(obj.Project,'DirtyStateChanged', ...
                @(~,~) obj.runCallback(@() obj.updateProjectUIState()));
            obj.Listeners(end+1) = addlistener(obj.Settings,'Changed', ...
                @(~,e) obj.runCallback(@() obj.onSettingsChanged(e)));
        end

        function onChannelsChanged(obj)
        %ONCHANNELSCHANGED Rebuild channel-derived controls and current displays.

            obj.rebuildAuxiliaryDisplayLimitControls();
            obj.refreshMeasurementControls();
            obj.refreshColormapControls();
            obj.refreshDisplayLimits();
            obj.ViewerKeys(:) = "";
            obj.refreshViewers(true);
        end

        function reconcileActive(obj)
        %RECONCILEACTIVE Choose a first child only when a collection currently lacks one.

            % Project whose hierarchy supplies the navigation/operation targets.
            p = obj.Project;

            if isempty(p.ActiveGroup) && ~isempty(p.Groups)
                p.setActiveGroup(p.Groups(1));
            end

            % Active/target group supplying its owned images and bookmarks.
            group = p.ActiveGroup;

            if ~isempty(group) && isempty(group.ActiveImage) && ~isempty(group.Images)
                group.setActiveImage(group.Images(1));
            end

            % Active image supplying data and object membership for this operation.
            image = p.ActiveImage;

            if ~isempty(image) && isempty(image.ActiveObject) && ~isempty(image.Objects)
                image.setActiveObject(image.Objects(1));
            end

        end

        function onCollectionChanged(obj)
        %ONCOLLECTIONCHANGED Reconcile removals/new children, then update navigation/display.

            if obj.Processing
                return;
            end

            obj.reconcileActive();
            obj.refreshMeasurementControls();
            obj.refreshNavigation();
            obj.refreshViewers(false);
        end

        function onGroupChanged(obj)
        %ONGROUPCHANGED Refresh names, swatches, summaries, and group-colored plots.

            if obj.Processing
                return;
            end

            obj.refreshNavigation();

            if any(ismember([obj.Settings.View.LeftSource, ...
                    obj.Settings.View.RightSource],["Scatterplot","Swarmplot","PolarHistogram"]))
                obj.refreshPlots();
            end
        end

        function onNavigationChanged(obj,e)
        %ONNAVIGATIONCHANGED Reflect ID state; batch changes never reset viewer state.

            if obj.Processing
                return;
            end

            started = tic;

            if nargin > 1
                oops.Log.DEBUG("Handling navigation change: domain=" + e.Domain + ...
                    ", owner=" + e.OwnerID + ", property=" + e.Name + ".");
            else
                oops.Log.DEBUG("Handling navigation refresh without event metadata.");
            end

            stage = tic;
            obj.refreshNavigation();
            oops.Log.DEBUG(sprintf('Refreshed navigation controls in %.3f s.',toc(stage)));

            % An explicit object activation or an image switch reveals the
            % remembered active object in the reused Objects tree.
            if nargin < 2 || (e.Domain == "Image" && e.Name == "ActiveObjectID")
                obj.scrollToActiveObject();
            end

            if nargin > 1 && e.Domain == "Image" && ...
                    ismember(e.Name,["SelectedObjectIDs","ActiveObjectID"])
                obj.syncOverlayState();

                if e.Name == "ActiveObjectID" && ...
                        obj.Settings.View.RightSource == "Objects"
                    stage = tic;
                    obj.refreshObjectViewers(false);
                    oops.Log.DEBUG(sprintf( ...
                        'Refreshed active-object viewers in %.3f s.',toc(stage)));
                end
                if e.Name == "ActiveObjectID" && obj.Settings.View.LeftSource == "ObjectPlots"
                    obj.refreshObjectPlots();
                end

                oops.Log.DEBUG(sprintf( ...
                    'Completed object navigation response in %.3f s.',toc(started)));
                return;
            end

            if nargin > 1 && startsWith(e.Name,"Selected")
                if e.Domain == "Project" && e.Name == "SelectedGroupIDs" && ...
                        obj.plotSettingsUse("GroupsIncluded","Selected")
                    obj.refreshPlots();
                end

                oops.Log.DEBUG(sprintf( ...
                    'Completed batch-selection navigation response in %.3f s.',toc(started)));
                return;
            end

            stage = tic;
            obj.refreshViewers(false);
            oops.Log.DEBUG(sprintf( ...
                'Refreshed viewers after navigation in %.3f s; total response %.3f s.', ...
                toc(stage),toc(started)));
        end

        function onDataChanged(obj,e)
        %ONDATACHANGED Refresh processed sources only for changes to the active image.

            if obj.Processing
                return;
            end

            % Semantic channel assignments alter the Image Display channel list
            % even when the displayed pixels and navigation hierarchy are unchanged.
            if ismember(e.Name,["PrimaryChannelID","AuxiliaryChannels"])
                obj.refreshColormapControls();
                obj.refreshMeasurementControls();
                if e.Name == "AuxiliaryChannels"
                    obj.rebuildAuxiliaryDisplayLimitControls();
                end
                obj.refreshDisplayLimits();
            end

            % Per-object measurement events need only the Object summary.
            % Collection/image outputs also affect project/group status counts.
            if e.ObjectID == "" || obj.SummaryTabs.SelectedTab == "Object"
                obj.refreshSummary();
            end

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            if isempty(image) || image.ID ~= e.ImageID
                if any(ismember([obj.Settings.View.LeftSource, ...
                        obj.Settings.View.RightSource],["Scatterplot","Swarmplot","PolarHistogram"]))
                    obj.refreshPlots();
                end
                return;
            end

            if any(ismember([obj.Settings.View.LeftSource, ...
                    obj.Settings.View.RightSource],["Scatterplot","Swarmplot","PolarHistogram"]))
                obj.refreshPlots();
            end

            if e.Name == "Mask"
                % Only the mask source needs new image data. Other sources just
                % receive the updated alpha mask and object membership below.

                % Left and right panel source names in viewer order.
                names = [obj.Settings.View.LeftSource,obj.Settings.View.RightSource];
                obj.ViewerKeys(names == "Mask") = "";
                obj.ObjectViewerKey = "";
                obj.refreshViewers(false);
            elseif ismember(e.Name,["Results","AverageIntensity","DisplayRange"])
                obj.ObjectViewerKey = "";
                if e.Name ~= "DisplayRange", obj.ObjectPlotKey = ""; end
                obj.refreshViewers(true);
            elseif e.Name == "ObjectLabels"
                obj.syncObjectLabelButtons();
                obj.refreshOverlayAppearance();
                if obj.Settings.View.RightSource == "Objects"
                    obj.refreshObjectViewerOverlays();
                end
            elseif e.Name == "ObjectMidline"
                obj.updateObjectCommands();
                if obj.Settings.View.RightSource == "Objects", obj.refreshObjectViewerOverlays(); end
                if obj.Settings.View.LeftSource == "ObjectPlots"
                    obj.ObjectPlotKey = "";
                    obj.refreshObjectPlots();
                end
            end

        end

        function refreshNavigation(obj)
        %REFRESHNAVIGATION Restore highlights/checks from model IDs without invoking actions.

            if obj.Refreshing || obj.Closing
                return;
            end

            obj.Refreshing = true;

            % Cleanup guard releasing the temporary refresh/processing state.
            cleaner = onCleanup(@() obj.endRefresh());

            % Project whose hierarchy supplies the navigation/operation targets.
            p = obj.Project;

            obj.syncTree(obj.GroupsTree,p.Groups,p.ActiveGroupID,p.SelectedGroupIDs);
            obj.syncObjectLabelButtons();
            obj.updateObjectCommands();

            % Active/target group supplying its owned images and bookmarks.
            group = p.ActiveGroup;

            if isempty(group)
                obj.syncTree(obj.ImagesTree,oops.model.Image.empty(0,1),"",strings(0,1));
            else
                obj.syncTree(obj.ImagesTree,group.Images,group.ActiveImageID,group.SelectedImageIDs);
            end

            % Active image supplying data and object membership for this operation.
            image = p.ActiveImage;

            objectsItem = obj.SettingsAccordion.getItem("Objects");

            if objectsItem.expanded

                if isempty(image)
                    obj.syncTree(obj.ObjectsTree,oops.model.Object.empty(0,1),"",strings(0,1));
                else
                    obj.syncTree(obj.ObjectsTree,image.Objects,image.ActiveObjectID,image.SelectedObjectIDs);
                end

                obj.ObjectsTreeDirty = false;
            else
                obj.ObjectsTreeDirty = true;
            end

            obj.refreshFooter();
            obj.refreshSummary();
        end

        function syncTree(obj,tree,children,activeID,selectedIDs)
        %SYNCTREE Reuse nodes whenever membership matches, preserving focus and scroll.

            % Desired child IDs in model collection order.
            ids = oops.model.internal.ids(children);

            % Existing tree nodes whose IDs are compared against desired membership.
            nodes = tree.Children;

            % IDs of existing nodes, in their current display order.
            oldIDs = strings(numel(nodes),1);

            % Collect existing node IDs to compare tree membership against the model.
            for k = 1:numel(nodes)
                oldIDs(k) = string(nodes(k).NodeData);
            end

            % Object nodes are reusable display slots. Their menus resolve the
            % current ID from UserData, so switching images need not recreate UI.
            reuseSlots = tree == obj.ObjectsTree;

            if reuseSlots
                retained = ismember(oldIDs,ids);

                if any(retained)
                    % Same-image deletions retain surviving handles, menus, and
                    % overlay-driven tree state even when their indices shift.
                    obj.deleteTreeNodes(nodes(~retained));
                    nodes = tree.Children;
                    oldIDs = oldIDs(retained);
                else
                    % A different image has unrelated IDs. Rebind the existing
                    % display slots and adjust only the difference in node count.
                    excess = nodes(numel(children)+1:end);
                    obj.deleteTreeNodes(excess);
                    nodes = tree.Children;
                    oldIDs = strings(0,1);
                end
            else
                removed = ~ismember(oldIDs,ids);
                obj.deleteTreeNodes(nodes(removed));
                nodes = nodes(~removed);
                oldIDs = oldIDs(~removed);

                % Collections currently append/remove children. If a future model
                % reorders them, rebuild that tree rather than displaying a wrong order.
                if ~isequal(oldIDs,ids(1:numel(oldIDs)))
                    obj.deleteTreeNodes(nodes);
                    nodes = tree.Children;
                end
            end

            % Create/relabel nodes for the current ordered child collection.
            for k = numel(nodes)+1:numel(children)

                % Tree node being created, inspected, or activated.
                node = uitreenode(tree,'Text',char(children(k).Name),'NodeData',children(k).ID);

                if tree == obj.GroupsTree
                    node.ContextMenu = obj.navigationMenu("Groups",children(k).ID);
                elseif tree == obj.ImagesTree
                    node.ContextMenu = obj.navigationMenu("Images",children(k).ID);
                elseif tree == obj.ObjectsTree
                    node.ContextMenu = obj.navigationMenu("Objects",children(k).ID);
                end

            end

            nodes = tree.Children;

            for k = 1:numel(nodes)

                if reuseSlots
                    nodes(k).NodeData = children(k).ID;
                    nodes(k).ContextMenu.UserData = children(k).ID;
                end

                % Current child label to synchronize without replacing its tree node.
                name = char(children(k).Name);

                if ~strcmp(nodes(k).Text,name)
                    nodes(k).Text = name;
                end

                if tree == obj.GroupsTree

                    % Circular swatch displaying the group's exact identifying color.
                    icon = matlabx.ui.icon.get( ...
                        Shape="circle",Color=children(k).Color,Size=16);

                    if ~isequal(string(nodes(k).Icon),icon)
                        nodes(k).Icon = char(icon);
                    end

                end

            end

            % Node matching the model's remembered active ID.
            active = nodes(ids == activeID);

            % Nodes matching the independent model-selected ID set.
            checked = nodes(ismember(ids,selectedIDs));

            if ~isequal(tree.SelectedNodes(:),active(:))

                if isempty(active)
                    tree.SelectedNodes = [];
                else
                    tree.SelectedNodes = active;
                end

            end

            if ~isequal(tree.CheckedNodes(:),checked(:))

                if isempty(checked)
                    tree.CheckedNodes = [];
                else
                    tree.CheckedNodes = checked(:)';
                end

            end

        end

        function onObjectsAccordionExpanded(obj)
        %ONOBJECTSACCORDIONEXPANDED Populate deferred object navigation on demand.

            item = obj.SettingsAccordion.getItem("Objects");

            if ~item.expanded || ~obj.ObjectsTreeDirty || isempty(obj.Project)
                return;
            end

            image = obj.Project.ActiveImage;

            if isempty(image)
                obj.syncTree(obj.ObjectsTree,oops.model.Object.empty(0,1),"",strings(0,1));
            else
                obj.syncTree(obj.ObjectsTree,image.Objects, ...
                    image.ActiveObjectID,image.SelectedObjectIDs);
            end

            obj.ObjectsTreeDirty = false;
            obj.scrollToActiveObject();
        end

        function scrollToActiveObject(obj)
        %SCROLLTOACTIVEOBJECT Bring the highlighted active-object node into view.

            % Active image supplying the ID bookmarked independently of selection.
            image = obj.Project.ActiveImage;

            if isempty(image) || image.ActiveObjectID == "" || ...
                    isempty(obj.ObjectsTree) || ~isvalid(obj.ObjectsTree)
                return;
            end

            % Reused object nodes retain their current order and scroll context.
            nodes = obj.ObjectsTree.Children;

            for k = 1:numel(nodes)

                if string(nodes(k).NodeData) == image.ActiveObjectID
                    scroll(obj.ObjectsTree,nodes(k));
                    return;
                end

            end

        end

        function deleteTreeNodes(~,nodes)
        %DELETETREENODES Dispose only removed nodes and their figure-owned menus.

            % Delete each node's context menu before removing the node itself.
            for k = 1:numel(nodes)

                if ~isempty(nodes(k).ContextMenu)
                    delete(nodes(k).ContextMenu);
                end

            end

            delete(nodes);
        end

        function onTreeChanged(obj,tree,title,checked)
        %ONTREECHANGED Route highlighting and checkbox changes to independent model setters.

            if obj.Refreshing
                return;
            end

            if checked

                % Checked or highlighted tree nodes selected by this callback mode.
                nodes = tree.CheckedNodes;
            else
                nodes = tree.SelectedNodes;
            end

            % IDs from highlighted or checked tree nodes, depending on the callback mode.
            ids = strings(numel(nodes),1);

            for k = 1:numel(nodes)
                ids(k) = string(nodes(k).NodeData);
            end

            if ~checked && numel(ids) > 1
                ids = ids(end);
            end

            switch title
                case "Groups"

                    if checked
                        obj.Project.setSelectedGroups(ids);
                    else
                        obj.Project.setActiveGroup(ids);
                    end

                case "Images"

                    % Active/target group supplying its owned images and bookmarks.
                    group = obj.Project.ActiveGroup;

                    if isempty(group)
                        return;
                    end

                    if checked
                        group.setSelectedImages(ids);
                    else
                        group.setActiveImage(ids);
                    end

                case "Objects"

                    % Active image supplying data and object membership for this operation.
                    image = obj.Project.ActiveImage;

                    if isempty(image)
                        return;
                    end

                    if checked
                        image.setSelectedObjects(ids);
                    else
                        image.setActiveObject(ids);
                    end

            end

        end

        function onSettingEdited(obj,control)
        %ONSETTINGEDITED Apply a binding through config setters, restoring UI on rejection.

            % Control metadata identifying the target algorithm and parameter name.
            binding = control.UserData;

            % Settings object supplying the values for this operation.
            settings = obj.Settings.(binding.Domain);
            try

                if binding.Domain == "View"
                    previous = obj.Processing;
                    obj.Processing = true;
                    guard = onCleanup(@() obj.restoreProcessing(previous));
                    settings.(binding.Name) = control.Value;
                    clear guard;

                    if ~previous
                        obj.refreshViewers(false);
                    end

                    return;
                end

                settings.(binding.Name) = control.Value;

                % Common filtering controls serve as both defaults for future
                % runs and immediate edits to the active segmented image.
                filtering = ["Connectivity","MinimumArea","BorderWidth","MaxObjects"];

                if binding.Domain == "Segmentation" && ...
                        ismember(binding.Name,filtering)
                    image = obj.Project.ActiveImage;

                    if ~isempty(image) && ~isempty(image.SegmentationParameters)
                        obj.commitSegmentationAdjustment( ...
                            image,binding.Name,control.Value);
                    end
                end
            catch ME
                control.Value = settings.(binding.Name);
                rethrow(ME);
            end
        end

        function onPairedColorModeEdited(obj,control)
        %ONPAIREDCOLORMODEEDITED Store a mode and update its adjacent picker.

            obj.onSettingEdited(control);
            obj.refreshPairedColorControl(control);
        end

        function refreshPairedColorControl(~,control)
        %REFRESHPAIREDCOLORCONTROL Enable a picker only for its custom mode.

            if ~isvalid(control) || ~isstruct(control.UserData) || ...
                    ~isfield(control.UserData,'ColorControl')
                return;
            end

            color = control.UserData.ColorControl;

            if isvalid(color)
                color.Enable = matlab.lang.OnOffSwitchState( ...
                    string(control.Value) == control.UserData.CustomValue);
            end
        end

        function onSettingsChanged(obj,e)
        %ONSETTINGSCHANGED Sync the bound control and execute domain-specific refresh policy.

            if e.Domain == "GUIStyle"
                if ~obj.ApplyingGUITheme
                    if ~startsWith(e.Name,"Dialog")
                        obj.applyGUIStyle(obj.Settings.GUIStyle);
                    end
                    obj.refreshGUIThemeMenu();
                end
                return;
            end

            if isfield(obj.SettingsUI,e.Domain) && isfield(obj.SettingsUI.(e.Domain),e.Name)

                % Bound UI component being constructed or synchronized.
                control = obj.SettingsUI.(e.Domain).(e.Name);
                control.Value = e.NewValue;
                obj.refreshPairedColorControl(control);
            end

            if isempty(obj.Project)
                return;
            end

            if obj.Processing
                return;
            end

            % Choosing a future Order Auto method does not alter a manual or
            % locked display. Keep Auto applies the new method immediately.
            if e.Domain == "Display" && e.Name == "OrderAutoScaleMethod" && ...
                    ~obj.Settings.Display.KeepAutoDisplayOrder
                return;
            end

            if e.Domain == "Colormaps"
                obj.refreshColormapControls();
            end

            if e.Domain == "Segmentation"
                obj.refreshSegmentationControls();
            end

            if ismember(e.Domain,["Colormaps","Display"])
                obj.ObjectViewerKey = "";
            end

            % Segmentation edits configure the next explicit run; no hidden reruns.
            switch e.Domain
                case {"View","Colormaps","Display"}
                    obj.refreshViewers(true);
                case "AzimuthDisplay"
                    obj.refreshOrientationFields([obj.Settings.View.LeftSource, ...
                        obj.Settings.View.RightSource]);

                    if obj.Settings.View.RightSource == "Objects"
                        obj.refreshObjectViewerOverlays();
                    end
                case "ObjectSelection"
                    obj.refreshViewerRegions();

                    if obj.Settings.View.RightSource == "Objects"
                        obj.refreshObjectViewerOverlays();
                    end
                case "ObjectDisplay"
                    obj.ObjectViewerKey = "";

                    if obj.Settings.View.RightSource == "Objects"
                        obj.refreshObjectViewers(false);
                    end
                case {"ObjectIntensityProfile","ObjectMidlineScan"}
                    obj.ObjectPlotKey = "";
                    if obj.Settings.View.LeftSource == "ObjectPlots", obj.refreshObjectPlots(); end
                case {"ObjectIntensityProfileAxes","ObjectMidlineScanAxes"}
                    if ~obj.CommittingPlotAxesSettings && obj.Settings.View.LeftSource == "ObjectPlots"
                        index = 1 + (e.Domain == "ObjectIntensityProfileAxes");
                        obj.applyPlotAxesSettings(obj.ObjectPlotHosts{index},e.Domain);
                    end
                case {"ScatterPlotAxes","SwarmPlotAxes","PolarHistogramAxes"}
                    if ~obj.CommittingPlotAxesSettings
                        hosts = {obj.LeftPlotAxes,obj.RightPlotAxes};
                        for k = 1:numel(hosts)
                            if obj.plotAxesDomain(obj.PanelContentNames(k)) == e.Domain
                                obj.applyPlotAxesSettings(hosts{k},e.Domain);
                                if e.Domain == "SwarmPlotAxes" && e.Name == "AxesColor"
                                    obj.refreshSwarmAfterAxesColorChange(e.OldValue);
                                end
                            end
                        end
                    end
                case {"ScatterPlot","SwarmPlot","PolarHistogram","Palettes"}
                    obj.refreshPlots();
            end

        end

        function refreshLabels(obj)
        %REFRESHLABELS Rebuild the small label tree and synchronize its hotkeys.

            if isempty(obj.LabelsTree) || ~isvalid(obj.LabelsTree)
                return;
            end

            previousRefreshing = obj.Refreshing;
            obj.Refreshing = true;
            guard = onCleanup(@() obj.restoreRefreshing(previousRefreshing));

            obj.deleteTreeNodes(obj.LabelsTree.Children);

            if isempty(obj.Project)
                return;
            end

            % Ordered project labels displayed with their assigned keyboard shortcuts.
            labels = obj.Project.Labels.labels();

            for k = 1:numel(labels)
                label = labels(k);
                text = label.Name;

                if label.hasHotkey()
                    text = text + "  [" + label.Hotkey + "]";
                end

                % Tree node stores the stable label ID rather than its mutable name.
                node = uitreenode(obj.LabelsTree,'Text',char(text));
                node.NodeData = label.ID;
                node.ContextMenu = obj.labelMenu(label.ID);

                % Cached transparent circle matches group nodes and overlay colors.
                icon = matlabx.ui.icon.get( ...
                    Shape="circle",Color=label.Color,Size=16);
                node.Icon = char(icon);
            end

            nodes = obj.LabelsTree.Children;
            nodeIDs = string({nodes.NodeData});
            keep = ismember(nodeIDs,obj.Project.Labels.SelectedLabelIDs);

            if any(keep)
                obj.LabelsTree.CheckedNodes = nodes(keep);
            else
                obj.LabelsTree.CheckedNodes = [];
            end

            obj.refreshLabelHotkeys();
            obj.syncActiveLabel();
            obj.refreshLabelMenus();
            obj.rebuildObjectNavigation();
        end

        function refreshLabelHotkeys(obj)
        %REFRESHLABELHOTKEYS Replace only shortcuts owned by the label registry.

            % Remove prior label bindings while leaving unrelated commands intact.
            for key = obj.LabelHotkeys
                obj.CommandRouter.removeHotkey(key);
            end

            labels = obj.Project.Labels.labels();
            keys = string.empty(1,0);

            for k = 1:numel(labels)

                if ~labels(k).hasHotkey()
                    continue;
                end

                key = labels(k).Hotkey;
                obj.CommandRouter.addHotkey(key, ...
                    @(~,pressed) obj.runCallback(@() obj.onLabelHotkeyPressed(pressed)));
                keys(end+1) = key; %#ok<AGROW>
            end

            obj.LabelHotkeys = keys;
        end

        function syncActiveLabel(obj)
        %SYNCACTIVELABEL Highlight the registry's active label without applying it.

            if isempty(obj.LabelsTree) || ~isvalid(obj.LabelsTree)
                return;
            end

            nodes = obj.LabelsTree.Children;
            activeID = obj.Project.Labels.ActiveLabelID;

            for k = 1:numel(nodes)

                if string(nodes(k).NodeData) == activeID
                    obj.LabelsTree.SelectedNodes = nodes(k);
                    return;
                end

            end

            obj.LabelsTree.SelectedNodes = matlab.ui.container.TreeNode.empty();
        end

        function onLabelSelected(obj)
        %ONLABELSELECTED Choose the label that subsequent hotkey actions will apply.

            if obj.Refreshing
                return;
            end

            node = obj.LabelsTree.SelectedNodes;

            if ~isempty(node)
                obj.Project.Labels.setActiveByID(string(node(1).NodeData));
            end
        end

        function onLabelChecksChanged(obj)
        %ONLABELCHECKSCHANGED Commit checked labels to the persistent registry selection.

            if obj.Refreshing
                return;
            end

            nodes = obj.LabelsTree.CheckedNodes;
            ids = strings(numel(nodes),1);

            for k = 1:numel(nodes)
                ids(k) = string(nodes(k).NodeData);
            end

            obj.Project.Labels.setSelectedByID(ids);
            obj.refreshLabelMenus();
        end

        function onActiveLabelChanged(obj)
        %ONACTIVELABELCHANGED Synchronize focus and refresh plots using Current labels.

            obj.syncActiveLabel();

            if obj.plotSettingsUse("LabelsIncluded","Current")
                obj.refreshPlots();
            end
        end

        function onLabelSelectionChanged(obj)
        %ONLABELSELECTIONCHANGED Synchronize checks and refresh Selected-label plots.

            if ~isempty(obj.LabelsTree) && isvalid(obj.LabelsTree)
                previousRefreshing = obj.Refreshing;
                obj.Refreshing = true;
                guard = onCleanup(@() obj.restoreRefreshing(previousRefreshing));

                nodes = obj.LabelsTree.Children;
                ids = string({nodes.NodeData});
                checked = nodes(ismember(ids,obj.Project.Labels.SelectedLabelIDs));

                if isempty(checked)
                    obj.LabelsTree.CheckedNodes = [];
                else
                    obj.LabelsTree.CheckedNodes = checked(:)';
                end

                % Release before downstream menu/plot refreshes; the guard is
                % only for programmatic tree synchronization above.
                delete(guard);
            end

            obj.refreshLabelMenus();

            if obj.plotSettingsUse("LabelsIncluded","Selected")
                obj.refreshPlots();
            end
        end

        function onLabelHotkeyPressed(obj,key)
        %ONLABELHOTKEYPRESSED Label the active image's checked object set.

            label = obj.Project.Labels.getByHotkey(key);

            if isempty(label)
                return;
            end

            obj.Project.Labels.setActiveByID(label.ID);

            % Active image owns both the checked IDs and the batch label mutation.
            image = obj.Project.ActiveImage;

            if isempty(image) || isempty(image.SelectedObjectIDs)
                return;
            end

            image.setObjectLabels(image.SelectedObjectIDs,label.ID);
        end

        function onLabelsChanged(obj)
        %ONLABELSCHANGED Refresh label presentation and affected object appearance.

            if obj.ApplyingLabelRegistryBatch
                return;
            end

            obj.refreshLabels();
            obj.refreshSummary();
            obj.refreshOverlayAppearance();

            if obj.Settings.View.RightSource == "Objects"
                obj.refreshObjectViewerOverlays();
            end

            obj.refreshPlots();
        end

        function menu = labelMenu(obj,id)
        %LABELMENU Build registry actions bound to one context-clicked label ID.

            menu = uicontextmenu(obj.Fig);
            uimenu(menu,'Text','New label...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.promptLabel()));
            uimenu(menu,Text="Palette...",MenuSelectedFcn=@(~,~) obj.runCallback(@() obj.chooseCollectionPalette("Label")));
            uimenu(menu,'Text','Merge selected labels...', ...
                'Tag','oops.mergeLabels','Enable','off', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.mergeSelectedLabels()));

            if id == ""
                return;
            end

            uimenu(menu,'Text','Edit...', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.promptLabel(id)));
            uimenu(menu,'Text','Select objects with this label', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.selectObjectsWithLabel(id)));
            uimenu(menu,'Text','Apply to current object selection', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.applyLabelToSelection(id)));
            uimenu(menu,'Text','Delete objects with this label', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.deleteObjectsWithLabel(id)));

            % Unlabeled is the permanent fallback used by new and reassigned objects.
            item = uimenu(menu,'Text','Delete label', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.deleteLabel(id)));

            if id == "unlabeled"
                item.Enable = 'off';
            end
        end

        function refreshLabelMenus(obj)
        %REFRESHLABELMENUS Enable merging only for two checked user labels.

            checked = obj.LabelsTree.CheckedNodes;
            mergeEnabled = numel(checked) >= 2 && ...
                all(string({checked.NodeData}) ~= "unlabeled");
            items = findall(obj.Fig,'Type','uimenu','Tag','oops.mergeLabels');
            set(items,'Enable',matlab.lang.OnOffSwitchState(mergeEnabled));
        end

        function refreshViewers(obj,force,refreshControls)
        %REFRESHVIEWERS Change sources on the same ImageAxes; no overlapping view sets.
        % Object deletion leaves scaling unchanged, so it can skip control refreshes.

            if nargin < 3
                refreshControls = true;
            end

            if isempty(obj.LeftViewer) || obj.Closing
                return;
            end

            if isempty(obj.Project)
                return;
            end

            started = tic;
            imageName = "none";

            if ~isempty(obj.Project.ActiveImage)
                imageName = obj.Project.ActiveImage.Name;
            end

            oops.Log.DEBUG(sprintf( ...
                'Refreshing main viewers: image=%s, force=%s, controls=%s.', ...
                imageName,yesNo(force),yesNo(refreshControls)));
            refreshTrace = onCleanup(@() logDebugElapsed( ...
                "Completed main viewer refresh",started)); %#ok<NASGU>

            obj.SyncingViewerDisplay = true;
            displayGuard = onCleanup(@() obj.endViewerDisplaySync());

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            % Settings object supplying the values for this operation.
            settings = obj.Settings;

            % Left and right ImageAxes handles in panel order.
            viewers = {obj.LeftViewer,obj.RightViewer};

            % Left and right panel source names in viewer order.
            names = [settings.View.LeftSource,settings.View.RightSource];

            % A locked zoom viewport belongs to the user's navigation state,
            % not to the current Image5D handle. Capture it before a genuine
            % source replacement so ImageAxes' normal data-reset behavior does
            % not unexpectedly discard that state.
            viewportStates = {obj.captureLockedViewport(obj.LeftViewer), ...
                obj.captureLockedViewport(obj.RightViewer)};
            replacedImageData = false;

            % Reparent or resize panel content only when the view definition changes.
            % Image navigation changes pixels, not the surrounding component layout.
            stage = tic;

            if ~isequal(obj.PanelContentNames,names)
                obj.syncPanelContent(names);
                obj.resizeViewers();
                oops.Log.DEBUG(sprintf( ...
                    'Synchronized changed panel content and layout in %.3f s.',toc(stage)));
            else
                oops.Log.DEBUG("Panel content unchanged; skipped layout synchronization.");
            end

            % Whether both main panels currently expose their persistent ImageAxes.
            linkViewports = obj.LeftViewer.Visible == "on" && ...
                obj.RightViewer.Visible == "on";

            % Disconnect before source replacement so a hidden viewer cannot push
            % stale viewport state into the viewer that remains on screen.
            if ~linkViewports
                obj.setLargeViewerViewportLink(false);
            end

            % Resolve and update each panel only when forced or its source key changes.
            for k = 1:2

                if ismember(names(k),["Empty","Scatterplot","Swarmplot","PolarHistogram","Objects","ObjectPlots"])
                    oops.Log.DEBUG(sprintf( ...
                        'Panel %d uses non-image source %s; skipping ImageAxes update.', ...
                        k,names(k)));
                    obj.ViewerKeys(k) = names(k);
                    continue;
                end

                % Source name plus active image ID used to detect unchanged viewer content.
                key = names(k);

                if ~isempty(image)
                    key = key + ":" + image.ID;
                end

                if ~force && obj.ViewerKeys(k) == key
                    oops.Log.DEBUG(sprintf( ...
                        'Panel %d source unchanged (%s); reusing current ImageAxes data.', ...
                        k,key));
                    continue;
                end

                % Linked viewers propagate ImageAxes' reset viewport during an
                % ImageData assignment. Temporarily separate the pair and
                % restore both captured viewports after all replacements.
                if linkViewports && ~replacedImageData
                    obj.setLargeViewerViewportLink(false);
                end
                replacedImageData = true;

                % Display-ready Image5D source and its title/scaling/availability metadata.
                stage = tic;
                [data,info] = oops.render.source(image,names(k),settings);
                oops.Log.DEBUG(sprintf( ...
                    'Resolved panel %d source %s in %.3f s; available=%s.', ...
                    k,names(k),toc(stage),yesNo(info.Available)));

                % ImageAxes for the current left/right panel.
                viewer = viewers{k};

                if info.Available

                    % Clear any prior unavailability reason retained by this
                    % reused panel when an active image/source becomes available.
                    obj.ViewerPanels(k).Title = char( ...
                        oops.config.View.sourceLabels(names(k)));

                    % Whether the viewer already represents this same image/source pair.
                    sameSource = obj.ViewerKeys(k) == key;

                    % Current component/Z/T indices retained when refreshing the same source.
                    indices = [viewer.C viewer.Z viewer.T];
                    stage = tic;
                    viewer.ImageData = data;
                    oops.Log.DEBUG(sprintf( ...
                        'Assigned panel %d ImageAxes data in %.3f s.',k,toc(stage)));

                    if sameSource
                        viewer.C = min(indices(1),data.NumComponents);
                        viewer.Z = min(indices(2),data.SizeZ);
                        viewer.T = min(indices(3),data.SizeT);
                    end

                    if isempty(info.ComponentColormaps)
                        viewer.ComponentColormaps = repmat({info.Colormap},1,data.NumComponents);
                    else
                        viewer.ComponentColormaps = info.ComponentColormaps;
                    end

                    % Every source supplies complete coloring state so a viewer
                    % cannot inherit mode or colors from its previous content.
                    if ~isempty(info.ComponentColors)
                        viewer.ComponentColors = info.ComponentColors;
                    end

                    viewer.ComponentColorMode = char(info.ComponentColorMode);

                    if ~isempty(info.ComponentCLims)
                        viewer.CLimMode = 'manual';
                        viewer.ComponentCLims = info.ComponentCLims;
                    elseif ~isempty(info.CLim)
                        viewer.CLimMode = 'manual';
                        viewer.ComponentCLims = repmat({info.CLim},1,data.NumComponents);
                    elseif settings.Display.KeepAutoDisplayIntensity
                        viewer.CLimMode = 'auto';
                    else
                        viewer.CLimMode = 'manual';
                    end

                    viewer.ImageVisible = 'on';
                    viewer.AxesVisible = 'on';
                else
                    viewer.CData = [];
                    viewer.ImageVisible = 'off';
                    viewer.AxesVisible = 'off';
                    label = oops.config.View.sourceLabels(names(k));
                    obj.ViewerPanels(k).Title = char(label + " — " + info.Reason);
                end

                obj.ViewerKeys(k) = key;
            end

            if replacedImageData
                obj.restoreLockedViewport(obj.LeftViewer,viewportStates{1});
                obj.restoreLockedViewport(obj.RightViewer,viewportStates{2});
            end

            % Link after both sources are ready, using the left viewer as the
            % initial viewport when a new pair becomes visible.
            if linkViewports
                obj.setLargeViewerViewportLink(true);
            end

            if any(ismember(names,["Scatterplot","Swarmplot","PolarHistogram"]))
                stage = tic;
                obj.refreshPlots();
                oops.Log.DEBUG(sprintf('Refreshed plots in %.3f s.',toc(stage)));
            end

            if names(2) == "Objects"
                stage = tic;
                obj.refreshObjectViewers(force);
                oops.Log.DEBUG(sprintf('Refreshed object viewers in %.3f s.',toc(stage)));
            end

            if names(1) == "ObjectPlots", obj.refreshObjectPlots(); end

            stage = tic;
            obj.refreshViewerRegions();
            oops.Log.DEBUG(sprintf( ...
                'Refreshed masks and object boundaries in %.3f s.',toc(stage)));

            stage = tic;
            obj.refreshOrientationFields(names);
            oops.Log.DEBUG(sprintf( ...
                'Refreshed orientation fields in %.3f s.',toc(stage)));

            if refreshControls
                stage = tic;
                obj.refreshSegmentationControls();
                obj.refreshDisplayLimits();
                oops.Log.DEBUG(sprintf( ...
                    'Refreshed viewer-related controls in %.3f s.',toc(stage)));
            end

            clear displayGuard;

        end

        function onViewerDisplayStateChanged(obj,viewer,event)
        %ONVIEWERDISPLAYSTATECHANGED Persist contrast changed with ImageAxes tools.

            if obj.SyncingViewerDisplay || isempty(obj.Project)
                return;
            end

            % Native mask visibility remains the public ImageAxes control. Load
            % the model mask only when the user reveals it.
            if event.Property == "MaskEnabled"

                if viewer.MaskEnabled
                    obj.refreshViewerRegions();
                end

                return;
            end

            if ismember(event.Property,["ComponentColorMode","ComponentColors","ComponentColormaps"])
                obj.persistViewerColoring(viewer,event);
                return;
            end

            if event.Property ~= "ComponentCLims"
                return;
            end

            source = "";

            if viewer == obj.LeftViewer
                source = obj.Settings.View.LeftSource;
            elseif viewer == obj.RightViewer
                source = obj.Settings.View.RightSource;
            end

            if ismember(source,["Input","Corrected","AverageIntensity"])
                domain = "Intensity";
            elseif source == "Order"
                domain = "Order";
            elseif source == "Channels"
                obj.persistChannelDisplayRanges(viewer,event);
                return;
            else
                return;
            end

            image = obj.Project.ActiveImage;

            if isempty(image)
                return;
            end

            % ImageAxes reports the effective limits of its active component.
            % Intensity frames share one model range, so the selected range is
            % propagated to every visible source in the same display domain.
            value = viewer.CLim;

            if domain == "Intensity"
                value = oops.render.normalizeIntensityDisplayRange(image,value);
            end

            % Ignore incomplete or unsupported values before entering model setters.
            if numel(value) ~= 2 || any(~isfinite(value)) || value(1) >= value(2)
                return;
            end

            % Order is physically constrained to [0,1], whereas intensity
            % limits follow the source data and detector display convention.
            if domain == "Order" && (value(1) < 0 || value(2) > 1)
                return;
            end

            % Model/config events emitted below must not trigger a full viewer
            % refresh while the existing ImageAxes content is still valid.
            previous = obj.Processing;
            obj.Processing = true;
            processingGuard = onCleanup(@() obj.restoreProcessing(previous));

            image.setDisplayRange(domain,value);
            obj.Settings.Display.("KeepAutoDisplay"+domain) = false;

            if obj.Settings.Display.("LockDisplay"+domain)
                obj.Settings.Display.("LockedDisplayRange"+domain) = value;
            end

            kind = "Order";
            if domain == "Intensity", kind = "Primary"; end
            target = struct('Kind',kind,'Domain',domain,'ChannelID',"");
            obj.applyDisplayRangeToViewers(target,value);
            obj.refreshDisplayLimits();
            clear processingGuard;
        end

        function persistViewerColoring(obj,viewer,event)
        %PERSISTVIEWERCOLORING Commit native ImageAxes appearance edits.

            source = "";
            if viewer == obj.LeftViewer
                source = obj.Settings.View.LeftSource;
            elseif viewer == obj.RightViewer
                source = obj.Settings.View.RightSource;
            end

            image = obj.Project.ActiveImage;
            if isempty(image)
                return;
            end

            if ismember(source,["Input","Corrected","AverageIntensity"])
                modeProperty = "IntensityColorMode";
                definitions = image.PrimaryChannel;
                mapDomain = "";
            elseif source == "Channels"
                modeProperty = "IntensityColorMode";
                definitions = obj.Project.Channels.Channels;
                definitions = [image.PrimaryChannel; definitions([definitions.IsAuxiliary])];
                mapDomain = "";
            elseif ismember(source,["Order","Azimuth","Mask"])
                modeProperty = source + "ColorMode";
                definitions = oops.model.ChannelDefinition.empty(0,1);
                mapDomain = source;
            else
                return;
            end

            previous = obj.Processing;
            obj.Processing = true;
            guard = onCleanup(@() obj.restoreProcessing(previous));

            if event.Property == "ComponentColorMode"
                obj.Settings.Display.(modeProperty) = string(viewer.ComponentColorMode);
            elseif event.Property == "ComponentColors"
                indices = event.ComponentIdx;
                if isempty(indices), indices = 1:viewer.NumComponents; end
                colors = viewer.ComponentColors;

                if mapDomain ~= ""
                    obj.Settings.Colormaps.(mapDomain+"Color") = string(colors{indices(1)});
                else
                    for index = reshape(indices,1,[])
                        definitionIndex = min(index,numel(definitions));
                        if definitionIndex < 1, continue; end
                        [~,rgb] = matlabx.image.normalizeComponentColor(colors{index});
                        definitions(definitionIndex).setColor(rgb);
                    end
                end
            elseif event.Property == "ComponentColormaps"
                indices = event.ComponentIdx;
                if isempty(indices), indices = 1:viewer.NumComponents; end
                maps = viewer.ComponentColormaps;

                for index = reshape(indices,1,[])
                    [name,category] = oops.render.identifyColormap(maps{index});
                    if name == "", continue; end

                    if mapDomain ~= ""
                        obj.Settings.Colormaps.setMap(mapDomain,name,category);
                        break;
                    end

                    definitionIndex = min(index,numel(definitions));
                    if definitionIndex >= 1
                        definitions(definitionIndex).setColormap(name,category);
                    end
                end
            end

            obj.refreshColormapControls();
            clear guard;
            obj.refreshViewers(true);
        end

        function persistChannelDisplayRanges(obj,viewer,event)
        %PERSISTCHANNELDISPLAYRANGES Store primary and auxiliary channel contrast.

            image = obj.Project.ActiveImage;

            if isempty(image)
                return;
            end

            previous = obj.Processing;
            obj.Processing = true;
            guard = onCleanup(@() obj.restoreProcessing(previous));

            definitions = obj.Project.Channels.Channels;
            definitions = definitions([definitions.IsAuxiliary]);
            indices = event.ComponentIdx;

            if isempty(indices)
                indices = 1:min(numel(definitions)+1,viewer.NumComponents);
            end

            limits = viewer.ComponentCLims;

            for index = reshape(indices,1,[])

                if index == 1
                    value = oops.render.normalizeIntensityDisplayRange(image,limits{1});
                    image.setDisplayRange("Intensity",value);
                    obj.Settings.Display.KeepAutoDisplayIntensity = false;
                    if obj.Settings.Display.LockDisplayIntensity
                        obj.Settings.Display.LockedDisplayRangeIntensity = value;
                    end
                    continue;
                end

                auxiliaryIndex = index-1;

                if auxiliaryIndex > numel(definitions) || index > numel(limits)
                    continue;
                end

                assignment = image.getAuxiliaryChannel(definitions(auxiliaryIndex).ID);

                if ~isempty(assignment)
                    channelID = definitions(auxiliaryIndex).ID;
                    image.setAuxiliaryDisplayRange(channelID,limits{index});
                    obj.Settings.Display.setAuxiliaryPolicy( ...
                        channelID,"KeepAuto",false);
                    policy = obj.Settings.Display.auxiliaryPolicy(channelID);
                    if policy.Lock
                        obj.Settings.Display.setAuxiliaryPolicy( ...
                            channelID,"LockedRange",limits{index});
                    end
                end
            end
            clear guard;
            obj.refreshDisplayLimits();
        end

        function applyDisplayRangeToViewers(obj,target,value)
        %APPLYDISPLAYRANGETOVIEWERS Synchronize visible sources without rebuilding them.

            obj.SyncingViewerDisplay = true;
            displayGuard = onCleanup(@() obj.endViewerDisplaySync());

            % Main sources whose pixels use the shared image display domain.
            names = [obj.Settings.View.LeftSource,obj.Settings.View.RightSource];
            viewers = {obj.LeftViewer,obj.RightViewer};
            domain = target.Domain;

            if target.Kind == "Primary"
                affected = ismember(names,["Input","Corrected","AverageIntensity","Channels"]);
            elseif target.Kind == "Order"
                affected = names == "Order";
            else
                affected = names == "Channels";
            end

            for k = find(affected)
                currentViewer = viewers{k};
                currentViewer.CLimMode = 'manual';
                if target.Kind == "Primary" && names(k) == "Channels"
                    limits = currentViewer.ComponentCLims;
                    limits{1} = value;
                    currentViewer.ComponentCLims = limits;
                elseif target.Kind == "Auxiliary"
                    definitions = obj.Project.Channels.Channels;
                    definitions = definitions([definitions.IsAuxiliary]);
                    index = find([definitions.ID] == target.ChannelID,1)+1;
                    limits = currentViewer.ComponentCLims;
                    if ~isempty(index) && index <= numel(limits)
                        limits{index} = value;
                        currentViewer.ComponentCLims = limits;
                    end
                else
                    currentViewer.ComponentCLims = ...
                        repmat({value},1,currentViewer.NumComponents);
                end
            end

            if target.Kind == "Auxiliary"
                clear displayGuard;
                return;
            end

            % RGB derived views bake both domains into their pixels, so live
            % slider previews rebuild only the visible dependent composites.
            derived = ["IntensityWeightedOrder","IntensityWeightedAzimuth", ...
                "AzimuthOrderIntensityHSV"];
            image = obj.Project.ActiveImage;

            % Replacing the ImageData of a visible derived composite resets
            % ImageAxes by design. Preserve locked navigation around only these
            % necessary pixel rebuilds and isolate the linked peer while doing so.
            derivedAffected = find(ismember(names,derived));
            if target.Kind == "Order"
                derivedAffected(names(derivedAffected) == "IntensityWeightedAzimuth") = [];
            end
            viewportStates = {obj.captureLockedViewport(obj.LeftViewer), ...
                obj.captureLockedViewport(obj.RightViewer)};
            relink = ~isempty(derivedAffected) && ...
                obj.LeftViewer.Visible == "on" && obj.RightViewer.Visible == "on";
            if relink
                obj.setLargeViewerViewportLink(false);
            end

            for k = derivedAffected

                if target.Kind == "Primary"
                    rgb = oops.render.derivedVisualization( ...
                        image,names(k),obj.Settings,IntensityLimits=value);
                else
                    rgb = oops.render.derivedVisualization( ...
                        image,names(k),obj.Settings,OrderLimits=value);
                end

                label = oops.config.View.sourceLabels(names(k));
                viewers{k}.ImageData = matlabx.image.Image5D.fromComponents( ...
                    rgb,Names=label,Kinds="rgb");
            end

            if ~isempty(derivedAffected)
                obj.restoreLockedViewport(obj.LeftViewer,viewportStates{1});
                obj.restoreLockedViewport(obj.RightViewer,viewportStates{2});
                if relink
                    obj.setLargeViewerViewportLink(true);
                end
            end

            % Object crops share their parent image's intensity and order limits.
            if obj.Settings.View.RightSource == "Objects"

                if target.Kind == "Primary"
                    objectViewer = obj.ObjectViewers{1};
                else
                    objectViewer = obj.ObjectViewers{2};
                end

                if objectViewer.ImageVisible == "on"
                    objectViewer.CLimMode = 'manual';
                    objectViewer.ComponentCLims = ...
                        repmat({value},1,objectViewer.NumComponents);
                end
            end

            clear displayGuard;
        end

        function state = captureLockedViewport(~,viewer)
        %CAPTURELOCKEDVIEWPORT Record normalized navigation for a locked viewer.

            state = struct('Preserve',false,'Center',[0.5 0.5],'ZoomFactor',1);
            if isempty(viewer) || ~isvalid(viewer) || ...
                    ~viewer.ZoomEnabled || viewer.FollowCursorEnabled || ...
                    isempty(viewer.ImageData)
                return;
            end

            width = viewer.ImageData.SizeX;
            height = viewer.ImageData.SizeY;
            if width < 1 || height < 1
                return;
            end

            viewport = viewer.getViewport();
            state.Preserve = true;
            state.Center = (viewport.Center - 0.5) ./ [width height];
            state.ZoomFactor = viewport.ZoomFactor;
        end

        function restoreLockedViewport(~,viewer,state)
        %RESTORELOCKEDVIEWPORT Map captured navigation onto current dimensions.

            if ~state.Preserve || isempty(viewer) || ~isvalid(viewer) || ...
                    isempty(viewer.ImageData)
                return;
            end

            width = viewer.ImageData.SizeX;
            height = viewer.ImageData.SizeY;
            center = 0.5 + state.Center .* [width height];
            viewer.setViewportCenterAndZoomFactor(center,state.ZoomFactor);
        end

        function syncPanelContent(obj,names)
        %SYNCPANELCONTENT Mount each requested source in one stable panel host.

            viewers = {obj.LeftViewer,obj.RightViewer};
            plotAxes = {obj.LeftPlotAxes,obj.RightPlotAxes};

            % The object quadrant grid replaces the complete normal right panel.
            showingObjects = names(2) == "Objects";
            obj.ViewerPanels(2).Visible = matlab.lang.OnOffSwitchState(~showingObjects);
            obj.ObjectViewerGrid.Visible = matlab.lang.OnOffSwitchState(showingObjects);
            obj.ObjectNavigationGrid.Visible = matlab.lang.OnOffSwitchState(showingObjects);
            showingObjectPlots = names(1) == "ObjectPlots";
            obj.ViewerPanels(1).Visible = matlab.lang.OnOffSwitchState(~showingObjectPlots);
            obj.ObjectPlotGrid.Visible = matlab.lang.OnOffSwitchState(showingObjectPlots);
            if ~showingObjectPlots && obj.ObjectPlotKey ~= ""
                obj.clearObjectPlots("No active object");
                obj.ObjectPlotKey = "";
            end

            if ~showingObjects && ~isempty(obj.Project)
                obj.Project.CacheManager.releasePinnedCorrected();
            end

            for k = 1:2
                obj.ViewerPanels(k).Title = char( ...
                    oops.config.View.sourceLabels(names(k)));

                switch names(k)
                    case "Scatterplot"
                        viewers{k}.Visible = 'off';
                        plotAxes{k}.Visible = 'on';
                        obj.mountPlot(plotAxes{k},obj.ScatterRenderer,names(k));

                    case "Swarmplot"
                        viewers{k}.Visible = 'off';
                        plotAxes{k}.Visible = 'on';
                        obj.mountPlot(plotAxes{k},obj.SwarmRenderer,names(k));

                    case "PolarHistogram"
                        viewers{k}.Visible = 'off';
                        plotAxes{k}.Visible = 'on';
                        obj.mountPlot(plotAxes{k},obj.PolarHistogramRenderer,names(k));

                    case "Empty"
                        viewers{k}.Visible = 'off';
                        plotAxes{k}.clear();
                        plotAxes{k}.Visible = 'off';

                    case {"Objects","ObjectPlots"}
                        viewers{k}.Visible = 'off';
                        plotAxes{k}.clear();
                        plotAxes{k}.Visible = 'off';

                    otherwise
                        plotAxes{k}.clear();
                        plotAxes{k}.Visible = 'off';
                        viewers{k}.Visible = 'on';
                end
            end

            obj.PanelContentNames = names;
        end

        function mountPlot(obj,host,renderer,source)
            host.mount(renderer);
            obj.applyPlotAxesSettings(host,obj.plotAxesDomain(source));
        end

        function applyPlotAxesSettings(obj,host,domain)
            settings = obj.Settings.(domain).toStruct();
            settings.AxesView = struct('XLim',settings.XLimits,'YLim',settings.YLimits, ...
                'XTickInterval',settings.XTickInterval,'YTickInterval',settings.YTickInterval, ...
                'LegendVisible',settings.LegendVisible,'RightYLim',[], ...
                'LeftYColor',[],'RightYColor',[]);
            if domain == "ObjectMidlineScanAxes"
                settings.AxesView.RightYLim = settings.RightYLimits;
                settings.AxesView.LeftYColor = settings.LeftYColor;
                settings.AxesView.RightYColor = settings.RightYColor;
                settings = rmfield(settings,{'RightYLimits','LeftYColor','RightYColor'});
            end
            settings.BackgroundColorOverride = settings.BackgroundColor;
            settings.AxesColorOverride = settings.AxesColor;
            settings.ForegroundColorOverride = settings.ForegroundColor;
            settings = rmfield(settings,{'XLimits','YLimits','XTickInterval','YTickInterval', ...
                'LegendVisible','BackgroundColor','AxesColor','ForegroundColor'});
            host.applyAxesSettings(settings);
        end

        function savePlotAxesSettings(obj,host,settings)
            if host == obj.ObjectPlotHosts{1}
                source = "ObjectMidlineScan";
            elseif host == obj.ObjectPlotHosts{2}
                source = "ObjectIntensityProfile";
            elseif host == obj.LeftPlotAxes
                source = obj.PanelContentNames(1);
            else
                source = obj.PanelContentNames(2);
            end
            domain = obj.plotAxesDomain(source);
            view = settings.AxesView;
            settings.XLimits = view.XLim;
            settings.YLimits = view.YLim;
            if domain == "ObjectMidlineScanAxes" && numel(host.Axes.YAxis) == 2
                settings.RightYLimits = view.RightYLim;
                settings.LeftYColor = view.LeftYColor;
                settings.RightYColor = view.RightYColor;
            end
            settings.XTickInterval = view.XTickInterval;
            settings.YTickInterval = view.YTickInterval;
            settings.LegendVisible = view.LegendVisible;
            settings.BackgroundColor = settings.BackgroundColorOverride;
            settings.AxesColor = settings.AxesColorOverride;
            settings.ForegroundColor = settings.ForegroundColorOverride;
            if source == "Swarmplot"
                previousAxesColor = obj.Settings.SwarmPlotAxes.AxesColor;
            end
            obj.CommittingPlotAxesSettings = true;
            cleanup = onCleanup(@() obj.endPlotAxesCommit());
            obj.Settings.(domain).fromStruct(settings);
            clear cleanup
            if source == "Swarmplot"
                obj.refreshSwarmAfterAxesColorChange(previousAxesColor);
            end
        end

        function endPlotAxesCommit(obj)
            obj.CommittingPlotAxesSettings = false;
        end

        function domain = plotAxesDomain(~,source)
            switch source
                case "Scatterplot"
                    domain = "ScatterPlotAxes";
                case "Swarmplot"
                    domain = "SwarmPlotAxes";
                case "PolarHistogram"
                    domain = "PolarHistogramAxes";
                case "ObjectMidlineScan"
                    domain = "ObjectMidlineScanAxes";
                case "ObjectIntensityProfile"
                    domain = "ObjectIntensityProfileAxes";
                otherwise
                    domain = "";
            end
        end

        function setLargeViewerViewportLink(obj,enabled)
        %SETLARGEVIEWERVIEWPORTLINK Synchronize navigation between main viewers.

            % The large viewers own no other link groups, so removing a link from
            % either participant safely disconnects the complete pair.
            if ~enabled

                if obj.LeftViewer.hasLinks
                    obj.LeftViewer.removeLinks();
                elseif obj.RightViewer.hasLinks
                    obj.RightViewer.removeLinks();
                end

                return
            end

            % An established pair already propagates viewport changes in both directions.
            if obj.LeftViewer.hasLinks && obj.RightViewer.hasLinks
                return
            end

            % Recover a partial link state before constructing the expected pair.
            if obj.LeftViewer.hasLinks
                obj.LeftViewer.removeLinks();
            elseif obj.RightViewer.hasLinks
                obj.RightViewer.removeLinks();
            end

            obj.LeftViewer.addLink(obj.RightViewer,{'Viewport'});
        end

        function refreshObjectPlots(obj)
        %REFRESHOBJECTPLOTS Draw both profiles for the active object.
            region = obj.Project.ActiveObject;
            if isempty(region)
                obj.clearObjectPlots("No active object");
                obj.ObjectPlotKey = "";
                return;
            end
            key = region.Parent.ID + ":" + region.ID;
            if obj.ObjectPlotKey == key, return; end
            obj.ObjectPlotKey = key;
            titles = ["Midline scan","Intensity fit"];
            for k = 1:2
                host = obj.ObjectPlotHosts{k};
                old = host.Content;
                host.clear();
                if ~isempty(old), delete(old); end
                renderer = [];
                try
                    if k == 1
                        style = obj.Settings.ObjectMidlineScan.toStruct();
                        sources = string(style.Source);
                        if sources == "Order and Intensity", sources = ["Order","Intensity"]; end
                        [distance,profiles] = oops.analysis.objectMidlineScan(region,sources,style);
                        style.BackgroundColor = [1 1 1];
                        style.ForegroundColor = [0 0 0];
                        renderer = oops.plot.ObjectMidlineScanRenderer(distance,profiles,sources,style);
                        domain = "ObjectMidlineScanAxes";
                    else
                        fit = oops.analysis.objectIntensityFit(region);
                        renderer = oops.plot.ObjectIntensityFitRenderer( ...
                            fit,obj.Settings.ObjectIntensityProfile.toStruct());
                        domain = "ObjectIntensityProfileAxes";
                    end
                    host.mount(renderer);
                    obj.applyPlotAxesSettings(host,domain);
                    obj.ObjectPlotPanels(k).Title = titles(k);
                catch ME
                    host.clear();
                    if ~isempty(renderer), delete(renderer); end
                    obj.ObjectPlotPanels(k).Title = titles(k)+" — Unavailable";
                    if strcmp(ME.identifier,'oops:plot:NoMidline')
                        oops.Log.WARN("Midline scan unavailable for "+region.Name+": no usable midline.");
                    else
                        oops.Log.DEBUG(titles(k)+" unavailable: "+string(ME.message));
                    end
                end
            end
        end

        function clearObjectPlots(obj,reason)
            titles = ["Midline scan","Intensity fit"];
            for k = 1:numel(obj.ObjectPlotHosts)
                host = obj.ObjectPlotHosts{k};
                if ~isvalid(host), continue; end
                renderer = host.Content;
                host.clear();
                if ~isempty(renderer), delete(renderer); end
                obj.ObjectPlotPanels(k).Title = titles(k)+" — "+reason;
            end
        end

        function refreshObjectViewers(obj,force)
        %REFRESHOBJECTVIEWERS Populate the four aligned crops for the active object.

            region = obj.Project.ActiveObject;

            if isempty(region)
                obj.Project.CacheManager.releasePinnedCorrected();
                obj.clearObjectViewers("No active object");
                obj.ObjectViewerKey = "";
                return;
            end

            % Identity key avoids rebuilding four Image5D objects for unrelated refreshes.
            key = region.Parent.ID + ":" + region.ID;

            % Object navigation repeatedly crops one parent stack. Pin exactly
            % that image while this view is active, replacing any previous pin.
            image = region.Parent;
            calibrationIDs = image.Parent.CalibrationIDs;
            cache = obj.Project.CacheManager;

            if ~cache.isCorrectedPinned(image.ID,calibrationIDs)
                cache.releasePinnedCorrected();
            end

            corrected = oops.analysis.Analyzer.correctedStack(image);
            cache.pinCorrected(image.ID,calibrationIDs,corrected);

            if ~force && obj.ObjectViewerKey == key
                return;
            end

            [sources,info,objectMask,geometry] = oops.render.objectSources( ...
                region,obj.Settings,Corrected=corrected);

            for k = 1:numel(obj.ObjectViewers)

                % Persistent ImageAxes and titled outer panel for this quadrant.
                viewer = obj.ObjectViewers{k};
                panel = obj.ObjectViewerPanels(k);

                if ~info(k).Available
                    viewer.CData = [];
                    viewer.Mask = [];
                    viewer.ImageVisible = 'off';
                    viewer.AxesVisible = 'off';
                    panel.Title = char(info(k).Title + " — " + info(k).Reason);
                    continue;
                end

                % Preserve polarization component when refreshing the same object.
                component = viewer.C;
                viewer.ImageData = sources{k};
                viewer.C = min(component,sources{k}.NumComponents);
                viewer.ShowComposite = 'off';
                viewer.ComponentColormaps = repmat( ...
                    {info(k).Colormap},1,sources{k}.NumComponents);

                if ~isempty(info(k).ComponentColors)
                    viewer.ComponentColors = info(k).ComponentColors;
                end

                viewer.ComponentColorMode = char(info(k).ComponentColorMode);

                if ~isempty(info(k).CLim)
                    viewer.CLimMode = 'manual';
                    viewer.ComponentCLims = repmat( ...
                        {info(k).CLim},1,sources{k}.NumComponents);
                end

                % Every crop receives the same active-object membership mask.
                viewer.Mask = objectMask;
                viewer.ImageVisible = 'on';
                viewer.AxesVisible = 'on';
                panel.Title = char(info(k).Title);
            end

            % Passive active-object overlays share this crop's local coordinates.
            obj.refreshObjectViewerOverlays(region,geometry,objectMask);

            obj.ObjectViewerKey = key;
        end

        function refreshObjectViewerOverlays(obj,region,geometry,objectMask)
        %REFRESHOBJECTVIEWEROVERLAYS Update passive overlays for all four crops.

            if isempty(obj.Project) || isempty(obj.ObjectViewers)
                return;
            end

            if nargin < 2
                region = obj.Project.ActiveObject;
            end

            if isempty(region)
                obj.clearObjectViewerOverlays();
                return;
            end

            % Crop geometry is cheap to reconstruct for appearance-only changes.
            if nargin < 3
                display = obj.Settings.ObjectDisplay;
                geometry = region.getCropGeometry( ...
                    Margin=display.CropMargin,Square=display.SquareCrop);
            end

            if nargin < 4
                [objectMask,geometry] = region.getMask( ...
                    Margin=obj.Settings.ObjectDisplay.CropMargin, ...
                    Square=obj.Settings.ObjectDisplay.SquareCrop);
            end

            % Convert the parent-image boundary from [x y] to local coordinates.
            boundary = region.getBoundaryVertices();

            if ~isempty(boundary)
                localRC = geometry.toLocal(boundary(:,[2 1]));
                boundary = localRC(:,[2 1]);
            end

            % Base boundary color follows either the custom setting or object label.
            selection = obj.Settings.ObjectSelection;
            boundaryColor = selection.Color;

            if selection.ColorMode == "Label" && ~isempty(region.Label)
                boundaryColor = region.Label.Color;
            end

            % Convert the stored parent-image [x y] midline into this crop.
            midline = region.Midline;
            hasMidline = oops.analysis.hasUsableMidline(midline);
            if ~hasMidline && any(cellfun(@(tool) tool.Enabled,obj.ObjectViewerMidlineTools))
                oops.Log.WARN("Midline overlay unavailable for "+region.Name+": no usable midline.");
            end

            if hasMidline
                localRC = geometry.toLocal(midline(:,[2 1]));
                midline = localRC(:,[2 1]);
            else
                midline = zeros(0,2);
            end

            % Sample analytical values only at this object's local pixels.
            image = region.Parent;
            hasOrientation = ~isempty(image.Order) && ~isempty(image.Azimuth);
            renderOrientation = hasOrientation && any(cellfun( ...
                @(tool) tool.Enabled,obj.ObjectViewerOrientationTools));
            x = zeros(0,1);
            y = zeros(0,1);
            angle = zeros(0,1);
            magnitude = zeros(0,1);

            if renderOrientation
                indices = find(objectMask);
                [rows,columns] = ind2sub(size(objectMask),indices);

                % Apply the same spatial sampling interval used by main fields.
                spacing = obj.Settings.AzimuthDisplay.ScaleDownFactor;

                if spacing > 1
                    keep = mod(rows-1,spacing) == 0 & ...
                        mod(columns-1,spacing) == 0;
                    indices = indices(keep);
                    rows = rows(keep);
                    columns = columns(keep);
                end

                % Crop analytical outputs before reading local object membership.
                order = geometry.extract(image.Order,FillValue=0);
                azimuth = geometry.extract(image.Azimuth,FillValue=0);
                magnitude = order(indices);
                angle = azimuth(indices);

                % Invalid analysis pairs are rare and checked only within the object.
                finite = isfinite(angle) & isfinite(magnitude);
                x = double(columns(finite));
                y = double(rows(finite));
                angle = double(angle(finite));
                magnitude = double(magnitude(finite));
            end

            % Direction uses azimuth colors; magnitude uses the order map.
            azimuthSettings = obj.Settings.AzimuthDisplay;

            if azimuthSettings.ColorMode == "Magnitude"
                map = oops.render.colormap(obj.Settings.Colormaps,"Order");
            else
                map = oops.render.colormap(obj.Settings.Colormaps,"Azimuth");
            end

            for k = 1:numel(obj.ObjectViewers)

                % A blank source cannot host a meaningful active-object overlay.
                available = logical(obj.ObjectViewers{k}.ImageVisible);

                boundaryContent = obj.ObjectViewerBoundaryContents{k};
                boundaryContent.setStyle(boundaryColor,selection.LineWidth);
                boundaryContent.setData(boundary);
                obj.ObjectViewerBoundaryTools{k}.setAvailable(available && ~isempty(boundary));

                field = obj.ObjectViewerOrientationFields{k};
                field.setStyle( ...
                    ColorMode=azimuthSettings.ColorMode, ...
                    Colormap=map, ...
                    Color=azimuthSettings.Color, ...
                    LineWidth=azimuthSettings.LineWidth, ...
                    Alpha=azimuthSettings.LineAlpha, ...
                    Scale=azimuthSettings.LineScale);
                field.setData(x,y,angle,magnitude);
                obj.ObjectViewerOrientationTools{k}.setAvailable( ...
                    available && hasOrientation);

                % Black remains visible over the binary mask; white suits other images.
                midlineColor = [1 1 1];

                if k == 3
                    midlineColor = [0 0 0];
                end

                midlineContent = obj.ObjectViewerMidlineContents{k};
                midlineContent.setStyle(midlineColor,1);
                midlineContent.setData(midline);
                obj.ObjectViewerMidlineTools{k}.setAvailable( ...
                    available && hasMidline);
            end
        end

        function clearObjectViewerOverlays(obj)
        %CLEAROBJECTVIEWEROVERLAYS Clear and disable every passive object overlay.

            for k = 1:numel(obj.ObjectViewers)
                obj.ObjectViewerBoundaryContents{k}.clear();
                obj.ObjectViewerBoundaryTools{k}.setAvailable(false);
                obj.ObjectViewerOrientationFields{k}.clear();
                obj.ObjectViewerOrientationTools{k}.setAvailable(false);
                obj.ObjectViewerMidlineContents{k}.clear();
                obj.ObjectViewerMidlineTools{k}.setAvailable(false);
            end
        end

        function clearObjectViewers(obj,reason)
        %CLEAROBJECTVIEWERS Empty all quadrants while retaining the stable layout.

            titles = ["Corrected intensity","Order","Mask","Azimuth"];

            for k = 1:numel(obj.ObjectViewers)
                viewer = obj.ObjectViewers{k};
                viewer.CData = [];
                viewer.Mask = [];
                viewer.ImageVisible = 'off';
                viewer.AxesVisible = 'off';
                obj.ObjectViewerPanels(k).Title = char(titles(k)+" — "+reason);
            end

            obj.clearObjectViewerOverlays();
        end

        function stepActiveObject(obj,direction)
        %STEPACTIVEOBJECT Move to the adjacent object, wrapping at either end.

            image = obj.Project.ActiveImage;

            if isempty(image) || isempty(image.Objects)
                return;
            end

            % Current member position, falling back to the first object if unset.
            ids = oops.model.internal.ids(image.Objects);
            index = find(ids == image.ActiveObjectID,1);

            if isempty(index)
                index = 1;
            else
                index = mod(index-1+direction,numel(ids))+1;
            end

            image.setActiveObject(ids(index));
        end

        function deleteActiveObject(obj)
        %DELETEACTIVEOBJECT Remove the active image's currently displayed object.

            image = obj.Project.ActiveImage;

            if isempty(image) || isempty(image.ActiveObject)
                return;
            end

            obj.deleteObjects(image.ActiveObjectID);
        end

        function refreshPlots(obj)
        %REFRESHPLOTS Rebuild visible plot data from stored object measurements.

            names = [obj.Settings.View.LeftSource, ...
                obj.Settings.View.RightSource];

            if any(names == "Scatterplot")
                obj.refreshScatterPlot();
            end

            if any(names == "Swarmplot")
                obj.refreshSwarmPlot();
            end

            if any(names == "PolarHistogram")
                obj.refreshPolarHistogram();
            end
        end

        function tf = plotSettingsUse(obj,property,value)
        %PLOTSETTINGSUSE True when either configurable plot depends on one scope.
        % Visibility is intentionally handled by refreshPlots so navigation
        % events do not need to duplicate view-source routing rules.

            tf = obj.Settings.ScatterPlot.(property) == value || ...
                obj.Settings.SwarmPlot.(property) == value;
        end

        function refreshPolarHistogram(obj)
        %REFRESHPOLARHISTOGRAM Build one image- or group-scoped axial histogram.

            settings = obj.Settings.PolarHistogram;
            members = oops.model.Object.empty(0,1);

            if settings.DataSource == "Group"
                group = obj.Project.ActiveGroup;

                if ~isempty(group)
                    members = obj.groupObjects(group);
                end
            else
                image = obj.Project.ActiveImage;

                if ~isempty(image)
                    members = image.Objects;
                end
            end

            % Model angles are stored in degrees; the renderer consumes axial radians.
            angles = deg2rad(obj.objectValues(members,settings.Variable));
            data = oops.plot.PolarHistogramData(Angles=angles);

            % Use the unshifted circular azimuth map, matching orientation-line colors.
            map = oops.render.colormap(obj.Settings.Colormaps,"Azimuth");
            variableLabel = oops.model.ObjectMeasurements.label( ...
                settings.Variable,obj.Project);
            style = oops.plot.PolarHistogramStyle( ...
                Title=settings.DataSource + " - Object " + variableLabel, ...
                BinCount=settings.BinCount, ...
                Colormap=map, ...
                WedgeFaceAlpha=settings.WedgeFaceAlpha, ...
                WedgeFaceColorMode=settings.WedgeFaceColorMode, ...
                WedgeFaceColor=settings.WedgeFaceColor, ...
                WedgeEdgeColorMode=settings.WedgeEdgeColorMode, ...
                WedgeEdgeColor=settings.WedgeEdgeColor, ...
                WedgeLineWidth=settings.WedgeLineWidth, ...
                GridlinesColor=settings.GridlinesColor, ...
                LabelsColor=settings.LabelsColor, ...
                GridlinesLineWidth=settings.GridlinesLineWidth, ...
                CircleBackgroundColor=settings.CircleBackgroundColor, ...
                CircleColor=settings.CircleColor, ...
                CircleLineWidth=settings.CircleLineWidth, ...
                BackgroundColor=settings.BackgroundColor);

            obj.PolarHistogramRenderer.update(data,style);
        end

        function refreshScatterPlot(obj)
        %REFRESHSCATTERPLOT Normalize model scalars for the scatter renderer.

            settings = obj.Settings.ScatterPlot;
            [groups,labels] = obj.plotScope( ...
                settings.GroupsIncluded,settings.LabelsIncluded);
            [members,groupNames] = obj.plotPartitions( ...
                settings.GroupingType,groups,labels);

            if isempty(members)
                members = {oops.model.Object.empty(0,1)};
                groupNames = "No data";
            end

            % Series names enter tick labels and legends that use the TeX interpreter.
            displayGroupNames = oops.render.escapeTeX(groupNames);

            xData = cell(size(members));
            yData = cell(size(members));
            plottedMembers = cell(size(members));

            % Remove incomplete pairs while retaining object alignment for color data.
            for k = 1:numel(members)
                x = obj.objectValues(members{k},settings.XVariable);
                y = obj.objectValues(members{k},settings.YVariable);
                keep = isfinite(x) & isfinite(y);
                xData{k} = x(keep);
                yData{k} = y(keep);
                plottedMembers{k} = members{k}(keep);

                if isempty(xData{k})
                    xData{k} = NaN;
                    yData{k} = NaN;
                end
            end

            [colorData,colormap,limits] = obj.plotColors( ...
                plottedMembers,settings.ColorMode,settings.YVariable);

            % Resolve internal property names into text intended for display.
            xLabel = oops.model.ObjectMeasurements.label(settings.XVariable,obj.Project);
            yLabel = oops.model.ObjectMeasurements.label(settings.YVariable,obj.Project);

            % Describe each plotted point using its model identity and measurements.
            dataTipCells = cell(size(plottedMembers));

            for k = 1:numel(plottedMembers)
                dataTipCells{k} = obj.objectDataTipCell( ...
                    plottedMembers{k},settings.DataTipDetail, ...
                    [xLabel,yLabel],{xData{k},yData{k}});
            end

            % Translate application settings into the renderer-facing value.
            style = matlabx.ui.axes.plot.ScatterStyle( ...
                XLabel=xLabel, ...
                YLabel=yLabel, ...
                Colormap=colormap, ...
                CLim=limits, ...
                MarkerSize=settings.MarkerSize, ...
                MarkerLineWidth=settings.MarkerLineWidth, ...
                MarkerMode=settings.MarkerMode, ...
                MarkerFaceAlpha=settings.MarkerFaceAlpha, ...
                MarkerFaceColorMode=obj.plotMarkerColorMode( ...
                    settings.MarkerFaceColorMode), ...
                MarkerFaceColor=settings.MarkerFaceColor, ...
                MarkerEdgeAlpha=settings.MarkerEdgeAlpha, ...
                MarkerEdgeColorMode=obj.plotMarkerColorMode( ...
                    settings.MarkerEdgeColorMode), ...
                MarkerEdgeColor=settings.MarkerEdgeColor, ...
                HullVisible=settings.HullVisible, ...
                HullType=settings.HullType, ...
                HullLineWidth=settings.HullLineWidth, ...
                HullFaceAlpha=settings.HullFaceAlpha, ...
                HullEdgeAlpha=settings.HullEdgeAlpha, ...
                HullFaceColorMode=settings.HullFaceColorMode, ...
                HullFaceColor=settings.HullFaceColor, ...
                HullEdgeColorMode=settings.HullEdgeColorMode, ...
                HullEdgeColor=settings.HullEdgeColor);

            data = matlabx.ui.axes.plot.ScatterData( ...
                XData=xData, ...
                YData=yData, ...
                SeriesNames=displayGroupNames, ...
                CData=colorData, ...
                DataTipCells=dataTipCells);

            % Automatic hull faces and edges describe the partition itself,
            % independently of how individual points are colored.
            host = obj.ScatterRenderer.Host;

            if ~isempty(host) && isvalid(host)
                host.Axes.ColorOrder = obj.scatterGroupingColors( ...
                    settings.GroupingType,groups,labels,numel(members));
            end

            obj.ScatterRenderer.update(data,style);
        end

        function refreshSwarmPlot(obj)
        %REFRESHSWARMPLOT Normalize model scalars for the violin renderer.

            settings = obj.Settings.SwarmPlot;
            [groups,labels] = obj.plotScope( ...
                settings.GroupsIncluded,settings.LabelsIncluded);
            [members,groupNames] = obj.plotPartitions( ...
                settings.GroupingType,groups,labels);

            if isempty(members)
                members = {oops.model.Object.empty(0,1)};
                groupNames = "No data";
            end

            % Series names enter tick labels that use the TeX interpreter.
            displayGroupNames = oops.render.escapeTeX(groupNames);

            data = cell(size(members));
            plottedMembers = cell(size(members));

            % Remove missing measurements before density and summary calculations.
            for k = 1:numel(members)
                values = obj.objectValues(members{k},settings.YVariable);
                keep = isfinite(values);
                data{k} = values(keep);
                plottedMembers{k} = members{k}(keep);

                if isempty(data{k})
                    data{k} = NaN;
                end
            end

            [colorData,colormap,limits] = obj.plotColors( ...
                plottedMembers,settings.ColorMode,settings.YVariable);

            % Resolve the internal property name into text intended for display.
            yLabel = oops.model.ObjectMeasurements.label(settings.YVariable,obj.Project);

            % Describe each swarm point while leaving violin summary tips at defaults.
            dataTipCells = cell(size(plottedMembers));

            for k = 1:numel(plottedMembers)
                dataTipCells{k} = obj.objectDataTipCell( ...
                    plottedMembers{k},settings.DataTipDetail,yLabel,{data{k}});
            end

            [violinFaceMode,violinFaceColor, ...
                violinEdgeMode,violinEdgeColor] = ...
                obj.effectiveSwarmViolinColors(settings);

            % Resolve OOPS configuration into an application-independent style.
            style = matlabx.ui.axes.plot.ViolinStyle( ...
                XLabel="Group", ...
                YLabel=yLabel, ...
                Colormap=colormap, ...
                CLim=limits, ...
                MarkerSize=settings.MarkerSize, ...
                MarkerLineWidth=settings.MarkerLineWidth, ...
                MarkerFaceAlpha=settings.MarkerFaceAlpha, ...
                MarkerFaceColorMode=obj.plotMarkerColorMode( ...
                    settings.MarkerFaceColorMode), ...
                MarkerFaceColor=settings.MarkerFaceColor, ...
                MarkerEdgeAlpha=settings.MarkerEdgeAlpha, ...
                MarkerEdgeColorMode=obj.plotMarkerColorMode( ...
                    settings.MarkerEdgeColorMode), ...
                MarkerEdgeColor=settings.MarkerEdgeColor, ...
                XJitterWidth=settings.XJitterWidth, ...
                PointsVisible=settings.PointsVisible, ...
                ViolinOutlinesVisible=settings.ViolinOutlinesVisible, ...
                ViolinLineWidth=settings.ViolinLineWidth, ...
                ViolinFaceColorMode=violinFaceMode, ...
                ViolinFaceColor=violinFaceColor, ...
                ViolinFaceAlpha=settings.ViolinFaceAlpha, ...
                ViolinEdgeColorMode=violinEdgeMode, ...
                ViolinEdgeColor=violinEdgeColor, ...
                ViolinEdgeAlpha=settings.ViolinEdgeAlpha, ...
                ErrorBarsVisible=settings.ErrorBarsVisible, ...
                CentralStatistic=settings.CentralStatistic, ...
                ErrorStatistic=settings.ErrorStatistic, ...
                ErrorBarsColorMode=settings.ErrorBarsColorMode, ...
                ErrorBarsColor=settings.ErrorBarsColor, ...
                ErrorBarsLineWidth=settings.ErrorBarsLineWidth, ...
                CentralStatLineWidth=settings.CentralStatLineWidth);

            plotData = matlabx.ui.axes.plot.ViolinData( ...
                Values=data, ...
                SeriesNames=displayGroupNames, ...
                CData=colorData, ...
                DataTipCells=dataTipCells);

            % MATLABX resolves automatic violin and summary colors from the host
            % axes color order. Supply colors for the partitioning variable here,
            % independently of the CData palette used to color individual points.
            host = obj.SwarmRenderer.Host;

            if ~isempty(host) && isvalid(host)
                host.Axes.ColorOrder = obj.swarmGroupingColors( ...
                    settings.GroupingType,settings.ColorMode, ...
                    groups,labels,numel(members));
            end

            obj.SwarmRenderer.SummaryGroupNames = groupNames;
            obj.SwarmRenderer.update(plotData,style);
        end

        function colors = scatterGroupingColors(~,grouping,groups,labels,count)
        %SCATTERGROUPINGCOLORS Return one semantic color per hull partition.

            if grouping == "Group" && ~isempty(groups)
                colors = reshape([groups.Color],3,[])';
            elseif grouping == "Label" && ~isempty(labels)
                colors = reshape([labels.Color],3,[])';
            else
                colors = zeros(0,3);
            end

            if isempty(colors)
                colors = get(groot,'defaultAxesColorOrder');
            end

            indices = mod(0:max(1,count)-1,size(colors,1))+1;
            colors = colors(indices,:);
        end

        function refreshSwarmAfterAxesColorChange(obj,previousAxesColor)
        %REFRESHSWARMAFTERAXESCOLORCHANGE Redraw only when the violin fill changes.
            settings = obj.Settings.SwarmPlot;
            [~,previousFace] = obj.effectiveSwarmViolinColors(settings,previousAxesColor);
            [~,currentFace] = obj.effectiveSwarmViolinColors(settings);
            if ~isequal(previousFace,currentFace)
                obj.refreshSwarmPlot();
            end
        end

        function [faceMode,faceColor,edgeMode,edgeColor] = ...
                effectiveSwarmViolinColors(obj,settings,axesColor)
        %EFFECTIVESWARMVIOLINCOLORS Resolve auto colors for crossed categories.

            faceMode = settings.ViolinFaceColorMode;
            faceColor = settings.ViolinFaceColor;
            edgeMode = settings.ViolinEdgeColorMode;
            edgeColor = settings.ViolinEdgeColor;

            % A violin grouped by one categorical domain cannot represent the
            % other domain with one semantic series color. Keep such violins
            % neutral while allowing their individual points to carry color.
            crossedCategories = ...
                (settings.GroupingType == "Group" && settings.ColorMode == "Label") || ...
                (settings.GroupingType == "Label" && settings.ColorMode == "Group");

            if ~crossedCategories
                return;
            end

            if faceMode == "auto"
                faceMode = "Custom";
                faceColor = [1 1 1];
                if nargin < 3
                    axesColor = obj.Settings.SwarmPlotAxes.AxesColor;
                end
                if isnumeric(axesColor) && ~isempty(axesColor)
                    faceColor = reshape(axesColor,1,3);
                end
            end

            if edgeMode == "auto"
                edgeMode = "Custom";
                edgeColor = [0 0 0];
            end
        end

        function colors = swarmGroupingColors(~,grouping,colorMode,groups,labels,count)
        %SWARMGROUPINGCOLORS Return one automatic color per violin partition.

            if isempty(groups)
                groupColors = zeros(0,3);
            else
                groupColors = reshape([groups.Color],3,[])';
            end

            if isempty(labels)
                labelColors = zeros(0,3);
            else
                labelColors = reshape([labels.Color],3,[])';
            end

            if grouping == "Group"
                colors = groupColors;
            elseif grouping == "Label"
                colors = labelColors;
            elseif colorMode == "Group"
                % "Both" partitions are ordered group-first, then label.
                % Repeat each group color across all of its label violins.
                colors = repelem(groupColors,numel(labels),1);
            else
                % Label and magnitude coloring retain semantic label colors
                % for the group/label partition faces. Magnitude remains a
                % point-level scalar and has no single violin-level color.
                colors = repmat(labelColors,numel(groups),1);
            end

            % Empty projects and placeholder data still require a valid color
            % order. Repeat or truncate defensively to match rendered partitions.
            if isempty(colors)
                colors = get(groot,'defaultAxesColorOrder');
            end

            indices = mod(0:max(1,count)-1,size(colors,1))+1;
            colors = colors(indices,:);
        end

        function [groups,labels] = plotScope(obj,groupsIncluded,labelsIncluded)
        %PLOTSCOPE Resolve ordered group and label collections for one plot.

            groups = obj.Project.Groups;

            switch groupsIncluded
                case "Current"
                    groups = obj.Project.ActiveGroup;
                case "Selected"
                    ids = oops.model.internal.ids(groups);
                    groups = groups(ismember(ids,obj.Project.SelectedGroupIDs));
            end

            labels = obj.Project.Labels.labels();

            switch labelsIncluded
                case "Current"
                    labels = obj.Project.Labels.active();
                case "Selected"
                    ids = oops.model.internal.ids(labels);
                    labels = labels(ismember(ids,obj.Project.Labels.SelectedLabelIDs));
            end

            groups = reshape(groups,[],1);
            labels = reshape(labels,1,[]);
        end

        function [members,names] = plotPartitions(obj,grouping,groups,labels)
        %PLOTPARTITIONS Group scoped project objects by group, label, or both.

            members = cell(0,1);
            names = strings(0,1);

            % Either dimension may intentionally resolve empty for Current or Selected.
            if isempty(groups) || isempty(labels)
                return;
            end

            labelIDs = oops.model.internal.ids(labels);

            if grouping == "Group"

                for group = groups'
                    groupMembers = obj.groupObjects(group);
                    members{end+1,1} = obj.objectsWithLabels( ...
                        groupMembers,labelIDs); %#ok<AGROW>
                    names(end+1,1) = group.Name; %#ok<AGROW>
                end

                return;
            end

            if grouping == "Label"

                scopedMembers = obj.projectObjects(groups);

                for label = labels
                    members{end+1,1} = obj.objectsWithLabel( ...
                        scopedMembers,label.ID); %#ok<AGROW>
                    names(end+1,1) = label.Name; %#ok<AGROW>
                end

                return;
            end

            % "Both" creates one violin for every group/label combination.
            for group = groups'
                groupMembers = obj.groupObjects(group);

                for label = labels
                    members{end+1,1} = obj.objectsWithLabel(groupMembers,label.ID); %#ok<AGROW>
                    names(end+1,1) = group.Name+" — "+label.Name; %#ok<AGROW>
                end

            end
        end

        function members = projectObjects(obj,groups)
        %PROJECTOBJECTS Collect objects from ordered plot-scope groups.

            members = oops.model.Object.empty(0,1);

            for group = groups'
                members = [members;obj.groupObjects(group)]; %#ok<AGROW>
            end
        end

        function members = groupObjects(~,group)
        %GROUPOBJECTS Collect all objects owned by one group in image order.

            members = oops.model.Object.empty(0,1);

            for image = group.Images'
                members = [members;image.Objects]; %#ok<AGROW>
            end
        end

        function members = objectsWithLabel(~,members,labelID)
        %OBJECTSWITHLABEL Filter an object array by its stable label ID.

            if isempty(members)
                return;
            end

            members = members([members.LabelID] == labelID);
        end

        function members = objectsWithLabels(~,members,labelIDs)
        %OBJECTSWITHLABELS Retain objects belonging to any scoped label.

            if isempty(members)
                return;
            end

            members = members(ismember([members.LabelID],labelIDs));
        end

        function values = objectValues(~,members,property)
        %OBJECTVALUES Read one stored scalar property from an object array.

            [auxiliary,channelID] = oops.model.ObjectMeasurements.isAuxiliary(property);

            if isempty(members)
                values = zeros(0,1);
            elseif auxiliary
                values = arrayfun(@(member) ...
                    member.auxiliarySignalMean(channelID),members(:));
            else
                values = arrayfun(@(member) member.(property),members(:));
            end
        end

        function template = objectDataTipCell(~,members,detail,measurementLabels,measurementValues)
        %OBJECTDATATIPCELL Build one point-aligned model metadata template.

            if isempty(members)
                template = [];
                return;
            end

            % Allocate identity values in the same order as the plotted objects.
            count = numel(members);
            groupIndices = zeros(count,1);
            imageIndices = zeros(count,1);
            objectIndices = zeros(count,1);
            groupNames = strings(count,1);
            imageNames = strings(count,1);
            objectNames = strings(count,1);
            labelNames = strings(count,1);

            for k = 1:count
                member = members(k);
                groupIndices(k) = member.GroupIdx;
                imageIndices(k) = find( ...
                    member.Parent.Parent.Images == member.Parent,1);
                objectIndices(k) = member.SelfIdx;
                groupNames(k) = member.GroupName;
                imageNames(k) = member.ImageName;
                objectNames(k) = member.Name;

                % Prefer the current registry name but retain the stable ID if unresolved.
                label = member.Label;

                if isempty(label)
                    labelNames(k) = member.LabelID;
                else
                    labelNames(k) = label.Name;
                end
            end

            % Identity rows switch between full model names and compact indices.
            labels = ["Group","Image","Object","Label",string(measurementLabels(:).')];

            if detail == "Verbose"
                values = { ...
                    categorical(oops.render.escapeTeX(groupNames)), ...
                    categorical(oops.render.escapeTeX(imageNames)), ...
                    categorical(oops.render.escapeTeX(objectNames)), ...
                    categorical(oops.render.escapeTeX(labelNames))};
                formats = repmat({""},1,4);
            else
                values = { ...
                    groupIndices, ...
                    imageIndices, ...
                    objectIndices, ...
                    categorical(oops.render.escapeTeX(labelNames))};
                formats = {"%d","%d","%d",""};
            end

            values = [values,measurementValues(:).'];

            % Measurement rows use one internal fixed-point convention.
            formats = [formats,repmat({"%.2f"},1,numel(measurementValues))];
            template = {cellstr(labels),values,formats};
        end

        function mode = plotMarkerColorMode(~,setting)
        %PLOTMARKERCOLORMODE Translate a user-facing marker mode for MATLABX.

            if setting == "Auto"
                mode = "CData";
            else
                mode = "Custom";
            end
        end

        function [data,colormap,limits] = plotColors(obj,members,mode,magnitudeProperty)
        %PLOTCOLORS Build aligned scalar color data and its lookup map.

            data = cell(size(members));

            switch mode
                case "Group"
                    count = max(1,numel(obj.Project.Groups));
                    colormap = reshape([obj.Project.Groups.Color],3,[])';

                    if isempty(colormap)
                        colormap = get(groot,'defaultAxesColorOrder');
                        colormap = colormap(1,:);
                    end

                    limits = [0.5,count+0.5];

                    for k = 1:numel(members)
                        data{k} = arrayfun(@(member) member.GroupIdx,members{k}(:));
                    end

                case "Label"
                    labels = obj.Project.Labels.labels();
                    count = max(1,numel(labels));
                    colormap = reshape([labels.Color],3,[])';

                    if isempty(colormap)
                        colormap = [0.7 0.7 0.7];
                    end

                    limits = [0.5,count+0.5];
                    ids = obj.Project.Labels.ids();

                    for k = 1:numel(members)
                        data{k} = arrayfun(@(member) find(ids == member.LabelID,1),members{k}(:));
                    end

                otherwise
                    colormap = parula(256);
                    allValues = zeros(0,1);

                    for k = 1:numel(members)
                        data{k} = obj.objectValues(members{k},magnitudeProperty);
                        allValues = [allValues;data{k}(:)]; %#ok<AGROW>
                    end

                    allValues = allValues(isfinite(allValues));

                    if isempty(allValues)
                        limits = [0 1];
                    else
                        limits = [min(allValues),max(allValues)];

                        if limits(1) == limits(2)
                            limits = limits + [-0.5 0.5];
                        end
                    end
            end

            % Filler NaNs keep empty partitions aligned with their placeholder data.
            for k = 1:numel(data)

                if isempty(data{k})
                    data{k} = NaN;
                end

            end
        end

        function refreshOrientationFields(obj,names)
        %REFRESHORIENTATIONFIELDS Draw sampled axial segments over compatible image sources.

            % Active image supplying order, azimuth, and optional object membership.
            image = obj.Project.ActiveImage;

            % Project-wide appearance and sampling preferences for this overlay.
            settings = obj.Settings.AzimuthDisplay;
            viewers = {obj.LeftViewer,obj.RightViewer};

            for k = 1:2

                % Application-owned content and its visibility tool for this panel.
                field = obj.OrientationFields{k};
                tool = obj.OrientationFieldTools{k};

                % Any active-image view with matching XY geometry can host the
                % field. Normalized calibration data describe the group response,
                % rather than the active image, and are deliberately excluded.
                viewer = viewers{k};
                available = names(k) ~= "Calibration" && ...
                    ~isempty(image) && ~isempty(image.Order) && ~isempty(image.Azimuth) && ...
                    viewer.Visible == "on" && viewer.ImageVisible == "on" && ...
                    viewer.ImageData.SizeY == image.Input.SizeY && ...
                    viewer.ImageData.SizeX == image.Input.SizeX;

                if ~available
                    field.clear();
                    tool.setAvailable(false);
                    continue;
                end

                % Preserve availability while deferring pixel traversal and
                % graphics updates until this optional overlay is enabled.
                tool.setAvailable(true);

                if ~tool.Enabled
                    continue;
                end

                % Candidate linear indices are restricted before finite checks so
                % object-only fields never scan the complete result images.
                spacing = settings.ScaleDownFactor;

                if settings.ObjectMask

                    if isempty(image.Mask)
                        indices = zeros(0,1);
                    else
                        indices = find(image.Mask);
                    end

                    if spacing > 1 && ~isempty(indices)
                        [rows,columns] = ind2sub(size(image.Mask),indices);
                        keep = mod(rows-1,spacing) == 0 & ...
                            mod(columns-1,spacing) == 0;
                        indices = indices(keep);
                    end
                else
                    rows = (1:spacing:size(image.Order,1))';
                    columns = 1:spacing:size(image.Order,2);
                    indices = reshape(rows + (columns-1)*size(image.Order,1),[],1);
                end

                % Read each candidate result once, then discard the rare invalid pair.
                angle = image.Azimuth(indices);
                magnitude = image.Order(indices);
                finite = isfinite(angle) & isfinite(magnitude);
                indices = indices(finite);
                angle = angle(finite);
                magnitude = magnitude(finite);

                % Convert only retained candidates to parent-image coordinates.
                [y,x] = ind2sub(size(image.Order),indices);

                % Direction uses the cyclic azimuth map; magnitude uses order.
                if settings.ColorMode == "Magnitude"
                    map = oops.render.colormap(obj.Settings.Colormaps,"Order");
                else
                    map = oops.render.colormap(obj.Settings.Colormaps,"Azimuth");
                end

                field.setStyle( ...
                    ColorMode=settings.ColorMode, ...
                    Colormap=map, ...
                    Color=settings.Color, ...
                    LineWidth=settings.LineWidth, ...
                    Alpha=settings.LineAlpha, ...
                    Scale=settings.LineScale);
                field.setData(x,y,angle,magnitude);
            end

        end

        function refreshViewerRegions(obj)
        %REFRESHVIEWERREGIONS Reconcile masks and batched object boundaries.
        %
        % Mask and object coordinates belong to the active input image. They
        % apply to all four frames, but not to unavailable sources or a
        % calibration stack with different spatial dimensions.

            if obj.SyncingOverlays || obj.Closing || isempty(obj.Project) || ...
                    isempty(obj.LeftViewer) || isempty(obj.RightViewer)
                return;
            end

            % Registry changes can emit activation/selection events. Suppress
            % those callbacks until both viewers reflect the model's membership.
            obj.SyncingOverlays = true;

            % Cleanup guard restoring the temporary callback/processing state.
            guard = onCleanup(@() obj.endOverlaySync());

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            % Left and right ImageAxes handles in panel order.
            viewers = {obj.LeftViewer,obj.RightViewer};

            % Boundary data are derived at most once and shared by both viewers.
            payload = [];

            % Reconcile the active image's mask and object boundaries in each viewer.
            for k = 1:2

                % ImageAxes for the current left/right panel.
                viewer = viewers{k};

                if viewer.Visible == "off"
                    continue;
                end

                % Whether this viewer displays an available, spatially compatible image.
                ready = obj.PanelContentNames(k) ~= "Calibration" && ...
                    ~isempty(image) && viewer.ImageVisible == "on";

                if ready
                    ready = viewer.ImageData.SizeY == image.Input.SizeY && ...
                        viewer.ImageData.SizeX == image.Input.SizeX;
                end

                % Committed parent-image mask supplied to the viewer's mask tool.
                mask = [];

                if ready
                    if ~isempty(image.Mask)
                        mask = image.Mask;
                    end

                end

                % ImageData replacement clears the mask. Restore it only when
                % visible; the native Mask tool requests it when later enabled.
                if viewer.MaskEnabled && ~isequal(viewer.Mask,mask)
                    viewer.Mask = mask;
                end

                % Keep the mask current independently, but defer boundary
                % extraction and hit-map construction while boundaries are hidden.
                if ~viewer.Tools.Boundaries.Enabled
                    continue;
                end

                collection = obj.ObjectBoundaryCollections{k};
                obj.configureBoundaryCollection(collection);

                if ~ready
                    collection.setData(strings(1,0),{}, ...
                        HitMap=[],Colors=zeros(0,3),Labels=strings(1,0));
                    continue;
                end

                if isempty(payload)
                    payload = obj.objectBoundaryPayload(image);
                end

                collection.setData(payload.IDs,payload.Vertices, ...
                    HitMap=payload.HitMap,Colors=payload.Colors, ...
                    Labels=payload.Labels);

            end

            % With membership synchronized, apply the independent model-owned
            % active/selected IDs. That method has its own callback guard.
            clear guard;
            obj.syncOverlayState();
        end

        function refreshOverlayAppearance(obj)
        %REFRESHOVERLAYAPPEARANCE Reconcile shared and per-object boundary styles.

            obj.refreshViewerRegions();
        end

        function configureBoundaryCollection(obj,collection)
        %CONFIGUREBOUNDARYCOLLECTION Apply shared geometry and state appearance.

            settings = obj.Settings.ObjectSelection;
            if settings.BoxType == "Box"
                collection.DisplayGeometry = "boundingbox";
            else
                collection.DisplayGeometry = "boundary";
            end
            collection.UsePerBoundaryColors = settings.ColorMode == "Label";
            collection.EdgeColor = settings.Color;
            collection.LineWidth = settings.LineWidth;
            collection.SelectionLineWidth = settings.SelectedLineWidth;
            collection.ActiveLineWidth = settings.ActiveLineWidth;
            collection.HoverLineWidth = settings.HoverLineWidth;
            collection.ShowActiveEdgeWhenSelected = ...
                settings.ShowActiveWhenSelected;

            collection.SelectionEdgeColor = [];
            if settings.SelectedColorMode == "Custom"
                collection.SelectionEdgeColor = settings.SelectedColor;
            end

            collection.ActiveEdgeColor = [];
            if settings.ActiveColorMode == "Custom"
                collection.ActiveEdgeColor = settings.ActiveColor;
            end

            collection.HoverEdgeColor = [];
            if settings.HoverColorMode == "Custom"
                collection.HoverEdgeColor = settings.HoverColor;
            end
        end

        function payload = objectBoundaryPayload(obj,image)
        %OBJECTBOUNDARYPAYLOAD Build one collection update from model objects.

            regions = image.Objects;
            count = numel(regions);
            payload.IDs = reshape(oops.model.internal.ids(regions),1,[]);
            payload.Vertices = cell(1,count);
            payload.Colors = repmat(obj.Settings.ObjectSelection.Color,count,1);
            payload.Labels = strings(1,count);
            payload.HitMap = zeros(image.Input.SizeY,image.Input.SizeX,'uint32');

            for index = 1:count
                region = regions(index);
                payload.Vertices{index} = region.getBoundaryVertices();
                payload.Labels(index) = region.Name;
                payload.HitMap(region.PixelIdxList) = uint32(index);

                if obj.Settings.ObjectSelection.ColorMode == "Label"
                    label = region.Label;
                    if ~isempty(label)
                        payload.Colors(index,:) = label.Color;
                    end
                end
            end
        end

        function onBoundaryCollectionVisibilityChanged(obj,collection)
        %ONBOUNDARYCOLLECTIONVISIBILITYCHANGED Populate a newly shown collection.

            if collection.Visible == "on" && ~obj.SyncingOverlays && ~obj.Closing
                obj.refreshViewerRegions();
            end
        end

        function syncOverlayState(obj)
        %SYNCOVERLAYSTATE Apply model bookmarks and checks to both viewer registries.

            if obj.SyncingOverlays || obj.Closing
                return;
            end

            obj.SyncingOverlays = true;

            % Cleanup guard restoring the temporary callback/processing state.
            guard = onCleanup(@() obj.endOverlaySync());

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            % Copy model active/selected IDs into each viewer's boundary set.
            for viewer = {obj.LeftViewer,obj.RightViewer}

                % Left and right viewer handles whose overlay navigation is synchronized.
                axes = viewer{1};

                if ~axes.Tools.Boundaries.Enabled
                    continue;
                end

                % Selected model IDs restricted to boundaries available in this viewer.
                ids = strings(0,1);

                % Model active-object ID restricted to overlays available in this viewer.
                active = "";

                if ~isempty(image)

                    % Model object IDs currently represented in this viewer.
                    available = axes.Overlays.ids(Type="Boundary");
                    ids = image.SelectedObjectIDs(ismember(image.SelectedObjectIDs,available));

                    if ismember(image.ActiveObjectID,available)
                        active = image.ActiveObjectID;
                    end

                end

                % Model active-object ID, cleared when this viewer has no matching boundary.
                current = axes.Overlays.getSelectedIDs(Type="Boundary");
                % The manager's selection setter repaints even unchanged sets.
                if ~isequal(current(:),ids(:))
                    axes.Overlays.setSelected(ids,Type="Boundary");
                end

                currentActive = axes.Overlays.getActiveID(Type="Boundary");
                if currentActive ~= active
                    if strlength(active) > 0
                        axes.Overlays.setActive(active);
                    elseif strlength(currentActive) > 0
                        axes.Overlays.clearActive();
                    end
                end
            end

        end

        function endOverlaySync(obj)
        %ENDOVERLAYSYNC Release callback suppression after programmatic overlay updates.

            obj.SyncingOverlays = false;
        end

        function onObjectBoundaryActivated(obj,data)
        %ONOBJECTBOUNDARYACTIVATED Store activation independently of batch selection.

            if obj.SyncingOverlays || obj.Processing || obj.Closing
                return;
            end

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            if isempty(image)
                return;
            end

            image.setActiveObject(data.ID);
        end

        function onObjectBoundarySelectionChanged(obj,data)
        %ONOBJECTBOUNDARYSELECTIONCHANGED Store selection and update tree checks.

            if obj.SyncingOverlays || obj.Processing || obj.Closing
                return;
            end

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            if isempty(image)
                return;
            end

            image.setSelectedObjects(data.IDs);
        end

        function onObjectBoundariesDeleteRequested(obj,data)
        %ONOBJECTBOUNDARIESDELETEREQUESTED Commit one batch before changing overlays.

            if obj.SyncingOverlays || obj.Processing || obj.Closing
                return;
            end

            obj.deleteObjects(data.IDs);
        end

        function deleteObjects(obj,ids)
        %DELETEOBJECTS Remove one batch and reconcile UI once without rescaling images.
        % The tool leaves its overlays and navigation intact until this completes.

            % Active image supplying data and object membership for this operation.
            image = obj.Project.ActiveImage;

            if isempty(image) || isempty(ids)
                return;
            end

            % Processing-guard state saved for restoration after this operation.
            previous = obj.Processing;
            obj.Processing = true;

            % Cleanup guard restoring the temporary callback/processing state.
            guard = onCleanup(@() obj.restoreProcessing(previous));
            image.removeObjects(ids);
            % Suppress navigation events while choosing a surviving active object.
            obj.reconcileActive();

            % Left and right panel source names in viewer order.
            names = [obj.Settings.View.LeftSource,obj.Settings.View.RightSource];
            obj.ViewerKeys(names == "Mask") = "";
            clear guard;

            if ~previous
                obj.refreshNavigation();
                obj.refreshViewers(false,false);
            end

        end

        function resizeViewers(obj)
        %RESIZEVIEWERS Keep both panel interiors square plus the ImageAxes title chrome.
        % Outer-panel chrome is accounted for separately from ImageAxes chrome.

            if obj.Resizing || obj.Closing || isempty(obj.ViewerPanels)
                return;
            end

            obj.Resizing = true;

            % Cleanup guard releasing the temporary refresh/processing state.
            cleaner = onCleanup(@() obj.endResize());
            % Web UI child positions can lag behind the figure size or come
            % from different layout passes. Derive the two equal allocations
            % from the current figure and the fixed settings-column contract.

            padding = obj.Grid.Padding;
            available = max(2,obj.Fig.InnerPosition(3)-obj.LeftPaneWidth- ...
                sum(padding([1 3]))-obj.Grid.ColumnSpacing-obj.CenterPane.ColumnSpacing);
            maxHeight = max(2,obj.Fig.InnerPosition(4)-sum(padding([2 4]))- ...
                obj.FooterHeight-obj.Grid.RowSpacing-60-obj.CenterPane.RowSpacing);
            viewerChrome = obj.UICal.uipanelTopChromeHeightPx(12);
            panel = obj.ViewerPanels(1);
            chrome = viewerChrome+obj.UICal.uipanelTopChromeHeightPx( ...
                panel.FontSize,FontUnits=panel.FontUnits);

            if obj.Settings.View.RightSource == "Objects"
                % Two square crop interiors plus their two sets of chrome
                % occupy the same height as the left panel or plot stack.
                available = max(2,available-obj.Grid.ColumnSpacing);
                navigation = obj.ObjectNavigationGrid;
                paddingWidth = sum(navigation.Padding([1 3]));
                sizePx = max(1,round(chrome-paddingWidth));
                if sizePx ~= obj.ObjectNavigationButtonSize
                    obj.ObjectNavigationButtonSize = sizePx;
                    navigation.ColumnWidth = {sizePx};
                    navigation.RowHeight = [{sizePx,sizePx,1}, ...
                        repmat({sizePx},1,numel(obj.ObjectLabelButtons)),{1,sizePx,'1x'}];
                end
                obj.RightPaneWidth = sizePx + paddingWidth;
                available = max(obj.RightPaneWidth+2,available);
                centerWidth = available-obj.RightPaneWidth;
                height = min((centerWidth+3*chrome)/2,maxHeight);
                rightWidth = min(centerWidth-1,max(1,height-2*chrome));
                obj.CenterPane.ColumnWidth = {'1x',rightWidth};
                obj.ObjectViewerGrid.ColumnWidth = {'1x','1x'};
                obj.ObjectViewerGrid.RowHeight = {'1x','1x'};
                obj.RightPane.RowHeight = {'1x',0};
            else
                obj.RightPaneWidth = 0;
                height = min(available/2+chrome,maxHeight);
                obj.CenterPane.ColumnWidth = {'1x','1x'};
                obj.RightPane.RowHeight = {0,'1x'};
            end
            obj.RightPane.ColumnWidth = {obj.RightPaneWidth};
            obj.CenterPane.RowHeight = {height,'1x'};
            drawnow;
        end

        function appendLog(obj,lines)
        %APPENDLOG Keep the latest UI lines; the logger/file retains the full session.

            if obj.Closing || isempty(obj.LogTextArea) || ~isvalid(obj.LogTextArea)
                return;
            end

            % Existing textarea lines followed by the newly delivered logger lines.
            values = [string(obj.LogTextArea.Value(:));string(lines(:))];
            obj.LogTextArea.Value = cellstr(values(max(1,end-999):end));
            scroll(obj.LogTextArea,'bottom');
        end

        function buildColormapControls(obj)
        %BUILDCOLORMAPCONTROLS Use one domain selector, preview, and registry category tree.

            % Accordion item grid that owns the controls being created or updated.
            pane = obj.SettingsAccordion.getItem("Image Display").Pane;
            set(pane,'ColumnWidth',{'1x',obj.AccordionControlWidth},'RowHeight',{24,24,24,24,200}, ...
                'Padding',5,'RowSpacing',5,'ColumnSpacing',5);
            obj.ColormapTypeLabel = uilabel(pane,'Text','Type','FontColor',[.85 .85 .85]);
            obj.ColormapTypeLabel.Layout.Row = 1;
            obj.ColormapTypeLabel.Layout.Column = 1;
            obj.ColormapDomain = uidropdown(pane, ...
                'Items',{'Intensity','Order','Azimuth','Mask'}, ...
                'ItemsData',{'Intensity','Order','Azimuth','Mask'}, ...
                'Value','Intensity','BackgroundColor',[.3 .3 .3],'FontColor',[.9 .9 .9], ...
                'ValueChangedFcn',@(~,~) obj.runCallback(@() obj.refreshColormapControls()));
            obj.ColormapDomain.Layout.Row = 1;
            obj.ColormapDomain.Layout.Column = 2;
            obj.ColormapModeLabel = uilabel(pane,'Text','Mode','FontColor',[.85 .85 .85]);
            obj.ColormapModeLabel.Layout.Row = 2;
            obj.ColormapModeLabel.Layout.Column = 1;
            obj.ColormapMode = uidropdown(pane,'Items',{'Colors','LUTs'}, ...
                'ItemsData',{'colors','luts'},'BackgroundColor',[.3 .3 .3], ...
                'FontColor',[.9 .9 .9], ...
                'ValueChangedFcn',@(~,~) obj.runCallback(@() obj.onColorModeChosen()));
            obj.ColormapMode.Layout.Row = 2;
            obj.ColormapMode.Layout.Column = 2;
            obj.ColormapChannelLabel = uilabel(pane,'Text','Channel','FontColor',[.85 .85 .85]);
            obj.ColormapChannelLabel.Layout.Row = 3;
            obj.ColormapChannelLabel.Layout.Column = 1;
            obj.ColormapChannel = uidropdown(pane,'Items',{'No channels'}, ...
                'ItemsData',{''},'BackgroundColor',[.3 .3 .3], ...
                'FontColor',[.9 .9 .9], ...
                'ValueChangedFcn',@(~,~) obj.runCallback(@() obj.refreshColormapControls()));
            obj.ColormapChannel.Layout.Row = 3;
            obj.ColormapChannel.Layout.Column = 2;
            obj.ColormapAppearanceLabel = uilabel(pane,'Text','Color','FontColor',[.85 .85 .85]);
            obj.ColormapAppearanceLabel.Layout.Row = 4;
            obj.ColormapAppearanceLabel.Layout.Column = 1;
            obj.ColormapColor = uidropdown(pane, ...
                'Items',matlabx.ui.axes.ImageAxes.getColorNames(), ...
                'BackgroundColor',[.3 .3 .3],'FontColor',[.9 .9 .9], ...
                'ValueChangedFcn',@(~,~) obj.runCallback(@() obj.onDisplayColorChosen()));
            obj.ColormapColor.Layout.Row = 4;
            obj.ColormapColor.Layout.Column = 2;
            obj.ColormapPreview = uiimage(pane,'ScaleMethod','stretch');
            obj.ColormapPreview.Layout.Row = 4;
            obj.ColormapPreview.Layout.Column = 2;
            obj.ColormapTree = uitree(pane,'BackgroundColor',obj.Settings.GUIStyle.TreeBackgroundColor, ...
                'FontColor',obj.Settings.GUIStyle.TreeFontColor, ...
                'SelectionChangedFcn',@(src,~) obj.runCallback(@() obj.onColormapChosen(src)));
            obj.ColormapTree.Layout.Row = 5;
            obj.ColormapTree.Layout.Column = [1 2];

            % Registered colormap categories to create as tree branches.
            categories = matlabx.colors.maps.Registry.categories();

            % Create a tree branch for each registered map category.
            for k = 1:numel(categories)

                % Category represented by the current parent tree node.
                category = categories(k);

                % Tree node being created, inspected, or activated.
                node = uitreenode(obj.ColormapTree,'Text',char(category));

                % Registered map names within the current category.
                names = matlabx.colors.maps.Registry.names(category);

                % Create a selectable leaf for each map within that category.
                for j = 1:numel(names)
                    uitreenode(node,'Text',char(names(j)), ...
                        'NodeData',struct('Category',category,'Name',names(j)));
                end

            end

            obj.refreshColormapControls();
        end

        function refreshColormapControls(obj)
        %REFRESHCOLORMAPCONTROLS Restore the chosen domain's map and rendered preview.

            if isempty(obj.ColormapTree)
                return;
            end

            % Internal settings key for the selected user-facing display domain.
            domain = string(obj.ColormapDomain.Value);

            channelDomain = domain == "Intensity";
            obj.ColormapChannel.Visible = matlab.lang.OnOffSwitchState(channelDomain);
            obj.ColormapChannelLabel.Visible = matlab.lang.OnOffSwitchState(channelDomain);
            definitions = obj.displayChannels(domain);

            if channelDomain
                previousChannel = string(obj.ColormapChannel.Value);
                if isempty(definitions)
                    obj.ColormapChannel.Items = {'No channels'};
                    obj.ColormapChannel.ItemsData = {''};
                    obj.ColormapChannel.Value = '';
                    obj.ColormapChannel.Enable = 'off';
                else
                    ids = string({definitions.ID});
                    obj.ColormapChannel.Items = cellstr(string({definitions.Name}));
                    obj.ColormapChannel.ItemsData = cellstr(ids);
                    obj.ColormapChannel.Enable = 'on';
                    if ismember(previousChannel,ids)
                        obj.ColormapChannel.Value = char(previousChannel);
                    else
                        obj.ColormapChannel.Value = char(ids(1));
                    end
                end
            else
                obj.ColormapChannel.Enable = 'off';
            end

            modeProperty = domain + "ColorMode";
            obj.ColormapMode.Value = char(obj.Settings.Display.(modeProperty));

            % Project-wide map/category assignments for all display domains.
            maps = obj.Settings.Colormaps;
            [mapName,mapCategory,colorName] = obj.displayAppearance(domain,definitions);
            obj.ColormapColor.Value = char(colorName);
            colorsMode = string(obj.ColormapMode.Value) == "colors";
            if colorsMode
                obj.ColormapAppearanceLabel.Text = 'Color';
            else
                obj.ColormapAppearanceLabel.Text = 'LUT';
            end
            obj.ColormapColor.Visible = matlab.lang.OnOffSwitchState(colorsMode);
            obj.ColormapTree.Visible = matlab.lang.OnOffSwitchState(~colorsMode);
            obj.ColormapPreview.Visible = matlab.lang.OnOffSwitchState(~colorsMode);
            pane = obj.SettingsAccordion.getItem("Image Display").Pane;
            pane.RowHeight = {24,24,24*double(channelDomain),24,200*double(~colorsMode)};

            % All category/map nodes inspected to restore the assigned map highlight.
            nodes = findall(obj.ColormapTree,'Type','uitreenode');
            obj.ColormapTree.SelectedNodes = [];

            % Find the map leaf corresponding to the selected display domain's assignment.
            for k = 1:numel(nodes)

                % Node/source metadata read for the current UI update.
                data = nodes(k).NodeData;

                if isstruct(data) && data.Name == mapName && data.Category == mapCategory
                    obj.ColormapTree.SelectedNodes = nodes(k);
                    expand(nodes(k).Parent);
                    break;
                end

            end

            % Selected lookup table rendered as the preview image.
            map = matlabx.colors.maps.Registry.map(mapName,mapCategory);
            if domain == "Azimuth"
                map = oops.render.colormap(maps,"Azimuth");
            end
            obj.ColormapPreview.ImageSource = permute(repmat(map,1,1,16),[3 1 2]);
        end

        function onColormapChosen(obj,tree)
        %ONCOLORMAPCHOSEN Apply a leaf to the selected domain, independently of other maps.

            % Tree node being created, inspected, or activated.
            node = tree.SelectedNodes;

            if isempty(node) || ~isstruct(node(1).NodeData)
                return;
            end

            % Chosen leaf's registry category and map name.
            data = node(1).NodeData;

            % Display/settings domain selected by the current control.
            domain = string(obj.ColormapDomain.Value);

            % Project colormap settings receiving the selected domain's assignment.
            maps = obj.Settings.Colormaps;
            % Temporarily suspend view updates between category/name changes so
            % a name never resolves against the wrong category during a switch.
            obj.Processing = true;

            % Cleanup guard releasing the temporary refresh/processing state.
            cleaner = onCleanup(@() obj.endProcessing());
            definitions = obj.displayChannels(domain);
            if domain == "Intensity"
                definitions = obj.selectedDisplayChannels(definitions);
                for definition = reshape(definitions,1,[])
                    definition.setColormap(data.Name,data.Category);
                end
            else
                maps.setMap(domain,data.Name,data.Category);
            end
            obj.Processing = false;
            obj.refreshColormapControls();
            obj.refreshViewers(true);
        end

        function onColorModeChosen(obj)
        %ONCOLORMODECHOSEN Store the selected viewer/domain coloring policy.

            domain = string(obj.ColormapDomain.Value);
            previous = obj.Processing;
            obj.Processing = true;
            guard = onCleanup(@() obj.restoreProcessing(previous));
            obj.Settings.Display.(domain+"ColorMode") = string(obj.ColormapMode.Value);
            clear guard;
            obj.refreshColormapControls();
            if ~previous, obj.refreshViewers(true); end
        end

        function onDisplayColorChosen(obj)
        %ONDISPLAYCOLORCHOSEN Apply a canonical color to a domain or channels.

            domain = string(obj.ColormapDomain.Value);
            color = string(obj.ColormapColor.Value);
            previous = obj.Processing;
            obj.Processing = true;
            guard = onCleanup(@() obj.restoreProcessing(previous));
            if domain == "Intensity"
                definitions = obj.selectedDisplayChannels(obj.displayChannels(domain));
                [~,rgb] = matlabx.image.normalizeComponentColor(color);
                for definition = reshape(definitions,1,[])
                    definition.setColor(rgb);
                end
            else
                obj.Settings.Colormaps.(domain+"Color") = color;
            end
            clear guard;
            obj.refreshColormapControls();
            if ~previous, obj.refreshViewers(true); end
        end

        function definitions = displayChannels(obj,domain)
        %DISPLAYCHANNELS Return definitions participating in one channel domain.

            definitions = oops.model.ChannelDefinition.empty(0,1);
            if isempty(obj.Project), return; end
            definitions = obj.Project.Channels.Channels;
            if domain == "Intensity"
                definitions = definitions([definitions.IsPrimary] | [definitions.IsAuxiliary]);
            else
                definitions = oops.model.ChannelDefinition.empty(0,1);
            end
        end

        function definitions = selectedDisplayChannels(obj,definitions)
        %SELECTEDDISPLAYCHANNELS Resolve the one explicitly selected channel.

            id = string(obj.ColormapChannel.Value);
            definitions = definitions(string({definitions.ID}) == id);
        end

        function [name,category,color] = displayAppearance(obj,domain,definitions)
        %DISPLAYAPPEARANCE Resolve the selected channel/domain appearance.

            if domain == "Intensity"
                selected = obj.selectedDisplayChannels(definitions);
                if isempty(selected)
                    name = "gray"; category = "MATLAB"; color = "gray";
                    return;
                end
                name = selected(1).Colormap;
                category = selected(1).ColormapCategory;
                color = oops.render.canonicalComponentColor(selected(1).Color);
            else
                name = obj.Settings.Colormaps.(domain);
                category = obj.Settings.Colormaps.(domain+"Category");
                color = obj.Settings.Colormaps.(domain+"Color");
            end
        end

        function menu = navigationMenu(obj,title,id)
        %NAVIGATIONMENU Bind node-specific actions to IDs, never the current highlight.

            % Context menu bound to this tree/node identity.
            menu = uicontextmenu(obj.Fig);
            menu.UserData = id;

            if title == "Groups"
                uimenu(menu,'Text','New group...','MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.promptGroup()));
                uimenu(menu,Text="Palette...",MenuSelectedFcn=@(~,~) obj.runCallback(@() obj.chooseCollectionPalette("Group")));

                if id ~= ""
                    uimenu(menu,'Text','Edit group...', ...
                        'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.promptGroup(string(menu.UserData))));

                    % Occasional calibration actions grouped away from routine navigation.
                    calibration = uimenu(menu,'Text','Calibration');
                    uimenu(calibration,'Text','View assignment...', ...
                        'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.showCalibrationAssignment(string(menu.UserData))));
                    uimenu(calibration,'Text','Assign imported calibrations...', ...
                        'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.chooseRegisteredCalibrations(string(menu.UserData))));
                    uimenu(calibration,'Text','Import and assign...', ...
                        'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.chooseCalibrationFiles(string(menu.UserData))));
                    uimenu(calibration,'Text','Clear assignment','Separator','on', ...
                        'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.applyCalibrationAssignment(string(menu.UserData),strings(0,1))));
                end

                % Domain label used for node-specific and batch deletion actions.
                singular = "group";
            elseif title == "Images"
                singular = "image";

                if id ~= ""
                    uimenu(menu,'Text','Info...', ...
                        'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.showImageInfo(string(menu.UserData))));
                end
            else
                singular = "object";
            end

            % Batch-selection commands operate on the collection represented by this tree.
            uimenu(menu,'Text','Select all','Separator','on', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.changeTreeSelection(title,"All")));
            uimenu(menu,'Text','Clear selection', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.changeTreeSelection(title,"Clear")));
            uimenu(menu,'Text','Invert selection', ...
                'MenuSelectedFcn',@(~,~) obj.runCallback(@() obj.changeTreeSelection(title,"Invert")));

            if id ~= ""
                uimenu(menu,'Text',char("Delete "+singular),'MenuSelectedFcn', ...
                    @(~,~) obj.runCallback(@() obj.deleteNavigation(title,string(menu.UserData))));
            end

            uimenu(menu,'Text',char("Delete selected "+lower(title)),'MenuSelectedFcn', ...
                @(~,~) obj.runCallback(@() obj.deleteNavigation(title,"")));
        end

        function showImageInfo(obj,id)
        %SHOWIMAGEINFO Display compact model metadata for one context-clicked image.

            group = obj.Project.ActiveGroup;

            if isempty(group)
                error('oops:app:UnknownImage','No active group contains this image.');
            end

            image = oops.model.internal.resolve(group.Images,id);

            if isempty(image)
                error('oops:app:UnknownImage','The selected image no longer exists.');
            end

            if ~isempty(obj.ImageInfoWindow) && isvalid(obj.ImageInfoWindow)
                delete(obj.ImageInfoWindow);
            end

            lines = cellstr(matlabx.struct.prettyPrint( ...
                image.infoStruct(),StringArrayStyle="lines"));
            obj.ImageInfoWindow = matlabx.app.TextWindow( ...
                'Owner',obj.Fig,'Title',char(image.Name + " Info"), ...
                'Text',lines, ...
                'WordWrap','off', ...
                'Position',[0 0 700 700], ...
                'ClosedFcn',@(~,~) obj.clearImageInfoWindow());
        end

        function clearImageInfoWindow(obj)
        %CLEARIMAGEINFOWINDOW Release the controller reference after manual closure.

            obj.ImageInfoWindow = [];
        end

        function showRuntimeStatus(obj)
        %SHOWRUNTIMESTATUS Display disposable caches and resident analysis arrays.

            if isempty(obj.Project)
                return;
            end

            if ~isempty(obj.RuntimeStatusWindow) && isvalid(obj.RuntimeStatusWindow)
                delete(obj.RuntimeStatusWindow);
            end

            % The headless report remains programmatically accessible; this
            % controller only converts its tables into stable plain text.
            status = oops.runtime.cacheStatus(obj.Project);
            lines = runtimeStatusLines(status);

            obj.RuntimeStatusWindow = matlabx.app.TextWindow( ...
                'Owner',obj.Fig,'Title','OOPS Runtime Status', ...
                'Text',cellstr(lines), ...
                'WordWrap','off', ...
                'Position',[0 0 1100 700], ...
                'ClosedFcn',@(~,~) obj.clearRuntimeStatusWindow());
        end

        function clearRuntimeStatusWindow(obj)
        %CLEARRUNTIMESTATUSWINDOW Release the closed diagnostic window handle.

            obj.RuntimeStatusWindow = [];
        end

        function changeTreeSelection(obj,title,operation)
        %CHANGETREESELECTION Apply a bulk checkbox operation to one navigation domain.

            switch title
                case "Groups"
                    children = obj.Project.Groups;
                    selected = obj.Project.SelectedGroupIDs;
                    setter = @(ids) obj.Project.setSelectedGroups(ids);
                case "Images"
                    group = obj.Project.ActiveGroup;

                    if isempty(group)
                        return;
                    end

                    children = group.Images;
                    selected = group.SelectedImageIDs;
                    setter = @(ids) group.setSelectedImages(ids);
                otherwise
                    image = obj.Project.ActiveImage;

                    if isempty(image)
                        return;
                    end

                    children = image.Objects;
                    selected = image.SelectedObjectIDs;
                    setter = @(ids) image.setSelectedObjects(ids);
            end

            % Complete collection of IDs represented by the chosen tree.
            ids = oops.model.internal.ids(children);

            switch operation
                case "All"
                    next = ids;
                case "Clear"
                    next = strings(0,1);
                case "Invert"
                    next = ids(~ismember(ids,selected));
            end

            setter(next);
        end

        function deleteNavigation(obj,title,id)
        %DELETENAVIGATION Delete checked IDs or the context-clicked group, image, or object.

            % Project whose hierarchy supplies the navigation/operation targets.
            p = obj.Project;

            if title == "Objects"

                % Active image supplying data and object membership for this operation.
                image = p.ActiveImage;

                if isempty(image)
                    return;
                end

                % Model IDs represented by the current operation or navigation control.
                ids = id;

                if id == ""
                    ids = image.SelectedObjectIDs;
                end

                obj.deleteObjects(ids);
                return;
            end

            obj.Processing = true;

            % Cleanup guard restoring the temporary callback/processing state.
            guard = onCleanup(@() obj.endProcessing());

            if title == "Groups"
                ids = id;

                if id == ""
                    ids = p.SelectedGroupIDs;
                end

                % Remove each target group and its explicitly owned image models.
                for k = 1:numel(ids)

                    % Active/target group supplying its owned images and bookmarks.
                    group = oops.model.internal.resolve(p.Groups,ids(k));

                    if isempty(group)
                        continue;
                    end

                    % Images owned by the group being removed, retained for explicit destruction.
                    images = group.Images;
                    p.removeGroup(group);
                    delete(images);
                    delete(group);
                end

            else
                group = p.ActiveGroup;

                if isempty(group)
                    return;
                end

                ids = id;

                if id == ""
                    ids = group.SelectedImageIDs;
                end

                images = oops.model.Image.empty(0,1);

                for k = 1:numel(ids)
                    image = oops.model.internal.resolve(group.Images,ids(k));
                    if isempty(image)
                        continue;
                    end

                    images(end+1,1) = image; %#ok<AGROW>
                end

                if ~isempty(images)
                    group.removeImages(images);
                    delete(images);
                end

            end

            obj.reconcileActive();
        end

        function chooseAuxiliaryChannels(obj)
        %CHOOSEAUXILIARYCHANNELS Stage batch file pairing and semantic mappings.

            group = obj.Project.ActiveGroup;

            if isempty(group)
                uialert(obj.Fig,'Select a group containing target images first.', ...
                    'Import auxiliary channels','Icon','info');
                return;
            end

            % Checked images are batch targets; the active image is the fallback.
            ids = group.SelectedImageIDs;

            if isempty(ids) && ~isempty(group.ActiveImage)
                ids = group.ActiveImage.ID;
            end

            images = oops.model.Image.empty(0,1);

            for id = reshape(ids,1,[])
                image = oops.model.internal.resolve(group.Images,id);

                if ~isempty(image)
                    images(end+1,1) = image; %#ok<AGROW>
                end
            end

            if isempty(images)
                uialert(obj.Fig,'Check one or more images, or activate one image.', ...
                    'Import auxiliary channels','Icon','info');
                return;
            end

            [files,folder] = matlabx.image.io.uigetimagefile([], ...
                sprintf('Select %d auxiliary image file(s)',numel(images)), ...
                char(obj.Settings.IO.DefaultFolder),MultiSelect='on');
            obj.focusWindow();
            cleanupFocus = onCleanup(@() obj.focusWindow()); %#ok<NASGU>

            if isequal(files,0)
                return;
            end

            files = fullfile(string(folder),string(files));
            files = files(:);

            if numel(files) ~= numel(images)
                uialert(obj.Fig, ...
                    sprintf('Select exactly %d file(s), one for each target image.',numel(images)), ...
                    'File count mismatch','Icon','warning');
                return;
            end

            obj.Settings.IO.DefaultFolder = string(folder);
            plan = oops.app.auxiliaryChannelImportDialog( ...
                obj.Fig,images,files,obj.Project.Channels,obj.Settings.GUIStyle);

            if isempty(plan)
                return;
            end

            obj.commitAuxiliaryChannelImport(plan);
        end

        function commitAuxiliaryChannelImport(obj,plan)
        %COMMITAUXILIARYCHANNELIMPORT Apply a validated dialog plan to the model.

            previous = obj.Processing;
            obj.Processing = true;
            guard = onCleanup(@() obj.restoreProcessing(previous));
            importedImageIDs = strings(numel(plan),1);

            for k = 1:numel(plan)
                definition = obj.Project.Channels.findOrAdd( ...
                    plan(k).ChannelName,plan(k).ChannelColor);
                plan(k).Image.addAuxiliaryChannel( ...
                    definition.ID,plan(k).Input,plan(k).ComponentIndex);
                importedImageIDs(k) = plan(k).Image.ID;
            end

            for imageID = reshape(unique(importedImageIDs,'stable'),1,[])
                index = find(importedImageIDs == imageID,1);
                oops.analysis.Analyzer.measureAuxiliaryObjects(plan(index).Image);
            end

            % Show the first imported image and its stable registry-ordered stack.
            obj.Project.setActiveImage(plan(1).Image);
            obj.Settings.View.LeftSource = "AverageIntensity";
            obj.Settings.View.RightSource = "Channels";
            clear guard;
            % Channel-registration events occur before each definition is
            % marked auxiliary, while assignment events are intentionally
            % suppressed during this batch. Reconcile the dynamic rows once
            % from the completed registry instead of relying on those
            % intermediate event states.
            obj.rebuildAuxiliaryDisplayLimitControls();
            obj.refreshMeasurementControls();
            obj.ViewerKeys(:) = "";
            obj.refreshViewers(true);
            oops.Log.INFO(sprintf( ...
                'Imported %d auxiliary channel assignment(s) for %d image(s).', ...
                numel(plan),numel(unique(importedImageIDs))));
        end

        function chooseCalibrationFiles(obj,groupID)
        %CHOOSECALIBRATIONFILES Register files, optionally assigning a clicked group.

            if nargin < 2
                groupID = "";
            end

            % Selected calibration filenames and directory, or zero on cancellation.
            [files,folder] = matlabx.image.io.uigetimagefile([], ...
                'Select four-angle calibration stacks',char(obj.Settings.IO.DefaultFolder),MultiSelect='on');
            % Native file dialogs can leave MATLAB behind other windows. Raise
            % this figure on return, including cancellation, and after loading.
            obj.focusWindow();

            % Cleanup guard returning focus to the visible GUI after loading completes.
            cleanupFocus = onCleanup(@() obj.focusWindow()); %#ok<NASGU>

            if isequal(files,0)
                return;
            end

            obj.Settings.IO.DefaultFolder = string(folder);

            if groupID == ""
                obj.registerCalibrations(fullfile(folder,string(files)));
            else

                % Context-clicked group remains the target regardless of active/check state.
                group = oops.model.internal.resolve(obj.Project.Groups,groupID);

                if isempty(group)
                    error('oops:app:UnknownGroup','The selected group no longer exists.');
                end

                obj.loadCalibrations(fullfile(folder,string(files)),group);
            end
        end

        function calibrations = registerCalibrationFiles(obj,files,progress)
        %REGISTERCALIBRATIONFILES Open files and add reusable project registry entries.

            % Column string array of input paths processed in file-selection order.
            files = string(files(:));

            % Registered calibration handles collected from the chosen files.
            calibrations = oops.model.Calibration.empty(0,1);

            % Open and register each source without assigning it to any group here.
            for k = 1:numel(files)

                % Filename stem used as the registered calibration's initial name.
                [~,name] = fileparts(files(k));
                oops.runtime.updateProgress(progress, ...
                    sprintf('Calibration %d/%d: %s\nOpening four-angle stack...',k,numel(files),name), ...
                    (k-1)/numel(files));

                % Lazy calibration source opened from the current file.
                input = oops.io.readInput(files(k));

                % Existing registry member reused when the same source was already opened.
                calibration = obj.Project.addCalibration(input,string(name));
                calibrations(end+1,1) = calibration; %#ok<AGROW>
            end
        end

        function warnCalibrationState(obj)
        %WARNCALIBRATIONSTATE Report incomplete group assignments and unused files.

            % Groups currently relying on raw input because no calibration is assigned.
            uncalibrated = arrayfun(@(group) isempty(group.CalibrationIDs),obj.Project.Groups);

            if any(uncalibrated)
                oops.Log.WARN(sprintf('%d group(s) have no assigned calibration files.',nnz(uncalibrated)));
            end

            % Registry IDs referenced by at least one current group assignment.
            assigned = strings(0,1);

            for group = reshape(obj.Project.Groups,1,[])
                assigned = [assigned;group.CalibrationIDs]; %#ok<AGROW>
            end

            % Registered sources that remain available but unused by every group.
            registered = oops.model.internal.ids(obj.Project.Calibrations);
            unused = registered(~ismember(registered,assigned));

            if ~isempty(unused)
                oops.Log.WARN(sprintf('%d registered calibration file(s) are not assigned to any group.',numel(unused)));
            end
        end

        function showCalibrationAssignment(obj,groupID)
        %SHOWCALIBRATIONASSIGNMENT List the registry entries assigned to one group.

            % Context-clicked group resolved independently of active tree selection.
            group = oops.model.internal.resolve(obj.Project.Groups,groupID);

            if isempty(group)
                error('oops:app:UnknownGroup','The selected group no longer exists.');
            end

            % Human-readable lines containing names, source paths, and stable IDs.
            lines = strings(0,1);

            for calibration = reshape(group.Calibrations,1,[])
                path = obj.calibrationPath(calibration);

                if path == ""
                    path = "In-memory source";
                end

                lines(end+1,1) = calibration.Name + newline + ...
                    "File: " + path + newline + "ID: " + calibration.ID; %#ok<AGROW>
            end

            if isempty(lines)
                message = "No calibration files are assigned to " + group.Name + ".";
            else
                message = strjoin(lines,sprintf('\n\n'));
            end

            uialert(obj.Fig,message,char(group.Name + " — Calibration assignment"),'Icon','info');
        end

        function chooseRegisteredCalibrations(obj,groupID)
        %CHOOSEREGISTEREDCALIBRATIONS Edit one group's assignment from the registry.

            % Context-clicked group resolved independently of active tree selection.
            group = oops.model.internal.resolve(obj.Project.Groups,groupID);

            if isempty(group)
                error('oops:app:UnknownGroup','The selected group no longer exists.');
            end

            if isempty(obj.Project.Calibrations)
                uialert(obj.Fig, ...
                    'No calibration files have been imported. Use Import and assign first.', ...
                    'Calibration assignment','Icon','info');
                return;
            end

            % Modal editor centered on the active display.
            style = obj.Settings.GUIStyle;
            width = 520;
            height = 420;
            dialog = uifigure('Name',char(group.Name + " — Calibration assignment"), ...
                'Position',[0 0 width height],'WindowStyle','modal','Resize','on','Theme',style.MATLABTheme, ...
                'Color',style.DialogBackgroundColor);
            oops.app.centerDialog(dialog);

            % Simple tree-and-buttons layout leaves room for longer source paths.
            grid = uigridlayout(dialog,[2 1], ...
                'RowHeight',{'1x','fit'},'ColumnWidth',{'1x'},'Padding',10,'RowSpacing',10, ...
                'BackgroundColor',style.DialogBackgroundColor);
            tree = uitree(grid,'checkbox','BackgroundColor',style.TreeBackgroundColor, ...
                'FontColor',style.TreeFontColor);
            tree.Layout.Row = 1;
            tree.Tooltip = 'Check every imported calibration stack to average for this group.';

            % One checkable registry node per reusable calibration input.
            nodes = matlab.ui.container.TreeNode.empty(0,1);

            for k = 1:numel(obj.Project.Calibrations)
                calibration = obj.Project.Calibrations(k);
                path = obj.calibrationPath(calibration);

                if path == ""
                    label = calibration.Name + " — in-memory";
                else
                    label = path;
                end

                nodes(k,1) = uitreenode(tree, ...
                    'Text',char(label), ...
                    'NodeData',calibration.ID); %#ok<AGROW>
            end

            % Nodes matching the group's current assignment, if any.
            checked = nodes(ismember(oops.model.internal.ids(obj.Project.Calibrations),group.CalibrationIDs));

            if isempty(checked)
                tree.CheckedNodes = [];
            else
                tree.CheckedNodes = checked(:)';
            end

            % Right-aligned confirmation controls for the modal assignment editor.
            buttons = uigridlayout(grid,[1 3], ...
                'ColumnWidth',{'1x',70,70},'RowHeight',{'fit'},'Padding',0,'ColumnSpacing',5, ...
                'BackgroundColor',style.DialogBackgroundColor);
            buttons.Layout.Row = 2;
            cancel = uibutton(buttons,'Text','Cancel','ButtonPushedFcn',@(~,~) delete(dialog));
            cancel.Layout.Column = 2;
            assign = uibutton(buttons,'Text','Assign','ButtonPushedFcn', ...
                @(~,~) obj.runCallback(@() obj.commitRegisteredCalibrations(dialog,tree,groupID)));
            assign.Layout.Column = 3;
            oops.app.styleControls(ancestor(buttons,'figure'),style);
            oops.app.styleDialogButtons(buttons,assign,style);
        end

        function commitRegisteredCalibrations(obj,dialog,tree,groupID)
        %COMMITREGISTEREDCALIBRATIONS Apply checked registry IDs from the modal editor.

            % Checked calibration IDs captured before closing their owning dialog.
            nodes = tree.CheckedNodes;
            ids = strings(numel(nodes),1);

            for k = 1:numel(nodes)
                ids(k) = string(nodes(k).NodeData);
            end

            delete(dialog);
            obj.applyCalibrationAssignment(groupID,ids);
        end

        function applyCalibrationAssignment(obj,groupID,ids)
        %APPLYCALIBRATIONASSIGNMENT Assign registry entries to one context-clicked group.

            % Context-clicked group resolved independently of active tree selection.
            group = oops.model.internal.resolve(obj.Project.Groups,groupID);

            if isempty(group)
                error('oops:app:UnknownGroup','The selected group no longer exists.');
            end

            % Operation progress dialog and its exception-safe cleanup guard.
            [progress,cleanupProgress] = obj.createProgressDialog("Applying calibration assignment..."); %#ok<ASGLU>
            obj.Processing = true;

            % Cleanup guard restores UI state if validation or correction fails.
            cleaner = onCleanup(@() obj.endProcessing());
            oops.analysis.Analyzer.assignCalibrations(obj.Project,group,ids,Progress=progress);
            oops.runtime.updateProgress(progress,"Updating viewers...",[]);
            obj.Processing = false;
            obj.refreshNavigation();
            obj.refreshSummary();
            obj.refreshViewers(true);
            obj.warnCalibrationState();
        end

        function path = calibrationPath(~,calibration)
        %CALIBRATIONPATH Return a registered source path when one exists.

            path = "";
            source = calibration.Input.Source;

            if calibration.Input.IsFileBacked && isprop(source,'FilePath')
                path = string(source.FilePath);
            end
        end

        function onCalibrationChanged(obj,e)
        %ONCALIBRATIONCHANGED Automatically correct images for externally edited assignments.

            if obj.Processing
                return;
            end

            % Active/target group supplying its owned images and bookmarks.
            group = oops.model.internal.resolve(obj.Project.Groups,e.GroupID);

            if isempty(group)
                return;
            end

            obj.Processing = true;

            % Cleanup guard releasing the temporary refresh/processing state.
            cleaner = onCleanup(@() obj.endProcessing());

            % Operation progress dialog and its exception-safe cleanup guard.
            [progress,cleanupProgress] = obj.createProgressDialog("Performing flat-field correction..."); %#ok<ASGLU>
            oops.analysis.Analyzer.correctGroup(group,Progress=progress);
            oops.runtime.updateProgress(progress,"Updating viewers...",[]);
            obj.Processing = false;
            obj.refreshNavigation();
            obj.refreshViewers(true);
        end

        function onImagesAdded(obj,e)
        %ONIMAGESADDED Initialize a newly attached batch and refresh once.

            if obj.Processing
                return;
            end

            % Active/target group supplying its owned images and bookmarks.
            group = oops.model.internal.resolve(obj.Project.Groups,e.GroupID);

            if isempty(group)
                return;
            end

            images = oops.model.Image.empty(0,1);

            for imageID = reshape(e.ImageIDs,1,[])
                image = oops.model.internal.resolve(group.Images,imageID);

                if ~isempty(image)
                    images(end+1,1) = image; %#ok<AGROW>
                end
            end

            if isempty(images)
                return;
            end

            obj.Processing = true;
            cleaner = onCleanup(@() obj.endProcessing());
            obj.reconcileActive();
            [progress,cleanupProgress] = obj.createProgressDialog( ...
                "Initializing added images..."); %#ok<ASGLU>
            oops.analysis.Analyzer.correctImages(images,Progress=progress);
        end

        function images = analysisTargets(obj)
        %ANALYSISTARGETS Prefer checked images, then all images of checked groups, then active.

            % Images accumulated from checked images/groups, falling back to the active image.
            images = oops.model.Image.empty(0,1);

            % Project whose hierarchy supplies the navigation/operation targets.
            p = obj.Project;

            % Collect checked images across every project group.
            for k = 1:numel(p.Groups)

                % Active/target group supplying its owned images and bookmarks.
                group = p.Groups(k);

                % Model IDs represented by the current operation or navigation control.
                ids = group.SelectedImageIDs;
                images = [images;group.Images(ismember(oops.model.internal.ids(group.Images),ids))]; %#ok<AGROW>
            end

            if isempty(images)

                % Use images from checked groups when no images were checked individually.
                for k = 1:numel(p.Groups)
                    group = p.Groups(k);

                    if ismember(group.ID,p.SelectedGroupIDs)
                        images = [images;group.Images]; %#ok<AGROW>
                    end

                end

            end

            if isempty(images)
                images = p.ActiveImage;
            end

        end

        function openObjectImageView(obj,kind)
            if isempty(obj.Project)
                error('oops:app:NoProject','Open a project first.');
            end
            oops.app.openObjectImageView(obj.Project,kind,obj.Fig);
        end

        function openObjectPlot(obj,kind)
            if isempty(obj.Project) || isempty(obj.Project.ActiveObject)
                error('oops:plot:NoActiveObject','Activate an object first.');
            end
            if kind == "Fit"
                settings = obj.Settings.ObjectIntensityProfile;
            else
                settings = obj.Settings.ObjectMidlineScan;
            end
            oops.app.openObjectPlot(obj.Project.ActiveObject,kind,settings,obj.Fig,obj.Settings.GUIStyle);
        end

        function importMasks(obj)
        %IMPORTMASKS Pair one scalar mask file explicitly with each target image.
            if isempty(obj.Project) || isempty(obj.Project.ActiveGroup)
                error('oops:app:NoActiveGroup','Activate a group containing images first.');
            end
            group = obj.Project.ActiveGroup;
            ids = oops.model.internal.ids(group.Images);
            images = group.Images(ismember(ids,group.SelectedImageIDs));
            if isempty(images), images = obj.Project.ActiveImage; end
            if isempty(images)
                error('oops:app:NoMaskTargets','Activate or check an image first.');
            end

            [names,folder] = uigetfile( ...
                {'*.tif;*.tiff;*.png;*.bmp','Mask images (TIFF, PNG, BMP)'}, ...
                sprintf('Select %d mask file(s)',numel(images)), ...
                char(obj.Settings.IO.DefaultFolder),'MultiSelect','on');
            if isequal(names,0), return; end
            names = reshape(string(names),[],1);
            if numel(names) ~= numel(images)
                error('oops:app:MaskFileCount','Select one mask file per target image.');
            end

            if numel(images) > 1
                % The picker order supplies defaults. Confirm the pairing by
                % name since the OS may return files in a different order.
                fields = cell(1,numel(images));
                for k = 1:numel(images)
                    fields{k} = {char("Mask"+k),char(images(k).Name), ...
                        'choice',names(k),names};
                end
                pairing = matlabx.app.ParamsDialog.prompt('Match masks to images',fields{:},Owner=obj.Fig);
                if isempty(pairing), return; end
                for k = 1:numel(images)
                    names(k) = string(pairing.("Mask"+k));
                end
                if numel(unique(names)) ~= numel(names)
                    error('oops:app:DuplicateMaskFile','Assign each mask file to one image.');
                end
            end

            % Validate every file before replacing any membership.
            masks = cell(size(images));
            sources = cell(size(images));
            for k = 1:numel(images)
                image = images(k);
                file = fullfile(folder,names(k));
                values = oops.io.readMaskPlane(file);
                if ~ismatrix(values) || ...
                        ~isequal(size(values),[image.Input.SizeY,image.Input.SizeX])
                    error('oops:app:InvalidMaskImage', ...
                        'Mask for %s must be a single grayscale plane matching the image size.', ...
                        image.Name);
                end
                masks{k} = values ~= 0;
                sources{k} = struct('FilePath',string(file),'Connectivity',4, ...
                    'ForegroundRule',"Nonzero",'PixelClass',string(class(values)));
            end
            if any(arrayfun(@(image) ~isempty(image.Objects),images))
                answer = uiconfirm(obj.Fig, ...
                    'Importing masks replaces existing objects and their labels.', ...
                    'Replace objects?', 'Options',{'Import','Cancel'}, ...
                    'DefaultOption','Cancel','CancelOption','Cancel');
                if ~strcmp(answer,'Import'), return; end
            end

            obj.Settings.IO.DefaultFolder = string(folder);
            obj.Processing = true;
            cleanup = onCleanup(@() obj.endProcessing());
            [progress,progressCleanup] = obj.createProgressDialog("Importing masks...");
            for k = 1:numel(images)
                oops.runtime.updateProgress(progress,"Importing mask for "+images(k).Name, ...
                    (k-1)/numel(images));
                oops.analysis.Analyzer.importMask(images(k),masks{k},sources{k},obj.Settings);
            end
        end

        function runAnalysis(obj,stage)
        %RUNANALYSIS Run selected processing stages for the current model targets.

            % Resolved image targets for the requested batch pipeline stage.
            images = obj.analysisTargets();

            if isempty(images)
                oops.Log.WARN("No images available for analysis.");
                return;
            end

            switch stage
                case "All"
                    message = "Running all processing steps...";
                    stages = ["Polarization","ObjectDetection"];
                    skipCurrentPolarization = true;
                case "ObjectDetection"
                    message = "Detecting objects...";
                    stages = "ObjectDetection";
                    skipCurrentPolarization = false;
                case "Polarization"
                    message = "Calculating polarization results...";
                    stages = "Polarization";
                    skipCurrentPolarization = false;
                otherwise
                    error('oops:app:UnknownProcessingStage', ...
                        'Unknown processing command: %s',stage);
            end

            % Operation progress dialog and its exception-safe cleanup guard.
            [progress,cleanupProgress] = obj.createProgressDialog(message); %#ok<ASGLU>

            obj.Processing = true;

            % Cleanup guard restoring the temporary callback/processing state.
            guard = onCleanup(@() obj.endProcessing());

            oops.analysis.Analyzer.processImages( ...
                images,obj.Settings,stages,Progress=progress, ...
                SkipCurrentPolarization=skipCurrentPolarization);

            oops.runtime.updateProgress(progress,"Updating viewers...",[]);
            obj.Processing = false;
            obj.reconcileActive();
            obj.refreshNavigation();
            obj.refreshViewers(true);
        end

        function [progress,cleanupProgress] = createProgressDialog(obj,message)
        %CREATEPROGRESSDIALOG Own one operation's dialog with exception-safe cleanup.
        % Hidden GUIs keep programmatic/test operations free of modal dialogs.

            % Optional dialog handle, left empty for hidden/programmatic GUI operations.
            progress = [];

            if ~isempty(obj.Fig) && isvalid(obj.Fig) && strcmp(obj.Fig.Visible,'on')
                progress = uiprogressdlg(obj.Fig, ...
                    'Title','OOPS','Message',message,'Indeterminate','on');
            end

            % The caller retains this guard until analysis and display updates
            % finish. A closed/deleted dialog is harmless during cleanup.

            % Cleanup guard that closes the dialog when the operation scope ends.
            cleanupProgress = onCleanup(@() closeProgressDialog(progress));
        end

        function focusWindow(obj)
        %FOCUSWINDOW Return focus after a native dialog without showing hidden GUIs.

            if ~obj.Closing && ~isempty(obj.Fig) && isvalid(obj.Fig) && strcmp(obj.Fig.Visible,'on')
                figure(obj.Fig);
                drawnow;
            end

        end

        function endProcessing(obj)
        %ENDPROCESSING Release the processing guard even when an operation throws.

            obj.Processing = false;
            obj.ObjectPlotKey = "";
            try
                obj.refreshNavigation();
                obj.refreshColormapControls();
                obj.refreshViewers(false);
            catch ME
                oops.Log.EXCEPTION(ME); % cleanup must preserve the original exception
            end
        end

        function manageCollection(obj,kind)
        %MANAGECOLLECTION Open a staged editor for an ordered model collection.

            actions = struct();
            items = obj.collectionItems(kind);
            actions.New = @(data) obj.newCollectionItem(kind,data);
            if kind == "Labels"
                actions.Merge = @(data,rows) obj.mergeCollectionItems(data,rows);
            end
            actions.Apply = @(original,draft,parent) ...
                obj.applyCollectionChanges(kind,original,draft,parent);

            applied = oops.app.collectionManagerDialog( ...
                obj.Fig,"Edit "+lower(kind),items,actions, ...
                ItemName=lower(extractBefore(kind,strlength(kind))), ...
                Style=obj.Settings.GUIStyle,AllowMerge=kind == "Labels", ...
                ShowID=kind == "Labels", ...
                ShowHotkey=kind == "Labels");

            if applied && kind == "Channels"
                obj.refreshChannelsAfterEdit();
            end

            obj.focusWindow();
        end

        function items = collectionItems(obj,kind)
        %COLLECTIONITEMS Capture an ordered, editable collection snapshot.

            switch kind
                case "Groups"
                    values = obj.Project.Groups;
                case "Labels"
                    values = obj.Project.Labels.labels();
                case "Channels"
                    values = obj.Project.Channels.Channels;
            end

            count = numel(values);
            originalID = strings(count,1);
            id = strings(count,1);
            name = strings(count,1);
            color = zeros(count,3);
            paletteColor = NaN(count,3);
            hotkey = strings(count,1);
            protected = false(count,1);
            mergeSourceIDs = repmat({strings(0,1)},count,1);

            for k = 1:count
                originalID(k) = values(k).ID;
                id(k) = values(k).ID;
                name(k) = values(k).Name;
                color(k,:) = values(k).Color;
                protected(k) = kind == "Labels" && values(k).ID == "unlabeled";

                if kind == "Labels"
                    hotkey(k) = values(k).Hotkey;
                end
            end

            items = table(originalID,id,name,color,hotkey,protected,mergeSourceIDs,paletteColor, ...
                'VariableNames',{'OriginalID','ID','Name','Color','Hotkey', ...
                'Protected','MergeSourceIDs','PaletteColor'});
        end

        function row = newCollectionItem(obj,kind,data)
        %NEWCOLLECTIONITEM Build one unique default row for direct table editing.

            number = height(data)+1;
            originalID = "";
            id = matlabx.utils.text.uniqueID();
            hotkey = "";
            protected = false;
            mergeSourceIDs = {strings(0,1)};
            colors = get(groot,'defaultAxesColorOrder');
            color = colors(mod(number-1,size(colors,1))+1,:);

            paletteColor = NaN(1,3);
            if kind == "Groups" || kind == "Labels"
                offset = nnz(all(data.Color == data.PaletteColor,2));
                paletteColor = obj.Settings.Palettes.nextColor(extractBefore(kind,strlength(kind)),offset);
                color = paletteColor;
            end

            switch kind
                case "Groups"
                    name = "Group "+number;
                case "Channels"
                    name = "Channel "+number;
                    while any(strcmpi(name,data.Name))
                        number = number+1;
                        name = "Channel "+number;
                    end
                case "Labels"
                    number = max(1,height(data));
                    name = "Label "+number;
                    id = "label-"+number;
                    while any(strcmpi(name,data.Name)) || any(id == data.ID)
                        number = number+1;
                        name = "Label "+number;
                        id = "label-"+number;
                    end
            end

            row = table(originalID,id,name,color,hotkey,protected,mergeSourceIDs,paletteColor, ...
                'VariableNames',data.Properties.VariableNames);
        end

        function row = mergeCollectionItems(obj,data,rows)
        %MERGECOLLECTIONITEMS Replace selected staged labels with one merge target.

            sources = data.OriginalID(rows);
            for k = reshape(rows,1,[])
                sources = [sources;data.MergeSourceIDs{k}(:)]; %#ok<AGROW>
            end
            sources = unique(sources(sources ~= ""),'stable');

            if numel(sources) < 2
                error('oops:app:InsufficientMergeLabels', ...
                    'Select at least two existing labels to merge.');
            end

            number = 1;
            name = "Merged";
            id = "merged";
            while any(strcmpi(name,data.Name)) || any(id == data.ID)
                number = number+1;
                name = "Merged "+number;
                id = "merged-"+number;
            end

            originalID = "";
            hotkey = "";
            protected = false;
            color = data.Color(rows(1),:);
            mergeSourceIDs = {sources};
            paletteColor = NaN(1,3);
            row = table(originalID,id,name,color,hotkey,protected,mergeSourceIDs,paletteColor, ...
                'VariableNames',data.Properties.VariableNames);
        end

        function applied = applyCollectionChanges(obj,kind,original,draft,parent)
        %APPLYCOLLECTIONCHANGES Validate, confirm, and commit one staged snapshot.

            applied = false;
            obj.validateCollectionDraft(kind,draft);
            removed = original.OriginalID( ...
                ~ismember(original.OriginalID,draft.OriginalID));

            if kind == "Labels"
                merged = obj.mergedLabelSourceIDs(draft);
                removed = removed(~ismember(removed,merged));
            end

            if ~obj.confirmCollectionChanges(kind,removed,draft,parent)
                return;
            end

            previous = obj.Processing;
            obj.Processing = true;
            guard = onCleanup(@() obj.restoreProcessing(previous));

            switch kind
                case "Groups"
                    finalIDs = obj.applyGroupDraft(original,draft);
                    obj.reorderCollection("Groups",finalIDs);

                case "Labels"
                    obj.applyLabelDraft(original,draft);
                    obj.reorderCollection("Labels",draft.ID);

                case "Channels"
                    finalIDs = obj.applyChannelDraft(original,draft);
                    obj.reorderCollection("Channels",finalIDs);
            end

            clear guard;
            if previous
                obj.restoreProcessing(true);
            else
                obj.endProcessing();
            end
            applied = true;
        end

        function validateCollectionDraft(obj,kind,draft)
        %VALIDATECOLLECTIONDRAFT Check invariants before mutating the model.

            if any(strlength(strtrim(draft.Name)) == 0)
                error('oops:app:EmptyCollectionName','Names cannot be empty.');
            end

            if kind ~= "Groups" && ...
                    numel(unique(lower(strtrim(draft.Name)))) ~= height(draft)
                error('oops:app:DuplicateCollectionName','Names must be unique.');
            end

            if kind == "Labels"
                if numel(unique(strtrim(draft.ID))) ~= height(draft) || ...
                        any(strlength(strtrim(draft.ID)) == 0)
                    error('oops:app:DuplicateLabelID','Label IDs must be nonempty and unique.');
                end

                protected = draft.Protected;
                if nnz(protected) ~= 1 || draft.ID(protected) ~= "unlabeled"
                    error('oops:app:MissingUnlabeledLabel', ...
                        'The protected Unlabeled entry must be retained.');
                end

                keys = lower(strtrim(draft.Hotkey));
                nonempty = keys ~= "";
                valid = arrayfun(@(key) ~isempty(regexp(key,'^[a-z0-9]$','once')),keys(nonempty));
                if any(~valid) || numel(unique(keys(nonempty))) ~= nnz(nonempty)
                    error('oops:app:InvalidLabelHotkey', ...
                        'Hotkeys must be unique single alphanumeric characters.');
                end

                mergedSources = obj.mergedLabelSourceIDs(draft);
                if any(ismember(draft.ID,mergedSources))
                    error('oops:app:MergeTargetIDConflict', ...
                        'A merged label must use a new ID distinct from its source labels.');
                end
            end
        end

        function confirmed = confirmCollectionChanges(obj,kind,ids,draft,parent)
        %CONFIRMCOLLECTIONCHANGES Summarize all destructive effects once.

            confirmed = true;
            ids(ids == "") = [];
            message = "";

            switch kind
                case "Groups"
                    if isempty(ids), return; end
                    imageCount = 0;
                    objectCount = 0;
                    for id = reshape(ids,1,[])
                        group = oops.model.internal.resolve(obj.Project.Groups,id);
                        if ~isempty(group)
                            imageCount = imageCount+numel(group.Images);
                            objectCount = objectCount+sum(arrayfun( ...
                                @(image) numel(image.Objects),group.Images));
                        end
                    end
                    message = sprintf(['Delete %d group(s), including %d image(s) ' ...
                        'and %d object(s)?'],numel(ids),imageCount,objectCount);

                case "Labels"
                    mergedSources = obj.mergedLabelSourceIDs(draft);
                    mergeTargets = nnz(cellfun(@(values) ~isempty(values), ...
                        draft.MergeSourceIDs));

                    if ~isempty(ids)
                        message = message+sprintf(['You are about to delete %d label(s). ' ...
                            'Objects using them will be reassigned to Unlabeled.'],numel(ids));
                    end

                    if ~isempty(mergedSources)
                        if message ~= "", message = message+newline+newline; end
                        message = message+sprintf(['You are about to merge %d label(s) ' ...
                            'into %d new label(s). Object label assignments will be updated.'], ...
                            numel(mergedSources),mergeTargets);
                    end

                    if message == "", return; end

                case "Channels"
                    if isempty(ids), return; end
                    primary = 0;
                    auxiliary = 0;
                    for id = reshape(ids,1,[])
                        [p,a] = obj.channelReferenceCounts(id);
                        primary = primary+p;
                        auxiliary = auxiliary+a;
                    end
                    if primary > 0
                        uialert(parent,sprintf(['The selected channels are primary ' ...
                            'channels for %d image(s) and cannot be deleted.'],primary), ...
                            'Channels are in use','Icon','warning');
                        confirmed = false;
                        return;
                    end
                    message = sprintf('You are about to delete %d channel definition(s).', ...
                        numel(ids));
                    if auxiliary > 0
                        message = message+newline+newline+sprintf([ ...
                            'This will unlink %d imported auxiliary channel(s) ' ...
                            'from their project images.'],auxiliary);
                    end
            end

            answer = uiconfirm(parent,message,'Apply collection changes?', ...
                'Options',{'Apply','Cancel'},'DefaultOption','Cancel', ...
                'CancelOption','Cancel','Icon','warning');
            confirmed = strcmp(answer,'Apply');
        end

        function finalIDs = applyGroupDraft(obj,original,draft)
        %APPLYGROUPDRAFT Commit staged group removals, edits, and additions.

            removed = original.OriginalID(~ismember(original.OriginalID,draft.OriginalID));
            for id = reshape(removed,1,[])
                group = oops.model.internal.resolve(obj.Project.Groups,id);
                if isempty(group), continue; end
                images = group.Images;
                obj.Project.removeGroup(group);
                delete(images);
                delete(group);
            end

            finalIDs = draft.ID;
            for k = 1:height(draft)
                if draft.OriginalID(k) == ""
                    color = draft.Color(k,:);
                    if isequal(color,draft.PaletteColor(k,:)), color = []; end
                    group = obj.Project.addGroup(draft.Name(k),color);
                    finalIDs(k) = group.ID;
                else
                    group = oops.model.internal.resolve( ...
                        obj.Project.Groups,draft.OriginalID(k));
                    group.setProperties(draft.Name(k),draft.Color(k,:));
                    finalIDs(k) = group.ID;
                end
            end
        end

        function applyLabelDraft(obj,original,draft)
        %APPLYLABELDRAFT Commit label changes using temporary collision-free identities.

            removed = original.OriginalID(~ismember(original.OriginalID,draft.OriginalID));
            mergedSources = obj.mergedLabelSourceIDs(draft);
            removed = removed(~ismember(removed,mergedSources));
            for id = reshape(removed,1,[])
                obj.Project.removeLabel(id);
            end

            mergeTargets = find(cellfun(@(ids) ~isempty(ids),draft.MergeSourceIDs));
            existing = find(draft.OriginalID ~= "" & ...
                ~ismember((1:height(draft))',mergeTargets));
            temporaryIDs = strings(height(draft),1);
            for k = reshape(existing,1,[])
                oldID = draft.OriginalID(k);
                temporaryID = matlabx.utils.text.uniqueID();
                if oldID == "unlabeled", temporaryID = oldID; end
                temporaryIDs(k) = obj.Project.editLabel(oldID, ...
                    Name="__oops_staged_"+matlabx.utils.text.uniqueID(), ...
                    ID=temporaryID,Hotkey="",Color=draft.Color(k,:));
            end

            for k = reshape(existing,1,[])
                obj.Project.editLabel(temporaryIDs(k), ...
                    Name=draft.Name(k),ID=draft.ID(k), ...
                    Hotkey=draft.Hotkey(k),Color=draft.Color(k,:));
            end

            ordinaryNew = find(draft.OriginalID == "" & ...
                ~ismember((1:height(draft))',mergeTargets));
            for k = reshape(ordinaryNew,1,[])
                color = draft.Color(k,:);
                if isequal(color,draft.PaletteColor(k,:)), color = []; end
                obj.Project.addLabel(draft.Name(k),ID=draft.ID(k), ...
                    Hotkey=draft.Hotkey(k),Color=color);
            end

            for k = reshape(mergeTargets,1,[])
                sourceIDs = draft.MergeSourceIDs{k};
                for sourceID = reshape(sourceIDs,1,[])
                    source = obj.Project.Labels.getByID(sourceID);
                    obj.Project.editLabel(sourceID, ...
                        Name="__oops_merge_"+matlabx.utils.text.uniqueID(), ...
                        ID=sourceID,Hotkey="",Color=source.Color);
                end
                obj.Project.mergeLabels(sourceIDs,draft.Name(k), ...
                    ID=draft.ID(k),Hotkey=draft.Hotkey(k),Color=draft.Color(k,:));
            end
        end

        function ids = mergedLabelSourceIDs(~,draft)
        %MERGEDLABELSOURCEIDS Collect original identities assigned to merge targets.

            ids = strings(0,1);
            if ~ismember('MergeSourceIDs',draft.Properties.VariableNames)
                return;
            end
            for k = 1:height(draft)
                ids = [ids;draft.MergeSourceIDs{k}(:)]; %#ok<AGROW>
            end
            ids = unique(ids(ids ~= ""),'stable');
        end

        function finalIDs = applyChannelDraft(obj,original,draft)
        %APPLYCHANNELDRAFT Commit channel changes after removing assignments.

            removed = original.OriginalID(~ismember(original.OriginalID,draft.OriginalID));
            for id = reshape(removed,1,[])
                for group = reshape(obj.Project.Groups,1,[])
                    for image = reshape(group.Images,1,[])
                        image.removeAuxiliaryChannel(id);
                    end
                end
                obj.Project.Channels.remove(id);
            end

            existing = find(draft.OriginalID ~= "");
            for k = reshape(existing,1,[])
                obj.Project.Channels.edit(draft.OriginalID(k), ...
                    "__oops_staged_"+matlabx.utils.text.uniqueID(),draft.Color(k,:));
            end

            finalIDs = draft.ID;
            for k = 1:height(draft)
                if draft.OriginalID(k) == ""
                    channel = obj.Project.Channels.add(draft.Name(k),draft.Color(k,:));
                    finalIDs(k) = channel.ID;
                else
                    obj.Project.Channels.edit(draft.OriginalID(k), ...
                        draft.Name(k),draft.Color(k,:));
                    finalIDs(k) = draft.OriginalID(k);
                end
            end
        end

        function reorderCollection(obj,kind,desiredIDs)
        %REORDERCOLLECTION Move members until model order matches the staged order.

            for target = 1:numel(desiredIDs)
                while true
                    switch kind
                        case "Groups"
                            currentIDs = string({obj.Project.Groups.ID});
                        case "Labels"
                            currentIDs = obj.Project.Labels.ids();
                        case "Channels"
                            currentIDs = string({obj.Project.Channels.Channels.ID});
                    end

                    current = find(currentIDs == desiredIDs(target),1);
                    if isempty(current) || current == target, break; end
                    offset = sign(target-current);
                    switch kind
                        case "Groups"
                            obj.Project.moveGroup(desiredIDs(target),offset);
                        case "Labels"
                            obj.Project.Labels.move(desiredIDs(target),offset);
                        case "Channels"
                            obj.Project.Channels.move(desiredIDs(target),offset);
                    end
                end
            end
        end

        function deleteManagedGroup(obj,id,parent)
        %DELETEMANAGEDGROUP Confirm the complete hierarchy removed with a group.

            if nargin < 3
                parent = obj.Fig;
            end

            group = oops.model.internal.resolve(obj.Project.Groups,id);

            if isempty(group)
                return;
            end

            objectCount = sum(arrayfun(@(image) numel(image.Objects),group.Images));
            message = sprintf('Delete "%s" with %d images and %d objects?', ...
                group.Name,numel(group.Images),objectCount);
            answer = uiconfirm(parent,message,'Delete group?', ...
                'Options',{'Delete','Cancel'},'DefaultOption','Cancel', ...
                'CancelOption','Cancel','Icon','warning');

            if strcmp(answer,'Delete')
                obj.deleteNavigation("Groups",id);
            end
        end

        function promptChannel(obj,channelID)
        %PROMPTCHANNEL Create or edit a semantic channel definition.

            if nargin < 2
                channelID = "";
            end

            if channelID == ""
                title = "New channel";
                channel = oops.model.ChannelDefinition.empty(0,1);
                number = numel(obj.Project.Channels.Channels)+1;
                name = "Channel "+number;
                colors = get(groot,'defaultAxesColorOrder');
                color = colors(mod(number-1,size(colors,1))+1,:);
            else
                title = "Edit channel";
                channel = obj.Project.Channels.findByID(channelID);

                if isempty(channel)
                    error('oops:app:UnknownChannel', ...
                        'The selected channel no longer exists.');
                end

                name = channel.Name;
                color = channel.Color;
            end

            params = matlabx.app.ParamsDialog.prompt(title, ...
                {'Name','Name','string',name, ...
                    @(value) obj.channelNameAvailable(value,channelID), ...
                    'Name must be nonempty and unique.'}, ...
                {'Color','Color','color',color},Owner=obj.Fig);

            if isempty(params)
                return;
            end

            if isempty(channel)
                obj.Project.Channels.add(strtrim(string(params.Name)),params.Color);
            else
                obj.Project.Channels.edit(channelID, ...
                    strtrim(string(params.Name)),params.Color);
            end

            obj.refreshChannelsAfterEdit();
        end

        function available = channelNameAvailable(obj,name,ownerID)
        %CHANNELNAMEAVAILABLE Validate a trimmed channel name for parameter dialogs.

            name = strtrim(string(name));
            channels = obj.Project.Channels.Channels;
            ids = string({channels.ID});
            names = string({channels.Name});
            available = name ~= "" && ...
                ~any(strcmpi(name,names(ids ~= string(ownerID))));
        end

        function deleteChannel(obj,id,parent)
        %DELETECHANNEL Remove an unused semantic channel definition.

            if nargin < 3
                parent = obj.Fig;
            end

            channel = obj.Project.Channels.findByID(id);

            if isempty(channel)
                return;
            end

            [primaryReferences,auxiliaryReferences] = obj.channelReferenceCounts(id);

            if primaryReferences > 0
                uialert(parent,sprintf( ...
                    'This channel is the primary channel for %d images and cannot be deleted.', ...
                    primaryReferences), ...
                    'Channel is in use','Icon','warning');
                return;
            end

            message = "Delete channel """+channel.Name+"""?";

            if auxiliaryReferences > 0
                message = message+newline+sprintf( ...
                    'Its assignments will be removed from %d images.',auxiliaryReferences);
            end

            answer = uiconfirm(parent,message, ...
                'Delete channel?','Options',{'Delete','Cancel'}, ...
                'DefaultOption','Cancel','CancelOption','Cancel','Icon','warning');

            if strcmp(answer,'Delete')
                previous = obj.Processing;
                obj.Processing = true;
                guard = onCleanup(@() obj.restoreProcessing(previous));

                for group = reshape(obj.Project.Groups,1,[])
                    for image = reshape(group.Images,1,[])
                        image.removeAuxiliaryChannel(id);
                    end
                end

                obj.Project.Channels.remove(id);
                clear guard;
                obj.refreshChannelsAfterEdit();
            end
        end

        function [primary,auxiliary] = channelReferenceCounts(obj,id)
        %CHANNELREFERENCECOUNTS Count primary and auxiliary image assignments.

            primary = 0;
            auxiliary = 0;

            for group = reshape(obj.Project.Groups,1,[])
                for image = reshape(group.Images,1,[])
                    primary = primary+double(image.PrimaryChannelID == id);
                    auxiliary = auxiliary+double( ...
                        any(string({image.AuxiliaryChannels.ChannelID}) == id));
                end
            end
        end

        function moveChannel(obj,id,offset)
        %MOVECHANNEL Reorder channels and refresh channel-dependent displays.

            obj.Project.Channels.move(id,offset);
            obj.refreshChannelsAfterEdit();
        end

        function refreshChannelsAfterEdit(obj)
        %REFRESHCHANNELSAFTEREDIT Reconcile controls and visible channel sources.

            obj.refreshColormapControls();
            obj.refreshMeasurementControls();
            obj.ViewerKeys(:) = "";
            obj.refreshViewers(true);
        end

        function refreshMeasurementControls(obj)
        %REFRESHMEASUREMENTCONTROLS Rebuild plot variables from channel identities.

            if isempty(obj.Project) || ~isfield(obj.SettingsUI,'ScatterPlot') || ...
                    ~isfield(obj.SettingsUI,'SwarmPlot')
                return;
            end

            names = oops.model.ObjectMeasurements.plottableNames(obj.Project);
            labels = oops.model.ObjectMeasurements.labels(names,obj.Project);
            bindings = {obj.SettingsUI.ScatterPlot.XVariable,'ScatterPlot','XVariable'; ...
                obj.SettingsUI.ScatterPlot.YVariable,'ScatterPlot','YVariable'; ...
                obj.SettingsUI.SwarmPlot.YVariable,'SwarmPlot','YVariable'};

            for k = 1:size(bindings,1)
                control = bindings{k,1};
                domain = bindings{k,2};
                property = bindings{k,3};
                value = obj.Settings.(domain).(property);

                if ~ismember(value,names)
                    value = names(1);
                    obj.Settings.(domain).(property) = value;
                end

                set(control,'Items',cellstr(labels), ...
                    'ItemsData',cellstr(names),'Value',char(value));
            end
        end

        function chooseCollectionPalette(obj,kind)
        %CHOOSECOLLECTIONPALETTE Set the project palette and optionally recolor its members.

            palettes = obj.Settings.Palettes;
            categories = strings(1,0);
            names = strings(1,0);
            for category = reshape(matlabx.colors.palettes.Registry.categories(),1,[])
                categoryNames = matlabx.colors.palettes.Registry.names(category);
                categories = [categories,repmat(category,1,numel(categoryNames))]; %#ok<AGROW>
                names = [names,reshape(categoryNames,1,[])]; %#ok<AGROW>
            end
            choices = categories + " / " + names;
            categoryField = kind+"Category";
            nextField = kind+"Next";
            current = find(categories == palettes.(categoryField) & names == palettes.(kind),1);
            if isempty(current), current = find(names == palettes.(kind),1); end
            if isempty(current), current = 1; end

            params = matlabx.app.ParamsDialog.prompt(kind+" palette", ...
                {'Palette','Palette','choice',choices(current),choices}, ...
                {'Recolor','Recolor existing items','logical',false},Owner=obj.Fig);
            obj.focusWindow();
            if isempty(params), return; end

            index = find(choices == string(params.Palette),1);
            changed = palettes.(kind) ~= names(index) || palettes.(categoryField) ~= categories(index);
            colors = matlabx.colors.palettes.Registry.colors(names(index),categories(index));
            palettes.(kind) = names(index);
            palettes.(categoryField) = categories(index);
            if changed || params.Recolor, palettes.(nextField) = 1; end
            if params.Recolor
                obj.recolorCollection(kind,colors);
            end
        end

        function recolorCollection(obj,kind,colors)
        %RECOLORCOLLECTION Apply palette colors in tree order.
            if kind == "Group"
                previous = obj.Processing;
                obj.Processing = true;
                restore = onCleanup(@() obj.restoreProcessing(previous));
                groups = obj.Project.Groups;
                for k = 1:numel(groups)
                    groups(k).setProperties(groups(k).Name,colors(mod(k-1,size(colors,1))+1,:));
                end
                obj.Settings.Palettes.GroupNext = numel(groups)+1;
                clear restore
                obj.onGroupChanged();
            else
                obj.runObjectBatch(@() obj.recolorLabels(colors),"LabelRegistry");
            end
        end

        function recolorLabels(obj,colors)
        %RECOLORLABELS Update user labels as one registry refresh.
            obj.ApplyingLabelRegistryBatch = true;
            restore = onCleanup(@() obj.endLabelRegistryBatch());
            labels = obj.Project.Labels.labels();
            labels = labels(string({labels.ID}) ~= "unlabeled");
            for k = 1:numel(labels)
                obj.Project.Labels.edit(labels(k).ID,Color=colors(mod(k-1,size(colors,1))+1,:));
            end
            obj.Settings.Palettes.LabelNext = numel(labels)+1;
        end

        function promptGroup(obj,groupID)
        %PROMPTGROUP Create or edit a group's name and identifying color.

            if nargin < 2
                groupID = "";
            end

            if groupID == ""
                title = "New group";
                name = "Group " + (numel(obj.Project.Groups)+1);
                color = obj.Project.NextGroupColor;
                group = oops.model.Group.empty(0,1);
            else
                group = oops.model.internal.resolve(obj.Project.Groups,groupID);

                if isempty(group)
                    error('oops:app:UnknownGroup','The selected group no longer exists.');
                end

                title = "Edit group";
                name = group.Name;
                color = group.Color;
            end

            % Shared MATLABX form used for both creation and later editing.
            params = matlabx.app.ParamsDialog.prompt(title, ...
                {'Name','Name','string',name, ...
                    @(value) strlength(strtrim(value)) > 0,'Group name cannot be empty.'}, ...
                {'Color','Color','color',color},Owner=obj.Fig);
            obj.focusWindow();

            if isempty(params)
                return;
            end

            if isempty(group)
                name = strtrim(string(params.Name));
                if isequal(params.Color,color)
                    obj.addGroup(name);
                else
                    obj.addGroup(name,params.Color);
                end
            else
                group.setProperties(strtrim(string(params.Name)),params.Color);
            end

        end

        function promptLabel(obj,labelID)
        %PROMPTLABEL Create or edit label identity, shortcut, and display color.

            if nargin < 2
                labelID = "";
            end

            if labelID == ""
                title = "New label";
                label = oops.model.ObjectLabel.empty(0,1);

                % Numbered defaults remain readable while uniqueness checks handle gaps.
                number = max(1,numel(obj.Project.Labels.labels()));
                name = "Label " + number;
                id = "label-" + number;

                while ~obj.labelIDAvailable(id,"") || ~obj.labelNameAvailable(name,"")
                    number = number+1;
                    name = "Label " + number;
                    id = "label-" + number;
                end

                hotkey = obj.nextLabelHotkey();

                color = obj.Settings.Palettes.nextColor("Label");
            else
                title = "Edit label";
                label = obj.Project.Labels.getByID(labelID);

                if isempty(label)
                    error('oops:app:UnknownLabel','The selected label no longer exists.');
                end

                name = label.Name;
                id = label.ID;
                hotkey = label.Hotkey;
                color = label.Color;
            end

            % The registry repeats these checks so programmatic calls remain safe.
            params = matlabx.app.ParamsDialog.prompt(title, ...
                {'Name','Name','string',name, ...
                    @(value) obj.labelNameAvailable(value,labelID), ...
                    'Name must be nonempty and unique.'}, ...
                {'ID','ID','string',id, ...
                    @(value) obj.labelIDAvailable(value,labelID), ...
                    'ID must be nonempty and unique.'}, ...
                {'Hotkey','Hotkey','string',hotkey, ...
                    @(value) obj.labelHotkeyAvailable(value,labelID), ...
                    'Hotkey must be one unique alphanumeric character.'}, ...
                {'Color','Color','color',color},Owner=obj.Fig);
            obj.focusWindow();

            if isempty(params)
                return;
            end

            if isempty(label)
                requestedColor = params.Color;
                if isequal(requestedColor,color), requestedColor = []; end
                obj.Project.addLabel(strtrim(string(params.Name)), ...
                    ID=strtrim(string(params.ID)), ...
                    Hotkey=lower(strtrim(string(params.Hotkey))), ...
                    Color=requestedColor);
            else
                obj.Project.editLabel(labelID, ...
                    Name=strtrim(string(params.Name)), ...
                    ID=strtrim(string(params.ID)), ...
                    Hotkey=lower(strtrim(string(params.Hotkey))), ...
                    Color=params.Color);
            end
        end

        function deleteLabel(obj,labelID,parent)
        %DELETELABEL Confirm removal and return affected objects to Unlabeled.

            if nargin < 3
                parent = obj.Fig;
            end

            label = obj.Project.Labels.getByID(labelID);

            if isempty(label)
                error('oops:app:UnknownLabel','The selected label no longer exists.');
            end

            answer = uiconfirm(parent, ...
                "Objects using this label will be reassigned to Unlabeled.", ...
                "Delete " + label.Name + "?", ...
                'Options',{'Delete','Cancel'},'DefaultOption','Cancel', ...
                'CancelOption','Cancel','Icon','warning');

            if strcmp(answer,'Delete')
                obj.Project.removeLabel(labelID);
            end
        end

        function mergeSelectedLabels(obj)
        %MERGESELECTEDLABELS Replace checked user labels with one new label.

            nodes = obj.LabelsTree.CheckedNodes;
            ids = string({nodes.NodeData});
            ids(ids == "unlabeled") = [];

            if numel(ids) < 2
                return;
            end

            number = numel(obj.Project.Labels.labels());
            name = "Merged label " + number;
            id = "merged-label-" + number;

            while ~obj.labelIDAvailable(id,"") || ~obj.labelNameAvailable(name,"")
                number = number+1;
                name = "Merged label " + number;
                id = "merged-label-" + number;
            end

            colors = zeros(numel(ids),3);

            for k = 1:numel(ids)
                colors(k,:) = obj.Project.Labels.getByID(ids(k)).Color;
            end

            params = matlabx.app.ParamsDialog.prompt('Merge selected labels', ...
                {'Name','Name','string',name, ...
                    @(value) obj.labelNameAvailable(value,""), ...
                    'Name must be nonempty and unique.'}, ...
                {'ID','ID','string',id, ...
                    @(value) obj.labelIDAvailable(value,""), ...
                    'ID must be nonempty and unique.'}, ...
                {'Hotkey','Hotkey','string',obj.nextLabelHotkey(), ...
                    @(value) obj.labelHotkeyAvailable(value,""), ...
                    'Hotkey must be one unique alphanumeric character.'}, ...
                {'Color','Color','color',mean(colors,1)},Owner=obj.Fig);
            obj.focusWindow();

            if isempty(params)
                return;
            end

            obj.Project.mergeLabels(ids,strtrim(string(params.Name)), ...
                ID=strtrim(string(params.ID)), ...
                Hotkey=lower(strtrim(string(params.Hotkey))), ...
                Color=params.Color);
        end

        function selectObjectsWithLabel(obj,labelID)
        %SELECTOBJECTSWITHLABEL Add every matching object to its image selection.

            images = obj.projectImages();
            selections = cell(numel(images),1);

            for k = 1:numel(images)
                image = images(k);
                matches = image.Objects([image.Objects.LabelID] == labelID);
                selections{k} = unique([image.SelectedObjectIDs; ...
                    oops.model.internal.ids(matches)],'stable');
            end

            obj.runObjectBatch( ...
                @() obj.setObjectSelectionsByImage(images,selections),"Selection");
        end

        function applyLabelToSelection(obj,labelID)
        %APPLYLABELTOSELECTION Apply one label across all remembered selections.

            images = obj.projectImages();
            ids = arrayfun(@(image) image.SelectedObjectIDs,images, ...
                'UniformOutput',false);
            obj.runObjectBatch( ...
                @() obj.setObjectLabelsByImage(images,ids,labelID),"Labels");
        end

        function deleteObjectsWithLabel(obj,labelID)
        %DELETEOBJECTSWITHLABEL Delete every project object using one label.

            images = obj.projectImages();
            ids = cell(numel(images),1);

            for k = 1:numel(images)
                matches = images(k).Objects([images(k).Objects.LabelID] == labelID);
                ids{k} = oops.model.internal.ids(matches);
            end

            obj.runObjectBatch( ...
                @() obj.removeObjectsByImage(images,ids),"Objects");
        end

        function applyObjectSelectionAction(obj,action,scope)
        %APPLYOBJECTSELECTIONACTION Mutate selections within one model scope.

            images = obj.objectScopeImages(scope);
            ids = cell(numel(images),1);

            for k = 1:numel(images)
                image = images(k);
                allIDs = oops.model.internal.ids(image.Objects);

                switch action
                    case "Select"
                        ids{k} = allIDs;
                    case "Clear"
                        ids{k} = strings(0,1);
                    case "Invert"
                        ids{k} = allIDs( ...
                            ~ismember(allIDs,image.SelectedObjectIDs));
                    case "Delete"
                        ids{k} = image.SelectedObjectIDs;
                end
            end

            if action == "Delete"
                count = sum(cellfun(@numel,ids));
                if count == 0
                    return;
                end

                answer = uiconfirm(obj.Fig,sprintf('Delete %d objects?',count), ...
                    'Delete selected objects','Options',{'Delete','Cancel'}, ...
                    'DefaultOption','Cancel','CancelOption','Cancel','Icon','warning');
                if ~strcmp(answer,'Delete')
                    return;
                end

                obj.runObjectBatch( ...
                    @() obj.removeObjectsByImage(images,ids),"Objects");
            else
                obj.runObjectBatch( ...
                    @() obj.setObjectSelectionsByImage(images,ids),"Selection");
            end
        end

        function selectByProperty(obj)
        %SELECTBYPROPERTY Add objects matching an AND filter set to selection.

            filters = oops.app.objectFilterDialog(obj.Fig,obj.Project);
            obj.focusWindow();

            if isempty(filters)
                return;
            end

            [images,ids,count] = obj.objectsMatchingFilters(filters);
            added = 0;
            selections = cell(numel(images),1);

            for k = 1:numel(images)
                old = images(k).SelectedObjectIDs;
                selections{k} = unique([old;ids{k}],'stable');
                added = added + numel(selections{k})-numel(old);
            end

            obj.runObjectBatch( ...
                @() obj.setObjectSelectionsByImage(images,selections),"Selection");

            uialert(obj.Fig,sprintf('%d objects were added to the selection.',added), ...
                'Object selection','Icon','info');
            oops.Log.INFO(sprintf('Property filters matched %d objects; %d were newly selected.', ...
                count,added));
        end

        function clusterObjects(obj)
        %CLUSTEROBJECTS Preview a partition and apply its exact assignments.

            project = obj.Project;
            result = oops.app.objectClusteringDialog(project, ...
                @(scope,features) obj.collectClusteringData(scope,features));
            obj.focusWindow();
            if isempty(result) || isempty(obj.Project) || obj.Project ~= project
                return;
            end

            images = obj.projectImages();
            [found, index] = ismember(obj.objectIDsByImage(images),result.ObjectIDs);
            if nnz(found) ~= numel(result.ObjectIDs)
                error('oops:app:StaleClustering','Objects changed after the clustering preview.');
            end

            obj.runObjectBatch(@() obj.applyClusterLabels(images,result,index),"LabelRegistry");
            oops.Log.INFO(sprintf('Labeled %d objects in %d k-means clusters (%d excluded).', ...
                numel(result.ObjectIDs),result.K,nnz(~result.Eligible)));
        end

        function ids = objectIDsByImage(~,images)
        %OBJECTIDSBYIMAGE Flatten object IDs in image and object order.

            byImage = arrayfun(@(image) oops.model.internal.ids(image.Objects), ...
                images,'UniformOutput',false);
            ids = vertcat(byImage{:});
        end

        function [values,ids,groups] = collectClusteringData(obj,scope,features)
        %COLLECTCLUSTERINGDATA Gather scalar measurements and aligned object IDs.

            switch scope
                case "Active group"
                    images = obj.objectScopeImages("Group");
                case "Active image"
                    images = obj.objectScopeImages("Image");
                otherwise
                    images = obj.projectImages();
            end

            byImage = cell(numel(images),1);
            groupNames = cell(numel(images),1);
            for k = 1:numel(images)
                image = images(k);
                members = image.Objects(:);
                if scope == "Checked objects"
                    members = members(ismember(oops.model.internal.ids(members), ...
                        image.SelectedObjectIDs));
                end
                byImage{k} = members;
                groupNames{k} = repmat(image.Parent.Name,numel(members),1);
            end
            members = vertcat(oops.model.Object.empty(0,1),byImage{:});
            groups = vertcat(strings(0,1),groupNames{:});
            ids = oops.model.internal.ids(members);
            values = NaN(numel(members),numel(features));
            for k = 1:numel(features)
                values(:,k) = obj.objectValues(members,features(k));
            end
        end

        function applyClusterLabels(obj,images,result,index)
        %APPLYCLUSTERLABELS Preserve existing labels and update one batch per label and image.

            obj.ApplyingLabelRegistryBatch = true;
            restore = onCleanup(@() obj.endLabelRegistryBatch());
            labels = obj.Project.Labels.labels();
            names = string({labels.Name});
            labelIDs = strings(result.K,1);
            for k = 1:result.K
                base = "Cluster " + k;
                name = base;
                suffix = 2;
                while any(strcmpi(name,names))
                    name = base + " (" + suffix + ")";
                    suffix = suffix+1;
                end
                labelIDs(k) = obj.Project.addLabel(name);
                names(end+1) = name;
            end

            offset = 0;
            for k = 1:numel(images)
                count = numel(images(k).Objects);
                rows = index(offset+(1:count));
                rows = rows(rows > 0);
                clusters = result.Assignments(rows);
                for cluster = reshape(unique(clusters),1,[])
                    images(k).setObjectLabels(result.ObjectIDs(rows(clusters == cluster)), ...
                        labelIDs(cluster));
                end
                offset = offset+count;
            end
        end

        function endLabelRegistryBatch(obj)
            obj.ApplyingLabelRegistryBatch = false;
        end

        function labelSelectedObjects(obj)
        %LABELSELECTEDOBJECTS Apply one label to checked objects across the project.

            images = obj.projectImages();
            ids = arrayfun(@(image) image.SelectedObjectIDs,images,'UniformOutput',false);
            if ~any(~cellfun(@isempty,ids))
                uialert(obj.Fig,'No objects are selected.','Label selected objects','Icon','info');
                return;
            end

            labelID = obj.chooseObjectLabel();
            if labelID ~= ""
                obj.runObjectBatch( ...
                    @() obj.setObjectLabelsByImage(images,ids,labelID),"Labels");
            end
        end

        function labelID = chooseObjectLabel(obj)
        %CHOOSEOBJECTLABEL Prompt for an existing label and return its stable ID.

            labels = obj.Project.Labels.labels();
            names = [labels.Name];
            params = matlabx.app.ParamsDialog.prompt('Choose object label', ...
                {'Label','Label','choice',names(1),cellstr(names)},Owner=obj.Fig);
            obj.focusWindow();

            labelID = "";
            if ~isempty(params)
                labelID = labels(names == string(params.Label)).ID;
            end
        end

        function labelByProperty(obj)
        %LABELBYPROPERTY Apply an existing or new label to filtered objects.

            filters = oops.app.objectFilterDialog(obj.Fig,obj.Project);
            obj.focusWindow();

            if isempty(filters)
                return;
            end

            [images,ids,count] = obj.objectsMatchingFilters(filters);

            if count == 0
                uialert(obj.Fig,'No objects matched the specified filters.', ...
                    'Label by property','Icon','info');
                return;
            end

            choice = uiconfirm(obj.Fig,'Choose how to supply the target label.', ...
                'Label matching objects','Options',{'Existing label','New label','Cancel'}, ...
                'DefaultOption','Existing label','CancelOption','Cancel');

            if strcmp(choice,'Cancel')
                return;
            elseif strcmp(choice,'New label')
                before = obj.Project.Labels.ids();
                obj.promptLabel();
                created = setdiff(obj.Project.Labels.ids(),before,'stable');

                if isempty(created)
                    return;
                end

                labelID = created(1);
            else
                labelID = obj.chooseObjectLabel();
                if labelID == ""
                    return;
                end
            end

            obj.runObjectBatch( ...
                @() obj.setObjectLabelsByImage(images,ids,labelID),"Labels");

            uialert(obj.Fig,sprintf('%d objects were labeled.',count), ...
                'Label by property','Icon','info');
        end

        function deleteByProperty(obj)
        %DELETEBYPROPERTY Confirm and delete every object matching filters.

            filters = oops.app.objectFilterDialog(obj.Fig,obj.Project);
            obj.focusWindow();

            if isempty(filters)
                return;
            end

            [images,ids,count] = obj.objectsMatchingFilters(filters);

            if count == 0
                uialert(obj.Fig,'No objects matched the specified filters.', ...
                    'Delete by property','Icon','info');
                return;
            end

            answer = uiconfirm(obj.Fig,sprintf('Delete %d matching objects?',count), ...
                'Delete by property','Options',{'Delete','Cancel'}, ...
                'DefaultOption','Cancel','CancelOption','Cancel','Icon','warning');

            if strcmp(answer,'Delete')
                obj.runObjectBatch( ...
                    @() obj.removeObjectsByImage(images,ids),"Objects");
            end
        end

        function runObjectBatch(obj,operation,kind)
        %RUNOBJECTBATCH Suppress per-image responses and refresh once by mutation kind.

            arguments
                obj
                operation (1,1) function_handle
                kind (1,1) string {mustBeMember(kind,["Selection","Labels","LabelRegistry","Objects"])}
            end

            previous = obj.Processing;
            obj.Processing = true;
            guard = onCleanup(@() obj.finishObjectBatch(previous,kind));
            operation();
        end

        function finishObjectBatch(obj,previous,kind)
        %FINISHOBJECTBATCH Restore callbacks and apply the deferred UI response.

            if kind == "Objects"
                try
                    obj.reconcileActive();
                    names = [obj.Settings.View.LeftSource,obj.Settings.View.RightSource];
                    obj.ViewerKeys(names == "Mask") = "";
                    obj.ObjectViewerKey = "";
                catch ME
                    oops.Log.EXCEPTION(ME);
                end
            end

            obj.Processing = previous;

            if previous
                return;
            end

            try
                switch kind
                    case "Selection"
                        obj.refreshNavigation();
                        obj.syncOverlayState();
                    case {"Labels","LabelRegistry"}
                        if kind == "LabelRegistry"
                            obj.refreshLabels();
                        end
                        obj.refreshSummary();

                        if any(ismember([obj.Settings.View.LeftSource, ...
                                obj.Settings.View.RightSource], ...
                                ["Scatterplot","Swarmplot","PolarHistogram"]))
                            obj.refreshPlots();
                        end

                        obj.refreshOverlayAppearance();

                        if obj.Settings.View.RightSource == "Objects"
                            obj.refreshObjectViewerOverlays();
                        end
                    case "Objects"
                        obj.refreshSummary();
                        obj.refreshNavigation();

                        if any(ismember([obj.Settings.View.LeftSource, ...
                                obj.Settings.View.RightSource], ...
                                ["Scatterplot","Swarmplot","PolarHistogram"]))
                            obj.refreshPlots();
                        end

                        obj.refreshViewers(false,false);
                end
            catch ME
                oops.Log.EXCEPTION(ME);
            end
        end

        function setObjectSelectionsByImage(~,images,ids)
        %SETOBJECTSELECTIONSBYIMAGE Apply one prepared selection per image.

            for k = 1:numel(images)
                images(k).setSelectedObjects(ids{k});
            end
        end

        function setObjectLabelsByImage(~,images,ids,labelID)
        %SETOBJECTLABELSBYIMAGE Apply one label to prepared memberships by image.

            for k = 1:numel(images)
                images(k).setObjectLabels(ids{k},labelID);
            end
        end

        function removeObjectsByImage(~,images,ids)
        %REMOVEOBJECTSBYIMAGE Remove prepared object memberships from each image.

            for k = 1:numel(images)
                images(k).removeObjects(ids{k});
            end
        end

        function [images,ids,count] = objectsMatchingFilters(obj,filters)
        %OBJECTSMATCHINGFILTERS Group matching object IDs by parent image.

            images = obj.projectImages();
            ids = cell(numel(images),1);
            count = 0;

            for k = 1:numel(images)
                objects = images(k).Objects;
                keep = true(numel(objects),1);

                for j = 1:numel(filters)
                    values = obj.objectValues(objects,filters(j).Property);

                    switch filters(j).Operator
                        case ">",  match = values > filters(j).Value;
                        case ">=", match = values >= filters(j).Value;
                        case "==", match = values == filters(j).Value;
                        case "~=", match = values ~= filters(j).Value;
                        case "<=", match = values <= filters(j).Value;
                        case "<",  match = values < filters(j).Value;
                    end

                    keep = keep & match;
                end

                ids{k} = oops.model.internal.ids(objects(keep));
                count = count + numel(ids{k});
            end
        end

        function images = objectScopeImages(obj,scope)
        %OBJECTSCOPEIMAGES Resolve project, group, or image command scope.

            switch scope
                case "Project"
                    images = obj.projectImages();
                case "Group"
                    group = obj.Project.ActiveGroup;
                    if isempty(group), images = oops.model.Image.empty(0,1); else, images = group.Images; end
                case "Image"
                    images = obj.Project.ActiveImage;
            end
        end

        function images = projectImages(obj)
        %PROJECTIMAGES Flatten project images without changing hierarchy order.

            images = oops.model.Image.empty(0,1);

            for group = reshape(obj.Project.Groups,1,[])
                images = [images;group.Images(:)]; %#ok<AGROW>
            end
        end

        function tf = labelNameAvailable(obj,value,ownerID)
        %LABELNAMEAVAILABLE Validate a visible name against every other label.

            value = lower(strtrim(string(value)));
            labels = obj.Project.Labels.labels();
            tf = strlength(value) > 0;

            for k = 1:numel(labels)

                if lower(labels(k).ID) ~= lower(ownerID) && ...
                        lower(strtrim(labels(k).Name)) == value
                    tf = false;
                    return;
                end

            end
        end

        function tf = labelIDAvailable(obj,value,ownerID)
        %LABELIDAVAILABLE Validate a stable ID, preserving the fallback identity.

            value = lower(strtrim(string(value)));
            ownerID = lower(string(ownerID));
            ids = lower(obj.Project.Labels.ids());
            tf = strlength(value) > 0 && ~any(ids(ids ~= ownerID) == value);

            if ownerID == "unlabeled"
                tf = tf && value == "unlabeled";
            end
        end

        function tf = labelHotkeyAvailable(obj,value,ownerID)
        %LABELHOTKEYAVAILABLE Require one unused alphanumeric shortcut.

            value = lower(strtrim(string(value)));
            labels = obj.Project.Labels.labels();
            tf = strlength(value) == 1 && isstrprop(char(value),'alphanum');

            for k = 1:numel(labels)

                if lower(labels(k).ID) ~= lower(ownerID) && labels(k).Hotkey == value
                    tf = false;
                    return;
                end

            end
        end

        function key = nextLabelHotkey(obj)
        %NEXTLABELHOTKEY Choose the first unused digit or letter for a new label.

            candidates = [string(1:9),string(char('a':'z')')'];
            used = lower(obj.Project.Labels.hotkeys());
            available = candidates(~ismember(candidates,used));

            if isempty(available)
                key = "";
            else
                key = available(1);
            end
        end

        function chooseFiles(obj)
        %CHOOSEFILES Delegate image reading to the programmatic import entry point.

            % Selected input filenames and directory, or zero filenames on cancellation.
            [files,folder] = matlabx.image.io.uigetimagefile([], ...
                'Select four-angle inputs',char(obj.Settings.IO.DefaultFolder),MultiSelect='on');
            % Native file dialogs can leave MATLAB behind other windows. Raise
            % this figure on return, including cancellation, and after loading.
            obj.focusWindow();

            % Cleanup guard returning focus to the visible GUI after loading completes.
            cleanupFocus = onCleanup(@() obj.focusWindow()); %#ok<NASGU>

            if isequal(files,0)
                return;
            end

            obj.Settings.IO.DefaultFolder = string(folder);
            obj.addFiles(fullfile(folder,string(files)));
        end

        function editGUIStyle(obj,custom)
        %EDITGUISTYLE Preview a style draft and commit it after the editor closes.

            restore = onCleanup(@() obj.applyGUIStyle(obj.Settings.GUIStyle));
            selected = oops.app.guiStyleDialog(obj.Settings.GUIStyle, ...
                @(draft) obj.applyGUIStyle(draft),custom);
            if ~isempty(selected)
                obj.commitGUIStyle(selected);
            end
        end

        function selectGUITheme(obj,id)
        %SELECTGUITHEME Resolve the current palette for the selected menu item.

            presets = oops.config.themes.Preset.catalog();
            preset = presets([presets.ID] == id);
            obj.commitGUIStyle(preset.Palette);
        end

        function commitGUIStyle(obj,palette)
        %COMMITGUISTYLE Store the complete palette and refresh once.
            obj.ApplyingGUITheme = true;
            finish = onCleanup(@() obj.finishGUITheme());
            obj.Settings.GUIStyle.fromStruct(palette);
        end

        function finishGUITheme(obj)
        %FINISHGUITHEME Release the batch guard and refresh the committed appearance.

            obj.ApplyingGUITheme = false;
            obj.applyGUIStyle(obj.Settings.GUIStyle);
            obj.refreshGUIThemeMenu();
        end

        function refreshGUIThemeMenu(obj)
        %REFRESHGUITHEMEMENU Derive the check mark from the committed palette.
            if ~isfield(obj.MenuUI,'GUITheme'), return; end
            id = oops.config.themes.Preset.match(obj.Settings.GUIStyle.toStruct(), ...
                oops.config.themes.Preset.catalog());
            for item = reshape(obj.MenuUI.GUITheme.Children,1,[])
                if isstring(item.UserData)
                    item.Checked = matlab.lang.OnOffSwitchState(item.UserData == id);
                end
            end
        end

        function applyGUIStyle(obj,style)
        %APPLYGUISTYLE Update the existing surfaces without rebuilding viewers.

            obj.SwarmRenderer.DialogStyle = obj.Settings.GUIStyle;
            theme = oops.config.themes.Preset.sharedTheme(style);
            matlabx.ui.themes.applyControls(obj.Fig,theme);
            matlabx.ui.themes.associate(obj.Fig,theme);
            if string(obj.Fig.Theme.BaseColorStyle) ~= style.MATLABTheme
                obj.Fig.Theme = style.MATLABTheme;
            end
            obj.Fig.Color = style.BackgroundColor;
            set([obj.Grid,obj.CenterPane,obj.ObjectViewerGrid,obj.ObjectPlotGrid], ...
                'BackgroundColor',style.BorderColor);
            obj.LeftPane.BackgroundColor = style.LeftPaneBackgroundColor;
            obj.RightPane.BackgroundColor = style.RightPaneBackgroundColor;
            set(findall(obj.ObjectNavigationGrid,'-isa','matlab.ui.container.GridLayout'), ...
                'BackgroundColor',style.BorderColor);
            obj.ObjectNavigationGrid.BackgroundColor = style.RightPaneBackgroundColor;
            obj.Footer.BackgroundColor = style.FooterBackgroundColor;
            set(findall(obj.Footer,'-isa','matlab.ui.container.GridLayout'), ...
                'BackgroundColor',style.FooterBackgroundColor);
            set(findall(obj.Footer,'-isa','matlab.ui.control.Label'), ...
                'FontColor',style.FooterFontColor);
            oops.app.styleControls(obj.ObjectNavigationGrid,style);
            for direction = ["up","down"]
                button = findobj(obj.ObjectNavigationGrid,'Tag',"oops.objectChevron."+direction);
                if ~isempty(button)
                    button.Icon = char(matlabx.ui.icon.get(Shape="chevron", ...
                        Direction=direction,Color=style.ButtonFontColor));
                end
            end

            trash = findobj(obj.ObjectNavigationGrid,'Tag','oops.objectTrash');
            if ~isempty(trash), trash.Icon = obj.objectTrashIcon(style); end

            panels = [obj.ViewerPanels(:);obj.ObjectViewerPanels(:); ...
                obj.ObjectPlotPanels(:);obj.LogTextArea.Parent.Parent];
            for panel = reshape(panels,1,[])
                panel.BackgroundColor = style.PanelTitleBackgroundColor;
                panel.ForegroundColor = style.PanelTitleFontColor;
                panel.Children.BackgroundColor = style.PanelBackgroundColor;
            end
            obj.LogTextArea.Parent.BackgroundColor = style.LogBackgroundColor;
            set(obj.LogTextArea,BackgroundColor=style.LogBackgroundColor,FontColor=style.LogFontColor);

            obj.SettingsAccordion.BackgroundColor = style.LeftPaneBackgroundColor;
            for item = reshape(obj.SettingsAccordion.Items,1,[])
                item.TitleBackgroundColor = style.AccordionTitleBackgroundColor;
                item.HoverTitleBackgroundColor = style.AccordionHoverTitleBackgroundColor;
                item.FontColor = style.AccordionTitleFontColor;
                item.CollapsedTitleFontColor = style.AccordionCollapsedTitleFontColor;
                item.CollapsedChevronColor = style.AccordionCollapsedTitleFontColor;
                item.ExpandedChevronColor = style.AccordionTitleFontColor;
                item.PaneBackgroundColor = style.AccordionPaneBackgroundColor;
                item.BorderColor = style.BorderColor;
                oops.app.styleControls(item.Pane,style,style.AccordionPaneBackgroundColor);
            end
        end

        function loadSettings(obj)
        %LOADSETTINGS Apply saved defaults to the existing root, retaining subscriptions.

            % Settings tree loaded temporarily before copying values into the existing root.
            loaded = oops.config.Settings.load();

            % Cleanup guard releasing the temporary refresh/processing state.
            cleaner = onCleanup(@() delete(loaded));
            obj.Settings.fromStruct(loaded.toStruct());
            obj.applyGUIStyle(obj.Settings.GUIStyle);
            obj.refreshGUIThemeMenu();
            if ~isempty(obj.Project)
                obj.PanelContentNames(:) = "";
                obj.refreshViewers(false);
            end
        end

        function runCallback(obj,callback)
        %RUNCALLBACK Catch UI-boundary errors and forward their exception to the facade.

            if obj.Closing
                return;
            end

            try
                callback();
            catch ME
                oops.Log.EXCEPTION(ME);

                if ~isempty(obj.Fig) && isvalid(obj.Fig) && strcmp(obj.Fig.Visible,'on')
                    uialert(obj.Fig,ME.message,'OOPS');
                end

            end
        end

        function endRefresh(obj)
        %ENDREFRESH Release the navigation guard even after a callback fails.

            obj.Refreshing = false;
        end

        function restoreRefreshing(obj,value)
        %RESTOREREFRESHING Restore a nested UI-synchronization guard.

            obj.Refreshing = value;
        end

        function endResize(obj)
        %ENDRESIZE Release the resize guard even after a layout error.

            obj.Resizing = false;
        end

        function endViewerDisplaySync(obj)
        %ENDVIEWERDISPLAYSYNC Re-enable persistence after programmatic viewer updates.

            obj.SyncingViewerDisplay = false;
        end

    end
end

function lines = runtimeStatusLines(status)
%RUNTIMESTATUSLINES Format cache diagnostics without rich table markup.

cache = status.Cache;
lines = [ ...
    "CACHE BUDGETS AND OCCUPANCY"
    cacheLine("Raw input",cache.RawInputMiB,cache.RawInputLimitMiB)
    cacheLine("Corrected stacks",cache.CorrectedStackMiB,cache.CorrectedStackLimitMiB)
    sprintf('Pinned object-view corrected stack: %.3f MiB', ...
        cache.PinnedCorrectedStackMiB)
    cacheLine("Normalized calibrations",cache.CalibrationMiB,cache.CalibrationLimitMiB)
    cacheLine("Auxiliary sources",0,cache.AuxiliaryLimitMiB)
    ""
    "IMAGE RESIDENCY"];

images = status.Images;

if isempty(images)
    lines(end+1,1) = "No images.";
else

    for k = 1:height(images)
        lines(end+1,1) = ""; %#ok<AGROW>
        lines(end+1,1) = "[" + images.Group(k) + "] " + images.Image(k); %#ok<AGROW>
        lines(end+1,1) = sprintf( ...
            '  Disposable: raw loaded=%s (%.3f MiB); corrected cached=%s (%.3f MiB)', ...
            yesNo(images.RawLoaded(k)),images.RawMiB(k), ...
            yesNo(images.CorrectedCached(k)),images.CorrectedMiB(k)); %#ok<AGROW>
        lines(end+1,1) = sprintf( ...
            ['  Model outputs: average=%.3f; enhanced=%.3f; mask=%.3f; ' ...
            'order=%.3f; azimuth=%.3f MiB'], ...
            images.AverageMiB(k),images.EnhancedMiB(k),images.MaskMiB(k), ...
            images.OrderMiB(k),images.AzimuthMiB(k)); %#ok<AGROW>
        lines(end+1,1) = sprintf( ...
            '  Auxiliary: %d loaded source(s), %.3f MiB; total resident=%.3f MiB', ...
            images.AuxiliarySourcesLoaded(k),images.AuxiliaryMiB(k), ...
            images.TotalMiB(k)); %#ok<AGROW>
    end
end

lines(end+1:end+2,1) = ["";"NORMALIZED CALIBRATIONS"];
calibrations = status.Calibrations;

if isempty(calibrations)
    lines(end+1,1) = "No normalized calibration responses are cached.";
else

    for k = 1:height(calibrations)
        lines(end+1,1) = sprintf('  %.3f MiB  %s', ...
            calibrations.MiB(k),calibrations.Key(k)); %#ok<AGROW>
    end
end
end

function line = cacheLine(name,used,limit)
%CACHELINE Format one current-occupancy and configured-limit pair.

if isinf(limit)
    limitText = "unlimited";
else
    limitText = sprintf('%.3f MiB',limit);
end

line = sprintf('  %-24s %9.3f MiB / %s',name,used,limitText);
end

function value = yesNo(tf)
%YESNO Format one scalar logical for compact diagnostic text.

if tf
    value = 'yes';
else
    value = 'no';
end
end

function logDebugElapsed(operation,started)
%LOGDEBUGELAPSED Report completion time from an exception-safe cleanup.

oops.Log.DEBUG(sprintf('%s in %.3f s.',operation,toc(started)));
end

function plan = defaultPrimaryChannelPlan(inputs,imageNames,registry)
%DEFAULTPRIMARYCHANNELPLAN Map hidden/programmatic imports without UI prompts.

plan = repmat(struct( ...
    'Input',matlabx.image.Image5D.empty(0,1), ...
    'ImageName',"",'ChannelName',"",'ChannelColor',[0 0 0]), ...
    numel(inputs),1);

for k = 1:numel(inputs)
    locations = oops.io.fourAngleLocations(inputs(k));
    component = inputs(k).getComponent(locations(1,1));
    name = strtrim(string(component.Name));

    if name == ""
        name = "Primary channel";
    end

    definition = registry.findByName(name);

    if isempty(definition)
        colorName = oops.render.canonicalComponentColor(component.Color);

        if colorName == ""
            colorName = "gray";
        end

        [~,color] = matlabx.image.normalizeComponentColor(colorName);
    else
        name = definition.Name;
        color = definition.Color;
    end

    plan(k) = struct( ...
        'Input',inputs(k), ...
        'ImageName',imageNames(k), ...
        'ChannelName',name, ...
        'ChannelColor',color);
end
end

function closeProgressDialog(progress)
%CLOSEPROGRESSDIALOG Release a dialog without masking an operation's exception.

    if ~isempty(progress) && isvalid(progress)
        close(progress);
    end

end
