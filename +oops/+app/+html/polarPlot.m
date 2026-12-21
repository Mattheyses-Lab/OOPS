% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function spec = polarPlot(project,spec)
%POLARPLOT Draw the MATLABX demo's Cartesian polar canvas with OOPS axial data.
    style = project.Settings.PolarHistogram;
    if style.DataSource == "Image"
        images = project.ActiveImage;
    else
        group = project.ActiveGroup;
        images = oops.model.Image.empty();
        if ~isempty(group), images = group.Images; end
    end
    angles = cell(1,numel(images));
    for k = 1:numel(images)
        angles{k} = arrayfun(@(object) object.(style.Variable),images(k).Objects);
    end
    angles = cellfun(@(a) a(:).',angles,'UniformOutput',false);
    data = oops.plot.PolarHistogramData(Angles=deg2rad([angles{:}]));
    edges = linspace(0,2*pi,style.BinCount+1);
    counts = histcounts([data.Angles,data.Angles+pi],edges);
    map = oops.render.colormap(project.Settings.Colormaps,"Azimuth");
    for k = find(counts)
        edge = edges(k:k+1);
        angle = mean(edge);
        centerColor = axialColor(map,angle);
        face = centerColor;
        outline = centerColor;
        if style.WedgeFaceColorMode == "custom", face = style.WedgeFaceColor; end
        if style.WedgeEdgeColorMode == "custom", outline = style.WedgeEdgeColor; end
        % SVG traces support solid fills. Subdivide a wedge for interpolated color.
        subdivisions = 1+7*(style.WedgeFaceColorMode == "interp" || style.WedgeEdgeColorMode == "interp");
        step = linspace(edge(1),edge(2),subdivisions+1);
        % Subdivide along the same straight outer edge as the demo wedge.
        x = linspace(cos(edge(1)),cos(edge(2)),subdivisions+1)*counts(k);
        y = linspace(sin(edge(1)),sin(edge(2)),subdivisions+1)*counts(k);
        tip = sprintf('%.1f–%.1f° · %d counts',rad2deg(edge),counts(k));
        for j = 1:subdivisions
            f = face;
            if style.WedgeFaceColorMode == "interp", f = axialColor(map,mean(step(j:j+1))); end
            trace = wedge([0,x(j:j+1),0],[0,y(j:j+1),0],tip);
            trace.fill = "toself";
            trace.hoveron = "fills";
            trace.fillcolor = css(f,style.WedgeFaceAlpha);
            trace.line = struct('width',0);
            spec.traces{end+1} = trace;
        end
        if style.WedgeLineWidth > 0
            if style.WedgeEdgeColorMode == "interp"
                % Connect the same outer wedge edge with sampled axial colors.
                for j = 1:subdivisions
                    trace = wedge(x(j:j+1),y(j:j+1),tip);
                    trace.line = struct('color',css(axialColor(map,mean(step(j:j+1))),1),'width',style.WedgeLineWidth);
                    spec.traces{end+1} = trace;
                end
                for j = [1,numel(step)]
                    trace = wedge([0,x(j)],[0,y(j)],tip);
                    trace.line = struct('color',css(axialColor(map,step(j)),1),'width',style.WedgeLineWidth);
                    spec.traces{end+1} = trace;
                end
            else
                trace = wedge([0,x(1),x(end),0],[0,y(1),y(end),0],tip);
                trace.line = struct('color',css(outline,1),'width',style.WedgeLineWidth);
                spec.traces{end+1} = trace;
            end
        end
    end
    peak = max([1 counts]);
    unit = 10^floor(log10(peak/4));
    spacings = [1 2 5 10]*unit;
    spacing = spacings(find(spacings >= peak/4,1));
    radius = ceil(peak/spacing)*spacing;
    bound = 1.18*radius;
    layout = spec.layout;
    layout.shapes = {circle(radius,style.CircleColor,style.CircleLineWidth,css(style.CircleBackgroundColor,1))};
    for r = spacing:spacing:radius-spacing/2
        layout.shapes{end+1} = circle(r,style.GridlinesColor,style.GridlinesLineWidth,"transparent");
    end
    layout.annotations = cell(1,12);
    for k = 0:11
        angle = k*pi/6;
        x = cos(angle)*radius;
        y = sin(angle)*radius;
        if k < 6
            layout.shapes{end+1} = struct('type',"line",'layer',"below",'x0',-x,'x1',x,'y0',-y,'y1',y, ...
                'line',struct('color',css(style.GridlinesColor,1),'width',style.GridlinesLineWidth));
        end
        layout.annotations{k+1} = struct('x',1.08*x,'y',1.08*y,'text',string(k*30)+"°", ...
            'showarrow',false,'font',struct('color',css(style.LabelsColor,1)));
    end
    layout.title = struct('text',style.DataSource+" — "+oops.model.ObjectMeasurements.label(style.Variable,project));
    layout.xaxis = struct('visible',false,'fixedrange',true,'range',[-bound bound],'constrain',"domain");
    layout.yaxis = layout.xaxis;
    layout.yaxis.scaleanchor = "x";
    layout.yaxis.scaleratio = 1;
    layout.showlegend = false;
    layout.margin = struct('l',12,'r',12,'t',48,'b',12);
    layout.paper_bgcolor = css(style.BackgroundColor,1);
    layout.plot_bgcolor = layout.paper_bgcolor;
    layout.font = struct('color',css(style.LabelsColor,1));
    spec.layout = layout;
end

function trace = wedge(x,y,tip)
    trace = struct('type',"scatter",'mode',"lines",'x',x,'y',y,'showlegend',false, ...
        'name',tip,'hovertemplate',string(tip)+"<extra></extra>");
end

function shape = circle(radius,color,width,fill)
    shape = struct('type',"circle",'layer',"below",'x0',-radius,'x1',radius,'y0',-radius,'y1',radius, ...
        'fillcolor',fill,'line',struct('color',css(color,1),'width',width));
end

function color = axialColor(map,angle)
    color = map(1+round(mod(angle,pi)/pi*(size(map,1)-1)),:);
end

function value = css(color,alpha)
    value = string(sprintf('rgba(%d,%d,%d,%.5g)',round(color*255),alpha));
end
