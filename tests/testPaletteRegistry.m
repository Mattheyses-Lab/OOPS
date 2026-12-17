function tests = testPaletteRegistry
%TESTPALETTEREGISTRY Verify discovery and loading of runtime palettes.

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
% with this program. If not, see <https://www.gnu.org/licenses/>.

    tests = functiontests(localfunctions);
end

function testMATLABPalettes(t)
%TESTMATLABPALETTES Verify the catalog and the original swatch order.
    import matlabx.colors.palettes.Registry

    % Names are returned in alphabetical order.
    expected = ["dye","earth","gem","gem12","glow","glow12","meadow","reef","sail"];
    t.verifyTrue(ismember("MATLAB",Registry.categories()));
    t.verifyEqual(Registry.names("MATLAB"),expected);

    for name = expected
        t.verifyTrue(Registry.has(name,"MATLAB"));
        t.verifyEqual(Registry.colors(name,"MATLAB"),orderedcolors(name));
        t.verifyEqual(Registry.fileFor(name,"MATLAB"),"");
    end
end
