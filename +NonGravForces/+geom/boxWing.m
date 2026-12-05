function mm = boxWing(dims, optics, options)
%BOXWING Generic box-wing macro model: a rectangular bus of six plates and optional solar-array plates.
%
%   mm = NonGravForces.geom.boxWing([Lx Ly Lz], optics)
%   mm = NonGravForces.geom.boxWing([Lx Ly Lz], optics, 'SolarArray', arr, 'Name', "MySat", 'Mass_kg', 480)
%
%   Builds a NonGravForces.geom.MacroModel for a body-frame box centred at the
%   origin with edge lengths Lx, Ly, Lz (the six plates carry outward normals
%   +-x, +-y, +-z, centroids at the face centres and four-corner polygons for
%   self-shadowing) and, optionally, one or more solar-array plates given by
%   area, unit normal and centroid (each array is one plate whose back side is
%   not modelled; add a second entry with the opposite normal for a two-sided
%   wing). Every optical coefficient is the caller's: nothing here is a
%   spacecraft.
%
% INPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   dims     1x3   double  m      [Lx Ly Lz] edge lengths of the bus, in [1e-3, 1e3] m
%   optics   1x1   struct  -      .bus and (if 'SolarArray' is given) .array, each with
%                                 fields vis (1x3 [abs spec diff], sums to 1) and
%                                 ir (1x3 [emis spec diff], sums to 1)
%
% NAME-VALUE ARGUMENTS
%   Name        Size  Type    Units  Description
%   ----        ----  ----    -----  -----------
%   SolarArray  1xP   struct  -      per array plate: .area_m2 (m^2), .normal (3x1 unit, body frame),
%                                    .centroid_m (3x1, m, body frame), optional .name; default none
%   Array       1xP   struct  -      DEPRECATED alias of SolarArray, its name until 1.1.0 (warns; removed in 2.0.0)
%   Name        1x1   string  -      Model name (default "boxWing")
%   Mass_kg     1x1   double  kg     Spacecraft mass; default NaN (unknown: a Model then needs 'Mass')
%   HeatCapacity_J_m2K 1x2 double J/(m^2 K)  [bus array] heat capacity per area
%                                    for thermalState transient; default [NaN NaN]
%
% OUTPUT ARGUMENTS
%   Name     Size  Type    Units  Description
%   ----     ----  ----    -----  -----------
%   mm       1x1   NonGravForces.geom.MacroModel  6 + P plates, polygons on the bus plates
%
% ACCURACY
%   Exact for a box: areas, normals, centroids and polygons follow from the
%   dimensions. Array plates have no polygon (their shape is not given), so a
%   model with arrays cannot be ray cast (selfShadow refuses); the bus alone can.
%
% ERRORS
%   NonGravForces:boxWing:inputDims     dims not three finite lengths in [1e-3, 1e3] m
%   NonGravForces:boxWing:inputOptics   optics lacks .bus.vis/.bus.ir (or .array.vis/.array.ir when arrays
%                                       are given), or a vis/ir triple does not have three elements
%   NonGravForces:boxWing:inputArray    an array entry lacks area_m2/normal/centroid_m, its area is not a
%                                       positive scalar, or its normal is not 3-element unit (1e-5);
%                                       both 'SolarArray' and the deprecated 'Array' given
%   NonGravForces:MacroModel:*          from the constructor: inputEnergy when a vis/ir triple does not
%                                       sum to 1, inputPanels for a non-positive or infinite
%                                       HeatCapacity_J_m2K, inputMass for an invalid Mass_kg
%
% WARNINGS
%   NonGravForces:boxWing:deprecatedName  the option 'Array' was given (use 'SolarArray')
%
% REFERENCES
%   None beyond the caller's numbers: the geometry is a box and every coefficient is an input.
%
% EXAMPLE
%   o = struct('bus', struct('vis', [0.34 0.40 0.26], 'ir', [0.62 0.23 0.15]));
%   mm = NonGravForces.geom.boxWing([3 1.9 0.7], o); mm.n            % 6
%
% See also NonGravForces.geom.MacroModel, NonGravForces.geom.graceFO.
%
% KEYWORDS box-wing macro model factory
% Created 2026-09-07 by Claude Fable 5.1 (Anthropic); 'SolarArray' 2026-12-05 by Claude Opus 5.5 (Anthropic).
arguments
    dims (1,3) double
    optics (1,1) struct
    options.SolarArray struct = struct([])
    options.Array struct = struct([])
    options.Name (1,1) string = "boxWing"
    options.Mass_kg (1,1) double = NaN
    options.HeatCapacity_J_m2K (1,2) double = [NaN NaN]
end
unit = "boxWing";
arrays = options.SolarArray;
if ~isempty(options.Array)
    warning("NonGravForces:boxWing:deprecatedName", "'Array' is deprecated since 1.1.0 and will be removed in 2.0.0 -> use 'SolarArray'");
    if ~isempty(arrays)
        NonGravForces.fail(unit, "inputArray", "both 'SolarArray' and its deprecated alias 'Array' are given -> pass 'SolarArray' only");
    end
    arrays = options.Array;
