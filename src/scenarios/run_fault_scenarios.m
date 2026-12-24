function [checks, summary] = run_fault_scenarios(options)
% RUN_FAULT_SCENARIOS  Motor and sensor faults on the two-axis plant (FR-12).
%
%   [CHECKS, SUMMARY] = RUN_FAULT_SCENARIOS() injects one fault at a time
%   into models/solar_tracker_faults.slx while both axes are moving, and
%   checks that it is detected, identified, and followed by the safe state.
%   Two fault-free windows of a real day check for false alarms (SC-07).
%
%   CHECKS has one row per pass criterion. SUMMARY has one row per fault,
%   with the detection delay, the angle error at detection, the panel drift
%   in the safe state, and how soon the panel would have moved 5 deg without
%   holding brakes (the model has no end stops).
%
%   Options:
%       WriteFiles  write CSV and PNG to results/, default true
%
%   See also BUILD_FAULT_MODEL, DETECT_AXIS_FAULT.

% AI-assisted: implementation drafted with Claude Code. Author review pending.

arguments
    options.writeFiles (1, 1) logical = true
end

root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(root, 'src')));
addpath(fullfile(root, 'models'));
cfg = project_config();
model = 'solar_tracker_faults';
wasLoaded = bdIsLoaded(model);
load_system(model);
closer = onCleanup(@() local_close(model, wasLoaded));

names = ["none", "sensor invalid", "motor open", "motor stall", ...
    "sensor mismatch", "following error"];   % codes 0 to 5
% label, sensor [az tilt], motor [az tilt], expected code, expected axis
cases = {
    "Azimuth sensor stuck",      [1 0], [0 0], 4, 1
    "Azimuth sensor lost",       [2 0], [0 0], 1, 1
    "Tilt sensor offset 10 deg", [0 3], [0 0], 1, 2
    "Tilt sensor stuck",         [0 1], [0 0], 4, 2
    "Azimuth motor open",        [0 0], [1 0], 2, 1
    "Tilt motor open",           [0 0], [0 1], 2, 2
    "Azimuth axis jammed",       [0 0], [2 0], 3, 1};

% Both axes move during the fault: 0.5 and 0.75 deg/s.
command.t = [0; 60];
command.azimuth = [0; 30];
command.tilt = [0; 45];
faultTime = 30;

checks = table();
summary = table();
traces = cell(size(cases, 1), 1);
for k = 1:size(cases, 1)
    [label, sensor, motor, code, axis] = cases{k, :};
    run = local_run(cfg, model, command, sensor, motor, faultTime, 1);
    free = local_run(cfg, model, command, sensor, motor, faultTime, 0);
    traces{k} = struct('label', label, 'run', run, 'free', free);

    first = find(run.code.Data > 0, 1);
    detected = ~isempty(first);
    if detected
        detectTime = run.code.Time(first);
        found = run.code.Data(end);
        foundAxis = run.axis.Data(end);
    else
        detectTime = inf;
        found = 0;
        foundAxis = 0;
    end
    delay = detectTime - faultTime;

    if axis == 1
        angle = run.azimuth;
        target = command.azimuth;
    else
        angle = run.tilt;
        target = command.tilt;
    end
    atDetection = min(detectTime, command.t(end));
    errorAtDetection = abs(interp1(angle.Time, angle.Data, atDetection) ...
        - interp1(command.t, target, atDetection));
    [drift, current] = local_safe_state(run, detectTime);
    noBrake = local_time_to_move(free, detectTime, 5);

    checks = [checks
        local_check(label, "Detected within 10 s of the fault, s", delay, ...
            "<= 10", delay >= 0 && delay <= 10)
        local_check(label, "Fault code", found, sprintf("= %d", code), found == code)
        local_check(label, "Faulted axis", foundAxis, sprintf("= %d", axis), ...
            foundAxis == axis)
        local_check(label, "Motor current in safe state, A", current, ...
            "<= 0.05", current <= 0.05)
        local_check(label, "Panel drift in safe state, deg", drift, ...
            "<= 1", drift <= 1)]; %#ok<AGROW>
    summary = [summary; table(label, names(found + 1), delay, ...
        errorAtDetection, drift, noBrake, 'VariableNames', ...
        {'Fault', 'DetectedAs', 'Delay_s', 'ErrorAtDetection_deg', ...
        'Drift_deg', 'NoBrakeMoves5deg_s'})]; %#ok<AGROW>
