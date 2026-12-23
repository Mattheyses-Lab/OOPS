function fig = imageViewerDemo(files,options)
%IMAGEVIEWERDEMO Explore an HTML-backed image viewer in a MATLAB figure.
%   FIG = IMAGEVIEWERDEMO() opens MATLAB's rice.png with a threshold mask.
%   Use File > Open Images to load more files. FIG = IMAGEVIEWERDEMO(FILES)
%   opens the supplied paths instead. Use File > Save Image As to write
%   the selected image to PNG. The plot shows the selected image's source
%   intensity histogram or generated data in polar, scatter, and violin
%   plots. Display adjustments affect only the image preview.
%   Theme accepts a MATLABX theme, registry ID, or theme override struct.

% matlabx - MATLAB utilities for app building, image display, and analysis.
% Copyright (C) 2026 William Dean
%
% This program is free software; you can redistribute it and/or modify it
% under the terms of the GNU General Public License as published by the Free
% Software Foundation; either version 2 of the License, or (at your option)
% any later version.
%
% This program is distributed in the hope that it will be useful, but WITHOUT
% ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
% FOR A PARTICULAR PURPOSE. See the GNU General Public License for more
% details.
%
% You should have received a copy of the GNU General Public License along
% with this program. If not, see <https://www.gnu.org/licenses/>.

    arguments
        files string = strings(0,1)
        options.Theme = []
    end

    % Retain the file list and the PNG bytes for the current selection.
    % Remember the bundled image path so its mask also loads on reselection.
    ricePath = fullfile(string(matlabroot),"toolbox","images","imdata","rice.png");
    paths = strings(0,1);
    selected = 0;
    png = uint8([]);
    fileImage = [];
    fileLimits = {};
    fileAlpha = [];
    filePreviews = struct('Key',{},'PNG',{},'Colorbar',{},'Histogram',{},'DisplayHistogram',{},'Limits',{},'Reduced',{});
    fileFrame = struct('Token',0,'Pixels',[]);
    % Cache one frame per workspace pane.
    paneFrames = repmat(fileFrame,1,8);
    frameToken = 0;

    % Subscribe to the active logger without changing its configured sinks.
    logger = matlabx.Log.get();
    logReady = false;

    % Place the entire viewer in one HTML document.
    fig = uifigure(Name="HTML image viewer",Position=[100 100 1450 850]);
    movegui(fig,"center");
    layout = uigridlayout(fig,[1 1],Padding=[0 0 0 0]);
    % Keep the prototype's native palette unless a MATLABX theme is supplied.
    theme = [];
    if ~isempty(options.Theme)
        theme = matlabx.ui.themes.resolve(fig,options.Theme);
        matlabx.ui.themes.applyWindow(fig,theme);
    end
    source = viewerMarkup(string(fig.Theme.BaseColorStyle),theme);
    viewer = uihtml(layout,HTMLSource=source,HTMLEventReceivedFcn=@handleEvent);
    subscription = addlistener(logger,'EntryAdded',@appendLogEntry);
    fig.DeleteFcn = @(~,~) closeViewer();
    publish(emptyFileState());

    if isempty(files) && isfile(ricePath)
        addImages(ricePath);
    elseif ~isempty(files)
        addImages(files);
    end

    function handleEvent(component,event)
    %HANDLEEVENT Route the HTML menu and list events to MATLAB.
        switch string(event.HTMLEventName)
            case "open"
                [names,folder] = uigetfile(imageFilters(),'Open Images','MultiSelect','on');
                if isequal(names,0) || ~isvalid(fig), return; end
                % Raise the viewer before decoding the selected images.
                focus(fig);
                drawnow nocallbacks
                addImages(fullfile(string(folder),string(names)));
            case "select"
                % The browser sends the one-based index of the selected file.
                index = event.HTMLEventData;
                if isnumeric(index) && isscalar(index) && ismember(index,1:numel(paths))
                    showImage(index);
                end
            case "save"
                saveImage();
            case "svgOutput"
                try
                    matlabx.ui.html.outputGraphic(event.HTMLEventData,Owner=fig);
                catch exception
                    logger.error(exception,Source="HTML viewer");
                    uialert(fig,exception.message,"Graphic Output Failed");
                end
            case "previewStatus"
                % Retain the browser result for diagnosing preview issues.
                setappdata(component,'PreviewStatus',event.HTMLEventData);
            case "plotSelection"
                % Keep the latest selected point indices and their pane available.
                selection = event.HTMLEventData;
                setappdata(component,'PlotSelection',selection.indices);
                setappdata(component,'PlotSelectionPane',selection.pane);
            case "logReady"
                % Send recent history once the browser has installed its handlers.
                entries = logger.Entries;
                recent = entries(max(1,end-199):end);
                sendEventToHTMLSource(component,"logHistory",arrayfun(@matlabx.ui.html.logRecord,recent));
                logReady = true;
            case "sampleLog"
                sampleLog();
            case "filePlane"
                sendFilePlane(component,event.HTMLEventData);
            case "pixelValue"
                sendPixelValue(component,event.HTMLEventData);
            case "lutPreviews"
                sendEventToHTMLSource(component,"lutPreviews",lutPreviews(event.HTMLEventData));
        end
    end

    function closeViewer()
    %CLOSEVIEWER Detach from the logger when the viewer closes.
        delete(subscription);
    end

    function appendLogEntry(~,event)
    %APPENDLOGENTRY Forward one structured entry after the console is ready.
        if logReady && isvalid(viewer)
            sendEventToHTMLSource(viewer,"logEntry",matlabx.ui.html.logRecord(event.Entry));
        end
    end

    function sampleLog()
    %SAMPLELOG Exercise the real logger and include a caught exception stack.
        logger.debug("Preview cache checked.",Source="HTML viewer");
        logger.info("Image display settings updated.",Source="HTML viewer");
        logger.warn("Sample warning for the log console.",Source="HTML viewer");
        try
            error("matlabx:html:DemoLog","Sample error with a MATLAB stack trace.");
        catch exception
            logger.error(exception,Source="HTML viewer");
        end
    end

    function addImages(newPaths)
    %ADDIMAGES Add unique paths and display the first file from this batch.
        paths = unique([paths; newPaths(:)],'stable');
        % Find the first requested file even if it was already loaded.
        index = find(paths == newPaths(1),1);
        showImage(index);
    end

    function showImage(index)
    %SHOWIMAGE Read an ordinary image or the first plane of a Bio-Formats series.
        selected = index;
        png = uint8([]);
        fileImage = [];
        fileLimits = {};
        fileAlpha = [];
        filePreviews = filePreviews([]);
        fileFrame.Pixels = [];
        data = emptyFileState();
        if isappdata(viewer,'PreviewStatus'), rmappdata(viewer,'PreviewStatus'); end
        try
            path = paths(index);
            useBioFormats = needsBioFormats(path);
            if useBioFormats
                ensureBioFormats();
                fileImage = matlabx.image.Image5D.fromFile(path,LoadOnCreate=true);
                metadata = fileImage.AllMetadata;
                calibration = pixelCalibration(fileImage.Metadata);
                % Bio-Formats reports bits per sample, even for packed RGB files.
                bitDepth = sourceBitDepth(metadata.Core,'BitsPerSample');
                if strlength(bitDepth) > 0 && metadata.Core.RGBChannelCount > 1
                    bitDepth = bitDepth + " per channel";
                end
            else
                % Keep native RGB and alpha available for ordinary image files.
                [pixels,map,fileAlpha] = imread(path);
                if ~isempty(map), pixels = ind2rgb(pixels,map); end
                fileImage = matlabx.image.Image5D.fromComponents({pixels});
                metadata = imfinfo(path);
                calibration = pixelCalibration(metadata(1));
                % Read file precision before any palette or preview conversion.
                bitDepth = sourceBitDepth(metadata(1),'BitDepth');
            end
            fileLimits = cell(1,fileImage.NumComponents);
            data.PlaneCounts = [fileImage.NumComponents,fileImage.SizeZ,fileImage.SizeT];
            data.Channels = channelRecords(fileImage,bitDepth,useBioFormats);
            data.CanComposite = canComposite();
            [raw,preview] = readFilePreview([1 1 1],struct());
            png = preview.PNG;
            if path == ricePath
                % A global intensity cutoff leaves foreground rice pixels visible.
                data.MaskPNG = matlabx.ui.html.encodeMask(raw > mean(raw(:)));
            end
            data.Colorbar = preview.Colorbar;
            data.Histogram = preview.Histogram;
            data.DisplayHistogram = preview.DisplayHistogram;
            data.Channels(1).Limits = preview.Limits;
            data.Metadata = inspectorNodes(metadata);
            data.Calibration = calibration;
            properties = struct('File',path,'Width',size(raw,2),'Height',size(raw,1), ...
                'Components',data.PlaneCounts(1),'ZSlices',data.PlaneCounts(2),'TimePoints',data.PlaneCounts(3), ...
                'SourcePixelType',string(class(raw)),'Channels',data.Channels,'Calibration',calibration);
            data.Properties = inspectorNodes(properties);
            data.ImagePNG = matlab.net.base64encode(png);
            data.Dimensions = [size(raw,2),size(raw,1)];
            data.Token = rememberFrame(raw,0);
        catch exception
            fileImage = [];
            png = uint8([]);
            data = emptyFileState();
            data.Message = "Could not open image: " + exception.message;
            logger.error(exception,Source="HTML viewer");
        end
        publish(data);
    end

    function sendFilePlane(component,request)
    %SENDFILEPLANE Load one C/Z/T plane from the currently selected file.
        response = struct('Pane',request.pane,'Sequence',request.sequence, ...
            'Indices',request.indices,'PNG',"",'Colorbar',[],'Message',"",'File',selected, ...
            'Auto',isfield(request.display,'auto') && strlength(request.display.auto) > 0, ...
            'Composite',false);
        if isempty(fileImage) || request.file ~= selected
            sendEventToHTMLSource(component,"filePlane",response);
            return
        end
        try
            [raw,preview] = readFilePreview(request.indices,request.display);
            if isfield(request,'composite') && request.composite && canComposite()
                preview.PNG = readCompositePNG(request.indices,request.components,raw,preview);
                % The composite has no single intensity scale. Keep the focused
                % channel's histogram and source pixel values for inspection.
                preview.Colorbar = [];
                response.Composite = true;
            end
            response.Limits = preview.Limits;
            if ~preview.Reduced, png = preview.PNG; end
            response.PNG = matlab.net.base64encode(preview.PNG);
            response.SourceSize = [size(raw,2),size(raw,1)];
            response.Token = rememberFrame(raw,request.pane);
            response.Colorbar = preview.Colorbar;
            response.Histogram = preview.Histogram;
            response.DisplayHistogram = preview.DisplayHistogram;
        catch exception
            response.Message = "Could not display file plane: " + exception.message;
            logger.error(exception,Source="HTML viewer");
        end
        sendEventToHTMLSource(component,"filePlane",response);
    end

    function [raw,preview] = readFilePreview(indices,display)
    %READFILEPREVIEW Render one plane with a cache keyed by its display settings.
        indices = reshape(indices,1,[]);
        c = indices(1);
        raw = fileImage.getPlane(c,indices(2),indices(3));
        [limits,mode,color,category,lutName] = componentStyle(c,raw,display);
        % Limit live drag previews to 512 pixels along their longest side.
        sourceSize = [size(raw,1),size(raw,2)];
        reduced = isfield(display,'live') && display.live && max(sourceSize) > 512;
        key = {indices,limits,mode,color,category,lutName,reduced};
        match = find(arrayfun(@(entry) isequal(entry.Key,key),filePreviews),1);
        if ~isempty(match)
            preview = filePreviews(match);
            filePreviews(match) = [];
            filePreviews(end+1) = preview;
            return
        end

        % Scalar previews carry palette indices, while the source retains its precision.
        colorbar = [];
        map = [];
        pixels = raw;
        alpha = fileAlpha;
        if reduced
            previewSize = max(1,round(sourceSize*512/max(sourceSize)));
            rows = round(linspace(1,sourceSize(1),previewSize(1)));
            columns = round(linspace(1,sourceSize(2),previewSize(2)));
            pixels = raw(rows,columns,:);
            if ~isempty(alpha), alpha = alpha(rows,columns); end
        end
        if ismatrix(raw)
            map = componentMap(mode,color,category,lutName);
            pixels = displayBytes(pixels,limits);
            colorbar = colorbarStyle(map,limits);
        end
        % Reuse statistics when display limits change on the same source plane.
        match = find(arrayfun(@(entry) isequal(entry.Key{1},indices),filePreviews),1);
        if ~isempty(match)
            histogram = filePreviews(match).DisplayHistogram;
            plotHistogram = filePreviews(match).Histogram;
        else
            histogram = [];
            plotHistogram = imageHistogram(raw);
        end
        if ismatrix(raw) && isempty(match)
            domain = planeLimits(raw);
            histogram = struct('Domain',domain,'Counts',histcounts(double(raw),linspace(domain(1),domain(2),65)));
        end
        preview = struct('Key',{key},'PNG',encodePNG(pixels,alpha,map), ...
            'Colorbar',colorbar,'Histogram',plotHistogram,'DisplayHistogram',histogram,'Limits',limits,'Reduced',reduced);
        % Bound cache memory even when a file has large individual planes.
        filePreviews(end+1) = preview;
        while numel(filePreviews) > 1 && (numel(filePreviews) > 8 || sum(arrayfun(@(entry) numel(entry.PNG),filePreviews)) > 16*1024^2)
            filePreviews(1) = [];
        end
    end

    function tf = canComposite()
    %CANCOMPOSITE Check whether the file has mergeable scalar components.
        tf = fileImage.CanMergeComponents && fileImage.MultiComponentKind == "scalar";
    end

    function bytes = readCompositePNG(indices,components,raw,preview)
    %READCOMPOSITEPNG Render current Z/T using each component's display settings.
        count = fileImage.NumComponents;
        % Store one plane, display range, and map per scalar component.
        planes = cell(1,count);
        limits = zeros(count,2);
        maps = cell(1,count);
        % Use the same sampling grid for every component during contrast drags.
        rows = 1:size(raw,1);
        columns = 1:size(raw,2);
        if preview.Reduced
            shape = [size(raw,1),size(raw,2)];
            reducedShape = max(1,round(shape*512/max(shape)));
            rows = round(linspace(1,shape(1),reducedShape(1)));
            columns = round(linspace(1,shape(2),reducedShape(2)));
        end
        for c = 1:count
            plane = raw;
            if c ~= indices(1), plane = fileImage.getPlane(c,indices(2),indices(3)); end
            [limits(c,:),mode,color,category,lutName] = componentStyle(c,plane,components(c));
            planes{c} = plane(rows,columns);
            maps{c} = componentMap(mode,color,category,lutName);
        end
        % Add each mapped RGB layer in display space, then encode it once.
        rgb = matlabx.image.compose.mergeChannelsRGB_LUT(planes,limits,maps);
        bytes = encodePNG(im2uint8(rgb),[],[]);
    end

    function [limits,mode,color,category,lutName] = componentStyle(c,raw,display)
    %COMPONENTSTYLE Resolve the same scalar settings for preview and composite.
        if isempty(fileLimits{c}), fileLimits{c} = planeLimits(raw); end
        limits = fileLimits{c};
        mode = "color";
        color = canonicalColor(fileImage.getComponentColor(c));
        category = "";
        lutName = "";
        if isfield(display,'limits') && numel(display.limits) == 2 && ...
                all(isfinite(display.limits)) && display.limits(2) > display.limits(1)
            limits = reshape(display.limits,1,[]);
        end
        if isfield(display,'mode')
            mode = string(display.mode);
            color = string(display.color);
            category = string(display.category);
            lutName = string(display.lut);
            if isfield(display,'auto') && strlength(display.auto) > 0
                limits = automaticLimits(raw,string(display.auto),limits);
            end
        end
        if isinteger(raw) || islogical(raw)
            native = fileImage.getComponentNativeDisplayRange(c);
            limits = min(native(2),max(native(1),round(limits)));
            if limits(2) <= limits(1)
                limits = [max(native(1),limits(1)-1),max(native(1)+1,limits(1))];
            end
        end
    end

    function map = componentMap(mode,color,category,lutName)
    %COMPONENTMAP Normalize a LUT or tint ramp to the shared 256-color map.
        if mode == "lut" && strlength(lutName) > 0
            map = matlabx.colors.maps.Registry.map(lutName,category);
            map = map(round(linspace(1,size(map,1),256)),:);
        else
            [~,tint] = matlabx.image.normalizeComponentColor(color);
            map = linspace(0,1,256).' .* tint;
        end
    end

    function token = rememberFrame(pixels,pane)
    %REMEMBERFRAME Cache only the initial file plane and latest plane per pane.
        frameToken = frameToken + 1;
        token = frameToken;
        frame = struct('Token',token,'Pixels',pixels);
        if pane == 0
            fileFrame = frame;
        else
            paneFrames(pane) = frame;
        end
    end

    function sendPixelValue(component,request)
    %SENDPIXELVALUE Reply with one source pixel from the requested frame.
        frames = [fileFrame,paneFrames];
        match = find([frames.Token] == request.token,1);
        x = request.x;
        y = request.y;
        value = "";
        if ~isempty(match)
            pixels = frames(match).Pixels;
            if x >= 1 && y >= 1 && x <= size(pixels,2) && y <= size(pixels,1) && x == fix(x) && y == fix(y)
                sample = reshape(double(pixels(y,x,:)),[],1);
                value = join(compose("%.6g",sample),", ");
                if numel(sample) > 1, value = "[" + value + "]"; end
            end
        end
        response = struct('Pane',request.pane,'Token',request.token,'X',x,'Y',y,'Value',value);
        sendEventToHTMLSource(component,"pixelValue",response);
    end

    function saveImage()
    %SAVEIMAGE Write the selected PNG at its original size.
        if isempty(png), return; end
        % Suggest the source basename with a PNG extension.
        [folder,name] = fileparts(paths(selected));
        [file,outputFolder] = uiputfile('*.png','Save Image As',fullfile(folder,name + ".png"));
        if isequal(file,0), return; end
        try
            % Open the chosen path in binary mode and close it on every exit.
            output = fullfile(outputFolder,file);
            [fid,message] = fopen(output,'wb');
            assert(fid > 0,'%s',message);
            cleanup = onCleanup(@() fclose(fid));
            assert(fwrite(fid,png,'uint8') == numel(png),'Could not write the complete PNG.');
        catch exception
            logger.error(exception,Source="HTML viewer");
            uialert(fig,exception.message,'Could Not Save Image');
        end
    end

    function publish(data)
    %PUBLISH Send the list and selected image state in one update.
        [~,names,extensions] = fileparts(paths);
        data.Files = cellstr(names + extensions);
        data.Selected = selected;
        data.LUTs = colormapCatalog();
        data.ColorNames = cellstr(matlabx.image.componentColorNames());
        data.ColorTints = componentColorTints();
        viewer.Data = data;
    end
