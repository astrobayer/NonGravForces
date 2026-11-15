function txt = hostNeutral(txt)
%HOSTNEUTRAL Replace the recording machine's paths in tutorial output by placeholders.
%
%   txt = hostNeutral(txt)
%
%   The data pool root (NonGravForces.dataPool, when one is named), tempdir, the toolbox root and
%   the home folder (USERPROFILE or HOME) become <pool>, <tempdir>, <toolbox> and <home>, longest
%   first, with either separator, so a recorded or published tutorial carries no user name and no
%   machine layout. Used by tools/runTutorials.m and tools/publishTutorials.m.
%
% INPUT ARGUMENTS
%   Name  Size  Type    Units  Description
%   ----  ----  ----    -----  -----------
%   txt   any   string  -      text as printed
%
% OUTPUT ARGUMENTS
%   txt   same  string  the text with the placeholders
%
% Created 2026-11-15 by Claude (Anthropic) for Matthias Weigelt.
arguments
    txt string
end
root = fileparts(fileparts(mfilename('fullpath')));
pool = "";
try
    pool = NonGravForces.dataPool("", 'Required', false);
catch
end
home = string(getenv('USERPROFILE'));
if home == "", home = string(getenv('HOME')); end
paths = [string(pool) string(tempdir) string(root) home];
names = ["<pool>" "<tempdir>" "<toolbox>" "<home>"];
keep = strlength(strip(paths)) > 3;
paths = paths(keep); names = names(keep);
[~, order] = sort(strlength(paths), 'descend');
for k = order
    p = regexprep(paths(k), '[\\/]+$', '');
    for q = unique([p, strrep(p, '\', '/'), strrep(p, '/', '\')])
        txt = replace(txt, q, names(k));
    end
end
end
