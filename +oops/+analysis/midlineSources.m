function [channels,definitions] = midlineSources(image,settings)
%MIDLINESOURCES Resolve scan planes in project channel order.
    channels = strings(1,0);
    if contains(lower(settings.Source),"order"), channels(end+1) = "Order"; end
    primary = contains(settings.Source,"Intensity");
    if primary, channels(end+1) = "Intensity"; end
    definitions = oops.model.ChannelDefinition.empty(0,1);
    if startsWith(settings.Source,"Auxiliary") || (primary && settings.IncludeAuxiliary)
        definitions = image.Parent.Parent.Channels.Channels;
        definitions = definitions(ismember(oops.model.internal.ids(definitions), ...
            string({image.AuxiliaryChannels.ChannelID})));
        channels = [channels,reshape("Auxiliary:"+oops.model.internal.ids(definitions),1,[])];
    end
end
