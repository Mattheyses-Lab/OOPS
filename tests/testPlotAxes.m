function tests = testPlotAxes
%TESTPLOTAXES Transfer renderer primitives while keeping UI hosts stationary.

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
    f = uifigure('Visible','off');
    t.TestData.Figure = f;
    grid = uigridlayout(f,[1 2]);
    t.TestData.A = matlabx.ui.axes.PlotAxes(grid);
    t.TestData.B = matlabx.ui.axes.PlotAxes(grid);
    t.TestData.Scatter = matlabx.ui.axes.plot.ScatterRenderer();
    t.TestData.Violin = matlabx.ui.axes.plot.ViolinRenderer();
    t.TestData.Scatter.update(matlabx.ui.axes.plot.ScatterData( ...
        XData={[1 2 3 4]},YData={[2 4 3 5]},SeriesNames="Samples",CData={[1 0 0]}), ...
        matlabx.ui.axes.plot.ScatterStyle(HullVisible=true,LegendVisible=true));
    t.TestData.Violin.update(matlabx.ui.axes.plot.ViolinData( ...
        Values={[1000 1200 1400],[1600 1800 2000]}, ...
        SeriesNames=["Group A" "Group B"],CData={[0 1 0],[0 0 1]}), ...
        matlabx.ui.axes.plot.ViolinStyle());
end

function teardown(t)
    delete(t.TestData.Scatter);
    delete(t.TestData.Violin);
    delete(t.TestData.Figure);
end

function testScatterHullStackSurvivesSeriesChanges(t)
%TESTSCATTERHULLSTACKSURVIVESSERIESCHANGES Keep unrelated children in the stack.
    host = t.TestData.A;
    renderer = t.TestData.Scatter;
    host.mount(renderer);
    ax = host.Axes;
    % A descendant patch is not a direct child that can be reordered.
    group = hggroup(ax);
    patch(group,NaN,NaN,'k');
    outsidePatch = patch(ax,NaN,NaN,'k');
    for count = [1 3 2 0 3]
        for hullVisible = [false true]
            x = repmat({[1 2 3 4]},1,count);
            y = repmat({[1 3 2 4]},1,count);
            colors = repmat({[0.2 0.4 0.6]},1,count);
            renderer.update(matlabx.ui.axes.plot.ScatterData( ...
                XData=x,YData=y,CData=colors,SeriesNames="Group " + (1:count)), ...
                matlabx.ui.axes.plot.ScatterStyle( ...
                    HullVisible=hullVisible,LegendVisible=true));
            children = ax.Children;
            t.verifyTrue(any(children == group));
            t.verifyTrue(any(children == outsidePatch));
            if hullVisible && count > 0
                t.verifyTrue(all(isgraphics(children(end-count+1:end),'patch')));
                t.verifyFalse(any(children(end-count+1:end) == outsidePatch));
                t.verifyTrue(isgraphics(ax.Legend));
            end
        end
    end
end

function testTransferAndDisplacement(t)
    a=t.TestData.A; b=t.TestData.B;
    s=t.TestData.Scatter; v=t.TestData.Violin;
    parentA=a.Parent; parentB=b.Parent;
    axesA=a.Axes; axesB=b.Axes;
    a.mount(s); b.mount(v);
    scatterGraphics=findobj(a.Axes,'Type','scatter');
    hullGraphics=findobj(a.Axes,'Type','patch');
    violinGraphics=b.Axes.Children;
    means=findobj(b.Axes,'Tag','ViolinCentralStatistic');
    t.verifyNumElements(means,2);
    b.mount(s);
    drawnow;
    t.verifyEqual(a.Parent,parentA); t.verifyEqual(b.Parent,parentB);
    t.verifyEqual(a.Axes,axesA); t.verifyEqual(b.Axes,axesB);
    t.verifyEmpty(a.Content); t.verifyEqual(b.Content,s);
    t.verifyEqual(s.Host,b); t.verifyEmpty(v.Host);
    t.verifyEqual(b.Axes.XTickMode,'auto');
    t.verifyEqual(b.Axes.XTickLabelMode,'auto');
    t.verifyLessThan(max(b.Axes.YLim),100);
    for h=violinGraphics'
        t.verifyEqual(string(h.Visible),"off");
        t.verifyEmpty(h.Parent);
    end
    for h=[scatterGraphics;hullGraphics]'
        t.verifyEqual(h.Parent,b.Axes);
    end
    a.mount(s);
    t.verifyEqual(a.Content,s); t.verifyEmpty(b.Content);
    t.verifyEqual(scatterGraphics.Parent,a.Axes);
    % Displaced content remains reusable, including every mean marker.
    b.mount(v);
    for h=violinGraphics'
        t.verifyEqual(h.Parent,b.Axes);
    end
    t.verifyTrue(all(string({means.Visible})=="on"));
end

function testDetachSurvivesHostDeletion(t)
    a=t.TestData.A; b=t.TestData.B; s=t.TestData.Scatter;
    a.mount(s);
    points=findobj(a.Axes,'Type','scatter');
    delete(a);
    t.verifyEmpty(s.Host);
    t.verifyTrue(isvalid(points)); t.verifyEmpty(points.Parent);
    b.mount(s);
    t.verifyEqual(points.Parent,b.Axes);
    delete(s);
    t.verifyEmpty(b.Content);
end

function testPublicAttachDetachAndClear(t)
    a=t.TestData.A; s=t.TestData.Scatter;
    s.attach(a);
    t.verifyEqual(a.Content,s);
    s.detach();
    t.verifyEmpty(a.Content); t.verifyEmpty(s.Host);
    a.mount(s); a.clear(); a.clear();
    t.verifyEmpty(a.Content); t.verifyEmpty(s.Host);
end

