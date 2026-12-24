function openObjectImageView(project,kind,owner,options,present)
%OPENOBJECTIMAGEVIEW Prepare a scalar overview or four-angle montage.

if nargin < 3, owner = []; end
if nargin < 4, options = []; end
if nargin < 5, present = @showViewer; end
settings = project.Settings;
methods = ["Data range","Light contrast","Medium contrast","Strong contrast","Zero to max"];
appearance = {'Appearance','Coloring','choice','Current LUT',["Current LUT","Tint"]};
tint = {'Tint','Tint color','color',[1 1 1]};
if kind == "Montage"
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
    map = colorMap(settings,"Intensity",options);
    [canvas,dividers] = oops.render.tileObjectImages(tiles,[],4,false,limits);
    present("Intensity montage — "+object.Name,canvas,dividers,[],[],map,limits,oops.config.GUIStyle(),owner);
    return;
end

if isempty(options)
    options = oops.app.withDialogFocus(owner,@oops.app.tiledOverviewDialog,methods,oops.config.GUIStyle());
end
if isempty(options), return; end
domain = string(options.Domain);
if domain == "Average intensity", domain = "Intensity"; end
[tiles,samples,keys,names] = collectTiles(project,domain,string(options.GroupBy));
if isempty(tiles)
    error('oops:app:NoOverviewTiles','No objects have data for the selected tile source.');
end
[~,first,groupIndex] = unique(keys,'stable');
groupNames = names(first);
tileLimits = [];
if domain == "Azimuth"
    limits = [0 pi];
elseif domain == "Mask"
    limits = [0 1];
elseif string(options.Scope) == "Shared"
    limits = displayRange(vertcat(samples{:}),string(options.Scaling));
else
    ranges = cellfun(@(values) displayRange(values,string(options.Scaling)), ...
        samples,'UniformOutput',false);
    tileLimits = vertcat(ranges{:});
    limits = [0 1];
    pixelClass = class(tiles{1});
    if ~all(cellfun(@(tile) isa(tile,pixelClass),tiles))
        tiles = cellfun(@double,tiles,'UniformOutput',false);
    elseif isinteger(tiles{1})
        limits(2) = double(intmax(pixelClass));
    end
end
map = colorMap(settings,domain,options);
[pixels,dividers] = renderGroup(1);
present("Tiled overview",pixels,dividers,groupNames,@renderGroup,map,limits,oops.config.GUIStyle(),owner);

    function [pixels,dividers] = renderGroup(index)
        selected = groupIndex == index;
        ranges = [];
        if ~isempty(tileLimits), ranges = tileLimits(selected,:); end
        [pixels,dividers] = oops.render.tileObjectImages( ...
            tiles(selected),ranges,options.Columns,options.Square,limits);
    end
end

function [tiles,samples,keys,names] = collectTiles(project,domain,groupBy)
tiles = {};
samples = {};
keys = strings(0,1);
names = strings(0,1);
for group = reshape(project.Groups,1,[])
    for image = reshape(group.Images,1,[])
        if isempty(image.Objects), continue; end
        switch domain
            case "Intensity", values = oops.analysis.Analyzer.ensureAverageIntensity(image);
            case "Order", values = image.Order;
            case "Azimuth", values = mod(image.Azimuth,pi);
            case "Mask", values = [];
        end
        if isempty(values) && domain ~= "Mask", continue; end
        for object = reshape(image.Objects,1,[])
            if domain == "Mask"
                tile = object.getMask();
                pixels = tile(tile ~= 0);
            else
                [tile,~,mask,valid] = object.getCrop(values);
                pixels = tile(mask);
                if isfloat(tile), tile(~valid) = NaN; end
                if ~any(isfinite(pixels)), continue; end
            end
            switch groupBy
                case "Label"
                    label = object.Label;
                    key = object.LabelID;
                    name = key;
                    if ~isempty(label), name = label.Name; end
                case "Image"
                    key = image.ID;
                    name = group.Name+" / "+image.Name;
                case "Group"
                    key = group.ID;
                    name = group.Name;
            end
            tiles{end+1,1} = tile; %#ok<AGROW>
            samples{end+1,1} = double(pixels(:)); %#ok<AGROW>
            keys(end+1,1) = key; %#ok<AGROW>
            names(end+1,1) = name; %#ok<AGROW>
        end
    end
end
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

function map = colorMap(settings,domain,options)
if string(options.Appearance) == "Tint"
    map = linspace(0,1,256)'.*reshape(options.Tint,1,3);
elseif domain == "Azimuth"
    map = oops.render.azimuthImageColormap(settings.Colormaps);
else
    map = oops.render.colormap(settings.Colormaps,domain);
end
end

function showViewer(title,pixels,dividers,groups,renderGroup,map,limits,style,owner)
fig = uifigure(Theme=style.MATLABTheme,Name=title,Visible="off",Position=[100 100 900 600],Color=style.DialogBackgroundColor);
fig.CloseRequestFcn = @(src,~) oops.app.withDialogFocus(owner,@delete,src);
try
    grid = uigridlayout(fig,[1 1],Padding=0,RowHeight={'1x'},ColumnWidth={'1x'}, ...
        BackgroundColor=style.DialogContentBackgroundColor);
    if ~isempty(groups)
        grid.RowHeight = {'fit','1x'};
        picker = uidropdown(grid,Items=groups,ItemsData=1:numel(groups),Value=1, ...
            ValueChangedFcn=@changeGroup);
        picker.Layout.Row = 1;
    end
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

    function changeGroup(src,event)
        try
            [next,edges] = renderGroup(src.Value);
            labels = string(src.Items);
            showPixels(next,labels(src.Value));
            overlay.setData(edges);
        catch ME
            src.Value = event.PreviousValue;
            oops.Log.EXCEPTION(ME);
            uialert(fig,ME.message,'Tiled overview');
        end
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
