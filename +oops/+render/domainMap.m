% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function map = domainMap(settings,domain)
%DOMAINMAP Resolve the map for a displayed scalar order, azimuth, or mask plane.
% Signed azimuth display uses the centered image map. Composite recipes that
% address azimuth by axial phase use the unshifted map directly.

    if settings.Display.(domain+"ColorMode") == "colors"
        map = oops.render.colorRamp(settings.Colormaps.(domain+"Color"));
    elseif domain == "Azimuth"
        map = oops.render.azimuthImageColormap(settings.Colormaps);
    else
        map = oops.render.colormap(settings.Colormaps,domain);
    end
end
