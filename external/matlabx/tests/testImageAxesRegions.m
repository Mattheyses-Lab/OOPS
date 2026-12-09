function tests = testImageAxesRegions
%TESTIMAGEAXESREGIONS Mask display and polygon interaction regression checks.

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

    tests = functiontests(localfunctions);
end

function setup(testCase)
    fig = uifigure('Visible','off');
    testCase.TestData.Figure = fig;
    testCase.TestData.Axes = matlabx.ui.axes.ImageAxes(fig, ...
        'CData', reshape(1:120,10,12), 'Tools', {'Polygon','RectangleSelect'});
end

function teardown(testCase)
    delete(testCase.TestData.Figure);
end

function testToolbarPresentation(testCase)
    ax = testCase.TestData.Axes;
    nativeAxes = ax.getAxes();
    verifyEqual(testCase,string(nativeAxes.ToolbarLocation),"inside");
    verifyEqual(testCase,string(ax.ToolbarExpanded),"on");
    ax.ToolbarExpanded = "off";
    verifyEqual(testCase,string(nativeAxes.Toolbar.Expanded),"off");
end

function testMaskDisplay(testCase)
    ax = testCase.TestData.Axes;
    h = findobj(ax.getAxes(), 'Type','image');
    original = h.CData;
    mask = false(10,12);
    mask(3:6,4:8) = true;
    ax.Mask = mask;
    verifyEqual(testCase, h.AlphaData, 1);
    ax.MaskEnabled = 'on';
    verifyEqual(testCase, h.AlphaData, double(mask));
    verifyEqual(testCase, h.CData, original);
    ax.toggleMask();
    verifyEqual(testCase, h.AlphaData, 1);
    verifyEqual(testCase, ax.Mask, mask);
    ax.toggleMask();
    ax.Mask = [];
    verifyEqual(testCase, h.AlphaData, 1);
end

function testCanonicalGrayComponentColor(testCase)
    aliases = ["gray","grey","grays","greys","grayscale","greyscale","white"];
    for alias = aliases
        [name, rgb] = matlabx.image.normalizeComponentColor(alias);
        verifyEqual(testCase, name, "gray");
        verifyEqual(testCase, rgb, [1 1 1]);
    end

    imageData = matlabx.image.Image5D.fromComponents( ...
        {zeros(10,12), ones(10,12)}, Colors=["grey","red"]);
    verifyEqual(testCase, imageData.getComponentColor(1), "gray");
    verifyEqual(testCase, imageData.getComponentColor(2), "red");

    ax = testCase.TestData.Axes;
    ax.ImageData = imageData;
    verifyEqual(testCase, ax.ComponentColors, {'gray','red'});
    ax.C = 1;
    verifyEqual(testCase, ax.Colormap(end,:), [1 1 1]);

    ax.ComponentColors = {'greyscale','blue'};
    verifyEqual(testCase, ax.ComponentColors, {'gray','blue'});
    verifyEqual(testCase, ax.Colormap(end,:), [1 1 1]);
    verifyTrue(testCase, ismember('gray', matlabx.ui.axes.ImageAxes.getColorNames()));
end

function testMaskValidationAndReplacement(testCase)
    ax = testCase.TestData.Axes;
    verifyError(testCase, @() set(ax,'Mask',ones(10,12)), ...
        'matlabx:ui:axes:ImageAxes:InvalidMask');
    verifyError(testCase, @() set(ax,'Mask',true(12,10)), ...
        'matlabx:ui:axes:ImageAxes:InvalidMask');
    ax.Mask = true(10,12);
    ax.MaskEnabled = 'on';
    ax.CData = zeros(10,12,3,'uint8');
    verifyEmpty(testCase, ax.Mask);
    ax.Mask = false(10,12);
    h = findobj(ax.getAxes(), 'Type','image');
    verifyEqual(testCase, h.AlphaData, zeros(10,12));
    ax.ImageData = matlabx.image.Image5D.fromComponents(zeros(5,6));
    verifyEmpty(testCase, ax.Mask);
    verifyEqual(testCase, h.AlphaData, 1);
end

