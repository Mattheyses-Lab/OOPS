classdef ChooseColormap < matlabx.ui.axes.ImageAxesTool
%CHOOSECOLORMAP Axes tool for choosing the current component colormap.
% matlabx.ui.axes.tools.image.ChooseColormap
% when button pushed:
%   Open colormap selector and set colormap for current channel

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

    methods

        function obj = ChooseColormap(host)
            obj@matlabx.ui.axes.ImageAxesTool(host, "ChooseColormap", ...
                'Tooltip','Choose colormap', ...
                'Icon',matlabx.internal.Paths.icons('ChooseColormapWhiteFGTransparentBG.svg'), ...
                'LightThemeIcon', matlabx.internal.Paths.icons('ChooseColormapBlackFGTransparentBG.svg'), ...
                'DarkThemeIcon', matlabx.internal.Paths.icons('ChooseColormapWhiteFGTransparentBG.svg'), ...
                'Style','push', ...
                'Priority',1);
        end

        % Called when button is pushed
        function onPush(obj)
            obj.Host.chooseColormap();
        end

        % Called AFTER installed from Host, use for any extra required startup actions
        function onInstall(~), end

        % Called AFTER uninstalled from Host, use for any extra required cleanup actions
        function onUninstall(~), end

    end

    %% Teardown
    methods (Access = protected)

        % % called at the beginning of superclass delete()
        % function teardown(obj)
        %     % here is where you can perform any cleanup before object deletion
        % end

    end

end
