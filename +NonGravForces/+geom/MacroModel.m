classdef MacroModel
%MACROMODEL Panel ("macro") geometry of a spacecraft, frozen and validated once.
%
%   mm = NonGravForces.geom.MacroModel(panels, 'Name', "GRACE-C", 'Inertia', I)
%   s  = mm.silhouetteDefect()     % 3x1; zero for any closed body
%
%   Validation at construction is the ONLY validation: kernels trust the
%   packed arrays. Energy closure |a+s+d-1| <= 1e-6 in both bands, unit
%   normals to 1e-5 (the handbook prints sin/cos 50 deg to six digits, whose
%   norm is 1 - 7.3e-7, measured): the packed N holds the normals RENORMALISED to
%   unit length (HANDOVER O-2: the printed digits are a truncation of a unit
%   vector, so one renormalisation here restores the authority's intent and no
%   kernel renormalises), while panels(k).normal keeps the value as given;
%   positive finite areas; finite centroids or all-NaN. Vertices, when given:
%   finite 3xV with V >= 3, planar to 1 mm about the normal, wound
%   counter-clockwise (a clockwise polygon is refused, never flipped), simple
%   (no two edges cross or touch; convex or not: geom.selfShadow handles both),
%   a finite centroid_m within 5 cm of the polygon's area centroid (rule R1),
%   and a polygon area within 5 % of area_m2 (the polygons are derived from
%   exterior dimensions, the areas are the printed authority).
%
% INPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   panels   1xN   struct  -      one element per surface element, with the fields
%     name        string     label
%     kind        string     "plate", the only kind a kernel consumes; any other value
%                            ("cylinder", "sphere") is refused (unsupportedKind)
%     area_m2     1x1 double m^2, area (the authority for every force)
%     normal      3x1 double outward unit normal, body frame
%     centroid_m  3x1 double m, application point, body frame (torques,
%                            self-shadowing); NaN if unknown
%     absVis, specVis, diffVis   visible band, must sum to 1
%     emisIR, specIR, diffIR     infrared band, must sum to 1
%     group       string     "bus" | "array" | "boom" (informational)
%   and OPTIONALLY
%     vertices_m  3xV double m, corners of the plate polygon, body frame, wound
%                            counter-clockwise about the outward normal, V >= 3;
%                            used ONLY by geom.selfShadow (occlusion). Absent or
%                            empty: no ray casting possible for this model.
%     heatCapacity_J_m2K 1x1 double J/(m^2 K), heat capacity per unit area of the wall
%                            behind the surface, positive and finite; used ONLY by
%                            geom.thermalState "transient". NaN or empty if unknown.
%     internalShare 1x1 double share of the internal dissipation radiated through
%                            this plate; given on every plate or on none, >= 0,
%                            summing to 1 (geom.thermalState 'InternalShare'). NaN or
%                            empty on every plate counts as not given.
%   A field `alpha` (a per-panel accommodation coefficient) is ignored when present:
%   the accommodation is the environment's (kernel.accommodation; HANDOVER O-23).
%
% NAME-VALUE ARGUMENTS
%   The properties below are read-only once built; these are how they are SET at construction.
%   The names are PascalCase where the properties they fill are camelCase.
%
%   Name             Size  Type    Units      Description
%   ----             ----  ----    -----      -----------
%   Name             1x1   string  -          Model label, e.g. "GRACE-C"; default ""
%   Inertia          3x3   double  kg m^2     Inertia tensor about the CoM, body frame; default NaN(3).
%                                             Required by kernel.bodyTorques' gravity-gradient term.
%   CentreOfMass     3x1   double  m          CoM in the body frame, whose ORIGIN for GRACE-FO is the
%                                             accelerometer proof mass; default zeros. Read by the
%                                             torque reduction as the point moments are taken about.
%   ProofMassOffset  3x1   double  m          CG -> proof mass, body frame; default zeros. This is the
%                                             `dr` of sensor.Electrostatic's CoM-coupling term, and it
%                                             is NOT the negative of CentreOfMass in general: the two
%                                             are independent statements about the same geometry, and
%                                             a model that carries one need not carry the other.
%   Reference        1x1   string  -          Provenance of the numbers, e.g. "JPL D-56935 Tab.4";
%                                             default "". Carried into provenance, never computed with.
%   Mass_kg          1x1   double  kg         Spacecraft mass, positive and finite; default NaN (unknown:
%                                             a Model built on this macro model then needs 'Mass').
%                                             MAS1B is COLD-GAS TANK mass, not this: see io.massModel.
%
% OUTPUT ARGUMENTS
%   Name  Size  Type                           Units  Description
%   ----  ----  ----                           -----  -----------
%   mm    1x1   NonGravForces.geom.MacroModel  -      the validated, packed model (PROPERTIES below)
%
% PROPERTIES (read-only)
%   name        string
%   n           double     number of elements (plates)
%   panels      struct     as given, validated
%   A           1xN double m^2, areas
%   N           3xN double unit outward normals, body frame (renormalised; see above)
%   C           3xN double m, centroids, body frame (NaN allowed)
%   optVis      3xN double [abs; spec; diff] visible
%   optIR       3xN double [emis; spec; diff] infrared
%   V           1xN cell   m, vertices (3xV each, body frame) or empty cells
%   hasVertices logical    every panel carries vertices
%   heatCapacity_J_m2K 1xN double J/(m^2 K), NaN where unknown
%   heatCapacity       1xN double DEPRECATED name of heatCapacity_J_m2K (same value; reading it
%                      warns NonGravForces:MacroModel:deprecatedName; removed in 2.0.0)
%   internalShare 1xN double internal dissipation shares, NaN where not given
%   mass_kg     1x1 double kg, spacecraft mass, NaN if not given
%   inertia     3x3 double kg m^2, about the CoM, body frame (NaN if not given)
%   centreOfMass    3x1 double m, body frame (origin = ACC proof mass for GRACE-FO)
%   proofMassOffset 3x1 double m, body frame, CG -> proof mass (CoM-coupling term, LP-7)
%   reference   string     source of the numbers
%   inertia, centreOfMass and proofMassOffset carry no unit suffix; their units are the ones
%   in this table (a rename is left to the next MAJOR release).
%
% METHODS
%   s = silhouetteDefect(obj)  m^2, sum_k A_k n_k, the area-weighted sum of the outward normals, 3x1
%                              in the body frame. It is ZERO for ANY closed body, convex or not
%                              (the divergence theorem), so it is the one-line check that a panel
%                              set closes: a non-zero value means the areas do not enclose a
%                              volume -- a missing face, a normal pointing inward, or printed
%                              areas that do not close on each other (the GRACE/GRACE-FO tables:
%                              0.14 m^2 along z). It is a DIAGNOSTIC and no force reads it;
%                              geom.graceFO's and geom.grace's tests assert its exact value.
%
% ACCURACY
%   Nothing is computed beyond packing and validation: the packed normals differ from the given
%   ones by the renormalisation (at most 1e-5, the acceptance bound; 7.3e-7 on the handbook
%   digits), and the tolerances of the checks are the ones stated above.
%
% ERRORS
%   NonGravForces:MacroModel:inputPanels      missing field; an area not finite and positive; a
%                                             heatCapacity_J_m2K <= 0 or infinite; internalShare invalid
%   NonGravForces:MacroModel:inputMass        'Mass_kg' neither NaN nor positive and finite (raised
%                                             inputPanels until 1.1.0)
%   NonGravForces:MacroModel:unsupportedKind  a panel whose kind is not "plate"
%   NonGravForces:MacroModel:inputEnergy      a+s+d ~= 1 in a band
%   NonGravForces:MacroModel:inputNormal      non-unit normal
%   NonGravForces:MacroModel:inputVertices    vertices not 3xV, not planar, area off by > 5 %, wound
%                                             clockwise, self-intersecting, or centroid_m > 5 cm from
%                                             the polygon centroid
%
% WARNINGS
%   NonGravForces:MacroModel:deprecatedName   the deprecated property heatCapacity was read
%
% REFERENCES
%   HANDOVER O-2 (normals renormalised once), O-23 (per-panel alpha removed), rule R1 (centroid
%   from the polygon); Wen et al. (2019) JPL D-56935 Tab. 4-5 for the GRACE-FO instance.
%
% EXAMPLE
%   mm = NonGravForces.geom.graceFO("C"); mm.silhouetteDefect()  % [0; 0; 0.14]: the printed areas do not close
%
% See also NonGravForces.geom.graceFO, NonGravForces.geom.boxWing, NonGravForces.geom.selfShadow.
%
% KEYWORDS macro model panels geometry optical properties vertices
% Created 2026-08-27 by Claude Fable 5 (Anthropic); vertices and heat capacity 2026-09-07 by Claude Fable 5.1; mass and internal shares, alpha removed 2026-09-15 by Claude Opus 5; units, kind check and heatCapacity_J_m2K 2026-12-05 by Claude Opus 5.5.
    properties (SetAccess = private)
        name (1,1) string = ""
        n (1,1) double = 0
        panels struct
        A double
        N double
        C double
        optVis double
        optIR double
        V cell
        hasVertices (1,1) logical = false
        heatCapacity_J_m2K double
        internalShare double
        mass_kg (1,1) double = NaN
        inertia (3,3) double = nan(3)
        centreOfMass (3,1) double = zeros(3,1)
        proofMassOffset (3,1) double = zeros(3,1)
        reference (1,1) string = ""
    end
    properties (Dependent, Hidden)
        heatCapacity        % deprecated since 1.1.0, removed in 2.0.0 -> heatCapacity_J_m2K
    end
    methods
        function obj = MacroModel(panels, nv)
            arguments
                panels (1,:) struct
                nv.Name (1,1) string = ""
                nv.Inertia (3,3) double = nan(3)
                nv.CentreOfMass (3,1) double = zeros(3,1)
                nv.ProofMassOffset (3,1) double = zeros(3,1)
                nv.Reference (1,1) string = ""
                nv.Mass_kg (1,1) double = NaN
            end
            req = ["name","kind","area_m2","normal","centroid_m","absVis","specVis","diffVis","emisIR","specIR","diffIR","group"];
            missing = setdiff(req, string(fieldnames(panels)));
            if ~isempty(missing)
                NonGravForces.fail("MacroModel", "inputPanels", "panel struct lacks %s -> add the fields", strjoin(missing, ", "));
            end
            nPlates = numel(panels);
            kinds = arrayfun(@(p) string(p.kind), panels);
            if any(kinds ~= "plate")
                k = find(kinds ~= "plate", 1);
                NonGravForces.fail("MacroModel", "unsupportedKind", "panel '%s' has kind ""%s"", which no kernel consumes -> model the element as plates of kind ""plate""", panels(k).name, kinds(k));
            end
            A = [panels.area_m2]; normals = reshape([panels.normal], 3, nPlates); C = reshape([panels.centroid_m], 3, nPlates);
            if any(~isfinite(A)) || any(A <= 0)
                NonGravForces.fail("MacroModel", "inputPanels", "areas must be finite and positive -> check panel %d", find(~(isfinite(A) & A > 0), 1));
            end
            nn = sqrt(sum(normals.^2, 1));
            if any(abs(nn - 1) > 1e-5)
                NonGravForces.fail("MacroModel", "inputNormal", "normal of panel %d has norm %.3e -> normalise it", find(abs(nn-1) > 1e-5, 1), nn(find(abs(nn-1)>1e-5,1)));
            end
            normals = normals ./ nn;                       % packed normals are exactly unit (O-2); panels keep the printed value
            [oV, oI] = localCheckOptics(panels);
            V = localCheckVertices(panels, A, normals, C);
            hc = localOptionalRow(panels, 'heatCapacity_J_m2K');
            hcBad = ~(isnan(hc) | (isfinite(hc) & hc > 0));  % Inf is no heat capacity: thermalState refused it only later
            if any(hcBad)
                NonGravForces.fail("MacroModel", "inputPanels", "heatCapacity_J_m2K must be positive and finite, or NaN -> check panel %d", find(hcBad, 1));
            end
            share = localOptionalRow(panels, 'internalShare');
            if any(isfinite(share)) && ~(all(isfinite(share)) && all(share >= 0) && abs(sum(share) - 1) <= 1e-9)
                NonGravForces.fail("MacroModel", "inputPanels", "internalShare must be given on every panel or on none, non-negative, summing to 1 -> got a sum of %.6g", sum(share(isfinite(share))));
            end
            if ~(isnan(nv.Mass_kg) || (isfinite(nv.Mass_kg) && nv.Mass_kg > 0))
                NonGravForces.fail("MacroModel", "inputMass", "'Mass_kg' must be a positive finite mass or NaN (unknown) -> got %g", nv.Mass_kg);
            end
            obj.name = nv.Name; obj.n = nPlates; obj.panels = panels; obj.A = A; obj.N = normals; obj.C = C;
            obj.optVis = oV; obj.optIR = oI; obj.V = V; obj.hasVertices = all(~cellfun(@isempty, V));
            obj.internalShare = share; obj.mass_kg = nv.Mass_kg;
            obj.heatCapacity_J_m2K = hc;
            obj.inertia = nv.Inertia; obj.centreOfMass = nv.CentreOfMass; obj.proofMassOffset = nv.ProofMassOffset; obj.reference = nv.Reference;
        end
        function s = silhouetteDefect(obj)
            %SILHOUETTEDEFECT sum_k A_k n_k [m^2]; zero for any closed body, convex or not.
            s = sum(obj.A .* obj.N, 2);
        end
        function hc = get.heatCapacity(obj)
            % The deprecated name of heatCapacity_J_m2K (since 1.1.0; removed in 2.0.0).
            warning("NonGravForces:MacroModel:deprecatedName", "'heatCapacity' is deprecated since 1.1.0 and will be removed in 2.0.0 -> use 'heatCapacity_J_m2K'");
            hc = obj.heatCapacity_J_m2K;
        end
    end
