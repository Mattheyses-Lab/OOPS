function rgb = blendAdditive(planes,limits,maps,options)
%BLENDADDITIVE Sum mapped channels and clamp the result at one.
%
%   Syntax
%       RGB = matlabx.image.compose.blendAdditive(planes, limits, maps)
%       RGB = matlabx.image.compose.blendAdditive(..., Precision="single")
%
%   Inputs
%       planes - Cell array of aligned, two-dimensional scalar images.
%       limits - N-by-2 array of lower and upper bounds, one row per plane.
%       maps   - Cell array of RGB LUTs, or N-by-3 array of RGB tints in [0, 1].
%                Omit it to use red, green, blue, and magenta for up to four planes.
%       Precision - Accumulation and output class, "double" (default) or "single".
%
%   Outputs
%       RGB - M-by-N-by-3 RGB image in the selected accumulation class.
%
%   Example
%       rgb = matlabx.image.compose.blendAdditive({a,b}, [0 255; 0 4095], ...
%           [1 0 0; 0 1 0]);
%
%   Notes
%       The channels are added in their supplied order and clipped at one.
%       A tint scales continuously. A LUT selects the nearest palette row.
%
%   See also BLENDSCREEN, MAPBLENDCHANNEL, MERGERGBIMAGES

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
        options.Precision (1,1) string {mustBeMember(options.Precision,["single","double"])} = "double"
    end
    % Accumulate one layer at a time in the requested precision.
    rgb = blendScalarChannels(planes,limits,maps,"additive",options.Precision);
end
