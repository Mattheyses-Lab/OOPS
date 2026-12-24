% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function definitions = imageSources()
%IMAGESOURCES Catalog the full-image sources used by the workspace and renderer.
    ids = ["Input","Calibration","Corrected","AverageIntensity","Mask","Order","Azimuth", ...
        "Channels","IntensityWeightedOrder","IntensityWeightedAzimuth","AzimuthOrderIntensityHSV"];
    labels = ["Input","Calibration","Corrected","Average intensity","Mask","Order","Azimuth", ...
        "Channels","Intensity-weighted order","Intensity-weighted azimuth","Azimuth–order–intensity HSV"];
    definitions = struct('ID',cellstr(ids),'Label',cellstr(labels));
end
