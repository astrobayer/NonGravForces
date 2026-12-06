# NonGravForces 1.1.0

Non-gravitational forces, torques and partials for LEO satellites (GRACE-FO reference case; classic GRACE-A/B macro model since N-07). Third concept, designed from scratch after the audits of `SatelliteNonGravToolbox` v1 and `NonGravToolbox` v0.1.1.

* Specification and plan: `HANDOVER.md` (single source of truth)
* Theory and implementation: `doc/src/NonGravForces_Theory_and_Implementation.tex` — the source is the deliverable. CI builds the PDF on every run and uploads it as the `theoryDocument` artefact; build it locally with `pdflatex` twice in `doc/src`. No PDF is committed: the one that used to be said "version 0.1.0" for three weeks because nothing compared it with anything (HANDOVER O-38). <!-- versionScan:allow -->
* Help browser: `setupNonGravForces`, then `doc NonGravForces`
* **Data: `docs/DATA_POOL.md`** — the astrobayer data-pool convention (one root, one folder per product, one owner per product, what a setup does by default) and, in its section 6, every product this toolbox reads: the folder below the pool, where to download it, which files and the licence
* How to use it properly and efficiently: `docs/USAGE_GUIDE.md`
* Release history: `CHANGELOG.md`

## Install

NonGravForces calls five toolboxes by name and expects them as **sibling clones**, next to this repository in one parent folder: `referenceSystem` and `gracefoReading` (required), `odeSuite` (gjToolbox), `timeSeriesPreparation` and `lsqvce` (optional for the toolbox; the fast test tier and `ciGate` need all five). Clone them from the same GitHub organisation, then, from the NonGravForces folder:

```matlab
run('../referenceSystem/setupReferenceSystem.m'); run('../gracefoReading/setupGraceFOReading.m')
run('../odeSuite/gjToolboxSetup.m'); run('../timeSeriesPreparation/setupTimeSeriesPreparation.m')
run('../lsqvce/lsqvce_setup.m')
setenv('DATAPOOL', 'E:\DATAPOOL')   % the data pool, for this session; setx DATAPOOL <folder> (Windows) names it for good
NonGravForces.downloadData('Items', ["nrlmsise00" "nrlmsis21" "hwm14" "dtm2020"])   % the four model sources, once
setupNonGravForces                  % path (SAVED: pass 'Save', false to keep it to this session), MEX build, data catalogue
runNgfTests                         % the fast tier
```

The dependency setups and `setupNonGravForces` save the MATLAB path by default. The four model sources (NRLMSISE-00, NRLMSIS 2.1, HWM14, DTM2020) are not in this repository: their licences forbid redistribution, so you place each once in `<pool>/ModelSources/<id>`, by hand (the URL, the files and the pins are `NonGravForces.dataCatalog`'s; NRLMSISE-00 is a `git clone` at a pinned commit) or with `NonGravForces.downloadData` as above. `setupNonGravForces` builds the MEX gateways from them (`NonGravForces.buildMex`) and skips, and names, every target whose source is absent. **Without the model sources only `drag.density = "exponential"` (the `fast` preset) and the compiled kernel gateway work**: `msis00` (the `standard` preset), `msis21` (`precise`), `drag.wind = "hwm14"`, `dtm2020` and the native integrator path of `app.DynamicsSource` each refuse with a named error. The `standard` preset also needs a density scale (`'DensityScale'`, from Swarm densities and CLS's F30: `env.densityScale`, `env.densityDriverScale`), which a standard `Model` refuses to run without.

## Data pool

Setup never touches the network; the one unit that does is `NonGravForces.downloadData`, which you call yourself and which nothing in the toolbox calls. **Every data file lives in the data pool, never in the toolbox**, and you put it there, by hand or with `NonGravForces.downloadData`: the root is `'DataPool'`, else the `DATAPOOL` environment variable, else the preference `astrobayer/dataPool` (written by a setup given `'DataPool'`); `NonGravForces.dataPool` resolves it. The pool is laid out by product and shared with the other astrobayer toolboxes — `SPICE/` (the DE440 kernel), `EOP/`, `SpaceWeather/`, `IGRF/`, `CERES/EBAF/`, `EarthRadiationPressure/`, `GRACEFO/L1B/RL04/<yyyy>/`, `ModelSources/<id>/`; every file stays as it was downloaded (nothing unpacked, renamed or sorted; the Level-1B days are the server's archives, read through `gracefoReading.poolFiles`). For every product `setupNonGravForces` prints `[ok]` when it is in the pool and otherwise where it comes from (a URL, or the owning toolbox: referenceSystem for EOP and `de440s.bsp`, gracefoReading for GRACE-FO Level-1B), which files, and the folder below the pool where they go; without a pool it prints the same instructions with `<pool>` and how to set `DATAPOOL`. `NonGravForces.dataCatalog` returns the same table (its ids are the ones `NonGravForces.downloadData('Items', ...)` takes), and `docs/DATA_POOL.md` section 6 shows it. `NonGravForces.buildMex` looks for each model source in its option, then the `NGF_*` environment variable (`NGF_NRLMSISE00`, `NGF_NRLMSIS21`, `NGF_HWM14`, `NGF_DTM2020`), then the pool (NRL's tarball is extracted into `<pool>/cache/NonGravForces`). Only the committed excerpts under `data/` live in the toolbox, and the fast test tier reads nothing else. See `THIRD-PARTY-NOTICES.md`.

## Status

Status: 69 catalogued units, all delivered, no stubs left (`auditPackage.py` compares this number with `doc/functionlist.csv`, the authority); two of them are deprecated forwarders, `fetchCatalog` to `dataCatalog` and `io.readSwarmDensity` to `io.readHapiDensity`. All are verified in MATLAB. The tests run in tiers, `runNgfTests('Tier', ...)` and `ciGate('Tier', ...)`: `fast` (committed data only, every pull request), `speed` (slow tests, tutorials, demos) and `realdata` (reads the pool, skips without it), the last two run by hand. The committed test log is `tests/last_run.txt`, written by the CI runner; its first line names the version and the date of the run it records. `HANDOVER.md` Part A carries the level-by-level record. The toolbox is published via git only.

## Licence

MIT (see `LICENSE`). The third-party model sources keep their own terms (`THIRD-PARTY-NOTICES.md`, and the `licence` column of `NonGravForces.dataCatalog`).
