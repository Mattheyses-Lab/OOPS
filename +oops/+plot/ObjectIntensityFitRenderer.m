classdef ObjectIntensityFitRenderer < oops.plot.ObjectProfileRenderer
%OBJECTINTENSITYFITRENDERER Draw pixel fits, peak markers and the mean fit.
    properties (SetAccess=private)
        Fit
    end

    methods
        function obj = ObjectIntensityFitRenderer(fit,style)
            obj@oops.plot.ObjectProfileRenderer(style);
            obj.Fit = fit;
        end

        function limits = automaticAxesLimits(obj,axisName)
        %AUTOMATICAXESLIMITS Frame fitted curves independently of annotations.
            if axisName == "X"
                limits = [0 pi];
                return;
            end
            values = obj.Fit.Mean;
            if obj.Style.ShowPixels, values = obj.Fit.Curves; end
            limits = [min(values,[],'all'),max(values,[],'all')];
            margin = max(diff(limits)*0.05,0.01);
            limits = limits + [-margin margin];
        end
    end

    methods (Access=protected)
        function refreshGraphics(obj)
            refreshGraphics@oops.plot.ObjectProfileRenderer(obj);
            ax = obj.Host.Axes;
            fit = obj.Fit;
            style = obj.Style;
            if style.ShowPeaks && ~isempty(fit.Peaks)
                n = numel(fit.Peaks);
                x = [fit.PeakAngles,fit.PeakAngles,nan(n,1)];
                y = [zeros(n,1),fit.Peaks,nan(n,1)];
                obj.drawLine(x,y,"AzimuthLines");
            end
            if style.ShowPixels
                n = size(fit.Curves,1);
                obj.drawLine(repmat([fit.Angles,NaN],n,1), ...
                    [fit.Curves,nan(n,1)],"PixelLines");
            end
            if style.ShowAnnotations && isfinite(fit.MeanPeakAngle)
                obj.drawLine([fit.MeanPeakAngle,fit.MeanPeakAngle], ...
                    [0,fit.MeanPeak],"Annotations");
            end
            obj.drawLine(fit.Angles,fit.Mean,"FitLine");
            ax.XLabel.String = "Polarization angle";
            ax.YLabel.String = "Normalized intensity";
            ax.XLim = [0 pi];
            ax.YLim = [0 1];
            ax.XTick = 0:pi/4:pi;
            ax.XTickLabel = ["0°","45°","90°","135°","180°"];
        end
    end
end