function testResetAndEmptyContent(t)
    a=t.TestData.A; s=t.TestData.Scatter;
    a.Axes.XDir='reverse'; a.Axes.XScale='log';
    a.Axes.XGrid='on'; a.Axes.XMinorTick='on';
    a.Axes.XTick=[1 2]; a.Axes.XTickLabel={'old','labels'};
    a.mount(s);
    t.verifyEqual(a.Axes.XDir,'normal');
    t.verifyEqual(a.Axes.XScale,'linear');
    t.verifyEqual(string(a.Axes.XGrid),"off");
    t.verifyEqual(string(a.Axes.XMinorTick),"off");
    s.setData(matlabx.ui.axes.plot.ScatterData(XData={},YData={},SeriesNames=strings(0,1),CData={}));
    t.verifyEmpty(findobj(a.Axes,'Type','scatter'));
end

function testDefaultTypographyUsesPointEquivalentOfLegacyPixels(t)
    host=t.TestData.A;
    t.verifyEqual(host.FontUnits,"points");
    t.verifyEqual(host.FontSize,9);
    t.verifyEqual(host.LabelFontSizeMultiplier,1);
    t.verifyEqual(host.TitleFontSizeMultiplier,1);
    t.verifyEqual(string(host.Axes.FontUnits),"points");
    t.verifyEqual(host.Axes.FontSize,9);
    t.verifyEqual(host.Axes.LabelFontSizeMultiplier,1);
    t.verifyEqual(host.Axes.TitleFontSizeMultiplier,1);
    t.verifyEqual(string(host.Axes.ToolbarLocation),"inside");
    t.verifyEqual(string(host.ToolbarExpanded),"on");
    t.verifyEqual(string(host.Axes.Toolbar.Expanded),"on");
    host.ToolbarExpanded="off";
    t.verifyEqual(string(host.ToolbarExpanded),"off");
    t.verifyEqual(string(host.Axes.Toolbar.Expanded),"off");
    t.verifyEqual(string(host.TitleVisible),"off");
    t.verifyEqual(string(host.Axes.Title.Visible),"off");
end

function testAxesColorAcceptsRgbAndNone(t)
    host=t.TestData.A;
    host.Color=[0.1 0.2 0.3];
    drawnow;
    t.verifyEqual(host.Axes.Color,[0.1 0.2 0.3]);
    host.Color="none";
    drawnow;
    t.verifyEqual(string(host.Axes.Color),"none");
end

function testHostTypographyAndScopedExportAppearance(t)
    host=t.TestData.A;
    host.mount(t.TestData.Scatter);
    host.FontName="Helvetica";
    host.FontUnits="points";
    host.FontSize=14;
    host.LabelFontSizeMultiplier=1.2;
    host.TitleFontSizeMultiplier=1.35;
    drawnow;
    t.verifyEqual(string(host.Axes.FontName),"Helvetica");
    t.verifyEqual(string(host.Axes.FontUnits),"points");
    t.verifyEqual(string(host.Axes.Title.FontUnits),"points");
    t.verifyEqual(string(host.Axes.XLabel.FontUnits),"points");
    t.verifyEqual(host.Axes.FontSize,14);
    t.verifyEqual(host.Axes.LabelFontSizeMultiplier,1.2);
    t.verifyEqual(host.Axes.TitleFontSizeMultiplier,1.35);

    filename=string(tempname)+".png";
    fileCleanup=onCleanup(@() deleteFileIfPresent(filename)); %#ok<NASGU>
    originalBackground=host.BackgroundColor;
    originalForeground=host.ForegroundColor;
    originalColor=host.Color;
    host.Axes.Title.String="Example title";
    host.TitleVisible="on";
    drawnow;
    host.exportPlot(filename,ContentType="image",Units="inches", ...
        Width=2,Height=2,Resolution=72, ...
        BackgroundColor=[0.1 0.2 0.3],ForegroundColor=[0.9 0.8 0.7], ...
        Color="none", ...
        FontUnits="pixels",FontSize=20,LabelFontSizeMultiplier=1.4, ...
        TitleFontSizeMultiplier=1.5,GridVisible="on",BoxVisible="on", ...
        TitleVisible="off");
    t.verifyTrue(isfile(filename));
    t.verifyEqual(host.BackgroundColor,originalBackground);
    t.verifyEqual(host.ForegroundColor,originalForeground);
    t.verifyEqual(host.Color,originalColor);
    t.verifyEqual(host.FontUnits,"points");
    t.verifyEqual(string(host.Axes.Title.FontUnits),"points");
    t.verifyEqual(host.FontSize,14);
    t.verifyEqual(host.LabelFontSizeMultiplier,1.2);
    t.verifyEqual(host.TitleFontSizeMultiplier,1.35);
    t.verifyEqual(string(host.GridVisible),"off");
    t.verifyEqual(string(host.BoxVisible),"off");
    t.verifyEqual(string(host.Axes.Title.Visible),"on");
    t.verifyEqual(string(host.TitleVisible),"on");
end

function testResetViewRestoresRendererDefinedViolinLimits(t)
    host=t.TestData.A; renderer=t.TestData.Violin;
    host.mount(renderer);
    originalXLim=host.Axes.XLim;
    originalTicks=host.Axes.XTick;
    originalLabels=string(host.Axes.XTickLabel);

    host.Axes.XLim=[0.75 2.25];
    host.Axes.XTick=[];
    host.Axes.XTickLabel={};
    host.resetView();

    t.verifyEqual(host.Axes.XLim,originalXLim);
    t.verifyEqual(host.Axes.XLim,[0 3]);
    t.verifyEqual(host.Axes.XTick,originalTicks);
    t.verifyEqual(string(host.Axes.XTickLabel),originalLabels);
end

function testViolinStyleAxesLimitsAndModes(t)
    host=t.TestData.A; renderer=t.TestData.Violin;
    style=matlabx.ui.axes.plot.ViolinStyle( ...
        XLim=[0.5 2.5],YLim=[900 2100]);
    t.verifyEqual(style.XLimMode,"manual");
    t.verifyEqual(style.YLimMode,"manual");

    renderer.setStyle(style);
    host.mount(renderer);
    t.verifyEqual(host.Axes.XLim,[0.5 2.5]);
    t.verifyEqual(host.Axes.YLim,[900 2100]);

    style.XLimMode="auto";
    style.YLimMode="auto";
    t.verifyEmpty(style.XLim);
    t.verifyEmpty(style.YLim);
    renderer.setStyle(style);
    t.verifyEqual(host.Axes.XLim,[0 3]);
    t.verifyEqual(string(host.Axes.YLimMode),"auto");

    t.verifyError(@() setManualModeWithoutLimits(style), ...
        'matlabx:ui:axes:plot:MissingManualLimits');
    autoWins=matlabx.ui.axes.plot.ViolinStyle( ...
        XLim=[0.5 2.5],XLimMode="auto");
    t.verifyEmpty(autoWins.XLim);
    t.verifyEqual(autoWins.XLimMode,"auto");
