function mm = graceFO(satellite, options)
%GRACEFO GRACE-FO macro model from JPL D-56935 (Wen et al. 2019), Tables 4 and 5.
%
%   mm = NonGravForces.geom.graceFO("C")
%   mm = NonGravForces.geom.graceFO("D", 'SolarArrayOperating', false)
%
%   Eight plates in the Science Reference Frame (+X to the K-band horn, +Z
%   nadir, +Y completes). Side panels at 50 deg (normals sin/cos 50 exactly
%   as printed). The body is NOT convex: the overhanging flanks expose their
%   undersides, so self-shadowing is physical. sum(A n) is nevertheless not
%   zero for a different reason: it vanishes for ANY closed body, and the
%   PRINTED areas do not close on each other (0.14 m^2 along z; the polygons
%   below, which do close, differ from them by up to 2 %).
%
%   The S-band boom (Table 5 note 4: projection area 0.0461901 m^2, a
%   cylinder) is excluded: a flat plate cannot represent it, and its axis is
%   in no source in hand (rule R3). It is 0.27 % of the area.
%
%   PLATE POLYGONS AND CENTROIDS (2026-09-07). Each plate carries four
%   corners built from the exterior dimensions of Figs 2-3 so that the eight
%   polygons close on each other without intersecting: length 3.1225 m,
%   height 0.7210 m, zenith width 0.6950 m, array flanks along the printed
%   50 deg slant from the zenith edge; the flank meets the nadir plane after
%   0.7210 / sin 50 = 0.9412 m, which puts the nadir edge at half-width
%   0.9525 m (the printed nadir width 1.9440 m would let the plate protrude
%   2 cm through the flank, which is what a ray cast then reports as
%   spurious occlusion, measured 2026-09-07); beyond the nadir plane the
%   flank continues by the printed underside width 0.2282913 / 3.1225 =
%   0.0731 m, whose lower face is the inner flank. Polygon areas are within
%   2 % of the printed areas (nadir -2.0 %, front/rear -1.9 %, arrays
%   +0.4 %); THE PRINTED AREAS STAY THE FORCE AUTHORITY, the polygons serve
%   geom.selfShadow only. Centroids are the exact area centroids of these
%   polygons (the LP-0 values placed the flank centroids 0.39 m too high,
%   an error the polygons exposed; HANDOVER Part I 2026-09-07).
%
%   HEAT CAPACITIES (for geom.thermalState "transient") are Wöske (2019)
%   Table 6.1 layer stacks, which that thesis calls educated guesses: solar
%   panel walls (arrays, zenith) 6015, Kapton/insulation/honeycomb walls
%   (front, rear, inner flanks) 3843, teflon radiator (nadir) 219 J/(m^2 K).
%   Since 2026-10-31 the standard preset's thermal model is transient, so these
%   values enter every standard Model. They were FITTED against ACT1B before that
%   switch (tools/heatCapacityFit.m, one factor per group of 0.25-4, 21 days of
%   2020-01 C and D, run 41140282748) and KEPT: the best factors improve rms_y +
%   rms_z by 1 % over Woeske's, C and D prefer different corners of the grid, and
%   the kapton factor is not determined at all. The radiator factor moves the
%   per-day z scale from 1.08 (x1) to 0.96 (x4) at the same residual, so S_zz is
%   only known to that band (HANDOVER, "The checkAlignment lags").
%
% INPUT ARGUMENTS
%   Name       Size Type   Units Description
%   ----       ---- ----   ----- -----------
%   satellite  1x1  string -     "C" (FM1, 601.214 kg) or "D" (FM2, 601.209 kg)
%
% NAME-VALUE ARGUMENTS
%   SolarArrayOperating 1x1 logical  default true. true: absVis 0.65 / diffVis 0.30 (closes).
%                                    false: absVis 0.72 with diffVis 0.23 so
%                                    that the budget closes (the printed 0.30
%                                    would sum to 1.07 - a handbook defect).
%
% OUTPUT ARGUMENTS
%   mm         1x1  NonGravForces.geom.MacroModel with .inertia (Table 4),
%                   .centreOfMass and .proofMassOffset (Table 4, CG and CG -> ACC),
%                   .V (plate polygons), .heatCapacity_J_m2K, .mass_kg (the handbook
%                   mass of that satellite, NonGravForces.const.graceFO)
%
% ACCURACY
%   Areas and normals are transcriptions, no approximation. Polygons and
%   centroids follow from the exterior dimensions to ~2 cm (the handbook's
%   own dimensions are inconsistent at that level); they enter torques and
%   self-shadowing only. Wöske et al. (2019) quote ~10 % force error of an
%   8-plate model against finite-element ray-tracing for GRACE. Heat
%   capacities are Wöske's guesses (Table 6.1): the transient thermal model
%   inherits their status.
%
% ERRORS
%   MATLAB:validators:mustBeMember   satellite is not "C" or "D" (arguments block)
%   plus the contract errors of geom.MacroModel, which validates the table.
%
% REFERENCES
%   Wen et al. (2019) JPL D-56935 Tab. 4, Tab. 5, Sec. 2.5, Sec. 3.2.3.
%   Wöske F. (2019) PhD thesis, Univ. Bremen, Table 6.1 (wall layer stacks).
%   Siemes et al. (2023) JSWSC 13:16, tuned array coefficients (opt-in later).
%
% EXAMPLE
%   mm = NonGravForces.geom.graceFO("C"); mm.silhouetteDefect()     % [0; 0; 0.14] m^2
%
% See also NonGravForces.geom.MacroModel, NonGravForces.geom.selfShadow, NonGravForces.geom.thermalState.
%
% KEYWORDS GRACE-FO macro model handbook panels
% Created 2026-08-27 by Claude Fable 5 (Anthropic); polygons, centroids and heat capacities 2026-09-07 by Claude Fable 5.1; the shared body moved to +geom/private/graceBody.m 2026-12-05 by Claude Opus 5.5.
arguments
    satellite (1,1) string {mustBeMember(satellite, ["C","D"])}
    options.SolarArrayOperating (1,1) logical = true
end
% the eight plates are those of geom.grace, from this satellite's dimensions (Figs 2-3); origin mid-height
Lx = 3.1225; Hz = 0.7210; Wt = 0.6950;
panels = graceBody(Lx, Hz, Wt, Hz/2, -Hz/2, options.SolarArrayOperating);   % nadir half-width 0.9525 m
if satellite == "C"      % Table 4, FM1
    I = [110.491, -1.024,  0.347; -1.024, 580.673, 0.036; 0.347, 0.036, 649.690];
    cg_m = [-0.249; -0.403; 1.266] * 1e-3;   cg2acc_m = [-0.08; 0.00; -0.15] * 1e-3;
else                     % Table 4, FM2
    I = [109.635, -0.497,  0.359; -0.497, 579.759, 0.057; 0.359, 0.057, 648.795];
    cg_m = [-0.285;  1.346; 0.506] * 1e-3;   cg2acc_m = [-0.06; -0.01; -0.04] * 1e-3;
end
c = NonGravForces.const();
mm = NonGravForces.geom.MacroModel(panels, 'Name', "GRACE-" + satellite, 'Inertia', I, 'Mass_kg', c.graceFO.("mass" + satellite), ...
    'CentreOfMass', cg_m, 'ProofMassOffset', cg2acc_m, ...
    'Reference', "Wen et al. 2019, JPL D-56935, Tables 4-5; polygons from Figs 2-3; heat capacities Wöske 2019 Table 6.1");
end
