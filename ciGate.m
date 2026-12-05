function ciGate(options)
%CIGATE The ONE CI entry point for NonGravForces: install dependencies, run the suite, judge.
%
%   ciGate                       % what .github/workflows/ci.yml runs
%   ciGate('DependencyRoot', p)  % folder holding referenceSystem/, gracefoReading/, odeSuite/,
%                                % timeSeriesPreparation/ and lsqvce/
%
%   Usable locally as a postflight: matlab -batch ciGate. It is never a bare
%   runNgfTests call: runNgfTests RETURNS a result and errors only with
%   'Strict'; the verdict is made here, in one place, and a red run raises so
%   that matlab -batch exits non-zero.
%
% NAME-VALUE ARGUMENTS
%   DependencyRoot  1x1 string  Folder that contains referenceSystem/,
%                               gracefoReading/, odeSuite/,
%                               timeSeriesPreparation/ and lsqvce/ as siblings.
%                               Default: the parent of this repository, which
%                               is the CI checkout layout and the owner's
%                               local layout.
%   Tier            1x1 string  The test tier (runNgfTests): "fast" (default,
%                               what CI runs on every pull request: committed
%                               data only), "speed" (the speed and extended
%                               tags), "realdata" (reads the pool, skips what
%                               is absent) or "all". CI's manual run takes it as
%                               the workflow_dispatch input 'tier'.
%
% ERRORS
%   NonGravForces:ciGate:depMissing   a required dependency setup was not found, MICE is absent,
%                                     gjToolbox's stepper did not build or stayed stale, or a MEX target did not
%                                     (its model source not in <pool>/ModelSources or NGF_*)
%   NonGravForces:ciGate:red          the gate is not GREEN; message lists why
%   NonGravForces:buildMex:*          no compiler / missing sources (O-14)
%
% WARNINGS
%   NonGravForces:ciGate:pathNotRestored  a dependency setup rewrote the saved MATLAB path and this
%       gate could not put it back. The run is still valid -- the code was measured -- but the
%       machine's saved path is not what it was (O-43).
%
% KEYWORDS ci gate
% Created 2026-08-27 by Claude Fable 5 (Anthropic); tiers and no fetch 2026-11-30 by Claude Opus 5.5 (Anthropic).
arguments
    options.DependencyRoot (1,1) string = string(fileparts(fileparts(mfilename('fullpath'))))
    options.Tier (1,1) string {mustBeMember(options.Tier, ["fast","speed","realdata","all"])} = "fast"
end
here = fileparts(mfilename('fullpath'));
% odeSuite is OPTIONAL for the toolbox (NonGravForces computes forces without an integrator)
% and REQUIRED for the gate: since LP-C WP-C9 the app layer serves gjToolbox's frozen interface
% and the rhs MEX compiles against its csrc/gj_native.h, so a gate without it would leave
% app.DynamicsSource and the whole native evaluator unrun and still report GREEN.
% timeSeriesPreparation and lsqvce joined with O-45 (2026-10-14): the first owns the CRN kernel
% sensor.Electrostatic filters with by default (N-04) and, after N-01, the qc stage; the second is
% the estimator app.fitCalibration declares against (N-02b), and app.calibrate through it. Both are required by the gate for the same
% reason as odeSuite: without them the units that call them would go unrun and the gate stay green.
deps = ["referenceSystem/setupReferenceSystem.m", "gracefoReading/setupGraceFOReading.m", ...
        "odeSuite/gjToolboxSetup.m", "timeSeriesPreparation/setupTimeSeriesPreparation.m", ...
        "lsqvce/lsqvce_setup.m"];