end

function testScatterStyleAxesLimitsAndModes(t)
    host=t.TestData.A; renderer=t.TestData.Scatter;
    style=matlabx.ui.axes.plot.ScatterStyle( ...
        XLim=[0 5],YLim=[1 6]);
    t.verifyEqual(style.XLimMode,"manual");
    t.verifyEqual(style.YLimMode,"manual");

    renderer.setStyle(style);
    host.mount(renderer);
    t.verifyEqual(host.Axes.XLim,[0 5]);
    t.verifyEqual(host.Axes.YLim,[1 6]);
    t.verifyEqual(countMenuItems(host,"Axes Properties..."),1);

    style.XLimMode="auto";
    style.YLimMode="auto";
    t.verifyEmpty(style.XLim);
    t.verifyEmpty(style.YLim);
    renderer.setStyle(style);
    t.verifyEqual(string(host.Axes.XLimMode),"auto");
    t.verifyEqual(string(host.Axes.YLimMode),"auto");

    t.verifyError(@() setManualModeWithoutLimits(style), ...
        'matlabx:ui:axes:plot:MissingManualLimits');
    autoWins=matlabx.ui.axes.plot.ScatterStyle( ...
        XLim=[0 5],XLimMode="auto");
    t.verifyEmpty(autoWins.XLim);
    t.verifyEqual(autoWins.XLimMode,"auto");
end

function testSharedAxesPropertiesMenuStaysWithHost(t)
    a=t.TestData.A; b=t.TestData.B; renderer=t.TestData.Violin;

    a.mount(renderer);
    b.mount(renderer);
    b.clear();

    t.verifyEqual(countMenuItems(a,"Axes Properties..."),1);
    t.verifyEqual(countMenuItems(b,"Axes Properties..."),1);
    t.verifyEqual(countMenuItems(b,"Properties..."),0);
end

function testSharedAxesViewPersistsAcrossRendererRefresh(t)
    host=t.TestData.A; renderer=t.TestData.Scatter;
    renderer.setStyle(matlabx.ui.axes.plot.ScatterStyle(XLim=[0 10],LegendVisible=false));
    host.mount(renderer);
    host.setAxesView(XLim=[1 5],YLim=[0 8],XTickInterval=2,LegendVisible="on");
    host.AxisLineWidth=1.25;
    host.TickLength=[0.02 0.03];
    host.TickDirection="out";
    renderer.refresh();
    drawnow;

    t.verifyEqual(host.Axes.XLim,[1 5]);
    t.verifyEqual(host.Axes.YLim,[0 8]);
    t.verifyEqual(host.Axes.XTick,[2 4]);
    t.verifyEqual(host.Axes.LineWidth,1.25);
    t.verifyEqual(host.Axes.TickLength,[0.02 0.03]);
    t.verifyEqual(string(host.Axes.TickDir),"out");
    t.verifyTrue(isgraphics(host.Axes.Legend));
    t.verifyFalse(renderer.Style.LegendVisible);

    host.Axes.XLim=[3 7];
    t.verifyEqual(host.Axes.XTick,[4 6]);
    host.setAxesView(XLim=[],YLim=[],XTickInterval=[],LegendVisible="default");
    t.verifyEqual(host.Axes.XLim,[0 10]);
    t.verifyEqual(string(host.Axes.YLimMode),"auto");
    t.verifyEqual(string(host.Axes.XTickMode),"auto");
    t.verifyEmpty(host.Axes.Legend);
end

function testAxesSettingsRoundTripOnReusedHost(t)
%TESTAXESSETTINGSROUNDTRIPONREUSEDHOST Restore independent chart snapshots.
    host = t.TestData.A;
    scatter = t.TestData.Scatter;
    polar = TypographyOnlyPlotContent();
    t.addTeardown(@() delete(polar));
    host.mount(scatter);

    % First snapshot mixes a manual range with an explicitly automatic range.
    host.setAxesView(XLim=[1 5],YLim="auto",XTickInterval=2,LegendVisible="on");
    host.BackgroundColorOverride = [0.8 0.7 0.6];
    host.AxesColorOverride = "none";
    host.ForegroundColorOverride = [0.2 0.3 0.4];
    host.AxisLineWidth = 1.25;
    first = host.getAxesSettings();

    % The second snapshot delegates Y and colors to the renderer.
    second = first;
    second.AxesView.XLim = [0 3];
    second.AxesView.YLim = [];
    second.AxesView.XTickInterval = 1;
    second.AxesView.LegendVisible = "off";
    second.BackgroundColorOverride = [];
    second.AxesColorOverride = [];
    second.ForegroundColorOverride = [];
    host.applyAxesSettings(second);
    t.verifyEqual(host.getAxesSettings(),second);
    t.verifyEqual(host.Axes.XTick,0:3);
    t.verifyEmpty(host.Axes.Legend);
    t.verifyEqual(host.Axes.Color,scatter.Style.BackgroundColor);

    % Applying a Cartesian snapshot to a typography-only plot clears it.
    host.mount(polar);
    host.applyAxesSettings(first);
    restricted = host.getAxesSettings();
    t.verifyEmpty(restricted.AxesView.XLim);
    t.verifyEmpty(restricted.AxesView.XTickInterval);
    t.verifyEqual(restricted.AxesView.LegendVisible,"default");
    t.verifyEmpty(restricted.AxesColorOverride);
    t.verifyEmpty(restricted.BackgroundColorOverride);
    t.verifyEmpty(restricted.ForegroundColorOverride);
    t.verifyEqual(restricted.AxisLineWidth,0.5);
    t.verifyEqual(host.Axes.XLim,[-5 5]);
    t.verifyEqual(host.Axes.Color,[0.1 0.2 0.3]);
    t.verifyEqual(host.Axes.LineWidth,2);

    % Decode from JSON as an app would when restoring its saved settings.
    host.mount(scatter);
    host.applyAxesSettings(jsondecode(jsonencode(first)));
    t.verifyEqual(host.getAxesSettings(),first);
    t.verifyEqual(host.Axes.XTick,[2 4]);
    t.verifyEqual(string(host.Axes.Legend.Visible),"on");
    t.verifyEqual(string(host.Axes.Color),"none");
    t.verifyEqual(host.Axes.XColor,first.ForegroundColorOverride);
    scatter.setData(scatter.Data);
    t.verifyEqual(host.Axes.XLim,[1 5]);
    t.verifyEqual(string(host.Axes.YLimMode),"auto");
