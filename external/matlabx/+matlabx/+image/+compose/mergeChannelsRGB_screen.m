function rgb = mergeChannelsRGB_screen(planes,limits,colors)
%MERGECHANNELSRGB_SCREEN Compatibility wrapper for matlabx.image.compose.blendScreen.
%
%   Syntax
%       rgb = matlabx.image.compose.mergeChannelsRGB_screen(planes, limits, colors)
%
%   Inputs
%       planes - Cell array of aligned scalar images.
%       limits - N-by-2 display limits, one row per plane.
%       colors - RGB tints, one row per plane. May be omitted for default colors.
%
%   Outputs
%       rgb - M-by-N-by-3 double RGB image.
%
%   Example
%       rgb = matlabx.image.compose.blendScreen(planes, limits, colors);
%
%   Notes
%       Use the compose blend function shown above for new code.
%
%   See also BLENDSCREEN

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
% with this program. If not, see <https://www.gnu.org/licenses/>.

    if nargin < 3, colors = []; end
    rgb = matlabx.image.compose.blendScreen(planes,limits,colors);
end
