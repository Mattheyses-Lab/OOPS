% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function session = renderSession(getContext,send)
%RENDERSESSION Own decoded source planes, frame replies, crop products, and cache pins.
% GETCONTEXT reads the current project and revision counters at dispatch time.
% SEND publishes replies through the controller's existing uihtml bridge.

    % Overlay data for the active object's crop panes. It holds the image and object IDs,
    % the encoded crop mask, and an SVG path for the midline when available. The cache key
    % identifies the crop settings and geometry used to build these layers.
    cropLayers = [];

    % Cached crop sources, source metadata, and crop geometry for the active object.
    % The four object panes share this bundle so their crops use the same origin.
    cropBundle = [];

    % ID of the image whose corrected stack has been pinned in the model cache.
    pinnedImage = "";

    % Calibration IDs used to generate the pinned corrected stack.
    pinnedCalibration = strings(0,1);

    % The browser sets this flag while an object crop or plot is visible.
    showingObjectViews = false;

    % The browser sets this flag while a Channels pane needs auxiliary planes.
    showingChannels = false;

    % Cache entries pair an assignment handle with the plane read for that assignment.
    auxiliaryPlanes = struct('Assignment',{},'Pixels',{});

    % ID of the image that owns the cached auxiliary planes.
    auxiliaryImageID = "";

    % Frame token sent with the pixels and echoed by pixel hover requests.
    token = 0;

    % Cache the cropped mask so the four object panes can reuse its encoded raster.
    cropMask = oops.app.html.image.emptyMask();

    % One entry per viewport slot, holding its latest frame, source pixels for hover
    % readout, and any cached inputs for rendering a composite.
    frames = repmat(emptyPlane(),1,6);

    % Retain the most recent reply for a second pane requesting the same source and
    % indices.
    lastRender = [];

    % Monotonic key assigned whenever the encoded pixels of a mask change.
    maskToken = 0;

    % The controller supplies model changes and routes browser requests. This session
    % owns the data reused between requests from the same workspace.
    session = struct('render',@render,'prefetch',@prefetchComposite,'replyPixel',@replyPixel, ...
        'updateLimits',@updateCompositeLimits,'readAuxiliaryPlane',@readAuxiliaryPlane, ...
        'cacheMask',@cacheMask,'publishCropLayers',@publishCropLayers, ...
        'setObjectViews',@setObjectViews,'setChannelView',@setChannelView, ...
        'invalidateFrames',@invalidateFrames,'invalidateReply',@invalidateReply, ...
        'invalidateCrop',@invalidateCrop,'clearCropLayers',@clearCropLayers,'updateImage',@updateImage, ...
        'releaseObjectStack',@releaseObjectStack,'auxiliaryMiB',@auxiliaryMiB,'reset',@reset);

    function publishCropLayers()
    %PUBLISHCROPLAYERS Resend cached crop overlays when the browser finishes mounting.

        if ~isempty(cropLayers), send("cropLayers",oops.app.html.scalarText(cropLayers)); end
    end

    function setObjectViews(visible)
    %SETOBJECTVIEWS Retain the corrected stack and crop sources while object views use them.

        showingObjectViews = visible;
        if ~visible
            releaseObjectStack();
            cropBundle = [];
        end
    end

    function setChannelView(visible)
    %SETCHANNELVIEW Keep resident auxiliary planes only while Channels is displayed.

        showingChannels = visible;
        if ~visible
            auxiliaryPlanes = auxiliaryPlanes([]);
            auxiliaryImageID = "";
        end
    end

    function invalidateFrames()
    %INVALIDATEFRAMES Release source buffers and the memoized frame reply.

        frames = repmat(emptyPlane(),1,6);
        lastRender = [];
    end

    function invalidateReply()
    %INVALIDATEREPLY Clear only the reply shared by equivalent pane requests.

        lastRender = [];
    end

    function invalidateCrop(includeLayers)
    %INVALIDATECROP Clear crop sources and, when requested, their cached overlays.

        cropBundle = [];
        if includeLayers, cropLayers = []; end
    end

    function clearCropLayers()
    %CLEARCROPLAYERS Drop crop overlays after a full-image geometry change.

        cropLayers = [];
    end

    function updateImage(image)
    %UPDATEIMAGE Drop stale auxiliary planes and release a pin for a previous image.

        imageID = "";
        if ~isempty(image), imageID = image.ID; end

        if isempty(image) || imageID ~= auxiliaryImageID
            auxiliaryPlanes = auxiliaryPlanes([]);
            auxiliaryImageID = "";
        else
            % Retain cached planes only for assignment handles still owned by the image.
            assignments = image.AuxiliaryChannels;
            auxiliaryPlanes = auxiliaryPlanes(arrayfun(@(entry) isvalid(entry.Assignment) && ...
                any(assignments == entry.Assignment),auxiliaryPlanes));
        end

        if pinnedImage ~= "" && pinnedImage ~= imageID, releaseObjectStack(); end
    end

    function value = auxiliaryMiB()
    %AUXILIARYMIB Report auxiliary buffers owned by this session in mebibytes.

        value = sum(arrayfun(@(entry) ...
            oops.runtime.CacheManager.valueBytes(entry.Pixels),auxiliaryPlanes))/(1024^2);
    end

    function reset()
    %RESET Release cached data before the controller replaces the project.

        releaseObjectStack();
        invalidateFrames();
        invalidateCrop(true);
        auxiliaryPlanes = auxiliaryPlanes([]);
        auxiliaryImageID = "";
        cropMask = oops.app.html.image.emptyMask();
    end

    function updateCompositeLimits(result)
    %UPDATECOMPOSITELIMITS Synchronize cached inputs when the browser handles the commit.

        project = getContext();

        for k = 1:numel(frames)
            if isempty(frames(k).CompositeInputs) || frames(k).Frame.LinkKey ~= result.ImageID, continue; end
            if frames(k).Key ~= "Channels" && result.Domain == "Intensity" && ...
                    result.ChannelID ~= project.ActiveImage.PrimaryChannelID, continue; end
            parameters = compositeLimits(frames(k).CompositeInputs.Parameters, ...
                result.Domain,result.ChannelID,result.Limits);
            frames(k).CompositeInputs.Parameters = parameters;
        end
    end

    function parameters = compositeLimits(parameters,domain,channel,limits)
    %COMPOSITELIMITS Replace one display range in the cached parameters for a composite.

        if isfield(parameters,'Channels')
            if domain ~= "Intensity", return; end
            for k = 1:numel(parameters.Channels)
                if parameters.Channels{k}.ID == channel
                    parameters.Channels{k}.Limits = limits;
                end
            end
        elseif isfield(parameters,domain+"Limits") && ~isempty(parameters.(domain+"Limits"))
            parameters.(domain+"Limits") = limits;
        end
    end

    function prefetchComposite(request)
    %PREFETCHCOMPOSITE Send one bounded block of the current pane's source planes.

        [project,revision,objectRevision] = getContext();

        reply = struct('Pane',request.pane,'Key',request.key,'Row',request.row);

        % Resolve the parent image used to validate the request and locate its data.
        image = project.ActiveImage;

        % Read the pane’s cached pixels and frame metadata before answering this request.
        cached = frames(request.pane);

        % A scalar preview requests one plane. An RGB preview requests its three
        % components. A composite uses its named source planes.
        scalarPreview = isfield(cached.Frame,'ScalarPreview');
        rasterPreview = isfield(cached.Frame,'RasterPreview') && cached.Frame.RasterPreview;

        if request.revision == revision && ~isempty(image) && ...
                (scalarPreview || rasterPreview || ~isempty(cached.CompositeInputs)) && ...
                ismember(cached.Frame.LinkKey,[image.ID,"calibration:"+image.ID]) && ...
                image.ID == string(request.image) && cached.Key == string(request.source) && ...
                (~startsWith(cached.Key,"Crop") || ...
                    (request.objectRevision == objectRevision && cached.ObjectRevision == objectRevision)) && ...
                isequal(cached.Frame.Indices,reshape(double(request.indices),1,3))
            if scalarPreview
                % Collect the ordered names used to label or address the returned values.
                names = {'Scalar'};
            elseif rasterPreview
                names = {'Red','Green','Blue'};
            else
                planes = cached.CompositeInputs.Planes;
                names = fieldnames(planes);
                names = names(~structfun(@isempty,planes));
            end

            % The browser can omit planes it already holds for this image revision.
            if isfield(request,'names')
                names = names(ismember(string(names),string(request.names)));
            end
            if isempty(names)
                send("compositePrefetch",oops.app.html.scalarText(reply));
                return;
            end

            % Read the full-resolution image dimensions rather than the dimensions of the
            % displayed preview.
            [width,height] = deal(cached.Frame.SourceSize(1),cached.Frame.SourceSize(2));

            % Budget the unencoded payload using the class sent for each plane.
            if rasterPreview
                bytesPerPixel = 3;
            elseif scalarPreview
                sample = oops.app.html.image.scalarDisplaySamples(cached.Pixels(1),cached.Key);
                info = whos('sample');
                bytesPerPixel = info.bytes;
            else
                bytesPerPixel = 0;

                for k = 1:numel(names)
                    values = planes.(names{k});
                    sample = oops.app.html.image.scalarDisplaySamples(values(1),cached.Key);
                    info = whos('sample');
                    bytesPerPixel = bytesPerPixel + info.bytes;
                end
            end

            % Compute how many complete image rows fit in the raw payload budget.
            rowsPerBlock = max(1,floor(256*1024/(bytesPerPixel*width)));

            % Limit the last block to the rows that remain in the image.
            rows = request.row:min(height,request.row+rowsPerBlock-1);

            % Collect each named plane for just these rows before encoding it for the
            % bridge.
            block = struct();

            for k = 1:numel(names)
                % Read the stable property name or the display name required by this
                % operation.
                name = names{k};

                if scalarPreview
                    samples = oops.app.html.image.scalarDisplaySamples(cached.Pixels(rows,:),cached.Key);
                elseif rasterPreview
                    samples = im2uint8(cached.Pixels(rows,:,k));
                else
                    values = planes.(name);
                    samples = oops.app.html.image.scalarDisplaySamples(values(rows,:),cached.Key);
                end

                block.(name) = samples;
            end

            reply.Planes = oops.app.html.image.renderedPlanes(block,revision);
            reply.NextRow = rows(end)+1;
            reply.Height = height;
        end
        send("compositePrefetch",oops.app.html.scalarText(reply));
    end

    function render(request)
    %RENDER Answer a pane request with the current plot, image frame, or temporary drag preview.

        [project,revision,objectRevision,~,measurementRevision,plotScopeRevision] = getContext();

        response = oops.app.html.image.emptyFrame(request);

        % The source ID distinguishes raw and derived images, object crops, and plots.
        sourceID = string(request.source);

        % Crop sources depend on the active object in addition to the active image.
        crop = startsWith(sourceID,"Crop");

        % Crops and single-object plots must match the current object revision.
        objectSource = crop || ismember(sourceID,["IntensityFit","MidlineScan"]);

        % Project-wide measurement plots use a separate revision from image content.
        measurementPlot = ismember(sourceID,["Scatterplot","Swarmplot","PolarHistogram"]);

        % Use the revision for the requested content when rejecting stale requests.
        sourceRevision = revision;

        if measurementPlot, sourceRevision = measurementRevision; end
        if isempty(project) || request.revision ~= sourceRevision || ~ismember(request.pane,1:numel(frames)) || ...
                (objectSource && request.objectRevision ~= objectRevision)
            send("frame",response);
            return;
        end

        % Look up the cached reply and plane used by the requesting viewport slot.
        index = request.pane;

        % Read the pane’s cached pixels and frame metadata before answering this request.
        cached = frames(index);

        % Compare the cached image, source, indices, and object revision before reusing
        % samples.
        samePlane = ~request.live && cached.Key == sourceID && cached.Token ~= 0 && ...
            ~isempty(project.ActiveImage) && cached.Frame.LinkKey == project.ActiveImage.ID && ...
            isequal(cached.Frame.Indices,reshape(double(request.indices),1,3)) && ...
            (~crop || cached.ObjectRevision == objectRevision);
        % A matching browser token confirms that the pane already holds this scalar plane.
        request.reuseScalar = samePlane && ~request.composite && ...
            isfield(request,'scalarToken') && cached.Token == request.scalarToken && ...
            (isfield(cached.Frame,'ScalarLimits') || isfield(cached.Frame,'ScalarPreview'));
        if request.reuseScalar, request.cachedPixels = cached.Pixels; end
        request.fullComposite = isfield(request,'fullComposite') && request.fullComposite;

        % Build a reusable key only for committed renders that send new data.
        renderKey = "";

        if ~request.live && ~request.reuseScalar
            renderKey = string(jsonencode({sourceID,request.indices,request.composite, ...
                revision,objectRevision,measurementRevision,plotScopeRevision,request.plotRevision,request.fullComposite}));
            if ~isempty(lastRender) && lastRender.Key == renderKey
                response = lastRender.Response;
                response.Pane = index;
                response.Request = request.request;

                if lastRender.Pixels.Token ~= 0, frames(index) = lastRender.Pixels; end
                send("frame",response);
                return;
            end
        end

        if request.live
            response = liveFrame(response,request,cached,project,sourceID,objectSource,objectRevision);
        elseif measurementPlot || ismember(sourceID,["IntensityFit","MidlineScan"])
            % Supply a pinned corrected stack only when the intensity fit needs its four
            % angles.
            corrected = [];

            if sourceID == "IntensityFit" && ~isempty(project.ActiveObject)
                corrected = objectStack();
            end

            response.Plot = oops.app.html.scalarText(oops.app.html.plot.plotSpec(project,sourceID,corrected,@readAuxiliaryPlane));
            response.PlotKey = string(sourceRevision);

            if isfield(request,'plotRevision'), response.PlotKey = response.PlotKey + ":" + request.plotRevision; end
            if objectSource, response.PlotKey = response.PlotKey + ":" + objectRevision; end
        else
            % Pass a shared parent-coordinate crop bundle when drawing an object image.
            bundle = [];

            if crop && ~isempty(project.ActiveObject), bundle = prepareCrop(); end
            [response,pixels,map,compositeInputs] = oops.app.html.image.imageFrame(project,sourceID,request,response,bundle,@readAuxiliaryPlane);

            if ~isempty(pixels)
                % Give the new frame its own token before storing samples for later hover
                % or block requests.
                token = token+1;
                response.Token = token;

                % Keep the reply metadata in the pane cache. Drop encoded copies of pixels
                % that can be regenerated.
                cachedFrame = response;
                cachedFrame.PNG = "";

                if isfield(cachedFrame,'ScalarPlane'), cachedFrame = rmfield(cachedFrame,'ScalarPlane'); end
                frames(index) = struct('Token',token,'Pixels',pixels,'Map',map, ...
                    'Key',sourceID,'ObjectRevision',objectRevision,'Frame',cachedFrame, ...
                    'CompositeInputs',compositeInputs);
            end
        end

        if renderKey ~= "" && (response.Token ~= 0 || ~isempty(response.Plot))
            cached = emptyPlane();

            if response.Token ~= 0, cached = frames(index); end
            lastRender = struct('Key',renderKey,'Response',response,'Pixels',cached);
        end
        send("frame",response);
    end

    function response = liveFrame(response,request,cached,project,sourceID,objectSource,objectRevision)
    %LIVEFRAME Render a temporary threshold or display edit from cached source samples.

        if isfield(request,'segmentation')
            % Read the temporary algorithm parameter and the image ID being previewed.
            preview = request.segmentation;

            % Resolve the parent image used to validate the request and locate its data.
            image = project.ActiveImage;

            if sourceID == "Mask" && cached.Key == sourceID && cached.Token ~= 0 && ...
                    ~isempty(image) && image.ID == string(preview.image) && ...
                    project.Settings.Segmentation.Algorithm == string(preview.algorithm) && ...
                    ~isempty(image.SegmentationParameters) && ...
                    image.SegmentationParameters.Algorithm == string(preview.algorithm)
                definition = oops.analysis.segment.algorithms(string(preview.algorithm));
                parameter = definition.ParameterDefinitions;

                if ~isempty(definition.PreviewFcn) && any([parameter.Adjustable] & [parameter.Name] == string(preview.name))
                    % Preview threshold and filtering without changing committed objects.
                    oops.analysis.Analyzer.ensureSegmentationCache(image);

                    % Copy the committed recipe with the drag value for this preview.
                    recipe = image.SegmentationParameters.withParameter(string(preview.name),preview.value);

                    % Recompute candidate foreground pixels from the retained
                    % segmentation cache.
                    candidate = definition.PreviewFcn(image.Results.Segmentation,recipe);

                    % Apply the same object filtering used for a committed mask.
                    mask = oops.analysis.segment.filter(candidate,image.Results.AverageIntensity,recipe);
                    response = cached.Frame;
                    response.Request = request.request;
                    response = oops.app.html.image.encodeFrame(response,mask,cached.Map,[0 1],true);
                end
            end
            return;
        end

        % Convert the browser limit pair to a row for scaling the plane.
        limits = reshape(double(request.limits),1,[]);

        if cached.Token ~= 0 && cached.Key == sourceID && ...
                (~objectSource || cached.ObjectRevision == objectRevision) && ...
                isequal(cached.Frame.Indices,reshape(double(request.indices),1,[])) && ...
                numel(limits) == 2 && all(isfinite(limits)) && limits(1) < limits(2)
            % Resolve the settings domain that owns this option.
            domain = string(request.domain);

            % Resolve the semantic channel used by this request.
            channel = string(request.channel);
            response = cached.Frame;
            response.Request = request.request;

            if ~isempty(cached.CompositeInputs) && cached.Frame.LinkKey == project.ActiveImage.ID && ...
                    (sourceID ~= "Channels" || request.composite)
                % Copy the named planes and change only the display parameters
                % affected by the drag.
                inputs = cached.CompositeInputs;
                inputs.Parameters = compositeLimits(inputs.Parameters,domain,channel,limits);

                % Draw a capped RGB preview while the browser is still receiving full-
                % resolution samples.
                rgb = oops.render.compositeRGB(sourceID,inputs,256);
                response = oops.app.html.image.encodeFrame(response,rgb,[],[],false);
            elseif ~isempty(cached.Map) && cached.Frame.DisplayDomain == domain && cached.Frame.DisplayChannel == channel
                % A viewport adjustment draft may preview a LUT that has not been saved.
                map = cached.Map;
                if isfield(request,'lut') && isnumeric(request.lut) && ...
                        size(request.lut,2) == 3 && size(request.lut,1) >= 2 && ...
                        all(isfinite(request.lut) & request.lut >= 0 & request.lut <= 1,'all')
                    map = request.lut;
                end
                response = oops.app.html.image.encodeFrame(response,cached.Pixels,map,limits,true);
            end
        end
    end

    function pixels = readAuxiliaryPlane(assignment)
    %READAUXILIARYPLANE Retain only assignments used by the visible Channels view.

        project = getContext();

        if ~showingChannels
            % Read the numeric plane needed for this render, crop, or pixel query.
            pixels = assignment.getPlane();
            return;
        end

        id = project.ActiveImage.ID;

        if auxiliaryImageID ~= id
            auxiliaryPlanes = auxiliaryPlanes([]);
            auxiliaryImageID = id;
        end

        index = find(arrayfun(@(entry) isvalid(entry.Assignment) && entry.Assignment == assignment,auxiliaryPlanes),1);

        if isempty(index)
            pixels = assignment.getPlane();
            auxiliaryPlanes(end+1) = struct('Assignment',assignment,'Pixels',pixels);
        else
            pixels = auxiliaryPlanes(index).Pixels;
        end
    end

    function bundle = prepareCrop()
    %PREPARECROP Share one aligned crop bundle across the displayed quadrants.

        [project,revision,objectRevision,geometryRevision] = getContext();

        object = project.ActiveObject;
        display = project.Settings.ObjectDisplay;
        layerKey = string(geometryRevision) + ":" + object.ID + ":" + display.CropMargin + ":" + string(display.SquareCrop);
        key = string(revision) + ":" + layerKey;

        if isempty(cropBundle) || cropBundle.Key ~= key
            [sources,info,mask,geometry] = oops.render.objectSources( ...
                object,project.Settings,Corrected=objectStack());
            cropBundle = struct('Key',key,'Sources',{sources},'Info',info,'Geometry',geometry);
            oops.Log.DEBUG("Built object viewer crops for " + object.Name + ".");

            if isempty(cropLayers) || cropLayers.Key ~= layerKey
                cropMask = cacheMask(cropMask,layerKey,mask);
                midline = "";

                if oops.analysis.midline.hasUsableMidline(object.Midline)
                    points = object.Midline-0.5;
                    midline = string(sprintf('M%.5g %.5g%s',points(1,:),sprintf('L%.5g %.5g',points(2:end,:).')));
                end

                cropLayers = struct('Key',layerKey,'ImageID',object.Parent.ID,'ObjectID',object.ID, ...
                    'GeometryRevision',geometryRevision,'ObjectRevision',objectRevision, ...
                    'Mask',cropMask.Payload,'MidlinePath',midline);
                send("cropLayers",oops.app.html.scalarText(cropLayers));
            end
        end

        bundle = cropBundle;
    end

    function corrected = objectStack()
    %OBJECTSTACK Read the active image stack and pin it while object views need repeated crops.

        project = getContext();

        image = project.ActiveImage;
        ids = image.Parent.CalibrationIDs;
        cache = project.CacheManager;
        corrected = oops.analysis.Analyzer.correctedStack(image);

        if showingObjectViews && ~cache.isCorrectedPinned(image.ID,ids)
            cache.pinCorrected(image.ID,ids,corrected);
            pinnedImage = image.ID;
            pinnedCalibration = ids;
        end
    end

    function releaseObjectStack()
    %RELEASEOBJECTSTACK Release the corrected stack pinned for the previous object image.

        project = getContext();

        if pinnedImage ~= "" && ~isempty(project) && ...
                project.CacheManager.isCorrectedPinned(pinnedImage,pinnedCalibration)
            project.CacheManager.releasePinnedCorrected();
        end

        pinnedImage = "";
        pinnedCalibration = strings(0,1);
    end

    function replyPixel(request)
    %REPLYPIXEL Read a pixel from the pane frame that requested the hover value.

        if ~ismember(request.pane,1:numel(frames)), return; end
        frame = frames(request.pane);
        x = request.x;
        y = request.y;

        if frame.Token ~= request.token || isempty(frame.Pixels) || ...
                x ~= fix(x) || y ~= fix(y) || x < 1 || y < 1 || ...
                x > frame.Frame.SourceSize(1) || y > frame.Frame.SourceSize(2)
            return;
        end

        % Map full-image coordinates onto the navigation preview if it was sampled.
        extent = [size(frame.Pixels,2),size(frame.Pixels,1)];
        sample = 1+round(([x y]-1).*(extent-1)./max(1,frame.Frame.SourceSize-1));
        value = join(compose("%.6g",reshape(double(frame.Pixels(sample(2),sample(1),:)),[],1)),", ");
        send("pixel",struct('Pane',request.pane,'Token',request.token,'X',x,'Y',y,'Value',value));
    end

    function cached = cacheMask(cached,id,mask)
    %CACHEMASK Reuse alpha PNG bytes while geometry and mask pixels match.

        if cached.ID == id && isequal(cached.Mask,mask), return; end
        maskToken = maskToken+1;
        png = "";

        if ~isempty(mask), png = matlabx.ui.html.encodeMask(mask); end
        % Read the pane’s cached pixels and frame metadata before answering this request.
        cached = struct('ID',id,'Mask',mask,'Payload', ...
            struct('Key',maskToken,'PNG',png,'Size',[size(mask,2) size(mask,1)]));
    end

end

function plane = emptyPlane()
%EMPTYPLANE Initialize one pane cache before it has a frame or source pixels.

    plane = struct('Token',0,'Pixels',[],'Map',[],'Key',"",'ObjectRevision',0,'Frame',[],'CompositeInputs',[]);
end
