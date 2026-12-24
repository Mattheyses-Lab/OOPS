% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function fig = launch(opts)
%LAUNCH Open the OOPS workspace or focus the existing main window.
% Provide Project or File to start with specific project data.

    arguments
        opts.Project oops.model.Project = oops.model.Project.empty()
        opts.File (1,1) string = ""
        opts.Visible (1,1) matlab.lang.OnOffSwitchState = "on"
    end

    fig = oops.app.window.getMainFigure();
    if ~isempty(fig)
        if ~isempty(opts.Project) || opts.File ~= ""
            error('oops:app:AlreadyOpen','Close the current workspace before launching another project.');
        end
        oops.app.window.focusMainFigure();
        return;
    end

    fig = oops.app.html.launch(Project=opts.Project,File=opts.File,Visible=opts.Visible);
end
