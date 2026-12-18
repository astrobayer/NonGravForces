function [epoch, r, v, aux] = readGNV1B(files, varargin)
%READGNV1B GNV1B reader: Earth-fixed state rotated to the GCRS through referenceSystem, 3xK.
%
%   [epoch, r, v, aux] = NonGravForces.io.readGNV1B(file, 'Eop', eop)
%   [epoch, r, v, aux] = NonGravForces.io.readGNV1B(files, 'Eop', eopFile, 'TimeRange', tr)
%   [epoch, r, v, aux] = NonGravForces.io.readGNV1B(file, 'Frame', "ITRS")
%
%   Reads GRACE-FO GNV1B orbit files through gracefoReading. GNV1B IS
%   EARTH-FIXED (coord_ref = 'E', ITRS), not inertial - the pitfall recorded
%   in HANDOVER C.1. With the default 'Frame' "GCRS" the state is rotated by
%   referenceSystem.rotationItrsToGcrs and applied with
%   referenceSystem.applyRotation, which carries the frame-rate term
%   (Rdot r, about 470 m/s) into the velocity; this function never forms
%   omega x r by hand. The rotation needs Earth orientation parameters, and
%   there is no default series: pass 'Eop' (HANDOVER E.3 rule R5: do not
%   overrule the user). With 'Frame' "ITRS" the state is returned as printed
%   and no EOP is needed.
%
%   THE FORMAL ERRORS STAY IN THE ITRS whatever 'Frame' says: aux.sigma_r_m and
%   aux.sigma_v_m_s are the file's per-axis sigmas, Earth-fixed, beside r and v
%   in aux.frame (ACCURACY says why they are not rotated).
%
%   EOP SERIES: a series carrying rows before 1972-01-01 is accepted;
%   referenceSystem trims those rows and warns (referenceSystem:interpolateEop:*),
%   because UTC before that date is a rate-based fractional offset it does not
%   model. The IERS file eopc04.1962-now (EOP 20 C04) therefore works read
%   whole. finals2000A.all and the trimmed C04 agree to 9 mm on the 2020-01-01
%   arc (measured 2026-09-07).
%
% INPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   files    1xF   string  -      Absolute paths (or bare names on the MATLAB path) of one or more GNV1B files of ONE satellite,
%                                 chronological; .gz accepted.
%
% NAME-VALUE ARGUMENTS
%   Since 4.0.0 these are options of the target "readGNV1B" (NonGravForces.optionSet), given as
%   name-value pairs, as one struct first after files, or as both; names are exact, and every
%   problem of a call is one error (NonGravForces:options:unknownName, :badType, :badSize, :notAllowed). 'Eop' is data.
%   Name            Size  Type              Units  Description
%   ----            ----  ----              -----  -----------
%   Eop             1x1   struct|string     -      EOP series from
%                                                  referenceSystem.readEop, or
%                                                  the path of a series file
%                                                  (forwarded as 'EopFile').
%                                                  REQUIRED for Frame "GCRS";
%                                                  ignored for "ITRS". Default
%                                                  [] (none).
%   Frame           1x1   string            -      "GCRS" (default) or "ITRS".
%   TimeRange       1x2   double|datetime   -      Inclusive window forwarded to
%                                                  readL1b: decimal MJD ON THE GPS
%                                                  SCALE, or an unzoned datetime
%                                                  read on the GPS scale. Default [].
%   QualityBitMask  1xQ   double            -      qualflg bits (0-based, bit 0
%                                                  rightmost) removing a record;
%                                                  forwarded. Default [].
%   CacheDir        1x1   string            -      Absolute folder of gracefoReading's content-hashed
%                                                  parse cache, forwarded to readL1b
%                                                  (created if absent; a hit returns the
%                                                  parse's own bits). Default "" (no cache).
%
% OUTPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   epoch    1x1   struct  -      referenceSystem epoch struct, K entries, "GPS".
%   r        3xK   double  m      Position in aux.frame.
%   v        3xK   double  m/s    Velocity in aux.frame (GCRS: includes Rdot r).
%   aux      1x1   struct  -      .frame ("GCRS"|"ITRS", the frame of r and v),
%                                 .sigma_r_m (3xK m, xpos_err.., ALWAYS ITRS
%                                 as printed, whatever .frame), .sigma_v_m_s
%                                 (3xK m/s, xvel_err.., ALWAYS ITRS),
%                                 .rotation (info struct of
%                                 rotationItrsToGcrs; [] for ITRS),
%                                 .eopSeries (eop.meta.series or the file
%                                 path; "" for ITRS), .qualflgBits (Kx8
%                                 logical, column j = qualflg bit j-1),
%                                 .product, .satellite ("C" = GRACE-C, "D" =
%                                 GRACE-D), .files, .numRecords,
%                                 .sampling_s, .obsNames, .units, .provenance.
%
% ACCURACY
%   The rotation is referenceSystem's (IAU 2006/2000A, CIO based, tidal EOP
%   corrections on by default; Rdot by central differences, step 200 s, see
%   its ACCURACY block). Round trip GCRS->ITRS->GCRS reproduces the file to
%   5e-9 m on the sample (double rounding at 7e6 m); the velocity agrees with
%   a five-point finite difference of the GCRS positions to 4.4e-5 m/s
%   (dominated by the 1 Hz sampling and the GNV1B position noise), against
%   470 m/s if the Rdot term were dropped. The formal errors are NOT rotated:
%   rotating a per-axis sigma without its covariance is meaningless, so they
%   stay in the ITRS and are labelled so.
%
% ERRORS
%   NonGravForces:readGNV1B:inputPathNotAbsolute  a file neither absolute nor a bare name on the MATLAB path,
%                                  or CacheDir not absolute (2.0.0, rule 4 of docs/DATA_POOL.md)
%   NonGravForces:readGNV1B:inputEop        Frame "GCRS" without a usable Eop (the message says
%                                           what 'Eop' was: absent, a struct without the
%                                           readEop fields, a path that is not a file)
%   NonGravForces:readGNV1B:dataProduct     a file is not a GNV1B product
%   NonGravForces:readGNV1B:dataSatellite   the files mix satellites
%                                           (files under their L1B names are refused before that, by
%                                           gracefoReading:readL1bMulti:inconsistentSatellite/-Product)
%   NonGravForces:readGNV1B:dataEmpty       no record survives the filters
%   NonGravForces:readGNV1B:dataOrder       an epoch not later than the one before it (a file twice,
%                                           files out of order)
%   NonGravForces:readGNV1B:dataColumn      a position/velocity column is missing
%   NonGravForces:readGNV1B:dataFrame       coord_ref is not 'E' for every record
%   referenceSystem:*, gracefoReading:*     propagated unwrapped (a pre-1972 EOP
%                                           series is trimmed with a warning,
%                                           not refused; see the note above)
%
% REFERENCES
%   JPL D-56935, GNV1B format; IERS Conventions (2010) Ch. 5 via referenceSystem.
%
% EXAMPLE
%   [~, loc] = referenceSystem.dataPool();                    % loc.EOP = <pool>/EOP (DATAPOOL set)
%   eop = referenceSystem.readEop(fullfile(loc.EOP, 'finals2000A.all'));
%   root = fileparts(which('setup_NonGravForces'));
%   f = fullfile(root, 'data', 'samples', 'GNV1B_2020-01-01_C_04.txt');
%   [ep, r, v, aux] = NonGravForces.io.readGNV1B(f, 'Eop', eop);   % GCRS
%
% See also NonGravForces.io.readSCA1B, referenceSystem.rotationItrsToGcrs, referenceSystem.applyRotation.
%
% KEYWORDS GNV1B orbit ITRS GCRS rotation EOP
% Created 2026-09-06 by Claude Fable 5.1 (Anthropic); 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments
    files (1,:) string {mustBeNonempty}
