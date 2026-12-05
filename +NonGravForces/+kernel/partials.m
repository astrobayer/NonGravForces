function [dF, info] = partials(what, wrt, macro, options)
%PARTIALS Analytic derivatives of the per-panel kernel forces with respect to one scalar parameter.
%
%   dF = NonGravForces.kernel.partials("drag", "alpha", macro, 'Rho_kg_m3', rho, 'Species', sp, ...
%                                      'T_K', T, 'VrelBody_m_s', v, 'Model', "sentman", 'Alpha', a, 'Tw_K', tw)
%   dF = NonGravForces.kernel.partials("drag", "speed", macro, ___)
%   dF = NonGravForces.kernel.partials("radiation", "pressureScale", macro, 'Sources', src)
%   dF = NonGravForces.kernel.partials("thermal", "temperature", macro, 'Tpanel_K', Tp)
%
%   Returns d(F_k)/d(parameter) for every panel and epoch, in the same 3xNxK
%   layout and body frame as the force itself, so a caller differentiates the
%   assembled force by running kernel.assemble on the derivative (both are
%   linear reductions). This unit differentiates only what has a closed form;
%   the state derivatives d/dr and d/dv run through the atmosphere model and a
%   MEX gateway and are taken numerically by Model.partials.
%
%   PARAMETERS
%     "drag" / "alpha"          the energy accommodation coefficient. Only the
%                               re-emitted normal momentum depends on it, so the
%                               tangential derivative is identically zero. For a
%                               pilinski2010 or pilinski2011 struct it is the
%                               derivative at the model's alpha with n_O and T
%                               held fixed (the model's own dependence on them is
%                               not included).
%     "drag" / "densityScale"   a multiplicative scale on every species number
%                               density. The force is linear in it, so the
%                               derivative is the force (this is the sensitivity
%                               app.densityInversion inverts).
%     "drag" / "speed"          the magnitude of the relative velocity with its
%                               direction held fixed. Both the dynamic pressure
%                               (quadratic) and every species speed ratio
%                               (linear) depend on it.
%     "radiation" / "pressureScale"  a multiplicative scale on every source
%                               pressure; the force is linear in it.
%     "thermal" / "temperature" each panel's own temperature. The force goes as
%                               T^4, so dF_k/dT_k = 4 F_k / T_k and the
%                               derivative with respect to another panel is zero;
%                               only the diagonal is returned.
%
%   The coefficient derivatives come from kernel.gsiCoefficients with
%   'Derivatives', true, where they sit beside the closed form they
%   differentiate, so the two cannot drift apart (rule R1).
%
% INPUT ARGUMENTS
%   Name    Size  Type    Units  Description
%   ----    ----  ----    -----  -----------
%   what    1x1   string  -      "drag" | "radiation" | "thermal"
%   wrt     1x1   string  -      the parameter, from the list above
%   macro   1x1   MacroModel     the panel model the force was computed with
%
% NAME-VALUE ARGUMENTS
%   Name              Size    Type    Units   Description
%   ----              ----    ----    -----   -----------
%   Rho_kg_m3         1xK     double  kg/m^3  total mass density (drag)
%   Species           8xK     double  1/m^3   number densities (drag; not for constantCd)
%   T_K               1xK     double  K       gas kinetic temperature (drag)
%   VrelBody_m_s      3xK     double  m/s     relative velocity, body frame (drag)
%   Model             1x1     string  -       "sentman" | "maxwell" | "constantCd" (drag)
%   Alpha             1x1|1xK double|struct -  accommodation coefficient or kernel.accommodation struct (drag, kinetic models)
%   Tw_K              1x1|1xK double  K       wall temperature (drag, kinetic models)
%   Cd                1x1     double  -       drag coefficient (drag, constantCd)
%   SpecularFraction  1x1     double  -       specular fraction (drag, maxwell)
%   Shadow            NxK     double|struct -  geom.flowShadow struct or one fraction per plate and epoch (drag), held fixed; default none
%   Sources           1x1     struct  -       source list (radiation), as env.radiationSources
%   RadiationShadow   NxKxM   double  -       self-shadow fractions per plate, epoch and source (radiation), default all 1
%   Tpanel_K          NxK     double  K       panel temperatures (thermal)
%   Rho               1xK     double  kg/m^3  deprecated alias of Rho_kg_m3
%   Vrel_body         3xK     double  m/s     deprecated alias of VrelBody_m_s
%   RadShadow         NxKxM   double  -       deprecated alias of RadiationShadow
%   Temperature_K     NxK     double  K       deprecated alias of Tpanel_K
%   (each old name warns NonGravForces:partials:deprecatedName once per call and gives the same result)
%
% OUTPUT ARGUMENTS
%   Name    Size    Type    Units          Description
%   ----    ----    ----    -----          -----------
%   dF      3xNxK   double  N per unit of  derivative of the per-panel force
%                           the parameter
%   info    1x1     struct  -              .what, .wrt, .K, .N, .provenance, and .unit, the unit of dF
%                                          as a string: "N" (alpha, dimensionless), "N per unit scale"
%                                          (densityScale, pressureScale), "N/(m/s)" (speed), "N/K"
%                                          (temperature)
%
% ACCURACY
%   Closed forms differentiated term by term; rounding only, 1e-15 relative.
%   Verified against Richardson-extrapolated central differences of the force
%   itself: measured 2026-09-08, worst 3e-10 relative over the test grid, and
%   2026-12-04 on the branches that grid left out (maxwell, a flow shadow with
%   number/normal/tangential ratios that differ by plate and species, a plain
%   fraction shadow, a two-state surface, constantCd): d/dspeed 1.3e-12 relative,
%   d/dalpha 2.7e-12 (tests/tNgfKernel/partialsBranchesReference). A
%   complex-step verifier is NOT possible on this path: MATLAB's erf and erfc
%   raise MATLAB:erf:notFullReal on a complex argument and abs/vecnorm discard
%   the imaginary part, so no complex step survives Sentman's coefficients or
%   the speed.
%
% WARNINGS
%   NonGravForces:partials:deprecatedName  'Rho', 'Vrel_body', 'RadShadow' or 'Temperature_K' was used
%
% ERRORS
%   NonGravForces:partials:inputMacro     macro is not a MacroModel
%   NonGravForces:partials:unsupportedWrt the parameter is not defined for this force (alpha of a two-state surface included)
%   NonGravForces:partials:inputMissing   a name-value this combination needs was not given
%   NonGravForces:partials:inputShape     an input has the wrong shape
%   NonGravForces:partials:inputAlias     an option given under both its new and its deprecated name
%   NonGravForces:gsiCoefficients:*       propagated from the coefficient model
%   NonGravForces:dragPanelForce:*, :radiationPanelForce:*, :thermalRecoil:*, :accommodation:*
%                                         propagated: the force each derivative is formed from is
%                                         evaluated (and its inputs validated) by that unit
%
% REFERENCES
%   Sentman (1961); Doornbos (2011) Ch. 3; HANDOVER WP-16 and the Part I decision
%   of 2026-09-08 on the verifier.
%
% EXAMPLE
%   mm = NonGravForces.geom.graceFO("C");
%   c = NonGravForces.const();
%   sp = [2e13; 8e13; 4e11; 1e10; 2e9; 5e10; 1e12; 1e12];   % 1/m^3 per species (O-dominated)
%   rho = sum(sp .* c.speciesMass(:) / c.NA);              % kg/m^3
%   dFa = NonGravForces.kernel.partials("drag", "alpha", mm, 'Rho_kg_m3', rho, 'Species', sp, ...
%           'T_K', 1000, 'VrelBody_m_s', [7590; 120; -45], 'Model', "sentman", 'Alpha', 0.85, 'Tw_K', 300);
%   da = NonGravForces.kernel.assemble(dFa, mm) / mm.mass_kg   % d(acceleration)/d(alpha), m/s^2
%
% See also NonGravForces.kernel.gsiCoefficients, NonGravForces.kernel.dragPanelForce, NonGravForces.Model.
%
% KEYWORDS partials derivatives sensitivity accommodation density estimation
% Created 2026-09-08 by Claude Opus 5 (Anthropic).
arguments
    what (1,1) string {mustBeMember(what, ["drag","radiation","thermal"])}
    wrt (1,1) string
    macro
    options.Rho_kg_m3 double = []
    options.Species double = []
    options.T_K double = []
    options.VrelBody_m_s double = []
    options.Model string = string.empty
    options.Alpha = []
    options.Tw_K double = []
    options.Cd double = []
    options.SpecularFraction double = []
    options.Shadow = []
    options.Sources = []
    options.RadiationShadow double = []
    options.Tpanel_K double = []
    options.Rho double = []                 % deprecated alias of Rho_kg_m3
    options.Vrel_body double = []           % deprecated alias of VrelBody_m_s
    options.RadShadow double = []           % deprecated alias of RadiationShadow
    options.Temperature_K double = []       % deprecated alias of Tpanel_K
