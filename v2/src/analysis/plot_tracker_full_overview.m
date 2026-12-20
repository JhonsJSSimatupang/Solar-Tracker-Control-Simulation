function fig = plot_tracker_full_overview(options)
% PLOT_TRACKER_FULL_OVERVIEW  Annotated 3D full-system overview with gearbox callouts.
%
%   FIG = PLOT_TRACKER_FULL_OVERVIEW() creates a high-resolution mechanical
%   and electromechanical overview figure of the dual-axis solar tracker
%   showing the full 3D assembly with leader lines to every subsystem (PV
%   panel, 4-quadrant LDR sensor, Elevation 150:1 gearbox + DC motor,
%   Azimuth U-yoke, Azimuth 100:1 gearbox + DC motor, pedestal & base) plus
%   linked cutaway zoom boxes for both worm-gearbox drive assemblies.
%
%   PLOT_TRACKER_FULL_OVERVIEW(Name, Value) configures:
%       AzimuthDeg    panel azimuth angle for illustration (default 77 deg)
%       TiltDeg       panel tilt angle for illustration (default 33 deg)
%       WriteFile     save results/figures/tracker_full_overview.png (default true)
%       Visible       display the figure window (default true)
%
%   Example:
%       plot_tracker_full_overview
%       plot_tracker_full_overview('Visible', false, 'WriteFile', true)
%
%   See also ANIMATE_MOTOR_GEARBOX_3D, ANIMATE_SOLAR_TRACKER_3D.

% AI-assisted: full-assembly 3D geometry and annotated callout diagram
% drafted with Antigravity.

arguments
    options.AzimuthDeg (1, 1) double = 77
    options.TiltDeg (1, 1) double = 33
    options.WriteFile (1, 1) logical = true
    options.Visible (1, 1) logical = true
end

projectRoot = fileparts(fileparts(fileparts(mfilename('fullpath'))));
addpath(genpath(fullfile(projectRoot, 'src')));

if options.Visible, visStr = 'on'; else, visStr = 'off'; end
fig = figure('Name', 'Dual-Axis Solar Tracker — Full Mechanical & Gearbox Overview', ...
    'Color', 'w', 'Visible', visStr, 'NumberTitle', 'off', ...
    'Position', [40 40 1480 840]);
try %#ok<TRYNC>
    theme(fig, 'light');
end

%% Title banner at top of figure
annotation(fig, 'textbox', [0.02 0.935 0.96 0.055], ...
    'String', 'Dual-Axis Solar Tracker — Gambaran Lengkap Mekanik, Motor DC 24 V & Lokasi Worm Gearbox', ...
    'FontSize', 14, 'FontWeight', 'bold', 'HorizontalAlignment', 'center', ...
    'VerticalAlignment', 'middle', 'EdgeColor', 'none', 'Color', [0.10 0.14 0.22]);

%% Axes layout: Large 3D Full Assembly (left) + Detail A Elevation Gearbox (top-right) + Detail B Azimuth Gearbox (bottom-right)
axMain = axes(fig, 'Position', [0.03 0.12 0.59 0.80]);
axDetEl = axes(fig, 'Position', [0.665 0.545 0.315 0.355]);
axDetAz = axes(fig, 'Position', [0.665 0.135 0.315 0.355]);

%% ========================================================================
% 1. FULL 3D SOLAR TRACKER ASSEMBLY WITH MOUNTED MOTORS, GEARBOXES & LDR
% =========================================================================
hold(axMain, 'on'); axis(axMain, 'equal'); grid(axMain, 'on');
xlim(axMain, [-2.8 2.8]); ylim(axMain, [-2.8 2.8]); zlim(axMain, [0 3.35]);
view(axMain, 146, 20);
xlabel(axMain, 'East (+X, m)'); ylabel(axMain, 'North (+Y, m)'); zlabel(axMain, 'Up (+Z, m)');
set(axMain, 'Box', 'on', 'Color', [0.96 0.98 1.0]);

% Ground & compass
patch(axMain, [-2.6 2.6 2.6 -2.6], [-2.6 -2.6 2.6 2.6], [0 0 0 0], ...
    [0.92 0.94 0.91], 'EdgeColor', [0.78 0.80 0.77], 'FaceLighting', 'none');
