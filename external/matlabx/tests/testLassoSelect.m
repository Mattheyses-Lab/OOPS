function tests = testLassoSelect
%TESTLASSOSELECT Verify selection from mixed lasso gestures.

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

function setup(t)
    t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(mfilename('fullpath'))));
    fig = uifigure(Visible="off");
    t.addTeardown(@() delete(fig));
    host = matlabx.ui.axes.ImageAxes(fig,CData=zeros(20),Tools={'Point'});
    tool = LassoTestTool(host);
    t.addTeardown(@() delete(tool));
    host.installTool(tool);
    host.enableTool("LassoSelect");
    host.Overlays.add("Point",ID="inside",Position=[3 3]);
    host.Overlays.add("Point",ID="outside",Position=[7 7]);
    host.Overlays.add("Box",ID="box",Center=[3 3],BoxSize=1);
    t.TestData.Figure = fig;
    t.TestData.Host = host;
    t.TestData.Tool = tool;
end

function testMixedStrokeAndClickClosure(t)
    % Drag the first edge, place a vertex, then click the start marker.
    host = t.TestData.Host;
    host.Overlays.setActive("outside");
    t.TestData.Tool.TargetTypes = "Point";
    host.Overlays.setSelected("box");
    send(t,"Down",[1 1]);
    send(t,"Move",[4 1]);
    send(t,"Up",[8 1]);
    send(t,"Move",[1 8]);
    preview = findall(host.getAxes(),Tag="LassoSelectPreview");
    t.verifyEqual(preview.XData(:),[1;4;8;1]);
    t.verifyEqual(host.Overlays.getSelectedIDs(),"box");

    overlay = host.Overlays.get("outside");
    markers = findall(host.getAxes(),Tag="OverlayPoint");
    target = markers(arrayfun(@(h) overlay.containsGraphics(h),markers));
    t.assertNumElements(target,1);
    send(t,"Down",[2 7],target);
    send(t,"Move",[1.5 7.5]);
    send(t,"Up",[1 8]);
    send(t,"Down",[1 5]);
    send(t,"Up",[1 5]);
    start = findall(host.getAxes(),Tag="LassoSelectStart");
    send(t,"Down",[1 1],start);
    t.verifyEqual(host.Overlays.getSelectedIDs(),["box","inside"]);
    t.verifyEqual(host.Overlays.getActiveID(),"outside");
    t.verifyFalse(t.TestData.Tool.Mode.DrawingLasso);
    t.verifyEmpty(findall(host.getAxes(),Tag="LassoSelectPreview"));
end

function testStrokeClosureAndSelectionModes(t)
    host = t.TestData.Host;
    host.Overlays.setSelected(["inside","outside"]);
    closeStroke(t,"shift","extend");
    t.verifyEqual(host.Overlays.getSelectedIDs(),["outside","box"]);
    closeStroke(t,"alt","normal");
    t.verifyEqual(host.Overlays.getSelectedIDs(),"outside");
end

function testCancelAndDisable(t)
    host = t.TestData.Host;
    tool = t.TestData.Tool;
    host.Overlays.setSelected("outside");
    send(t,"Down",[1 1]);
    send(t,"Up",[1 1]);
    % MATLAB constructs KeyData internally, so supply the normalized fields.
    event = struct('Hotkey',"escape",'stop',@() []);
    tool.onKeyPress(event);
    t.verifyFalse(tool.Mode.DrawingLasso);
    send(t,"Down",[2 2]);
    host.disableTool("LassoSelect");
    t.verifyFalse(tool.Mode.DrawingLasso);
    t.verifyEmpty(findall(host.getAxes(),Tag="LassoSelectStart"));
    t.verifyEqual(host.Overlays.getSelectedIDs(),"outside");
end

function closeStroke(t,modifier,selectionType)
    send(t,"Down",[1 1],[],modifier,selectionType);
    send(t,"Move",[8 1]);
    send(t,"Move",[1 8]);
    start = findall(t.TestData.Host.getAxes(),Tag="LassoSelectStart");
    send(t,"Up",[1 1],start);
end

function send(t,kind,xy,target,modifier,selectionType)
    host = t.TestData.Host;
    fig = t.TestData.Figure;
    if nargin < 4 || isempty(target), target = host.getAxes(); end
    if nargin < 5, modifier = string.empty; end
    if nargin < 6, selectionType = "normal"; end
    fig.SelectionType = selectionType;
    t.TestData.Tool.Position = xy;
    event = matlabx.ui.interaction.HubEvent(fig,target,kind,[],ModifierState=modifier);
    host.("on"+kind)(event);
end
