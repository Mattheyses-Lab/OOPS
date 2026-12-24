function map = componentMap(info,index,sourceID)
%COMPONENTMAP Follow the configured component color or lookup table.
    map = info.Colormap;
    if sourceID ~= "Channels" && info.ComponentColorMode == "colors" && numel(info.ComponentColors) >= index
        color = info.ComponentColors{index};
        if ~isnumeric(color)
            if string(color) == "gray"
                color = [1 1 1];
            else
                color = matlabx.colors.names.toRGB(string(color),Palette="MATLAB");
            end
        end
        map = oops.render.colorRamp(color);
    elseif isfield(info,'ComponentColormaps') && numel(info.ComponentColormaps) >= index ...
            && ~isempty(info.ComponentColormaps{index})
        map = info.ComponentColormaps{index};
    end
end
