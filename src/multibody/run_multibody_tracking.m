function results = run_multibody_tracking(options)
% RUN_MULTIBODY_TRACKING  Validate the two-axis Simscape Multibody loop.
%
%   RESULTS = RUN_MULTIBODY_TRACKING() runs
%   models/solar_tracker_closed_loop.slx (worm-and-gear azimuth drive, geared
%   tilt drive, two DC motors, two discrete PIDs) twice and returns one table
%   row per check:
%
%     1. A 30 degree step on both axes, which also calibrates the north zero.
%     2. A 30 degree tilt step in the other direction, helped by gravity.
%     3. Tracking of the sun computed by SOLAR_POSITION for the configured
%        site and date, from sunrise to sunset.
%
%   North reference. The MathWorks example has no compass direction, so this
%   project defines the model world as +X east, +Y north, +Z up. The compass
%   direction of the panel normal is measured with the yaw joint at zero; the
%   azimuth joint target is that value minus the sun azimuth, and the tilt
%   joint target is minus the panel tilt from horizontal. A real tracker still
%   needs a site calibration of its own yaw zero.
%
%   The day is time-compressed into TrackingDuration seconds, because a 10 ms
%   controller over a real 12 hour day is impractical on a multibody model.
%   The sun therefore moves several hundred times faster than in reality,
%   which makes the tracking test harder, not easier.
%
%   Each step is observed for 15 s, the settling-time budget. The final error
%   is the mean over the last 0.5 s, because the joint angle carries a small
%   ripple. In the day run the first command ramps up over 3 s from the
%   initial pose, as a supervisor would slew to it.
%
%   RUN_MULTIBODY_TRACKING(Name, Value) configures the run:
%       WriteFiles        write the metrics CSV and figure (default true)
%       TrackingDuration  simulated seconds for the compressed day (default 60)

% AI-assisted: drafted with Claude Code. Author review pending.

arguments
    options.WriteFiles (1, 1) logical = true
    options.TrackingDuration (1, 1) double {mustBePositive} = 60
end

projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(projectRoot, 'src')));
model = 'solar_tracker_closed_loop';
if ~bdIsLoaded(model)
    load_system(fullfile(projectRoot, 'models', [model '.slx']));
    closer = onCleanup(@() close_system(model, 0));
end
cfg = project_config();
tiltLimit = cfg.tracker.elevation.maxAngle - 1;   % software limit, deg

%% Test 1: 30 degree step on both axes, and the north zero.
stepSize = 30;
stopStep = 15;   % s
step_ = @(from, to) [0 from; 0.1 from; 0.1 to; stopStep to];
stepOut = local_sim(model, step_(0, stepSize), step_(-60, -30), stopStep, -60);
az = local_step_metrics(stepOut.az_q_deg, 0, stepSize);
tilt = local_step_metrics(stepOut.tilt_q_deg, -60, stepSize);

%% Test 2: the tilt step helped by gravity (a larger panel tilt).
downOut = local_sim(model, step_(0, 0), step_(-30, -60), stopStep, -30);
down = local_step_metrics(downOut.tilt_q_deg, -30, -stepSize);

[t, normal] = local_normal(stepOut.panel_R);
compass = atan2d(normal(:, 1), normal(:, 2));      % clockwise from north
zeroAzimuth = mod(compass(1), 360);                % yaw joint at zero
expected = zeroAzimuth - stepOut.az_q_deg.Data(end);
northError = abs(mod(compass(end) - expected + 180, 360) - 180);
assert(t(1) == 0, 'run_multibody_tracking:NoInitialPose', ...
    'The orientation log does not start at time zero.');

%% Test 3: sun tracking.
day = dateshift(cfg.simulation.startTime, 'start', 'day');
time = day + minutes(0:24 * 60 - 1);
sun = solar_position(time, cfg.site.latitude, cfg.site.longitude, ...
    cfg.site.timeZone);
isUp = [sun.elevation] > 0;
azimuth = rad2deg(unwrap(deg2rad([sun(isUp).azimuth])));
elevation = [sun(isUp).elevation];
simTime = linspace(0, options.TrackingDuration, numel(azimuth));
azTarget = [simTime(:), zeroAzimuth - azimuth(:)];
tiltTarget = [simTime(:), -min(90 - elevation(:), tiltLimit)];
ramp = min(simTime(:) / 3, 1);                    % from the pose at -60 deg
tiltTarget(:, 2) = -60 + ramp .* (tiltTarget(:, 2) + 60);

