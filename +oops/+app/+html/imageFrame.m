function [frame,pixels,map,compositePreview] = imageFrame(project,sourceID,request,frame,bundle,readAuxiliaryPlane)
%IMAGEFRAME Render a browser preview while retaining source pixels for inspection.
    if nargin < 6, readAuxiliaryPlane = @(assignment) assignment.getPlane(); end
    compositePreview = [];
    pixels = [];
    map = [];
    image = project.ActiveImage;
    if isempty(image)
        frame.Message = "No active image";
        return;
    end
    frame.LinkKey = image.ID;
    frame.ViewportKey = image.ID;
    if startsWith(sourceID,"Crop")
        object = project.ActiveObject;
        if isempty(object)
            frame.Message = "No active object";
            return;
        end
        if nargin < 5 || isempty(bundle)
            [sources,info,~,geometry] = oops.render.objectSources(object,project.Settings);
            bundle = struct('Sources',{sources},'Info',info,'Geometry',geometry);
        end
        slot = find(sourceID == ["CropCorrected","CropOrder","CropMask","CropAzimuth"],1);
        stack = bundle.Sources{slot};
        info = bundle.Info(slot);
        frame.Origin = bundle.Geometry.OriginRC([2 1])-1;
        frame.Title = object.Name + " — " + info.Title;
        frame.ViewportKey = image.ID + ":crop:" + object.ID;
    else
        [stack,info] = oops.render.source(image,sourceID,project.Settings,ReadAuxiliaryPlane=readAuxiliaryPlane);
        frame.Title = info.Title;
        if sourceID == "Calibration"
            frame.LinkKey = "calibration:" + image.ID;
            frame.ViewportKey = frame.LinkKey;
        end
    end
    if ~info.Available
        frame.Message = info.Reason;
        return;
    end

    frame.Counts = [stack.NumComponents stack.SizeZ stack.SizeT];
    frame.Indices = max(1,min(frame.Counts,reshape(double(request.indices),1,3)));
    c = frame.Indices(1);
    pixels = stack.getPlane(c,frame.Indices(2),frame.Indices(3));
    frame.SourceSize = [size(pixels,2) size(pixels,1)];

    frame.Channel = stack.Components(c).Name;
    frame.Integer = isinteger(pixels) || islogical(pixels);
    frame.DisplayDomain = "";
    frame.DisplayChannel = "";
    if ismember(sourceID,["Input","Corrected","AverageIntensity","Channels","CropCorrected"])
        frame.DisplayDomain = "Intensity";
        frame.DisplayChannel = image.PrimaryChannelID;
        if sourceID == "Channels" && c > 1
            definitions = project.Channels.Channels;
            definitions = definitions([definitions.IsAuxiliary]);
            frame.DisplayChannel = definitions(c-1).ID;
        end
    elseif ismember(sourceID,["Order","CropOrder"])
        frame.DisplayDomain = "Order";
    end

    frame.CompositeAvailable = stack.NumComponents > 1 && ~any([stack.Components.IsRGB]);
    frame.Composite = frame.CompositeAvailable && isfield(request,'composite') && request.composite;
    if frame.Composite
        planes = cell(1,stack.NumComponents);
        maps = cell(size(planes));
        limits = cell(size(planes));
        for index = 1:stack.NumComponents
            planes{index} = pixels;
            if index ~= c
                planes{index} = stack.getPlane(index,frame.Indices(2),frame.Indices(3));
            end
            maps{index} = componentMap(info,index,sourceID);
            limits{index} = componentLimits(info,index,planes{index});
        end
        if sourceID == "Channels" && nargout >= 4
            % Keep bounded scalar previews so dragging needs neither file reads nor a new stack.
            scale = min(1,512/max(frame.SourceSize));
            rows = round(linspace(1,size(pixels,1),max(1,round(size(pixels,1)*scale))));
            columns = round(linspace(1,size(pixels,2),max(1,round(size(pixels,2)*scale))));
            samples = cellfun(@(plane) plane(rows,columns),planes,'UniformOutput',false);
            definitions = project.Channels.Channels;
            auxiliaryIDs = [definitions([definitions.IsAuxiliary]).ID];
            compositePreview = struct('ChannelIDs',[image.PrimaryChannelID auxiliaryIDs], ...
                'Planes',{samples},'Maps',{maps},'Limits',{limits});
        end
        rgb = oops.app.html.channelComposite(planes,maps,limits);
        frame = oops.app.html.encodeFrame(frame,rgb,[],[],false);
    elseif size(pixels,3) ~= 3
        map = componentMap(info,c,sourceID);
        frame = oops.app.html.encodeFrame(frame,pixels,map,componentLimits(info,c,pixels),false);
    else
        frame = oops.app.html.encodeFrame(frame,pixels,[],[],false);
    end
end

function limits = componentLimits(info,index,pixels)
%COMPONENTLIMITS Resolve the configured limits for one scalar component.
    limits = info.CLim;
    if isfield(info,'ComponentCLims') && numel(info.ComponentCLims) >= index && ~isempty(info.ComponentCLims{index})
        limits = info.ComponentCLims{index};
    end
    if isempty(limits) || limits(1) >= limits(2)
        values = double(pixels(isfinite(pixels)));
        if isempty(values), values = 0; end
        limits = [min(values) max(values)];
        if limits(1) >= limits(2), limits(2) = limits(1)+1; end
    end
end

function map = componentMap(info,index,sourceID)
%COMPONENTMAP Follow the configured component color or lookup table.
    map = info.Colormap;
    if sourceID ~= "Channels" && info.ComponentColorMode == "colors" && numel(info.ComponentColors) >= index
        color = info.ComponentColors{index};
        if ~isnumeric(color)
            if string(color) == "gray"
                color = [1 1 1];
            else
                color = matlabx.colors.names.toRGB(string(color),Palette="MATLAB");
            end
        end
        map = linspace(0,1,256).'*color;
    elseif isfield(info,'ComponentColormaps') && numel(info.ComponentColormaps) >= index ...
            && ~isempty(info.ComponentColormaps{index})
        map = info.ComponentColormaps{index};
    end
end
