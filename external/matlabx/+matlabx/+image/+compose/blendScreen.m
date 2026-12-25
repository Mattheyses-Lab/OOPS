function rgb = blendScreen(planes,limits,maps)
%BLENDSCREEN Combine mapped channels using one minus the product of their complements.
%
%   Syntax
%       RGB = matlabx.image.compose.blendScreen(planes, limits, maps)
%
%   Inputs
%       planes - Cell array of aligned, two-dimensional scalar images.
%       limits - N-by-2 array of lower and upper bounds, one row per plane.
%       maps   - Cell array of RGB LUTs, or N-by-3 array of RGB tints in [0, 1].
%                Omit it to use red, green, blue, and magenta for up to four planes.
%
%   Outputs
%       RGB - M-by-N-by-3 normalized RGB image returned as double.
%
%   Example
%       rgb = matlabx.image.compose.blendScreen({a,b}, [0 1; 0 1], ...
%           {hot(256),cool(256)});
%
%   Notes
%       Each RGB component is one minus the product of the mapped channels'
%       complements. A black channel leaves the other channels unchanged.
%
%   See also BLENDADDITIVE, MAPBLENDCHANNEL, MERGERGBIMAGES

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

    arguments
        planes cell
        limits (:,2) double
        maps = []
    end
    % Combine the complements of the mapped RGB layers in double precision.
    rgb = blendScalarChannels(planes,limits,maps,"screen","double");
end
