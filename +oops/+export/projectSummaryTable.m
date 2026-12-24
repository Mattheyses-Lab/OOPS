% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function T = projectSummaryTable(project)
%PROJECTSUMMARYTABLE Build one-row project identity and count summary.
% Group handles in project order. Their images supply all counts below.
groups = project.Groups;
% Number of images across all groups, regardless of active or checked state.
imageCount = sum(arrayfun(@(group) numel(group.Images),groups));
% Running totals for segmented objects and imported auxiliary assignments.
objectCount = 0; auxiliaryCount = 0;
for group = reshape(groups,1,[])
    objectCount = objectCount+sum(arrayfun(@(image) numel(image.Objects),group.Images));
    auxiliaryCount = auxiliaryCount+sum(arrayfun( ...
        @(image) numel(image.AuxiliaryChannels),group.Images));
end
T = table(project.Name,project.ID,project.Version,project.SchemaVersion, ...
    string(project.SourcePath),numel(groups),imageCount,objectCount, ...
    numel(project.Calibrations),numel(project.Channels.Channels), ...
    numel(project.Labels.labels()),auxiliaryCount, ...
    'VariableNames',{'Project name','Project ID','OOPS version','Project schema', ...
    'Project file','Group count','Image count','Object count', ...
    'Calibration count','Channel count','Label count','Auxiliary assignment count'});
end
