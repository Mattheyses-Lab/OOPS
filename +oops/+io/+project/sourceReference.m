function reference = sourceReference(input,projectFolder)
%SOURCEREFERENCE Describe a file-backed Image5D source without storing pixels.

    arguments
        input (1,1) matlabx.image.Image5D
        projectFolder (1,1) string = ""
    end

    if ~input.IsFileBacked
        error('oops:project:MemorySource','Project files require file-backed image inputs.');
    end

    % Absolute path to the backing image file.
    path = string(input.Source.FilePath);
    % Directory entry supplying the filename, byte count, and modification timestamp.
    info = dir(path);
    % Path relative to the project folder, recorded for sources inside that folder.
    relative = "";

    if projectFolder ~= ""
        % Project folder with its ending separator, so similarly named sibling folders do not match.
        prefix = string(projectFolder) + filesep;

        if startsWith(path,prefix)
            relative = extractAfter(path,strlength(prefix));
        end

    end

    % Metadata saved in the project for reopening or locating this image series.
    reference = struct( ...
        'AbsolutePath',path, ...
        'RelativePath',relative, ...
        'Name',string(info.name), ...
        'Bytes',double(info.bytes), ...
        'Modified',string(info.date), ...
        'SeriesIndex',double(input.Source.SeriesIndex));
end
