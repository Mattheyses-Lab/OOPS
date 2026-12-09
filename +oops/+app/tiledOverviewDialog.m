function options = tiledOverviewDialog(methods,style)
%TILEDOVERVIEWDIALOG Configure source, display transform, and tile layout.
options = [];
background = style.DialogBackgroundColor;
dialog = uifigure(Theme=style.MATLABTheme,Name="Tiled overview",WindowStyle="modal",Visible="off", ...
    Position=[100 100 460 300],Color=background,CloseRequestFcn=@cancel);
root = uigridlayout(dialog,[2 1],RowHeight={'1x','fit'},ColumnWidth={'1x'}, ...
    Padding=5,RowSpacing=5,BackgroundColor=background);
form = uigridlayout(root,[8 2],RowHeight=repmat({'fit'},1,8), ...
    ColumnWidth={'1x','1x'},Padding=5,RowSpacing=5,BackgroundColor=style.DialogContentBackgroundColor);

if nargin < 2, style = oops.config.GUIStyle(); end

groupBy = choice("Group by",["Label","Image","Group"]);
domain = choice("Tile source",["Average intensity","Order","Azimuth","Mask"]);
scope = choice("Scaling scope",["Shared","Per tile"]);
scaling = choice("Scaling method",methods);
appearance = choice("Coloring",["Current LUT","Tint"]);
caption("Tint color");
tint = uicolorpicker(form,Value=[1 1 1],Enable="off");
appearance.ValueChangedFcn = @(src,~) set(tint,'Enable', ...
    matlab.lang.OnOffSwitchState(string(src.Value) == "Tint"));
caption("Square output");
square = uicheckbox(form,Text="",Value=true);
caption("Tiles per row");
columns = uieditfield(form,"numeric",Value=6,Limits=[1 Inf], ...
    RoundFractionalValues="on",Enable="off", ...
    BackgroundColor=[.3 .3 .3],FontColor=[.9 .9 .9]);
square.ValueChangedFcn = @(src,~) set(columns,'Enable', ...
    matlab.lang.OnOffSwitchState(~src.Value));

footer = uigridlayout(root,[1 3],ColumnWidth={'1x',70,70},RowHeight={'fit'}, ...
    Padding=0,ColumnSpacing=5,BackgroundColor=background);
cancelButton = uibutton(footer,Text="Cancel",ButtonPushedFcn=@cancel);
cancelButton.Layout.Column = 2;
show = uibutton(footer,Text="Show",ButtonPushedFcn=@accept);
show.Layout.Column = 3;
oops.app.styleControls(ancestor(footer,'figure'),style);
oops.app.styleDialogButtons(footer,show,style);
oops.app.centerDialog(dialog);
dialog.Visible = 'on';
uiwait(dialog);
if isvalid(dialog), delete(dialog); end

    function control = choice(label,items)
        caption(label);
        control = uidropdown(form,Items=items,Value=items(1), ...
            BackgroundColor=[.3 .3 .3],FontColor=[.9 .9 .9]);
    end

    function caption(label)
        uilabel(form,Text=label,FontColor=[.85 .85 .85]);
    end

    function accept(~,~)
        options = struct('GroupBy',groupBy.Value,'Domain',domain.Value, ...
            'Scope',scope.Value,'Scaling',scaling.Value,'Appearance',appearance.Value, ...
            'Tint',tint.Value,'Square',square.Value,'Columns',columns.Value);
        uiresume(dialog);
    end

    function cancel(~,~)
        uiresume(dialog);
    end
end
