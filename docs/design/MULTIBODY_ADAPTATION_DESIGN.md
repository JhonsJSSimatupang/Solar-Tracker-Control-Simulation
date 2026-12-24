# Multibody Adaptation Design (Working Draft)

**Status:** draft — M0 baseline recorded 2026-12-21
**Scope:** simulation only; no physical hardware is required.
**Decisions:** dual-axis azimuth-elevation approved (azimuth first); control-plant scope pending confirmation.

This document defines how the official MathWorks example
*Using the Worm and Gear Constraint Block – Solar Tracker* is adapted into a
closed-loop, electric-drive solar tracker for Challenge Project 249.

---

## 1. Foundation Model (verified in R2026b)

The reference model is opened with:

```matlab
openExample('sm/WormAndGearConstraintExample')
```

Observed structure of the official model:

- `Solar Array` contains three trackers; each tracker has a `Slew Drive`
  built on the `Worm and Gear Constraint` block and a panel revolute joint.
- `Yaw Signal` and `Pitch Signal` are signal-editor trajectories that drive
  joint motion through Simulink-PS converters (`InputMotion`).
- The worm joint uses computed motion/torque; actuator torque at the worm is
  logged through `Motor Power` for information only.
- There is no electric motor, power converter, feedback controller, solar
  position algorithm, or energy metric.

The project keeps the worm-and-gear mechanics and replaces the prescribed
motion with a closed-loop drive chain.

### 1.1 Baseline Measurement (M0 progress)

The working copy and its supporting files are stored in the repository:

- `models/solar_tracker_multibody.slx` — working copy of the example model.
- `models/support/worm_and_gear/WormAndGearConstraintLibrary.slx` — library
  required by the model.
- `models/support/worm_and_gear/WormAndGearConstraintSupport/Data/` and
  `Scripts/` — input data and parameter scripts from the example.
- The model's `PreLoadFcn` and `CloseFcn` callbacks were updated to add and
  remove these support paths relative to the model file.

Copying only the `.slx` is not sufficient: the model links against
`WormAndGearConstraintLibrary.slx` and reads files from the support folders.

Baseline run in R2026b: model loaded from the repository copy with the library
resolved, simulated for 20 s with the default example trajectory and `ode45`.

| Quantity | Baseline value |
|---|---|
| Worm-gear reduction | 50:1 (confirmed from logs) |
| Worm speed, max absolute | 39.27 rad/s (375 rpm) |
| Worm speed, RMS | 19.43 rad/s |
| Worm torque, max absolute | 0.1915 N m |
| Worm torque, RMS | 0.0384 N m |
| Worm torque, 95th percentile absolute | 0.0924 N m |
| Mechanical power at worm, peak | 5.84 W |
| Yaw (gear) angle range | -179.9 to 0 deg |
| Yaw speed, max absolute | 45 deg/s |
| Yaw acceleration, max absolute | 83.8 deg/s^2 |
| Pitch angle range | -60 to -10.07 deg |
| Pitch speed, max absolute | 8.333 deg/s |
| Pitch acceleration, max absolute | 15.95 deg/s^2 |

Notes:

- The 20 s example trajectory is a demonstration profile, not yet a full-day
  Malang tracking profile. Motor sizing must be re-checked on the intended
  operating scenarios.
- The absolute zero pose and sign convention of the yaw and pitch joints
  relative to solar azimuth and elevation still need to be calibrated.

---

## 2. Scope and Axis Selection

- Site: Malang, East Java, Indonesia (-7.9666 deg, 112.6326 deg, UTC+7).
- Final configuration: dual-axis azimuth-elevation tracking.
- Geographic rationale: near the equator the sun's azimuth sweeps a wide
  daily arc, while elevation is high at midday and varies seasonally; both
  axes are needed for consistent normal-incidence tracking.
- Implementation order:
  1. Azimuth (yaw) axis, which is the worm-and-gear slew drive shown in the
     official example.
  2. Elevation (pitch) axis, driven through the panel revolute joint.
- Control plant: one representative tracker taken from the official array is
  proposed for clarity and simulation speed. The full three-tracker array
  remains the reference example. This choice is pending confirmation.

---

## 3. System Architecture

