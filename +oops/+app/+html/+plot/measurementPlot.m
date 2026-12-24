% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function [spec,groupNames,yData] = measurementPlot(project,spec,swarm,summaryOnly)
%MEASUREMENTPLOT Render project measurements with stable object IDs in each trace.

    if nargin < 4, summaryOnly = false; end
    % Start with scatter settings and select the swarm domain if this specification uses discrete
    % categories.
    domain = "ScatterPlot";

    if swarm, domain = "SwarmPlot"; end
    % Read the data and mark settings separately from the axes appearance options.
    settings = project.Settings.(domain);

    % Use the axis background when automatic violin fill needs to match the plot area.
    axesSettings = project.Settings.(domain+"Axes");

    % Resolve the included groups and labels independently from their selected or current
    % bookmarks.
    [groups,labels] = scope(project,settings);

    % Split the eligible objects into the series that will occupy groups or categories in the
    % plot.
    partitions = partition(groups,labels,settings.GroupingType,settings.ColorMode);

    % Resolve stable measurement names to the labels displayed on axes and data tips.
    yLabel = oops.model.ObjectMeasurements.label(settings.YVariable,project);

    % A swarm X axis names categories. A scatter X axis names another numeric measurement.
    xLabel = settings.GroupingType;

    if ~swarm, xLabel = oops.model.ObjectMeasurements.label(settings.XVariable,project); end
    spec.layout.xaxis = struct('title',xLabel);
    spec.layout.yaxis = struct('title',yLabel);
    title = "Scatterplot";

    if swarm, title = "Swarmplot"; end
    spec.layout.title = struct('text',title);
    spec.layout.showlegend = ~swarm;

    % Allocate aligned coordinate arrays and object records for each series.
    yData = cell(1,numel(partitions));

    % Store each series separately so the same finite-value filter can be applied to coordinates
    % and object IDs.
    xData = yData;

    for k = 1:numel(partitions)
        % Read the objects from this category in their original project order.
        members = partitions(k).Objects;

        % Read the plotted Y property once for every object in the category.
        y = values(members,settings.YVariable);

        if swarm, x = repmat(k,size(y)); else, x = values(members,settings.XVariable); end
        % Drop objects that cannot be plotted and preserve the alignment between markers and click
        % IDs.
        keep = isfinite(x) & isfinite(y);
        xData{k} = x(keep);
        yData{k} = y(keep);
        partitions(k).Objects = members(keep);
    end

    % Return the exact displayed category names for the swarm statistics dialog.
    groupNames = string({partitions.Name});

    if summaryOnly, return; end
    % Use the Y values across every category for a consistent numeric color scale.
    allY = vertcat(yData{:});

    if isempty(allY)
        spec.layout.annotations = struct('text',"No measured objects in this scope", ...
            'xref',"paper",'yref',"paper",'x',0.5,'y',0.5,'showarrow',false);
    end

    % Use a common continuous LUT when point color is driven by the measured value.
    map = parula(256);

    % Accumulate the summary line traces separately so they can be drawn after the markers.
    errorBars = {};

    for k = 1:numel(partitions)
        % Read the data and metadata for this category when constructing its traces.
        part = partitions(k);
        x = xData{k};
        y = yData{k};

        if isempty(y), continue; end
        if swarm
            [shapes,density,bars] = swarmShapes(part,k,y,settings,axesSettings);
            spec.traces = [spec.traces,shapes]; %#ok<AGROW>
            errorBars = [errorBars,bars]; %#ok<AGROW>
            % Scale the deterministic jitter by local density, like the native swarm.
            x = x + settings.XJitterWidth*density.*(mod((1:numel(y))'*0.61803398875,1)-0.5);

            if ~settings.PointsVisible, continue; end
        elseif settings.HullVisible
            hull = hullTrace(part,x,y,settings);

            if ~isempty(hull), spec.traces{end+1} = hull; end
        end

        % Resolve one color per marker using the selected measurement or model category.
        colors = pointColors(part.Objects,y,allY,settings.ColorMode,map);

        % Assemble marker coordinates, styling, data tips, and stable IDs into a Plotly trace.
        trace = markers(part,x,y,colors,settings,xLabel,yLabel,swarm,k);
        spec.traces{end+1} = trace;
    end
    if swarm
        % Plotly paints these traces in order. Keep summary lines above all points.
        spec.traces = [spec.traces,errorBars];
        spec.layout.xaxis.range = [0,numel(partitions)+1];
        spec.layout.xaxis.tickvals = num2cell(1:numel(partitions));
        spec.layout.xaxis.ticktext = cellstr(string({partitions.Name}));
        spec.layout.xaxis.tickmode = "array";
    end

    % Round outward from the values and visible summary marks. Manual limits
    % override these defaults when plotSpec applies the axes settings.
    yRange = niceRange([allY;traceValues(errorBars,'y')]);

    if ~isempty(yRange), spec.layout.yaxis.range = yRange; end
    if ~swarm
        xRange = niceRange(vertcat(xData{:}));

        if ~isempty(xRange), spec.layout.xaxis.range = xRange; end
    end
end

function values = traceValues(traces,axis)
%TRACEVALUES Flatten one coordinate from each trace so it can contribute to automatic limits.

    parts = cellfun(@(trace) reshape(trace.(axis),[],1),traces,'UniformOutput',false);
    values = vertcat(parts{:});
end

function limits = niceRange(values)
%NICERANGE Choose roughly five intervals with readable endpoints.

    values = values(isfinite(values));
    limits = [];

    if isempty(values), return; end
    low = min(values);
    high = max(values);

    if low == high
        if low == 0
            limits = [-1 1];
            return;
        end

        pad = abs(low)*0.05;
        low = low-pad;
        high = high+pad;
    end

    desired = (high-low)/5;

    if ~isfinite(desired) || desired <= 0, return; end
    unit = 10^floor(log10(desired));

    if unit == 0, return; end
    steps = [1 2 2.5 5 10]*unit;
    step = steps(find(steps >= desired,1));
    limits = [floor(low/step),ceil(high/step)]*step;
end

function [groups,labels] = scope(project,settings)
%SCOPE Match the native plots' independent group and label filters.

    groups = project.Groups;
    labels = project.Labels.labels();

    switch settings.GroupsIncluded
        case "Current", groups = project.ActiveGroup;
        case "Selected", groups = groups(ismember([groups.ID],project.SelectedGroupIDs));
    end
    switch settings.LabelsIncluded
        case "Current", labels = project.Labels.active();
        case "Selected", labels = labels(ismember([labels.ID],project.Labels.SelectedLabelIDs));
    end
end

function parts = partition(groups,labels,grouping,colorMode)
%PARTITION Keep project order and retain empty violin categories.

    parts = struct('Name',{},'Color',{},'Objects',{});

    if isempty(groups) || isempty(labels), return; end
    grouped = cell(1,numel(groups));

    for k = 1:numel(groups)
        lists = arrayfun(@(im) reshape(im.Objects,[],1),groups(k).Images,'UniformOutput',false);
        grouped{k} = vertcat(oops.model.Object.empty(0,1),lists{:});
    end

    labelIDs = [labels.ID];

    switch grouping
        case "Group"
            for k = 1:numel(groups)
                members = grouped{k};
                parts(end+1) = series(groups(k),members(ismember(string({members.LabelID}),labelIDs))); %#ok<AGROW>
            end
        case "Label"
            members = vertcat(grouped{:});

            for label = reshape(labels,1,[])
                parts(end+1) = series(label,members(string({members.LabelID}) == label.ID)); %#ok<AGROW>
            end
        case "Both"
            for k = 1:numel(groups)
                members = grouped{k};

                for label = reshape(labels,1,[])
                    part = series(label,members(string({members.LabelID}) == label.ID));
                    part.Name = groups(k).Name+" — "+label.Name;

                    if colorMode == "Group", part.Color = groups(k).Color; end
                    parts(end+1) = part; %#ok<AGROW>
                end
            end
    end
end

function part = series(category,members)
%SERIES Package one category name, color, and its object handles.

    part = struct('Name',category.Name,'Color',category.Color,'Objects',members);
end

function result = values(members,property)
%VALUES Read a measurement from each object in the same order as the marker IDs.

    [auxiliary,id] = oops.model.ObjectMeasurements.isAuxiliary(property);

    if auxiliary
        result = arrayfun(@(object) object.auxiliarySignalMean(id),members(:));
    else
        result = arrayfun(@(object) object.(property),members(:));
    end
end

function colors = pointColors(objects,y,allY,mode,map)
%POINTCOLORS Return RGB rows using group, label, or measurement-based coloring.

    switch mode
        case "Group"
            colors = cell2mat(arrayfun(@(object) object.Parent.Parent.Color,objects(:),'UniformOutput',false));
        case "Label"
            colors = cell2mat(arrayfun(@labelColor,objects(:),'UniformOutput',false));
        otherwise
            low = min(allY);
            span = max(allY)-low;
            index = round((size(map,1)-1)*(y-low)/max(span,eps))+1;
            colors = map(index,:);
    end
end

function color = labelColor(object)
%LABELCOLOR Read the assigned label color or a neutral gray for an unavailable label.

    label = object.Label;
    color = [0.7 0.7 0.7];

    if ~isempty(label), color = label.Color; end
end

function trace = markers(part,x,y,colors,settings,xLabel,yLabel,swarm,k)
%MARKERS Build a marker trace with styling, descriptive hover text, and object IDs for click navigation.

    face = colors;
    edge = colors;

    if settings.MarkerFaceColorMode == "Custom", face = settings.MarkerFaceColor; end
    if settings.MarkerEdgeColorMode == "Custom", edge = settings.MarkerEdgeColor; end
    marker = struct('size',sqrt(settings.MarkerSize),'color',{rgba(face,settings.MarkerFaceAlpha)}, ...
        'line',struct('width',settings.MarkerLineWidth,'color',{rgba(edge,settings.MarkerEdgeAlpha)}));
    symbols = ["circle","square","diamond","cross","triangle-up","star"];

    if ~swarm && (settings.MarkerMode == "multi" || (settings.MarkerMode == "auto" && k > 1))
        marker.symbol = symbols(mod(k-1,numel(symbols))+1);
    end

    members = part.Objects;
    names = strings(numel(members),1);

    for j = 1:numel(members)
        object = members(j);
        label = object.Label;
        labelName = object.LabelID;

        if ~isempty(label), labelName = label.Name; end
        identity = object.Name;

        if settings.DataTipDetail == "Verbose"
            identity = object.GroupName+" / "+object.ImageName+" / "+object.Name;
        end

        names(j) = escape(identity)+"<br>Label: "+escape(labelName);
    end

    hover = "%{text}<br>"+escape(yLabel)+": %{y:.2f}";

    if ~swarm, hover = hover+"<br>"+escape(xLabel)+": %{x:.2f}"; end
    trace = struct('type',"scatter",'mode',"markers",'name',part.Name,'legendgroup',string(k), ...
        'x',x,'y',y,'marker',marker,'text',{cellstr(names)},'customdata',{cellstr([members.ID])}, ...
        'hovertemplate',hover+"<extra></extra>");
end

function out = escape(text)
%ESCAPE Escape model-provided text before placing it in an HTML hover label.

    out = replace(replace(replace(text,"&","&amp;"),"<","&lt;"),">","&gt;");
end

function trace = hullTrace(part,x,y,settings)
%HULLTRACE Create a convex or concave outline around the visible scatter points.

    trace = [];

    % The hull requires at least three distinct noncollinear XY pairs.
    points = unique([x y],'rows');

    if size(points,1) < 3 || rank(points-points(1,:)) < 2, return; end
    if settings.HullType == "convex"
        index = convhull(points);
    else
        index = boundary(points);
    end

    trace = outline(points(index,1),points(index,2), ...
        rgba(pick(part.Color,settings.HullFaceColor,settings.HullFaceColorMode),settings.HullFaceAlpha), ...
        rgba(pick(part.Color,settings.HullEdgeColor,settings.HullEdgeColorMode),settings.HullEdgeAlpha), ...
        settings.HullLineWidth);
end

function [traces,spread,bars] = swarmShapes(part,k,y,settings,axesSettings)
%SWARMSHAPES Compute the violin, density at each measured point, and summary line traces.

    traces = {};
    bars = {};
    spread = ones(size(y));
    face = part.Color;
    edge = part.Color;

    % When group and label serve different roles, use the plot background and a black edge for the
    % automatic violin style.
    crossed = (settings.GroupingType == "Group" && settings.ColorMode == "Label") || ...
        (settings.GroupingType == "Label" && settings.ColorMode == "Group");
    if crossed
        face = [1 1 1];

        if ~isempty(axesSettings.AxesColor), face = axesSettings.AxesColor; end
        edge = [0 0 0];
    end
    if (settings.PointsVisible || settings.ViolinOutlinesVisible) && min(y) < max(y)
        % Evaluate the density estimate on an evenly spaced Y grid spanning the category data.
        levels = linspace(min(y),max(y),64);

        % Scale the kernel density to unit peak before sizing the violin and the jitter spread.
        density = ksdensity(y,levels);
        density = density/max(density);

        % Interpolate the density at each object’s measurement so local jitter matches the violin
        % width.
        spread = interp1(levels,density,y);

        if settings.ViolinOutlinesVisible
            % Compute the left and right half-widths around the integer category center.
            width = density*settings.XJitterWidth/2;
            traces{end+1} = outline([k,k+width,k,k-fliplr(width),k], ...
                [levels(1),levels,levels(end),fliplr(levels),levels(1)], ...
                rgba(pick(face,settings.ViolinFaceColor,settings.ViolinFaceColorMode),settings.ViolinFaceAlpha), ...
                rgba(pick(edge,settings.ViolinEdgeColor,settings.ViolinEdgeColorMode),settings.ViolinEdgeAlpha), ...
                settings.ViolinLineWidth);
        end
    end
    if settings.ErrorBarsVisible
        % Select the mean or median for the horizontal summary line.
        center = mean(y);

        if settings.CentralStatistic == "median", center = median(y); end
        % Use standard deviation by default, then replace the bounds with SEM or quartiles if
        % requested.
        bounds = center + [-1 1]*std(y);

        if settings.ErrorStatistic == "sem", bounds = center + [-1 1]*std(y)/sqrt(numel(y)); end
        if settings.ErrorStatistic == "iqr", bounds = prctile(y,[25 75]); end
        color = rgba(pick(part.Color,settings.ErrorBarsColor,settings.ErrorBarsColorMode),1);

        % Read the lower and upper endpoints used by the vertical error line and its caps.
        lo = bounds(1);
        hi = bounds(2);
        bars{end+1} = outline([k,k,NaN,k-.05,k+.05,NaN,k-.05,k+.05], ...
            [lo,hi,NaN,lo,lo,NaN,hi,hi],"",color,settings.ErrorBarsLineWidth);
        bars{end+1} = outline([k-.12,k+.12],[center,center],"",color,settings.CentralStatLineWidth);
    end
end

function trace = outline(x,y,fill,edge,width)
%OUTLINE Build a line trace and optionally give it a closed polygon fill.

    trace = struct('type',"scatter",'mode',"lines",'x',x,'y',y, ...
        'hoverinfo',"skip",'showlegend',false,'line',struct('color',edge,'width',width));
    if ~isempty(fill) && string(fill) ~= ""
        trace.fill = "toself";
        trace.fillcolor = fill;
    end
end

function value = pick(automatic,custom,mode)
%PICK Choose the automatic or user-supplied RGB value according to the color mode.

    value = automatic;

    if strcmpi(mode,"custom"), value = custom; end
end

function value = rgba(color,alpha)
%RGBA Convert an RGB matrix and shared opacity to one CSS color per row.

    value = compose("rgba(%d,%d,%d,%.5g)",[round(255*color),repmat(alpha,size(color,1),1)]);

    if isscalar(value), value = char(value); else, value = cellstr(value); end
end
