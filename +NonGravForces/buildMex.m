function report = buildMex(options)
%BUILDMEX Compile the MEX gateways in mex/ into their package private folders, or report their state.
%
%   report = NonGravForces.buildMex                          % build every target
%   report = NonGravForces.buildMex('Check', true)            % report only, nothing compiled
%   report = NonGravForces.buildMex('Target', "kernel")       % one target, scalar report
%
%   The six places compiled code is sanctioned (HANDOVER C3, LP-C WP-C6, WP-C9, WP-C11 and DTM2020, Part I
%   2026-10-27), and no others:
%
%     nrlmsise00  the NRLMSISE-00 C source plus the marshalling gateway
%             mex/ngfMsisGateway.c, built into +env/private/msisGateway, where
%             NonGravForces.env.density can call it and nothing else can.
%
%             THE NRLMSISE-00 SOURCE IS NOT IN THIS REPOSITORY. Its package
%             carries no redistribution grant (THIRD_PARTY_NOTICES.md), so it is
%             obtained from its maintainer by the user (NonGravForces.dataCatalog
%             row nrlmsise00 names the URL and the pinned commit):
%
%                 git clone https://git.linta.de/~brodo/nrlmsise-00.git <pool>/ModelSources/nrlmsise00
%
%             Two places are searched here, in order: the 'MsisSource' option, then
%             <DataPool>/ModelSources/nrlmsise00 when 'DataPool' is given. If neither
%             holds the source this refuses with depMissing. A BUILD NEVER FETCHES AND
%             LOOKS NOTHING UP (2.0.0: no environment variable, no preference): the user
%             places the source, by hand or with NonGravForces.downloadData, and
%             setup_NonGravForces prints where.
%     nrlmsis21  the UNMODIFIED NRLMSIS 2.1 Fortran of NRL, a bind(C) shim of this
%             toolbox's own (mex/ngfMsis21Shim.F90) and the C gateway
%             mex/ngfMsis21Gateway.c, built into +env/private/msis21Gateway with the
%             model's parameter file msis21.parm and NRL's licence agreement copied
%             beside it (the agreement travels with every copy, 4c). The NRL package is
%             not redistributed either (Open Source Academic Research License):
%             the user places NRL's tarball nrlmsis2.1.tar.gz AS DOWNLOADED (its SHA-256 is
%             dataCatalog's pin) in <pool>/ModelSources/nrlmsis21, and this unit extracts it
%             into <pool>/cache/NonGravForces/ModelSources/nrlmsis21/nrlmsis2.1.tar.gz/ (once per
%             content of the archive, keyed on its SHA-256; into a folder of the call's own, renamed
%             into place, so two sessions may build at once; below tempdir when the pool is not
%             writable);
%             'Msis21Source' points elsewhere.
%             The Fortran is compiled with the gfortran of the MinGW-w64 support
%             package (the compiler MATLAB's mex uses for C), in double precision
%             (-cpp -DDBLE, which the package names as the setting that reproduces its
%             reference output exactly), and libgfortran is linked STATICALLY so the
%             binary needs no DLL from the compiler at run time.
%     hwm14   the UNMODIFIED HWM14 Fortran of NRL (Drob et al. 2015), a bind(C) shim
%             (mex/ngfHwm14Shim.F90) and the gateway mex/ngfHwm14Gateway.c, built into
%             +env/private/hwm14Gateway with the model's three data files beside it.
%             The user places the files as downloaded (dataCatalog's pins; gfortran.txt
%             stays in its Check/ folder) in <pool>/ModelSources/hwm14;
%             'Hwm14Source' points elsewhere. Same compiler and static
%             runtime as msis21; the model itself is single precision.
%     dtm2020 CNES's UNMODIFIED DTM2020 operational subroutines (F10.7, Kp) as SWAMI's MCM
%             repository ships them, a bind(C) shim (mex/ngfDtm2020Shim.F90) and the
%             gateway mex/ngfDtm2020Gateway.c, built into +env/private/dtm2020Gateway with
%             the coefficient file and CNES's licence beside it. Not redistributed (CNES:
%             academic, non-commercial use only, no modification): the user places the
%             files as downloaded (dataCatalog's pins; CNES's licence under its name LICENSE, copied
%             beside the binary as LICENSE_MCM_DTM.txt) in <pool>/ModelSources/dtm2020; 'Dtm2020Source'
%             points elsewhere. Same compiler and static runtime as msis21, compiled in
%             double precision (-fdefault-real-8), as CNES's benchmark program asks.
%     rhs     the WHOLE non-gravitational chain for one state in C (mex/ngfRhs.c),
%             built into +app/private/rhsGateway, where NonGravForces.app.DynamicsSource
%             can reach it and nothing else can. It links the kernel and NRLMSISE-00,
%             and NRLMSIS 2.1 and HWM14 WHEN THEIR SOURCES ARE ON DISK (3.1.0): both are
%             academic-only (NonGravForces.dataCatalog), so a build without one compiles
%             it away (NGF_RHS_NO_MSIS21, NGF_RHS_NO_HWM14), REPORTS it (.withoutModels,
%             .message), and the evaluator refuses drag.density msis21 / drag.wind hwm14
%             by name (NonGravForces:rhsGateway:depModelLeftOut); every other setup, the
%             standard preset among them, evaluates exactly as in the full build. It
%             compiles against gjToolbox's frozen
%             contract gj_native.h, which is NOT copied here: 'GjToolboxSource' or
%             the C folder of the gjToolbox on the MATLAB path is read (rule R1).
%             Without gjToolbox this target is REPORTED as unbuildable and the other
%             targets still build, because integrating is optional and computing forces
%             is not; asking for it by name refuses with depMissing instead.
%     kernel  the single-epoch kernel mex/ngfKernel.c and its gateway
%             mex/ngfKernelGateway.c (LP-6b, WP-17b), built into
%             +kernel/private/kernelGateway, where
%             NonGravForces.kernel.singleEpoch can call it and nothing else can.
%
%   A MODEL WHOSE SOURCE IS ABSENT IS SKIPPED, NOT FATAL, under Target "all" (2026-11-28):
%   a user places only the atmosphere and wind models whose licences they accept (each one's
%   licence is NonGravForces.dataCatalog's), so "all" builds every target whose sources are on disk and
%   REPORTS each one it skipped (.message names the absent model and where to place it; .built
%   false). The rhs target needs nrlmsise00 and is skipped without it; nrlmsis21 and hwm14 it links
%   when present and is built without otherwise (3.1.0; until 3.0.1 it was skipped when any of the
%   three was absent). Asking for a skipped target by name still refuses with depMissing. A skipped
%   gateway is not built, so a call that needs it refuses with its own named error
%   (NonGravForces:density:depMissing, NonGravForces:wind:depMissing,
%   NonGravForces:DynamicsSource:depMissing).
%
%   The binaries are platform-specific and are never committed; run this once
%   per machine and after every change to mex/.
%
%   COMPILER. MATLAB's selected C compiler is used. When none is selected but
%   the MinGW-w64 support package is installed, its location (MW_MINGW64_LOC,
%   %ProgramData%\MATLAB\SupportPackages\<release>\3P.instrset\mingw_w64.instrset,
%   the literal C:\ProgramData path when the variable is absent, or the support
%   package root) is placed in MW_MINGW64_LOC for this session and "mex -setup C"
%   is run, because a fresh MATLAB session forgets that variable (measured
%   2026-09-07, HANDOVER O-14). Without any compiler the function refuses with
%   depCompiler; so do the Fortran targets (nrlmsis21, hwm14, dtm2020) when the selected C
%   compiler has no gfortran beside it (a non-MinGW compiler).
%
%   THE MODEL SOURCES ARE READ AS DOWNLOADED (docs/DATA_POOL.md section 2, revision of 2026-12-01):
%   nothing is unpacked, renamed or moved by the user. Each file a target needs is FOUND BY NAME
%   anywhere below the model's folder (option, environment variable or <pool>/ModelSources/<id>), so a
%   download that kept the server's sub-folders (src/libswamif/, data/, Check/) and one that did not
%   are both read; an archive (.tar.gz, .tgz, .tar, .zip) in that folder is extracted into the pool's cache
%   first and searched too. A damaged archive refuses with dataArchive. No unpacked copy of 0.x is
%   looked for (mex/<id> is no longer searched).
%
%   STALENESS IS DECIDED BY CONTENT. A SHA-256 digest of the sources is written
%   beside the binary; 'Check' compares it with the sources on disk, so an
%   edited C file makes the binary report stale even though it still loads.
%
% NAME-VALUE ARGUMENTS
%   Name     Size  Type     Units  Description
%   ----     ----  ----     -----  -----------
%   Check    1x1   logical  -      true: report only (default false).
%   Target   1x1   string   -      "all" (default), "nrlmsise00", "nrlmsis21", "hwm14", "dtm2020", "rhs" or
%                                  "kernel" (the model targets are the model ids of NonGravForces.dataCatalog).
%                                  "all" returns one report per target, in that order.
%                                  (The aliases "msis" and "msis21" were removed in 2.0.0.)
%   MsisSource 1x1 string   -      Absolute path of the folder holding the NRLMSISE-00 C source (a git
%                                  clone). Default "": <DataPool>/ModelSources/nrlmsise00.
%   Msis21Source 1x1 string -      Absolute path of the folder holding the NRLMSIS 2.1 package, as the
%                                  tarball or its files. Default "": <DataPool>/ModelSources/nrlmsis21.
%   Hwm14Source 1x1 string  -      Absolute path of the folder holding the HWM14 files. Default "":
%                                  <DataPool>/ModelSources/hwm14.
%   Dtm2020Source 1x1 string -     Absolute path of the folder holding the DTM2020 files. Default "":
%                                  <DataPool>/ModelSources/dtm2020.
%   DataPool   1x1 string   -      Absolute path of the data pool whose ModelSources/ is searched for a
%                                  model named by no option, and whose cache/NonGravForces/ receives an
%                                  extracted archive. Default "": the pool is not searched (nothing is
%                                  looked up, 2.0.0: neither DATAPOOL, the preference nor NGF_*), and an
%                                  archive given through an option is extracted below tempdir.
%   GjToolboxSource 1x1 string -   Absolute path of the folder holding gj_native.h (odeSuite's mex).
%                                  Default "": the C folder of the gjToolbox on the MATLAB path.
%   OutputFolder 1x1 string -      Absolute path of a folder to build ONE named Target into instead of its
%                                  package private folder (3.1.0), with its data and digest; e.g. to try a
%                                  variant beside the gateway in use, which a running MATLAB (a parallel
%                                  pool's workers included) keeps open. Default "": the package's folder.
%   (The deprecated alias 'Pool' and the variables NGF_NRLMSISE00, NGF_NRLMSIS21, NGF_HWM14,
%   NGF_DTM2020 and NGF_GJTOOLBOX were removed in 2.0.0.)
%
% OUTPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   report   1xT   struct  -      One element per target (T = 1 for a named
%                                 Target, 6 for "all"), each with
%                                 .target (string: the target's name, "nrlmsise00" also when
%                                 asked for by its alias), .file (string),
%                                 .present (logical),
%                                 .upToDate (logical: present and digest
%                                 matches the sources), .sourceDigest (string,
%                                 SHA-256 of the sources), .binaryDigest
%                                 (string recorded at build time, "" if none),
%                                 .compiler (string, "" when not built now),
%                                 .built (logical: compiled in this call),
%                                 .sources (1xN string),
%                                 .sourcesPresent (logical: every source file
%                                 exists; false is a REPORT under 'Check' and an
%                                 error otherwise),
%                                 .message (string, "" when there is nothing to say;
%                                 otherwise why the target was skipped or cannot be
%                                 built: the absent model source and where to place it;
%                                 or, for rhs, which models it is built without),
%                                 .withoutModels (1xN string: the optional models the target
%                                 is, or would be, built without; rhs only, "nrlmsis21" and/or
%                                 "hwm14"; empty for a full build and every other target),
%                                 .sourceDir (string, the folder holding the model's
%                                 first file -- for nrlmsis21 from the pool, the cache
%                                 folder of the extracted tarball -- or, when it is
%                                 absent, where it was looked for; gjToolbox's C folder for rhs; "" for
%                                 the kernel, which has none, and for an unbuildable rhs).
%                                 The digest covers whatever source was actually
%                                 used, so a different NRLMSISE-00 release marks
%                                 the binary stale and forces a rebuild -- which
%                                 is the mechanism that makes tracking upstream
%                                 safe rather than merely convenient.
%
% ACCURACY
%   Not applicable: a build step. Staleness is decided by a SHA-256 over the source
%   bytes (C, Fortran and data files), so any change to them reports the binary stale.
%
% ERRORS
%   NonGravForces:buildMex:depCompiler   no C compiler selected and no MinGW-w64
%                                        support package found; or no gfortran beside
%                                        the selected compiler (nrlmsis21, hwm14, dtm2020), or it
%                                        does not run, or its static runtime is missing, or
%                                        mex -setup C did not select the MinGW-w64 found
%   NonGravForces:buildMex:depCompilerRefused  gfortran refused a file (its output is in the message).
%                                        Changed 1.1.0: the identifier was buildMex:numericBuild.
%   NonGravForces:buildMex:depMissing    a named Target's NRLMSISE-00, NRLMSIS 2.1, HWM14 or DTM2020 source
%                                        is absent (Target "all" skips and reports it instead), or Target
%                                        "rhs" without gjToolbox or its gj_native.h
%   NonGravForces:buildMex:dataMissing   a source file of mex/ is missing
%   NonGravForces:buildMex:dataUnreadable a source file exists but cannot be opened for reading
%   NonGravForces:buildMex:dataArchive   an archive in a model's folder cannot be opened, or its cache folder
%                                        holds another version's extraction that is in use (the message names it)
%   NonGravForces:buildMex:dataAmbiguous a model file is found in two or more copies with different bytes
%                                        below the model's folder and its archives' extraction (e.g. a stale
%                                        unpacked folder beside a newer archive); the message names them
%   NonGravForces:buildMex:inputPathNotAbsolute  a source option, 'DataPool' or 'OutputFolder' is not an absolute path
%   NonGravForces:buildMex:inputOutputFolder     'OutputFolder' with Target "all"
%   MATLAB:mex:*                         compiler errors propagate unwrapped
%
% REFERENCES
%   HANDOVER C3, LP-C WP-C6/C9/C11, O-14 (MinGW location), O-34 (NRLMSISE-00 not vendored);
%   THIRD_PARTY_NOTICES.md.
%
% EXAMPLE
%   r = NonGravForces.buildMex('Check', true); [r.target; r.upToDate]
%
% See also NonGravForces.env.density, NonGravForces.kernel.singleEpoch, setup_NonGravForces.
%
% KEYWORDS mex build compiler nrlmsise nrlmsis dtm2020 gfortran kernel
% Created 2026-09-07 by Claude Fable 5.1 (Anthropic); second target 2026-09-08, msis21 2026-09-15 by Claude Opus 5 (Anthropic); dtm2020 2026-10-27 by Claude (Anthropic); an absent model skipped under "all" 2026-11-28; <pool>/ModelSources searched (1.0.0) 2026-11-30 by Claude Opus 5.5 (Anthropic); the model sources read as downloaded, the NRLMSIS 2.1 tarball extracted into the cache, 2026-12-01; 2.0.0 (unified setup, deprecated names removed) 2026-12-11 by Claude Opus 5.5 (Anthropic); 3.1.0 (rhs without the academic models, OutputFolder) 2026-12-16 by Claude Opus 5.5 (Anthropic).
arguments
    options.Check (1,1) logical = false
    options.Target (1,1) string {mustBeMember(options.Target, ["all","nrlmsise00","nrlmsis21","hwm14","dtm2020","rhs","kernel"])} = "all"
    options.MsisSource (1,1) string = ""
    options.Msis21Source (1,1) string = ""
    options.Hwm14Source (1,1) string = ""
    options.Dtm2020Source (1,1) string = ""
    options.GjToolboxSource (1,1) string = ""
    options.DataPool (1,1) string = ""
    options.OutputFolder (1,1) string = ""
end
unit = "buildMex";
for name = ["MsisSource" "Msis21Source" "Hwm14Source" "Dtm2020Source" "GjToolboxSource" "DataPool" "OutputFolder"]
    if strlength(options.(name)) > 0
        NonGravForces.absolutePath(options.(name), unit, name);
    end
end
pkgRoot = fileparts(mfilename('fullpath'));                 % +NonGravForces
root = fileparts(pkgRoot);
mexDir = fullfile(root, 'mex');
% The pool is consulted only for a model named by no option; without 'DataPool' the model is then
% absent (nothing is looked up, 2.0.0). An archive found is extracted into the pool's cache.
pool = options.DataPool;
msis21Names = ["msis_constants" "msis_utils" "msis_init" "msis_gfn" "msis_tfn" "msis_dfn" "msis_calc"] + ".F90";
msis = localModel(options.MsisSource, pool, 'nrlmsise00', ...
    ["nrlmsise-00.c" "nrlmsise-00_data.c" "nrlmsise-00.h"], unit);
msis21 = localModel(options.Msis21Source, pool, 'nrlmsis21', ...
    ["msis_calc.F90" msis21Names "msis21.parm" "nrlmsis2.1_license..txt"], unit);
hwm14 = localModel(options.Hwm14Source, pool, 'hwm14', ...
    ["hwm14.f90" "hwm123114.bin" "dwm07b104i.dat" "gd2qd.dat"], unit);
dtm2020 = localModel(options.Dtm2020Source, pool, 'dtm2020', ...
    ["dtm2020_F107_Kp-subr_MCM.f90" "DTM_2020_F107_Kp.dat" "LICENSE"], unit);
msisInc = string(fileparts(msis.file("nrlmsise-00.h")));
gjDir = localGjDir(options.GjToolboxSource);
hwm14Fortran = [hwm14.file("hwm14.f90"), string(fullfile(mexDir, 'ngfHwm14Shim.F90'))];
% NRL's compile order: each file uses the modules of the files before it (readme.txt).
msis21Fortran = msis21.file(msis21Names);
% CNES's subroutine file first (the shim calls its external procedures), then the shim.
dtm2020Fortran = [dtm2020.file("dtm2020_F107_Kp-subr_MCM.f90"), string(fullfile(mexDir, 'ngfDtm2020Shim.F90'))];
% One row per target: everything that differs between them lives here and
% nothing below branches on the name (rule R1 applied to the build recipe).
% fortran: compiled first, in order, with fflags, and linked into the gateway; data: copied beside the binary.
% 3.1.0: rhs links NRLMSISE-00 always and NRLMSIS 2.1 and HWM14 only when their sources are on disk (both
% academic-only, so a user may not hold them); a model left out is compiled away by NGF_RHS_NO_<model> (defines)
% and refused by name at 'create' (rhsGateway:depModelLeftOut), never replaced. The source list differs by
% variant, so the digest does too: a core build is stale the moment the sources appear, and is rebuilt full.
msis21Here = all(isfile(values(msis21.file)));
hwm14Here = all(isfile(values(hwm14.file)));
rhsFortran = strings(1, 0); rhsDefines = strings(1, 0); rhsWithout = strings(1, 0); rhsHwmLoad = strings(1, 0);
if msis21Here
    rhsFortran = [msis21Fortran, string(fullfile(mexDir, 'ngfMsis21Shim.F90'))];
else
    rhsDefines(end+1) = "-DNGF_RHS_NO_MSIS21"; rhsWithout(end+1) = "nrlmsis21";
end
if hwm14Here
    rhsFortran = [rhsFortran, hwm14Fortran];
    rhsHwmLoad = string(fullfile(mexDir, 'ngfHwm14Load.c'));      % calls the HWM14 shim: linked only with it
else
    rhsDefines(end+1) = "-DNGF_RHS_NO_HWM14"; rhsWithout(end+1) = "hwm14";
end
rhsFflags = "";
if ~isempty(rhsFortran), rhsFflags = "-DDBLE"; end
% fflags: -DDBLE selects NRLMSIS 2.1's double-precision kind (rp); DTM2020 has no kind parameter, and
% CNES's benchmark program asks for a double-precision compile, which is -fdefault-real-8.
% Both take part in the digest, the parameter file included: other coefficients are another model.
targets = struct( ...
    'name',    {"nrlmsise00", "nrlmsis21", "hwm14", "dtm2020", "rhs", "kernel"}, ...
    'output',  {'msisGateway', 'msis21Gateway', 'hwm14Gateway', 'dtm2020Gateway', 'rhsGateway', 'kernelGateway'}, ...
    'outDir',  {fullfile(pkgRoot, '+env', 'private'), fullfile(pkgRoot, '+env', 'private'), fullfile(pkgRoot, '+env', 'private'), ...
                fullfile(pkgRoot, '+env', 'private'), fullfile(pkgRoot, '+app', 'private'), fullfile(pkgRoot, '+kernel', 'private')}, ...
    'include', {msisInc, string(mexDir), string(mexDir), string(mexDir), [string(mexDir), msisInc, gjDir], string(mexDir)}, ...
    'sourceDir', {msis.dir, msis21.dir, hwm14.dir, dtm2020.dir, gjDir, ""}, ...
    'models',  {"nrlmsise00", "nrlmsis21", "hwm14", "dtm2020", "nrlmsise00", strings(1, 0)}, ...
    'modelDirs', {msis.root, msis21.root, hwm14.root, dtm2020.root, msis.root, strings(1, 0)}, ...
    'without', {strings(1, 0), strings(1, 0), strings(1, 0), strings(1, 0), rhsWithout, strings(1, 0)}, ...
    'defines', {strings(1, 0), strings(1, 0), strings(1, 0), strings(1, 0), rhsDefines, strings(1, 0)}, ...
    'fortran', {strings(1, 0), [msis21Fortran, string(fullfile(mexDir, 'ngfMsis21Shim.F90'))], hwm14Fortran, dtm2020Fortran, ...
                rhsFortran, strings(1, 0)}, ...
    'fflags',  {"", "-DDBLE", "-DDBLE", "-fdefault-real-8", rhsFflags, ""}, ...
    'data',    {strings(1, 0), [msis21.file("msis21.parm") msis21.file("nrlmsis2.1_license..txt")], ...
                [hwm14.file("hwm123114.bin") hwm14.file("dwm07b104i.dat") hwm14.file("gd2qd.dat")], ...
                [dtm2020.file("DTM_2020_F107_Kp.dat") dtm2020.file("LICENSE")], strings(1, 0), strings(1, 0)}, ...
    'dataAs',  {strings(1, 0), ["msis21.parm" "nrlmsis2.1_license..txt"], ["hwm123114.bin" "dwm07b104i.dat" "gd2qd.dat"], ...
                ["DTM_2020_F107_Kp.dat" "LICENSE_MCM_DTM.txt"], strings(1, 0), strings(1, 0)}, ...
    'sources', {[string(fullfile(mexDir, 'ngfMsisGateway.c')), msis.file("nrlmsise-00.c"), ...
                 msis.file("nrlmsise-00_data.c"), msis.file("nrlmsise-00.h")], ...
                string(fullfile(mexDir, 'ngfMsis21Gateway.c')), ...
                string({fullfile(mexDir, 'ngfHwm14Gateway.c'), fullfile(mexDir, 'ngfHwm14Load.c')}), ...
                string(fullfile(mexDir, 'ngfDtm2020Gateway.c')), ...
                [string({fullfile(mexDir, 'ngfRhsGateway.c'), fullfile(mexDir, 'ngfRhs.c'), fullfile(mexDir, 'ngfKernel.c')}), ...
                 rhsHwmLoad, string({char(msis.file("nrlmsise-00.c")), ...
                        char(msis.file("nrlmsise-00_data.c")), fullfile(mexDir, 'ngfRhs.h'), ...
                        fullfile(mexDir, 'ngfKernel.h'), char(fullfile(gjDir, 'gj_native.h'))})], ...
                string({fullfile(mexDir, 'ngfKernelGateway.c'), ...
                        fullfile(mexDir, 'ngfKernel.c'), ...
                        fullfile(mexDir, 'ngfKernel.h')})});
if options.Target ~= "all"
    targets = targets([targets.name] == options.Target);
end
if strlength(options.OutputFolder) > 0
    if options.Target == "all"
        NonGravForces.fail(unit, "inputOutputFolder", "'OutputFolder' takes one named target, not ""all"" (each target's data and digest would mix in one folder) -> pass 'Target' as well");
    end
    targets.outDir = char(options.OutputFolder);
end
cc = [];
report = repmat(struct('target', "", 'file', "", 'sources', {strings(1, 0)}, 'sourceDigest', "", ...
                       'built', false, 'compiler', "", 'sourcesPresent', false, 'sourceDir', "", ...
                       'present', false, 'binaryDigest', "", 'upToDate', false, 'message', "", ...
                       'withoutModels', strings(1, 0)), 1, numel(targets));
for t = 1:numel(targets)
    tg = targets(t);
    if tg.name == "rhs" && strlength(gjDir) == 0
        % Integrating is optional and computing forces is not: without gjToolbox's contract header
        % this target is REPORTED, and "all" builds the rest (asking for it by name refuses here).
        if options.Target == "rhs"
            localRefuseRhs(unit);
        end
        report(t) = localSkipped(tg, strings(1, 0), "", "skipped: gjToolbox's gj_native.h was not found -> " + ...
            "run setup_odeSuite, or point 'GjToolboxSource' at odeSuite's mex folder");
        continue
    end
    allFiles = [tg.sources, tg.fortran, tg.data];
    missing = allFiles(~isfile(allFiles));
    message = "";
    % Which MODEL sources are absent (a model the user has not placed).
    absent = tg.models(arrayfun(@(d) any(startsWith(missing, d + filesep)), tg.modelDirs));
    if ~isempty(absent)
        hints = arrayfun(@localSourceHint, absent);
        message = "skipped: the source of " + strjoin(absent, ", ") + " is absent -> place it in " + ...
            "<pool>/ModelSources/<id> as setup_NonGravForces prints (NonGravForces.dataCatalog) or with " + ...
            "NonGravForces.downloadData(""<id>"", DataPool=<pool>), and pass 'DataPool', or point " + ...
            strjoin(hints, "; ") + " at a copy; until then a call that needs the model refuses";
        if options.Target == "all" && ~options.Check
            % Skipped and REPORTED: the user chose the models (the sources placed), and the
            % other targets still build. runTest_NonGravForces, which needs every target, turns the report red.
            report(t) = localSkipped(tg, allFiles, tg.sourceDir, message);
            continue
        end
    end
    if ~isempty(missing) && ~options.Check
        localRefuseMissing(unit, tg, absent, missing);
    end
    if isempty(absent) && ~isempty(tg.without)
        % 3.1.0: a reduced rhs build, REPORTED (the user chose which licences to accept; nothing is degraded:
        % the evaluator refuses the left-out models by name)
        message = "built without " + strjoin(tg.without, ", ") + " (source absent): the native evaluator refuses " + ...
            strjoin(arrayfun(@localOptionOf, tg.without), " and ") + " -> place " + strjoin(tg.without, ", ") + ...
            " in <pool>/ModelSources/<id> (NonGravForces.downloadData(""<id>"", DataPool=<pool>, AcceptLicences=""<id>""): " + ...
            "academic licences) and run NonGravForces.buildMex('DataPool', <pool>) again to link them";
    end
    rep = struct('target', tg.name, 'file', localBinaryFile(tg), 'sources', {allFiles}, 'sourceDigest', "", ...
        'built', false, 'compiler', "", 'sourcesPresent', isempty(missing), 'sourceDir', tg.sourceDir, 'message', message, ...
        'withoutModels', tg.without);
    if rep.sourcesPresent
        rep.sourceDigest = localDigest(allFiles, unit);
    end                                  % else "": nothing to digest, and "" can match no recorded digest
    if options.Check
        report(t) = localState(rep, localDigestFile(tg));
        continue
    end
    if isempty(cc)
        cc = localCompiler(unit);                            % selected once for the whole call
    end
    report(t) = localBuildTarget(unit, tg, rep, cc);
end
end

function f = localBinaryFile(tg)
%LOCALBINARYFILE The gateway a target builds: <outDir>/<output>.<mexext>.
f = string(fullfile(tg.outDir, string(tg.output) + "." + mexext));
end

function f = localDigestFile(tg)
%LOCALDIGESTFILE The SHA-256 of the sources a gateway was built from, beside the binary.
f = fullfile(tg.outDir, [tg.output '.digest.txt']);
end

function out = localSkipped(tg, sources, sourceDir, message)
%LOCALSKIPPED The report of a target that is not built in this call and why (message).
rep = struct('target', tg.name, 'file', localBinaryFile(tg), 'sources', {sources}, 'sourceDigest', "", ...
    'built', false, 'compiler', "", 'sourcesPresent', false, 'sourceDir', sourceDir, 'message', message, ...
    'withoutModels', tg.without);
out = localState(rep, localDigestFile(tg));
end

function localRefuseRhs(unit)
%LOCALREFUSERHS Target "rhs" asked for by name without gj_native.h: say which of the two causes it is, MEASURED
%   (gjToolbox absent, or present with no header beside it).
if strlength(string(which('gjToolbox.DynamicsSource'))) == 0
    NonGravForces.fail(unit, "depMissing", ...
        "the rhs target compiles against gjToolbox's gj_native.h and gjToolbox is not on the path -> run setup_odeSuite, or point 'GjToolboxSource' at odeSuite's mex folder");
end
NonGravForces.fail(unit, "depMissing", ...
    "gjToolbox is on the path (%s) but no gj_native.h was found beside it -> point 'GjToolboxSource' at odeSuite's mex folder", ...
    which('gjToolbox.DynamicsSource'));
end

function localRefuseMissing(unit, tg, absent, missing)
%LOCALREFUSEMISSING A build without its sources: a model the user has not placed, else a file of mex/.
%   (Under 'Check' a missing source is REPORTED instead: "report its state" is what Check is for.)
if ~isempty(absent)
    NonGravForces.fail(unit, "depMissing", ...
        "the third-party source of target %s is not on disk (absent: %s; missing: %s) -> it is not redistributed with this toolbox (THIRD_PARTY_NOTICES.md). Place %s in <pool>/ModelSources/<id> as setup_NonGravForces prints (NonGravForces.dataCatalog) and pass 'DataPool', or run NonGravForces.downloadData(""<id>"", DataPool=<pool>); or point %s at an existing copy", ...
        tg.name, strjoin(absent, ", "), strjoin(missing, ", "), strjoin(absent, ", "), strjoin(arrayfun(@localSourceHint, absent), "; "));
end
if strlength(tg.sourceDir) > 0 && any(startsWith(missing, tg.sourceDir))
    NonGravForces.fail(unit, "depMissing", ...
        "the third-party source of target %s is not at %s (missing: %s) -> it is not redistributed with this toolbox (THIRD_PARTY_NOTICES.md). Place it in <pool>/ModelSources/<id> as setup_NonGravForces prints (NonGravForces.dataCatalog) and pass 'DataPool', or run NonGravForces.downloadData(""<id>"", DataPool=<pool>); or point %s at an existing copy", ...
        tg.name, tg.sourceDir, strjoin(missing, ", "), localSourceHint(tg.name));
end
NonGravForces.fail(unit, "dataMissing", "source file(s) missing: %s -> restore the mex/ folder from the repository", strjoin(missing, ", "));
end

function out = localBuildTarget(unit, tg, rep, cc)
%LOCALBUILDTARGET Compile one target (its Fortran first), copy its data beside the binary, write the digest.
rep.compiler = string(cc(1).Name) + " " + string(cc(1).Version);
if ~isfolder(tg.outDir), mkdir(tg.outDir); end
csrc = cellstr(tg.sources(endsWith(tg.sources, ".c")));   % headers are dependencies, not mex arguments
extra = {};
if ~isempty(tg.fortran)
    objDir = tempname;
    mkdir(objDir);
    cleanObj = onCleanup(@() rmdir(objDir, 's'));
    extra = localFortran(unit, cc, tg.name, tg.fortran, tg.fflags, objDir);
end
inc = cellfun(@(d) ['-I' char(d)], cellstr(tg.include), 'UniformOutput', false);
args = [{'-silent', '-O', '-DNDEBUG'}, cellstr(tg.defines), inc, {'-outdir', char(tg.outDir), '-output', tg.output}, csrc, extra];
mex(args{:});
for k = 1:numel(tg.data)
    % beside the binary under the name its gateway and notices use (CNES's LICENSE as LICENSE_MCM_DTM.txt)
    copyfile(tg.data(k), fullfile(tg.outDir, tg.dataAs(k)), 'f');   % 'f': NRL ships the parameter file read-only
end
clear cleanObj
digestFile = localDigestFile(tg);
writelines(rep.sourceDigest, digestFile);
rep.built = true;
out = localState(rep, digestFile);
end

function m = localModel(override, pool, id, names, unit)
%LOCALMODEL A model's files, found by name below its folder AS DOWNLOADED: the option, else <pool>/ModelSources/<id>.
% Resolution order is fixed and reported, so a machine with two copies cannot be surprised by
% which one was compiled: buildMex puts the answer in report.sourceDir. Below the folder every file
% is searched by name (the server's sub-folders may or may not have been kept), and every archive in
% the folder itself is extracted into the pool's cache (poolExtract) and searched as well. A file
% found more than once is ONE file when every copy has the same bytes (taken from the shallowest
% folder, then by path); copies that differ refuse with dataAmbiguous naming them (2026-12-05, S-07:
% "the shallowest wins" picked a stale unpacked folder over the newer archive's extraction, since the
% product folder is shallower than the cache, without a word). Like dataArchive, this is raised for
% every target, because every model is resolved on every call. An absent file is reported at
% <root>/<name>, which exists nowhere, so the caller sees it missing below the model's root.
%   m.root  the model's folder;  m.dir  the folder of names(1) (else root);  m.file(name)  its path.
if strlength(override) > 0
    root = string(override);
elseif strlength(pool) > 0
    root = string(fullfile(pool, 'ModelSources', id));
else
    root = string(fullfile('<pool>', 'ModelSources', id));
end
names = unique(names, 'stable');                 % the first name is also the marker of m.dir
where = root;
if isfolder(root)
    % every archive kind poolExtract opens (a plain .tar was skipped until 2026-12-05, so a model placed
    % as one read as absent)
    a = [dir(fullfile(root, '*.tar.gz')); dir(fullfile(root, '*.tgz')); dir(fullfile(root, '*.tar')); dir(fullfile(root, '*.zip'))];
    a = a(~[a.isdir]);
    for k = 1:numel(a)
        where(end+1) = poolExtract(fullfile(a(k).folder, a(k).name), pool, unit); %#ok<AGROW>
    end
end
paths = strings(1, numel(names));
for k = 1:numel(names)
    hits = strings(0, 1);
    for w = where(isfolder(where))
        d = dir(fullfile(w, '**', names(k)));
        d = d(~[d.isdir]);
        for j = 1:numel(d)
            hits(end+1, 1) = string(fullfile(d(j).folder, d(j).name)); %#ok<AGROW>
        end
    end
    if isempty(hits)
        paths(k) = string(fullfile(root, names(k)));
        continue
    end
    depth = arrayfun(@(h) count(h, filesep), hits);
    [~, o] = sortrows(table(depth, hits));        % shallowest first, then by path: deterministic
    hits = hits(o);
    differ = strings(0, 1);
    if numel(hits) > 1                            % read only when there is something to compare
        first = localBytes(hits(1), unit);
        differ = hits(arrayfun(@(h) ~isequal(localBytes(h, unit), first), hits));
    end
    if ~isempty(differ)
        % Two copies with different bytes: which one is meant cannot be decided here, and the
        % shallowest-wins rule of 2026-12-01 picked a stale unpacked folder over the newer archive's
        % extraction (the product folder is shallower than the cache) without a word (S-07).
        NonGravForces.fail(unit, "dataAmbiguous", ...
            "%s of model %s is found in %d copies that differ (%s) -> keep one copy below %s (the archive as downloaded, or its files), and delete the others", ...
            names(k), id, numel(differ) + 1, strjoin([hits(1); differ], ", "), root);
    end
    paths(k) = hits(1);                           % identical copies are one file
end
m.root = root;
m.file = dictionary(names, paths);
if isfile(paths(1))
    m.dir = string(fileparts(paths(1)));
else
    m.dir = root;
end
end

function b = localBytes(file, unit)
%LOCALBYTES A file's bytes (the duplicate check of localModel); refuses BEFORE registering fclose on a bad id.
fid = localOpen(file, unit);
closer = onCleanup(@() fclose(fid));
b = fread(fid, Inf, '*uint8');
end

function fid = localOpen(file, unit)
%LOCALOPEN fopen for reading, or dataUnreadable naming the file and the system's reason.
[fid, why] = fopen(file, 'r');
if fid < 0
    NonGravForces.fail(unit, "dataUnreadable", "cannot open %s (%s) -> check that the file is readable", file, why);
end
end

function d = localGjDir(override)
%LOCALGJDIR odeSuite's C folder, which owns gj_native.h: the option, else the gjToolbox on the
% path. "" when there is none.
%   The two layouts this walks: since odeSuite 0.14.2 (the common repository layout)
%   <odeSuite>/+gjToolbox/DynamicsSource.m with the header in <odeSuite>/mex; up to 0.14.1
%   <odeSuite>/toolbox/+gjToolbox/DynamicsSource.m with it in <odeSuite>/csrc. Both are
%   accepted because the dependency table admits both odeSuite versions; the first folder
%   that holds gj_native.h wins. A stray '..' here sent the search to the PARENT of odeSuite
%   until 2026-09-16, and every run on this host had set NGF_GJTOOLBOX (read until 2.0.0), so
%   the branch CI actually depends on was never once exercised (LP-C).
d = "";
if strlength(override) > 0
    d = override;
else
    w = string(which('gjToolbox.DynamicsSource'));
    if strlength(w) > 0
        pkg = fileparts(w);                                  % .../+gjToolbox
        for c = [string(fullfile(fileparts(pkg), 'mex')), ...            % 0.14.2 on
                 string(fullfile(fileparts(fileparts(pkg)), 'csrc'))]   % up to 0.14.1
            if isfile(fullfile(c, 'gj_native.h'))
                d = c;
                break
            end
        end
    end
end
if strlength(d) > 0 && ~isfile(fullfile(d, 'gj_native.h'))
    d = "";
end
end

function o = localOptionOf(model)
%LOCALOPTIONOF The Model option that asks the rhs target for an optional model (3.1.0).
if model == "nrlmsis21"
    o = "drag.density msis21";
else
    o = "drag.wind hwm14";
end
end

function h = localSourceHint(name)
%LOCALSOURCEHINT The option that relocates a target's (or model's) third-party source.
if name == "nrlmsis21"
    h = "'Msis21Source'";
elseif name == "hwm14"
    h = "'Hwm14Source'";
elseif name == "dtm2020"
    h = "'Dtm2020Source'";
else
    h = "'MsisSource'";
end
end

function objs = localFortran(unit, cc, name, files, fflags, objDir)
%LOCALFORTRAN Compile Fortran files in the given order with the gfortran beside the selected C compiler.
% Returns the mex arguments that link them: the objects, then the static runtime archives. The
% compiler's bin folder is put in front of PATH for the call only, because gfortran runs the
% assembler and linker it finds there.
root = string(cc(1).Location);
gf = fullfile(root, 'bin', 'gfortran.exe');
if ~isfile(gf)
    NonGravForces.fail(unit, "depCompiler", "the %s target needs gfortran beside the selected C compiler and there is none at %s -> select the MinGW-w64 C compiler (mex -setup C) or install its support package", name, gf);
end
[st, ver] = system(sprintf('"%s" -dumpversion', gf));
if st ~= 0
    NonGravForces.fail(unit, "depCompiler", "gfortran at %s does not run: %s -> repair the MinGW-w64 support package", gf, strtrim(ver));
end
libDir = fullfile(root, 'lib', 'gcc', 'x86_64-w64-mingw32', strtrim(ver));
archives = fullfile(libDir, ["libgfortran.a" "libquadmath.a"]);
if ~all(isfile(archives))
    NonGravForces.fail(unit, "depCompiler", "the static gfortran runtime is not at %s -> repair the MinGW-w64 support package", libDir);
end
objs = cell(1, numel(files));
for k = 1:numel(files)
    [~, base] = fileparts(files(k));       % not `name`: that is the target's, which the refusal below names
    o = fullfile(objDir, base + ".o");
    % -O2 and no -ffast-math: the package's reference output is reproducible only without it.
    cmd = sprintf('set "PATH=%s;%%PATH%%" && "%s" -O2 -cpp %s -c "%s" -J "%s" -o "%s" 2>&1', ...
                  fullfile(root, 'bin'), gf, fflags, files(k), objDir, o);
    [st, out] = system(cmd);
    if st ~= 0
        NonGravForces.fail(unit, "depCompilerRefused", "gfortran refused %s:\n%s -> the source is not the pinned release of target %s, or the compiler is broken", files(k), strtrim(out), name);
    end
    objs{k} = char(o);
end
objs = [objs, cellstr(archives)];
end

function cc = localCompiler(unit)
%LOCALCOMPILER The selected C compiler, selecting MinGW-w64 for this session if none is (O-14).
cc = mex.getCompilerConfigurations('C', 'Selected');
if ~isempty(cc)
    return
end
% Where the MinGW-w64 support package may live, most specific first. Environment variables can be
% absent in a MATLAB started by a service (measured 2026-09-07: ProgramData empty in the MCP session),
% so the standard Windows location is also tried literally.
rel = "R" + version('-release');
bases = [string(getenv('ProgramData')), string(getenv('ALLUSERSPROFILE')), "C:\ProgramData"];
bases = bases(strlength(bases) > 0);
spr = string(matlabshared.supportpkg.getSupportPackageRoot());
spr = spr(strlength(spr) > 0);
candidates = [string(getenv('MW_MINGW64_LOC')), ...
    fullfile(bases, 'MATLAB', 'SupportPackages', rel, '3P.instrset', 'mingw_w64.instrset'), ...
    fullfile(spr, '3P.instrset', 'mingw_w64.instrset')];
candidates = candidates(strlength(candidates) > 0);     % an unset MW_MINGW64_LOC is ""
candidates = unique(candidates, 'stable');
hit = candidates(arrayfun(@(c) isfile(fullfile(c, 'bin', 'gcc.exe')), candidates));
if isempty(hit)
    NonGravForces.fail(unit, "depCompiler", ...
        "no C compiler is selected and no MinGW-w64 support package was found (looked in %s) -> install MATLAB Support for MinGW-w64 C, or run mex -setup C for another compiler", ...
        strjoin(candidates, "; "));
end
setenv('MW_MINGW64_LOC', char(hit(1)));
evalc('mex -setup C');                                   % selects MinGW for this session; output swallowed (no printing from library code)
cc = mex.getCompilerConfigurations('C', 'Selected');
if isempty(cc)
    NonGravForces.fail(unit, "depCompiler", "MinGW-w64 found at %s but mex -setup C did not select it -> run mex -setup C interactively", hit(1));
end
end

function out = localState(rep, digestFile)
%LOCALSTATE Fill the three state fields, in the field order the report array was preallocated with.
% Assignment into an element of a struct array needs the same fields in the same order, so the
% record is rebuilt here rather than extended; sources is wrapped in a cell or struct() would
% return one element per source file.
present = isfile(rep.file);
if isfile(digestFile)
    binaryDigest = string(strtrim(fileread(digestFile)));
else
    binaryDigest = "";
end
out = struct('target', rep.target, 'file', rep.file, 'sources', {rep.sources}, ...
             'sourceDigest', rep.sourceDigest, 'built', rep.built, 'compiler', rep.compiler, ...
             'sourcesPresent', rep.sourcesPresent, 'sourceDir', rep.sourceDir, ...
             'present', present, 'binaryDigest', binaryDigest, ...
             'upToDate', present && rep.sourcesPresent && binaryDigest == rep.sourceDigest, ...
             'message', rep.message, 'withoutModels', rep.withoutModels);
end

function h = localDigest(files, unit)
%LOCALDIGEST SHA-256 over the BYTES of the files, in order (the parameter file is binary).
md = java.security.MessageDigest.getInstance('SHA-256');
for k = 1:numel(files)
    md.update(localBytes(files(k), unit));
end
h = string(lower(reshape(dec2hex(typecast(md.digest(), 'uint8'), 2)', 1, [])));
end
