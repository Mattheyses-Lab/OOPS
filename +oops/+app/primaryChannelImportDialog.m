% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function plan = primaryChannelImportDialog(parent,inputs,imageNames,registry,style)
%PRIMARYCHANNELIMPORTDIALOG Map polarization inputs to semantic channels.

arguments
    parent (1,1) matlab.ui.Figure
    inputs (:,1) matlabx.image.Image5D
    imageNames (:,1) string
    registry (1,1) oops.model.ChannelRegistry
    style (1,1) oops.config.GUIStyle = oops.config.GUIStyle()
end

if numel(inputs) ~= numel(imageNames)
    error('oops:app:PrimaryChannelInputCountMismatch', ...
        'Every primary input needs one image name.');
end

% Report preparation consistently with the auxiliary-channel workflow while
% mappings and the initial preview are built offscreen.
oops.Log.INFO(sprintf('Preparing primary import for %d image(s).',numel(inputs)));
progress = uiprogressdlg(parent, ...
    'Title','Import primary channels', ...
    'Message','Preparing primary inputs...', ...
    'Value',0);
progressCleanup = onCleanup(@() closeProgress(progress));

% ImageAxes canonical colors and existing semantic identities constrain
% the editable table values without coupling the model to UI controls.
allowedColors = reshape(string(matlabx.ui.axes.ImageAxes.getColorNames()),1,[]);
existingDefinitions = registry.Channels;
existingNames = string({existingDefinitions.Name});
channelChoices = ["New channel..." existingNames];

% One mapping row belongs to each selected input and survives list navigation.
mappings = cell(numel(inputs),1);

for inputIndex = 1:numel(inputs)
    oops.runtime.updateProgress(progress,sprintf( ...
        'Image %d/%d: %s\nPreparing channel mapping...', ...
        inputIndex,numel(inputs),imageNames(inputIndex)), ...
        .75*(inputIndex-1)/max(1,numel(inputs)));
    [sourceName,sourceColor] = sourceChannelMetadata(inputs(inputIndex));
    definition = registry.findByName(sourceName);

    if isempty(definition)
        selectedChannel = "New channel...";
        projectName = sourceName;
        projectColor = sourceColor;
    else
        selectedChannel = definition.Name;
        projectName = definition.Name;
        projectColor = canonicalColor(definition.Color,"gray");
    end

    mappings{inputIndex} = table( ...
        sourceName, ...
        selectedChannel, ...
        projectName, ...
        projectColor, ...
        'VariableNames',{'SourceChannel','ProjectChannel','Name','Color'});
end

% The single-column figure mirrors one half of the auxiliary import dialog.
screen = get(groot,'ScreenSize');
mainPadding = 5;
mainRowSpacing = 5;
footerHeight = 53;
fixedRowHeight = 110+190+footerHeight;
initialChrome = 2*matlabx.UICal.uipanelTopChromeHeightPx(12);
fixedWidth = 2*mainPadding;
fixedHeight = 2*mainPadding+3*mainRowSpacing+fixedRowHeight;
viewerSize = floor(min([500,screen(3)-80-fixedWidth, ...
    screen(4)-120-fixedHeight-initialChrome]));
viewerSize = max(1,viewerSize);

dialog = uifigure('Theme',style.MATLABTheme,'Color',style.DialogBackgroundColor, ...
     ...
    'Name','Assign primary channels', ...
    'Color',parent.Color, ...
    'Position',[0 0 viewerSize+fixedWidth ...
        viewerSize+initialChrome+fixedHeight], ...
    'WindowStyle','alwaysontop', ...
    'Visible','off', ...
    'Resize','on', ...
    'AutoResizeChildren','off', ...
    'CloseRequestFcn',@cancelImport);
oops.app.centerDialog(dialog);

layout = uigridlayout(dialog,[4 1], ...
    'RowHeight',{110,'1x',190,footerHeight},'ColumnWidth',{'1x'}, ...
    'Padding',mainPadding,'RowSpacing',mainRowSpacing,'ColumnSpacing',5);
layout.BackgroundColor = style.DialogBackgroundColor;

% Input navigation remains separate from editable semantic channel identity.
listPanel = uipanel(layout,'Title','Primary input images');
listPanel.BackgroundColor = style.DialogTitleBackgroundColor;
listPanel.ForegroundColor = style.DialogTitleFontColor;
listPanel.Layout.Row = 1;
listGrid = uigridlayout(listPanel,[1 1], ...
    'Padding',0,'RowSpacing',5,'ColumnSpacing',5);
