classdef Options
%OPTIONS Validated option set for NonGravForces.Model, with fidelity presets.
%
%   opt = NonGravForces.Options                       % preset "standard"
%   opt = NonGravForces.Options("precise")
%   opt = NonGravForces.Options("fast", "drag.density", "msis00")
%   opt = opt.set("srp.tsi", 1367)                    % legacy TSI, explicit
%   s   = opt.toStruct()                              % plain struct, for hashing/display
%
% METHODS
%   opt = set(obj, name, value)        A COPY with ONE dotted field replaced (chain calls for
%                                      several); this is a value class, so the original is
%                                      unchanged. Unknown names error; text becomes a string.
%   s   = toStruct(obj)                The same option set as a plain struct, with one field per
%                                      family (.preset .drag .srp .erp .thermal .torques .geom
%                                      .sun .series .partials). It exists so that provenance can
%                                      HASH an option set and so that display is readable; it is
%                                      not a second way to configure anything, and nothing reads
%                                      it back.
%
%   Configure once, evaluate many (principle P5). Every field is validated
%   at construction; an unknown field name errors, and EVERY ADMISSIBLE VALUE
%   EVALUATES: a value this toolbox cannot compute is not offered (rule R4,
%   HANDOVER LP-C finding F5). Presets fix the DEFAULT tier of every model
%   family; extended models (HWM14 winds, body torques) are opt-ins no preset
%   enables, so preset results never move when one lands.
%   The standard preset takes the combined observed density scale (drag.densityScale), and
%   the standard and precise presets the transient thermal model: a transient Model
%   integrates the walls over the epochs of ONE call, from the steady state at its first
%   epoch (Model.accel, torque and evaluate take 'T0_K' to carry them on; Model.series does
%   so between its chunks); app.DynamicsSource serves it only on its native path, from a
%   temperature table built with 'ThermalOrbit'. Measured against ACT1B over 2020-01, the
%   transient walls take the lag of the thermal recoil from 8-20 s to 2-7 s on y and z.
%   Changed 2026-10-29 (densityScale "combined" in standard) and 2026-10-31 (transient walls in
%   standard and precise): HANDOVER Part I and O-19 record the rulings and runs.
%
%   FIDELITY LADDER
%     field                   fast          standard        precise
%     drag.density            exponential   msis00          msis21  (+dtm2020 opt-in)
%     drag.densityScale       none          combined        none    (+swarm, driver opt-in)
%     drag.wind               corotation    corotation      corotation (+hwm14 opt-in)
%     drag.gsi                constantCd    sentman         sentman
%     drag.accommodation      fixed 0.85    fixed 0.85      fixed 0.85 (March et al. 2021)
%     srp.eclipse             conical       conical         solaarsCF
%     erp.backend             none          knocke          ceres
%     erp.grid                -             12x24           24x48
%     thermal.model           none          transient       transient   (+steadyState opt-in)
%     geom.selfShadow         none          lut 16          lut 32
%     geom.flowShadow         exact         table           exact
%     sun.source              rs.analytic   rs.analytic     rs.de440
%   Common to all three: drag.wind corotation, drag.Tw_K 300, drag.cdScale 1, drag.cd 2.2,
%   drag.specularFraction [], drag.surfaceMass_amu [], srp.tsi const.S0 (1361),
%   srp.lunarEclipse false, srp.crScale 1, thermal.internalPower_W 0, torques false,
%   series.useParallel false, series.chunk 8640, partials.method "analytic".
%
% INPUT ARGUMENTS
%   Name       Size  Type    Units  Description
%   ----       ----  ----    -----  -----------
%   preset     1x1   string  -      "fast", "standard" (default) or "precise"
%   overrides  1x2N  -       -      optional "group.field", value, "group.field", value, ... as
%                                   separate arguments after preset (not a cell), applied by set() in
%                                   order. A repeating argument rather than an arguments-block name-value
%                                   because the names are dotted ("drag.density"), which name-value
%                                   arguments cannot carry.
%
% NAME-VALUE ARGUMENTS
%   The overrides above: any dotted field of PROPERTIES, e.g. "drag.density", "msis00".
%   Numeric ranges: drag.alpha and drag.specularFraction [0, 1] or [], drag.surfaceMass_amu
%   (0, 1e6] or [], drag.Tw_K [1, 2000], drag.cdScale and srp.crScale [0.1, 10], drag.cd
%   [0.5, 10], srp.tsi [1300, 1400], thermal.internalPower_W [0, 1e4], series.chunk [1, 1e7],
%   geom.lutResolution integer [1, 256]; erp.grid [nRings nSectors] non-negative integers;
%   srp.lunarEclipse, torques.*, series.useParallel logical scalars.
%
% OUTPUT ARGUMENTS
%   opt   1x1   NonGravForces.Options   the validated option set (value class)
%
% PROPERTIES (read-only after construction; change through set())
%   preset      string    "fast" | "standard" | "precise"
%   drag        struct    .density  "exponential" | "msis00" | "msis21" | "dtm2020" (CNES licence:
%                                   academic, non-commercial use only; THIRD_PARTY_NOTICES.md)
%                         .wind     "none" | "corotation" | "hwm14"
%                         .gsi      "constantCd" | "sentman" | "maxwell"
%                         .accommodation "fixed" | "pilinski2010" | "pilinski2011" | "walker2014" | "sesam"
%                         .alpha    accommodation coefficient, read by "fixed" only ([] otherwise)
%                         .surfaceMass_amu  substrate particle mass, read by "walker2014" only
%                                           (sesam fixes its own at 65 amu)
%                         .specularFraction specular fraction, read by "maxwell" only
%                         .Tw_K     wall temperature [K]
%                         .cdScale  estimated scale on the whole drag force
%                         .cd       the coefficient constantCd uses (2.2 for a convex LEO body;
%                                   Montenbruck & Gill 2005)
%                         .densityScale "none" | "swarm" | "driver" | "combined": the model density times an
%                                   OBSERVED daily factor from Swarm's POD-only densities ("swarm",
%                                   env.densityScale) or a factor PREDICTED from F30 and Ap for any
%                                   date ("driver", env.densityDriverScale), or Swarm's where it has a
%                                   day and the predicted one elsewhere ("combined", env.densityScale
%                                   with 'Fallback'), passed to Model as 'DensityScale' (HANDOVER O-19).
%                                   "combined" in the standard preset since 2026-10-29 (owner): a
%                                   standard Model evaluates only with 'DensityScale', never
%                                   silently unscaled; set "none" for the unscaled model
%   srp         struct    .tsi [W/m^2] .eclipse "cylindrical"|"conical"|"solaarsCF"
%                         .lunarEclipse (logical) .crScale (estimated scale on the whole
%                         radiation force; the optics are per panel, there is no lumped Cr)
%   erp         struct    .backend "none"|"pointSource"|"knocke"|"ceres"|"ceresClimatology"
%                         .grid [nRings nSectors].
%                         Earth radiance is Lambertian in every backend (no angular
%                         distribution models: the field that pretended otherwise is gone)
%   thermal     struct    .model "none"|"steadyState"|"transient" .internalPower_W
%   torques     struct    .gravityGradient .magnetic (logical)
%   geom        struct    .selfShadow "none"|"lut"|"raycast" .lutResolution (cube-map cells per face edge)
%                         .flowShadow "exact"|"table": the gas stream's shadow ratios computed per epoch,
%                         or read from geom.flowShadow's table (Method "table"; drag changes by <= 7e-13
%                         m/s^2 on GRACE-FO, measured 2026-10-17). "table" needs selfShadow "lut"; with
%                         selfShadow "none" or drag.gsi constantCd there is no stream shadow to tabulate
%   sun         struct    .source "rs.analytic"|"rs.de440"
%   series      struct    .useParallel (logical) .chunk (double, epochs)
%   partials    struct    .method "analytic" | "finiteDiff"
%
%   A field a model does not read is NOT silently ignored when it contradicts the
%   choice: Model refuses a non-empty drag.alpha beside a non-fixed accommodation
%   (and fixed without one), a maxwell gas without drag.specularFraction,
%   walker2014 without drag.surfaceMass_amu (and a surface mass beside any other
%   accommodation), geom.flowShadow "table" beside selfShadow "raycast", and
%   internal power on a macro model with no shares.
%
% ACCURACY
%   No numerical content: the accuracy of a choice is stated by the unit that
%   evaluates it (Model and the units it composes).
%
% ERRORS
%   NonGravForces:Options:inputPreset   unknown preset
%   NonGravForces:Options:inputField    unknown dotted field name (or "preset"), or overrides not in pairs
%   NonGravForces:Options:inputValue    value outside its admissible set
%
% REFERENCES
%   HANDOVER Part D.3 and O-19 / O-42; March et al. (2021) (alpha 0.85); Montenbruck &
%   Gill (2005) (Cd 2.2).
%
% EXAMPLE
%   opt = NonGravForces.Options("standard", "drag.wind", "hwm14");
%   opt.drag.wind
%
% See also NonGravForces.Model.
%
% KEYWORDS options presets fidelity validation
% Created 2026-08-27 by Claude Fable 5 (Anthropic); admissible sets reduced to what evaluates 2026-09-15 by Claude Opus 5 (Anthropic).
    properties (SetAccess = private)
        preset   (1,1) string = "standard"
        drag     struct
        srp      struct
        erp      struct
        thermal  struct
        torques  struct
        geom     struct
        sun      struct
        series   struct
        partials struct
    end
    methods
        function obj = Options(preset, varargin)
            arguments
                preset (1,1) string = "standard"
            end
            arguments (Repeating)
                varargin
            end
            if ~any(preset == ["fast","standard","precise"])
                NonGravForces.fail("Options", "inputPreset", ...
                    "unknown preset '%s' -> use fast, standard or precise", preset);
            end
            obj.preset = preset;
            obj = obj.applyPreset(preset);
            if mod(numel(varargin), 2) ~= 0
                NonGravForces.fail("Options", "inputField", ...
                    "name-value overrides must come in pairs -> check the argument list");
            end
            for k = 1:2:numel(varargin)
                obj = obj.set(varargin{k}, varargin{k+1});
            end
        end

        function obj = set(obj, field, value)
            %SET Override one dotted field, e.g. set("drag.gsi","maxwell"). Validated.
            arguments
                obj
                field (1,1) string
                value
            end
            parts = split(field, ".");
            if numel(parts) ~= 2 || ~isprop(obj, parts(1)) || parts(1) == "preset"
                NonGravForces.fail("Options", "inputField", ...
                    "unknown option '%s' -> use <group>.<field>, groups: drag srp erp thermal torques geom sun series partials", field);
            end
            grp = obj.(parts(1));
            if ~isfield(grp, parts(2))
                NonGravForces.fail("Options", "inputField", ...
                    "unknown option '%s' -> fields of %s are: %s", field, parts(1), strjoin(fieldnames(grp), ", "));
            end
            NonGravForces.Options.validateValue(field, value);
            if isstring(value) || ischar(value), value = string(value); end
            grp.(parts(2)) = value;
            obj.(parts(1)) = grp;
        end

        function s = toStruct(obj)
            %TOSTRUCT Plain struct (for provenance hashing and display).
            s = struct('preset', obj.preset, 'drag', obj.drag, 'srp', obj.srp, ...
                'erp', obj.erp, 'thermal', obj.thermal, 'torques', obj.torques, ...
                'geom', obj.geom, 'sun', obj.sun, 'series', obj.series, 'partials', obj.partials);
        end
    end
    methods (Access = private)
        function obj = applyPreset(obj, preset)
            switch preset
                case "fast"
                    dscale = "none";
                    dens = "exponential"; gsi = "constantCd"; acc = "fixed"; alpha = 0.85; ms = [];
                    ecl = "conical"; erpB = "none"; grid = [0 0]; th = "none"; ss = "none"; lutN = 16; sunS = "rs.analytic"; fs = "exact";
                case "standard"
                    % drag.densityScale "combined" by owner ruling of 2026-10-29 (HANDOVER O-19): NRLMSISE-00 is
                    % ~2x high in solar minimum at GRACE-FO's height, and Swarm's observed factor with the F30
                    % driver fit as fallback takes ACT1B's joint k_drag from 0.44 to 0.88-0.94 (2020-01).
                    dscale = "combined";
                    dens = "msis00"; gsi = "sentman"; acc = "fixed"; alpha = 0.85; ms = [];
                    ecl = "conical"; erpB = "knocke"; grid = [12 24]; th = "transient"; ss = "lut"; lutN = 16; sunS = "rs.analytic"; fs = "table";
                case "precise"
                    % The FITTED constant of March et al. (2021), not a computed accommodation, by owner
                    % ruling of 2026-09-17 (HANDOVER O-42). That paper is the state of the art for this
                    % exact application and fits a constant per mission BECAUSE the in-situ composition a
                    % computed model needs is not measured on these satellites; 0.85 is its recommendation
                    % and supersedes Doornbos (2011)'s 0.93. The adsorption models remain available by
                    % name -- and disagree with this by 17.5 % of the drag at 520 km in solar minimum,
                    % which is measured, not feared (HANDOVER Part G, LP-E).
                    % thermal.model "transient" since 2026-10-31 (owner ruling): the steady state led ACT1B by
                    % 12-20 s on y/z over 2020-01 C and D, the transient walls by 2-7 s (run 41213060789).
                    dscale = "none";             % the driver record was fitted against msis00, not msis21
                    dens = "msis21"; gsi = "sentman"; acc = "fixed"; alpha = 0.85; ms = [];
                    ecl = "solaarsCF"; erpB = "ceres"; grid = [24 48]; th = "transient"; ss = "lut"; lutN = 32; sunS = "rs.de440"; fs = "exact";
            end
            obj.drag     = struct('density', dens, 'wind', "corotation", 'gsi', gsi, ...
                                  'accommodation', acc, 'alpha', alpha, 'surfaceMass_amu', ms, ...
                                  'specularFraction', [], 'Tw_K', 300, 'cdScale', 1.0, 'cd', 2.2, ...
                                  'densityScale', dscale);
            obj.srp      = struct('tsi', NonGravForces.const().S0, 'eclipse', ecl, 'lunarEclipse', false, 'crScale', 1.0);
            obj.erp      = struct('backend', erpB, 'grid', grid);
            obj.thermal  = struct('model', th, 'internalPower_W', 0);
            obj.torques  = struct('gravityGradient', false, 'magnetic', false);
            obj.geom     = struct('selfShadow', ss, 'lutResolution', lutN, 'flowShadow', fs);
            obj.sun      = struct('source', sunS);
            obj.series   = struct('useParallel', false, 'chunk', 8640);
            obj.partials = struct('method', "analytic");
        end
    end
    methods (Static, Access = private)
        function validateValue(field, value)
            %VALIDATEVALUE Refuse a value outside the admissible set of its field: an enumerated text, a
            %   numeric range, a logical scalar or the ERP grid (one check per kind, below the class).
            key = replace(field, ".", "_");
            if localCheckText(field, key, value) || localCheckNumeric(field, key, value)
                return
            end
            localCheckLogicalOrGrid(field, key, value);
        end
    end
