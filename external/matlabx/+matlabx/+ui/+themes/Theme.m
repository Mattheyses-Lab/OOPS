classdef Theme
%THEME Immutable UI appearance resolved from a theme ID and optional overrides.
%   Use matlabx.ui.themes.Registry.get to resolve an installed theme.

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
        % Stable identifier for settings persistence.
        ID (1,1) string

        % Display name for menus and selectors.
        Name (1,1) string

        % Native figure appearance used for MATLAB-managed controls.
        MATLABTheme (1,1) string

        % Named RGB roles suitable for native MATLAB controls.
        Colors (1,1) struct

        % Named HTML roles with RGB values or the string "transparent".
        HTMLColors (1,1) struct

        % Optional font size for supported controls. Empty leaves control sizing to the app.
        FontSize double
    end

    methods
        function obj = Theme(id,name,base,colors,fontSize)
        %THEME Store validated appearance values.
            arguments
                id (1,1) string {mustBeNonzeroLengthText}
                name (1,1) string {mustBeNonzeroLengthText}
                base (1,1) string {mustBeMember(base,["dark","light"])}
                colors (1,1) struct
                fontSize double = []
            end

            % Preserve RGB values for native controls even when HTML uses transparency.
            htmlColors = colors;
            fallback = struct([]);
            for role = string(fieldnames(colors)).'
                rgb = colors.(role);
                if isequal(rgb,"transparent") || isequal(rgb,'transparent')
                    if isempty(fallback)
                        fallback = matlabx.ui.themes.Registry.baseColors(base);
                    end
                    if ~isfield(fallback,role)
                        error('matlabx:ui:themes:UnknownRole','Unknown transparent theme role "%s".',role);
                    end
                    colors.(role) = fallback.(role);
                    htmlColors.(role) = "transparent";
                    continue
                end
                % JSON settings may represent RGB triples as column vectors.
                validateattributes(rgb,{'numeric'},{'real','finite','vector','numel',3,'>=',0,'<=',1});
                colors.(role) = reshape(double(rgb),1,3);
                htmlColors.(role) = colors.(role);
            end
            obj.ID = id;
            obj.Name = name;
            obj.MATLABTheme = base;
            obj.Colors = colors;
            obj.HTMLColors = htmlColors;
            if ~isempty(fontSize)
                validateattributes(fontSize,{'double'},{'scalar','real','finite','positive'});
            end
            obj.FontSize = fontSize;
        end
    end
end
