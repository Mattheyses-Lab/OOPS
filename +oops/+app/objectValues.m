function values = objectValues(members,property)
%OBJECTVALUES Read scalar object and auxiliary measurements uniformly.
    [auxiliary,channelID] = oops.model.ObjectMeasurements.isAuxiliary(property);
    if auxiliary
        values = arrayfun(@(member) member.auxiliarySignalMean(channelID),members(:));
    else
        values = arrayfun(@(member) member.(property),members(:));
    end
end
