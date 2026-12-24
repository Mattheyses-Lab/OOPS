% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

classdef Settings < handle
%SETTINGS Nested project-wide settings with app-default JSON persistence.
% Root listeners retain the same generic/domain-specific event payloads as
% DesmoSTORM. Child handles are read-only so subscriptions cannot go stale.

    properties (SetAccess=private)
        Segmentation oops.config.Segmentation
        LocalBackground oops.config.LocalBackground
        Display oops.config.Display
        IO oops.config.IO
        Colormaps oops.config.Colormaps
        Palettes oops.config.Palettes
        AzimuthDisplay oops.config.AzimuthDisplay
        ObjectDisplay oops.config.ObjectDisplay
        ObjectSelection oops.config.ObjectSelection
        ObjectIntensityProfile oops.config.ObjectIntensityProfile
        ObjectMidlineScan oops.config.ObjectMidlineScan
        PolarHistogram oops.config.PolarHistogram
        ScatterPlot oops.config.ScatterPlot
        SwarmPlot oops.config.SwarmPlot
        ScatterPlotAxes oops.config.ScatterPlotAxes
        SwarmPlotAxes oops.config.SwarmPlotAxes
        PolarHistogramAxes oops.config.PolarHistogramAxes
        ObjectIntensityProfileAxes oops.config.ObjectIntensityProfileAxes
        ObjectMidlineScanAxes oops.config.ObjectMidlineScanAxes
        Theme oops.config.Theme
        Clustering oops.config.Clustering
    end

    properties (Access=private, Transient)
        Listeners event.listener = event.listener.empty()
    end

    events
        Changed
        SegmentationChanged
        LocalBackgroundChanged
        DisplayChanged
        IOChanged
        ColormapsChanged
        PalettesChanged
        AzimuthDisplayChanged
        ObjectDisplayChanged
        ObjectSelectionChanged
        ObjectIntensityProfileChanged
        ObjectMidlineScanChanged
        PolarHistogramChanged
        ScatterPlotChanged
        SwarmPlotChanged
        ScatterPlotAxesChanged
        SwarmPlotAxesChanged
        PolarHistogramAxesChanged
        ObjectIntensityProfileAxesChanged
        ObjectMidlineScanAxesChanged
        ThemeChanged
        ClusteringChanged
    end

    methods

        function obj = Settings()
        %SETTINGS Construct typed subsettings and forward their change events.

            obj.Segmentation = oops.config.Segmentation();
            obj.LocalBackground = oops.config.LocalBackground();
            obj.Display = oops.config.Display();
            obj.IO = oops.config.IO();
            obj.Colormaps = oops.config.Colormaps();
            obj.Palettes = oops.config.Palettes();
            obj.AzimuthDisplay = oops.config.AzimuthDisplay();
            obj.ObjectDisplay = oops.config.ObjectDisplay();
            obj.ObjectSelection = oops.config.ObjectSelection();
            obj.ObjectIntensityProfile = oops.config.ObjectIntensityProfile();
            obj.ObjectMidlineScan = oops.config.ObjectMidlineScan();
            obj.PolarHistogram = oops.config.PolarHistogram();
            obj.ScatterPlot = oops.config.ScatterPlot();
            obj.SwarmPlot = oops.config.SwarmPlot();
            obj.ScatterPlotAxes = oops.config.ScatterPlotAxes();
            obj.SwarmPlotAxes = oops.config.SwarmPlotAxes();
            obj.PolarHistogramAxes = oops.config.PolarHistogramAxes();
            obj.ObjectIntensityProfileAxes = oops.config.ObjectIntensityProfileAxes();
            obj.ObjectMidlineScanAxes = oops.config.ObjectMidlineScanAxes();
            obj.Theme = oops.config.Theme();
            obj.Clustering = oops.config.Clustering();

            % Subscribe to generic and domain-specific changes for every subsettings object.
            for domain = obj.domains()

                % Typed subsettings object for the current event/persistence domain.
                child = obj.(domain);
                obj.Listeners(end+1) = addlistener(child,'Changed', ...
                    @(~,e) notify(obj,'Changed',e));

                % Domain-specific event name to forward through the root settings object.
                eventName = char(domain + "Changed");
                obj.Listeners(end+1) = addlistener(child,eventName, ...
                    @(~,e) obj.forwardDomain(e));
            end

        end

        function delete(obj)
        %DELETE Release forwarded event subscriptions.

            for k = 1:numel(obj)
                delete(obj(k).Listeners);
            end

        end

        function S = toStruct(obj)
        %TOSTRUCT Snapshot every settings domain without runtime listeners.

            % Plain settings snapshot containing values only, without listeners.
            S = struct('Version',char(oops.Info.Version), ...
                'SettingsSchemaVersion',char(oops.Info.SettingsSchemaVersion), ...
                'FactoryDefaultsVersion',char(oops.Info.FactoryDefaultsVersion));

            % Copy each settings domain into the plain persistence snapshot.
            for domain = obj.domains()
                S.(domain) = obj.(domain).toStruct();
            end

        end

        function fromStruct(obj,S)
        %FROMSTRUCT Apply available domains; omitted domains retain defaults.

            try
                validateattributes(S,{'struct'},{'scalar'});
                if ~isfield(S,'SettingsSchemaVersion') || ...
                        oops.Version.compare(S.SettingsSchemaVersion,oops.Info.SettingsSchemaVersion) ~= 0
                    error('oops:config:IncompatibleSchema', ...
                        'Settings must use schema %s.',oops.Info.SettingsSchemaVersion);
                end

                % Apply each saved domain to its existing typed settings object.
                for domain = obj.domains()

                    if isfield(S,domain)
                        obj.(domain).fromStruct(S.(domain));
                    end

                end

            catch ME
                oops.Log.EXCEPTION(ME);
                rethrow(ME);
            end
        end

        function save(obj,file)
        %SAVE Write a UTF-8 JSON settings snapshot to disk.

            if nargin < 2
                file = obj.defaultFile();
            end

            try

                % UTF-8 JSON representation of the complete settings snapshot.
                json = jsonencode(obj.toStruct(),'PrettyPrint',true);

                % Destination directory to create before opening the settings file.
                folder = fileparts(file);

                if strlength(string(folder)) > 0 && ~isfolder(folder)
                    mkdir(folder);
                end

                % Writable file identifier checked before emitting JSON.
                fid = fopen(file,'w','n','UTF-8');

                if fid < 0
                    error('oops:config:WriteFailed','Cannot open settings file: %s',file);
                end

                % Cleanup guard that closes the file even if writing fails.
                cleaner = onCleanup(@() fclose(fid));

                % Number of characters written, checked for a failed/empty write.
                count = fprintf(fid,'%s',json);

                if count <= 0
                    error('oops:config:WriteFailed','Cannot write settings file: %s',file);
                end

                oops.Log.INFO("Saved settings: " + string(file));
            catch ME
                oops.Log.EXCEPTION(ME);
                rethrow(ME);
            end
        end

    end

    methods (Access=private)

        function forwardDomain(obj,e)
        %FORWARDDOMAIN Preserve a child's original domain event payload.

            notify(obj,char(e.Domain + "Changed"),e);
        end

    end

    methods (Static)

        function names = domains()
        %DOMAINS List subsettings participating in events and persistence.

            names = ["Segmentation" ...
                "LocalBackground" ...
                "Display" ...
                "IO" ...
                "Colormaps" ...
                "Palettes" ...
                "AzimuthDisplay" ...
                "ObjectDisplay" ...
                "ObjectSelection" ...
                "ObjectIntensityProfile" ...
                "ObjectMidlineScan" ...
                "PolarHistogram" ...
                "ScatterPlot" ...
                "SwarmPlot" ...
                "ScatterPlotAxes" ...
                "SwarmPlotAxes" ...
                "PolarHistogramAxes" ...
                "ObjectIntensityProfileAxes" ...
                "ObjectMidlineScanAxes" ...
                "Clustering" ...
                "Theme"];
        end

        function file = defaultFile()
        %DEFAULTFILE Return the app-default JSON settings path.

            file = oops.Paths.settingsFile();
        end

        function obj = load(file)
        %LOAD Restore app defaults, creating the defaults file on first use.

            if nargin < 1
                file = oops.config.Settings.defaultFile();
            end

            try

                % Fresh settings tree receiving saved values or factory defaults.
                obj = oops.config.Settings();

                if isfile(file)

                    saved = jsondecode(fileread(file));
                    if isfield(saved,'FactoryDefaultsVersion') && ...
                            oops.Version.compare(saved.FactoryDefaultsVersion,oops.Info.FactoryDefaultsVersion) > 0
                        error('oops:config:NewerFactoryDefaults', ...
                            'Factory defaults %s are newer than supported defaults %s.', ...
                            string(saved.FactoryDefaultsVersion),oops.Info.FactoryDefaultsVersion);
                    end
                    obj.fromStruct(saved);

                    oops.Log.INFO("Loaded settings: " + string(file));
                else
                    obj.save(file);
                end

            catch ME
                oops.Log.EXCEPTION(ME);
                rethrow(ME);
            end
        end

        function restore(file)
        %RESTORE Replace saved defaults with a fresh factory settings snapshot.

            if nargin < 1
                file = oops.config.Settings.defaultFile();
            end

            % Fresh factory settings tree used to overwrite the app defaults file.
            obj = oops.config.Settings();
            obj.save(file);
        end

    end
end
