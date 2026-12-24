% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function values = objectValues(members,property)
%OBJECTVALUES Read scalar object and auxiliary measurements uniformly.

    % Classify the property key. An auxiliary key carries the channel ID needed to look up its signal mean.
    [auxiliary,channelID] = oops.model.ObjectMeasurements.isAuxiliary(property);

    % Read one scalar per object in input order. Ordinary keys name properties on the object itself.
    if auxiliary
        values = arrayfun(@(member) member.auxiliarySignalMean(channelID),members(:));
    else
        values = arrayfun(@(member) member.(property),members(:));
    end
end
