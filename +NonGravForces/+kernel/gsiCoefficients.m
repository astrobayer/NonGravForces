function [Cp, Ctau, info] = gsiCoefficients(model, s, theta, alpha, Tw_K, Tinf_K, options)
%GSICOEFFICIENTS Normal and tangential free-molecular force coefficients of a flat plate: sentman, maxwell, constantCd.
%
%   [Cp, Ctau] = NonGravForces.kernel.gsiCoefficients("sentman", s, theta, alpha, Tw_K, Tinf_K)
%   [Cp, Ctau] = NonGravForces.kernel.gsiCoefficients("maxwell", s, theta, alpha, Tw_K, Tinf_K, 'SpecularFraction', 0.1)
%   [Cp, Ctau] = NonGravForces.kernel.gsiCoefficients("constantCd", [], theta, [], [], [], 'Cd', 2.2)
%   [Cp, Ctau, info] = NonGravForces.kernel.gsiCoefficients(___)
%
%   Force per unit plate area, in the (1/2) rho U^2 convention that the drag
%   coefficient uses:
%
%       f = (1/2) rho U^2 ( Cp (-n) + Ctau t ),   g = -v,  gamma = n.v,  t = (g + gamma n) / l,
%
%   where n is the outward plate normal, v the unit vector of the satellite's
%   velocity relative to the gas, g = -v the direction the gas streams in (a
%   vector), theta the angle between n and v (0: head-on, > pi/2: leeward),
%   gamma = cos theta = n.v and l = sin theta; t is the unit tangential part of
%   the gas stream. Cp > 0 pushes the plate inward, Ctau > 0 drags it along the
%   tangential stream. The drag (along g) and lift (in the n-g plane) of the
%   plate follow as CD = Cp gamma + Ctau l and CL = Cp l - Ctau gamma; both are
%   returned in info. dragPanelForce does the body-frame assembly.
%
%   MODELS
%     sentman     Free-molecular flow of a drifting Maxwellian on a plate with
%                 diffuse re-emission (Sentman 1961). With P = exp(-gamma^2 s^2)/s,
%                 Z = 1 + erf(gamma s), the momentum integrals give
%                   Cp_inc   = gamma P/sqrt(pi) + (gamma^2 + 1/(2 s^2)) Z
%                   Ctau_inc = l (P/sqrt(pi) + gamma Z)
%                 and the diffusely re-emitted molecules add, along the normal,
%                   Cp_re    = (1/2) (v_re/v_inc) (gamma sqrt(pi) Z + P),
%                   v_re/v_inc = sqrt( (1/2) [1 + alpha (2 Tw/(Tinf s^2) - 1)] )
%                 (Koppenwallner's energy accommodation: the re-emission
%                 temperature is T_i - alpha (T_i - Tw) with the energy-equivalent
%                 incident temperature T_i = m U^2/(4 k)). Cp gamma + Ctau l is
%                 Doornbos' (2011, eqs 3.55-3.56) C_D and Cp l - Ctau gamma his
%                 C_L; the hyperthermal limit (2 gamma^2 normal, 2 gamma l
%                 tangential, 2 gamma drag) shows which pair is which. Species
%                 enter through s: one call per species
%                 and a density-weighted sum (dragPanelForce does this).
%     maxwell     A fraction SpecularFraction of the molecules reflects
%                 specularly (incident normal momentum doubled, no shear, no
%                 re-emission), the rest as sentman.
%     constantCd  Cp = Cd max(gamma, 0) gamma, Ctau = Cd max(gamma, 0) l: the
%                 force of every windward plate points along the gas stream (no
%                 lift), and the plate sum reproduces the textbook
%                 F = -(1/2) rho A_proj Cd |v| v with the projected area as
%                 reference (Wöske 2019 eq. 5.20). s, alpha, Tw, Tinf are ignored
%                 and may be empty.
%     cll, schamberg  refused (unsupportedModel): no closed flat-plate form
%                 and no oracle in hand (HANDOVER O-17).
%
% INPUT ARGUMENTS
%   Name     Size     Type    Units  Description
%   ----     ----     ----    -----  -----------
%   model    1x1      string  -      "sentman" | "maxwell" | "constantCd" | "cll" | "schamberg"
%   s        any      double  -      Speed ratio U / sqrt(2 k T / m) > 0 (ignored by constantCd)
%   theta    any      double  rad    Angle between the plate normal and the relative velocity v, in [0, pi]
%   alpha    any      double  -      Energy accommodation coefficient in [0, 1]
%   Tw_K     any      double  K      Wall temperature > 0
%   Tinf_K   any      double  K      Gas kinetic temperature > 0
%   All arrays must be compatible for implicit expansion (e.g. theta NxK, s 1xK).
%
% NAME-VALUE ARGUMENTS
%   Name              Size  Type    Units  Description
%   ----              ----  ----    -----  -----------
%   Cd                1x1   double  -      Drag coefficient for constantCd, > 0 (required by that model)
%   SpecularFraction  1x1   double  -      Specular fraction for maxwell, in [0, 1] (required by that model)
%   Derivatives       1x1   logical -      Also return the analytic derivatives of the coefficients with
%                                          respect to alpha and to the speed ratio s, in info (default false).
%                                          They live here, beside the closed form they differentiate, so the
%                                          two cannot drift apart (rule R1); kernel.partials assembles them.
%   Provenance        1x1   logical -      Build info.provenance when info is requested (default true); a
%                                          kernel that calls this per species passes false, because the record
%                                          costs more than the coefficients.
%
% OUTPUT ARGUMENTS
%   Name     Size     Type    Units  Description
%   ----     ----     ----    -----  -----------
%   Cp       expanded double  -      Normal coefficient (>= 0)
%   Ctau     expanded double  -      Tangential coefficient (>= 0)
%   info     1x1      struct  -      .model, .CD, .CL (same size as Cp), .CpIncident and
%                                    .CpReemitted (Cp = CpIncident + CpReemitted: the incident normal
%                                    momentum, including a specular fraction, and the diffusely
%                                    re-emitted one, which is proportional to the incident NUMBER
%                                    flux; geom.flowShadow scales the two differently), .vRatio
%                                    (v_re/v_inc, the mean re-emitted over the incident molecular
%                                    speed -- NOT the speed ratio s; empty for constantCd), .provenance.
%                                    With 'Derivatives': .dCp_dalpha, .dCtau_dalpha (identically zero:
%                                    alpha enters only the re-emitted normal momentum),
%                                    .dCp_ds, .dCtau_ds, .dCpIncident_ds, .dCpReemitted_ds, all the size of Cp.
%
% ACCURACY
%   Closed forms evaluated once per array (erfc and exp). On windward and
%   edge-on plates (gamma >= 0) rounding only, 1e-15 relative (edge-on measured
%   1.0e-15 for Cp and 5.5e-16 for Ctau against the analytic limit, 2026-12-04).
%   On LEEWARD plates (gamma < 0) the incident normal coefficient is a difference
%   of two terms that cancel to exp(-gamma^2 s^2) of their size, so its RELATIVE
%   error grows with s: measured 2026-12-04 at gamma = -1 against the asymptotic
%   series of s sqrt(pi) erfcx(s) (summed to its smallest term) 2.0e-12 at
%   s = 7.5, 3.1e-12 at s = 10 and 2.5e-11 at s = 15. Its ABSOLUTE size is then
%   below 1e-29 (4e-30 at s = 7.5 to 7e-105 at s = 15), so the force on such a
%   plate is exact to far below any other error in the chain (HANDOVER O-20).
%   Z = erfc(-gamma s) keeps leeward plates positive where 1 + erf(gamma s)
%   cancels to 0 or below (measured 2026-09-07). Agreement with the numerical kinetic-theory integration in
%   tests/oracles/pyxcheck/sentman_check.py is measured by the reference test (the
%   oracle's own Simpson error is below 1e-10). The model error is the gas-
%   surface interaction itself: Sentman with alpha = 0.85 agrees with GRACE/
%   CHAMP-derived coefficients to 5-10 % (March et al. 2019); the tangential
%   term of a leeward plate (gamma < 0) is exponentially small, not zero.
%
%   VERIFIED AGAINST A PUBLISHED CLOSED FORM. At alpha = 1 the normal coefficient
%   at normal incidence IS the flat-plate drag coefficient of Walker, Mehta &
%   Koller (2014, JSR 51(5) 1522, eq. 12), and reproduces it to 1.6e-15 relative
%   at speed ratios 5, 7 and 9 (tests/tNgfKernel, oracle
%   tests/oracles/pyxcheck/dria_plate_check.py). That is the first check of this chain
%   against arithmetic written outside this project.
%
%   WHERE THIS IMPLEMENTATION SITS AMONG THE PUBLISHED ONES, and it is not the
%   most accurate one. Three treatments of INCOMPLETE accommodation are in use:
%     (a) the energy-flux form this toolbox implements (Sentman with
%         Koppenwallner's re-emission ratio, as Doornbos 2011 writes it), which
%         carries (1 - alpha)/2 of the incident energy into the re-emitted speed;
%     (b) the kinetic-temperature form T_kr = T_ki (1 - alpha) + alpha T_w
%         (Pilinski; Walker eqs. 10-12), which carries (1 - alpha) 2/3;
%     (c) sampling the Cercignani-Lampis-Lord kernels, which is the physically
%         correct reflected velocity distribution and needs a DSMC, not a closed
%         form.
%   MEASURED on the plate, this toolbox against (b): 0 at alpha = 1 by identity,
%   1.7 % at alpha = 0.95, 2.4 % at 0.90, 5.6 % at alpha = 0 (2026-09-16; this
%   toolbox reads LOWER). PUBLISHED, (b) against (c) for the GRACE geometry:
%   ~1.4 % at alpha = 0.9 and ~1.7 % at alpha = 0, and for a flat plate ~1.3 % at
%   normal incidence falling to ~0.5 % at 77.5 deg (Walker et al. 2014, sect. IV).
%   The two are different quantities and do not simply add. At the alpha ~ 0.85-1
%   of a LEO surface they are each of order 1-2 % of the drag coefficient, which
%   is well inside the 5-10 % the accommodation coefficient itself is uncertain
%   by -- which is why the closed form is kept, and why the number is stated here
%   rather than left for a reader to assume it is zero.
%
% ERRORS
%   NonGravForces:gsiCoefficients:unsupportedModel   cll or schamberg (O-17)
%   NonGravForces:gsiCoefficients:inputShape         arrays not compatible for expansion
%   NonGravForces:gsiCoefficients:inputRange         s <= 0, theta outside [0, pi], alpha outside [0, 1], Tw or Tinf <= 0
%   NonGravForces:gsiCoefficients:inputCd            constantCd without a positive Cd
%   NonGravForces:gsiCoefficients:inputSpecular      maxwell without a SpecularFraction in [0, 1]
%   NonGravForces:gsiCoefficients:numericNaN         NaN or Inf in an input
%   NonGravForces:gsiCoefficients:numericComplex     a complex input (erfc would raise MATLAB:erfc:notFullReal)
%
% REFERENCES
%   Sentman L.H. (1961) Free molecule flow theory and its application to the
%   determination of aerodynamic forces, LMSC-448514. Doornbos E. (2011)
%   Thermospheric density and wind determination from satellite dynamics,
%   Ch. 3 (eqs 3.55-3.57). Koppenwallner G. (2008) Comment on special section:
%   new perspectives on the satellite drag environments, JSR 45(6). Wöske F.
%   (2019) PhD thesis, eq. 5.20. March G., van den IJssel J., Siemes C., Visser P.N.A.M.,
%   Doornbos E.N., Pilinski M. (2021) J. Space Weather Space Clim. 11, 54,
%   DOI 10.1051/swsc/2021035.
%
% EXAMPLE
%   [Cp, Ctau, info] = NonGravForces.kernel.gsiCoefficients("sentman", 8, 0, 1, 300, 1000);
%   [Cp, info.CD]   % head-on plate: 2.137 (2 + 1/64 incident, 0.121 re-emission)
%
% See also NonGravForces.kernel.dragPanelForce, NonGravForces.kernel.accommodation.
%
% KEYWORDS gas-surface interaction Sentman Maxwell drag coefficient free molecular
% Created 2026-09-07 by Claude Fable 5.1 (Anthropic).
arguments
    model (1,1) string {mustBeMember(model, ["sentman","maxwell","constantCd","cll","schamberg"])}
    s double
    theta double
    alpha double
    Tw_K double
    Tinf_K double
    options.Cd double = []
    options.SpecularFraction double = []
    options.Derivatives (1,1) logical = false
    options.Provenance (1,1) logical = true
end
unit = "gsiCoefficients";
if any(model == ["cll","schamberg"])
    NonGravForces.fail(unit, "unsupportedModel", ...
        "model %s has no closed flat-plate form and no oracle in this toolbox (HANDOVER O-17) -> use sentman, maxwell or constantCd", model);
end
if ~(isreal(s) && isreal(theta) && isreal(alpha) && isreal(Tw_K) && isreal(Tinf_K) && isreal(options.Cd) && isreal(options.SpecularFraction))
    NonGravForces.fail(unit, "numericComplex", "an input is complex -> pass real speed ratios, angles, coefficients and temperatures");
end
if any(~isfinite(theta(:)))
    NonGravForces.fail(unit, "numericNaN", "theta contains NaN/Inf -> screen the geometry");
end
if any(theta(:) < 0 | theta(:) > pi)
    NonGravForces.fail(unit, "inputRange", "theta must lie in [0, pi] rad -> take atan2(|n x u|, n.u), not a signed angle");
end
gamma = cos(theta);                                 % n.v, the cosine of the incidence angle
l = sin(theta);
info.model = model;
if model == "constantCd"
    [Cp, Ctau, info] = localConstantCd(unit, info, gamma, l, options);
else
    localCheckKinetic(unit, s, theta, alpha, Tw_K, Tinf_K);
    x = struct('s', s, 'gamma', gamma, 'l', l, 'alpha', alpha, 'Tw_K', Tw_K, 'Tinf_K', Tinf_K);
    [Cp, Ctau, info, kin] = localKineticCoefficients(unit, info, model, x, options.SpecularFraction);
    if options.Derivatives
        info = localDerivatives(info, model, x, kin, size(Cp));
    end
end
info.CD = Cp .* gamma + Ctau .* l;
info.CL = Cp .* l - Ctau .* gamma;
if nargout > 2 && options.Provenance
    info.provenance = NonGravForces.provenance("kernel.gsiCoefficients", 'Options', struct('model', model, 'Cd', options.Cd, 'SpecularFraction', options.SpecularFraction));
end
end

% ---------------------------------------------------------------------------------------
function [Cp, Ctau, info] = localConstantCd(unit, info, gamma, l, options)
%LOCALCONSTANTCD Every windward plate pushed along the gas stream; s, alpha, Tw and Tinf are not read.
if isempty(options.Cd) || ~isscalar(options.Cd) || ~(options.Cd > 0) || ~isfinite(options.Cd)
    NonGravForces.fail(unit, "inputCd", "constantCd needs a positive scalar 'Cd' -> pass 'Cd', 2.2 for a GRACE-class body");
end
Cp = options.Cd .* max(gamma, 0) .* gamma;
Ctau = options.Cd .* max(gamma, 0) .* l;
info.vRatio = [];
info.CpIncident = Cp;
info.CpReemitted = zeros(size(Cp));
if options.Derivatives
    % constantCd has neither an accommodation coefficient nor a speed ratio.
    info.dCp_dalpha = zeros(size(Cp)); info.dCtau_dalpha = zeros(size(Cp));
    info.dCp_ds = zeros(size(Cp));     info.dCtau_ds = zeros(size(Cp));
    info.dCpIncident_ds = zeros(size(Cp)); info.dCpReemitted_ds = zeros(size(Cp));
end
end

% ---------------------------------------------------------------------------------------
function localCheckKinetic(unit, s, theta, alpha, Tw_K, Tinf_K)
%LOCALCHECKKINETIC Finiteness, shape and range of the inputs sentman and maxwell read, in that order.
for v = {s, alpha, Tw_K, Tinf_K}
    if any(~isfinite(v{1}(:)))
        NonGravForces.fail(unit, "numericNaN", "s, alpha, Tw_K or Tinf_K contain NaN/Inf -> check the density and temperature inputs");
    end
end
localCheckExpansion(unit, s, theta, alpha, Tw_K, Tinf_K);
if any(s(:) <= 0) || any(alpha(:) < 0 | alpha(:) > 1) || any(Tw_K(:) <= 0) || any(Tinf_K(:) <= 0)
    NonGravForces.fail(unit, "inputRange", "s > 0, alpha in [0, 1], Tw_K > 0, Tinf_K > 0 are required -> check the inputs");
end
end

% ---------------------------------------------------------------------------------------
function localCheckExpansion(unit, varargin)
%LOCALCHECKEXPANSION Refuse arrays that implicit expansion cannot combine: in every dimension the
%   sizes other than 1 must agree. Exactly the rule of MATLAB's elementwise operators, checked from the
%   sizes alone (no array is allocated, and no other error is mistaken for a shape error).
nd = max(cellfun(@ndims, varargin));
for d = 1:nd
    n = cellfun(@(a) size(a, d), varargin);
    if numel(unique(n(n ~= 1))) > 1
        sz = cellfun(@(a) mat2str(size(a)), varargin, 'UniformOutput', false);
        NonGravForces.fail(unit, "inputShape", "s, theta, alpha, Tw_K, Tinf_K must be compatible for implicit expansion -> got %s, %s, %s, %s, %s", sz{:});
    end
end
end

% ---------------------------------------------------------------------------------------
function [Cp, Ctau, info, kin] = localKineticCoefficients(unit, info, model, x, sig)
%LOCALKINETICCOEFFICIENTS Sentman's closed forms, and maxwell's specular split of them.
%   kin carries the intermediate terms P, Z and vRatio that localDerivatives differentiates, and sig.
gamma = x.gamma; l = x.l; s = x.s;
P = exp(-(gamma .* s).^2) ./ s;
Z = erfc(-gamma .* s);                              % = 1 + erf(gamma s) without cancellation on leeward plates (gamma s << 0)
CpInc = gamma .* P / sqrt(pi) + (gamma.^2 + 1 ./ (2 * s.^2)) .* Z;
CtauInc = l .* (P / sqrt(pi) + gamma .* Z);
vRatio = sqrt(0.5 * ((1 - x.alpha) + x.alpha .* 2 .* x.Tw_K ./ (x.Tinf_K .* s.^2)));   % = sqrt((1/2)[1 + alpha(2Tw/(Tinf s^2) - 1)]) without the 1 - 1 cancellation at alpha = 1
CpRe = 0.5 * vRatio .* (gamma * sqrt(pi) .* Z + P);
switch model
    case "sentman"
        Cp = CpInc + CpRe;
        Ctau = CtauInc + zeros(size(Cp));
        info.CpIncident = CpInc + zeros(size(Cp));
        info.CpReemitted = CpRe + zeros(size(Cp));
    case "maxwell"
        if isempty(sig) || ~isscalar(sig) || ~isfinite(sig) || sig < 0 || sig > 1
            NonGravForces.fail(unit, "inputSpecular", "maxwell needs a scalar 'SpecularFraction' in [0, 1] -> pass 'SpecularFraction', 0.1");
        end
        % the diffuse part (1 - sig) carries incident and re-emitted momentum, the specular part doubles the
        % incident normal momentum: incident (1 + sig) CpInc, re-emitted (1 - sig) CpRe
        grid = zeros(size(CpInc)) + zeros(size(CpRe));      % the broadcast shape of the two parts
        info.CpIncident = (1 + sig) * CpInc + grid;
        info.CpReemitted = (1 - sig) * CpRe + grid;
        Cp = info.CpIncident + info.CpReemitted;
        Ctau = (1 - sig) * CtauInc + zeros(size(Cp));
end
info.vRatio = vRatio + zeros(size(Cp));
kin = struct('P', P, 'Z', Z, 'vRatio', vRatio, 'sig', sig);
end

% ---------------------------------------------------------------------------------------
function info = localDerivatives(info, model, x, kin, sz)
%LOCALDERIVATIVES d/ds and d/dalpha of the coefficients of localKineticCoefficients.
%   Differentiated from its lines, in the same order, so a change to one is visible against the
%   other. E = exp(-(gamma s)^2) is the exponential inside P and dZ/ds.
gamma = x.gamma; l = x.l; s = x.s; alpha = x.alpha;
P = kin.P; Z = kin.Z; vRatio = kin.vRatio; sig = kin.sig;
E = exp(-(gamma .* s).^2);
dP_ds = -E .* (2 * (gamma .* s).^2 + 1) ./ s.^2;
dZ_ds = 2 * gamma .* E / sqrt(pi);
dCpInc_ds = gamma / sqrt(pi) .* dP_ds - Z ./ s.^3 + (gamma.^2 + 1 ./ (2 * s.^2)) .* dZ_ds;
dCtauInc_ds = l .* (dP_ds / sqrt(pi) + gamma .* dZ_ds);
b = 2 * x.Tw_K ./ (x.Tinf_K .* s.^2);               % the alpha-weighted term inside vRatio^2
vSafe = max(vRatio, realmin);                       % vRatio = 0 only at alpha = 1, Tw = 0
dv_dalpha = 0.25 * (b - 1) ./ vSafe;
dv_ds = -alpha .* b ./ (2 * s .* vSafe);
bracket = gamma * sqrt(pi) .* Z + P;
dCpRe_dalpha = 0.5 * dv_dalpha .* bracket;
dCpRe_ds = 0.5 * dv_ds .* bracket + 0.5 * vRatio .* (gamma * sqrt(pi) .* dZ_ds + dP_ds);
switch model
    case "sentman"
        info.dCp_ds = dCpInc_ds + dCpRe_ds;
        info.dCtau_ds = dCtauInc_ds + zeros(sz);
        info.dCp_dalpha = dCpRe_dalpha + zeros(sz);
        info.dCpIncident_ds = dCpInc_ds + zeros(sz);
        info.dCpReemitted_ds = dCpRe_ds + zeros(sz);
    case "maxwell"
        info.dCpIncident_ds = (1 + sig) * dCpInc_ds + zeros(sz);
        info.dCpReemitted_ds = (1 - sig) * dCpRe_ds + zeros(sz);
        info.dCp_ds = info.dCpIncident_ds + info.dCpReemitted_ds;
        info.dCtau_ds = (1 - sig) * dCtauInc_ds + zeros(sz);
        info.dCp_dalpha = (1 - sig) * dCpRe_dalpha + zeros(sz);
end
% alpha reaches the tangential coefficient through nothing: the re-emitted molecules leave
% diffusely and carry no net tangential momentum.
info.dCtau_dalpha = zeros(sz);
end
