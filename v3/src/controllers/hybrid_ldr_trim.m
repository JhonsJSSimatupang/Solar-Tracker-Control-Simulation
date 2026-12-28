function [trimAz, trimEl, sensorStatus] = hybrid_ldr_trim(ldrTop, ldrBot, ldrEast, ldrWest, poaIrradiance, options)
% HYBRID_LDR_TRIM  Optical 4-quadrant LDR closed-loop fine-trim and fault guard.
%
%   [TRIMAZ, TRIMEL, SENSORSTATUS] = HYBRID_LDR_TRIM(TOP, BOT, EAST, WEST, POA)
%   computes bounded angular trim offsets (in degrees) from a 4-quadrant LDR
%   optical bridge to refine the astronomical NOAA/Meeus open-loop target.
%   When irradiance is below the clear-sky threshold or a sensor fault is
%   detected (open/short circuit or non-finite reading), trim falls back to
%   zero so the tracker relies purely on deterministic astronomical ephemeris.
%
%   Inputs (Volts, 0 to 5 V):
%       ldrTop, ldrBot      Elevation-axis differential LDR pair (V)
%       ldrEast, ldrWest    Azimuth-axis differential LDR pair (V)
%       poaIrradiance       Plane-of-array irradiance (kW/m^2)
%
%   Options:
%       GainAzimuth         Optical sensitivity scale (default 2.5)
%       GainElevation       Optical sensitivity scale (default 2.5)
%       MaxTrimDeg          Maximum optical correction bound (default 5.0 deg)
%       DeadbandVolts       Differential voltage noise deadband (default 0.02 V)
%       MinIrradianceKw     Minimum POA for active optical trim (default 0.25 kW/m^2)
%       MinValidVolts       Short-circuit fault floor (default 0.05 V)
%       MaxValidVolts       Open-circuit fault ceiling (default 4.95 V)
%
%   Outputs:
%       trimAz              Azimuth trim correction (deg)
%       trimEl              Elevation/tilt trim correction (deg)
%       sensorStatus        Struct with fields: active, sensorFault, modeLabel
%
%   Example:
%       [az, el, st] = hybrid_ldr_trim(2.6, 2.4, 2.5, 2.5, 0.85);
%
%   See also TRACKER_MODE_LOGIC, DETECT_TRACKER_FAULT, PROJECT_CONFIG.

% AI-assisted: refined optical trim and fault-guard validation with Antigravity.
% Integrated from author's Hybrid Dual-Axis LDR module.

arguments
    ldrTop (1, 1) double
    ldrBot (1, 1) double
    ldrEast (1, 1) double
    ldrWest (1, 1) double
    poaIrradiance (1, 1) double
    options.GainAzimuth (1, 1) double {mustBeNonnegative} = 2.5
    options.GainElevation (1, 1) double {mustBeNonnegative} = 2.5
    options.MaxTrimDeg (1, 1) double {mustBeNonnegative} = 5.0
    options.DeadbandVolts (1, 1) double {mustBeNonnegative} = 0.02
    options.MinIrradianceKw (1, 1) double {mustBeNonnegative} = 0.25
    options.MinValidVolts (1, 1) double = 0.05
    options.MaxValidVolts (1, 1) double = 4.95
end

if options.MinValidVolts >= options.MaxValidVolts
    error('hybrid_ldr_trim:InvalidVoltageBounds', ...
        'MinValidVolts must be strictly less than MaxValidVolts.');
end

voltages = [ldrTop, ldrBot, ldrEast, ldrWest];
outOfBounds = any(~isfinite(voltages)) || ...
    any(voltages < options.MinValidVolts) || ...
    any(voltages > options.MaxValidVolts);

if outOfBounds
    trimAz = 0.0;
    trimEl = 0.0;
    sensorStatus.active = false;
    sensorStatus.sensorFault = true;
    sensorStatus.modeLabel = "ASTRO_FALLBACK_SENSOR_FAULT";
    return
end

if ~isfinite(poaIrradiance) || poaIrradiance < options.MinIrradianceKw
    trimAz = 0.0;
    trimEl = 0.0;
    sensorStatus.active = false;
    sensorStatus.sensorFault = false;
    sensorStatus.modeLabel = "ASTRO_OPEN_LOOP_LOW_IRR";
    return
end

% Normalized differential bridge ratios (-1 to +1).
sumAz = max(ldrEast + ldrWest, 1e-3);
sumEl = max(ldrTop + ldrBot, 1e-3);

diffAz = (ldrEast - ldrWest) / sumAz;
diffEl = (ldrTop - ldrBot) / sumEl;

% Apply differential voltage deadband to reject sensor noise.
if abs(ldrEast - ldrWest) <= options.DeadbandVolts
    diffAz = 0.0;
end
if abs(ldrTop - ldrBot) <= options.DeadbandVolts
    diffEl = 0.0;
end

rawTrimAz = options.GainAzimuth * diffAz * 5.0;
rawTrimEl = options.GainElevation * diffEl * 5.0;

trimAz = min(max(rawTrimAz, -options.MaxTrimDeg), options.MaxTrimDeg);
trimEl = min(max(rawTrimEl, -options.MaxTrimDeg), options.MaxTrimDeg);

sensorStatus.active = true;
sensorStatus.sensorFault = false;
sensorStatus.modeLabel = "HYBRID_ASTRO_LDR_CLOSED_LOOP";
end
