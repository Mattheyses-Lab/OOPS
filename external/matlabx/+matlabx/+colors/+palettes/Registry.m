classdef Registry
%REGISTRY Discover and retrieve named discrete palettes.
%   File-backed palettes live in assets/palettes/<Category>/*.mat. Each file
%   contains an N-by-3 RGB variable named Colors. MATLAB palettes are loaded
%   through orderedcolors when first requested.
%
%   categories() lists categories. names(category) lists palettes in a
%   category. names() groups names by category. get(name,category) returns
%   a Palette object, and colors(name,category) returns its RGB rows.
%   Category can be omitted when the name is unique.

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

    methods (Static)
        function refresh()
        %REFRESH Rediscover palette sources after files are added or removed.
            matlabx.colors.palettes.Registry.catalog(true);
        end

        function list = categories()
        %CATEGORIES Return the available categories in alphabetical order.
            entries = matlabx.colors.palettes.Registry.catalog();
            list = unique(string([entries.Category]));
        end

        function list = names(category)
        %NAMES Return sorted names for one category or grouped by category.
            entries = matlabx.colors.palettes.Registry.catalog();
            paletteNames = string([entries.Name]);
            paletteCategories = string([entries.Category]);
            if nargin == 0 || strlength(string(category)) == 0
                list = struct();
                for name = matlabx.colors.palettes.Registry.categories()
                    field = matlab.lang.makeValidName(name);
                    list.(field) = sort(paletteNames(paletteCategories == name));
                end
            else
                list = sort(paletteNames(paletteCategories == string(category)));
            end
        end

        function tf = has(name, category)
        %HAS True when the lookup resolves to exactly one palette.
            arguments
                name (1,1) string
                category (1,1) string = ""
            end
            tf = isscalar(matlabx.colors.palettes.Registry.findEntries(name,category));
        end

        function palette = get(name, category)
        %GET Retrieve the named palette, qualifying duplicate names by category.
            arguments
                name (1,1) string
                category (1,1) string = ""
            end
            matches = matlabx.colors.palettes.Registry.findEntries(name,category);
            if isempty(matches)
                error('matlabx:colors:UnknownPalette','Palette "%s" was not found.',name);
            elseif ~isscalar(matches)
                error('matlabx:colors:AmbiguousPalette', ...
                    'Specify a category for palette "%s".',name);
            end
            palette = matches;
        end

        function values = colors(varargin)
        %COLORS Return the ordered RGB rows for a registry lookup.
            palette = matlabx.colors.palettes.Registry.get(varargin{:});
            values = palette.getColors();
        end

        function path = fileFor(varargin)
        %FILEFOR Return the MAT-file path, or "" for a runtime palette.
            palette = matlabx.colors.palettes.Registry.get(varargin{:});
            path = palette.Path;
            if startsWith(path,"builtin:")
                path = "";
            end
        end

        function category = categoryOf(name)
        %CATEGORYOF Return the category for a unique palette name.
            palette = matlabx.colors.palettes.Registry.get(name);
            category = palette.Category;
        end

        function root = rootDir()
        %ROOTDIR Return the directory holding file-backed palettes.
            root = matlabx.internal.Paths.assets('palettes');
        end
    end

    methods (Static, Access=private)
        function entries = findEntries(name,category)
        %FINDENTRIES Filter the catalog without loading any RGB data.
            entries = matlabx.colors.palettes.Registry.catalog();
            entries = entries(string([entries.Name]) == name);
            if category ~= "", entries = entries(string([entries.Category]) == category); end
        end

        function entries = catalog(refresh)
        %CATALOG Cache discovered sources so palette data can be reused.
            persistent cache initialized
            if isempty(initialized) || (nargin > 0 && refresh)
                entries = matlabx.colors.palettes.Palette.empty(1,0);
                root = matlabx.colors.palettes.Registry.rootDir();
                files = dir(fullfile(root,'*','*.mat'));
                for file = reshape(files,1,[])
                    [~,name] = fileparts(file.name);
                    [~,category] = fileparts(file.folder);
                    entries(end+1) = matlabx.colors.palettes.Palette( ...
                        name,category,fullfile(file.folder,file.name)); %#ok<AGROW>
                end

                % Keep built-in palette data with MATLAB, as the map registry does.
                if exist('orderedcolors','file') || exist('orderedcolors','builtin')
                    names = ["dye","earth","gem","gem12","glow","glow12","meadow","reef","sail"];
                    for name = names
                        entries(end+1) = matlabx.colors.palettes.Palette( ...
                            name,"MATLAB","builtin:" + name); %#ok<AGROW>
                    end
                end
                cache = entries;
                initialized = true;
            end
            entries = cache;
        end
    end
end
