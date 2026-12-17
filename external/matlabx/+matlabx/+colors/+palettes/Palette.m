classdef Palette < handle
%PALETTE A named, ordered set of discrete RGB colors.
%   Get a registered palette with matlabx.colors.palettes.Registry.get.
%   GETCOLORS returns the stored N-by-3 RGB array in palette order. Colors
%   are loaded on first use and cached on the palette object.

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
% with this program; if not, see <https://www.gnu.org/licenses/>.

    properties (SetAccess=immutable)
        % Name of the palette within its category.
        Name (1,1) string
        % Registry category, typically the palette's source.
        Category (1,1) string
        % MAT-file path or a virtual builtin:<name> path.
        Path (1,1) string
    end

    properties (Access=private)
        % Validated RGB rows, cached after the first lookup.
        ColorsCache (:,3) double = zeros(0,3)
    end

    methods
        function obj = Palette(name, category, path)
        %PALETTE Record a source without loading its color data.
            obj.Name = name;
            obj.Category = category;
            obj.Path = path;
        end

        function colors = getColors(obj)
        %GETCOLORS Return the palette's original RGB rows in [0,1].
            if isempty(obj.ColorsCache)
                if startsWith(obj.Path,"builtin:")
                    colors = orderedcolors(extractAfter(obj.Path,"builtin:"));
                else
                    data = load(obj.Path,"Colors");
                    colors = data.Colors;
                end
                validateattributes(colors,{'single','double'}, ...
                    {'2d','ncols',3,'nonempty','real','finite','>=',0,'<=',1}, ...
                    mfilename,'Colors');
                obj.ColorsCache = double(colors);
            end
            colors = obj.ColorsCache;
        end
    end
end