function testMaskAcrossViews(testCase)
    ax = testCase.TestData.Axes;
    ax.ImageData = matlabx.image.Image5D.fromComponents({rand(10,12,1,2), rand(10,12,1,2)});
    ax.Mask = false(10,12);
    ax.Mask(2:5,3:7) = true;
    ax.MaskEnabled = 'on';
    h = findobj(ax.getAxes(),'Type','image');
    ax.C = 2;
    ax.Z = 2;
    verifyEqual(testCase, h.AlphaData, double(ax.Mask));
    ax.ShowComposite = 'on';
    verifyEqual(testCase, size(h.CData), [10 12 3]);
    verifyEqual(testCase, h.AlphaData, double(ax.Mask));
end

function testPolygonGeometry(testCase)
    ax = testCase.TestData.Axes;
    vertices = [0 0; 4 0; 2 2; 0 2];
    p = ax.Overlays.add('Polygon','Vertices',vertices,'ID','region');
    patch = findobj(ax.getAxes(), 'Tag','OverlayPolygon');
    verifyEqual(testCase,numel(patch),1);
    verifyEqual(testCase,patch.Type,'patch');
    verifyEqual(testCase,patch.Vertices,vertices);
    verifyEqual(testCase,patch.Faces,1:4);
    verifyEqual(testCase,p.Center,[14/9 8/9],'AbsTol',1e-12);
    verifyEqual(testCase,ax.Overlays.idsInsideRectangle([1 2 0 1]),"region");
    % Closure, duplicate vertices, and winding are app-owned and preserved.
    closed = [vertices; vertices(1,:)];
    verifyWarningFree(testCase,@() set(p,'Vertices',closed));
    verifyEqual(testCase,p.Vertices,closed);
    verifyEqual(testCase,p.Center,[14/9 8/9],'AbsTol',1e-12);
    p.Vertices = flipud(closed) + 1e6;
    verifyEqual(testCase,p.Center,[14/9 8/9]+1e6,'AbsTol',1e-9);
    p.Vertices = [1 1; 2 2; 3 3];
    verifyEqual(testCase,p.Center,[2 2]);
    % Self-touching contours must not trigger normalization warnings.
    raw = [0 0; 4 0; 2 2; 4 4; 0 4; 2 2; 0 0];
    verifyWarningFree(testCase,@() set(p,'Vertices',raw));
    verifyEqual(testCase,patch.Vertices,raw);
    p.Selected = true;
    verifyEqual(testCase,patch.LineWidth,p.SelectionLineWidth);
    p.Visible = 'off';
    verifyEqual(testCase,string(patch.Visible),"off");
    p.Vertices = zeros(0,2);
    verifyEmpty(testCase,patch.Faces);
    verifyTrue(testCase,all(isnan(p.Center)));
end

function testPolygonAppearanceAndHandleMarker(testCase)
    ax = testCase.TestData.Axes;
    vertices = [1 1; 5 1; 5 3; 1 3];
    p = ax.Overlays.add('Polygon', ...
        'Vertices', vertices, ...
        'HoverEdgeColor', [0 1 0], ...
        'HoverFaceColor', [0 0.5 0], ...
        'SelectionEdgeColor', [1 1 0], ...
        'SelectionFaceColor', [0.5 0.5 0], ...
        'ActiveEdgeColor', [1 0 0], ...
        'ActiveFaceColor', [0.5 0 0]);

    patch = findobj(ax.getAxes(), 'Tag', 'OverlayPolygon');
    marker = findobj(ax.getAxes(), 'Tag', 'OverlayPolygonHandle');
    verifyEqual(testCase, marker.Marker, 'square');
    verifyEqual(testCase, string(marker.HitTest), "on");
    verifyEqual(testCase, string(marker.PickableParts), "visible");
    verifyEmpty(testCase, ax.Overlays.overlayForTarget(marker));
    verifyEqual(testCase, [marker.XData(:) marker.YData(:)], vertices);
    verifyEqual(testCase, string(marker.Visible), "off");
    verifyEqual(testCase, patch.FaceAlpha, p.FaceAlpha);

    p.Selected = true;
    verifyEqual(testCase, patch.EdgeColor, p.SelectionEdgeColor);
    verifyEqual(testCase, patch.FaceColor, p.SelectionFaceColor);
    verifyEqual(testCase, patch.FaceAlpha, p.SelectionFaceAlpha);
    verifyEqual(testCase, patch.LineWidth, p.SelectionLineWidth);

    p.Active = true;
    verifyEqual(testCase, patch.EdgeColor, p.ActiveEdgeColor);
    verifyEqual(testCase, patch.FaceColor, p.ActiveFaceColor);
    verifyEqual(testCase, patch.FaceAlpha, p.SelectionFaceAlpha);
    verifyEqual(testCase, patch.LineWidth, p.ActiveLineWidth);
    verifyEqual(testCase, string(marker.Visible), "on");
    verifyEqual(testCase, ax.Overlays.overlayForTarget(marker), p);
    verifyEqual(testCase, marker.MarkerSize, p.HandleMarkerSize);

    p.Hovered = true;
    verifyEqual(testCase, patch.EdgeColor, p.HoverEdgeColor);
    verifyEqual(testCase, patch.FaceColor, p.HoverFaceColor);
    verifyEqual(testCase, patch.FaceAlpha, p.HoverFaceAlpha);
    verifyEqual(testCase, patch.LineWidth, p.HoverLineWidth);
    verifyEqual(testCase, marker.MarkerSize, p.HoverHandleMarkerSize);

    p.Vertices = vertices + 10;
    verifyEqual(testCase, [marker.XData(:) marker.YData(:)], vertices + 10);
    p.Visible = 'off';
    verifyEqual(testCase, string(patch.Visible), "off");
    verifyEqual(testCase, string(marker.Visible), "off");
