function showGroupSummary(groupNames,measurementName,series,style)
%SHOWGROUPSUMMARY Display and export descriptive statistics for a swarm plot.

    % The renderer uses NaN placeholders for groups with no plotted points.
    plotted = find(cellfun(@(values) any(isfinite(values)),series));
    group = reshape(groupNames(plotted),[],1);
    measurement = repmat(string(measurementName),numel(plotted),1);
    stats = NaN(numel(plotted),8);

    for row = 1:numel(plotted)
        values = double(series{plotted(row)});
        values = values(isfinite(values));
        n = numel(values);
        sampleSD = NaN;
        if n > 1
            sampleSD = std(values);
        end
        quartiles = prctile(values,[25 75]);
        stats(row,:) = [n,mean(values),median(values),sampleSD, ...
            min(values),quartiles,max(values)];
    end

    data = [table(group,measurement,VariableNames=["Group","Measurement"]), ...
        array2table(stats,VariableNames=["N","Mean","Median","SD","Min","Q1","Q3","Max"])];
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
    copy = uibutton(buttons,Text="Copy",ButtonPushedFcn=@(~,~) copySummary(fig,data));
    copy.Layout.Column = 2;
    export = uibutton(buttons,Text="Export",ButtonPushedFcn=@(~,~) exportSummary(fig,data));
    export.Layout.Column = 3;
    oops.app.styleControls(ancestor(buttons,'figure'),style);
    oops.app.styleDialogButtons(buttons,export,style);
    oops.app.centerDialog(fig);
    fig.Visible = "on";
end

function copySummary(fig,data)
    % Quote text fields with delimiters so they remain one cell when pasted.
    quote = string(char(34));
    tab = string(char(9));
    labels = [data.Group,data.Measurement];
    quoted = contains(labels,[tab,string(newline),string(char(13)),quote]);
    labels(quoted) = quote + replace(labels(quoted),quote,quote+quote) + quote;

    values = data{:,3:end};
    numbers = reshape(compose("%.17g",values(:)),size(values));
    numbers(isnan(values)) = "";
    cells = [string(data.Properties.VariableNames);labels,numbers];
    try
        clipboard('copy',char(join(join(cells,tab,2),string(newline),1)));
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
