function S = densityScale(files, sw, options)
%DENSITYSCALE Observed daily scale on a model density from Swarm's POD-only densities.
%
%   S = NonGravForces.env.densityScale(files, sw)
%   S = NonGravForces.env.densityScale(files, sw, 'DensityModel', "msis00", 'Stride', 10)
%   f = S.at(epoch, h_m)          % 1xK factor; h_m GEODETIC height above WGS-84 [m]
%
%   Turns ESA's Swarm thermosphere densities (io.readSwarmDensity) into a factor on a
%   model density that a Model applies to its drag (Options drag.densityScale "swarm").
%   For each Swarm satellite and UTC day,
%
%       f_s(day) = sum(rho_Swarm) / sum(rho_model)
%
%   over the satellite's valid records of the day (every 'Stride'-th one), with
%   rho_model the named env.density backend at Swarm's own positions and epochs and
%   the same space weather the Model uses. A ratio of sums, not a mean of ratios:
%   the drag of a day is a sum of densities, and a ratio of sums is what scales it.
%
%   Swarm flies in two heights: A and C side by side (about 445 km in 2020), B above
%   (about 515 km). Every height here is GEODETIC above the WGS-84 ellipsoid: Swarm's own
%   (the product's GRS80 geodetic heights, the same to 1e-4 m) and the h S.at takes
%   (lla(3, :) of referenceSystem.cartesianToGeodetic(.., 'Ellipsoid', "WGS84"), as
%   env.density takes it).
%   S.at(epoch, h) interpolates log f LINEARLY IN HEIGHT between the
%   lower pair (the geometric mean of A's and C's factors, at their mean height; one of
%   them alone when only one is given) and B, per day: log f = (1 - w) log f_low +
%   w log f_B, w = (h - h_low) / (h_B - h_low). A model error that varies like a scale
%   height is exactly log-linear in height; GRACE-FO lies between the two. Outside the
%   bracket the same line is extrapolated, and S.at refuses w outside [-1, 2] rather
%   than extrapolate further than the bracket is wide.
%
%   WHAT IT DOES NOT DO: Swarm's local-time planes are not GRACE-FO's, and a daily
%   factor removes only the part of the model's error that is common to all local
%   times of a day. On 2020-01 GRACE-C that left k_drag 0.90 where an independent model
%   (DTM2020) reached 0.96.
%
%   COMBINED: with 'Fallback', an env.densityDriverScale result, every day without a Swarm
%   factor takes the predicted one. The measurement where it exists (2013-12 on), the
%   prediction from F30 and Ap everywhere else -- the switch is per UTC day and stated by
%   S.source, so no day mixes the two. The standard preset takes drag.densityScale
%   "combined", and a standard Model refuses to evaluate without this result as its
%   'DensityScale'.
%
%   Only Swarm's satellites enter: a file of a TOLEOS dataset (CHAMP, GRACE, GRACE-FO), which
%   io.readSwarmDensity also reads, is REFUSED (inputSatellites).
%
% INPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   files    1xF   string  -      Swarm DNSxPOD HAPI CSV files (io.readSwarmDensity), any
%                                 months, of B and of A and/or C. Files of one satellite are
%                                 read together; an epoch in two files counts once.
%   sw       1x1   struct  -      io.spaceWeather result (celestrak family), the drivers of
%                                 the model density.
%
% NAME-VALUE ARGUMENTS
%   Name          Size  Type    Units  Description
%   ----          ----  ----    -----  -----------
%   DensityModel  1x1   string  -      env.density backend the factor is FOR: "msis00" (default),
%                                      "msis21" or "dtm2020". A Model refuses a scale formed for
%                                      another density model than its drag.density.
%   Model         1x1   string  -      deprecated alias of DensityModel (since 1.1.0, removed in 2.0.0)
%   Stride        1x1   double  -      Every Stride-th valid 30 s record enters the sums (default
%                                      10, i.e. 5 min; the product's own resolution is ~20 min).
%   MinRecords    1x1   double  -      Fewer used records in a day make that day's factor NaN, which
%                                      S.at refuses (default 100, about a third of a day at Stride 10).
%   Fallback      1x1   struct  -      an env.densityDriverScale result for the same DensityModel
%                                      (default none). Given, S is of kind "combined" (Options
%                                      drag.densityScale "combined"): Swarm's factor on every day
%                                      that has one, the fallback's predicted factor on every other
%                                      day -- never mixed within a day. S.source(epoch) says which
%                                      per epoch.
%
% OUTPUT ARGUMENTS
%   Name  Size  Type    Units  Description
%   ----  ----  ----    -----  -----------
%   S     1x1   struct  -      .kind "swarm" ("combined" with 'Fallback'), .fallback (the
%                              'Fallback' struct, or []), .day (1xD UTC MJD of each day), .satellite (1xP "A"|"B"|"C"),
%                              .factor (PxD), .height_m (PxD mean geodetic height of the used
%                              records), .nUsed (PxD), .factorLow (1xD, the A/C factor) and
%                              .factorHigh (1xD, B's), .hLow_m .hHigh_m (1xD, their geodetic
%                              heights), .low .high (deprecated names of factorLow and factorHigh,
%                              same values, removed in 2.0.0), .model (the DensityModel), .stride,
%                              .files, .provenance, and .at (function handle: epoch struct (any
%                              scale), 1xK GEODETIC heights above WGS-84 [m] -> 1xK factors),
%                              .source (function handle: epoch -> 1xK "swarm" | "driver" |
%                              "none", the factor .at takes)
%
% ACCURACY
%   The factor carries Swarm's density error (stated as 30 % of the model variance by the
%   product specification) and the local-time mismatch named above; the sums are exact.
%   The log-linear height interpolation is exact for an error that scales like
%   exp(-h/H); across the 70 km bracket the measured factors of A/C and B differed by 10 %
%   on 2020-01. The day of an epoch is its UTC day.
%
% ERRORS
%   NonGravForces:densityScale:inputSatellites  no B, or neither A nor C, among the files; or a file that is
%                                               not Swarm A/B/C (a TOLEOS density of CHAMP, GRACE or GRACE-FO)
%   NonGravForces:densityScale:inputModel       DensityModel is not a density backend with drivers, or it
%                                               is given both as DensityModel and as Model
%   NonGravForces:densityScale:dataDay          S.at at an epoch whose day has no factor (no file
%                                               covers it, or fewer than MinRecords records) and no
%                                               'Fallback' was given
%   NonGravForces:densityScale:inputFallback    'Fallback' is not an env.densityDriverScale result,
%                                               or was formed for another density model
%   NonGravForces:densityDriverScale:*          propagated from the fallback on a day without Swarm
%   NonGravForces:densityScale:inputRange       S.at at a height further outside the bracket than
%                                               its width, h not 1xK, or h not finite
%   NonGravForces:readSwarmDensity:*, NonGravForces:density:*   propagated unwrapped
%   WARNINGS
%   NonGravForces:densityScale:deprecatedName   'Model' passed (renamed DensityModel)
%
% REFERENCES
%   ESA Swarm Level 2 Product Specification, SW_DNSxPOD_2_; van den IJssel et al. (2020),
%   Adv. Space Res. 65, 1758-1771 (Swarm GPS-derived densities).
%
% EXAMPLE
%   root = fileparts(which('setupNonGravForces'));
%   f = fullfile(root, 'data', 'samples', 'swarm', "SW_OPER_DNS" + ["A" "B" "C"] + "POD_2_2020-01-01_2020-01-03.csv");
%   sw = NonGravForces.io.spaceWeather(fullfile(root, 'data', 'spaceweather', 'SW-All_2019-09_2020-03.csv'));
%   S = NonGravForces.env.densityScale(f, sw);
%   S.at(referenceSystem.mjdToEpoch(58849.5, "UTC"), 490e3)
%
% See also NonGravForces.io.readSwarmDensity, NonGravForces.env.density, NonGravForces.Model, NonGravForces.Options.
%
% KEYWORDS density scale Swarm observed correction drag thermosphere
% Created 2026-10-27 by Claude (Anthropic) for Matthias Weigelt.
arguments
    files (1,:) string {mustBeNonempty}
    sw (1,1) struct
    options.DensityModel string {mustBeScalarOrEmpty} = string.empty
    options.Model string {mustBeScalarOrEmpty} = string.empty
    options.Stride (1,1) double {mustBeInteger, mustBePositive} = 10
    options.MinRecords (1,1) double {mustBeInteger, mustBePositive} = 100
    options.Fallback = []
end
unit = "densityScale";
options = localModelAlias(unit, options);
if ~any(options.DensityModel == ["msis00" "msis21" "dtm2020"])
    NonGravForces.fail(unit, "inputModel", "DensityModel %s is not a density backend driven by space weather -> msis00, msis21 or dtm2020", options.DensityModel);
end
F = options.Fallback;
if ~isempty(F)
    if ~(isstruct(F) && isscalar(F) && isfield(F, 'kind') && isfield(F, 'at') && isfield(F, 'model') && F.kind == "driver")
        NonGravForces.fail(unit, "inputFallback", "'Fallback' must be an env.densityDriverScale result -> build it with NonGravForces.env.densityDriverScale(sw, cls)");
    end
    if F.model ~= options.DensityModel
        NonGravForces.fail(unit, "inputFallback", "the fallback was formed for %s and the Swarm factor for %s -> form both for the same density model", F.model, options.DensityModel);
    end
end
options = rmfield(options, 'Fallback');
% read every file once, group by satellite
sat = strings(1, numel(files)); data = cell(1, numel(files));
for k = 1:numel(files)
    [ep, lla, rho, aux] = NonGravForces.io.readSwarmDensity(files(k));
    sat(k) = aux.satellite;
    data{k} = struct('day', ep.day(:)', 'sec', ep.sec(:)', 'lla', lla, 'rho', rho, 'valid', aux.valid);
end
notSwarm = ~ismember(sat, ["A" "B" "C"]);
if any(notSwarm)
    % io.readSwarmDensity also reads ESA's TOLEOS densities (CHAMP, GRACE, GRACE-FO). They are not a Swarm A/B/C
    % bracket: never degrade silently, refuse them.
    NonGravForces.fail(unit, "inputSatellites", "%s is %s, not Swarm A, B or C -> pass only the DNSxPOD files of Swarm", ...
        files(find(notSwarm, 1)), sat(find(notSwarm, 1)));
end
P = unique(sat, 'stable');
if ~any(P == "B") || ~any(P == "A" | P == "C")
    NonGravForces.fail(unit, "inputSatellites", "the files hold Swarm %s; the height bracket needs B and A or C -> pass the DNSxPOD files of B and of A and/or C", strjoin(P, ", "));
end
P = intersect(["A" "B" "C"], P, 'stable');
merged = cell(1, numel(P));
for j = 1:numel(P)
    merged{j} = localMergeSatellite([data{sat == P(j)}]);
end
allDays = cellfun(@(m) m.day, merged, 'UniformOutput', false);
days = unique([allDays{:}]);
[factor, height, nUsed] = localDailyFactors(merged, days, sw, options);
isLow = P == "A" | P == "C";
low = exp(mean(log(factor(isLow, :)), 1, 'omitnan'));   % geometric mean of A and C, or the one with a factor
hLow = mean(height(isLow, :), 1, 'omitnan');
high = factor(P == "B", :); hHigh = height(P == "B", :);
S.kind = "swarm";
if ~isempty(F), S.kind = "combined"; end
S.fallback = F;
S.day = days;
S.satellite = P;
S.factor = factor;
S.height_m = height;
S.nUsed = nUsed;
S.factorLow = low; S.factorHigh = high; S.hLow_m = hLow; S.hHigh_m = hHigh;
S.low = low; S.high = high;                          % deprecated names of factorLow and factorHigh (removed in 2.0.0)
S.model = options.DensityModel;
S.stride = options.Stride;
S.files = files;
S.at = @(epoch, h) localAt(unit, days, low, high, hLow, hHigh, F, epoch, h);
S.source = @(epoch) localSource(days, low, high, F, epoch);
S.provenance = NonGravForces.provenance("env.densityScale", 'Files', files, 'Options', localProvenanceOptions(options));
end

function options = localModelAlias(unit, options)
%LOCALMODELALIAS Map the deprecated 'Model' onto 'DensityModel', warning once per call.
if ~isempty(options.Model)
    if ~isempty(options.DensityModel)
        NonGravForces.fail(unit, "inputModel", "the density model is given twice, as DensityModel and as its deprecated alias Model -> pass DensityModel only");
    end
    warning("NonGravForces:" + unit + ":deprecatedName", "'Model' is deprecated since 1.1.0 and will be removed in 2.0.0 -> use 'DensityModel'");
    options.DensityModel = options.Model;
end
if isempty(options.DensityModel)
    options.DensityModel = "msis00";                 % the default
end
options = rmfield(options, 'Model');
end

function o = localProvenanceOptions(options)
%LOCALPROVENANCEOPTIONS The options as recorded in the provenance, under the field names they had before the rename.
o = struct('Model', options.DensityModel, 'Stride', options.Stride, 'MinRecords', options.MinRecords);
end

function m = localMergeSatellite(parts)
%LOCALMERGESATELLITE One satellite's records from all its files, sorted by epoch; an epoch in two files counts once.
m.day = [parts.day]; m.sec = [parts.sec]; m.lla = [parts.lla]; m.rho = [parts.rho]; m.valid = [parts.valid];
[~, iu] = unique([m.day' m.sec'], 'rows');
m.day = m.day(iu); m.sec = m.sec(iu); m.lla = m.lla(:, iu); m.rho = m.rho(iu); m.valid = m.valid(iu);
end

function [factor, height, nUsed] = localDailyFactors(merged, days, sw, options)
%LOCALDAILYFACTORS Per satellite and UTC day: sum(rho_Swarm) / sum(rho_model) and the mean geodetic height (PxD; NaN when too few records).
D = numel(days);
factor = nan(numel(merged), D); height = nan(numel(merged), D); nUsed = zeros(numel(merged), D);
for j = 1:numel(merged)
    m = merged{j};
    for d = 1:D
        k = find(m.day == days(d) & m.valid);
        k = k(1:options.Stride:end);
        nUsed(j, d) = numel(k);
        if numel(k) < options.MinRecords, continue, end
        e = referenceSystem.daySecondToEpoch([m.day(k)' m.sec(k)'], "UTC");
        rhoM = NonGravForces.env.density(options.DensityModel, e, m.lla(:, k), sw);
        factor(j, d) = sum(m.rho(k)) / sum(rhoM);
        height(j, d) = mean(m.lla(3, k));
    end
end
end

function [utcDay, d, bad, utc] = localDayIndex(epoch, days, low, high)
%LOCALDAYINDEX Each epoch's UTC day (MJD, 1xK), its index into days (1 where absent), whether it has no Swarm
% factor, and the epochs in UTC.
utc = referenceSystem.convertTimeScale(epoch, "UTC");
utcDay = reshape(utc.day, 1, []);
[ok, d] = ismember(utcDay, days);
d(~ok) = 1;                                          % a placeholder index; those epochs are refused or handed on
bad = ~ok | isnan(low(d)) | isnan(high(d));
end

function f = localAt(unit, days, low, high, hLow, hHigh, F, epoch, h)
%LOCALAT The factor at each epoch's UTC day and geodetic height: log-linear in height between the bracket on a
% day with a Swarm factor, the fallback's (when given) on every other day.
[utcDay, d, bad, utc] = localDayIndex(epoch, days, low, high);
if ~isequal(size(h), size(utcDay))
    NonGravForces.fail(unit, "inputRange", "h must be 1x%d, one height per epoch -> pass lla(3, :)", numel(utcDay));
end
if ~(isreal(h) && all(isfinite(h)))
    % a NaN height makes w NaN, which would pass the range test and return a NaN factor
    NonGravForces.fail(unit, "inputRange", "h is not finite and real at column %d -> screen the heights", find(~isfinite(h), 1));
end
if any(bad) && isempty(F)
    bad = unique(utcDay(bad));
    NonGravForces.fail(unit, "dataDay", "no Swarm density factor for UTC day(s) MJD %s -> place the Swarm DNSxPOD files of those days in the pool (setupNonGravForces prints where from), or pass 'Fallback'", mat2str(bad));
end
f = nan(size(utcDay));
g = ~bad; dg = d(g); hg = h(g);
w = (hg - hLow(dg)) ./ (hHigh(dg) - hLow(dg));
if any(w < -1 | w > 2)
    i = find(w < -1 | w > 2, 1);                    % the offending epoch's own day and bracket
    NonGravForces.fail(unit, "inputRange", "height %.0f km is further outside the Swarm bracket [%.0f %.0f] km of MJD %d than the bracket is wide -> the scale is not defined there", ...
        hg(i) / 1e3, hLow(dg(i)) / 1e3, hHigh(dg(i)) / 1e3, days(dg(i)));
end
f(g) = exp((1 - w) .* log(low(dg)) + w .* log(high(dg)));
if any(bad)
    sec = reshape(utc.sec, 1, []);
    f(bad) = F.at(referenceSystem.daySecondToEpoch([utcDay(bad)' sec(bad)'], "UTC"), h(bad));
end
end

function src = localSource(days, low, high, F, epoch)
%LOCALSOURCE "swarm" or "driver" per epoch: which factor S.at takes ("none" where neither has one).
[utcDay, ~, bad] = localDayIndex(epoch, days, low, high);
src = repmat("swarm", size(utcDay));
src(bad) = "none";
if ~isempty(F), src(bad) = "driver"; end
end