listGrid.BackgroundColor = style.DialogContentBackgroundColor;
inputList = uilistbox(listGrid, ...
    'Items',cellstr(imageNames), ...
    'ItemsData',num2cell(1:numel(inputs)), ...
    'Value',1, ...
    'ValueChangedFcn',@inputChanged);
inputList.BackgroundColor = style.ListboxBackgroundColor;
inputList.FontColor = style.ListboxFontColor;

% A centered square host reserves the same panel and ImageAxes chrome used
% by the main viewers and auxiliary import dialog.
viewerHost = uigridlayout(layout,[3 3], ...
    'RowHeight',{0,1,0},'ColumnWidth',{0,1,0}, ...
    'Padding',0,'RowSpacing',0,'ColumnSpacing',0, ...
    'BackgroundColor',style.DialogBackgroundColor);
viewerHost.Layout.Row = 2;

viewerPanel = uipanel(viewerHost, ...
    'Title','Primary intensity preview', ...
    'BackgroundColor',style.DialogBackgroundColor, ...
    'FontSize',12);
viewerPanel.BackgroundColor = style.DialogTitleBackgroundColor;
viewerPanel.ForegroundColor = style.DialogTitleFontColor;
viewerPanel.Layout.Row = 2;
viewerPanel.Layout.Column = 2;
viewerGrid = uigridlayout(viewerPanel,[1 1], ...
    'Padding',0,'RowSpacing',5,'ColumnSpacing',5);
viewerGrid.BackgroundColor = style.DialogContentBackgroundColor;
preview = matlabx.ui.axes.ImageAxes(viewerGrid, ...
    'Name','PrimaryChannelPreview', ...
    'Tools',{'Zoom','Colorbar'}, ...
    'ComponentColorMode','colors', ...
    'ComponentColors',{char(string(mappings{1}.Color(1)))}, ...
    'Colormap',gray(256));

% A panel parent lets the table fill its complete allocation on every resize.
mappingHost = uigridlayout(layout,[1 1], ...
    'RowHeight',{'fit'},'ColumnWidth',{'1x'}, ...
    'Padding',0,'RowSpacing',0,'ColumnSpacing',0,'Scrollable','on');
mappingHost.BackgroundColor = style.DialogContentBackgroundColor;
mappingHost.Layout.Row = 3;
mappingColumns = [ ...
    matlabx.ui.control.ControlTableColumn( ...
        Name="SourceChannel",Label="Source channel",Width="2x", ...
        ControlType="text",Editable=false) ...
    matlabx.ui.control.ControlTableColumn( ...
        Name="ProjectChannel",Label="Project channel",Width="2x", ...
        ControlType="dropdown",Items=channelChoices,ItemsData=channelChoices) ...
    matlabx.ui.control.ControlTableColumn( ...
        Name="Name",Label="Name",Width="2x",ControlType="text") ...
    matlabx.ui.control.ControlTableColumn( ...
        Name="Color",Label="Color",Width=110,ControlType="dropdown", ...
        Items=allowedColors,ItemsData=allowedColors)];
mapping = matlabx.ui.control.ControlTable(mappingHost, ...
    HeaderBackgroundColor=style.DialogTitleBackgroundColor, ...
    CellBackgroundColor=style.DialogContentBackgroundColor, ...
    AlternateRowColor=style.DialogContentBackgroundColor, ...
    SelectionMode="none", ...
    HeaderFontColor=style.DialogTitleFontColor,FontColor=style.LabelFontColor, ...
    EditFieldBackgroundColor=style.EditfieldBackgroundColor, ...
    EditFieldFontColor=style.EditfieldFontColor, ...
    DropdownBackgroundColor=style.DropdownBackgroundColor, ...
    DropdownFontColor=style.DropdownFontColor, ...
    Columns=mappingColumns,Data=mappings{1});
mapping.CellEditedFcn = @mappingEdited;

footer = uigridlayout(layout,[2 4], ...
    'ColumnWidth',{'fit','1x',70,70},'RowHeight',{24,24}, ...
    'Padding',0,'RowSpacing',5,'ColumnSpacing',5);
footer.Layout.Row = 4;
autoApply = uicheckbox(footer,'Text','Automatically apply matching mappings', ...
    'Value',true,'Enable',numel(mappings)>1,'FontColor',[.9 .9 .9], ...
    'ValueChangedFcn',@(src,~) setManualMappingEnabled(src.Value));
