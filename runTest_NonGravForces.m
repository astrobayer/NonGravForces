function result = runTest_NonGravForces(varargin)
%RUNTEST_NONGRAVFORCES The one test entry point: dependencies, MEX build, a tier of the suite, the verdict.
%
%   runTest_NonGravForces                                % the fast tier, what every pull request runs
%   runTest_NonGravForces("fast", 'DataPool', "E:\DATAPOOL")
%   runTest_NonGravForces("deep", 'DataPool', "E:\DATAPOOL")   % everything, the pool's data included
%   result = runTest_NonGravForces("deep", 'DependencyRoot', "C:\work")
%   matlab -batch "runTest_NonGravForces('fast', 'Exit', true)"
%
%   THE TEST ENTRY POINT OF EVERY ASTROBAYER TOOLBOX (2.0.0; ci-admin docs/SETUP_TEST_DATA.md, CI_GUIDE
%   D-28). It replaces ciGate, and CI calls it. In one MATLAB session it
%     1. remembers the MATLAB path, the saved pathdef.m and DATAPOOL, and puts all three back at the
%        end, also after an error: the machine is left as it was found (O-43);
%     2. runs the setup of each dependency from its sibling checkout below 'DependencyRoot', with
%        Save false: referenceSystem, gracefoReading, odeSuite (gjToolbox), timeSeriesPreparation and
%        lsqvce (setup_<repo>.m each; the gate needs all five, the toolbox only the first two);
%     3. builds gjToolbox's native stepping kernel when it is missing or stale (odeSuite's own
%        buildtool mex), and requires NAIF MICE for the deep tier (Sun.Source rs.de440);
%     4. runs setup_NonGravForces (Save false, nothing built) and then NonGravForces.buildMex with
%        'DataPool', which compiles the four model sources from <DataPool>/ModelSources/<id>; every
%        target must build and the dependencies must meet their minimums;
%     5. hides DATAPOOL for the fast tier (also on the parallel workers), or sets it to 'DataPool'
%        for the deep tier, and runs the tier through tests/runNgfTests;
%     6. judges: no failure, no incomplete test except a realdata test whose pool file is absent,
%        no unit short of a test category, the run log written; otherwise it raises (or, with
%        'Exit', ends MATLAB with status 1).
%
%   THE MODEL SOURCES ARE CODE, NOT DATA: their licences keep them out of this repository, so even
%   the fast tier needs the pool that holds <pool>/ModelSources/<id> - to BUILD the gateways and to
%   read the models' own oracles beside the sources (NRLMSISE-00's DOCUMENTATION, NRLMSIS 2.1's test
%   tables). That folder reaches the tests only as runNgfTests' 'ModelPool' (NgfTestCase.modelPool);
%   the fast tests never see DATAPOOL. 'DataPool' names it; without it the folder DATAPOOL names is
%   used for the build (the entry point and CI may read the variable, the toolbox never does).
%
% INPUT ARGUMENTS
%   Name  Size  Type    Units  Description
%   ----  ----  ----    -----  -----------
%   tier  1x1   string  -      "fast" (default): every test without the tags speed, deep and
%                              realdata - committed data only, every pull request. "deep": every
%                              test (runNgfTests' tier "all"): the fast tier plus the timing ratios
%                              and the deep studies (tutorials, demos, benchmark, Monte-Carlo sets)
%                              and the realdata tests, which read the pool and are filtered
%                              (incomplete, with instructions) when their files are absent. Given
%                              first when name-value pairs follow, or left out.
%
% NAME-VALUE ARGUMENTS
%   Name            Size  Type     Units  Description
%   ----            ----  ----     -----  -----------
%   DataPool        1x1   string   -      Absolute path of the data pool (an existing folder). Default
%                                         "": the folder DATAPOOL names, or none. Used for the MEX build
%                                         in both tiers; the deep tier also hands it to the tests as
%                                         DATAPOOL for the run.
%   DependencyRoot  1x1   string   -      Absolute folder holding the sibling checkouts referenceSystem/,
%                                         gracefoReading/, odeSuite/, timeSeriesPreparation/ and lsqvce/.
%                                         Default: the parent of this repository (CI's layout and the
%                                         owner's).
%   Parallel        logical        -      [] (default): runNgfTests runs on a pool of workers where the
%                                         Parallel Computing Toolbox is licensed; true insists; false is
%                                         serial.
%   Name            1x1   string   -      Test-class pattern (default "tNgf*"), for a developer's subset.
%   Exit            1x1   logical  -      End MATLAB with status 0 (green) or 1 (red or an error)
%                                         instead of returning or raising, for matlab -batch (default
%                                         false).
%   FileID          1x1   double   -      File identifier from fopen the printed lines also go to; -1
%                                         (default) none (ci-admin R8, NonGravForces.internal.logbook).
%   ShowOnScreen    1x1   logical  -      Print the lines on screen (default true).
%
% OUTPUT ARGUMENTS
%   Name    Size  Type    Units  Description
%   ----    ----  ----    -----  -----------
%   result  1x1   struct  -      runNgfTests' result (.tier .passed .failed .incomplete
%                                .incompleteOther .green .records .audit .logFile ...), plus .entryTier
%                                ("fast"|"deep"), .dataPool (the pool used, "" for none), .mex
%                                (buildMex's report) and .dependencies (dependencyReport's); returned
%                                when the run is green.
%
% ACCURACY
%   Not applicable: a test runner. The counts it prints are the TestResult array's.
%
% ERRORS
%   NonGravForces:runTest_NonGravForces:inputTier          an odd argument that is not "fast" or "deep"
%   NonGravForces:runTest_NonGravForces:inputPathNotAbsolute  'DataPool' or 'DependencyRoot' not absolute
%   NonGravForces:runTest_NonGravForces:dataNoSuchFolder   'DataPool' is not an existing folder
%   NonGravForces:runTest_NonGravForces:depMissing         a dependency's setup_<repo>.m is not below
%                                                         'DependencyRoot', a required dependency did not
%                                                         answer or is below its minimum, MICE is absent
%                                                         (deep), gjToolbox's stepper did not build, or a
%                                                         MEX target did not build (its model source not
%                                                         in <DataPool>/ModelSources/<id>)
%   NonGravForces:runTest_NonGravForces:red                the run is not green; the message says why
%   NonGravForces:buildMex:*                               no compiler, a source that cannot be read
%   (each dependency's setup errors propagate unwrapped)
%
% WARNINGS
%   NonGravForces:runTest_NonGravForces:pathNotRestored  a dependency setup rewrote pathdef.m and it
%                                                       could not be put back
%
% REFERENCES
%   docs/DATA_POOL.md section 5 and 6; ci-admin docs/SETUP_TEST_DATA.md and CI_GUIDE D-27, D-28;
%   HANDOVER Part I (2026-12-11).
%
% EXAMPLE
%   r = runTest_NonGravForces("fast", 'DataPool', "E:\DATAPOOL");
%   [r.passed r.failed r.incomplete]
%
% See also setup_NonGravForces, runNgfTests, NonGravForces.buildMex, NonGravForces.dependencyReport.
%
% KEYWORDS test entry point tiers fast deep gate verdict CI
% Created 2026-08-27 by Claude Fable 5 (Anthropic) as ciGate; tiers 2026-11-30 by Claude Opus 5.5 (Anthropic);
% the unified test entry point runTest_NonGravForces (2.0.0) 2026-12-11 by Claude Opus 5.5 (Anthropic).
unit = "runTest_NonGravForces";
tier = "fast";
args = varargin;
if mod(numel(args), 2) == 1
    tier = string(args{1});
    args = args(2:end);
    if ~(isscalar(tier) && any(tier == ["fast" "deep"]))
        NonGravForces.fail(unit, "inputTier", "the tier must be ""fast"" or ""deep"", got %s -> runTest_NonGravForces(""fast"") or (""deep"")", strjoin(tier, " "));
    end
end
options = localOptions(args{:});
say = @(varargin) NonGravForces.internal.logbook(sprintf(varargin{:}), ...
    options.FileID, options.ShowOnScreen);                 % R8
if options.Exit
    try
        result = localRun(unit, tier, options);
        exit(0);
    catch err
        say("%s\n%s\n", err.identifier, err.message);
        exit(1);
    end
end
result = localRun(unit, tier, options);
end

function options = localOptions(options)
%LOCALOPTIONS The name-value options, after the optional tier.
arguments
    options.DataPool (1,1) string = ""
    options.DependencyRoot (1,1) string = string(fileparts(fileparts(mfilename('fullpath'))))
    options.Parallel logical {mustBeScalarOrEmpty} = logical.empty
    options.Name (1,1) string = "tNgf*"
    options.Exit (1,1) logical = false
    options.FileID (1,1) double {mustBeInteger} = -1
    options.ShowOnScreen (1,1) logical = true
end
end

function result = localRun(unit, tier, options)
%LOCALRUN Steps 1-6 of the help; every change to the session is undone on return.
say = @(varargin) NonGravForces.internal.logbook(sprintf(varargin{:}), ...
    options.FileID, options.ShowOnScreen);                 % R8
here = string(fileparts(mfilename('fullpath')));
NonGravForces.absolutePath(options.DependencyRoot, unit, "DependencyRoot");
% 1. what is put back on return, also after an error
pathBefore = path;
restorePath = onCleanup(@() path(pathBefore)); %#ok<NASGU> restored on return
pathdefFile = which('pathdef.m');
pathdefBefore = '';
if ~isempty(pathdefFile) && isfile(pathdefFile)
    pathdefBefore = fileread(pathdefFile);
end
restorePathdef = onCleanup(@() localRestorePathdef(pathdefFile, pathdefBefore, options)); %#ok<NASGU>
poolBefore = string(getenv("DATAPOOL"));
hadPool = isenv("DATAPOOL");
restorePool = onCleanup(@() localSetPool(hadPool, poolBefore)); %#ok<NASGU>
% the pool for the build (and the deep tier's tests): 'DataPool', else what DATAPOOL names
pool = options.DataPool;
if strlength(pool) > 0
    NonGravForces.absolutePath(pool, unit, "DataPool");
    if ~isfolder(pool)
        NonGravForces.fail(unit, "dataNoSuchFolder", "the data pool %s does not exist -> give an existing folder", pool);
    end
else
    pool = strtrim(poolBefore);
end
% 2. the dependencies, each by its own setup, Save false
deps = struct('repo', {"referenceSystem", "gracefoReading", "odeSuite", "timeSeriesPreparation", "lsqvce"}, ...
    'args', {{'Save', false, 'Verbose', false}, {'Save', false}, {'Save', false, 'Verbose', false, 'RegisterDocs', false}, ...
             {'Save', false, 'Verbose', false}, {"install", 'Save', false, 'Docs', false}});
for d = deps
    folder = fullfile(options.DependencyRoot, d.repo);
    file = fullfile(folder, "setup_" + d.repo + ".m");
    if ~isfile(file)
        NonGravForces.fail(unit, "depMissing", "%s not found -> check out astrobayer/%s next to this repository (or pass 'DependencyRoot')", file, d.repo);
    end
    addpath(folder);
    say("runTest_NonGravForces: setup_%s from %s\n", d.repo, folder);
    feval("setup_" + d.repo, d.args{:});
end
addpath(here, fullfile(here, "tests"));
cd(here);
% 3. MICE (deep) and gjToolbox's native stepper
if tier == "deep"
    if exist('cspice_tkvrsn', 'file') == 0
        NonGravForces.fail(unit, "depMissing", "NAIF MICE is not on the MATLAB path -> the deep tier evaluates Sun.Source rs.de440, the precise preset's default; install MICE or add it to the path");
    end
    say("runTest_NonGravForces: MICE %s\n", string(cspice_tkvrsn('TOOLKIT')));
end
odeRoot = char(fullfile(options.DependencyRoot, "odeSuite"));
if ~gjToolbox.nativeStepper("available") || gjToolboxBuild.mexState(odeRoot).Stale
    say("runTest_NonGravForces: building gjToolbox's native stepping kernel in %s\n", odeRoot);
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
        NonGravForces.fail(unit, "depMissing", "gjToolbox's native stepping kernel is still missing or older than its C sources after buildtool mex in %s -> the native binding cannot be tested without a current one", odeRoot);
    end
end
% 4. this toolbox, its gateways and the dependencies' verdict
info = setup_NonGravForces('Verbose', true, 'Build', "never", 'Save', false, 'DataPool', pool);
addpath(fullfile(here, "tests"));                % the setup puts the toolbox on the path, not its tests
result.mex = NonGravForces.buildMex('DataPool', pool);
for m = result.mex
    say("runTest_NonGravForces: MEX %s (%s) current=%d, built with %s\n", m.file, m.target, m.upToDate, m.compiler);
    if strlength(m.message) > 0, say("runTest_NonGravForces:   %s\n", m.message); end
end
notBuilt = [result.mex(~[result.mex.upToDate]).target];
if ~isempty(notBuilt)
    NonGravForces.fail(unit, "depMissing", "the MEX target(s) %s did not build -> place their model sources in <DataPool>/ModelSources/<id> and pass 'DataPool' (the table above says why)", strjoin(notBuilt, ", "));
end
req = info.dependencies([info.dependencies.required]);
if ~all([req.present])
    NonGravForces.fail(unit, "depMissing", "a required dependency did not answer after its setup -> read the table above");
end
old = info.dependencies([info.dependencies.belowMinimum]);
if ~isempty(old)
    NonGravForces.fail(unit, "depMissing", "%s -> install at least the declared minimum", ...
        strjoin(compose("%s %s is below the declared minimum %s", [old.name], [old.version], [old.minimum]), "; "));
end
% 5. the tier: the fast tests never see DATAPOOL; the deep tests see the pool given
if tier == "fast"
    unsetenv("DATAPOOL");
elseif strlength(options.DataPool) > 0
    setenv("DATAPOOL", options.DataPool);
end
engineTier = "fast";
if tier == "deep", engineTier = "all"; end
say("runTest_NonGravForces: tier %s, DATAPOOL ""%s"", model sources below ""%s""\n", tier, getenv("DATAPOOL"), pool);
r = runNgfTests('Tier', engineTier, 'Name', options.Name, 'Parallel', options.Parallel, 'Strict', false, 'ModelPool', pool);
% 6. the verdict
reasons = strings(0, 1);
if r.failed > 0, reasons(end+1) = sprintf("%d failed", r.failed); end
if ~isempty(r.incompleteOther), reasons(end+1) = sprintf("%d incomplete outside realdata (%s)", numel(r.incompleteOther), strjoin(r.incompleteOther, ", ")); end
short = r.audit(~r.audit.complete, :);          % an exemption for one category never excuses another
if ~isempty(short), reasons(end+1) = "category audit shortfall: " + strjoin(short.unit, ", "); end
if ~isfile(r.logFile), reasons(end+1) = string(r.logFile) + " was not written"; end
if r.passed == 0, reasons(end+1) = "no test passed (suite not discovered?)"; end
say("runTest_NonGravForces: tier %s, %d passed, %d failed, %d incomplete (%d realdata), %d exempt units, GREEN %s\n", ...
    tier, r.passed, r.failed, r.incomplete, r.incomplete - numel(r.incompleteOther), nnz(r.audit.exempt), string(isempty(reasons)));
if ~isempty(reasons)
    % "red" is a verdict, not a failure class of the taxonomy (fail's), so it is raised directly, as ciGate did
    error("NonGravForces:runTest_NonGravForces:red", "the run is RED -> %s", strjoin(reasons, "; "));
end
for f = string(fieldnames(r))'
    result.(f) = r.(f);
end
result.entryTier = tier;
result.dataPool = pool;
result.dependencies = info.dependencies;
end

function localSetPool(had, value)
%LOCALSETPOOL Put DATAPOOL back as it was before the run.
if had
    setenv("DATAPOOL", value);
else
    unsetenv("DATAPOOL");
end
end

function localRestorePathdef(file, before, options)
%LOCALRESTOREPATHDEF Put the saved path back if a dependency setup rewrote it (none should: Save false).
say = @(varargin) NonGravForces.internal.logbook(sprintf(varargin{:}), ...
    options.FileID, options.ShowOnScreen);                 % R8
if isempty(before)
    return
end
try
    if ~isequal(fileread(file), before)
        fid = fopen(file, 'w');
        closer = onCleanup(@() fclose(fid)); %#ok<NASGU>
        fwrite(fid, before, 'char');
        say("runTest_NonGravForces: restored the saved MATLAB path, which a dependency setup rewrote\n");
    end
catch err
    warning("NonGravForces:runTest_NonGravForces:pathNotRestored", ...
        "a dependency setup rewrote the saved MATLAB path and it could not be restored (%s) -> check pathdef.m and save the path you want", err.message);
end
end