end
unit = "partials";
options = renamedOptions(unit, options, ["Rho", "Vrel_body", "RadShadow", "Temperature_K"; ...
                                         "Rho_kg_m3", "VrelBody_m_s", "RadiationShadow", "Tpanel_K"]);
if ~isa(macro, 'NonGravForces.geom.MacroModel')
    NonGravForces.fail(unit, "inputMacro", "macro must be a NonGravForces.geom.MacroModel -> the same model the force was computed with");
end
allowed = struct('drag', ["alpha","densityScale","speed"], 'radiation', "pressureScale", 'thermal', "temperature");
if ~any(wrt == allowed.(what))
    NonGravForces.fail(unit, "unsupportedWrt", "%s has no closed-form derivative with respect to '%s' -> use one of %s (d/dr and d/dv are numerical, in Model.partials)", ...
        what, wrt, strjoin(allowed.(what), ", "));
end
N = macro.n;
info.what = what; info.wrt = wrt; info.N = N;

switch what
    case "thermal"
        Tp = options.Tpanel_K;
        if isempty(Tp)
            NonGravForces.fail(unit, "inputMissing", "thermal needs 'Tpanel_K' (NxK) -> pass the panel temperatures the force was computed with");
        end
        F = NonGravForces.kernel.thermalRecoil(macro, Tp);
        K = size(Tp, 2);
        dF = 4 * F ./ reshape(max(Tp, realmin), 1, N, K);    % F ~ T^4, panel by panel
        info.unit = "N/K";
        info.K = K;

    case "radiation"
        src = options.Sources;
        if isempty(src)
            NonGravForces.fail(unit, "inputMissing", "radiation needs 'Sources' -> pass the source list the force was computed with (env.radiationSources)");
        end
        extra = {};
        if ~isempty(options.RadiationShadow), extra = {'Shadow', options.RadiationShadow}; end
        dF = NonGravForces.kernel.radiationPanelForce(macro, src, extra{:});   % linear in every source pressure
        info.unit = "N per unit scale";
        info.K = size(dF, 3);

    case "drag"
        for f = ["Rho_kg_m3", "VrelBody_m_s"]
            if isempty(options.(f))
                NonGravForces.fail(unit, "inputMissing", "drag needs '%s' -> pass the inputs the force was computed with", f);
            end
        end
        if isempty(options.Model) || ~isscalar(options.Model)
            NonGravForces.fail(unit, "inputMissing", "drag needs 'Model' -> sentman, maxwell or constantCd");
        end
        vrel = options.VrelBody_m_s; rho = options.Rho_kg_m3;
        K = size(vrel, 2);
        if ~isequal(size(vrel), [3 K]) || ~isequal(size(rho), [1 K])
            NonGravForces.fail(unit, "inputShape", "VrelBody_m_s must be 3xK and Rho_kg_m3 1xK -> got %s and %s", mat2str(size(vrel)), mat2str(size(rho)));
        end
        % the force itself, for the derivatives that are proportional to it; dragPanelForce validates the
        % shadow and accommodation forms, so they are checked once
        dragArgs = {'Model', options.Model, 'Alpha', options.Alpha, 'Tw_K', options.Tw_K, 'Cd', options.Cd, ...
                    'SpecularFraction', options.SpecularFraction, 'Shadow', options.Shadow};
        F = NonGravForces.kernel.dragPanelForce(macro, rho, options.Species, options.T_K, vrel, dragArgs{:});
        switch wrt
            case "densityScale"
                dF = F;                                  % linear in the density
                info.unit = "N per unit scale";
            otherwise
                [dF, info] = localCoefficientDerivative(unit, info, wrt, macro, F, options);
        end
        info.K = K;
