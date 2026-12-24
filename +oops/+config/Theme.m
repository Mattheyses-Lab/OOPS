% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef Theme < handle
%THEME Persist the MATLABX preset ID and explicit workspace role overrides.

    properties (SetAccess=private)
        % Preset identifier used to look up the base theme in the MATLABX registry.
        ThemeID (1,1) string = "dark"
        % Explicit theme role values layered over that preset.
        Overrides (1,1) struct = struct()
    end

    events
        Changed
        ThemeChanged
    end

    methods
        function theme = resolve(obj)
        %RESOLVE Get the shared theme, including its HTML color values.
            theme = matlabx.ui.themes.Registry.get(obj.ThemeID,obj.Overrides);
        end

        function values = toStruct(obj)
        %TOSTRUCT Snapshot the preset ID and explicit overrides.
            values = struct('ThemeID',obj.ThemeID,'Overrides',obj.Overrides);
        end

        function fromStruct(obj,values)
        %FROMSTRUCT Validate and apply both parts of the theme selection together.
            validateattributes(values,{'struct'},{'scalar'});
            % Candidate preset ID and overrides, initialized from the current selection.
            id = obj.ThemeID;
            overrides = obj.Overrides;
            if isfield(values,'ThemeID'), id = string(values.ThemeID); end
            if isfield(values,'Overrides'), overrides = values.Overrides; end
            matlabx.ui.themes.Registry.get(id,overrides);
            % Snapshot provided to listeners as the old value of the theme selection.
            previous = obj.toStruct();
            obj.ThemeID = id;
            obj.Overrides = overrides;
            % Committed theme selection, compared with the old snapshot before notifying listeners.
            next = obj.toStruct();
            if ~isequaln(previous,next)
                % Settings event carrying the old and new theme snapshots.
                event = oops.config.ChangeEvent("Theme","Selection",previous,next);
                notify(obj,'ThemeChanged',event);
                notify(obj,'Changed',event);
            end
        end
    end
end
