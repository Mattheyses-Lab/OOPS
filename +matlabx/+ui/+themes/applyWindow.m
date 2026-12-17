function applyWindow(fig,theme)
%APPLYWINDOW Associate and style a MATLABX-owned figure.
%   Empty themes leave the window's constructor styling in effect.

% matlabx - MATLAB utilities for app building, image display, and analysis.
% Copyright (C) 2026 William Dean
%
% This program is free software; you can redistribute it and/or modify it
% under the terms of the GNU General Public License as published by the Free
% Software Foundation; either version 2 of the License, or (at your option)
% any later version.
%
% This program is distributed in the hope that it will be useful, but WITHOUT
% ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
% FOR A PARTICULAR PURPOSE. See the GNU General Public License for more
% details.
%
% You should have received a copy of the GNU General Public License along
% with this program; if not, see <https://www.gnu.org/licenses/>.

    if isempty(theme), return; end
    matlabx.ui.themes.associate(fig,theme);
    matlabx.ui.themes.applyControls(fig,theme);
end