end
info.provenance = NonGravForces.provenance("kernel.partials", 'Options', struct('what', what, 'wrt', wrt));
end

% ---------------------------------------------------------------------------------------
function [dF, info] = localCoefficientDerivative(unit, info, wrt, macro, F, options)
%LOCALCOEFFICIENTDERIVATIVE d/dalpha and d/dspeed, which run through the gas-surface coefficients.
%   F is the drag force itself (dragPanelForce has validated every input it read); options are the
%   caller's, with the new option names.
model = options.Model; vrel = options.VrelBody_m_s; shadow = options.Shadow;
K = size(vrel, 2); N = macro.n;
if model == "constantCd"
    % constantCd's force is linear in the dynamic pressure and in its beam fraction, which are inputs
    switch wrt
        case "alpha"
            dF = zeros(size(F));                          % constantCd has no accommodation coefficient
            info.unit = "N";
        case "speed"
            dF = 2 * F ./ reshape(vecnorm(vrel), 1, 1, K); % only the dynamic pressure depends on U
            info.unit = "N/(m/s)";
    end
    return
end
species = options.Species; T_K = options.T_K;
if isempty(species) || isempty(T_K)
    NonGravForces.fail(unit, "inputMissing", "%s needs 'Species' and 'T_K' for a kinetic model -> pass what env.density returned", model);
