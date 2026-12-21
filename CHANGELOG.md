# Changelog

The release history of NonGravForces, newest first. `HANDOVER.md` Part I holds the full record (rulings,
measurements, run ids); this file says what changed for a user. Versions follow astrobayer/ci-actions
`VERSIONING.md`: MAJOR a breaking interface, MINOR added functionality, PATCH a fix.

## 5.1.0 (2026-12-21, MINOR)

- Messaging through the common logbook (ci-admin `docs/OPTIONS_STANDARD.md` R8): every message goes
  through `NonGravForces.internal.logbook`, carried word for word with `tests/tLogbook.m` and
  `tests/tOptionsConformance.m` 1.3.0. `dependencyReport`, `downloadData`, `setup_NonGravForces` and
  `runTest_NonGravForces` take `FileID` (default -1, none) and `ShowOnScreen` (default true). Nothing
  changes for a caller who gives neither.

## 5.0.2 (2026-12-19, PATCH)

- The common entry helper `optionsEntry` 1.3.0 (ci-admin #69): a call that gives only small
  name-value pairs, or only a stamped options struct, is answered from a memo of what the
  engine returned for the same input. No result changes.

## 5.0.1 (2026-12-19, PATCH)

- **One entry helper.** `app.calibrate`, `app.fitCalibration` and `app.perRevolution` take their options
  through `NonGravForces.internal.optionsEntry`, like every other function; the second helper
  `app/private/callArguments` is gone. The 3.x shorthands (`'Fit', {name, value, ...}` and a law given
  as `'Noise'`) keep their meaning. No result changes.

## 5.0.0 (2026-12-19, MAJOR)

- **Every public function with name-value options takes them through the common options engine**
  (ci-admin `docs/OPTIONS_STANDARD.md`). 50 more functions have a target of their name in
  `NonGravForces.optionSet`: the `app`, `env`, `geom`, `io` and `sensor` layers, `Model` and its methods,
  `downloadData` and the package helpers. Names are exact and case-sensitive; a wrong value raises
  `NonGravForces:options:<kind>` instead of MATLAB's validator identifiers. Data passed by name (drivers,
  EOP, space weather, ephemerides, CERES grids, orbits, epochs, handles) are passed as before.
- The eight `+kernel` functions keep their arguments blocks: they are per-epoch kernels
  (`tests/optionsExempt.txt`).
- The common engine 1.3.3, its entry helper `NonGravForces.internal.optionsEntry` and the carried
  `tests/tOptionsConformance.m`.

## 4.0.1 (2026-12-18, PATCH)

- **A preset is no longer lost for a family whose options a STRUCT gives in part.**
  `NonGravForces.optionSet("model", struct('Preset', "fast", 'Drag', struct('Cd', 2.4)))` returned the
  STANDARD values for the rest of `Drag` (`Drag.Density "msis00"`, `Drag.Gsi "sentman"`,
  `Drag.DensityScale "combined"`) under the label "fast": the options engine 1.1.0 took a given sub-struct
  in place of the preset's part of that family instead of over it. The name-value form
  (`"Preset", "fast", "Drag.Cd", 2.4`) was always right, and it is the only form the toolbox, its tests,
  its tutorials and routeB use, so no result of 4.0.0 is affected. Fixed in the engine (1.1.1: precedence
  per option at every depth), carried here word for word and re-pinned; `tNgfCore/optionSetPresetsContract`
  now checks the struct form against the name-value form for every preset. Found while moving
  orbitintegration's options onto the engine (its model mode passes a nested struct of overrides).

## 4.0.0 (2026-12-17, MAJOR)

