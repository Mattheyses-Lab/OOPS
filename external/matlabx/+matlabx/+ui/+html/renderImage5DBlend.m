function rgb = renderImage5DBlend(blend,planes,parameters)
%RENDERIMAGE5DBLEND Render named scalar planes to uint8 RGB for a PNG preview.
%
%   Syntax
%       rgb = matlabx.ui.html.renderImage5DBlend(blend, planes, parameters)
%
%   Inputs
%       blend      - "alpha", "additive", "intensity-weighted", "hsv",
%                    "difference", or "screen".
%       planes     - Struct whose fields contain aligned, two-dimensional source planes.
%       parameters - Blend settings with the same fields used by the browser renderer.
%
%   Outputs
%       rgb - M-by-N-by-3 uint8 RGB image ready for PNG encoding.
%
%   Example
%       planes = struct("A",uint8([0 10]),"B",uint8([10 0]));
%       settings = struct("a","A","b","B","limits",[0 20]);
%       rgb = matlabx.ui.html.renderImage5DBlend("difference",planes,settings);
%
%   Notes
%       For a capped preview, sample every required input on the same grid
%       before rendering. Additive blending uses single-precision accumulation
%       to match the browser. The blend math lives in matlabx.image.compose.
%
%   See also MATLABX.UI.HTML.IMAGE5DPREVIEW, MATLABX.IMAGE.COMPOSE.BLENDADDITIVE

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
        blend (1,1) string {mustBeMember(blend, ...
            ["alpha","additive","intensity-weighted","hsv","difference","screen"])}
        planes (1,1) struct
        parameters (1,1) struct
    end

    % Every plane represents the same source grid.
    names = fieldnames(planes);
    mustBeNonempty(names);
    shape = size(planes.(names{1}));
    for k = 1:numel(names)
        validateattributes(planes.(names{k}),{'numeric','logical'},{'2d','real','nonempty','size',shape});
    end

    % Resolve the browser descriptors into arrays for the compose functions.
    switch blend
        case "alpha"
            foreground = layer(parameters.foreground);
            background = layer(parameters.background);

            % A named opacity plane takes precedence over a constant opacity.
            opacity = fieldOr(parameters,'opacity',1);
            if isfield(parameters,'alpha')
                opacity = plane(parameters.alpha);
            end


            value = matlabx.image.compose.blendAlpha(foreground,background,opacity);
        case {"additive","screen"}
            channels = parameters.channels;
            if ~iscell(channels)
                channels = num2cell(channels);
            end

            % Preserve the declared channel order when building the inputs.
            inputs = cellfun(@(channel) plane(channel.plane),channels,'UniformOutput',false);
            luts = cellfun(@palette,channels,'UniformOutput',false);
            limits = cellfun(@limitsOf,channels(:),'UniformOutput',false);
            limits = vertcat(limits{:});

            % Use the same accumulation precision as the browser preview.
            if blend == "additive"
                value = matlabx.image.compose.blendAdditive(inputs,limits,luts,Precision="single");
            else
                value = matlabx.image.compose.blendScreen(inputs,limits,luts);
            end
        case "intensity-weighted"
            color = parameters.color;
            weight = parameters.weight;
            value = matlabx.image.compose.blendIntensityWeighted(plane(color.plane),plane(weight.plane), ...
                limitsOf(color),limitsOf(weight),palette(color));
        case "hsv"
            h = parameters.h;
            s = parameters.s;
            v = parameters.v;
            value = matlabx.image.compose.blendHSV(plane(h.plane),plane(s.plane),plane(v.plane), ...
                [limitsOf(h);limitsOf(s);limitsOf(v)]);
        case "difference"
            value = matlabx.image.compose.blendDifference(plane(parameters.a),plane(parameters.b), ...
                limitsOf(parameters),palette(parameters));
    end

    % Quantize only after compositing so intermediate values retain precision.
    rgb = uint8(255*matlabx.image.compose.normalizeBlendPlane(value,[0 1]));

    function values = plane(name)
    %PLANE Resolve one named source in floating point.
        values = double(planes.(string(name)));
    end

    function value = layer(spec)
    %LAYER Resolve a mapped scalar layer or three normalized RGB planes.
        % An RGB descriptor names three planes. A scalar descriptor names a palette input.
        if isfield(spec,'rgb')
            names = string(spec.rgb);
            validateattributes(names,{'string'},{'numel',3});
            value = zeros([shape 3]);
            for c = 1:3
                value(:,:,c) = matlabx.image.compose.normalizeBlendPlane(plane(names(c)),limitsOf(spec));
            end
        else
            value = matlabx.image.compose.mapBlendChannel(plane(spec.plane),limitsOf(spec),palette(spec));
        end
    end
end

function lut = palette(spec)
%PALETTE Resolve a LUT, colored ramp, or grayscale ramp.
    ramp = (0:255)'/255;
    lut = ramp.*[1 1 1];
    if isfield(spec,'lut')
        lut = spec.lut;
        validateattributes(lut,{'numeric'},{'2d','ncols',3,'nonempty','real','finite','>=',0,'<=',1});
    elseif isfield(spec,'color')
        validateattributes(spec.color,{'numeric'},{'size',[1 3],'real','finite','>=',0,'<=',1});
        lut = ramp.*double(spec.color);
    end

end

function limits = limitsOf(spec)
%LIMITSOF Use the same default input range as the browser renderer.
    limits = double(fieldOr(spec,'limits',[0 1]));
    validateattributes(limits,{'double'},{'vector','numel',2,'real','finite','nondecreasing'});
    limits = reshape(limits,1,2);
end

function value = fieldOr(spec,name,fallback)
%FIELDOR Supply a default for an omitted descriptor field.
    value = fallback;
    if isfield(spec,name)
        value = spec.(name);
    end
end
