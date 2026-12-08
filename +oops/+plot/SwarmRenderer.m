classdef SwarmRenderer < matlabx.ui.axes.plot.ViolinRenderer
%SWARMRENDERER Add an OOPS summary command to the mounted plot.

    properties
        % Palette read when opening the summary window.
        DialogStyle (1,1) oops.config.GUIStyle = oops.config.GUIStyle()
        % Literal group names for the table, in plotted series order.
        SummaryGroupNames (:,1) string = "No data"
    end

    methods
        function contributeContextMenu(obj,menu)
            menu.addItem("OOPSSummaryStatistics","Summary statistics...", ...
                @(~,~) obj.showSummary(),Owner=obj,Separator="on");
        end
    end

    methods (Access=private)
        function showSummary(obj)
            oops.plot.showGroupSummary(obj.SummaryGroupNames, ...
                obj.Style.YLabel,obj.Data.Values,obj.DialogStyle);
        end
    end
end