end
arguments (Repeating)
    varargin
end
% 'Eop' is data (a referenceSystem.readEop struct or a file); the rest are options of the target "readGNV1B".
dataNames = "Eop";
eop = [];
keep = true(1, numel(varargin));
for k = 1 + (~isempty(varargin) && isstruct(varargin{1})):2:numel(varargin) - 1
    if (ischar(varargin{k}) || isstring(varargin{k})) && isscalar(string(varargin{k})) && string(varargin{k}) == dataNames
        eop = varargin{k + 1};
        keep([k, k + 1]) = false;
    end
end
options = NonGravForces.optionSet("readGNV1B", varargin{keep});
options.Eop = eop;
unit = "readGNV1B";
% Eop is validated BEFORE reading so a wrong call fails in milliseconds.
eopArg = {};
eopSeries = "";
if options.Frame == "GCRS"
    e = options.Eop;
    if isstruct(e) && all(isfield(e, ["mjd","xp","yp","dut1","lod","dX","dY","meta"]))
        eopArg = {'Eop', e};
        eopSeries = string(e.meta.series);
    elseif (isstring(e) || ischar(e)) && isscalar(string(e)) && strlength(string(e)) > 0
        e = NonGravForces.filePath(string(e), unit, "Eop");   % rule 4: absolute, or a bare name on the path
        if ~isfile(e)
            NonGravForces.fail(unit, "inputEop", "'Eop' names %s, which is not a file -> pass an existing EOP file (finals2000A.all, or a C04 series from 1972 on)", e);
        end
        eopArg = {'EopFile', char(e)};
        eopSeries = e;
    else
        NonGravForces.fail(unit, "inputEop", ...
            "Frame GCRS needs Earth orientation parameters and 'Eop' is %s -> pass 'Eop', referenceSystem.readEop(file) or the file path (finals2000A.all, or a C04 series from 1972 on), or request Frame ITRS", ...
            localDescribeEop(e));
    end
