function [fault, state] = detect_tracker_fault(state, telemetry, options)
% DETECT_TRACKER_FAULT  Detect encoder, motor overcurrent, stall, and LDR faults.
%
%   [FAULT, STATE] = DETECT_TRACKER_FAULT(STATE, TELEMETRY) evaluates one
%   telemetry sample from the dual-axis tracker and reports whether a critical
%   fault requires entering FAULT_SAFE in TRACKER_MODE_LOGIC, or whether an
%   optical LDR fault requires falling back to open-loop astronomical tracking.
%
%   Pass STATE = [] on the first call and pass the returned STATE on each
%   subsequent call.
%
%   TELEMETRY struct fields:
%       azimuth           measured azimuth angle (deg)
%       tilt              measured panel tilt angle (deg)
%       azimuthCurrent    azimuth motor armature current (A)
%       tiltCurrent       elevation motor armature current (A)
%       azimuthVoltage    azimuth applied motor voltage (V)
%       tiltVoltage       elevation applied motor voltage (V)
%       dt                time step since previous sample (s, optional, default 1)
%       azimuthRate       measured azimuth rate (deg/s, optional)
%       tiltRate          measured tilt rate (deg/s, optional)
%       ldrVoltages       [top, bot, east, west] LDR voltages (V, optional)
%
%   Options:
%       CurrentLimit            nominal driver current limit (default 5.0 A)
%       OvercurrentFactor       trip multiplier on CurrentLimit (default 1.05)
%       StallVoltageThreshold   voltage above which zero motion is stall (default 10.0 V)
%       StallRateThreshold      angular rate below which axis is stalled (default 0.05 deg/s)
%       StallDuration           sustained stall time before trip (default 5.0 s)
%       MinTilt                 minimum plausible tilt reading (default -5.0 deg)
%       MaxTilt                 maximum plausible tilt reading (default 95.0 deg)
%       MaxAngleStepDeg         maximum plausible single-step encoder jump (default 30.0 deg)
%       MinLdrVolts             LDR short-circuit floor (default 0.05 V)
%       MaxLdrVolts             LDR open-circuit ceiling (default 4.95 V)
%       Reset                   clear stall timers on recovery (default false)
%
%   FAULT output struct:
%       detected    true for critical encoder, overcurrent, or stall fault
%       code        string fault identifier ("NONE" when healthy)
%       ldrFault    true when optical LDR readings are out of valid bounds
%       detail      human-readable diagnostic description
%
%   See also TRACKER_MODE_LOGIC, HYBRID_LDR_TRIM.

% AI-assisted: fault detection logic and diagnostics drafted with Antigravity.

arguments
    state
    telemetry (1, 1) struct
    options.CurrentLimit (1, 1) double {mustBePositive} = 5.0
    options.OvercurrentFactor (1, 1) double {mustBeGreaterThanOrEqual(options.OvercurrentFactor, 1.0)} = 1.05
    options.StallVoltageThreshold (1, 1) double {mustBePositive} = 10.0
    options.StallRateThreshold (1, 1) double {mustBeNonnegative} = 0.05
    options.StallDuration (1, 1) double {mustBePositive} = 5.0
    options.MinTilt (1, 1) double = -5.0
    options.MaxTilt (1, 1) double = 95.0
    options.MaxAngleStepDeg (1, 1) double {mustBePositive} = 30.0
    options.MinLdrVolts (1, 1) double = 0.05
    options.MaxLdrVolts (1, 1) double = 4.95
    options.Reset (1, 1) logical = false
end

if isfield(telemetry, 'dt') && isfinite(telemetry.dt) && telemetry.dt > 0
    dt = telemetry.dt;
else
    dt = 1.0;
end

firstCall = isempty(state);
if firstCall || options.Reset
    state.prevAzimuth = telemetry.azimuth;
    state.prevTilt = telemetry.tilt;
    state.azimuthStallTime = 0.0;
    state.tiltStallTime = 0.0;
end

% Optical LDR fault check (non-critical: falls back to astronomical mode).
ldrFault = false;
if isfield(telemetry, 'ldrVoltages') && ~isempty(telemetry.ldrVoltages)
    vLdr = telemetry.ldrVoltages(:);
    ldrFault = any(~isfinite(vLdr)) || ...
        any(vLdr < options.MinLdrVolts) || ...
        any(vLdr > options.MaxLdrVolts);
end

