/*
 * ngfRhs.h
 * --------
 * The whole non-gravitational acceleration of one satellite state, in C, for an
 * orbit integrator (HANDOVER LP-C, WP-C9).
 *
 * WHAT THIS IS
 *   The composition NonGravForces.Model.accel performs -- attitude, relative
 *   velocity (co-rotation, HWM14), geodetic position, density (exponential,
 *   NRLMSISE-00, NRLMSIS 2.1), accommodation, the radiation source list (Sun with
 *   its shadow, Earth albedo and longwave from Knocke, a point source or CERES),
 *   self-shadowing of the gas stream and of every source (cube-map table), panel
 *   temperatures (steady state), the per-panel forces and their reduction -- for
 *   an n-by-3 block of GCRS states at one time, published as a gj_native_entry
 *   (odeSuite csrc/gj_native.h, ABI 1) so gjToolbox's native stepper can call it.
 *
 *   EVERYTHING THAT DEPENDS ON TIME ALONE IS A TABLE built once by
 *   NonGravForces.app.DynamicsSource.prepare in MATLAB, from the same units
 *   Model.accel calls: the ITRS->GCRS rotation and its rate, Sun and Moon, the
 *   attitude nodes, the space-weather drivers, the calendar of the UTC day, the
 *   mass, the CERES months and the self-shadow table. Everything that depends on
 *   the state is computed here. MATLAB is normative (CLAUDE.md sect. 2): every
 *   port below names the unit it follows and keeps its association order where
 *   that decides the last digits.
 *
 * NO ALLOCATION AFTER ngfRhsCreate, NO PRINTING, NO EXIT. The context owns its
 * tables and its scratch; ngfRhsDestroy frees them. The evaluation is not
 * re-entrant (it writes the context's scratch, and the Fortran models it calls
 * keep their own state), which is what the gj_native.h contract permits: the
 * stepper calls one entry from one thread.
 *
 * Created 2026-09-16 by Claude Opus 5 (Anthropic).
 */
#ifndef NGF_RHS_H
#define NGF_RHS_H

#include "ngfKernel.h"