th = linspace(0, 2*pi, 120);
plot3(axMain, 1.85*cos(th), 1.85*sin(th), 0.01*ones(size(th)), '-', 'Color', [0.5 0.55 0.6]);
text(axMain, 0, 2.15, 0.05, 'N (0°)', 'HorizontalAlignment', 'center', 'FontWeight', 'bold', 'Color', [0.75 0.12 0.12], 'FontSize', 10);
text(axMain, 2.15, 0, 0.05, 'E (90°)', 'HorizontalAlignment', 'center', 'FontWeight', 'bold', 'FontSize', 10);
text(axMain, 0, -2.15, 0.05, 'S (180°)', 'HorizontalAlignment', 'center', 'FontSize', 9);
text(axMain, -2.15, 0, 0.05, 'W (270°)', 'HorizontalAlignment', 'center', 'FontSize', 9);

% Concrete foundation + vertical steel pedestal
localDrawBox(axMain, [0 0 0.09], [0.88 0.88 0.18], eye(3), [0.60 0.62 0.65]);
localDrawCylinder(axMain, [0 0 0.18], 0.115, 0.76, [0.40 0.44 0.49]);

% --- AZIMUTH GEARBOX (100:1) + HORIZONTAL 24V DC MOTOR ON SLEW DRIVE ---
azGearZ = 0.96;
% Blue-trimmed slew-drive worm-gearbox housing at top of pedestal
localDrawCylinder(axMain, [0 0 azGearZ - 0.10], 0.23, 0.20, [0.08 0.36 0.64]);
% Side-mounted Azimuth 24 V DC Motor coupled into the 100:1 worm gearbox
localDrawHorizCylinder(axMain, [-0.56, 0.0, azGearZ], 0.105, 0.38, [0.16 0.22 0.32], [1 0 0]);
% Motor collar ring (blue highlight)
localDrawHorizCylinder(axMain, [-0.24, 0.0, azGearZ], 0.115, 0.05, [0.00 0.52 0.85], [1 0 0]);
azGearPt = [-0.36, 0.0, azGearZ]; % exact 3D anchor for callout leader line

% --- ROTATING AZIMUTH U-YOKE (rotates with AzimuthDeg) ---
az = options.AzimuthDeg;
tilt = options.TiltDeg;
pivotZ = 1.48;
[R_az, R_panel, nVec] = localTrackerRotations(az, tilt);

