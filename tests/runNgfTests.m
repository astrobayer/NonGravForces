function result = runNgfTests(options)
%RUNNGFTESTS The one runner: discover, run, report, and write the run log.
%
%   result = runNgfTests                                  % the fast tier, what every pull request runs
%   result = runNgfTests('Tier', "all", 'Name', "tNgfIo*")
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
%     fast      every test without the tags speed, extended and realdata: committed data only,
%               every pull request (CI's budget: 5 min for the whole job on the runner)
%     speed     the tags speed (the timing ratios) and extended (slow tests moved out of the fast
%               tier, the tutorials and demos among them; the coverage is unchanged, the test only
%               waits for a manual run)
%     realdata  the tag realdata: reads the user's pool (<pool>/SPICE/de440s.bsp) and SKIPS by
%               assumption when the file is absent
%     all       every test
%   The tag "extended" exists because "speed" is already a category here: a slow contract test
%   tagged speed would be credited as a speed test it is not.
%
% NAME-VALUE ARGUMENTS
%   Tier         1x1 string   "fast" (default), "speed", "realdata" or "all" (see above)
%   Name         1x1 string   class-name pattern (default "tNgf*")
%   Strict       1x1 logical  error when not GREEN (default false)
%   LogFile      1x1 string   where the run log goes (default "": last_run.txt on CI,
%                             last_run_local.txt elsewhere; see above)
%
% OUTPUT ARGUMENTS
%   result       1x1 struct   .tier .passed .failed .incomplete .duration_s .green
%                             .records (table) .audit (table) .logFile
%
% KEYWORDS test runner gate report
% Created 2026-08-27 by Claude Fable 5 (Anthropic); tiers 2026-11-30 by Claude Opus 5.5 (Anthropic).
arguments
    options.Tier (1,1) string {mustBeMember(options.Tier, ["fast","speed","realdata","all"])} = "fast"
    options.Name (1,1) string = "tNgf*"
    options.Strict (1,1) logical = false
    options.LogFile (1,1) string = ""
end
import matlab.unittest.TestSuite
import matlab.unittest.selectors.HasTag
here = fileparts(mfilename('fullpath'));
NgfTestCase.recordStore('reset');
suite = TestSuite.fromFolder(here, 'Name', options.Name + "/*");
if isempty(suite)
    % Never silently widen to the whole folder: a mistyped pattern would then report a green
    % run of tests the caller did not ask for.
    NonGravForces.fail("runNgfTests", "inputName", "'Name' pattern '%s' selects no test class in %s -> check the pattern (the default is tNgf*)", options.Name, here);
end
switch options.Tier
    case "fast"
        suite = suite.selectIf(~HasTag("speed") & ~HasTag("extended") & ~HasTag("realdata"));
    case "speed"
        suite = suite.selectIf(HasTag("speed") | HasTag("extended"));
    case "realdata"
        suite = suite.selectIf(HasTag("realdata"));
end
result.tier = options.Tier;
runner = matlab.unittest.TestRunner.withTextOutput('OutputDetail', 2);
t0 = tic;
res = runner.run(suite);
result.duration_s = toc(t0);
result.passed = nnz([res.Passed]); result.failed = nnz([res.Failed]); result.incomplete = nnz([res.Incomplete]);
result.records = NgfTestCase.recordTable();
result.audit = auditTestCategories('Verbose', false);
% A unit that holds an exemption for ONE category is not thereby excused for the others:
% auditTestCategories already credits the exempted categories into `complete`, so the only
% honest filter is `~complete`. Until 2026-09-07 the extra `& ~exempt` term hid three units.
shortfall = result.audit(~result.audit.complete, :);
% A realdata test SKIPS by assumption when its pool file is absent (the plan, D5): in that tier an
% incomplete test is a report, not a red gate. In every other tier it stays red.
result.green = result.failed == 0 && (result.incomplete == 0 || options.Tier == "realdata") && isempty(shortfall);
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
