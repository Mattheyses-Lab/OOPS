function spec = plotSpec(project,sourceID,corrected,readAuxiliaryPlane)
%PLOTSPEC Adapt OOPS measurements and profiles to the MATLABX web plot host.

    % Use the active object for the intensity fit or midline scan. Project plots choose their
    % scope independently.
    object = project.ActiveObject;

    % Initialize the common Plotly layout and an empty trace list before dispatching by source.
    spec = struct('traces',{{}},'layout',struct('margin', ...
        struct('l',60,'r',60,'t',24,'b',52),'hovermode',"closest", ...
        'paper_bgcolor',"#FFFFFF",'plot_bgcolor',"#FFFFFF",'font',struct('color',"#000000"), ...
        'legend',struct('x',0.99,'y',0.99,'xanchor',"right",'yanchor',"top")));
    switch sourceID
        case "IntensityFit"
            if isempty(object)
                spec = emptyPlot(spec,"No active object");
                return;
            end

            if nargin < 3, corrected = []; end
            % Fit the corrected polarization intensities over the object and retain the individual
            % pixel curves and peak locations.
            fit = oops.analysis.polarization.objectIntensityFit(object,corrected);

            % Read the visibility and styling options for the fit curves and peak annotations.
            settings = project.Settings.ObjectIntensityProfile;

            % Convert the fitted angle samples to degrees for the plot’s horizontal axis.
            x = rad2deg(fit.Angles);

            if settings.ShowPixels
                % Count one sampled curve per object pixel.
                count = size(fit.Curves,1);

                % Repeat the angle axis for each pixel, ending each column with a NaN to break the
                % Plotly line.
                xx = repmat([x NaN].',1,count);

                % Transpose the fitted intensities so they align with the repeated angle columns
                % and add the same breaks.
                yy = [fit.Curves.';nan(1,count)];
                t = lineTrace(xx(:),yy(:),"Pixel fits",settings.PixelLinesColor, ...
                    settings.PixelLinesWidth,settings.PixelLinesStyle);
                t.hoverinfo = "skip";
                spec.traces{end+1} = t;
            end
            if settings.ShowPeaks
                spec.traces{end+1} = peakTrace(fit.PeakAngles,fit.Peaks,"Pixel peaks", ...
                    settings.AzimuthLinesColor,settings.AzimuthLinesWidth,settings.AzimuthLinesStyle);
            end
            if settings.ShowAnnotations && isfinite(fit.MeanPeakAngle)
                spec.traces{end+1} = peakTrace(fit.MeanPeakAngle,fit.MeanPeak,"Mean peak", ...
                    settings.AnnotationsColor,settings.AnnotationsWidth,settings.AnnotationsStyle);
            end

            spec.traces{end+1} = lineTrace(x,fit.Mean,"Mean fit",settings.FitLineColor, ...
                settings.FitLineWidth,settings.FitLineStyle);
            spec.layout.xaxis = struct('title',"Polarization angle (degrees)", ...
                'range',[0 180],'tickmode',"linear",'tick0',0,'dtick',45);
            % Scale to the fitted curves. Peak guides start at zero and should
            % not enlarge the range when the curves occupy a narrow band.
            values = fit.Mean(:);
            if settings.ShowPixels, values = [values;fit.Curves(:)]; end
            spec.layout.yaxis = struct('title',"Normalized intensity", ...
                'range',fitRange(values),'autorange',false);
            spec.layout.paper_bgcolor = rgb(settings.BackgroundColor);
            spec.layout.plot_bgcolor = rgb(settings.BackgroundColor);
            spec.layout.font = struct('color',rgb(settings.ForegroundColor));
            spec.layout = applyAxes(spec.layout,project.Settings.ObjectIntensityProfileAxes);

        case "MidlineScan"
            if isempty(object) || ~oops.analysis.midline.hasUsableMidline(object.Midline)
                spec = emptyPlot(spec,"No usable midline");
                return;
            end

            % Read the requested scan sources, spacing, normalization, and line appearance.
            settings = project.Settings.ObjectMidlineScan;

            % Resolve the scan source IDs and their auxiliary channel definitions in project
            % order.
            [channels,definitions] = oops.analysis.midline.midlineSources(object.Parent,settings);

            if isempty(channels)
                spec = emptyPlot(spec,"No auxiliary channels are assigned to this image");
                return;
            end

            if nargin < 4, readAuxiliaryPlane = @(assignment) assignment.getPlane(); end
            % Sample each plane along the same midline and return their shared cumulative distance
            % coordinate.
            [distance,profiles] = oops.analysis.midline.objectMidlineScan(object,channels,settings,readAuxiliaryPlane);
            spec.layout.xaxis = struct('title',"Distance (px)");

            % Use two Y axes only when order and intensity are displayed together.
            dual = any(channels == "Order") && any(channels ~= "Order");

            % Prepare an intensity axis that can become either the left primary axis or the right
            % overlay axis.
            intensityAxis = struct('title',"Intensity");

            if any(channels == "Order")
                spec.layout.yaxis = struct('title',"Order");
            else
                spec.layout.yaxis = intensityAxis;
            end
            if dual
                intensityAxis.overlaying = "y";
                intensityAxis.side = "right";
                spec.layout.yaxis2 = intensityAxis;
            end

            % Count auxiliary traces separately because the definitions list excludes primary
            % intensity and order.
            auxiliaryIndex = 0;

            for k = 1:numel(channels)
                % Read the profile’s source ID, then resolve its display label and style.
                channel = channels(k);

                % Default to the scan source name. Auxiliary traces substitute the matching
                % project channel label.
                label = channel;

                if startsWith(channel,"Auxiliary:")
                    auxiliaryIndex = auxiliaryIndex+1;
                    label = definitions(auxiliaryIndex).Name;
                    color = definitions(auxiliaryIndex).Color;
                    channel = "Intensity";
                else
                    color = settings.(channel+"Color");
                end

                t = lineTrace(distance,profiles{k},label,color, ...
                    settings.(channel+"Width"),settings.(channel+"Style"));
                if dual && channel == "Intensity", t.yaxis = "y2"; end
                spec.traces{end+1} = t;
            end

            if dual
                order = channels == "Order";
                spec.layout.yaxis = clipMidlineZero(spec.layout.yaxis,profiles(order));
                spec.layout.yaxis2 = clipMidlineZero(spec.layout.yaxis2,profiles(~order));
            else
                spec.layout.yaxis = clipMidlineZero(spec.layout.yaxis,profiles);
            end

            spec.layout.showlegend = ~isempty(definitions);
            spec.layout = applyAxes(spec.layout,project.Settings.ObjectMidlineScanAxes);

        case {"Scatterplot","Swarmplot"}
            % Match the top margin used by the MATLABX demo's Cartesian plots.
            spec.layout.margin.t = 56;
            % Select the grouped swarm trace builder and its independent axes settings.
            swarm = sourceID == "Swarmplot";
            domain = "ScatterPlot";

            if swarm, domain = "SwarmPlot"; end
            spec = oops.app.html.plot.measurementPlot(project,spec,swarm);
            spec.layout = applyAxes(spec.layout,project.Settings.(domain+"Axes"));

        case "PolarHistogram"
            spec = oops.app.html.plot.polarPlot(project,spec);
            spec.layout = applyAxes(spec.layout,project.Settings.PolarHistogramAxes);

    end
end

function axis = clipMidlineZero(axis,profiles)
%CLIPMIDLINEZERO Keep automatic padding above zero for nonnegative profiles.

    values = cellfun(@(profile) profile(:),profiles,'UniformOutput',false);
    values = vertcat(values{:});
    values = values(isfinite(values));
    if ~isempty(values) && all(values >= 0)
        axis.autorangeoptions = struct('clipmin',0);
    end
end

function limits = fitRange(values)
%FITRANGE Leave a small margin around the finite fitted intensities.

    values = values(isfinite(values));
    limits = [0 1];
    if isempty(values), return; end

    % Pad the fitted range by 5% on either side. A constant curve still needs
    % a finite vertical extent around its value.
    limits = double([min(values) max(values)]);
    span = diff(limits);
    if span == 0, span = max(abs(limits(1)),0.1); end
    limits = limits + [-1 1]*0.05*span;
end

function trace = lineTrace(x,y,name,color,width,style)
%LINETRACE Translate the MATLAB line style to the Plotly equivalent.

    styles = ["-","--",":","-."];
    dashes = ["solid","dash","dot","dashdot"];
    trace = struct('type',"scatter",'mode',"lines",'name',name, ...
        'x',reshape(x,1,[]),'y',reshape(y,1,[]),'line', ...
        struct('color',rgb(color),'width',width,'dash',dashes(styles == style)));
end

function trace = peakTrace(angles,peaks,name,color,width,style)
%PEAKTRACE Join independent guides in one trace with missing-value separators.

    x = repmat(rad2deg(angles(:)).',3,1);
    y = [zeros(1,numel(peaks));peaks(:).';nan(1,numel(peaks))];
    trace = lineTrace(x,y,name,color,width,style);
    trace.hoverinfo = "skip";
end

function css = rgb(color)
%RGB Format a normalized RGB triplet as a CSS hexadecimal color.

    css = string(sprintf('#%02X%02X%02X',round(255*color)));
end

function spec = emptyPlot(spec,message)
%EMPTYPLOT Display an empty-state message and hide axes with no data.

    spec.layout.annotations = struct('text',message,'xref',"paper",'yref',"paper", ...
        'x',0.5,'y',0.5,'showarrow',false);
    spec.layout.xaxis = struct('visible',false);
    spec.layout.yaxis = struct('visible',false);
end

function layout = applyAxes(layout,settings)
%APPLYAXES Honor the persisted axes appearance and limits for this plot type.

    layout.font.family = settings.FontName;

    % Use pixel sizes directly unless the settings specify points, which convert at 96/72.
    pixelsPerUnit = 1;

    if settings.FontUnits == "points", pixelsPerUnit = 4/3; end
    layout.font.size = settings.FontSize*pixelsPerUnit;

    if ~isempty(settings.ForegroundColor), layout.font.color = rgb(settings.ForegroundColor); end
    if ~isempty(settings.BackgroundColor), layout.paper_bgcolor = rgb(settings.BackgroundColor); end
    if ~isempty(settings.AxesColor), layout.plot_bgcolor = rgb(settings.AxesColor); end
    if isfield(layout,'title')
        if settings.TitleVisible
            layout.title.font.size = settings.TitleFontSize*pixelsPerUnit;
        else
            layout = rmfield(layout,'title');
            % Leave a small top gutter for the axes once the title is removed.
            layout.margin.t = 16;
        end
    end

    if settings.LegendVisible ~= "default", layout.showlegend = settings.LegendVisible == "on"; end
    % Use parallel name arrays to map Plotly axis fields to their OOPS settings.
    axesNames = ["xaxis","yaxis","yaxis2"];

    % An empty limit leaves the source’s automatic range in place.
    limitNames = ["XLimits","YLimits","RightYLimits"];

    % Apply tick spacing only to axes whose setting exists and is populated.
    tickNames = ["XTickInterval","YTickInterval","RightYTickInterval"];

    for k = 1:numel(axesNames)
        name = axesNames(k);

        if ~isfield(layout,name), continue; end
        % Edit a copy of this axis layout and put it back after applying its appearance.
        axis = layout.(name);

        % The polar renderer owns its equal-scale geometry and hidden axes.
        if isfield(axis,'visible') && ~axis.visible, continue; end
        % Override the plotted range only when two manual endpoints have been saved.
        limits = settings.(limitNames(k));

        if numel(limits) == 2
            axis.range = limits;
            axis.autorange = false;
        end
        if isprop(settings,tickNames(k)) && ~isempty(settings.(tickNames(k)))
            % For categorical axes, interpret the interval as a stride over existing tick labels.
            interval = settings.(tickNames(k));

            if isfield(axis,'tickmode') && axis.tickmode == "array"
                % A swarm's X ticks are named categories at whole-number centers.
                keep = 1:max(1,round(interval)):numel(axis.tickvals);
                axis.tickvals = axis.tickvals(keep);
                axis.ticktext = axis.ticktext(keep);
            else
                axis.tickmode = "linear";
                axis.dtick = interval;
            end
        end
        if isfield(axis,'title')
            axis.title = struct('text',axis.title, ...
                'font',struct('size',settings.LabelFontSize*pixelsPerUnit));
        end

        axis.showline = true;
        axis.color = layout.font.color;

        % Plotly draws a separate zero reference line unless explicitly disabled.
        axis.zeroline = false;

        if settings.TickDirection == "in"
            axis.ticks = "inside";
        elseif ismember(settings.TickDirection,["out","both"])
            axis.ticks = "outside";
        end

        axis.showgrid = settings.GridVisible;
        axis.mirror = settings.BoxVisible;
        axis.linewidth = settings.AxisLineWidth;
        layout.(name) = axis;
    end
    if isprop(settings,'LeftYColor') && ~isempty(settings.LeftYColor)
        layout.yaxis.color = rgb(settings.LeftYColor);
    end
    if isfield(layout,'yaxis2') && ~isempty(settings.RightYColor)
        layout.yaxis2.color = rgb(settings.RightYColor);
    end
end
