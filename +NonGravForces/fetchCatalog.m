function [T, report] = fetchCatalog(options)
%FETCHCATALOG Deprecated since 1.1.0: forwards to NonGravForces.dataCatalog, which it was renamed to.
%
%   T = NonGravForces.fetchCatalog                        % use NonGravForces.dataCatalog
%   [T, report] = NonGravForces.fetchCatalog('Pool', p)   % use dataCatalog('DataPool', p)
%
%   The catalogue fetches nothing, so the name said the wrong thing (readability review A-013):
%   NonGravForces.dataCatalog is the same unit under its new name, and 'Pool' is its 'DataPool'.
%   This forwarder warns once per call and returns what dataCatalog returns, plus the column unpack
%   (= afterDownload, the column's old name). It is removed in 2.0.0.
%
% INPUT ARGUMENTS
%   (none)
%
% NAME-VALUE ARGUMENTS
%   Name      Size  Type    Units  Description
%   ----      ----  ----    -----  -----------
%   Pool      1x1   string  -      dataCatalog's 'DataPool' under its old name (default "").
%   DataPool  1x1   string  -      As dataCatalog's (default ""); give one of the two.
%
% OUTPUT ARGUMENTS
%   Name    Size   Type   Units  Description
%   ----    ----   ----   -----  -----------
%   T       Px16   table  -      dataCatalog's table plus the column unpack (deprecated, =
%                                afterDownload).
%   report  1xN    char   -      dataCatalog's report.
%
% ACCURACY
%   Not applicable: a forwarder.
%
% ERRORS
%   NonGravForces:fetchCatalog:inputPool   both 'Pool' and 'DataPool' are given.
%   WARNINGS: NonGravForces:fetchCatalog:deprecatedName on every call.
%
% REFERENCES
%   NonGravForces.dataCatalog.
%
% EXAMPLE
%   T = NonGravForces.dataCatalog;   % instead of NonGravForces.fetchCatalog
%
% See also NonGravForces.dataCatalog.
%
% KEYWORDS deprecated catalogue forwarder
% Created 2026-11-06 by Claude Opus 5.5 (Anthropic); a forwarder to dataCatalog 2026-12-05 by Claude Opus 5.5 (Anthropic).
arguments
    options.Pool (1,1) string = ""
    options.DataPool (1,1) string = ""
end
if strlength(options.Pool) > 0 && strlength(options.DataPool) > 0
    NonGravForces.fail("fetchCatalog", "inputPool", "both 'Pool' and 'DataPool' are given -> pass 'DataPool' alone");
end
warning("NonGravForces:fetchCatalog:deprecatedName", ...
    "'fetchCatalog' is deprecated since 1.1.0 and will be removed in 2.0.0 -> use 'dataCatalog'");
pool = options.DataPool;
if strlength(options.Pool) > 0, pool = options.Pool; end
if nargout > 1
    [T, report] = NonGravForces.dataCatalog('DataPool', pool);
else
    T = NonGravForces.dataCatalog('DataPool', pool);
end
T.unpack = T.afterDownload;
end
