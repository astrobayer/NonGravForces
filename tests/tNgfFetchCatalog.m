classdef tNgfFetchCatalog < NgfTestCase
%TNGFFETCHCATALOG Tests of NonGravForces.dataCatalog (fetchCatalog until 1.1.0, now its deprecated forwarder).
%   Since 1.0.0 no setup downloads (NonGravForces.downloadData, which the user
%   calls, is tested in tNgfDownloadData): the catalogue says where
%   each product comes from, which files, and the folder below the pool where the user puts it, and
%   setupNonGravForces prints its report with [ok] or [missing] per product. Every pool these tests
%   use is a fresh temporary folder; nothing reads the user's pool or preferences.
% Created 2026-11-06 by Claude Opus 5.5 (Anthropic); rewritten for the download-free catalogue (1.0.0)
% 2026-11-30 by Claude Opus 5.5 (Anthropic); every product as downloaded 2026-12-01.

    methods (Test, TestTags = {'contract'})
        function dataCatalogContract(tc)
            [T, report] = NonGravForces.dataCatalog();
            tc.verifyEqual(string(T.Properties.VariableNames), ["id" "group" "description" "folder" "from" ...
                "files" "afterDownload" "licence" "licenceText" "notice" "owner" "pin" "probe" "first" "last"]);
            tc.verifyClass(report, 'char');
            tc.verifyEqual(numel(unique(T.id)), height(T), 'ids must be unique');
            tc.verifyClass(T.first, 'datetime'); tc.verifyClass(T.last, 'datetime');
            tc.verifyTrue(all(ismember(T.licence, ["open" "academic" "unstated" "unreviewed"])));
            tc.verifyTrue(all(ismember(T.owner, ["NonGravForces" "referenceSystem" "gracefoReading"])));
            tc.verifyTrue(all(endsWith(T.folder, "/")), 'a folder ends in "/"');
            tc.verifyFalse(any(contains(T.folder, "\")), 'folders are "/"-separated');
            tc.verifyTrue(all(strlength(T.files) > 0 & strlength(T.afterDownload) > 0 & strlength(T.from) > 0));
            % EVERY FILE STAYS AS DOWNLOADED (DATA_POOL.md section 2, revision of 2026-12-01): no row tells the
            % user to unpack, rename, move or sort; the one exception is the git clone of NRLMSISE-00, which
            % has no download file
            asIs = T.id ~= "nrlmsise00";
            tc.verifyTrue(all(startsWith(T.afterDownload(asIs), "save as it is")), strjoin(T.afterDownload(asIs & ~startsWith(T.afterDownload, "save as it is")), " | "));
            tc.verifyFalse(any(contains(lower(T.afterDownload(asIs)), ["unpack" "rename" "license_mcm" "side by side" ...
                "delete the archive" "without its" "unzip" "move "])));
            tc.verifyFalse(any(contains(T.folder, "<yyyy-mm-dd>")), 'no product is sorted into day folders');
            tc.verifyEqual(T.folder(T.id == "l1b"), "GRACEFO/L1B/RL04/<yyyy>/");
            tc.verifyEqual(T.probe(T.id == "nrlmsis21"), "ModelSources/nrlmsis21/nrlmsis2.1.tar.gz", 'NRL''s tarball is kept as it is');
            % EVERY PROBE IS BELOW ITS OWN FOLDER, so [ok] is decided where the user is told to put the files
            for k = 1:height(T)
                for p = split(T.probe(k), ";")'
                    tc.verifyTrue(startsWith(p, extractBefore(T.folder(k) + "<", "<")) || ...
                        startsWith(extractBefore(T.folder(k) + "<", "<"), extractBefore(p + "<", "<")), ...
                        T.id(k) + ": probe " + p + " is not below " + T.folder(k));
                end
            end
            % A PRODUCT ANOTHER TOOLBOX DOCUMENTS POINTS TO ITS OWNER (DATA_POOL.md section 4), no URL here
            other = T.owner ~= "NonGravForces";
            tc.verifyTrue(all(startsWith(T.from(other), "see " + T.owner(other) + ", docs/DATA_POOL.md section 6")));
            tc.verifyTrue(all(startsWith(T.from(~other), ["https://" "ftp://"])), 'an owned product names where it comes from');
            % the model sources sit in the pool's ModelSources/ (owner, 2026-11-30)
            tc.verifyEqual(T.id(T.group == "Model sources")', ["nrlmsise00" "nrlmsis21" "hwm14" "dtm2020"]);
            tc.verifyEqual(T.folder(T.group == "Model sources")', "ModelSources/" + ["nrlmsise00" "nrlmsis21" "hwm14" "dtm2020"] + "/");
            % THE LICENCE CLASS IS WHAT THIRD-PARTY-NOTICES.md RECORDS: every named heading exists,
            % and only "unreviewed" has none (a class without a record would be a declaration, R3).
            here = fileparts(mfilename('fullpath'));
            notices = string(splitlines(fileread(fullfile(fileparts(here), 'THIRD-PARTY-NOTICES.md'))));
            headings = strtrim(extractAfter(notices(startsWith(notices, "## ") | startsWith(notices, "### ")), " "));
            named = T.notice(T.notice ~= "");
            for k = 1:numel(named)
                tc.verifyTrue(any(headings == named(k)), "THIRD-PARTY-NOTICES.md has no heading """ + named(k) + """");
            end
            tc.verifyEqual(T.notice == "", T.licence == "unreviewed");
            % the selection options and outputs of 0.x are gone with the downloads
            tc.verifyError(@() NonGravForces.dataCatalog('PoolDays', "2020-01-01"), 'MATLAB:TooManyInputs');
            tc.verifyError(@() NonGravForces.dataCatalog('Items', "itsg"), 'MATLAB:TooManyInputs');
            tc.verifyError(@() localThree(), 'MATLAB:TooManyOutputs');
            % 'DataPool' adds the column present, and nothing else
            T2 = NonGravForces.dataCatalog('DataPool', string(tempname));
            tc.verifyEqual(T2(:, 1:width(T)), T);
            tc.verifyClass(T2.present, 'logical');
            % determinism
            [T3, r3] = NonGravForces.dataCatalog();
            tc.verifyEqual(T3, T); tc.verifyEqual(r3, report);
        end

        function fetchCatalogDeprecatedName(tc)
            % THE OLD NAME FORWARDS, WITH ONE WARNING PER CALL (renamed 1.1.0, removed 2.0.0): the same table
            % and report as dataCatalog, bitwise, plus the old column unpack (= afterDownload); 'Pool' is
            % 'DataPool'; both together are refused.
            pool = tc.freshPool();
            localTouch(fullfile(pool, "IGRF", "igrf14coeffs.txt"));
            [Tn, rn] = NonGravForces.dataCatalog('DataPool', pool);
            [To, ro] = tc.verifyWarning(@() NonGravForces.fetchCatalog('Pool', pool), 'NonGravForces:fetchCatalog:deprecatedName');
            tc.verifyEqual(removevars(To, "unpack"), Tn);
            tc.verifyEqual(To.unpack, Tn.afterDownload);
            tc.verifyEqual(ro, rn);
            T0 = tc.verifyWarning(@() NonGravForces.fetchCatalog(), 'NonGravForces:fetchCatalog:deprecatedName');
            tc.verifyEqual(removevars(T0, "unpack"), NonGravForces.dataCatalog());
            w = warning('off', 'NonGravForces:fetchCatalog:deprecatedName');
            restore = onCleanup(@() warning(w));
            tc.verifyEqual(NonGravForces.fetchCatalog('DataPool', pool), To);
            tc.verifyErrorId(@() NonGravForces.fetchCatalog('Pool', pool, 'DataPool', pool), 'NonGravForces:fetchCatalog:inputPool');
        end
    end

    methods (Test, TestTags = {'reference'})
        function dataCatalogReference(tc)
            % The spans against an authority not written here: the HAPI headers of the committed
            % TOLEOS and Swarm excerpts (startDate, stopDate), as the server returned them.
            T = NonGravForces.dataCatalog();
            here = fileparts(mfilename('fullpath'));
            files = dir(fullfile(fileparts(here), 'data', 'samples', 'toleos', '*.csv'));
            tc.assertEqual(numel(files), 3, 'one committed excerpt per TOLEOS dataset');
            for k = 1:numel(files)
                h = fileread(fullfile(files(k).folder, files(k).name));
                ds = string(regexp(h, '"x_dataset":\s*"([^"]+)"', 'tokens', 'once'));
                t0 = string(regexp(h, '"startDate":\s*"([^"Z]+)Z?"', 'tokens', 'once'));
                t1 = string(regexp(h, '"stopDate":\s*"([^"Z]+)Z?"', 'tokens', 'once'));
                row = T(startsWith(T.folder, "TOLEOS/" + ds + "/"), :);
                tc.assertEqual(height(row), 1, ds + " is not in the catalogue");
                tc.verifyEqual(row.first, datetime(t0, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss'), ds + " start");
                if ds == "GF_OPER_DNS1ACC_2_"
                    % ongoing: the catalogue keeps no end (the header's stopDate grows as TU Delft publishes)
                    tc.verifyTrue(isnat(row.last), ds + " is ongoing");
                else
                    tc.verifyEqual(row.last, datetime(t1, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss'), ds + " stop");
                end
                tc.verifyTrue(contains(row.from, "dataset=" + ds + "&"), ds + ": the HAPI request names the dataset");
            end
            files = dir(fullfile(fileparts(here), 'data', 'samples', 'swarm', '*.csv'));
            tc.assertNotEmpty(files);
            for k = 1:numel(files)
                h = fileread(fullfile(files(k).folder, files(k).name));
                t0 = string(regexp(h, '"startDate":\s*"(\d{4}-\d{2}-\d{2})', 'tokens', 'once'));
                tc.verifyEqual(T.first(T.id == "swarm"), datetime(t0, 'InputFormat', 'yyyy-MM-dd'), files(k).name);
            end
        end
    end

    methods (Test, TestTags = {'precision'})
        function dataCatalogPrecision(tc)
            % A pool built by hand: the probe file of igrf, NRL's tarball of nrlmsis21 as downloaded, and one
            % file in a Swarm year folder. Exactly those three are present, and the report says so :
            % "[ok]" with the folder for each, "[missing]" with from / file / then / to for the rest.
            pool = tc.freshPool();
            localTouch(fullfile(pool, "IGRF", "igrf14coeffs.txt"));
            localTouch(fullfile(pool, "ModelSources", "nrlmsis21", "nrlmsis2.1.tar.gz"));
            localTouch(fullfile(pool, "Swarm", "DNSxPOD", "2020", "SW_OPER_DNSAPOD_2_2020-01.csv"));
            [T, report] = NonGravForces.dataCatalog('DataPool', pool);
            tc.verifyEqual(sort(T.id(T.present))', ["igrf" "nrlmsis21" "swarm"]);
            lines = string(splitlines(report));
            tc.verifyEqual(lines(1), "Data (pool " + pool + ")");
            tc.verifyEqual(nnz(startsWith(lines, "  [ok]      ")), 3);
            tc.verifyEqual(nnz(startsWith(lines, "  [missing] ")), height(T) - 3);
            k = find(T.id == "igrf");
            tc.verifyTrue(any(lines == "  [ok]      " + T.description(k) + "   " + fullfile(pool, "IGRF") + filesep));
            % one missing block, written out by hand
            k = find(T.id == "spaceweather");
            i = find(lines == "  [missing] " + T.description(k));
            tc.assertNumElements(i, 1);
            tc.verifyEqual(lines(i + (1:4)), [ ...
                "            from  https://celestrak.org/SpaceData/SW-All.csv"; ...
                "            file  SW-All.csv"; ...
                "            then  save as it is"; ...
                "            to    " + fullfile(pool, "SpaceWeather") + filesep]);
            % the last line names the one unit that downloads (2026-12-01), which setup never calls
            tc.verifyEqual(lines(end - 1), "  Or let NonGravForces.downloadData fetch them (help NonGravForces.downloadData); setup never downloads.");
        end
    end

    methods (Test, TestTags = {'robustness'})
        function dataCatalogRobustness(tc)
            % a pool that does not exist holds nothing, and asking creates nothing
            ghost = string(tempname);
            T = NonGravForces.dataCatalog('DataPool', ghost);
            tc.verifyFalse(any(T.present));
            tc.verifyFalse(isfolder(ghost));
            % an empty product folder is not the product; three of hwm14's four probe files are not hwm14
            pool = tc.freshPool();
            mkdir(fullfile(pool, "Swarm", "DNSxPOD"));
            localTouch(fullfile(pool, "ModelSources", "hwm14", ["hwm14.f90" "hwm123114.bin" "dwm07b104i.dat"]));
            T = NonGravForces.dataCatalog('DataPool', pool);
            tc.verifyFalse(T.present(T.id == "swarm"), 'an empty Swarm folder is missing');
            tc.verifyFalse(T.present(T.id == "hwm14"), 'hwm14 without gd2qd.dat is missing');
            localTouch(fullfile(pool, "ModelSources", "hwm14", "gd2qd.dat"));
            T = NonGravForces.dataCatalog('DataPool', pool);
            tc.verifyTrue(T.present(T.id == "hwm14"));
            % an UNPACKED NRLMSIS 2.1 (the 0.x layout) is not the product: the tarball is (no fallback)
            localTouch(fullfile(pool, "ModelSources", "nrlmsis21", ["msis_calc.F90" "msis21.parm"]));
            T = NonGravForces.dataCatalog('DataPool', pool);
            tc.verifyFalse(T.present(T.id == "nrlmsis21"), 'unpacked NRLMSIS 2.1 files were taken for the tarball');
            % DTM2020 AS DOWNLOADED, with the repository's sub-folders or without them, under the name LICENSE;
            % the 0.x name LICENSE_MCM_DTM.txt is not LICENSE
            dtm = fullfile(pool, "ModelSources", "dtm2020");
            localTouch(fullfile(dtm, ["src/libswamif/dtm2020_F107_Kp-subr_MCM.f90" "data/DTM_2020_F107_Kp.dat" "LICENSE_MCM_DTM.txt"]));
            T = NonGravForces.dataCatalog('DataPool', pool);
            tc.verifyFalse(T.present(T.id == "dtm2020"), 'LICENSE_MCM_DTM.txt was taken for LICENSE');
            localTouch(fullfile(dtm, "LICENSE"));
            T = NonGravForces.dataCatalog('DataPool', pool);
            tc.verifyTrue(T.present(T.id == "dtm2020"), 'DTM2020 in src/libswamif/ and data/ with LICENSE');
            flat = fullfile(tc.freshPool(), "ModelSources", "dtm2020");
            localTouch(fullfile(flat, ["dtm2020_F107_Kp-subr_MCM.f90" "DTM_2020_F107_Kp.dat" "LICENSE"]));
            T = NonGravForces.dataCatalog('DataPool', fileparts(fileparts(flat)));
            tc.verifyTrue(T.present(T.id == "dtm2020"), 'DTM2020 with its three files side by side');
            % NO POOL: the same instructions with <pool>, the header says how to set DATAPOOL, nothing is [ok]
            [T, report] = NonGravForces.dataCatalog();
            lines = string(splitlines(report));
            tc.verifyEqual(lines(1), "Data (no pool set: setx DATAPOOL <folder>, or setupNonGravForces('DataPool', <folder>))");
            tc.verifyEqual(nnz(startsWith(lines, "  [no pool] ")), height(T));
            tc.verifyFalse(any(contains(lines, "[ok]")));
            tc.verifyEqual(nnz(startsWith(lines, "            to    <pool>" + filesep)), height(T));
        end
    end

    methods (Test, TestTags = {'metamorphic'})
        function dataCatalogMetamorphic(tc)
            % (1) THE POOL'S NAME CHANGES NOTHING BUT ITSELF: two pools with the same content give the
            % same table and the same report up to the root. (2) Adding one product's files flips that
            % product, and only it, from [missing] to [ok].
            a = tc.freshPool(); b = tc.freshPool();
            for p = [a b]
                localTouch(fullfile(p, "EOP", "finals2000A.all"));
            end
            [Ta, ra] = NonGravForces.dataCatalog('DataPool', a);
            [Tb, rb] = NonGravForces.dataCatalog('DataPool', b);
            tc.verifyEqual(Tb, Ta);
            tc.verifyEqual(string(replace(rb, b, a)), string(ra));
            localTouch(fullfile(b, "SPICE", "de440s.bsp"));
            Tc = NonGravForces.dataCatalog('DataPool', b);
            tc.verifyEqual(find(Tc.present ~= Ta.present), find(Ta.id == "de440"));
            % (3) the catalogue without 'DataPool' is the catalogue with it, minus the column
            tc.verifyEqual(NonGravForces.dataCatalog(), removevars(Ta, "present"));
        end
    end

    methods (Access = private)
        function pool = freshPool(tc)
            pool = string(tempname);
            mkdir(pool);
            tc.addTeardown(@() rmdir(pool, 's'));
        end
    end
end

function localTouch(files)
%LOCALTOUCH Empty files (and their folders): presence is by name, the content is never read.
for f = files
    if ~isfolder(fileparts(f)), mkdir(fileparts(f)); end
    fid = fopen(f, 'w'); fclose(fid);
end
end

function localThree()
[~, ~, ~] = NonGravForces.dataCatalog();
end
