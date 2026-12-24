function out = supervised_targets(time, sun, cloudCover, cfg)
% SUPERVISED_TARGETS  Panel commands of the mode logic over a time vector.
%
%   OUT = SUPERVISED_TARGETS(TIME, SUN, CLOUD_COVER, CFG) calls
%   TRACKER_MODE_LOGIC at every sample and returns the commanded panel angles.
%   SUN is the struct array from SOLAR_POSITION and CFG is PROJECT_CONFIG().
%
%   The command moves at most cfg.tracker.designSlewRate (deg/s) and only
%   while the mode logic enables the motors. The panel is assumed to follow
%   the previous command; the closed loop is simulated separately.
%
%   The tilt command stops 1 deg inside the mechanical limit, so that the
%   closed loop's overshoot does not pass the limit.
%
%   OUT fields: azimuth, tilt (deg), mode, motorsEnabled. The azimuth is
%   continuous (not wrapped to 0..360), so passing north does not become a
%   full turn. This assumes a slew drive without an end stop.
%
%   See also TRACKER_MODE_LOGIC, RUN_WEATHER_SCENARIOS.

% AI-assisted: implementation drafted with Claude Code. Author review pending.

arguments
    time (:, 1) datetime
    sun (:, 1) struct
    cloudCover (:, 1) double
    cfg (1, 1) struct
end

n = numel(time);
if numel(sun) ~= n || numel(cloudCover) ~= n
    error('supervised_targets:SizeMismatch', ...
        'Time, sun, and cloud cover must have the same length.');
end

panel.azimuth = cfg.tracker.azimuth.stowAngle;
panel.tilt = cfg.tracker.elevation.stowAngle;

out.azimuth = zeros(n, 1);
out.tilt = zeros(n, 1);
out.mode = strings(n, 1);
out.motorsEnabled = false(n, 1);

state = [];
for k = 1:n
    [command, state] = tracker_mode_logic(state, sun(k), panel, ...
        'cloudCover', cloudCover(k), ...
        'cloudCoverThreshold', cfg.weather.cloudHoldThreshold, ...
        'deadbandAzimuth', cfg.tracker.azimuth.deadband, ...
        'deadbandTilt', cfg.tracker.elevation.deadband, ...
        'maxTilt', cfg.tracker.elevation.maxAngle - 1, ...
        'stowAzimuth', cfg.tracker.azimuth.stowAngle, ...
        'stowTilt', cfg.tracker.elevation.stowAngle);

    if command.motorsEnabled
        if k == 1
            dt = 0;
        else
            dt = seconds(time(k) - time(k - 1));
        end
        limit = cfg.tracker.designSlewRate * dt;
        step = mod(command.targetAzimuth - panel.azimuth + 180, 360) - 180;
        panel.azimuth = panel.azimuth + min(max(step, -limit), limit);
        step = command.targetTilt - panel.tilt;
        panel.tilt = panel.tilt + min(max(step, -limit), limit);
    end

    out.azimuth(k) = panel.azimuth;
    out.tilt(k) = panel.tilt;
    out.mode(k) = command.mode;
    out.motorsEnabled(k) = command.motorsEnabled;
end
end
