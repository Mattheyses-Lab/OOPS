% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function [mappings,preview] = primaryImportMappings(inputs,imageNames,registry,progress)
%PRIMARYIMPORTMAPPINGS Prepare semantic channel mappings for polarization import.

if numel(inputs) ~= numel(imageNames)
    error('oops:app:PrimaryChannelInputCountMismatch','Every primary input needs one image name.');
end

oops.Log.INFO(sprintf('Preparing primary import for %d image(s).',numel(inputs)));

% One mapping row belongs to each selected input and survives list navigation.
% Allocate a mapping slot for each source. Primary inputs contribute exactly one semantic channel
% row.
mappings = cell(numel(inputs),1);

for inputIndex = 1:numel(inputs)
    oops.runtime.updateProgress(progress,sprintf( ...
        'Image %d/%d: %s\nPreparing channel mapping...', ...
        inputIndex,numel(inputs),imageNames(inputIndex)), ...
        .75*(inputIndex-1)/max(1,numel(inputs)));
    [sourceName,sourceColor] = sourceChannelMetadata(inputs(inputIndex));

    % Reuse a project definition with the acquisition name when it already exists.
    definition = registry.findByName(sourceName);

    if isempty(definition)
        % Use the new-channel entry when no project definition matches.
        selectedChannel = "New channel...";

        % Seed the proposed channel name and color from the file metadata.
        projectName = sourceName;
        projectColor = sourceColor;
    else
        selectedChannel = definition.Name;
        projectName = definition.Name;
        projectColor = canonicalColor(definition.Color,"gray");
    end

    mappings{inputIndex} = table( ...
        sourceName, ...
        selectedChannel, ...
        projectName, ...
        projectColor, ...
        'VariableNames',{'SourceChannel','ProjectChannel','Name','Color'});
end

% Return the preview calculation separately so the importer reads pixels only when the user visits
% a file.
preview = @averagePreview;
end

function [name,color] = sourceChannelMetadata(input)
%SOURCECHANNELMETADATA Read the first polarization frame's acquisition metadata.

% Get the four polarization addresses in canonical C, Z, T order.
locations = oops.io.fourAngleLocations(input);

% Read metadata from the component containing the first polarization angle.
component = input.getComponent(locations(1,1));

% Use a trimmed acquisition label for registry lookup and the proposed channel name.
name = strtrim(string(component.Name));

if name == ""
    name = "Primary channel";
end

color = canonicalColor(component.Color,"gray");
end

function color = canonicalColor(value,fallback)
%CANONICALCOLOR Convert metadata RGB to a supported component color name.

color = oops.render.canonicalComponentColor(value);

if color == ""
    color = string(fallback);
end
end

function [data,average] = averagePreview(input)
%AVERAGEPREVIEW Keep the exact raw average separate from the display pixels.

% Read the ordered four-angle stack and compute its raw mean in double precision.
average = mean(oops.io.readStack(input),3);

% Get the four polarization addresses in canonical C, Z, T order.
locations = oops.io.fourAngleLocations(input);

% Use the first polarization component’s storage class for the view copy.
displayClass = input.getComponentClass(locations(1,1));

% Create a detector-class preview while returning the unrounded mean separately for import.
values = cast(average,displayClass);
data = matlabx.image.Image5D.fromComponents(values,Names="Average intensity");
end
