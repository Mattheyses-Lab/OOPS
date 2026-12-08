function file = get(varargin)
%GET Return a cached SVG icon with transparent surroundings.
%   file = matlabx.ui.icon.get(Shape="circle",Color=[0 0.4470 0.7410],Size=16)
%   returns a path suitable for a UI component's Icon property. Color is an
%   RGB triplet in [0,1]; Size is the positive integer canvas width/height.
%   The circle occupies 75 percent of the canvas diameter, preserving the
%   original swatch's two-pixel margin at Size=16. There is no border.
%
%   Use Shape="chevron" with Direction="right", "down", "left", or "up".
%
%   file = matlabx.ui.icon.get(name) resolves an encoded basename or path.
%   Only the basename is used; files are always generated in the local cache.
%   Encoded names cannot be combined with name-value overrides.
%
%   Colors are rounded to eight-bit RGB before rendering and cache lookup.
%   Files live beneath prefdir/matlabx/cache/icons and are disposable: a
%   missing file is recreated on the next call. Store rendering options in
%   application models, rather than persisting generated paths.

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

    % One positional argument is an encoded name or path. Otherwise forward
    % name-value options to encode, the single source of option validation.
    % Mixing an encoded name with overrides is deliberately unsupported.
    if numel(varargin) == 1
        options = matlabx.ui.icon.decode(varargin{1});
        pairs = namedargs2cell(options);
        name = matlabx.ui.icon.encode(pairs{:});
    else
        name = matlabx.ui.icon.encode(varargin{:});
        options = matlabx.ui.icon.decode(name);
    end
    hex = upper(string(sprintf('%02X%02X%02X',round(255*options.Color))));
    folder = matlabx.internal.Paths.prefRoot('cache','icons');
    file = fullfile(folder,name);
    if isfile(file)
        return;
    end

    if ~isfolder(folder)
        [ok,message] = mkdir(folder);
        if ~ok
            error('matlabx:ui:IconCacheWriteFailed','Could not create icon cache: %s',message);
        end
    end

    % Keep shape construction separate from file/cache handling. Additional
    % shapes can be dispatched here when there are callers for them.
    switch options.Shape
        case "circle"
            body = circleSVG(hex);
        case "chevron"
            body = chevronSVG(hex,options.Direction);
    end
    % A fixed viewBox preserves proportions independently of pixel size.
    svg = sprintf(['<svg xmlns="http://www.w3.org/2000/svg" ' ...
        'width="%.0f" height="%.0f" viewBox="0 0 16 16">\n' ...
        '%s\n</svg>\n'],options.Size,options.Size,body);

    % Write beside the destination and publish only after closing the file.
    % An interrupted write must not become a reusable partial cache entry.
    temporary = tempname(folder);
    cleanup = onCleanup(@() removeTemporary(temporary)); %#ok<NASGU>
    writeSVG(temporary,svg);
    [ok,message] = movefile(temporary,file,'f');
    if ~ok
        error('matlabx:ui:IconCacheWriteFailed','Could not publish icon: %s',message);
    end
end

function svg = circleSVG(hex)
%CIRCLESVG One closed filled circle, without a background or stroke.
    svg = sprintf('  <circle cx="8" cy="8" r="6" fill="#%s"/>',hex);
end

function svg = chevronSVG(hex,direction)
%CHEVRONSVG Recolor and rotate the outline from the bundled right chevron.
    directions = ["right","down","left","up"];
    angle = 90 * (find(directions == direction) - 1);
    outline = [ ...
        'm446.7 229 318.35 318.37c13.184 13.184 20.594 31.062 20.594 49.707' ...
        's-7.4102 36.527-20.594 49.711l-318.35 318.35' ...
        'c-5.9219 5.9219-14.551 8.2344-22.641 6.0664-8.0859-2.1641-14.406-8.4844-16.57-16.57-2.168-8.0898 0.14453-16.719 6.0625-22.641' ...
        'l318.37-318.35c9.1406-9.1406 9.1406-23.992 0-33.129l-318.37-318.37' ...
        'c-4.3945-4.3945-6.8672-10.355-6.8672-16.574 0-6.2148 2.4727-12.176 6.8672-16.57 9.1406-9.1406 23.992-9.1406 33.148 0' ...
        'z' ...
    ];
    % Center the artwork's bounds and map its 1200-unit canvas to 16 units.
    svg = sprintf(['  <path d="%s" fill="#%s" ' ...
        'transform="translate(8 8) rotate(%d) scale(0.0133333333) translate(-596 -597)"/>'], ...
        outline,hex,angle);
end

function writeSVG(file,svg)
%WRITESVG Close the stream before the caller publishes the cache entry.
    handle = fopen(file,'w');
    if handle < 0
        error('matlabx:ui:IconCacheWriteFailed','Could not create icon: %s',file);
    end
    cleanup = onCleanup(@() fclose(handle)); %#ok<NASGU>
    count = fprintf(handle,'%s',svg);
    [message,number] = ferror(handle);
    if number ~= 0 || count ~= numel(svg)
        error('matlabx:ui:IconCacheWriteFailed','Could not write icon %s: %s',file,message);
    end
end

function removeTemporary(file)
%REMOVETEMPORARY Clean up failed writes; successful moves leave nothing here.
    if isfile(file)
        delete(file);
    end
end
