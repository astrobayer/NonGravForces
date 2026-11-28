# The data pool: how and where every toolbox stores its data

The astrobayer data-pool convention, approved by the owner on 2026-11-28 (when the toolbox installer
was deprecated). Sections 1-5 are the convention, copied verbatim and the same in every toolbox
repository; section 6 is NonGravForces' own. Where this file and the code disagree, the code's
authorities win (`NonGravForces.dataPool` for the root, `NonGravForces.fetchCatalog` for the
products), and `tests/tNgfDataPool.m` compares section 6 with the catalogue.

## 1. One root

All data of all toolboxes live below one folder, the **pool**. Each product is stored
once, in one folder, whichever toolbox fetched it or reads it.

Every toolbox resolves the pool the same way, in this order:

1. the `DataPool` argument of the call or setup, if given;
2. the environment variable **`DATAPOOL`**;
3. the MATLAB preference **`astrobayer/dataPool`**, which every setup writes when it is
   given `DataPool`;
4. otherwise an error with an identifier, saying how to set it.

`READING_DATA_POOL`, `ORBITINTEGRATION_DATAPOOL`, the hard-coded `E:\DATAPOOL` and the
per-toolbox preferences (`referenceSystem/dataFolder`, `shAnalysis/dataFolder`,
`geoMap/DataFolder`) are read for one release as fallbacks, with a warning naming the
replacement, and then removed.

Set the pool once, either with a system environment variable (Windows:
`setx DATAPOOL E:\DATAPOOL`) or by passing `DataPool=...` to any one setup.

## 2. One folder per product

A product folder is named after the **product**, never after a toolbox. Inside it, a
time series is split by release, then year, then day or month where it has them:

    <pool>/<Mission or source>/<Product>/<Release>/<yyyy>/[<yyyy-mm-dd> | <yyyy-mm>]/

Upstream file names are kept unchanged. Compressed files stay compressed when the
readers can read them (`.gz`); archives (`.tgz`, `.zip`) are unpacked into the folder
of their day or product, and the archive is not kept.

## 3. The product folders

