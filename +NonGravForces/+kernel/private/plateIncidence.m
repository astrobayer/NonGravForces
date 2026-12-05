function [gamma, l, tdir, theta] = plateIncidence(Nrm, v)
%PLATEINCIDENCE Incidence of a gas stream on every plate: cosine, sine, tangential direction, angle.
%
%   [gamma, l, tdir, theta] = plateIncidence(Nrm, v)
%
%   For plate k with outward unit normal n_k and the unit direction v of the
%   satellite's velocity relative to the gas: gamma = n_k . v, l = |n_k x v|
%   (so theta = atan2(l, gamma) is well conditioned at 0 and 180 deg), and the
%   unit tangential part of the gas stream g = -v,
%       t_k = (-v + gamma n_k) / l,
%   set to 0 where l = 0 (edge-on or head-on: no tangential direction, and the
%   tangential coefficient vanishes there). Shared by kernel.dragPanelForce and
%   kernel.partials, which must form exactly the same geometry.
%
% INPUT ARGUMENTS
%   Name   Size  Type    Units  Description
%   ----   ----  ----    -----  -----------
%   Nrm    3xN   double  -      Outward unit plate normals, body frame (MacroModel.N)
%   v      3xK   double  -      Unit direction of the velocity relative to the gas, body frame
%
% OUTPUT ARGUMENTS
%   Name   Size   Type    Units  Description
%   ----   ----   ----    -----  -----------
%   gamma  NxK    double  -      cos theta = n . v
%   l      NxK    double  -      sin theta = |n x v|
%   tdir   3xNxK  double  -      Unit tangential stream direction, 0 where l = 0
%   theta  NxK    double  rad    Incidence angle in [0, pi]
%
% ERRORS
%   none (the callers validate their inputs)
%
% KEYWORDS private incidence plate tangential direction
% Created 2026-12-05 by Claude Opus 5.5 (Anthropic), from the loop dragPanelForce and partials each carried.
N = size(Nrm, 2); K = size(v, 2);
gamma = Nrm' * v;                                   % NxK
l = zeros(N, K); tdir = zeros(3, N, K);
for k = 1:N
    nk = Nrm(:, k);
    cr = [nk(2) * v(3, :) - nk(3) * v(2, :); nk(3) * v(1, :) - nk(1) * v(3, :); nk(1) * v(2, :) - nk(2) * v(1, :)];
    l(k, :) = vecnorm(cr);
    t = -v + gamma(k, :) .* nk;                     % tangential part of the gas stream g = -v (unnormalised, norm l)
    ok = l(k, :) > 0;
    t(:, ok) = t(:, ok) ./ l(k, ok);
    t(:, ~ok) = 0;                                  % edge-on or head-on: no tangential direction
    tdir(:, k, :) = reshape(t, 3, 1, K);
end
theta = atan2(l, gamma);
end
