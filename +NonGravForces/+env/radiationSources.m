function [src, info] = radiationSources(epoch, r, q_body2gcrs, opts, varargin)
%RADIATIONSOURCES Source list {dir, P, band} in the body frame: Sun (with shadow) plus Earth albedo and longwave tiles.
%
%   [src, info] = NonGravForces.env.radiationSources(epoch, r, q, opts)
%   [src, info] = NonGravForces.env.radiationSources(epoch, r, q, opts, 'Ephemeris', eph)
%   [src, info] = NonGravForces.env.radiationSources(epoch, r, q, opts, 'Ceres', cer, 'RotationItrsToGcrs', R)
%
%   The one place where solar and Earth radiation become SOURCES (principle
%   P3): the kernel later computes the force on each panel from every source
%   without knowing which effect it is. For K epochs the list has a FIXED
%   number of sources M = 1 + 2 * tiles: the Sun, one albedo (visible band)
%   source per tile and one longwave (infrared band) source per tile;
%   invisible or unlit tiles carry pressure 0, so everything is a plain
%   3xMxK / MxK array.
%
%   SUN. Position from referenceSystem.geocentricBodyState ("sofa" analytic
%   for option Sun.Source "rs.analytic"; "mice" with a furnished ephemeris
%   for "rs.de440", which must be passed as 'Ephemeris'). Pressure
%   P = tsi/c (au/|r_sun - r|)^2 nu with nu from eclipseFactor (Options
%   Srp.Eclipse; the lunar factor when Srp.LunarEclipse is true; 'SpinAxis'
%   is passed on to it).
%
%   EARTH (option Erp.Backend). knocke: earthRadiance's cap tiles (Erp.Grid =
%   [rings sectors] around the sub-satellite point; the zonal latitude from the
%   Earth's pole when 'RotationItrsToGcrs' is given); for
%   tile j with normal n_j, area A_j, at distance rho from the satellite with
%   outgoing cosine mu = n_j . rho_hat (visible when mu > 0) and solar cosine
%   mu_s = n_j . s_hat (lit when mu_s > 0):
%       P_albedo = a_j S mu_s mu A_j / (pi rho^2 c),   P_ir = e_j (S/4) mu A_j / (pi rho^2 c)
%   with S = tsi (au/|r_sun|)^2. ceres: the same cap geometry on the product's
%   reference sphere (earthRadiance "ceres"), with the measured monthly albedo a_j
%   and the measured longwave exitance L_j in place of e_j S/4:
%       P_albedo = a_j S mu_s mu A_j / (pi rho^2 c),   P_ir = L_j mu A_j / (pi rho^2 c).
%   ceresClimatology: the same as ceres, with the GROOPS monthly climatology
%   (earthRadiance "ceresClimatology", 'Climatology') supplying a_j and L_j.
%   pointSource: the far-field Lambert sphere,
%   P_albedo = (2/3) a0 S (R/|r|)^2 psi(theta) / c with the Lambert phase law
%   psi = (sin theta + (pi - theta) cos theta)/pi, theta the Sun-Earth-satellite
%   angle, and P_ir = e0 (S/4) (R/|r|)^2 / c; both directed at the Earth's
%   centre. none: no Earth sources.
%
%   DIRECTIONS point FROM THE SATELLITE TO THE SOURCE, in the body frame:
%   dir_body = R(q)' dir_gcrs with R from referenceSystem.rotationFromQuaternion
%   of the BODY->GCRS quaternion (io.readSCA1B's output).
%
% INPUT ARGUMENTS
%   Name          Size  Type                    Units  Description
%   ----          ----  ----                    -----  -----------
%   epoch         1x1   struct                  -      referenceSystem epoch struct, K entries
%   r             3xK   double                  m      Satellite position, GCRS
%   q_body2gcrs   4xK   double                  -      Unit quaternions BODY->GCRS, scalar first
%   opts          1x1   struct  -      options of the target "model" (NonGravForces.optionSet): Srp.*, Erp.*,
%                                        Sun.Source are read; completed and checked here when not stamped yet
%
% NAME-VALUE ARGUMENTS
%   Name                Size     Type    Units  Description
%   ----                ----     ----    -----  -----------
%   Ephemeris           1x1      struct  -      referenceSystem.readEphemeris result; required
%                                               for Sun.Source "rs.de440". Default [].
%   Sun                 3xK      double  m      Caller-supplied Earth -> Sun vector (GCRS) that
%                                               REPLACES the ephemeris (info.sunSource "caller"):
%                                               for tests and external ephemerides. Default [].
%   Moon                3xK      double  m      Caller-supplied Earth -> Moon vector, used with
%                                               'Sun' when Srp.LunarEclipse is true. Default [].
%   SpinAxis            3xK|3x1  double  -      The Earth's spin axis in the GCRS, passed on to
%                                               eclipseFactor (read by Srp.Eclipse solaarsCF only):
%                                               R(:, 3, k) of referenceSystem.rotationItrsToGcrs.
%                                               Default [] = eclipseFactor's GCRS z (41 m in rE).
%   (EclipticNormal, not used since 1.1.0, was removed in 2.0.0.)
%   Ceres               1x1      struct  -      io.importCERES result; Erp.Backend ceres only.
%                                               Default [].
%   Climatology         1x1      struct  -      .albedo and .longwave io.importGroopsGrid results;
%                                               Erp.Backend ceresClimatology only. Default [].
%   RotationItrsToGcrs  3x3xK    double  -      ITRS->GCRS rotation; required by Erp.Backend ceres
%                                               and ceresClimatology; for knocke it puts the zonal
%                                               latitude on the Earth's pole (Model passes it;
%                                               without it the latitude is measured from GCRS z,
%                                               0.109 deg off, see earthRadiance's ACCURACY);
%                                               refused by pointSource and none. Default [].
%
% OUTPUT ARGUMENTS
%   Name     Size    Type    Units  Description
%   ----     ----    ----    -----  -----------
%   src      1x1     struct  -      .dir (3xMxK, body, unit, satellite -> source),
%                                   .P (MxK, Pa), .band (1xM string "vis"|"ir"),
%                                   .nu (1xK Sun shadow factor), .M, .K,
%                                   .frame "body", .meta (see info).
%   info     1x1     struct  -      .sunSource (Options value or "caller"), .sunDistance_m
%                                   (1xK, satellite -> Sun), .sunUnit_gcrs (3xK unit vector
%                                   EARTH -> Sun, the direction the tiles' insolation uses;
%                                   src.dir(:, 1, :) is the satellite -> Sun direction),
%                                   .eclipseModel, .eclipse (eclipseFactor's info),
%                                   .lunarEclipse,
%                                   .erpBackend, .grid, .tiles (earthRadiance
%                                   struct or []), .tsi_W_m2, .earthRadius_m,
%                                   .speedOfLight_m_s, .provenance.
%
% ACCURACY
%   Solar irradiance uses the satellite-Sun distance for the Sun source and the
%   Earth-Sun distance for the tiles: the two distances differ by up to 4.6e-5
%   relative at 490 km, the irradiances by up to 9.2e-5 (inverse square), below
%   the 1e-3 uncertainty of tsi itself. The tile sum converges to the continuous cap
%   integral as the grid is refined (measured against
%   tests/oracles/pyxcheck/knocke_check.py: see tests/tNgfEnv.m for the numbers per
%   grid: about 1e-3 at [12 24], the standard tier, and 3e-4 at [24 48], the precise tier). The
%   point source is a far-field model: at 490 km it differs from the tile sum
%   by the finite-distance geometry (measured and recorded per run).
%   geocentricBodyState's analytic Sun is accurate to 8e3 m RMS (1e-7 of the
%   distance): irrelevant here.
%
% ERRORS
%   NonGravForces:radiationSources:inputShape      epoch not an epoch struct, r not 3xK, q not 4xK, or
%                                                  K differs from epoch; a caller 'Sun' not a finite
%                                                  3xK, or given without 'Moon' (Srp.LunarEclipse)
%   NonGravForces:radiationSources:numericNaN      NaN/Inf in r or q
%   NonGravForces:radiationSources:depKernel       Sun.Source rs.de440 without 'Ephemeris'
%   NonGravForces:radiationSources:inputCeres      'Ceres' or 'Climatology' given with Erp.Backend none
%   NonGravForces:radiationSources:inputRotation   'RotationItrsToGcrs' given with Erp.Backend none
%   NonGravForces:earthRadiance:inputCeres         ceres inputs missing, or given to another backend
%   NonGravForces:options:*                        opts that are not stamped are completed and checked by
%                                                  NonGravForces.optionSet (:unknownName, :notAllowed, ...)
%   NonGravForces:earthRadiance:inputRotation      the rotation missing for ceres or ceresClimatology,
%                                                  malformed, or given with pointSource
%   NonGravForces:earthRadiance:inputClimatology   ceresClimatology inputs missing, or given to another backend
%   NonGravForces:eclipseFactor:*, NonGravForces:earthRadiance:*   from the callees
%   referenceSystem:*                              propagated unwrapped
%
% REFERENCES
%   Knocke, Ries, Tapley (1988) AIAA-88-4292; Montenbruck & Gill (2000) 3.4;
%   HANDOVER D.4 (source list), C.3 (approximations).
%
% EXAMPLE
%   ep = referenceSystem.mjdToEpoch(58849.5, "GPS"); r = [6.88e6; 0; 0]; q = [1; 0; 0; 0];
%   src = NonGravForces.env.radiationSources(ep, r, q, NonGravForces.optionSet("model", "Preset", "standard"));
%   size(src.dir), src.band(1), src.P(1)          % [3 577], "vis", 4.70e-6 Pa
%
% See also NonGravForces.env.eclipseFactor, NonGravForces.env.earthRadiance, NonGravForces.optionSet.
%
% KEYWORDS radiation sources SRP albedo longwave source list body frame CERES
% Created 2026-09-07 by Claude Fable 5.1 (Anthropic); ceres 2026-09-15 by Claude Opus 5 (Anthropic); 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments
    epoch (1,1) struct
    r double
    q_body2gcrs double
    opts (1,1) struct
end
arguments (Repeating)
    varargin
end
[options, dataPairs] = NonGravForces.internal.optionsEntry( ...
    "radiationSources", ...
    ["Ephemeris" "Sun" "Moon" "SpinAxis" "Ceres" "Climatology" "RotationItrsToGcrs"], varargin);
data = dataArguments(dataPairs{:});
for dataName = string(fieldnames(data))'
    options.(dataName) = data.(dataName);
end
unit = "radiationSources";
if ~isfield(opts, 'meta')
    opts = NonGravForces.optionSet("model", opts);    % not stamped yet: complete and check (a Model hands its stamped set)
end
if ~all(isfield(epoch, ["day","sec","scale"]))
    NonGravForces.fail(unit, "inputShape", "epoch must be a referenceSystem epoch struct -> build one with mjdToEpoch or daySecondToEpoch");
end
K = numel(epoch.day);
if ~(ismatrix(r) && isequal(size(r), [3 K]))
    NonGravForces.fail(unit, "inputShape", "r must be 3x%d for %d epochs, got %s -> one column per epoch", K, K, mat2str(size(r)));
end
if ~(ismatrix(q_body2gcrs) && isequal(size(q_body2gcrs), [4 K]))
    NonGravForces.fail(unit, "inputShape", "q_body2gcrs must be 4x%d, got %s -> io.readSCA1B or geom.AttitudeProvider output", K, mat2str(size(q_body2gcrs)));
end
if any(~isfinite(r(:))) || any(~isfinite(q_body2gcrs(:)))
    NonGravForces.fail(unit, "numericNaN", "r or q contains NaN/Inf -> screen the state first");
end
c = NonGravForces.const;
cLight = referenceSystem.iersConstants().speedOfLight;
% --- Sun (and Moon) positions
[rs, rm, sunSource] = localSunMoon(unit, epoch, opts, options, K);
% --- shadow and solar pressure
shadowArgs = {'Model', opts.Srp.Eclipse, 'Moon', rm};
if ~isempty(options.SpinAxis)
    shadowArgs = [shadowArgs, {'SpinAxis', options.SpinAxis}];
end
[nu, ecl] = NonGravForces.env.eclipseFactor(r, rs, shadowArgs{:});
d = rs - r; nd = vecnorm(d);
sunUnitSat = d ./ nd;                                              % 3xK, satellite -> Sun
Psun = opts.Srp.Tsi / cLight * (c.au ./ nd).^2 .* nu;               % 1xK
S_earth = opts.Srp.Tsi * (c.au ./ vecnorm(rs)).^2;                  % 1xK irradiance at the Earth
sHat = rs ./ vecnorm(rs);                                           % 3xK, Earth -> Sun
% --- Earth sources
R = ecl.radiusEarth_m;
[tiles, M, dirE, PE, bandE] = localEarthSources(epoch, r, opts, options, S_earth, sHat, R, cLight, K);
% --- to the body frame, assemble
Rq = referenceSystem.rotationFromQuaternion(q_body2gcrs);            % 3x3xK BODY->GCRS
dirG = cat(2, reshape(sunUnitSat, 3, 1, K), dirE);                   % 3x(1+M)xK in the GCRS
src.dir = pagemtimes(Rq, 'transpose', dirG, 'none');
src.P = [Psun; PE];
src.band = ["vis", bandE];
src.nu = nu;
src.M = 1 + M;
src.K = K;
src.frame = "body";
info.sunSource = sunSource;
info.sunDistance_m = nd;
info.sunUnit_gcrs = sHat;
info.eclipseModel = opts.Srp.Eclipse;
info.eclipse = ecl;
info.lunarEclipse = opts.Srp.LunarEclipse;
info.erpBackend = opts.Erp.Backend;
info.grid = opts.Erp.Grid;
info.tiles = tiles;
info.tsi_W_m2 = opts.Srp.Tsi;
info.earthRadius_m = R;
info.speedOfLight_m_s = cLight;
info.provenance = NonGravForces.provenance("env.radiationSources", 'Options', opts);
src.meta = info;
end

function [rs, rm, sunSource] = localSunMoon(unit, epoch, opts, options, K)
%LOCALSUNMOON Earth -> Sun and Earth -> Moon vectors (3xK, GCRS; rm [] without Srp.LunarEclipse): the caller's, or the ephemeris'.
sunSource = opts.Sun.Source;
if ~isempty(options.Sun)
    if ~(ismatrix(options.Sun) && isequal(size(options.Sun), [3 K])) || any(~isfinite(options.Sun(:)))
        NonGravForces.fail(unit, "inputShape", "Sun must be a finite 3x%d array -> one Earth->Sun vector per epoch", K);
    end
    rs = options.Sun;
    if opts.Srp.LunarEclipse
        if ~(ismatrix(options.Moon) && isequal(size(options.Moon), [3 K]))
            NonGravForces.fail(unit, "inputShape", "Srp.LunarEclipse with a caller Sun needs 'Moon' 3x%d as well -> pass both or neither", K);
        end
        rm = options.Moon;
    else
        rm = [];
    end
    sunSource = "caller";
    return
end
switch opts.Sun.Source
    case "rs.analytic"
        rs = referenceSystem.geocentricBodyState("sun", epoch);
        if opts.Srp.LunarEclipse, rm = referenceSystem.geocentricBodyState("moon", epoch); else, rm = []; end
    case "rs.de440"
        if ~(isstruct(options.Ephemeris) && ~isempty(options.Ephemeris))
            NonGravForces.fail(unit, "depKernel", "Sun.Source rs.de440 needs furnished kernels -> place the kernel in <pool>/SPICE (setup_NonGravForces prints where from), then pass 'Ephemeris', referenceSystem.readEphemeris(files)");
        end
        rs = referenceSystem.geocentricBodyState("sun", epoch, 'Ephemeris', options.Ephemeris);
        if opts.Srp.LunarEclipse, rm = referenceSystem.geocentricBodyState("moon", epoch, 'Ephemeris', options.Ephemeris); else, rm = []; end
end
end

function [tiles, M, dirE, PE, bandE] = localEarthSources(epoch, r, opts, options, S_earth, sHat, R, cLight, K)
%LOCALEARTHSOURCES Albedo (vis) and longwave (ir) sources of the Earth: directions 3xMxK GCRS, pressures MxK [Pa].
switch opts.Erp.Backend
    case "none"
        localNoCeres(options);
        tiles = []; M = 0;
        dirE = zeros(3, 0, K); PE = zeros(0, K); bandE = string.empty(1, 0);
    case "pointSource"
        tiles = NonGravForces.env.earthRadiance("pointSource", epoch, [], r, 'Ceres', options.Ceres, 'Climatology', options.Climatology, 'RotationItrsToGcrs', options.RotationItrsToGcrs);
        nr = vecnorm(r); rhat = r ./ nr;
        cosT = max(-1, min(1, sum(rhat .* sHat, 1)));
        theta = acos(cosT);
        psi = (sin(theta) + (pi - theta) .* cos(theta)) / pi;
        Ealb = (2/3) * tiles.albedo .* S_earth .* (R ./ nr).^2 .* psi;
        Eir  = tiles.emissivity .* (S_earth / 4) .* (R ./ nr).^2;
        M = 2;
        dirE = repmat(reshape(-rhat, 3, 1, K), 1, 2, 1);
        PE = [Ealb; Eir] / cLight;
        bandE = ["vis", "ir"];
    otherwise                                          % knocke, ceres and ceresClimatology: tiles on a cap
        tiles = NonGravForces.env.earthRadiance(opts.Erp.Backend, epoch, opts.Erp.Grid, r, 'Ceres', options.Ceres, 'Climatology', options.Climatology, 'RotationItrsToGcrs', options.RotationItrsToGcrs);
        Mt = tiles.M;
        p = tiles.radius_m * tiles.n;                               % 3xMtxK tile centres (ceres: the 20 km reference sphere)
        rho = reshape(r, 3, 1, K) - p;                              % 3xMtxK tile -> satellite
        dist2 = sum(rho.^2, 1);                                     % 1xMtxK
        dist = sqrt(dist2);
        rhoHat = rho ./ dist;
        mu = max(0, sum(tiles.n .* rhoHat, 1));                     % 1xMtxK outgoing cosine
        muS = max(0, reshape(sum(tiles.n .* reshape(sHat, 3, 1, K), 1), Mt, K));   % MtxK solar cosine
        g = reshape(mu, Mt, K) .* tiles.area_m2 ./ reshape(pi * dist2, Mt, K);    % MtxK
        Ealb = tiles.albedo .* S_earth .* muS .* g;
        if isempty(tiles.exitanceLw_W_m2)
            Eir = tiles.emissivity .* (S_earth / 4) .* g;           % knocke: emissivity of the mean insolation
        else
            Eir = tiles.exitanceLw_W_m2 .* g;                       % ceres: the measured exitance
        end
        M = 2 * Mt;
        dirE = cat(2, -rhoHat, -rhoHat);                            % satellite -> tile, twice (vis, ir)
        PE = [Ealb; Eir] / cLight;
        bandE = [repmat("vis", 1, Mt), repmat("ir", 1, Mt)];
end
end

function localNoCeres(options)
%LOCALNOCERES With no Earth sources nothing reads the CERES inputs or the rotation, so passing them is a contradiction.
if ~isempty(options.RotationItrsToGcrs)
    NonGravForces.fail("radiationSources", "inputRotation", "'RotationItrsToGcrs' is read by the knocke, ceres and ceresClimatology erp backends -> remove it, or choose one of them");
end
if ~isempty(options.Ceres) || ~isempty(options.Climatology)
    NonGravForces.fail("radiationSources", "inputCeres", "'Ceres' and 'Climatology' belong to the gridded erp backends -> remove them, or choose ceres or ceresClimatology");
end
end

function data = dataArguments(data)
% The data this function takes by name: what is no option (options standard, section 2).
arguments
    data.Ephemeris = []
    data.Sun = []
    data.Moon = []
    data.SpinAxis = []
    data.Ceres = []
    data.Climatology = []
    data.RotationItrsToGcrs = []
end
end
