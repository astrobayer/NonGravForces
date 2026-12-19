function [args, fitData] = calibrationShorthands(target, dataNames, args)
%CALIBRATIONSHORTHANDS The two shorthands of the calibration units, written out as plain pairs.
%   [args, fitData] = calibrationShorthands(target, dataNames, args)
%   PRIVATE to +app. A calibration unit enters through the common entry helper
%   NonGravForces.internal.optionsEntry, like every other function (R-163; until 5.0.0 the
%   second helper callArguments separated options from data here). Before that line this
%   function writes out what a call written for 3.x may still contain, and nothing else:
%     'Noise', <not a text>        -> 'Noise', "law", 'NoiseLaw', <it>  (when the unit takes the
%                                     data NoiseLaw; the unit refuses what is no lsqvce.Noise)
%     'Fit', {name, value, ...}    -> the sub-option pairs "Fit.<name>", value; a 'Regressors',
%                                     'NoiseLaw' or 'Noise' law pair in that cell is data and is
%                                     returned in fitData for app.fitCalibration
%   and it refuses a 'Span' or 'Jumps' that is not int64, before the engine's lossless
%   conversion could take a double that happens to be a whole number. It separates nothing
%   and completes nothing: a leading struct, flags and what the engine refuses pass unchanged.
% INPUT ARGUMENTS
%   Name       Size  Type    Units  Description
%   ----       ----  ----    -----  -----------
%   target     1x1   string  -      options target of the unit ("fitCalibration", "calibrate",
%                                   "perRevolution"), for the identifiers
%   dataNames  1xN   string  -      the unit's data arguments (exact names)
%   args       1xM   cell    -      the unit's varargin: optionally first a 1x1 struct (options
%                                   given so far), then name-value pairs
% OUTPUT ARGUMENTS
%   args     1xP   cell  -  the same call with the shorthands written out, for optionsEntry
%   fitData  1x2K  cell  -  the data pairs found in a 'Fit' cell (empty when none)
% ERRORS
%   NonGravForces:<target>:inputFit  'Fit' given as a cell that is not name-value pairs
%   NonGravForces:fitCalibration:inputSpan, :inputJumps   a 'Span' or 'Jumps' that is not int64
% See also NonGravForces.internal.optionsEntry, NonGravForces.optionSet.
% KEYWORDS options data arguments calibration shorthand
% Created 2026-12-17 by Claude Fable 5.2 (Anthropic), 23:10 UTC (as callArguments).
% Reduced to the shorthands 2026-12-19 by Claude Opus 5.5 (Anthropic), R-163.
fitData = {};
fitDataNames = ["Regressors" "NoiseLaw"];
out = {};
k = 1;
if ~isempty(args) && isstruct(args{1})
    out = args(1);
    k = 2;
    if isscalar(args{1})
        for f = string(fieldnames(args{1}))'
            localTime(f, args{1}.(f));
            if f == "Fit" && isstruct(args{1}.Fit) && isscalar(args{1}.Fit)
                for g = string(fieldnames(args{1}.Fit))', localTime(g, args{1}.Fit.(g)); end
            end
        end
    end
end
while k <= numel(args)
    name = args{k};
    isName = (ischar(name) || isstring(name)) && isscalar(string(name));
    if ~isName || k == numel(args)
        out = [out, args(k)]; %#ok<AGROW>   what optionsEntry refuses (badCall)
        k = k + 1;
        continue
    end
    name = string(name);
    value = args{k + 1};
    localTime(name, value);
    if name == "Noise" && ~isText(value) && any(dataNames == "NoiseLaw")
        % a law (or what was meant as one: the unit judges it, <unit>:inputNoise) is data
        out = [out, {"Noise", "law", "NoiseLaw", value}]; %#ok<AGROW>
    elseif name == "Fit" && iscell(value)
        if mod(numel(value), 2) ~= 0
            throwAsCaller(MException("NonGravForces:" + target + ":inputFit", ...
                "'Fit' must be name-value pairs -> got a cell of %d", numel(value)));
        end
        for j = 1:2:numel(value)
            sub = string(value{j});
            localTime(sub, value{j + 1});
            if any(sub == fitDataNames) || (sub == "Noise" && ~isText(value{j + 1}))
                fitData = [fitData, value(j:j + 1)]; %#ok<AGROW>
            else
                out = [out, {"Fit." + sub, value{j + 1}}]; %#ok<AGROW>
            end
        end
    else
        out = [out, {name, value}]; %#ok<AGROW>
    end
    k = k + 2;
end
args = out;
end

function tf = isText(value)
%ISTEXT A character vector or a string.
tf = ischar(value) || isstring(value);
end

function localTime(name, value)
%LOCALTIME 'Span' and 'Jumps' are int64 ns past 2000-01-01 12:00:00 GPS, as timeSeriesPreparation.Arc
%   stores time. A double cannot hold such a number (2^53 ns are 104 days), so one is refused HERE,
%   before the engine's lossless conversion could take a value that happens to be a whole number.
parts = split(string(name), ".");
name = parts(end);                               % "Fit.Jumps" is the fit's Jumps
if any(name == ["Span" "Jumps"]) && ~isempty(value) && ~isa(value, 'int64')
    throwAsCaller(MException("NonGravForces:fitCalibration:input" + name, ...
        "'%s' must be int64 ns past 2000-01-01 12:00:00 GPS, as timeSeriesPreparation.Arc " + ...
        "stores time -> got %s", name, class(value)));
end
end