autoApply.Layout.Row = 1;
autoApply.Layout.Column = [1 4];
applyMatching = uibutton(footer,'Text','Apply mappings to matching channels', ...
    'Enable','off','ButtonPushedFcn',@applyMatchingMappings);
applyMatching.Layout.Row = 2;
applyMatching.Layout.Column = 1;
cancel = uibutton(footer,'Text','Cancel','ButtonPushedFcn',@cancelImport);
confirm = uibutton(footer,'Text','Import','ButtonPushedFcn',@confirmImport);

cancel.Layout.Row = 2;
cancel.Layout.Column = 3;
confirm.Layout.Row = 2;
confirm.Layout.Column = 4;
footer.BackgroundColor = style.DialogBackgroundColor;
oops.app.styleControls(ancestor(footer,'figure'),style);
oops.app.styleDialogButtons(footer,confirm,style);

resizeUpdatePending = false;
dialog.SizeChangedFcn = @(src,~) resizeDialogContent(src);
resizeDialogContent(dialog);

% Empty output distinguishes cancellation from a confirmed mapping plan.
plan = struct('Input',{},'ImageName',{},'ChannelName',{},'ChannelColor',{});

oops.runtime.updateProgress(progress,"Loading the first primary preview...",.8);
showInput(1);
oops.runtime.updateProgress(progress,"Primary import dialog ready.",1);

delete(progressCleanup);
closeProgress(progress);

