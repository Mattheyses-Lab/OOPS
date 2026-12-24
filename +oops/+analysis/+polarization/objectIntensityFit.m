function data = objectIntensityFit(object,corrected)
%OBJECTINTENSITYFIT Fit each corrected, pixel-normalized four-angle sample.

if nargin < 2 || isempty(corrected)
    corrected = oops.analysis.Analyzer.correctedStack(object.Parent);
end
pixels = reshape(corrected,[],4);
samples = double(pixels(object.PixelIdxList,:));
samples = samples ./ (sum(samples,2)./2);
if any(~isfinite(samples),'all')
    error('oops:plot:InvalidFitSamples', ...
        'The object contains pixels with undefined normalized intensity.');
end

x = linspace(0,pi,181);
% At 0, 45, 90, and 135 degrees the constant, cosine, and sine
% columns are orthogonal, so their least-squares coefficients are direct.
offset = mean(samples,2);
cosine = (samples(:,1)-samples(:,3))/2;
sine = (samples(:,2)-samples(:,4))/2;
curves = offset + cosine*cos(2*x) + sine*sin(2*x);

% A flat fit has no unique peak. For modulated fits use the continuous
% maximum, independent of the grid used to draw the curve.
amplitude = hypot(cosine,sine);
hasPeak = amplitude > 0;
peakAngles = mod(atan2(sine(hasPeak),cosine(hasPeak))/2,pi);
peaks = offset(hasPeak) + amplitude(hasPeak);
meanHarmonic = complex(mean(cosine),mean(sine));
meanPeakAngle = NaN;
if abs(meanHarmonic) > eps
    meanPeakAngle = mod(angle(meanHarmonic)/2,pi);
end
data = struct('Angles',x,'Curves',curves,'Mean',mean(curves,1), ...
    'PeakAngles',peakAngles,'Peaks',peaks,'MeanPeakAngle',meanPeakAngle, ...
    'MeanPeak',mean(offset)+abs(meanHarmonic));
end
