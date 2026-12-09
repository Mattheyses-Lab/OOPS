function result = objectClusteringDialog(project,collectData)
%OBJECTCLUSTERINGDIALOG Preview a fit before applying cluster labels.

    style = project.Settings.GUIStyle;
    result = [];
    preview = [];
    running = false;
    background = style.DialogBackgroundColor;
    paneColor = style.DialogContentBackgroundColor;
    controlColor = [.3 .3 .3];
    textColor = [.9 .9 .9];
    names = oops.model.ObjectMeasurements.plottableNames(project);
    % Directional means wrap at the axial boundary. Dispersion remains usable.
    names = names(~ismember(names,["AzimuthMean","MidlineRelativeAzimuthMean", ...
        "NormalRelativeAzimuthMean","MidlineOrientationMean"]));
    labels = oops.model.ObjectMeasurements.labels(names,project);
    dialog = uifigure(Theme=style.MATLABTheme,Name="Label using k-means",WindowStyle="modal",Visible="off", ...
        Position=[100 100 760 455],Color=background,CloseRequestFcn=@cancel);
    cleanup = onCleanup(@() closeDialog(dialog));
    root = uigridlayout(dialog,[2 1],RowHeight={'1x','fit'}, ...
        Padding=5,RowSpacing=5,BackgroundColor=background);
    tabs = uitabgroup(root);
    dataTab = uitab(tabs,Title="Data",BackgroundColor=paneColor);
    optionsTab = uitab(tabs,Title="Clustering",BackgroundColor=paneColor);
    resultsTab = uitab(tabs,Title="Results",BackgroundColor=paneColor);

    dataPane = uigridlayout(dataTab,[3 2],RowHeight={23,23,'1x'}, ...
        ColumnWidth={115,'1x'},Padding=5,RowSpacing=5,BackgroundColor=paneColor);
    caption(dataPane,1,"Object scope");
    scope = dropdown(dataPane,1,["Project","Active group","Active image","Checked objects"]);
    caption(dataPane,2,"Measurements");
    variables = uitree(dataPane,'checkbox',BackgroundColor=style.TreeBackgroundColor, ...
        FontColor=style.TreeFontColor);
    variables.Layout.Row = 3;
    variables.Layout.Column = [1 2];
    nodes = gobjects(1,numel(names));
    for k = 1:numel(names)
        nodes(k) = uitreenode(variables,Text=labels(k));
    end
    variables.CheckedNodes = nodes(1);
    variables.CheckedNodesChangedFcn = @invalidate;

    selectionMenu = uicontextmenu(dialog);
    uimenu(selectionMenu,Text="Select all",MenuSelectedFcn=@(~,~) setChecked(nodes));
    uimenu(selectionMenu,Text="Deselect all",MenuSelectedFcn=@(~,~) setChecked([]));
    variables.ContextMenu = selectionMenu;
    set(nodes,'ContextMenu',selectionMenu);

    optionsPane = uigridlayout(optionsTab,[6 2],RowHeight=repmat({23},1,6), ...
        ColumnWidth={'1x',180},Padding=5,RowSpacing=5,BackgroundColor=paneColor);
    caption(optionsPane,1,"Feature scaling");
    scaling = dropdown(optionsPane,1,["Z-score","Robust","None"]);
    caption(optionsPane,2,"Distance");
    distance = dropdown(optionsPane,2,["Squared Euclidean","City block"]);
    caption(optionsPane,3,"Cluster count mode");
    mode = dropdown(optionsPane,3,["Auto","Manual"]);
    mode.ValueChangedFcn = @modeChanged;
    kCaption = caption(optionsPane,4,"Maximum k");
    kField = numeric(optionsPane,4,10,[2 Inf]);
    caption(optionsPane,5,"Replicates");
    replicates = numeric(optionsPane,5,10,[1 Inf]);
    caption(optionsPane,6,"Random seed");
    seed = numeric(optionsPane,6,6,[0 2^32-1]);

    resultsPane = uigridlayout(resultsTab,[4 2],RowHeight={23,23,'1x','1x'}, ...
        ColumnWidth={'2x','1x'},Padding=5,RowSpacing=5,BackgroundColor=paneColor);
    status = uilabel(resultsPane,Text="Run clustering to preview new labels.",FontColor=textColor);
    status.Layout.Column = [1 2];
    clusterCaption = caption(resultsPane,2,"Cluster means (original units)");
    clusterCaption.Layout.Column = 1;
    scoresCaption = caption(resultsPane,2,"Candidate evaluation");
    scoresCaption.Layout.Column = 2;
    clusterTable = uitable(resultsPane,RowName={});
    clusterTable.Layout.Row = 3;
    clusterTable.Layout.Column = 1;
    scoreTable = uitable(resultsPane,RowName={});
    scoreTable.Layout.Row = 3;
    scoreTable.Layout.Column = 2;
    groupTable = uitable(resultsPane,RowName={});
    groupTable.Layout.Row = 4;
    groupTable.Layout.Column = [1 2];

    footer = uigridlayout(root,[1 4],ColumnWidth={70,'1x',70,90}, ...
        RowHeight={'fit'},Padding=0,ColumnSpacing=5,BackgroundColor=background);
    runButton = uibutton(footer,Text="Run",ButtonPushedFcn=@runFit);
    runButton.Layout.Column = 1;
    cancelButton = uibutton(footer,Text="Cancel",ButtonPushedFcn=@cancel);
    cancelButton.Layout.Column = 3;
    apply = uibutton(footer,Text="Apply labels",Enable="off",ButtonPushedFcn=@accept);
    apply.Layout.Column = 4;
    oops.app.styleControls(ancestor(footer,'figure'),style);
    oops.app.styleDialogButtons(footer,apply,style);
    tabs.SelectedTab = dataTab;
    oops.app.centerDialog(dialog);
    dialog.Visible = "on";
    uiwait(dialog);

    function label = caption(pane,row,text)
        label = uilabel(pane,Text=text,FontColor=textColor);
        label.Layout.Row = row;
        label.Layout.Column = 1;
    end

    function control = dropdown(pane,row,items)
        control = uidropdown(pane,Items=items,Value=items(1), ...
            BackgroundColor=controlColor,FontColor=textColor,ValueChangedFcn=@invalidate);
        control.Layout.Row = row;
        control.Layout.Column = 2;
    end

    function control = numeric(pane,row,value,limits)
        control = uieditfield(pane,"numeric",Value=value,Limits=limits, ...
            RoundFractionalValues="on",BackgroundColor=controlColor, ...
            FontColor=textColor,ValueChangedFcn=@invalidate);
        control.Layout.Row = row;
        control.Layout.Column = 2;
    end

    function modeChanged(~,~)
        if mode.Value == "Auto"
            kCaption.Text = "Maximum k";
            kField.Value = max(2,kField.Value);
            kField.Limits = [2 Inf];
        else
            kCaption.Text = "Number of clusters";
            kField.Limits = [1 Inf];
        end
        invalidate();
    end

    function invalidate(varargin)
        preview = [];
        apply.Enable = "off";
        status.Text = "Run clustering to preview new labels.";
        clusterTable.Data = table();
        scoreTable.Data = table();
        groupTable.Data = table();
    end

    function setChecked(checked)
        variables.CheckedNodes = checked;
        invalidate();
    end

    function runFit(~,~)
        if running, return; end
        invalidate();
        checked = variables.CheckedNodes;
        if isempty(checked)
            uialert(dialog,"Choose at least one measurement.","No measurements");
            return;
        end
        % Preserve tree order for feature scaling and cluster numbering.
        features = names(ismember(nodes,checked));
        running = true;
        runButton.Enable = "off";
        progress = [];
        failure = [];
        try
            progress = uiprogressdlg(dialog,Title="Clustering objects", ...
                Message="Collecting measurements…",Cancelable="on");
            [values,ids,groups] = collectData(scope.Value,features);
            metrics = ["sqeuclidean","cityblock"];
            options = struct('Scaling',string(scaling.Value),'Mode',string(mode.Value), ...
                'K',kField.Value,'Replicates',replicates.Value,'Seed',seed.Value, ...
                'Distance',metrics(distance.Value == ["Squared Euclidean","City block"]), ...
                'Features',features);
            fit = oops.analysis.clustering.fit(values,ids,options, ...
                @(done,total,k) updateProgress(progress,done,total,k));
            if ~isempty(fit)
                showResults(fit,groups);
                preview = fit;
                apply.Enable = "on";
                tabs.SelectedTab = resultsTab;
            end
        catch exception
            failure = exception;
        end

        % Clear the close guard on every outcome before dismissing progress.
        running = false;
        runButton.Enable = "on";
        if ~isempty(progress) && isvalid(progress)
            close(progress);
        end
        if ~isempty(failure)
            uialert(dialog,failure.message,"Clustering failed");
        end
    end

    function keepGoing = updateProgress(progress,done,total,k)
        progress.Value = done/total;
        progress.Message = sprintf('Evaluating k = %d (%d of %d complete)',k,done,total);
        drawnow limitrate
        keepGoing = ~progress.CancelRequested;
    end

    function showResults(fit,groups)
        clusters = (1:fit.K).';
        count = accumarray(fit.Assignments,1,[fit.K,1]);
        means = NaN(fit.K,size(fit.RawValues,2));
        for k = 1:fit.K
            means(k,:) = mean(fit.RawValues(fit.Assignments == k,:),1);
        end
        featureLabels = oops.model.ObjectMeasurements.labels(fit.Options.Features,project);
        clusterTable.Data = [table(clusters,count,VariableNames=["Cluster","Objects"]), ...
            array2table(means,VariableNames=matlab.lang.makeUniqueStrings( ...
                featureLabels,["Cluster","Objects"]))];
        scoreTable.Data = fit.Scores;
        [groupNames,~,groupIndex] = unique(groups,'stable');
        eligible = accumarray(groupIndex,double(fit.Eligible));
        excluded = accumarray(groupIndex,double(~fit.Eligible));
        groupTable.Data = table(groupNames,eligible,excluded, ...
            VariableNames=["Group","Eligible","Excluded"]);
        status.Text = sprintf('k = %d · %d clustered · %d excluded · %d constant measurements omitted', ...
            fit.K,nnz(fit.Eligible),nnz(~fit.Eligible),nnz(~fit.RetainedFeatures));
    end

    function accept(~,~)
        if running || isempty(preview), return; end
        result = preview;
        uiresume(dialog);
    end

    function cancel(~,~)
        if ~running, delete(dialog); end
    end
end

function closeDialog(dialog)
    if isvalid(dialog), delete(dialog); end
end
