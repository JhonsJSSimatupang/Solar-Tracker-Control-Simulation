# Capstone Report — Solar Tracker Control Simulation

> **Status:** Technical content complete for the implemented scope. Remaining
> work is the video and final formatting.
>
> **Rule:** every number in the final report must be traceable to a committed
> script, CSV, or figure in this repository. Do not paste values from memory.

---

## Front Matter

| Field | Content |
|---|---|
| Title | Solar Tracker Control Simulation: Dual-Axis Azimuth–Elevation Control with Actuator Energy Accounting |
| Author | Jhons Janner Samuel S. |
| Programme | MathWorks Excellence in Innovation — Capstone Project 249 |
| Institution | *to be filled* |
| Supervisor | *to be filled* |
| Date | March 2027 |

### Abstract

A photovoltaic panel captures the most energy when its surface faces the sun.
This project designs, models, and simulates a dual-axis azimuth–elevation solar
tracker in MATLAB and Simulink, and asks whether the extra energy it captures
survives the energy the tracker spends on its own motors.

The work has four parts. A NOAA/Meeus solar-position model computes the sun
vector for Malang, Indonesia, and converts it into azimuth and panel-tilt
commands. A clear-sky irradiance model with an isotropic diffuse term and
ground albedo converts panel orientation into captured PV energy. Two explicit
DC-motor and worm-gear axis plants are built from Simscape primitives, so every
electrical and mechanical equation is visible, and two PID loops with a
filtered derivative, clamped integrator, and rate limiter close around them. A
quasi-static motor model then subtracts actuator energy from captured energy.

On the equinox, dual-axis tracking captures 2.449 kWh against 1.836 kWh for a
fixed panel at its optimum tilt, a +33.4 % gain. The tracker spends 0.036 kWh
on its motors, so the net gain is +31.4 %. The closed loops settle in 7.4 s and
7.2 s with 8.1 % and 6.8 % overshoot, steady-state error below 0.02°, and
tracking RMSE below 0.011°. The main limitation is that irradiance is
clear-sky only and the daily energy study uses a reduced-order model; the
physical motor model is validated over short horizons instead.

---

## 1. Introduction

### 1.1 Background
- Why PV orientation matters for captured irradiance.
- Why tracking is a control problem, not only a mechanical one.

### 1.2 Problem Statement
- The panel must follow the sun on two axes while the actuators consume energy.
- The engineering question: does tracking produce a **net** gain after actuator
  consumption?

