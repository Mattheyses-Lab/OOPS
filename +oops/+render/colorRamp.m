% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function map = colorRamp(color)
%COLORRAMP Construct a 256-row RGB lookup table from black to a component color.
% COLOR is a MATLABX component color name or an RGB triplet.

    % Unit RGB triplet at the bright end of the ramp.
    if isnumeric(color)
        rgb = reshape(double(color),1,3);
    else
        [~,rgb] = matlabx.image.normalizeComponentColor(color);
    end

    % One RGB row per evenly spaced brightness level.
    map = linspace(0,1,256)'.*rgb;
end
