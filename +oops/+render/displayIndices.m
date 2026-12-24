% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function indices = displayIndices(values,limits,count)
%DISPLAYINDICES Map scalar samples to one-based lookup table row indices.
% An empty LIMITS input means the samples are already in display units [0,1].

    if ~isempty(limits)
        values = (double(values)-limits(1))./diff(limits);
    end

    % Invalid samples use the first LUT entry, like values below the display range.
    values(~isfinite(values)) = 0;
    indices = 1+round(min(max(values,0),1).*(count-1));
end
