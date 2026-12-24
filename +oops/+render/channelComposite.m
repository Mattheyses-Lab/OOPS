function rgb = channelComposite(planes,maps,limits)
%CHANNELCOMPOSITE Scale and color each scalar plane, then sum the RGB channels.
    % Create three output color planes with the same row and column dimensions as the input
    % channels.
    rgb = zeros([size(planes{1}),3],'single');
    for k = 1:numel(planes)
        % Retrieve this channel’s RGB lookup table and numeric display range.
        map = maps{k};
        % Map the lower and upper display limits to zero and one.
        range = limits{k};
        % Normalize intensity samples before clipping them to the LUT bounds.
        scaled = (double(planes{k})-range(1))/diff(range);
        scaled(~isfinite(scaled)) = 0;
        % Convert the normalized values to one-based LUT row indices.
        indices = 1+round(max(0,min(1,scaled))*(size(map,1)-1));
        rgb = rgb + reshape(single(map(indices(:),:)),size(rgb));
    end
    % Clip the sum so overlapping bright channels stay within the displayable RGB range.
    rgb = min(rgb,1);
end
