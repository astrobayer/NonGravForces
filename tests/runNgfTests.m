function result = runNgfTests(options)
%RUNNGFTESTS The one runner: discover, run, report, and write the run log.
%
%   result = runNgfTests('ModelPool', p)                  % the fast tier, what every pull request runs
%   result = runNgfTests('Tier', "all", 'Name', "tNgfIo*", 'ModelPool', p)
%
%   THE ENGINE OF runTest_NonGravForces (2.0.0), which is the one test entry point: it sets the path
%   up, builds the MEX gateways, hides or hands over DATAPOOL, calls this function and judges. Run
%   it directly only on a session runTest_NonGravForces (or setup_NonGravForces plus addpath(tests))
%   prepared.
%
%   GREEN means: every discovered class loaded, nothing failed, nothing
%   incomplete, the category audit found no public unit short of a category
%   (or exempted with a reason), and the run log was written. The pass
%   count alone is not the gate.
%
%   THE RUN LOG is tests/last_run.txt on CI (NONGRAVFORCES_CI set, as ci.yml does) and
%   tests/last_run_local.txt, git-ignored, everywhere else. last_run.txt is tracked: README's
%   test count and the theory catalogue are checked against it, and it is committed from a CI
%   job's log. A local run rewrote it until 2026-11-09 and left every checkout dirty.
%
%   THE TIERS (1.0.0, the plan of 2026-11-29, D5). A test's CATEGORY is one of its tags (contract,
%   reference, precision, vectorization, robustness, metamorphic, speed), counted by
%   auditTestCategories whatever tier runs; its TIER is read from two further tags:
%     fast      every test without the tags speed, deep and realdata: committed data only,
%               every pull request (CI's budget: 5 min for the whole job on the runner)
%     speed     the tags speed (the timing ratios) and deep (on request only: the tutorials, the
%               demos, the benchmark and the full Monte-Carlo sets; ci-admin CI_GUIDE D-27, HANDOVER
%               Part I 2026-12-10). A deep test names a fast test that stands for it on the same
%               code path ("Representative: tClass/method (D2|D3|D4)"; tests/deepRepresentatives.m,
%               checked in the fast tier by tNgfTools)
%     realdata  the tag realdata: reads the user's pool (<pool>/SPICE/de440s.bsp) and SKIPS by
%               assumption when the file is absent
%     all       every test
%   The tag "deep" (until 2026-12-10 "extended", which also held tests moved out by their time alone)
%   is a tier tag beside the categories because "speed" is already a category here: a slow contract
%   test tagged speed would be credited as a speed test it is not.
%
%   IN PARALLEL (2026-12-10, CI_GUIDE D-27 rollout). With the Parallel Computing Toolbox the
%   tests run on a pool of (logical processors)/2 workers of two threads each, in chunks queued
%   longest first by the durations of the last run on this machine (tempdir,
%   NonGravForcesTestDurations.mat, written after every chunk). A chunk holds tests of one class,
%   packed until a third of an even share per worker (at least 20 s); a test not met before counts
%   a quarter of that, so an unmeasured class is cut into chunks of four tests. A class with a
%   class setup of its own runs it once per chunk (2026-12-10). Tests tagged speed
%   (timing ratios) run serially afterwards. The bounds a worker records come back with its
%   results and enter the run log as before. Without the toolbox, or with 'Parallel' false, the
%   run is serial, as it was.
%
% NAME-VALUE ARGUMENTS
%   Tier         1x1 string   "fast" (default), "speed", "realdata" or "all" (see above)
%   Parallel     logical      [] (default): in parallel where the Parallel Computing Toolbox
%                             is installed and licensed; true insists (refused without it);
%                             false runs serially
%   Name         1x1 string   class-name pattern (default "tNgf*")
%   Strict       1x1 logical  error when not GREEN (default false)
%   ModelPool    1x1 string   the pool whose ModelSources/ the gateways were built from (default "");
%                             handed to the tests (NgfTestCase.modelPool) on the client and on every
%                             worker, so the fast tier reads the models' own oracles without DATAPOOL
%   LogFile      1x1 string   where the run log goes (default "": last_run.txt on CI,
%                             last_run_local.txt elsewhere; see above)
%
% OUTPUT ARGUMENTS
%   result       1x1 struct   .tier .passed .failed .incomplete .duration_s .green
%                             .records (table) .audit (table) .logFile .parallel
%                             .incompleteOther (string: incomplete tests NOT tagged realdata; only a
%                             realdata test may skip by assumption, in any tier)
%
% KEYWORDS test runner gate report
% Created 2026-08-27 by Claude Fable 5 (Anthropic); tiers 2026-11-30 by Claude Opus 5.5 (Anthropic); the engine of
% runTest_NonGravForces, ModelPool and DATAPOOL on the workers 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments
    options.Tier (1,1) string {mustBeMember(options.Tier, ["fast","speed","realdata","all"])} = "fast"
    options.Name (1,1) string = "tNgf*"
    options.Strict (1,1) logical = false
    options.LogFile (1,1) string = ""
    options.Parallel logical {mustBeScalarOrEmpty} = logical.empty
    options.ModelPool (1,1) string = ""
end
import matlab.unittest.TestSuite
import matlab.unittest.selectors.HasTag
here = fileparts(mfilename('fullpath'));
NgfTestCase.recordStore('reset');
NgfTestCase.setModelPool(options.ModelPool);
suite = TestSuite.fromFolder(here, 'Name', options.Name + "/*");
if isempty(suite)
    % Never silently widen to the whole folder: a mistyped pattern would then report a green
    % run of tests the caller did not ask for.
    NonGravForces.fail("runNgfTests", "inputName", "'Name' pattern '%s' selects no test class in %s -> check the pattern (the default is tNgf*)", options.Name, here);
end
switch options.Tier
    case "fast"
        suite = suite.selectIf(~HasTag("speed") & ~HasTag("deep") & ~HasTag("realdata"));
    case "speed"
        suite = suite.selectIf(HasTag("speed") | HasTag("deep"));
    case "realdata"
        suite = suite.selectIf(HasTag("realdata"));
end
result.tier = options.Tier;
parallelRun = options.Parallel;
if isempty(parallelRun)
    parallelRun = pctUsable();
elseif parallelRun && ~pctUsable()
    NonGravForces.fail("runNgfTests", "depParallel", "'Parallel' true, but the Parallel Computing Toolbox is not installed or not licensed -> pass 'Parallel', false or [] (serial without it)");
end
runner = matlab.unittest.TestRunner.withTextOutput('OutputDetail', 2);
t0 = tic;
if parallelRun
    timed = arrayfun(@(t) any(t.Tags == "speed"), suite);
    res = runClasses(suite(~timed), options.ModelPool);
    if any(timed)
        fprintf('runNgfTests: %d speed test(s) serially after the parallel run\n', nnz(timed));
        res = [res, runner.run(suite(timed))];
    end
else
    res = runner.run(suite);
end
result.duration_s = toc(t0);
result.parallel = parallelRun;
result.passed = nnz([res.Passed]); result.failed = nnz([res.Failed]); result.incomplete = nnz([res.Incomplete]);
result.records = NgfTestCase.recordTable();
result.audit = auditTestCategories('Verbose', false);
% A unit that holds an exemption for ONE category is not thereby excused for the others:
% auditTestCategories already credits the exempted categories into `complete`, so the only
% honest filter is `~complete`. Until 2026-09-07 the extra `& ~exempt` term hid three units.
shortfall = result.audit(~result.audit.complete, :);
% A realdata test SKIPS by assumption when its pool file is absent (the plan, D5; 2.0.0: in every
% tier, since the deep tier runs without a pool too): that incomplete test is a report, not a red
% gate. Any other incomplete test stays red.
realNames = string({suite.Name});
realNames = realNames(arrayfun(@(t) any(t.Tags == "realdata"), suite));
incompleteNames = string({res([res.Incomplete]).Name});
result.incompleteOther = incompleteNames(~ismember(incompleteNames, realNames));
result.green = result.failed == 0 && isempty(result.incompleteOther) && isempty(shortfall);
% report
if strlength(options.LogFile) > 0
    result.logFile = char(options.LogFile);
elseif strlength(strtrim(string(getenv('NONGRAVFORCES_CI')))) > 0
    result.logFile = fullfile(here, 'last_run.txt');
else
    result.logFile = fullfile(here, 'last_run_local.txt');
end
fid = fopen(result.logFile, 'w');
fprintf(fid, 'NonGravForces %s  tier %s  run %s  MATLAB %s\n', NonGravForces.toolboxVersion('string'), options.Tier, char(datetime('now','TimeZone','UTC','Format','yyyy-MM-dd HH:mm z')), version);
fprintf(fid, 'tests %d  passed %d  failed %d  incomplete %d  duration %.1f s  GATE %s\n', numel(res), result.passed, result.failed, result.incomplete, result.duration_s, string(result.green).upper());
fprintf(fid, '\n== category audit (units short of a category) ==\n');
if isempty(shortfall), fprintf(fid, 'none\n'); else
    for k = 1:height(shortfall), fprintf(fid, '%s: missing %s\n', shortfall.unit(k), shortfall.missing(k)); end
end
fprintf(fid, '\n== recorded bounds ==\n');
for k = 1:height(result.records)
    fprintf(fid, '%-40s %12.4e <= %12.4e %-6s %s\n', result.records.name(k), result.records.measured(k), result.records.bound(k), result.records.units(k), result.records.note(k));
end
fprintf(fid, '\n== failures ==\n');
for k = find([res.Failed])
    fprintf(fid, '%s\n', res(k).Name);
end
fclose(fid);
fprintf('\nGATE %s  (%d passed, %d failed, %d incomplete, %d audit shortfalls) -> %s\n', ...
    string(result.green).upper(), result.passed, result.failed, result.incomplete, height(shortfall), result.logFile);
if options.Strict && ~result.green
    error('NonGravForces:runNgfTests:gate', 'gate is not GREEN -> read %s', result.logFile);
end
end

function res = runClasses(suite, modelPool)
%RUNCLASSES The parallel run in chunks of one class each, the longest first; their output, results
% and recorded bounds come back to this session. A chunk's estimate is the sum of its tests'
% durations in the last run on this machine (tempdir, NonGravForcesTestDurations.mat, written after
% every chunk, so a run stopped by the job's time limit still teaches the next one).
% A test not measured yet counts a quarter of the chunk target: on a cold machine every class is cut
% into chunks of four tests, so no class of unknown cost runs as one task.
names = string({suite.Name});
cls = extractBefore(names, "/");
store = fullfile(tempdir, "NonGravForcesTestDurations.mat");
known = dictionary(string.empty, double.empty);
if isfile(store)
    try
        S = load(store, "known");
        known = S.known;
    catch
    end
end
have = isKey(known, names);
est = zeros(size(names));
est(have) = known(names(have));
% A chunk holds tests of ONE class, packed in order until it reaches the target, a third of an
% even share per worker of the measured tests (at least 20 s): the longest classes (tNgfModel,
% tNgfIntegration) would otherwise be the whole run. A class with a class setup of its own runs that
% setup once per chunk it is cut into.
nWorkers = workerCount();
target = max(20, sum(est) / (3 * nWorkers));
est(~have) = target / 4;
chunk = zeros(size(names));
next = 0;
for c = unique(cls, "stable")
    in = find(cls == c);
    next = next + 1; acc = 0;
    for j = in
        if acc >= target, next = next + 1; acc = 0; end
        chunk(j) = next; acc = acc + est(j);
    end
end
total = accumarray(chunk(:), est(:));
[~, order] = sort(total, "descend");
pool = gcp("nocreate");
if isempty(pool)
    pool = parpool("Processes", nWorkers);
end
threads = parfevalOnAll(pool, @maxNumCompThreads, 0, 2);
wait(threads);
% The workers see what this session sees (2.0.0): DATAPOOL as runTest_NonGravForces left it (unset in
% the fast tier) and the model pool. A pool opened before keeps its own environment otherwise.
handover = parfevalOnAll(pool, @workerState, 0, string(getenv("DATAPOOL")), modelPool);
wait(handover);
fprintf('runNgfTests: %d test(s) in %d classes, %d chunks, on %d workers of 2 threads, the longest first\n', ...
    numel(suite), numel(unique(cls)), next, pool.NumWorkers);
futures = parallel.FevalFuture.empty;
for k = order(:).'
    futures(end + 1) = parfeval(pool, @runOneClass, 2, suite(chunk == k)); %#ok<AGROW>
end
parts = cell(1, numel(futures));
for k = 1:numel(futures)
    [i, r, rec] = fetchNext(futures);
    fprintf('%s', futures(i).Diary);
    parts{i} = r;
    for j = 1:numel(rec)
        NgfTestCase.recordStore('add', rec(j));
    end
    known(string({r.Name})) = [r.Duration];
    try
        save(store, "known");
    catch
    end
end
res = [parts{:}];
end

function workerState(dataPool, modelPool)
%WORKERSTATE DATAPOOL ("" unsets it) and the model pool on a worker, as the client has them.
if strlength(dataPool) > 0
    setenv("DATAPOOL", dataPool);
else
    unsetenv("DATAPOOL");
end
NgfTestCase.setModelPool(modelPool);
end

function n = workerCount()
%WORKERCOUNT The workers of a new pool, or of the open one: (logical processors)/2, two threads each.
pool = gcp("nocreate");
if ~isempty(pool), n = pool.NumWorkers; return, end
logical = str2double(getenv("NUMBER_OF_PROCESSORS"));    % Windows: logical processors
if ~(isfinite(logical) && logical >= 1), logical = maxNumCompThreads("automatic"); end
n = max(1, floor(logical / 2));
end

function [res, rec] = runOneClass(suite)
%RUNONECLASS One class on a worker, with the serial run's runner; its bounds returned.
NgfTestCase.recordStore('reset');
runner = matlab.unittest.TestRunner.withTextOutput('OutputDetail', 2);
res = runner.run(suite);
rec = NgfTestCase.recordStore('get');
end

function tf = pctUsable()
%PCTUSABLE The Parallel Computing Toolbox is installed and its licence can be checked out.
tf = ~isempty(ver("parallel")) && license("test", "Distrib_Computing_Toolbox") && ...
    license("checkout", "Distrib_Computing_Toolbox");
end
