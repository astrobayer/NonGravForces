function [sRatio, mass] = speciesSpeedRatio(U, T_K)
%SPECIESSPEEDRATIO Speed ratio of each MSIS species, s_j = U / sqrt(2 kB T / m_j).
%
%   [sRatio, mass] = speciesSpeedRatio(U, T_K)
%
%   One speed ratio per species from its own molecular mass (never from a mean
%   molar mass: that form is -24 % at 100 deg incidence). Shared by
%   kernel.dragPanelForce and kernel.partials, which must use the same ratio.
%
% INPUT ARGUMENTS
%   Name   Size  Type    Units  Description
%   ----   ----  ----    -----  -----------
%   U      1xK   double  m/s    Speed relative to the gas
%   T_K    1xK   double  K      Gas kinetic temperature
%
% OUTPUT ARGUMENTS
%   Name    Size  Type    Units  Description
%   ----    ----  ----    -----  -----------
%   sRatio  8xK   double  -      Speed ratio per species, const.speciesName order
%   mass    1x8   double  kg     Mass of one molecule of each species
%
% ERRORS
%   none (the callers validate their inputs)
%
% KEYWORDS private speed ratio species molecular mass
% Created 2026-12-05 by Claude Opus 5.5 (Anthropic), from the lines dragPanelForce and partials each carried.
c = NonGravForces.const();
mass = c.speciesMass / c.NA;                        % kg per molecule, 1x8
sRatio = U ./ sqrt(2 * c.kB * T_K ./ mass(:));      % 8xK
end
