function values = readMaskPlane(file)
%READMASKPLANE Read scalar mask samples without expanding a TIFF palette.

if endsWith(lower(string(file)),[".tif",".tiff"])
    % TIFF reader for the stored sample plane and directory tags.
    reader = Tiff(char(file),'r');
    % Cleanup guard that releases the file even if validation or reading fails.
    cleanup = onCleanup(@() close(reader));
    if ~reader.lastDirectory() || reader.getTag('SamplesPerPixel') ~= 1
        error('oops:io:InvalidMaskPlane','Select a single-plane grayscale or binary mask.');
    end
    % OOPS can embed a LUT in a scalar OME-TIFF. Palette indices are the
    % stored mask samples. Their display colors do not define membership.
    values = reader.read();
else
    % Stored pixels and any indexed color map. Other formats must contain a scalar grayscale plane.
    [values,map] = imread(file);
    if ~isempty(map) || ~ismatrix(values)
        error('oops:io:InvalidMaskPlane','Select a grayscale or binary mask.');
    end
end
end
