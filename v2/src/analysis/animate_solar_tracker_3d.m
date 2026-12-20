function fig = animate_solar_tracker_3d(options)
% ANIMATE_SOLAR_TRACKER_3D  Interactive 3D animation of the dual-axis tracker.
%
%   FIG = ANIMATE_SOLAR_TRACKER_3D() opens an interactive 3D visualization of
%   the dual-axis azimuth-elevation solar tracker at Malang, Indonesia using
%   the project's NOAA/Meeus solar position, supervisory mode logic, clear-sky
%   irradiance, and quasi-static actuator energy models.
%
%   The window shows:
%     - Left panel  : 3D pedestal, rotating azimuth yoke, 1.0 m x 1.6 m PV
%                     panel with solar-cell grid, panel normal arrow, ENU
%                     compass, sky sun arc, glowing sun, sunbeam ray, and
%                     high-wind arrows during WIND_STOW.
%     - Right panels: Live synchronized Azimuth/Tilt response, PV Power
%                     (Dual-Axis vs Fixed 8 deg) with Net Energy Gain, and
%                     Angle of Incidence (AOI).
%     - Bottom bar  : Play/Pause button, 24 h time scrubber slider, scenario
%                     selector (Clear, Partly Cloudy, High Wind, Solstices),
%                     and playback speed selector.
%
%   ANIMATE_SOLAR_TRACKER_3D(Name, Value) configures:
%       Scenario       "clear" (default), "cloudy", "wind", "solstice_jun",
%                      or "solstice_dec"
%       AutoPlay       start animating immediately (default true)
%       Visible        show figure window (default true)
%       SnapshotHour   if finite, jump directly to this local hour (0..24)
%       SaveSnapshot   optional PNG file path to export the rendered frame
%       ExportGif      optional animated GIF file path (exports 24 h loop)
%
%   Uses only core MATLAB graphics (no Simscape Multibody required), so it
%   runs cleanly on MATLAB R2025b, R2026a, and R2026b.
%
%   Example:
%       animate_solar_tracker_3d
%       animate_solar_tracker_3d('Scenario', 'wind')
%       animate_solar_tracker_3d('SnapshotHour', 9.5, ...
%           'SaveSnapshot', 'results/figures/tracker_3d_preview.png', ...
%           'AutoPlay', false, 'Visible', false)
%
%   See also SOLAR_POSITION, TRACKER_MODE_LOGIC, RUN_OPERATING_SCENARIOS.

% AI-assisted: 3D kinematics, interactive UI controls, and telemetry HUD
% drafted with Antigravity.

arguments
    options.Scenario (1, 1) string ...
        {mustBeMember(options.Scenario, ...
        ["clear", "cloudy", "wind", "solstice_jun", "solstice_dec"])} = "clear"
    options.AutoPlay (1, 1) logical = true
    options.Visible (1, 1) logical = true
    options.SnapshotHour (1, 1) double = NaN
    options.SaveSnapshot (1, 1) string = ""
    options.ExportGif (1, 1) string = ""
end

projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(projectRoot, 'src')));
cfg = project_config();

%% Compute initial scenario dataset
data = localComputeScenarioData(cfg, options.Scenario);

%% Build main figure window (crisp light theme)
if options.Visible
    visStr = 'on';
else
    visStr = 'off';
end
fig = figure('Name', 'Dual-Axis Solar Tracker — 3D Interactive Simulation', ...
    'Color', 'w', 'Visible', visStr, 'NumberTitle', 'off', ...
    'Position', [60 60 1380 780]);
try %#ok<TRYNC>
    theme(fig, 'light');
end

%% Axes layout: left 3D viewport + right 3 telemetry subplots
ax3d = axes(fig, 'Position', [0.055 0.13 0.535 0.80]);
axAng = axes(fig, 'Position', [0.645 0.70 0.325 0.22]);
axPwr = axes(fig, 'Position', [0.645 0.42 0.325 0.22]);
axAoi = axes(fig, 'Position', [0.645 0.14 0.325 0.22]);

%% Setup 3D scene
hold(ax3d, 'on');
axis(ax3d, 'equal');
grid(ax3d, 'on');
xlim(ax3d, [-3.3 3.3]);
ylim(ax3d, [-3.3 3.3]);
zlim(ax3d, [0 4.15]);
view(ax3d, 142, 24);
xlabel(ax3d, 'East (+X, m)');
ylabel(ax3d, 'North (+Y, m)');
zlabel(ax3d, 'Up (+Z, m)');
set(ax3d, 'Box', 'on', 'Color', [0.95 0.98 1.0]);

% Ground pad & ENU compass ring
localDrawGroundAndCompass(ax3d);

% Static concrete base, vertical steel pedestal, and azimuth slew housing
pivotZ = 1.45;
localDrawBox(ax3d, [0 0 0.08], [0.85 0.85 0.16], eye(3), [0.62 0.64 0.66], 1.0);
localDrawCylinder(ax3d, [0 0 0.16], 0.11, 0.90, [0.40 0.44 0.48]);
localDrawCylinder(ax3d, [0 0 1.02], 0.19, 0.16, [0.22 0.26 0.32]);

