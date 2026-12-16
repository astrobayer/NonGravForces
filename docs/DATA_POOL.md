# Setup, tests and data: the same in every toolbox

Approved 2026-11-28; sections 3 to 5 revised 2026-11-30 after the rollout of
`PLAN_USER_DATA_LEAN_CI.md` (no toolbox setup downloads; the user provides the data);
sections 2 to 5 revised 2026-12-01 (every file stays as it was downloaded: no
unpacking, no renaming, no sorting); sections 1, 4 and 5 revised 2026-12-11 (one
`setup_<reponame>.m`, one `runTest_<reponame>.m`, and every function takes the absolute
path of its data: nothing looks a data folder up). This text is `docs/DATA_POOL.md` in
every toolbox repository, the same in each, followed by that toolbox's own product
table (section 6).

## 1. One root, named by the caller

All data of all toolboxes can live below one folder, the **pool**: each product is
stored once, in one folder, whichever toolbox documents it or reads it (sections 2
and 3). The pool is a layout, not a place the code knows:

- **Every function takes absolute paths.** A function that reads, lists, verifies or
  downloads data is given the absolute path of the folder it works on, and for a file
  either its absolute path or a bare file name that MATLAB finds on its path (`which`,
  the current folder included). Anything else - a name with a folder part, a folder
  named relative - is refused with an error (`<toolbox>:path:notAbsolute`), not
  resolved against the current folder.
- **No function looks a data folder up.** No environment variable and no preference is
  read by a function that works on data, and no setup stores a data location. A
  function that needs the pool root (one that composes file names from the layout of
  section 3, or a download function) takes it as `DataPool`, which is required.
- **One optional helper per toolbox**, `<toolbox>.dataPool()`, returns the absolute
  pool root for those who keep one: the `DataPool` argument if given, otherwise the
  environment variable **`DATAPOOL`**, otherwise an error that says how to set it. You
  call it yourself and pass the result on:
  `f = gracefoReading.poolFiles(product, day, DataPool=gracefoReading.dataPool())`.
- **Tests and CI** are the only other reader of `DATAPOOL`: `runTest_<reponame>` hands
  the folder of its `DataPool` option (or the variable) to the tests, which build
  absolute paths from it (section 5).

The preference `astrobayer/dataPool`, which setups wrote through 2026-12-10, is neither
written nor read. `READING_DATA_POOL`, `ORBITINTEGRATION_DATAPOOL`, `REF_DATA_POOL`,
`GEOMAP_DATA_POOL`, the hard-coded `E:\DATAPOOL` and the per-toolbox preferences
(`referenceSystem/dataFolder`, `shAnalysis/dataFolder`, `geoMap/DataFolder`) are not
read either.

To keep one pool on a machine, set a system environment variable once (Windows:
`setx DATAPOOL E:\DATAPOOL`, then restart MATLAB) and use the helper.

## 2. One folder per product, files as downloaded

