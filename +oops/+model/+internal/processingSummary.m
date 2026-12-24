% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function [names,values] = processingSummary(images)
%PROCESSINGSUMMARY Count current numerical outputs without loading input pixels.
%
% Report counts rather than an all-done flag: an empty collection should not
% appear processed, and partially analyzed groups/projects remain informative.

% Labels paired with the three counters and returned for display.
names = ["FFC performed","Mask generated","FPM stats calculated"];
% Image counts for current correction, an available mask, and current polarization results.
counts = zeros(1,3);

for image = reshape(images,1,[])
    counts(1) = counts(1) + oops.model.internal.hasCurrentCorrection(image);
    counts(2) = counts(2) + ~isempty(image.Mask);
    counts(3) = counts(3) + ...
        oops.model.internal.hasCurrentPolarization(image);
end

% Display strings pairing each stage count with the size of the image collection.
values = arrayfun(@(count) sprintf('%d / %d images',count,numel(images)), ...
    counts,'UniformOutput',false);
end
