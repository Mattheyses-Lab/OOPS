function rgb = compositeRGB(sourceID,inputs,maxSide)
%COMPOSITERGB Render a viewport preview from OOPS planes using MATLABX blends.

    % Copy the named planes so preview sampling never changes the cached inputs.
    planes = inputs.Planes;
    names = fieldnames(planes);
    for k = 1:numel(names)
        name = names{k};
        if isempty(planes.(name))
            planes = rmfield(planes,name);
        elseif isfinite(maxSide)
            planes.(name) = matlabx.ui.html.image5DPreview(planes.(name),"composite-drag");
        end
    end

    % Translate OOPS display policy into the built-in blend's parameter record.
    settings = inputs.Parameters;
    if isfield(settings,'Channels')
        blend = "additive";
        channels = cellfun(@(channel) struct('plane',channel.Name, ...
            'limits',channel.Limits,'lut',channel.Map),settings.Channels);
        % Store the channel array in one descriptor.
        parameters = struct('channels',{channels});
    else
        intensity = struct('plane',"Intensity",'limits',settings.IntensityLimits);
        order = struct('plane',"Order",'limits',settings.OrderLimits);
        switch sourceID
            case "AzimuthOrderIntensityHSV"
                blend = "hsv";
                hue = struct('plane',"Azimuth");
                parameters = struct('h',hue,'s',order,'v',intensity);
            case "IntensityWeightedOrder"
                blend = "intensity-weighted";
                order.lut = settings.Map;
                parameters = struct('color',order,'weight',intensity);
            case "IntensityWeightedAzimuth"
                blend = "intensity-weighted";
                azimuth = struct('plane',"Azimuth",'lut',settings.Map);
                parameters = struct('color',azimuth,'weight',intensity);
        end
    end
    rgb = matlabx.ui.html.renderImage5DBlend(blend,planes,parameters);
end
