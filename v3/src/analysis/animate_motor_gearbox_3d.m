function fig = animate_motor_gearbox_3d(options)
% ANIMATE_MOTOR_GEARBOX_3D  Fast, responsive 3D DC-motor, gearbox & sunlight simulation.
%
%   FIG = ANIMATE_MOTOR_GEARBOX_3D() opens an interactive 3D electromechanical
%   simulation of the dual-axis solar tracker with:
%     - Glowing 3D Sun moving along a smooth sky arc, translucent sunlight cone,
%       sunbeam ray, and real-time projected 3D ground shadows.
%     - Full 3D Dual-Axis Tracker with physically mounted Azimuth Gearbox
%       (100:1) and Elevation Gearbox (150:1) + live callout leader lines.
%     - Two live 3D DC-motor + helical worm-screw + 24-tooth worm-wheel
%       cutaways driven via GPU hgtransform matrices.
%     - Synchronized electrical/mechanical oscilloscope plots (Angles,
%       Armature Voltage vs Back-EMF, and Current vs 5 A Driver Ceiling).
%     - Instant-response Start, Pause, and Reset buttons (all always clickable,
%       plus Space / R keyboard shortcuts), time slider, scenario switcher, and
%       playback speed selector.
%
%   ANIMATE_MOTOR_GEARBOX_3D(Name, Value) configures:
%       Scenario       "sun_track" (default), "step", or "wind_gust"
%       AutoPlay       start playing automatically (default false: waits for Start)
%       Visible        show figure window (default true)
%       UseSimscape    run Simscape .slx instead of fast ODE solver (default false)
%       SnapshotTime   if finite, jump directly to this simulation time (s)
%       SaveSnapshot   optional PNG file path to export the rendered frame
%
%   Example:
%       animate_motor_gearbox_3d
%       animate_motor_gearbox_3d('AutoPlay', true)
%       animate_motor_gearbox_3d('Scenario', 'step')
%
%   See also BUILD_AXIS_PLANT, BUILD_TRACKER_PLANT_MODEL, PLOT_TRACKER_FULL_OVERVIEW.

% AI-assisted: low-CPU R2025b WebFigure event loop, hgtransform 3D animation,
% real-time shadow projection, and fast ODE motor solver drafted with Antigravity.

arguments
    options.Scenario (1, 1) string ...
        {mustBeMember(options.Scenario, ["sun_track", "step", "wind_gust"])} = "sun_track"
    options.AutoPlay (1, 1) logical = false
    options.Visible (1, 1) logical = true
    options.UseSimscape (1, 1) logical = false
    options.SnapshotTime (1, 1) double = NaN
    options.SaveSnapshot (1, 1) string = ""
end

projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(projectRoot, 'src')));
addpath(fullfile(projectRoot, 'models'));
cfg = project_config();

%% Compute electromechanical trajectories (<0.05 s with fast ODE solver)
simData = localComputePhysics(cfg, projectRoot, options.Scenario, options.UseSimscape);
cache = struct();
cache.(char(options.Scenario)) = simData;

%% Build main figure window (light theme, keyboard shortcuts, zero modal capture)
if options.Visible
    visStr = 'on';
else
    visStr = 'off';
end
fig = figure('Name', 'Dual-Axis Solar Tracker — Live 3D Motor, Gearbox & Sunlight Simulation', ...
    'Color', 'w', 'Visible', visStr, 'NumberTitle', 'off', ...
    'Position', [45 45 1440 820]);
try %#ok<TRYNC>
    theme(fig, 'light');
end

%% Layout: Left-Top 3D Tracker | Left-Bottom 2x Motor+Gearbox Cutaways | Right 3 Scopes
axPanel  = axes(fig, 'Position', [0.040 0.540 0.545 0.405]);
axAzGear = axes(fig, 'Position', [0.035 0.130 0.265 0.305]);
axElGear = axes(fig, 'Position', [0.320 0.130 0.265 0.305]);

axAng = axes(fig, 'Position', [0.640 0.705 0.335 0.220]);
axVlt = axes(fig, 'Position', [0.640 0.425 0.335 0.220]);
axCur = axes(fig, 'Position', [0.640 0.145 0.335 0.220]);

%% 1. Setup 3D Solar Tracker with Sun, Light Cone, Ground Shadow & locked camera
hTracker = localSetupTracker3d(axPanel, simData);

%% 2. Setup GPU-accelerated 3D DC Motor + Worm Gear cutaways
hAzGear = localSetupGearbox3d(axAzGear, 'Azimuth Motor + 100:1 Worm Gear', [0.00 0.45 0.74]);
hElGear = localSetupGearbox3d(axElGear, 'Elevation Motor + 150:1 Worm Gear', [0.85 0.33 0.10]);

%% 3. Setup right-side live oscilloscope plots (manual limits + lightweight line cursors)
hPlots = localSetupScopePlots(axAng, axVlt, axCur, simData);

%% 4. Lightweight telemetry bars below each gearbox
hAzHud = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.035 0.078 0.265 0.048], 'String', '', ...
    'FontSize', 8.3, 'FontName', 'Consolas', ...
    'BackgroundColor', [0.95 0.97 1.0], 'ForegroundColor', [0.08 0.14 0.24], ...
    'HorizontalAlignment', 'center');

hElHud = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.320 0.078 0.265 0.048], 'String', '', ...
    'FontSize', 8.3, 'FontName', 'Consolas', ...
    'BackgroundColor', [1.0 0.96 0.94], 'ForegroundColor', [0.24 0.12 0.08], ...
    'HorizontalAlignment', 'center');

%% 5. Bottom interactive control bar (all buttons ALWAYS enabled & queue callbacks)
scenarioLabels = { ...
    'Full Sun-Track + Wind Demo (20 s)', ...
    'Step Response (30° Az / 45° Tilt — 8 s)', ...
    'Wind Gust Step (2 -> 10 N·m — 16 s)'};
scenarioKeys = ["sun_track", "step", "wind_gust"];
initScenIdx = find(scenarioKeys == options.Scenario, 1);

hStartBtn = uicontrol(fig, 'Style', 'pushbutton', 'Tag', 'StartBtn', ...
    'Units', 'normalized', 'Position', [0.035 0.016 0.072 0.048], ...
    'String', 'START', 'FontWeight', 'bold', 'FontSize', 10, ...
    'BackgroundColor', [0.13 0.65 0.28], 'ForegroundColor', 'w', ...
    'Enable', 'on', 'Interruptible', 'on', 'BusyAction', 'queue', ...
    'TooltipString', 'Mulai / jalankan ulang simulasi (Shortcut: Spasi)');

hPauseBtn = uicontrol(fig, 'Style', 'pushbutton', 'Tag', 'PauseBtn', ...
    'Units', 'normalized', 'Position', [0.112 0.016 0.070 0.048], ...
    'String', 'PAUSE', 'FontWeight', 'bold', 'FontSize', 10, ...
    'BackgroundColor', [0.90 0.55 0.10], 'ForegroundColor', 'w', ...
    'Enable', 'on', 'Interruptible', 'on', 'BusyAction', 'queue', ...
    'TooltipString', 'Jeda simulasi (Shortcut: Spasi)');

hResetBtn = uicontrol(fig, 'Style', 'pushbutton', 'Tag', 'ResetBtn', ...
    'Units', 'normalized', 'Position', [0.187 0.016 0.062 0.048], ...
    'String', 'RESET', 'FontWeight', 'bold', 'FontSize', 9.5, ...
    'BackgroundColor', [0.24 0.30 0.38], 'ForegroundColor', 'w', ...
    'Enable', 'on', 'Interruptible', 'on', 'BusyAction', 'queue', ...
    'TooltipString', 'Kembali ke t = 0.00 s (Shortcut: R)');