% THE GATE LEAVES THE MACHINE AS IT FOUND IT (O-43). Dependency setups call `savepath`, so running
% this gate REWROTE the developer's saved MATLAB path -- on 2026-09-17 a bare run replaced the saved
% referenceSystem entry with a scratchpad clone that a later session would delete. The saved path is
% snapshotted here and restored below: the SESSION path keeps everything the suite needs, and the
% machine keeps what it had. On the CI runner the workspace is disposable and this is a no-op, so
% the rehearsal and the runner still execute the same code, which is what makes it a rehearsal.
%
% This is NOT the fix O-43's re-entry condition imagined ("pass 'Save', false where the dependency
% supports it"): `setupGraceFOReading()` takes NO arguments and calls `savepath` unconditionally, so
% a per-dependency opt-out could never have covered all of them (lsqvce_setup saves the path too). Restoring the file covers every
% setup, including one that cannot be told, and couples this gate to none of their signatures.
pathdefFile = which('pathdef.m');
pathdefBefore = '';
if ~isempty(pathdefFile) && isfile(pathdefFile)
    pathdefBefore = fileread(pathdefFile);
end
for k = 1:numel(deps)
    f = fullfile(options.DependencyRoot, deps(k));
    if ~isfile(f)
        error("NonGravForces:ciGate:depMissing", "%s not found -> check out the dependency next to this repository", f);
    end
    run(f);
end
cd(here);
if ~isempty(pathdefBefore)
    try
        if ~isequal(fileread(pathdefFile), pathdefBefore)
            fid = fopen(pathdefFile, 'w');
            closer = onCleanup(@() fclose(fid));
            fwrite(fid, pathdefBefore, 'char');
            clear closer
            fprintf("ciGate: restored the saved MATLAB path, which a dependency setup rewrote\n");
        end
    catch err
        % Reporting beats failing: a gate that cannot restore a path has still measured the code,
        % and the developer needs to know rather than to lose the run.
        warning("NonGravForces:ciGate:pathNotRestored", ...
            "a dependency setup rewrote the saved MATLAB path and it could not be restored (%s) -> check `pathdef.m` and re-save the path you want", err.message);
    end
end
% MICE, for the same reason and with the same rule as gjToolbox: optional for the toolbox,
% required by the gate that evaluates sun.source rs.de440, the precise preset's OWN DEFAULT -- the
% realdata tier (tNgfEnv/radiationSourcesDe440Reference, tNgfIntegration/DynamicsSourceReference,
% 1.0.0). The fast tier never reads the kernel, so it does not require MICE either.
if ismember(options.Tier, ["realdata" "all"])
    if exist('cspice_tkvrsn', 'file') == 0
        error("NonGravForces:ciGate:depMissing", ...
            "NAIF MICE is not on the MATLAB path -> the realdata tier evaluates sun.source rs.de440, the precise preset's default, and cannot without it; install MICE or add it to the path");
    end
    fprintf("ciGate: MICE %s\n", string(cspice_tkvrsn('TOOLKIT')));
end
% gjToolbox's NATIVE STEPPING KERNEL is an optional build of that toolbox, and this gate asserts
% through it: tNgfIntegration propagates one arc on Binding "native" and requires it to agree with
% the vectorized binding. A fresh CI checkout carries no gj_stepper (the binary is not committed,
% rightly), so the gate builds it -- with the DEPENDENCY'S OWN build task, never a recipe copied
% here (R1), which also smoke-tests the gateway it just built. The owner's host usually has it
% already and this is then a no-op.
% "available" says only that a binary EXISTS. Since gjToolbox 0.11.0 (D-302) the stepper's "run" takes the
% breakpoint sides as a seventh argument and a kernel built from older csrc refuses it (gjToolbox:native:usage);
% gjToolboxSetup rebuilds a stale one but only WARNS when that fails. So the gate also asks the dependency's
% own staleness test (gjToolboxBuild.mexState, D-241: the gateway older than a csrc source) and rebuilds.
odeRoot = char(fullfile(options.DependencyRoot, "odeSuite"));
if ~gjToolbox.nativeStepper("available") || gjToolboxBuild.mexState(odeRoot).Stale
    fprintf("ciGate: building gjToolbox's native stepping kernel in %s\n", odeRoot);
    back = pwd;
    try
        cd(odeRoot);
        buildtool("mex");
        cd(back);
    catch err
        cd(back);
        rethrow(err);
    end
    if ~gjToolbox.nativeStepper("available") || gjToolboxBuild.mexState(odeRoot).Stale
        error("NonGravForces:ciGate:depMissing", ...
            "gjToolbox's native stepping kernel is still missing or older than its csrc after buildtool mex in %s -> the native binding cannot be gated without a current one", odeRoot);
    end
