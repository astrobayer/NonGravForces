function p = provenance(unit, options)
%PROVENANCE Metadata record that travels with every NonGravForces result (rule R2).
%
%   p = NonGravForces.provenance("Model.accel")
%   p = NonGravForces.provenance("io.readACC1B", 'Files', files, 'Options', opts)
%
%   A result without provenance cannot be audited. The record answers: which
%   toolbox version, which dependency versions, which option hash, which data
%   files, which warnings, when. Two results may be combined only if their
%   provenance is compatible (see NonGravForces.app.forceBudget for an example).
%
% INPUT ARGUMENTS
%   Name      Size  Type    Units  Description
%   ----      ----  ----    -----  -----------
%   unit      1x1   string  -      Producing unit, qualified inside the package
%
% NAME-VALUE ARGUMENTS
%   Files     1xN   string  -      Data files consumed (default empty)
%   Options   1x1   struct  -      Resolved options; hashed (default empty)
%   Warnings  1xN   string  -      Warning identifiers issued (default empty)
%   Note      1x1   string  -      Free text (default "")
%
% OUTPUT ARGUMENTS
%   Name      Size  Type    Units  Description
%   ----      ----  ----    -----  -----------
%   p         1x1   struct  -      .unit .toolboxVersion .dependencies (name,
%                                  version; cached per session) .optionHash
%                                  (string, 8 hex) .files
%                                  .warnings .note .created (datetime UTC)
%
% ACCURACY
%   .optionHash is the 32-bit FNV-1a digest of jsonencode(Options): it tells option sets
%   apart, it is not a cryptographic hash. "00000000" for no options.
%   Changed 2026-10-31: before, the product was rounded in a double and the hash was not FNV-1a.
%   The dependency versions are read ONCE per MATLAB session and cached; after
%   swapping a dependency, `clear functions` before trusting .dependencies.
%
% ERRORS
%   None of its own; MATLAB:validators:* for arguments of the wrong class or size.
%
% REFERENCES
%   HANDOVER rule R2; Fowler, Noll and Vo, FNV hash (IETF draft-eastlake-fnv).
%
% EXAMPLE
%   p = NonGravForces.provenance("env.eclipseFactor");
%
% See also NonGravForces.dependencyReport, NonGravForces.optionSet.
%
% KEYWORDS provenance metadata audit
% Created 2026-08-27 by Claude Fable 5 (Anthropic).
arguments
    unit (1,1) string
    options.Files (1,:) string = string.empty(1,0)
    options.Options struct = struct()
    options.Warnings (1,:) string = string.empty(1,0)
    options.Note (1,1) string = ""
end
% The dependency versions are read once per MATLAB session and cached: dependencyReport
% calls each dependency's version function and is far too slow to run per provenance record. A session
% that swaps a dependency underneath itself must `clear functions` to see the new version.
persistent depCache
if isempty(depCache)
    d = NonGravForces.dependencyReport('Verbose', false);
    depCache = struct('name', {d.name}, 'version', {d.version});
end
p.unit           = unit;
p.toolboxVersion = string(NonGravForces.toolboxVersion('string'));
p.dependencies   = depCache;
p.optionHash     = localHash(options.Options);
p.files          = options.Files;
p.warnings       = options.Warnings;
p.note           = options.Note;
p.created        = datetime('now', 'TimeZone', 'UTC');
end

function h = localHash(s)
% Deterministic 32-bit FNV-1a over the canonical text of the struct.
if isempty(fieldnames(s)), h = "00000000"; return; end
txt = uint8(char(jsonencode(s)));
x = uint32(2166136261);
for b = txt
    x = bitxor(x, uint32(b));
    % x * 16777619 mod 2^32, EXACTLY: 16777619 = 2^24 + 403, and x * 2^24 mod 2^32 needs only x's low byte
    % (one double product would reach 7.2e16 > 2^53 and round its low bits away).
    lo = mod(double(x) * 403, 2^32);                       % < 1.8e12: exact in double
    hi = mod(double(bitand(x, uint32(255))) * 2^24, 2^32);  % (x mod 2^8) * 2^24: exact
    x = uint32(mod(lo + hi, 2^32));
end
h = string(lower(dec2hex(x, 8)));
end