hSlider = uicontrol(fig, 'Style', 'slider', 'Tag', 'TimeSlider', ...
    'Units', 'normalized', 'Position', [0.256 0.020 0.250 0.036], ...
    'Min', 1, 'Max', numel(simData.time), 'Value', 1, ...
    'Interruptible', 'off', 'BusyAction', 'cancel', ...
    'SliderStep', [1 / max(numel(simData.time) - 1, 1), 25 / max(numel(simData.time) - 1, 1)]);

hTimeLabel = uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.510 0.022 0.072 0.030], 'String', '0.00 s', ...
    'BackgroundColor', 'w', 'FontName', 'Consolas', 'FontWeight', 'bold', 'FontSize', 9.5);

uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.588 0.022 0.062 0.030], 'String', 'Scenario:', ...
    'BackgroundColor', 'w', 'HorizontalAlignment', 'right', 'FontWeight', 'bold');

hScenDrop = uicontrol(fig, 'Style', 'popupmenu', 'Tag', 'ScenarioPopup', ...
    'Units', 'normalized', 'Position', [0.654 0.020 0.217 0.038], ...
    'String', scenarioLabels, 'Value', initScenIdx, 'FontSize', 9.2, ...
    'Interruptible', 'on', 'BusyAction', 'queue');

uicontrol(fig, 'Style', 'text', 'Units', 'normalized', ...
    'Position', [0.875 0.022 0.048 0.030], 'String', 'Speed:', ...
    'BackgroundColor', 'w', 'HorizontalAlignment', 'right', 'FontWeight', 'bold');

hSpeedDrop = uicontrol(fig, 'Style', 'popupmenu', 'Tag', 'SpeedPopup', ...
    'Units', 'normalized', 'Position', [0.926 0.020 0.052 0.038], ...
    'String', {'0.25x', '0.5x', '1x', '2x'}, 'Value', 3, 'FontSize', 9.2, ...
    'Interruptible', 'on', 'BusyAction', 'queue');

%% In-memory closure state (zero fig.UserData serialization overhead!)
if isfinite(options.SnapshotTime)
    [~, curIdx] = min(abs(simData.time - options.SnapshotTime));
else
    curIdx = 1;
end
isPlaying = false;
isBusy = false;
frameTick = 0;
stride = 12; % ~0.12 s sim-time step per paced frame (~8.3 FPS) = 1x real-time
tmr = [];

%% Initial render
localRefreshSkyArc(hTracker, simData);
updateButtonStyles();
renderAt(curIdx, true);

%% Wire callbacks directly to fast nested closures
set(hStartBtn, 'Callback', @onStart);
set(hPauseBtn, 'Callback', @onPause);
set(hResetBtn, 'Callback', @onReset);
set(hSlider, 'Callback', @onSlider);
set(hScenDrop, 'Callback', @onScenario);
set(hSpeedDrop, 'Callback', @onSpeed);
set(fig, 'WindowKeyPressFcn', @onKeyPress);
set(fig, 'CloseRequestFcn', @onClose);

%% Optional PNG snapshot export
if strlength(options.SaveSnapshot) > 0
    outDir = fileparts(char(options.SaveSnapshot));
    if ~isempty(outDir) && ~isfolder(outDir)
        mkdir(outDir);
    end
    drawnow;
    exportgraphics(fig, char(options.SaveSnapshot), 'Resolution', 150);
    fprintf('Motor+Gearbox 3D snapshot written : %s\n', options.SaveSnapshot);
end

%% Paced fixedSpacing timer (waits for CEF frame completion -> zero IPC backlog)
if options.Visible
    tmr = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.08, ...
        'TimerFcn', @onTimer);
    if options.AutoPlay && isnan(options.SnapshotTime)
        onStart([], []);
    end
end

