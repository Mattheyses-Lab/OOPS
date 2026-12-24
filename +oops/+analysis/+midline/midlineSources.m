function [channels,definitions] = midlineSources(image,settings)
%MIDLINESOURCES Resolve scan planes in project channel order.
    % Ordered plane keys understood by objectMidlineScan. These keys identify data, including auxiliary channel IDs.
    channels = strings(1,0);
    if contains(lower(settings.Source),"order"), channels(end+1) = "Order"; end
    % True when the chosen mode includes the primary average-intensity plane.
    primary = contains(settings.Source,"Intensity");
    if primary, channels(end+1) = "Intensity"; end
    % Auxiliary channel definitions paired with the trailing Auxiliary keys and used for plot names and colors.
    definitions = oops.model.ChannelDefinition.empty(0,1);
    if startsWith(settings.Source,"Auxiliary") || (primary && settings.IncludeAuxiliary)
        % Start with channels in project order, then keep only those assigned to this image.
        definitions = image.Parent.Parent.Channels.Channels;
        definitions = definitions(ismember(oops.model.internal.ids(definitions), ...
            string({image.AuxiliaryChannels.ChannelID})));
        channels = [channels,reshape("Auxiliary:"+oops.model.internal.ids(definitions),1,[])];
    end
end
