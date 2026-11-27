classdef TileDividers < matlabx.ui.axes.ImageAxesOverlayContent
%TILEDIVIDERS Draw shared tile edges as one passive ImageAxes line.

    properties (Access=private)
        Points (:,2) double = zeros(0,2)
        Graphic = []
    end

    methods
        function setData(obj,points)
            obj.Points = points;
            obj.updateGraphic();
        end

        function attach(obj,parent,~)
            obj.Graphic = line(parent,NaN,NaN,'Color',[.5 .5 .5], ...
                'LineWidth',0.5,'HitTest','off','PickableParts','none', ...
                'Clipping','on','Tag','oops.TileDividers');
            obj.updateGraphic();
        end

        function detach(obj)
            if isgraphics(obj.Graphic), delete(obj.Graphic); end
            obj.Graphic = [];
        end
    end

    methods (Access=private)
        function updateGraphic(obj)
            if isgraphics(obj.Graphic)
                set(obj.Graphic,'XData',obj.Points(:,1),'YData',obj.Points(:,2));
            end
        end
    end
end
