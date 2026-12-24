% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function status = cacheStatus(project)
%CACHESTATUS Describe disposable buffers and resident model analysis arrays.

arguments
    project (1,1) oops.model.Project
end

% Flatten project membership while preserving group identity for display.
% Group name for each image row in the status table.
groups = strings(0,1);
% Image handles in the same order as the group-name column.
images = oops.model.Image.empty(0,1);

for group = reshape(project.Groups,1,[])
    images = [images;group.Images]; %#ok<AGROW>
    groups = [groups;repmat(group.Name,numel(group.Images),1)]; %#ok<AGROW>
end

% Number of image rows in the status table.
n = numel(images);
% Image names displayed alongside the owning group names.
Image = strings(n,1);
% Flags indicating whether each input stack is resident.
RawLoaded = false(n,1);
% Resident input stack memory by image in mebibytes.
RawMiB = zeros(n,1);
% Flags indicating whether each image has a cached corrected stack.
CorrectedCached = false(n,1);
% Corrected stack cache size by image in mebibytes.
CorrectedMiB = zeros(n,1);
% Memory used by each averaged intensity plane.
AverageMiB = zeros(n,1);
% Memory used by each enhanced segmentation input plane.
EnhancedMiB = zeros(n,1);
% Memory used by each segmentation mask.
MaskMiB = zeros(n,1);
% Memory used by each order plane.
OrderMiB = zeros(n,1);
% Memory used by each azimuth plane.
AzimuthMiB = zeros(n,1);
% Number of distinct resident auxiliary sources linked to each image.
AuxiliarySourcesLoaded = zeros(n,1);
% Resident auxiliary memory attributed to each image.
AuxiliaryMiB = zeros(n,1);
% Distinct loaded source handles across the project. Shared files contribute once to the project total.
loadedAuxiliary = matlabx.image.Image5D.empty(0,1);
% Project-wide auxiliary memory after deduplicating shared handles.
auxiliaryProjectMiB = 0;

% Inspect each image without loading any source or reconstructing any output.
for k = 1:n
    image = images(k);
    Image(k) = image.Name;
    RawLoaded(k) = image.IsLoaded;

    if RawLoaded(k)
        RawMiB(k) = oops.runtime.CacheManager.imageBytes(image.Input)/(1024^2);
    end

    CorrectedCached(k) = project.CacheManager.hasCorrected(image.ID);
    CorrectedMiB(k) = project.CacheManager.correctedBytes(image.ID)/(1024^2);

    if isfield(image.Results,'AverageIntensity')
        AverageMiB(k) = arrayMiB(image.Results.AverageIntensity);
    end

    if isfield(image.Results,'Segmentation') && ...
            isfield(image.Results.Segmentation,'Enhanced')
        EnhancedMiB(k) = arrayMiB(image.Results.Segmentation.Enhanced);
    end

    MaskMiB(k) = arrayMiB(image.Mask);
    OrderMiB(k) = arrayMiB(image.Order);
    AzimuthMiB(k) = arrayMiB(image.Azimuth);

    % Multiple channels can reference one resident image source.
    % Distinct resident auxiliary sources counted for the current image.
    loadedForImage = matlabx.image.Image5D.empty(0,1);
    for assignment = reshape(image.AuxiliaryChannels,1,[])
        input = assignment.Input;
        if ~input.IsLoaded || any(loadedForImage == input), continue; end
        loadedForImage(end+1,1) = input; %#ok<AGROW>
        % Resident memory for the current auxiliary source, converted to mebibytes.
        bytesMiB = oops.runtime.CacheManager.imageBytes(input)/(1024^2);
        AuxiliaryMiB(k) = AuxiliaryMiB(k)+bytesMiB;
        if ~any(loadedAuxiliary == input)
            loadedAuxiliary(end+1,1) = input; %#ok<AGROW>
            auxiliaryProjectMiB = auxiliaryProjectMiB+bytesMiB;
        end
    end
    AuxiliarySourcesLoaded(k) = numel(loadedForImage);
end

% Sum of the displayed memory categories for each image.
TotalMiB = RawMiB+CorrectedMiB+AverageMiB+EnhancedMiB+MaskMiB+ ...
    OrderMiB+AzimuthMiB+AuxiliaryMiB;

% Project cache counters, including calibration and pinned corrected stacks.
cache = project.CacheManager.summary();
% Pinned stacks are stored outside the corrected-stack LRU.
summary = struct('RawMiB',sum(RawMiB), ...
    'CorrectedMiB',cache.CorrectedStackMiB+cache.PinnedCorrectedStackMiB, ...
    'CalibrationMiB',cache.CalibrationMiB,'AuxiliaryMiB',auxiliaryProjectMiB, ...
    'AnalysisMiB',sum(AverageMiB+EnhancedMiB+MaskMiB+OrderMiB+AzimuthMiB), ...
    'ImageCount',n,'RawImageCount',nnz(RawLoaded),'CorrectedImageCount',nnz(CorrectedCached), ...
    'AuxiliarySourceCount',numel(loadedAuxiliary));

status = struct( ...
    'Summary',summary,'Cache',cache, ...
    'Images',table(groups,Image,RawLoaded,RawMiB,CorrectedCached,CorrectedMiB, ...
        AverageMiB,EnhancedMiB,MaskMiB,OrderMiB,AzimuthMiB, ...
        AuxiliarySourcesLoaded,AuxiliaryMiB,TotalMiB, ...
        'VariableNames',{'Group','Image','RawLoaded','RawMiB', ...
        'CorrectedCached','CorrectedMiB','AverageMiB','EnhancedMiB', ...
        'MaskMiB','OrderMiB','AzimuthMiB','AuxiliarySourcesLoaded', ...
        'AuxiliaryMiB','TotalMiB'}), ...
    'Calibrations',project.CacheManager.calibrationStatus());
end

function value = arrayMiB(data)
%ARRAYMIB Return storage for one model-owned array in mebibytes.

if isempty(data)
    value = 0;
    return;
end

value = oops.runtime.CacheManager.valueBytes(data)/(1024^2);
end