```text
Time, date, site (Malang)
        |
        v
[ Solar Position ] --> [ Target Generator ] --> az_target, el_target
                                                  (limits, slew-rate,
                                                   deadband, night stow)
                                                       |
             +-----------------------------------------+
             v                                         v
     [ Azimuth PID ]                           [ Elevation PID ]
             |                                         |
             v                                         v
   [ H-Bridge + DC Motor ]                   [ H-Bridge + DC Motor ]
             | torque                                  | torque
             v                                         v
   [ Worm & Gear Slew Drive ]                [ Panel Revolute Joint ]
             |                                         |
             +----------------> [ Solar Array ] <------+
                                     |
                         measured angles, voltage, current
                                     |
                          back to the controllers
```

---

## 4. Changes from the Official Example

| Item | Official example | Project design |
|---|---|---|
| Yaw command | `Yaw Signal` (open loop) | `az_target` from solar algorithm + PID |
| Pitch command | `Pitch Signal` (open loop) | `el_target` + PID (phase 2) |
| Actuator | none; worm torque computed | 24 V brushed DC motor + H-bridge (Simscape Electrical) |
| Worm joint | driven through prescribed gear motion | torque input from the motor; speed/position measured |
| Gear/panel joint | follows prescribed motion | responds to mechanical dynamics; angle measured for feedback |
| Sun model | not present | existing `solar_position` / `target_angles` code |
| Validation | example demonstration | step response, sun tracking, motor limits, energy |

---

## 5. Subsystem Design

### 5.1 Target generator

- Reuse the project's solar-position and target-angle functions for Malang.
- Outputs: `az_target`, `el_target`, and a night/stow flag.
- Apply angle limits, slew-rate limits, and a small tracking deadband.
- Calibrate the sign convention and zero position of the example's yaw and
  pitch axes against the solar azimuth/elevation convention before closing
  the loop.

### 5.2 Controller

- Start with a discrete position PID per axis (10 ms sample time).
- Add feedforward from the sun's angular rate to reduce lag.
- Saturate the drive command and apply anti-windup.
- Upgrade to a cascade position-velocity-current structure only if the
  single-loop response does not meet the targets.

### 5.3 Motor and drive

- Simscape Electrical brushed DC motor on a 24 V bus, driven by an H-bridge
  (averaged model first, switching model only if needed).
- Motor parameters are sized from the peak and continuous worm torque and
  speed measured on the reference example, with engineering margin.
- The worm-and-gear constraint supplies the large reduction; no extra
  gearbox model is added unless the measured ratio requires it.

### 5.4 Plant adaptation

- Never edit the MathWorks example in its installation folder; save a copy
  into this repository under `models/`.
- Convert the yaw path so the worm joint accepts motor torque and the gear
  angle is measured for feedback.
- For the elevation axis, drive the panel revolute joint with a second motor
  and measure its angle.
- Preserve the official worm-and-gear geometry and constraint settings so
  the original torque-to-motion relationship remains valid.

---

## 6. Interface Signals (planned)

| Signal | Unit | Notes |
|---|---|---|
| time | s | simulation clock |
| az_target, el_target | deg | from target generator |
| q_az, q_el | deg | measured joint angles |
| motor voltage | V | saturated controller output |
| motor current | A | monitored against limits |
| motor torque | N m | applied to worm / elevation joint |
| night flag | - | triggers stow |

All signs and zero offsets are to be confirmed against the reference model
during M0.

---

## 7. Validation Plan

| ID | Test | Purpose |
|---|---|---|
| V1 | Reference example runs unchanged | baseline sanity check |
| V2 | Axis step response with PID | settling time, overshoot, steady-state error |
| V3 | Sun tracking on the physical model (short horizon) | RMS/max tracking error, motor voltage and current |
| V4 | Energy comparison vs fixed panel | net gain including actuator consumption |
| V5 | Robustness scenarios (optional) | saturation, night/stow, disturbances |

Numerical acceptance thresholds are provisional until baseline data from M0
are available.

---

## 8. Milestones

- **M0 — Design freeze and measurement (in progress):** working copy saved,
  library/support files copied, baseline 20 s run recorded. Remaining: sign
  and zero calibration, plus torque/speed checks on representative Malang
  tracking profiles.
- **M1 — Azimuth closed loop:** motor, H-bridge, and PID on the yaw axis;
  step-response tests.
- **M2 — Solar target integration:** connect the Malang target generator.
- **M3 — Elevation axis:** second motor and controller.
- **M4 — Validation, energy study, tests, documentation, clean-clone check.**

---

## 9. Open Decisions

