function front = optionsFront()
%OPTIONSFRONT The options front and engine file of NonGravForces, for tOptionsEngine.
%
%   tests/tOptionsEngine.m is carried word for word by every astrobayer toolbox. It learns
%   here, from the one repository-specific file of the options tests, which front function
%   it exercises, where this repository's copy of the common engine lies, and the first
%   component of the identifiers the engine raises. No test of its own: tOptionsEngine
%   calls it in its setup.
%
% OUTPUT ARGUMENTS
%   front  1x1  struct  -  .fn (1,1) function_handle, .engine (1,1) string, .prefix (1,1) string
%
% Created 2026-12-17 by Claude Fable 5.2 (Anthropic), 21:30 UTC.

root = fileparts(fileparts(mfilename('fullpath')));
front.fn = @NonGravForces.optionSet;
front.engine = string(fullfile(root, '+NonGravForces', 'private', 'optionsEngine.m'));
front.prefix = "NonGravForces";
end
