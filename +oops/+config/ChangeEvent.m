% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef (ConstructOnLoad) ChangeEvent < event.EventData
    %CHANGEEVENT Same payload shape as DesmoSTORM settings events.

    properties (SetAccess=private)
        % Name of the settings domain that owns the changed property.
        Domain (1,1) string
        % Name of the changed property within that domain.
        Name (1,1) string
        % Property value before the change.
        OldValue
        % Property value after the change.
        NewValue
    end

    methods

        function obj = ChangeEvent(domain, name, oldValue, newValue)
        %CHANGEEVENT Describe one nested setting change for controller listeners.

            obj.Domain = domain;
            obj.Name = name;
            obj.OldValue = oldValue;
            obj.NewValue = newValue;
        end

    end
end
