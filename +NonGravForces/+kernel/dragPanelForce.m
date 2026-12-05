function [F, info] = dragPanelForce(macro, rho_kg_m3, species, T_K, vrelBody_m_s, options)
%DRAGPANELFORCE Per-panel free-molecular gas force in the body frame, species by species.
%
%   [F, info] = NonGravForces.kernel.dragPanelForce(macro, rho_kg_m3, species, T_K, vrelBody_m_s, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300)
%   [F, info] = NonGravForces.kernel.dragPanelForce(macro, rho_kg_m3, [], [], vrelBody_m_s, 'Model', "constantCd", 'Cd', 2.2)
%   [F, info] = NonGravForces.kernel.dragPanelForce(___, 'Shadow', geom.flowShadow(...))
%   [F, info] = NonGravForces.kernel.dragPanelForce(___, 'Alpha', kernel.accommodation("walker2014", ...))
%
%   For every plate k and epoch, with v the satellite velocity relative to the
%   gas (body frame), gamma_k = n_k . v/|v|, l_k = |n_k x v|/|v| (the sine of the
%   incidence angle) and the tangential stream direction
%   t_k = (-v/|v| + gamma_k n_k)/l_k,
%
%       F_k = (1/2) |v|^2 A_k  sum_j rho_j [ (fP Cp_inc + fN Cp_re)_jk (-n_k) + (fT Ctau)_jk t_k ],
%
%   where the sum runs over the MSIS species j with mass density rho_j = n_j m_j
%   and its own speed ratio s_j = |v| / sqrt(2 k T / m_j) (Doornbos 2011 eq. 3.57:
%   the mixture coefficient is the mass-weighted mean of the per-species
%   coefficients; treating the gas as air with R = 287 J/kg/K biases s by
%   sqrt(29/16) = 1.35 at 500 km, defect D1b of the predecessor). Cp_inc and
%   Cp_re are gsiCoefficients' incident and re-emitted normal coefficients.
%
%   SELF-SHADOWING ('Shadow'). A geom.flowShadow struct supplies, per plate,
%   epoch and species, the occluded fraction of the incident number flux (fN,
%   scaling the re-emitted momentum), of the normal momentum (fP) and of the
%   tangential momentum (fT); constantCd reads its parallel-beam field .beam. A
%   plain NxK array is one fraction applied to every term of every species (the
%   hyperthermal approximation). Omitted, there is no self-shadowing.
%
%   ACCOMMODATION ('Alpha'). A scalar or 1xK coefficient, or a
%   kernel.accommodation struct. A struct with .coverage describes a surface of
%   two states (walker2014, sesam): the re-emitted momentum is
%   theta Cp_re(alpha_a) + (1 - theta) Cp_re(alpha_s), which is the drag-coefficient
%   mixture of that model exactly, because alpha enters nothing else.
%
%   The model constantCd uses rho directly and needs neither species nor T.
%   Forces are per plate (principle P2): assemble sums them and forms torques.
%   The four gas inputs are the fields of kernel.singleEpoch's gas struct for K
%   epochs: rho_kg_m3 = gas.rho, species = gas.species, T_K = gas.T_K,
%   vrelBody_m_s = gas.vrel_body (and 'Shadow' = gas.shadow as a fraction).
%
% INPUT ARGUMENTS
%   Name          Size  Type    Units   Description
%   ----          ----  ----    -----   -----------
%   macro         1x1   MacroModel      Panel model (areas A, normals N in body frame)
%   rho_kg_m3     1xK   double  kg/m^3  Total mass density (env.density); used by constantCd
%                                       and reported for the species-sum check
%   species       8xK   double  1/m^3   Number densities in const.speciesName order (env.density),
%                                       >= 0; may be [] for constantCd
%   T_K           1xK   double  K       Gas kinetic temperature at the satellite (density's T(2,:));
%                                       may be [] for constantCd
%   vrelBody_m_s  3xK   double  m/s     Satellite velocity relative to the gas, body frame,
%                                       1e-3 <= |v| <= 299792458 (below and above, the closed
%                                       forms overflow: 1/(2 s^2) at |v| < ~1e-151, (1/2)|v|^2 at
%                                       |v| > ~1e154, NaN without this limit; measured 2026-12-04)
%
% NAME-VALUE ARGUMENTS
%   Name              Size      Type           Units  Description
%   ----              ----      ----           -----  -----------
%   Model             1x1       string         -      "sentman" | "maxwell" | "constantCd" (required; no default)
%   Alpha             1x1|1xK   double|struct  -      Accommodation coefficient, or a kernel.accommodation struct;
%                                                     required by sentman/maxwell
%   Tw_K              1x1|1xK   double         K      Wall temperature, required by sentman/maxwell
%   Cd                1x1       double         -      Drag coefficient, required by constantCd
%   SpecularFraction  1x1       double         -      Required by maxwell
%   Shadow            NxK       double|struct  -      Self-shadowing: a geom.flowShadow struct, or one fraction per
%                                                     plate and epoch; default none
%
% OUTPUT ARGUMENTS
%   Name     Size    Type    Units  Description
%   ----     ----    ----    -----  -----------
%   F        3xNxK   double  N      Force on each plate, body frame
%   info     1x1     struct  -      .gamma (NxK), .theta_rad (NxK), .speed_m_s (1xK), .speedRatio
%                                   (8xK, NaN for constantCd), .Cp .Ctau (NxK, mass-weighted mixture
%                                   coefficients per unit rho, shadowing included in every form: the
%                                   flow ratios, the plain NxK fraction and constantCd's beam fraction
%                                   alike, so F = (1/2)|v|^2 A rhoSpecies [Cp (-n) + Ctau t]), .rhoSpecies_kg_m3
%                                   (1xK, sum of n_j m_j), .model, .shadow ("none" | "fraction" |
%                                   "flow"), .provenance
%
% ACCURACY
%   Exact assembly of the gsiCoefficients closed forms; rounding 1e-15. The
%   species sum does NOT reproduce the density backend's total exactly: measured
%   3.7e-4 to 5.7e-4 relative against msis00 (2026-09-07, three epochs at 480-500 km),
%   because NRLMSISE-00 forms its total from its own molecular masses and this unit
%   re-forms it from const.speciesMass. The forces use the species sum, so the
%   difference is a statement about the reported total, not an error in the force.
%   The drag force error is dominated by the density (10-30 %, HANDOVER E) and by
%   the gas-surface model (5-10 %), not by this assembly. A plate exactly edge-on
%   (l = 0 or gamma = 0) gets its exact limit, no NaN. The self-shadow ratios
%   carry their own accuracy statement (geom.flowShadow).
%
% ERRORS
%   NonGravForces:dragPanelForce:inputMacro    macro is not a NonGravForces.geom.MacroModel
%   NonGravForces:dragPanelForce:inputModel    'Model' missing or not in the set, or its required options absent
%   NonGravForces:dragPanelForce:inputShape    rho_kg_m3, species, T_K, vrelBody_m_s, Alpha, Tw_K or Shadow with the wrong shape
%   NonGravForces:dragPanelForce:inputRange    |v| outside [1e-3, 299792458] m/s, rho < 0, a species density < 0
%                                              (sentman/maxwell), T_K <= 0, Tw <= 0, a fraction or a number/normal ratio outside [0, 1]
%                                              (the tangential ratio is signed and need only be finite), or an
%                                              accommodation struct's alpha/coverage/alphaSubstrate outside [0, 1]
%   NonGravForces:dragPanelForce:numericNaN    NaN/Inf in an input
%   NonGravForces:gsiCoefficients:*            propagated from the coefficient model (e.g. inputCd, inputSpecular)
%   NonGravForces:accommodation:*              propagated when a numeric Alpha is validated
%
% REFERENCES
%   Sentman (1961); Doornbos E. (2011) Thermospheric density and wind
%   determination from satellite dynamics, Ch. 3; Moe K., Moe M.M. (2005)
%   Planet. Space Sci. 53:793-801; Walker, Mehta & Koller (2014) J. Spacecraft
%   Rockets 51(5); HANDOVER C.1 defects D1, D1b; HANDOVER LP-C WP-C1, WP-C7.
%
% EXAMPLE
%   mm = NonGravForces.geom.graceFO("C");
%   c = NonGravForces.const();
%   sp = [2e13; 8e13; 4e11; 1e10; 2e9; 5e10; 1e12; 1e12];   % 1/m^3 per species, const.speciesName order (O-dominated)
%   rho = sum(sp .* c.speciesMass(:) / c.NA);              % kg/m^3, the species sum
%   vrel = [7590; 120; -45];                                % m/s, body frame
%   F = NonGravForces.kernel.dragPanelForce(mm, rho, sp, 1000, vrel, 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
%   a = sum(F, 2) / mm.mass_kg                              % 3x1 m/s^2, -4.0e-7 along x (against vrel)
%
% See also NonGravForces.kernel.gsiCoefficients, NonGravForces.kernel.accommodation, NonGravForces.geom.flowShadow, NonGravForces.kernel.assemble, NonGravForces.kernel.singleEpoch.
%
% KEYWORDS drag per-panel force free molecular species Sentman self-shadowing accommodation
% Created 2026-09-07 by Claude Fable 5.1 (Anthropic); flow shadowing and two-state accommodation 2026-09-15 by Claude Opus 5 (Anthropic).
arguments
    macro
    rho_kg_m3 double
    species double
    T_K double
    vrelBody_m_s double
    options.Model string = string.empty
    options.Alpha = []
    options.Tw_K double = []
    options.Cd double = []
    options.SpecularFraction double = []
    options.Shadow = []
end
unit = "dragPanelForce";
rho = rho_kg_m3; vrel = vrelBody_m_s;
if ~isa(macro, 'NonGravForces.geom.MacroModel')
    NonGravForces.fail(unit, "inputMacro", "macro must be a NonGravForces.geom.MacroModel -> build one with geom.graceFO or geom.boxWing");
end
if isempty(options.Model) || ~isscalar(options.Model) || ~any(options.Model == ["sentman","maxwell","constantCd"])
    NonGravForces.fail(unit, "inputModel", "'Model' must be sentman, maxwell or constantCd -> state the gas-surface model explicitly");
end
model = options.Model;
K = size(vrel, 2);
if ~(ismatrix(vrel) && size(vrel, 1) == 3 && isequal(size(rho), [1 K]))
    NonGravForces.fail(unit, "inputShape", "vrelBody_m_s must be 3xK and rho_kg_m3 1xK -> got %s and %s", mat2str(size(vrel)), mat2str(size(rho)));
end
if model ~= "constantCd" && ~(isequal(size(species), [8 K]) && isequal(size(T_K), [1 K]))
    NonGravForces.fail(unit, "inputShape", "species must be 8xK and T_K 1xK for %s -> got %s and %s (env.density returns them)", model, mat2str(size(species)), mat2str(size(T_K)));
end
N = macro.n;
sh = localShadow(unit, options.Shadow, N, K, model);
if any(~isfinite(vrel(:))) || any(~isfinite(rho)) || any(~isfinite(species(:))) || any(~isfinite(T_K(:)))
    NonGravForces.fail(unit, "numericNaN", "an input contains NaN/Inf -> screen the density, temperature and velocity");
end
U = vecnorm(vrel);
if any(~(U >= 1e-3 & U <= 299792458)) || any(rho < 0) || (model ~= "constantCd" && any(T_K <= 0))
    NonGravForces.fail(unit, "inputRange", "|vrel| must lie in [1e-3, 299792458] m/s, rho >= 0 and T_K > 0 -> check the inputs (outside that speed range the closed forms overflow to NaN)");
end
% A negative number density would enter a batch as a negative mass and be skipped alone (the per-species
% skip below tests the whole row), so the same epoch gave opposite drag signs by batch size. Refused.
if model ~= "constantCd" && any(species(:) < 0)
    NonGravForces.fail(unit, "inputRange", "species number densities must be >= 0 -> got %g; check the density backend or the interpolated species table", min(species(:)));
end
v = vrel ./ U;                                      % 3xK, direction of the satellite through the gas
Nrm = macro.N;                                      % 3xN outward normals
A = macro.A(:);                                     % Nx1
[gamma, ~, tdir, theta] = plateIncidence(Nrm, v);   % gamma = n.v, l = |n x v| (atan2 form, well conditioned at 0 and 180 deg)
switch model
    case "constantCd"
        [Cp, Ctau] = NonGravForces.kernel.gsiCoefficients("constantCd", [], theta, [], [], [], 'Cd', options.Cd);
        rhoCp = rho .* Cp; rhoCtau = rho .* Ctau;   % NxK, mass-weighted (single "species")
        sRatio = nan(8, K); rhoSp = rho;
    otherwise
        if isempty(options.Alpha) || isempty(options.Tw_K)
            NonGravForces.fail(unit, "inputModel", "%s needs 'Alpha' and 'Tw_K' -> pass the accommodation (kernel.accommodation) and the wall temperature", model);
        end
        acc = localAccommodation(unit, options.Alpha, species, T_K, K);
        Tw = localWallTemperature(unit, options.Tw_K, K);
        [rhoCp, rhoCtau, rhoSp, sRatio] = localMixtureCoefficients(model, options.SpecularFraction, species, T_K, U, theta, acc, Tw, sh);
end
scale = 0.5 * U.^2 .* A;                            % NxK
rhoCpInfo = rhoCp; rhoCtauInfo = rhoCtau;           % the mixture coefficients info reports
if sh.kind == "fraction" || (sh.kind == "flow" && model == "constantCd")
    scale = scale .* sh.beam;
    rhoCpInfo = rhoCp .* sh.beam; rhoCtauInfo = rhoCtau .* sh.beam;   % the beam fraction is part of the coefficient too
end
fn = -scale .* rhoCp;                               % along -n
ft = scale .* rhoCtau;                              % along t
F = zeros(3, N, K);
for k = 1:N
    F(:, k, :) = reshape(Nrm(:, k) .* fn(k, :), 3, 1, K) + tdir(:, k, :) .* reshape(ft(k, :), 1, 1, K);
end
if nargout > 1
    info.model = model;
    info.gamma = gamma;
    info.theta_rad = theta;
    info.speed_m_s = U;
    info.speedRatio = sRatio;
    info.rhoSpecies_kg_m3 = rhoSp;
    info.Cp = rhoCpInfo ./ max(rhoSp, realmin);
    info.Ctau = rhoCtauInfo ./ max(rhoSp, realmin);
    info.shadow = sh.kind;
    info.provenance = NonGravForces.provenance("kernel.dragPanelForce", 'Options', struct('Model', model, 'Tw_K', options.Tw_K, 'Cd', options.Cd, 'SpecularFraction', options.SpecularFraction, 'shadow', sh.kind));
end
end

% ---------------------------------------------------------------------------------------
function [rhoCp, rhoCtau, rhoSp, sRatio] = localMixtureCoefficients(model, sigma, species, T_K, U, theta, acc, Tw, sh)
%LOCALMIXTURECOEFFICIENTS Density-weighted sums over the species of the normal and tangential coefficients.
%   rhoCp = sum_j rho_j (fP Cp_inc + fN Cp_re)_j and rhoCtau = sum_j rho_j (fT Ctau)_j, NxK; the flow
%   ratios apply only to a geom.flowShadow struct (a plain fraction scales the whole force later).
[N, K] = size(theta);
[sRatio, mass] = speciesSpeedRatio(U, T_K);         % 8xK
rhoCp = zeros(N, K); rhoCtau = zeros(N, K); rhoSp = zeros(1, K);
extra = {'Provenance', false};
if model == "maxwell", extra = [extra, {'SpecularFraction', sigma}]; end
for j = 1:8
    rhoj = species(j, :) * mass(j);                 % 1xK
    rhoSp = rhoSp + rhoj;
    if ~any(rhoj > 0), continue; end
    [~, Ctj, gi] = NonGravForces.kernel.gsiCoefficients(model, sRatio(j, :), theta, acc.alpha, Tw, T_K, extra{:});
    CpRe = gi.CpReemitted;
    if ~isempty(acc.coverage)
        [~, ~, gs] = NonGravForces.kernel.gsiCoefficients(model, sRatio(j, :), theta, acc.alphaSubstrate, Tw, T_K, extra{:});
        CpRe = acc.coverage .* gi.CpReemitted + (1 - acc.coverage) .* gs.CpReemitted;
    end
    switch sh.kind
        case "flow"
            rhoCp = rhoCp + rhoj .* (sh.normal(:, :, j) .* gi.CpIncident + sh.number(:, :, j) .* CpRe);
            rhoCtau = rhoCtau + rhoj .* (sh.tangential(:, :, j) .* Ctj);
        otherwise
            rhoCp = rhoCp + rhoj .* (gi.CpIncident + CpRe);
            rhoCtau = rhoCtau + rhoj .* Ctj;
    end
end
end

% ---------------------------------------------------------------------------------------
function Tw = localWallTemperature(unit, Tw_K, K)
%LOCALWALLTEMPERATURE The wall temperature as 1xK, validated.
if ~(isscalar(Tw_K) || isequal(size(Tw_K), [1 K]))
    NonGravForces.fail(unit, "inputShape", "Tw_K must be 1x1 or 1x%d -> got %s", K, mat2str(size(Tw_K)));
end
Tw = Tw_K + zeros(1, K);
if any(~isfinite(Tw))
    NonGravForces.fail(unit, "numericNaN", "Tw_K contains NaN/Inf -> pass a finite wall temperature");
end
if any(Tw <= 0)
    NonGravForces.fail(unit, "inputRange", "Tw_K must be > 0 -> got %g", min(Tw));
end
end

% ---------------------------------------------------------------------------------------
function sh = localShadow(unit, S, N, K, model)
%LOCALSHADOW The three accepted forms of 'Shadow', validated once.
%   sh.kind is "none", "fraction" or "flow"; sh.beam (NxK) is the parallel-beam fraction (the plain
%   fraction, or a flowShadow's .beam); sh.number, .normal, .tangential (NxKx8) are the flow ratios.
sh = struct('kind', "none", 'beam', [], 'number', [], 'normal', [], 'tangential', []);
if isempty(S)
    return
end
if isstruct(S)
    if ~(isscalar(S) && isfield(S, 'kind') && S.kind == "flow" && all(isfield(S, {'beam', 'number', 'normal', 'tangential'})))
        NonGravForces.fail(unit, "inputShape", "a struct 'Shadow' must be a geom.flowShadow result -> build it with geom.flowShadow(macro, vrel_body, T_K, ...)");
    end
    sh.kind = "flow";
    sh.beam = S.beam;
    if ~isequal(size(sh.beam), [N K])
        NonGravForces.fail(unit, "inputShape", "Shadow.beam must be NxK = %dx%d -> got %s (the flowShadow was built for other epochs or another macro model)", N, K, mat2str(size(sh.beam)));
    end
    if model ~= "constantCd"
        sh.number = S.number; sh.normal = S.normal; sh.tangential = S.tangential;
        if ~(isequal(size(sh.number), [N K 8]) && isequal(size(sh.normal), [N K 8]) && isequal(size(sh.tangential), [N K 8]))
            NonGravForces.fail(unit, "inputShape", "Shadow.number/.normal/.tangential must be NxKx8 = %dx%dx8 for %s -> build the flowShadow WITH the gas temperature", N, K, model);
        end
        % the tangential ratio is a signed quantity (geom.flowShadow, RANGES): finite is all it must be
        if any(~isfinite(sh.tangential(:)))
            NonGravForces.fail(unit, "numericNaN", "a tangential shadow ratio is NaN/Inf -> check the flowShadow output");
        end
    end
    vals = [sh.beam(:); sh.number(:); sh.normal(:)];
elseif isnumeric(S)
    sh.kind = "fraction";
    sh.beam = S;
    if ~isequal(size(sh.beam), [N K])
        NonGravForces.fail(unit, "inputShape", "Shadow must be NxK = %dx%d -> got %s", N, K, mat2str(size(sh.beam)));
    end
    vals = sh.beam(:);
else
    NonGravForces.fail(unit, "inputShape", "'Shadow' must be a geom.flowShadow struct or an NxK fraction array -> got %s", class(S));
end
if any(~isfinite(vals))
    NonGravForces.fail(unit, "numericNaN", "a shadow fraction is NaN/Inf -> check the selfShadow/flowShadow output");
end
if any(vals < 0 | vals > 1)
    NonGravForces.fail(unit, "inputRange", "shadow fractions must lie in [0, 1] -> check the selfShadow/flowShadow output");
end
end

% ---------------------------------------------------------------------------------------
function acc = localAccommodation(unit, a, species, T_K, K)
%LOCALACCOMMODATION A numeric coefficient is validated through accommodation("fixed"); a struct is taken as built.
%   acc.alpha (1xK), acc.coverage and acc.alphaSubstrate (1xK, or [] for a single state).
if isstruct(a)
    if ~(isscalar(a) && all(isfield(a, {'alpha', 'coverage', 'alphaSubstrate'})) && isequal(size(a.alpha), [1 K]))
        NonGravForces.fail(unit, "inputShape", "a struct 'Alpha' must be a kernel.accommodation result for these %d epochs -> build it with kernel.accommodation", K);
    end
    acc.alpha = a.alpha; acc.coverage = a.coverage; acc.alphaSubstrate = a.alphaSubstrate;
    if ~isempty(acc.coverage) && ~(isequal(size(acc.coverage), [1 K]) && isequal(size(acc.alphaSubstrate), [1 K]))
        NonGravForces.fail(unit, "inputShape", "the accommodation struct's coverage and alphaSubstrate must be 1x%d -> build it with kernel.accommodation", K);
    end
    v = [acc.alpha(:); acc.coverage(:); acc.alphaSubstrate(:)];
    if any(~isfinite(v)) || any(v < 0 | v > 1)
        NonGravForces.fail(unit, "inputRange", "accommodation coefficients and coverage must lie in [0, 1] -> check the accommodation struct");
    end
else
    fixed = NonGravForces.kernel.accommodation("fixed", species, T_K, 'Alpha', a);
    acc.alpha = fixed.alpha; acc.coverage = []; acc.alphaSubstrate = [];
end
end
