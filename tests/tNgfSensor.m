classdef tNgfSensor < NgfTestCase
%TNGFSENSOR Tests of the sensor layer (LP-7, WP-29; N-04 CRN default): sensor.Electrostatic, sensor.AtomInterferometer, sensor.DragFree.
%
%   ORACLES, none of them this class's own arithmetic:
%     - the rotational coupling against a FINITE-DIFFERENCE of the position of the
%       proof mass through a real attitude arc. omegaDot x dr + omega x (omega x dr)
%       is the second time derivative of R(t) dr resolved back in the body frame, so
%       differentiating the real SCA1B quaternions twice and comparing is a check
%       against kinematics rather than against the same formula written twice;
%     - the partials against central differences of observe itself;
%     - a rigid-body identity: a proof mass on the rotation axis feels nothing;
%     - referenceSystem.angularVelocityFromRotationRate for omega, which is where a
%       caller gets it, and which owns the sign convention this class must match.
%
%   The GRACE-FO numbers are used where a number is needed: the handbook proof-mass
%   offset is a few hundred micrometres, the yaw-steering rate is about one orbit per
%   revolution, and the resulting coupling is of order 1e-9 m/s^2 -- three orders below
%   the drag it sits on and well above the 1e-10 noise floor, which is exactly why it
%   is modelled at all.
%
% Created 2026-09-08 by Claude Opus 5 (Anthropic).
    properties
        root, att, ep, q, w, wd
    end
    methods (TestClassSetup)
        function setup(tc)
            tc.root = fileparts(fileparts(mfilename('fullpath')));
            f = @(varargin) fullfile(tc.root, varargin{:});
            [eps2, qq] = NonGravForces.io.readSCA1B(f('data', 'samples', 'SCA1B_2020-01-01_C_04.txt'));
            tc.att = NonGravForces.geom.AttitudeProvider(eps2, qq);
            % A real attitude arc at 1 s, long enough for a centred second difference.
            n = 60;
            tc.ep = referenceSystem.daySecondToEpoch([eps2.day(1:n) eps2.sec(1:n)], eps2.scale);
            tc.q = tc.att.at(tc.ep);
            R = referenceSystem.rotationFromQuaternion(tc.q);
            [tc.w, tc.wd] = tNgfSensor.ratesFromRotation(R, 1);
        end
    end
    methods (Static)
        function [w, wd] = ratesFromRotation(R, dt)
            %RATESFROMROTATION Angular velocity and its derivative in the sensor's own convention.
            % THE CONVENTION IS WRITTEN OUT HERE RATHER THAN IMPORTED, because it is the one thing
            % in this model a sign error hides in. For R mapping BODY -> INERTIAL and a vector
            % fixed in the body, differentiating v_inertial = R v_body twice gives
            % R' Rddot = Omega_dot + Omega^2, which is exactly omegaDot x dr + omega x (omega x dr)
            % -- so the sensor's omega is the one with skew(omega) = R' Rdot, and nothing else.
            % referenceSystem.angularVelocityFromRotationRate carries a configurable sense and a
            % rotation whose direction is the transpose of this one; which of its two Resolution
            % settings lands on this definition is recorded, not assumed (HANDOVER O-32).
            K = size(R, 3);
            Rdot = zeros(3, 3, K);
            Rdot(:, :, 2:K-1) = (R(:, :, 3:K) - R(:, :, 1:K-2)) / (2 * dt);
            Rdot(:, :, 1) = Rdot(:, :, 2); Rdot(:, :, K) = Rdot(:, :, K-1);
            M = pagemtimes(pagetranspose(R), Rdot);
            Om = (M - pagetranspose(M)) / 2;      % the symmetric part is the differencing error,
            % not angular velocity, and reading the skew entries off M without projecting it out
            % leaves it in: 6.0e-7 relative on this arc, measured 2026-09-08. referenceSystem
            % projects, so a comparison against it must project too or it measures the projection.
            w = [squeeze(Om(3, 2, :)), squeeze(Om(1, 3, :)), squeeze(Om(2, 1, :))]';
            wd = zeros(3, K);
            wd(:, 2:K-1) = (w(:, 3:K) - w(:, 1:K-2)) / (2 * dt);
            wd(:, 1) = wd(:, 2); wd(:, K) = wd(:, K-1);
        end
        function R = spin(axis, rate0, accel, t)
            %SPIN A body->inertial rotation about a fixed axis whose rate ramps linearly.
            % Analytic, so the second difference below has only its own truncation error, and both
            % the centrifugal and the Euler term are non-zero.
            n = axis(:) / norm(axis);
            N = NonGravForces.sensor.Electrostatic.skew(n);
            K = numel(t);
            R = zeros(3, 3, K);
            for k = 1:K
                th = rate0 * t(k) + 0.5 * accel * t(k)^2;
                R(:, :, k) = eye(3) + sin(th) * N + (1 - cos(th)) * (N * N);   % Rodrigues
            end
        end
    end
    methods
        function dyn = scene(tc, K)
            a = 1e-7 * [sin((1:K) / 9); 0.3 * cos((1:K) / 7); 0.1 * sin((1:K) / 13)] - [3e-7; 0; 0];
            dyn = struct('a', a, 'omega', tc.w(:, 1:K), 'omegaDot', tc.wd(:, 1:K), 'epoch', []);
        end
    end

    % ===================================================================== contract
    methods (Test, TestTags = {'contract'})
        function ElectrostaticContract(tc)
            s = NonGravForces.sensor.Electrostatic([1e-6; -3e-6; 2e-7], diag([1.05 0.96 1.01]), [2e-4; 0; -1e-4], []);
            tc.verifyEqual(s.numParameters(), 15);
            tc.verifyEqual(s.name, "electrostatic");
            tc.verifyTrue(isa(s, 'NonGravForces.sensor.Sensor'));
            dyn = tc.scene(20);
            y = s.observe(dyn);
            tc.verifySize(y.value, [3 20]); tc.verifySize(y.mask, [3 20]);
            tc.verifyEqual(y.frame, "accelerometer");
            tc.verifyTrue(all(y.mask(:)), 'an unfiltered reading has no invalid samples');
            tc.verifyEqual(y.info.gradient, "none");
            [J, names] = s.partials(dyn);
            tc.verifySize(J, [60 15]); tc.verifySize(names, [1 15]);
            tc.verifyEqual(names(1), "bias_x"); tc.verifyEqual(names(end), "dr_z");
            tc.verifySize(s.noiseModel([1e-3 1e-2 1e-1]), [3 3]);

            % A 3x1 scale is its diagonal, as qc.residuals also accepts.
            s2 = NonGravForces.sensor.Electrostatic(zeros(3, 1), [1.05; 0.96; 1.01], zeros(3, 1), []);
            tc.verifyEqual(s2.scale, diag([1.05 0.96 1.01]));

            E = @NonGravForces.sensor.Electrostatic;
            tc.verifyErrorId(@() E([1; 2]), 'NonGravForces:Electrostatic:inputShape');
            tc.verifyErrorId(@() E(zeros(3, 1), ones(2, 2)), 'NonGravForces:Electrostatic:inputShape');
            tc.verifyErrorId(@() E(zeros(3, 1), eye(3), [1; 2]), 'NonGravForces:Electrostatic:inputShape');
            tc.verifyErrorId(@() E(zeros(3, 1), eye(3), zeros(3, 1), [1 1 1 1]), 'NonGravForces:Electrostatic:inputKernel');
            tc.verifyErrorId(@() E(zeros(3, 1), eye(3), zeros(3, 1), [1 -2 1]), 'NonGravForces:Electrostatic:inputKernel');
            tc.verifyErrorId(@() E([NaN; 0; 0]), 'NonGravForces:Electrostatic:numericNaN');
            tc.verifyErrorId(@() E(zeros(3, 1), eye(3), zeros(3, 1), [], 'RotationBodyToSensor', eye(2)), 'NonGravForces:Electrostatic:inputShape');
            % 'OutputRate' [] (the default) and NaN both mean 'SampleRate'
            tc.verifyEqual(E(zeros(3, 1), eye(3), zeros(3, 1), [], 'SampleRate', 2).outputRate, 2);
            tc.verifyEqual(E(zeros(3, 1), eye(3), zeros(3, 1), [], 'SampleRate', 2, 'OutputRate', NaN).outputRate, 2);

            tc.verifyErrorId(@() s.observe(struct('a', dyn.a)), 'NonGravForces:Electrostatic:inputDyn');
            tc.verifyErrorId(@() s.observe(struct('a', dyn.a, 'omega', dyn.omega(:, 1:5), 'omegaDot', dyn.omegaDot)), 'NonGravForces:Electrostatic:inputShape');
            bad = dyn; bad.a(1) = Inf;
            tc.verifyErrorId(@() s.observe(bad), 'NonGravForces:Electrostatic:numericNaN');
            bad = dyn; bad.gravityGradient = zeros(3, 3, 5);
            tc.verifyErrorId(@() s.observe(bad), 'NonGravForces:Electrostatic:inputShape');
            tc.verifyErrorId(@() s.noiseModel([0 1]), 'NonGravForces:Electrostatic:inputShape');
        end
    end
    methods (Test, TestTags = {'contract'})
        function ElectrostaticRotationAlias(tc)
            % 'Rotation' was renamed 'RotationBodyToSensor' in 1.1.0 ('Rotation' means another rotation in
            % env.wind and env.magneticField, and a switch in AtomInterferometer): the old name still works,
            % warns with its own identifier, and builds the same sensor, bitwise.
            R = [0 1 0; -1 0 0; 0 0 1];
            args = {[1; 2; 3] * 1e-7, diag([1.01 0.99 1.02]), [1e-4; 2e-4; 3e-4], []};
            sNew = NonGravForces.sensor.Electrostatic(args{:}, 'RotationBodyToSensor', R);
            sOld = tc.verifyWarning(@() NonGravForces.sensor.Electrostatic(args{:}, 'Rotation', R), ...
                'NonGravForces:Electrostatic:deprecatedName');
            dyn = tc.scene(30);
            tc.verifyEqual(sOld.rotation, R);
            tc.verifyEqual(sOld.observe(dyn).value, sNew.observe(dyn).value, "'Rotation' and 'RotationBodyToSensor' read alike");
            tc.verifyEqual(sOld.partials(dyn), sNew.partials(dyn), "and their partials agree");
            tc.verifyWarningFree(@() NonGravForces.sensor.Electrostatic(args{:}, 'RotationBodyToSensor', R));
        end
    end

    % ===================================================================== reference
    methods (Test, TestTags = {'reference'})
        function ElectrostaticReference(tc)
            % THE COUPLING IS KINEMATICS, so it is checked against kinematics and not against the
            % same formula written a second time. A point rigidly attached at dr in the body frame
            % sits at R(t) dr in the inertial frame; its inertial acceleration is the second
            % derivative of that, and resolved back into the body frame it must be exactly what the
            % sensor computes. The rotation is ANALYTIC -- a fixed axis whose rate ramps, so both
            % the centrifugal and the Euler term are non-zero -- which leaves the second difference
            % with only its own O(dt^2) truncation instead of the attitude product's noise.
            dt = 1; t = (0:79) * dt; K = numel(t);
            dr = [2.34e-4; -1.1e-4; 3.0e-4];
            R = tNgfSensor.spin([0.3; -0.2; 0.93], 2.0e-3, 4e-6, t);
            [w, wd] = tNgfSensor.ratesFromRotation(R, dt);
            p = zeros(3, K);
            for k = 1:K, p(:, k) = R(:, :, k) * dr; end          % inertial position of the proof mass
            want = zeros(3, K);
            for k = 2:K-1
                acc = (p(:, k+1) - 2 * p(:, k) + p(:, k-1)) / dt^2;
                want(:, k) = R(:, :, k)' * acc;                  % resolved back in the body frame
            end
            s = NonGravForces.sensor.Electrostatic(zeros(3, 1), eye(3), dr, []);
            got = s.observe(struct('a', zeros(3, K), 'omega', w, 'omegaDot', wd)).value;
            idx = 4:K-3;                                         % away from the ends of both differences
            scale = max(max(abs(want(:, idx)), [], 'all'), realmin);
            tc.verifyBoundAndRecord("proof-mass coupling vs a twice-differentiated analytic rotation", ...
                max(abs(got(:, idx) - want(:, idx)), [], 'all') / scale, 1e-5, "-", ...
                "a centred second difference truncates at (omega dt)^2/12 ~ 3e-7 here; the bound is the oracle's error, not the model's");
            % The Euler term must be present, or a sign error in it would hide behind the
            % centrifugal term, which is even in omega and survives any sign convention.
            sEuler = NonGravForces.sensor.Electrostatic(zeros(3, 1), eye(3), dr, []);
            onlyEuler = sEuler.observe(struct('a', zeros(3, K), 'omega', zeros(3, K), 'omegaDot', wd)).value;
            tc.verifyBoundAndRecord("the Euler term is a real part of the reference case", ...
                max(vecnorm(want(:, idx))) / max(max(vecnorm(onlyEuler(:, idx))), realmin), 1e6, "-", ...
                "recorded so the reference case cannot silently degenerate into a pure spin, where omegaDot vanishes and half the model is untested");

            % The relation to referenceSystem's angular velocity is RECORDED, not assumed: that
            % unit carries a configurable sense and its rotation runs the other way, so which of
            % its settings lands on skew(omega) = R' Rdot is a fact about the host's convention.
            Rdot = zeros(3, 3, K);
            Rdot(:, :, 2:K-1) = (R(:, :, 3:K) - R(:, :, 1:K-2)) / (2 * dt);
            Rdot(:, :, 1) = Rdot(:, :, 2); Rdot(:, :, K) = Rdot(:, :, K-1);
            wRefBody = referenceSystem.angularVelocityFromRotationRate(R, Rdot, 'Resolution', "navigation");
            rel = wRefBody(:, idx) ./ w(:, idx);
            tc.verifyBoundAndRecord("|referenceSystem omega| vs the sensor's, same magnitude", ...
                max(abs(abs(wRefBody(:, idx)) - abs(w(:, idx))), [], 'all') / max(max(abs(w(:, idx)), [], 'all'), realmin), ...
                1e-12, "-", ...
                sprintf("magnitudes must match whatever the sense; the SIGN ratio measured here is %+.1f, which is the convention fact O-32 asks for", median(rel(isfinite(rel)), 'all')));

            % Magnitude on the real arc: the reason this term is modelled at all.
            sReal = NonGravForces.sensor.Electrostatic(zeros(3, 1), eye(3), dr, []);
            yReal = sReal.observe(struct('a', zeros(3, numel(tc.ep.sec)), 'omega', tc.w, 'omegaDot', tc.wd)).value;
            tc.verifyBoundAndRecord("proof-mass coupling magnitude on the real GRACE-C arc", ...
                max(vecnorm(yReal(:, 4:end-3))), 1e-7, "m/s^2", ...
                "a few hundred micrometres at the yaw-steering rate: order 1e-9, above the 1e-10 noise floor and below the drag");
        end
    end

    % ===================================================================== precision
    methods (Test, TestTags = {'precision'})
        function ElectrostaticPrecision(tc)
            % The partials against central differences of observe itself. Every parameter is
            % perturbed in its own natural size: a bias in m/s^2, a scale dimensionless, an offset
            % in metres, so one step size cannot be right for all fifteen.
            b0 = [1e-6; -3e-6; 2e-7]; S0 = [1.05 0.01 -0.02; 0.005 0.96 0.008; -0.01 0.002 1.01];
            dr0 = [2.34e-4; -1.1e-4; 3.0e-4];
            dyn = tc.scene(25);
            s = NonGravForces.sensor.Electrostatic(b0, S0, dr0, []);
            [J, names] = s.partials(dyn);
            theta = [b0; S0(:); dr0];
            % THE MODEL IS EXACTLY LINEAR in all fifteen parameters, so a central difference is
            % exact for ANY step and the only error is cancellation -- which a LARGER step reduces,
            % the opposite of the usual rule. Steps of 1e-9/1e-6/1e-7 measured 2.2e-8 on the runner
            % (2026-09-08), pure cancellation against a 1e-6 bias; these steps put the difference
            % three orders above it.
            step = [1e-4 * ones(3, 1); 1e-2 * ones(9, 1); 1e-3 * ones(3, 1)];
            worst = 0;
            for p = 1:15
                tp = theta; tp(p) = tp(p) + step(p);
                tm = theta; tm(p) = tm(p) - step(p);
                yp = tNgfSensor.build(tp).observe(dyn).value;
                ym = tNgfSensor.build(tm).observe(dyn).value;
                num = reshape((yp - ym) / (2 * step(p)), [], 1);
                ana = J(:, p);
                sc = max(max(abs(num)), realmin);
                worst = max(worst, max(abs(ana - num)) / sc);
            end
            tc.verifyBoundAndRecord("Electrostatic partials vs central differences (15 parameters)", ...
                worst, 1e-9, "-", ...
                "exact linearity plus a step chosen to keep the difference well above eps of the reading: what is left is rounding, not truncation");
            tc.verifyEqual(numel(names), 15);
        end
    end

    % ================================================================ vectorization
    methods (Test, TestTags = {'vectorization'})
        function ElectrostaticVectorization(tc)
            % K epochs at once and K epochs one at a time are the same numbers, EXCEPT where the
            % filter is on: a filtered sample depends on its neighbours by construction, so a
            % single epoch cannot reproduce it and the mask says so. Both halves are asserted.
            s = NonGravForces.sensor.Electrostatic([1e-6; -3e-6; 2e-7], diag([1.05 0.96 1.01]), [2e-4; 0; -1e-4], []);
            dyn = tc.scene(20);
            Y = s.observe(dyn).value;
            worst = 0;
            for k = 1:20
                one = struct('a', dyn.a(:, k), 'omega', dyn.omega(:, k), 'omegaDot', dyn.omegaDot(:, k));
                worst = max(worst, max(abs(s.observe(one).value - Y(:, k))));
            end
            tc.verifyBoundAndRecord("Electrostatic, one epoch at a time vs the whole arc", worst, 0, "m/s^2", ...
                "without a filter every sample is independent, so the batch may not change a single one");
            sf = NonGravForces.sensor.Electrostatic([1e-6; -3e-6; 2e-7], diag([1.05 0.96 1.01]), [2e-4; 0; -1e-4], ones(1, 5) / 5);
            yf = sf.observe(dyn);
            tc.verifyFalse(all(yf.mask(:)), 'a filtered arc must mark its edges invalid');
            tc.verifyEqual(nnz(~yf.mask(1, :)), 4, 'a 5-tap kernel invalidates two samples at each end');
            % A partial matrix must be filtered exactly as the observation is.
            Jf = sf.partials(dyn);
            tc.verifyBoundAndRecord("filtered partials vs the filtered observation, bias column", ...
                max(abs(Jf(1:3:end, 1) - conv(ones(1, 20), ones(1, 5) / 5, 'same')')), 1e-16, "-", ...
                "the bias enters every sample as 1, so its filtered column is the kernel's step response");
        end
    end

    % ==================================================================== robustness
    methods (Test, TestTags = {'robustness'})
        function ElectrostaticRobustness(tc)
            dyn = tc.scene(20);
            % A zero offset removes the coupling entirely: the reading is bias plus scaled input.
            s0 = NonGravForces.sensor.Electrostatic([1e-6; 0; 0], diag([1.05 0.96 1.01]), zeros(3, 1), []);
            y0 = s0.observe(dyn).value;
            tc.verifyBoundAndRecord("zero proof-mass offset removes the coupling", ...
                max(abs(y0 - ([1e-6; 0; 0] + diag([1.05 0.96 1.01]) * dyn.a)), [], 'all'), 0, "m/s^2", ...
                "with dr = 0 both cross products vanish identically, not approximately");
            % A proof mass ON the rotation axis of a pure spin feels no coupling: omega x dr = 0
            % and omegaDot is parallel to it too. This is a rigid-body identity, not a tolerance.
            K = 12; ax = [0; 0; 1];
            spin = struct('a', zeros(3, K), 'omega', repmat(2e-3 * ax, 1, K), 'omegaDot', repmat(1e-6 * ax, 1, K));
            sAx = NonGravForces.sensor.Electrostatic(zeros(3, 1), eye(3), 5e-4 * ax, []);
            tc.verifyBoundAndRecord("a proof mass on the spin axis feels nothing", ...
                max(abs(sAx.observe(spin).value), [], 'all'), 0, "m/s^2", ...
                "omega x dr and omegaDot x dr are both zero when dr is parallel to the axis");
            % One epoch is a legal arc; a filter longer than the arc leaves nothing valid.
            one = struct('a', dyn.a(:, 1), 'omega', dyn.omega(:, 1), 'omegaDot', dyn.omegaDot(:, 1));
            tc.verifySize(s0.observe(one).value, [3 1]);
            sLong = NonGravForces.sensor.Electrostatic(zeros(3, 1), eye(3), zeros(3, 1), ones(1, 41) / 41);
            tc.verifyFalse(any(sLong.observe(one).mask(:)), 'a 41-tap kernel on one sample leaves nothing valid');
            % The gravity gradient enters where the equation puts it and nowhere else.
            T = repmat(diag([2.7e-6, -1.35e-6, -1.35e-6]), 1, 1, 20);       % order GM/r^3 at 490 km
            dg = dyn; dg.gravityGradient = T;
            sG = NonGravForces.sensor.Electrostatic(zeros(3, 1), eye(3), [2e-4; 0; -1e-4], []);
            yg = sG.observe(dg);
            tc.verifyEqual(yg.info.gradient, "supplied");
            tc.verifyBoundAndRecord("the gradient term equals -T dr exactly", ...
                max(abs(yg.value - sG.observe(dyn).value + reshape(pagemtimes(T, [2e-4; 0; -1e-4]), 3, 20)), [], 'all'), ...
                1e-21, "m/s^2", "one matrix-vector product, subtracted where the observation equation subtracts it; eps(1e-7) is 1.3e-23, so this is the cancellation floor with room");
        end
    end

    % =================================================================== metamorphic
    methods (Test, TestTags = {'metamorphic'})
        function ElectrostaticMetamorphic(tc)
            dyn = tc.scene(20);
            b = [1e-6; -3e-6; 2e-7]; S = diag([1.05 0.96 1.01]); dr = [2e-4; 0; -1e-4];
            s = NonGravForces.sensor.Electrostatic(b, S, dr, []);
            y = s.observe(dyn).value;
            % 1. The bias is additive and nothing else: changing it shifts every sample by the same
            %    vector, whatever the dynamics.
            s2 = NonGravForces.sensor.Electrostatic(b + [1e-5; 2e-5; -3e-5], S, dr, []);
            tc.verifyBoundAndRecord("a bias change is a rigid shift of the whole series", ...
                max(abs((s2.observe(dyn).value - y) - repmat([1e-5; 2e-5; -3e-5], 1, 20)), [], 'all'), ...
                1e-20, "m/s^2", "bias enters once, outside everything else; eps(1e-5) is 1.7e-21");
            % 2. Doubling the scale doubles the part that is not bias.
            s3 = NonGravForces.sensor.Electrostatic(b, 2 * S, dr, []);
            % The bound is COMPUTED, not guessed. Subtracting a 3e-6 bias from a 1e-6 reading to
            % recover a 1e-7 signal cancels, and the floor is eps of the larger term over the
            % smaller one. Writing 1e-15 here from an estimate reddened the gate at 1.4e-15
            % (2026-09-08); the floor below is 4e-15 and the factor of ten is the margin.
            floorRel = 10 * eps(max(abs([y(:); b])) ) / max(abs(y - b), [], 'all');
            tc.verifyBoundAndRecord("doubling the scale doubles the non-bias part", ...
                max(abs((s3.observe(dyn).value - b) - 2 * (y - b)), [], 'all') / max(abs(y - b), [], 'all'), ...
                floorRel, "-", "the scale multiplies the sensed acceleration and only that; the bound is the cancellation floor of removing a bias three times the signal");
            % 3. The coupling is linear in dr: two offsets added give the two readings added,
            %    minus the bias counted twice.
            d1 = [3e-4; 0; 0]; d2 = [0; -2e-4; 1e-4];
            f = @(d) NonGravForces.sensor.Electrostatic(zeros(3, 1), S, d, []).observe(dyn).value;
            tc.verifyBoundAndRecord("the coupling is linear in the proof-mass offset", ...
                max(abs(f(d1 + d2) - (f(d1) + f(d2) - f(zeros(3, 1)))), [], 'all') / max(abs(f(d1)), [], 'all'), ...
                1e-14, "-", "both cross-product terms are linear operators acting on dr");
            % 4. Reversing the rotation reverses the Euler term and leaves the centrifugal one:
            %    omega -> -omega flips omega x (omega x dr) not at all and omegaDot x dr not at all
            %    unless omegaDot flips too, so only flipping BOTH must leave the centrifugal part
            %    and reverse the Euler part. Checked by isolating each with a null input.
            sc = NonGravForces.sensor.Electrostatic(zeros(3, 1), eye(3), dr, []);
            zeroA = struct('a', zeros(3, 20), 'omega', dyn.omega, 'omegaDot', zeros(3, 20));
            flipW = zeroA; flipW.omega = -dyn.omega;
            tc.verifyBoundAndRecord("the centrifugal term is even in omega", ...
                max(abs(sc.observe(flipW).value - sc.observe(zeroA).value), [], 'all'), 1e-21, "m/s^2", ...
                "omega x (omega x dr) contains omega twice, so its sign cannot depend on omega's");
            zeroW = struct('a', zeros(3, 20), 'omega', zeros(3, 20), 'omegaDot', dyn.omegaDot);
            flipD = zeroW; flipD.omegaDot = -dyn.omegaDot;
            tc.verifyBoundAndRecord("the Euler term is odd in omegaDot", ...
                max(abs(sc.observe(flipD).value + sc.observe(zeroW).value), [], 'all'), 1e-21, "m/s^2", ...
                "omegaDot x dr contains omegaDot once");
        end
    end

    % ========================================================================= speed
    methods (Test, TestTags = {'speed'})
        function ElectrostaticSpeed(tc)
            % The reading is vectorised over epochs and the partials are a loop over them, which is
            % the honest shape for a 15-column Jacobian. What must hold is that neither is
            % quadratic: ten times the epochs must not cost a hundred times as much.
            s = NonGravForces.sensor.Electrostatic([1e-6; -3e-6; 2e-7], diag([1.05 0.96 1.01]), [2e-4; 0; -1e-4], []);
            small = tc.scene(6); big = tc.scene(60);
            s.observe(big); s.partials(big);                      % warm
            tObsBig = tNgfSensor.timeIt(@() s.observe(big));
            tObsSmall = tNgfSensor.timeIt(@() s.observe(small));
            tParBig = tNgfSensor.timeIt(@() s.partials(big));
            tParSmall = tNgfSensor.timeIt(@() s.partials(small));
            rObs = tObsBig / max(tObsSmall, eps);
            rPar = tParBig / max(tParSmall, eps);
            tc.verifyBoundAndRecord("Electrostatic observe, 60 epochs / 6 epochs", rObs, 10, "-", ...
                "linear in K would be 10 and a fixed overhead pulls it below; above 10 would mean the work is not vectorised");
            tc.verifyBoundAndRecord("Electrostatic partials, 60 epochs / 6 epochs", rPar, 20, "-", ...
                "a per-epoch loop of fixed work is linear; the allowance is generous because the loop body is tiny and the timer is not");
        end
    end

    % ============================================== the CRN default kernel (N-04)
    % Owner ruling 2026-10-14: the default kernel is timeSeriesPreparation.crnKernel("ACC") on a 10 Hz
    % grid, which the sensor checks from dyn.epoch. The taps' authority is that toolbox; what is
    % asserted here is that this class takes them unchanged, applies them as the ATBD defines the
    % filter, refuses every input that would make it a different filter, and samples like L1B.
    methods
        function dyn = scene10(~, K)
            %SCENE10 K samples on the 10 Hz grid; a slow, non-trivial signal, no rotation.
            t = (0:K-1) / 10;
            a = 1e-7 * [sin(2 * pi * t / 600); 0.3 * cos(2 * pi * t / 900); 0.1 * sin(2 * pi * t / 1300)] - [3e-7; 0; 0];
            dyn = struct('a', a, 'omega', zeros(3, K), 'omegaDot', zeros(3, K), 'epoch', t);
        end
    end
    methods (Test, TestTags = {'contract'})
        function ElectrostaticCrnContract(tc)
            E = @NonGravForces.sensor.Electrostatic;
            s = E(zeros(3, 1), eye(3), zeros(3, 1));
            tc.verifyEqual(s.kernelSource, "crn ACC");
            tc.verifyEqual(s.sampleRate, 10);
            tc.verifyEqual(numel(s.kernel), 1407, 'ATBD App. B: Nf = fs*Tf = 10 Hz * 140.7 s');
            dyn = tc.scene10(2000);
            y = s.observe(dyn);
            tc.verifySize(y.value, [3 2000]);
            tc.verifyEqual(y.info.kernel, "crn ACC"); tc.verifyEqual(y.info.outputStride, 1);
            tc.verifyEqual(nnz(y.mask(1, :)), 2000 - 1406, 'Nh = 703 samples at each end are invalid');
            % Every input that would make it a different filter is refused, each by name.
            noEp = rmfield(dyn, 'epoch');
            tc.verifyErrorId(@() s.observe(noEp), 'NonGravForces:Electrostatic:inputDyn');
            oneHz = dyn; oneHz.epoch = 0:1999;
            tc.verifyErrorId(@() s.observe(oneHz), 'NonGravForces:Electrostatic:inputDyn');
            short = dyn; short.epoch = dyn.epoch(1:10);
            tc.verifyErrorId(@() s.observe(short), 'NonGravForces:Electrostatic:inputDyn');
            cellEp = dyn; cellEp.epoch = num2cell(dyn.epoch);
            tc.verifyErrorId(@() s.observe(cellEp), 'NonGravForces:Electrostatic:inputDyn');
            tc.verifyErrorId(@() s.partials(oneHz), 'NonGravForces:Electrostatic:inputDyn');
            tc.verifyErrorId(@() E(zeros(3, 1), eye(3), zeros(3, 1), "crn", 'SampleRate', 1), 'NonGravForces:Electrostatic:inputKernel');
            tc.verifyErrorId(@() E(zeros(3, 1), eye(3), zeros(3, 1), "boxcar"), 'NonGravForces:Electrostatic:inputKernel');
            tc.verifyErrorId(@() E(zeros(3, 1), eye(3), zeros(3, 1), struct('taps', 1)), 'NonGravForces:Electrostatic:inputKernel');
            tc.verifyErrorId(@() E(zeros(3, 1), eye(3), zeros(3, 1), {1}), 'NonGravForces:Electrostatic:inputKernel');
            tc.verifyErrorId(@() E(zeros(3, 1), eye(3), zeros(3, 1), "crn", 'OutputRate', 3), 'NonGravForces:Electrostatic:inputShape');
            % ...and the calls that must succeed beside them: unfiltered at 1 Hz without epochs, and a
            % crnKernel struct with options, whose own rate the sensor then requires.
            sU = E(zeros(3, 1), eye(3), zeros(3, 1), [], 'SampleRate', 1);
            u = sU.observe(rmfield(tc.scene(20), 'epoch'));
            tc.verifyEqual(u.info.kernel, "none");
            k2 = timeSeriesPreparation.crnKernel("ACC", Tf = 70.7);
            s2 = E(zeros(3, 1), eye(3), zeros(3, 1), k2);
            tc.verifyEqual(s2.kernelSource, "crn ACC");
            tc.verifyEqual(numel(s2.kernel), 707);
            % THE DEPENDENCY IS REFUSED BY NAME WHEN IT IS ABSENT, provoked rather than assumed: the
            % package is taken off the path for this call only and the path is put back whatever happens.
            % EVERY copy goes: a host whose saved path holds a second clone (timeSeriesPreparation's setup
            % calls savepath since its 1.7.0) resolved the package again after one rmpath (2026-12-04).
            saved = path; restore = onCleanup(@() path(saved));
            for k = 1:10
                hit = which('timeSeriesPreparation.crnKernel');
                if isempty(hit), break, end
                rmpath(fileparts(fileparts(hit)));
            end
            tc.assertEmpty(which('timeSeriesPreparation.crnKernel'), 'the package must be off the path for this check');
            tc.verifyErrorId(@() E(zeros(3, 1), eye(3), zeros(3, 1)), 'NonGravForces:Electrostatic:depMissing');
            tc.verifyClass(E(zeros(3, 1), eye(3), zeros(3, 1), []), 'NonGravForces.sensor.Electrostatic');
            clear restore
            tc.verifyNotEmpty(which('timeSeriesPreparation.crnKernel'), 'the path must be restored');
        end
    end
    methods (Test, TestTags = {'reference'})
        function ElectrostaticCrnReference(tc)
            % 1. The taps ARE timeSeriesPreparation's, unchanged: one authority (R1).
            s = NonGravForces.sensor.Electrostatic(zeros(3, 1), eye(3), zeros(3, 1));
            k = timeSeriesPreparation.crnKernel("ACC");
            tc.verifyEqual(s.kernel, k.F(:)', 'the sensor must apply the toolbox kernel bit for bit');
            % 2. Against a PUBLISHED number this class never computes: the ATBD kernel as printed has
            %    DC gain 1 + 1.115e-7 (timeSeriesPreparation CONCEPT 8, crnKernel help). A constant
            %    reaches the interior multiplied by exactly that. Printed to four digits: +-5e-11. An
            %    independent Python evaluation of ATBD App. B (2026-10-14) gives 1 + 1.11516e-7.
            K = 1600; c = 2.5e-7;
            dyn = struct('a', repmat([c; 0; 0], 1, K), 'omega', zeros(3, K), 'omegaDot', zeros(3, K), 'epoch', (0:K-1) / 10);
            y = s.observe(dyn);
            gain = y.value(1, y.mask(1, :)) / c;
            tc.verifyBoundAndRecord("CRN DC gain through the sensor vs the printed 1 + 1.115e-7", ...
                max(abs(gain - (1 + 1.115e-7))), 5e-11, "-", "half a unit in the fourth printed digit of 1.115e-7");
            % 3. Unit gain at f0 = 0.37 mHz, where the kernel is normalised. The kernel is symmetric,
            %    so it has zero phase, and a sinusoid at f0 must come out of the interior unchanged.
            %    The bound is COMPUTED: one Nf-term dot product, ten times its rounding.
            t = (0:K-1) / 10; x = 1e-7 * cos(2 * pi * k.f0 * t + 0.3);
            dyn.a = [x; zeros(2, K)];
            yf = s.observe(dyn);
            bound = 10 * numel(k.F) * eps * sum(abs(k.F));
            tc.verifyBoundAndRecord("CRN at f0: interior output vs input, relative to the amplitude", ...
                max(abs(yf.value(1, yf.mask(1, :)) - x(yf.mask(1, :)))) / 1e-7, bound, "-", ...
                "normalised to unit response at f0 and zero phase by symmetry; the bound is 10x an Nf-term dot product's rounding");
        end
    end
    methods (Test, TestTags = {'precision'})
        function ElectrostaticCrnPrecision(tc)
            % The partials go through the same kernel as the reading. The bias enters every sample
            % as 1, so its filtered column is the kernel's sum in the interior; a scale column is
            % the filtered input it multiplies. Bounds computed from the dot product's rounding.
            b = [1e-6; -3e-6; 2e-7]; S = diag([1.05 0.96 1.01]);
            s = NonGravForces.sensor.Electrostatic(b, S, zeros(3, 1));
            dyn = tc.scene10(1600);
            [J, names] = s.partials(dyn);
            y = s.observe(dyn);
            in = y.mask(1, :);
            nf = numel(s.kernel);
            bound = 10 * nf * eps * sum(abs(s.kernel));
            tc.verifyBoundAndRecord("filtered bias column vs the kernel's sum", ...
                max(abs(J(find(in) * 3 - 2, 1) - sum(s.kernel))), bound, "-", "the bias column is the step response, flat in the interior");
            ref = conv(dyn.a(1, :), s.kernel, 'same');
            col = J(1:3:end, strcmp(names, "scale_11"))';
            tc.verifyBoundAndRecord("filtered scale column vs the filtered input", ...
                max(abs(col(in) - ref(in))) / max(abs(ref(in))), bound, "-", "the same convolution, so equal to rounding");
            % The reading is linear in theta: J*theta reproduces it in the interior.
            theta = [b; S(:); zeros(3, 1)];
            yJ = reshape(J * theta, 3, []);
            tc.verifyBoundAndRecord("J*theta vs the filtered reading", ...
                max(abs(yJ(:, in) - y.value(:, in)), [], 'all') / max(abs(y.value(:, in)), [], 'all'), 1e3 * bound, "-", ...
                "fifteen columns summed; cancellation against a 3e-6 bias is the floor, hence the larger factor");
        end
    end
    methods (Test, TestTags = {'robustness'})
        function ElectrostaticCrnRobustness(tc)
            s = NonGravForces.sensor.Electrostatic(zeros(3, 1), eye(3), zeros(3, 1));
            % An arc shorter than the kernel leaves nothing valid, and says so rather than guessing.
            y = s.observe(tc.scene10(1000));
            tc.verifyFalse(any(y.mask(:)), 'a 1407-tap kernel on 1000 samples leaves nothing valid');
            % One sample is a legal arc: there is no grid to check, and nothing is valid either.
            one = tc.scene10(1);
            tc.verifySize(s.observe(one).value, [3 1]);
            tc.verifyFalse(any(s.observe(one).mask));
            % The three accepted epoch forms are the same grid and give the same numbers.
            dyn = tc.scene10(1500);
            yNum = s.observe(dyn).value;
            d2 = dyn; d2.epoch = datetime(2020, 1, 1) + seconds(dyn.epoch);
            d3 = dyn; d3.epoch = struct('day', repmat(58849, 1, 1500), 'sec', 3600 + dyn.epoch);
            tc.verifyEqual(s.observe(d2).value, yNum);
            tc.verifyEqual(s.observe(d3).value, yNum);
            % ...and an epoch struct that CROSSES MIDNIGHT, where the day field carries the step
            % (numerics review L-3, 2026-12-04: a wrong day length went unseen by every test).
            d6 = dyn; d6.epoch = struct('day', [repmat(58849, 1, 700), repmat(58850, 1, 800)], ...
                'sec', [86400 - 70 + dyn.epoch(1:700), dyn.epoch(701:1500) - 70]);
            tc.verifyEqual(s.observe(d6).value, yNum);
            % A grid off by one part in 1e8 per step is still the grid; one 0.2 s step is not.
            d5 = dyn; d5.epoch = dyn.epoch * (1 + 1e-8);
            tc.verifyEqual(s.observe(d5).value, yNum);
            d4 = dyn; d4.epoch(800:end) = d4.epoch(800:end) + 0.1;
            tc.verifyErrorId(@() s.observe(d4), 'NonGravForces:Electrostatic:inputDyn');
        end
    end
    methods (Test, TestTags = {'metamorphic'})
        function ElectrostaticCrnMetamorphic(tc)
            % SAMPLED, NEVER AVERAGED: 'OutputRate' 1 is the full-rate result at every tenth sample,
            % bit for bit, for the reading, its mask, its epochs and its partials (L1B forms ACT1B so).
            b = [1e-6; -3e-6; 2e-7]; S = diag([1.05 0.96 1.01]); dr = [2e-4; 0; -1e-4];
            full = NonGravForces.sensor.Electrostatic(b, S, dr);
            one = NonGravForces.sensor.Electrostatic(b, S, dr, "crn", 'OutputRate', 1);
            dyn = tc.scene10(1601);
            yF = full.observe(dyn); y1 = one.observe(dyn);
            idx = 1:10:1601;
            tc.verifyEqual(y1.value, yF.value(:, idx));
            tc.verifyEqual(y1.mask, yF.mask(:, idx));
            tc.verifyEqual(y1.epoch, dyn.epoch(idx));
            tc.verifyEqual(y1.info.outputStride, 10);
            JF = full.partials(dyn); J1 = one.partials(dyn);
            rows = reshape((idx - 1) * 3 + (1:3)', [], 1);
            tc.verifyEqual(J1, JF(rows, :));
            % Linearity of the filter: the reading of a sum is the sum of the readings, bias once.
            d1 = dyn; d2 = dyn; d2.a = 2 * dyn.a + 1e-8;
            ds = dyn; ds.a = d1.a + d2.a;
            z = NonGravForces.sensor.Electrostatic(zeros(3, 1), S, zeros(3, 1));
            ys = z.observe(ds); ya = z.observe(d1); yb = z.observe(d2);
            m = ys.mask;
            bound = 30 * numel(z.kernel) * eps * sum(abs(z.kernel));
            tc.verifyBoundAndRecord("the CRN-filtered reading is linear in the acceleration", ...
                max(abs(ys.value(m) - ya.value(m) - yb.value(m))) / max(abs(ys.value(m))), bound, "-", ...
                "one convolution, linear by construction; the bound is computed: three Nf-term dot products, ten times their rounding each");
        end
    end

    methods (Static)
        function r = rmsOf(x)
            %RMSOF Root mean square. rms() lives in the Signal Processing Toolbox, which C2 rules  % toolboxScan:allow
            % out, and a test may not depend on a product the toolbox itself refuses to need.
            r = sqrt(mean(x.^2));
        end
        function el = timeIt(f)
            %TIMEIT The median of five runs: one scheduling hiccup should not decide a ratio (T5).
            t = zeros(1, 5);
            for k = 1:5, t0 = tic; f(); t(k) = toc(t0); end
            el = median(t);
        end
        function s = build(theta)
            %BUILD A sensor from the 15-parameter vector, in the order partials documents.
            s = NonGravForces.sensor.Electrostatic(theta(1:3), reshape(theta(4:12), 3, 3), theta(13:15), []);
        end
    end

    % =========================================================== AtomInterferometer
    methods (Static)
        function s = ai(varargin)
            %AI A rubidium two-photon instrument on a 10 Hz grid, the CARIOQA-class configuration.
            s = NonGravForces.sensor.AtomInterferometer(1.610e7, 0.5, 2, [1; 0; 0], ...
                'SampleRate', 10, varargin{:});
        end
    end
    methods (Test, TestTags = {'contract'})
        function AtomInterferometerContract(tc)
            s = tNgfSensor.ai();
            tc.verifyEqual(s.numParameters(), 2);
            tc.verifyEqual(s.name, "atomInterferometer");
            tc.verifyTrue(isa(s, 'NonGravForces.sensor.Sensor'));
            K = 200;
            dyn = struct('a', [3e-7 * ones(1, K); zeros(2, K)]);
            y = s.observe(dyn);
            tc.verifySize(y.value, [1 K]); tc.verifySize(y.mask, [1 K]);
            tc.verifyEqual(y.frame, "beam");
            tc.verifyEqual(y.info.deadTime_s, 1, 'cycle 2 s minus 2T = 1 s of interrogation leaves 1 s blind');
            [J, names] = s.partials(dyn);
            tc.verifySize(J, [K 2]);
            tc.verifyEqual(names, ["phaseBias", "gainError"]);
            tc.verifySize(s.noiseModel([1e-3 1e-2]), [1 2]);

            A = @NonGravForces.sensor.AtomInterferometer;
            tc.verifyErrorId(@() A(1.6e7, 0.5, 0.5, [1; 0; 0]), 'NonGravForces:AtomInterferometer:inputRange');
            tc.verifyErrorId(@() A(-1, 0.5, 2, [1; 0; 0]), 'NonGravForces:AtomInterferometer:inputRange');
            tc.verifyErrorId(@() A(1.6e7, 0.5, 2, [0; 0; 0]), 'NonGravForces:AtomInterferometer:inputRange');
            tc.verifyErrorId(@() A(1.6e7, 0.5, 2, [1; 0]), 'NonGravForces:AtomInterferometer:inputShape');
            tc.verifyErrorId(@() A(NaN, 0.5, 2, [1; 0; 0]), 'NonGravForces:AtomInterferometer:numericNaN');
            tc.verifyErrorId(@() s.observe(struct('b', 1)), 'NonGravForces:AtomInterferometer:inputDyn');
            tc.verifyErrorId(@() s.observe(struct('a', ones(2, 5))), 'NonGravForces:AtomInterferometer:inputShape');
            bad = dyn; bad.a(1) = Inf;
            tc.verifyErrorId(@() s.observe(bad), 'NonGravForces:AtomInterferometer:numericNaN');
            sr = tNgfSensor.ai('Coriolis', true);
            tc.verifyErrorId(@() sr.observe(dyn), 'NonGravForces:AtomInterferometer:inputDyn');
            tc.verifyErrorId(@() sr.observe(struct('a', dyn.a, 'omega', ones(3, 5), 'atomVelocity', ones(3, K))), ...
                'NonGravForces:AtomInterferometer:inputShape');
            % the retired field is refused, not ignored, with and without rotation (LP-C F6)
            tc.verifyErrorId(@() sr.observe(struct('a', dyn.a, 'omega', ones(3, K), 'velocity', ones(3, K))), ...
                'NonGravForces:AtomInterferometer:inputDyn');
            tc.verifyErrorId(@() s.observe(struct('a', dyn.a, 'velocity', ones(3, K))), ...
                'NonGravForces:AtomInterferometer:inputDyn');
            tc.verifyErrorId(@() s.noiseModel(0), 'NonGravForces:AtomInterferometer:inputShape');
        end
    end
    methods (Test, TestTags = {'contract'})
        function AtomInterferometerRotationAlias(tc)
            % 'Rotation' was renamed 'Coriolis' in 1.1.0 (everywhere else 'Rotation' is a matrix): the old name
            % still works, warns with its own identifier, and builds the same instrument, bitwise.
            K = 200;
            dyn = struct('a', [3e-7 * ones(1, K); zeros(2, K)], 'omega', repmat([0; 1.1e-3; 0], 1, K), ...
                'atomVelocity', repmat([1e-3; 0; 2e-3], 1, K));
            sNew = tNgfSensor.ai('Coriolis', true);
            sOld = tc.verifyWarning(@() tNgfSensor.ai('Rotation', true), 'NonGravForces:AtomInterferometer:deprecatedName');
            tc.verifyTrue(sOld.useRotation);
            tc.verifyEqual(sOld.observe(dyn).value, sNew.observe(dyn).value, "'Rotation' and 'Coriolis' read alike");
            tc.verifyEqual(sOld.partials(dyn), sNew.partials(dyn), "and their partials agree");
            tc.verifyFalse(tNgfSensor.ai().useRotation, 'without either name there is no Coriolis phase');
            tc.verifyWarningFree(@() tNgfSensor.ai('Coriolis', false));
        end
    end
    methods (Test, TestTags = {'reference'})
        function AtomInterferometerReference(tc)
            % THE IDENTITY IS THE ORACLE: for a CONSTANT acceleration the triangular weighting has
            % unit sum, so the phase must be exactly k_eff a T^2 -- the textbook result, and the
            % thing that would break first if the kernel were normalised wrongly.
            s = tNgfSensor.ai();
            a0 = 3.2e-7; K = 400;
            y = s.observe(struct('a', [a0 * ones(1, K); zeros(2, K)]));
            want = 1.610e7 * a0 * 0.5^2;
            tc.verifyBoundAndRecord("constant acceleration gives exactly k_eff a T^2", ...
                max(abs(y.value(y.mask) - want)) / want, 1e-15, "-", ...
                "the kernel is normalised to unit sum, so a constant passes through untouched");
            % The Coriolis phase against an independent evaluation of -2 k_eff T^2 <n, omega x v_at>,
            % with omega and v_at constant so the weighting is again exact.
            sr = tNgfSensor.ai('Coriolis', true);
            w0 = [0; 0; 1.1e-3]; v0 = [0; 1e-3; 0];                % 1 mm/s atom velocity relative to the instrument
            dyn = struct('a', zeros(3, K), 'omega', repmat(w0, 1, K), 'atomVelocity', repmat(v0, 1, K));
            yr = sr.observe(dyn);
            wantCor = -2 * 1.610e7 * 0.5^2 * dot([1; 0; 0], cross(w0, v0));
            tc.verifyBoundAndRecord("the Coriolis phase matches -2 k_eff T^2 <n, omega x v>", ...
                max(abs(yr.value(yr.mask) - wantCor)) / abs(wantCor), 1e-15, "-", ...
                "an independent evaluation of the same closed form on constant inputs");
            % THE SIZE OF THE TERM, with the right velocity. Until 2026-09-15 this test fed the ORBITAL
            % velocity (7.6 km/s) and recorded 6.73e7 rad, an apparent 16.7 m/s^2; atoms and satellite
            % share that velocity and it cancels (LP-C F6). The atoms' own velocity relative to the
            % instrument is millimetres per second: 2 |omega x v_at| = 2.2e-6 m/s^2 at 1 mm/s and
            % 1.1 mrad/s, 8.9 rad, still seven times a 3e-7 drag. The bound is a ceiling a factor ten
            % above the closed form; the recorded number is the point.
            tc.verifyBoundAndRecord("Coriolis phase for a GRACE-like rate and 1 mm/s atom velocity", ...
                abs(wantCor), 100, "rad", ...
                "2 k_eff T^2 |omega x v_at| = 8.86 rad = 1.41 fringes; ceiling 100");
            tc.verifyBoundAndRecord("Coriolis phase as an equivalent acceleration", ...
                abs(wantCor) / (1.610e7 * 0.5^2) / 3e-7, 100, "-", ...
                "in units of a 3e-7 m/s^2 drag: 7.3, so the rotation term is not a correction to the measurement but a term larger than it");
        end
    end
    methods (Test, TestTags = {'reference'})
        function AtomInterferometerSensitivityReference(tc)
            % THE KERNEL'S TRANSFER FUNCTION against the continuous one. A triangular sensitivity of
            % half-width T has the gain sinc^2(f T) (sinc(x) = sin(pi x)/(pi x)); a cosine centred on
            % an interior sample comes out of the symmetric kernel scaled by exactly the discrete
            % gain, so weighted(i0) / a(i0) IS that gain. Numerics review N-011 (2026-12-04): the taps
            % 1 - |k|/(h + 1) had half-width T + 1/fs, 2.1e-2 (T = 0.5 s) and 4.2e-2 (T = 1 s) off at
            % 0.25 Hz. The cell-integrated triangle leaves the grid's own error, computed independently
            % (Python, exact integral of the triangle over each cell): 4.11e-5 at 0.05 Hz and 1.026e-3
            % at 0.25 Hz for T fs = 5 and 10; the bounds sit 20 % above those.
            fs = 10; K = 401; i0 = 201; t = ((1:K) - i0) / fs;
            worst = zeros(1, 2); fr = [0.05 0.25];
            for T = [0.5 1.0 0.35]                      % 0.35 s: T fs = 3.5, not an integer
                s = NonGravForces.sensor.AtomInterferometer(1.610e7, T, 4, [1; 0; 0], 'SampleRate', fs);
                for i = 1:2
                    y = s.observe(struct('a', [cos(2 * pi * fr(i) * t); zeros(2, K)]));
                    x = pi * fr(i) * T; want = (sin(x) / x)^2;
                    worst(i) = max(worst(i), abs(y.info.weighted(i0) - want) / want);
                end
            end
            tc.verifyBoundAndRecord("AtomInterferometer gain vs sinc^2(f T) at 0.05 Hz", worst(1), 5e-5, "-", ...
                "cell-integrated triangle on a 10 Hz grid, T = 0.5, 1, 0.35 s; Python 4.11e-5 at T fs = 5, 10");
            tc.verifyBoundAndRecord("AtomInterferometer gain vs sinc^2(f T) at 0.25 Hz", worst(2), 1.25e-3, "-", ...
                "cell-integrated triangle on a 10 Hz grid, T = 0.5, 1, 0.35 s; Python 1.026e-3 at T fs = 5, 10");
        end
    end
    methods (Test, TestTags = {'precision'})
        function AtomInterferometerPrecision(tc)
            % The two parameters enter linearly, so central differences with a LARGE step are exact
            % and the only error is cancellation -- the lesson from the Electrostatic partials.
            K = 300;
            t = (0:K-1) / 10;
            dyn = struct('a', [3e-7 + 5e-8 * sin(2 * pi * 0.05 * t); zeros(2, K)]);
            base = [0.3; 0.02];                       % phaseBias, gainError
            s = tNgfSensor.ai('PhaseBias', base(1), 'GainError', base(2));
            J = s.partials(dyn);
            step = [1e-2; 1e-3];
            worst = 0;
            for p = 1:2
                th = base; th(p) = th(p) + step(p);
                sp = tNgfSensor.ai('PhaseBias', th(1), 'GainError', th(2));
                th = base; th(p) = th(p) - step(p);
                sm = tNgfSensor.ai('PhaseBias', th(1), 'GainError', th(2));
                num = (sp.observe(dyn).value - sm.observe(dyn).value)' / (2 * step(p));
                sc = max(max(abs(num)), realmin);
                worst = max(worst, max(abs(J(:, p) - num)) / sc);
            end
            tc.verifyBoundAndRecord("AtomInterferometer partials vs central differences", worst, 1e-10, "-", ...
                "both parameters are exactly linear, so a large step leaves only rounding");
            % The full phase, the wrapped phase and the fringe integer must reconstruct exactly.
            y = s.observe(dyn);
            tc.verifyBoundAndRecord("wrapped phase plus 2 pi times the fringe reconstructs the phase", ...
                max(abs(y.value - (y.info.wrapped + 2 * pi * y.info.fringe))), 1e-12, "rad", ...
                "the split is exact by construction; a caller resolving the ambiguity must get back what was modelled");
            tc.verifyTrue(all(y.info.wrapped >= -pi & y.info.wrapped < pi), 'the wrapped phase must lie in [-pi, pi), what mod returns');
        end
    end
    methods (Test, TestTags = {'vectorization'})
        function AtomInterferometerVectorization(tc)
            % THE KERNEL HAS FINITE SUPPORT, so an interior sample cannot depend on data outside
            % its own window. That is an exact statement -- perturb a distant sample and the
            % interior phase may not move at all -- and it is stronger than comparing two arcs,
            % which would only measure how the edges are handled.
            s = tNgfSensor.ai();
            K = 300; h = 5;                              % T * fs = 5 samples each side
            a = [3e-7 * ones(1, K); zeros(2, K)];
            y0 = s.observe(struct('a', a));
            aP = a; aP(1, 250) = aP(1, 250) + 1e-6;      % a spike far from sample 100
            y1 = s.observe(struct('a', aP));
            % Relative, not exact zero: conv may take an FFT route for a long input, and whether
            % it does is MATLAB's business, not this claim's. The claim is locality, and locality
            % survives either route at the rounding level.
            d = abs(y1.value - y0.value) / max(abs(y0.value));
            tc.verifyBoundAndRecord("a sample outside the window cannot move the phase", ...
                max(d(1:200)), 1e-14, "-", ...
                "the triangular kernel is supported on 2T+1 samples and nothing else enters");
            tc.verifyGreaterThan(d(250), 1e-9, 'and inside the window it must move');
            tc.verifyEqual(nnz(d > 1e-14), 2 * h + 1, ...
                'exactly the window width of samples may change');
        end
    end
    methods (Test, TestTags = {'robustness'})
        function AtomInterferometerRobustness(tc)
            K = 200;
            a = [3e-7 * ones(1, K); zeros(2, K)];
            % DEAD TIME: one reading per cycle and nothing between. 2 s at 10 Hz is every 20th.
            s = tNgfSensor.ai();
            y = s.observe(struct('a', a));
            idx = find(y.mask);
            tc.verifyEqual(unique(diff(idx)), 20, 'a 2 s cycle at 10 Hz leaves one valid sample in twenty');
            % An interrogation window shorter than one sample is not weighted at all, and says so
            % rather than silently convolving with a degenerate kernel.
            sFast = NonGravForces.sensor.AtomInterferometer(1.610e7, 0.02, 1, [1; 0; 0], 'SampleRate', 10);
            yF = sFast.observe(struct('a', a));
            tc.verifyBoundAndRecord("an unresolved window leaves the acceleration unweighted", ...
                max(abs(yF.info.weighted - a(1, :))), 0, "m/s^2", ...
                "T * fs below one sample: the window IS a sample, and pretending otherwise would invent a kernel");
            % An arc shorter than the window leaves nothing valid.
            yShort = s.observe(struct('a', a(:, 1:6)));
            tc.verifyFalse(any(yShort.mask), 'six samples cannot hold an 11-sample window');
            % Rotation with the velocity along the rotation axis produces no Coriolis phase at all.
            sr = tNgfSensor.ai('Coriolis', true);
            ax = [0; 0; 1];
            yPar = sr.observe(struct('a', zeros(3, K), 'omega', repmat(2e-3 * ax, 1, K), ...
                'atomVelocity', repmat(1e-2 * ax, 1, K)));
            tc.verifyBoundAndRecord("velocity along the rotation axis gives no Coriolis phase", ...
                max(abs(yPar.value)), 0, "rad", "omega x v vanishes identically when the two are parallel");
            % Above the cycle Nyquist the noise model reports Inf rather than a number.
            asd = s.noiseModel([1e-3, 1, 10]);
            tc.verifyTrue(isfinite(asd(1)) && all(isinf(asd(2:3))), ...
                'nothing is measured faster than half the cycle rate, and the ASD must say so');
        end
    end
    methods (Test, TestTags = {'metamorphic'})
        function AtomInterferometerMetamorphic(tc)
            K = 400;
            a0 = 3e-7;
            a = [a0 * ones(1, K); zeros(2, K)];
            s = tNgfSensor.ai();
            y = s.observe(struct('a', a));
            % 1. The phase is linear in the acceleration.
            y2 = s.observe(struct('a', 2 * a));
            tc.verifyBoundAndRecord("the phase doubles with the acceleration", ...
                max(abs(y2.value - 2 * y.value)) / max(abs(2 * y.value)), 1e-15, "-", ...
                "k_eff T^2 multiplies a linearly and nothing else touches it");
            % 2. It goes as T^2, which is the whole reason these instruments are sensitive.
            sT = NonGravForces.sensor.AtomInterferometer(1.610e7, 1.0, 4, [1; 0; 0], 'SampleRate', 10);
            yT = sT.observe(struct('a', a));
            tc.verifyBoundAndRecord("doubling the interrogation time quadruples the phase", ...
                abs(max(yT.value) - 4 * max(y.value)) / (4 * max(y.value)), 1e-15, "-", ...
                "T enters squared; for a constant acceleration the weighting is exact at both T");
            % 3. Reversing the beam reverses the sign and nothing else.
            sB = NonGravForces.sensor.AtomInterferometer(1.610e7, 0.5, 2, [-1; 0; 0], 'SampleRate', 10);
            yB = sB.observe(struct('a', a));
            tc.verifyBoundAndRecord("reversing the beam reverses the phase", ...
                max(abs(yB.value + y.value)) / max(abs(y.value)), 1e-15, "-", ...
                "the projection <n, a> is the only place the direction enters");
            % 4. The Coriolis phase is odd in omega: reversing the rotation reverses it.
            sr = tNgfSensor.ai('Coriolis', true);
            w0 = repmat([0; 0; 1.1e-3], 1, K); v0 = repmat([0; 1e-3; 0], 1, K);
            yP = sr.observe(struct('a', zeros(3, K), 'omega', w0, 'atomVelocity', v0));
            yM = sr.observe(struct('a', zeros(3, K), 'omega', -w0, 'atomVelocity', v0));
            tc.verifyBoundAndRecord("the Coriolis phase is odd in omega", ...
                max(abs(yP.value + yM.value)) / max(abs(yP.value)), 1e-15, "-", ...
                "omega x v contains omega once");
            % 5. A phase bias is additive and reaches nothing else.
            sBias = tNgfSensor.ai('PhaseBias', 1.234);
            tc.verifyBoundAndRecord("a phase bias is a rigid shift", ...
                max(abs((sBias.observe(struct('a', a)).value - y.value) - 1.234)), 1e-12, "rad", ...
                "it enters outside the gain and outside the weighting");
        end
    end
    methods (Test, TestTags = {'speed'})
        function AtomInterferometerSpeed(tc)
            % One convolution and a handful of vector operations: linear in K.
            s = tNgfSensor.ai();
            small = struct('a', [3e-7 * ones(1, 200); zeros(2, 200)]);
            big = struct('a', [3e-7 * ones(1, 2000); zeros(2, 2000)]);
            s.observe(big);
            r = tNgfSensor.timeIt(@() s.observe(big)) / max(tNgfSensor.timeIt(@() s.observe(small)), eps);
            tc.verifyBoundAndRecord("AtomInterferometer observe, 2000 epochs / 200 epochs", r, 10, "-", ...
                "linear in K would be 10 and a fixed overhead pulls it below; the convolution is the only term that grows");
        end
    end

    % ==================================================================== DragFree
    methods (Static)
        function [s, t] = df(K, varargin)
            %DF A loop with a 0.1 Hz bandwidth on a 10 Hz grid: 1.6 s time constant, 80 to settle.
            s = NonGravForces.sensor.DragFree(0.1, 1, 'SampleRate', 10, varargin{:});
            t = (0:K-1) / 10;
        end
    end
    methods (Test, TestTags = {'contract'})
        function DragFreeContract(tc)
            [s, t] = tNgfSensor.df(500);
            tc.verifyEqual(s.numParameters(), 4);
            tc.verifyEqual(s.name, "dragFree");
            tc.verifyTrue(isa(s, 'NonGravForces.sensor.Sensor'));
            dyn = struct('a', [3e-7 * ones(size(t)); 1e-7 * sin(t); zeros(size(t))]);
            y = s.observe(dyn);
            tc.verifySize(y.value, [3 500]); tc.verifySize(y.mask, [3 500]);
            tc.verifyEqual(y.frame, "body");
            tc.verifyFalse(any(y.mask(:, 1)), 'the start-up transient must be masked, not delivered');
            tc.verifyTrue(all(y.mask(:, end)));
            tc.verifyEqual(y.info.settleSamples, ceil(5 / (2 * pi * 0.1) * 10));
            [J, names] = s.partials(dyn);
            tc.verifySize(J, [1500 4]);
            tc.verifyEqual(names, ["bias_x", "bias_y", "bias_z", "gainError"]);
            tc.verifySize(s.noiseModel([1e-3 1e-2]), [3 2]);

            D = @NonGravForces.sensor.DragFree;
            tc.verifyErrorId(@() D(0, 1, 'SampleRate', 10), 'NonGravForces:DragFree:inputRange');
            tc.verifyErrorId(@() D(0.1, 0, 'SampleRate', 10), 'NonGravForces:DragFree:inputRange');
            tc.verifyErrorId(@() D(0.1, 1.5, 'SampleRate', 10), 'NonGravForces:DragFree:inputRange');
            tc.verifyErrorId(@() D(0.1, 1, 'SampleRate', 10, 'Authority', 0), 'NonGravForces:DragFree:inputRange');
            tc.verifyErrorId(@() D(0.1, 1, 'SampleRate', 0.1), 'NonGravForces:DragFree:inputRange');
            tc.verifyErrorId(@() D(0.1, 1, 'SampleRate', 10, 'Bias', [1; 2]), 'NonGravForces:DragFree:inputShape');
            tc.verifyErrorId(@() D(NaN, 1, 'SampleRate', 10), 'NonGravForces:DragFree:numericNaN');
            tc.verifyErrorId(@() s.observe(struct('b', 1)), 'NonGravForces:DragFree:inputDyn');
            tc.verifyErrorId(@() s.observe(struct('a', ones(2, 4))), 'NonGravForces:DragFree:inputShape');
            bad = dyn; bad.a(1) = NaN;
            tc.verifyErrorId(@() s.observe(bad), 'NonGravForces:DragFree:numericNaN');
            tc.verifyErrorId(@() s.noiseModel(-1), 'NonGravForces:DragFree:inputShape');
        end
    end
    methods (Test, TestTags = {'reference'})
        function DragFreeReference(tc)
            % THE ORACLE IS THE FREQUENCY RESPONSE, derived on the unit circle from the same
            % difference-equation coefficients but evaluated analytically -- a different route
            % through the same definition, which is what a reference for a filter can be. A
            % steady-state sinusoid in must come out scaled by exactly |S(f)|.
            K = 4000;
            [s, t] = tNgfSensor.df(K);
            settled = 1001:K;                             % 60 time constants in: the transient is gone
            worst = 0;
            for f = [0.01, 0.1, 1]                        % below, at, and above the corner
                x = [sin(2 * pi * f * t); zeros(2, K)];
                y = s.observe(struct('a', x));
                got = tNgfSensor.rmsOf(y.value(1, settled)) / tNgfSensor.rmsOf(x(1, settled));
                want = s.magnitudeResponse(f);
                worst = max(worst, abs(got - want) / want);
            end
            tc.verifyBoundAndRecord("DragFree rejection vs the analytic |S(f)|, three decades", ...
                worst, 1e-6, "-", ...
                "an integer number of periods after 60 time constants; what is left is the residue of the transient, not a modelling difference");
            % The asymptotes are the whole point, so they are asserted as such: full rejection at
            % DC, none well above the corner, and 1/sqrt(2) at the corner for one section.
            tc.verifyBoundAndRecord("DragFree gain at the bandwidth is 1/sqrt(2) for one section", ...
                abs(s.magnitudeResponse(0.1) - 1 / sqrt(2)), 1e-3, "-", ...
                "prewarped since 2026-12-04, so rounding only (1.16e-4 before, the unwarped corner at f_c = fs/100); DragFreePrewarpReference holds the tight bound");
            tc.verifyEqual(s.magnitudeResponse(0), 0, 'a high-pass rejects a constant completely');
            % And a genuinely constant drag is driven to zero, which is what drag-free MEANS.
            yDC = s.observe(struct('a', repmat([3e-7; 0; 0], 1, K)));
            tc.verifyBoundAndRecord("a constant drag is rejected to nothing", ...
                max(abs(yDC.value(:, settled)), [], 'all') / 3e-7, 1e-12, "-", ...
                "the loop has all the time in the world against a constant; what remains is the decayed transient");
        end
    end
    methods (Test, TestTags = {'reference'})
        function DragFreePrewarpReference(tc)
            % THE CORNER IS WHERE THE HELP SAYS IT IS at any f_c < fs/2, not only for f_c << fs
            % (numerics review N-5, 2026-12-04: without prewarping |S(f_c)| was 1.67e-2 above
            % 1/sqrt(2) at f_c = fs/10 and 0.38 at 0.45 fs). Oracle: the warped analog magnitude
            % |r|^n / (1 + r^2)^(n/2), r = tan(pi f dt) / tan(pi f_c dt), evaluated here, and a
            % sinusoid at f_c through the difference equation itself.
            worst = 0;
            for fc = [0.1 1 4.5]                         % fs/100, fs/10, 0.45 fs on a 10 Hz grid
                for n = [1 2]
                    s = NonGravForces.sensor.DragFree(fc, n, 'SampleRate', 10);
                    f = fc * [0.1 0.5 1 2 1.05];
                    f = f(f < 5);
                    r = tan(pi * f / 10) / tan(pi * fc / 10);
                    want = abs(r).^n ./ (1 + r.^2).^(n / 2);
                    worst = max(worst, max(abs(s.magnitudeResponse(f) - want)));
                    worst = max(worst, abs(s.magnitudeResponse(fc) - 2^(-n / 2)));
                end
            end
            tc.verifyBoundAndRecord("DragFree |S| vs the prewarped analog magnitude, f_c up to 0.45 fs", worst, 1e-14, "-", ...
                "the bilinear transform with a prewarped corner IS the warped analog response; rounding only");
            K = 4000; t = (0:K-1) / 10; settled = 1001:K;
            s = NonGravForces.sensor.DragFree(1, 1, 'SampleRate', 10);
            y = s.observe(struct('a', [sin(2 * pi * 1 * t); zeros(2, K)]));
            got = tNgfSensor.rmsOf(y.value(1, settled)) / tNgfSensor.rmsOf(sin(2 * pi * t(settled)));
            tc.verifyBoundAndRecord("DragFree steady-state gain at f_c = fs/10 vs 1/sqrt(2)", abs(got - 1 / sqrt(2)), 1e-6, "-", ...
                "an integer number of periods long after the transient; the difference equation, not the formula");
        end
    end
    methods (Test, TestTags = {'precision'})
        function DragFreePrecision(tc)
            % Both parameters are linear, so a large step makes the central difference exact.
            K = 600;
            [~, t] = tNgfSensor.df(K);
            dyn = struct('a', [3e-7 + 1e-7 * sin(2 * pi * 0.3 * t); 5e-8 * cos(2 * pi * 0.05 * t); zeros(1, K)]);
            base = [1e-9; 2e-9; -1e-9; 0.03];
            mk = @(th) NonGravForces.sensor.DragFree(0.1, 1, 'SampleRate', 10, ...
                'Bias', th(1:3), 'GainError', th(4));
            sBase = mk(base);
            J = sBase.partials(dyn);
            step = [1e-7 * ones(3, 1); 1e-2];
            worst = 0;
            for p = 1:4
                tp = base; tp(p) = tp(p) + step(p);
                tm = base; tm(p) = tm(p) - step(p);
                sp = mk(tp); sm = mk(tm);
                yp = sp.observe(dyn); ym = sm.observe(dyn);
                num = reshape((yp.value - ym.value) / (2 * step(p)), [], 1);
                sc = max(max(abs(num)), realmin);
                worst = max(worst, max(abs(J(:, p) - num)) / sc);
            end
            tc.verifyBoundAndRecord("DragFree partials vs central differences", worst, 1e-9, "-", ...
                "bias and gain both enter linearly; the step is large enough that cancellation is not the limit");
        end
    end
    methods (Test, TestTags = {'vectorization'})
        function DragFreeVectorization(tc)
            % The three axes go through the same filter but share no state. Perturbing one may not
            % touch another, exactly -- a shared accumulator would show here and nowhere else.
            K = 400;
            [s, t] = tNgfSensor.df(K);
            a = [3e-7 * ones(1, K); 1e-7 * sin(t); 2e-8 * cos(t)];
            y0 = s.observe(struct('a', a));
            aP = a; aP(2, :) = aP(2, :) + 4e-7 * sin(3 * t);
            y1 = s.observe(struct('a', aP));
            tc.verifyBoundAndRecord("perturbing the y axis leaves x and z untouched", ...
                max(abs(y1.value([1 3], :) - y0.value([1 3], :)), [], 'all'), 0, "m/s^2", ...
                "one filter state per axis; a shared accumulator would leak here");
            tc.verifyGreaterThan(max(abs(y1.value(2, :) - y0.value(2, :))), 0);
        end
    end
    methods (Test, TestTags = {'robustness'})
        function DragFreeRobustness(tc)
            K = 600;
            [~, t] = tNgfSensor.df(K);
            % SATURATION is the failure mode this class exists to show. A drag far above the
            % authority passes through minus what the thrusters can cancel, and no further.
            big = [2e-5 * ones(1, K); zeros(2, K)];
            sSat = NonGravForces.sensor.DragFree(0.1, 1, 'SampleRate', 10, 'Authority', 5e-6);
            ySat = sSat.observe(struct('a', big));
            settled = 401:K;
            tc.verifyTrue(all(ySat.info.saturated(settled)), 'a 2e-5 drag against 5e-6 of authority must saturate');
            tc.verifyBoundAndRecord("the saturated residual is the drag minus the authority", ...
                max(abs(vecnorm(ySat.value(:, settled)) - (2e-5 - 5e-6))) / (2e-5 - 5e-6), 1e-9, "-", ...
                "the command is clipped in its own direction and the excess is what reaches the payload");
            % An ideal loop (Authority Inf) never saturates and is linear again.
            sIdeal = NonGravForces.sensor.DragFree(0.1, 1, 'SampleRate', 10);
            yIdeal = sIdeal.observe(struct('a', big));
            tc.verifyFalse(any(yIdeal.info.saturated));
            tc.verifyBoundAndRecord("an ideal loop rejects the same constant to nothing", ...
                max(abs(yIdeal.value(:, settled)), [], 'all') / 2e-5, 1e-12, "-", ...
                "with infinite authority the constant is entirely inside the loop's reach");
            % Zero in, zero out, exactly: a filter with zero state and zero input invents nothing.
            yZero = sIdeal.observe(struct('a', zeros(3, K)));
            tc.verifyBoundAndRecord("zero drag gives exactly zero residual", ...
                max(abs(yZero.value), [], 'all'), 0, "m/s^2", "no bias, no input, no state: nothing to produce");
            % One epoch is legal, and it is entirely transient, so nothing is valid.
            yOne = sIdeal.observe(struct('a', [3e-7; 0; 0]));
            tc.verifySize(yOne.value, [3 1]);
            tc.verifyFalse(any(yOne.mask(:)), 'a single sample is all transient and must be masked');
            % A higher order settles longer and is masked longer, which the report must say.
            s3 = NonGravForces.sensor.DragFree(0.1, 3, 'SampleRate', 10);
            y3 = s3.observe(struct('a', [3e-7 * ones(1, K); zeros(2, K)]));
            yRef = sIdeal.observe(struct('a', zeros(3, 2)));
            tc.verifyEqual(y3.info.settleSamples, 3 * yRef.info.settleSamples);
            tc.verifyTrue(all(isfinite(y3.value(:))));
            % The noise model is the COMPLEMENT of the rejection: loudest where the loop is active.
            asd = s3.noiseModel([1e-3, 0.1, 10]);
            tc.verifyTrue(asd(1, 1) > asd(1, 2) && asd(1, 2) > asd(1, 3), ...
                'thruster noise is injected inside the bandwidth and not outside it');
        end
    end
    methods (Test, TestTags = {'metamorphic'})
        function DragFreeMetamorphic(tc)
            K = 600;
            [s, t] = tNgfSensor.df(K);
            a = [3e-7 * ones(1, K); 1e-7 * sin(2 * pi * 0.3 * t); zeros(1, K)];
            y = s.observe(struct('a', a));
            settled = 201:K;
            % 1. Below saturation the loop is linear: double the drag, double the residual.
            y2 = s.observe(struct('a', 2 * a));
            tc.verifyBoundAndRecord("the residual doubles with the drag below saturation", ...
                max(abs(y2.value(:, settled) - 2 * y.value(:, settled)), [], 'all') / max(abs(2 * y.value(:, settled)), [], 'all'), ...
                1e-14, "-", "an unsaturated loop is a linear filter and nothing else");
            % 2. Reversing the drag reverses the residual.
            yM = s.observe(struct('a', -a));
            tc.verifyBoundAndRecord("reversing the drag reverses the residual", ...
                max(abs(yM.value + y.value), [], 'all') / max(abs(y.value), [], 'all'), 1e-14, "-", ...
                "linearity again, in the sign");
            % 3. A bias is additive and reaches nothing else.
            sB = NonGravForces.sensor.DragFree(0.1, 1, 'SampleRate', 10, 'Bias', [1e-9; -2e-9; 3e-9]);
            yB = sB.observe(struct('a', a));
            % The bound is COMPUTED from the cancellation floor, not written. Recovering a 1e-9
            % shift by differencing two residuals of order 1e-7 cannot beat eps of the larger, and
            % 1e-24 written from an estimate reddened the gate at 4.5e-24 -- eps(1e-7) is 1.3e-23,
            % so the guess was below the floor it was measuring against.
            biasFloor = 10 * eps(max(abs(y.value), [], 'all'));   % y is the observe struct, not the array
            tc.verifyBoundAndRecord("a bias is a rigid shift of the residual", ...
                max(abs((yB.value - y.value) - [1e-9; -2e-9; 3e-9]), [], 'all'), ...
                biasFloor, "m/s^2", "it is added outside the filter and outside the gain; the bound is ten times eps of the residual it is differenced out of");
            % 4. MORE BANDWIDTH IS MORE REJECTION at a fixed low frequency, and that is the design
            %    trade the noise model pays for: the same widening lets more thruster noise in.
            fLow = 0.02;
            xs = [sin(2 * pi * fLow * t); zeros(2, K)];
            sNarrow = NonGravForces.sensor.DragFree(0.05, 1, 'SampleRate', 10);
            sWide = NonGravForces.sensor.DragFree(0.4, 1, 'SampleRate', 10);
            yN = sNarrow.observe(struct('a', xs));
            yW = sWide.observe(struct('a', xs));
            rN = tNgfSensor.rmsOf(yN.value(1, settled));
            rW = tNgfSensor.rmsOf(yW.value(1, settled));
            tc.verifyBoundAndRecord("a wider loop rejects a low frequency harder", rW / rN, 1, "-", ...
                "eight times the bandwidth against a 0.02 Hz signal: the ratio must be below one, and how far below is the design trade");
            tc.verifyGreaterThan(sWide.noiseModel(0.1), sNarrow.noiseModel(0.1), ...
                'and it pays for that with thruster noise, which is why the bandwidth is a choice');
        end
    end
    methods (Test, TestTags = {'speed'})
        function DragFreeSpeed(tc)
            % The filter is a per-sample recursion, so it is linear in K by construction. What is
            % measured is that nothing quadratic crept into the surrounding bookkeeping.
            s = NonGravForces.sensor.DragFree(0.1, 1, 'SampleRate', 10);
            small = struct('a', ones(3, 500) * 3e-7);
            big = struct('a', ones(3, 5000) * 3e-7);
            s.observe(big);
            r = tNgfSensor.timeIt(@() s.observe(big)) / max(tNgfSensor.timeIt(@() s.observe(small)), eps);
            tc.verifyBoundAndRecord("DragFree observe, 5000 epochs / 500 epochs", r, 20, "-", ...
                "linear in K would be 10; the allowance covers an interpreted loop whose per-sample cost is small next to the timer");
        end
    end

end
