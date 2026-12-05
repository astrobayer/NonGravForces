classdef AtomInterferometer < NonGravForces.sensor.Sensor
%ATOMINTERFEROMETER Cold-atom interferometer: phase = k_eff a T^2, with dead time, rotation and the 2 pi ambiguity.
%
%   s = NonGravForces.sensor.AtomInterferometer(kEff, T, cycle, beam)
%   s = NonGravForces.sensor.AtomInterferometer(kEff, T, cycle, beam, 'Coriolis', true, 'SampleRate', 10)
%   y = s.observe(dyn);  [J, names] = s.partials(dyn);  asd = s.noiseModel(f)
%
%   WHAT A MACH-ZEHNDER ATOM INTERFEROMETER READS is a phase, not an
%   acceleration, and the difference matters at three points that this class
%   makes explicit rather than hides:
%
%       dphi = phaseBias + (1 + g) k_eff T^2 <n, a>  -  2 (1 + g) k_eff T^2 <n, omega x v_at>
%
%   with n the Raman beam direction in the body frame, T the interrogation time
%   and k_eff the effective wave vector. The second term is the Coriolis phase:
%   a rotating instrument reads the transverse velocity of the ATOMS as an
%   acceleration, which is why an atom interferometer on a satellite needs the
%   attitude rate as an input and not only the acceleration.
%
%   v_at IS THE VELOCITY OF THE ATOM CLOUD RELATIVE TO THE INSTRUMENT, in m/s in
%   the body frame -- its launch velocity and the residual of its release,
%   typically 1e-3 to 1e-2 m/s -- and NOT the orbital velocity. Satellite and
%   atoms share the orbital velocity, so it cancels from the phase; fed the
%   orbital 7.6 km/s, the phase would read an apparent 16.7 m/s^2 that no
%   instrument sees. At 1.1 mrad/s, 1e-3 m/s of atom velocity is an apparent
%   2.2e-6 m/s^2, still seven times a 3e-7 drag: the term remains essential, at
%   the right size.
%
%   ONE: THE PHASE IS AN AVERAGE, NOT A SAMPLE. The pulse sequence responds to
%   a(t) through a triangular sensitivity of half-width T about the mirror pulse,
%   so a varying acceleration enters weighted, not sampled. This class applies
%   that weighting on the given sample grid: the tap of each sample is the area
%   of the triangle inside that sample's cell of width 1/fs, normalised to unit
%   sum. A constant acceleration therefore reproduces k_eff a T^2 exactly --
%   which is the identity the reference test asserts -- and the gain at a
%   frequency f is the continuous sinc^2(f T) to within the grid: measured
%   2026-12-04 at T = 0.5 s and 1 s on a 10 Hz grid, 4.1e-5 relative at 0.05 Hz
%   and 1.0e-3 at 0.25 Hz. A triangle that fits inside one cell
%   (T <= 1/(2 fs)) is the sample itself.
%
%   TWO: DEAD TIME. The instrument is blind between cycles. A measurement exists
%   only once per cycle time, and `y.mask` is true only on those epochs and only
%   where the interrogation window fits inside the arc. Nothing is interpolated
%   across the gaps; a caller who wants a continuous series must say how, and
%   that is a decision about their problem, not about this instrument.
%
%   THREE: THE 2 PI AMBIGUITY IS REAL AND IS NOT SWEPT UP. The fringe readout
%   gives the phase modulo 2 pi and nothing more. `y.value` carries the FULL
%   modelled phase, because a model knows the fringe it is on; `y.info.wrapped`
%   carries what an instrument would actually return, and `y.info.fringe` the
%   integer that separates them. A caller comparing against real data compares
%   the wrapped one, or resolves the ambiguity by other means first -- with a
%   classical accelerometer beside it, which is the usual answer and the reason
%   hybrid instruments exist.
%
% CONSTRUCTOR ARGUMENTS
%   Name    Size  Type    Units  Description
%   ----    ----  ----    -----  -----------
%   kEff    1x1   double  rad/m  Effective wave vector, > 0. Two-photon Raman on the rubidium
%                                D2 line is 4 pi / 780.24 nm = 1.610e7 rad/m
%   T       1x1   double  s      Interrogation time (half the pulse separation), > 0
%   cycle   1x1   double  s      Cycle time, >= 2 T. The dead time is cycle - 2 T
%   beam    3x1   double  -      Raman beam direction in the body frame; normalised on entry
%
% NAME-VALUE ARGUMENTS
%   Name         Size  Type     Units      Description
%   ----         ----  ----     -----      -----------
%   Coriolis     1x1   logical  -          Include the Coriolis phase; default false. When true,
%                                          dyn must carry .omega and .atomVelocity.
%                                          Deprecated alias 'Rotation' (warns; removed in 2.0.0)
%   SampleRate   1x1   double   Hz         Sample rate of dyn, > 0; default 1. Sets the grid the
%                                          triangular weighting and the cycle are counted on
%   PhaseBias    1x1   double   rad        Additive phase offset; default 0
%   GainError    1x1   double   -          Relative error of k_eff T^2; default 0
%   PhaseAsd     1x1   double   rad/rtHz   White phase noise floor; default 1e-3
%   Name         1x1   string   -          Instrument label; default "atomInterferometer"
%
% PROPERTIES (read-only)
%   Name         Size  Units     Description
%   ----         ----  -----     -----------
%   kEff         1x1   rad/m     effective wave vector
%   T_s          1x1   s         interrogation time
%   cycle_s      1x1   s         cycle time
%   beam         3x1   -         unit Raman beam direction, body frame
%   useRotation  1x1   -         logical: the Coriolis phase is included ('Coriolis')
%   phaseBias    1x1   rad       additive phase offset
%   gainError    1x1   -         relative error of k_eff T^2
%   phaseAsd     1x1   rad/rtHz  white phase noise floor
%   name, axes ("beam"), sampleRate [Hz]   see sensor.Sensor
%
% METHODS
%   y          = observe(obj, dyn)     dyn: .a 3xK body [m/s^2]; with 'Coriolis', .omega 3xK
%                                      [rad/s] and .atomVelocity 3xK [m/s], the atom cloud
%                                      relative to the instrument, body frame.
%                                      dyn.velocity (a retired field name) is refused.
%                                      y: .value 1xK full phase [rad], .mask 1xK,
%                                      .frame "beam", .epoch (dyn.epoch if given, else []),
%                                      .info (.wrapped .fringe .weighted .coriolis
%                                      .cycleEpochs .deadTime_s .provenance)
%   [J, names] = partials(obj, dyn)    d(phase)/d([phaseBias; gainError]), Kx2
%   asd        = noiseModel(obj, f_Hz) 1xN phase ASD [rad/sqrt(Hz)], 'PhaseAsd' up to the
%                                      Nyquist frequency of the cycle rate, 1/(2 cycle), and
%                                      Inf above it (nothing is measured there); divide by
%                                      k_eff T^2 for the equivalent acceleration ASD
%   n          = numParameters(obj)    2
%
% ERRORS
%   NonGravForces:AtomInterferometer:inputShape   beam or dyn.a has the wrong size, dyn.omega or
%                                                 dyn.atomVelocity is not 3xK like dyn.a, or
%                                                 noiseModel's f_Hz is not positive and finite
%   NonGravForces:AtomInterferometer:inputRange   kEff <= 0, T <= 0, cycle < 2T, SampleRate <= 0,
%                                                 PhaseAsd < 0, or the beam has zero length
%   NonGravForces:AtomInterferometer:inputDyn     dyn lacks a, or lacks omega/atomVelocity when
%                                                 'Coriolis' is on, or it carries the retired field
%                                                 velocity
%   NonGravForces:AtomInterferometer:numericNaN   an input contains NaN or Inf
%   WARNINGS: NonGravForces:AtomInterferometer:deprecatedName  the deprecated alias 'Rotation' was used
%
% REFERENCES
%   Kasevich M., Chu S. (1991) Phys. Rev. Lett. 67:181 (the pulse sequence);
%   Cheinet P. et al. (2008) IEEE Trans. Instrum. Meas. 57:1141 (the sensitivity
%   function); Lan S.-Y. et al. (2012) Phys. Rev. Lett. 108:090402 (the Coriolis
%   phase and its compensation); Leveque T. et al. (2022) CEAS Space J. 14:597
%   (CARIOQA: a space-borne quantum accelerometer, its cycle time and dead time);
%   Zahzam N. et al. (2022) Remote Sens. 14:3273 (hybridisation with a classical
%   accelerometer, i.e. how the 2 pi ambiguity is resolved in practice).
%   HANDOVER.md Part G LP-7 (WP-29).
%
% EXAMPLE
%   t = (0:2999) / 10;                                          % 300 s at 10 Hz
%   aBody = [1e-7 * sin(2 * pi * t / 5400); 3e-8 * ones(1, 3000); zeros(1, 3000)];
%   s = NonGravForces.sensor.AtomInterferometer(1.610e7, 0.5, 2, [1; 0; 0], 'SampleRate', 10);
%   y = s.observe(struct('a', aBody));
%   phaseAtCycles = y.value(y.mask);        % one reading per cycle, nothing between
%   aEquivalent   = y.value / (1.610e7 * 0.5^2);
%
% See also NonGravForces.sensor.Sensor, NonGravForces.sensor.Electrostatic, NonGravForces.app.calibrate.
%
% KEYWORDS cold atom interferometer quantum accelerometer phase dead time Coriolis fringe
% Created 2026-09-09 by Claude Opus 5 (Anthropic); atomVelocity 2026-09-15 by Claude Opus 5 (Anthropic).
    properties (SetAccess = private)
        kEff (1,1) double = 1.610e7
        T_s (1,1) double = 0.5
        cycle_s (1,1) double = 2
        beam (3,1) double = [1; 0; 0]
        useRotation (1,1) logical = false
        phaseBias (1,1) double = 0
        gainError (1,1) double = 0
        phaseAsd (1,1) double = 1e-3
    end
    methods
        function obj = AtomInterferometer(kEff, T, cycle, beam, options)
            arguments
                kEff (1,1) double = 1.610e7
                T (1,1) double = 0.5
                cycle (1,1) double = 2
                beam double = [1; 0; 0]
                options.Coriolis logical {mustBeScalarOrEmpty} = logical([])
                options.Rotation logical {mustBeScalarOrEmpty} = logical([])
                options.SampleRate (1,1) double = 1
                options.PhaseBias (1,1) double = 0
                options.GainError (1,1) double = 0
                options.PhaseAsd (1,1) double = 1e-3
                options.Name (1,1) string = "atomInterferometer"
            end
            unit = "AtomInterferometer";
            n = beam(:);
            if ~isequal(size(n), [3 1])
                NonGravForces.fail(unit, "inputShape", "beam must be 3x1, the Raman beam direction in the body frame -> got %s", mat2str(size(beam)));
            end
            if any(~isfinite([kEff; T; cycle; n; options.SampleRate; options.PhaseBias; options.GainError; options.PhaseAsd]))
                NonGravForces.fail(unit, "numericNaN", "a constructor argument contains NaN/Inf -> screen the instrument parameters before building it");
            end
            if ~(kEff > 0) || ~(T > 0) || ~(options.SampleRate > 0) || options.PhaseAsd < 0
                NonGravForces.fail(unit, "inputRange", "kEff, T and 'SampleRate' must be positive and 'PhaseAsd' non-negative -> got %g, %g, %g, %g", kEff, T, options.SampleRate, options.PhaseAsd);
            end
            if norm(n) == 0
                NonGravForces.fail(unit, "inputRange", "the beam has zero length -> it has no direction to project the acceleration on");
            end
            if cycle < 2 * T
                NonGravForces.fail(unit, "inputRange", "the cycle time %g s is shorter than the interrogation 2T = %g s -> a sequence cannot finish before it ends; the dead time is cycle - 2T and cannot be negative", cycle, 2 * T);
            end
            obj.kEff = kEff;
            obj.T_s = T;
            obj.cycle_s = cycle;
            obj.beam = n / norm(n);
            obj.useRotation = localCoriolis(options);
            obj.phaseBias = options.PhaseBias;
            obj.gainError = options.GainError;
            obj.phaseAsd = options.PhaseAsd;
            obj.name = options.Name;
            obj.axes = "beam";
            obj.sampleRate = options.SampleRate;
        end

        function y = observe(obj, dyn)
            %OBSERVE The interferometer phase for the given true dynamics.
            [a, w, vel, K] = obj.checkDyn(dyn);
            [aw, cor, valid] = obj.weightedAccel(a, w, vel, K);
            gain = (1 + obj.gainError) * obj.kEff * obj.T_s^2;
            phase = obj.phaseBias + gain * (aw + cor);
            mask = valid & obj.cycleMask(K);
            wrapped = mod(phase + pi, 2 * pi) - pi;          % what an instrument returns: [-pi, pi)
            fringe = round((phase - wrapped) / (2 * pi));    % and the integer that was lost
            y = struct('value', phase, 'mask', mask, 'frame', "beam", 'epoch', [], 'info', struct());
            if isfield(dyn, 'epoch'), y.epoch = dyn.epoch; end
            y.info = struct('wrapped', wrapped, 'fringe', fringe, 'weighted', aw, 'coriolis', cor, ...
                'cycleEpochs', find(obj.cycleMask(K)), 'deadTime_s', obj.cycle_s - 2 * obj.T_s, ...
                'provenance', NonGravForces.provenance("sensor.AtomInterferometer"));
        end

        function [J, names] = partials(obj, dyn)
            %PARTIALS d(phase)/d([phaseBias; gainError]), Kx2. Both enter linearly.
            [a, w, vel, K] = obj.checkDyn(dyn);
            [aw, cor] = obj.weightedAccel(a, w, vel, K);
            J = [ones(K, 1), (obj.kEff * obj.T_s^2 * (aw + cor))'];
            names = ["phaseBias", "gainError"];
        end

        function asd = noiseModel(obj, f_Hz)
            %NOISEMODEL Phase ASD, 1xN. White to the cycle rate; above it there is no measurement.
            f = f_Hz(:)';
            if isempty(f) || any(f <= 0) || any(~isfinite(f))
                NonGravForces.fail("AtomInterferometer", "inputShape", "f_Hz must be positive and finite -> the ASD is not defined at or below zero frequency");
            end
            asd = obj.phaseAsd * ones(1, numel(f));
            asd(f > 1 / (2 * obj.cycle_s)) = Inf;   % beyond the Nyquist of the cycle rate nothing is measured
        end

        function n = numParameters(~)
            %NUMPARAMETERS The number of calibration parameters, 2: phaseBias and gainError.
            n = 2;
        end
    end

    methods (Access = private)
        function [aw, cor, valid] = weightedAccel(obj, a, w, vel, K)
            %WEIGHTEDACCEL The weighted acceleration along the beam and, with 'Coriolis', the weighted Coriolis term.
            % -2 <n, omega x v_at>: a rotating instrument reads the atoms' transverse velocity as an
            % acceleration. It goes through the SAME weighting, because it is part of the
            % acceleration the sequence integrates, not a correction applied afterwards.
            [aw, valid] = obj.weight(obj.beam' * a);
            cor = zeros(1, K);
            if obj.useRotation
                cor = obj.weight(-2 * (obj.beam' * cross(w, vel)));
            end
        end

        function [a, w, vel, K] = checkDyn(obj, dyn)
            %CHECKDYN The acceleration and, with 'Coriolis', the body rate and the atom velocity; their shapes.
            unit = "AtomInterferometer";
            if ~isstruct(dyn) || ~isscalar(dyn) || ~isfield(dyn, 'a')
                NonGravForces.fail(unit, "inputDyn", "dyn must be a 1x1 struct with field a (3xK) -> and with omega and atomVelocity when 'Coriolis' is on");
            end
            a = dyn.a;
            if ~ismatrix(a) || size(a, 1) ~= 3
                NonGravForces.fail(unit, "inputShape", "dyn.a must be 3xK -> got %s", mat2str(size(a)));
            end
            K = size(a, 2);
            w = zeros(3, K); vel = zeros(3, K);
            if isfield(dyn, 'velocity')
                % Refused, not ignored: a caller still passing the orbital velocity under the old name
                % would otherwise get a phase without the Coriolis term and no sign of why.
                NonGravForces.fail(unit, "inputDyn", "dyn.velocity was retired on 2026-09-15 -> pass dyn.atomVelocity, the atom cloud's velocity RELATIVE TO THE INSTRUMENT in m/s (typically 1e-3 to 1e-2), not the orbital velocity, which atoms and instrument share");
            end
            if obj.useRotation
                if ~all(isfield(dyn, {'omega', 'atomVelocity'}))
                    NonGravForces.fail(unit, "inputDyn", "'Coriolis' is on, so dyn needs omega and atomVelocity (3xK each) -> the Coriolis phase is -2 k_eff T^2 <n, omega x v_at> and neither term is optional");
                end
                w = dyn.omega; vel = dyn.atomVelocity;
                if ~isequal(size(w), [3 K]) || ~isequal(size(vel), [3 K])
                    NonGravForces.fail(unit, "inputShape", "dyn.omega and dyn.atomVelocity must be 3x%d to match dyn.a -> got %s and %s", K, mat2str(size(w)), mat2str(size(vel)));
                end
            end
            if any(~isfinite([a(:); w(:); vel(:)]))
                NonGravForces.fail(unit, "numericNaN", "dyn contains NaN/Inf -> screen the dynamics before observing them");
            end
        end

        function [out, valid] = weight(obj, x)
            %WEIGHT The triangular sensitivity of the pulse sequence, normalised to unit sum.
            % Half-width T, integrated over each sample's cell [(k - 1/2), (k + 1/2)]/fs: the tap of
            % sample k is the area of the triangle inside its cell. The cell integral is 1.0e-3 off
            % sinc^2(f T) at 0.25 Hz (T = 0.5 s, 10 Hz), half of what the sampled 1 - |k|/h leaves
            % (2.1e-3), and it needs no integer T fs. The normalisation is what makes a constant
            % acceleration give back exactly k_eff a T^2.
            K = numel(x);
            halfWidth = obj.T_s * obj.sampleRate;  % the triangle's half-width in SAMPLES, not necessarily an integer
            h = ceil(halfWidth + 0.5) - 1;         % the last cell the triangle reaches into
            valid = true(1, K);
            if h < 1
                out = x;                       % the triangle lies inside one sample's cell: it IS a sample
                return
            end
            k = -h:h;
            lo = max(min(k - 0.5, halfWidth), -halfWidth); hi = max(min(k + 0.5, halfWidth), -halfWidth);   % each cell clipped to the triangle
            ker = triArea(hi, halfWidth) - triArea(lo, halfWidth);
            ker = ker / sum(ker);
            out = conv(x, ker, 'same');
            if K <= 2 * h
                valid(:) = false;              % no sample has a full window
            else
                valid([1:h, K - h + 1:K]) = false;
            end
        end

        function m = cycleMask(obj, K)
            %CYCLEMASK True once per cycle: the instrument is blind between sequences.
            step = max(1, round(obj.cycle_s * obj.sampleRate));
            m = false(1, K);
            m(1:step:K) = true;
        end
    end
end

function F = triArea(t, halfWidth)
%TRIAREA Antiderivative of the unit triangle max(0, 1 - |t|/halfWidth) on [-halfWidth, halfWidth], zero at t = 0.
F = t - sign(t) .* t.^2 / (2 * halfWidth);
end

function tf = localCoriolis(options)
%LOCALCORIOLIS 'Coriolis', or its deprecated alias 'Rotation' (warned); false when neither is given.
tf = options.Coriolis;
if ~isempty(options.Rotation)
    warning("NonGravForces:AtomInterferometer:deprecatedName", "'Rotation' is deprecated since 1.1.0 and will be removed in 2.0.0 -> use 'Coriolis'");
    if isempty(tf)
        tf = options.Rotation;
    end
end
if isempty(tf)
    tf = false;
end
end
