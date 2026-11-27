classdef ObjectMidlineScanRenderer < oops.plot.ObjectProfileRenderer
%OBJECTMIDLINESCANRENDERER Draw one profile per sampled image domain.
    properties (SetAccess=private)
        Distance
        Profiles
        Sources
    end

    methods
        function obj = ObjectMidlineScanRenderer(distance,profiles,sources,style)
            obj@oops.plot.ObjectProfileRenderer(style);
            obj.Distance = distance;
            obj.Profiles = profiles;
            obj.Sources = sources;
        end

        function capabilities = axesCapabilities(obj)
            capabilities = matlabx.ui.axes.PlotAxes.cartesianAxesCapabilities();
            if numel(obj.Sources) == 2
                capabilities(ismember(capabilities,["YLim","YTickInterval"])) = [];
            end
        end
    end

    methods (Access=protected)
        function attachGraphics(obj,axes)
            attachGraphics@oops.plot.ObjectProfileRenderer(obj,axes);
            if isempty(axes) && ~isempty(obj.Host) && isvalid(obj.Host)
                oldAxes = obj.Host.Axes;
                if isvalid(oldAxes) && oldAxes.BeingDeleted == "off" && numel(oldAxes.YAxis) > 1
                    % The host resets its axes after detaching content. Remove
                    % the second ruler first so that reset sees a single Y axis.
                    cla(oldAxes,'reset');
                end
            end
        end

        function refreshGraphics(obj)
            refreshGraphics@oops.plot.ObjectProfileRenderer(obj);
            ax = obj.Host.Axes;
            dual = numel(obj.Sources) == 2;
            sides = ["left","right"];
            for k = 1:numel(obj.Sources)
                if dual, yyaxis(ax,sides(k)); end
                source = obj.Sources(k);
                obj.drawLine(obj.Distance(:).',obj.Profiles{k}(:).',source);
                ax.YLabel.String = source;
                ax.YLimMode = 'auto';
            end
            if dual, yyaxis(ax,'left'); end
            ax.XLabel.String = "Distance (px)";
            ax.XLimMode = 'auto';
        end
    end
end
