# Changelog

The release history of NonGravForces, newest first. `HANDOVER.md` Part I holds the full record (rulings,
measurements, run ids); this file says what changed for a user. Versions follow astrobayer/ci-actions
`VERSIONING.md`: MAJOR a breaking interface, MINOR added functionality, PATCH a fix.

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