end

function testAxesPropertiesCommitEvent(t)
%TESTAXESPROPERTIESCOMMITEVENT Notify once on Apply and only on Apply.
    host = t.TestData.A;
    host.mount(t.TestData.Scatter);
    host.FontSize = 14;
    host.setAxesView(XLim=[1 5]);
    drawnow;
    opening = host.getAxesSettings();

    % Capture typed event data and the source supplied by notify.
    events = {};
    listener = addlistener(host,'AxesPropertiesCommitted',@record);
    t.addTeardown(@() delete(listener));

    host.openAxesProperties();
    dialog = findall(groot,'Type','figure','Name','Axes Properties');
    font = field("Tick-label size (pt)");
    font.Value = 18;
    font.ValueChangedFcn(font,[]);
    t.verifyEqual(host.FontSize,18);
    press("Revert changes");
    t.verifyEqual(host.getAxesSettings(),opening);
    t.verifyEmpty(events);
    font.Value = 18;
    font.ValueChangedFcn(font,[]);
    press("Cancel");
    t.verifyEqual(host.getAxesSettings(),opening);
    t.verifyEmpty(events);

    host.openAxesProperties();
    dialog = findall(groot,'Type','figure','Name','Axes Properties');
    % Invalid manual limits must leave the dialog open and the event silent.
    maximum = field("X maximum");
    maximum.Value = 0;
    maximum.ValueChangedFcn(maximum,[]);
    press("Apply");
    t.verifyTrue(isgraphics(dialog));
    t.verifyEmpty(events);
    t.verifyEqual(host.getAxesSettings(),opening);
    press("Restore defaults");
    restored = host.getAxesSettings();
    t.verifyNotEqual(restored,opening);
    t.verifyEmpty(events);
    press("Apply");
    t.assertNumElements(events,1);
    t.verifyClass(events{1},'matlabx.ui.axes.events.AxesPropertiesCommittedEventData');
    t.verifyEqual(events{1}.Settings,restored);
    t.verifyEqual(events{1}.Settings,host.getAxesSettings());

    host.applyAxesSettings(opening);
    t.verifyNumElements(events,1);

    function record(source,data)
    %RECORD Collect one commit and check the notifying host.
        t.verifyEqual(source,host);
        events{end+1} = data;
    end

    function control = field(label)
    %FIELD Find the setting control in the same row as its label.
        caption = findall(dialog,'Type','uilabel','Text',label);
        controls = allchild(caption.Parent);
        control = controls(arrayfun(@(h) isprop(h,'Value') ...
            && isequal(h.Layout.Row,caption.Layout.Row),controls));
    end

    function press(label)
    %PRESS Invoke the requested dialog button.
        button = findall(dialog,'Type','uibutton','Text',label);
        button.ButtonPushedFcn(button,[]);
    end
end

function testDualYTransitionsAndSnapshots(t)
%TESTDUALYTRANSITIONSANDSNAPSHOTS Preserve view, toolbar, and content ownership.
    host = t.TestData.A;
    % MATLAB resolves automatic limits during the visible figure's layout.
    figure = ancestor(host.Axes,'figure');
    figure.Visible = 'on';
    first = DualYPlotContent();
    second = DualYPlotContent();
    t.addTeardown(@() delete(first));
    t.addTeardown(@() delete(second));
    for visible = ["on","off"]
        host.ToolbarVisible = visible;
        host.ToolbarExpanded = "off";
        host.mount(first);
        host.mount(second);
        t.verifyTrue(all(isgraphics(first.Lines)));
        host.mount(t.TestData.Scatter);
        t.verifyNumElements(host.Axes.YAxis,1);
        t.verifyTrue(all(isgraphics(second.Lines)));
        t.verifyEqual(string(host.Axes.Toolbar.Visible),visible);
        t.verifyEqual(string(host.Axes.Toolbar.Expanded),"off");
        t.verifyNumElements(host.Axes.Toolbar.Children,2);
        t.verifyEqual(host.Axes.ContextMenu,host.ContextMenu);
        host.mount(first);
        t.verifyNumElements(host.Axes.YAxis,2);
        yyaxis(host.Axes,'left');
        t.verifyTrue(any(host.Axes.Children == first.Lines(1)));
        yyaxis(host.Axes,'right');
        t.verifyTrue(any(host.Axes.Children == first.Lines(2)));
    end

    yyaxis(host.Axes,'right');
    host.setAxesView(YLim=[0 6],RightYLim="auto",RightYColor=[0.8 0.2 0.1]);
    settings = host.getAxesSettings();
    first.RightScale = 10;
    first.refresh();
    % Native auto limits can lag the data update while the UI lays out.
    deadline = tic;
    while host.Axes.YAxis(2).Limits(2) < 300 && toc(deadline) < 5
        pause(0.05);
    end
    t.verifyEqual(host.Axes.YAxis(1).Limits,[0 6]);
    t.verifyGreaterThanOrEqual(host.Axes.YAxis(2).Limits(2),300);
    t.verifyEqual(string(host.Axes.YAxis(2).LimitsMode),"auto");
    t.verifyEqual(host.Axes.YAxis(2).Color,[0.8 0.2 0.1]);
    t.verifyEqual(string(host.Axes.YAxisLocation),"right");

    legacy = settings;
    legacy.AxesView = rmfield(legacy.AxesView,{'RightYLim','LeftYColor','RightYColor'});
    yyaxis(host.Axes,'left');
    host.applyAxesSettings(legacy);
    t.verifyEmpty(host.getAxesSettings().AxesView.RightYLim);
    t.verifyEqual(string(host.Axes.YAxisLocation),"left");
    host.applyAxesSettings(jsondecode(jsonencode(settings)));
    t.verifyEqual(host.getAxesSettings(),settings);
    host.mount(t.TestData.Scatter);
    host.applyAxesSettings(settings);
    t.verifyEmpty(host.getAxesSettings().AxesView.RightYLim);
    t.verifyEmpty(host.getAxesSettings().AxesView.RightYColor);
