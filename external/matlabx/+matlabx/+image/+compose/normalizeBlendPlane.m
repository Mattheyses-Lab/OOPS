function scaled = normalizeBlendPlane(values,limits)
%NORMALIZEBLENDPLANE Scale finite values to [0,1] for a blend.
%
%   Syntax
%       scaled = matlabx.image.compose.normalizeBlendPlane(values, limits)
%
%   Inputs
%       values - Scalar samples in a numeric or logical array.
%       limits - Finite lower and upper endpoints for linear normalization.
%
%   Outputs
%       scaled - Double array in [0, 1] with the same shape as values.
%
%   Example
%       scaled = matlabx.image.compose.normalizeBlendPlane(uint16([0 10 20]), [5 15]);
%
%   Notes
%       Values outside the limits are clipped to [0, 1]. A constant or
%       descending range returns zeros. Nonfinite samples map to zero.
%
%   See also MAPBLENDCHANNEL, MAT2GRAY, RESCALE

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

    % Work in floating point so subtraction works for unsigned input.
    values = double(values);
    validateattributes(limits,{'numeric'},{'vector','numel',2,'real','finite'});
    limits = double(limits);

    % A constant or descending interval has no usable scale.
    if limits(1) >= limits(2)
        scaled = zeros(size(values));
        return
    end
    % Scale valid samples, clip both ends, and clear nonfinite source values.
    scaled = min(1, max(0, (values - limits(1)) / (limits(2) - limits(1))));
    scaled(~isfinite(values)) = 0;
end
