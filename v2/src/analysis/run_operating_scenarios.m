function [results, details] = run_operating_scenarios(options)
% RUN_OPERATING_SCENARIOS  Execute operating and fault scenarios (SC-01 to SC-07).
%
%   [RESULTS, DETAILS] = RUN_OPERATING_SCENARIOS() evaluates the seven
%   operating scenarios defined in docs/TEST_PLAN.md (FR-11 and FR-12):
%
%       SC-01  Clear sky (24 h Simulink tracking + net energy gain)
%       SC-02  Partly cloudy (intermittent CLOUD_HOLD transitions)
%       SC-03  Rain / heavy overcast (sustained CLOUD_HOLD, zero hunting)
%       SC-04  Sunrise and sunset (1-minute hysteresis, no chattering)
%       SC-05  Night (NIGHT_STOW parked at stow position, motors disabled)
%       SC-06  High wind (WIND_STOW emergency horizontal flatten + recovery)
%       SC-07  Motor and sensor fault (LDR fallback + FAULT_SAFE latch/reset)
%
%   RUN_OPERATING_SCENARIOS(Name, Value) configures:
%       WriteFiles   write CSV and PNG artifacts to results/ (default true)
%       ShowPlots    keep figures visible (default false)
%
%   Throws run_operating_scenarios:Failed if any scenario check fails.
%
%   See also TRACKER_MODE_LOGIC, HYBRID_LDR_TRIM, DETECT_TRACKER_FAULT,
%   RUN_PROJECT.

% AI-assisted: scenario harness and plotting drafted with Antigravity.

arguments
    options.WriteFiles (1, 1) logical = true
    options.ShowPlots (1, 1) logical = false
end

projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(projectRoot, 'src')));
addpath(fullfile(projectRoot, 'models'));
run(fullfile(projectRoot, 'src', 'initialization', 'setup_project.m'));
cfg = project_config();

% Ensure the baseline Simulink model exists and is loadable.
modelName = 'solar_tracker';
modelFile = fullfile(projectRoot, 'models', [modelName '.slx']);
if ~isfile(modelFile)
    build_solar_tracker_model();
end

% Common 24 h 5-minute time grid for full-day weather/wind scenarios.
sampleMin = 5;
time5 = cfg.simulation.startTime + minutes(0:sampleMin:cfg.simulation.durationHours * 60);
time5 = time5(:);
sun5 = solar_position(time5, cfg.site.latitude, cfg.site.longitude, cfg.site.timeZone);
hours5 = seconds(time5 - time5(1)) / 3600;

% Fixed reference baseline energy (clear-sky) for SC-01 comparison.
fixedClear = daily_energy_simulation('Date', cfg.simulation.startTime, ...
    'SiteLatitude', cfg.site.latitude, 'SiteLongitude', cfg.site.longitude, ...
    'TimeZone', cfg.site.timeZone, 'SampleTimeMinutes', sampleMin, ...
    'Configuration', 'fixed', 'FixedTilt', 8);

%% SC-01: Clear sky
cloudClear = zeros(size(hours5));
windNominal = 4.0 * ones(size(hours5));
sc01 = localRunDayScenario(cfg, modelName, modelFile, time5, sun5, ...
    cloudClear, windNominal, true);
sc01NetGainPct = 100 * (sc01.netEnergy_kWh / fixedClear.netEnergy_kWh - 1);
sc01Pass = sc01.simOk && sc01.dayAzRmse <= 0.5 && sc01.dayTiltRmse <= 0.5 && ...
    sc01NetGainPct > 20;

%% SC-02: Partly cloudy (intermittent heavy cloud bands)
cloudPartly = 0.30 * ones(size(hours5));
cloudPartly(hours5 >= 10.0 & hours5 <= 10.75) = 0.85;
cloudPartly(hours5 >= 14.0 & hours5 <= 14.75) = 0.85;
sc02 = localRunDayScenario(cfg, modelName, modelFile, time5, sun5, ...
    cloudPartly, windNominal, true);
cloudHoldCount02 = nnz(sc02.modes == "CLOUD_HOLD");
dayTrackCount02 = nnz(sc02.modes == "DAY_TRACK");
limitsOk02 = all(sc02.simTilt >= -1.0 & sc02.simTilt <= 86.0) && ...
    all(isfinite(sc02.simAz));
sc02Pass = sc02.simOk && cloudHoldCount02 >= 10 && dayTrackCount02 >= 50 && limitsOk02;

%% SC-03: Rain / heavy overcast
cloudRain = 0.90 * ones(size(hours5));
sc03 = localRunDayScenario(cfg, modelName, modelFile, time5, sun5, ...
    cloudRain, 6.0 * ones(size(hours5)), true);
