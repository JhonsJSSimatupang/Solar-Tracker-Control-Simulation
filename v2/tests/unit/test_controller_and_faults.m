classdef test_controller_and_faults < matlab.unittest.TestCase
    % TEST_CONTROLLER_AND_FAULTS  Unit tests for UT-CTRL-01..03, WIND_STOW, and fault detection.
    %
    %   Covers the planned PID controller checks (docs/TEST_PLAN.md Section 6.7),
    %   high-wind stow hysteresis in tracker_mode_logic, and telemetry fault
    %   detection in detect_tracker_fault.

    % AI-assisted: controller, wind-stow, and fault-detector tests drafted with Antigravity.

    methods (Test)
        function testPidProportionalAndFilteredMeasurementDerivative(testCase)
            % UT-CTRL-01: Proportional term responds to target step without
            % derivative kick when measurement is stationary, and derivative
            % opposes positive measurement motion.
            cfg = project_config();
            c = cfg.controller.azimuth;
            Ts = cfg.simulation.controllerSampleTime;
            wf = c.plantFilterCoefficient;

            % Step target from 0 to 10 deg while measurement stays at 0 deg.
            [uStep, st] = localPidStep(struct(), 10, 0, c, Ts);
            expectedP = c.plantKp * 10;
            expectedI = c.plantKi * 10 * Ts;
            testCase.verifyEqual(uStep, expectedP + expectedI, 'AbsTol', 1e-12);

            % Now advance measurement by +1 deg at constant target 10 deg:
            % derivative on measurement must subtract a positive damping term.
            [uMove, ~] = localPidStep(st, 10, 1, c, Ts);
            alpha = wf * Ts / (1 + wf * Ts);
            expectedD = c.plantKd * wf * (1 - alpha);
            expectedNoD = c.plantKp * 9 + c.plantKi * (10 + 9) * Ts;
            testCase.verifyLessThan(uMove, expectedNoD);
            testCase.verifyEqual(expectedNoD - uMove, expectedD, 'RelTol', 1e-9);
        end

        function testPidAntiWindupClampsIntegral(testCase)
            % UT-CTRL-02: Under sustained large error, integrator stays
            % clamped to outputMax / Ki and never winds up indefinitely.
            cfg = project_config();
            c = cfg.controller.azimuth;
            Ts = cfg.simulation.controllerSampleTime;

            st = struct();
            for k = 1:5000
                [u, st] = localPidStep(st, 100, 0, c, Ts);
            end
            testCase.verifyEqual(u, c.outputMax, 'AbsTol', 1e-12);
            testCase.verifyLessThanOrEqual(st.integralState, ...
                c.outputMax / c.plantKi + 1e-12);
        end

        function testPidVoltageAndRateLimits(testCase)
            % UT-CTRL-03: Command stays within [-24, +24] V and respects
            % configured slew-rate limit.
            cfg = project_config();
            c = cfg.controller.azimuth;
            c.rateLimit = 100; % V/s -> max 1 V per 10 ms step
            Ts = cfg.simulation.controllerSampleTime;

            st = struct('integralState', 0, 'dFilterState', 0, 'prevOutput', 0);
            [u1, st] = localPidStep(st, 50, 0, c, Ts);
            testCase.verifyEqual(u1, 1.0, 'AbsTol', 1e-12);

            [u2, ~] = localPidStep(st, -50, 0, c, Ts);
            testCase.verifyEqual(u2, 0.0, 'AbsTol', 1e-12);
            testCase.verifyLessThanOrEqual(abs(u1), c.outputMax);
            testCase.verifyLessThanOrEqual(abs(u2), c.outputMax);
        end

        function testWindStowHysteresisAndPriority(testCase)
            sun = struct('azimuth', 120, 'elevation', 45);
            measured = struct('azimuth', 120, 'tilt', 45);

            % Normal wind -> DAY_TRACK or DEADBAND_HOLD
            [cmd, state] = tracker_mode_logic([], sun, measured, 'WindSpeed', 5);
            testCase.verifyNotEqual(cmd.mode, "WIND_STOW");

            % Gust >= 15 m/s -> WIND_STOW to horizontal stow (0, 0)
            [cmd, state] = tracker_mode_logic(state, sun, measured, 'WindSpeed', 16);
            testCase.verifyEqual(cmd.mode, "WIND_STOW");
            testCase.verifyEqual(cmd.targetTilt, 0, 'AbsTol', 1e-12);
            testCase.verifyTrue(cmd.motorsEnabled);

            % Hysteresis band (13 m/s > 12 m/s resume) -> remains in WIND_STOW
            [cmd, state] = tracker_mode_logic(state, sun, ...
                struct('azimuth', 0, 'tilt', 0), 'WindSpeed', 13);
            testCase.verifyEqual(cmd.mode, "WIND_STOW");
            testCase.verifyFalse(cmd.motorsEnabled); % arrived at stow

            % Below 12 m/s -> resumes DAY_TRACK
            [cmd, state] = tracker_mode_logic(state, sun, ...
                struct('azimuth', 0, 'tilt', 0), 'WindSpeed', 10);
            testCase.verifyEqual(cmd.mode, "DAY_TRACK");
            testCase.verifyTrue(cmd.motorsEnabled);

            % FAULT_SAFE still takes priority over WIND_STOW
            [cmd, ~] = tracker_mode_logic(state, sun, measured, ...
                'WindSpeed', 20, 'Fault', true);
            testCase.verifyEqual(cmd.mode, "FAULT_SAFE");
            testCase.verifyFalse(cmd.motorsEnabled);
        end

        function testInvalidWindHysteresisRejected(testCase)
            testCase.verifyError(@() tracker_mode_logic([], ...
                struct('azimuth', 120, 'elevation', 45), ...
                struct('azimuth', 120, 'tilt', 45), ...
                'WindSpeedThreshold', 12, 'WindSpeedResume', 15), ...
                'tracker_mode_logic:InvalidWindHysteresis');
        end

        function testFaultDetectorNominalTelemetry(testCase)
            tel = localHealthyTelemetry(100, 30);
            [flt, ~] = detect_tracker_fault([], tel);
            testCase.verifyFalse(flt.detected);
            testCase.verifyFalse(flt.ldrFault);
            testCase.verifyEqual(flt.code, "NONE");
        end

        function testFaultDetectorEncoderAndOvercurrent(testCase)
            % NaN reading
            telNan = localHealthyTelemetry(NaN, 30);
            [flt, ~] = detect_tracker_fault([], telNan);
            testCase.verifyTrue(flt.detected);
            testCase.verifyEqual(flt.code, "ENCODER_NAN");

            % Out-of-range tilt
            telRange = localHealthyTelemetry(100, 120);
            [flt, ~] = detect_tracker_fault([], telRange);
            testCase.verifyTrue(flt.detected);
            testCase.verifyEqual(flt.code, "ENCODER_RANGE");

            % Sudden encoder jump
            [~, st] = detect_tracker_fault([], localHealthyTelemetry(100, 30));
            [flt, ~] = detect_tracker_fault(st, localHealthyTelemetry(160, 30));
            testCase.verifyTrue(flt.detected);
            testCase.verifyEqual(flt.code, "ENCODER_JUMP");

            % Motor overcurrent (> 1.05 * 5 A = 5.25 A)
            telOc = localHealthyTelemetry(100, 30);
            telOc.azimuthCurrent = 5.6;
            [flt, ~] = detect_tracker_fault([], telOc);
            testCase.verifyTrue(flt.detected);
            testCase.verifyEqual(flt.code, "OVERCURRENT_AZIMUTH");
        end

        function testFaultDetectorStallAndSafeStateHandover(testCase)
            st = [];
            modeState = [];
            sun = struct('azimuth', 120, 'elevation', 45);
            measured = struct('azimuth', 90, 'tilt', 30);

            % Sustained high voltage (18 V) with zero motion for 5 seconds.
            for k = 1:5
                tel = localHealthyTelemetry(90, 30);
                tel.azimuthVoltage = 18.0;
                tel.azimuthRate = 0.0;
                tel.dt = 1.0;
                [flt, st] = detect_tracker_fault(st, tel, 'StallDuration', 5.0);
                [cmd, modeState] = tracker_mode_logic(modeState, sun, measured, ...
                    'Fault', flt.detected);
            end
            testCase.verifyTrue(flt.detected);
            testCase.verifyEqual(flt.code, "STALL_AZIMUTH");
            testCase.verifyEqual(cmd.mode, "FAULT_SAFE");
            testCase.verifyFalse(cmd.motorsEnabled);

            % LDR fault alone does NOT shut down the tracker (non-critical fallback).
            telLdr = localHealthyTelemetry(90, 30);
            telLdr.ldrVoltages = [0.0, 2.5, 2.5, 2.5];
            [fltLdr, ~] = detect_tracker_fault([], telLdr);
            testCase.verifyFalse(fltLdr.detected);
            testCase.verifyTrue(fltLdr.ldrFault);
        end
    end
