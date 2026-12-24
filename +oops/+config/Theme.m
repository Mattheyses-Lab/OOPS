% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef Theme < handle
%THEME Persist the MATLABX preset ID and explicit workspace role overrides.

    properties (SetAccess=private)
        ThemeID (1,1) string = "dark"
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
            id = string(values.ThemeID);
            overrides = values.Overrides;
            matlabx.ui.themes.Registry.get(id,overrides);
            previous = obj.toStruct();
            obj.ThemeID = id;
            obj.Overrides = overrides;
            next = obj.toStruct();
            if ~isequaln(previous,next)
                event = oops.config.ChangeEvent("Theme","Selection",previous,next);
                notify(obj,'ThemeChanged',event);
                notify(obj,'Changed',event);
            end
        end
    end
end
