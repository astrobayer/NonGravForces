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
%     Targets "fitCalibration", "calibrate" and "perRevolution" are the CHOICES
%     of the three calibration units of the app layer (basis, knot spacing,
%     noise treatment, bootstrap size, gates). What those units take as DATA
%     (arcs, regressors, an lsqvce.Noise law, a Config) is no option and stays
%     a name-value argument of the unit; app/private/callArguments separates
%     the two. "calibrate" and "perRevolution" carry the fit's options as the
%     sub-options "Fit" ("Fit.NBoot").
%
%     Target "readL1B" is the option set the Level-1B readers of the io layer
%     share (readACC1B, readSCA1B, readTHR1B, readMAS1B, readMAG1B, readIMU1B):
%     TimeRange, QualityBitMask, CacheDir, forwarded to gracefoReading, which
%     owns their meaning and checks their values. "readGNV1B" adds Frame.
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
%   Created 2026-12-17 by Claude Fable 5.2 (Anthropic), 21:30 UTC.

registry = struct('model', @schemaModel, 'fitCalibration', @schemaFitCalibration, ...
    'calibrate', @schemaCalibrate, 'perRevolution', @schemaPerRevolution, ...
    'readL1B', @schemaReadL1B, 'readGNV1B', @schemaReadGNV1B);
    registry.Calibration_apply = @iTarget_Calibration_apply;
    registry.DynamicsSource = @iTarget_DynamicsSource;
    registry.attributeRevolutions = @iTarget_attributeRevolutions;
    registry.compareCalibrations = @iTarget_compareCalibrations;
    registry.densityInversion = @iTarget_densityInversion;
    registry.forceBudget = @iTarget_forceBudget;
    registry.plotAttribution = @iTarget_plotAttribution;
    registry.plotCalibration = @iTarget_plotCalibration;
    registry.syntheticPair = @iTarget_syntheticPair;
    registry.density = @iTarget_density;
    registry.densityDriverScale = @iTarget_densityDriverScale;
    registry.densityScale = @iTarget_densityScale;
    registry.earthRadiance = @iTarget_earthRadiance;
    registry.eclipseFactor = @iTarget_eclipseFactor;
    registry.magneticField = @iTarget_magneticField;
    registry.radiationSources = @iTarget_radiationSources;
    registry.wind = @iTarget_wind;
    registry.AttitudeProvider_fromItsg = @iTarget_AttitudeProvider_fromItsg;
    registry.AttitudeProvider = @iTarget_AttitudeProvider;
    registry.MacroModel = @iTarget_MacroModel;
    registry.attitudeQuality = @iTarget_attitudeQuality;
    registry.boxWing = @iTarget_boxWing;
    registry.checkAttitudeSense = @iTarget_checkAttitudeSense;
    registry.flowShadow = @iTarget_flowShadow;
    registry.grace = @iTarget_grace;
    registry.graceFO = @iTarget_graceFO;
    registry.selfShadow = @iTarget_selfShadow;
    registry.thermalState = @iTarget_thermalState;
    registry.igrfCoefficients = @iTarget_igrfCoefficients;
    registry.importCERES = @iTarget_importCERES;
    registry.importGroopsGrid = @iTarget_importGroopsGrid;
    registry.massModel = @iTarget_massModel;
    registry.readHapiDensity = @iTarget_readHapiDensity;
    registry.spaceWeather = @iTarget_spaceWeather;
    registry.AtomInterferometer = @iTarget_AtomInterferometer;
    registry.DragFree = @iTarget_DragFree;
    registry.Electrostatic = @iTarget_Electrostatic;
    registry.Model_partials = @iTarget_Model_partials;
    registry.Model_series = @iTarget_Model_series;
    registry.Model_budget = @iTarget_Model_budget;
    registry.Model_evaluate = @iTarget_Model_evaluate;
    registry.Model_torque = @iTarget_Model_torque;
    registry.Model_accel = @iTarget_Model_accel;
    registry.Model = @iTarget_Model;
    registry.buildMex = @iTarget_buildMex;
    registry.dataCatalog = @iTarget_dataCatalog;
    registry.dataPool = @iTarget_dataPool;
    registry.dependencyReport = @iTarget_dependencyReport;
    registry.downloadData = @iTarget_downloadData;
    registry.provenance = @iTarget_provenance;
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

