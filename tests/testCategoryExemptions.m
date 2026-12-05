function ex = testCategoryExemptions()
%TESTCATEGORYEXEMPTIONS One reason per exempted (unit, category). Rule T2.
%
%   An exemption claims a test is IMPOSSIBLE, not inconvenient. contract may
%   never be exempted for a unit with an arguments block.
%
% KEYWORDS test exemptions
% Created 2026-08-27 by Claude Fable 5 (Anthropic).
ex = struct();
ex.toolboxVersion.reference     = "the version is the authority; there is nothing outside the project to compare it with";
ex.toolboxVersion.precision     = "no numerical claim";
ex.toolboxVersion.vectorization = "scalar by definition";
ex.toolboxVersion.metamorphic   = "no input relation exists";
ex.toolboxVersion.speed         = "no numerical work";
ex.dependencyReport.reference   = "measures the host; the host is the reference";
ex.dependencyReport.precision   = "no numerical claim";
ex.dependencyReport.vectorization = "scalar by definition";
ex.dependencyReport.metamorphic = "no input relation exists";
ex.dependencyReport.speed       = "no numerical work";
ex.fail.reference               = "MATLAB MException semantics are the reference; asserted under contract";
ex.fail.precision               = "no numerical claim";
ex.fail.vectorization           = "scalar by definition";
ex.fail.speed                   = "no numerical work";
ex.provenance.reference         = "no external authority for a metadata record";
ex.provenance.precision         = "no numerical claim";
ex.provenance.vectorization     = "scalar by definition";
ex.provenance.speed             = "no numerical work";
ex.Options.reference            = "preset tables are the authority (HANDOVER D.4)";
ex.Options.precision            = "no numerical claim";
ex.Options.vectorization        = "scalar object";
ex.Options.speed                = "no numerical work";
ex.graceFO.vectorization        = "factory returns one object";
ex.graceFO.speed                = "no numerical work";
ex.grace.vectorization          = "factory returns one object";
ex.grace.speed                  = "no numerical work";
ex.MacroModel.vectorization     = "constructor of one object";
ex.calibrate.vectorization    = "one call calibrates one arc; a campaign of arcs is N-09, and its parts (run, fitCalibration) carry their own vectorization claims";
ex.plotCalibration.reference      = "no authority outside the project draws this figure; v3 WP-20: no precision refval -- precision asserts instead that it draws its source bitwise";
ex.plotCalibration.vectorization  = "one figure per call; a batch of figures has no meaning beyond one call each";
ex.plotCalibration.metamorphic    = "a figure has no input relation beyond the identity precision already asserts (drawn data == source)";
ex.plotAttribution.reference      = "no authority outside the project draws this figure; v3 WP-20: no precision refval -- precision asserts instead that it draws its source bitwise";
ex.plotAttribution.vectorization  = "one figure per call; a batch of figures has no meaning beyond one call each";
ex.plotAttribution.metamorphic    = "a figure has no input relation beyond the identity precision already asserts (drawn data == source)";
ex.MacroModel.speed             = "no numerical work";
ex.const.vectorization          = "scalar struct";
ex.const.speed                  = "no numerical work";
ex.const.metamorphic            = "constants have no input";
ex.buildMex.reference           = "the compiler and the vendored C are the reference; the density table test is the reference of what it builds";
ex.buildMex.precision           = "no numerical claim of its own";
ex.buildMex.vectorization       = "one build";
ex.buildMex.metamorphic         = "no input relation exists";
ex.buildMex.speed               = "a compile is not timed";
ex.boxWing.vectorization        = "factory returns one object";
ex.boxWing.speed                = "no numerical work";
ex.accommodation.speed          = "two closed forms per epoch; there is no algorithm whose cost a ratio could guard";
ex.dataCatalog.vectorization    = "one catalogue per call; there is no batch of inputs to vectorise over";
ex.dataCatalog.speed            = "a table of nineteen rows and a file check per row; there is no algorithm whose cost a ratio could guard";
ex.dataPool.reference           = "the resolution order is the contract's own (toolboxInstaller docs/DATA_POOL.md section 2), not a quantity with an outside authority; asserted under contract";
ex.dataPool.precision           = "no numerical claim";
ex.dataPool.vectorization       = "one root per call by definition";
ex.dataPool.speed               = "three getenv calls; there is no algorithm whose cost a ratio could guard";
ex.downloadData.vectorization   = "one transfer plan per call; there is no batch of inputs whose results could be compared with single calls";
ex.downloadData.speed           = "its cost is the network's and the provider's, which no test may reach; there is no algorithm whose cost a ratio could guard";
ex.assemble.reference           = "two sums and a cross product have no authority outside arithmetic; closed forms are asserted under precision";
ex.readSwarmDensity.reference = "a deprecated forwarder: readHapiDensity carries this category, and the forwarder's contract test asserts bitwise-equal outputs";
ex.readSwarmDensity.precision = "a deprecated forwarder: readHapiDensity carries this category, and the forwarder's contract test asserts bitwise-equal outputs";
ex.readSwarmDensity.vectorization = "a deprecated forwarder: readHapiDensity carries this category, and the forwarder's contract test asserts bitwise-equal outputs";
ex.readSwarmDensity.robustness = "a deprecated forwarder: readHapiDensity carries this category, and the forwarder's contract test asserts bitwise-equal outputs";
ex.readSwarmDensity.metamorphic = "a deprecated forwarder: readHapiDensity carries this category, and the forwarder's contract test asserts bitwise-equal outputs";
ex.readSwarmDensity.speed = "a deprecated forwarder: readHapiDensity carries this category, and the forwarder's contract test asserts bitwise-equal outputs";
end
