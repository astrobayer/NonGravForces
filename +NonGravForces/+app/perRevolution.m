function [T, info] = perRevolution(obs, ref, varargin)
%PERREVOLUTION Accelerometer bias and diagonal scale fitted per orbital revolution, gated per window.
%
%   T = NonGravForces.app.perRevolution(obs, ref)
%   [T, info] = NonGravForces.app.perRevolution(obs, ref, 'OrbitPeriod_s', 5640, 'NBoot', 50, 'Effects', effects)
%
%   The per-revolution parameters the attribution regresses on its drivers
%   (N-03c; CONCEPT 6.2 and 7; the v3 plan's WP-16 `perRev`). The arc is cut
%   into contiguous windows of 'OrbitPeriod_s' from its first usable epoch, and in
%   each window NonGravForces.app.fitCalibration fits a CONSTANT bias and a
%   DIAGONAL scale, with the CRN filter, gates, noise model and bootstrap it
%   always uses -- one estimator, applied per window. The cross-track scale
%   is held at its a priori unless 'Fit' says otherwise, as in fitCalibration.
%
%   A GATED WINDOW IS NaN WITH ITS REASON, NEVER A NUMBER (v3 WP-16). Three
%   gates decide:
%     "window"            fewer than 'MinWindowFraction' of the rows the
%                         window should hold are usable (a gap, the filter's
%                         NaN edges, a short last window);
%     "insufficientData"  timeSeriesPreparation.observability refused an axis
%                         (its minimum-data gate inside fitCalibration);
%     "collinear"         fitCalibration's VIF gate refused (only with a
%                         'Scale' that estimates several columns per row).
%   Every other error propagates: a gate is a statement about the data, an
%   error elsewhere is a statement about the call.
%
%   EFFECT AMPLITUDES. With 'Effects' (the per-effect a priori on the raw
%   grid, e.g. the drag, radiation and thermal arcs a Model gives through
%   Model.budget), T carries amp_<name>: the RMS of each effect per window and
%   axis, the "per-effect a priori amplitudes" CONCEPT 6.2 regresses on.
%
% INPUT ARGUMENTS
%   Name  Size  Type                        Units  Description
%   ----  ----  ----                        -----  -----------
%   obs   1x1   timeSeriesPreparation.Arc   m/s^2  Observation, as for app.fitCalibration
%   ref   1x1   timeSeriesPreparation.Arc   m/s^2  Model on the kernel's raw grid, as for app.fitCalibration
%
% NAME-VALUE ARGUMENTS
%   Since 4.0.0 the CHOICES among these are options of the target "perRevolution" (NonGravForces.optionSet):
%   they may be given as name-value pairs, as one struct first after the positional arguments
%   (complete or not), or as a struct with pairs over it; names are exact (case-sensitive, no
%   abbreviation), and every problem of a call is reported in one error (NonGravForces:options:*).
%   NonGravForces.optionSet("perRevolution", "-doc") prints them. 'Effects' is data.
%   Name               Size  Type    Units  Description
%   ----               ----  ----    -----  -----------
%   OrbitPeriod_s      1x1   double  s      Window length, the orbital period; default 5640 (~490 km)
%                                           (syntheticPair's name). (Its old name 'Period_s' was
%                                           removed in 2.0.0.)
%   MinWindowFraction  1x1   double  -      Usable share of a window's rows below which it is gated;
%                                           default 0.8
%   NBoot              1x1   double  -      Bootstrap replicates per window, 0 for formal sigmas;
%                                           default 50
%   Seed               1x1   double  -      Bootstrap seed; window w uses Seed + w (so window 1 does
%                                           not use fitCalibration's Seed itself); default 0
%   Fit                1x1   struct  -      Further app.fitCalibration options as sub-options
%                                           ("Fit.Robust"), or 'Fit', {name, value, ...} (Kernel,
%                                           FixCrossTrack, Noise, Robust, ...); 'BiasBasis',
%                                           'ScaleBasis', 'Span', 'NBoot' and 'Seed' are this unit's
%   Effects            1xE   struct  m/s^2  .name (string) .arc (timeSeriesPreparation.Arc, 3 axes,
%                                           any epochs); default none
%
% OUTPUT ARGUMENTS
%   Name  Size  Type    Units  Description
%   ----  ----  ----    -----  -----------
%   T     RxN   table   -      One row per window: window, t0, t1, tMid (int64 ns past
%                              2000-01-01 12:00:00 GPS, as Arc.t), usableFraction (share of the
%                              window's expected rows that are usable), scale, sigmaScale (Rx3, NaN where
%                              held or gated), bias, sigmaBias (Rx3, m/s^2), gate (Rx3 string:
%                              "pass", "warn" -- fitted with a VIF above VifMax on one model
%                              column -- or the reason it is NaN), and amp_<name> (Rx3, m/s^2)
%                              per effect. (The column usable, the old name of usableFraction, was
%                              removed in 2.0.0.) UserData:
%                              .period_s .nBoot .sigma ("bootstrap" or "formal")
%   info  1x1   struct  -      .calibrations (1xR cell of app.Calibration, [] where gated)
%                              .messages (Rx1 string, the gate's message where gated)
%
% ACCURACY
%   Each window has app.fitCalibration's accuracy on its own rows. A window is
%   a short arc: its scale rests on one revolution of signal, so its sigma is
%   larger than a day's by roughly sqrt(revolutions), and its spectral
%   bootstrap rests on the residual spectrum of fewer rows (coarser frequency
%   bins: fitCalibration's ACCURACY). The window edges are fixed in time,
%   not tied to the ascending node; a per-revolution parameter therefore
%   averages over one revolution whatever its phase.
%
% ERRORS
%   NonGravForces:perRevolution:inputArc      obs is not a three-column timeSeriesPreparation.Arc
%   NonGravForces:perRevolution:inputFit      'Fit' sets a pair this unit owns, or is not name-value
%   NonGravForces:perRevolution:inputEffects  an effect without .name and a 3-axis .arc
%   NonGravForces:perRevolution:dataEmpty     no usable observation epoch
%   NonGravForces:fitCalibration:*            an estimator error that is not a gate
%   timeSeriesPreparation:*, lsqvce:*         as app.fitCalibration
%
% REFERENCES
%   timeSeriesPreparation docs/CONCEPT.md 6.2 and 7; the v3 plan
%   (docs/inputs/HANDOVER_AccelCal_v3.md) WP-16.
%
% EXAMPLE
%   D = zeros(3); D(1, 1) = 0.02;
%   [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.5, 'ScaleDrift', D);
%   T = NonGravForces.app.perRevolution(obs, ref, 'NBoot', 0);
%   T(:, ["tMid" "scale" "gate"])
%
% See also NonGravForces.app.attributeRevolutions, NonGravForces.app.fitCalibration, NonGravForces.app.calibrate.
%
% KEYWORDS calibration per-revolution accelerometer scale bias window gate attribution
% Created 2026-10-15 by Claude (Anthropic) for Matthias Weigelt; 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments
    obs (1,1)
    ref (1,1)
end
arguments (Repeating)
    varargin
end
% The CHOICES are options of the target "perRevolution", the fit's as its sub-options "Fit"; 'Effects' is data.
[args, fitData] = calibrationShorthands("perRevolution", "Effects", varargin);
[choice, dataPairs] = NonGravForces.internal.optionsEntry("perRevolution", "Effects", args);
data = dataArguments(dataPairs{:});
options = struct('OrbitPeriod_s', choice.OrbitPeriod_s, 'MinWindowFraction', choice.MinWindowFraction, ...
    'NBoot', choice.NBoot, 'Seed', choice.Seed, 'Fit', [], 'Effects', []);
options.Fit = fitArguments(choice, fitData);          % what the caller GAVE for the fit, as name-value pairs
options.Effects = struct('name', {}, 'arc', {});
if ~isempty(data.Effects)
    if ~isstruct(data.Effects)
        NonGravForces.fail("perRevolution", "inputEffects", "each effect needs a .name and a three-axis timeSeriesPreparation.Arc in .arc -> check 'Effects'");
    end
    options.Effects = data.Effects;
end
unit = "perRevolution";
if ~isa(obs, 'timeSeriesPreparation.Arc') || size(obs.obs, 2) ~= 3
    NonGravForces.fail(unit, "inputArc", "obs must be one timeSeriesPreparation.Arc with three acceleration columns -> got a %s", class(obs));
end
if mod(numel(options.Fit), 2) ~= 0 || any(ismember(lower(string(options.Fit(1:2:end))), ["biasbasis" "scalebasis" "span" "nboot" "seed"]))
    NonGravForces.fail(unit, "inputFit", "'Fit' must be name-value pairs and may not set BiasBasis, ScaleBasis, Span, NBoot or Seed -> those belong to the per-revolution design");
end
for e = options.Effects(:)'
    if ~(isstring(e.name) || ischar(e.name)) || ~isa(e.arc, 'timeSeriesPreparation.Arc') || size(e.arc.obs, 2) ~= 3
        NonGravForces.fail(unit, "inputEffects", "each effect needs a .name and a three-axis timeSeriesPreparation.Arc in .arc -> check 'Effects'");
    end
end

usable = obs.weights > 0 & ~obs.filled & all(isfinite(obs.obs), 2);
if ~any(usable)
    NonGravForces.fail(unit, "dataEmpty", "the observation has no usable epoch -> check the arc's weights and NaN windows");
end
period = int64(round(options.OrbitPeriod_s * 1e9));
tStart = obs.t(find(usable, 1));
tLast = obs.t(find(usable, 1, 'last'));
R = max(1, ceil(double(tLast - tStart + 1) / double(period)));
dt = double(median(diff(obs.t))) / 1e9;
nExpected = options.OrbitPeriod_s / dt;

t0 = tStart + int64(0:R - 1)' * period; t1 = t0 + period; tMid = t0 + period / 2;
usableFraction = nan(R, 1); scale = nan(R, 3); sScale = nan(R, 3); bias = nan(R, 3); sBias = nan(R, 3);
gate = strings(R, 3); messages = strings(R, 1); cals = cell(1, R);
amp = localEffectAmplitudes(options.Effects, t0, t1);
for w = 1:R
    rows = obs.t >= t0(w) & obs.t < t1(w);
    usableFraction(w) = nnz(usable & rows) / nExpected;
    if usableFraction(w) < options.MinWindowFraction
        gate(w, :) = "window";
        messages(w) = sprintf("%.3g of the window's rows are usable, below %g", usableFraction(w), options.MinWindowFraction);
        continue
    end
    obsW = obs.derive(obs.t(rows), obs.obs(rows, :), "NonGravForces.app.perRevolution.window", struct('window', w));
    [cals{w}, row, gate(w, :), messages(w)] = localFitWindow(obsW, ref, options, w);
    if isempty(cals{w}), continue, end
    scale(w, :) = row.scale; sScale(w, :) = row.sigmaScale; bias(w, :) = row.bias; sBias(w, :) = row.sigmaBias;
end

T = table((1:R)', t0, t1, tMid, usableFraction, scale, sScale, bias, sBias, gate, ...
    'VariableNames', {'window', 't0', 't1', 'tMid', 'usableFraction', 'scale', 'sigmaScale', 'bias', 'sigmaBias', 'gate'});
for k = 1:numel(options.Effects)
    T.("amp_" + string(options.Effects(k).name)) = amp{k};
end
sigmaKind = "formal"; if options.NBoot > 0, sigmaKind = "bootstrap"; end
T.Properties.UserData = struct('period_s', options.OrbitPeriod_s, 'nBoot', options.NBoot, 'sigma', sigmaKind);
info = struct('calibrations', {cals}, 'messages', messages);
end

% =========================================================================================
function amp = localEffectAmplitudes(effects, t0, t1)
%LOCALEFFECTAMPLITUDES Per effect, the RMS of each axis over each window [t0, t1) (NaN without samples).
R = numel(t0); nE = numel(effects);
amp = repmat({nan(R, 3)}, 1, nE);
for w = 1:R
    for k = 1:nE
        a = effects(k).arc;
        in = a.t >= t0(w) & a.t < t1(w);
        if any(in), amp{k}(w, :) = sqrt(mean(a.obs(in, :).^2, 1, "omitnan")); end
    end
end
end

function [cal, row, gate, message] = localFitWindow(obsW, ref, options, w)
%LOCALFITWINDOW One window's constant-bias, diagonal-scale fit (seed Seed + w); a gate's refusal
% gives cal [] and the reason in every axis of gate, with its message.
ax = ["x" "y" "z"];
row = struct('scale', nan(1, 3), 'sigmaScale', nan(1, 3), 'bias', nan(1, 3), 'sigmaBias', nan(1, 3));
gate = strings(1, 3); message = "";
try
    [cal, fi] = NonGravForces.app.fitCalibration(obsW, ref, options.Fit{:}, 'BiasBasis', "constant", ...
        'NBoot', options.NBoot, 'Seed', options.Seed + w);
catch err
    switch err.identifier
        case "timeSeriesPreparation:observability:insufficientData", reason = "insufficientData";
        case "NonGravForces:fitCalibration:numericCollinear",        reason = "collinear";
        otherwise, rethrow(err);
    end
    cal = []; gate(:) = reason; message = string(err.message);
    return
end
for i = 1:3
    if any(fi.names{i} == "S_" + ax(i) + ax(i))
        row.scale(i) = cal.scale(i, i);
        if options.NBoot > 0, row.sigmaScale(i) = cal.uncertainty.sigmaScaleBootstrap(i, i);
        else, row.sigmaScale(i) = cal.uncertainty.sigmaScaleFormal(i, i);
        end
    end
    row.bias(i) = cal.bias.coef(i, 1);
    if ~isempty(cal.bias.cov{i}), row.sigmaBias(i) = sqrt(cal.bias.cov{i}(1, 1)); end
    gate(i) = cal.gates.verdict(i);
end
end

function data = dataArguments(data)
%DATAARGUMENTS The data of perRevolution, by name (R-163): what NonGravForces.internal.optionsEntry
%   returned as dataPairs; a name not given is [].
arguments
    data.Effects = []
end
end