end

function [oV, oI] = localCheckOptics(panels)
% The optical coefficients packed per band (3xN), each band closing to 1e-6.
oV = [[panels.absVis]; [panels.specVis]; [panels.diffVis]];
oI = [[panels.emisIR]; [panels.specIR]; [panels.diffIR]];
if any(abs(sum(oV,1) - 1) > 1e-6)
    k = find(abs(sum(oV,1)-1) > 1e-6, 1);
    NonGravForces.fail("MacroModel", "inputEnergy", "visible a+s+d = %.4f on panel '%s' -> the transcription is wrong", sum(oV(:,k)), panels(k).name);
end
if any(abs(sum(oI,1) - 1) > 1e-6)
    k = find(abs(sum(oI,1)-1) > 1e-6, 1);
    NonGravForces.fail("MacroModel", "inputEnergy", "infrared e+s+d = %.4f on panel '%s' -> the transcription is wrong", sum(oI(:,k)), panels(k).name);
end
end

function V = localCheckVertices(panels, A, normals, C)
% The optional vertices, one cell per plate (empty where absent). Five checks per polygon: finite 3xV with
% V >= 3; planar to 1 mm about the normal; wound counter-clockwise; simple (no crossing or touching edges);
% centroid_m (when finite) within 5 cm of the polygon's area centroid; polygon area within 5 % of area_m2.
nPlates = numel(panels);
V = cell(1, nPlates);
if ~isfield(panels, 'vertices_m'), return, end
for k = 1:nPlates
    vk = panels(k).vertices_m;
    if isempty(vk), continue; end
    if ~(ismatrix(vk) && size(vk, 1) == 3 && size(vk, 2) >= 3 && all(isfinite(vk(:))))
        NonGravForces.fail("MacroModel", "inputVertices", "vertices_m of panel '%s' must be a finite 3xV array with V >= 3 -> one corner per column", panels(k).name);
    end
    ctr = mean(vk, 2);
    off = normals(:, k)' * (vk - ctr);
    if any(abs(off) > 1e-3)
        NonGravForces.fail("MacroModel", "inputVertices", "vertices_m of panel '%s' are %.1f mm off the plane of its normal -> fix the polygon or the normal", panels(k).name, 1e3 * max(abs(off)));
    end
    [x, y] = planeCoordinates(vk, normals(:, k));
    signedArea = 0.5 * sum(x .* circshift(y, -1) - circshift(x, -1) .* y);
    if signedArea <= 0
        NonGravForces.fail("MacroModel", "inputVertices", "vertices_m of panel '%s' are wound clockwise about the outward normal -> reverse the column order", panels(k).name);
    end
    if localSelfIntersects(x, y)
        NonGravForces.fail("MacroModel", "inputVertices", "vertices_m of panel '%s' form a self-intersecting polygon -> order the corners along the boundary (a simple polygon; convex or not)", panels(k).name);
    end
    if all(isfinite(C(:, k)))
        cPoly = localCentroid(vk, normals(:, k));
        if norm(cPoly - C(:, k)) > 0.05
            NonGravForces.fail("MacroModel", "inputVertices", "centroid_m of panel '%s' is %.2f m from the centroid of its polygon -> one of the two is wrong (rule R1: derive the centroid from the polygon)", panels(k).name, norm(cPoly - C(:, k)));
        end
    end
    if abs(signedArea - A(k)) / A(k) > 0.05
        NonGravForces.fail("MacroModel", "inputVertices", "polygon area %.4f m^2 of panel '%s' differs from area_m2 %.4f by more than 5 %% -> the polygon does not describe this plate", signedArea, panels(k).name, A(k));
    end
    V{k} = vk;
