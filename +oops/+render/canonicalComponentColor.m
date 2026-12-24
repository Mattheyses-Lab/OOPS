% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function name = canonicalComponentColor(value)
%CANONICALCOMPONENTCOLOR Resolve metadata to a supported component color.
% An empty result lets callers retain LUT mode or choose a fallback.

name = "";
if isempty(value), return; end
try
    name = matlabx.image.normalizeComponentColor(value);
catch
    % Arbitrary metadata colors may not match the component color catalog.
end
end
