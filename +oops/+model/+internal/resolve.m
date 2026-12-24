% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function child = resolve(children,id)
%RESOLVE Resolve a stored ID against the current child collection.

% Typed empty result for a blank ID or a child that has been removed.
child = children([]);

if strlength(id) == 0
    return;
end

% Position of the first child with the requested stable ID.
idx = find(oops.model.internal.ids(children) == id,1);

if ~isempty(idx)
    child = children(idx);
end

end