end

function data = emptyFileState()
%EMPTYFILESTATE Keep a consistent image payload for loading and error states.
    data = struct('ImagePNG',"",'MaskPNG',"",'Dimensions',[],'Message',"",'Histogram',[], ...
        'PlaneCounts',[],'CanComposite',false,'Colorbar',[],'Token',0,'Channels',[],'Metadata',{{}},'Properties',{{}},'Calibration',[],'DisplayHistogram',[]);
end

function filters = imageFilters()
%IMAGEFILTERS Include ordinary images and the installed Bio-Formats extensions.
    filters = {'*.png;*.jpg;*.jpeg;*.tif;*.tiff;*.bmp;*.gif','Common image files'; '*.*','All files'};
    try
        ensureBioFormats();
        formats = bfGetFileExtensions();
        formats = formats(~ismember(formats(:,1),'*.'),:);
        filters = [formats; filters];
    catch
        % The ordinary image picker remains usable if Java is unavailable.
    end
end

function ensureBioFormats()
%ENSUREBIOFORMATS Configure the bundled reader on first use.
    if exist('bfCheckJavaPath','file') ~= 2 || ~bfCheckJavaPath(false)
        matlabx.setup.bioFormats();
    end
end

function tf = needsBioFormats(path)
%NEEDSBIOFORMATS Route microscopy formats and multi-page TIFFs to Image5D.
    [~,~,extension] = fileparts(path);
    switch lower(extension)
        case {".tif",".tiff"}
            % OME metadata can describe dimensions across multiple files or pages.
            try
                info = imfinfo(path);
            catch
                tf = true;
                return
            end
            description = "";
            if isfield(info,'ImageDescription'), description = string(info(1).ImageDescription); end
            tf = numel(info) > 1 || contains(description,"<OME") || ...
                any(endsWith(lower(path),[".ome.tif",".ome.tiff"]));
        otherwise
            tf = ~ismember(lower(extension),[".png",".jpg",".jpeg",".bmp",".gif"]);
    end
