function options = objectPlotDialog(kind,defaults,style)
%OBJECTPLOTDIALOG Edit sampling and line appearance before opening a plot.

if nargin < 3, style = oops.config.GUIStyle(); end

options = [];
isFit = kind == "Fit";
if isFit
    title = "Object intensity fit";
    tabs = ["Display","Pixel fits","Mean fit","Peak markers","Annotations"];
else
    title = "Object midline scan";
    tabs = ["Sampling","Order","Intensity"];
end

background = style.DialogBackgroundColor;
paneColor = style.DialogContentBackgroundColor;
controlColor = [.3 .3 .3];
textColor = [.9 .9 .9];
dialog = uifigure(Theme=style.MATLABTheme,Name=title,WindowStyle="modal",Visible="off", ...
    Position=[100 100 560 365],Color=background,CloseRequestFcn=@cancel);
root = uigridlayout(dialog,[2 1],RowHeight={'1x','fit'},ColumnWidth={'1x'}, ...
    Padding=5,RowSpacing=5,BackgroundColor=background);
group = uitabgroup(root);
panes = cell(1,numel(tabs));
for k = 1:numel(tabs)
    tab = uitab(group,Title=tabs(k),BackgroundColor=paneColor);
    panes{k} = uigridlayout(tab,RowHeight={},ColumnWidth={'1x',150}, ...
        Padding=5,RowSpacing=5,ColumnSpacing=5,BackgroundColor=paneColor,Scrollable="on");
end

controls = struct();
if isFit
    field(1,"BackgroundColor","Background");
    field(1,"ForegroundColor","Foreground");
    field(2,"ShowPixels","Show pixel fits");
    lineFields(2,"PixelLines");
    lineFields(3,"FitLine");
    field(4,"ShowPeaks","Show per-pixel peak markers");
    lineFields(4,"AzimuthLines");
    field(5,"ShowAnnotations","Show mean peak marker");
    lineFields(5,"Annotations");
else
    field(1,"Source","Source",["Order","Intensity","Order and Intensity"]);
    field(1,"AlongStep","Along-midline spacing (px)");
    field(1,"CrossStep","Across-midline spacing (px)");
    field(1,"Width","Scan width (px)");
    field(1,"Interpolation","Interpolation",["linear","nearest","cubic"]);
    field(1,"Smoothing","Moving average (samples)");
    field(1,"Normalize","Normalize each profile to [0, 1]");
    lineFields(2,"Order");
    lineFields(3,"Intensity");
end

footer = uigridlayout(root,[1 3],ColumnWidth={'1x',70,70},RowHeight={'fit'}, ...
    Padding=0,ColumnSpacing=5,BackgroundColor=background);
cancelButton = uibutton(footer,Text="Cancel",ButtonPushedFcn=@cancel);
cancelButton.Layout.Column = 2;
accept = uibutton(footer,Text="Plot",ButtonPushedFcn=@confirm);
accept.Layout.Column = 3;
oops.app.styleControls(ancestor(footer,'figure'),style);
oops.app.styleDialogButtons(footer,accept,style);
oops.app.centerDialog(dialog);
dialog.Visible = 'on';
uiwait(dialog);
if isvalid(dialog), delete(dialog); end

    function lineFields(tab,prefix)
        field(tab,prefix+"Color","Color");
        field(tab,prefix+"Width","Line width (pt)");
        field(tab,prefix+"Style","Line style",["-","--",":","-."]);
    end

    function field(tab,name,label,choices)
        pane = panes{tab};
        row = numel(pane.RowHeight)+1;
        pane.RowHeight{row} = 23;
        caption = uilabel(pane,Text=label,FontColor=textColor);
        caption.Layout.Row = row;
        caption.Layout.Column = 1;
        value = defaults.(name);
        if nargin == 4
            control = uidropdown(pane,Items=choices,Value=value, ...
                BackgroundColor=controlColor,FontColor=textColor);
        elseif islogical(value)
            control = uicheckbox(pane,Text="",Value=value);
        elseif endsWith(name,"Color")
            control = uicolorpicker(pane,Value=value);
        else
            control = uieditfield(pane,"numeric",Value=value,Limits=[eps Inf], ...
                BackgroundColor=controlColor,FontColor=textColor);
        end
        control.Layout.Row = row;
        control.Layout.Column = 2;
        controls.(name) = control;
    end

    function confirm(~,~)
        requested = defaults;
        for name = reshape(string(fieldnames(controls)),1,[])
            requested.(name) = controls.(name).Value;
        end
        if ~isFit && (requested.Smoothing < 1 || requested.Smoothing ~= fix(requested.Smoothing))
            uialert(dialog,"Enter a positive whole number of samples.","Invalid smoothing");
            return;
        end
        options = requested;
        uiresume(dialog);
    end

    function cancel(~,~)
        uiresume(dialog);
    end
end