% Sky arc & sun graphics handles
hSkyArc = plot3(ax3d, NaN, NaN, NaN, '--', 'Color', [0.92 0.58 0.10], 'LineWidth', 1.6);
[sx, sy, sz] = sphere(20);
hSun = surf(ax3d, sx * 0.22, sy * 0.22, sz * 0.22, ...
    'FaceColor', [1.0 0.82 0.12], 'EdgeColor', 'none', 'FaceLighting', 'none');
hSunRay = plot3(ax3d, [0 0], [0 0], [pivotZ pivotZ], '-', ...
    'Color', [1.0 0.72 0.05], 'LineWidth', 2.4);

% Wind gust arrows (shown only when windSpeed >= threshold or strong wind)
hWindArrows = gobjects(3, 1);
for k = 1:3
    yOff = (k - 2) * 0.85;
    hWindArrows(k) = quiver3(ax3d, -2.6, yOff, 1.85, 1.3, 0, 0, 0, ...
        'Color', [0.05 0.58 0.86], 'LineWidth', 2.4, 'MaxHeadSize', 0.45, ...
        'Visible', 'off');
end

% Dynamic rotating parts: Azimuth U-yoke + Tilting PV panel + Cell grid + Normal arrow
hYoke = localCreateYokeHandles(ax3d);
hPanel = localCreatePanelHandles(ax3d);
hNormal = quiver3(ax3d, 0, 0, pivotZ, 0, 0, 1, 0, ...
    'Color', [0.08 0.65 0.28], 'LineWidth', 2.4, 'MaxHeadSize', 0.35);

% Soft directional lighting for realistic 3D shading
light(ax3d, 'Position', [4 -4 6], 'Style', 'infinite');
light(ax3d, 'Position', [-4 4 3], 'Style', 'infinite', 'Color', [0.45 0.48 0.55]);
lighting(ax3d, 'gouraud');

% HUD title & figure-anchored telemetry overlay (below title, never overlaps plots)
hTitle3d = title(ax3d, '', 'FontSize', 12, 'FontWeight', 'bold');
hHudText = annotation(fig, 'textbox', [0.055 0.675 0.215 0.195], ...
    'String', '', 'FontSize', 8.5, 'FontName', 'Consolas', ...
    'VerticalAlignment', 'top', 'HorizontalAlignment', 'left', ...
    'BackgroundColor', [1 1 1], 'FaceAlpha', 0.90, ...
    'EdgeColor', [0.72 0.76 0.82], 'Margin', 5, 'FitBoxToText', 'on');

%% Setup right-side telemetry plots
hPlots = localSetupTelemetryPlots(axAng, axPwr, axAoi, data);

%% Application state stored in figure UserData
state.cfg = cfg;
state.data = data;
state.pivotZ = pivotZ;
state.sunSphere = struct('x', sx * 0.22, 'y', sy * 0.22, 'z', sz * 0.22);
state.idx = 1;
state.playing = options.AutoPlay && isnan(options.SnapshotHour) && options.ExportGif == "";
state.speedStep = 1;
state.ax3d = ax3d;
state.axAng = axAng;
state.axPwr = axPwr;
state.axAoi = axAoi;
state.hSkyArc = hSkyArc;
state.hSun = hSun;
state.hSunRay = hSunRay;
state.hWindArrows = hWindArrows;
state.hYoke = hYoke;
state.hPanel = hPanel;
state.hNormal = hNormal;
state.hTitle3d = hTitle3d;
state.hHudText = hHudText;
state.hPlots = hPlots;

%% Interactive bottom control bar
scenarioLabels = { ...
    'Clear Sky (Equinox 2026-03-21)', ...
    'Partly Cloudy (CLOUD_HOLD)', ...
    'High Wind Gust 18 m/s (WIND_STOW)', ...
    'June Solstice (2026-06-21)', ...
    'December Solstice (2026-12-21)'};
scenarioKeys = ["clear", "cloudy", "wind", "solstice_jun", "solstice_dec"];
initScenIdx = find(scenarioKeys == options.Scenario, 1);

hPlayBtn = uicontrol(fig, 'Style', 'pushbutton', ...
    'Units', 'normalized', 'Position', [0.03 0.025 0.085 0.05], ...
    'String', 'Pause', 'FontWeight', 'bold', 'FontSize', 10);

uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.125 0.032 0.055 0.032], 'String', 'Time:', ...
    'BackgroundColor', 'w', 'HorizontalAlignment', 'right', 'FontWeight', 'bold');

hSlider = uicontrol(fig, 'Style', 'slider', ...
    'Units', 'normalized', 'Position', [0.185 0.030 0.34 0.038], ...
    'Min', 1, 'Max', numel(data.hours), 'Value', 1, ...
    'SliderStep', [1 / max(numel(data.hours) - 1, 1), 12 / max(numel(data.hours) - 1, 1)]);

hTimeLabel = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.53 0.032 0.065 0.032], 'String', '00:00', ...
    'BackgroundColor', 'w', 'FontName', 'Consolas', 'FontWeight', 'bold', 'FontSize', 10);

uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.61 0.032 0.065 0.032], 'String', 'Scenario:', ...
    'BackgroundColor', 'w', 'HorizontalAlignment', 'right', 'FontWeight', 'bold');

