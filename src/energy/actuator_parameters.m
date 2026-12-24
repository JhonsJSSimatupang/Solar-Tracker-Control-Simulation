function params = actuator_parameters(mode)
% ACTUATOR_PARAMETERS  Motor and gear data for TRACKER_ACTUATOR_ENERGY.
%
%   PARAMS = ACTUATOR_PARAMETERS("dual") builds both axes from
%   PROJECT_CONFIG. ACTUATOR_PARAMETERS("azimuth") is the single-axis case:
%   there is no elevation motor, so the gravity amplitude is zeroed; a zero
%   disturbance and a constant tilt give exactly zero elevation energy.
%
%   See also TRACKER_ACTUATOR_ENERGY, COMPARE_DAILY_ENERGY.

cfg = project_config();

params.azimuth.gearRatio = cfg.tracker.azimuth.gearRatio;
params.azimuth.gearEfficiency = cfg.tracker.azimuth.gearEfficiency;
params.azimuth.staticFriction = cfg.actuator.azimuth.staticFriction;
params.azimuth.torqueConstant = cfg.actuator.azimuth.torqueConstant;
params.azimuth.backEmfConstant = cfg.actuator.azimuth.backEmfConstant;
params.azimuth.armatureResistance = ...
    cfg.actuator.azimuth.armatureResistance;
params.azimuth.ratedVoltage = cfg.actuator.azimuth.ratedVoltage;
params.azimuth.currentLimit = cfg.actuator.azimuth.currentLimit;
params.azimuth.disturbanceTorque = cfg.tracker.windMeanTorque;

params.elevation.gearRatio = cfg.tracker.elevation.gearRatio;
params.elevation.gearEfficiency = cfg.tracker.elevation.gearEfficiency;
params.elevation.staticFriction = cfg.actuator.elevation.staticFriction;
params.elevation.torqueConstant = cfg.actuator.elevation.torqueConstant;
params.elevation.backEmfConstant = cfg.actuator.elevation.backEmfConstant;
params.elevation.armatureResistance = ...
    cfg.actuator.elevation.armatureResistance;
params.elevation.ratedVoltage = cfg.actuator.elevation.ratedVoltage;
params.elevation.currentLimit = cfg.actuator.elevation.currentLimit;
params.elevation.gravityTorqueAmplitude = cfg.tracker.panel.mass * 9.81 ...
    * cfg.tracker.panel.centerOfMassOffset;

if strcmp(mode, 'azimuth')
    params.elevation.gravityTorqueAmplitude = 0;
    params.azimuth.disturbanceTorque = cfg.tracker.windMeanTorque;
end
end