end

function testRectangleCenterMarkerAndAppearance(testCase)
    ax = testCase.TestData.Axes;
    r = ax.Overlays.add('Rectangle', 'Position', [2 3 6 4], ...
        'SelectionFaceColor', [0.5 0.5 0], ...
        'SelectionFaceAlpha', 0.25);
    patch = findobj(ax.getAxes(), 'Tag', 'OverlayRectangle');
    handles = findobj(ax.getAxes(), 'Tag', 'OverlayRectangleHandles');
    center = findobj(ax.getAxes(), 'Tag', 'OverlayRectangleCenterHandle');

    verifyEqual(testCase, [center.XData center.YData], r.Center);
    verifyEqual(testCase, string(handles.Visible), "off");
    verifyEqual(testCase, string(center.Visible), "off");

    r.Hovered = true;
    verifyEqual(testCase, string(handles.Visible), "on");
    verifyEqual(testCase, string(center.Visible), "on");
    verifyEqual(testCase, center.MarkerSize, r.HoverHandleMarkerSize);

    r.Hovered = false;
    r.Selected = true;
    verifyEqual(testCase, string(handles.Visible), "off");
    verifyEqual(testCase, patch.FaceColor, r.SelectionFaceColor);
    verifyEqual(testCase, patch.FaceAlpha, r.SelectionFaceAlpha);

    r.Active = true;
    verifyEqual(testCase, string(handles.Visible), "on");
    verifyEqual(testCase, string(center.Visible), "on");
    verifyEqual(testCase, center.Marker, 'square');
end

function testUnifiedLineAndPointMarkers(testCase)
    ax = testCase.TestData.Axes;
    lineOverlay = ax.Overlays.add('Line', 'ID', 'line-style-test', ...
        'Endpoints', [1 1; 5 5]);
    lineGraphic = findobj(ax.getAxes(), 'Tag', 'OverlayLine');
    lineHandles = findobj(ax.getAxes(), 'Tag', 'OverlayLineHandles');

    verifyEqual(testCase, lineOverlay.LineWidth, 1);
    verifyEqual(testCase, lineOverlay.HoverLineWidth, 1);
    verifyEqual(testCase, lineOverlay.SelectionLineWidth, 1);
    verifyEqual(testCase, lineOverlay.ActiveLineWidth, 1);
    verifyEqual(testCase, string(lineHandles.Visible), "off");
    lineOverlay.Hovered = true;
    verifyEqual(testCase, string(lineHandles.Visible), "on");
    verifyEqual(testCase, lineHandles.MarkerSize, lineOverlay.HoverHandleMarkerSize);
    lineOverlay.Hovered = false;
    lineOverlay.Selected = true;
    verifyEqual(testCase, lineGraphic.Color(1:3), [1 1 0]);
    verifyEqual(testCase, string(lineHandles.Visible), "off");
    lineOverlay.Active = true;
    verifyEqual(testCase, string(lineHandles.Visible), "on");

    pointOverlay = ax.Overlays.add('Point', 'ID', 'point-style-test', ...
        'Position', [3 4]);
    pointMarker = findobj(ax.getAxes(), 'Tag', 'OverlayPointHandleMarker');
    verifyEqual(testCase, string(pointMarker.Visible), "off");
    pointOverlay.Hovered = true;
    verifyEqual(testCase, string(pointMarker.Visible), "on");
    verifyEqual(testCase, pointMarker.MarkerSize, pointOverlay.HoverHandleMarkerSize);
    pointOverlay.Hovered = false;
    pointOverlay.Active = true;
    verifyEqual(testCase, string(pointMarker.Visible), "on");
    verifyEqual(testCase, pointMarker.MarkerSize, pointOverlay.HandleMarkerSize);
