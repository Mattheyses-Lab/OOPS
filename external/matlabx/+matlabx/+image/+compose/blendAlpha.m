function rgb = blendAlpha(foreground,background,opacity)
%BLENDALPHA Composite normalized RGB foreground over an opaque background.
%
%   Syntax
%       RGB = matlabx.image.compose.blendAlpha(foreground, background, opacity)
%
%   Inputs
%       foreground - M-by-N-by-3 foreground RGB image with values in [0, 1].
%       background - M-by-N-by-3 opaque background RGB image of the same size.
%       opacity    - Scalar opacity or an M-by-N opacity plane. Default is 1.
%
%   Outputs
%       RGB - M-by-N-by-3 normalized RGB image returned as double.
%
%   Example
%       rgb = matlabx.image.compose.blendAlpha(foreground, background, 0.4);
%
%   Notes
%       The foreground is placed over the background. Zero shows only the
%       background and one shows only the foreground. Opacity is clamped to
%       [0, 1], with nonfinite values treated as zero.
%
%   See also BLENDINTENSITYWEIGHTED, MERGERGBIMAGES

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
        foreground (:,:,3) double
        background (:,:,3) double
        opacity (:,:) double = 1
    end
    % Check that each foreground pixel has a corresponding background pixel.
    assert(isequal(size(foreground),size(background)), 'Layer sizes must match.');

    % A single opacity applies uniformly. A plane supplies one value per pixel.
    assert(isscalar(opacity) || isequal(size(opacity),size(foreground,[1 2])), 'Opacity must match the layer dimensions.');

    % Clamp the opacity once, then use its complement for the background.
    opacity = matlabx.image.compose.normalizeBlendPlane(opacity,[0 1]);
    rgb = foreground.*opacity + background.*(1-opacity);
end
