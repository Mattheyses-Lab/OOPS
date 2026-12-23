% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function applied = manageProjectCollection(project,parent,kind,options)
%MANAGEPROJECTCOLLECTION Stage and apply group, label, or channel edits.

    arguments
        project (1,1) oops.model.Project
        parent (1,1) matlab.ui.Figure
        kind (1,1) string {mustBeMember(kind,["Groups","Labels","Channels"])}
        options.BeginApply (1,1) function_handle = @() []
        options.AfterApply (1,1) function_handle = @() []
        options.Confirm = []
        options.Dialog (1,1) function_handle = @oops.app.collectionManagerDialog
    end

    actions = struct();
    actions.New = @(data) newCollectionItem(kind,data);
    if kind == "Labels"
        actions.Merge = @mergeCollectionItems;
    end
    actions.Apply = @(original,draft,owner) applyCollectionChanges(kind,original,draft,owner);
    applied = options.Dialog(parent,"Edit "+lower(kind), ...
        collectionItems(kind),actions,ItemName=lower(extractBefore(kind,strlength(kind))), ...
        Style=project.Settings.GUIStyle,AllowMerge=kind == "Labels", ...
        ShowID=kind == "Labels",ShowHotkey=kind == "Labels");

    function items = collectionItems(kind)
    %COLLECTIONITEMS Capture an ordered, editable collection snapshot.

        switch kind
            case "Groups"
                values = project.Groups;
            case "Labels"
                values = project.Labels.labels();
            case "Channels"
                values = project.Channels.Channels;
        end

        count = numel(values);
        originalID = strings(count,1);
        id = strings(count,1);
        name = strings(count,1);
        color = zeros(count,3);
        paletteColor = NaN(count,3);
        hotkey = strings(count,1);
        protected = false(count,1);
        mergeSourceIDs = repmat({strings(0,1)},count,1);

        for k = 1:count
            originalID(k) = values(k).ID;
            id(k) = values(k).ID;
            name(k) = values(k).Name;
            color(k,:) = values(k).Color;
            protected(k) = kind == "Labels" && values(k).ID == "unlabeled";

            if kind == "Labels"
                hotkey(k) = values(k).Hotkey;
            end
        end

        items = table(originalID,id,name,color,hotkey,protected,mergeSourceIDs,paletteColor, ...
            'VariableNames',{'OriginalID','ID','Name','Color','Hotkey', ...
            'Protected','MergeSourceIDs','PaletteColor'});
        if kind == "Groups"
            items.CalibrationIDs = arrayfun(@(group) group.CalibrationIDs,values,'UniformOutput',false);
        end
    end

    function row = newCollectionItem(kind,data)
    %NEWCOLLECTIONITEM Build one unique default row for direct table editing.

        number = height(data)+1;
        originalID = "";
        id = matlabx.utils.text.uniqueID();
        hotkey = "";
        protected = false;
        mergeSourceIDs = {strings(0,1)};
        colors = get(groot,'defaultAxesColorOrder');
        color = colors(mod(number-1,size(colors,1))+1,:);

        paletteColor = NaN(1,3);
        if kind == "Groups" || kind == "Labels"
            offset = nnz(all(data.Color == data.PaletteColor,2));
            paletteColor = project.Settings.Palettes.nextColor(extractBefore(kind,strlength(kind)),offset);
            color = paletteColor;
        end

        switch kind
            case "Groups"
                name = "Group "+number;
            case "Channels"
                name = "Channel "+number;
                while any(strcmpi(name,data.Name))
                    number = number+1;
                    name = "Channel "+number;
                end
            case "Labels"
                number = max(1,height(data));
                name = "Label "+number;
                id = "label-"+number;
                while any(strcmpi(name,data.Name)) || any(id == data.ID)
                    number = number+1;
                    name = "Label "+number;
                    id = "label-"+number;
                end
        end

        row = table(originalID,id,name,color,hotkey,protected,mergeSourceIDs,paletteColor, ...
            'VariableNames',data.Properties.VariableNames(1:8));
        if kind == "Groups", row.CalibrationIDs = {strings(0,1)}; end
    end

    function row = mergeCollectionItems(data,rows)
    %MERGECOLLECTIONITEMS Replace selected staged labels with one merge target.

        sources = data.OriginalID(rows);
        for k = reshape(rows,1,[])
            sources = [sources;data.MergeSourceIDs{k}(:)]; %#ok<AGROW>
        end
        sources = unique(sources(sources ~= ""),'stable');

        if numel(sources) < 2
            error('oops:app:InsufficientMergeLabels', ...
                'Select at least two existing labels to merge.');
        end

        number = 1;
        name = "Merged";
        id = "merged";
        while any(strcmpi(name,data.Name)) || any(id == data.ID)
            number = number+1;
            name = "Merged "+number;
            id = "merged-"+number;
        end

        originalID = "";
        hotkey = "";
        protected = false;
        color = data.Color(rows(1),:);
        mergeSourceIDs = {sources};
        paletteColor = NaN(1,3);
        row = table(originalID,id,name,color,hotkey,protected,mergeSourceIDs,paletteColor, ...
            'VariableNames',data.Properties.VariableNames);
    end

    function applied = applyCollectionChanges(kind,original,draft,parent)
    %APPLYCOLLECTIONCHANGES Validate, confirm, and commit one staged snapshot.

        applied = false;
        validateCollectionDraft(kind,draft);
        removed = original.OriginalID( ...
            ~ismember(original.OriginalID,draft.OriginalID));

        if kind == "Labels"
            merged = mergedLabelSourceIDs(draft);
            removed = removed(~ismember(removed,merged));
        end

        if ~confirmCollectionChanges(kind,removed,draft,parent)
            return;
        end

        guard = options.BeginApply();

        switch kind
            case "Groups"
                validateGroupCalibrations(draft);
                finalIDs = applyGroupDraft(original,draft);
                reorderCollection("Groups",finalIDs);

            case "Labels"
                applyLabelDraft(original,draft);
                reorderCollection("Labels",draft.ID);

            case "Channels"
                finalIDs = applyChannelDraft(original,draft);
                reorderCollection("Channels",finalIDs);
        end

        clear guard;
        options.AfterApply();
        applied = true;
    end

    function validateCollectionDraft(kind,draft)
    %VALIDATECOLLECTIONDRAFT Check invariants before mutating the model.

        if any(strlength(strtrim(draft.Name)) == 0)
            error('oops:app:EmptyCollectionName','Names cannot be empty.');
        end

        if kind ~= "Groups" && ...
                numel(unique(lower(strtrim(draft.Name)))) ~= height(draft)
            error('oops:app:DuplicateCollectionName','Names must be unique.');
        end

        if kind == "Labels"
            if numel(unique(strtrim(draft.ID))) ~= height(draft) || ...
                    any(strlength(strtrim(draft.ID)) == 0)
                error('oops:app:DuplicateLabelID','Label IDs must be nonempty and unique.');
            end

            protected = draft.Protected;
            if nnz(protected) ~= 1 || draft.ID(protected) ~= "unlabeled"
                error('oops:app:MissingUnlabeledLabel', ...
                    'The protected Unlabeled entry must be retained.');
            end

            keys = lower(strtrim(draft.Hotkey));
            nonempty = keys ~= "";
            valid = arrayfun(@(key) ~isempty(regexp(key,'^[a-z0-9]$','once')),keys(nonempty));
            if any(~valid) || numel(unique(keys(nonempty))) ~= nnz(nonempty)
                error('oops:app:InvalidLabelHotkey', ...
                    'Hotkeys must be unique single alphanumeric characters.');
            end

            mergedSources = mergedLabelSourceIDs(draft);
            if any(ismember(draft.ID,mergedSources))
                error('oops:app:MergeTargetIDConflict', ...
                    'A merged label must use a new ID distinct from its source labels.');
            end
        end
    end

    function confirmed = confirmCollectionChanges(kind,ids,draft,parent)
    %CONFIRMCOLLECTIONCHANGES Summarize all destructive effects once.

        confirmed = true;
        ids(ids == "") = [];
        message = "";

        switch kind
            case "Groups"
                if isempty(ids), return; end
                imageCount = 0;
                objectCount = 0;
                for id = reshape(ids,1,[])
                    group = oops.model.internal.resolve(project.Groups,id);
                    if ~isempty(group)
                        imageCount = imageCount+numel(group.Images);
                        objectCount = objectCount+sum(arrayfun( ...
                            @(image) numel(image.Objects),group.Images));
                    end
                end
                message = sprintf(['Delete %d group(s), including %d image(s) ' ...
                    'and %d object(s)?'],numel(ids),imageCount,objectCount);

            case "Labels"
                mergedSources = mergedLabelSourceIDs(draft);
                mergeTargets = nnz(cellfun(@(values) ~isempty(values), ...
                    draft.MergeSourceIDs));

                if ~isempty(ids)
                    message = message+sprintf(['You are about to delete %d label(s). ' ...
                        'Objects using them will be reassigned to Unlabeled.'],numel(ids));
                end

                if ~isempty(mergedSources)
                    if message ~= "", message = message+newline+newline; end
                    message = message+sprintf(['You are about to merge %d label(s) ' ...
                        'into %d new label(s). Object label assignments will be updated.'], ...
                        numel(mergedSources),mergeTargets);
                end

                if message == "", return; end

            case "Channels"
                if isempty(ids), return; end
                primary = 0;
                auxiliary = 0;
                for id = reshape(ids,1,[])
                    [p,a] = oops.app.channelReferenceCounts(project,id);
                    primary = primary+p;
                    auxiliary = auxiliary+a;
                end
                if primary > 0
                    message = sprintf(['The selected channels are primary ' ...
                        'channels for %d image(s) and cannot be deleted.'],primary);
                    if isempty(options.Confirm)
                        uialert(parent,message,'Channels are in use','Icon','warning');
                    else
                        options.Confirm(message,false);
                    end
                    confirmed = false;
                    return;
                end
                message = sprintf('You are about to delete %d channel definition(s).', ...
                    numel(ids));
                if auxiliary > 0
                    message = message+newline+newline+sprintf([ ...
                        'This will unlink %d imported auxiliary channel(s) ' ...
                        'from their project images.'],auxiliary);
                end
        end

        if ~isempty(options.Confirm)
            confirmed = options.Confirm(message,true);
            return;
        end
        answer = uiconfirm(parent,message,'Apply collection changes?', ...
            'Options',{'Apply','Cancel'},'DefaultOption','Cancel', ...
            'CancelOption','Cancel','Icon','warning');
        confirmed = strcmp(answer,'Apply');
    end

    function validateGroupCalibrations(draft)
    %VALIDATEGROUPCALIBRATIONS Preflight all changed assignments before applying.
        for k = 1:height(draft)
            group = oops.model.internal.resolve(project.Groups,draft.OriginalID(k));
            ids = draft.CalibrationIDs{k};
            if ~isempty(group) && isequal(sort(ids(:)),sort(group.CalibrationIDs(:))), continue; end
            flat = oops.analysis.Analyzer.calibration(project,ids);
            if ~isempty(group) && ~isempty(flat)
                for image = reshape(group.Images,1,[])
                    if ~isequal(size(flat),[image.Input.SizeY image.Input.SizeX 4])
                        error('oops:analysis:CalibrationSizeMismatch','Calibration does not match image %s.',image.Name);
                    end
                end
            end
        end
    end

    function finalIDs = applyGroupDraft(original,draft)
    %APPLYGROUPDRAFT Commit staged group removals, edits, and additions.

        removed = original.OriginalID(~ismember(original.OriginalID,draft.OriginalID));
        for id = reshape(removed,1,[])
            group = oops.model.internal.resolve(project.Groups,id);
            if isempty(group), continue; end
            images = group.Images;
            project.removeGroup(group);
            delete(images);
            delete(group);
        end

        finalIDs = draft.ID;
        for k = 1:height(draft)
            if draft.OriginalID(k) == ""
                color = draft.Color(k,:);
                if isequal(color,draft.PaletteColor(k,:)), color = []; end
                group = project.addGroup(draft.Name(k),color);
                finalIDs(k) = group.ID;
            else
                group = oops.model.internal.resolve( ...
                    project.Groups,draft.OriginalID(k));
                group.setProperties(draft.Name(k),draft.Color(k,:));
                finalIDs(k) = group.ID;
            end
            ids = draft.CalibrationIDs{k};
            if ~isequal(sort(ids(:)),sort(group.CalibrationIDs(:)))
                oops.analysis.Analyzer.assignCalibrations(project,group,ids);
            end
        end
    end

    function applyLabelDraft(original,draft)
    %APPLYLABELDRAFT Commit label changes using temporary collision-free identities.

        removed = original.OriginalID(~ismember(original.OriginalID,draft.OriginalID));
        mergedSources = mergedLabelSourceIDs(draft);
        removed = removed(~ismember(removed,mergedSources));
        for id = reshape(removed,1,[])
            project.removeLabel(id);
        end

        mergeTargets = find(cellfun(@(ids) ~isempty(ids),draft.MergeSourceIDs));
        existing = find(draft.OriginalID ~= "" & ...
            ~ismember((1:height(draft))',mergeTargets));
        temporaryIDs = strings(height(draft),1);
        for k = reshape(existing,1,[])
            oldID = draft.OriginalID(k);
            temporaryID = matlabx.utils.text.uniqueID();
            if oldID == "unlabeled", temporaryID = oldID; end
            temporaryIDs(k) = project.editLabel(oldID, ...
                Name="__oops_staged_"+matlabx.utils.text.uniqueID(), ...
                ID=temporaryID,Hotkey="",Color=draft.Color(k,:));
        end

        for k = reshape(existing,1,[])
            project.editLabel(temporaryIDs(k), ...
                Name=draft.Name(k),ID=draft.ID(k), ...
                Hotkey=draft.Hotkey(k),Color=draft.Color(k,:));
        end

        ordinaryNew = find(draft.OriginalID == "" & ...
            ~ismember((1:height(draft))',mergeTargets));
        for k = reshape(ordinaryNew,1,[])
            color = draft.Color(k,:);
            if isequal(color,draft.PaletteColor(k,:)), color = []; end
            project.addLabel(draft.Name(k),ID=draft.ID(k), ...
                Hotkey=draft.Hotkey(k),Color=color);
        end

        for k = reshape(mergeTargets,1,[])
            sourceIDs = draft.MergeSourceIDs{k};
            for sourceID = reshape(sourceIDs,1,[])
                source = project.Labels.getByID(sourceID);
                project.editLabel(sourceID, ...
                    Name="__oops_merge_"+matlabx.utils.text.uniqueID(), ...
                    ID=sourceID,Hotkey="",Color=source.Color);
            end
            project.mergeLabels(sourceIDs,draft.Name(k), ...
                ID=draft.ID(k),Hotkey=draft.Hotkey(k),Color=draft.Color(k,:));
        end
    end

    function ids = mergedLabelSourceIDs(draft)
    %MERGEDLABELSOURCEIDS Collect original identities assigned to merge targets.

        ids = strings(0,1);
        if ~ismember('MergeSourceIDs',draft.Properties.VariableNames)
            return;
        end
        for k = 1:height(draft)
            ids = [ids;draft.MergeSourceIDs{k}(:)]; %#ok<AGROW>
        end
        ids = unique(ids(ids ~= ""),'stable');
    end

    function finalIDs = applyChannelDraft(original,draft)
    %APPLYCHANNELDRAFT Commit channel changes after removing assignments.

        removed = original.OriginalID(~ismember(original.OriginalID,draft.OriginalID));
        for id = reshape(removed,1,[])
            for group = reshape(project.Groups,1,[])
                for image = reshape(group.Images,1,[])
                    image.removeAuxiliaryChannel(id);
                end
            end
            project.Channels.remove(id);
        end

        existing = find(draft.OriginalID ~= "");
        for k = reshape(existing,1,[])
            project.Channels.edit(draft.OriginalID(k), ...
                "__oops_staged_"+matlabx.utils.text.uniqueID(),draft.Color(k,:));
        end

        finalIDs = draft.ID;
        for k = 1:height(draft)
            if draft.OriginalID(k) == ""
                channel = project.Channels.add(draft.Name(k),draft.Color(k,:));
                finalIDs(k) = channel.ID;
            else
                project.Channels.edit(draft.OriginalID(k), ...
                    draft.Name(k),draft.Color(k,:));
                finalIDs(k) = draft.OriginalID(k);
            end
        end
    end

    function reorderCollection(kind,desiredIDs)
    %REORDERCOLLECTION Move members until model order matches the staged order.

        for target = 1:numel(desiredIDs)
            while true
                switch kind
                    case "Groups"
                        currentIDs = string({project.Groups.ID});
                    case "Labels"
                        currentIDs = project.Labels.ids();
                    case "Channels"
                        currentIDs = string({project.Channels.Channels.ID});
                end

                current = find(currentIDs == desiredIDs(target),1);
                if isempty(current) || current == target, break; end
                offset = sign(target-current);
                switch kind
                    case "Groups"
                        project.moveGroup(desiredIDs(target),offset);
                    case "Labels"
                        project.Labels.move(desiredIDs(target),offset);
                    case "Channels"
                        project.Channels.move(desiredIDs(target),offset);
                end
            end
        end
    end

end
