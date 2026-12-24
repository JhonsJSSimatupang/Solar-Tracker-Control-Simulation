function irradiance = cloudy_sky_irradiance(sunElevation, cloudCover)
% CLOUDY_SKY_IRRADIANCE  Direct, diffuse, and global irradiance under cloud.
%
%   IRR = CLOUDY_SKY_IRRADIANCE(SUN_ELEVATION, CLOUD_COVER) returns a struct
%   with the fields dni, dhi, and ghi in kW/m^2. CLOUD_COVER is a fraction
%   from 0 (clear) to 1 (overcast), scalar or one value per elevation.
%
%   The clear-sky values from CLEAR_SKY_IRRADIANCE are attenuated with the
%   Kasten and Czeplak (1980) cloud relations:
%
%       GHI = GHI_clear * (1 - 0.75 c^3.4)
%       kd  = kd_clear + (1 - kd_clear) c^2        (diffuse fraction DHI/GHI)
%
%   The second relation is adapted: the original is 0.3 + 0.7 c^2. It starts
%   here from the clear-sky diffuse fraction of this project, so that c = 0
%   reproduces CLEAR_SKY_IRRADIANCE exactly. These are synthetic conditions,
%   not measured weather for the site.
%
%   See also CLEAR_SKY_IRRADIANCE, WEATHER_SCENARIO.

% AI-assisted: implementation drafted with Claude Code. Author review pending.

arguments
    sunElevation double
    cloudCover double {mustBeInRange(cloudCover, 0, 1)}
end

elevation = sunElevation(:);
cover = cloudCover(:);
if isscalar(cover)
    cover = repmat(cover, size(elevation));
elseif numel(cover) ~= numel(elevation)
    error('cloudy_sky_irradiance:SizeMismatch', ...
        'CloudCover must be a scalar or match the elevation vector.');
end

clear = clear_sky_irradiance(elevation);
day = elevation > 0;

irradiance.dni = zeros(size(elevation));
irradiance.dhi = zeros(size(elevation));
irradiance.ghi = zeros(size(elevation));

c = cover(day);
ghi = clear.ghi(day) .* (1 - 0.75 * c .^ 3.4);
clearFraction = clear.dhi(day) ./ clear.ghi(day);
diffuseFraction = clearFraction + (1 - clearFraction) .* c .^ 2;
dhi = diffuseFraction .* ghi;

irradiance.ghi(day) = ghi;
irradiance.dhi(day) = dhi;
irradiance.dni(day) = max(ghi - dhi, 0) ./ sind(elevation(day));
end
