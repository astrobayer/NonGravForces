function panels = graceBody(Lx, Hz, Wt, zNadir, zZenith, solarArrayOperating)
%GRACEBODY The eight plates shared by geom.graceFO and geom.grace: surface table, polygons, centroids.
%
%   panels = graceBody(Lx, Hz, Wt, zNadir, zZenith, solarArrayOperating)
%
%   PRIVATE to +geom. GRACE (Bettadpur 2012, Sec. I.5.3.5) and GRACE-FO (JPL D-56935 Table 5) print the
%   same surface table digit for digit, and both bodies are built from their exterior dimensions the same
%   way; only the dimensions and the height of the origin differ. Each caller documents its own source.
%
%   Lx, Hz, Wt    length, height and zenith width of the bus [m]
%   zNadir        z of the nadir plane in the body frame [m] (+Z is nadir)
%   zZenith       z of the zenith plane [m]
%   solarArrayOperating  true: array absVis 0.65 / diffVis 0.30; false: 0.72 / 0.23 (the printed 0.30
%                 would sum to 1.07, a handbook defect)
%
%   panels        1x8 struct in MacroModel's panel layout, with vertices_m wound counter-clockwise about
%                 the outward normal and centroid_m the area centroid of that polygon
%
% Created 2026-12-05 by Claude Opus 5.5 (Anthropic), moved here unchanged from geom.graceFO and geom.grace.
s50 = 0.766044; c50 = 0.642787;     % sin/cos 50 deg as printed (MacroModel renormalises the packed normals)
if solarArrayOperating, aV = 0.65; dV = 0.30; else, aV = 0.72; dV = 0.23; end
wInner = 0.2282913 / Lx;            % underside of the overhang (printed area / length)
tCross = Hz / s50;                  % slant length from the zenith edge to the nadir plane
yNadir = Wt / 2 + tCross * c50;     % nadir half-width where the flank crosses the nadir plane
% Wöske (2019) Table 6.1 layer stacks, cp*rho*h summed [J/(m^2 K)]
hcArray  = 540*2000*0.0025 + 1000*30*0.070 + 900*45*0.030;    % solar panel + insulation + honeycomb
hcKapton = 1095*1400*0.0001 + 1000*33*0.075 + 900*45*0.030;   % Kapton + insulation + honeycomb
hcTeflon = 1095*2000*0.0001;                                   % teflon (FEP) radiator foil
% name, area, normal, absVis specVis diffVis, emisIR specIR diffIR, group, heat capacity
T = { ...
 "Front",           0.9551567, [ 1; 0; 0],    0.34,0.40,0.26, 0.62,0.23,0.15, "bus",   hcKapton; ...
 "Rear",            0.9551567, [-1; 0; 0],    0.34,0.40,0.26, 0.62,0.23,0.15, "bus",   hcKapton; ...
 "StarboardOuter",  3.1554792, [0; s50;-c50], aV,0.05,dV,     0.81,0.03,0.16, "array", hcArray; ...
 "StarboardInner",  0.2282913, [0;-s50; c50], 0.34,0.40,0.26, 0.62,0.23,0.15, "bus",   hcKapton; ...
 "PortOuter",       3.1554792, [0;-s50;-c50], aV,0.05,dV,     0.81,0.03,0.16, "array", hcArray; ...
 "PortInner",       0.2282913, [0; s50; c50], 0.34,0.40,0.26, 0.62,0.23,0.15, "bus",   hcKapton; ...
 "Nadir",           6.0711120, [0; 0; 1],     0.12,0.68,0.20, 0.75,0.19,0.06, "bus",   hcTeflon; ...
 "Zenith",          2.1673620, [0; 0;-1],     aV,0.05,dV,     0.81,0.03,0.16, "array", hcArray};
