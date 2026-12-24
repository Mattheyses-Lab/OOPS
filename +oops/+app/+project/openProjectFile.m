% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function [project,resolution] = openProjectFile(filename,locateSources,startProgress)
%OPENPROJECTFILE Load a project, with one opt-in search for relocated sources.

% LOCATESOURCES receives the missing-source message and initial search folder.
% It returns the chosen folder, or an empty string when the user cancels.

    try
        % Attempt a normal load using the source paths stored in the project.
        [project,resolution] = loadWithProgress("");
    catch exception
        if ~strcmp(exception.identifier,'oops:project:MissingSources')
            rethrow(exception);
        end

        % Ask for a new search directory only after source resolution fails. Start the picker in
        % the project’s directory.
        folder = locateSources(string(exception.message),fileparts(filename));

        if folder == ""
            % Represent a canceled search with an empty project handle so the caller can retain
            % its active project.
            project = oops.model.Project.empty();
            resolution = struct();
            return;
        end

        [project,resolution] = loadWithProgress(folder);
    end

    function [next,detail] = loadWithProgress(searchRoot)
        % Hold the progress cleanup object for the duration of this read, including any failure.
        [progress,cleanup] = startProgress("Opening project"); %#ok<NASGU>
        [next,detail] = oops.io.project.load(filename,SearchRoot=searchRoot,Progress=progress);
    end
end
