classdef (Abstract) Sensor
%SENSOR Abstract measurement model: maps true non-gravitational dynamics to an observable.
%
%   The physics core (NonGravForces.Model) produces the TRUE quantities: the
%   non-gravitational acceleration (3xK, m/s^2, body frame) and -- from the
%   attitude provider via referenceSystem -- the body rate omega and its
%   derivative omegaDot (3xK, rad/s and rad/s^2, body frame). A Sensor maps these
%   to what a particular instrument reads, and provides the partials of that
%   reading with respect to its own calibration parameters. A caller that
%   simulates a reading writes against THIS interface, so a new instrument
%   (optical, MEMS, cold-atom, drag-free residual) is one new subclass and zero
%   changes elsewhere. (app.calibrate and app.fitCalibration do not go through
%   it: they fit timeSeriesPreparation Arcs with the CRN kernel of
%   timeSeriesPreparation.crnKernel, the same kernel sensor.Electrostatic uses.)
%
% ABSTRACT METHODS (every subclass implements)
%   y          = observe(obj, dyn)           the reading for the true dynamics dyn
%   [J, names] = partials(obj, dyn)          d(y.value)/d(theta), (Na*M) x P, axis fastest;
%                                            names (1xP) names theta
%   asd        = noiseModel(obj, f_Hz)       one-sided ASD [unit of y.value / sqrt(Hz)] at f,
%                                            Na x N for N frequencies
%   n          = numParameters(obj)          P
%
%   dyn, the input (a 1x1 struct; K samples at 'SampleRate'):
%     .a                3xK    m/s^2    non-gravitational acceleration, BODY frame (required)
%     .epoch            1xK    -        sample times: seconds, datetime, or a referenceSystem
%                                       epoch (optional unless a subclass says otherwise)
%     subclass-specific, each in the BODY frame:
%     .omega            3xK    rad/s    body rate w.r.t. inertial, skew(omega) = R' Rdot for R
%                                       body -> inertial (Electrostatic; AtomInterferometer
%                                       with 'Coriolis')
%     .omegaDot         3xK    rad/s^2  its time derivative (Electrostatic)
%     .gravityGradient  3x3xK  1/s^2    gravity gradient (Electrostatic, optional)
%     .atomVelocity     3xK    m/s      atom cloud relative to the instrument (AtomInterferometer
%                                       with 'Coriolis')
%   y, the output (a 1x1 struct; Na axes, M output samples, M = K unless a subclass samples):
%     .value  NaxM  the reading, in the subclass's unit and frame (y.frame)
%     .mask   NaxM  logical, true where the reading is valid
%     .frame  1x1   string naming the frame of .value
%     .epoch  1xM   the epochs of the kept samples, in the form dyn.epoch was given ([] without it)
%     .info   1x1   struct, subclass-specific (provenance included)
%
% PROPERTIES
%   name        string   instrument label
%   axes        string   e.g. ["x","y","z"] in the sensor frame (Na = numel(axes))
%   sampleRate  double   Hz, the rate of dyn
%
% ERRORS
%   Subclasses use NonGravForces.fail("<Subclass>", ...).
%
% REFERENCES
%   Zahzam N. et al. (2022) Remote Sens. 14:3273 (hybrid cold-atom and electrostatic
%   accelerometry); HANDOVER.md Rev 2.0, WP-29.
%
% See also NonGravForces.sensor.Electrostatic, NonGravForces.sensor.AtomInterferometer, NonGravForces.sensor.DragFree.
%
% KEYWORDS sensor measurement model interface quantum accelerometer
% Created 2026-08-27 by Claude Fable 5 (Anthropic).
    properties (SetAccess = protected)
        name (1,1) string = ""
        axes (1,:) string = ["x","y","z"]
        sampleRate (1,1) double = 1
    end
    methods (Abstract)
        y = observe(obj, dyn)
        [J, names] = partials(obj, dyn)
        asd = noiseModel(obj, f_Hz)
        n = numParameters(obj)
    end
end