end

function testDualYPropertiesCommitAndCancel(t)
%TESTDUALYPROPERTIESCOMMITANDCANCEL Check live preview and typed snapshots.
    host = t.TestData.A;
    content = DualYPlotContent();
    t.addTeardown(@() delete(content));
    host.mount(content);
    host.setAxesView(YLim=[0 6],RightYLim=[0 60]);
    opening = host.getAxesSettings();
    commits = {};
    listener = addlistener(host,'AxesPropertiesCommitted',@committed);
    t.addTeardown(@() delete(listener));

    for action = ["Cancel","Apply"]
        host.openAxesProperties();
        dialog = findall(groot,'Type','figure','Name','Axes Properties');
        change("Left Y axis maximum",5);
        change("Right Y axis maximum",50);
        changeColor("Left Y axis color",[0.6 0.1 0.2]);
        changeColor("Right Y axis color",[0.3 0.7 0.2]);
        t.verifyEqual(host.Axes.YAxis(1).Limits,[0 5]);
        t.verifyEqual(host.Axes.YAxis(2).Limits,[0 50]);
        t.verifyEmpty(commits);
        button = findall(dialog,'Type','uibutton','Text',action);
        button.ButtonPushedFcn(button,[]);
        t.verifyEqual(string(host.Axes.YAxisLocation),"right");
        if action == "Cancel"
            t.verifyEqual(host.getAxesSettings(),opening);
            t.verifyEqual(host.Axes.YAxis(1).Limits,[0 6]);
            t.verifyEqual(host.Axes.YAxis(2).Limits,[0 60]);
            t.verifyEqual(vertcat(host.Axes.YAxis.Color),content.yAxisDefaultColors());
        end
    end
    t.assertNumElements(commits,1);
    saved = commits{1}.Settings;
    t.verifyEqual(saved,host.getAxesSettings());
    t.verifyEqual(saved.AxesView.LeftYColor,[0.6 0.1 0.2]);
    t.verifyEqual(saved.AxesView.RightYColor,[0.3 0.7 0.2]);
    host.applyAxesSettings(opening);
    host.applyAxesSettings(jsondecode(jsonencode(saved)));
    t.verifyEqual(host.getAxesSettings(),saved);
    t.verifyNumElements(commits,1);

    function committed(~,data)
    %COMMITTED Record an accepted snapshot for comparison.
        commits{end+1} = data;
    end

    function change(label,value)
    %CHANGE Edit one enabled numeric bound through the native callback.
        field = control(label);
        field.Value = value;
        field.ValueChangedFcn(field,[]);
    end

    function changeColor(label,color)
    %CHANGECOLOR Select Custom and apply an explicit ruler color.
        grid = control(label);
        picker = findall(grid,'Type','uicolorpicker');
        mode = findall(grid,'Type','uidropdown');
        mode.Value = 'custom';
        mode.ValueChangedFcn(mode,[]);
        picker.Value = color;
        picker.ValueChangedFcn(picker,[]);
    end

    function result = control(label)
    %CONTROL Find the editor adjacent to the labeled row.
        caption = findall(dialog,'Type','uilabel','Text',label);
        siblings = allchild(caption.Parent);
        result = siblings(arrayfun(@(item) item ~= caption ...
            && isequal(item.Layout.Row,caption.Layout.Row),siblings));
    end
end

function testSharedViolinViewKeepsCategoryTicks(t)
    host=t.TestData.A; renderer=t.TestData.Violin;
    renderer.setStyle(matlabx.ui.axes.plot.ViolinStyle(XLim=[0.5 2.5]));
    host.mount(renderer);
    host.setAxesView(XLim="auto",YTickInterval=2);
    t.verifyEqual(host.Axes.XLim,[0 3]);
    t.verifyEqual(host.Axes.XTick,[1 2]);
    t.verifyError(@() host.setAxesView(XTickInterval=1), ...
        'matlabx:ui:axes:UnsupportedAxesSetting');
    host.setAxesView(XLim=[]);
    t.verifyEqual(host.Axes.XLim,[0.5 2.5]);
end

function testClearRestoresHostAxesBaseline(t)
    a=t.TestData.A; v=t.TestData.Violin;
    foreground=[0.2 0.4 0.6];

    a.mount(v);
    a.ForegroundColor=foreground;
    drawnow;

    a.Axes.XAxis.Visible='off';
    a.Axes.YAxis.Visible='off';
    a.Axes.ZAxis.Visible='on';
    a.Axes.XColor='none';
    a.Axes.YColor='none';
    a.Axes.ZColor='none';
    a.Axes.ColorOrderIndex=4;

    a.clear();

    t.verifyEqual(string(a.Axes.XAxis.Visible),"on");
    t.verifyEqual(string(a.Axes.YAxis.Visible),"on");
    t.verifyEqual(string(a.Axes.ZAxis.Visible),"off");
    t.verifyEqual(a.Axes.XColor,foreground);
    t.verifyEqual(a.Axes.YColor,foreground);
    t.verifyEqual(a.Axes.ZColor,foreground);
    t.verifyEqual(a.Axes.XLabel.Color,foreground);
    t.verifyEqual(a.Axes.YLabel.Color,foreground);
    t.verifyEqual(a.Axes.ZLabel.Color,foreground);
    t.verifyEqual(a.Axes.Title.Color,foreground);
    t.verifyEqual(a.Axes.Subtitle.Color,foreground);
    t.verifyEqual(a.Axes.ColorOrderIndex,1);
