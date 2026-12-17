function registry = optionsSchemas()
%OPTIONSSCHEMAS The options targets of NonGravForces and the schema of each.
%
%   SYNTAX
%     registry = optionsSchemas()
%
%   DESCRIPTION
%     The ONE authority for every option that NonGravForces.optionSet completes:
%     its name, default, class, size, admitted values, range, the rules across
%     options and the presets. Read by NonGravForces.optionSet (the front of
%     the common options engine, private/optionsEngine.m), by tools/buildDocs.py
%     and by tools/audit_options.py (both read the "Allowed" rows below).
%
%     Target "model" is the option set of NonGravForces.Model: one row "Preset"
%     and one row of sub-options per model family (Drag, Srp, Erp, Thermal,
%     Torques, Geom, Sun, Series, Partials), addressed as "Drag.Density". Its
%     static defaults ARE the preset "standard"; the presets "fast" and
%     "precise" state only what differs from it. The values of the three presets
%     are those of NonGravForces.Options 3.1.0, field by field (tOptions pins
%     them), and the rulings behind them are recorded in HANDOVER Part I, O-19
%     and O-42. The names of 3.x ("drag.density") are aliases for one major
%     version and warn with NonGravForces:options:deprecatedName.
%
%   INPUTS
%     none
%
%   OUTPUTS
%     registry  (1,1) struct   one field per target, each a (1,1)
%                              function_handle that returns the target's schema
%                              (.name, .version, .fields (n,6) cell, .rules (m,3)
%                              cell, .presets, .example)
%
%   See also NonGravForces.optionSet, NonGravForces.Model.
%
%   Generated 2026-12-17 21:30 UTC by Claude Fable 5.2 (Anthropic).

registry = struct('model', @schemaModel);
end

function S = schemaModel()
% Target "model": the modelling choices of NonGravForces.Model.
S.name = "model";
S.version = 1;
S.fields = {
    "Preset",   "standard", "string", [1 1], "Fidelity tier the option set started from (a label; the values are the fields below)", ...
        {"Allowed", ["fast" "standard" "precise"], "Aliases", "preset", "DeprecatedSince", "4.0.0"}
    "Drag",     [], "struct", [1 1], "Atmospheric drag",                 {"Sub", schemaDrag(),     "Aliases", "drag",     "DeprecatedSince", "4.0.0"}
    "Srp",      [], "struct", [1 1], "Solar radiation pressure",         {"Sub", schemaSrp(),      "Aliases", "srp",      "DeprecatedSince", "4.0.0"}
    "Erp",      [], "struct", [1 1], "Earth radiation pressure",         {"Sub", schemaErp(),      "Aliases", "erp",      "DeprecatedSince", "4.0.0"}
    "Thermal",  [], "struct", [1 1], "Thermal recoil of the walls",      {"Sub", schemaThermal(),  "Aliases", "thermal",  "DeprecatedSince", "4.0.0"}
    "Torques",  [], "struct", [1 1], "Body torques (opt-ins)",           {"Sub", schemaTorques(),  "Aliases", "torques",  "DeprecatedSince", "4.0.0"}
    "Geom",     [], "struct", [1 1], "Self-shadowing of the macro model", {"Sub", schemaGeom(),    "Aliases", "geom",     "DeprecatedSince", "4.0.0"}
    "Sun",      [], "struct", [1 1], "Sun and Moon ephemeris",           {"Sub", schemaSun(),      "Aliases", "sun",      "DeprecatedSince", "4.0.0"}
    "Series",   [], "struct", [1 1], "How Model.series runs",            {"Sub", schemaSeries(),   "Aliases", "series",   "DeprecatedSince", "4.0.0"}
    "Partials", [], "struct", [1 1], "How Model.partials differentiates", {"Sub", schemaPartials(), "Aliases", "partials", "DeprecatedSince", "4.0.0"}
    };
S.rules = {
    "flowShadowTableBesideRaycast", ...
        "Geom.FlowShadow ""table"" tabulates the lut occlusion and Geom.SelfShadow asks for the ray cast -> set Geom.FlowShadow ""exact"" to ray-cast the stream too, or use Geom.SelfShadow ""lut""", ...
        @(o) ~(o.Geom.FlowShadow == "table" && o.Geom.SelfShadow == "raycast")
    };
% The presets state what differs from the static defaults (= "standard").
S.presets.standard = struct('Preset', "standard");
S.presets.fast = struct('Preset', "fast", ...
    'Drag',    struct('Density', "exponential", 'Gsi', "constantCd", 'DensityScale', "none"), ...
    'Erp',     struct('Backend', "none", 'Grid', [0 0]), ...
    'Thermal', struct('Model', "none"), ...
    'Geom',    struct('SelfShadow', "none", 'LutResolution', 16, 'FlowShadow', "exact"));
