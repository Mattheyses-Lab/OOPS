% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function options = imageExportDialog(parent,style)
%IMAGEEXPORTDIALOG Collect an editable set of image-export recipes.

arguments
    parent (1,1) matlab.ui.Figure
    style (1,1) oops.config.GUIStyle = oops.config.GUIStyle()
end

options = [];
dialog = uifigure(Theme=style.MATLABTheme,Name="Export images",WindowStyle="modal", ...
    Visible="off",AutoResizeChildren="off",Position=[100 100 900 520],Color=style.DialogBackgroundColor, ...
    CloseRequestFcn=@cancel);
main = uigridlayout(dialog,[3 1],ColumnWidth={'1x'}, ...
    RowHeight={'1x','fit','fit'},Padding=5,RowSpacing=5, ...
    BackgroundColor=style.DialogBackgroundColor);

% ControlTable retains its content height while this one-cell grid supplies
% the scrolling viewport.
host = uigridlayout(main,[1 1],ColumnWidth={'1x'},RowHeight={'fit'}, ...
    Padding=0,Scrollable='on',BackgroundColor=style.DialogContentBackgroundColor);
columns = recipeColumns();
recipes = defaultRecipes();
recipeTable = matlabx.ui.control.ControlTable(host, ...
    HeaderBackgroundColor=style.DialogTitleBackgroundColor, ...
    CellBackgroundColor=style.DialogContentBackgroundColor, ...
    AlternateRowColor=style.DialogContentBackgroundColor, ...
    SelectionMode="none", ...
    HeaderFontColor=style.DialogTitleFontColor,FontColor=style.LabelFontColor, ...
    EditFieldBackgroundColor=style.EditfieldBackgroundColor, ...
    EditFieldFontColor=style.EditfieldFontColor, ...
    DropdownBackgroundColor=style.DropdownBackgroundColor, ...
    DropdownFontColor=style.DropdownFontColor, ...
    Columns=columns,Data=recipes);
recipeTable.CellEditedFcn = @edited;

folders = uicheckbox(main,Text="One folder per project image",Value=false, ...
    FontColor=[.9 .9 .9]);
footer = uigridlayout(main,[1 6],ColumnWidth={70,70,70,'1x',70,70}, ...
    RowHeight={'fit'},Padding=0,ColumnSpacing=5,BackgroundColor=style.DialogBackgroundColor);
uibutton(footer,Text="Add",ButtonPushedFcn=@addRecipe);
uibutton(footer,Text="Duplicate",ButtonPushedFcn=@duplicateRecipe);
uibutton(footer,Text="Remove",ButtonPushedFcn=@removeRecipe);
cancelButton = uibutton(footer,Text="Cancel",ButtonPushedFcn=@cancel);
cancelButton.Layout.Column = 5;
continueButton = uibutton(footer,Text="Continue",ButtonPushedFcn=@accept);
continueButton.Layout.Column = 6;
oops.app.styleControls(ancestor(footer,'figure'),style);
oops.app.styleDialogButtons(footer,continueButton,style);

oops.app.centerDialog(dialog);
dialog.Visible = 'on';
uiwait(dialog);

    function edited(~,event)
        row = recipeTable.Data(event.Row,:);
        normalized = normalizeRecipe(row);
        if ~isequaln(row,normalized)
            recipeTable.replaceRow(event.Row,normalized);
        end
    end

    function addRecipe(~,~)
        recipeTable.addRow(defaultRecipe());
        recipeTable.ActiveRow = height(recipeTable.Data);
    end

    function duplicateRecipe(~,~)
        index = recipeTable.ActiveRow;
        if index == 0, return; end
        recipeTable.insertRow(index+1,recipeTable.Data(index,:));
        recipeTable.ActiveRow = index+1;
    end

    function removeRecipe(~,~)
        index = recipeTable.ActiveRow;
        if index == 0, return; end
        recipeTable.removeRow(index);
    end

    function accept(~,~)
        data = recipeTable.Data;
        if isempty(data)
            uialert(dialog,"Add at least one export recipe.","No export recipes");
            return
        end
        methodKey = repmat("",height(data),1);
        methodKey(data.Scaling == "auto") = data.AutoMethod(data.Scaling == "auto");
        keys = data.ImageType+"|"+data.Format+"|"+data.Scaling+"|"+methodKey;
        if numel(unique(keys)) ~= numel(keys)
            uialert(dialog,"Remove duplicate export recipes before continuing.", ...
                "Duplicate recipes");
            return
        end
        options = struct(Recipes=data,ImageFolders=folders.Value);
        uiresume(dialog);
        delete(dialog);
    end

    function cancel(~,~)
        options = [];
        uiresume(dialog);
        delete(dialog);
    end