- **The class `NonGravForces.Options` is removed; the options of a Model are a plain struct from
  `NonGravForces.optionSet("model", ...)`** (owner: "We go for 3. If we touch it, we do it comprehensively",
  then "Remove the class", "Switch to the engine's" identifiers, "Separate function"). The toolbox now
  carries the common options engine of the astrobayer toolboxes (`+NonGravForces/private/optionsEngine.m`,
  word for word as in gracefoReading and routeB, its SHA-256 pinned by `tests/tOptionsEngine.m`) and ONE
  schema, `private/optionsSchemas.m`, that holds every option's name, default, class, range, admitted values,
  the rules across options and the presets. What changes for a caller:

  | 3.x | 4.0.0 |
  |---|---|
  | `NonGravForces.Options("precise")` | `NonGravForces.optionSet("model", "Preset", "precise")` |
  | `NonGravForces.Options("fast", "drag.wind", "hwm14")` | `NonGravForces.optionSet("model", "Preset", "fast", "Drag.Wind", "hwm14")` |
  | `opt.set("drag.cd", 2.4)` | `NonGravForces.optionSet("model", opt, "Drag.Cd", 2.4)` |
  | `opt.toStruct()` | `opt` (it is a struct, with its stamp `opt.meta`) |
  | `opt.drag.density`, `opt.preset` | `opt.Drag.Density`, `opt.Preset` |

- Option names are UpperCamelCase (`Drag.Density`, `Srp.Tsi`, `Thermal.InternalPower_W`). The names of 3.x
  (`"drag.density"`) are accepted as NAME-VALUE names and struct fields through 4.x, with the warning
  `NonGravForces:options:deprecatedName`.
- The three presets are unchanged, value by value (`tNgfCore/optionSetPresetsContract` pins them against the
  table of 3.1.0). `"Preset"` starts an option set; beside a completed one it is refused
  (`NonGravForces:options:badCall`), because it would relabel values it does not change.
- Identifiers: `NonGravForces:Options:inputPreset / inputField / inputValue` are gone; the engine raises
  `NonGravForces:options:unknownPreset`, `:unknownName` (with a "did you mean"), `:notAllowed`, `:badRange`,
  `:badType`, `:badSize`, `:badCall`, and reports EVERY problem of a call in one error. What an option set
  contradicts in itself (alpha beside a non-fixed accommodation, maxwell without a specular fraction,
  walker2014 without a surface mass, the flow-shadow table beside the ray cast) is refused when the set is
  completed, as `NonGravForces:options:rule`; until 3.1.0 `Model` refused it as
  `NonGravForces:Model:inputOptions`, which now covers only what needs the macro model or the density scale.
- `NonGravForces.Model(macro, options)` takes the struct, complete or not, and completes and checks it; an
  empty struct is the standard preset. `Model.options` is that struct. `env.radiationSources` takes it too.
- **The calibration units and the Level-1B readers take their options through the same engine.** Targets
  `"fitCalibration"`, `"calibrate"`, `"perRevolution"` (the CHOICES of `app.fitCalibration`, `app.calibrate`,
  `app.perRevolution`), `"readL1B"` (readACC1B, readSCA1B, readTHR1B, readMAS1B, readMAG1B, readIMU1B) and
  `"readGNV1B"`. Each unit takes name-value pairs as before, one struct first after the positional
  arguments, or a struct with pairs over it; defaults are unchanged. What a unit takes as DATA stays a
  name-value argument (`Regressors`, `NoiseLaw`, `Orbit`, `Attitude`, `Config`, `QualFlags`, `Thrusters`,
  `Effects`, `Eop`). Breaking in this: option names are exact (no abbreviation, case-sensitive); a wrong
  value raises `NonGravForces:options:*` instead of MATLAB's validator identifiers
  (`MATLAB:validators:mustBeMember`, ...), every problem of the call in one error.
  `calibrate` and `perRevolution` carry the fit's options as the sub-options `Fit` (`"Fit.NBoot", 0`);
  `'Fit', {name, value, ...}` is still taken. `fitCalibration` gains `'Noise', "law"` with the data argument
  `'NoiseLaw'`; `'Noise', <lsqvce.Noise>` is still taken. `tools/audit_args.py` now compares each of these
  units' help table with its schema.
- New: `NonGravForces.optionSet("model", "-doc")` (the table of every option), `"-save"` / `"-load"` (JSON),
  and `opt.meta.hash`, a SHA-256 of the content. `provenance.optionHash` of a Model differs from 3.1.0's
  for the same choices (the hashed struct has other field names).