dayMask03 = [sun5.elevation]' > 2.0;
dayCloudHoldFrac = nnz(sc03.modes(dayMask03) == "CLOUD_HOLD") / max(nnz(dayMask03), 1);
dayMotorsEnabledFrac = nnz(sc03.motorsEnabled(dayMask03)) / max(nnz(dayMask03), 1);
ldrActiveRain = nnz(sc03.ldrActive(dayMask03));
sc03Pass = sc03.simOk && dayCloudHoldFrac >= 0.95 && ...
    dayMotorsEnabledFrac == 0 && ldrActiveRain == 0;

%% SC-04: Sunrise and sunset (1-minute resolution, hysteresis & limits)
time1 = cfg.simulation.startTime + minutes(0:1:cfg.simulation.durationHours * 60);
time1 = time1(:);
sun1 = solar_position(time1, cfg.site.latitude, cfg.site.longitude, cfg.site.timeZone);
hours1 = seconds(time1 - time1(1)) / 3600;
sc04 = localRunSupervisorOnly(cfg, sun1, zeros(size(hours1)), 4.0 * ones(size(hours1)));
sunriseMask = hours1 >= 5.0 & hours1 <= 7.0;
sunsetMask = hours1 >= 17.0 & hours1 <= 19.0;
sunriseTransitions = localCountNightTransitions(sc04.modes(sunriseMask));
sunsetTransitions = localCountNightTransitions(sc04.modes(sunsetMask));
limitsOk04 = all(sc04.targetTilt >= cfg.tracker.elevation.minAngle - 1e-9 & ...
    sc04.targetTilt <= cfg.tracker.elevation.maxAngle + 1e-9) && ...
    all(sc04.targetAz >= cfg.tracker.azimuth.minAngle - 1e-9 & ...
    sc04.targetAz <= cfg.tracker.azimuth.maxAngle + 1e-9);
sc04Pass = (sunriseTransitions == 1) && (sunsetTransitions == 1) && limitsOk04;

%% SC-05: Night stow (parked at stow position, motors disabled once stowed)
nightDeepMask = (hours5 <= 5.0) | (hours5 >= 19.0);
nightModes = sc01.modes(nightDeepMask);
nightTilt = sc01.simTilt(nightDeepMask);
nightAzErr = abs(mod(sc01.simAz(nightDeepMask) - cfg.tracker.azimuth.stowAngle + 180, 360) - 180);
nightMotors = sc01.motorsEnabled(nightDeepMask);
sc05Pass = all(nightModes == "NIGHT_STOW") && ...
    max(abs(nightTilt)) <= 0.5 && max(nightAzErr) <= 0.5 && ...
    ~any(nightMotors);

%% SC-06: High wind protection (WIND_STOW with hysteresis)
windGust = 5.0 * ones(size(hours5));
windGust(hours5 >= 11.0 & hours5 <= 12.5) = 18.0; % above 15 m/s stow threshold
windGust(hours5 > 12.5 & hours5 <= 13.0) = 13.5;  % inside hysteresis band (12..15 m/s)
windGust(hours5 > 13.0) = 7.0;                    % below 12 m/s resume threshold
sc06 = localRunDayScenario(cfg, modelName, modelFile, time5, sun5, ...
    zeros(size(hours5)), windGust, true);
gustMask = hours5 >= 11.0 & hours5 <= 12.5;
hystMask = hours5 > 12.5 & hours5 <= 13.0;
postMask = hours5 >= 13.5 & hours5 <= 15.0;
stowEngaged = all(sc06.modes(gustMask) == "WIND_STOW");
hystHeld = all(sc06.modes(hystMask) == "WIND_STOW");
resumedTrack = any(sc06.modes(postMask) == "DAY_TRACK");
flatDuringGust = max(abs(sc06.targetTilt(gustMask) - cfg.tracker.elevation.stowAngle)) < 1e-9;
sc06Pass = sc06.simOk && stowEngaged && hystHeld && resumedTrack && flatDuringGust;

%% SC-07: Motor and sensor fault detection, safe state, and recovery
sc07 = localRunFaultScenario(cfg);
sc07Pass = sc07.ldrFallbackOk && sc07.stallDetectedOk && ...
    sc07.safeStateZeroDriveOk && sc07.latchedAfterClearOk && sc07.resetRecoveryOk;

