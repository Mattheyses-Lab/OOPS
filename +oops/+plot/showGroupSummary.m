function showGroupSummary(groupNames,measurementName,series,style)
%SHOWGROUPSUMMARY Display and export descriptive statistics for a swarm plot.

    [data,tsv] = oops.plot.groupSummaryData(groupNames,measurementName,series);
    title = "Swarmplot summary statistics";
    if isempty(data)
        title = title + " — No plotted points";
    end
    fig = uifigure(Theme=style.MATLABTheme,Name=title,Position=[100 100 900 400],Visible="off",Color=style.DialogBackgroundColor);
    layout = uigridlayout(fig,[2 1],RowHeight={'1x',24},Padding=5,RowSpacing=5, ...
        BackgroundColor=style.DialogBackgroundColor);
    uitable(layout,Data=data,RowName={},ColumnWidth="auto", ...
        BackgroundColor=style.DialogContentBackgroundColor);
    buttons = uigridlayout(layout,[1 3], ...
        ColumnWidth={'1x',80,80},Padding=0,ColumnSpacing=5,BackgroundColor=style.DialogBackgroundColor);
    copy = uibutton(buttons,Text="Copy",ButtonPushedFcn=@(~,~) copySummary(fig,tsv));
    copy.Layout.Column = 2;
    export = uibutton(buttons,Text="Export",ButtonPushedFcn=@(~,~) exportSummary(fig,data));
    export.Layout.Column = 3;
    oops.app.styleControls(ancestor(buttons,'figure'),style);
    oops.app.styleDialogButtons(buttons,export,style);
    oops.app.centerDialog(fig);
    fig.Visible = "on";
end

function copySummary(fig,tsv)
    try
        clipboard('copy',char(tsv));
    catch exception
        uialert(fig,exception.message,"Copy failed");
    end
end

function exportSummary(fig,data)
    [file,folder] = uiputfile({'*.xlsx','Excel workbook (*.xlsx)'}, ...
        'Export swarmplot summary','swarmplot-summary.xlsx');
    if isequal(file,0)
        return
    end

    try
        writetable(data,fullfile(folder,file),WriteMode="replacefile");
    catch exception
        uialert(fig,exception.message,"Export failed");
    end
end
