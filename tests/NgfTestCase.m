classdef NgfTestCase < matlab.unittest.TestCase
%NGFTESTCASE Base class for NonGravForces tests: shared checks and the record store.
%
%   classdef tNgfSomething < NgfTestCase
%
%   Seven test categories are mandatory per public unit, expressed as method
%   tags and counted by auditTestCategories:
%     contract      shapes, rejection, error identifiers, option validation
%     reference     agreement with an authority outside this project
%     precision     a numerical claim with a tolerance justified in a comment
%     vectorization K epochs at once == the same epochs one at a time
%     robustness    NaN, gaps, empty input, flags: defined behaviour, no crash
%     metamorphic   a relation that must hold without a known answer
%     speed         a ratio or a budget, measured in this run on this host
%
%   Every bound that passes leaves its number in the record store
%   (verifyBoundAndRecord), so the run report carries what was measured.
%
% KEYWORDS test base class categories record
% Created 2026-08-27 by Claude Fable 5 (Anthropic).
    methods (TestMethodSetup)
        function hushExtrapolation(tc)
            %HUSHEXTRAPOLATION Silence O-42's extrapolation warning for every test by default.
            %   Most of this suite evaluates adsorption models at GRACE-FO densities on purpose,
            %   three orders below where those isotherms were fitted, so after the warn ruling of
            %   2026-09-17 they emitted about twenty-five copies of the very warning one test
            %   asserts. A run log full of an EXPECTED warning is exactly where an unexpected one
            %   hides, so it is off by default and `loud` turns it on where it is the subject.
            st = warning('off', 'NonGravForces:accommodation:outsideFit');
            tc.addTeardown(@() warning(st));
        end
    end

    methods
        function verifyScriptParses(tc, file)
            %VERIFYSCRIPTPARSES The fast stand-in of running a script (2026-12-10, CI_GUIDE D-27): the file
            % is valid MATLAB (mtree finds no syntax error) and every NonGravForces.* name it writes
            % resolves -- the longest prefix of two or more parts that is a function, class or package.
            % Running it is the deep tier's (tutorialRuns, demoRuns, benchmarkRunsAndKeepsItsShape).
            code = fileread(file);
            t = mtree(code);
            why = "";
            if string(t.root.kind) == "ERR", why = string(t.root.string); end
            tc.verifyEqual(why, "", file + " does not parse");
            for name = unique(string(regexp(code, 'NonGravForces(\.\w+)+', 'match')))
                parts = split(name, ".");
                found = false;
                for k = numel(parts):-1:2
                    p = strjoin(parts(1:k), ".");
                    if ~isempty(which(p)) || ~isempty(meta.class.fromName(p)) || ~isempty(meta.package.fromName(p))
                        found = true; break
                    end
                end
                tc.verifyTrue(found, file + " names " + name + ", which resolves to nothing");
            end
        end
        function verifyErrorId(tc, fcn, identifier)
            %VERIFYERRORID fcn() must throw exactly IDENTIFIER (and must throw).
            try
                fcn();
                tc.verifyFail(sprintf('expected error %s, nothing was thrown', identifier));
            catch ME
                where = "";
                for k = 1:min(3, numel(ME.stack))
                    where = where + sprintf(' <- %s:%d', ME.stack(k).name, ME.stack(k).line);
                end
                tc.verifyEqual(ME.identifier, char(identifier), ...
                    sprintf('wrong identifier: got %s, message: %s%s', ME.identifier, ME.message, where));
            end
        end
        function varargout = loud(~, fcn)
            %LOUD Evaluate fcn with the accommodation extrapolation warning ENABLED for this call.
            %   The suppression above is per test method, so the one test that asserts the warning
            %   turns it back on here, which also makes the intent visible at the assertion.
            %   RESTORED WHEN THIS FUNCTION RETURNS, not at teardown: with addTeardown the warning
            %   stayed on for the REST of the calling test, and the three later calls in that same
            %   method went on printing it -- the flood this helper exists to prevent, moved rather
            %   than removed (measured 2026-09-17: 25 warnings became 3, not 0).
            st = warning('on', 'NonGravForces:accommodation:outsideFit');
            restore = onCleanup(@() warning(st));                                 %#ok<NASGU>
            [varargout{1:nargout}] = fcn();
        end
        function rec = verifyBoundAndRecord(tc, name, measured, bound, units, note)
            %VERIFYBOUNDANDRECORD measured <= bound, and the number is recorded.
            arguments
                tc; name (1,1) string; measured (1,1) double; bound (1,1) double
                units (1,1) string = ""; note (1,1) string = ""
            end
            rec = struct('name', name, 'measured', measured, 'bound', bound, 'units', units, 'note', note, 'class', string(class(tc)));
            NgfTestCase.recordStore('add', rec);
            % A NaN measurement must never pass. MATLAB's max, min and sum omit NaN by default, so a
            % unit that returns one can reach here as a clean number; on 2026-09-08 exactly that hid a
            % NaN from geom.selfShadow behind a bound that read 0 (rule R4).
            if ~all(isfinite(measured))
                tc.verifyFail(sprintf('%s: the measurement is %s, not a number (%s). A NaN here usually means the unit under test returned one and an omitnan reduction hid it.', name, mat2str(measured), note));
                return
            end
            tc.verifyLessThanOrEqual(measured, bound, sprintf('%s: %.3e exceeds %.3e %s (%s)', name, measured, bound, units, note));
        end
        function verifyRelClose(tc, actual, expected, relTol, name)
            %VERIFYRELCLOSE relative closeness with an absolute floor at eps-level.
            arguments
                tc; actual double; expected double; relTol (1,1) double; name (1,1) string = "value"
            end
            scale = max(abs(expected(:)));
            if scale == 0, scale = 1; end
            err = max(abs(actual(:) - expected(:))) / scale;
            tc.verifyBoundAndRecord(name, err, relTol, "rel", "max |a-e| / max |e|");
        end
    end
    methods (Static)
        function out = recordStore(action, rec)
            persistent store
            if isempty(store), store = struct('name',{},'measured',{},'bound',{},'units',{},'note',{},'class',{}); end
            switch action
                case 'add',   store(end+1) = rec; out = [];
                case 'get',   out = store;
                case 'reset', store = struct('name',{},'measured',{},'bound',{},'units',{},'note',{},'class',{}); out = [];
            end
        end
        function o = standardUnscaled(varargin)
            %STANDARDUNSCALED The standard preset with Drag.DensityScale "none" and Thermal.Model "steadyState": what
            % "standard" was until 0.17.0. Since then the preset takes the combined observed density scale, which a Model
            % evaluates only with 'DensityScale' (Swarm files and CLS F30 of the day), and since 2026-10-31 the transient
            % walls, whose temperatures depend on the epochs of the call (a batch of one is not a batch of ten). A test
            % about something else -- geometry, radiation, the calibration, a refusal, a vectorisation -- states that it
            % runs unscaled and steady instead of carrying the data and the history.
            o = NonGravForces.optionSet("model", "Preset", "standard", "Drag.DensityScale", "none", "Thermal.Model", "steadyState", varargin{:});
        end
        function o = bare(o)
            %BARE An option struct without its stamps (.meta at every level): the VALUES, for comparing two
            %   option sets that were reached by different calls (the stamp records which options were defaults).
            if isfield(o, 'meta'), o = rmfield(o, 'meta'); end
            for f = string(fieldnames(o))'
                if isstruct(o.(f)), o.(f) = NgfTestCase.bare(o.(f)); end
            end
        end
        function args = setupOffline(varargin)
            %SETUPOFFLINE The arguments that keep setup_NonGravForces off the compiler and the user's saved
            %   state (pathdef.m), followed by varargin. Setup reaches no network since 1.0.0 and reads no
            %   preference since 2.0.0.
            args = [{'Verbose', false, 'Build', "never", 'Save', false}, varargin];
        end
        function p = modelPool()
            %MODELPOOL The pool whose ModelSources/ runTest_NonGravForces built the MEX gateways from, "" if none.
            %   The fast tier never sees DATAPOOL (2.0.0), but the gateways' currency and the models'
            %   own oracles (NRLMSISE-00's DOCUMENTATION, NRLMSIS 2.1's test tables) live beside the
            %   model SOURCES, which are code the licences keep out of this repository. The test entry
            %   point hands that folder to the tests explicitly (runNgfTests 'ModelPool', on the client
            %   and on every worker); nothing here reads an environment variable or a preference.
            p = string(getappdata(groot, 'NonGravForcesModelPool'));
            if isempty(p), p = ""; end
        end
        function setModelPool(p)
            %SETMODELPOOL Hand the tests the pool of the model sources (runNgfTests calls it; "" clears it).
            if strlength(string(p)) > 0
                setappdata(groot, 'NonGravForcesModelPool', char(p));
            elseif isappdata(groot, 'NonGravForcesModelPool')
                rmappdata(groot, 'NonGravForcesModelPool');
            end
        end
        function T = recordTable()
            s = NgfTestCase.recordStore('get');
            if isempty(s), T = table(); else, T = struct2table(s, 'AsArray', true); end
        end
    end
end
