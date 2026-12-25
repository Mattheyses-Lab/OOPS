function source = image5DSamples(image,indices,options)
%IMAGE5DSAMPLES Prepare named source planes for direct or progressive transfer.
%   SOURCE = IMAGE5DSAMPLES(IMAGE,[C Z T]) reads the current scalar plane of
%   an Image5D. Pass Components as a struct mapping names to component
%   indices to read several planes at the same Z and T. Alternatively pass
%   a struct of app-prepared, equal-sized scalar planes as IMAGE.
%   SOURCE.encode() encodes the complete named planes. SOURCE.block(ROW,NAMES)
%   encodes only the requested rows and planes. Precision can specify a
%   supported class for all planes or a struct of per-plane classes.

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
        image
        indices (1,3) double {mustBeInteger,mustBePositive} = [1 1 1]
        options.Components (1,1) struct = struct()
        options.Precision = struct()
    end

    % Keep application-produced analytical planes in their original precision.
    if isa(image,'matlabx.image.Image5D')
        components = options.Components;
        if isempty(fieldnames(components)), components.Scalar = indices(1); end
        planes = struct();
        for name = string(fieldnames(components)).'
            planes.(name) = image.getPlane(components.(name),indices(2),indices(3));
        end
    else
        validateattributes(image,{'struct'},{'scalar','nonempty'});
        planes = image;
    end

    names = string(fieldnames(planes)).';
    if isempty(names)
        error('matlabx:ui:html:EmptyImage5DSamples','Provide at least one scalar plane.');
    end
    % Validate spatial agreement and resolve transport classes before sizing rows.
    [height,width] = size(planes.(names(1)));
    classes = struct();
    bytes = struct();
    supported = ["uint8","uint16","int16","single","double"];
    for name = names
        plane = planes.(name);
        validateattributes(plane,{'numeric','logical'},{'2d','real','nonempty','size',[height,width]});
        precision = options.Precision;
        if isstruct(precision)
            if isfield(precision,name), precision = precision.(name); else, precision = ""; end
        end
        precision = string(precision);
        if strlength(precision) == 0
            precision = string(class(plane));
            if islogical(plane)
                precision = "uint8";
            elseif ~ismember(precision,supported)
                precision = "double";
            end
        end
        mustBeMember(precision,supported);
        classes.(name) = precision;
        % Measure the class sent over the bridge rather than model storage.
        sample = cast(plane(1),precision);
        info = whos('sample');
        bytes.(name) = info.bytes;
    end

    source = struct('sourceSize',[width,height],'encode',@() encodeRows(1:height,names),'block',@block);

    function reply = block(row,requested)
    %BLOCK Encode one bounded block of complete rows of the requested planes.
        validateattributes(row,{'numeric'},{'scalar','integer','>=',1,'<=',height});
        requested = reshape(string(requested),1,[]);
        mustBeMember(requested,names);
        mustBeNonempty(requested);
        bytesPerPixel = sum(cellfun(@(name) bytes.(name),cellstr(requested)));
        rowsPerBlock = max(1,floor(256*1024/(width*bytesPerPixel)));
        rows = row:min(height,row+rowsPerBlock-1);
        reply = struct('planes',encodeRows(rows,requested),'nextRow',rows(end)+1);
    end

    function records = encodeRows(rows,requested)
    %ENCODEROWS Convert to transport precision and encode in source row order.
        records = struct();
        for name = requested
            records.(name) = matlabx.ui.html.encodeScalarPlane(cast(planes.(name)(rows,:),classes.(name)));
        end
    end
end
