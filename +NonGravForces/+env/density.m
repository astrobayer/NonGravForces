function [rho, species, T, info] = density(model, epoch, lla, sw, options)
%DENSITY Thermosphere density and composition: exponential, NRLMSISE-00, NRLMSIS 2.1 or DTM2020 (compiled).
%
%   [rho, species, T, info] = NonGravForces.env.density("msis21", epoch, lla, sw)
%   [rho, species, T, info] = NonGravForces.env.density("msis00", epoch, lla, sw)
%   [rho, species, T, info] = NonGravForces.env.density("dtm2020", epoch, lla, sw)
%   [rho, species, T, info] = NonGravForces.env.density("msis00", epoch, lla, [], 'Drivers', d)
%   rho = NonGravForces.env.density("exponential", epoch, lla, [], 'Exponential', p)
%
%   K-vectorised evaluation of the neutral atmosphere at geodetic positions.
%   The position is GEODETIC ON WGS-84 (latitude, longitude, height), which
%   the caller obtains from referenceSystem.cartesianToGeodetic with
%   'Ellipsoid', "WGS84" passed explicitly (its default is GRS80): a spherical
%   Earth is 21.4 km wrong at the poles and a factor 1.40 in density.
%
%   BACKENDS
%     msis00       NRLMSISE-00 (Picone et al. 2002) through the MEX of the
%                  Brodowski C fetched by setup (NonGravForces.buildMex). Drivers from
%                  a celestrak-family spaceWeather struct queried at the
%                  epochs: previous-day observed F10.7, 81-day centred mean,
%                  the 7-element ap history (switch 9 = -1); or from
%                  'Drivers'. gtd7d by default: the total mass density
%                  includes anomalous oxygen, as the model authors recommend
%                  for drag above ~500 km; 'AnomalousOxygen', false gives gtd7.
%     msis21       NRLMSIS 2.1 (NRL 2022; formulation Emmert et al. 2021) through the MEX of NRL's
%                  unmodified Fortran, compiled in double precision
%                  (NonGravForces.buildMex; the user places the package in <pool>/ModelSources).
%                  The same drivers as msis00, with the same meaning (MSISCALC's
%                  header: previous-day F10.7, 81-day centred mean, ap history read
%                  when 7xK). The model forms local time from UT and longitude
%                  itself, so 'LocalSolarTime_h' is refused. The day of year is the
%                  integer day, as the legacy interface NRL tests the model with.
%                  The mass density includes anomalous oxygen unless
%                  'AnomalousOxygen' is false, which is passed to the model as its
%                  own mass-density flag, not subtracted here. Where NRLMSIS marks a
%                  species as not modelled (its value 9.999e-38, e.g. O, H and N in
%                  the fully mixed lower atmosphere of NRL's test cases at 0.2 km),
%                  that species is returned as 0.
%                  NRLMSIS 2.1 is NRLMSIS 2.0 plus nitric oxide: its temperature and
%                  every species this toolbox reads are those of 2.0.
%     exponential  rho = rho0 exp(-(h - h0)/H) with the caller's rho0, h0, H
%                  ('Exponential'); sizing only, no composition, no drivers.
%     dtm2020      DTM2020 operational (Bruinsma & Boniface 2021; CNES), driven by F10.7 and Kp,
%                  through the MEX of CNES's unmodified subroutines as SWAMI's MCM repository
%                  ships them, compiled in double precision (NonGravForces.buildMex;
%                  placed in <pool>/ModelSources by the user). Fitted to the TU Delft CHAMP, GOCE and
%                  Swarm-A densities, which were derived with high-fidelity satellite models:
%                  on average 20-25 % below DTM2013 (SWAMI's documentation). Drivers from a
%                  celestrak-family spaceWeather struct: previous-day observed F10.7, the
%                  81-day mean ENDING at the day (not centred), the Kp of the 3-h interval
%                  three hours back and the mean Kp of the eight intervals ending with the
%                  current one (spaceWeather's query fields f107, f107Last81, kpDelayed3h,
%                  kpMean24h); or from 'Drivers' with the same four names. Local time is
%                  sec/3600 + lon/15 as for msis00, wrapped to [0, 24) h, and 'LocalSolarTime_h'
%                  overrides it (CNES's benchmark sets 3.1415 rad). Composition He O N2 O2 H N; Ar and anomalous O
%                  are 0, because the model has neither. Refused below 150 km, where the MCM
%                  copy of the subroutine blends towards the Met Office's whole-atmosphere
%                  model and is no longer DTM2020 as published.
%                  CNES LICENCE: academic, non-commercial use only; no modification, no
%                  redistribution (THIRD-PARTY-NOTICES.md).
%   JB2008 is not provided.
%
%   NaN POLICY: a NaN anywhere in lla or in the drivers raises numericNaN,
%   because a NaN density silently zeroes the drag.
%
% INPUT ARGUMENTS
%   Name     Size  Type    Units      Description
%   ----     ----  ----    -----      -----------
%   model    1x1   string  -          "exponential" | "msis00" | "msis21" | "dtm2020"
%   epoch    1x1   struct  -          referenceSystem epoch struct, K entries, any scale
%   lla      3xK   double  rad,rad,m  Geodetic latitude, longitude, height (WGS-84)
%   sw       1x1   struct  -          NonGravForces.io.spaceWeather result of the
%                                     celestrak family, or [] with 'Drivers' or
%                                     for "exponential".
%
% NAME-VALUE ARGUMENTS
%   Name              Size  Type     Units    Description
%   ----              ----  ----     -----    -----------
%   Drivers           1x1   struct   -        msis00, msis21: .f107 (1xK, previous-day
%                                             observed F10.7 [sfu]), .f107a (1xK, 81-day
%                                             centred mean [sfu]), .ap (1xK daily Ap, or 7xK
%                                             NRLMSISE ap history, spaceWeather's apHistory).
%                                             dtm2020: .f107 (previous day [sfu]),
%                                             .f107Last81 (81-day mean ending at the day [sfu]),
%                                             .kpDelayed3h (Kp of the 3-h interval 3 h back),
%                                             .kpMean24h (mean Kp of the last 24 h); the names
%                                             of spaceWeather's query. Each field 1xK or scalar.
%                                             Overrides sw.
%                                             dtm2020 aliases (deprecated since 1.1.0, removed
%                                             in 2.0.0): .f107bar, .kp3, .kp24.
%   AnomalousOxygen   1x1   logical  -        true (default): the mass density includes
%                                             anomalous oxygen (msis00: gtd7d; msis21: the
%                                             model's default); false: it does not (gtd7).
%   Exponential       1x1   struct   -        .rho0_kg_m3, .h0_m, .H_m; required
%                                             for "exponential", ignored otherwise.
%   LocalSolarTime_h  1xK|1x1 double h        msis00 and dtm2020. Override of the local solar time
%                                             handed to the model (a scalar serves every epoch).
%                                             Default [] = sec/3600 + lon/15 [h], the consistent
%                                             choice the reference recommends. The published test
%                                             cases set an inconsistent 16 h and are reproduced
%                                             only with this override.
%
% OUTPUT ARGUMENTS
%   Name     Size  Type    Units    Description
%   ----     ----  ----    -----    -----------
%   rho      1xK   double  kg/m^3   Total mass density.
%   species  8xK   double  1/m^3    Number densities He O N2 O2 Ar H N
%                                   O_anomalous (const.speciesName order); NaN
%                                   for "exponential".
%   T        2xK   double  K        [exospheric temperature; temperature at h];
%                                   NaN for "exponential".
%   info     1x1   struct  -        .backend, .drivers (struct actually used:
%                                   f107 f107a ap for the msis backends, f107
%                                   f107Last81 kpDelayed3h kpMean24h for dtm2020
%                                   (plus f107bar kp3 kp24, the same values under
%                                   the deprecated names), and .source
%                                   "spaceWeather" | "caller" | "none"),
%                                   .anomalousOxygen (false for exponential and
%                                   dtm2020), .msisInput (struct doy sec alt_km
%                                   lat_deg lon_deg, 1xK each, and lst_h for msis00;
%                                   both msis backends), .dtmInput (doy alt_km
%                                   lst_h lat_rad lon_rad; dtm2020), .exponential
%                                   (the parameters; exponential), .provenance.
%
% ACCURACY
%   msis00 is bit-identical to the reference C for the same inputs (same
%   object code); the SI conversion (x1e6 for number densities, x1e3 for the
%   mass density) is one multiplication. The published 17-case table is
%   reproduced to its printed 7 digits every run (tests/tNgfEnv.m). Local
%   solar time is sec/3600 + lon/15 as the reference documents; the equation
%   of time (< 17 min) is neglected, as the reference recommends. It is handed
%   over unwrapped (-12 to 36 h), as the compiled right-hand side does: the C
%   accepts any real value and uses it only through sin/cos(0.2618 lst), and
%   0.2618 h^-1 is not exactly pi/12, so lst and lst - 24 differ by 1.5e-5 rad in
%   those phases: up to 1.3e-5 relative in rho and 2 mK in the exospheric
%   temperature at 490 km (measured over a UT x longitude grid; a quarter of the
%   epochs lie outside [0, 24) h). The model itself is uncertain by 10-30 %.
%   msis21 returns the model's SI outputs unconverted. NRL's 200 reference cases
%   (msis2.1_test_ref_dp.txt, printed to 4 significant digits) are reproduced
%   within half a unit of the last printed digit every run. The model error of
%   the climatology itself is not measured here; the gas-surface interaction and
%   the drivers' daily and 3-hourly resolution bound what either MSIS can give.
%   dtm2020 converts the model's g/cm^3 to kg/m^3 (x1e3) and its partial mass densities to
%   number densities with this toolbox's molar masses (const.speciesMass), so that the drag
%   kernel's n_j m_j returns DTM2020's partial densities exactly. CNES's four benchmark
%   cases (Mod_DTM2020F107Kp_Benchmark.f90, printed to 5-6 digits) are reproduced every
%   run. The drivers are stepwise in time where CNES's documentation interpolates them
%   (F10.7 to the decimal date, ap linearly between 3-h values, converted back to Kp); the
%   1-sigma model uncertainty CNES gives is not returned.
%
% ERRORS
%   NonGravForces:density:inputShape        epoch not an epoch struct (.day .sec .scale);
%                                           lla not 3xK or K differs from epoch
%   NonGravForces:density:inputDrivers      no sw and no Drivers; sw not of the
%                                           celestrak family; Drivers or
%                                           LocalSolarTime_h malformed; a dtm2020 driver
%                                           given under both its name and its deprecated alias
%   NonGravForces:density:inputExponential  "exponential" without a complete
%                                           Exponential struct
%   NonGravForces:density:numericNaN        NaN in lla or in the drivers, or a non-finite
%                                           density, species density or temperature from a
%                                           model backend (a NaN density would silently zero
%                                           the drag)
%   NonGravForces:density:depMissing        the backend's MEX is not built (e.g. its model source not placed in <pool>/ModelSources)
%   NonGravForces:density:inputOption       LocalSolarTime_h given to msis21, which forms local time itself
%   NonGravForces:density:inputRange        |latitude| > pi/2 (degrees passed as radians);
%                                           msis00 or msis21 below 0 km, dtm2020 below
%                                           150 km; a driver outside its physical range
%                                           (f107, f107a, f107Last81 <= 0; ap, Kp < 0)
%   NonGravForces:dtm2020Gateway:*          path, coefficient file and screening errors of the gateway, unwrapped
%   NonGravForces:msis21Gateway:*           path, parameter file and screening errors of the gateway, unwrapped
%   NonGravForces:spaceWeather:*            from sw.query, unwrapped
%   referenceSystem:*                       propagated unwrapped
%   WARNINGS
%   NonGravForces:density:deprecatedName    a dtm2020 driver passed as f107bar, kp3 or kp24
%
% REFERENCES
%   Picone, Hedin, Drob, Aikin (2002) JGR 107(A12) 1468, NRLMSISE-00.
%   Brodowski, NRLMSISE-00 C release 20041227, DOCUMENTATION §5 (inputs) and §7 (table).
%   Emmert J.T. et al. (2021) NRLMSIS 2.0, Earth Space Sci. 8, e2020EA001321;
%   NRL, nrlmsis2.1 package (2022-04-04): readme.txt and the header of msis_calc.F90.
%   Bruinsma S., Boniface C. (2021) The operational and research DTM-2020 thermosphere models,
%   J. Space Weather Space Clim. 11, 47; SWAMI MCM repository, docs/dtm2020.rst and the header
%   of DTM3 (dtm2020_F107_Kp-subr_MCM.f90).
%
% EXAMPLE
%   ep = referenceSystem.mjdToEpoch(58849.5, "UTC");
%   lla = [deg2rad(60); deg2rad(-70); 400e3];
%   d = struct('f107', 150, 'f107a', 150, 'ap', 4);
%   rho = NonGravForces.env.density("msis00", ep, lla, [], 'Drivers', d, 'AnomalousOxygen', false)
%
% See also NonGravForces.io.spaceWeather, NonGravForces.buildMex, referenceSystem.cartesianToGeodetic.
%
% KEYWORDS density thermosphere NRLMSISE-00 NRLMSIS DTM2020 exponential drag
% Created 2026-09-07 by Claude Fable 5.1 (Anthropic); msis21 2026-09-15 by Claude Opus 5 (Anthropic); dtm2020 2026-10-27 by Claude (Anthropic).
arguments
    model (1,1) string {mustBeMember(model, ["exponential","msis00","msis21","dtm2020"])}
    epoch (1,1) struct
    lla double
    sw = []
    options.Drivers = []
    options.AnomalousOxygen (1,1) logical = true
    options.Exponential = []
    options.LocalSolarTime_h = []
end
unit = "density";
if ~all(isfield(epoch, ["day","sec","scale"]))
    NonGravForces.fail(unit, "inputShape", "epoch must be a referenceSystem epoch struct (.day .sec .scale) -> build one with daySecondToEpoch or mjdToEpoch");
end
K = numel(epoch.day);
if ~(ismatrix(lla) && size(lla, 1) == 3 && size(lla, 2) == K && isreal(lla))
    NonGravForces.fail(unit, "inputShape", "lla must be 3x%d [lat; lon; h] for %d epochs, got %s -> transpose or match the epoch count", K, K, mat2str(size(lla)));
end
if any(~isfinite(lla(:)))
    NonGravForces.fail(unit, "numericNaN", "lla contains NaN/Inf at column %d -> screen the positions first; a NaN density would silently zero the drag", find(any(~isfinite(lla), 1), 1));
end
if any(abs(lla(1, :)) > pi / 2)
    % degrees passed as radians would otherwise be accepted: latitude 60 gives msis00 +43 %
    NonGravForces.fail(unit, "inputRange", "latitude %.4g rad at column %d is outside [-pi/2, pi/2] -> lla is in radians (deg2rad)", ...
        lla(1, find(abs(lla(1, :)) > pi / 2, 1)), find(abs(lla(1, :)) > pi / 2, 1));
end
if any(model == ["msis00" "msis21"]) && any(lla(3, :) < 0)
    % the published test cases start at 0 km; below the ellipsoid the model extrapolates
    NonGravForces.fail(unit, "inputRange", "%s below 0 km (%.3f km at column %d) is outside the model -> check the height (metres above the ellipsoid)", ...
        model, min(lla(3, :)) / 1e3, find(lla(3, :) < 0, 1));
end
info.backend = model;
switch model
    case "exponential"
        p = options.Exponential;
        if ~(isstruct(p) && all(isfield(p, ["rho0_kg_m3","h0_m","H_m"]))) || ~all(isfinite([p.rho0_kg_m3 p.h0_m p.H_m])) || p.rho0_kg_m3 <= 0 || p.H_m <= 0
            NonGravForces.fail(unit, "inputExponential", "model exponential needs 'Exponential', struct('rho0_kg_m3', r, 'h0_m', h0, 'H_m', H) with positive rho0 and H -> pass the scale height model explicitly (sizing only)");
        end
        rho = p.rho0_kg_m3 * exp(-(lla(3, :) - p.h0_m) / p.H_m);
        species = nan(8, K); T = nan(2, K);
        info.drivers = struct('source', "none");
        info.anomalousOxygen = false;
        info.exponential = p;
    case "msis00"
        [rho, species, T, info] = localMsis00(unit, epoch, lla, sw, options, K, info);
    case "msis21"
        [rho, species, T, info] = localMsis21(unit, epoch, lla, sw, options, K, info);
    case "dtm2020"
        [rho, species, T, info] = localDtm2020(unit, epoch, lla, sw, options, K, info);
end
if model ~= "exponential" && (any(~isfinite(rho)) || any(~isfinite(species(:))) || any(~isfinite(T(:))))
    % the NaN policy: a non-finite density silently zeroes the drag, so a backend that returns one is refused
    NonGravForces.fail(unit, "numericNaN", "%s returned a non-finite density, species density or temperature at column %d -> check the drivers and the position", ...
        model, find(~isfinite(rho) | any(~isfinite(species), 1) | any(~isfinite(T), 1), 1));
end
info.provenance = NonGravForces.provenance("env.density", 'Options', struct('model', model, 'anomalousOxygen', options.AnomalousOxygen, 'lstOverride', ~isempty(options.LocalSolarTime_h)));
end

function [rho, species, T, info] = localMsis00(unit, epoch, lla, sw, options, K, info)
%LOCALMSIS00 NRLMSISE-00 through the MEX of the Brodowski C (gtd7d, or gtd7 without anomalous oxygen).
drv = localDrivers(unit, epoch, sw, options.Drivers, K);
localGatewayPath(unit, "msisGateway", "NRLMSISE-00", "nrlmsise00");
[utc, in.doy] = localUtcDayOfYear(epoch);
in.sec     = double(utc.sec(:))';
in.alt_km  = lla(3, :) / 1000;
in.lat_deg = rad2deg(lla(1, :));
in.lon_deg = rad2deg(lla(2, :));
in.lst_h   = localSolarTime(unit, options.LocalSolarTime_h, in.sec, in.lon_deg, K);   % not wrapped: see ACCURACY
[d, t] = msisGateway(in.doy, in.sec, in.alt_km, in.lat_deg, in.lon_deg, in.lst_h, drv.f107a, drv.f107, drv.ap, double(options.AnomalousOxygen));
rho = d(6, :) * 1e3;                                   % g/cm^3 -> kg/m^3
species = d([1 2 3 4 5 7 8 9], :) * 1e6;               % cm^-3 -> m^-3, He O N2 O2 Ar H N O_anom
T = t;
info.drivers = drv;
info.anomalousOxygen = options.AnomalousOxygen;
info.msisInput = in;
end

function [rho, species, T, info] = localMsis21(unit, epoch, lla, sw, options, K, info)
%LOCALMSIS21 NRLMSIS 2.1 through the MEX of NRL's Fortran; the model forms local time itself.
if ~isempty(options.LocalSolarTime_h)
    NonGravForces.fail(unit, "inputOption", "msis21 forms the local solar time from UT and longitude itself -> remove 'LocalSolarTime_h' (it serves msis00's published test cases only)");
end
drv = localDrivers(unit, epoch, sw, options.Drivers, K);
here = localGatewayPath(unit, "msis21Gateway", "NRLMSIS 2.1", "nrlmsis21");
[utc, doy] = localUtcDayOfYear(epoch);
in = struct('doy', doy, 'sec', double(utc.sec(:))', 'alt_km', lla(3, :) / 1000, ...
            'lat_deg', rad2deg(lla(1, :)), 'lon_deg', rad2deg(lla(2, :)));
[d, t] = msis21Gateway([here filesep], double(options.AnomalousOxygen), in.doy, in.sec, in.alt_km, in.lat_deg, in.lon_deg, drv.f107a, drv.f107, drv.ap);
dmissing = 9.999e-38;                                  % msis_constants.F90: the model's marker for "not modelled here"
d(d == dmissing) = 0;
rho = d(1, :);                                         % kg/m^3, SI from the model
species = d([5 4 2 3 7 6 8 9], :);                     % MSIS 2.1 order rho N2 O2 O He H Ar N Oanom NO -> He O N2 O2 Ar H N Oanom
T = t;
info.drivers = drv;
info.anomalousOxygen = options.AnomalousOxygen;
info.msisInput = in;
end

function [rho, species, T, info] = localDtm2020(unit, epoch, lla, sw, options, K, info)
%LOCALDTM2020 DTM2020 operational through the MEX of CNES's subroutines; partial densities to number densities.
if any(lla(3, :) < 150e3)
    NonGravForces.fail(unit, "inputRange", "dtm2020 below 150 km (%.1f km at column %d) is the MCM blend towards another model, not DTM2020 -> use msis21 there", ...
        min(lla(3, :)) / 1e3, find(lla(3, :) < 150e3, 1));
end
drv = localDriversDtm(unit, epoch, sw, options.Drivers, K);
here = localGatewayPath(unit, "dtm2020Gateway", "DTM2020", "dtm2020");
[utc, doy] = localUtcDayOfYear(epoch);
lst = localSolarTime(unit, options.LocalSolarTime_h, double(utc.sec(:))', rad2deg(lla(2, :)), K);
in = struct('doy', doy, 'alt_km', lla(3, :) / 1000, 'lst_h', mod(lst, 24), 'lat_rad', lla(1, :), 'lon_rad', lla(2, :));
[d, t] = dtm2020Gateway(char(fullfile(here, 'DTM_2020_F107_Kp.dat')), in.doy, in.alt_km, in.lst_h * pi / 12, ...
    in.lat_rad, in.lon_rad, drv.f107, drv.f107Last81, drv.kpDelayed3h, drv.kpMean24h);
c = NonGravForces.const();
mass_kg = c.speciesMass * 1e3 * c.amu;                % kg per particle, He O N2 O2 Ar H N O_anom
rho = d(1, :) * 1e3;                                   % g/cm^3 -> kg/m^3
partial = d(2:7, :) * 1e3;                             % H He O N2 O2 N, kg/m^3
species = zeros(8, K);
species([6 1 2 3 4 7], :) = partial ./ mass_kg([6 1 2 3 4 7])';   % Ar and anomalous O are not modelled: 0
T = t;
info.drivers = drv;
info.anomalousOxygen = false;
info.dtmInput = in;
end

function [utc, doy] = localUtcDayOfYear(epoch)
%LOCALUTCDAYOFYEAR The epochs in UTC and their integer UTC day of year (1xK), as every compiled backend takes it.
utc = referenceSystem.convertTimeScale(epoch, "UTC");
dt = referenceSystem.epochTo(utc, "datetime");
doy = double(day(dt, 'dayofyear'))';
end

function lst = localSolarTime(unit, override, sec, lonDeg, K)
%LOCALSOLARTIME Local solar time [h], 1xK: sec/3600 + lon/15, or the caller's override (1xK or scalar).
if isempty(override)
    lst = sec / 3600 + lonDeg / 15;                    % the consistent choice the reference recommends
else
    lst = double(override(:)');
    if isscalar(lst), lst = repmat(lst, 1, K); end
    if numel(lst) ~= K || any(~isfinite(lst))
        NonGravForces.fail(unit, "inputDrivers", "LocalSolarTime_h must be 1x%d finite hours -> match the epoch count", K);
    end
end
end

function here = localGatewayPath(unit, gateway, label, folder)
%LOCALGATEWAYPATH The folder of the compiled gateways (env/private); depMissing when this gateway is not built.
here = fullfile(fileparts(mfilename('fullpath')), 'private');
gw = fullfile(here, gateway + "." + mexext);
if ~isfile(gw)
    NonGravForces.fail(unit, "depMissing", "the %s MEX %s is not built -> place its source in <pool>/ModelSources/%s as setupNonGravForces prints, and NonGravForces.buildMex once on this machine", label, gw, folder);
end
end

function drv = localDriversDtm(unit, epoch, sw, drivers, K)
%LOCALDRIVERSDTM DTM2020's four drivers from 'Drivers' or a celestrak-family spaceWeather struct.
%   The fields carry spaceWeather's query names; f107bar, kp3 and kp24 are deprecated aliases. The
%   returned struct holds both spellings (the old ones deprecated, same values) and .source.
names = ["f107" "f107Last81" "kpDelayed3h" "kpMean24h"];
if ~isempty(drivers)
    drivers = localDtmAliases(unit, drivers);
    if ~(isstruct(drivers) && all(isfield(drivers, names)))
        NonGravForces.fail(unit, "inputDrivers", "dtm2020 Drivers must have fields f107, f107Last81, kpDelayed3h, kpMean24h -> see the help");
    end
    for n = names
        v = double(drivers.(n)(:)');
        if isscalar(v), v = repmat(v, 1, K); end
        if numel(v) ~= K
            NonGravForces.fail(unit, "inputDrivers", "dtm2020 Drivers.%s must be 1x%d or scalar -> match the epoch count", n, K);
        end
        drv.(n) = v;
    end
    drv.source = "caller";
elseif isstruct(sw) && isfield(sw, 'format') && isfield(sw, 'query')
    if sw.format ~= "celestrak"
        NonGravForces.fail(unit, "inputDrivers", "spaceWeather family %s does not drive DTM2020 operational -> load the CelesTrak SW-All file (family celestrak)", sw.format);
    end
    q = sw.query(epoch);
    drv = struct('f107', q.f107, 'f107Last81', q.f107Last81, 'kpDelayed3h', q.kpDelayed3h, 'kpMean24h', q.kpMean24h, 'source', "spaceWeather");
else
    NonGravForces.fail(unit, "inputDrivers", "dtm2020 needs drivers -> pass a celestrak spaceWeather struct as sw, or 'Drivers', struct('f107', .., 'f107Last81', .., 'kpDelayed3h', .., 'kpMean24h', ..)");
end
if any(~isfinite([drv.f107 drv.f107Last81 drv.kpDelayed3h drv.kpMean24h]))
    NonGravForces.fail(unit, "numericNaN", "a DTM2020 driver is NaN/Inf -> spaceWeather never returns NaN; check the caller's Drivers");
end
if any([drv.f107 drv.f107Last81] <= 0) || any([drv.kpDelayed3h drv.kpMean24h] < 0)
    NonGravForces.fail(unit, "inputRange", "a DTM2020 driver is outside its physical range (f107, f107Last81 > 0 sfu; kpDelayed3h, kpMean24h >= 0) -> check the caller's Drivers");
end
drv.f107bar = drv.f107Last81;                          % the deprecated names, same values (removed in 2.0.0)
drv.kp3 = drv.kpDelayed3h;
drv.kp24 = drv.kpMean24h;
end

function drivers = localDtmAliases(unit, drivers)
%LOCALDTMALIASES Map the deprecated dtm2020 driver names onto spaceWeather's, warning once per call.
if ~isstruct(drivers)
    return
end
old = ["f107bar" "kp3" "kp24"];
new = ["f107Last81" "kpDelayed3h" "kpMean24h"];
used = isfield(drivers, old);
if ~any(used)
    return
end
both = used & isfield(drivers, new);
if any(both)
    NonGravForces.fail(unit, "inputDrivers", "dtm2020 Drivers holds both %s and its deprecated alias %s -> keep %s only", ...
        new(find(both, 1)), old(find(both, 1)), new(find(both, 1)));
end
warning("NonGravForces:" + unit + ":deprecatedName", "'%s' is deprecated since 1.1.0 and will be removed in 2.0.0 -> use '%s'", ...
    strjoin(old(used), "', '"), strjoin(new(used), "', '"));
for k = find(used)
    drivers.(new(k)) = drivers.(old(k));
    drivers = rmfield(drivers, old(k));
end
end

function drv = localDrivers(unit, epoch, sw, drivers, K)
%LOCALDRIVERS The NRLMSIS drivers f107, f107a (1xK) and ap (1xK or 7xK) from 'Drivers' or spaceWeather.
if ~isempty(drivers)
    [f107, f107a, ap] = localCallerDrivers(unit, drivers, K);
    src = "caller";
elseif isstruct(sw) && isfield(sw, 'format') && isfield(sw, 'query')
    if sw.format ~= "celestrak"
        NonGravForces.fail(unit, "inputDrivers", "spaceWeather family %s does not drive NRLMSIS -> load the CelesTrak SW-All file (family celestrak)", sw.format);
    end
    q = sw.query(epoch);
    f107 = q.f107; f107a = q.f107a; ap = q.apHistory;
    src = "spaceWeather";
else
    NonGravForces.fail(unit, "inputDrivers", "the msis backends need drivers -> pass a celestrak spaceWeather struct as sw, or 'Drivers', struct('f107', .., 'f107a', .., 'ap', ..)");
end
if any(~isfinite([f107(:); f107a(:); ap(:)]))
    NonGravForces.fail(unit, "numericNaN", "a driver is NaN/Inf -> spaceWeather never returns NaN; check the caller's Drivers");
end
if any([f107(:); f107a(:)] <= 0) || any(ap(:) < 0)
    % a negative flux gives msis00 NaN and msis21 Inf without an error of their own
    NonGravForces.fail(unit, "inputRange", "a driver is outside its physical range (f107, f107a > 0 sfu; ap >= 0) -> check the caller's Drivers");
end
drv = struct('f107', f107, 'f107a', f107a, 'ap', ap, 'source', src);
end

function [f107, f107a, ap] = localCallerDrivers(unit, drivers, K)
%LOCALCALLERDRIVERS The caller's NRLMSIS drivers expanded to the epoch count: scalars repeated, a 7-vector one history.
if ~(isstruct(drivers) && all(isfield(drivers, ["f107","f107a","ap"])))
    NonGravForces.fail(unit, "inputDrivers", "Drivers must have fields f107, f107a, ap -> see the help");
end
f107 = double(drivers.f107(:)'); f107a = double(drivers.f107a(:)'); ap = double(drivers.ap);
if isscalar(f107), f107 = repmat(f107, 1, K); end
if isscalar(f107a), f107a = repmat(f107a, 1, K); end
if isscalar(ap), ap = repmat(ap, 1, K); end
if isvector(ap) && numel(ap) == 7 && K == 1, ap = ap(:); end
if isrow(ap) && numel(ap) == K && size(ap, 1) == 1, ap = reshape(ap, 1, K); end
if ~(numel(f107) == K && numel(f107a) == K && size(ap, 2) == K && any(size(ap, 1) == [1 7]))
    NonGravForces.fail(unit, "inputDrivers", "Drivers must be 1x%d (f107, f107a) and 1x%d or 7x%d (ap) -> match the epoch count", K, K, K);
end
end