end

function limits = planeLimits(plane)
%PLANELIMITS Get an initial finite display range for a scalar plane.
    values = double(plane(isfinite(plane)));
    if isempty(values)
        limits = [0 1];
    else
        limits = [min(values),max(values)];
        if diff(limits) == 0, limits(2) = limits(1) + max(1,eps(limits(1))); end
    end
end

function counts = imageHistogram(pixels)
%IMAGEHISTOGRAM Bin source intensity rather than the LUT-colored preview.
    intensity = im2double(im2gray(pixels));
    if isfloat(pixels) && any(intensity(:) < 0 | intensity(:) > 1)
        limits = planeLimits(intensity);
        intensity = (intensity - limits(1)) / diff(limits);
    end
    counts = histcounts(intensity,linspace(0,1,65));
end

function limits = automaticLimits(plane,method,fallback)
%AUTOMATICLIMITS Compute the selected contrast preset for the source plane.
    finite = double(plane(isfinite(plane)));
    limits = fallback;
    if isempty(finite), return; end
    switch method
        case "Light contrast", proposed = prctile(finite,[0.5 99.95]);
        case "Medium contrast", proposed = prctile(finite,[0.5 99.9]);
        case "Strong contrast", proposed = prctile(finite,[1 99.5]);
        case "Zero to max", proposed = [0 max(finite)];
        case "Data range", proposed = [min(finite) max(finite)];
        otherwise, return
    end
    if all(isfinite(proposed)) && proposed(1) < proposed(2), limits = proposed; end
