function png = encodeMask(mask)
%ENCODEMASK Encode a logical image mask for an HTML viewport.
%   PNG = matlabx.ui.html.encodeMask(MASK) returns a base64 PNG. True pixels
%   have opaque alpha and false pixels have transparent alpha. Pass PNG to
%   viewport.setMask after loading an image of the same source dimensions.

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
        mask (:,:) logical {mustBeNonempty}
    end

    % Write a grayscale PNG whose alpha carries the logical mask.
    temporary = string(tempname) + ".png";
    removeFile = onCleanup(@() deleteTemporary(temporary));
    alpha = uint8(mask) .* uint8(255);
    imwrite(zeros(size(mask),'uint8'),temporary,Alpha=alpha);

    % Read the encoded bytes without retaining a MATLAB-side graphics object.
    [stream,message] = fopen(temporary,'rb');
    assert(stream > 0,'%s',message);
    closeStream = onCleanup(@() fclose(stream));
    bytes = fread(stream,Inf,'*uint8');
    png = string(matlab.net.base64encode(bytes));
    clear closeStream removeFile
end

function deleteTemporary(path)
%DELETETEMPORARY Remove the intermediate PNG if it was created.
    if isfile(path), delete(path); end
end
