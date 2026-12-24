function modelPath = build_fault_model()
% BUILD_FAULT_MODEL  Two-axis plant with fault injection and protection.
%
%   BUILD_FAULT_MODEL() makes models/solar_tracker_faults.slx from a copy of
%   models/solar_tracker_plant.slx. The plant model itself is not changed.
%
%   Added to the copy:
%     * Sensor Fault, Motor Fault: freezes, loses, or offsets an angle sensor, opens a
%       motor winding, or jams an axis at the time faultTime.
%     * Protection: calls DETECT_AXIS_FAULT for both axes every 10 ms and
%       latches the first fault.
%     * Safe state: drive voltage zero, both motors disconnected, and both
%       holding brakes engaged.
%     * In each axis plant: a series resistance (open winding, disconnect)
%       and a viscous brake (holding brake, jam).
%
%   The model reads its scenario from the variables faultSensor [azimuth
%   tilt] (0 none, 1 stuck, 2 lost, 3 offset), faultMotor [azimuth tilt]
%   (0 none, 1 open, 2 jam), faultTime (s) and brakeFitted (0 or 1).
%
%   See also BUILD_TRACKER_PLANT_MODEL, RUN_FAULT_SCENARIOS.

% AI-assisted: model structure drafted with Claude Code. Author review pending.

root = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(fullfile(root, 'src')));
cfg = project_config();
source = 'solar_tracker_plant';
name = 'solar_tracker_faults';
modelPath = fullfile(root, 'models', [name '.slx']);

if bdIsLoaded(name), close_system(name, 0); end
if bdIsLoaded(source), close_system(source, 0); end
if isfile(modelPath), delete(modelPath); end
load_system(fullfile(root, 'models', [source '.slx']));
save_system(source, modelPath);   % the loaded model is now the copy

ws = get_param(name, 'ModelWorkspace');
ws.assignin('faultSensor', [0 0]);
ws.assignin('faultMotor', [0 0]);
ws.assignin('faultTime', 1e9);
ws.assignin('brakeFitted', 1);

add_brake_and_switch([name '/AzimuthPlant']);
add_brake_and_switch([name '/TiltPlant']);

% The fault logic sits below the plant. Long signals travel through Goto and
% From tags, so the plant diagram keeps its layout.
rate = num2str(cfg.simulation.controllerSampleTime);
bottom = 640;

% --- Plant side ------------------------------------------------------------
% Make room for the fault tags in front of the tilt plant.
moved = get_param([name '/TiltMeas'], 'Position');
set_param([name '/TiltMeas'], 'Position', moved - [45 0 45 0]);

axes_ = {'Azimuth', 'Tilt'};
short = {'az', 'tilt'};
for k = 1:2
    a = axes_{k};
    t = short{k};
    plant = [a 'Plant'];
    % The sensor fault sits between the true angle and the measurement.
    delete_line(name, [plant '/1'], [a 'Meas/1']);
    tag_out(name, [plant '/1'], [t 'True'], 14);
    tag_in(name, [t 'Sensor'], [a 'Meas/1']);
    tag_out(name, [plant '/3'], [t 'I'], 12);
    tag_out(name, [plant '/4'], [t 'V'], 12);
    tag_out(name, [a 'Meas/1'], [t 'Meas'], -18);
    tag_out(name, ['Target' a '/1'], [t 'Cmd'], -18);
    % Drive voltage is gated by the protection.
    delete_line(name, [a 'Controller/1'], [plant '/1']);
    port = port_position(name, [plant '/1'], 'in');
    add_block('simulink/Math Operations/Product', [name '/' a 'Gate'], ...
        'ShowName', 'off', ...
        'Position', [port(1) - 60, port(2) - 12, port(1) - 35, port(2) + 12]);
    connect(name, [a 'Controller/1'], [a 'Gate/1']);
    tag_in(name, 'enable', [a 'Gate/2']);
    connect(name, [a 'Gate/1'], [plant '/1']);
    tag_in(name, [t 'Open'], [plant '/3']);
    tag_in(name, [t 'Brake'], [plant '/4']);
