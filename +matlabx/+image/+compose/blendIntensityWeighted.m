function rgb = blendIntensityWeighted(values,weight,limits,weightLimits,lut)
%BLENDINTENSITYWEIGHTED Multiply a mapped scalar image by normalized weights.
%
%   Syntax
%       RGB = matlabx.image.compose.blendIntensityWeighted(values, weight, limits, weightLimits, lut)
%
%   Inputs
%       values       - Two-dimensional scalar image to map to RGB.
%       weight       - Aligned scalar image that controls the RGB intensity.
%       limits       - Display limits for values. Default is [0, 1].
%       weightLimits - Display limits for weight. Default is [0, 1].
%       lut          - RGB palette in [0, 1]. Default is a 256-row grayscale ramp.
%
%   Outputs
%       RGB - M-by-N-by-3 normalized RGB image returned as double.
%
%   Example
%       rgb = matlabx.image.compose.blendIntensityWeighted(order, intensity, ...
%           [0 1], [100 1200], parula(256));
%
%   Notes
%       The two source planes are scaled independently. Mapped RGB values
%       are multiplied by the normalized weight at the same pixel. A
%       constant range or nonfinite weight maps to zero.
%
%   See also MAPBLENDCHANNEL, BLENDHSV, BLENDALPHA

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
        values (:,:) {mustBeReal}
        weight (:,:) {mustBeReal}
        limits (1,2) double = [0 1]
        weightLimits (1,2) double = [0 1]
        lut (:,3) double = repmat((0:255)'/255,1,3)
    end
    % The weight plane supplies one multiplier for each color pixel.
    assert(isequal(size(values),size(weight)), 'Plane sizes must match.');

    % Map the color plane through its own limits and palette first.
    color = matlabx.image.compose.mapBlendChannel(values,limits,lut);

    % Normalize weights separately and broadcast them across all three RGB planes.
    scaledWeight = matlabx.image.compose.normalizeBlendPlane(weight, weightLimits);
    rgb = color .* scaledWeight;
end