end

function known = localCheckText(field, key, value)
%LOCALCHECKTEXT An enumerated field: the value must be one of its admissible strings. known: key is one.
%   `sets` is also the authority tools/buildDocs.py reads every option list from.
sets = struct( ...
    'drag_density',       ["exponential","msis00","msis21","dtm2020"], ...
    'drag_densityScale',  ["none","swarm","driver","combined"], ...
    'drag_wind',          ["none","corotation","hwm14"], ...
    'drag_gsi',           ["constantCd","sentman","maxwell"], ...
    'drag_accommodation', ["fixed","pilinski2010","pilinski2011","walker2014","sesam"], ...
    'srp_eclipse',        ["cylindrical","conical","solaarsCF"], ...
    'erp_backend',        ["none","pointSource","knocke","ceres","ceresClimatology"], ...
    'thermal_model',      ["none","steadyState","transient"], ...
    'geom_selfShadow',    ["none","lut","raycast"], ...
    'geom_flowShadow',    ["exact","table"], ...
    'sun_source',         ["rs.analytic","rs.de440"], ...
    'partials_method',    ["analytic","finiteDiff"]);
known = isfield(sets, key);
if known && (~(isstring(value) || ischar(value)) || ~isscalar(string(value)) || ~any(string(value) == sets.(key)))
    NonGravForces.fail("Options", "inputValue", ...
        "%s = '%s' not admissible -> one of %s", field, strjoin(string(value), " "), strjoin(sets.(key), ", "));