end

function columns = recipeColumns()
columns = [ ...
    matlabx.ui.control.ControlTableColumn(Name="ImageType",Label="Image type", ...
        Width="2x",ControlType="dropdown",Items=imageTypeLabels(), ...
        ItemsData=imageTypeValues()) ...
    matlabx.ui.control.ControlTableColumn(Name="Format",Label="Format", ...
        Width=125,ControlType="dropdown",ItemsFcn=@formatChoices) ...
    matlabx.ui.control.ControlTableColumn(Name="Scaling",Label="Scaling", ...
        Width=125,ControlType="dropdown",ItemsFcn=@scalingChoices) ...
    matlabx.ui.control.ControlTableColumn(Name="AutoMethod",Label="Auto method", ...
        Width=150,ControlType="dropdown", ...
        Items=["Light contrast","Medium contrast","Strong contrast", ...
            "Zero to max","Data range"],EnabledFcn=@autoEnabled)];
end

function data = defaultRecipes()
types = ["average-intensity";"mask";"order";"azimuth"; ...
    "auxiliary-individual";"channels"];
n = numel(types);
data = table(types,repmat("ome-tiff",n,1),repmat("unscaled",n,1), ...
    repmat("Light contrast",n,1),VariableNames= ...
    ["ImageType","Format","Scaling","AutoMethod"]);
end

function row = defaultRecipe()
row = table("average-intensity","ome-tiff","unscaled","Light contrast", ...
    VariableNames=["ImageType","Format","Scaling","AutoMethod"]);
end

function row = normalizeRecipe(row)
[~,formats] = formatChoices(row,1,row);
if ~ismember(row.Format,formats), row.Format = formats(1); end
[~,scales] = scalingChoices(row,1,row);
if ~ismember(row.Scaling,scales), row.Scaling = scales(1); end
end

function [items,data] = formatChoices(row,~,~)
if isDerived(row.ImageType)
    items = "PNG"; data = "png";
else
    items = ["OME-TIFF","PNG"]; data = ["ome-tiff","png"];
end
end

function [items,data] = scalingChoices(row,~,~)
if row.Format == "ome-tiff" || ismember(row.ImageType,["mask","azimuth"])
    items = "Unscaled"; data = "unscaled";
else
    items = ["Unscaled","User scaled","Auto scaled"];
    data = ["unscaled","user","auto"];
end
end

function tf = autoEnabled(row,~,~)
tf = row.Scaling == "auto";
end

function tf = isDerived(type)
tf = ismember(type,["intensity-weighted-order", ...
    "intensity-weighted-azimuth","azimuth-order-intensity-hsv"]);
end

function values = imageTypeValues()
values = ["average-intensity","mask","order","azimuth", ...
    "auxiliary-individual","channels", ...
    "intensity-weighted-order","intensity-weighted-azimuth", ...
    "azimuth-order-intensity-hsv"];
end

function labels = imageTypeLabels()
labels = ["Average intensity","Mask","Order","Azimuth", ...
    "Individual auxiliary channels","Channels", ...
    "Intensity-weighted order","Intensity-weighted azimuth", ...
    "Azimuth-order-intensity HSV"];
end
