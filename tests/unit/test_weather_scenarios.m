classdef test_weather_scenarios < matlab.unittest.TestCase
    % TEST_WEATHER_SCENARIOS  Cloud model, weather days, and supervisor run.

    % AI-assisted: test cases drafted with Claude Code. Author review pending.

    methods (Test)
        function testNoCloudEqualsClearSky(testCase)
            elevation = [-5; 10; 45; 80];
            expected = clear_sky_irradiance(elevation);
            actual = cloudy_sky_irradiance(elevation, 0);

            testCase.verifyEqual(actual.ghi, expected.ghi, 'AbsTol', 1e-12);
            testCase.verifyEqual(actual.dhi, expected.dhi, 'AbsTol', 1e-12);
            testCase.verifyEqual(actual.dni, expected.dni, 'AbsTol', 1e-12);
        end

        function testOvercastIsDiffuseOnly(testCase)
            expected = clear_sky_irradiance(45);
            actual = cloudy_sky_irradiance(45, 1);

            testCase.verifyEqual(actual.ghi, 0.25 * expected.ghi, 'RelTol', 1e-12);
            testCase.verifyEqual(actual.dhi, actual.ghi, 'RelTol', 1e-12);
            testCase.verifyEqual(actual.dni, 0, 'AbsTol', 1e-12);
        end

        function testMoreCloudMeansLessLight(testCase)
            cover = (0:0.1:1)';
            irr = cloudy_sky_irradiance(repmat(60, size(cover)), cover);

            testCase.verifyTrue(all(diff(irr.ghi) <= 0));
            testCase.verifyTrue(all(diff(irr.dni) <= 1e-12));
        end

        function testScenarioProfiles(testCase)
            time = datetime(2026, 3, 21) + minutes(0:1439)';

            testCase.verifyEqual(weather_scenario("clear", time), zeros(1440, 1));
            testCase.verifyEqual(weather_scenario("rainy", time), ones(1440, 1));
            partly = weather_scenario("partly-cloudy", time);
            testCase.verifyTrue(all(partly >= 0 & partly <= 1));
            testCase.verifyEqual(partly(8 * 60 + 1), 0.9);
            testCase.verifyEqual(partly(9 * 60 + 1), 0.3);
        end

        function testRainyDayKeepsPanelStowed(testCase)
            [time, sun, cfg] = local_day();
            out = supervised_targets(time, sun, ones(size(time)), cfg);

            testCase.verifyEqual(out.azimuth, zeros(size(time)));
            testCase.verifyEqual(out.tilt, zeros(size(time)));
            testCase.verifyTrue(any(out.mode == "CLOUD_HOLD"));
            testCase.verifyFalse(any(out.motorsEnabled));
        end

        function testClearDayRespectsSlewRate(testCase)
            [time, sun, cfg] = local_day();
            out = supervised_targets(time, sun, zeros(size(time)), cfg);
            limit = cfg.tracker.designSlewRate * 60;

            testCase.verifyLessThanOrEqual(max(abs(diff(out.azimuth))), limit);
            testCase.verifyLessThanOrEqual(max(abs(diff(out.tilt))), limit);
            testCase.verifyLessThanOrEqual(max(out.tilt), ...
                cfg.tracker.elevation.maxAngle - 1);
            testCase.verifyEqual(out.azimuth(end), 0, 'AbsTol', 1e-9);
            testCase.verifyEqual(out.tilt(end), 0, 'AbsTol', 1e-9);
        end
    end
end

function [time, sun, cfg] = local_day()
cfg = project_config();
time = (datetime(2026, 3, 21) + minutes(0:1440))';
sun = solar_position(time, cfg.site.latitude, cfg.site.longitude, ...
    cfg.site.timeZone);
sun = sun(:);
end
