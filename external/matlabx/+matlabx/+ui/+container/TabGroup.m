classdef TabGroup < matlab.ui.componentcontainer.ComponentContainer
%TABGROUP Display selectable headers above persistent content panes.
%   group = matlabx.ui.container.TabGroup(parent) creates an empty group.
%   pane = group.addTab("Display") creates and returns a grid layout ready
%   for controls. Use group.getPane("Display") to retrieve it later.
%
%   Set SelectedTab to a tab name to switch panes. The first tab is selected
%   automatically. TabColor, SelectedTabColor, and PaneBackgroundColor can
%   be changed after construction. Their defaults match MATLAB's dark tabs.
%   BorderColor and BorderWidth control the perimeter and tab dividers.
%   The selected header meets the pane without a bottom divider.
%   VerticalChromeHeight reports the height outside the content pane even
%   before layout. SelectionChangedFcn receives OldTab and NewTab after a
%   selection change. Adding the first tab selects it silently.
%
%   Set HeightMode="fit" to fit the selected pane's rows. Use fixed pixel
%   heights or "fit" for its RowHeight. FittedHeight includes the pane's
%   padding and row spacing plus VerticalChromeHeight. It estimates the
%   height before native layout is available, such as inside a collapsed
%   accordion, and returns NaN in the default "fill" mode.
%   FittedHeightChangedFcn lets a parent resize when the fitted height changes.
%
%   See also matlabx.ui.container.Accordion,
%   matlabx.ui.container.demos.tabGroupDemo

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

    properties
        % Background color for unselected tab headers.
        TabColor (1,3) double {mustBeFinite,mustBeBetween(TabColor,0,1)} = [51 51 51]/255

        % Background color for the selected tab header.
        SelectedTabColor (1,3) double {mustBeFinite,mustBeBetween(SelectedTabColor,0,1)} = [33 33 33]/255

        % Background color of all content panes.
        PaneBackgroundColor (1,3) double {mustBeFinite,mustBeBetween(PaneBackgroundColor,0,1)} = [33 33 33]/255

        % Color of the perimeter and tab dividers.
        BorderColor (1,3) double {mustBeFinite,mustBeBetween(BorderColor,0,1)} = [97 97 97]/255

        % Thickness of the perimeter and tab dividers, in layout pixels.
        % Use zero to hide borders or whole pixels for even rendering.
        BorderWidth (1,1) double {mustBeFinite,mustBeNonnegative} = 1

        % Whether the selected pane fills the body or uses its content height.
        HeightMode (1,1) string {mustBeMember(HeightMode,["fill","fit"])} = "fill"
    end

    properties (Dependent)
        % Name of the selected tab, or "" while the group is empty.
        SelectedTab (1,1) string
    end

    properties (Dependent, SetAccess=private)
        % Tab names in display order.
        TabNames (1,:) string

        % Height of the tab strip and perimeter outside the pane, in layout pixels.
        VerticalChromeHeight (1,1) double

        % Total height for the enclosing layout row in fit mode, in pixels.
        FittedHeight (1,1) double
    end

    events (HasCallbackProperty, NotifyAccess=protected)
        % Emitted after a click or SelectedTab assignment switches the visible pane.
        SelectionChanged

        % Emitted when the fitted height changes after layout or content edits.
        FittedHeightChanged
    end

    properties (Constant, Access=private)
        % Header height before the bottom divider, including vertical padding.
        HeaderHeight (1,1) double = 27
    end

    properties (Access=private, Transient, NonCopyable)
        % Border-colored backing for the full tab group.
        OuterGrid

        % Two-row layout holding the header strip and the panes.
        MainGrid

        % Single-row strip containing one header grid per tab.
        HeaderStrip

        % Trailing cell that fills the unused width in the tab strip.
        HeaderFiller

        % Tab names and graphics in display order.
        Tabs = struct('Name',{},'Backing',{},'Header',{},'Label',{},'Pane',{})

        % Name of the selected tab.
        SelectedTab_ (1,1) string = ""

        % Index of the hovered header, or zero when none is hovered.
        HoveredTab (1,1) double = 0

        % Shared figure event router and this component's registration.
        Hub
        RouterID (1,1) double = NaN

        % Checks fitted height because native grid layout properties are not observable.
        FitTimer

        % Last height published to FittedHeightChanged listeners.
        LastFittedHeight (1,1) double = NaN
    end

    methods (Access=protected)
        function setup(obj)
        %SETUP Create the tab strip and register for header pointer events.
            obj.OuterGrid = uigridlayout(obj,[1 1], ...
                RowHeight={'1x'},ColumnWidth={'1x'},Padding=0,BackgroundColor=obj.BorderColor);
            % The inner grid's padding draws one perimeter around both rows.
            obj.MainGrid = uigridlayout(obj.OuterGrid,[2 1], ...
                RowHeight={0,'1x'},ColumnWidth={'1x'}, ...
                Padding=repmat(obj.BorderWidth,1,4),RowSpacing=0, ...
                BackgroundColor=obj.BorderColor);
            obj.HeaderStrip = uigridlayout(obj.MainGrid,[1 1], ...
                RowHeight={'1x'},ColumnWidth={'1x'},Padding=0, ...
                ColumnSpacing=obj.BorderWidth,BackgroundColor=obj.BorderColor);
            obj.HeaderStrip.Layout.Row = 1;
            obj.HeaderFiller = uigridlayout(obj.HeaderStrip,[1 1], ...
                RowHeight={'1x'},ColumnWidth={'1x'}, ...
                Padding=[0 obj.BorderWidth 0 0],BackgroundColor=obj.BorderColor);
            obj.HeaderFiller.Layout.Row = 1;
            % A blank label provides an opaque fill with a small fit height.
            uilabel(obj.HeaderFiller,Text="",FontSize=1,BackgroundColor=obj.TabColor);

            % Find the parent figure and share its router with other components.
            fig = ancestor(obj,'figure');
            obj.Hub = matlabx.ui.interaction.FigureEventHub.ensure(fig);
            obj.RouterID = obj.Hub.register(obj,Priority=10,CaptureDuringDrag=false);
        end

        function update(obj)
        %UPDATE Apply the perimeter, divider, and pane appearance.
            obj.OuterGrid.BackgroundColor = obj.BorderColor;
            obj.MainGrid.BackgroundColor = obj.BorderColor;
            obj.MainGrid.Padding = repmat(obj.BorderWidth,1,4);
            obj.HeaderStrip.BackgroundColor = obj.BorderColor;
            obj.HeaderStrip.ColumnSpacing = obj.BorderWidth;
            obj.HeaderFiller.BackgroundColor = obj.BorderColor;
            obj.HeaderFiller.Padding = [0 obj.BorderWidth 0 0];
            obj.HeaderFiller.Children.BackgroundColor = obj.TabColor;
            % Zero-height tracks keep inactive panes out of the native fit.
            rowHeights = {obj.headerStripHeight(),'1x'};
            if obj.HeightMode == "fit" && ~isempty(obj.Tabs)
                rowHeights = [rowHeights(1), num2cell(zeros(1,numel(obj.Tabs)))];
                selected = find([obj.Tabs.Name] == obj.SelectedTab_,1);
                rowHeights{selected+1} = 'fit';
                obj.MainGrid.RowHeight = rowHeights;
            end
            for index = 1:numel(obj.Tabs)
                % Restyle the pane in place and show it only when selected.
                tab = obj.Tabs(index);
                row = 2;
                if obj.HeightMode == "fit", row = index + 1; end
                tab.Pane.Layout.Row = row;
                tab.Pane.BackgroundColor = obj.PaneBackgroundColor;
                tab.Pane.Visible = matlab.lang.OnOffSwitchState(tab.Name == obj.SelectedTab_);
                obj.applyHeaderColor(index);
            end
            obj.MainGrid.RowHeight = rowHeights;
            obj.updateFitTimer();
        end
    end

    methods
        function pane = addTab(obj,name)
        %ADDTAB Append a uniquely named tab and return its content grid.
            arguments
                obj (1,1) matlabx.ui.container.TabGroup
                name (1,1) string {mustBeNonzeroLengthText}
            end

            if ~isempty(obj.getPane(name))
                error('matlabx:ui:container:DuplicateTab','A tab named "%s" already exists.',name);
            end

            % One fit-width header occupies the next column in the strip.
            index = numel(obj.Tabs) + 1;
            obj.HeaderStrip.ColumnWidth = [repmat({'fit'},1,index),{'1x'}];
            obj.HeaderFiller.Layout.Column = index + 1;
            % The backing's bottom padding exposes the divider color.
            backing = uigridlayout(obj.HeaderStrip,[1 1], ...
                RowHeight={'1x'},ColumnWidth={'fit'},Padding=0);
            backing.Layout.Row = 1;
            backing.Layout.Column = index;
            % The inset header holds the text and its spacing.
            header = uigridlayout(backing,[1 1], ...
                RowHeight={'1x'},ColumnWidth={'fit'},Padding=[10 5 10 5]);
            label = uilabel(header,Text=name,FontSize=12);

            % Panes share the body cell. Keeping them mounted preserves controls.
            pane = uigridlayout(obj.MainGrid,[1 1], ...
                RowHeight={'1x'},ColumnWidth={'1x'},Visible='off');
            pane.Layout.Row = 2;
            pane.Layout.Column = 1;
            obj.Tabs(index) = struct('Name',name,'Backing',backing, ...
                'Header',header,'Label',label,'Pane',pane);

            if index == 1
                % Initial selection is silent while callers build the panes.
                obj.SelectedTab_ = name;
                obj.update();
            else
                obj.update();
            end
        end

        function pane = getPane(obj,name)
        %GETPANE Return the named content grid, or [] if the tab is absent.
            arguments
                obj (1,1) matlabx.ui.container.TabGroup
                name (1,1) string
            end

            pane = [];
            for tab = obj.Tabs
                if tab.Name == name
                    pane = tab.Pane;
                    return;
                end
            end
        end

        function name = get.SelectedTab(obj)
        %GET.SELECTEDTAB Return the name of the selected tab.
            name = obj.SelectedTab_;
        end

        function names = get.TabNames(obj)
        %GET.TABNAMES Return the names accepted by getPane and SelectedTab.
            names = string([obj.Tabs.Name]);
        end

        function set.SelectedTab(obj,name)
        %SET.SELECTEDTAB Switch to an existing tab by name.
            if name == obj.SelectedTab_, return; end
            if isempty(obj.getPane(name))
                error('matlabx:ui:container:UnknownTab','No tab named "%s" exists.',name);
            end
            previous = obj.SelectedTab_;
            obj.SelectedTab_ = name;
            obj.update();
            notify(obj,'SelectionChanged', ...
                matlabx.ui.container.TabGroupSelectionChangedData(previous,name));
        end

        function height = get.VerticalChromeHeight(obj)
        %GET.VERTICALCHROMEHEIGHT Return the same geometry used by the layout.
            height = obj.headerStripHeight() + 2*obj.BorderWidth;
        end

        function height = get.FittedHeight(obj)
        %GET.FITTEDHEIGHT Return the selected pane's total layout height.
            height = NaN;
            if obj.HeightMode ~= "fit", return; end
            height = obj.VerticalChromeHeight;
            pane = obj.getPane(obj.SelectedTab_);
            if isempty(pane) || ~isvalid(pane), return; end

            % A new or collapsed pane may have no valid browser layout yet.
            % In that case use its current row definitions and controls.
            ancestor = pane;
            while ~isempty(ancestor)
                if isprop(ancestor,'Visible') && ancestor.Visible == "off", break; end
                if ~isprop(ancestor,'Parent'), break; end
                ancestor = ancestor.Parent;
            end
            position = pane.Position;
            if (isempty(ancestor) || ~isprop(ancestor,'Visible') || ancestor.Visible == "on") ...
                    && position(4) > 0 && ~isequal(position,[1 1 100 100])
                height = height + ceil(position(4));
            else
                height = height + ceil(estimateGridHeight(pane));
            end
        end

        function delete(obj)
        %DELETE Release the figure event registration before teardown.
            if ~isempty(obj.FitTimer) && isvalid(obj.FitTimer)
                stop(obj.FitTimer);
                delete(obj.FitTimer);
            end
            if ~isempty(obj.Hub) && isvalid(obj.Hub) && ~isnan(obj.RouterID)
                obj.Hub.unregister(obj.RouterID);
            end
        end
    end

    %% FigureEventHub routing
    methods
        function tf = matches(obj,event)
        %MATCHES Claim pointer movement and primary clicks on this group's headers.
            tf = (event.Kind == "Move" || ...
                (event.Kind == "Down" && event.MouseChord == "click")) ...
                && obj.headerIndex(event.Target) > 0;
        end

        function onDown(obj,event)
        %ONDOWN Select the header under the pointer.
            index = obj.headerIndex(event.Target);
            if index == 0, return; end
            obj.SelectedTab = obj.Tabs(index).Name;
            event.stop();
        end

        function onMove(obj,event)
        %ONMOVE Track the hovered header.
            obj.setHoveredTab(obj.headerIndex(event.Target));
        end

        function onEnter(obj,event)
        %ONENTER Initialize hover when the router enters the header strip.
            obj.onMove(event);
        end

        function onLeave(obj,~)
        %ONLEAVE Clear hover when the pointer leaves the header strip.
            obj.setHoveredTab(0);
        end

        % The hub protocol includes these events. Headers do not claim them.
        function onUp(~,~), end
        function onScroll(~,~), end
        function onKeyPress(~,~), end
        function onKeyRelease(~,~), end
    end

    methods (Access=private)
        function updateFitTimer(obj)
        %UPDATEFITTIMER Track native layout changes only in opt-in fit mode.
            if obj.HeightMode == "fit" && isempty(obj.FitTimer)
                obj.FitTimer = timer(ExecutionMode="fixedSpacing",Period=0.2, ...
                    TimerFcn=@(~,~) obj.publishFittedHeight());
                start(obj.FitTimer);
            elseif obj.HeightMode == "fill" && ~isempty(obj.FitTimer)
                stop(obj.FitTimer);
                delete(obj.FitTimer);
                obj.FitTimer = [];
                obj.LastFittedHeight = NaN;
            end
        end

        function publishFittedHeight(obj)
        %PUBLISHFITTEDHEIGHT Notify only when the enclosing row height changes.
            if ~isvalid(obj) || obj.BeingDeleted == "on", return; end
            height = obj.FittedHeight;
            if isequaln(height,obj.LastFittedHeight), return; end
            obj.LastFittedHeight = height;
            notify(obj,'FittedHeightChanged');
        end

        function height = headerStripHeight(obj)
        %HEADERSTRIPHEIGHT Include the bottom divider below unselected headers.
            height = 0;
            if ~isempty(obj.Tabs), height = obj.HeaderHeight + obj.BorderWidth; end
        end

        function index = headerIndex(obj,target)
        %HEADERINDEX Find the header that owns a target, or return zero.
            index = 0;
            for k = 1:numel(obj.Tabs)
                tab = obj.Tabs(k);
                if isequal(target,tab.Header) || isequal(target,tab.Label) ...
                        || isequal(target,tab.Backing)
                    index = k;
                    return;
                end
            end
        end

        function setHoveredTab(obj,index)
        %SETHOVEREDTAB Repaint only the previous and current headers.
            previous = obj.HoveredTab;
            if previous == index, return; end
            obj.HoveredTab = index;
            if previous > 0, obj.applyHeaderColor(previous); end
            if index > 0, obj.applyHeaderColor(index); end
        end

        function applyHeaderColor(obj,index)
        %APPLYHEADERCOLOR Resolve header colors and its bottom divider.
            tab = obj.Tabs(index);
            % Start with the unselected palette and a full bottom divider.
            color = obj.TabColor;
            bottomBorder = obj.BorderWidth;
            if tab.Name == obj.SelectedTab_
                color = obj.SelectedTabColor;
                bottomBorder = 0;
            end
            tab.Backing.BackgroundColor = obj.BorderColor;
            tab.Backing.Padding = [0 bottomBorder 0 0];
            if index == obj.HoveredTab && tab.Name ~= obj.SelectedTab_
                % Blend toward the contrasting color for a subtle hover tint.
                contrast = matlabx.colors.ops.getBWContrastColor(color);
                color = 0.88 * color + 0.12 * contrast;
            end
            tab.Header.BackgroundColor = color;
            % Use MATLAB's dark-theme text gray when light text is needed.
            tab.Label.FontColor = matlabx.colors.ops.getBWContrastColor(color) * (217/255);
        end
    end
