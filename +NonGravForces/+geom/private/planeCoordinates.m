function [px, py, e1, e2] = planeCoordinates(V, n)
%PLANECOORDINATES A planar polygon in 2-D in its own plane: first edge along x, n x e1 along y.
%
%   [px, py, e1, e2] = planeCoordinates(V, n)
%
%   PRIVATE to +geom (geom.MacroModel's vertex checks, geom.selfShadow's ray cast). V is 3xV (corners,
%   body frame, m), n the unit normal; e1 = the unit first edge V(:,2) - V(:,1), e2 = n x e1, so a polygon
%   wound counter-clockwise about n is counter-clockwise in (px, py). px, py are 1xV, origin V(:,1).
%
% Created 2026-12-05 by Claude Opus 5.5 (Anthropic), moved here unchanged from both units.
e1 = V(:, 2) - V(:, 1); e1 = e1 / norm(e1); e2 = cross(n, e1);
px = e1' * (V - V(:, 1)); py = e2' * (V - V(:, 1));
end
