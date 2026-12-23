function openObjectPlot(object,kind,settings,parent,style)
%OPENOBJECTPLOT Configure and display a standalone object fit or midline scan.

if nargin < 5, style = oops.config.GUIStyle(); end

if kind == "Scan" && ~oops.analysis.hasUsableMidline(object.Midline)
    message = "Midline scan unavailable for "+object.Name+": no usable midline.";
    oops.Log.WARN(message);
    uialert(parent,message,"Midline scan unavailable",Icon="warning", ...
        CloseFcn=@(~,~) oops.app.focusWindow(parent));
    return;
end

options = oops.app.withDialogFocus(parent,@oops.app.objectPlotDialog,kind,settings.toStruct(),style);
if isempty(options), return; end

if kind == "Fit"
    data = oops.analysis.objectIntensityFit(object);
    renderer = oops.plot.ObjectIntensityFitRenderer(data,options);
    title = "Intensity fit";
else
    [sources,definitions] = oops.analysis.midlineSources(object.Parent,options);
    if isempty(sources)
        error('oops:plot:MissingScanData','No auxiliary channels are assigned to this image.');
    end
    [distance,profiles] = oops.analysis.objectMidlineScan(object,sources,options);
    style = options;
    style.BackgroundColor = [1 1 1];
    style.ForegroundColor = [0 0 0];
    renderer = oops.plot.ObjectMidlineScanRenderer(distance,profiles,sources,style,definitions);
    title = "Midline scan";
end

fig = uifigure('Theme',style.MATLABTheme,'Name',char(title+" — "+object.Name),'Visible','off', ...
    'Position',[100 100 650 350],'Color',style.DialogBackgroundColor);
% PlotAxes detaches content on teardown. The standalone figure owns it.
fig.CloseRequestFcn = @(src,~) oops.app.withDialogFocus(parent,@delete,src);
fig.DeleteFcn = @(~,~) delete(renderer);
try
    grid = uigridlayout(fig,[1 1],'Padding',0,'BackgroundColor',style.DialogContentBackgroundColor);
    host = matlabx.ui.axes.PlotAxes(grid);
    host.mount(renderer);
    settings.fromStruct(options);
    oops.app.centerDialog(fig);
    fig.Visible = 'on';
catch ME
    delete(fig);
    rethrow(ME);
end
end
