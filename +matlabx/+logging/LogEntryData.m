classdef LogEntryData < event.EventData
%LOGENTRYDATA Expose the structured entry published by Logger.EntryAdded.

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

    properties (SetAccess=immutable)
        % Entry with the same fields as Logger.Entries.
        Entry (1,1) struct
    end

    methods
        function obj = LogEntryData(entry)
        %LOGENTRYDATA Store the entry for logger subscribers.
            obj.Entry = entry;
        end
    end
end
