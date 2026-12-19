function args = fitArguments(options, fitData)
%FITARGUMENTS The name-value pairs for app.fitCalibration that a unit's "Fit" sub-options GAVE.
%
%   args = fitArguments(options, fitData)
%
%   PRIVATE to +app. app.calibrate and app.perRevolution carry the fit's options as the
%   sub-options "Fit" and set some of them themselves (Kernel, Jumps, the per-revolution design).
%   What they pass on is therefore only what the caller GAVE, not the defaults the engine
%   completed: the options of Fit that are not listed in options.meta.assumed, followed by the
%   data pairs of a 'Fit' cell (fitData).
%
% INPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   options  1x1   struct  -      completed options with the sub-options .Fit and the stamp .meta
%   fitData  1x2K  cell    -      the data pairs of a 'Fit' cell (calibrationShorthands)
%
% OUTPUT ARGUMENTS
%   args  1x2N  cell  -  name, value, ... in the schema's order, then fitData
%
% See also calibrationShorthands.
%
% KEYWORDS options fit arguments calibration
% Created 2026-12-17 by Claude Fable 5.2 (Anthropic), 23:10 UTC.
assumed = options.meta.assumed;
assumed = extractAfter(assumed(startsWith(assumed, "Fit.")), "Fit.");
hasLaw = false;
for j = 1:2:numel(fitData)
    hasLaw = hasLaw || any(string(fitData{j}) == ["Noise" "NoiseLaw"]);
end
args = {};
for name = setdiff(string(fieldnames(options.Fit))', ["meta", assumed], 'stable')
    if name == "Noise" && hasLaw
        continue                          % the law itself follows in fitData
    end
    args = [args, {char(name), options.Fit.(name)}]; %#ok<AGROW>
end
args = [args, fitData];
end
