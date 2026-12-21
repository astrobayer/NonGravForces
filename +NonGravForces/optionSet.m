function varargout = optionSet(target, varargin)
%OPTIONSET The options of a NonGravForces unit: complete, checked, stamped.
%
%   targets = NonGravForces.optionSet()
%   opt = NonGravForces.optionSet("model")                          % preset "standard"
%   opt = NonGravForces.optionSet("model", "Preset", "precise")
%   opt = NonGravForces.optionSet("model", "Preset", "fast", "Drag.Density", "msis00")
%   opt = NonGravForces.optionSet("model", opt, "Srp.Tsi", 1367)    % a COPY with one option replaced
%   opt = NonGravForces.optionSet(..., "-save", file)
%   opt = NonGravForces.optionSet("model", "-load", file)
%   T   = NonGravForces.optionSet("model", "-doc")
%
%   The single point of access to every option that is declared in a schema
%   (private/optionsSchemas.m). It returns the options as ONE PLAIN STRUCT that is
%   COMPLETE (every option is a field), CHECKED (names, class, size, range, admitted
%   values, the rules across options) and STAMPED (opt.meta: target, schema version,
%   engine, level, the options taken from defaults, and a SHA-256 of the content).
%   Precedence, highest first: name-value pairs, the struct, the preset, the default.
%   Every problem found is reported in ONE error. A struct edited by hand is simply
%   completed and checked again by the unit it is passed to.
%
%   It replaces the class NonGravForces.Options of 3.x (removed in 4.0.0):
%     NonGravForces.Options("precise")             -> optionSet("model", "Preset", "precise")
%     NonGravForces.Options("fast", "drag.wind", w) -> optionSet("model", "Preset", "fast", "Drag.Wind", w)
%     opt.set("drag.cd", 2.4)                      -> optionSet("model", opt, "Drag.Cd", 2.4)
%     opt.toStruct()                               -> opt (it is a struct)
%     opt.drag.density                             -> opt.Drag.Density
%   The 3.x names ("drag.density") are accepted with the warning
%   NonGravForces:options:deprecatedName for one major version.
%
%   TARGET "model": the modelling choices of NonGravForces.Model. Configure once,
%   evaluate many (principle P5). EVERY ADMISSIBLE VALUE EVALUATES: a value this
%   toolbox cannot compute is not offered (rule R4). A preset fixes the DEFAULT tier
%   of every model family; extended models (HWM14 winds, body torques) are opt-ins no
%   preset enables. "Preset" is chosen when an option set is STARTED: it cannot be
%   given together with a completed struct, whose values it would no longer describe.
%
%   FIDELITY LADDER
%     option                  fast          standard        precise
%     Drag.Density            exponential   msis00          msis21  (+dtm2020 opt-in)
%     Drag.DensityScale       none          combined        none    (+swarm, driver opt-in)
%     Drag.Wind               corotation    corotation      corotation (+hwm14 opt-in)
%     Drag.Gsi                constantCd    sentman         sentman
%     Drag.Accommodation      fixed 0.85    fixed 0.85      fixed 0.85 (March et al. 2021)
%     Srp.Eclipse             conical       conical         solaarsCF
%     Erp.Backend             none          knocke          ceres
%     Erp.Grid                [0 0]         [12 24]         [24 48]
%     Thermal.Model           none          transient       transient   (+steadyState opt-in)
%     Geom.SelfShadow         none          lut 16          lut 32
%     Geom.FlowShadow         exact         table           exact
%     Sun.Source              rs.analytic   rs.analytic     rs.de440
%   Common to all three: Drag.Tw_K 300, Drag.CdScale 1, Drag.Cd 2.2, Drag.SpecularFraction [],
%   Drag.SurfaceMass_amu [], Srp.Tsi const.S0 (1361), Srp.LunarEclipse false, Srp.CrScale 1,
%   Thermal.InternalPower_W 0, Torques.* false, Series.UseParallel false, Series.Chunk 8640,
%   Partials.Method "analytic". The standard preset takes the combined observed density
%   scale, so a standard Model evaluates only with 'DensityScale'; standard and precise
%   take the transient thermal model (HANDOVER Part I, O-19, O-42 record the rulings).
%
%   OPTIONS OF "model" (NonGravForces.optionSet("model", "-doc") prints the full table)
%     Preset                 "fast" | "standard" | "precise"
%     Drag.Density           "exponential" | "msis00" | "msis21" | "dtm2020" (CNES licence:
%                            academic, non-commercial use only; THIRD_PARTY_NOTICES.md)
%     Drag.Wind              "none" | "corotation" | "hwm14"
%     Drag.Gsi               "constantCd" | "sentman" | "maxwell"
%     Drag.Accommodation     "fixed" | "pilinski2010" | "pilinski2011" | "walker2014" | "sesam"
%     Drag.Alpha             [0, 1] or []; read by "fixed" only
%     Drag.SurfaceMass_amu   (0, 1e6] or []; read by "walker2014" only (sesam fixes 65 amu)
%     Drag.SpecularFraction  [0, 1] or []; read by "maxwell" only
%     Drag.Tw_K              [1, 2000] wall temperature [K]
%     Drag.CdScale           [0.1, 10] estimated scale on the whole drag force
%     Drag.Cd                [0.5, 10] the coefficient constantCd uses (2.2; Montenbruck & Gill 2005)
%     Drag.DensityScale      "none" | "swarm" | "driver" | "combined": the model density times
%                            Swarm's observed daily factor, the factor predicted from F30 and Ap,
%                            or Swarm's where it has a day and the predicted one elsewhere;
%                            passed to Model as 'DensityScale' (HANDOVER O-19)
%     Srp.Tsi                [1300, 1400] W/m^2
%     Srp.Eclipse            "cylindrical" | "conical" | "solaarsCF"
%     Srp.LunarEclipse       logical
%     Srp.CrScale            [0.1, 10] scale on the whole radiation force (optics are per panel)
%     Erp.Backend            "none" | "pointSource" | "knocke" | "ceres" | "ceresClimatology"
%     Erp.Grid               [nRings nSectors] non-negative integers
%     Thermal.Model          "none" | "steadyState" | "transient"
%     Thermal.InternalPower_W  [0, 1e4]
%     Torques.GravityGradient, Torques.Magnetic   logical
%     Geom.SelfShadow        "none" | "lut" | "raycast"
%     Geom.LutResolution     integer [1, 256], cube-map cells per face edge
%     Geom.FlowShadow        "exact" | "table" ("table" needs SelfShadow "lut")
%     Sun.Source             "rs.analytic" | "rs.de440"
%     Series.UseParallel     logical;  Series.Chunk [1, 1e7] epochs
%     Partials.Method        "analytic" | "finiteDiff"
%   A field a model does not read is NOT silently ignored when it contradicts the choice:
%   a non-empty Drag.Alpha beside a non-fixed accommodation (and fixed without one), a
%   maxwell gas without Drag.SpecularFraction, walker2014 without Drag.SurfaceMass_amu (and
%   a surface mass beside any other accommodation) and Geom.FlowShadow "table" beside
%   SelfShadow "raycast" are refused HERE (NonGravForces:options:rule); what needs the
%   macro model or the density scale is refused by Model.
%
% INPUT ARGUMENTS
%   Name      Size  Type             Units  Description
%   ----      ----  ----             -----  -----------
%   target    1x1   string | struct  -      "model"; omitted or "": the targets are returned; a
%                                           schema struct is taken as it is (tests)
%   varargin  1xN   cell             -      optional, in this order: first a 1x1 struct, the options
%                                           given so far (complete or not, stamped or not); then
%                                           Name, Value pairs, Name a 1x1 string: an option
%                                           ("Preset", "Drag.Density") or a flag: "-preset" name,
%                                           "-check" "static", "-save" / "-load" file (JSON),
%                                           "-doc" (no value)
%
% OUTPUT ARGUMENTS
%   varargout  1x1  cell  -  one output: opt (1x1 struct, the complete options: .Preset, one struct
%                            per family .Drag .Srp .Erp .Thermal .Torques .Geom .Sun .Series
%                            .Partials, and .meta); or targets (1xn string) when target is omitted;
%                            or T (nx6 table: Name, Class, Size, Default, Kind, Description) with
%                            "-doc", printed when no output is asked
%
% ACCURACY
%   No numerical content: the accuracy of a choice is stated by the unit that evaluates it.
%
% ERRORS
%   NonGravForces:options:unknownTarget  :badCall (also: "Preset" beside a completed struct)
%   :unknownName  :unknownPreset  :badType  :badSize  :badRange  :notAllowed  :rule
%   :wrongTarget  :cannotRead  :cannotWrite; warning NonGravForces:options:deprecatedName
%
% REFERENCES
%   HANDOVER Part D.3, O-19, O-42; March et al. (2021) (alpha 0.85); Montenbruck & Gill
%   (2005) (Cd 2.2).
%
% EXAMPLE
%   opt = NonGravForces.optionSet("model", "Drag.Wind", "hwm14");
%   opt.Drag.Wind
%
% See also NonGravForces.Model.
%
% KEYWORDS options presets fidelity validation early fail
% Created 2026-12-17 by Claude Fable 5.2 (Anthropic), 21:30 UTC.