end

function testLowLevelHullAndColor(t)
    ax=t.TestData.A.Axes;
    p=matlabx.ui.axes.plot.Scatter(ax,'HullVisible','off');
    cleanup=onCleanup(@() delete(p)); %#ok<NASGU>
    for values = {[1 1],[1 2 3],[NaN Inf 2]}
        p.HullVisible='off';
        p.XData=values{1}; p.YData=values{1};
        p.HullVisible='on';
        hull=findobj(ax,'Type','patch');
        t.verifyTrue(all(isnan(hull.XData)));
    end
    p.CData=[1 0 0]; t.verifyEqual(p.CData,[1 0 0]);
end

function testPointColorsAndResizingGroups(t)
    a=t.TestData.A; s=t.TestData.Scatter; v=t.TestData.Violin;
    s.setData(matlabx.ui.axes.plot.ScatterData( ...
        XData={1:4},YData={1:4},SeriesNames="Group",CData={[0.1 0.2 0.3 0.4]}));
    a.mount(s);
    points=findobj(a.Axes,'Type','scatter');
    t.verifyEqual(points.CData(:),[0.1;0.2;0.3;0.4]);
    a.mount(v);
    v.setData(matlabx.ui.axes.plot.ViolinData( ...
        Values={[]},SeriesNames="Empty",CData={[]}));
    drawnow;
    means=findobj(a.Axes,'Tag','ViolinCentralStatistic');
    t.verifyNumElements(means,1);
    t.verifyTrue(all(isnan(means.YData)));
    v.setData(matlabx.ui.axes.plot.ViolinData( ...
        Values={},SeriesNames=strings(0,1),CData={}));
    t.verifyEmpty(a.Axes.Children);
end

function testScatterMarkerAppearance(t)
    host=t.TestData.A; renderer=t.TestData.Scatter;
    renderer.setStyle(matlabx.ui.axes.plot.ScatterStyle( ...
        MarkerLineWidth=1.75,MarkerFaceColorMode="Custom", ...
        MarkerFaceColor=[0.8 0.2 0.1],MarkerEdgeColorMode="CData"));
    host.mount(renderer);
    points=findobj(host.Axes,'Type','scatter');
    t.verifyEqual(points.LineWidth,1.75);
    t.verifyEqual(points.MarkerFaceColor,[0.8 0.2 0.1]);
    t.verifyEqual(string(points.MarkerEdgeColor),"flat");
end

function testRoutedDataTips(t)
    host=t.TestData.A;
    t.TestData.Scatter.setStyle(matlabx.ui.axes.plot.ScatterStyle( ...
        DataTipFormat="%.3g"));
    host.mount(t.TestData.Scatter);
    points=findobj(host.Axes,'Type','scatter');
    labels=string({points(1).DataTipTemplate.DataTipRows.Label});
    t.verifyEqual(labels,["Series","X","Y"]);
    formats=string({points(1).DataTipTemplate.DataTipRows.Format});
    t.verifyTrue(all(formats(ismember(labels,["X","Y"])) == "%.3g"));
    event=matlabx.ui.interaction.HubEvent( ...
        t.TestData.Figure,points(1),"Down",[]);
    t.verifyTrue(host.matches(event));
    host.onDown(event);
    t.verifyTrue(event.Handled);
    t.verifyNumElements(findall(points(1),'Type','datatip'),1);

    host.mount(t.TestData.Violin);
    points=findobj(host.Axes,'Type','scatter','Tag','');
    labels=string({points(1).DataTipTemplate.DataTipRows.Label});
    t.verifyEqual(labels,["Series","Value"]);
    marker=findobj(host.Axes,'Tag','ViolinCentralStatistic');
    event=matlabx.ui.interaction.HubEvent( ...
        t.TestData.Figure,marker(1),"Down",[]);
    host.onDown(event);
    t.verifyTrue(event.Handled);
    summaryTip=findall(marker(1),'Type','datatip');
    t.verifyNumElements(summaryTip,1);
    t.verifyEqual(summaryTip.DataIndex,2);

    % The entire summary line represents DataIndex 2. Repeated clicks should
    % toggle that retained tip rather than creating identical tips forever.
    event=matlabx.ui.interaction.HubEvent( ...
        t.TestData.Figure,marker(1),"Down",[]);
    host.onDown(event);
    t.verifyEmpty(findall(marker(1),'Type','datatip'));
    event=matlabx.ui.interaction.HubEvent( ...
        t.TestData.Figure,marker(1),"Down",[]);
    host.onDown(event);
    t.verifyNumElements(findall(marker(1),'Type','datatip'),1);

    % Hub hit testing may return internal opaque data-tip objects. Any target
    % outside the ordinary graphics hierarchy must simply fail to match.
    event=matlabx.ui.interaction.HubEvent( ...
        t.TestData.Figure,struct("Internal",true),"Up",[]);
    t.verifyFalse(host.matches(event));
end

