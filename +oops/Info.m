% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef Info
%INFO Central application identity and independently controlled format generations.

    properties (Constant)
        Name (1,1) string = "OOPS"
        Version (1,1) string = "2.0.0-beta.1" % application release, including any prerelease suffix
        MainFigureTag (1,:) char = 'oops.main'

        % Bump only when launch must repeat setup, dependency initialization,
        % or installation checks.
        RequiredSetupVersion (1,1) string = "2.0.0"

        % Shape and meaning of app settings and embedded project settings.
        SettingsSchemaVersion (1,1) string = "2.0.0"

        % Generation of the application constructor defaults.
        FactoryDefaultsVersion (1,1) string = "2.0.0"

        % Saved project layout, independent of settings and release versions.
        ProjectSchemaVersion (1,1) string = "2.0.0"
    end
end
