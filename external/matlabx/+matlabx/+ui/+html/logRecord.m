function record = logRecord(entry)
%LOGRECORD Convert a logger entry to text the HTML console can display.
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

    % Retain exception metadata without serializing arbitrary log payloads.
    details = strings(0,1);
    data = entry.data;
    if isstruct(data) && isscalar(data)
        if isfield(data,'identifier') && ~isempty(data.identifier)
            details(end+1) = string(data.identifier);
        end
        if isfield(data,'stack') && isstruct(data.stack) && all(isfield(data.stack,{'name','file','line'}))
            % Preserve stack order and format each frame without growing the array.
            stack = data.stack;
            frames = string({stack.name}) + " (" + string({stack.file}) + ":" + [stack.line] + ")";
            details = [details(:); frames(:)];
        end
    end
    record = struct('time',string(entry.t,"HH:mm:ss.SSS"),'level',entry.level, ...
        'message',join(entry.msg(:),newline),'source',entry.source,'tag',entry.tag, ...
        'details',join(details,newline));
end
