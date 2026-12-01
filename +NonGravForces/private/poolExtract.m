function folder = poolExtract(archive, pool, unit)
%POOLEXTRACT The cache folder holding an archive's members, extracted once per version of the archive.
%
%   folder = poolExtract(archive, pool, unit)
%
%   THE POOL KEEPS EVERY FILE AS IT WAS DOWNLOADED (docs/DATA_POOL.md section 2, revision of
%   2026-12-01): an archive (.tgz, .tar.gz, .tar, .zip) stays an archive in its product folder, and the
%   reader extracts it into <pool>/cache/NonGravForces/<path of the archive below the pool>/. The
%   folder is reused while the archive is unchanged: its bytes and datenum are stored in the marker
%   file .archive-stamp.txt in that folder, and a different stamp extracts it again. An archive outside
%   the pool (a folder named by an option or an environment variable) is cached under its absolute
%   path below cache/NonGravForces/external/. Where the cache cannot be written, the same path below
%   fullfile(tempdir, "astrobayer-cache", "NonGravForces") is used. Nothing is written into a product
%   folder. Extraction uses base MATLAB only (untar, unzip); an archive inside the archive is extracted
%   too, into the folder that holds it, until none is left. Callers FIND the members by name below the
%   returned folder (dir(fullfile(folder, '**', name))): the archive's inner layout is not assumed.
%
% INPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   archive  1x1   string  -      The archive, as downloaded.
%   pool     1x1   string  -      The pool root ("" when none is set: the cache is then below tempdir).
%   unit     1x1   string  -      The calling unit, for the error identifier.
%
% OUTPUT ARGUMENTS
%   folder   1x1   string  -      The cache folder holding the extracted members.
%
% ERRORS
%   NonGravForces:<unit>:dataArchive   the archive does not exist, is of no known kind, or cannot be
%                                      opened (corrupt or truncated); the message names it. A partial
%                                      extraction is removed, never reused.
%
% Created 2026-12-01 (the data pool as downloaded).
archive = string(archive);
pool = string(pool);
if ~isfile(archive)
    NonGravForces.fail(unit, "dataArchive", "the archive %s does not exist -> place it in the pool as downloaded (NonGravForces.fetchCatalog says where)", archive);
end
if ~localKnown(archive)
    NonGravForces.fail(unit, "dataArchive", "%s is not a .tgz, .tar.gz, .tar or .zip archive -> place the file as the server serves it", archive);
end
d = dir(archive);
stamp = sprintf('%d %.10f', d.bytes, d.datenum);
rel = localBelow(archive, pool);
bases = strings(1, 0);
if strlength(pool) > 0
    bases(end+1) = string(fullfile(pool, "cache", "NonGravForces"));
end
bases(end+1) = string(fullfile(tempdir, "astrobayer-cache", "NonGravForces"));
for b = bases
    folder = string(fullfile(b, rel));
    marker = fullfile(folder, ".archive-stamp.txt");
    if isfile(marker) && strtrim(string(fileread(marker))) == stamp
        return                                   % unchanged since it was extracted: reuse
    end
    if ~localWritable(folder)
        continue                                 % e.g. a read-only pool: the cache below tempdir
    end
    try
        localExtract(archive, folder);
    catch err
        localRemove(folder);
        NonGravForces.fail(unit, "dataArchive", "cannot open the archive %s (%s) -> download it again; a damaged archive is never read in part", ...
            archive, string(err.message));
    end
    fid = fopen(marker, 'w');
    fwrite(fid, stamp);
    fclose(fid);
    return
end
NonGravForces.fail(unit, "dataArchive", "no writable cache for the archive %s (tried %s) -> make the pool's cache/ or tempdir writable", ...
    archive, strjoin(bases, ", "));
end

function tf = localKnown(file)
tf = any(endsWith(lower(file), [".tgz" ".tar.gz" ".tar" ".zip"]));
end

function rel = localBelow(archive, pool)
%LOCALBELOW The archive's path below the pool, or "external/<its absolute path without the drive colon>".
a = replace(archive, ["/" "\"], filesep);
p = replace(pool, ["/" "\"], filesep);
if strlength(p) > 0 && ~endsWith(p, filesep), p = p + filesep; end
if strlength(p) > 0 && startsWith(lower(a), lower(p))
    rel = extractAfter(a, strlength(p));
else
    rel = "external" + filesep + regexprep(erase(a, ":"), "^[\\/]+", "");
end
end

function tf = localWritable(folder)
%LOCALWRITABLE The folder is (re)created empty and a file can be written in it.
tf = false;
try
    localRemove(folder);
    [ok, ~] = mkdir(folder);
    if ~ok, return, end
    probe = fullfile(folder, ".write-probe");
    fid = fopen(probe, 'w');
    if fid < 0, return, end
    fclose(fid);
    delete(probe);
    tf = true;
catch
    tf = false;
end
end

function localExtract(archive, folder)
%LOCALEXTRACT untar or unzip, then every archive found in what came out, each into its own folder.
localOne(archive, folder);
done = strings(0, 1);
while true
    inner = [dir(fullfile(folder, '**', '*.tgz')); dir(fullfile(folder, '**', '*.tar.gz')); ...
             dir(fullfile(folder, '**', '*.tar')); dir(fullfile(folder, '**', '*.zip'))];
    inner = inner(~[inner.isdir]);
    paths = strings(0, 1);
    for j = 1:numel(inner)
        paths(end+1, 1) = string(fullfile(inner(j).folder, inner(j).name)); %#ok<AGROW>
    end
    paths = setdiff(paths, done);
    if isempty(paths), return, end
    for p = paths'
        localOne(p, fileparts(p));
        done(end+1, 1) = p; %#ok<AGROW>
    end
end
end

function localOne(archive, folder)
if endsWith(lower(archive), ".zip")
    unzip(archive, folder);
else
    untar(archive, folder);
end
end

function localRemove(folder)
if isfolder(folder)
    rmdir(folder, 's');
end
end