end

function depth = sourceBitDepth(metadata,field)
%SOURCEBITDEPTH Format the reader's reported depth when it is available.
    depth = "";
    if ~isfield(metadata,field), return; end
    % Unknown or invalid source precision leaves the title field blank.
    bits = metadata.(field);
    if isnumeric(bits) && isscalar(bits) && isfinite(bits) && bits > 0 && bits == fix(bits)
        depth = string(bits) + "-bit";
    end
end

function channels = channelRecords(image,bitDepth,showChannelName)
%CHANNELRECORDS Describe the source components for the display sidebar and title.
    channels = struct('Name',{},'TitleName',{},'Type',{},'BitDepth',{},'Scalar',{},'Color',{},'Range',{},'NativeRange',{},'Integer',{},'Limits',{});
    for c = 1:image.NumComponents
        color = canonicalColor(image.getComponentColor(c));
        native = image.getComponentDataRange(c);
        if numel(native) ~= 2 || any(~isfinite(native)) || native(1) >= native(2)
            native = image.getComponentNativeDisplayRange(c);
        end
        type = string(image.getComponentClass(c));
        integral = startsWith(type,["uint","int"]) || type == "logical";
        % Keep a component label for controls, but omit it from the title for ordinary image files.
        name = string(image.getComponentName(c));
        titleName = "";
        if showChannelName, titleName = name; end
        channels(c) = struct('Name',name,'TitleName',titleName,'Type',type,'BitDepth',bitDepth, ...
            'Scalar',image.getComponent(c).IsScalar,'Color',color,'Range',native, ...
            'NativeRange',image.getComponentNativeDisplayRange(c),'Integer',integral,'Limits',[]);
    end