%% Assemble scenario summary table
results = [
    localRow("SC-01", "Clear sky", ...
        sprintf("Day RMSE %.3f/%.3f deg, net gain +%.1f%%", ...
        sc01.dayAzRmse, sc01.dayTiltRmse, sc01NetGainPct), ...
        "RMSE <= 0.5 deg, net gain > 20%", sc01Pass)
    localRow("SC-02", "Partly cloudy", ...
        sprintf("CLOUD_HOLD %d samples, DAY_TRACK %d samples, limits OK", ...
        cloudHoldCount02, dayTrackCount02), ...
        "Clean cloud transitions, no solver errors", sc02Pass)
    localRow("SC-03", "Rain / heavy cloud", ...
        sprintf("Day CLOUD_HOLD %.0f%%, motors enabled %.0f%%, LDR active %d", ...
        100 * dayCloudHoldFrac, 100 * dayMotorsEnabledFrac, ldrActiveRain), ...
        "Holds position, no hunting, LDR fallback", sc03Pass)
    localRow("SC-04", "Sunrise and sunset", ...
        sprintf("Sunrise transitions %d, sunset transitions %d, limits OK", ...
        sunriseTransitions, sunsetTransitions), ...
        "1 transition each (no chattering), limits OK", sc04Pass)
    localRow("SC-05", "Night stow", ...
        sprintf("Max |az err| %.3f deg, max |tilt| %.3f deg, motors enabled %d", ...
        max(nightAzErr), max(abs(nightTilt)), nnz(nightMotors)), ...
        "Parked at stow, motors disabled", sc05Pass)
    localRow("SC-06", "High wind", ...
        sprintf("WIND_STOW engaged %d, hysteresis held %d, resumed %d", ...
        stowEngaged, hystHeld, resumedTrack), ...
        "Flattens to stow >= 15 m/s, hysteresis <= 12 m/s", sc06Pass)
    localRow("SC-07", "Motor / sensor fault", ...
        sprintf("LDR fallback %d, stall %s -> FAULT_SAFE latch/reset %d", ...
        sc07.ldrFallbackOk, sc07.detectedCode, sc07.resetRecoveryOk), ...
        "LDR fallback + critical fault latches FAULT_SAFE", sc07Pass)
];
results.Properties.Description = 'Operating and fault scenario verification (SC-01 to SC-07)';

details.sc01 = sc01;
details.sc02 = sc02;
details.sc03 = sc03;
details.sc04 = sc04;
details.sc06 = sc06;
details.sc07 = sc07;
details.hours5 = hours5;
details.hours1 = hours1;
details.windGust = windGust;
details.cloudPartly = cloudPartly;
details.fixedClearNetEnergy_kWh = fixedClear.netEnergy_kWh;

%% Print console report
fprintf('\nOperating and fault scenario verification (SC-01 to SC-07)\n');
fprintf('%s\n', repmat('-', 1, 92));
fprintf('%-7s %-20s %-6s %s\n', 'ID', 'SCENARIO', 'RESULT', 'DETAIL');
fprintf('%s\n', repmat('-', 1, 92));
for k = 1:height(results)
    if results.Pass(k)
        verdict = 'PASS';
    else
        verdict = 'FAIL';
    end
    fprintf('%-7s %-20s %-6s %s\n', results.ScenarioId(k), ...
        results.Scenario(k), verdict, results.Detail(k));
end
fprintf('%s\n', repmat('-', 1, 92));
failed = results(~results.Pass, :);
fprintf('%d of %d scenarios passed.\n', height(results) - height(failed), height(results));

%% Write CSV and figures
if options.WriteFiles
    metricsDir = fullfile(projectRoot, 'results', 'metrics');
    figuresDir = fullfile(projectRoot, 'results', 'figures');
    if ~isfolder(metricsDir), mkdir(metricsDir); end
    if ~isfolder(figuresDir), mkdir(figuresDir); end

    csvFile = fullfile(metricsDir, 'scenario_results.csv');
    writetable(results, csvFile);
    fprintf('Metrics written : %s\n', csvFile);

    fig1 = localPlotOperatingScenarios(details, options.ShowPlots);
    figFile1 = fullfile(figuresDir, 'operating_scenarios.png');
    exportgraphics(fig1, figFile1, 'Resolution', 150);
    fprintf('Figure written  : %s\n', figFile1);
    if ~options.ShowPlots, close(fig1); end

    fig2 = localPlotFaultResponse(sc07, options.ShowPlots);
    figFile2 = fullfile(figuresDir, 'fault_response.png');
    exportgraphics(fig2, figFile2, 'Resolution', 150);
    fprintf('Figure written  : %s\n', figFile2);
    if ~options.ShowPlots, close(fig2); end
elseif options.ShowPlots
    localPlotOperatingScenarios(details, true);
    localPlotFaultResponse(sc07, true);
end

if ~isempty(failed)
    error('run_operating_scenarios:Failed', 'Failed scenario(s): %s', ...
        strjoin(failed.ScenarioId, ', '));
end
end

% -------------------------------------------------------------------------

function out = localRunDayScenario(cfg, modelName, modelFile, time, sun, ...
    cloudProfile, windProfile, enableHybridLdr)
% Run supervisor + optional LDR trim + Simulink baseline model + energy model.
n = numel(time);
sunAz = [sun.azimuth]';
sunEl = [sun.elevation]';

