function f = filePath(f, unit, name)
%FILEPATH Resolve a file to read: an absolute path as given, a bare file name as the full path which() names.
%
%   f = NonGravForces.filePath(f, unit, name)
%
%   RULE 4 OF THE DATA CONVENTION (docs/DATA_POOL.md section 1, 2.0.0, and the owner's amendment of
%   11-Dec-2026: "A filename on the Matlab path shall be fine"). A file a function READS is given
%   either as an absolute path (returned unchanged; whether it exists is the reader's to check) or
%   as a BARE file name - no folder part, none of / \ : ~ * ? - that which() finds as a file on the
%   MATLAB path, the current folder included; it is then returned as the full path which() names.
%   Every other name (./a.txt, data/a.txt, a name found nowhere) is refused, so a relative name
%   never reaches a reader that would resolve it against the current folder.
%
%   A FOLDER and a file a function WRITES are never resolved: NonGravForces.absolutePath.
%
% INPUT ARGUMENTS
%   Name   Size  Type    Units  Description
%   ----   ----  ----    -----  -----------
%   f      1xN   string  -      The file(s) as the caller gave them (char and cellstr accepted)
%   unit   1x1   string  -      The calling unit, for the identifier (rule P10), e.g. "spaceWeather"
%   name   1x1   string  -      The argument name, quoted in the message, e.g. "files"
%
% OUTPUT ARGUMENTS
%   Name   Size  Type    Units  Description
%   ----   ----  ----    -----  -----------
%   f      1xN   string  -      The same files, each bare name replaced by its full path
%
% ACCURACY
%   Not applicable: no file is opened.
%
% ERRORS
%   NonGravForces:<unit>:inputPathNotAbsolute   an entry is empty, relative with a folder part, or a
%                                               bare name that which() does not find as a file;
%                                               raised under the CALLER's unit
%
% REFERENCES
%   docs/DATA_POOL.md section 1 (rule 4) and section 6; ci-admin docs/SETUP_TEST_DATA.md.
%
% EXAMPLE
%   f = NonGravForces.filePath("igrf14coeffs.txt", "igrfCoefficients", "file")   % with data/igrf on the path
%
% See also NonGravForces.absolutePath, which.
%
% KEYWORDS path absolute bare name which MATLAB path file rule 4 data convention
% Created 2026-12-11 by Claude Opus 5.5 (Anthropic) for Matthias Weigelt (2.0.0, the unified setup).
arguments
    f (1,:) string
    unit (1,1) string {mustBeNonzeroLengthText}
    name (1,1) string {mustBeNonzeroLengthText}
end
for k = 1:numel(f)
    if ~isempty(regexp(f(k), '^[A-Za-z]:[\\/]', 'once')) || startsWith(f(k), ["\" "/"]) || ...
            (~ispc && startsWith(f(k), "~"))
        continue                                          % absolute: as given
    end
    bare = strlength(f(k)) > 0 && ~any(f(k) == [".", ".."]) && isempty(regexp(f(k), '[\\/:~*?]', 'once'));
    if bare
        w = string(which(char(f(k))));
        if isscalar(w) && strlength(w) > 0 && isfile(w)
            f(k) = w;
            continue
        end
    end
    NonGravForces.fail(unit, "inputPathNotAbsolute", ...
        "'%s' must be an absolute path or a bare file name on the MATLAB path, got ""%s"" -> give the full path, or put the file's folder on the path and give its name alone", ...
        name, f(k));
end
end