end
U = vecnorm(vrel);
v = vrel ./ U;
Nrm = macro.N; A = macro.A(:);
[~, ~, tdir, theta] = plateIncidence(Nrm, v);              % the geometry dragPanelForce forms
% the accommodation: a coefficient, or a two-state surface (dragPanelForce has validated both forms)
if isstruct(options.Alpha)
    alphaA = options.Alpha.alpha; coverage = options.Alpha.coverage; alphaS = options.Alpha.alphaSubstrate;
else
    acc = NonGravForces.kernel.accommodation("fixed", species, T_K, 'Alpha', options.Alpha);
    alphaA = acc.alpha; coverage = []; alphaS = [];
end
if wrt == "alpha" && ~isempty(coverage)
    NonGravForces.fail(unit, "unsupportedWrt", "alpha is not a parameter of a two-state surface (walker2014 and sesam compute their coverage and substrate coefficient) -> differentiate a one-coefficient accommodation (fixed, or pilinski2010 taken as a fixed alpha: the derivative is with respect to alpha itself, its n_O and T dependence is not part of it)");
end
% the self-shadowing: flow ratios scale the parts, a plain fraction scales the whole force (the factors are
% INPUTS here, held fixed, exactly as dragPanelForce takes them)
flow = isstruct(shadow);
beam = 1;
if ~flow && ~isempty(shadow), beam = shadow; end
Tw = options.Tw_K + zeros(1, K);
[sRatio, mass] = speciesSpeedRatio(U, T_K);                % 8xK
extra = {'Derivatives', true, 'Provenance', false};
if model == "maxwell", extra = [extra, {'SpecularFraction', options.SpecularFraction}]; end
dRhoCp = zeros(N, K); dRhoCtau = zeros(N, K);              % d/dparameter of the density-weighted coefficient sums
for j = 1:8
    rhoj = species(j, :) * mass(j);
    if ~any(rhoj > 0), continue; end
    if flow
        fN = shadow.number(:, :, j); fP = shadow.normal(:, :, j); fT = shadow.tangential(:, :, j);
    else
        fN = 1; fP = 1; fT = 1;
    end
    [~, ~, gi] = NonGravForces.kernel.gsiCoefficients(model, sRatio(j, :), theta, alphaA, Tw, T_K, extra{:});
    switch wrt
        case "alpha"
            % alpha reaches only the re-emitted normal momentum, which scales with the number flux
            dRhoCp = dRhoCp + rhoj .* (fN .* gi.dCp_dalpha);
            dRhoCtau = dRhoCtau + rhoj .* (fT .* gi.dCtau_dalpha);
        case "speed"
            dRe = gi.dCpReemitted_ds;
            if ~isempty(coverage)
                [~, ~, gs] = NonGravForces.kernel.gsiCoefficients(model, sRatio(j, :), theta, alphaS, Tw, T_K, extra{:});
                dRe = coverage .* gi.dCpReemitted_ds + (1 - coverage) .* gs.dCpReemitted_ds;
            end
            % s_j is proportional to U at fixed temperature, so ds_j/dU = s_j/U
            dRhoCp = dRhoCp + rhoj .* (fP .* gi.dCpIncident_ds + fN .* dRe) .* (sRatio(j, :) ./ U);
            dRhoCtau = dRhoCtau + rhoj .* (fT .* gi.dCtau_ds) .* (sRatio(j, :) ./ U);
    end
end
scale = 0.5 * U.^2 .* A .* beam;                           % NxK, the same factor dragPanelForce uses
dF = zeros(3, N, K);
for k = 1:N
    normalPart = Nrm(:, k) .* (-scale(k, :) .* dRhoCp(k, :));
    tangPart = tdir(:, k, :) .* reshape(scale(k, :) .* dRhoCtau(k, :), 1, 1, K);
    dF(:, k, :) = reshape(normalPart, 3, 1, K) + tangPart;
end
if wrt == "speed"
    dF = dF + 2 * F ./ reshape(U, 1, 1, K);                % the dynamic pressure's own U dependence
    info.unit = "N/(m/s)";
else
    info.unit = "N";
end
end
