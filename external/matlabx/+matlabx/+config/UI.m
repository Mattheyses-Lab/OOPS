classdef UI < handle
%UI Store MATLABX user-interface configuration.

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

    properties
        % Standalone window theme ID and optional overrides. An empty ID leaves
        % standalone windows on their constructor defaults.
        WindowTheme (1,1) struct = struct('ID',"",'Overrides',struct())
    end

    methods
        function S = toStruct(obj)
            S = struct('WindowTheme',obj.WindowTheme);
        end

        function fromStruct(obj,S)
            if isfield(S,'WindowTheme')
                obj.WindowTheme = S.WindowTheme;
            end
        end

        function set.WindowTheme(obj,value)
        %SET.WINDOWTHEME Validate and normalize a saved theme descriptor.
            if ~isfield(value,'ID') || any(~ismember(fieldnames(value),{'ID','Overrides'}))
                error('matlabx:config:InvalidWindowTheme','WindowTheme requires ID and accepts Overrides.');
            end
            mustBeTextScalar(value.ID);
            id = string(value.ID);
            overrides = struct();
            if isfield(value,'Overrides'), overrides = value.Overrides; end
            if id == ""
                overrides = struct();
            else
                matlabx.ui.themes.Registry.get(id,overrides);
            end
            obj.WindowTheme = struct('ID',id,'Overrides',overrides);
        end
    end
end
