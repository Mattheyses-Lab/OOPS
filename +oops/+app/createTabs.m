% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function [tabs,panes] = createTabs(parent,names)
%CREATETABS Create themed tab panes in the caller's layout.

    tabs = matlabx.ui.container.TabGroup(parent,BorderWidth=0);
    panes = cell(1,numel(names));
    for k = 1:numel(names)
        panes{k} = tabs.addTab(names(k));
    end
end