% precise: the driver record of Drag.DensityScale was fitted against msis00, not msis21, so
% the scale is "none"; Drag.Alpha stays the fitted constant of March et al. (2021) (O-42).
S.presets.precise = struct('Preset', "precise", ...
    'Drag',    struct('Density', "msis21", 'DensityScale', "none"), ...
    'Srp',     struct('Eclipse', "solaarsCF"), ...
    'Erp',     struct('Backend', "ceres", 'Grid', [24 48]), ...
    'Geom',    struct('LutResolution', 32, 'FlowShadow', "exact"), ...
    'Sun',     struct('Source', "rs.de440"));
S.example = struct();
end

function S = schemaDrag()
% "combined" is the standard Drag.DensityScale by owner ruling of 2026-10-29 (HANDOVER O-19):
% NRLMSISE-00 is ~2x high in solar minimum at GRACE-FO's height.
S.name = "model.Drag";
S.version = 1;
S.fields = {
    "Density",          "msis00",     "string", [1 1], "Density model (dtm2020: CNES licence, academic use only)", ...
        iOld("density", "Allowed", ["exponential" "msis00" "msis21" "dtm2020"])
    "Wind",             "corotation", "string", [1 1], "Wind model", ...
        iOld("wind", "Allowed", ["none" "corotation" "hwm14"])
    "Gsi",              "sentman",    "string", [1 1], "Gas-surface interaction", ...
        iOld("gsi", "Allowed", ["constantCd" "sentman" "maxwell"])
    "Accommodation",    "fixed",      "string", [1 1], "Energy accommodation model", ...
        iOld("accommodation", "Allowed", ["fixed" "pilinski2010" "pilinski2011" "walker2014" "sesam"])
    "Alpha",            0.85,         "double", [1 1], "Accommodation coefficient, read by ""fixed"" only ([] otherwise)", ...
        iOld("alpha", "Min", 0, "Max", 1, "AllowEmpty", true)
    "SurfaceMass_amu",  [],           "double", [1 1], "Substrate particle mass [amu], read by ""walker2014"" only", ...
        iOld("surfaceMass_amu", "Min", eps, "Max", 1e6, "AllowEmpty", true)
    "SpecularFraction", [],           "double", [1 1], "Specular fraction, read by ""maxwell"" only", ...
        iOld("specularFraction", "Min", 0, "Max", 1, "AllowEmpty", true)
    "Tw_K",             300,          "double", [1 1], "Wall temperature [K]", {"Min", 1, "Max", 2000}
    "CdScale",          1,            "double", [1 1], "Estimated scale on the whole drag force", ...
        iOld("cdScale", "Min", 0.1, "Max", 10)
    "Cd",               2.2,          "double", [1 1], "The coefficient ""constantCd"" uses", ...
        iOld("cd", "Min", 0.5, "Max", 10)
    "DensityScale",     "combined",   "string", [1 1], "Observed or predicted daily factor on the model density", ...
        iOld("densityScale", "Allowed", ["none" "swarm" "driver" "combined"])
    };
kinetic = @(o) o.Gsi ~= "constantCd";
S.rules = {
    "alphaMissing", ...
        "Drag.Accommodation ""fixed"" needs Drag.Alpha -> set Drag.Alpha (0.85, say) or choose pilinski2010 / pilinski2011 / walker2014 / sesam", ...
        @(o) ~(kinetic(o) && o.Accommodation == "fixed" && isempty(o.Alpha))
    "alphaNotRead", ...
        "Drag.Alpha is read only by Drag.Accommodation ""fixed"" -> set Drag.Alpha [] so the value is not silently ignored", ...
        @(o) ~(kinetic(o) && o.Accommodation ~= "fixed" && ~isempty(o.Alpha))
    "surfaceMassMissing", ...
        "Drag.Accommodation ""walker2014"" needs Drag.SurfaceMass_amu -> the sources disagree (263.3223 amu Mehta et al. 2022, 65 amu Pilinski 2013); state which one you use", ...
        @(o) ~(kinetic(o) && o.Accommodation == "walker2014" && isempty(o.SurfaceMass_amu))
    "surfaceMassNotRead", ...
        "Drag.SurfaceMass_amu is read only by Drag.Accommodation ""walker2014"" (sesam fixes 65 amu) -> set Drag.SurfaceMass_amu [] so the value is not silently ignored", ...
        @(o) ~(kinetic(o) && o.Accommodation ~= "walker2014" && ~isempty(o.SurfaceMass_amu))
    "specularFractionMissing", ...
        "Drag.Gsi ""maxwell"" needs Drag.SpecularFraction -> set Drag.SpecularFraction (0.1, say)", ...
        @(o) ~(o.Gsi == "maxwell" && isempty(o.SpecularFraction))
    };
