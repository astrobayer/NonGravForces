function v = toolboxVersion(format)
%TOOLBOXVERSION Semantic version of NonGravForces - the single authority.
%
%   v = NonGravForces.toolboxVersion            % struct
%   s = NonGravForces.toolboxVersion("string")  % "1.1.0", a string
%   c = NonGravForces.toolboxVersion("char")    % '1.1.0', a char row
%
%   THE NUMERIC FIELDS ARE THE AUTHORITY AND THE STRING IS COMPOSED FROM THEM
%   (rule R1): an edit changes major/minor/patch below and nothing else. Every
%   copy of the version elsewhere (Contents.m, README.md, html footers) and
%   the release date (.date against the date of Contents.m's "% Version" line)
%   are compared against this function by tools/auditPackage.py; tests compare, never
%   pin a literal.
%
%   WHAT THE THREE COMPONENTS MEAN: MAJOR is a breaking interface, MINOR is added
%   functionality, PATCH is a fix (astrobayer/ci-actions VERSIONING.md is the
%   authority; this help states the rule, it does not own it).
%   Changed 2026-09-21: before, the minor counted the levels delivered and the patch
%   a HANDOVER amendment (HANDOVER Part I keeps that record).
%
% INPUT ARGUMENTS
%   Name     Size  Type   Units  Description
%   ----     ----  ----   -----  -----------
%   format   1x1   string -      "struct" (default), "string" or "char".
%
% OUTPUT ARGUMENTS
%   Name     Size  Type   Units  Description
%   ----     ----  ----   -----  -----------
%   v        1x1   struct -      .major .minor .patch (uint16), .semantic
%                                (string, composed), .date (string, ISO: the
%                                release date), .concept (uint8, 3 = this
%                                redesign), .model (string: authoring model of
%                                this revision).
%                                With "string": the string "1.1.0"; with "char":
%                                the char row '1.1.0'. Changed 1.1.0: "string"
%                                returned a char until then; "char" keeps that form.
%
% ACCURACY
%   Not applicable: the version is a stated fact, not a computed value.
%
% ERRORS
%   MATLAB:validators:mustBeMember   Unknown format keyword.
%
% REFERENCES
%   astrobayer/ci-actions VERSIONING.md (semantic versioning, owner's ruling 2026-09-21).
%
% EXAMPLE
%   NonGravForces.toolboxVersion("string")
%
% See also NonGravForces.dependencyReport.
%
% KEYWORDS version semver
% Created 2026-08-27 by Claude Fable 5 (Anthropic); re-based 2026-09-06 by Claude Fable 5.1 (Anthropic).
arguments
    format (1,1) string {mustBeMember(format, ["struct","string","char"])} = "struct"
end
major = uint16(4); minor = uint16(0); patch = uint16(1);
v = struct('major', major, 'minor', minor, 'patch', patch, ...
           'semantic', string(sprintf('%d.%d.%d', major, minor, patch)), ...
           'date', "2026-12-18", 'concept', uint8(3), ...
           'model', "Claude Fable 5.2 (Anthropic)");
if format == "string"
    v = v.semantic;
elseif format == "char"
    v = char(v.semantic);
end
end
