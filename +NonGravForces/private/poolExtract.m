function folder = poolExtract(archive, pool, unit)
%POOLEXTRACT The cache folder holding an archive's members, extracted once per CONTENT of the archive.
%
%   folder = poolExtract(archive, pool, unit)
%
%   THE POOL KEEPS EVERY FILE AS IT WAS DOWNLOADED (docs/DATA_POOL.md section 2, revision of
%   2026-12-01): an archive (.tgz, .tar.gz, .tar, .zip) stays an archive in its product folder, and the
%   reader extracts it into <pool>/cache/NonGravForces/<path of the archive below the pool>/. The
%   folder is reused while the archive's CONTENT is unchanged: the archive's SHA-256 (the quantity
%   NonGravForces.downloadData checks against its pin) is stored in the marker file .archive-stamp.txt
%   in that folder, and a different digest extracts it again (changed 2026-12-05: the key was the size
%   and time, which a replacement with its time preserved passed). An archive outside the pool (a folder
%   named by an option or an environment variable) is cached under its absolute path below
%   cache/NonGravForces/external/. Where the cache cannot be written, the same path below
%   fullfile(tempdir, "astrobayer-cache", "NonGravForces") is used. Nothing is written into a product
%   folder. Extraction uses base MATLAB only (untar, unzip); an archive inside the archive is extracted
%   too, into the folder that holds it, until none is left. Callers FIND the members by name below the
%   returned folder (dir(fullfile(folder, '**', name))): the archive's inner layout is not assumed.
%
%   SAFE WITH TWO SESSIONS AT ONCE (2026-12-05, S-07): each call extracts into a folder of its own,
%   <folder>.partial-<unique>, writes the marker there and only then RENAMES it to <folder>
%   (java.nio.file.Files.move, which refuses an existing target instead of moving into it). So
%   <folder> is either absent or complete with its marker, and a call never empties a folder another
%   session is writing. A call that finds <folder> complete with the same digest after its own
%   extraction (another session won) discards its own copy. A <folder> with another digest or without a
%   marker (an older archive; an interrupted extraction before this protocol) is renamed aside to
%   <folder>.stale-<unique> and removed; a session still compiling from it on Windows holds its files
%   open, the rename fails, and the call refuses with dataArchive naming the folder (never a mixture).
%   Measured with two MATLAB processes on six fresh pools before the change: 3 of 12 calls found the
%   model absent and 1 fell back to tempdir, because one session's write probe removed the other's
%   extraction in progress.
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
% ACCURACY
%   Not applicable: file handling. The key is the SHA-256 of the archive's bytes, so two archives
%   share an extraction only if their bytes are equal (up to a SHA-256 collision).
%
% ERRORS
%   NonGravForces:<unit>:dataArchive   the archive does not exist, is of no known kind, or cannot be
%                                      opened (corrupt or truncated); or the cache folder holds an
%                                      older extraction that cannot be replaced (in use by another
%                                      session); the message names it. A partial extraction is
%                                      removed, never reused.
%
% Created 2026-12-01 (the data pool as downloaded); content key and concurrency 2026-12-05 by Claude Opus 5.5.
archive = string(archive);
pool = string(pool);
if ~isfile(archive)
    NonGravForces.fail(unit, "dataArchive", "the archive %s does not exist -> place it in the pool as downloaded (NonGravForces.dataCatalog says where)", archive);
end
if ~localKnown(archive)
    NonGravForces.fail(unit, "dataArchive", "%s is not a .tgz, .tar.gz, .tar or .zip archive -> place the file as the server serves it", archive);
end
stamp = localSha256(archive, unit);
rel = localBelow(archive, pool);
bases = strings(1, 0);
if strlength(pool) > 0
    bases(end+1) = string(fullfile(pool, "cache", "NonGravForces"));
