function component = accordion(parent,sections,style)
%ACCORDION Create an experimental HTML accordion in a MATLAB UI container.
%   COMPONENT = ACCORDION(PARENT,SECTIONS) accepts a struct array with Title
%   and Text fields. The returned uihtml fills its cell in a grid layout.
%   If the parent is a figure, use a grid layout or set Position explicitly.
%   Style name-value options are BackgroundColor, HeaderColor,
%   HoverHeaderColor, PaneColor, TextColor, and BorderColor (RGB in [0,1]),
%   plus FontSize, Padding, SectionSpacing, BorderWidth, and BorderRadius
%   (CSS pixels). Empty colors use the HTML document's defaults.
%   To update an existing accordion, edit component.Data.Style and assign
%   the updated Data struct back to the component. Data.Sections holds the
%   section content.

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
        parent
        sections struct
        style.BackgroundColor double {matlabx.internal.mustBeOptionalRGB} = []
        style.HeaderColor double {matlabx.internal.mustBeOptionalRGB} = []
        style.HoverHeaderColor double {matlabx.internal.mustBeOptionalRGB} = []
        style.PaneColor double {matlabx.internal.mustBeOptionalRGB} = []
        style.TextColor double {matlabx.internal.mustBeOptionalRGB} = []
        style.BorderColor double {matlabx.internal.mustBeOptionalRGB} = []
        style.FontSize (1,1) double {mustBePositive,mustBeFinite} = 14
        style.Padding (1,1) double {mustBeNonnegative,mustBeFinite} = 12
        style.SectionSpacing (1,1) double {mustBeNonnegative,mustBeFinite} = 6
        style.BorderWidth (1,1) double {mustBeNonnegative,mustBeFinite} = 1
        style.BorderRadius (1,1) double {mustBeNonnegative,mustBeFinite} = 6
    end

    % Locate the local HTML document alongside this factory.
    source = fullfile(fileparts(mfilename('fullpath')),'accordion.html');

    % Send appearance and content together through the uihtml data bridge.
    data = struct('Sections',sections,'Style',style);
    component = uihtml(parent,HTMLSource=source,Data=data);
end
