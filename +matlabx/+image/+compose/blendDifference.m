function rgb = blendDifference(a,b,limits,lut)
%BLENDDIFFERENCE Map the absolute difference of two scalar images.
%
%   Syntax
%       RGB = matlabx.image.compose.blendDifference(a, b, limits, lut)
%
%   Inputs
%       a, b   - Aligned, two-dimensional scalar images.
%       limits - Lower and upper bounds for the absolute difference. Default is [0, 1].
%       lut    - RGB palette with values in [0, 1]. Default is a 256-row grayscale ramp.
%
%   Outputs
%       RGB - M-by-N-by-3 normalized RGB image returned as double.
%
%   Example
%       rgb = matlabx.image.compose.blendDifference(uint16(5), uint16(25), [0 100]);
%
%   Notes
%       Subtraction happens in double precision before the absolute value
%       and LUT mapping. This avoids saturation when unsigned inputs are
%       subtracted and preserves differences before display clipping.
%
%   See also MAPBLENDCHANNEL, BLENDINTENSITYWEIGHTED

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
        a (:,:) {mustBeReal}
        b (:,:) {mustBeReal}
        limits (1,2) double = [0 1]
        lut (:,3) double = repmat((0:255)'/255,1,3)
    end
    % Check alignment before subtracting the planes pixel by pixel.
    assert(isequal(size(a),size(b)), 'Plane sizes must match.');

    % Convert both inputs before subtraction so integer arithmetic cannot saturate.
    difference = abs(double(a) - double(b));

    % Apply the display limits to the difference rather than to the inputs.
    rgb = matlabx.image.compose.mapBlendChannel(difference, limits, lut);
end
