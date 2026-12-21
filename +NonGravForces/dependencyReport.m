function deps = dependencyReport(varargin)
%DEPENDENCYREPORT Presence and version of the five ecosystem toolboxes and MICE.
%
%   deps = NonGravForces.dependencyReport
%   deps = NonGravForces.dependencyReport('Verbose', false)
%
%   Measured, never declared (rule R3): each version is obtained by calling
%   the dependency's own version function. Absence WARNS and is reported; it
%   never errors, because a library that refuses to load is not protecting
%   the user (rule R5). Consumers that need a dependency call
%   NonGravForces.fail("<unit>", "depMissing", ...) at the point of use.
%
%   THE MINIMUM IS COMPARED over the components the MINIMUM states -- "2.1" asks nothing
%   about a patch, a minimum such as "1.0.1" would -- and the outcome is reported in
%   .belowMinimum. runTest_NonGravForces refuses on it; this unit only reports. A version that is not a
%   dotted number cannot be ordered and is never called too old: MICE answers
%   CSPICE_N0067, so its .comparable is false and its minimum is documentation.
%   Changed 2026-09-17: before, the minimum was printed and compared with nothing.
%
% NAME-VALUE ARGUMENTS
%   Verbose   1x1  logical  -  Print a table (default true).
%   FileID    1x1  double   -  File identifier from fopen the table also goes to; -1 (default) none
%                              (ci-admin R8, NonGravForces.internal.logbook).
%   ShowOnScreen 1x1 logical -  Print the table on screen (default true).
%
% OUTPUT ARGUMENTS
%   Name     Size   Type   Units  Description
%   ----     ----   ----   -----  -----------
%   deps     1x6    struct -      One element each for referenceSystem, gracefoReading
%                                 (required), gjToolbox, timeSeriesPreparation, lsqvce
%                                 and mice (optional), in that order:
%                                 .name .required (logical) .present (logical)
%                                 .version (string, "" if absent) .minimum
%                                 (string) .comparable (logical: the two are dotted
%                                 numbers and can be ordered) .belowMinimum (logical:
%                                 present, comparable and older than .minimum)
%                                 .setup (string: setup function) .role (string)
%
% ACCURACY
%   Not applicable: versions are read, not computed. A version that is not a dotted
%   number (MICE's CSPICE_N0067) is reported with .comparable false.
%
% ERRORS
%   None. Warning NonGravForces:dependencyReport:depMissing per absent
%   REQUIRED dependency (an absent optional one is only reported).
%
% REFERENCES
%   astrobayer/ci-actions VERSIONING.md (MAJOR.MINOR minimums); HANDOVER O-25 and Part I
%   (the history of every minimum).
%
% EXAMPLE
%   d = NonGravForces.dependencyReport('Verbose', false); [d.present]
%
% See also setup_NonGravForces, runTest_NonGravForces.
%
% KEYWORDS dependencies versions ecosystem
% Created 2026-08-27 by Claude Fable 5 (Anthropic); 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments (Repeating)
    varargin
end
options = NonGravForces.internal.optionsEntry("dependencyReport", string.empty, varargin);
say = @(varargin) NonGravForces.internal.logbook(sprintf(varargin{:}), ...
    options.FileID, options.ShowOnScreen);                 % R8
spec = { ...
% referenceSystem 9.0: the unified setup setup_referenceSystem (runTest_NonGravForces calls it) and
% downloadData's required DataPool (2.0.0); 8.0's manifest column State; 7.0's j2000NanosecondsToEpoch /
% epochTo "j2000Nanoseconds" (app.calibrate, app.attributeRevolutions) and interpolateQuaternions' output order.
  "referenceSystem", true,  "9.0", "setup_referenceSystem", "time, frames, ephemerides, attitude kinematics", @() string(referenceSystem.toolboxVersion().version); ...
% gracefoReading 4.0: the unified setup setup_gracefoReading (runTest_NonGravForces calls it) and the
% absolute paths of its readers (2.0.0); 3.0's poolFiles:missingArchive and checkQuaternionNorm's
% stats.numRecords; poolFiles itself (2.2) and readGroopsInstrument on real GROOPS output (1.1).
  "gracefoReading",  true,  "4.0", "setup_gracefoReading",  "GRACE-FO Level-1B and GROOPS instrument reading",                        @() string(gracefoReading.version()); ...
% gjToolbox 0.14, OPTIONAL (app.DynamicsSource subclasses gjToolbox.DynamicsSource; the buildMex target rhs
% compiles against its gj_native.h; runTest_NonGravForces requires it): the unified setup setup_odeSuite
% (0.14, 2.0.0); native arcs across the declared 3-hour restarts (0.11, D-302) and the native gradient's ABI (0.4).
% versionInfo().Version is the version; versionInfo("string") is a sentence.
  "gjToolbox",       false, "0.14", "setup_odeSuite",       "orbit integration; app.DynamicsSource and the rhs MEX", @() string(gjToolbox.versionInfo().Version); ...
% timeSeriesPreparation 3.0, OPTIONAL (sensor.Electrostatic's default CRN kernel, the qc stage, the ACH1B preset;
% runTest_NonGravForces requires it): the unified setup setup_timeSeriesPreparation (3.0, 2.0.0); the ACH1B preset
% (1.5). It has no version function: the "% Version" line of its Contents.m, as its setup reads it.
  "timeSeriesPreparation", false, "3.0", "setup_timeSeriesPreparation", "CRN kernel (sensor.Electrostatic, N-04); qc and the event table (N-01)", @() localTspVersion(); ...
% lsqvce 9.0, OPTIONAL (app.fitCalibration solves through lsqvce.fit; runTest_NonGravForces requires it): the
% unified setup setup_lsqvce (9.0, 2.0.0); Options.NoiseEstimation, which 'Noise' "estimate" sets (8.0), and
% lsqvce.TaskDefinition (7.0).
  "lsqvce",          false, "9.0",  "setup_lsqvce", "least squares: app.fitCalibration (N-02b)", @() string(lsqvce.util.toolboxVersion()); ...
% MICE, OPTIONAL and not a repository (NAIF's platform MEX, managed per site; "on the MATLAB path" is the
% instruction): Sun.Source rs.de440. Its version CSPICE_N0067 is not a dotted number, so the minimum is
% documentation. cspice_tkvrsn takes a CHAR: with a string it throws and MICE would read as absent.
  "mice",            false, "N0067", "(on the MATLAB path)", "SPICE kernels for Sun.Source rs.de440", @() string(cspice_tkvrsn('TOOLKIT'))};
n = size(spec,1);
deps = repmat(struct('name',"",'required',false,'present',false,'version',"",'minimum',"", ...
    'comparable',false,'belowMinimum',false,'setup',"",'role',""), 1, n);
for k = 1:n
    deps(k).name = spec{k,1}; deps(k).required = spec{k,2}; deps(k).minimum = spec{k,3};
    deps(k).setup = spec{k,4}; deps(k).role = spec{k,5};
    % exist() does not resolve package functions (finding V-9); probe by calling.
    try
        v = spec{k,6}();
        deps(k).present = true;
        deps(k).version = string(v);
    catch
        deps(k).present = false;
        if deps(k).required
            warning("NonGravForces:dependencyReport:depMissing", ...
                "%s not reachable -> run %s from its own folder first", deps(k).name, deps(k).setup);
        end
    end
    % The minimum is compared here and judged by runTest_NonGravForces (this unit reports, never refuses: R5). A version
    % that is not a dotted number (MICE's CSPICE_N0067) is reported as not comparable, never as too old.
    if deps(k).present
        [deps(k).comparable, deps(k).belowMinimum] = localBelowMinimum(deps(k).version, deps(k).minimum);
    end
end
if options.Verbose
    say('%-18s %-9s %-9s %-12s %-9s %s\n','dependency','required','present','version','minimum','role');
    for k = 1:n
        minShown = deps(k).minimum;
        if deps(k).present && ~deps(k).comparable
            minShown = minShown + "*";     % not orderable; the star says the column is documentation
        elseif deps(k).belowMinimum
            minShown = minShown + " BELOW";
        end
        say('%-18s %-9s %-9s %-12s %-9s %s\n', deps(k).name, string(deps(k).required), ...
            string(deps(k).present), deps(k).version, minShown, deps(k).role);
    end
end
end

function [comparable, below] = localBelowMinimum(version, minimum)
%LOCALBELOWMINIMUM Order two dotted versions over the components the MINIMUM states.
%   The minimum is the shorter statement and decides the precision of the question: "2.1" asks
%   about major and minor and says nothing about the patch, so 2.1.216 satisfies it; a minimum of
%   "1.0.1" does ask about the patch. A version that is not a dotted number at all -- MICE's
%   CSPICE_N0067 -- is not comparable, and this says so rather than inventing an order (R3).
comparable = false;
below = false;
vParts = str2double(split(string(version), "."));
mParts = str2double(split(string(minimum), "."));
if any(isnan(vParts)) || any(isnan(mParts)) || isempty(vParts) || isempty(mParts)
    return                                      % not orderable; comparable stays false
end
comparable = true;
nCompare = numel(mParts);
vParts(end+1:nCompare) = 0;                     % "2" against a minimum of "2.1" is 2.0
for i = 1:nCompare
    if vParts(i) < mParts(i)
        below = true;
        return
    elseif vParts(i) > mParts(i)
        return
    end
end
end

function v = localTspVersion()
%LOCALTSPVERSION The "% Version X.Y.Z" line of timeSeriesPreparation's Contents.m, which its setup reads.
%   Throws NonGravForces:dependencyReport:depMissing when the package does not resolve or carries no
%   version line; the caller catches it and reports the dependency absent (it never reaches a user).
f = which('timeSeriesPreparation.crnKernel');
if isempty(f)
    NonGravForces.fail("dependencyReport", "depMissing", ...
        "timeSeriesPreparation does not resolve -> run setup_timeSeriesPreparation");
end
tok = regexp(fileread(fullfile(fileparts(f), 'Contents.m')), '% Version (\d+\.\d+\.\d+)', 'tokens', 'once');
if isempty(tok)
    NonGravForces.fail("dependencyReport", "depMissing", ...
        "timeSeriesPreparation's Contents.m carries no version line -> reinstall timeSeriesPreparation");
end
v = string(tok{1});
end
