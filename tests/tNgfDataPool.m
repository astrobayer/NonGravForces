classdef tNgfDataPool < NgfTestCase
%TNGFDATAPOOL Tests of NonGravForces.dataPool and of setupNonGravForces checking the pool (it downloads nothing).
%   The convention (docs/DATA_POOL.md): the pool root is the explicit argument, else DATAPOOL, else the
%   preference astrobayer/dataPool, else (one more release, with a warning) READING_DATA_POOL, else a
%   refusal. Since 1.0.0 no toolbox downloads (the plan of 2026-11-29): setup prints, per product, [ok] or
%   where to download it and the folder below the pool where it goes, and never fails for missing data.
%   Each test sets both environment variables itself and restores them on teardown. The resolver's own
%   tests name a PRIVATE preference ('Preference'); the setup tests pass 'Save' false and a temporary
%   'DataPool', so the user's astrobayer/dataPool and pathdef.m are neither read nor written by them.
% Created 2026-11-08 by Claude Opus 5.5 (Anthropic); the 2026-11-28 convention by Claude Opus 5.5 (Anthropic);
% the download-free setup (1.0.0) 2026-11-30 by Claude Opus 5.5 (Anthropic).

    methods (Test, TestTags = {'contract'})
        function dataPoolContract(tc)
            pref = tc.privatePreference();
            tc.environment("E:\poolA", "E:\poolB");
            p = NonGravForces.dataPool("", 'Preference', pref);
            tc.verifyClass(p, 'string');
            tc.verifySize(p, [1 1]);
            tc.verifyEqual(p, "E:\poolA", 'DATAPOOL comes first after the argument');
            tc.verifyEqual(NonGravForces.dataPool("F:\mine", 'Preference', pref), "F:\mine", 'the explicit argument comes first');
            % the preference is step 3: after DATAPOOL, before READING_DATA_POOL
            tc.verifyEqual(NonGravForces.dataPool("G:\remembered", 'Preference', pref, 'Remember', true), "G:\remembered");
            tc.verifyEqual(NonGravForces.dataPool("", 'Preference', pref), "E:\poolA", 'DATAPOOL comes before the preference');
            tc.environment("", "E:\poolB");
            tc.verifyEqual(tc.quiet(@() NonGravForces.dataPool("", 'Preference', pref)), "G:\remembered", ...
                'the preference comes before READING_DATA_POOL');
            [g, n] = tc.splitPreference(pref);
            rmpref(g, n);
            % READING_DATA_POOL is read for one release, and says so
            p = tc.verifyWarning(@() NonGravForces.dataPool("", 'Preference', pref), "NonGravForces:dataPool:deprecatedFallback");
            tc.verifyEqual(p, "E:\poolB", 'READING_DATA_POOL is the last fallback');
            tc.environment("", "");
            tc.verifyErrorId(@() NonGravForces.dataPool("", 'Preference', pref), "NonGravForces:dataPool:dataPoolUnset");
            tc.verifyErrorId(@() NonGravForces.dataPool("", 'Option', "Pool", 'Preference', pref), "NonGravForces:dataPool:dataPoolUnset");
            tc.verifyErrorId(@() NonGravForces.dataPool("", 'Preference', "noSlash"), "NonGravForces:dataPool:inputPreference");
            tc.verifyEqual(NonGravForces.dataPool("", 'Required', false, 'Preference', pref), "", 'Required false names no pool rather than refusing');
            tc.verifyEqual(NonGravForces.dataPool("F:\mine", 'Required', false, 'Preference', pref), "F:\mine");
            tc.verifyFalse(ispref(g, n), 'without Remember an explicit root is not written');
        end

        function setupBuildSaveContract(tc)
            % 'Build' takes three values, "never" only checks (one record per buildMex target, nothing
            % compiled); 'Save' false writes nothing that outlives the session -- neither pathdef.m (not
            % called: info.saved false) nor the preference, although 'DataPool' is given.
            tc.verifyError(@() setupNonGravForces('Build', "sometimes"), 'MATLAB:validators:mustBeMember');
            % EVERY DOWNLOAD OPTION OF 0.x IS REFUSED BY NAME, before anything is done (1.0.0)
            gone = ["FetchMsis" "Models" "FetchData" "FetchKernels" "FetchGroops" "FetchPool" "PoolDays" ...
                "PoolMonths" "SwarmMonths" "DensityMonths" "Items" "Downloader"];
            for g = gone
                tc.verifyErrorId(@() setupNonGravForces(g, "never", 'Save', false, 'Build', "never"), ...
                    "setupNonGravForces:removedOption");
            end
            try
                setupNonGravForces('FetchData', "never", 'PoolDays', strings(1, 0));
                tc.verifyFail('two removed options were accepted');
            catch err
                tc.verifyTrue(contains(err.message, "FetchData, PoolDays") && contains(err.message, "1.0.0"), err.message);
            end
            pool = tc.freshPool();
            before = tc.sharedPreference();
            info = tc.setup('DataPool', pool);
            tc.verifyFalse(info.saved);
            tc.verifyEqual(tc.sharedPreference(), before, "'Save' false wrote the preference astrobayer/dataPool");
            tc.verifyEqual(info.dataPool, pool);
            check = NonGravForces.buildMex('Check', true);
            tc.verifyEqual([info.build.target], [check.target]);
            tc.verifyTrue(all(ismember([info.build.action], ["current" "not built"])), strjoin([info.build.action], " | "));
            % the output fields of 1.0.0, and none of the download era
            tc.verifyTrue(all(isfield(info, ["root" "version" "dataPool" "saved" "dependencies" "build" "mex" ...
                "catalog" "missing" "report"])));
            tc.verifyFalse(any(isfield(info, ["data" "sources" "plan" "download_MB" "msis" "models"])));
            % an empty pool holds nothing: every product is missing, and setup does not fail for it
            tc.verifyEqual(info.missing, info.catalog.id');
        end

        function setupWithoutPoolContract(tc)
            % WITHOUT A POOL setup does not fail: it prints the catalogue with <pool> and how to set
            % DATAPOOL. Reachable only when the user's preference astrobayer/dataPool is unset (a test
            % never writes it); the no-pool report itself is asserted on the catalogue, which renders it
            % for setup (dataPoolMetamorphic shows that setup prints the catalogue's report as it is).
            tc.environment("", "");
            [~, expected] = NonGravForces.fetchCatalog();
            tc.verifyTrue(startsWith(expected, "Data (no pool set: setx DATAPOOL <folder>"));
            tc.verifyFalse(contains(expected, "[ok]"));
            if ~ispref('astrobayer', 'dataPool')
                info = [];
                out = evalc('info = tc.setup(''Verbose'', true);');
                tc.verifyEqual(info.dataPool, "");
                tc.verifyEqual(info.report, expected);
                tc.verifyTrue(contains(out, expected), 'setup printed the no-pool catalogue');
                tc.verifyEqual(info.missing, info.catalog.id');
            end
        end
    end

    methods (Test, TestTags = {'robustness'})
        function dataPoolRobustness(tc)
            pref = tc.privatePreference();
            % blanks are no name; surrounding blanks are not part of a name; inner ones are
            tc.environment("   ", "");
            [g, n] = tc.splitPreference(pref);
            setpref(g, n, '  E:\pref pool  ');
            tc.verifyEqual(NonGravForces.dataPool("", 'Preference', pref), "E:\pref pool");
            setpref(g, n, '   ');
            tc.verifyErrorId(@() NonGravForces.dataPool("", 'Preference', pref), "NonGravForces:dataPool:dataPoolUnset");
            setpref(g, n, 42);
            tc.verifyErrorId(@() NonGravForces.dataPool("", 'Preference', pref), "NonGravForces:dataPool:dataPoolUnset");
            rmpref(g, n);
            tc.verifyEqual(NonGravForces.dataPool("  F:\my pool  ", 'Preference', pref), "F:\my pool");
            tc.verifyEqual(NonGravForces.dataPool('F:\char', 'Preference', pref), "F:\char", 'a char argument is a name too');
            tc.environment(" ", sprintf('\t'));
            tc.verifyErrorId(@() NonGravForces.dataPool("  ", 'Preference', pref), "NonGravForces:dataPool:dataPoolUnset");
            % a pool that does not exist yet is still the pool
            missing = string(tempname);
            tc.verifyEqual(NonGravForces.dataPool(missing, 'Preference', pref), missing);
            tc.verifyFalse(isfolder(missing), 'resolving a name creates nothing');
            % Remember with an empty argument writes nothing
            tc.environment("E:\poolA", "");
            NonGravForces.dataPool("", 'Preference', pref, 'Remember', true);
            tc.verifyFalse(ispref(g, n));
        end
    end

    methods (Test, TestTags = {'reference'})
        function dataPoolDocReference(tc)
            % docs/DATA_POOL.md: sections 1-5 are the convention (headings checked here; sections 4 and 5
            % are the plan of 2026-11-29's text, the same in every repository), and section 6 lists every
            % catalogue id with the catalogue's folder, source, files, owner and licence -- so the
            % document and NonGravForces.fetchCatalog cannot drift apart unnoticed (the plan's D3).
            here = fileparts(mfilename('fullpath'));
            doc = string(splitlines(fileread(fullfile(fileparts(here), 'docs', 'DATA_POOL.md'))));
            heads = doc(startsWith(doc, "## "));
            tc.verifyEqual(extractBefore(heads + " ", " ")', repmat("##", 1, 6));
            tc.verifyEqual(extractBetween(heads, "## ", ".")', string(1:6));
            tc.verifyEqual(heads(4), "## 4. One documenting toolbox per product");
            tc.verifyEqual(heads(5), "## 5. What a setup does");
            s6 = doc(find(startsWith(doc, "## 6."), 1):end);
            T = NonGravForces.fetchCatalog();
            rows = s6(startsWith(s6, "| `"));
            tc.verifyNumElements(rows, height(T), 'section 6 has one row per catalogue id, and no other');
            for k = 1:height(T)
                row = s6(startsWith(s6, "| `" + T.id(k) + "` |"));
                tc.assertNumElements(row, 1, "section 6 has no row for " + T.id(k));
                cells = strtrim(split(extractBetween(row, 3, strlength(row) - 2), " | "));
                tc.assertNumElements(cells, 6, T.id(k) + ": six columns");
                tc.verifyEqual(erase(cells(2), "`"), T.folder(k), T.id(k) + ": folder");
                tc.verifyEqual(erase(cells(3), "`"), T.from(k), T.id(k) + ": from");
                tc.verifyEqual(erase(cells(4), "`"), T.files(k), T.id(k) + ": files");
                tc.verifyEqual(cells(5), T.owner(k), T.id(k) + ": owner");
                tc.verifyEqual(cells(6), T.licence(k), T.id(k) + ": licence");
            end
        end
    end

    methods (Test, TestTags = {'metamorphic'})
        function dataPoolMetamorphic(tc)
            % (1) HOW THE ROOT IS NAMED CHANGES NOTHING: 'DataPool' and DATAPOOL naming the same folder
            % give setup the same root, the same catalogue and the same report. (2) Placing one product's
            % files flips exactly that product to [ok]. (3) setup prints the catalogue's report as it is.
            % (4) The toolbox's data folder is left exactly as it was.
            root = string(fileparts(fileparts(mfilename('fullpath'))));
            before = localListing(fullfile(root, 'data'));
            pool = tc.freshPool();
            T0 = NonGravForces.fetchCatalog('Pool', pool);
            localWrite(fullfile(pool, "SpaceWeather", "SW-All.csv"), 'placeholder');
            tc.environment("", "");
            a = tc.setup('DataPool', pool);
            tc.environment(pool, "");
            b = [];
            out = evalc('b = tc.setup(''Verbose'', true);');
            tc.verifyEqual([a.dataPool b.dataPool], [pool pool]);
            tc.verifyEqual(b.catalog, a.catalog, 'DATAPOOL and DataPool give the same catalogue');
            tc.verifyEqual(b.report, a.report);
            tc.verifyEqual(setdiff(T0.id(~T0.present), string(a.missing)')', "spaceweather");
            tc.verifyTrue(contains(a.report, "  [ok]      " + a.catalog.description(a.catalog.id == "spaceweather")));
            [~, r] = NonGravForces.fetchCatalog('Pool', pool);
            tc.verifyEqual(a.report, r, 'setup reports what the catalogue reports');
            tc.verifyTrue(contains(out, r), 'setup PRINTS the catalogue''s report');
            tc.verifyEqual(localListing(fullfile(root, 'data')), before, 'the toolbox data folder changed');
        end
    end

    methods (Access = private)
        function info = setup(~, varargin)
            % setupNonGravForces off the compiler and the user's saved state.
            args = NgfTestCase.setupOffline(varargin{:});
            info = setupNonGravForces(args{:});
        end
        function pool = freshPool(tc)
            pool = string(tempname);
            mkdir(pool);
            tc.addTeardown(@() rmdir(pool, 's'));
        end
        function environment(tc, datapool, reading)
            % Set DATAPOOL and READING_DATA_POOL; the first call of a test registers their restoration.
            if isempty(tc.saved)
                tc.saved = {getenv('DATAPOOL'), getenv('READING_DATA_POOL')};
                saved = tc.saved;
                tc.addTeardown(@() setenv('DATAPOOL', saved{1}));
                tc.addTeardown(@() setenv('READING_DATA_POOL', saved{2}));
            end
            setenv('DATAPOOL', char(datapool));
            setenv('READING_DATA_POOL', char(reading));
        end
        function pref = privatePreference(tc)
            % A preference nobody else reads, removed on teardown.
            pref = "NonGravForcesTest" + string(feature('getpid')) + "/dataPool";
            [g, n] = tc.splitPreference(pref);
            localRmpref(g, n);
            tc.addTeardown(@() localRmpref(g, n));
        end
        function v = sharedPreference(~)
            if ispref('astrobayer', 'dataPool'), v = getpref('astrobayer', 'dataPool'); else, v = []; end
        end
        function v = quiet(~, f)
            % f() with the deprecation warning off (a test that is not about it).
            st = warning('off', 'NonGravForces:dataPool:deprecatedFallback');
            back = onCleanup(@() warning(st));
            v = f();
        end
    end

    methods (Static, Access = private)
        function [g, n] = splitPreference(pref)
            parts = split(pref, "/");
            g = char(parts(1)); n = char(parts(2));
        end
    end

    properties (Access = private)
        saved = {}
    end
end

function L = localListing(folder)
%LOCALLISTING Every file below folder with its size and date: what "left exactly as it was" compares.
d = dir(fullfile(folder, '**', '*'));
d = d(~[d.isdir]);
L = sort(string(fullfile({d.folder}, {d.name})) + " " + string([d.bytes]) + " " + string([d.datenum]));
end

function localWrite(file, text)
if ~isfolder(fileparts(file)), mkdir(fileparts(file)); end
fid = fopen(file, 'w'); fwrite(fid, text); fclose(fid);
end

function localRmpref(g, n)
if ispref(g, n), rmpref(g, n); end
end