% =========================================================================
% Nested callbacks (zero UserData copies, synchronous UI event pumping)
% =========================================================================

    function onTimer(~, ~)
        if isBusy || ~isPlaying || ~isgraphics(fig)
            return;
        end
        isBusy = true;
        try
            nextIdx = curIdx + stride;
            if nextIdx > numel(simData.time)
                nextIdx = 1;
            end
            frameTick = frameTick + 1;
            renderAt(nextIdx, mod(frameTick, 2) == 0);
            drawnow;
        catch
            % Ignore close-time graphics handle disposal
        end
        isBusy = false;
    end

    function onStart(~, ~)
        if ~isgraphics(fig)
            return;
        end
        if isPlaying
            % Already running: restart cleanly from t = 0 so button click
            % always gives unmistakable instant feedback!
            curIdx = 1;
            frameTick = 0;
        elseif curIdx >= numel(simData.time)
            curIdx = 1;
        end
        isPlaying = true;
        updateButtonStyles();
        renderAt(curIdx, true);
        drawnow;
        if ~isempty(tmr) && isvalid(tmr) && strcmp(tmr.Running, 'off')
            start(tmr);
        end
    end

    function onPause(~, ~)
        if ~isgraphics(fig)
            return;
        end
        isPlaying = false;
        if ~isempty(tmr) && isvalid(tmr) && strcmp(tmr.Running, 'on')
            stop(tmr);
        end
        updateButtonStyles();
        renderAt(curIdx, true);
        drawnow;
    end

    function onReset(~, ~)
        if ~isgraphics(fig)
            return;
        end
        isPlaying = false;
        if ~isempty(tmr) && isvalid(tmr) && strcmp(tmr.Running, 'on')
            stop(tmr);
        end
        curIdx = 1;
        frameTick = 0;
        updateButtonStyles();
        renderAt(1, true);
        drawnow;
    end

    function onSlider(src, ~)
        if ~isgraphics(fig)
            return;
        end
        renderAt(round(get(src, 'Value')), true);
        drawnow;
    end

    function onScenario(src, ~)
        if ~isgraphics(fig)
            return;
        end
        wasPlaying = isPlaying;
        if wasPlaying
            onPause([], []);
        end
        key = scenarioKeys(get(src, 'Value'));
        keyChar = char(key);
        if ~isfield(cache, keyChar)
            cache.(keyChar) = localComputePhysics(cfg, projectRoot, key, options.UseSimscape);
        end
        simData = cache.(keyChar);
        curIdx = 1;
        frameTick = 0;
        set(hSlider, 'Max', numel(simData.time), 'Value', 1, ...
            'SliderStep', [1 / max(numel(simData.time) - 1, 1), 25 / max(numel(simData.time) - 1, 1)]);
        localRefreshSkyArc(hTracker, simData);
        localRefreshScopes(hPlots, simData);
        renderAt(1, true);
        drawnow;
        if wasPlaying
            onStart([], []);
        end
    end

    function onSpeed(src, ~)
        strides = [3, 6, 12, 24]; % 0.25x, 0.5x, 1x, 2x real-time
        stride = strides(get(src, 'Value'));
    end

    function onKeyPress(~, evt)
        if ~isstruct(evt) && ~isobject(evt)
            return;
        end
        switch lower(string(evt.Key))
            case "space"
                if isPlaying
                    onPause([], []);
                else
                    onStart([], []);
                end
            case "r"
                onReset([], []);
        end
    end

    function updateButtonStyles()
        % Keep ALL buttons Enable='on' at all times; highlight active state
        if isPlaying
            set(hStartBtn, 'String', 'RESTART', 'BackgroundColor', [0.18 0.55 0.30]);
            set(hPauseBtn, 'String', 'PAUSE', 'BackgroundColor', [0.92 0.52 0.08]);
        elseif curIdx > 1
            set(hStartBtn, 'String', 'START', 'BackgroundColor', [0.12 0.68 0.28]);
            set(hPauseBtn, 'String', 'PAUSED', 'BackgroundColor', [0.62 0.45 0.22]);
        else
            set(hStartBtn, 'String', 'START', 'BackgroundColor', [0.12 0.68 0.28]);
            set(hPauseBtn, 'String', 'PAUSE', 'BackgroundColor', [0.76 0.58 0.32]);
        end
    end

    function renderAt(idx, doUiText)
        idx = min(max(round(idx), 1), numel(simData.time));
        curIdx = idx;

        tNow = simData.time(idx);
        az = simData.azDeg(idx);
        tilt = simData.tiltDeg(idx);
        sunEl = simData.sunEl(idx);
        sVec = simData.sunVec(idx, :);

        pZ = hTracker.pivotZ;

        % 1. Rotate U-yoke + Elevation gearbox & PV panel via 4x4 GPU matrices
        [R_az, R_panel] = localTrackerRotations(az, tilt);
        M_yoke = eye(4);
        M_yoke(1:3, 1:3) = R_az;
        set(hTracker.tYoke, 'Matrix', M_yoke);

        M_panel = eye(4);
        M_panel(1:3, 1:3) = R_panel;
        M_panel(1:3, 4) = [0; 0; pZ];
        set(hTracker.tPanel, 'Matrix', M_panel);

        % Update Elevation gearbox callout leader line
        elPt = (R_az * [-0.63; 0; 0])' + [0 0 pZ];
        set(hTracker.elCalloutDot, 'XData', elPt(1), 'YData', elPt(2), 'ZData', elPt(3));
        set(hTracker.elCalloutLine, ...
            'XData', [elPt(1) -1.85], 'YData', [elPt(2) 0.55], 'ZData', [elPt(3) 2.25]);

        % 2. Update Sun Sphere, Light Cone, Sunlit Panel Sheen & Ground Shadows
        if sunEl > 2.0
            sunPos = hTracker.rSky * sVec + [0, 0, pZ];
            set(hTracker.tSun, 'Matrix', makehgtform('translate', sunPos), 'Visible', 'on');

            M_cone = localAlignZTransform([0, 0, pZ], sVec);
            set(hTracker.tCone, 'Matrix', M_cone, 'Visible', 'on');
            set(hTracker.sunRay, 'XData', [sunPos(1) 0], 'YData', [sunPos(2) 0], ...
                'ZData', [sunPos(3) pZ], 'Visible', 'on');
            set(hTracker.ax, 'Color', [0.94 0.975 1.0]);

            aoiVal = simData.aoi(idx);
            if isfinite(aoiVal)
                lit = max(cosd(aoiVal), 0);
            else
                lit = 0;
            end
            set(hTracker.cellsPatch, 'FaceColor', ...
                [0.05 + 0.09 * lit, 0.16 + 0.15 * lit, 0.36 + 0.25 * lit]);

            % Real-time 3D shadow projection onto ground plane z = 0.008 m
            szEff = max(sVec(3), 0.18);
            cornersW = (R_panel * hTracker.panelCornersLocal')' + [0 0 pZ];
            shX = min(max(cornersW(:, 1) - (cornersW(:, 3) / szEff) * sVec(1), -2.55), 2.55);
            shY = min(max(cornersW(:, 2) - (cornersW(:, 3) / szEff) * sVec(2), -2.55), 2.55);
            set(hTracker.panelShadow, 'XData', shX, 'YData', shY, 'Visible', 'on');

            poleTopX = min(max(-(1.05 / szEff) * sVec(1), -2.55), 2.55);
            poleTopY = min(max(-(1.05 / szEff) * sVec(2), -2.55), 2.55);
            perp = [-sVec(2), sVec(1)];
            if norm(perp) > 1e-6
                perp = 0.09 * perp / norm(perp);
            else
                perp = [0.09 0];
            end
            set(hTracker.poleShadow, ...
                'XData', [-perp(1), perp(1), poleTopX + perp(1), poleTopX - perp(1)], ...
                'YData', [-perp(2), perp(2), poleTopY + perp(2), poleTopY - perp(2)], ...
                'Visible', 'on');
        else
            set(hTracker.tSun, 'Visible', 'off');
            set(hTracker.tCone, 'Visible', 'off');
            set(hTracker.sunRay, 'Visible', 'off');
            set(hTracker.panelShadow, 'Visible', 'off');
            set(hTracker.poleShadow, 'Visible', 'off');
            set(hTracker.cellsPatch, 'FaceColor', [0.05 0.12 0.26]);
            set(hTracker.ax, 'Color', [0.84 0.87 0.93]);
        end

        if simData.windTorque(idx) > 5.0
            set(hTracker.windLines, 'Visible', 'on');
        else
            set(hTracker.windLines, 'Visible', 'off');
        end

        % 3. Spin both 3D DC motors & worm gearboxes via hgtransform
        localUpdateGearbox3d(hAzGear, simData.azMotorRad(idx), az, ...
            simData.azRpm(idx), simData.azI(idx), simData.currentLimit, doUiText);
        localUpdateGearbox3d(hElGear, simData.elMotorRad(idx), tilt, ...
            simData.elRpm(idx), simData.tiltI(idx), simData.currentLimit, doUiText);

        % 4. Fast 2-point scope cursor update (no ConstantLine layout recalculation)
        set(hPlots.curAng, 'XData', [tNow tNow]);
        set(hPlots.curVlt, 'XData', [tNow tNow]);
        set(hPlots.curCur, 'XData', [tNow tNow]);

        % 5. Throttled DOM widget & HUD string updates
        if doUiText
            set(hSlider, 'Value', idx);
            set(hTimeLabel, 'String', sprintf('%.2f s', tNow));

            if ~isnan(options.SnapshotTime)
                runTag = '';
            elseif isPlaying
                runTag = '[RUNNING]  ';
            elseif curIdx > 1
                runTag = '[PAUSED]  ';
            else
                runTag = '[SIAP - Klik START]  ';
            end

            if isfinite(simData.aoi(idx))
                aoiTxt = sprintf('AOI %.1f°', simData.aoi(idx));
            else
                aoiTxt = 'NIGHT STOW';
            end
            set(hTracker.title, 'String', sprintf('%s%s  |  t = %.2f s  |  %s  |  Az %.1f°  Tilt %.1f°', ...
                runTag, simData.title, tNow, aoiTxt, az, tilt));

            set(hAzHud, 'String', sprintf( ...
                'V=%+5.1fV  BEMF=%+5.1fV  I=%+5.2fA  P=%4.1fW\nMotor %+5.0f RPM -> Gear %5.1f°/s  Tout=%+5.1f N·m', ...
                simData.azV(idx), simData.azBemf(idx), simData.azI(idx), simData.azPower(idx), ...
                simData.azRpm(idx), simData.azOmegaLoad(idx), simData.azOutTorque(idx)));
            set(hElHud, 'String', sprintf( ...
                'V=%+5.1fV  BEMF=%+5.1fV  I=%+5.2fA  P=%4.1fW\nMotor %+5.0f RPM -> Gear %5.1f°/s  Tgrav=%4.2f N·m', ...
                simData.tiltV(idx), simData.elBemf(idx), simData.tiltI(idx), simData.elPower(idx), ...
                simData.elRpm(idx), simData.tiltOmegaLoad(idx), simData.gravityTorque(idx)));
        end
    end

    function onClose(~, ~)
        isPlaying = false;
        if ~isempty(tmr) && isvalid(tmr)
            try %#ok<TRYNC>
                stop(tmr);
            end
            delete(tmr);
        end
        if isgraphics(fig)
            delete(fig);
        end
    end
end

% =========================================================================
% Fast, exact DC-motor + Worm-Gear + PID physics engine (<0.05 s)
% =========================================================================

function data = localComputePhysics(cfg, projectRoot, scenarioKey, useSimscape)
Ts = cfg.simulation.controllerSampleTime; % 0.01 s

switch scenarioKey
    case "sun_track"
        t = (0:Ts:20)';
        n = numel(t);
        tDay = 17.5;
        u = min(t / tDay, 1.0);
        sunAzCont = 90 * cos(pi * u);
        sunEl = 14 + 64 * sin(pi * u);
        stowMask = t > tDay;
        sunEl(stowMask) = 14 - 22 * ((t(stowMask) - tDay) / (20 - tDay));
        azRef = sunAzCont;
        tiltRef = min(max(90 - sunEl, 0), 85);
        azRef(stowMask) = 0;
        tiltRef(stowMask) = 0;
        windTorque = cfg.tracker.windMeanTorque * ones(n, 1);
        windTorque(t >= 10.0 & t <= 13.0) = cfg.tracker.windDisturbanceTorque;
        scenTitle = "Live Sun-Tracking + Wind Gust Demo";

    case "step"
        t = (0:Ts:8)';
        n = numel(t);
        azRef = 30 * ones(n, 1);
        tiltRef = 45 * ones(n, 1);
        sunAzCont = azRef;
        sunEl = 90 - tiltRef;
        windTorque = cfg.tracker.windMeanTorque * ones(n, 1);
        scenTitle = "Step Response (30° Az / 45° Tilt)";

    case "wind_gust"
        t = (0:Ts:16)';
        n = numel(t);
        azRef = 30 * ones(n, 1);
        tiltRef = 45 * ones(n, 1);
        sunAzCont = azRef;
        sunEl = 90 - tiltRef;
        windTorque = cfg.tracker.windMeanTorque * ones(n, 1);
        windTorque(t >= 5.0) = cfg.tracker.windDisturbanceTorque;
        scenTitle = "Wind Gust Rejection (2 -> 10 N·m at t = 5 s)";
end

if useSimscape && scenarioKey == "step"
    raw = localRunSimscapeStep(projectRoot, t(end));
    t = raw.azimuth.Time(:);
    azDeg = raw.azimuth.Data(:);
    tiltDeg = raw.tilt.Data(:);
    azI = raw.azimuthCurrent.Data(:);
    tiltI = raw.tiltCurrent.Data(:);
    azV = raw.azimuthVoltage.Data(:);
    tiltV = raw.tiltVoltage.Data(:);
    azRef = interp1([0; t(end)], [30; 30], t);
    tiltRef = interp1([0; t(end)], [45; 45], t);
    sunAzCont = azRef;
    sunEl = 90 - tiltRef;
    windTorque = cfg.tracker.windMeanTorque * ones(size(t));
    dt = median(diff(t));
    azOmegaLoad = gradient(azDeg, dt);
    tiltOmegaLoad = gradient(tiltDeg, dt);
else
    [azDeg, azOmegaLoad, azI, azV] = localSolveAxisPhysics( ...
        t, azRef, windTorque, cfg, 'azimuth', false);
    [tiltDeg, tiltOmegaLoad, tiltI, tiltV] = localSolveAxisPhysics( ...
        t, tiltRef, zeros(size(t)), cfg, 'elevation', true);
end

Naz = cfg.tracker.azimuth.gearRatio;
Nel = cfg.tracker.elevation.gearRatio;
etaAz = cfg.tracker.azimuth.gearEfficiency;
etaEl = cfg.tracker.elevation.gearEfficiency;
KtAz = cfg.actuator.azimuth.torqueConstant;
KeAz = cfg.actuator.azimuth.backEmfConstant;
KtEl = cfg.actuator.elevation.torqueConstant;
KeEl = cfg.actuator.elevation.backEmfConstant;

azMotorRad = deg2rad(azDeg) * Naz;
elMotorRad = deg2rad(tiltDeg) * Nel;
azMotorOmega = deg2rad(azOmegaLoad) * Naz;
elMotorOmega = deg2rad(tiltOmegaLoad) * Nel;

sunAzMod = mod(sunAzCont, 360);
azMod = mod(azDeg, 360);
aoi = angle_of_incidence(sunAzMod, sunEl, azMod, tiltDeg);
aoi(sunEl <= 0) = NaN;

data.scenarioKey = scenarioKey;
data.title = scenTitle;
data.time = t;
data.azDeg = azDeg;
data.tiltDeg = tiltDeg;
data.azRef = azRef;
data.tiltRef = tiltRef;
data.sunAz = sunAzMod;
data.sunEl = sunEl;
data.sunVec = solar_vector(sunAzMod, sunEl);
data.aoi = aoi;
data.azOmegaLoad = azOmegaLoad;
data.tiltOmegaLoad = tiltOmegaLoad;
data.azMotorRad = azMotorRad;
data.elMotorRad = elMotorRad;
data.azRpm = azMotorOmega * 60 / (2 * pi);
data.elRpm = elMotorOmega * 60 / (2 * pi);
data.azV = azV;
data.tiltV = tiltV;
data.azBemf = KeAz * azMotorOmega;
data.elBemf = KeEl * elMotorOmega;
data.azI = azI;
data.tiltI = tiltI;
data.azOutTorque = (KtAz * azI) * Naz * etaAz;
data.elOutTorque = (KtEl * tiltI) * Nel * etaEl;
data.azPower = max(azV .* azI, 0);
data.elPower = max(tiltV .* tiltI, 0);
data.windTorque = windTorque;
data.gravityTorque = cfg.tracker.panel.mass * 9.81 * ...
    cfg.tracker.panel.centerOfMassOffset * cosd(tiltDeg);
data.currentLimit = cfg.actuator.azimuth.currentLimit;
data.vBus = cfg.actuator.azimuth.ratedVoltage;
end

function [angleDeg, omegaLoadDeg, currentA, voltageV] = localSolveAxisPhysics( ...
    t, refDeg, distTorque, cfg, axisName, hasGravity)
ctrl = cfg.controller.(axisName);
trk = cfg.tracker.(axisName);
act = cfg.actuator.(axisName);

if strcmp(axisName, 'azimuth')
    Jload = cfg.tracker.panel.inertiaAboutAzimuthAxis;
else
    Jload = cfg.tracker.panel.inertiaAboutTiltAxis;
end
N = trk.gearRatio;
eta = trk.gearEfficiency;
Jeq = Jload / (N^2) + 1e-5;
Ra = act.armatureResistance;
La = act.armatureInductance;
Kt = act.torqueConstant;
Ke = act.backEmfConstant;
B = act.viscousFriction;
Tc = act.staticFriction;
Vbus = act.ratedVoltage;
Ilim = act.currentLimit;
gravAmp = cfg.tracker.panel.mass * 9.81 * cfg.tracker.panel.centerOfMassOffset;

Kp = ctrl.plantKp;
Ki = ctrl.plantKi;
Kd = ctrl.plantKd;
wf = ctrl.plantFilterCoefficient;
rLim = ctrl.rateLimit;

n = numel(t);
angleDeg = zeros(n, 1);
omegaLoadDeg = zeros(n, 1);
currentA = zeros(n, 1);
voltageV = zeros(n, 1);

thetaM = 0;
omegaM = 0;
iArm = 0;
intState = 0;
dFiltState = 0;
prevCmd = 0;

nSub = 20;
for k = 1:n
    thDeg = rad2deg(thetaM) / N;
    angleDeg(k) = thDeg;
    omegaLoadDeg(k) = rad2deg(omegaM) / N;
    currentA(k) = iArm;

    if k == n
        voltageV(k) = voltageV(max(k - 1, 1));
        break
    end
    dt = t(k + 1) - t(k);

    err = refDeg(k) - thDeg;
    intState = min(max(intState + err * dt, -Vbus / Ki), Vbus / Ki);
    dTerm = Kd * wf * (thDeg - dFiltState);
    dFiltState = dFiltState + (wf * dt / (1 + wf * dt)) * (thDeg - dFiltState);

    uRaw = Kp * err + Ki * intState - dTerm;
    maxStep = rLim * dt;
    uRate = prevCmd + min(max(uRaw - prevCmd, -maxStep), maxStep);
    vCmd = min(max(uRate, -Vbus), Vbus);
    prevCmd = vCmd;

    vUp = Ke * omegaM + Ra * Ilim;
    vLo = Ke * omegaM - Ra * Ilim;
    vApp = min(max(min(max(vCmd, vLo), vUp), -Vbus), Vbus);
    voltageV(k) = vApp;

    dtSub = dt / nSub;
    tExtBase = distTorque(k);
    for s = 1:nSub
        vUpS = Ke * omegaM + Ra * Ilim;
        vLoS = Ke * omegaM - Ra * Ilim;
        vS = min(max(min(max(vCmd, vLoS), vUpS), -Vbus), Vbus);

        iArm = (iArm + (dtSub / La) * (vS - Ke * omegaM)) / (1 + (dtSub * Ra) / La);

        if hasGravity
            tDist = tExtBase + gravAmp * cos(thetaM / N);
        else
            tDist = tExtBase;
        end
        tFric = B * omegaM + Tc * tanh(omegaM / 0.05);
        alphaM = (Kt * iArm - tFric - tDist / (eta * N)) / Jeq;
        omegaM = omegaM + alphaM * dtSub;
        thetaM = thetaM + omegaM * dtSub;
    end
end
end

function out = localRunSimscapeStep(projectRoot, stopTime)
modelName = 'solar_tracker_plant';
modelFile = fullfile(projectRoot, 'models', [modelName '.slx']);
if ~isfile(modelFile)
    build_tracker_plant_model();
end
if bdIsLoaded(modelName)
    close_system(modelName, 0);
end
load_system(modelFile);
cleaner = onCleanup(@() close_system(modelName, 0));
mws = get_param(modelName, 'ModelWorkspace');
assignin(mws, 'targetAzimuthInput', timeseries([30; 30], [0; stopTime]));
assignin(mws, 'targetTiltInput', timeseries([45; 45], [0; stopTime]));
set_param(modelName, 'StopTime', num2str(stopTime));
simOut = sim(modelName, 'ReturnWorkspaceOutputs', 'on');
set_param(modelName, 'Dirty', 'off');
yout = simOut.get('yout');
clear cleaner;
names = {'azimuth','tilt','azimuthError','tiltError', ...
    'azimuthCurrent','tiltCurrent','azimuthVoltage','tiltVoltage'};
for k = 1:numel(names)
    el = yout.getElement(k).Values;
    out.(names{k}).Time = el.Time;
    out.(names{k}).Data = el.Data;
end
end

% =========================================================================
% 3D Solar Tracker with Sun, Sunlight Cone, Ground Shadow & Locked Camera
% =========================================================================

function h = localSetupTracker3d(ax, simData)
hold(ax, 'on');
axis(ax, 'equal');
grid(ax, 'on');
xlim(ax, [-2.7 2.7]);
ylim(ax, [-2.7 2.7]);
zlim(ax, [0 3.75]);
view(ax, 142, 23);
xlabel(ax, 'East (m)', 'FontSize', 8.5);
ylabel(ax, 'North (m)', 'FontSize', 8.5);
zlabel(ax, 'Up (m)', 'FontSize', 8.5);
set(ax, 'Box', 'on', 'Color', [0.94 0.975 1.0], 'FontSize', 8.5);

% Ground plane & compass rose
hGround = patch(ax, [-2.6 2.6 2.6 -2.6], [-2.6 -2.6 2.6 2.6], [0 0 0 0], ...
    [0.91 0.935 0.89], 'EdgeColor', [0.76 0.79 0.75]);
th = linspace(0, 2 * pi, 72);
plot3(ax, 1.85 * cos(th), 1.85 * sin(th), 0.004 * ones(size(th)), '-', 'Color', [0.52 0.56 0.60]);
text(ax, 0, 2.12, 0.04, 'N (0°)', 'HorizontalAlignment', 'center', 'FontWeight', 'bold', 'Color', [0.76 0.12 0.12], 'FontSize', 9);
text(ax, 2.12, 0, 0.04, 'E (90°)', 'HorizontalAlignment', 'center', 'FontWeight', 'bold', 'FontSize', 9);
text(ax, 0, -2.12, 0.04, 'S', 'HorizontalAlignment', 'center', 'FontSize', 8.5);
text(ax, -2.12, 0, 0.04, 'W', 'HorizontalAlignment', 'center', 'FontSize', 8.5);

% Real-time projected ground shadows (pedestal + tilted panel) at z = 0.008 m
h.poleShadow = patch(ax, [0 0 0 0], [0 0 0 0], 0.007 * ones(1, 4), ...
    [0.24 0.27 0.30], 'FaceAlpha', 0.32, 'EdgeColor', 'none');
h.panelShadow = patch(ax, [0 0 0 0], [0 0 0 0], 0.009 * ones(1, 4), ...
    [0.16 0.20 0.26], 'FaceAlpha', 0.40, 'EdgeColor', [0.22 0.26 0.32], 'EdgeAlpha', 0.25);

% Static pedestal & BLUE Azimuth 100:1 Worm Gearbox + DC motor on slew drive
localDrawBox(ax, [0 0 0.07], [0.75 0.75 0.14], [0.60 0.62 0.65]);
localDrawCylinder(ax, [0 0 0.14], 0.10, 0.76, [0.38 0.42 0.47]);
localDrawCylinder(ax, [0 0 0.86], 0.20, 0.18, [0.08 0.36 0.64]);
[my, mz, mx] = cylinder(0.09, 12);
surf(ax, mx * 0.32 - 0.48, my, mz + 0.95, 'FaceColor', [0.16 0.22 0.32], 'EdgeColor', 'none');

% Static callout line to Azimuth 100:1 Gearbox
plot3(ax, -0.30, 0, 0.95, 'o', 'MarkerSize', 5.5, 'MarkerFaceColor', [0.00 0.45 0.74], 'MarkerEdgeColor', 'w');
plot3(ax, [-0.30 -1.85], [0 -0.25], [0.95 0.45], '-', 'Color', [0.00 0.45 0.74], 'LineWidth', 1.6);
text(ax, -1.85, -0.25, 0.45, 'Azimuth Gearbox 100:1', 'FontSize', 7.8, 'FontWeight', 'bold', ...
    'Color', [0.00 0.42 0.74], 'BackgroundColor', [1 1 1], 'EdgeColor', [0.00 0.45 0.74], 'Margin', 2);

% --- GPU hgtransform 1: Rotating Azimuth U-Yoke + ORANGE Elevation 150:1 Gearbox ---
h.pivotZ = 1.32;
h.tYoke = hgtransform('Parent', ax);
localDrawBox(h.tYoke, [0 0 1.06], [1.14 0.13 0.08], [0.28 0.34 0.42]);
localDrawBox(h.tYoke, [-0.54 0 1.21], [0.07 0.11 0.32], [0.28 0.34 0.42]);
localDrawBox(h.tYoke, [ 0.54 0 1.21], [0.07 0.11 0.32], [0.28 0.34 0.42]);
localDrawBox(h.tYoke, [0 0 h.pivotZ], [1.26 0.06 0.06], [0.70 0.72 0.75]);
localDrawBox(h.tYoke, [-0.63 0 h.pivotZ], [0.16 0.20 0.20], [0.85 0.33 0.10]);
localDrawBox(h.tYoke, [-0.63 -0.21 h.pivotZ + 0.06], [0.13 0.26 0.13], [0.22 0.26 0.34]);

% Dynamic callout leader line tracking Elevation 150:1 Gearbox
h.elCalloutDot = plot3(ax, -0.63, 0, h.pivotZ, 'o', 'MarkerSize', 5.5, ...
    'MarkerFaceColor', [0.85 0.33 0.10], 'MarkerEdgeColor', 'w');
h.elCalloutLine = plot3(ax, [-0.63 -1.85], [0 0.55], [h.pivotZ 2.25], '-', ...
    'Color', [0.85 0.33 0.10], 'LineWidth', 1.6);
text(ax, -1.85, 0.55, 2.25, 'Elevation Gearbox 150:1', 'FontSize', 7.8, 'FontWeight', 'bold', ...
    'Color', [0.85 0.33 0.10], 'BackgroundColor', [1 1 1], 'EdgeColor', [0.85 0.33 0.10], 'Margin', 2);

% --- GPU hgtransform 2: Tilting PV Panel (1.0 x 1.6 m) + Cell Grid + LDR + Normal ---
h.tPanel = hgtransform('Parent', ax);
localDrawBox(h.tPanel, [0 0 0], [1.04 1.64 0.05], [0.76 0.79 0.82]);
w = 0.98;
len = 1.58;
h.panelCornersLocal = [-0.52 -0.82 0; 0.52 -0.82 0; 0.52 0.82 0; -0.52 0.82 0];
h.cellsPatch = patch('Parent', h.tPanel, ...
    'Vertices', [-w/2 -len/2 0.028; w/2 -len/2 0.028; w/2 len/2 0.028; -w/2 len/2 0.028], ...
    'Faces', [1 2 3 4], 'FaceColor', [0.07 0.22 0.52], ...
    'EdgeColor', [0.86 0.90 0.94], 'LineWidth', 1.1, 'SpecularStrength', 0.9);
gx = linspace(-w/2, w/2, 5);
gy = linspace(-len/2, len/2, 7);
for i = 2:numel(gx) - 1
    line([gx(i) gx(i)], [-len/2 len/2], [0.031 0.031], ...
        'Parent', h.tPanel, 'Color', [0.72 0.82 0.95], 'LineWidth', 0.65);
end
for j = 2:numel(gy) - 1
    line([-w/2 w/2], [gy(j) gy(j)], [0.031 0.031], ...
        'Parent', h.tPanel, 'Color', [0.72 0.82 0.95], 'LineWidth', 0.65);
end
localDrawBox(h.tPanel, [0.35 -0.75 0.05], [0.10 0.10 0.08], [0.12 0.65 0.30]);
line([0 0], [0 0], [0.03 0.95], 'Parent', h.tPanel, 'Color', [0.08 0.68 0.28], 'LineWidth', 2.6);

% --- Sky Arc, Glowing 3D Sun Sphere & Translucent Golden Sunlight Cone ---
h.rSky = 2.25;
h.skyArc = plot3(ax, NaN, NaN, NaN, '--', 'Color', [0.92 0.58 0.10], 'LineWidth', 1.4);

h.tSun = hgtransform('Parent', ax);
[sx, sy, sz] = sphere(12);
hSunCore = surf(sx * 0.18, sy * 0.18, sz * 0.18, 'Parent', h.tSun, ...
    'FaceColor', [1.0 0.86 0.16], 'EdgeColor', 'none');
hSunHalo = surf(sx * 0.27, sy * 0.27, sz * 0.27, 'Parent', h.tSun, ...
    'FaceColor', [1.0 0.80 0.12], 'FaceAlpha', 0.28, 'EdgeColor', 'none');

h.tCone = hgtransform('Parent', ax);
[cx, cy, cz] = cylinder([0.52 0.14], 12);
hConeSurf = surf(cx, cy, cz * h.rSky, 'Parent', h.tCone, ...
    'FaceColor', [1.0 0.88 0.28], 'FaceAlpha', 0.18, 'EdgeColor', 'none');
h.sunRay = line(ax, [0 0], [0 0], [h.pivotZ h.pivotZ], ...
    'Color', [1.0 0.72 0.05], 'LineWidth', 2.2);

% Wind gust arrows
h.windLines = gobjects(3, 1);
for k = 1:3
    yOff = (k - 2) * 0.65;
    h.windLines(k) = quiver3(ax, -2.0, yOff, 1.55, 1.0, 0, 0, 0, ...
        'Color', [0.05 0.58 0.86], 'LineWidth', 2.2, 'MaxHeadSize', 0.45, 'Visible', 'off');
end

% Static infinite lights (zero per-frame WebGL shader recompilation!)
light(ax, 'Position', [3 -2 4], 'Style', 'infinite', 'Color', [1.0 0.97 0.90]);
light(ax, 'Position', [-3 -2 2], 'Style', 'infinite', 'Color', [0.38 0.42 0.50]);
lighting(ax, 'gouraud');

set([hGround, h.poleShadow, h.panelShadow, hSunCore, hSunHalo, hConeSurf], ...
    'FaceLighting', 'none');

h.title = title(ax, simData.title, 'FontSize', 10.0, 'FontWeight', 'bold');
localLockAxes3d(ax, true);
h.ax = ax;
end

function localLockAxes3d(ax, allowRotate)
axis(ax, 'vis3d');
set(ax, 'XLimMode', 'manual', 'YLimMode', 'manual', 'ZLimMode', 'manual', ...
    'CameraPositionMode', 'manual', 'CameraTargetMode', 'manual', ...
    'CameraViewAngleMode', 'manual', 'DataAspectRatioMode', 'manual', ...
    'PlotBoxAspectRatioMode', 'manual');
try %#ok<TRYNC>
    axtoolbar(ax, {});
    if ~allowRotate
        disableDefaultInteractivity(ax);
    end
end
end

function localRefreshSkyArc(ht, d)
dayMask = d.sunEl > 0;
if any(dayMask)
    pts = ht.rSky * d.sunVec(dayMask, :) + [0, 0, ht.pivotZ];
    pts = pts(1:4:end, :);
    set(ht.skyArc, 'XData', pts(:, 1), 'YData', pts(:, 2), 'ZData', pts(:, 3), 'Visible', 'on');
else
    set(ht.skyArc, 'Visible', 'off');
end
end

% =========================================================================
% GPU-accelerated 3D DC Motor + Worm Screw + Toothed Worm Wheel Cutaway
% =========================================================================

function g = localSetupGearbox3d(ax, titleStr, accentColor)
hold(ax, 'on');
axis(ax, 'equal');
grid(ax, 'on');
xlim(ax, [-2.25 1.35]);
ylim(ax, [-1.15 1.15]);
zlim(ax, [-1.05 1.58]);
view(ax, 24, 22);
set(ax, 'XTick', [], 'YTick', [], 'ZTick', [], 'Box', 'on', 'Color', [0.98 0.985 0.995]);
title(ax, titleStr, 'FontSize', 9.5, 'FontWeight', 'bold', 'Color', accentColor);
g.badge = subtitle(ax, 'READY', 'FontSize', 8.5, 'FontWeight', 'bold', ...
    'FontName', 'Consolas', 'Color', [0.22 0.26 0.32]);

wormZ = 0.98;
[cy, cz, cx] = cylinder(0.34, 14);
surf(ax, cx * 1.25 - 2.10, cy, cz + wormZ, 'FaceColor', [0.24 0.28 0.35], 'EdgeColor', 'none');
patch(ax, -2.10 * ones(1, size(cy, 2)), cy(1, :), cz(1, :) + wormZ, [0.18 0.21 0.26], 'EdgeColor', 'none');
patch(ax, -0.85 * ones(1, size(cy, 2)), cy(1, :), cz(1, :) + wormZ, [0.55 0.58 0.62], 'EdgeColor', 'none');

[ry, rz, rx] = cylinder(0.365, 14);
g.glowRing = surf(ax, rx * 0.16 - 1.03, ry, rz + wormZ, ...
    'FaceColor', [0.15 0.72 0.30], 'EdgeColor', 'none');

[sy, sz, sx] = cylinder(0.085, 10);
surf(ax, sx * 1.70 - 0.85, sy, sz + wormZ, 'FaceColor', [0.76 0.78 0.81], 'EdgeColor', 'none');

g.wormZ = wormZ;
g.tWorm = hgtransform('Parent', ax);
spokeAngles = [0, pi/2, pi, 3*pi/2];
for k = 1:4
    if k == 1
        col = [1.0 0.72 0.05];
        lw = 3.2;
    else
        col = [0.25 0.30 0.38];
        lw = 2.0;
    end
    line([-0.68 -0.68], [0 0.29 * cos(spokeAngles(k))], [0 0.29 * sin(spokeAngles(k))], ...
        'Parent', g.tWorm, 'Color', col, 'LineWidth', lw);
end
tH = linspace(0, 5 * 2 * pi, 72);
line(linspace(-0.52, 0.52, numel(tH)), 0.18 * cos(tH), 0.18 * sin(tH), ...
    'Parent', g.tWorm, 'Color', [0.88 0.56 0.10], 'LineWidth', 2.8);

g.tWheel = hgtransform('Parent', ax);
[Vg, Fg] = localGearWheelMesh(24, 0.72, 0.84, 0.24);
patch('Parent', g.tWheel, 'Vertices', Vg, 'Faces', Fg, ...
    'FaceColor', [0.74 0.78 0.84], 'EdgeColor', [0.36 0.40 0.46], 'LineWidth', 0.45);
line([0 0], [-0.145 -0.145], [0 0.70], 'Parent', g.tWheel, 'Color', accentColor, 'LineWidth', 3.4);

[hx, hz, hy] = cylinder(0.16, 12);
surf(ax, hx, hy * 0.42 - 0.21, hz, 'FaceColor', [0.30 0.34 0.40], 'EdgeColor', 'none');
line(ax, [0 0], [-0.15 -0.15], [0.86 0.96], 'Color', [0.5 0.5 0.5], 'LineWidth', 1.4);

text(ax, -1.60, 0, 1.46, 'Motor DC 24V', 'FontSize', 7.2, 'FontWeight', 'bold', ...
    'Color', [0.20 0.24 0.32], 'HorizontalAlignment', 'center');
text(ax, 0.22, 0, 1.46, 'Worm Screw', 'FontSize', 7.2, 'FontWeight', 'bold', ...
    'Color', [0.72 0.42 0.04], 'HorizontalAlignment', 'center');
text(ax, 0.90, 0, -0.94, 'Worm Wheel', 'FontSize', 7.2, 'FontWeight', 'bold', ...
    'Color', accentColor, 'HorizontalAlignment', 'center');

light(ax, 'Position', [2 -3 3], 'Style', 'infinite');
lighting(ax, 'gouraud');
set(g.glowRing, 'FaceLighting', 'none');
localLockAxes3d(ax, false);
end

function localUpdateGearbox3d(g, thetaMotorRad, thetaLoadDeg, rpm, currentA, currentLimit, updateText)
set(g.tWorm, 'Matrix', makehgtform('translate', [0 0 g.wormZ], 'xrotate', thetaMotorRad));
set(g.tWheel, 'Matrix', makehgtform('yrotate', deg2rad(thetaLoadDeg)));

if ~updateText
    return;
end

ratio = min(abs(currentA) / max(currentLimit, 1e-6), 1.0);
if ratio >= 0.90
    glowCol = [0.92 0.16 0.14];
    stateTxt = sprintf('5 A CURRENT LIMIT! (%+.0f RPM)', rpm);
    txtCol = [0.82 0.12 0.10];
elseif abs(rpm) > 40 && abs(currentA) > 0.55 && sign(rpm) * sign(currentA) < 0
    glowCol = [0.96 0.62 0.08];
    stateTxt = sprintf('BRAKING (%+.0f RPM)', rpm);
    txtCol = [0.80 0.45 0.04];
elseif abs(rpm) > 15
    glowCol = [0.96 0.68 0.12];
    stateTxt = sprintf('SLEWING (%+.0f RPM)', rpm);
    txtCol = [0.00 0.42 0.68];
else
    glowCol = [0.14 0.70 0.30];
    stateTxt = sprintf('HOLDING (%.2f A)', abs(currentA));
    txtCol = [0.10 0.55 0.24];
end
set(g.glowRing, 'FaceColor', glowCol);
set(g.badge, 'String', stateTxt, 'Color', txtCol);
end

% =========================================================================
% Right-side oscilloscope plots (downsampled traces + manual limits)
% =========================================================================

function p = localSetupScopePlots(axAng, axVlt, axCur, d)
tEnd = d.time(end);
sub = unique([1:5:numel(d.time), numel(d.time)]);
yLimAng = localAngleYLim(d);

hold(axAng, 'on');
grid(axAng, 'on');
p.azLine = plot(axAng, d.time(sub), d.azDeg(sub), '-', 'Color', [0.00 0.45 0.74], 'LineWidth', 1.5);
p.azRefLine = plot(axAng, d.time(sub), d.azRef(sub), '--', 'Color', [0.00 0.45 0.74], 'LineWidth', 1.0);
p.elLine = plot(axAng, d.time(sub), d.tiltDeg(sub), '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.5);
p.elRefLine = plot(axAng, d.time(sub), d.tiltRef(sub), '--', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.0);
p.curAng = line(axAng, [0 0], yLimAng, 'Color', [0.88 0.12 0.12], 'LineWidth', 1.5);
xlim(axAng, [0 tEnd]);
ylim(axAng, yLimAng);
set(axAng, 'XLimMode', 'manual', 'YLimMode', 'manual');
ylabel(axAng, 'Angle (deg)');
title(axAng, 'Panel Angle (Solid) vs Sun Target (Dashed)');
legend(axAng, [p.azLine, p.elLine], {'Azimuth', 'Tilt'}, 'Location', 'northeast');

hold(axVlt, 'on');
grid(axVlt, 'on');
p.azVLine = plot(axVlt, d.time(sub), d.azV(sub), '-', 'Color', [0.00 0.45 0.74], 'LineWidth', 1.4);
p.elVLine = plot(axVlt, d.time(sub), d.tiltV(sub), '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.4);
p.azBemfLine = plot(axVlt, d.time(sub), d.azBemf(sub), ':', 'Color', [0.00 0.45 0.74], 'LineWidth', 1.3);
p.elBemfLine = plot(axVlt, d.time(sub), d.elBemf(sub), ':', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.3);
p.vBusPos = line(axVlt, [0 tEnd], [d.vBus d.vBus], 'LineStyle', ':', 'Color', [0.2 0.2 0.2], 'HandleVisibility', 'off');
p.vBusNeg = line(axVlt, [0 tEnd], [-d.vBus -d.vBus], 'LineStyle', ':', 'Color', [0.2 0.2 0.2], 'HandleVisibility', 'off');
p.curVlt = line(axVlt, [0 0], [-26 26], 'Color', [0.88 0.12 0.12], 'LineWidth', 1.5);
xlim(axVlt, [0 tEnd]);
ylim(axVlt, [-26 26]);
set(axVlt, 'XLimMode', 'manual', 'YLimMode', 'manual');
ylabel(axVlt, 'Voltage (V)');
title(axVlt, 'Armature Voltage (Solid) & Back-EMF (Dotted)');
legend(axVlt, [p.azVLine, p.elVLine, p.azBemfLine], {'Az V', 'El V', 'Back-EMF'}, 'Location', 'northeast');

hold(axCur, 'on');
grid(axCur, 'on');
p.azILine = plot(axCur, d.time(sub), d.azI(sub), '-', 'Color', [0.00 0.45 0.74], 'LineWidth', 1.5);
p.elILine = plot(axCur, d.time(sub), d.tiltI(sub), '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.5);
p.iCeilPos = line(axCur, [0 tEnd], [d.currentLimit d.currentLimit], 'LineStyle', ':', 'Color', [0.85 0.12 0.12]);
p.iCeilNeg = line(axCur, [0 tEnd], [-d.currentLimit -d.currentLimit], 'LineStyle', ':', 'Color', [0.85 0.12 0.12]);
text(axCur, 0.25, d.currentLimit + 0.35, '5 A ceiling', 'Color', [0.85 0.12 0.12], 'FontSize', 8);
p.curCur = line(axCur, [0 0], [-5.8 5.8], 'Color', [0.88 0.12 0.12], 'LineWidth', 1.5);
xlim(axCur, [0 tEnd]);
ylim(axCur, [-5.8 5.8]);
set(axCur, 'XLimMode', 'manual', 'YLimMode', 'manual');
xlabel(axCur, 'Simulation Time (s)');
ylabel(axCur, 'Current (A)');
title(axCur, 'Armature Current & 5 A Driver Ceiling');
legend(axCur, [p.azILine, p.elILine], {'Az I (A)', 'El I (A)'}, 'Location', 'northeast');

for axS = [axAng, axVlt, axCur]
    try %#ok<TRYNC>
        axtoolbar(axS, {});
        disableDefaultInteractivity(axS);
    end
end

p.axAng = axAng;
p.axVlt = axVlt;
p.axCur = axCur;
end

function localRefreshScopes(p, d)
tEnd = d.time(end);
sub = unique([1:5:numel(d.time), numel(d.time)]);
yLimAng = localAngleYLim(d);

set(p.azLine, 'XData', d.time(sub), 'YData', d.azDeg(sub));
set(p.azRefLine, 'XData', d.time(sub), 'YData', d.azRef(sub));
set(p.elLine, 'XData', d.time(sub), 'YData', d.tiltDeg(sub));
set(p.elRefLine, 'XData', d.time(sub), 'YData', d.tiltRef(sub));
set(p.curAng, 'YData', yLimAng);
xlim(p.axAng, [0 tEnd]);
ylim(p.axAng, yLimAng);
set(p.axAng, 'XLimMode', 'manual', 'YLimMode', 'manual');

set(p.azVLine, 'XData', d.time(sub), 'YData', d.azV(sub));
set(p.elVLine, 'XData', d.time(sub), 'YData', d.tiltV(sub));
set(p.azBemfLine, 'XData', d.time(sub), 'YData', d.azBemf(sub));
set(p.elBemfLine, 'XData', d.time(sub), 'YData', d.elBemf(sub));
set(p.vBusPos, 'XData', [0 tEnd]);
set(p.vBusNeg, 'XData', [0 tEnd]);
xlim(p.axVlt, [0 tEnd]);
set(p.axVlt, 'XLimMode', 'manual', 'YLimMode', 'manual');

set(p.azILine, 'XData', d.time(sub), 'YData', d.azI(sub));
set(p.elILine, 'XData', d.time(sub), 'YData', d.tiltI(sub));
set(p.iCeilPos, 'XData', [0 tEnd]);
set(p.iCeilNeg, 'XData', [0 tEnd]);
xlim(p.axCur, [0 tEnd]);
set(p.axCur, 'XLimMode', 'manual', 'YLimMode', 'manual');
end

function yLim = localAngleYLim(d)
allAng = [d.azDeg(:); d.tiltDeg(:); d.azRef(:); d.tiltRef(:)];
lo = floor((min(allAng) - 10) / 10) * 10;
hi = ceil((max(allAng) + 12) / 10) * 10;
yLim = [lo, max(hi, lo + 20)];
end

% =========================================================================
% Geometry primitives
% =========================================================================

function [R_az, R_panel] = localTrackerRotations(azDeg, tiltDeg)
u = [cosd(azDeg); -sind(azDeg); 0];
h = [sind(azDeg); cosd(azDeg); 0];
R_az = [u, h, [0; 0; 1]];
nVec = [sind(tiltDeg) * sind(azDeg); sind(tiltDeg) * cosd(azDeg); cosd(tiltDeg)];
v = [cosd(tiltDeg) * sind(azDeg); cosd(tiltDeg) * cosd(azDeg); -sind(tiltDeg)];
R_panel = [u, v, nVec];
end

function M = localAlignZTransform(originPt, dirVec)
d = dirVec(:) / max(norm(dirVec), 1e-9);
if abs(d(3)) < 0.9
    ref = [0; 0; 1];
else
    ref = [1; 0; 0];
end
b1 = cross(ref, d);
b1 = b1 / norm(b1);
b2 = cross(d, b1);
M = eye(4);
M(1:3, 1:3) = [b1, b2, d];
M(1:3, 4) = originPt(:);
end

function localDrawBox(parent, center, dims, color)
hx = dims(1) / 2;
hy = dims(2) / 2;
hz = dims(3) / 2;
V = [-hx -hy -hz; hx -hy -hz; hx hy -hz; -hx hy -hz; ...
     -hx -hy  hz; hx -hy  hz; hx hy  hz; -hx hy  hz] + center;
F = [1 2 3 4; 5 6 7 8; 1 2 6 5; 2 3 7 6; 3 4 8 7; 4 1 5 8];
patch('Parent', parent, 'Vertices', V, 'Faces', F, 'FaceColor', color, ...
    'EdgeColor', [0.22 0.24 0.28], 'LineWidth', 0.55);
end

function localDrawCylinder(parent, baseCenter, radius, height, color)
[cx, cy, cz] = cylinder(radius, 14);
surf(cx + baseCenter(1), cy + baseCenter(2), cz * height + baseCenter(3), ...
    'Parent', parent, 'FaceColor', color, 'EdgeColor', 'none');
patch('Parent', parent, ...
    'XData', cx(2, :) + baseCenter(1), ...
    'YData', cy(2, :) + baseCenter(2), ...
    'ZData', (baseCenter(3) + height) * ones(1, size(cx, 2)), ...
    'FaceColor', color, 'EdgeColor', 'none');
end

function [V, F] = localGearWheelMesh(nTeeth, rRoot, rTip, thickness)
nPts = nTeeth * 4;
angles = linspace(0, 2 * pi, nPts + 1);
angles(end) = [];
radii = zeros(1, nPts);
for k = 1:nPts
    phase = mod(k - 1, 4);
    if phase == 1 || phase == 2
        radii(k) = rTip;
    else
        radii(k) = rRoot;
    end
end
x = radii .* sin(angles);
z = radii .* cos(angles);
yFront = -thickness / 2 * ones(1, nPts);
yBack = thickness / 2 * ones(1, nPts);
V = [x(:), yFront(:), z(:); x(:), yBack(:), z(:); 0, -thickness/2, 0; 0, thickness/2, 0];
cFront = 2 * nPts + 1;
cBack = 2 * nPts + 2;
F = zeros(4 * nPts, 3);
row = 0;
for k = 1:nPts
    kn = mod(k, nPts) + 1;
    row = row + 1;
    F(row, :) = [cFront, k, kn];
    row = row + 1;
    F(row, :) = [cBack, nPts + kn, nPts + k];
    row = row + 1;
    F(row, :) = [k, nPts + k, nPts + kn];
    row = row + 1;
    F(row, :) = [k, nPts + kn, kn];
end
end