function testDataOwnedDataTipTemplates(t)
    host=t.TestData.A;
    scatterRenderer=t.TestData.Scatter;
    scatterRenderer.setData(matlabx.ui.axes.plot.ScatterData( ...
        XData={1:4},YData={[2 4 3 5]},SeriesNames="Samples",CData={[1 0 0]}, ...
        DataTipCells={{{"Point","Response"},{"P"+(1:4),[2 4 3 5]}, ...
        {"","%.1f"}}}));
    host.mount(scatterRenderer);
    points=findobj(host.Axes,'Type','scatter','Tag','');
    labels=string({points.DataTipTemplate.DataTipRows.Label});
    t.verifyEqual(labels,["Point","Response"]);
    formats=string({points.DataTipTemplate.DataTipRows.Format});
    t.verifyEqual(formats(labels == "Response"),"%.1f");

    violinRenderer=t.TestData.Violin;
    violinRenderer.setData(matlabx.ui.axes.plot.ViolinData( ...
        Values={[1 2 3 4]},SeriesNames="Control",CData={[0 0 1]}, ...
        DataTipCells={{{"Sample","Measurement"},{"S"+(1:4),[1 2 3 4]}, ...
        {"","%.3f"}}}, ...
        SummaryDataTipCells={{{"Condition","Score"},{"Control",0.875}, ...
        {"","%.1f"}}}));
    host.mount(violinRenderer);
    points=findobj(host.Axes,'Type','scatter','Tag','');
    summary=findobj(host.Axes,'Tag','ViolinCentralStatistic');
    t.verifyEqual(string({points.DataTipTemplate.DataTipRows.Label}), ...
        ["Sample","Measurement"]);
    t.verifyEqual(string({summary.DataTipTemplate.DataTipRows.Label}), ...
        ["Condition","Score"]);
    pointFormats=string({points.DataTipTemplate.DataTipRows.Format});
    summaryFormats=string({summary.DataTipTemplate.DataTipRows.Format});
    t.verifyEqual(pointFormats(2),"%.3f");
    t.verifyEqual(summaryFormats(2),"%.1f");

    % Empty template entries request renderer-generated defaults and must
    % clear custom templates retained by reused low-level plot objects.
    violinRenderer.setData(matlabx.ui.axes.plot.ViolinData( ...
        Values={[5 6 7]},SeriesNames="Updated",CData={[0 1 0]}));
    t.verifyEqual(string({points.DataTipTemplate.DataTipRows.Label}), ...
        ["Series","Value"]);
    summaryLabels=string({summary.DataTipTemplate.DataTipRows.Label});
    t.verifyTrue(all(ismember(["Series","n","Mean","SD","Max","Min"], ...
        summaryLabels)));
end

function testHoverDataTipsAreTemporaryAndClicksAreRetained(t)
    host=t.TestData.A;
    host.mount(t.TestData.Scatter);
    points=findobj(host.Axes,'Type','scatter');

    moveEvent=matlabx.ui.interaction.HubEvent( ...
        t.TestData.Figure,points(1),"Move",[]);
    host.onMove(moveEvent);
    hoverTip=findall(points(1),'Type','datatip');
    t.verifyNumElements(hoverTip,1);
    host.onMove(moveEvent);
    t.verifyEqual(findall(points(1),'Type','datatip'),hoverTip);

    leaveEvent=matlabx.ui.interaction.HubEvent( ...
        t.TestData.Figure,points(1),"Leave",[]);
    host.onLeave(leaveEvent);
    t.verifyEmpty(findall(points(1),'Type','datatip'));

    % Clicking while a preview is visible replaces it with one retained tip.
    host.onMove(moveEvent);
    clickEvent=matlabx.ui.interaction.HubEvent( ...
        t.TestData.Figure,points(1),"Down",[]);
    host.onDown(clickEvent);
    host.onLeave(leaveEvent);
    t.verifyTrue(clickEvent.Handled);
    t.verifyNumElements(findall(points(1),'Type','datatip'),1);

    host.mount(t.TestData.Violin);
    marker=findobj(host.Axes,'Tag','ViolinCentralStatistic');
    normalLineWidth=marker(1).LineWidth;
    moveEvent=matlabx.ui.interaction.HubEvent( ...
        t.TestData.Figure,marker(1),"Move",[]);
    leaveEvent=matlabx.ui.interaction.HubEvent( ...
        t.TestData.Figure,marker(1),"Leave",[]);
    host.onMove(moveEvent);
    t.verifyNumElements(findall(marker(1),'Type','datatip'),1);
    t.verifyEqual(marker(1).LineWidth,normalLineWidth+1);
    host.onLeave(leaveEvent);
    t.verifyEmpty(findall(marker(1),'Type','datatip'));
    t.verifyEqual(marker(1).LineWidth,normalLineWidth);
end

function testViolinSummaryStatistics(t)
    host=t.TestData.A; renderer=t.TestData.Violin;
    values=[1 2 3 4 20];
    renderer.update(matlabx.ui.axes.plot.ViolinData( ...
        Values={values},SeriesNames="Group",CData={[0 0 1]}), ...
        matlabx.ui.axes.plot.ViolinStyle( ...
        CentralStatistic="median",ErrorStatistic="iqr", ...
        MarkerLineWidth=1.5,MarkerEdgeAlpha=0.4, ...
        MarkerFaceColorMode="Custom",MarkerFaceColor=[0.8 0.2 0.1], ...
        MarkerEdgeColorMode="CData", ...
        ViolinLineWidth=1.75,ViolinEdgeAlpha=0.35, ...
        ErrorBarsLineWidth=2,CentralStatLineWidth=1.25));
    host.mount(renderer);
    marker=findobj(host.Axes,'Tag','ViolinCentralStatistic');
    t.verifyEqual(string(marker.Visible),"on");
    t.verifyEqual(string(marker.HitTest),"on");
    t.verifyEqual(lower(string(marker.PickableParts)),"visible");

    marker=findobj(host.Axes,'Tag','ViolinCentralStatistic');
    bars=findobj(host.Axes,'Tag','ViolinErrorBars');
    bounds=prctile(values,[25 75]);
    t.verifyEqual(marker.YData,repmat(median(values),1,3));
    t.verifyEqual(sort(unique(bars.YData(isfinite(bars.YData)))), ...
        sort(bounds(:)));
    labels=string({marker.DataTipTemplate.DataTipRows.Label});
    t.verifyTrue(all(ismember(["Median","Q1","Q3"],labels)));
    points=findobj(host.Axes,'Type','scatter','Tag','');
    outlines=findobj(host.Axes,'Type','patch','Tag','');
    t.verifyEqual(points.LineWidth,1.5);
    t.verifyEqual(points.MarkerEdgeAlpha,0.4);
    t.verifyEqual(points.MarkerFaceColor,[0.8 0.2 0.1]);
    t.verifyEqual(string(points.MarkerEdgeColor),"flat");
    t.verifyEqual(outlines.LineWidth,1.75);
    t.verifyEqual(outlines.EdgeAlpha,0.35);
    t.verifyEqual(bars.LineWidth,2);
    t.verifyEqual(marker.LineWidth,1.25);

    renderer.setStyle(matlabx.ui.axes.plot.ViolinStyle( ...
        CentralStatistic="mean",ErrorStatistic="sem"));
    center=mean(values);
    sem=std(values)/sqrt(numel(values));
    t.verifyEqual(marker.YData,repmat(center,1,3));
    t.verifyEqual(sort(unique(bars.YData(isfinite(bars.YData)))), ...
        sort([center-sem;center+sem]),'AbsTol',1e-12);
    labels=string({marker.DataTipTemplate.DataTipRows.Label});
    t.verifyTrue(all(ismember(["Mean","SEM"],labels)));
