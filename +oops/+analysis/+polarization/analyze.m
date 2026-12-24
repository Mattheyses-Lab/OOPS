% Object-Oriented Polarization Software (OOPS)
% Copyright (C) 2026 William Dean
% SPDX-License-Identifier: GPL-3.0-or-later

function [result,parameters] = analyze(stack,parameters)
%ANALYZE Dispatch and validate one polarization-analysis recipe.

arguments
    stack (:,:,:) double
    parameters (1,1) oops.analysis.polarization.Parameters = ...
        oops.analysis.polarization.Parameters()
end

% Catalog entry containing the calculation function and the expected output fields.
definition = oops.analysis.polarization.algorithms(parameters.Algorithm);
% Struct of image-sized arrays returned by the selected calculation.
result = definition.RunFcn(stack,parameters.Values);

% Descriptors for the arrays the algorithm promises to return.
outputs = definition.Outputs;

for k = 1:numel(outputs)
    % Descriptor for the field being checked, including the name used in result.
    output = outputs(k);
    if ~isfield(result,output.Name)
        error('oops:analysis:MissingPolarizationOutput', ...
            '%s did not return %s.',definition.ID,output.Name);
    end

    % Require one real numeric value per input pixel for each declared output.
    validateattributes(result.(output.Name),{'numeric'}, ...
        {'real','size',[size(stack,1),size(stack,2)]});
end
end