end
if any(~isfinite(dims)) || any(dims < 1e-3) || any(dims > 1e3)
    % physical edge lengths only: until 2026-12-04 any positive value passed, a 1e-300 m edge included,
    % whose face areas (1e-300 m^2 and below) are no spacecraft's and underflow in products
    NonGravForces.fail(unit, "inputDims", "dims must be three finite lengths in [1e-3, 1e3] m (a spacecraft bus), got %s -> [Lx Ly Lz] in metres", mat2str(dims));
end
if ~(isfield(optics, 'bus') && all(isfield(optics.bus, ["vis","ir"])))
    NonGravForces.fail(unit, "inputOptics", "optics needs .bus.vis and .bus.ir ([abs spec diff], [emis spec diff]) -> see the help");
end
P = numel(arrays);
if P > 0 && ~(isfield(optics, 'array') && all(isfield(optics.array, ["vis","ir"])))
    NonGravForces.fail(unit, "inputOptics", "arrays are given, so optics needs .array.vis and .array.ir -> add them");
end
Lx = dims(1); Ly = dims(2); Lz = dims(3);
faces = { ...
    "+x", [ 1;0;0], Ly*Lz, [ Lx/2;0;0]; "-x", [-1;0;0], Ly*Lz, [-Lx/2;0;0]; ...
    "+y", [0; 1;0], Lx*Lz, [0; Ly/2;0]; "-y", [0;-1;0], Lx*Lz, [0;-Ly/2;0]; ...
    "+z", [0;0; 1], Lx*Ly, [0;0; Lz/2]; "-z", [0;0;-1], Lx*Ly, [0;0;-Lz/2]};
tmpl = struct('name',"",'kind',"plate",'area_m2',0,'normal',zeros(3,1),'centroid_m',zeros(3,1), ...
    'absVis',0,'specVis',0,'diffVis',0,'emisIR',0,'specIR',0,'diffIR',0,'group',"", ...
    'vertices_m',zeros(3,0),'heatCapacity_J_m2K',NaN);
panels = repmat(tmpl, 1, 6 + P);
half = dims(:) / 2;
for k = 1:6
    panels(k) = localBusPanel(panels(k), faces(k, :), half, optics.bus, options.HeatCapacity_J_m2K(1), unit);
end
for p = 1:P
    panels(6 + p) = localArrayPanel(panels(6 + p), arrays(p), p, optics.array, options.HeatCapacity_J_m2K(2), unit);
end
mm = NonGravForces.geom.MacroModel(panels, 'Name', options.Name, 'Mass_kg', options.Mass_kg, 'Reference', "boxWing factory: caller dimensions and optics");
end

function pnl = localBusPanel(pnl, face, half, opticsBus, hc, unit)
% One face of the box: face = {name, outward normal, area, centroid}; its four corners counter-clockwise.
nrm = face{2}; ctr = face{4};
pnl.name = "bus" + face{1}; pnl.area_m2 = face{3}; pnl.normal = nrm; pnl.centroid_m = ctr;
pnl = localOptics(pnl, opticsBus, unit, "bus"); pnl.group = "bus";
pnl.heatCapacity_J_m2K = hc;
% corners: the two in-plane axes span the face
ax = find(nrm ~= 0); others = setdiff(1:3, ax);
u = zeros(3, 1); u(others(1)) = half(others(1)); w = zeros(3, 1); w(others(2)) = half(others(2));
corners = [ctr - u - w, ctr + u - w, ctr + u + w, ctr - u + w];
e1 = corners(:, 2) - corners(:, 1); e2 = corners(:, 4) - corners(:, 1);
if dot(cross(e1, e2), nrm) < 0, corners = corners(:, [1 4 3 2]); end   % counter-clockwise about the outward normal
pnl.vertices_m = corners;
end

function pnl = localArrayPanel(pnl, a, p, opticsArray, hc, unit)
% Solar-array plate p from its entry a (area_m2, normal, centroid_m, optional name); no polygon.
if ~all(isfield(a, ["area_m2","normal","centroid_m"])) || ~(isscalar(a.area_m2) && a.area_m2 > 0) || numel(a.normal) ~= 3 || numel(a.centroid_m) ~= 3 || abs(norm(a.normal) - 1) > 1e-5
    NonGravForces.fail(unit, "inputArray", "SolarArray(%d) needs positive area_m2, a 3x1 unit normal and a 3x1 centroid_m -> check the entry", p);
end
if isfield(a, 'name') && ~isempty(a.name), pnl.name = string(a.name); else, pnl.name = "array" + p; end
pnl.area_m2 = a.area_m2; pnl.normal = a.normal(:); pnl.centroid_m = a.centroid_m(:);
pnl = localOptics(pnl, opticsArray, unit, "array"); pnl.group = "array";
pnl.heatCapacity_J_m2K = hc;
end

function pnl = localOptics(pnl, o, unit, part)
% Copy the vis and ir triples of optics.<part> ("bus" or "array") into the panel.
if numel(o.vis) ~= 3 || numel(o.ir) ~= 3
    NonGravForces.fail(unit, "inputOptics", "optics.%s.vis and .ir must be 1x3 -> [abs spec diff] and [emis spec diff]", part);
end
pnl.absVis = o.vis(1); pnl.specVis = o.vis(2); pnl.diffVis = o.vis(3);
pnl.emisIR = o.ir(1); pnl.specIR = o.ir(2); pnl.diffIR = o.ir(3);
end
