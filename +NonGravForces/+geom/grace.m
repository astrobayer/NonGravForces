function mm = grace(satellite, options)
%GRACE GRACE-A/B macro model from the GRACE Product Specification Document (Bettadpur 2012), Sec. I.5.3.
%
%   mm = NonGravForces.geom.grace("A")
%   mm = NonGravForces.geom.grace("B", 'SolarArrayOperating', false)
%
%   Eight plates in the Satellite Frame (+X to the K-band horn, +Z nadir, +Y
%   completes), which the document says "may be regarded as the same" as the
%   Science Reference Frame for this purpose (Sec. I.5.3). Both satellites are
%   built from ONE table: the document gives the macro model "for only one
%   satellite" because the two are identical (Sec. I.5.3.3).
%
%   SURFACE TABLE (Sec. I.5.3.5, PDF p. 23), transcribed from the document
%   itself. It is the same table, digit for digit, as JPL D-56935 Table 5 that
%   geom.graceFO transcribes, and a test compares the two transcriptions. The
%   note-2 alternative for a non-operating array (absVis 0.72 with the printed
%   diffuse 0.30 and specular 0.05) sums to 1.07; as in geom.graceFO, diffVis
%   becomes 0.23 so that the budget closes.
%
%   The Boom (0.0461901 m^2, SiOx/Kapton) is excluded. Its axis is known here
%   (note 4: the area is its projection along any direction in the X-Y plane,
%   so the cylinder lies along Z; Figs 3-4 draw it below the nadir panel), but
%   no kernel consumes a "cylinder" element and a flat plate cannot stand in
%   for one. It is 0.27 % of the area.
%
%   PLATE POLYGONS (Sec. I.5.3.4, Figs 3-4, PDF pp. 21-22). Built as in
%   geom.graceFO, from R-5's own printed dimensions: length 3123 mm, height
%   720 mm, zenith width 694 mm, arrays along the printed 50 deg slant. The
%   flank meets the nadir plane at half-width 0.9512 m, not at the printed
%   1944/2 = 0.972 m (the handbook's dimensions do not close at the 2 cm level,
%   the same inconsistency as GRACE-FO's), and continues beyond it by the
%   printed underside width 0.2282913 / 3.123 = 0.0731 m. That puts the lower
%   edge of the overhang 0.0731 sin 50 = 56.0 mm below the nadir plane, which
%   is the 56 mm Fig 3 prints: an independent check the tests assert.
%   The origin is the C.o.G. of Fig 3: the nadir plane lies 275 mm below it
%   and the zenith 720 - 275 = 445 mm above it, which the thruster table
%   (Sec. I.5.3.2: A14/A22 at Z = +275 mm, A12/A24 at Z = -444 mm) confirms.
%   Polygon areas are within 2.2 % of the printed ones; THE PRINTED AREAS STAY
%   THE FORCE AUTHORITY, the polygons serve geom.selfShadow and the torque arms.
%
%   HEAT CAPACITIES: the Wöske (2019) Table 6.1 layer stacks geom.graceFO uses,
%   per material; R-5 prints the same material on every plate as D-56935.
%
%   MASS: the launch mass of Sec. I.5.3.3, 487.2 kg for both. The document
%   points to MAS1A/MAS1B for the mass during the mission, and for classic
%   GRACE that product carries the SPACECRAFT mass (476.85 kg for GRACE-A on
%   2008-01-01), unlike GRACE-FO's tank mass. io.massModel serves GRACE-FO only
%   and refuses anything at or below 500 kg (HANDOVER O-46).
%
%   NOT IN THE DOCUMENT, hence not set: the inertia tensor (NaN; the gravity-
%   gradient torque is then refused by kernel.bodyTorques, never guessed) and
%   the CoG -> proof-mass offset (NaN). The centre of mass is the origin.
%
% INPUT ARGUMENTS
%   Name       Size Type   Units Description
%   ----       ---- ----   ----- -----------
%   satellite  1x1  string -     "A" (GRACE-1, FM-1) or "B" (GRACE-2, FM-2)
%
% NAME-VALUE ARGUMENTS
%   SolarArrayOperating 1x1 logical  default true. true: absVis 0.65 / diffVis 0.30 (closes).
%                                    false: absVis 0.72 with diffVis 0.23 so
%                                    that the budget closes (the printed 0.30
%                                    would sum to 1.07 - a handbook defect).
%
% OUTPUT ARGUMENTS
%   mm         1x1  NonGravForces.geom.MacroModel with .V (plate polygons),
%                   .heatCapacity_J_m2K, .mass_kg (the launch mass,
%                   NonGravForces.const.grace), .inertia NaN(3)
%
% ACCURACY
%   Areas, normals and optical coefficients are transcriptions, no
%   approximation. Polygons follow from the exterior dimensions to ~2 cm (the
%   document's own dimensions are inconsistent at that level); they enter
%   torques and self-shadowing only. The side silhouette of the polygons plus
%   the printed boom area is within 0.3 % of the 2.4633921 m^2 Fig 4 prints;
%   the difference is the dome, notch and recesses the figure draws and the
%   plates do not. Wöske et al. (2019) quote ~10 % force error of an 8-plate
%   model against finite-element ray-tracing for GRACE. The launch mass
%   ignores the gas used since launch (476.85 kg on 2008-01-01 for GRACE-A,
%   -2.1 %); pass 'Mass' to Model for the mission value.
%
% ERRORS
%   MATLAB:validators:mustBeMember   satellite is not "A" or "B" (arguments block)
%   plus the contract errors of geom.MacroModel, which validates the table.
%
% REFERENCES
%   Bettadpur S. (2012) GRACE Product Specification Document, GRACE 327-720
%     (CSR-GR-03-02), Rev 4.6 draft, 29 May 2012: Sec. I.5.3.2 (thrusters),
%     I.5.3.3 (mass), I.5.3.4 Figs 3-4 (exterior dimensions), I.5.3.5 (surface
%     properties), PDF pp. 20-23.
%   Wöske F. (2019) PhD thesis, Univ. Bremen, Table 6.1 (wall layer stacks).
%
% EXAMPLE
%   mm = NonGravForces.geom.grace("A"); mm.silhouetteDefect()
%
% See also NonGravForces.geom.graceFO, NonGravForces.geom.MacroModel, NonGravForces.geom.selfShadow.
%
% KEYWORDS GRACE macro model product specification panels classic
% Created 2026-09-22 by Claude Opus 5.5 (Anthropic); the shared body moved to +geom/private/graceBody.m 2026-12-05.
arguments
    satellite (1,1) string {mustBeMember(satellite, ["A","B"])}
    options.SolarArrayOperating (1,1) logical = true
end
% the eight plates are those of geom.graceFO, from R-5's dimensions (Figs 3-4); origin at the C.o.G.
Lx = 3.123; Hz = 0.720; Wt = 0.694;     % Figs 3-4 [m]
zNadir = 0.275; zZenith = zNadir - Hz;  % Fig 3: C.o.G. 275 mm above the nadir plane
panels = graceBody(Lx, Hz, Wt, zNadir, zZenith, options.SolarArrayOperating);   % nadir half-width 0.9512 m
c = NonGravForces.const();
mm = NonGravForces.geom.MacroModel(panels, 'Name', "GRACE-" + satellite, 'Mass_kg', c.grace.("mass" + satellite), ...
    'CentreOfMass', zeros(3, 1), 'ProofMassOffset', nan(3, 1), ...
    'Reference', "Bettadpur 2012, GRACE 327-720 Rev 4.6, Sec. I.5.3.3-I.5.3.5; polygons from Figs 3-4; heat capacities Wöske 2019 Table 6.1");
end