S.presets = struct();
end

function S = schemaSrp()
S.name = "model.Srp";
S.version = 1;
S.fields = {
    "Tsi",          NonGravForces.const().S0, "double", [1 1], "Total solar irradiance at 1 au [W/m^2]", ...
        iOld("tsi", "Min", 1300, "Max", 1400)
    "Eclipse",      "conical", "string",  [1 1], "Eclipse model", ...
        iOld("eclipse", "Allowed", ["cylindrical" "conical" "solaarsCF"])
    "LunarEclipse", false,     "logical", [1 1], "Count the Moon's eclipses", iOld("lunarEclipse")
    "CrScale",      1,         "double",  [1 1], "Estimated scale on the whole radiation force", ...
        iOld("crScale", "Min", 0.1, "Max", 10)
    };
S.rules = cell(0, 3);
S.presets = struct();
end

function S = schemaErp()
S.name = "model.Erp";
S.version = 1;
S.fields = {
    "Backend", "knocke", "string", [1 1], "Earth radiance source (Lambertian in every backend)", ...
        iOld("backend", "Allowed", ["none" "pointSource" "knocke" "ceres" "ceresClimatology"])
    "Grid",    [12 24],  "double", [1 2], "[nRings nSectors] over the visible cap", ...
        iOld("grid", "Min", 0, "Integer", true)
    };
S.rules = cell(0, 3);
S.presets = struct();
end

function S = schemaThermal()
% "transient" in standard and precise by owner ruling of 2026-10-31 (run 41213060789).
S.name = "model.Thermal";
S.version = 1;
S.fields = {
    "Model",           "transient", "string", [1 1], "Wall temperature model", ...
        iOld("model", "Allowed", ["none" "steadyState" "transient"])
    "InternalPower_W", 0,           "double", [1 1], "Internal power radiated through the walls [W]", ...
        iOld("internalPower_W", "Min", 0, "Max", 1e4)
    };
S.rules = cell(0, 3);
S.presets = struct();
end

function S = schemaTorques()
S.name = "model.Torques";
S.version = 1;
S.fields = {
    "GravityGradient", false, "logical", [1 1], "Add the gravity-gradient torque", iOld("gravityGradient")
    "Magnetic",        false, "logical", [1 1], "Add the magnetic torque",         iOld("magnetic")
    };
S.rules = cell(0, 3);
S.presets = struct();
end

function S = schemaGeom()
S.name = "model.Geom";
S.version = 1;
S.fields = {
    "SelfShadow",    "lut",   "string", [1 1], "Self-shadowing of the panels", ...
        iOld("selfShadow", "Allowed", ["none" "lut" "raycast"])
    "LutResolution", 16,      "double", [1 1], "Cube-map cells per face edge of the lut", ...
        iOld("lutResolution", "Min", 1, "Max", 256, "Integer", true)
    "FlowShadow",    "table", "string", [1 1], "Shadow ratios of the gas stream: per epoch or from the table", ...
        iOld("flowShadow", "Allowed", ["exact" "table"])
    };
S.rules = cell(0, 3);
S.presets = struct();
end

function S = schemaSun()
S.name = "model.Sun";
S.version = 1;
S.fields = {
    "Source", "rs.analytic", "string", [1 1], "Ephemeris of Sun and Moon", ...
        iOld("source", "Allowed", ["rs.analytic" "rs.de440"])
    };
S.rules = cell(0, 3);
S.presets = struct();
end

function S = schemaSeries()
S.name = "model.Series";
S.version = 1;
S.fields = {
    "UseParallel", false, "logical", [1 1], "Evaluate the chunks on a parallel pool", iOld("useParallel")
    "Chunk",       8640,  "double",  [1 1], "Epochs per chunk", iOld("chunk", "Min", 1, "Max", 1e7)
    };
S.rules = cell(0, 3);
S.presets = struct();
end

function S = schemaPartials()
S.name = "model.Partials";
S.version = 1;
S.fields = {
    "Method", "analytic", "string", [1 1], "How Model.partials differentiates", ...
        iOld("method", "Allowed", ["analytic" "finiteDiff"])
    };
S.rules = cell(0, 3);
S.presets = struct();
end

function extras = iOld(former, varargin)
% The extras of a row whose name in 3.x was FORMER: accepted, with a warning, through 4.x.
extras = [varargin, {"Aliases", former, "DeprecatedSince", "4.0.0"}];
end
