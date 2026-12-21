function info = setup_NonGravForces(options)
%SETUP_NONGRAVFORCES The one setup: path (saved), dependency check, MEX build, data instructions. Downloads nothing.
%
%   setup_NonGravForces
%   setup_NonGravForces('DataPool', "E:\DATAPOOL")      % builds from its ModelSources and checks it
%   info = setup_NonGravForces('Save', false, 'Build', "never", 'Verbose', false)
%
%   THE SETUP OF EVERY ASTROBAYER TOOLBOX (2.0.0; docs/DATA_POOL.md section 5, ci-admin
%   docs/SETUP_TEST_DATA.md). It replaces setupNonGravForces. In this order it
%     1. puts the toolbox root, tools/, examples/ and tutorials/ on the MATLAB path (not tests/:
%        runTest_NonGravForces adds that for its run);
%     2. CHECKS the dependencies (NonGravForces.dependencyReport): referenceSystem and
%        gracefoReading are required, and a required one that is absent or below its minimum is
%        REFUSED before anything is saved (the path is put back); the optional ones (gjToolbox of
%        odeSuite, timeSeriesPreparation, lsqvce, MICE) are reported. It never fetches, adds or sets
%        up a dependency: each has its own setup_<repo> in its own checkout;
%     3. SAVES the path ('Save', default true; false for CI and tests; a failed savepath warns);
%     4. BUILDS the MEX gateways (NonGravForces.buildMex; 'Build' "auto" builds every target that is
%        missing or stale and whose sources are found) from the model sources in
%        <DataPool>/ModelSources/<id>; without 'DataPool' only the kernel (no model source) is built;
%     5. PRINTS, for every product NonGravForces reads (NonGravForces.dataCatalog, the model sources
%        included), where to download it, which files, what to do with them and the folder below the
%        pool where they go; with 'DataPool' it marks each [ok] or [missing].
%   MISSING DATA NEVER MAKE THE SETUP FAIL, and it DOWNLOADS NOTHING: NonGravForces.downloadData,
%   which you call yourself with 'DataPool', is the one unit that reaches the network.
%
%   NOTHING IS LOOKED UP (2.0.0): no environment variable and no preference is read or written. A
%   pool is given as 'DataPool', an absolute path of an existing folder; who keeps one in DATAPOOL
%   passes setup_NonGravForces('DataPool', NonGravForces.dataPool()).
%
% INPUT ARGUMENTS
%   Name      Size  Type     Units  Description
%   ----      ----  ----     -----  -----------
%   (none)
%
% NAME-VALUE ARGUMENTS
%   Name       Size  Type     Units  Description
%   ----       ----  ----     -----  -----------
%   Verbose    1x1   logical  -      Print the dependency table, each MEX build, the MEX state and the
%                                    data catalogue (default true). false prints nothing.
%   Save       1x1   logical  -      true (default): savepath after the path is set and build the Help
%                                    browser's search database in html. false writes nothing that
%                                    outlives the session (CI and the tests pass false).
%   Build      1x1   string   -      "auto" (default) builds every MEX target that is not built or is
%                                    stale and whose sources are found; "always" rebuilds them all;
%                                    "never" only checks. A failed build is REPORTED (info.build),
%                                    never raised: the targets that built work.
%   DataPool   1x1   string   -      Absolute path of the data pool, an existing folder. Default "":
%                                    nothing inspected, the catalogue printed with <pool>, and no model
%                                    source found for the build.
%   FileID     1x1   double   -      File identifier from fopen the printed lines also go to; -1
%                                    (default) none (ci-admin R8, NonGravForces.internal.logbook).
%   ShowOnScreen 1x1 logical  -      Print the lines on screen (default true).
%   (The 0.x download options were removed from the setup in 1.0.0 and are refused by MATLAB as
%   unknown names since 2.0.0; NonGravForces.downloadData fetches by catalogue id since 3.0.0.)
%
% OUTPUT ARGUMENTS
%   Name      Size  Type     Units  Description
%   ----      ----  ----     -----  -----------
%   info      1x1   struct   -      .root (char), .version (char), .dataPool (string, "" when none is
%                                   given), .saved (logical: savepath succeeded in this call),
%                                   .dependencies (NonGravForces.dependencyReport's struct array:
%                                   name, required, present, version, minimum, comparable,
%                                   belowMinimum, setup, role),
%                                   .build (struct array: target, action "built"|"current"|"skipped"|
%                                   "failed"|"not built", message),
%                                   .mex (1xT NonGravForces.buildMex('Check') report after the build),
%                                   .catalog (NonGravForces.dataCatalog's table, with the column
%                                   present when a pool is given),
%                                   .missing (string: the ids not in the pool; every id without one),
%                                   .report (char: the data catalogue as printed, dataCatalog's)
%
% ACCURACY
%   Not applicable: an installer. [ok] means every probe of a product is in the pool
%   (NonGravForces.dataCatalog says which), not that every day or month is.
%
% ERRORS
%   NonGravForces:setup_NonGravForces:depMissing   a required dependency (referenceSystem,
%                                      gracefoReading) is not on the path or below its minimum; the
%                                      path is put back and nothing is saved
%   NonGravForces:setup_NonGravForces:inputPathNotAbsolute   'DataPool' is not an absolute path
%   NonGravForces:setup_NonGravForces:dataNoSuchFolder       'DataPool' is not an existing folder
%   None raised for absent optional dependencies, data or failed builds: absence is REPORTED.
%   WARNINGS
%   NonGravForces:setup_NonGravForces:depSavepath   savepath could not write pathdef.m; the path holds
%                                      for this session only.
%
% REFERENCES
%   docs/DATA_POOL.md (the data convention, sections 1-6); ci-admin docs/SETUP_TEST_DATA.md;
%   THIRD_PARTY_NOTICES.md; HANDOVER Part I (2026-12-11).
%
% EXAMPLE
%   info = setup_NonGravForces('Save', false, 'Build', "never", 'Verbose', false);
%   info.missing
%
% See also runTest_NonGravForces, NonGravForces.downloadData, NonGravForces.dataPool,
% NonGravForces.dataCatalog, NonGravForces.dependencyReport, NonGravForces.buildMex.
%
% KEYWORDS setup install path savepath build dependencies data pool catalogue
% Created 2026-08-27 by Claude Fable 5 (Anthropic) for Matthias Weigelt as setupNonGravForces; every download removed (1.0.0) 2026-11-30; the unified setup setup_NonGravForces (2.0.0) 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments
    options.Verbose (1,1) logical = true
    options.Save (1,1) logical = true
    options.Build (1,1) string {mustBeMember(options.Build, ["auto","always","never"])} = "auto"
    options.DataPool (1,1) string = ""
    options.FileID (1,1) double {mustBeInteger} = -1
    options.ShowOnScreen (1,1) logical = true
end
say = @(varargin) NonGravForces.internal.logbook(sprintf(varargin{:}), ...
    options.FileID, options.ShowOnScreen);                 % R8
unit = "setup_NonGravForces";
root = fileparts(mfilename('fullpath'));
pool = strtrim(options.DataPool);
if strlength(pool) > 0
    NonGravForces.absolutePath(pool, unit, "DataPool");
    if ~isfolder(pool)
        NonGravForces.fail(unit, "dataNoSuchFolder", "the data pool %s does not exist -> give an existing folder, or leave 'DataPool' out", pool);
    end
end
pathBefore = path;
addpath(root, fullfile(root,'tools'), fullfile(root,'examples'), fullfile(root,'examples','tutorials'));
info.root    = root;
info.version = NonGravForces.toolboxVersion("char");
info.dataPool = pool;
info.saved = false;
% THE DEPENDENCIES are checked before anything is saved; a required one missing refuses.
info.dependencies = NonGravForces.dependencyReport('Verbose', options.Verbose);
req = info.dependencies([info.dependencies.required]);
bad = req(~[req.present] | [req.belowMinimum]);
if ~isempty(bad)
    path(pathBefore);
    NonGravForces.fail(unit, "depMissing", "%s -> clone astrobayer/<name> and run its setup_<repo> (the table above); nothing was saved", ...
        strjoin(compose("%s (present %d, version %s, minimum %s)", [bad.name], [bad.present], [bad.version], [bad.minimum]), "; "));
end
if options.Save
    % savepath returns 1 instead of raising when pathdef.m is not writable (a shared installation).
    if savepath() == 0
        info.saved = true;
    else
        warning('NonGravForces:setup_NonGravForces:depSavepath', '%s', "savepath could not write pathdef.m: the path holds for this " + ...
            "session only -> run MATLAB with write access to pathdef.m, or call setup_NonGravForces in startup.m");
    end
    % The Help browser's search database is a file written into html: built only with 'Save'.
    try
        builddocsearchdb(fullfile(root,'html'));
    catch
        % optional; the pages are readable without it
    end
end
info.build = localBuild(options.Build, pool, options.Verbose, options);
info.mex = NonGravForces.buildMex('Check', true, 'DataPool', pool);      % 1xT: one element per target, after the build
[info.catalog, info.report] = NonGravForces.dataCatalog('DataPool', pool);   % the report the setup prints
if strlength(pool) > 0
    info.missing = info.catalog.id(~info.catalog.present)';
else
    info.missing = info.catalog.id';
end
if options.Verbose
    say('PATH %s\n', localSavedText(options.Save, info.saved));
    for m = 1:numel(info.mex)
        if info.mex(m).upToDate, state = 'built, current';
        elseif info.mex(m).present && strlength(pool) == 0, state = 'built (currency not checked: pass ''DataPool'' to compare with the sources)';
        elseif info.mex(m).present, state = 'built, STALE (sources changed): run NonGravForces.buildMex(''DataPool'', <pool>)';
        else, state = 'NOT BUILT: place its model source in <pool>/ModelSources/<id> and run setup_NonGravForces(''DataPool'', <pool>)';
        end
        [~, gw] = fileparts(info.mex(m).file);
        b = info.build([info.build.target] == info.mex(m).target);
        if ~isempty(b) && b(1).action ~= "current", state = [state ' [' char(b(1).action) ']']; end %#ok<AGROW>
        say('MEX  %-14s %s\n', gw, state);
    end
    say('%s', info.report);
    say('Try:\n  M = NonGravForces.Model(NonGravForces.geom.graceFO("C"), NonGravForces.optionSet("model", "Preset", "fast"));\n');
    say('  runTest_NonGravForces("fast", ''DataPool'', <absolute pool>)   %% the tests\n');
end
end

function t = localSavedText(save, saved)
%LOCALSAVEDTEXT The one line the Verbose table gives the path.
if ~save, t = "on the path for this session ('Save' false: pathdef.m not written)";
elseif saved, t = "on the path and saved (savepath)";
else, t = "on the path for this session only: savepath failed (warning NonGravForces:setup_NonGravForces:depSavepath)";
end
end

function b = localBuild(mode, pool, verbose, options)
%LOCALBUILD Build the MEX gateways; REPORT every outcome, raise none, print only when verbose.
%   "auto": every target that is not current and whose sources are on disk, one at a time, so one
%   that fails (a missing gfortran, gjToolbox absent for rhs) leaves the others built. "always":
%   NonGravForces.buildMex() over all targets, which skips and reports a target whose model is absent.
%   "never": the check alone.
say = @(varargin) localSay(verbose, options, varargin{:});
b = struct('target', {}, 'action', {}, 'message', {});
check = NonGravForces.buildMex('Check', true, 'DataPool', pool);
for c = check
    b(end+1) = struct('target', c.target, 'action', "not built", 'message', c.message); %#ok<AGROW>
    if c.upToDate, b(end).action = "current"; end
end
if mode == "never", return, end
if mode == "always"
    say('setup_NonGravForces: building every MEX target (NonGravForces.buildMex)\n');
    try
        rep = NonGravForces.buildMex('DataPool', pool);
        for r = rep
            k = find([b.target] == r.target, 1);
            if r.built, b(k).action = "built"; else, b(k).action = "skipped"; end
            b(k).message = r.message;
        end
    catch err
        [b.action] = deal("failed");
        [b.message] = deal(string(err.identifier) + ": " + string(err.message));
    end
    return
end
for k = 1:numel(check)
    c = check(k);
    if c.upToDate, continue, end
    if ~c.sourcesPresent
        b(k).action = "skipped";
        if strlength(b(k).message) == 0
            b(k).message = "its sources are not on disk -> place the model source in <pool>/ModelSources/<id> (the data catalogue below says where from)";
        end
        continue
    end
    say('setup_NonGravForces: building MEX target %s\n', c.target);
    try
        NonGravForces.buildMex('Target', c.target, 'DataPool', pool);
        b(k).action = "built";
    catch err
        b(k).action = "failed";
        b(k).message = string(err.identifier) + ": " + string(err.message);
        say('setup_NonGravForces: building %s failed: %s\n', c.target, b(k).message);
    end
end
end

function localSay(verbose, options, varargin)
%LOCALSAY One line of progress when Verbose.
if verbose, NonGravForces.internal.logbook(sprintf(varargin{:}), options.FileID, options.ShowOnScreen); end
end
