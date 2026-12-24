% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function value = emptyMask()
%EMPTYMASK Initialize the mask cache before it has an owner or encoded pixels.

    value = struct('ID',"",'Mask',[],'Payload',[]);
end
