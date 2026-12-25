function rgb = blendScalarChannels(planes,limits,maps,method,precision)
%BLENDSCALARCHANNELS Map and combine one scalar channel at a time.
%
%   Syntax
%       rgb = blendScalarChannels(planes, limits, maps, method, precision)
%
%   Inputs
%       planes - Cell array of aligned scalar images.
%       limits - N-by-2 display limits, one row per plane.
%       maps   - RGB tint matrix or cell array of LUTs.
%       method - "additive" or "screen".
%       precision - Class of the accumulator.
%
%   Outputs
%       rgb - M-by-N-by-3 blended image.
%
%   Example
%       rgb = blendScalarChannels({a,b}, [0 1; 0 1], [], "additive", "double");
%
%   Notes
%       Shared implementation for the public additive and screen blend functions.
%
%   See also BLENDADDITIVE, BLENDSCREEN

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

    % Require a display range for each source plane.
    count = numel(planes);
    mustBeNonempty(planes);
    assert(size(limits,1) == count, 'Provide one limits row per plane.');

    % A cell array supplies LUTs. A numeric matrix supplies continuous tints.
    if iscell(maps)
        assert(numel(maps) == count, 'Provide one LUT per plane.');
    else
        if isempty(maps)
            defaults = [1 0 0; 0 1 0; 0 0 1; 1 0 1];
            maps = defaults(1:count,:);
        end
        assert(isequal(size(maps),[count 3]), 'Provide one RGB tint per plane.');
    end

    % Start additive at black. Screen accumulates the complement of black.
    shape = size(planes{1});
    screen = method == "screen";
    rgb = zeros([shape 3],precision);
    if screen
        rgb(:) = 1;
    end

    % Map and combine one source at a time to avoid stacking RGB layers.
    for k = 1:count
        assert(isequal(size(planes{k}),shape), 'Plane sizes must match.');

        if iscell(maps)
            layer = matlabx.image.compose.mapBlendChannel(planes{k},limits(k,:),maps{k});
        else
            % Preserve the continuous tints used by existing image axes.
            range = limits(k,2)-limits(k,1);
            tint = zeros(shape);
            if range > 0
                tint = min(max((double(planes{k})-limits(k,1))/range,0),1);
            end
            layer = tint.*reshape(maps(k,:),1,1,3);
        end

        % Add the layer or multiply its complement into the screen accumulator.
        if screen
            rgb = rgb.*(1-layer);
        else
            rgb = rgb+cast(layer,precision);
        end
    end

    % Recover screen RGB or cap additive highlights after all layers are combined.
    if screen
        rgb = 1-rgb;
    else
        rgb = min(rgb,1);
    end
end
