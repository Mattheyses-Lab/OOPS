% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function openObjectMontage(project,owner,options,present)
%OPENOBJECTMONTAGE Prepare a scalar four-angle intensity montage.

if nargin < 2, owner = []; end
if nargin < 3, options = []; end
if nargin < 4, present = @showViewer; end
settings = project.Settings;
methods = ["Data range","Light contrast","Medium contrast","Strong contrast","Zero to max"];
appearance = {'Appearance','Coloring','choice','Current LUT',["Current LUT","Tint"]};
tint = {'Tint','Tint color','color',[1 1 1]};
object = project.ActiveObject;
if isempty(object), error('oops:app:NoActiveObject','Activate an object first.'); end
if isempty(options)
    options = oops.app.withDialogFocus(owner,@matlabx.app.ParamsDialog.prompt,'Intensity montage', ...
    {'Stack','Stack','choice','Corrected',["Corrected","Raw","Pixel-normalized"]}, ...
    {'Scaling','Scaling method','choice','Data range',methods},appearance,tint,Owner=owner);
end
if isempty(options), return; end
if string(options.Stack) == "Raw"
    input = object.Parent.Input;
    stack = cast(oops.analysis.readStack(input),input.getComponentClass(1));
else
    stack = oops.analysis.Analyzer.correctedStack(object.Parent);
end
[crop,~,mask,valid] = object.getCrop(stack);
if string(options.Stack) == "Pixel-normalized"
    crop = double(crop);
    crop = crop ./ (sum(crop,3)/2);
end
samples = crop(repmat(mask,1,1,4));
if isfloat(crop), crop(~repmat(valid,1,1,4)) = NaN; end
tiles = squeeze(num2cell(crop,[1 2]));
limits = displayRange(samples,string(options.Scaling));
map = colorMap(settings,options);
[canvas,dividers] = oops.render.tileObjectImages(tiles,[],4,false,limits);
present("Intensity montage — "+object.Name,canvas,dividers,map,limits,oops.config.GUIStyle(),owner);
end

function limits = displayRange(values,method)
values = double(values(isfinite(values)));
if isempty(values), limits = [0 1]; return; end
low = min(values);
high = max(values);
switch method
    case "Data range", limits = [low high];
    case "Zero to max", limits = [0 high];
    case "Light contrast", limits = prctile(values,[.5 99.95]);
    case "Medium contrast", limits = prctile(values,[.5 99.9]);
    case "Strong contrast", limits = prctile(values,[1 99.5]);
end
if limits(2) <= limits(1), limits = [low high]; end
if limits(2) <= limits(1)
    limits = [min(0,low),max(1,high)];
end
end

function map = colorMap(settings,options)
if string(options.Appearance) == "Tint"
    map = linspace(0,1,256)'.*reshape(options.Tint,1,3);
else
    map = oops.render.colormap(settings.Colormaps,"Intensity");
end
end

function showViewer(title,pixels,dividers,map,limits,style,owner)
fig = uifigure(Theme=style.MATLABTheme,Name=title,Visible="off",Position=[100 100 900 600],Color=style.DialogBackgroundColor);
fig.CloseRequestFcn = @(src,~) oops.app.withDialogFocus(owner,@delete,src);
try
    grid = uigridlayout(fig,[1 1],Padding=0,RowHeight={'1x'},ColumnWidth={'1x'}, ...
        BackgroundColor=style.DialogContentBackgroundColor);
    viewer = matlabx.ui.axes.ImageAxes(grid,Tools={'Zoom','ExportView'});
    viewer.Layout.Row = numel(grid.RowHeight);
    overlay = oops.render.TileDividers();
    fig.DeleteFcn = @(~,~) delete(overlay);
    showPixels(pixels,title);
    viewer.mountOverlay(overlay);
    overlay.setData(dividers);
    oops.app.centerDialog(fig);
    fig.Visible = 'on';
catch ME
    delete(fig);
    rethrow(ME);
end

    function showPixels(values,name)
        viewer.ImageData = matlabx.image.Image5D.fromComponents(values,Names=name);
        if ~isempty(map)
            viewer.ComponentColorMode = 'luts';
            viewer.ComponentColormaps = {map};
            viewer.ComponentCLims = {limits};
        end
    end
end
