function samples = scalarDisplaySamples(pixels,sourceID)
%SCALARDISPLAYSAMPLES Choose a browser transport type for one scalar plane.

    % Keep the original numeric type when it is supported by the browser bridge.
    samples = pixels;

    if ismember(sourceID,["Order","CropOrder","Azimuth","CropAzimuth", ...
            "IntensityWeightedOrder","IntensityWeightedAzimuth","AzimuthOrderIntensityHSV"])
        % Send order, azimuth, and derived display planes as 32-bit floats. Model arrays retain
        % their original precision.
        samples = single(pixels);
    elseif islogical(pixels)
        % Send binary mask samples as byte values of zero and one.
        samples = uint8(pixels);
    elseif ~ismember(string(class(pixels)),["uint8","uint16","int16","single","double"])
        % Use a supported floating-point type for scalar storage classes the bridge cannot read
        % directly.
        samples = double(pixels);
    end
end