1. ~~Final configuration: dual-axis (recommended) or single-axis minimum.~~
   Resolved: dual-axis approved; azimuth implemented first.
2. Plant for the control model: one representative tracker (recommended) or
   all three trackers from the official array.
3. Numerical acceptance thresholds to be fixed after baseline measurements.

---

> **Update 2026-12-24:** the H-bridge, relay, and bus capacitor described in
> section 10 were replaced by an ideal averaged drive (controlled voltage source,
> ±5 V), which removed the solver minimum-step warnings. The step target now
> comes from a From Workspace block, so `run_multibody_tracking` can feed the
> computed solar azimuth. The figures in 10.3–10.6 describe the earlier drive.
> Tracker2 and Tracker3 now copy Tracker1's measured azimuth instead of the
> example's Yaw Signal (commented out in the model). Section 11 describes the
> current model.

## 10. M1 Azimuth Closed Loop (2026-12-22)

### 10.1 Working architecture

`solar_tracker_closed_loop.slx` keeps the official worm-and-gear mechanics for
the azimuth slew drive but closes the loop around the worm joint.

```
az_target -> error -> discrete PID -> abs()  -> gain 5 -> SPSC -> DutySrc --+
                                  \-> Relay (+-0.004 V hysteresis) -> RevSrc -+
                                                                             v
                                                                            [Azimuth H-Bridge, averaged, 24 V]
                                                                             |
                                                                             v
[Worm Revolute] <-> Rotational Multibody Interface <-> DC Motor (24 V PMDC, Ra=1.0 Ohm)
        |                                                                     ^
        +--> Gear Revolute (50:1) --> Azimuth Angle Sensor (deg) -------------+ feedback
```

The electrical network is grounded through `ERef Control` (H-bridge REF,
DutySrc negative, RevSrc negative, BRK tied low) and `ERef Motor` (motor
terminal negative). The single top-level `Solver Configuration` covers the
connected multibody, rotational, and electrical network; the duplicate
`Solver Elec` block was deleted.

### 10.2 Verified interface findings

- Rotational Multibody Interface: `LConn(1)` torque output, `RConn(1)` speed
  input, `RConn(2)` rotational conserving port, `LConn(2)` reference side.
- Worm Revolute: `InputTorque` mode, `ComputedMotion`, velocity sensed. Torque
  enters on `LConn(2)`, speed leaves on `RConn(2)`.
- Gear Revolute: `ComputedMotion`, position sensed. Angle leaves on `RConn(2)`.
- Slew Drive outputs: `RConn(2)` worm speed, `RConn(3)` worm torque command,
  `LConn(2)` gear angle in degrees.
- DC Motor: `LConn(1)` electrical positive, `RConn(1)` electrical negative,
  `LConn(2)` mechanical rotor port, `RConn(2)` case.
- H-bridge averaged mode accepts 0-5 V duty on PWM; 0.5 V = 10 %, 1.25 V =
  25 %, 2.5 V = 50 % (A_PWM = 5 V). REV 0 V = forward, 5 V = reverse.

The working copy uses only `Solar Tracker1` as the controlled plant. Tracker2
and Tracker3 remain in the model as open-loop copies driven by the original
signals. Removing them is recommended once the single-axis tests are frozen,
but was intentionally delayed so the official array structure stays available
for comparison. This single-tracker assumption still needs explicit
confirmation from the project owner.

### 10.3 Actuator parameters used for M1

| Parameter | Value | Basis |
|---|---|---|
| DC bus / H-bridge Vm | 24 V | nominal 24 V actuator bus |
| Ra | 1.0 Ohm | preliminary |
| La | 0.2 mH | preliminary |
| Kv | 0.030 V/rpm | preliminary, about 0.286 V s/rad |
| Ki | 0.2865 N m/A | preliminary |
| J (motor rotor) | 120 (block unit) | placeholder; actual rotor-plus-reflected-inertia tuning still required |
| lam (viscous loss) | 2e-4 (block unit) | placeholder |
| DC bus capacitor | 100 uF, 0.01 Ohm ESR | added across motor terminals to remove numerical voltage impulses at switching events |

These motor values are plausible for a small 24 V geared PMDC actuator and give
torque margin over the baseline peak worm torque (0.1915 N m) and speed margin
over the baseline peak worm speed (375 rpm), but they are not yet a vendor
datasheet model. The inertia values must be reviewed before claiming physical
validity.