end

function testFigureDeletionAndRemount(t)
    s=t.TestData.Scatter; v=t.TestData.Violin;
    t.TestData.A.mount(s); t.TestData.B.mount(v);
    points=findobj(t.TestData.A.Axes,'Type','scatter');
    means=findobj(t.TestData.B.Axes,'Tag','ViolinCentralStatistic');
    delete(t.TestData.Figure);
    t.verifyEmpty(s.Host); t.verifyEmpty(v.Host);
    t.verifyTrue(all(isvalid([points;means])));
    f=uifigure('Visible','off');
    cleanup=onCleanup(@() delete(f)); %#ok<NASGU>
    host=matlabx.ui.axes.PlotAxes(f);
    host.mount(s);
    t.verifyEqual(points.Parent,host.Axes);
    host.mount(v);
    t.verifyEqual(means(1).Parent,host.Axes);
end

function testStandaloneViolinPrimitives(t)
    a=t.TestData.A.Axes; b=t.TestData.B.Axes;
    p=matlabx.ui.axes.plot.Violin(a,XData=[1 1 1 1],YData=[2 4 6 8], ...
        CData=[0.1 0.2 0.3 0.4],ErrorBarsVisible='off');
    cleanup=onCleanup(@() delete(p)); %#ok<NASGU>
    graphics=a.Children;
    t.verifyNumElements(graphics,4);
    t.verifyEqual(p.CData(:),[0.1;0.2;0.3;0.4]);
    meanMarker=findobj(a,'Tag','ViolinCentralStatistic');
    t.verifyEqual(string(meanMarker.Visible),"off");
    p.SummaryDataTipCell={{"Group","Custom score"},{"Demo",0.92}};
    t.verifyEqual(string(p.SummaryDataTipCell{1}),["Group","Custom score"]);
    p.setData([1 1 1 1],[3 5 7 9],[0.1 0.2 0.3 0.4]);
    t.verifyEqual(string(p.SummaryDataTipCell{1}),["Group","Custom score"]);
    p.SummaryDataTipCell={{},{}};
    labels=string(p.SummaryDataTipCell{1});
    t.verifyTrue(all(ismember(["Series","n","Mean","SD","Max","Min"],labels)));
    summaryRows=meanMarker.DataTipTemplate.DataTipRows;
    summaryFormats=string({summaryRows.Format});
    t.verifyEqual(summaryFormats(labels == "n"),"%d");
    t.verifyTrue(all(summaryFormats(ismember(labels,["Mean","SD","Max","Min"])) == "%.2f"));
    p.DataTipFormat="%.3g";
    summaryRows=meanMarker.DataTipTemplate.DataTipRows;
    summaryFormats=string({summaryRows.Format});
    t.verifyTrue(all(summaryFormats(ismember(labels,["Mean","SD","Max","Min"])) == "%.3g"));
    p.Parent=b;
    t.verifyEqual(p.Parent,b);
    for h=graphics'
        t.verifyEqual(h.Parent,b);
    end
    p.PointsVisible='off'; p.ViolinOutlinesVisible='off';
    p.Parent=[];
    t.verifyEmpty(p.Parent);
    for h=graphics'
        t.verifyEmpty(h.Parent);
        t.verifyEqual(string(h.Visible),"off");
    end
end

function testStandaloneScatterParent(t)
    a=t.TestData.A.Axes; b=t.TestData.B.Axes;
    p=matlabx.ui.axes.plot.Scatter(a,XData=[1 2 3],YData=[3 1 2], ...
        CData=[0.2 0.5 0.8]);
    cleanup=onCleanup(@() delete(p)); %#ok<NASGU>
    graphics=a.Children;
    t.verifyNumElements(graphics,2);
    t.verifyEqual(p.Parent,a);

    p.DataTipCell={{"First","Second","Third"},{1:3,4:6,7:9}};
    t.verifyEqual(string(p.DataTipCell{1}),["First","Second","Third"]);
    points=findobj(a,'Type','scatter');
    pointRows=points.DataTipTemplate.DataTipRows;
    t.verifyTrue(all(string({pointRows.Format}) == "%.2f"));
    p.DataTipFormat="%.3g";
    pointRows=points.DataTipTemplate.DataTipRows;
    t.verifyTrue(all(string({pointRows.Format}) == "%.3g"));
    p.DataTipCell={{"Only"},{1:3}};
    t.verifyEqual(string(p.DataTipCell{1}),"Only");
    p.DataTipCell={{},{}};
    t.verifyEqual(string(p.DataTipCell{1}),["X","Y"]);

    p.Parent=b;
    t.verifyEqual(p.Parent,b);
    for h=graphics'
        t.verifyEqual(h.Parent,b);
    end

    p.Parent=[];
    t.verifyEmpty(p.Parent);
    for h=graphics'
        t.verifyEmpty(h.Parent);
    end
end

function setManualModeWithoutLimits(style)
    style.XLimMode="manual";
end

function count = countMenuItems(host,label)
    items=findall(host.Axes.ContextMenu,'Type','uimenu');
    if isempty(items)
        count=0;
    else
        count=sum(string({items.Text}) == string(label));
    end
end

function deleteFileIfPresent(filename)
    if isfile(filename), delete(filename); end
end
