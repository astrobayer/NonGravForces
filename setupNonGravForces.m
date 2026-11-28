function info = setupNonGravForces(options)
%SETUPNONGRAVFORCES Install NonGravForces: path (saved), MEX build, model sources, test and bulk data into the data pool.
%
%   setupNonGravForces
%   setupNonGravForces('DataPool', "E:\DATAPOOL")          % names the pool once, for every toolbox
%   info = setupNonGravForces('Verbose', false, 'FetchData', "never", 'Build', "never", 'Save', false)
%
%   THE WHOLE INSTALLATION, EVERYTHING ON BY DEFAULT (docs/DATA_POOL.md section 5, the convention
%   approved 2026-11-28 when the toolbox installer was deprecated). With no arguments it:
%     1. adds the toolbox root, tests/, tools/, demos/ and tutorials/ to the MATLAB path and SAVES
%        the path ('Save', default true; a failed savepath warns setupNonGravForces:savepathFailed
%        and the session's path stays as it is);
%     2. registers the documentation and BUILDS the MEX gateways (NonGravForces.buildMex; 'Build'
%        "auto" builds every target that is missing or stale and whose sources are on disk);
%     3. fetches every model source it compiles (NRLMSISE-00, NRLMSIS 2.1, HWM14, DTM2020; 'Models');
%     4. downloads the test and reference data and 5. the bulk data, every product it owns at the
%        extent NonGravForces.fetchCatalog declares as its default (the reference days 2008-01-01
%        and 2020-01-01..03 and the months they fall in), into the DATA POOL;
%     6. prints what it did and what it skipped.
%   Before the first download it PRINTS THE SIZE the selection can download (the catalogue's
%   count x download_MB of every id whose setting is not "never"; files already in the pool are
%   not fetched again, so this is an upper bound). Without a pool it WARNS
%   setupNonGravForces:noDataPool and skips every data step; nothing is written into the toolbox.
%   It never adds a dependency to the path itself: each dependency ships its own setup.
%
%   THE POOL: 'DataPool', else the DATAPOOL environment variable, else the MATLAB preference
%   astrobayer/dataPool, else (for one release, with a warning) READING_DATA_POOL
%   (NonGravForces.dataPool owns the order). A 'DataPool' given here is WRITTEN into that
%   preference (unless 'Save' is false), so every astrobayer toolbox finds it in later sessions.
%
%   ONE OWNER PER PRODUCT (DATA_POOL.md section 4). This function fetches only the products
%   NonGravForces owns, and a product of a dependency through that dependency's own function:
%   finals2000A through referenceSystem.downloadEop (into <pool>/EOP) and de440s.bsp through
%   referenceSystem.downloadKernels (into <pool>/SPICE). GRACE-FO Level-1B belongs to
%   gracefoReading, which has no fetch function yet (gracefoReading.fetchL1b is planned): until it
%   has, the Level-1B days are fetched here, from GFZ's ISDC, into the product's own folder
%   <pool>/GRACEFO/L1B/RL04/<yyyy>/<yyyy-mm-dd>. docs/DATA_POOL.md section 6 lists every product
%   with its folder, fetcher, host, size and licence; the catalogue is the authority for them.
%
%   IT IS THE ONE PLACE IN THE TOOLBOX THAT TOUCHES THE NETWORK. What it fetches,
%   and why it is fetched rather than shipped:
%
%     model sources ('FetchMsis', narrowed by 'Models'), into the toolbox's mex/
%       NRLMSISE-00 C       git clone at a pinned commit into mex/nrlmsise00 (no
%                           redistribution grant, O-34)
%       NRLMSIS 2.1 Fortran NRL's tarball, pinned by SHA-256, unpacked into
%                           mex/nrlmsis21 (Open Source Academic Research License:
%                           research and non-profit use only; the statement is printed
%                           when it is fetched and recorded in THIRD-PARTY-NOTICES.md)
%       HWM14 Fortran       NRL's release files, each pinned by SHA-256, into mex/hwm14; the
%                           two DWM/QD data files NRL's server refuses (HTTP 403, 2026-09-15)
%                           from the pyHWM14 repository at a pinned commit, where the model's
%                           own check output, reproduced exactly, is what vouches for them
%       DTM2020 Fortran     CNES's operational DTM2020 (F10.7, Kp) as SWAMI's MCM repository
%                           ships it, at a pinned commit, each file pinned by SHA-256, into
%                           mex/dtm2020: the subroutine file, the coefficient file and the
%                           licence (CNES: academic, non-commercial use only; no modification,
%                           no redistribution -- printed when fetched, THIRD-PARTY-NOTICES.md)
%     data ('FetchData'), the DE440 ephemeris ('FetchKernels'), the GROOPS Earth-radiation
%     grids ('FetchGroops') -- ALL INTO THE DATA POOL, never into the toolbox (owner, 2026-11-08:
%     "All data go always to the data pool. Only model code or libraries go to the toolbox.")
%       finals2000A.all     IERS Earth orientation, through referenceSystem.downloadEop, into <DataPool>/EOP
%       SW-All.csv          CelesTrak space weather, into <DataPool>/SpaceWeather
%       igrf14coeffs.txt    IAGA V-MOD IGRF-14 coefficients, into <DataPool>/IGRF (the copy the tests
%                           read is the one COMMITTED in data/igrf, which stays; a commit is not a download)
%       GRACE-FO Level-1B   GNV1B, SCA1B and MAG1B of 2020-01-01 (GRACE-C), full day, from the
%                           archive of GFZ's ISDC, into <DataPool>/GRACEFO/L1B/RL04/2020/2020-01-01,
%                           the folder 'PoolMonths' fills -- NOT data/samples, whose committed
%                           ten-minute excerpts carry the same file names and are the tests' oracles
%       CERES EBAF 4.2.1    rsut, rlut and rsdt monthly means 2000-03..2025-09 (obs4MIPs,
%                           65 MB) from ESGF, each kept only if its SHA-256 is the one ESGF
%                           publishes, into <DataPool>/CERES/EBAF (the committed two-month excerpt
%                           stays in data/ceres)
%       de440s.bsp          through referenceSystem.downloadKernels, into <DataPool>/SPICE
%       GROOPS grids        into <DataPool>/EarthRadiationPressure (the two SYN1deg climatologies
%                           are 1.25 GB each)
%     observations for the reference days ('FetchPool', into DATAPOOL; PR #107)
%       Dst                 Kyoto WDC FINAL hourly Dst, the month of each 'PoolDays' day and the
%                           month before it, into <DataPool>/SpaceWeather/Dst
%       F30                 CLS daily 30 cm radio flux (adjusted to 1 AU and absolute; gaps
%                           interpolated and flagged), by anonymous FTP, into
%                           <DataPool>/SpaceWeather/F30
%       TU Graz products    attitude, nonConservativeForces and reducedDynamicOrbit of GRACE-A/B
%                           (days before 2018) or GRACE-C/D (from 2018) per 'PoolDays' day, as
%                           published (.txt.gz), into <DataPool>/ITSG/operational/<sat>/<product>/<yyyy>
%       Swarm densities     ESA's Level-2 SW_OPER_DNSxPOD_2_ (thermosphere density from precise orbit
%                           determination alone, 30 s) of Swarm A, B and C for the month of each
%                           'PoolDays' day from 2014 on, through the VirES for Swarm HAPI server as
%                           CSV with its JSON header, into <DataPool>/Swarm/DNSxPOD/<yyyy>
%       TOLEOS densities    TU Delft's accelerometer densities of CHAMP (CH_OPER_DNS_ACC_2_), GRACE-A
%                           (GR_OPER_DNS1ACC_2_) and GRACE-FO 1 (GF_OPER_DNS1ACC_2_), 10 s,
%                           ESA TOLEOS version 02 (CC BY 4.0), for the month of each 'PoolDays' day the
%                           mission flew in, through the same HAPI server, into
%                           <DataPool>/TOLEOS/<dataset>/<yyyy>
%                           The committed excerpts in data/spaceweather and data/samples/itsg are
%                           cut from these by tools/cutFixtures.py. Classic GRACE Level-1B is not
%                           here yet: GFZ's ISDC, its only anonymous source, is down (2026-10-26)
%                           and no archive name has been read from it.
%     whole months ('PoolMonths', into DATAPOOL, with FetchPool's setting; O-19)
%       GRACE-FO Level-1B   ACT1B, GNV1B, SCA1B, THR1B and IMU1B of GRACE-C and GRACE-D for every day of
%                           each month, members only, from ISDC's daily archives into
%                           <DataPool>/GRACEFO/L1B/RL04/<yyyy>/<yyyy-mm-dd> (tools/dragScaleMonth.m)
%       Swarm densities     as above, for each month
%       SW-All, finals2000A CelesTrak's complete space-weather file and finals2000A.all (through
%                           referenceSystem.downloadEop) into <DataPool>/SpaceWeather and <DataPool>/EOP;
%                           refetched when the file in the pool ends before the last month (a stale
%                           copy is replaced, not trusted)
%   ONE RECORD PER SOURCE: a file two selections name (the Swarm month of a reference day that is
%   also a 'PoolMonths' month) is listed and fetched once, under the first.
%
%   PRESENCE IS DECIDED BY THE EXACT FILE, AND A DOWNLOAD BY ITS CONTENT. Until
%   2026-09-15 a glob decided presence, so the committed seven-month excerpts
%   (finals2000A_2019-09_2020-03.all, ...) counted as the full products and the
%   full products were never fetched; and whatever a server returned was kept, an
%   HTML error page included (HANDOVER LP-C, finding F15; CLAUDE.md: "a status code
%   is not a file"). Every fetched file is now checked by its header or digest
%   before it replaces anything, and a failed check is REPORTED, never raised.
%   The Level-1B members are read out of the archive by this function's own tar
%   reader: MATLAB's untar takes no member list (its three-argument call, used
%   until 2026-09-15, raised MATLAB:narginchk:tooManyInputs on every attempt, and
%   the failure was reported as a download failure).
%
%   A build step never fetches: NonGravForces.buildMex refuses when a source is
%   missing and names this function, because a build that reaches the network
%   without being asked is a build nobody can audit. This function builds AFTER it
%   fetched the sources. Every network action prints one line whatever 'Verbose' says.
%
% INPUT ARGUMENTS
%   Name      Size  Type     Units  Description
%   ----      ----  ----     -----  -----------
%   (none)
%
% NAME-VALUE ARGUMENTS
%   Name       Size  Type     Units  Description
%   ----       ----  ----     -----  -----------
%   Verbose    1x1   logical  -      Print the dependency and fetch table (default true).
%   Save       1x1   logical  -      true (default): savepath after the path is set, and write a given
%                                    'DataPool' into the preference astrobayer/dataPool. false writes
%                                    nothing that outlives the session: neither pathdef.m nor the
%                                    preference (the tests and ciGate pass false).
%   Build      1x1   string   -      "auto" (default) builds every MEX target that is not built or is
%                                    stale and whose sources are on disk; "always" rebuilds them all
%                                    (NonGravForces.buildMex); "never" only checks. A failed build is
%                                    REPORTED (info.build), never raised: the targets that built work.
%   FetchMsis  1x1   string   -      "ifMissing" (default) fetches the model sources only when absent;
%                                    "never" leaves the network alone; "force" fetches again.
%   Models     1xN   string   -      The atmosphere and wind models whose third-party sources are
%                                    fetched, any of "nrlmsise00" "nrlmsis21" "hwm14" "dtm2020" (the
%                                    model-source ids of NonGravForces.fetchCatalog, whose licence and
%                                    licenceText columns state each one's terms); default all four. A
%                                    model left out is NOT FETCHED, whatever FetchMsis says (its mode is
%                                    "never"), a copy already on disk is left as it is, and nothing else
%                                    breaks: its record in .sources reads "skipped (not selected by
%                                    Models)" when absent, info.modelsLeftOut names it, Verbose prints
%                                    it, NonGravForces.buildMex skips its gateway (and the rhs target,
%                                    which links nrlmsise00, nrlmsis21 and hwm14) with a message, and a
%                                    call that needs the model refuses with a named error:
%                                    NonGravForces:density:depMissing (nrlmsise00 = drag.density
%                                    "msis00", the standard preset's; nrlmsis21 = "msis21", the precise
%                                    preset's; dtm2020), NonGravForces:wind:depMissing (hwm14), and
%                                    NonGravForces:DynamicsSource:depMissing for the native path
%                                    without its rhs gateway. An empty list (strings(1, 0)) fetches no
%                                    model. Separate from 'Items' (the data catalogue's selection):
%                                    an 'Items' list naming a model that 'Models' leaves out is refused
%                                    (setupNonGravForces:modelsItems).
%   FetchData  1x1   string   -      The same three settings for the data files.
%   FetchGroops 1x1 string    -      The same three settings for the GROOPS Earth-radiation data,
%                                    default "ifMissing" (2026-11-28; "never" until then): the two CERES
%                                    SYN1deg climatologies are 1.25 GB EACH, which the size printed
%                                    first says. They are not committed (O-41); they live in DATAPOOL.
%   DataPool   1x1   string   -      Root of the shared data pool, laid out by product (SPICE, EOP,
%                                    SpaceWeather, IGRF, CERES/EBAF, EarthRadiationPressure, GRACEFO,
%                                    ITSG, Swarm, TOLEOS). Default "": NonGravForces.dataPool resolves
%                                    it (DATAPOOL, then the preference astrobayer/dataPool, then for
%                                    one release READING_DATA_POOL with a warning). It is NOT guessed:
%                                    without a pool every data fetch is skipped with a warning, none
%                                    falls back to the toolbox.
%   FetchPool  1x1   string   -      The same three settings for the observations of the reference
%                                    days and months (Dst, F30, TU Graz products, Swarm and TOLEOS
%                                    densities, Level-1B months), into DataPool (default "ifMissing").
%                                    ciGate passes "never": the gate reads committed excerpts.
%   PoolDays   1xN   string   -      Reference days for FetchPool, "yyyy-mm-dd", ranges "yyyy-mm-dd..yyyy-mm-dd"
%                                    or "all" (TU Graz's operational spans; NonGravForces.fetchCatalog
%                                    expands every selection), default the catalogue's reference days
%                                    "2008-01-01" "2020-01-01" "2020-01-02" "2020-01-03". An EMPTY list
%                                    (strings(1, 0)) fetches no reference-day observation at all, F30
%                                    included.
%   SwarmMonths 1xS  string   -      Months of Swarm A/B/C densities alone for FetchPool, "yyyy-mm" from
%                                    2014-01, ranges "yyyy-mm..yyyy-mm" or "all"; default the catalogue's
%                                    "2020-01" (the month of the reference days; 2008-01 precedes Swarm).
%                                    About 40 MB per month for the three satellites.
%   DensityMonths 1xD string -       Months of TU Delft's CHAMP, GRACE and GRACE-FO accelerometer
%                                    densities (ESA TOLEOS) for FetchPool, "yyyy-mm", ranges or "all";
%                                    default the catalogue's "2008-01" "2020-01"; each month fetches the
%                                    missions flying in it. No mission flew 2017-11..2018-04: "all" and a
%                                    range across that gap skip its months (info.plan lists those kept),
%                                    a single gap month or a range inside the gap is refused.
%   PoolMonths 1xM   string   -      Whole months for FetchPool, "yyyy-mm" from 2018-06, ranges or "all";
%                                    default the catalogue's "2020-01": GRACE-C/D Level-1B, Swarm densities
%                                    and the complete space-weather and EOP files a month run
%                                    (tools/dragScaleMonth.m) needs. A day archive is about 150 MB, a
%                                    month about 4.5 GB. strings(1, 0) fetches no month.
%   FetchKernels 1x1 string   -      The same three settings for the DE440 ephemeris. It is SEPARATE
%                                    from FetchData on purpose: ciGate passes FetchData "never" so
%                                    that the gate does not test the network for OBSERVATIONS, which
%                                    are committed as excerpts. A planetary ephemeris is model data,
%                                    like the MSIS and HWM14 sources, and the gate needs it or the
%                                    precise preset's own sun.source stays untested (HANDOVER O-7).
%   Items      1xI   string   -      Catalogue ids to consider (NonGravForces.fetchCatalog, column id),
%                                    default empty = all. A listed id follows its Fetch setting; an
%                                    id left out is treated as "never" and reported "missing (not
%                                    selected by Items)" when absent. A listed id whose setting is
%                                    "never" is REFUSED (setupNonGravForces:itemsNever). Every record
%                                    in .sources and .data.items carries its id.
%   Downloader 1x1   function_handle -  Every file download of this call except the git clone of
%                                    NRLMSISE-00: Downloader(file, url) writes url's content to file or
%                                    raises. Default: an https/ftp fetch with a 60 s timeout and one
%                                    retry, and for the products of referenceSystem the owner's own
%                                    function (the url is then "referenceSystem.downloadEop(finals2000A)"
%                                    or "referenceSystem.downloadKernels(de440s.bsp)"). The tests inject
%                                    one that never reaches the network. Every reply is still checked
%                                    by its content here, whoever fetched it.
%
% OUTPUT ARGUMENTS
%   Name      Size  Type     Units  Description
%   ----      ----  ----     -----  -----------
%   info      1x1   struct   -      .root (char), .version (char), .dataPool (string: the resolved
%                                   pool root, "" when none is named),
%                                   .saved (logical: savepath succeeded in this call),
%                                   .download_MB (double: the upper bound printed before the fetches),
%                                   .dependencies (struct array: name, required, present, version, setup),
%                                   .build (struct array: target, action "built"|"current"|"skipped"|
%                                   "failed"|"not built", message),
%                                   .mex (1xT NonGravForces.buildMex('Check') report after the build),
%                                   .msis (.dir, .action "present"|"fetched"|"skipped"|"failed", .url, .commit, .message),
%                                   .sources (struct array: name, action, dir, source, message, id),
%                                   .models (string: the 'Models' selection), .modelsLeftOut (string:
%                                   the model ids it leaves out, in catalogue order),
%                                   .data (.items struct array: name, action, file, source, id; .mode
%                                   (FetchData); the Level-1B item's file lists the members, one per line),
%                                   .catalog (NonGravForces.fetchCatalog's table for this selection),
%                                   .plan (its expanded selection: PoolDays, PoolMonths, ...)
%
% ERRORS
%   None raised for absent dependencies or failed fetches and builds: absence is REPORTED (rule R4/R5).
%   NonGravForces:fetchCatalog:*   A selection the catalogue refuses (syntax, range, span, unknown
%                                  Items id), raised before any network action.
%   setupNonGravForces:itemsNever  'Items' selects an id whose Fetch setting is "never".
%   setupNonGravForces:modelsItems 'Items' selects a model source that 'Models' leaves out.
%
% WARNINGS
%   setupNonGravForces:noDataPool       no pool is named: every data step is skipped.
%   setupNonGravForces:savepathFailed   savepath could not write pathdef.m; the path holds for this
%                                       session only.
%   NonGravForces:dataPool:deprecatedFallback  the pool came from READING_DATA_POOL.
%
% ACCURACY
%   Not applicable: an installer. The size printed first is the catalogue's per-item download size
%   times the item count (sizes marked "estimate" there are good to a factor of two).
%
% REFERENCES
%   docs/DATA_POOL.md (the data-pool convention, 2026-11-28); THIRD-PARTY-NOTICES.md; HANDOVER
%   Part I (2026-11-28).
%
% EXAMPLE
%   info = setupNonGravForces('FetchData', "never", 'FetchPool', "never", 'FetchGroops', "never");
%   [info.sources.name; info.sources.action]
%   % one source over a span, nothing else touched:
%   info = setupNonGravForces('Items', "itsg", 'PoolDays', "2020-01-01..2020-01-31", 'DataPool', "E:\DATAPOOL");
%   % the standard preset's density model only, no academic-licence model fetched:
%   info = setupNonGravForces('Models', "nrlmsise00", 'FetchData', "never"); info.modelsLeftOut
%
% See also NonGravForces.dataPool, NonGravForces.fetchCatalog, NonGravForces.dependencyReport,
% NonGravForces.buildMex, runNgfTests.
%
% KEYWORDS setup install path savepath build dependencies fetch data pool
% Created 2026-08-27 by Claude Fable 5 (Anthropic) for Matthias Weigelt; content-checked fetches and NRLMSIS 2.1 2026-09-15 by Claude Opus 5 (Anthropic); FetchPool 2026-10-26 by Claude Opus 5.5 (Anthropic); Items, ranges and "all" through NonGravForces.fetchCatalog 2026-11-06 by Claude Opus 5.5 (Anthropic); every data fetch into the data pool (NonGravForces.dataPool) 2026-11-08 by Claude Opus 5.5 (Anthropic); 'Models' 2026-11-28 by Claude Opus 5.5 (Anthropic); the whole installation by default (Save, Build, the catalogue's default extent, owners' fetches, Downloader) 2026-11-28 by Claude Opus 5.5 (Anthropic).
arguments
    options.Verbose (1,1) logical = true
    options.Save (1,1) logical = true
    options.Build (1,1) string {mustBeMember(options.Build, ["auto","always","never"])} = "auto"
    options.FetchMsis (1,1) string {mustBeMember(options.FetchMsis, ["ifMissing","never","force"])} = "ifMissing"
    options.Models (1,:) string {mustBeMember(options.Models, ["nrlmsise00","nrlmsis21","hwm14","dtm2020"])} = ["nrlmsise00","nrlmsis21","hwm14","dtm2020"]
    options.FetchData (1,1) string {mustBeMember(options.FetchData, ["ifMissing","never","force"])} = "ifMissing"
    options.FetchKernels (1,1) string {mustBeMember(options.FetchKernels, ["ifMissing","never","force"])} = "ifMissing"
    options.FetchGroops (1,1) string {mustBeMember(options.FetchGroops, ["ifMissing","never","force"])} = "ifMissing"
    options.DataPool (1,1) string = ""
    options.FetchPool (1,1) string {mustBeMember(options.FetchPool, ["ifMissing","never","force"])} = "ifMissing"
    options.PoolDays (1,:) string = localDefault("PoolDays")
    options.PoolMonths (1,:) string = localDefault("PoolMonths")
    options.SwarmMonths (1,:) string = localDefault("SwarmMonths")
    options.DensityMonths (1,:) string = localDefault("DensityMonths")
    options.Items (1,:) string = strings(1, 0)
    options.Downloader (1,1) function_handle = @localDownload
end
% THE PINS AND URLS LIVE HERE AND NOWHERE ELSE (rule R1). Moving a pin is an act with a run behind it.
% NRLMSISE-00: bc9a2fe is "gtd7: fix output at 32.5 km" (Argon densities and a memory corruption fixed
% since the 2007 release this toolbox used until 2026-09-09).
MSIS_URL = "https://git.linta.de/~brodo/nrlmsise-00.git";
MSIS_COMMIT = "bc9a2feba4344e74201281e563332688a4d09cc3";
% NRLMSIS 2.1: NRL's release tarball of 2022-04-04, digest measured 2026-09-15 when it was first fetched.
MSIS21_URL = "https://map.nrl.navy.mil/map/pub/nrl/NRLMSIS/NRLMSIS2.1/nrlmsis2.1.tar.gz";
MSIS21_SHA256 = "41e47b29f795d36a5cc252b2858aa2a384c4a7323ace3d48d3ea2f2b37a1a6a8";
% HWM14: NRL's supplement to Drob et al. (2015), and the two data files NRL's server answers 403 for,
% from rilma/pyHWM14 at 115fd958 (its hwm123114.bin is byte-identical to NRL's). Digests measured 2026-09-15,
% when checkhwm14 built from exactly these files reproduced NRL's Check/gfortran.txt line for line.
HWM14_NRL = "https://map.nrl.navy.mil/map/pub/nrl/HWM/HWM14/HWM14_ess224-sup-0002-supinfo/";
HWM14_PY = "https://raw.githubusercontent.com/rilma/pyHWM14/115fd958f4d196d6eb89bf6d997b5930355ada98/data/";
HWM14_FILES = struct( ...
    'name', {"hwm14.f90", "hwm123114.bin", "checkhwm14.f90", "gfortran.txt", "README.txt", "dwm07b104i.dat", "gd2qd.dat"}, ...
    'url',  {HWM14_NRL + "hwm14.f90", HWM14_NRL + "hwm123114.bin", HWM14_NRL + "checkhwm14.f90", HWM14_NRL + "Check/gfortran.txt", ...
             HWM14_NRL + "README.txt", HWM14_PY + "dwm07b104i.dat", HWM14_PY + "gd2qd.dat"}, ...
    'sha256', {"6bb4e031917b44c93201f0289ada8bf6f6d81eb3f292c89151c6937e2e7bf76e", "6e445f8337c7efc815b7ff7f9f967d8a9a16b469d93df9c46e54930553beb906", ...
               "6a58eaafb065ffa9d34cfba409f865531b8cbe7c1a0ee274ca6c21fcbeb26091", "2b1d4f4f103be3531393c48bf32d034548babfb6c080549884cad9fd3a2c8652", ...
               "14b6e5e48d346ff034e2f6bfd7f26dc550945c9b90ad9661c7710e721ac89b15", "f2b8eff002d55b0f6d49d202c73b7a9cb6685f2c6bb57f1291a2adc7aa07cf4f", ...
               "6bb1f2384e30b409240ee92c32726ed2a3d73eb550c05e0969d1178032319804"});
% DTM2020 (operational: F10.7 and Kp; Bruinsma & Boniface 2021), CNES, as distributed by the SWAMI project.
% The libswamif subroutine file is used because its lecdtm takes the unit number the documentation asks
% the caller to define; the src/dtm2020 copy opens a fixed file name and reads an undefined unit, and the
% licence forbids editing it. Above 150 km the two dtm3 are the same code (the MCM file adds a blend
% below 150 km for its whole-atmosphere model). Digests measured 2026-10-27 from git blobs at the pin.
DTM2020_BASE = "https://raw.githubusercontent.com/swami-h2020-eu/mcm/a488a7c9d030bfbe86e88ab3d28a7ec5589b92e0/";
DTM2020_FILES = struct( ...
    'name', {"dtm2020_F107_Kp-subr_MCM.f90", "DTM_2020_F107_Kp.dat", "LICENSE_MCM_DTM.txt"}, ...
    'url',  {DTM2020_BASE + "src/libswamif/dtm2020_F107_Kp-subr_MCM.f90", DTM2020_BASE + "data/DTM_2020_F107_Kp.dat", DTM2020_BASE + "LICENSE"}, ...
    'sha256', {"1b109af61c85b90177d028e89fa0a6ba1c7208fb6e0f50fb1a793062a1e2f208", "c08f7ca61a3521a736a857850bd6cacd169f9302c356dc8523608b1a1d941588", ...
               "b45cc69494a849efd7232d3e2de85480c8ac6e389c974244a9b882aeab4e5085"});
% EOP IS referenceSystem's PRODUCT (DATA_POOL.md section 4): no URL here. The finals2000A download from
% datacenter.iers.org that lived on this line until 2026-11-28 was a second download of another
% toolbox's product; referenceSystem.downloadEop owns where finals2000A comes from.
EOP_SOURCE = "referenceSystem.downloadEop(finals2000A)";
SW_URL = "https://celestrak.org/SpaceData/SW-All.csv";
% IGRF-14, IAGA V-MOD. Verified 2026-09-09: byte-identical to the SHA-256 data/igrf/README.md records.
IGRF_URL = "https://www.ngdc.noaa.gov/IAGA/vmod/coeffs/igrf14coeffs.txt";
% GRACE-FO Level-1B is anonymously available at GFZ's ISDC (owner, 2026-09-09): one archive per day.
% It is gracefoReading's product (DATA_POOL.md section 3); gracefoReading has no fetch function yet
% (gracefoReading.fetchL1b is planned, 2026-11-28), so this fetch stays here, into the product's folder.
L1B_BASE = "https://isdc-data.gfz.de/grace-fo/Level-1B/JPL/INSTRUMENT/RL04";
L1B_DAY = "2020-01-01";
L1B_MEMBERS = ["GNV1B_2020-01-01_C_04.txt", "SCA1B_2020-01-01_C_04.txt", "MAG1B_2020-01-01_C_04.txt"];
% What tools/dragScaleMonth.m reads of a month day, for both satellites (FetchPool 'PoolMonths').
L1B_MONTH_PRODUCTS = ["ACT1B" "GNV1B" "SCA1B" "THR1B" "IMU1B"];   % IMU1B: the gyro rates of N-12 (2026-10-29)
% CERES EBAF 4.2.1 on ESGF (obs4MIPs, dataset version v20260220), anonymous; the SHA-256 are ESGF's own
% (esgf-1-5-bridge search, 2026-09-15), and each download was checked against them the same day.
CERES_BASE = "https://esgf-node.ornl.gov/thredds/fileServer/user_pub_work/obs4MIPs/NASA-LaRC/CERES-EBAF-4-2-1/mon";
CERES_FILES = ["rsut" "rlut" "rsdt"] + "_mon_CERES-EBAF-4-2-1_NASA-GISS_gn_200003-202509.nc";
CERES_SHA256 = ["6869b2207d86ec6581a6518f63b65f41fc209dda4ea5e64afbf6f3b6d47ea592", ...
                "1e611d51416d512a945ee4a61983f5c88a991f08a6aee6d6d7662ea76bd9ab5a", ...
                "3e4cd4ad8f1c283369cd2dd385ac3f655c4e10c9ed2a6b954b829097a61125e8"];
% DE440: the planetary ephemeris the precise preset names. THE URL IS NOT HERE --
% referenceSystem.downloadKernels calls itself "the SINGLE AUTHORITY for where these files come
% from" and it is, so this toolbox asks that catalogue to fetch and pins only WHAT ARRIVES.
% de440s.bsp is the short issue (1849-2150), ample for anything GRACE-era, 32 726 016 bytes.
% THE DIGEST IS MEASURED HERE, NOT QUOTED FROM THE FETCHER. The first value written into this
% line was the one downloadKernels REPORTS in its manifest, and it describes no file this project
% can find: MATLAB's own java digest, Python's hashlib and the CI runner all say c1c7feea... for
% the bytes on disk. Taking a number from the tool whose work you are checking is not a check
% (upstream finding, HANDOVER O-40).
% GROOPS publishes its data pool openly at TU Graz (owner, 2026-09-17), which is what closes the
% redistribution question these files raised: they are FETCHED, not vendored. The two SYN1deg
% climatologies are 1.25 GB each and live in DATAPOOL, never in this repository.
GROOPS_BASE = "https://ftp.tugraz.at/pub/ITSG/groops/data";
GROOPS_FILES = struct( ...
    'name', {"CERES_SYN1deg_albedo_climatology.dat", "CERES_SYN1deg_longwaveFlux_climatology.dat", ...
             "earth_ceres_reflectivity_grid2.5.dat", "earth_ceres_emissivity_grid2.5.dat"}, ...
    'folder', {"earthRadiationPressure", "earthRadiationPressure", "albedo", "albedo"}, ...
    'id', {"groops-syn1deg", "groops-syn1deg", "groops-grid", "groops-grid"});
% Observations for the reference days (FetchPool). The three sources were found by the fetch-data
% workflow's probes of 2026-10-26 (PR #107, runs 40358650063 to 40375328241). NO SHA-256 PINS: the
% days are a parameter, and CLS rewrites its files daily; each reply is checked by its first line.
DST_BASE = "https://wdc.kugi.kyoto-u.ac.jp/dst_final";      % /<yyyymm>/dst<yymm>.for.request
F30_BASE = "ftp://ftpsedr.cls.fr/pub/previsol/solarflux/observation";
F30_FILES = ["radio_flux_adjusted_observation.txt" "radio_flux_absolute_observation.txt"];
ITSG_BASE = "https://ftp.tugraz.at/pub/ITSG/satelliteOrbitProducts/operational";
ITSG_PRODUCTS = ["attitude" "nonConservativeForces" "reducedDynamicOrbit"];
% Swarm's POD-only densities (ESA Level 2, free and open under ESA's data policy): an observed
% density independent of GRACE-FO's accelerometer, for the drag scale of O-19 (2026-10-27).
% HAPI 3 request syntax; a month per satellite per request, the header included so the file
% describes itself and the content check has a first line to read.
SWARM_HAPI = "https://vires.services/hapi/data";
SWARM_SATS = ["A" "B" "C"];
% TU Delft's accelerometer densities of CHAMP, GRACE and GRACE-FO (ESA TOLEOS, version 02; CC BY 4.0),
% served by the same HAPI server: densities of solar cycle 23 and of 24-25 from other spacecraft, for
% the driver fit's extrapolation (O-19 step 3, 2026-10-28). Names and spans read from the HAPI headers
% of fetch-data run 40632322798 (CHAMP 2000-07-29..2010-09-04, GRACE-A 2002-04-04..2017-10-31, GRACE-FO 1
% 2018-05-29.., published to 2026-04-30 then). GRACE-B (GR_OPER_DNS2ACC_2_) is left out: it flies 220 km
% behind GRACE-A through the same density and would only double cycle 23's weight.
% A request reaching outside a dataset's startDate..stopDate is refused with 400 (run 40637542696: the six
% partial months at the ends), so the first and last month are clipped to the span; GRACE-FO's stopDate
% grows as TU Delft publishes, and a month past it is reported as failed until this pin is moved.
% THE DATASETS AND THEIR SPANS LIVE IN NonGravForces.fetchCatalog (plan.toleos), with every other span
% this function fetches by; it is read from there below (2026-11-06).
DE440_FILE = "de440s.bsp";
DE440_SHA256 = "c1c7feeab882263fc493a9d5a5b2ddd71b54826cdf65d8d17a76126b260a49f2";
dl = options.Downloader;
root = fileparts(mfilename('fullpath'));
addpath(root, fullfile(root,'tests'), fullfile(root,'tools'), fullfile(root,'demos'), fullfile(root,'tutorials'));
% THE SELECTION IS EXPANDED AND CHECKED BEFORE ANY NETWORK ACTION, by the unit that owns the ids, the
% spans and the syntax ("a..b", "all"): NonGravForces.fetchCatalog. A bad selection raises its
% NonGravForces:fetchCatalog:* error here, with nothing fetched.
[catalog, plan] = NonGravForces.fetchCatalog('PoolDays', options.PoolDays, 'PoolMonths', options.PoolMonths, ...
    'SwarmMonths', options.SwarmMonths, 'DensityMonths', options.DensityMonths, 'Items', options.Items);
modes = localModes(catalog, options);
% THE POOL ROOT: 'DataPool', else DATAPOOL, else the preference astrobayer/dataPool, else (one release)
% READING_DATA_POOL; NonGravForces.dataPool owns the order and, with 'Remember', writes a given root into
% the preference. "" when none is named: every data step then reports itself skipped and writes nothing.
pool = NonGravForces.dataPool(options.DataPool, 'Required', false, 'Remember', options.Save);
modeOf = @(id) modes(id);
TOLEOS = plan.toleos;
% THE SIZE FIRST (DATA_POOL.md section 5): what this selection can download, before anything is fetched.
fetching = arrayfun(@(k) modes(catalog.id(k)) ~= "never", (1:height(catalog))');
if strlength(pool) == 0
    fetching = fetching & catalog.destination ~= "pool";
end
info.download_MB = sum(catalog.count(fetching) .* catalog.download_MB(fetching));
fprintf('setupNonGravForces: this selection downloads up to %.0f MB (%.2f GB) of %d source(s); files already present are not fetched again\n', ...
    info.download_MB, info.download_MB / 1024, nnz(fetching & catalog.count > 0));
if strlength(pool) == 0
    warning('setupNonGravForces:noDataPool', '%s', "no data pool is named: every data download is skipped and nothing " + ...
        "is written into the toolbox -> set the DATAPOOL environment variable or pass 'DataPool' once (any astrobayer setup)");
end
% Help-browser registration: info.xml at the root is picked up by doc.
try
    builddocsearchdb(fullfile(root,'doc','html'));
catch
    % Search database is optional; the pages are readable without it.
end
info.root    = root;
info.version = NonGravForces.toolboxVersion('string');
info.saved = false;
if options.Save
    % savepath returns 1 instead of raising when pathdef.m is not writable (a shared installation).
    if savepath() == 0
        info.saved = true;
    else
        warning('setupNonGravForces:savepathFailed', '%s', "savepath could not write pathdef.m: the path holds for this " + ...
            "session only -> run MATLAB with write access to pathdef.m, or call setupNonGravForces in startup.m");
    end
end
info.dependencies = NonGravForces.dependencyReport('Verbose', options.Verbose);
info.msis = localFetchMsis(root, MSIS_URL, MSIS_COMMIT, modeOf("nrlmsise00"));
msis21 = localFetchArchive("nrlmsis21", fullfile(root, 'mex', 'nrlmsis21'), "msis_calc.F90", MSIS21_URL, MSIS21_SHA256, ...
    modeOf("nrlmsis21"), "This software incorporates the MSIS(R) empirical atmospheric model software designed and provided by NRL. " + ...
    "Use is governed by the Open Source Academic Research License Agreement contained in the file nrlmsis2.1_license.txt (research, academic and non-profit use only).", dl);
hwm14 = localFetchFiles("hwm14", fullfile(root, 'mex', 'hwm14'), HWM14_FILES, modeOf("hwm14"), dl);
dtm2020 = localFetchFiles("dtm2020", fullfile(root, 'mex', 'dtm2020'), DTM2020_FILES, modeOf("dtm2020"), dl);
if dtm2020.action == "fetched"
    dtm2020.message = "The DTM software is property of CNES, licensed for academic, non-commercial purposes only; it may not be modified " + ...
        "or redistributed (mex/dtm2020/LICENSE_MCM_DTM.txt). Mention CNES's DTM in any publication of results based on it.";
    fprintf('setupNonGravForces: %s\n', dtm2020.message);
end
msis00 = struct('name', "nrlmsise00", 'action', info.msis.action, 'dir', info.msis.dir, 'source', MSIS_URL, 'message', info.msis.message, 'id', "nrlmsise00");
msis21.id = "nrlmsis21"; hwm14.id = "hwm14"; dtm2020.id = "dtm2020";
info.sources = [msis00, msis21, hwm14, dtm2020];
% A model 'Models' leaves out says so, instead of naming a FetchMsis setting the caller did not choose.
modelIds = catalog.id(catalog.group == "Model sources")';
info.models = unique(options.Models, 'stable');
info.modelsLeftOut = modelIds(~ismember(modelIds, options.Models));
for s = 1:numel(info.sources)
    if ismember(info.sources(s).id, info.modelsLeftOut)
        if info.sources(s).action == "skipped"
            info.sources(s).action = "skipped (not selected by Models)";
            note = "not selected by 'Models': not fetched, NonGravForces.buildMex skips its gateway, and a call that needs the model refuses";
        else
            note = "not selected by 'Models': nothing fetched, the copy on disk is left as it is";
        end
        info.sources(s).message = strtrim(info.sources(s).message + " " + note);
    end
end
% THE BUILD, AFTER THE SOURCES ARE ON DISK (DATA_POOL.md section 5, step 2).
info.build = localBuild(options.Build);
info.data = localFetchData(pool, EOP_SOURCE, SW_URL, IGRF_URL, L1B_BASE, L1B_DAY, L1B_MEMBERS, modeOf, dl);
info.data.mode = options.FetchData;
info.data.items = [info.data.items, localFetchCeres(pool, CERES_BASE, CERES_FILES, CERES_SHA256, modeOf("ceres"), dl)];
info.data.items = [info.data.items, localFetchKernel(pool, DE440_FILE, DE440_SHA256, modeOf("de440"), dl)];
info.dataPool = pool;
info.data.items = [info.data.items, localFetchGroops(pool, GROOPS_BASE, GROOPS_FILES, modeOf, dl)];
% ONE RECORD PER SOURCE: a file named by two selections (the Swarm month of a reference day that is also
% a PoolMonths month and a SwarmMonths month) is fetched and listed once, under the first that names it.
info.data.items = [info.data.items, localFetchPool(pool, plan.PoolDays, DST_BASE, F30_BASE, F30_FILES, ...
    ITSG_BASE, ITSG_PRODUCTS, SWARM_HAPI, SWARM_SATS, TOLEOS, plan.swarmFirst, modeOf, dl)];
info.data.items = [info.data.items, localFetchPoolMonths(pool, plan.PoolMonths, L1B_BASE, L1B_MONTH_PRODUCTS, ...
    SWARM_HAPI, SWARM_SATS, EOP_SOURCE, SW_URL, plan.swarmFirst, modeOf, dl, info.data.items)];
if ~isempty(plan.SwarmMonths) && strlength(pool) > 0
    info.data.items = [info.data.items, localFetchTargets(localNoItems(), localUnlisted( ...
        localSwarmTargets(pool, datetime(plan.SwarmMonths, 'InputFormat', 'yyyy-MM'), SWARM_HAPI, SWARM_SATS), info.data.items), modeOf, dl)];
end
if ~isempty(plan.DensityMonths) && strlength(pool) > 0
    info.data.items = [info.data.items, localFetchTargets(localNoItems(), localUnlisted( ...
        localToleosTargets(pool, datetime(plan.DensityMonths, 'InputFormat', 'yyyy-MM'), SWARM_HAPI, TOLEOS), info.data.items), modeOf, dl)];
end
% An item left out by 'Items' says so, instead of naming a Fetch setting the caller did not choose.
if ~isempty(options.Items)
    for k = 1:numel(info.data.items)
        if ~any(info.data.items(k).id == options.Items) && startsWith(info.data.items(k).action, "missing (")
            info.data.items(k).action = "missing (not selected by Items)";
        end
    end
end
info.catalog = catalog;
info.plan = plan;
info.mex = NonGravForces.buildMex('Check', true);      % 1xT: one element per target, after the build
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
    for s = 1:numel(info.sources)
        fprintf('SRC  %-14s %s (%s)\n', info.sources(s).name, info.sources(s).action, info.sources(s).dir);
    end
    if ~isempty(info.modelsLeftOut)
        fprintf('SRC  left out by Models: %s\n', strjoin(info.modelsLeftOut, ", "));
    end
    for d = 1:numel(info.data.items)
        fprintf('DATA %-14s %s\n', info.data.items(d).name, info.data.items(d).action);
    end
end
end

function v = localDefault(name)
%LOCALDEFAULT The catalogue's default extent for one selection option (NonGravForces.fetchCatalog owns it).
[~, ~, d] = NonGravForces.fetchCatalog();
v = d.(name);
end

function t = localSavedText(save, saved)
%LOCALSAVEDTEXT The one line the Verbose table gives the path.
if ~save, t = "on the path for this session ('Save' false: pathdef.m not written)";
elseif saved, t = "on the path and saved (savepath)";
else, t = "on the path for this session only: savepath failed (warning setupNonGravForces:savepathFailed)";
end
end

function b = localBuild(mode)
%LOCALBUILD Build the MEX gateways after the sources are fetched; REPORT every outcome, raise none.
%   "auto": every target that is not current and whose sources are on disk, one at a time, so one
%   that fails (a missing gfortran, gjToolbox absent for rhs) leaves the others built. "always":
%   NonGravForces.buildMex() over all targets, which skips and reports a target whose model is absent.
%   "never": the check alone.
b = struct('target', {}, 'action', {}, 'message', {});
check = NonGravForces.buildMex('Check', true);
for c = check
    b(end+1) = struct('target', c.target, 'action', "not built", 'message', c.message); %#ok<AGROW>
    if c.upToDate, b(end).action = "current"; end
end
if mode == "never", return, end
if mode == "always"
    fprintf('setupNonGravForces: building every MEX target (NonGravForces.buildMex)\n');
    try
        rep = NonGravForces.buildMex();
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
            b(k).message = "its sources are not on disk -> run setupNonGravForces with the model fetched";
        end
        continue
    end
    fprintf('setupNonGravForces: building MEX target %s\n', c.target);
    try
        NonGravForces.buildMex('Target', c.target);
        b(k).action = "built";
    catch err
        b(k).action = "failed";
        b(k).message = string(err.identifier) + ": " + string(err.message);
        fprintf('setupNonGravForces: building %s failed: %s\n', c.target, b(k).message);
    end
end
end

function t = localUnlisted(t, items)
%LOCALUNLISTED Drop the targets whose (id, source) a record already lists: one record per source.
if isempty(t) || isempty(items), return, end
have = [items.id] + " " + [items.source];
t = t(~ismember([t.id] + " " + [t.url], have));
end

function d = localFetchData(pool, eopSource, swUrl, igrfUrl, l1bBase, l1bDay, l1bMembers, modeOf, dl)
%LOCALFETCHDATA The data files that can be had without an account, each checked by its content, into the pool.
%   The folders are the pool's products, shared with every toolbox that reads them: EOP and
%   SpaceWeather are the folders 'PoolMonths' refreshes, and the reference day is the Level-1B day
%   folder a month run reads. Without a pool every item is reported skipped and nothing is written.
url = l1bBase + "/" + extractBefore(l1bDay, 5) + "/gracefo_1B_" + l1bDay + "_RL04.ascii.noLRI.tgz";
if strlength(pool) == 0
    items = [localNoPool("eop", eopSource, "eop"), localNoPool("spaceweather", swUrl, "spaceweather"), ...
        localNoPool("igrf", igrfUrl, "igrf"), localNoPool("l1b", url, "l1b-reference")];
    d = struct('items', items, 'mode', "");
    return
end
items = localNoItems();
% name, folder, exact file, url, content check (a pattern the file's head must match)
targets = {"eop", fullfile(pool, "EOP"), "finals2000A.all", eopSource, '^\s*\d{1,2}\s*\d{1,2}\s*\d{1,2}\s+\d{5}\.\d{2}\s+[IP]'; ...
           "spaceweather", fullfile(pool, "SpaceWeather"), "SW-All.csv", swUrl, '^DATE,BSRN,ND,KP1'; ...
           "igrf", fullfile(pool, "IGRF"), "igrf14coeffs.txt", igrfUrl, 'IGRF'};
for t = 1:size(targets, 1)
    folder = targets{t, 2};
    dst = fullfile(folder, char(targets{t, 3}));
    present = isfile(dst);
    rec = struct('name', targets{t, 1}, 'action', "present", 'file', string(dst), 'source', targets{t, 4}, 'id', targets{t, 1});
    mode = modeOf(targets{t, 1});
    if mode == "never" || (present && mode ~= "force")
        if ~present, rec.action = "missing (FetchData never)"; rec.file = ""; end
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    if ~isfolder(folder), mkdir(folder); end
    tmp = [tempname '.download'];
    cleanup = onCleanup(@() localQuietDelete(tmp));
    fprintf('setupNonGravForces: fetching %s from %s\n', targets{t, 1}, targets{t, 4});
    ok = false;
    try
        dl(tmp, targets{t, 4});  % CelesTrak answered 503 once and 200 on the retry; eop: referenceSystem.downloadEop
        ok = true;
    catch err
        rec.action = "failed: " + string(err.message);
    end
    if ok && ~localHeadMatches(tmp, targets{t, 5})
        ok = false;
        rec.action = "failed: the server's reply is not the expected product (its first lines do not match) -> it was discarded";
    end
    if ok
        movefile(tmp, dst, 'f');
        rec.action = "fetched";
    else
        rec.file = "";
        fprintf('setupNonGravForces: %s -> download it by hand from %s\n', rec.action, targets{t, 4});
    end
    items(end+1) = rec; %#ok<AGROW>
    clear cleanup
end
% GRACE-FO Level-1B: one archive per day, 147 MB, fetched only when a member is absent, members only,
% into the day folder of the pool's Level-1B tree (localFetchPoolMonths writes the same layout).
l1b = localL1bDayFolder(pool, l1bDay);
missing = l1bMembers(~isfile(fullfile(l1b, l1bMembers)));
rec = struct('name', "l1b", 'action', "present", 'file', strjoin(fullfile(l1b, l1bMembers), newline), 'source', url, 'id', "l1b-reference");
mode = modeOf("l1b-reference");
if mode == "never" || (isempty(missing) && mode ~= "force")
    if ~isempty(missing), rec.action = "missing (FetchData never)"; rec.file = ""; end
else
    if ~isfolder(l1b), mkdir(l1b); end
    tmp = [tempname '.tgz']; unpack = tempname;
    cleanup = onCleanup(@() localQuietDelete(tmp));
    fprintf('setupNonGravForces: fetching GRACE-FO Level-1B %s (about 147 MB) from %s\n', l1bDay, url);
    try
        dl(tmp, url);
        mkdir(unpack);
        tarFile = gunzip(tmp, unpack);
        localTarMembers(tarFile{1}, l1bMembers, unpack);
        delete(tarFile{1});
        got = l1bMembers(isfile(fullfile(unpack, l1bMembers)));
        got = got(arrayfun(@(m) localHeadMatches(fullfile(unpack, m), '^header:'), got));
        for m = got, movefile(fullfile(unpack, m), fullfile(l1b, m), 'f'); end
        if numel(got) == numel(l1bMembers)
            rec.action = "fetched";
        else
            rec.action = "incomplete: the archive did not hold readable " + strjoin(setdiff(l1bMembers, got), ", ");
            rec.file = strjoin(fullfile(l1b, got), newline);
        end
    catch err
        rec.action = "failed: " + string(err.message);
        rec.file = "";
        fprintf('setupNonGravForces: %s -> download it by hand from %s\n', rec.action, url);
    end
    if isfolder(unpack), rmdir(unpack, 's'); end
end
items(end+1) = rec;
d = struct('items', items, 'mode', "");
end

function items = localFetchGroops(pool, base, files, modeOf, dl)
%LOCALFETCHGROOPS The GROOPS Earth-radiation grids, into a dedicated DATAPOOL subfolder.
%   THE POOL IS NAMED, NEVER GUESSED. Without DATAPOOL this reports and does nothing: choosing a
%   directory for 2.5 GB on the user's behalf is not a service (R5), and the owner keeps the pool on
%   both the bridge and the CI runner.
%
%   NO SHA-256 PIN. Every other fetch here is pinned, and these are not: the files are 1.25 GB, the
%   publisher states plainly that it does not commit to keeping them updated, and a digest measured
%   once here would turn their next revision into a failure rather than a fact. What IS checked is
%   the GROOPS magic and type string, by reading the first bytes -- content, not a status code (F15).
items = localNoItems();
if strlength(pool) == 0
    items = localNoPool("groops", base, "");
    return
end
for k = 1:numel(files)
    folder = fullfile(pool, "EarthRadiationPressure");
    dst = fullfile(folder, files(k).name);
    url = base + "/" + files(k).folder + "/" + files(k).name;
    rec = struct('name', "groops " + extractBefore(files(k).name + ".", "."), 'action', "present", ...
        'file', string(dst), 'source', url, 'id', files(k).id);
    mode = modeOf(files(k).id);
    present = isfile(dst);
    if present && mode ~= "force"
        if ~localGroopsMagic(dst)
            rec.action = "failed: the file is not a GROOPS binary -> delete it and refetch";
            rec.file = "";
        end
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    if mode == "never"
        rec.action = "missing (FetchGroops never)"; rec.file = "";
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    if ~isfolder(folder), mkdir(folder); end
    tmp = [tempname '.dat'];
    cleanup = onCleanup(@() localQuietDelete(tmp));
    fprintf('setupNonGravForces: fetching %s from %s\n', files(k).name, url);
    try
        dl(tmp, url);
        if localGroopsMagic(tmp)
            movefile(tmp, dst, 'f');
            rec.action = "fetched";
        else
            rec.action = "failed: the reply is not a GROOPS binary -> discarded";
            rec.file = "";
        end
    catch err
        rec.action = "failed: " + string(err.message);
        rec.file = "";
    end
    if rec.action ~= "fetched"
        fprintf('setupNonGravForces: %s -> fetch it by hand from %s\n', rec.action, url);
    end
    items(end+1) = rec; %#ok<AGROW>
    clear cleanup
end
end

function items = localFetchPool(pool, days, dstBase, f30Base, f30Files, itsgBase, itsgProducts, swarmHapi, swarmSats, toleos, swarmFirst, modeOf, dl)
%LOCALFETCHPOOL Observations of the reference days into DATAPOOL: Dst, F30, TU Graz's products, Swarm and TOLEOS densities.
%   The pool is named, never guessed (localFetchGroops says why). Every reply is checked by its first
%   lines before it replaces anything -- for a .gz, those of what it decompresses to -- and a failure
%   is REPORTED per file, never raised. Kyoto keeps FINAL Dst only for months a few years old; a
%   recent day reports "failed" for its month rather than silently taking provisional values.
items = localNoItems();
if strlength(pool) == 0
    items = localNoPool("pool", "", "");
    return
end
if isempty(days), return, end            % no reference days: nothing at all, F30 included
d = datetime(days, 'InputFormat', 'yyyy-MM-dd');
targets = struct('name', {}, 'url', {}, 'dst', {}, 'check', {}, 'id', {});
% Dst: each day's month and the month before it, so a three-day history never stops at a month boundary
first = dateshift(d, 'start', 'month');
months = unique([first, first - calmonths(1)]);
for m = months
    ym = string(m, 'yyyyMM');
    yymm = extractAfter(ym, 2);
    targets(end+1) = struct('name', "dst " + ym, 'url', dstBase + "/" + ym + "/dst" + yymm + ".for.request", ...
        'dst', string(fullfile(pool, "SpaceWeather", "Dst", "dst" + yymm + ".for.request")), 'check', "^DST" + yymm, 'id', "dst"); %#ok<AGROW>
end
for f = f30Files
    targets(end+1) = struct('name', "f30 " + extractBefore(f, "_observation"), 'url', f30Base + "/" + f, ...
        'dst', string(fullfile(pool, "SpaceWeather", "F30", f)), 'check', "^# File created by CLS", 'id', "f30"); %#ok<AGROW>
end
% TU Graz names GRACE-A/B "GRACE-1/-2" and GRACE-C/D "GRACEFO-1/-2"
for k = 1:numel(d)
    yyyy = string(year(d(k)));
    ymd = string(d(k), 'yyyy-MM-dd');
    if year(d(k)) < 2018, sats = ["GRACE-1" "GRACE-2"]; else, sats = ["GRACEFO-1" "GRACEFO-2"]; end
    for s = sats
        for p = itsgProducts
            file = s + "_" + p + "_" + ymd + ".txt.gz";
            targets(end+1) = struct('name', "itsg " + s + " " + p + " " + ymd, ...
                'url', itsgBase + "/" + s + "/" + p + "/" + yyyy + "/" + file, ...
                'dst', string(fullfile(pool, "ITSG", "operational", s, p, yyyy, file)), 'check', "^groops instrument", 'id', "itsg"); %#ok<AGROW>
        end
    end
end
% Swarm DNSxPOD: the month of each day from the product's first (fetchCatalog: 2014-01, its HAPI header)
targets = [targets, localSwarmTargets(pool, unique(first(first >= swarmFirst)), swarmHapi, swarmSats)];
% TOLEOS: the month of each day, for every mission flying in it
targets = [targets, localToleosTargets(pool, unique(first), swarmHapi, toleos)];
items = localFetchTargets(items, targets, modeOf, dl);
end

function t = localToleosTargets(pool, months, hapi, toleos)
%LOCALTOLEOSTARGETS One HAPI CSV per TOLEOS dataset and month, for the datasets whose mission covers the month.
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
            'url', hapi + "?dataset=" + ds + span + "&format=csv&include=header", ...
            'dst', string(fullfile(pool, "TOLEOS", ds, string(year(m)), ds + ym + ".csv")), 'check', "^#\s*\{", 'id', "toleos"); %#ok<AGROW>
    end
end
end

function t = localSwarmTargets(pool, months, swarmHapi, swarmSats)
%LOCALSWARMTARGETS One HAPI CSV per Swarm satellite and month (datetime first days of the months).
t = struct('name', {}, 'url', {}, 'dst', {}, 'check', {}, 'id', {});
for m = months
    ym = string(m, 'yyyy-MM');
    span = "&start=" + string(m, 'yyyy-MM-dd') + "T00:00:00Z&stop=" + string(m + calmonths(1), 'yyyy-MM-dd') + "T00:00:00Z";
    for s = swarmSats
        ds = "SW_OPER_DNS" + s + "POD_2_";
        t(end+1) = struct('name', "swarm " + s + " " + ym, ...
            'url', swarmHapi + "?dataset=" + ds + span + "&format=csv&include=header", ...
            'dst', string(fullfile(pool, "Swarm", "DNSxPOD", string(year(m)), ds + ym + ".csv")), 'check', "^#\s*\{", 'id', "swarm"); %#ok<AGROW>
    end
end
end

function items = localFetchTargets(items, targets, modeOf, dl)
%LOCALFETCHTARGETS Fetch each target unless present, keep a reply only when its head matches.
%   modeOf maps a target's id to its mode; a plain mode string is accepted for a whole list.
%   dl is the call's Downloader (https, ftp and the owners' functions alike).
for t = targets
    if isa(modeOf, 'function_handle'), mode = modeOf(t.id); else, mode = modeOf; end
    rec = struct('name', t.name, 'action', "present", 'file', t.dst, 'source', t.url, 'id', t.id);
    if isfile(t.dst) && mode ~= "force"
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    if mode == "never"
        rec.action = "missing (FetchPool never)";
        rec.file = "";
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    folder = fileparts(t.dst);
    if ~isfolder(folder), mkdir(folder); end
    gz = endsWith(t.dst, ".gz");
    if gz, tmp = [tempname '.txt.gz']; else, tmp = [tempname '.txt']; end   % gunzip wants the extension
    cleanup = onCleanup(@() localQuietDelete(tmp));
    fprintf('setupNonGravForces: fetching %s from %s\n', t.name, t.url);
    try
        dl(tmp, t.url);
        if localPoolContent(tmp, t.check, gz)
            movefile(tmp, t.dst, 'f');
            rec.action = "fetched";
        else
            rec.action = "failed: the reply is not the expected product (its first lines do not match) -> discarded";
            rec.file = "";
        end
    catch err
        rec.action = "failed: " + string(err.message);
        rec.file = "";
    end
    if rec.action ~= "fetched"
        fprintf('setupNonGravForces: %s -> fetch it by hand from %s\n', rec.action, t.url);
    end
    items(end+1) = rec; %#ok<AGROW>
    clear cleanup
end
end

function items = localFetchPoolMonths(pool, months, l1bBase, products, swarmHapi, swarmSats, eopSource, swUrl, swarmFirst, modeOf, dl, listed)
%LOCALFETCHPOOLMONTHS Whole months into DATAPOOL: GRACE-C/D Level-1B members, Swarm, SW-All and finals2000A.
%   Everything a month run of tools/dragScaleMonth.m reads. The two complete files are judged by
%   COVERAGE, not existence: one that ends before the last month's last day is refetched, since an
%   old copy is a file that exists and is wrong. A Level-1B day is present when all its members are;
%   otherwise its archive (about 150 MB) is fetched, the members are cut out with localTarMembers and
%   kept only if each starts with an L1B 'header:', and the archive is deleted. A Swarm month a
%   record of listed (the reference days' records) already names is not listed again.
items = localNoItems();
if isempty(months), return, end
if strlength(pool) == 0
    items = localNoPool("pool months", "", "");
    return
end
m = unique(datetime(months, 'InputFormat', 'yyyy-MM'));
lastDay = dateshift(max(m), 'end', 'month');
% complete space weather and EOP, refetched when stale
whole = struct('name', {"pool spaceweather", "pool eop"}, 'url', {swUrl, eopSource}, ...
    'dst', {string(fullfile(pool, "SpaceWeather", "SW-All.csv")), string(fullfile(pool, "EOP", "finals2000A.all"))}, ...
    'check', {'^DATE,BSRN,ND,KP1', '^\s*\d{1,2}\s*\d{1,2}\s*\d{1,2}\s+\d{5}\.\d{2}\s+[IP]'}, ...
    'id', {"pool-spaceweather", "pool-eop"});
kinds = ["sw" "eop"];
for k = 1:numel(whole)
    mode = modeOf(whole(k).id);
    use = mode;
    if mode == "ifMissing" && isfile(whole(k).dst) && ~(localLastDate(whole(k).dst, kinds(k)) >= lastDay)
        use = "force";
    end
    items = localFetchTargets(items, whole(k), use, dl);
end
items = localFetchTargets(items, localUnlisted(localSwarmTargets(pool, m(m >= swarmFirst), swarmHapi, swarmSats), [listed, items]), modeOf, dl);
mode = modeOf("pool-l1b");
% GRACE-FO Level-1B, both satellites, every day of every month
for mm = m
    for day = mm:caldays(1):dateshift(mm, 'end', 'month')
        ymd = string(day, 'yyyy-MM-dd');
        dst = localL1bDayFolder(pool, ymd);
        members = reshape(products' + "_" + ymd + "_" + ["C" "D"] + "_04.txt", 1, []);
        url = l1bBase + "/" + string(year(day)) + "/gracefo_1B_" + ymd + "_RL04.ascii.noLRI.tgz";
        rec = struct('name', "pool l1b " + ymd, 'action', "present", 'file', string(dst), 'source', url, 'id', "pool-l1b");
        missing = members(~isfile(fullfile(dst, members)));
        if isempty(missing) && mode ~= "force"
            items(end+1) = rec; %#ok<AGROW>
            continue
        end
        if mode == "never"
            rec.action = "missing (FetchPool never)"; rec.file = "";
            items(end+1) = rec; %#ok<AGROW>
            continue
        end
        tmp = [tempname '.tgz']; unpack = tempname;
        cleanup = onCleanup(@() localQuietDelete(tmp));
        fprintf('setupNonGravForces: fetching GRACE-FO Level-1B %s (about 150 MB) from %s\n', ymd, url);
        try
            dl(tmp, url);
            mkdir(unpack);
            tarFile = gunzip(tmp, unpack);
            localTarMembers(tarFile{1}, members, unpack);
            delete(tarFile{1});
            got = members(isfile(fullfile(unpack, members)));
            got = got(arrayfun(@(f) localHeadMatches(fullfile(unpack, f), '^header:'), got));
            if ~isfolder(dst), mkdir(dst); end
            for f = got, movefile(fullfile(unpack, f), fullfile(dst, f), 'f'); end
            if numel(got) == numel(members)
                rec.action = "fetched";
            else
                rec.action = "incomplete: the archive did not hold readable " + strjoin(setdiff(members, got), ", ");
            end
        catch err
            rec.action = "failed: " + string(err.message);
            rec.file = "";
            fprintf('setupNonGravForces: %s -> fetch it by hand from %s\n', rec.action, url);
        end
        if isfolder(unpack), rmdir(unpack, 's'); end
        localQuietDelete(tmp);
        clear cleanup
        items(end+1) = rec; %#ok<AGROW>
    end
end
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
%LOCALNOITEMS The empty record list: every record carries the catalogue id it belongs to.
items = struct('name', {}, 'action', {}, 'file', {}, 'source', {}, 'id', {});
end

function rec = localNoPool(name, source, id)
%LOCALNOPOOL The one record of a data step that has no pool to write to: skipped, reported, nothing written.
%   Every data fetch says it in the same words (DATA_POOL.md: refuse, never fall back to the toolbox).
rec = struct('name', name, 'action', ...
    "skipped: DATAPOOL is not set -> set the DATAPOOL environment variable or pass 'DataPool'", ...
    'file', "", 'source', source, 'id', id);
end

function folder = localL1bDayFolder(pool, ymd)
%LOCALL1BDAYFOLDER <pool>/GRACEFO/L1B/RL04/<yyyy>/<yyyy-mm-dd>: the one spelling of a Level-1B day folder.
ymd = string(ymd);
folder = fullfile(pool, "GRACEFO", "L1B", "RL04", extractBefore(ymd, 5), ymd);
end

function modes = localModes(catalog, options)
%LOCALMODES The mode of every catalogue id: its Fetch setting, or "never" when 'Items' leaves it out.
%   A SELECTED ID WHOSE SETTING IS "never" IS REFUSED, not skipped (R4): naming a source in 'Items'
%   and forbidding its fetch in the same call cannot both be meant: 'Items' "groops-grid" with
%   'FetchGroops' "never" is refused.
%   A MODEL SOURCE 'Models' LEAVES OUT IS "never" whatever FetchMsis says; 'Items' naming one is refused.
modes = dictionary(string.empty, string.empty);
for k = 1:height(catalog)
    setting = options.(catalog.setting(k));
    leftOut = catalog.group(k) == "Model sources" && ~ismember(catalog.id(k), options.Models);
    if leftOut && ~isempty(options.Items) && catalog.selected(k)
        error('setupNonGravForces:modelsItems', '%s', "'Items' selects " + catalog.id(k) + " but 'Models' leaves it out" + ...
            " -> add it to 'Models', or remove it from 'Items'");
    end
    if leftOut
        setting = "never";
    elseif ~isempty(options.Items) && ~catalog.selected(k)
        setting = "never";
    elseif ~isempty(options.Items) && setting == "never"
        error('setupNonGravForces:itemsNever', '%s', "'Items' selects " + catalog.id(k) + " but " + ...
            catalog.setting(k) + " is ""never"" -> pass '" + catalog.setting(k) + "', ""ifMissing"" (or ""force"")");
    end
    modes(catalog.id(k)) = setting;
end
end

function localFtpGet(tmp, url)
%LOCALFTPGET One file by anonymous FTP: websave speaks HTTP only, and CLS publishes F30 by FTP only.
tok = regexp(char(url), '^ftp://([^/]+)(/.*)/([^/]+)$', 'tokens', 'once');
if isempty(tok)
    error('setupNonGravForces:ftpUrl', 'not an ftp://host/path/file URL: %s', url);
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

function tf = localPoolContent(file, pattern, gz)
%LOCALPOOLCONTENT The first lines of a fetched observation -- decompressed first when it is a .gz -- match.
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
%   A status code is not a file (CLAUDE.md), and an HTML error page saved as .dat is exactly the
%   failure this catches.
tf = false;
fid = fopen(file, 'r');
if fid < 0, return; end
closer = onCleanup(@() fclose(fid));
if fread(fid, 1, '*char') ~= 'B', return; end
n = fread(fid, 1, 'uint64');
if isempty(n) || n < 7 || n > 64, return; end
tf = startsWith(string(fread(fid, n, '*char')'), "gridded");
end

function items = localFetchKernel(pool, file, sha256, mode, dl)
%LOCALFETCHKERNEL The DE440 planetary ephemeris, fetched through referenceSystem's catalogue.
%   TWO JOBS, ONE AUTHORITY EACH (R1). referenceSystem.downloadKernels owns where the kernel comes
%   from -- it says so in its own help and this toolbox does not repeat the URL; the Downloader's
%   default calls it (localOwnerKernel). What belongs here is the pin: the SHA-256 of the file this
%   project has actually tested against, so a silently reissued kernel is a finding and not a mystery.
%
%   It is fetched and never committed: 32.7 MB of binary that NAIF publishes and keeps current.
%   It is DATA, so it goes to <pool>/SPICE, the pool's one copy every toolbox shares (2026-11-08;
%   until then data/kernels in the toolbox). Without a pool it is reported skipped. The download
%   lands in a temporary file and replaces nothing until its digest is the pin (2026-11-28; until then
%   downloadKernels wrote straight into SPICE and a file failing its check had to be deleted there).
source = "referenceSystem.downloadKernels(" + file + ")";
if strlength(pool) == 0
    items = localNoPool("de440", source, "de440");
    return
end
items = localNoItems();
folder = fullfile(pool, "SPICE");
dst = fullfile(folder, file);
rec = struct('name', "de440", 'action', "present", 'file', string(dst), 'source', source, 'id', "de440");
present = isfile(dst);
if present && mode ~= "force"
    % CONTENT, NOT EXISTENCE. A pin checked only at download time protects the first run on a
    % fresh machine and nothing after it, which is every run on every developer's host. Verified
    % 2026-09-16 by fault injection: with the digest checked only on download, a deliberately wrong
    % pin changed nothing and the gate stayed green. Hashing 33 MB costs about 0.2 s.
    try
        got = localSha256(dst);
    catch err
        got = "";
        rec.action = "failed: " + string(err.message);
        rec.file = "";
    end
    if strlength(got) > 0 && got ~= sha256
        rec.action = "failed: the file on disk has SHA-256 " + got + ", not the pinned " + sha256 + ...
            " -> it was NOT used; delete it and refetch, or verify it by hand before repinning";
        rec.file = "";
    end
    items(end+1) = rec;
    return
end
if mode == "never"
    rec.action = "missing (FetchKernels never)"; rec.file = "";
    items(end+1) = rec;
    return
end
tmp = [tempname '.bsp'];
cleanup = onCleanup(@() localQuietDelete(tmp));
fprintf('setupNonGravForces: fetching %s through %s (about 33 MB)\n', file, source);
try
    dl(tmp, source);
    got = localSha256(tmp);
    if got == sha256
        if ~isfolder(folder), mkdir(folder); end
        movefile(tmp, dst, 'f');
        rec.action = "fetched";
    else
        rec.action = "failed: SHA-256 " + got + " is not the pinned " + sha256 + ...
            " -> the download was discarded; NAIF may have reissued the kernel, so verify it by hand before repinning";
        rec.file = "";
    end
catch err
    rec.action = "failed: " + string(err.message);
    rec.file = "";
end
if rec.action ~= "fetched"
    fprintf('setupNonGravForces: %s\n', rec.action);
end
items(end+1) = rec;
end

function items = localFetchCeres(pool, base, files, sha256, mode, dl)
%LOCALFETCHCERES The CERES EBAF files, each kept only if its SHA-256 is ESGF's, into <pool>/CERES/EBAF.
if strlength(pool) == 0
    items = localNoPool("ceres", base, "ceres");
    return
end
items = localNoItems();
folder = fullfile(pool, "CERES", "EBAF");
for k = 1:numel(files)
    variable = extractBefore(files(k), "_");
    url = base + "/" + variable + "/gn/v20260220/" + files(k);
    dst = fullfile(folder, files(k));
    rec = struct('name', "ceres " + variable, 'action', "present", 'file', string(dst), 'source', url, 'id', "ceres");
    present = isfile(dst);
    if mode == "never" || (present && mode ~= "force")
        if ~present, rec.action = "missing (FetchData never)"; rec.file = ""; end
        items(end+1) = rec; %#ok<AGROW>
        continue
    end
    if ~isfolder(folder), mkdir(folder); end
    tmp = [tempname '.nc'];
    cleanup = onCleanup(@() localQuietDelete(tmp));
    fprintf('setupNonGravForces: fetching CERES EBAF %s from %s\n', variable, url);
    try
        dl(tmp, url);
        got = localSha256(tmp);
        if got == sha256(k)
            movefile(tmp, dst, 'f');
            rec.action = "fetched";
        else
            rec.action = "failed: SHA-256 " + got + " is not ESGF's " + sha256(k) + " -> the reply was discarded";
            rec.file = "";
        end
    catch err
        rec.action = "failed: " + string(err.message);
        rec.file = "";
    end
    if rec.action ~= "fetched"
        fprintf('setupNonGravForces: %s -> download it by hand from %s\n', rec.action, url);
    end
    items(end+1) = rec; %#ok<AGROW>
    clear cleanup
end
end

function localTarMembers(tarFile, names, outDir)
%LOCALTARMEMBERS Write the members of a POSIX (ustar or GNU) tar whose base names are in names.
% A tar is a sequence of 512-byte headers, each followed by its data padded to 512 bytes; an
% all-zero header ends it. GNU long names arrive as a preceding 'L' entry. Only regular files
% ('0' or NUL) are written, under their base name, so a folder inside the archive does not matter.
fid = fopen(tarFile, 'r');
if fid < 0
    error('setupNonGravForces:tar', 'cannot open %s', tarFile);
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
    digits = digits(digits >= '0' & digits <= '7');       % octal, NUL- or blank-terminated, sometimes blank-padded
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
        out = fopen(fullfile(outDir, base + ext), 'w');
        fwrite(out, data, 'uint8');
        fclose(out);
        fseek(fid, blocks - sz, 'cof');
    else
        fseek(fid, blocks, 'cof');
    end
end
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
    try, delete(f); catch, end
end
end

function rec = localFetchArchive(name, dst, marker, url, sha256, mode, notice, dl)
%LOCALFETCHARCHIVE A pinned tarball of model source, unpacked into dst after its digest matched.
rec = struct('name', name, 'action', "present", 'dir', string(dst), 'source', url, 'message', "");
here = isfile(fullfile(dst, marker));
if mode == "never" || (here && mode ~= "force")
    if ~here, rec.action = "skipped"; end
    return
end
fprintf('setupNonGravForces: fetching %s from %s\n', name, url);
tmp = [tempname '.tar.gz'];
cleanup = onCleanup(@() localQuietDelete(tmp));
try
    dl(tmp, url);
catch err
    rec.action = "failed"; rec.message = "download failed: " + string(err.message) + " -> fetch " + url + " by hand and unpack it into " + dst;
    fprintf('setupNonGravForces: %s\n', rec.message);
    return
end
got = localSha256(tmp);
if got ~= sha256
    rec.action = "failed";
    rec.message = "the archive's SHA-256 is " + got + ", the pin is " + sha256 + " -> the release changed or the download is not the archive; nothing was unpacked";
    fprintf('setupNonGravForces: %s\n', rec.message);
    return
end
if isfolder(dst), rmdir(dst, 's'); end
untar(tmp, dst);
fprintf('setupNonGravForces: %s\n', notice);
rec.action = "fetched";
rec.message = notice;
end

function rec = localFetchFiles(name, dst, files, mode, dl)
%LOCALFETCHFILES Model source files fetched one by one into dst, each kept only if its SHA-256 is the pin.
rec = struct('name', name, 'action', "present", 'dir', string(dst), 'source', strjoin([files.url], " "), 'message', "");
here = all(arrayfun(@(f) isfile(fullfile(dst, f.name)), files));
if mode == "never" || (here && mode ~= "force")
    if ~here, rec.action = "skipped"; end
    return
end
if ~isfolder(dst), mkdir(dst); end
fprintf('setupNonGravForces: fetching %s (%d files)\n', name, numel(files));
for f = files
    tmp = [tempname '.part'];
    cleanup = onCleanup(@() localQuietDelete(tmp));
    try
        dl(tmp, f.url);
    catch err
        rec.action = "failed"; rec.message = f.name + ": " + string(err.message) + " -> fetch " + f.url + " by hand into " + dst;
        fprintf('setupNonGravForces: %s\n', rec.message);
        return
    end
    got = localSha256(tmp);
    if got ~= f.sha256
        rec.action = "failed"; rec.message = f.name + ": SHA-256 " + got + " is not the pin " + f.sha256 + " -> the reply was discarded";
        fprintf('setupNonGravForces: %s\n', rec.message);
        return
    end
    movefile(tmp, fullfile(dst, f.name), 'f');
    clear cleanup
end
rec.action = "fetched";
end

function localDownload(tmp, url)
%LOCALDOWNLOAD The default Downloader: one url's content into the file tmp, or an error.
%   https: localHttp; ftp: localFtpGet; and a product of referenceSystem through its OWNER's function
%   (DATA_POOL.md section 4): "referenceSystem.downloadEop(finals2000A)" and
%   "referenceSystem.downloadKernels(<file>)". Nothing here checks content: every caller verifies what
%   arrives (SHA-256 pins, the product's first lines, the GROOPS magic) after this returns.
url = string(url);
if startsWith(url, "ftp://")
    localFtpGet(tmp, url);
elseif url == "referenceSystem.downloadEop(finals2000A)"
    localOwnerEop(tmp);
elseif startsWith(url, "referenceSystem.downloadKernels(")
    localOwnerKernel(tmp, extractBetween(url, "(", ")"));
else
    localHttp(tmp, url);
end
end

function localOwnerEop(tmp)
%LOCALOWNEREOP finals2000A.all through referenceSystem.downloadEop, into a scratch folder, then to tmp.
%   The owner fetches; this toolbox checks the content and moves it into <pool>/EOP itself, so a reply
%   that is not finals2000A replaces nothing (the same rule as every other fetch here).
localRequire("referenceSystem.downloadEop");
here = tempname;
mkdir(here);
gone = onCleanup(@() rmdir(here, 's'));
file = referenceSystem.downloadEop("finals2000A", 'CacheDir', string(here), 'MaxAge', days(0));
movefile(file, tmp, 'f');
clear gone
end

function localOwnerKernel(tmp, file)
%LOCALOWNERKERNEL One kernel through referenceSystem.downloadKernels, into a scratch folder, then to tmp.
%   READ THE MANIFEST BEFORE THE FILE. downloadKernels does not throw on a failed fetch: it warns
%   and returns a "FAILED | reason" row, and writes nothing. On CI run 38733381139 NAIF closed the
%   connection, the file was never produced, and hashing it reported "Invalid file identifier" in
%   place of the network error -- the gate went red for the right reason under the wrong name.
localRequire("referenceSystem.downloadKernels");
here = tempname;
mkdir(here);
gone = onCleanup(@() rmdir(here, 's'));
manifest = referenceSystem.downloadKernels('Set', "minimal", 'Span', "short", 'Mode', "download", ...
    'CacheDir', string(here), 'Overwrite', true);
row = manifest(manifest.File == string(file), :);
if ~isempty(row) && startsWith(row.Status(1), "FAILED")
    error('setupNonGravForces:download', '%s', "download: " + strtrim(extractAfter(row.Status(1), "FAILED |")) + ...
        " -> nothing was written; rerun setupNonGravForces('FetchKernels', ""force"") when NAIF answers");
end
if ~isfile(fullfile(here, file))
    error('setupNonGravForces:download', '%s', "download: referenceSystem.downloadKernels reported status """ + ...
        strjoin(string(row.Status), ", ") + """ but wrote no " + string(file) + " -> rerun when NAIF answers");
end
movefile(fullfile(here, file), tmp, 'f');
clear gone
end

function localRequire(name)
%LOCALREQUIRE A dependency's function is on the path, or a download error naming its setup.
if strlength(string(which(name))) == 0
    error('setupNonGravForces:download', '%s', name + " is not on the path -> run setupReferenceSystem first: " + ...
        "its products (EOP, SPICE) are fetched by their owner, never by a second download here");
end
end

function localHttp(tmp, url)
%LOCALHTTP One https file: websave with a 60 s timeout, retried once after 5 s.
%   MATLAB's default weboptions timeout is 5 s, and with it CI run 38786016017 lost NRLMSIS 2.1 to
%   "timed out after 5.000 seconds" from map.nrl.navy.mil; earlier that day NAIF closed a transfer
%   mid-file (run 38733381139). 60 s is a slow research server's first byte, not a transfer limit:
%   the timeout bounds the wait for data, and a 147 MB archive keeps data flowing. One retry covers
%   a dropped connection or a 503; a server that fails twice is down, and the caller REPORTS it with
%   both causes.
opts = weboptions('Timeout', 60);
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
            error('setupNonGravForces:download', '%s', "two attempts failed: (1) " + first + " (2) " + string(err.message));
        end
    end
end
end

function h = localSha256(file)
md = java.security.MessageDigest.getInstance('SHA-256');
[fid, why] = fopen(file, 'r');
if fid < 0
    % Refuse here, BEFORE registering fclose: an onCleanup on fid -1 raises "Invalid file
    % identifier", which is what reached the gate in place of the real cause (CI run 38733381139).
    error('setupNonGravForces:sha256', 'cannot open %s to hash it (%s) -> the file is missing or unreadable', ...
        file, why);
end
closer = onCleanup(@() fclose(fid));
md.update(fread(fid, Inf, '*uint8'));
h = string(lower(reshape(dec2hex(typecast(md.digest(), 'uint8'), 2)', 1, [])));
end

function m = localFetchMsis(root, url, commit, mode)
%LOCALFETCHMSIS Obtain the NRLMSISE-00 C source if it is not already here.
% Absence is reported rather than raised (R4/R5): buildMex is the unit that refuses, and one
% cause should produce one error and not two.
m = struct('dir', "", 'action', "skipped", 'url', url, 'commit', commit, 'message', "");
env = string(getenv('NGF_NRLMSISE00'));
if strlength(env) > 0
    m.dir = env;
    m.action = "skipped";
    m.message = "NGF_NRLMSISE00 points at a copy, so nothing is fetched";
    return
end
dst = string(fullfile(root, 'mex', 'nrlmsise00'));
m.dir = dst;
here = isfile(fullfile(dst, 'nrlmsise-00.c'));
if mode == "never" || (here && mode ~= "force")
    if here, m.action = "present"; else, m.action = "skipped"; end
    return
end
if here && mode == "force"
    rmdir(dst, 's');
end
% One line, whatever Verbose says: a network action has to be visible.
fprintf('setupNonGravForces: fetching NRLMSISE-00 from %s (commit %s)\n', url, extractBefore(commit, 8));
% No --depth: this server speaks dumb HTTP, which does not support shallow clones (measured
% 2026-09-09). The repository is a few hundred kilobytes, so a full clone costs nothing.
[st, out] = system(sprintf('git clone --quiet "%s" "%s"', url, dst));
if st == 0
    [st, out] = system(sprintf('git -C "%s" checkout --quiet %s', dst, commit));
end
if st ~= 0
    if isfolder(dst), rmdir(dst, 's'); end        % never leave a half-clone for buildMex to digest
    m.action = "failed";
    m.message = "git failed: " + string(strtrim(out)) + " -> clone it by hand: git clone " + url + " mex/nrlmsise00";
    fprintf('setupNonGravForces: %s\n', m.message);
    return
end
m.action = "fetched";
end
