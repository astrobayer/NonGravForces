# Third-party notices

NonGravForces is MIT licensed (see `LICENSE`). That covers the code written for
this toolbox. It does not cover the third-party source named below, which the
user obtains from its provider (by hand, or with `NonGravForces.downloadData`, which
the user calls; setup downloads nothing since 1.0.0), and
this file records what that source is and what is known about the terms it carries.

## How you are told (since 3.0.0)

The licence of every product is recorded once, in `NonGravForces.dataCatalog` (columns `licence`,
`licenceText`, `attribution`), and shown wherever you meet the product:

- `setup_NonGravForces` prints a `licence` line under every product of its data report;
- `NonGravForces.downloadData` prints, before any transfer, the class, the terms and the credit a
  publication owes for each selected product (also with `DryRun=true`), and returns them in
  `info.licences`;
- the three **academic-only** (non-commercial) products, NRLMSIS 2.1 (`nrlmsis21`), HWM14 (`hwm14`) and
  DTM2020 (`dtm2020`), are refused by
  `NonGravForces.downloadData` (`NonGravForces:downloadData:inputLicence`) unless you name them in
  `AcceptLicences` (or pass `"academic"`), so nobody holds them without having been shown the terms.
  `unstated` and `unreviewed` are printed as what they are: no licence, and terms this repository has
  not read. None of this is legal advice.

## NRLMSISE-00 — fetched, not redistributed (settled 2026-09-09)

This repository does **not** contain the NRLMSISE-00 C source, and the reason is
that the package carries no right to redistribute it. Its only legal text is
section 1 of its own `DOCUMENTATION`: a warranty disclaimer plus a request to
send patches to the maintainer. No redistribution grant, and none implied by its
absence. NRLMSISE-00 originates with a US government laboratory, whose work is
often public domain — but *often* is not a legal finding, and this file will not
make one.

So the source is obtained from its maintainer, by you, once (the URL and the
pinned commit are `NonGravForces.dataCatalog`'s, row `nrlmsise00`), and placed in
the data pool:

    git clone https://git.linta.de/~brodo/nrlmsise-00.git <pool>/ModelSources/nrlmsise00
    git -C <pool>/ModelSources/nrlmsise00 checkout bc9a2feba4344e74201281e563332688a4d09cc3

Until 0.22 `setupNonGravForces` cloned it into `mex/nrlmsise00`; since 1.0.0 no
part of the toolbox reaches the network. `NonGravForces.buildMex` looks in
`'MsisSource'`, else `<DataPool>/ModelSources/nrlmsise00` (`mex/nrlmsise00` is no
longer searched, 2026-12-01; `NGF_NRLMSISE00` no longer read, 2.0.0), and **refuses** if it
finds nothing. A build that reaches the network is a build nobody can audit. `setup_NonGravForces`
prints the row as `[missing]`, with where to get it, until the source is there.

**Model authors:** Mike Picone, Alan Hedin and Doug Drob (Naval Research
Laboratory), building on MSISE90. **C release maintainer:** Dominik Brodowski.

### Which release, and why it changed

Until 2026-09-09 this repository vendored a 2007-era copy. Two things were found
when the removal was carried out, and both are recorded because they shaped the
decision:

1. **That copy could not be reproduced from upstream.** Its `nrlmsise-00.c`
   digest matches no commit in the maintainer's entire history — twelve commits,
   all checked. It came from a local tree and may carry an applied patch or
   different line endings. Nobody but its holder could have obtained those exact
   bytes, which is what made pinning to it untenable for a public repository.
2. **The published oracle did not change.** Section 7 of the `DOCUMENTATION` —
   the 17-case testing-output table `tests/tNgfEnv` parses — is byte-identical
   between the old copy and upstream. Only the maintainer's email, the sign-off,
   and two release-note lines differ. The move therefore does not disturb the
   reference values.

The owner's ruling is to **track upstream and take its bug fixes** — since the
old copy, upstream has fixed Argon densities, a memory corruption, the gtd7
output at 32.5 km, and compiler warnings. CI pins the commit
(`bc9a2feba4344e74201281e563332688a4d09cc3`) rather than following a branch, so
that someone else's push cannot change this toolbox's density numbers with
nothing in its diff to explain it. Moving the pin is a deliberate act with a run
behind it.

The build digest covers whatever source is actually compiled, so a different
release marks the binary stale and forces a rebuild. That is the mechanism that
makes tracking upstream safe rather than merely convenient.

## NRLMSIS 2.1 — fetched, not redistributed (settled 2026-09-15)

> This software incorporates the MSIS® empirical atmospheric model software
> designed and provided by NRL. Use is governed by the Open Source Academic
> Research License Agreement contained in the file nrlmsis2.1_license.txt.

That statement is required by section 4c of the agreement from any package that
incorporates the software, and it is repeated here, in `mex/ngfMsis21Shim.F90`,
and was printed by `setupNonGravForces` whenever it fetched the package (until 0.22). (In NRL's release
tarball the file is named `nrlmsis2.1_license..txt`, with two dots.)

**What the agreement allows, in its own words:** use, reproduction and
modification "solely for research, academic, and non-profit purposes"; "Any
commercial use is prohibited." The MIT licence of this toolbox does not and
cannot widen that: **the `msis21` density backend is available to you only on
NRL's terms.** Every other backend (`exponential`, `msis00`) is unaffected.

What this repository does about it:

- **Nothing of NRL's is committed, and nothing is downloaded unless you call
  `NonGravForces.downloadData`** (which checks the same pin). You
  obtain NRL's release tarball (`nrlmsis2.1.tar.gz` of 2022-04-04 from
  `map.nrl.navy.mil`; the URL and the pin are `NonGravForces.dataCatalog`'s,
  row `nrlmsis21`), check that its SHA-256 is
  `41e47b29f795d36a5cc252b2858aa2a384c4a7323ace3d48d3ea2f2b37a1a6a8`, and
  place it, as the tarball, in `<pool>/ModelSources/nrlmsis21` (since
  2026-12-01 nothing is unpacked by hand: `NonGravForces.buildMex` extracts it
  into `<pool>/cache/NonGravForces`, docs/DATA_POOL.md section 2). 
  `buildMex('Msis21Source', ...)` points at a copy held elsewhere. (Until 0.22
  `setupNonGravForces` downloaded and unpacked it into `mex/nrlmsis21`.)
