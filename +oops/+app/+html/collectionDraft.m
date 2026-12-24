% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function applied = collectionDraft(title,original,actions,project,fig,ui)
%COLLECTIONDRAFT Keep edits local to the browser modal until Apply.

    % Derive the collection kind from the dialog title and remove the plural suffix.
    kind = extractAfter(title,"Edit ");
    kind = extractBefore(kind,strlength(kind));

    % Return false until the draft passes validation and its changes are committed.
    applied = false;

    % Use this flag to distinguish Apply from a canceled modal.
    submit = false;

    % Copy the collection snapshot. Only Apply commits changes to project handles.
    draft = original;

    % Create temporary row keys independent of the IDs users can edit in the draft.
    keys = "row-" + string((1:height(draft)).');

    % Keep checked row keys within the draft instead of changing the project selection.
    checked = strings(0,1);

    % Keep the currently highlighted editor row separate from its checkbox state.
    active = "";

    % Reopen the same draft after a failed validation or a declined confirmation.
    while true
        % Use this flag to distinguish Apply from a canceled modal.
        submit = false;
        ui.openDialog("collection",title,struct('Kind',kind,'Draft',draftSnapshot()),@draftEvent);

        if ~submit, return; end
        try
            applied = actions.Apply(original,draft);

            if applied, return; end
        catch exception
            ui.choose("Unable to apply changes",exception.message,"Close");
        end
    end

    function snapshot = draftSnapshot()
    %DRAFTSNAPSHOT Convert draft table rows into browser records with stable temporary keys.

        rows = repmat(struct('ID',"",'EditID',"",'Name',"",'Color',"", ...
            'Hotkey',"",'Protected',false,'CalibrationIDs',[]),height(draft),1);
        for k = 1:height(draft)
            rows(k).ID = keys(k);
            rows(k).EditID = draft.ID(k);
            rows(k).Name = draft.Name(k);
            rows(k).Color = string(sprintf('#%02X%02X%02X',round(255*draft.Color(k,:))));
            rows(k).Hotkey = draft.Hotkey(k);
            rows(k).Protected = draft.Protected(k);

            if kind == "group", rows(k).CalibrationIDs = draft.CalibrationIDs{k}; end
        end

        snapshot = struct('HasProject',true,'Items',rows,'Active',active,'Checked',checked, ...
            'Calibrations',arrayfun(@(calibration) struct('ID',calibration.ID,'Name',calibration.Name),project.Calibrations));
    end

    function draftEvent(name,data)
    %DRAFTEVENT Apply one browser action to the dialog-local draft table.

        try
            % Resolve the temporary row key to the current draft row after inserts and
            % reorders.
            index = [];

            if isstruct(data) && isfield(data,'id'), index = find(keys == string(data.id),1); end
            % Set this key when a new row should be scrolled into view and opened for editing.
            revealed = "";

            switch name
                case "cancelCollection"
                    uiresume(fig);
                    return;
                case "applyCollection"
                    submit = true;
                    uiresume(fig);
                    return;
                case "treeCreate"
                    draft = [draft; actions.New(draft)];
                    revealed = matlabx.utils.text.uniqueID();
                    keys(end+1,1) = revealed;
                case "activate"
                    if isempty(index), return; end
                    active = keys(index);
                case "toggle"
                    if isempty(index), return; end
                    checked = oops.app.html.toggleID(checked,keys(index));
                case "treeEdit"
                    if isempty(index), return; end
                    draft.Name(index) = strtrim(string(data.value.Name));
                    draft.Color(index,:) = reshape(double(data.value.Color),1,3);

                    if kind == "label"
                        if ~draft.Protected(index), draft.ID(index) = strtrim(string(data.value.ID)); end
                        draft.Hotkey(index) = lower(strtrim(string(data.value.Hotkey)));
                    elseif kind == "group"
                        draft.CalibrationIDs{index} = reshape(string(data.value.CalibrationIDs),[],1);
                    end
                    ui.emitDialog("treeEdited",struct('Request',data.request,'Error',''));
                case "treeMove"
                    if isempty(index) || draft.Protected(index), return; end
                    % Read the stable key of the row that should follow the dragged item.
                    before = string(data.before);

                    if before == keys(index), return; end
                    % Build the current row order, then remove the dragged index before
                    % finding its destination.
                    order = (1:height(draft)).';
                    order(index) = [];

                    % Find the drop position in the shortened row list. A missing anchor means
                    % append.
                    anchor = find(keys(order) == before,1);

                    if isempty(anchor), anchor = numel(order)+1; end
                    if anchor == 1 && any(draft.Protected), return; end
                    order = [order(1:anchor-1);index;order(anchor:end)];
                    draft = draft(order,:);
                    keys = keys(order);
                case "treeCommand"
                    switch string(data.action)
                        case "Select", checked = keys;
                        case "Clear", checked = strings(0,1);
                        case "Invert", checked = keys(~ismember(keys,checked));
                        case "Delete", removeDraftRows(index);
                        case "DeleteSelected", removeDraftRows(find(ismember(keys,checked)));
                    end
                case "treeMergeLabels"
                    % Resolve the checked keys to row indices before replacing them with the
                    % merged entry.
                    indices = find(ismember(keys,checked));

                    if numel(indices) < 2 || any(draft.Protected(indices)), return; end
                    % Build the merged label row with its original source IDs so Apply can
                    % reassign objects.
                    merged = actions.Merge(draft,indices);
                    removeDraftRows(indices);
                    draft = [draft;merged];
                    revealed = matlabx.utils.text.uniqueID();
                    keys(end+1,1) = revealed;
                otherwise
                    return;
            end
            ui.emitDialog("draft",draftSnapshot());

            if revealed ~= ""
                ui.emitDialog("treeCreated",struct('Kind',char(kind),'ID',char(revealed)));
            end
        catch exception
            oops.Log.EXCEPTION(exception);

            if name == "treeEdit"
                ui.emitDialog("treeEdited",struct('Request',data.request,'Error',exception.message));
            else
                ui.emitDialog("status",exception.message);
            end
        end
    end

    function removeDraftRows(indices)
    %REMOVEDRAFTROWS Remove editable draft rows and prune their active and checked keys.

        indices(draft.Protected(indices)) = [];
        checked = checked(~ismember(checked,keys(indices)));

        if ismember(active,keys(indices)), active = ""; end
        keys(indices) = [];
        draft(indices,:) = [];
    end
end
