% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function importImages(command,project,fig,ui)
%IMPORTIMAGES Run one image import workflow through the HTML workspace.
% UI provides modal, progress, and post-import update callbacks owned by the controller.

    switch command
        case {"importPolarization","importCalibration"}, importStacks(command);
        case "importAuxiliary", importAuxiliary();
        case "importMasks", importMasks();
    end

    function importStacks(command)
    %IMPORTSTACKS Use the HTML review dialog for polarization inputs.

        calibration = command == "importCalibration";

        % Choose the heading displayed above the current dialog or plot.
        title = "Select four-angle inputs";

        if calibration, title = "Select calibration stacks"; end
        [files,folder] = oops.app.window.withDialogFocus(fig,@matlabx.image.io.uigetimagefile,[],char(title), ...
            char(project.Settings.IO.DefaultFolder),MultiSelect="on");
        if isequal(files,0), return; end
        project.Settings.IO.DefaultFolder = string(folder);

        % Combine the picker’s folder and file names into a column of paths for the metadata
        % reader.
        files = fullfile(string(folder),reshape(string(files),[],1));
        [~,names] = fileparts(files);
        [progress,cleaner] = ui.progress(title);

        % Collect one file-backed Image5D handle per input that passes four-angle validation.
        inputs = matlabx.image.Image5D.empty(0,1);

        % Collect the display names alongside successful inputs so their rows remain aligned if a
        % file fails.
        inputNames = strings(0,1);

        for k = 1:numel(files)
            oops.runtime.updateProgress(progress,"Opening " + names(k),(k-1)/numel(files));

            try
                % Open the input metadata and validate that it describes a four-angle stack.
                input = oops.io.readInput(files(k));
                inputs(end+1,1) = input; %#ok<AGROW>
                inputNames(end+1,1) = names(k); %#ok<AGROW>
            catch exception
                oops.Log.EXCEPTION(exception);
            end
        end
        clear cleaner;

        if isempty(inputs), return; end
        if calibration
            checked = project.SelectedGroupIDs;

            if isempty(checked), checked = project.ActiveGroupID; end
            groups = arrayfun(@(group) struct('ID',group.ID,'Name',group.Name),project.Groups);
            result = ui.prompt("calibration-groups","Import calibration stacks",struct( ...
                'Groups',groups,'Checked',{cellstr(checked)}));
            if isempty(result), return; end
            ids = strings(numel(inputs),1);

            for k = 1:numel(inputs)
                calibrationSource = project.addCalibration(inputs(k),inputNames(k));
                ids(k) = calibrationSource.ID;
            end

            % Translate the checked group IDs returned by the calibration dialog to live group
            % handles.
            selected = project.Groups(ismember(oops.model.internal.ids(project.Groups),string(result.IDs)));

            if ~isempty(selected)
                [progress,assignment] = ui.progress("Assigning calibrations");
                oops.analysis.Analyzer.assignCalibrations(project,selected(:),unique(ids,'stable'),Progress=progress);
                clear assignment;
            end
            ui.reconcile();
            ui.publish(true);
            return;
        end

        [progress,preparation] = ui.progress("Preparing channel import");
        [mappings,preview] = oops.app.channelImport.primaryImportMappings(inputs,inputNames,project.Channels,progress);
        clear preparation;

        % Collect the reviewed operations before modifying project data.
        plan = reviewChannels("primary",inputs,[],inputNames,mappings,project.Channels,preview);

        if isempty(plan), return; end
        % Resolve the group that owns the requested images or settings.
        group = project.ActiveGroup;

        if isempty(group), group = project.addGroup("Group " + (numel(project.Groups)+1)); end
        % Collect the channel definitions in the order consumed by the view or import plan.
        channels = oops.model.ChannelDefinition.empty(0,1);

        for k = 1:numel(plan)
            channels(k,1) = project.Channels.findOrAdd(plan(k).ChannelName,plan(k).ChannelColor);
        end

        [progress,cleaner] = ui.progress("Preparing imported images"); %#ok<NASGU>
        images = group.addImages(vertcat(plan.Input),string({plan.ImageName})',channels);
        project.setActiveImage(images(1));
        oops.analysis.Analyzer.correctImages(images,Progress=progress,RawAverages={plan.RawAverage});
        ui.publish(true);
    end

    function targets = importTargets()
    %IMPORTTARGETS Resolve checked images in the active group with active fallback.

        group = project.ActiveGroup;
        targets = oops.model.Image.empty(0,1);
        if ~isempty(group), targets = group.Images; end

        if ~isempty(targets)
            targets = targets(ismember(oops.model.internal.ids(targets),project.ActiveGroup.SelectedImageIDs));
        end

        if isempty(targets), targets = project.ActiveImage; end
    end

    function importAuxiliary()
    %IMPORTAUXILIARY Pair auxiliary files with targets, commit assignments, and update measurements.

        % Take the current batch targets before opening a picker so files are applied to the
        % reviewed images.
        targets = importTargets();

        if isempty(targets), return; end
        [names,folder] = oops.app.window.withDialogFocus(fig,@matlabx.image.io.uigetimagefile,[], ...
            sprintf('Select %d auxiliary files',numel(targets)), ...
            char(project.Settings.IO.DefaultFolder),MultiSelect="on");
        if isequal(names,0), return; end
        files = fullfile(string(folder),reshape(string(names),[],1));

        if numel(files) ~= numel(targets)
            error('oops:html:AuxiliaryFileCount','Select one auxiliary file per target image.');
        end

        [progress,preparation] = ui.progress("Preparing channel import");
        [inputs,inputNames,mappings] = oops.app.channelImport.auxiliaryImportMappings(files,project.Channels,progress);
        clear preparation;

        % Collect the reviewed operations before modifying project data.
        plan = reviewChannels("auxiliary",inputs,targets,inputNames,mappings,project.Channels,[]);

        if isempty(plan), return; end
        project.Settings.IO.DefaultFolder = string(folder);

        % Record the channel IDs changed by the accepted plan so measurement only rereads those
        % assignments.
        channelIDs = strings(numel(plan),1);

        % Keep the target handles in plan order to match each changed channel back to its image.
        importedImages = [plan.Image];

        for k = 1:numel(plan)
            % Resolve the semantic channel used by this request.
            channel = project.Channels.findOrAdd(plan(k).ChannelName,plan(k).ChannelColor);
            plan(k).Image.addAuxiliaryChannel(channel.ID,plan(k).Input,plan(k).ComponentIndex);
            channelIDs(k) = channel.ID;
        end

        for image = reshape(targets,1,[])
            % Collect just the IDs imported or replaced on this particular image.
            changed = channelIDs(importedImages == image);

            if ~isempty(changed)
                oops.analysis.Analyzer.measureAuxiliaryObjects(image,ChannelIDs=changed);
            end
        end
        project.setActiveImage(plan(1).Image);
        ui.publish(true,true,false);
    end

    function pairing = matchMasks(targets,names)
    %MATCHMASKS Review the one-to-one file assignment in the workspace.

        pairing = [];

        % Build the data structure for this specific HTML event or dialog.
        payload = struct('Targets',{cellstr([targets.Name])},'Files',{cellstr(names)});
        ui.openDialog("mask-pairing","Match masks to images",payload,@accept);

        function accept(name,data)
        %ACCEPT Record the dialog reply and release the MATLAB wait when appropriate.

            if name == "apply"
                indices = double(data(:));

                if ~isequal(sort(indices),(1:numel(names)).')
                    ui.emitDialog("status","Assign each mask file to one image.");
                    return;
                end

                pairing = indices;
            elseif name ~= "cancel"
                return;
            end
            uiresume(fig);
        end
    end

    function importMasks()
    %IMPORTMASKS Match each mask file to a target image, validate it, and import the batch.

        % Take the current batch targets before opening a picker so files are applied to the
        % reviewed images.
        targets = importTargets();

        if isempty(targets), return; end
        [names,folder] = oops.app.window.withDialogFocus(fig,@uigetfile,{'*.tif;*.tiff;*.png;*.bmp','Mask images'}, ...
            sprintf('Select %d mask files',numel(targets)), ...
            char(project.Settings.IO.DefaultFolder),MultiSelect="on");
        if isequal(names,0), return; end
        % Collect the ordered names used to label or address the returned values.
        names = reshape(string(names),[],1);

        if numel(names) ~= numel(targets)
            error('oops:html:MaskFileCount','Select one mask file per target image.');
        end
        if numel(names) > 1
            pairing = matchMasks(targets,names);

            if isempty(pairing), return; end
            names = names(pairing);
        end

        masks = cell(size(names));
        sources = cell(size(names));

        for k = 1:numel(names)
            file = fullfile(string(folder),names(k));
            values = oops.io.readMaskPlane(file);
            input = targets(k).Input;

            if ~isequal(size(values),[input.SizeY,input.SizeX])
                error('oops:html:InvalidMask','Mask dimensions must match %s.',targets(k).Name);
            end

            masks{k} = values ~= 0;
            sources{k} = struct('FilePath',file,'Connectivity',4, ...
                'ForegroundRule',"Nonzero",'PixelClass',string(class(values)));
        end
        if any(arrayfun(@(image) ~isempty(image.Objects),targets))
            reply = ui.choose("Replace objects?", ...
                "Importing masks replaces existing objects and their labels.",["Cancel","Import"]);
            if reply ~= "Import", return; end
        end

        for k = 1:numel(targets)
            oops.analysis.Analyzer.importMask(targets(k),masks{k},sources{k},project.Settings);
        end

        project.Settings.IO.DefaultFolder = string(folder);
        ui.reconcile();
        ui.publish(true);
    end

    function plan = reviewChannels(kind,inputs,targets,names,mappings,registry,averagePreview)
    %REVIEWCHANNELS Pass the prepared channel mappings from MATLAB to the HTML import dialog.

        ui.send("menuProgress",[]);

        % Collect the reviewed operations before modifying project data.
        plan = oops.app.html.channelImportDialog(kind,inputs,targets,names,mappings,registry, ...
            averagePreview,ui.openDialog,ui.emitDialog,@() uiresume(fig));
    end

end
