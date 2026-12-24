% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function fig = launch(options)
%LAUNCH Assemble the HTML app and start its controller.

    arguments
        options.Project oops.model.Project = oops.model.Project.empty()
        options.File (1,1) string = ""
        options.Visible (1,1) matlab.lang.OnOffSwitchState = "on"
    end
    oops.setup.setupSearchPath();

    % Compare the stored installation setup version with the version required by this release.
    currentSetup = oops.Preferences.get("SetupVersion","0.0.0");

    if oops.Version.compare(currentSetup,oops.Info.RequiredSetupVersion) < 0
        oops.setup.run(UI=false);
        oops.Preferences.set("SetupVersion",oops.Info.RequiredSetupVersion);
    else
        oops.setup.matlabx(UI=false);
    end

    % A supplied model remains owned by the caller. A project read from disk belongs to the new
    % session.
    project = options.Project;

    if ~isempty(project) && options.File ~= ""
        error('oops:html:ConflictingProject','Supply a project or a project file.');
    end

    % Record ownership before reading a file so startup cleanup knows which project it can delete.
    ownsProject = isempty(project);

    % Use empty handles until allocations succeed so the catch block can safely clean up a
    % partially assembled window.
    appSettings = oops.config.Settings.empty();
    fig = matlab.ui.Figure.empty();

    try
        % Load an explicitly requested project before assembling the window so its theme
        % determines the initial appearance.
        if options.File ~= ""
            project = oops.io.project.load(options.File);
        end

        % Read the preferences used by the app when it has no project or creates a project.
        appSettings = oops.config.Settings.load();

        % Start with the app defaults and use the project settings if one is available.
        settings = appSettings;

        if ~isempty(project), settings = project.Settings; end
        % Resolve the shared MATLABX roles once and apply them to both the figure and the bundled
        % HTML.
        theme = settings.Theme.resolve();

        % Build inline HTML and the menu catalog shared by the startup script and controller.
        [source,catalog] = buildDocument(theme);

        fig = uifigure(Name="OOPS Workspace",Tag=oops.Info.MainFigureTag, ...
            Position=[100 100 1450 850],Visible="off");
        matlabx.ui.themes.applyWindow(fig,theme);

        % Fill the entire figure with a single HTML component; CSS handles the layout inside it.
        grid = uigridlayout(fig,[1 1],Padding=0,RowHeight={'1x'},ColumnWidth={'1x'});

        % Create the bridge before setting HTMLSource. The controller registers callbacks and
        % initial Data before JavaScript can send its ready event.
        browser = uihtml(grid);
        oops.app.html.controller(fig,browser,project,appSettings,ownsProject,catalog);
        browser.HTMLSource = source;
        oops.app.window.centerDialog(fig);
        fig.Visible = options.Visible;

        if fig.Visible == "on", fig.WindowState = "maximized"; end
    catch exception
        if ~isempty(fig) && isvalid(fig), delete(fig); end
        if ~isempty(appSettings) && isvalid(appSettings), delete(appSettings); end
        if ownsProject && ~isempty(project) && isvalid(project), delete(project); end
        rethrow(exception);
    end
end

function [source,catalog] = buildDocument(theme)
%BUILDDOCUMENT Assemble the shared shell, OOPS assets, and menu catalogs.

    recentLimit = 10;

    % Find the CSS and JavaScript beside this package so launch works from any MATLAB folder.
    assetFolder = fullfile(fileparts(mfilename('fullpath')),'assets');

    % Read the preset names that become commands in the View menu.
    definitions = oops.app.html.viewPresets();

    % Reduce the theme catalog to the IDs and labels that the browser menu needs.
    themes = matlabx.ui.themes.Registry.catalog();
    themeItems = arrayfun(@(item) struct('ID',item.ID,'Name',item.Name),themes);

    % Build name/category pairs for the LUT picker. A map name can occur in more than one
    % category.
    luts = struct('Name',{},'Category',{});

    for category = reshape(string(matlabx.colors.maps.Registry.categories()),1,[])
        for name = reshape(matlabx.colors.maps.Registry.names(category),1,[])
            luts(end+1) = struct('Name',name,'Category',category); %#ok<AGROW>
        end
    end

    % Use the same canonical component color names as the OOPS import mapping controls.
    colors = matlabx.image.componentColorNames();
    catalog = struct('Presets',{cellstr([definitions.Name])},'Themes',themeItems, ...
        'LUTs',luts,'Colors',{cellstr(colors)},'RecentProjectLimit',recentLimit);
    styles = string(fileread(fullfile(assetFolder,'workspace.css'))) + newline + ...
        string(fileread(fullfile(assetFolder,'channelImport.css')));
    % Seed the browser catalog before loading scripts in dependency order.
    script = "const workspaceCatalog = " + string(jsonencode(catalog)) + ";";

    for asset = ["popovers","treeActions","collectionTree","displayPanel","settingsPanel","segmentationPanel","collectionManager","channelImport", ...
            "objectGallery","settingsDialog","recipeDialog","clusteringDialog", ...
            "menuDialogs","workspaceDialogs","frameRenderer","workspace"]
        script = script + newline + string(fileread(fullfile(assetFolder,asset+".js")));
    end

    % Read the main HTML and insert the channel importer template before bundling the shared
    % assets.
    markup = string(fileread(fullfile(assetFolder,'workspace.html')));
    importTemplate = string(fileread(fullfile(assetFolder,'channelImport.html')));
    markup = replace(markup,"</body>",importTemplate+newline+"</body>");
    source = matlabx.ui.html.document(markup,Styles=styles,Scripts=script,IncludePlotly=true,Theme=theme);
end