% Check critical telemetry finiteness first.
coreSignals = [telemetry.azimuth, telemetry.tilt, ...
    telemetry.azimuthCurrent, telemetry.tiltCurrent, ...
    telemetry.azimuthVoltage, telemetry.tiltVoltage];
if any(~isfinite(coreSignals))
    fault = localMakeFault(true, "ENCODER_NAN", ldrFault, ...
        "Non-finite sensor or actuator telemetry detected.");
    return
end

% Check physical range on tilt encoder.
if telemetry.tilt < options.MinTilt || telemetry.tilt > options.MaxTilt
    fault = localMakeFault(true, "ENCODER_RANGE", ldrFault, ...
        sprintf("Tilt reading %.2f deg outside valid range [%.1f, %.1f] deg.", ...
        telemetry.tilt, options.MinTilt, options.MaxTilt));
    return
end

% Check for implausible single-step encoder jumps (wrapped on azimuth).
if ~firstCall && ~options.Reset
    azStep = abs(mod(telemetry.azimuth - state.prevAzimuth + 180, 360) - 180);
    tiltStep = abs(telemetry.tilt - state.prevTilt);
    if azStep > options.MaxAngleStepDeg || tiltStep > options.MaxAngleStepDeg
        fault = localMakeFault(true, "ENCODER_JUMP", ldrFault, ...
            sprintf("Encoder step jump detected (az %.2f deg, tilt %.2f deg).", ...
            azStep, tiltStep));
        return
    end
end

% Compute or read angular rates (deg/s).
if isfield(telemetry, 'azimuthRate') && isfinite(telemetry.azimuthRate)
    azRate = abs(telemetry.azimuthRate);
else
    azRate = abs(mod(telemetry.azimuth - state.prevAzimuth + 180, 360) - 180) / dt;
end
if isfield(telemetry, 'tiltRate') && isfinite(telemetry.tiltRate)
    tiltRate = abs(telemetry.tiltRate);
else
    tiltRate = abs(telemetry.tilt - state.prevTilt) / dt;
end

% Update previous angles for next sample.
state.prevAzimuth = telemetry.azimuth;
state.prevTilt = telemetry.tilt;

% Overcurrent check.
overcurrentLimit = options.CurrentLimit * options.OvercurrentFactor;
if abs(telemetry.azimuthCurrent) > overcurrentLimit
    fault = localMakeFault(true, "OVERCURRENT_AZIMUTH", ldrFault, ...
        sprintf("Azimuth current %.2f A exceeded %.2f A trip threshold.", ...
        abs(telemetry.azimuthCurrent), overcurrentLimit));
    return
end
if abs(telemetry.tiltCurrent) > overcurrentLimit
    fault = localMakeFault(true, "OVERCURRENT_TILT", ldrFault, ...
        sprintf("Tilt current %.2f A exceeded %.2f A trip threshold.", ...
        abs(telemetry.tiltCurrent), overcurrentLimit));
    return
end

% Motor stall detection: high voltage applied with negligible motion.
if abs(telemetry.azimuthVoltage) >= options.StallVoltageThreshold && ...
        azRate <= options.StallRateThreshold
    state.azimuthStallTime = state.azimuthStallTime + dt;
else
    state.azimuthStallTime = 0.0;
end

if abs(telemetry.tiltVoltage) >= options.StallVoltageThreshold && ...
        tiltRate <= options.StallRateThreshold
    state.tiltStallTime = state.tiltStallTime + dt;
else
    state.tiltStallTime = 0.0;
end

if state.azimuthStallTime >= options.StallDuration
    fault = localMakeFault(true, "STALL_AZIMUTH", ldrFault, ...
        sprintf("Azimuth axis stalled for %.1f s under %.1f V drive.", ...
        state.azimuthStallTime, abs(telemetry.azimuthVoltage)));
    return
end
if state.tiltStallTime >= options.StallDuration
    fault = localMakeFault(true, "STALL_TILT", ldrFault, ...
        sprintf("Tilt axis stalled for %.1f s under %.1f V drive.", ...
        state.tiltStallTime, abs(telemetry.tiltVoltage)));
    return
end

if ldrFault
    detail = "Optical LDR reading out of valid range; astronomical fallback active.";
else
    detail = "All monitored telemetry within nominal bounds.";
end
fault = localMakeFault(false, "NONE", ldrFault, detail);
end

function fault = localMakeFault(detected, code, ldrFault, detail)
fault.detected = detected;
fault.code = string(code);
fault.ldrFault = ldrFault;
fault.detail = string(detail);
end
