function [data,tsv] = groupSummaryData(groupNames,measurementName,series)
%GROUPSUMMARYDATA Collect descriptive statistics and tab-delimited clipboard text.
    % The renderer uses NaN placeholders for groups with no plotted points.
    plotted = find(cellfun(@(values) any(isfinite(values)),series));
    group = reshape(string(groupNames(plotted)),[],1);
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
    if nargout < 2, return; end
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
    tsv = join(join(cells,tab,2),string(newline),1);
end