### 10.4 Controller

- Discrete PID, sample time 10 ms, Parallel form.
- P = 0.08, I = 0.12, D = 0.003, derivative filter N = 20.
- Output saturation +/-0.5 (normalized command), output clamping anti-windup.
- `PWM Duty Gain = 5` maps the saturated command magnitude to the 0-5 V duty
  input; the Relay block uses +/-0.004 V hysteresis to select forward/reverse
  and avoid chattering at zero crossings.

### 10.5 Step-response validation (V2)

Test: initial yaw angle 0 deg, step to 30 deg at t = 0.1 s, simulation stop
2.5 s, solver `ode23t`, fixed model parameters as saved on disk.

| Metric | Value |
|---|---|
| Peak yaw | 30.901 deg |
| Overshoot | 0.901 deg (3.00 %) |
| Rise time 5-95 % | 0.570 s |
| Settling time +/-0.6 deg | 1.250 s |
| Settling time +/-0.3 deg | 1.580 s |
| Settling time +/-0.1 deg | 2.220 s |
| Settling time +/-0.05 deg | 2.365 s |
| Final yaw (2.5 s) | 30.037 deg |
| Mean steady-state error, last 0.5 s | -0.112 deg |
| Motor voltage range | 0 to 12 V (max |v| = 12.00 V) |
| Peak motor current | 11.07 A |
| RMS motor current | 2.43 A |
| Peak electrical torque | 3.17 N m |
| Peak motor speed | 41.74 rad/s |
| Peak worm speed | 2391.8 deg/s (398.6 rpm) |
| Peak gear speed | 47.84 deg/s |

The simulation is repeatable after saving, closing, and reloading the model
from disk with its callbacks.

### 10.6 Known numerical issue

Without the 100 uF bus capacitor, motor terminal voltage showed short
numerical impulses up to about 5.1e6 V at H-bridge switching instants. Adding
the capacitor bounded motor voltage to 12.00 V. The solver still reports
minimum-step-size warnings at some switching events (for example near 0.10 s
and during direction reversals), although the run completes with finite,
consistent mechanical results. Before final validation, the H-bridge drive
should be made smooth (for example rate-limiting REV, adding a small bus
filter or series resistance, or using a more detailed converter model) and the
current logging discrepancy on the H-bridge `i2` node (reported peak about
111.7 A against 11.07 A at the motor) should be resolved. Controller tuning
can then be refined for lower overshoot and faster settling.

## 11. Dual-axis closed loop (2026-12-24, current)

**Motor, both axes:** maxon RE 40 148867 (0.299 Ω, 0.0824 mH, 30.2 mN·m/A,
142 g·cm², 137 mA no-load), from the
[manufacturer data](https://www.maxongroup.com/maxon/view/product/148867).
maxon marks the part *not recommended for new designs*.

**Drive:** `V = Ke·ω + u`, with `ω` passed through a 2 ms filter and
`|u| ≤ Ra·6 A`, so the motor current is limited to 6 A.

| Axis | Transmission | PID (P / I / D) | Extra |
|---|---|---|---|
| Azimuth | 50:1 worm gear (example) | 0.15 / 0.04 / 0.05 | — |
| Tilt | 500:1 ideal Simscape Gear Box | 0.15 / 0.11 / 0.05 | gravity feedforward, `G` = 56 N·m |

The example panel needs up to 56 N·m against gravity (48.5 N·m measured at
q = -60°), far more than the 5.9 N·m assumed for the 12 kg panel of the
two-axis plant. With 150:1 the tilt axis could not hold it, so the multibody
tilt uses 500:1. The gearbox has no losses and can be back-driven.

**North reference:** the example defines none. This project sets world +X east,
+Y north, +Z up. The panel normal is the Y axis of the tilt follower frame,
read by a Transform Sensor. Yaw is positive counter-clockwise seen from above,
so the azimuth joint target is `zeroAzimuth − sun azimuth`, where
`zeroAzimuth` = 90° is measured in the model. A built tracker would still need
calibration on site.

**Results** (`run_multibody_tracking`, 19/19 checks): azimuth step 7.07 %
overshoot, 2.50 s settling; tilt step 7.35 %, 4.86 s; tilt down-step 8.38 %,
5.39 s; pointing error 0.112° RMS and 0.242° maximum over a compressed day;
largest tilt 84.18°; peak current 5.99 A azimuth, 5.31 A tilt.