end

function height = estimateGridHeight(grid)
%ESTIMATEGRIDHEIGHT Estimate fit rows before MATLAB can lay out the controls.
    rows = grid.RowHeight;
    rowHeights = zeros(size(rows));
    fixed = cellfun(@isnumeric,rows);
    rowHeights(fixed) = [rows{fixed}];

    for child = reshape(grid.Children,1,[])
        if child.Visible == "off", continue; end
        span = child.Layout.Row(1):child.Layout.Row(end);
        fitted = span(~fixed(span));
        if isempty(fitted), continue; end

        if isa(child,'matlab.ui.container.GridLayout')
            preferred = estimateGridHeight(child);
        else
            preferred = child.Position(4);
            % Unlaid-out text controls can still report their default size.
            if isprop(child,'FontSize')
                textHeight = ceil(1.4*child.FontSize);
                if isa(child,'matlab.ui.control.Label') || isa(child,'matlab.ui.control.CheckBox')
                    preferred = textHeight;
                else
                    preferred = max(preferred,textHeight+6);
                end
            end
        end
        % Fixed rows and inter-row gaps already cover part of a spanning child.
        remaining = preferred - sum(rowHeights(span)) - (numel(span)-1)*grid.RowSpacing;
        if remaining > 0, rowHeights(fitted) = rowHeights(fitted) + remaining/numel(fitted); end
    end
    height = sum(rowHeights) + sum(grid.Padding([2 4])) + max(0,numel(rows)-1)*grid.RowSpacing;
end
