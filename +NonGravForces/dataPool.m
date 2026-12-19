function pool = dataPool(varargin)
%DATAPOOL Optional helper: the root of the shared data pool, the argument else DATAPOOL, checked.
%
%   pool = NonGravForces.dataPool                      % the folder DATAPOOL names
%   pool = NonGravForces.dataPool("E:\DATAPOOL")       % the folder given, checked
%   pool = NonGravForces.dataPool("", 'Required', false)   % "" when DATAPOOL is not set
%
%   A HELPER FOR THE CALLER, NEVER CALLED BY THE TOOLBOX (2.0.0, docs/DATA_POOL.md section 1, rule
%   4): no NonGravForces function looks a data folder up. A function that needs the pool takes it as
%   'DataPool' (an absolute folder) - NonGravForces.downloadData, NonGravForces.buildMex,
%   NonGravForces.dataCatalog, setup_NonGravForces - and the tools take 'Pool'. Who keeps one pool
%   per machine in the environment variable DATAPOOL passes NonGravForces.dataPool() there:
%       NonGravForces.downloadData("nrlmsise00", DataPool=NonGravForces.dataPool())
%
%   THE ROOT IS RESOLVED IN ONE ORDER:
%     1. explicit, when it is not empty;
%     2. getenv("DATAPOOL");
%     3. otherwise REFUSE (or return "" with 'Required' false).
%   The preference astrobayer/dataPool is neither read nor written (it was until 2.0.0). A value of
%   blanks only counts as unset. The root found MUST be an absolute path of an EXISTING folder; it
%   is not created.
%
%   THE POOL is laid out by PRODUCT, never by toolbox, and shared by every astrobayer toolbox
%   (docs/DATA_POOL.md, whose section 6 lists this toolbox's folders):
%     <pool>/SPICE, <pool>/EOP                    de440s.bsp, finals2000A.all (owner referenceSystem)
%     <pool>/SpaceWeather, <pool>/IGRF            SW-All.csv, Dst/, F30/; igrf14coeffs.txt
%     <pool>/CERES/EBAF, <pool>/EarthRadiationPressure   CERES EBAF 4.2.1; the GROOPS grids
%     <pool>/GRACEFO/L1B/RL04/<yyyy>              Level-1B day archives, as served (owner gracefoReading)
%     <pool>/ITSG/operational, <pool>/Swarm/DNSxPOD, <pool>/TOLEOS   the observations
%     <pool>/ModelSources/<id>                    the four model sources buildMex compiles
%     <pool>/cache/NonGravForces                  what buildMex extracts from an archive (safe to delete)
%
% INPUT ARGUMENTS
%   Name      Size  Type    Units  Description
%   ----      ----  ----    -----  -----------
%   explicit  1x1   string  -      A pool root; "" (default) defers to DATAPOOL.
%
% NAME-VALUE ARGUMENTS
%   Name        Size  Type     Units  Description
%   ----        ----  ----     -----  -----------
%   Required    1x1   logical  -      true (default) refuses when no root is named; false returns ""
%                                     instead.
%   Option      1x1   string   -      The caller's option name, quoted in a refusal (default
%                                     "DataPool").
%   (The options Remember and Preference were removed in 2.0.0 with the preference itself.)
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
%   NonGravForces:dataPool:dataPoolUnset          no explicit root and no DATAPOOL, and Required true
%   NonGravForces:dataPool:inputPathNotAbsolute   the root found is not an absolute path
%   NonGravForces:dataPool:dataNoSuchFolder       the root found is not an existing folder
%
% REFERENCES
%   docs/DATA_POOL.md sections 1 and 6; ci-admin docs/SETUP_TEST_DATA.md.
%
% EXAMPLE
%   pool = NonGravForces.dataPool("", 'Required', false);   % "" when DATAPOOL is not set
%   T = NonGravForces.dataCatalog('DataPool', NonGravForces.dataPool());
%
% See also setup_NonGravForces, NonGravForces.dataCatalog, NonGravForces.downloadData, NonGravForces.absolutePath.
%
% KEYWORDS data pool DATAPOOL environment helper absolute folder
% Created 2026-11-08 by Claude Opus 5.5 (Anthropic); the preference and READING_DATA_POOL 2026-11-28..30; an optional helper that nothing in the toolbox calls, no preference, an absolute existing folder (2.0.0) 2026-12-11 by Claude Opus 5.5 (Anthropic).
arguments (Repeating)
    varargin
end
[options, ~, leading] = NonGravForces.internal.optionsEntry("dataPool", string.empty, varargin, 1);
explicit = leadingArguments(leading{:});
unit = "dataPool";
pool = strtrim(explicit);
if strlength(pool) == 0
    pool = strtrim(string(getenv('DATAPOOL')));
end
if strlength(pool) == 0
    pool = "";
    if options.Required
        NonGravForces.fail(unit, "dataPoolUnset", ...
            "no data pool is named: '%s' is empty and DATAPOOL is not set -> pass the absolute folder, or set the DATAPOOL environment variable (Windows: setx DATAPOOL <folder>)", ...
            options.Option);
    end
    return
end
NonGravForces.absolutePath(pool, unit, options.Option);
if ~isfolder(pool)
    NonGravForces.fail(unit, "dataNoSuchFolder", "the data pool %s does not exist -> create the folder, or name an existing one", pool);
end
end

function explicit = leadingArguments(explicit)
% The optional positional arguments, as the arguments block declared them.
arguments
    explicit (1,1) string = ""
end
end
