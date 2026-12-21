function rgb = channelComposite(planes,maps,limits)
%CHANNELCOMPOSITE Scale and color each scalar plane, then sum the RGB channels.
    rgb = zeros([size(planes{1}),3],'single');
    for k = 1:numel(planes)
        map = maps{k};
        range = limits{k};
        scaled = (double(planes{k})-range(1))/diff(range);
        scaled(~isfinite(scaled)) = 0;
        indices = 1+round(max(0,min(1,scaled))*(size(map,1)-1));
        rgb = rgb + reshape(single(map(indices(:),:)),size(rgb));
    end
    rgb = min(rgb,1);
end
