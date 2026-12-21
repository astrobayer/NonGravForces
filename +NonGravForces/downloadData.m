function info = downloadData(varargin)
%DOWNLOADDATA Download the products NonGravForces reads into the data pool, after stating their size and licences.
%
%   info = NonGravForces.downloadData(products, DataPool=folder)
%   info = NonGravForces.downloadData(products, DataPool=folder, Days=d, Months=m)
%   info = NonGravForces.downloadData(products, DataPool=folder, DryRun=true)
%   info = NonGravForces.downloadData(products, DataPool=folder, AcceptLicences=ids)
%
%   THE ONE FUNCTION OF NonGravForces THAT USES THE NETWORK, and it is called by NOTHING in the toolbox:
%   not setup_NonGravForces (which prints what is missing, NonGravForces.dataCatalog), not
%   runTest_NonGravForces, not a test (every test injects a Downloader). The user decides when bytes
%   move. It does not build: after model sources arrive, run NonGravForces.buildMex('DataPool', folder)
%   (or setup_NonGravForces('DataPool', folder), which builds). Its shape is referenceSystem.downloadData's:
%   what to fetch first, the pool by name.
%
%   WHAT TO FETCH is the first argument, in the ids setup prints (NonGravForces.dataCatalog's column
%   id), or a named set, or both (united, in the catalogue's order):
%     "models"    the four model sources: nrlmsise00 nrlmsis21 hwm14 dtm2020
%     "standard"  what the standard preset reads: nrlmsise00 eop spaceweather f30 swarm
%     "precise"   what the precise preset reads: nrlmsis21 eop spaceweather ceres de440
%     "all"       every product of the catalogue (with the GROOPS SYN1deg grids, 2.5 GB)
%   Nothing is selected by default: a call without products is refused and lists the choices.
%
%   WHEN, for the dated products (the catalogue's column selection: "day" for itsg and l1b, "month" for
%   dst, swarm and the three TOLEOS datasets), is Days and Months. THE SELECTED PERIOD IS THEIR UNION:
%   a product selected by day takes every day of Days and every day of the months of Months, a product
%   selected by month every month of Months and every month a day of Days falls in. No product brings
%   another along. Each product keeps only the dates inside its own published span (dataCatalog's first
%   and last; an ongoing product ends with the last complete month; TU Graz's ITSG products have no day
%   from 2017-06-30 to 2018-05-31) and the plan counts the rest in its column outside. A dated product
%   selected and neither Days nor Months given is refused before anything is fetched; so is a product
%   named BY ITS ID that keeps no date (one reached through a set is reported, not refused).
%   Undated products ignore Days and Months, except that space weather (spaceweather) and Earth
%   orientation (eop) present in the pool are fetched again when they end before the last selected day.
%     element of Days                              element of Months
%     "yyyy-mm-dd"                                 "yyyy-mm"
%     "yyyy-mm-dd..yyyy-mm-dd"                     "yyyy-mm..yyyy-mm"        (inclusive)
%     "all"                                        "all"                     (each product's whole span)
%
%   LICENCES. Before anything moves, the plan is printed, with a licence block naming for every selected
%   product its licence class (open, academic, unstated, unreviewed: THIRD_PARTY_NOTICES.md), its terms
%   and the credit a publication based on it owes (dataCatalog's columns licence, licenceText,
%   attribution); info.licences returns the same. THE ACADEMIC-ONLY PRODUCTS (nrlmsis21: NRL's Open
%   Source Academic Research License; hwm14: CC BY-NC-ND, the licence of the article it is published
%   with; dtm2020: CNES's academic, non-commercial licence) ARE REFUSED
%   unless AcceptLicences names them (by id, or "academic" for all of them): the terms forbid commercial
%   use, and nobody should hold the files without having been shown that. A DryRun is never refused: it
%   shows what would need accepting. "unstated" (no licence and no grant) and "unreviewed" (the
%   provider's terms apply, unread here) are printed as such: silence is not a permission.
%
%   EVERYTHING GOES TO THE POOL (docs/DATA_POOL.md): into the product folders of NonGravForces.dataCatalog,
%   the model sources into <pool>/ModelSources/<id>, where NonGravForces.buildMex finds them; every file
%   exactly as a download by hand gives it, under its upstream name, nothing unpacked or renamed (NRL's
%   nrlmsis2.1.tar.gz stays a tarball; buildMex extracts it into the pool's cache). WITHOUT 'DataPool'
%   THE CALL REFUSES before any transfer; nothing is ever written into the toolbox.
%
%   ONE OWNER PER PRODUCT (DATA_POOL.md section 4). finals2000A.all and de440s.bsp are referenceSystem's:
%   fetched by referenceSystem.downloadData, and the kernel is then checked against the pin this toolbox
%   tested with. The GRACE-FO Level-1B days are gracefoReading's: fetched by gracefoReading.downloadL1b
%   (set "noLRI", one archive per day, as the server serves it). Everything else is this toolbox's.
%
%   PRESENCE IS DECIDED BY THE EXACT FILE, AND A DOWNLOAD BY ITS CONTENT. Every transfer lands in a
%   temporary file and replaces nothing until it passes its check: a SHA-256 pin (model sources, CERES,
%   de440s), the product's first lines (SW-All, IGRF, Dst, F30, ITSG, Swarm, TOLEOS) or the GROOPS magic;
%   gracefoReading checks the Level-1B archives (Content-Length, gzip signature). A present de440s.bsp is
%   hashed on every call and a present GROOPS file checked for its magic: a file failing is reported and
%   not replaced unless Overwrite is true. A status code is not a file.
%
%   EVERY ITEM IS ATTEMPTED AND EVERY FAILURE RECORDED, THEN ONE WARNING: a call that raised on the third
%   of ten files would lose the record of the two that arrived. Only a selection the function cannot
%   mean is refused, before any transfer.
%
%   THIS UNIT PRINTS (the second, with dependencyReport, that may; auditPackage check 4): the plan and the
%   licences before anything moves, one line per transfer, the outcome. 'Verbose' false silences it.
%
%   Changed 3.0.0 (2026-12-16, owner: "It is confusing to use"): products is a positional argument in
%   dataCatalog's ids; Days and Months replace PoolDays, PoolMonths, SwarmMonths and DensityMonths;
%   Overwrite replaces FetchModels, FetchData, FetchKernels, FetchGroops and FetchPool; Items and Models
%   are gone; the default of downloading 7.6 GB is gone; DryRun, AcceptLicences and Transport are new;
%   Level-1B is fetched by its owner. The old names are refused by the arguments block.
%
% INPUT ARGUMENTS
%   Name      Size  Type    Units  Description
%   ----      ----  ----    -----  -----------
%   products  1xN   string  -      Ids of NonGravForces.dataCatalog and/or the sets "models",
%                                  "standard", "precise", "all". Required (an empty list is refused).
%
% NAME-VALUE ARGUMENTS
%   Name            Size  Type             Units  Description
%   ----            ----  ----             -----  -----------
%   DataPool        1x1   string           -      REQUIRED: absolute path of the data pool, an existing
%                                                 folder. Nothing is looked up: pass
%                                                 NonGravForces.dataPool() for the folder DATAPOOL names.
%   Days            1xD   string           -      Days for the dated products (syntax above). Default none.
%   Months          1xM   string           -      Months for the dated products (syntax above). Default none.
%   Overwrite       1x1   logical          -      Fetch every selected item again, also when present
%                                                 (default false: a present file is kept).
%   AcceptLicences  1xA   string           -      The academic-only products whose terms you accept: their
%                                                 ids, or "academic" for all. Default none.
%   DryRun          1x1   logical          -      Print and return the plan and the licences; fetch
%                                                 nothing, refuse nothing for want of acceptance (default
%                                                 false). Each item reads "present" or "planned".
%   Verbose         1x1   logical          -      Print the plan, the licences, each transfer and the
%                                                 outcome (default true).
%   FileID          1x1   double           -      File identifier from fopen the printed lines also go
%                                                 to; -1 (default) none (ci-admin R8, logbook).
%   ShowOnScreen    1x1   logical          -      Print the lines on screen (default true).
%   Downloader      1x1   function_handle  -      Called as Downloader(url, target, timeout_s); it writes
%                                                 target or raises. Default [] (an https/ftp transfer, 60 s
%                                                 timeout, one retry). Passed on to referenceSystem.downloadData
%                                                 for EOP and the kernel, whose signature it is. The tests
%                                                 inject one that never reaches the network.
%   Transport       1x1   struct           -      Passed on to gracefoReading.downloadL1b for the Level-1B
%                                                 days (fields listing, head, get; its signature). Default
%                                                 [] (gracefoReading's own). The tests inject one.
%   Today           1x1   datetime         -      The date "all" and "in the future" are judged against;
%                                                 default today (UTC). The tests pass a fixed date.
%
% OUTPUT ARGUMENTS
%   Name  Size  Type    Units  Description
%   ----  ----  ----    -----  -----------
%   info  1x1   struct  -      .dataPool (string); .products (1xP string, the selected ids); .days,
%                              .months (1xK string, the period as given, expanded: "yyyy-MM-dd",
%                              "yyyy-MM"); .dryRun (logical);
%                              .plan (table, one row per selected product: id, group, selection,
%                              items (count), present, toFetch, download_MB (to fetch, double),
%                              outside (dates outside the product's span), licence, accepted (logical:
%                              may be fetched), owner);
%                              .download_MB (double, the sum of plan.download_MB);
%                              .licences (table, one row per selected product: id, licence,
%                              licenceText, attribution, notice, accepted);
%                              .records (struct array, one per item: id, name, action, file, source).
%                              action is "present", "planned" (DryRun), "fetched", "incomplete: ..." or
%                              "failed: ..."; a failed one names its cause and the url to fetch by hand.
%
% ACCURACY
%   Not applicable: a transfer. download_MB is the catalogue's size per item times the items to fetch
%   (good to a factor of two where dataCatalog marks an estimate).
%
% ERRORS
%   NonGravForces:downloadData:inputProducts         No product given, or a name that is neither a
%                                                    dataCatalog id nor a set.
%   NonGravForces:downloadData:inputSyntax           A Days or Months element is not a day, a month, a
%                                                    range or "all", or not a calendar date.
%   NonGravForces:downloadData:inputRange            A range ends before it starts.
%   NonGravForces:downloadData:inputSpan             A date after 'Today'; a product named by its id that
%                                                    keeps no selected date in its span; "all" for a
%                                                    product without a recorded first date (dst).
%   NonGravForces:downloadData:inputSpanMissing      A dated product is selected and neither Days nor
%                                                    Months is given.
%   NonGravForces:downloadData:inputAcceptLicences   AcceptLicences names neither "academic" nor a
%                                                    dataCatalog id.
%   NonGravForces:downloadData:inputLicence          An academic-only product is selected and not
%                                                    accepted (not raised by a DryRun).
%   NonGravForces:downloadData:inputDownloader       Downloader is neither [] nor a scalar function handle.
%   NonGravForces:downloadData:inputTransport        Transport is neither [] nor a struct with function
%                                                    handles listing, head, get.
%   NonGravForces:downloadData:inputDataPool         'DataPool' is not given (raised before any transfer).
%   NonGravForces:downloadData:inputPathNotAbsolute  'DataPool' is not an absolute path.
%   NonGravForces:downloadData:dataNoSuchFolder      'DataPool' is not an existing folder; it is not created.
%   Raised inside one transfer and CAUGHT into its record, never out of the call:
%   NonGravForces:downloadData:dataDownload          A transfer failed twice, or an owner's download
%                                                    function is not on the path.
%   NonGravForces:downloadData:dataFile              A file to hash cannot be opened.
%
% WARNINGS
%   NonGravForces:downloadData:incompleteFetch       At least one record failed or is incomplete; read
%                                                    info.records and run again.
%
% REFERENCES
%   docs/DATA_POOL.md (sections 4 and 6); THIRD_PARTY_NOTICES.md; referenceSystem.downloadData;
%   gracefoReading.downloadL1b; HANDOVER Part I (2026-12-16).
%
% EXAMPLE
%   p = NonGravForces.dataPool();                                   % the folder DATAPOOL names
%   % the plan and the licences of what the standard preset reads, for January 2020; nothing fetched
%   info = NonGravForces.downloadData("standard", DataPool=p, Months="2020-01", DryRun=true);
%   info.plan(:, ["id" "items" "toFetch" "download_MB" "licence"])
%   % the standard preset's density model, then build it
%   NonGravForces.downloadData("nrlmsise00", DataPool=p);  NonGravForces.buildMex('Target', "nrlmsise00", 'DataPool', p);
%   % NRLMSIS 2.1, after reading its terms
%   NonGravForces.downloadData("nrlmsis21", DataPool=p, AcceptLicences="nrlmsis21");
%   % a month of GRACE-FO Level-1B and TU Graz's products for its first week
%   NonGravForces.downloadData("l1b", DataPool=p, Months="2020-01");
%   NonGravForces.downloadData("itsg", DataPool=p, Days="2020-01-01..2020-01-07");
%
% See also setup_NonGravForces, NonGravForces.dataCatalog, NonGravForces.dataPool, NonGravForces.buildMex,
% referenceSystem.downloadData, gracefoReading.downloadL1b.
%
% KEYWORDS download fetch data pool model sources licence network
% Created 2026-12-01 by Claude Opus 5.5 (Anthropic), from the download code setupNonGravForces held until 0.22.0 (2026-08-27..2026-11-28, Claude Fable 5, Opus 5 and Opus 5.5); 2.0.0 (unified setup) 2026-12-11; 3.0.0 (products by catalogue id, Days/Months, licences shown and academic ones accepted, Level-1B by its owner) 2026-12-16 by Claude Opus 5.5 (Anthropic).
arguments (Repeating)
    varargin
end
[options, dataPairs, leading] = NonGravForces.internal.optionsEntry( ...
    "downloadData", ["Downloader" "Transport"], varargin, 1);
products = leadingArguments(leading{:});
data = dataArguments(dataPairs{:});
for dataName = string(fieldnames(data))'
    options.(dataName) = data.(dataName);
end
P.MSIS_URL = "https://git.linta.de/~brodo/nrlmsise-00.git";
P.MSIS_COMMIT = "bc9a2feba4344e74201281e563332688a4d09cc3";
% NRLMSIS 2.1: NRL's release tarball of 2022-04-04, digest measured 2026-09-15.
P.MSIS21_URL = "https://map.nrl.navy.mil/map/pub/nrl/NRLMSIS/NRLMSIS2.1/nrlmsis2.1.tar.gz";
P.MSIS21_SHA256 = "41e47b29f795d36a5cc252b2858aa2a384c4a7323ace3d48d3ea2f2b37a1a6a8";
% HWM14: NRL's supplement to Drob et al. (2015), and the two data files NRL's server answers 403 for,
% from rilma/pyHWM14 at 115fd958. Digests measured 2026-09-15, when checkhwm14 built from exactly these
% files reproduced NRL's Check/gfortran.txt line for line.
hwmNrl = "https://map.nrl.navy.mil/map/pub/nrl/HWM/HWM14/HWM14_ess224-sup-0002-supinfo/";
hwmPy = "https://raw.githubusercontent.com/rilma/pyHWM14/115fd958f4d196d6eb89bf6d997b5930355ada98/data/";
P.hwm14 = struct( ...
    'name', {"hwm14.f90", "hwm123114.bin", "checkhwm14.f90", "Check/gfortran.txt", "README.txt", "dwm07b104i.dat", "gd2qd.dat"}, ...
    'url',  {hwmNrl + "hwm14.f90", hwmNrl + "hwm123114.bin", hwmNrl + "checkhwm14.f90", hwmNrl + "Check/gfortran.txt", ...
             hwmNrl + "README.txt", hwmPy + "dwm07b104i.dat", hwmPy + "gd2qd.dat"}, ...
    'sha256', {"6bb4e031917b44c93201f0289ada8bf6f6d81eb3f292c89151c6937e2e7bf76e", "6e445f8337c7efc815b7ff7f9f967d8a9a16b469d93df9c46e54930553beb906", ...
               "6a58eaafb065ffa9d34cfba409f865531b8cbe7c1a0ee274ca6c21fcbeb26091", "2b1d4f4f103be3531393c48bf32d034548babfb6c080549884cad9fd3a2c8652", ...
               "14b6e5e48d346ff034e2f6bfd7f26dc550945c9b90ad9661c7710e721ac89b15", "f2b8eff002d55b0f6d49d202c73b7a9cb6685f2c6bb57f1291a2adc7aa07cf4f", ...
               "6bb1f2384e30b409240ee92c32726ed2a3d73eb550c05e0969d1178032319804"});
% DTM2020 (operational: F10.7 and Kp), CNES, as SWAMI's MCM repository ships it at a pinned commit; each file
% at its path in the repository (name = the path below the base URL).
dtm = "https://raw.githubusercontent.com/swami-h2020-eu/mcm/a488a7c9d030bfbe86e88ab3d28a7ec5589b92e0/";
P.dtm2020 = struct( ...
    'name', {"src/libswamif/dtm2020_F107_Kp-subr_MCM.f90", "data/DTM_2020_F107_Kp.dat", "LICENSE"}, ...
    'url',  {dtm + "src/libswamif/dtm2020_F107_Kp-subr_MCM.f90", dtm + "data/DTM_2020_F107_Kp.dat", dtm + "LICENSE"}, ...
    'sha256', {"1b109af61c85b90177d028e89fa0a6ba1c7208fb6e0f50fb1a793062a1e2f208", "c08f7ca61a3521a736a857850bd6cacd169f9302c356dc8523608b1a1d941588", ...
               "b45cc69494a849efd7232d3e2de85480c8ac6e389c974244a9b882aeab4e5085"});
P.SW_URL = "https://celestrak.org/SpaceData/SW-All.csv";
% IGRF-14, IAGA V-MOD; byte-identical to the SHA-256 data/igrf/README.md records (2026-09-09).
P.IGRF_URL = "https://www.ngdc.noaa.gov/IAGA/vmod/coeffs/igrf14coeffs.txt";
% CERES EBAF 4.2.1 on ESGF (obs4MIPs, dataset version v20260220); the SHA-256 are ESGF's own.
P.CERES_BASE = "https://esgf-node.ornl.gov/thredds/fileServer/user_pub_work/obs4MIPs/NASA-LaRC/CERES-EBAF-4-2-1/mon";
P.CERES_FILES = ["rsut" "rlut" "rsdt"] + "_mon_CERES-EBAF-4-2-1_NASA-GISS_gn_200003-202509.nc";
P.CERES_SHA256 = ["6869b2207d86ec6581a6518f63b65f41fc209dda4ea5e64afbf6f3b6d47ea592", ...
                  "1e611d51416d512a945ee4a61983f5c88a991f08a6aee6d6d7662ea76bd9ab5a", ...
                  "3e4cd4ad8f1c283369cd2dd385ac3f655c4e10c9ed2a6b954b829097a61125e8"];
% de440s.bsp: the digest MEASURED here (not quoted from the fetcher, O-40); referenceSystem's catalogue
% now records the same value, which tNgfDownloadData compares when referenceSystem is on the path.
P.DE440_FILE = "de440s.bsp";
P.DE440_SHA256 = "c1c7feeab882263fc493a9d5a5b2ddd71b54826cdf65d8d17a76126b260a49f2";
% GROOPS data pool at TU Graz: no pin (1.25 GB, revised without notice); the magic is checked.
P.GROOPS_BASE = "https://ftp.tugraz.at/pub/ITSG/groops/data";
P.GROOPS = struct( ...
    'name', {"CERES_SYN1deg_albedo_climatology.dat", "CERES_SYN1deg_longwaveFlux_climatology.dat", ...
             "earth_ceres_reflectivity_grid2.5.dat", "earth_ceres_emissivity_grid2.5.dat"}, ...
    'folder', {"earthRadiationPressure", "earthRadiationPressure", "albedo", "albedo"}, ...
    'id', {"groops-syn1deg", "groops-syn1deg", "groops-grid", "groops-grid"});
% Observations: no SHA-256 pins (the days are a parameter, CLS rewrites daily); first lines checked.
P.DST_BASE = "https://wdc.kugi.kyoto-u.ac.jp/dst_final";      % /<yyyymm>/dst<yymm>.for.request
P.F30_BASE = "ftp://ftpsedr.cls.fr/pub/previsol/solarflux/observation";
P.F30_FILES = ["radio_flux_adjusted_observation.txt" "radio_flux_absolute_observation.txt"];
P.ITSG_BASE = "https://ftp.tugraz.at/pub/ITSG/satelliteOrbitProducts/operational";
P.ITSG_PRODUCTS = ["attitude" "nonConservativeForces" "reducedDynamicOrbit"];
% TU Graz's operational spans (server listing, 2026-11-06): GRACE until 2017-06-29, GRACE-FO from
% 2018-06-01; dataCatalog's first (2002-04-04) is the start of the first.
P.ITSG_GRACE_LAST = datetime(2017, 6, 29);
P.ITSG_GRACEFO_FIRST = datetime(2018, 6, 1);
P.HAPI = "https://vires.services/hapi/data";
P.SWARM_SATS = ["A" "B" "C"];
P.TIMEOUT_S = 60;
% THE NAMED SETS: what each preset reads (Options' presets; standard's density scale "combined" is
% Swarm's factor with the F30 driver fit as fallback, precise reads CERES and the DE440 Sun).
S = struct('models', ["nrlmsise00" "nrlmsis21" "hwm14" "dtm2020"], ...
    'standard', ["nrlmsise00" "eop" "spaceweather" "f30" "swarm"], ...
    'precise', ["nrlmsis21" "eop" "spaceweather" "ceres" "de440"]);

% ---- THE SELECTION, EXPANDED AND CHECKED BEFORE ANY NETWORK ACTION OR ANY LOOK AT THE POOL
C = NonGravForces.dataCatalog();
[dl, ownerDl] = localResolveDownloader(options.Downloader);
localCheckTransport(options.Transport);
[ids, named] = localSelect(products, C, S);
accept = localAccepted(options.AcceptLicences, C);
today = options.Today;
if isnat(today), today = datetime('now', 'TimeZone', 'UTC'); end
today.TimeZone = '';
today = dateshift(today, 'start', 'day');
period = localPeriod(options.Days, options.Months, today);
sel = C(ismember(C.id, ids), :);
dated = sel.selection ~= "none";
if any(dated) && ~period.given
    NonGravForces.fail("downloadData", "inputSpanMissing", ...
        "%s %s selected by date and no Days or Months is given -> pass Days=""yyyy-mm-dd..yyyy-mm-dd"" or Months=""yyyy-mm"" (or ""all"")", ...
        strjoin(sel.id(dated), ", "), localIsAre(nnz(dated)));
end
dates = cell(height(sel), 1);
outside = zeros(height(sel), 1);
for k = 1:height(sel)
    [dates{k}, outside(k)] = localDates(sel(k, :), period, today, P);
    if dated(k) && isempty(dates{k}) && named(sel.id(k))
        NonGravForces.fail("downloadData", "inputSpan", ...
            "%s keeps no selected date: its span is %s -> choose Days or Months inside it", sel.id(k), localSpanText(sel(k, :), today, P));
    end
end
pool = localPool(options.DataPool);

% ---- THE ITEMS, from the pool alone: what is there, what a call would fetch
lastDay = NaT;
for k = find(dated)'
    if ~isempty(dates{k})
        if sel.selection(k) == "day", d = max(dates{k}); else, d = dateshift(max(dates{k}), 'end', 'month'); end
        lastDay = max([lastDay, d]);
    end
end
targets = localNoTargets();
for k = 1:height(sel)
    targets = [targets, localTargets(sel(k, :), dates{k}, pool, P)]; %#ok<AGROW>
end
for t = 1:numel(targets)
    targets(t).state = localState(targets(t), lastDay, P);
end
plan = localPlanTable(sel, targets, outside, accept, options.Overwrite);
licences = table(sel.id, sel.licence, sel.licenceText, sel.attribution, sel.notice, plan.accepted, ...
    'VariableNames', ["id" "licence" "licenceText" "attribution" "notice" "accepted"]);
info.dataPool = pool;
info.products = sel.id';
info.days = period.daysText;
info.months = period.monthsText;
info.dryRun = options.DryRun;
info.plan = plan;
info.download_MB = sum(plan.download_MB);
info.licences = licences;
v = options.Verbose;
say = @(varargin) localSay(v, options, varargin{:});
if v
    localPrintPlan(info, options);
end
% ---- THE LICENCE GATE: an academic-only product not accepted is refused before anything moves
refused = ~plan.accepted;
if any(refused) && ~options.DryRun
    terms = strjoin(sel.id(refused) + " (" + sel.licenceText(refused) + ")", "; ");
    NonGravForces.fail("downloadData", "inputLicence", ...
        "%s %s licensed for academic, non-commercial use only: %s -> read the terms (THIRD_PARTY_NOTICES.md) and, " + ...
        "if they fit your use, pass AcceptLicences=[""%s""] (or ""academic""); otherwise leave %s out", ...
        strjoin(sel.id(refused), ", "), localIsAre(nnz(refused)), terms, strjoin(sel.id(refused), """ """), ...
        localThem(nnz(refused)));
end
% ---- THE TRANSFERS (none in a DryRun)
records = localNoRecords();
if options.DryRun
    for t = targets
        if options.Overwrite || any(t.state == ["missing" "stale"])
            action = "planned";
        elseif t.state == "present"
            action = "present";
        else
            action = "failed: " + extractAfter(t.state, "bad: ");
        end
        records(end+1) = localRecord(t, action); %#ok<AGROW>
    end
else
    records = localExecute(targets, pool, P, options, dl, ownerDl, say);
end
info.records = records;
if v
    localPrintOutcome(info, options);
end
bad = startsWith([records.action], ["failed" "incomplete"]);
if any(bad) && ~options.DryRun
    warning("NonGravForces:downloadData:incompleteFetch", "%d of %d record(s) failed or are incomplete -> read " + ...
        "info.records (each names its cause and its url) and run NonGravForces.downloadData again", nnz(bad), numel(records));
end
end

% ================================================================================ the selection
function [ids, named] = localSelect(products, C, S)
%LOCALSELECT The selected catalogue ids in the catalogue's order, and which were named by their id.
products = strtrim(products);
sets = string(fieldnames(S))';
choices = "the sets " + strjoin("""" + [sets "all"] + """", ", ") + " or the ids " + strjoin(C.id', ", ");
if isempty(products)
    NonGravForces.fail("downloadData", "inputProducts", ...
        "no product is named -> pass what to fetch as the first argument: %s (NonGravForces.dataCatalog lists them)", choices);
end
unknown = products(~ismember(products, [C.id' sets "all"]));
if ~isempty(unknown)
    NonGravForces.fail("downloadData", "inputProducts", "unknown product(s) %s -> choose from %s", strjoin(unknown, ", "), choices);
end
want = strings(1, 0);
for p = products
    if p == "all"
        want = [want, C.id']; %#ok<AGROW>
    elseif any(p == sets)
        want = [want, S.(p)]; %#ok<AGROW>
    else
        want = [want, p]; %#ok<AGROW>
    end
end
ids = C.id(ismember(C.id, want))';
named = dictionary(ids, ismember(ids, products));
end

function accept = localAccepted(list, C)
%LOCALACCEPTED The ids whose academic licence the caller accepts ("academic" stands for every one).
bad = list(~ismember(list, [C.id' "academic"]));
if ~isempty(bad)
    NonGravForces.fail("downloadData", "inputAcceptLicences", ...
        "AcceptLicences names %s -> name the academic-only products by id (%s) or pass ""academic""", ...
        strjoin(bad, ", "), strjoin(C.id(C.licence == "academic")', ", "));
end
if any(list == "academic"), accept = C.id(C.licence == "academic")'; else, accept = list; end
end

function period = localPeriod(days, months, today)
%LOCALPERIOD Days and Months parsed and expanded: explicit dates (sorted, unique) and the "all" flags.
[d, allD, dText] = localExpand(days, "day", "Days", today);
[m, allM, mText] = localExpand(months, "month", "Months", today);
period = struct('days', d, 'months', m, 'all', allD || allM, 'given', ~isempty(days) || ~isempty(months), ...
    'daysText', dText, 'monthsText', mText);
end

function [d, isAll, txt] = localExpand(list, kind, name, today)
%LOCALEXPAND Days or months from singles and "a..b" ranges (sorted, unique) and whether "all" is among them.
d = NaT(1, 0);
isAll = false;
if kind == "day"
    pat = digitsPattern(4) + "-" + digitsPattern(2) + "-" + digitsPattern(2);
    fmt = 'yyyy-MM-dd';
    last = today;
else
    pat = digitsPattern(4) + "-" + digitsPattern(2);
    fmt = 'yyyy-MM';
    last = dateshift(today, 'start', 'month');
end
for e = strtrim(list)
    if e == "all"
        isAll = true;
        continue
    end
    parts = split(e, "..");
    if ~(numel(parts) <= 2 && all(matches(parts, pat)))
        NonGravForces.fail("downloadData", "inputSyntax", ...
            "%s element ""%s"" is not ""%s"", ""%s..%s"" or ""all"" -> e.g. ""%s""", name, e, fmt, fmt, fmt, string(today, fmt));
    end
    % A date that does not round-trip is not a calendar date ("2021-02-29" would roll over to March).
    try
        a = datetime(parts(1), 'InputFormat', fmt);
        b = datetime(parts(end), 'InputFormat', fmt);
        ok = ~any(isnat([a b])) && string(a, fmt) == parts(1) && string(b, fmt) == parts(end);
    catch
        ok = false;
    end
    if ~ok
        NonGravForces.fail("downloadData", "inputSyntax", "%s element ""%s"" is not a calendar date -> correct it", name, e);
    end
    if b < a
        NonGravForces.fail("downloadData", "inputRange", "%s range ""%s"" ends before it starts -> swap its ends", name, e);
    end
    if b > last
        NonGravForces.fail("downloadData", "inputSpan", "%s element ""%s"" reaches past today (%s) -> end it by %s", ...
            name, e, string(today, 'yyyy-MM-dd'), string(last, fmt));
    end
    d = [d, localStep(a, b, kind)]; %#ok<AGROW>
end
d = unique(d);
txt = string(d, fmt);
if isAll, txt = [txt, "all"]; end
end

function d = localStep(a, b, kind)
if kind == "day", d = a:caldays(1):b; else, d = a:calmonths(1):b; end
end

function [d, nOut] = localDates(row, period, today, P)
%LOCALDATES One product's dates: the union of the period's days and months in its own unit, kept inside its
%   span; nOut counts the selected dates the span does not hold. Undated products: none.
d = NaT(1, 0); nOut = 0;
if row.selection == "none", return, end
[first, last] = localSpan(row, today, P);
if row.selection == "day"
    cand = period.days;
    for m = period.months
        cand = [cand, m:caldays(1):dateshift(m, 'end', 'month')]; %#ok<AGROW>
    end
    if period.all
        if isnat(first), localNoFirst(row); end
        cand = [cand, first:caldays(1):last];
    end
    cand = unique(cand);
    keep = cand >= first & cand <= last;
    if row.id == "itsg"
        keep = keep & (cand <= P.ITSG_GRACE_LAST | cand >= P.ITSG_GRACEFO_FIRST);
    end
else
    cand = [period.months, dateshift(period.days, 'start', 'month')];
    if period.all
        if isnat(first), localNoFirst(row); end
        cand = [cand, dateshift(first, 'start', 'month'):calmonths(1):dateshift(last, 'start', 'month')];
    end
    cand = unique(cand);
    lo = first; if isnat(lo), lo = datetime(-Inf, 1, 1); end
    keep = cand + calmonths(1) > lo & cand <= last;          % the month overlaps the span
end
d = cand(keep);
nOut = nnz(~keep);
end

function localNoFirst(row)
NonGravForces.fail("downloadData", "inputSpan", ...
    "%s has no recorded first date, so ""all"" names no span -> give its months explicitly", row.id);
end

function [first, last] = localSpan(row, today, P)
%LOCALSPAN The product's span: dataCatalog's first and last, an ongoing product ending with the last
%   complete month (the day before this month's first).
first = row.first;
if ~isnat(first), first = dateshift(first, 'start', 'day'); end
last = row.last;
if isnat(last)
    last = dateshift(today, 'start', 'month') - caldays(1);
else
    last = dateshift(last, 'start', 'day');
end
if row.id == "itsg" && isnat(first), first = P.ITSG_GRACEFO_FIRST; end
end

function s = localSpanText(row, today, P)
[first, last] = localSpan(row, today, P);
if row.selection == "month", fmt = 'yyyy-MM'; else, fmt = 'yyyy-MM-dd'; end
if isnat(first), a = "(no recorded start)"; else, a = string(first, fmt); end
s = a + ".." + string(last, fmt);
if row.id == "itsg"
    s = s + " without " + string(P.ITSG_GRACE_LAST + caldays(1), fmt) + ".." + string(P.ITSG_GRACEFO_FIRST - caldays(1), fmt);
end
end

% ==================================================================================== the items
function t = localNoTargets()
t = struct('id', {}, 'name', {}, 'url', {}, 'dst', {}, 'kind', {}, 'check', {}, 'day', {}, 'state', {});
end

function t = localTarget(id, name, url, dst, kind, check)
t = struct('id', id, 'name', name, 'url', url, 'dst', string(dst), 'kind', kind, 'check', check, 'day', NaT, 'state', "");
end

function t = localTargets(row, dates, pool, P)
%LOCALTARGETS The items of one product: one per file (a model source as a whole), each with the check its
%   reply must pass. kind: "git", "archive", "files", "rs" (referenceSystem's), "l1b" (gracefoReading's),
%   "get" (a file judged by its check: "head:<regex>", "gzhead:<regex>", "sha:<hex>", "groops").
t = localNoTargets();
id = row.id;
ms = fullfile(pool, "ModelSources");
switch id
    case "nrlmsise00"
        t = localTarget(id, "nrlmsise00", P.MSIS_URL + " @ " + P.MSIS_COMMIT, fullfile(ms, "nrlmsise00"), "git", "");
    case "nrlmsis21"
        t = localTarget(id, "nrlmsis21", P.MSIS21_URL, fullfile(ms, "nrlmsis21", "nrlmsis2.1.tar.gz"), "archive", "sha:" + P.MSIS21_SHA256);
    case {"hwm14", "dtm2020"}
        t = localTarget(id, id, strjoin([P.(id).url], " "), fullfile(ms, id), "files", "");
    case "eop"
        t = localTarget(id, "eop", "referenceSystem.downloadData(""EOP"", Series=""finals2000A"")", ...
            fullfile(pool, "EOP", "finals2000A.all"), "rs", "");
    case "de440"
        t = localTarget(id, "de440", "referenceSystem.downloadData(""SPICE"", de440s.bsp)", ...
            fullfile(pool, "SPICE", P.DE440_FILE), "rs", "sha:" + P.DE440_SHA256);
    case "spaceweather"
        t = localTarget(id, "spaceweather", P.SW_URL, fullfile(pool, "SpaceWeather", "SW-All.csv"), "get", "head:^DATE,BSRN,ND,KP1");
    case "igrf"
        t = localTarget(id, "igrf", P.IGRF_URL, fullfile(pool, "IGRF", "igrf14coeffs.txt"), "get", "head:IGRF");
    case "f30"
        for f = P.F30_FILES
            t(end+1) = localTarget(id, "f30 " + extractBefore(f, "_observation"), P.F30_BASE + "/" + f, ...
                fullfile(pool, "SpaceWeather", "F30", f), "get", "head:^# File created by CLS"); %#ok<AGROW>
        end
    case "ceres"
        for k = 1:numel(P.CERES_FILES)
            variable = extractBefore(P.CERES_FILES(k), "_");
            t(end+1) = localTarget(id, "ceres " + variable, P.CERES_BASE + "/" + variable + "/gn/v20260220/" + P.CERES_FILES(k), ...
                fullfile(pool, "CERES", "EBAF", P.CERES_FILES(k)), "get", "sha:" + P.CERES_SHA256(k)); %#ok<AGROW>
        end
    case {"groops-syn1deg", "groops-grid"}
        for f = P.GROOPS([P.GROOPS.id] == id)
            t(end+1) = localTarget(id, "groops " + extractBefore(f.name + ".", "."), P.GROOPS_BASE + "/" + f.folder + "/" + f.name, ...
                fullfile(pool, "EarthRadiationPressure", f.name), "get", "groops"); %#ok<AGROW>
        end
    case "dst"
        for m = dates
            ym = string(m, 'yyyyMM'); yymm = extractAfter(ym, 2);
            t(end+1) = localTarget(id, "dst " + ym, P.DST_BASE + "/" + ym + "/dst" + yymm + ".for.request", ...
                fullfile(pool, "SpaceWeather", "Dst", "dst" + yymm + ".for.request"), "get", "head:^DST" + yymm); %#ok<AGROW>
        end
    case "itsg"
        % TU Graz names GRACE-A/B "GRACE-1/-2" and GRACE-C/D "GRACEFO-1/-2"
        for d = dates
            yyyy = string(year(d)); ymd = string(d, 'yyyy-MM-dd');
            if d <= P.ITSG_GRACE_LAST, sats = ["GRACE-1" "GRACE-2"]; else, sats = ["GRACEFO-1" "GRACEFO-2"]; end
            for s = sats
                for p = P.ITSG_PRODUCTS
                    file = s + "_" + p + "_" + ymd + ".txt.gz";
                    t(end+1) = localTarget(id, "itsg " + s + " " + p + " " + ymd, P.ITSG_BASE + "/" + s + "/" + p + "/" + yyyy + "/" + file, ...
                        fullfile(pool, "ITSG", "operational", s, p, yyyy, file), "get", "gzhead:^groops instrument"); %#ok<AGROW>
                end
            end
        end
    case "swarm"
        for m = dates
            ym = string(m, 'yyyy-MM');
            span = "&start=" + string(m, 'yyyy-MM-dd') + "T00:00:00Z&stop=" + string(m + calmonths(1), 'yyyy-MM-dd') + "T00:00:00Z";
            for s = P.SWARM_SATS
                ds = "SW_OPER_DNS" + s + "POD_2_";
                t(end+1) = localTarget(id, "swarm " + s + " " + ym, P.HAPI + "?dataset=" + ds + span + "&format=csv&include=header", ...
                    fullfile(pool, "Swarm", "DNSxPOD", string(year(m)), ds + ym + ".csv"), "get", "head:^#\s*\{"); %#ok<AGROW>
            end
        end
    case {"toleos-champ", "toleos-grace", "toleos-gracefo"}
        % one HAPI CSV per month, clipped to the dataset's span (VirES answers 400 to a request reaching
        % outside startDate..stopDate); the dataset and the span are dataCatalog's
        ds = extractBetween(row.folder, "TOLEOS/", "/");
        for m = dates
            t0 = max(m, row.first);
            t1 = m + calmonths(1);
            if ~isnat(row.last), t1 = min(t1, row.last); end
            span = "&start=" + string(t0, 'yyyy-MM-dd''T''HH:mm:ss') + "Z&stop=" + string(t1, 'yyyy-MM-dd''T''HH:mm:ss') + "Z";
            ym = string(m, 'yyyy-MM');
            t(end+1) = localTarget(id, "toleos " + ds + " " + ym, P.HAPI + "?dataset=" + ds + span + "&format=csv&include=header", ...
                fullfile(pool, "TOLEOS", ds, string(year(m)), ds + ym + ".csv"), "get", "head:^#\s*\{"); %#ok<AGROW>
        end
    case "l1b"
        for d = dates
            ymd = string(d, 'yyyy-MM-dd');
            t(end+1) = localTarget(id, "l1b " + ymd, "gracefoReading.downloadL1b(DateRange=""" + ymd + """, Sets=""noLRI"")", ...
                fullfile(pool, "GRACEFO", "L1B", "RL04", string(year(d)), "gracefo_1B_" + ymd + "_RL04.ascii.noLRI.tgz"), "l1b", ""); %#ok<AGROW>
            t(end).day = d;
        end
end
end

function s = localState(t, lastDay, P)
%LOCALSTATE "present", "missing", "stale" (space weather or EOP ending before the last selected day) or
%   "bad: <why>" (a present file failing its content check: de440s.bsp's pin, the GROOPS magic).
switch t.kind
    case "git"
        here = isfile(fullfile(t.dst, "nrlmsise-00.c"));
    case "files"
        here = all(arrayfun(@(f) isfile(fullfile(t.dst, f.name)), P.(t.id)));
    otherwise
        here = isfile(t.dst);
end
if ~here
    s = "missing";
    return
end
s = "present";
if t.id == "de440"
    got = localSha256(t.dst);
    if got ~= P.DE440_SHA256
        s = "bad: the file on disk has SHA-256 " + got + ", not the pinned " + P.DE440_SHA256 + ...
            " -> it is not the kernel this toolbox was tested with; delete it, or rerun with Overwrite=true";
    end
elseif t.check == "groops" && ~localGroopsMagic(t.dst)
    s = "bad: the file is not a GROOPS binary -> delete it, or rerun with Overwrite=true";
elseif ~isnat(lastDay) && any(t.id == ["spaceweather" "eop"])
    if t.id == "eop", kind = "eop"; else, kind = "sw"; end
    if ~(localLastDate(t.dst, kind) >= lastDay)
        s = "stale";
    end
end
end

function plan = localPlanTable(sel, targets, outside, accept, overwrite)
%LOCALPLANTABLE One row per selected product: items, present, to fetch, size to fetch, licence.
n = height(sel);
[items, present, toFetch] = deal(zeros(n, 1));
for k = 1:n
    st = string([targets([targets.id] == sel.id(k)).state]);   % string([]) when the product has no item
    items(k) = numel(st);
    present(k) = nnz(st == "present");
    if overwrite, toFetch(k) = items(k); else, toFetch(k) = nnz(st == "missing" | st == "stale"); end
end
accepted = sel.licence ~= "academic" | ismember(sel.id, accept);
plan = table(sel.id, sel.group, sel.selection, items, present, toFetch, toFetch .* sel.download_MB, outside, ...
    sel.licence, accepted, sel.owner, 'VariableNames', ...
    ["id" "group" "selection" "items" "present" "toFetch" "download_MB" "outside" "licence" "accepted" "owner"]);
end

% ================================================================================ the transfers
function records = localExecute(targets, pool, P, options, dl, ownerDl, say)
%LOCALEXECUTE Every item: kept when present (and not Overwrite), otherwise fetched by its kind; the
%   Level-1B days in one call of their owner per run of consecutive days.
records = localNoRecords();
l1b = targets([targets.kind] == "l1b");
for t = targets([targets.kind] ~= "l1b")
    if startsWith(t.state, "bad") && ~options.Overwrite
        records(end+1) = localRecord(t, "failed: " + extractAfter(t.state, "bad: ")); %#ok<AGROW>
        continue
    end
    if t.state == "present" && ~options.Overwrite
        records(end+1) = localRecord(t, "present"); %#ok<AGROW>
        continue
    end
    switch t.kind
        case "git",     r = localFetchMsis(t, P, say);
        case "archive", r = localTransfer(t, '.tar.gz', dl, P.TIMEOUT_S, say);
        case "files",   r = localFetchFiles(t, P.(t.id), dl, P.TIMEOUT_S, say);
        case "rs",      r = localOwner(t, pool, options.Overwrite || t.state == "stale", ownerDl, options.Verbose, P);
        otherwise
            if endsWith(t.dst, ".gz"), ext = '.txt.gz'; elseif endsWith(t.dst, ".nc"), ext = '.nc'; else, ext = '.txt'; end
            r = localTransfer(t, ext, dl, P.TIMEOUT_S, say);
    end
    records(end+1) = r; %#ok<AGROW>
end
records = [records, localFetchL1b(l1b, pool, options)];
end

function r = localRecord(t, action)
r = struct('id', t.id, 'name', t.name, 'action', action, 'file', t.dst, 'source', t.url);
if ~any(action == ["present" "fetched"]), r.file = ""; end
end

function r = localNoRecords()
r = struct('id', {}, 'name', {}, 'action', {}, 'file', {}, 'source', {});
end

function r = localTransfer(t, ext, dl, timeout, say)
%LOCALTRANSFER One file: into a temporary name, judged by its check, moved to its place only when it passes.
tmp = [tempname ext];
cleanup = onCleanup(@() localQuietDelete(tmp));
say('NonGravForces.downloadData: fetching %s from %s\n', t.name, t.url);
try
    dl(t.url, tmp, timeout);
    [ok, why] = localAccept(tmp, t.check);
    if ok
        folder = fileparts(t.dst);
        if ~isfolder(folder), mkdir(folder); end
        movefile(tmp, t.dst, 'f');
        r = localRecord(t, "fetched");
    else
        r = localRecord(t, "failed: " + why + " -> the reply was discarded; fetch it by hand from " + t.url);
    end
catch err
    r = localRecord(t, "failed: " + string(err.message) + " -> fetch it by hand from " + t.url);
end
clear cleanup
if r.action ~= "fetched", say('NonGravForces.downloadData: %s %s\n', t.name, r.action); end
end

function [ok, why] = localAccept(file, check)
%LOCALACCEPT A reply against its item's check: the content a status code is not.
if startsWith(check, "sha:")
    got = localSha256(file);
    ok = got == extractAfter(check, "sha:");
    why = "its SHA-256 " + got + " is not the pin " + extractAfter(check, "sha:");
elseif check == "groops"
    ok = localGroopsMagic(file);
    why = "the reply is not a GROOPS binary";
else
    gz = startsWith(check, "gzhead:");
    ok = localPoolContent(file, extractAfter(check, ":"), gz);
    why = "the reply is not the expected product (its first lines do not match)";
end
end

function r = localFetchFiles(t, files, dl, timeout, say)
%LOCALFETCHFILES Model source files fetched one by one into the folder at their path below the base URL, each
%   kept only if its SHA-256 is the pin.
say('NonGravForces.downloadData: fetching %s (%d files)\n', t.name, numel(files));
for f = files
    tmp = [tempname '.part'];
    cleanup = onCleanup(@() localQuietDelete(tmp));
    try
        dl(f.url, tmp, timeout);
        got = localSha256(tmp);
    catch err
        r = localRecord(t, "failed: " + f.name + ": " + string(err.message) + " -> fetch " + f.url + " by hand into " + t.dst);
        say('NonGravForces.downloadData: %s\n', r.action);
        return
    end
    if got ~= f.sha256
        r = localRecord(t, "failed: " + f.name + ": SHA-256 " + got + " is not the pin " + f.sha256 + " -> the reply was discarded");
        say('NonGravForces.downloadData: %s\n', r.action);
        return
    end
    target = fullfile(t.dst, f.name);          % the server's sub-folder kept (Check/, src/libswamif/, data/)
    if ~isfolder(fileparts(target)), mkdir(fileparts(target)); end
    movefile(tmp, target, 'f');
    clear cleanup
end
r = localRecord(t, "fetched");
end

function r = localFetchMsis(t, P, say)
%LOCALFETCHMSIS The NRLMSISE-00 C source by git clone at the pinned commit (the server is a git repository,
%   not a release file, so no Downloader serves it).
dst = t.dst;
if isfolder(dst), rmdir(dst, 's'); end
say('NonGravForces.downloadData: fetching NRLMSISE-00 from %s (commit %s)\n', P.MSIS_URL, extractBefore(P.MSIS_COMMIT, 8));
parent = fileparts(dst);
if ~isfolder(parent), mkdir(parent); end
[st, out] = system(sprintf('git clone --quiet "%s" "%s"', P.MSIS_URL, dst));
if st == 0
    [st, out] = system(sprintf('git -C "%s" checkout --quiet %s', dst, P.MSIS_COMMIT));
end
if st ~= 0
    if isfolder(dst), rmdir(dst, 's'); end        % never leave a half-clone for buildMex to digest
    r = localRecord(t, "failed: git: " + string(strtrim(out)) + " -> clone it by hand: git clone " + P.MSIS_URL + " " + dst + ...
        " && git -C " + dst + " checkout " + P.MSIS_COMMIT);
    say('NonGravForces.downloadData: %s\n', r.action);
    return
end
r = localRecord(t, "fetched");
end

function r = localOwner(t, pool, overwrite, ownerDl, verbose, P)
%LOCALOWNER One file of referenceSystem's product (EOP, SPICE) through referenceSystem.downloadData; its
%   state mapped, and de440s.bsp then checked against this toolbox's pin.
if strlength(string(which("referenceSystem.downloadData"))) == 0
    r = localRecord(t, "failed: referenceSystem.downloadData is not on the path -> run setup_referenceSystem; its products " + ...
        "(EOP, SPICE) are fetched by their owner, never by a second download here");
    return
end
if t.id == "eop"
    product = "EOP"; args = {'Series', "finals2000A"}; file = "finals2000A.all";
else
    product = "SPICE"; args = {}; file = P.DE440_FILE;
end
Cr = referenceSystem.dataCatalogue();
Cr = Cr(Cr.Product == product & Cr.File == file, :);
try
    st = warning('off', 'referenceSystem:downloadData:incompleteFetch');   % reported once, by this function
    back = onCleanup(@() warning(st));
    m = referenceSystem.downloadData(product, args{:}, 'Catalogue', Cr, 'DataPool', pool, 'Overwrite', overwrite, ...
        'Verbose', verbose, 'Downloader', ownerDl);
    clear back
catch err
    r = localRecord(t, "failed: " + string(err.identifier) + ": " + string(err.message));
    return
end
row = m(m.File == file, :);
if isempty(row)
    r = localRecord(t, "failed: referenceSystem.downloadData returned no row for " + file);
    return
end
t.url = row.Url(1);
t.dst = row.Path(1);
state = row.State(1);
if startsWith(state, "FAILED")
    r = localRecord(t, "failed: " + strtrim(extractAfter(state, "FAILED |")) + " -> fetch it by hand from " + row.Url(1));
    return
end
r = localRecord(t, state);          % "present" or "fetched"
if t.id == "de440"
    got = localSha256(t.dst);
    if got ~= P.DE440_SHA256
        r = localRecord(t, "failed: the file on disk has SHA-256 " + got + ", not the pinned " + P.DE440_SHA256 + ...
            " -> it is not the kernel this toolbox was tested with; delete it, or rerun with Overwrite=true");
    end
end
end

function records = localFetchL1b(targets, pool, options)
%LOCALFETCHL1B The GRACE-FO Level-1B days through their owner, gracefoReading.downloadL1b (set "noLRI"),
%   one call per run of consecutive days to fetch; its report mapped to one record per day.
records = localNoRecords();
if isempty(targets), return, end
fetch = arrayfun(@(t) options.Overwrite || t.state ~= "present", targets);
for t = targets(~fetch)
    records(end+1) = localRecord(t, "present"); %#ok<AGROW>
end
targets = targets(fetch);
if isempty(targets), return, end
if strlength(string(which("gracefoReading.downloadL1b"))) == 0
    for t = targets
        records(end+1) = localRecord(t, "failed: gracefoReading.downloadL1b is not on the path -> run setup_gracefoReading; " + ...
            "the Level-1B days are fetched by their owner"); %#ok<AGROW>
    end
    return
end
if options.Overwrite, mode = "all"; else, mode = "update"; end
extra = {};
if ~isempty(options.Transport), extra = {'Transport', options.Transport}; end
d = [targets.day];
breaks = [0, find(days(diff(d)) > 1), numel(d)];
for r = 1:numel(breaks) - 1
    run = targets(breaks(r) + 1:breaks(r + 1));
    range = [run(1).day, run(end).day];
    try
        st = warning('off', 'gracefoReading:downloadL1b:downloadFailed');   % reported once, by this function
        back = onCleanup(@() warning(st));
        rep = gracefoReading.downloadL1b('DataPool', pool, 'DateRange', range, 'Sets', "noLRI", 'Mode', mode, ...
            'Verbose', options.Verbose, extra{:});
        clear back
    catch err
        for t = run
            records(end+1) = localRecord(t, "failed: " + string(err.identifier) + ": " + string(err.message)); %#ok<AGROW>
        end
        continue
    end
    for t = run
        row = rep(string(rep.day, 'yyyy-MM-dd') == string(t.day, 'yyyy-MM-dd') & rep.set == "noLRI", :);
        if isempty(row)
            rec = localRecord(t, "failed: the server lists no noLRI archive for " + string(t.day, 'yyyy-MM-dd') + ...
                " -> check https://isdc-data.gfz.de/grace-fo/Level-1B/JPL/INSTRUMENT/RL04/" + year(t.day) + "/");
        else
            t.url = row.url(1);
            t.dst = row.file(1);
            switch row.status(1)
                case "downloaded", rec = localRecord(t, "fetched");
                case "skipped",    rec = localRecord(t, "present");
                otherwise,         rec = localRecord(t, "failed: " + row.message(1) + " -> fetch it by hand from " + row.url(1));
            end
        end
        records(end+1) = rec; %#ok<AGROW>
    end
end
end

% ================================================================================= the printing
function localPrintPlan(info, options)
%LOCALPRINTPLAN The plan and the licences, before anything moves.
say = @(varargin) NonGravForces.internal.logbook(sprintf(varargin{:}), ...
    options.FileID, options.ShowOnScreen);                 % R8
p = info.plan;
say('NonGravForces.downloadData: %s into %s\n', localIf(info.dryRun, "plan (DryRun: nothing is fetched)", "plan"), info.dataPool);
if ~isempty(info.days) || ~isempty(info.months)
    say('  period: Days %s; Months %s\n', localList(info.days), localList(info.months));
end
say('  %-16s %6s %8s %9s %10s  %s\n', 'product', 'items', 'present', 'to fetch', 'MB', 'note');
for k = 1:height(p)
    note = "";
    if p.outside(k) > 0, note = sprintf('%d selected date(s) outside its span', p.outside(k)); end
    if p.items(k) == 0 && p.selection(k) ~= "none", note = "no selected date in its span"; end
    say('  %-16s %6d %8d %9d %10.1f  %s\n', p.id(k), p.items(k), p.present(k), p.toFetch(k), p.download_MB(k), note);
end
say('  total: %d item(s) to fetch, about %.0f MB (%.2f GB)\n', sum(p.toFetch), info.download_MB, info.download_MB / 1024);
L = info.licences;
say('Licences of the selected products (THIRD_PARTY_NOTICES.md; not legal advice):\n');
for k = 1:height(L)
    say('  %-16s %-10s %s\n', L.id(k), L.licence(k), L.licenceText(k));
    if strlength(L.attribution(k)) > 0
        say('  %-16s %-10s credit: %s\n', '', '', L.attribution(k));
    end
    if L.licence(k) == "academic"
        if L.accepted(k)
            say('  %-16s %-10s accepted (AcceptLicences)\n', '', '');
        else
            say('  %-16s %-10s NOT ACCEPTED: refused unless AcceptLicences names "%s" (or "academic")\n', '', '', L.id(k));
        end
    end
end
end

function localPrintOutcome(info, options)
%LOCALPRINTOUTCOME One line per item that was fetched or failed (a DryRun: the counts alone), then what to do next.
say = @(varargin) NonGravForces.internal.logbook(sprintf(varargin{:}), ...
    options.FileID, options.ShowOnScreen);                 % R8
r = info.records;
for k = find(~ismember([r.action], ["present" "planned"]))
    say('  %-40s %s\n', r(k).name, r(k).action);
end
n = @(a) nnz(startsWith([r.action], a));
say('NonGravForces.downloadData: %d present, %d fetched, %d planned, %d failed or incomplete\n', ...
    n("present"), n("fetched"), n("planned"), n("failed") + n("incomplete"));
if any([r.action] == "fetched" & ismember([r.id], ["nrlmsise00" "nrlmsis21" "hwm14" "dtm2020"]))
    say('NonGravForces.downloadData: model sources arrived -> build them with NonGravForces.buildMex(''DataPool'', <pool>) (or setup_NonGravForces(''DataPool'', <pool>))\n');
end
end

% ======================================================================================= the helpers
function pool = localPool(pool)
%LOCALPOOL The folder to fill: given, absolute and existing (rule 4 and DATA_POOL.md section 4).
if strlength(strtrim(pool)) == 0
    NonGravForces.fail("downloadData", "inputDataPool", ...
        "no folder to fill is given -> pass DataPool=<absolute folder> (NonGravForces.dataPool() names the folder DATAPOOL holds)");
end
NonGravForces.absolutePath(pool, "downloadData", "DataPool");
if ~isfolder(pool)
    NonGravForces.fail("downloadData", "dataNoSuchFolder", ...
        "the data pool %s does not exist -> create the folder first; downloadData does not create the pool root", pool);
end
end

function [dl, ownerDl] = localResolveDownloader(dl)
%LOCALRESOLVEDOWNLOADER The transfer to use, and the one passed on to referenceSystem.downloadData ([] = its own).
if isempty(dl)
    dl = @localDownload;
    ownerDl = [];            % referenceSystem.downloadData's own transfer
elseif isa(dl, 'function_handle') && isscalar(dl)
    ownerDl = dl;
else
    NonGravForces.fail("downloadData", "inputDownloader", ...
        "Downloader is a %s -> pass [] or a function handle called as Downloader(url, target, timeout_s)", class(dl));
end
end

function localCheckTransport(t)
%LOCALCHECKTRANSPORT [] or gracefoReading's transport: a scalar struct of three function handles.
if isempty(t), return, end
ok = isstruct(t) && isscalar(t) && all(isfield(t, ["listing" "head" "get"])) && ...
    all(cellfun(@(f) isa(f, 'function_handle'), {t.listing, t.head, t.get}));
if ~ok
    NonGravForces.fail("downloadData", "inputTransport", ...
        "Transport is a %s -> pass [] or a struct with function handles listing, head, get (gracefoReading.downloadL1b's)", class(t));
end
end

function out = localIf(c, a, b)
if c, out = a; else, out = b; end
end

function s = localIsAre(n)
if n == 1, s = "is"; else, s = "are"; end
end

function s = localThem(n)
if n == 1, s = "it"; else, s = "them"; end
end

function s = localList(x)
if isempty(x), s = "none"; else, s = strjoin(x, " "); end
end

function t = localLastDate(file, kind)
%LOCALLASTDATE The date of a complete file's last record: SW-All "yyyy-mm-dd,...", finals2000A "yymmdd".
t = NaT;
fid = fopen(file, 'r');
if fid < 0, return, end
closer = onCleanup(@() fclose(fid));
fseek(fid, 0, 'eof');
n = ftell(fid);
fseek(fid, max(0, n - 8192), 'bof');
lines = splitlines(string(fread(fid, [1 Inf], '*char')));
lines = lines(strlength(strtrim(lines)) > 0);
if isempty(lines), return, end
last = lines(end);
if kind == "sw"
    tok = regexp(last, '^(\d{4}-\d{2}-\d{2}),', 'tokens', 'once');
    if ~isempty(tok), t = datetime(tok{1}, 'InputFormat', 'yyyy-MM-dd'); end
else
    tok = regexp(last, '^\s*(\d{1,2})\s*(\d{1,2})\s*(\d{1,2})\s', 'tokens', 'once');
    if ~isempty(tok)
        y = str2double(tok{1}); y = y + 1900 + 100 * (y < 73);
        t = datetime(y, str2double(tok{2}), str2double(tok{3}));
    end
end
end

function localSay(verbose, options, varargin)
%LOCALSAY One line of progress when Verbose, through the carried logbook (ci-admin R8).
if verbose, NonGravForces.internal.logbook(sprintf(varargin{:}), options.FileID, options.ShowOnScreen); end
end

function tf = localPoolContent(file, pattern, gz)
%LOCALPOOLCONTENT The first lines of a fetched file -- decompressed first when it is a .gz -- match.
if ~gz
    tf = localHeadMatches(file, pattern);
    return
end
tf = false;
here = tempname;
mkdir(here);
gone = onCleanup(@() rmdir(here, 's'));
try
    out = gunzip(file, here);
catch
    return          % not gzip: an HTML error page, typically
end
tf = ~isempty(out) && localHeadMatches(out{1}, pattern);
clear gone
end

function tf = localGroopsMagic(file)
%LOCALGROOPSMAGIC The first bytes are 'B' plus a length-prefixed type name starting "gridded".
tf = false;
fid = fopen(file, 'r');
if fid < 0, return; end
closer = onCleanup(@() fclose(fid));
if fread(fid, 1, '*char') ~= 'B', return; end
n = fread(fid, 1, 'uint64');
if isempty(n) || n < 7 || n > 64, return; end
tf = startsWith(string(fread(fid, n, '*char')'), "gridded");
end

function tf = localHeadMatches(file, pattern)
%LOCALHEADMATCHES The first ten lines of a file contain the pattern: the content check a status code is not.
tf = false;
fid = fopen(file, 'r');
if fid < 0, return; end
closer = onCleanup(@() fclose(fid));
for k = 1:10
    line = fgetl(fid);
    if ~ischar(line), return; end
    if ~isempty(regexp(line, pattern, 'once'))
        tf = true;
        return
    end
end
end

function localQuietDelete(f)
%LOCALQUIETDELETE Remove a temporary file without turning a cleanup into an error.
if isfile(f)
    try
        delete(f);
    catch
    end
end
end

function h = localSha256(file)
%LOCALSHA256 The SHA-256 of a file, lower-case hex; refuses BEFORE registering fclose on a bad id.
[fid, why] = fopen(file, 'r');
if fid < 0
    NonGravForces.fail("downloadData", "dataFile", "cannot open %s to hash it (%s) -> the file is missing or unreadable", file, why);
end
closer = onCleanup(@() fclose(fid));
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(fread(fid, Inf, '*uint8'));
h = string(lower(reshape(dec2hex(typecast(md.digest(), 'uint8'), 2)', 1, [])));
end

function localDownload(url, target, timeout)
%LOCALDOWNLOAD The default Downloader: one url's content into target, or an error. Content is checked
%   by every caller after this returns (pins, first lines, the GROOPS magic).
url = string(url);
if startsWith(url, "ftp://")
    localFtpGet(target, url);
else
    localHttp(target, url, timeout);
end
end

function localFtpGet(tmp, url)
%LOCALFTPGET One file by anonymous FTP: websave speaks HTTP only, and CLS publishes F30 by FTP only.
tok = regexp(char(url), '^ftp://([^/]+)(/.*)/([^/]+)$', 'tokens', 'once');
if isempty(tok)
    NonGravForces.fail("downloadData", "dataDownload", "not an ftp://host/path/file URL: %s -> correct the URL", url);
end
here = tempname;
mkdir(here);
gone = onCleanup(@() rmdir(here, 's'));
f = ftp(tok{1});
closer = onCleanup(@() close(f));
cd(f, tok{2});
mget(f, tok{3}, here);
clear closer
movefile(fullfile(here, tok{3}), tmp, 'f');
clear gone
end

function localHttp(tmp, url, timeout)
%LOCALHTTP One https file: websave with the timeout (MATLAB's default of 5 s lost NRLMSIS 2.1 on CI run
%   38786016017), retried once after 5 s; a server that fails twice is reported with both causes.
opts = weboptions('Timeout', timeout);
first = "";
for attempt = 1:2
    try
        websave(tmp, char(url), opts);
        return
    catch err
        if attempt == 1
            first = string(err.message);
            pause(5);
        else
            NonGravForces.fail("downloadData", "dataDownload", "two attempts failed: (1) %s (2) %s -> retry later, or fetch %s by hand", ...
                first, string(err.message), url);
        end
    end
end
end

function products = leadingArguments(products)
% The optional positional arguments, as the arguments block declared them.
arguments
    products (1,:) string = strings(1, 0)
end
end

function data = dataArguments(data)
% The data this function takes by name: what is no option (options standard, section 2).
arguments
    data.Downloader = []
    data.Transport = []
end
end
