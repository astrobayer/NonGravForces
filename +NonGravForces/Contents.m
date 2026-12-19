% NONGRAVFORCES  Non-gravitational forces, torques and partials for LEO satellites.
% Version 5.0.0  19-Dec-2026
%
% Single point of access
%   Model              - Configure once, evaluate many: accel | torque | evaluate |
%                        series | partials | budget
%   optionSet          - The options of a unit: complete, checked, stamped (target "model"
%                        with the presets fast/standard/precise)
%
% Core (L0)
%   const              - Constants owned by this toolbox (S0, sigmaSB, species)
%   toolboxVersion     - Semantic version, one authority
%   dependencyReport   - Presence and version of the five ecosystem toolboxes and MICE
%   fail               - The one place errors are raised from (identifier
%                        taxonomy, correction hints)
%   buildMex           - Build the MEX gateways in mex/ (nrlmsise00, nrlmsis21, hwm14,
%                        dtm2020, kernel, rhs; never committed) or report their state
%   provenance         - Metadata record that travels with every result
%   dataCatalog        - Every product the toolbox reads: where to download it, which
%                        files, the folder below the pool; [ok]/[missing] per product
%   dataPool           - Optional helper for the root of the shared data pool: the
%                        argument, else DATAPOOL (nothing in the toolbox calls it)
%   absolutePath       - Rule 4: a folder or a file to write is an absolute path
%   filePath           - Rule 4: a file to read is an absolute path or a bare name on
%                        the MATLAB path
%   downloadData       - Download the products the toolbox reads into the pool (the one
%                        unit that reaches the network; setup never calls it; shows the
%                        licences and asks acceptance of the academic-only ones)
%
% Layers (see doc)
%   io      - readers over gracefoReading, space weather, mass, CERES, IGRF
%   env     - density, wind, eclipse, Earth radiance, magnetic field, sources
%   geom    - macro models, self-shadowing, thermal state, attitude provider
%   kernel  - per-panel gas-surface and radiation forces, body torques,
%             partials, and the compiled single-epoch path
%   sensor  - measurement models: electrostatic, atom interferometer, drag-free
%   app     - calibration (through lsqvce.fit), force budget, density inversion,
%             the integrator entry DynamicsSource
%
% Dependencies (called by qualified name, never copied or wrapped)
%   referenceSystem >= 9.0   time, frames, ephemerides, attitude kinematics, the data pool
%   gracefoReading  >= 4.0   GRACE-FO Level-1B reading (poolFiles: the day archives in the pool)
%   gjToolbox >= 0.14        orbit integration (optional, for app.DynamicsSource; odeSuite)
%   timeSeriesPreparation >= 3.0  the L1B CRN filter, mask/QC stages (optional; app.calibrate)
%   lsqvce >= 9.0            the least-squares estimator (optional; app.fitCalibration)
