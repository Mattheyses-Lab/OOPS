function [frame,pixels,map,compositeInputs] = imageFrame(project,sourceID,request,frame,bundle,readAuxiliaryPlane)
%IMAGEFRAME Render a browser preview while retaining source pixels for inspection.
    if nargin < 6, readAuxiliaryPlane = @(assignment) assignment.getPlane(); end
    pixels = [];
    map = [];
    compositeInputs = [];
    maxSide = 256;
    if isfield(request,'fullComposite') && request.fullComposite, maxSide = Inf; end
    image = project.ActiveImage;
    if isempty(image)
        frame.Message = "No active image";
        return;
    end
    scale = image.PixelSize;
    frame.Calibration = struct('Value',scale.X,'Unit',scale.UnitX);
    frame.LinkKey = image.ID;
    frame.ViewportKey = image.ID;
    if ismember(sourceID,["IntensityWeightedOrder","IntensityWeightedAzimuth","AzimuthOrderIntensityHSV"])
        if sourceID ~= "IntensityWeightedAzimuth" && isempty(image.Order)
            frame.Message = "Order has not been produced";
            return;
        end
        if sourceID ~= "IntensityWeightedOrder" && isempty(image.Azimuth)
            frame.Message = "Azimuth has not been produced";
            return;
        end
        [planes,parameters] = oops.render.derivedVisualizationInputs(image,sourceID,project.Settings);
        frame.SourceSize = [size(planes.Intensity,2) size(planes.Intensity,1)];
        compositeInputs = struct('Planes',planes,'Parameters',parameters);
        [frame,pixels] = compositeFrame(frame,sourceID,compositeInputs,maxSide);
        return;
    end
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
    if isfield(request,'reuseScalar') && request.reuseScalar
        pixels = request.cachedPixels;
    else
        pixels = stack.getPlane(c,frame.Indices(2),frame.Indices(3));
    end
    frame.SourceSize = [size(pixels,2) size(pixels,1)];

    frame.Channel = stack.Components(c).Name;
    frame.BitDepth = planeBitDepth(pixels);
    if sourceID == "Input" && image.Input.IsFileBacked
        metadata = image.Input.CoreMetadata;
        if isstruct(metadata) && isfield(metadata,'BitsPerSample')
            bits = metadata.BitsPerSample;
            if isnumeric(bits) && isscalar(bits) && isfinite(bits) && bits > 0
                frame.BitDepth = regexprep(frame.BitDepth,'^\d+-bit',string(bits)+"-bit");
            end
        end
    end
    frame.ExcitationPolarization = "";
    switch sourceID
        case "Corrected"
            % The full corrected viewer puts the four analysis planes on C.
            angleIndex = c;
        case {"Input","Calibration","CropCorrected"}
            locations = image.FrameLocations;
            if sourceID ~= "Input" && ...
                    ~isequal(frame.Counts,[image.Input.NumComponents image.Input.SizeZ image.Input.SizeT])
                % The rendered stack falls back to four planes along T.
                locations = [ones(4,2),(1:4)'];
            end
            angleIndex = find(all(locations == frame.Indices,2),1);
        otherwise
            angleIndex = [];
    end
    if ~isempty(angleIndex)
        frame.ExcitationPolarization = string(image.PolarizationAngles(angleIndex)) + "°";
    end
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
    elseif ismember(sourceID,["Azimuth","CropAzimuth","Mask","CropMask"])
        frame.DisplayDomain = erase(sourceID,"Crop");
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
            maps{index} = oops.app.html.componentMap(info,index,sourceID);
            limits{index} = componentLimits(info,index,planes{index});
        end
        frame.BitDepth = "8-bit RGB";
        channelIDs = strings(1,numel(planes));
        if sourceID == "Channels"
            definitions = project.Channels.Channels;
            auxiliaryIDs = [definitions([definitions.IsAuxiliary]).ID];
            channelIDs = [image.PrimaryChannelID auxiliaryIDs];
        end
        names = cellstr("Channel"+(1:numel(planes)));
        parameters = struct('Channels',{cell(1,numel(planes))});
        for index = 1:numel(planes)
            parameters.Channels{index} = struct('ID',channelIDs(index), ...
                'Name',names{index},'Map',maps{index},'Limits',limits{index});
        end
        compositeInputs = struct('Planes',cell2struct(planes,names,2),'Parameters',parameters);
        [frame,pixels] = compositeFrame(frame,sourceID,compositeInputs,maxSide);
    elseif size(pixels,3) ~= 3
        map = oops.app.html.componentMap(info,c,sourceID);
        limits = componentLimits(info,c,pixels);
        if isempty(map), map = gray(256); end
        if ~request.reuseScalar && max(frame.SourceSize) > maxSide
            frame = oops.app.html.encodeFrame(frame,pixels,map,limits,true,maxSide);
            frame.ScalarPreview = struct('Limits',limits,'LUT',map);
        else
            frame.ScalarLimits = limits;
            frame.ScalarLUT = map;
            if ~isfield(request,'reuseScalar') || ~request.reuseScalar
                samples = oops.app.html.scalarDisplaySamples(pixels,sourceID);
                frame.ScalarPlane = matlabx.ui.html.encodeScalarPlane(samples);
            end
        end
    else
        frame.RasterPreview = max(frame.SourceSize) > maxSide;
        frame = oops.app.html.encodeFrame(frame,pixels,[],[],frame.RasterPreview,maxSide);
    end
end

function [frame,pixels] = compositeFrame(frame,sourceID,inputs,maxSide)
%COMPOSITEFRAME Keep the full coordinate extent while rendering a smaller preview.
    pixels = im2uint8(oops.app.html.compositeRGB(sourceID,inputs,maxSide));
    frame.CompositeParameters = inputs.Parameters;
    frame.CompositeFullResolution = isequal(frame.SourceSize,[size(pixels,2) size(pixels,1)]);
    frame.BitDepth = "8-bit RGB";
    frame.Integer = true;
    frame = oops.app.html.encodeFrame(frame,pixels,[],[],false);
end

function text = planeBitDepth(pixels)
%PLANEBITDEPTH Describe scalar data or the RGB preview supplied to the viewer.
    switch class(pixels)
        case 'logical', text = "1-bit";
        case {'uint8','int8'}, text = "8-bit";
        case {'uint16','int16'}, text = "16-bit";
        case {'uint32','int32'}, text = "32-bit";
        case {'uint64','int64'}, text = "64-bit";
        case 'single', text = "32-bit float";
        case 'double', text = "64-bit float";
        otherwise, text = "";
    end
    if size(pixels,3) == 3, text = "8-bit RGB"; end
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