function S = schemaFitCalibration()
% Target "fitCalibration": the choices of NonGravForces.app.fitCalibration (defaults as 3.1.0).
S.name = "fitCalibration";
S.version = 1;
bases = ["constant" "linear" "hat" "pspline"];
S.fields = {
    "Kernel",             "crn",    ["string" "struct" "double"], [NaN NaN], "Filter of both sides: ""crn"", a timeSeriesPreparation.crnKernel struct, or [] for none", ...
        {"AllowEmpty", true, "Validate", @iKernel, "ValidateId", "fitCalibration:inputKernel"}
    "BiasBasis",          "linear", "string", [1 1], "Basis of the bias", {"Allowed", bases}
    "BiasKnotSpacing_s",  10800,    "double", [1 1], "Knot spacing of a hat or pspline bias [s]", ...
        {"Min", 0, "MinExclusive", true, "Max", realmax}
    "Scale",              "diag",   ["string" "logical" "double"], [NaN NaN], "Estimated entries of the scale matrix: ""diag"", ""full"" or a 3x3 mask", ...
        {"Validate", @iScale, "ValidateId", "fitCalibration:inputScale"}
    "ScaleBasis",         "constant", "string", [1 1], "Basis of the scale in time", {"Allowed", bases}
    "ScaleKnotSpacing_s", 43200,    "double", [1 1], "Knot spacing of a hat or pspline scale [s]", ...
        {"Min", 0, "MinExclusive", true, "Max", realmax}
    "Span",               int64([]), "int64", [NaN NaN], "[first last] ns past 2000-01-01 12:00:00 GPS the bases span (int64: a double cannot hold them); [] the arc", ...
        {"AllowEmpty", true, "Validate", @iSpan, "ValidateId", "fitCalibration:inputSpan"}
    "ScaleMode",          "common", "string", [1 1], "Several arcs: one common scale, or one fit per arc", {"Allowed", ["common" "perArc"]}
    "ScaleTemperature",   "",       "string", [1 1], "Column of 'Regressors' the scale depends on; """" none", {}
    "FixCrossTrack",      true,     "logical", [1 1], "Hold the cross-track scale at its a-priori value", {}
    "ScaleApriori",       eye(3),   "double", [3 3], "A-priori scale matrix (finite: checked by the unit)", {"AllowNaN", true}
    "Quadratic",          false,    "logical", [1 1], "Estimate the quadratic factors K2", {}
    "Noise",              "white",  "string", [1 1], "Noise treatment: ""white"", ""estimate"", or ""law"" with the data argument 'NoiseLaw'", ...
        {"Allowed", ["white" "estimate" "law"]}
    "NBoot",              200,      "double", [1 1], "Bootstrap replicates; 0 none", {"Min", 0, "Integer", true}
    "Seed",               0,        "double", [1 1], "Seed of the bootstrap", {"Min", 0, "Integer", true}
    "VifMax",             10,       "double", [1 1], "Largest variance inflation factor the gate passes", {"Min", 0, "MinExclusive", true}
    "MinWeightFraction",  0.5,      "double", [1 1], "Smallest usable fraction of the arc", {"Min", 0, "MinExclusive", true, "Max", 1}
    "Jumps",              zeros(1, 0, 'int64'), "int64", [NaN NaN], "Bias steps, int64 ns past 2000-01-01 12:00:00 GPS (a double cannot hold them)", {"AllowEmpty", true}
    "Robust",             "none",   "string", [1 1], "Robust weights", {"Allowed", ["none" "huber" "igg3" "bisquare"]}
    };
S.rules = cell(0, 3);
S.presets = struct();
S.example = struct();
end

function S = schemaCalibrate()
% Target "calibrate": the choices of NonGravForces.app.calibrate; "Fit" are fitCalibration's.
S.name = "calibrate";
S.version = 1;
S.fields = {
    "FitDetectedJumps",  false, "logical", [1 1], "Fit a bias step at every jump the preparation detected", {}
    "AttributionVifMax", 10,    "double",  [1 1], "Largest variance inflation factor of the attribution", {"Min", 0, "MinExclusive", true}
    "Fit",               [],    "struct",  [1 1], "Options of app.fitCalibration", {"Sub", schemaFitCalibration()}
    };
S.rules = {
    "calibrate:inputJumps", ...
        "FitDetectedJumps true and Fit.Jumps each give the bias steps, and one list would replace the other -> pass one of them; to fit both, run once and pass the detected jumps beside your own in Fit.Jumps", ...
        @(o) ~(o.FitDetectedJumps && ~isempty(o.Fit.Jumps))
    };
S.presets = struct();
S.example = struct();
end

function S = schemaPerRevolution()
% Target "perRevolution": the choices of NonGravForces.app.perRevolution; "Fit" are fitCalibration's.
S.name = "perRevolution";
S.version = 1;
S.fields = {
    "OrbitPeriod_s",     5640, "double", [1 1], "Length of one window [s]", {"Min", 0, "MinExclusive", true, "Max", realmax}
    "MinWindowFraction", 0.8,  "double", [1 1], "Smallest usable fraction of a window", {"Min", 0, "MinExclusive", true, "Max", 1}
    "NBoot",             50,   "double", [1 1], "Bootstrap replicates per window; 0 none", {"Min", 0, "Integer", true}
    "Seed",              0,    "double", [1 1], "Seed of the first window's bootstrap", {"Min", 0, "Integer", true}
    "Fit",               [],   "struct", [1 1], "Options of app.fitCalibration (not BiasBasis, ScaleBasis, Span, NBoot, Seed)", {"Sub", schemaFitCalibration()}
    };
S.rules = cell(0, 3);
S.presets = struct();
S.example = struct();
end

function msg = iKernel(v)
% "crn" or a timeSeriesPreparation.crnKernel struct ([] passes through AllowEmpty).
msg = "";
ok = (isstring(v) && isscalar(v) && v == "crn") || ...
     (isstruct(v) && isscalar(v) && all(isfield(v, {'F', 'fs', 'Nf', 'Nh', 'Tf', 'preset'})));
if ~ok
    msg = "must be ""crn"", a timeSeriesPreparation.crnKernel struct or [], got a " + class(v);
end
end

function msg = iScale(v)
% "diag", "full" or a 3x3 mask.
msg = "";
ok = (isstring(v) && isscalar(v) && any(v == ["diag" "full"])) || (~isstring(v) && isequal(size(v), [3 3]));
if ~ok
    msg = "must be ""diag"", ""full"" or a 3x3 logical mask";
end
end

function msg = iSpan(v)
% An increasing pair.
msg = "";
if ~isa(v, 'int64') || numel(v) ~= 2 || v(2) <= v(1)
    msg = "must be an increasing int64 pair [first last] of ns past 2000-01-01 12:00:00 GPS";
end
end

function S = schemaReadL1B()
% Target "readL1B": what the Level-1B readers forward to gracefoReading.readL1bMulti.
S.name = "readL1B";
S.version = 1;
S.fields = iReaderRows();
S.rules = cell(0, 3);
S.presets = struct();
S.example = struct();
end

function S = schemaReadGNV1B()
% Target "readGNV1B": the readers' options and the frame of the orbit ('Eop' is data).
S.name = "readGNV1B";
S.version = 1;
S.fields = [{
    "Frame", "GCRS", "string", [1 1], "Frame of position and velocity", {"Allowed", ["GCRS" "ITRS"]}
    }; iReaderRows()];
S.rules = cell(0, 3);
S.presets = struct();
S.example = struct();
end

function rows = iReaderRows()
% The three options every Level-1B reader forwards; gracefoReading checks the values.
rows = {
    "TimeRange",      [], ["double" "datetime"], [NaN NaN], "Inclusive window: decimal MJD on the GPS scale or unzoned datetime; [] whole files", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "QualityBitMask", [], "double", [1 NaN], "Quality bits that drop a record; [] none", {"AllowEmpty", true}
    "CacheDir",       "", "string", [1 1],   "Folder of gracefoReading's binary cache (absolute); """" none", ...
        {"AllowEmpty", true}                 % absolute: checked by the reader (rule 4, <unit>:inputPathNotAbsolute)
    };
