function [T, info] = densityInversion(model, epoch, r, v, varargin)
%DENSITYINVERSION Thermosphere density from calibrated non-gravitational accelerations.
%
%   T = NonGravForces.app.densityInversion(model, epoch, r, v, q, aMeasured)
%   [T, info] = NonGravForces.app.densityInversion(___, 'Frame', "body", 'Chunk', 200)
%
%   WITH A FIXED ACCOMMODATION THE INVERSION IS A DIVISION, NOT A SEARCH. The gas
%   force is then exactly linear in the number densities (every species term
%   carries rho_j as a factor), so one evaluation of the model at its own density
%   gives the whole sensitivity:
%
%       a_drag(rho) = (rho / rho_model) a_drag(rho_model)
%       s           = <a_measured - a_radiation - a_thermal, u> / <a_drag(rho_model), u>
%       rho         = s rho_model
%
%   with u the UNIT VECTOR ALONG THE MODELLED DRAG. Projecting is not a way of
%   discarding information; it is the recognition that only one direction of the
%   measurement carries density at all. The component perpendicular to u is
%   returned as T.residualPerp_m_s2 and is the honest quality indicator: it is what
%   the density cannot explain, and it grows when the attitude, the radiation
%   model or the calibration is wrong.
%
%   The same holds for Drag.Gsi "constantCd". A COMPUTED accommodation
%   (Drag.Accommodation pilinski2010, pilinski2011, walker2014, sesam) depends on
%   the densities itself, a(s rho) ~= a(rho), so the force is NOT linear in them and
%   the one division is biased (0.2-1.4 % at s = 0.5..2, measured on the 2020-01-01
%   GRACE-C fixture). There the division is ITERATED (Doornbos 2011, ch. 4): the
%   model is re-evaluated with its densities multiplied by the factor found so far
%   (Model.accel 'DensityFactor'), rho_{j+1} = s_j rho_j, until every usable epoch
%   with a positive scale has |s_j - 1| <= 1e-12 (at most 'MaxEvaluations', default 50;
%   otherwise numericConvergence). The update contracts by the accommodation's density
%   sensitivity (~1e-2 per step), so it converges in about six evaluations. An epoch
%   with a non-positive scale is not iterated -- a negative density has no
%   accommodation -- and keeps the one-step division.
%
%   WHAT THIS DOES NOT DO. It does not calibrate: `aMeasured` must already be
%   bias- and scale-corrected (app.calibrate, or sensor.Electrostatic inverted by
%   the caller), because a bias is indistinguishable from a density offset over a
%   short arc and pretending otherwise would launder one into the other. It does
%   not separate drag from radiation: it SUBTRACTS the modelled radiation and
%   thermal recoil, so an error in those goes straight into rho, which is why the
%   perpendicular residual is reported beside every value.
%
%   THE SCALE MAY COME OUT NEGATIVE, and it is returned rather than clipped. A
%   negative scale means the measurement points against the modelled drag, which
%   happens in deep solar minimum when the drag falls below the radiation
%   modelling error, and it is a statement about the data. Clipping at zero would
%   turn a visible failure into a plausible-looking density floor.
%
%   A TRANSIENT THERMAL MODEL (Thermal.Model "transient", the standard preset's
%   thermal model) carries its wall temperatures from chunk to chunk: the last
%   epoch's temperatures of one chunk are passed as 'T0_K' to Model.accel for
%   the next, as Model.series does, so the subtracted thermal recoil is not
%   re-started from the steady state at every chunk. Every later chunk is
%   evaluated from ONE EPOCH EARLY - the previous chunk's last epoch, at its
%   temperatures - and that epoch is dropped, so the interval across the
%   boundary is integrated exactly as in one call.
%
% INPUT ARGUMENTS
%   Name        Size    Type    Units   Description
%   ----        ----    ----    -----   -----------
%   model       1x1     Model   -       A configured NonGravForces.Model
%   epoch       1x1     struct  -       referenceSystem epoch struct with K entries
%   r           3xK     double  m       Position, GCRS
%   v           3xK     double  m/s     Velocity, GCRS
%   q           4xK     double  -       BODY->GCRS unit quaternions, scalar first, or [] for the
%                                       model's provider
%   aMeasured   3xK     double  m/s^2   Calibrated non-gravitational acceleration, in 'Frame'.
%                                       q and aMeasured are positional: pass [] for q
%
% NAME-VALUE ARGUMENTS
%   Name      Size  Type    Units  Description
%   ----      ----  ----    -----  -----------
%   Frame     1x1   string  -      "body" (default) or "gcrs"; aMeasured is read in it
%   Chunk     1x1   double  -      Epochs per evaluation, >= 1; default the model's
%                                  option Series.Chunk; rounded to an integer. Changes
%                                  the result by rounding only, transient walls included
%                                  (see ACCURACY)
%   MinDrag   1x1   double  m/s^2  At or below this modelled drag magnitude the epoch is marked
%                                  unusable instead of dividing by it; default 1e-12
%   MaxEvaluations 1x1 double -    Model evaluations per chunk the iteration of a computed
%                                  accommodation may take, >= 1; default 50 (about six are needed)
%
% OUTPUT ARGUMENTS
%   Name   Size    Type       Units    Description
%   ----   ----    ----       -----    -----------
%   T      Kx7     timetable  -        .Time the row times: an unzoned datetime in the time
%                                      scale of epoch (GPS for GNV1B epochs), not UTC;
%                                      .rho_kg_m3 inverted density, .rho_model_kg_m3 the
%                                      model's density (the backend's times the Model's own
%                                      'DensityScale', if any), .scale their ratio,
%                                      .dragProjected_m_s2 the measurement along u and
%                                      .dragModel_m_s2 the model along u at rho_model (their
%                                      ratio is .scale for a fixed accommodation; a computed one
%                                      iterates from it, see above), .residualPerp_m_s2 the norm
%                                      of what is left across u at the inverted density,
%                                      .usable logical (false where the modelled drag is below
%                                      MinDrag, where rho_model is zero, or where the epoch was
%                                      not finite). rho and scale are NaN wherever usable is false
%   info   1x1     struct     -        .K .chunks .chunkSize .frame .usable (count)
%                                      .minDrag .iterations (the most model evaluations any
%                                      chunk took; 1 without iteration) .provenance
%
% ACCURACY
%   Exact by construction where the model is the truth: feeding a model's own
%   acceleration back in returns its own density, and the round trip is the
%   reference test (planted scales recovered to ~1e-15 with a fixed accommodation;
%   to the iteration's 1e-12 with a computed one, tests/tNgfApp.m). Against real data the accuracy is that of everything
%   subtracted first - the radiation model, the macro model, the attitude and the
%   calibration - and no bound here can speak for those. For Thermal.Model
%   "transient" 'Chunk' changes the subtracted thermal recoil only by the
%   rounding of the overlap epoch evaluated twice.
%
% ERRORS
%   NonGravForces:densityInversion:inputModel   model is not a NonGravForces.Model
%   NonGravForces:densityInversion:inputShape   r, v, q or aMeasured do not match the epoch count
%   NonGravForces:densityInversion:inputRange   Chunk < 1, or MinDrag < 0, or MaxEvaluations < 1, or not finite
%   NonGravForces:densityInversion:numericNaN   aMeasured contains NaN or Inf
%   NonGravForces:densityInversion:numericConvergence  a computed accommodation's iteration did
%                                               not reach |s - 1| <= 1e-12 in MaxEvaluations evaluations
%   NonGravForces:Model:*                       propagated from the evaluation
%
% REFERENCES
%   Doornbos E. (2011) Thermospheric density and wind determination from
%   satellite dynamics, PhD, TU Delft, ch. 4 (the iterative form, used here for a
%   computed accommodation; the direct division follows from the exact linearity
%   in rho with a fixed one);
%   Bruinsma S. et al. (2004) J. Geophys. Res. 109:A02307; Sutton E. (2008)
%   Effects of solar disturbances on the thermosphere densities, PhD, U Colorado.
%   HANDOVER.md Part G LP-7 (WP-32).
%
% EXAMPLE
%   % The committed 2020-01-01 GRACE-C excerpt in the fast preset; the "measurement" is the model's own
%   % acceleration with its drag scaled by 1.3, so the inverted density is 1.3 times the model's.
%   f = @(varargin) fullfile(fileparts(which('setup_NonGravForces')), 'data', varargin{:});
%   eop = referenceSystem.readEop(f('eop', 'finals2000A_2019-09_2020-03.all'));
%   [ep, r, v] = NonGravForces.io.readGNV1B(f('samples', 'GNV1B_2020-01-01_C_04.txt'), 'Eop', eop);
%   [eq, q] = NonGravForces.io.readSCA1B(f('samples', 'SCA1B_2020-01-01_C_04.txt'));
%   M = NonGravForces.Model(NonGravForces.geom.graceFO("C"), NonGravForces.optionSet("model", "Preset", "fast"), ...
%       'Attitude', NonGravForces.geom.AttitudeProvider(eq, q), 'Eop', eop, ...
%       'Exponential', struct('rho0_kg_m3', 3e-12, 'h0_m', 450e3, 'H_m', 60e3));
%   [~, ai] = M.accel(ep, r, v, []);
%   aCalibrated = ai.radiation + ai.thermal + 1.3 * ai.drag;
%   [T, info] = NonGravForces.app.densityInversion(M, ep, r, v, [], aCalibrated);
%   plot(T.Time(T.usable), T.rho_kg_m3(T.usable))
%
% See also NonGravForces.Model, NonGravForces.app.forceBudget, NonGravForces.env.density, NonGravForces.app.calibrate.
%
% KEYWORDS density inversion thermosphere drag accelerometer Doornbos
% Created 2026-09-09 by Claude Opus 5 (Anthropic); 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments
    model
    epoch (1,1) struct
    r double
    v double
end
arguments (Repeating)
    varargin
end
[options, ~, leading] = NonGravForces.internal.optionsEntry( ...
    "densityInversion", string.empty, varargin, 2);
[q, aMeasured] = leadingArguments(leading{:});
[K, chunk] = localCheckInputs(model, epoch, r, v, q, aMeasured, options);
% A computed accommodation depends on the densities, so the force is not linear in them: iterate.
iterate = model.options.Drag.Gsi ~= "constantCd" && model.options.Drag.Accommodation ~= "fixed";
maxEval = floor(options.MaxEvaluations); nEvalMax = 1;

first = 1:chunk:K;
last = min(first + chunk - 1, K);
nC = numel(first);
rhoModel = zeros(1, K); dragProj = zeros(1, K); dragMod = zeros(1, K);
perp = zeros(1, K); usable = false(1, K);
scaleIt = zeros(1, K); iterated = false(1, K);
T0 = [];                                                 % a transient model's walls carry over from chunk to chunk
for c = 1:nC
    [idxE, idx, lead] = chunkSpan(first, last, c, ~isempty(T0));   % one epoch early after the first, then dropped
    ep = referenceSystem.daySecondToEpoch([epoch.day(idxE) epoch.sec(idxE)], epoch.scale);
    qc = []; if ~isempty(q), qc = q(:, idxE); end
    T0c = T0;
    [~, ai] = model.accel(ep, r(:, idxE), v(:, idxE), qc, 'Frame', options.Frame, 'T0_K', T0c);
    if model.options.Thermal.Model == "transient", T0 = ai.temperature_K(:, end); end
    if lead
        for f = ["drag" "radiation" "thermal" "rho"], ai.(f) = ai.(f)(:, 2:end); end
    end
    % What the measurement must explain once everything that is not gas is removed.
    residual = aMeasured(:, idx) - ai.radiation - ai.thermal;
    dm = ai.drag;
    nrm = vecnorm(dm);
    ok = nrm > options.MinDrag & isfinite(ai.rho) & ai.rho > 0;
    u = dm ./ max(nrm, realmin);                 % the direction the density lives on
    dragProj(idx) = sum(residual .* u, 1);
    dragMod(idx) = nrm;
    perp(idx) = vecnorm(residual - u .* sum(residual .* u, 1));
    rhoModel(idx) = ai.rho;
    usable(idx) = ok;
    if iterate
        call = @(densityFactor) model.accel(ep, r(:, idxE), v(:, idxE), qc, 'Frame', options.Frame, 'T0_K', T0c, ...
            'DensityFactor', [ones(1, lead), densityFactor]);
        [scaleC, act, perpC, nEval] = localIterateAccommodation(call, residual, dragProj(idx), nrm, perp(idx), ok, lead, maxEval, ...
            model.options.Drag.Accommodation, first(c), last(c));
        perp(idx(act)) = perpC(act);
        scaleIt(idx(act)) = scaleC(act);
        iterated(idx(act)) = true;
        nEvalMax = max(nEvalMax, nEval);
    end
end
scale = dragProj ./ max(dragMod, realmin);       % nrm cancels: <res,u>/|dm| = <res,dm>/|dm|^2
if iterate && any(iterated)
    scale(iterated) = scaleIt(iterated);
end
rho = scale .* rhoModel;
scale(~usable) = NaN; rho(~usable) = NaN;

t = referenceSystem.epochTo(epoch, "datetime");
T = timetable(t(:), rho(:), rhoModel(:), scale(:), dragProj(:), dragMod(:), perp(:), usable(:), ...
    'VariableNames', {'rho_kg_m3', 'rho_model_kg_m3', 'scale', 'dragProjected_m_s2', ...
                      'dragModel_m_s2', 'residualPerp_m_s2', 'usable'});
T.Properties.VariableUnits = ["kg/m^3", "kg/m^3", "", "m/s^2", "m/s^2", "m/s^2", ""];
T.Properties.Description = sprintf('NonGravForces.app.densityInversion, %s frame, %d epochs in %d chunk(s), %d usable', ...
    options.Frame, K, nC, nnz(usable));
info = struct('K', K, 'chunks', nC, 'chunkSize', chunk, 'frame', options.Frame, ...
    'usable', nnz(usable), 'minDrag', options.MinDrag, 'iterations', nEvalMax, ...
    'provenance', NonGravForces.provenance("app.densityInversion", 'Options', ...
        struct('Frame', options.Frame, 'Chunk', chunk, 'MinDrag', options.MinDrag, 'MaxEvaluations', maxEval)));
end

function [K, chunk] = localCheckInputs(model, epoch, r, v, q, aMeasured, options)
%LOCALCHECKINPUTS The epoch count and the integer chunk, after every input check.
unit = "densityInversion";
if ~isa(model, 'NonGravForces.Model')
    NonGravForces.fail(unit, "inputModel", "model must be a NonGravForces.Model -> build one with NonGravForces.Model(macro, options, ...)");
end
K = numel(epoch.sec);
if ~isequal(size(r), [3 K]) || ~isequal(size(v), [3 K])
    NonGravForces.fail(unit, "inputShape", "r and v must be 3x%d for this epoch -> got %s and %s", K, mat2str(size(r)), mat2str(size(v)));
end
if ~isempty(q) && ~isequal(size(q), [4 K])
    NonGravForces.fail(unit, "inputShape", "q must be 4x%d or [] -> got %s", K, mat2str(size(q)));
end
if ~isequal(size(aMeasured), [3 K])
    NonGravForces.fail(unit, "inputShape", "aMeasured must be 3x%d, one calibrated acceleration per epoch -> got %s", K, mat2str(size(aMeasured)));
end
if any(~isfinite(aMeasured(:)))
    NonGravForces.fail(unit, "numericNaN", "aMeasured contains NaN/Inf -> screen or gap-fill the calibrated series before inverting it");
end
if ~isfinite(options.MinDrag) || options.MinDrag < 0
    NonGravForces.fail(unit, "inputRange", "'MinDrag' must be finite and non-negative -> it is the modelled drag below which an epoch is refused rather than divided by");
end
if ~isfinite(options.MaxEvaluations) || options.MaxEvaluations < 1
    NonGravForces.fail(unit, "inputRange", "'MaxEvaluations' must be finite and >= 1 -> got %g", options.MaxEvaluations);
end
if isempty(options.Chunk)
    chunk = model.options.Series.Chunk;
else
    chunk = options.Chunk;
end
if ~isscalar(chunk) || ~isfinite(chunk) || chunk < 1
    NonGravForces.fail(unit, "inputRange", "'Chunk' must be a finite scalar >= 1 -> got %s", mat2str(chunk));
end
chunk = max(1, round(chunk));
end

function [scale, act, perp, nEval] = localIterateAccommodation(call, residual, dragProj, nrm, perp, ok, lead, maxEval, accommodation, e1, e2)
%LOCALITERATEACCOMMODATION rho_{j+1} = s_j rho_j (Doornbos 2011, ch. 4) for one chunk.
% The model re-evaluated (call(densityFactor), Model.accel with 'DensityFactor') at the density found so far,
% its radiation and thermal recoil unchanged (neither reads the density), until s_j = 1. Returns the scale
% (densityFactor .* s) and the perpendicular residual perp (updated on the iterated epochs act), and the
% evaluations taken.
tol = 1e-12;
s = dragProj ./ max(nrm, realmin);
act = ok & s > 0;                        % a negative density has no accommodation: one step only
densityFactor = ones(1, numel(s));
nEval = 1;
while any(abs(s(act) - 1) > tol)
    if nEval >= maxEval
        NonGravForces.fail("densityInversion", "numericConvergence", "the iteration for the computed accommodation %s left |s - 1| = %.3g after %d model evaluations (epochs %d..%d) -> check the measurement against the model, or use Drag.Accommodation fixed", ...
            accommodation, max(abs(s(act) - 1)), nEval, e1, e2);
    end
    densityFactor(act) = densityFactor(act) .* s(act);
    [~, aj] = call(densityFactor);
    nEval = nEval + 1;
    dj = aj.drag(:, 1 + lead:end);
    nj = vecnorm(dj);
    uj = dj ./ max(nj, realmin);
    pj = sum(residual .* uj, 1);
    s(act) = pj(act) ./ max(nj(act), realmin);
    perpJ = vecnorm(residual - uj .* pj);
    perp(act) = perpJ(act);
end
scale = densityFactor .* s;
end

function [q, aMeasured] = leadingArguments(q, aMeasured)
% The optional positional arguments, as the arguments block declared them.
arguments
    q double = []
    aMeasured double = []
end
end
