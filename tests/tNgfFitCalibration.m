classdef tNgfFitCalibration < NgfTestCase
%TNGFFITCALIBRATION Tests of the calibration estimator (N-02b): app.fitCalibration.
%
%   The truth is app.syntheticPair: every planted number is known, and the
%   observation went through the real CRN chain. On a noise-free pair the
%   observation equation holds EXACTLY in real arithmetic (the bias is linear
%   and the kernel symmetric), so the estimate must return the truth to
%   rounding. That bound is computed, not written: each row of the system
%   carries the rounding of one Nf-term dot product, eRow = 4 Nf eps sum|F|
%   max|raw|, and a parameter moves by at most sqrt(Q_kk) * sqrt(n) * eRow
%   under it (Cauchy-Schwarz on (X'X)^-1 X' e), plus the solve's own
%   cond * eps. The noisy tests assert against the estimator's own bootstrap
%   sigma, not against a guessed absolute.
%
% Created 2026-10-15 by Claude (Anthropic) for Matthias Weigelt.
    properties (Constant)
        Quiet = 1e-30 * ones(3, 1)   % a noise ASD far below the rounding bound
        TruthS = [0.96 2e-3 0; 0 0.98 0; -1e-3 0 0.95]
        RegC = [3e-9 2e-8; -1e-9 0; 5e-10 -4e-8]
    end
    methods
        function bound = rowBound(~, truth, ref)
            %ROWBOUND 4 Nf eps sum|F| max|raw|: the rounding of one filtered row.
            maxRaw = max(abs(ref.obs), [], 'all') * norm(truth.scale, inf) + max(abs(truth.bias), [], 'all') ...
                + max([abs(truth.spikes.amplitude); 0]);
            bound = 4 * truth.kernel.Nf * eps * sum(abs(truth.kernel.F)) * maxRaw;
        end
        function verifyRecovered(tc, cal, info, truth, ref, obs, i, xTrue, label)
            %VERIFYRECOVERED Every parameter of axis i within its computed rounding bound.
            [x, names] = tc.estimateOf(cal, info, i);
            Q = info.Qxx{i}; n = nnz(info.rows(:, i));
            yRms = sqrt(mean(obs.obs(info.rows(:, i), i).^2));
            q = sqrt(diag(Q));
            bound = 2 * q * sqrt(n) * tc.rowBound(truth, ref) + 100 * eps * cal.gates.cond(i) * q * sqrt(n) * yRms;
            err = abs(x - xTrue(:));
            [worst, k] = max(err ./ bound);
            tc.verifyBoundAndRecord(label + " axis " + i + " (worst " + names(k) + ")", worst, 1, "-", ...
                "error / (2 sqrt(Q n) eRow + 100 eps cond sqrt(Q n) rms y)");
        end
        function [obs, ref, b0] = multiPair(tc, N, noise, varargin)
            %MULTIPAIR N consecutive days of syntheticPair: one scale, a different constant bias per day.
            obs = timeSeriesPreparation.Arc.empty; ref = obs; b0 = zeros(3, N);
            asd = [1e-10; 1e-9; 1e-10]; if ~noise, asd = tc.Quiet; end
            for k = 1:N
                st = int64(7305 * 86400 - 43200 + 18 + (k - 1) * 86400) * int64(1e9);
                b0(:, k) = [2e-7; -1e-7; 5e-8] + 1e-8 * k * [1; -2; 3];
                [obs(k), ref(k)] = NonGravForces.app.syntheticPair('Days', 0.1, 'Start', st, 'Seed', k, 'Bias', b0(:, k), ...
                    'BiasDrift', zeros(3, 1), 'NoiseAsd', asd, varargin{:});
            end
        end
        function z = tempFcn(~, ts, offset, amp)
            %TEMPFCN A temperature (C) with an orbital swing of amplitude amp about 22 + offset, and a current.
            z = [22 + offset + amp * sin(2 * pi * ts / 5640 + 0.3), 0.04 * cos(2 * pi * ts / 2820)];
        end
        function [obs, ref, truth, S1] = tempPair(tc, varargin)
            %TEMPPAIR A noise-free pair with a planted temperature-dependent scale on x and z.
            S1 = [2e-3 0 0; 0 0 0; 0 0 -1e-3];
            [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.1, 'NoiseAsd', tc.Quiet, 'Spikes', 0, 'Gap_s', 0, ...
                'RegressorFcn', @(ts) tc.tempFcn(ts, 0, 0.5), 'RegressorCoupling', zeros(3, 2), 'ScaleTemperature', S1, varargin{:});
        end
        function z = regFcn(~, ts)
            %REGFCN A temperature-like and a current-like series (n x 2).
            z = [22 + 0.3 * sin(2 * pi * ts / 5640 + 0.7), 0.04 * cos(2 * pi * ts / 2820)];
        end
        function [x, names] = estimateOf(~, cal, info, i)
            %ESTIMATEOF The fitted parameters of axis i in the order of info.names{i}.
            names = info.names{i};
            x = zeros(numel(names), 1);
            ax = ["x" "y" "z"];
            for k = 1:numel(names)
                nm = names(k);
                if startsWith(nm, "b_"), x(k) = cal.bias.coef(i, str2double(extractAfter(nm, "b_")));
                elseif startsWith(nm, "r_"), x(k) = cal.regressors.coef(i, cal.regressors.names == extractAfter(nm, "r_"));
                elseif startsWith(nm, "S_") && strlength(nm) > 4
                    % a scale-curve coefficient S_ij_q (N-03a): row (j-1)*3+i of scaleCurve.coef
                    j = find(ax == extractBetween(nm, 4, 4));
                    x(k) = cal.scaleCurve.coef((j - 1) * 3 + i, str2double(extractAfter(nm, 5)));
                elseif startsWith(nm, "S_"), x(k) = cal.scale(i, find(ax == extractAfter(nm, 3)));
                else, x(k) = cal.quadratic(i);
                end
            end
        end
    end

    % ===================================================================== contract
    methods (Static)
        function verifyDriftSize(tc, seeds)
            % fitCalibrationDriftSizePrecision's check over the given seeds: the size of the drift Wald
            % test under the null against the 0.999 quantile of Bin(2n, 0.05) / 2n, computed for n.
            n = numel(seeds); p = zeros(n, 2);
            w = warning('off', 'NonGravForces:Calibration:formalDrift');
            restore = onCleanup(@() warning(w));
            for r = 1:n
                [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.25, 'Seed', seeds(r));
                cal = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 100, 'Seed', 0, 'ScaleBasis', "linear");
                d = cal.drift(0.05);
                p(r, :) = d.pValue([1 9]);
            end
            m = 2 * n; k = 0:m;
            cdf = cumsum(arrayfun(@(j) nchoosek(m, j), k) .* 0.05.^k .* 0.95.^(m - k));
            kMax = k(find(cdf >= 0.999, 1));
            tc.verifyBoundAndRecord(sprintf("fitCalibration drift Wald test size under the null (alpha 0.05), %d tests", m), ...
                mean(p(:) < 0.05), kMax / m, "-", sprintf("0.999 quantile of Bin(%d, 0.05) / %d; the block bootstrap rejected 0.31 / 0.22", m, m));
        end
        function verifyTimeVarying(tc, seeds)
            % fitCalibrationTimeVaryingPrecision's checks over the given seeds (the first carries the
            % single-seed checks): the band criterion's bound is computed from the seeds' own spread.
            D = zeros(3); D(1, 1) = 0.01;
            outside = zeros(size(seeds));
            for q = 1:numel(seeds)
                [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.5, 'Seed', seeds(q), 'ScaleDrift', D);
                [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'ScaleBasis', "linear", 'NBoot', 100, 'Seed', 1);
                if q == 1
                    g = cal.scaleCurve.coef(1, 2); sg = sqrt(cal.scaleCurve.cov{1}(2, 2));
                    tc.verifyBoundAndRecord("fitCalibration scale drift error in bootstrap sigma", abs(g - D(1, 1)) / sg, 4, "sigma", ...
                        "seed 4, 100 replicates; the slope of a linear S_xx(t)");
                    tc.verifyEqual(cal.isDriftSignificant(), logical(diag([1 0 0])), ...
                        'the planted 1 %/day drift on S_xx is detected and the undrifted S_zz is not');
                end
                t = obs.t(info.rows(:, 1));
                days = double(t - obs.t(1)) / 86400e9;
                S = squeeze(cal.scaleAt(t)); s = squeeze(cal.scaleSigmaAt(t));
                outside(q) = mean(abs(squeeze(S(1, 1, :)) - (truth.scale(1, 1) + D(1, 1) * days)) > 2 * squeeze(s(1, 1, :)));
            end
            % Under a calibrated band the EXPECTED fraction outside is P(|N(0,1)| > 2) = 0.0455 whatever the
            % correlation between epochs (linearity of expectation); a seed's fraction is 0 or large, so the
            % mean over seeds is tested against 0.0455 plus 3 of its own standard errors (computed). The
            % single-seed literal 0.1 it replaces is not a statistic of the band (see above).
            bound = erfc(2 / sqrt(2)) + 3 * std(outside) / sqrt(numel(seeds));   % P(|N| > 2), no Statistics Toolbox
            tc.verifyBoundAndRecord(sprintf("fitCalibration S(t) outside its 2-sigma band, fraction of epochs, mean over %d seeds", numel(seeds)), mean(outside), bound, "-", ...
                "expected 0.0455 for a calibrated band, + 3 standard errors of the mean over the seeds; per seed " + mat2str(outside, 2));
        end
    end
    methods (Test, TestTags = {'contract'})
        function fitCalibrationOptionsContract(tc)
            % (4.0.0) The choices are options of the target "fitCalibration": pairs, a struct, or a struct with
            % pairs over it give the same fit; a wrong option is refused before anything is computed, every
            % problem in one error; data ('Regressors', 'NoiseLaw') stay name-value arguments.
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.05, 'Seed', 2);
            a = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0, 'BiasBasis', "constant");
            b = NonGravForces.app.fitCalibration(obs, ref, struct('NBoot', 0, 'BiasBasis', "constant"));
            o = NonGravForces.optionSet("fitCalibration", "NBoot", 0);
            c = NonGravForces.app.fitCalibration(obs, ref, o, 'BiasBasis', "constant");
            tc.verifyEqual(b.scale, a.scale); tc.verifyEqual(c.scale, a.scale);
            tc.verifyEqual(b.bias.coef, a.bias.coef); tc.verifyEqual(c.bias.coef, a.bias.coef);
            tc.verifyEqual(o.BiasBasis, "linear"); tc.verifyEqual(o.NBoot, 0); tc.verifyEqual(o.Jumps, zeros(1, 0, 'int64'));
            f = @(varargin) NonGravForces.app.fitCalibration(obs, ref, varargin{:});
            tc.verifyErrorId(@() f('NBoot', 0, 'BiasBasis', "cubic"), 'NonGravForces:options:notAllowed');
            tc.verifyErrorId(@() f('NBoot', 0, 'BiasBasiss', "linear"), 'NonGravForces:options:unknownName');
            tc.verifyErrorId(@() f('NBoot', -1), 'NonGravForces:options:badRange');
            tc.verifyErrorId(@() f('NBoot', 0, 'Scale', "upper"), 'NonGravForces:fitCalibration:inputScale');
            tc.verifyErrorId(@() f('NBoot', 0, 'Kernel', "fir"), 'NonGravForces:fitCalibration:inputKernel');
            tc.verifyErrorId(@() f('NBoot', 0, 'Span', int64([5 1])), 'NonGravForces:fitCalibration:inputSpan');
            tc.verifyErrorId(@() f('NBoot', 0, 'Noise', "law"), 'NonGravForces:fitCalibration:inputNoise');
            try
                f('NBoot', -1, 'Robust', "tukey", 'VifMaxx', 3);
                tc.verifyFail('three wrong options were accepted');
            catch err
                tc.verifyEqual(numel(err.cause), 3);
            end
        end
        function fitCalibrationContract(tc)
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.05, 'Seed', 2);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0);
            tc.verifyClass(cal, 'NonGravForces.app.Calibration');
            tc.verifyEqual(cal.convention, "observation");
            tc.verifyEqual(cal.bias.basis, "linear");
            tc.verifySize(cal.bias.coef, [3 2]);
            tc.verifyEqual(cal.scale(2, 2), 1, 'the cross-track scale is held at its a priori by default');
            tc.verifyEqual(cal.scale(~eye(3)), zeros(6, 1), 'a diagonal fit leaves the off-diagonals at their a priori');
            tc.verifyTrue(all(isnan(cal.quadratic)));
            tc.verifyEqual(info.names{1}, ["b_1" "b_2" "S_xx"]);
            tc.verifyEqual(info.names{2}, ["b_1" "b_2"]);
            tc.verifyClass(info.results{1}, 'lsqvce.Results');
            tc.verifyEqual(info.residual.t, obs.t);
            tc.verifySize(info.rows, [numel(obs.t) 3]);
            tc.verifyEqual(sort(string(fieldnames(cal.uncertainty)))', sort(["sigmaScaleFormal" "sigmaScaleBootstrap" ...
                "inflation" "sigmaQuadratic" "sigmaQuadraticFormal" "sigmaQuadraticBootstrap" "residualRms" "eiv" "noise" "nBoot" ...
                "blockLength" "stopReason" "bootstrap"]));
            tc.verifyEqual(sort(string(fieldnames(cal.gates)))', sort(["vif" "cond" "maxAbsCorr" "weightFraction" "vifMax" "verdict"]));
            tc.verifyTrue(all(cal.uncertainty.eiv.lambda > 0 & cal.uncertainty.eiv.lambda <= 1));
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(5, ref), "NonGravForces:fitCalibration:inputArc");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'Scale', "half"), "NonGravForces:fitCalibration:inputScale");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'Scale', eye(2)), "NonGravForces:fitCalibration:inputScale");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'ScaleApriori', nan(3)), "NonGravForces:fitCalibration:inputScale");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'Kernel', 5), "NonGravForces:fitCalibration:inputKernel");
            shifted = ref.derive(ref.t + int64(5e7), ref.obs, "test.shift");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, shifted, 'Kernel', [], 'NBoot', 0), "NonGravForces:fitCalibration:inputGrid");
            tc.verifyWarning(@() NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "hat", 'BiasKnotSpacing_s', 100, 'NBoot', 0), ...
                "NonGravForces:fitCalibration:knotsBelowFilterSpan");
            % N-03b: the prediction at every row, and the span the bases cover
            tc.verifyEqual(info.prediction.t, obs.t);
            tc.verifySize(info.prediction.obs, [numel(obs.t) 3]);
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'Span', [1 2], 'NBoot', 0), "NonGravForces:fitCalibration:inputSpan");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'Span', obs.t([end 1]), 'NBoot', 0), "NonGravForces:fitCalibration:inputSpan");
        end
    end
    methods (Test, TestTags = {'contract'})

        function fitCalibrationTimeVaryingContract(tc)
            % N-03a: 'ScaleBasis' makes every estimated entry a curve the Calibration carries.
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.05, 'Seed', 2);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'ScaleBasis', "linear", 'NBoot', 0);
            tc.verifyTrue(cal.isTimeVarying());
            tc.verifyEqual(cal.scaleCurve.basis, "linear");
            tc.verifySize(cal.scaleCurve.coef, [9 2]);
            tc.verifyEqual(info.names{1}, ["b_1" "b_2" "S_xx_1" "S_xx_2"]);
            tc.verifyEqual(find(~cellfun(@isempty, cal.scaleCurve.cov)), [1 9], 'only the estimated S_xx and S_zz carry a curve covariance');
            tc.verifyEqual(cal.scaleCurve.coef(5, :), [1 0], 'a fixed entry is its constant a priori on the linear basis');
            tc.verifyEqual(cal.scale, cal.scaleAt(cal.scaleCurve.tRef), 'AbsTol', 1e-15, 'scale is the curve at tRef');
            tc.verifyTrue(cal.scaleCurve.tRef > obs.t(1) && cal.scaleCurve.tRef < obs.t(end));
            tc.verifySize(cal.scaleSigmaAt(obs.t(1:5)), [3 3 5]);
            % the formal white covariance is refused as a basis for the drift test -- by a warning
            tc.verifyWarning(@() cal.drift(), "NonGravForces:Calibration:formalDrift");
            % a knotted scale finer than a knotted bias is refused; equal spacing is accepted
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "hat", 'BiasKnotSpacing_s', 3600, ...
                'ScaleBasis', "hat", 'ScaleKnotSpacing_s', 1800, 'NBoot', 0), "NonGravForces:fitCalibration:inputScaleBasis");
            ok = NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "hat", 'BiasKnotSpacing_s', 3600, ...
                'ScaleBasis', "hat", 'ScaleKnotSpacing_s', 3600, 'NBoot', 0);
            tc.verifyTrue(ok.isTimeVarying());
        end
    end

    % ===================================================================== reference
    methods (Test, TestTags = {'reference'})
        function fitCalibrationReference(tc)
            % Noise-free, a full S with off-diagonals and a drifting bias: the truth to rounding.
            [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.1, 'Scale', tc.TruthS, ...
                'NoiseAsd', tc.Quiet, 'Spikes', 0, 'Gap_s', 0);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'Scale', "full", 'FixCrossTrack', false, ...
                'VifMax', Inf, 'NBoot', 0);
            for i = 1:3
                tc.verifyRecovered(cal, info, truth, ref, obs, i, [truth.bias0(i), truth.biasDrift_per_day(i), truth.scale(i, :)], ...
                    "fitCalibration full S");
            end
            % ... and with a planted K2 term, estimated per axis.
            k2 = [1e3; 0; 2e3];
            [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.1, 'Quadratic', k2, ...
                'NoiseAsd', tc.Quiet, 'Spikes', 0, 'Gap_s', 0);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'FixCrossTrack', false, 'Quadratic', true, 'NBoot', 0);
            for i = [1 3]
                % the K2 column is demeaned over the fitted rows, and the mean went into the bias:
                % compare the scale and K2, which the demeaning leaves alone
                [x, names] = tc.estimateOf(cal, info, i);
                sel = ~startsWith(names, "b_");
                xTrue = [truth.scale(i, i); k2(i)];
                q = sqrt(diag(info.Qxx{i})); n = nnz(info.rows(:, i));
                yRms = sqrt(mean(obs.obs(info.rows(:, i), i).^2));
                bound = 2 * q(sel) * sqrt(n) * tc.rowBound(truth, ref) + 100 * eps * cal.gates.cond(i) * q(sel) * sqrt(n) * yRms;
                tc.verifyBoundAndRecord("fitCalibration K2 axis " + i, max(abs(x(sel) - xTrue) ./ bound), 1, "-", "error / computed bound");
            end
        end
    end

    methods (Test, TestTags = {'reference'})
        function fitCalibrationTimeVaryingReference(tc)
            % Noise-free with a planted linear scale drift: S(t) a is exactly in the span of the
            % columns H([1, t] .* a), so the curve returns to the same computed rounding bound.
            D = diag([0.01 0 -0.02]);
            [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.1, 'ScaleDrift', D, ...
                'NoiseAsd', tc.Quiet, 'Spikes', 0, 'Gap_s', 0);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'ScaleBasis', "linear", 'NBoot', 0);
            for i = [1 3]
                tc.verifyRecovered(cal, info, truth, ref, obs, i, ...
                    [truth.bias0(i), truth.biasDrift_per_day(i), truth.scale(i, i), D(i, i)], "fitCalibration S(t) linear");
            end
        end
    end

    % ===================================================================== precision
    methods (Test, TestTags = {'precision'})
        function fitCalibrationPrecision(tc)
            % Coloured noise, spikes and a gap: every diagonal scale within 5 bootstrap sigma of the
            % truth, and the bootstrap sigma no smaller than half the formal one (the filtered
            % residual is correlated, so it should inflate, never collapse).
            [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.25, 'Seed', 4);
            cal = NonGravForces.app.fitCalibration(obs, ref, 'FixCrossTrack', false, 'NBoot', 100, 'Seed', 1);
            sB = diag(cal.uncertainty.sigmaScaleBootstrap);
            z = abs(diag(cal.scale) - diag(truth.scale)) ./ sB;
            tc.verifyBoundAndRecord("fitCalibration scale error in bootstrap sigma", max(z), 5, "sigma", "seeded noise, 100 replicates");
            tc.verifyGreaterThan(min(diag(cal.uncertainty.inflation)), 0.5);
            % the estimated diagonal entries carry a variance; the held off-diagonals NaN (review N-010:
            % this line read all nine variances, which held entries satisfied only by being 0)
            tc.verifyTrue(all(isfinite(diag(cal.covScale([1 5 9], [1 5 9])))));
        end
    end
    methods (Test, TestTags = {'precision'})
        function fitCalibrationDriftSizeFewSeedsPrecision(tc)
            % The fast stand-in of fitCalibrationDriftSizePrecision (2026-12-10, CI_GUIDE D-27): the same
            % check on the first 16 of its 48 seeds, the bound the 0.999 quantile of Bin(32, 0.05) / 32
            % computed for that count (the moving-block bootstrap's 0.31 / 0.22 stays above it).
            tNgfFitCalibration.verifyDriftSize(tc, 501:516);
        end

        function fitCalibrationBootstrapCalibrationFewSeedsPrecision(tc)
            % The fast stand-in of fitCalibrationBootstrapCalibrationPrecision (2026-12-10, CI_GUIDE D-27):
            % the same statistic, scatter / mean(bootstrap sigma) of S_xx and S_zz, on the first 16 of its
            % 96 seeds at 0.25 d. The bound is DERIVED, not chosen: 4 standard deviations of log(ratio) for
            % 16 seeds, 0.226, measured by drawing 16 of the 96 seeds 4000 times (sd 0.206 / 0.198, S_xx /
            % S_zz) and correcting for drawing from a finite set (/ sqrt(1 - 16/96)); matthiaspc,
            % 2026-12-10, the full set reading 0.883 / 1.040 with kurtosis 3.3 / 3.2. Its power is stated,
            % not hidden: it catches a bootstrap sigma off by more than a factor exp(0.90) = 2.5, the full
            % set (deep) catches 1.3.
            seeds = 601:616; n = numel(seeds); e = zeros(n, 2); s = zeros(n, 2);
            for r = 1:n
                [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.25, 'Seed', seeds(r));
                cal = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 100, 'Seed', 0);
                e(r, :) = cal.scale([1 9]) - truth.scale([1 9]);
                s(r, :) = cal.uncertainty.sigmaScaleBootstrap([1 9]);
            end
            ratio = std(e) ./ mean(s);
            ax = ["S_xx" "S_zz"];
            for a = 1:2
                tc.verifyBoundAndRecord(sprintf("fitCalibration bootstrap sigma calibration, %s at 0.25 d, 16 seeds: |log(scatter / mean sigma)|", ax(a)), ...
                    abs(log(ratio(a))), 4 * 0.226, "-", sprintf("4 sd of log(ratio) for 16 seeds, measured; ratio %.3f", ratio(a)));
            end
        end

        function fitCalibrationTimeVaryingFewSeedsPrecision(tc)
            % The fast stand-in of fitCalibrationTimeVaryingPrecision (2026-12-10, CI_GUIDE D-27): the same
            % checks on the first 8 of its 24 seeds, the band criterion's bound computed from their spread.
            tNgfFitCalibration.verifyTimeVarying(tc, 4:11);
        end
    end
    methods (Test, TestTags = {'precision', 'deep'})
        function fitCalibrationTimeVaryingPrecision(tc)
            % Representative: tNgfFitCalibration/fitCalibrationTimeVaryingFewSeedsPrecision (D4)
            % Coloured noise and a 1 %/day along-track drift (v3 WP-14's case): the recovered slope
            % within 4 bootstrap sigma, the drift flagged, and the pointwise 2-sigma band covering
            % the true S_xx(t) at more than 90 % of the fitted epochs -- that last criterion on AVERAGE over
            % 24 seeds (4..27) since the spectral bootstrap (review N-002). It was asserted on seed 4 alone:
            % a calibrated 2-sigma band misses a single realisation's curve at some epochs in a good
            % fraction of seeds by construction (expected fraction of epochs outside: 0.046), and seed 4
            % is such a seed (its curve sits ~2.3 calibrated sigma off at mid-arc, 36 % of epochs
            % outside). It passed before only because the moving-block sigma of that arc was 1.4x too
            % large (intercept sigma 4.3e-4 against 3.1e-4; measured on 03aacf0). The MC behind the new
            % sigma, 96 seeds at 0.5 d with a linear S(t): scatter / mean sigma 0.97 / 1.09 (S_xx
            % intercept / slope), 0.99 / 0.99 (S_zz).
            tNgfFitCalibration.verifyTimeVarying(tc, 4:27);
        end
    end

    % ===================================================================== robustness
    methods (Test, TestTags = {'robustness'})
        function fitCalibrationRobustness(tc)
            % Spikes and a gap: the fit runs over the windows the filter left, nothing else.
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.05, 'Seed', 5);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0);
            tc.verifyTrue(all(isfinite(cal.scale), 'all'));
            tc.verifyFalse(any(info.rows(any(isnan(obs.obs), 2), :), 'all'), 'no NaN row of the observation is fitted');
            tc.verifyTrue(all(isnan(info.residual.obs(~info.rows))));
            % The VIF gate: a row with several model columns on collinear axes is refused, and the
            % same arc with a diagonal scale is fitted (the refusal is provoked, and paired).
            m = ref.obs;
            collinear = ref.derive(ref.t, [m(:, 1), m(:, 2), 0.5 * m(:, 1) + 1e-3 * m(:, 3)], "test.collinear");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, collinear, 'Scale', "full", 'NBoot', 0), ...
                "NonGravForces:fitCalibration:numericCollinear");
            c2 = NonGravForces.app.fitCalibration(obs, collinear, 'Scale', "diag", 'NBoot', 0);
            tc.verifyTrue(all(isfinite(c2.scale), 'all'), 'one model column per row is never gated');
            % A constant bias with S_yy held: axis y has ONE parameter, so lsqvce returns a scalar,
            % and a scalar indexed by an empty index is 1x0. N-03a broke this case and nothing caught
            % it until N-03b's cross-validation fitted a constant bias (regression test).
            cc = NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "constant", 'NBoot', 0);
            tc.verifyEqual(cc.scale(2, 2), 1);
            tc.verifySize(cc.bias.coef, [3 1]);
            % The other noise paths: lsqvce's estimated law, and a declared ARMA law.
            ce = NonGravForces.app.fitCalibration(obs, ref, 'Noise', "estimate", 'NBoot', 0);
            tc.verifyTrue(all(isfinite(ce.scale), 'all'));
            tc.verifyEqual(ce.uncertainty.noise, "estimate");
            % The VCE's trace probes are seeded from 'Seed' (lsqvce TraceSeed): unseeded, lsqvce drew them
            % from a shuffled stream and two identical calls differed (3e-11 in scale, 1e-5 relative in Qxx).
            [ce1, ie1] = NonGravForces.app.fitCalibration(obs, ref, 'Noise', "estimate", 'NBoot', 0);
            [ce2, ie2] = NonGravForces.app.fitCalibration(obs, ref, 'Noise', "estimate", 'NBoot', 0);
            tc.verifyEqual(ce2.scale, ce1.scale, 'the estimated law must be reproducible');
            tc.verifyEqual(ie2.Qxx, ie1.Qxx);
            ca = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0, ...
                'Noise', lsqvce.Noise.arma([1 -0.5], 1));
            tc.verifyTrue(all(isfinite(ca.scale), 'all'));
            tc.verifyEqual(ca.uncertainty.noise, "declared arma");
            % lsqvce 7 (2026-11-03): the v6 covariance struct is refused by name, not passed on
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0, ...
                'Noise', struct('type', 'arma', 'ar', [1 -0.5], 'ma', 1, 'sigma', 1)), ...
                "NonGravForces:fitCalibration:inputNoise");
        end
    end

    methods (Test, TestTags = {'robustness'})
        function fitCalibrationTimeVaryingRobustness(tc)
            % Knotted scale bases over a gap and spikes: every curve finite where it is evaluated,
            % and a cubic B-spline curve on an arc shorter than its knot spacing still solves.
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.1, 'Seed', 5);
            for b = ["hat" "pspline"]
                cal = NonGravForces.app.fitCalibration(obs, ref, 'ScaleBasis', b, 'ScaleKnotSpacing_s', 3600, 'NBoot', 0);
                tc.verifyTrue(all(isfinite(cal.scaleAt(obs.t)), 'all'), b + " curve finite over the arc");
                tc.verifyTrue(all(isfinite(cal.scaleCurve.coef), 'all'));
            end
            c = NonGravForces.app.fitCalibration(obs, ref, 'ScaleBasis', "pspline", 'NBoot', 0);   % 43200 s > 0.1 day
            tc.verifyTrue(all(isfinite(c.scale), 'all'));
            % a calibration with a curve applies to the arc it came from without a singular page
            a = c.apply(obs);
            tc.verifyEqual(isnan(a.obs), isnan(obs.obs), 'apply adds no NaN and removes none');
        end
    end

    % ===================================================================== metamorphic
    methods (Test, TestTags = {'metamorphic'})
        function fitCalibrationMetamorphic(tc)
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.05, 'Seed', 6);
            c1 = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0);
            % Three axes, three problems: changing the z observation leaves x bitwise alone.
            obsZ = obs.derive(obs.t, obs.obs + [0 0 1e-8], "test.z");
            c2 = NonGravForces.app.fitCalibration(obsZ, ref, 'NBoot', 0);
            tc.verifyEqual(c2.scale(1, :), c1.scale(1, :));
            tc.verifyEqual(c2.bias.coef(1, :), c1.bias.coef(1, :));
            tc.verifyNotEqual(c2.bias.coef(3, :), c1.bias.coef(3, :));
            % Doubling the observation doubles every estimated parameter of the free axes, bitwise:
            % the equilibration takes the factor out exactly and the solve never sees it.
            obs2 = obs.derive(obs.t, 2 * obs.obs, "test.double");
            c3 = NonGravForces.app.fitCalibration(obs2, ref, 'NBoot', 0);
            tc.verifyEqual(c3.scale([1 3], [1 3]) .* eye(2), 2 * c1.scale([1 3], [1 3]) .* eye(2));
            tc.verifyEqual(c3.bias.coef([1 3], :), 2 * c1.bias.coef([1 3], :));
            % The prediction and the residual are two readings of one fit: on a fitted row,
            % prediction + residual = observation, to the rounding of one subtraction each.
            [~, info] = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0);
            rows = info.rows;
            y = obs.obs(rows); back = info.prediction.obs(rows) + info.residual.obs(rows);
            tc.verifyBoundAndRecord("fitCalibration prediction + residual vs observation", max(abs(back - y)) / (4 * eps * max(abs(y))), 1, "-", ...
                "two subtractions of the same fitted value; bound 4 eps max|y|");
            % 'Span' equal to the usable span is the default, bitwise.
            live = find(any(isfinite(obs.obs), 2));
            cs = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0, 'Span', [obs.t(live(1)), obs.t(live(end))]);
            tc.verifyEqual(cs.bias.coef, c1.bias.coef);
        end

        function fitCalibrationTimeVaryingMetamorphic(tc)
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.05, 'Seed', 6);
            % 'ScaleBasis' "constant" IS the default path: bitwise, scale and bias alike.
            c0 = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0);
            c1 = NonGravForces.app.fitCalibration(obs, ref, 'ScaleBasis', "constant", 'NBoot', 0);
            tc.verifyEqual(c1.scale, c0.scale);
            tc.verifyEqual(c1.bias.coef, c0.bias.coef);
            tc.verifyEqual(c1.covScale, c0.covScale);
            tc.verifyFalse(c1.isTimeVarying());
            % A hat basis with one span (two knots) spans the same functions as "linear": the two
            % fits are one least-squares problem in two parameterisations, so the curves agree to
            % the solve's rounding, cond * eps of the curve.
            cl = NonGravForces.app.fitCalibration(obs, ref, 'ScaleBasis', "linear", 'NBoot', 0);
            ch = NonGravForces.app.fitCalibration(obs, ref, 'ScaleBasis', "hat", 'ScaleKnotSpacing_s', 86400, 'NBoot', 0);
            tc.verifySize(ch.scaleCurve.coef, [9 2]);
            Sl = cl.scaleAt(obs.t); Sh = ch.scaleAt(obs.t);
            bound = 100 * eps * max([cl.gates.cond([1 3]), ch.gates.cond([1 3])]) * max(abs(Sl(:)));
            tc.verifyBoundAndRecord("fitCalibration S(t), hat with one span vs linear", max(abs(Sh(:) - Sl(:))) / bound, 1, "-", ...
                "two parameterisations of one column space; bound 100 eps cond max|S|");
        end
    end

    % ===================================================================== speed
    methods (Test, TestTags = {'speed'})
        function fitCalibrationDayBootstrapSpeed(tc)
            % With the per-day contributions the data pass is paid once and a replicate is a small solve, so
            % 50 replicates must add little to a 10-day joint fit. The replicate-by-refit it replaced cost about
            % one full fit per replicate (measured 2026-10-17: 870 s of bootstrap beside 350 s of fit on
            % 10 real days at 100 replicates). Budget: 50 replicates within twice the fit without them.
            [obs, ref] = tc.multiPair(10, true, 'Spikes', 0);
            f0 = @() NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "constant", 'NBoot', 0);
            f1 = @() NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "constant", 'NBoot', 50, 'Seed', 1);
            f0(); f1();
            r = zeros(1, 3);
            for k = 1:3
                t0 = tic; f0(); a = toc(t0); t1 = tic; f1(); b = toc(t1); r(k) = b / a;
            end
            tc.verifyBoundAndRecord("fitCalibration, 10 days: 50 day-bootstrap replicates / no bootstrap", median(r), 2, "-", ...
                "a replicate is lsqvce.solveContributions, O(N p^2); a refit per replicate would read ~50");
        end
        function fitCalibrationSpeed(tc)
            % Filter, gate and three solves all grow with the arc: twice the arc, about twice the cost.
            [o1, r1] = NonGravForces.app.syntheticPair('Days', 0.05);
            [o2, r2] = NonGravForces.app.syntheticPair('Days', 0.1);
            for k = 1:2
                NonGravForces.app.fitCalibration(o1, r1, 'NBoot', 0); NonGravForces.app.fitCalibration(o2, r2, 'NBoot', 0);
            end
            t1 = zeros(1, 3); t2 = zeros(1, 3);
            for k = 1:3
                t0 = tic; NonGravForces.app.fitCalibration(o1, r1, 'NBoot', 0); t1(k) = toc(t0);
                t0 = tic; NonGravForces.app.fitCalibration(o2, r2, 'NBoot', 0); t2(k) = toc(t0);
            end
            tc.verifyBoundAndRecord("fitCalibration, 2x arc / 1x arc", median(t2) / median(t1), 4, "-", ...
                "linear would be 2 and a fixed overhead pulls it lower; quadratic 4");
        end
    end

    % ===================================================================== N-09: many arcs, one scale
    methods (Test, TestTags = {'contract'})
        function fitCalibrationMultiArcContract(tc)
            [obs, ref] = tc.multiPair(3, true, 'Spikes', 0);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "constant", 'NBoot', 0);
            tc.verifyClass(cal, 'NonGravForces.app.Calibration'); tc.verifySize(cal, [1 3]);
            tc.verifyEqual(info.mode, "common");
            tc.verifyEqual(cal(2).scale, cal(1).scale, 'the scale is common: every element carries the same one');
            tc.verifyNotEqual(cal(2).bias.coef, cal(1).bias.coef, 'the biases are per day');
            tc.verifyEqual(cal(3).bias.t0, obs(3).t(1));
            tc.verifyEqual(cal(1).uncertainty.mode, "common"); tc.verifyEqual(cal(1).uncertainty.nArcs, 3);
            tc.verifySize(info.residual, [1 3]); tc.verifyEqual(info.residual{2}.t, obs(2).t);
            tc.verifyWarning(@() NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "constant", 'NBoot', 5), ...
                "NonGravForces:fitCalibration:fewArcs");
            id = "NonGravForces:fitCalibration:unsupportedMultiArc";
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "pspline", 'NBoot', 0), id);
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'ScaleBasis', "linear", 'NBoot', 0), id);
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'Jumps', obs(2).t(100), 'NBoot', 0), id);
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref(1:2), 'NBoot', 0), "NonGravForces:fitCalibration:inputArc");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs([2 1 3]), ref([2 1 3]), 'NBoot', 0), "NonGravForces:fitCalibration:inputArc");
        end
    end
    methods (Test, TestTags = {'reference'})
        function fitCalibrationMultiArcReference(tc)
            % Noise-free, three days, ONE planted scale and three different biases: the joint fit returns
            % them all. The scale bound is the single-arc one over all rows (the common cofactor info.Qxx
            % times the row rounding); a bias is a constant per day, recovered to the same rounding
            % relative to the signal it sits beside.
            [obs, ref, b0] = tc.multiPair(3, false, 'Spikes', 0, 'Gap_s', 0, 'Scale', tc.TruthS .* eye(3));
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "constant", 'FixCrossTrack', false, 'NBoot', 0);
            [~, ~, truth] = NonGravForces.app.syntheticPair('Days', 0.1, 'Scale', tc.TruthS .* eye(3), 'NoiseAsd', tc.Quiet, 'Spikes', 0, 'Gap_s', 0);
            n = sum(cellfun(@(r) nnz(r(:, 1)), info.rows));
            for i = 1:3
                q = sqrt(info.Qxx{i}(1, 1));
                bound = 2 * q * sqrt(n) * tc.rowBound(truth, ref(1)) + 100 * eps * cal(1).gates.cond(i) * q * sqrt(n) * 2e-7;
                tc.verifyBoundAndRecord("fitCalibration multi-arc common scale, axis " + i, abs(cal(1).scale(i, i) - tc.TruthS(i, i)) / bound, 1, "-", ...
                    "error / (2 sqrt(Q n) eRow + 100 eps cond sqrt(Q n) |signal|), n over all days");
            end
            errB = max(abs(cell2mat(arrayfun(@(c) c.bias.coef(:, 1), cal, 'UniformOutput', false)) - b0), [], 'all');
            tc.verifyBoundAndRecord("fitCalibration multi-arc per-day biases, relative to the signal", errB / 2e-7, 1e-9, "-", ...
                "rounding of the CRN-filtered solve; measured ~1e-15 when written");
        end
    end
    methods (Test, TestTags = {'precision'})
        function fitCalibrationMultiArcDayBootstrapPrecision(tc)
            % A day-bootstrap replicate is lsqvce.solveContributions on the drawn multiplicities. Its oracle is
            % the public joint fit over the EXPANDED day list -- a day drawn twice entered twice, as a copy of
            % its data generated at another day's time (syntheticPair is shift-invariant) -- for the very
            % draws timeSeriesPreparation.bootstrap makes (same seed, same stage name). Under white noise
            % the two are one estimator, so the bootstrap sigma must agree to the solves' rounding.
            % 5 days and 4 replicates (10 and 8 until 2026-12-10, when it returned to the fast tier: the
            % identity holds for any draw, and the solves' rounding, not their number, sets the bound).
            N = 5; nb = 4; seed = 3;
            [obs, ref, b0] = tc.multiPair(N, true, 'Spikes', 0);
            cal = NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "constant", 'NBoot', nb, 'Seed', seed);
            [~, bi] = timeSeriesPreparation.bootstrap((1:N)', @(ii) ii(:).', NBoot = nb, BlockLength = 1, Seed = seed, ...
                Stage = "fitCalibration.days.x");
            Sxx = zeros(nb, 1);
            for b = 1:nb
                draw = sort(bi.replicates(b, :));
                o = timeSeriesPreparation.Arc.empty; r = o;
                for j = 1:N
                    d = draw(j);
                    st = int64(7305 * 86400 - 43200 + 18 + (j - 1) * 86400) * int64(1e9);
                    [o(j), r(j)] = NonGravForces.app.syntheticPair('Days', 0.1, 'Start', st, 'Seed', d, 'Bias', b0(:, d), ...
                        'BiasDrift', zeros(3, 1), 'NoiseAsd', [1e-10; 1e-9; 1e-10], 'Spikes', 0);
                end
                cb = NonGravForces.app.fitCalibration(o, r, 'BiasBasis', "constant", 'NBoot', 0);
                Sxx(b) = cb(1).scale(1, 1);
            end
            sOracle = std(Sxx);
            sGot = cal(1).uncertainty.sigmaScaleBootstrap(1, 1);
            tc.verifyBoundAndRecord("day bootstrap sigma S_xx: solveContributions vs full refits of the expanded day lists", ...
                abs(sGot / sOracle - 1), 1e-6, "rel", "lsqvce: solveContributions equals a fit over the expanded days to 1e-9 in x; the spread of 4 replicates of ~1e-4 keeps ~5 digits of that");
        end
    end
    methods (Test, TestTags = {'precision'})
        function fitCalibrationMultiArcPrecision(tc)
            % The algebra of pre-elimination: lsqvce's joint solve with each day's bias as a local block
            % equals the DENSE joint least squares -- a block-diagonal bias design beside the common scale
            % column, solved here by QR -- at the rounding of that solve, cond * eps.
            [obs, ref] = tc.multiPair(3, true, 'Spikes', 0, 'Gap_s', 0);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "linear", 'NBoot', 0);
            K = timeSeriesPreparation.crnKernel("ACC");
            X = []; l = []; nB = 2;
            for k = 1:3
                Ha = timeSeriesPreparation.crnApply(ref(k), K, OutputEpochs = obs(k).t).obs;
                bk = struct('basis', "linear", 't0', obs(k).t(1), 'knots', int64([]), 'coef', zeros(3, 2));
                Br = NonGravForces.app.Calibration.basis(bk, ref(k).t);
                names = {'b1', 'b2'}; u = struct('b1', '-', 'b2', '-');
                bArc = timeSeriesPreparation.Arc(ref(k).t, Br, struct("obsNames", {names}, "variableNames", {names}, ...
                    "variableFieldNames", {names}, "variableUnits", u, "fileName", "DESIGN", "product", "DESIGN"));
                HB = timeSeriesPreparation.crnApply(bArc, K, OutputEpochs = obs(k).t).obs;
                r = info.rows{k}(:, 1);
                blk = zeros(nnz(r), 3 * nB); blk(:, (k - 1) * nB + (1:nB)) = HB(r, :);
                X = [X; blk, Ha(r, 1)]; l = [l; obs(k).obs(r, 1)]; %#ok<AGROW>
            end
            [Q, Rq] = qr(X, 0); xd = Rq \ (Q' * l);
            bound = 100 * eps * cond(X);
            tc.verifyBoundAndRecord("fitCalibration multi-arc scale vs dense joint LS (relative)", abs(cal(1).scale(1, 1) - xd(end)) / abs(xd(end)) / bound, 1, "-", ...
                "two solvers of one problem; bound 100 eps cond(X)");
            yb = cell2mat(arrayfun(@(c) c.bias.coef(1, :)', cal, 'UniformOutput', false));
            tc.verifyBoundAndRecord("fitCalibration multi-arc biases vs dense joint LS (relative to max bias)", ...
                max(abs(yb(:) - xd(1:end - 1))) / max(abs(xd(1:end - 1))) / bound, 1, "-", "same solve, the local block");
        end
    end
    methods (Test, TestTags = {'vectorization'})
        function fitCalibrationVectorization(tc)
            % 'ScaleMode' "perArc" is N single-arc fits, bitwise, arc k with seed Seed + k - 1.
            [obs, ref] = tc.multiPair(3, true);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'ScaleMode', "perArc", 'NBoot', 3, 'Seed', 4);
            tc.verifyEqual(info.mode, "perArc");
            for k = 1:3
                c1 = NonGravForces.app.fitCalibration(obs(k), ref(k), 'NBoot', 3, 'Seed', 4 + k - 1);
                tc.verifyEqual(cal(k).scale, c1.scale, "arc " + k);
                tc.verifyEqual(cal(k).bias.coef, c1.bias.coef, "arc " + k);
                tc.verifyEqual(cal(k).covScale, c1.covScale, "arc " + k);
            end
        end
    end
    methods (Test, TestTags = {'robustness'})
        function fitCalibrationMultiArcRobustness(tc)
            % Spikes and a gap inside every day (several sub-arcs per day), the held S_yy axis that has no
            % common column (it decouples into per-day fits), and the bootstrap over days: all finite.
            [obs, ref] = tc.multiPair(3, true);
            [cal, info] = tc.verifyWarning(@() NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 4, 'Seed', 1), ...
                "NonGravForces:fitCalibration:fewArcs");
            tc.verifyTrue(all(isfinite(cal(1).scale), 'all'));
            tc.verifyTrue(all(cellfun(@(r) any(diff(find(r(:, 1))) > 1), info.rows)), 'each day really has a gap');
            tc.verifyTrue(all(isfinite(cell2mat(arrayfun(@(c) c.bias.coef(:), cal, 'UniformOutput', false))), 'all'));
            tc.verifyTrue(all(isfinite(diag(cal(1).covScale([1 9], [1 9])))), 'the bootstrap over days gives a covariance');
            tc.verifyEqual(cal(1).uncertainty.bootstrap, "days");
        end
    end
    methods (Test, TestTags = {'metamorphic'})
        function fitCalibrationMultiArcMetamorphic(tc)
            % Doubling every day's observation doubles the common scale and every bias of the free axes,
            % bitwise (the equilibration takes a power of two out exactly); and the day's own reference is
            % what matters -- passing one reference arc per day equals passing them as an array.
            [obs, ref] = tc.multiPair(3, true, 'Spikes', 0);
            c1 = NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "constant", 'NBoot', 0);
            o2 = obs; for k = 1:3, o2(k) = obs(k).derive(obs(k).t, 2 * obs(k).obs, "test.double"); end
            c2 = NonGravForces.app.fitCalibration(o2, ref, 'BiasBasis', "constant", 'NBoot', 0);
            tc.verifyEqual(c2(1).scale([1 9]), 2 * c1(1).scale([1 9]));
            for k = 1:3, tc.verifyEqual(c2(k).bias.coef([1 3], :), 2 * c1(k).bias.coef([1 3], :)); end
        end
    end

    % ===================================================================== N-11a: measured regressors
    methods (Test, TestTags = {'reference'})
        function fitCalibrationScaleTemperatureReference(tc)
            % N-11b. Noise-free with a planted dS/dT on x and z: the coefficients return to the solve's rounding,
            % at the planted reference (the mean over the raw grid on both sides). Over three days whose
            % temperatures differ only by a daily OFFSET (5 mK of in-day swing), the common S1 returns too --
            % which a per-day reference could not give -- and the scale is S at the common T0. And apply
            % undoes the coupling to the bound of exchanging the filter with S(T(t)) over its window.
            [obs, ref, truth, S1] = tc.tempPair();
            cal = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', truth.regressors, 'ScaleTemperature', "reg1", 'NBoot', 0);
            tc.verifyEqual(cal.scaleTemperature.reference, truth.scaleTemperatureReference);
            tc.verifyEqual(cal.scaleTemperature.coef([2 4 5 6 7 8]), zeros(1, 6));   % not estimated: exactly 0
            tc.verifyBoundAndRecord("fitCalibration dS/dT, one noise-free arc, relative", ...
                max(abs(cal.scaleTemperature.coef - S1), [], 'all') / max(abs(S1), [], 'all'), 1e-9, "-", ...
                "rounding of the solve; measured 2.8e-13 on 2026-10-20");
            tc.verifyEqual(cal.scale([1 9]), truth.scale([1 9]), 'RelTol', 1e-9);
            % apply: the filter and S(T(t)) do not commute; their difference is bounded by |S1| times the
            % largest temperature change inside one CRN window
            a = cal.apply(obs, 'Regressors', truth.regressors);
            Hm = timeSeriesPreparation.crnApply(ref, truth.kernel, OutputEpochs = obs.t).obs;
            ok = all(isfinite(a.obs), 2) & all(isfinite(Hm), 2);
            Tw = truth.regressors.obs(:, 1); w = truth.kernel.Nf;
            dT = max(movmax(Tw, w) - movmin(Tw, w));
            bound = 2 * max(abs(S1), [], 'all') * dT;
            tc.verifyBoundAndRecord("Calibration apply of a fitted temperature-dependent scale vs H(model), relative", ...
                max(abs(a.obs(ok, :) - Hm(ok, :)), [], 'all') / max(abs(Hm(ok, :)), [], 'all'), bound, "-", ...
                "the filter and S(T(t)) exchanged over one window: 2 |S1| max dT(window); measured 2.2e-4 at 0.5 C per orbit");
            obs2 = timeSeriesPreparation.Arc.empty; ref2 = obs2; regs = obs2;
            for k = 1:3
                st = int64(7305 * 86400 - 43200 + 18 + (k - 1) * 86400) * int64(1e9);
                [obs2(k), ref2(k), tr] = NonGravForces.app.syntheticPair('Days', 0.1, 'Start', st, 'Seed', k, 'NoiseAsd', tc.Quiet, 'Spikes', 0, 'Gap_s', 0, ...
                    'BiasDrift', zeros(3, 1), 'RegressorFcn', @(ts) tc.tempFcn(ts, 0.2 * k, 0.005), 'RegressorCoupling', zeros(3, 2), ...
                    'ScaleTemperature', S1, 'ScaleTemperatureReference', 22.4);
                regs(k) = tr.regressors;
            end
            c2 = NonGravForces.app.fitCalibration(obs2, ref2, 'Regressors', regs, 'ScaleTemperature', "reg1", 'BiasBasis', "constant", 'NBoot', 0);
            tc.verifyEqual(c2(3).scaleTemperature, c2(1).scaleTemperature, 'one common S1 and one reference');
            tc.verifyBoundAndRecord("fitCalibration dS/dT, three days, common, relative", ...
                max(abs(c2(1).scaleTemperature.coef - S1), [], 'all') / max(abs(S1), [], 'all'), 1e-8, "-", ...
                "noise-free; the daily offsets alone carry S1; measured 2.4e-11 on 2026-10-20");
            T0 = c2(1).scaleTemperature.reference;
            Sx = tr.scale + S1 * (T0 - 22.4);
            tc.verifyEqual(c2(1).scale([1 9]), Sx([1 9]), 'RelTol', 1e-9);
        end
    end
    methods (Test, TestTags = {'reference'})
        function fitCalibrationRegressorReference(tc)
            % Noise-free with a planted coupling to two measured series: every parameter, the
            % coefficients included, returns to the computed rounding bound; over two days in common mode
            % the coefficients are one set and return too.
            [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.1, 'NoiseAsd', tc.Quiet, 'Spikes', 0, 'Gap_s', 0, ...
                'RegressorFcn', @(ts) tc.regFcn(ts), 'RegressorCoupling', tc.RegC);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', truth.regressors, 'FixCrossTrack', false, 'NBoot', 0);
            for i = 1:3
                % the coefficients multiply the DEMEANED series, so the bias at Start absorbs C m
                tc.verifyRecovered(cal, info, truth, ref, obs, i, [truth.bias0(i) + tc.RegC(i, :) * cal.regressors.mean.', truth.biasDrift_per_day(i), ...
                    tc.RegC(i, :), truth.scale(i, i)], "fitCalibration regressors");
            end
            obs2 = timeSeriesPreparation.Arc.empty; ref2 = obs2; regs = obs2;
            for k = 1:2
                st = int64(7305 * 86400 - 43200 + 18 + (k - 1) * 86400) * int64(1e9);
                [obs2(k), ref2(k), tr] = NonGravForces.app.syntheticPair('Days', 0.1, 'Start', st, 'Seed', k, 'NoiseAsd', tc.Quiet, ...
                    'Spikes', 0, 'Gap_s', 0, 'BiasDrift', zeros(3, 1), 'RegressorFcn', @(ts) tc.regFcn(ts), 'RegressorCoupling', tc.RegC);
                regs(k) = tr.regressors;
            end
            c2 = NonGravForces.app.fitCalibration(obs2, ref2, 'Regressors', regs, 'BiasBasis', "constant", 'FixCrossTrack', false, 'NBoot', 0);
            tc.verifyEqual(c2(2).regressors.coef, c2(1).regressors.coef, 'one common set of coefficients');
            tc.verifyBoundAndRecord("fitCalibration multi-arc regressor coefficients, relative", ...
                max(abs(c2(1).regressors.coef - tc.RegC), [], 'all') / max(abs(tc.RegC), [], 'all'), 1e-9, "-", ...
                "noise-free; rounding of the joint solve, measured ~1e-13 when written");
        end
    end
    methods (Test, TestTags = {'contract'})
        function fitCalibrationScaleTemperatureContract(tc)
            % The column names, the refusals, and the gate seeing the new columns.
            [obs, ref, truth] = tc.tempPair();
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', truth.regressors, 'ScaleTemperature', "reg1", 'NBoot', 0);
            tc.verifyTrue(any(info.names{1} == "dS_xx_dT")); tc.verifyTrue(any(info.names{3} == "dS_zz_dT"));
            tc.verifyFalse(any(startsWith(info.names{2}, "dS_")));                     % S_yy held, so no dS_yy
            tc.verifyNumElements(cal.gates.vif{1}, numel(info.names{1}));
            tc.verifyEqual(cal.scaleTemperature.name, "reg1");
            f = @(varargin) NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0, varargin{:});
            tc.verifyErrorId(@() f('Regressors', truth.regressors, 'ScaleTemperature', "nope"), "NonGravForces:fitCalibration:inputScaleTemperature");
            tc.verifyErrorId(@() f('ScaleTemperature', "reg1"), "NonGravForces:fitCalibration:inputScaleTemperature");
            tc.verifyErrorId(@() f('Regressors', truth.regressors, 'ScaleTemperature', "reg1", 'ScaleBasis', "linear"), ...
                "NonGravForces:fitCalibration:unsupportedScaleTemperature");
            plain = f('Regressors', truth.regressors);
            tc.verifyFalse(plain.isTemperatureDependent());
        end
    end
    methods (Test, TestTags = {'robustness'})
        function fitCalibrationScaleTemperatureRobustness(tc)
            % A housekeeping gap: the temperature series is missing over 20 minutes mid-arc. The rows it leaves
            % undefined are not fitted, and the coefficients still return (noise-free).
            [obs, ref, truth, S1] = tc.tempPair();
            R = truth.regressors;
            ts = double(R.t - R.t(1)) / 1e9;
            z = R.obs; z(ts > 2400 & ts < 3600, 1) = NaN;
            Rg = R.derive(R.t, z, "test.gap", struct());
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', Rg, 'ScaleTemperature', "reg1", 'NBoot', 0);
            [~, info0] = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', R, 'ScaleTemperature', "reg1", 'NBoot', 0);
            tc.verifyLessThan(nnz(info.rows(:, 1)), nnz(info0.rows(:, 1)));
            tc.verifyBoundAndRecord("fitCalibration dS/dT across a temperature gap, relative", ...
                max(abs(cal.scaleTemperature.coef - S1), [], 'all') / max(abs(S1), [], 'all'), 1e-8, "-", "noise-free; fewer rows, same algebra");
        end
        function fitCalibrationRegressorRobustness(tc)
            % A constant channel is refused before any fit, paired with the live series accepted; a series
            % covering only part of the arc fits the rows it covers.
            [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.1, 'Spikes', 0, 'RegressorFcn', @(ts) tc.regFcn(ts), ...
                'RegressorCoupling', tc.RegC);
            R = truth.regressors;
            dead = R.derive(R.t, [R.obs(:, 1), repmat(-273.2, numel(R.t), 1)], "test.dead");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'Regressors', dead, 'NBoot', 0), "NonGravForces:fitCalibration:inputRegressors");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'Regressors', 5, 'NBoot', 0), "NonGravForces:fitCalibration:inputRegressors");
            cal = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', R, 'NBoot', 0);
            tc.verifyTrue(all(isfinite(cal.regressors.coef), 'all'));
            half = R.t <= R.t(round(0.7 * end));          % 70 %: above the 0.5 minimum-data gate
            part = timeSeriesPreparation.Arc(R.t(half), R.obs(half, :), struct("obsNames", {cellstr(R.names)}, "variableNames", {cellstr(R.names)}, ...
                "variableFieldNames", {cellstr(R.names)}, "variableUnits", struct('reg1', '-', 'reg2', '-'), "fileName", "REG", "product", "REG"));
            [~, info] = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', part, 'NBoot', 0);
            tc.verifyFalse(any(info.rows(obs.t > R.t(find(half, 1, 'last')), 1)), 'no row beyond the series is fitted');
        end
    end
    methods (Test, TestTags = {'metamorphic'})
        function fitCalibrationScaleTemperatureMetamorphic(tc)
            % The temperature in another unit, T' = 10 T + 5: dS/dT' = dS/dT / 10, T0' = 10 T0 + 5, and the
            % scale at the reference is the same -- one physical coupling, two descriptions.
            [obs, ref, truth] = tc.tempPair();
            R = truth.regressors;
            R2 = R.derive(R.t, [10 * R.obs(:, 1) + 5, R.obs(:, 2)], "test.unit", struct());
            c1 = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', R, 'ScaleTemperature', "reg1", 'NBoot', 0);
            c2 = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', R2, 'ScaleTemperature', "reg1", 'NBoot', 0);
            tc.verifyEqual(c2.scaleTemperature.coef * 10, c1.scaleTemperature.coef, 'AbsTol', 1e-12);
            tc.verifyEqual(c2.scaleTemperature.reference, 10 * c1.scaleTemperature.reference + 5, 'RelTol', 1e-14);
            tc.verifyEqual(c2.scale, c1.scale, 'AbsTol', 1e-12);
        end
    end
    methods (Test, TestTags = {'metamorphic'})
        function fitCalibrationRegressorMetamorphic(tc)
            % A series in other units (x 10) has its coefficients divided by 10, and an offset (+ 5) changes
            % nothing but the stored mean: the column is demeaned.
            [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.1, 'Spikes', 0, 'RegressorFcn', @(ts) tc.regFcn(ts), ...
                'RegressorCoupling', tc.RegC);
            R = truth.regressors;
            c1 = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', R, 'NBoot', 0);
            c10 = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', R.derive(R.t, 10 * R.obs, "test.x10"), 'NBoot', 0);
            c5 = NonGravForces.app.fitCalibration(obs, ref, 'Regressors', R.derive(R.t, R.obs + 5, "test.plus5"), 'NBoot', 0);
            tc.verifyBoundAndRecord("fitCalibration regressor x10 -> coefficient / 10", ...
                max(abs(10 * c10.regressors.coef - c1.regressors.coef), [], 'all') / max(abs(c1.regressors.coef), [], 'all'), 1e-9, "-", ...
                "a rescaled column in an equilibrated solve; rounding only");
            tc.verifyBoundAndRecord("fitCalibration regressor + 5 -> same coefficients", ...
                max(abs(c5.regressors.coef - c1.regressors.coef), [], 'all') / max(abs(c1.regressors.coef), [], 'all'), 1e-9, "-", ...
                "the column is demeaned; only the rounding of the interpolation differs");
            tc.verifyEqual(c5.regressors.mean, c1.regressors.mean + 5, 'AbsTol', 1e-12);
        end
    end

    % ===================================================================== numerics review (2026-12-04)
    methods (Test, TestTags = {'contract'})
        function fitCalibrationHeldCovarianceContract(tc)
            % Review N-010: an entry held at its a priori (S_yy by default, the off-diagonals of "diag")
            % carries NaN in the rows and columns of covScale, never 0 -- a 0 read as "known exactly" in
            % covScale, scaleSigmaAt and summaryTable. Estimated entries of different axes are 0 apart.
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.05, 'Seed', 2);
            cal = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0);
            est = false(9, 1); est([1 9]) = true;                  % S_xx, S_zz
            C = cal.covScale;
            tc.verifyTrue(all(isnan(C(~est, :)), 'all') && all(isnan(C(:, ~est)), 'all'), 'held rows and columns are NaN');
            tc.verifyTrue(all(isfinite(C(est, est)), 'all'));
            tc.verifyEqual(C(1, 9), 0, 'x and z are independent problems');
            s = cal.scaleSigmaAt(obs.t(1:2));
            tc.verifyTrue(all(isnan(s([2 4 5 6 7 8])))); tc.verifyTrue(all(s([1 9]) > 0));
            T = cal.summaryTable();
            tc.verifyTrue(isnan(T.sigma(T.parameter == "S_yy")), 'summaryTable: the held S_yy has no sigma');
            % invert propagates the estimated block only: every entry of S^-1 carries a finite sigma
            inv = cal.invert();
            tc.verifyTrue(all(isfinite(inv.covScale), 'all'));
            tc.verifyEqual(inv.covScale(5, 5), 0, 'S^-1_yy depends on the held S_yy alone');
        end
        function fitCalibrationFewReplicatesContract(tc)
            % Review (Low): a bootstrap of fewer than 20 replicates gives a sigma with a relative sampling
            % error of 1/sqrt(2 (NBoot - 1)) >= 16 %; it warns. One replicate defines no spread and is refused.
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.05, 'Seed', 2);
            tc.verifyWarning(@() NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 2), "NonGravForces:fitCalibration:fewReplicates");
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 1), "NonGravForces:fitCalibration:inputNBoot");
            tc.verifyWarningFree(@() NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0));
        end
    end
    methods (Test, TestTags = {'precision'})
        function fitCalibrationQuadraticSigmaPrecision(tc)
            % Review N-012: a fitted K2 carries its sigma. The formal one is sqrt(s0^2 Q_kk) of the axis's
            % own solve (s0^2 = v'v / (n - p), white); the carried one is the bootstrap's when NBoot > 0;
            % summaryTable lists K2_x..K2_z with it.
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.05, 'Seed', 3, 'Quadratic', [1e3; 0; 2e3]);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'Quadratic', true, 'NBoot', 0);
            u = cal.uncertainty;
            for i = 1:3
                v = info.residual.obs(info.rows(:, i), i);
                p = numel(info.names{i});
                s = sqrt(info.Qxx{i}(end, end) * (v' * v) / (numel(v) - p));
                tc.verifyBoundAndRecord("fitCalibration formal K2 sigma vs sqrt(s0^2 Q), axis " + i, abs(u.sigmaQuadraticFormal(i) / s - 1), 1e-8, "rel", ...
                    "two readings of one white-noise covariance; rounding of the residual sum");
            end
            tc.verifyEqual(u.sigmaQuadratic, u.sigmaQuadraticFormal, 'NBoot 0 carries the formal sigma');
            tc.verifyTrue(all(isnan(u.sigmaQuadraticBootstrap)));
            T = cal.summaryTable();
            k = find(T.parameter == "K2_z");
            tc.verifyNumElements(k, 1);
            tc.verifyEqual([T.value(k), T.sigma(k)], [cal.quadratic(3), u.sigmaQuadratic(3)]);
            cb = tc.verifyWarning(@() NonGravForces.app.fitCalibration(obs, ref, 'Quadratic', true, 'NBoot', 4, 'Seed', 1), ...
                "NonGravForces:fitCalibration:fewReplicates");
            tc.verifyTrue(all(cb.uncertainty.sigmaQuadraticBootstrap > 0));
            tc.verifyEqual(cb.uncertainty.sigmaQuadratic, cb.uncertainty.sigmaQuadraticBootstrap, 'NBoot > 0 carries the bootstrap sigma');
            plain = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0);
            tc.verifyTrue(all(isnan(plain.uncertainty.sigmaQuadratic)));
            tc.verifyFalse(any(startsWith(plain.summaryTable().parameter, "K2_")));
        end
    end
    methods (Test, TestTags = {'precision'})
        function fitCalibrationEivPrecision(tc)
            % Review S-04: plant a model error of known variance in the reference (white at 10 Hz, the
            % observation built from the true model) and compare the attenuation of S_xx and S_zz with the
            % EIV bound. Theory (Fuller 1987, 1.1): E[S_est / S] = lambda_true = var(H a) / (var(H a) +
            % var(H d)), both with the fit's bias columns projected out. The fit reports lambda as a LOWER
            % bound on the attenuation factor, so lambda_reported <= lambda_true, and the attenuation
            % itself must agree with lambda_true within the Monte-Carlo error (12 seeds; bound 4 se).
            seeds = 601:612; n = numel(seeds);
            q = zeros(n, 2); lamT = zeros(n, 2); lamR = zeros(n, 2);
            for r = 1:n
                [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.25, 'Seed', seeds(r), 'Spikes', 0, 'Gap_s', 0);
                rs = RandStream("twister", "Seed", seeds(r));
                d = [2e-7, 0, 1.2e-7] .* randn(rs, size(ref.obs));
                refE = ref.derive(ref.t, ref.obs + d, "test.modelError");
                [cal, info] = NonGravForces.app.fitCalibration(obs, refE, 'NBoot', 0);
                K = truth.kernel;
                Ha = timeSeriesPreparation.crnApply(ref, K, OutputEpochs = obs.t).obs;
                Hd = timeSeriesPreparation.crnApply(ref.derive(ref.t, d, "d"), K, OutputEpochs = obs.t).obs;
                for a = 1:2
                    j = 2 * a - 1; rows = info.rows(:, j);
                    tt = double(obs.t(rows) - obs.t(1)) / 86400e9; B = [ones(nnz(rows), 1), tt];
                    pa = Ha(rows, j) - B * (B \ Ha(rows, j)); pd = Hd(rows, j) - B * (B \ Hd(rows, j));
                    lamT(r, a) = (pa' * pa) / (pa' * pa + pd' * pd);
                    q(r, a) = cal.scale(j, j) / truth.scale(j, j);
                    lamR(r, a) = cal.uncertainty.eiv.lambda(j);
                end
            end
            se = std(q - lamT) / sqrt(n);
            ax = ["S_xx" "S_zz"];
            for a = 1:2
                tc.verifyBoundAndRecord("fitCalibration EIV: |mean attenuation - lambda_true| / se, " + ax(a), ...
                    abs(mean(q(:, a) - lamT(:, a))) / se(a), 4, "-", sprintf("12 seeds; lambda_true %.4f, attenuation %.4f", mean(lamT(:, a)), mean(q(:, a))));
                % A bound IN EXPECTATION: with an observation noise far below the model error (here) the
                % reported lambda equals the true one up to the sampling error of the two variances
                % (measured per arc up to +0.0023), so the mean over seeds may not exceed it by more
                % than 4 standard errors of the difference.
                dl = lamR(:, a) - lamT(:, a);
                tc.verifyBoundAndRecord("fitCalibration EIV: mean(reported lambda - lambda_true) / se (a lower bound in expectation), " + ax(a), ...
                    mean(dl) / (std(dl) / sqrt(n)), 4, "-", sprintf("reported %.4f vs true %.4f; worst arc %+.4f", mean(lamR(:, a)), mean(lamT(:, a)), max(dl)));
            end
        end
    end

    methods (Test, TestTags = {'precision', 'deep'})
        function fitCalibrationBootstrapCalibrationPrecision(tc)
            % Representative: tNgfFitCalibration/fitCalibrationBootstrapCalibrationFewSeedsPrecision (D4)
            % Review N-002: the single-arc bootstrap sigma must match the sampling scatter of the estimate.
            % Monte Carlo over the noise: syntheticPair with fixed truth, seeds 601..696 (96) at 0.25 d and
            % 601..664 (64) at 1 d, default (red) noise with spikes and the gap; NBoot 100. The statistic is
            % scatter / mean(bootstrap sigma) of S_xx and S_zz; its nominal sampling error 1/sqrt(2 (n - 1))
            % is 0.07-0.09, but S_xx's error distribution is heavier-tailed (kurtosis up to 3.4) and its
            % ratio spread 0.89-1.44 over independent seed sets at 1 d (fitCalibration's ACCURACY; seeds
            % 401..448 alone read 1.44). These seeds were the review's pre-registered MC set (mc7), not
            % chosen by their outcome. The moving-block bootstrap it replaced measured 1.65 / 1.58 at
            % 0.25 d and 0.61 / 0.61 at 1 d (seeds 101..148). Bound: within [1/1.3, 1.3].
            cases = struct('days', {0.25, 1}, 'seeds', {601:696, 601:664});
            for c = cases
                n = numel(c.seeds); e = zeros(n, 2); s = zeros(n, 2);
                for r = 1:n
                    [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', c.days, 'Seed', c.seeds(r));
                    cal = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 100, 'Seed', 0);
                    e(r, :) = cal.scale([1 9]) - truth.scale([1 9]);
                    s(r, :) = cal.uncertainty.sigmaScaleBootstrap([1 9]);
                end
                ratio = std(e) ./ mean(s);
                se = 1 / sqrt(2 * (n - 1));
                for a = 1:2
                    ax = ["S_xx" "S_zz"];
                    tc.verifyBoundAndRecord(sprintf("fitCalibration bootstrap sigma calibration, %s at %g d: |log(scatter / mean sigma)|", ax(a), c.days), ...
                        abs(log(ratio(a))), log(1.3), "-", sprintf("%d seeds, sampling error of the ratio %.2f; ratio %.3f", n, se, ratio(a)));
                end
            end
        end
        function fitCalibrationDriftSizePrecision(tc)
            % Representative: tNgfFitCalibration/fitCalibrationDriftSizeFewSeedsPrecision (D4)
            % Review N-003: under the null (no drift planted) the Wald test of a linear S(t) on the
            % bootstrap covariance must reject at about alpha. 48 seeds (501..548) of 0.25 d, default noise,
            % NBoot 100, alpha 0.05; S_xx and S_zz pooled (96 tests). With the moving-block bootstrap it
            % rejected 0.31 / 0.22. Bound: the 0.999 binomial quantile of Bin(96, 0.05) over 96 = 0.135
            % (computed below, not written), i.e. a size above ~0.14 fails.
            tNgfFitCalibration.verifyDriftSize(tc, 501:548);
        end
    end
    methods (Test, TestTags = {'reference'})
        function fitCalibrationMultiArcJointReference(tc)
            % Review L-4: the joint solve of several arcs (common scale, per-day local biases) had tests in
            % the extended tier only, so a swap of its common and local blocks passed every pull request.
            % Three noise-free days of 0.05 d: the common scale and each day's bias return to 1e-9.
            N = 3; obs = timeSeriesPreparation.Arc.empty; ref = obs; b0 = zeros(3, N);
            for k = 1:N
                st = int64(7305 * 86400 - 43200 + 18 + (k - 1) * 86400) * int64(1e9);
                b0(:, k) = [2e-7; -1e-7; 5e-8] + 1e-8 * k * [1; -2; 3];
                [obs(k), ref(k), truth] = NonGravForces.app.syntheticPair('Days', 0.05, 'Start', st, 'Seed', k, 'Bias', b0(:, k), ...
                    'BiasDrift', zeros(3, 1), 'NoiseAsd', tc.Quiet, 'Spikes', 0, 'Gap_s', 0);
            end
            cal = NonGravForces.app.fitCalibration(obs, ref, 'BiasBasis', "constant", 'FixCrossTrack', false, 'NBoot', 0);
            tc.verifyBoundAndRecord("fitCalibration multi-arc (fast) common scale", ...
                max(abs(cal(1).scale([1 5 9]) - truth.scale([1 5 9]))), 1e-9, "-", "noise-free; rounding of the joint solve");
            errB = max(abs(cell2mat(arrayfun(@(c) c.bias.coef(:, 1), cal, 'UniformOutput', false)) - b0), [], 'all');
            tc.verifyBoundAndRecord("fitCalibration multi-arc (fast) per-day biases, relative to the signal", errB / 2e-7, 1e-9, "-", ...
                "noise-free; rounding of the joint solve");
        end
    end
    methods (Test, TestTags = {'robustness'})
        function fitCalibrationRegressorOneSampleRobustness(tc)
            % Review R-1: a regressor with ONE finite sample defines no line; it raised MATLAB's
            % griddedInterpolant identifier. Refused now, by this unit's identifier (and by Calibration's
            % in interpolateSeries, apply's path), paired with two samples interpolated exactly.
            [obs, ref] = NonGravForces.app.syntheticPair('Days', 0.05, 'Seed', 2);
            nm = {'temp'};
            mk = @(t, z) timeSeriesPreparation.Arc(t, z, struct("obsNames", {nm}, "variableNames", {nm}, "variableFieldNames", {nm}, ...
                "variableUnits", struct('temp', 'C'), "fileName", "REG", "product", "REG"));
            t = obs.t(1) + int64(0:9)' * int64(60e9);
            one = mk(t, [22; nan(9, 1)]);
            tc.verifyErrorId(@() NonGravForces.app.fitCalibration(obs, ref, 'Regressors', one, 'NBoot', 0), "NonGravForces:fitCalibration:inputRegressors");
            tc.verifyErrorId(@() NonGravForces.app.Calibration.interpolateSeries(one, 1, obs.t), "NonGravForces:Calibration:inputRegressors");
            two = mk(t, [22; 22.1; nan(8, 1)]);
            z = NonGravForces.app.Calibration.interpolateSeries(two, 1, t(1:2));
            tc.verifyEqual(z, [22; 22.1], 'AbsTol', 1e-12);
        end
    end

    % ===================================================================== no common column, no bootstrap (1.1.0)
    methods (Test, TestTags = {'contract'})
        function fitCalibrationNoCommonColumnContract(tc)
            % Readability review, outside item: an axis with no common column (S_yy held, no K2, no
            % regressor) decouples into per-day fits, and info.results{i} held only the LAST day's
            % lsqvce.Results; and uncertainty.bootstrap said "days" (or "spectral" for one arc) where
            % no bootstrap ran and the covariance carried is the formal one.
            [obs, ref] = tc.multiPair(2, false);
            [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 0);
            tc.verifyClass(info.results{1}, 'lsqvce.Results', 'S_xx is common: one joint solve');
            tc.verifyClass(info.results{2}, 'cell');
            tc.verifySize(info.results{2}, [1 2], 'S_yy held: one Results per day');
            tc.verifyClass(info.results{2}{2}, 'lsqvce.Results');
            reasons = unique([string(info.results{2}{1}.stopReason), string(info.results{2}{2}.stopReason)]);
            tc.verifyEqual(cal(1).uncertainty.stopReason(2), strjoin(reasons, "; "));
            tc.verifyEqual(cal(1).uncertainty.bootstrap, "none", 'NBoot 0: the covariance is formal');
            [c2, i2] = tc.verifyWarning(@() NonGravForces.app.fitCalibration(obs, ref, 'NBoot', 20, 'Scale', false(3)), ...
                "NonGravForces:fitCalibration:fewArcs");
            tc.verifyEqual(c2(1).uncertainty.bootstrap, "none", 'no common column on any axis: nothing was bootstrapped');
            tc.verifySize(i2.results{1}, [1 2]);
            c1 = NonGravForces.app.fitCalibration(obs(1), ref(1), 'NBoot', 0);
            tc.verifyEqual(c1.uncertainty.bootstrap, "none", 'one arc, NBoot 0');
        end
    end
end
