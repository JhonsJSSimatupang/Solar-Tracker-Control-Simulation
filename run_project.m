function [simOut, metrics, status] = run_project(options)
% RUN_PROJECT  One-click entry point for the Solar Tracker Control Simulation.
%
%   RUN_PROJECT runs the project workflow in one call: environment check,
%   parameter setup, solar reference, the 24-hour reduced-order simulation,
%   the closed-loop Simscape plant verification and validation, the daily and
%   annual energy comparisons, and the unit suite. Every stage is reported as
%   PASS, FAIL, or SKIP, and the run ends with an error if any stage failed.
%
%   [SIMOUT, METRICS, STATUS] = RUN_PROJECT(...) also returns the simulation
%   output, the tracking metrics table, and a table with one row per stage
%   (Stage, Status, Detail).
%
%   RUN_PROJECT(Name, Value) configures the run:
%       ShowPlots      true/false, display figures (default true)
%       WriteFiles     true/false, write figures, metrics, and the stage
%                      report (default true)
%       StopTime       baseline stop time in seconds (default: the configured
%                      full day)
%       IncludePlant   true/false, run the Simscape plant stages
%                      (default true)
%       Profile        "full" (default) runs every stage. "quick" runs only
%                      the environment, configuration, solar reference,
%                      baseline, and plant stages.
%       RebuildModels  true/false, rebuild models/*.slx from the builder
%                      scripts before running (default false: use the
%                      committed models and leave them untouched)
%
%   Example:
%       run_project
%       [simOut, metrics, status] = run_project('ShowPlots', false, ...
%           'Profile', 'quick');
%
%   The two models have different jobs and both are used. The reduced-order
%   model gives the 24-hour tracking metrics and the energy study. The
%   Simscape plant gives the step response and the current, voltage, and
%   settling checks that the project brief asks for.
%
%   See also SETUP_PROJECT, SOLAR_POSITION, TARGET_ANGLES, SOLAR_TRACKER,
%   VERIFY_AXIS_PLANT, VALIDATE_TRACKER_PLANT.

% AI-assisted: entry-point structure and plotting drafted with
% OpenCode/DeepSeek.
% Reviewed and tested by Jhons on 2026-11-12.

arguments
    options.ShowPlots (1, 1) logical = true
    options.WriteFiles (1, 1) logical = true
    options.StopTime (1, 1) double = NaN
    options.IncludePlant (1, 1) logical = true
    options.Profile (1, 1) string = "full"
    options.RebuildModels (1, 1) logical = false
end

% Project root is the folder that contains this file.
projectRoot = fileparts(mfilename('fullpath'));

% Make project source code available to MATLAB.
addpath(genpath(fullfile(projectRoot, 'src')));
addpath(fullfile(projectRoot, 'models'));
addpath(fullfile(projectRoot, 'tests'));

runProfile = lower(options.Profile);
if ~any(runProfile == ["full", "quick"])
    error('run_project:BadProfile', ...
        'Profile must be "full" or "quick", not "%s".', options.Profile);
end
fullRun = runProfile == "full";

% The stage log is a struct array so that a failed stage can be recorded and
% the run can continue to the next one.
stages = struct('Name', {}, 'Status', {}, 'Detail', {});

simOut = [];
metrics = table();
status = table();

fprintf('\nSolar Tracker Control Simulation\n');
fprintf('================================\n');
fprintf('Repository : %s\n', projectRoot);
fprintf('Profile    : %s\n\n', runProfile);

%% Stage 1: environment.
% A missing required product makes every later stage fail with a confusing
% message from deep inside Simulink, so this stage stops the run immediately.
try
    envStatus = check_environment();
    if envStatus.AllRequiredInstalled
        stages = local_stage(stages, 'environment', 'PASS', ...
            sprintf('%s %s', version('-release'), 'all required products found'));
    else
        missing = strjoin(cellstr(envStatus.MissingRequired), ', ');
        error('run_project:MissingProducts', ...
            ['Required products are missing: %s\n' ...
             'Install them from the Add-On Explorer, then run run_project ' ...
             'again. run_unit_tests works without Simscape.'], missing);
    end
catch err
    stages = local_stage(stages, 'environment', 'FAIL', err.message);
    local_print(stages, numel(stages));
    error('run_project:StageFailed', ...
        'Stage "environment" failed: %s', err.message);
end
local_print(stages, numel(stages));

%% Stage 2: configuration.
% setup_project loads the parameters and copies cfg to the base workspace,
% where the Simulink models resolve their block parameters.
setupFile = fullfile(projectRoot, 'src', 'initialization', 'setup_project.m');
try
    if ~isfile(setupFile)
        error('run_project:MissingSetup', ...
            'Parameter setup file not found: %s', setupFile);
    end
    run(setupFile);
    cfg = evalin('base', 'cfg');
    stages = local_stage(stages, 'configuration', 'PASS', ...
        sprintf('%s, %d parameter groups', cfg.site.name, numel(fieldnames(cfg))));
catch err
    stages = local_stage(stages, 'configuration', 'FAIL', err.message);
    local_finish(stages, status, projectRoot, options, false);
end
local_print(stages, numel(stages));

%% Stage 3: solar reference.
% The trajectory is shared by the baseline run and by the plant tracking
% scenario, so it is built once here.
time = datetime.empty(0, 1);
trajectoryTime = [];
targetAzimuth = [];
targetTilt = [];
try
    time = cfg.simulation.startTime + minutes(0:cfg.analysis.timeStepMinutes:...
        cfg.simulation.durationHours * 60);
    sun = solar_position(time, cfg.site.latitude, cfg.site.longitude, ...
        cfg.site.timeZone);
    target = target_angles(sun, ...
        'minAzimuth', cfg.tracker.azimuth.minAngle, ...
        'maxAzimuth', cfg.tracker.azimuth.maxAngle, ...
        'minTilt', cfg.tracker.elevation.minAngle, ...
        'maxTilt', cfg.tracker.elevation.maxAngle, ...
        'stowAzimuth', cfg.tracker.azimuth.stowAngle, ...
        'stowTilt', cfg.tracker.elevation.stowAngle);
    targetAzimuth = vertcat(target.azimuth);
    targetTilt = vertcat(target.tilt);
    trajectoryTime = seconds(time - time(1));
    stages = local_stage(stages, 'solar reference', 'PASS', ...
        sprintf('%d samples, %s', numel(time), string(time(1))));
catch err
    stages = local_stage(stages, 'solar reference', 'FAIL', err.message);
    local_finish(stages, status, projectRoot, options, false);
end
local_print(stages, numel(stages));

%% Stage 4: model files.
modelName = 'solar_tracker';
modelFile = fullfile(projectRoot, 'models', [modelName '.slx']);
plantFile = fullfile(projectRoot, 'models', 'solar_tracker_plant.slx');
try
    if options.RebuildModels
        build_solar_tracker_model();
        if options.IncludePlant
            build_tracker_plant_model();
        end
    elseif ~isfile(modelFile)
        error('run_project:MissingModel', ...
            ['Baseline model not found: %s\n' ...
             'Run with ''RebuildModels'', true to build it from ' ...
             'models/build_solar_tracker_model.m.'], modelFile);
    elseif options.IncludePlant && ~isfile(plantFile)
        error('run_project:MissingModel', ...
            ['Plant model not found: %s\n' ...
             'Run with ''RebuildModels'', true to build it from ' ...
             'models/build_tracker_plant_model.m, or set ' ...
             '''IncludePlant'', false to skip the plant stages.'], plantFile);
    end
    if options.RebuildModels
        detail = 'rebuilt from the builder scripts';
    else
        detail = 'committed .slx used unchanged';
    end
    stages = local_stage(stages, 'models', 'PASS', detail);
catch err
    stages = local_stage(stages, 'models', 'FAIL', err.message);
    local_finish(stages, status, projectRoot, options, false);
end
local_print(stages, numel(stages));

%% Stage 5: baseline simulation.
% The models resolve cfg from the base workspace, which setup_project filled
% in stage 2. Nothing else is needed before sim.
try
    if bdIsLoaded(modelName)
        if strcmp(get_param(modelName, 'Dirty'), 'on')
            error('run_project:UnsavedModel', ...
                ['Model %s has unsaved changes. Save or close it before ' ...
                 'running run_project.'], modelName);
        end
        close_system(modelName, 0);
    end
    load_system(modelFile);

    modelWorkspace = get_param(modelName, 'ModelWorkspace');
    assignin(modelWorkspace, 'targetAzimuthInput', ...
        timeseries(targetAzimuth, trajectoryTime));
    assignin(modelWorkspace, 'targetTiltInput', ...
        timeseries(targetTilt, trajectoryTime));

    stopTime = cfg.simulation.durationHours * 3600;
    if ~isnan(options.StopTime)
        stopTime = options.StopTime;
    end
    set_param(modelName, ...
        'StopTime', num2str(stopTime), ...
        'SaveOutput', 'on', ...
        'OutputSaveName', 'yout', ...
        'SaveFormat', 'Dataset');

    simOut = sim(modelName, 'ReturnWorkspaceOutputs', 'on');

    % Writing the target inputs into the model workspace marks the model as
    % changed. Without clearing the flag, a second run_project call in the
    % same session would refuse to start with run_project:UnsavedModel. The
    % workspace data is regenerated on every run, so nothing is lost.
    set_param(modelName, 'Dirty', 'off');

    yout = simOut.get('yout');
    azimuthOutput = yout.getElement(1).Values;
    tiltOutput = yout.getElement(2).Values;
    azimuthError = yout.getElement(3).Values;
    tiltError = yout.getElement(4).Values;

    metrics = table( ...
        ["Azimuth RMSE"; "Tilt RMSE"; "Azimuth max |error|"; "Tilt max |error|"; ...
         "Samples"; "Simulated duration"], ...
        [sqrt(mean(azimuthError.Data .^ 2, 'omitnan')); ...
         sqrt(mean(tiltError.Data .^ 2, 'omitnan')); ...
         max(abs(azimuthError.Data)); ...
         max(abs(tiltError.Data)); ...
         numel(azimuthError.Data); ...
         azimuthOutput.Time(end)], ...
        ["deg"; "deg"; "deg"; "deg"; "samples"; "s"], ...
        'VariableNames', {'Metric', 'Value', 'Unit'});

    stages = local_stage(stages, 'baseline simulation', 'PASS', ...
        sprintf('%.1f h, azimuth RMSE %.4f deg, tilt RMSE %.4f deg', ...
        azimuthOutput.Time(end) / 3600, metrics.Value(1), metrics.Value(2)));
catch err
    stages = local_stage(stages, 'baseline simulation', 'FAIL', err.message);
    local_finish(stages, status, projectRoot, options, false);
end
local_print(stages, numel(stages));

fprintf('\nSite            : %s (%.4f, %.4f), UTC%+g\n', cfg.site.name, ...
    cfg.site.latitude, cfg.site.longitude, cfg.site.timeZone);
fprintf('Start time      : %s\n', string(cfg.simulation.startTime));
fprintf('Azimuth max err : %.4f deg\n', metrics.Value(3));
fprintf('Tilt max err    : %.4f deg\n', metrics.Value(4));

%% Stage 6: results.
% Written before the long plant stages so that a plant failure still leaves
% the baseline figure and metrics on disk for inspection.
try
    if options.WriteFiles
        metricsDir = fullfile(projectRoot, 'results', 'metrics');
        figuresDir = fullfile(projectRoot, 'results', 'figures');
        if ~isfolder(metricsDir)
            mkdir(metricsDir);
        end
        if ~isfolder(figuresDir)
            mkdir(figuresDir);
        end

        metricsFile = fullfile(metricsDir, 'tracking_metrics.csv');
        writetable(metrics, metricsFile);

        fig = plot_tracking_response(time, targetAzimuth, targetTilt, ...
            azimuthOutput, tiltOutput, azimuthError, tiltError);
        figureFile = fullfile(figuresDir, 'tracking_response.png');
        exportgraphics(fig, figureFile, 'Resolution', 150);
        if ~options.ShowPlots
            close(fig);
        end
        stages = local_stage(stages, 'results', 'PASS', ...
            'tracking_metrics.csv and tracking_response.png');
    elseif options.ShowPlots
        plot_tracking_response(time, targetAzimuth, targetTilt, ...
            azimuthOutput, tiltOutput, azimuthError, tiltError);
        stages = local_stage(stages, 'results', 'SKIP', ...
            'WriteFiles = false, figure shown only');
    else
        stages = local_stage(stages, 'results', 'SKIP', ...
            'WriteFiles = false, ShowPlots = false');
    end
catch err
    stages = local_stage(stages, 'results', 'FAIL', err.message);
    local_finish(stages, status, projectRoot, options, false);
end
local_print(stages, numel(stages));

%% Stage 7: plant verification.
% The explicit axis plant is checked against closed-form motor results before
% it is used in a control loop.
if ~options.IncludePlant
    stages = local_stage(stages, 'plant verification', 'SKIP', ...
        'IncludePlant = false');
    local_print(stages, numel(stages));
else
    try
        verify_axis_plant();
        stages = local_stage(stages, 'plant verification', 'PASS', ...
            '4 of 4 closed-form motor checks');
    catch err
        stages = local_stage(stages, 'plant verification', 'FAIL', err.message);
        local_finish(stages, status, projectRoot, options, false);
    end
    local_print(stages, numel(stages));
end

%% Stage 8: plant validation.
% Step response and two-hour solar tracking on the closed-loop plant. This is
% the controller and actuator validation the project brief asks for.
if ~options.IncludePlant
    stages = local_stage(stages, 'plant validation', 'SKIP', ...
        'IncludePlant = false');
    local_print(stages, numel(stages));
else
    try
        plantResults = validate_tracker_plant( ...
            'WriteFiles', options.WriteFiles, ...
            'ShowPlots', false, ...
            'Rebuild', options.RebuildModels);
        passed = nnz(plantResults.Pass);
        if passed ~= height(plantResults)
            error('run_project:PlantChecksFailed', ...
                '%d of %d plant checks failed.', ...
                height(plantResults) - passed, height(plantResults));
        end
        stages = local_stage(stages, 'plant validation', 'PASS', ...
            sprintf('%d of %d checks', passed, height(plantResults)));
    catch err
        stages = local_stage(stages, 'plant validation', 'FAIL', err.message);
        local_finish(stages, status, projectRoot, options, false);
    end
    local_print(stages, numel(stages));
end

%% Multibody closed loop.
installedProducts = ver;
% Worm-and-gear mechanics (Simscape Multibody), a DC motor and PID per axis,
% following the computed sun position. This is the brief's foundation model.
if ~options.IncludePlant
    stages = local_stage(stages, 'multibody tracking', 'SKIP', ...
        'IncludePlant = false');
elseif ~all(ismember({'Simscape Multibody', 'Simscape Electrical'}, ...
        {installedProducts.Name}))
    stages = local_stage(stages, 'multibody tracking', 'SKIP', ...
        'needs Simscape Multibody and Simscape Electrical');
else
    try
        multibody = run_multibody_tracking('WriteFiles', options.WriteFiles);
        if ~all(multibody.Pass)
            error('run_project:MultibodyChecksFailed', ...
                'Failed checks: %s', ...
                char(strjoin(multibody.Check(~multibody.Pass), ', ')));
        end
        rms = multibody.Value(multibody.Check == "Pointing RMS error");
        stages = local_stage(stages, 'multibody tracking', 'PASS', ...
            sprintf('%d of %d checks, pointing RMS %.3f deg', ...
            nnz(multibody.Pass), height(multibody), rms));
    catch err
        stages = local_stage(stages, 'multibody tracking', 'FAIL', err.message);
        local_finish(stages, status, projectRoot, options, false);
    end
end
local_print(stages, numel(stages));

%% Stage: daily energy.
if ~fullRun
    stages = local_stage(stages, 'daily energy', 'SKIP', ...
        'Profile = quick');
    local_print(stages, numel(stages));
else
    try
        daily = compare_daily_energy('WriteFiles', options.WriteFiles);
        row = daily(contains(lower(string(daily.Configuration)), "dual"), :);
        stages = local_stage(stages, 'daily energy', 'PASS', ...
            sprintf('dual-axis net %.3f kWh, %+.1f %% vs fixed', ...
            row.NetEnergy_kWh, row.NetGain_vs_Fixed_pct));
    catch err
        stages = local_stage(stages, 'daily energy', 'FAIL', err.message);
        local_finish(stages, status, projectRoot, options, false);
    end
    local_print(stages, numel(stages));
end

%% Stage 10: annual energy.
if ~fullRun
    stages = local_stage(stages, 'annual energy', 'SKIP', 'Profile = quick');
    local_print(stages, numel(stages));
else
    try
        annual = compare_tracker_axes('WriteFiles', options.WriteFiles);
        dual = annual(contains(lower(string(annual.Configuration)), "dual"), :);
        stages = local_stage(stages, 'annual energy', 'PASS', ...
            sprintf('dual-axis %.0f kWh/m^2/year', dual.Energy_kWh_per_m2));
    catch err
        stages = local_stage(stages, 'annual energy', 'FAIL', err.message);
        local_finish(stages, status, projectRoot, options, false);
    end
    local_print(stages, numel(stages));
end

%% Stage: weather scenarios (FR-11).
if ~fullRun
    stages = local_stage(stages, 'weather scenarios', 'SKIP', 'Profile = quick');
else
    try
        checks = run_weather_scenarios('WriteFiles', options.WriteFiles, ...
            'Plant', options.IncludePlant);
        if ~all(checks.Pass)
            error('run_project:WeatherChecksFailed', 'Failed checks: %s', ...
                char(strjoin(checks.ID(~checks.Pass) + " " ...
                + checks.Check(~checks.Pass), ', ')));
        end
        detail = sprintf('%d of %d checks', nnz(checks.Pass), height(checks));
        if ~options.IncludePlant
            detail = [detail ', logic only (IncludePlant = false)'];
        end
        stages = local_stage(stages, 'weather scenarios', 'PASS', detail);
    catch err
        stages = local_stage(stages, 'weather scenarios', 'FAIL', err.message);
        local_finish(stages, status, projectRoot, options, false);
    end
end
local_print(stages, numel(stages));

%% Stage: fault scenarios (FR-12).
if ~options.IncludePlant
    stages = local_stage(stages, 'fault scenarios', 'SKIP', 'IncludePlant = false');
elseif ~fullRun
    stages = local_stage(stages, 'fault scenarios', 'SKIP', 'Profile = quick');
else
    try
        checks = run_fault_scenarios('WriteFiles', options.WriteFiles);
        if ~all(checks.Pass)
            error('run_project:FaultChecksFailed', 'Failed checks: %s', ...
                char(strjoin(checks.Scenario(~checks.Pass) + ": " ...
                + checks.Check(~checks.Pass), ', ')));
        end
        stages = local_stage(stages, 'fault scenarios', 'PASS', ...
            sprintf('%d of %d checks', nnz(checks.Pass), height(checks)));
    catch err
        stages = local_stage(stages, 'fault scenarios', 'FAIL', err.message);
        local_finish(stages, status, projectRoot, options, false);
    end
end
local_print(stages, numel(stages));

%% Stage 11: unit suite.
% Only in the full profile: the quick profile exists to be the short
% acceptance run. run_all_tests is deliberately not called here because it
% repeats the plant and integration stages that just ran.
if ~fullRun
    stages = local_stage(stages, 'unit suite', 'SKIP', 'Profile = quick');
    local_print(stages, numel(stages));
else
    try
        unitResults = run_unit_tests();
        passed = nnz([unitResults.Passed]);
        if passed ~= numel(unitResults)
            error('run_project:UnitTestsFailed', ...
                '%d of %d unit tests failed.', ...
                numel(unitResults) - passed, numel(unitResults));
        end
        stages = local_stage(stages, 'unit suite', 'PASS', ...
            sprintf('%d of %d tests', passed, numel(unitResults)));
    catch err
        stages = local_stage(stages, 'unit suite', 'FAIL', err.message);
        local_finish(stages, status, projectRoot, options, false);
    end
    local_print(stages, numel(stages));
end

%% Summary.
status = table( ...
    string({stages.Name}'), string({stages.Status}'), ...
    string({stages.Detail}'), ...
    'VariableNames', {'Stage', 'Status', 'Detail'});

fprintf('\n');
fprintf('%-22s %-5s %s\n', 'Stage', 'State', 'Detail');
fprintf('%s\n', repmat('-', 1, 78));
for k = 1:height(status)
    fprintf('%-22s %-5s %s\n', status.Stage(k), status.Status(k), ...
        status.Detail(k));
end
fprintf('%s\n', repmat('-', 1, 78));

failed = status.Status == "FAIL";
if any(failed)
    error('run_project:StageFailed', ...
        'run_project failed: %s', strjoin(cellstr(status.Stage(failed)), ', '));
end

fprintf('%d stage(s) passed, %d skipped.\n', ...
    nnz(status.Status == "PASS"), nnz(status.Status == "SKIP"));

local_finish(stages, status, projectRoot, options, true);
end

% -------------------------------------------------------------------------

function stages = local_stage(stages, name, state, detail)
% LOCAL_STAGE  Append one row to the stage log.
stages(end + 1) = struct('Name', name, 'Status', state, ...
    'Detail', char(detail));
end

function local_print(stages, index)
% LOCAL_PRINT  Print one stage result as soon as it is known.
fprintf('[%2d] %-20s %-4s %s\n', index, stages(index).Name, ...
    stages(index).Status, stages(index).Detail);
end

function local_finish(stages, status, projectRoot, options, ok)
% LOCAL_FINISH  Write the stage report and stop when a stage failed.
% A stage failure ends the run, but the partial report is still written so
% that the failed stage can be identified afterwards.
if isempty(status) || height(status) ~= numel(stages)
    status = table( ...
        string({stages.Name}'), string({stages.Status}'), ...
        string({stages.Detail}'), ...
        'VariableNames', {'Stage', 'Status', 'Detail'});
end

if options.WriteFiles
    reportDir = fullfile(projectRoot, 'results', 'test-reports');
    if ~isfolder(reportDir)
        mkdir(reportDir);
    end
    writetable(status, fullfile(reportDir, 'run_project_status.csv'));
end

if ~ok
    fprintf('\n');
    fprintf('%-22s %-5s %s\n', 'Stage', 'State', 'Detail');
    fprintf('%s\n', repmat('-', 1, 78));
    for k = 1:height(status)
        fprintf('%-22s %-5s %s\n', status.Stage(k), status.Status(k), ...
            status.Detail(k));
    end
    fprintf('%s\n', repmat('-', 1, 78));
    failed = status.Status == "FAIL";
    error('run_project:StageFailed', ...
        'run_project stopped at: %s', ...
        strjoin(cellstr(status.Stage(find(failed, 1))), ', '));
end
end

function fig = plot_tracking_response(time, targetAzimuth, targetTilt, ...
        azimuthOutput, tiltOutput, azimuthError, tiltError)
% PLOT_TRACKING_RESPONSE  Compare the commanded and simulated axis angles.

fig = figure('Name', 'Solar Tracker Response', 'Color', 'w');
tiledlayout(fig, 2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');
targetHours = seconds(time - time(1)) / 3600;

nexttile;
plot(targetHours, targetAzimuth, '--', 'LineWidth', 1.2);
hold on;
plot(azimuthOutput.Time / 3600, azimuthOutput.Data, 'LineWidth', 1.2);
grid on;
ylabel('Azimuth (deg)');
legend('Target', 'Simulated', 'Location', 'best');
title('Azimuth response');

nexttile;
plot(targetHours, targetTilt, '--', 'LineWidth', 1.2);
hold on;
plot(tiltOutput.Time / 3600, tiltOutput.Data, 'LineWidth', 1.2);
grid on;
ylabel('Tilt (deg)');
legend('Target', 'Simulated', 'Location', 'best');
title('Tilt response');

nexttile;
plot(azimuthError.Time / 3600, azimuthError.Data, 'LineWidth', 1.2);
grid on;
ylabel('Error (deg)');
xlabel('Time (h)');
title('Azimuth error');

nexttile;
plot(tiltError.Time / 3600, tiltError.Data, 'LineWidth', 1.2);
grid on;
ylabel('Error (deg)');
xlabel('Time (h)');
title('Tilt error');
end