% Clear-sky irradiance attenuated by cloud cover (Kasten-Czeplak style).
irrClear = clear_sky_irradiance(sunEl);
beamAtten = max(0, 1 - 0.85 * cloudProfile) .^ 1.5;
diffScale = 1 + 0.5 * cloudProfile .* (1 - 0.5 * cloudProfile);
irr.dni = irrClear.dni .* beamAtten;
irr.dhi = irrClear.dhi .* diffScale;
irr.ghi = irr.dni .* max(sind(sunEl), 0) + irr.dhi;

% Step supervisory mode logic along the day.
state = [];
targetAz = zeros(n, 1);
targetTilt = zeros(n, 1);
modes = strings(n, 1);
motorsEnabled = false(n, 1);
ldrActive = false(n, 1);

% Idealized measured state tracks the commanded target smoothly for supervisor stepping.
measAz = cfg.tracker.azimuth.stowAngle;
measTilt = cfg.tracker.elevation.stowAngle;

for k = 1:n
    sunPt = struct('azimuth', sunAz(k), 'elevation', sunEl(k));
    measPt = struct('azimuth', measAz, 'tilt', measTilt);
    [cmd, state] = tracker_mode_logic(state, sunPt, measPt, ...
        'DeadbandAzimuth', cfg.tracker.azimuth.deadband, ...
        'DeadbandTilt', cfg.tracker.elevation.deadband, ...
        'MinAzimuth', cfg.tracker.azimuth.minAngle, ...
        'MaxAzimuth', cfg.tracker.azimuth.maxAngle, ...
        'MinTilt', cfg.tracker.elevation.minAngle, ...
        'MaxTilt', cfg.tracker.elevation.maxAngle, ...
        'StowAzimuth', cfg.tracker.azimuth.stowAngle, ...
        'StowTilt', cfg.tracker.elevation.stowAngle, ...
        'CloudCover', cloudProfile(k), ...
        'CloudCoverThreshold', cfg.weather.cloudHoldThreshold, ...
        'WindSpeed', windProfile(k), ...
        'WindSpeedThreshold', cfg.hybrid.windStowThreshold, ...
        'WindSpeedResume', cfg.hybrid.windResumeThreshold);

    tAz = cmd.targetAzimuth;
    tTilt = cmd.targetTilt;

    % Apply hybrid optical 4-quadrant LDR trim only during DAY_TRACK.
    if enableHybridLdr && cmd.mode == "DAY_TRACK"
        irrPt = struct('dni', irr.dni(k), 'dhi', irr.dhi(k), 'ghi', irr.ghi(k));
        poaPt = plane_of_array_irradiance(sunAz(k), sunEl(k), tAz, tTilt, irrPt);
        % Small optical alignment perturbation (~0.025 V) under clear sunlight.
        dAz = 0.025 * sin(2 * pi * k / n);
        dEl = 0.020 * cos(2 * pi * k / n);
        [trimAz, trimEl, stLdr] = hybrid_ldr_trim( ...
            2.50 + dEl, 2.50 - dEl, 2.50 + dAz, 2.50 - dAz, poaPt, ...
            'GainAzimuth', cfg.hybrid.gainAzimuth, ...
            'GainElevation', cfg.hybrid.gainElevation, ...
            'MaxTrimDeg', cfg.hybrid.maxTrimDeg, ...
            'DeadbandVolts', cfg.hybrid.deadbandVolts, ...
            'MinIrradianceKw', cfg.hybrid.minIrradianceKw, ...
            'MinValidVolts', cfg.hybrid.minValidVolts, ...
            'MaxValidVolts', cfg.hybrid.maxValidVolts);
        ldrActive(k) = stLdr.active;
        if stLdr.active
            tAz = min(max(tAz + trimAz, cfg.tracker.azimuth.minAngle), ...
                cfg.tracker.azimuth.maxAngle);
            tTilt = min(max(tTilt + trimEl, cfg.tracker.elevation.minAngle), ...
                cfg.tracker.elevation.maxAngle);
        end
    end

    targetAz(k) = tAz;
    targetTilt(k) = tTilt;
    modes(k) = cmd.mode;
    motorsEnabled(k) = cmd.motorsEnabled;

    if cmd.motorsEnabled
        measAz = tAz;
        measTilt = tTilt;
    end
end

% Unwrap the azimuth trajectory along the shortest angular path so crossing
% north (0/360 deg near equatorial equinox noon) does not create a synthetic
% 360 deg step into the linear reduced-order Simulink plant, and rate-limit
% large mode transitions (sunrise/sunset/wind-stow) to the plant slew envelope.
tSec = seconds(time - time(1));
targetAzCont = localUnwrapShortestPath(targetAz);
targetAzRef = localRateLimitTrajectory(targetAzCont, tSec, 0.18);
targetTiltRef = localRateLimitTrajectory(targetTilt, tSec, 0.15);

