function [results, details] = validate_robustness_and_effort(options)
% VALIDATE_ROBUSTNESS_AND_EFFORT  Actuator effort plots and RB-01..RB-03 tests.
%
%   [RESULTS, DETAILS] = VALIDATE_ROBUSTNESS_AND_EFFORT() runs two groups of
%   Simscape physical-plant checks without modifying models/solar_tracker_plant.slx:
%
%     1. Actuator effort profiling (I-02): captures applied armature voltage,
%        armature current, instantaneous electrical power, and cumulative
%        electrical energy for both axes during step response and solar tracking,
%        writing results/figures/actuator_effort.png.
%     2. Robustness verification (TEST_PLAN Section 11):
%          RB-01  +-10% motor & mechanical parameter variation (slow & fast corners)
%          RB-02  Measurement encoder noise (sigma = 0.05 deg Gaussian)
%          RB-03  Step wind-gust disturbance rejection (2 N*m -> 10 N*m gust)
%
%   VALIDATE_ROBUSTNESS_AND_EFFORT(Name, Value) configures:
%       WriteFiles   write CSV and PNG artifacts to results/ (default true)
%       ShowPlots    keep figures visible (default false)
%
%   Throws validate_robustness_and_effort:Failed if any check fails.
%
%   See also BUILD_AXIS_PLANT, BUILD_TRACKER_PLANT_MODEL, VALIDATE_TRACKER_PLANT.

% AI-assisted: robustness harness and actuator-effort visualization drafted with Antigravity.

arguments
    options.WriteFiles (1, 1) logical = true
    options.ShowPlots (1, 1) logical = false
end

installed = unique({ver().Name});
if ~any(strcmpi(installed, 'Simscape Electrical'))
    error('validate_robustness_and_effort:MissingSimscape', ...
        'Simscape Electrical is required for robustness and actuator-effort checks.');
end

projectRoot = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(fullfile(projectRoot, 'src')));
addpath(fullfile(projectRoot, 'models'));
run(fullfile(projectRoot, 'src', 'initialization', 'setup_project.m'));
cfg = project_config();

%% Part 1: Actuator effort from nominal solar_tracker_plant.slx (I-02)
modelName = 'solar_tracker_plant';
modelFile = fullfile(projectRoot, 'models', [modelName '.slx']);
if ~isfile(modelFile)
    build_tracker_plant_model();
end

stepEnd = 40;
effortStep = localRunPlantModel(modelName, modelFile, ...
    timeseries([30; 30], [0; stepEnd]), ...
    timeseries([45; 45], [0; stepEnd]), stepEnd);

