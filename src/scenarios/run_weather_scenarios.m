function [checks, energy] = run_weather_scenarios(options)
% RUN_WEATHER_SCENARIOS  Clear, cloudy, rainy, sunrise, sunset, night (FR-11).
%
%   [CHECKS, ENERGY] = RUN_WEATHER_SCENARIOS() runs three weather days
%   through the mode logic over 24 hours, and drives the Simscape plant with
%   those commands in five windows: sunrise, noon, and sunset of the clear
%   day, a passing cloud, and a rainy sunrise. (A full day on the 10 ms
%   plant takes about 15 minutes per scenario.) CHECKS has one row per pass
%   criterion of the scenarios SC-01 to SC-05 in docs/TEST_PLAN.md. ENERGY
%   compares, for each weather day, a fixed panel, a tracker that ignores
%   cloud, and a tracker that holds position under cloud.
%
%   Options:
%       Date        default: the date in project_config
%       WriteFiles  write CSV and PNG to results/, default true
%       Plant       run the Simscape windows (about 4 minutes), default true
%
%   See also SUPERVISED_TARGETS, WEATHER_SCENARIO, CLOUDY_SKY_IRRADIANCE.

% AI-assisted: implementation drafted with Claude Code. Author review pending.

arguments
    options.date datetime = datetime.empty
    options.writeFiles (1, 1) logical = true
    options.plant (1, 1) logical = true
end

root = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(root, 'src')));
addpath(fullfile(root, 'models'));
cfg = project_config();
if isempty(options.date)
    options.date = cfg.simulation.startTime;
end

time = (dateshift(options.date, 'start', 'day') + minutes(0:24*60))';
sun = solar_position(time, cfg.site.latitude, cfg.site.longitude, ...
    cfg.site.timeZone);
sun = sun(:);
sunElevation = [sun.elevation]';
sunAzimuth = [sun.azimuth]';

names = ["clear", "partly-cloudy", "rainy"];
ids = ["SC-01", "SC-02", "SC-03"];
checks = table();
energy = table();
days = cell(1, numel(names));

% Commands of a tracker that never reacts to cloud (same for every day).
alwaysTrack = supervised_targets(time, sun, zeros(size(time)), cfg);

for k = 1:numel(names)
    cover = weather_scenario(names(k), time);
    command = supervised_targets(time, sun, cover, cfg);
    days{k} = struct('cover', cover, 'command', command);

    awake = command.mode ~= "NIGHT_STOW";
    cloudy = cover >= cfg.weather.cloudHoldThreshold;
    holding = command.mode == "CLOUD_HOLD";
    switch names(k)
        case "partly-cloudy"
            mismatch = nnz(awake & (cloudy ~= holding));
            entries = nnz(diff([false; holding]) == 1);
            checks = [checks
                local_check(ids(k), names(k), "Samples where hold and cloud disagree", ...
                    mismatch, "= 0", mismatch == 0)
                local_check(ids(k), names(k), "Times cloud hold was entered", ...
                    entries, ">= 1", entries >= 1)]; %#ok<AGROW>
        case "rainy"
            moving = awake(1:end-1) & awake(2:end);
            travel = sum(abs(diff(command.azimuth)) .* moving) ...
                + sum(abs(diff(command.tilt)) .* moving);
            checks = [checks; local_check(ids(k), names(k), ...
                "Daytime command travel, deg", travel, "<= 0.5", travel <= 0.5)]; %#ok<AGROW>
    end

    energy = [energy; local_energy(cfg, time, sunAzimuth, sunElevation, ...
        names(k), cover, command, alwaysTrack)]; %#ok<AGROW>
end

% SC-04: rate of the commands. SC-05: motors stay off once stowed.
command = days{1}.command;
rate = max(abs([diff(command.azimuth); diff(command.tilt)])) / 60;
night = command.mode == "NIGHT_STOW";
stowed = night & movmin(double(night), [10 0]) == 1;
enabled = nnz(command.motorsEnabled(stowed));
checks = [checks
    local_check("SC-04", "sunrise/sunset", "Max command rate, deg/s", ...
        rate, sprintf("<= %g", cfg.tracker.designSlewRate), ...
        rate <= cfg.tracker.designSlewRate + 1e-9)
    local_check("SC-05", "night", "Samples with motors enabled once stowed", ...
        enabled, "= 0", enabled == 0)];

windows = {};
if options.plant
    [rows, windows] = local_plant_windows(cfg, time, sun, days);
    checks = [checks; rows];
end
checks = sortrows(checks, "ID");

if options.writeFiles
    metricsDir = fullfile(root, 'results', 'metrics');
    figuresDir = fullfile(root, 'results', 'figures');
    if ~isfolder(metricsDir), mkdir(metricsDir); end
    if ~isfolder(figuresDir), mkdir(figuresDir); end
    writetable(checks, fullfile(metricsDir, 'weather_scenarios.csv'));
    writetable(energy, fullfile(metricsDir, 'weather_energy.csv'));
    local_figure(time, days, names, energy, windows, ...
        fullfile(figuresDir, 'weather_scenarios.png'));
end
end