end

function extras = iOld(former, varargin)
% The extras of a row whose name in 3.x was FORMER: accepted, with a warning, through 4.x.
extras = [varargin, {"Aliases", former, "DeprecatedSince", "4.0.0"}];
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_Calibration_apply()
% The options of NonGravForces.app.Calibration.apply,
% generated from its arguments block by convertToEngine.py.
S.name = "Calibration_apply";
S.version = 1;
S.fields = cell(0, 6);
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_DynamicsSource()
% The options of NonGravForces.app.DynamicsSource,
% generated from its arguments block by convertToEngine.py.
S.name = "DynamicsSource";
S.version = 1;
S.fields = {
    "Epoch", [], "datetime", [1 1], ...
        "see the help of NonGravForces.app.DynamicsSource", ...
        {"Derive", @(o) NaT}
    "AttitudeSource", "", "string", [1 1], ...
        "see the help of NonGravForces.app.DynamicsSource", ...
        {"Allowed", ["", "provider", "nominal"]}
    "AlongVelocity", true, "logical", [1 1], ...
        "see the help of NonGravForces.app.DynamicsSource", ...
        {}
    "Parameters", strings(1, 0), "string", [NaN NaN], ...
        "see the help of NonGravForces.app.DynamicsSource", ...
        {}
    "Native", true, "logical", [1 1], ...
        "see the help of NonGravForces.app.DynamicsSource", ...
        {}
    "Margin_s", 3600, "double", [1 1], ...
        "see the help of NonGravForces.app.DynamicsSource", ...
        {"AllowNaN", true}
    "TableStep_s", 60, "double", [1 1], ...
        "see the help of NonGravForces.app.DynamicsSource", ...
        {"AllowNaN", true}
    "ThermalStep_s", 5, "double", [1 1], ...
        "see the help of NonGravForces.app.DynamicsSource", ...
        {"AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_attributeRevolutions()
% The options of NonGravForces.app.attributeRevolutions,
% generated from its arguments block by convertToEngine.py.
S.name = "attributeRevolutions";
S.version = 1;
S.fields = {
    "Significance", 3, "double", [1 1], ...
        "see the help of NonGravForces.app.attributeRevolutions", ...
        {"Min", 0, "MinExclusive", true}
    "VifMax", 10, "double", [1 1], ...
        "see the help of NonGravForces.app.attributeRevolutions", ...
        {"Min", 1}
    "NBoot", 1000, "double", [1 1], ...
        "see the help of NonGravForces.app.attributeRevolutions", ...
        {"Integer", true, "Min", 0, "MinExclusive", true}
    "Seed", 0, "double", [1 1], ...
        "see the help of NonGravForces.app.attributeRevolutions", ...
        {"Integer", true, "Min", 0}
    "BlockLength", [], "double", [1 1], ...
        "see the help of NonGravForces.app.attributeRevolutions", ...
        {"AllowEmpty", true, "Integer", true, "Min", 0, "MinExclusive", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_compareCalibrations()
% The options of NonGravForces.app.compareCalibrations,
% generated from its arguments block by convertToEngine.py.
S.name = "compareCalibrations";
S.version = 1;
S.fields = {
    "Names", string.empty, "string", [NaN NaN], ...
        "see the help of NonGravForces.app.compareCalibrations", ...
        {}
    "Folds", 5, "double", [1 1], ...
        "see the help of NonGravForces.app.compareCalibrations", ...
        {"Integer", true, "Min", 2}
    "Gap", [], "double", [1 1], ...
        "see the help of NonGravForces.app.compareCalibrations", ...
        {"AllowEmpty", true, "Integer", true, "Min", 0}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_densityInversion()
% The options of NonGravForces.app.densityInversion,
% generated from its arguments block by convertToEngine.py.
S.name = "densityInversion";
S.version = 1;
S.fields = {
    "Frame", "body", "string", [1 1], ...
        "see the help of NonGravForces.app.densityInversion", ...
        {"Allowed", ["body","gcrs"]}
    "Chunk", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.app.densityInversion", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "MinDrag", 1e-12, "double", [1 1], ...
        "see the help of NonGravForces.app.densityInversion", ...
        {"AllowNaN", true}
    "MaxEvaluations", 50, "double", [1 1], ...
        "see the help of NonGravForces.app.densityInversion", ...
        {"AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_forceBudget()
% The options of NonGravForces.app.forceBudget,
% generated from its arguments block by convertToEngine.py.
S.name = "forceBudget";
S.version = 1;
S.fields = {
    "Frame", "body", "string", [1 1], ...
        "see the help of NonGravForces.app.forceBudget", ...
        {"Allowed", ["body","gcrs"]}
    "Chunk", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.app.forceBudget", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "Labels", string.empty, "string", [NaN NaN], ...
        "see the help of NonGravForces.app.forceBudget", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_plotAttribution()
% The options of NonGravForces.app.plotAttribution,
% generated from its arguments block by convertToEngine.py.
S.name = "plotAttribution";
S.version = 1;
S.fields = {
    "MaxDrivers", 3, "double", [1 1], ...
        "see the help of NonGravForces.app.plotAttribution", ...
        {"Integer", true, "Min", 0, "MinExclusive", true}
    "Visible", "on", "string", [1 1], ...
        "see the help of NonGravForces.app.plotAttribution", ...
        {"Allowed", ["on" "off"]}
    "ExportTo", "", "string", [1 1], ...
        "see the help of NonGravForces.app.plotAttribution", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_plotCalibration()
% The options of NonGravForces.app.plotCalibration,
% generated from its arguments block by convertToEngine.py.
S.name = "plotCalibration";
S.version = 1;
S.fields = {
    "Order", 5, "double", [1 1], ...
        "see the help of NonGravForces.app.plotCalibration", ...
        {"Integer", true, "Min", 0, "MinExclusive", true}
    "MaxLag", 300, "double", [1 1], ...
        "see the help of NonGravForces.app.plotCalibration", ...
        {"Integer", true, "Min", 0, "MinExclusive", true}
    "Visible", "on", "string", [1 1], ...
        "see the help of NonGravForces.app.plotCalibration", ...
        {"Allowed", ["on" "off"]}
    "ExportTo", "", "string", [1 1], ...
        "see the help of NonGravForces.app.plotCalibration", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_syntheticPair()
% The options of NonGravForces.app.syntheticPair,
% generated from its arguments block by convertToEngine.py.
S.name = "syntheticPair";
S.version = 1;
S.fields = {
    "Days", 1, "double", [1 1], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"Min", 0, "MinExclusive", true, "Max", realmax}
    "Start", int64(7305 * 86400 - 43200 + 18) * int64(1e9), "int64", [1 1], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"AllowNaN", true}
    "Seed", 1, "double", [1 1], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"Integer", true, "Min", 0}
    "Scale", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"Derive", @(o) diag([0.96 0.98 0.95]), "AllowNaN", true}
    "ScaleDrift", zeros(3), "double", [NaN NaN], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"AllowNaN", true}
    "RegressorCoupling", zeros(3, 0), "double", [NaN NaN], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"AllowNaN", true}
    "ScaleTemperature", zeros(3), "double", [NaN NaN], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"AllowNaN", true}
    "ScaleTemperatureReference", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "Bias", [2e-7; -1e-7; 5e-8], "double", [NaN NaN], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"AllowNaN", true}
    "BiasDrift", [1e-9; 0; -5e-10], "double", [NaN NaN], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"AllowNaN", true}
    "Quadratic", zeros(3, 1), "double", [NaN NaN], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"AllowNaN", true}
    "NoiseAsd", [1e-10; 1e-9; 1e-10], "double", [NaN NaN], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"AllowNaN", true}
    "NoiseCorner", 5e-3, "double", [1 1], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"Min", 0, "MinExclusive", true, "Max", realmax}
    "Spikes", 3, "double", [1 1], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"Integer", true, "Min", 0}
    "SpikeAmplitude", 5e-8, "double", [1 1], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"Min", -realmax, "Max", realmax}
    "Gap_s", 30, "double", [1 1], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"Min", 0, "Max", realmax}
    "OrbitPeriod_s", 5640, "double", [1 1], ...
        "see the help of NonGravForces.app.syntheticPair", ...
        {"Min", 0, "MinExclusive", true, "Max", realmax}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_density()
