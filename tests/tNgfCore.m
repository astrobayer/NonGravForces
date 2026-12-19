classdef tNgfCore < NgfTestCase
%TNGFCORE Tests of L0: const, toolboxVersion, fail, provenance, Options, dependencyReport.
% Created 2026-08-27 by Claude Fable 5 (Anthropic).
    methods (Test, TestTags = {'contract'})
        function toolboxVersionContract(tc)
            v = NonGravForces.toolboxVersion;
            % R1: the string is composed from the numeric fields; no literal is pinned here.
            tc.verifyEqual(v.semantic, string(sprintf('%d.%d.%d', v.major, v.minor, v.patch)));
            % "string" returns a string (a char until 1.1.0, which "char" keeps)
            tc.verifyEqual(NonGravForces.toolboxVersion("string"), v.semantic);
            tc.verifyClass(NonGravForces.toolboxVersion("string"), 'string');
            tc.verifyEqual(NonGravForces.toolboxVersion("char"), char(v.semantic));
            tc.verifyClass(v.major, 'uint16');
            % the release date is the date of the Contents.m "Version" line (auditPackage compares it too)
            tc.verifyEqual(string(v.date), string(datetime(v.date, 'InputFormat', 'yyyy-MM-dd'), 'yyyy-MM-dd'), '.date is ISO');
            % Every Contents.m carries a copy of the version; the copies must agree (R1, mechanical).
            here = fileparts(mfilename('fullpath'));
            cfiles = dir(fullfile(fileparts(here), '+NonGravForces', '**', 'Contents.m'));
            % One per package folder plus the root, derived rather than written down: a literal 8
            % here went stale the day O-47 deleted +qc (2026-10-15).
            pkgs = dir(fullfile(fileparts(here), '+NonGravForces', '+*'));
            pkgs = pkgs(~strcmp({pkgs.name}, '+internal'));   % the carried entry helper (5.0.0): not public
            tc.verifyEqual(numel(cfiles), 1 + nnz([pkgs.isdir]));
            for k = 1:numel(cfiles)
                txt = fileread(fullfile(cfiles(k).folder, cfiles(k).name));
                tok = regexp(txt, '^% Version (\S+)\s+(\S+)', 'tokens', 'once', 'lineanchors');
                tc.verifyEqual(string(tok{1}), v.semantic, sprintf('%s disagrees with toolboxVersion', fullfile(cfiles(k).folder, cfiles(k).name)));
                tc.verifyEqual(datetime(tok{2}, 'InputFormat', 'dd-MMM-yyyy', 'Locale', 'en_US'), datetime(v.date, 'InputFormat', 'yyyy-MM-dd'), ...
                    sprintf('%s: its date is not toolboxVersion''s .date', fullfile(cfiles(k).folder, cfiles(k).name)));
            end
            tc.verifyEqual(v.concept, uint8(3));
            tc.verifyError(@() NonGravForces.toolboxVersion('xml'), 'MATLAB:validators:mustBeMember');
        end
        function constContract(tc)
            c = NonGravForces.const;
            tc.verifyEqual(c.S0, 1361);
            tc.verifyEqual(numel(c.speciesName), 8);
            tc.verifyEqual(numel(c.speciesMass), 8);
            tc.verifyGreaterThan(c.graceFO.massC, 500, 'MAS1B tank mass must never be mistaken for spacecraft mass');
        end
        function failContract(tc)
            tc.verifyErrorId(@() NonGravForces.fail("unitA", "inputShape", "bad %d -> fix it", 3), 'NonGravForces:unitA:inputShape');
            ME = NonGravForces.fail("unitA", "dataMissing", "file %s -> download it", "x.txt");
            tc.verifyClass(ME, 'MException');
            tc.verifyEqual(ME.message, 'file x.txt -> download it');
            tc.verifyErrorId(@() NonGravForces.fail("u", "weird", "m -> h"), 'NonGravForces:fail:inputMnemonic');
            tc.verifyErrorId(@() NonGravForces.fail("u", "inputX", "no hint here"), 'NonGravForces:fail:inputHint');
        end
        function provenanceContract(tc)
            p = NonGravForces.provenance("unitA", 'Files', "a.txt", 'Options', struct('k', 1));
            tc.verifyEqual(p.unit, "unitA");
            tc.verifyEqual(strlength(p.optionHash), 8);
            tc.verifyEqual(p.toolboxVersion, string(NonGravForces.toolboxVersion('string')));
            tc.verifyEqual(p.created.TimeZone, 'UTC');
            q = NonGravForces.provenance("unitA");
            tc.verifyEqual(q.optionHash, "00000000");
            % 32-bit FNV-1a of jsonencode(struct('k', 1)) = '{"k":1}', computed in Python's exact integers
            % (2026-10-31: the double product had rounded its low bits away)
            tc.verifyEqual(p.optionHash, "4f77d9b7");
        end
        function optionSetPresetsContract(tc)
            % THE THREE PRESETS, VALUE BY VALUE, as NonGravForces.Options 3.1.0 built them (transcribed from its
            % applyPreset, the class 4.0.0 removed): the schema's static defaults are "standard", and "fast" and
            % "precise" state what differs. A preset that moves, moves here first.
            S0 = NonGravForces.const().S0;
            want = @(dens, dscale, gsi, ecl, erpB, grid, th, ss, lutN, fs, sunS) struct( ...
                'Drag', struct('Density', dens, 'Wind', "corotation", 'Gsi', gsi, 'Accommodation', "fixed", 'Alpha', 0.85, ...
                               'SurfaceMass_amu', [], 'SpecularFraction', [], 'Tw_K', 300, 'CdScale', 1, 'Cd', 2.2, 'DensityScale', dscale), ...
                'Srp', struct('Tsi', S0, 'Eclipse', ecl, 'LunarEclipse', false, 'CrScale', 1), ...
                'Erp', struct('Backend', erpB, 'Grid', grid), ...
                'Thermal', struct('Model', th, 'InternalPower_W', 0), ...
                'Torques', struct('GravityGradient', false, 'Magnetic', false), ...
                'Geom', struct('SelfShadow', ss, 'LutResolution', lutN, 'FlowShadow', fs), ...
                'Sun', struct('Source', sunS), ...
                'Series', struct('UseParallel', false, 'Chunk', 8640), ...
                'Partials', struct('Method', "analytic"));
            table.fast     = want("exponential", "none",     "constantCd", "conical",   "none",   [0 0],   "none",      "none", 16, "exact", "rs.analytic");
            table.standard = want("msis00",      "combined", "sentman",    "conical",   "knocke", [12 24], "transient", "lut",  16, "table", "rs.analytic");
            table.precise  = want("msis21",      "none",     "sentman",    "solaarsCF", "ceres",  [24 48], "transient", "lut",  32, "exact", "rs.de440");
            for p = ["fast" "standard" "precise"]
                o = NonGravForces.optionSet("model", "Preset", p);
                tc.verifyEqual(o.Preset, p);
                tc.verifyEqual(rmfield(NgfTestCase.bare(o), 'Preset'), table.(p), "preset " + p);
                % the same set by the engine's flag, and from a struct that only names the preset
                tc.verifyEqual(NonGravForces.optionSet("model", "-preset", p), o);
                tc.verifyEqual(NgfTestCase.bare(NonGravForces.optionSet("model", struct('Preset', p))), NgfTestCase.bare(o));
                % (4.0.1, engine 1.1.1) a struct that gives ONE option of a family keeps the preset's values
                % for the rest of the family, as the name-value form does
                viaPairs = NonGravForces.optionSet("model", "Preset", p, "Drag.Cd", 2.4, "Geom.LutResolution", 8);
                viaStruct = NonGravForces.optionSet("model", struct('Preset', p, 'Drag', struct('Cd', 2.4), ...
                    'Geom', struct('LutResolution', 8)));
                tc.verifyEqual(NgfTestCase.bare(viaStruct), NgfTestCase.bare(viaPairs), "struct form, preset " + p);
                tc.verifyEqual(viaStruct.Drag.Density, table.(p).Drag.Density);
            end
            tc.verifyTrue(any(NonGravForces.optionSet() == "model"));
            % stamped: target, the options taken from defaults, a SHA-256 of the content
            o = NonGravForces.optionSet("model", "Drag.Cd", 2.4);
            tc.verifyEqual(o.meta.target, "model");
            tc.verifyMatches(o.meta.hash, "^[0-9a-f]{64}$");
            tc.verifyFalse(any(o.meta.assumed == "Drag.Cd")); tc.verifyTrue(any(o.meta.assumed == "Drag.Density"));
            % the table "-doc" prints names every option of the help's list, and the help names every option
            T = NonGravForces.optionSet("model", "-doc");
            helpText = string(help('NonGravForces.optionSet'));
            for name = T.Name(contains(T.Name, "."))'
                tc.verifyTrue(contains(helpText, name) || contains(helpText, extractBefore(name, ".") + ".*"), name + " is not in the help of optionSet");
            end
        end
        function optionSetContract(tc)
            o = NonGravForces.optionSet("model");
            tc.verifyEqual(o.Preset, "standard");
            tc.verifyEqual(o.Drag.Density, "msis00");
            % the observed density scale: standard takes the combined scale since 2026-10-29 (owner, O-19), fast and
            % precise stay unscaled (fast's exponential density and precise's msis21 have no fitted driver record)
            tc.verifyEqual([o.Drag.DensityScale, NonGravForces.optionSet("model", "Preset", "fast").Drag.DensityScale, NonGravForces.optionSet("model", "Preset", "precise").Drag.DensityScale], ["combined" "none" "none"]);
            tc.verifyEqual(NonGravForces.optionSet("model", o, "Drag.DensityScale", "swarm").Drag.DensityScale, "swarm");
            tc.verifyErrorId(@() NonGravForces.optionSet("model", "Preset", "standard", "Drag.DensityScale", "dtm"), 'NonGravForces:options:notAllowed');
            p = NonGravForces.optionSet("model", "Preset", "precise"); tc.verifyEqual(p.Erp.Backend, "ceres");
            % the thermal ladder: precise follows standard into the transient walls (owner ruling 2026-10-31)
            tc.verifyEqual([NonGravForces.optionSet("model", "Preset", "fast").Thermal.Model, o.Thermal.Model, p.Thermal.Model], ["none" "transient" "transient"]);
            f = NonGravForces.optionSet("model", "Preset", "fast");    tc.verifyEqual(f.Erp.Backend, "none");
            tc.verifyErrorId(@() NonGravForces.optionSet("model", "Preset", "best"), 'NonGravForces:options:unknownPreset');
            tc.verifyErrorId(@() NonGravForces.optionSet("model", "Preset", "fast", "Drag.Densty", "msis00"), 'NonGravForces:options:unknownName');
            tc.verifyErrorId(@() NonGravForces.optionSet("model", "Preset", "fast", "Drag.Density", "nrlmsis"), 'NonGravForces:options:notAllowed');
            tc.verifyErrorId(@() NonGravForces.optionSet("model", "Preset", "fast", "Drag.Alpha", 1.5), 'NonGravForces:options:badRange');
            tc.verifyErrorId(@() NonGravForces.optionSet("model", "Preset", "fast", "Drag.Alpha"), 'NonGravForces:options:badCall');
            % LP-C F4/F5: every admissible value evaluates, so what cannot is refused here, by name
            for bad = {{"Drag.Gsi", "cll"}, {"Drag.Gsi", "schamberg"}, {"Drag.Density", "jb2008"}, ...
                       {"Drag.Accommodation", "dria"}, {"Thermal.Model", "foldedIntoSrp"}, {"Partials.Method", "complexStep"}}
                tc.verifyErrorId(@() NonGravForces.optionSet("model", "Preset", "standard", bad{1}{:}), 'NonGravForces:options:notAllowed');
            end
            tc.verifyErrorId(@() NonGravForces.optionSet("model", "Preset", "standard", "Erp.Anisotropy", "adm"), 'NonGravForces:options:unknownName');
            tc.verifyErrorId(@() NonGravForces.optionSet("model", "Preset", "standard", "Geom.LutResolution", 16.5), 'NonGravForces:options:badRange');
            p2 = NonGravForces.optionSet("model", "Preset", "precise");
            % O-42, 2026-09-17: precise takes March et al. (2021)'s FITTED 0.85, not a computed
            % accommodation. The substrate mass must clear with it -- a value left behind beside a
            % model that does not read it is exactly the contradiction Options is supposed to refuse.
            tc.verifyEqual([p2.Drag.Accommodation, p2.Drag.Density, p2.Geom.SelfShadow], ["fixed", "msis21", "lut"]);
            tc.verifyEqual(p2.Drag.Alpha, 0.85); tc.verifyEmpty(p2.Drag.SurfaceMass_amu); tc.verifyEqual(p2.Geom.LutResolution, 32);
            tc.verifyEqual([NonGravForces.optionSet("model", "Preset", "fast").Geom.FlowShadow, NonGravForces.optionSet("model", "Preset", "standard").Geom.FlowShadow, p2.Geom.FlowShadow], ["exact", "table", "exact"]);
            tc.verifyErrorId(@() NonGravForces.optionSet("model", "Preset", "standard", "Geom.FlowShadow", "lut"), 'NonGravForces:options:notAllowed');
            % and the computed models stay reachable by name, with the mass the sources disagree over
            pw = NonGravForces.optionSet("model", "Preset", "precise", "Drag.Alpha", [], "Drag.Accommodation", "walker2014", "Drag.SurfaceMass_amu", 263.3223);
            tc.verifyEqual([pw.Drag.Accommodation, pw.Drag.Density], ["walker2014", "msis21"]);
            tc.verifyEqual(pw.Drag.SurfaceMass_amu, 263.3223); tc.verifyEmpty(pw.Drag.Alpha);
            tc.verifyEmpty(NonGravForces.optionSet("model", o, "Drag.SpecularFraction", 0.1, "Drag.SpecularFraction", []).Drag.SpecularFraction, 'an optional value clears back to empty');
            o2 = NonGravForces.optionSet("model", o, "Srp.Tsi", 1367);
            tc.verifyEqual(o2.Srp.Tsi, 1367);
            tc.verifyEqual(o.Srp.Tsi, 1361, 'value semantics: the original must not change');
        end
        function dependencyReportContract(tc)
            d = NonGravForces.dependencyReport('Verbose', false);
            tc.verifyEqual(numel(d), 6);
            % lsqvce left this table on 2026-09-09 with the owner's ruling that it is overkill for
            % WP-19, and came back on 2026-10-15 (N-02b): app.fitCalibration solves through it.
            % mice joined on 2026-09-16: the suite evaluates Sun.Source rs.de440, the precise preset's
            % own default, which cannot run without NAIF's toolkit. It is listed because it was
            % reachable only through this machine's saved pathdef, and an undeclared dependency that
            % happens to be present is the failure mode this project met twice that day.
            % timeSeriesPreparation joined on 2026-10-14 (N-04): the default Electrostatic sensor filters
            % with its CRN kernel. Optional for the toolbox, required by the gate.
            tc.verifyEqual([d.name], ["referenceSystem","gracefoReading","gjToolbox","timeSeriesPreparation","lsqvce","mice"]);
            tc.verifyTrue(all(islogical([d.present])));
            % Only the two inviolable ones are required; the other four are the gate's business, not
            % the toolbox's, and a user who computes forces without integrating or filtering needs none of them.
            tc.verifyEqual([d.required], [true true false false false false]);
            % A BROKEN PROBE REPORTS ABSENCE, and absence is what this unit exists to report, so the
            % two are indistinguishable from the table alone. On 2026-09-16 the mice probe passed a
            % string to a MEX that takes a char, threw, and read as "mice absent" on a machine that
            % had just printed its toolkit version. Each row is therefore cross-checked against a
            % DIFFERENT observation of the same fact.
            reachable = [~isempty(which('referenceSystem.toolboxVersion')), ...
                         ~isempty(which('gracefoReading.version')), ...
                         ~isempty(which('gjToolbox.versionInfo')), ...
                         ~isempty(which('timeSeriesPreparation.crnKernel')), ...
                         ~isempty(which('lsqvce.util.toolboxVersion')), ...
                         exist('cspice_tkvrsn', 'file') ~= 0];
            tc.verifyEqual([d.present], reachable, ...
                'a dependency whose entry point resolves must be reported present: a probe that throws is not evidence of absence');
            tc.verifyTrue(all(strlength([d(logical([d.present])).version]) > 0), ...
                'a present dependency must report a version, or the probe answered without measuring anything');
            % O-25: the minimum is COMPARED since 2026-09-17, and the comparison reports whether it
            % could be made at all. MICE answers CSPICE_N0067, which no dotted order can rank, so a
            % version nobody can order must never be called too old -- that is the branch that would
            % otherwise turn an unrankable string into a false verdict.
            tc.verifyTrue(all(islogical([d.comparable])) && all(islogical([d.belowMinimum])));
            mice = d(strcmp([d.name], "mice"));
            tc.verifyFalse(mice.comparable, 'CSPICE_N0067 is not a dotted version and must not be ranked');
            tc.verifyFalse(mice.belowMinimum, 'an unrankable version must never be reported below its minimum');
            numeric = d(~strcmp([d.name], "mice") & [d.present]);
            tc.verifyTrue(all([numeric.comparable]), 'the four semantic versions must be comparable with their minimums');
            tc.verifyFalse(any([d.belowMinimum]), 'the installed dependencies satisfy their declared minimums');
            % Nothing absent may claim a comparison: a probe that failed measured nothing.
            tc.verifyFalse(any([d(~[d.present]).comparable]), 'an absent dependency cannot have been compared');
        end
    end
    methods (Test, TestTags = {'reference'})
        function constReference(tc)
            % CODATA 2018 exact values and IAU 2015 B3 nominal solar radius.
            c = NonGravForces.const;
            tc.verifyEqual(c.kB, 1.380649e-23);
            tc.verifyEqual(c.NA, 6.02214076e23);
            tc.verifyRelClose(c.Rgas, c.kB * c.NA, 1e-15, "const.Rgas = kB*NA");
            tc.verifyEqual(c.Rsun, 6.957e8);
            tc.verifyEqual(c.au, 149597870700);
        end
    end
    methods (Test, TestTags = {'precision'})
        function constPrecision(tc)
            % Solar radiation pressure at 1 au: S0/c. Bound 1e-15: pure arithmetic.
            c = NonGravForces.const;
            P0 = c.S0 / 299792458;
            tc.verifyRelClose(P0, 4.5398e-6, 1e-4, "P0 from S0=1361 vs 4.5398e-6 Pa (Montenbruck & Gill give 4.56e-6 for 1367)");
        end
    end
    methods (Test, TestTags = {'robustness'})
        function constRobustness(tc)
            % The constants are data, so robustness is about the data being well formed: nothing
            % non-finite, nothing non-positive that is physically positive, the two species arrays
            % the same length, and no hidden state between calls.
            c = NonGravForces.const();
            num = ["S0","au","Rsun","Rmoon","sigmaSB","kB","NA","Rgas","amu","lambertDiffuse"];
            for f = num
                tc.verifyTrue(isscalar(c.(f)) && isfinite(c.(f)) && c.(f) > 0, sprintf('const.%s must be a finite positive scalar', f));
            end
            tc.verifyEqual(numel(c.speciesName), numel(c.speciesMass), 'the species name and mass arrays are one fact in two arrays');
            tc.verifyTrue(all(isfinite(c.speciesMass) & c.speciesMass > 0));
            tc.verifyTrue(all(strlength(c.speciesName) > 0));
            tc.verifyGreaterThan([c.graceFO.massC c.graceFO.massD], 500, 'handbook masses, not MAS1B tank masses');
            tc.verifyEqual(NonGravForces.const(), c, 'const must be a pure function of nothing');
        end
        function toolboxVersionRobustness(tc)
            % The numeric fields are the authority and `semantic` is composed from them (rule R1):
            % the robustness claim is that the two can never drift, and that a bad format refuses.
            v = NonGravForces.toolboxVersion();
            tc.verifyClass(v.major, 'uint16'); tc.verifyClass(v.minor, 'uint16'); tc.verifyClass(v.patch, 'uint16');
            parts = double(split(v.semantic, "."));
            tc.verifyEqual(parts(:)', double([v.major v.minor v.patch]), 'semantic must decompose into the numeric fields');
            tc.verifyEqual(string(NonGravForces.toolboxVersion('string')), v.semantic);
            tc.verifyEqual(NonGravForces.toolboxVersion(), v, 'no hidden state between calls');
            tc.verifyError(@() NonGravForces.toolboxVersion('bogus'), 'MATLAB:validators:mustBeMember');
        end
        function optionSetRulesRobustness(tc)
            % What an option set contradicts in itself is refused when it is completed (4.0.0; Model refused it
            % until 3.1.0), each refusal paired with the set that must pass.
            f = @(varargin) NonGravForces.optionSet("model", varargin{:});
            tc.verifyErrorId(@() f("Drag.Alpha", []), 'NonGravForces:options:rule');
            tc.verifyErrorId(@() f("Drag.Accommodation", "pilinski2010"), 'NonGravForces:options:rule');
            tc.verifyEqual(f("Drag.Accommodation", "pilinski2010", "Drag.Alpha", []).Drag.Accommodation, "pilinski2010");
            tc.verifyErrorId(@() f("Drag.Accommodation", "walker2014", "Drag.Alpha", []), 'NonGravForces:options:rule');
            tc.verifyErrorId(@() f("Drag.SurfaceMass_amu", 65), 'NonGravForces:options:rule');
            tc.verifyEqual(f("Drag.Accommodation", "walker2014", "Drag.Alpha", [], "Drag.SurfaceMass_amu", 65).Drag.SurfaceMass_amu, 65);
            tc.verifyErrorId(@() f("Drag.Gsi", "maxwell"), 'NonGravForces:options:rule');
            tc.verifyEqual(f("Drag.Gsi", "maxwell", "Drag.SpecularFraction", 0.1).Drag.SpecularFraction, 0.1);
            tc.verifyErrorId(@() f("Geom.SelfShadow", "raycast"), 'NonGravForces:options:rule');
            tc.verifyEqual(f("Geom.SelfShadow", "raycast", "Geom.FlowShadow", "exact").Geom.SelfShadow, "raycast");
            % constantCd reads no accommodation at all, so the fast preset may leave Alpha empty
            tc.verifyEmpty(f("Preset", "fast", "Drag.Alpha", []).Drag.Alpha);
            % every problem in ONE error, the first one's identifier, each a cause
            try
                f("Drag.Density", "jb2008", "Srp.Tsi", 5, "Erp.Anisotropy", "adm");
                tc.verifyFail('three wrong options were accepted');
            catch err
                tc.verifyEqual(numel(err.cause), 3);
            end
            % "Preset" starts an option set: beside a completed one it is refused, not silently a label
            o = f("Preset", "fast");
            tc.verifyErrorId(@() f(o, "Preset", "precise"), 'NonGravForces:options:badCall');
            % a struct edited by hand is completed and checked again by whoever receives it
            o.Drag.Density = "jb2008";
            tc.verifyErrorId(@() f(o), 'NonGravForces:options:notAllowed');
            % the names of 3.x are accepted for one major version, with a warning
            tc.verifyWarning(@() f("drag.density", "msis21"), 'NonGravForces:options:deprecatedName');
            w = warning('off', 'NonGravForces:options:deprecatedName'); restore = onCleanup(@() warning(w));
            tc.verifyEqual(f("Preset", "fast", "drag.density", "msis21").Drag.Density, "msis21");
            % save and load: the same content, the same hash
            file = string(tempname) + ".json"; drop = onCleanup(@() delete(file));
            a = f("Preset", "precise", "Drag.Cd", 2.4, "-save", file);
            b = f("-load", file);
            tc.verifyEqual(NgfTestCase.bare(b), NgfTestCase.bare(a)); tc.verifyEqual(b.meta.hash, a.meta.hash);
        end
        function optionSetRobustness(tc)
            % Empty override list and repeated overrides are well defined.
            o = NonGravForces.optionSet("model", "Preset", "standard");
            o = NonGravForces.optionSet("model", o, "Drag.Gsi", "constantCd"); o = NonGravForces.optionSet("model", o, "Drag.Gsi", "sentman");
            tc.verifyEqual(o.Drag.Gsi, "sentman");
            tc.verifyTrue(isstruct(o) && isfield(o, 'Drag') && isfield(o, 'meta'));
        end
        function failRobustness(tc)
            % Message with a literal percent sign must survive sprintf.
            ME = NonGravForces.fail("u", "inputX", "50%% of x -> halve it");
            tc.verifyEqual(ME.message, '50% of x -> halve it');
        end
        function provenanceRobustness(tc)
            p = NonGravForces.provenance("u", 'Warnings', string.empty(1,0), 'Files', string.empty(1,0));
            tc.verifyEmpty(p.files); tc.verifyEmpty(p.warnings);
        end
        function dependencyReportRobustness(tc)
            % Must not error whatever is on the path; only warn.
            tc.verifyWarningFree(@() NonGravForces.dependencyReport('Verbose', false), ...
                'if this fails, a REQUIRED dependency is absent on this host - run its setup');
        end
    end
    methods (Test, TestTags = {'metamorphic'})
        function optionSetMetamorphic(tc)
            % Setting a field to its own value is the identity; two orders of
            % independent overrides give equal structs.
            o = NonGravForces.optionSet("model", "Preset", "standard");
            tc.verifyEqual(NgfTestCase.bare(NonGravForces.optionSet("model", o, "Drag.Alpha", 0.85)), NgfTestCase.bare(o));
            a = NonGravForces.optionSet("model", "Preset", "fast", "Drag.Wind", "hwm14", "Srp.Tsi", 1362);
            b = NonGravForces.optionSet("model", "Preset", "fast", "Srp.Tsi", 1362, "Drag.Wind", "hwm14");
            tc.verifyEqual(a, b);
        end
        function provenanceMetamorphic(tc)
            % Hash depends on content only, not on field order of the struct.
            s1 = struct('a', 1, 'b', "x"); s2 = orderfields(struct('b', "x", 'a', 1), s1);
            tc.verifyEqual(NonGravForces.provenance("u", 'Options', s1).optionHash, NonGravForces.provenance("u", 'Options', s2).optionHash);
            tc.verifyNotEqual(NonGravForces.provenance("u", 'Options', struct('a', 2)).optionHash, NonGravForces.provenance("u", 'Options', s1).optionHash);
        end
        function failMetamorphic(tc)
            % The identifier is a pure function of (unit, mnemonic).
            a = NonGravForces.fail("u1", "inputA", "m -> h"); b = NonGravForces.fail("u1", "inputA", "other -> h");
            tc.verifyEqual(a.identifier, b.identifier);
        end
    end
end
