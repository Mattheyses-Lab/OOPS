function data = themeData(selection)
%THEMEDATA Prepare a MATLABX theme for the HTML workspace bridge.
%   DATA = matlabx.ui.html.themeData(SELECTION) accepts any theme supported
%   by matlabx.ui.themes.resolve. With no selection, resolve the MATLABX
%   default preference, falling back to the light browser palette when it
%   is unset. Send DATA to applyHTMLTheme in the workspace to
%   update that document without changing the global MATLAB preference.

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
        selection = []
    end

    % Resolve the theme once and transfer only its plain appearance values.
    theme = matlabx.ui.themes.resolve([],selection);
    if isempty(theme)
        data = struct('ColorScheme',"light");
        return
    end
    data = struct('ID',theme.ID,'ColorScheme',theme.MATLABTheme, ...
        'Colors',theme.HTMLColors,'FontSize',theme.FontSize);
end
