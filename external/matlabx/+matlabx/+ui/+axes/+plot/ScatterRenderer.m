classdef ScatterRenderer < matlabx.ui.axes.PlotContent
%SCATTERRENDERER Render grouped scatter series into a transferable PlotAxes.
%
%   renderer = matlabx.ui.axes.plot.ScatterRenderer;
%   renderer.update(data,style);
%   host.mount(renderer);
%
% Data and style remain stored while detached. setData and setStyle update
% one half of the renderer state; update replaces both with one refresh.
%
% See also matlabx.ui.axes.PlotAxes, matlabx.ui.axes.PlotContent,
% matlabx.ui.axes.plot.ScatterData, matlabx.ui.axes.plot.ScatterStyle,
% matlabx.ui.axes.plot.Scatter

% matlabx - MATLAB utilities for app building, image display, and analysis.
% Copyright (C) 2026 William Dean
%
% This program is free software; you can redistribute it and/or modify it
% under the terms of the GNU General Public License as published by the Free
% Software Foundation; either version 2 of the License, or (at your option)
% any later version.
%
% This program is distributed in the hope that it will be useful, but WITHOUT
% ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
% FOR A PARTICULAR PURPOSE. See the GNU General Public License for more
% details.
%
% You should have received a copy of the GNU General Public License along
% with this program; if not, see <https://www.gnu.org/licenses/>.

    % Publicly readable renderer inputs retained across host transfers.
    properties (SetAccess=private)
        % Normalized grouped scatter data currently stored by the renderer.
        Data (1,1) matlabx.ui.axes.plot.ScatterData = matlabx.ui.axes.plot.ScatterData()
        % Appearance currently applied when the renderer is attached.
        Style (1,1) matlabx.ui.axes.plot.ScatterStyle = matlabx.ui.axes.plot.ScatterStyle()
    end

    % Renderer-owned primitives and legend graphics.
    properties (Access=private)
        % One low-level scatter group per logical data series.
        Plots (:,1) matlabx.ui.axes.plot.Scatter = matlabx.ui.axes.plot.Scatter.empty(0,1)
        % Legend associated with the current host axes.
        Legend matlab.graphics.illustration.Legend = matlab.graphics.illustration.Legend.empty()
        % Invisible proxy lines used to represent series in the legend.
        LegendPlots (:,1) matlab.graphics.chart.primitive.Line = matlab.graphics.chart.primitive.Line.empty()
    end

    methods

        function update(obj,data,style)
        %UPDATE Store normalized data and style, then perform one refresh.

            arguments
                obj
                data (1,1) matlabx.ui.axes.plot.ScatterData
                style (1,1) matlabx.ui.axes.plot.ScatterStyle
            end

            obj.Data = data;
            obj.Style = style;
            obj.refresh();
        end

        function setData(obj,data)
        %SETDATA Replace normalized plot data while preserving current style.

            obj.Data = data;
            obj.refresh();
        end

        function setStyle(obj,style)
        %SETSTYLE Replace renderer appearance while preserving current data.

            obj.Style = style;
            obj.refresh();
        end

    end

    methods (Access=protected)

        function refreshGraphics(obj)
        %REFRESHGRAPHICS Apply stored series, settings, and host-owned axes presentation.

            if isempty(obj.Host)
                return;
            end

            axes = obj.Host.Axes;
            data = obj.Data;
            style = obj.Style;
            obj.ensurePlots(axes,numel(data.XData));

            % Series colors supplied by the axes order when a setting uses auto mode.
            automatic = obj.seriesColors(axes,numel(obj.Plots));
            markers = {'o','s','^','h','p','d','v','>','<'};

            for k = 1:numel(obj.Plots)
                plot = obj.Plots(k);
                plot.Parent = axes;
                plot.HullVisible = 'off';
                plot.setData(data.XData{k},data.YData{k},data.CData{k});
                plot.Name = char(data.SeriesNames(k));
                if isempty(data.DataTipCells{k})
                    series = categorical(repmat(data.SeriesNames(k), ...
                        numel(data.XData{k}),1));
                    plot.DataTipCell = {{"Series","X","Y"}, ...
                        {series,data.XData{k},data.YData{k}}};
                else
                    plot.DataTipCell = data.DataTipCells{k};
                end
                plot.DataTipFormat = style.DataTipFormat;
                plot.MarkerSize = style.MarkerSize;
                plot.MarkerLineWidth = style.MarkerLineWidth;
                if style.MarkerFaceColorMode == "CData"
                    plot.MarkerFaceColor = 'flat';
                else
                    plot.MarkerFaceColor = obj.resolveColor( ...
                        style.MarkerFaceColorMode,style.MarkerFaceColor,automatic(k,:));
                end
                plot.MarkerFaceAlpha = style.MarkerFaceAlpha;
                plot.MarkerEdgeAlpha = style.MarkerEdgeAlpha;
                if style.MarkerMode == "single"
                    plot.Marker = 'o';
                else
                    plot.Marker = markers{mod(k-1,numel(markers))+1};
                end

                if style.MarkerEdgeColorMode == "CData"
                    plot.MarkerEdgeColor = 'flat';
                else
                    plot.MarkerEdgeColor = obj.resolveColor( ...
                        style.MarkerEdgeColorMode,style.MarkerEdgeColor,automatic(k,:));
                end

                plot.HullLineWidth = style.HullLineWidth;
                plot.HullFaceAlpha = style.HullFaceAlpha;
                plot.HullEdgeAlpha = style.HullEdgeAlpha;

                plot.HullFaceColor = obj.resolveColor( ...
                    style.HullFaceColorMode,style.HullFaceColor,automatic(k,:));
                plot.HullEdgeColor = obj.resolveColor( ...
                    style.HullEdgeColorMode,style.HullEdgeColor,automatic(k,:));

                plot.HullType = char(style.HullType);
                plot.HullVisible = matlab.lang.OnOffSwitchState(style.HullVisible);
                plot.PointsVisible = 'on';
            end

            axes.Title.String = char(style.Title);
            axes.XLabel.String = char(style.XLabel);
            axes.YLabel.String = char(style.YLabel);
            axes.Colormap = style.Colormap;
            axes.CLim = style.CLim;
            axes.XScale = 'linear';
            axes.YScale = 'linear';
            if style.XLimMode == "manual"
                axes.XLim = style.XLim;
            else
                axes.XLimMode = 'auto';
            end
            if style.YLimMode == "manual"
                axes.YLim = style.YLim;
            else
                axes.YLimMode = 'auto';
            end
            axes.XTickMode = 'auto';
            axes.YTickMode = 'auto';
            axes.XTickLabelMode = 'auto';
            axes.YTickLabelMode = 'auto';
            obj.Host.BackgroundColor = style.BackgroundColor;
            obj.Host.Color = style.BackgroundColor;
            obj.Host.ForegroundColor = style.ForegroundColor;
            obj.refreshLegend(axes,automatic);

            % Hull patches remain behind points and legend proxy graphics.
            if style.HullVisible
                children = axes.Children;
                isHull = false(size(children));
                for k = 1:numel(obj.Plots)
                    graphics = obj.Plots(k).exportGraphics();
                    isHull = isHull | children == graphics{2};
                end
                if any(isHull)
                    axes.Children = [children(~isHull); children(isHull)];
                end
            end
        end

    end

    methods

        function handleEvent(obj,kind,event)
        %HANDLEEVENT Delegate routed data-tip gestures to all scatter groups.
            if ~any(string(kind) == ["Down","Move","Leave"])
                return;
            end
            for k = 1:numel(obj.Plots)
                obj.Plots(k).handleEvent(event);
            end
        end

        function openProperties(obj)
        %OPENPROPERTIES Open shared axes properties for the attached plot.
            if ~isempty(obj.Host)
                obj.Host.openAxesProperties();
            end
        end

        function defaults = axesViewDefaults(obj)
        %AXESVIEWDEFAULTS Report configured limits and tick modes for the dialogs.
            % Start with automatic framing and replace any configured ranges.
            defaults = struct("XLim","auto","YLim","auto","YTickInterval","auto");
            for property = ["XLim","YLim"]
                if ~isempty(obj.Style.(property))
                    defaults.(property) = obj.Style.(property);
                end
            end
            defaults.XTickInterval = "auto";
            defaults.LegendVisible = "off";
            if obj.Style.LegendVisible, defaults.LegendVisible = "on"; end
        end

        function capabilities = axesCapabilities(obj)
        %AXESCAPABILITIES List the shared controls supported by this renderer.
            capabilities = [axesCapabilities@matlabx.ui.axes.PlotContent(obj),"Legend"];
        end

        function cleanup = beginExportStyleScale(obj,scale)
        %BEGINEXPORTSTYLESCALE Compensate rendered marker areas and strokes.
            plots = obj.Plots(isvalid(obj.Plots));
            graphics = cell(1,0);
            for k = 1:numel(plots)
                graphics = [graphics,plots(k).exportGraphics()]; %#ok<AGROW>
            end
            cleanup = matlabx.ui.axes.internal.scaleExportGraphics(graphics,scale);
        end

        function delete(obj)
        %DELETE Release renderer-owned plot primitives and legend proxies.

            delete(obj.LegendPlots(isvalid(obj.LegendPlots)));
            delete(obj.Legend(isvalid(obj.Legend)));
            obj.detach();
            delete(obj.Plots(isvalid(obj.Plots)));
        end

    end

    methods (Access=protected)

        function attachGraphics(obj,axes)
        %ATTACHGRAPHICS Move existing scatter primitives to the new stable axes.

            for k = 1:numel(obj.Plots)
                obj.Plots(k).Parent = axes;
            end
        end

        function hideGraphics(obj)
        %HIDEGRAPHICS Hide renderer primitives while no PlotAxes owns them.

            for k = 1:numel(obj.Plots)
                obj.Plots(k).PointsVisible = 'off';
                obj.Plots(k).HullVisible = 'off';
            end

            delete(obj.LegendPlots(isvalid(obj.LegendPlots)));
            obj.LegendPlots = matlab.graphics.chart.primitive.Line.empty();
            delete(obj.Legend(isvalid(obj.Legend)));
            obj.Legend = matlab.graphics.illustration.Legend.empty();
        end

    end

    methods (Access=private)

        function limits = dialogLimits(obj,stored,dimension)
        %DIALOGLIMITS Return stored or currently rendered limits for editing.

            if ~isempty(stored)
                limits = stored;
            elseif ~isempty(obj.Host) && isvalid(obj.Host)
                limits = obj.Host.Axes.(dimension + "Lim");
            else
                limits = [0 1];
            end
        end

        function mode = displayMode(~,mode)
        %DISPLAYMODE Convert the style's lowercase mode to a dialog label.

            mode = upper(extractBefore(string(mode),2)) + ...
                extractAfter(string(mode),1);
        end

        function ensurePlots(obj,axes,count)
        %ENSUREPLOTS Match renderer-owned primitive sets to normalized series count.

            obj.Plots = obj.Plots(isvalid(obj.Plots));

            for k = numel(obj.Plots)+1:count
                obj.Plots(k,1) = matlabx.ui.axes.plot.Scatter(axes);
            end

            if numel(obj.Plots) > count
                delete(obj.Plots(count+1:end));
                obj.Plots = obj.Plots(1:count);
            end
        end

        function colors = seriesColors(~,axes,count)
        %SERIESCOLORS Repeat the axes color order for every rendered series.

            order = axes.ColorOrder;
            indices = mod(0:count-1,size(order,1))+1;
            colors = order(indices,:);
        end

        function color = resolveColor(~,mode,custom,automatic)
        %RESOLVECOLOR Select a custom color or the series color-order value.
            if mode == "Custom"
                color = custom;
            else
                color = automatic;
            end
        end

        function refreshLegend(obj,axes,colors)
        %REFRESHLEGEND Recreate axes-specific proxy graphics after host transfer.

            delete(obj.LegendPlots(isvalid(obj.LegendPlots)));
            obj.LegendPlots = matlab.graphics.chart.primitive.Line.empty();
            delete(obj.Legend(isvalid(obj.Legend)));
            obj.Legend = matlab.graphics.illustration.Legend.empty();

            if ~obj.Host.resolveLegendVisibility(obj.Style.LegendVisible)
                return;
            end

            for k = 1:numel(obj.Data.SeriesNames)
                obj.LegendPlots(k,1) = plot(axes,NaN,NaN, ...
                    'LineStyle','none','Marker','o','MarkerSize',6, ...
                    'MarkerFaceColor',colors(k,:),'MarkerEdgeColor',colors(k,:), ...
                    'DisplayName',char(obj.Data.SeriesNames(k)));
            end

            obj.Legend = legend(axes,obj.LegendPlots,'Location','best');
        end

    end

end
