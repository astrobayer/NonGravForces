function [options, data] = callArguments(target, dataNames, args)
%CALLARGUMENTS The arguments of a calibration unit, separated into its options and its data.
%
%   [options, data] = callArguments(target, dataNames, args)
%
%   PRIVATE to +app. A calibration unit takes CHOICES (basis, knot spacing, bootstrap size,
%   gates: options, declared in the schema and completed by NonGravForces.optionSet) and DATA
%   (arcs, regressors, a Config, an lsqvce.Noise law: objects that are no options). Both arrive
%   in the unit's varargin; this separates them, so that the options are completed and checked
%   by the common engine and the data are returned as they were given.
%
%   Accepted beside the plain forms, so that a call written for 3.x keeps its meaning:
%     'Noise', <not a text>        -> the option Noise "law" and the data NoiseLaw (when the unit
%                                     declares NoiseLaw); the unit refuses what is no lsqvce.Noise
%     'Fit', {name, value, ...}    -> the sub-options "Fit.<name>"; a 'Regressors', 'NoiseLaw' or
%                                     'Noise' law pair in that cell is data and is returned in
%                                     data.Fit as name-value pairs for app.fitCalibration
%
% INPUT ARGUMENTS
%   Name       Size  Type    Units  Description
%   ----       ----  ----    -----  -----------
%   target     1x1   string  -      options target of the unit ("fitCalibration", "calibrate",
%                                   "perRevolution")
%   dataNames  1xN   string  -      the unit's data arguments (exact names)
%   args       1xM   cell    -      the unit's varargin: optionally first a 1x1 struct (options
%                                   given so far), then name-value pairs and engine flags
%
% OUTPUT ARGUMENTS
%   options  1x1  struct  -  the complete, checked, stamped options of target
%   data     1x1  struct  -  one field per name of dataNames ([] when not given), and .Fit, a 1x2K
%                            cell of the data pairs found in a 'Fit' cell
%
% ERRORS
%   NonGravForces:options:*        as NonGravForces.optionSet raises them
%   NonGravForces:<target>:inputFit  'Fit' given as a cell that is not name-value pairs
%   NonGravForces:fitCalibration:inputSpan, :inputJumps   a 'Span' or 'Jumps' that is not int64
%
% See also NonGravForces.optionSet.
%
% KEYWORDS options data arguments calibration
% Created 2026-12-17 by Claude Fable 5.2 (Anthropic), 23:10 UTC.
data = cell2struct(cell(numel(dataNames), 1), cellstr(dataNames), 1);
data.Fit = {};
fitData = ["Regressors" "NoiseLaw"];
rest = {};
k = 1;
if ~isempty(args) && isstruct(args{1})
    rest = args(1);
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
    if ~isName || k == numel(args) || (isName && string(name) == "-doc")
        rest = [rest, args(k)]; %#ok<AGROW>   a flag without a value, or what the engine refuses
        k = k + 1;
        continue
    end
    name = string(name);
    value = args{k + 1};
    localTime(name, value);
    if any(name == dataNames)
        data.(name) = value;
    elseif name == "Noise" && ~(ischar(value) || isstring(value)) && any(dataNames == "NoiseLaw")
        % a law (or what was meant as one: the unit judges it, <unit>:inputNoise) is data
        data.NoiseLaw = value;
        rest = [rest, {"Noise", "law"}]; %#ok<AGROW>
    elseif name == "Fit" && iscell(value)
        if mod(numel(value), 2) ~= 0
            throwAsCaller(MException("NonGravForces:" + target + ":inputFit", ...
                "'Fit' must be name-value pairs -> got a cell of %d", numel(value)));
        end
        for j = 1:2:numel(value)
            sub = string(value{j});
            localTime(sub, value{j + 1});
            if any(sub == fitData) || (sub == "Noise" && ~(ischar(value{j + 1}) || isstring(value{j + 1})))
                data.Fit = [data.Fit, value(j:j + 1)];
            else
                rest = [rest, {"Fit." + sub, value{j + 1}}]; %#ok<AGROW>
            end
        end
    else
        rest = [rest, {name, value}]; %#ok<AGROW>
    end
    k = k + 2;
end
options = NonGravForces.optionSet(target, rest{:});
end

function localTime(name, value)
%LOCALTIME 'Span' and 'Jumps' are int64 ns past 2000-01-01 12:00:00 GPS, as timeSeriesPreparation.Arc stores
%   time. A double cannot hold such a number (2^53 ns are 104 days), so one is refused HERE, before the
%   engine's lossless conversion could take a value that happens to be a whole number.
parts = split(string(name), ".");
name = parts(end);                               % "Fit.Jumps" is the fit's Jumps
if any(name == ["Span" "Jumps"]) && ~isempty(value) && ~isa(value, 'int64')
    throwAsCaller(MException("NonGravForces:fitCalibration:input" + name, ...
        "'%s' must be int64 ns past 2000-01-01 12:00:00 GPS, as timeSeriesPreparation.Arc stores time -> got %s", name, class(value)));
end
end