end

% --- Fault injection -------------------------------------------------------
% Two blocks: the motor faults must not depend on the angle, or the plant
% would close an algebraic loop through them.
add_block('simulink/User-Defined Functions/MATLAB Function', ...
    [name '/Sensor Fault'], 'Position', [160, bottom, 310, bottom + 140]);
set_code([name '/Sensor Fault'], { ...
    'function [azSensor, tiltSensor] = inject(azTrue, tiltTrue, t, type, faultTime)'
    '%#codegen'
    '% type: 0 none, 1 stuck, 2 lost (reads -999), 3 offset +10 deg'
    'persistent held'
    'if isempty(held), held = [0; 0]; end'
    'active = t >= faultTime;'
    'if ~active, held = [azTrue; tiltTrue]; end'
    'out = [azTrue; tiltTrue];'
    'for k = 1:2'
    '    if active && type(k) == 1, out(k) = held(k); end'
    '    if active && type(k) == 2, out(k) = -999; end'
    '    if active && type(k) == 3, out(k) = out(k) + 10; end'
    'end'
    'azSensor = out(1); tiltSensor = out(2);'}, rate);
add_block('simulink/User-Defined Functions/MATLAB Function', ...
    [name '/Motor Fault'], 'Position', [160, bottom + 190, 310, bottom + 310]);
set_code([name '/Motor Fault'], { ...
    'function [azOpen, tiltOpen, azJam, tiltJam] = inject(t, type, faultTime)'
    '%#codegen'
    '% type: 0 none, 1 open winding, 2 jammed'
    'active = t >= faultTime;'
    'azOpen = double(active && type(1) == 1);'
    'tiltOpen = double(active && type(2) == 1);'
    'azJam = double(active && type(1) == 2);'
    'tiltJam = double(active && type(2) == 2);'}, rate);

tag_in(name, 'azTrue', 'Sensor Fault/1');
tag_in(name, 'tiltTrue', 'Sensor Fault/2');
add_block('simulink/Sources/Digital Clock', [name '/Clock'], ...
    'SampleTime', rate, 'Position', [30, bottom + 150, 80, bottom + 170]);
add_constant(name, 'SensorFaultType', 'faultSensor', [30, bottom + 100, 80, bottom + 120]);
add_constant(name, 'MotorFaultType', 'faultMotor', [30, bottom + 240, 80, bottom + 260]);
add_constant(name, 'FaultTime', 'faultTime', [30, bottom + 290, 80, bottom + 310]);
connect(name, 'Clock/1', 'Sensor Fault/3');
connect(name, 'SensorFaultType/1', 'Sensor Fault/4');
connect(name, 'FaultTime/1', 'Sensor Fault/5');
connect(name, 'Clock/1', 'Motor Fault/1');
connect(name, 'MotorFaultType/1', 'Motor Fault/2');
connect(name, 'FaultTime/1', 'Motor Fault/3');
tag_out(name, 'Sensor Fault/1', 'azSensor', 0);
tag_out(name, 'Sensor Fault/2', 'tiltSensor', 0);

% Open winding or disconnect; brake or jam: whichever is commanded.
outputs = {'azOpen', 'tiltOpen', 'azBrake', 'tiltBrake'};
blocks = {'AzimuthOpen', 'TiltOpen', 'AzimuthBrake', 'TiltBrake'};
other = {'disabled', 'disabled', 'brake', 'brake'};
for k = 1:4
    y = bottom + 190 + 50 * (k - 1);
    add_block('simulink/Math Operations/MinMax', [name '/' blocks{k}], ...
        'Function', 'max', 'Inputs', '2', 'Position', [440, y, 470, y + 30]);
    connect(name, sprintf('Motor Fault/%d', k), [blocks{k} '/1']);
    tag_in(name, other{k}, [blocks{k} '/2']);
    tag_out(name, [blocks{k} '/1'], outputs{k}, 0);
end

% --- Protection ------------------------------------------------------------
add_block('simulink/User-Defined Functions/MATLAB Function', ...
    [name '/Protection'], 'Position', [720, bottom, 880, bottom + 360]);
