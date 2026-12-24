function samples = scalarDisplaySamples(pixels,sourceID)
%SCALARDISPLAYSAMPLES Choose a browser transport type for one scalar plane.
    samples = pixels;
    if ismember(sourceID,["Order","CropOrder","Azimuth","CropAzimuth", ...
            "IntensityWeightedOrder","IntensityWeightedAzimuth","AzimuthOrderIntensityHSV"])
        samples = single(pixels);
    elseif islogical(pixels)
        samples = uint8(pixels);
    elseif ~ismember(string(class(pixels)),["uint8","uint16","int16","single","double"])
        samples = double(pixels);
    end
end
