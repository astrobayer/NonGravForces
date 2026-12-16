classdef tNgfDownloadData < NgfTestCase
%TNGFDOWNLOADDATA Tests of NonGravForces.downloadData, the one unit that reaches the network.
%   NO TEST HERE REACHES THE NETWORK: every call is a DryRun, or a refused call, or injects a Downloader
%   that answers from the committed excerpts (localServer) or refuses (localRefuse), and for the
%   Level-1B days a Transport that serves a simulated ISDC directory (localIsdc). The pool is a fresh
%   temporary folder per test, so nothing is present unless a test puts it there.
% Created 2026-12-01 by Claude Opus 5.5 (Anthropic); the plan and transfer tests ported from tNgfFetchCatalog
% and tNgfDataPool of 0.22.0. Rewritten 2026-12-16 for 3.0.0 (products by catalogue id, Days/Months, the
% licence gate, Level-1B by gracefoReading.downloadL1b) by Claude Opus 5.5 (Anthropic).
    properties (Constant)
        % A fixed 'Today': "all" and "in the future" are judged against it.
        Today = datetime(2026, 11, 6)
    end

    methods (Test, TestTags = {'contract'})
        function downloadDataContract(tc)
            pool = tc.freshPool();
            info = tc.dry(["swarm" "igrf"], 'DataPool', pool, 'Months', "2020-01");
            tc.verifyEqual(sort(string(fieldnames(info)))', sort(["dataPool" "products" "days" "months" "dryRun" ...
                "plan" "download_MB" "licences" "records"]));
            tc.verifyEqual(info.dataPool, pool);
            tc.verifyEqual(info.products, ["igrf" "swarm"], 'catalogue order');
            tc.verifyEqual([info.days info.months], "2020-01");
            tc.verifyTrue(info.dryRun);
            tc.verifyEqual(string(info.plan.Properties.VariableNames), ["id" "group" "selection" "items" "present" ...
                "toFetch" "download_MB" "outside" "licence" "accepted" "owner"]);
            tc.verifyEqual(string(info.licences.Properties.VariableNames), ["id" "licence" "licenceText" "attribution" ...
                "notice" "accepted"]);
            tc.verifyEqual(sort(string(fieldnames(info.records)))', sort(["id" "name" "action" "file" "source"]));
            tc.verifyEqual(info.download_MB, sum(info.plan.download_MB));
            tc.verifyTrue(all([info.records.action] == "planned"), 'a DryRun into an empty pool plans every item');
            tc.verifyEqual(localListing(pool), strings(0, 1), 'a DryRun wrote nothing');
            % Verbose false prints nothing
            out = evalc('tc.dry("igrf", ''DataPool'', pool);');
            tc.verifyEqual(out, '', 'Verbose false must print nothing');
            % NOTHING IN THE TOOLBOX CALLS IT: not the setup, not the gate (owner, 2026-12-01)
            root = fileparts(fileparts(mfilename('fullpath')));
            for f = ["setup_NonGravForces.m" "runTest_NonGravForces.m" "tests/runNgfTests.m"]
                code = localCode(fullfile(root, f));
                tc.verifyFalse(contains(code, "downloadData"), f + " calls downloadData");
            end
            % EVERY DOCUMENTED IDENTIFIER FIRES, each before any transfer (a refusing Downloader and Transport)
            f = @(p, varargin) NonGravForces.downloadData(p, 'DataPool', pool, 'Verbose', false, 'Today', tc.Today, ...
                'Downloader', @localRefuse, 'Transport', localRefuseTransport(), varargin{:});
            id = @(m) "NonGravForces:downloadData:" + m;
            tc.verifyErrorId(@() f(strings(1, 0)), id("inputProducts"));
            tc.verifyErrorId(@() f("nope"), id("inputProducts"));
            tc.verifyErrorId(@() f("itsg", 'Days', "2020/01/01"), id("inputSyntax"));
            tc.verifyErrorId(@() f("itsg", 'Days', "2021-02-29"), id("inputSyntax"));
            tc.verifyErrorId(@() f("swarm", 'Months', "2020-03..2020-01"), id("inputRange"));
            tc.verifyErrorId(@() f("itsg", 'Days', "2026-11-07"), id("inputSpan"));          % after Today
            tc.verifyErrorId(@() f("swarm", 'Months', "2013-12"), id("inputSpan"));          % named, nothing in its span
            tc.verifyErrorId(@() f("dst", 'Months', "all"), id("inputSpan"));                % no recorded first month
            tc.verifyErrorId(@() f("swarm"), id("inputSpanMissing"));
            tc.verifyErrorId(@() f("igrf", 'AcceptLicences', "everything"), id("inputAcceptLicences"));
            tc.verifyErrorId(@() f("nrlmsis21"), id("inputLicence"));
            tc.verifyErrorId(@() f("igrf", 'Downloader', 42), id("inputDownloader"));
            tc.verifyErrorId(@() f("igrf", 'Transport', struct('listing', 1)), id("inputTransport"));
            tc.verifyEqual(localListing(pool), strings(0, 1), 'a refused call wrote nothing');
            % THE OPTIONS OF 2.x ARE UNKNOWN NAMES (refused by the arguments block)
            for old = ["PoolDays" "PoolMonths" "SwarmMonths" "DensityMonths" "Items" "Models" "FetchModels" "FetchData" ...
                    "FetchKernels" "FetchGroops" "FetchPool"]
                tc.verifyError(@() f("igrf", old, "never"), ?MException, old + " is still accepted");
            end
            % NO 'DataPool', NO TRANSFER: refused even when DATAPOOL names a folder (nothing is looked up), and so
            % are a relative and an absent folder
            tc.holdPoolAside(pool);
            g = @(varargin) NonGravForces.downloadData("igrf", 'Verbose', false, 'Downloader', @localRefuse, varargin{:});
            tc.verifyErrorId(@() g(), id("inputDataPool"));
            tc.verifyErrorId(@() g('DataPool', "relative"), id("inputPathNotAbsolute"));
            tc.verifyErrorId(@() g('DataPool', fullfile(pool, "absent")), id("dataNoSuchFolder"));
            tc.verifyEqual(localListing(pool), strings(0, 1), 'a refused call wrote nothing');
        end

        function downloadDataLicenceContract(tc)
            % THE USER IS SHOWN EVERY SELECTED PRODUCT'S LICENCE BEFORE ANYTHING MOVES, and an academic-only
            % product is fetched only when accepted.
            pool = tc.freshPool();
            C = NonGravForces.dataCatalog();
            % (1) info.licences is dataCatalog's licence, terms and credit for exactly the selected products
            info = tc.dry("all", 'DataPool', pool, 'Months', "2020-01");
            tc.verifyEqual(info.licences.id, C.id);
            tc.verifyEqual(info.licences.licence, C.licence);
            tc.verifyEqual(info.licences.licenceText, C.licenceText);
            tc.verifyEqual(info.licences.attribution, C.attribution);
            % (2) the printed plan names each product's class and terms, and its credit where one is recorded,
            % with Verbose (the default), in a DryRun as in a real call
            out = string(evalc('tc.dry("all", ''DataPool'', pool, ''Months'', "2020-01", ''Verbose'', true);'));
            for k = 1:height(C)
                tc.verifyTrue(contains(out, C.licence(k) + " " + C.licenceText(k)) || ...
                    contains(out, pad(C.licence(k), 10) + " " + C.licenceText(k)), C.id(k) + ": licence not printed");
                if strlength(C.attribution(k)) > 0
                    tc.verifyTrue(contains(out, "credit: " + C.attribution(k)), C.id(k) + ": credit not printed");
                end
            end
            % (3) EVERY open or academic product records the credit it owes (a class without the words a
            % publication needs would tell the user nothing to do)
            owes = ismember(C.licence, ["open" "academic"]);
            tc.verifyTrue(all(strlength(C.attribution(owes)) > 0), strjoin(C.id(owes & strlength(C.attribution) == 0), ", "));
            % (4) THE ACADEMIC GATE: refused unless accepted, by id or "academic"; a DryRun shows, never refuses
            academic = C.id(C.licence == "academic")';
            tc.verifyEqual(academic, ["nrlmsis21" "hwm14" "dtm2020"]);   % hwm14 since 2026-12-16 (CC BY-NC-ND)
            d = tc.dry(academic, 'DataPool', pool);
            tc.verifyEqual(d.plan.accepted', [false false false]);
            tc.verifyTrue(contains(string(evalc('tc.dry(academic, ''DataPool'', pool, ''Verbose'', true);')), "NOT ACCEPTED"));
            server = localServer(struct());
            call = @(varargin) NonGravForces.downloadData(academic, 'DataPool', pool, 'Verbose', false, 'Today', tc.Today, ...
                'Downloader', server.get, varargin{:});
            tc.verifyErrorId(@() call(), "NonGravForces:downloadData:inputLicence");
            tc.verifyErrorId(@() call('AcceptLicences', "nrlmsis21"), "NonGravForces:downloadData:inputLicence");
            tc.verifyErrorId(@() call('AcceptLicences', ["nrlmsis21" "dtm2020"]), "NonGravForces:downloadData:inputLicence");
            tc.verifyEmpty(server.asked(), 'a refused call asked the server for something');
            % accepted: the transfers happen (the server answers nothing it knows, so each fails and is recorded)
            w = warning('off', 'NonGravForces:downloadData:incompleteFetch');
            restore = onCleanup(@() warning(w));
            a = call('AcceptLicences', "academic");
            b = call('AcceptLicences', academic);
            clear restore
            tc.verifyTrue(all(a.plan.accepted) && all(b.plan.accepted));
            % NRL's tarball, HWM14's and CNES's first file, twice (a model source's files stop at the first failure)
            tc.verifyNumElements(server.asked(), 2 * (1 + 1 + 1), strjoin(server.asked(), " | "));
            tc.verifyEqual(localListing(pool), strings(0, 1), 'a reply failing its pin was kept');
            % a product that is not academic needs no acceptance
            tc.verifyTrue(all(tc.dry(["igrf" "swarm" "nrlmsise00"], 'DataPool', pool, 'Months', "2020-01").plan.accepted));
        end
    end

    methods (Test, TestTags = {'reference'})
        function downloadDataReference(tc)
            % THE DOWNLOADS AGREE WITH THE CATALOGUE setup PRINTS (NonGravForces.dataCatalog, R1):
            % (1) "all" selects every dataCatalog product, and each one plans at least one item; (2) every pin
            % dataCatalog records is the one this unit checks, and back; (3) every URL dataCatalog prints as
            % "from" is where an item is fetched from; (4) de440s.bsp's pin is referenceSystem's (its owner).
            C = NonGravForces.dataCatalog();
            info = tc.dry("all", 'DataPool', tc.freshPool(), 'Months', "2010-01");
            tc.verifyEqual(info.plan.id, C.id);
            tc.verifyTrue(all(info.plan.items(C.selection == "none") > 0));
            txt = string(fileread(which('NonGravForces.downloadData')));
            pinsHere = unique(string(regexp(txt, '[0-9a-f]{64}', 'match')));     % unique sorts
            pinsCat = unique(string(regexp(join(C.pin, " "), '[0-9a-f]{64}', 'match')));
            tc.verifyEqual(pinsHere, pinsCat, 'the SHA-256 pins of downloadData and dataCatalog differ');
            commit = regexp(C.pin(C.id == "nrlmsise00"), '[0-9a-f]{40}', 'match', 'once');
            tc.verifyTrue(contains(txt, "P.MSIS_COMMIT = """ + commit + """"), 'the NRLMSISE-00 commit differs');
            sources = [info.records.source];
            for k = 1:height(C)
                from = C.from(k);
                if startsWith(from, "see ") || contains(from, "<"), continue, end
                url = extractBefore(from + " ", " ");
                tc.verifyTrue(any(startsWith(sources, url)), C.id(k) + ": dataCatalog's source " + url + " is fetched by no item");
            end
            % the sets name catalogue ids only, and what the help says they hold
            help = string(fileread(which('NonGravForces.downloadData')));
            for s = ["models" "standard" "precise"]
                ids = tc.dry(s, 'DataPool', tc.freshPool(), 'Months', "2020-01").products;
                line = regexp(help, "%\s+""" + s + """\s+[^\n]*:\s*([^\n]+)", 'tokens', 'once');
                tc.verifyEqual(sort(ids), sort(split(strtrim(line), " "))', s + ": the help and the set differ");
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
            % Counts derived by hand for one selection; each line says how. The period is the union of
            % Days (January 2020) and Months (December 2019).
            p = tc.freshPool();
            info = tc.dry(["itsg" "dst" "f30" "swarm" "toleos-gracefo" "l1b" "ceres" "groops-syn1deg" "groops-grid" "de440"], ...
                'DataPool', p, 'Days', "2020-01-01..2020-01-31", 'Months', "2019-12");
            T = info.plan;
            c = @(id) T.items(T.id == id);
            tc.verifyEqual(c("itsg"), (31 + 31) * 2 * 3);   % 62 days, two satellites, three products
            tc.verifyEqual(c("l1b"), 31 + 31);             % one archive per day
            tc.verifyEqual(c("dst"), 2);                   % 2019-12 and 2020-01
            tc.verifyEqual(c("swarm"), 2 * 3);             % two months, three satellites
            tc.verifyEqual(c("toleos-gracefo"), 2);
            tc.verifyEqual([c("f30") c("ceres") c("groops-syn1deg") c("groops-grid") c("de440")], [2 3 2 2 1]);
            tc.verifyEqual(T.toFetch, T.items, 'an empty pool: everything to fetch');
            % the size is the catalogue's size per item times the items to fetch
            C = NonGravForces.dataCatalog();
            [~, at] = ismember(T.id, C.id);
            tc.verifyEqual(T.download_MB, T.toFetch .* C.download_MB(at));
            % "all" months up to Today = 2026-11-06 (the last complete month 2026-10): L1B from 2018-06-01 is
            % 2018 214 days, 2019..2025 7 years with two leap days, 2026 304 days; Swarm 2014-01..2026-10
            info = tc.dry(["l1b" "swarm"], 'DataPool', p, 'Months', "all");
            tc.verifyEqual(info.plan.items(info.plan.id == "l1b"), 214 + 7 * 365 + 2 + 304);
            tc.verifyEqual(info.plan.items(info.plan.id == "swarm"), 3 * (12 * 12 + 10));
            % a present file is not counted to fetch, unless Overwrite
            localWriteFile(fullfile(p, "IGRF", "igrf14coeffs.txt"), 'IGRF');
            a = tc.dry("igrf", 'DataPool', p);
            tc.verifyEqual([a.plan.items a.plan.present a.plan.toFetch a.plan.download_MB], [1 1 0 0]);
            tc.verifyEqual(a.records.action, "present");
            b = tc.dry("igrf", 'DataPool', p, 'Overwrite', true);
            tc.verifyEqual([b.plan.toFetch b.records.action], [1 "planned"]);
        end

        function downloadDataL1bPrecision(tc)
            % THE LEVEL-1B DAYS COME FROM THEIR OWNER, gracefoReading.downloadL1b, set "noLRI", and land BYTE
            % FOR BYTE as <pool>/GRACEFO/L1B/RL04/2020/gracefo_1B_<day>_RL04.ascii.noLRI.tgz; a second call
            % finds them present and asks the server for no file; a day the server does not list is a failed
            % record; Overwrite fetches again. The server is simulated (localIsdc), the archives real tar.gz
            % of the committed GRACE-C excerpts.
            tc.assumeNotEmpty(which('gracefoReading.downloadL1b'), 'gracefoReading on the path');
            root = string(fileparts(fileparts(mfilename('fullpath'))));
            arc = localDayArchive(tc, root);
            isdc = localIsdc(["2020-01-01" "2020-01-02"], arc);
            p = tc.freshPool();
            args = {'DataPool', p, 'Verbose', false, 'Today', tc.Today, 'Transport', isdc.transport, 'Downloader', @localRefuse};
            info = NonGravForces.downloadData("l1b", 'Days', "2020-01-01..2020-01-02", args{:});
            want = string(fullfile(p, "GRACEFO", "L1B", "RL04", "2020", "gracefo_1B_2020-01-0" + [1; 2] + "_RL04.ascii.noLRI.tgz"));
            tc.verifyEqual([info.records.action], ["fetched" "fetched"]);
            tc.verifyEqual([info.records.file]', want);
            tc.verifyEqual(localBytes(want(1)), localBytes(arc), 'the archive was not kept as served');
            tc.verifyEqual(isdc.gets(), 2);
            tc.verifyTrue(all(startsWith([info.records.source], "https://isdc-data.gfz.de/")));
            info = NonGravForces.downloadData("l1b", 'Days', "2020-01-01..2020-01-02", args{:});
            tc.verifyEqual([info.records.action], ["present" "present"]);
            tc.verifyEqual(isdc.gets(), 2, 'a present archive was fetched again');
            info = NonGravForces.downloadData("l1b", 'Days', "2020-01-02", 'Overwrite', true, args{:});
            tc.verifyEqual(info.records.action, "fetched");
            tc.verifyEqual(isdc.gets(), 3);
            % a day the server does not list: one failed record, one warning
            info = tc.verifyWarning(@() NonGravForces.downloadData("l1b", 'Days', "2020-01-03", args{:}), ...
                "NonGravForces:downloadData:incompleteFetch");
            tc.verifyTrue(startsWith(info.records.action, "failed: the server lists no noLRI archive"), info.records.action);
            tc.verifyFalse(isfile(fullfile(p, "GRACEFO", "L1B", "RL04", "2020", "gracefo_1B_2020-01-03_RL04.ascii.noLRI.tgz")));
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
            info = NonGravForces.downloadData(["eop" "spaceweather" "igrf" "de440"], 'DataPool', pool, 'Verbose', false, ...
                'Today', tc.Today, 'Downloader', server.get);
            clear back
            asked = server.asked();
            tc.verifyNumElements(asked, 4, strjoin(asked, " | "));
            tc.verifyTrue(any(contains(asked, "finals2000A.all")) && any(contains(asked, "de440s.bsp")) && ...
                any(contains(asked, "SW-All.csv")) && any(contains(asked, "igrf14coeffs.txt")));
            rec = @(id) info.records([info.records.id] == id);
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
            tc.verifyFalse(isfile(fullfile(pool, "SPICE", "de440s.bsp")) && k.file ~= "", 'a kernel failing its digest is not used');
            tc.verifyEqual(info.download_MB, sum(info.plan.download_MB), 'AbsTol', 1e-12);
        end
    end

    methods (Test, TestTags = {'robustness'})
        function downloadDataSelectionRobustness(tc)
            p = tc.freshPool();
            % whitespace, duplicates, overlapping ranges and a single day inside a range unify
            a = tc.dry("itsg", 'DataPool', p, 'Days', [" 2020-01-01..2020-01-05 ", "2020-01-03..2020-01-07", "2020-01-04", "2020-01-07"]);
            tc.verifyEqual(a.days, "2020-01-0" + (1:7));
            tc.verifyEqual(a.plan.items, 7 * 6);
            b = tc.dry("itsg", 'DataPool', p, 'Days', "2020-02-29");
            tc.verifyEqual(b.plan.items, 6, 'a leap day is a day');
            tc.verifyErrorId(@() tc.dry("itsg", 'DataPool', p, 'Days', ""), "NonGravForces:downloadData:inputSyntax");
            % THE TOLEOS GAP: each dataset keeps its own months, counts the others as outside
            g = tc.dry(["toleos-grace" "toleos-gracefo"], 'DataPool', p, 'Months', "2017-10..2018-05");
            tc.verifyEqual(g.plan.items', [1 1]);
            tc.verifyEqual(g.plan.outside', [7 7]);
            tc.verifyEqual(sort(string(extractAfter([g.records.name], "_2_ "))), ["2017-10" "2018-05"]);
            % "all" is each dataset's span: 123 + 187 months; GRACE-FO 1 ongoing to the last complete month
            % (2018-05..2026-10: 8 + 7 * 12 + 10)
            h = tc.dry(["toleos-champ" "toleos-grace" "toleos-gracefo"], 'DataPool', p, 'Months', "all");
            tc.verifyEqual(h.plan.items', [123 187 102]);
            % TU GRAZ'S GAP: 2017-06-30..2018-05-31 holds no ITSG day; the two ends do
            i = tc.dry("itsg", 'DataPool', p, 'Days', "2017-06-29..2018-06-01");
            tc.verifyEqual([i.plan.items i.plan.outside], [2 * 6, 338 - 2]);
            tc.verifyEqual(unique(extractAfter([i.records.name], "GRACE")), ...
                ["-1 attitude 2017-06-29" "-1 nonConservativeForces 2017-06-29" "-1 reducedDynamicOrbit 2017-06-29" ...
                 "-2 attitude 2017-06-29" "-2 nonConservativeForces 2017-06-29" "-2 reducedDynamicOrbit 2017-06-29" ...
                 "FO-1 attitude 2018-06-01" "FO-1 nonConservativeForces 2018-06-01" "FO-1 reducedDynamicOrbit 2018-06-01" ...
                 "FO-2 attitude 2018-06-01" "FO-2 nonConservativeForces 2018-06-01" "FO-2 reducedDynamicOrbit 2018-06-01"]);
            % A PRODUCT REACHED THROUGH A SET is reported when no date falls in its span, not refused
            s = tc.dry("standard", 'DataPool', p, 'Months', "2013-12");
            tc.verifyEqual([s.plan.items(s.plan.id == "swarm") s.plan.outside(s.plan.id == "swarm")], [0 1]);
            tc.verifyTrue(contains(string(evalc('tc.dry("standard", ''DataPool'', p, ''Months'', "2013-12", ''Verbose'', true);')), ...
                "no selected date in its span"));
            % undated products ignore the period; a set and its ids select the same
            u = tc.dry("models", 'DataPool', p, 'Months', "2020-01");
            v = tc.dry(["dtm2020" "hwm14" "nrlmsis21" "nrlmsise00"], 'DataPool', p);
            tc.verifyEqual(u.plan, v.plan);
            tc.verifyEqual(u.products, ["nrlmsise00" "nrlmsis21" "hwm14" "dtm2020"]);
        end

        function downloadDataFailureRobustness(tc)
            % EVERY ITEM IS ATTEMPTED, EVERY FAILURE RECORDED, THEN ONE WARNING; the call never raises for a
            % transfer, and a failure writes nothing (a refusing Downloader: the network is down).
            pool = tc.freshPool();
            args = {'DataPool', pool, 'Verbose', false, 'Today', tc.Today, 'Downloader', @localRefuse};
            info = tc.verifyWarning(@() NonGravForces.downloadData(["swarm" "igrf" "groops-grid" "hwm14"], 'Months', "2020-01", ...
                'AcceptLicences', "hwm14", args{:}), ...
                "NonGravForces:downloadData:incompleteFetch");
            acts = [info.records.action];
            tc.verifyNumElements(acts, 3 + 1 + 2 + 1);      % three Swarm, one IGRF, two GROOPS, HWM14 as one source
            tc.verifyTrue(all(startsWith(acts, "failed: ")), strjoin(acts, " | "));
            get = ~ismember([info.records.id], "hwm14");
            tc.verifyTrue(all(contains(acts(get), "fetch it by hand from https://")), 'each failure names its url');
            tc.verifyEqual(localListing(pool), strings(0, 1), 'a failed transfer leaves nothing in the pool');
            % A PRESENT de440s.bsp IS JUDGED BY ITS CONTENT on every call, without a transfer; Overwrite asks
            % its owner again
            localWriteFile(fullfile(pool, "SPICE", "de440s.bsp"), 'not the kernel');
            k = tc.verifyWarning(@() NonGravForces.downloadData("de440", args{:}), "NonGravForces:downloadData:incompleteFetch");
            tc.verifyTrue(startsWith(k.records.action, "failed: the file on disk has SHA-256"), k.records.action);
            d = tc.dry("de440", 'DataPool', pool);
            tc.verifyTrue(startsWith(d.records.action, "failed: the file on disk"), 'a DryRun reports the bad kernel too');
            % a present GROOPS file that is not a GROOPS binary is reported, not used
            localWriteFile(fullfile(pool, "EarthRadiationPressure", "earth_ceres_emissivity_grid2.5.dat"), '<html>');
            q = tc.verifyWarning(@() NonGravForces.downloadData("groops-grid", args{:}), "NonGravForces:downloadData:incompleteFetch");
            r = q.records([q.records.name] == "groops earth_ceres_emissivity_grid2");
            tc.assertNumElements(r, 1);
            tc.verifyTrue(startsWith(r.action, "failed: the file is not a GROOPS binary"), r.action);
            % SPACE WEATHER ENDING BEFORE THE PERIOD IS FETCHED AGAIN: the excerpt ends in 2020-03, a Swarm
            % month of 2020-05 makes it stale; one of 2020-01 leaves it present
            mkdir(fullfile(pool, "SpaceWeather"));
            copyfile(localFixture("spaceweather", "SW-All_2019-09_2020-03.csv"), fullfile(pool, "SpaceWeather", "SW-All.csv"));
            a = tc.dry(["spaceweather" "swarm"], 'DataPool', pool, 'Months', "2020-01");
            b = tc.dry(["spaceweather" "swarm"], 'DataPool', pool, 'Months', "2020-05");
            tc.verifyEqual(a.records([a.records.id] == "spaceweather").action, "present");
            tc.verifyEqual(b.records([b.records.id] == "spaceweather").action, "planned");
        end
    end

    methods (Test, TestTags = {'metamorphic'})
        function downloadDataMetamorphic(tc)
            % (1) a range is the list of its days, and splitting it changes nothing
            p = tc.freshPool();
            a = tc.dry("itsg", 'DataPool', p, 'Days', "2020-01-30..2020-02-02");
            b = tc.dry("itsg", 'DataPool', p, 'Days', ["2020-02-02" "2020-01-31" "2020-01-30" "2020-02-01"]);
            c = tc.dry("itsg", 'DataPool', p, 'Days', ["2020-01-30..2020-01-31" "2020-02-01..2020-02-02"]);
            tc.verifyEqual(b.plan, a.plan); tc.verifyEqual(c.plan, a.plan);
            tc.verifyEqual(b.records, a.records); tc.verifyEqual(c.records, a.records);
            % (2) a day selects its month for a monthly product, a month every day for a daily one
            tc.verifyEqual(tc.dry("swarm", 'DataPool', p, 'Days', "2020-01-17").records, ...
                tc.dry("swarm", 'DataPool', p, 'Months', "2020-01").records);
            tc.verifyEqual(tc.dry("itsg", 'DataPool', p, 'Months', "2020-02").records, ...
                tc.dry("itsg", 'DataPool', p, 'Days', "2020-02-01..2020-02-29").records);
            % (3) THE PLAN AND THE RECORDS AGREE, per product: items is the number of its records
            info = tc.dry("all", 'DataPool', p, 'Days', "2008-01-01", 'Months', "2020-01");
            for k = 1:height(info.plan)
                tc.verifyEqual(nnz([info.records.id] == info.plan.id(k)), info.plan.items(k), info.plan.id(k));
            end
            % (4) A DRYRUN PREDICTS THE CALL, and the call is IDEMPOTENT: the second asks for nothing
            server = localServer(struct());
            sel = {["swarm" "dst" "f30" "igrf"], 'DataPool', p, 'Months', "2020-01", 'Verbose', false, 'Today', tc.Today, ...
                'Downloader', server.get};
            plan = NonGravForces.downloadData(sel{:}, 'DryRun', true);
            tc.verifyEmpty(server.asked(), 'a DryRun asked the server');
            first = NonGravForces.downloadData(sel{:});
            tc.verifyEqual(replace([first.records.action], "fetched", "planned"), [plan.records.action]);
            tc.verifyTrue(all([first.records.action] == "fetched"), strjoin([first.records.action], " | "));
            n = numel(server.asked());
            tc.verifyEqual(n, 3 + 1 + 2 + 1, 'three Swarm, one Dst, two F30, one IGRF');
            second = NonGravForces.downloadData(sel{:});
            tc.verifyNumElements(server.asked(), n, 'the second call asked for something');
            tc.verifyTrue(all([second.records.action] == "present"));
            tc.verifyEqual([second.records.file], [first.records.file]);
            tc.verifyEqual(second.plan.toFetch', zeros(1, 4));
            % (5) EVERY FILE THAT ARRIVED LIES IN ITS PRODUCT'S FOLDER of NonGravForces.dataCatalog, the
            % folder setup prints: the two say the same thing about where a product goes
            C = NonGravForces.dataCatalog();
            for r = first.records
                folder = replace(extractBefore(C.folder(C.id == r.id) + "<", "<"), "/", filesep);
                tc.verifyTrue(startsWith(r.file, string(fullfile(p, folder))), r.id + ": " + r.file);
            end
        end
    end

    methods (Access = private)
        function info = dry(tc, products, varargin)
            % downloadData as a DryRun (no transfer can happen), quiet, at a fixed date; later arguments win.
            info = NonGravForces.downloadData(products, 'DryRun', true, 'Verbose', false, 'Today', tc.Today, ...
                'Downloader', @localRefuse, varargin{:});
        end
        function pool = freshPool(tc)
            pool = string(tempname);
            mkdir(pool);
            tc.addTeardown(@() rmdir(pool, 's'));
        end
        function holdPoolAside(tc, value)
            % DATAPOOL set to value for this test and put back on teardown.
            had = isenv('DATAPOOL'); old = getenv('DATAPOOL');
            tc.addTeardown(@() localRestorePool(had, old));
            setenv('DATAPOOL', char(value));
        end
    end
end

function f = localDayArchive(tc, root)
%LOCALDAYARCHIVE A day archive of the committed GRACE-C 2020-01-01 excerpts, in a sub-folder as the server's has.
stage = string(tempname);
inner = fullfile(stage, "gracefo_1B_2020-01-01_RL04");
mkdir(inner);
tc.addTeardown(@() rmdir(stage, 's'));
for p = ["GNV1B" "SCA1B" "MAG1B"]
    copyfile(fullfile(root, "data", "samples", p + "_2020-01-01_C_04.txt"), inner);
end
f = string(fullfile(stage, "day.tgz"));
tar(char(f), {'gracefo_1B_2020-01-01_RL04'}, char(stage));
end

function s = localIsdc(days, archive)
%LOCALISDC A simulated ISDC Level-1B server for gracefoReading's Transport: the release page lists 2020/, the
%   year page one noLRI archive per day of days (the same bytes for each); s.gets() counts the files served.
base = "https://isdc-data.gfz.de/grace-fo/Level-1B/JPL/INSTRUMENT/RL04/";
fid = fopen(archive, 'r'); payload = fread(fid, Inf, '*uint8')'; fclose(fid);
modified = datetime(2020, 1, 20, 18, 0, 0, 'TimeZone', 'UTC');
names = "gracefo_1B_" + days + "_RL04.ascii.noLRI.tgz";
pages = dictionary(base, localPage(base, localRow("2020/", modified, "-")), ...
    base + "2020/", localPage(base + "2020/", arrayfun(@(n) localRow(n, modified, localApacheSize(numel(payload))), names)));
gets = 0;
s.transport = struct('listing', @listing, 'head', @head, 'get', @get);
s.gets = @count;
    function html = listing(url)
        url = string(url);
        if ~isKey(pages, url), error('test:notFound', '404 Not Found: %s', url); end
        html = char(pages(url));
    end
    function h = head(~)
        h = struct('bytes', numel(payload), 'modified', modified);
    end
    function get(url, file)
        if ~any(endsWith(string(url), names)), error('test:notFound', '404 Not Found: %s', url); end
        gets = gets + 1;
        fid = fopen(file, 'w'); fwrite(fid, payload, 'uint8'); fclose(fid);
    end
    function n = count()
        n = gets;
    end
end

function r = localRow(name, modifiedUtc, sizeText)
%LOCALROW One line of an Apache directory index, as ISDC prints it (Europe/Berlin local time).
t = modifiedUtc;
t.TimeZone = 'Europe/Berlin';
r = string(sprintf('<img src="/icons/compressed.gif" alt="[   ]"> <a href="%s">%s</a>   %s  %s  ', ...
    name, name, string(t, 'yyyy-MM-dd HH:mm'), sizeText));
end

function h = localPage(url, rows)
title = "Index of " + extractAfter(url, "isdc-data.gfz.de");
h = join([ ...
    "<!DOCTYPE HTML PUBLIC ""-//W3C//DTD HTML 3.2 Final//EN"">"
    "<html><head><title>" + title + "</title></head><body>"
    "<h1>" + title + "</h1>"
    "<pre><img src=""/icons/blank.gif"" alt=""Icon ""> <a href=""?C=N;O=D"">Name</a>  <a href=""?C=M;O=A"">Last modified</a>  <a href=""?C=S;O=A"">Size</a><hr><img src=""/icons/back.gif"" alt=""[PARENTDIR]""> <a href=""/grace-fo/"">Parent Directory</a>     -"
    rows(:)
    "<hr></pre>"
    "</body></html>"], newline);
end

function s = localApacheSize(b)
%LOCALAPACHESIZE apr_strfsize, as the server prints a size.
if b < 973
    s = sprintf('%3d', b);
    return
end
u = 'KMGT'; k = 0; v = b;
while v >= 973 && k < 4
    v = v / 1024; k = k + 1;
end
if v < 9.95, s = sprintf('%.1f%c', v, u(k)); else, s = sprintf('%.0f%c', v, u(k)); end
s = strtrim(s);
end

function b = localBytes(file)
fid = fopen(file, 'r'); b = fread(fid, Inf, '*uint8'); fclose(fid);
end

function localRefuse(url, ~, ~)
%LOCALREFUSE The Downloader of a test: no test reaches the network.
error('tNgfDownloadData:noNetwork', 'a test asked for %s and is refused', url);
end

function t = localRefuseTransport()
%LOCALREFUSETRANSPORT gracefoReading's Transport that refuses every request.
no = @(varargin) error('tNgfDownloadData:noNetwork', 'a test asked the ISDC transport and is refused');
t = struct('listing', no, 'head', no, 'get', no);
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

function localWriteFile(file, text)
%LOCALWRITEFILE A file and its folder.
if ~isfolder(fileparts(file)), mkdir(fileparts(file)); end
localWrite(file, text);
end

function localRestorePool(had, value)
%LOCALRESTOREPOOL DATAPOOL as it was before the test.
if had, setenv('DATAPOOL', value); else, unsetenv('DATAPOOL'); end
end