end

function [u, state] = localPidStep(state, target, measurement, c, Ts)
% Discrete counterpart of the PID controller in models/build_tracker_plant_model.m.
if isempty(fieldnames(state))
    state.integralState = 0;
    state.dFilterState = 0;
    state.prevOutput = 0;
end

err = target - measurement;
pTerm = c.plantKp * err;

% Clamped integrator (matches Integrator Limited block).
iMax = c.outputMax / c.plantKi;
iMin = c.outputMin / c.plantKi;
state.integralState = min(max(state.integralState + err * Ts, iMin), iMax);
iTerm = c.plantKi * state.integralState;

% Filtered derivative on measurement: Kd * wf * s / (s + wf)
wf = c.plantFilterCoefficient;
alpha = wf * Ts / (1 + wf * Ts);
dRaw = c.plantKd * wf * (measurement - state.dFilterState);
state.dFilterState = state.dFilterState + alpha * (measurement - state.dFilterState);
dTerm = dRaw * (1 - alpha);

uRaw = pTerm + iTerm - dTerm;

% Rate limiter then voltage saturation.
maxDelta = c.rateLimit * Ts;
uRate = state.prevOutput + min(max(uRaw - state.prevOutput, -maxDelta), maxDelta);
u = min(max(uRate, c.outputMin), c.outputMax);
state.prevOutput = u;
end

function tel = localHealthyTelemetry(az, tilt)
tel = struct( ...
    'azimuth', az, ...
    'tilt', tilt, ...
    'azimuthCurrent', 0.8, ...
    'tiltCurrent', 1.1, ...
    'azimuthVoltage', 1.5, ...
    'tiltVoltage', 1.8, ...
    'azimuthRate', 0.2, ...
    'tiltRate', 0.1, ...
    'ldrVoltages', [2.5, 2.5, 2.5, 2.5], ...
    'dt', 1.0);
end
