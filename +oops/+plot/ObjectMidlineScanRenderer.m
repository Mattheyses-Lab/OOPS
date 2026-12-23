classdef ObjectMidlineScanRenderer < oops.plot.ObjectProfileRenderer
%OBJECTMIDLINESCANRENDERER Draw one profile per sampled image domain.
    properties (SetAccess=private)
        Distance
        Profiles
        Sources
        Auxiliary
    end

    methods
        function obj = ObjectMidlineScanRenderer(distance,profiles,sources,style,definitions)
            obj@oops.plot.ObjectProfileRenderer(style);
            obj.Distance = distance;
            obj.Profiles = profiles;
            obj.Sources = sources;
            if nargin < 5, definitions = oops.model.ChannelDefinition.empty(0,1); end
            obj.Auxiliary = definitions;
        end

        function capabilities = axesCapabilities(obj)
            capabilities = matlabx.ui.axes.PlotAxes.cartesianAxesCapabilities();
            if any(obj.Sources == "Order") && any(obj.Sources ~= "Order")
                capabilities(capabilities == "YTickInterval") = [];
            end
        end

        function colors = yAxisDefaultColors(obj)
            colors = [];
            if any(obj.Sources == "Order") && any(obj.Sources ~= "Order")
                colors = [obj.Style.OrderColor;obj.Style.IntensityColor];
            end
        end
    end

    methods (Access=protected)
        function refreshGraphics(obj)
            refreshGraphics@oops.plot.ObjectProfileRenderer(obj);
            ax = obj.Host.Axes;
            dual = any(obj.Sources == "Order") && any(obj.Sources ~= "Order");
            auxiliaryIndex = 0;
            for k = 1:numel(obj.Sources)
                source = obj.Sources(k);
                label = source;
                if startsWith(source,"Auxiliary:")
                    auxiliaryIndex = auxiliaryIndex+1;
                    definition = obj.Auxiliary(auxiliaryIndex);
                    color = definition.Color;
                    label = definition.Name;
                    source = "Intensity";
                else
                    color = obj.Style.(source+"Color");
                end
                if dual
                    if source == "Order", yyaxis(ax,'left'); else, yyaxis(ax,'right'); end
                end
                obj.drawLine(obj.Distance(:).',obj.Profiles{k}(:).',source,color,label);
                ax.YLabel.String = source;
                ax.YLimMode = 'auto';
            end
            if dual, yyaxis(ax,'left'); end
            ax.XLabel.String = "Distance (px)";
            ax.XLimMode = 'auto';
        end
    end
end