set_code([name '/Protection'], { ...
    'function [enable, code, axis] = protect(azAngle, tiltAngle, azCmd, tiltCmd, ...'
    '    azV, tiltV, azI, tiltI, azP, tiltP)'
    '%#codegen'
    'persistent az tilt latchedCode latchedAxis'
    'if isempty(latchedCode)'
    '    az = fault_detector_state(); tilt = fault_detector_state();'
    '    latchedCode = 0; latchedAxis = 0;'
    'end'
    '[azCode, az] = detect_axis_fault(az, azAngle, azCmd, azV, azI, local_params(azP));'
    '[tiltCode, tilt] = detect_axis_fault(tilt, tiltAngle, tiltCmd, tiltV, tiltI, local_params(tiltP));'
    'if latchedCode == 0'
    '    if azCode > 0'
    '        latchedCode = azCode; latchedAxis = 1;'
    '    elseif tiltCode > 0'
    '        latchedCode = tiltCode; latchedAxis = 2;'
    '    end'
    'end'
    'code = latchedCode; axis = latchedAxis;'
    'enable = double(latchedCode == 0);'
    'end'
    ''
    'function p = local_params(v)'
    'p = struct(''dt'', v(1), ''Ra'', v(2), ''Ke'', v(3), ''N'', v(4), ...'
    '    ''currentLimit'', v(5), ''minAngle'', v(6), ''maxAngle'', v(7), ''maxRate'', v(8));'
    'end'}, rate);
inputs = {'azMeas', 'tiltMeas', 'azCmd', 'tiltCmd', 'azV', 'tiltV', 'azI', 'tiltI'};
for k = 1:8
    tag_in(name, inputs{k}, sprintf('Protection/%d', k));
end
parameters = {'AzimuthParameters', 'azimuth', -185, 365
    'TiltParameters', 'elevation', -5, 90};
for k = 1:2
    port = port_position(name, sprintf('Protection/%d', 8 + k), 'in');
    add_constant(name, parameters{k, 1}, ...
        detector_vector(cfg, parameters{k, 2:4}), ...
        [port(1) - 90, port(2) - 9, port(1) - 30, port(2) + 9]);
    connect(name, [parameters{k, 1} '/1'], sprintf('Protection/%d', 8 + k));
end

% One step of delay: the detector output changes the voltage that it reads.
add_block('simulink/Discrete/Unit Delay', [name '/EnableDelay'], ...
    'InitialCondition', '1', 'SampleTime', rate, ...
    'Position', [930, bottom + 45, 970, bottom + 75]);
add_block('simulink/Sources/Constant', [name '/One'], 'Value', '1', ...
    'Position', [990, bottom + 115, 1015, bottom + 135]);
add_block('simulink/Math Operations/Sum', [name '/Disabled'], ...
    'Inputs', '+-', 'Position', [1050, bottom + 105, 1075, bottom + 145]);
add_constant(name, 'BrakeFitted', 'brakeFitted', ...
    [1100, bottom + 160, 1150, bottom + 180]);
add_block('simulink/Math Operations/Product', [name '/BrakeCommand'], ...
    'Position', [1180, bottom + 130, 1210, bottom + 170]);
connect(name, 'Protection/1', 'EnableDelay/1');
connect(name, 'One/1', 'Disabled/1');
connect(name, 'EnableDelay/1', 'Disabled/2');
connect(name, 'Disabled/1', 'BrakeCommand/1');
connect(name, 'BrakeFitted/1', 'BrakeCommand/2');
tag_out(name, 'EnableDelay/1', 'enable', -30);
tag_out(name, 'Disabled/1', 'disabled', -40);
tag_out(name, 'BrakeCommand/1', 'brake', 0);

% --- Results ---------------------------------------------------------------
results = {'FaultCode', 'Protection/2', ''
    'FaultAxis', 'Protection/3', ''
    'AzimuthTrue', '', 'azTrue'
    'TiltTrue', '', 'tiltTrue'};
