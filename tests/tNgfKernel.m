classdef tNgfKernel < NgfTestCase
%TNGFKERNEL Tests of the LP-5 kernel units: gsiCoefficients, accommodation, dragPanelForce, radiationPanelForce, thermalRecoil, assemble, bodyTorques.
%
%   Oracles (none built here): the pure-Python kinetic-theory integration
%   tools/pyxcheck/sentman_check.py (Simpson quadrature of the momentum flux
%   of a drifting Maxwellian, no erf/exp closed form), the hyperthermal and
%   static-gas limits in closed form, Doornbos' (2011) published drag and lift
%   forms as the projections of the normal/tangential pair, the Lambert sphere
%   Cr = 1 + 4/9 delta and the absorbing and specular spheres, the Stefan-
%   Boltzmann law with CODATA constants, geom.thermalState's steady state, and
%   the gravity-gradient closed form of Wertz (1978) for a diagonal inertia.
%   Every bound carries the number measured on 2026-09-07.
% Created 2026-09-07 by Claude Fable 5.1 (Anthropic).
    properties
        root
        mm          % graceFO("C")
        cube        % 1 m boxWing, diagonal inertia
        oracle      % sentman_oracle.csv
        c
    end
    methods (TestClassSetup)
        function setup(tc)
            tc.root = fileparts(fileparts(mfilename('fullpath')));
            tc.mm = NonGravForces.geom.graceFO("C");
            o = struct('bus', struct('vis', [0.34 0.40 0.26], 'ir', [0.62 0.23 0.15]));
            tc.cube = NonGravForces.geom.boxWing([1 1 1], o, 'Name', "cube");
            tc.oracle = readtable(fullfile(tc.root, 'tools', 'pyxcheck', 'sentman_oracle.csv'));
            tc.c = NonGravForces.const();
        end
    end
    methods (TestMethodSetup)
        function seedRandom(tc)
            % Every rand/randn of this class draws from a fixed seed, and the caller's stream is put
            % back afterwards, so a failure reproduces. The vectorization tests drew from the
            % unseeded global stream until 2026-12-04 (numerics review).
            old = rng;
            rng(20261204, 'twister');
            tc.addTeardown(@() rng(old));
        end
    end
    methods
        function t = tangentialDirections(tc, v)
            %TANGENTIALDIRECTIONS 3xNxK unit tangential stream direction per plate, written out here
            % from its definition t = (-u + gamma n)/|n x u| (0 where |n x u| = 0) as a test oracle.
            K = size(v, 2); N = tc.mm.n; t = zeros(3, N, K);
            for k = 1:K
                u = v(:, k) / norm(v(:, k));
                for p = 1:N
                    n = tc.mm.N(:, p); l = norm(cross(n, u));
                    if l > 0, t(:, p, k) = (-u + (n' * u) * n) / l; end
                end
            end
        end
        function sph = sphere(~, n, vis)
            % unit sphere of n tangent plates on a Fibonacci lattice, equal areas 4 pi / n
            k = (0:n-1)'; z = 1 - 2 * (k + 0.5) / n; phi = k * pi * (3 - sqrt(5));
            nrm = [sqrt(1 - z.^2) .* cos(phi), sqrt(1 - z.^2) .* sin(phi), z]';
            pl = repmat(struct('name', "", 'kind', "plate", 'area_m2', 4 * pi / n, 'normal', [0; 0; 1], 'centroid_m', [0; 0; 1], ...
                'absVis', vis(1), 'specVis', vis(2), 'diffVis', vis(3), 'emisIR', 0.9, 'specIR', 0.05, 'diffIR', 0.05, 'alpha', 0.85, 'group', "bus"), 1, n);
            for i = 1:n, pl(i).name = "p" + i; pl(i).normal = nrm(:, i); pl(i).centroid_m = nrm(:, i); end
            sph = NonGravForces.geom.MacroModel(pl, 'Name', "sphere");
        end
        function [rho, sp, T] = gas(tc, K)
            % an atomic-oxygen dominated thermosphere at ~490 km: number densities per species, 1xK scaling
            f = linspace(1, 1.5, K);
            sp = zeros(8, K); sp(1, :) = 2e13 * f; sp(2, :) = 8e13 * f; sp(3, :) = 4e11 * f; sp(6, :) = 5e10 * f; sp(7, :) = 1e12 * f; sp(8, :) = 1e12 * f;
            T = 950 + 50 * f;
            rho = sum(sp .* (tc.c.speciesMass(:) / tc.c.NA), 1);
        end
        function src = pointSource(~, d, P, band)
            d = d / norm(d);
            src = struct('dir', reshape(d, 3, 1, 1), 'P', P, 'band', band);
        end
        function s = scaledSource(~, src, factor)
            %SCALEDSOURCE the same source list with every pressure scaled, for a numerical derivative
            s = src; s.P = src.P * factor;
        end
        function q = speedRatio(~, fcn, base)
            fcn(); base();
            r = zeros(1, 5);
            for k = 1:5
                t1 = tic; fcn(); a = toc(t1); t2 = tic; base(); b = toc(t2); r(k) = a / b;
            end
            q = median(r);
        end
    end

    % ===================================================================== contract
    methods (Test, TestTags = {'contract'})
        function partialsContract(tc)
            [rho, sp, T] = tc.gas(3);
            vb = 7600 * [1 0.99 0.98; 0.02 0.05 0.1; -0.01 0 0.02];
            vb = vb ./ vecnorm(vb) * 7600;
            p = @(varargin) NonGravForces.kernel.partials(varargin{:});
            args = {'Rho_kg_m3', rho, 'Species', sp, 'T_K', T, 'VrelBody_m_s', vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300};
            [dF, info] = p("drag", "alpha", tc.mm, args{:});
            tc.verifySize(dF, [3 tc.mm.n 3]); tc.verifyEqual(info.what, "drag"); tc.verifyEqual(info.wrt, "alpha");
            tc.verifyEqual(info.N, tc.mm.n); tc.verifyEqual(info.K, 3); tc.verifyEqual(info.unit, "N");
            tc.verifySize(p("drag", "speed", tc.mm, args{:}), [3 tc.mm.n 3]);
            tc.verifySize(p("drag", "densityScale", tc.mm, args{:}), [3 tc.mm.n 3]);
            src = tc.pointSource([0.3; -0.4; sqrt(0.75)], 4.56e-6, "vis");
            tc.verifySize(p("radiation", "pressureScale", tc.mm, 'Sources', src), [3 tc.mm.n 1]);
            Tp = 280 + zeros(tc.mm.n, 3);
            tc.verifySize(p("thermal", "temperature", tc.mm, 'Tpanel_K', Tp), [3 tc.mm.n 3]);
            tc.verifyErrorId(@() p("drag", "alpha", struct(), args{:}), 'NonGravForces:partials:inputMacro');
            tc.verifyErrorId(@() p("drag", "r", tc.mm, args{:}), 'NonGravForces:partials:unsupportedWrt');
            tc.verifyErrorId(@() p("radiation", "alpha", tc.mm, 'Sources', src), 'NonGravForces:partials:unsupportedWrt');
            tc.verifyErrorId(@() p("drag", "alpha", tc.mm), 'NonGravForces:partials:inputMissing');
            tc.verifyErrorId(@() p("radiation", "pressureScale", tc.mm), 'NonGravForces:partials:inputMissing');
            tc.verifyErrorId(@() p("thermal", "temperature", tc.mm), 'NonGravForces:partials:inputMissing');
            tc.verifyErrorId(@() p("drag", "alpha", tc.mm, 'Rho_kg_m3', rho, 'VrelBody_m_s', vb(:, 1:2), 'Model', "sentman"), 'NonGravForces:partials:inputShape');
            tc.verifyError(@() p("lift", "alpha", tc.mm, args{:}), 'MATLAB:validators:mustBeMember');
        end
        function gsiCoefficientsContract(tc)
            [Cp, Ct, info] = NonGravForces.kernel.gsiCoefficients("sentman", [5 8], [0; pi/4; pi/2], 0.85, 300, 1000);
            tc.verifySize(Cp, [3 2]); tc.verifySize(Ct, [3 2]); tc.verifySize(info.CD, [3 2]); tc.verifyEqual(info.model, "sentman");
            tc.verifyGreaterThanOrEqual(Cp(:), 0); tc.verifyGreaterThanOrEqual(Ct(:), 0);
            [Cp2, Ct2] = NonGravForces.kernel.gsiCoefficients("constantCd", [], [0 pi/3 2], [], [], [], 'Cd', 2.2);
            tc.verifyEqual(Cp2, 2.2 * max(cos([0 pi/3 2]), 0) .* cos([0 pi/3 2])); tc.verifyEqual(Ct2(3), 0);
            g = @(varargin) NonGravForces.kernel.gsiCoefficients(varargin{:});
            tc.verifyErrorId(@() g("cll", 8, 0, 0.85, 300, 1000), 'NonGravForces:gsiCoefficients:unsupportedModel');
            tc.verifyErrorId(@() g("schamberg", 8, 0, 0.85, 300, 1000), 'NonGravForces:gsiCoefficients:unsupportedModel');
            tc.verifyError(@() g("dria", 8, 0, 0.85, 300, 1000), 'MATLAB:validators:mustBeMember');
            tc.verifyErrorId(@() g("constantCd", [], 0, [], [], []), 'NonGravForces:gsiCoefficients:inputCd');
            tc.verifyErrorId(@() g("constantCd", [], 0, [], [], [], 'Cd', -1), 'NonGravForces:gsiCoefficients:inputCd');
            tc.verifyErrorId(@() g("maxwell", 8, 0, 0.85, 300, 1000), 'NonGravForces:gsiCoefficients:inputSpecular');
            tc.verifyErrorId(@() g("maxwell", 8, 0, 0.85, 300, 1000, 'SpecularFraction', 1.5), 'NonGravForces:gsiCoefficients:inputSpecular');
            tc.verifyErrorId(@() g("sentman", [5 8 9], [0 1], 0.85, 300, 1000), 'NonGravForces:gsiCoefficients:inputShape');
            tc.verifyErrorId(@() g("sentman", 0, 0, 0.85, 300, 1000), 'NonGravForces:gsiCoefficients:inputRange');
            tc.verifyErrorId(@() g("sentman", 8, -0.1, 0.85, 300, 1000), 'NonGravForces:gsiCoefficients:inputRange');
            tc.verifyErrorId(@() g("sentman", 8, 0, 1.2, 300, 1000), 'NonGravForces:gsiCoefficients:inputRange');
            tc.verifyErrorId(@() g("sentman", 8, 0, 0.85, 0, 1000), 'NonGravForces:gsiCoefficients:inputRange');
            tc.verifyErrorId(@() g("sentman", NaN, 0, 0.85, 300, 1000), 'NonGravForces:gsiCoefficients:numericNaN');
            tc.verifyErrorId(@() g("sentman", 8, NaN, 0.85, 300, 1000), 'NonGravForces:gsiCoefficients:numericNaN');
            tc.verifyErrorId(@() g("sentman", 8 + 1i, 0, 0.85, 300, 1000), 'NonGravForces:gsiCoefficients:numericComplex');
            tc.verifyErrorId(@() g("constantCd", [], 0, [], [], [], 'Cd', 2.2 + 1i), 'NonGravForces:gsiCoefficients:numericComplex');
        end
        function accommodationContract(tc)
            sp = zeros(8, 4); T = 900 * ones(1, 4);
            [a, info] = NonGravForces.kernel.accommodation("fixed", sp, T, 'Alpha', 0.85);
            tc.verifyEqual(a.alpha, 0.85 * ones(1, 4)); tc.verifyEmpty(a.coverage); tc.verifyEmpty(a.alphaSubstrate);
            tc.verifyEqual(info.K, 4); tc.verifyEqual(a.model, "fixed"); tc.verifyEqual(info.provenance.unit, "kernel.accommodation");
            tc.verifyEqual(NonGravForces.kernel.accommodation("fixed", sp, T, 'Alpha', [0.8 0.9 1 0]).alpha, [0.8 0.9 1 0]);
            [~, sp8, T8] = tc.gas(4);
            [ap, ip] = NonGravForces.kernel.accommodation("pilinski2010", sp8, T8);
            tc.verifySize(ap.alpha, [1 4]); tc.verifyEmpty(ap.coverage); tc.verifySize(ip.insideFit, [1 4]);
            [aw, iw] = NonGravForces.kernel.accommodation("walker2014", sp8, T8, 'SurfaceMass_amu', 263.3223);
            tc.verifyEqual(aw.alpha, ones(1, 4)); tc.verifySize(aw.coverage, [1 4]); tc.verifySize(aw.alphaSubstrate, [1 4]);
            tc.verifySize(iw.pressureO_Pa, [1 4]); tc.verifySize(iw.meanMass_amu, [1 4]);
            % O-42, owner ruling 2026-09-17: a computed model evaluated outside its fitted range
            % WARNS. The flag had been computed since 2026-09-07 and read by nobody.
            spLow = zeros(8, 2); spLow(2, :) = 1e12;            % P_O ~ 1e-8 Pa: GRACE-FO, far below the fit
            tc.loud(@() tc.verifyWarning(@() NonGravForces.kernel.accommodation("walker2014", spLow, [900 900], 'SurfaceMass_amu', 65), ...
                'NonGravForces:accommodation:outsideFit'));
            tc.loud(@() tc.verifyWarning(@() NonGravForces.kernel.accommodation("pilinski2010", spLow, [900 900]), ...
                'NonGravForces:accommodation:outsideFit'));
            % AND IT MUST BE SILENT INSIDE THE FIT, or the warning says nothing by always speaking.
            spHi = zeros(8, 2); spHi(2, :) = 1e16;              % P_O ~ 1e-4 Pa: inside walker2014's domain
            tc.loud(@() tc.verifyWarningFree(@() NonGravForces.kernel.accommodation("walker2014", spHi, [900 900], 'SurfaceMass_amu', 65)));
            tc.loud(@() tc.verifyWarningFree(@() NonGravForces.kernel.accommodation("pilinski2010", spHi, [900 900])));
            % fixed states its value and sesam publishes no domain, so neither may warn at all
            tc.loud(@() tc.verifyWarningFree(@() NonGravForces.kernel.accommodation("fixed", spLow, [900 900], 'Alpha', 0.85)));
            tc.loud(@() tc.verifyWarningFree(@() NonGravForces.kernel.accommodation("sesam", spLow, [900 900], 'RelativeSpeed_m_s', 7600)));
            % every model reports the flag now, not only the two that had it
            for nm = ["fixed" "pilinski2010" "pilinski2011" "walker2014" "sesam"]
                extra = {};
                switch nm
                    case "fixed",      extra = {'Alpha', 0.85};
                    case "walker2014", extra = {'SurfaceMass_amu', 65};
                    case "sesam",      extra = {'RelativeSpeed_m_s', 7600};
                end
                [~, iFit] = NonGravForces.kernel.accommodation(nm, spLow, [900 900], extra{:});
                tc.verifyEqual(size(iFit.insideFit), [1 2], sprintf('%s reports insideFit', nm));
                tc.verifyClass(iFit.insideFit, 'logical');
            end
            f = @(varargin) NonGravForces.kernel.accommodation(varargin{:});
            tc.verifyError(@() f("dria", sp, T), 'MATLAB:validators:mustBeMember');   % sesam became admissible in WP-E3
            tc.verifyErrorId(@() f("pilinski2010", sp8, T8, 'Alpha', 0.9), 'NonGravForces:accommodation:inputAlpha');
            [asx, isx] = NonGravForces.kernel.accommodation("sesam", sp8, T8, 'RelativeSpeed_m_s', 7600);
            tc.verifyEqual(asx.model, "sesam");
            tc.verifyEqual(asx.alpha, ones(1, numel(T8)), 'the adsorbate state accommodates fully, as in walker2014');
            tc.verifySize(asx.coverage, [1 numel(T8)]); tc.verifySize(asx.alphaSubstrate, [1 numel(T8)]);
            tc.verifyTrue(all(isfield(isx, ["pressureO_Pa" "meanMass_amu" "stickingCoefficient" "langmuir_invPa" "speedRatioO"])));
            tc.verifyTrue(all(isx.stickingCoefficient >= 0 & isx.stickingCoefficient <= 1), 'a normalised fraction of a distribution');
            % The ram pressure is NOT the thermodynamic one, and the contract says so out loud: this
            % is the single assumption that would silently halve the model if it were ever confused.
            tc.verifyGreaterThan(min(isx.pressureO_Pa ./ (sp8(2, :) .* NonGravForces.const().kB .* T8)), 50, ...
                'sesam eq. (15) is a ram pressure; if this ever approaches n_O k T the model has been fed walker2014s');
            tc.verifyErrorId(@() f("sesam", sp8, T8), 'NonGravForces:accommodation:inputSpeed');
            tc.verifyErrorId(@() f("sesam", sp8, T8, 'RelativeSpeed_m_s', -1), 'NonGravForces:accommodation:inputSpeed');
            tc.verifyErrorId(@() f("sesam", sp8, T8, 'RelativeSpeed_m_s', 0), 'NonGravForces:accommodation:inputSpeed');
            tc.verifyErrorId(@() f("sesam", sp8, T8, 'RelativeSpeed_m_s', NaN), 'NonGravForces:accommodation:inputSpeed');
            tc.verifyErrorId(@() f("sesam", sp8, T8, 'RelativeSpeed_m_s', [1 2]), 'NonGravForces:accommodation:inputSpeed');
            tc.verifyErrorId(@() f("sesam", sp8, T8, 'RelativeSpeed_m_s', 7600, 'SurfaceMass_amu', 65), 'NonGravForces:accommodation:inputSurfaceMass');
            tc.verifyErrorId(@() f("sesam", sp8, T8, 'RelativeSpeed_m_s', 7600, 'Alpha', 0.9), 'NonGravForces:accommodation:inputAlpha');
            tc.verifyErrorId(@() f("walker2014", sp8, T8, 'SurfaceMass_amu', 65, 'RelativeSpeed_m_s', 7600), 'NonGravForces:accommodation:inputSpeed');
            tc.verifyErrorId(@() f("pilinski2010", sp8, T8, 'RelativeSpeed_m_s', 7600), 'NonGravForces:accommodation:inputSpeed');
            tc.verifyErrorId(@() f("sesam", -sp8, T8, 'RelativeSpeed_m_s', 7600), 'NonGravForces:accommodation:inputRange');
            tc.verifyErrorId(@() f("walker2014", sp8, T8), 'NonGravForces:accommodation:inputSurfaceMass');
            tc.verifyErrorId(@() f("walker2014", sp8, T8, 'SurfaceMass_amu', -1), 'NonGravForces:accommodation:inputSurfaceMass');
            tc.verifyErrorId(@() f("pilinski2010", -sp8, T8), 'NonGravForces:accommodation:inputRange');
            tc.verifyErrorId(@() f("walker2014", sp8, 0 * T8, 'SurfaceMass_amu', 65), 'NonGravForces:accommodation:inputRange');
            tc.verifyErrorId(@() f("fixed", sp, T), 'NonGravForces:accommodation:inputAlpha');
            tc.verifyErrorId(@() f("fixed", sp, T, 'Alpha', 1.1), 'NonGravForces:accommodation:inputAlpha');
            tc.verifyErrorId(@() f("fixed", sp, T, 'Alpha', [0.8 0.9]), 'NonGravForces:accommodation:inputAlpha');
            tc.verifyErrorId(@() f("fixed", sp(1:7, :), T, 'Alpha', 0.85), 'NonGravForces:accommodation:inputShape');
            tc.verifyErrorId(@() f("fixed", sp, T', 'Alpha', 0.85), 'NonGravForces:accommodation:inputShape');
            tc.verifyErrorId(@() f("fixed", sp, T, 'Alpha', NaN), 'NonGravForces:accommodation:numericNaN');
            tc.verifyErrorId(@() f("fixed", sp, [900 NaN 900 900], 'Alpha', 0.85), 'NonGravForces:accommodation:numericNaN');
        end
        function dragPanelForceContract(tc)
            [rho, sp, T] = tc.gas(3); v = [7600 7600 7500; 10 -30 0; -5 0 20];
            [F, info] = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            tc.verifySize(F, [3 tc.mm.n 3]); tc.verifySize(info.gamma, [tc.mm.n 3]); tc.verifySize(info.speedRatio, [8 3]);
            tc.verifyEqual(info.model, "sentman"); tc.verifyEqual(info.rhoSpecies_kg_m3, rho, 'RelTol', 1e-15);
            Fc = NonGravForces.kernel.dragPanelForce(tc.mm, rho, [], [], v, 'Model', "constantCd", 'Cd', 2.2);
            tc.verifySize(Fc, [3 tc.mm.n 3]);
            Fm = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, 'Model', "maxwell", 'Alpha', 0.85, 'Tw_K', 300, 'SpecularFraction', 0.2, 'Shadow', 0.5 * ones(tc.mm.n, 3));
            tc.verifySize(Fm, [3 tc.mm.n 3]);
            d = @(varargin) NonGravForces.kernel.dragPanelForce(varargin{:});
            tc.verifyErrorId(@() d(struct(), rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300), 'NonGravForces:dragPanelForce:inputMacro');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, 'Alpha', 0.85, 'Tw_K', 300), 'NonGravForces:dragPanelForce:inputModel');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, 'Model', "cll", 'Alpha', 0.85, 'Tw_K', 300), 'NonGravForces:dragPanelForce:inputModel');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Tw_K', 300), 'NonGravForces:dragPanelForce:inputModel');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v(:, 1:2), 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300), 'NonGravForces:dragPanelForce:inputShape');
            tc.verifyErrorId(@() d(tc.mm, rho, sp(1:7, :), T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300), 'NonGravForces:dragPanelForce:inputShape');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300, 'Shadow', ones(2, 3)), 'NonGravForces:dragPanelForce:inputShape');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300, 'Shadow', 2 * ones(tc.mm.n, 3)), 'NonGravForces:dragPanelForce:inputRange');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, zeros(3, 3), 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300), 'NonGravForces:dragPanelForce:inputRange');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', -1), 'NonGravForces:dragPanelForce:inputRange');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, [T(1:2) NaN], v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300), 'NonGravForces:dragPanelForce:numericNaN');
            tc.verifyErrorId(@() d(tc.mm, rho, [], [], v, 'Model', "constantCd"), 'NonGravForces:gsiCoefficients:inputCd');
            % 2026-12-04 (numerics review R-003, R-4): a negative species density is refused in a batch
            % AND alone -- it gave opposite drag signs by batch size -- and so is a speed outside the
            % [1e-3, c] m/s domain, where the closed forms overflow to NaN; a Tw_K of the wrong length
            % or NaN is refused by name. Each paired with a call just inside the domain.
            spn = sp; spn(2, 2) = -spn(2, 2);
            ka = {'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300};
            tc.verifyErrorId(@() d(tc.mm, rho, spn, T, v, ka{:}), 'NonGravForces:dragPanelForce:inputRange');
            tc.verifyErrorId(@() d(tc.mm, rho(2), spn(:, 2), T(2), v(:, 2), ka{:}), 'NonGravForces:dragPanelForce:inputRange');
            tc.verifyErrorId(@() NonGravForces.kernel.partials("drag", "speed", tc.mm, 'Rho_kg_m3', rho, 'Species', spn, 'T_K', T, 'VrelBody_m_s', v, ka{:}), ...
                'NonGravForces:dragPanelForce:inputRange');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v ./ vecnorm(v) * 1e-300, ka{:}), 'NonGravForces:dragPanelForce:inputRange');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v ./ vecnorm(v) * 9e-4, ka{:}), 'NonGravForces:dragPanelForce:inputRange');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v ./ vecnorm(v) * 1e160, ka{:}), 'NonGravForces:dragPanelForce:inputRange');
            tc.verifyErrorId(@() d(tc.mm, rho, [], [], v ./ vecnorm(v) * 1e-300, 'Model', "constantCd", 'Cd', 2.2), 'NonGravForces:dragPanelForce:inputRange');
            Fslow = d(tc.mm, rho, sp, T, v ./ vecnorm(v) * 1.01e-3, ka{:});
            Ffast = d(tc.mm, rho, sp, T, v ./ vecnorm(v) * 2.9e8, ka{:});
            tc.verifyTrue(all(isfinite(Fslow(:))) && all(isfinite(Ffast(:))), 'the edges of the speed domain give finite forces');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', [300 300]), 'NonGravForces:dragPanelForce:inputShape');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', NaN), 'NonGravForces:dragPanelForce:numericNaN');
            tc.verifySize(d(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', [300 310 320]), [3 tc.mm.n 3]);
        end
        function radiationPanelForceContract(tc)
            d = [0.3; -0.4; sqrt(0.75)]; src = struct('dir', cat(2, reshape(repmat(d, 1, 2), 3, 1, 2), reshape(repmat(-d, 1, 2), 3, 1, 2)), 'P', [4.56e-6 4.5e-6; 1e-7 1.1e-7], 'band', ["vis" "ir"]);
            [F, info] = NonGravForces.kernel.radiationPanelForce(tc.mm, src);
            tc.verifySize(F, [3 tc.mm.n 2]); tc.verifyEqual(info.M, 2); tc.verifyEqual(info.K, 2); tc.verifySize(info.absorbed_W_m2, [tc.mm.n 2]);
            F2 = NonGravForces.kernel.radiationPanelForce(tc.mm, src, 'Shadow', ones(tc.mm.n, 2, 2)); tc.verifyEqual(F2, F);
            r = @(varargin) NonGravForces.kernel.radiationPanelForce(varargin{:});
            tc.verifyErrorId(@() r(struct(), src), 'NonGravForces:radiationPanelForce:inputMacro');
            tc.verifyErrorId(@() r(tc.mm, struct('dir', src.dir, 'P', src.P)), 'NonGravForces:radiationPanelForce:inputSources');
            tc.verifyErrorId(@() r(tc.mm, struct('dir', src.dir, 'P', src.P(1, :), 'band', src.band)), 'NonGravForces:radiationPanelForce:inputSources');
            tc.verifyErrorId(@() r(tc.mm, struct('dir', src.dir, 'P', src.P, 'band', ["vis" "uv"])), 'NonGravForces:radiationPanelForce:inputSources');
            tc.verifyErrorId(@() r(tc.mm, struct('dir', 2 * src.dir, 'P', src.P, 'band', src.band)), 'NonGravForces:radiationPanelForce:inputSources');
            tc.verifyErrorId(@() r(tc.mm, struct('dir', src.dir, 'P', -src.P, 'band', src.band)), 'NonGravForces:radiationPanelForce:inputRange');
            tc.verifyErrorId(@() r(tc.mm, src, 'Shadow', ones(tc.mm.n, 2)), 'NonGravForces:radiationPanelForce:inputShape');
            tc.verifyErrorId(@() r(tc.mm, src, 'Shadow', 2 * ones(tc.mm.n, 2, 2)), 'NonGravForces:radiationPanelForce:inputRange');
            bad = src; bad.P(1) = NaN;
            tc.verifyErrorId(@() r(tc.mm, bad), 'NonGravForces:radiationPanelForce:numericNaN');
            % 2026-12-04 (numerics review): a complex input returned a complex force silently, and a
            % 4-D Shadow had its first page used silently. Both refused by name.
            bad = src; bad.P(1) = bad.P(1) + 1e-7i;
            tc.verifyErrorId(@() r(tc.mm, bad), 'NonGravForces:radiationPanelForce:numericComplex');
            bad = src; bad.dir(1) = bad.dir(1) + 1e-12i;
            tc.verifyErrorId(@() r(tc.mm, bad), 'NonGravForces:radiationPanelForce:numericComplex');
            tc.verifyErrorId(@() r(tc.mm, src, 'Shadow', ones(tc.mm.n, 2, 2) + 0.1i), 'NonGravForces:radiationPanelForce:numericComplex');
            tc.verifyErrorId(@() r(tc.mm, src, 'Shadow', ones(tc.mm.n, 2, 2, 2)), 'NonGravForces:radiationPanelForce:inputShape');
        end
        function thermalRecoilContract(tc)
            T = 280 + 20 * rand(tc.mm.n, 4);
            [F, info] = NonGravForces.kernel.thermalRecoil(tc.mm, T);
            tc.verifySize(F, [3 tc.mm.n 4]); tc.verifySize(info.emitted_W_m2, [tc.mm.n 4]); tc.verifySize(info.emittedPower_W, [1 4]);
            t = @(varargin) NonGravForces.kernel.thermalRecoil(varargin{:});
            tc.verifyErrorId(@() t(struct(), T), 'NonGravForces:thermalRecoil:inputMacro');
            tc.verifyErrorId(@() t(tc.mm, T(1:3, :)), 'NonGravForces:thermalRecoil:inputShape');
            tc.verifyErrorId(@() t(tc.mm, -T), 'NonGravForces:thermalRecoil:inputRange');
            tc.verifyErrorId(@() t(tc.mm, T + 1i), 'NonGravForces:thermalRecoil:numericComplex');
            T(2, 3) = NaN; tc.verifyErrorId(@() t(tc.mm, T), 'NonGravForces:thermalRecoil:numericNaN');
        end
        function assembleContract(tc)
            Fk = randn(3, tc.mm.n, 5);
            [F, tau, info] = NonGravForces.kernel.assemble(Fk, tc.mm);
            tc.verifySize(F, [3 5]); tc.verifySize(tau, [3 5]); tc.verifySize(info.lever_m, [3 tc.mm.n]); tc.verifyEqual(info.K, 5);
            [~, tau2] = NonGravForces.kernel.assemble(Fk, tc.mm, 'CentreOfMass_m', [0.1; 0; 0]); tc.verifySize(tau2, [3 5]);
            a = @(varargin) NonGravForces.kernel.assemble(varargin{:});
            tc.verifyErrorId(@() a(Fk, struct()), 'NonGravForces:assemble:inputMacro');
            tc.verifyErrorId(@() a(Fk(:, 1:3, :), tc.mm), 'NonGravForces:assemble:inputShape');
            tc.verifyErrorId(@() a(Fk, tc.mm, 'CentreOfMass_m', [1 2 3]), 'NonGravForces:assemble:inputShape');
            tc.verifyErrorId(@() a(Fk + 1e-9i, tc.mm), 'NonGravForces:assemble:numericComplex');
            tc.verifyErrorId(@() a(Fk, tc.mm, 'CentreOfMass_m', [0; 0; 1i]), 'NonGravForces:assemble:numericComplex');
            Fk(1) = Inf; tc.verifyErrorId(@() a(Fk, tc.mm), 'NonGravForces:assemble:numericNaN');
        end
        function bodyTorquesContract(tc)
            r = 6.87e6 * [1 0 0.6; 0 1 0.8; 0 0 0]; B = 3e-5 * randn(3, 3); m = [0.1; -0.2; 0.3];
            [tau, info] = NonGravForces.kernel.bodyTorques(tc.mm, r, 'GravityGradient', true, 'Magnetic', true, 'Bbody_T', B, 'Dipole_Am2', m);
            tc.verifySize(tau, [3 3]); tc.verifyEqual(tau, info.gravityGradient + info.magnetic); tc.verifyTrue(info.enabled.gravityGradient);
            [tau0, info0] = NonGravForces.kernel.bodyTorques(tc.mm, r); tc.verifyEqual(tau0, zeros(3, 3)); tc.verifyFalse(info0.enabled.magnetic);
            b = @(varargin) NonGravForces.kernel.bodyTorques(varargin{:});
            tc.verifyErrorId(@() b(struct(), r, 'GravityGradient', true), 'NonGravForces:bodyTorques:inputMacro');
            noI = NonGravForces.geom.boxWing([1 1 1], struct('bus', struct('vis', [0.34 0.40 0.26], 'ir', [0.62 0.23 0.15])));
            tc.verifyErrorId(@() b(noI, r, 'GravityGradient', true), 'NonGravForces:bodyTorques:inputMacro');
            tc.verifyErrorId(@() b(tc.mm, r(1:2, :)), 'NonGravForces:bodyTorques:inputShape');
            tc.verifyErrorId(@() b(tc.mm, r, 'Magnetic', true), 'NonGravForces:bodyTorques:inputMagnetic');
            tc.verifyErrorId(@() b(tc.mm, r, 'Magnetic', true, 'Bbody_T', B(:, 1:2), 'Dipole_Am2', m), 'NonGravForces:bodyTorques:inputShape');
            tc.verifyErrorId(@() b(tc.mm, zeros(3, 1), 'GravityGradient', true), 'NonGravForces:bodyTorques:inputRange');
            tc.verifyErrorId(@() b(tc.mm, r, 'GM', -1), 'NonGravForces:bodyTorques:inputRange');
            tc.verifyErrorId(@() b(tc.mm, [r(:, 1:2) [NaN; 0; 0]]), 'NonGravForces:bodyTorques:numericNaN');
        end
    end

    % ===================================================================== reference
    methods (Test, TestTags = {'reference'})
        function partialsReference(tc)
            % Richardson-extrapolated central differences of the force itself: an independent
            % numerical route to the same derivative. A complex step is impossible here and the
            % toolbox says so rather than pretending: MATLAB's erf and erfc raise notFullReal on
            % a complex argument and abs/vecnorm discard the imaginary part (measured 2026-09-08).
            [rho, sp, T] = tc.gas(3);
            vb = 7600 * [1 0.99 0.98; 0.02 0.05 0.1; -0.01 0 0.02]; vb = vb ./ vecnorm(vb) * 7600;
            rich = @(f, h) (4 * (f(h) - f(-h)) / (2 * h) - (f(2*h) - f(-2*h)) / (4 * h)) / 3;
            rel = @(a, b) max(abs(a(:) - b(:))) / max(abs(b(:)));
            args = {'Rho_kg_m3', rho, 'Species', sp, 'T_K', T, 'VrelBody_m_s', vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300};
            dA = NonGravForces.kernel.partials("drag", "alpha", tc.mm, args{:});
            fa = @(d) NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, vb, 'Model', "sentman", 'Alpha', 0.85 + d, 'Tw_K', 300);
            tc.verifyBoundAndRecord("d(drag)/d(alpha) vs Richardson central differences", rel(dA, rich(fa, 1e-4)), 1e-9, "-", "the extrapolation's own truncation dominates; measured 1e-12");
            U0 = vecnorm(vb);
            dU = NonGravForces.kernel.partials("drag", "speed", tc.mm, args{:});
            fu = @(d) NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, vb .* ((U0 + d) ./ U0), 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            tc.verifyBoundAndRecord("d(drag)/d(speed) vs Richardson central differences", rel(dU, rich(fu, 1e-2)), 1e-9, "-", "measured 7e-11");
            dR = NonGravForces.kernel.partials("drag", "densityScale", tc.mm, args{:});
            fr = @(d) NonGravForces.kernel.dragPanelForce(tc.mm, rho * (1 + d), sp * (1 + d), T, vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            tc.verifyBoundAndRecord("d(drag)/d(densityScale) vs Richardson", rel(dR, rich(fr, 1e-5)), 1e-9, "-", "measured 2e-11");
            src = tc.pointSource([0.3; -0.4; sqrt(0.75)], 4.56e-6, "vis");
            dP = NonGravForces.kernel.partials("radiation", "pressureScale", tc.mm, 'Sources', src);
            fp = @(d) NonGravForces.kernel.radiationPanelForce(tc.mm, tc.scaledSource(src, 1 + d));
            tc.verifyBoundAndRecord("d(radiation)/d(pressureScale) vs Richardson", rel(dP, rich(fp, 1e-5)), 1e-9, "-", "measured 8e-11");
            Tp = 280 + 20 * cos((1:tc.mm.n)') + zeros(tc.mm.n, 3);
            dT = NonGravForces.kernel.partials("thermal", "temperature", tc.mm, 'Tpanel_K', Tp);
            ft = @(d) NonGravForces.kernel.thermalRecoil(tc.mm, Tp + d);
            tc.verifyBoundAndRecord("d(thermal)/d(temperature) vs Richardson", rel(dT, rich(ft, 1e-3)), 1e-9, "-", "measured 2e-11");
        end
        function partialsBranchesReference(tc)
            % The branches partialsReference leaves out (numerics review L-002, 2026-12-04): maxwell, a
            % flow shadow whose number, normal and tangential ratios differ from each other, from
            % plate to plate and from SPECIES TO SPECIES (uniform ratios cannot see an index shift or
            % a swapped pair), a plain fraction, a two-state surface with and without the flow
            % shadow, and constantCd. Oracle: Richardson-extrapolated central differences of
            % dragPanelForce itself, with the shadow and the accommodation held fixed exactly as
            % partials holds them.
            [rho, sp, T] = tc.gas(3); N = tc.mm.n;
            vb = 7600 * [1 0.99 0.98; 0.02 0.05 0.1; -0.01 0 0.02]; vb = vb ./ vecnorm(vb) * 7600;
            rich = @(f, h) (4 * (f(h) - f(-h)) / (2 * h) - (f(2*h) - f(-2*h)) / (4 * h)) / 3;
            rel = @(a, b) max(abs(a(:) - b(:))) / max(abs(b(:)));
            j3 = reshape(1:8, 1, 1, 8); pl = (1:N)'; ep = 0.01 * (1:3);
            G = struct('kind', "flow", 'beam', 0.6 + 0.03 * pl + ep, ...
                'number', 0.25 + 0.06 * j3 + 0.01 * pl + ep, 'normal', 0.90 - 0.05 * j3 + 0.004 * pl + ep, ...
                'tangential', 0.40 + 0.07 * j3 - 0.015 * pl - ep);
            f = 0.3 + 0.05 * pl + 0.1 * ep;
            two = struct('model', "walker2014", 'alpha', ones(1, 3), 'coverage', [0.3 0.6 0.9], 'alphaSubstrate', [0.2 0.25 0.3]);
            cfg = {{'Model', "maxwell", 'Alpha', 0.85, 'Tw_K', 300, 'SpecularFraction', 0.2}, ...
                   {'Model', "maxwell", 'Alpha', 0.85, 'Tw_K', 300, 'SpecularFraction', 0.2, 'Shadow', G}, ...
                   {'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300, 'Shadow', G}, ...
                   {'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300, 'Shadow', f}, ...
                   {'Model', "sentman", 'Alpha', two, 'Tw_K', 300}, ...
                   {'Model', "sentman", 'Alpha', two, 'Tw_K', 300, 'Shadow', G}, ...
                   {'Model', "constantCd", 'Cd', 2.3, 'Shadow', G}};
            U0 = vecnorm(vb); base = {'Rho_kg_m3', rho, 'Species', sp, 'T_K', T, 'VrelBody_m_s', vb};
            worstU = 0;
            for i = 1:numel(cfg)
                a = cfg{i};
                dU = NonGravForces.kernel.partials("drag", "speed", tc.mm, base{:}, a{:});
                fu = @(d) NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, vb .* ((U0 + d) ./ U0), a{:});
                worstU = max(worstU, rel(dU, rich(fu, 1)));
            end
            tc.verifyBoundAndRecord("d(drag)/d(speed) vs Richardson, seven untested branches", worstU, 1e-9, "-", ...
                "species-varying flow ratios, fraction, two-state, maxwell, constantCd; review measured 6e-13 to 1.5e-12");
            worstA = 0;
            for i = [1 2 3 4]
                a = cfg{i};
                dA = NonGravForces.kernel.partials("drag", "alpha", tc.mm, base{:}, a{:});
                fa = @(d) NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, vb, a{1:2}, 'Alpha', 0.85 + d, a{5:end});
                worstA = max(worstA, rel(dA, rich(fa, 1e-4)));
            end
            tc.verifyBoundAndRecord("d(drag)/d(alpha) vs Richardson, flow / fraction / maxwell", worstA, 1e-9, "-", ...
                "the re-emitted part scales with the NUMBER ratio, the tangential with its own; truncation of the difference at h = 1e-4");
        end
        function gsiCoefficientsReference(tc)
            % kinetic-theory integration (Simpson, no erf) vs the closed forms; oracle error < 1e-10
            o = tc.oracle; Tinf = 1000;
            [Cp, Ct, info] = NonGravForces.kernel.gsiCoefficients("sentman", o.s, deg2rad(o.theta_deg), o.alpha, o.twRatio * Tinf, Tinf);
            Cps = NonGravForces.kernel.gsiCoefficients("maxwell", o.s, deg2rad(o.theta_deg), o.alpha, o.twRatio * Tinf, Tinf, 'SpecularFraction', 1);
            tc.verifyBoundAndRecord("sentman Cp vs kinetic-theory oracle (105 cases)", max(abs(Cp - o.Cp)), 1e-12, "-", "oracle Simpson error ~1e-13, coefficients up to 7.8; measured 4e-14");
            tc.verifyBoundAndRecord("sentman Ctau vs oracle", max(abs(Ct - o.Ctau)), 1e-12, "-", "measured 1.2e-14");
            tc.verifyBoundAndRecord("drag projection Cp g + Ctau l vs oracle CD", max(abs(info.CD - o.CD)), 1e-12, "-", "measured 4e-14");
            tc.verifyBoundAndRecord("lift projection Cp l - Ctau g vs oracle CL", max(abs(info.CL - o.CL)), 1e-12, "-", "measured 1e-14");
            tc.verifyBoundAndRecord("specular (maxwell sigma = 1) Cp vs oracle", max(abs(Cps - o.Cp_spec)), 1e-12, "-", "measured 5e-14");
            % the drag projection equals Doornbos' (2011) published C_D form: P/sqrt(pi) + gamma Q Z + gamma/2 vre (gamma sqrt(pi) Z + P)
            g = cos(deg2rad(o.theta_deg)); P = exp(-(g .* o.s).^2) ./ o.s; Z = 1 + erf(g .* o.s); Q = 1 + 1 ./ (2 * o.s.^2);
            vr = sqrt(0.5 * (1 + o.alpha .* (2 * o.twRatio ./ o.s.^2 - 1)));
            CDdoornbos = P / sqrt(pi) + g .* Q .* Z + 0.5 * g .* vr .* (g * sqrt(pi) .* Z + P);
            tc.verifyBoundAndRecord("Cp g + Ctau l vs Doornbos C_D closed form", max(abs(info.CD - CDdoornbos)), 1e-14, "-", "algebraic identity, rounding only");
            % the predecessor's defect D1 (shear divided by s, not s^2) is not reproduced: at s = 8 the wrong form is off by ~s
            i = find(o.s == 8 & o.theta_deg == 60 & o.alpha == 0.85);
            wrong = sin(deg2rad(60)) * (1 ./ o.s(i) + g(i) .* Z(i));    % P/sqrt(pi) replaced by 1/s: the v1 grouping
            tc.verifyGreaterThan(abs(wrong - o.Ctau(i)) / o.Ctau(i), 0.05, 'the D1 regression must be distinguishable from the correct value');
        end
        function accommodationReference(tc)
            % Oracle: tools/pyxcheck/accommodation_check.py, a standard-library evaluation of BOTH published Pilinski fits
            % (2010 paper eq. 8, K = 7.50e-17 m^3/K; 2011 thesis eq. 7.1, K = 4.98e-17) and of Paul et al. (2022) eqs. 10-13,
            % written from the source texts by an agent that did not open this toolbox (T9), over 12 thermosphere cases from
            % 1e12 to 1e17 m^-3 of atomic oxygen and both substrate masses in circulation. Ar and anomalous O are in the
            % inputs and must not enter the mean mass.
            % Bound: the same closed forms in two languages, rounding only; the oracle's mass conversion through N_A u
            % (0.99999999965e-3 kg/mol) is the same as this toolbox's, so 1e-13 relative covers every column.
            T = readtable(fullfile(tc.root, 'tools', 'pyxcheck', 'accommodation_oracle.csv'));
            sp = [T.He T.O T.N2 T.O2 T.Ar T.H T.N T.Oanom]';
            worst = 0; worstS0 = 0; worstTh = 0;
            for i = 1:height(T)
                a10 = NonGravForces.kernel.accommodation("pilinski2010", sp(:, i), T.T_K(i));
                a11 = NonGravForces.kernel.accommodation("pilinski2011", sp(:, i), T.T_K(i));
                [aw, iw] = NonGravForces.kernel.accommodation("walker2014", sp(:, i), T.T_K(i), 'SurfaceMass_amu', T.surfaceMass_amu(i));
                got = [a10.alpha, a11.alpha, aw.coverage, aw.alphaSubstrate, iw.pressureO_Pa, iw.meanMass_amu];
                ref = [T.alpha_pilinski2010(i), T.alpha_pilinski2011(i), T.coverage_walker2014(i), T.alphaSubstrate_walker2014(i), T.PO_Pa(i), T.meanMass_amu(i)];
                worst = max(worst, max(abs(got - ref) ./ abs(ref)));
                % SESAM's pressure and substrate columns are closed forms on both sides, so they
                % belong in the same bound as everything above.
                [as_, is_] = NonGravForces.kernel.accommodation("sesam", sp(:, i), T.T_K(i), 'RelativeSpeed_m_s', T.relativeSpeed_ms(i));
                gotS = [is_.pressureO_Pa, as_.alphaSubstrate];
                refS = [T.PO_sesam_Pa(i), T.alphaSubstrate_sesam(i)];
                worst = max(worst, max(abs(gotS - refS) ./ abs(refS)));
                % ... but the sticking coefficient is NOT: the oracle INTEGRATES eq. (26a)
                % numerically where this toolbox evaluates eq. (26b) in closed form, so agreement
                % here is evidence that the closed form IS the integral it claims to be, which is
                % the only claim worth making about a transcription from a scanned paper.
                worstS0 = max(worstS0, abs(is_.stickingCoefficient - T.sticking_sesam(i)));
                worstTh = max(worstTh, abs(as_.coverage - T.coverage_sesam(i)));
            end
            tc.verifyBoundAndRecord("accommodation vs the independent formula oracle (12 cases, 8 columns)", worst, 1e-13, "-", "closed forms evaluated twice; rounding only");
            tc.verifyBoundAndRecord("SESAM sticking coefficient: closed form (26b) against quadrature of its definition (26a)", worstS0, 1e-9, "-", ...
                "composite Simpson on 20000 panels of a Gaussian times a linear factor; the quadrature error dominates and is O(h^4), not the closed form's rounding");
            tc.verifyBoundAndRecord("SESAM coverage from the quadrature sticking coefficient", worstTh, 1e-9, "-", ...
                "the isotherm has |dtheta/d(K P)| <= 1, so it inherits the bound above and cannot amplify it");
            % AND THE SWEEP MUST CROSS THE TRANSITION. SESAM exists to make adsorption fall with
            % incident energy; a case set that sat at one speed would check a near-constant and
            % would pass with the entire energy dependence deleted.
            tc.verifyLessThan(min(T.sticking_sesam), 1e-3, 'the oracle cases must reach the regime where nothing sticks');
            tc.verifyGreaterThan(max(T.sticking_sesam), 0.999, 'the oracle cases must reach the regime where everything sticks');
            % THE TWO FITS MUST NOT BE THE SAME NUMBER. A copy-paste that gave both options one constant would
            % pass every bound above, because each column would still match its own oracle entry only if the
            % oracle were wrong too. This pins the separation at the ratio the two K values imply.
            mid = NonGravForces.kernel.accommodation("pilinski2010", sp(:, 6), T.T_K(6));
            mid11 = NonGravForces.kernel.accommodation("pilinski2011", sp(:, 6), T.T_K(6));
            ratio = (mid.alpha / (1 - mid.alpha)) / (mid11.alpha / (1 - mid11.alpha));   % = K2010 / K2011 exactly
            tc.verifyBoundAndRecord("pilinski2010 / pilinski2011 odds ratio equals the ratio of the two K", ...
                abs(ratio - 7.50e-17 / 4.98e-17) / (7.50e-17 / 4.98e-17), 1e-13, "-", ...
                "alpha/(1-alpha) = K n_O T, so the odds ratio is K2010/K2011 = 1.5060 independently of the state");
        end
        function gsiCoefficientsPublishedPlate(tc)
            % THE FIRST ORACLE FOR THIS CHAIN THAT THIS PROJECT DID NOT WRITE. Every other one --
            % the ngfkernel mirror, Sentman's incident closed forms -- is this project's own reading,
            % so a shared misreading would survive all of them. Walker, Mehta & Koller (2014, JSR
            % 51(5) 1522, eq. 12) print a closed-form drag coefficient for a flat plate under diffuse
            % reflection with incomplete accommodation; tools/pyxcheck/dria_plate_check.py evaluates it.
            %
            % AT alpha = 1 IT IS AN IDENTITY. Their sqrt(T_kr/T_inf)/s and this toolbox's
            % Doornbos-form v_re/v_in are sqrt((2/3)(1-a) + 2 a k T_s/(m U^2)) and
            % sqrt((1/2)(1-a) + 2 a k T_w/(m U^2)): the same number when a = 1, and a different
            % treatment of the unaccommodated fraction below it. So the a = 1 rows are asserted to
            % rounding and the rest are MEASURED and recorded -- a modelling difference is not an error
            % and must not be bounded as if it were one.
            T = readtable(fullfile(tc.root, 'tools', 'pyxcheck', 'dria_plate_oracle.csv'));
            worstOne = 0; worstBelow = 0;
            for i = 1:height(T)
                % theta = 0 is normal incidence, where the tangential coefficient vanishes and the
                % plate's drag coefficient IS the normal coefficient.
                cp = NonGravForces.kernel.gsiCoefficients("sentman", T.s(i), 0, T.alpha(i), T.Tw_K(i), T.Tinf_K(i));
                rel = abs(cp - T.cd_walker(i)) / T.cd_walker(i);
                if T.alpha(i) == 1
                    worstOne = max(worstOne, rel);
                else
                    worstBelow = max(worstBelow, rel);
                end
            end
            tc.verifyBoundAndRecord("plate Cp vs Walker et al. (2014) eq. 12 at full accommodation (3 speed ratios)", ...
                worstOne, 1e-14, "-", "the two formulations are algebraically the same number at alpha = 1; rounding only");
            tc.verifyBoundAndRecord("...and the convention difference below it (alpha 0.95 down to 0, RECORDED)", ...
                worstBelow, 0.07, "-", ...
                "NOT an error: 1/2 of the unaccommodated fraction in the energy-flux form against 2/3 in a 3-DOF kinetic temperature; 2.4 % at alpha 0.9, 5.6 % at alpha 0, measured 2026-09-16");
        end
        function dragPanelForceReference(tc)
            % Woeske (2019) eq. 5.20 with the projected area as reference: the constantCd plate sum reproduces it
            v = [7600; 30; -20]; rho = 1e-12;
            F = NonGravForces.kernel.dragPanelForce(tc.mm, rho, [], [], v, 'Model', "constantCd", 'Cd', 2.2);
            Ft = NonGravForces.kernel.assemble(F, tc.mm);
            Aproj = sum(tc.mm.A(:) .* max(tc.mm.N' * v / norm(v), 0));
            want = -0.5 * rho * 2.2 * Aproj * norm(v) * v;
            tc.verifyBoundAndRecord("constantCd plate sum vs eq. 5.20", norm(Ft - want) / norm(want), 1e-14, "-", "8-term sum, rounding only; measured 1e-16");
            % Sentman on the GRACE-FO panels at s ~ 8: the effective drag coefficient on the projected area lies in the published 3.2-3.8 band (Doornbos 2011 Fig. 4.8 for GRACE with Sentman)
            [rho, sp, T] = tc.gas(1);
            Fs = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            Fst = NonGravForces.kernel.assemble(Fs, tc.mm);
            cdEff = norm(Fst) / (0.5 * rho * norm(v)^2 * Aproj);
            tc.verifyGreaterThan(cdEff, 3.2); tc.verifyLessThan(cdEff, 3.8);
            tc.verifyBoundAndRecord("GRACE-FO Sentman Cd on the projected area (deviation from 3.5)", abs(cdEff - 3.5), 0.3, "-", "published band 3.2-3.8 at s = 7.9; measured 3.59");
        end
        function radiationPanelForceReference(tc)
            % sphere of tangent plates: absorbing Cr = 1, Lambert Cr = 1 + 4/9 delta, specular Cr = 1 (standard results)
            n = 4000; d = [0.3; -0.4; sqrt(0.75)]; P = 4.56e-6; F0 = P * pi;
            cr = @(vis) -dot(NonGravForces.kernel.assemble(NonGravForces.kernel.radiationPanelForce(tc.sphere(n, vis), tc.pointSource(d, P, "vis")), tc.sphere(n, vis)), d) / F0;
            tc.verifyBoundAndRecord("absorbing sphere Cr - 1", abs(cr([1 0 0]) - 1), 1e-4, "-", "Fibonacci lattice of 4000 plates, discretisation ~1/n; measured 3.8e-5");
            tc.verifyBoundAndRecord("Lambert sphere Cr - (1 + 4/9)", abs(cr([0 0 1]) - (1 + 4 / 9)), 1e-4, "-", "measured 3.8e-5");
            tc.verifyBoundAndRecord("specular sphere Cr - 1", abs(cr([0 1 0]) - 1), 1e-4, "-", "measured 1e-6");
        end
        function thermalRecoilReference(tc)
            % Stefan-Boltzmann with CODATA 2018: a black 1 m^2 plate at 300 K emits 459.30 W and recoils with (2/3) P / c
            o = struct('bus', struct('vis', [0.34 0.40 0.26], 'ir', [1 0 0]));
            bw = NonGravForces.geom.boxWing([1 1 1], o);
            [F, info] = NonGravForces.kernel.thermalRecoil(bw, 300 * ones(6, 1));
            tc.verifyBoundAndRecord("emitted flux of a black plate at 300 K vs sigma T^4", abs(info.emitted_W_m2(1) - 5.670374419e-8 * 300^4), 1e-9, "W/m^2", "CODATA 2018 sigma, exact arithmetic");
            tc.verifyBoundAndRecord("recoil of the +x plate vs (2/3) sigma T^4 A / c", abs(norm(F(:, 1, 1)) - (2 / 3) * 459.2999 / 299792458), 1e-11, "N", "published 459.3 W/m^2 to 4 digits");
            tc.verifyBoundAndRecord("cube at uniform temperature: net recoil", norm(sum(F(:, :, 1), 2)), 1e-20, "N", "opposite faces cancel exactly");
        end
        function bodyTorquesReference(tc)
            % Wertz (1978) eq. 17-30: tau_x = 3 GM / r^3 (I3 - I2) sin(phi) cos(phi) for r in the y-z plane and a diagonal inertia
            I = diag([100 500 700]);
            o = struct('bus', struct('vis', [0.34 0.40 0.26], 'ir', [0.62 0.23 0.15]));
            bw = NonGravForces.geom.boxWing([1 1 1], o);
            pl = bw.panels; mmI = NonGravForces.geom.MacroModel(pl, 'Name', "diag", 'Inertia', I);
            GM = referenceSystem.iersConstants().gmEarth; rr = 6.87e6; phi = 0.3;
            r = rr * [0; sin(phi); cos(phi)];
            tau = NonGravForces.kernel.bodyTorques(mmI, r, 'GravityGradient', true);
            want = [3 * GM / rr^3 * (700 - 500) * sin(phi) * cos(phi); 0; 0];
            tc.verifyBoundAndRecord("gravity-gradient torque vs Wertz eq. 17-30", norm(tau - want) / norm(want), 1e-14, "-", "closed form, rounding only");
            tc.verifyBoundAndRecord("gravity-gradient torque magnitude at 490 km", abs(norm(want) - 2.0824e-4) / 2.0824e-4, 1e-3, "-", "hand calculation: 3 GM/r^3 = 3.688e-6 s^-2, x 200 kg m^2 x sin(0.3) cos(0.3) = 2.0824e-4 N m");
        end
    end

    % ===================================================================== precision
    methods (Test, TestTags = {'precision'})
        function partialsPrecision(tc)
            % The linear parameters have exact derivatives: the force itself, bitwise.
            [rho, sp, T] = tc.gas(2);
            vb = 7600 * [1 0.99; 0.02 0.05; -0.01 0]; vb = vb ./ vecnorm(vb) * 7600;
            args = {'Rho_kg_m3', rho, 'Species', sp, 'T_K', T, 'VrelBody_m_s', vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300};
            F = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            dR = NonGravForces.kernel.partials("drag", "densityScale", tc.mm, args{:});
            tc.verifyBoundAndRecord("d(drag)/d(densityScale) minus the force", max(abs(dR - F), [], 'all'), 0, "N", "the force is linear in the density: the derivative IS the force, bitwise");
            src = tc.pointSource([0; 0; 1], 4.56e-6, "vis");
            Fr = NonGravForces.kernel.radiationPanelForce(tc.mm, src);
            dP = NonGravForces.kernel.partials("radiation", "pressureScale", tc.mm, 'Sources', src);
            tc.verifyBoundAndRecord("d(radiation)/d(pressureScale) minus the force", max(abs(dP - Fr), [], 'all'), 0, "N", "as above, bitwise");
            Tp = 300 + zeros(tc.mm.n, 2);
            Ft = NonGravForces.kernel.thermalRecoil(tc.mm, Tp);
            dT = NonGravForces.kernel.partials("thermal", "temperature", tc.mm, 'Tpanel_K', Tp);
            tc.verifyBoundAndRecord("d(thermal)/d(T) minus 4F/T", max(abs(dT - 4 * Ft / 300), [], 'all'), 1e-30, "N/K", "a T^4 law differentiated once");
        end
        function gsiCoefficientsPrecision(tc)
            % hyperthermal limit at s = 1e4: Cp -> 2 g^2, Ctau -> 2 g l up to the re-emission sqrt(pi) sqrt(Tw/(Tinf s^2)) g and 1/(2 s^2)
            th = linspace(0, pi / 2, 9); s = 1e4; Tw = 300; Tinf = 1000;
            [Cp, Ct] = NonGravForces.kernel.gsiCoefficients("sentman", s, th, 1, Tw, Tinf);
            bound = (sqrt(pi) * sqrt(Tw / (Tinf * s^2)) + 1 / s^2) * (1 + 1e-9);
            tc.verifyBoundAndRecord("hyperthermal Cp - 2 g^2", max(abs(Cp - 2 * cos(th).^2)), bound, "-", "re-emission term sqrt(pi) sqrt(Tw/Tinf)/s = 9.71e-5 plus 1/s^2, exact to 1e-9 after the alpha bracket rewrite (was 4e-9 off); measured 9.709e-5");
            tc.verifyBoundAndRecord("hyperthermal Ctau - 2 g l", max(abs(Ct - 2 * cos(th) .* sin(th))), 1e-4, "-", "P/sqrt(pi) l = 5.6e-5 at s = 1e4; measured 5.64e-5");
            % static gas (s -> 0), head-on, Tw = Tinf: the plate feels the full gas pressure n k T = rho cbar^2 / 2, i.e. Cp (1/2) s^2 -> 1/2
            s0 = 1e-3; Cp0 = NonGravForces.kernel.gsiCoefficients("sentman", s0, 0, 1, 1000, 1000);
            tc.verifyBoundAndRecord("static-gas pressure limit Cp s^2/2 - 1/2", abs(Cp0 * 0.5 * s0^2 - 0.5), 2 * s0, "-", "first-order term in s (bulk drift), oracle 0.501 at s = 1e-3");
            % head-on at s = 8, alpha = 1, Tw = 300, Tinf = 1000: 2 + 1/64 + sqrt(pi) sqrt(0.6/64)/... = 2.136977 (help example)
            Cp8 = NonGravForces.kernel.gsiCoefficients("sentman", 8, 0, 1, 300, 1000);
            tc.verifyBoundAndRecord("head-on s = 8 example value", abs(Cp8 - (2 + 1 / 64 + sqrt(pi) * sqrt(0.5 * 0.6 / 64))), 1e-15, "-", "closed form in the help text");
        end
        function gsiCoefficientsLeewardPrecision(tc)
            % The leeward incident normal coefficient is a difference of two terms that cancel to
            % exp(-s^2) of their size, so its RELATIVE error is not 1e-15 (numerics review N-2,
            % 2026-12-04; HANDOVER O-20). Oracle: at gamma = -1 it is
            % e^{-s^2}/(s sqrt(pi)) [(S - 1) + S/(2 s^2)], S the asymptotic series of
            % s sqrt(pi) erfcx(s) summed to its smallest term (truncation far below 1e-30 here).
            worstRel = 0; worstAbs = 0;
            for s = [7.5 10 15]
                n = 0:60; term = (-1).^n .* [1 cumprod(2 * (1:60) - 1)] ./ (2 * s^2).^n;
                [~, imin] = min(abs(term)); term = term(1:imin - 1);
                want = exp(-s^2) / (s * sqrt(pi)) * (sum(term(2:end)) + sum(term) / (2 * s^2));
                [~, ~, gi] = NonGravForces.kernel.gsiCoefficients("sentman", s, pi, 1, 300, 1000);
                worstRel = max(worstRel, abs(gi.CpIncident - want) / want);
                worstAbs = max(worstAbs, abs(gi.CpIncident));
            end
            tc.verifyBoundAndRecord("leeward incident Cp, gamma = -1, s = 7.5/10/15: relative error", worstRel, 1e-10, "-", ...
                "cancellation of two terms to exp(-s^2) of their size; review measured 2.5e-11 at s = 15 (the help states it)");
            tc.verifyBoundAndRecord("leeward incident Cp, gamma = -1: its absolute size", worstAbs, 1e-28, "-", ...
                "the relative error sits on a coefficient below 1e-29, so the force is unaffected");
        end
        function dragPanelForceShadowAssemblyPrecision(tc)
            % (1) THE ASSEMBLY under a flow shadow whose number (fN), normal (fP) and tangential (fT)
            % ratios differ from each other and from species to species (numerics review L-003: with
            % uniform ratios a swapped fP/fN pair passed). Oracle: the force built here plate by plate
            % and species by species from gsiCoefficients' parts,
            %   F_k = (1/2) U^2 A_k sum_j rho_j [(fP Cp_inc + fN Cp_re)(-n_k) + fT Ctau t_k].
            [rho, sp, T] = tc.gas(3); N = tc.mm.n; K = 3;
            v = [7600 7600 7500; 10 -30 0; -5 0 20];
            j3 = reshape(1:8, 1, 1, 8); pl = (1:N)'; ep = 0.01 * (1:K);
            fN = 0.30 + 0.05 * j3 + 0.010 * pl + ep;
            fP = 0.95 - 0.06 * j3 + 0.005 * pl + ep;
            fT = 0.50 + 0.04 * j3 - 0.020 * pl - ep;
            S = struct('kind', "flow", 'beam', 0.7 * ones(N, K), 'number', fN, 'normal', fP, 'tangential', fT);
            ka = {'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300};
            F = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, ka{:}, 'Shadow', S);
            mass = tc.c.speciesMass / tc.c.NA; tdir = tc.tangentialDirections(v);
            W = zeros(3, N, K);
            for k = 1:K
                U = norm(v(:, k)); u = v(:, k) / U;
                for p = 1:N
                    n = tc.mm.N(:, p); th = atan2(norm(cross(n, u)), n' * u);
                    acc = zeros(3, 1);
                    for j = 1:8
                        rj = sp(j, k) * mass(j);
                        if rj == 0, continue; end
                        s = U / sqrt(2 * tc.c.kB * T(k) / mass(j));
                        [~, Ct, gi] = NonGravForces.kernel.gsiCoefficients("sentman", s, th, 0.85, 300, T(k));
                        acc = acc + rj * ((fP(p, k, j) * gi.CpIncident + fN(p, k, j) * gi.CpReemitted) * (-n) + fT(p, k, j) * Ct * tdir(:, p, k));
                    end
                    W(:, p, k) = 0.5 * U^2 * tc.mm.A(p) * acc;
                end
            end
            tc.verifyBoundAndRecord("flow-shadow force with species-varying fN ~= fP ~= fT vs the hand assembly", ...
                max(abs(F - W), [], 'all') / max(abs(W), [], 'all'), 1e-13, "-", ...
                "the same parts summed in another order: rounding only");
            % (2) info.Cp / info.Ctau INCLUDE every form of shadow (review N-1: a plain fraction was
            % left out of them until 2026-12-04, the flow ratios were not), so the force is
            % (1/2) U^2 A rhoSpecies [Cp (-n) + Ctau t] whatever the shadow.
            f = 0.2 + 0.07 * pl + 0.1 * ep;
            [~, i0] = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, ka{:});
            [Ff, i1] = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, ka{:}, 'Shadow', f);
            tc.verifyBoundAndRecord("info.Cp under a plain fraction vs the unshadowed Cp times the fraction", ...
                max(abs(i1.Cp - i0.Cp .* f), [], 'all') / max(abs(i0.Cp), [], 'all'), 1e-15, "-", "one reassociation");
            [Fc, ic] = NonGravForces.kernel.dragPanelForce(tc.mm, rho, [], [], v, 'Model', "constantCd", 'Cd', 2.3, 'Shadow', S);
            worst = 0;
            for pair = {{Ff, i1}, {Fc, ic}}
                Fx = pair{1}{1}; ix = pair{1}{2};
                R = zeros(3, N, K);
                for k = 1:K
                    for p = 1:N
                        R(:, p, k) = 0.5 * norm(v(:, k))^2 * tc.mm.A(p) * ix.rhoSpecies_kg_m3(k) * ...
                            (ix.Cp(p, k) * (-tc.mm.N(:, p)) + ix.Ctau(p, k) * tdir(:, p, k));
                    end
                end
                worst = max(worst, max(abs(Fx - R), [], 'all') / max(abs(Fx), [], 'all'));
            end
            tc.verifyBoundAndRecord("force rebuilt from info.Cp/Ctau, fraction and constantCd beam shadow", worst, 1e-14, "-", ...
                "the reported coefficients carry the shadow, so they rebuild the force to rounding");
        end
        function accommodationPrecision(tc)
            % The published forms at the points where they are exact: K x = 1 gives 1/2, and a gas whose mean molecular mass
            % equals the substrate's gives alpha_s = 3/4 (mu = 1). Bounds are rounding of one product and one quotient.
            c = tc.c; T = [900 1100];
            % Each fit is pinned at ITS OWN unit argument: the state where alpha = 1/2 moves with K, so a
            % test that hard-codes one constant measures the constant and not the formula. Until 2026-09-16
            % this line carried 4.98e-17 and would have passed silently had pilinski2010 kept the wrong K.
            for kv = [7.50e-17, 4.98e-17]
                name = "pilinski2010"; if kv == 4.98e-17, name = "pilinski2011"; end
                sp = zeros(8, 2); sp(2, :) = 1 ./ (kv * T);                       % K n_O T = 1
                ap = NonGravForces.kernel.accommodation(name, sp, T);
                tc.verifyBoundAndRecord(name + " at K n_O T = 1", max(abs(ap.alpha - 0.5)), 4 * eps, "-", "x/(1 + x) at x = 1 to rounding");
            end
            sp = zeros(8, 2); sp(4, :) = 1e20; sp(2, :) = 1 ./ (1.44e6 * c.kB * T);   % K_L P_O = 1 (n_O ~ 6e16); O2 at 1e20 dominates the mean mass
            mO2 = c.speciesMass(4) / c.NA / c.amu;
            aw = NonGravForces.kernel.accommodation("walker2014", sp, T, 'SurfaceMass_amu', mO2);
            tc.verifyBoundAndRecord("walker2014 coverage at K_L P_O = 1", max(abs(aw.coverage - 0.5)), 4 * eps, "-", "Langmuir isotherm at unit argument");
            % the O atoms pull the mean mass below O2's by n_O m_O / n: recompute mu exactly and compare the closed form
            n6 = sp([6 1 7 3 2 4], :); m6 = c.speciesMass([6 1 7 3 2 4])' / c.NA;
            mu = (sum(n6 .* m6, 1) ./ sum(n6, 1)) / (mO2 * c.amu);
            tc.verifyBoundAndRecord("walker2014 substrate coefficient 3 mu/(1+mu)^2", max(abs(aw.alphaSubstrate - 3 * mu ./ (1 + mu).^2)), 4 * eps, "-", "the same arithmetic in a different association");
            % SESAM at the two limits eq. (26b) has closed forms for, which is the only place the
            % sticking coefficient can be checked against a number rather than against a quadrature.
            % Far below the binding energy every incident atom sticks (s_o -> 1); far above, none
            % does (s_o -> 0). 5.7 eV is 262 km/s for an O atom, so the limits are reached with room
            % to spare at 1 km/s and 400 km/s and the bound is the arithmetic, not the physics.
            spS = zeros(8, 2); spS(2, :) = 1e14;
            [~, iLo] = NonGravForces.kernel.accommodation("sesam", spS, T, 'RelativeSpeed_m_s', 1e3);
            [~, iHi] = NonGravForces.kernel.accommodation("sesam", spS, T, 'RelativeSpeed_m_s', 4e5);
            tc.verifyBoundAndRecord("SESAM sticking coefficient far below the binding energy", max(abs(iLo.stickingCoefficient - 1)), 1e-12, "-", "the whole Maxwellian lies below Eb; erfc of a large positive argument underflows to zero and the ratio is exactly 1");
            tc.verifyBoundAndRecord("SESAM sticking coefficient far above the binding energy", max(iHi.stickingCoefficient), 1e-12, "-", "no part of the distribution reaches below Eb");
            % and at those limits K_L collapses onto the two published constants of eq. (22)
            c2 = tc.c;
            tc.verifyBoundAndRecord("SESAM K_L at s_o = 1 is K_L,o + K_L,f", max(abs(iLo.langmuir_invPa - (5e6 + 3e4) / c2.torr) / ((5e6 + 3e4) / c2.torr)), 1e-12, "-", "eq. (22) with the sticking coefficient at its upper limit");
            tc.verifyBoundAndRecord("SESAM K_L at s_o = 0 is K_L,f", max(abs(iHi.langmuir_invPa - 3e4 / c2.torr) / (3e4 / c2.torr)), 1e-12, "-", "eq. (22) with the sticking coefficient at its lower limit");
            tc.verifyLessThan(max(abs(aw.alphaSubstrate - 0.75)), 1e-3, 'mu within 1e-3 of 1: alpha_s at its maximum 3/4');
        end
        function dragPanelForceFlowPrecision(tc)
            % (1) a flow shadow of all ones is no shadow, bitwise; (2) ratios equal across the three parts and the species are
            % the plain fraction, to rounding; (3) a two-state surface with coverage 1 is alpha = 1 bitwise and with
            % coverage 0 is alpha = alpha_s bitwise (1 x + 0 y = x exactly).
            [rho, sp, T] = tc.gas(3); v = [7600 7600 7500; 10 -30 0; -5 0 20]; N = tc.mm.n;
            args = {'Model', "sentman", 'Tw_K', 300};
            F0 = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, args{:}, 'Alpha', 0.85);
            S1 = struct('kind', "flow", 'beam', ones(N, 3), 'number', ones(N, 3, 8), 'normal', ones(N, 3, 8), 'tangential', ones(N, 3, 8));
            tc.verifyEqual(NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, args{:}, 'Alpha', 0.85, 'Shadow', S1), F0, 'unit ratios are no shadow');
            f = 0.3 + 0.6 * rand(N, 3);
            Sf = struct('kind', "flow", 'beam', f, 'number', repmat(f, 1, 1, 8), 'normal', repmat(f, 1, 1, 8), 'tangential', repmat(f, 1, 1, 8));
            Ff = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, args{:}, 'Alpha', 0.85, 'Shadow', Sf);
            Fn = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, args{:}, 'Alpha', 0.85, 'Shadow', f);
            tc.verifyBoundAndRecord("uniform flow ratios vs the plain fraction", max(abs(Ff - Fn), [], 'all') / max(abs(Fn), [], 'all'), 1e-15, "-", ...
                "the fraction multiplies the coefficient sum per species instead of the dynamic pressure: one reassociation");
            one = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, args{:}, 'Alpha', 1);
            acc1 = struct('model', "walker2014", 'alpha', ones(1, 3), 'coverage', ones(1, 3), 'alphaSubstrate', 0.2 * ones(1, 3));
            tc.verifyEqual(NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, args{:}, 'Alpha', acc1), one, 'full coverage accommodates fully');
            sub = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, args{:}, 'Alpha', 0.2);
            acc0 = acc1; acc0.coverage = zeros(1, 3);
            tc.verifyEqual(NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, args{:}, 'Alpha', acc0), sub, 'a clean surface is the substrate');
            d = @(varargin) NonGravForces.kernel.dragPanelForce(varargin{:});
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, args{:}, 'Alpha', 0.85, 'Shadow', struct('kind', "flow")), 'NonGravForces:dragPanelForce:inputShape');
            Sb = S1; Sb.number = ones(N, 3, 7);
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, args{:}, 'Alpha', 0.85, 'Shadow', Sb), 'NonGravForces:dragPanelForce:inputShape');
            Sr = S1; Sr.normal(1) = 1.5;
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, args{:}, 'Alpha', 0.85, 'Shadow', Sr), 'NonGravForces:dragPanelForce:inputRange');
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, args{:}, 'Alpha', struct('alpha', 1)), 'NonGravForces:dragPanelForce:inputShape');
            accBad = acc1; accBad.coverage = 2 * ones(1, 3);
            tc.verifyErrorId(@() d(tc.mm, rho, sp, T, v, args{:}, 'Alpha', accBad), 'NonGravForces:dragPanelForce:inputRange');
        end
        function dragPanelForcePrecision(tc)
            % one plate, one species: the force equals (1/2) rho U^2 A [Cp (-n) + Ctau t] with the plate's own theta
            o = struct('bus', struct('vis', [0.34 0.40 0.26], 'ir', [0.62 0.23 0.15]));
            bw = NonGravForces.geom.boxWing([1 1 1], o);                % +x plate is panel 1
            sp = zeros(8, 1); sp(2) = 1e14; T = 1000; U = 7600; th = 0.4;
            v = U * [cos(th); sin(th); 0];
            m = tc.c.speciesMass(2) / tc.c.NA; rho = sp(2) * m; s = U / sqrt(2 * tc.c.kB * T / m);
            [F, info] = NonGravForces.kernel.dragPanelForce(bw, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            [Cp, Ct] = NonGravForces.kernel.gsiCoefficients("sentman", s, th, 0.85, 300, T);
            tdir = (-v / U + cos(th) * [1; 0; 0]) / sin(th);
            want = 0.5 * rho * U^2 * 1 * (-Cp * [1; 0; 0] + Ct * tdir);
            tc.verifyBoundAndRecord("+x plate force vs closed form", norm(F(:, 1, 1) - want) / norm(want), 1e-14, "-", "rounding of a 3-term product; measured 2e-16");
            sWant = 7600 / sqrt(2 * 1.380649e-23 * 1000 / (15.9994e-3 / 6.02214076e23));   % CODATA 2018, restated here
            tc.verifyBoundAndRecord("speed ratio of atomic oxygen at 1000 K, 7.6 km/s", abs(info.speedRatio(2) - sWant) / sWant, 1e-12, "-", "U / sqrt(2 k T / m_O) = 7.4548 from CODATA constants; rounding");
            % an edge-on plate (gamma = 0) still feels the thermal pressure 1/(2 s^2) and the re-emission, plus the shear P/sqrt(pi) along the stream -v
            F3 = F(:, 5, 1);                                            % +z plate: n = [0 0 1], v in the x-y plane
            [Cp0, Ct0] = NonGravForces.kernel.gsiCoefficients("sentman", s, pi / 2, 0.85, 300, T);
            want3 = 0.5 * rho * U^2 * (-Cp0 * [0; 0; 1] + Ct0 * (-v / U));
            tc.verifyBoundAndRecord("edge-on plate force vs closed form", norm(F3 - want3) / norm(want3), 1e-14, "-", "gamma = 0 exactly: Cp = 1/(2 s^2) + vre P / 2, Ctau = P / sqrt(pi); rounding");
            tc.verifyBoundAndRecord("edge-on plate: normal over tangential force", abs(Cp0 / Ct0 - (1 / (2 * s^2) + 0.5 * sqrt(0.5 * (0.15 + 0.85 * 2 * 300 / (T * s^2))) / s) / (1 / (s * sqrt(pi)))), 1e-12, "-", "the two closed forms at theta = pi/2");
        end
        function radiationPanelForcePrecision(tc)
            % single plate closed forms: absorber -P A g d, mirror -2 P A g^2 n, Lambert -P A g (d + 2/3 n)
            d = [0.6; 0; 0.8]; P = 4.56e-6; g = 0.8;
            mk = @(vis) NonGravForces.geom.boxWing([1 1 1], struct('bus', struct('vis', vis, 'ir', [0.62 0.23 0.15])));
            src = tc.pointSource(d, P, "vis");
            Fa = NonGravForces.kernel.radiationPanelForce(mk([1 0 0]), src); Fs = NonGravForces.kernel.radiationPanelForce(mk([0 1 0]), src); Fd = NonGravForces.kernel.radiationPanelForce(mk([0 0 1]), src);
            n = [0; 0; 1];                                              % +z plate is panel 5 of boxWing
            tc.verifyBoundAndRecord("absorbing plate", norm(Fa(:, 5) + P * g * d), 1e-21, "N", "exact expression, rounding");
            tc.verifyBoundAndRecord("specular plate", norm(Fs(:, 5) + 2 * P * g^2 * n), 1e-21, "N", "exact expression, rounding");
            tc.verifyBoundAndRecord("Lambert plate", norm(Fd(:, 5) + P * g * (d + 2 / 3 * n)), 1e-21, "N", "exact expression, rounding");
            tc.verifyBoundAndRecord("unlit -z plate", norm(Fa(:, 6)), 0, "N", "gamma < 0 contributes exactly nothing");
            % absorbed flux reported for thermalState: a E gamma
            [~, info] = NonGravForces.kernel.radiationPanelForce(mk([1 0 0]), src);
            tc.verifyBoundAndRecord("absorbed flux a E gamma", abs(info.absorbed_W_m2(5) - P * 299792458 * g), 1e-9, "W/m^2", "E = P c; rounding");
        end
        function thermalRecoilPrecision(tc)
            % steady-state thermalState + thermalRecoil: recoil = (2/3) absorbed power / c on every lit plate
            src = tc.pointSource([1; 0.2; 0.1], 4.56e-6, "vis");
            T = NonGravForces.geom.thermalState(tc.mm, src, 'Model', "steadyState");
            [F, info] = NonGravForces.kernel.thermalRecoil(tc.mm, T);
            [~, rinfo] = NonGravForces.kernel.radiationPanelForce(tc.mm, src);
            lit = rinfo.absorbed_W_m2(:, 1) > 0;
            tc.verifyBoundAndRecord("steady state: emitted equals absorbed on lit plates", max(abs(info.emitted_W_m2(lit) ./ rinfo.absorbed_W_m2(lit) - 1)), 1e-12, "-", "T = (q/(eps sigma))^(1/4) then eps sigma T^4: two roundings");
            mag = vecnorm(reshape(F(:, :, 1), 3, []))';
            tc.verifyBoundAndRecord("recoil = (2/3) absorbed A / c", max(abs(mag(lit) ./ ((2 / 3) * rinfo.absorbed_W_m2(lit) .* tc.mm.A(lit)' / 299792458) - 1)), 1e-12, "-", "unit normals (O-2 closed 2026-09-07: N renormalised); was 7e-7 with printed normals");
        end
        function assemblePrecision(tc)
            % dumbbell: equal and opposite forces on the +x and -x plates of the cube -> F = 0, tau = 2 L f (lever 0.5 m each)
            Fk = zeros(3, 6); Fk(:, 1) = [0; 1; 0]; Fk(:, 2) = [0; -1; 0];
            [F, tau] = NonGravForces.kernel.assemble(Fk, tc.cube);
            tc.verifyEqual(F, zeros(3, 1)); tc.verifyEqual(tau, [0; 0; 1]);
            % centroid of the +x plate is [0.5 0 0]; force [0 0 1] there gives tau = r x F = [0 -0.5 0]
            Fk = zeros(3, 6); Fk(:, 1) = [0; 0; 1];
            [~, tau1] = NonGravForces.kernel.assemble(Fk, tc.cube); tc.verifyEqual(tau1, [0; -0.5; 0]);
            [~, tau2] = NonGravForces.kernel.assemble(Fk, tc.cube, 'CentreOfMass_m', [0.5; 0; 0]); tc.verifyEqual(tau2, zeros(3, 1));
        end
        function bodyTorquesPrecision(tc)
            % magnetic torque m x B in closed form; a principal axis gives zero gravity-gradient torque
            B = [1e-5; -2e-5; 3e-5]; m = [0.3; 0.2; -0.1];
            [tau, info] = NonGravForces.kernel.bodyTorques(tc.cube, [7e6; 0; 0], 'Magnetic', true, 'Bbody_T', B, 'Dipole_Am2', m);
            tc.verifyEqual(tau, cross(m, B)); tc.verifyEqual(info.gravityGradient, zeros(3, 1));
            I = diag([100 500 700]); mmI = NonGravForces.geom.MacroModel(tc.cube.panels, 'Name', "diag", 'Inertia', I);
            tg = NonGravForces.kernel.bodyTorques(mmI, 6.87e6 * eye(3), 'GravityGradient', true);
            tc.verifyEqual(tg, zeros(3, 3), 'principal axes give no gravity-gradient torque');
        end
    end

    % ===================================================================== vectorization
    methods (Test, TestTags = {'vectorization'})
        function partialsVectorization(tc)
            [rho, sp, T] = tc.gas(4);
            vb = 7600 * [1 0.99 0.98 0.97; 0.02 0.05 0.1 0.15; -0.01 0 0.02 0.03];
            vb = vb ./ vecnorm(vb) * 7600;
            for wrt = ["alpha", "speed", "densityScale"]
                dAll = NonGravForces.kernel.partials("drag", wrt, tc.mm, 'Rho_kg_m3', rho, 'Species', sp, ...
                    'T_K', T, 'VrelBody_m_s', vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
                for k = 1:4
                    d1 = NonGravForces.kernel.partials("drag", wrt, tc.mm, 'Rho_kg_m3', rho(k), 'Species', sp(:, k), ...
                        'T_K', T(k), 'VrelBody_m_s', vb(:, k), 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
                    tc.verifyEqual(dAll(:, :, k), d1, sprintf('%s, epoch %d batched vs alone', wrt, k));
                end
            end
        end
        function gsiCoefficientsVectorization(tc)
            s = [3 8 12]; th = [0.1; 1.0; 2.0; 3.0]; a = [0.7 0.85 1];
            [Cp, Ct, info] = NonGravForces.kernel.gsiCoefficients("sentman", s, th, a, 300, [900 1000 1100]);
            for i = 1:4
                for j = 1:3
                    [cp1, ct1, i1] = NonGravForces.kernel.gsiCoefficients("sentman", s(j), th(i), a(j), 300, 900 + 100 * (j - 1));
                    tc.verifyEqual(Cp(i, j), cp1); tc.verifyEqual(Ct(i, j), ct1); tc.verifyEqual(info.CD(i, j), i1.CD);
                end
            end
        end
        function accommodationVectorization(tc)
            sp = rand(8, 5) * 1e13; T = 900 + 10 * (1:5); a = [0.8 0.85 0.9 0.95 1];
            al = NonGravForces.kernel.accommodation("fixed", sp, T, 'Alpha', a);
            ap = NonGravForces.kernel.accommodation("pilinski2010", sp, T);
            aw = NonGravForces.kernel.accommodation("walker2014", sp, T, 'SurfaceMass_amu', 263.3223);
            vs = 6000 + 400 * (1:5);                 % every epoch its own speed, or the sweep is a constant
            as2 = NonGravForces.kernel.accommodation("sesam", sp, T, 'RelativeSpeed_m_s', vs);
            for k = 1:5
                tc.verifyEqual(al.alpha(k), NonGravForces.kernel.accommodation("fixed", sp(:, k), T(k), 'Alpha', a(k)).alpha);
                tc.verifyEqual(ap.alpha(k), NonGravForces.kernel.accommodation("pilinski2010", sp(:, k), T(k)).alpha);
                w1 = NonGravForces.kernel.accommodation("walker2014", sp(:, k), T(k), 'SurfaceMass_amu', 263.3223);
                tc.verifyEqual([aw.coverage(k) aw.alphaSubstrate(k)], [w1.coverage w1.alphaSubstrate]);
                s1 = NonGravForces.kernel.accommodation("sesam", sp(:, k), T(k), 'RelativeSpeed_m_s', vs(k));
                tc.verifyEqual([as2.coverage(k) as2.alphaSubstrate(k)], [s1.coverage s1.alphaSubstrate]);
            end
            % a scalar speed must expand to the same thing as the vector that repeats it
            tc.verifyEqual(NonGravForces.kernel.accommodation("sesam", sp, T, 'RelativeSpeed_m_s', 7600), ...
                           NonGravForces.kernel.accommodation("sesam", sp, T, 'RelativeSpeed_m_s', 7600 * ones(1, 5)), ...
                           'scalar and expanded RelativeSpeed_m_s agree bitwise');
        end
        function dragPanelForceVectorization(tc)
            [rho, sp, T] = tc.gas(6); v = 7600 * [ones(1, 6); 0.01 * (1:6); -0.005 * (1:6)]; f = 0.5 + 0.5 * rand(tc.mm.n, 6);
            F = NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300, 'Shadow', f);
            Fc = NonGravForces.kernel.dragPanelForce(tc.mm, rho, [], [], v, 'Model', "constantCd", 'Cd', 2.3);
            for k = 1:6
                tc.verifyEqual(F(:, :, k), NonGravForces.kernel.dragPanelForce(tc.mm, rho(k), sp(:, k), T(k), v(:, k), 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300, 'Shadow', f(:, k)));
                tc.verifyEqual(Fc(:, :, k), NonGravForces.kernel.dragPanelForce(tc.mm, rho(k), [], [], v(:, k), 'Model', "constantCd", 'Cd', 2.3));
            end
        end
        function radiationPanelForceVectorization(tc)
            K = 5; d1 = randn(3, K); d1 = d1 ./ vecnorm(d1); d2 = randn(3, K); d2 = d2 ./ vecnorm(d2);
            src = struct('dir', cat(2, reshape(d1, 3, 1, K), reshape(d2, 3, 1, K)), 'P', [4.5e-6 * ones(1, K); 1e-7 * (1:K)], 'band', ["vis" "ir"]);
            f = rand(tc.mm.n, K, 2);
            F = NonGravForces.kernel.radiationPanelForce(tc.mm, src, 'Shadow', f);
            for k = 1:K
                s1 = struct('dir', src.dir(:, :, k), 'P', src.P(:, k), 'band', src.band);
                tc.verifyEqual(F(:, :, k), NonGravForces.kernel.radiationPanelForce(tc.mm, s1, 'Shadow', f(:, k, :)));
            end
        end
        function thermalRecoilVectorization(tc)
            T = 250 + 60 * rand(tc.mm.n, 7);
            F = NonGravForces.kernel.thermalRecoil(tc.mm, T);
            for k = 1:7, tc.verifyEqual(F(:, :, k), NonGravForces.kernel.thermalRecoil(tc.mm, T(:, k))); end
        end
        function assembleVectorization(tc)
            Fk = 1e-6 * randn(3, tc.mm.n, 9);
            [F, tau] = NonGravForces.kernel.assemble(Fk, tc.mm);
            for k = 1:9, [f1, t1] = NonGravForces.kernel.assemble(Fk(:, :, k), tc.mm); tc.verifyEqual(F(:, k), f1); tc.verifyEqual(tau(:, k), t1); end
        end
        function bodyTorquesVectorization(tc)
            r = 6.9e6 * (randn(3, 6) ./ vecnorm(randn(3, 6))); B = 3e-5 * randn(3, 6); m = [0.1; -0.2; 0.3];
            tau = NonGravForces.kernel.bodyTorques(tc.mm, r, 'GravityGradient', true, 'Magnetic', true, 'Bbody_T', B, 'Dipole_Am2', m);
            for k = 1:6, tc.verifyEqual(tau(:, k), NonGravForces.kernel.bodyTorques(tc.mm, r(:, k), 'GravityGradient', true, 'Magnetic', true, 'Bbody_T', B(:, k), 'Dipole_Am2', m)); end
        end
    end

    % ===================================================================== robustness
    methods (Test, TestTags = {'robustness'})
        function partialsRobustness(tc)
            [rho, sp, T] = tc.gas(2);
            vb = 7600 * [1 0.99; 0.02 0.05; -0.01 0]; vb = vb ./ vecnorm(vb) * 7600;
            % constantCd has no accommodation coefficient, so that derivative is exactly zero
            dA = NonGravForces.kernel.partials("drag", "alpha", tc.mm, 'Rho_kg_m3', rho, 'Species', sp, 'T_K', T, ...
                'VrelBody_m_s', vb, 'Model', "constantCd", 'Cd', 2.2);
            tc.verifyEqual(dA, zeros(3, tc.mm.n, 2), 'constantCd carries no alpha');
            % and its speed derivative is exactly 2F/U, the dynamic pressure alone
            F = NonGravForces.kernel.dragPanelForce(tc.mm, rho, [], [], vb, 'Model', "constantCd", 'Cd', 2.2);
            dU = NonGravForces.kernel.partials("drag", "speed", tc.mm, 'Rho_kg_m3', rho, 'Species', sp, 'T_K', T, ...
                'VrelBody_m_s', vb, 'Model', "constantCd", 'Cd', 2.2);
            tc.verifyBoundAndRecord("constantCd d/dU minus 2F/U", max(abs(dU - 2 * F ./ reshape(vecnorm(vb), 1, 1, 2)), [], 'all'), 1e-30, "N/(m/s)", "no coefficient depends on the speed there");
            % an empty species column must not produce NaN
            spz = sp; spz(:, 2) = 0;
            d0 = NonGravForces.kernel.partials("drag", "alpha", tc.mm, 'Rho_kg_m3', [rho(1) 0], 'Species', spz, 'T_K', T, ...
                'VrelBody_m_s', vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            tc.verifyTrue(all(isfinite(d0(:))));
            % a panel at 0 K emits nothing and its derivative is finite
            dz = NonGravForces.kernel.partials("thermal", "temperature", tc.mm, 'Tpanel_K', zeros(tc.mm.n, 1));
            tc.verifyTrue(all(isfinite(dz(:))));
        end
        function gsiCoefficientsRobustness(tc)
            % leeward plates: exponentially small, finite, non-negative; theta = pi exactly; extreme s finite
            [Cp, Ct] = NonGravForces.kernel.gsiCoefficients("sentman", [0.01 8 1e6], [pi/2 + 0.1; 2.5; pi], 0.85, 300, 1000);
            tc.verifyTrue(all(isfinite([Cp(:); Ct(:)]))); tc.verifyGreaterThanOrEqual([Cp(:); Ct(:)], 0, 'erfc keeps leeward coefficients non-negative (1 + erf cancelled below zero, measured)');
            tc.verifyLessThan(Cp(3, 2), 1e-20, 'leeward at s = 8 is exponentially small');
            tc.verifyBoundAndRecord("theta = pi: Ctau at the sin(pi) rounding level", max(Ct(3, :)), 1e-14, "-", "sin(pi) = 1.2e-16 times P/sqrt(pi) = 56 at s = 0.01");
            Cd0 = NonGravForces.kernel.gsiCoefficients("constantCd", [], [2 3 pi], [], [], [], 'Cd', 2.2); tc.verifyEqual(Cd0, zeros(1, 3), 'constantCd on leeward plates is exactly zero');
            [CpE, CtE] = NonGravForces.kernel.gsiCoefficients("sentman", zeros(1, 0), zeros(1, 0), 0.85, 300, 1000); tc.verifySize(CpE, [1 0]); tc.verifySize(CtE, [1 0]);
        end
        function accommodationRobustness(tc)
            a = NonGravForces.kernel.accommodation("fixed", zeros(8, 0), zeros(1, 0), 'Alpha', 0.85); tc.verifySize(a.alpha, [1 0]);
            a1 = NonGravForces.kernel.accommodation("fixed", zeros(8, 3), [1 1 1], 'Alpha', [0 1 0.5]); tc.verifyEqual(a1.alpha, [0 1 0.5], 'boundary values 0 and 1 are admissible');
            % a vacuum (every density 0): no adsorbed oxygen, alpha 0 for pilinski2010 and coverage 0 for walker2014, and no
            % NaN from the mean mass of an empty gas
            ap = NonGravForces.kernel.accommodation("pilinski2010", zeros(8, 2), [900 900]); tc.verifyEqual(ap.alpha, [0 0]);
            aw = NonGravForces.kernel.accommodation("walker2014", zeros(8, 2), [900 900], 'SurfaceMass_amu', 65);
            tc.verifyEqual(aw.coverage, [0 0]); tc.verifyTrue(all(isfinite(aw.alphaSubstrate)));
            ae = NonGravForces.kernel.accommodation("walker2014", zeros(8, 0), zeros(1, 0), 'SurfaceMass_amu', 65); tc.verifySize(ae.coverage, [1 0]);
            % SESAM in the same vacuum: no oxygen is no ram pressure, so no coverage, and the mean
            % mass of an empty gas must not become a NaN that the isotherm would carry away.
            asv = NonGravForces.kernel.accommodation("sesam", zeros(8, 2), [900 900], 'RelativeSpeed_m_s', 7600);
            tc.verifyEqual(asv.coverage, [0 0]); tc.verifyTrue(all(isfinite(asv.alphaSubstrate)));
            ase = NonGravForces.kernel.accommodation("sesam", zeros(8, 0), zeros(1, 0), 'RelativeSpeed_m_s', 7600); tc.verifySize(ase.coverage, [1 0]);
            % The two ends of the speed range are where eq. (26b) as PRINTED overflows: at 400 km/s
            % it needs exp(Eb/kT) ~ 1e36 against exp(-(Eb+Er)/kT) ~ 1e-5600. Everything must stay
            % finite and in [0, 1] across five orders of magnitude of incident energy.
            spv = zeros(8, 1); spv(2) = 1e15;
            for v = [1e2 1e3 1e4 7.6e3 1e5 4e5]
                [av, iv] = NonGravForces.kernel.accommodation("sesam", spv, 900, 'RelativeSpeed_m_s', v);
                tc.verifyTrue(isfinite(av.coverage) && av.coverage >= 0 && av.coverage <= 1, sprintf('coverage at %g m/s', v));
                tc.verifyTrue(isfinite(iv.stickingCoefficient) && iv.stickingCoefficient >= 0 && iv.stickingCoefficient <= 1, sprintf('sticking at %g m/s', v));
                tc.verifyTrue(isfinite(iv.pressureO_Pa) && iv.pressureO_Pa > 0, sprintf('ram pressure at %g m/s', v));
            end
        end
        function dragPanelForceRobustness(tc)
            % a species column of zeros is skipped (no NaN from s = U/0), an exactly edge-on and an exactly head-on plate give finite forces
            o = struct('bus', struct('vis', [0.34 0.40 0.26], 'ir', [0.62 0.23 0.15])); bw = NonGravForces.geom.boxWing([1 1 1], o);
            sp = zeros(8, 2); sp(2, :) = [1e14 0]; sp(3, :) = [0 1e12]; T = [1000 1000]; v = [7600 7600; 0 0; 0 0];
            rho = sum(sp .* (tc.c.speciesMass(:) / tc.c.NA), 1);
            [F, info] = NonGravForces.kernel.dragPanelForce(bw, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            tc.verifyTrue(all(isfinite(F(:)))); tc.verifyEqual(info.gamma(1, :), [1 1]); tc.verifyEqual(info.gamma(3, :), [0 0]);
            tc.verifyEqual(F(2:3, 1, :), zeros(2, 1, 2), 'head-on plate: normal force only');
            tc.verifyBoundAndRecord("leeward -x plate force at s = 7.45", abs(F(1, 2, 1)), 1e-28, "N", "exp(-s^2) = 1e-24 times (1/2) rho U^2 A = 8e-5; measured 3.2e-30");
            FK0 = NonGravForces.kernel.dragPanelForce(bw, zeros(1, 0), zeros(8, 0), zeros(1, 0), zeros(3, 0), 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300); tc.verifySize(FK0, [3 6 0]);
        end
        function radiationPanelForceRobustness(tc)
            % grazing incidence (gamma = 0) and zero pressure give exact zeros; a source exactly behind contributes nothing
            src = struct('dir', reshape([1 0 -1; 0 0 0; 0 1 0], 3, 3, 1), 'P', [4.56e-6; 0; 4.56e-6], 'band', ["vis" "vis" "ir"]);
            [F, info] = NonGravForces.kernel.radiationPanelForce(tc.cube, src);
            tc.verifyEqual(F(:, 5, 1), zeros(3, 1), '+z plate is edge-on to source 1 and 3 and source 2 has P = 0');
            tc.verifyEqual(info.litCount(1), 1); tc.verifyEqual(info.litCount(2), 1);
            F0 = NonGravForces.kernel.radiationPanelForce(tc.cube, struct('dir', zeros(3, 1, 0), 'P', zeros(1, 0), 'band', "vis")); tc.verifySize(F0, [3 6 0]);
        end
        function thermalRecoilRobustness(tc)
            F = NonGravForces.kernel.thermalRecoil(tc.cube, [1e-3 * ones(6, 1) 1e4 * ones(6, 1)]);
            tc.verifyTrue(all(isfinite(F(:)))); tc.verifyEqual(sum(F(:, :, 2), 2), zeros(3, 1), 'AbsTol', 1e-20);
            F0 = NonGravForces.kernel.thermalRecoil(tc.cube, zeros(6, 0)); tc.verifySize(F0, [3 6 0]);
        end
        function assembleRobustness(tc)
            [F, tau] = NonGravForces.kernel.assemble(zeros(3, tc.mm.n, 0), tc.mm); tc.verifySize(F, [3 0]); tc.verifySize(tau, [3 0]);
            [F1, tau1] = NonGravForces.kernel.assemble(zeros(3, tc.mm.n), tc.mm); tc.verifyEqual(F1, zeros(3, 1)); tc.verifyEqual(tau1, zeros(3, 1));
        end
        function bodyTorquesRobustness(tc)
            tau = NonGravForces.kernel.bodyTorques(tc.mm, zeros(3, 0), 'GravityGradient', true); tc.verifySize(tau, [3 0]);
            tau1 = NonGravForces.kernel.bodyTorques(tc.mm, [7e6; 0; 0], 'Magnetic', true, 'Bbody_T', zeros(3, 1), 'Dipole_Am2', [1; 1; 1]); tc.verifyEqual(tau1, zeros(3, 1));
            tau2 = NonGravForces.kernel.bodyTorques(tc.mm, [7e6; 0; 0], 'GravityGradient', true, 'GM', 1); tc.verifyTrue(all(isfinite(tau2)));
        end
    end

    % ===================================================================== metamorphic
    methods (Test, TestTags = {'metamorphic'})
        function partialsMetamorphic(tc)
            [rho, sp, T] = tc.gas(2);
            vb = 7600 * [1 0.99; 0.02 0.05; -0.01 0]; vb = vb ./ vecnorm(vb) * 7600;
            a1 = {'Rho_kg_m3', rho, 'Species', sp, 'T_K', T, 'VrelBody_m_s', vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300};
            a2 = {'Rho_kg_m3', 2 * rho, 'Species', 2 * sp, 'T_K', T, 'VrelBody_m_s', vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300};
            for wrt = ["alpha", "speed", "densityScale"]
                d1 = NonGravForces.kernel.partials("drag", wrt, tc.mm, a1{:});
                d2 = NonGravForces.kernel.partials("drag", wrt, tc.mm, a2{:});
                tc.verifyBoundAndRecord("d(drag)/d(" + wrt + ") doubles with the density", ...
                    max(abs(d2 - 2 * d1), [], 'all') / max(abs(d1), [], 'all'), 1e-15, "-", "an exact power of two through a linear factor");
            end
            f = 0.5 * ones(tc.mm.n, 2);
            ds = NonGravForces.kernel.partials("drag", "alpha", tc.mm, a1{:}, 'Shadow', f);
            d0 = NonGravForces.kernel.partials("drag", "alpha", tc.mm, a1{:});
            tc.verifyBoundAndRecord("half the exposure halves d/d(alpha)", max(abs(ds - 0.5 * d0), [], 'all') / max(abs(d0), [], 'all'), 1e-15, "-", "the shadow multiplies the same scale");
        end
        function gsiCoefficientsMetamorphic(tc)
            % maxwell with sigma = 0 is sentman bitwise; sigma = 1 has no re-emission (alpha has no effect); the drag/lift projections invert
            s = [2 8]; th = [0.2; 1.1; 2.3]; [Cp, Ct, info] = NonGravForces.kernel.gsiCoefficients("sentman", s, th, 0.85, 300, 1000);
            [Cm, Tm] = NonGravForces.kernel.gsiCoefficients("maxwell", s, th, 0.85, 300, 1000, 'SpecularFraction', 0); tc.verifyEqual(Cm, Cp); tc.verifyEqual(Tm, Ct);
            C1 = NonGravForces.kernel.gsiCoefficients("maxwell", s, th, 0.85, 300, 1000, 'SpecularFraction', 1); C2 = NonGravForces.kernel.gsiCoefficients("maxwell", s, th, 0.1, 900, 1000, 'SpecularFraction', 1);
            tc.verifyEqual(C1, C2, 'fully specular: the wall temperature and alpha drop out');
            g = cos(th); l = sin(th);
            tc.verifyBoundAndRecord("normal/tangential from drag/lift round trip", max(abs(info.CD .* g + info.CL .* l - Cp), [], 'all'), 1e-15, "-", "rotation of a 2-vector, rounding");
            % the coefficients do not depend on the mass scaling of Tw and Tinf separately, only on Tw/Tinf and s
            Ca = NonGravForces.kernel.gsiCoefficients("sentman", 8, 0.5, 0.85, 300, 1000); Cb = NonGravForces.kernel.gsiCoefficients("sentman", 8, 0.5, 0.85, 600, 2000);
            tc.verifyEqual(Ca, Cb, 'only the ratio Tw/Tinf enters');
        end
        function accommodationMetamorphic(tc)
            sp = zeros(8, 4); T = 900 * ones(1, 4);
            tc.verifyEqual(NonGravForces.kernel.accommodation("fixed", sp, T, 'Alpha', 0.85), NonGravForces.kernel.accommodation("fixed", sp, T, 'Alpha', 0.85 * ones(1, 4)), 'scalar and expanded Alpha agree bitwise');
            % Both environment models see the atomic oxygen only through n_O T: doubling n_O and halving T changes nothing,
            % and the coverage rises monotonically with n_O. The substrate coefficient depends on the composition only.
            [~, sp8, T8] = tc.gas(4);
            sp2 = sp8; sp2(2, :) = 2 * sp8(2, :);
            a1 = NonGravForces.kernel.accommodation("pilinski2010", sp8, T8); a2 = NonGravForces.kernel.accommodation("pilinski2010", sp2, T8 / 2);
            tc.verifyBoundAndRecord("pilinski2010 depends on n_O T only", max(abs(a1.alpha - a2.alpha)), 4 * eps, "-", "a power of two moved between two factors of one product");
            w1 = NonGravForces.kernel.accommodation("walker2014", sp8, T8, 'SurfaceMass_amu', 263.3223);
            w2 = NonGravForces.kernel.accommodation("walker2014", sp2, T8, 'SurfaceMass_amu', 263.3223);
            tc.verifyTrue(all(w2.coverage > w1.coverage), 'more atomic oxygen adsorbs more');
            wT = NonGravForces.kernel.accommodation("walker2014", sp8, 2 * T8, 'SurfaceMass_amu', 263.3223);
            tc.verifyEqual(wT.alphaSubstrate, w1.alphaSubstrate, 'the substrate coefficient does not see the temperature');
            % SESAM: the property the model exists for is that adsorption FALLS with incident
            % energy. Assert the monotonicity itself rather than a value, so it needs no tolerance.
            v = 4000:500:12000;
            s0 = zeros(1, numel(v));
            for k = 1:numel(v)
                [~, ik] = NonGravForces.kernel.accommodation("sesam", sp8(:, 1), T8(1), 'RelativeSpeed_m_s', v(k));
                s0(k) = ik.stickingCoefficient;
            end
            tc.verifyTrue(all(diff(s0) <= 0), 'the sticking coefficient must never rise with incident energy');
            tc.verifyGreaterThan(s0(1) - s0(end), 0.9, 'and it must actually traverse the transition, not merely not rise');
            % the ram pressure is exactly quadratic in the speed at fixed gas, once the speed ratio
            % is held: doubling v at fixed T moves s too, so compare the RATIO to its closed form
            [~, ia] = NonGravForces.kernel.accommodation("sesam", sp8, T8, 'RelativeSpeed_m_s', 7600);
            [~, ib] = NonGravForces.kernel.accommodation("sesam", sp8, T8, 'RelativeSpeed_m_s', 2 * 7600);
            tc.verifyEqual(ib.speedRatioO, 2 * ia.speedRatioO, 'the speed ratio is linear in the speed');
            % and doubling n_O doubles the ram pressure exactly: it enters only through rho_O
            sp2O = sp8; sp2O(2, :) = 2 * sp8(2, :);
            [~, i2O] = NonGravForces.kernel.accommodation("sesam", sp2O, T8, 'RelativeSpeed_m_s', 7600);
            tc.verifyBoundAndRecord("SESAM ram pressure is exactly linear in n_O", max(abs(i2O.pressureO_Pa - 2 * ia.pressureO_Pa) ./ (2 * ia.pressureO_Pa)), 4 * eps, "-", "n_O enters eq. (15) only through rho_O; a power of two through one factor");
        end
        function dragPanelForceMetamorphic(tc)
            % density scaling by 2 doubles the force exactly; reversing v on the symmetric cube reverses the force; shadow 0 kills a plate
            o = struct('bus', struct('vis', [0.34 0.40 0.26], 'ir', [0.62 0.23 0.15])); bw = NonGravForces.geom.boxWing([1 1 1], o);
            [rho, sp, T] = tc.gas(2); v = [7600 7600; 300 -300; -100 100];
            F1 = NonGravForces.kernel.dragPanelForce(bw, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            F2 = NonGravForces.kernel.dragPanelForce(bw, 2 * rho, 2 * sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            tc.verifyEqual(F2, 2 * F1, 'linear in the density, exact for a power of two');
            Fr = NonGravForces.kernel.dragPanelForce(bw, rho, sp, T, -v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            [Ft, ~] = NonGravForces.kernel.assemble(F1, bw); [Frt, ~] = NonGravForces.kernel.assemble(Fr, bw);
            tc.verifyBoundAndRecord("cube: F(-v) = -F(v)", norm(Frt + Ft) / norm(Ft), 1e-14, "-", "opposite plates swap roles; rounding");
            f = ones(6, 2); f(1, :) = 0;
            Fs = NonGravForces.kernel.dragPanelForce(bw, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300, 'Shadow', f);
            tc.verifyEqual(Fs(:, 1, :), zeros(3, 1, 2)); tc.verifyEqual(Fs(:, 2:6, :), F1(:, 2:6, :));
        end
        function radiationPanelForceMetamorphic(tc)
            % superposition: two sources together equal the sum of each alone; a duplicated source doubles the force exactly
            d1 = [0.6; 0; 0.8]; d2 = [-0.3; 0.5; sqrt(1 - 0.34)];
            s1 = tc.pointSource(d1, 4.56e-6, "vis"); s2 = tc.pointSource(d2, 1.2e-7, "ir");
            both = struct('dir', cat(2, s1.dir, s2.dir), 'P', [s1.P; s2.P], 'band', ["vis" "ir"]);
            F1 = NonGravForces.kernel.radiationPanelForce(tc.mm, s1); F2 = NonGravForces.kernel.radiationPanelForce(tc.mm, s2); Fb = NonGravForces.kernel.radiationPanelForce(tc.mm, both);
            tc.verifyBoundAndRecord("superposition of two sources", max(abs(Fb - (F1 + F2)), [], 'all') / max(abs(Fb), [], 'all'), 1e-15, "-", "one addition per source, rounding");
            twice = struct('dir', cat(2, s1.dir, s1.dir), 'P', [s1.P; s1.P], 'band', ["vis" "vis"]);
            tc.verifyEqual(NonGravForces.kernel.radiationPanelForce(tc.mm, twice), 2 * F1, 'a duplicated source doubles exactly');
        end
        function thermalRecoilMetamorphic(tc)
            T = 250 + 60 * rand(tc.mm.n, 3);
            F1 = NonGravForces.kernel.thermalRecoil(tc.mm, T); F2 = NonGravForces.kernel.thermalRecoil(tc.mm, 2 * T);
            tc.verifyEqual(F2, 16 * F1, 'T^4 scaling, exact for a power of two');
            % the net recoil of a body at uniform temperature is the emissivity-weighted silhouette defect: zero for the closed cube
            Fc = NonGravForces.kernel.thermalRecoil(tc.cube, 300 * ones(6, 1)); tc.verifyEqual(sum(Fc, 2), zeros(3, 1), 'AbsTol', 1e-22);
        end
        function assembleMetamorphic(tc)
            % concatenating panel arrays equals adding them; moving the reference point changes the torque by -delta x F
            Fa = 1e-6 * randn(3, tc.mm.n, 4); Fb = 1e-6 * randn(3, tc.mm.n, 4);
            [Fs, taus] = NonGravForces.kernel.assemble(Fa + Fb, tc.mm); [F1, tau1] = NonGravForces.kernel.assemble(Fa, tc.mm); [F2, tau2] = NonGravForces.kernel.assemble(Fb, tc.mm);
            tc.verifyBoundAndRecord("assemble is additive", max(abs([Fs - (F1 + F2); taus - (tau1 + tau2)]), [], 'all') / max(abs(taus), [], 'all'), 1e-14, "-", "8-term sums in two orders, rounding");
            delta = [0.2; -0.1; 0.05];
            [~, tauD] = NonGravForces.kernel.assemble(Fa, tc.mm, 'CentreOfMass_m', tc.mm.centreOfMass + delta);
            tc.verifyBoundAndRecord("torque transfer tau' = tau - delta x F", max(abs(tauD - (tau1 - cross(repmat(delta, 1, 4), F1))), [], 'all') / max(abs(tau1), [], 'all'), 1e-14, "-", "rounding");
        end
        function bodyTorquesMetamorphic(tc)
            r = 6.9e6 * [0.3; 0.5; sqrt(1 - 0.34)]; B = [1e-5; -2e-5; 3e-5]; m = [0.3; 0.2; -0.1];
            t1 = NonGravForces.kernel.bodyTorques(tc.mm, r, 'GravityGradient', true); t2 = NonGravForces.kernel.bodyTorques(tc.mm, r, 'GravityGradient', true, 'GM', 2 * referenceSystem.iersConstants().gmEarth);
            tc.verifyEqual(t2, 2 * t1, 'linear in GM, exact for a power of two');
            t3 = NonGravForces.kernel.bodyTorques(tc.mm, 2 * r, 'GravityGradient', true);
            tc.verifyBoundAndRecord("gravity gradient scales as r^-3", norm(t3 - t1 / 8) / norm(t1), 1e-14, "-", "rounding");
            ta = NonGravForces.kernel.bodyTorques(tc.mm, r, 'Magnetic', true, 'Bbody_T', B, 'Dipole_Am2', m); tb = NonGravForces.kernel.bodyTorques(tc.mm, r, 'Magnetic', true, 'Bbody_T', m, 'Dipole_Am2', B);
            tc.verifyEqual(ta, -tb, 'm x B = -(B x m)');
            tc.verifyEqual(dot(ta, m), 0, 'AbsTol', 1e-20); tc.verifyEqual(dot(ta, B), 0, 'AbsTol', 1e-20);
        end
    end

    % ===================================================================== speed
    methods (Test, TestTags = {'speed'})
        function partialsSpeed(tc)
            % One derivative costs about one force evaluation: the coefficients are computed once more.
            [rho, sp, T] = tc.gas(200);
            vb = 7600 * [ones(1, 200); 0.02 * cos(1:200); 0.01 * sin(1:200)];
            vb = vb ./ vecnorm(vb) * 7600;
            args = {'Rho_kg_m3', rho, 'Species', sp, 'T_K', T, 'VrelBody_m_s', vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300};
            base = @() NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            fcn = @() NonGravForces.kernel.partials("drag", "alpha", tc.mm, args{:});
            tc.verifyBoundAndRecord("d(drag)/d(alpha) vs one force evaluation", tc.speedRatio(fcn, base), 9, "-", "budget 3x the expected 3: the derivative evaluates the force and the coefficients again; 5 repeats, median");
        end
        function gsiCoefficientsSpeed(tc)
            % 1e5 elements at once vs 100 scalar calls: the array form must be at least 20x cheaper per element (measured ~200x)
            th = rand(1, 1e5) * pi; th1 = th(1:100);
            fcn = @() NonGravForces.kernel.gsiCoefficients("sentman", 8, th, 0.85, 300, 1000);
            base = @() arrayfun(@(t) NonGravForces.kernel.gsiCoefficients("sentman", 8, t, 0.85, 300, 1000), th1);
            q = tc.speedRatio(fcn, base);                 % time(1e5 array) / time(100 scalars)
            tc.verifyBoundAndRecord("gsiCoefficients: 1e5-element array vs 100 scalar calls, time ratio", q, 50, "-", "budget 3x the expected 1000/60; N = 1e5, 5 repeats, median");
        end
        function dragPanelForceSpeed(tc)
            [rho, sp, T] = tc.gas(1000); v = 7600 * [ones(1, 1000); 0.01 * randn(1, 1000); 0.01 * randn(1, 1000)];
            fcn = @() NonGravForces.kernel.dragPanelForce(tc.mm, rho, sp, T, v, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            base = @() NonGravForces.kernel.dragPanelForce(tc.mm, rho(1), sp(:, 1), T(1), v(:, 1), 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
            q = tc.speedRatio(fcn, base);
            tc.verifyBoundAndRecord("dragPanelForce: K = 1000 batched vs one epoch, time ratio", q, 100, "-", "budget 3x the expected ~30; 8 species x 8 plates; 5 repeats, median");
        end
        function radiationPanelForceSpeed(tc)
            K = 1000; M = 51; d = randn(3, M, K); d = d ./ vecnorm(d, 2, 1);
            src = struct('dir', d, 'P', 1e-7 * rand(M, K), 'band', ["vis" repmat("ir", 1, M - 1)]);
            s1 = struct('dir', d(:, :, 1), 'P', src.P(:, 1), 'band', src.band);
            q = tc.speedRatio(@() NonGravForces.kernel.radiationPanelForce(tc.mm, src), @() NonGravForces.kernel.radiationPanelForce(tc.mm, s1));
            tc.verifyBoundAndRecord("radiationPanelForce: K = 1000 x 51 sources vs one epoch, time ratio", q, 300, "-", "budget 3x the expected ~100 (the source loop is not batched over K); 5 repeats, median");
        end
        function thermalRecoilSpeed(tc)
            T = 280 + 20 * rand(tc.mm.n, 10000);
            q = tc.speedRatio(@() NonGravForces.kernel.thermalRecoil(tc.mm, T), @() NonGravForces.kernel.thermalRecoil(tc.mm, T(:, 1)));
            tc.verifyBoundAndRecord("thermalRecoil: K = 1e4 vs one epoch, time ratio", q, 60, "-", "budget 3x the expected ~20; 5 repeats, median");
        end
        function assembleSpeed(tc)
            Fk = randn(3, tc.mm.n, 10000);
            q = tc.speedRatio(@() NonGravForces.kernel.assemble(Fk, tc.mm), @() NonGravForces.kernel.assemble(Fk(:, :, 1), tc.mm));
            tc.verifyBoundAndRecord("assemble: K = 1e4 vs one epoch, time ratio", q, 60, "-", "budget 3x the expected ~20; 5 repeats, median");
        end
        function bodyTorquesSpeed(tc)
            r = 6.9e6 * (randn(3, 10000) ./ vecnorm(randn(3, 10000))); B = 3e-5 * randn(3, 10000);
            q = tc.speedRatio(@() NonGravForces.kernel.bodyTorques(tc.mm, r, 'GravityGradient', true, 'Magnetic', true, 'Bbody_T', B, 'Dipole_Am2', [0.1; 0.2; 0.3]), ...
                @() NonGravForces.kernel.bodyTorques(tc.mm, r(:, 1), 'GravityGradient', true, 'Magnetic', true, 'Bbody_T', B(:, 1), 'Dipole_Am2', [0.1; 0.2; 0.3]));
            tc.verifyBoundAndRecord("bodyTorques: K = 1e4 vs one epoch, time ratio", q, 60, "-", "budget 3x the expected ~20; 5 repeats, median");
        end
    end

    % ===================================================================== contract: deprecated option names
    methods (Test, TestTags = {'contract'})
        % Each renamed option (readability review 2026-12-05, A-003/A-004/A-011) keeps its old name for
        % one MAJOR: the old name warns <unit>:deprecatedName once, gives the bitwise result of the new
        % one, and is refused together with the new name (inputAlias).
        function accommodationDeprecatedRelativeSpeed(tc)
            [~, sp, T] = tc.gas(3);
            f = @(varargin) NonGravForces.kernel.accommodation("sesam", sp, T, varargin{:});
            [aNew, iNew] = f('RelativeSpeed_m_s', 7600);
            [aOld, iOld] = tc.verifyWarning(@() f('RelativeSpeed_ms', 7600), 'NonGravForces:accommodation:deprecatedName');
            tc.verifyEqual(aOld, aNew, 'old and new name give the same coefficient, bitwise');
            tc.verifyEqual(rmfield(iOld, 'provenance'), rmfield(iNew, 'provenance'));
            tc.verifyErrorId(@() f('RelativeSpeed_m_s', 7600, 'RelativeSpeed_ms', 7600), 'NonGravForces:accommodation:inputAlias');
        end
        function partialsDeprecatedRho(tc)
            [rho, sp, T] = tc.gas(3); vb = 7600 * [1 1 1; 0.02 0.05 0.1; 0 0.01 -0.01];
            base = {'Species', sp, 'T_K', T, 'VrelBody_m_s', vb, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300};
            p = @(varargin) NonGravForces.kernel.partials("drag", "speed", tc.mm, base{:}, varargin{:});
            dOld = tc.verifyWarning(@() p('Rho', rho), 'NonGravForces:partials:deprecatedName');
            tc.verifyEqual(dOld, p('Rho_kg_m3', rho), 'old and new name give the same derivative, bitwise');
            tc.verifyErrorId(@() p('Rho', rho, 'Rho_kg_m3', rho), 'NonGravForces:partials:inputAlias');
        end
        function partialsDeprecatedVrelBody(tc)
            [rho, sp, T] = tc.gas(3); vb = 7600 * [1 1 1; 0.02 0.05 0.1; 0 0.01 -0.01];
            base = {'Rho_kg_m3', rho, 'Species', sp, 'T_K', T, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300};
            p = @(varargin) NonGravForces.kernel.partials("drag", "alpha", tc.mm, base{:}, varargin{:});
            dOld = tc.verifyWarning(@() p('Vrel_body', vb), 'NonGravForces:partials:deprecatedName');
            tc.verifyEqual(dOld, p('VrelBody_m_s', vb), 'old and new name give the same derivative, bitwise');
            tc.verifyErrorId(@() p('Vrel_body', vb, 'VrelBody_m_s', vb), 'NonGravForces:partials:inputAlias');
        end
        function partialsDeprecatedRadShadow(tc)
            d = randn(3, 2, 4); d = d ./ vecnorm(d, 2, 1);
            src = struct('dir', d, 'P', 1e-6 * rand(2, 4), 'band', ["vis" "ir"]);
            f = rand(tc.mm.n, 4, 2);
            p = @(varargin) NonGravForces.kernel.partials("radiation", "pressureScale", tc.mm, 'Sources', src, varargin{:});
            dOld = tc.verifyWarning(@() p('RadShadow', f), 'NonGravForces:partials:deprecatedName');
            tc.verifyEqual(dOld, p('RadiationShadow', f), 'old and new name give the same derivative, bitwise');
            tc.verifyErrorId(@() p('RadShadow', f, 'RadiationShadow', f), 'NonGravForces:partials:inputAlias');
        end
        function partialsDeprecatedTemperature(tc)
            Tp = 250 + 50 * rand(tc.mm.n, 3);
            p = @(varargin) NonGravForces.kernel.partials("thermal", "temperature", tc.mm, varargin{:});
            dOld = tc.verifyWarning(@() p('Temperature_K', Tp), 'NonGravForces:partials:deprecatedName');
            tc.verifyEqual(dOld, p('Tpanel_K', Tp), 'old and new name give the same derivative, bitwise');
            tc.verifyErrorId(@() p('Temperature_K', Tp, 'Tpanel_K', Tp), 'NonGravForces:partials:inputAlias');
        end
        function bodyTorquesDeprecatedBbody(tc)
            r = 6.9e6 * [1 0 0.1; 0 1 0.2; 0.1 0 1]; B = 3e-5 * rand(3, 3);
            t = @(varargin) NonGravForces.kernel.bodyTorques(tc.mm, r, 'Magnetic', true, 'Dipole_Am2', [0.1; 0.2; 0.3], varargin{:});
            tOld = tc.verifyWarning(@() t('B_body', B), 'NonGravForces:bodyTorques:deprecatedName');
            tc.verifyEqual(tOld, t('Bbody_T', B), 'old and new name give the same torque, bitwise');
            tc.verifyErrorId(@() t('B_body', B, 'Bbody_T', B), 'NonGravForces:bodyTorques:inputAlias');
        end
        function assembleDeprecatedCentreOfMass(tc)
            Fk = randn(3, tc.mm.n, 4); rcm = [0.1; -0.2; 0.3];
            a = @(varargin) NonGravForces.kernel.assemble(Fk, tc.mm, varargin{:});
            [~, tauOld] = tc.verifyWarning(@() a('CentreOfMass', rcm), 'NonGravForces:assemble:deprecatedName');
            [~, tauNew] = a('CentreOfMass_m', rcm);
            tc.verifyEqual(tauOld, tauNew, 'old and new name give the same torque, bitwise');
            tc.verifyErrorId(@() a('CentreOfMass', rcm, 'CentreOfMass_m', rcm), 'NonGravForces:assemble:inputAlias');
        end
    end
end
