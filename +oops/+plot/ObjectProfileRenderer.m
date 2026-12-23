classdef (Abstract) ObjectProfileRenderer < matlabx.ui.axes.PlotContent
%OBJECTPROFILERENDERER Manage line graphics shared by object plot renderers.

    properties (SetAccess=private)
        Style
    end

    properties (Access=private)
        Lines = gobjects(0,1)
    end

    methods
        function obj = ObjectProfileRenderer(style)
            obj.Style = style;
        end

        function delete(obj)
            obj.detach();
            delete(obj.Lines(isgraphics(obj.Lines)));
        end

        function cleanup = beginExportStyleScale(obj,scale)
            cleanup = matlabx.ui.axes.internal.scaleExportGraphics(num2cell(obj.Lines),scale);
        end
    end

    methods (Access=protected)
        function attachGraphics(obj,axes)
            set(obj.Lines(isgraphics(obj.Lines)),'Parent',axes);
        end

        function hideGraphics(obj)
            set(obj.Lines(isgraphics(obj.Lines)),'Visible','off');
        end

        function refreshGraphics(obj)
            delete(obj.Lines(isgraphics(obj.Lines)));
            obj.Lines = gobjects(0,1);
            obj.Host.Color = obj.Style.BackgroundColor;
            obj.Host.BackgroundColor = obj.Style.BackgroundColor;
            obj.Host.ForegroundColor = obj.Style.ForegroundColor;
        end

        function drawLine(obj,x,y,prefix,color,label)
            style = obj.Style;
            if nargin < 6, label = ""; end
            if nargin < 5, color = style.(prefix+"Color"); end
            obj.Lines(end+1,1) = line(obj.Host.Axes,reshape(x.',1,[]), ...
                reshape(y.',1,[]),'Color',color,'DisplayName',label, ...
                'LineWidth',style.(prefix+"Width"),'LineStyle',style.(prefix+"Style"));
        end
    end
end