for k = 1:4
    y = bottom + 220 + 40 * (k - 1);
    add_block('simulink/Sinks/Out1', [name '/' results{k, 1}], ...
        'Position', [1100, y, 1130, y + 14]);
    if isempty(results{k, 3})
        connect(name, results{k, 2}, [results{k, 1} '/1']);
    else
        tag_in(name, results{k, 3}, [results{k, 1} '/1']);
    end
end

add_block('built-in/Note', [name '/Fault injection, protection and safe state (FR-12)'], ...
    'Position', [160, bottom - 30]);

% The Protection block calls functions in src/controllers.
set_param(name, 'InitFcn', ['addpath(genpath(fullfile(fileparts(fileparts(' ...
    'get_param(''solar_tracker_faults'',''FileName''))),''src'')));']);

save_system(name, modelPath);
close_system(name, 0);
fprintf('Created fault model: %s\n', modelPath);
end

% -------------------------------------------------------------------------

function v = detector_vector(cfg, axis, minAngle, maxAngle)
% [dt Ra Ke N currentLimit minAngle maxAngle maxRate] as a constant string.
a = cfg.actuator.(axis);
noLoad = rad2deg(a.ratedVoltage / a.backEmfConstant / a.gearRatio);
v = mat2str([cfg.simulation.controllerSampleTime, a.armatureResistance, ...
    a.backEmfConstant, a.gearRatio, a.currentLimit, minAngle, maxAngle, ...
    1.2 * noLoad], 8);
end

function position = port_position(model, spec, direction)
% Coordinates of an input or output port given as 'Block/n'.
parts = regexp(spec, '^(.*)/(\d+)$', 'tokens', 'once');
handles = get_param([model '/' parts{1}], 'PortHandles');
if strcmp(direction, 'in')
    ports = handles.Inport;
else
    ports = handles.Outport;
end
position = get_param(ports(str2double(parts{2})), 'Position');
end

function tag_out(model, from, tag, offset)
% Goto block next to an output port, shifted vertically by OFFSET.
port = port_position(model, from, 'out');
x = port(1) + 18;
y = port(2) + offset;
block = add_block('simulink/Signal Routing/Goto', [model '/Goto ' tag], ...
    'GotoTag', tag, 'ShowName', 'off', 'Position', [x, y - 7, x + 55, y + 7]);
handles = get_param(block, 'PortHandles');
parts = regexp(from, '^(.*)/(\d+)$', 'tokens', 'once');
source = get_param([model '/' parts{1}], 'PortHandles');
add_line(model, source.Outport(str2double(parts{2})), handles.Inport, ...
    'autorouting', 'on');
end

function tag_in(model, tag, to)
% From block just left of an input port.
port = port_position(model, to, 'in');
block = add_block('simulink/Signal Routing/From', [model '/From ' tag], ...
    'MakeNameUnique', 'on', 'GotoTag', tag, 'ShowName', 'off', ...
    'Position', [port(1) - 80, port(2) - 7, port(1) - 25, port(2) + 7]);
handles = get_param(block, 'PortHandles');
parts = regexp(to, '^(.*)/(\d+)$', 'tokens', 'once');
target = get_param([model '/' parts{1}], 'PortHandles');
add_line(model, handles.Outport, target.Inport(str2double(parts{2})), ...
    'autorouting', 'on');
end

function add_constant(model, name, value, position)
add_block('simulink/Sources/Constant', [model '/' name], 'Value', value, ...
    'VectorParams1D', 'on', 'Position', position);
end

function connect(model, from, to)
add_line(model, from, to, 'autorouting', 'on');
end

function set_code(block, lines, sampleTime)
chart = find(sfroot, '-isa', 'Stateflow.EMChart', 'Path', block);
chart.Script = strjoin(lines, newline);
% The blocks keep persistent state: run them at the control sample time.
chart.ChartUpdate = 'DISCRETE';
chart.SampleTime = sampleTime;
end

function add_brake_and_switch(plant)
% Series resistance between source and current sensor, and a viscous brake
% torque built from the speed sensor inside the Simscape network, so that
% the implicit local solver handles it.
brakeGain = 10;   % N*m*s/rad at the motor shaft