% 10-minute morning tracking window (08:00 to 08:10) after 60 s homing ramp.
tWin = datetime(2026, 3, 21, 8, 0, 0) + minutes(0:2:10);
sunWin = solar_position(tWin, cfg.site.latitude, cfg.site.longitude, cfg.site.timeZone);
tgtWin = target_angles(sunWin);
tSecWin = seconds(tWin - tWin(1));
homingT = [0; 60; tSecWin(2:end)'];
homingAz = [0; tgtWin(1).azimuth; vertcat(tgtWin(2:end).azimuth)];
homingTilt = [0; tgtWin(1).tilt; vertcat(tgtWin(2:end).tilt)];

effortTrack = localRunPlantModel(modelName, modelFile, ...
    timeseries(homingAz, homingT), ...
    timeseries(homingTilt, homingT), tSecWin(end));

% Compute instantaneous power and cumulative energy (Wh).
effortStep = localAddPowerAndEnergy(effortStep);
effortTrack = localAddPowerAndEnergy(effortTrack);

%% Part 2: RB-01 (+-10% parameter variation on explicit Simscape axis plants)
% Slow/heavy corner: +10% Jload, +10% Ra, -10% Kt/Ke, +10% Tc
cfgSlow = localScalePlantConfig(cfg, 1.10, 1.10, 0.90, 1.10);
outSlow = localRunTempPlantScenario(cfgSlow, ...
    timeseries([30; 30], [0; 40]), timeseries([45; 45], [0; 40]), ...
    40, 0.0, cfg.tracker.windMeanTorque, cfg.tracker.windMeanTorque, 20);

% Fast/light corner: -10% Jload, -10% Ra, +10% Kt/Ke, -10% Tc
cfgFast = localScalePlantConfig(cfg, 0.90, 0.90, 1.10, 0.90);
outFast = localRunTempPlantScenario(cfgFast, ...
    timeseries([30; 30], [0; 40]), timeseries([45; 45], [0; 40]), ...
    40, 0.0, cfg.tracker.windMeanTorque, cfg.tracker.windMeanTorque, 20);

slowAzOs = 100 * (max(outSlow.azimuth.Data) - 30) / 30;
slowAzSettle = localSettleTime(outSlow.azimuth.Data, outSlow.azimuth.Time, 30);
slowAzSse = abs(outSlow.azimuth.Data(end) - 30);
slowTiltSse = abs(outSlow.tilt.Data(end) - 45);
slowPeakI = max([max(abs(outSlow.azimuthCurrent.Data)), max(abs(outSlow.tiltCurrent.Data))]);

fastAzOs = 100 * (max(outFast.azimuth.Data) - 30) / 30;
fastAzSettle = localSettleTime(outFast.azimuth.Data, outFast.azimuth.Time, 30);
fastAzSse = abs(outFast.azimuth.Data(end) - 30);
fastTiltSse = abs(outFast.tilt.Data(end) - 45);
fastPeakI = max([max(abs(outFast.azimuthCurrent.Data)), max(abs(outFast.tiltCurrent.Data))]);

rb01SlowPass = (slowAzOs <= 15) && (slowAzSettle <= 20) && ...
    (slowAzSse <= 0.2) && (slowTiltSse <= 0.2) && (slowPeakI <= 5.1);
rb01FastPass = (fastAzOs <= 15) && (fastAzSettle <= 20) && ...
    (fastAzSse <= 0.2) && (fastTiltSse <= 0.2) && (fastPeakI <= 5.1);

%% Part 3: RB-02 (Encoder sensor noise sigma = 0.05 deg during tracking)
outNoise = localRunTempPlantScenario(cfg, ...
    timeseries([0; 30; 31], [0; 20; 60]), ...
    timeseries([0; 45; 44], [0; 20; 60]), ...
    60, 0.05, cfg.tracker.windMeanTorque, cfg.tracker.windMeanTorque, 30);

maskNoise = outNoise.azimuth.Time >= 30;
refAzNoise = interp1([0; 20; 60], [0; 30; 31], outNoise.azimuth.Time(maskNoise));
refTiltNoise = interp1([0; 20; 60], [0; 45; 44], outNoise.tilt.Time(maskNoise));
noiseAzRmse = sqrt(mean((refAzNoise - outNoise.azimuth.Data(maskNoise)) .^ 2));
noiseTiltRmse = sqrt(mean((refTiltNoise - outNoise.tilt.Data(maskNoise)) .^ 2));
noisePeakI = max([max(abs(outNoise.azimuthCurrent.Data)), max(abs(outNoise.tiltCurrent.Data))]);
rb02Pass = (noiseAzRmse <= 0.5) && (noiseTiltRmse <= 0.5) && (noisePeakI <= 5.1);

%% Part 4: RB-03 (Step wind-gust disturbance rejection: 2 N*m -> 10 N*m at t = 20 s)
outGust = localRunTempPlantScenario(cfg, ...
    timeseries([30; 30], [0; 40]), ...
    timeseries([45; 45], [0; 40]), ...
    40, 0.0, cfg.tracker.windMeanTorque, cfg.tracker.windDisturbanceTorque, 20);

maskGust = outGust.azimuth.Time >= 20;
tGust = outGust.azimuth.Time(maskGust) - 20;
errGust = abs(outGust.azimuth.Data(maskGust) - 30);
gustPeakDefl = max(errGust);
lastOutside = find(errGust > 0.2, 1, 'last');
if isempty(lastOutside)
    gustRecoveryTime = 0;
elseif lastOutside == numel(tGust)
    gustRecoveryTime = NaN;
else
    gustRecoveryTime = tGust(lastOutside + 1);
end
gustFinalErr = abs(outGust.azimuth.Data(end) - 30);
gustTiltErr = abs(outGust.tilt.Data(end) - 45);
gustPeakI = max(abs(outGust.azimuthCurrent.Data(maskGust)));
rb03Pass = (gustPeakDefl <= 3.0) && (gustRecoveryTime <= 15.0) && ...
    (gustFinalErr <= 0.2) && (gustTiltErr <= 0.2) && (gustPeakI <= 5.1);

%% Assemble robustness results table
results = [
    localRow("RB-01a", "Param variation (slow +10%)", ...
        sprintf("Az OS %.2f%%, settle %.2f s, SSE %.3f/%.3f deg, Imax %.2f A", ...
        slowAzOs, slowAzSettle, slowAzSse, slowTiltSse, slowPeakI), ...
        "OS <= 15%, settle <= 20 s, SSE <= 0.2 deg", rb01SlowPass)
    localRow("RB-01b", "Param variation (fast -10%)", ...
        sprintf("Az OS %.2f%%, settle %.2f s, SSE %.3f/%.3f deg, Imax %.2f A", ...
        fastAzOs, fastAzSettle, fastAzSse, fastTiltSse, fastPeakI), ...
        "OS <= 15%, settle <= 20 s, SSE <= 0.2 deg", rb01FastPass)
    localRow("RB-02", "Encoder noise (sigma=0.05 deg)", ...
        sprintf("True RMSE %.4f/%.4f deg, Imax %.2f A", ...
        noiseAzRmse, noiseTiltRmse, noisePeakI), ...
        "RMSE <= 0.5 deg, Imax <= 5.1 A", rb02Pass)
    localRow("RB-03", "Wind gust step (2 -> 10 N*m)", ...
        sprintf("Peak defl %.2f deg, recover %.2f s, SSE %.4f/%.4f deg, Imax %.2f A", ...
        gustPeakDefl, gustRecoveryTime, gustFinalErr, gustTiltErr, gustPeakI), ...
        "Recover <= 15 s, SSE <= 0.2 deg, Imax <= 5.1 A", rb03Pass)
];
results.Properties.Description = 'Robustness verification on the Simscape axis plant (RB-01 to RB-03)';

details.effortStep = effortStep;
details.effortTrack = effortTrack;
details.outSlow = outSlow;
details.outFast = outFast;
details.outNoise = outNoise;
details.outGust = outGust;

%% Print console report
fprintf('\nRobustness and actuator-effort verification\n');
fprintf('%s\n', repmat('-', 1, 92));
fprintf('%-8s %-30s %-6s %s\n', 'ID', 'CHECK', 'RESULT', 'DETAIL');
fprintf('%s\n', repmat('-', 1, 92));
for k = 1:height(results)
    if results.Pass(k)
        verdict = 'PASS';
    else
        verdict = 'FAIL';
    end
    fprintf('%-8s %-30s %-6s %s\n', results.TestId(k), ...
        results.Check(k), verdict, results.Detail(k));
end
fprintf('%s\n', repmat('-', 1, 92));
fprintf('Step electrical energy : Az %.4f Wh, Tilt %.4f Wh (40 s move)\n', ...
    effortStep.azimuthEnergy_Wh(end), effortStep.tiltEnergy_Wh(end));
fprintf('10-min track energy    : Az %.4f Wh, Tilt %.4f Wh\n', ...
    effortTrack.azimuthEnergy_Wh(end), effortTrack.tiltEnergy_Wh(end));

failed = results(~results.Pass, :);
fprintf('%d of %d robustness checks passed.\n', height(results) - height(failed), height(results));

%% Write CSV and figures
if options.WriteFiles
    metricsDir = fullfile(projectRoot, 'results', 'metrics');
    figuresDir = fullfile(projectRoot, 'results', 'figures');
    if ~isfolder(metricsDir), mkdir(metricsDir); end
    if ~isfolder(figuresDir), mkdir(figuresDir); end

    csvFile = fullfile(metricsDir, 'robustness_results.csv');
    writetable(results, csvFile);
    fprintf('Metrics written : %s\n', csvFile);

    fig1 = localPlotActuatorEffort(effortStep, effortTrack, options.ShowPlots);
    figFile1 = fullfile(figuresDir, 'actuator_effort.png');
    exportgraphics(fig1, figFile1, 'Resolution', 150);
    fprintf('Figure written  : %s\n', figFile1);
    if ~options.ShowPlots, close(fig1); end

    fig2 = localPlotRobustness(effortStep, outSlow, outFast, outNoise, outGust, options.ShowPlots);
    figFile2 = fullfile(figuresDir, 'robustness_analysis.png');
    exportgraphics(fig2, figFile2, 'Resolution', 150);
    fprintf('Figure written  : %s\n', figFile2);
    if ~options.ShowPlots, close(fig2); end
elseif options.ShowPlots
    localPlotActuatorEffort(effortStep, effortTrack, true);
    localPlotRobustness(effortStep, outSlow, outFast, outNoise, outGust, true);
end

if ~isempty(failed)
    error('validate_robustness_and_effort:Failed', 'Failed check(s): %s', ...
        strjoin(failed.TestId, ', '));
end
end

% -------------------------------------------------------------------------

function out = localRunPlantModel(modelName, modelFile, azIn, tiltIn, stopTime)
if bdIsLoaded(modelName)
    close_system(modelName, 0);
end
load_system(modelFile);
cleaner = onCleanup(@() localCloseModel(modelName));

mws = get_param(modelName, 'ModelWorkspace');
assignin(mws, 'targetAzimuthInput', azIn);
assignin(mws, 'targetTiltInput', tiltIn);
set_param(modelName, 'StopTime', num2str(stopTime));

simOut = sim(modelName, 'ReturnWorkspaceOutputs', 'on');
set_param(modelName, 'Dirty', 'off');
yout = simOut.get('yout');
clear cleaner;

out = localExtractPlantOutputs(yout);
end

function out = localRunTempPlantScenario(cfg, azIn, tiltIn, stopTime, ...
    noiseSigmaDeg, windBefore, windAfter, windStepTime)
% Build a unique temporary Simscape plant model with configurable parameters,
% optional measurement noise, and step wind gust.
[~, token] = fileparts(tempname);
modelName = ['tracker_robust_' token];
if bdIsLoaded(modelName)
    close_system(modelName, 0);
end
new_system(modelName);
cleaner = onCleanup(@() localCloseModel(modelName));

mws = get_param(modelName, 'ModelWorkspace');
assignin(mws, 'targetAzimuthInput', azIn);
assignin(mws, 'targetTiltInput', tiltIn);

set_param(modelName, ...
    'Solver', cfg.simulation.solver, ...
    'FixedStep', num2str(cfg.simulation.controllerSampleTime), ...
    'StopTime', num2str(stopTime), ...
    'SaveOutput', 'on', 'OutputSaveName', 'yout', 'SaveFormat', 'Dataset');

add_block('simulink/Sources/From Workspace', [modelName '/TargetAzimuth'], ...
    'VariableName', 'targetAzimuthInput', 'Interpolate', 'on', ...
    'Position', [30 55 140 85]);
add_block('simulink/Sources/From Workspace', [modelName '/TargetTilt'], ...
    'VariableName', 'targetTiltInput', 'Interpolate', 'on', ...
    'Position', [30 275 140 305]);

localAddAxis(modelName, 'Azimuth', 110, cfg, cfg.tracker.panel.inertiaAboutAzimuthAxis);
localAddAxis(modelName, 'Tilt', 330, cfg, cfg.tracker.panel.inertiaAboutTiltAxis);

% Gravity torque on elevation axis.
gravityLever = cfg.tracker.panel.mass * 9.81 * cfg.tracker.panel.centerOfMassOffset;
add_block('simulink/Math Operations/Gain', [modelName '/GravityScale'], ...
    'Gain', num2str(gravityLever, '%.10g'), 'Position', [560 470 610 500]);
add_block('simulink/Math Operations/Trigonometric Function', ...
    [modelName '/CosTilt'], 'Function', 'cos', 'Position', [490 470 530 500]);
add_block('simulink/Math Operations/Gain', [modelName '/Deg2Rad'], ...
    'Gain', 'pi/180', 'Position', [420 470 450 500]);

% Step wind torque disturbance on azimuth axis.
add_block('simulink/Sources/Step', [modelName '/WindTorque'], ...
    'Time', num2str(windStepTime, '%.10g'), ...
    'Before', num2str(windBefore, '%.10g'), ...
    'After', num2str(windAfter, '%.10g'), ...
    'Position', [420 120 460 150]);

% Logged outputs (same ordering as solar_tracker_plant.slx).
add_block('simulink/Sinks/Out1', [modelName '/AzimuthOutput'], 'Position', [1080 110 1110 130]);
add_block('simulink/Sinks/Out1', [modelName '/TiltOutput'], 'Position', [1080 330 1110 350]);
add_block('simulink/Sinks/Out1', [modelName '/AzimuthError'], 'Position', [1080 170 1110 190]);
add_block('simulink/Sinks/Out1', [modelName '/TiltError'], 'Position', [1080 390 1110 410]);
add_block('simulink/Sinks/Out1', [modelName '/AzimuthCurrent'], 'Position', [1080 210 1110 230]);
add_block('simulink/Sinks/Out1', [modelName '/TiltCurrent'], 'Position', [1080 430 1110 450]);
add_block('simulink/Sinks/Out1', [modelName '/AzimuthVoltage'], 'Position', [1080 250 1110 270]);
add_block('simulink/Sinks/Out1', [modelName '/TiltVoltage'], 'Position', [1080 470 1110 490]);

add_block('simulink/Discrete/Memory', [modelName '/AzimuthMeas'], ...
    'InitialCondition', '0', 'Position', [660 150 700 180]);
add_block('simulink/Discrete/Memory', [modelName '/TiltMeas'], ...
    'InitialCondition', '0', 'Position', [660 370 700 400]);

% Optional Gaussian measurement noise on the feedback sensor.
Ts = cfg.simulation.controllerSampleTime;
add_block('simulink/Sources/Random Number', [modelName '/AzNoise'], ...
    'Mean', '0', 'Variance', num2str(noiseSigmaDeg^2, '%.12g'), ...
    'Seed', '42', 'SampleTime', num2str(Ts), 'Position', [580 190 610 220]);
add_block('simulink/Sources/Random Number', [modelName '/TiltNoise'], ...
    'Mean', '0', 'Variance', num2str(noiseSigmaDeg^2, '%.12g'), ...
    'Seed', '84', 'SampleTime', num2str(Ts), 'Position', [580 410 610 440]);
add_block('simulink/Math Operations/Sum', [modelName '/AzSensor'], ...
    'Inputs', '++', 'Position', [630 185 650 215]);
add_block('simulink/Math Operations/Sum', [modelName '/TiltSensor'], ...
    'Inputs', '++', 'Position', [630 405 650 435]);

add_line(modelName, 'TargetAzimuth/1', 'AzimuthErrorSum/1', 'autorouting', 'on');
add_line(modelName, 'TargetTilt/1', 'TiltErrorSum/1', 'autorouting', 'on');

% Wire azimuth axis
add_line(modelName, 'AzimuthErrorSum/1', 'AzimuthController/1', 'autorouting', 'on');
add_line(modelName, 'AzimuthController/1', 'AzimuthPlant/1', 'autorouting', 'on');
add_line(modelName, 'AzimuthPlant/1', 'AzimuthMeas/1', 'autorouting', 'on');
add_line(modelName, 'AzimuthMeas/1', 'AzimuthOutput/1', 'autorouting', 'on');
add_line(modelName, 'AzimuthMeas/1', 'AzSensor/1', 'autorouting', 'on');
add_line(modelName, 'AzNoise/1', 'AzSensor/2', 'autorouting', 'on');
add_line(modelName, 'AzSensor/1', 'AzimuthErrorSum/2', 'autorouting', 'on');
add_line(modelName, 'AzSensor/1', 'AzimuthController/2', 'autorouting', 'on');
add_line(modelName, 'AzimuthErrorSum/1', 'AzimuthError/1', 'autorouting', 'on');

% Wire tilt axis
add_line(modelName, 'TiltErrorSum/1', 'TiltController/1', 'autorouting', 'on');
add_line(modelName, 'TiltController/1', 'TiltPlant/1', 'autorouting', 'on');
add_line(modelName, 'TiltPlant/1', 'TiltMeas/1', 'autorouting', 'on');
add_line(modelName, 'TiltMeas/1', 'TiltOutput/1', 'autorouting', 'on');
add_line(modelName, 'TiltMeas/1', 'Deg2Rad/1', 'autorouting', 'on');
add_line(modelName, 'Deg2Rad/1', 'CosTilt/1', 'autorouting', 'on');
add_line(modelName, 'CosTilt/1', 'GravityScale/1', 'autorouting', 'on');
add_line(modelName, 'TiltMeas/1', 'TiltSensor/1', 'autorouting', 'on');
add_line(modelName, 'TiltNoise/1', 'TiltSensor/2', 'autorouting', 'on');
add_line(modelName, 'TiltSensor/1', 'TiltErrorSum/2', 'autorouting', 'on');
add_line(modelName, 'TiltSensor/1', 'TiltController/2', 'autorouting', 'on');
add_line(modelName, 'TiltErrorSum/1', 'TiltError/1', 'autorouting', 'on');

add_line(modelName, 'AzimuthPlant/3', 'AzimuthCurrent/1', 'autorouting', 'on');
add_line(modelName, 'TiltPlant/3', 'TiltCurrent/1', 'autorouting', 'on');
add_line(modelName, 'AzimuthPlant/4', 'AzimuthVoltage/1', 'autorouting', 'on');
add_line(modelName, 'TiltPlant/4', 'TiltVoltage/1', 'autorouting', 'on');
add_line(modelName, 'WindTorque/1', 'AzimuthPlant/2', 'autorouting', 'on');
add_line(modelName, 'GravityScale/1', 'TiltPlant/2', 'autorouting', 'on');

localConfigureLocalSolver(modelName, 'AzimuthPlant', Ts);
localConfigureLocalSolver(modelName, 'TiltPlant', Ts);

simOut = sim(modelName, 'ReturnWorkspaceOutputs', 'on');
yout = simOut.get('yout');
clear cleaner;

out = localExtractPlantOutputs(yout);
end

function out = localExtractPlantOutputs(yout)
out.azimuth = localSignal(yout, 1);
out.tilt = localSignal(yout, 2);
out.azimuthError = localSignal(yout, 3);
out.tiltError = localSignal(yout, 4);
out.azimuthCurrent = localSignal(yout, 5);
out.tiltCurrent = localSignal(yout, 6);
out.azimuthVoltage = localSignal(yout, 7);
out.tiltVoltage = localSignal(yout, 8);
end

function data = localSignal(yout, index)
el = yout.getElement(index).Values;
data.Time = el.Time;
data.Data = el.Data;
end

function s = localAddPowerAndEnergy(s)
% Electrical power (no regeneration: clamp negative power to 0 W).
s.azimuthPower_W = max(s.azimuthVoltage.Data .* s.azimuthCurrent.Data, 0);
s.tiltPower_W = max(s.tiltVoltage.Data .* s.tiltCurrent.Data, 0);
s.azimuthEnergy_Wh = cumtrapz(s.azimuthVoltage.Time, s.azimuthPower_W) / 3600;
s.tiltEnergy_Wh = cumtrapz(s.tiltVoltage.Time, s.tiltPower_W) / 3600;
end

function cfgMod = localScalePlantConfig(cfg, jScale, raScale, kScale, tcScale)
cfgMod = cfg;
cfgMod.tracker.panel.inertiaAboutAzimuthAxis = ...
    cfg.tracker.panel.inertiaAboutAzimuthAxis * jScale;
cfgMod.tracker.panel.inertiaAboutTiltAxis = ...
    cfg.tracker.panel.inertiaAboutTiltAxis * jScale;
axesList = {'azimuth', 'elevation'};
for k = 1:numel(axesList)
    ax = axesList{k};
    cfgMod.actuator.(ax).armatureResistance = cfg.actuator.(ax).armatureResistance * raScale;
    cfgMod.actuator.(ax).torqueConstant = cfg.actuator.(ax).torqueConstant * kScale;
    cfgMod.actuator.(ax).backEmfConstant = cfg.actuator.(ax).backEmfConstant * kScale;
    cfgMod.actuator.(ax).staticFriction = cfg.actuator.(ax).staticFriction * tcScale;
end
end

function localAddAxis(modelName, axisName, y, cfg, inertia)
fieldName = lower(axisName);
if strcmp(fieldName, 'tilt')
    fieldName = 'elevation';
end
ctrl = cfg.controller.(fieldName);
trk = cfg.tracker.(fieldName);
act = cfg.actuator.(fieldName);

c.Kp = ctrl.plantKp;
c.Ki = ctrl.plantKi;
c.Kd = ctrl.plantKd;
c.filterCoefficient = ctrl.plantFilterCoefficient;
c.outputMin = ctrl.outputMin;
c.outputMax = ctrl.outputMax;
c.rateLimit = ctrl.rateLimit;

add_block('simulink/Math Operations/Sum', [modelName '/' axisName 'ErrorSum'], ...
    'Inputs', '+-', 'Position', [100 y 130 y + 30]);
localAddPid(modelName, [axisName 'Controller'], c, y);

p.Jload = inertia;
p.Jmotor = 1e-5;
p.N = trk.gearRatio;
p.eta = trk.gearEfficiency;
p.B = act.viscousFriction;
p.Tc = act.staticFriction;
p.Ra = act.armatureResistance;
p.La = act.armatureInductance;
p.Kt = act.torqueConstant;
p.Ke = act.backEmfConstant;
p.Vbus = act.ratedVoltage;
p.currentLimit = act.currentLimit;
p.Ts = cfg.simulation.controllerSampleTime;

build_axis_plant(modelName, [axisName 'Plant'], p);
set_param([modelName '/' axisName 'Plant'], 'Position', [680 y - 40 1040 y + 60]);
set_param([modelName '/' axisName 'Controller'], 'Position', [220 y - 20 390 y + 50]);
end

function localAddPid(modelName, name, c, y)
path = [modelName '/' name];
s = @(x) num2str(x, '%.10g');
add_block('built-in/Subsystem', path, 'Position', [220 y - 20 390 y + 50]);
add_block('simulink/Sources/In1', [path '/Error'], 'Position', [20 30 50 44]);
add_block('simulink/Sources/In1', [path '/Measurement'], 'Position', [20 100 50 114]);
add_block('simulink/Sinks/Out1', [path '/Command'], 'Position', [780 30 810 44]);
add_block('simulink/Math Operations/Gain', [path '/Kp'], 'Gain', s(c.Kp), 'Position', [110 20 170 50]);
add_block('simulink/Math Operations/Gain', [path '/Ki'], 'Gain', s(c.Ki), 'Position', [110 90 170 120]);
add_block('simulink/Continuous/Integrator Limited', [path '/Integral'], ...
    'InitialCondition', '0', ...
    'LowerSaturationLimit', s(c.outputMin / c.Ki), ...
    'UpperSaturationLimit', s(c.outputMax / c.Ki), ...
    'Position', [210 90 240 120]);
add_block('simulink/Continuous/Transfer Fcn', [path '/Kd'], ...
    'Numerator', mat2str([c.Kd * c.filterCoefficient 0], 10), ...
    'Denominator', mat2str([1 c.filterCoefficient], 10), ...
    'Position', [110 160 190 200]);
add_block('simulink/Math Operations/Sum', [path '/PID_Sum'], 'Inputs', '++-', 'Position', [300 40 330 110]);
add_block('simulink/Discontinuities/Rate Limiter', [path '/RateLimit'], ...
    'RisingSlewLimit', s(c.rateLimit), 'FallingSlewLimit', s(-c.rateLimit), ...
    'Position', [380 40 420 110]);
add_block('simulink/Discontinuities/Saturation', [path '/VoltageLimit'], ...
    'UpperLimit', s(c.outputMax), 'LowerLimit', s(c.outputMin), ...
    'Position', [460 50 500 100]);

add_line(path, 'Error/1', 'Kp/1', 'autorouting', 'on');
add_line(path, 'Error/1', 'Ki/1', 'autorouting', 'on');
add_line(path, 'Ki/1', 'Integral/1', 'autorouting', 'on');
add_line(path, 'Measurement/1', 'Kd/1', 'autorouting', 'on');
add_line(path, 'Kp/1', 'PID_Sum/1', 'autorouting', 'on');
add_line(path, 'Integral/1', 'PID_Sum/2', 'autorouting', 'on');
add_line(path, 'Kd/1', 'PID_Sum/3', 'autorouting', 'on');
add_line(path, 'PID_Sum/1', 'RateLimit/1', 'autorouting', 'on');
add_line(path, 'RateLimit/1', 'VoltageLimit/1', 'autorouting', 'on');
add_line(path, 'VoltageLimit/1', 'Command/1', 'autorouting', 'on');
end

function localConfigureLocalSolver(modelName, plantName, sampleTime)
solvers = {'SolverE', 'SolverM'};
for k = 1:numel(solvers)
    set_param([modelName '/' plantName '/' solvers{k}], ...
        'UseLocalSolver', 'on', ...
        'LocalSolverChoice', 'NE_BACKWARD_EULER_ADVANCER', ...
        'LocalSolverSampleTime', num2str(sampleTime));
end
end

function t = localSettleTime(y, time, reference)
band = 0.02 * reference;
outside = find(abs(y - reference) > band, 1, 'last');
if isempty(outside)
    t = 0;
elseif outside == numel(y)
    t = NaN;
else
    t = time(outside + 1);
end
end

function row = localRow(id, check, detail, criterion, pass)
row = table(string(id), string(check), string(detail), string(criterion), logical(pass), ...
    'VariableNames', {'TestId', 'Check', 'Detail', 'Criterion', 'Pass'});
end

function localCloseModel(modelName)
if bdIsLoaded(modelName)
    close_system(modelName, 0);
end
end

function fig = localPlotActuatorEffort(effortStep, effortTrack, showPlots)
if nargin < 3, showPlots = false; end
if showPlots, vis = 'on'; else, vis = 'off'; end
fig = figure('Name', 'Actuator Effort', 'Color', 'w', 'Visible', vis, ...
    'Position', [100 100 1100 720]);
try %#ok<TRYNC>
    theme(fig, 'light');
end
tiledlayout(fig, 2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

nexttile;
plot(effortStep.azimuthVoltage.Time, effortStep.azimuthVoltage.Data, 'LineWidth', 1.4); hold on;
plot(effortStep.tiltVoltage.Time, effortStep.tiltVoltage.Data, '--', 'LineWidth', 1.4);
yline(24, ':k'); yline(-24, ':k');
grid on; xlim([0 10]); xlabel('Time (s)'); ylabel('Applied voltage (V)');
title('Step response: armature voltage (±24 V rail)');
legend('Azimuth', 'Elevation', 'Location', 'northeast');

nexttile;
plot(effortStep.azimuthCurrent.Time, effortStep.azimuthCurrent.Data, 'LineWidth', 1.4); hold on;
plot(effortStep.tiltCurrent.Time, effortStep.tiltCurrent.Data, '--', 'LineWidth', 1.4);
yline(5, ':r', '5 A limit', 'LabelHorizontalAlignment', 'left'); yline(-5, ':r');
grid on; xlim([0 10]); xlabel('Time (s)'); ylabel('Armature current (A)');
title('Step response: armature current (5 A ceiling)');
legend('Azimuth', 'Elevation', 'Location', 'northeast');

nexttile;
plot(effortStep.azimuthVoltage.Time, effortStep.azimuthPower_W, 'LineWidth', 1.4); hold on;
plot(effortStep.tiltVoltage.Time, effortStep.tiltPower_W, '--', 'LineWidth', 1.4);
grid on; xlim([0 10]); xlabel('Time (s)'); ylabel('Electrical power (W)');
title('Step response: instantaneous motor power');
legend('Azimuth', 'Elevation', 'Location', 'northeast');

nexttile;
tMin = effortTrack.azimuthVoltage.Time / 60;
plot(tMin, effortTrack.azimuthEnergy_Wh, 'LineWidth', 1.4); hold on;
plot(tMin, effortTrack.tiltEnergy_Wh, '--', 'LineWidth', 1.4);
plot(tMin, effortTrack.azimuthEnergy_Wh + effortTrack.tiltEnergy_Wh, ':', 'LineWidth', 1.6);
grid on; xlabel('Time (min)'); ylabel('Cumulative energy (Wh)');
title('10-min morning tracking: cumulative actuator energy');
legend('Azimuth', 'Elevation', 'Total', 'Location', 'northwest');
end

function fig = localPlotRobustness(nominal, slow, fast, noisy, gust, showPlots)
if nargin < 6, showPlots = false; end
if showPlots, vis = 'on'; else, vis = 'off'; end
fig = figure('Name', 'Robustness Analysis (RB-01 to RB-03)', 'Color', 'w', ...
    'Visible', vis, 'Position', [120 120 1100 700]);
try %#ok<TRYNC>
    theme(fig, 'light');
end
tiledlayout(fig, 2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

nexttile;
plot(nominal.azimuth.Time, nominal.azimuth.Data, 'k', 'LineWidth', 1.6); hold on;
plot(slow.azimuth.Time, slow.azimuth.Data, '--r', 'LineWidth', 1.3);
plot(fast.azimuth.Time, fast.azimuth.Data, '-.b', 'LineWidth', 1.3);
yline(30, ':');
grid on; xlabel('Time (s)'); ylabel('Azimuth (deg)');
title('RB-01: Azimuth step under ±10% plant variation');
legend('Nominal', '+10% slow/heavy', '-10% fast/light', 'Location', 'southeast');

nexttile;
plot(nominal.tilt.Time, nominal.tilt.Data, 'k', 'LineWidth', 1.6); hold on;
plot(slow.tilt.Time, slow.tilt.Data, '--r', 'LineWidth', 1.3);
plot(fast.tilt.Time, fast.tilt.Data, '-.b', 'LineWidth', 1.3);
yline(45, ':');
grid on; xlabel('Time (s)'); ylabel('Tilt (deg)');
title('RB-01: Tilt step under ±10% plant variation');
legend('Nominal', '+10% slow/heavy', '-10% fast/light', 'Location', 'southeast');

nexttile;
plot(noisy.azimuth.Time, noisy.azimuth.Data, 'LineWidth', 1.3); hold on;
plot(noisy.tilt.Time, noisy.tilt.Data, '--', 'LineWidth', 1.3);
grid on; xlabel('Time (s)'); ylabel('True panel angle (deg)');
title('RB-02: Closed-loop tracking with encoder noise (\sigma = 0.05°)');
legend('Azimuth', 'Tilt', 'Location', 'southeast');

nexttile;
plot(gust.azimuth.Time, gust.azimuth.Data - 30, 'LineWidth', 1.5); hold on;
xline(20, '--r', '10 N\cdotm wind gust');
yline(0.2, ':k'); yline(-0.2, ':k');
grid on; xlim([15 40]); xlabel('Time (s)'); ylabel('Azimuth error (deg)');
title('RB-03: Step wind-gust rejection (2 -> 10 N\cdotm)');
end
