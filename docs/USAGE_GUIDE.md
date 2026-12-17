# Using NonGravForces properly and efficiently

A practical guide for version 1.1.0: what to set up, how a typical session goes, which choices matter,
and how to keep runs fast. It complements three other documents:

- **Tutorials** (`examples/tutorials/ngfTutorial01..14`): one topic each, step by step, with recorded output.
- **User guide** (`docs/src/NonGravForces_UserGuide.tex`): the reference manual.
- **Help text**: `help NonGravForces.Model` and the like. It states units, frames, accuracy and every error
  identifier.

The code in sections 3 to 6.3 runs as written, in order, on the data committed in `data/` (30 minutes of
GRACE-C on 2020-01-01). No download is needed. Section 6.5 and the efficiency snippets are sketches with
your own inputs.

---

## 1. What the toolbox does and does not do

NonGravForces computes the **non-gravitational forces and torques** on a satellite modelled as flat panels:

- atmospheric drag;
- solar radiation pressure;
- Earth radiation pressure (albedo and infrared);
- thermal recoil.

It also applies them: it maps them to what a sensor reads, calibrates an accelerometer against them, inverts
density from them, and serves them to an orbit integrator.

It **does not** contain gravity, equations of motion, an integrator or a least-squares solver. Those come
from the sibling toolboxes:

| Toolbox | Provides | Needed for |
|---|---|---|
| referenceSystem | time scales, EOP, ITRS↔GCRS, quaternions, Sun/Moon | everything |
| gracefoReading | Level-1B reading | the `io` readers |
| timeSeriesPreparation | the CRN filter, the `Arc`, quality control | sensors, calibration |
| lsqvce | the least-squares estimator | calibration |
| gjToolbox (odeSuite) | Gauss-Jackson integration | `app.DynamicsSource` |

## 2. Set up once

1. **Clone the toolboxes side by side** in one folder: NonGravForces, referenceSystem, gracefoReading,
   timeSeriesPreparation, lsqvce and odeSuite.
2. **Set the data pool.** Set the environment variable `DATAPOOL` to the folder that holds the data. Data never
   goes into the toolbox (`docs/DATA_POOL.md`).
3. **Fetch what you need, once.** `NonGravForces.downloadData` is the only function that uses the network, and
   nothing calls it for you. You name what to fetch, by the ids `NonGravForces.dataCatalog` lists or by a set
   (`"models"`, `"standard"`, `"precise"`, `"all"`), and the period by `Days` and `Months`. Before anything moves
   it prints the plan (items, what is present, megabytes) and the licence of every selected product with the
   credit a publication owes; `DryRun=true` stops there. NRLMSIS 2.1, HWM14 and DTM2020 are licensed for
   academic or non-commercial use only and are fetched only when `AcceptLicences` names them:
   ```matlab
   pool = getenv("DATAPOOL");
   NonGravForces.downloadData("standard", DataPool=pool, Months="2020-01", DryRun=true)   % plan and licences only
   NonGravForces.downloadData("standard", DataPool=pool, Months="2020-01")   % density model, EOP, space weather, Swarm
   NonGravForces.downloadData("l1b", DataPool=pool, Months="2020-01")        % a month of GRACE-C/D Level-1B
   NonGravForces.downloadData("nrlmsis21", DataPool=pool, AcceptLicences="nrlmsis21")     % after reading its terms
   ```
   Running `NonGravForces.dataCatalog('DataPool', getenv("DATAPOOL"))` lists every product and whether it is
   present.
