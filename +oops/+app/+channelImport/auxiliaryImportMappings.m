% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function [sources,names,mappings] = auxiliaryImportMappings(files,registry,progress)
%AUXILIARYIMPORTMAPPINGS Open source metadata and prepare auxiliary channel mappings.

oops.Log.INFO(sprintf('Preparing auxiliary import for %d image(s).',numel(files)));

% Preallocate an empty column of Image5D handles. Each selected filename gets one handle.
sources = matlabx.image.Image5D.empty(0,1);

try
    for k = 1:numel(files)
        oops.runtime.updateProgress(progress,sprintf( ...
            'File %d/%d: %s\nReading image metadata...', ...
            k,numel(files),files(k)),.6*(k-1)/max(1,numel(files)));
        % Open the metadata for file k. The returned handle reads pixel planes on demand when the
        % preview requests them.
        sources(k,1) = matlabx.image.Image5D.fromFile(files(k));
    end
catch ME

    % Release the sources already opened before propagating the failed file read.
    for openedSource = reshape(sources,1,[])
        openedSource.unload();
    end

    rethrow(ME);
end

% Allocate one table slot per file. Table row c will describe component c of that file.
mappings = cell(numel(files),1);

% Canonical color labels accepted by the preview and mapping controls.
allowedColorNames = matlabx.image.componentColorNames();

for k = 1:numel(files)
    oops.runtime.updateProgress(progress,sprintf( ...
        'File %d/%d: %s\nPreparing channel mappings...', ...
        k,numel(files),files(k)),.6+.2*(k-1)/max(1,numel(files)));
    % Read component metadata for the current file to initialize its mapping table.
    source = sources(k);

    % Allocate one acquisition name and one proposed display color per component.
    sourceNames = strings(source.NumComponents,1);

    % Store canonical color names here so the dialog can select a matching dropdown item.
    sourceColors = strings(source.NumComponents,1);

    for c = 1:source.NumComponents
        % Use the acquisition label when it is present. Number unnamed components in file order.
        sourceNames(c) = strtrim(source.getComponentName(c));

        if sourceNames(c) == ""
            sourceNames(c) = "Channel " + string(c);
        end

        % Look up the acquisition name in the project channel registry. An existing definition supplies the color used by other images with this channel.
        definition = registry.findByName(sourceNames(c));

        if ~isempty(definition)
            rgb = definition.Color;
        else
            % Read the color recorded for this component when the registry has no matching name.
            component = source.getComponent(c);
            rgb = component.Color;
        end

        % Cycle through the available colors if the file and registry have no RGB value.
        if isempty(rgb)
            sourceColors(c) = allowedColorNames(1+mod(c-1,numel(allowedColorNames)));
        else
            sourceColors(c) = oops.render.canonicalComponentColor(rgb);

            if sourceColors(c) == "", sourceColors(c) = "gray"; end
        end
    end

    % Seed the project-channel name from the acquisition name and leave every Import checkbox off
    % until the user opts in.
    mappings{k} = table( ...
        sourceNames, ...
        false(source.NumComponents,1), ...
        sourceNames, ...
        sourceColors, ...
        'VariableNames',{'SourceChannel','Import','ProjectChannel','Color'});
end

% Keep the basename and extension for the source list. The full paths are already held by the
% Image5D sources.
[~,base,extension] = fileparts(files);
names = base+extension;
end