% -------------------------------------------------------------------------

function local_close(model, wasLoaded)
if ~wasLoaded
    close_system(model, 0);
end
end

function row = local_check(id, scenario, name, value, limit, pass)
row = table(string(id), string(scenario), string(name), value, ...
    string(limit), logical(pass), 'VariableNames', ...
    {'ID', 'Scenario', 'Check', 'Value', 'Limit', 'Pass'});
end

function out = local_run_plant(cfg, seconds_, azimuth, tilt)
% Simulate without writing anything into the saved model.
model = 'solar_tracker_plant';
in = Simulink.SimulationInput(model);
in = in.setVariable('cfg', cfg);
in = in.setVariable('targetAzimuthInput', ...
    timeseries(azimuth, seconds_), 'Workspace', model);
in = in.setVariable('targetTiltInput', ...
    timeseries(tilt, seconds_), 'Workspace', model);
in = in.setModelParameter('StopTime', num2str(seconds_(end)), ...
    'SimulationMode', 'accelerator', ...
    'SaveOutput', 'on', 'OutputSaveName', 'yout', 'SaveFormat', 'Dataset');
simOut = sim(in);
out = simOut.get('yout');
end

function [rows, windows] = local_plant_windows(cfg, time, sun, days)
% Drive the Simscape plant with the supervisor commands in chosen windows.
model = 'solar_tracker_plant';
wasLoaded = bdIsLoaded(model);
load_system(model);
closer = onCleanup(@() local_close(model, wasLoaded));

sunElevation = [sun.elevation]';
sunAzimuth = [sun.azimuth]';
up = find(sunElevation > 0);
[~, noon] = max(sunElevation);
% name, day (1 clear, 2 partly cloudy, 3 rainy), first minute, length
plan = {"sunrise", 1, up(1) - 15, 60
        "noon", 1, noon - 30, 60
        "sunset", 1, up(end) - 20, 60
        "passing cloud", 2, 10 * 60 + 16, 90
        "rainy sunrise", 3, up(1) - 15, 60};
scenarioId = ["SC-01", "SC-02", "SC-03"];
homing = 120;   % s, ramp from the plant's rest position to the first command

rows = table();
windows = cell(size(plan, 1), 1);
for k = 1:size(plan, 1)
    [name, d, first, length_] = plan{k, :};
    index = (first:first + length_)';
    t = seconds(time(index) - time(index(1)));
    command = days{d}.command;
    yout = local_run_plant(cfg, [0; homing + t], ...
        [0; command.azimuth(index)], [0; command.tilt(index)]);

    % Read the response at the command samples and on a 1 s grid.
    grid = (homing:1:homing + t(end))';
    angle = zeros(numel(grid), 2);
    current = 0;
    for axis = 1:2
        signal = yout.getElement(axis).Values;
        angle(:, axis) = interp1(signal.Time, signal.Data(:), grid);
        amps = yout.getElement(4 + axis).Values;
        current = max(current, max(abs(amps.Data(:))));
    end
    sampled = angle(1:60:end, :);
    mode = command.mode(index);
    used = (2:numel(index))';   % skip the first sample, still homing
    follow = sqrt(mean([sampled(used, 1) - command.azimuth(index(used))
                        sampled(used, 2) - command.tilt(index(used))] .^ 2));
    speed = max(max(abs(diff(angle(61:end, :)))));
    travel = sum(sum(abs(diff(angle(61:end, :)))));
    maxTilt = max(angle(:, 2));
    finite = all(isfinite(angle(:)));
    id = scenarioId(d);

    rows = [rows
        local_check(id, name, "Simulation completes (finite output)", ...
            double(finite), "= 1", finite)
        local_check(id, name, "Panel vs command RMS, deg", follow, ...
            "<= 0.5", follow <= 0.5)]; %#ok<AGROW>
    if d == 1
        % Pointing error against the sun, while tracking and past homing.
        tracking = mode == "DAY_TRACK" | mode == "DEADBAND_HOLD";
        settled = tracking & movmin(double(tracking), [5 0]) == 1;
        settled(1) = false;
        errorAzimuth = mod(sunAzimuth(index) - sampled(:, 1) + 180, 360) - 180;
        desiredTilt = min(max(90 - sunElevation(index), 0), ...
            cfg.tracker.elevation.maxAngle - 1);
        errorTilt = desiredTilt - sampled(:, 2);
        rmsAzimuth = sqrt(mean(errorAzimuth(settled) .^ 2));
        rmsTilt = sqrt(mean(errorTilt(settled) .^ 2));
        rows = [rows
            local_check(id, name, "Azimuth pointing RMS, deg", rmsAzimuth, ...
                "<= 0.5", rmsAzimuth <= 0.5)
            local_check(id, name, "Tilt pointing RMS, deg", rmsTilt, ...
                "<= 0.5", rmsTilt <= 0.5)]; %#ok<AGROW>
    end
    if d == 3
        rows = [rows; local_check(id, name, "Panel travel, deg", travel, ...
            "<= 1", travel <= 1)]; %#ok<AGROW>
    end
    currentLimit = cfg.actuator.azimuth.currentLimit * 1.02;
    rows = [rows
        local_check("SC-04", name, "Max panel speed, deg/s", speed, ...
            sprintf("<= %g", cfg.tracker.designSlewRate), ...
            speed <= cfg.tracker.designSlewRate)
        local_check("SC-04", name, "Max tilt, deg", maxTilt, ...
            sprintf("<= %g", cfg.tracker.elevation.maxAngle), ...
            maxTilt <= cfg.tracker.elevation.maxAngle)
        local_check("SC-04", name, "Peak motor current, A", current, ...
            sprintf("<= %g", currentLimit), current <= currentLimit)]; %#ok<AGROW>
    if name == "sunset"
        stowed = find(mode == "NIGHT_STOW");
        stowed = stowed(stowed >= stowed(1) + 5);
        distance = max(max(abs(sampled(stowed, :) - ...
            [cfg.tracker.azimuth.stowAngle, cfg.tracker.elevation.stowAngle])));
        rows = [rows; local_check("SC-05", "night", ...
            "Max panel distance from stow, deg", distance, "<= 0.5", ...
            distance <= 0.5)]; %#ok<AGROW>
    end
    windows{k} = struct('name', name, 'hour', (first - 1 + (grid - homing) / 60) / 60, ...
        'angle', angle, 'commandHour', hours(time(index) - time(1)), ...
        'azimuth', command.azimuth(index), 'tilt', command.tilt(index));
