function tests = testImage5DBlends
%TESTIMAGE5DBLENDS Check known RGB bytes for the MATLAB preview renderer.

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

function testKnownBlendPixels(testCase)
    % Reuse the same descriptor shape the browser receives over the bridge.
    d = @(name,limits) struct('plane',name,'limits',limits);
    red = struct('plane',"A",'limits',[0 1],'color',[1 0 0]);
    cyan = struct('plane',"B",'limits',[0 1],'color',[0 1 1]);
    white = struct('plane',"B",'limits',[0 1],'color',[1 1 1]);
    cases = {
        "alpha", struct('A',[0 1 1 1],'B',[1 1 1 1],'Mask',[0 1 .5 0]), ...
            struct('foreground',red,'background',cyan,'alpha',"Mask"), ...
            uint8([0 255 255;255 0 0;128 128 128;0 255 255]);
        "alpha", struct('A',[1 1],'B',[1 1]), ...
            struct('foreground',cyan,'background',red,'opacity',.25),uint8([191 64 64;191 64 64]);
        "additive", struct('A',[0 1 1],'B',[0 1 1]), ...
            struct('channels',[red white]),uint8([0 0 0;255 255 255;255 255 255]);
        "intensity-weighted", struct('A',[0 1 1 1],'B',[2 4 6 3]), ...
            struct('color',red,'weight',d("B",[2 6])),uint8([0 0 0;128 0 0;255 0 0;64 0 0]);
        "hsv", struct('A',[-1/6 1 7/6 0],'B',[2 2 2 0],'V',[2 2 2 2]), ...
            struct('h',d("A",[0 1]),'s',d("B",[0 2]),'v',d("V",[0 2])),uint8([255 0 255;255 0 0;255 255 0;255 255 255]);
        "difference", struct('A',uint16([0 100 20 5]),'B',uint16([100 0 19 5])), ...
            struct('a',"A",'b',"B",'limits',[0 100]),uint8([255 255 255;255 255 255;3 3 3;0 0 0]);
        "screen", struct('A',[1 1 0],'B',[0 1 0]), ...
            struct('channels',[red cyan]),uint8([255 0 0;255 255 255;0 0 0]);
        "screen", struct('A',[1 1],'B',[1 1]), ...
            struct('channels',[struct('plane',"A",'limits',[0 1],'color',[.5 0 0]), ...
                struct('plane',"B",'limits',[0 1],'color',[.5 0 0])]),uint8([191 0 0;191 0 0]);
        "intensity-weighted",struct('A',[1 1],'B',[NaN 1]), ...
            struct('color',red,'weight',d("B",[1 1])),uint8([0 0 0;0 0 0]);
    };
    for k = 1:size(cases,1)
        [mode,planes,parameters,expected] = cases{k,:};
        rgb = matlabx.ui.html.renderImage5DBlend(mode,planes,parameters);
        verifyEqual(testCase,reshape(rgb,[],3),expected,"Unexpected pixels for " + mode);
    end
end
