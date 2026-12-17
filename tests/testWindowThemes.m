function tests = testWindowThemes
%TESTWINDOWTHEMES Verify theme inheritance and isolation between owner figures.

% matlabx - MATLAB utilities for app building, image display, and analysis.
% Copyright (C) 2026 William Dean
%
% This program is free software; you can redistribute it and/or modify it
% under the terms of the GNU General Public License as published by the Free
% Software Foundation; either version 2 of the License, or (at your option)
% any later version.
%
% This program is distributed in the hope that it will be useful, but WITHOUT
% ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
% FOR A PARTICULAR PURPOSE. See the GNU General Public License for more
% details.
%
% You should have received a copy of the GNU General Public License along
% with this program; if not, see <https://www.gnu.org/licenses/>.

    tests = functiontests(localfunctions);
end

function testTwoOwnersOpenSameDialog(t)
    first = uifigure(Visible="off",Theme="dark");
    second = uifigure(Visible="off",Theme="light");
    t.addTeardown(@() delete(first));
    t.addTeardown(@() delete(second));

    % Each app associates its own resolved customization.
    firstTheme = matlabx.ui.themes.Registry.get("dark",struct('InputBackgroundColor',[.1 .2 .3]));
    secondSpec = struct('ID',"light",'Overrides',struct('InputBackgroundColor',[.8 .9 1]));
    matlabx.ui.themes.associate(first,firstTheme);
    matlabx.ui.themes.associate(second,secondSpec);

    firstWindow = matlabx.app.TextWindow(Title="First theme test",Owner=first);
    t.addTeardown(@() delete(firstWindow));
    secondWindow = matlabx.app.TextWindow(Title="Second theme test",Owner=second);
    t.addTeardown(@() delete(secondWindow));
    explicitWindow = matlabx.app.TextWindow(Title="Explicit theme test",Owner=first,Theme="light");
    t.addTeardown(@() delete(explicitWindow));

    checkWindow("First theme test","dark",[.1 .2 .3]);
    checkWindow("Second theme test","light",[.8 .9 1]);
    light = matlabx.ui.themes.Registry.get("light");
    checkWindow("Explicit theme test","light",light.Colors.InputBackgroundColor);
    t.verifyEqual(matlabx.ui.themes.resolve(first).Colors,firstTheme.Colors);
    t.verifyEqual(matlabx.ui.themes.resolve(second).Colors.InputBackgroundColor,[.8 .9 1]);

    function checkWindow(name,base,inputColor)
    %CHECKWINDOW Compare native appearance and explicit control styling.
        fig = findall(groot,Type="figure",Name=name);
        t.assertNumElements(fig,1);
        field = findall(fig,Type="uitextarea");
        t.verifyEqual(string(fig.Theme.BaseColorStyle),base);
        t.verifyEqual(field.BackgroundColor,inputColor);
    end
end
