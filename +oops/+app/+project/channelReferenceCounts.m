% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function [primary,auxiliary] = channelReferenceCounts(project,id)
%CHANNELREFERENCECOUNTS Count primary and auxiliary image assignments.

    primary = 0;
    auxiliary = 0;

    for group = reshape(project.Groups,1,[])
        for image = reshape(group.Images,1,[])
            primary = primary+double(image.PrimaryChannelID == id);
            auxiliary = auxiliary+double( ...
                any(string({image.AuxiliaryChannels.ChannelID}) == id));
        end
    end
end
