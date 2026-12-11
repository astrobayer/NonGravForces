classdef tNgfDataPool < NgfTestCase
%TNGFDATAPOOL Tests of NonGravForces.dataPool and of setup_NonGravForces checking the pool (it downloads nothing).
%   The convention (docs/DATA_POOL.md, 2.0.0): the helper NonGravForces.dataPool returns the argument, else
%   DATAPOOL, else refuses; the root is an absolute path of an existing folder; no preference is read or
%   written, and no toolbox function calls the helper. setup_NonGravForces inspects the folder given as
%   'DataPool' only, prints per product [ok] or where to download it, and never fails for missing data.
%   Each test sets DATAPOOL itself and restores it on teardown; the setup tests pass 'Save' false.
% Created 2026-11-08 by Claude Opus 5.5 (Anthropic); the download-free setup (1.0.0) 2026-11-30; the
% unified setup, no preference, absolute pools (2.0.0) 2026-12-11 by Claude Opus 5.5 (Anthropic).

    methods (Test, TestTags = {'contract'})
        function dataPoolContract(tc)
            % THE HELPER (2.0.0): the argument, else DATAPOOL, else a refusal (or "" with Required false);
            % the root must be an absolute path of an existing folder. No preference is read or written.
            a = tc.freshPool(); b = tc.freshPool();
            tc.environment(a);
            tc.verifyEqual(NonGravForces.dataPool(), a, 'DATAPOOL when no argument is given');
            tc.verifyEqual(NonGravForces.dataPool(b), b, 'the explicit argument comes first');
            tc.environment("");
            tc.verifyErrorId(@() NonGravForces.dataPool(), "NonGravForces:dataPool:dataPoolUnset");
            tc.verifyErrorId(@() NonGravForces.dataPool("", 'Option', "Pool"), "NonGravForces:dataPool:dataPoolUnset");
            tc.verifyEqual(NonGravForces.dataPool("", 'Required', false), "", 'Required false names no pool rather than refusing');
            tc.verifyErrorId(@() NonGravForces.dataPool("relative/pool"), "NonGravForces:dataPool:inputPathNotAbsolute");
            tc.verifyErrorId(@() NonGravForces.dataPool(fullfile(a, "absent")), "NonGravForces:dataPool:dataNoSuchFolder");
            tc.environment("relative");
            tc.verifyErrorId(@() NonGravForces.dataPool(), "NonGravForces:dataPool:inputPathNotAbsolute");   % DATAPOOL is held to the same rule
            % the options of the preference era are gone
            tc.verifyError(@() NonGravForces.dataPool(a, 'Remember', true), ?MException);
            tc.verifyError(@() NonGravForces.dataPool(a, 'Preference', "x/y"), ?MException);
        end

        function setupBuildSaveContract(tc)
            % 'Build' takes three values, "never" only checks (one record per buildMex target, nothing
            % compiled); 'Save' false writes nothing that outlives the session (info.saved false). The
            % download options of 0.x are unknown names (refused by MATLAB since 2.0.0).
            tc.verifyError(@() setup_NonGravForces('Build', "sometimes"), 'MATLAB:validators:mustBeMember');
            for g = ["FetchMsis" "FetchData" "PoolDays" "Downloader"]
                tc.verifyError(@() setup_NonGravForces(g, "never", 'Save', false, 'Build', "never"), ?MException);
            end
            tc.verifyErrorId(@() tc.setup('DataPool', "relative"), "NonGravForces:setup_NonGravForces:inputPathNotAbsolute");
            tc.verifyErrorId(@() tc.setup('DataPool', fullfile(tc.freshPool(), "absent")), "NonGravForces:setup_NonGravForces:dataNoSuchFolder");
            pool = tc.freshPool();
            info = tc.setup('DataPool', pool);
            tc.verifyFalse(info.saved);
            tc.verifyEqual(info.dataPool, pool);
            check = NonGravForces.buildMex('Check', true, 'DataPool', NgfTestCase.modelPool());
            tc.verifyEqual([info.build.target], [check.target]);
            tc.verifyTrue(all(ismember([info.build.action], ["current" "not built"])), strjoin([info.build.action], " | "));
            tc.verifyTrue(all(isfield(info, ["root" "version" "dataPool" "saved" "dependencies" "build" "mex" ...
                "catalog" "missing" "report"])));
            % an empty pool holds nothing: every product is missing, and setup does not fail for it
            tc.verifyEqual(info.missing, info.catalog.id');
        end

        function dataPoolArchiveContract(tc)
            % THE LEVEL-1B DAY AS DOWNLOADED (docs/DATA_POOL.md sections 2 and 3, revision of 2026-12-01):
            % a day archive gracefo_1B_<day>_RL04.ascii.noLRI.tgz built from the committed excerpts (in a
            % sub-folder: the readers must not assume the archive's inner layout) in a temporary pool's year
            % folder. gracefoReading.poolFiles, which the tools and tutorial 14 call, returns its members from
            % the pool's cache; NonGravForces' readers read them to the same numbers as the excerpts; the
            % product folder keeps the archive alone; the catalogue reports the product [ok]; and a day
            % without an archive is refused with gracefoReading's identifier.
            root = string(fileparts(fileparts(mfilename('fullpath'))));
            pool = tc.freshPool();
            year = fullfile(pool, "GRACEFO", "L1B", "RL04", "2020");
            mkdir(year);
            stage = string(tempname);
            mkdir(fullfile(stage, "gracefo_1B_2020-01-01_RL04"));
            tc.addTeardown(@() rmdir(stage, 's'));
            members = ["ACT1B" "GNV1B" "SCA1B"] + "_2020-01-01_C_04.txt";
            for m = members
                copyfile(fullfile(root, "data", "samples", m), fullfile(stage, "gracefo_1B_2020-01-01_RL04", m));
            end
            arc = fullfile(year, "gracefo_1B_2020-01-01_RL04.ascii.noLRI.tgz");
            tar(char(arc), {'gracefo_1B_2020-01-01_RL04'}, char(stage));
            f = gracefoReading.poolFiles("GRACEFO-L1B", "2020-01-01", 'DataPool', pool, 'Pattern', "ACT1B_*_C_04.txt");
            tc.assertNumElements(f, 1);
            tc.verifyTrue(startsWith(f, string(fullfile(pool, "cache")) + filesep), f + " is not in the pool's cache");
            [ep, a] = NonGravForces.io.readACC1B(f);
            [ep0, a0] = NonGravForces.io.readACC1B(fullfile(root, "data", "samples", members(1)));
            tc.verifyEqual(a, a0);
            tc.verifyEqual(ep.sec, ep0.sec);
            all3 = gracefoReading.poolFiles("GRACEFO-L1B", "2020-01-01", 'DataPool', pool, 'Pattern', "*_2020-01-01_C_04.txt");
            [~, n, e] = fileparts(all3);
            tc.verifyEqual(sort(n(:) + e(:)), sort(members(:)), 'the day''s three members, found below the cache');
            d = dir(fullfile(year, '**', '*'));
            tc.verifyEqual(string({d(~[d.isdir]).name}), "gracefo_1B_2020-01-01_RL04.ascii.noLRI.tgz", ...
                'a reader wrote into the product folder');
            T = NonGravForces.dataCatalog('DataPool', pool);
            tc.verifyTrue(T.present(T.id == "l1b"));
            % a day without an archive is refused (gracefoReading >= 3.0; poolFiles:Missing before 3.0)
            tc.verifyError(@() gracefoReading.poolFiles("GRACEFO-L1B", "2020-01-02", 'DataPool', pool), ...
                'gracefoReading:poolFiles:missingArchive');
        end

        function setupWithoutPoolContract(tc)
            % WITHOUT 'DataPool' setup inspects nothing and does not fail, WHATEVER DATAPOOL SAYS (2.0.0:
            % nothing is looked up): it prints the catalogue with <pool>.
            tc.environment(tc.freshPool());
            [~, expected] = NonGravForces.dataCatalog();
            tc.verifyTrue(startsWith(expected, "Data (no folder inspected"), expected);
            tc.verifyFalse(contains(expected, "[ok]"));
            info = [];
            out = evalc('info = tc.setup(''Verbose'', true);');
            tc.verifyEqual(info.dataPool, "", 'DATAPOOL was read by the setup');
            tc.verifyEqual(info.report, expected);
            tc.verifyTrue(contains(out, expected), 'setup printed the catalogue');
            tc.verifyEqual(info.missing, info.catalog.id');
        end
    end

    methods (Test, TestTags = {'contract'})   % two full setups: ~13 s, too slow for the PR tier
        function setupVerboseContract(tc)
            % 'Verbose' false PRINTS NOTHING, the build step included; 'Verbose' true prints the path, the
            % MEX state and the catalogue. An empty pool holds no model source, so "auto" builds nothing
            % new there (the kernel needs none and is current after runTest_NonGravForces).
            pool = tc.freshPool();
            info = [];
            quiet = evalc('info = setup_NonGravForces(''Verbose'', false, ''Build'', "auto", ''Save'', false, ''DataPool'', pool);');
            tc.verifyEqual(quiet, '', 'setup printed with Verbose false');
            tc.verifyEqual(info.dataPool, pool);
            loud = evalc('info = setup_NonGravForces(''Verbose'', true, ''Build'', "never", ''Save'', false, ''DataPool'', pool);');
            tc.verifyTrue(contains(loud, "PATH ") && contains(loud, "MEX ") && contains(loud, "Data (pool"), loud);
        end

    end

    methods (Test, TestTags = {'robustness'})
        function buildMexPlainTarRobustness(tc)
            % A MODEL SOURCE PLACED AS A PLAIN .tar IS READ like a .tgz: poolExtract opens .tar, and until
            % 1.1.0 buildMex did not look for one, so the model read as absent. The four HWM14 files (dummy
            % bytes: 'Check' only digests them) as hwm14.tar in one pool and as hwm14.tgz in another give the
            % same files, the same digest, from the pool's cache.
            names = ["hwm14.f90" "hwm123114.bin" "dwm07b104i.dat" "gd2qd.dat"];
            stage = string(tempname);
            mkdir(stage);
            tc.addTeardown(@() rmdir(stage, 's'));
            for n = names
                localWrite(fullfile(stage, n), char("dummy " + n));
            end
            r = struct('tar', [], 'tgz', []);
            for kind = ["tar" "tgz"]
                pool = tc.freshPool();
                mkdir(fullfile(pool, "ModelSources", "hwm14"));
                tar(char(fullfile(pool, "ModelSources", "hwm14", "hwm14." + kind)), cellstr(names), char(stage));
                r.(kind) = NonGravForces.buildMex('Check', true, 'Target', "hwm14", 'DataPool', pool);
                tc.verifyTrue(r.(kind).sourcesPresent, "hwm14 placed as a ." + kind + " was not found");
                tc.verifyTrue(startsWith(r.(kind).sourceDir, fullfile(pool, "cache")), r.(kind).sourceDir);
            end
            tc.verifyEqual(r.tar.sourceDigest, r.tgz.sourceDigest, 'the .tar and the .tgz hold the same files');
        end

        function dataPoolRobustness(tc)
            % blanks are no name; surrounding blanks are not part of a name; a char argument is a name too
            a = tc.freshPool();
            tc.environment("   ");
            tc.verifyErrorId(@() NonGravForces.dataPool(), "NonGravForces:dataPool:dataPoolUnset");
            tc.verifyErrorId(@() NonGravForces.dataPool("  "), "NonGravForces:dataPool:dataPoolUnset");
            tc.verifyEqual(NonGravForces.dataPool("  " + a + "  "), a);
            tc.verifyEqual(NonGravForces.dataPool(char(a)), a, 'a char argument is a name too');
            tc.environment("  " + a + "  ");
            tc.verifyEqual(NonGravForces.dataPool(), a);
            % a file is not a pool
            f = fullfile(a, "file.txt"); localWrite(f, 'x');
            tc.verifyErrorId(@() NonGravForces.dataPool(f), "NonGravForces:dataPool:dataNoSuchFolder");
        end
    end

    methods (Test, TestTags = {'reference'})
        function dataPoolDocReference(tc)
            % docs/DATA_POOL.md: sections 1-5 are the convention (headings checked here; sections 4 and 5
            % are the plan of 2026-11-29's text, the same in every repository), and section 6 lists every
            % catalogue id with the catalogue's folder, source, files, owner and licence -- so the
            % document and NonGravForces.dataCatalog cannot drift apart unnoticed (the plan's D3).
            here = fileparts(mfilename('fullpath'));
            doc = string(splitlines(fileread(fullfile(fileparts(here), 'docs', 'DATA_POOL.md'))));
            heads = doc(startsWith(doc, "## "));
            tc.verifyEqual(extractBefore(heads + " ", " ")', repmat("##", 1, 6));
            tc.verifyEqual(extractBetween(heads, "## ", ".")', string(1:6));
            tc.verifyEqual(heads(4), "## 4. One documenting toolbox per product");
            tc.verifyEqual(heads(5), "## 5. One setup and one test entry point");
            % SECTIONS 1-5 ARE THE COMMON TEXT, word for word: SHA-256 of "## 1. One root" up to "## 6.",
            % trailing blank lines dropped, by gracefoReading's rule (its testDataPoolConvention, 4.1.0)
            i0 = find(startsWith(doc, "## 1. One root"), 1); i6 = find(startsWith(doc, "## 6."), 1);
            common = doc(i0:i6 - 1);
            while ~isempty(common) && strlength(strtrim(common(end))) == 0, common(end) = []; end
            bytes = unicode2native(char(strjoin(common, newline) + newline), 'UTF-8');
            md = java.security.MessageDigest.getInstance('SHA-256');
            md.update(typecast(bytes(:), 'int8'));
            tc.verifyEqual(string(sprintf('%02x', typecast(md.digest(), 'uint8'))), ...
                "2bc851fc12ad51d49567ef9ed0f78d8d138f9d76c328036329894d09aa2713f7", ...
                'docs/DATA_POOL.md sections 1-5 differ from the common text (2026-12-11, bare file names)');
            s6 = doc(find(startsWith(doc, "## 6."), 1):end);
            T = NonGravForces.dataCatalog();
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
            % (1) HOW THE ROOT IS NAMED CHANGES NOTHING: 'DataPool' and NonGravForces.dataPool() of DATAPOOL
            % naming the same folder give setup the same catalogue and report. (2) Placing one product's
            % files flips exactly that product to [ok]. (3) setup prints the catalogue's report as it is.
            % (4) The toolbox's data folder is left exactly as it was.
            root = string(fileparts(fileparts(mfilename('fullpath'))));
            before = localListing(fullfile(root, 'data'));
            pool = tc.freshPool();
            T0 = NonGravForces.dataCatalog('DataPool', pool);
            localWrite(fullfile(pool, "SpaceWeather", "SW-All.csv"), 'placeholder');
            tc.environment("");
            a = tc.setup('DataPool', pool);
            tc.environment(pool);
            b = [];
            out = evalc('b = tc.setup(''Verbose'', true, ''DataPool'', NonGravForces.dataPool());');
            tc.verifyEqual([a.dataPool b.dataPool], [pool pool]);
            tc.verifyEqual(b.catalog, a.catalog, 'the helper and the folder give the same catalogue');
            tc.verifyEqual(b.report, a.report);
            tc.verifyEqual(setdiff(T0.id(~T0.present), string(a.missing)')', "spaceweather");
            tc.verifyTrue(contains(a.report, "  [ok]      " + a.catalog.description(a.catalog.id == "spaceweather")));
            [~, r] = NonGravForces.dataCatalog('DataPool', pool);
            tc.verifyEqual(a.report, r, 'setup reports what the catalogue reports');
            tc.verifyTrue(contains(out, r), 'setup PRINTS the catalogue''s report');
            tc.verifyEqual(localListing(fullfile(root, 'data')), before, 'the toolbox data folder changed');
        end
    end

    methods (Access = private)
        function info = setup(~, varargin)
            % setup_NonGravForces off the compiler and the user's saved state.
            args = NgfTestCase.setupOffline(varargin{:});
            info = setup_NonGravForces(args{:});
        end
        function pool = freshPool(tc)
            pool = string(tempname);
            mkdir(pool);
            tc.addTeardown(@() rmdir(pool, 's'));
        end
        function environment(tc, datapool)
            % Set DATAPOOL ("" unsets it); the first call of a test registers its restoration.
            if isempty(tc.saved)
                tc.saved = {isenv('DATAPOOL'), getenv('DATAPOOL')};
                saved = tc.saved;
                tc.addTeardown(@() localRestore(saved{:}));
            end
            if strlength(datapool) > 0, setenv('DATAPOOL', char(datapool)); else, unsetenv('DATAPOOL'); end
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

function localRestore(had, value)
if had, setenv('DATAPOOL', value); else, unsetenv('DATAPOOL'); end
end