end

function testOverlayStateColorsFallBackToBase(testCase)
    ax = testCase.TestData.Axes;

    polygon = ax.Overlays.add('Polygon', 'ID', 'polygon-color-fallback', ...
        'Vertices', [1 1; 4 1; 4 4; 1 4], ...
        'EdgeColor', [0.2 0.4 0.6], 'FaceColor', [0.1 0.3 0.5]);
    polygonPatch = findobj(ax.getAxes(), 'Tag', 'OverlayPolygon');
    polygon.ActiveEdgeColor = [];
    polygon.ActiveFaceColor = [];
    polygon.Active = true;
    verifyEqual(testCase, polygonPatch.EdgeColor, polygon.EdgeColor);
    verifyEqual(testCase, polygonPatch.FaceColor, polygon.FaceColor);

    selectionEdgeColor = [0.9 0.7 0.1];
    selectionFaceColor = [0.8 0.6 0.2];
    polygon.SelectionEdgeColor = selectionEdgeColor;
    polygon.SelectionFaceColor = selectionFaceColor;
    polygon.Selected = true;
    verifyEqual(testCase, polygonPatch.EdgeColor, selectionEdgeColor);
    verifyEqual(testCase, polygonPatch.FaceColor, selectionFaceColor);

    polygon.HoverEdgeColor = [];
    polygon.HoverFaceColor = [];
    polygon.Hovered = true;
    verifyEqual(testCase, polygonPatch.EdgeColor, selectionEdgeColor);
    verifyEqual(testCase, polygonPatch.FaceColor, selectionFaceColor);

    hoverEdgeColor = [0.2 0.9 0.4];
    hoverFaceColor = [0.3 0.8 0.5];
    polygon.HoverEdgeColor = hoverEdgeColor;
    polygon.HoverFaceColor = hoverFaceColor;
    verifyEqual(testCase, polygonPatch.EdgeColor, hoverEdgeColor);
    verifyEqual(testCase, polygonPatch.FaceColor, hoverFaceColor);

    rectangle = ax.Overlays.add('Rectangle', 'ID', 'rectangle-color-fallback', ...
        'Position', [5 5 3 2], ...
        'EdgeColor', [0.6 0.4 0.2], 'FaceColor', [0.5 0.3 0.1]);
    rectanglePatch = findobj(ax.getAxes(), 'Tag', 'OverlayRectangle');
    rectangle.HoverEdgeColor = [];
    rectangle.HoverFaceColor = [];
    rectangle.SelectionEdgeColor = [0.9 0.8 0.1];
    rectangle.SelectionFaceColor = [0.8 0.7 0.2];
    rectangle.Selected = true;
    rectangle.Hovered = true;
    verifyEqual(testCase, rectanglePatch.EdgeColor, rectangle.SelectionEdgeColor);
    verifyEqual(testCase, rectanglePatch.FaceColor, rectangle.SelectionFaceColor);

    lineOverlay = ax.Overlays.add('Line', 'ID', 'line-color-fallback', ...
        'Endpoints', [1 8; 5 8], 'LineColor', [0.3 0.5 0.7]);
    lineGraphic = findobj(ax.getAxes(), 'Tag', 'OverlayLine');
    lineOverlay.HoverLineColor = [];
    lineOverlay.ActiveLineColor = [];
    lineOverlay.SelectionLineColor = [0.9 0.8 0.2];
    lineOverlay.Selected = true;
    lineOverlay.Active = true;
    lineOverlay.Hovered = true;
    verifyEqual(testCase, lineGraphic.Color(1:3), lineOverlay.SelectionLineColor);

    point = ax.Overlays.add('Point', 'ID', 'point-color-fallback', ...
        'Position', [8 8], ...
        'MarkerEdgeColor', [0.7 0.5 0.3], ...
        'MarkerFaceColor', [0.2 0.3 0.4]);
    pointGraphic = findobj(ax.getAxes(), 'Tag', 'OverlayPoint');
    point.HoverMarkerEdgeColor = [];
    point.HoverMarkerFaceColor = [];
    point.SelectionMarkerEdgeColor = [0.8 0.7 0.1];
    point.SelectionMarkerFaceColor = [0.7 0.6 0.2];
    point.Selected = true;
    point.Hovered = true;
    verifyEqual(testCase, pointGraphic.MarkerEdgeColor, point.SelectionMarkerEdgeColor);
    verifyEqual(testCase, pointGraphic.MarkerFaceColor, point.SelectionMarkerFaceColor);