trackOut = local_sim(model, azTarget, tiltTarget, options.TrackingDuration, -60);
[azTime, azAngle, azError] = local_error(trackOut.az_q_deg, azTarget);
[tiltTime, tiltAngle, tiltError] = local_error(trackOut.tilt_q_deg, tiltTarget);
[time_, normal] = local_normal(trackOut.panel_R);
sunAz = interp1(simTime, azimuth, time_);
sunEl = interp1(simTime, elevation, time_);
sunVector = [cosd(sunEl) .* sind(sunAz), cosd(sunEl) .* cosd(sunAz), sind(sunEl)];
pointing = atan2d(vecnorm(cross(normal, sunVector, 2), 2, 2), ...
    dot(normal, sunVector, 2));
% Skip the first acquisition, and the sun below the tilt limit's reach.
counted = time_ >= 8 & sunEl >= 90 - tiltLimit;

logs = @(o) o.simlogWormAndGearConstraint.Solar_Array.Solar_Tracker1;
peak = @(o, motor, quantity, unit) max(abs( ...
    logs(o).(motor).(quantity).series.values(unit)));
runs = {stepOut, downOut, trackOut};
all_ = @(motor, quantity, unit) max(cellfun( ...
    @(o) peak(o, motor, quantity, unit), runs));
azCurrent = all_('Azimuth_Motor', 'i', 'A');
tiltCurrent = all_('Tilt_Motor', 'i', 'A');
voltage = max(all_('Azimuth_Motor', 'v', 'V'), all_('Tilt_Motor', 'v', 'V'));
largestTilt = max(cellfun(@(o) -min(o.tilt_q_deg.Data(:)), runs));

%% Report.
% Limits are this project's internal targets (FR-04, FR-06), not MathWorks
% rules. The current limit allows 2 % over the configured value.
currentLimit = cfg.actuator.azimuth.currentLimit * 1.02;
rows = {
    "Azimuth step overshoot",        az.overshoot,   "%",   10
    "Azimuth step settling (2 %)",   az.settling,    "s",   15
    "Azimuth step final error",      az.finalError,  "deg", 0.2
    "Tilt step overshoot",           tilt.overshoot, "%",   10
    "Tilt step settling (2 %)",      tilt.settling,  "s",   15
    "Tilt step final error",         tilt.finalError, "deg", 0.2
    "Tilt down-step overshoot",      down.overshoot, "%",   10
    "Tilt down-step settling (2 %)", down.settling,  "s",   15
    "Tilt down-step final error",    down.finalError, "deg", 0.2
    "Largest panel tilt",            largestTilt,    "deg", cfg.tracker.elevation.maxAngle
    "Panel azimuth at yaw zero",     zeroAzimuth,    "deg", NaN
    "North calibration error",       northError,     "deg", 0.5
    "Azimuth tracking RMS error",    local_rms(azTime, azError), "deg", 0.5
    "Tilt tracking RMS error",       local_rms(tiltTime, tiltError), "deg", 0.5
    "Pointing RMS error",            local_rms(time_(counted), pointing(counted)), "deg", 1
    "Pointing max error",            max(pointing(counted)), "deg", NaN
    "Peak azimuth motor current",    azCurrent,      "A",   currentLimit
    "Peak tilt motor current",       tiltCurrent,    "A",   currentLimit
    "Peak motor voltage",            voltage,        "V",   cfg.actuator.azimuth.ratedVoltage};
Check = string(rows(:, 1));
Value = cell2mat(rows(:, 2));
Unit = string(rows(:, 3));
Limit = cell2mat(rows(:, 4));
Pass = isnan(Limit) | Value <= Limit;
results = table(Check, Value, Unit, Limit, Pass);

