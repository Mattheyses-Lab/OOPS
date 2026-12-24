% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function spec = polarPlot(project,spec)
%POLARPLOT Draw the MATLABX demo's Cartesian polar canvas with OOPS axial data.

    % Read the histogram style, including the source scope, measured angle, bin count, and wedge
    % appearance.
    style = project.Settings.PolarHistogram;

    % Read the separately saved title and label sizes that the polar drawing needs.
    axesStyle = project.Settings.PolarHistogramAxes;

    % Plotly uses CSS pixels. Convert point settings at 96 pixels per 72 points.
    pixelsPerUnit = 1;

    if axesStyle.FontUnits == "points", pixelsPerUnit = 4/3; end
    % Convert the label and title sizes separately because each has its own setting.
    labelSize = axesStyle.LabelFontSize*pixelsPerUnit;
    titleSize = axesStyle.TitleFontSize*pixelsPerUnit;

    % Use this opacity when composing CSS fill and stroke colors.
    wedgeAlpha = style.WedgeFaceAlpha;

    if style.DataSource == "Image"
        images = project.ActiveImage;
    else
        group = project.ActiveGroup;
        images = oops.model.Image.empty();

        if ~isempty(group), images = group.Images; end
    end

    % Gather angle measurements from each image in a separate cell before concatenating them.
    angles = cell(1,numel(images));

    for k = 1:numel(images)
        angles{k} = arrayfun(@(object) object.(style.Variable),images(k).Objects);
    end

    angles = cellfun(@(a) a(:).',angles,'UniformOutput',false);

    % Convert measurements from degrees to radians and normalize them to axial angles.
    data = oops.plot.PolarHistogramData(Angles=deg2rad([angles{:}]));

    % Use evenly spaced edges over one complete revolution.
    edges = linspace(0,2*pi,style.BinCount+1);

    % Place each axial observation in its bin and again at its antipodal direction.
    counts = histcounts([data.Angles,data.Angles+pi],edges);

    % Use the azimuth color map for wedge coloring by direction.
    map = oops.render.colormap(project.Settings.Colormaps,"Azimuth");

    for k = find(counts)
        % Read this nonempty bin’s lower and upper angular edges.
        edge = edges(k:k+1);

        % Use the midpoint angle to assign one color when a wedge is not subdivided.
        angle = mean(edge);

        % Read the default fill and outline colors from the axial lookup table.
        centerColor = axialColor(map,angle);

        % Initialize the wedge face and outline independently so either can be overridden.
        face = centerColor;
        outline = centerColor;

        if style.WedgeFaceColorMode == "custom", face = style.WedgeFaceColor; end
        if style.WedgeEdgeColorMode == "custom", outline = style.WedgeEdgeColor; end
        % SVG traces support solid fills. Subdivide a wedge for interpolated color.
        subdivisions = 1+7*(style.WedgeFaceColorMode == "interp" || style.WedgeEdgeColorMode == "interp");

        % Sample angular intervals for color interpolation along the wedge edge.
        step = linspace(edge(1),edge(2),subdivisions+1);

        % Subdivide along the same straight outer edge as the demo wedge.
        x = linspace(cos(edge(1)),cos(edge(2)),subdivisions+1)*counts(k);
        y = linspace(sin(edge(1)),sin(edge(2)),subdivisions+1)*counts(k);

        % Use the same bin range and count for hover text on every piece of this wedge.
        tip = sprintf('%.1f–%.1f° · %d counts',rad2deg(edge),counts(k));

        for j = 1:subdivisions
            f = face;

            if style.WedgeFaceColorMode == "interp", f = axialColor(map,mean(step(j:j+1))); end
            trace = wedge([0,x(j:j+1),0],[0,y(j:j+1),0],tip);
            trace.fill = "toself";
            trace.hoveron = "fills";

            % Keep alpha on the fill and stroke so they survive SVG export independently.
            trace.fillcolor = css(f,wedgeAlpha);
            trace.line = struct('width',0);
            spec.traces{end+1} = trace;
        end
        if style.WedgeLineWidth > 0
            if style.WedgeEdgeColorMode == "interp"
                % Connect the same outer wedge edge with sampled axial colors.
                for j = 1:subdivisions
                    trace = wedge(x(j:j+1),y(j:j+1),tip);
                    trace.line = struct('color',css(axialColor(map,mean(step(j:j+1))),wedgeAlpha),'width',style.WedgeLineWidth);
                    spec.traces{end+1} = trace;
                end

                for j = [1,numel(step)]
                    trace = wedge([0,x(j)],[0,y(j)],tip);
                    trace.line = struct('color',css(axialColor(map,step(j)),wedgeAlpha),'width',style.WedgeLineWidth);
                    spec.traces{end+1} = trace;
                end
            else
                trace = wedge([0,x(1),x(end),0],[0,y(1),y(end),0],tip);
                trace.line = struct('color',css(outline,wedgeAlpha),'width',style.WedgeLineWidth);
                spec.traces{end+1} = trace;
            end
        end
    end

    % Find the highest count, with a minimum of one to keep an empty plot drawable.
    peak = max([1 counts]);

    % Choose a power-of-ten unit for about four radial intervals.
    unit = 10^floor(log10(peak/4));

    % Select a readable radial step from this set of scaled candidates.
    spacings = [1 2 5 10]*unit;
    spacing = spacings(find(spacings >= peak/4,1));

    % Round the outer circle up to the next grid step so the tallest wedge fits.
    radius = ceil(peak/spacing)*spacing;

    % Reserve a little Cartesian axis space outside the radial grid.
    bound = 1.18*radius;

    % Add circle shapes and annotations to the caller’s Plotly layout.
    layout = spec.layout;
    layout.shapes = {circle(radius,style.CircleColor,style.CircleLineWidth,css(style.CircleBackgroundColor,1))};

    for r = spacing:spacing:radius-spacing/2
        layout.shapes{end+1} = circle(r,style.GridlinesColor,style.GridlinesLineWidth,"transparent");
    end

    % Offset labels from the outside of the circle stroke by a fixed pixel gap.
    labelGap = 5 + style.CircleLineWidth/2;

    % Reserve side and bottom margins proportional to label size so the annotations remain
    % visible.
    side = ceil(2.5*labelSize + labelGap);
    bottom = ceil(1.25*labelSize + labelGap);
    layout.annotations = cell(1,12);

    for k = 0:11
        % Place a grid direction and label every 30 degrees around the circle.
        angle = k*pi/6;
        x = cos(angle)*radius;
        y = sin(angle)*radius;

        if k < 6
            layout.shapes{end+1} = struct('type',"line",'layer',"below",'x0',-x,'x1',x,'y0',-y,'y1',y, ...
                'line',struct('color',css(style.GridlinesColor,1),'width',style.GridlinesLineWidth));
        end

        % Anchor the inward edge at the circle and offset it in CSS pixels.
        % Choose text anchors so annotations extend away from the circle on each side.
        horizontal = "center";
        vertical = "middle";

        if mod(k,6) ~= 3
            if x > 0, horizontal = "left"; else, horizontal = "right"; end
        end

        if mod(k,6) ~= 0
            if y > 0, vertical = "bottom"; else, vertical = "top"; end
        end

        layout.annotations{k+1} = struct('x',x,'y',y,'xshift',x/radius*labelGap, ...
            'yshift',y/radius*labelGap,'xanchor',horizontal,'yanchor',vertical,'borderpad',0, ...
            'text',string(k*30)+"°",'showarrow',false, ...
            'font',struct('color',css(style.LabelsColor,1),'size',labelSize));
    end

    % Reserve the same space at top and bottom until a title needs additional clearance.
    top = bottom;

    if axesStyle.TitleVisible
        % Include the top angle label in the fixed clearance above the circle.
        titleOffset = bottom + 8;

        % Use the active source scope and readable object property name as the title.
        title = style.DataSource+" — "+oops.model.ObjectMeasurements.label(style.Variable,project);
        layout.annotations{end+1} = struct('x',0,'y',radius,'yshift',titleOffset, ...
            'xanchor',"center",'yanchor',"bottom",'borderpad',0,'text',title, ...
            'showarrow',false,'font',struct('size',titleSize));
        top = ceil(titleOffset + 1.25*titleSize + 2);
    end

    layout.xaxis = struct('visible',false,'fixedrange',true,'range',[-bound bound],'constrain',"domain");
    layout.yaxis = layout.xaxis;
    layout.yaxis.scaleanchor = "x";
    layout.yaxis.scaleratio = 1;
    layout.showlegend = false;
    layout.margin = struct('l',side,'r',side,'t',top,'b',bottom);
    layout.paper_bgcolor = css(style.BackgroundColor,1);
    layout.plot_bgcolor = layout.paper_bgcolor;
    layout.font = struct('color',css(style.LabelsColor,1));
    spec.layout = layout;
end

function trace = wedge(x,y,tip)
%WEDGE Create a Plotly line trace for one wedge edge or fill polygon.

    trace = struct('type',"scatter",'mode',"lines",'x',x,'y',y,'showlegend',false, ...
        'name',tip,'hovertemplate',string(tip)+"<extra></extra>");
end

function shape = circle(radius,color,width,fill)
%CIRCLE Build a Plotly circle shape centered at zero with the requested radius and style.

    shape = struct('type',"circle",'layer',"below",'x0',-radius,'x1',radius,'y0',-radius,'y1',radius, ...
        'fillcolor',fill,'line',struct('color',css(color,1),'width',width));
end

function color = axialColor(map,angle)
%AXIALCOLOR Wrap an angle modulo pi and map it to the closest LUT row.

    color = map(1+round(mod(angle,pi)/pi*(size(map,1)-1)),:);
end

function value = css(color,alpha)
%CSS Convert a normalized RGB triplet and alpha to a CSS rgba color.

    value = string(sprintf('rgba(%d,%d,%d,%.5g)',round(color*255),alpha));
end
