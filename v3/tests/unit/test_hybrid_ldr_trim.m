classdef test_hybrid_ldr_trim < matlab.unittest.TestCase
    % TEST_HYBRID_LDR_TRIM  Unit tests for 4-quadrant LDR optical fine-trim.

    % AI-assisted: expanded optical trim and fault-guard unit tests with Antigravity.

    methods (Test)
        function testBalancedSensorsZeroTrim(testCase)
            [az, el, st] = hybrid_ldr_trim(2.5, 2.5, 2.5, 2.5, 0.85);
            testCase.verifyEqual(az, 0, 'AbsTol', 1e-12);
            testCase.verifyEqual(el, 0, 'AbsTol', 1e-12);
            testCase.verifyTrue(st.active);
            testCase.verifyFalse(st.sensorFault);
            testCase.verifyEqual(st.modeLabel, "HYBRID_ASTRO_LDR_CLOSED_LOOP");
        end

        function testDifferentialCorrectionBounded(testCase)
            [az, el, st] = hybrid_ldr_trim(4.5, 0.5, 0.5, 4.5, 0.90, 'MaxTrimDeg', 4.0);
            testCase.verifyEqual(az, -4.0, 'AbsTol', 1e-12);
            testCase.verifyEqual(el, 4.0, 'AbsTol', 1e-12);
            testCase.verifyTrue(st.active);
        end

        function testLowIrradianceFallsBackToAstro(testCase)
            [az, el, st] = hybrid_ldr_trim(3.5, 1.5, 3.5, 1.5, 0.15);
            testCase.verifyEqual(az, 0, 'AbsTol', 1e-12);
            testCase.verifyEqual(el, 0, 'AbsTol', 1e-12);
            testCase.verifyFalse(st.active);
            testCase.verifyFalse(st.sensorFault);
            testCase.verifyEqual(st.modeLabel, "ASTRO_OPEN_LOOP_LOW_IRR");
        end

        function testShortCircuitSensorFaultFallsBackSafely(testCase)
            [az, el, st] = hybrid_ldr_trim(0.0, 2.5, 2.5, 2.5, 0.85);
            testCase.verifyEqual(az, 0, 'AbsTol', 1e-12);
            testCase.verifyEqual(el, 0, 'AbsTol', 1e-12);
            testCase.verifyFalse(st.active);
            testCase.verifyTrue(st.sensorFault);
            testCase.verifyEqual(st.modeLabel, "ASTRO_FALLBACK_SENSOR_FAULT");
        end

        function testOpenCircuitSensorFaultFallsBackSafely(testCase)
            [az, el, st] = hybrid_ldr_trim(2.5, 2.5, 5.0, 2.5, 0.85);
            testCase.verifyEqual(az, 0, 'AbsTol', 1e-12);
            testCase.verifyEqual(el, 0, 'AbsTol', 1e-12);
            testCase.verifyFalse(st.active);
            testCase.verifyTrue(st.sensorFault);
            testCase.verifyEqual(st.modeLabel, "ASTRO_FALLBACK_SENSOR_FAULT");
        end

        function testNonFiniteSensorReadingTripsFault(testCase)
            [az, el, st] = hybrid_ldr_trim(NaN, 2.5, 2.5, 2.5, 0.85);
            testCase.verifyEqual(az, 0, 'AbsTol', 1e-12);
            testCase.verifyEqual(el, 0, 'AbsTol', 1e-12);
            testCase.verifyFalse(st.active);
            testCase.verifyTrue(st.sensorFault);
        end

        function testNoiseWithinDeadbandIgnored(testCase)
            [az, el, st] = hybrid_ldr_trim(2.51, 2.50, 2.49, 2.50, 0.85, 'DeadbandVolts', 0.02);
            testCase.verifyEqual(az, 0, 'AbsTol', 1e-12);
            testCase.verifyEqual(el, 0, 'AbsTol', 1e-12);
            testCase.verifyTrue(st.active);
        end

        function testInvalidVoltageBoundsRejected(testCase)
            testCase.verifyError(@() hybrid_ldr_trim(2.5, 2.5, 2.5, 2.5, 0.85, ...
                'MinValidVolts', 4.5, 'MaxValidVolts', 1.0), ...
                'hybrid_ldr_trim:InvalidVoltageBounds');
        end

        function testDefaultConfigFieldsPresent(testCase)
            cfg = project_config();
            testCase.verifyTrue(isfield(cfg, 'hybrid'));
            testCase.verifyEqual(cfg.hybrid.maxTrimDeg, 5.0, 'AbsTol', 1e-12);
            testCase.verifyEqual(cfg.hybrid.windStowThreshold, 15.0, 'AbsTol', 1e-12);
            testCase.verifyEqual(cfg.hybrid.windResumeThreshold, 12.0, 'AbsTol', 1e-12);
        end
    end
end
