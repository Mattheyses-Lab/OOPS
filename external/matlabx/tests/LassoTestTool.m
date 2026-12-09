classdef LassoTestTool < matlabx.ui.axes.tools.image.LassoSelect
%LASSOTESTTOOL Supply deterministic cursor positions for routed events.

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

    properties
        % Current pointer location in image coordinates.
        Position = [1 1]
    end

    methods
        function obj = LassoTestTool(host)
            obj@matlabx.ui.axes.tools.image.LassoSelect(host);
        end
    end

    methods (Access=protected)
        function xy = getCursorPosition(obj)
            xy = obj.Position;
        end
    end
end
