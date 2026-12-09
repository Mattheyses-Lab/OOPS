% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function selected = guiStyleDialog(style,preview,custom)
%GUISTYLEDIALOG Preview app themes and edit a custom palette.
% The draft stays local until Apply returns it to the caller.

    selected = [];
    draft = style.toStruct();
    presets = oops.config.themes.Preset.catalog();
    id = oops.config.themes.Preset.match(draft,presets);
    if custom, id = "custom"; end
    pickers = struct();
    panes = gobjects(0,1);
    dialog = uifigure(Name="GUI styles",WindowStyle="modal",Visible="off", ...
        Theme=draft.MATLABTheme,Position=[100 100 560 410], ...
        Color=draft.DialogBackgroundColor,CloseRequestFcn=@cancel);
    cleanup = onCleanup(@() deleteIfValid(dialog));
    root = uigridlayout(dialog,[2 1],RowHeight={'1x','fit'},Padding=5,RowSpacing=5);
    tabs = uitabgroup(root);
    general = uitab(tabs,Title="General");
    generalGrid = uigridlayout(general,[3 2],ColumnWidth={'1x',175}, ...
        RowHeight={24,24,'1x'},Padding=5,RowSpacing=5);
    panes(end+1,1) = generalGrid;
    uilabel(generalGrid,Text="OOPS theme");
    theme = uidropdown(generalGrid,Items=[[presets.Name],"Custom"], ...
        ItemsData=[[presets.ID],"custom"],Value=id,ValueChangedFcn=@selectTheme);
    uilabel(generalGrid,Text="MATLAB appearance");
    native = uidropdown(generalGrid,Items=["Dark","Light"],ItemsData=["dark","light"], ...
        Value=draft.MATLABTheme,ValueChangedFcn=@(~,~) update("MATLABTheme",native.Value));
    hint = uilabel(generalGrid,Text="Choose Custom to edit individual colors.", ...
        VerticalAlignment="top");
    hint.Layout.Column = [1 2];

    fields = string(fieldnames(draft));
    fields(fields == "MATLABTheme") = [];
    chrome = startsWith(fields,["Panel","Accordion","Log"]);
    layout = ismember(fields,["BackgroundColor","BorderColor"]) | ...
        startsWith(fields,["LeftPane","RightPane","Footer"]);
    dialogs = startsWith(fields,"Dialog");
    buildTab("Layout",fields(layout));
    buildTab("Panels & accordion",fields(chrome));
    buildTab("Controls",fields(~(layout | chrome | dialogs)));
    buildTab("Dialogs",fields(dialogs));

    footer = uigridlayout(root,[1 3],ColumnWidth={'1x',70,70},RowHeight={'fit'},Padding=0);
    cancelButton = uibutton(footer,Text="Cancel",ButtonPushedFcn=@cancel);
    cancelButton.Layout.Column = 2;
    apply = uibutton(footer,Text="Apply",ButtonPushedFcn=@accept);
    apply.Layout.Column = 3;
    tabs.SelectedTab = general;
    refreshEditor();
    oops.app.centerDialog(dialog);
    dialog.Visible = "on";
    uiwait(dialog);

    function buildTab(title,names)
        %BUILDTAB Create a color picker for every palette field in this tab.

        tab = uitab(tabs,Title=title);
        grid = uigridlayout(tab,[numel(names) 2],ColumnWidth={'1x',70}, ...
            RowHeight=repmat({24},1,numel(names)),Padding=5,RowSpacing=5,Scrollable="on");
        panes(end+1,1) = grid;
        for name = reshape(names,1,[])
            label = regexprep(erase(name,"Color"),'(?<=[a-z])(?=[A-Z])',' ');
            uilabel(grid,Text=label);
            pickers.(name) = uicolorpicker(grid,Value=draft.(name), ...
                ValueChangedFcn=@(src,~) update(name,src.Value));
        end
    end

    function selectTheme(~,~)
        %SELECTTHEME Replace the draft with a preset or unlock custom editing.

        if theme.Value ~= "custom"
            preset = presets([presets.ID] == theme.Value);
            draft = preset.Palette;
        end
        refreshEditor();
        preview(draft);
    end

    function refreshEditor()
        %REFRESHEDITOR Reflect the current draft in the controls and editor appearance.

        editable = matlab.lang.OnOffSwitchState(theme.Value == "custom");
        native.Enable = editable;
        native.Value = draft.MATLABTheme;
        for name = string(fieldnames(pickers)).'
            pickers.(name).Value = draft.(name);
            pickers.(name).Enable = editable;
        end
        if string(dialog.Theme.BaseColorStyle) ~= draft.MATLABTheme
            dialog.Theme = draft.MATLABTheme;
        end
        dialog.Color = draft.DialogBackgroundColor;
        set([root,footer],BackgroundColor=draft.DialogBackgroundColor);
        set(panes,BackgroundColor=draft.DialogContentBackgroundColor);
        set(tabs.Children,BackgroundColor=draft.DialogContentBackgroundColor);
        oops.app.styleControls(dialog,draft);
        oops.app.styleDialogButtons(footer,apply,draft);
    end

    function update(name,value)
        %UPDATE Update one custom setting and preview changes to the main window.

        if theme.Value ~= "custom", return; end
        draft.(name) = value;
        refreshEditor();
        if ~startsWith(name,"Dialog")
            preview(draft);
        end
    end

    function cancel(~,~)
        %CANCEL Close the editor without returning a draft.

        delete(dialog);
    end

    function accept(~,~)
        %ACCEPT Return the draft before deleting the modal figure.

        selected = draft;
        delete(dialog);
    end
end

function deleteIfValid(dialog)
    %DELETEIFVALID Release the modal figure if construction or editing fails.

    if isvalid(dialog)
        delete(dialog);
    end
end
