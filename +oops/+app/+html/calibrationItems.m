% Object-Oriented Polarization Software (OOPS)
% SPDX-License-Identifier: GPL-3.0-or-later

function items = calibrationItems(calibrations)
%CALIBRATIONITEMS Serialize calibration IDs and source paths for group editors.

    items = repmat(struct('ID',"",'Name',"",'FilePath',""),size(calibrations));
    for k = 1:numel(calibrations)
        calibration = calibrations(k);
        items(k).ID = calibration.ID;
        items(k).Name = calibration.Name;

        % The source path distinguishes files that share a basename.
        input = calibration.Input;
        if input.IsFileBacked
            items(k).FilePath = string(input.Source.FilePath);
        end
    end
end