end

% No fault: the same ramp, then two windows of real commands.
quiet = {"No fault, ramp", command};
[sunrise, cloud] = local_day_windows(cfg);
quiet(end + 1, :) = {"No fault, sunrise", sunrise};
quiet(end + 1, :) = {"No fault, passing cloud", cloud};
for k = 1:size(quiet, 1)
    run = local_run(cfg, model, quiet{k, 2}, [0 0], [0 0], 1e9, 1);
    found = max(run.code.Data);
    checks = [checks; local_check(quiet{k, 1}, "Fault code", found, ...
        "= 0", found == 0)]; %#ok<AGROW>
end

if options.writeFiles
    metricsDir = fullfile(root, 'results', 'metrics');
    figuresDir = fullfile(root, 'results', 'figures');
    if ~isfolder(metricsDir), mkdir(metricsDir); end
    if ~isfolder(figuresDir), mkdir(figuresDir); end
    writetable(checks, fullfile(metricsDir, 'fault_scenarios.csv'));
    writetable(summary, fullfile(metricsDir, 'fault_summary.csv'));
    local_figure(traces, command, faultTime, ...
        fullfile(figuresDir, 'fault_scenarios.png'));
end
end

% -------------------------------------------------------------------------

function local_close(model, wasLoaded)
if ~wasLoaded
    close_system(model, 0);
end
end

function row = local_check(scenario, name, value, limit, pass)
row = table(string(scenario), string(name), value, string(limit), ...
    logical(pass), 'VariableNames', {'Scenario', 'Check', 'Value', 'Limit', 'Pass'});
end

function out = local_run(cfg, model, command, sensor, motor, faultTime, brake)
in = Simulink.SimulationInput(model);
in = in.setVariable('cfg', cfg);
values = {'targetAzimuthInput', timeseries(command.azimuth, command.t)
    'targetTiltInput', timeseries(command.tilt, command.t)
    'faultSensor', sensor
    'faultMotor', motor
    'faultTime', faultTime
    'brakeFitted', brake};
for k = 1:size(values, 1)
    in = in.setVariable(values{k, 1}, values{k, 2}, 'Workspace', model);
end
in = in.setModelParameter('StopTime', num2str(command.t(end)), ...
    'SaveOutput', 'on', 'OutputSaveName', 'yout', 'SaveFormat', 'Dataset');
simOut = sim(in);
yout = simOut.get('yout');

blocks = ["AzimuthTrue", "TiltTrue", "AzimuthCurrent", "TiltCurrent", ...
    "FaultCode", "FaultAxis", "AzimuthOutput"];
fields = ["azimuth", "tilt", "azimuthCurrent", "tiltCurrent", ...
    "code", "axis", "azimuthSensor"];
for k = 1:yout.numElements
    element = yout.getElement(k);
    name = extractAfter(string(element.BlockPath.getBlock(1)), "/");
    index = find(blocks == name);
    if ~isempty(index)
        values = element.Values;
        out.(fields(index)) = struct('Time', values.Time, ...
            'Data', double(values.Data(:)));
    end
end
end

function [drift, current] = local_safe_state(run, detectTime)
% Largest motion from 1 s after detection, and largest current from 0.1 s.
drift = inf;
current = inf;
signals = {run.azimuth, run.tilt};
later = run.azimuth.Time >= detectTime + 1;
if any(later)
    drift = 0;
    for k = 1:2
        data = signals{k}.Data(later);
        drift = max(drift, max(abs(data - data(1))));
    end
    after = run.azimuthCurrent.Time >= detectTime + 0.1;
    current = max(max(abs(run.azimuthCurrent.Data(after))), ...
        max(abs(run.tiltCurrent.Data(after))));
