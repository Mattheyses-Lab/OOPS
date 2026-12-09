function tests = testToolbarTheme
%TESTTOOLBARTHEME Verify theme changes preserve native toolbar buttons.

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

function testFigureThemeChangesExistingToolbarButtons(t)
    t.applyFixture(matlab.unittest.fixtures.PathFixture(fileparts(mfilename('fullpath'))));
    fig = uifigure(Visible="off",Theme="light");
    t.addTeardown(@()delete(fig));
    fig.ThemeChangedFcn = @(src,event) setappdata(src,'LastTheme',string(event.Theme.BaseColorStyle));
    callback = fig.ThemeChangedFcn;
    layout = uigridlayout(fig,[1 2]);
    imageHost = matlabx.ui.axes.ImageAxes(layout,CData=zeros(20), ...
        Tools={'LassoSelect','ExportView','Boundaries','Colorbar','Mask','Overlays'});
    plotHost = matlabx.ui.axes.PlotAxes(layout);
    external = ExternalImageAxesTool(imageHost);
    t.addTeardown(@() delete(external));
    imageHost.installTool(external);
    imageHost.enableTool("LassoSelect");
    drawnow;

    lasso = findall(imageHost.getAxes().Toolbar,Tooltip='Lasso selection');
    copy = findall(plotHost.Axes.Toolbar,Tooltip='Copy plot as vector graphics');
    toolbar = imageHost.getAxes().Toolbar;
    infoBar = imageHost.getAxes().Parent;
    fallback = findall(toolbar,Tooltip=external.Tooltip);
    buttons = [findall(toolbar,Tooltip='Show/Hide Boundaries'), ...
        findall(toolbar,Tooltip='Show/Hide Colorbar'), ...
        findall(toolbar,Tooltip='Export current view'), ...
        findall(toolbar,Tooltip='Enable/Disable Mask'), ...
        findall(toolbar,Tooltip='Show/Hide Overlays'), ...
        findall(plotHost.Axes.Toolbar,Tooltip='Export plot')];
    assets = ["Objects","Colorbar","Export","Mask","Eye","Export"];
    t.assertNumElements(buttons,numel(assets));
    t.assertNumElements(lasso,1);
    t.assertNumElements(copy,1);
    t.assertNumElements(fallback,1);
    fallbackIcon = fallback.Icon;
    t.verifyTrue(endsWith(lasso.Icon,'LassoBlackFGTransparentBG.svg'));
    t.verifyTrue(endsWith(copy.Icon,'CopyBlackFGTransparentBG.svg'));
    verifyIcons(t,buttons,assets,"Black");
    t.verifyEqual(infoBar.BackgroundColor,[0 0 0]);
    t.verifyEqual(infoBar.ForegroundColor,[1 1 1]);
    theme(fig,"dark");
    drawnow;
    t.verifyTrue(endsWith(lasso.Icon,'LassoWhiteFGTransparentBG.svg'));
    t.verifyTrue(endsWith(copy.Icon,'CopyWhiteFGTransparentBG.svg'));
    t.verifyEqual(string(lasso.Value),"on");
    t.verifyEqual(fallback.Icon,fallbackIcon);
    verifyIcons(t,buttons,assets,"White");
    t.verifyEqual(infoBar.BackgroundColor,[0 0 0]);
    t.verifyEqual(infoBar.ForegroundColor,[1 1 1]);
    t.verifyEqual(fig.ThemeChangedFcn,callback);
    t.verifyEqual(getappdata(fig,'LastTheme'),"dark");

    imageHost.loadTools("RectangleSelect");
    imageHost.installTool("RectangleSelect");
    rectangle = findall(imageHost.getAxes().Toolbar,Tooltip='Rectangle selection');
    t.verifyTrue(endsWith(rectangle.Icon,'SelectionWhiteFGTransparentBG.svg'));
    theme(fig,"light");
    drawnow;
    t.verifyTrue(endsWith(rectangle.Icon,'SelectionBlackFGTransparentBG.svg'));
    t.verifyTrue(endsWith(lasso.Icon,'LassoBlackFGTransparentBG.svg'));
    t.verifyTrue(endsWith(copy.Icon,'CopyBlackFGTransparentBG.svg'));
    t.verifyEqual(string(lasso.Value),"on");
    verifyIcons(t,buttons,assets,"Black");
    t.verifyEqual(infoBar.BackgroundColor,[0 0 0]);
    t.verifyEqual(infoBar.ForegroundColor,[1 1 1]);
end

function verifyIcons(t,buttons,assets,foreground)
    for i = 1:numel(assets)
        t.verifyTrue(endsWith(buttons(i).Icon,assets(i) + foreground + "FGTransparentBG.svg"));
    end
end