% Plate polygons (body frame). Cross-section in the y-z plane: zenith edge at (+-Wt/2, zZenith),
% flank direction (sgn*c50, s50), nadir edge at (+-yNadir, zNadir), overhang end wInner beyond it.
polys = cell(8, 1);
sec = [ -yNadir, zNadir;  yNadir, zNadir;  Wt/2, zZenith;  -Wt/2, zZenith ]';     % 2x4 (y; z)
polys{1} = [ (Lx/2) * ones(1, 4); sec(1, :); sec(2, :) ];
polys{2} = [-(Lx/2) * ones(1, 4); sec(1, :); sec(2, :) ];
for sgn = [1 -1]
    a = [sgn * Wt / 2; zZenith];                       % zenith edge
    b = [sgn * yNadir; zNadir];                        % nadir edge (flank crosses the nadir plane)
    e = b + wInner * [sgn * c50; s50];                 % end of the overhang
    outer = [ -Lx/2, Lx/2, Lx/2, -Lx/2; a(1), a(1), e(1), e(1); a(2), a(2), e(2), e(2) ];
    inner = [ -Lx/2, Lx/2, Lx/2, -Lx/2; b(1), b(1), e(1), e(1); b(2), b(2), e(2), e(2) ];
    if sgn == 1, polys{3} = outer; polys{4} = inner; else, polys{5} = outer; polys{6} = inner; end
end
polys{7} = [ -Lx/2, Lx/2, Lx/2, -Lx/2; -yNadir, -yNadir, yNadir, yNadir; zNadir * ones(1, 4) ];    % nadir (+z)
polys{8} = [ -Lx/2, Lx/2, Lx/2, -Lx/2;  Wt/2,  Wt/2, -Wt/2, -Wt/2; zZenith * ones(1, 4) ];       % zenith (-z)
nPlates = size(T, 1);
panels = repmat(struct('name',"",'kind',"plate",'area_m2',0,'normal',zeros(3,1),'centroid_m',zeros(3,1), ...
    'absVis',0,'specVis',0,'diffVis',0,'emisIR',0,'specIR',0,'diffIR',0,'group',"", ...
    'vertices_m',zeros(3,0),'heatCapacity_J_m2K',NaN), 1, nPlates);
for k = 1:nPlates
    panels(k).name = T{k,1}; panels(k).area_m2 = T{k,2}; panels(k).normal = T{k,3};
    panels(k).absVis = T{k,4}; panels(k).specVis = T{k,5}; panels(k).diffVis = T{k,6};
    panels(k).emisIR = T{k,7}; panels(k).specIR = T{k,8}; panels(k).diffIR = T{k,9}; panels(k).group = T{k,10};
    panels(k).heatCapacity_J_m2K = T{k,11};
    v = localWind(polys{k}, panels(k).normal);
    panels(k).vertices_m = v;
    panels(k).centroid_m = localCentroid(v);
end
end

function v = localWind(v, nrm)
% Order the corners counter-clockwise about the outward normal (the construction above
% fixes the geometry; this fixes only the traversal direction, which MacroModel then checks).
ctr = mean(v, 2);
e1 = v(:, 1) - ctr; e1 = e1 / norm(e1); e2 = cross(nrm, e1);
ang = atan2(e2' * (v - ctr), e1' * (v - ctr));
[~, order] = sort(ang);
v = v(:, order);
end

function c = localCentroid(v)
% Area centroid of a planar polygon by a triangle fan from the first corner, with UNSIGNED triangle areas.
% Exact here: every plate is a convex quadrilateral, so the fan's triangles all lie inside it and carry
% positive area. MacroModel's own check (localCentroid there) uses SIGNED areas, exact for any simple
% polygon; using that form here would change these centroids by rounding, so it is not done.
c = zeros(3, 1); a = 0;
for i = 2:size(v, 2) - 1
    tri = [v(:, 1), v(:, i), v(:, i + 1)];
    ai = 0.5 * norm(cross(tri(:, 2) - tri(:, 1), tri(:, 3) - tri(:, 1)));
    c = c + ai * mean(tri, 2); a = a + ai;
end
c = c / a;
end
