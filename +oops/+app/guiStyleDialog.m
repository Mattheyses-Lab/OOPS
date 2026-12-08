function selected = guiStyleDialog(style,preview)
%GUISTYLEDIALOG Preview GUI colors and return the palette on Apply.

    selected = [];
    draft = style.toStruct();
    dialog = uifigure(Name="GUI styles",WindowStyle="modal",Visible="off", ...
        Position=[100 100 560 410],Color=style.DialogBackgroundColor, ...
        CloseRequestFcn=@cancel);
    cleanup = onCleanup(@() deleteIfValid(dialog));
    root = uigridlayout(dialog,[2 1],RowHeight={'1x','fit'},Padding=5, ...
        RowSpacing=5,BackgroundColor=style.DialogBackgroundColor);
    tabs = uitabgroup(root);
    fields = string(fieldnames(draft));
    chrome = startsWith(fields,["Panel","Accordion","Log"]);
    layout = ismember(fields,["BackgroundColor","BorderColor"]) | ...
        startsWith(fields,["LeftPane","RightPane","Footer"]);
    dialogs = startsWith(fields,"Dialog");
    buildTab("Layout",fields(layout));
    buildTab("Panels & accordion",fields(chrome));
    buildTab("Controls",fields(~(layout | chrome | dialogs)));
    buildTab("Dialogs",fields(dialogs));

    footer = uigridlayout(root,[1 3],ColumnWidth={'1x',70,70}, ...
        RowHeight={'fit'},Padding=0,BackgroundColor=style.DialogBackgroundColor);
    cancelButton = uibutton(footer,Text="Cancel",ButtonPushedFcn=@cancel);
    cancelButton.Layout.Column = 2;
    apply = uibutton(footer,Text="Apply",ButtonPushedFcn=@accept);
    apply.Layout.Column = 3;
    oops.app.styleControls(ancestor(footer,'figure'),style);
    oops.app.styleDialogButtons(footer,apply,style);
    oops.app.centerDialog(dialog);
    dialog.Visible = "on";
    uiwait(dialog);

    function buildTab(title,names)
        tab = uitab(tabs,Title=title,BackgroundColor=style.DialogContentBackgroundColor);
        grid = uigridlayout(tab,[numel(names) 2],ColumnWidth={'1x',70}, ...
            RowHeight=repmat({24},1,numel(names)),Padding=5,RowSpacing=5, ...
            BackgroundColor=style.DialogContentBackgroundColor,Scrollable="on");
        for name = reshape(names,1,[])
            label = regexprep(erase(name,"Color"),'(?<=[a-z])(?=[A-Z])',' ');
            uilabel(grid,Text=label,FontColor=[.9 .9 .9]);
            picker = uicolorpicker(grid,Value=draft.(name));
            picker.ValueChangedFcn = @(src,~) update(name,src.Value);
        end
    end

    function update(name,value)
        draft.(name) = value;
        if ~startsWith(name,"Dialog")
            preview(draft);
        end
    end

    function cancel(~,~)
        delete(dialog);
    end

    function accept(~,~)
        selected = draft;
        delete(dialog);
    end
end

function deleteIfValid(dialog)
    if isvalid(dialog)
        delete(dialog);
    end
end
