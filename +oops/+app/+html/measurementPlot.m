% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function [spec,groupNames,yData] = measurementPlot(project,spec,swarm,summaryOnly)
%MEASUREMENTPLOT Render project measurements with stable object IDs in each trace.
    if nargin < 4, summaryOnly = false; end
    domain = "ScatterPlot";
    if swarm, domain = "SwarmPlot"; end
    settings = project.Settings.(domain);
    axesSettings = project.Settings.(domain+"Axes");
    [groups,labels] = scope(project,settings);
    partitions = partition(groups,labels,settings.GroupingType,settings.ColorMode);
    yLabel = oops.model.ObjectMeasurements.label(settings.YVariable,project);
    xLabel = settings.GroupingType;
    if ~swarm, xLabel = oops.model.ObjectMeasurements.label(settings.XVariable,project); end
    spec.layout.xaxis = struct('title',xLabel);
    spec.layout.yaxis = struct('title',yLabel);
    title = "Scatterplot";
    if swarm, title = "Swarmplot"; end
    spec.layout.title = struct('text',title);
    spec.layout.showlegend = ~swarm;
    yData = cell(1,numel(partitions));
    xData = yData;
    for k = 1:numel(partitions)
        members = partitions(k).Objects;
        y = values(members,settings.YVariable);
        if swarm, x = repmat(k,size(y)); else, x = values(members,settings.XVariable); end
        keep = isfinite(x) & isfinite(y);
        xData{k} = x(keep);
        yData{k} = y(keep);
        partitions(k).Objects = members(keep);
    end
    groupNames = string({partitions.Name});
    if summaryOnly, return; end
    allY = vertcat(yData{:});
    if isempty(allY)
        spec.layout.annotations = struct('text',"No measured objects in this scope", ...
            'xref',"paper",'yref',"paper",'x',0.5,'y',0.5,'showarrow',false);
    end
    map = parula(256);
    errorBars = {};
    for k = 1:numel(partitions)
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
        colors = pointColors(part.Objects,y,allY,settings.ColorMode,map);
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
    part = struct('Name',category.Name,'Color',category.Color,'Objects',members);
end

function result = values(members,property)
    [auxiliary,id] = oops.model.ObjectMeasurements.isAuxiliary(property);
    if auxiliary
        result = arrayfun(@(object) object.auxiliarySignalMean(id),members(:));
    else
        result = arrayfun(@(object) object.(property),members(:));
    end
end

function colors = pointColors(objects,y,allY,mode,map)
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
    label = object.Label;
    color = [0.7 0.7 0.7];
    if ~isempty(label), color = label.Color; end
end

function trace = markers(part,x,y,colors,settings,xLabel,yLabel,swarm,k)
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
    out = replace(replace(replace(text,"&","&amp;"),"<","&lt;"),">","&gt;");
end

function trace = hullTrace(part,x,y,settings)
    trace = [];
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
    traces = {};
    bars = {};
    spread = ones(size(y));
    face = part.Color;
    edge = part.Color;
    crossed = (settings.GroupingType == "Group" && settings.ColorMode == "Label") || ...
        (settings.GroupingType == "Label" && settings.ColorMode == "Group");
    if crossed
        face = [1 1 1];
        if ~isempty(axesSettings.AxesColor), face = axesSettings.AxesColor; end
        edge = [0 0 0];
    end
    if (settings.PointsVisible || settings.ViolinOutlinesVisible) && min(y) < max(y)
        levels = linspace(min(y),max(y),64);
        density = ksdensity(y,levels);
        density = density/max(density);
        spread = interp1(levels,density,y);
        if settings.ViolinOutlinesVisible
            width = density*settings.XJitterWidth/2;
            traces{end+1} = outline([k,k+width,k,k-fliplr(width),k], ...
                [levels(1),levels,levels(end),fliplr(levels),levels(1)], ...
                rgba(pick(face,settings.ViolinFaceColor,settings.ViolinFaceColorMode),settings.ViolinFaceAlpha), ...
                rgba(pick(edge,settings.ViolinEdgeColor,settings.ViolinEdgeColorMode),settings.ViolinEdgeAlpha), ...
                settings.ViolinLineWidth);
        end
    end
    if settings.ErrorBarsVisible
        center = mean(y);
        if settings.CentralStatistic == "median", center = median(y); end
        bounds = center + [-1 1]*std(y);
        if settings.ErrorStatistic == "sem", bounds = center + [-1 1]*std(y)/sqrt(numel(y)); end
        if settings.ErrorStatistic == "iqr", bounds = prctile(y,[25 75]); end
        color = rgba(pick(part.Color,settings.ErrorBarsColor,settings.ErrorBarsColorMode),1);
        lo = bounds(1);
        hi = bounds(2);
        bars{end+1} = outline([k,k,NaN,k-.05,k+.05,NaN,k-.05,k+.05], ...
            [lo,hi,NaN,lo,lo,NaN,hi,hi],"",color,settings.ErrorBarsLineWidth);
        bars{end+1} = outline([k-.12,k+.12],[center,center],"",color,settings.CentralStatLineWidth);
    end
end

function trace = outline(x,y,fill,edge,width)
    trace = struct('type',"scatter",'mode',"lines",'x',x,'y',y, ...
        'hoverinfo',"skip",'showlegend',false,'line',struct('color',edge,'width',width));
    if ~isempty(fill) && string(fill) ~= ""
        trace.fill = "toself";
        trace.fillcolor = fill;
    end
end

function value = pick(automatic,custom,mode)
    value = automatic;
    if strcmpi(mode,"custom"), value = custom; end
end

function value = rgba(color,alpha)
    value = compose("rgba(%d,%d,%d,%.5g)",[round(255*color),repmat(alpha,size(color,1),1)]);
    if isscalar(value), value = char(value); else, value = cellstr(value); end
end