A product folder is named after the **product**, never after a toolbox. Below it, the
folders are those of the upstream server, so that a download (by hand, `wget -r`, or a
toolbox's `downloadData`) lands where the readers look:

    <pool>/<Mission or source>/<Product>/<Release>/<yyyy>/

**Every file stays exactly as it was downloaded.** Nothing is unpacked, renamed or
sorted into sub-folders:

- upstream file names are kept unchanged;
- compressed files (`.gz`) stay compressed;
- archives (`.tgz`, `.tar.gz`, `.zip`) are kept as they are, in the folder they were
  downloaded to.

The readers open `.gz` files and archives themselves. What they extract from an archive
goes to `<pool>/cache/<toolbox>/<path of the archive below the pool>/` when the caller
named the pool (`DataPool`), is reused while the archive is unchanged, and is safe to
delete; without `DataPool`, or where the pool is not writable, it goes below `tempdir`
instead. Nothing a reader extracts is ever written into a product folder.

## 3. The product folders

| Folder below the pool | Content, as downloaded | Owner (documents it) | Also read by |
|---|---|---|---|
| `EOP/` | IERS `eopc04.1962-now` (EOP 20 C04), `finals2000A.all` | referenceSystem (`downloadData`) | NonGravForces, orbitintegration |
| `SPICE/` | NAIF kernels: de440s, de440, pck, moon, sb441, **gm_de440.tpc, de421.bsp** | referenceSystem (`downloadData`) | NonGravForces, orbitintegration |
| `SpaceWeather/` | SW-All.csv, `Dst/`, `F30/` | NonGravForces | orbitintegration |
| `IGRF/` | IGRF-14 coefficients | NonGravForces | |
| `CERES/EBAF/` | CERES EBAF fluxes | NonGravForces | |
| `EarthRadiationPressure/` | GROOPS Earth-radiation grids | NonGravForces | |
| `ModelSources/<model>/` | model source code (NRLMSISE-00, `nrlmsis2.1.tar.gz`, HWM14, DTM2020) | NonGravForces | |
| `GRACEFO/L1B/RL04/<yyyy>/` | GRACE-FO Level-1B, `gracefo_1B_<yyyy-mm-dd>_RL04.ascii.<noLRI\|LRI\|ACX\|ACX2>.tgz` | gracefoReading | timeSeriesPreparation, lgdToolbox, NonGravForces, orbitintegration, lsqvce |
| `GRACEFO/L1A/RL04/<yyyy>/` | GRACE-FO Level-1A, `gracefo_1A_<yyyy-mm-dd>_RL04.ascii.<noLRI\|LRI\|ACX2>.tgz` | gracefoReading | timeSeriesPreparation, lgdToolbox |
| `GRACEFO/LRI1B/AEI_v54/<yyyy>/` | AEI LRI1B v54, `<yyyy>-month<mm>_RL54_Level1B.tgz` | gracefoReading | orbitintegration |
| `GRACE/L1B/JPL/RL02/<yyyy>/` | GRACE Level-1B, `grace_1B_<yyyy-mm-dd>_02.tar.gz` | gracefoReading | timeSeriesPreparation |
| `AOD1B/<RL06\|RL07>/<yyyy>/` and `AOD1B/RL06/tides/` | 6-hourly AOD1B (`.asc.gz`) and its tide set | orbitintegration | |
| `ITSG/operational/<sat>/<product>/<yyyy>/` | TU Graz kinematic and reduced-dynamic orbits, attitude, non-conservative forces (`.txt.gz`) | NonGravForces | timeSeriesPreparation, gracefoReading, orbitintegration |
| `Swarm/DNSxPOD/<yyyy>/`, `TOLEOS/<dataset>/<yyyy>/` | thermospheric densities | NonGravForces | orbitintegration |
| `GravityField/` | everything gravity-field: `TN/`, `DDK/`, `static/` (all ICGEM static models), `series/<name>/` (ICGEM and ITSG series, `.gfc` files or the series archive as downloaded), `series/GAX/`, `loveNumbers/`, `mascon/`, `GravIS/` | shAnalysis | lgdToolbox, orbitintegration |
| `Tides/<model>/` | ocean and atmospheric tide models (`graz/<MODEL>.zip`, `desai/`, FES2014b, EOT11a) | orbitintegration | lgdToolbox |
| `ESAESM/` | ESA Earth System Model | by hand (no server) | lgdToolbox, orbitintegration |
| `COSTG/softwareComparison/` | the COST-G benchmark | orbitintegration | |
| `DEM/CopernicusGLO90/` | Copernicus GLO-90 tiles | lgdToolbox | |
| `ETOPO/2022/`, `NaturalEarth/` (`ne_10m_coastline.zip`), `GSHHG/2.3.7/` (`gshhg-bin-2.3.7.zip`) | relief and coastlines | geoMap | |
| `Fixtures/<toolbox>/` | test files that are not a public product (excerpts, a private repository's fixture tag) | that toolbox | |
| `cache/<toolbox>/` | derived and extracted files, safe to delete | that toolbox | |

Changes the revision of 2026-12-01 makes to today's folders (no fallback: an unpacked
copy is not read; download the product again or put the archive back):
- `GRACEFO/L1B/RL04/<yyyy>/<yyyy-mm-dd>/` (unpacked day folders) becomes the `.tgz`
  archives in `GRACEFO/L1B/RL04/<yyyy>/`; the same for `GRACEFO/L1A/RL04/` and
  `GRACE/L1B/JPL/RL02/` (`.tar.gz`). The checksum file is no longer renamed.
- AEI LRI1B release v52 (`GRACEFO/LRI1B/AEI_v52/`) is no longer read; release v54
  replaces it: `GRACEFO/LRI1B/AEI_v54/<yyyy>/`, one `<yyyy>-month<mm>_RL54_Level1B.tgz`
  per month, as AEI serves it.
- `Tides/graz/<MODEL>/` becomes `Tides/graz/<MODEL>.zip`.
- `NaturalEarth/ne_10m_coastline.*` and `GSHHG/2.3.7/gshhs_*.b` become the downloaded
  `.zip` archives in the same folders.
- `EOP/eopc04_20.1962-now` becomes `EOP/eopc04.1962-now`, the name the IERS serves.
- Every other file that had to be renamed or moved after the download keeps its
  upstream name and place (section 6 of the owner lists them).

No toolbox reads the folders the revision of 2026-11-30 replaced (`Ephemeris/spice/`,
`AOD/`, ...), and no setup moves files (the option `MovePool` is gone): move a product
to its folder yourself, or download it again.

## 4. One documenting toolbox per product

Each product is documented by exactly one toolbox, its owner: section 6 of that toolbox
names the source, the files, their format and the folder. A toolbox that reads
another's product points to the owner's section 6. No setup downloads anything. Four
toolboxes have a download function. It runs only when you call it, takes the absolute
path of the folder to fill as `DataPool` (required), and writes the files exactly as a
download by hand would (section 2): `referenceSystem.downloadData` (EOP, SPICE),
`shLowLevel.downloadData` (shAnalysis: the ITSG and ICGEM series, TN, DDK, GAX, GravIS,
the Love numbers and CSR's mascons into `GravityField/`), `NonGravForces.downloadData`
(NonGravForces' products) and `gracefoReading.downloadL1b` / `gracefoReading.downloadL1a` /
`gracefoReading.downloadItsg` (the GRACE-FO Level-1B and Level-1A archives from ISDC into
`GRACEFO/L1B/RL04/` and `GRACEFO/L1A/RL04/`, and TU Graz's daily orbit products into
`ITSG/operational/<sat>/<product>/<yyyy>/`).

## 5. One setup and one test entry point

Every repository has exactly two entry points in its root, named after the repository:

**`setup_<reponame>.m`** is the only setup. With no arguments it

1. checks the MATLAB release and the toolboxes this one needs (on the path, with a
   minimum version). A missing one is **never fetched or set up from here**: the setup
   stops with an error that names the repository to clone and the `setup_<reponame>.m`
   to run first;
2. puts the toolbox on the path and saves the path (`savepath`), so it is there in
   every later session. `Save=false` writes nothing to disk and lasts for the session;
   CI and the test entry point pass it;
3. builds everything it compiles (MEX gateways) and registers its documentation;
4. prints, for every product the toolbox reads, where to download it, which files, in
   which format, and the folder below a data folder of your choice where they are
   expected, as they are. Given `DataPool=<absolute folder>` it also prints whether
   each product is there. The folder is inspected only: it is not created and not
   stored.

A setup downloads nothing, creates no data folder and stores no data location. Missing
data never make it fail.

**`runTest_<reponame>.m`** is the only test entry point; a developer, `buildtool` and
the CI job call it. `runTest_<reponame>(tier)` runs one of two tiers:

- **`"fast"`** (the default), the development tier: the tests that secure correctness
  on small excerpts committed to the repository. It reads no data folder and no
  network, runs on every pull request, and the whole CI job stays within 5 to 8 minutes.
- **`"deep"`**: the fast tier plus the tests that read the full data (tag `realdata`)
  and the speed tests (tag `speed`). It runs only when you start it. The data folder is
  given as `DataPool=<absolute folder>` or, without it, by `DATAPOOL`. A test whose data
  are absent is filtered as Incomplete, with a message that says which file is missing
  and where it comes from; missing data never fail a test.

It calls `setup_<reponame>('Save', false)`, restores the path it found, and with
`Exit=true` ends a batch MATLAB with the status of the run.

## 6. This toolbox's products

`setup_NonGravForces` downloads nothing. The one NonGravForces unit that downloads is
`NonGravForces.downloadData(<ids>, DataPool=<folder>)`: you call it yourself with the ids of the table
below (or a set: `"models"`, `"standard"`, `"precise"`, `"all"`) and, for the dated products, `Days` and
`Months`; it fetches into these folders of the folder you give (EOP and `de440s.bsp` through
`referenceSystem.downloadData`, the Level-1B days through `gracefoReading.downloadL1b`, their owners'), and
nothing in the toolbox calls it. Before any transfer it prints the plan and the licence of every selected
product; the `academic` ones are fetched only when `AcceptLicences` names them. The report of setup shows
each product's licence too. `setup_NonGravForces('DataPool', <folder>)` prints
the table below with `[ok]` or `[missing]` per product (without `'DataPool'`: every product, with
`<pool>`), and for each missing one where to download it, which files, and the folder below the pool
where they go, as they are, for example:

```
Data (pool E:\DATAPOOL)
  [missing] CelesTrak SW-All.csv space weather (F10.7, Ap, Kp)
            from  https://celestrak.org/SpaceData/SW-All.csv
            file  SW-All.csv
            then  save as it is
            to    E:\DATAPOOL\SpaceWeather\
  [ok]      IGRF-14 coefficients (IAGA V-MOD)   E:\DATAPOOL\IGRF\
```

The authority for every row is `NonGravForces.dataCatalog` (columns `id`, `folder`, `from`, `files`,
`owner`, `licence`; also `afterDownload`, which since 2026-12-01 says "save as it is" for every row but the git
clone of NRLMSISE-00, the pins in `pin`, the files `[ok]` looks for in `probe`, and the
published span in `first`/`last`); `tNgfDataPool/dataPoolDocReference` compares this table with it, row
by row. Folders are below the pool. Licence classes are those `THIRD_PARTY_NOTICES.md` records (`open`,
`academic`, `unstated`, `unreviewed`). `[ok]` means every probe of the row is there; for a dated product
that is "at least one file", not every day or month.

| id | folder | from | files | owner | licence |
|---|---|---|---|---|---|
| `nrlmsise00` | `ModelSources/nrlmsise00/` | `https://git.linta.de/~brodo/nrlmsise-00.git` | `nrlmsise-00.c, nrlmsise-00_data.c, nrlmsise-00.h` | NonGravForces | unstated |
| `nrlmsis21` | `ModelSources/nrlmsis21/` | `https://map.nrl.navy.mil/map/pub/nrl/NRLMSIS/NRLMSIS2.1/nrlmsis2.1.tar.gz` | `nrlmsis2.1.tar.gz` | NonGravForces | academic |
| `hwm14` | `ModelSources/hwm14/` | `https://map.nrl.navy.mil/map/pub/nrl/HWM/HWM14/HWM14_ess224-sup-0002-supinfo/ (dwm07b104i.dat, gd2qd.dat: https://raw.githubusercontent.com/rilma/pyHWM14/115fd958f4d196d6eb89bf6d997b5930355ada98/data/)` | `hwm14.f90, hwm123114.bin, checkhwm14.f90, Check/gfortran.txt, README.txt, dwm07b104i.dat, gd2qd.dat` | NonGravForces | unstated |
| `dtm2020` | `ModelSources/dtm2020/` | `https://raw.githubusercontent.com/swami-h2020-eu/mcm/a488a7c9d030bfbe86e88ab3d28a7ec5589b92e0/ (src/libswamif/, data/)` | `src/libswamif/dtm2020_F107_Kp-subr_MCM.f90, data/DTM_2020_F107_Kp.dat, LICENSE` | NonGravForces | academic |
| `eop` | `EOP/` | `see referenceSystem, docs/DATA_POOL.md section 6` | `finals2000A.all` | referenceSystem | unreviewed |
| `de440` | `SPICE/` | `see referenceSystem, docs/DATA_POOL.md section 6` | `de440s.bsp` | referenceSystem | unreviewed |
| `spaceweather` | `SpaceWeather/` | `https://celestrak.org/SpaceData/SW-All.csv` | `SW-All.csv` | NonGravForces | unreviewed |
| `dst` | `SpaceWeather/Dst/` | `https://wdc.kugi.kyoto-u.ac.jp/dst_final/<yyyymm>/` | `dst<yymm>.for.request` | NonGravForces | unreviewed |
| `f30` | `SpaceWeather/F30/` | `ftp://ftpsedr.cls.fr/pub/previsol/solarflux/observation/` | `radio_flux_adjusted_observation.txt, radio_flux_absolute_observation.txt` | NonGravForces | unreviewed |
| `igrf` | `IGRF/` | `https://www.ngdc.noaa.gov/IAGA/vmod/coeffs/igrf14coeffs.txt` | `igrf14coeffs.txt` | NonGravForces | unreviewed |
| `ceres` | `CERES/EBAF/` | `https://esgf-node.ornl.gov/thredds/fileServer/user_pub_work/obs4MIPs/NASA-LaRC/CERES-EBAF-4-2-1/mon/<variable>/gn/v20260220/` | `<variable>_mon_CERES-EBAF-4-2-1_NASA-GISS_gn_200003-202509.nc for <variable> = rsut, rlut, rsdt` | NonGravForces | open |
| `groops-syn1deg` | `EarthRadiationPressure/` | `https://ftp.tugraz.at/pub/ITSG/groops/data/earthRadiationPressure/` | `CERES_SYN1deg_albedo_climatology.dat, CERES_SYN1deg_longwaveFlux_climatology.dat` | NonGravForces | unreviewed |
| `groops-grid` | `EarthRadiationPressure/` | `https://ftp.tugraz.at/pub/ITSG/groops/data/albedo/` | `earth_ceres_reflectivity_grid2.5.dat, earth_ceres_emissivity_grid2.5.dat` | NonGravForces | unreviewed |
| `itsg` | `ITSG/operational/<sat>/<product>/<yyyy>/` | `https://ftp.tugraz.at/pub/ITSG/satelliteOrbitProducts/operational/<sat>/<product>/<yyyy>/` | `<sat>_<product>_<yyyy-mm-dd>.txt.gz for <sat> = GRACEFO-1, GRACEFO-2 (GRACE-1, GRACE-2 before 2018) and <product> = attitude, nonConservativeForces, reducedDynamicOrbit` | NonGravForces | unreviewed |
| `swarm` | `Swarm/DNSxPOD/<yyyy>/` | `https://vires.services/hapi/data?dataset=SW_OPER_DNS<x>POD_2_&start=<yyyy-mm>-01T00:00:00Z&stop=<next month>-01T00:00:00Z&format=csv&include=header` | `SW_OPER_DNS<x>POD_2_<yyyy-mm>.csv for <x> = A, B, C (the server's reply, saved under this name)` | NonGravForces | open |
| `toleos-champ` | `TOLEOS/CH_OPER_DNS_ACC_2_/<yyyy>/` | `https://vires.services/hapi/data?dataset=CH_OPER_DNS_ACC_2_&start=<yyyy-mm>-01T00:00:00Z&stop=<next month>-01T00:00:00Z&format=csv&include=header` | `CH_OPER_DNS_ACC_2_<yyyy-mm>.csv (the server's reply; in the first and last month clip start and stop to the span)` | NonGravForces | open |
| `toleos-grace` | `TOLEOS/GR_OPER_DNS1ACC_2_/<yyyy>/` | `https://vires.services/hapi/data?dataset=GR_OPER_DNS1ACC_2_&start=<yyyy-mm>-01T00:00:00Z&stop=<next month>-01T00:00:00Z&format=csv&include=header` | `GR_OPER_DNS1ACC_2_<yyyy-mm>.csv (the server's reply; in the first and last month clip start and stop to the span)` | NonGravForces | open |
| `toleos-gracefo` | `TOLEOS/GF_OPER_DNS1ACC_2_/<yyyy>/` | `https://vires.services/hapi/data?dataset=GF_OPER_DNS1ACC_2_&start=<yyyy-mm>-01T00:00:00Z&stop=<next month>-01T00:00:00Z&format=csv&include=header` | `GF_OPER_DNS1ACC_2_<yyyy-mm>.csv (the server's reply; in the first month clip start to the span)` | NonGravForces | open |
| `l1b` | `GRACEFO/L1B/RL04/<yyyy>/` | `see gracefoReading, docs/DATA_POOL.md section 6.1` | `gracefo_1B_<yyyy-mm-dd>_RL04.ascii.noLRI.tgz` | gracefoReading | unreviewed |

**The model sources** (`ModelSources/`) are code, not data, but their licences forbid redistribution,
so they cannot be committed: the user places them in the pool once (owner, 2026-11-30), AS DOWNLOADED
(section 2): NRL's `nrlmsis2.1.tar.gz` stays the tarball, HWM14's `gfortran.txt` stays in its `Check/`
folder, CNES's licence keeps its name `LICENSE`, and DTM2020's files may keep the repository's
`src/libswamif/` and `data/` folders or not. `NonGravForces.buildMex('DataPool', <folder>)` (and
`setup_NonGravForces('DataPool', <folder>)`, which builds) compiles them from there: it finds every
file it needs by name below the model's folder and extracts an archive it finds there into
`<pool>/cache/NonGravForces/ModelSources/<id>/<archive>/` (once per version of the archive; below
`tempdir` when the pool is not writable). Per model it reads the option (`MsisSource`, ...; an absolute
folder), else `<DataPool>/ModelSources/<id>`; nothing else is searched (2.0.0: the variables
`NGF_NRLMSISE00`, `NGF_NRLMSIS21`, `NGF_HWM14`, `NGF_DTM2020` and `NGF_GJTOOLBOX` are no longer read).
The pins in `dataCatalog`'s column `pin` (a git commit, SHA-256 per file) are those every 0.x download
was checked against. A model left out is not built, and a call that needs it refuses with a named error.

**Products another toolbox documents**: `EOP/finals2000A.all` and `SPICE/de440s.bsp` (referenceSystem's
section 6) and the GRACE-FO Level-1B days (gracefoReading's section 6.1). The row points there. The
Level-1B days stay the archives the server serves (`gracefo_1B_<yyyy-mm-dd>_RL04.ascii.noLRI.tgz` in the
year folder); the tools and tutorial 14 take a day's files from `gracefoReading.poolFiles` (gracefoReading
>= 2.2), which extracts them into the pool's cache. An unpacked day folder of the old layout is not read.

**Its tests** run through `runTest_NonGravForces(tier)`, tiers `"fast"` (default) and `"deep"`.
The fast tier reads only the excerpts committed under `data/` (EOP, space weather, Level-1B, ITSG,
Swarm, TOLEOS, CERES, IGRF; `data/*/README.md` names each one's source and cut) and never sees
`DATAPOOL`. It still needs the pool for one thing, the model sources above, which are code: the
entry point builds the MEX gateways with `'DataPool'` (else the folder `DATAPOOL` names) and hands
that folder to the tests as runNgfTests' `'ModelPool'`, which read the models' own oracles beside
the sources (NRLMSISE-00's `DOCUMENTATION`, NRLMSIS 2.1's test tables). The deep tier adds the
timing ratios, the deep studies and the realdata tests (tag `realdata`:
`tNgfEnv/radiationSourcesDe440Reference`, `tNgfIntegration/DynamicsSourceReference`), which read
`SPICE/de440s.bsp` from `DATAPOOL` and are filtered (Incomplete, with instructions) without it. The
entry point runs the setups of the five sibling checkouts below `'DependencyRoot'` with `Save = false`
and puts path, `pathdef.m` and `DATAPOOL` back afterwards. The tools (`tools/dragScaleMonth.m`,
`tools/regressionBaseline.m`, ...) take the pool as `'Pool'` (required) and tutorial 14 as
`NonGravForces.dataPool()`; they read whole months and refuse, naming the file, when it is absent.

**How sections 1, 4 and 5 read here.** `NonGravForces.dataPool` is the optional helper of section 1
(the argument, else `DATAPOOL`; an absolute existing folder; nothing in the toolbox calls it). Every
function takes its folders as absolute paths (`DataPool`, `CacheDir`, the model-source options,
`DependencyRoot`) and a file to write (`Calibration.save`) as an absolute path; a file to read (the
Level-1B readers, `io.spaceWeather`, `io.readHapiDensity`, `io.igrfCoefficients`,
`io.importGroopsGrid`, `io.importCERES`, `env.densityScale`, `geom.AttitudeProvider.fromItsg`,
`app.Calibration.load`, `io.readGNV1B`'s `'Eop'` file) may also be a bare file name on the MATLAB path.
The refusal is `NonGravForces:<unit>:inputPathNotAbsolute`, raised under the calling unit's name, as
every NonGravForces identifier is (`NonGravForces.fail`); `NonGravForces.absolutePath` and
`NonGravForces.filePath` decide it. A required dependency (referenceSystem >= 9.0, gracefoReading >=
4.0) that is absent or too old stops the setup before anything is saved; the optional ones (gjToolbox
>= 0.14 of odeSuite, timeSeriesPreparation >= 3.0, lsqvce >= 9.0, MICE) are reported, and the test
entry point requires them.

### 6.1 What changed in 2.0.0

| Before 2.0.0 | Since 2.0.0 |
|---|---|
| setupNonGravForces | setup_NonGravForces (same options; DataPool absolute; refuses a required dependency missing) |
| ciGate('Tier', t), runNgfTests | runTest_NonGravForces(tier), tiers "fast" and "deep"; runNgfTests stays its engine |
| the pool: argument, DATAPOOL, preference astrobayer/dataPool | nothing looks it up; pass 'DataPool'; NonGravForces.dataPool() is the helper (argument, else DATAPOOL) |
| setupNonGravForces('DataPool', p) wrote the preference | nothing is written; the preference is not read |
| NonGravForces.downloadData without 'DataPool' used the resolved pool | 'DataPool' required, absolute, existing |
| buildMex read NGF_* and the resolved pool | buildMex reads its options and 'DataPool' only |
| the tools' 'Pool' defaulted to the resolved pool | 'Pool' required |
| a relative file name was read from the current folder | refused, unless a bare name on the MATLAB path |
| the deprecated names of 1.1.0 warned | removed (CHANGELOG 2.0.0 lists them) |

### 6.2 What changed in 3.0.0

| Before 3.0.0 | Since 3.0.0 |
|---|---|
| a call with the pool alone, `downloadData('DataPool', p)`, fetched every product (7.6 GB) | nothing is selected by default: `downloadData(<ids or set>, DataPool=p)` |
| the options `'Items'` (ids, with `pool-l1b`, `pool-itsg`, ...) and `'Models'` | the first argument, in `dataCatalog`'s ids (`l1b`, `itsg`, ...) or the sets `models`, `standard`, `precise`, `all` |
| the options `'PoolDays'`, `'PoolMonths'`, `'SwarmMonths'`, `'DensityMonths'` | `Days` and `Months`, one period for every dated product |
| the options `'FetchModels'`, `'FetchData'`, `'FetchKernels'`, `'FetchGroops'`, `'FetchPool'` | `Overwrite` (a present file is kept unless it is true) |
| licences in THIRD_PARTY_NOTICES.md only | printed in the plan and in setup's report; `info.licences`; academic ones need `AcceptLicences` |
| Level-1B fetched by downloadData itself | through `gracefoReading.downloadL1b` (set noLRI), its owner |
| — | `DryRun`; `info.plan` with the megabytes to fetch; `dataCatalog` columns `attribution`, `selection`, `download_MB` |
