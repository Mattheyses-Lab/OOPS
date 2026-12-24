function records = renderedPlanes(planes,revision)
%RENDEREDPLANES Package named source planes and their independent render parameters.
    records = struct();
    names = fieldnames(planes);
    for k = 1:numel(names)
        name = names{k};
        values = planes.(name);
        if isempty(values), continue; end
        values = oops.app.html.scalarDisplaySamples(values,"");
        record = matlabx.ui.html.encodeScalarPlane(values);
        record.key = name;
        record.revision = revision;
        records.(name) = record;
    end
end
