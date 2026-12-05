function info = setupNonGravForces(options)
%SETUPNONGRAVFORCES Install NonGravForces: path (saved), MEX build, and a check of the data pool. Downloads nothing.
%
%   setupNonGravForces
%   setupNonGravForces('DataPool', "E:\DATAPOOL")          % names the pool once, for every toolbox
%   info = setupNonGravForces('Verbose', false, 'Build', "never", 'Save', false)
%
%   WHAT A SETUP DOES (docs/DATA_POOL.md section 5). With no arguments it:
%     1. adds the toolbox root, tests/, tools/, demos/ and tutorials/ to the MATLAB path and SAVES
%        the path ('Save', default true; a failed savepath warns
%        NonGravForces:setupNonGravForces:depSavepath and the session's path stays as it is);
%     2. registers the documentation and BUILDS the MEX gateways (NonGravForces.buildMex; 'Build'
%        "auto" builds every target that is missing or stale and whose sources are on disk);
%     3. checks the pool: for every product NonGravForces reads (NonGravForces.dataCatalog, the
%        model sources included) it prints [ok] when it is there, and for each missing one where
%        to download it, which files, what to do with them and the folder below the pool where
%        they go. Without a pool it prints the same instructions with <pool> and how to set
%        DATAPOOL. MISSING DATA NEVER MAKE THE SETUP FAIL.
%   It never adds a dependency to the path itself: each dependency ships its own setup (sibling
%   clones referenceSystem, gracefoReading, odeSuite, timeSeriesPreparation and lsqvce; README.md).
%
%   THIS FUNCTION DOWNLOADS NOTHING. NonGravForces.downloadData, which you call yourself and which
%   nothing in the toolbox calls, is the one unit that reaches the network (the static audit check 16
%   refuses websave, webread, urlread, urlwrite, matlab.net.http and ftp( in every other .m file). The
%   model sources (NRLMSISE-00, NRLMSIS 2.1, HWM14, DTM2020) live in <pool>/ModelSources/<id> (their
%   licences forbid redistribution, THIRD-PARTY-NOTICES.md), placed by hand or by
%   NonGravForces.downloadData AS DOWNLOADED (the NRLMSIS 2.1 tarball stays a tarball), and
%   NonGravForces.buildMex compiles them from there, extracting an archive into <pool>/cache.
%   The download options of 0.x are REFUSED here with NonGravForces:setupNonGravForces:inputRemovedOption,
%   naming downloadData, so a script written for 0.22 cannot silently skip a step it relied on.
%
%   THE POOL: 'DataPool', else the DATAPOOL environment variable, else the MATLAB preference
%   astrobayer/dataPool (NonGravForces.dataPool owns the order). A 'DataPool' given here is WRITTEN
%   into that preference (unless 'Save' is false), so every astrobayer toolbox finds it in later
%   sessions.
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
%   Save       1x1   logical  -      true (default): savepath after the path is set, write a given
%                                    'DataPool' into the preference astrobayer/dataPool, and build the
%                                    Help browser's search database in doc/html. false writes nothing
%                                    that outlives the session: neither pathdef.m, the preference nor
%                                    the search database (the tests and ciGate pass false).
%   Build      1x1   string   -      "auto" (default) builds every MEX target that is not built or is
%                                    stale and whose sources are on disk; "always" rebuilds them all
%                                    (NonGravForces.buildMex); "never" only checks. A failed build is
%                                    REPORTED (info.build), never raised: the targets that built work.
%   DataPool   1x1   string   -      Root of the shared data pool. Default "": NonGravForces.dataPool
%                                    resolves it. Without a pool nothing is checked and the catalogue
%                                    is printed with <pool>.
%   FetchMsis, Models, FetchData, FetchKernels, FetchGroops, FetchPool, PoolDays, PoolMonths,
%   SwarmMonths, DensityMonths, Items, Downloader
%                                    REMOVED from setup in 1.0.0; any of them raises
%                                    NonGravForces:setupNonGravForces:inputRemovedOption.
%                                    NonGravForces.downloadData takes them, with the same meanings
%                                    (FetchMsis under its new name FetchModels).
%
% OUTPUT ARGUMENTS
%   Name      Size  Type     Units  Description
%   ----      ----  ----     -----  -----------
%   info      1x1   struct   -      .root (char), .version (char), .dataPool (string: the resolved
%                                   pool root, "" when none is named),
%                                   .saved (logical: savepath succeeded in this call),
%                                   .dependencies (NonGravForces.dependencyReport's struct array:
%                                   name, required, present, version, minimum, comparable,
%                                   belowMinimum, setup, role),
%                                   .build (struct array: target, action "built"|"current"|"skipped"|
%                                   "failed"|"not built", message),
%                                   .mex (1xT NonGravForces.buildMex('Check') report after the build),
%                                   .catalog (NonGravForces.dataCatalog's table, with the column
%                                   present when a pool is named),
%                                   .missing (string: the ids not in the pool; every id without one),
%                                   .report (char: the data catalogue as printed, dataCatalog's)
%
% ACCURACY
%   Not applicable: an installer. [ok] means every probe of a product is in the pool
%   (NonGravForces.dataCatalog says which), not that every day or month is.
%
% ERRORS
%   NonGravForces:setupNonGravForces:inputRemovedOption   an option of 0.x that downloaded (listed
%                                      above); it belongs to NonGravForces.downloadData now. Changed
%                                      1.1.0: the identifier was setupNonGravForces:removedOption.
%   None raised for absent dependencies, data or failed builds: absence is REPORTED (rule R4/R5).
%   WARNINGS
%   NonGravForces:setupNonGravForces:depSavepath   savepath could not write pathdef.m; the path holds
%                                      for this session only. Changed 1.1.0: the identifier was
%                                      setupNonGravForces:savepathFailed.
%
% REFERENCES
%   docs/DATA_POOL.md (the data-pool convention, sections 4-6); THIRD-PARTY-NOTICES.md; HANDOVER
%   Part I (2026-11-30).
%
% EXAMPLE
%   info = setupNonGravForces('Save', false, 'Build', "never", 'Verbose', false);
%   info.missing
%
% See also NonGravForces.downloadData, NonGravForces.dataPool, NonGravForces.dataCatalog, NonGravForces.dependencyReport,
% NonGravForces.buildMex, runNgfTests.
%
% KEYWORDS setup install path savepath build dependencies data pool catalogue
% Created 2026-08-27 by Claude Fable 5 (Anthropic) for Matthias Weigelt; fetches 2026-09-15..2026-11-28 by Claude Opus 5 and 5.5 (Anthropic); every download removed, the data catalogue printed instead (1.0.0) 2026-11-30 by Claude Opus 5.5 (Anthropic).
arguments
    options.Verbose (1,1) logical = true
    options.Save (1,1) logical = true
    options.Build (1,1) string {mustBeMember(options.Build, ["auto","always","never"])} = "auto"
    options.DataPool (1,1) string = ""
    % REMOVED in 1.0.0. No default: a field exists only when the caller passed it, and then it is refused.
    options.FetchMsis
    options.Models
    options.FetchData
    options.FetchKernels
    options.FetchGroops
    options.FetchPool
    options.PoolDays
    options.PoolMonths
    options.SwarmMonths
    options.DensityMonths
    options.Items
    options.Downloader
end
removed = setdiff(string(fieldnames(options))', ["Verbose" "Save" "Build" "DataPool"], 'stable');
if ~isempty(removed)
    NonGravForces.fail("setupNonGravForces", "inputRemovedOption", "option(s) %s were removed from setup in " + ...
        "NonGravForces 1.0.0 (no setup downloads, docs/DATA_POOL.md section 5) -> pass them to " + ...
        "NonGravForces.downloadData, which takes them with the same meanings; setupNonGravForces prints what is missing", ...
        strjoin(removed, ", "));
end
root = fileparts(mfilename('fullpath'));
addpath(root, fullfile(root,'tests'), fullfile(root,'tools'), fullfile(root,'demos'), fullfile(root,'tutorials'));
% THE POOL ROOT: 'DataPool', else DATAPOOL, else the preference astrobayer/dataPool;
% NonGravForces.dataPool owns the order and, with 'Remember', writes a given root into
% the preference. "" when none is named.
pool = NonGravForces.dataPool(options.DataPool, 'Required', false, 'Remember', options.Save);
% Help-browser registration: info.xml at the root is picked up by doc. The search database is a file
% written into doc/html, so it is built only with 'Save' (false writes nothing that outlives the session).
if options.Save
    try
        builddocsearchdb(fullfile(root,'doc','html'));
    catch
        % Search database is optional; the pages are readable without it.
    end
end
info.root    = root;
info.version = NonGravForces.toolboxVersion("char");
info.dataPool = pool;
info.saved = false;
if options.Save
    % savepath returns 1 instead of raising when pathdef.m is not writable (a shared installation).
    if savepath() == 0
        info.saved = true;
    else
        warning('NonGravForces:setupNonGravForces:depSavepath', '%s', "savepath could not write pathdef.m: the path holds for this " + ...
            "session only -> run MATLAB with write access to pathdef.m, or call setupNonGravForces in startup.m");
    end
end
info.dependencies = NonGravForces.dependencyReport('Verbose', options.Verbose);
info.build = localBuild(options.Build, pool, options.Verbose);
info.mex = NonGravForces.buildMex('Check', true, 'DataPool', pool);      % 1xT: one element per target, after the build
[info.catalog, info.report] = NonGravForces.dataCatalog('DataPool', pool);   % the report setup prints
if strlength(pool) > 0
    info.missing = info.catalog.id(~info.catalog.present)';
else
    info.missing = info.catalog.id';
end
if options.Verbose
    fprintf('PATH %s\n', localSavedText(options.Save, info.saved));
    for m = 1:numel(info.mex)
        if info.mex(m).upToDate, state = 'built, current';
        elseif info.mex(m).present, state = 'built, STALE (sources changed): run NonGravForces.buildMex';
        else, state = 'NOT BUILT: run NonGravForces.buildMex (the caller of this gateway refuses until then)';
        end
        [~, gw] = fileparts(info.mex(m).file);
        b = info.build([info.build.target] == info.mex(m).target);
        if ~isempty(b) && b(1).action ~= "current", state = [state ' [' char(b(1).action) ']']; end %#ok<AGROW>
        fprintf('MEX  %-14s %s\n', gw, state);
    end
    fprintf('%s', info.report);
end
end

function t = localSavedText(save, saved)
%LOCALSAVEDTEXT The one line the Verbose table gives the path.
if ~save, t = "on the path for this session ('Save' false: pathdef.m not written)";
elseif saved, t = "on the path and saved (savepath)";
else, t = "on the path for this session only: savepath failed (warning NonGravForces:setupNonGravForces:depSavepath)";
end
end

function b = localBuild(mode, pool, verbose)
%LOCALBUILD Build the MEX gateways; REPORT every outcome, raise none, print only when verbose.
%   "auto": every target that is not current and whose sources are on disk, one at a time, so one
%   that fails (a missing gfortran, gjToolbox absent for rhs) leaves the others built. "always":
%   NonGravForces.buildMex() over all targets, which skips and reports a target whose model is absent.
%   "never": the check alone.
say = @(varargin) localSay(verbose, varargin{:});
b = struct('target', {}, 'action', {}, 'message', {});
check = NonGravForces.buildMex('Check', true, 'DataPool', pool);
for c = check
    b(end+1) = struct('target', c.target, 'action', "not built", 'message', c.message); %#ok<AGROW>
    if c.upToDate, b(end).action = "current"; end
end
if mode == "never", return, end
if mode == "always"
    say('setupNonGravForces: building every MEX target (NonGravForces.buildMex)\n');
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
    say('setupNonGravForces: building MEX target %s\n', c.target);
    try
        NonGravForces.buildMex('Target', c.target, 'DataPool', pool);
        b(k).action = "built";
    catch err
        b(k).action = "failed";
        b(k).message = string(err.identifier) + ": " + string(err.message);
        say('setupNonGravForces: building %s failed: %s\n', c.target, b(k).message);
    end
end
end

function localSay(verbose, varargin)
%LOCALSAY One line of progress when Verbose.
if verbose, fprintf(varargin{:}); end
end