if nargin < 1
    target = "";
end
args = localPreset(target, varargin);
out = optionsEngine(optionsSchemas(), "NonGravForces", target, args{:});
if nargout == 0 && istable(out)
    NonGravForces.internal.logbook(formattedDisplayText(out));   % R8
else
    varargout{1} = out;
end
end

function args = localPreset(target, args)
%LOCALPRESET Target "model": a "Preset" given by name, or as the field of a struct that is not
%   complete yet, selects the preset's values ("-preset"); beside a completed struct it is refused,
%   because the struct's values win over a preset and the label would no longer describe them.
if ~((ischar(target) || isstring(target)) && isequal(string(target), "model"))
    return
end
partial = [];
first = 1;
if ~isempty(args) && isstruct(args{1})
    partial = args{1};
    first = 2;
end
name = "";
k = first;
while k <= numel(args)
    key = args{k};
    isText = (ischar(key) || isstring(key)) && isscalar(string(key));
    if isText && any(string(key) == ["Preset" "preset"]) && k < numel(args)
        name = args{k + 1};
    end
    k = k + 1 + ~(isText && string(key) == "-doc");
end
stamped = isstruct(partial) && isscalar(partial) && isfield(partial, 'meta');
if isequal(name, "") && ~stamped && isstruct(partial) && isscalar(partial)
    for f = ["Preset" "preset"]
        if isfield(partial, f), name = partial.(f); end
    end
end
if isequal(name, "") || ~((ischar(name) || isstring(name)) && isscalar(string(name)))
    return                                     % nothing asked, or a value the engine refuses
end
if stamped
    throwAsCaller(MException("NonGravForces:options:badCall", ...
        "'Preset' cannot be given beside a completed option set, whose values it would not change -> start a new one: NonGravForces.optionSet(""model"", ""Preset"", ""%s"", ...)", string(name)));
end
args = [args, {"-preset", string(name)}];
end
