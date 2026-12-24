% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function value = scalarText(value)
%SCALARTEXT Preserve scalar strings in nested uihtml event data.

    if isstring(value) && isscalar(value)
        value = char(value);
    elseif isstruct(value) && isscalar(value)
        for name = string(fieldnames(value)).'
            value.(name) = oops.app.html.scalarText(value.(name));
        end
    elseif iscell(value)
        value = cellfun(@oops.app.html.scalarText,value,'UniformOutput',false);
    end
end