end
end

function rows = local_energy(cfg, time, sunAzimuth, sunElevation, name, ...
    cover, command, alwaysTrack)
irradiance = cloudy_sky_irradiance(sunElevation, cover);
scale = cfg.energy.panelArea * cfg.energy.pvEfficiency ...
    * cfg.energy.systemLossFactor;
parameters = actuator_parameters('dual');

strategies = ["Fixed 8 deg"; "Track, ignore cloud"; "Track, hold in cloud"];
pv = zeros(3, 1);
actuator = zeros(3, 1);
for k = 1:3
    switch k
        case 1
            azimuth = zeros(size(time));
            tilt = repmat(8, size(time));
        case 2
            azimuth = mod(alwaysTrack.azimuth, 360);
            tilt = alwaysTrack.tilt;
        case 3
            azimuth = mod(command.azimuth, 360);
            tilt = command.tilt;
    end
    poa = plane_of_array_irradiance(sunAzimuth, sunElevation, azimuth, ...
        tilt, irradiance);
    power = zeros(size(time));
    if k > 1
        power = tracker_actuator_energy(time, azimuth, tilt, parameters);
    end
    metrics = energy_metrics(time, poa * scale, power);
    pv(k) = metrics.pvEnergy_kWh;
    actuator(k) = metrics.actuatorEnergy_kWh;
end
net = pv - actuator;
gain = 100 * (net / pv(1) - 1);
rows = table(repmat(name, 3, 1), strategies, pv, actuator, net, gain, ...
    'VariableNames', {'Scenario', 'Strategy', 'PvEnergy_kWh', ...
    'ActuatorEnergy_kWh', 'NetEnergy_kWh', 'NetGain_vs_Fixed_pct'});
end

function local_figure(time, days, names, energy, windows, file)
tiles = 4 + ~isempty(windows);
fig = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 1100 260 * tiles]);
if exist('theme', 'file'), theme(fig, 'light'); end
layout = tiledlayout(fig, tiles, 1, 'TileSpacing', 'compact');
hourOfDay = hours(time - time(1));
for k = 1:numel(names)
    day = days{k};
    nexttile(layout);
    yyaxis left
    plot(hourOfDay, day.command.azimuth, '-', 'LineWidth', 1.5); hold on
    plot(hourOfDay, day.command.tilt, '--', 'LineWidth', 1.5);
    ylabel('Command (deg)'); ylim([-120 120]);
    yyaxis right
    area(hourOfDay, day.cover, 'FaceAlpha', 0.15, 'EdgeColor', 'none');
    ylabel('Cloud cover'); ylim([0 1]);
    xlim([0 24]); xticks(0:3:24); grid on
    title(sprintf('%s day', names(k)));
    if k == 1
        legend('Azimuth', 'Tilt', 'Cloud cover', 'Location', 'northeast');
    end
end
if ~isempty(windows)
    w = windows{4};
    nexttile(layout);
    plot(w.hour, w.angle, 'LineWidth', 1.5); hold on
    plot(w.commandHour, [w.azimuth w.tilt], 'k:', 'LineWidth', 1);
    xlim([w.commandHour(1) w.commandHour(end)]); grid on
    ylabel('deg'); xlabel('Hour of day');
    title('Simscape plant during a passing cloud: hold, then catch up');
    legend('Azimuth', 'Tilt', 'Command', 'Location', 'best');
end
nexttile(layout);
values = reshape(energy.NetEnergy_kWh, 3, [])';
bar(categorical(names, names), values);
ylabel('Net energy (kWh)'); grid on; ylim([0 1.25 * max(values(:))]);
legend(energy.Strategy(1:3), 'Location', 'northeast');
exportgraphics(fig, file, 'Resolution', 130);
close(fig);
end