end

function name = canonicalColor(value)
%CANONICALCOLOR Map a metadata tint to the nearest ImageAxes component color.
    name = "gray";
    if isempty(value), return; end
    try
        name = matlabx.ui.axes.ImageAxes.canonicalComponentColorName(value);
    catch
        if isnumeric(value) && numel(value) == 3 && all(isfinite(value(:))) && max(value(:)) > 0
            names = matlabx.image.componentColorNames();
            colors = zeros(numel(names),3);
            for i = 1:numel(names)
                [~,colors(i,:)] = matlabx.image.normalizeComponentColor(names(i));
            end
            chromaticity = reshape(value,1,3)/max(value(:));
            [~,index] = min(sum((colors-chromaticity).^2,2));
            name = names(index);
        end
    end
end

function tints = componentColorTints()
%COMPONENTCOLORTINTS Expose the actual ImageAxes palette for UI controls.
    persistent colors
    if isempty(colors)
        colors = struct();
        for name = matlabx.image.componentColorNames()
            [~,rgb] = matlabx.image.normalizeComponentColor(name);
            colors.(name) = compose("rgb(%d,%d,%d)",round(255*rgb));
        end
    end
    tints = colors;
end

function entries = lutPreviews(requests)
%LUTPREVIEWS Sample only the registry entries visible in the LUT list.
    entries = struct('Name',{},'Category',{},'Colors',{});
    for request = reshape(requests,1,[])
        name = string(request.Name);
        category = string(request.Category);
        try
            map = matlabx.colors.maps.Registry.map(name,category);
            preview = colorbarStyle(map(round(linspace(1,size(map,1),256)),:),[0 1]);
            colors = preview.colors;
        catch
            colors = {};
        end
        entries(end+1) = struct('Name',name,'Category',category,'Colors',{colors}); %#ok<AGROW>
    end
