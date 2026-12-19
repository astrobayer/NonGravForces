classdef Model
%MODEL Single point of access: non-gravitational forces, torques and partials.
%
%   M = NonGravForces.Model(macro, options, 'Eop', eop, 'SpaceWeather', sw)
%   M = NonGravForces.Model(macro, options, 'Attitude', att, 'Mass', 601.2, 'Eop', eop, 'SpaceWeather', sw)
%
%   [a, info]        = M.accel(epoch, r_gcrs, v_gcrs, q_body2gcrs)   % 3xK m/s^2, body frame
%   [tau, info]      = M.torque(epoch, r, v, q)                      % 3xK N m, body frame
%   [a, tau, info]   = M.evaluate(epoch, r, v, q)                    % both from ONE environment pass
%   T                = M.series(epoch, r, v, q)                      % timetable over chunks
%   [J, names, info] = M.partials(epoch, r, v, q, 'WithRespectTo', ["r","v","cdScale"])
%   B                = M.budget(epoch, r, v, q)                      % per-effect table
%
% METHOD INPUT ARGUMENTS (every method)
%   Name    Size  Type    Units  Description
%   ----    ----  ----    -----  -----------
%   epoch   1x1   struct  -      referenceSystem epoch struct of K epochs (.day .sec .scale, e.g. from
%                                io.readGNV1B or referenceSystem.daySecondToEpoch); the time of r, v, q
%   r       3xK   double  m      Position of the centre of mass, GCRS
%   v       3xK   double  m/s    Velocity, GCRS
%   q       4xK   double  -      Attitude, unit quaternion BODY->GCRS, SCALAR FIRST [q0; q1; q2; q3]
%                                (io.readSCA1B's second output; geom.AttitudeProvider.at). Optional:
%                                [] (default) asks the Model's 'Attitude' provider.
%
% METHOD NAME-VALUE ARGUMENTS
%   Every method takes 'Frame', "body" (default) or "gcrs". These are the rest.
%
%   Method      Name           Size   Type    Units   Description
%   ------      ----           ----   ----    -----   -----------
%   torque      B_body         3xK    double  T       Magnetic field at the satellite, BODY frame.
%   evaluate                                          Required by the magnetic torque and by nothing
%                                                     else; default [] and the term is omitted. Get
%                                                     it from env.magneticField, rotated to the body.
%   torque      Dipole_Am2     3x1    double  A m^2   Residual magnetic dipole of the spacecraft,
%   evaluate                                          body frame; default []. The torque is
%                                                     m x B, so BOTH of these are needed or neither
%                                                     is: one alone leaves the term out silently.
%                                                     Torques.Magnetic must also be true.
%   accel       T0_K           Nx1    double  K       Initial panel temperatures for a TRANSIENT
%   torque                                            thermal model (the standard preset), one per
%   evaluate                                          panel; default [] and the steady state at the
%                                                     call's FIRST epoch is the start, so pass the
%                                                     last column of info.temperature_K to carry
%                                                     the walls from one call into the next (series
%                                                     does this between its chunks). Ignored by
%                                                     Thermal.Model "none" and "steadyState".
%                                                     torque takes it since 1.1.0 (before, its walls
%                                                     always started from the steady state).
%   accel       DensityFactor  1xK    double  -       A positive factor per epoch on the density and
%                                                     every species density, applied after the
%                                                     Model's own 'DensityScale'; default [] (none).
%                                                     For app.densityInversion's iteration under a
%                                                     computed accommodation, where the gas force is
%                                                     not linear in the density.
%   series      Quantities     1xQ    string  -       "accel" (default), "torque", or both. Selects
%                                                     which columns the timetable carries; a torque
%                                                     column costs the torque reduction, which accel
%                                                     alone does not pay for.
%   partials    Method         1x1    string  -       "" (default: the Options' Partials.Method),
%                                                     "analytic" or "finiteDiff". analytic uses
%                                                     kernel.partials' closed forms; finiteDiff is a
%                                                     central difference in the parameter, for
%                                                     cross-checking the analytic form. A complex
%                                                     step is NOT offered and is refused by name:
%                                                     MATLAB's erf, erfc and every norm in the chain
%                                                     discard the imaginary part (measured
%                                                     2026-09-08).
%   partials    WithRespectTo  1xP    string  -       Any of "r", "v" (default ["r" "v"]),
%                                                     "cdScale", "crScale", "alpha". alpha is
%                                                     refused unless Drag.Accommodation is
%                                                     "fixed" (every other model computes its own),
%                                                     and under finiteDiff when it sits on the edge
%                                                     of [0, 1]. Under Thermal.Model "transient"
%                                                     the r and v columns hold the call's own wall
%                                                     temperatures fixed: the walls carry the
%                                                     arc's HISTORY, not a function of the state
%                                                     at that epoch, so d a_k / d x_k has no
%                                                     thermal part and does not depend on where
%                                                     the call started (as the native gradient of
%                                                     app.DynamicsSource, whose temperatures are a
%                                                     table in time).
%
%   The Model owns the packed macro model, the attitude provider, the mass, the
%   Earth-orientation, space-weather, ephemeris and CERES sources, the resolved
%   Options and the self-shadow table. It computes forces and torques and nothing
%   else: time, frames and attitude kinematics are referenceSystem, reading is
%   gracefoReading, integration is gjToolbox (through app.DynamicsSource).
%
%   ONE KERNEL (principle P2). accel and torque are two reductions of the same
%   per-panel force array F_k: F = sum_k F_k and tau = sum_k (c_k - r_cm) x F_k,
%   computed once per epoch. budget is the same array kept per effect instead of
%   summed, and it adds back to accel bitwise. evaluate returns both reductions
%   from one pass; series uses it when both are asked for.
%
%   WHAT IT COMPOSES, in order, per epoch:
%     1. the relative velocity            env.wind (co-rotation from referenceSystem)
%     2. the geodetic height              referenceSystem.cartesianToGeodetic on the ITRS position
%     3. density and composition          env.density with the space-weather drivers, times the observed
%                                         daily scale when Drag.DensityScale is "swarm" (env.densityScale,
%                                         observed), "driver" (env.densityDriverScale, predicted) or
%                                         "combined" (env.densityScale with 'Fallback', the standard preset)
%     4. the radiation source list        env.radiationSources (Sun, Earth tiles, eclipse)
%     5. occlusion                        geom.selfShadow per radiation source; geom.flowShadow for the gas
%                                         (Method "table" when Geom.FlowShadow is "table", the standard preset)
%     6. panel temperatures               geom.thermalState with the per-source occlusion (steady state,
%                                         or integrated over the call's epochs for "transient")
%     7. accommodation                    kernel.accommodation (fixed, pilinski2010/2011, walker2014, sesam)
%     8. per-panel forces                 kernel.dragPanelForce, radiationPanelForce, thermalRecoil
%     9. reductions                       kernel.assemble, and kernel.bodyTorques for the torque
%   Every step is the unit that owns that fact; the Model adds no physics.
%   Changed 2026-09-15: steps 5 and 6 occlude the gas by its own flux and heat each panel
%   through each source's own occlusion (HANDOVER LP-C, F1 and F2).
%
%   FRAME. Results are BODY frame by default (principle P4: the body frame is
%   what an accelerometer reads and what the sensor layer maps from). Pass
%   'Frame', "gcrs" for the inertial frame, which is what an integrator wants.
%
% CONSTRUCTOR INPUTS
%   Name     Size  Type                            Units  Description
%   ----     ----  ----                            -----  -----------
%   macro    1x1   NonGravForces.geom.MacroModel   -      Packed panel geometry
%   options  1x1   struct                          -      Options of the target "model" (NonGravForces.optionSet),
%                                                          complete or not: completed and checked here.
%                                                          Default: the preset "standard", which evaluates
%                                                          only with 'DensityScale'
%
% CONSTRUCTOR NAME-VALUE ARGUMENTS
%   Name          Size  Type            Units  Description
%   ----          ----  ----            -----  -----------
%   Attitude      1x1   AttitudeProvider -     BODY->GCRS quaternions, used when a method is
%                                              called without q. Default [].
%   Mass          1x1   double|struct   kg     A constant mass, or an io.massModel result.
%                                              Default: the macro model's mass_kg (geom.graceFO
%                                              carries the handbook value); a macro model without
%                                              one is REFUSED, never given GRACE-C's (LP-C F10).
%   Eop           1x1   struct          -      referenceSystem.readEop result or a file path.
%                                              REQUIRED to evaluate: the geodetic height needs
%                                              the ITRS rotation and the co-rotation its rate.
%   SpaceWeather  1x1   struct          -      io.spaceWeather result. Required by msis00, msis21 and dtm2020,
%                                              and by Drag.Wind "hwm14".
%   Ephemeris     1x1   struct          -      referenceSystem.readEphemeris result, required
%                                              when Sun.Source is "rs.de440".
%   Exponential   1x1   struct          -      .rho0_kg_m3 .h0_m .H_m, required when
%                                              Drag.Density is "exponential".
%   Ceres         1x1   struct          -      io.importCERES result, required when Erp.Backend is "ceres".
%   Climatology   1x1   struct          -      .albedo and .longwave io.importGroopsGrid results,
%                                              required when Erp.Backend is "ceresClimatology".
%   DensityScale  1x1   struct          -      env.densityScale result (Drag.DensityScale "swarm"; with
%                                              'Fallback' "combined") or env.densityDriverScale result
%                                              ("driver"), required by those (so by the standard preset)
%                                              and refused otherwise; its kind must match the option and it
%                                              must have been formed for this Model's Drag.Density. Density and every species
%                                              density are multiplied by S.at(epoch, geodetic height), so
%                                              the gas force scales exactly (it is linear in them).
%
% PROPERTIES (read-only; set at construction)
%   macro (geom.MacroModel), options (struct of the target "model", NonGravForces.optionSet), attitude (AttitudeProvider or []), mass (struct:
%   .kind .value_kg .source .at(epoch) -> 1xK kg, or an io.massModel result), eop, spaceWeather,
%   ephemeris, exponential, ceres, climatology, densityScale (the constructor's name-value arguments
%   as given), lut (struct: .built, .table the self-shadow look-up table of geom.selfShadow), and
%   provenance (the record of the construction, NonGravForces.provenance).
%
% OUTPUT ARGUMENTS (accel / torque / evaluate)
%   Name     Size   Type    Units          Description
%   ----     ----   ----    -----          -----------
%   a        3xK    double  m/s^2          acceleration, in 'Frame' (body by default)
%   tau      3xK    double  N m            torque about the centre of mass, in 'Frame'
%   info     1x1    struct  -              .frame (string), .K (number of epochs),
%                                          .drag .radiation .thermal 3xK, in 'Frame': the
%                                          ACCELERATION per effect [m/s^2] (accel, evaluate;
%                                          torque's per-effect torques under these names were
%                                          removed in 2.0.0: read info.torque),
%                                          .torque (torque, evaluate) .drag .radiation .thermal
%                                          3xK [N m], .bodyTorque (torque, evaluate) 3xK [N m]
%                                          the gravity-gradient and magnetic torques,
%                                          .rho 1xK [kg/m^3] total mass density (scaled),
%                                          .nu 1xK [-] Sun shadow factor 0 (umbra)..1 (sunlit),
%                                          .mass_kg 1xK [kg], .vrel_body 3xK [m/s] the gas-relative
%                                          velocity in the BODY frame, .nSources [-] the number M of
%                                          radiation sources (Sun and Earth tiles; the old name
%                                          .sources was removed in 2.0.0), .temperature_K NxK [K] panel
%                                          temperatures, .flowShadow (geom.flowShadow's struct, []
%                                          without self-shadowing), .accommodation
%                                          (kernel.accommodation's struct, [] for constantCd),
%                                          .lla 3xK [rad; rad; m] geodetic latitude, longitude,
%                                          height above WGS-84, .densityFactor 1xK [-] the daily
%                                          density scale applied (ones with Drag.DensityScale "none";
%                                          its old name .densityScale was removed in 2.0.0), .backends (the
%                                          models evaluated), .provenance
%   OUTPUT (series / budget / partials)
%   T        timetable            one row per epoch: ax ay az [m/s^2] and/or tx ty tz [N m]
%   B        table                rows drag, radiation, thermal, total; rms_x..rms_z,
%                                 max_x..max_z, rms_norm [m/s^2]
%   J        3xPxK double         d a / d parameter, one column per entry of names
%   names    1xP   string         "rx" "ry" "rz" "vx" "vy" "vz" and the scalar parameters
%   info     1x1   struct         .method .frame .stateStep .scalarParameters (the scalar
%                                 parameters differentiated, in 'WithRespectTo' order; the old
%                                 .analytic was removed in 2.0.0) .K .provenance
%
% ACCURACY
%   The Model adds no approximation: every number comes from the unit that owns
%   it, and each of those states its own error. What the Model does own is the
%   ORDER, which is fixed above, and the resolved options, which travel in
%   info.provenance (rule R2). The dominant error is the thermospheric density,
%   10-30 % (HANDOVER Part C.4), not anything here. One choice is the Model's: a
%   transient thermal model starts the walls from the steady state at the first epoch
%   of each call unless 'T0_K' is given (series carries them across its chunks), so
%   a short call carries a start-up error that geom.thermalState's time constants set,
%   and it is NOT small: on the 30-min 2020-01-01 GRACE-C excerpt (standard preset) a
%   call started at the steady state differs in its thermal recoil from one integrated
%   from 300-1200 s earlier by 1.9e-9 to 5.9e-9 m/s^2 at its first epoch -- as large as
%   the recoil itself (3e-9 to 6e-9) -- and still by 50-75 % of that 600 s later (e-folding
%   ~1000-1500 s). Start a call a few thousand seconds before the epochs that matter, or
%   pass 'T0_K'. Model.partials holds the walls for r and v (see the method table).
%   Cost per epoch is recorded by tools/benchmark.m.
%
% ERRORS
%   NonGravForces:Model:inputMacro      macro is not a MacroModel
%   NonGravForces:Model:inputOptions    options is not a scalar struct, or contradicts the macro model or the
%                                       density scale (internal power without shares; a 'DensityScale' with
%                                       Drag.DensityScale "none", of the other kind, or formed for another Drag.Density)
%   NonGravForces:options:*             options that are incomplete are completed, and what they contradict in
%                                       THEMSELVES is refused by NonGravForces.optionSet, which the constructor
%                                       calls: :unknownName, :notAllowed, :badRange, :rule (alpha beside a
%                                       non-fixed accommodation, maxwell without a specular fraction, walker2014
%                                       without a surface mass, Geom.FlowShadow table beside SelfShadow raycast)
%   NonGravForces:Model:inputMass       no 'Mass' and no mass on the macro model, or 'Mass' not a positive mass / massModel
%   NonGravForces:Model:inputState      epoch, r, v or q disagree in size, or are not finite, or the attitude
%                                       provider returned the wrong number of quaternions, or 'DensityFactor' is not
%                                       1xK, finite and positive
%   NonGravForces:Model:inputAttitude   no q was given and the Model has no attitude provider
%   NonGravForces:Model:dependEop       evaluated without 'Eop'
%   NonGravForces:Model:dependWeather   evaluated without 'SpaceWeather' for the density backend or for Drag.Wind hwm14
%   NonGravForces:Model:dependExponential  evaluated with Drag.Density "exponential" and no 'Exponential'
%                                       (changed 1.1.0: dependWeather until then)
%   NonGravForces:Model:dependDensityScale  evaluated with Drag.DensityScale "swarm", "driver" or "combined" and no 'DensityScale'
%   NonGravForces:Model:dependCeres     evaluated with Erp.Backend ceres and no 'Ceres', or
%                                       ceresClimatology and no 'Climatology'
%   NonGravForces:Model:unsupported     a method option this Model cannot honour (partials of alpha for a
%                                       computed accommodation or, by finiteDiff, at the edge of [0, 1]; an
%                                       unknown 'WithRespectTo' entry or 'Method'; transient thermal under
%                                       Series.UseParallel; unknown 'Quantities')
%   NonGravForces:<unit>:*              propagated unwrapped from the unit that refused
%
% REFERENCES
%   HANDOVER Part D.3 (workflow), Part G LP-6 and LP-C; theory sections 2, 3, 5 and 7;
%   Siemes C. et al. (2023) Adv. Space Res.
%
% EXAMPLE
%   % the committed excerpts of 2020-01-01 (GRACE-C), the first minute
%   d = fullfile(fileparts(which('setup_NonGravForces')), 'data');
%   eop = referenceSystem.readEop(fullfile(d, 'eop', 'finals2000A_2019-09_2020-03.all'));
%   sw  = NonGravForces.io.spaceWeather(fullfile(d, 'spaceweather', 'SW-All_2019-09_2020-03.csv'));
%   [ep, r, v] = NonGravForces.io.readGNV1B(fullfile(d, 'samples', 'GNV1B_2020-01-01_C_04.txt'), 'Eop', eop);
%   [~, q]     = NonGravForces.io.readSCA1B(fullfile(d, 'samples', 'SCA1B_2020-01-01_C_04.txt'));   % same 1 s grid
%   cls = NonGravForces.io.spaceWeather(fullfile(d, 'spaceweather', ...
%       'radio_flux_adjusted_observation_2007-09_2008-03_2019-09_2020-03.txt'));   % CLS's F30, the driver fallback
%   swarm = string(fullfile(d, 'samples', 'swarm', {dir(fullfile(d, 'samples', 'swarm', '*.csv')).name}));
%   S = NonGravForces.env.densityScale(swarm, sw, 'Fallback', NonGravForces.env.densityDriverScale(sw, cls));
%   M = NonGravForces.Model(NonGravForces.geom.graceFO("C"), NonGravForces.optionSet("model", "Preset", "standard"), ...
%                           'Eop', eop, 'SpaceWeather', sw, 'DensityScale', S);
%   k = 1:60;
%   e = referenceSystem.daySecondToEpoch([ep.day(k) ep.sec(k)], ep.scale);
%   [a, info] = M.accel(e, r(:, k), v(:, k), q(:, k));
%   vecnorm(info.drag)          % ~1e-8 m/s^2 at solar minimum
%
% See also NonGravForces.optionSet, NonGravForces.geom.MacroModel, NonGravForces.app.DynamicsSource, NonGravForces.kernel.assemble.
%
% KEYWORDS model accel torque series partials budget single point of access
% Created 2026-08-27 by Claude Fable 5 (Anthropic); flow shadowing, per-source heating, honest options 2026-09-15 by Claude Opus 5 (Anthropic); 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
    properties (SetAccess = private)
        macro
        options (1,1) struct
        attitude
        mass struct
        eop
        spaceWeather
        ephemeris
        exponential
        ceres
        climatology
        densityScale
        lut struct
        provenance struct
    end
    methods
        function obj = Model(macro, varargin)
            arguments
                macro
            end
            arguments (Repeating)
                varargin
            end
            [~, dataPairs, leading] = NonGravForces.internal.optionsEntry( ...
                "Model", ...
                ["Attitude", "Mass", "Eop", "SpaceWeather", "Ephemeris", "Exponential", "Ceres", ...
                 "Climatology", "DensityScale"], varargin, 1);
            options = leadingArguments_Model(leading{:});
            data = dataArguments_Model(dataPairs{:});
            if ~isstruct(options) || ~isscalar(options)
                NonGravForces.fail("Model", "inputOptions", ...
                    "options must be a scalar struct of the target ""model"" -> build one with NonGravForces.optionSet(""model"", ...)");
            end
            options = NonGravForces.optionSet("model", options);   % complete, checked, stamped (as it is when it already was)
            if ~isa(macro, 'NonGravForces.geom.MacroModel')
                NonGravForces.fail("Model", "inputMacro", ...
                    "macro must be a NonGravForces.geom.MacroModel -> build one with geom.graceFO or geom.boxWing");
            end
            localCheckOptions(options, macro);
            obj.macro = macro;
            obj.options = options;
            obj.attitude = data.Attitude;
            obj.mass = localMass(data.Mass, macro);
            obj.eop = data.Eop;
            obj.spaceWeather = data.SpaceWeather;
            obj.ephemeris = data.Ephemeris;
            obj.exponential = data.Exponential;
            obj.ceres = data.Ceres;
            obj.climatology = data.Climatology;
            localCheckDensityScale(options, data.DensityScale);
            obj.densityScale = data.DensityScale;
            % The self-shadow table costs a ray cast per cube-map node, so it is built once here.
            if options.Geom.SelfShadow == "lut"
                obj.lut = struct('built', true, 'table', ...
                    NonGravForces.geom.selfShadow(macro, [], 'Method', "lut", 'TableOnly', true, 'LutResolution', options.Geom.LutResolution));
            else
                obj.lut = struct('built', false, 'table', []);
            end
            obj.provenance = NonGravForces.provenance("Model", 'Options', options);
        end

        function [a, info] = accel(obj, epoch, r, v, varargin)
            %ACCEL Non-gravitational acceleration, body frame by default.
            arguments
                obj
                epoch (1,1) struct
                r double
                v double
            end
            arguments (Repeating)
                varargin
            end
            [nv, dataPairs, leading] = NonGravForces.internal.optionsEntry( ...
                "Model_accel", "DensityFactor", varargin, 1);
            q = leadingArguments_Model_accel(leading{:});
            data = dataArguments_Model_accel(dataPairs{:});
            st = obj.environment(epoch, r, v, q, nv.T0_K, data.DensityFactor);
            [a, info] = obj.reduceAccel(st, nv.Frame);
            if nargout > 1, info.provenance = localStamp(obj.provenance, "Model.accel"); end
        end

        function [tau, info] = torque(obj, epoch, r, v, varargin)
            %TORQUE Non-gravitational surface torque about the centre of mass, plus the enabled body torques.
            arguments
                obj
                epoch (1,1) struct
                r double
                v double
            end
            arguments (Repeating)
                varargin
            end
            [nv, dataPairs, leading] = NonGravForces.internal.optionsEntry( ...
                "Model_torque", "B_body", varargin, 1);
            q = leadingArguments_Model_torque(leading{:});
            data = dataArguments_Model_field(dataPairs{:});
            st = obj.environment(epoch, r, v, q, nv.T0_K);
            [tau, info] = obj.reduceTorque(st, nv.Frame, data.B_body, nv.Dipole_Am2);
            if nargout > 1
                % the per-effect torques where evaluate puts them (under .drag .radiation .thermal until 2.0.0)
                info.torque = struct('drag', info.drag, 'radiation', info.radiation, 'thermal', info.thermal);
                info = rmfield(info, {'drag', 'radiation', 'thermal'});
                info.provenance = localStamp(obj.provenance, "Model.torque");
            end
        end

        function [a, tau, info] = evaluate(obj, epoch, r, v, varargin)
            %EVALUATE Acceleration AND torque from one environment pass (principle P2 at the method level).
            arguments
                obj
                epoch (1,1) struct
                r double
                v double
            end
            arguments (Repeating)
                varargin
            end
            [nv, dataPairs, leading] = NonGravForces.internal.optionsEntry( ...
                "Model_evaluate", "B_body", varargin, 1);
            q = leadingArguments_Model_evaluate(leading{:});
            data = dataArguments_Model_field(dataPairs{:});
            st = obj.environment(epoch, r, v, q, nv.T0_K);
            [a, info] = obj.reduceAccel(st, nv.Frame);
            [tau, ti] = obj.reduceTorque(st, nv.Frame, data.B_body, nv.Dipole_Am2);
            info.bodyTorque = ti.bodyTorque;
            info.torque = struct('drag', ti.drag, 'radiation', ti.radiation, 'thermal', ti.thermal);
            info.provenance = localStamp(obj.provenance, "Model.evaluate");
        end

        function B = budget(obj, epoch, r, v, varargin)
            %BUDGET Per-effect, per-axis accelerations as a table; the effects add back to accel bitwise.
            arguments
                obj
                epoch (1,1) struct
                r double
                v double
            end
            arguments (Repeating)
                varargin
            end
            [nv, ~, leading] = NonGravForces.internal.optionsEntry( ...
                "Model_budget", string.empty, varargin, 1);
            q = leadingArguments_Model_budget(leading{:});
            [a, info] = obj.accel(epoch, r, v, q, 'Frame', nv.Frame);
            eff = ["drag"; "radiation"; "thermal"; "total"];
            vals = {info.drag, info.radiation, info.thermal, a};
            rms = zeros(numel(eff), 3); mx = zeros(numel(eff), 3);
            for i = 1:numel(eff)
                rms(i, :) = sqrt(mean(vals{i}.^2, 2))';
                mx(i, :) = max(abs(vals{i}), [], 2)';
            end
            B = table(eff, rms(:, 1), rms(:, 2), rms(:, 3), mx(:, 1), mx(:, 2), mx(:, 3), vecnorm(rms, 2, 2), ...
                'VariableNames', {'effect', 'rms_x', 'rms_y', 'rms_z', 'max_x', 'max_y', 'max_z', 'rms_norm'});
            B.Properties.VariableUnits = ["", repmat("m/s^2", 1, 7)];
            B.Properties.Description = sprintf('NonGravForces.Model.budget, %s frame, %d epochs, preset %s', ...
                nv.Frame, info.K, obj.options.Preset);
        end

        function T = series(obj, epoch, r, v, varargin)
            %SERIES accel (and optionally torque) over many epochs, in chunks, optionally under parfor.
            arguments
                obj
                epoch (1,1) struct
                r double
                v double
            end
            arguments (Repeating)
                varargin
            end
            [nv, ~, leading] = NonGravForces.internal.optionsEntry( ...
                "Model_series", string.empty, varargin, 1);
            q = leadingArguments_Model_series(leading{:});
            if ~all(ismember(nv.Quantities, ["accel", "torque"]))
                NonGravForces.fail("Model", "unsupported", "'Quantities' must be accel and/or torque -> got %s", strjoin(nv.Quantities, ", "));
            end
            K = numel(epoch.sec);
            obj.checkState(epoch, r, v, q, K);
            chunk = max(1, round(obj.options.Series.Chunk));
            first = 1:chunk:K;
            last = min(first + chunk - 1, K);
            nC = numel(first);
            aC = cell(1, nC); tC = cell(1, nC);
            wantA = any(nv.Quantities == "accel"); wantT = any(nv.Quantities == "torque");
            transient = obj.options.Thermal.Model == "transient";
            if obj.options.Series.UseParallel && transient
                NonGravForces.fail("Model", "unsupported", "Thermal.Model transient integrates the panel temperatures from one chunk into the next -> set Series.UseParallel false, or use steadyState");
            end
            if obj.options.Series.UseParallel
                parfor c = 1:nC
                    [aC{c}, tC{c}] = obj.chunkEval(epoch, r, v, q, first(c), last(c), wantA, wantT, nv.Frame, []); %#ok<PFBNS>
                end
            else
                T0 = [];
                for c = 1:nC
                    [aC{c}, tC{c}, T0] = obj.chunkEval(epoch, r, v, q, first(c), last(c), wantA, wantT, nv.Frame, T0);
                end
            end
            t = referenceSystem.epochTo(epoch, "datetime");
            T = timetable(t(:));
            if wantA
                a = [aC{:}];
                T.ax = a(1, :)'; T.ay = a(2, :)'; T.az = a(3, :)';
            end
            if wantT
                tq = [tC{:}];
                T.tx = tq(1, :)'; T.ty = tq(2, :)'; T.tz = tq(3, :)';
            end
            T.Properties.Description = sprintf('NonGravForces.Model.series, %s frame, %d epochs in %d chunk(s), parallel %d, preset %s', ...
                nv.Frame, K, nC, obj.options.Series.UseParallel, obj.options.Preset);
        end

        function [J, names, info] = partials(obj, epoch, r, v, varargin)
            %PARTIALS Derivatives of the acceleration with respect to the state and the estimated parameters.
            arguments
                obj
                epoch (1,1) struct
                r double
                v double
            end
            arguments (Repeating)
                varargin
            end
            [nv, ~, leading] = NonGravForces.internal.optionsEntry( ...
                "Model_partials", string.empty, varargin, 1);
            q = leadingArguments_Model_partials(leading{:});
            known = ["r", "v", "cdScale", "crScale", "alpha"];
            bad = setdiff(nv.WithRespectTo, known);
            if ~isempty(bad)
                NonGravForces.fail("Model", "unsupported", "'WithRespectTo' entries %s are not model parameters -> use %s", ...
                    strjoin(bad, ", "), strjoin(known, ", "));
            end
            method = nv.Method;
            if method == "", method = obj.options.Partials.Method; end
            if ~any(method == ["analytic", "finiteDiff"])
                NonGravForces.fail("Model", "unsupported", ...
                    "'Method' %s is not offered -> use analytic or finiteDiff (a complex step cannot pass MATLAB's erf/erfc or any norm, measured 2026-09-08)", method);
            end
            if any(nv.WithRespectTo == "alpha") && obj.options.Drag.Accommodation ~= "fixed"
                NonGravForces.fail("Model", "unsupported", ...
                    "alpha is a parameter only of accommodation fixed; %s computes it from the environment -> differentiate cdScale instead", obj.options.Drag.Accommodation);
            end
            K = numel(epoch.sec);
            obj.checkState(epoch, r, v, q, K);
            names = string.empty(1, 0);
            cols = {};
            scalars = intersect(nv.WithRespectTo, ["cdScale", "crScale", "alpha"], 'stable');
            transient = obj.options.Thermal.Model == "transient";
            stateCols = any(ismember(nv.WithRespectTo, ["r", "v"]));
            if (~isempty(scalars) && method == "analytic") || (stateCols && transient)
                st = obj.environment(epoch, r, v, q, []);              % one pass for every scalar parameter
            end
            % Transient walls: the temperatures at epoch k are the arc's HISTORY up to k, not a function of the
            % state at k, so the state columns are differenced with the unperturbed call's temperatures held.
            % Shifting r or v over the whole arc and re-integrating the walls would make column k depend on
            % where the call started (11 % at an eclipse edge, review MODEL-N-2).
            Thold = [];
            if stateCols && transient, Thold = st.Tpanel; end
            for p = nv.WithRespectTo
                switch p
                    case {"r", "v"}
                        [c3, n3] = obj.statePartials(p, epoch, r, v, q, nv.Frame, Thold);
                        cols = [cols, c3]; %#ok<AGROW>
                        names = [names, n3]; %#ok<AGROW>
                    otherwise
                        if method == "finiteDiff"
                            cols{end+1} = obj.parameterPartialNumeric(p, epoch, r, v, q, nv.Frame); %#ok<AGROW>
                        else
                            cols{end+1} = obj.parameterPartial(p, st, nv.Frame); %#ok<AGROW>
                        end
                        names(end+1) = p; %#ok<AGROW>
                end
            end
            J = zeros(3, numel(cols), K);
            for i = 1:numel(cols)
                J(:, i, :) = reshape(cols{i}, 3, 1, K);
            end
            info.method = method;
            info.frame = nv.Frame;
            info.stateStep = struct('kind', "central difference", 'note', "h = eps^(1/3) * median(|r| or |v|); truncation h^2, rounding eps/h");
            info.scalarParameters = scalars;                     % in 'WithRespectTo' order, either method
            info.K = K;
            info.provenance = NonGravForces.provenance("Model.partials", 'Options', struct('method', method, 'wrt', strjoin(nv.WithRespectTo, ",")));
        end
    end

    methods (Access = private)
        function a = accelHeld(obj, epoch, r, v, q, frame, Thold)
            %ACCELHELD accel, with the panel temperatures given (Thold, NxK) instead of computed when not empty.
            a = obj.reduceAccel(obj.environment(epoch, r, v, q, [], [], Thold), frame);
        end

        function st = environment(obj, epoch, r, v, q, T0, densityFactor, Thold)
            %ENVIRONMENT The one pass every method reduces from: environment, occlusion, per-panel forces.
            %   densityFactor (1xK, optional) multiplies the density after the Model's scale; Thold (NxK,
            %   optional) replaces the panel temperatures (Model.partials under transient walls).
            if nargin < 7, densityFactor = []; end
            if nargin < 8, Thold = []; end
            K = numel(epoch.sec);
            q = obj.resolveAttitude(epoch, q, K);
            obj.checkState(epoch, r, v, q, K);
            if ~isempty(densityFactor) && ~(isequal(size(densityFactor), [1 K]) && all(isfinite(densityFactor)) && all(densityFactor > 0))
                NonGravForces.fail("Model", "inputState", "'DensityFactor' must be 1x%d, finite and positive -> got %s", K, mat2str(size(densityFactor)));
            end
            o = obj.options;
            if isempty(obj.eop)
                NonGravForces.fail("Model", "dependEop", "evaluating needs 'Eop' at construction -> the geodetic height and the co-rotation both come from the ITRS rotation, and neither may be guessed");
            end
            % 1. relative velocity, GCRS then body
            windArgs = {};
            if o.Drag.Wind == "hwm14"
                if isempty(obj.spaceWeather)
                    NonGravForces.fail("Model", "dependWeather", "Drag.Wind hwm14 needs 'SpaceWeather' at construction for the 3-hour ap -> pass io.spaceWeather(file)");
                end
                windArgs = {'SpaceWeather', obj.spaceWeather};
            end
            % The ITRS rotation is computed once and serves the co-rotation, the geodetic height and the Earth tiles
            [Ritrs, RdotItrs] = referenceSystem.rotationItrsToGcrs(epoch, 'Eop', obj.eop);
            [vrel, windInfo] = NonGravForces.env.wind(o.Drag.Wind, epoch, r, v, 'Eop', obj.eop, 'RotationItrsToGcrs', Ritrs, 'RotationRateItrsToGcrs', RdotItrs, windArgs{:});
            R = referenceSystem.rotationFromQuaternion(q);                 % body -> GCRS
            vrelBody = reshape(pagemtimes(pagetranspose(R), reshape(vrel, 3, 1, K)), 3, K);
            % 2. geodetic height from the ITRS position
            rItrs = reshape(pagemtimes(pagetranspose(Ritrs), reshape(r, 3, 1, K)), 3, K);
            lla = referenceSystem.cartesianToGeodetic(rItrs', 'Ellipsoid', "WGS84")';   % the dependency is Nx3
            % 3. density and composition
            [rho, species, Tgas, fScale] = obj.callDensity(epoch, lla);
            if ~isempty(densityFactor)
                rho = rho .* densityFactor;
                species = species .* densityFactor;   % as the scale: every species alike
            end
            % 4. radiation sources
            srcArgs = obj.radiationSourceArgs(Ritrs);
            [src, srcInfo] = NonGravForces.env.radiationSources(epoch, r, q, o, srcArgs{:});
            % 5. occlusion: per radiation source, and flux-weighted for the gas
            kinetic = o.Drag.Gsi ~= "constantCd";
            [flow, fRad] = obj.occlusion(vrelBody, Tgas, src, K, kinetic);
            % 6. panel temperatures, heated source by source through that source's own occlusion
            if ~isempty(Thold) && o.Thermal.Model ~= "none"
                Tpanel = Thold;
            else
                Tpanel = obj.panelTemperatures(epoch, src, fRad, K, T0);
            end
            % 7-8. accommodation and per-panel forces
            [Fdrag, acc] = obj.dragForces(rho, species, Tgas, vrelBody, flow);
            st.Fdrag = o.Drag.CdScale * Fdrag;
            st.Frad = o.Srp.CrScale * NonGravForces.kernel.radiationPanelForce(obj.macro, src, 'Shadow', fRad);
            if o.Thermal.Model == "none"
                st.Fthermal = zeros(3, obj.macro.n, K);
            else
                st.Fthermal = NonGravForces.kernel.thermalRecoil(obj.macro, Tpanel);
            end
            st.K = K; st.R = R; st.r = r; st.rho = rho; st.species = species; st.Tgas = Tgas;
            st.vrelBody = vrelBody; st.lla = lla; st.src = src; st.nu = src.nu; st.densityScale = fScale;
            st.flow = flow; st.shadowRad = fRad; st.Tpanel = Tpanel; st.acc = acc;
            st.mass_kg = obj.mass.at(epoch);
            st.backends = struct('density', o.Drag.Density, 'wind', windInfo.model, 'gsi', o.Drag.Gsi, ...
                'accommodation', o.Drag.Accommodation, 'eclipse', o.Srp.Eclipse, 'erp', o.Erp.Backend, ...
                'sun', srcInfo.sunSource, 'thermal', o.Thermal.Model, 'selfShadow', o.Geom.SelfShadow);
        end

        function srcArgs = radiationSourceArgs(obj, Ritrs)
            %RADIATIONSOURCEARGS env.radiationSources' name-value arguments for the Model's options: the
            %   ephemeris when given, the Earth's rotation for every gridded backend, and the backend's data.
            o = obj.options;
            srcArgs = {};
            if ~isempty(obj.ephemeris), srcArgs = [srcArgs, {'Ephemeris', obj.ephemeris}]; end
            if o.Erp.Backend == "knocke"
                srcArgs = [srcArgs, {'RotationItrsToGcrs', Ritrs}];     % the zonal latitude from the Earth's pole, not GCRS z
            elseif o.Erp.Backend == "ceres"
                if isempty(obj.ceres)
                    NonGravForces.fail("Model", "dependCeres", "Erp.Backend ceres needs 'Ceres' at construction -> pass io.importCERES(files); the Earth's fluxes are never assumed");
                end
                srcArgs = [srcArgs, {'Ceres', obj.ceres, 'RotationItrsToGcrs', Ritrs}];
            elseif o.Erp.Backend == "ceresClimatology"
                if isempty(obj.climatology)
                    NonGravForces.fail("Model", "dependCeres", "Erp.Backend ceresClimatology needs 'Climatology' at construction -> pass struct('albedo', io.importGroopsGrid(albedoFile), 'longwave', io.importGroopsGrid(longwaveFile)); the Earth's fluxes are never assumed");
                end
                srcArgs = [srcArgs, {'Climatology', obj.climatology, 'RotationItrsToGcrs', Ritrs}];
            end
        end

        function Tpanel = panelTemperatures(obj, epoch, src, fRad, K, T0)
            %PANELTEMPERATURES geom.thermalState with each source's own occlusion: NxK zeros for Thermal.Model
            %   "none", the steady state, or the transient walls from T0 (the steady state at the first epoch
            %   when T0 is empty).
            o = obj.options;
            if o.Thermal.Model == "none"
                Tpanel = zeros(obj.macro.n, K);
                return
            end
            thArgs = {'Exposed', fRad};
            if o.Thermal.InternalPower_W > 0
                thArgs = [thArgs, {'InternalPower_W', o.Thermal.InternalPower_W, 'InternalShare', obj.macro.internalShare}];
            end
            if o.Thermal.Model == "transient"
                if isempty(T0)
                    T0 = NonGravForces.geom.thermalState(obj.macro, localFirstEpoch(src), thArgs{1}, fRad(:, 1, :), thArgs{3:end});
                end
                thArgs = [thArgs, {'Model', "transient", 'Epoch', epoch, 'T0_K', T0(:)'}];
            end
            Tpanel = NonGravForces.geom.thermalState(obj.macro, src, thArgs{:});
        end

        function [cols, names] = statePartials(obj, p, epoch, r, v, q, frame, Thold)
            %STATEPARTIALS The three columns d a / d p_i (p = "r" or "v") by central differences, the panel
            %   temperatures held at Thold when it is not empty (transient walls).
            K = numel(epoch.sec);
            axisName = ["x", "y", "z"];
            base = r; if p == "v", base = v; end
            scale = median(vecnorm(base));
            cols = cell(1, 3); names = strings(1, 3);
            for i = 1:3
                h = eps^(1/3) * max(scale, 1);      % central differences: truncation ~ h^2, rounding ~ eps/h
                dp = zeros(3, K); dp(i, :) = h;
                if p == "r"
                    aP = obj.accelHeld(epoch, r + dp, v, q, frame, Thold);
                    aM = obj.accelHeld(epoch, r - dp, v, q, frame, Thold);
                else
                    aP = obj.accelHeld(epoch, r, v + dp, q, frame, Thold);
                    aM = obj.accelHeld(epoch, r, v - dp, q, frame, Thold);
                end
                cols{i} = (aP - aM) / (2 * h);
                names(i) = p + axisName(i);
            end
        end

        function [a, info] = reduceAccel(obj, st, frame)
            m = reshape(st.mass_kg, 1, []);
            aD = NonGravForces.kernel.assemble(st.Fdrag, obj.macro) ./ m;
            aR = NonGravForces.kernel.assemble(st.Frad, obj.macro) ./ m;
            aT = NonGravForces.kernel.assemble(st.Fthermal, obj.macro) ./ m;
            a = aD + aR + aT;
            if frame == "gcrs"
                [a, aD, aR, aT] = obj.toGcrs(st.R, a, aD, aR, aT);
            end
            info = obj.stateInfo(st, frame);
            info.drag = aD; info.radiation = aR; info.thermal = aT;
        end

        function [tau, info] = reduceTorque(obj, st, frame, B_body, dipole)
            [~, tD] = NonGravForces.kernel.assemble(st.Fdrag, obj.macro);
            [~, tR] = NonGravForces.kernel.assemble(st.Frad, obj.macro);
            [~, tT] = NonGravForces.kernel.assemble(st.Fthermal, obj.macro);
            o = obj.options.Torques;
            if o.GravityGradient || o.Magnetic
                rBody = reshape(pagemtimes(pagetranspose(st.R), reshape(st.r, 3, 1, [])), 3, []);
                tB = NonGravForces.kernel.bodyTorques(obj.macro, rBody, ...
                    'GravityGradient', o.GravityGradient, 'Magnetic', o.Magnetic, ...
                    'Bbody_T', B_body, 'Dipole_Am2', dipole);
            else
                tB = zeros(3, st.K);
            end
            tau = tD + tR + tT + tB;
            if frame == "gcrs"
                [tau, tD, tR, tT, tB] = obj.toGcrs(st.R, tau, tD, tR, tT, tB);
            end
            info = obj.stateInfo(st, frame);
            info.drag = tD; info.radiation = tR; info.thermal = tT; info.bodyTorque = tB;
        end

        function [rho, species, Tgas, f] = callDensity(obj, epoch, lla)
            %CALLDENSITY The density backend with the drivers the Model was given, never a default set,
            %times the daily scale when Drag.DensityScale is "swarm" (observed), "driver" (predicted) or "combined".
            o = obj.options;
            if o.Drag.Density == "exponential"
                if isempty(obj.exponential)
                    NonGravForces.fail("Model", "dependExponential", "Drag.Density exponential needs 'Exponential' at construction (.rho0_kg_m3 .h0_m .H_m) -> no scale height is assumed");
                end
                [rho, species, T] = NonGravForces.env.density("exponential", epoch, lla, [], 'Exponential', obj.exponential);
            else
                if isempty(obj.spaceWeather)
                    NonGravForces.fail("Model", "dependWeather", "Drag.Density %s needs 'SpaceWeather' at construction -> pass io.spaceWeather(file); the drivers are never assumed", o.Drag.Density);
                end
                [rho, species, T] = NonGravForces.env.density(o.Drag.Density, epoch, lla, obj.spaceWeather);
            end
            Tgas = T(2, :);
            f = ones(1, numel(rho));
            if o.Drag.DensityScale ~= "none"
                if isempty(obj.densityScale)
                    NonGravForces.fail("Model", "dependDensityScale", "Drag.DensityScale %s needs 'DensityScale' at construction -> pass env.densityScale(swarmFiles, sw) for swarm, env.densityDriverScale(sw, cls) for driver, env.densityScale(swarmFiles, sw, 'Fallback', D) for combined", o.Drag.DensityScale);
                end
                f = reshape(obj.densityScale.at(epoch, lla(3, :)), 1, []);
                rho = rho .* f;
                species = species .* f;               % every species alike: composition and T are the model's
            end
        end

        function [F, acc] = dragForces(obj, rho, species, Tgas, vrelBody, flow)
            %DRAGFORCES The gas-surface model and the accommodation the options name.
            o = obj.options;
            shadowArgs = {};
            if ~isempty(flow), shadowArgs = {'Shadow', flow}; end
            if o.Drag.Gsi == "constantCd"
                acc = [];
                F = NonGravForces.kernel.dragPanelForce(obj.macro, rho, [], [], vrelBody, ...
                    'Model', "constantCd", 'Cd', o.Drag.Cd, shadowArgs{:});
                return
            end
            switch o.Drag.Accommodation
                case "fixed"
                    acc = NonGravForces.kernel.accommodation("fixed", species, Tgas, 'Alpha', o.Drag.Alpha);
                case {"pilinski2010", "pilinski2011"}
                    acc = NonGravForces.kernel.accommodation(o.Drag.Accommodation, species, Tgas);
                case "walker2014"
                    acc = NonGravForces.kernel.accommodation("walker2014", species, Tgas, 'SurfaceMass_amu', o.Drag.SurfaceMass_amu);
                case "sesam"
                    % SESAM's pressure is a RAM pressure, so it needs the flow. vrelBody is already
                    % the gas-relative velocity (env.wind), which is exactly the V_r of its eq. (15).
                    acc = NonGravForces.kernel.accommodation("sesam", species, Tgas, 'RelativeSpeed_m_s', vecnorm(vrelBody, 2, 1));
            end
            extra = {};
            if o.Drag.Gsi == "maxwell", extra = {'SpecularFraction', o.Drag.SpecularFraction}; end
            F = NonGravForces.kernel.dragPanelForce(obj.macro, rho, species, Tgas, vrelBody, ...
                'Model', o.Drag.Gsi, 'Alpha', acc, 'Tw_K', o.Drag.Tw_K, extra{:}, shadowArgs{:});
        end

        function [flow, fRad] = occlusion(obj, vrelBody, Tgas, src, K, kinetic)
            %OCCLUSION geom.flowShadow for the gas stream, geom.selfShadow for every radiation source.
            N = obj.macro.n; M = size(src.dir, 2);
            method = obj.options.Geom.SelfShadow;
            if method == "none"
                flow = []; fRad = ones(N, K, M);
                return
            end
            args = {'Method', method};
            if method == "lut", args = [args, {'Lut', obj.lut.table}]; end   % built once at construction
            T = [];
            if kinetic, T = Tgas; end                                        % constantCd reads the parallel beam only
            flowArgs = args;
            if obj.options.Geom.FlowShadow == "table" && kinetic
                flowArgs{2} = "table";                                       % the lut ratios, tabulated (geom.flowShadow)
            end
            flow = NonGravForces.geom.flowShadow(obj.macro, vrelBody, T, flowArgs{:});
            dirAll = reshape(src.dir, 3, M * K);                            % every source direction of every epoch
            fRad = permute(reshape(NonGravForces.geom.selfShadow(obj.macro, dirAll, args{:}), N, M, K), [1 3 2]);
        end

        function q = resolveAttitude(obj, epoch, q, K)
            if ~isempty(q), return; end
            if isempty(obj.attitude)
                NonGravForces.fail("Model", "inputAttitude", "no q was given and this Model has no 'Attitude' provider -> pass q, or construct with 'Attitude', geom.AttitudeProvider(...)");
            end
            q = obj.attitude.at(epoch);
            if size(q, 2) ~= K
                NonGravForces.fail("Model", "inputState", "the attitude provider returned %d quaternions for %d epochs", size(q, 2), K);
            end
        end

        function checkState(obj, epoch, r, v, q, K) %#ok<INUSD>
            if nargin < 6, K = numel(epoch.sec); end
            if ~(ismatrix(r) && isequal(size(r), [3 K]) && isequal(size(v), [3 K]))
                NonGravForces.fail("Model", "inputState", "r and v must be 3xK with K = %d epochs -> got %s and %s", K, mat2str(size(r)), mat2str(size(v)));
            end
            if ~isempty(q) && ~isequal(size(q), [4 K])
                NonGravForces.fail("Model", "inputState", "q must be 4xK with K = %d epochs -> got %s", K, mat2str(size(q)));
            end
            if any(~isfinite(r(:))) || any(~isfinite(v(:))) || (~isempty(q) && any(~isfinite(q(:))))
                NonGravForces.fail("Model", "inputState", "the state contains NaN/Inf -> screen it with qc before evaluating");
            end
        end

        function [a, b, c, d, e] = toGcrs(~, R, a, b, c, d, e)
            %TOGCRS Rotate up to five body-frame 3xK arrays into GCRS with the same attitude.
            rot = @(x) reshape(pagemtimes(R, reshape(x, 3, 1, [])), 3, []);
            a = rot(a);
            if nargin > 3, b = rot(b); end
            if nargin > 4, c = rot(c); end
            if nargin > 5, d = rot(d); end
            if nargin > 6, e = rot(e); end
        end

        function info = stateInfo(~, st, frame)
            % (the old names sources and densityScale of nSources and densityFactor were removed in 2.0.0)
            info = struct('frame', frame, 'K', st.K, 'rho', st.rho, 'nu', st.nu, ...
                'mass_kg', st.mass_kg, 'vrel_body', st.vrelBody, ...
                'nSources', size(st.src.dir, 2), ...
                'temperature_K', st.Tpanel, 'flowShadow', st.flow, 'accommodation', st.acc, 'lla', st.lla, ...
                'densityFactor', st.densityScale, 'backends', st.backends);
        end

        function [a, tq, Tlast] = chunkEval(obj, epoch, r, v, q, i0, i1, wantA, wantT, frame, T0)
            %CHUNKEVAL One chunk of series from ONE environment pass; the transient temperatures carry over.
            % A transient chunk after the first starts ONE EPOCH EARLY, at the previous chunk's last epoch and its
            % temperatures, so the interval across the boundary is integrated as in one call; that epoch is dropped.
            transient = obj.options.Thermal.Model == "transient";
            lead = transient && ~isempty(T0) && i0 > 1;
            idx = i0 - lead:i1;
            ep = referenceSystem.daySecondToEpoch([epoch.day(idx) epoch.sec(idx)], epoch.scale);
            qc = []; if ~isempty(q), qc = q(:, idx); end
            if ~transient, T0 = []; end
            st = obj.environment(ep, r(:, idx), v(:, idx), qc, T0);
            a = []; tq = [];
            if wantA, a = obj.reduceAccel(st, frame); end
            if wantT, tq = obj.reduceTorque(st, frame, [], []); end
            if lead
                if wantA, a = a(:, 2:end); end
                if wantT, tq = tq(:, 2:end); end
            end
            Tlast = st.Tpanel(:, end);
        end

        function d = parameterPartial(obj, p, st, frame)
            %PARAMETERPARTIAL Analytic derivatives of the acceleration with respect to a scalar parameter.
            m = reshape(st.mass_kg, 1, []);
            o = obj.options;
            switch p
                case "cdScale"
                    dF = st.Fdrag / o.Drag.CdScale;                 % the drag force is linear in it
                case "crScale"
                    dF = st.Frad / o.Srp.CrScale;                   % as is the radiation force
                case "alpha"
                    if o.Drag.Gsi == "constantCd"
                        dF = zeros(size(st.Fdrag));                 % constantCd has no accommodation coefficient
                    else
                        shadowArgs = {};
                        if ~isempty(st.flow), shadowArgs = {'Shadow', st.flow}; end
                        extra = {};
                        if o.Drag.Gsi == "maxwell", extra = {'SpecularFraction', o.Drag.SpecularFraction}; end
                        dF = o.Drag.CdScale * NonGravForces.kernel.partials("drag", "alpha", obj.macro, ...
                            'Rho_kg_m3', st.rho, 'Species', st.species, 'T_K', st.Tgas, 'VrelBody_m_s', st.vrelBody, ...
                            'Model', o.Drag.Gsi, 'Alpha', st.acc, 'Tw_K', o.Drag.Tw_K, extra{:}, shadowArgs{:});
                    end
            end
            d = NonGravForces.kernel.assemble(dF, obj.macro) ./ m;
            if frame == "gcrs", d = obj.toGcrs(st.R, d); end
        end

        function d = parameterPartialNumeric(obj, p, epoch, r, v, q, frame)
            %PARAMETERPARTIALNUMERIC Central difference in a scalar option, for cross-checking the analytic form.
            base = obj.options;
            field = struct('cdScale', "Drag.CdScale", 'crScale', "Srp.CrScale", 'alpha', "Drag.Alpha");
            name = field.(p);
            parts = split(name, "."); x0 = base.(parts(1)).(parts(2));
            h = max(1e-6 * abs(x0), 1e-8);
            if p == "alpha"
                h = min(h, min(x0, 1 - x0) / 2);                  % stay inside [0, 1]: the option refuses the edge
                if h <= 0
                    NonGravForces.fail("Model", "unsupported", "alpha = %g sits on the edge of [0, 1], where no central difference exists -> use the analytic method", x0);
                end
            end
            up = obj; up.options = NonGravForces.optionSet("model", base, name, x0 + h);
            dn = obj; dn.options = NonGravForces.optionSet("model", base, name, x0 - h);
            aP = up.accel(epoch, r, v, q, 'Frame', frame);
            aM = dn.accel(epoch, r, v, q, 'Frame', frame);
            d = (aP - aM) / (2 * h);
        end
    end
end

function mass = localMass(m, macro)
%LOCALMASS A constant mass, a massModel, or the macro model's own; never an assumed spacecraft.
if isempty(m)
    if isnan(macro.mass_kg)
        NonGravForces.fail("Model", "inputMass", ...
            "the macro model '%s' carries no mass and no 'Mass' was given -> pass 'Mass', <kg> or io.massModel(...), or build the macro model with 'Mass_kg'", macro.name);
    end
    mass = localConstant(macro.mass_kg, "macro model " + macro.name);
elseif isnumeric(m) && isscalar(m) && isfinite(m) && m > 0
    mass = localConstant(m, "caller");
elseif isstruct(m) && isscalar(m) && isfield(m, 'at') && isa(m.at, 'function_handle')
    mass = m;
else
    NonGravForces.fail("Model", "inputMass", "'Mass' must be a positive mass in kg or an io.massModel result -> got a %s", class(m));
end
end

function mass = localConstant(m, source)
mass = struct('kind', "constant", 'value_kg', m, 'source', source, 'at', @(epoch) repmat(m, 1, numel(epoch.sec)));
end

function localCheckOptions(o, macro)
%LOCALCHECKOPTIONS What an option set contradicts in the MACRO MODEL is refused at construction, not ignored at
%   evaluation. (What it contradicts in itself is refused by NonGravForces.optionSet: the rules of the schema.)
if o.Thermal.InternalPower_W > 0 && any(isnan(macro.internalShare))
    NonGravForces.fail("Model", "inputOptions", "Thermal.InternalPower_W > 0 needs every panel's internalShare on the macro model '%s' -> give the panels internalShare, or set the power to 0", macro.name);
end
end

function localCheckDensityScale(o, S)
%LOCALCHECKDENSITYSCALE A density scale is used only when asked for, and only on the density it was formed for.
if isempty(S)
    return
end
if o.Drag.DensityScale == "none"
    NonGravForces.fail("Model", "inputOptions", "'DensityScale' was given and Drag.DensityScale is ""none"" -> set Drag.DensityScale ""swarm"", ""driver"" or ""combined"" or leave 'DensityScale' out, so it is not silently ignored");
end
if ~isstruct(S) || ~isfield(S, 'at') || ~isfield(S, 'model') || ~isfield(S, 'kind')
    NonGravForces.fail("Model", "inputOptions", "'DensityScale' must be an env.densityScale or env.densityDriverScale result -> build it with one of them");
end
if S.kind ~= o.Drag.DensityScale
    NonGravForces.fail("Model", "inputOptions", "the density scale is of kind %s and Drag.DensityScale is %s -> pass env.densityScale for swarm, env.densityDriverScale for driver", S.kind, o.Drag.DensityScale);
end
if S.model ~= o.Drag.Density
    NonGravForces.fail("Model", "inputOptions", "the density scale was formed for %s and Drag.Density is %s -> form it with 'DensityModel', ""%s""", S.model, o.Drag.Density, o.Drag.Density);
end
end

function p = localStamp(p, unit)
%LOCALSTAMP The Model's own provenance record, renamed and re-timed: the option hash was formed once.
p.unit = unit;
p.created = datetime('now', 'TimeZone', 'UTC');
end

function s = localFirstEpoch(src)
%LOCALFIRSTEPOCH The source list of the first epoch only, for the steady state that starts a transient.
s = src;
s.dir = src.dir(:, :, 1); s.P = src.P(:, 1); s.nu = src.nu(1); s.K = 1;
end

function options = leadingArguments_Model(options)
% The optional positional arguments, as the arguments block declared them.
arguments
    options = NonGravForces.optionSet("model", "Preset", "standard")
end
end

function data = dataArguments_Model(data)
% The data this function takes by name: what is no option (options standard, section 2).
arguments
    data.Attitude = []
    data.Mass = []
    data.Eop = []
    data.SpaceWeather = []
    data.Ephemeris = []
    data.Exponential = []
    data.Ceres = []
    data.Climatology = []
    data.DensityScale = []
end
end

function q = leadingArguments_Model_accel(q)
% The optional positional arguments, as the arguments block declared them.
arguments
    q double = []
end
end

function q = leadingArguments_Model_torque(q)
% The optional positional arguments, as the arguments block declared them.
arguments
    q double = []
end
end

function q = leadingArguments_Model_evaluate(q)
% The optional positional arguments, as the arguments block declared them.
arguments
    q double = []
end
end

function q = leadingArguments_Model_budget(q)
% The optional positional arguments, as the arguments block declared them.
arguments
    q double = []
end
end

function q = leadingArguments_Model_series(q)
% The optional positional arguments, as the arguments block declared them.
arguments
    q double = []
end
end

function q = leadingArguments_Model_partials(q)
% The optional positional arguments, as the arguments block declared them.
arguments
    q double = []
end
end

function data = dataArguments_Model_accel(data)
% The data accel takes by name: the per-epoch density factor (5.0.0: data, never stamped).
arguments
    data.DensityFactor double = []
end
end

function data = dataArguments_Model_field(data)
% The data torque and evaluate take by name: the per-epoch field (5.0.0: data, never stamped).
arguments
    data.B_body double = []
end
end
