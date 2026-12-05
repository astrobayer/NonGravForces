function [epoch, lla, rho, aux] = readSwarmDensity(files, options)
%READSWARMDENSITY DEPRECATED since 1.1.0, removed in 2.0.0: use NonGravForces.io.readHapiDensity.
%
%   [epoch, lla, rho, aux] = NonGravForces.io.readSwarmDensity(file)
%   [epoch, lla, rho, aux] = NonGravForces.io.readSwarmDensity(files, 'TimeRange', [mjd0 mjd1])
%
%   The old name of NonGravForces.io.readHapiDensity, which reads TOLEOS's CHAMP,
%   GRACE and GRACE-FO densities as well as Swarm's, so the name said less than the
%   function does. This forwarder warns once per call and returns exactly what
%   readHapiDensity returns (aux.provenance names io.readHapiDensity). Its errors
%   keep the old identifiers NonGravForces:readSwarmDensity:<mnemonic>, so a caller
%   that catches them behaves as before.
%
% INPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   files    1xF   string  -      As NonGravForces.io.readHapiDensity
%
% NAME-VALUE ARGUMENTS
%   Name        Size  Type    Units     Description
%   ----        ----  ----    -----     -----------
%   TimeRange   1x2   double  MJD(UTC)  As NonGravForces.io.readHapiDensity. Default [].
%
% OUTPUT ARGUMENTS
%   Name     Size  Type    Units      Description
%   ----     ----  ----    -----      -----------
%   epoch    1x1   struct  -          As NonGravForces.io.readHapiDensity (UTC epochs)
%   lla      3xK   double  rad,rad,m  As NonGravForces.io.readHapiDensity
%   rho      1xK   double  kg/m^3     As NonGravForces.io.readHapiDensity
%   aux      1x1   struct  -          As NonGravForces.io.readHapiDensity
%
% ACCURACY
%   Those of NonGravForces.io.readHapiDensity; the forwarder changes no value.
%
% ERRORS
%   NonGravForces:readSwarmDensity:<mnemonic>   every NonGravForces:readHapiDensity:<mnemonic>,
%                                               same message, under the old identifier
%   MATLAB:validators:mustBeFile                a file does not exist
%   WARNINGS: NonGravForces:readSwarmDensity:deprecatedName   on every call
%
% EXAMPLE
%   root = fileparts(which('setupNonGravForces'));
%   f = fullfile(root, 'data', 'samples', 'swarm', 'SW_OPER_DNSBPOD_2_2020-01-01_2020-01-03.csv');
%   [ep, lla, rho, aux] = NonGravForces.io.readHapiDensity(f);   % not readSwarmDensity
%
% See also NonGravForces.io.readHapiDensity.
%
% KEYWORDS deprecated Swarm density HAPI forwarder
% Created 2026-10-27 by Claude Opus 5.5 (Anthropic); a forwarder since 2026-12-05 (Claude Opus 5.5, Anthropic).
arguments
    files (1,:) string {mustBeNonempty, mustBeFile}
    options.TimeRange double = []
end
warning("NonGravForces:readSwarmDensity:deprecatedName", "'readSwarmDensity' is deprecated since 1.1.0 and will be removed in 2.0.0 -> use 'readHapiDensity'");
try
    [epoch, lla, rho, aux] = NonGravForces.io.readHapiDensity(files, 'TimeRange', options.TimeRange);
catch err
    prefix = "NonGravForces:readHapiDensity:";
    if ~startsWith(err.identifier, prefix)
        rethrow(err);
    end
    % the message verbatim: escaped so that fail's sprintf reproduces it character for character
    NonGravForces.fail("readSwarmDensity", extractAfter(err.identifier, prefix), ...
        replace(replace(string(err.message), "\", "\\"), "%", "%%"));
end
end
