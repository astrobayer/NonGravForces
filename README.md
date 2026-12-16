# NonGravForces 3.1.0

Non-gravitational forces, torques and partials for LEO satellites (GRACE-FO reference case; classic GRACE-A/B macro model since N-07). Third concept, designed from scratch after the audits of `SatelliteNonGravToolbox` v1 and `NonGravToolbox` v0.1.1.

## Install

NonGravForces calls five toolboxes by name and expects them as **sibling clones**, next to this repository in one parent folder: `referenceSystem` (>= 9.0) and `gracefoReading` (>= 4.0) (required), `odeSuite` (gjToolbox >= 0.14), `timeSeriesPreparation` (>= 3.0) and `lsqvce` (>= 9.0) (optional for the toolbox; the test entry point needs all five). Every astrobayer toolbox has the same two entry points (since release 2.0): one `setup_<repo>.m` and one `runTest_<repo>.m` in its root. Clone the six repositories from the same GitHub organisation, run each dependency's own setup, then, from the NonGravForces folder:

```matlab
pool = "E:\DATAPOOL";                                   % the data pool: an ABSOLUTE folder, given explicitly
NonGravForces.downloadData("models", DataPool=pool, DryRun=true)   % the four model sources: size and licences, nothing fetched
NonGravForces.downloadData("models", DataPool=pool, AcceptLicences="academic")   % fetch them, once (three are academic-only)
setup_NonGravForces('DataPool', pool)                    % path (saved), dependency check, MEX build, what the pool holds
```

`setup_NonGravForces` saves the MATLAB path (pass `'Save', false` to keep it to this session), refuses when a required dependency is absent or too old (nothing saved then), builds the MEX gateways and prints the data catalogue. It downloads nothing, reads no environment variable and no preference: a pool is given as `'DataPool'`. The four model sources (NRLMSISE-00, NRLMSIS 2.1, HWM14, DTM2020) are not in this repository: their licences forbid redistribution, so you place each once in `<pool>/ModelSources/<id>`, by hand (the URL, the files and the pins are `NonGravForces.dataCatalog`'s; NRLMSISE-00 is a `git clone` at a pinned commit) or with `NonGravForces.downloadData` as above. `setup_NonGravForces('DataPool', pool)` builds the MEX gateways from them (`NonGravForces.buildMex`) and skips, and names, every target whose source is absent. **Without the model sources only `drag.density = "exponential"` (the `fast` preset) and the compiled kernel gateway work**: `msis00` (the `standard` preset), `msis21` (`precise`), `drag.wind = "hwm14"`, `dtm2020` and the native integrator path of `app.DynamicsSource` each refuse with a named error. The `standard` preset also needs a density scale (`'DensityScale'`, from Swarm densities and CLS's F30: `env.densityScale`, `env.densityDriverScale`), which a standard `Model` refuses to run without.

## Tests

```matlab
runTest_NonGravForces("fast", 'DataPool', pool)          % every pull request (the model sources come from the pool)
runTest_NonGravForces("deep", 'DataPool', pool)          % everything, including the tutorials, demos and Monte-Carlo sets
```

`bash mex/test/runCChecks.sh` is the C-side gate and needs no MATLAB; `python3 tools/auditPackage.py` the static one.

## Data

