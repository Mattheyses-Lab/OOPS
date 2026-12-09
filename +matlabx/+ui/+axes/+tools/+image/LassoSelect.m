classdef LassoSelect < matlabx.ui.axes.ImageAxesTool
%LASSOSELECT Select overlays with a freehand or click-by-click loop.
%   Start on the image background. Drag to trace a freehand stroke or click
%   to place a vertex. Between strokes, the preview follows the pointer.
%   Click the start marker or release a stroke over it to select. Hold Shift
%   or Alt when starting the loop to toggle or remove selection, respectively.
%   Press Escape to cancel an unfinished loop.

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
        % Overlay types eligible for selection, or "all".
        TargetTypes (1,:) string = "all"
    end

    properties (Access=private)
        % Committed vertices, including freehand samples, in image coordinates.
        Vertices (:,2) double = zeros(0,2)
        % Whether pointer movement is committing samples to the loop.
        PointerDown (1,1) logical = false
        % Selection operation chosen by the first mouse chord.
        SelectionMode (1,1) string = "replace"
        % Whether the pointer is over a start marker that can close the loop.
        CanClose (1,1) logical = false
    end

    properties (Access=private, Transient, NonCopyable)
        % Temporary open outline and pickable start marker.
        Preview = []
        StartMarker = []
    end

    methods
        function obj = LassoSelect(host)
        %LASSOSELECT Create the lasso-selection tool.
            obj@matlabx.ui.axes.ImageAxesTool(host, "LassoSelect", ...
                'Tooltip', 'Lasso selection', ...
                'Icon', matlabx.internal.Paths.icons('LassoWhiteFGTransparentBG.svg'), ...
                'LightThemeIcon', matlabx.internal.Paths.icons('LassoBlackFGTransparentBG.svg'), ...
                'DarkThemeIcon', matlabx.internal.Paths.icons('LassoWhiteFGTransparentBG.svg'), ...
                'Priority', 2, 'IsExclusive', true, ...
                'InterceptsDown', true, 'InterceptsMove', true, ...
                'InterceptsUp', true, 'InterceptsKeyPress', true);
        end

        function onInstall(obj)
        %ONINSTALL Register the active drawing mode.
            obj.addMode('DrawingLasso');
        end

        function onUninstall(obj)
        %ONUNINSTALL Clear the preview and remove the mode.
            obj.cancelDrawing();
            obj.removeMode('DrawingLasso');
        end

        function onDisabled(obj)
        %ONDISABLED Discard any unfinished loop.
            obj.cancelDrawing();
        end

        function contributeContextMenu(obj, menu)
        %CONTRIBUTECONTEXTMENU Add the tool's help entry.
            menu.addSubmenu("LassoSelect", "Lasso Select", "Owner", obj);
            menu.addItem("LassoSelect.Help", "Help...", ...
                @(~,~) obj.Host.openToolHelpWindow(obj), ...
                "Parent", "LassoSelect", "Owner", obj);
        end

        function summary = getHelpSummary(~)
            summary = "Select overlays by drawing a freehand or multi-point loop.";
        end

        function usage = getUsageHelp(~)
            usage = ["Start on the image background. Drag for freehand or click to place vertices."; ...
                "Click the first marker, or release a stroke over it, to select."; ...
                "Shift toggles and Alt removes when held at the start. Escape cancels."];
        end

        function bindings = getBindingHelp(obj)
        %GETBINDINGHELP Describe selection and closure gestures.
            bindings = struct("ToggleTool",obj.ToggleHotkey, ...
                "ReplaceSelection","start with a plain click or drag", ...
                "ToggleSelection","start with Shift held", ...
                "RemoveFromSelection","start with Alt held", ...
                "CloseLoop","click or release over the start marker", ...
                "CancelDrawing","escape");
        end

        function onDown(obj, E)
        %ONDOWN Start a loop, commit a click, or close at the start marker.
            xy = obj.getCursorPosition();
            if isempty(xy), return; end
            switch E.MouseChord
                case {"click","doubleclick"}
                    mode = "replace";
                case "shift+extendclick"
                    mode = "toggle";
                case "alt+click"
                    mode = "remove";
                otherwise
                    return
            end

            if obj.Mode.DrawingLasso
                if obj.isCloseTarget(E.Target)
                    obj.finishDrawing();
                    E.stop();
                    return
                end
                obj.appendVertex(xy);
            else
                if ~isempty(obj.Host.Overlays.overlayForTarget(E.Target)), return; end
                obj.SelectionMode = mode;
                obj.startDrawing(xy);
            end
            obj.PointerDown = true;
            obj.CanClose = false;
            obj.updatePreview(xy);
            E.stop();
        end

        function onMove(obj, E)
        %ONMOVE Trace while pressed, otherwise preview a straight edge.
            if ~obj.Mode.DrawingLasso, return; end
            xy = obj.getCursorPosition();
            if isempty(xy), return; end
            obj.CanClose = obj.isCloseTarget(E.Target);
            if obj.PointerDown && ~isequal(E.Target,obj.StartMarker)
                obj.appendVertex(xy);
            end
            obj.updatePreview(xy);
            E.stop();
        end

        function onUp(obj, E)
        %ONUP Finish a stroke or close the loop at its start marker.
            if ~obj.PointerDown, return; end
            obj.PointerDown = false;
            xy = obj.getCursorPosition();
            if obj.isCloseTarget(E.Target)
                obj.finishDrawing();
            elseif ~isempty(xy) && ~isequal(E.Target,obj.StartMarker)
                obj.appendVertex(xy);
                obj.updatePreview(xy);
            else
                obj.updatePreview(obj.Vertices(end,:));
            end
            E.stop();
        end

        function onKeyPress(obj, E)
        %ONKEYPRESS Cancel unfinished selection on Escape.
            if obj.Mode.DrawingLasso && E.Hotkey == "escape"
                obj.cancelDrawing();
                E.stop();
            end
        end

        function onHostLeave(obj, ~)
        %ONHOSTLEAVE Remove closure hover feedback outside the axes.
            obj.CanClose = false;
        end

        function pointer = getPreferredPointer(obj)
        %GETPREFERREDPOINTER Indicate the start marker when it can close.
            pointer = '';
            if obj.CanClose
                pointer = 'circle';
            elseif obj.Enabled
                pointer = 'crosshair';
            end
        end
    end

    methods (Access=private)
        function startDrawing(obj, xy)
        %STARTDRAWING Make the open preview and a screen-space close target.
            obj.Vertices = xy;
            obj.setMode('DrawingLasso', true);
            ax = obj.Host.getAxes();
            color = [0.2 0.55 1];
            obj.Preview = line(ax,xy(1),xy(2),Color=color,LineWidth=1, ...
                HitTest="off",PickableParts="none",Tag="LassoSelectPreview");
            obj.StartMarker = line(ax,xy(1),xy(2),LineStyle="none", ...
                Marker="o",MarkerSize=6,MarkerEdgeColor=color,MarkerFaceColor="white", ...
                HitTest="on",PickableParts="all",Tag="LassoSelectStart");
        end

        function appendVertex(obj, xy)
        %APPENDVERTEX Record a distinct position in the active stroke.
            if ~isequal(xy,obj.Vertices(end,:))
                obj.Vertices(end+1,:) = xy;
            end
        end

        function updatePreview(obj, xy)
        %UPDATEPREVIEW Display the stroke and the current cursor edge.
            if obj.CanClose, xy = obj.Vertices(1,:); end
            vertices = [obj.Vertices; xy];
            set(obj.Preview,XData=vertices(:,1),YData=vertices(:,2));
        end

        function tf = isCloseTarget(obj, target)
        %ISCLOSETARGET Require a start-marker hit and a noncollinear loop.
            tf = false;
            if ~isequal(target,obj.StartMarker) || size(obj.Vertices,1) < 3
                return
            end
            offsets = obj.Vertices(2:end,:) - obj.Vertices(1,:);
            first = offsets(1,:);
            tf = any(first(1)*offsets(:,2) ~= first(2)*offsets(:,1));
        end

        function finishDrawing(obj)
        %FINISHDRAWING Clear transient state before publishing the selection.
            vertices = obj.Vertices;
            obj.cancelDrawing();
            obj.Host.Overlays.selectInsidePolygon(vertices, ...
                Mode=obj.SelectionMode, Type=obj.TargetTypes);
        end

        function cancelDrawing(obj)
        %CANCELDRAWING Delete transient graphics and reset the current gesture.
            if obj.isMode('DrawingLasso'), obj.setMode('DrawingLasso', false); end
            if isgraphics(obj.Preview), delete(obj.Preview); end
            if isgraphics(obj.StartMarker), delete(obj.StartMarker); end
            obj.Preview = [];
            obj.StartMarker = [];
            obj.Vertices = zeros(0,2);
            obj.PointerDown = false;
            obj.CanClose = false;
        end
    end

    methods (Access=protected)
        function xy = getCursorPosition(obj)
        %GETCURSORPOSITION Read the current pointer position in image units.
            xy = obj.Host.cursorPosition;
        end

        function teardown(obj)
        %TEARDOWN Remove any preview during tool destruction.
            obj.cancelDrawing();
        end
    end
end