#ifdef __cplusplus
extern "C" {
#endif

/* option enumerations, each the position of the value in the option's admitted list (private/optionsSchemas.m) */
enum { NGF_DENS_EXPONENTIAL = 0, NGF_DENS_MSIS00 = 1, NGF_DENS_MSIS21 = 2 };
enum { NGF_WIND_NONE = 0, NGF_WIND_COROTATION = 1, NGF_WIND_HWM14 = 2 };
/* The order is the "Allowed" list of Drag.Accommodation in the schema, which app.DynamicsSource
 * indexes into. A value inserted in MATLAB and not here evaluates a DIFFERENT model on the
 * native path with nothing to say so, which is why the two move in one commit. */
enum { NGF_ACC_FIXED = 0, NGF_ACC_PILINSKI2010 = 1, NGF_ACC_PILINSKI2011 = 2,
       NGF_ACC_WALKER2014 = 3, NGF_ACC_SESAM = 4 };
enum { NGF_ECL_CYLINDRICAL = 0, NGF_ECL_CONICAL = 1, NGF_ECL_SOLAARS = 2 };
enum { NGF_ERP_NONE = 0, NGF_ERP_POINT = 1, NGF_ERP_KNOCKE = 2, NGF_ERP_CERES = 3 };
enum { NGF_THERMAL_NONE = 0, NGF_THERMAL_STEADY = 1, NGF_THERMAL_TABLE = 2 };
enum { NGF_SHADOW_NONE = 0, NGF_SHADOW_LUT = 1 };
enum { NGF_ATT_PROVIDER = 0, NGF_ATT_NOMINAL = 1 };
/* one UTC day of drag.densityScale: no factor (refused when reached), Swarm's bracket (log-linear in height,
   env.densityScale), or one factor for the whole day (env.densityDriverScale, also a "combined" fallback day) */
enum { NGF_SCALE_MISSING = 0, NGF_SCALE_BRACKET = 1, NGF_SCALE_DAY = 2 };

/* status codes beyond ngfKernel.h's */
#define NGF_DOMAIN        20   /* t outside the tables, or a state the models do not serve */
#define NGF_ALLOC         21
#define NGF_MODEL_FAIL    22   /* a density or wind model refused (its gateway checks failed) */
#define NGF_BAD_SHAPE     23   /* a gradient asked for a parameter count the context was not built with */
#define NGF_LEFT_OUT      24   /* the setup asks for a model this build was compiled without (3.1.0) */

/* the optional models a build links (ngfRhsModels); NRLMSISE-00 is always linked */
#define NGF_RHS_HAS_MSIS21 1
#define NGF_RHS_HAS_HWM14  2

typedef struct ngfRhsContext ngfRhsContext;

/*
 * Everything the context copies at creation. Arrays are column-major as MATLAB
 * stores them; every pointer is read during ngfRhsCreate only and may be freed
 * by the caller afterwards.
 */
typedef struct {
    /* constants (NonGravForces.const, referenceSystem.iersConstants, WGS84) */
    double cLight, sigmaSB, kB, au, Rsun, Rmoon, aEarth, bEarth, fEarth, e2Earth, tsi, amu, eV, torr;
    double speciesMass[NGF_SPECIES];                  /* kg per molecule */
    /* macro model */
    int n;
    const double *area, *normal, *centroid, *optVis, *optIR, *internalShare;   /* internalShare may be NULL */
    double rcm[3];
    /* options */
    int gsi; double cd, specular, twK, cdScale, crScale;
    int accommodation; double alphaFixed, surfaceMassAmu;
    int density; double expRho0, expH0, expH;
    int wind;
    int eclipse, lunar;
    int erp, nRings, nSectors;
    int thermal; double internalPower;
    const double *tPanel;                             /* n x thN wall temperatures, K (NGF_THERMAL_TABLE: thermal.model transient,
                                                         integrated once along the reference orbit at prepare), else NULL */
    double thT0, thDt; int thN;                       /* their own grid thT0 + (0:thN-1) thDt, s from the run epoch (TAI) */
    int shadow, lutResolution; const double *lut;     /* n x 6(res+1)^2 */
    int nChi, nArc; const double *xChi, *wChi, *xArc, *wArc;   /* Gauss-Legendre on [-1, 1] */
    /* geom.flowShadow Method "table" (option Geom.FlowShadow): trilinear over (v_y/|v_x|, v_z/|v_x|, s_O),
       one table per cone (+x, -x), P = 24 * ftNShaded rows (plate, species, ratio) by ftN^2 ftNs nodes */
    int flowTable, ftN, ftNs, ftNShaded; double ftHalfWidthTan, ftT0, ftH, ftS0, ftHs;
    const double *ftShaded, *ftPlus, *ftMinus;       /* 1-based plate numbers; P x nodes, column-major */
    /* tables over [t0, t0 + (nT-1) dt], seconds from the run epoch (TAI) */
    double t0, dt; int nT;
    const double *R, *Rdot;                           /* 9 x nT, ITRS -> GCRS, column-major 3x3 */
    const double *sun, *moon;                         /* 3 x nT (moon may be NULL) */
    const double *mass;                               /* nT */
    int attitude, alongVelocity, senseTranspose;
    int nq; const double *tq, *q;                     /* nq, 4 x nq (sign-continued, normalised) */
    /* 3-hour UTC bins: true edges tb[i] = tb0 + i*10800 for the calendar, aligned edges for the drivers */
    int nb; double tb0; const double *alignedEdges;   /* nb + 1 */
    const double *f107, *f107a, *ap7, *ap3;           /* nb, nb, 7 x nb, nb */
    const double *doy, *yy, *utcSecAtBin, *utcDay;    /* nb each: day of year, year mod 100, UTC seconds and UTC MJD day at the bin start */
    /* CERES */
    int nLat, nLon, nMonth; const double *latC, *lonC, *tMonth;   /* tMonth: the month nodes as MJD UTC (io.importCERES .mjd) */
    const double *rsut, *rlut, *rsdt;                 /* nLat x nLon x nMonth */
    double ceresHeight;
    /* drag.densityScale: nScaleDay = 0 is "none". Otherwise one column per UTC day from MJD scaleDay0 on,
       6 x nScaleDay: [kind, factor (NGF_SCALE_DAY), low, high (factors), hLow, hHigh (m, geodetic)] (NGF_SCALE_BRACKET).
       The day is that of the ALIGNED driver bin, so the scale and the drivers switch at the same declared breakpoint. */
    int nScaleDay; double scaleDay0; const double *scale;
    /* model data folders (msis21: with its trailing separator; hwm14: without) */
    const char *msis21Dir, *hwm14Dir;
    /* the widest n-by-m block the entry accepts */
    int maxColumns;
    /* P17 S4: the declared parameters, in order (0 cdScale, 1 crScale); nParams 0..2 */
    int nParams; int paramKind[2];
} ngfRhsSetup;

/*
 * The optional models this build links, as NGF_RHS_HAS_* bits (3.1.0). buildMex compiles with
 * NGF_RHS_NO_MSIS21 / NGF_RHS_NO_HWM14 when a source is absent; ngfRhsCreate then refuses a setup with
 * drag.density msis21 or drag.wind hwm14 (NGF_LEFT_OUT), and every other setup evaluates as in a full build.
 */
int  ngfRhsModels(void);

int  ngfRhsCreate(const ngfRhsSetup *setup, ngfRhsContext **ctx);
void ngfRhsDestroy(ngfRhsContext *ctx);

/*
 * The acceleration of m GCRS states at time t (seconds from the run epoch, TAI):
 * R, V and A are 3 x m, column-major. Returns NGF_OK or a status; A is written
 * only on success.
 */
int ngfRhsAccel(ngfRhsContext *ctx, double t, const double *R, const double *V, double *A, int m);

/*
 * The same for one state, with the intermediate quantities Model.accel reports,
 * for parity diagnostics: diag must hold NGF_RHS_DIAG doubles, laid out as
 *   [0..2] a_drag body, [3..5] a_rad body, [6..8] a_thermal body, [9] rho, [10..17] species,
 *   [18] T gas ([10..18] NaN under the exponential density, as env.density), [19..21] vrel body, [22..24] lat lon h, [25] nu, [26] mass, [27..35] R body->GCRS,
 *   [36] the density scale (1 with drag.densityScale none; rho and species above are already scaled).
 */
#define NGF_RHS_DIAG 37
int ngfRhsDiagnose(ngfRhsContext *ctx, double t, const double *r, const double *v, double *diag);

/*
 * P17 S4. Gr (da/dr), Gv (da/dv) 3 x 3 and Gp 3 x p (p = setup.nParams: cdScale, crScale in their
 * declared order) of the acceleration at one GCRS state: Gr and Gv by DynamicsSource.stateJacobian's
 * central differences, Gp exact (the acceleration is linear in both scales).
 */
int ngfRhsGradient(ngfRhsContext *ctx, double t, const double *r, const double *v, double *Gr, double *Gv,
                   double *Gp, int p);

/* The published gradient (a gj_native_gradient *, odeSuite D-238), valid until ngfRhsDestroy. */
void *ngfRhsGradientEntry(ngfRhsContext *ctx);

/* The published entry (a gj_native_entry *), valid until ngfRhsDestroy. */
void *ngfRhsEntry(ngfRhsContext *ctx);

/* An optional second entry whose acceleration is added first (gravity). May be NULL. */
void ngfRhsSetBase(ngfRhsContext *ctx, void *baseEntry);

/* The status of the last failed evaluation, in words (which model or table refused). */
const char *ngfRhsLastError(const ngfRhsContext *ctx);

/* The widest n-by-m block an evaluation accepts (the setup's maxColumns). */
int ngfRhsMaxColumns(const ngfRhsContext *ctx);

#ifdef __cplusplus
}
#endif

#endif /* NGF_RHS_H */
