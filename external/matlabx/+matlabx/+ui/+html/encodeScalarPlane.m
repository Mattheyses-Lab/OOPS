function data = encodeScalarPlane(plane)
%ENCODESCALARPLANE Encode scalar samples for an HTML image viewport.
%   DATA = matlabx.ui.html.encodeScalarPlane(PLANE) returns the source size,
%   sample type, and row-major little-endian samples as base64. Add display
%   limits and optional viewport frame metadata, then pass the record to
%   viewport.showScalarPlane. Reuse the record until the source plane changes.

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
        plane (:,:) {mustBeNumeric,mustBeReal,mustBeNonempty}
    end

    % Keep the original sample precision for limits, LUT mapping and pixel reads.
    sampleType = string(class(plane));
    mustBeMember(sampleType,["uint8","uint16","int16","single","double"]);

    % Transpose before flattening to put each source row in contiguous bytes.
    rowMajor = full(plane.');
    [~,~,byteOrder] = computer;
    if byteOrder == 'B'
        rowMajor = swapbytes(rowMajor);
    end

    % Send plain transport values through uihtml without one number per pixel.
    bytes = typecast(rowMajor(:),'uint8');
    data = struct('sourceSize',[size(plane,2),size(plane,1)], ...
        'sampleType',sampleType,'samples',string(matlab.net.base64encode(bytes)));
end