end

function testPointAcceptsNoneMarkerColors(testCase)
    ax = testCase.TestData.Axes;
    ax.loadTool('Point');
    ax.installTool('Point');
    pointTool = ax.Tools.Point;
    pointTool.Marker = 'o';
    pointTool.MarkerEdgeColor = 'none';
    pointTool.addPoint('unfilled-point', [5 5]);
    point = ax.Overlays.get('unfilled-point');
    pointGraphic = findobj(ax.getAxes(), 'Tag', 'OverlayPoint');

    verifyEqual(testCase, string(point.MarkerEdgeColor), "none");
    verifyEqual(testCase, string(point.MarkerFaceColor), "none");
    verifyEqual(testCase, string(pointGraphic.MarkerEdgeColor), "none");
    verifyEqual(testCase, string(pointGraphic.MarkerFaceColor), "none");
end

function testPolygonSelectionAndDeletion(testCase)
    ax = testCase.TestData.Axes;
    tool = ax.Tools.Polygon;
    tool.addPolygon('a',[1 1; 3 1; 3 3; 1 3]);
    tool.addPolygon('b',[6 6; 8 6; 8 8; 6 8]);
    box = ax.Overlays.add('Box','ID','box','Center',[5 5]);
    ax.Overlays.select(box.ID);
    tool.PolygonDeletedFcn = @(~,data) setappdata(ax,'DeletedPolygon',data.ID);
    tool.PolygonSelectionChangedFcn = @(~,data) setappdata(ax,'PolygonSelection',data.IDs);
    tool.selectAllPolygons();
    verifyEqual(testCase, sort(tool.getSelectedPolygonIDs()), ["a" "b"]);
    verifyEqual(testCase, sort(getappdata(ax,'PolygonSelection')), ["a" "b"]);
    tool.clearPolygonSelection();
    verifyEqual(testCase, ax.Overlays.getSelectedIDs(), "box");
    tool.setActivePolygonID('a');
    tool.deleteActivePolygon();
    verifyEqual(testCase, getappdata(ax,'DeletedPolygon'), "a");
    verifyFalse(testCase, ax.Overlays.has('a'));
    verifyEqual(testCase, ax.Overlays.getActiveID(), "");
    tool.selectAllPolygons();
    tool.deleteSelectedPolygons();
    verifyEmpty(testCase, ax.Overlays.ids(Type="Polygon"));
    verifyTrue(testCase, ax.Overlays.has('box'));
end

function testPolygonClickAndMarqueeRouting(testCase)
    ax = testCase.TestData.Axes;
    ax.Overlays.add('Polygon','ID','a','Vertices',[1 1; 3 1; 3 3; 1 3]);
    target = findobj(ax.getAxes(),'Tag','OverlayPolygon');
    E = matlabx.ui.interaction.HubEvent(testCase.TestData.Figure,target,'Down',[]);
    ax.routeEventToTools(E);
    verifyEqual(testCase, ax.Overlays.getActiveID(), "a");
    verifyTrue(testCase, E.StopPropagation);
    ax.Overlays.clearActive();
    ax.Tools.RectangleSelect.enable();
    E = matlabx.ui.interaction.HubEvent(testCase.TestData.Figure,target,'Down',[]);
    ax.routeEventToTools(E);
    verifyTrue(testCase, E.StopPropagation);
    verifyEqual(testCase, ax.Overlays.getActiveID(), "a");

    E = matlabx.ui.interaction.HubEvent(testCase.TestData.Figure,target,'Down',[]);
    ax.routeEventToTools(E);
    verifyTrue(testCase, E.StopPropagation);
    verifyEqual(testCase, ax.Overlays.getActiveID(), "");

    E = matlabx.ui.interaction.HubEvent(testCase.TestData.Figure,target,'Down',[]);
    ax.routeEventToTools(E);
    verifyEqual(testCase, ax.Overlays.getActiveID(), "a");

    moveEvent = matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,target,'Move',[]);
    ax.Tools.Polygon.onPassiveMove(moveEvent);
    verifyEqual(testCase, ax.Overlays.getHoverID(Type="Polygon"), "a");

    backgroundEvent = matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,ax.getAxes(),'Down',[]);
    ax.Tools.Polygon.onPassiveDown(backgroundEvent);
    verifyEqual(testCase, ax.Overlays.getActiveID(), "a");
    verifyFalse(testCase, backgroundEvent.StopPropagation);

    ax.Tools.Polygon.PolygonSelectionChangedFcn = ...
        @(~,data) setappdata(ax,'MarqueeSelection',data.IDs);
    % Exercise the manager query and selection used by RectangleSelect.
    ids = ax.Overlays.idsInsideRectangle([1 4 1 4], Type="Polygon");
    ax.Overlays.setSelected(ids, Type="Polygon");
    verifyEqual(testCase, ax.Tools.Polygon.getSelectedPolygonIDs(), "a");
    verifyEqual(testCase, getappdata(ax,'MarqueeSelection'), "a");
