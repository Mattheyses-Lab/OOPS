function theme = resolve(owner,selection)
%RESOLVE Choose a theme for a MATLABX window.
%   An explicit Theme, registry ID, or struct with ID and optional Overrides
%   takes precedence. Then use the owner's associated theme or native light
%   or dark theme. Without an owner, use the MATLABX preference if set.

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
        owner = []
        selection = []
    end

    if isa(selection,'matlabx.ui.themes.Theme') && isscalar(selection)
        theme = selection;
    elseif isstruct(selection) && isscalar(selection)
        overrides = struct();
        if isfield(selection,'Overrides'), overrides = selection.Overrides; end
        theme = matlabx.ui.themes.Registry.get(selection.ID,overrides);
    elseif ~isempty(selection)
        mustBeTextScalar(selection);
        theme = matlabx.ui.themes.Registry.get(selection);
    elseif ~isempty(owner)
        if ~isa(owner,'matlab.ui.Figure') || ~isscalar(owner) || ~isvalid(owner)
            error('matlabx:ui:themes:InvalidOwner','Owner must be one valid figure.');
        end
        theme = getappdata(owner,'matlabxUITheme');
        if isempty(theme)
            theme = matlabx.ui.themes.Registry.get(string(owner.Theme.BaseColorStyle));
        end
    else
        theme = matlabx.ui.themes.getDefault();
    end
end
