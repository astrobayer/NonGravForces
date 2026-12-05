function opts = renamedOptions(unit, opts, renames)
%RENAMEDOPTIONS Take a deprecated name-value option as its new name, warning once per call.
%
%   opts = renamedOptions(unit, opts, renames)
%
%   renames is a 2xP string array, one renamed option per column: the old name
%   in row 1 and the new name in row 2. Both names are declared in the calling
%   unit's arguments block with the default [] ("not given"). For every old name
%   that was given, its value moves to the new name; one warning per call names
%   every old name used. Giving both names of one option is refused, since the
%   two values could disagree.
%
% INPUT ARGUMENTS
%   Name      Size  Type    Units  Description
%   ----      ----  ----    -----  -----------
%   unit      1x1   string  -      Calling unit, for the identifiers
%   opts      1x1   struct  -      The caller's options struct (arguments block)
%   renames   2xP   string  -      [old; new] option names
%
% OUTPUT ARGUMENTS
%   Name      Size  Type    Units  Description
%   ----      ----  ----    -----  -----------
%   opts      1x1   struct  -      The same struct, each given old value moved to its new name
%
% WARNINGS
%   NonGravForces:<unit>:deprecatedName   an old option name was used (once per call)
%
% ERRORS
%   NonGravForces:<unit>:inputAlias       an option was given under both its old and its new name
%
% KEYWORDS private deprecated alias option rename
% Created 2026-12-05 by Claude Opus 5.5 (Anthropic).
used = strings(1, 0);
for j = 1:size(renames, 2)
    old = renames(1, j); new = renames(2, j);
    if isempty(opts.(old))
        continue
    end
    if ~isempty(opts.(new))
        NonGravForces.fail(unit, "inputAlias", "'%s' and its deprecated name '%s' are both given -> pass '%s' only", new, old, new);
    end
    opts.(new) = opts.(old);
    used(end + 1) = sprintf("'%s' is deprecated since 1.1.0 and will be removed in 2.0.0 -> use '%s'", old, new); %#ok<AGROW>
end
if ~isempty(used)
    warning("NonGravForces:" + unit + ":deprecatedName", "%s", strjoin(used, "; "));
end
end