% Execute the Simulink model (solar_tracker.slx) with the mode-commanded targets.
if bdIsLoaded(modelName)
    close_system(modelName, 0);
end
load_system(modelFile);
cleaner = onCleanup(@() localCloseModel(modelName));

mws = get_param(modelName, 'ModelWorkspace');
assignin(mws, 'targetAzimuthInput', timeseries(targetAzRef, tSec));
assignin(mws, 'targetTiltInput', timeseries(targetTiltRef, tSec));
set_param(modelName, ...
    'StopTime', num2str(tSec(end)), ...
    'SaveOutput', 'on', 'OutputSaveName', 'yout', 'SaveFormat', 'Dataset');

simOut = sim(modelName, 'ReturnWorkspaceOutputs', 'on');
set_param(modelName, 'Dirty', 'off');
clear cleaner;

yout = simOut.get('yout');
azSig = yout.getElement(1).Values;
tiltSig = yout.getElement(2).Values;
azErrSig = yout.getElement(3).Values;
tiltErrSig = yout.getElement(4).Values;

simAz5 = mod(interp1(azSig.Time, azSig.Data, tSec, 'linear'), 360);
simTilt5 = interp1(tiltSig.Time, tiltSig.Data, tSec, 'linear');

% Daytime tracking RMSE (excluding brief sunrise/sunset stow transitions).
sunElDense = interp1(tSec, sunEl, azErrSig.Time, 'linear');
dayDense = sunElDense > 5.0;
dayAzRmse = sqrt(mean(azErrSig.Data(dayDense) .^ 2));
dayTiltRmse = sqrt(mean(tiltErrSig.Data(dayDense) .^ 2));

% Compute PV, actuator, and net energy using the simulated panel angles.
poa = plane_of_array_irradiance(sunAz, sunEl, simAz5, simTilt5, irr);
pvPower_kW = poa * cfg.energy.panelArea * cfg.energy.pvEfficiency * ...
    cfg.energy.systemLossFactor;
pvPower_kW(sunEl <= 0) = 0;

actParams = localBuildActuatorParams(cfg);
actPower_W = tracker_actuator_energy(time, simAz5, simTilt5, actParams);
% When motors are explicitly disabled (e.g., CLOUD_HOLD/DEADBAND_HOLD), no active slew power.
eMetrics = energy_metrics(time, pvPower_kW, actPower_W);

out.simOk = all(isfinite(azSig.Data)) && all(isfinite(tiltSig.Data));
out.targetAz = targetAz;
out.targetTilt = targetTilt;
out.simAz = simAz5;
out.simTilt = simTilt5;
out.modes = modes;
out.motorsEnabled = motorsEnabled;
out.ldrActive = ldrActive;
out.dayAzRmse = dayAzRmse;
out.dayTiltRmse = dayTiltRmse;
out.pvEnergy_kWh = eMetrics.pvEnergy_kWh;
out.actuatorEnergy_kWh = eMetrics.actuatorEnergy_kWh;
out.netEnergy_kWh = eMetrics.netEnergy_kWh;
out.pvPower_kW = pvPower_kW;
end

function out = localRunSupervisorOnly(cfg, sun, cloudProfile, windProfile)
n = numel(sun);
state = [];
targetAz = zeros(n, 1);
targetTilt = zeros(n, 1);
modes = strings(n, 1);
measAz = cfg.tracker.azimuth.stowAngle;
measTilt = cfg.tracker.elevation.stowAngle;

for k = 1:n
    sunPt = struct('azimuth', sun(k).azimuth, 'elevation', sun(k).elevation);
    measPt = struct('azimuth', measAz, 'tilt', measTilt);
    [cmd, state] = tracker_mode_logic(state, sunPt, measPt, ...
        'DeadbandAzimuth', cfg.tracker.azimuth.deadband, ...
        'DeadbandTilt', cfg.tracker.elevation.deadband, ...
        'MinAzimuth', cfg.tracker.azimuth.minAngle, ...
        'MaxAzimuth', cfg.tracker.azimuth.maxAngle, ...
        'MinTilt', cfg.tracker.elevation.minAngle, ...
        'MaxTilt', cfg.tracker.elevation.maxAngle, ...
        'StowAzimuth', cfg.tracker.azimuth.stowAngle, ...
        'StowTilt', cfg.tracker.elevation.stowAngle, ...
        'CloudCover', cloudProfile(k), ...
        'CloudCoverThreshold', cfg.weather.cloudHoldThreshold, ...
        'WindSpeed', windProfile(k), ...
        'WindSpeedThreshold', cfg.hybrid.windStowThreshold, ...
        'WindSpeedResume', cfg.hybrid.windResumeThreshold);
    targetAz(k) = cmd.targetAzimuth;
    targetTilt(k) = cmd.targetTilt;
    modes(k) = cmd.mode;
    if cmd.motorsEnabled
        measAz = cmd.targetAzimuth;
        measTilt = cmd.targetTilt;
    end
