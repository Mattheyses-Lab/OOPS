function records = renderedPlanes(planes,revision)
%RENDEREDPLANES Package named source planes and their independent render parameters.

    % Build a response field for each nonempty named plane, such as Intensity or Order.
    records = struct();

    % Walk the source names rather than relying on an implicit channel position.
    names = fieldnames(planes);

    for k = 1:numel(names)
        name = names{k};

        % Take the numeric rows for this block and convert them to a supported transport type.
        values = planes.(name);

        if isempty(values), continue; end
        values = oops.app.html.image.scalarDisplaySamples(values,"");

        % Encode row-major bytes with the sample type and block dimensions needed to reconstruct
        % the array.
        record = matlabx.ui.html.encodeScalarPlane(values);

        % Attach the stable name and source revision so the browser can associate the block with
        % its current plane cache.
        record.key = name;
        record.revision = revision;
        records.(name) = record;
    end
end
