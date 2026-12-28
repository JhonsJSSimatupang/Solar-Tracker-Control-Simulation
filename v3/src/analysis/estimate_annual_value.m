function summary = estimate_annual_value(tariffRpPerKWh)
% ESTIMATE_ANNUAL_VALUE  Clear-sky annual value of dual-axis tracking.
%
%   SUMMARY = ESTIMATE_ANNUAL_VALUE() runs COMPARE_DAILY_ENERGY for every day
%   of 2026 and values the extra net energy at Rp1444.70/kWh. This is an
%   upper bound: every day is treated as clear.


% AI-assisted: drafted with Claude.

arguments
    tariffRpPerKWh (1, 1) double {mustBePositive} = 1444.70
end

days = datetime(2026, 1, 1):datetime(2026, 12, 31);
fixedNet = zeros(numel(days), 1);
dualNet = zeros(numel(days), 1);
for k = 1:numel(days)
    daily = compare_daily_energy('date', days(k));
    fixedNet(k) = daily.NetEnergy_kWh(1);
    dualNet(k) = daily.NetEnergy_kWh(3);
end

extra = sum(dualNet) - sum(fixedNet);
summary = table(sum(fixedNet), sum(dualNet), extra, ...
    100 * extra / sum(fixedNet), extra * tariffRpPerKWh, ...
    'VariableNames', {'Fixed_kWh', 'DualAxis_kWh', 'Extra_kWh', ...
    'Gain_pct', 'Value_Rp'});
end