hScenDrop = uicontrol(fig, 'Style', 'popupmenu', ...
    'Units', 'normalized', 'Position', [0.68 0.030 0.19 0.04], ...
    'String', scenarioLabels, 'Value', initScenIdx, 'FontSize', 9.5);

uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.875 0.032 0.045 0.032], 'String', 'Speed:', ...
    'BackgroundColor', 'w', 'HorizontalAlignment', 'right', 'FontWeight', 'bold');

hSpeedDrop = uicontrol(fig, 'Style', 'popupmenu', ...
    'Units', 'normalized', 'Position', [0.925 0.030 0.05 0.04], ...
    'String', {'1x', '2x', '4x'}, 'Value', 1, 'FontSize', 9.5);

state.hPlayBtn = hPlayBtn;
state.hSlider = hSlider;
state.hTimeLabel = hTimeLabel;
state.hScenDrop = hScenDrop;
state.hSpeedDrop = hSpeedDrop;
state.scenarioKeys = scenarioKeys;
state.timer = [];

% Start at sunrise (~05:30) for immediate visual action during interactive play,
% or at requested SnapshotHour.
if isfinite(options.SnapshotHour)
    [~, startIdx] = min(abs(data.hours - options.SnapshotHour));
else
    [~, startIdx] = min(abs(data.hours - 5.5));
end
state.idx = startIdx;
if ~state.playing
    set(hPlayBtn, 'String', 'Play');
end
set(fig, 'UserData', state);

% Render initial frame
localRefreshSkyArc(fig);
localRenderFrame(fig, startIdx);

% Wire interactive callbacks
set(hPlayBtn, 'Callback', @(~, ~) localTogglePlay(fig));
set(hSlider, 'Callback', @(src, ~) localSliderChanged(fig, src));
set(hScenDrop, 'Callback', @(src, ~) localScenarioChanged(fig, src));
set(hSpeedDrop, 'Callback', @(src, ~) localSpeedChanged(fig, src));
set(fig, 'CloseRequestFcn', @(~, ~) localCloseFigure(fig));

% Enable smooth 3D mouse rotation on the 3D axes
if options.Visible
    rotate3d(ax3d, 'on');
end

%% Optional PNG snapshot export
if strlength(options.SaveSnapshot) > 0
    outDir = fileparts(char(options.SaveSnapshot));
    if ~isempty(outDir) && ~isfolder(outDir)
        mkdir(outDir);
    end
    drawnow;
    exportgraphics(fig, char(options.SaveSnapshot), 'Resolution', 150);
    fprintf('3D snapshot written : %s\n', options.SaveSnapshot);
end

%% Optional animated GIF export (full daylight cycle)
if strlength(options.ExportGif) > 0
    localExportGif(fig, char(options.ExportGif));
end

%% Start animation timer for live interactive playback
if options.Visible
    tmr = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.06, ...
        'TimerFcn', @(~, ~) localTimerStep(fig));
    st = get(fig, 'UserData');
    st.timer = tmr;
    set(fig, 'UserData', st);
    if st.playing
        start(tmr);
    end
end
end

% =========================================================================
% Simulation & physics data generator
% =========================================================================

function data = localComputeScenarioData(cfg, scenarioKey)
sampleMin = 5;
switch scenarioKey
    case "solstice_jun"
        dateStart = datetime(2026, 6, 21, 0, 0, 0);
        scenTitle = "June Solstice — Clear Sky";
    case "solstice_dec"
        dateStart = datetime(2026, 12, 21, 0, 0, 0);
        scenTitle = "December Solstice — Clear Sky";
    case "cloudy"
        dateStart = datetime(2026, 3, 21, 0, 0, 0);
        scenTitle = "Equinox — Partly Cloudy (CLOUD\_HOLD)";
    case "wind"
        dateStart = datetime(2026, 3, 21, 0, 0, 0);
        scenTitle = "Equinox — High Wind Gust 18 m/s (WIND\_STOW)";
    otherwise
        dateStart = datetime(2026, 3, 21, 0, 0, 0);
        scenTitle = "Equinox — Clear Sky (Malang)";
end

time = dateStart + minutes(0:sampleMin:24 * 60);
time = time(:);
n = numel(time);
hoursVec = seconds(time - time(1)) / 3600;

sun = solar_position(time, cfg.site.latitude, cfg.site.longitude, cfg.site.timeZone);
sunAz = [sun.azimuth]';
sunEl = [sun.elevation]';

% Weather & wind profiles
cloud = zeros(n, 1);
wind = 4.0 * ones(n, 1);
if scenarioKey == "cloudy"
    cloud(:) = 0.25;
    cloud(hoursVec >= 9.5 & hoursVec <= 10.75) = 0.85;
    cloud(hoursVec >= 13.75 & hoursVec <= 15.0) = 0.85;
elseif scenarioKey == "wind"
    wind(:) = 5.0;
    wind(hoursVec >= 11.0 & hoursVec <= 12.5) = 18.0;
    wind(hoursVec > 12.5 & hoursVec <= 13.0) = 13.5;
    wind(hoursVec > 13.0) = 7.0;
end