end
end

function known = localCheckNumeric(field, key, value)
%LOCALCHECKNUMERIC A numeric field: a finite scalar in its range, or [] where the range row admits it
%   (third column 1: the "not stated" of R5); geom.lutResolution an integer. known: key is one.
ranges = struct('drag_alpha', [0 1 1], 'drag_surfaceMass_amu', [eps 1e6 1], 'drag_specularFraction', [0 1 1], ...
    'drag_Tw_K', [1 2000 0], 'drag_cdScale', [0.1 10 0], 'drag_cd', [0.5 10 0], 'srp_crScale', [0.1 10 0], ...
    'srp_tsi', [1300 1400 0], 'thermal_internalPower_W', [0 1e4 0], 'series_chunk', [1 1e7 0], ...
    'geom_lutResolution', [1 256 0]);
known = isfield(ranges, key);
if ~known
    return
end
r = ranges.(key);
if r(3) && isempty(value) && isnumeric(value)
    return
end
if ~(isnumeric(value) && isscalar(value) && isfinite(value) && value >= r(1) && value <= r(2))
    NonGravForces.fail("Options", "inputValue", ...
        "%s must be a finite scalar in [%g, %g]%s -> got %s", field, r(1), r(2), string(repmat(' or []', 1, r(3))), mat2str(value));
end
if key == "geom_lutResolution" && value ~= round(value)
    NonGravForces.fail("Options", "inputValue", "%s must be an integer number of cells per cube-face edge -> got %g", field, value);
end
end

function localCheckLogicalOrGrid(field, key, value)
%LOCALCHECKLOGICALORGRID The logical switches, and erp.grid as [nRings nSectors] non-negative integers.
switch key
    case {'srp_lunarEclipse','torques_gravityGradient','torques_magnetic','series_useParallel'}
        if ~(islogical(value) && isscalar(value))
            NonGravForces.fail("Options", "inputValue", "%s must be a logical scalar -> use true/false", field);
        end
    case 'erp_grid'
        if ~(isnumeric(value) && isequal(size(value), [1 2]) && all(value >= 0) && all(value == round(value)))
            NonGravForces.fail("Options", "inputValue", "%s must be [nRings nSectors] non-negative integers over the visible cap -> e.g. [12 24]", field);
        end
end
end