Release measurements on the CI runner, committed to the release branch before the merge: the regression
baseline PASSED at 4.0.0 (run 50155077763; every sigma as at 3.1.0: C S_xx 0.003, S_zz 0.220, worst bias
0.187 sigma; D 0.004 / 0.090 / 0.194); benchmark at 4.0.0
(run 50155047366) standard 19.5 / 3.53 / 0.649 ms per epoch at K = 1 / 10 / 100, fast 8.79 / 1.43 / 0.127,
native 0.997 ms (`tools/benchmark_reference.csv`); the option struct costs nothing per epoch against 3.1.0
(18.8 / 4.18 / 0.708, fast 8.68 / 1.38 / 0.122, native 0.981).

## 3.1.0 (2026-12-16, MINOR)

- The native evaluator (`buildMex` target `rhs`) no longer needs the academic-only model sources: it links
  NRLMSIS 2.1 and HWM14 only when their sources are on disk and is otherwise built without them
  (`NGF_RHS_NO_MSIS21`, `NGF_RHS_NO_HWM14`), reported in the new report field `.withoutModels` and in
  `.message`. Until now the whole target was skipped when either was absent. Such a build refuses
  `drag.density` "msis21" and `drag.wind` "hwm14" when a context is created
  (`NonGravForces:rhsGateway:depModelLeftOut`) and evaluates every other Model, the standard preset among
  them, bitwise as the full build. The gateway answers `rhsGateway('models')`. New `buildMex` option
  `'OutputFolder'` (one named target into a folder of the caller's; `buildMex:inputOutputFolder` with
  "all"). `app.DynamicsSource` gains the hidden `nativeSetup()` for tests of such a variant.

Release measurements on the CI runner, committed to the release branch before the merge and therefore in
v3.1.0: the regression baseline PASSED at 3.1.0 (every sigma as at 3.0.0); benchmark standard 18.8 / 4.18 /
0.708 ms per epoch at K = 1 / 10 / 100, fast 8.68 / 1.38 / 0.122, native 0.981 ms
(`tools/benchmark_reference.csv`).

## 3.0.1 (2026-12-16, PATCH)

- HWM14 (`hwm14`) reclassified from `unstated` to `academic` (non-commercial). Its code is published as
  Software S1 of Drob et al. (2015), Earth and Space Science 2, 301, an article under CC BY-NC-ND
  (non-commercial, no modification, cite it); the package itself states no licence. `downloadData` now
  refuses `hwm14` unless `AcceptLicences` names it or `"academic"`, as for `nrlmsis21` and `dtm2020`, and
  shows the article as the credit owed. A call that fetched the model sources with
  `AcceptLicences=["nrlmsis21" "dtm2020"]` is now refused: pass `"academic"` or add `"hwm14"`. Released as a
  PATCH (owner): a licence correction, not a new interface.
- `dataCatalog` help: `download_MB` is the size of one download item, not the product's total.

Release measurements on the CI runner, made on the release branch but committed after the merge and
therefore not in v3.0.1: the regression baseline PASSED at 3.0.1 (every sigma as at 3.0.0); benchmark
standard 20.6 / 3.56 / 0.694 ms per epoch at K = 1 / 10 / 100, fast 8.54 / 1.37 / 0.124, native 0.969 ms
(`tools/benchmark_reference.csv`).

## 3.0.0 (2026-12-16, MAJOR)