end

function calibration = pixelCalibration(metadata)
%PIXELCALIBRATION Return the physical width of a pixel when units are known.
    calibration = [];
    if isa(metadata,'matlabx.image.ImageMetadata')
        value = metadata.PhysicalSizeX;
        unit = metadata.PhysicalSizeXUnit;
    elseif isstruct(metadata) && all(isfield(metadata,{'XResolution','ResolutionUnit'}))
        % Ordinary files express calibration as pixels per inch or centimeter.
        resolution = metadata.XResolution;
        if ~isscalar(resolution) || ~isfinite(resolution) || resolution <= 0, return; end
        switch lower(string(metadata.ResolutionUnit))
            case "inch", distance = 25.4;
            case {"centimeter","centimetre"}, distance = 10;
            otherwise, return
        end
        value = distance / resolution;
        unit = "mm";
    else
        return
    end
    if isscalar(value) && isfinite(value) && value > 0 && strlength(unit) > 0
        if any(strcmpi(unit,["um","micrometer","micrometre"])), unit = "µm"; end
        calibration = struct('Value',value,'Unit',unit);
    end
end

function nodes = inspectorNodes(value)
%INSPECTORNODES Convert nested image metadata to a plain, expandable tree.
    nodes = {};
    if isa(value,'matlabx.image.ImageMetadata')
        % Read public metadata properties without exposing class internals.
        record = struct();
        for name = string(properties(value)).'
            record.(name) = value.(name);
        end
        value = record;
    end
    if isstruct(value) && (isempty(value) || isempty(fieldnames(value)))
        % Keep empty structs expandable with a single unlabeled entry.
        nodes = {struct('Label',"",'Text',"(empty)",'Children',{{}})};
    elseif isstruct(value) && isscalar(value)
        for name = string(fieldnames(value)).'
            nodes{end+1} = inspectorNode(name,value.(name)); %#ok<AGROW>
        end
    elseif isstruct(value) || iscell(value)
        for i = 1:numel(value)
            if iscell(value), child = value{i}; else, child = value(i); end
            nodes{end+1} = inspectorNode("Item " + i,child); %#ok<AGROW>
        end
    end