% The options of NonGravForces.env.density,
% generated from its arguments block by convertToEngine.py.
S.name = "density";
S.version = 1;
S.fields = {
    "AnomalousOxygen", true, "logical", [1 1], ...
        "see the help of NonGravForces.env.density", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_densityDriverScale()
% The options of NonGravForces.env.densityDriverScale,
% generated from its arguments block by convertToEngine.py.
S.name = "densityDriverScale";
S.version = 1;
S.fields = {
    "DensityModel", string.empty, "string", [1 1], ...
        "see the help of NonGravForces.env.densityDriverScale", ...
        {"AllowEmpty", true}
    "Offset", 0, "double", [1 1], ...
        "see the help of NonGravForces.env.densityDriverScale", ...
        {"Min", -realmax, "Max", realmax}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_densityScale()
% The options of NonGravForces.env.densityScale,
% generated from its arguments block by convertToEngine.py.
S.name = "densityScale";
S.version = 1;
S.fields = {
    "DensityModel", string.empty, "string", [1 1], ...
        "see the help of NonGravForces.env.densityScale", ...
        {"AllowEmpty", true}
    "Stride", 10, "double", [1 1], ...
        "see the help of NonGravForces.env.densityScale", ...
        {"Integer", true, "Min", 0, "MinExclusive", true}
    "MinRecords", 100, "double", [1 1], ...
        "see the help of NonGravForces.env.densityScale", ...
        {"Integer", true, "Min", 0, "MinExclusive", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_earthRadiance()
% The options of NonGravForces.env.earthRadiance,
% generated from its arguments block by convertToEngine.py.
S.name = "earthRadiance";
S.version = 1;
S.fields = cell(0, 6);
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_eclipseFactor()
% The options of NonGravForces.env.eclipseFactor,
% generated from its arguments block by convertToEngine.py.
S.name = "eclipseFactor";
S.version = 1;
S.fields = {
    "Model", "conical", "string", [1 1], ...
        "see the help of NonGravForces.env.eclipseFactor", ...
        {"Allowed", ["cylindrical","conical","solaarsCF"]}
    "Moon", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.env.eclipseFactor", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "SpinAxis", [0; 0; 1], "double", [NaN NaN], ...
        "see the help of NonGravForces.env.eclipseFactor", ...
        {"AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_magneticField()
% The options of NonGravForces.env.magneticField,
% generated from its arguments block by convertToEngine.py.
S.name = "magneticField";
S.version = 1;
S.fields = {
    "MaxDegree", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.env.magneticField", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "RotationFromItrs", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.env.magneticField", ...
        {"AllowEmpty", true, "AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_radiationSources()
% The options of NonGravForces.env.radiationSources,
% generated from its arguments block by convertToEngine.py.
S.name = "radiationSources";
S.version = 1;
S.fields = cell(0, 6);
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_wind()
% The options of NonGravForces.env.wind,
% generated from its arguments block by convertToEngine.py.
S.name = "wind";
S.version = 1;
S.fields = {
    "Wind_m_s", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.env.wind", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "Ap3h", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.env.wind", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "Disturbed", true, "logical", [1 1], ...
        "see the help of NonGravForces.env.wind", ...
        {}
    "RotationItrsToGcrs", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.env.wind", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "RotationRateItrsToGcrs", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.env.wind", ...
        {"AllowEmpty", true, "AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_AttitudeProvider_fromItsg()
% The options of NonGravForces.geom.AttitudeProvider.fromItsg,
% generated from its arguments block by convertToEngine.py.
S.name = "AttitudeProvider_fromItsg";
S.version = 1;
S.fields = {
    "Method", "slerp", "string", [1 1], ...
        "see the help of NonGravForces.geom.AttitudeProvider.fromItsg", ...
        {"Allowed", ["slerp","squad"]}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_AttitudeProvider()
% The options of NonGravForces.geom.AttitudeProvider,
% generated from its arguments block by convertToEngine.py.
S.name = "AttitudeProvider";
S.version = 1;
S.fields = {
    "Method", "slerp", "string", [1 1], ...
        "see the help of NonGravForces.geom.AttitudeProvider", ...
        {"Allowed", ["slerp","squad"]}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_MacroModel()
% The options of NonGravForces.geom.MacroModel,
% generated from its arguments block by convertToEngine.py.
S.name = "MacroModel";
S.version = 1;
S.fields = {
    "Name", "", "string", [1 1], ...
        "see the help of NonGravForces.geom.MacroModel", ...
        {}
    "Inertia", nan(3), "double", [3 3], ...
        "see the help of NonGravForces.geom.MacroModel", ...
        {"AllowNaN", true}
    "CentreOfMass", zeros(3,1), "double", [3 1], ...
        "see the help of NonGravForces.geom.MacroModel", ...
        {"AllowNaN", true}
    "ProofMassOffset", zeros(3,1), "double", [3 1], ...
        "see the help of NonGravForces.geom.MacroModel", ...
        {"AllowNaN", true}
    "Reference", "", "string", [1 1], ...
        "see the help of NonGravForces.geom.MacroModel", ...
        {}
    "Mass_kg", NaN, "double", [1 1], ...
        "see the help of NonGravForces.geom.MacroModel", ...
        {"AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_attitudeQuality()
% The options of NonGravForces.geom.attitudeQuality,
% generated from its arguments block by convertToEngine.py.
S.name = "attitudeQuality";
S.version = 1;
S.fields = {
    "AlongVelocity", false, "logical", [1 1], ...
        "see the help of NonGravForces.geom.attitudeQuality", ...
        {}
    "Period_s", NaN, "double", [1 1], ...
        "see the help of NonGravForces.geom.attitudeQuality", ...
        {"AllowNaN", true}
    "MaxGap_s", 2, "double", [1 1], ...
        "see the help of NonGravForces.geom.attitudeQuality", ...
        {"Min", 0, "MinExclusive", true}
    "JumpThreshold_rad", [], "double", [1 1], ...
        "see the help of NonGravForces.geom.attitudeQuality", ...
        {"Derive", @(o) deg2rad(1), "Min", 0, "MinExclusive", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_boxWing()
% The options of NonGravForces.geom.boxWing,
% generated from its arguments block by convertToEngine.py.
S.name = "boxWing";
S.version = 1;
S.fields = {
    "Name", "boxWing", "string", [1 1], ...
        "see the help of NonGravForces.geom.boxWing", ...
        {}
    "Mass_kg", NaN, "double", [1 1], ...
        "see the help of NonGravForces.geom.boxWing", ...
        {"AllowNaN", true}
    "HeatCapacity_J_m2K", [NaN NaN], "double", [1 2], ...
        "see the help of NonGravForces.geom.boxWing", ...
        {"AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_checkAttitudeSense()
% The options of NonGravForces.geom.checkAttitudeSense,
% generated from its arguments block by convertToEngine.py.
S.name = "checkAttitudeSense";
S.version = 1;
S.fields = {
    "NadirTolerance_deg", 5, "double", [1 1], ...
        "see the help of NonGravForces.geom.checkAttitudeSense", ...
        {"Min", 0, "MinExclusive", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_flowShadow()
% The options of NonGravForces.geom.flowShadow,
% generated from its arguments block by convertToEngine.py.
S.name = "flowShadow";
S.version = 1;
S.fields = {
    "Method", "raycast", "string", [1 1], ...
        "see the help of NonGravForces.geom.flowShadow", ...
        {"Allowed", ["raycast","lut","table"]}
    "Samples", 40, "double", [1 1], ...
        "see the help of NonGravForces.geom.flowShadow", ...
        {"Integer", true, "Min", 2}
    "Quadrature", [12 16], "double", [NaN NaN], ...
        "see the help of NonGravForces.geom.flowShadow", ...
        {"AllowNaN", true}
    "Integrals", false, "logical", [1 1], ...
        "see the help of NonGravForces.geom.flowShadow", ...
        {}
    "TableOnly", false, "logical", [1 1], ...
        "see the help of NonGravForces.geom.flowShadow", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_grace()
% The options of NonGravForces.geom.grace,
% generated from its arguments block by convertToEngine.py.
S.name = "grace";
S.version = 1;
S.fields = {
    "SolarArrayOperating", true, "logical", [1 1], ...
        "see the help of NonGravForces.geom.grace", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_graceFO()
% The options of NonGravForces.geom.graceFO,
% generated from its arguments block by convertToEngine.py.
S.name = "graceFO";
S.version = 1;
S.fields = {
    "SolarArrayOperating", true, "logical", [1 1], ...
        "see the help of NonGravForces.geom.graceFO", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_selfShadow()
% The options of NonGravForces.geom.selfShadow,
% generated from its arguments block by convertToEngine.py.
S.name = "selfShadow";
S.version = 1;
S.fields = {
    "Method", "raycast", "string", [1 1], ...
        "see the help of NonGravForces.geom.selfShadow", ...
        {"Allowed", ["raycast","lut"]}
    "Samples", 40, "double", [1 1], ...
        "see the help of NonGravForces.geom.selfShadow", ...
        {"Integer", true, "Min", 2}
    "LutResolution", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.geom.selfShadow", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "Plate", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.geom.selfShadow", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "TableOnly", false, "logical", [1 1], ...
        "see the help of NonGravForces.geom.selfShadow", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_thermalState()
% The options of NonGravForces.geom.thermalState,
% generated from its arguments block by convertToEngine.py.
S.name = "thermalState";
S.version = 1;
S.fields = {
    "Model", "steadyState", "string", [1 1], ...
        "see the help of NonGravForces.geom.thermalState", ...
        {"Allowed", ["steadyState","transient"]}
    "Exposed", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.geom.thermalState", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "InternalPower_W", 0, "double", [1 1], ...
        "see the help of NonGravForces.geom.thermalState", ...
        {"Min", 0}
    "InternalShare", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.geom.thermalState", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "T0_K", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.geom.thermalState", ...
        {"AllowEmpty", true, "AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_igrfCoefficients()
% The options of NonGravForces.io.igrfCoefficients,
% generated from its arguments block by convertToEngine.py.
S.name = "igrfCoefficients";
S.version = 1;
S.fields = cell(0, 6);
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_importCERES()
% The options of NonGravForces.io.importCERES,
% generated from its arguments block by convertToEngine.py.
S.name = "importCERES";
S.version = 1;
S.fields = {
    "Period", datetime.empty, "datetime", [NaN NaN], ...
        "see the help of NonGravForces.io.importCERES", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_importGroopsGrid()
% The options of NonGravForces.io.importGroopsGrid,
% generated from its arguments block by convertToEngine.py.
S.name = "importGroopsGrid";
S.version = 1;
S.fields = {
    "TimeRange", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.io.importGroopsGrid", ...
        {"AllowEmpty", true, "AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_massModel()
% The options of NonGravForces.io.massModel,
% generated from its arguments block by convertToEngine.py.
S.name = "massModel";
S.version = 1;
S.fields = {
    "Mode", "constant", "string", [1 1], ...
        "see the help of NonGravForces.io.massModel", ...
        {"Allowed", ["constant","mas1b"]}
    "GasMass_kg", [], "double", [1 NaN], ...
        "see the help of NonGravForces.io.massModel", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "Anchor_kg", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.io.massModel", ...
        {"AllowEmpty", true, "AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_readHapiDensity()
% The options of NonGravForces.io.readHapiDensity,
% generated from its arguments block by convertToEngine.py.
S.name = "readHapiDensity";
S.version = 1;
S.fields = {
    "TimeRange", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.io.readHapiDensity", ...
        {"AllowEmpty", true, "AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_spaceWeather()
% The options of NonGravForces.io.spaceWeather,
% generated from its arguments block by convertToEngine.py.
S.name = "spaceWeather";
S.version = 1;
S.fields = {
    "Format", "auto", "string", [1 1], ...
        "see the help of NonGravForces.io.spaceWeather", ...
        {"Allowed", ["auto","celestrak","jb2008","dst","f30"]}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_AtomInterferometer()
% The options of NonGravForces.sensor.AtomInterferometer,
% generated from its arguments block by convertToEngine.py.
S.name = "AtomInterferometer";
S.version = 1;
S.fields = {
    "Coriolis", logical([]), "logical", [1 1], ...
        "see the help of NonGravForces.sensor.AtomInterferometer", ...
        {"AllowEmpty", true}
    "SampleRate", 1, "double", [1 1], ...
        "see the help of NonGravForces.sensor.AtomInterferometer", ...
        {"AllowNaN", true}
    "PhaseBias", 0, "double", [1 1], ...
        "see the help of NonGravForces.sensor.AtomInterferometer", ...
        {"AllowNaN", true}
    "GainError", 0, "double", [1 1], ...
        "see the help of NonGravForces.sensor.AtomInterferometer", ...
        {"AllowNaN", true}
    "PhaseAsd", 1e-3, "double", [1 1], ...
        "see the help of NonGravForces.sensor.AtomInterferometer", ...
        {"AllowNaN", true}
    "Name", "atomInterferometer", "string", [1 1], ...
        "see the help of NonGravForces.sensor.AtomInterferometer", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_DragFree()
% The options of NonGravForces.sensor.DragFree,
% generated from its arguments block by convertToEngine.py.
S.name = "DragFree";
S.version = 1;
S.fields = {
    "Authority", Inf, "double", [1 1], ...
        "see the help of NonGravForces.sensor.DragFree", ...
        {"AllowNaN", true}
    "SampleRate", 1, "double", [1 1], ...
        "see the help of NonGravForces.sensor.DragFree", ...
        {"AllowNaN", true}
    "Bias", zeros(3, 1), "double", [NaN NaN], ...
        "see the help of NonGravForces.sensor.DragFree", ...
        {"AllowNaN", true}
    "GainError", 0, "double", [1 1], ...
        "see the help of NonGravForces.sensor.DragFree", ...
        {"AllowNaN", true}
    "ThrusterAsd", 1e-11 * ones(3, 1), "double", [NaN NaN], ...
        "see the help of NonGravForces.sensor.DragFree", ...
        {"AllowNaN", true}
    "Name", "dragFree", "string", [1 1], ...
        "see the help of NonGravForces.sensor.DragFree", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_Electrostatic()
% The options of NonGravForces.sensor.Electrostatic,
% generated from its arguments block by convertToEngine.py.
S.name = "Electrostatic";
S.version = 1;
S.fields = {
    "RotationBodyToSensor", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.sensor.Electrostatic", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "SampleRate", 10, "double", [1 1], ...
        "see the help of NonGravForces.sensor.Electrostatic", ...
        {"Min", 0, "MinExclusive", true, "Max", realmax}
    "OutputRate", [], "double", [1 1], ...
        "see the help of NonGravForces.sensor.Electrostatic", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "NoiseAsd", [1e-10; 1e-9; 1e-10], "double", [NaN NaN], ...
        "see the help of NonGravForces.sensor.Electrostatic", ...
        {"AllowNaN", true}
    "NoiseCorner", 5e-3, "double", [1 1], ...
        "see the help of NonGravForces.sensor.Electrostatic", ...
        {"Min", 0, "MinExclusive", true}
    "Name", "electrostatic", "string", [1 1], ...
        "see the help of NonGravForces.sensor.Electrostatic", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_Model_partials()
% The options of NonGravForces.Model.partials,
% generated from its arguments block by convertToEngine.py.
S.name = "Model_partials";
S.version = 1;
S.fields = {
    "WithRespectTo", ["r", "v"], "string", [1 NaN], ...
        "see the help of NonGravForces.Model.partials", ...
        {}
    "Method", "", "string", [1 1], ...
        "see the help of NonGravForces.Model.partials", ...
        {}
    "Frame", "body", "string", [1 1], ...
        "see the help of NonGravForces.Model.partials", ...
        {"Allowed", ["body","gcrs"]}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_Model_series()
% The options of NonGravForces.Model.series,
% generated from its arguments block by convertToEngine.py.
S.name = "Model_series";
S.version = 1;
S.fields = {
    "Quantities", "accel", "string", [1 NaN], ...
        "see the help of NonGravForces.Model.series", ...
        {}
    "Frame", "body", "string", [1 1], ...
        "see the help of NonGravForces.Model.series", ...
        {"Allowed", ["body","gcrs"]}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_Model_budget()
% The options of NonGravForces.Model.budget,
% generated from its arguments block by convertToEngine.py.
S.name = "Model_budget";
S.version = 1;
S.fields = {
    "Frame", "body", "string", [1 1], ...
        "see the help of NonGravForces.Model.budget", ...
        {"Allowed", ["body","gcrs"]}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_Model_evaluate()
% The options of NonGravForces.Model.evaluate,
% generated from its arguments block by convertToEngine.py.
S.name = "Model_evaluate";
S.version = 1;
S.fields = {
    "Frame", "body", "string", [1 1], ...
        "see the help of NonGravForces.Model.evaluate", ...
        {"Allowed", ["body","gcrs"]}
    "B_body", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.Model.evaluate", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "Dipole_Am2", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.Model.evaluate", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "T0_K", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.Model.evaluate", ...
        {"AllowEmpty", true, "AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_Model_torque()
% The options of NonGravForces.Model.torque,
% generated from its arguments block by convertToEngine.py.
S.name = "Model_torque";
S.version = 1;
S.fields = {
    "Frame", "body", "string", [1 1], ...
        "see the help of NonGravForces.Model.torque", ...
        {"Allowed", ["body","gcrs"]}
    "B_body", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.Model.torque", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "Dipole_Am2", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.Model.torque", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "T0_K", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.Model.torque", ...
        {"AllowEmpty", true, "AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_Model_accel()
% The options of NonGravForces.Model.accel,
% generated from its arguments block by convertToEngine.py.
S.name = "Model_accel";
S.version = 1;
S.fields = {
    "Frame", "body", "string", [1 1], ...
        "see the help of NonGravForces.Model.accel", ...
        {"Allowed", ["body","gcrs"]}
    "T0_K", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.Model.accel", ...
        {"AllowEmpty", true, "AllowNaN", true}
    "DensityFactor", [], "double", [NaN NaN], ...
        "see the help of NonGravForces.Model.accel", ...
        {"AllowEmpty", true, "AllowNaN", true}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_Model()
% The options of NonGravForces.Model,
% generated from its arguments block by convertToEngine.py.
S.name = "Model";
S.version = 1;
S.fields = cell(0, 6);
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_buildMex()
% The options of NonGravForces.buildMex,
% generated from its arguments block by convertToEngine.py.
S.name = "buildMex";
S.version = 1;
S.fields = {
    "Check", false, "logical", [1 1], ...
        "see the help of NonGravForces.buildMex", ...
        {}
    "Target", "all", "string", [1 1], ...
        "see the help of NonGravForces.buildMex", ...
        {"Allowed", ["all","nrlmsise00","nrlmsis21","hwm14","dtm2020","rhs","kernel"]}
    "MsisSource", "", "string", [1 1], ...
        "see the help of NonGravForces.buildMex", ...
        {}
    "Msis21Source", "", "string", [1 1], ...
        "see the help of NonGravForces.buildMex", ...
        {}
    "Hwm14Source", "", "string", [1 1], ...
        "see the help of NonGravForces.buildMex", ...
        {}
    "Dtm2020Source", "", "string", [1 1], ...
        "see the help of NonGravForces.buildMex", ...
        {}
    "GjToolboxSource", "", "string", [1 1], ...
        "see the help of NonGravForces.buildMex", ...
        {}
    "DataPool", "", "string", [1 1], ...
        "see the help of NonGravForces.buildMex", ...
        {}
    "OutputFolder", "", "string", [1 1], ...
        "see the help of NonGravForces.buildMex", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_dataCatalog()
% The options of NonGravForces.dataCatalog,
% generated from its arguments block by convertToEngine.py.
S.name = "dataCatalog";
S.version = 1;
S.fields = {
    "DataPool", "", "string", [1 1], ...
        "see the help of NonGravForces.dataCatalog", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_dataPool()
% The options of NonGravForces.dataPool,
% generated from its arguments block by convertToEngine.py.
S.name = "dataPool";
S.version = 1;
S.fields = {
    "Required", true, "logical", [1 1], ...
        "see the help of NonGravForces.dataPool", ...
        {}
    "Option", "DataPool", "string", [1 1], ...
        "see the help of NonGravForces.dataPool", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_dependencyReport()
% The options of NonGravForces.dependencyReport,
% generated from its arguments block by convertToEngine.py.
S.name = "dependencyReport";
S.version = 1;
S.fields = {
    "Verbose", true, "logical", [1 1], ...
        "see the help of NonGravForces.dependencyReport", ...
        {}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_downloadData()
% The options of NonGravForces.downloadData,
% generated from its arguments block by convertToEngine.py.
S.name = "downloadData";
S.version = 1;
S.fields = {
    "DataPool", "", "string", [1 1], ...
        "see the help of NonGravForces.downloadData", ...
        {}
    "Days", strings(1, 0), "string", [1 NaN], ...
        "see the help of NonGravForces.downloadData", ...
        {}
    "Months", strings(1, 0), "string", [1 NaN], ...
        "see the help of NonGravForces.downloadData", ...
        {}
    "Overwrite", false, "logical", [1 1], ...
        "see the help of NonGravForces.downloadData", ...
        {}
    "AcceptLicences", strings(1, 0), "string", [1 NaN], ...
        "see the help of NonGravForces.downloadData", ...
        {}
    "DryRun", false, "logical", [1 1], ...
        "see the help of NonGravForces.downloadData", ...
        {}
    "Verbose", true, "logical", [1 1], ...
        "see the help of NonGravForces.downloadData", ...
        {}
    "Today", [], "datetime", [1 1], ...
        "see the help of NonGravForces.downloadData", ...
        {"Derive", @(o) NaT}
    };
S.rules = cell(0, 3);
end

% ------------------------------------------------------------------------------------------------
function S = iTarget_provenance()
% The options of NonGravForces.provenance,
% generated from its arguments block by convertToEngine.py.
S.name = "provenance";
S.version = 1;
S.fields = {
    "Files", string.empty(1,0), "string", [1 NaN], ...
        "see the help of NonGravForces.provenance", ...
        {}
    "Options", [], "struct", [NaN NaN], ...
        "see the help of NonGravForces.provenance", ...
        {"Derive", @(o) struct()}
    "Warnings", string.empty(1,0), "string", [1 NaN], ...
        "see the help of NonGravForces.provenance", ...
        {}
    "Note", "", "string", [1 1], ...
        "see the help of NonGravForces.provenance", ...
        {}
    };
S.rules = cell(0, 3);
end

% ---------------------------------------------------------------------------------------------
function why = iRunValidators(v, checks)
% The MATLAB validators the engine does not state itself, run in order: "" or the first
% message (the engine raises it as <toolbox>:options:badValue).
why = "";
for k = 1:numel(checks)
    try
        checks{k}(v);
    catch err
        why = string(err.message);
        return
    end
end
end