end

function testPassiveBackgroundClickClearsActiveDrawableOverlay(testCase)
    ax = testCase.TestData.Axes;
    ax.loadTools({'Line','Point','Rectangle','Box'});
    ax.installTools({'Line','Point','Rectangle','Box'});
    tools = ax.Tools;
    background = ax.getAxes();

    tools.Line.addLine('line-background-clear', [1 1; 3 3]);
    tools.Line.setActiveLineID('line-background-clear');
    tools.Line.onPassiveDown(matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,background,'Down',[]));
    verifyEqual(testCase, ax.Overlays.getActiveID(), "");

    tools.Point.addPoint('point-background-clear', [4 4]);
    tools.Point.setActivePointID('point-background-clear');
    pointTarget = findobj(ax.getAxes(),'Tag','OverlayPoint');
    tools.Point.onPassiveDown(matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,pointTarget,'Down',[]));
    verifyEqual(testCase, ax.Overlays.getActiveID(), "");
    tools.Point.setActivePointID('point-background-clear');
    tools.Point.onPassiveDown(matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,background,'Down',[]));
    verifyEqual(testCase, ax.Overlays.getActiveID(), "");

    tools.Point.enable();
    tools.Point.onPassiveDown(matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,pointTarget,'Down',[]));
    tools.Point.onPassiveUp(matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,pointTarget,'Up',[]));
    verifyEqual(testCase, ax.Overlays.getActiveID(), "point-background-clear");
    tools.Point.onPassiveDown(matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,pointTarget,'Down',[]));
    tools.Point.onPassiveUp(matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,pointTarget,'Up',[]));
    verifyEqual(testCase, ax.Overlays.getActiveID(), "");
    tools.Point.disable();

    tools.Rectangle.addRectangle('rectangle-background-clear', [5 5 2 2]);
    tools.Rectangle.setActiveRectangleID('rectangle-background-clear');
    tools.Rectangle.onPassiveDown(matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,background,'Down',[]));
    verifyEqual(testCase, ax.Overlays.getActiveID(), "");

    tools.Box.addBox('box-background-clear', [8 8], 2);
    tools.Box.setActiveBoxID('box-background-clear');
    tools.Box.onPassiveDown(matlabx.ui.interaction.HubEvent( ...
        testCase.TestData.Figure,background,'Down',[]));
    verifyEqual(testCase, ax.Overlays.getActiveID(), "");
end

function testToolRemovalPreservesPolygons(testCase)
    ax = testCase.TestData.Axes;
    p = ax.Overlays.add('Polygon','ID','a','Vertices',[1 1; 3 1; 3 3; 1 3]);
    ax.Tools = {'RectangleSelect'};
    verifyTrue(testCase, isvalid(p));
    verifyTrue(testCase, ax.Overlays.has('a'));
end