end

function node = inspectorNode(label,value)
%INSPECTORNODE Preserve structured children and provide readable leaf values.
    children = inspectorNodes(value);
    text = "";
    if isempty(children) && ~isempty(value)
        if ischar(value) || isstring(value)
            % Convert character rows before flattening string arrays. This keeps
            % Bio-Formats text and OME XML from splitting into one character per line.
            lines = string(value);
            text = join(lines(:),newline);
        elseif isjava(value)
            % Identify the live metadata store without printing a Java object dump.
            text = string(class(value));
        elseif (isnumeric(value) || islogical(value)) && numel(value) > 32
            text = join(string(size(value))," × ") + " " + class(value);
        else
            text = strtrim(string(evalc('disp(value)')));
        end
    end
    node = struct('Label',label,'Text',text,'Children',{children});
end

function entries = colormapCatalog()
%COLORMAPCATALOG Describe registry entries without loading their RGB arrays.
    persistent catalog
    if isempty(catalog)
        catalog = struct('Name',{},'Category',{});
        for category = reshape(matlabx.colors.maps.Registry.categories(),1,[])
            for name = reshape(matlabx.colors.maps.Registry.names(category),1,[])
                catalog(end+1) = struct('Name',name,'Category',category); %#ok<AGROW>
            end
        end
    end
    entries = catalog;
