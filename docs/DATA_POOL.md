# The data pool: how and where every toolbox stores its data

Approved 2026-11-28; sections 3 to 5 revised 2026-11-30 after the rollout of
`PLAN_USER_DATA_LEAN_CI.md` (no toolbox setup downloads; the user provides the data).
This text is `docs/DATA_POOL.md` in every toolbox repository, the same in each, followed
by that toolbox's own product table (section 6).

## 1. One root

All data of all toolboxes live below one folder, the **pool**. Each product is stored
once, in one folder, whichever toolbox documents it or reads it.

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

| Folder below the pool | Content | Owner (documents it) | Also read by |
|---|---|---|---|
| `EOP/` | IERS EOP 20 C04, finals2000A | referenceSystem (`downloadData`) | NonGravForces, orbitintegration |
| `SPICE/` | NAIF kernels: de440s, de440, pck, moon, sb441, **gm_de440.tpc, de421.bsp** | referenceSystem (`downloadData`) | NonGravForces, orbitintegration |
| `SpaceWeather/` | SW-All.csv, `Dst/`, `F30/` | NonGravForces | orbitintegration |
| `IGRF/` | IGRF-14 coefficients | NonGravForces | |
| `CERES/EBAF/` | CERES EBAF fluxes | NonGravForces | |
| `EarthRadiationPressure/` | GROOPS Earth-radiation grids | NonGravForces | |
| `GRACEFO/L1B/RL04/<yyyy>/<yyyy-mm-dd>/` | GRACE-FO Level-1B, one folder per day | gracefoReading | timeSeriesPreparation, lgdToolbox, NonGravForces, orbitintegration |
| `GRACEFO/L1A/RL04/<yyyy>/<yyyy-mm-dd>/` | GRACE-FO Level-1A | gracefoReading | timeSeriesPreparation |
| `GRACEFO/LRI1B/AEI_v52/<yyyy-mm>/` | AEI LRI1B | gracefoReading | orbitintegration |
| `GRACE/L1B/JPL/RL02/<yyyy>/<yyyy-mm-dd>/` | GRACE Level-1B (gets a day folder) | gracefoReading | timeSeriesPreparation |
| `AOD1B/<RL06\|RL07>/<yyyy>/` and `AOD1B/RL06/tides/` | 6-hourly AOD1B and its tide set | orbitintegration | |
| `ITSG/operational/<sat>/<product>/<yyyy>/` | TU Graz kinematic and reduced-dynamic orbits, attitude, non-conservative forces | NonGravForces | timeSeriesPreparation, gracefoReading, orbitintegration |
| `Swarm/DNSxPOD/<yyyy>/`, `TOLEOS/<dataset>/<yyyy>/` | thermospheric densities | NonGravForces | orbitintegration |
| `GravityField/` | everything gravity-field: `TN/`, `DDK/`, `static/` (all ICGEM static models), `series/<name>/` (ICGEM and ITSG series), `series/GAX/`, `loveNumbers/`, `mascon/`, `GravIS/` | shAnalysis | lgdToolbox, orbitintegration |
| `Tides/<model>/` | ocean and atmospheric tide models (`graz/<MODEL>`, `desai/`, FES2014b, EOT11a) | orbitintegration | lgdToolbox |
| `ESAESM/` | ESA Earth System Model | by hand (no server) | lgdToolbox, orbitintegration |
| `COSTG/softwareComparison/` | the COST-G benchmark | orbitintegration | |
| `DEM/CopernicusGLO90/` | Copernicus GLO-90 tiles | lgdToolbox | |
| `ETOPO/2022/`, `NaturalEarth/`, `GSHHG/2.3.7/` | relief and coastlines | geoMap | |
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

## 4. One documenting toolbox per product

Each product is documented by exactly one toolbox, its owner: section 6 of that toolbox
names the source, the files and the folder. A toolbox that reads another's product
points to the owner's section 6. No setup downloads anything. The one download function
is `referenceSystem.downloadData`, which you call yourself: with no arguments it
downloads all of referenceSystem's products (EOP, SPICE), or only the products you name.

## 5. What a setup does

With no arguments, every setup:

1. puts the toolbox on the path and saves it (`Save=true`; CI passes `Save=false`);
2. builds everything it compiles (MEX gateways) and registers its documentation;
3. checks the pool. For every product the toolbox reads, it prints whether it is there,
   and for each missing one where to download it, which files, and the folder below the
   pool where they go (and whether to unpack them). Without a pool it prints how to set
   `DATAPOOL`. Missing data never make the setup fail.

The tests that run on every change use only small excerpts committed to the
repository. The tests that read the full data in the pool (tag `realdata`) and the
speed tests (tag `speed`) run only when you start them, and a realdata test skips
when its data are absent.

## 6. This toolbox's products

`setupNonGravForces` downloads nothing (1.0.0). The one NonGravForces unit that downloads is
`NonGravForces.downloadData` (2026-12-01): you call it yourself, it fetches the products below into
these folders (EOP and `de440s.bsp` through `referenceSystem.downloadData`, their owner's), and
nothing in the toolbox calls it. `setupNonGravForces` prints the table below with `[ok]` or
`[missing]` per product (or `[no pool]` and how to set `DATAPOOL`), and for each missing one where to
download it, which files, what to do with them and the folder below the pool where they go, for example:

```
Data (pool E:\DATAPOOL)
  [missing] CelesTrak SW-All.csv space weather (F10.7, Ap, Kp)
            from  https://celestrak.org/SpaceData/SW-All.csv
            file  SW-All.csv
            then  save as it is
            to    E:\DATAPOOL\SpaceWeather\
  [ok]      IGRF-14 coefficients (IAGA V-MOD)   E:\DATAPOOL\IGRF\
```

The authority for every row is `NonGravForces.fetchCatalog` (columns `id`, `folder`, `from`, `files`,
`owner`, `licence`; also `unpack`, the pins in `pin`, the files `[ok]` looks for in `probe`, and the
published span in `first`/`last`); `tNgfDataPool/dataPoolDocReference` compares this table with it, row
by row. Folders are below the pool. Licence classes are those `THIRD-PARTY-NOTICES.md` records (`open`,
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
| `l1b` | `GRACEFO/L1B/RL04/<yyyy>/<yyyy-mm-dd>/` | `see gracefoReading, docs/DATA_POOL.md section 6.1` | `gracefo_1B_<yyyy-mm-dd>_RL04.ascii.noLRI.tgz` | gracefoReading | unreviewed |

**The model sources** (`ModelSources/`) are code, not data, but their licences forbid redistribution,
so they cannot be committed: the user places them in the pool once (owner, 2026-11-30), and
`NonGravForces.buildMex` compiles them from there. Its search order per model is the option
(`MsisSource`, ...), the environment variable (`NGF_NRLMSISE00`, `NGF_NRLMSIS21`, `NGF_HWM14`,
`NGF_DTM2020`), `mex/<id>` when it holds the source (where the 0.x setups put it), then
`<pool>/ModelSources/<id>`. The pins in `fetchCatalog`'s column `pin` (a git commit, SHA-256 per file)
are those every 0.x download was checked against. A model left out is not built, and a call that needs
it refuses with a named error.

**Products another toolbox documents**: `EOP/finals2000A.all` and `SPICE/de440s.bsp` (referenceSystem's
section 6) and the GRACE-FO Level-1B days (gracefoReading's section 6.1). The row points there.

**Its test data**: the tests that run on every change read only the excerpts committed under `data/`
(EOP, space weather, Level-1B, ITSG, Swarm, TOLEOS, CERES, IGRF; `data/*/README.md` names each one's
source and cut) and need nothing in the pool except the model sources above. The realdata tier (tag
`realdata`: `tNgfEnv/radiationSourcesDe440Reference`, `tNgfIntegration/DynamicsSourceReference`) reads
`SPICE/de440s.bsp` and skips without it. The tools (`tools/dragScaleMonth.m`,
`tools/regressionBaseline.m`, ...) and tutorial 14 read whole months from the pool and refuse, naming
the file, when it is absent.

**The pool root**: `NonGravForces.dataPool` resolves it in the order of section 1. NonGravForces had
no preference of its own; its one old name, `READING_DATA_POOL`, is no longer read (removed after
1.0.0, O-65). `setupNonGravForces('DataPool', p)` writes
`astrobayer/dataPool` (unless `'Save', false`). No old folder of this toolbox moves: everything it
reads has been in its product folder since 2026-11-08, so it has no `MovePool` option.