Setup never touches the network; the one unit that does is `NonGravForces.downloadData(<ids>, DataPool=<folder>)`, which you call yourself and which nothing in the toolbox calls. **Every data file lives in the data pool, never in the toolbox**, and you put it there, by hand or with `NonGravForces.downloadData`. **Nothing looks the pool up** (since release 2.0): every function that needs it takes it as an absolute folder (`'DataPool'`; the tools `'Pool'`); `NonGravForces.dataPool()` is the optional helper that returns the folder the `DATAPOOL` environment variable names, for those who keep one pool per machine. A file a function reads is an absolute path or a bare file name on the MATLAB path; a folder or a file it writes is an absolute path (rule 4 of `docs/DATA_POOL.md`). The pool is laid out by product and shared with the other astrobayer toolboxes — `SPICE/` (the DE440 kernel), `EOP/`, `SpaceWeather/`, `IGRF/`, `CERES/EBAF/`, `EarthRadiationPressure/`, `GRACEFO/L1B/RL04/<yyyy>/`, `ModelSources/<id>/`; every file stays as it was downloaded (nothing unpacked, renamed or sorted; the Level-1B days are the server's archives, read through `gracefoReading.poolFiles`). For every product `setup_NonGravForces('DataPool', pool)` prints `[ok]` when it is in the pool and otherwise where it comes from (a URL, or the owning toolbox: referenceSystem for EOP and `de440s.bsp`, gracefoReading for GRACE-FO Level-1B), which files, and the folder below the pool where they go; without `'DataPool'` it prints the same instructions with `<pool>`. `NonGravForces.dataCatalog` returns the same table (its ids are the ones `NonGravForces.downloadData` takes as its first argument; every row carries its licence, which setup and downloadData print), and `docs/DATA_POOL.md` section 6 shows it. `NonGravForces.buildMex` looks for each model source in its option, else `<DataPool>/ModelSources/<id>` (NRL's tarball is extracted into `<pool>/cache/NonGravForces`). Only the committed excerpts under `data/` live in the toolbox, and the fast test tier reads nothing else (and the model sources it builds from). See `THIRD_PARTY_NOTICES.md`.

## Layout

The common layout of every astrobayer toolbox (ci-admin `docs/REPO_LAYOUT.md`):

```
+NonGravForces/        the code
setup_NonGravForces.m  runTest_NonGravForces.m  info.xml
README.md  CHANGELOG.md  HANDOVER.md  CLAUDE.md  LICENSE  THIRD_PARTY_NOTICES.md
docs/                  DATA_POOL.md, USAGE_GUIDE.md, functionlist.csv; src/ (LaTeX, tutorial records)
html/                  Help pages and the published tutorials (generated)
tests/                 the suite; oracles/pyxcheck (independent Python oracles)
examples/              the demos; tutorials/ (fourteen first-time tutorials)
tools/                 auditPackage.py, buildDocs.py and the release tools
mex/                   the C kernel and gateways; test/ (the C-side gate)
data/                  the committed excerpts
```

## Documentation

* Specification and plan: `HANDOVER.md` (single source of truth)
* Theory and implementation: `docs/src/NonGravForces_Theory_and_Implementation.tex` — the source is the deliverable. CI builds the PDF on every run and uploads it as the `theoryDocument` artefact; build it locally with `pdflatex` twice in `docs/src`. No PDF is committed: the one that used to be said "version 0.1.0" for three weeks because nothing compared it with anything (HANDOVER O-38). <!-- versionScan:allow -->
* Help browser: `setup_NonGravForces`, then `doc NonGravForces`
* **Data: `docs/DATA_POOL.md`** — the astrobayer data-pool convention (one root, one folder per product, one owner per product, what a setup does by default) and, in its section 6, every product this toolbox reads: the folder below the pool, where to download it, which files and the licence
* How to use it properly and efficiently: `docs/USAGE_GUIDE.md`
* Release history: `CHANGELOG.md`

## Licence

MIT (see `LICENSE`). The third-party model sources keep their own terms (`THIRD_PARTY_NOTICES.md`, and the `licence` column of `NonGravForces.dataCatalog`).

## Status

Status: 69 catalogued units, all delivered, no stubs left (`tools/auditPackage.py` compares this number with `docs/functionlist.csv`, the authority). All are verified in MATLAB. The tests run through `runTest_NonGravForces(tier)`: `"fast"` (committed data only, every pull request) and `"deep"` (adds the timing ratios, the tutorials, demos and Monte-Carlo studies, and the realdata tests, which read the pool and are filtered without it), the second run by hand. The committed test log is `tests/last_run.txt`, written by the CI runner; its first line names the version and the date of the run it records. `HANDOVER.md` Part A carries the level-by-level record. The toolbox is published via git only.