end
out.targetAz = targetAz;
out.targetTilt = targetTilt;
out.modes = modes;
end

function sc07 = localRunFaultScenario(cfg)
% Part A: Optical LDR fault (short-circuit & open-circuit) -> graceful astro fallback.
[trAz1, trEl1, st1] = hybrid_ldr_trim(0.0, 2.5, 2.5, 2.5, 0.85);
[trAz2, trEl2, st2] = hybrid_ldr_trim(2.5, 2.5, 5.0, 2.5, 0.85);
ldrFallbackOk = st1.sensorFault && ~st1.active && trAz1 == 0 && trEl1 == 0 && ...
    st1.modeLabel == "ASTRO_FALLBACK_SENSOR_FAULT" && ...
    st2.sensorFault && ~st2.active && trAz2 == 0 && trEl2 == 0;

% Part B: 60-second closed-loop actuator stall detection, FAULT_SAFE latch, and reset.
t = (0:1:60)';
n = numel(t);
sunPt = struct('azimuth', 110, 'elevation', 45);
azMeas = 80.0;
tiltMeas = 35.0;

modeState = [];
faultState = [];

modes = strings(n, 1);
faultCodes = strings(n, 1);
motorsEn = false(n, 1);
appliedV = zeros(n, 1);
azTrace = zeros(n, 1);
ldrFaultTrace = false(n, 1);

detectedCode = "NONE";
stallDetectedOk = false;
safeStateZeroDriveOk = true;
latchedAfterClearOk = false;
resetRecoveryOk = false;

for k = 1:n
    tk = t(k);
    % Inject LDR open-circuit between t = 8..14 s (non-critical fallback).
    if tk >= 8 && tk <= 14
        vLdr = [5.0, 2.5, 2.5, 2.5];
    else
        vLdr = [2.52, 2.48, 2.53, 2.47];
    end

    % Compute optical trim (falls back to 0 during LDR fault).
    [trimAz, ~, ~] = hybrid_ldr_trim(vLdr(1), vLdr(2), vLdr(3), vLdr(4), 0.85);

    % Nominal or stalled motor response.
    isStallInjected = (tk >= 20 && tk <= 34);
    isResetCmd = (tk == 45);

    if k == 1
        prevMotors = true;
    else
        prevMotors = motorsEn(k - 1);
    end

    if ~prevMotors
        vAz = 0.0;
        iAz = 0.0;
        azRate = 0.0;
    elseif isStallInjected
        % Mechanical jam: controller applies 18 V, axis cannot move.
        vAz = 18.0;
        iAz = 4.9;
        azRate = 0.0;
    else
        errAz = (sunPt.azimuth + trimAz) - azMeas;
        vAz = min(max(1.2 * errAz, -24), 24);
        iAz = min(abs(vAz) / 4.8, 5.0);
        azRate = min(max(0.5 * errAz, -2.0), 2.0);
        azMeas = azMeas + azRate;
    end

    tel = struct( ...
        'azimuth', azMeas, ...
        'tilt', tiltMeas, ...
        'azimuthCurrent', iAz, ...
        'tiltCurrent', 0.8, ...
        'azimuthVoltage', vAz, ...
        'tiltVoltage', 1.2, ...
        'azimuthRate', azRate, ...
        'tiltRate', 0.1, ...
        'ldrVoltages', vLdr, ...
        'dt', 1.0);

    [flt, faultState] = detect_tracker_fault(faultState, tel, ...
        'CurrentLimit', cfg.actuator.azimuth.currentLimit, ...
        'StallVoltageThreshold', 10.0, ...
        'StallRateThreshold', 0.05, ...
        'StallDuration', 5.0, ...
        'Reset', isResetCmd);

    [cmd, modeState] = tracker_mode_logic(modeState, sunPt, ...
        struct('azimuth', azMeas, 'tilt', tiltMeas), ...
        'Fault', flt.detected, ...
        'ResetFault', isResetCmd);

    modes(k) = cmd.mode;
    faultCodes(k) = flt.code;
    motorsEn(k) = cmd.motorsEnabled;
    ldrFaultTrace(k) = flt.ldrFault;
    azTrace(k) = azMeas;
    if cmd.motorsEnabled
        appliedV(k) = vAz;
    else
        appliedV(k) = 0.0;
    end

    if flt.detected && detectedCode == "NONE"
        detectedCode = flt.code;
        stallDetectedOk = (cmd.mode == "FAULT_SAFE");
    end
    if cmd.mode == "FAULT_SAFE" && (cmd.motorsEnabled || appliedV(k) ~= 0)
        safeStateZeroDriveOk = false;
    end
    if tk == 40
        % Fault cleared at t = 35 s, reset not yet issued -> must stay latched.
        latchedAfterClearOk = (cmd.mode == "FAULT_SAFE") && cmd.faultLatched;
    end
    if tk == 46
        % After explicit reset at t = 45 s -> must resume DAY_TRACK.
        resetRecoveryOk = (cmd.mode == "DAY_TRACK") && ~cmd.faultLatched && cmd.motorsEnabled;
    end
