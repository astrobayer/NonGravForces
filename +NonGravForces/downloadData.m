function info = downloadData(options)
%DOWNLOADDATA Download the products NonGravForces reads into the data pool: model sources, reference data, observations.
%
%   info = NonGravForces.downloadData
%   info = NonGravForces.downloadData('DataPool', "E:\DATAPOOL")
%   info = NonGravForces.downloadData('Items', "swarm", 'SwarmMonths', "2020-01..2020-03")
%   info = NonGravForces.downloadData('Models', "nrlmsise00", 'FetchData', "never", 'FetchKernels', "never", ...
%       'FetchGroops', "never", 'FetchPool', "never")
%
%   THE ONE FUNCTION OF NonGravForces THAT USES THE NETWORK, and it is called by NOTHING in the
%   toolbox: not setupNonGravForces (which prints what is missing, NonGravForces.dataCatalog), not
%   ciGate, not a test (every test injects a Downloader). The user decides when bytes move, as with
%   referenceSystem.downloadData, whose shape this function follows. It does not build: after model
%   sources arrive, run NonGravForces.buildMex (or setupNonGravForces, which builds).
%   Changed 2026-12-01: these options were setupNonGravForces' until 0.22 (FetchModels was FetchMsis).
%
%   WITH NO ARGUMENTS it downloads every product at the default extent: the four model sources, the
%   reference data (SW-All, IGRF-14, the GRACE-FO Level-1B day 2020-01-01 of GRACE-C, CERES EBAF, the
%   GROOPS grids, finals2000A and de440s.bsp through referenceSystem), the observations of the
%   reference days 2008-01-01 and 2020-01-01..03 (Dst, F30, TU Graz's products, Swarm and TOLEOS
%   densities), and the month 2020-01 (GRACE-C/D Level-1B, every day). That is about 7.6 GB on a
%   first run; THE SIZE IS PRINTED BEFORE THE FIRST TRANSFER (an upper bound: files already in the
%   pool are not fetched again).
%
%   EVERYTHING GOES TO THE POOL (docs/DATA_POOL.md; owner 2026-11-08 and 2026-11-30): the data into
%   the product folders of NonGravForces.dataCatalog, the model sources into <pool>/ModelSources/<id>,
%   where NonGravForces.buildMex finds them. WITHOUT A POOL THE CALL REFUSES before any transfer
%   (NonGravForces:dataPool:dataPoolUnset); nothing is ever written into the toolbox.
%
%   ONE OWNER PER PRODUCT (DATA_POOL.md section 4). finals2000A.all and de440s.bsp are
%   referenceSystem's products: they are fetched by referenceSystem.downloadData into <pool>/EOP and
%   <pool>/SPICE, never by a second download here, and the kernel is then checked against the pin
%   this toolbox tested with. GRACE-FO Level-1B is gracefoReading's product; the day archives are
%   fetched here, from GFZ's ISDC, into the product's own folder <pool>/GRACEFO/L1B/RL04/<yyyy>/, as
%   the server serves them (gracefo_1B_<yyyy-mm-dd>_RL04.ascii.noLRI.tgz; gracefoReading.poolFiles
%   opens them). DATA_POOL.md section 4 also names gracefoReading.downloadL1b, which writes the same
%   archives into the same folder; this unit does not call it.
%
%   EVERY FILE IS WRITTEN EXACTLY AS A DOWNLOAD BY HAND GIVES IT (docs/DATA_POOL.md section 2, revision
%   of 2026-12-01): under its upstream name, in the folder of NonGravForces.dataCatalog, with the
%   server's sub-folders where the catalogue lists them (HWM14's Check/gfortran.txt; DTM2020's
%   src/libswamif/, data/ and LICENSE); nothing is unpacked or renamed. NRL's nrlmsis2.1.tar.gz stays a
%   tarball; NonGravForces.buildMex extracts it into the pool's cache.
%
%   PRESENCE IS DECIDED BY THE EXACT FILE, AND A DOWNLOAD BY ITS CONTENT. Every transfer lands in a
%   temporary file and replaces nothing until it passes its check: a SHA-256 pin (model sources, CERES,
%   de440s), the product's first lines (SW-All, IGRF, Dst, F30, ITSG, Swarm, TOLEOS, Level-1B
%   archives), or the GROOPS magic. A status code is not a file: an HTML error page saved under the
%   right name is the failure these checks catch. The present de440s.bsp is hashed on every call,
%   not only when downloaded. A Level-1B archive is kept only when the members this toolbox reads
%   start with an L1B 'header:'; they are read in a temporary folder by this function's own tar
%   reader (MATLAB's untar takes no member list) and deleted, the archive itself is what is kept.
%
%   EVERY ENTRY IS ATTEMPTED AND EVERY FAILURE RECORDED, THEN ONE WARNING (as referenceSystem's
%   D98): a function that raised on the third of ten files would lose the record of the two that
%   arrived. Only a selection the function cannot mean is refused, before any transfer.
%
%   THIS UNIT PRINTS (the second, with dependencyReport, that may; auditPackage check 4): the size
%   before anything moves, one line per transfer and the summary. 'Verbose' false silences it.
%
%   SELECTION SYNTAX (PoolDays, PoolMonths, SwarmMonths, DensityMonths). Each element is one of
%     "yyyy-mm-dd" or "yyyy-mm"                    a single day or month
%     "yyyy-mm-dd..yyyy-mm-dd", "yyyy-mm..yyyy-mm" an inclusive range
%     "all"                                        every day or month the provider publishes
%   Elements are united, sorted and de-duplicated. "all" for PoolDays is the union of TU Graz's
%   operational spans (GRACE 2002-04-04..2017-06-29, GRACE-FO from 2018-06-01), about 8800 days.
%   An ongoing product ends, for "all", on the last day of the month before 'Today'.
%   THE TOLEOS GAP (DensityMonths): no mission flew 2017-11..2018-04. "all" is the union of the
%   missions' spans (304 months); a range across the gap keeps its flown months and skips the gap's
%   (info.plan lists exactly what is fetched); an element that selects no flown month, or reaches past
%   the last TOLEOS month, is refused.
%
% INPUT ARGUMENTS
%   Name      Size  Type     Units  Description
%   ----      ----  ----     -----  -----------
%   (none)
%
% NAME-VALUE ARGUMENTS
%   Name          Size  Type     Units  Description
%   ----          ----  ----     -----  -----------
%   DataPool      1x1   string   -      Root of the data pool. Default "": NonGravForces.dataPool resolves
%                                       it (DATAPOOL, then the preference astrobayer/dataPool); none
%                                       named refuses. Never written into the preference.
%   Verbose       1x1   logical  -      Print the size, each transfer and the summary (default true).
%   FetchModels   1x1   string   -      The four model sources: "ifMissing" (default) fetches what is
%                                       absent from <pool>/ModelSources/<id>, "never" leaves them, "force"
%                                       fetches again.
%   FetchMsis     1x1   string   -      Deprecated alias of FetchModels (warning
%                                       NonGravForces:downloadData:deprecatedName; removed in 2.0.0).
%   Models        1xN   string   -      The model sources considered, any of "nrlmsise00" "nrlmsis21"
%                                       "hwm14" "dtm2020" (dataCatalog's ids; its licence column states
%                                       each one's terms); default all four. One left out is never
%                                       fetched, whatever FetchModels says, and its record says so.
%   FetchData     1x1   string   -      The same three settings for the reference data: SW-All, IGRF-14,
%                                       the Level-1B day 2020-01-01 (GNV1B, SCA1B, MAG1B of GRACE-C),
%                                       CERES EBAF, finals2000A.
%   FetchKernels  1x1   string   -      The same three settings for de440s.bsp (referenceSystem's).
%   FetchGroops   1x1   string   -      The same three settings for the GROOPS Earth-radiation grids
%                                       (the two SYN1deg climatologies are 1.25 GB each).
%   FetchPool     1x1   string   -      The same three settings for the observations of PoolDays and the
%                                       months of PoolMonths, SwarmMonths and DensityMonths.
%   PoolDays      1xN   string   -      Reference days: Dst (each day's month and the one before), F30,
%                                       TU Graz's attitude, nonConservativeForces and reducedDynamicOrbit
%                                       of both satellites, and the Swarm and TOLEOS months they fall in.
%                                       Default "2008-01-01" "2020-01-01" "2020-01-02" "2020-01-03";
%                                       strings(1, 0) fetches no reference-day observation, F30 included.
%   PoolMonths    1xM   string   -      Whole months from 2018-06: GRACE-C/D Level-1B ACT1B, GNV1B, SCA1B,
%                                       THR1B, IMU1B of every day (about 150 MB per day archive), the
%                                       Swarm month, and SW-All and finals2000A refetched when they end
%                                       before the last month. Default "2020-01".
%   SwarmMonths   1xS   string   -      Swarm A/B/C DNSxPOD months from 2014-01, about 40 MB each.
%                                       Default "2020-01".
%   DensityMonths 1xD   string   -      TOLEOS months (CHAMP, GRACE-A, GRACE-FO 1, whichever flew).
%                                       Default "2008-01" "2020-01".
%   Items         1xI   string   -      Ids to consider; default empty = all. A download id
%                                       (info.catalog.id), or an id of NonGravForces.dataCatalog, which
%                                       selects every download id serving that product (info.catalog.product:
%                                       "l1b" is l1b-reference and pool-l1b, "toleos-champ" is toleos). An id
%                                       left out is not fetched and says so when absent; a listed id whose
%                                       setting is "never" is refused.
%   Downloader    1x1   function_handle -  Called as Downloader(url, target, timeout_s); it writes target
%                                       or raises. Default [] (an https/ftp transfer, 60 s timeout, one
%                                       retry). It is passed on to referenceSystem.downloadData for EOP
%                                       and the kernel, whose signature it is. The tests inject one that
%                                       never reaches the network. Every reply is still checked here.
%   Today         1x1   datetime -      The date "all" and "in the future" are judged against; default
%                                       today (UTC). The tests pass a fixed date.
%
% OUTPUT ARGUMENTS
%   Name  Size  Type    Units  Description
%   ----  ----  ----    -----  -----------
%   info  1x1   struct  -      .dataPool (string), .download_MB (double: the upper bound printed first),
%                              .catalog (table, one row per download id: id, product (the
%                              NonGravForces.dataCatalog id), group, setting, parameter, download_MB
%                              (per item), selected, count (items this selection implies)),
%                              .plan (.PoolDays, .PoolMonths, .SwarmMonths, .DensityMonths: the
%                              expanded selection, 1xK string; .Items; .toleos; .today),
%                              .models, .modelsLeftOut (1xK string),
%                              .sources (struct array, one per model source: name, id, action, dir,
%                              source, message), .items (struct array, one per data file or day:
%                              name, id, action, file, source). action is "present", "fetched",
%                              "missing (...)", "incomplete: ..." or "failed: ..."; a failed one names
%                              its cause and the url to fetch by hand.
%
% ACCURACY
%   Not applicable: a transfer. The size printed first is the per-item download size times the item
%   count (download_MB measured 2026-11-06 except where marked an estimate, good to a factor of two).
%
% ERRORS
%   NonGravForces:downloadData:inputSyntax        A selection element is not a day, a month, a range or "all".
%   NonGravForces:downloadData:inputRange         A range ends before it starts.
%   NonGravForces:downloadData:inputSpan          A date outside the product's published span or after
%                                                 'Today'; a DensityMonths element no TOLEOS mission flew in.
%   NonGravForces:downloadData:inputItems         An Items id that is neither a download id nor a dataCatalog id.
%   NonGravForces:downloadData:inputItemsNever    Items selects an id whose setting is "never".
%   NonGravForces:downloadData:inputModelsItems   Items selects a model source that Models leaves out.
%   NonGravForces:downloadData:inputDownloader    Downloader is neither [] nor a scalar function handle.
%   NonGravForces:downloadData:inputFetchModels   Both FetchModels and its old name FetchMsis are given.
%   NonGravForces:dataPool:dataPoolUnset          No pool is named (raised before any transfer).
%   Raised inside one transfer and CAUGHT into its record, never out of the call:
%   NonGravForces:downloadData:dataDownload       A transfer failed twice, or a dependency's download
%                                                 function is not on the path.
%   NonGravForces:downloadData:dataFile           A file to hash, an archive to check or a member to write
%                                                 cannot be opened.
%
% WARNINGS
%   NonGravForces:downloadData:incompleteFetch    At least one record failed or is incomplete; read
%                                                 info.sources and info.items and run again.
%   NonGravForces:downloadData:deprecatedName     FetchMsis was given (use FetchModels).
%
% REFERENCES
%   docs/DATA_POOL.md (sections 4 and 6); THIRD-PARTY-NOTICES.md; referenceSystem.downloadData;
%   HANDOVER Part I (2026-12-01).
%
% EXAMPLE
%   % what would come, nothing fetched: every setting "never"
%   info = NonGravForces.downloadData('FetchModels', "never", 'FetchData', "never", 'FetchKernels', "never", ...
%       'FetchGroops', "never", 'FetchPool', "never", 'Verbose', false);
%   info.catalog(info.catalog.count > 0, ["id" "count" "download_MB"])
%   % one source over a span
%   info = NonGravForces.downloadData('Items', "itsg", 'PoolDays', "2020-01-01..2020-01-31");
%   % the standard preset's density model, then build it
%   NonGravForces.downloadData('Items', "nrlmsise00"); NonGravForces.buildMex('Target', "nrlmsise00");
%
% See also setupNonGravForces, NonGravForces.dataCatalog, NonGravForces.dataPool, NonGravForces.buildMex,
% referenceSystem.downloadData.
%
% KEYWORDS download fetch data pool model sources network
% Created 2026-12-01 by Claude Opus 5.5 (Anthropic), from the download code setupNonGravForces held until 0.22.0 (2026-08-27..2026-11-28, Claude Fable 5, Opus 5 and Opus 5.5); every file written as downloaded (the Level-1B archives kept, nothing unpacked or renamed) 2026-12-01.
arguments
    options.DataPool (1,1) string = ""
    options.Verbose (1,1) logical = true
    % FetchModels and its old name FetchMsis have no default: a field exists only when passed (localAliases)
    options.FetchModels (1,1) string {mustBeMember(options.FetchModels, ["ifMissing","never","force"])}
    options.FetchMsis (1,1) string {mustBeMember(options.FetchMsis, ["ifMissing","never","force"])}
    options.Models (1,:) string {mustBeMember(options.Models, ["nrlmsise00","nrlmsis21","hwm14","dtm2020"])} = ["nrlmsise00","nrlmsis21","hwm14","dtm2020"]
    options.FetchData (1,1) string {mustBeMember(options.FetchData, ["ifMissing","never","force"])} = "ifMissing"
    options.FetchKernels (1,1) string {mustBeMember(options.FetchKernels, ["ifMissing","never","force"])} = "ifMissing"
    options.FetchGroops (1,1) string {mustBeMember(options.FetchGroops, ["ifMissing","never","force"])} = "ifMissing"
    options.FetchPool (1,1) string {mustBeMember(options.FetchPool, ["ifMissing","never","force"])} = "ifMissing"
    options.PoolDays (1,:) string = ["2008-01-01" "2020-01-01" "2020-01-02" "2020-01-03"]
    options.PoolMonths (1,:) string = "2020-01"
    options.SwarmMonths (1,:) string = "2020-01"
    options.DensityMonths (1,:) string = ["2008-01" "2020-01"]
    options.Items (1,:) string = strings(1, 0)
    options.Downloader = []
    options.Today (1,1) datetime = NaT
end
% THE PINS AND URLS LIVE HERE AND IN NonGravForces.dataCatalog's TEXT, which
% tNgfDownloadData/downloadDataReference compares (R1). Moving a pin is an act with a run behind it.
% NRLMSISE-00: bc9a2fe is "gtd7: fix output at 32.5 km". No --depth: the server speaks dumb HTTP.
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
P.HWM14_FILES = struct( ...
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
P.DTM2020_FILES = struct( ...
    'name', {"src/libswamif/dtm2020_F107_Kp-subr_MCM.f90", "data/DTM_2020_F107_Kp.dat", "LICENSE"}, ...
    'url',  {dtm + "src/libswamif/dtm2020_F107_Kp-subr_MCM.f90", dtm + "data/DTM_2020_F107_Kp.dat", dtm + "LICENSE"}, ...
    'sha256', {"1b109af61c85b90177d028e89fa0a6ba1c7208fb6e0f50fb1a793062a1e2f208", "c08f7ca61a3521a736a857850bd6cacd169f9302c356dc8523608b1a1d941588", ...
               "b45cc69494a849efd7232d3e2de85480c8ac6e389c974244a9b882aeab4e5085"});
P.SW_URL = "https://celestrak.org/SpaceData/SW-All.csv";
% IGRF-14, IAGA V-MOD; byte-identical to the SHA-256 data/igrf/README.md records (2026-09-09).
P.IGRF_URL = "https://www.ngdc.noaa.gov/IAGA/vmod/coeffs/igrf14coeffs.txt";
% GRACE-FO Level-1B at GFZ's ISDC (anonymous): one archive per day.
P.L1B_BASE = "https://isdc-data.gfz.de/grace-fo/Level-1B/JPL/INSTRUMENT/RL04";
P.L1B_DAY = "2020-01-01";
P.L1B_MEMBERS = ["GNV1B_2020-01-01_C_04.txt", "SCA1B_2020-01-01_C_04.txt", "MAG1B_2020-01-01_C_04.txt"];
P.L1B_MONTH_PRODUCTS = ["ACT1B" "GNV1B" "SCA1B" "THR1B" "IMU1B"];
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
P.GROOPS_FILES = struct( ...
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
P.HAPI = "https://vires.services/hapi/data";
P.SWARM_SATS = ["A" "B" "C"];
P.TIMEOUT_S = 60;
options = localAliases(options);
[dl, ownerDl] = localResolveDownloader(options.Downloader);
% THE SELECTION IS EXPANDED AND CHECKED BEFORE ANY NETWORK ACTION.
options.Items = localItemIds(options.Items, localRows());
[catalog, plan] = localPlan(options);
modes = localModes(catalog, options);
modeOf = @(id) modes(id);
% THE POOL: refused before any transfer when none is named; never remembered from here.
pool = NonGravForces.dataPool(options.DataPool, 'Required', true);
v = options.Verbose;
say = @(varargin) localSay(v, varargin{:});
fetching = arrayfun(@(k) modes(catalog.id(k)) ~= "never", (1:height(catalog))');
info.dataPool = pool;
info.download_MB = sum(catalog.count(fetching) .* catalog.download_MB(fetching));
say('NonGravForces.downloadData: this selection downloads up to %.0f MB (%.2f GB) of %d source(s) into %s; files already present are not fetched again\n', ...
    info.download_MB, info.download_MB / 1024, nnz(fetching & catalog.count > 0), pool);
% MODEL SOURCES, into <pool>/ModelSources/<id> (dataCatalog's folder; buildMex searches it).
[info.sources, info.models, info.modelsLeftOut] = localFetchModelSources(pool, P, catalog, options, modeOf, dl, say);
% DATA, into the pool's product folders.
items = localFetchData(pool, P, modeOf, dl, say);
items = [items, localOwnerEop(pool, modeOf("eop"), NaT, ownerDl, v, "eop")];
items = [items, localFetchCeres(pool, P, modeOf("ceres"), dl, say)];
items = [items, localFetchKernel(pool, P, modeOf("de440"), ownerDl, v)];
items = [items, localFetchGroops(pool, P, modeOf, dl, say)];
% ONE RECORD PER SOURCE: a file two selections name is fetched and listed once, under the first.
items = [items, localFetchPool(pool, plan, P, modeOf, dl, say)];
items = [items, localFetchPoolMonths(pool, plan, P, modeOf, dl, ownerDl, v, say, items)];
if ~isempty(plan.SwarmMonths)
    items = [items, localFetchTargets(localNoItems(), localUnlisted( ...
        localSwarmTargets(pool, datetime(plan.SwarmMonths, 'InputFormat', 'yyyy-MM'), P), items), modeOf, dl, P.TIMEOUT_S, say)];
end
if ~isempty(plan.DensityMonths)
    items = [items, localFetchTargets(localNoItems(), localUnlisted( ...
        localToleosTargets(pool, datetime(plan.DensityMonths, 'InputFormat', 'yyyy-MM'), P, plan.toleos), items), modeOf, dl, P.TIMEOUT_S, say)];
end
if ~isempty(options.Items)
    for k = 1:numel(items)
        if ~any(items(k).id == options.Items) && startsWith(items(k).action, "missing (")
            items(k).action = "missing (not selected by Items)";
        end
    end
end
info.items = items;
info.catalog = catalog;
info.plan = plan;
if v
    localPrintSummary(info);
end
acts = [[info.sources.action], [info.items.action]];
bad = startsWith(acts, ["failed" "incomplete"]);
if any(bad)
    warning("NonGravForces:downloadData:incompleteFetch", "%d of %d record(s) failed or are incomplete -> read " + ...
        "info.sources and info.items (each names its cause and its url) and run NonGravForces.downloadData again", nnz(bad), numel(acts));
end
end

% ============================================================================ the parts of the main call
function options = localAliases(options)
%LOCALALIASES FetchModels, or its old name FetchMsis with one warning; "ifMissing" when neither is given.
if isfield(options, 'FetchMsis')
    if isfield(options, 'FetchModels')
        NonGravForces.fail("downloadData", "inputFetchModels", ...
            "both 'FetchModels' and its old name 'FetchMsis' are given -> pass 'FetchModels' alone");
    end
    warning("NonGravForces:downloadData:deprecatedName", ...
        "'FetchMsis' is deprecated since 1.1.0 and will be removed in 2.0.0 -> use 'FetchModels'");
    options.FetchModels = options.FetchMsis;
    options = rmfield(options, 'FetchMsis');
elseif ~isfield(options, 'FetchModels')
    options.FetchModels = "ifMissing";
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

function ids = localItemIds(ids, T)
%LOCALITEMIDS Items as download ids: an id of NonGravForces.dataCatalog that is not itself a download id
%   stands for every download id whose product column names it (unique, in the order given). An id that
%   is neither is kept, so localPlan refuses it with inputItems.
out = strings(1, 0);
for id = ids
    if any(T.id == id)
        out(end+1) = id; %#ok<AGROW>
        continue
    end
    serving = T.id(arrayfun(@(p) any(split(p) == id), T.product))';
    if isempty(serving), serving = id; end
    out = [out, serving]; %#ok<AGROW>
end
ids = unique(out, 'stable');
if isempty(ids), ids = strings(1, 0); end
end

function [sources, models, leftOut] = localFetchModelSources(pool, P, catalog, options, modeOf, dl, say)
%LOCALFETCHMODELSOURCES The four model sources into <pool>/ModelSources/<id>, one record each, marked when
%   Models or Items leaves one out.
ms = fullfile(pool, "ModelSources");
msis00 = localFetchMsis(fullfile(ms, "nrlmsise00"), P.MSIS_URL, P.MSIS_COMMIT, modeOf("nrlmsise00"), say);
msis21 = localFetchArchive("nrlmsis21", fullfile(ms, "nrlmsis21"), "nrlmsis2.1.tar.gz", P.MSIS21_URL, P.MSIS21_SHA256, ...
    modeOf("nrlmsis21"), "This software incorporates the MSIS(R) empirical atmospheric model software designed and provided by NRL. " + ...
    "Use is governed by the Open Source Academic Research License Agreement contained in the file nrlmsis2.1_license.txt (research, academic and non-profit use only).", dl, P.TIMEOUT_S, say);
hwm14 = localFetchFiles("hwm14", fullfile(ms, "hwm14"), P.HWM14_FILES, modeOf("hwm14"), dl, P.TIMEOUT_S, say);
dtm2020 = localFetchFiles("dtm2020", fullfile(ms, "dtm2020"), P.DTM2020_FILES, modeOf("dtm2020"), dl, P.TIMEOUT_S, say);
if dtm2020.action == "fetched"
    dtm2020.message = "The DTM software is property of CNES, licensed for academic, non-commercial purposes only; it may not be modified " + ...
        "or redistributed (ModelSources/dtm2020/LICENSE). Mention CNES's DTM in any publication of results based on it.";
    say('NonGravForces.downloadData: %s\n', dtm2020.message);
end
msis00.id = "nrlmsise00"; msis21.id = "nrlmsis21"; hwm14.id = "hwm14"; dtm2020.id = "dtm2020";
sources = [msis00, msis21, hwm14, dtm2020];
modelIds = catalog.id(catalog.group == "Model sources")';
models = unique(options.Models, 'stable');
leftOut = modelIds(~ismember(modelIds, options.Models));
for s = 1:numel(sources)
    if ismember(sources(s).id, leftOut)
        if startsWith(sources(s).action, "missing")
            sources(s).action = "missing (not selected by Models)";
        end
        sources(s).message = strtrim(sources(s).message + " not selected by 'Models': nothing fetched");
    elseif ~isempty(options.Items) && ~ismember(sources(s).id, options.Items) && startsWith(sources(s).action, "missing")
        sources(s).action = "missing (not selected by Items)";
    end
end
end

function localPrintSummary(info)
%LOCALPRINTSUMMARY One line per model source and per data record, then what to do next.
for s = 1:numel(info.sources)
    fprintf('SRC  %-14s %s (%s)\n', info.sources(s).name, info.sources(s).action, info.sources(s).dir);
end
if ~isempty(info.modelsLeftOut)
    fprintf('SRC  left out by Models: %s\n', strjoin(info.modelsLeftOut, ", "));
end
for d = 1:numel(info.items)
    fprintf('DATA %-14s %s\n', info.items(d).name, info.items(d).action);
end
if any([info.sources.action] == "fetched")
    fprintf('NonGravForces.downloadData: model sources arrived -> build them with NonGravForces.buildMex (or setupNonGravForces)\n');
end
end

% ========================================================================================= the plan
function [T, plan] = localPlan(options)
%LOCALPLAN The download ids, the expanded selection and the item count per id.
today = options.Today;
if isnat(today)
    today = datetime('now', 'TimeZone', 'UTC');
end
today.TimeZone = '';
today = dateshift(today, 'start', 'day');
lastComplete = dateshift(today, 'start', 'month') - caldays(1);
% THE SPANS (measured 2026-11-06 on TU Graz's server listing, the HAPI headers of the committed
% excerpts data/samples/swarm and data/samples/toleos). Ongoing products end at lastComplete.
itsgSpans = [datetime(2002, 4, 4), datetime(2017, 6, 29); datetime(2018, 6, 1), lastComplete];
swarmFirst = datetime(2014, 1, 1);
l1bFirst = datetime(2018, 6, 1);
toleos = struct('dataset', {"CH_OPER_DNS_ACC_2_", "GR_OPER_DNS1ACC_2_", "GF_OPER_DNS1ACC_2_"}, ...
    'start', {"2000-07-29T00:00:00", "2002-04-04T00:00:00", "2018-05-29T00:00:00"}, ...
    'stop', {"2010-09-04T23:59:50", "2017-10-31T23:59:50", "2026-04-30T23:59:50"});
tStart = datetime([toleos.start], 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss');
tStop = datetime([toleos.stop], 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss');
T = localRows();
unknown = setdiff(options.Items, T.id);
if ~isempty(unknown)
    NonGravForces.fail("downloadData", "inputItems", ...
        "unknown id(s) %s -> choose from %s", strjoin(unknown, ", "), strjoin(T.id, ", "));
end
if isempty(options.Items), T.selected = true(height(T), 1); else, T.selected = ismember(T.id, options.Items); end
days = localExpand(options.PoolDays, "day", "PoolDays", itsgSpans, NaT, today);
poolMonths = localExpand(options.PoolMonths, "month", "PoolMonths", [l1bFirst, lastComplete], l1bFirst, today);
swarmMonths = localExpand(options.SwarmMonths, "month", "SwarmMonths", [swarmFirst, lastComplete], swarmFirst, today);
% TOLEOS has a GAP (2017-11..2018-04): each element is judged on its own, the gap months skipped.
spans = strjoin(string(tStart, 'yyyy-MM') + ".." + string(tStop, 'yyyy-MM'), ", ");
densityMonths = NaT(1, 0);
for e = strtrim(options.DensityMonths)
    em = localExpand(e, "month", "DensityMonths", [tStart(:), tStop(:)], min(tStart), today);
    flown = arrayfun(@(m) any(localFlying(m, tStart, tStop)), em);
    if ~any(flown)
        NonGravForces.fail("downloadData", "inputSpan", ...
            "no TOLEOS mission flew in %s (spans %s) -> pick a month inside one of them", e, spans);
    end
    if any(em(~flown) > dateshift(max(tStop), 'start', 'month'))
        NonGravForces.fail("downloadData", "inputSpan", ...
            "DensityMonths element ""%s"" reaches past the last TOLEOS month %s (spans %s) -> end it there", ...
            e, string(max(tStop), 'yyyy-MM'), spans);
    end
    densityMonths = [densityMonths, em(flown)]; %#ok<AGROW>
end
densityMonths = unique(densityMonths);
% Counts: the distinct source URLs this selection requests, per id
first = unique(dateshift(days, 'start', 'month'));
n = zeros(height(T), 1);
put = @(id) find(T.id == id);
n(ismember(T.id, ["nrlmsise00" "nrlmsis21" "hwm14" "dtm2020" "eop" "spaceweather" "igrf" "l1b-reference" "de440"])) = 1;
n(put("ceres")) = 3; n(put("groops-syn1deg")) = 2; n(put("groops-grid")) = 2;
if ~isempty(days)
    n(put("dst")) = numel(unique([first, first - calmonths(1)]));
    n(put("f30")) = 2;
    n(put("itsg")) = 6 * numel(days);          % two satellites x three products per day
end
swarmAll = unique([first(first >= swarmFirst), poolMonths(poolMonths >= swarmFirst), swarmMonths]);
n(put("swarm")) = 3 * numel(swarmAll);
tolMonths = unique([first, densityMonths]);
n(put("toleos")) = sum(arrayfun(@(m) nnz(localFlying(m, tStart, tStop)), tolMonths));
if ~isempty(poolMonths)
    n(put("pool-l1b")) = sum(arrayfun(@(m) day(dateshift(m, 'end', 'month')), poolMonths));
    n(put("pool-spaceweather")) = 1;
    n(put("pool-eop")) = 1;
end
T.count = n;
plan = struct('PoolDays', string(days, 'yyyy-MM-dd'), 'PoolMonths', string(poolMonths, 'yyyy-MM'), ...
    'SwarmMonths', string(swarmMonths, 'yyyy-MM'), 'DensityMonths', string(densityMonths, 'yyyy-MM'), ...
    'Items', T.id(T.selected)', 'toleos', toleos, 'swarmFirst', swarmFirst, 'today', today);
end

function T = localRows()
%LOCALROWS One row per download id. product is the NonGravForces.dataCatalog id the files belong to
%   (tNgfDownloadData compares the folders); download_MB per item, measured 2026-11-06 unless "estimate".
r = { ...
% id                   product                                        group                         setting         parameter                            download_MB
"nrlmsise00",          "nrlmsise00",                                  "Model sources",              "FetchModels",  "",                                  0.3;
"nrlmsis21",           "nrlmsis21",                                   "Model sources",              "FetchModels",  "",                                  0.3;
"hwm14",               "hwm14",                                       "Model sources",              "FetchModels",  "",                                  0.3;
"dtm2020",             "dtm2020",                                     "Model sources",              "FetchModels",  "",                                  1;      % estimate
"eop",                 "eop",                                         "Reference data",             "FetchData",    "",                                  3.8;
"spaceweather",        "spaceweather",                                "Reference data",             "FetchData",    "",                                  2.9;
"igrf",                "igrf",                                        "Reference data",             "FetchData",    "",                                  0.04;
"l1b-reference",       "l1b",                                         "Reference data",             "FetchData",    "",                                  147;
"ceres",               "ceres",                                       "Reference data",             "FetchData",    "",                                  21.7;
"de440",               "de440",                                       "Ephemeris",                  "FetchKernels", "",                                  32.7;
"groops-syn1deg",      "groops-syn1deg",                              "Earth-radiation grids",      "FetchGroops",  "",                                  1250.9;
"groops-grid",         "groops-grid",                                 "Earth-radiation grids",      "FetchGroops",  "",                                  1.1;
"dst",                 "dst",                                         "Reference-day observations", "FetchPool",    "PoolDays",                          0.03;   % estimate
"f30",                 "f30",                                         "Reference-day observations", "FetchPool",    "PoolDays",                          1;      % estimate
"itsg",                "itsg",                                        "Reference-day observations", "FetchPool",    "PoolDays",                          0.48;
"swarm",               "swarm",                                       "Densities",                  "FetchPool",    "PoolDays, PoolMonths, SwarmMonths", 13.3;
"toleos",              "toleos-champ toleos-grace toleos-gracefo",    "Densities",                  "FetchPool",    "PoolDays, DensityMonths",           39.9;
"pool-l1b",            "l1b",                                         "Whole months",               "FetchPool",    "PoolMonths",                        150;
"pool-spaceweather",   "spaceweather",                                "Whole months",               "FetchPool",    "PoolMonths",                        2.9;
"pool-eop",            "eop",                                         "Whole months",               "FetchPool",    "PoolMonths",                        3.8};
T = cell2table(r, 'VariableNames', ["id" "product" "group" "setting" "parameter" "download_MB"]);
for c = ["id" "product" "group" "setting" "parameter"]
    T.(c) = string(T.(c));
end
end

function d = localExpand(list, kind, name, spans, lower, today)
%LOCALEXPAND Days or months from singles, "a..b" ranges and "all"; sorted and unique (datetime row).
d = NaT(1, 0);
if kind == "day"
    pat = digitsPattern(4) + "-" + digitsPattern(2) + "-" + digitsPattern(2);
    fmt = 'yyyy-MM-dd';
else
    pat = digitsPattern(4) + "-" + digitsPattern(2);
    fmt = 'yyyy-MM';
end
for e = strtrim(list)
    if e == "all"
        for s = 1:size(spans, 1)
            a = spans(s, 1); b = spans(s, 2);
            if kind == "month", a = dateshift(a, 'start', 'month'); b = dateshift(b, 'start', 'month'); end
            d = [d, localStep(a, b, kind)]; %#ok<AGROW>
        end
        continue
    end
    [a, b] = localParseElement(e, pat, fmt, name, today);
    first = lower;
    if kind == "month" && ~isnat(first), first = dateshift(first, 'start', 'month'); end
    if (~isnat(first) && a < first) || b > today
        if isnat(first), from = "any date"; else, from = string(first, fmt); end
        NonGravForces.fail("downloadData", "inputSpan", ...
            "%s element ""%s"" reaches outside %s..%s -> stay inside the published span", name, e, from, string(today, fmt));
    end
    d = [d, localStep(a, b, kind)]; %#ok<AGROW>
end
d = unique(d);
end

function [a, b] = localParseElement(e, pat, fmt, name, today)
%LOCALPARSEELEMENT The first and last date of one element "x" or "x..y" (x, y in fmt); refuses what is none.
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
end

function d = localStep(a, b, kind)
if kind == "day", d = a:caldays(1):b; else, d = a:calmonths(1):b; end
end

function tf = localFlying(m, tStart, tStop)
%LOCALFLYING Which TOLEOS datasets cover part of month m; localToleosTargets clips the same way.
t0 = max(m, tStart);
t1 = min(m + calmonths(1), tStop);
tf = t1 > t0;
end

function modes = localModes(catalog, options)
%LOCALMODES The mode of every download id: its Fetch setting, or "never" when Items or Models leaves it out.
%   A selected id whose setting is "never" is REFUSED (R4): both cannot be meant.
modes = dictionary(string.empty, string.empty);
for k = 1:height(catalog)
    setting = options.(catalog.setting(k));
    leftOut = catalog.group(k) == "Model sources" && ~ismember(catalog.id(k), options.Models);
    if leftOut && ~isempty(options.Items) && catalog.selected(k)
        NonGravForces.fail("downloadData", "inputModelsItems", ...
            "'Items' selects %s but 'Models' leaves it out -> add it to 'Models', or remove it from 'Items'", catalog.id(k));
    end
    if leftOut || (~isempty(options.Items) && ~catalog.selected(k))
        setting = "never";
    elseif ~isempty(options.Items) && setting == "never"
        NonGravForces.fail("downloadData", "inputItemsNever", ...
            "'Items' selects %s but %s is ""never"" -> pass '%s', ""ifMissing"" (or ""force"")", ...
            catalog.id(k), catalog.setting(k), catalog.setting(k));
    end
    modes(catalog.id(k)) = setting;
end
end

% ==================================================================================== the transfers
function items = localFetchData(pool, P, modeOf, dl, say)
%LOCALFETCHDATA SW-All, IGRF-14 and the Level-1B reference day, each checked by its content.
items = localNoItems();
targets = {"spaceweather", fullfile(pool, "SpaceWeather"), "SW-All.csv", P.SW_URL, '^DATE,BSRN,ND,KP1'; ...
           "igrf", fullfile(pool, "IGRF"), "igrf14coeffs.txt", P.IGRF_URL, 'IGRF'};
for t = 1:size(targets, 1)
    tg = struct('name', targets{t, 1}, 'url', targets{t, 4}, 'dst', string(fullfile(targets{t, 2}, targets{t, 3})), ...
        'check', string(targets{t, 5}), 'id', targets{t, 1});
    items = localFetchTargets(items, tg, modeOf, dl, P.TIMEOUT_S, say);
end
% GRACE-FO Level-1B, one day archive (~147 MB), kept as served in the pool's year folder.
url = localL1bUrl(P, P.L1B_DAY);
items(end+1) = localFetchL1bDay(localL1bArchive(pool, P.L1B_DAY), P.L1B_MEMBERS, url, "l1b", "l1b-reference", ...
    modeOf("l1b-reference"), dl, P.TIMEOUT_S, say);
end

function url = localL1bUrl(P, ymd)
url = P.L1B_BASE + "/" + extractBefore(string(ymd), 5) + "/gracefo_1B_" + ymd + "_RL04.ascii.noLRI.tgz";
end

function rec = localFetchL1bDay(dst, members, url, name, id, mode, dl, timeout, say)
%LOCALFETCHL1BDAY One Level-1B day archive, kept AS SERVED at dst (DATA_POOL.md section 2): present when the
%   archive is; a download is kept only if the members this toolbox reads are in it and each starts with
%   an L1B 'header:' (checked on a temporary copy, which is then deleted).
rec = struct('name', name, 'action', "present", 'file', string(dst), 'source', url, 'id', id);
if isfile(dst) && mode ~= "force"
    return
end
if mode == "never"
    rec.action = "missing (" + localSettingOf(id) + " never)"; rec.file = "";
    return
end
tmp = [tempname '.tgz']; look = tempname;
cleanup = onCleanup(@() localQuietDelete(tmp));
say('NonGravForces.downloadData: fetching GRACE-FO Level-1B %s (about 150 MB) from %s\n', name, url);
try
    dl(url, tmp, timeout);
    mkdir(look);
    tarFile = gunzip(tmp, look);
    localTarMembers(tarFile{1}, members, look);
    got = members(isfile(fullfile(look, members)));
    got = got(arrayfun(@(m) localHeadMatches(fullfile(look, m), '^header:'), got));
    if numel(got) == numel(members)
        folder = fileparts(dst);
        if ~isfolder(folder), mkdir(folder); end
        movefile(tmp, dst, 'f');
        rec.action = "fetched";
    else
        rec.action = "incomplete: the archive did not hold readable " + strjoin(setdiff(members, got), ", ") + ...
            " -> the reply was discarded; fetch it by hand from " + url;
        rec.file = "";
    end
catch err
    rec.action = "failed: " + string(err.message) + " -> fetch it by hand from " + url;
    rec.file = "";
end
if isfolder(look), rmdir(look, 's'); end
clear cleanup
if rec.action ~= "fetched", say('NonGravForces.downloadData: %s %s\n', name, rec.action); end
end

function s = localSettingOf(id)
%LOCALSETTINGOF The option that governs an id, for the words of a "missing (... never)" record.
T = localRows();
s = T.setting(T.id == id);
end

function items = localOwnerEop(pool, mode, lastDay, ownerDl, verbose, id)
%LOCALOWNEREOP finals2000A.all through its owner, referenceSystem.downloadData, into <pool>/EOP.
%   ifMissing asks the owner only when the file is absent, or (lastDay given, PoolMonths) when it ends
%   before lastDay -- then with Overwrite, since the owner keeps a file younger than its MaxAge.
dst = string(fullfile(pool, "EOP", "finals2000A.all"));
rec = struct('name', id, 'action', "present", 'file', dst, 'source', "referenceSystem.downloadData(""EOP"", Series=""finals2000A"")", 'id', id);
present = isfile(dst);
stale = present && ~isnat(lastDay) && ~(localLastDate(dst, "eop") >= lastDay);
items = rec;
if mode == "never" || (present && ~stale && mode ~= "force")
    if ~present, items.action = "missing (" + localSettingOf(id) + " never)"; items.file = ""; end
    return
end
items = localOwner(rec, "EOP", {'Series', "finals2000A"}, pool, mode == "force" || stale, ownerDl, verbose, "finals2000A.all");
end

function items = localFetchKernel(pool, P, mode, ownerDl, verbose)
%LOCALFETCHKERNEL de440s.bsp through referenceSystem.downloadData, then checked against this toolbox's pin.
%   CONTENT, NOT EXISTENCE: a present file is hashed on every call (2026-09-16: a pin checked only on
%   download protected the first run and nothing after it). A file failing the pin is reported and
%   NOT used; it is referenceSystem's product, so it is left for the person to delete or Overwrite.
dst = string(fullfile(pool, "SPICE", P.DE440_FILE));
rec = struct('name', "de440", 'action', "present", 'file', dst, 'source', "referenceSystem.downloadData(""SPICE"", de440s.bsp)", 'id', "de440");
present = isfile(dst);
if mode == "never" || (present && mode ~= "force")
    if ~present
        rec.action = "missing (FetchKernels never)"; rec.file = "";
    else
        rec = localPin(rec, P.DE440_SHA256);
    end
    items = rec;
    return
end
items = localOwner(rec, "SPICE", {}, pool, mode == "force", ownerDl, verbose, P.DE440_FILE);
if items.action == "fetched" || items.action == "present"
    items = localPin(items, P.DE440_SHA256);
end
end

function rec = localPin(rec, sha256)
%LOCALPIN The file's SHA-256 is the pin, or the record says it failed and names both digests.
try
    got = localSha256(rec.file);
catch err
    rec.action = "failed: " + string(err.message); rec.file = "";
    return
end
if got ~= sha256
    rec.action = "failed: the file on disk has SHA-256 " + got + ", not the pinned " + sha256 + ...
        " -> it is not the kernel this toolbox was tested with; delete it, or rerun with 'FetchKernels', ""force""";
    rec.file = "";
end
end

function rec = localOwner(rec, product, args, pool, overwrite, ownerDl, verbose, file)
%LOCALOWNER One file of referenceSystem's product through referenceSystem.downloadData; its status mapped.
if strlength(string(which("referenceSystem.downloadData"))) == 0
    rec.action = "failed: referenceSystem.downloadData is not on the path -> run setupReferenceSystem; its products " + ...
        "(EOP, SPICE) are fetched by their owner, never by a second download here";
    rec.file = "";
    return
end
C = referenceSystem.dataCatalogue();
C = C(C.Product == product & C.File == file, :);
try
    st = warning('off', 'referenceSystem:downloadData:incompleteFetch');   % reported once, by this function
    back = onCleanup(@() warning(st));
    m = referenceSystem.downloadData(product, args{:}, 'Catalogue', C, 'DataPool', pool, 'Overwrite', overwrite, ...
        'Verbose', verbose, 'Downloader', ownerDl);
    clear back
catch err
    rec.action = "failed: " + string(err.identifier) + ": " + string(err.message); rec.file = "";
    return
end
row = m(m.File == file, :);
if isempty(row)
    rec.action = "failed: referenceSystem.downloadData returned no row for " + file; rec.file = "";
    return
end
rec.source = row.Url(1);
rec.file = row.Path(1);
status = row.State(1);           % referenceSystem 8.0 renamed the manifest column Status to State
if startsWith(status, "FAILED")
    rec.action = "failed: " + strtrim(extractAfter(status, "FAILED |")) + " -> fetch it by hand from " + row.Url(1);
    rec.file = "";
else
    rec.action = status;          % "present" or "fetched"
end
end

function items = localFetchGroops(pool, P, modeOf, dl, say)
%LOCALFETCHGROOPS The GROOPS Earth-radiation grids into <pool>/EarthRadiationPressure, judged by their magic.
items = localNoItems();
for k = 1:numel(P.GROOPS_FILES)
    f = P.GROOPS_FILES(k);
    dst = string(fullfile(pool, "EarthRadiationPressure", f.name));
    url = P.GROOPS_BASE + "/" + f.folder + "/" + f.name;
    rec = struct('name', "groops " + extractBefore(f.name + ".", "."), 'action', "present", 'file', dst, 'source', url, 'id', f.id);
    mode = modeOf(f.id);
    present = isfile(dst);
    if present && mode ~= "force"
        if ~localGroopsMagic(dst)
            rec.action = "failed: the file is not a GROOPS binary -> delete it and refetch"; rec.file = "";
        end
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    if mode == "never"
        rec.action = "missing (FetchGroops never)"; rec.file = "";
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    rec = localTransfer(rec, url, dst, '.dat', @(tmp) localGroopsMagic(tmp), ...
        "the reply is not a GROOPS binary", dl, P.TIMEOUT_S, say);
    items(end+1) = rec; %#ok<AGROW>
end
end

function items = localFetchCeres(pool, P, mode, dl, say)
%LOCALFETCHCERES The CERES EBAF files, each kept only if its SHA-256 is ESGF's, into <pool>/CERES/EBAF.
items = localNoItems();
for k = 1:numel(P.CERES_FILES)
    variable = extractBefore(P.CERES_FILES(k), "_");
    url = P.CERES_BASE + "/" + variable + "/gn/v20260220/" + P.CERES_FILES(k);
    dst = string(fullfile(pool, "CERES", "EBAF", P.CERES_FILES(k)));
    rec = struct('name', "ceres " + variable, 'action', "present", 'file', dst, 'source', url, 'id', "ceres");
    present = isfile(dst);
    if mode == "never" || (present && mode ~= "force")
        if ~present, rec.action = "missing (FetchData never)"; rec.file = ""; end
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    sha = P.CERES_SHA256(k);
    rec = localTransfer(rec, url, dst, '.nc', @(tmp) localSha256(tmp) == sha, ...
        "its SHA-256 is not ESGF's " + sha, dl, P.TIMEOUT_S, say);
    items(end+1) = rec; %#ok<AGROW>
end
end

function items = localFetchPool(pool, plan, P, modeOf, dl, say)
%LOCALFETCHPOOL Observations of the reference days: Dst, F30, TU Graz's products, Swarm and TOLEOS months.
items = localNoItems();
if isempty(plan.PoolDays), return, end            % no reference days: nothing at all, F30 included
d = datetime(plan.PoolDays, 'InputFormat', 'yyyy-MM-dd');
targets = struct('name', {}, 'url', {}, 'dst', {}, 'check', {}, 'id', {});
% Dst: each day's month and the month before it, so a three-day history never stops at a month boundary
first = dateshift(d, 'start', 'month');
for m = unique([first, first - calmonths(1)])
    ym = string(m, 'yyyyMM');
    yymm = extractAfter(ym, 2);
    targets(end+1) = struct('name', "dst " + ym, 'url', P.DST_BASE + "/" + ym + "/dst" + yymm + ".for.request", ...
        'dst', string(fullfile(pool, "SpaceWeather", "Dst", "dst" + yymm + ".for.request")), 'check', "^DST" + yymm, 'id', "dst"); %#ok<AGROW>
end
for f = P.F30_FILES
    targets(end+1) = struct('name', "f30 " + extractBefore(f, "_observation"), 'url', P.F30_BASE + "/" + f, ...
        'dst', string(fullfile(pool, "SpaceWeather", "F30", f)), 'check', "^# File created by CLS", 'id', "f30"); %#ok<AGROW>
end
% TU Graz names GRACE-A/B "GRACE-1/-2" and GRACE-C/D "GRACEFO-1/-2"
for k = 1:numel(d)
    yyyy = string(year(d(k)));
    ymd = string(d(k), 'yyyy-MM-dd');
    if year(d(k)) < 2018, sats = ["GRACE-1" "GRACE-2"]; else, sats = ["GRACEFO-1" "GRACEFO-2"]; end
    for s = sats
        for p = P.ITSG_PRODUCTS
            file = s + "_" + p + "_" + ymd + ".txt.gz";
            targets(end+1) = struct('name', "itsg " + s + " " + p + " " + ymd, ...
                'url', P.ITSG_BASE + "/" + s + "/" + p + "/" + yyyy + "/" + file, ...
                'dst', string(fullfile(pool, "ITSG", "operational", s, p, yyyy, file)), 'check', "^groops instrument", 'id', "itsg"); %#ok<AGROW>
        end
    end
end
targets = [targets, localSwarmTargets(pool, unique(first(first >= plan.swarmFirst)), P)];
targets = [targets, localToleosTargets(pool, unique(first), P, plan.toleos)];
items = localFetchTargets(items, targets, modeOf, dl, P.TIMEOUT_S, say);
end

function items = localFetchPoolMonths(pool, plan, P, modeOf, dl, ownerDl, verbose, say, listed)
%LOCALFETCHPOOLMONTHS Whole months: SW-All and finals2000A judged by COVERAGE (refetched when they end
%   before the last month's last day), the Swarm months, and GRACE-C/D Level-1B of every day.
items = localNoItems();
if isempty(plan.PoolMonths), return, end
m = unique(datetime(plan.PoolMonths, 'InputFormat', 'yyyy-MM'));
lastDay = dateshift(max(m), 'end', 'month');
sw = struct('name', "pool spaceweather", 'url', P.SW_URL, 'dst', string(fullfile(pool, "SpaceWeather", "SW-All.csv")), ...
    'check', "^DATE,BSRN,ND,KP1", 'id', "pool-spaceweather");
mode = modeOf(sw.id);
if mode == "ifMissing" && isfile(sw.dst) && ~(localLastDate(sw.dst, "sw") >= lastDay)
    mode = "force";
end
items = localFetchTargets(items, sw, mode, dl, P.TIMEOUT_S, say);
items = [items, localOwnerEop(pool, modeOf("pool-eop"), lastDay, ownerDl, verbose, "pool-eop")];
items = [items, localFetchTargets(localNoItems(), localUnlisted(localSwarmTargets(pool, m(m >= plan.swarmFirst), P), [listed, items]), ...
    modeOf, dl, P.TIMEOUT_S, say)];
mode = modeOf("pool-l1b");
for mm = m
    for day = mm:caldays(1):dateshift(mm, 'end', 'month')
        ymd = string(day, 'yyyy-MM-dd');
        members = reshape(P.L1B_MONTH_PRODUCTS' + "_" + ymd + "_" + ["C" "D"] + "_04.txt", 1, []);
        items(end+1) = localFetchL1bDay(localL1bArchive(pool, ymd), members, localL1bUrl(P, ymd), ...
            "pool l1b " + ymd, "pool-l1b", mode, dl, P.TIMEOUT_S, say); %#ok<AGROW>
    end
end
end

function t = localToleosTargets(pool, months, P, toleos)
%LOCALTOLEOSTARGETS One HAPI CSV per TOLEOS dataset and month, clipped to the dataset's span (VirES
%   answers 400 to a request reaching outside startDate..stopDate).
t = struct('name', {}, 'url', {}, 'dst', {}, 'check', {}, 'id', {});
for m = months
    ym = string(m, 'yyyy-MM');
    for k = 1:numel(toleos)
        t0 = max(m, datetime(toleos(k).start, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss'));
        t1 = min(m + calmonths(1), datetime(toleos(k).stop, 'InputFormat', 'yyyy-MM-dd''T''HH:mm:ss'));
        if t1 <= t0, continue, end
        span = "&start=" + string(t0, 'yyyy-MM-dd''T''HH:mm:ss') + "Z&stop=" + string(t1, 'yyyy-MM-dd''T''HH:mm:ss') + "Z";
        ds = toleos(k).dataset;
        t(end+1) = struct('name', "toleos " + ds + " " + ym, ...
            'url', P.HAPI + "?dataset=" + ds + span + "&format=csv&include=header", ...
            'dst', string(fullfile(pool, "TOLEOS", ds, string(year(m)), ds + ym + ".csv")), 'check', "^#\s*\{", 'id', "toleos"); %#ok<AGROW>
    end
end
end

function t = localSwarmTargets(pool, months, P)
%LOCALSWARMTARGETS One HAPI CSV per Swarm satellite and month (datetime first days of the months).
t = struct('name', {}, 'url', {}, 'dst', {}, 'check', {}, 'id', {});
for m = months
    ym = string(m, 'yyyy-MM');
    span = "&start=" + string(m, 'yyyy-MM-dd') + "T00:00:00Z&stop=" + string(m + calmonths(1), 'yyyy-MM-dd') + "T00:00:00Z";
    for s = P.SWARM_SATS
        ds = "SW_OPER_DNS" + s + "POD_2_";
        t(end+1) = struct('name', "swarm " + s + " " + ym, ...
            'url', P.HAPI + "?dataset=" + ds + span + "&format=csv&include=header", ...
            'dst', string(fullfile(pool, "Swarm", "DNSxPOD", string(year(m)), ds + ym + ".csv")), 'check', "^#\s*\{", 'id', "swarm"); %#ok<AGROW>
    end
end
end

function items = localFetchTargets(items, targets, modeOf, dl, timeout, say)
%LOCALFETCHTARGETS Fetch each target unless present; keep a reply only when its head matches.
%   modeOf maps a target's id to its mode; a plain mode string is accepted for a whole list.
for t = targets
    if isa(modeOf, 'function_handle'), mode = modeOf(t.id); else, mode = modeOf; end
    rec = struct('name', t.name, 'action', "present", 'file', t.dst, 'source', t.url, 'id', t.id);
    if isfile(t.dst) && mode ~= "force"
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    if mode == "never"
        rec.action = "missing (" + localSettingOf(t.id) + " never)"; rec.file = "";
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    gz = endsWith(t.dst, ".gz");
    if gz, ext = '.txt.gz'; else, ext = '.txt'; end      % gunzip wants the extension
    check = t.check;
    rec = localTransfer(rec, t.url, t.dst, ext, @(tmp) localPoolContent(tmp, check, gz), ...
        "the reply is not the expected product (its first lines do not match)", dl, timeout, say);
    items(end+1) = rec; %#ok<AGROW>
end
end

function rec = localTransfer(rec, url, dst, ext, accept, why, dl, timeout, say)
%LOCALTRANSFER One file: into a temporary name, judged by accept(tmp), moved to dst only when accepted.
tmp = [tempname ext];
cleanup = onCleanup(@() localQuietDelete(tmp));
say('NonGravForces.downloadData: fetching %s from %s\n', rec.name, url);
try
    dl(url, tmp, timeout);
    if accept(tmp)
        folder = fileparts(dst);
        if ~isfolder(folder), mkdir(folder); end
        movefile(tmp, dst, 'f');
        rec.action = "fetched";
    else
        rec.action = "failed: " + why + " -> the reply was discarded; fetch it by hand from " + url;
        rec.file = "";
    end
catch err
    rec.action = "failed: " + string(err.message) + " -> fetch it by hand from " + url;
    rec.file = "";
end
clear cleanup
if rec.action ~= "fetched", say('NonGravForces.downloadData: %s %s\n', rec.name, rec.action); end
end

function rec = localFetchArchive(name, dst, file, url, sha256, mode, notice, dl, timeout, say)
%LOCALFETCHARCHIVE A pinned tarball of model source, kept AS DOWNLOADED in dst after its digest matched
%   (NonGravForces.buildMex extracts it into the pool's cache).
rec = struct('name', name, 'action', "present", 'dir', string(dst), 'source', url, 'message', "");
target = fullfile(dst, file);
here = isfile(target);
if mode == "never" || (here && mode ~= "force")
    if ~here, rec.action = "missing (FetchModels never)"; end
    return
end
say('NonGravForces.downloadData: fetching %s from %s\n', name, url);
tmp = [tempname '.tar.gz'];
cleanup = onCleanup(@() localQuietDelete(tmp));
try
    dl(url, tmp, timeout);
    got = localSha256(tmp);
catch err
    rec.action = "failed: " + string(err.message) + " -> fetch " + url + " by hand into " + dst;
    say('NonGravForces.downloadData: %s\n', rec.action);
    return
end
if got ~= sha256
    rec.action = "failed: the archive's SHA-256 is " + got + ", the pin is " + sha256 + ...
        " -> the release changed or the reply is not the archive; it was discarded";
    say('NonGravForces.downloadData: %s\n', rec.action);
    return
end
if ~isfolder(dst), mkdir(dst); end
movefile(tmp, target, 'f');
clear cleanup
say('NonGravForces.downloadData: %s\n', notice);
rec.action = "fetched";
rec.message = notice;
end

function rec = localFetchFiles(name, dst, files, mode, dl, timeout, say)
%LOCALFETCHFILES Model source files fetched one by one into dst at their path below the base URL, each kept
%   only if its SHA-256 is the pin.
rec = struct('name', name, 'action', "present", 'dir', string(dst), 'source', strjoin([files.url], " "), 'message', "");
here = all(arrayfun(@(f) isfile(fullfile(dst, f.name)), files));
if mode == "never" || (here && mode ~= "force")
    if ~here, rec.action = "missing (FetchModels never)"; end
    return
end
say('NonGravForces.downloadData: fetching %s (%d files)\n', name, numel(files));
for f = files
    tmp = [tempname '.part'];
    cleanup = onCleanup(@() localQuietDelete(tmp));
    try
        dl(f.url, tmp, timeout);
        got = localSha256(tmp);
    catch err
        rec.action = "failed: " + f.name + ": " + string(err.message) + " -> fetch " + f.url + " by hand into " + dst;
        say('NonGravForces.downloadData: %s\n', rec.action);
        return
    end
    if got ~= f.sha256
        rec.action = "failed: " + f.name + ": SHA-256 " + got + " is not the pin " + f.sha256 + " -> the reply was discarded";
        say('NonGravForces.downloadData: %s\n', rec.action);
        return
    end
    target = fullfile(dst, f.name);          % the server's sub-folder kept (Check/, src/libswamif/, data/)
    if ~isfolder(fileparts(target)), mkdir(fileparts(target)); end
    movefile(tmp, target, 'f');
    clear cleanup
end
rec.action = "fetched";
end

function m = localFetchMsis(dst, url, commit, mode, say)
%LOCALFETCHMSIS The NRLMSISE-00 C source by git clone at the pinned commit (the server is a git
%   repository, not a release file, so no Downloader serves it).
m = struct('name', "nrlmsise00", 'action', "present", 'dir', string(dst), 'source', url + " @ " + commit, 'message', "");
here = isfile(fullfile(dst, 'nrlmsise-00.c'));
if mode == "never" || (here && mode ~= "force")
    if ~here, m.action = "missing (FetchModels never)"; end
    return
end
if isfolder(dst), rmdir(dst, 's'); end
say('NonGravForces.downloadData: fetching NRLMSISE-00 from %s (commit %s)\n', url, extractBefore(commit, 8));
parent = fileparts(dst);
if ~isfolder(parent), mkdir(parent); end
[st, out] = system(sprintf('git clone --quiet "%s" "%s"', url, dst));
if st == 0
    [st, out] = system(sprintf('git -C "%s" checkout --quiet %s', dst, commit));
end
if st ~= 0
    if isfolder(dst), rmdir(dst, 's'); end        % never leave a half-clone for buildMex to digest
    m.action = "failed: git: " + string(strtrim(out)) + " -> clone it by hand: git clone " + url + " " + dst + ...
        " && git -C " + dst + " checkout " + commit;
    say('NonGravForces.downloadData: %s\n', m.action);
    return
end
m.action = "fetched";
end

% ======================================================================================= the helpers
function t = localUnlisted(t, items)
%LOCALUNLISTED Drop the targets whose (id, source) a record already lists: one record per source.
if isempty(t) || isempty(items), return, end
have = [items.id] + " " + [items.source];
t = t(~ismember([t.id] + " " + [t.url], have));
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

function items = localNoItems()
%LOCALNOITEMS The empty record list: every record carries the download id it belongs to.
items = struct('name', {}, 'action', {}, 'file', {}, 'source', {}, 'id', {});
end

function file = localL1bArchive(pool, ymd)
%LOCALL1BARCHIVE <pool>/GRACEFO/L1B/RL04/<yyyy>/gracefo_1B_<ymd>_RL04.ascii.noLRI.tgz: the one spelling of a day archive.
ymd = string(ymd);
file = string(fullfile(pool, "GRACEFO", "L1B", "RL04", extractBefore(ymd, 5), "gracefo_1B_" + ymd + "_RL04.ascii.noLRI.tgz"));
end

function localSay(verbose, varargin)
%LOCALSAY One line of progress when Verbose.
if verbose, fprintf(varargin{:}); end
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

function localTarMembers(tarFile, names, outDir)
%LOCALTARMEMBERS Write the members of a POSIX (ustar or GNU) tar whose base names are in names.
%   512-byte headers, each followed by its data padded to 512 bytes; an all-zero header ends it. GNU
%   long names arrive as a preceding 'L' entry. Only regular files ('0' or NUL) are written.
fid = fopen(tarFile, 'r');
if fid < 0
    NonGravForces.fail("downloadData", "dataFile", "cannot open the archive %s -> fetch it again", tarFile);
end
closer = onCleanup(@() fclose(fid));
longName = "";
while true
    h = fread(fid, 512, '*uint8')';
    if numel(h) < 512 || all(h == 0), break; end
    name = string(deblank(char(h(1:100))));
    prefix = string(deblank(char(h(346:500))));
    if strlength(prefix) > 0, name = prefix + "/" + name; end
    digits = char(h(125:136));
    digits = digits(digits >= '0' & digits <= '7');
    sz = 0;
    if ~isempty(digits), sz = base2dec(digits, 8); end
    type = char(h(157));
    blocks = ceil(sz / 512) * 512;
    if type == 'L'
        data = fread(fid, blocks, '*uint8')';
        longName = string(deblank(char(data(1:sz))));
        continue
    end
    if strlength(longName) > 0, name = longName; longName = ""; end
    [~, base, ext] = fileparts(name);
    if (type == '0' || type == char(0)) && any(base + ext == names)
        data = fread(fid, sz, '*uint8');
        [out, why] = fopen(fullfile(outDir, base + ext), 'w');
        if out < 0
            NonGravForces.fail("downloadData", "dataFile", "cannot write the member %s into %s (%s) -> make tempdir writable", base + ext, outDir, why);
        end
        fwrite(out, data, 'uint8');
        fclose(out);
        fseek(fid, blocks - sz, 'cof');
    else
        fseek(fid, blocks, 'cof');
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

% ================================================================================= the default transfer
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
