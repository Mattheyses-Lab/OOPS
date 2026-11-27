function tf = hasUsableMidline(points)
%HASUSABLEMIDLINE Check for a finite curve with nonzero length.
tf = size(points,1) >= 2 && all(isfinite(points),'all') ...
    && any(diff(points,1,1) ~= 0,'all');
end
