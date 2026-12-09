function tests = testTabGroup
%TESTTABGROUP Verify selection callbacks and layout before display.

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

function testSelectionChanged(t)
    % Capture both the event and the pane state seen by the callback.
    fig = uifigure(Visible="off");
    t.addTeardown(@() delete(fig));
    group = matlabx.ui.container.TabGroup(uigridlayout(fig,[1 1]));
    changes = strings(0,2);
    group.SelectionChangedFcn = @recordChange;
    first = group.addTab("First");
    second = group.addTab("Second");
    t.verifyEmpty(changes);
    t.verifyEqual(group.SelectedTab,"First");

    group.SelectedTab = "Second";
    group.SelectedTab = "Second";
    t.verifyEqual(changes,["First","Second"]);

    % Route a pointer click to the label of the other header.
    label = findall(first.Parent,Text="First");
    t.assertNumElements(label,1);
    fig.SelectionType = "normal";
    click = matlabx.ui.interaction.HubEvent(fig,label,"Down",[]);
    t.verifyTrue(group.matches(click));
    group.onDown(click);
    group.onDown(click);
    t.verifyEqual(changes,["First","Second";"Second","First"]);

    function recordChange(source,event)
    %RECORDCHANGE Check that the event follows the visible-pane update.
        t.verifyEqual(source,group);
        t.verifyEqual(source.SelectedTab,event.NewTab);
        t.verifyEqual(string(source.getPane(event.NewTab).Visible),"on");
        t.verifyEqual(string(source.getPane(event.OldTab).Visible),"off");
        changes(end+1,:) = [event.OldTab,event.NewTab];
    end
end

function testVerticalChromeHeightBeforeDisplay(t)
    % The reported height is available without showing or drawing the figure.
    fig = uifigure(Visible="off");
    t.addTeardown(@() delete(fig));
    group = matlabx.ui.container.TabGroup(uigridlayout(fig,[1 1]),BorderWidth=0);
    t.verifyEqual(group.VerticalChromeHeight,0);
    pane = group.addTab("First");
    group.addTab("Second");
    baseHeight = group.VerticalChromeHeight;
    t.verifyGreaterThan(baseHeight,0);
    t.verifyEqual(pane.Parent.RowHeight{1},baseHeight);
    group.BorderWidth = 3;
    t.verifyEqual(group.VerticalChromeHeight,baseHeight+9);
    group.SelectedTab = "Second";
    t.verifyEqual(pane.Parent.RowHeight{1} + sum(pane.Parent.Padding([2 4])), ...
        group.VerticalChromeHeight);
    group.BorderWidth = 0;
    t.verifyEqual(group.VerticalChromeHeight,baseHeight);
end