4. **In every MATLAB session**, run the five sibling setups, then NonGravForces':
   ```matlab
   setup_referenceSystem; setup_gracefoReading; setup_timeSeriesPreparation; setup_lsqvce; setup_odeSuite
   pool = "E:\DATAPOOL";                 % the data pool: an ABSOLUTE folder (nothing looks it up)
   setup_NonGravForces('DataPool', pool)  % path (saved), dependency check, MEX build, [ok]/[missing] report
   ```
   (each `setup_<repo>` in its own clone's folder). `setup_NonGravForces` compiles the MEX gateways the first
   time and again only when their sources change, and saves the path, so later sessions skip this step.

Without the model sources in the pool, only the `fast` preset (exponential atmosphere) and the kernel gateway
work. Everything else refuses with a `depMissing` error that names the missing source. Run
`runTest_NonGravForces("fast", 'DataPool', pool)` (about two minutes) to confirm the installation.

## 3. The core pattern: configure once, evaluate many

Everything goes through one object, `NonGravForces.Model`. Build it **once** per spacecraft and configuration,
then call it on whole arcs.

```matlab
root = fileparts(which('setup_NonGravForces'));
f = @(varargin) fullfile(root, 'data', varargin{:});

% Inputs: Earth orientation, space weather, orbit, attitude
eop = referenceSystem.readEop(f('eop', 'finals2000A_2019-09_2020-03.all'));
sw  = NonGravForces.io.spaceWeather(f('spaceweather', 'SW-All_2019-09_2020-03.csv'));
day = f('samples', 'multiday');                                                % 30 min of GRACE-C, 2020-01-01
[ep, r, v] = NonGravForces.io.readGNV1B(fullfile(day, 'GNV1B_2020-01-01_C_04.txt'), 'Eop', eop);   % GCRS, m and m/s
[eq, q]    = NonGravForces.io.readSCA1B(fullfile(day, 'SCA1B_2020-01-01_C_04.txt'));               % BODY->GCRS
att = NonGravForces.geom.AttitudeProvider(eq, q);

% The standard preset needs an observed daily density scale (Swarm, with an F30-predicted fallback)
cls   = NonGravForces.io.spaceWeather(f('spaceweather', ...
          'radio_flux_adjusted_observation_2007-09_2008-03_2019-09_2020-03.txt'));
swarm = string(f('samples', 'swarm', "SW_OPER_DNS" + ["A" "B" "C"] + "POD_2_2020-01-01_2020-01-03.csv"));
S = NonGravForces.env.densityScale(swarm, sw, 'Fallback', NonGravForces.env.densityDriverScale(sw, cls));

% The model: built once
M = NonGravForces.Model(NonGravForces.geom.graceFO("C"), NonGravForces.optionSet("model", "Preset", "standard"), ...
    'Attitude', att, 'Eop', eop, 'SpaceWeather', sw, 'DensityScale', S);

% Evaluated on the whole arc in one call
[a, info] = M.accel(ep, r, v);          % 3xK m/s^2, body frame; q taken from 'Attitude'
```

`info` carries every part of the result and the environment the model saw:

- the parts of the acceleration: `info.drag`, `info.radiation`, `info.thermal` (3xK, m/s²);
- the environment: `info.rho` (kg/m³), `info.densityFactor`, `info.nu` (Sun shadow factor), `info.lla` (geodetic
  [rad; rad; m]), `info.vrel_body`, `info.temperature_K`;
- `info.provenance`: the resolved options and the versions of everything used. **Keep it with your results.**

### The other methods

| Call | Returns |
|---|---|
| `[tau, info] = M.torque(ep, r, v)` | torque about the centre of mass, N m |
| `[a, tau, info] = M.evaluate(ep, r, v)` | both, from **one** environment pass (cheaper than calling `accel` and `torque`) |
| `T = M.series(ep, r, v)` | a timetable over long arcs, evaluated in chunks |
| `B = M.budget(ep, r, v)` | RMS and maximum per effect (drag, radiation, thermal, total) |
| `[J, names] = M.partials(ep, r, v, [], 'WithRespectTo', ["r" "v" "cdScale"])` | derivatives for estimation |

Each method takes `'Frame', "gcrs"` when you need the inertial frame, for example for an integrator. The
default is the body frame, which is what an accelerometer reads.

## 4. Choosing the fidelity: presets and options

`NonGravForces.optionSet("model", ...)` fixes every modelling choice and returns it as one plain struct:
complete, checked and stamped. Start from a preset and change single options (4.0.0; the class
`NonGravForces.Options` of 3.x is gone, and its names such as `"drag.density"` are accepted with a warning
for one major version):

| Preset | Density | Gas–surface | Radiation | Walls | Use it for |
|---|---|---|---|---|---|
| `"fast"` | exponential | constant Cd | Sun only | none | quick looks, tests, debugging a pipeline |
| `"standard"` | NRLMSISE-00 × observed daily scale | Sentman, fitted α = 0.85 | Sun + Earth (Knocke) | transient | **GRACE-FO work: the reference** |
| `"precise"` | NRLMSIS 2.1 | Sentman | Sun (DE440) + CERES | transient | studies of the models themselves |

```matlab
opt = NonGravForces.optionSet("model", "Preset", "standard");
opt = NonGravForces.optionSet("model", opt, "Srp.Tsi", 1367, "Drag.Cd", 2.4);   % a copy with options replaced
disp(opt.Drag)
NonGravForces.optionSet("model", "-doc")                                       % every option, default and range
```

An unknown option or value is **refused**, with every problem of the call in one error (and a "did you
mean" for a misspelt name), so a typo cannot silently select a default. Rules that save time:

- **Use `standard`** unless you have a reason not to. It is the configuration the regression baseline verifies
  at every release.
- **A standard Model needs `'DensityScale'`.** Without it, evaluation is refused rather than run on unscaled
  MSIS: in solar minimum that would be about a factor of two in drag. Build the scale as in section 3, or
  use `"driver"` (F30 only) when no Swarm data cover your days.
- The density scale has a **height domain**: Swarm's bracket, about 446–513 km, extended by one
  bracket-width. GRACE-FO lies inside it. A synthetic orbit far above it is refused (`densityScale:inputRange`).
- **`precise` needs more data** in the pool (NRLMSIS 2.1, CERES EBAF, the DE440 kernel with MICE). Use it
  deliberately; it is not "standard but better" for every purpose.

## 5. Inputs: get the conventions right

Most wrong results come from inputs, not from the model. The readers handle the traps; prefer them over
reading the files yourself.

| Quantity | What NonGravForces expects | Trap |
|---|---|---|
| time | a referenceSystem **epoch struct** (`.day`, `.sec`, `.scale`) | Level-1B is GPS time. Leap seconds matter for UTC epochs. Calibration Arcs use int64 ns past 2000-01-01 12:00 GPS (`referenceSystem.epochTo(ep, "j2000Nanoseconds")`). |
| position, velocity | 3xK, m and m/s, **GCRS** | GNV1B is **Earth-fixed (ITRS)**; `io.readGNV1B(..., 'Eop', eop)` rotates it. |
| attitude | 4xK unit quaternion **BODY→GCRS, scalar first** | SCA1B stores the inverse; `io.readSCA1B` conjugates exactly once. Never conjugate again. |
| mass | spacecraft mass, kg | **MAS1B is the cold-gas tank mass** (~30 kg), not the spacecraft (~601 kg). `io.massModel("C")` gives the handbook mass, or follows MAS1B with `'Mode', "mas1b"`. |
| height | geodetic, WGS-84 | the Model computes it from the ITRS position. Never use \|r\| − a. |
| units | SI everywhere, radians internally | option names carry their unit (`_m`, `_K`, `_s`, `_m_s`). |

Check the attitude sense once per data set:

```matlab
[ok, rep] = NonGravForces.geom.checkAttitudeSense(q, r, v);   % true when q maps the body to GCRS
```

**Deprecated names still work but warn** (`NonGravForces:<unit>:deprecatedName`). They are removed in 2.0.0.
When you see one of these warnings, switch to the new name the message gives (`CHANGELOG.md` lists them).

## 6. Typical workflows

### 6.1 Force budget of an arc

```matlab
B = M.budget(ep, r, v);          % rows drag, radiation, thermal, total; RMS and maximum per axis
disp(B)
```

For long arcs or several models at once use `app.forceBudget`. It evaluates in chunks and keeps only running
sums, so memory stays flat:

```matlab
Mf = NonGravForces.Model(NonGravForces.geom.graceFO("C"), NonGravForces.optionSet("model", "Preset", "fast"), ...
    'Attitude', att, 'Eop', eop, 'Exponential', struct('rho0_kg_m3', 3e-12, 'h0_m', 490e3, 'H_m', 60e3));
[Bm, binfo] = NonGravForces.app.forceBudget({Mf, M}, ep, r, v, [], 'Chunk', 200, 'Labels', ["fast" "standard"]);
```

### 6.2 What the accelerometer reads

The physics core returns true dynamics. A `sensor.*` object maps them to an observable (bias, scale,
proof-mass offset, the instrument filter):

```matlab
s = NonGravForces.sensor.Electrostatic([1e-7; -2e-7; 5e-7], diag([0.98 1 0.97]), zeros(3, 1), [], 'SampleRate', 1);
dyn = struct('a', a, 'omega', zeros(size(a)), 'omegaDot', zeros(size(a)));   % body rate [rad/s], its rate [rad/s^2]
y = s.observe(dyn);                            % y.value 3xK m/s^2; [] above = no CRN filter (1 Hz arc)
```

`dyn.omega` and `dyn.omegaDot` (body frame, from `referenceSystem.angularVelocityFromRotationRate`; tutorial 8)
matter only through the proof-mass offset, which is zero here. The default filter is the Level-1B CRN kernel. It is defined on the 10 Hz grid, so it needs 10 Hz dynamics;
for 1 Hz work pass `[]`, as above. `sensor.AtomInterferometer` and `sensor.DragFree` follow the same pattern.

### 6.3 Calibrating an accelerometer

`app.calibrate` takes the observation as a `timeSeriesPreparation.Arc` and a reference: a Model, or a model
Arc. It runs the instrument chain (filter, masking, quality control), then the estimator, and returns a
`Calibration`.

```matlab
[epC, aMeas] = NonGravForces.io.readACC1B(fullfile(day, 'ACT1B_2020-01-01_C_04.txt'));
names = {'lin_accl_x', 'lin_accl_y', 'lin_accl_z'};
aux = struct("obsNames", {names}, "variableNames", {names}, "variableFieldNames", {names}, ...
    "variableUnits", struct('lin_accl_x', 'm/s2', 'lin_accl_y', 'm/s2', 'lin_accl_z', 'm/s2'), ...
    "fileName", "ACT1B_2020-01-01_C_04.txt", "product", "ACT1B");
acc = timeSeriesPreparation.Arc(referenceSystem.epochTo(epC, "j2000Nanoseconds"), aMeas.', aux);
orb = struct('epoch', ep, 'r', r, 'v', v);
res = NonGravForces.app.calibrate(acc, M, 'Orbit', orb, 'Attitude', att, 'Fit', {'NBoot', 0});
cal = res.calibration;                       % scale, bias curve, covariance, apply/invert/save/load
disp(cal.summaryTable())
```

Practical rules:

- **Cut the thruster firings.** Pass `'Thrusters', thrArc` (THR1B read with `gracefoReading.readL1b(...,
  "TimeFormat", "gpsns")`, see tutorial 9). Firings dominate the cross-track residual.
- **A day or more is better than an excerpt.** Scales are carried by the orbital signal: short arcs give large
  sigmas, and a fit below the minimum-data gate is refused.
- **Several days, one scale:** pass Arc arrays (`acc(1:N)`, Model, `'Orbit'` array). You get one common scale,
  per-day biases, and a bootstrap over days.
- **Uncertainty:** `'NBoot', 0` gives formal sigmas, which are too optimistic for a CRN-coloured residual.
  The default `NBoot` (200) gives calibrated bootstrap sigmas. Fix `'Seed'` for reproducible numbers; it also
  pins lsqvce's random probes under `'Noise', "estimate"`.
- **Read the warnings of the chain.** `timeSeriesPreparation.checkAlignment` warns when the observation and
  the model look shifted in time (on the 30-minute excerpt above, about 12 s). It reports the lag and shifts
  nothing. On a full day with the firings cut the lag is a few seconds; a large one points at the time tags
  or the model, not at the estimator.
- **Use `app.compareCalibrations`** to choose the bias and scale models by cross-validation, and
  `app.perRevolution` with `app.attributeRevolutions` to ask whether the scale varies and with what.

### 6.4 Density from the accelerometer

`app.densityInversion` divides the calibrated along-drag acceleration by the modelled drag per unit density.
With a computed accommodation it iterates. Use the calibrated acceleration, never the raw one.

### 6.5 Driving an orbit integrator

`app.DynamicsSource` is the entry point for gjToolbox. Its native path evaluates the whole model in C from
tables built once per run:

```matlab
src = NonGravForces.app.DynamicsSource(M, 'Epoch', taiDatetime, 'ThermalOrbit', orbRef);  % standard: walls from a reference orbit
dyn = gjToolbox.Dynamics(src, 'Binding', "native");
sol = gjToolbox.propagate(dyn, [t0 t1], r0, v0, gjToolbox.Options('Epoch', taiDatetime, 'Step', 5));
```

This is a sketch: `taiDatetime` (the run epoch, a TAI datetime), `orbRef` (a reference orbit struct `.epoch .r
.v` covering the run), `t0`, `t1`, `r0`, `v0` are yours. The standard preset's transient walls need
`'ThermalOrbit'`. Tutorial 12 has the complete, runnable call.

The native evaluator needs only NRLMSISE-00 among the model sources (3.1.0). NRLMSIS 2.1 and HWM14 are
academic-only; `NonGravForces.buildMex` links each only when its source is in `<pool>/ModelSources`, reports
a build without one (`.withoutModels`), and such a build refuses `Drag.Density` "msis21" or `Drag.Wind`
"hwm14" at `prepare()` (`NonGravForces:rhsGateway:depModelLeftOut`). Every other Model -- the standard
preset among them -- integrates bit for bit as with the full build.

## 7. Making it fast

The cost of a Model call is mostly **fixed setup per call**, not per epoch. Measured on the CI runner, standard
preset (`tools/benchmark_reference.csv`, toolbox 3.1.0):

| Epochs per call (K) | Model.accel, standard | Model.accel, fast |
|---|---|---|
| 1 | 18.8 ms per epoch | 8.68 ms per epoch |
| 10 | 4.18 ms per epoch | 1.38 ms per epoch |
| 100 | 0.71 ms per epoch | 0.12 ms per epoch |

Rules that follow:

1. **Never loop over epochs.** One call over 1000 epochs costs a small fraction of 1000 calls over one. Every
   unit is vectorised over epochs (3xK in, 3xK out).
2. **Build the Model once.** Construction resolves the options and builds the self-shadow table, so reuse the
   object across calls.
3. **Use `evaluate`** when you need both acceleration and torque: one environment pass instead of two.
4. **Long arcs: `M.series`** chunks automatically (`Series.Chunk`, default 8640 epochs). It carries the
   transient wall temperatures across chunks, so the result equals one big call. Set
   `NonGravForces.optionSet("model", opt, "Series.UseParallel", true)` to run chunks on a parallel pool (Parallel Computing Toolbox).
5. **Splitting an arc yourself under transient walls:** pass the last column of `info.temperature_K` as `'T0_K'`
   to the next call. Otherwise each call restarts the walls from the steady state. That start-up error is as
   large as the thermal recoil itself and decays over 1000–1500 s.
6. **Cache the Level-1B parsing.** Every `io` reader takes `'CacheDir'`: a GNV1B day parsed in 7.8 s comes
   back in 0.18 s from the cache, bitwise identical:
   ```matlab
   [ep, r, v] = NonGravForces.io.readGNV1B(files, 'Eop', eop, 'CacheDir', fullfile(getenv("DATAPOOL"), "cache"));
   ```
7. **For integration use the native path** of `app.DynamicsSource`: one right-hand-side evaluation costs
   about 0.98 ms per epoch, against tens of milliseconds for a one-epoch Model call.
8. **Keep the default flow-shadow table** (`Geom.FlowShadow = "table"` in standard). It is about 100x cheaper
   per epoch than the exact integration, and changes drag by at most about 7e-13 m/s².
9. **`fast` for plumbing.** Debug a pipeline on the fast preset, then switch to standard for numbers that
   count.

## 8. Reproducibility and reporting

- Quote the toolbox version (`NonGravForces.toolboxVersion().semantic`) and keep `info.provenance` (options
  hash, dependency versions, input files) with every result.
- Seeds: `fitCalibration`, `syntheticPair`, `perRevolution` and `attributeRevolutions` take `'Seed'`. Given the
  same seed, results are bitwise identical across sessions, folders and thread counts.
- Before trusting a new installation or a new data set, run `runTest_NonGravForces("fast", 'DataPool', pool)`.
  Before a publication run, also run `runTest_NonGravForces("deep", 'DataPool', pool)`, which includes the
  real-data and slow tests.

## 9. When something is refused

Errors are deliberate: the toolbox **refuses rather than degrades**. Every identifier is
`NonGravForces:<unit>:<reason>`, and every message ends with `-> what to change`. Read that hint first.

| Identifier pattern | Usually means |
|---|---|
| `...:depMissing` | a sibling toolbox or a model source is missing: run its setup, or `downloadData` then `buildMex` |
| `Model:dependDensityScale` | a standard Model without `'DensityScale'` |
| `Model:dependEop` / `dependWeather` | the Model needs `'Eop'` / `'SpaceWeather'` at construction |
| `densityScale:inputRange` | an epoch outside the scale's days, or a height outside Swarm's bracket |
| `...:inputShape` | an input is not 3xK / 4xK, or K differs between inputs |
| `...:dataEmpty`, `...:dataOrder` | a file with no records, or epochs that go backwards |
| `...:deprecatedName` (warning) | an old option name: switch to the one the message names |

Each unit's help lists every identifier it can raise under ERRORS.

## 10. Where to read further

| Topic | Read |
|---|---|
| Every concept, step by step | tutorials 01–14 (`tutorials/`); their recorded output is in the user guide |
| The physics and its accuracy | `docs/src/NonGravForces_Theory_and_Implementation.tex` |
| The data pool layout | `docs/DATA_POOL.md` |
| What changed between versions | `CHANGELOG.md` |
| Design decisions and open items | `HANDOVER.md` (Part I decisions, Part H obligations) |
