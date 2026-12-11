classdef tNgfPaths < NgfTestCase
%TNGFPATHS Rule 4 of the data convention (2.0.0): absolute paths, bare file names on the MATLAB path, the entry points.
%   docs/DATA_POOL.md section 1 and 6: a folder and a file a function writes are absolute paths
%   (NonGravForces.absolutePath); a file a function reads is an absolute path or a bare name that which()
%   finds on the MATLAB path, the current folder included (NonGravForces.filePath, the owner's amendment of
%   11-Dec-2026); every other name is refused under the calling unit's identifier, inputPathNotAbsolute.
%   The readers are checked on the committed excerpts: the bare name read from the current folder gives
%   the same result as the absolute path, and ./name, sub/name and a name found nowhere are refused.
%   The entry points refuse a tier or a folder they cannot take before they change anything.
% Created 2026-12-11 by Claude Opus 5.5 (Anthropic) for Matthias Weigelt (2.0.0, the unified setup).

    properties
        root
    end

    methods (TestClassSetup)
        function locate(tc)
            tc.root = string(fileparts(fileparts(mfilename('fullpath'))));
        end
    end

    % ===================================================================== contract
    methods (Test, TestTags = {'contract'})
        function absolutePathContract(tc)
            % absolute spellings pass unchanged; relative ones are refused under the CALLER's unit
            for p = ["C:\pool", "C:/pool", "\\server\share\pool", "/data/pool"]
                tc.verifyEqual(NonGravForces.absolutePath(p, "someUnit", "DataPool"), p);
            end
            for p = ["pool", "./pool", "..\pool", "C:pool", ""]
                tc.verifyErrorId(@() NonGravForces.absolutePath(p, "someUnit", "DataPool"), "NonGravForces:someUnit:inputPathNotAbsolute");
            end
            try
                NonGravForces.absolutePath("pool", "someUnit", "CacheDir");
                tc.verifyFail('a relative folder was accepted');
            catch err
                tc.verifyTrue(contains(err.message, "'CacheDir'") && contains(err.message, " -> "), err.message);
            end
        end
        function filePathContract(tc)
            % an absolute path is returned as given (existing or not); a bare name found by which() becomes
            % the full path which() names; every other relative name is refused
            abs = fullfile(tc.root, "data", "igrf", "igrf14coeffs.txt");
            tc.verifyEqual(NonGravForces.filePath(abs, "u", "file"), string(abs));
            tc.verifyEqual(NonGravForces.filePath("C:\absent\x.txt", "u", "file"), "C:\absent\x.txt", 'existence is the reader''s to check');
            tc.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(fullfile(tc.root, "data", "igrf")));
            tc.verifyEqual(NonGravForces.filePath("igrf14coeffs.txt", "u", "file"), string(abs), 'a bare name in the current folder');
            for p = ["./igrf14coeffs.txt", "igrf\igrf14coeffs.txt", "noSuchFile_tNgfPaths.txt", "", ".", "*.txt"]
                tc.verifyErrorId(@() NonGravForces.filePath(p, "u", "file"), "NonGravForces:u:inputPathNotAbsolute");
            end
        end
        function spaceWeatherBareNameContract(tc)
            % a reader of its own (io.spaceWeather): the bare name reads what the absolute path reads
            abs = fullfile(tc.root, "data", "spaceweather", "SW-All_2019-09_2020-03.csv");
            a = NonGravForces.io.spaceWeather(abs);
            tc.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(fileparts(abs)));
            b = NonGravForces.io.spaceWeather("SW-All_2019-09_2020-03.csv");
            e = referenceSystem.mjdToEpoch(58849.5, "UTC");
            tc.verifyEqual(b.query(e), a.query(e));
            tc.verifyErrorId(@() NonGravForces.io.spaceWeather("./SW-All_2019-09_2020-03.csv"), "NonGravForces:spaceWeather:inputPathNotAbsolute");
        end
        function igrfCoefficientsBareNameContract(tc)
            abs = fullfile(tc.root, "data", "igrf", "igrf14coeffs.txt");
            a = NonGravForces.io.igrfCoefficients(abs, 'Epoch', 2020.0);
            tc.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(fileparts(abs)));
            b = NonGravForces.io.igrfCoefficients("igrf14coeffs.txt", 'Epoch', 2020.0);
            tc.verifyEqual(b.g, a.g); tc.verifyEqual(b.h, a.h);
            tc.verifyErrorId(@() NonGravForces.io.igrfCoefficients("igrf/igrf14coeffs.txt"), "NonGravForces:igrfCoefficients:inputPathNotAbsolute");
        end
        function readACC1BBareNameContract(tc)
            % the Level-1B readers resolve through their shared loader, under each reader's own identifier
            abs = fullfile(tc.root, "data", "samples", "ACT1B_2020-01-01_C_04.txt");
            [ea, aa] = NonGravForces.io.readACC1B(abs);
            tc.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(fileparts(abs)));
            [eb, ab] = NonGravForces.io.readACC1B("ACT1B_2020-01-01_C_04.txt");
            tc.verifyEqual(eb, ea); tc.verifyEqual(ab, aa);
            tc.verifyErrorId(@() NonGravForces.io.readACC1B("./ACT1B_2020-01-01_C_04.txt"), "NonGravForces:readACC1B:inputPathNotAbsolute");
            tc.verifyErrorId(@() NonGravForces.io.readACC1B(abs, 'CacheDir', "cache"), "NonGravForces:readACC1B:inputPathNotAbsolute");
            tc.verifyErrorId(@() NonGravForces.io.readSCA1B("SCA1B_missing_tNgfPaths.txt"), "NonGravForces:readSCA1B:inputPathNotAbsolute");
        end
        function CalibrationPathsContract(tc)
            % save takes an absolute file only; load also a bare name on the path
            cal = NonGravForces.app.Calibration(struct('scale', eye(3), ...
                'bias', struct('basis', "constant", 't0', int64(0), 'knots', int64([]), 'coef', zeros(3, 1))));
            f = string(tempname) + ".mat";
            tc.addTeardown(@() delete(f));
            cal.save(f);
            tc.verifyEqual(NonGravForces.app.Calibration.load(f).scale, cal.scale);
            [d, n, x] = fileparts(f);
            tc.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(d));
            tc.verifyEqual(NonGravForces.app.Calibration.load(n + x).scale, cal.scale, 'a bare name in the current folder');
            tc.verifyErrorId(@() cal.save("cal.mat"), "NonGravForces:Calibration:inputPathNotAbsolute");
            tc.verifyErrorId(@() NonGravForces.app.Calibration.load("./cal.mat"), "NonGravForces:Calibration:inputPathNotAbsolute");
        end
        function runTestEntryPointContract(tc)
            % the test entry point refuses what it cannot take BEFORE it changes anything: a tier other than
            % fast or deep, a relative 'DependencyRoot' or 'DataPool'. The path is the same afterwards.
            before = path;
            tc.verifyErrorId(@() runTest_NonGravForces("medium"), "NonGravForces:runTest_NonGravForces:inputTier");
            tc.verifyErrorId(@() runTest_NonGravForces("fast", 'DependencyRoot', "siblings"), "NonGravForces:runTest_NonGravForces:inputPathNotAbsolute");
            tc.verifyErrorId(@() runTest_NonGravForces('DataPool', "pool"), "NonGravForces:runTest_NonGravForces:inputPathNotAbsolute");
            tc.verifyError(@() runTest_NonGravForces("fast", 'Tier', "all"), ?MException, 'the tiers of ciGate are gone');
            tc.verifyEqual(path, before, 'a refused call changed the path');
        end
    end

    % ===================================================================== robustness
    methods (Test, TestTags = {'robustness'})
        function absolutePathRobustness(tc)
            % char input, surrounding text the caller left in, and a drive letter alone
            tc.verifyEqual(NonGravForces.absolutePath('D:\x', "u", "p"), "D:\x");
            tc.verifyErrorId(@() NonGravForces.absolutePath("D:", "u", "p"), "NonGravForces:u:inputPathNotAbsolute");
            tc.verifyErrorId(@() NonGravForces.absolutePath(" C:\x", "u", "p"), "NonGravForces:u:inputPathNotAbsolute");
            tc.verifyError(@() NonGravForces.absolutePath(["C:\a" "C:\b"], "u", "p"), ?MException, 'one path per call');
        end
        function filePathRobustness(tc)
            % a bare name that which() resolves to a FOLDER (or to nothing) is refused; a name with a
            % wildcard or a home tilde is never passed to which()
            tc.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(tc.root));
            tc.verifyErrorId(@() NonGravForces.filePath("data", "u", "file"), "NonGravForces:u:inputPathNotAbsolute");
            tc.verifyErrorId(@() NonGravForces.filePath("~x.txt", "u", "file"), "NonGravForces:u:inputPathNotAbsolute");
            tc.verifyErrorId(@() NonGravForces.filePath("a?.txt", "u", "file"), "NonGravForces:u:inputPathNotAbsolute");
        end
    end

    % ===================================================================== vectorization
    methods (Test, TestTags = {'vectorization'})
        function filePathVectorization(tc)
            % a 1xN list is resolved element by element, the same as N calls, and one bad entry refuses all
            d = fullfile(tc.root, "data", "spaceweather");
            names = ["SW-All_2019-09_2020-03.csv" "dst2001.for.request"];
            tc.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(d));
            got = NonGravForces.filePath(names, "u", "files");
            tc.verifyEqual(got, [NonGravForces.filePath(names(1), "u", "files"), NonGravForces.filePath(names(2), "u", "files")]);
            tc.verifyEqual(got, string(fullfile(d, names)));
            tc.verifyErrorId(@() NonGravForces.filePath([names "./x"], "u", "files"), "NonGravForces:u:inputPathNotAbsolute");
        end
    end

    % ===================================================================== metamorphic
    methods (Test, TestTags = {'metamorphic'})
        function absolutePathMetamorphic(tc)
            % idempotent: the output of an accepted call is accepted again unchanged
            p = string(tempdir);
            tc.verifyEqual(NonGravForces.absolutePath(NonGravForces.absolutePath(p, "u", "p"), "u", "p"), p);
        end
        function filePathMetamorphic(tc)
            % idempotent, and independent of the current folder once resolved: the full path from one
            % folder is what the absolute spelling gives from any other
            d = fullfile(tc.root, "data", "igrf");
            tc.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(d));
            once = NonGravForces.filePath("igrf14coeffs.txt", "u", "file");
            tc.verifyEqual(NonGravForces.filePath(once, "u", "file"), once);
            tc.applyFixture(matlab.unittest.fixtures.CurrentFolderFixture(tempdir));
            tc.verifyEqual(NonGravForces.filePath(once, "u", "file"), once);
            tc.verifyErrorId(@() NonGravForces.filePath("igrf14coeffs.txt", "u", "file"), "NonGravForces:u:inputPathNotAbsolute", ...
                'out of the current folder and off the path, the bare name is found nowhere');
        end
    end
end
