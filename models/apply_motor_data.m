function apply_motor_data()
% APPLY_MOTOR_DATA  Write the motor data and gains into the saved plant.
%
%   APPLY_MOTOR_DATA() copies the actuator parameters and the plant PID gains
%   of PROJECT_CONFIG into the blocks of models/solar_tracker_plant.slx and
%   saves it. Only block values change, so the layout of the diagram is kept. Run BUILD_FAULT_MODEL
%   afterwards, because the fault model is a copy of this plant.
%
%   See also PROJECT_CONFIG, BUILD_AXIS_PLANT, BUILD_FAULT_MODEL.

% AI-assisted: drafted with Claude Code. Author review pending.

root = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(fullfile(root, 'src')));
cfg = project_config();
model = 'solar_tracker_plant';
load_system(fullfile(root, 'models', [model '.slx']));
s = @(x) num2str(x, '%.10g');

axes_ = {'AzimuthPlant', 'azimuth', cfg.tracker.panel.inertiaAboutAzimuthAxis
    'TiltPlant', 'elevation', cfg.tracker.panel.inertiaAboutTiltAxis};
for k = 1:size(axes_, 1)
    block = [model '/' axes_{k, 1}];
    a = cfg.actuator.(axes_{k, 2});
    inertia = axes_{k, 3} / a.gearRatio^2 + a.rotorInertia;
    set_param([block '/RaILim'], 'Value', s(a.armatureResistance * a.currentLimit));
    set_param([block '/Ra'], 'R', s(a.armatureResistance));
    set_param([block '/La'], 'L', s(a.armatureInductance));
    set_param([block '/Kt'], 'Gain', s(a.torqueConstant));
    set_param([block '/Ke'], 'Gain', s(a.backEmfConstant));
    set_param([block '/J'], 'inertia', s(inertia));
    set_param([block '/Friction'], 'brkwy_trq', s(a.staticFriction), ...
        'visc_coef', s(a.viscousFriction), 'Col_trq', s(a.staticFriction));

    c = cfg.controller.(axes_{k, 2});
    pid = [model '/' strrep(axes_{k, 1}, 'Plant', 'Controller')];
    set_param([pid '/Kp'], 'Gain', s(c.plantKp));
    set_param([pid '/Ki'], 'Gain', s(c.plantKi));
    set_param([pid '/Integral'], ...
        'LowerSaturationLimit', s(c.outputMin / c.plantKi), ...
        'UpperSaturationLimit', s(c.outputMax / c.plantKi));
    set_param([pid '/Kd'], ...
        'Numerator', mat2str([c.plantKd * c.plantFilterCoefficient 0], 10), ...
        'Denominator', mat2str([1 c.plantFilterCoefficient], 10));
end

save_system(model);
close_system(model, 0);
fprintf('Motor data and gains of %s written to %s.slx\n', ...
    cfg.actuator.azimuth.partNumber, model);
end
