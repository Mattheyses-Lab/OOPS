% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function data = emptyFrame(request)
%EMPTYFRAME Initialize the reply envelope before resolving a requested image or plot.

    data = struct('Pane',request.pane,'Request',request.request,'Message',"",'Title',"", ...
        'PNG',"",'Counts',[1 1 1],'Indices',[1 1 1],'Token',0, ...
        'SourceSize',[],'Origin',[0 0],'LinkKey',"",'Plot',[],'PlotKey',"");
end