- **No NRL file is modified.** The seven model files are compiled as shipped
  (gfortran, `-O2 -cpp -DDBLE`) and called through two `bind(C)` wrappers of
  this toolbox's own (`mex/ngfMsis21Shim.F90`) and a C gateway
  (`mex/ngfMsis21Gateway.c`).
- **The agreement travels with the binary.** `NonGravForces.buildMex` copies
  `nrlmsis2.1_license..txt` beside `msis21Gateway.<mexext>` together with the
  parameter file, and the build digest covers both (4c: "Each copy of the
  Software ... shall include a file containing this Agreement").

**Model authors:** John Emmert, Douglas Drob and McArthur Jones Jr. (Naval
Research Laboratory). Reference: Emmert et al. (2021), NRLMSIS 2.0, *Earth and
Space Science* 8, e2020EA001321.

## HWM14 — fetched, not redistributed (reclassified 2026-12-16)

The Horizontal Wind Model 14 (Drob et al. 2015, Earth and Space Science 2, 301;
DWM07: Emmert et al. 2008, JGR 113, doi:10.1029/2008JA013541) by the Naval Research Laboratory is
not in this repository.

**Licence class `academic` (non-commercial) since 2026-12-16; `unstated` before.** The package
(`README.txt`, `hwm14.f90`, `checkhwm14.f90`) carries no licence, copyright or redistribution
statement, and neither do NRL's download folder nor CCMC's model page
(`ccmc.gsfc.nasa.gov/models/HWM14~2014/`, which links to NRL's folder; CCMC's general publication
policy asks only for acknowledgement of results from its own run services). But the code is published
as the supporting information of the article: page 1 of Drob et al. (2015),
doi:10.1002/2014EA000089, lists "Software S1" among its supporting information and states:

> This is an open access article under the terms of the Creative Commons
> Attribution-NonCommercial-NoDerivs License, which permits use and distribution in any medium,
> provided the original work is properly cited, the use is non-commercial and no modifications or
> adaptations are made.

The article does not say in what we read whether that licence covers its supporting information as
well as its text; this file takes the cautious reading that it does. So: **non-commercial use only,
no modified versions, cite Drob et al. (2015)**. `NonGravForces.downloadData` refuses `hwm14` unless
`AcceptLicences` names it (or `"academic"`). Its credit, as `dataCatalog`'s `attribution` column
records it: Drob, D. P., et al. (2015), An update to the Horizontal Wind Model (HWM): The quiet time
thermosphere, Earth and Space Science 2, 301-319, doi:10.1002/2014EA000089. NonGravForces compiles
`hwm14.f90` unchanged through its own shim (below), which this file does not read as a modification.
A commercial user should ask NRL (the README's point of contact) before relying on HWM14; the
standard preset does not use it, and `drag.wind` "corotation" needs nothing from it. The native
integration path (`buildMex` target `rhs`) links it WHEN ITS SOURCE IS ON DISK, and then falls under
these terms too; since 3.1.0 a pool without HWM14 (or without NRLMSIS 2.1) gives an evaluator built
without it, which refuses `drag.wind` "hwm14" (`drag.density` "msis21") by name and serves every
other Model, the standard preset among them: integrating needs no academic licence.

You obtain seven files and place them in `<pool>/ModelSources/hwm14` (the URLs
and the SHA-256 pins are `NonGravForces.dataCatalog`'s, row `hwm14`; until 0.22
`setupNonGravForces` fetched them into `mex/hwm14` and kept each only if its
SHA-256 was the pinned one): `hwm14.f90`, `hwm123114.bin`,
`checkhwm14.f90`, `Check/gfortran.txt` (kept in its `Check/` folder, as downloaded) and `README.txt`
from NRL's supplement (`map.nrl.navy.mil/map/pub/nrl/HWM/HWM14/HWM14_ess224-sup-0002-supinfo/`);
and `dwm07b104i.dat` and `gd2qd.dat`, which NRL's server answers with HTTP 403,
from the `rilma/pyHWM14` repository (MIT-licensed wrapper; the two files are NRL's data, which the
wrapper's licence does not relicense) at commit
`115fd958f4d196d6eb89bf6d997b5930355ada98`. Those two are vouched for by NRL's
own check driver, built from exactly these seven files, reproducing NRL's
`Check/gfortran.txt` line for line (2026-09-15). No file is modified; the model is
called through `mex/ngfHwm14Shim.F90` and `mex/ngfHwm14Gateway.c`.

## DTM2020 — fetched, not redistributed (2026-10-27)

> The DTM software is property of the Centre National d'Etudes Spatiales (CNES,
> France). CNES grants a free non-exclusive and non-transferable licence for the
> DTM software for academic, non-commercial purposes only. A user shall not use it
> for any non-academic, commercial purposes, make any modification or improvement
> to the Software, disseminate it or partly disseminate it, or any of its
> supporting data, or copy it except for archival or emergency repair.
> (`LICENSE` of the SWAMI MCM repository, abridged.)

**The MIT licence of this toolbox does not and cannot widen that: the `dtm2020`
density backend is available to you only on CNES's terms** -- academic,
non-commercial use, and CNES's DTM named in any publication of results based on
it. Every other backend is unaffected, and no preset selects `dtm2020`.

What this repository does about it:

- **Nothing of CNES's is committed, and nothing is downloaded unless you call
  `NonGravForces.downloadData`** (which checks the same pins). You
  obtain three files of the SWAMI project's repository `swami-h2020-eu/mcm` at
  commit `a488a7c9d030bfbe86e88ab3d28a7ec5589b92e0` and place them in
  `<pool>/ModelSources/dtm2020` (the URL and the SHA-256 pins are
  `NonGravForces.dataCatalog`'s, row `dtm2020`): `src/libswamif/dtm2020_F107_Kp-subr_MCM.f90`
  (the operational DTM2020 subroutines), `data/DTM_2020_F107_Kp.dat` (the
  coefficients) and `LICENSE`, each under its own name (with or without the
  repository's folders; until 2026-12-01 `LICENSE` was renamed `LICENSE_MCM_DTM.txt`
  in the pool, which is no longer read). Until 0.22
  `setupNonGravForces` fetched them into `mex/dtm2020` and printed the licence
  statement when it did.
- **No CNES file is modified.** The subroutine file is compiled as shipped
  (gfortran, `-O2 -cpp -fdefault-real-8`: CNES's benchmark program asks for a
  double-precision compile) and called through two `bind(C)` wrappers of this
  toolbox's own (`mex/ngfDtm2020Shim.F90`) and a C gateway
  (`mex/ngfDtm2020Gateway.c`). The libswamif copy is the one used because its
  `LECDTM` takes the unit number the documentation asks the caller to define;
  above 150 km its `DTM3` is the published operational model, and
  `NonGravForces.env.density` refuses `dtm2020` below 150 km, where the MCM copy
  blends towards the Met Office model.
- **The licence travels with the binary.** `NonGravForces.buildMex` copies
  `LICENSE` as `LICENSE_MCM_DTM.txt` beside `dtm2020Gateway.<mexext>` together with the
  coefficient file, and the build digest covers both.

**Model authors:** Sean Bruinsma and Claude Boniface (CNES). Reference: Bruinsma
& Boniface (2021), The operational and research DTM-2020 thermosphere models,
*J. Space Weather Space Clim.* 11, 47.

## Data files under data/

`data/eop/`, `data/spaceweather/`, `data/samples/` and `data/ceres/` hold small
excerpts of IERS, CelesTrak, NASA/JPL GRACE-FO Level-1B and NASA LaRC CERES EBAF
products, kept so the tests and demos have a real arc to run on. The CERES
excerpt is licensed by NASA LaRC under CC BY 4.0; its attribution and how it was
cut are in `data/ceres/README.md`. They are redistributed under the terms their
providers publish; they are not covered by the MIT licence above and are not
this toolbox's to relicense.

The toolbox is published **via git only** — `.mltbx` packaging was deprecated on
2026-09-09 — so the question of what a package may carry does not arise.
The full products are downloaded by the user into the data pool (`DATAPOOL`; never
into the toolbox): `setup_NonGravForces('DataPool', <pool>)` prints, for each one missing, where it comes
from and the folder below the pool where it goes (`NonGravForces.dataCatalog`,
`docs/DATA_POOL.md` section 6). EOP is documented by referenceSystem and GRACE-FO
Level-1B by gracefoReading. Until 0.22 setup downloaded them itself; the table records
what it fetched then.

| source | fetched by setup until 0.22 | where from |
|---|---|---|
| Earth orientation | yes | `https://datacenter.iers.org/data/9/finals2000A.all` |
| space weather | yes, with one retry | `https://celestrak.org/SpaceData/SW-All.csv` |
| IGRF-14 coefficients | yes | `https://www.ngdc.noaa.gov/IAGA/vmod/coeffs/igrf14coeffs.txt` |
| CERES EBAF 4.2.1 (rsut, rlut, rsdt) | yes, 65 MB, SHA-256 checked | `https://esgf-node.ornl.gov/thredds/fileServer/user_pub_work/obs4MIPs/NASA-LaRC/CERES-EBAF-4-2-1/mon/` |
| GRACE-FO Level-1B | yes, 147 MB, members only | `https://isdc-data.gfz.de/grace-fo/Level-1B/JPL/INSTRUMENT/RL04/` |

Every endpoint was fetched before it was written down. IERS answered 200 with the
fixed-format file; CelesTrak answered 503 once and 200 on the retry, which is why
that fetch retries; the GFZ archive for 2020-01-01 holds all 65 products under
exactly the filenames this toolbox's fixtures use, so setup keeps only the three it
needs (GNV1B, SCA1B, MAG1B) and discards the rest. Since 2026-09-15 every fetched
file must also pass a check of its first lines before it replaces anything.

Since 1.0.0 the setup touches the network nowhere (`'FetchData'` was refused until 2.0.0 and
is an unknown option since); since 3.0.0 the Level-1B days are fetched by their owner,
`gracefoReading.downloadL1b`, through `NonGravForces.downloadData("l1b", DataPool=<pool>, Days=..., Months=...)`.

### ESA Swarm thermosphere densities (2026-10-27)

`data/samples/swarm/` holds three days (2020-01-01..03) of ESA's Swarm A, B and C Level-2
thermosphere density derived from precise orbit determination only (`SW_OPER_DNSxPOD_2_`),
as the VirES for Swarm HAPI server (`https://vires.services/hapi/data`) returns them: the
HAPI JSON header and the 30 s lines unchanged, cut by `tools/cutFixtures.py` from the month
files in DATAPOOL (fetched by `setupNonGravForces('FetchPool')` until 0.22; downloaded by the
user since 1.0.0). Swarm data are provided by the
European Space Agency, freely and openly, and their use is subject to ESA's terms as the
header of every file names them (`https://vires.services/data_terms`). **Data provided by
the European Space Agency (ESA), Swarm mission.** They are not covered by the MIT licence of
this toolbox.

### ESA TOLEOS accelerometer densities (2026-10-28)

`data/samples/toleos/` holds six hours each of TU Delft's accelerometer-derived thermosphere
densities of CHAMP (`CH_OPER_DNS_ACC_2_`), GRACE-A (`GR_OPER_DNS1ACC_2_`) and GRACE-FO 1
(`GF_OPER_DNS1ACC_2_`), ESA TOLEOS version 02, as the VirES for Swarm HAPI server returns them
(header unchanged), cut by `tools/cutFixtures.py` from the month files
in DATAPOOL (fetched by `setupNonGravForces('DensityMonths')` until 0.22; downloaded by the user
since 1.0.0). The datasets are published under
**CC BY 4.0** and are subject to ESA's terms as every file's header names them
(`https://vires.services/data_terms`): reuse is allowed, commercial use included, with
attribution to ESA (TOLEOS) and TU Delft. They are not covered by the MIT licence of this
toolbox.

### Licence classes for an installer (2026-11-06)

`NonGravForces.dataCatalog` gives every product NonGravForces reads a licence class
and names the heading of this file that records it: `open` (reuse allowed with attribution),
`academic` (research, academic, non-profit or non-commercial use only), `unstated` (no licence and no grant in
the package; nothing may be inferred from that) or `unreviewed` (the provider's terms apply and
this repository has not reviewed them; no heading here). The class says what this file records,
and nothing more; it is not legal advice.
