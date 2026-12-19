function [T, info] = thermalState(macro, src, varargin)
%THERMALSTATE Per-panel surface temperatures from the radiation source list: steady state or transient lumped wall.
%
%   [T, info] = NonGravForces.geom.thermalState(macro, src)                          % steady state
%   [T, info] = NonGravForces.geom.thermalState(macro, src, 'Model', "transient", 'Epoch', ep, 'T0_K', T0)
%   [T, info] = NonGravForces.geom.thermalState(macro, src, 'InternalPower_W', 250, 'InternalShare', s)
%
%   Absorbed flux per panel and epoch from the body-frame source list of
%   env.radiationSources (Wöske 2019 eq. 5.15):
%       q_abs,k = sum_m  alpha_k(band_m) * c * P_m * max(0, n_k . dir_m) * o_km
%   with alpha the visible absorptivity for "vis" sources and the infrared
%   emissivity for "ir" sources (Kirchhoff), o_km the unobstructed fraction of
%   plate k toward source m from geom.selfShadow ('Exposed', one value PER
%   SOURCE), plus an internal power share q_int,k = InternalPower_W * InternalShare_k / A_k.
%   The occlusion is applied source by source, as the radiation force applies it:
%   until 2026-09-15 one fraction per panel was applied to the flux of every
%   source, and the Sun's fraction zeroed the Earth heating of every panel facing
%   away from the Sun (HANDOVER LP-C, finding F2).
%
%   steadyState  (Wöske eq. 5.17) eps_k sigma T_k^4 = q_abs,k + q_int,k, so
%                T_k = ((q_abs + q_int) / (eps sigma))^(1/4); a panel with no
%                absorbed power is at 0 K (there is no background term:
%                the 2.7 K sky is 1e-5 of the fluxes in play).
%   transient    (Wöske eq. 5.18) C_k dT_k/dt = q_abs,k + q_int,k - eps_k sigma T_k^4
%                with the per-area heat capacity C_k of the macro model
%                (geom.graceFO carries Wöske Table 6.1 stacks), integrated
%                across the epochs from 'T0_K' by classical RK4 with substeps
%                chosen from the linearised time constant (dt <= tau/10); the
%                absorbed flux is interpolated LINEARLY in time between
%                consecutive epochs and evaluated at every RK4 stage time
%                (until 2026-12-04 it was held at the earlier epoch's value,
%                a zero-order hold that delayed the walls by dt/2).
%
%   This unit defaults to steadyState; the standard and precise presets' Models
%   ask for "transient" since 2026-10-31 (Options Thermal.Model; Model.accel takes
%   'T0_K', Model.series carries the walls across its chunks), and the fast
%   preset computes no temperatures at all (Thermal.Model "none").
%
% INPUT ARGUMENTS
%   Name     Size  Type                          Units  Description
%   ----     ----  ----                          -----  -----------
%   macro    1x1   NonGravForces.geom.MacroModel  -      Optics (optVis(1,:), optIR(1,:)), areas, heat capacities
%   src      1x1   struct                         -      env.radiationSources output: .dir 3xMxK, .P MxK, .band 1xM
%
% NAME-VALUE ARGUMENTS
%   Name             Size  Type    Units  Description
%   ----             ----  ----    -----  -----------
%   Model            1x1   string  -      "steadyState" (default) | "transient"
%   Exposed          NxKxM double  -      Unobstructed fraction of every plate toward every
%                                         source, from geom.selfShadow (default: none = 1);
%                                         N x K when the list has one source
%   InternalPower_W  1x1   double  W      Total internal dissipation radiated through the
%                                         panels (default 0)
%   InternalShare    1xN   double  -      Share of the internal power per panel (>= 0, sums to 1);
%                                         REQUIRED when InternalPower_W > 0 (rule R5), ignored
%                                         otherwise; macro.internalShare is NOT read here
%   Epoch            1x1   struct  -      referenceSystem epoch struct, K entries (transient), any
%                                         scale; UTC and GLONASS are converted to TAI first, so an
%                                         interval holding a leap second lasts the seconds it lasts
%   T0_K             1xN   double  K      Initial temperatures (transient)
%
% OUTPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   T        NxK   double  K      Surface temperature per panel and epoch
%   info     1x1   struct  -      .model, .absorbed_W_m2 (NxK q_abs), .internal_W_m2 (NxK),
%                                 .emitted_W_m2 (NxK eps sigma T^4), .heatCapacity_J_m2K (1xN),
%                                 .substeps (1x(K-1), transient), .timeConstant_s (NxK,
%                                 transient, linearised C/(4 eps sigma T^3)), .provenance
%
% ACCURACY
%   Steady state is exact for its own assumption (no conduction between or
%   through walls, no thermal inertia); Wöske (2019) shows the transient
%   models change the TRP acceleration at the 1e-10 m/s^2 level across
%   eclipses. Transient: RK4 with dt <= tau/10 has a relative step error
%   below 1e-5 per interval (tested against the linearised exponential
%   relaxation to 1e-3 for a 1 K excursion and against the steady state for
%   t >> tau). The forcing between epochs is linear in time: against ode45
%   (RelTol 1e-12) with the continuous flux 0.6 + 0.4 sin(2 pi t / 5640 s) of
%   the solar constant on the front plate, sampled every 10 s, the walls
%   differ by 3.1e-4 K (the zero-order hold used until then: 0.142 K,
%   a 5.0 s lag); the error is second order in the epoch spacing (measured in
%   tests/tNgfGeometry.m thermalStateForcingPrecision). An eclipse edge
%   falling between two epochs is smeared over that interval, not shifted.
%   The heat capacities are educated guesses (graceFO help), which
%   is the dominant uncertainty, not the integration. Against ACT1B (21 days of
%   2020-01, C and D, run 41140282748) the transient walls lower the z residual
%   rms from 3.25 to 2.28 nm/s^2 relative to steadyState; a fit of the capacities
%   did not determine them (geom.graceFO help).
%
% ERRORS
%   NonGravForces:thermalState:inputMacro      not a MacroModel; transient with a NaN, infinite or non-positive heat capacity
%   NonGravForces:thermalState:inputSources    src lacks dir/P/band, its sizes disagree, or a band is not "vis" | "ir"
%   NonGravForces:thermalState:inputRange      a source pressure src.P < 0
%   NonGravForces:thermalState:inputShape      Exposed not NxKxM in [0,1]; transient with T0_K not N finite values
%                                              >= 0, or Epoch not an epoch struct of K strictly increasing entries
%   referenceSystem:*                          propagated unwrapped (the UTC/GLONASS -> TAI conversion)
%   NonGravForces:thermalState:inputInternal   InternalPower_W > 0 without a share summing to 1
%   NonGravForces:thermalState:numericNaN      NaN/Inf in the sources or the result
%
% REFERENCES
%   Wöske F. (2019) PhD thesis, Univ. Bremen, sect. 5.1.4 eqs 5.14-5.18, Table 6.1.
%   Rievers B., Lämmerzahl C. (2011) Ann. Phys. 523:439 (thermal recoil modelling).
%
% EXAMPLE
%   root = fileparts(which('setup_NonGravForces')); d = fullfile(root, 'data', 'samples');
%   eop = referenceSystem.readEop(fullfile(root, 'data', 'eop', 'finals2000A_2019-09_2020-03.all'));
%   [ep, r] = NonGravForces.io.readGNV1B(fullfile(d, 'GNV1B_2020-01-01_C_04.txt'), 'Eop', eop);   % 600 s, GCRS
%   [~, q] = NonGravForces.io.readSCA1B(fullfile(d, 'SCA1B_2020-01-01_C_04.txt'));               % BODY->GCRS
%   mm = NonGravForces.geom.graceFO("C"); src = NonGravForces.env.radiationSources(ep, r, q, NonGravForces.optionSet("model", "Preset", "standard"));
%   T = NonGravForces.geom.thermalState(mm, src);            % 8x600 K, 114-342 K; 0 K where a panel absorbs nothing (zenith, Sun hidden)
%
% See also NonGravForces.env.radiationSources, NonGravForces.geom.selfShadow, NonGravForces.kernel.thermalRecoil.
%
% KEYWORDS thermal temperature steady state transient TRP
% Created 2026-09-07 by Claude Fable 5.1 (Anthropic); UTC epochs through TAI 2026-12-05 by Claude Opus 5.5 (Anthropic); 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
% Exposed is data (per plate, epoch and source; hashing it into the stamp failed on a 30 h arc) 2026-12-19 by Claude Opus 5.5 (Anthropic).
arguments
    macro
    src (1,1) struct
