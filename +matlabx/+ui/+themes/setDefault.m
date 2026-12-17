function setDefault(id,overrides)
%SETDEFAULT Persist a theme ID and optional overrides for standalone windows.
%   Use setDefault("") to clear the preference. Owners use their own themes.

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

    arguments
        id (1,1) string
        overrides (1,1) struct = struct()
    end

    matlabx.Settings.UI("WindowTheme",struct('ID',id,'Overrides',overrides));
    matlabx.Settings.save();
end