end

sc07.time = t;
sc07.modes = modes;
sc07.faultCodes = faultCodes;
sc07.motorsEnabled = motorsEn;
sc07.appliedVoltage = appliedV;
sc07.azimuth = azTrace;
sc07.ldrFault = ldrFaultTrace;
sc07.detectedCode = detectedCode;
sc07.ldrFallbackOk = ldrFallbackOk;
sc07.stallDetectedOk = stallDetectedOk;
sc07.safeStateZeroDriveOk = safeStateZeroDriveOk;
sc07.latchedAfterClearOk = latchedAfterClearOk;
sc07.resetRecoveryOk = resetRecoveryOk;
end

function count = localCountNightTransitions(modeSeq)
isNight = (modeSeq == "NIGHT_STOW");
count = nnz(diff(isNight) ~= 0);
end

function azCont = localUnwrapShortestPath(azDeg)
% Convert circular [0, 360) azimuth into a continuous shortest-path angle.
azCont = zeros(size(azDeg));
azCont(1) = azDeg(1);
for k = 2:numel(azDeg)
    delta = mod(azDeg(k) - azDeg(k - 1) + 180, 360) - 180;
    azCont(k) = azCont(k - 1) + delta;
end
end

function y = localRateLimitTrajectory(x, tSec, maxRateDegPerSec)
% Rate-limit large step transitions so the reduced-order baseline plant stays
% inside its linear voltage-saturation envelope.
y = zeros(size(x));
y(1) = x(1);
for k = 2:numel(x)
    maxDelta = maxRateDegPerSec * (tSec(k) - tSec(k - 1));
    delta = min(max(x(k) - y(k - 1), -maxDelta), maxDelta);
    y(k) = y(k - 1) + delta;
end
end

function row = localRow(id, name, detail, criterion, pass)
row = table(string(id), string(name), string(detail), string(criterion), logical(pass), ...
    'VariableNames', {'ScenarioId', 'Scenario', 'Detail', 'Criterion', 'Pass'});
end

function params = localBuildActuatorParams(cfg)
params.azimuth.gearRatio = cfg.tracker.azimuth.gearRatio;
params.azimuth.gearEfficiency = cfg.tracker.azimuth.gearEfficiency;
params.azimuth.staticFriction = cfg.actuator.azimuth.staticFriction;
params.azimuth.torqueConstant = cfg.actuator.azimuth.torqueConstant;
params.azimuth.backEmfConstant = cfg.actuator.azimuth.backEmfConstant;
params.azimuth.armatureResistance = cfg.actuator.azimuth.armatureResistance;
params.azimuth.ratedVoltage = cfg.actuator.azimuth.ratedVoltage;
params.azimuth.currentLimit = cfg.actuator.azimuth.currentLimit;
params.azimuth.disturbanceTorque = cfg.tracker.windMeanTorque;

params.elevation.gearRatio = cfg.tracker.elevation.gearRatio;
params.elevation.gearEfficiency = cfg.tracker.elevation.gearEfficiency;
params.elevation.staticFriction = cfg.actuator.elevation.staticFriction;
params.elevation.torqueConstant = cfg.actuator.elevation.torqueConstant;
params.elevation.backEmfConstant = cfg.actuator.elevation.backEmfConstant;
params.elevation.armatureResistance = cfg.actuator.elevation.armatureResistance;
params.elevation.ratedVoltage = cfg.actuator.elevation.ratedVoltage;
params.elevation.currentLimit = cfg.actuator.elevation.currentLimit;
params.elevation.gravityTorqueAmplitude = cfg.tracker.panel.mass * 9.81 * ...
    cfg.tracker.panel.centerOfMassOffset;
end

function localCloseModel(modelName)
if bdIsLoaded(modelName)
    close_system(modelName, 0);
end
end

function fig = localPlotOperatingScenarios(details, showPlots)
if nargin < 2, showPlots = false; end
if showPlots, vis = 'on'; else, vis = 'off'; end
fig = figure('Name', 'Operating Scenarios (SC-01 to SC-06)', 'Color', 'w', ...
    'Visible', vis, 'Position', [100 100 1100 720]);
try %#ok<TRYNC>
    theme(fig, 'light');
end
tiledlayout(fig, 2, 2, 'Padding', 'compact', 'TileSpacing', 'compact');

