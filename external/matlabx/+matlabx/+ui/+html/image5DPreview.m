function [preview,sourceSize] = image5DPreview(pixels,purpose)
%IMAGE5DPREVIEW Sample complete source rows and columns for a viewport preview.
%   PURPOSE is "navigation", "scalar-drag", or "composite-drag".
%   SOURCESIZE always describes the original raster as [width height].
%   Color mapping and PNG encoding are supplied by the app.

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
        pixels {mustBeNonempty}
        purpose (1,1) string {mustBeMember(purpose,["navigation","scalar-drag","composite-drag"])}
    end

    % Follow the reference's nearest-neighbor preview geometry.
    [height,width,~] = size(pixels);
    sourceSize = [width,height];
    maxSide = 256;
    if purpose == "scalar-drag", maxSide = 512; end
    scale = min(1,maxSide/max(height,width));
    preview = pixels;
    if scale < 1
        rows = round(linspace(1,height,max(1,round(height*scale))));
        columns = round(linspace(1,width,max(1,round(width*scale))));
        preview = pixels(rows,columns,:);
    end
end
