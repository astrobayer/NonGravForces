function [events, aux] = readTHR1B(files, varargin)
%READTHR1B THR1B thruster-activation reader: timeSeriesPreparation.qc.eventTable impulse priors plus per-thruster on-times.
%
%   [events, aux] = NonGravForces.io.readTHR1B(file)
%   [events, aux] = NonGravForces.io.readTHR1B(files, 'TimeRange', tr, 'QualityBitMask', bits)
%
%   Reads GRACE-FO THR1B files through gracefoReading and returns every
%   activation as a row of the canonical event table (timeSeriesPreparation.qc.eventTable):
%   class "impulse", source "THR1B", axis "all", confidence 1, amplitude and
%   sigma NaN (a firing is a certain PRIOR for timeSeriesPreparation.qc.detectImpulses, which
%   estimates the amplitude and assigns the axis from the accelerometer data).
%   tStart is the record epoch converted to UTC (a datetime with TimeZone
%   'UTC', while aux.epoch keeps the file's GPS epochs), tEnd = tStart + the
%   longest on-time of the record. Records in which no thruster has an on-time are counted in
%   aux.numRecordsNoFiring and not listed as events.
%
%   WHICH THRUSTER FIRED, AND FOR HOW LONG, is in aux: one column per record,
%   one row per thruster in the order the file header declares (on_time_*
%   variables, milliseconds in the file, seconds here). The thruster-to-axis
%   mapping is deliberately NOT applied: it is in no source the toolbox holds
%   and would be a declared, unmeasured fact (HANDOVER E.3 rule R3: measured,
%   never declared). The thrust counters (thrust_count_*) are a separate set
%   of columns with their own names (aux.countNames): on the 2020 files twelve
%   follow the attitude thrusters and two are "undef", so row k of aux.count is
%   NOT the thruster of row k of aux.onTime_s in general.
%
% INPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   files    1xF   string  -      Absolute paths (or bare names on the MATLAB path) of one or more THR1B files of ONE satellite; .gz accepted.
%
% NAME-VALUE ARGUMENTS
%   Since 4.0.0 these are options of the target "readL1B" (NonGravForces.optionSet), given as
%   name-value pairs, as one struct first after files, or as both; names are exact, and every
%   problem of a call is one error (NonGravForces:options:unknownName, :badType, :badSize, :notAllowed).
%   Name        Size  Type              Units  Description
%   ----        ----  ----              -----  -----------
%   TimeRange       1x2   double|datetime   -  Inclusive window forwarded to readL1b: decimal
%                                              MJD ON THE GPS SCALE, or an unzoned datetime read
%                                              on the GPS scale. Default [].
%   QualityBitMask  1xQ   double            -  qualflg bits (0-based, bit 0 rightmost) removing
%                                              a record; forwarded. Default [] (nothing removed).
%   CacheDir        1x1   string            -  Absolute folder of gracefoReading's content-hashed
%                                              parse cache, forwarded to readL1b (created if
%                                              absent; a hit returns the parse's own bits).
%                                              Default "" (no cache).
%
% OUTPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   events   Nx8   table   -      timeSeriesPreparation.qc.eventTable schema; N records with a firing.
%                                 tStart and tEnd are UTC datetimes (TimeZone 'UTC').
%   aux      1x1   struct  -      .epoch (GPS epoch struct of ALL K records),
%                                 .thruster (1xT string, header names without
%                                 "on_time_"), .onTime_s (TxK s), .fired (TxK
%                                 logical), .count (CxK cumulative thrust
%                                 counts, the C thrust_count_* columns in
%                                 header order; 0xK when the file has none),
%                                 .countNames (1xC string, header names
%                                 without "thrust_count_"), .accumDur_s
%                                 (struct .attCtrl 1xK s, .orbCtrl 1xK s,
%                                 cumulative; [] when the column is absent),
%                                 .numRecordsNoFiring, .qualflgBits (Kx8
%                                 logical, column j = qualflg bit j-1),
%                                 .product, .satellite ("C"|"D"), .files,
%                                 .numRecords, .sampling_s, .obsNames, .units,
%                                 .provenance.
%
% ACCURACY
%   Exact. On-times are the file's millisecond integers divided by 1000; the
%   GPS->UTC conversion is referenceSystem.convertTimeScale (18 s in 2020).
%   The event table's datetime resolution (about 1e-7 s near 2020) is coarser
%   than the GPS epoch struct in aux.epoch, which is the one to use for
%   sample-exact work.
%
% ERRORS
%   NonGravForces:readTHR1B:inputPathNotAbsolute  a file neither absolute nor a bare name on the MATLAB path,
%                                  or CacheDir not absolute (2.0.0, rule 4 of docs/DATA_POOL.md)
%   NonGravForces:readTHR1B:dataProduct     a file is not a THR1B product
%   NonGravForces:readTHR1B:dataSatellite   the files mix satellites
%                                           (files under their L1B names are refused before that, by
%                                           gracefoReading:readL1bMulti:inconsistentSatellite/-Product)
%   NonGravForces:readTHR1B:dataEmpty       no record survives TimeRange/QualityBitMask
%   NonGravForces:readTHR1B:dataOrder       an epoch not later than the one before it (a file twice,
%                                           files out of order)
%   NonGravForces:readTHR1B:dataColumn      no on_time_* variable in the header
%   NonGravForces:readTHR1B:dataTimeRef     time_ref is not 'G' (GPS) for every record
%   NonGravForces:readTHR1B:depMissing      timeSeriesPreparation (the event table's owner) not on the path
%   gracefoReading:*, referenceSystem:*     propagated unwrapped
%
% REFERENCES
%   JPL D-56935, THR1B format.
%
% EXAMPLE
%   root = fileparts(which('setup_NonGravForces'));
%   f = fullfile(root, 'data', 'samples', 'THR1B_2020-01-01_C_04.txt');
%   [T, aux] = NonGravForces.io.readTHR1B(f); height(T), aux.thruster
%
% See also timeSeriesPreparation.qc.eventTable, timeSeriesPreparation.qc.detectImpulses, NonGravForces.io.readMAS1B.
%
% KEYWORDS THR1B thruster impulse event table prior
% Created 2026-09-06 by Claude Fable 5.1 (Anthropic); 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments
    files (1,:) string {mustBeNonempty}
end
arguments (Repeating)
    varargin
end
options = NonGravForces.optionSet("readL1B", varargin{:});   % pairs, a struct, or both: complete and checked
unit = "readTHR1B";
% The event table belongs to timeSeriesPreparation; checked before any file is read.
if isempty(which('timeSeriesPreparation.qc.eventTable'))
    NonGravForces.fail(unit, "depMissing", "the THR1B events are a timeSeriesPreparation.qc.eventTable and timeSeriesPreparation is not on the path -> run setup_timeSeriesPreparation");
end
[epoch, obs, raw, aux] = l1bLoad(unit, files, "THR1B", options, "file");
names = string(raw.obsNames(:)');
onNames = names(startsWith(names, "on_time_"));
if isempty(onNames)
    NonGravForces.fail(unit, "dataColumn", "no on_time_* variable in the header (%s) -> this is not a THR1B product", strjoin(names, " "));
end
iOn = l1bColumns(unit, raw, onNames);
onTime_s = obs(:, iOn)' / 1000;            % milliseconds in the file
countNames = names(startsWith(names, "thrust_count_"));
iCnt = l1bColumns(unit, raw, countNames, false);
aux.epoch = epoch;
aux.thruster = extractAfter(onNames, "on_time_");
aux.onTime_s = onTime_s;
aux.fired = onTime_s > 0;
aux.count = obs(:, iCnt(iCnt > 0))';
aux.countNames = extractAfter(countNames(iCnt > 0), "thrust_count_");
iAcc = l1bColumns(unit, raw, ["accum_dur_att_ctrl","accum_dur_orb_ctrl"], false);
aux.accumDur_s = struct('attCtrl', [], 'orbCtrl', []);
if iAcc(1) > 0, aux.accumDur_s.attCtrl = obs(:, iAcc(1))' / 1000; end
if iAcc(2) > 0, aux.accumDur_s.orbCtrl = obs(:, iAcc(2))' / 1000; end
% Events: records with any on-time, epochs in UTC.
anyFired = any(aux.fired, 1);
aux.numRecordsNoFiring = nnz(~anyFired);
utc = referenceSystem.convertTimeScale(epoch, "UTC");
tUtc = referenceSystem.epochTo(utc, "datetime");
tUtc.TimeZone = 'UTC';
tUtc = tUtc(anyFired(:));
dur = max(onTime_s(:, anyFired), [], 1)';
n = numel(tUtc);
events = timeSeriesPreparation.qc.eventTable(tUtc, tUtc + seconds(dur), repmat("impulse", n, 1), repmat("all", n, 1), ...
    nan(n, 1), nan(n, 1), repmat("THR1B", n, 1), ones(n, 1));
aux.provenance = NonGravForces.provenance("io.readTHR1B", 'Files', aux.files, 'Options', options);
end