### 1.3 Objectives
- Mirror the objectives in [README](../README.md#-objectives).
- Each objective must map to a result in Chapter 6.

### 1.4 Scope and Limitations
- Simulation only; no physical hardware.
- Dual-axis baseline; third axis and storage out of scope.
- Cite [System Design §2](SYSTEM_DESIGN.md#2-scope).

---

## 2. Literature Review

### 2.1 Solar Tracking Configurations
- Fixed, single-axis (azimuth, horizontal N–S), dual-axis.
- Cite [References](REFERENCES.md).

### 2.2 Solar Position and Irradiance Models
- NOAA/Meeus, NREL SPA.
- Meinel clear-sky DNI, isotropic diffuse, ground albedo.
- Justify why a clear-sky model is acceptable and what it omits.

### 2.3 Control of Solar Trackers
- PI/PID tracking loops, deadband, night stow.
- Why two independent loops are adequate for this plant.

### 2.4 Research Gap
- Tracking studies often report captured energy without subtracting actuator
  energy. This project reports the net value.

---

## 3. System Design

### 3.1 Requirements
- Summarise [System Design §4–5](SYSTEM_DESIGN.md#4-functional-requirements).
- Reference the [Requirements Checklist](REQUIREMENTS_CHECKLIST.md) for what is
  official and what is a project decision.

### 3.2 Architecture
- Insert the architecture diagram from [System Design §6](SYSTEM_DESIGN.md#6-system-architecture).
- Explain the two closed loops and the feed-forward solar trajectory.

### 3.3 Mechanical Design
- Panel geometry, mass, inertia.
- Gear ratios and the worm-gear constraint.

### 3.4 Actuator Sizing
- Reproduce the Gate G2 table from
  [G2 Design Calculations](design/G2_DESIGN_CALCULATIONS.md).
- State clearly that the values are static sizing confirmed later by the
  dynamic model.

### 3.5 Control Design

The tracker has two independent loops, one per axis, because the mechanical
coupling between azimuth and elevation is weak at tracking speeds. Each loop is
a PID running at a 10 ms sample time in the validation model.

| Term | Implementation | Reason |
|---|---|---|
| Proportional | `Kp` on the angle error | Sets the loop bandwidth |
| Integral | `Ki` with the integrator clamped to ±24 V | Removes steady-state error without wind-up during saturation |
| Derivative | `Kd·wf·s/(s + wf)` on the **measurement** | Adds damping without a kick when the target steps |
| Rate limit | 2400 V/s | The drive can swing the full rail within one control step |
| Saturation | ±24 V | Supply rail |

Two gain sets exist because the reduced-order model and the Simscape plant have
very different voltage-to-angle gains:

| Model | `Kp` | `Ki` | `Kd` | Filter `wf` | Step (s) | Purpose |
|---|---:|---:|---:|---:|---|---|
| Reduced order | 1.0 | 0.1 | — | — | 1.0 s | 24 h energy study |
| Simscape plant | 1.2 | 0.3 | 0.2 | 20 rad/s | 0.01 s | Control and actuator validation |

Two features of the tuning are worth recording because both were found by
simulation rather than by inspection. First, the derivative filter must be
written as `Kd·wf·s/(s + wf)`. With a numerator of `Kd` alone the effective
derivative gain is attenuated by `wf`, which hid a factor-of-20 error and
produced 74–124 % overshoot. Second, the voltage rate limiter dominated the
transient: at 48 V/s it delayed braking by about half a second on a 30° step.
Raising it to 2400 V/s reduced azimuth overshoot from 36 % to 8.1 %.

The elevation loop also rejects a gravity torque `m·g·L·cos(tilt)` that is
largest when the panel is horizontal, and the azimuth loop rejects a constant
wind torque.

### 3.6 Angle Conventions
- Azimuth clockwise from north; tilt from horizontal; target tilt =
  `90° − sun elevation`.

---

## 4. Implementation

### 4.1 Repository Structure
- Reference the tree in [README](../README.md#-repository-structure).
- State the single entry point and why it exists.

### 4.2 MATLAB Modules
| Module | File | Responsibility |
|---|---|---|
| Solar position | `src/sun_position/solar_position.m` | NOAA/Meeus azimuth and elevation |
| Target angles | `src/sun_position/target_angles.m` | Panel tilt and clamping |
| Mode logic | `src/controllers/tracker_mode_logic.m` | Day, deadband, night, wind stow, cloud, fault |
| Hybrid LDR trim | `src/controllers/hybrid_ldr_trim.m` | 4-quadrant optical trim and sensor fault guard |
| Fault detector | `src/controllers/detect_tracker_fault.m` | Encoder, overcurrent, stall, and LDR fault detection |
| Irradiance | `src/energy/clear_sky_irradiance.m` | DNI, DHI, GHI |
| Plane of array | `src/energy/plane_of_array_irradiance.m` | POA from angle of incidence |
| Energy metrics | `src/energy/energy_metrics.m` | Captured, consumed, net |
| Sizing | `src/analysis/design_sizing.m` | Torque, current, speed margins |
| Axis comparison | `src/analysis/compare_tracker_axes.m` | Fixed vs single vs dual |
| Scenarios | `src/analysis/run_operating_scenarios.m` | Operating and fault scenarios SC-01 to SC-07 |
| Robustness & effort | `models/validate_robustness_and_effort.m` | Motor effort plots and RB-01 to RB-03 plant checks |

### 4.3 Simulink and Simscape Model

Two models are used, both generated from scripts so the block diagram is
reproducible from source control.

**`models/solar_tracker.slx` — reduced-order baseline.** A 1 s fixed-step model
with PI loops and gain-plus-integrator axis plants. It runs a full day in about
8 s and produces the tracking metrics used for the daily energy comparison.

**`models/solar_tracker_plant.slx` — explicit plant.** Two axes built from
Simscape Electrical and Mechanical primitives. Each axis contains:

- A controlled voltage source with a current window
  `V = Ke·ω ± Ra·i_limit`, followed by a bus clamp at ±24 V.
- A series `Ra`–`La` armature, a back-EMF term, and a rotational
  electromechanical converter.
- An inertia, viscous friction, and Coulomb friction at the motor.
- A gear that reflects load inertia as `J_load/N²` and divides the disturbance
  torque by `η·N`.
- A measured angle in degrees for the controller and a measured current and
  voltage for the energy and actuator checks.

The elevation axis carries `m·g·L·cos(tilt)`; the azimuth axis carries a
constant 2 N·m wind torque. Both Simscape networks use local solvers at the
10 ms control rate, which is what allows a fixed-step parent model to host
them. Two algebraic loops had to be broken with one-sample delays: the back-EMF
feedback crosses a solver boundary, and the plant output feeds back to the
controller. At 10 ms the delay is negligible for a tracker.

`models/build_axis_plant.m` builds one axis and is shared by the validation
model and the open-loop verification harness, so the plant equations are
defined once.

### 4.4 Entry Point
- `run_project.m` flow: path setup → parameters → trajectory → simulation →
  metrics → figure.

---

## 5. Verification and Testing

### 5.1 Test Strategy
- Levels: unit, model, integration, scenario, regression.
- Reference [Test Plan](TEST_PLAN.md).

### 5.2 Unit Tests

The suite has 67 tests in eight files. Command:

```matlab
addpath('tests');
results = run_unit_tests();
assertSuccess(results);
```

| File | Tests | Scope |
|---|---:|---|
| `test_solar_position.m` | 10 | Solar position, sun vector, panel normal, incidence |
| `test_target_angles.m` | 5 | Tilt conversion, clamping, night stow |
| `test_axis_comparison.m` | 4 | Fixed, single-axis, and dual-axis proxy ordering |
| `test_design_sizing.m` | 5 | Torque, current, voltage, speed margins |
| `test_energy_model.m` | 11 | Irradiance, POA, integration, daily net energy, holding current |
| `test_mode_logic.m` | 15 | Day, deadband, night, cloud, fault priority |
| `test_hybrid_ldr_trim.m` | 9 | 4-quadrant LDR optical trim, deadband, low-irradiance & fault fallback |
| `test_controller_and_faults.m` | 8 | Discrete PID anti-windup/rate limits, `WIND_STOW`, fault detector |

Result: 67 passed, 0 failed, 0 incomplete.

### 5.3 Model and Integration Tests

`models/verify_axis_plant.m` checks one axis against closed-form results:

| Check | Reference | Result |
|---|---|---:|
| No-load steady-state speed at 24 V | 458.015 rad/s | 457.955 rad/s (0.01 %) |
| Armature current ceiling | 5 A | 5.000 A |
| Speed rise time | 0.371 s | 0.371 s (0.1 %) |
| Bus ceiling, 30 V command through 24 V bus | 24 V | 24.000 V |

`models/validate_tracker_plant.m` closes the loops and runs a 30° / 45° step
plus a two-hour tracking window. All 14 checks pass; the results are in
Chapter 6.

`tests/run_all_tests.m` runs environment, unit, axis plant, plant validation,
integration, and sizing as six stages and writes
`results/test-reports/test_summary.csv`. It also simulates the baseline twice
and compares the outputs for reproducibility. On 2026-11-11: 6 stages passed,
0 failed, 0 skipped.

### 5.4 Scenario and Robustness Tests

`src/analysis/run_operating_scenarios.m` verifies seven operating and fault
scenarios (`SC-01` through `SC-07`), and `models/validate_robustness_and_effort.m`
evaluates ±10% plant parameter variation (`RB-01a/b`), Gaussian encoder noise
(`RB-02`), and worst-case wind-gust disturbance rejection (`RB-03`) on the
Simscape physical plant. All 7 scenarios and 4 robustness checks pass.

### 5.5 Reproducibility

Clean-clone execution was verified across MATLAB R2025b Update 4, R2026a
Update 5, and R2026b Update 1. Saving the committed `.slx` models in R2025b
ensures forward compatibility across all three releases, while `run_project.m`
and `validate_tracker_plant.m` automatically rebuild models if missing or from a
newer release. Static analysis with `checkcode` reports 0 messages across all
`.m` files.

---

## 6. Results and Discussion

### 6.1 Solar Tracking Response

The baseline model follows the full 24 h solar trajectory at 1 s resolution.
Azimuth RMSE is 0.1866° and tilt RMSE is 0.0778°. The maximum errors, 3.94° and
1.32°, occur at sunrise and sunset, where the target azimuth sweeps fastest and
the deadband hands over between hold and track.

**Source:** `results/metrics/tracking_metrics.csv`,
`results/figures/tracking_response.png`

### 6.2 Controller Performance

On the Simscape plant the loops meet every step criterion:

| Metric | Azimuth | Tilt | Criterion |
|---|---:|---:|---|
| Rise time 10–90 % | 0.48 s | 0.57 s | ≤ 10 s |
| Overshoot | 8.07 % | 6.84 % | ≤ 10 % |
| Settling time (2 %) | 7.43 s | 7.18 s | ≤ 20 s |
| Steady-state error | 0.011° | 0.007° | ≤ 0.2° |
| Peak armature current | 5.000 A | 5.000 A | ≤ 5.1 A |

The peak current sits exactly at the 5 A driver limit on both axes, which
confirms that the current window is active during the move and that the
controller is not asking for torque the drive cannot deliver.

Tracking on the same plant gives 0.0108° azimuth RMSE and 0.0099° tilt RMSE,
with maxima of 0.347° and 0.310°. These are two orders of magnitude below the
reduced-order baseline errors, because the plant model runs at 10 ms instead of
1 s and does not include the deadband and stow transitions of the daily model.

### 6.3 Energy Performance

Daily energy on 2026-03-21, 5-minute sampling, 1.6 m² panel, 18 % efficiency,
0.85 system loss factor:

| Configuration | PV (kWh) | Actuator (kWh) | Net (kWh) | PV gain | Net gain |
|---|---:|---:|---:|---:|---:|
| Fixed, tilt 8° | 1.836 | 0 | 1.836 | — | — |
| Single-axis azimuth, tilt 43° | 2.299 | 0.009 | 2.289 | +25.2 % | +24.7 % |
| Dual-axis | 2.449 | 0.036 | 2.413 | +33.4 % | +31.4 % |

The actuator term is estimated from a quasi-static torque balance using the
same motor and gear parameters as the Simscape plant. The dual-axis tracker
spends 36 Wh/day, most of it holding the panel against gravity at night on the
conservative assumption of a non-self-locking worm gear. The net gain remains
+31.4 %, so the tracker is worth its own energy on this day.

Seasonally, the dual-axis net gain is +37.9 % on 2026-06-21 and +44.9 % on
2026-12-21. The annual direct-beam proxy gives a higher +43.4 %, because it
ignores diffuse light and ground reflection.

**Source:** `results/metrics/daily_energy_comparison.csv`,
`results/metrics/axis_comparison.csv`

### 6.4 Operating Scenarios

Seven operating and fault scenarios (`SC-01`–`SC-07`) were executed through the
supervisory state machine, optional 4-quadrant LDR optical trim, and baseline
Simulink plant (`src/analysis/run_operating_scenarios.m`):

| ID | Scenario | Measured result | Status |
|---|---|---|---|
| SC-01 | Clear sky | Daytime RMSE 0.009° / 0.020°, net gain +31.4% vs fixed | Pass |
| SC-02 | Partly cloudy | 20 `CLOUD_HOLD` & 118 `DAY_TRACK` samples, limits respected | Pass |
| SC-03 | Rain / heavy cloud | 100% daytime `CLOUD_HOLD`, 0% motor duty, LDR fallback active | Pass |
| SC-04 | Sunrise & sunset | 1 sunrise & 1 sunset transition on 1-min grid (zero chattering) | Pass |
| SC-05 | Night stow | Max error 0.000° / 0.000° at stow `(0°, 0°)`, motors disabled | Pass |
| SC-06 | High wind (18 m/s) | `WIND_STOW` flattens panel at ≥ 15 m/s, holds > 12 m/s, resumes | Pass |

Near the equatorial equinox in Malang (`-7.9666°`), the noon sun passes north of
zenith (`82°` elevation), causing circular azimuth `[0°, 360°)` to cross `0°/360°`.
Unwrapping the supervisory azimuth reference along the shortest angular path
eliminated an artificial 330° slew discontinuity and kept daytime RMSE below 0.02°.

**Source:** `results/metrics/scenario_results.csv`,
`results/figures/operating_scenarios.png`

### 6.5 Fault Response

`SC-07` separates non-critical optical sensor faults from critical mechanical or
encoder faults:

- **Optical LDR fault (non-critical):** Short-circuit (`0.00 V`) and open-circuit
  (`5.00 V`) readings are flagged by `hybrid_ldr_trim` (`ASTRO_FALLBACK_SENSOR_FAULT`)
  and `detect_tracker_fault` (`ldrFault = true`, `detected = false`). Optical
  trim is zeroed and tracking continues uninterrupted on the NOAA/Meeus ephemeris.
- **Actuator stall / encoder fault (critical):** Injecting a jammed azimuth axis
  (`18 V` drive, `0°/s` motion) trips `STALL_AZIMUTH` after 5 s, latching
  `FAULT_SAFE` in `tracker_mode_logic` with `motorsEnabled = false` and `0 V`
  drive. Removing the stall does not prematurely clear the latch; `DAY_TRACK`
  resumes only after an explicit `ResetFault = true`.

**Source:** `results/metrics/scenario_results.csv`,
`results/figures/fault_response.png`

### 6.6 Robustness, Actuator Effort, and Discussion

Four robustness checks (`models/validate_robustness_and_effort.m`) confirm the
Simscape closed-loop margins under uncertainty:

| ID | Check | Measured result | Status |
|---|---|---|---|
| RB-01a | +10% slow/heavy (`J, Ra, Tc` +10%, `Kt, Ke` −10%) | Az OS 11.11%, settle 7.55 s, SSE 0.012° / 0.008°, `Imax` 5.00 A | Pass |
| RB-01b | −10% fast/light (`J, Ra, Tc` −10%, `Kt, Ke` +10%) | Az OS 7.57%, settle 7.28 s, SSE 0.010° / 0.007°, `Imax` 5.00 A | Pass |
| RB-02 | Encoder noise (`σ = 0.05°` Gaussian) | True RMSE 0.0258° / 0.0162°, `Imax` 2.22 A | Pass |
| RB-03 | Step wind gust (`2 → 10 N·m` worst-case sizing gust) | Peak defl 2.09°, recover to ±0.2° in 10.35 s, SSE 0.0149° / 0.0073°, `Imax` 3.28 A | Pass |

Actuator effort logged directly from `solar_tracker_plant.slx` shows the 40 s
step move uses 0.0077 Wh (azimuth) and 0.0103 Wh (elevation), while a 10-minute
morning tracking window uses 0.0408 Wh (azimuth) and 0.0699 Wh (elevation).
Under the full 10 N·m gust step (`RB-03`), peak motor current reaches 3.28 A —
matching the Gate G2 static sizing estimate (3.26 A) within 0.6%.

**Source:** `results/metrics/robustness_results.csv`,
`results/figures/actuator_effort.png`, `results/figures/robustness_analysis.png`

---

## 7. Generative AI Disclosure

> This project used generative AI tools (OpenCode/DeepSeek and Google
> Antigravity) for code scaffolding, refactoring, debugging assistance,
> documentation editing, and test-case suggestions. All AI-assisted output was
> reviewed, tested, and adapted by the authors. The authors understand and can
> reproduce every part of the submitted work. No simulation results, data, or
> citations were generated by AI; every figure and metric CSV is produced by
> executing committed MATLAB and Simulink scripts.

The full session-by-session verification record is maintained in
[AI Usage Log](../../v2/docs/AI_USAGE_LOG.md) (`AI-001` through `AI-018`).

---

## 8. Conclusion and Future Work

### 8.1 Conclusion

The project set out to build a dual-axis tracker in simulation and to answer
whether tracking is worth its own actuator energy. It is: on the equinox the
dual-axis tracker captures 2.449 kWh against 1.836 kWh for a fixed panel and
spends 0.036 kWh moving and holding itself, for a net gain of +31.4 %. The
single-axis azimuth case captures less but also spends less, at +24.7 % net.

The control loops meet every stated criterion on the explicit motor and gear
plant: 8.07 % and 6.84 % overshoot, 7.43 s and 7.18 s settling, steady-state
error below 0.02°, and tracking RMSE below 0.011°. The plant itself matches
closed-form theory to better than 0.2 % on steady-state speed and rise time, and
the current and voltage ceilings hold exactly.

The main limitations are the clear-sky irradiance model, the reduced-order
daily model, and the quasi-static actuator energy estimate. None of them
changes the direction of the result, but each would tighten the numbers.

### 8.2 Future Work

- Third (roll/polar) axis, only if it earns its actuator energy.
- MPC or fuzzy control compared against the PID baseline in the same scenarios.
- Measured irradiance and cloud data instead of the clear-sky model.
- Hardware-in-the-loop and a physical prototype.
- Battery storage and MPPT, which change the value of the captured energy.

---

## References

Use the [References](REFERENCES.md) list. Number them in citation order and
keep one style throughout. Every citation must be real and checkable.

---

## Appendix A — Repository Map

Link to the tree in [README](../README.md#-repository-structure).

## Appendix B — Parameter Table

Reproduce the parameter groups from `src/initialization/project_config.m`:
site, simulation, tracker, controller, actuator, energy, weather, analysis.

## Appendix C — Test Results

Paste the output of:

```matlab
addpath('tests');
results = run_unit_tests();
table(results)
```

Expected: 67 passed, 0 failed.

Additional verification commands:

```matlab
run_operating_scenarios('WriteFiles', false);       % 7/7 scenarios pass
validate_robustness_and_effort('WriteFiles', false); % 4/4 robustness checks pass
```

## Appendix D — Reproduction Steps

```matlab
git clone https://github.com/JhonsJSSimatupang/Solar-Tracker-Control-Simulation.git
cd Solar-Tracker-Control-Simulation
run_project
addpath('tests');
summary = run_all_tests();
disp(summary)
```

The runner returns a summary table with one row per stage and throws
`run_all_tests:Failed` when any stage fails, so a CI job can rely on the exit
status.

---

## Writing Checklist

- [ ] Every figure has a caption and a source file.
- [ ] Every table has units.
- [ ] Every requirement in Chapter 3 appears in Chapter 6.
- [ ] Every number matches a committed CSV.
- [ ] GenAI disclosure matches the log.
- [ ] References are real and consistently formatted.
- [ ] No AI-sounding filler; short sentences, concrete claims.
- [ ] Page count and formatting follow the institution template.

---

_Last updated: 2026-12-18_
