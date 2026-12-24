% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function images(project,fig,prompt,choose,browserProgress)
%IMAGES Collect export recipes and a destination before running the image exporter.

    types = ["average-intensity","mask","order","azimuth","auxiliary-individual","channels", ...
        "intensity-weighted-order","intensity-weighted-azimuth","azimuth-order-intensity-hsv"];
    labels = ["Average intensity","Mask","Order","Azimuth","Individual auxiliary channels","Channels", ...
        "Intensity-weighted order","Intensity-weighted azimuth","Azimuth-order-intensity HSV"];
    requested = prompt("image-export","Export images",struct( ...
        'Names',{cellstr(types)},'Labels',{cellstr(labels)}));
    if isempty(requested), return; end
    % Collect the ordered rows for the current operation or reply.
    rows = requested.Recipes(:);
    recipes = table(string({rows.ImageType})',string({rows.Format})', ...
        string({rows.Scaling})',string({rows.AutoMethod})', ...
        VariableNames=["ImageType","Format","Scaling","AutoMethod"]);
    recipes.ApplyMask = reshape(logical([rows.ApplyMask]),[],1);

    % Use the directory selected by the user for this file operation.
    folder = oops.app.window.withDialogFocus(fig,@uigetdir,pwd,'Export images');

    if isequal(folder,0), return; end
    [progress,cleaner] = browserProgress("Exporting images"); %#ok<NASGU>
    % Keep file writing in the headless exporter. The workspace only handles
    % recipe selection, collision confirmation, progress, and summary logging.
    summary = oops.export.images(project,string(folder),recipes, ...
        ImageFolders=requested.ImageFolders,Progress=progress,ResolveCollision=@exportCollision);

    if ~isempty(summary)
        oops.Log.INFO(sprintf('Image export complete: %d exported, %d skipped.', ...
            summary.Exported,summary.Skipped));
    end

    function action = exportCollision(count)
    %EXPORTCOLLISION Choose how to handle collisions before writing any files.

        action = lower(choose("Existing export files", ...
            sprintf('%d export destination(s) already exist.',count),["Cancel","Skip","Overwrite"]));
    end
end
