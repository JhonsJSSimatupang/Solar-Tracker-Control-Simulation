classdef test_fault_detection < matlab.unittest.TestCase
    % TEST_FAULT_DETECTION  Unit tests for DETECT_AXIS_FAULT.

    % AI-assisted: test cases drafted with Claude Code. Author review pending.

    methods (Test)
        function testHealthyMotionIsNotAFault(testCase)
            p = local_params();
            code = local_feed(p, 5, @(t) 2 * t, @(t) 2 * t, ...
                local_voltage(p, 2, 1), 1);

            testCase.verifyEqual(code, zeros(size(code)));
        end

        function testOutOfRangeReading(testCase)
            code = detect_axis_fault(fault_detector_state(), -999, 0, 0, 0, ...
                local_params());

            testCase.verifyEqual(code, 1);
        end

        function testImpossibleJump(testCase)
            p = local_params();
            [~, state] = detect_axis_fault(fault_detector_state(), 20, 20, 1, 1, p);
            code = detect_axis_fault(state, 30, 20, 1, 1, p);

            testCase.verifyEqual(code, 1);
        end

        function testOpenMotorAfterThreeTenthsOfASecond(testCase)
            code = local_feed(local_params(), 1, @(t) 10, @(t) 10, 5, 0);

            testCase.verifyEqual(code(20), 0);
            testCase.verifyEqual(code(end), 2);
        end

        function testStall(testCase)
            code = local_feed(local_params(), 2, @(t) 10, @(t) 10, 4.8, 4);

            testCase.verifyEqual(code(50), 0);
            testCase.verifyEqual(code(end), 3);
        end

        function testStuckSensorWhileMotorTurns(testCase)
            p = local_params();
            code = local_feed(p, 2, @(t) 10, @(t) 10, local_voltage(p, 10, 1), 1);

            testCase.verifyEqual(code(end), 4);
        end

        function testFollowingError(testCase)
            p = local_params();
            code = local_feed(p, 4, @(t) 10, @(t) 16, local_voltage(p, 0, 1), 1);

            testCase.verifyEqual(code(250), 0);
            testCase.verifyEqual(code(end), 5);
        end

        function testDetectedFaultPutsModeLogicInSafeState(testCase)
            code = detect_axis_fault(fault_detector_state(), -999, 0, 0, 0, ...
                local_params());
            sun = struct('azimuth', 90, 'elevation', 45);
            measured = struct('azimuth', 90, 'tilt', 45);
            command = tracker_mode_logic([], sun, measured, 'fault', code > 0);

            testCase.verifyEqual(command.mode, "FAULT_SAFE");
            testCase.verifyFalse(command.motorsEnabled);
        end
    end
end

function p = local_params()
p = struct('dt', 0.01, 'Ra', 1.2, 'Ke', 0.05, 'N', 100, 'currentLimit', 5, ...
    'minAngle', -185, 'maxAngle', 365, 'maxRate', 330);
end

function v = local_voltage(p, rate, current)
% Armature voltage of a healthy motor turning the axis at RATE deg/s.
v = p.Ra * current + p.Ke * p.N * rate * pi / 180;
end

function code = local_feed(p, duration, angle, command, voltage, current)
state = fault_detector_state();
t = (0:p.dt:duration)';
code = zeros(size(t));
for k = 1:numel(t)
    [code(k), state] = detect_axis_fault(state, angle(t(k)), command(t(k)), ...
        voltage, current, p);
end
end
