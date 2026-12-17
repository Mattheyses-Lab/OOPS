function associate(fig,selection)
%ASSOCIATE Store a theme on one figure for windows it opens.
%   Accepts a Theme, registered ID, or struct with ID and Overrides.
%   Pass [] to clear the association. Figure appearance is unchanged.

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
        fig (1,1) matlab.ui.Figure
        selection
    end

    key = 'matlabxUITheme';
    if isempty(selection)
        if isappdata(fig,key), rmappdata(fig,key); end
    else
        setappdata(fig,key,matlabx.ui.themes.resolve([],selection));
    end
end