end

function bytes = displayBytes(plane,limits)
%DISPLAYBYTES Map the source display range to zero-based LUT indices.
    normalized = min(1,max(0,(double(plane)-limits(1))/diff(limits)));
    normalized(~isfinite(normalized)) = 0;
    bytes = uint8(normalized*255);
end

function colorbar = colorbarStyle(lut,limits)
%COLORBARSTYLE Sample the display LUT for the browser gradient.
    stops = round(255*lut(round(linspace(1,256,32)),:));
    colors = compose("rgb(%d,%d,%d)",stops);
    colorbar = struct('colors',{cellstr(colors)},'limits',limits);
end

function png = encodePNG(pixels,alpha,map)
%ENCODEPNG Encode one preview while preserving native image transparency.
    if nargin < 3, map = []; end
    temporary = [tempname '.png'];
    cleanup = onCleanup(@() removeTemporary(temporary));
    if ~isempty(map) && ~isempty(alpha)
        % A per-pixel alpha channel needs truecolor PNG output.
        imwrite(ind2rgb(pixels,map),temporary,Alpha=alpha);
    elseif ~isempty(map)
        imwrite(pixels,map,temporary);
    elseif isempty(alpha)
        imwrite(pixels,temporary);
    else
        imwrite(pixels,temporary,Alpha=alpha);
    end
    png = readBytes(temporary);
end

function source = viewerMarkup(colorScheme,theme)
%VIEWERMARKUP Supply app markup, callbacks and chart adapters to the shared bundle.
    % Resolve the demo assets relative to this package.
    folder = fileparts(mfilename('fullpath'));
    markup = string(fileread(fullfile(folder,'imageViewer.html')));
    styles = string(fileread(fullfile(folder,'imageViewer.css')));
    % Preload the registry palettes for instant browser-side theme previews.
    presets = matlabx.ui.themes.Registry.catalog();
    startup = struct('ColorScheme',colorScheme);
    if ~isempty(theme), startup = matlabx.ui.html.themeData(theme); end
    themeOptions = struct('ID',"startup",'Name',"Startup appearance",'Appearance',startup);
    for preset = presets
        themeOptions(end+1) = struct('ID',preset.ID,'Name',preset.Name, ... %#ok<AGROW>
            'Appearance',matlabx.ui.html.themeData(preset));
    end
    scripts = strings(1,5);
    scripts(1) = "const imageViewerThemeMenu = " + string(jsonencode(themeOptions)) + ";";
    files = ["imageViewerPlotData.js","imageViewerPlot.js","imageViewerLog.js","imageViewer.js"];
    for i = 1:numel(files)
        scripts(i+1) = string(fileread(fullfile(folder,files(i))));
    end
    source = matlabx.ui.html.document(markup,Styles=styles,Scripts=scripts, ...
        IncludePlotly=true,ColorScheme=colorScheme,Theme=theme);
end

function bytes = readBytes(path)
%READBYTES Load the encoded PNG as a byte vector.
    [fid,message] = fopen(path,'rb');
    assert(fid > 0,'%s',message);
    cleanup = onCleanup(@() fclose(fid));
    bytes = fread(fid,Inf,'*uint8');
end

function removeTemporary(path)
%REMOVETEMPORARY Delete the PNG created for the HTML preview.
    if isfile(path), delete(path); end
end
