classdef RectangleSelect < matlabx.ui.axes.ImageAxesTool
%RECTANGLESELECT Select overlays by dragging a temporary rectangle.
%
%   RectangleSelect is a transient selection tool. It does not create
%   persistent overlays; it previews a desktop-style marquee rectangle while
%   dragging, then asks ImageAxesOverlayManager which overlays fall inside.
%
%   Selection policy:
%       click-drag          replace selection for TargetTypes
%       shift-drag          toggle enclosed overlays in the selection
%       alt-drag            remove enclosed overlays from selection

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
        TargetTypes (1,:) string = "all"
        MinimumDragDistance (1,1) double {mustBeNonnegative} = 2

        RectangleFaceColor = [0.2 0.55 1]
        RectangleFaceAlpha (1,1) double {mustBeGreaterThanOrEqual(RectangleFaceAlpha,0), mustBeLessThanOrEqual(RectangleFaceAlpha,1)} = 0.12
        RectangleEdgeColor = [0.2 0.55 1]
        RectangleLineWidth (1,1) double {mustBePositive} = 1
        RectangleLineStyle (1,:) char = '-'
    end

    properties (Access=private)
        StartPoint (1,2) double = [NaN NaN]
        CurrentPoint (1,2) double = [NaN NaN]
        SelectionMode (1,1) string = "replace"
    end

    properties (Access=private, Transient, NonCopyable)
        SelectionPatch matlab.graphics.primitive.Patch = matlab.graphics.primitive.Patch.empty()
    end

    methods
        function obj = RectangleSelect(host)
        %RECTANGLESELECT Create the rectangle-selection tool.
            obj@matlabx.ui.axes.ImageAxesTool(host, "RectangleSelect", ...
                'Tooltip', 'Rectangle selection', ...
                'Icon', matlabx.internal.Paths.icons('SelectionWhiteFGTransparentBG.svg'), ...
                'LightThemeIcon', matlabx.internal.Paths.icons('SelectionBlackFGTransparentBG.svg'), ...
                'DarkThemeIcon', matlabx.internal.Paths.icons('SelectionWhiteFGTransparentBG.svg'), ...
                'Priority', 2, ...
                'IsExclusive', true, ...
                'InterceptsDown', true, ...
                'InterceptsMove', true, ...
                'InterceptsUp', true);
        end

        function onInstall(obj)
        %ONINSTALL Register tool-owned drawing mode.
            obj.addMode('DrawingSelectionRectangle');
        end

        function onUninstall(obj)
        %ONUNINSTALL Remove mode and transient graphics.
            obj.removeMode('DrawingSelectionRectangle');
            obj.deleteSelectionPatch();
        end

        function contributeContextMenu(obj, menu)
        %CONTRIBUTECONTEXTMENU Add RectangleSelect help to the context menu.
            menu.addSubmenu( ...
                "RectangleSelect", ...
                "Rectangle Select", ...
                "Owner", obj);

            menu.addItem( ...
                "RectangleSelect.Help", ...
                "Help...", ...
                @(~,~) obj.Host.openToolHelpWindow(obj), ...
                "Parent", "RectangleSelect", ...
                "Owner", obj);
        end
    end

    %% Help
    methods
        function summary = getHelpSummary(~)
        %GETHELPSUMMARY Return a one-line RectangleSelect description.
            summary = "Select overlays by dragging a temporary rectangle.";
        end

        function usage = getUsageHelp(~)
        %GETUSAGEHELP Return short RectangleSelect usage notes.
            usage = [ ...
                "Enable Rectangle Select and drag from the image background over overlays."; ...
                "The rectangle is temporary and disappears on mouse release."; ...
                "Clicks that begin on an overlay remain available to its installed overlay tool."; ...
                "Overlays decide their own selection point, such as point position, box center, or line midpoint."];
        end

        function B = getBindingHelp(obj)
        %GETBINDINGHELP Return RectangleSelect click binding descriptions.
            B = struct( ...
                "ToggleTool", obj.ToggleHotkey, ...
                "ClearFocus", "click image background to clear selection and active overlay", ...
                "ReplaceSelection", "click-drag", ...
                "ToggleSelection", "shift+extendclick-drag", ...
                "RemoveFromSelection", "alt+click-drag");
        end

        function notes = getNotesHelp(~)
        %GETNOTESHELP Return additional RectangleSelect behavior notes.
            notes = [ ...
                "TargetTypes can be ""all"" or a string array such as [""Point"",""Box""]."; ...
                "A plain background click below MinimumDragDistance clears the targeted selection and active overlay."; ...
                "A marquee drag changes selection without clearing the active overlay."; ...
                "Modified clicks below MinimumDragDistance do not change selection."];
        end
    end

    %% Active event hooks
    methods
        function onDown(obj, E)
        %ONDOWN Start a marquee rectangle from a supported mouse gesture.
            switch E.MouseChord
                case "click"
                    obj.SelectionMode = "replace";
                case "shift+extendclick"
                    obj.SelectionMode = "toggle";
                case "alt+click"
                    obj.SelectionMode = "remove";
                otherwise
                    return
            end

            xy = obj.Host.cursorPosition;
            if isempty(xy)
                return
            end

            obj.StartPoint = xy;
            obj.CurrentPoint = xy;
            obj.setMode('DrawingSelectionRectangle', true);
            obj.createSelectionPatch();
            obj.updateSelectionPatch();
            E.stop();
        end

        function onMove(obj, E)
        %ONMOVE Update the temporary rectangle while dragging.
            if ~obj.Mode.DrawingSelectionRectangle
                return
            end

            xy = obj.Host.cursorPosition;
            if isempty(xy)
                return
            end

            obj.CurrentPoint = xy;
            obj.updateSelectionPatch();
            E.stop();
        end

        function onUp(obj, E)
        %ONUP Apply rectangle selection and remove the preview rectangle.
            if ~obj.Mode.DrawingSelectionRectangle
                return
            end

            xy = obj.Host.cursorPosition;
            if ~isempty(xy)
                obj.CurrentPoint = xy;
            end

            if obj.dragDistance() >= obj.MinimumDragDistance
                obj.applySelectionRectangle();
            elseif obj.SelectionMode == "replace"
                obj.Host.Overlays.clearSelection(Type=obj.TargetTypes);
                obj.Host.Overlays.clearActive();
            end

            obj.setMode('DrawingSelectionRectangle', false);
            obj.deleteSelectionPatch();
            E.stop();
        end
    end

    %% Host update helpers
    methods
        function pointer = getPreferredPointer(obj)
        %GETPREFERREDPOINTER Return pointer requested by current selection state.
            if obj.Mode.DrawingSelectionRectangle
                pointer = 'crosshair';
            elseif obj.Enabled
                pointer = 'crosshair';
            else
                pointer = '';
            end
        end
    end

    %% Private helpers
    methods (Access=private)
        function createSelectionPatch(obj)
        %CREATESELECTIONPATCH Create the transient marquee rectangle.
            if ~isempty(obj.SelectionPatch) && isgraphics(obj.SelectionPatch)
                return
            end

            obj.SelectionPatch = patch(obj.Host.getAxes(), ...
                "XData", [NaN NaN NaN NaN], ...
                "YData", [NaN NaN NaN NaN], ...
                "FaceColor", obj.RectangleFaceColor, ...
                "FaceAlpha", obj.RectangleFaceAlpha, ...
                "EdgeColor", obj.RectangleEdgeColor, ...
                "LineWidth", obj.RectangleLineWidth, ...
                "LineStyle", obj.RectangleLineStyle, ...
                "HitTest", "off", ...
                "PickableParts", "none", ...
                "Tag", "RectangleSelectPreview");
        end

        function updateSelectionPatch(obj)
        %UPDATESELECTIONPATCH Update preview rectangle coordinates.
            if isempty(obj.SelectionPatch) || ~isgraphics(obj.SelectionPatch)
                return
            end

            rect = obj.currentRectangle();
            x = [rect(1), rect(2), rect(2), rect(1)];
            y = [rect(3), rect(3), rect(4), rect(4)];

            set(obj.SelectionPatch, ...
                "XData", x, ...
                "YData", y, ...
                "FaceColor", obj.RectangleFaceColor, ...
                "FaceAlpha", obj.RectangleFaceAlpha, ...
                "EdgeColor", obj.RectangleEdgeColor, ...
                "LineWidth", obj.RectangleLineWidth, ...
                "LineStyle", obj.RectangleLineStyle);
        end

        function deleteSelectionPatch(obj)
        %DELETESELECTIONPATCH Delete the transient marquee rectangle.
            if ~isempty(obj.SelectionPatch) && isgraphics(obj.SelectionPatch)
                delete(obj.SelectionPatch);
            end
            obj.SelectionPatch = matlab.graphics.primitive.Patch.empty();
        end

        function applySelectionRectangle(obj)
        %APPLYSELECTIONRECTANGLE Mutate overlay selection from the current rect.
            rect = obj.currentRectangle();
            obj.Host.Overlays.selectInsideRectangle(rect, ...
                Mode=obj.SelectionMode, Type=obj.TargetTypes);
        end

        function rect = currentRectangle(obj)
        %CURRENTRECTANGLE Return [xmin xmax ymin ymax] for current drag.
            x = sort([obj.StartPoint(1), obj.CurrentPoint(1)]);
            y = sort([obj.StartPoint(2), obj.CurrentPoint(2)]);
            rect = [x, y];
        end

        function d = dragDistance(obj)
        %DRAGDISTANCE Return Euclidean drag distance in image pixels.
            delta = obj.CurrentPoint - obj.StartPoint;
            d = hypot(delta(1), delta(2));
        end
    end

    %% Teardown
    methods (Access=protected)
        function teardown(obj)
        %TEARDOWN Delete transient rectangle graphics during tool destruction.
            obj.deleteSelectionPatch();
        end
    end
end