| Folder below the pool | Content | Owner (fetches it) | Also read by |
|---|---|---|---|
| `EOP/` | IERS EOP 20 C04, finals2000A | referenceSystem (`downloadEop`) | NonGravForces, orbitintegration |
| `SPICE/` | NAIF kernels: de440s, de440, pck, moon, sb441, **gm_de440.tpc, de421.bsp** | referenceSystem (`downloadKernels`) | NonGravForces, orbitintegration |
| `SpaceWeather/` | SW-All.csv, `Dst/`, `F30/` | NonGravForces | orbitintegration |
| `IGRF/` | IGRF-14 coefficients | NonGravForces | |
| `CERES/EBAF/` | CERES EBAF fluxes | NonGravForces | |
| `EarthRadiationPressure/` | GROOPS Earth-radiation grids | NonGravForces | |
| `GRACEFO/L1B/RL04/<yyyy>/<yyyy-mm-dd>/` | GRACE-FO Level-1B, one folder per day | gracefoReading (`fetchL1b`, new) | timeSeriesPreparation, lgdToolbox, NonGravForces, orbitintegration |
| `GRACEFO/L1A/RL04/<yyyy>/<yyyy-mm-dd>/` | GRACE-FO Level-1A | gracefoReading | timeSeriesPreparation |
| `GRACEFO/LRI1B/AEI_v52/<yyyy-mm>/` | AEI LRI1B | gracefoReading | orbitintegration |
| `GRACE/L1B/JPL/RL02/<yyyy>/<yyyy-mm-dd>/` | GRACE Level-1B (gets a day folder) | gracefoReading | timeSeriesPreparation |
| `AOD1B/<RL06\|RL07>/<yyyy>/` and `AOD1B/RL06/tides/` | 6-hourly AOD1B and its tide set | orbitintegration | |
| `ITSG/operational/<sat>/<product>/<yyyy>/` | TU Graz kinematic and reduced-dynamic orbits, attitude, non-conservative forces | NonGravForces | timeSeriesPreparation, gracefoReading, orbitintegration |
| `Swarm/DNSxPOD/<yyyy>/`, `TOLEOS/<dataset>/<yyyy>/` | thermospheric densities | NonGravForces | orbitintegration |
| `GravityField/` | everything gravity-field: `TN/`, `DDK/`, `static/` (all ICGEM static models), `series/<name>/` (ICGEM and ITSG series), `series/GAX/`, `loveNumbers/`, `mascon/`, `GravIS/` | shAnalysis (`fetch*`) | lgdToolbox, orbitintegration |
| `Tides/<model>/` | ocean and atmospheric tide models (`graz/<MODEL>`, `desai/`, FES2014b, EOT11a) | orbitintegration | lgdToolbox |
| `ESAESM/` | ESA Earth System Model | by hand (no server) | lgdToolbox, orbitintegration |
| `COSTG/softwareComparison/` | the COST-G benchmark | orbitintegration | |
| `DEM/CopernicusGLO90/` | Copernicus GLO-90 tiles | lgdToolbox | |
| `ETOPO/2022/`, `NaturalEarth/`, `GSHHG/2.3.7/` | relief and coastlines | geoMap (new fetch) | |
| `Fixtures/<toolbox>/` | test files that are not a public product (excerpts, a private repository's fixture tag) | that toolbox | |
| `cache/<toolbox>/` | derived files, safe to delete | that toolbox | |

Changes this makes to today's folders:
- `Ephemeris/spice/` becomes `SPICE/`.
- `GravityStatic/icgem/` and `GravityTimeVariable/icgem/` become `GravityField/static/` and `GravityField/series/`.
- `AOD/` becomes `AOD1B/`.
- `<sat>/<product>/<yyyy>/` at the pool root becomes `ITSG/operational/<sat>/<product>/<yyyy>/`.
- `RawData/tests/realdata/` is dissolved: each file moves into its product folder (Level-1B days, ITSG files).
- geoMap's `<pool>/geoMap/` becomes `ETOPO/`, `NaturalEarth/` and `GSHHG/`.
- shAnalysis' `tests/test_data/` in the repository becomes `Fixtures/shAnalysis/`.

Each toolbox reads the old folder for one release as a fallback, and a setup offers to
move the files (`MovePool=true`, never by default).

## 4. One owner per product

Each product has exactly one owner, the toolbox whose function fetches it. A toolbox
that needs another toolbox's product calls the owner's fetch function, and only when it
already depends on the owner. It never has a second download of its own. NonGravForces'
own finals2000A download (from datacenter.iers.org) goes, for example, and it calls
`referenceSystem.downloadEop`.

## 5. What a setup does by default

With no arguments, every setup:

1. puts the toolbox on the path and saves it (`Save=true`);
2. builds everything it compiles (MEX gateways) and registers its documentation;
3. fetches every model source it compiles;
4. downloads its **test data** into the product folders, from its
   `tests/data/SOURCES.json` (URL, files, size, SHA-256, licence), skipping files
   already there with the recorded digest;
5. downloads its **bulk data**: every product it owns, at the extent its catalogue
   declares as its default (for an open-ended series, the reference days or months the
   catalogue names, not the whole mission);
6. prints what it did and what it skipped.

Every step has an option to turn it off (`Fetch="none"`, `TestData=false`,
`Build="never"`, ...). A step that downloads asks nothing, but it states the size
before it starts and refuses when the pool is not set.

## 6. This toolbox's products

NonGravForces is the owner of `SpaceWeather/` (with `Dst/` and `F30/`), `IGRF/`, `CERES/EBAF/`,
`EarthRadiationPressure/`, `ITSG/operational/`, `Swarm/DNSxPOD/` and `TOLEOS/`. It writes into two
products of other toolboxes, each through its owner where the owner offers a fetch:

- `EOP/finals2000A.all` and `SPICE/de440s.bsp` belong to referenceSystem, a required dependency, and
  are fetched through `referenceSystem.downloadEop("finals2000A")` and
  `referenceSystem.downloadKernels` (into a scratch folder; this setup checks the content, the SHA-256
  pin for the kernel, and only then moves the file into the pool). NonGravForces' own finals2000A
  download from datacenter.iers.org is gone (0.22.0).
- `GRACEFO/L1B/RL04/<yyyy>/<yyyy-mm-dd>/` belongs to gracefoReading, which has **no fetch function on
  its `main` yet** (`gracefoReading.fetchL1b` is planned). Until it has one, `setupNonGravForces`
  keeps its own fetch of the Level-1B day archives from GFZ's ISDC, into exactly that folder, and the
  catalogue's `fetcher` column says so. When `fetchL1b` exists, this fetch goes.

The authority for every row below is `NonGravForces.fetchCatalog` (columns `id`, `folder`, `owner`,
`fetcher`, `source`, `download_MB`, `unit`, `licence`); `tNgfDataPool/dataPoolDocReference` compares
this table with it, row by row. Folders are below the pool, except the four model sources, which are
compiled into the toolbox's MEX and live in its `mex/` folder (they are code, not data).
"Default" is the count `setupNonGravForces` fetches with no arguments (the catalogue's default extent:
the reference days 2008-01-01 and 2020-01-01..03, `PoolMonths` and `SwarmMonths` 2020-01,
`DensityMonths` 2008-01 and 2020-01). Licence classes are those `THIRD-PARTY-NOTICES.md` records
(`open`, `academic`, `unstated`, `unreviewed`).

| id | folder | owner | fetcher | host | size | licence |
|---|---|---|---|---|---|---|
| `nrlmsise00` | `mex/nrlmsise00` | NonGravForces | `setupNonGravForces` | git.linta.de | 0.3 MB per git clone; default 1 (0.3 MB) | unstated |
| `nrlmsis21` | `mex/nrlmsis21` | NonGravForces | `setupNonGravForces` | map.nrl.navy.mil | 0.3 MB per tarball; default 1 (0.3 MB) | academic |
| `hwm14` | `mex/hwm14` | NonGravForces | `setupNonGravForces` | map.nrl.navy.mil | 0.3 MB per 7 files; default 1 (0.3 MB) | unstated |
| `dtm2020` | `mex/dtm2020` | NonGravForces | `setupNonGravForces` | raw.githubusercontent.com | 1 MB per 3 files; default 1 (1.0 MB) | academic |
| `eop` | `EOP` | referenceSystem | `referenceSystem.downloadEop` | maia.usno.navy.mil | 3.8 MB per file; default 1 (3.8 MB) | unreviewed |
| `spaceweather` | `SpaceWeather` | NonGravForces | `setupNonGravForces` | celestrak.org | 2.9 MB per file; default 1 (2.9 MB) | unreviewed |
| `igrf` | `IGRF` | NonGravForces | `setupNonGravForces` | www.ngdc.noaa.gov | 0.04 MB per file; default 1 (0.04 MB) | unreviewed |
| `l1b-reference` | `GRACEFO/L1B/RL04/2020/2020-01-01` | gracefoReading | `setupNonGravForces (until gracefoReading.fetchL1b exists)` | isdc-data.gfz.de | 147 MB per day archive; default 1 (147 MB) | unreviewed |
| `ceres` | `CERES/EBAF` | NonGravForces | `setupNonGravForces` | esgf-node.ornl.gov | 21.7 MB per file; default 3 (65.1 MB) | open |
| `de440` | `SPICE` | referenceSystem | `referenceSystem.downloadKernels` | naif.jpl.nasa.gov | 32.7 MB per file; default 1 (32.7 MB) | unreviewed |
| `groops-syn1deg` | `EarthRadiationPressure` | NonGravForces | `setupNonGravForces` | ftp.tugraz.at | 1250.9 MB per file; default 2 (2501.8 MB) | unreviewed |
| `groops-grid` | `EarthRadiationPressure` | NonGravForces | `setupNonGravForces` | ftp.tugraz.at | 1.1 MB per file; default 2 (2.2 MB) | unreviewed |
| `dst` | `SpaceWeather/Dst` | NonGravForces | `setupNonGravForces` | wdc.kugi.kyoto-u.ac.jp | 0.03 MB per month; default 4 (0.1 MB) | unreviewed |
| `f30` | `SpaceWeather/F30` | NonGravForces | `setupNonGravForces` | ftpsedr.cls.fr | 1 MB per file; default 2 (2 MB) | unreviewed |
| `itsg` | `ITSG/operational/<sat>/<product>/<yyyy>` | NonGravForces | `setupNonGravForces` | ftp.tugraz.at | 0.48 MB per file; default 24 (11.5 MB) | unreviewed |
| `swarm` | `Swarm/DNSxPOD/<yyyy>` | NonGravForces | `setupNonGravForces` | vires.services | 13.3 MB per file; default 3 (39.9 MB) | open |
| `toleos` | `TOLEOS/<dataset>/<yyyy>` | NonGravForces | `setupNonGravForces` | vires.services | 39.9 MB per file; default 3 (119.7 MB) | open |
| `pool-l1b` | `GRACEFO/L1B/RL04/<yyyy>/<yyyy-mm-dd>` | gracefoReading | `setupNonGravForces (until gracefoReading.fetchL1b exists)` | isdc-data.gfz.de | 150 MB per day archive; default 31 (4650 MB) | unreviewed |
| `pool-spaceweather` | `SpaceWeather` | NonGravForces | `setupNonGravForces` | celestrak.org | 2.9 MB per file; default 1 (2.9 MB) | unreviewed |
| `pool-eop` | `EOP` | referenceSystem | `referenceSystem.downloadEop` | maia.usno.navy.mil | 3.8 MB per file; default 1 (3.8 MB) | unreviewed |

**The default installation downloads up to 7587 MB (7.4 GiB)**, which `setupNonGravForces` prints
before its first download: 4650 MB are the 31 GRACE-FO Level-1B days of 2020-01 and 2502 MB the two
GROOPS SYN1deg climatologies. Files already in the pool are not fetched again. `eop` and `pool-eop`
are the same file (the second is the coverage check of a month run), so one of the two 3.8 MB is never
downloaded. To fetch less: `'PoolMonths', strings(1, 0)` (no Level-1B month), `'FetchGroops', "never"`,
or `'Items', [...]` for a selection of ids.

**Products it reads but does not fetch**: none outside the table. The committed excerpts under
`data/` (EOP, space weather, Level-1B, ITSG, Swarm, TOLEOS, CERES, IGRF) are the tests' oracles; they
are repository files, not pool products, and are never downloaded.

**Its test data**: the suite reads only the committed excerpts plus one pool file,
`SPICE/de440s.bsp` (`tNgfEnv`, `tNgfIntegration`), which `FetchKernels` fetches through
referenceSystem. This toolbox has no `tests/data/SOURCES.json` (convention section 5, step 4): it has
no test file that is not either committed or the kernel above.

**The pool root**: `NonGravForces.dataPool` resolves it in the order of section 1. NonGravForces had
no preference of its own; its one old name, `READING_DATA_POOL`, is read in 0.22.x with the warning
`NonGravForces:dataPool:deprecatedFallback` and removed after it. `setupNonGravForces('DataPool', p)`
writes `astrobayer/dataPool` (unless `'Save', false`). No old folder of this toolbox moves:
everything it writes has been in its product folder since 2026-11-08, so it has no `MovePool` option.
