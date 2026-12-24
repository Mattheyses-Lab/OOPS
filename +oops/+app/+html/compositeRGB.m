function rgb = compositeRGB(sourceID,inputs,maxSide)
%COMPOSITERGB Render the browser workspace composite from its cached inputs.
    if ~isfield(inputs.Parameters,'Channels')
        rgb = oops.render.derivedRGB(sourceID,inputs.Planes,inputs.Parameters,maxSide);
        return;
    end
    channels = inputs.Parameters.Channels;
    planes = cellfun(@(channel) inputs.Planes.(channel.Name),channels,'UniformOutput',false);
    extent = size(planes{1});
    scale = min(1,maxSide/max(extent));
    if scale < 1
        rows = round(linspace(1,extent(1),max(1,round(scale*extent(1)))));
        columns = round(linspace(1,extent(2),max(1,round(scale*extent(2)))));
        planes = cellfun(@(plane) plane(rows,columns),planes,'UniformOutput',false);
    end
    maps = cellfun(@(channel) channel.Map,channels,'UniformOutput',false);
    limits = cellfun(@(channel) channel.Limits,channels,'UniformOutput',false);
    rgb = oops.app.html.channelComposite(planes,maps,limits);
end