end
arguments (Repeating)
    varargin
end
[options, dataPairs] = NonGravForces.internal.optionsEntry("thermalState", ["Epoch" "Exposed"], varargin);
data = dataArguments(dataPairs{:});
unit = "thermalState";
if ~isa(macro, 'NonGravForces.geom.MacroModel')
    NonGravForces.fail(unit, "inputMacro", "macro must be a NonGravForces.geom.MacroModel -> geom.graceFO, geom.grace or geom.boxWing");
end
localCheckSources(src, unit);
nPlates = macro.n; M = size(src.dir, 2); K = size(src.dir, 3);
c = referenceSystem.iersConstants().speedOfLight;
sigma = NonGravForces.const().sigmaSB;
isVis = reshape(string(src.band) == "vis", M, 1);
alphaVis = macro.optVis(1, :)'; epsIR = macro.optIR(1, :)';                  % Nx1
% cosines n_k . dir_m for every k, m, epoch: NxMxK
cosI = max(0, reshape(pagemtimes(macro.N', src.dir), nPlates, M, K));
E = reshape(c * src.P, 1, M, K);                                           % irradiance W/m^2, 1xMxK
absorptivity = alphaVis .* isVis' + epsIR .* (~isVis');                    % NxM
w = absorptivity .* cosI .* E;                                             % NxMxK
if ~isempty(data.Exposed)
    X = data.Exposed;
    if ~isequal(size(X, 1:3), [nPlates K M]) || any(~isfinite(X(:))) || any(X(:) < 0 | X(:) > 1)
        NonGravForces.fail(unit, "inputShape", "Exposed must be %dx%dx%d (plates x epochs x sources) in [0,1] -> geom.selfShadow for every source direction", nPlates, K, M);
    end
    w = w .* permute(X, [1 3 2]);                                          % per source, before the sum
end
qAbs = reshape(sum(w, 2), nPlates, K);                                     % NxK
if options.InternalPower_W > 0
    s = options.InternalShare;
    if ~(numel(s) == nPlates && all(s >= 0) && abs(sum(s) - 1) < 1e-9)
        NonGravForces.fail(unit, "inputInternal", "InternalPower_W > 0 needs InternalShare (1x%d, sums to 1) -> e.g. 0.9 on the radiator and the rest spread (Wöske 2019)", nPlates);
    end
    qInt = repmat(options.InternalPower_W * s(:) ./ macro.A(:), 1, K);
else
    qInt = zeros(nPlates, K);
end
q = qAbs + qInt;
info.model = options.Model;
info.absorbed_W_m2 = qAbs;
info.internal_W_m2 = qInt;
info.heatCapacity_J_m2K = macro.heatCapacity_J_m2K;
switch options.Model
    case "steadyState"
        T = (q ./ (epsIR * sigma)).^(1/4);
    case "transient"
        Cw = macro.heatCapacity_J_m2K(:);
        if any(~isfinite(Cw)) || any(Cw <= 0)
            NonGravForces.fail(unit, "inputMacro", "transient needs a positive heatCapacity_J_m2K on every panel -> geom.graceFO and geom.grace carry Wöske's; boxWing takes 'HeatCapacity_J_m2K'");
        end
        [T, info.substeps] = localTransient(q, Cw, epsIR, sigma, data.Epoch, options.T0_K, unit);
        info.timeConstant_s = Cw ./ (4 * epsIR * sigma .* max(T, 1).^3);
end
if any(~isfinite(T(:)))
    NonGravForces.fail(unit, "numericNaN", "a temperature is NaN/Inf -> check the optics (eps > 0) and the sources");
end
info.emitted_W_m2 = epsIR * sigma .* T.^4;
info.provenance = NonGravForces.provenance("geom.thermalState", 'Options', struct('model', options.Model, 'internalPower_W', options.InternalPower_W));
end

function localCheckSources(src, unit)
% The source list of env.radiationSources: .dir 3xMxK, .P MxK (>= 0), .band 1xM of "vis" | "ir", all finite.
if ~all(isfield(src, ["dir","P","band"])) || ndims(src.dir) > 3 || size(src.dir, 1) ~= 3 || ~isequal(size(src.P), [size(src.dir, 2), size(src.dir, 3)]) || numel(src.band) ~= size(src.dir, 2)
    NonGravForces.fail(unit, "inputSources", "src must be env.radiationSources output (.dir 3xMxK, .P MxK, .band 1xM) -> build it there");
end
if ~all(string(src.band) == "vis" | string(src.band) == "ir")
    NonGravForces.fail(unit, "inputSources", "src.band must hold ""vis"" or ""ir"" per source (case-sensitive) -> got %s", strjoin(unique(string(src.band(~(string(src.band) == "vis" | string(src.band) == "ir")))), ", "));
end
if any(~isfinite(src.dir(:))) || any(~isfinite(src.P(:)))
    NonGravForces.fail(unit, "numericNaN", "src contains NaN/Inf -> screen the source list");
end
if any(src.P(:) < 0)
    NonGravForces.fail(unit, "inputRange", "src.P must be >= 0 (a radiation pressure) -> check the source list; min %.3g Pa", min(src.P(:)));
end
end

function [T, substeps] = localTransient(q, Cw, epsIR, sigma, ep, T0, unit)
% C dT/dt = q(t) - eps sigma T^4 per panel (rows), across the K epochs (columns) of q, from T0, by RK4 with
% substeps from the linearised time constant (dt <= tau/10) and the flux linear in time between epochs.
[nPlates, K] = size(q);
if ~(isstruct(ep) && all(isfield(ep, ["day","sec","scale"])) && numel(ep.day) == K)
    NonGravForces.fail(unit, "inputShape", "transient needs 'Epoch' with %d entries matching the source list -> the epochs of radiationSources", K);
end
T0 = T0(:);
if numel(T0) ~= nPlates || any(~isfinite(T0)) || any(T0 < 0)
    NonGravForces.fail(unit, "inputShape", "transient needs 'T0_K' (1x%d, finite, >= 0) -> e.g. the steady state of the first epoch", nPlates);
end
% Seconds of day on a scale with leap seconds (UTC, GLONASS) do not difference to elapsed time: across
% 2016-12-31T23:59:60 two UTC labels one second apart in time collide or read one second short. Such an
% epoch is taken to TAI, which has no leap seconds, before the differences (until 2026-12-05 the labels
% were differenced as they came). Every other scale is uniform and used as given.
if any(string(ep.scale) == ["UTC" "GLONASS"])
    ep = referenceSystem.convertTimeScale(ep, "TAI");
end
t = double(ep.day(:)') * 86400 + double(ep.sec(:)');
if any(diff(t) <= 0)
    NonGravForces.fail(unit, "inputShape", "Epoch must be strictly increasing for the transient integration -> sort the epochs");
end
T = zeros(nPlates, K); T(:, 1) = T0;
substeps = zeros(1, max(K - 1, 0));
for j = 1:K-1                                       % interval j: epochs j -> j + 1
    dt = t(j + 1) - t(j);
    % The flux is LINEAR in time between the two epochs and read at every RK4 stage time. Until
    % 2026-12-04 q(:, j) was held over the interval (zero-order hold), which delayed the response
    % by dt/2: 5 s at the presets' 10 s cadence (numerics review N-007). In difference form, so a
    % constant flux is read back bitwise (frac * 0 = 0).
    qj = q(:, j); dq = q(:, j + 1) - qj;
    Tj = T(:, j);
    % linearised time constant tau = C / (4 eps sigma T^3) at the larger of the current and the
    % steady temperature of the larger flux of the interval
    Tref = max(Tj, (max(max(qj, qj + dq), 0) ./ (epsIR * sigma)).^(1/4));
    tau = Cw ./ (4 * epsIR * sigma .* max(Tref, 1).^3);
    n = max(1, ceil(dt / (min(tau) / 10)));
    substeps(j) = n;
    h = dt / n;
    f = @(Tv, frac) ((qj + frac * dq) - epsIR * sigma .* Tv.^4) ./ Cw;
    for i = 1:n
        a0 = (i - 1) / n; aH = (i - 0.5) / n; a1 = i / n;     % stage times as fractions of dt
        k1 = f(Tj, a0); k2 = f(Tj + h/2 * k1, aH); k3 = f(Tj + h/2 * k2, aH); k4 = f(Tj + h * k3, a1);
        Tj = Tj + h / 6 * (k1 + 2*k2 + 2*k3 + k4);
    end
    T(:, j + 1) = max(0, Tj);
end
end

function data = dataArguments(data)
% The data this function takes by name: what is no option (options standard, section 2).
arguments
    data.Epoch = []
    data.Exposed double = []     % per plate, epoch and source: data, never stamped (5.0.0)
end
end
