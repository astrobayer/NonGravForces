function [epoch, obs, raw, common] = l1bLoad(unit, files, expectedProducts, options, timeRef)
%L1BLOAD Shared loader of the io readers: gracefoReading.readL1bMulti plus the common checks.
%
%   [epoch, obs, raw, common] = l1bLoad(unit, files, expectedProducts, options)
%   [epoch, obs, raw, common] = l1bLoad(unit, files, expectedProducts, options, timeRef)
%
%   One code path for every Level-1B reader (HANDOVER E.3 rule R1, one authority per fact): read,
%   refuse a foreign product, refuse an empty result, refuse epochs out of order, refuse mixed
%   satellites, optionally refuse a time tag that is not GPS, build the GPS epoch struct through
%   referenceSystem, and collect the fields every reader reports. Private to the io package; not a
%   public unit.
%
%   EVERY READ GOES THROUGH readL1bMulti, one file or many: it accepts a single file and returns
%   what readL1b returns, so no branch is needed and no aux field is fabricated here.
%
%   When TimeRange or the mask removes every record, readL1bMulti first warns
%   gracefoReading:readL1bMulti:noRecordsInRange and then dataEmpty is raised below. The foreign
%   warning is deliberately not suppressed: it names the parsed record count and which filters were
%   active, which the NonGravForces error does not, and foreign diagnostics propagate unwrapped here
%   as foreign errors do.
%
% INPUT ARGUMENTS
%   Name              Size  Type    Units  Description
%   ----              ----  ----    -----  -----------
%   unit              1x1   string  -      Calling unit name, for the error identifier
%   files             1xF   string  -      Files in chronological order
%   expectedProducts  1xP   string  -      Admissible product values, e.g. ["ACC1B","ACT1B","ACH1B"]
%   options           1x1   struct  -      .TimeRange, .QualityBitMask, .CacheDir as the caller
%                                          received them; all three are forwarded to readL1bMulti.
%                                          TimeRange is validated there: decimal MJD on the GPS
%                                          scale, or an unzoned datetime read on the GPS scale
%   timeRef           1x1   string  -      Check of the time_ref column: "none" (default, not
%                                          read), "file" (every record "G", refused with one
%                                          message naming the values found) or "perRecord" (the
%                                          same rule, the message counting the records)
%
% OUTPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   epoch    1x1   struct  -      referenceSystem epoch struct, K entries, scale "GPS"
%   obs      KxM   double  -      Observation columns as gracefoReading returns them
%   raw      1x1   struct  -      gracefoReading aux with .products and .fileNames (plural) guaranteed
%   common   1x1   struct  -      .product .satellite ("C"|"D", the files' GRACEFO_id) .files
%                                 .numRecords .sampling_s (median spacing, s) .obsNames .units
%                                 .qualflgBits (Kx8 logical: column j holds qualflg bit j-1, so
%                                 column 1 is bit 0, the rightmost character of the qualflg
%                                 field; Kx0 when the product carries no qualflg)
%
% ERRORS
%   NonGravForces:<unit>:inputPathNotAbsolute  a file neither absolute nor a bare name on the MATLAB
%                                        path, or CacheDir not absolute (2.0.0, rule 4)
%   NonGravForces:<unit>:dataProduct     a file is not one of expectedProducts
%   NonGravForces:<unit>:dataEmpty       no record left after TimeRange / QualityBitMask,
%                                        for any number of files
%   NonGravForces:<unit>:dataOrder       an epoch not strictly later than the one before it
%                                        (a file passed twice, files out of order)
%   NonGravForces:<unit>:dataSatellite   files of different satellites
%                                        (files under their L1B names are refused before that, by
%                                        gracefoReading:readL1bMulti:inconsistentSatellite/-Product)
%   NonGravForces:<unit>:dataTimeRef     timeRef "file" or "perRecord" and a record whose time_ref
%                                        is not "G" (GPS)
%   gracefoReading:readL1b:badTimeRange  TimeRange is not two finite epochs (propagated unwrapped)
%   gracefoReading:*, MATLAB:validators:mustBeFile   propagated unwrapped
%
% KEYWORDS private loader L1B
% Created 2026-09-06 by Claude Fable 5.1 (Anthropic). Changed 2026-12-05 by Claude Opus 5.5 (Anthropic):
% the time_ref check of four readers moved here; rule 4 of the unified setup (2.0.0) 2026-12-11 by
% Claude Opus 5.5 (Anthropic).
arguments
    unit (1,1) string
    files (1,:) string
    expectedProducts (1,:) string
    options (1,1) struct
    timeRef (1,1) string {mustBeMember(timeRef, ["none","file","perRecord"])} = "none"
end
% RULE 4 (2.0.0): a file is absolute or a bare name on the MATLAB path, the cache folder absolute;
% resolved here under the reader's own identifier before gracefoReading sees them.
files = NonGravForces.filePath(files, unit, "files");
if strlength(options.CacheDir) > 0
    NonGravForces.absolutePath(options.CacheDir, unit, "CacheDir");
end
fwd = {'TimeRange', options.TimeRange, 'QualityBitMask', options.QualityBitMask, ...
    'CacheDir', options.CacheDir};
[time, obs, raw] = gracefoReading.readL1bMulti(files, fwd{:});
products = unique(string(raw.products));
bad = products(~ismember(products, expectedProducts));
if ~isempty(bad)
    NonGravForces.fail(unit, "dataProduct", "file(s) carry product %s, expected one of %s -> pass %s files", ...
        strjoin(bad, ","), strjoin(expectedProducts, "|"), strjoin(expectedProducts, "/"));
end
if isempty(time)
    NonGravForces.fail(unit, "dataEmpty", "no record left in %s after TimeRange/QualityBitMask -> widen TimeRange or relax the mask", ...
        strjoin(files, ", "));
end
% Strictly increasing epochs, refused rather than deduplicated: none of the 372 real
% ACT1B/SCA1B/GNV1B/THR1B/MAS1B/MAG1B files of 2020-01 (C and D) holds an equal or backward epoch
% (scanned 2026-12-04), so one here means files passed twice or out of order.
dt = diff(time(:, 1)) * 86400 + diff(time(:, 2));
kBad = find(~(dt > 0), 1);
if ~isempty(kBad)
    NonGravForces.fail(unit, "dataOrder", "record %d of %s is not later than record %d (%.6f s) -> pass each file once, in chronological order", ...
        kBad + 1, strjoin(files, ", "), kBad, dt(kBad));
end
sat = unique(string(raw.GRACEFO_id));
if numel(sat) ~= 1
    NonGravForces.fail(unit, "dataSatellite", "files mix satellites %s -> read one satellite at a time", strjoin(sat, ","));
end
if timeRef ~= "none" && isfield(raw, 'time_ref')
    localCheckTimeRef(unit, string(raw.time_ref), timeRef);
end
epoch = referenceSystem.daySecondToEpoch(time, "GPS");
common.product    = products;
common.satellite  = sat;
common.files      = string(files(:)');
common.numRecords = size(time, 1);
if size(time, 1) > 1
    common.sampling_s = median(dt);
else
    common.sampling_s = NaN;
end
common.obsNames   = string(raw.obsNames(:)');
common.units      = raw.variableUnits;
if isfield(raw, 'qualflgBits')
    common.qualflgBits = logical(raw.qualflgBits);
else
    common.qualflgBits = false(size(time, 1), 0);
end
end

function localCheckTimeRef(unit, timeRefs, style)
%LOCALCHECKTIMEREF Every record tagged in GPS time ("G"), or dataTimeRef in the caller's message style.
if style == "file"
    found = unique(timeRefs);
    if ~(isscalar(found) && found == "G")
        NonGravForces.fail(unit, "dataTimeRef", "time_ref is %s, expected 'G' (GPS) -> a non-GPS time reference needs a new code path", strjoin(found, ","));
    end
else
    notGps = timeRefs ~= "G";
    if any(notGps)
        NonGravForces.fail(unit, "dataTimeRef", "%d record(s) are not tagged in GPS time (time_ref %s) -> their epochs cannot be placed beside SCA1B's", ...
            nnz(notGps), strjoin(unique(timeRefs(notGps)), ","));
    end
end
end