end
bases(end+1) = string(fullfile(tempdir, "astrobayer-cache", "NonGravForces"));
for b = bases
    folder = string(fullfile(b, rel));
    if localComplete(folder, stamp)
        return                                   % unchanged since it was extracted: reuse
    end
    work = localOwnFolder(folder, "partial");
    if strlength(work) == 0
        continue                                 % e.g. a read-only pool: the cache below tempdir
    end
    try
        localExtract(archive, work);
    catch err
        localRemove(work);
        localDiscard(folder, stamp);             % an extraction of an older archive is stale for this one
        NonGravForces.fail(unit, "dataArchive", "cannot open the archive %s (%s) -> download it again; a damaged archive is never read in part", ...
            archive, string(err.message));
    end
    try
        localWrite(fullfile(work, ".archive-stamp.txt"), stamp, unit);
    catch err
        localRemove(work);                       % a partial extraction is never left for reuse
        rethrow(err);
    end
    for attempt = 1:3
        if localMove(work, folder)
            return                               % ours is in place, complete with its marker
        end
        if localComplete(folder, stamp)
            localRemove(work);                   % another session placed the same extraction first
            return
        end
        localDiscard(folder, stamp);             % stale or incomplete: aside, then ours
    end
    localRemove(work);
    NonGravForces.fail(unit, "dataArchive", "the cache folder %s holds an extraction of another version of %s that cannot be replaced -> close the MATLAB session that builds from it, or delete the folder", ...
        folder, archive);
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

function tf = localComplete(folder, stamp)
%LOCALCOMPLETE The folder holds a finished extraction of the archive with this digest.
marker = fullfile(folder, ".archive-stamp.txt");
tf = false;
if isfile(marker)
    try
        tf = strtrim(string(fileread(marker))) == stamp;
    catch
        tf = false;                              % being renamed aside by another session this instant
    end
end
end

function work = localOwnFolder(folder, kind)
%LOCALOWNFOLDER A new, empty folder of this call's own beside folder ("" when none can be made): the write probe.
work = "";
try
    [~, u] = fileparts(tempname);
    w = folder + "." + kind + "-" + string(u);
    [ok, ~] = mkdir(w);                          % creates the parents; a unique name, so no other session's
    if ~ok, return, end
    probe = fullfile(w, ".write-probe");
    fid = fopen(probe, 'w');
    if fid < 0
        localRemove(w);
        return
    end
    fclose(fid);
    delete(probe);
    work = w;
catch
    work = "";
end
end

function tf = localMove(src, dst)
%LOCALMOVE Rename src to dst; false when dst exists (or the rename fails), never a move INTO dst.
%   movefile would move src into an existing folder dst; Files.move refuses it (FileAlreadyExists).
tf = false;
try
    java.nio.file.Files.move(java.io.File(char(src)).toPath(), java.io.File(char(dst)).toPath(), ...
        javaArray('java.nio.file.CopyOption', 0));
    tf = true;
catch
end
end

function localDiscard(folder, stamp)
%LOCALDISCARD Rename a stale or incomplete folder aside (atomic) and remove it; leave a complete one of this digest.
if ~isfolder(folder) || localComplete(folder, stamp)
    return
end
[~, u] = fileparts(tempname);
aside = folder + ".stale-" + string(u);
if localMove(folder, aside)
    try
        localRemove(aside);
    catch
        % another session still reads a file of it (Windows): it is out of the way all the same
    end
end
end

function localWrite(file, text, unit)
%LOCALWRITE The marker file; refuses before writing to a bad file id.
[fid, why] = fopen(file, 'w');
if fid < 0
    NonGravForces.fail(unit, "dataArchive", "cannot write the marker %s (%s) -> make the pool's cache/ or tempdir writable", file, why);
end
closer = onCleanup(@() fclose(fid));
fwrite(fid, text);
end

function h = localSha256(file, unit)
%LOCALSHA256 The SHA-256 of the file's bytes, lower-case hex.
[fid, why] = fopen(file, 'r');
if fid < 0
    NonGravForces.fail(unit, "dataArchive", "cannot open the archive %s to hash it (%s) -> the file is unreadable; place it again", file, why);
end
closer = onCleanup(@() fclose(fid));
md = java.security.MessageDigest.getInstance('SHA-256');
md.update(fread(fid, Inf, '*uint8'));
h = string(lower(reshape(dec2hex(typecast(md.digest(), 'uint8'), 2)', 1, [])));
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
