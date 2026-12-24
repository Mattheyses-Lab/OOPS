% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function map = channelMap(channel,mode)
%CHANNELMAP Resolve the display LUT for a project intensity channel.
% An empty channel uses a grayscale lookup table.

    if isempty(channel)
        map = gray(256);
    elseif mode == "luts"
        map = matlabx.colors.maps.Registry.map(channel.Colormap,channel.ColormapCategory);
    else
        map = oops.render.colorRamp(channel.Color);
    end
end
