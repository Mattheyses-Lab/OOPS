function rgb = mapBlendChannel(values,limits,lut)
%MAPBLENDCHANNEL Map scalar samples to the nearest row of an RGB LUT.
%
%   Syntax
%       RGB = matlabx.image.compose.mapBlendChannel(values, limits, lut)
%
%   Inputs
%       values - Two-dimensional scalar image.
%       limits - Lower and upper display bounds. Default is [0, 1].
%       lut    - Nonempty N-by-3 RGB palette in [0, 1]. Default is a 256-row
%                grayscale ramp.
%
%   Outputs
%       RGB - M-by-N-by-3 normalized RGB image returned as double.
%
%   Example
%       rgb = matlabx.image.compose.mapBlendChannel(uint16([0 512 1024]), [0 1024], hot(256));
%
%   Notes
%       Normalization clips values to the display bounds before choosing the
%       nearest palette row. A constant range or nonfinite sample selects
%       the first palette row.
%
%   See also NORMALIZEBLENDPLANE, VECIND2RGB, BLENDADDITIVE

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
        limits (1,2) double = [0 1]
        lut (:,3) double = repmat((0:255)'/255,1,3)
    end
    % Check that each palette row contains three normalized RGB components.
    validateattributes(lut,{'double'},{'nonempty','real','finite','>=',0,'<=',1});

    % Normalize first so the display endpoints align with the first and last rows.
    scaled = matlabx.image.compose.normalizeBlendPlane(values,limits);

    % Round to the nearest palette row and convert to MATLAB's one-based indexing.
    indices = 1 + round(scaled * (size(lut,1) - 1));

    % Restore the source grid with one plane for each RGB component.
    rgb = reshape(lut(indices(:),:),[size(values) 3]);
end
