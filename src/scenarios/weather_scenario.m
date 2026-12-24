function cover = weather_scenario(name, time)
% WEATHER_SCENARIO  Cloud-cover profile of a named, synthetic weather day.
%
%   COVER = WEATHER_SCENARIO(NAME, TIME) returns the cloud cover (0 to 1) at
%   each datetime in TIME. NAME is "clear", "partly-cloudy", or "rainy".
%
%   "partly-cloudy" is a 0.3 background with five passing clouds. "rainy" is
%   overcast all day; rain itself (drops, wetting) is not modelled. The
%   profiles are fixed, not random, so every run gives the same result.
%
%   See also CLOUDY_SKY_IRRADIANCE, RUN_WEATHER_SCENARIOS.

% AI-assisted: implementation drafted with Claude Code. Author review pending.

arguments
    name (1, 1) string {mustBeMember(name, ["clear", "partly-cloudy", "rainy"])}
    time datetime
end

time = time(:);
hourOfDay = hours(time - dateshift(time, 'start', 'day'));

switch name
    case "clear"
        cover = zeros(size(time));
    case "rainy"
        cover = ones(size(time));
    case "partly-cloudy"
        cover = repmat(0.3, size(time));
        % start hour, duration in minutes, cloud cover
        clouds = [ 8.00 20 0.90
                  10.50 45 0.85
                  13.00 15 1.00
                  14.50 60 0.80
                  16.25 10 0.90];
        for k = 1:size(clouds, 1)
            inside = hourOfDay >= clouds(k, 1) ...
                & hourOfDay < clouds(k, 1) + clouds(k, 2) / 60;
            cover(inside) = clouds(k, 3);
        end
end
end
