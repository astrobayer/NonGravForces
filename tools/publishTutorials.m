function files = publishTutorials(names)
%PUBLISHTUTORIALS Run and publish the first-time tutorials into doc/html/tutorials for the Help browser.
%
%   files = publishTutorials
%   files = publishTutorials(["ngfTutorial01FirstSteps" "ngfTutorial07ForceModel"])
%
%   Publishing RUNS each tutorial, so a published page is proof that it executed on this MATLAB
%   release; a broken tutorial fails here instead of in front of a user. The pages go to
%   doc/html/tutorials/<name>.html with their figures beside them; doc/html/Tutorials.html (written
%   by tools/buildDocs.py) links them, and doc/html/helptoc.xml lists them under "Tutorials".
%   .github/workflows/release-checks.yml (what: tutorials) runs it on the CI runner together with tools/runTutorials.m and
%   commits both outputs.
%
%   Lives in tools/: a documentation instrument, not part of the scientific surface, not gated.
%
% INPUT ARGUMENTS
%   Name   Size  Type    Units  Description
%   ----   ----  ----    -----  -----------
%   names  1xK   string  -      tutorial names without .m; default: every tutorials/ngfTutorial*.m
%
% OUTPUT ARGUMENTS
%   files  1xK string  paths of the published pages
%
% ERRORS
%   Errors of the tutorials propagate (publish stops at the first one).
%
% Created 2026-11-12 by Claude (Anthropic) for Matthias Weigelt, after lgdToolbox's
% docsrc/publishExamples.m (R-055).
arguments
    names (1,:) string = string.empty(1, 0)
end
root = fileparts(fileparts(mfilename('fullpath')));
src = fullfile(root, 'tutorials');
addpath(src);
if isempty(names)
    d = dir(fullfile(src, 'ngfTutorial*.m'));
    names = sort(string(erase({d.name}, ".m")));
end
out = fullfile(root, 'doc', 'html', 'tutorials');
if ~isfolder(out), mkdir(out); end
% publish snaps VISIBLE figures only, so they stay visible here (runTutorials exports invisible ones).
% publish evaluates in the BASE workspace: the caller's base variables are saved before each
% tutorial and put back after it, everything the tutorial left there is cleared, so no tutorial
% sees or changes another's variables or the caller's (a script calling this in a loop keeps its
% loop variable even when a tutorial assigns the same name).
% a warning prints its message and no backtrace (the backtrace is machine paths, not tutorial output)
bt = warning('query', 'backtrace');
warning('off', 'backtrace');
restoreBt = onCleanup(@() warning(bt.state, 'backtrace'));
files = strings(1, numel(names));
for k = 1:numel(names)
    close all force
    saved = localSaveBase();
    try
        files(k) = string(publish(fullfile(src, names(k) + ".m"), 'format', 'html', 'outputDir', out, ...
            'catchError', false, 'imageFormat', 'png'));
        % no path of this machine on the page (hostNeutral): it is committed and shown in the Help browser
        html = string(fileread(files(k)));
        fid = fopen(files(k), 'w', 'n', 'UTF-8'); fprintf(fid, '%s', hostNeutral(html)); fclose(fid);
    catch err
        localRestoreBase(saved);
        rethrow(err);
    end
    localRestoreBase(saved);
    close all force
end
end

function saved = localSaveBase()
%LOCALSAVEBASE The base workspace's variables, by name.
saved = struct();
for name = string(evalin('base', 'who'))'
    saved.(name) = evalin('base', name);
end
end

function localRestoreBase(saved)
%LOCALRESTOREBASE Clear the base workspace and put the saved variables back.
evalin('base', 'clearvars');
for name = string(fieldnames(saved))'
    assignin('base', name, saved.(name));
end
end