% Tile 1: Clear vs Partly Cloudy vs Rainy panel tilt response
nexttile;
plot(details.hours5, details.sc01.simTilt, 'LineWidth', 1.5); hold on;
plot(details.hours5, details.sc02.simTilt, '--', 'LineWidth', 1.3);
plot(details.hours5, details.sc03.simTilt, ':', 'LineWidth', 1.6);
grid on; xlim([0 24]); ylim([-5 90]);
xlabel('Local time (h)'); ylabel('Panel tilt (deg)');
title('SC-01 / SC-02 / SC-03: Weather scenarios');
legend('Clear sky', 'Partly cloudy (CLOUD\_HOLD)', 'Rain / overcast', ...
    'Location', 'northeast');

% Tile 2: SC-06 High wind gust and WIND_STOW tilt flattening
nexttile;
yyaxis left;
plot(details.hours5, details.sc06.simTilt, 'LineWidth', 1.5);
ylabel('Panel tilt (deg)'); ylim([-5 90]);
yyaxis right;
plot(details.hours5, details.windGust, '--', 'LineWidth', 1.3); hold on;
yline(15, ':r', 'Stow 15 m/s');
yline(12, ':k', 'Resume 12 m/s');
ylabel('Wind speed (m/s)'); ylim([0 22]);
grid on; xlim([5 19]);
xlabel('Local time (h)');
title('SC-06: High wind gust & WIND\_STOW hysteresis');

% Tile 3: SC-04 Sunrise / Sunset mode transitions (1-min resolution)
nexttile;
modeNum = double(details.sc04.modes == "DAY_TRACK") + ...
    0.5 * double(details.sc04.modes == "DEADBAND_HOLD");
stairs(details.hours1, modeNum, 'LineWidth', 1.5);
grid on; xlim([4.5 19.5]); ylim([-0.15 1.2]);
yticks([0 0.5 1]); yticklabels({'NIGHT\_STOW', 'DEADBAND', 'DAY\_TRACK'});
xlabel('Local time (h)');
title('SC-04 / SC-05: Sunrise, sunset & night stow (1-min)');

% Tile 4: Daily PV vs Net energy across scenarios
nexttile;
labels = {'Fixed 8°', 'SC-01 Clear', 'SC-02 Cloudy', 'SC-03 Rain', 'SC-06 Wind'};
pvVals = [details.fixedClearNetEnergy_kWh, details.sc01.pvEnergy_kWh, ...
    details.sc02.pvEnergy_kWh, details.sc03.pvEnergy_kWh, details.sc06.pvEnergy_kWh];
netVals = [details.fixedClearNetEnergy_kWh, details.sc01.netEnergy_kWh, ...
    details.sc02.netEnergy_kWh, details.sc03.netEnergy_kWh, details.sc06.netEnergy_kWh];
bar([pvVals; netVals]');
set(gca, 'XTickLabel', labels, 'XTickLabelRotation', 15);
ylabel('Daily energy (kWh)'); grid on;
legend('PV captured', 'Net (PV - actuator)', 'Location', 'northeast');
title('Energy impact across operating scenarios');
end

function fig = localPlotFaultResponse(sc07, showPlots)
if nargin < 2, showPlots = false; end
if showPlots, vis = 'on'; else, vis = 'off'; end
fig = figure('Name', 'Fault Response (SC-07)', 'Color', 'w', ...
    'Visible', vis, 'Position', [120 120 980 680]);
try %#ok<TRYNC>
    theme(fig, 'light');
end
tiledlayout(fig, 3, 1, 'Padding', 'compact', 'TileSpacing', 'compact');

nexttile;
plot(sc07.time, sc07.azimuth, 'LineWidth', 1.5); hold on;
xline(8, '--b', 'LDR fault');
xline(20, '--r', 'Stall injected');
xline(35, '--k', 'Fault cleared');
xline(45, '--g', 'Reset issued');
grid on; ylabel('Azimuth (deg)');
title('SC-07: Fault detection, FAULT\_SAFE latching, and recovery');

nexttile;
modeIdx = zeros(size(sc07.modes));
modeIdx(sc07.modes == "DAY_TRACK") = 1;
modeIdx(sc07.modes == "FAULT_SAFE") = 2;
stairs(sc07.time, modeIdx, 'LineWidth', 1.6); hold on;
stairs(sc07.time, double(sc07.ldrFault) * 0.5, '--', 'LineWidth', 1.2);
grid on; ylim([-0.2 2.4]);
yticks([0 0.5 1 2]); yticklabels({'HOLD', 'LDR fallback', 'DAY\_TRACK', 'FAULT\_SAFE'});
ylabel('Supervisory state');

nexttile;
stairs(sc07.time, sc07.appliedVoltage, 'LineWidth', 1.5); hold on;
stairs(sc07.time, double(sc07.motorsEnabled) * 20, ':', 'LineWidth', 1.4);
grid on; xlabel('Time (s)'); ylabel('Voltage (V) / Enable');
legend('Applied motor voltage (V)', 'Motors enabled (20 = ON)', 'Location', 'northeast');
end
