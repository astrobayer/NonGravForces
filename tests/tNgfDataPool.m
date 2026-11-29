classdef tNgfDataPool < NgfTestCase
%TNGFDATAPOOL Tests of NonGravForces.dataPool and of setupNonGravForces writing every data file into the pool.
%   The convention (docs/DATA_POOL.md, approved 2026-11-28): the pool root is the explicit argument,
%   else DATAPOOL, else the preference astrobayer/dataPool, else (one release, with a warning)
%   READING_DATA_POOL, else a refusal; everything downloaded that is data goes below it, laid out by
%   product, each product fetched by its one owner, and nothing falls back to the toolbox folder.
%   Each test sets both environment variables itself and restores them on teardown. The resolver's
%   own tests name a PRIVATE preference ('Preference'), so the user's astrobayer/dataPool is neither
%   read nor written; the setup tests that need "no pool at all" hold the user's preference aside
%   and put it back on teardown (setup has no hook for it, on purpose). setup always runs offline:
%   'Build' "never", 'Save' false and a Downloader that refuses or answers from fixtures.
% Created 2026-11-08 by Claude Opus 5.5 (Anthropic); the 2026-11-28 convention (preference, deprecated
% fallback, owners' fetches, default extent, Build, Save, the size line) by Claude Opus 5.5 (Anthropic).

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
            % called: info.saved false) nor the preference, although 'DataPool' is given; no pool WARNS.
            tc.verifyError(@() setupNonGravForces('Build', "sometimes"), 'MATLAB:validators:mustBeMember');
            pool = tc.freshPool();
            before = tc.sharedPreference();
            info = tc.setup('DataPool', pool, 'FetchMsis', "never", 'FetchData', "never", 'FetchKernels', "never", ...
                'FetchGroops', "never", 'FetchPool', "never");
            tc.verifyFalse(info.saved);
            tc.verifyEqual(tc.sharedPreference(), before, "'Save' false wrote the preference astrobayer/dataPool");
            check = NonGravForces.buildMex('Check', true);
            tc.verifyEqual([info.build.target], [check.target]);
            tc.verifyTrue(all(ismember([info.build.action], ["current" "not built"])), strjoin([info.build.action], " | "));
            tc.verifyEqual([info.build.action] == "current", [check.upToDate]);
            % every setting "never": nothing to download, and the size line says 0 MB
            tc.verifyEqual(info.download_MB, 0);
            tc.holdPreferenceAside();
            tc.environment("", "");
            info = tc.verifyWarning(@() tc.setup('FetchMsis', "never"), "setupNonGravForces:noDataPool");
            tc.verifyEqual(info.dataPool, "");
            tc.verifyEqual(info.download_MB, 0, 'without a pool no data download is counted (the model sources are present or never)');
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
            % a pool that does not exist yet is still the pool: setup creates the product folders
            missing = string(tempname);
            tc.verifyEqual(NonGravForces.dataPool(missing, 'Preference', pref), missing);
            tc.verifyFalse(isfolder(missing), 'resolving a name creates nothing');
            % Remember with an empty argument writes nothing
            tc.environment("E:\poolA", "");
            NonGravForces.dataPool("", 'Preference', pref, 'Remember', true);
            tc.verifyFalse(ispref(g, n));
        end
    end

    methods (Test, TestTags = {'precision'})
        function setupOwnersPrecision(tc)
            % ONE OWNER PER PRODUCT (DATA_POOL.md section 4), with an injected Downloader that answers
            % from fixtures. EOP is asked of referenceSystem.downloadEop and the kernel of
            % referenceSystem.downloadKernels (their pseudo-URLs), never of a host of this toolbox's own;
            % each reply is judged by its CONTENT before it replaces anything: the committed finals2000A
            % excerpt is kept in <pool>/EOP, an HTML page served for SW-All is discarded, and a kernel whose
            % SHA-256 is not the pin leaves <pool>/SPICE empty.
            pool = tc.freshPool();
            here = fileparts(mfilename('fullpath'));
            eop = fullfile(fileparts(here), 'data', 'eop', 'finals2000A_2019-09_2020-03.all');
            tc.assumeTrue(isfile(eop), 'the committed finals2000A excerpt');
            asked = strings(0, 1);
            function fake(file, url)
                asked(end+1, 1) = string(url);
                switch string(url)
                    case "referenceSystem.downloadEop(finals2000A)", copyfile(eop, file);
                    case "referenceSystem.downloadKernels(de440s.bsp)", localWrite(file, 'not a kernel');
                    otherwise, localWrite(file, '<html><body>503 Service Unavailable</body></html>');
                end
            end
            info = tc.setup('DataPool', pool, 'Items', ["eop" "spaceweather" "de440"], 'FetchMsis', "never", ...
                'FetchPool', "never", 'FetchGroops', "never", 'Downloader', @fake);
            tc.verifyEqual(sort(asked), sort(["referenceSystem.downloadEop(finals2000A)"; ...
                "https://celestrak.org/SpaceData/SW-All.csv"; "referenceSystem.downloadKernels(de440s.bsp)"]), ...
                'exactly the three selected sources were asked for, EOP and the kernel of their owner');
            rec = @(id) info.data.items([info.data.items.id] == id);
            e = rec("eop");
            tc.verifyEqual(e.action, "fetched");
            tc.verifyEqual(e.source, "referenceSystem.downloadEop(finals2000A)");
            tc.verifyEqual(e.file, string(fullfile(pool, "EOP", "finals2000A.all")));
            tc.verifyEqual(fileread(e.file), fileread(eop), 'the owner''s file, byte for byte');
            s = rec("spaceweather");
            tc.verifyTrue(startsWith(s.action, "failed: the server's reply is not the expected product"), s.action);
            tc.verifyFalse(isfile(fullfile(pool, "SpaceWeather", "SW-All.csv")), 'a rejected reply replaced nothing');
            k = rec("de440");
            tc.verifyTrue(startsWith(k.action, "failed: SHA-256"), k.action);
            tc.verifyEqual(k.source, "referenceSystem.downloadKernels(de440s.bsp)");
            tc.verifyFalse(isfile(fullfile(pool, "SPICE", "de440s.bsp")), 'a kernel failing its pin is never written');
            % THE SECOND DOWNLOAD IS GONE: no host of finals2000A is named in setup any more
            txt = fileread(which('setupNonGravForces'));
            tc.verifyFalse(contains(txt, "https://datacenter.iers.org"), 'setup still downloads finals2000A itself');
            tc.verifyFalse(contains(txt, "maia.usno.navy.mil"), 'setup names referenceSystem''s EOP host');
            % the size printed first is the catalogue's: 3 selected sources, one file each
            T = info.catalog;
            tc.verifyEqual(info.download_MB, sum(T.download_MB(ismember(T.id, ["eop" "spaceweather" "de440"]))), 'AbsTol', 1e-9);
        end
    end

    methods (Test, TestTags = {'reference'})
        function dataPoolDocReference(tc)
            % docs/DATA_POOL.md: sections 1-5 are the convention (headings checked here; their text is
            % copied verbatim from toolboxInstaller's DATA_POOL_CONVENTION.md), and section 6 lists every
            % catalogue id with the catalogue's folder, owner and fetcher -- so the document and
            % NonGravForces.fetchCatalog cannot drift apart unnoticed.
            here = fileparts(mfilename('fullpath'));
            doc = string(splitlines(fileread(fullfile(fileparts(here), 'docs', 'DATA_POOL.md'))));
            heads = doc(startsWith(doc, "## "));
            tc.verifyEqual(extractBefore(heads + " ", " ")', repmat("##", 1, 6));
            tc.verifyEqual(extractBetween(heads, "## ", ".")', string(1:6));
            s6 = doc(find(startsWith(doc, "## 6."), 1):end);
            T = NonGravForces.fetchCatalog();
            for k = 1:height(T)
                row = s6(startsWith(s6, "| `" + T.id(k) + "` |"));
                tc.assertNumElements(row, 1, "section 6 has no row for " + T.id(k));
                cells = strtrim(split(extractBetween(row, 2, strlength(row) - 1), "|"));
                tc.verifyEqual(erase(cells(2), "`"), T.folder(k), T.id(k) + ": folder");
                tc.verifyEqual(cells(3), T.owner(k), T.id(k) + ": owner");
                tc.verifyEqual(erase(cells(4), "`"), T.fetcher(k), T.id(k) + ": fetcher");
                tc.verifyEqual(cells(5), T.source(k), T.id(k) + ": host");
                tc.verifyEqual(cells(7), T.licence(k), T.id(k) + ": licence");
            end
        end
    end

    methods (Test, TestTags = {'metamorphic'})
        function dataPoolMetamorphic(tc)
            % (1) HOW THE ROOT IS NAMED CHANGES NOTHING: 'DataPool' and DATAPOOL naming the same folder
            % give setup the same root and the same records. (2) Every data file setup keeps lies below
            % that root, in the product folder of the convention, and none below the toolbox. (3) Without
            % any name, every data step is skipped -- with every Fetch setting "ifMissing", so a fallback
            % to the toolbox would have had every chance (the Downloader refuses, so a fetch would read
            % "failed") -- it warns, and the toolbox's data folder is left exactly as it was.
            pool = tc.freshPool();
            % placeholders where the convention puts each product (presence is by exact file; the
            % kernel's is then refused by its digest, which proves it was looked for in SPICE)
            day = fullfile(pool, "GRACEFO", "L1B", "RL04", "2020", "2020-01-01");
            ceres = ["rsut" "rlut" "rsdt"] + "_mon_CERES-EBAF-4-2-1_NASA-GISS_gn_200003-202509.nc";
            files = [fullfile(pool, "EOP", "finals2000A.all"), fullfile(pool, "SpaceWeather", "SW-All.csv"), ...
                fullfile(pool, "IGRF", "igrf14coeffs.txt"), fullfile(day, ["GNV1B" "SCA1B" "MAG1B"] + "_2020-01-01_C_04.txt"), ...
                fullfile(pool, "CERES", "EBAF", ceres), fullfile(pool, "SPICE", "de440s.bsp")];
            for f = files
                if ~isfolder(fileparts(f)), mkdir(fileparts(f)); end
                localWrite(f, 'placeholder');
            end
            never = {'FetchMsis', "never", 'FetchData', "never", 'FetchKernels', "never", 'FetchGroops', "never", 'FetchPool', "never"};
            ids = ["eop" "spaceweather" "igrf" "l1b-reference" "ceres" "de440"];
            tc.environment("", "");
            a = tc.setup(never{:}, 'DataPool', pool);
            tc.environment(pool, "");
            b = tc.setup(never{:});
            tc.verifyEqual([a.dataPool b.dataPool], [pool pool]);
            tc.verifyEqual(b.data.items, a.data.items, 'DATAPOOL and DataPool give the same records');
            recs = a.data.items(ismember([a.data.items.id], ids));
            tc.verifyEqual(numel(recs), 1 + 1 + 1 + 1 + 3 + 1, 'one record per file, the Level-1B day one record');
            root = string(fileparts(fileparts(mfilename('fullpath'))));
            for r = recs(ismember([recs.id], ids(1:5)))
                tc.verifyEqual(r.action, "present", r.name + " was not found where the convention puts it");
                kept = splitlines(r.file);
                tc.verifyTrue(all(startsWith(kept, pool)), r.name + " is not below the pool");
                tc.verifyFalse(any(startsWith(kept, root)), r.name + " is below the toolbox");
            end
            tc.verifyEqual(extractBefore(recs([recs.id] == "l1b-reference").file, newline), fullfile(day, "GNV1B_2020-01-01_C_04.txt"));
            k = recs([recs.id] == "de440");
            tc.verifyTrue(startsWith(k.action, "failed: the file on disk has SHA-256"), ...
                "the placeholder in <pool>/SPICE was not the file the kernel step judged: " + k.action);
            % (3) no name at all
            tc.holdPreferenceAside();
            before = localListing(fullfile(root, 'data'));
            tc.environment("", "");
            d = tc.verifyWarning(@() tc.setup('FetchMsis', "never", 'FetchGroops', "ifMissing", ...
                'FetchData', "ifMissing", 'FetchKernels', "ifMissing", 'FetchPool', "ifMissing"), "setupNonGravForces:noDataPool");
            tc.verifyEqual(d.dataPool, "");
            skip = "skipped: DATAPOOL is not set -> set the DATAPOOL environment variable or pass 'DataPool'";
            tc.verifyTrue(all([d.data.items.action] == skip), strjoin(unique([d.data.items.action]), " | "));
            tc.verifyTrue(all([d.data.items.file] == ""));
            tc.verifyTrue(all(ismember(ids, [d.data.items.id])), 'every data source says it was skipped');
            tc.verifyEqual(localListing(fullfile(root, 'data')), before, 'the toolbox data folder changed');
        end

        function setupDefaultsMetamorphic(tc)
            % THE DEFAULT EXTENT IS THE CATALOGUE'S (R1): setup without a selection plans exactly what
            % NonGravForces.fetchCatalog expands from its declared defaults, and passing those defaults
            % explicitly changes no record. By hand: the reference days 2008-01-01 and 2020-01-01..03, the
            % months 2020-01 (PoolMonths, SwarmMonths) and 2008-01, 2020-01 (DensityMonths). ONE RECORD PER
            % SOURCE: the Swarm month 2020-01, named by PoolDays, PoolMonths and SwarmMonths, is listed
            % once per satellite.
            [~, ~, d] = NonGravForces.fetchCatalog();
            tc.verifyEqual(d, struct('PoolDays', ["2008-01-01" "2020-01-01" "2020-01-02" "2020-01-03"], ...
                'PoolMonths', "2020-01", 'SwarmMonths', "2020-01", 'DensityMonths', ["2008-01" "2020-01"]));
            pool = tc.freshPool();
            never = {'DataPool', pool, 'FetchMsis', "never", 'FetchData', "never", 'FetchKernels', "never", ...
                'FetchGroops', "never", 'FetchPool', "never"};
            a = tc.setup(never{:});
            b = tc.setup(never{:}, 'PoolDays', d.PoolDays, 'PoolMonths', d.PoolMonths, 'SwarmMonths', d.SwarmMonths, ...
                'DensityMonths', d.DensityMonths);
            [~, plan] = NonGravForces.fetchCatalog('PoolDays', d.PoolDays, 'PoolMonths', d.PoolMonths, ...
                'SwarmMonths', d.SwarmMonths, 'DensityMonths', d.DensityMonths);
            tc.verifyEqual(rmfield(a.plan, 'today'), rmfield(plan, 'today'));
            tc.verifyEqual(a.data.items, b.data.items);
            ids = [a.data.items.id];
            src = [a.data.items.source];
            tc.verifyEqual(numel(unique(ids + " " + src)), numel(ids), 'one record per (id, source)');
            tc.verifyEqual(nnz(ids == "swarm"), 3, 'Swarm 2020-01, three satellites, once');
            tc.verifyEqual(nnz(ids == "toleos"), 3, '2008-01 CHAMP and GRACE-A, 2020-01 GRACE-FO 1');
            tc.verifyEqual(nnz(ids == "pool-l1b"), 31);
            % the size line of the defaults, with every setting at ITS default, is the catalogue's sum
            T = a.catalog;
            expected = sum(T.count .* T.download_MB);
            tc.verifyGreaterThan(expected, 7000, 'the whole default installation is several GB');
            tc.verifyLessThan(expected, 8000);
        end
    end

    methods (Access = private)
        function info = setup(~, varargin)
            % setupNonGravForces off the network, the compiler and the user's saved state.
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
        function holdPreferenceAside(tc)
            % The user's astrobayer/dataPool, removed for this test and put back exactly on teardown.
            if ispref('astrobayer', 'dataPool')
                v = getpref('astrobayer', 'dataPool');
                tc.addTeardown(@() setpref('astrobayer', 'dataPool', v));
                rmpref('astrobayer', 'dataPool');
            end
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
fid = fopen(file, 'w'); fwrite(fid, text); fclose(fid);
end

function localRmpref(g, n)
if ispref(g, n), rmpref(g, n); end
end
