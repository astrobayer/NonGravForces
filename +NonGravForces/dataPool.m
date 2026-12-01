function pool = dataPool(explicit, options)
%DATAPOOL The root of the shared data pool: the argument, else DATAPOOL, else the preference astrobayer/dataPool.
%
%   pool = NonGravForces.dataPool
%   pool = NonGravForces.dataPool(options.Pool, 'Option', "Pool")
%   pool = NonGravForces.dataPool(options.DataPool, 'Required', false, 'Remember', true)
%
%   EVERYTHING DOWNLOADED THAT IS DATA LIVES IN THE POOL, never in the toolbox (owner,
%   2026-11-08: "All data go always to the data pool. Only model code or libraries go to the
%   toolbox."). The pool is laid out by PRODUCT, never by toolbox, and shared by every astrobayer
%   toolbox, so one copy of each product serves all of them (docs/DATA_POOL.md, the convention
%   approved 2026-11-28, whose section 6 lists this toolbox's folders):
%     <pool>/SPICE                              de440s.bsp (owner referenceSystem)
%     <pool>/EOP                                finals2000A.all (owner referenceSystem)
%     <pool>/SpaceWeather                       SW-All.csv, Dst/, F30/
%     <pool>/IGRF                               igrf14coeffs.txt
%     <pool>/CERES/EBAF                         CERES EBAF 4.2.1 rsut / rlut / rsdt
%     <pool>/EarthRadiationPressure             the GROOPS grids
%     <pool>/GRACEFO/L1B/RL04/<yyyy>            Level-1B day archives, as served (owner gracefoReading)
%     <pool>/ITSG/operational, <pool>/Swarm/DNSxPOD, <pool>/TOLEOS   the observations
%     <pool>/ModelSources/<id>                  the four model sources buildMex compiles (1.0.0)
%     <pool>/cache/NonGravForces                what buildMex extracts from an archive (safe to delete)
%   Every file stays as it was downloaded: nothing is unpacked, renamed or sorted (DATA_POOL.md
%   section 2, revision of 2026-12-01).
%   No setup downloads (1.0.0): the user places every product, by hand or by calling
%   NonGravForces.downloadData (2026-12-01); NonGravForces.fetchCatalog says where from. Compiled MEX and the files committed to the repository stay in the toolbox.
%
%   THE ROOT IS RESOLVED IN ONE ORDER, here and nowhere else (R1; DATA_POOL.md section 1):
%     1. explicit, when it is not empty (a caller's 'DataPool' or 'Pool');
%     2. getenv("DATAPOOL");
%     3. the MATLAB preference astrobayer/dataPool, which every astrobayer setup writes when it is
%        given 'DataPool' (here: 'Remember' true with a non-empty explicit);
%     4. otherwise REFUSE. Nothing is ever written into the toolbox folder as a fallback.
%   No old name is read: READING_DATA_POOL, read for one release with a warning, was removed after
%   1.0.0 (O-65), and NonGravForces never had a preference of its own. A value of
%   blanks only counts as unset. The folder is not required to exist: setup creates the product
%   folders it fills, and a reader checks the file it needs.
%
% INPUT ARGUMENTS
%   Name      Size  Type    Units  Description
%   ----      ----  ----    -----  -----------
%   explicit  1x1   string  -      The caller's own pool option; "" (default) defers to the
%                                  environment and the preference.
%
% NAME-VALUE ARGUMENTS
%   Name        Size  Type     Units  Description
%   ----        ----  ----     -----  -----------
%   Required    1x1   logical  -      true (default) refuses when no root is named; false returns ""
%                                     instead (setupNonGravForces, which then prints how to set DATAPOOL).
%   Option      1x1   string   -      The caller's option name, quoted in the refusal (default
%                                     "DataPool").
%   Remember    1x1   logical  -      true writes a non-empty explicit root into the preference
%                                     (step 3), so later sessions of every toolbox find it; default
%                                     false (a reader never persists anything).
%   Preference  1x1   string   -      "group/name" of the preference of step 3, default
%                                     "astrobayer/dataPool"; the tests name a private one so that
%                                     the user's own is neither read nor written.
%
% OUTPUT ARGUMENTS
%   Name  Size  Type    Units  Description
%   ----  ----  ----    -----  -----------
%   pool  1x1   string  -      The root, surrounding blanks removed; "" only when Required is false
%                              and nothing is named.
%
% ACCURACY
%   Not applicable: no numerical work.
%
% ERRORS
%   NonGravForces:dataPool:dataPoolUnset   no explicit root, DATAPOOL or preference, and Required
%                                          true.
%   NonGravForces:dataPool:inputPreference Preference is not "group/name".
%
% REFERENCES
%   docs/DATA_POOL.md (the data-pool convention, approved 2026-11-28), sections 1 and 2;
%   HANDOVER Part I (2026-11-08, 2026-11-28).
%
% EXAMPLE
%   pool = NonGravForces.dataPool("", 'Required', false);
%   kernel = fullfile(NonGravForces.dataPool(), "SPICE", "de440s.bsp");
%
% See also setupNonGravForces, NonGravForces.fetchCatalog.
%
% KEYWORDS data pool DATAPOOL preference astrobayer environment
% Created 2026-11-08 by Claude Opus 5.5 (Anthropic); the preference astrobayer/dataPool and READING_DATA_POOL as a deprecated fallback 2026-11-28 by Claude Opus 5.5 (Anthropic); the fallback removed 2026-11-30 by Claude Opus 5.5 (Anthropic).
arguments
    explicit (1,1) string = ""
    options.Required (1,1) logical = true
    options.Option (1,1) string = "DataPool"
    options.Remember (1,1) logical = false
    options.Preference (1,1) string = "astrobayer/dataPool"
end
parts = split(options.Preference, "/");
if numel(parts) ~= 2 || any(strlength(parts) == 0)
    NonGravForces.fail("dataPool", "inputPreference", ...
        "Preference ""%s"" is not ""group/name"" -> pass e.g. ""astrobayer/dataPool""", options.Preference);
end
group = char(parts(1)); name = char(parts(2));
pool = strtrim(explicit);
if strlength(pool) > 0
    if options.Remember
        setpref(group, name, char(pool));
    end
    return
end
pool = strtrim(string(getenv('DATAPOOL')));
if strlength(pool) > 0, return, end
if ispref(group, name)
    stored = getpref(group, name);
    if (ischar(stored) || isstring(stored)) && isscalar(string(stored))
        pool = strtrim(string(stored));
        if strlength(pool) > 0, return, end
    end
end
pool = "";
if options.Required
    NonGravForces.fail("dataPool", "dataPoolUnset", ...
        "no data pool is named: '%s' is empty, DATAPOOL is not set and the preference %s holds none -> " + ...
        "set the DATAPOOL environment variable (Windows: setx DATAPOOL <folder>) or pass 'DataPool' to any astrobayer setup once", ...
        options.Option, options.Preference);
end
end
