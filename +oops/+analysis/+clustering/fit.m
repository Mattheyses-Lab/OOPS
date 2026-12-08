function result = fit(values,objectIDs,options,progress)
%FIT Prepare features, fit candidate partitions, and retain the scored winner.
% Each eligible object has equal weight. Future image/group balancing should
% consider weights consistently in feature scaling, fitting, and model selection.

    eligible = all(isfinite(values),2);
    raw = double(values(eligible,:));
    if size(raw,1) < 2
        error('oops:clustering:TooFewObjects','At least two complete objects are required.');
    end

    varying = any(raw ~= raw(1,:),1);
    if ~any(varying)
        error('oops:clustering:ConstantFeatures','All chosen measurements are constant.');
    end
    x = raw(:,varying);
    center = zeros(1,size(x,2));
    scale = ones(1,size(x,2));
    switch options.Scaling
        case "Z-score"
            center = mean(x,1);
            scale = std(x,0,1);
        case "Robust"
            center = median(x,1);
            scale = diff(prctile(x,[25 75],1),1,1);
            % A zero IQR can occur even when some values differ.
            fallback = scale == 0;
            scale(fallback) = std(x(:,fallback),0,1);
    end
    x = (x-center)./scale;

    maxK = size(unique(x,'rows'),1);
    if options.Mode == "Auto"
        candidates = 2:min([options.K,maxK,size(x,1)-1]);
        if isempty(candidates)
            error('oops:clustering:NoCandidates', ...
                'Automatic k requires at least three complete objects and two distinct rows.');
        end
    else
        if options.K > maxK
            error('oops:clustering:TooManyClusters', ...
                'Choose k no greater than the number of distinct complete rows (%d).',maxK);
        end
        candidates = options.K;
    end

    scores = NaN(numel(candidates),1);
    bestScore = -Inf;
    assignments = [];
    for i = 1:numel(candidates)
        k = candidates(i);
        if ~progress(i-1,numel(candidates),k)
            result = [];
            return;
        end
        [idx,centers] = fitCandidate(x,k,options);
        if k > 1 && k < size(x,1)
            scores(i) = mean(silhouette(x,idx,options.Distance));
        end
        if options.Mode == "Manual" || scores(i) > bestScore
            bestScore = scores(i);
            assignments = idx;
            bestCenters = centers;
        end
    end

    if ~progress(numel(candidates),numel(candidates),candidates(end))
        result = [];
        return;
    end
    if isempty(assignments)
        error('oops:clustering:InvalidScores','No candidate produced a usable silhouette score.');
    end

    % Keep cluster numbering stable in feature order, including one-variable fits.
    [centers,order] = sortrows(bestCenters);
    ranks = zeros(numel(order),1);
    ranks(order) = 1:numel(order);
    result = struct('ObjectIDs',objectIDs(eligible),'Assignments',ranks(assignments), ...
        'K',numel(order),'Eligible',eligible,'RawValues',raw, ...
        'RetainedFeatures',varying,'Center',center,'Scale',scale,'Centroids',centers, ...
        'Options',options,'Scores',table(candidates(:),scores, ...
        VariableNames=["K","Mean silhouette"]));
end

function [idx,centers] = fitCandidate(values,k,options)
%FITCANDIDATE Scope RNG changes to the fit, leaving UI callbacks outside it.
    state = rng;
    restore = onCleanup(@() rng(state));
    rng(options.Seed,'twister');
    [idx,centers] = kmeans(values,k,Distance=options.Distance, ...
        Replicates=options.Replicates,EmptyAction="singleton");
end