add_block('simulink/Sources/In1', [plant '/open_cmd'], 'Position', [20 700 50 714]);
add_block('simulink/Sources/In1', [plant '/brake_cmd'], 'Position', [20 760 50 774]);

% open_cmd 0 -> 1 mOhm, open_cmd 1 -> 1 MOhm
add_block('simulink/Math Operations/Gain', [plant '/OpenOhms'], ...
    'Gain', '1e6', 'Position', [90 695 130 720]);
add_block('simulink/Math Operations/Bias', [plant '/ClosedOhms'], ...
    'Bias', '1e-3', 'Position', [160 695 200 720]);
add_block('nesl_utility/Simulink-PS Converter', [plant '/S2PS_R'], ...
    'Position', [230 695 270 720]);
add_block('fl_lib/Electrical/Electrical Elements/Variable Resistor', ...
    [plant '/Rswitch'], 'Position', [860 60 900 100]);
add_line(plant, 'open_cmd/1', 'OpenOhms/1');
add_line(plant, 'OpenOhms/1', 'ClosedOhms/1');
add_line(plant, 'ClosedOhms/1', 'S2PS_R/1');

source = get_param([plant '/CVS'], 'PortHandles');
sensor = get_param([plant '/CS'], 'PortHandles');
resistor = get_param([plant '/Rswitch'], 'PortHandles');
converter = get_param([plant '/S2PS_R'], 'PortHandles');
delete_line(get_param(source.LConn(1), 'Line'));
% Variable Resistor ports: the physical-signal input is the first LConn.
add_line(plant, converter.RConn(1), resistor.LConn(1));
add_line(plant, source.LConn(1), resistor.LConn(2));
add_line(plant, resistor.RConn(1), sensor.LConn(1));

% Brake torque = -brakeGain * omega * brake_cmd
add_block('nesl_utility/Simulink-PS Converter', [plant '/S2PS_B'], ...
    'Position', [90 755 130 780]);
add_block('fl_lib/Physical Signals/Functions/PS Product', ...
    [plant '/BrakeProduct'], 'Position', [960 660 1000 700]);
add_block('fl_lib/Physical Signals/Functions/PS Gain', ...
    [plant '/BrakeGain'], 'Position', [1040 660 1080 700]);
set_param([plant '/BrakeGain'], 'gain', num2str(-brakeGain), ...
    'gain_unit', 'N*m*s/rad');
add_block('fl_lib/Mechanical/Mechanical Sources/Ideal Torque Source', ...
    [plant '/Brake'], 'Position', [550 660 640 720]);
add_line(plant, 'brake_cmd/1', 'S2PS_B/1');

motion = get_param([plant '/S'], 'PortHandles');
speedLine = get_param([plant '/PS2S_w'], 'PortHandles');
speedPort = get_param(get_param(speedLine.LConn(1), 'Line'), 'SrcPortHandle');
product = get_param([plant '/BrakeProduct'], 'PortHandles');
gain = get_param([plant '/BrakeGain'], 'PortHandles');
toPs = get_param([plant '/S2PS_B'], 'PortHandles');
torque = get_param([plant '/Brake'], 'PortHandles');
drive = get_param([plant '/T'], 'PortHandles');
assert(~isempty(motion.RConn) && speedPort > 0, 'Speed sensor port not found.');
add_line(plant, speedPort, product.LConn(1));
add_line(plant, toPs.RConn(1), product.LConn(2));
add_line(plant, product.RConn(1), gain.LConn(1));
add_line(plant, gain.RConn(1), torque.RConn(1));
% Same mechanical connections as the drive torque source.
join_like(plant, drive, torque);
end

function join_like(plant, drive, torque)
% Connect the brake torque source in parallel with the drive torque source.
% drive.LConn and the second drive RConn are the two mechanical ports.
add_line(plant, drive.LConn(1), torque.LConn(1));
add_line(plant, drive.RConn(2), torque.RConn(2));
end
