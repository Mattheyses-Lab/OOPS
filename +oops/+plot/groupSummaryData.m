function [data,tsv] = groupSummaryData(groupNames,measurementName,series)
%GROUPSUMMARYDATA Collect descriptive statistics and tab-delimited clipboard text.
    % The renderer uses NaN placeholders for groups with no plotted points.
    % Indices of groups contributing at least one finite measurement.
    plotted = find(cellfun(@(values) any(isfinite(values)),series));
    % Group captions aligned to the output rows.
    group = reshape(string(groupNames(plotted)),[],1);
    % The plotted measurement name repeated for each group.
    measurement = repmat(string(measurementName),numel(plotted),1);
    % Numeric columns in the order N, mean, median, SD, minimum, Q1, Q3, maximum.
    stats = NaN(numel(plotted),8);

    for row = 1:numel(plotted)
        % Finite measurements from the plotted trace for this group.
        values = double(series{plotted(row)});
        values = values(isfinite(values));
        % Sample count after removing nonfinite entries.
        n = numel(values);
        % Sample standard deviation, left undefined when the group has one point.
        sampleSD = NaN;
        if n > 1
            sampleSD = std(values);
        end
        % 25th and 75th percentiles of the finite measurements.
        quartiles = prctile(values,[25 75]);
        stats(row,:) = [n,mean(values),median(values),sampleSD, ...
            min(values),quartiles,max(values)];
    end

    data = [table(group,measurement,VariableNames=["Group","Measurement"]), ...
        array2table(stats,VariableNames=["N","Mean","Median","SD","Min","Q1","Q3","Max"])];
    if nargout < 2, return; end
    % Quote text fields with delimiters so they remain one cell when pasted.
    % Double quote used to enclose cells and escape quotes in their text.
    quote = string(char(34));
    % Field delimiter used by the clipboard representation.
    tab = string(char(9));
    % Text columns copied to the clipboard before numeric columns.
    labels = [data.Group,data.Measurement];
    % Mask of text cells requiring quotes because they contain a delimiter, line break, or quote.
    quoted = contains(labels,[tab,string(newline),string(char(13)),quote]);
    labels(quoted) = quote + replace(labels(quoted),quote,quote+quote) + quote;

    % Numeric portion of the result table in its displayed column order.
    values = data{:,3:end};
    % Clipboard strings with enough digits to preserve double precision.
    numbers = reshape(compose("%.17g",values(:)),size(values));
    numbers(isnan(values)) = "";
    % Complete grid of clipboard cells with headers in the first row.
    cells = [string(data.Properties.VariableNames);labels,numbers];
    tsv = join(join(cells,tab,2),string(newline),1);
end