end
% NOTHING IS FETCHED (1.0.0, the plan of 2026-11-29): the fast tier reads only committed excerpts. The
% four model sources are code the gate must compile; their licences forbid committing them, so the
% runner holds them in <pool>/ModelSources/<id> (or names them by NGF_*), and buildMex below refuses
% when one is absent. Setup's data catalogue is printed for the log; a missing product is not a failure.
info = setupNonGravForces('Verbose', true, 'Build', "never", 'Save', false);   % ciGate builds below; a gate never writes pathdef.m or the pool preference
mexReport = NonGravForces.buildMex();          % O-14: a runner without a compiler turns the gate red here, by design
for m = 1:numel(mexReport)                     % one element per target (nrlmsise00, nrlmsis21, hwm14, dtm2020, rhs, kernel)
    fprintf("ciGate: MEX %s (%s) present=%d, built with %s\n", mexReport(m).file, mexReport(m).target, ...
        mexReport(m).upToDate, mexReport(m).compiler);
    if strlength(mexReport(m).message) > 0, fprintf("ciGate:   %s\n", mexReport(m).message); end
end
% buildMex REPORTS an unbuildable rhs instead of raising, so that a user without gjToolbox still
% gets the other four. The gate is the place where that report becomes a verdict.
notBuilt = [mexReport(~[mexReport.upToDate]).target];
if ~isempty(notBuilt)
    error("NonGravForces:ciGate:depMissing", "the MEX target(s) %s did not build -> read the table above", strjoin(notBuilt, ", "));
end
req = info.dependencies([info.dependencies.required]);
if ~all([req.present])
    error("NonGravForces:ciGate:depMissing", "a required dependency did not answer after its setup -> read the table above");
end
% AND THE MINIMUM IS A VERDICT HERE. dependencyReport measures .belowMinimum and never
% refuses (R5); the gate is where a report becomes a judgement, as it is for buildMex and for
% the fetches above. The column was printed and read by nothing from 2026-08-27 to
% 2026-09-17, which is exactly as much protection as not having it (O-25).
old = info.dependencies([info.dependencies.belowMinimum]);
if ~isempty(old)
    error("NonGravForces:ciGate:depMissing", "%s -> install at least the declared minimum", ...
        strjoin(compose("%s %s is below the declared minimum %s", [old.name], [old.version], [old.minimum]), "; "));
end
r = runNgfTests('Tier', options.Tier, 'Strict', false);
reasons = strings(0, 1);
if r.failed > 0,     reasons(end+1) = sprintf("%d failed", r.failed); end
% A realdata test skips by assumption when its pool file is absent (the plan, D5); everywhere else an
% incomplete test is red.
if r.incomplete > 0 && options.Tier ~= "realdata", reasons(end+1) = sprintf("%d incomplete", r.incomplete); end
short = r.audit(~r.audit.complete, :);          % an exemption for one category never excuses another
if ~isempty(short), reasons(end+1) = "category audit shortfall: " + strjoin(short.unit, ", "); end
if ~isfile(r.logFile), reasons(end+1) = string(r.logFile) + " was not written"; end
if r.passed == 0,    reasons(end+1) = "no test passed (suite not discovered?)"; end
fprintf("ciGate: tier %s, %d passed, %d failed, %d incomplete, %d exempt units, GATE %s\n", ...
    options.Tier, r.passed, r.failed, r.incomplete, nnz(r.audit.exempt), string(isempty(reasons)));
if ~isempty(reasons)
    error("NonGravForces:ciGate:red", "gate is RED -> %s", strjoin(reasons, "; "));
end
end