function testDisplayToggleTools(testCase)
    ax = testCase.TestData.Axes;
    ax.loadTools({'Mask','Overlays'});
    ax.installTool('Mask');
    ax.installTool('Overlays');
    verifyFalse(testCase, ax.Tools.Mask.Enabled);
    verifyTrue(testCase, ax.Tools.Overlays.Enabled);
    ax.Tools.Mask.enable(); % No mask is a valid, harmless state.
    verifyEqual(testCase, string(ax.MaskEnabled), "on");
    h = findobj(ax.getAxes(),'Type','image');
    verifyEqual(testCase, h.AlphaData, 1);
    ax.MaskEnabled = 'off';
    verifyFalse(testCase, ax.Tools.Mask.Enabled);
    ax.toggleMask();
    verifyTrue(testCase, ax.Tools.Mask.Enabled);
    ax.Tools.Mask.disable();
    verifyEqual(testCase, string(ax.MaskEnabled), "off");
    ax.Tools.Overlays.disable();
    verifyEqual(testCase, string(ax.OverlaysVisible), "off");
    ax.toggleOverlays();
    verifyTrue(testCase, ax.Tools.Overlays.Enabled);
    ax.OverlaysVisible = 'off';
    verifyFalse(testCase, ax.Tools.Overlays.Enabled);
    ax.Tools.Overlays.enable();
    verifyEqual(testCase, string(ax.OverlaysVisible), "on");
end

function testGlobalOverlayVisibility(testCase)
    ax = testCase.TestData.Axes;
    p = ax.Overlays.add('Polygon','ID','p','Vertices',[1 1; 3 1; 3 3; 1 3]);
    hidden = ax.Overlays.add('Box','ID','hidden','Center',[5 5]);
    hidden.Visible = 'off';
    otherView = ax.Overlays.add('Point','ID','other','Position',[5 5],'Z',2);
    ax.Overlays.setActive('p');
    ax.Overlays.select('p');
    ax.OverlaysVisible = 'off';
    verifyEqual(testCase, string(p.Visible), "on");
    verifyEqual(testCase, string(p.ViewVisible), "off");
    boundary = findobj(ax.getAxes(),'Tag','OverlayPolygon');
    verifyEqual(testCase, string(boundary.Visible), "off");
    verifyEmpty(testCase, ax.Overlays.idsInsideRectangle([0 12 0 10]));
    added = ax.Overlays.add('Box','ID','added','Center',[4 4]);
    verifyEqual(testCase, string(added.ViewVisible), "off");
    ax.toggleOverlays();
    verifyEqual(testCase, string(boundary.Visible), "on");
    verifyEqual(testCase, string(hidden.Visible), "off");
    verifyEqual(testCase, string(otherView.ViewVisible), "off");
    verifyEqual(testCase, string(added.ViewVisible), "on");
    verifyEqual(testCase, ax.Overlays.getActiveID(), "p");
    verifyEqual(testCase, ax.Overlays.getSelectedIDs(), "p");
end

function testHiddenOverlaysDoNotClaimPointerOrAreaSelection(testCase)
    ax = testCase.TestData.Axes;
    visible = ax.Overlays.add("Point",ID="shown",Position=[3 3]);
    hidden = ax.Overlays.add("Point",ID="hidden",Position=[4 4]);
    otherView = ax.Overlays.add("Point",ID="otherView",Position=[5 5],Z=2);
    markers = findall(ax.getAxes(),Tag="OverlayPoint");
    hiddenMarker = markers(arrayfun(@(h)hidden.containsGraphics(h),markers));
    visibleMarker = markers(arrayfun(@(h)visible.containsGraphics(h),markers));
    otherMarker = markers(arrayfun(@(h)otherView.containsGraphics(h),markers));
    verifyEqual(testCase,ax.Overlays.overlayForTarget(hiddenMarker),hidden);
    hidden.Visible = "off";
    verifyEqual(testCase,string(hiddenMarker.PickableParts),"none");
    verifyEmpty(testCase,ax.Overlays.overlayForTarget(hiddenMarker));
    verifyEmpty(testCase,ax.Overlays.overlayForTarget(otherMarker));
    verifyEqual(testCase,ax.Overlays.idsInsideRectangle([0 8 0 8]),"shown");
    ax.Overlays.selectInsidePolygon([0 0;8 0;8 8;0 8]);
    verifyEqual(testCase,ax.Overlays.getSelectedIDs(),"shown");
    ax.OverlaysVisible = "off";
    verifyEmpty(testCase,ax.Overlays.overlayForTarget(visibleMarker));
    verifyEqual(testCase,string(visibleMarker.PickableParts),"none");
    verifyEqual(testCase,ax.Overlays.getSelectedIDs(),"shown");
    ax.OverlaysVisible = "on";
    verifyEqual(testCase,ax.Overlays.overlayForTarget(visibleMarker),visible);
    verifyEqual(testCase,string(visibleMarker.PickableParts),"all");
end
