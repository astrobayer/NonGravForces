function deps = dependencyReport(options)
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
%   .belowMinimum. ciGate refuses on it; this unit only reports. A version that is not a
%   dotted number cannot be ordered and is never called too old: MICE answers
%   CSPICE_N0067, so its .comparable is false and its minimum is documentation.
%   Changed 2026-09-17: before, the minimum was printed and compared with nothing.
%
% NAME-VALUE ARGUMENTS
%   Verbose   1x1  logical  -  Print a table (default true).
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
% See also setupNonGravForces.
%
% KEYWORDS dependencies versions ecosystem
% Created 2026-08-27 by Claude Fable 5 (Anthropic).
arguments
    options.Verbose (1,1) logical = true
end
% One row per dependency: name, required, MINIMUM (MAJOR.MINOR, astrobayer/ci-actions VERSIONING.md), setup,
% role, version probe. The comment above each row states why the minimum is what it is; the history of every
% minimum is in HANDOVER Part I.
spec = { ...
% referenceSystem 8.0: downloadData's manifest column State and dataPool (NonGravForces.downloadData, the EXAMPLE
% of io.readGNV1B); 7.0's j2000NanosecondsToEpoch / epochTo "j2000Nanoseconds" (app.calibrate,
% app.attributeRevolutions) and interpolateQuaternions' output order (geom.AttitudeProvider.at).
  "referenceSystem", true,  "8.0", "setupReferenceSystem", "time, frames, ephemerides, attitude kinematics", @() string(referenceSystem.toolboxVersion().version); ...
% gracefoReading 3.0: poolFiles:missingArchive (the month tools, tNgfDataPool), checkQuaternionNorm's
% stats.numRecords (io.readSCA1B), poolFiles itself (2.2) and readGroopsInstrument on real GROOPS output (1.1).
  "gracefoReading",  true,  "3.0", "setupGraceFOReading",  "GRACE-FO Level-1B and GROOPS instrument reading",                        @() string(gracefoReading.version()); ...
% gjToolbox 0.11, OPTIONAL (app.DynamicsSource subclasses gjToolbox.DynamicsSource; the buildMex target rhs
% compiles against its csrc/gj_native.h; ciGate requires it): native arcs across the declared 3-hour restarts
% (D-302) and the native gradient's ABI (0.4). versionInfo().Version is the version; versionInfo("string") is a sentence.
  "gjToolbox",       false, "0.11", "gjToolboxSetup",       "orbit integration; app.DynamicsSource and the rhs MEX", @() string(gjToolbox.versionInfo().Version); ...
% timeSeriesPreparation 1.5, OPTIONAL (sensor.Electrostatic's default CRN kernel, the qc stage, the ACH1B preset;
% ciGate requires it). It has no version function: the "% Version" line of its Contents.m, as its setup reads it.
  "timeSeriesPreparation", false, "1.5", "setupTimeSeriesPreparation", "CRN kernel (sensor.Electrostatic, N-04); qc and the event table (N-01)", @() localTspVersion(); ...
% lsqvce 8.0, OPTIONAL (app.fitCalibration solves through lsqvce.fit; ciGate requires it): Options.NoiseEstimation,
% which 'Noise' "estimate" sets, and lsqvce.TaskDefinition (7.0).
  "lsqvce",          false, "8.0",  "lsqvce_setup", "least squares: app.fitCalibration (N-02b)", @() string(lsqvce.util.toolboxVersion()); ...
% MICE, OPTIONAL and not a repository (NAIF's platform MEX, managed per site; "on the MATLAB path" is the
% instruction): sun.source rs.de440. Its version CSPICE_N0067 is not a dotted number, so the minimum is
% documentation. cspice_tkvrsn takes a CHAR: with a string it throws and MICE would read as absent.
  "mice",            false, "N0067", "(on the MATLAB path)", "SPICE kernels for sun.source rs.de440", @() string(cspice_tkvrsn('TOOLKIT'))};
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
    % The minimum is compared here and judged by ciGate (this unit reports, never refuses: R5). A version
    % that is not a dotted number (MICE's CSPICE_N0067) is reported as not comparable, never as too old.
    if deps(k).present
        [deps(k).comparable, deps(k).belowMinimum] = localBelowMinimum(deps(k).version, deps(k).minimum);
    end
end
if options.Verbose
    fprintf('%-18s %-9s %-9s %-12s %-9s %s\n','dependency','required','present','version','minimum','role');
    for k = 1:n
        minShown = deps(k).minimum;
        if deps(k).present && ~deps(k).comparable
            minShown = minShown + "*";     % not orderable; the star says the column is documentation
        elseif deps(k).belowMinimum
            minShown = minShown + " BELOW";
        end
        fprintf('%-18s %-9s %-9s %-12s %-9s %s\n', deps(k).name, string(deps(k).required), ...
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
        "timeSeriesPreparation does not resolve -> run setupTimeSeriesPreparation");
end
tok = regexp(fileread(fullfile(fileparts(f), 'Contents.m')), '% Version (\d+\.\d+\.\d+)', 'tokens', 'once');
if isempty(tok)
    NonGravForces.fail("dependencyReport", "depMissing", ...
        "timeSeriesPreparation's Contents.m carries no version line -> reinstall timeSeriesPreparation");
end
v = string(tok{1});
end