`NonGravForces.downloadData` redesigned (owner: "It is confusing to use ... Ensure that a user is informed
about licenses in use"). Calls of 2.x fail: the old options are unknown names.

- **What to fetch is the first argument**, in `NonGravForces.dataCatalog`'s ids (`l1b`, `itsg`, `swarm`, ...)
  or a set: `"models"` (the four model sources), `"standard"` and `"precise"` (what each preset reads),
  `"all"`. Nothing is selected by default; 2.x fetched everything (7.6 GB) when called with the pool alone.
- **`Days` and `Months`** replace `PoolDays`, `PoolMonths`, `SwarmMonths` and `DensityMonths`: one period
  for every dated product ("yyyy-mm-dd", "yyyy-mm", "a..b", "all"); each product keeps the dates inside
  its own span and the plan counts the rest. A dated product without a period, or named by id with no date
  in its span, is refused before anything is fetched.
- **`Overwrite`** replaces `FetchModels`, `FetchData`, `FetchKernels`, `FetchGroops` and `FetchPool`;
  `Items` and `Models` are gone.
- **Licences.** Before any transfer it prints the plan (items, present, megabytes) and, per product, the
  licence class, the terms and the credit a publication owes; `info.licences` returns them. The
  academic-only NRLMSIS 2.1 and DTM2020 are refused (`NonGravForces:downloadData:inputLicence`) unless
  `AcceptLicences` names them (or `"academic"`). `DryRun=true` shows the plan and fetches nothing.
- **Level-1B through its owner**: `gracefoReading.downloadL1b` (set noLRI); `Transport` is passed on to it.
- `NonGravForces.dataCatalog` gains the columns `attribution`, `selection` ("none", "day", "month") and
  `download_MB`; setup's data report prints a licence line under every product.
- New error identifiers: `inputProducts`, `inputSpanMissing`, `inputAcceptLicences`, `inputLicence`,
  `inputTransport`. The hints of `io.importCERES`, `io.importGroopsGrid` and `buildMex` name the new call
  (those of importCERES and importGroopsGrid lacked the required `DataPool` and could not have worked).

Release measurements on the CI runner, made after the tag and therefore not in v3.0.0: the regression
baseline PASSED at 3.0.0 (every sigma as at 1.1.0); benchmark standard 23.6 / 3.52 / 0.703 ms per epoch at
K = 1 / 10 / 100, fast 8.45 / 1.37 / 0.124 (`tools/benchmark_reference.csv`).

## 2.0.1 (2026-12-12, PATCH)

The file layout every astrobayer toolbox shares (ci-admin `docs/REPO_LAYOUT.md`). No function, option
or error identifier changes.

- `doc/html` is `html` (`info.xml`), `doc/src` is `docs/src`, `doc/functionlist.csv` is
  `docs/functionlist.csv`.
- `demos/` is `examples/`, `tutorials/` is `examples/tutorials/` (both on the path after the setup).
- The Python oracles `tools/pyxcheck` are in `tests/oracles/pyxcheck`; `auditPackage.py` is in `tools/`.
- `THIRD-PARTY-NOTICES.md` is `THIRD_PARTY_NOTICES.md`.
- `NonGravForces.buildMex` finds odeSuite's `gj_native.h` in both odeSuite layouts: `mex/` beside
  `+gjToolbox` (odeSuite 0.14.2, the same layout change) and `csrc/` (up to 0.14.1).
- The README opens with Install, Tests, Data, Layout, Documentation and Licence.

## 2.0.0 (2026-12-11, MAJOR)

One setup, one test entry point, absolute paths: the convention every astrobayer toolbox follows
(`docs/DATA_POOL.md` sections 1-5, the common text; ci-admin `docs/SETUP_TEST_DATA.md`, CI_GUIDE D-28).

- **`setup_NonGravForces`** replaces `setupNonGravForces` (same options `'Verbose'`, `'Save'`, `'Build'`,
  `'DataPool'`). It puts the toolbox root, `tools/`, `demos/` and `tutorials/` on the path (not `tests/`),
  checks the dependencies and REFUSES when referenceSystem (>= 9.0) or gracefoReading (>= 4.0) is absent or
  too old, before anything is saved; saves the path; builds the MEX gateways from
  `<DataPool>/ModelSources/<id>`; prints the data catalogue. It reads and writes no preference: the
  `'DataPool'` it is given is no longer written into `astrobayer/dataPool`.
- **`runTest_NonGravForces(tier)`** replaces `ciGate`; tiers `"fast"` (default, every pull request) and
  `"deep"` (everything). It runs the five dependencies' own setups (`setup_<repo>`, `Save = false`) from the
  sibling checkouts, builds the gateways with `'DataPool'` (else the folder `DATAPOOL` names), hides
  `DATAPOOL` from the fast tier (also on the parallel workers) and hands it to the deep tier, judges, and
  puts path, `pathdef.m` and `DATAPOOL` back. `'Exit', true` for `matlab -batch`. `runNgfTests` stays its
  engine (new `'ModelPool'`: the folder of the model sources, for the models' own oracles). A realdata test
  whose pool file is absent is incomplete, never red, in every tier.
- **Nothing looks a data folder up.** `NonGravForces.dataPool` is an optional helper (the argument, else
  `DATAPOOL`; an absolute existing folder; `'Remember'` and `'Preference'` removed) that no toolbox function
  calls. `NonGravForces.downloadData` requires `'DataPool'`; `NonGravForces.buildMex` reads its options and
  `'DataPool'` only (the variables `NGF_NRLMSISE00`, `NGF_NRLMSIS21`, `NGF_HWM14`, `NGF_DTM2020` and
  `NGF_GJTOOLBOX` are no longer read); `NonGravForces.dataCatalog`'s `'DataPool'` must be absolute; the tools
  (`regressionBaseline`, `dragScaleMonth`, `alignmentMonth`, `heatCapacityFit`, `dayDiagnosis`,
  `densityDriverFit`) require `'Pool'`.
- **Absolute paths** (new units `NonGravForces.absolutePath` and `NonGravForces.filePath`): a folder and a
  file a function writes are absolute paths (`CacheDir`, the model-source options, `Calibration.save`); a
  file a function reads is an absolute path or a bare file name on the MATLAB path (the Level-1B readers,
  `io.spaceWeather`, `io.readHapiDensity`, `io.igrfCoefficients`, `io.importGroopsGrid`, `io.importCERES`,
  `env.densityScale`, `geom.AttitudeProvider.fromItsg`, `app.Calibration.load`, `io.readGNV1B`'s `'Eop'`
  file). Anything else raises `NonGravForces:<unit>:inputPathNotAbsolute`.
- **The deprecated names of 1.1.0 are removed** (migration: the new name, as 1.1.0 listed it below):
  `fetchCatalog` -> `dataCatalog`; `io.readSwarmDensity` -> `io.readHapiDensity`; `buildMex` `"msis"`,
  `"msis21"`, `'Pool'` -> `"nrlmsise00"`, `"nrlmsis21"`, `'DataPool'`; `downloadData` `'FetchMsis'` ->
  `'FetchModels'`; `Model` `info.densityScale`, `info.sources`, `partials`' `info.analytic`, `torque`'s
  `info.drag/.radiation/.thermal` -> `info.densityFactor`, `info.nSources`, `info.scalarParameters`,
  `info.torque`; `io.massModel` `'Epoch'` -> `'GasEpoch'`; `io.readMAG1B` `aux.qualityBits` ->
  `aux.qualflgBits'`; `env.densityScale`/`env.densityDriverScale` `'Model'`, `.low`, `.high` ->
  `'DensityModel'`, `.factorLow`, `.factorHigh`; `env.wind` `'Rotation'`, `'Ap'` -> `'RotationItrsToGcrs'` +
  `'RotationRateItrsToGcrs'`, `'Ap3h'`; `env.magneticField` `'Rotation'` -> `'RotationFromItrs'`;
  `env.density` dtm2020 drivers `f107bar`, `kp3`, `kp24` -> `f107Last81`, `kpDelayed3h`, `kpMean24h`;
  `env.eclipseFactor`/`env.radiationSources` `'EclipticNormal'` (unused) removed; `geom.MacroModel.heatCapacity`
  -> `heatCapacity_J_m2K`; `geom.boxWing` `'Array'` -> `'SolarArray'`; `geom.selfShadow`/`geom.flowShadow`
  `[]` table forms -> `'TableOnly', true` (refused with `inputShape` without it); `kernel.accommodation`
  `'RelativeSpeed_ms'`, `kernel.assemble`/`kernel.singleEpoch` `'CentreOfMass'`, `kernel.bodyTorques`
  `'B_body'`, `kernel.partials` `'Rho'`, `'Vrel_body'`, `'RadShadow'`, `'Temperature_K'` -> the `_unit`
  names; `sensor.Electrostatic` `'Rotation'` -> `'RotationBodyToSensor'`; `sensor.AtomInterferometer`
  `'Rotation'` -> `'Coriolis'`; `app.DynamicsSource` `'Attitude'` -> `'AttitudeSource'`; `app.calibrate`
  `'Jumps'`, `'VifMax'` -> `'FitDetectedJumps'`, `'AttributionVifMax'`; `app.attributeRevolutions`
  `'MaxVif'` and the column `significant` -> `'VifMax'`, `significantDrivers`; `app.perRevolution`
  `'Period_s'` and the column `usable` -> `'OrbitPeriod_s'`, `usableFraction`. MATLAB matches a name-value
  option by an unambiguous prefix, so an old name that is a prefix of its own new name with the same meaning
  (`'CentreOfMass'`, `'Rho'`, `'Attitude'`, `'Ap'`, the `'Rotation'` of `env.magneticField` and
  `sensor.Electrostatic`) still binds to it; every other old name is an unknown name now.
- Dependency minimums: referenceSystem 9.0, gracefoReading 4.0, gjToolbox 0.14, timeSeriesPreparation 3.0,
  lsqvce 9.0 (their unified setups).
- CI: `runTest_NonGravForces` instead of `ciGate`; dispatch tiers `fast`, `deep`, `docs`; the other
  workflows run each dependency's `setup_<repo>(Save = false)` and pass the pool explicitly.

## 1.1.0 (2026-12-05, MINOR)

- Numerics review of 1.0.0 (2026-12-04/05). Results that move:
  - SOLAARS-CF (the `precise` preset's shadow) maps the Earth's oblateness with the exact WGS-84 silhouette
    along the spin axis (`'SpinAxis'`); the ecliptic-normal stretch was up to 8.5 km off, +-1.2 s per shadow
    edge. Against ACT1B the shadow exit now sits within -0.8..+0.2 s on the along- and cross-track axes.
  - Transient walls (`standard`, `precise`) take the absorbed flux linearly between epochs instead of holding
    it (a dt/2 lag, 5 s at 10 s steps). The January 2020 regression baseline moves by at most 0.22 sigma.
  - `app.fitCalibration`: the single-arc uncertainty comes from a spectral bootstrap (sigmas calibrated to
    0.85-1.25 of the true scatter, the drift test's size 0.04); held scale entries carry NaN covariance; the
    quadratic term carries its sigma; under `'Noise', "estimate"` the `'Seed'` also pins lsqvce's trace
    probes, so the estimate is reproducible (two identical calls differed by ~1e-11).
  - `app.densityInversion` iterates under a computed accommodation (biased 0.2-1.4 % before).
  - `app.DynamicsSource`: wall temperatures on their own grid (`'ThermalStep_s'`, 5 s); `Model.partials`
    holds the wall temperatures; `sensor.AtomInterferometer` exact triangle taps; `sensor.DragFree` prewarped.
  - `env.earthRadiance` (Knocke) takes latitude from the ITRS pole (`'RotationItrsToGcrs'`), <= 6e-12 m/s^2.
  - Refused now instead of silently wrong: a query across a leap second in `io.spaceWeather` (crashed),
    non-convex plates (now shadowed correctly), negative species densities, complex inputs, invalid density
    drivers, malformed Swarm/GROOPS files, backward L1B epochs, and more (HANDOVER Part I).
- Readability review of 1.0.0 (2026-12-05). Renames, each with the old name kept as a deprecated alias that
  warns (`NonGravForces:<unit>:deprecatedName`) until 2.0.0:
  - `NonGravForces.fetchCatalog` is `NonGravForces.dataCatalog` (it never fetched); its `'Pool'` is
    `'DataPool'` and its column `unpack` is `afterDownload`. `fetchCatalog` forwards.
  - `NonGravForces.buildMex`: the targets are the model ids `"nrlmsise00"`, `"nrlmsis21"`, `"hwm14"`,
    `"dtm2020"` (plus `"rhs"`, `"kernel"`); `"msis"` and `"msis21"` are aliases, and `report.target` carries the
    new id. `'Pool'` is `'DataPool'`.
  - `NonGravForces.downloadData`: `'FetchMsis'` is `'FetchModels'` (it governs all four model sources), and
    `'Items'` also takes the ids of `dataCatalog` (e.g. `"l1b"`, `"toleos-champ"`).
  - `NonGravForces.Model`: `info.densityScale` (a factor) is `info.densityFactor`, `info.sources` (a count) is
    `info.nSources`, `partials`' `info.analytic` is `info.scalarParameters`; the old fields stay, deprecated.
    `torque` takes `'T0_K'` as `accel` and `evaluate` do.
  - `NonGravForces.toolboxVersion("string")` returns a string; `"char"` returns the char row it returned before.
  - The setup's identifiers are `NonGravForces:setupNonGravForces:inputRemovedOption` (was
    `setupNonGravForces:removedOption`) and the warning `NonGravForces:setupNonGravForces:depSavepath` (was
    `setupNonGravForces:savepathFailed`); `setupNonGravForces('Verbose', false)` prints nothing, the MEX build
    included.
  - `io.readSwarmDensity` is `io.readHapiDensity` (it reads TOLEOS too); the old name forwards and keeps its
    identifiers. `io.massModel`'s `'Epoch'` is `'GasEpoch'`; `io.readMAG1B`'s `aux.qualityBits` is the
    transpose of `aux.qualflgBits`, which every L1B reader returns.
  - `env.densityScale` and `env.densityDriverScale`: `'Model'` is `'DensityModel'`; the scale's `.low`/`.high`
    are `.factorLow`/`.factorHigh`. `env.wind`: `'Rotation', {R, Rdot}` is `'RotationItrsToGcrs', R,
    'RotationRateItrsToGcrs', Rdot`, `'Ap'` is `'Ap3h'`. `env.magneticField`: `'Rotation'` is
    `'RotationFromItrs'`. `env.density`'s dtm2020 drivers take spaceWeather's names (`f107Last81`,
    `kpDelayed3h`, `kpMean24h`). `env.eclipseFactor` and `env.radiationSources` no longer read
    `'EclipticNormal'` (SOLAARS-CF maps the oblateness along `'SpinAxis'`); passing it warns.
  - `geom.MacroModel.heatCapacity` is `heatCapacity_J_m2K`; `geom.boxWing`'s `'Array'` is `'SolarArray'`;
    `geom.selfShadow` and `geom.flowShadow` build the table alone with `'TableOnly', true` (the `[]` forms
    warn).
  - `kernel.accommodation`: `'RelativeSpeed_ms'` is `'RelativeSpeed_m_s'`; `kernel.assemble` and
    `kernel.singleEpoch`: `'CentreOfMass'` is `'CentreOfMass_m'`; `kernel.bodyTorques`: `'B_body'` is
    `'Bbody_T'`; `kernel.partials`: `'Rho'`, `'Vrel_body'`, `'RadShadow'`, `'Temperature_K'` are
    `'Rho_kg_m3'`, `'VrelBody_m_s'`, `'RadiationShadow'`, `'Tpanel_K'`.
  - `sensor.Electrostatic`: `'Rotation'` is `'RotationBodyToSensor'`; `sensor.AtomInterferometer`: `'Rotation'`
    is `'Coriolis'`; `app.DynamicsSource`: `'Attitude'` is `'AttitudeSource'`.
  - `app.calibrate`: `'Jumps'` is `'FitDetectedJumps'`, `'VifMax'` is `'AttributionVifMax'`;
    `app.attributeRevolutions`: `'MaxVif'` is `'VifMax'`, the column `significant` is `significantDrivers`;
    `app.perRevolution`: `'Period_s'` is `'OrbitPeriod_s'`, the column `usable` is `usableFraction`.
    `app.Calibration.summaryTable` names the parameters `S_xx`, `S_xy`, ... (was `S_11`, ...; no alias).

## 1.0.0 (2026-11-30, MAJOR)

- No NonGravForces code fetches data (the static audit refuses `websave`, `webread`, `urlread` and their
  relatives in any `.m` file). `setupNonGravForces` takes only `'Verbose'`, `'Save'`, `'Build'` and
  `'DataPool'`: it puts the toolbox on the path (saved), builds the MEX gateways, and prints the data catalogue
  with `[ok]` or `[missing]` per product, or `[no pool]` and how to set `DATAPOOL`; missing data never make setup
  fail. The download options of 0.x raise an error naming `NonGravForces.downloadData`.
- After the release (2026-12-01): those options live in `NonGravForces.downloadData`, with the same meanings,
  the one unit that reaches the network and that nothing in the toolbox calls. Every file is kept in the pool
  as downloaded (the Level-1B day archives, the NRLMSIS 2.1 tarball, HWM14's `Check/`, CNES's `LICENSE`).
- The four model sources live in `<pool>/ModelSources/<id>`, where `buildMex` finds them.
- Test tiers: `fast` (committed data only, every pull request), `speed`, `realdata`, `all`.
- The pool root no longer falls back on the old `READING_DATA_POOL` (2026-11-30).

## 0.22.0 (2026-11-28)

- `setupNonGravForces` was the whole installation, with every download on by default. The pool root:
  `'DataPool'`, else `DATAPOOL`, else the preference `astrobayer/dataPool`, else `READING_DATA_POOL` with a
  warning (the last removed in 1.0.0).

## 0.21.0 (2026-11-28)

- `setupNonGravForces('Models', ...)`: one tick-box per model source (`nrlmsise00`, `nrlmsis21`, `hwm14`,
  `dtm2020`; their licences are the catalogue's `licence` column). `buildMex` skips the gateway of an absent
  model source and says why; a call that needs it refuses with a named error.

## 0.20.1 (2026-11-09, PATCH)

- The catalogue's `DensityMonths` "all" no longer refused itself at the TOLEOS gap 2017-11..2018-04 ("all" is
  the union of the three missions' spans; a range across the gap skips its months).
- The HWM14 reference test reads referenceSystem's pinned EOP copy instead of the host's data folder.

## 0.20.0 (2026-11-08)

- `NonGravForces.fetchCatalog` (now `dataCatalog`): one catalogue of every product, with each product's span,
  per-item sizes and licence class. Setup took `'Items'` (removed in 1.0.0 with the downloads).

## 0.19.0 (2026-11-04)

- The calibration runs on lsqvce 7: `app.fitCalibration` and `app.calibrate` declare an
  `lsqvce.TaskDefinition`, and `'Noise'` takes an `lsqvce.Noise` law (a v6 covariance struct is refused).
- The January 2020 regression baseline cuts the THR1B thruster firings: GRACE-D's excess cross-track residual
  was attitude re-acquisition on thrusters after its safe mode (2020-01-22, found hour by hour with
  `tools/dayDiagnosis.m`). With the firings cut the cross-track residual is 0.71 / 0.81 nm/s^2 for GRACE-C / D
  (2.51 / 12.08 before) and the radial 2.03 / 2.27 (2.82 / 3.09). Calibrate with `'Thrusters'`.

## 0.18.0 (2026-10-31)

- Thermal inertia: the `standard` and `precise` presets integrate Woeske's lumped wall temperatures
  (`thermal.model = "transient"`). Over January 2020 the steady state's recoil had led ACT1B by 8-18 s on the
  cross-track and radial axes; the walls take that to 2-4 s, the radial residual from 3.25 to 2.28 nm/s^2 and
  the radial calibration scale from 0.82 to 1.07-1.09. The native integrator path serves the walls from a
  temperature table (`app.DynamicsSource` `'ThermalOrbit'`).
- The SOLAARS-CF shadow model's oblateness mapping corrected; transient walls carried correctly across
  `Model.series` chunks; eight defects of a help-versus-code audit fixed (`provenance` hashes with exact
  FNV-1a, so hashes differ from earlier releases); a generated test catalogue in the theory document.

## 0.17.0 (2026-10-29)

- The thermosphere density, the largest error the toolbox had: the `standard` preset multiplies NRLMSISE-00 by
  an observed daily scale from ESA's Swarm POD densities, with a scale predicted from F30 and Ap (fitted to
  CHAMP, GRACE, GRACE-FO and Swarm densities 2000-2026) on days without Swarm (`drag.densityScale =
  "combined"`; a standard Model needs `'DensityScale'`). Against ACT1B over January 2020 the along-track drag
  scale goes from 0.44 to 0.88 (GRACE-C) and the median daily residual from 6.4 to 2.1 nm/s^2.
- DTM2020 as an opt-in density backend (CNES licence, academic use), the Swarm and TOLEOS density readers, and
  the density scale on the native integrator path.

## Earlier

- Multi-day calibration with one common scale (N-09), measured temperature and magnetorquer regressors
  (N-11a), the calibration figures (N-05), a frozen regression baseline over January 2020 for GRACE-C and -D
  that every release must reproduce (N-10a), and a cheaper standard preset: the gas-stream shadow is read from
  a table (drag changes by at most 7e-13 m/s^2). `HANDOVER.md` Part I has every release before 0.17.0.
