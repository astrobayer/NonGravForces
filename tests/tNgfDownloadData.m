classdef tNgfDownloadData < NgfTestCase
%TNGFDOWNLOADDATA Tests of NonGravForces.downloadData, the one unit that reaches the network.
%   NO TEST HERE REACHES THE NETWORK: every call either sets each Fetch option to "never" or injects
%   a Downloader that answers from the committed excerpts (localServer) or refuses (localRefuse).
%   The pool is a fresh temporary folder per test, so nothing is present unless a test puts it there.
% Created 2026-12-01 by Claude Opus 5.5 (Anthropic); the plan and transfer tests ported from tNgfFetchCatalog
% and tNgfDataPool of 0.22.0, where they tested setupNonGravForces' downloads.
    properties (Constant)
        % A fixed 'Today': "all" and "in the future" are judged against it.
        Today = datetime(2026, 11, 6)
    end

    methods (Test, TestTags = {'contract'})
        function downloadDataContract(tc)
            pool = tc.freshPool();
            info = tc.never('DataPool', pool);
            tc.verifyEqual(sort(string(fieldnames(info)))', sort(["dataPool" "download_MB" "sources" "models" ...
                "modelsLeftOut" "items" "catalog" "plan"]));
            tc.verifyEqual(info.dataPool, pool);
            tc.verifyEqual(info.download_MB, 0, 'every setting "never": nothing to download');
            tc.verifyEqual(string(info.catalog.Properties.VariableNames), ...
                ["id" "product" "group" "setting" "parameter" "download_MB" "selected" "count"]);
            tc.verifyEqual(numel(unique(info.catalog.id)), height(info.catalog), 'download ids are unique');
            tc.verifyEqual([info.sources.id], ["nrlmsise00" "nrlmsis21" "hwm14" "dtm2020"]);
            tc.verifyEqual(sort(string(fieldnames(info.items)))', sort(["name" "action" "file" "source" "id"]));
            tc.verifyTrue(all(ismember([info.items.id], info.catalog.id)), 'every record carries a download id');
            % THE SETTING OF EVERY ID IS ONE OF THE UNIT'S OWN OPTIONS, read from its arguments block
            txt = fileread(which('NonGravForces.downloadData'));
            for s = unique(info.catalog.setting)'
                tc.verifyTrue(contains(txt, "options." + s + " (1,1) string"), s + " is not an option of downloadData");
            end
            % Verbose false prints nothing
            out = evalc('tc.never(''DataPool'', pool);');
            tc.verifyEqual(out, '', 'Verbose false must print nothing');
            % NOTHING IN THE TOOLBOX CALLS IT: not the setup, not the gate (owner, 2026-12-01)
            root = fileparts(fileparts(mfilename('fullpath')));
            for f = ["setupNonGravForces.m" "ciGate.m" "tests/runNgfTests.m"]
                code = localCode(fullfile(root, f));
                tc.verifyFalse(contains(code, "downloadData"), f + " calls downloadData");
            end
            % every documented identifier fires, each before any transfer
            f = @(varargin) NonGravForces.downloadData('DataPool', pool, 'Verbose', false, 'Today', tc.Today, ...
                'Downloader', @localRefuse, varargin{:});
            tc.verifyErrorId(@() f('PoolDays', "2020/01/01"), "NonGravForces:downloadData:inputSyntax");
            tc.verifyErrorId(@() f('PoolDays', "2021-02-29"), "NonGravForces:downloadData:inputSyntax");
            tc.verifyErrorId(@() f('PoolMonths', "2020-03..2020-01"), "NonGravForces:downloadData:inputRange");
            tc.verifyErrorId(@() f('PoolMonths', "2017-12"), "NonGravForces:downloadData:inputSpan");
            tc.verifyErrorId(@() f('SwarmMonths', "2013-12"), "NonGravForces:downloadData:inputSpan");
            tc.verifyErrorId(@() f('DensityMonths', "2026-08"), "NonGravForces:downloadData:inputSpan");
            tc.verifyErrorId(@() f('PoolDays', "2026-11-07"), "NonGravForces:downloadData:inputSpan");
            tc.verifyErrorId(@() f('Items', "nope"), "NonGravForces:downloadData:inputItems");
            tc.verifyErrorId(@() f('Items', "groops-grid", 'FetchGroops', "never"), "NonGravForces:downloadData:inputItemsNever");
            tc.verifyErrorId(@() f('Items', "nrlmsis21", 'Models', "nrlmsise00"), "NonGravForces:downloadData:inputModelsItems");
            tc.verifyErrorId(@() f('Downloader', 42), "NonGravForces:downloadData:inputDownloader");
            tc.verifyError(@() f('Models', "jb2008"), 'MATLAB:validators:mustBeMember');
            tc.verifyEqual(localListing(pool), strings(0, 1), 'a refused call wrote nothing');
            % NO POOL, NO TRANSFER: refused by the resolver (DATAPOOL and the preference held aside)
            tc.holdPoolAside();
            tc.verifyErrorId(@() NonGravForces.downloadData('Verbose', false, 'Downloader', @localRefuse), ...
                "NonGravForces:dataPool:dataPoolUnset");
        end

        function downloadDataFetchMsisDeprecatedName(tc)
            % FetchMsis IS FetchModels UNDER ITS OLD NAME (renamed 1.1.0: it governs all four model sources,
            % not NRLMSISE-00 alone): one warning, the same info bitwise; both together are refused.
            pool = tc.freshPool();
            new = tc.never('DataPool', pool);
            old = tc.verifyWarning(@() NonGravForces.downloadData('Verbose', false, 'Today', tc.Today, 'Downloader', @localRefuse, ...
                'FetchMsis', "never", 'FetchData', "never", 'FetchKernels', "never", 'FetchGroops', "never", ...
                'FetchPool', "never", 'DataPool', pool), 'NonGravForces:downloadData:deprecatedName');
            tc.verifyEqual(old, new);
            tc.verifyEqual(unique(new.catalog.setting(new.catalog.group == "Model sources")), "FetchModels");
            tc.verifyErrorId(@() tc.never('DataPool', pool, 'FetchMsis', "never"), "NonGravForces:downloadData:inputFetchModels");
        end

        function downloadDataCatalogIdsContract(tc)
            % 'Items' TAKES THE IDS setup PRINTS (NonGravForces.dataCatalog) as well as the download ids: a
            % catalogue id stands for every download id that serves the product (until 1.1.0 "l1b" or
            % "toleos-champ" were refused with inputItems). Refused transfers: nothing reaches the network.
            pool = tc.freshPool();
            f = @(items) NonGravForces.downloadData('DataPool', pool, 'Verbose', false, 'Today', tc.Today, ...
                'Downloader', @localRefuse, 'Items', items, 'PoolDays', "2020-01-01", 'PoolMonths', "2020-01", ...
                'SwarmMonths', strings(1, 0), 'DensityMonths', strings(1, 0));
            w = warning('off', 'NonGravForces:downloadData:incompleteFetch');
            restore = onCleanup(@() warning(w));
            a = f("l1b");
            tc.verifyEqual(a.plan.Items, ["l1b-reference" "pool-l1b"]);
            b = f(["l1b-reference" "pool-l1b"]);
            tc.verifyEqual(a.catalog, b.catalog, 'a catalogue id selects what its download ids select');
            c = f("toleos-champ");
            tc.verifyEqual(c.plan.Items, "toleos");
            d = f(["igrf" "l1b" "pool-l1b"]);
            tc.verifyEqual(d.plan.Items, ["igrf" "l1b-reference" "pool-l1b"]);
            % every catalogue id is served by some download id, so none is refused
            C = NonGravForces.dataCatalog();
            rows = d.catalog;
            for id = C.id'
                tc.verifyTrue(any(rows.id == id) || any(arrayfun(@(p) any(split(p) == id), rows.product)), id);
            end
            tc.verifyErrorId(@() f("nope"), "NonGravForces:downloadData:inputItems");
        end
    end

    methods (Test, TestTags = {'reference'})
        function downloadDataReference(tc)
            % THE DOWNLOADS AGREE WITH THE CATALOGUE setup PRINTS (NonGravForces.dataCatalog, R1):
            % (1) every download id names dataCatalog products, and every dataCatalog product is served by
            % some download id; (2) every pin dataCatalog records is the one this unit checks, and back;
            % (3) de440s.bsp's pin is the digest referenceSystem's own catalogue records (its owner).
            C = NonGravForces.dataCatalog();
            info = tc.never('DataPool', tc.freshPool());
            products = unique(split(join(info.catalog.product, " "), " "));
            tc.verifyTrue(all(ismember(products, C.id)), "download products not in dataCatalog: " + ...
                strjoin(setdiff(products, C.id), ", "));
            tc.verifyEqual(sort(C.id), sort(products), 'every catalogued product has a download');
            txt = string(fileread(which('NonGravForces.downloadData')));
            pinsHere = unique(string(regexp(txt, '[0-9a-f]{64}', 'match')));     % unique sorts
            pinsCat = unique(string(regexp(join(C.pin, " "), '[0-9a-f]{64}', 'match')));
            tc.verifyEqual(pinsHere, pinsCat, 'the SHA-256 pins of downloadData and dataCatalog differ');
            commit = regexp(C.pin(C.id == "nrlmsise00"), '[0-9a-f]{40}', 'match', 'once');
            tc.verifyTrue(contains(txt, "P.MSIS_COMMIT = """ + commit + """"), 'the NRLMSISE-00 commit differs');
            % every URL dataCatalog prints as "from" (not a pattern, not an owner's section) is where a
            % record of this unit's plan fetches from (its source begins with it)
            sources = [[info.sources.source], [info.items.source]];
            for k = 1:height(C)
                from = C.from(k);
                if startsWith(from, "see ") || contains(from, "<"), continue, end
                url = extractBefore(from + " ", " ");
                tc.verifyTrue(any(startsWith(sources, url)), C.id(k) + ": dataCatalog's source " + url + " is fetched by no record");
            end
            tc.assumeNotEmpty(which('referenceSystem.dataCatalogue'), 'referenceSystem on the path');
            R = referenceSystem.dataCatalogue();
            tc.verifyEqual(R.Sha256(R.File == "de440s.bsp"), ...
                string(regexp(C.pin(C.id == "de440"), '[0-9a-f]{64}', 'match', 'once')), ...
                'the pin and referenceSystem''s catalogue disagree on de440s.bsp');
        end
    end

    methods (Test, TestTags = {'precision'})
        function downloadDataPlanPrecision(tc)
            % Counts derived by hand for one selection; each line says how.
            info = tc.never('DataPool', tc.freshPool(), 'PoolDays', "2020-01-01..2020-01-31", ...
                'PoolMonths', "2020-01", 'SwarmMonths', "2019-12", 'DensityMonths', "2008-01");
            T = info.catalog;
            c = @(id) T.count(T.id == id);
            tc.verifyEqual(c("itsg"), 31 * 2 * 3);    % 31 days, two satellites, three products
            tc.verifyEqual(c("dst"), 2);              % 2020-01 and the month before it
            tc.verifyEqual(c("f30"), 2);              % the adjusted and the absolute file
            tc.verifyEqual(c("swarm"), 2 * 3);        % 2019-12 and 2020-01, three satellites
            tc.verifyEqual(c("toleos"), 1 + 2);       % 2020-01: GRACE-FO 1; 2008-01: CHAMP and GRACE-A
            tc.verifyEqual(c("pool-l1b"), 31);
            tc.verifyEqual([c("pool-spaceweather") c("pool-eop")], [1 1]);
            tc.verifyEqual([c("ceres") c("groops-syn1deg") c("groops-grid") c("de440")], [3 2 2 1]);
            % "all" months: 2018-06..2026-10 on Today = 2026-11-06 is 7 + 7*12 + 10 = 101 months;
            % days 2018-06-01..2026-10-31: 2018 214, 2019..2025 7 years with two leap days, 2026 304
            info = tc.never('DataPool', tc.freshPool(), 'PoolDays', strings(1, 0), 'PoolMonths', "all");
            tc.verifyNumElements(info.plan.PoolMonths, 101);
            tc.verifyEqual(info.plan.PoolMonths([1 end]), ["2018-06" "2026-10"]);
            tc.verifyEqual(info.catalog.count(info.catalog.id == "pool-l1b"), 214 + 7 * 365 + 2 + 304);
            % THE DEFAULT EXTENT IS 0.22.0's: the reference days, 2020-01, 2008-01; its size by hand is the
            % per-item sizes times the counts above at the defaults (7587 MB printed by 0.22.0's setup)
            info = tc.never('DataPool', tc.freshPool());
            tc.verifyEqual(info.plan.PoolDays, ["2008-01-01" "2020-01-01" "2020-01-02" "2020-01-03"]);
            tc.verifyEqual([info.plan.PoolMonths info.plan.SwarmMonths info.plan.DensityMonths], ...
                ["2020-01" "2020-01" "2008-01" "2020-01"]);
            T = info.catalog;
            tc.verifyEqual(round(sum(T.count .* T.download_MB)), 7587);
        end

        function downloadDataAsDownloadedPrecision(tc)
            % EVERY FILE IS WRITTEN AS A DOWNLOAD BY HAND GIVES IT (docs/DATA_POOL.md section 2, revision of
            % 2026-12-01). The Level-1B reference day, served by an injected Downloader as a .tgz built from
            % the committed excerpts (GNV1B, SCA1B, MAG1B of GRACE-C 2020-01-01), lands BYTE FOR BYTE as
            % <pool>/GRACEFO/L1B/RL04/2020/gracefo_1B_2020-01-01_RL04.ascii.noLRI.tgz, the only file in the
            % pool (no member cut out, no day folder); a second call finds it present and asks for nothing;
            % an archive that lacks a member is discarded and leaves nothing in the pool.
            root = string(fileparts(fileparts(mfilename('fullpath'))));
            full = localDayArchive(tc, root, ["GNV1B" "SCA1B" "MAG1B"]);
            short = localDayArchive(tc, root, ["GNV1B" "SCA1B"]);
            server = localArchiveServer(full);
            p = tc.freshPool();
            args = {'DataPool', p, 'Verbose', false, 'Today', tc.Today, 'Items', "l1b-reference", ...
                'PoolDays', strings(1, 0), 'PoolMonths', strings(1, 0), 'SwarmMonths', strings(1, 0), ...
                'DensityMonths', strings(1, 0), 'Downloader', server.get};
            info = NonGravForces.downloadData(args{:});
            r = info.items([info.items.id] == "l1b-reference");
            want = string(fullfile(p, "GRACEFO", "L1B", "RL04", "2020", "gracefo_1B_2020-01-01_RL04.ascii.noLRI.tgz"));
            tc.verifyEqual(r.action, "fetched");
            tc.verifyEqual(r.file, want);
            tc.verifyEqual(localBytes(want), localBytes(full), 'the archive was not kept as served');
            tc.verifyEqual(localListing(p), want, 'something besides the archive was written into the pool');
            tc.verifyEqual(server.asked(), "https://isdc-data.gfz.de/grace-fo/Level-1B/JPL/INSTRUMENT/RL04/2020/gracefo_1B_2020-01-01_RL04.ascii.noLRI.tgz");
            info = NonGravForces.downloadData(args{:});
            tc.verifyNumElements(server.asked(), 1, 'a present archive was fetched again');
            tc.verifyEqual(info.items([info.items.id] == "l1b-reference").action, "present");
            server.serve(short);
            q = tc.freshPool();
            args{2} = q;
            info = tc.verifyWarning(@() NonGravForces.downloadData(args{:}), "NonGravForces:downloadData:incompleteFetch");
            r = info.items([info.items.id] == "l1b-reference");
            tc.verifyTrue(startsWith(r.action, "incomplete:") && contains(r.action, "MAG1B"), r.action);
            tc.verifyEmpty(localListing(q), 'an incomplete archive was kept');
        end

        function downloadDataOwnersPrecision(tc)
            % ONE OWNER PER PRODUCT, AND A DOWNLOAD JUDGED BY ITS CONTENT, with a Downloader answering from
            % the committed excerpts: finals2000A is asked of referenceSystem.downloadData (which calls the
            % injected Downloader with IERS's url) and arrives byte for byte in <pool>/EOP; IGRF arrives
            % byte for byte; an HTML page served for SW-All is discarded; a kernel that is not de440s.bsp
            % never reaches <pool>/SPICE.
            tc.assumeNotEmpty(which('referenceSystem.downloadData'), 'referenceSystem on the path');
            pool = tc.freshPool();
            server = localServer(struct('swAll', "html"));
            st = warning('off', 'NonGravForces:downloadData:incompleteFetch');
            back = onCleanup(@() warning(st));
            info = NonGravForces.downloadData('DataPool', pool, 'Verbose', false, 'Today', tc.Today, ...
                'Items', ["eop" "spaceweather" "igrf" "de440"], 'Downloader', server.get);
            clear back
            asked = server.asked();
            tc.verifyNumElements(asked, 4, strjoin(asked, " | "));
            tc.verifyTrue(any(contains(asked, "finals2000A.all")) && any(contains(asked, "de440s.bsp")) && ...
                any(contains(asked, "SW-All.csv")) && any(contains(asked, "igrf14coeffs.txt")));
            rec = @(id) info.items([info.items.id] == id);
            e = rec("eop");
            tc.verifyEqual(e.action, "fetched", e.action);
            tc.verifyEqual(e.file, string(fullfile(pool, "EOP", "finals2000A.all")));
            tc.verifyEqual(fileread(e.file), fileread(localFixture("eop", "finals2000A_2019-09_2020-03.all")));
            g = rec("igrf");
            tc.verifyEqual(g.action, "fetched", g.action);
            tc.verifyEqual(fileread(fullfile(pool, "IGRF", "igrf14coeffs.txt")), fileread(localFixture("igrf", "igrf14coeffs.txt")));
            s = rec("spaceweather");
            tc.verifyTrue(startsWith(s.action, "failed: the reply is not the expected product"), s.action);
            tc.verifyFalse(isfile(fullfile(pool, "SpaceWeather", "SW-All.csv")), 'a rejected reply replaced nothing');
            k = rec("de440");
            tc.verifyTrue(startsWith(k.action, "failed: "), k.action);
            tc.verifyFalse(isfile(fullfile(pool, "SPICE", "de440s.bsp")), 'a kernel failing its digest is never written');
            % the size printed first is the sum of the four selected ids' sizes, one file each
            T = info.catalog;
            tc.verifyEqual(info.download_MB, sum(T.download_MB(ismember(T.id, ["eop" "spaceweather" "igrf" "de440"]))), 'AbsTol', 1e-9);
        end
    end

    methods (Test, TestTags = {'robustness'})
        function downloadDataSelectionRobustness(tc)
            p = tc.freshPool();
            % whitespace, duplicates, overlapping ranges and a single day inside a range unify
            a = tc.never('DataPool', p, 'PoolDays', [" 2020-01-01..2020-01-05 ", "2020-01-03..2020-01-07", "2020-01-04", "2020-01-07"]);
            tc.verifyEqual(a.plan.PoolDays, "2020-01-0" + (1:7));
            b = tc.never('DataPool', p, 'PoolDays', "2020-02-29");
            tc.verifyEqual(b.plan.PoolDays, "2020-02-29", 'a leap day is a day');
            tc.verifyErrorId(@() tc.never('DataPool', p, 'PoolDays', ""), "NonGravForces:downloadData:inputSyntax");
            % an empty PoolDays plans no reference-day observation, F30 included
            e = tc.never('DataPool', p, 'PoolDays', strings(1, 0), 'PoolMonths', strings(1, 0), 'DensityMonths', strings(1, 0));
            tc.verifyFalse(any(ismember([e.items.id], ["dst" "f30" "itsg" "toleos" "pool-l1b"])));
            tc.verifyEqual(nnz([e.items.id] == "swarm"), 3, 'SwarmMonths 2020-01 alone');
            % THE TOLEOS GAP: "all" is the union of the missions' spans, 208 + 96 months and 123 + 187 + 96
            % files; a range across the gap keeps its flown months; nothing flown is refused
            g = tc.never('DataPool', p, 'DensityMonths', "all", 'PoolDays', strings(1, 0));
            tc.verifyNumElements(g.plan.DensityMonths, 208 + 96);
            tc.verifyFalse(any(ismember(g.plan.DensityMonths, ["2017-11" "2017-12" "2018-0" + (1:4)])));
            tc.verifyEqual(g.catalog.count(g.catalog.id == "toleos"), 123 + 187 + 96);
            tc.verifyEqual(nnz([g.items.id] == "toleos"), 123 + 187 + 96, 'one record per file');
            r = tc.never('DataPool', p, 'DensityMonths', "2017-10..2018-05");
            tc.verifyEqual(r.plan.DensityMonths, ["2017-10" "2018-05"]);
            tc.verifyErrorId(@() tc.never('DataPool', p, 'DensityMonths', "2017-11"), "NonGravForces:downloadData:inputSpan");
            tc.verifyErrorId(@() tc.never('DataPool', p, 'DensityMonths', "2017-12..2018-03"), "NonGravForces:downloadData:inputSpan");
            % A MODEL LEFT OUT IS NEVER FETCHED, whatever FetchModels says: "force" with no model reaches
            % no Downloader (the injected one refuses, so a transfer would read "failed")
            m = NonGravForces.downloadData('DataPool', p, 'Verbose', false, 'Today', tc.Today, 'Downloader', @localRefuse, ...
                'FetchModels', "force", 'Models', strings(1, 0), 'FetchData', "never", 'FetchKernels', "never", ...
                'FetchGroops', "never", 'FetchPool', "never");
            tc.verifyEqual(m.modelsLeftOut, ["nrlmsise00" "nrlmsis21" "hwm14" "dtm2020"]);
            tc.verifyTrue(all([m.sources.action] == "missing (not selected by Models)"), strjoin([m.sources.action], " | "));
        end

        function downloadDataFailureRobustness(tc)
            % EVERY ENTRY IS ATTEMPTED, EVERY FAILURE RECORDED, THEN ONE WARNING; the call never raises
            % for a transfer, and a failure writes nothing (a refusing Downloader: the network is down).
            pool = tc.freshPool();
            args = {'DataPool', pool, 'Verbose', false, 'Today', tc.Today, 'Downloader', @localRefuse, ...
                'Items', ["swarm" "igrf" "groops-grid" "hwm14"], 'PoolDays', strings(1, 0)};
            info = tc.verifyWarning(@() NonGravForces.downloadData(args{:}), "NonGravForces:downloadData:incompleteFetch");
            acts = [info.items.action, info.sources(3).action];
            sel = ismember([info.items.id], ["swarm" "igrf" "groops-grid"]);
            tc.verifyEqual(nnz(sel), 3 + 1 + 2);
            tc.verifyTrue(all(startsWith([info.items(sel).action], "failed: ")), strjoin(acts, " | "));
            tc.verifyTrue(all(contains([info.items(sel).action], "fetch it by hand from https://")), 'each failure names its url');
            tc.verifyTrue(startsWith(info.sources(3).action, "failed: "), info.sources(3).action);
            tc.verifyTrue(all(startsWith([info.items(~sel).action], "missing (not selected by Items)") | ...
                [info.items(~sel).action] == "present"));
            tc.verifyEqual(localListing(pool), strings(0, 1), 'a failed transfer leaves nothing in the pool');
            % A PRESENT de440s.bsp IS JUDGED BY ITS CONTENT on every call, without a transfer
            mkdir(fullfile(pool, "SPICE"));
            localWrite(fullfile(pool, "SPICE", "de440s.bsp"), 'not the kernel');
            k = tc.verifyWarning(@() NonGravForces.downloadData('DataPool', pool, 'Verbose', false, 'Today', tc.Today, ...
                'Downloader', @localRefuse, 'Items', "de440"), "NonGravForces:downloadData:incompleteFetch");
            r = k.items([k.items.id] == "de440");
            tc.verifyTrue(startsWith(r.action, "failed: the file on disk has SHA-256"), r.action);
            % a present GROOPS file that is not a GROOPS binary is reported, not used
            mkdir(fullfile(pool, "EarthRadiationPressure"));
            localWrite(fullfile(pool, "EarthRadiationPressure", "earth_ceres_emissivity_grid2.5.dat"), '<html>');
            q = tc.verifyWarning(@() NonGravForces.downloadData('DataPool', pool, 'Verbose', false, 'Today', tc.Today, ...
                'Downloader', @localRefuse, 'Items', "groops-grid"), "NonGravForces:downloadData:incompleteFetch");
            r = q.items([q.items.name] == "groops earth_ceres_emissivity_grid2");
            tc.assertNumElements(r, 1);
            tc.verifyTrue(startsWith(r.action, "failed: the file is not a GROOPS binary"), r.action);
        end
    end

    methods (Test, TestTags = {'metamorphic'})
        function downloadDataMetamorphic(tc)
            % (1) a range is the list of its days, and splitting it changes nothing
            p = tc.freshPool();
            a = tc.never('DataPool', p, 'PoolDays', "2020-01-30..2020-02-02");
            b = tc.never('DataPool', p, 'PoolDays', ["2020-02-02" "2020-01-31" "2020-01-30" "2020-02-01"]);
            c = tc.never('DataPool', p, 'PoolDays', ["2020-01-30..2020-01-31" "2020-02-01..2020-02-02"]);
            tc.verifyEqual(b.plan, a.plan); tc.verifyEqual(c.plan, a.plan);
            tc.verifyEqual(b.catalog, a.catalog); tc.verifyEqual(c.catalog, a.catalog);
            % (2) THE PLAN AND THE RECORDS AGREE, per id: the count is the number of distinct sources listed
            sel = {'PoolDays', ["2008-01-01" "2020-01-01..2020-01-03"], 'PoolMonths', "2020-01", ...
                'SwarmMonths', "2019-12", 'DensityMonths', "2008-02"};
            info = tc.never('DataPool', p, sel{:});
            recs = [rmfield(info.sources, {'dir', 'message'}), rmfield(info.items, 'file')];
            T = info.catalog;
            for k = 1:height(T)
                got = numel(unique([recs([recs.id] == T.id(k)).source]));
                tc.verifyEqual(got, T.count(k), "the plan and the records disagree on " + T.id(k));
            end
            % (3) IDEMPOTENT: a second call after the files arrived asks for nothing and lists them present
            server = localServer(struct());
            args = {'DataPool', p, 'Verbose', false, 'Today', tc.Today, 'Items', ["swarm" "dst" "f30" "igrf"], ...
                'PoolDays', "2020-01-01", 'PoolMonths', strings(1, 0), 'SwarmMonths', strings(1, 0), ...
                'DensityMonths', strings(1, 0), 'Downloader', server.get};
            first = NonGravForces.downloadData(args{:});
            sel = ismember([first.items.id], ["swarm" "dst" "f30" "igrf"]);
            tc.verifyTrue(all([first.items(sel).action] == "fetched"), strjoin([first.items(sel).action], " | "));
            n = numel(server.asked());
            tc.verifyEqual(n, 3 + 2 + 2 + 1, 'three Swarm, two Dst, two F30, one IGRF');
            second = NonGravForces.downloadData(args{:});
            tc.verifyNumElements(server.asked(), n, 'the second call asked for something');
            tc.verifyTrue(all([second.items(sel).action] == "present"));
            tc.verifyEqual([second.items.file], [first.items.file]);
            % (4) EVERY FILE THAT ARRIVED LIES IN ITS PRODUCT'S FOLDER of NonGravForces.dataCatalog, the
            % folder setup prints: the two say the same thing about where a product goes
            C = NonGravForces.dataCatalog();
            T = first.catalog;
            for r = first.items(sel)
                prods = split(T.product(T.id == r.id), " ");
                folders = replace(extractBefore(C.folder(ismember(C.id, prods)) + "<", "<"), "/", filesep);
                tc.verifyTrue(any(startsWith(r.file, string(fullfile(p, folders)))), r.id + ": " + r.file);
            end
        end
    end

    methods (Access = private)
        function info = never(tc, varargin)
            % downloadData with every Fetch setting "never" (no transfer can happen), quiet, at a fixed date.
            info = NonGravForces.downloadData('Verbose', false, 'Today', tc.Today, 'Downloader', @localRefuse, ...
                'FetchModels', "never", 'FetchData', "never", 'FetchKernels', "never", 'FetchGroops', "never", ...
                'FetchPool', "never", varargin{:});
        end
        function pool = freshPool(tc)
            pool = string(tempname);
            mkdir(pool);
            tc.addTeardown(@() rmdir(pool, 's'));
        end
        function holdPoolAside(tc)
            % DATAPOOL and the user's astrobayer/dataPool, removed for this test and put back on teardown.
            old = getenv('DATAPOOL');
            tc.addTeardown(@() setenv('DATAPOOL', old));
            setenv('DATAPOOL', '');
            if ispref('astrobayer', 'dataPool')
                v = getpref('astrobayer', 'dataPool');
                tc.addTeardown(@() setpref('astrobayer', 'dataPool', v));
                rmpref('astrobayer', 'dataPool');
            end
        end
    end
end

function f = localDayArchive(tc, root, products)
%LOCALDAYARCHIVE A day archive of the committed GRACE-C 2020-01-01 excerpts, in a sub-folder as the server's has.
stage = string(tempname);
inner = fullfile(stage, "gracefo_1B_2020-01-01_RL04");
mkdir(inner);
tc.addTeardown(@() rmdir(stage, 's'));
for p = products
    copyfile(fullfile(root, "data", "samples", p + "_2020-01-01_C_04.txt"), inner);
end
f = string(fullfile(stage, "day.tgz"));
tar(char(f), {'gracefo_1B_2020-01-01_RL04'}, char(stage));
end

function s = localArchiveServer(file)
%LOCALARCHIVESERVER A Downloader answering every url with one file; s.serve(f) changes the file, s.asked() the urls.
src = file;
asked = strings(0, 1);
s.get = @get;
s.asked = @current;
s.serve = @use;
    function get(url, target, ~)
        asked(end+1, 1) = string(url);
        copyfile(src, target);
    end
    function a = current()
        a = asked;
    end
    function use(f)
        src = f;
    end
end

function b = localBytes(file)
fid = fopen(file, 'r'); b = fread(fid, Inf, '*uint8'); fclose(fid);
end

function localRefuse(url, ~, ~)
%LOCALREFUSE The Downloader of a test: no test reaches the network.
error('tNgfDownloadData:noNetwork', 'a test asked for %s and is refused', url);
end

function s = localServer(opts)
%LOCALSERVER A Downloader answering from the committed excerpts; s.get is it, s.asked() what was asked.
asked = strings(0, 1);
s.get = @get;
s.asked = @current;
    function a = current()
        a = asked;      % a nested function reads the live list; an anonymous one would hold a copy
    end
    function get(url, target, ~)
        url = string(url);
        asked(end+1, 1) = url;
        if contains(url, "SW-All.csv") && isfield(opts, 'swAll') && opts.swAll == "html"
            localWrite(target, '<html><body>503 Service Unavailable</body></html>');
            return
        end
        if contains(url, "de440s.bsp")
            localWrite(target, 'not a kernel');
            return
        end
        map = {"finals2000A.all", "eop", "finals2000A_2019-09_2020-03.all";
               "SW-All.csv", "spaceweather", "SW-All_2019-09_2020-03.csv";
               "igrf14coeffs.txt", "igrf", "igrf14coeffs.txt";
               "radio_flux_adjusted", "spaceweather", "radio_flux_adjusted_observation_2007-09_2008-03_2019-09_2020-03.txt";
               "radio_flux_absolute", "spaceweather", "radio_flux_absolute_observation_2007-09_2008-03_2019-09_2020-03.txt";
               "dst2001.for", "spaceweather", "dst2001.for.request";
               "dst1912.for", "spaceweather", "dst1912.for.request";
               "SW_OPER_DNSAPOD_2_", fullfile("samples", "swarm"), "SW_OPER_DNSAPOD_2_2020-01-01_2020-01-03.csv";
               "SW_OPER_DNSBPOD_2_", fullfile("samples", "swarm"), "SW_OPER_DNSBPOD_2_2020-01-01_2020-01-03.csv";
               "SW_OPER_DNSCPOD_2_", fullfile("samples", "swarm"), "SW_OPER_DNSCPOD_2_2020-01-01_2020-01-03.csv"};
        for k = 1:size(map, 1)
            if contains(url, map{k, 1})
                copyfile(localFixture(map{k, 2}, map{k, 3}), target);
                return
            end
        end
        error('tNgfDownloadData:noFixture', 'no committed excerpt answers %s', url);
    end
end

function f = localFixture(folder, name)
f = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'data', folder, name);
end

function code = localCode(file)
%LOCALCODE The lines of a .m file that are not comments, with the string literals' contents removed:
%   a message that NAMES downloadData (setup's removedOption refusal does) is not a call to it.
lines = string(splitlines(fileread(file)));
code = strjoin(lines(~startsWith(strtrim(lines), "%")), newline);
code = regexprep(code, '"[^"\n]*"', '""');
code = regexprep(code, '(?<=[\s(,=\[{])''[^''\n]*''', '''''');
end

function L = localListing(folder)
d = dir(fullfile(folder, '**', '*'));
d = d(~[d.isdir]);
L = sort(string(fullfile({d.folder}, {d.name})))';
if isempty(L), L = strings(0, 1); else, L = L(:); end
end

function localWrite(file, text)
fid = fopen(file, 'w'); fwrite(fid, text); fclose(fid);
end