if options.WriteFiles
    metricsDir = fullfile(projectRoot, 'results', 'metrics');
    figuresDir = fullfile(projectRoot, 'results', 'figures');
    if ~isfolder(metricsDir), mkdir(metricsDir); end
    if ~isfolder(figuresDir), mkdir(figuresDir); end
    writetable(results, fullfile(metricsDir, 'multibody_tracking.csv'));

    fig = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 900 900]);
    if exist('theme', 'file'), theme(fig, 'light'); end
    tiledlayout(fig, 4, 1, 'TileSpacing', 'compact');
    nexttile;
    plot(stepOut.az_q_deg.Time, stepOut.az_q_deg.Data(:), ...
        stepOut.tilt_q_deg.Time, stepOut.tilt_q_deg.Data(:) + 60, ...
        downOut.tilt_q_deg.Time, -downOut.tilt_q_deg.Data(:) - 30);
    yline(stepSize, '--'); grid on;
    ylabel('deg'); title('30 deg steps');
    legend('Azimuth', 'Tilt against gravity', 'Tilt with gravity', ...
        'Location', 'southeast');
    nexttile;
    plot(azTime, azAngle, azTarget(:, 1), azTarget(:, 2), '--'); grid on;
    ylabel('deg'); title('Yaw joint following the sun (compressed day)');
    legend('Joint', 'Target', 'Location', 'southeast');
    nexttile;
    plot(tiltTime, -tiltAngle, tiltTarget(:, 1), -tiltTarget(:, 2), '--'); grid on;
    ylabel('deg'); title('Panel tilt following the sun');
    legend('Joint', 'Target', 'Location', 'north');
    nexttile;
    plot(time_(counted), pointing(counted)); grid on; xlim([0 options.TrackingDuration]);
    ylabel('deg'); xlabel('Simulation time (s)');
    title('Angle between panel normal and sun');
    exportgraphics(fig, fullfile(figuresDir, 'multibody_tracking.png'), 'Resolution', 130);
    close(fig);
end
end

% -------------------------------------------------------------------------

function out = local_sim(model, azimuth, tilt, stopTime, tiltStart)
% Simulate without touching the saved model. Both targets are passed
% explicitly, so a leftover base-workspace signal cannot change the test.
in = Simulink.SimulationInput(model);
in = in.setModelParameter('StopTime', num2str(stopTime), ...
    'SimMechanicsOpenEditorOnUpdate', 'off', ...
    'SimscapeLogLimitData', 'off');
in = in.setVariable('azTargetSignal', azimuth, 'Workspace', model);
in = in.setVariable('tiltTargetSignal', tilt, 'Workspace', model);
joint = get_param(model, 'ModelWorkspace').getVariable('panelrevolute');
joint.q0 = tiltStart;                             % initial pose, deg
in = in.setVariable('panelrevolute', joint, 'Workspace', model);
out = sim(in);
end

function m = local_step_metrics(signal, from, stepSize)
% STEPSIZE is signed. The step is applied at 0.1 s.
t = signal.Time;
q = (signal.Data(:) - from) * sign(stepSize);
size_ = abs(stepSize);
m.overshoot = max(0, max(q) - size_) / size_ * 100;
lastOutside = find(abs(q - size_) > 0.02 * size_, 1, 'last');
if isempty(lastOutside)
    m.settling = 0;
elseif lastOutside == numel(t)
    m.settling = Inf;
else
    m.settling = t(lastOutside + 1) - 0.1;
end
last = t >= t(end) - 0.5;
m.finalError = abs(trapz(t(last), q(last)) / (t(end) - t(find(last, 1))) - size_);
end

function [t, angle, err] = local_error(signal, target)
% Joint angle and tracking error after the first 8 s of acquisition.
t = signal.Time;
angle = signal.Data(:);
err = interp1(target(:, 1), target(:, 2), t, 'linear', 'extrap') - angle;
err(t < 8) = NaN;
end

function value = local_rms(t, err)
% Time-weighted RMS, because the solver step is not uniform.
keep = ~isnan(err);
t = t(keep);
value = sqrt(trapz(t, err(keep) .^ 2) / (t(end) - t(1)));
end

function [t, normal] = local_normal(orientation)
% Panel normal in world coordinates: the Y axis of the tilt follower frame.
t = orientation.Time;
data = orientation.Data;
if ismatrix(data)
    normal = data(:, 4:6);
else
    normal = squeeze(data(:, 2, :)).';
end
end
