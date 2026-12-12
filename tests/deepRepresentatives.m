function problems = deepRepresentatives(folder)
%DEEPREPRESENTATIVES Every test tagged deep names a fast test that stands for it.
%
%   problems = deepRepresentatives(folder)
%
%   A test tagged deep runs on request only (runTest_NonGravForces "deep"; ci-admin CI_GUIDE D-27,
%   HANDOVER Part I 2026-12-10). It may leave the fast tier only when a fast test covers the same
%   code path at the same tolerance, which it names on a comment line within its first 15 lines:
%       % Representative: tClass/method (D2)
%   with the kind of deep point: D2 (demo, tutorial, tool run), D3 (full size) or D4 (statistical
%   breadth). This function reads every test class t<Upper>*.m of the folder and returns one line per deep test that
%   names no representative, names one that does not exist, or names one that is itself deep.
%
% INPUT ARGUMENTS
%   folder     1x1 string   the folder holding the test classes t*.m
%
% OUTPUT ARGUMENTS
%   problems   Kx1 string   "tClass/method: reason" per problem; empty when every deep test is covered
%
% LIMITATIONS
%   Reads names and comments: whether the representative really runs the same code path is the
%   reviewer's to judge. Parameterised tests are compared by method name, without parameters.
%
% KEYWORDS deep tier representative audit
% Created 2026-12-10 by Claude Opus 5.5 (Anthropic), after lgdToolbox's lgdtest.deepRepresentatives (R-153).
arguments
    folder (1,1) string
end
files = dir(fullfile(folder, "t*.m"));
files = files(~cellfun(@isempty, regexp({files.name}, '^t[A-Z]\w*\.m$', 'once')));   % not testCategoryExemptions.m
names = strings(0, 1);
deep = false(0, 1);
for k = 1:numel(files)
    s = matlab.unittest.TestSuite.fromFile(fullfile(folder, files(k).name));
    if isempty(s), continue, end
    names = [names; extractBefore(string({s.Name})' + "(", "(")]; %#ok<AGROW>
    deep = [deep; arrayfun(@(t) any(t.Tags == "deep"), s)']; %#ok<AGROW>
end
[names, i] = unique(names, "stable");
deep = deep(i);
fast = names(~deep);
problems = strings(0, 1);
for d = names(deep)'
    cls = extractBefore(d, "/");
    meth = extractAfter(d, "/");
    src = readlines(fullfile(folder, cls + ".m"));
    at = find(~cellfun(@isempty, regexp(src, "^\s*function\s+" + meth + "\s*\(", "once")), 1);
    rep = regexp(strjoin(src(at:min(at + 14, end)), newline), ...
        "%\s*Representative:\s*(t\w+/\w+)\s*\((D[234])\)", "tokens", "once");
    if isempty(rep)
        why = "no ""Representative: tClass/method (D2|D3|D4)"" line";
    elseif ismember(rep{1}, names(deep))
        why = "its representative " + rep{1} + " is itself deep";
    elseif ~ismember(rep{1}, fast)
        why = "its representative " + rep{1} + " does not exist";
    else
        continue
    end
    problems(end + 1, 1) = d + ": " + why; %#ok<AGROW>
end
end
