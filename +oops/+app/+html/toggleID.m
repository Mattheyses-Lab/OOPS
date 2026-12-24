% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function ids = toggleID(ids,id)
%TOGGLEID Toggle a stable ID in the checked list while preserving existing order.

    if ismember(id,ids)
        ids(ids == id) = [];
    else
        ids(end+1,1) = id;
    end
end