end
[epoch, obs, raw, aux] = l1bLoad(unit, files, "GNV1B", options);
iR = l1bColumns(unit, raw, ["xpos","ypos","zpos"]);
iV = l1bColumns(unit, raw, ["xvel","yvel","zvel"]);
iSr = l1bColumns(unit, raw, ["xpos_err","ypos_err","zpos_err"], false);
iSv = l1bColumns(unit, raw, ["xvel_err","yvel_err","zvel_err"], false);
ref = unique(string(raw.coord_ref));
if ~(isscalar(ref) && ref == "E")
    NonGravForces.fail(unit, "dataFrame", "coord_ref is %s, this reader knows only 'E' (Earth-fixed) -> check the product; an inertial GNV1B variant needs a new code path", ...
        strjoin(ref, ","));
end
rI = obs(:, iR)';
vI = obs(:, iV)';
if options.Frame == "GCRS"
    [R, Rdot, ~, info] = referenceSystem.rotationItrsToGcrs(epoch, eopArg{:});
    [r, v] = referenceSystem.applyRotation(R, Rdot, rI, vI);
    aux.rotation = info;
else
    r = rI; v = vI;
    aux.rotation = [];
end
aux.frame = options.Frame;
aux.eopSeries = eopSeries;
if all(iSr > 0), aux.sigma_r_m = obs(:, iSr)'; else, aux.sigma_r_m = []; end
if all(iSv > 0), aux.sigma_v_m_s = obs(:, iSv)'; else, aux.sigma_v_m_s = []; end
optRec = options; optRec.Eop = eopSeries;   % the hash must not swallow a 23k-row table
aux.provenance = NonGravForces.provenance("io.readGNV1B", 'Files', aux.files, 'Options', optRec);
end

function d = localDescribeEop(e)
%LOCALDESCRIBEEOP What an unusable 'Eop' is, for the inputEop message.
if isempty(e)
    d = "not given";
elseif isstruct(e)
    d = "a struct without the fields mjd xp yp dut1 lod dX dY meta of referenceSystem.readEop";
elseif (isstring(e) || ischar(e)) && isscalar(string(e))
    d = "the path '" + string(e) + "', which is not a file";
else
    d = "a " + class(e) + " of size " + strjoin(string(size(e)), "x");
end
end
