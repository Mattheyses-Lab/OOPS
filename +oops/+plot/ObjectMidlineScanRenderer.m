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
                capabilities(capabilities == "YTickInterval") = [];
            end
        end

        function colors = yAxisDefaultColors(obj)
            colors = [];
            if numel(obj.Sources) == 2
                colors = [obj.Style.(obj.Sources(1)+"Color"); ...
                    obj.Style.(obj.Sources(2)+"Color")];
            end
        end
    end

    methods (Access=protected)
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
