function values = readMaskPlane(file)
%READMASKPLANE Read scalar mask samples without expanding a TIFF palette.

if endsWith(lower(string(file)),[".tif",".tiff"])
    reader = Tiff(char(file),'r');
    cleanup = onCleanup(@() close(reader));
    if ~reader.lastDirectory() || reader.getTag('SamplesPerPixel') ~= 1
        error('oops:io:InvalidMaskPlane','Select a single-plane grayscale or binary mask.');
    end
    % OOPS can embed a LUT in a scalar OME-TIFF. Palette indices are the
    % stored mask samples. Their display colors do not define membership.
    values = reader.read();
else
    [values,map] = imread(file);
    if ~isempty(map) || ~ismatrix(values)
        error('oops:io:InvalidMaskPlane','Select a grayscale or binary mask.');
    end
end
end