end
end

function row = localOptionalRow(panels, field)
% One optional scalar per plate as a 1xN row, NaN where the field is absent or empty.
row = nan(1, numel(panels));
if ~isfield(panels, field), return, end
for k = 1:numel(panels)
    if ~isempty(panels(k).(field)), row(k) = panels(k).(field); end
end
end

function c = localCentroid(v, n)
% Area centroid of a planar polygon by a triangle fan from the first corner, each triangle's area SIGNED
% about the normal n: exact for any simple polygon, convex or not (unsigned areas, used until 2026-12-04,
% are exact only when the polygon is star-shaped about its first corner).
c = zeros(3, 1); a = 0;
for i = 2:size(v, 2) - 1
    tri = [v(:, 1), v(:, i), v(:, i + 1)];
    ai = 0.5 * (n' * cross(tri(:, 2) - tri(:, 1), tri(:, 3) - tri(:, 1)));
    c = c + ai * mean(tri, 2); a = a + ai;
end
c = c / a;
end

function tf = localSelfIntersects(x, y)
% True when two non-adjacent edges of the closed polygon (x, y) cross properly (each separates the
% other's end points, with a margin of 1e-12 of the edge lengths) or touch end to edge. O(V^2).
nV = numel(x); tf = false;
o = @(ax, ay, bx, by, cx, cy) (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);
L = max(hypot(x - circshift(x, -1), y - circshift(y, -1)));
tol = 1e-12 * L^2;
for i = 1:nV
    i2 = mod(i, nV) + 1;
    for j = i + 2:nV
        j2 = mod(j, nV) + 1;
        if j2 == i, continue; end                         % adjacent through the closing edge
        o1 = o(x(i), y(i), x(i2), y(i2), x(j), y(j));  o2 = o(x(i), y(i), x(i2), y(i2), x(j2), y(j2));
        o3 = o(x(j), y(j), x(j2), y(j2), x(i), y(i));  o4 = o(x(j), y(j), x(j2), y(j2), x(i2), y(i2));
        if o1 * o2 < 0 && o3 * o4 < 0 && min(abs([o1 o2 o3 o4])) > tol
            tf = true; return
        end
        % an end point lying on the other (non-adjacent) edge
        if localOnSegment(x(j), y(j), x(i), y(i), x(i2), y(i2), o1, tol) || localOnSegment(x(j2), y(j2), x(i), y(i), x(i2), y(i2), o2, tol) || ...
           localOnSegment(x(i), y(i), x(j), y(j), x(j2), y(j2), o3, tol) || localOnSegment(x(i2), y(i2), x(j), y(j), x(j2), y(j2), o4, tol)
            tf = true; return
        end
    end
end
end

function tf = localOnSegment(px, py, ax, ay, bx, by, orient, tol)
% p lies on the segment a-b: collinear (|orientation| <= tol) and between the end points.
tf = abs(orient) <= tol && (px - ax) * (px - bx) + (py - ay) * (py - by) <= 0;
end