end
end

function time_ = local_time_to_move(run, detectTime, angle)
% Seconds after detection until either axis has moved ANGLE degrees.
time_ = inf;
signals = {run.azimuth, run.tilt};
for k = 1:2
    later = signals{k}.Time >= detectTime;
    t = signals{k}.Time(later);
    data = signals{k}.Data(later);
    if ~isempty(data)
        first = find(abs(data - data(1)) >= angle, 1);
        if ~isempty(first)
            time_ = min(time_, t(first) - detectTime);
        end
    end
end
end

function [sunrise, cloud] = local_day_windows(cfg)
% 30 minutes of commands around sunrise and the end of a passing cloud.
time = (cfg.simulation.startTime + minutes(0:24*60))';
sun = solar_position(time, cfg.site.latitude, cfg.site.longitude, ...
    cfg.site.timeZone);
sun = sun(:);
clearDay = supervised_targets(time, sun, zeros(size(time)), cfg);
partly = supervised_targets(time, sun, weather_scenario("partly-cloudy", time), cfg);
up = find([sun.elevation] > 0, 1);
sunrise = local_window(time, clearDay, up - 10);
cloud = local_window(time, partly, 11 * 60 + 1);
end

function command = local_window(time, targets, first)
index = (first:first + 30)';
homing = 120;   % s from the plant's rest position to the first command
command.t = [0; homing + seconds(time(index) - time(index(1)))];
command.azimuth = [0; targets.azimuth(index)];
command.tilt = [0; targets.tilt(index)];
end

function local_figure(traces, command, faultTime, file)
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 1000 850]);
if exist('theme', 'file'), theme(fig, 'light'); end
layout = tiledlayout(fig, 3, 1, 'TileSpacing', 'compact');
labels = cellfun(@(c) c.label, traces);

run = traces{labels == "Azimuth sensor stuck"}.run;
nexttile(layout);
plot(command.t, command.azimuth, 'k:', run.azimuth.Time, run.azimuth.Data, ...
    run.azimuthSensor.Time, run.azimuthSensor.Data, '--', 'LineWidth', 1.4);
local_marks(run, faultTime);
title('Azimuth sensor stuck: panel runs on until the mismatch is found');
ylabel('deg'); legend('Command', 'True angle', 'Sensor', 'Location', 'northwest');

run = traces{labels == "Azimuth motor open"}.run;
nexttile(layout);
yyaxis left
plot(command.t, command.azimuth, 'k:', run.azimuth.Time, run.azimuth.Data, '-', ...
    'LineWidth', 1.4);
ylabel('Azimuth (deg)');
yyaxis right
plot(run.azimuthCurrent.Time, run.azimuthCurrent.Data);
ylabel('Current (A)');
local_marks(run, faultTime);
title('Azimuth motor open: no current, safe state');

trace = traces{labels == "Tilt motor open"};
nexttile(layout);
falling = trace.free.tilt.Data;
falling(falling < -90) = NaN;   % off the plot
plot(trace.run.tilt.Time, trace.run.tilt.Data, ...
    trace.free.tilt.Time, falling, '--', 'LineWidth', 1.4);
local_marks(trace.run, faultTime);
title('Tilt motor open: without a holding brake the panel falls');
ylabel('Tilt (deg)'); xlabel('Time (s)'); ylim([-90 60]);
legend('With brake', 'Without brake', 'Location', 'southwest');
exportgraphics(fig, file, 'Resolution', 130);
close(fig);
end

function local_marks(run, faultTime)
grid on; xlim([0 60]);
xline(faultTime, 'r', 'fault', 'HandleVisibility', 'off');
first = find(run.code.Data > 0, 1);
if ~isempty(first)
    xline(run.code.Time(first), 'b--', 'detected', 'HandleVisibility', 'off', ...
        'LabelVerticalAlignment', 'bottom');
end
end
