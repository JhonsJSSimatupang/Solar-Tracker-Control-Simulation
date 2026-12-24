function [code, state] = detect_axis_fault(state, angle, command, voltage, current, p)
% DETECT_AXIS_FAULT  Motor and angle-sensor fault detection for one axis.
%
%   [CODE, STATE] = DETECT_AXIS_FAULT(STATE, ANGLE, COMMAND, VOLTAGE,
%   CURRENT, P) is called once per control step. STATE comes from
%   FAULT_DETECTOR_STATE. ANGLE and COMMAND are in degrees at the axis,
%   VOLTAGE and CURRENT are the armature values. P has the fields dt, Ra, Ke,
%   N, currentLimit, minAngle, maxAngle, maxRate.
%
%   CODE (not latched; the caller latches it):
%       0  no fault
%       1  sensor invalid: out of range, or a jump faster than the motor can
%       2  motor open: no current for 0.3 s although the voltage would drive
%          more than 1 A through a stopped healthy motor
%       3  motor stall: more than 60 % of the current limit and no motion, 1 s
%       4  sensor mismatch: the speed computed from voltage and current
%          differs from the sensor speed by more than 5 deg/s for 0.5 s
%       5  following error: more than 5 deg from the command for 3 s
%
%   The electrical speed estimate is (V - Ra*i)/Ke/N. It depends on the
%   armature resistance; the 5 deg/s threshold leaves room for some error.
%   Thresholds were set on a simulation without sensor noise.
%
%#codegen
% AI-assisted: implementation drafted with Claude Code. Author review pending.

code = 0;

jump = 0;
if state.samples > 0
    jump = abs(angle - state.angles(1)) / p.dt;
end

estimate = (voltage - p.Ra * current) / p.Ke / p.N * 180 / pi;
if state.samples == 0
    state.angles(:) = angle;
end
oldest = state.angles(end);
state.angles = [angle; state.angles(1:end-1)];
state.rates = [estimate; state.rates(1:end-1)];
state.samples = state.samples + 1;

sensorRate = (angle - oldest) / (numel(state.angles) * p.dt);
electricalRate = mean(state.rates);
filled = state.samples > numel(state.angles);

state.openTime = local_timer(state.openTime, ...
    abs(current) < 0.05 && abs(voltage) > p.Ra * 1.0, p.dt);
state.stallTime = local_timer(state.stallTime, ...
    filled && abs(current) > 0.6 * p.currentLimit && abs(sensorRate) < 0.1, p.dt);
state.mismatchTime = local_timer(state.mismatchTime, ...
    filled && abs(current) >= 0.05 && abs(electricalRate - sensorRate) > 5, p.dt);
state.followTime = local_timer(state.followTime, ...
    abs(command - angle) > 5, p.dt);

if angle < p.minAngle || angle > p.maxAngle || jump > p.maxRate
    code = 1;
elseif state.openTime >= 0.3
    code = 2;
elseif state.stallTime >= 1
    code = 3;
elseif state.mismatchTime >= 0.5
    code = 4;
elseif state.followTime >= 3
    code = 5;
end
end

function t = local_timer(t, condition, dt)
if condition
    t = t + dt;
else
    t = 0;
end
end
