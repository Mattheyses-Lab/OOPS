function spec = plotSpec(project,sourceID,corrected,readAuxiliaryPlane)
%PLOTSPEC Adapt OOPS measurements and profiles to the MATLABX web plot host.
    object = project.ActiveObject;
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
            fit = oops.analysis.objectIntensityFit(object,corrected);
            settings = project.Settings.ObjectIntensityProfile;
            x = rad2deg(fit.Angles);
            if settings.ShowPixels
                count = size(fit.Curves,1);
                xx = repmat([x NaN].',1,count);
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
            spec.layout.xaxis = struct('title',"Polarization angle (degrees)",'range',[0 180]);
            spec.layout.yaxis = struct('title',"Normalized intensity",'range',[0 1]);
            spec.layout.paper_bgcolor = rgb(settings.BackgroundColor);
            spec.layout.plot_bgcolor = rgb(settings.BackgroundColor);
            spec.layout.font = struct('color',rgb(settings.ForegroundColor));
            spec.layout = applyAxes(spec.layout,project.Settings.ObjectIntensityProfileAxes);

        case "MidlineScan"
            if isempty(object) || ~oops.analysis.hasUsableMidline(object.Midline)
                spec = emptyPlot(spec,"No usable midline");
                return;
            end
            settings = project.Settings.ObjectMidlineScan;
            [channels,definitions] = oops.analysis.midlineSources(object.Parent,settings);
            if isempty(channels)
                spec = emptyPlot(spec,"No auxiliary channels are assigned to this image");
                return;
            end
            if nargin < 4, readAuxiliaryPlane = @(assignment) assignment.getPlane(); end
            [distance,profiles] = oops.analysis.objectMidlineScan(object,channels,settings,readAuxiliaryPlane);
            spec.layout.xaxis = struct('title',"Distance (px)");
            dual = any(channels == "Order") && any(channels ~= "Order");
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
            auxiliaryIndex = 0;
            for k = 1:numel(channels)
                channel = channels(k);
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
            spec.layout.showlegend = ~isempty(definitions);
            spec.layout = applyAxes(spec.layout,project.Settings.ObjectMidlineScanAxes);

        case {"Scatterplot","Swarmplot"}
            swarm = sourceID == "Swarmplot";
            domain = "ScatterPlot";
            if swarm, domain = "SwarmPlot"; end
            spec = oops.app.html.measurementPlot(project,spec,swarm);
            spec.layout = applyAxes(spec.layout,project.Settings.(domain+"Axes"));

        case "PolarHistogram"
            spec = oops.app.html.polarPlot(project,spec);
            spec.layout = applyAxes(spec.layout,project.Settings.PolarHistogramAxes);

    end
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
    css = string(sprintf('#%02X%02X%02X',round(255*color)));
end

function spec = emptyPlot(spec,message)
    spec.layout.annotations = struct('text',message,'xref',"paper",'yref',"paper", ...
        'x',0.5,'y',0.5,'showarrow',false);
    spec.layout.xaxis = struct('visible',false);
    spec.layout.yaxis = struct('visible',false);
end

function layout = applyAxes(layout,settings)
%APPLYAXES Honor the persisted axes appearance and limits for this plot type.
    layout.font.family = settings.FontName;
    layout.font.size = settings.FontSize;
    if settings.FontUnits == "points", layout.font.size = layout.font.size*4/3; end
    if ~isempty(settings.ForegroundColor), layout.font.color = rgb(settings.ForegroundColor); end
    if ~isempty(settings.BackgroundColor), layout.paper_bgcolor = rgb(settings.BackgroundColor); end
    if ~isempty(settings.AxesColor), layout.plot_bgcolor = rgb(settings.AxesColor); end
    if isfield(layout,'title')
        if settings.TitleVisible
            layout.title.font.size = layout.font.size*settings.TitleFontSizeMultiplier;
        else
            layout = rmfield(layout,'title');
        end
    end
    if settings.LegendVisible ~= "default", layout.showlegend = settings.LegendVisible == "on"; end
    axesNames = ["xaxis","yaxis","yaxis2"];
    limitNames = ["XLimits","YLimits","RightYLimits"];
    tickNames = ["XTickInterval","YTickInterval","RightYTickInterval"];
    for k = 1:numel(axesNames)
        name = axesNames(k);
        if ~isfield(layout,name), continue; end
        axis = layout.(name);
        % The polar renderer owns its equal-scale geometry and hidden axes.
        if isfield(axis,'visible') && ~axis.visible, continue; end
        limits = settings.(limitNames(k));
        if numel(limits) == 2
            axis.range = limits;
            axis.autorange = false;
        end
        if isprop(settings,tickNames(k)) && ~isempty(settings.(tickNames(k)))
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
                'font',struct('size',layout.font.size*settings.LabelFontSizeMultiplier));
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
