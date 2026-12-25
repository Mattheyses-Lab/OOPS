% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function presets = viewPresets()
%VIEWPRESETS Define each View menu entry and its ordered pane sources.

    % Definition order determines the order of entries in the View menu.
    % Sources are listed in the MATLABX layout's one-based pane order.
    presets = [
        struct('Name',"Inputs",'Layout',"side-by-side", ...
            'Sources',["Input","Calibration"])
        struct('Name',"Mask",'Layout',"side-by-side", ...
            'Sources',["AverageIntensity","Mask"])
        struct('Name',"Order",'Layout',"side-by-side", ...
            'Sources',["AverageIntensity","Order"])
        struct('Name',"Azimuth",'Layout',"side-by-side", ...
            'Sources',["AverageIntensity","Azimuth"])
        struct('Name',"Plots",'Layout',"side-by-side", ...
            'Sources',["Scatterplot","Swarmplot"])
        struct('Name',"Channels",'Layout',"side-by-side", ...
            'Sources',["AverageIntensity","Channels"])
        struct('Name',"Active object",'Layout',"left-stacked-right-grid", ...
            'Sources',["MidlineScan","IntensityFit","CropCorrected","CropOrder","CropMask","CropAzimuth"])
        struct('Name',"Object gallery",'Layout',"single", ...
            'Sources',"ObjectGallery")
        struct('Name',"Polar histogram",'Layout',"side-by-side", ...
            'Sources',["AverageIntensity","PolarHistogram"])
    ];
end
