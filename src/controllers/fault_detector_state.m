function state = fault_detector_state()
% FAULT_DETECTOR_STATE  Initial state of DETECT_AXIS_FAULT for one axis.
%#codegen
% AI-assisted: implementation drafted with Claude Code. Author review pending.

state = struct('samples', 0, ...
    'angles', zeros(10, 1), ...   % last 10 measured angles, newest first
    'rates', zeros(10, 1), ...    % last 10 electrical speed estimates
    'openTime', 0, 'stallTime', 0, 'mismatchTime', 0, 'followTime', 0);
end