localDrawBox(axMain, [0 0 1.13], [1.22 0.15 0.09], R_az, [0.30 0.36 0.44]);
localDrawBox(axMain, (R_az * [-0.57; 0; 0])' + [0 0 1.33], [0.08 0.13 0.38], R_az, [0.30 0.36 0.44]);
localDrawBox(axMain, (R_az * [ 0.57; 0; 0])' + [0 0 1.33], [0.08 0.13 0.38], R_az, [0.30 0.36 0.44]);
localDrawBox(axMain, [0 0 pivotZ], [1.34 0.065 0.065], R_az, [0.72 0.75 0.78]);

% --- ELEVATION GEARBOX (150:1) + 24V DC MOTOR MOUNTED ON YOKE PIVOT ---
% Orange-trimmed 150:1 worm-gearbox housing on the -u arm (visible facing camera!)
elGearLocal = [-0.67; 0; 0];
elGearPt = (R_az * elGearLocal)' + [0 0 pivotZ];
localDrawBox(axMain, elGearPt, [0.17 0.24 0.24], R_az, [0.85 0.33 0.10]);
% Elevation 24 V DC Motor extending along -h (back/side of gearbox)
elMotorAxis = (R_az * [0; -1; 0])';
elMotorStart = elGearPt + (R_az * [-0.01; -0.10; 0.09])';
localDrawHorizCylinder(axMain, elMotorStart, 0.095, 0.36, [0.22 0.26 0.34], elMotorAxis);
localDrawHorizCylinder(axMain, elMotorStart, 0.105, 0.05, [0.95 0.45 0.10], elMotorAxis);

% --- PV PANEL (1.0 m x 1.6 m) + SOLAR CELL GRID + 4-QUADRANT LDR SENSOR ---
localDrawBox(axMain, [0 0 pivotZ], [1.06 1.66 0.055], R_panel, [0.76 0.79 0.82]);
w = 1.00; len = 1.60;
localCells = [-w/2 -len/2 0.030; w/2 -len/2 0.030; w/2 len/2 0.030; -w/2 len/2 0.030];
patch(axMain, 'Vertices', (R_panel * localCells')' + [0 0 pivotZ], 'Faces', [1 2 3 4], ...
    'FaceColor', [0.06 0.18 0.44], 'EdgeColor', [0.86 0.89 0.93], 'LineWidth', 1.2);
gx = linspace(-w/2, w/2, 5); gy = linspace(-len/2, len/2, 7);
for i = 2:numel(gx)-1
    pts = (R_panel * [gx(i) gx(i); -len/2 len/2; 0.033 0.033])' + [0 0 pivotZ];
    plot3(axMain, pts(:,1), pts(:,2), pts(:,3), '-', 'Color', [0.68 0.78 0.92], 'LineWidth', 0.7);
end
for j = 2:numel(gy)-1
    pts = (R_panel * [-w/2 w/2; gy(j) gy(j); 0.033 0.033])' + [0 0 pivotZ];
    plot3(axMain, pts(:,1), pts(:,2), pts(:,3), '-', 'Color', [0.68 0.78 0.92], 'LineWidth', 0.7);
end

% Small 4-quadrant optical LDR sensor turret mounted at upper edge of panel frame
ldrPt = (R_panel * [0.36; -0.78; 0.06])' + [0 0 pivotZ];
localDrawBox(axMain, ldrPt, [0.11 0.11 0.09], R_panel, [0.12 0.65 0.30]);

% Sun & sunbeam + panel normal (aligned for AOI = 0 deg)
sunPos = [0, 0, pivotZ] + 1.85 * nVec';
[sx, sy, sz] = sphere(18);
surf(axMain, sx*0.16 + sunPos(1), sy*0.16 + sunPos(2), sz*0.16 + sunPos(3), ...
    'FaceColor', [1.0 0.82 0.12], 'EdgeColor', 'none', 'FaceLighting', 'none');
plot3(axMain, [sunPos(1) 0], [sunPos(2) 0], [sunPos(3) pivotZ], '-', ...
    'Color', [1.0 0.70 0.05], 'LineWidth', 2.2);
quiver3(axMain, 0, 0, pivotZ, 0.85*nVec(1), 0.85*nVec(2), 0.85*nVec(3), 0, ...
    'Color', [0.08 0.65 0.28], 'LineWidth', 2.4, 'MaxHeadSize', 0.35);

light(axMain, 'Position', [4 -4 6], 'Style', 'infinite');
light(axMain, 'Position', [-4 4 3], 'Style', 'infinite', 'Color', [0.45 0.48 0.55]);
lighting(axMain, 'gouraud');

%% --- 3D CALLOUT LEADER LINES (GARIS PENUNJUK KOMPONEN) ---
panelAnchor = (R_panel * [0.15; 0.45; 0.04])' + [0 0 pivotZ];
yokeAnchor = (R_az * [0.57; 0; 0])' + [0 0 1.24];
baseAnchor = [0.22, 0.22, 0.14];

% 1. Elevation Gearbox 150:1 + Motor (ORANGE highlight — points toward Detail A!)
localDrawCallout3d(axMain, elGearPt, [-1.95, 0.65, 2.30], ...
    sprintf('DETAIL A: Elevation Gearbox (150:1)\n+ 24V DC Motor (Sumbu Tilt 0°-85°)'), ...
    [0.85 0.33 0.10], 'left');

% 2. Azimuth Gearbox 100:1 + Motor (BLUE highlight — points toward Detail B!)
localDrawCallout3d(axMain, azGearPt, [-1.95, -0.35, 0.55], ...
    sprintf('DETAIL B: Azimuth Gearbox (100:1)\n+ 24V DC Motor (Sumbu Putar 0°-360°)'), ...
    [0.00 0.42 0.74], 'left');

% 3. PV Panel
localDrawCallout3d(axMain, panelAnchor, [1.55, 0.90, 2.65], ...
    sprintf('Panel Surya PV (1.0 x 1.6 m)\n12 kg | eff 18%% | +31.4%% Net Gain'), ...
    [0.08 0.24 0.52], 'right');

% 4. 4-Quadrant Optical LDR Sensor
localDrawCallout3d(axMain, ldrPt, [1.55, -1.55, 2.55], ...
    sprintf('Sensor Optik LDR 4-Kuadran\n(Hybrid Trim ±5° + Fault Guard)'), ...
    [0.08 0.55 0.26], 'right');

% 5. Rotating U-Yoke
localDrawCallout3d(axMain, yokeAnchor, [1.85, 0.15, 1.32], ...
    sprintf('Gimbal U-Yoke Berputar\n(Memutar Panel pada Sumbu Azimuth)'), ...
    [0.28 0.34 0.42], 'right');

% 6. Pedestal & Foundation
localDrawCallout3d(axMain, baseAnchor, [1.65, 1.45, 0.38], ...
    sprintf('Tiang Pedestal & Fondasi Beton'), ...
    [0.35 0.38 0.42], 'right');

title(axMain, 'Rakitan 3D Lengkap Dual-Axis Solar Tracker (Malang, -7.97° LS)', ...
    'FontSize', 10.5, 'FontWeight', 'bold');

%% ========================================================================
% 2. ZOOMED CUTAWAY DETAILS (DETAIL A: ELEVATION 150:1 | DETAIL B: AZIMUTH 100:1)
% =========================================================================
localDrawGearboxDetail(axDetEl, 'DETAIL A — Elevation Drive (150:1 Worm Gear)', ...
    [0.85 0.33 0.10], 33, ...
    sprintf('Rasio 150:1 (η=70%%) | Motor 24V DC, Ilim=5A\nLawan Gravitasi maks 5.89 N·m | Tout=17.06 N·m'));

localDrawGearboxDetail(axDetAz, 'DETAIL B — Azimuth Slew Drive (100:1 Worm Gear)', ...
    [0.00 0.42 0.74], 77, ...
    sprintf('Rasio 100:1 (η=70%%) | Motor 24V DC, Ilim=5A\nLawan Angin 2–10 N·m | Tout=11.40 N·m'));

%% Dashed connector arrows from Full Assembly border to Detail A & Detail B
annotation(fig, 'arrow', [0.625 0.660], [0.71 0.71], ...
    'Color', [0.85 0.33 0.10], 'LineWidth', 2.2, 'LineStyle', '--');
annotation(fig, 'arrow', [0.625 0.660], [0.32 0.32], ...
    'Color', [0.00 0.42 0.74], 'LineWidth', 2.2, 'LineStyle', '--');

%% Bottom architecture flow strip
flowTxt = ['ALUR KENDALI & DAYA:  [NOAA/Meeus + LDR 4-Kuadran]  ->  [Mode Supervisi: DAY / CLOUD / WIND / NIGHT / FAULT]' ...
    '  ->  [Dual PID 10 ms]  ->  [H-Bridge ±24V, 5A]  ->  [2x Motor DC + Worm Gear 100:1 & 150:1]  ->  [Panel PV +31.4% Net]'];
annotation(fig, 'textbox', [0.03 0.02 0.95 0.055], 'String', flowTxt, ...
    'FontSize', 8.8, 'FontWeight', 'bold', 'FontName', 'Segoe UI', ...
    'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
    'BackgroundColor', [0.95 0.97 1.0], 'EdgeColor', [0.68 0.75 0.85], 'Margin', 4);

if options.WriteFile
    figDir = fullfile(projectRoot, 'results', 'figures');
    if ~isfolder(figDir), mkdir(figDir); end
    outFile = fullfile(figDir, 'tracker_full_overview.png');
    drawnow;
    exportgraphics(fig, outFile, 'Resolution', 160);
    fprintf('Full overview diagram written : %s\n', outFile);
end

if options.Visible
    rotate3d(axMain, 'on');
end
end

% =========================================================================
% Helpers
% =========================================================================

function localDrawCallout3d(ax, pt3, labelPos, labelText, color, alignSide)
% Draw a crisp dot on the 3D component, a leader line to labelPos, and a framed label.
plot3(ax, pt3(1), pt3(2), pt3(3), 'o', 'MarkerSize', 7, ...
    'MarkerFaceColor', color, 'MarkerEdgeColor', 'w', 'LineWidth', 1.2);
plot3(ax, [pt3(1) labelPos(1)], [pt3(2) labelPos(2)], [pt3(3) labelPos(3)], ...
    '-', 'Color', color, 'LineWidth', 1.8);
text(ax, labelPos(1), labelPos(2), labelPos(3), labelText, ...
    'FontSize', 8.2, 'FontWeight', 'bold', 'Color', color, ...
    'HorizontalAlignment', alignSide, 'VerticalAlignment', 'middle', ...
    'BackgroundColor', [1 1 1], 'EdgeColor', color, 'LineWidth', 1.1, 'Margin', 3.5);
end

function localDrawGearboxDetail(ax, titleStr, accentColor, gearAngleDeg, specStr)
hold(ax, 'on'); axis(ax, 'equal'); grid(ax, 'on');
xlim(ax, [-2.35 1.55]); ylim(ax, [-1.15 1.15]); zlim(ax, [-1.18 1.65]);
view(ax, 24, 20);
set(ax, 'XTick', [], 'YTick', [], 'ZTick', [], 'Box', 'on', 'Color', [0.985 0.988 0.995]);
title(ax, titleStr, 'FontSize', 9.5, 'FontWeight', 'bold', 'Color', accentColor);
subtitle(ax, specStr, 'FontSize', 7.6, 'Color', [0.22 0.25 0.30]);

wormZ = 0.96;
% 24V DC Motor body
[cy, cz, cx] = cylinder(0.34, 24);
surf(ax, cx * 1.25 - 2.15, cy, cz + wormZ, 'FaceColor', [0.24 0.28 0.35], 'EdgeColor', 'none');
patch(ax, -2.15 * ones(1, size(cy, 2)), cy(1, :), cz(1, :) + wormZ, [0.18 0.21 0.26], 'EdgeColor', 'none');
patch(ax, -0.90 * ones(1, size(cy, 2)), cy(1, :), cz(1, :) + wormZ, [0.58 0.61 0.65], 'EdgeColor', 'none');
[ry, rz, rx] = cylinder(0.36, 24);
surf(ax, rx * 0.15 - 1.07, ry, rz + wormZ, 'FaceColor', accentColor, 'EdgeColor', 'none');

% Worm shaft & golden helical worm screw
[sy, sz, sx] = cylinder(0.085, 16);
surf(ax, sx * 1.75 - 0.90, sy, sz + wormZ, 'FaceColor', [0.76 0.78 0.81], 'EdgeColor', 'none');
tH = linspace(0, 5*2*pi, 140);
plot3(ax, linspace(-0.55, 0.55, numel(tH)), 0.18*cos(tH), wormZ + 0.18*sin(tH), ...
    '-', 'Color', [0.88 0.56 0.10], 'LineWidth', 3.0);

% 24-tooth meshing worm wheel
[Vg, Fg] = localGearWheelMesh(24, 0.70, 0.82, 0.24);
c = cosd(gearAngleDeg); s = sind(gearAngleDeg);
Ry = [c 0 s; 0 1 0; -s 0 c];
patch(ax, 'Vertices', (Ry * Vg')', 'Faces', Fg, ...
    'FaceColor', [0.74 0.78 0.84], 'EdgeColor', [0.35 0.38 0.44], 'LineWidth', 0.5);
[hx, hz, hy] = cylinder(0.16, 18);
surf(ax, hx, hy * 0.44 - 0.22, hz, 'FaceColor', [0.30 0.34 0.40], 'EdgeColor', 'none');
nW = (Ry * [0, -0.15, 0; 0, -0.15, 0.68]')';
plot3(ax, nW(:, 1), nW(:, 2), nW(:, 3), '-', 'Color', accentColor, 'LineWidth', 3.2);

% Clean internal part callout lines inside cutaway
localMiniCallout(ax, [-1.55, 0, wormZ + 0.34], [-1.75, 0, 1.50], 'Motor DC 24V', [0.18 0.22 0.30]);
localMiniCallout(ax, [0.10, 0, wormZ + 0.18], [0.78, 0, 1.48], 'Worm Screw (N×ω)', [0.72 0.42 0.04]);
localMiniCallout(ax, [0.68, -0.12, -0.35], [1.10, 0, -0.96], 'Worm Wheel (Output)', accentColor);
localMiniCallout(ax, [0.0, -0.22, 0.0], [-1.55, 0, -0.96], 'Poros ke Panel', [0.25 0.28 0.34]);

light(ax, 'Position', [2 -3 3], 'Style', 'infinite');
lighting(ax, 'gouraud');
end

function localMiniCallout(ax, pt, lblPt, txt, col)
plot3(ax, pt(1), pt(2), pt(3), 'o', 'MarkerSize', 4.5, 'MarkerFaceColor', col, 'MarkerEdgeColor', 'w');
plot3(ax, [pt(1) lblPt(1)], [pt(2) lblPt(2)], [pt(3) lblPt(3)], '-', 'Color', col, 'LineWidth', 1.2);
text(ax, lblPt(1), lblPt(2), lblPt(3), txt, 'FontSize', 7.5, 'FontWeight', 'bold', ...
    'Color', col, 'HorizontalAlignment', 'center', 'BackgroundColor', [1 1 1], ...
    'EdgeColor', col, 'Margin', 2);
end

function [R_az, R_panel, nVec] = localTrackerRotations(azDeg, tiltDeg)
u = [cosd(azDeg); -sind(azDeg); 0];
h = [sind(azDeg); cosd(azDeg); 0];
R_az = [u, h, [0; 0; 1]];
nVec = [sind(tiltDeg) * sind(azDeg); sind(tiltDeg) * cosd(azDeg); cosd(tiltDeg)];
v = [cosd(tiltDeg) * sind(azDeg); cosd(tiltDeg) * cosd(azDeg); -sind(tiltDeg)];
R_panel = [u, v, nVec];
end

function localDrawBox(ax, center, dims, R, color)
hx = dims(1)/2; hy = dims(2)/2; hz = dims(3)/2;
V = [-hx -hy -hz; hx -hy -hz; hx hy -hz; -hx hy -hz; ...
     -hx -hy  hz; hx -hy  hz; hx hy  hz; -hx hy  hz];
F = [1 2 3 4; 5 6 7 8; 1 2 6 5; 2 3 7 6; 3 4 8 7; 4 1 5 8];
patch(ax, 'Vertices', (R * V')' + center, 'Faces', F, 'FaceColor', color, ...
    'EdgeColor', [0.22 0.24 0.28], 'LineWidth', 0.6);
end

function localDrawCylinder(ax, baseCenter, radius, height, color)
[cx, cy, cz] = cylinder(radius, 22);
surf(ax, cx + baseCenter(1), cy + baseCenter(2), cz * height + baseCenter(3), ...
    'FaceColor', color, 'EdgeColor', 'none');
patch(ax, cx(2,:) + baseCenter(1), cy(2,:) + baseCenter(2), ...
    (baseCenter(3) + height) * ones(1, size(cx, 2)), color, 'EdgeColor', 'none');
end

function localDrawHorizCylinder(ax, startPt, radius, len, color, axisDir)
% Draw a cylinder starting at startPt extending along unit vector axisDir.
d = axisDir(:) / norm(axisDir);
if abs(d(3)) < 0.9
    ref = [0; 0; 1];
else
    ref = [1; 0; 0];
end
b1 = cross(ref, d); b1 = b1 / norm(b1);
b2 = cross(d, b1);
R = [b1, b2, d];

[cx, cy, cz] = cylinder(radius, 20);
cz = cz * len;
pts1 = (R * [cx(1,:); cy(1,:); cz(1,:)])' + startPt;
pts2 = (R * [cx(2,:); cy(2,:); cz(2,:)])' + startPt;
X = [pts1(:,1)'; pts2(:,1)'];
Y = [pts1(:,2)'; pts2(:,2)'];
Z = [pts1(:,3)'; pts2(:,3)'];
surf(ax, X, Y, Z, 'FaceColor', color, 'EdgeColor', 'none');
patch(ax, pts1(:,1), pts1(:,2), pts1(:,3), color * 0.85, 'EdgeColor', 'none');
patch(ax, pts2(:,1), pts2(:,2), pts2(:,3), color * 0.85, 'EdgeColor', 'none');
end

function [V, F] = localGearWheelMesh(nTeeth, rRoot, rTip, thickness)
nPts = nTeeth * 4;
angles = linspace(0, 2 * pi, nPts + 1);
angles(end) = [];
radii = zeros(1, nPts);
for k = 1:nPts
    phase = mod(k - 1, 4);
    if phase == 1 || phase == 2, radii(k) = rTip; else, radii(k) = rRoot; end
end
x = radii .* sin(angles);
z = radii .* cos(angles);
yFront = -thickness / 2 * ones(1, nPts);
yBack = thickness / 2 * ones(1, nPts);
V = [x(:), yFront(:), z(:); x(:), yBack(:), z(:); 0, -thickness/2, 0; 0, thickness/2, 0];
cFront = 2 * nPts + 1; cBack = 2 * nPts + 2;
F = zeros(4 * nPts, 3); row = 0;
for k = 1:nPts
    kn = mod(k, nPts) + 1;
    row = row + 1; F(row, :) = [cFront, k, kn];
    row = row + 1; F(row, :) = [cBack, nPts + kn, nPts + k];
    row = row + 1; F(row, :) = [k, nPts + k, nPts + kn];
    row = row + 1; F(row, :) = [k, nPts + kn, kn];
end
end
