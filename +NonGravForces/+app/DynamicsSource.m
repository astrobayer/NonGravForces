classdef DynamicsSource < gjToolbox.DynamicsSource
%DYNAMICSSOURCE The non-gravitational acceleration as gjToolbox's frozen integrator interface, with a native C entry.
%
%   src = NonGravForces.app.DynamicsSource(model, 'Epoch', tai)
%   src = NonGravForces.app.DynamicsSource(model, 'Epoch', tai, 'Gravity', gravitySource)
%   src = NonGravForces.app.DynamicsSource(model, 'Epoch', tai, 'Parameters', ["cdScale" "crScale"])
%   src = NonGravForces.app.DynamicsSource(model, 'Epoch', tai, 'ThermalOrbit', orb)   % Thermal.Model transient
%   sol = gjToolbox.propagate(gjToolbox.Dynamics(src, 'Binding', "native"), [0 5400], r0, v0, gjToolbox.Options('Epoch', tai, 'Step', 5))
%
%   WHAT IT IS. NonGravForces computes forces; gjToolbox integrates. This class is
%   the seam, and it is the interface gjToolbox froze (gjToolbox.DynamicsSource):
%   a three-phase lifecycle (construct once, prepare per run, evaluate per step),
%   StateSize 3 (position and velocity are 3-vectors, GCRS, in m and m/s), t in
%   seconds from the run epoch, no parameter values crossing the boundary.
%
%   TWO EVALUATION PATHS, ONE MODEL. With 'Native' true (the default) prepare()
%   builds every time-only quantity into tables -- the ITRS->GCRS rotation and its
%   rate, Sun and Moon, the attitude nodes, the space-weather drivers, the UTC
%   calendar, the mass, the CERES months, the self-shadow table and, under
%   Geom.FlowShadow "table", its table of gas-stream ratios -- hands them to
%   the compiled evaluator (mex/ngfRhs.c, NonGravForces.buildMex target "rhs") and
%   publishes a gj_native_entry, so a run bound "native" steps in C and evaluates
%   in C. accel() then calls THAT entry, so the MATLAB side of such a run
%   evaluates one model and not two. With 'Native' false accel() calls
%   Model.accel, which stays normative: the parity of the two is asserted in
%   tests/tNgfIntegration.m in every preset (for the standard preset, whose
%   transient walls 'Native' false cannot serve, through its steady-state
%   variant, and the transient table separately against Model.accel along the
%   reference orbit).
%
%   GRAVITY IS NOT HERE and cannot be: this toolbox computes non-gravitational
%   forces only. A run needs the gravity field of another toolbox, and the
%   native stepper binds ONE entry, so 'Gravity' takes another
%   gjToolbox.DynamicsSource: it is prepared first, its acceleration is added
%   before this one's, and if it publishes a native entry the C evaluator calls
%   that entry itself.
%
%   WHAT THE NATIVE PATH SERVES. Every option Model evaluates except
%   Geom.SelfShadow "raycast" (use "lut"), an attitude provider built with
%   "squad" (prepare() refuses both), and Erp.Backend "ceresClimatology" and
%   Drag.Density "dtm2020", which have no native evaluator and are refused at
%   construction. Each is refused by name rather than degraded to something else.
%   Drag.Density "msis21" and Drag.Wind "hwm14" are served by a FULL build of the
%   evaluator only: both models are academic-only, and NonGravForces.buildMex
%   builds the evaluator without the one whose source the user has not placed
%   (3.1.0). Such a build refuses them at prepare(), when the context is created
%   (NonGravForces:rhsGateway:depModelLeftOut, naming the model and how to add it);
%   every other Model -- the standard preset (msis00, co-rotation) among them --
%   it evaluates bit for bit as the full build does, so an integration needs no
%   academic licence.
%   Thermal.Model "transient" is served by a TABLE: the walls' temperatures depend
%   on their history, and the integrator calls accel non-monotonically and
%   repeatedly at one t, so prepare() integrates them ONCE, with Model.accel along
%   a reference orbit ('ThermalOrbit', e.g. the arc's GNV1B), and the C evaluator
%   reads them by time like every other table and forms the recoil from them.
%   Only the native path can do that: with 'Native' false Model.accel would
%   restart the walls from the steady state at every call, so that combination is
%   refused. Drag.DensityScale (swarm, driver, combined) is served: prepare()
%   turns the Model's scale into one row per UTC day -- Swarm's bracket,
%   interpolated in height in C as env.densityScale does, or the day's single
%   factor -- and it switches at the aligned driver-bin edge of UTC midnight,
%   which is already a declared breakpoint. A UTC day with no scale
%   (Drag.DensityScale "swarm" on a day Swarm does not cover), or a height further
%   outside Swarm's bracket than the bracket is wide, is refused by the native
%   evaluator when it is reached (NonGravForces:rhsGateway:dataRange), not at
%   prepare().
%
%   THE TABLES ARE EXACT AT THEIR NODES. The rotation is a cubic Hermite of R with
%   Rdot, everything else a cubic Lagrange, on a 'TableStep_s' grid (default 60 s,
%   about 1e-12 relative on the rotation between nodes). The span is the stencil
%   span plus 'Margin_s' on each side; the grid starts one 'TableStep_s' below the
%   grid node at or before the span's start, and ends at least one node past the
%   span's end (four nodes at least). The drivers are piecewise
%   constant over the 3-hour UTC bins the space-weather file resolves, and the
%   source declares those switches as Breakpoints, aligned to the run's grid so
%   that the declaration and the model change at the same instant.
%
% CONSTRUCTOR ARGUMENTS
%   Name     Size  Type                  Units  Description
%   ----     ----  ----                  -----  -----------
%   model    1x1   NonGravForces.Model   -      Configured and complete (attitude, EOP, space weather,
%                                               CERES, mass) for the arc to be integrated
%
% NAME-VALUE ARGUMENTS
%   Name           Size  Type      Units  Description
%   ----           ----  ----      -----  -----------
%   Epoch          1x1   datetime  TAI    The run epoch: a datetime on the TAI scale, unzoned (NOT a
%                                         referenceSystem epoch struct), as gjToolbox.Options carries it.
%                                         Required (default NaT, refused); a context Epoch must equal it.
%   AttitudeSource 1x1   string    -      "provider" (default: the Model's AttitudeProvider) or "nominal"
%                                         (geom.AttitudeProvider.nominal from the state). (Its alias
%                                         'Attitude' was removed in 2.0.0; Model's 'Attitude' is another
%                                         option, which takes the provider object itself.)
%   AlongVelocity  1x1   logical   -      Nominal attitude: +X along the velocity (default true; note that
%                                         geom.attitudeQuality's AlongVelocity defaults to false)
%   Parameters     1xP   string    -      Estimated parameters: any of "cdScale", "crScale"; default none
%   Native         1x1   logical   -      Publish the compiled entry (default true)
%   Gravity        1x1   object    -      Another gjToolbox.DynamicsSource added before this one; default []
%   Margin_s       1x1   double    s      Table margin beyond the stencil span, finite, >= 0 (default 3600)
%   TableStep_s    1x1   double    s      Table spacing, finite, > 0 (default 60)
%   ThermalStep_s  1x1   double    s      Thermal.Model transient: the largest spacing of the wall-temperature
%                                         table, which has its OWN grid (default 5): TableStep_s / ceil(
%                                         TableStep_s / ThermalStep_s), so its nodes include the time tables'
%                                         nodes. Ignored by the other thermal models
%   ThermalOrbit   1x1   struct    -      Thermal.Model transient only, and required by it: the reference
%                                         orbit (.epoch, a referenceSystem epoch struct with K increasing
%                                         entries; .r and .v, 3xK in GCRS, m and m/s; e.g. the three outputs
%                                         of io.readGNV1B packed into a struct) along which
%                                         prepare() integrates the wall temperatures; it must cover the
%                                         tables' span and should start well before it (the walls start
%                                         from the steady state at its first epoch). Default struct()
%
% PROPERTIES (beyond the interface's)
%   model, epoch (the 'Epoch' datetime, TAI, unzoned; not a referenceSystem epoch struct),
%   attitudeSource, alongVelocity, parameters, native, gravity, margin_s, tableStep_s,
%   thermalStep_s, thermalOrbit, tables (the prepared tables: .nT, .nb, .breakpoints, .handle,
%   .tPanel and its grid .thT0 .thDt .thN, .scale, ...), StateSize (3), ParameterRule,
%   Vectorized (true)
%
% METHODS
%   prepare(context)   Bind to one run: tables, the native entry, the breakpoints, the ParameterSpec.
%                      The context fields read (gjToolbox passes them; every one is optional):
%                        .Epoch        datetime; when present it must equal 'Epoch'
%                        .StencilSpan  1x2 [s], preferred, else .Span 1x2 [s]: the offsets the run
%                                      evaluates; the tables cover it plus 'Margin_s' plus one
%                                      'TableStep_s' on each side, on the table grid
%                        .MaxColumns   the most states per accel() block, sizing the native buffers
%                                      (default 1)
%                        .Grid         a gjToolbox.Grid: the driver-bin edges are snapped to its nodes
%   accel(t, R, V)     3xm accelerations [m/s^2] in GCRS, from the entry (native) or from Model.accel;
%                      t scalar [s from 'Epoch'], R and V 3xm in GCRS [m, m/s]
%   hasGradient()      True when 'Parameters' were declared
%   gradient(t, r, v)  Gr, Gv by central differences of this source (on the native path the C
%                      evaluator's, rhsGateway 'gradient', the same scheme); Gp analytic from Model.partials
%   declaresNativeGradient()  True on the native path: prepare publishes NativeGradient, the
%                      context's gj_native_gradient (Gr, Gv as above, Gp exact: the acceleration is
%                      linear in cdScale and crScale)
%   release()          Free the native context (called under onCleanup by gjToolbox.Dynamics)
%
% ACCURACY
%   The native path agrees with Model.accel to the rounding of two implementations
%   of the same expressions at a table node, and to the tables' interpolation
%   error between nodes; both are measured per run in tests/tNgfIntegration.m
%   (2.5e-14 and 8.1e-11 relative at a 60 s table step, measured 2026-09-16).
%   The time tables are exact at their nodes by construction.
%   Thermal.Model transient: the temperatures are those of the REFERENCE orbit, not
%   of the integrated state, so the thermal recoil ignores the state's departure from
%   it (a few km of along-track error moves the eclipse edges by under a second); at a
%   node and on the reference orbit the native path equals Model.accel of the same orbit
%   (tNgfIntegration/DynamicsSourceThermalTableReference). Between nodes the cubic
%   reads the temperatures as smooth, which they are not at an eclipse edge (the
%   radiator's time constant is ~44 s), so the temperatures have their own grid,
%   'ThermalStep_s' (default 5 s), independent of 'TableStep_s'. Measured on the
%   30-min 2020-01-01 GRACE-C excerpt across an eclipse entry, every 1-s epoch against
%   Model.accel (tNgfIntegration/DynamicsSourceThermalEclipseEdge), the thermal recoil
%   differs by at most 4.4e-13 m/s^2 at 5 s (3.0e-5 of the total acceleration there),
%   3.4e-12 at 10 s (2.5e-4), 9.2e-14 at 2 s, and 1.6e-10 m/s^2 (1.1e-2 of the total)
%   on the 60 s grid of the time tables. The error falls about as h^3 at an edge, not
%   h^4: the temperatures have a kink there.
%
% METHODS BEYOND THE gjToolbox INTERFACE
%   d  = diagnostics(obj, t, r, v)  What the NATIVE evaluator computed on the way to one
%                                   acceleration (t scalar [s], r 3x1 [m], v 3x1 [m/s], GCRS):
%                                   .drag .radiation .thermal  3x1 each, m/s^2, BODY frame
%                                         (rotationBodyToGcrs * (drag + radiation + thermal)
%                                         = accel, the gravity source's term aside)
%                                   .rho        kg/m^3 (times .densityScale)
%                                   .species    8x1 number densities [1/m^3] in Model.accel's
%                                               info.species order (times .densityScale)
%                                   .Tgas_K     the density model's temperature [K]; NaN under
%                                               Drag.Density exponential, as Model.accel's
%                                   .vrel_body  3x1 velocity relative to the atmosphere [m/s], BODY
%                                   .lla        3x1 geodetic (WGS84) latitude, longitude [rad] and
%                                               height [m]
%                                   .nu         shadow function, 0 (umbra) to 1 (sunlit)
%                                   .mass_kg    the spacecraft mass at t [kg]
%                                   .rotationBodyToGcrs  3x3
%                                   .densityScale  the Drag.DensityScale factor (1 without one)
%                                   It exists to pin WHERE the native path and Model.accel
%                                   differ rather than only that they do, which is what the
%                                   parity tests need when a bound moves. Requires 'Native',
%                                   true and a prepared source; raises inputNative otherwise.
%   ep = epochAt(obj, t, m)         The referenceSystem epoch (TAI) of the integrator offsets t
%                                   [s from 'Epoch']: t scalar (repeated m times) or 1xm
%                                   (elementwise), so a caller can label a propagated arc with the
%                                   same time scale the tables were built on.
%
% ERRORS
%   NonGravForces:DynamicsSource:inputModel     model is not a scalar NonGravForces.Model; Thermal.Model
%                                               transient without 'ThermalOrbit'; the Model lacks what
%                                               its options need (Eop, the attitude provider, SpaceWeather,
%                                               Ceres, DensityScale, Exponential)
%   NonGravForces:DynamicsSource:inputNative    the native path cannot serve the Model (geom.selfShadow
%                                               raycast; a non-slerp attitude provider), Thermal.Model
%                                               transient with 'Native' false, or diagnostics() without
%                                               'Native'
%   NonGravForces:DynamicsSource:inputRange     'Parameters' outside cdScale/crScale; 'Margin_s' < 0 or
%                                               not finite; 'TableStep_s' or 'ThermalStep_s' <= 0 or
%                                               not finite
%   NonGravForces:DynamicsSource:inputShape     accel() given a non-scalar or non-finite t, or R and V
%                                               that are not 3xm of the same size
%   NonGravForces:DynamicsSource:unsupportedOption  Erp.Backend ceresClimatology or Drag.Density dtm2020,
%                                               which have no native evaluator; use Model.accel or series instead
%   NonGravForces:DynamicsSource:inputEpoch     no 'Epoch' (or a zoned one), or a context Epoch that disagrees
%   NonGravForces:DynamicsSource:inputGravity   'Gravity' is not a gjToolbox.DynamicsSource, or (Native)
%                                               publishes no NativeEntry
%   NonGravForces:DynamicsSource:depMissing     the rhs MEX is not built (Native), or Sun.Source rs.de440
%                                               without the Model's 'Ephemeris'. Without gjToolbox the
%                                               class does not load at all (MATLAB's own error)
%   NonGravForces:DynamicsSource:dataRange      the attitude nodes or 'ThermalOrbit' do not cover the
%                                               tables' span (the stencil span plus 'Margin_s' plus one
%                                               'TableStep_s' on each side, on the table grid); a
%                                               space-weather file that does not cover it raises
%                                               io.spaceWeather's own error
%   NonGravForces:rhsGateway:inputSetup         prepare() with 64 native contexts alive -> release()
%                                               sources you no longer use
%   NonGravForces:rhsGateway:depModelLeftOut    prepare() of a Model with Drag.Density msis21 or Drag.Wind
%                                               hwm14 on an evaluator built without that model's source
%                                               (3.1.0; NonGravForces.buildMex's report .withoutModels)
%   NonGravForces:rhsGateway:dataRange          native evaluation outside its domain: t outside the tables,
%                                               a UTC day without a density scale, a height too far
%                                               outside Swarm's bracket, hwm14 below the ellipsoid
%   NonGravForces:rhsGateway:numericModel       native evaluation failed otherwise (e.g. the gravity entry)
%   NonGravForces:rhsGateway:inputShape         accel() given more columns than the run's 'MaxColumns' (the
%                                               native block buffers are sized by it)
%   NonGravForces:rhsGateway:inputClass         accel() given t, R or V that are not real double (single, say)
%   gjToolbox:dynamics:notPrepared              accel() before prepare()
%   gjToolbox:plan:restartInStartup             (gjToolbox >= 0.11) the arc starts within the startup's
%                                               reach of a declared restart (a 3-hour UTC driver-bin edge)
%                                               -> move the start away from the edge
%   gjToolbox:plan:restartSpacing               (gjToolbox >= 0.10) a declared restart lies too close to
%                                               the arc's end -> move the end away from the edge
%
% REFERENCES
%   gjToolbox.DynamicsSource (the frozen interface) and gj_native.h (ABI 1; odeSuite's mex/);
%   HANDOVER.md Part G LP-C, WP-C9.
%
% EXAMPLE
%   % The committed 2020-01-01 GRACE-C excerpt (600 s), the standard preset without the observed
%   % density scale (which would need Swarm and CLS files); its transient walls are integrated along
%   % the excerpt's own GNV1B, so the margin is kept small enough to stay inside it.
%   f = @(varargin) fullfile(fileparts(which('setup_NonGravForces')), 'data', varargin{:});
%   eop = referenceSystem.readEop(f('eop', 'finals2000A_2019-09_2020-03.all'));
%   sw = NonGravForces.io.spaceWeather(f('spaceweather', 'SW-All_2019-09_2020-03.csv'));
%   [ep, r, v] = NonGravForces.io.readGNV1B(f('samples', 'GNV1B_2020-01-01_C_04.txt'), 'Eop', eop);
%   [eq, q] = NonGravForces.io.readSCA1B(f('samples', 'SCA1B_2020-01-01_C_04.txt'));
%   M = NonGravForces.Model(NonGravForces.geom.graceFO("C"), NonGravForces.optionSet("model", "Preset", "standard", "Drag.DensityScale", "none"), ...
%       'Attitude', NonGravForces.geom.AttitudeProvider(eq, q), 'Eop', eop, 'SpaceWeather', sw);
%   e1 = referenceSystem.daySecondToEpoch([ep.day(1) ep.sec(1)], ep.scale);
%   tai = referenceSystem.epochTo(referenceSystem.convertTimeScale(e1, "TAI"), "datetime");
%   src = NonGravForces.app.DynamicsSource(M, 'Epoch', tai, 'Margin_s', 30, 'ThermalOrbit', struct('epoch', ep, 'r', r, 'v', v));
%   src = src.prepare(struct('StencilSpan', [120 420], 'MaxColumns', 1));
%   a = src.accel(180, r(:, 181), v(:, 181))                % m/s^2, GCRS, at the GNV1B epoch 181
%   d = src.diagnostics(180, r(:, 181), v(:, 181));
%   src = src.release();
%
% See also NonGravForces.Model, gjToolbox.DynamicsSource, NonGravForces.buildMex.
%
% KEYWORDS integrator dynamics source native entry gauss-jackson orbit integration
% Created 2026-09-16 by Claude Opus 5 (Anthropic); 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
    properties (SetAccess = protected)
        StateSize = 3
        ParameterRule = "none"
    end
    properties (SetAccess = private)
        model
        epoch datetime = NaT
        attitudeSource (1,1) string = "provider"
        alongVelocity (1,1) logical = true
        parameters string = strings(1, 0)
        native (1,1) logical = true
        gravity = []
        margin_s (1,1) double = 3600
        tableStep_s (1,1) double = 60
        thermalStep_s (1,1) double = 5
        thermalOrbit struct = struct()
        Vectorized (1,1) logical = true
        tables struct = struct('prepared', false)
    end
    properties (Constant, Access = private)
        % The space-weather file resolves its drivers (ap3) in 3-hour UTC bins.
        binLength_s = 10800
    end
    methods
        function obj = DynamicsSource(model, varargin)
            arguments
                model
            end
            arguments (Repeating)
                varargin
            end
            [nv, dataPairs] = NonGravForces.internal.optionsEntry( ...
                "DynamicsSource", ["Gravity" "ThermalOrbit"], varargin);
            data = dataArguments_DynamicsSource(dataPairs{:});
            for dataName = string(fieldnames(data))'
                nv.(dataName) = data.(dataName);
            end
            unit = "DynamicsSource";
            if ~isa(model, 'NonGravForces.Model') || ~isscalar(model)
                NonGravForces.fail(unit, "inputModel", "model must be a scalar NonGravForces.Model -> build one with NonGravForces.Model(macro, options, ...)");
            end
            localRefuseUnservable(model.options, nv);
            if any(~ismember(nv.Parameters, ["cdScale", "crScale"]))
                NonGravForces.fail(unit, "inputRange", "'Parameters' may name cdScale and crScale -> got %s", strjoin(nv.Parameters, ", "));
            end
            if ~isempty(nv.Gravity) && ~isa(nv.Gravity, 'gjToolbox.DynamicsSource')
                NonGravForces.fail(unit, "inputGravity", "'Gravity' must be a gjToolbox.DynamicsSource -> the gravity field belongs to its own toolbox (this one computes non-gravitational forces only)");
            end
            if isnat(nv.Epoch) || ~isempty(nv.Epoch.TimeZone)
                NonGravForces.fail(unit, "inputEpoch", "'Epoch' must be an unzoned TAI datetime -> the same one gjToolbox.Options carries; it is never assumed");
            end
            if ~(nv.Margin_s >= 0) || ~(nv.TableStep_s > 0) || ~(nv.ThermalStep_s > 0) || ~all(isfinite([nv.Margin_s nv.TableStep_s nv.ThermalStep_s]))
                NonGravForces.fail(unit, "inputRange", "'Margin_s' must be finite and >= 0, and 'TableStep_s', 'ThermalStep_s' finite and > 0 -> got %g, %g and %g", nv.Margin_s, nv.TableStep_s, nv.ThermalStep_s);
            end
            obj.model = model;
            obj.epoch = nv.Epoch;
            obj.attitudeSource = localAttitudeSource(nv);
            obj.alongVelocity = nv.AlongVelocity;
            obj.parameters = string(nv.Parameters(:))';
            obj.native = nv.Native;
            obj.gravity = nv.Gravity;
            obj.margin_s = nv.Margin_s;
            obj.tableStep_s = nv.TableStep_s;
            obj.thermalStep_s = nv.ThermalStep_s;
            obj.thermalOrbit = nv.ThermalOrbit;
            obj.ParameterRule = strjoin(["fixed", obj.parameters], " ");
        end

        function obj = prepare(obj, context)
            %PREPARE Bind to one run: the tables, the native entry, the breakpoints and the spec.
            %   Reads context.Epoch, .StencilSpan (else .Span), .MaxColumns and .Grid; see the class help.
            arguments
                obj (1,1) NonGravForces.app.DynamicsSource
                context struct = struct()
            end
            unit = "DynamicsSource";
            if isfield(context, 'Epoch') && isa(context.Epoch, 'datetime') && ~isnat(context.Epoch) && context.Epoch ~= obj.epoch
                NonGravForces.fail(unit, "inputEpoch", "the run's epoch %s is not this source's %s -> construct the source with the run's epoch", string(context.Epoch), string(obj.epoch));
            end
            span = [0 0];
            if isfield(context, 'StencilSpan') && numel(context.StencilSpan) == 2
                span = double(context.StencilSpan);
            elseif isfield(context, 'Span') && numel(context.Span) == 2
                span = double(context.Span);
            end
            span = [min(span) max(span)] + [-obj.margin_s, obj.margin_s];
            maxCols = 1;
            if isfield(context, 'MaxColumns') && ~isempty(context.MaxColumns)
                maxCols = max(1, double(context.MaxColumns));
            end
            grid = [];
            if isfield(context, 'Grid') && ~isempty(context.Grid)
                grid = context.Grid;
            end
            if ~isempty(obj.gravity)
                obj.gravity = obj.gravity.prepare(context);
            end
            tbl = obj.buildTables(span, maxCols, grid);
            obj.tables = tbl;
            obj.Breakpoints = tbl.breakpoints;
            obj.BreakpointKinds = repmat("restart", 1, numel(tbl.breakpoints));
            p = numel(obj.parameters);
            obj.ParameterSpec = struct('Count', p, 'ActiveFrom', -inf(1, p), 'ActiveTo', inf(1, p), ...
                'Id', "NonGravForces:" + strjoin([obj.parameters, string(obj.model.options.Preset)], ","));
            obj.NativeEntry = tbl.entry;
            obj.NativeGradient = [];
            if obj.native
                obj.NativeGradient = tbl.gradientEntry;
            end
            obj.IsPrepared = true;
        end

        function A = accel(obj, t, R, V)
            %ACCEL The GCRS acceleration of an n-by-m block at t, from the entry or from Model.accel.
            obj.requirePrepared();
            if ~(isscalar(t) && isfinite(t)) || size(R, 1) ~= 3 || ~isequal(size(R), size(V))
                NonGravForces.fail("DynamicsSource", "inputShape", "accel takes a finite scalar t and 3xm R and V of the same size -> got t of size %s, R %s and V %s", mat2str(size(t)), mat2str(size(R)), mat2str(size(V)));
            end
            if obj.native
                A = rhsGateway('accel', obj.tables.handle, t, R, V);
                return
            end
            m = size(R, 2);
            ep = obj.epochAt(t, m);
            q = [];
            if obj.attitudeSource == "nominal"
                q = NonGravForces.geom.AttitudeProvider.nominal(R, V, obj.alongVelocity);
            end
            A = obj.model.accel(ep, R, V, q, 'Frame', "gcrs");
            if ~isempty(obj.gravity)
                A = A + obj.gravity.accel(t, R, V);
            end
        end

        function tf = hasGradient(obj)
            %HASGRADIENT True when 'Parameters' were declared (without them the integrator's own fallback serves).
            tf = ~isempty(obj.parameters);
        end

        function tf = declaresNativeGradient(obj)
            %DECLARESNATIVEGRADIENT True on the native path, which publishes its gradient at prepare.
            tf = obj.native;
        end

        function [Gr, Gv, Gp] = gradient(obj, t, r, v)
            %GRADIENT Central differences of THIS source for Gr and Gv; Model's analytic parameter partials for Gp.
            %   On the native path Gr and Gv come from the C evaluator's own central differences
            %   (rhsGateway 'gradient', the same scheme as stateJacobian); Gp stays Model.partials.
            obj.requirePrepared();
            if obj.native
                [Gr, Gv] = rhsGateway('gradient', obj.tables.handle, t, r(:), v(:));
            else
                Gr = obj.stateJacobian(t, r, v, "r");
                Gv = obj.stateJacobian(t, r, v, "v");
            end
            p = numel(obj.parameters);
            Gp = zeros(3, p);
            if p > 0
                ep = obj.epochAt(t, 1);
                q = [];
                if obj.attitudeSource == "nominal"
                    q = NonGravForces.geom.AttitudeProvider.nominal(r, v, obj.alongVelocity);
                end
                J = obj.model.partials(ep, r, v, q, 'WithRespectTo', obj.parameters, 'Frame', "gcrs");
                Gp = reshape(J, 3, p);
            end
        end

        function obj = release(obj)
            %RELEASE Free the native context; the entry must not outlive it.
            if isfield(obj.tables, 'handle') && ~isempty(obj.tables.handle)
                try
                    rhsGateway('destroy', obj.tables.handle);
                catch
                    % release runs under onCleanup and must not throw
                end
            end
            obj.tables = struct('prepared', false);
            obj.NativeEntry = [];
            obj.NativeGradient = [];
            if ~isempty(obj.gravity)
                obj.gravity = obj.gravity.release();
            end
            obj.IsPrepared = false;
        end

        function d = diagnostics(obj, t, r, v)
            %DIAGNOSTICS What the native evaluator computed on the way to one acceleration.
            %   For diagnosing a parity difference against Model.accel's info, and for the tests that
            %   pin WHERE two implementations differ rather than only that they do. The forces are in
            %   the BODY frame; see the class help for every field's unit.
            obj.requirePrepared();
            if ~obj.native
                NonGravForces.fail("DynamicsSource", "inputNative", "diagnostics reads the native evaluator -> construct with 'Native', true");
            end
            x = rhsGateway('diagnose', obj.tables.handle, t, r(:), v(:));
            d = struct('drag', x(1:3), 'radiation', x(4:6), 'thermal', x(7:9), 'rho', x(10), ...
                'species', x(11:18), 'Tgas_K', x(19), 'vrel_body', x(20:22), 'lla', x(23:25), ...
                'nu', x(26), 'mass_kg', x(27), 'rotationBodyToGcrs', reshape(x(28:36), 3, 3), 'densityScale', x(37));
        end

        function ep = epochAt(obj, t, m)
            %EPOCHAT The referenceSystem epoch (TAI) of the offsets t: scalar t repeated m times, or 1xm t.
            e0 = referenceSystem.datetimeToEpoch(obj.epoch, "TAI");
            ep = referenceSystem.daySecondToEpoch([repmat(double(e0.day), m, 1), double(e0.sec) + t(:) .* ones(m, 1)], "TAI");
        end
    end

    methods (Hidden)
        function s = nativeSetup(obj)
            %NATIVESETUP The setup struct a prepared native source hands rhsGateway('create') (3.1.0).
            %   For a test that builds a variant of the evaluator into a folder of its own
            %   (NonGravForces.buildMex 'OutputFolder') and creates a context of it from the same
            %   tables: the gateway in use is held open by every MATLAB that loaded it.
            if ~obj.native || ~obj.tables.prepared
                NonGravForces.fail("DynamicsSource", "inputNative", "nativeSetup needs a prepared source on the native path -> construct with 'Native', true and call prepare");
            end
            s = obj.packNative(obj.tables);
        end
    end
    methods (Access = private)
        function s = packNative(obj, tbl)
            %PACKNATIVE The setup struct of rhsGateway('create'): constants, options and tables.
            M = obj.model;
            envDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), '+env', 'private');
            s = localPackConstants(M);
            s = localPackOptions(s, M);
            s = localPackTables(s, tbl, obj, envDir);
        end

        function G = stateJacobian(obj, t, r, v, wrt)
            % Central differences of this source's own acceleration with respect to r or v (wrt "r" or
            % "v"), which is what makes the gradient honest whichever path accel() takes.
            base = (wrt == "r") * norm(r) + (wrt == "v") * norm(v);
            h = eps^(1/3) * max(base, 1);
            G = zeros(3, 3);
            for i = 1:3
                d = zeros(3, 1); d(i) = h;
                if wrt == "r"
                    G(:, i) = (obj.accel(t, r + d, v) - obj.accel(t, r - d, v)) / (2 * h);
                else
                    G(:, i) = (obj.accel(t, r, v + d) - obj.accel(t, r, v - d)) / (2 * h);
                end
            end
        end

        function tbl = buildTables(obj, span, maxCols, grid)
            %BUILDTABLES Every time-only quantity of the run, from the same units Model.accel calls.
            unit = "DynamicsSource";
            M = obj.model;
            o = M.options;
            if isempty(M.eop)
                NonGravForces.fail(unit, "inputModel", "the Model needs 'Eop' -> the rotation and the co-rotation come from it");
            end
            dt = obj.tableStep_s;
            t0 = floor(span(1) / dt) * dt - dt;
            nT = max(4, ceil((span(2) - t0) / dt) + 1);   % one node past the span is what a cubic needs
            tTab = t0 + (0:nT-1) * dt;
            e0 = referenceSystem.datetimeToEpoch(obj.epoch, "TAI");
            epTab = referenceSystem.daySecondToEpoch([repmat(double(e0.day), nT, 1), double(e0.sec) + tTab(:)], "TAI");
            [Rm, Rd] = referenceSystem.rotationItrsToGcrs(epTab, 'Eop', M.eop);
            tbl = struct('prepared', true, 't0', t0, 'dt', dt, 'nT', nT);
            tbl.R = reshape(Rm, 9, nT);
            tbl.Rdot = reshape(Rd, 9, nT);
            ephArgs = {};
            if o.Sun.Source == "rs.de440"
                if isempty(M.ephemeris)
                    NonGravForces.fail(unit, "depMissing", "Sun.Source rs.de440 needs the Model's 'Ephemeris' -> pass referenceSystem.readEphemeris(files) at construction");
                end
                ephArgs = {'Ephemeris', M.ephemeris};
            end
            rs = referenceSystem.geocentricBodyState("sun", epTab, ephArgs{:});
            rm = [];
            if o.Srp.LunarEclipse
                rm = referenceSystem.geocentricBodyState("moon", epTab, ephArgs{:});
            end
            tbl.sun = rs;
            tbl.moon = rm;
            % no ecliptic-normal table: SOLAARS-CF maps the oblateness along the spin axis (GCRS z), so the
            % native path needs nothing beyond the Sun
            tbl.mass = M.mass.at(epTab);
            tbl.tPanel = [];
            tbl.thT0 = 0; tbl.thDt = 0; tbl.thN = 0;
            if o.Thermal.Model == "transient"
                % The walls' own grid: a whole number of steps per table step, so it holds every table node.
                nSub = max(1, ceil(dt / obj.thermalStep_s));
                tbl.thDt = dt / nSub;
                tbl.thN = (nT - 1) * nSub + 1;
                tbl.thT0 = t0;
                tTh = t0 + (0:tbl.thN-1) * tbl.thDt;
                tTh(1:nSub:end) = tTab;                    % the shared nodes bit for bit
                tbl.tPanel = obj.thermalTable(e0, tTh);
            end
            % attitude
            tbl.attitude = obj.attitudeSource;
            tbl.tq = []; tbl.q = [];
            if obj.attitudeSource == "provider"
                if isempty(M.attitude)
                    NonGravForces.fail(unit, "inputModel", "attitude source 'provider' needs the Model's AttitudeProvider -> construct the Model with 'Attitude', or this source with 'AttitudeSource', nominal");
                end
                if M.attitude.method ~= "slerp"
                    NonGravForces.fail(unit, "inputNative", "the native evaluator interpolates attitude by slerp; this provider uses %s -> build the provider with 'Method', slerp", M.attitude.method);
                end
                [tbl.tq, tbl.q] = obj.attitudeNodes(e0, tTab([1 end]));
            end
            % 3-hour UTC driver bins
            tbl = obj.driverBins(tbl, e0, tTab([1 end]), grid);
            % CERES
            tbl.ceres = struct('nLat', 0, 'nLon', 0, 'nMonth', 0, 'latC', [], 'lonC', [], 'tMonth', [], 'rsut', [], 'rlut', [], 'rsdt', [], 'height', 0);
            if o.Erp.Backend == "ceres"
                if isempty(M.ceres)
                    NonGravForces.fail(unit, "inputModel", "Erp.Backend ceres needs the Model's 'Ceres' -> pass io.importCERES(files) at construction");
                end
                c = M.ceres;
                tbl.ceres = struct('nLat', numel(c.lat_deg), 'nLon', numel(c.lon_deg), 'nMonth', numel(c.mjd), ...
                    'latC', c.lat_deg(:)', 'lonC', c.lon_deg(:)', 'tMonth', c.mjd(:)', ...
                    'rsut', double(c.rsut), 'rlut', double(c.rlut), 'rsdt', double(c.rsdt), 'height', c.referenceHeight_m);
            end
            tbl = obj.scaleDays(tbl);
            tbl.maxColumns = maxCols;
            tbl.handle = [];
            tbl.entry = [];
            tbl.gradientEntry = [];
            if obj.native
                tbl = obj.createNative(tbl);
            end
        end

        function T = thermalTable(obj, e0, tTab)
            %THERMALTABLE The wall temperatures of Thermal.Model transient at the nodes tTab of their own grid:
            % Model.accel along 'ThermalOrbit', whose transient integration runs once from the steady state at the
            % orbit's first epoch, pchip'd onto the nodes (exact where a node is an orbit epoch). The C reads them by time.
            unit = "DynamicsSource";
            orb = obj.thermalOrbit;
            ep = orb.epoch;
            if string(ep.scale) ~= "TAI", ep = referenceSystem.convertTimeScale(ep, "TAI"); end
            ts = referenceSystem.secondsBetween(e0, ep);
            ts = ts(:)';
            if isempty(ts), ts = NaN; end
            if isnan(ts(1)) || ts(1) > tTab(1) || ts(end) < tTab(end) || any(diff(ts) <= 0) || ~isequal(size(orb.r), [3 numel(ts)]) || ~isequal(size(orb.v), size(orb.r))
                NonGravForces.fail(unit, "dataRange", "'ThermalOrbit' runs from %.1f to %.1f s and the tables need %.1f to %.1f s (the stencil span plus 'Margin_s' plus one 'TableStep_s' on each side, on the table grid) -> supply the reference orbit (3xK r and v, increasing epochs) over the whole stencil, or reduce 'Margin_s' or 'TableStep_s'", ...
                    ts(1), ts(end), tTab(1), tTab(end));
            end
            q = [];
            if obj.attitudeSource == "nominal"
                q = NonGravForces.geom.AttitudeProvider.nominal(orb.r, orb.v, obj.alongVelocity);
            end
            [~, info] = obj.model.accel(orb.epoch, orb.r, orb.v, q);
            T = pchip(ts, info.temperature_K, tTab);
        end

        function [tq, q] = attitudeNodes(obj, e0, window)
            %ATTITUDENODES The provider's nodes over the window, sign-continued exactly as
            % referenceSystem.interpolateQuaternions does before it interpolates.
            unit = "DynamicsSource";
            ap = obj.model.attitude;
            nodes = referenceSystem.convertTimeScale(ap.epochNodes, "TAI");
            tn = referenceSystem.secondsBetween(e0, nodes);
            tn = tn(:)';
            i0 = find(tn <= window(1), 1, 'last');
            i1 = find(tn >= window(2), 1, 'first');
            if isempty(i0) || isempty(i1)
                NonGravForces.fail(unit, "dataRange", "the attitude nodes run from %.1f to %.1f s and the run needs %.1f to %.1f s (the stencil span plus 'Margin_s' plus one 'TableStep_s' on each side, on the table grid) -> supply attitude over the whole stencil, or reduce 'Margin_s' or 'TableStep_s'", tn(1), tn(end), window(1), window(2));
            end
            idx = i0:i1;
            qn = ap.qNodes(:, idx);
            normalized = referenceSystem.normalizeQuaternion(qn);
            reversed = sum(normalized .* qn, 1) < 0;
            normalized(:, reversed) = -normalized(:, reversed);
            pairDot = sum(normalized(:, 2:end) .* normalized(:, 1:end-1), 1);
            stepSign = sign(pairDot);
            stepSign(stepSign == 0) = 1;
            q = normalized .* cumprod([1, stepSign]);
            tq = tn(idx);
        end

        function tbl = driverBins(obj, tbl, e0, window, grid)
            %DRIVERBINS The 3-hour UTC bins the space weather resolves: the calendar of each bin and,
            % for the drivers, edges aligned to the run's grid so that the declared breakpoints and the
            % model's switch are the same instant.
            unit = "DynamicsSource";
            M = obj.model;
            binLength_s = obj.binLength_s;
            needDrivers = M.options.Drag.Density ~= "exponential" || M.options.Drag.Wind == "hwm14";
            utc0 = referenceSystem.convertTimeScale(referenceSystem.daySecondToEpoch([double(e0.day) double(e0.sec) + window(1)], "TAI"), "UTC");
            secBin = floor(double(utc0.sec) / binLength_s) * binLength_s;
            startUtc = referenceSystem.daySecondToEpoch([double(utc0.day) secBin], "UTC");
            tStart = referenceSystem.secondsBetween(e0, referenceSystem.convertTimeScale(startUtc, "TAI"));
            nb = max(1, ceil((window(2) - tStart) / binLength_s) + 1);
            tbl.tb0 = tStart;
            tbl.nb = nb;
            edges = tStart + (0:nb) * binLength_s;
            if ~isempty(grid) && isa(grid, 'gjToolbox.Grid')
                % Node-aligned, so a declared breakpoint IS where the drivers change. The grid owns
                % its axis: its indexOf/offset pair rounds to the node, and nothing here rebuilds it.
                for k = 2:nb
                    if grid.contains(edges(k))
                        edges(k) = grid.offset(round(grid.indexOf(edges(k))));
                    end
                end
            end
            tbl.alignedEdges = edges;
            tbl.breakpoints = edges(2:end-1);
            tbl.breakpoints = tbl.breakpoints(tbl.breakpoints > window(1) + obj.margin_s & tbl.breakpoints < window(2) - obj.margin_s);
            [tbl.f107, tbl.f107a, tbl.ap7, tbl.ap3] = deal(zeros(1, nb), zeros(1, nb), zeros(7, nb), zeros(1, nb));
            [tbl.doy, tbl.yy, tbl.utcSecAtBin, tbl.utcDay] = deal(zeros(1, nb), zeros(1, nb), zeros(1, nb), zeros(1, nb));
            mid = referenceSystem.daySecondToEpoch([repmat(double(e0.day), nb, 1), double(e0.sec) + (tbl.tb0 + (0:nb-1)' * binLength_s + 1)], "TAI");
            utcMid = referenceSystem.convertTimeScale(mid, "UTC");
            start = referenceSystem.daySecondToEpoch([repmat(double(e0.day), nb, 1), double(e0.sec) + (tbl.tb0 + (0:nb-1)' * binLength_s)], "TAI");
            utcStart = referenceSystem.convertTimeScale(start, "UTC");
            dtStart = referenceSystem.epochTo(utcStart, "datetime");
            tbl.doy = double(day(dtStart(:)', 'dayofyear'));
            tbl.yy = mod(double(year(dtStart(:)')), 100);
            tbl.utcSecAtBin = double(utcStart.sec(:))';
            tbl.utcDay = double(utcStart.day(:))';
            if needDrivers
                if isempty(M.spaceWeather)
                    NonGravForces.fail(unit, "inputModel", "%s needs the Model's 'SpaceWeather' -> pass io.spaceWeather(file) at construction", M.options.Drag.Density);
                end
                q = M.spaceWeather.query(utcMid);
                tbl.f107 = q.f107(:)';
                tbl.f107a = q.f107a(:)';
                tbl.ap7 = q.apHistory;
                tbl.ap3 = q.apHistory(2, :);
            end
        end

        function tbl = scaleDays(obj, tbl)
            %SCALEDAYS Drag.DensityScale as one row per UTC day of the driver bins: Swarm's bracket where the
            % scale has one (the C interpolates it as env.densityScale does), else ONE factor for the day, taken
            % from the scale's own .at -- the driver scale's factor depends on the day alone, so the table holds
            % exactly what Model.accel evaluates. A day with neither stays "missing" and is refused by the
            % evaluator when a step reaches it, as Model.accel refuses it.
            tbl.nScaleDay = 0; tbl.scaleDay0 = 0; tbl.scale = [];
            M = obj.model;
            if M.options.Drag.DensityScale == "none"
                return
            end
            S = M.densityScale;
            if isempty(S)
                NonGravForces.fail("DynamicsSource", "inputModel", "Drag.DensityScale %s needs the Model's 'DensityScale' -> pass env.densityScale or env.densityDriverScale at construction", M.options.Drag.DensityScale);
            end
            days = min(tbl.utcDay):max(tbl.utcDay);
            tab = zeros(6, numel(days));                    % kinds of mex/ngfRhs.h: 0 missing, 1 Swarm's bracket, 2 one factor
            for k = 1:numel(days)
                noon = referenceSystem.daySecondToEpoch([days(k) 43200], "UTC");
                if any(S.kind == ["swarm" "combined"])
                    j = find(S.day == days(k), 1);
                    if ~isempty(j) && ~isnan(S.factorLow(j)) && ~isnan(S.factorHigh(j))
                        tab(:, k) = [1; 0; S.factorLow(j); S.factorHigh(j); S.hLow_m(j); S.hHigh_m(j)];
                        continue
                    end
                    if S.kind == "swarm", continue, end   % kind 0, missing
                    tab(:, k) = [2; S.fallback.at(noon, 0); 0; 0; 0; 0];
                else
                    tab(:, k) = [2; S.at(noon, 0); 0; 0; 0; 0];
                end
            end
            tbl.nScaleDay = numel(days); tbl.scaleDay0 = days(1); tbl.scale = tab;
        end

        function tbl = createNative(obj, tbl)
            %CREATENATIVE Hand the tables to the compiled evaluator and publish its entry.
            unit = "DynamicsSource";
            M = obj.model;
            here = fullfile(fileparts(mfilename('fullpath')), 'private');
            if ~isfile(fullfile(here, "rhsGateway." + mexext))
                NonGravForces.fail(unit, "depMissing", "the native evaluator %s is not built -> run NonGravForces.buildMex (target rhs, which needs gjToolbox for csrc/gj_native.h), or construct with 'Native', false", fullfile(here, "rhsGateway." + mexext));
            end
            if M.options.Geom.SelfShadow == "raycast"
                NonGravForces.fail(unit, "inputNative", "the native evaluator serves Geom.SelfShadow none and lut, not raycast (a ray cast per direction is not an integrator's inner loop) -> use lut, or construct with 'Native', false");
            end
            s = obj.packNative(tbl);
            [handle, entryPtr] = rhsGateway('create', s);
            tbl.handle = handle;
            tbl.entry = struct('AbiVersion', rhsGateway('abi'), 'EntryPtr', entryPtr, 'StateSize', 3, 'MaxColumns', tbl.maxColumns);
            gjToolbox.DynamicsSource.checkNativeEntry(tbl.entry, 3);
            % the context's gradient (Gr, Gv by stateJacobian's central differences, Gp exact), published for an
            % integrator's native variational stepping (gjToolbox's gj_native_gradient)
            tbl.gradientEntry = struct('AbiVersion', rhsGateway('gradientAbi'), ...
                'GradientPtr', rhsGateway('gradientEntry', handle), 'StateSize', 3, ...
                'Parameters', numel(obj.parameters));
            gjToolbox.DynamicsSource.checkNativeGradient(tbl.gradientEntry, 3);
            if ~isempty(obj.gravity) && ~isempty(obj.gravity.NativeEntry)
                rhsGateway('base', handle, obj.gravity.NativeEntry.EntryPtr);
            elseif ~isempty(obj.gravity)
                NonGravForces.fail(unit, "inputGravity", "'Gravity' publishes no NativeEntry, so the native evaluator cannot add it -> construct with 'Native', false, or give a gravity source with a native entry");
            end
        end
    end
end

function localRefuseUnservable(o, nv)
%LOCALREFUSEUNSERVABLE The constructor's refusals of options the native evaluator cannot serve.
% REFUSED AT CONSTRUCTION, not when the tables are packed: an option this evaluator cannot serve should
% cost the caller nothing to discover.
unit = "DynamicsSource";
if o.Thermal.Model == "transient"
    % The walls carry their temperatures from epoch to epoch, and the integrator calls accel
    % non-monotonically and repeatedly at one t: only a table integrated once along a reference
    % orbit can serve that, and only the native path reads one.
    if ~nv.Native
        NonGravForces.fail(unit, "inputNative", "Thermal.Model transient is served by the native evaluator's temperature table only (Model.accel would restart the walls from the steady state at every call) -> construct with 'Native', true and 'ThermalOrbit'");
    end
    if ~(isscalar(nv.ThermalOrbit) && all(isfield(nv.ThermalOrbit, {'epoch', 'r', 'v'})))
        NonGravForces.fail(unit, "inputModel", "Thermal.Model transient needs 'ThermalOrbit' (.epoch, .r, .v in GCRS, e.g. io.readGNV1B), along which prepare integrates the wall temperatures once -> pass the arc's reference orbit, starting well before it, or use Thermal.Model steadyState");
    end
end
% ceresClimatology: not a question of memory -- the native path already carries three EBAF grids of the
% same 180x360 size for Erp.Backend ceres. It would buy no physics: EBAF is also a 1-degree measured
% exitance, so over an integration span the two differ in their SOURCE and reference level, not in what they
% can express; what ceresClimatology uniquely offers (an epoch range of 1900-2101, provenance shared with
% GROOPS) is a post-processing concern. An integrator uses ceres where the months are in hand and knocke
% where they are not.
if o.Erp.Backend == "ceresClimatology"
    NonGravForces.fail(unit, "unsupportedOption", "Erp.Backend ceresClimatology has no native evaluator, by design: Erp.Backend ceres is the same 1-degree measured field and the native path serves it -> use ceres for an integrated arc, knocke if you do not hold the months, or ceresClimatology through Model.accel or series");
end
% DTM2020 has no native evaluator: mex/ngfRhs.c links the density models it evaluates, and CNES's
% subroutines were not added to it. Refused here, for the same reason as ceresClimatology: find() in
% localPackOptions would return empty and pack 0, "exponential".
if o.Drag.Density == "dtm2020"
    NonGravForces.fail(unit, "unsupportedOption", "Drag.Density dtm2020 has no native evaluator -> use msis00 or msis21 for an integrated arc, or dtm2020 through Model.accel or series");
end
end

function att = localAttitudeSource(nv)
%LOCALATTITUDESOURCE 'AttitudeSource'; "provider" when it is not given.
att = nv.AttitudeSource;
if att == ""
    att = "provider";
end
end

function s = localPackConstants(M)
%LOCALPACKCONSTANTS The physical constants, the ellipsoid and the macro model, as the native setup carries them.
c = NonGravForces.const();
ell = referenceSystem.ellipsoidParameters("WGS84");
o = M.options;
s = struct();
s.cLight = referenceSystem.iersConstants().speedOfLight; s.sigmaSB = c.sigmaSB; s.kB = c.kB;
s.au = c.au; s.Rsun = c.Rsun; s.Rmoon = c.Rmoon;
s.aEarth = ell.a; s.bEarth = ell.b; s.fEarth = ell.f; s.e2Earth = ell.e2; s.tsi = o.Srp.Tsi; s.amu = c.amu; s.eV = c.eV; s.torr = c.torr;
s.speciesMass = c.speciesMass(:)' / c.NA;
s.n = M.macro.n;
s.area = M.macro.A(:)'; s.normal = M.macro.N; s.centroid = M.macro.C;
s.optVis = M.macro.optVis; s.optIR = M.macro.optIR;
s.internalShare = [];
if o.Thermal.InternalPower_W > 0
    s.internalShare = M.macro.internalShare(:)';
end
s.rcm = M.macro.centreOfMass(:)';
end

function s = localPackOptions(s, M)
%LOCALPACKOPTIONS The Model's options as the native setup's enum codes and coefficients, and the shadow tables.
o = M.options;
s.gsi = double(find(["sentman","maxwell","constantCd"] == o.Drag.Gsi) - 1);
s.cd = o.Drag.Cd; s.specular = localOrZero(o.Drag.SpecularFraction); s.twK = o.Drag.Tw_K;
s.cdScale = o.Drag.CdScale; s.crScale = o.Srp.CrScale;
s.accommodation = double(find(["fixed","pilinski2010","pilinski2011","walker2014","sesam"] == o.Drag.Accommodation) - 1);
s.alphaFixed = localOrZero(o.Drag.Alpha); s.surfaceMassAmu = localOrZero(o.Drag.SurfaceMass_amu);
s.density = double(find(["exponential","msis00","msis21"] == o.Drag.Density) - 1);   % dtm2020 is refused at construction
s.expRho0 = 0; s.expH0 = 0; s.expH = 1;
if o.Drag.Density == "exponential"
    if isempty(M.exponential)
        NonGravForces.fail("DynamicsSource", "inputModel", "Drag.Density exponential needs the Model's 'Exponential' -> pass it at construction");
    end
    s.expRho0 = M.exponential.rho0_kg_m3; s.expH0 = M.exponential.h0_m; s.expH = M.exponential.H_m;
end
s.wind = double(find(["none","corotation","hwm14"] == o.Drag.Wind) - 1);
s.eclipse = double(find(["cylindrical","conical","solaarsCF"] == o.Srp.Eclipse) - 1);
s.lunar = double(o.Srp.LunarEclipse);
% ceresClimatology is refused at CONSTRUCTION (localRefuseUnservable), so find() below cannot be handed a
% name this enum lacks -- which would return empty and pack 0, i.e. "none": a Model that computes Earth
% radiation silently becoming one that does not.
s.erp = double(find(["none","pointSource","knocke","ceres"] == o.Erp.Backend) - 1);
s.nRings = 0; s.nSectors = 0;
if any(o.Erp.Backend == ["knocke", "ceres"])
    s.nRings = o.Erp.Grid(1); s.nSectors = o.Erp.Grid(2);
end
s.thermal = double(find(["none","steadyState","transient"] == o.Thermal.Model) - 1);   % transient is the table (mex/ngfRhs.h)
s.internalPower = o.Thermal.InternalPower_W;
s.shadow = double(o.Geom.SelfShadow == "lut");
s.lutResolution = o.Geom.LutResolution;
s.lut = [];
[s.nChi, s.nArc] = deal(0, 0);
[s.xChi, s.wChi, s.xArc, s.wArc] = deal([], [], [], []);
if s.shadow
    s.lut = M.lut.table.f;
    [s.xChi, s.wChi] = localGauss(12);
    [s.xArc, s.wArc] = localGauss(16);
    s.nChi = 12; s.nArc = 16;
end
% geom.flowShadow "table": the same table Model.accel reads (geom.flowShadow keeps it for the
% session), handed to C, which interpolates it in the same order and falls back exactly outside it.
[s.flowTable, s.ftN, s.ftNs, s.ftNShaded] = deal(0);
[s.ftHalfWidthTan, s.ftT0, s.ftH, s.ftS0, s.ftHs] = deal(0);
[s.ftShaded, s.ftPlus, s.ftMinus] = deal([]);
if s.shadow && o.Geom.FlowShadow == "table" && o.Drag.Gsi ~= "constantCd"
    tb = NonGravForces.geom.flowShadow(M.macro, [], [], 'Method', "table", 'TableOnly', true, 'Lut', M.lut.table);
    s.flowTable = 1; s.ftN = tb.n; s.ftNs = tb.ns; s.ftNShaded = numel(tb.shaded);
    s.ftHalfWidthTan = tb.halfWidthTan; s.ftT0 = tb.t0; s.ftH = tb.h; s.ftS0 = tb.s0; s.ftHs = tb.hs;
    s.ftShaded = double(tb.shaded); s.ftPlus = tb.plus; s.ftMinus = tb.minus;
end
end

function s = localPackTables(s, tbl, obj, envDir)
%LOCALPACKTABLES The run's time tables, attitude, drivers, CERES months and density-scale days, and the run's settings.
s.tPanel = tbl.tPanel;
s.thT0 = tbl.thT0; s.thDt = tbl.thDt; s.thN = tbl.thN;
s.t0 = tbl.t0; s.dt = tbl.dt; s.nT = tbl.nT;
s.R = tbl.R; s.Rdot = tbl.Rdot; s.sun = tbl.sun; s.moon = tbl.moon; s.mass = tbl.mass;
s.attitude = double(obj.attitudeSource == "nominal");
s.alongVelocity = double(obj.alongVelocity);
s.senseTranspose = double(referenceSystem.attitudeConvention().sense == "vector");
s.nq = size(tbl.q, 2); s.tq = tbl.tq; s.q = tbl.q;
s.nb = tbl.nb; s.tb0 = tbl.tb0; s.alignedEdges = tbl.alignedEdges;
s.f107 = tbl.f107; s.f107a = tbl.f107a; s.ap7 = tbl.ap7; s.ap3 = tbl.ap3;
s.doy = tbl.doy; s.yy = tbl.yy; s.utcSecAtBin = tbl.utcSecAtBin; s.utcDay = tbl.utcDay;
s.nLat = tbl.ceres.nLat; s.nLon = tbl.ceres.nLon; s.nMonth = tbl.ceres.nMonth;
s.latC = tbl.ceres.latC; s.lonC = tbl.ceres.lonC; s.tMonth = tbl.ceres.tMonth;
s.rsut = tbl.ceres.rsut; s.rlut = tbl.ceres.rlut; s.rsdt = tbl.ceres.rsdt; s.ceresHeight = tbl.ceres.height;
s.nScaleDay = tbl.nScaleDay; s.scaleDay0 = tbl.scaleDay0; s.scale = tbl.scale;
s.msis21Dir = char(string(envDir) + filesep);
s.hwm14Dir = char(envDir);
s.maxColumns = tbl.maxColumns;
s.params = double(obj.parameters == "crScale");    % the declared parameters in order: 0 cdScale, 1 crScale
end

function v = localOrZero(x)
%LOCALORZERO An option that is deliberately empty reaches C as a number the model never reads.
if isempty(x)
    v = 0;
else
    v = double(x);
end
end

function [x, w] = localGauss(n)
%LOCALGAUSS Gauss-Legendre nodes and weights, the same Golub-Welsch as geom.flowShadow's.
b = (1:n-1) ./ sqrt(4 * (1:n-1).^2 - 1);
[V, D] = eig(diag(b, 1) + diag(b, -1));
[x, i] = sort(diag(D));
x = x';
w = 2 * V(1, i).^2;
end

function data = dataArguments_DynamicsSource(data)
% The data this function takes by name: what is no option (options standard, section 2).
arguments
    data.Gravity = []
    data.ThermalOrbit struct = struct()
end
end