% Cloud-attenuated irradiance
irrClear = clear_sky_irradiance(sunEl);
beamAtten = max(0, 1 - 0.85 * cloud) .^ 1.5;
diffScale = 1 + 0.5 * cloud .* (1 - 0.5 * cloud);
irr.dni = irrClear.dni .* beamAtten;
irr.dhi = irrClear.dhi .* diffScale;
irr.ghi = irr.dni .* max(sind(sunEl), 0) + irr.dhi;

% Step supervisory mode logic + hybrid optical LDR trim
modeState = [];
panelAz = zeros(n, 1);
panelTilt = zeros(n, 1);
modes = strings(n, 1);
ldrActive = false(n, 1);

curAz = cfg.tracker.azimuth.stowAngle;
curTilt = cfg.tracker.elevation.stowAngle;

for k = 1:n
    sunPt = struct('azimuth', sunAz(k), 'elevation', sunEl(k));
    measPt = struct('azimuth', curAz, 'tilt', curTilt);
    [cmd, modeState] = tracker_mode_logic(modeState, sunPt, measPt, ...
        'DeadbandAzimuth', cfg.tracker.azimuth.deadband, ...
        'DeadbandTilt', cfg.tracker.elevation.deadband, ...
        'MinAzimuth', cfg.tracker.azimuth.minAngle, ...
        'MaxAzimuth', cfg.tracker.azimuth.maxAngle, ...
        'MinTilt', cfg.tracker.elevation.minAngle, ...
        'MaxTilt', cfg.tracker.elevation.maxAngle, ...
        'StowAzimuth', cfg.tracker.azimuth.stowAngle, ...
        'StowTilt', cfg.tracker.elevation.stowAngle, ...
        'CloudCover', cloud(k), ...
        'CloudCoverThreshold', cfg.weather.cloudHoldThreshold, ...
        'WindSpeed', wind(k), ...
        'WindSpeedThreshold', cfg.hybrid.windStowThreshold, ...
        'WindSpeedResume', cfg.hybrid.windResumeThreshold);

    tAz = cmd.targetAzimuth;
    tTilt = cmd.targetTilt;
    if cmd.mode == "DAY_TRACK"
        irrPt = struct('dni', irr.dni(k), 'dhi', irr.dhi(k), 'ghi', irr.ghi(k));
        poaPt = plane_of_array_irradiance(sunAz(k), sunEl(k), tAz, tTilt, irrPt);
        [~, ~, stLdr] = hybrid_ldr_trim(2.5, 2.5, 2.5, 2.5, poaPt, ...
            'MinIrradianceKw', cfg.hybrid.minIrradianceKw);
        ldrActive(k) = stLdr.active;
    end

    % Smooth mechanical transition (matches physical slew)
    if cmd.motorsEnabled
        dAz = mod(tAz - curAz + 180, 360) - 180;
        curAz = mod(curAz + min(max(dAz, -45), 45), 360);
        curTilt = curTilt + min(max(tTilt - curTilt, -35), 35);
    end

    panelAz(k) = curAz;
    panelTilt(k) = curTilt;
    modes(k) = cmd.mode;
end

% Irradiance, AOI, PV power, and net energy vs fixed 8 deg panel
poaDual = plane_of_array_irradiance(sunAz, sunEl, panelAz, panelTilt, irr);
poaFixed = plane_of_array_irradiance(sunAz, sunEl, zeros(n, 1), 8 * ones(n, 1), irr);

pvDual_kW = poaDual * cfg.energy.panelArea * cfg.energy.pvEfficiency * cfg.energy.systemLossFactor;
pvFixed_kW = poaFixed * cfg.energy.panelArea * cfg.energy.pvEfficiency * cfg.energy.systemLossFactor;
pvDual_kW(sunEl <= 0) = 0;
pvFixed_kW(sunEl <= 0) = 0;

aoiDual = angle_of_incidence(sunAz, sunEl, panelAz, panelTilt);
aoiFixed = angle_of_incidence(sunAz, sunEl, zeros(n, 1), 8 * ones(n, 1));
aoiDual(sunEl <= 0) = NaN;
aoiFixed(sunEl <= 0) = NaN;

actParams = localActuatorParams(cfg);
actPower_W = tracker_actuator_energy(time, panelAz, panelTilt, actParams);

mDual = energy_metrics(time, pvDual_kW, actPower_W);
mFixed = energy_metrics(time, pvFixed_kW, zeros(n, 1));

data.scenarioKey = scenarioKey;
data.title = scenTitle;
data.dateStr = string(dateStart, 'yyyy-MM-dd');
data.time = time;
data.hours = hoursVec;
data.sunAz = sunAz;
data.sunEl = sunEl;
data.sunVec = solar_vector(sunAz, sunEl);
data.panelAz = panelAz;
data.panelTilt = panelTilt;
data.modes = modes;
data.cloud = cloud;
data.wind = wind;
data.ldrActive = ldrActive;
data.pvDual_kW = pvDual_kW;
data.pvFixed_kW = pvFixed_kW;
data.aoiDual = aoiDual;
data.aoiFixed = aoiFixed;
data.cumDual_kWh = cumtrapz(hoursVec, pvDual_kW);
data.cumFixed_kWh = cumtrapz(hoursVec, pvFixed_kW);
data.netGainPct = 100 * (mDual.netEnergy_kWh / max(mFixed.netEnergy_kWh, 1e-6) - 1);
data.dualNet_kWh = mDual.netEnergy_kWh;
data.fixedNet_kWh = mFixed.netEnergy_kWh;
data.act_kWh = mDual.actuatorEnergy_kWh;
end

