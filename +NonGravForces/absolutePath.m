function p = absolutePath(p, unit, name)
%ABSOLUTEPATH Return a folder or a file to write as given, or refuse it when it is not an absolute path.
%
%   p = NonGravForces.absolutePath(p, unit, name)
%
%   RULE 4 OF THE DATA CONVENTION (docs/DATA_POOL.md section 1, 2.0.0): a FOLDER and a FILE A
%   FUNCTION WRITES are given as an absolute path. Nothing is resolved against the current folder,
%   the MATLAB path, an environment variable or a preference, so a call means the same thing from
%   every folder and in every session. A file a function READS may also be a bare name on the
%   MATLAB path: NonGravForces.filePath decides that.
%
%   Absolute means: a drive letter followed by a separator (C:\data, C:/data), a UNC or root path
%   starting with a separator (\\server\share, /data), or a path starting with ~ on macOS and
%   Linux, which MATLAB itself expands to the home folder. The path need not exist: a reader checks
%   the file it needs, and a writer creates what it writes.
%
% INPUT ARGUMENTS
%   Name   Size  Type    Units  Description
%   ----   ----  ----    -----  -----------
%   p      1x1   string  -      The path as the caller gave it (char accepted)
%   unit   1x1   string  -      The calling unit, for the identifier (rule P10), e.g. "buildMex"
%   name   1x1   string  -      The argument or option name, quoted in the message, e.g. "DataPool"
%
% OUTPUT ARGUMENTS
%   Name   Size  Type    Units  Description
%   ----   ----  ----    -----  -----------
%   p      1x1   string  -      The same path, unchanged
%
% ACCURACY
%   Not applicable: a check of the spelling of a path, no file is opened.
%
% ERRORS
%   NonGravForces:<unit>:inputPathNotAbsolute   p is empty, or relative (no drive, no leading
%                                               separator); raised under the CALLER's unit
%
% REFERENCES
%   docs/DATA_POOL.md section 1 (rule 4) and section 6; ci-admin docs/SETUP_TEST_DATA.md.
%
% EXAMPLE
%   NonGravForces.absolutePath("C:\DATAPOOL", "buildMex", "DataPool")      % returns it
%   % NonGravForces.absolutePath("pool", "buildMex", "DataPool")           % refuses
%
% See also NonGravForces.filePath, NonGravForces.dataPool.
%
% KEYWORDS path absolute relative folder rule 4 data convention
% Created 2026-12-11 by Claude Opus 5.5 (Anthropic) for Matthias Weigelt (2.0.0, the unified setup).
arguments
    p (1,1) string
    unit (1,1) string {mustBeNonzeroLengthText}
    name (1,1) string {mustBeNonzeroLengthText}
end
if ~isAbsolute(p)
    NonGravForces.fail(unit, "inputPathNotAbsolute", ...
        "'%s' must be an absolute path, got ""%s"" -> give the full path (e.g. C:\\DATAPOOL or /data/pool); nothing is resolved against the current folder", ...
        name, p);
end
end

function tf = isAbsolute(p)
%ISABSOLUTE A drive and a separator, a leading separator (root or UNC), or ~ outside Windows.
tf = strlength(p) > 0 && (~isempty(regexp(p, '^[A-Za-z]:[\\/]', 'once')) || startsWith(p, ["\" "/"]) || ...
    (~ispc && startsWith(p, "~")));
end