dialog.Visible = 'on';
pause(1)
oops.Log.INFO("Primary channel import dialog ready.");
uiwait(dialog);

    function inputChanged(~,~)
    %INPUTCHANGED Show the selected input and its retained mapping row.

        showInput(double(inputList.Value));
    end

    function showInput(index)
    %SHOWINPUT Build one raw average preview without caching analytical output.

        mapping.Data = mappings{index};
        preview.ImageData = averagePreview(inputs(index));
        preview.ComponentColorMode = 'colors';
        preview.ComponentColors = {char(string(mappings{index}.Color(1)))};
    end

    function mappingEdited(~,event)
    %MAPPINGEDITED Keep shared definitions immutable during import mapping.

        index = double(inputList.Value);
        rows = mapping.Data;

        if ~isempty(event)
            column = event.Name;

            if column == "ProjectChannel"
                selected = string(rows.ProjectChannel(1));

                if selected ~= "New channel..."
                    definition = registry.findByName(selected);
                    rows.Name(1) = definition.Name;
                    rows.Color(1) = canonicalColor(definition.Color,"gray");
                end
            elseif ismember(column,["Name","Color"]) && ...
                    string(rows.ProjectChannel(1)) ~= "New channel..."
                rows.ProjectChannel(1) = "New channel...";
            end
        end

        mappings{index} = rows;
        if ~isempty(event)
            mapping.replaceRow(1,rows);
            if autoApply.Value, propagateMapping(index); end
        end
        preview.ComponentColors = {char(string(rows.Color(1)))};
    end

    function setManualMappingEnabled(automatic)
        applyMatching.Enable = ~automatic && numel(mappings)>1;
    end

    function applyMatchingMappings(~,~)
        mappingEdited([],[]);
        count = propagateMapping(double(inputList.Value));
        uialert(dialog,sprintf('Applied %d matching channel mapping(s).',count), ...
            'Channel mappings','Icon','info');
    end

    function count = propagateMapping(currentIndex)
    %PROPAGATEMAPPING Copy the edited mapping to matching source channels.

        count = 0;
        current = mappings{currentIndex};
        for index = 1:numel(mappings)
            if index ~= currentIndex && strcmpi( ...
                    strtrim(mappings{index}.SourceChannel(1)), ...
                    strtrim(current.SourceChannel(1)))
                fields = {'ProjectChannel','Name','Color'};
                mappings{index}(1,fields) = current(1,fields);
                count = count+1;
            end
        end
    end

    function confirmImport(~,~)
    %CONFIRMIMPORT Validate definitions and return one mapping per input.

        mappingEdited([],[]);
        nextPlan = repmat(struct( ...
            'Input',matlabx.image.Image5D.empty(0,1), ...
            'ImageName',"",'ChannelName',"",'ChannelColor',[0 0 0]), ...
            numel(inputs),1);

        for inputIndex = 1:numel(inputs)
            rows = mappings{inputIndex};
            name = strtrim(rows.Name(1));

            if name == ""
                uialert(dialog,'Every primary channel needs a name.', ...
                    'Missing channel name','Icon','warning');
                return;
            end

            selected = string(rows.ProjectChannel(1));
            [~,color] = matlabx.image.normalizeComponentColor( ...
                string(rows.Color(1)));

            if selected ~= "New channel..."
                definition = registry.findByName(selected);
                name = definition.Name;
                color = definition.Color;
            else
                % Typing an existing unique name is an explicit reuse request,
                % even if the dropdown was left on New channel.
                definition = registry.findByName(name);

                if ~isempty(definition)
                    name = definition.Name;
                    color = definition.Color;
                end
            end

            nextPlan(inputIndex) = struct( ...
                'Input',inputs(inputIndex), ...
                'ImageName',imageNames(inputIndex), ...
                'ChannelName',name, ...
                'ChannelColor',color);
        end

        % A new semantic name has one color throughout the complete batch.
        names = lower(string({nextPlan.ChannelName}));

        for name = unique(names)
            colors = vertcat(nextPlan(names == name).ChannelColor);

            if size(unique(colors,'rows'),1) > 1
                uialert(dialog, ...
                    sprintf('%s must use one project color.', ...
                    nextPlan(find(names == name,1)).ChannelName), ...
                    'Channel color mismatch','Icon','warning');
                return;
            end
        end

        plan = nextPlan;
        uiresume(dialog);
        delete(dialog);
    end

    function cancelImport(~,~)
    %CANCELIMPORT Close without transferring ownership of staged inputs.

        for input = reshape(inputs,1,[])
            input.unload();
        end

        uiresume(dialog);
        delete(dialog);
    end

    function resizeDialogContent(sourceFigure)
    %RESIZEDIALOGCONTENT Center one square viewer in the flexible row.

        if isempty(sourceFigure) || ~isvalid(sourceFigure) || ...
                ~isvalid(viewerHost) || resizeUpdatePending
            return;
        end

        resizeUpdatePending = true;
        cleanup = onCleanup(@() releaseResizeGuard());
        figureWidth = round(sourceFigure.InnerPosition(3));
        figureHeight = round(sourceFigure.InnerPosition(4));
        hostWidth = max(1,figureWidth-sum(layout.Padding([1 3])));
        hostHeight = max(1,figureHeight-sum(layout.Padding([2 4]))- ...
            layout.RowHeight{1}-layout.RowHeight{3}-layout.RowHeight{4}- ...
            3*layout.RowSpacing);
        chrome = 2*matlabx.UICal.uipanelTopChromeHeightPx(preview.FontSize);
        panelWidth = max(1,min(hostWidth,hostHeight-chrome));
        panelHeight = panelWidth+chrome;
        horizontal = max(0,floor((hostWidth-panelWidth)/2));
        vertical = max(0,floor((hostHeight-panelHeight)/2));
        set(viewerHost, ...
            'RowHeight',{vertical,panelHeight,vertical}, ...
            'ColumnWidth',{horizontal,panelWidth,horizontal});
    end

    function releaseResizeGuard()
    %RELEASERESIZEGUARD Permit the next figure resize update.

        resizeUpdatePending = false;
    end
end

function [name,color] = sourceChannelMetadata(input)
%SOURCECHANNELMETADATA Read the first polarization frame's acquisition metadata.

locations = oops.io.fourAngleLocations(input);
component = input.getComponent(locations(1,1));
name = strtrim(string(component.Name));

if name == ""
    name = "Primary channel";
end

color = canonicalColor(component.Color,"gray");
end

function color = canonicalColor(value,fallback)
%CANONICALCOLOR Convert metadata RGB to an ImageAxes-supported color name.

color = oops.render.canonicalComponentColor(value);

if color == ""
    color = string(fallback);
end
end

function data = averagePreview(input)
%AVERAGEPREVIEW Average the four raw polarization frames for display only.

locations = oops.io.fourAngleLocations(input);
frames = cell(1,size(locations,1));

for k = 1:size(locations,1)
    frames{k} = input.getPlane( ...
        locations(k,1),locations(k,2),locations(k,3));
end

stack = cat(3,frames{:});
values = mean(stack,3);

if isinteger(stack)
    values = cast(round(values),'like',stack);
end

data = matlabx.image.Image5D.fromComponents(values,Names="Average intensity");
end

function closeProgress(progress)
%CLOSEPROGRESS Close a still-valid preparation dialog during every exit path.

if ~isempty(progress) && isvalid(progress)
    close(progress);
end
end