function params = localActuatorParams(cfg)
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

% =========================================================================
% 3D Geometry helpers
% =========================================================================

function localDrawGroundAndCompass(ax)
% Ground square
patch(ax, [-3.5 3.5 3.5 -3.5], [-3.5 -3.5 3.5 3.5], [0 0 0 0], ...
    [0.92 0.94 0.90], 'EdgeColor', [0.78 0.80 0.76], 'FaceLighting', 'none');

% Compass ring (r = 2.4 m) and cardinal ticks
theta = linspace(0, 2 * pi, 180);
plot3(ax, 2.4 * cos(theta), 2.4 * sin(theta), 0.01 * ones(size(theta)), ...
    '-', 'Color', [0.45 0.50 0.55], 'LineWidth', 1.2);
plot3(ax, [-2.5 2.5], [0 0], [0.01 0.01], ':', 'Color', [0.6 0.65 0.7]);
plot3(ax, [0 0], [-2.5 2.5], [0.01 0.01], ':', 'Color', [0.6 0.65 0.7]);

text(ax, 0, 2.75, 0.05, 'N (0°)', 'HorizontalAlignment', 'center', ...
    'FontWeight', 'bold', 'Color', [0.75 0.12 0.12], 'FontSize', 10);
text(ax, 2.75, 0, 0.05, 'E (90°)', 'HorizontalAlignment', 'center', ...
    'FontWeight', 'bold', 'Color', [0.15 0.25 0.35], 'FontSize', 10);
text(ax, 0, -2.75, 0.05, 'S (180°)', 'HorizontalAlignment', 'center', ...
    'FontWeight', 'bold', 'Color', [0.15 0.25 0.35], 'FontSize', 10);
text(ax, -2.75, 0, 0.05, 'W (270°)', 'HorizontalAlignment', 'center', ...
    'FontWeight', 'bold', 'Color', [0.15 0.25 0.35], 'FontSize', 10);
end

