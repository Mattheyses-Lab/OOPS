function rgb = blendHSV(h,s,v,limits)
%BLENDHSV Convert aligned hue, saturation, and value planes to RGB.
%
%   Syntax
%       RGB = matlabx.image.compose.blendHSV(h, s, v, limits)
%
%   Inputs
%       h, s, v - Aligned scalar planes for hue, saturation, and value.
%       limits  - Three rows of lower and upper bounds in H, S, V order.
%                 Each row defaults to [0, 1].
%
%   Outputs
%       RGB - M-by-N-by-3 normalized RGB image returned as double.
%
%   Example
%       rgb = matlabx.image.compose.blendHSV(angle, order, intensity, [0 pi; 0 1; 100 1200]);
%
%   Notes
%       Normalized hue wraps with a period of one. Saturation and value
%       are clamped to [0, 1]. Constant ranges and nonfinite samples
%       normalize to zero.
%
%   See also HSV2RGB, BLENDINTENSITYWEIGHTED, NORMALIZEBLENDPLANE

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
        h (:,:) {mustBeReal}
        s (:,:) {mustBeReal}
        v (:,:) {mustBeReal}
        limits (3,2) double {mustBeFinite} = repmat([0 1],3,1)
    end
    % The three inputs must describe the same pixel grid.
    assert(isequal(size(h),size(s),size(v)), 'Plane sizes must match.');

    % Express hue in turns. Subtracting the floor wraps negative values too.
    hue = (double(h)-limits(1,1))/(limits(1,2)-limits(1,1));
    hue(~isfinite(hue)) = 0;
    hue = hue-floor(hue);

    % Scale saturation and brightness independently of hue.
    saturation = matlabx.image.compose.normalizeBlendPlane(s,limits(2,:));
    intensity = matlabx.image.compose.normalizeBlendPlane(v,limits(3,:));

    % Each RGB component uses the same hue-sector calculation with a shift.
    rgb = zeros([size(h) 3]);
    phase = [5 3 1];
    for c = 1:3
        k = mod(phase(c)+6*hue,6);
        rgb(:,:,c) = intensity.*(1-saturation.*max(0,min(min(k,4-k),1)));
    end
end
