function [cal, info] = fitCalibration(obs, ref, varargin)
%FITCALIBRATION Estimate an accelerometer calibration from a filtered observation arc and a raw-rate model arc, through lsqvce.fit.
%
%   cal = NonGravForces.app.fitCalibration(obs, ref)
%   [cal, info] = NonGravForces.app.fitCalibration(obs, ref, 'Scale', "full", 'BiasBasis', "pspline", 'NBoot', 0)
%   cal = NonGravForces.app.fitCalibration(obs, ref, 'ScaleBasis', "linear")   % S(t), N-03a
%   cal = NonGravForces.app.fitCalibration(obsDays, refDays)                  % 1xN: one scale, N biases (N-09)
%
%   The estimator of the calibration (N-02b; CONCEPT 6.2). Per axis i, with H
%   the CRN kernel of timeSeriesPreparation.crnKernel:
%
%       y_i(t) = H*b_i(t) + sum_j S_ij (H*a_j)(t) [+ K2_i (H*a_i^2)(t), demeaned] + e_i(t)
%
%   y is the observation `obs` (e.g. ACT1B at 1 Hz), a the model `ref` on the
%   kernel's raw grid (10 Hz), b_i(t) = B(t) c_i the bias curve on the basis
%   NonGravForces.app.Calibration.basis evaluates. EVERY deterministic column
%   is filtered by H exactly as the observation was -- the bias basis, the
%   model and the K2 regressor -- by timeSeriesPreparation.crnApply at the
%   observation epochs, so the fitted curve is the one the instrument carried
%   before the L1B filter (CONCEPT 6.2). The K2 column is H applied to a_i^2,
%   because the nonlinearity acts on the instrument's raw signal, before the
%   filter; (H a_i)^2 differs from it by the filter's smoothing of a square.
%   Its mean over the fitted rows goes into the bias, so K2 is reported with a
%   bias that carries -K2 * mean(H a_i^2).
%
%   THE THREE AXES ARE THREE PROBLEMS (CONCEPT 6.6), each one lsqvce.fit call
%   on declaration kind A: one system, one day, one arc per contiguous run of
%   usable rows (a gap or a NaN window of the filter ends an arc). An entry of
%   S that is not estimated is held at its a-priori value and moved to the
%   observation side. The columns are equilibrated to unit RMS before the
%   solve and the estimates scaled back, so a bias of 1e-7 m/s^2 and a scale
%   of 1 are solved at the same precision.
%
%   SCALE. "diag" estimates S_ii, "full" all nine, a 3x3 logical mask any
%   pattern. The cross-track scale S_yy is held at its a-priori value by
%   default ('FixCrossTrack', true; CONCEPT 6.2: the cross-track signal is too
%   small to calibrate a scale against). A row that estimates more than one
%   model column is GATED: when the variance inflation factor of any of its
%   model columns (timeSeriesPreparation.observability) exceeds 'VifMax', the
%   call refuses rather than report a shear the data cannot separate (v3 I.5-3).
%
%   TIME-VARYING SCALE (N-03a; CONCEPT 6.2, the v3 plan's WP-14). With
%   'ScaleBasis' other than "constant" every estimated entry becomes a curve,
%   S_ij(t) = B_s(t) g_ij, on the basis NonGravForces.app.Calibration.basis
%   evaluates, and its Q columns are H(B_s,q .* a_j): the scale multiplies the
%   RAW signal, before the filter, exactly as the bias curve does. The
%   Calibration then carries the curve (scaleCurve), its pointwise sigma band
%   and a Wald test of constancy (drift, isDriftSignificant); `scale` is the
%   curve at the middle of the fitted span. Identifiability against the bias is
%   by BASIS SIZE, not by a penalty: the scale must vary no faster than the
%   bias, so a hat or B-spline scale with a knot spacing below the bias's is
%   refused (v3 WP-14 asked the same asymmetry of a smoothness prior with
%   lambdas by blocked CV; a coarse basis states it without a weight to tune,
%   and lsqvce priors remain the route if a penalty is ever needed). Entries
%   held fixed stay constant.
%
%   MEASURED REGRESSORS (N-11a; CONCEPT 6.2). 'Regressors' is an Arc of K
%   measured series -- accelerometer temperatures from AHK1B, magnetorquer
%   currents from MAG1B, any housekeeping -- on its own grid. Each is
%   interpolated LINEARLY onto the kernel's raw grid (no overshoot between
%   housekeeping samples; NaN outside its span, so those rows are not fitted),
%   demeaned over that span, filtered by H like the bias, and enters every axis
%   as y_i += c_ik (z_k - m_k). With one arc its columns join the bias block;
%   with several in common mode its coefficients are COMMON, a physical coupling
%   not changing from day to day, and each day keeps its own mean m_k. A series
%   with no finite value or no variation on the raw span is refused. That check
%   does NOT catch every dead channel: TICUR reads -273.205 to -273.202 on
%   2020-01-01 -- absolute zero plus a 3 mK quantisation wobble -- so it varies
%   and would be fitted; choosing live channels is the caller's. MEASURED: the GRACE-FO sensor-unit
%   temperatures span 0.022 C over that whole day (thermal control), so within
%   one day a temperature column is nearly the constant bias column and its
%   coefficient is weak; it is a campaign quantity.
%
%   MANY ARCS, ONE SCALE (N-09; CONCEPT 6.6). With obs a 1xN Arc array (one
%   arc per day, in time order, not overlapping) and ref 1xN or one arc
%   covering them all, 'ScaleMode' "common" (the default for N > 1) solves,
%   per axis, ONE lsqvce kind-A system whose days are the arcs and whose arcs
%   are each day's gap-free runs: the scale (and K2) columns are COMMON, each
%   day's bias basis is a 'day'-scope LOCAL block, pre-eliminated by lsqvce
%   and recovered by back-substitution. The result is a 1xN Calibration
%   array: the common scale in every element, each with its own day's bias.
%   "perArc" is N independent single-arc fits (seed Seed + k - 1 for arc k).
%   Common mode supports a "constant" or "linear" bias and a constant scale
%   only, and refuses 'Jumps' (unsupportedMultiArc): a day's local block must
%   have one size, and a common curve over days is not defined here. Its
%   uncertainty is a bootstrap over DAYS: timeSeriesPreparation.bootstrap on
%   the day index with block length 1 -- days are independent where the
%   samples of one day are not. A replicate is the weighted sum of the drawn
%   days' reduced normal equations (R.contributions and
%   lsqvce.solveContributions, a day drawn twice counted twice), so the data
%   pass is paid once and a replicate costs O(N p^2). Under "white" noise and
%   no 'Robust' that IS the joint refit of the drawn days; an estimated noise
%   model or robust weights are held at the full fit's values in every
%   replicate (a bootstrap under fixed weights). Below 10 days it warns (fewArcs). The per-day biases carry
%   lsqvce's FORMAL local covariance (s0^2 Nll^-1 plus the propagated common
%   part), not a bootstrap one. The gates are computed on the model columns
%   with each day's bias basis projected out -- the columns the pre-eliminated
%   solve actually sees. An axis with NO common column (a held scale, no K2,
%   no regressor: S_yy by default) decouples into per-day bias fits, each
%   through the single-arc solver; its info.results{i} is then the 1xN cell of
%   the days' lsqvce.Results and its stopReason the days' distinct reasons
%   joined by "; ".
%
%   NOISE. "white" (default) solves under unit weights; the formal sigmas
%   then assume white noise, which the CRN-filtered residual is not. That is
%   why 'NBoot' (default 200) adds a SPECTRAL bootstrap of every parameter
%   (since 2026-12-04, review N-002; uncertainty.bootstrap "spectral"): the
%   design stays fixed and each replicate refits it on the fitted values plus
%   a Gaussian series drawn from the residual's own smoothed periodogram,
%   corrected for the power the fit removed along its own columns (the
%   local function localSpectralBootstrap says how, and why the moving-block
%   bootstrap of rows it replaced was off by a factor up to 1.7 either way):
%   the covariance the Calibration carries is the BOOTSTRAP one
%   when NBoot > 0, and uncertainty.inflation reports bootstrap/formal sigma.
%   "estimate" hands the noise to lsqvce's joint variance-component estimator
%   (Estimate "noise", the law of each axis estimated, AR whitener through
%   lsqvce's option group NoiseEstimation); an lsqvce.Noise law is declared
%   for every axis as given (e.g. lsqvce.Noise.arma(ar, sigma) from
%   timeSeriesPreparation.noise's AR fit). The fit is declared as a
%   lsqvce.TaskDefinition (one system, the axis's commons, day-scoped bias
%   locals, one stream "acc"); a covariance struct of lsqvce 6 is refused
%   (inputNoise). The white default is a
%   decision, not a convenience: the filtered residual is band-limited at
%   0.035 Hz, so a whitening law estimated from it is ill-conditioned above
%   the band, while the spectral bootstrap needs no parametric law at all.
%
%   TEMPERATURE-DEPENDENT SCALE (N-11b; CONCEPT 6.2). With 'ScaleTemperature'
%   naming a column T of 'Regressors', every ESTIMATED scale entry S_ij gains a
%   coefficient S1_ij = dS_ij/dT: the column H((T - T0) a_j), the measured series
%   (linear onto the raw grid, as for the regressors) times the model axis before
%   the filter. T0 is the mean of T over the raw grid of the arc -- over ALL arcs
%   in common mode, where S1 is common: a per-day reference would remove exactly
%   the day-to-day temperature differences that make S1 observable on a
%   thermally controlled instrument (GRACE-FO's TSU span 0.022 C in a day). The
%   calibration's `scale` is S(T0). The columns enter the gate; a VIF above
%   'VifMax' gives the verdict "warn", not a refusal, since S1 then carries the
%   large sigma it deserves. It is refused beside a time-varying scale
%   (unsupportedScaleTemperature), with which it is not separable on one arc.
%
%   EIV BOUND (v3 D4). The model carries the dominant error, so a regression
%   scale is attenuated toward zero by lambda = var(H a_j) / (var(H a_j) +
%   sigma_e^2) (Fuller 1987, sect. 1.1). With the residual variance of axis j,
%   divided by S_jj^2, as an UPPER bound on sigma_e^2, uncertainty.eiv.lambda
%   is a lower bound on the attenuation factor and scaleBiasBound = 1 - lambda
%   the worst-case relative bias of every scale on model axis j. It is a
%   bound, not a correction. var(H a_j) is taken with the bias basis and the
%   regressors projected out (each day's, with several arcs): the part of the
%   column the scale is fitted on. MEASURED (tNgfFitCalibration/
%   fitCalibrationEivPrecision, white model error planted, 12 seeds): the
%   attenuation of S_xx equals the true lambda (0.929) to 6e-4 standard
%   errors. The reported lambda is a lower bound IN EXPECTATION: with an
%   observation noise far below the model error it equals the true lambda
%   up to the sampling error of the variances (one arc read +0.0023 above
%   it); the unprojected variance used until 2026-12-04 sat 0.0004 above on
%   average.
%
% INPUT ARGUMENTS
%   Name  Size  Type                        Units  Description
%   ----  ----  ----                        -----  -----------
%   obs   1xN   timeSeriesPreparation.Arc   m/s^2  Observation, three axes, units m/s2, already
%                                                  through the L1B chain (e.g. ACT1B); its
%                                                  epochs lie on ref's grid
%   ref   1xN   timeSeriesPreparation.Arc   m/s^2  Model accelerations, three axes, units m/s2, on
%                                                  the kernel's raw grid around obs (10 Hz for
%                                                  "ACC"); with 'Kernel' [] on obs's epochs
%
% NAME-VALUE ARGUMENTS
%   Since 4.0.0 the CHOICES among these are options of the target "fitCalibration" (NonGravForces.optionSet):
%   they may be given as name-value pairs, as one struct first after the positional arguments
%   (complete or not), or as a struct with pairs over it; names are exact (case-sensitive, no
%   abbreviation), and every problem of a call is reported in one error (NonGravForces:options:*).
%   NonGravForces.optionSet("fitCalibration", "-doc") prints them. 'Regressors' and 'NoiseLaw' are data.
%   Name               Size  Type    Units  Description
%   ----               ----  ----    -----  -----------
%   Kernel             1x1   string, -      "crn" (default): crnKernel("ACC"); a crnKernel struct
%                            struct         (fields F, fs, Nf, Nh, Tf, preset); or [] for an
%                            or []          unfiltered observation
%   BiasBasis          1x1   string  -      "constant" | "linear" (default) | "hat" | "pspline"
%   BiasKnotSpacing_s  1x1   double  s      Knot spacing of "hat" and "pspline"; default 10800.
%                                           Below the kernel span Tf it warns
%   Scale              1x1   string  -      "diag" (default) | "full"; or a 3x3 logical mask of the
%                      or 3x3 or logical    entries to estimate
%   ScaleBasis         1x1   string  -      "constant" (default) | "linear" | "hat" | "pspline":
%                                           the time dependence of every estimated entry
%   ScaleKnotSpacing_s 1x1   double  s      Knot spacing of a "hat" or "pspline" scale; default
%                                           43200, at least the bias's when both are knotted
%   ScaleMode          1x1   string  -      With several arcs: "common" (default) or "perArc"
%   Regressors         1xN   Arc     -      Measured series, one Arc of K columns (one per obs arc,
%                                           or one covering all), interpolated linearly but never
%                                           across a gap in a series (Calibration.interpolateSeries);
%                                           default none
%   ScaleTemperature   1x1   string  -      Name of one 'Regressors' column the scale depends on
%                                           (N-11b): S(T) = S + S1 (T - T0); default "" (none)
%   Span               1x2   int64   ns     [first last] epoch the bias and scale bases must cover,
%                                           int64 ns past 2000-01-01 12:00:00 GPS (Arc.t,
%                                           referenceSystem 'j2000Nanoseconds');
%                                           default [] = the first and last usable observation epoch.
%                                           Cross-validation passes the WHOLE arc's span, so that a
%                                           B-spline is defined over a held-out block (N-03b)
%   FixCrossTrack      1x1   logical -      Hold S_yy at its a-priori value; default true
%   ScaleApriori       3x3   double  -      Values of the entries not estimated; default eye(3)
%   Quadratic          1x1   logical -      Estimate K2 per axis; default false
%   Noise              1x1   string  -      "white" (default) | "estimate" | "law": the law given
%                                           as 'NoiseLaw'. ('Noise', <lsqvce.Noise> is still taken
%                                           and means "law" with that law.)
%   NoiseLaw           1x1   lsqvce.Noise  -  One law, declared for every axis; with 'Noise' "law"
%                                           or without 'Noise'; default none
%   NBoot              1x1   double  -      Bootstrap replicates, 0 for none, 1 refused; below 20
%                                           it warns (fewReplicates); default 200
%   Seed               1x1   double  -      Bootstrap seed, and under 'Noise' "estimate" the seed of
%                                           lsqvce's trace probes (TraceSeed); default 0
%   VifMax             1x1   double  -      VIF gate for a row with several model columns;
%                                           default 10
%   MinWeightFraction  1x1   double  -      Minimum-data gate of observability; default 0.5
%   Jumps              1xJ   int64   ns     Epochs of steps in the bias (int64 ns past 2000-01-01
%                                           12:00:00 GPS, as Span), one Heaviside column each,
%                                           filtered like the basis; default none
%   Robust             1x1   string  -      lsqvce M-estimation: "none" (default) | "huber" |
%                                           "igg3" | "bisquare"; a single arc's bootstrap refits
%                                           with it, the day bootstrap keeps its final weights
%
% OUTPUT ARGUMENTS
%   Name  Size  Type                            Units  Description
%   ----  ----  ----                            -----  -----------
%   cal   1xN   NonGravForces.app.Calibration   -      One per arc. Convention "observation"; scaleCurve when
%                                                      'ScaleBasis' is not "constant"; covScale and bias
%                                                      cov from the bootstrap when NBoot > 0, else
%                                                      formal (in common mode the per-day bias cov is
%                                                      always formal); covScale NaN in the rows and
%                                                      columns of a held entry; .gates (.vif, .cond,
%                                                      .maxAbsCorr, .weightFraction, .vifMax,
%                                                      .verdict); .uncertainty, below
%   info  1x1   struct                          -      below
%
%   cal.uncertainty, every mode:
%     .sigmaScaleFormal, .sigmaScaleBootstrap (3x3, NaN where held or not bootstrapped),
%     .inflation (3x3, bootstrap / formal), .sigmaQuadratic (3x1 s^2/m, the K2 sigma carried:
%     bootstrap when NBoot > 0, else formal; NaN without 'Quadratic'), .sigmaQuadraticFormal,
%     .sigmaQuadraticBootstrap, .residualRms (1x3 m/s^2), .eiv (.lambda, .scaleBiasBound, .note),
%     .noise, .nBoot, .blockLength (1x3, NaN since the spectral bootstrap of 2026-12-04; kept for
%     saved files, to be dropped at the next MAJOR), .stopReason (1x3, lsqvce's), .bootstrap
%     ("spectral" for one arc with NBoot > 0, "days" in common mode with NBoot > 0, "none" when no
%     bootstrap ran and the covariance is formal)
%   cal.uncertainty, common mode only:
%     .mode "common", .nArcs N, .biasCovariance (says the per-day bias covariance is formal)
%
%   info, one arc:
%     .residual (Arc at obs epochs, NaN where not fitted), .rows (Nx3 logical, the fitted rows),
%     .names (1x3 cell: axis i's column names), .Qxx (1x3 cell: the unit-weight cofactor of axis
%     i in the unscaled parameters, in the order of .names{i}), .results (1x3 cell of
%     lsqvce.Results), .observability (1x3 cell), .prediction (Arc at obs epochs: the fitted
%     observation, fixed scale entries included, at EVERY row whose design is finite, fitted or
%     not; NaN elsewhere). The column order of axis i is
%       b_1..b_P0 jump_1..jump_J  r_<name>..  S_ij (S_ij_1..S_ij_Q per entry for a curve)  dS_ij_dT..  K2_i
%     (bias basis and jumps, regressors, estimated scale entries, temperature coefficients, K2).
%   info, several arcs in common mode:
%     .mode "common", .residual (1xN cell of Arc), .rows (1xN cell), and per axis .names, .Qxx
%     and .results. names{i} = [b_1..b_P, common columns], the common columns in the order
%       S_ij..  K2_i  r_<name>..  dS_ij_dT..
%     -- NOT the single-arc order. Qxx{i} is the cofactor of the COMMON columns only,
%     names{i}(P+1:end) (the biases are pre-eliminated); results{i} is one lsqvce.Results, or
%     for an axis with no common column the 1xN cell of the days' Results.
%   info, perArc mode: .mode "perArc", .arcs (1xN cell of single-arc infos).

% ACCURACY
%   The estimate is lsqvce's QR solve on equilibrated columns: rounding of
%   order cond * eps with cond the equilibrated condition number the gates
%   report. Each filtered column carries the rounding of one Nf-term dot
%   product (crnApply). The formal sigmas assume the declared noise (white:
%   ~16x too small on the CRN-filtered red residual, measured). The single-arc
%   bootstrap sigma, MEASURED as scatter of the estimate over 64 noise seeds /
%   mean bootstrap sigma (syntheticPair, NBoot 100; sampling error +-0.09):
%   S_xx / S_zz 0.98 / 1.14 at 0.25 d and 0.95 / 0.85 at 1 d (red noise, spikes,
%   gap), 1.01 / 1.25 and 1.03 / 0.91 (white noise), 1.15 / 1.26 (white noise
%   with three spikes). Over further independent sets of 96-128 seeds (red
%   noise): 0.89-1.01 / 1.09-1.12 at 0.25 d, 0.95-1.22 / 0.85-1.01 at 1 d,
%   0.97 / 0.99 for the intercept of a linear S(t) at 0.5 d and 1.09 / 0.99
%   for its slope; the set-to-set spread exceeds the nominal +-0.06-0.09 (the
%   S_xx estimate has a kurtosis to 3.4: its information reaches down to the
%   lowest frequencies through the model's slow flux term, where a red
%   spectrum is least well estimated from one arc; one 48-seed set at 1 d read
%   1.44). On a one-orbit arc (perRevolution's windows) it is
%   CONSERVATIVE, 0.61 / 0.79 (sigma up to 1.6x too large: the orbit sits in
%   the lowest bins). The intercept of a linear bias is conservative on red
%   noise (0.59-0.91). The Wald drift test on this covariance holds its size
%   (tNgfFitCalibration/fitCalibrationDriftSizePrecision). The moving-block
%   bootstrap used until 2026-12-04 measured 1.65 / 1.58 at 0.25 d and 0.61 /
%   0.61 at 1 d. The day bootstrap of several arcs measured 1.00 / 1.23
%   (review, 48 seeds x 10 days). The
%   bias is a curve before the filter; Calibration.apply evaluates it
%   unfiltered (its help names that approximation).
%
% ERRORS
%   NonGravForces:fitCalibration:depMissing        lsqvce >= 8.0 (lsqvce.Options' NoiseEstimation) or
%                                                  timeSeriesPreparation is not on the path
%   NonGravForces:fitCalibration:inputNBoot        'NBoot' 1: one replicate has no spread
%   NonGravForces:fitCalibration:inputNoise        'Noise' "law" without 'NoiseLaw', 'NoiseLaw' beside
%                                                  another 'Noise', or a law that is not one
%                                                  lsqvce.Noise (a v6 covariance struct)
%   NonGravForces:options:*                        an option that is unknown (:unknownName), of the
%                                                  wrong class or size (:badType, :badSize), out of
%                                                  range (:badRange) or not admitted (:notAllowed)
%   NonGravForces:fitCalibration:inputArc          obs or ref not a three-axis Arc in m/s2; one obs
%                                                  arc with several refs; several obs arcs with
%                                                  neither one ref nor one per arc, or not in time
%                                                  order, or overlapping
%   NonGravForces:fitCalibration:inputScale        a mask that is neither "diag", "full" nor 3x3,
%                                                  or a non-finite 'ScaleApriori'
%   NonGravForces:fitCalibration:inputGrid         'Kernel' [] and an obs epoch ref does not carry
%   NonGravForces:fitCalibration:inputKernel       a kernel that is neither "crn", a struct nor []
%   NonGravForces:fitCalibration:inputJumps        'Jumps' not int64
%   NonGravForces:fitCalibration:inputScaleBasis   a knotted scale basis finer than the knotted
%                                                  bias basis
%   NonGravForces:fitCalibration:inputSpan         'Span' not an increasing int64 pair
%   NonGravForces:fitCalibration:inputRegressors   'Regressors' not an Arc (or one per arc), a
%                                                  series with fewer than two finite samples, or
%                                                  one with no finite value or no variation on
%                                                  the arc
%   NonGravForces:fitCalibration:unsupportedMultiArc  common mode with a knotted bias, 'Jumps' or a
%                                                  time-varying scale
%   NonGravForces:fitCalibration:inputScaleTemperature  'ScaleTemperature' names no column of
%                                                  'Regressors'
%   NonGravForces:fitCalibration:unsupportedScaleTemperature  'ScaleTemperature' beside a
%                                                  time-varying scale
%   NonGravForces:fitCalibration:numericCollinear  the VIF gate refused a row with several model
%                                                  columns
%   NonGravForces:Calibration:inputBasis           knots the basis refuses
%   timeSeriesPreparation:*                        crnApply, observability, bootstrap
%   lsqvce:*                                       the solve
%
% WARNINGS
%   NonGravForces:fitCalibration:knotsBelowFilterSpan  knot spacing below the kernel span Tf: the
%                                                      filtered basis columns are nearly dependent
%   NonGravForces:fitCalibration:fewArcs               a bootstrap over fewer than 10 days
%   NonGravForces:fitCalibration:fewReplicates         2 to 19 replicates: the sigma is known to
%                                                      worse than 1/sqrt(2 (NBoot - 1)) = 16 %
%   NonGravForces:fitCalibration:jumpOutsideFit        a jump whose step is constant over the fitted
%                                                      rows; it is dropped from the bias
%
% REFERENCES
%   timeSeriesPreparation docs/CONCEPT.md 6.2 (the observation equation, the
%   gates, the EIV bound) and 6.6 (three axes, three problems); the v3 plan
%   (docs/inputs/HANDOVER_AccelCal_v3.md) D4, I.5-3, WP-08, WP-09, WP-13, WP-14;
%   Fuller W. (1987) Measurement Error Models, Wiley, sect. 1.1 (attenuation);
%   Kuensch H. (1989) Ann. Statist. 17:1217 (moving-block bootstrap, the day bootstrap);
%   Dahlhaus R., Janas D. (1996) Ann. Statist. 24:1934 (frequency-domain bootstrap);
%   Kutner M. et al. (2005) Applied Linear Statistical Models, ch. 10 (VIF);
%   Klinger B., Mayer-Guerr T. (2016) Adv. Space Res. 58:1597 (K2 term).
%
% EXAMPLE
%   [obs, ref, truth] = NonGravForces.app.syntheticPair('Days', 0.25, 'Seed', 3);
%   cal = NonGravForces.app.fitCalibration(obs, ref, 'FixCrossTrack', false, 'NBoot', 50);
%   [diag(cal.scale), diag(truth.scale)]
%
% See also NonGravForces.app.Calibration, NonGravForces.app.syntheticPair, lsqvce.fit, timeSeriesPreparation.crnApply.
%
% KEYWORDS calibration accelerometer scale bias estimator lsqvce CRN bootstrap EIV VIF
% Created 2026-10-15 by Claude (Anthropic) for Matthias Weigelt; 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments
    obs (1,:)
    ref (1,:)
end
arguments (Repeating)
    varargin
end
% The CHOICES are options of the target "fitCalibration" (complete, checked, one error for every problem);
% 'Regressors' and 'NoiseLaw' are data. The body below reads them from one struct, as it always did.
names = ["Regressors" "NoiseLaw"];
args = calibrationShorthands("fitCalibration", names, varargin);
[options, dataPairs] = NonGravForces.internal.optionsEntry("fitCalibration", names, args);
data = dataArguments(dataPairs{:});
noiseAssumed = any(options.meta.assumed == "Noise");
options = rmfield(options, 'meta');
options.Regressors = data.Regressors;
if ~isempty(data.NoiseLaw)
    if ~(options.Noise == "law" || noiseAssumed)
        NonGravForces.fail("fitCalibration", "inputNoise", "'NoiseLaw' was given and 'Noise' is ""%s"" -> pass 'Noise', ""law"" (or leave 'Noise' out) with a law, so it is not silently ignored", options.Noise);
    end
    options.Noise = data.NoiseLaw;
elseif options.Noise == "law"
    NonGravForces.fail("fitCalibration", "inputNoise", "'Noise' ""law"" needs the law itself -> pass 'NoiseLaw', lsqvce.Noise.<law>(...)");
end
unit = "fitCalibration";
options = localCheckInputs(obs, ref, options, unit);
if numel(obs) > 1
    [cal, info] = localMultiArc(obs, ref, options, unit);
    return
end
if numel(ref) ~= 1
    NonGravForces.fail(unit, "inputArc", "one observation arc takes one reference arc -> got %d", numel(ref));
end
[mask, S0, K] = localScaleSetup(options, unit);
[bias, spanA, spanB] = localBiasBasis(obs, options, K, unit);
[scaleCurve, Q] = localScaleBasis(options, obs.t(1), spanA, spanB, K);
varying = options.ScaleBasis ~= "constant";
cols = localFilteredColumns(obs, ref, bias, scaleCurve, mask, varying, options.Quadratic, K, unit);
[cols.HB, bias] = localDropFlatJumps(obs, cols.HB, bias);
P = size(cols.HB, 2);
nJ = numel(bias.jumps);
cols.bNames = ["b_" + string(1:P - nJ), "jump_" + string(1:nJ)];
if isempty(K), gridT = obs.t; else, gridT = ref.t; end
[cols.HR, reg] = localRegressors(options.Regressors, gridT, obs.t, K, unit);
Kr = size(cols.HR, 2); cols.rNames = "r_" + reg.names;
[tCol, T0, cols.HT] = localTemperatureColumns(options, reg, mask, varying, obs.t, ref, gridT, cols.at, K, unit);

% --- three problems ----------------------------------------------------------------------
nObs = numel(obs.t);
usable = obs.weights > 0 & ~obs.filled;
est = localEstimates(S0, mask, P, Kr, Q, options.ScaleBasis);
refRow = NonGravForces.app.Calibration.basis(scaleCurve, scaleCurve.tRef);   % the scale basis at tRef
res = nan(nObs, 3); rowsUsed = false(nObs, 3); pred = nan(nObs, 3);
resRms = nan(1, 3); stopReason = strings(1, 3);
info = struct('residual', [], 'names', {cell(1, 3)}, 'rows', [], 'Qxx', {cell(1, 3)}, ...
    'results', {cell(1, 3)}, 'observability', {cell(1, 3)});
gates = localEmptyGates(options.VifMax);
for i = 1:3
    [X, names, yRed, ok, nModel, nTemp] = localAxisDesign(i, cols, mask, S0, obs.obs(:, i), usable, varying, Q, tCol, options.Quadratic);
    rowsUsed(:, i) = ok;

    % gate: identifiability before the fit (timeSeriesPreparation's metrics)
    Xg = X; Xg(~ok, :) = NaN;
    rep = timeSeriesPreparation.observability(localArc(obs.t, obs.obs(:, i), "y"), Xg, Names = names, MinWeightFraction = options.MinWeightFraction);
    info.observability{i} = rep;
    gates = localGateRecord(gates, i, rep, P + Kr + (1:nModel), P + Kr + nModel + (1:nTemp), nnz(mask(i, :)), options.VifMax, unit, ...
        ": the shear is not separable on this arc -> use 'Scale' ""diag"" or a longer arc");

    % the solve: lsqvce.fit, kind A, one arc per contiguous run
    [x, Qxx, Cxx, R] = localSolve(X, yRed, ok, obs.t, options.Noise, options.Robust, options.Seed);
    info.results{i} = R; info.Qxx{i} = Qxx; info.names{i} = names;
    stopReason(i) = string(R.stopReason);
    v = nan(nObs, 1); v(ok) = yRed(ok) - X(ok, :) * x;
    % the fitted observation wherever the design is defined, held-out rows included (N-03b)
    rp = all(isfinite(X), 2);
    held = find(~mask(i, :));
    pred(rp, i) = X(rp, :) * x + cols.Ha(rp, held) * S0(i, held).';
    res(:, i) = v;
    resRms(i) = sqrt(mean(v(ok).^2));
    if options.NBoot > 0
        % The spectral (phase-randomised residual) bootstrap, fixed design: see localSpectralBootstrap.
        reps = localSpectralBootstrap(X, x, v, ok, options.Robust, options.NBoot, options.Seed, i);
        rows = all(isfinite(reps), 2);
        Cuse = cov(reps(rows, :));
    else
        Cuse = Cxx;
    end
    est = localUnpackAxis(est, i, x, Cuse, Cxx, mask, P, Kr, Q, refRow, varying, tCol, options);
end

% --- the EIV bound per model axis --------------------------------------------------------
% The model column's variance is taken with the bias basis and the regressors projected out, the part
% the scale is fitted on (review S-04: the raw var(H a_j) also counted the slow trend the bias absorbs,
% and the reported lambda exceeded the true attenuation by 0.002 on a planted model error).
lambda = nan(1, 3);
for j = 1:3
    ok = rowsUsed(:, j);
    Z = [cols.HB(ok, :), cols.HR(ok, :)]; a = cols.Ha(ok, j);
    lambda(j) = localEivLambda(a - Z * (Z \ a), res(ok, j), est.scale(j, j));
end

bias.coef = est.coefB; bias.cov = est.covB;
uncertainty = localUncertainty(est, resRms, lambda, stopReason, options);
uncertainty.bootstrap = "none";
if options.NBoot > 0, uncertainty.bootstrap = "spectral"; end
prov = NonGravForces.provenance("app.fitCalibration", 'Options', localHashable(options), ...
    'Note', "obs " + obs.product + ", ref " + ref.product + ", kernel " + localKernelName(K));
scaleCurve.coef = est.coefS; scaleCurve.cov = est.covS;
if ~varying, scaleCurve = struct('basis', "constant", 't0', int64(0), 'knots', int64([]), 'tRef', int64(0), 'coef', zeros(9, 0), 'cov', {cell(1, 9)}); end
reg.coef = est.regCoef; reg.cov = est.regCov;
if Kr == 0, reg = []; end
st = localScaleTemperature(options, tCol, T0, est.coefT, est.covT);
cal = NonGravForces.app.Calibration(struct('scale', est.scale, 'scaleCurve', scaleCurve, 'covScale', est.covScale, 'bias', bias, 'regressors', reg, ...
    'scaleTemperature', st, 'quadratic', est.k2, 'uncertainty', uncertainty, 'gates', gates, 'convention', "observation", 'provenance', prov));
info.residual = obs.derive(obs.t, res, "NonGravForces.app.fitCalibration", struct('basis', options.BiasBasis));
info.rows = rowsUsed;
info.prediction = obs.derive(obs.t, pred, "NonGravForces.app.fitCalibration.prediction", struct('basis', options.BiasBasis));
end

% ========================================================================================= checks
function options = localCheckInputs(obs, ref, options, unit)
%LOCALCHECKINPUTS The checks every mode shares: dependencies, 'Noise', 'NBoot', the Arc types.
% lsqvce 8.0 is probed by what it introduced: Options' group NoiseEstimation (7.x called it Noise, and
% lsqvce.TaskDefinition alone resolves on 7.x too, so probing it would pass a version this unit refuses).
if isempty(which('lsqvce.Options.noiseEstimationDefaults')) || isempty(which('timeSeriesPreparation.crnApply'))
    NonGravForces.fail(unit, "depMissing", "the estimate goes through lsqvce.fit on a lsqvce.TaskDefinition with lsqvce 8's Options (lsqvce >= 8.0) and the filter through timeSeriesPreparation.crnApply -> run setup_lsqvce (8.0 or later) and setup_timeSeriesPreparation");
end
if ~(isa(options.Noise, 'lsqvce.Noise') && isscalar(options.Noise)) && ...
        ~((isstring(options.Noise) || ischar(options.Noise)) && any(string(options.Noise) == ["white" "estimate"]))
    NonGravForces.fail(unit, "inputNoise", "'Noise' must be ""white"", ""estimate"" or one lsqvce.Noise law -> got a %s (a v6 covariance struct is now lsqvce.Noise.<law>(...), e.g. lsqvce.Noise.arma([1 -0.5], 1))", class(options.Noise));
end
if ~isa(options.Noise, 'lsqvce.Noise'), options.Noise = string(options.Noise); end
% A sigma from B replicates has a relative sampling error of about 1/sqrt(2 (B - 1)): one replicate has
% no spread at all, and below 20 the error exceeds 16 %.
if options.NBoot == 1
    NonGravForces.fail(unit, "inputNBoot", "'NBoot' 1 gives one replicate and no spread to estimate a sigma from -> pass 0 (formal sigmas) or at least 2 (20 or more for a sigma to within 16 %%)");
end
if options.NBoot > 0 && options.NBoot < 20
    warning("NonGravForces:fitCalibration:fewReplicates", "%d bootstrap replicates estimate a sigma to about %.0f %% (1/sqrt(2 (NBoot - 1))) -> read it as indicative, or use 'NBoot' 20 or more (default 200)", ...
        options.NBoot, 100 / sqrt(2 * (options.NBoot - 1)));
end
if ~isa(obs, 'timeSeriesPreparation.Arc') || ~isa(ref, 'timeSeriesPreparation.Arc')
    NonGravForces.fail(unit, "inputArc", "obs and ref must be timeSeriesPreparation.Arc objects with three acceleration columns in m/s2 -> got a %s and a %s", class(obs), class(ref));
end
for arc = [obs, ref]
    if size(arc.obs, 2) ~= 3 || any(arc.units ~= "m/s2")
        NonGravForces.fail(unit, "inputArc", "obs and ref must each have three acceleration columns in m/s2 -> got %d columns in %s", size(arc.obs, 2), strjoin(arc.units, ", "));
    end
end
end

function [mask, S0, K] = localScaleSetup(options, unit)
%LOCALSCALESETUP The estimated entries of S (mask), their a priori values S0 and the kernel; both modes.
mask = localMask(options.Scale, unit);
if options.FixCrossTrack, mask(2, 2) = false; end
S0 = options.ScaleApriori;
if ~all(isfinite(S0(:)))
    NonGravForces.fail(unit, "inputScale", "'ScaleApriori' must be finite -> it supplies every entry not estimated");
end
K = localKernel(options.Kernel, unit);
end

% ========================================================================================= bases
function [bias, spanA, spanB] = localBiasBasis(obs, options, K, unit)
%LOCALBIASBASIS The bias struct of one arc (basis, t0, knots, jumps) and the span [spanA spanB] it covers.
% The knots span the USABLE epochs, the first and the last observation epoch that carries a finite
% value (B-splines: widened by half a kernel, below). Spanning the whole arc instead put a hat or a
% B-spline whose support lies outside every fitted window, a zero column the solve rightly refused;
% spanning less would leave the curve undefined where a window looks.
t1 = obs.t(1);
live = find(obs.weights > 0 & ~obs.filled & any(isfinite(obs.obs), 2));
if isempty(live), live = 1:numel(obs.t); end
tA = obs.t(live(1)); tB = obs.t(live(end));
if ~isempty(options.Span)
    if ~isa(options.Span, 'int64') || numel(options.Span) ~= 2 || options.Span(2) <= options.Span(1)
        NonGravForces.fail(unit, "inputSpan", "'Span' must be an increasing int64 pair [first last] of ns past 2000-01-01 12:00:00 GPS -> got %s %s", class(options.Span), mat2str(size(options.Span)));
    end
    tA = options.Span(1); tB = options.Span(2);
end
spanA = tA; spanB = tB;                            % the span itself, before any widening
knotted = ["hat" "pspline"];
if ismember(options.ScaleBasis, knotted) && ismember(options.BiasBasis, knotted) && options.ScaleKnotSpacing_s < options.BiasKnotSpacing_s
    NonGravForces.fail(unit, "inputScaleBasis", "a scale knot spacing of %g s is finer than the bias's %g s: a scale that varies faster than the bias is not separable from it -> raise 'ScaleKnotSpacing_s' to at least 'BiasKnotSpacing_s'", ...
        options.ScaleKnotSpacing_s, options.BiasKnotSpacing_s);
end
if ~isempty(K) && options.BiasBasis == "pspline"
    % B-splines are a partition of unity only between knot 4 and knot end-3, so their span is
    % widened to every raw sample a window reads. Hats are not widened: their linear extension
    % beyond the end knots is still a partition of unity, and a hat centred outside the usable
    % epochs would be seen by a window's edge taps alone.
    half = int64(K.Nh) * int64(round(1e9 / K.fs));
    tA = tA - half; tB = tB + half;
end
if ~isa(options.Jumps, 'int64')
    NonGravForces.fail(unit, "inputJumps", "'Jumps' must be int64 ns past 2000-01-01 12:00:00 GPS, as timeSeriesPreparation.Arc stores time -> got %s", class(options.Jumps));
end
jumps = unique(options.Jumps(:)');                 % sorted, each once
bias = struct('basis', options.BiasBasis, 't0', t1, 'knots', int64([]), 'jumps', jumps, 'coef', [], 'cov', {{[], [], []}});
hBias = int64(round(options.BiasKnotSpacing_s * 1e9));
switch options.BiasBasis
    case "hat"
        bias.knots = tA + int64(0:ceil(double(tB - tA) / double(hBias))) * hBias;
    case "pspline"
        bias.knots = tA + int64(-3:ceil(double(tB - tA) / double(hBias)) + 3) * hBias;
end
if ismember(options.BiasBasis, knotted) && ~isempty(K) && options.BiasKnotSpacing_s < K.Tf
    warning("NonGravForces:fitCalibration:knotsBelowFilterSpan", ...
        "knot spacing %g s is below the kernel span %g s: the filtered basis columns are nearly dependent -> raise 'BiasKnotSpacing_s'", options.BiasKnotSpacing_s, K.Tf);
end
end

function [scaleCurve, Q] = localScaleBasis(options, t1, spanA, spanB, K)
%LOCALSCALEBASIS The scale-curve struct (N-03a), built like the bias on the same span; Q its basis size.
scaleCurve = struct('basis', options.ScaleBasis, 't0', t1, 'knots', int64([]), 'tRef', spanA + (spanB - spanA) / 2);
hScale = int64(round(options.ScaleKnotSpacing_s * 1e9));
switch options.ScaleBasis
    case "hat"
        scaleCurve.knots = spanA + int64(0:ceil(double(spanB - spanA) / double(hScale))) * hScale;
    case "pspline"
        sA = spanA; sB = spanB;
        if ~isempty(K)
            sA = sA - int64(K.Nh) * int64(round(1e9 / K.fs)); sB = sB + int64(K.Nh) * int64(round(1e9 / K.fs));
        end
        scaleCurve.knots = sA + int64(-3:ceil(double(sB - sA) / double(hScale)) + 3) * hScale;
end
Q = size(NonGravForces.app.Calibration.basis(scaleCurve, t1), 2);    % 1 for a constant scale
end

% ========================================================================================= columns
function cols = localFilteredColumns(obs, ref, bias, scaleCurve, mask, varying, quadratic, K, unit)
%LOCALFILTEREDCOLUMNS The filtered design columns of one arc at the observation epochs.
%   .Ha the model, .HB the bias basis, .Hq the K2 regressor H(a.^2), .HaS{j} = H(B_s .* a_j) for a
%   time-varying scale; .at the rows of ref at obs's epochs when there is no kernel.
at = [];
if isempty(K)
    [found, at] = ismember(obs.t, ref.t);
    if ~all(found)
        NonGravForces.fail(unit, "inputGrid", "with 'Kernel' [] every observation epoch must be a model epoch -> %d of %d are not", nnz(~found), numel(found));
    end
    Ha = ref.obs(at, :);
    HB = NonGravForces.app.Calibration.basis(bias, obs.t);
    Hq = ref.obs(at, :).^2;
else
    Ha = timeSeriesPreparation.crnApply(ref, K, OutputEpochs = obs.t).obs;
    Braw = NonGravForces.app.Calibration.basis(bias, ref.t);
    HB = timeSeriesPreparation.crnApply(localArc(ref.t, Braw, "b"), K, OutputEpochs = obs.t).obs;
    Hq = [];
    if quadratic
        Hq = timeSeriesPreparation.crnApply(localArc(ref.t, ref.obs.^2, "q"), K, OutputEpochs = obs.t).obs;
    end
end
% The scale-curve columns H(B_s,q .* a_j), one block of Q per model axis an entry needs.
HaS = cell(1, 3);
if varying
    for j = find(any(mask, 1))
        if isempty(K)
            HaS{j} = NonGravForces.app.Calibration.basis(scaleCurve, obs.t) .* ref.obs(at, j);
        else
            Braw = NonGravForces.app.Calibration.basis(scaleCurve, ref.t) .* ref.obs(:, j);
            HaS{j} = timeSeriesPreparation.crnApply(localArc(ref.t, Braw, "s"), K, OutputEpochs = obs.t).obs;
        end
    end
end
cols = struct('Ha', Ha, 'HB', HB, 'Hq', Hq, 'HaS', {HaS}, 'at', at);
end

function [HB, bias] = localDropFlatJumps(obs, HB, bias)
%LOCALDROPFLATJUMPS Drop the jump columns whose filtered step is constant over the usable rows.
% A jump whose filtered step is the same on every usable row -- all of them before it (0) or all
% after it (the DC gain, bitwise: one dot product of the same taps with ones) -- is the constant
% column again, or nothing. It cannot be estimated and would make the design singular, so it is
% dropped and said so, never fitted as noise.
jumps = bias.jumps;
if isempty(jumps), return, end
anyRow = obs.weights > 0 & ~obs.filled & any(isfinite(obs.obs), 2) & all(isfinite(HB), 2);
nB = size(HB, 2) - numel(jumps);
keep = true(1, numel(jumps));
for k = 1:numel(jumps)
    v = HB(anyRow, nB + k);
    keep(k) = ~isempty(v) && any(v ~= v(1));
end
if ~all(keep)
    warning("NonGravForces:fitCalibration:jumpOutsideFit", ...
        "%d of %d jumps lie outside the fitted rows (their step is constant there) and are not estimated -> nothing to do unless a jump inside the arc was expected", ...
        nnz(~keep), numel(keep));
    bias.jumps = jumps(keep);
    HB = HB(:, [true(1, nB), keep]);
end
end

function [tCol, T0, HT] = localTemperatureColumns(options, reg, mask, varying, obsT, ref, gridT, at, K, unit)
%LOCALTEMPERATURECOLUMNS The temperature-dependent scale (N-11b) on one arc: one column H((T - T0) a_j)
% per model axis an entry needs; tCol is the 'Regressors' column of T (0: none), T0 its raw-grid mean.
[tCol, T0] = localTemperatureColumn(options, reg, unit);
HT = cell(1, 3);
if tCol == 0, return, end
if varying
    NonGravForces.fail(unit, "unsupportedScaleTemperature", "a scale that depends on time and on temperature is not separable on one arc -> use 'ScaleBasis' ""constant"" with 'ScaleTemperature'");
end
Zt = NonGravForces.app.Calibration.interpolateSeries(options.Regressors, tCol, gridT) - T0;
for j = find(any(mask, 1))
    if isempty(K)
        HT{j} = Zt .* ref.obs(at, j);
    else
        HT{j} = timeSeriesPreparation.crnApply(localArc(ref.t, Zt .* ref.obs(:, j), "t"), K, OutputEpochs = obsT).obs;
    end
end
end

function [tCol, T0] = localTemperatureColumn(options, reg, unit)
%LOCALTEMPERATURECOLUMN The 'Regressors' column 'ScaleTemperature' names (0: none) and its raw-grid mean.
tCol = 0; T0 = NaN;
if options.ScaleTemperature == "", return, end
[found, tCol] = ismember(options.ScaleTemperature, reg.names);
if ~found
    NonGravForces.fail(unit, "inputScaleTemperature", "'ScaleTemperature' names %s, which is not a column of 'Regressors' (%s) -> pass the temperature series in 'Regressors' too", ...
        options.ScaleTemperature, strjoin(reg.names, ", "));
end
T0 = reg.mean(tCol);
end

function st = localScaleTemperature(options, tCol, T0, coefT, covT)
%LOCALSCALETEMPERATURE The Calibration's scaleTemperature struct ("" name when not estimated).
st = struct('name', "", 'units', "", 'reference', NaN, 'coef', zeros(3), 'cov', nan(9));
if tCol == 0, return, end
units = "-";
R = options.Regressors(1);
if numel(R.units) >= tCol, units = string(R.units(tCol)); end
st = struct('name', options.ScaleTemperature, 'units', units, 'reference', T0, 'coef', coefT, 'cov', covT);
end

function [HR, reg] = localRegressors(R, gridT, outT, K, unit)
%LOCALREGRESSORS The measured series on the raw grid, demeaned, filtered like the bias (N-11a).
reg = struct('names', strings(1, 0), 'units', strings(1, 0), 'mean', zeros(1, 0), 'coef', zeros(3, 0), 'cov', {cell(1, 3)});
HR = zeros(numel(outT), 0);
if isempty(R), return, end
if ~isa(R, 'timeSeriesPreparation.Arc') || ~isscalar(R)
    NonGravForces.fail(unit, "inputRegressors", "'Regressors' must be a timeSeriesPreparation.Arc of measured series -> got a %s", class(R));
end
Kr = numel(R.names);
for k = 1:Kr
    if nnz(isfinite(R.obs(:, k))) < 2
        % One sample defines no line: refused here, before interpolateSeries, whose interpolant would
        % raise a foreign MATLAB identifier.
        NonGravForces.fail(unit, "inputRegressors", "regressor %s has %d finite sample(s); its linear interpolation needs two -> remove it from 'Regressors' or pass more samples", ...
            string(R.names(k)), nnz(isfinite(R.obs(:, k))));
    end
end
Z = NonGravForces.app.Calibration.interpolateSeries(R, 1:Kr, gridT);
for k = 1:Kr
    z = Z(isfinite(Z(:, k)), k);
    if isempty(z) || all(z == z(1))
        NonGravForces.fail(unit, "inputRegressors", "regressor %s has no finite value or no variation over the arc -> remove it from 'Regressors'", R.names(k));
    end
end
m = mean(Z, 1, "omitnan");
Zc = Z - m;
if isempty(K)
    HR = Zc;
else
    HR = timeSeriesPreparation.crnApply(localArc(gridT, Zc, "r"), K, OutputEpochs = outT).obs;
end
reg.names = reshape(string(R.names), 1, []); reg.units = reshape(string(R.units), 1, []); reg.mean = m;
reg.coef = zeros(3, Kr);
end

% ========================================================================================= one axis
function [X, names, yRed, ok, nModel, nTemp] = localAxisDesign(i, cols, mask, S0, yObs, usable, varying, Q, tCol, quadratic)
%LOCALAXISDESIGN Axis i of one arc: the design X in the order [bias, regressors, scale, dS/dT, K2],
% its column names, the observation with the held entries moved over (yRed), the rows to fit, the
% number of scale columns and of temperature columns.
%   K2 is demeaned over the fitted rows (its mean goes into the bias).
axisNames = ["x" "y" "z"];
est = find(mask(i, :)); held = find(~mask(i, :));
if varying
    Xs = [cols.HaS{est}];
    sNames = reshape(("S_" + axisNames(i) + axisNames(est)) + "_" + string((1:Q)'), 1, []);
else
    Xs = cols.Ha(:, est);
    sNames = "S_" + axisNames(i) + axisNames(est);
end
Xt = zeros(numel(yObs), 0); tNames = strings(1, 0);
if tCol > 0
    Xt = [cols.HT{est}]; tNames = "dS_" + axisNames(i) + axisNames(est) + "_dT";
end
if quadratic
    X = [cols.HB, cols.HR, Xs, Xt, cols.Hq(:, i)];
    names = [cols.bNames, cols.rNames, sNames, tNames, "K2_" + axisNames(i)];
else
    X = [cols.HB, cols.HR, Xs, Xt];
    names = [cols.bNames, cols.rNames, sNames, tNames];
end
yRed = yObs - cols.Ha(:, held) * S0(i, held).';
ok = usable & isfinite(yRed) & all(isfinite(X), 2);
if quadratic
    X(:, end) = X(:, end) - mean(X(ok, end));
end
nModel = numel(est) * Q; nTemp = numel(tNames);
end

function gates = localGateRecord(gates, i, rep, modelIdx, tempIdx, nEst, vifMax, unit, remedy)
%LOCALGATERECORD Record axis i's observability report and its verdict; refuse a non-separable shear.
%   modelIdx and tempIdx are the rows of rep.vif of the scale and of the dS/dT columns. A row that
%   estimates several model columns is refused above vifMax; one column above it, or a dS/dT column,
%   gives "warn". remedy ends the refusal's message.
axisNames = ["x" "y" "z"];
gates.vif{i} = rep.vif(:, 1).'; gates.cond(i) = rep.cond(1);
gates.maxAbsCorr(i) = rep.maxAbsCorr(1); gates.weightFraction(i) = rep.weightFraction(1);
modelVif = rep.vif(modelIdx, 1);
if nEst > 1 && any(~(modelVif <= vifMax))
    NonGravForces.fail(unit, "numericCollinear", "axis %s estimates %d model columns and their VIF reaches %.3g > %g" + remedy, ...
        axisNames(i), nEst, max(modelVif), vifMax);
end
gates.verdict(i) = "pass";
if any(~(modelVif <= vifMax)), gates.verdict(i) = "warn"; end
tVif = rep.vif(tempIdx, 1);
if any(~(tVif <= vifMax)), gates.verdict(i) = "warn"; end
end

function gates = localEmptyGates(vifMax)
%LOCALEMPTYGATES The gates struct before any axis is judged.
gates = struct('vif', {cell(1, 3)}, 'cond', nan(1, 3), 'maxAbsCorr', nan(1, 3), ...
    'weightFraction', nan(1, 3), 'vifMax', vifMax, 'verdict', strings(1, 3));
end

function est = localEstimates(S0, mask, P, Kr, Q, scaleBasis)
%LOCALESTIMATES The estimates before any axis is solved: every held entry at its a priori.
% covScale: NaN in the rows and columns of an entry held at its a priori (review N-010: it was 0, a
% held entry read as known exactly); 0 between estimated entries of different axes, which are three
% independent problems; each axis's block filled later.
covScale = nan(9); covScale(mask(:), mask(:)) = 0;
% The scale-curve coefficients of a constant scale: equal coefficients for a partition-of-unity basis
% ("constant", "hat", "pspline"), the intercept and a zero slope for "linear".
constRow = ones(1, Q); if scaleBasis == "linear", constRow = [1 0]; end
est = struct('scale', S0, 'covScale', covScale, 'coefB', zeros(3, P), 'covB', {cell(1, 3)}, ...
    'coefS', S0(:) * constRow, 'covS', {cell(1, 9)}, 'regCoef', zeros(3, Kr), 'regCov', {cell(1, 3)}, ...
    'coefT', zeros(3), 'covT', nan(9), 'k2', nan(3, 1), 'sigQF', nan(3, 1), 'sigQB', nan(3, 1), ...
    'sigF', nan(3), 'sigB', nan(3));
end

function est = localUnpackAxis(est, i, x, Cuse, Cxx, mask, P, Kr, Q, refRow, varying, tCol, options)
%LOCALUNPACKAXIS Axis i's solution x (order of localAxisDesign) into the estimates; Cuse the covariance
% carried (bootstrap or formal), Cxx the formal one.
e = find(mask(i, :));
est.coefB(i, :) = x(1:P).';
est.covB{i} = Cuse(1:P, 1:P);
est.regCoef(i, :) = reshape(x(P + (1:Kr)), 1, []); est.regCov{i} = Cuse(P + (1:Kr), P + (1:Kr));
sIdx = P + Kr + (1:numel(e) * Q);
lin = (e - 1) * 3 + i;                           % positions of S(i, e) in S(:)
% J maps the curve coefficients of row i to S(i, e) at tRef; for a constant scale it is the identity.
J = kron(eye(numel(e)), refRow);
% x(sIdx) is forced to a column: x is a SCALAR when the bias is "constant" and the axis estimates
% no scale (S_yy held), and a scalar indexed by an empty index is 1x0, not 0x1 (found by N-03b).
est.scale(i, e) = (J * reshape(x(sIdx), [], 1)).';
est.covScale(lin, lin) = J * Cuse(sIdx, sIdx) * J.';
est.sigF(i, e) = sqrt(diag(J * Cxx(sIdx, sIdx) * J.')).';
if options.NBoot > 0, est.sigB(i, e) = sqrt(diag(J * Cuse(sIdx, sIdx) * J.')).'; end
if varying
    for k = 1:numel(e)
        q = sIdx((k - 1) * Q + (1:Q));
        est.coefS(lin(k), :) = x(q).';
        est.covS{lin(k)} = Cuse(q, q);
    end
end
if tCol > 0
    tIdx = P + Kr + numel(e) * Q + (1:numel(e));
    est.coefT(i, e) = reshape(x(tIdx), 1, []);
    est.covT(lin, lin) = Cuse(tIdx, tIdx);
end
if options.Quadratic
    est.k2(i) = x(end);
    est.sigQF(i) = sqrt(Cxx(end, end));                       % review N-012: K2 carries its sigma
    if options.NBoot > 0, est.sigQB(i) = sqrt(Cuse(end, end)); end
end
end

function lambda = localEivLambda(hProj, v, sjj)
%LOCALEIVLAMBDA The EIV attenuation bound of one model axis: hProj the model column with the bias (and
% regressors) projected out, v the residual of the axis, sjj its scale.
vs = sum(hProj.^2) / (numel(hProj) - 1);
lambda = vs / (vs + var(v) / sjj^2);
end

function u = localUncertainty(est, resRms, lambda, stopReason, options)
%LOCALUNCERTAINTY The uncertainty struct both modes share; each mode appends its own fields after it.
sigQ = est.sigQF; if options.NBoot > 0, sigQ = est.sigQB; end
u = struct('sigmaScaleFormal', est.sigF, 'sigmaScaleBootstrap', est.sigB, 'inflation', est.sigB ./ est.sigF, ...
    'sigmaQuadratic', sigQ, 'sigmaQuadraticFormal', est.sigQF, 'sigmaQuadraticBootstrap', est.sigQB, ...
    'residualRms', resRms, 'eiv', struct('lambda', lambda, 'scaleBiasBound', 1 - lambda, ...
    'note', "lower bound on the attenuation factor, from the residual variance as an upper bound on the model error; a bound, not a correction"), ...
    'noise', localNoiseName(options.Noise), 'nBoot', options.NBoot, 'blockLength', nan(1, 3), 'stopReason', stopReason);
end

% ========================================================================================= many arcs
function [cal, info] = localMultiArc(obs, ref, options, unit)
%LOCALMULTIARC Several arcs: N independent fits, or one common scale with per-day local biases (N-09).
N = numel(obs);
refs = localRefsPerArc(obs, ref, unit);
if options.ScaleMode == "perArc"
    [cal, info] = localPerArc(obs, refs, options);
    return
end
if ~ismember(options.BiasBasis, ["constant" "linear"]) || ~isempty(options.Jumps) || options.ScaleBasis ~= "constant"
    NonGravForces.fail(unit, "unsupportedMultiArc", "a common scale over several arcs takes a ""constant"" or ""linear"" bias per day, a constant scale and no 'Jumps' -> use 'ScaleMode' ""perArc"" for anything else");
end
[mask, S0, K] = localScaleSetup(options, unit);
if options.NBoot > 0 && N < 10
    warning("NonGravForces:fitCalibration:fewArcs", "a bootstrap over %d days estimates the common scale's spread from %d independent draws -> read its sigma as indicative, or use 10 days or more", N, N);
end
if ~(isempty(options.Regressors) || isscalar(options.Regressors) || numel(options.Regressors) == N)
    NonGravForces.fail(unit, "inputRegressors", "'Regressors' must be one Arc covering every arc or one per arc -> got %d for %d", numel(options.Regressors), N);
end
dayCols = localDayColumns(obs, refs, options, K, unit);
[tCol, T0, HT] = localDayTemperature(options, dayCols(1).reg, obs, refs, mask, K, unit);
Kr = size(dayCols(1).HR, 2); rNames = "r_" + dayCols(1).reg.names;
P = size(dayCols(1).HB, 2);
bNames = "b_" + string(1:P);

% --- three problems, each one joint system -----------------------------------------------------
est = localEstimates(S0, mask, P, Kr, 1, "constant");    % as the single arc; the biases are per day
coefB = cell(1, N); covB = cell(1, N);
for k = 1:N, coefB{k} = zeros(3, P); covB{k} = {[], [], []}; end
resRms = nan(1, 3); stopReason = strings(1, 3);
gates = localEmptyGates(options.VifMax);
res = cell(1, N); rowsUsed = cell(1, N);
for k = 1:N, res{k} = nan(numel(dayCols(k).t), 3); rowsUsed{k} = false(numel(dayCols(k).t), 3); end
names = cell(1, 3); results = cell(1, 3); Qxx = cell(1, 3);
axisNames = ["x" "y" "z"];
booted = false;
for i = 1:3
    [A, B, yDays, ok, tS, sNames] = localJointAxisDesign(i, dayCols, HT, mask, S0, options.Quadratic, tCol, rNames);
    for k = 1:N, rowsUsed{k}(:, i) = ok{k}; end
    names{i} = [bNames, sNames];
    gates = localJointGate(gates, i, A, B, yDays, ok, dayCols, sNames, nnz(mask(i, :)), tCol, options, unit);

    % the joint solve, and the bootstrap over days on its per-day reduced contributions
    [x, y, Cxx, Cyy, Rr, Qc, equil] = localJoint(A, B, yDays, ok, tS, options.Noise, options.Robust, options.Seed);
    results{i} = Rr; Qxx{i} = Qc; stopReason(i) = localStopReason(Rr);
    for k = 1:N
        v = nan(numel(yDays{k}), 1);
        v(ok{k}) = yDays{k}(ok{k}) - A{k}(ok{k}, :) * x - B{k}(ok{k}, :) * y(:, k);
        res{k}(:, i) = v;
        coefB{k}(i, :) = y(:, k).';
        covB{k}{i} = Cyy{k};
    end
    allv = cell2mat(cellfun(@(r) r(:, i), res, 'UniformOutput', false)');
    resRms(i) = sqrt(mean(allv(isfinite(allv)).^2));
    if options.NBoot > 0 && (nnz(mask(i, :)) > 0 || options.Quadratic || Kr > 0)
        Cuse = localDayBootstrap(Rr, N, equil, options, axisNames(i));
        booted = true;
    else
        Cuse = Cxx;
    end
    est = localUnpackJointAxis(est, i, x, Cuse, Cxx, mask, Kr, tCol, options);
end

lambda = localJointEiv(dayCols, rowsUsed, res, est.scale);
uncertainty = localUncertainty(est, resRms, lambda, stopReason, options);
uncertainty.mode = "common"; uncertainty.nArcs = N;
uncertainty.bootstrap = "none";
if booted, uncertainty.bootstrap = "days"; end
uncertainty.biasCovariance = "formal (lsqvce local covariance), not bootstrap";
cal = localCommonCalibrations(dayCols, obs, refs, est, coefB, covB, uncertainty, gates, options, tCol, T0, K);
infoRes = cell(1, N);
for k = 1:N
    infoRes{k} = obs(k).derive(obs(k).t, res{k}, "NonGravForces.app.fitCalibration", struct('basis', options.BiasBasis, 'arc', k));
end
info = struct('mode', "common", 'residual', {infoRes}, 'rows', {rowsUsed}, 'names', {names}, ...
    'Qxx', {Qxx}, 'results', {results});
end

function refs = localRefsPerArc(obs, ref, unit)
%LOCALREFSPERARC One reference per observation arc; the arcs in time order, not overlapping.
N = numel(obs);
if isscalar(ref), refs = repmat(ref, 1, N);
elseif numel(ref) == N, refs = ref;
else
    NonGravForces.fail(unit, "inputArc", "ref must be one arc covering every observation arc, or one per arc -> got %d for %d", numel(ref), N);
end
for k = 2:N
    if obs(k).t(1) <= obs(k - 1).t(end)
        NonGravForces.fail(unit, "inputArc", "the observation arcs must be in time order and must not overlap -> arc %d starts before arc %d ends", k, k - 1);
    end
end
end

function lambda = localJointEiv(dayCols, rowsUsed, res, scale)
%LOCALJOINTEIV The EIV bound per model axis over every fitted row of every day, each day's bias
% (and regressors) projected out of the model column.
lambda = nan(1, 3);
for j = 1:3
    hProj = []; v = [];
    for k = 1:numel(dayCols)
        r = rowsUsed{k}(:, j);
        Z = [dayCols(k).HB(r, :), dayCols(k).HR(r, :)]; a = dayCols(k).Ha(r, j);
        hProj = [hProj; a - Z * (Z \ a)]; %#ok<AGROW>
        v = [v; res{k}(r, j)]; %#ok<AGROW>
    end
    lambda(j) = localEivLambda(hProj, v, scale(j, j));
end
end

function [cal, info] = localPerArc(obs, refs, options)
%LOCALPERARC 'ScaleMode' "perArc": N independent single-arc fits, arc k with seed Seed + k - 1.
N = numel(obs);
c = cell(1, N); infos = cell(1, N);
for k = 1:N
    o = rmfield(options, 'ScaleMode'); o.Seed = options.Seed + k - 1;
    if numel(options.Regressors) == N, o.Regressors = options.Regressors(k); end
    nv = namedargs2cell(o);
    [c{k}, infos{k}] = NonGravForces.app.fitCalibration(obs(k), refs(k), nv{:});
end
cal = [c{:}];
info = struct('mode', "perArc", 'arcs', {infos});
end

function dayCols = localDayColumns(obs, refs, options, K, unit)
%LOCALDAYCOLUMNS Per day: the filtered columns at the observation epochs, as the single-arc path builds
% them (.t .y .usable .Ha .HB .Hq .bias .HR .reg).
N = numel(obs);
dayCols = struct('t', cell(1, N), 'y', [], 'usable', [], 'Ha', [], 'HB', [], 'Hq', [], 'bias', [], 'HR', [], 'reg', []);
for k = 1:N
    o = obs(k); r = refs(k);
    b = struct('basis', options.BiasBasis, 't0', o.t(1), 'knots', int64([]), 'jumps', zeros(1, 0, 'int64'), 'coef', [], 'cov', {{[], [], []}});
    if isempty(K)
        [found, at] = ismember(o.t, r.t);
        if ~all(found)
            NonGravForces.fail(unit, "inputGrid", "with 'Kernel' [] every observation epoch must be a model epoch -> arc %d: %d of %d are not", k, nnz(~found), numel(found));
        end
        Ha = r.obs(at, :); HB = NonGravForces.app.Calibration.basis(b, o.t); Hq = r.obs(at, :).^2;
    else
        Ha = timeSeriesPreparation.crnApply(r, K, OutputEpochs = o.t).obs;
        HB = timeSeriesPreparation.crnApply(localArc(r.t, NonGravForces.app.Calibration.basis(b, r.t), "b"), K, OutputEpochs = o.t).obs;
        Hq = [];
        if options.Quadratic
            Hq = timeSeriesPreparation.crnApply(localArc(r.t, r.obs.^2, "q"), K, OutputEpochs = o.t).obs;
        end
    end
    if numel(options.Regressors) > 1, Rk = options.Regressors(k); else, Rk = options.Regressors; end
    if isempty(K), gridT = o.t; else, gridT = r.t; end
    [HR, regk] = localRegressors(Rk, gridT, o.t, K, unit);
    dayCols(k) = struct('t', o.t, 'y', o.obs, 'usable', o.weights > 0 & ~o.filled, 'Ha', Ha, 'HB', HB, 'Hq', Hq, 'bias', b, 'HR', HR, 'reg', regk);
end
end

function [tCol, T0, HT] = localDayTemperature(options, reg1, obs, refs, mask, K, unit)
%LOCALDAYTEMPERATURE The temperature-dependent scale (N-11b) over several days: ONE reference T0 over
% every day's raw grid, so that S1 sees the day-to-day temperature differences, and S1 common like the
% scale. HT{k} holds day k's columns H((T - T0) a_j).
N = numel(obs);
[tCol, ~] = localTemperatureColumn(options, reg1, unit);
HT = cell(1, N); T0 = NaN;
if tCol == 0, return, end
Zt = cell(1, N); grids = cell(1, N);
for k = 1:N
    if numel(options.Regressors) > 1, Rk = options.Regressors(k); else, Rk = options.Regressors; end
    if isempty(K), grids{k} = obs(k).t; else, grids{k} = refs(k).t; end
    Zt{k} = NonGravForces.app.Calibration.interpolateSeries(Rk, tCol, grids{k});
end
zAll = cell2mat(Zt(:));
T0 = mean(zAll(isfinite(zAll)));
for k = 1:N
    HT{k} = nan(numel(obs(k).t), 3);
    for j = find(any(mask, 1))
        if isempty(K)
            [~, at] = ismember(obs(k).t, refs(k).t);
            HT{k}(:, j) = (Zt{k} - T0) .* refs(k).obs(at, j);
        else
            HT{k}(:, j) = timeSeriesPreparation.crnApply(localArc(refs(k).t, (Zt{k} - T0) .* refs(k).obs(:, j), "t"), K, OutputEpochs = obs(k).t).obs;
        end
    end
end
end

function [A, B, yDays, ok, tS, sNames] = localJointAxisDesign(i, dayCols, HT, mask, S0, quadratic, tCol, rNames)
%LOCALJOINTAXISDESIGN Axis i over the days: per day the common columns A in the order [scale, K2,
% regressors, dS/dT], the local bias columns B, the observation with the held entries moved over,
% the rows to fit and the seconds from the first day's start; sNames the common columns' names.
%   K2 is demeaned over every fitted row of every day.
axisNames = ["x" "y" "z"];
N = numel(dayCols);
est = find(mask(i, :)); held = find(~mask(i, :));
sNames = "S_" + axisNames(i) + axisNames(est);
if quadratic, sNames = [sNames, "K2_" + axisNames(i)]; end
sNames = [sNames, rNames];
if tCol > 0, sNames = [sNames, "dS_" + axisNames(i) + axisNames(est) + "_dT"]; end
A = cell(1, N); B = cell(1, N); yDays = cell(1, N); ok = cell(1, N); tS = cell(1, N);
for k = 1:N
    dc = dayCols(k);
    A{k} = dc.Ha(:, est);
    if quadratic, A{k} = [A{k}, dc.Hq(:, i)]; end
    A{k} = [A{k}, dc.HR];
    if tCol > 0, A{k} = [A{k}, HT{k}(:, est)]; end
    B{k} = dc.HB;
    yDays{k} = dc.y(:, i) - dc.Ha(:, held) * S0(i, held).';
    ok{k} = dc.usable & isfinite(yDays{k}) & all(isfinite(A{k}), 2) & all(isfinite(B{k}), 2);
    tS{k} = double(dc.t - dayCols(1).t(1)) / 1e9;
end
if quadratic
    qc = numel(est) + 1;
    qAll = cell2mat(cellfun(@(Ak, okk) Ak(okk, qc), A, ok, 'UniformOutput', false)');
    for k = 1:N, A{k}(:, qc) = A{k}(:, qc) - mean(qAll); end
end
end

function gates = localJointGate(gates, i, A, B, yDays, ok, dayCols, sNames, nEst, tCol, options, unit)
%LOCALJOINTGATE The gates of axis i over the days: the common columns with each day's bias basis
% projected out, the columns the pre-eliminated solve actually sees.
Xp = []; lp = []; tp = int64([]);
for k = 1:numel(A)
    r = ok{k};
    Bk = B{k}(r, :);
    Xp = [Xp; A{k}(r, :) - Bk * (Bk \ A{k}(r, :))]; %#ok<AGROW>
    lp = [lp; yDays{k}(r) - Bk * (Bk \ yDays{k}(r))]; %#ok<AGROW>
    tp = [tp; dayCols(k).t(r)]; %#ok<AGROW>
end
rep = timeSeriesPreparation.observability(localArc(tp, lp, "y"), Xp, Names = sNames, MinWeightFraction = options.MinWeightFraction);
nCols = size(rep.vif, 1);
tempIdx = zeros(1, 0);
if tCol > 0, tempIdx = nCols - nEst + 1:nCols; end
gates = localGateRecord(gates, i, rep, 1:nEst, tempIdx, nEst, options.VifMax, unit, ...
    " once each day's bias is eliminated -> use 'Scale' ""diag"" or more days");
end

function Cuse = localDayBootstrap(Rr, N, equil, options, axisName)
%LOCALDAYBOOTSTRAP The covariance of the common parameters from a bootstrap over DAYS (block length 1).
% A replicate is the weighted sum of the days' reduced normal equations (R.contributions and
% lsqvce.solveContributions): one data pass, then O(N p^2) per replicate. Under the default white
% noise and no robust weights it IS the refit of the drawn days; an estimated noise model or robust
% weights stay at the full fit's values (lsqvce: fixed weights).
Cn = Rr.contributions();
[~, bi] = timeSeriesPreparation.bootstrap((1:N)', ...
    @(ii) localReplicate(Cn, ii, N, equil).', ...
    NBoot = options.NBoot, BlockLength = 1, Seed = options.Seed, Stage = "fitCalibration.days." + axisName);
rows = all(isfinite(bi.replicates), 2);
Cuse = cov(bi.replicates(rows, :));
end

function est = localUnpackJointAxis(est, i, x, Cuse, Cxx, mask, Kr, tCol, options)
%LOCALUNPACKJOINTAXIS Axis i's common solution x (order of localJointAxisDesign) into the estimates.
e = find(mask(i, :));
sIdx = 1:numel(e);
est.scale(i, e) = x(sIdx).';
lin = (e - 1) * 3 + i;
est.covScale(lin, lin) = Cuse(sIdx, sIdx);
est.sigF(i, e) = sqrt(diag(Cxx(sIdx, sIdx))).';
if options.NBoot > 0, est.sigB(i, e) = sqrt(diag(Cuse(sIdx, sIdx))).'; end
if options.Quadratic
    est.k2(i) = x(numel(e) + 1);
    est.sigQF(i) = sqrt(Cxx(numel(e) + 1, numel(e) + 1));
    if options.NBoot > 0, est.sigQB(i) = sqrt(Cuse(numel(e) + 1, numel(e) + 1)); end
end
rIdx = numel(e) + options.Quadratic + (1:Kr);
est.regCoef(i, :) = reshape(x(rIdx), 1, []); est.regCov{i} = Cuse(rIdx, rIdx);
if tCol > 0
    tIdx = numel(e) + options.Quadratic + Kr + (1:numel(e));
    est.coefT(i, e) = reshape(x(tIdx), 1, []);
    est.covT(lin, lin) = Cuse(tIdx, tIdx);
end
end

function cal = localCommonCalibrations(dayCols, obs, refs, est, coefB, covB, uncertainty, gates, options, tCol, T0, K)
%LOCALCOMMONCALIBRATIONS The 1xN Calibration array of common mode: the common scale in every element,
% each with its own day's bias.
N = numel(dayCols);
Kr = size(est.regCoef, 2);
c = cell(1, N);
for k = 1:N
    b = dayCols(k).bias; b.coef = coefB{k}; b.cov = covB{k};
    regk = [];
    if Kr > 0, regk = dayCols(k).reg; regk.coef = est.regCoef; regk.cov = est.regCov; end
    prov = NonGravForces.provenance("app.fitCalibration", 'Options', localHashable(options), ...
        'Note', sprintf("arc %d of %d, common scale; obs %s, ref %s, kernel %s", k, N, obs(k).product, refs(k).product, localKernelName(K)));
    c{k} = NonGravForces.app.Calibration(struct('scale', est.scale, 'covScale', est.covScale, 'bias', b, 'regressors', regk, ...
        'scaleTemperature', localScaleTemperature(options, tCol, T0, est.coefT, est.covT), 'quadratic', est.k2, 'uncertainty', uncertainty, 'gates', gates, 'convention', "observation", 'provenance', prov));
end
cal = [c{:}];
end

function s = localStopReason(R)
%LOCALSTOPREASON lsqvce's stop reason of one axis; for per-day fits (no common column) the distinct
% reasons of the days, joined by "; ".
if ~iscell(R), s = string(R.stopReason); return, end
s = strings(1, numel(R));
for k = 1:numel(R), s(k) = string(R{k}.stopReason); end
s = strjoin(unique(s), "; ");
end

function x = localReplicate(Cn, ii, N, equil)
%LOCALREPLICATE One bootstrap replicate: the drawn days' multiplicities on the full fit's contributions.
c = accumarray(ii(:), 1, [N 1]).';
out = lsqvce.solveContributions(Cn, c);
x = out.x(:) * equil.sl ./ equil.sA(:);
end

function [x, y, Cxx, Cyy, R, Qc, equil] = localJoint(A, B, yDays, ok, tS, noise, robust, seed)
%LOCALJOINT The common columns with each day's bias as lsqvce 'day' locals: one kind-A system.
%   x the common parameters, y (P x days) the biases, Cxx and Cyy their covariances, R the
%   lsqvce.Results, Qc the common cofactor, equil the column (sA) and observation (sl) equilibration.
%   With no common column (a held scale and no K2) the days decouple: each is fitted alone through
%   the single-arc solver, lsqvce taking no system without a common parameter, and R is then a 1xN
%   cell of the days' Results.
nd = numel(A);
if size(A{1}, 2) == 0
    x = zeros(0, 1);
    P = size(B{1}, 2); y = zeros(P, nd); Cyy = cell(1, nd); R = cell(1, nd);
    for k = 1:nd
        [xk, ~, Ck, R{k}] = localSolve(B{k}, yDays{k}, ok{k}, int64(round(tS{k} * 1e9)), noise, robust, seed);
        y(:, k) = xk; Cyy{k} = Ck;
    end
    Cxx = zeros(0); Qc = zeros(0); equil = struct('sA', zeros(1, 0), 'sl', 1);
    return
end
Ac = cell2mat(cellfun(@(Ak, okk) Ak(okk, :), A, ok, 'UniformOutput', false)');
Bc = cell2mat(cellfun(@(Bk, okk) Bk(okk, :), B, ok, 'UniformOutput', false)');
Lc = cell2mat(cellfun(@(Lk, okk) Lk(okk), yDays, ok, 'UniformOutput', false)');
sA = sqrt(mean(Ac.^2, 1)); sA(sA == 0) = 1;
sB = sqrt(mean(Bc.^2, 1)); sB(sB == 0) = 1;
sl = sqrt(mean(Lc.^2)); if sl == 0, sl = 1; end
P = size(Bc, 2);
D = cell(1, nd);
for k = 1:nd
    idx = find(ok{k});
    cut = [0; find(diff(idx) > 1); numel(idx)];
    nArc = numel(cut) - 1;
    Dk = struct('A', {cell(1, nArc)}, 'B', {cell(1, nArc)}, 'l', {cell(1, nArc)}, 't', {cell(1, nArc)});
    for a = 1:nArc
        r = idx(cut(a) + 1:cut(a + 1));
        % this day's local block only: lsqvce places it in the system's B by the locals' names
        Dk.A{a} = A{k}(r, :) ./ sA; Dk.B{a} = B{k}(r, :) ./ sB; Dk.l{a} = yDays{k}(r) / sl;
        Dk.t{a} = tS{k}(r);                                % lags matter inside an arc only
    end
    D{k} = Dk;
end
p = size(Ac, 2);
R = lsqvce.fit(localTask(p, P, nd, @(day, ctx) localBuildDay(ctx, D{day}, P), noise), localFitOptions(noise, robust, seed));
x = R.x(:) * sl ./ sA(:);
equil = struct('sA', sA, 'sl', sl);
Cxx = R.sol.Cxx .* (sl^2 ./ (sA(:) * sA(:).'));
Qc = R.acc.commonCofactor() ./ (sA(:) * sA(:).');
rr = R.residuals('Verbose', false);
yl = rr.sys(1).y(:); Cl = rr.sys(1).Cyy;
y = zeros(P, nd); Cyy = cell(1, nd);
for k = 1:nd
    q = (k - 1) * P + (1:P);
    y(:, k) = yl(q) * sl ./ sB(:);
    Cyy{k} = Cl(q, q) .* (sl^2 ./ (sB(:) * sB(:).'));
end
end

% ========================================================================================= solvers
function [x, Qxx, Cxx, R] = localSolve(X, y, ok, t, noise, robust, seed)
%LOCALSOLVE One axis through lsqvce.fit, kind A: one system, one day, one arc per run of rows.
s = sqrt(mean(X(ok, :).^2, 1)); s(s == 0) = 1;
sl = sqrt(mean(y(ok).^2)); if sl == 0, sl = 1; end
Xe = X ./ s; ye = y / sl;
idx = find(ok);
cut = [0; find(diff(idx) > 1); numel(idx)];
nArc = numel(cut) - 1;
D = struct('A', {cell(1, nArc)}, 'B', {cell(1, nArc)}, 'l', {cell(1, nArc)}, 't', {cell(1, nArc)});
tSec = double(t - t(1)) / 1e9;
for k = 1:nArc
    r = idx(cut(k) + 1:cut(k + 1));
    D.A{k} = Xe(r, :); D.B{k} = zeros(numel(r), 0); D.l{k} = ye(r); D.t{k} = tSec(r);
end
p = size(X, 2);
R = lsqvce.fit(localTask(p, 0, 1, @(day, ctx) localBuildDay(ctx, D, 0), noise), localFitOptions(noise, robust, seed));
% Back to the unscaled parameters. Q is the solve's own cofactor (sol.Cxx = sol.s0sq * Q), read
% from the accumulator rather than divided out of Cxx, which a noise-free arc leaves 0 or NaN.
% The cofactor (X'X)^-1 scales with the COLUMNS only; the covariance also carries the observation
% scale sl^2, because its s0^2 was estimated in units of y / sl. Scaling the cofactor by sl^2 too
% made it 4e-14 too small and a bound built on it 5e6 too tight (CI run 38690853810).
x = R.x(:) * sl ./ s(:);
Qxx = R.acc.commonCofactor() ./ (s(:) * s(:).');
Cxx = R.sol.Cxx .* (sl^2 ./ (s(:) * s(:).'));
end

function task = localTask(p, P, nd, build, noise)
%LOCALTASK The lsqvce task: p commons, P day-scoped locals of one system, one stream "acc" over days
% 1..nd; the stream's law the declared one, its Estimate set only for the estimated law.
task = lsqvce.TaskDefinition(Days = 1:nd);
task.addCommon("c" + (1:p));
sys = task.addSystem("acc");
if P > 0, sys.addLocal("b" + (1:P), Scope = "day"); end
est = string.empty;
if isa(noise, 'lsqvce.Noise')
    law = noise;
else
    law = lsqvce.Noise.white(1);
    if noise == "estimate", est = "law"; end
end
sys.addStream("acc", Build = build, Noise = law, Estimate = est);
end

function out = localBuildDay(ctx, D, P)
%LOCALBUILDDAY One day's arcs; the day's local block by name (lsqvce places the columns).
out = ctx.newDay();
names = "b" + (1:P);
for a = 1:numel(D.A)
    if P > 0
        out.addArc(D.A{a}, D.l{a}, D.t{a}, Local = {names, D.B{a}});
    else
        out.addArc(D.A{a}, D.l{a}, D.t{a});
    end
end
end

function o = localFitOptions(noise, robust, seed)
%LOCALFITOPTIONS One GLS solve under the declared law, or lsqvce's joint VCE with an AR whitener.
%   The VCE estimates its traces with random probes; unseeded, lsqvce draws them from a shuffled
%   private stream, so two identical calls differed (~3e-11 in scale, 1e-5 relative in Qxx).
%   'Seed' pins them (TraceSeed), as it pins the bootstrap.
if ~isa(noise, 'lsqvce.Noise') && noise == "estimate"
    o = lsqvce.Options(Estimate = "noise", Pool = "stream", ArcFactors = false, Robust = robust, Verbose = false, ...
        TraceSeed = seed);
    o.NoiseEstimation = struct('Whitener', "ar");    % lsqvce >= 8.0's option group
else
    o = lsqvce.Options(Robust = robust, Verbose = false);
end
end

function reps = localSpectralBootstrap(X, x, v, ok, robust, nBoot, seed, axisIndex)
%LOCALSPECTRALBOOTSTRAP NBoot x p replicates of the single-arc fit under a spectral (Gaussian) bootstrap.
%   Replicate r is the fit of X x + e*, with the design X FIXED and e* a stationary Gaussian series
%   drawn from the residual's own spectrum (the parametric spectral bootstrap; Dahlhaus & Janas 1996,
%   Ann. Statist. 24:1934): every positive-frequency bin k of e* gets an independent complex Gaussian
%   amplitude of variance S_k, the Hermitian half closes the series, DC is 0 (the bias absorbs it).
%   S_k is the periodogram of the residual (0 on the rows not fitted, scaled by N / nFitted for the
%   power they lack) averaged over +-max(1, round(0.15 (k - 1))) bins, and divided by the average of
%   1 - h_k over the same bins. h_k, the SPECTRAL LEVERAGE, is the power of an orthonormal basis of the
%   fitted columns in bin k (sum over all bins = p): the fit removes the noise along its own columns,
%   so the residual's periodogram is depleted by the factor 1 - h_k exactly where the model columns --
%   the orbital frequencies -- carry the information. Without that correction the sigma of S_zz came
%   out 1.25x too small at 0.25 d (measured, below).
%
%   WHY NOT BLOCKS (review N-002, measured on syntheticPair, 48-64 seeds per case, scatter / mean
%   sigma): the moving-block bootstrap of (l, X) rows with the Politis-White block (~430 s) gave 1.65 /
%   1.58 (S_xx / S_zz) at 0.25 d and 0.61 / 0.61 at 1 d. The residual is red (1/f^2 below 5 mHz) and
%   the scale is carried by the orbital frequency: blocks shorter than an orbit cut the regressor-noise
%   covariance at the orbit (sigma too small), and gluing blocks of a random-walk-like series turns its
%   slow wander into jumps whose power lands at the orbit (sigma too large on a long arc). Blocks of one
%   orbit happened to fit 0.25 d (1.05) and missed 1 d (0.74); no block length served both. A phase-
%   randomised surrogate of the raw periodogram gave 1.43 / 1.62 (the depletion above). This one gave
%   0.98 / 1.14 (0.25 d), 0.95 / 0.85 (1 d), 1.01 / 1.25 and 1.03 / 0.91 (white noise, 0.25 / 1 d), all
%   +-0.09 (64 seeds; the ACCURACY section of the help lists further sets); on a one-orbit arc
%   0.61 / 0.79 (conservative). The intercept of a linear bias is overestimated (conservative) on
%   red noise: 0.91 / 0.70 at 0.25 d, 0.80 / 0.59 at 1 d. Extrapolating a power law into the
%   high-leverage lowest bins instead changed nothing measurable (0.89 / 1.10, 1.09 / 1.01).
%
%   Without 'Robust' the refit is LINEAR in e*, so the replicate is x + (X'X)^-1 X' e*, by one QR of
%   the equilibrated fitted rows reused for every replicate -- the least-squares solution a refit
%   through lsqvce gives, to rounding. With 'Robust' each replicate is refitted by lsqvce.
%   Replicate r of axis i draws from substream (i - 1) NBoot + r of an mrg32k3a stream seeded with
%   'Seed', so the result is independent of the order the replicates are computed in.
% The smoother's half-width as a fraction of the bin index: a Daniell window of +-15 % in frequency,
% wide enough for a stable average at the orbital bins and narrow enough to follow a 1/f^2 slope.
smoothFraction = 0.15;
N = numel(v);
e0 = v; e0(~ok) = 0;
pgram = abs(fft(e0)).^2 * (N / nnz(ok));
s = sqrt(mean(X(ok, :).^2, 1)); s(s == 0) = 1;
[Qf, Rf] = qr(X(ok, :) ./ s, 0);
U = zeros(N, size(Qf, 2)); U(ok, :) = Qf;
lev = sum(abs(fft(U)).^2, 2) / N;            % spectral leverage h_k, sum = rank of the fitted columns
nh = ceil(N / 2);
bins = (2:nh).';                             % positive frequencies below Nyquist; DC dropped, Nyquist kept
cs = cumsum(pgram); cl = cumsum(1 - lev);
m = max(1, round(smoothFraction * (bins - 1)));
lo = max(2, bins - m); hi = min(nh, bins + m);
S = max((cs(hi) - cs(lo - 1)) ./ (cl(hi) - cl(lo - 1)), 0);
p = size(X, 2);
reps = nan(nBoot, p);
stream = RandStream("mrg32k3a", "Seed", seed);
for r = 1:nBoot
    stream.Substream = (axisIndex - 1) * nBoot + r;
    F = zeros(N, 1);
    F(bins) = sqrt(S) .* complex(randn(stream, numel(bins), 1), randn(stream, numel(bins), 1)) / sqrt(2);
    F(N + 2 - bins) = conj(F(bins));
    e = real(ifft(F));
    if robust == "none"
        reps(r, :) = (x + (Rf \ (Qf' * e(ok))) ./ s(:)).';
    else
        z = [X * x + e, X]; z(~ok, :) = NaN;
        reps(r, :) = localBootStat(z, robust);
    end
end
end

function x = localBootStat(z, robust)
%LOCALBOOTSTAT One bootstrap replicate: the same equilibrated solve, through lsqvce.fit (kind B).
z = z(all(isfinite(z), 2), :);
y = z(:, 1); X = z(:, 2:end);
s = sqrt(mean(X.^2, 1)); s(s == 0) = 1;
sl = sqrt(mean(y.^2)); if sl == 0, sl = 1; end
R = lsqvce.fit(lsqvce.TaskDefinition.fromMatrices(X ./ s, y / sl), lsqvce.Options(Robust = robust, Verbose = false));
x = (R.x(:) * sl ./ s(:)).';
end

% ========================================================================================= small helpers
function mask = localMask(scale, unit)
%LOCALMASK The estimated entries of S as a 3x3 logical.
if (ischar(scale) || isstring(scale)) && isscalar(string(scale))
    switch string(scale)
        case "diag", mask = logical(eye(3));
        case "full", mask = true(3);
        otherwise
            NonGravForces.fail(unit, "inputScale", "'Scale' must be ""diag"", ""full"" or a 3x3 logical mask -> got ""%s""", string(scale));
    end
elseif (islogical(scale) || isnumeric(scale)) && isequal(size(scale), [3 3])
    mask = logical(scale);
else
    NonGravForces.fail(unit, "inputScale", "'Scale' must be ""diag"", ""full"" or a 3x3 logical mask -> got a %s %s", mat2str(size(scale)), class(scale));
end
end

function K = localKernel(kernel, unit)
%LOCALKERNEL Resolve 'Kernel': the L1B ACC kernel, a given crnKernel struct, or none.
if isempty(kernel)
    K = [];
elseif (ischar(kernel) || isstring(kernel)) && string(kernel) == "crn"
    K = timeSeriesPreparation.crnKernel("ACC");
elseif isstruct(kernel) && isscalar(kernel) && all(isfield(kernel, {'F', 'fs', 'Nf', 'Nh', 'Tf', 'preset'}))
    K = kernel;
else
    NonGravForces.fail(unit, "inputKernel", "'Kernel' must be ""crn"", a timeSeriesPreparation.crnKernel struct or [] -> got a %s", class(kernel));
end
end

function arc = localArc(t, X, prefix)
%LOCALARC A design arc of named columns, the shape timeSeriesPreparation.Arc builds from.
names = cellstr(prefix + "_" + string(1:size(X, 2)));
u = struct();
for k = 1:numel(names), u.(names{k}) = '-'; end
aux = struct("obsNames", {names}, "variableNames", {names}, "variableFieldNames", {names}, ...
    "variableUnits", u, "fileName", "DESIGN", "product", "DESIGN");
arc = timeSeriesPreparation.Arc(t, X, aux);
end

function s = localNoiseName(noise)
%LOCALNOISENAME The noise model as uncertainty.noise records it.
if isa(noise, 'lsqvce.Noise'), s = "declared " + noise.Law; else, s = string(noise); end
end

function s = localKernelName(K)
%LOCALKERNELNAME The kernel as the provenance note names it.
if isempty(K), s = "none"; else, s = string(K.preset); end
end

function o = localHashable(options)
%LOCALHASHABLE The options as provenance hashes them: a kernel struct by its preset only.
o = options;
if isstruct(o.Kernel), o.Kernel = "struct " + string(o.Kernel.preset); end
if isa(o.Noise, 'lsqvce.Noise'), o.Noise = "declared " + o.Noise.Law; end
if ~isempty(o.Regressors), o.Regressors = "regressors " + strjoin(unique([o.Regressors.names]), " "); end
end

function data = dataArguments(data)
%DATAARGUMENTS The data of fitCalibration, by name (R-163): what NonGravForces.internal.optionsEntry
%   returned as dataPairs; a name not given is [].
arguments
    data.Regressors = []
    data.NoiseLaw = []
end
end