function h = localDrawBox(ax, center, dims, R, color, alphaVal)
[V, F] = localBoxMesh(dims(1), dims(2), dims(3));
Vw = (R * V')' + center;
h = patch(ax, 'Vertices', Vw, 'Faces', F, 'FaceColor', color, ...
    'EdgeColor', [0.22 0.24 0.28], 'FaceAlpha', alphaVal, 'LineWidth', 0.6);
end

function localDrawCylinder(ax, baseCenter, radius, height, color)
[cx, cy, cz] = cylinder(radius, 24);
surf(ax, cx + baseCenter(1), cy + baseCenter(2), cz * height + baseCenter(3), ...
    'FaceColor', color, 'EdgeColor', 'none');
% Top cap
patch(ax, cx(2, :) + baseCenter(1), cy(2, :) + baseCenter(2), ...
    (baseCenter(3) + height) * ones(1, size(cx, 2)), color, 'EdgeColor', 'none');
end

function [V, F] = localBoxMesh(wx, wy, wz)
hx = wx / 2; hy = wy / 2; hz = wz / 2;
V = [ ...
    -hx -hy -hz;  hx -hy -hz;  hx  hy -hz; -hx  hy -hz; ...
    -hx -hy  hz;  hx -hy  hz;  hx  hy  hz; -hx  hy  hz];
F = [ ...
    1 2 3 4; 5 6 7 8; ...
    1 2 6 5; 2 3 7 6; ...
    3 4 8 7; 4 1 5 8];
end

function hYoke = localCreateYokeHandles(ax)
% U-yoke composed of crossbeam, two vertical arms, and elevation gear shaft.
hYoke.base = localDrawBox(ax, [0 0 1.18], [1.18 0.14 0.08], eye(3), [0.30 0.35 0.42], 1.0);
hYoke.left = localDrawBox(ax, [-0.56 0 1.34], [0.07 0.12 0.34], eye(3), [0.30 0.35 0.42], 1.0);
hYoke.right = localDrawBox(ax, [0.56 0 1.34], [0.07 0.12 0.34], eye(3), [0.30 0.35 0.42], 1.0);
hYoke.shaft = localDrawBox(ax, [0 0 1.45], [1.26 0.06 0.06], eye(3), [0.70 0.72 0.75], 1.0);

hYoke.localBase = localBoxMesh(1.18, 0.14, 0.08);
hYoke.localLeft = localBoxMesh(0.07, 0.12, 0.34);
hYoke.localRight = localBoxMesh(0.07, 0.12, 0.34);
hYoke.localShaft = localBoxMesh(1.26, 0.06, 0.06);
end

function hPanel = localCreatePanelHandles(ax)
% 1.0 m x 1.6 m PV panel inside a 1.06 m x 1.66 m aluminum frame + 4x6 grid.
hPanel.frame = localDrawBox(ax, [0 0 1.45], [1.06 1.66 0.05], eye(3), [0.76 0.79 0.82], 1.0);
hPanel.localFrame = localBoxMesh(1.06, 1.66, 0.05);

% Active photovoltaic cell surface slightly above the frame (+0.028 m)
w = 1.00; h = 1.60;
hPanel.localCells = [-w/2 -h/2 0.028; w/2 -h/2 0.028; w/2 h/2 0.028; -w/2 h/2 0.028];
hPanel.cells = patch(ax, 'Vertices', hPanel.localCells + [0 0 1.45], ...
    'Faces', [1 2 3 4], 'FaceColor', [0.06 0.18 0.44], ...
    'EdgeColor', [0.85 0.88 0.92], 'LineWidth', 1.2, ...
    'SpecularStrength', 0.85, 'DiffuseStrength', 0.6);

% Precompute solar-cell grid segments in panel local coordinates
gx = linspace(-w/2, w/2, 5);
gy = linspace(-h/2, h/2, 7);
pts = zeros(0, 3);
for i = 2:numel(gx)-1
    pts = [pts; gx(i) -h/2 0.031; gx(i) h/2 0.031; NaN NaN NaN]; %#ok<AGROW>
end
for j = 2:numel(gy)-1
    pts = [pts; -w/2 gy(j) 0.031; w/2 gy(j) 0.031; NaN NaN NaN]; %#ok<AGROW>
end
hPanel.localGrid = pts;
hPanel.gridLine = plot3(ax, NaN, NaN, NaN, '-', ...
    'Color', [0.68 0.78 0.92], 'LineWidth', 0.7);
end

function [R_az, R_panel, nVec] = localTrackerRotations(azDeg, tiltDeg)
% ENU frame: X = East, Y = North, Z = Up.
% Matches panel_normal(azDeg, tiltDeg) exactly.
u = [cosd(azDeg); -sind(azDeg); 0];
h = [sind(azDeg); cosd(azDeg); 0];
z = [0; 0; 1];
R_az = [u, h, z];

nVec = [sind(tiltDeg) * sind(azDeg); ...
        sind(tiltDeg) * cosd(azDeg); ...
        cosd(tiltDeg)];
v = [cosd(tiltDeg) * sind(azDeg); ...
     cosd(tiltDeg) * cosd(azDeg); ...
     -sind(tiltDeg)];
R_panel = [u, v, nVec];
end

% =========================================================================
% Right-side telemetry plots & live frame updater
% =========================================================================

function hPlots = localSetupTelemetryPlots(axAng, axPwr, axAoi, data)
% 1. Azimuth & Tilt
hold(axAng, 'on'); grid(axAng, 'on');
hPlots.azLine = plot(axAng, data.hours, data.panelAz, '-', 'Color', [0.00 0.45 0.74], 'LineWidth', 1.4);
hPlots.tiltLine = plot(axAng, data.hours, data.panelTilt, '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.4);
hPlots.curAng = xline(axAng, 0, '-r', 'LineWidth', 1.4);
xlim(axAng, [0 24]); ylim(axAng, [-5 365]);
ylabel(axAng, 'Angle (deg)');
title(axAng, 'Panel Orientation (Azimuth & Tilt)');
legend(axAng, [hPlots.azLine, hPlots.tiltLine], {'Azimuth', 'Tilt'}, 'Location', 'northeast');

% 2. PV Power Dual-Axis vs Fixed
hold(axPwr, 'on'); grid(axPwr, 'on');
hPlots.pwrDual = plot(axPwr, data.hours, data.pvDual_kW, '-', 'Color', [0.00 0.45 0.74], 'LineWidth', 1.6);
hPlots.pwrFixed = plot(axPwr, data.hours, data.pvFixed_kW, '--', 'Color', [0.45 0.45 0.45], 'LineWidth', 1.3);
hPlots.curPwr = xline(axPwr, 0, '-r', 'LineWidth', 1.4);
xlim(axPwr, [0 24]); ylim(axPwr, [0 0.30]);
ylabel(axPwr, 'PV Power (kW)');
hPlots.pwrTitle = title(axPwr, sprintf('PV Power — Net Gain vs Fixed: %+.1f%%', data.netGainPct));
legend(axPwr, [hPlots.pwrDual, hPlots.pwrFixed], {'Dual-Axis', 'Fixed 8°'}, 'Location', 'northeast');

% 3. Angle of Incidence (AOI)
hold(axAoi, 'on'); grid(axAoi, 'on');
hPlots.aoiDual = plot(axAoi, data.hours, data.aoiDual, '-', 'Color', [0.08 0.62 0.28], 'LineWidth', 1.5);
hPlots.aoiFixed = plot(axAoi, data.hours, data.aoiFixed, '--', 'Color', [0.55 0.55 0.55], 'LineWidth', 1.3);
hPlots.curAoi = xline(axAoi, 0, '-r', 'LineWidth', 1.4);
xlim(axAoi, [0 24]); ylim(axAoi, [0 95]);
xlabel(axAoi, 'Local Time (h)'); ylabel(axAoi, 'AOI (deg)');
title(axAoi, 'Angle of Incidence (0° = Perfect Alignment)');
legend(axAoi, [hPlots.aoiDual, hPlots.aoiFixed], {'Dual-Axis', 'Fixed 8°'}, 'Location', 'north');
end

function localRefreshSkyArc(fig)
st = get(fig, 'UserData');
d = st.data;
rSky = 2.45;
dayMask = d.sunEl > 0;
% Center the sky dome at the panel pivot [0, 0, pivotZ] so the sunbeam ray
% aligns with zero parallax along the true solar_vector direction.
arcPts = rSky * d.sunVec(dayMask, :) + [0, 0, st.pivotZ];
set(st.hSkyArc, 'XData', arcPts(:, 1), 'YData', arcPts(:, 2), 'ZData', arcPts(:, 3));

% Refresh right-side curves
set(st.hPlots.azLine, 'XData', d.hours, 'YData', d.panelAz);
set(st.hPlots.tiltLine, 'XData', d.hours, 'YData', d.panelTilt);
set(st.hPlots.pwrDual, 'XData', d.hours, 'YData', d.pvDual_kW);
set(st.hPlots.pwrFixed, 'XData', d.hours, 'YData', d.pvFixed_kW);
set(st.hPlots.pwrTitle, 'String', ...
    sprintf('PV Power — Net Gain vs Fixed: %+.1f%%', d.netGainPct));
set(st.hPlots.aoiDual, 'XData', d.hours, 'YData', d.aoiDual);
set(st.hPlots.aoiFixed, 'XData', d.hours, 'YData', d.aoiFixed);
end

function localRenderFrame(fig, idx)
if ~isgraphics(fig)
    return
end
st = get(fig, 'UserData');
d = st.data;
idx = min(max(round(idx), 1), numel(d.hours));
st.idx = idx;
set(fig, 'UserData', st);

az = d.panelAz(idx);
tilt = d.panelTilt(idx);
sunEl = d.sunEl(idx);
sunAz = d.sunAz(idx);
modeStr = d.modes(idx);
hNow = d.hours(idx);
pZ = st.pivotZ;

[R_az, R_panel, nVec] = localTrackerRotations(az, tilt);

% Update Azimuth U-Yoke
set(st.hYoke.base, 'Vertices', (R_az * st.hYoke.localBase')' + [0 0 1.18]);
set(st.hYoke.left, 'Vertices', (R_az * (st.hYoke.localLeft' + [-0.56; 0; 0]))' + [0 0 1.34]);
set(st.hYoke.right, 'Vertices', (R_az * (st.hYoke.localRight' + [0.56; 0; 0]))' + [0 0 1.34]);
set(st.hYoke.shaft, 'Vertices', (R_az * st.hYoke.localShaft')' + [0 0 pZ]);

% Update PV Panel frame, active cell face, and cell grid
set(st.hPanel.frame, 'Vertices', (R_panel * st.hPanel.localFrame')' + [0 0 pZ]);
set(st.hPanel.cells, 'Vertices', (R_panel * st.hPanel.localCells')' + [0 0 pZ]);

validPts = ~isnan(st.hPanel.localGrid(:, 1));
gridWorld = nan(size(st.hPanel.localGrid));
gridWorld(validPts, :) = (R_panel * st.hPanel.localGrid(validPts, :)')' + [0 0 pZ];
set(st.hPanel.gridLine, 'XData', gridWorld(:, 1), ...
    'YData', gridWorld(:, 2), 'ZData', gridWorld(:, 3));

% Update Panel Normal arrow
set(st.hNormal, 'XData', 0, 'YData', 0, 'ZData', pZ, ...
    'UData', nVec(1), 'VData', nVec(2), 'WData', nVec(3));

% Update Sun position, color, and sunbeam ray (centered at panel pivot
% so sunbeam vector is strictly collinear with panel_normal when AOI = 0)
rSky = 2.45;
if sunEl > 0
    sunPos = rSky * d.sunVec(idx, :) + [0, 0, pZ];
    set(st.hSun, 'XData', st.sunSphere.x + sunPos(1), ...
        'YData', st.sunSphere.y + sunPos(2), ...
        'ZData', st.sunSphere.z + sunPos(3), 'Visible', 'on');
    if d.cloud(idx) >= 0.7
        set(st.hSun, 'FaceColor', [0.76 0.78 0.80]);
        set(st.hSunRay, 'XData', [sunPos(1) 0], 'YData', [sunPos(2) 0], ...
            'ZData', [sunPos(3) pZ], 'Color', [0.72 0.75 0.78], ...
            'LineStyle', ':', 'Visible', 'on');
        set(st.ax3d, 'Color', [0.87 0.89 0.92]);
    else
        set(st.hSun, 'FaceColor', [1.0 0.82 0.12]);
        set(st.hSunRay, 'XData', [sunPos(1) 0], 'YData', [sunPos(2) 0], ...
            'ZData', [sunPos(3) pZ], 'Color', [1.0 0.70 0.05], ...
            'LineStyle', '-', 'Visible', 'on');
        set(st.ax3d, 'Color', [0.94 0.98 1.0]);
    end
else
    set(st.hSun, 'Visible', 'off');
    set(st.hSunRay, 'Visible', 'off');
    set(st.ax3d, 'Color', [0.84 0.87 0.93]);
end

% Wind arrows during WIND_STOW
if modeStr == "WIND_STOW"
    set(st.hWindArrows, 'Visible', 'on');
else
    set(st.hWindArrows, 'Visible', 'off');
end

% Update time cursors on telemetry plots
st.hPlots.curAng.Value = hNow;
st.hPlots.curPwr.Value = hNow;
st.hPlots.curAoi.Value = hNow;

% Update HUD & controls
hh = floor(hNow);
mm = round((hNow - hh) * 60);
if mm == 60, hh = hh + 1; mm = 0; end
clockStr = sprintf('%02d:%02d', hh, mm);

set(st.hSlider, 'Value', idx);
set(st.hTimeLabel, 'String', clockStr);

set(st.hTitle3d, 'String', sprintf('%s (%s)  |  %s WIB  |  Mode: %s', ...
    d.title, d.dateStr, clockStr, strrep(modeStr, '_', '\_')));

if isnan(d.aoiDual(idx))
    aoiStr = 'N/A (Night)';
else
    aoiStr = sprintf('%.2f deg', d.aoiDual(idx));
end
if d.ldrActive(idx)
    ldrStr = 'ACTIVE';
else
    ldrStr = 'STANDBY';
end

hudStr = sprintf([ ...
    'Site     : Malang (-7.97, 112.63)\n' ...
    'Sun      : Az %6.1f° | El %5.1f°\n' ...
    'Panel    : Az %6.1f° | Tilt %4.1f°\n' ...
    'AOI      : %s\n' ...
    'Weather  : Cloud %.0f%% | Wind %.1f m/s\n' ...
    'LDR Trim : %s\n' ...
    'PV Power : %.3f kW (Fixed %.3f kW)\n' ...
    'Cumul. E : %.2f kWh (Fixed %.2f kWh)'], ...
    sunAz, sunEl, az, tilt, aoiStr, 100 * d.cloud(idx), d.wind(idx), ...
    ldrStr, d.pvDual_kW(idx), d.pvFixed_kW(idx), ...
    d.cumDual_kWh(idx), d.cumFixed_kWh(idx));
set(st.hHudText, 'String', hudStr);
end

% =========================================================================
% Interactive UI callbacks & GIF export
% =========================================================================

function localTimerStep(fig)
if ~isgraphics(fig)
    return
end
st = get(fig, 'UserData');
if ~st.playing
    return
end
nextIdx = st.idx + st.speedStep;
if nextIdx > numel(st.data.hours)
    nextIdx = 1;
end
localRenderFrame(fig, nextIdx);
drawnow limitrate;
end

function localTogglePlay(fig)
st = get(fig, 'UserData');
st.playing = ~st.playing;
if st.playing
    set(st.hPlayBtn, 'String', 'Pause');
    if ~isempty(st.timer) && isvalid(st.timer) && strcmp(st.timer.Running, 'off')
        start(st.timer);
    end
else
    set(st.hPlayBtn, 'String', 'Play');
    if ~isempty(st.timer) && isvalid(st.timer) && strcmp(st.timer.Running, 'on')
        stop(st.timer);
    end
end
set(fig, 'UserData', st);
end

function localSliderChanged(fig, src)
localRenderFrame(fig, round(get(src, 'Value')));
end

function localScenarioChanged(fig, src)
st = get(fig, 'UserData');
key = st.scenarioKeys(get(src, 'Value'));
st.data = localComputeScenarioData(st.cfg, key);
set(st.hSlider, 'Max', numel(st.data.hours));
set(fig, 'UserData', st);
localRefreshSkyArc(fig);
localRenderFrame(fig, st.idx);
end

function localSpeedChanged(fig, src)
st = get(fig, 'UserData');
speeds = [1, 2, 4];
st.speedStep = speeds(get(src, 'Value'));
set(fig, 'UserData', st);
end

function localCloseFigure(fig)
if isgraphics(fig)
    st = get(fig, 'UserData');
    if isstruct(st) && isfield(st, 'timer') && ~isempty(st.timer) && isvalid(st.timer)
        stop(st.timer);
        delete(st.timer);
    end
    delete(fig);
end
end

function localExportGif(fig, gifPath)
outDir = fileparts(gifPath);
if ~isempty(outDir) && ~isfolder(outDir)
    mkdir(outDir);
end
st = get(fig, 'UserData');
n = numel(st.data.hours);
% Capture 05:00 to 19:00 at 15-min stride (every 3 samples) for crisp GIF
dayIdx = find(st.data.hours >= 5.0 & st.data.hours <= 19.0);
frames = dayIdx(1:3:end);
if isempty(frames)
    frames = 1:4:n;
end
for f = 1:numel(frames)
    localRenderFrame(fig, frames(f));
    drawnow;
    im = frame2im(getframe(fig));
    [A, map] = rgb2ind(im, 256);
    if f == 1
        imwrite(A, map, gifPath, 'gif', 'LoopCount', Inf, 'DelayTime', 0.12);
    else
        imwrite(A, map, gifPath, 'gif', 'WriteMode', 'append', 'DelayTime', 0.12);
    end
end
fprintf('3D animation GIF written : %s\n', gifPath);
end
