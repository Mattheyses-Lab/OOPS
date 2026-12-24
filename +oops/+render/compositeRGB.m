function rgb = compositeRGB(sourceID,inputs,maxSide)
%COMPOSITERGB Render a composite from named planes and display parameters.
    if ~isfield(inputs.Parameters,'Channels')
        rgb = oops.render.derivedRGB(sourceID,inputs.Planes,inputs.Parameters,maxSide);
        return;
    end
    % Read the recipe in channel order. Every entry names its plane and holds its display limits
    % and LUT.
    channels = inputs.Parameters.Channels;
    % Collect the planes by name so the blend follows the recipe rather than the struct field
    % order.
    planes = cellfun(@(channel) inputs.Planes.(channel.Name),channels,'UniformOutput',false);
    % Measure the common spatial dimensions using the first channel.
    extent = size(planes{1});
    % Cap the preview’s longest side while preserving its aspect ratio.
    scale = min(1,maxSide/max(extent));
    if scale < 1
        rows = round(linspace(1,extent(1),max(1,round(scale*extent(1)))));
        columns = round(linspace(1,extent(2),max(1,round(scale*extent(2)))));
        planes = cellfun(@(plane) plane(rows,columns),planes,'UniformOutput',false);
    end
    % Pass the maps and limits in the same order as their corresponding image planes.
    maps = cellfun(@(channel) channel.Map,channels,'UniformOutput',false);
    limits = cellfun(@(channel) channel.Limits,channels,'UniformOutput',false);
    rgb = oops.render.channelComposite(planes,maps,limits);
end
