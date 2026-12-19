function res = calibrate(acc, reference, varargin)
%CALIBRATE Calibrate an accelerometer arc against a NonGravForces Model or a reference arc, through timeSeriesPreparation.run and lsqvce.fit.
%
%   res = NonGravForces.app.calibrate(acc, M, 'Orbit', orb, 'Attitude', att)   % a priori from the Model
%   res = NonGravForces.app.calibrate(acc, refArc)                              % an external reference
%   res = NonGravForces.app.calibrate(acc, M, 'Orbit', orb, 'Fit', {'BiasBasis', "pspline", 'Scale', "full"})
%   res = NonGravForces.app.calibrate(accDays, M, 'Orbit', orbDays)            % N days, one scale (N-09)
%
%   A CAMPAIGN (N-09; CONCEPT 6.6). With acc a 1xN Arc array (one per day, in
%   time order), run runs in campaign mode (one result per day; a refused
%   day keeps its MException and the campaign continues), each day gets its
%   own reference (the Model along 'Orbit' -- a 1xN struct array, or one orbit
%   covering every day -- or a 1xN reference Arc array, or one Arc covering
%   all), and app.fitCalibration fits the days that ran JOINTLY: one common
%   scale, one bias per day ('Fit', {'ScaleMode', "perArc"} for N independent
%   fits). The result's layout differs from one arc's (OUTPUT ARGUMENTS).
%   'FitDetectedJumps' true is refused in a campaign, as fitCalibration's
%   common mode refuses 'Jumps', and before run runs.
%
%   THE APPLICATION OF CONCEPT 4 AND 6.2: one call from an observation arc to
%   a calibration, with every instrument stage on the one code path of
%   timeSeriesPreparation.run (v3 F4) and every number estimated by
%   lsqvce.fit (through app.fitCalibration). It replaces the matrix-in,
%   struct-out app.calibrate of 0.12.0 outright (owner ruling 2026-10-14).
%
%   1. REFERENCE. With a Model, the a priori acceleration is evaluated at the
%      ORBIT's epochs -- body frame, per effect (drag, radiation, thermal: the
%      arrays Model.budget sums) -- over the observation span widened by half
%      a CRN window, and interpolated onto the kernel's raw grid (10 Hz for
%      "ACC") by pchip, which is shape-preserving and so does not overshoot an
%      eclipse transition. The Model is not evaluated at 10 Hz: that would cost
%      ten times as much for a signal the CRN band (0.035 Hz) cannot see the
%      difference in. With an Arc, the reference is taken as given and must
%      already lie on the raw grid.
%   2. INSTRUMENT STAGES. timeSeriesPreparation.run(acc, Reference = ref):
%      mask, crn (the reference filtered like the L1B data), align, qc. Its
%      layers become zero weights of the arc the fit sees. Its "jump" events
%      are converted from UTC to GPS through referenceSystem and reported in
%      diagnostics.jumps; with 'FitDetectedJumps' true they become step
%      parameters of the bias (CONCEPT 6.1 row 2: a jump is a Heaviside column,
%      never a mask). THAT IS OPT-IN, measured: qc screens the UNCALIBRATED
%      residual, obs minus model, where a scale error and a bias drift look like
%      level changes to the change-point detector. On a 0.25-day synthetic arc
%      the spurious jumps it found, fitted as steps, put the scale 22 bootstrap
%      sigma off the truth and the fit took 17 minutes (CI run of 033ac76).
%      Declare the jumps you trust with 'Fit', {'Jumps', t}, or pass
%      'FitDetectedJumps' true after reading diagnostics.jumps -- not both: the
%      two together are refused (inputJumps), since one list would silently
%      replace the other; to fit both, pass their union in 'Fit'.
%   3. ESTIMATION. app.fitCalibration(run's arc, raw reference) with the
%      kernel of the run's crn preset and the jumps; 'Fit' passes any of its
%      name-value arguments on.
%   4. ATTRIBUTION (per arc; the per-revolution regression on drivers is
%      N-03). With a Model, the fit residual of each axis is regressed on the
%      CRN-filtered per-effect series plus a constant, through lsqvce.fit: its
%      coefficient divided by S_ii is the RELATIVE correction each effect's
%      a priori would need. When the effect columns are collinear (VIF above
%      'AttributionVifMax' from timeSeriesPreparation.observability) the axis's
%      verdict is "unresolved" and no correction is claimed (CONCEPT 6.2). With
%      an Arc reference there are no effects and the verdict is "unavailable".
%      This gate is the attribution's own; the fit's VIF gate is
%      'Fit', {'VifMax', v}.
%
%   EPOCHS. acc.t, diagnostics.jumps and every epoch app.fitCalibration
%   takes are int64 ns past 2000-01-01 12:00:00 GPS (Arc.t, referenceSystem
%   'j2000Nanoseconds').
%
% INPUT ARGUMENTS
%   Name       Size  Type                          Units  Description
%   ----       ----  ----                          -----  -----------
%   acc        1xN   timeSeriesPreparation.Arc     m/s^2  Observation, three axes in m/s2 (e.g. ACT1B,
%                                                         lin_accl_x/y/z); its product selects the preset
%   reference  1x1   NonGravForces.Model or Arc    m/s^2  The a priori: a Model (needs 'Orbit'), or an
%                                                         Arc with acc's three columns on the raw grid
%                                                         (a campaign: one Arc or one per arc)
%
% NAME-VALUE ARGUMENTS
%   Since 4.0.0 the CHOICES among these are options of the target "calibrate" (NonGravForces.optionSet):
%   they may be given as name-value pairs, as one struct first after the positional arguments
%   (complete or not), or as a struct with pairs over it; names are exact (case-sensitive, no
%   abbreviation), and every problem of a call is reported in one error (NonGravForces:options:*).
%   NonGravForces.optionSet("calibrate", "-doc") prints them. 'Orbit', 'Attitude', 'Config', 'QualFlags' and 'Thrusters' are data.
%   Name               Size  Type    Units  Description
%   ----               ----  ----    -----  -----------
%   Orbit              1xN   struct  -      .epoch (referenceSystem epoch, GPS), .r and .v (3xK, GCRS,
%                                           m and m/s), e.g. from io.readGNV1B; required with a
%                                           Model. It should cover the arc plus half a CRN window;
%                                           it is clipped to its overlap with that span and refused
%                                           only without any overlap
%   Attitude           1x1   object  -      geom.AttitudeProvider, evaluated at the orbit epochs; []
%                                           (default) uses the Model's own provider
%   Config             1x1   object  -      timeSeriesPreparation.Config; default Config(acc) (of the
%                                           first arc in a campaign); run.filterReference is set true
%                                           either way
%   QualFlags          1x1   struct  -      Passed to run's mask stage; default none
%   Thrusters          1x1   Arc     -      THR1B Arc, passed to run's mask stage; for an Arc array one
%                                           Arc per arc, or a cell with one entry per arc ([] for
%                                           none); default none
%   FitDetectedJumps   1x1   logical -      Fit run's "jump" events as bias steps; default false (they
%                                           are reported in diagnostics.jumps either way). Refused
%                                           beside 'Fit', {'Jumps', t}. (Its old name 'Jumps' was
%                                           removed in 2.0.0.)
%   AttributionVifMax  1x1   double  -      The attribution's VIF gate (step 4); default 10. (Its old name
%                                           'VifMax' was removed in 2.0.0.) The fit's own gate is
%                                           'Fit', {'VifMax', v}
%   Fit                1x1   struct  -      The options of app.fitCalibration as sub-options:
%                                           "Fit.BiasBasis", "Fit.NBoot", "Fit.Jumps", ... (or a
%                                           struct). 'Fit', {name, value, ...} is still taken, and
%                                           is the way to hand the fit its data ('Regressors',
%                                           'NoiseLaw'); default: the fit's defaults
%
% OUTPUT ARGUMENTS
%   Name  Size  Type    Units  Description
%   ----  ----  ----    -----  -----------
%   res   1x1   struct  -      One arc or a campaign; the two layouts differ, below
%
%   res, one arc: timeSeriesPreparation.run's fields (arc, reference, diagnostics, correlation,
%   flags, config, provenance), and
%     .diagnostics.fit           app.fitCalibration's info (one-arc layout)
%     .diagnostics.rawReference  the reference on the raw grid, as fitted (Arc)
%     .diagnostics.jumps         1xJ int64, qc's jump epochs; fitted only with 'FitDetectedJumps'
%     .calibration               app.Calibration
%     .attribution               .effects (1xE string), .rms (Ex3, m/s^2, the a priori RMS of the
%                                filtered effects over the fitted rows), .share (Ex3),
%                                .relativeCorrection (Ex3), .sigma (Ex3), .vif (Ex3), .verdict
%                                (1x3: "resolved" | "unresolved" | "unavailable"), .note
%   res, a campaign of N arcs: timeSeriesPreparation.run's campaign fields (results, summary,
%   errors, manifest, parallel, ...), and
%     .used          1xN logical: the days run accepted, which the joint fit used
%     .fit           app.fitCalibration's info over the USED days: common mode .residual{j} and
%                    .rows{j} (j = 1..nnz(used), the j-th used day), perArc mode .arcs{j}
%     .calibration   1xN cell over ALL days: day k's app.Calibration, [] for a day run refused
%     .attribution   1xN cell over all days, as .calibration; each as one arc's .attribution
%   A campaign has no .diagnostics: run's per-day diagnostics are in .results{k}.
%
% ACCURACY
%   The interpolation of the Model from the orbit epochs (1 s for GNV1B) to
%   the 10 Hz raw grid is pchip, third order in the step on smooth stretches.
%   MEASURED across a shadow entry (standard preset, 490 km, against the Model
%   evaluated at 10 Hz; tNgfCalibrate/calibrateReferenceInterpolationPrecision):
%   1.1e-10 m/s^2 on the raw grid at the shadow boundary, 9.3e-13 m/s^2 after
%   the CRN filter, 3e-5 of the filtered signal -- far below the Model's own
%   error (density, 10-30 %). The Model is evaluated in ONE call per arc
%   (per day in a campaign), so a transient thermal model (Thermal.Model
%   "transient", the standard preset's since PR #126) starts its walls from the
%   steady state at the first orbit epoch used, half a CRN window before the
%   arc; nothing carries them from one day to the next. The estimation accuracy is
%   app.fitCalibration's; the stages' are timeSeriesPreparation's.
%
% ERRORS
%   NonGravForces:calibrate:inputArc         acc is not a three-axis Arc in m/s2
%   NonGravForces:calibrate:inputReference   reference is neither a Model nor such an Arc, one arc
%                                            with several references, or a campaign's reference
%                                            array whose length is neither 1 nor N
%   NonGravForces:calibrate:inputOrbit       a Model without 'Orbit', a malformed Orbit (fields, 3xK
%                                            shapes, increasing epochs; a campaign's not 1 or 1xN), or
%                                            an orbit that does not overlap the arc
%   NonGravForces:calibrate:inputConfig      the Config names no CRN preset
%   NonGravForces:calibrate:inputJumps       'FitDetectedJumps' true beside 'Fit', {'Jumps', t}
%   NonGravForces:calibrate:dataEmpty        a campaign in which run refused every day
%   NonGravForces:calibrate:unsupportedMultiArc  'FitDetectedJumps' true in a campaign
%   NonGravForces:fitCalibration:*           the estimate
%   NonGravForces:Model:*                    the Model evaluation
%   timeSeriesPreparation:*, lsqvce:*, referenceSystem:*   propagated unwrapped
%
% REFERENCES
%   timeSeriesPreparation docs/CONCEPT.md 4 (the entry and the result fields),
%   6.1 (the stages), 6.2 (the observation equation and the attribution gate);
%   Fritsch F., Carlson R. (1980) SIAM J. Numer. Anal. 17:238 (pchip);
%   Klinger B., Mayer-Guerr T. (2016) Adv. Space Res. 58:1597.
%
% EXAMPLE
%   % The committed 600 s excerpt of 2020-01-01, GRACE-C, against the fast preset (the standard
%   % preset as shipped also needs 'DensityScale': see NonGravForces.env.densityScale).
%   root = fileparts(which('setup_NonGravForces'));  f = @(varargin) fullfile(root, varargin{:});
%   eop = referenceSystem.readEop(f('data', 'eop', 'finals2000A_2019-09_2020-03.all'));
%   sw = NonGravForces.io.spaceWeather(f('data', 'spaceweather', 'SW-All_2019-09_2020-03.csv'));
%   [ep, r, v] = NonGravForces.io.readGNV1B(f('data', 'samples', 'GNV1B_2020-01-01_C_04.txt'), 'Eop', eop);
%   [epA, q] = NonGravForces.io.readSCA1B(f('data', 'samples', 'SCA1B_2020-01-01_C_04.txt'));
%   att = NonGravForces.geom.AttitudeProvider(epA, q);
%   [epC, a] = NonGravForces.io.readACC1B(f('data', 'samples', 'ACT1B_2020-01-01_C_04.txt'));
%   n = {'lin_accl_x', 'lin_accl_y', 'lin_accl_z'};
%   aux = struct("obsNames", {n}, "variableNames", {n}, "variableFieldNames", {n}, "variableUnits", ...
%       cell2struct({'m/s2'; 'm/s2'; 'm/s2'}, n, 1), "fileName", "ACT1B_2020-01-01_C_04.txt", "product", "ACT1B");
%   acc = timeSeriesPreparation.Arc(referenceSystem.epochTo(epC, "j2000Nanoseconds"), a.', aux);
%   M = NonGravForces.Model(NonGravForces.geom.graceFO("C"), NonGravForces.optionSet("model", "Preset", "fast"), 'Attitude', att, ...
%       'Eop', eop, 'SpaceWeather', sw, 'Exponential', struct('rho0_kg_m3', 3e-12, 'h0_m', 450e3, 'H_m', 60e3));
%   res = NonGravForces.app.calibrate(acc, M, 'Orbit', struct('epoch', ep, 'r', r, 'v', v), 'Attitude', att, 'Fit', {'NBoot', 50});
%   res.calibration.summaryTable()
%
% See also NonGravForces.app.fitCalibration, NonGravForces.app.Calibration, timeSeriesPreparation.run, NonGravForces.Model.
%
% KEYWORDS calibration accelerometer application run lsqvce Model reference attribution jumps
% Created 2026-09-09 by Claude Opus 5 (Anthropic); rewritten 2026-10-15 by Claude (Anthropic) for Matthias Weigelt (N-02c); 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments
    acc (1,:)
    reference (1,:)
end
arguments (Repeating)
    varargin
end
% The CHOICES are options of the target "calibrate", the fit's as its sub-options "Fit"; the rest is data.
names = ["Orbit" "Attitude" "Config" "QualFlags" "Thrusters"];
[args, fitData] = calibrationShorthands("calibrate", names, varargin);
[choice, dataPairs] = NonGravForces.internal.optionsEntry("calibrate", names, args);
data = dataArguments(dataPairs{:});
options = struct('Orbit', [], 'Attitude', [], 'Config', [], 'QualFlags', [], 'Thrusters', [], ...
    'FitDetectedJumps', choice.FitDetectedJumps, 'AttributionVifMax', choice.AttributionVifMax, 'Fit', []);
options.Orbit = data.Orbit; options.Attitude = data.Attitude; options.Config = data.Config;
options.QualFlags = data.QualFlags; options.Thrusters = data.Thrusters;
options.Fit = fitArguments(choice, fitData);          % what the caller GAVE for the fit, as name-value pairs
unit = "calibrate";
if options.FitDetectedJumps && localHasName(options.Fit, "Jumps")
    NonGravForces.fail(unit, "inputJumps", "'FitDetectedJumps' true and 'Fit', {'Jumps', t} each give the bias steps, and one list would replace the other -> pass one of them; to fit both, run once and pass 'Fit', {'Jumps', union(res.diagnostics.jumps, t)}");
end
if isa(acc, 'timeSeriesPreparation.Arc') && numel(acc) > 1
    res = localCampaign(acc, reference, options, unit);
    return
end
if numel(reference) ~= 1
    NonGravForces.fail(unit, "inputReference", "one arc takes one reference -> got %d", numel(reference));
end
if ~isa(acc, 'timeSeriesPreparation.Arc') || size(acc.obs, 2) ~= 3 || any(acc.units ~= "m/s2")
    NonGravForces.fail(unit, "inputArc", "acc must be one timeSeriesPreparation.Arc with three acceleration columns in m/s2 -> got a %s", class(acc));
end
[cfg, K] = localConfigKernel(options.Config, acc, unit);

% --- 1. the reference on the raw grid ------------------------------------------------------
effects = struct('name', {}, 'arc', {});
if isa(reference, 'NonGravForces.Model')
    [ref, effects] = localModelReference(reference, acc, K, options.Orbit, options.Attitude, unit);
elseif isa(reference, 'timeSeriesPreparation.Arc') && size(reference.obs, 2) == 3 && all(reference.units == "m/s2")
    ref = reference;
else
    NonGravForces.fail(unit, "inputReference", "the reference must be a NonGravForces.Model or a three-axis timeSeriesPreparation.Arc in m/s2 -> got a %s", class(reference));
end

% --- 2. the instrument stages --------------------------------------------------------------
runArgs = localRunArgs(ref, cfg, options);
res = timeSeriesPreparation.run(acc, runArgs{:});
jumps = localJumpEpochs(res.flags.events);

% --- 3. the estimate -----------------------------------------------------------------------
fitJumps = zeros(1, 0, 'int64');
if options.FitDetectedJumps, fitJumps = jumps; end
fitArgs = localMerge({'Kernel', K, 'Jumps', fitJumps}, options.Fit);
[cal, info] = NonGravForces.app.fitCalibration(res.arc, ref, fitArgs{:});
res.diagnostics.fit = info;
res.diagnostics.jumps = jumps;
res.diagnostics.rawReference = ref;
res.calibration = cal;

% --- 4. attribution ------------------------------------------------------------------------
res.attribution = localAttribution(effects, cal, info, res.arc, K, options.AttributionVifMax);
end

% =========================================================================================
function res = localCampaign(acc, reference, options, unit)
%LOCALCAMPAIGN N days: run in campaign mode, a reference per day, one joint fit (N-09).
N = numel(acc);
for k = 1:N
    if size(acc(k).obs, 2) ~= 3 || any(acc(k).units ~= "m/s2")
        NonGravForces.fail(unit, "inputArc", "every arc must have three acceleration columns in m/s2 -> arc %d has %d", k, size(acc(k).obs, 2));
    end
end
if options.FitDetectedJumps
    % Refused before run runs (it was refused after it until 1.1.0, the campaign's cost spent).
    NonGravForces.fail(unit, "unsupportedMultiArc", "'FitDetectedJumps' are per day and a joint fit takes one bias block per day -> calibrate each day alone, or leave 'FitDetectedJumps' false");
end
[cfg, K] = localConfigKernel(options.Config, acc(1), unit);

% --- 1. a reference per day ----------------------------------------------------------------
refs = cell(1, N); effects = cell(1, N);
if isscalar(reference) && isa(reference, 'NonGravForces.Model')
    orb = options.Orbit;
    if ~(isstruct(orb) && (isscalar(orb) || numel(orb) == N))
        NonGravForces.fail(unit, "inputOrbit", "a campaign against a Model needs 'Orbit' as one struct covering every day or a 1x%d struct array -> got %d", N, numel(orb));
    end
    for k = 1:N
        [refs{k}, effects{k}] = localModelReference(reference, acc(k), K, orb(min(k, numel(orb))), options.Attitude, unit);
    end
elseif isa(reference, 'timeSeriesPreparation.Arc') && (isscalar(reference) || numel(reference) == N)
    for k = 1:N
        refs{k} = reference(min(k, numel(reference)));
        effects{k} = struct('name', {}, 'arc', {});
    end
else
    NonGravForces.fail(unit, "inputReference", "a campaign's reference is a Model, one Arc covering every day, or one Arc per day -> got %d of %s", numel(reference), class(reference));
end
refArr = [refs{:}];

% --- 2. the instrument stages, campaign mode -------------------------------------------------
runArgs = localRunArgs(refArr, cfg, options);
res = timeSeriesPreparation.run(acc, runArgs{:});
used = ~cellfun(@isempty, res.results(:)');
if ~any(used)
    NonGravForces.fail(unit, "dataEmpty", "run refused every day of the campaign -> read res.summary and res.errors of timeSeriesPreparation.run");
end

% --- 3. the joint estimate ---------------------------------------------------------------------
arcs = cellfun(@(r) r.arc, res.results(used));
fitArgs = localMerge({'Kernel', K}, options.Fit);
[cal, info] = NonGravForces.app.fitCalibration(arcs, refArr(used), fitArgs{:});
res.used = used;
res.fit = info;
res.calibration = cell(1, N);
res.attribution = cell(1, N);
idx = find(used);
for j = 1:numel(idx)
    k = idx(j);
    res.calibration{k} = cal(j);
    if isfield(info, 'residual') && iscell(info.residual)
        dayInfo = struct('residual', info.residual{j}, 'rows', info.rows{j});
    else
        dayInfo = info.arcs{j};
    end
    res.attribution{k} = localAttribution(effects{k}, cal(j), dayInfo, arcs(j), K, options.AttributionVifMax);
end
end

% =========================================================================================
function tf = localHasName(args, name)
%LOCALHASNAME Whether the name-value cell args sets name (case-insensitive).
tf = false;
for k = 1:2:numel(args)
    if (ischar(args{k}) || isstring(args{k})) && strcmpi(string(args{k}), name), tf = true; end
end
end

function [cfg, K] = localConfigKernel(cfg, acc, unit)
%LOCALCONFIGKERNEL The Config (default Config(acc)) with run.filterReference set, and its CRN kernel.
if isempty(cfg), cfg = timeSeriesPreparation.Config(acc); end
c = toStruct(cfg);
if ~isfield(c, 'crn') || ~isfield(c.crn, 'preset') || isempty(c.crn.preset) || strlength(string(c.crn.preset)) == 0
    NonGravForces.fail(unit, "inputConfig", "the Config names no CRN preset, so the reference cannot be filtered like the L1B data -> set(cfg, ""crn"", ""preset"", ""ACC"")");
end
K = timeSeriesPreparation.crnKernel(string(c.crn.preset));
cfg = set(cfg, "run", "filterReference", true);
end

function runArgs = localRunArgs(ref, cfg, options)
%LOCALRUNARGS The name-value arguments of timeSeriesPreparation.run.
runArgs = {'Reference', ref, 'Config', cfg};
if ~isempty(options.QualFlags), runArgs = [runArgs, {'QualFlags', options.QualFlags}]; end
if ~isempty(options.Thrusters), runArgs = [runArgs, {'Thrusters', options.Thrusters}]; end
end

function jumps = localJumpEpochs(ev)
%LOCALJUMPEPOCHS run's "jump" events (UTC datetimes) as sorted int64 ns past 2000-01-01 12:00:00 GPS.
jumps = zeros(1, 0, 'int64');
if isempty(ev) || height(ev) == 0, return, end
isJump = ev.class == "jump";
if any(isJump)
    e = referenceSystem.convertTimeScale(referenceSystem.datetimeToEpoch(ev.tStart(isJump), "UTC"), "GPS");
    jumps = unique(referenceSystem.epochTo(e, "j2000Nanoseconds")).';
end
end

% =========================================================================================
function [ref, effects] = localModelReference(M, acc, K, orb, att, unit)
%LOCALMODELREFERENCE The Model at the orbit epochs, per effect, pchip onto the kernel's raw grid.
if ~isstruct(orb) || ~all(isfield(orb, {'epoch', 'r', 'v'}))
    NonGravForces.fail(unit, "inputOrbit", "a Model reference needs 'Orbit' with .epoch, .r and .v (e.g. io.readGNV1B) -> the a priori is evaluated along the orbit");
end
ep = orb.epoch;
if string(ep.scale) ~= "GPS", ep = referenceSystem.convertTimeScale(ep, "GPS"); end
tOrb = referenceSystem.epochTo(ep, "j2000Nanoseconds");
n = numel(tOrb);
if ~isequal(size(orb.r), [3 n]) || ~isequal(size(orb.v), [3 n]) || any(diff(tOrb) <= 0)
    NonGravForces.fail(unit, "inputOrbit", "'Orbit' needs .r and .v of 3x%d and strictly increasing epochs -> check the orbit product", n);
end
step = int64(round(1e9 / K.fs));
half = int64(K.Nh) * step;
t0 = acc.t(1);
lo = max(acc.t(1) - half, tOrb(1)); hi = min(acc.t(end) + half, tOrb(end));
k0 = localCeilDiv(lo - t0, step); k1 = localFloorDiv(hi - t0, step);
if k1 <= k0
    NonGravForces.fail(unit, "inputOrbit", "the orbit (%d epochs) does not overlap the arc -> supply the orbit of the same span", n);
end
tRaw = t0 + (k0:k1).' * step;
use = find(tOrb >= tRaw(1), 1) - 1:find(tOrb <= tRaw(end), 1, 'last') + 1;
use = use(use >= 1 & use <= n);
epUse = referenceSystem.daySecondToEpoch([ep.day(use), ep.sec(use)], ep.scale);
q = [];
if ~isempty(att), q = att.at(epUse); end
[a, ai] = M.accel(epUse, orb.r(:, use), orb.v(:, use), q);
ts = double(tOrb(use) - t0) / 1e9; tq = double(tRaw - t0) / 1e9;
names = cellstr(acc.names);
ref = localArc(tRaw, pchip(ts, a, tq).', names, "MODEL");
eff = ["drag" "radiation" "thermal"];
effects = struct('name', {}, 'arc', {});
for k = 1:numel(eff)
    effects(k).name = eff(k);
    effects(k).arc = localArc(tRaw, pchip(ts, ai.(eff(k)), tq).', names, "MODEL_" + upper(eff(k)));
end
end

function att = localAttribution(effects, cal, info, arc, K, vifMax)
%LOCALATTRIBUTION Per axis, the fit residual on the filtered per-effect a priori, through lsqvce.fit.
if isempty(effects)
    att = struct('effects', strings(1, 0), 'rms', zeros(0, 3), 'share', zeros(0, 3), ...
        'relativeCorrection', zeros(0, 3), 'sigma', zeros(0, 3), 'vif', zeros(0, 3), ...
        'verdict', repmat("unavailable", 1, 3), ...
        'note', "the reference is an Arc: per-effect series need a NonGravForces.Model");
    return
end
E = numel(effects);
H = cell(1, E);
for k = 1:E
    H{k} = timeSeriesPreparation.crnApply(effects(k).arc, K, OutputEpochs = arc.t).obs;
end
rmsE = nan(E, 3); relCorr = nan(E, 3); sig = nan(E, 3); vif = nan(E, 3); verdict = strings(1, 3);
for i = 1:3
    rows = info.rows(:, i);
    X = zeros(nnz(rows), E);
    for k = 1:E, X(:, k) = H{k}(rows, i); end
    rmsE(:, i) = sqrt(mean(X.^2, 1)).';
    live = rmsE(:, i) > 0;                          % an effect the preset switched off has no column
    r = info.residual.obs(rows, i);
    D = [ones(nnz(rows), 1), X(:, live)];
    design = nan(numel(arc.t), size(D, 2)); design(rows, :) = D;
    rep = timeSeriesPreparation.observability(localOneAxis(arc.t, arc.obs(:, i)), design, MinWeightFraction = eps);
    v = rep.vif(2:end, 1);
    vif(live, i) = v;
    s = sqrt(mean(D.^2, 1)); s(s == 0) = 1; sl = sqrt(mean(r.^2)); if sl == 0, sl = 1; end
    R = lsqvce.fit(lsqvce.TaskDefinition.fromMatrices(D ./ s, r / sl), lsqvce.Options(Verbose = false));
    x = R.x(:) * sl ./ s(:);
    u = sl^2 ./ (s(:) * s(:).');
    C = R.sol.Cxx .* u;
    relCorr(live, i) = x(2:end) / cal.scale(i, i);
    sig(live, i) = sqrt(diag(C(2:end, 2:end))) / abs(cal.scale(i, i));
    if any(~(v <= vifMax)), verdict(i) = "unresolved"; else, verdict(i) = "resolved"; end
end
total = sqrt(sum(rmsE.^2, 1));
att = struct('effects', [effects.name], 'rms', rmsE, 'share', rmsE ./ total, ...
    'relativeCorrection', relCorr, 'sigma', sig, 'vif', vif, 'verdict', verdict, ...
    'note', "per arc: residual = sum_k c_k H e_k + const; relativeCorrection = c_k / S_ii, formal sigma under white noise; unresolved where an effect column's VIF exceeds the gate");
end

function a = localOneAxis(t, y)
%LOCALONEAXIS One axis as a one-column arc, for observability.
names = {'y'};
aux = struct("obsNames", {names}, "variableNames", {names}, "variableFieldNames", {names}, ...
    "variableUnits", struct('y', 'm/s2'), "fileName", "ATTRIBUTION", "product", "ATTRIBUTION");
a = timeSeriesPreparation.Arc(t, y, aux);
end

function arc = localArc(t, X, names, product)
%LOCALARC A reference arc with the observation's column names, as timeSeriesPreparation.Arc builds one.
u = struct();
for k = 1:numel(names), u.(names{k}) = 'm/s2'; end
aux = struct("obsNames", {names}, "variableNames", {names}, "variableFieldNames", {names}, ...
    "variableUnits", u, "fileName", product, "product", product);
arc = timeSeriesPreparation.Arc(t, X, aux);
end

function args = localMerge(base, override)
%LOCALMERGE Name-value pairs: base, each pair replaced by override's pair of the same name (case-
% insensitive), override's other pairs appended. The more specific pairs (override) win.
names = string(base(1:2:end));
args = base;
for k = 1:2:numel(override)
    j = find(strcmpi(names, string(override{k})), 1);
    if isempty(j)
        args = [args, override(k:k + 1)]; %#ok<AGROW>
    else
        args{2 * j} = override{k + 1};
    end
end
end

function q = localCeilDiv(a, b)
%LOCALCEILDIV ceil(a / b) of int64 epochs, exact.
q = idivide(a, b, 'ceil');
end

function q = localFloorDiv(a, b)
%LOCALFLOORDIV floor(a / b) of int64 epochs, exact.
q = idivide(a, b, 'floor');
end

function data = dataArguments(data)
%DATAARGUMENTS The data of calibrate, by name (R-163): what NonGravForces.internal.optionsEntry
%   returned as dataPairs; a name not given is [].
arguments
    data.Orbit = []
    data.Attitude = []
    data.Config = []
    data.QualFlags = []
    data.Thrusters = []
end
end
