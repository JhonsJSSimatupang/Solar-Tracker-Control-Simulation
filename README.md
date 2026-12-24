# ☀️ Solar Tracker Control Simulation

**A simulated solar tracker that computes where the sun is, turns a motor to face it, and proves it works.**

[![Program](https://img.shields.io/badge/MathWorks%20Excellence%20in%20Innovation-Project%20249-orange)](https://github.com/mathworks/MATLAB-Simulink-Challenge-Project-Hub/tree/main/projects/Solar%20Tracker%20Control%20Simulation)
[![MATLAB](https://img.shields.io/badge/MATLAB-R2026b-orange?logo=mathworks&logoColor=white)](https://www.mathworks.com/products/matlab.html)
[![Simscape Multibody](https://img.shields.io/badge/Simscape-Multibody-0076A8)](https://www.mathworks.com/products/simscape-multibody.html)
[![License](https://img.shields.io/badge/License-BSD--2--Clause-green)](LICENSE)

<p align="center">
  <img src="docs/images/tracker_3d.gif" alt="Three solar panels rotating together as they follow the sun" width="600"><br>
  <i>One day, sunrise to sunset. Tracker 1 is motor-driven and controlled; the other two copy its angle.</i>
</p>

| At a glance | |
|---|---|
| **Goal** | Keep a PV panel facing the sun to collect more energy |
| **Site** | Malang, Indonesia (7.97° S, 112.63° E, UTC+7) |
| **Axes** | Azimuth and elevation |
| **Actuator** | 24 V brushed DC motor with worm gear |
| **Controller** | PID, 10 ms step |
| **Energy gain** | **+32.0 %** net per day, dual-axis vs fixed (21 March, clear sky) |
| **Run it** | `run_project` |

**Contents:** [Use case](#-use-case) · [How it works](#️-how-it-works) · [Models](#-the-models) · [Getting started](#-getting-started) · [Results](#-simulation-results) · [Files](#-repository-structure) · [Limitations](#️-limitations) · [Documentation](#-documentation)

---

## 📌 Overview

A fixed solar panel only faces the sun directly for a short part of the day. A **solar tracker** rotates the panel so sunlight keeps hitting it at a small *angle of incidence*.

This project answers three questions by simulation:

1. **Where is the sun?** Computed from date, time and location.
2. **Can a motor and controller follow it?** Tested on motor, gear and mechanical models.
3. **Is it worth the motor's own energy?** Net energy is compared with a fixed panel.

---

## 🎯 Objectives

- Compute solar position and the matching panel angles.
- Model the motors, gears and mechanics of the tracker.
- Design and validate the axis controllers.
- Compare fixed, single-axis and dual-axis energy, including actuator consumption.

---

## 👥 Use case

Who uses the system and what they can do with it:

```mermaid
flowchart LR
    user(["👤 Student / Engineer"])
    reviewer(["👤 Reviewer"])

    subgraph system["Solar Tracker Simulation"]
        uc1(["Run the whole project"])
        uc2(["Watch the tracker in 3D"])
        uc3(["Check controller performance"])
        uc4(["Compare energy: fixed vs tracking"])
        uc5(["Change site, date or parameters"])
        uc6(["Run automated tests"])
    end

    user --> uc1
    user --> uc2
    user --> uc5
    reviewer --> uc1
    reviewer --> uc3
    reviewer --> uc4
    reviewer --> uc6
```

| Use case | How | What you get |
|---|---|---|
| Run the whole project | `run_project` | A PASS/FAIL table, figures and CSV metrics |
| Watch the tracker in 3D | Open and run `models/solar_tracker_closed_loop.slx` | Mechanics Explorer animation |
| Check controller performance | `run_multibody_tracking` | Step response and tracking error |
| Compare energy | `compare_daily_energy`, `compare_tracker_axes` | Daily and annual energy tables |
| Change site, date, parameters | Edit `src/initialization/project_config.m` | All stages use the new values |
| Simulate cloudy and rainy days | `run_weather_scenarios` | Scenario checks and energy table |
| Simulate motor and sensor faults | `run_fault_scenarios` | Detection and safe-state checks |
| Run automated tests | `run_all_tests` | One summary table |

---

## ⚙️ How it works

### From date and time to panel movement

```mermaid
flowchart TD
    A["📍 Site, date, time"] --> B["☀️ Solar position<br/>azimuth, elevation"]
    B --> C["🎯 Target angles<br/>limits, night stow"]
    C --> D["🧮 PID controller"]
    D --> E["⚡ Drive<br/>voltage limit"]
    E --> F["🔄 DC motor<br/>+ worm gear"]
    F --> G["🟦 Panel angle"]
    G -- measured angle --> D
    G --> H["🔋 Irradiance<br/>and energy"]
```

### The control loop

Each controlled axis repeats this every 10 ms:

```mermaid
sequenceDiagram
    participant S as Solar algorithm
    participant C as PID controller
    participant M as Motor and gear
    participant P as Panel
    S->>C: target angle
    loop every 10 ms
        P->>C: measured angle
        C->>C: error = target - measured
        C->>M: voltage (limited)
        M->>P: torque through the worm gear
    end
```

### Operating modes

`src/controllers/tracker_mode_logic.m` decides when the motors should move. It produces the commands of the [weather scenarios](#weather-scenarios), which drive the Simscape plant. It is not built into the saved Simulink models.

```mermaid
stateDiagram-v2
    [*] --> NIGHT_STOW
    NIGHT_STOW --> DAY_TRACK: sun rises
    DAY_TRACK --> DEADBAND_HOLD: error within 0.5°
    DEADBAND_HOLD --> DAY_TRACK: error above 0.5°
    DAY_TRACK --> CLOUD_HOLD: cloudy
    CLOUD_HOLD --> DAY_TRACK: clear again
    DAY_TRACK --> NIGHT_STOW: sun sets
    DAY_TRACK --> FAULT_SAFE: fault
    FAULT_SAFE --> DAY_TRACK: fault cleared and reset
```

---

## 🧩 The models

Each model answers a different question, so no single model has to do everything.

| Model | Question | Time span |
|---|---|---|
| `solar_tracker_closed_loop.slx` | Does a real worm-gear mechanism follow the sun? | 1 day, compressed to 60 s |
| `solar_tracker_plant.slx` | Do the motors and both PID loops behave within limits? | Seconds to 2 hours |
| `solar_tracker.slx` | How well does tracking go over a whole day? | 24 hours |
| `solar_tracker_faults.slx` | Are motor and sensor faults detected and made safe? | 60 s per fault |

### 1. Multibody dual-axis closed loop

Built on the MathWorks example *Using the Worm and Gear Constraint Block - Solar Tracker*, which the project brief names as the foundation. Both axes of Tracker 1 are closed with a DC motor (Simscape Electrical) and a discrete PID; Trackers 2 and 3 copy its measured angles.

| Axis | Transmission | Drive |
|---|---|---|
| Azimuth | 50:1 worm gear from the example | averaged drive, motor current limited to 6 A |
| Tilt | 500:1 ideal gearbox | same, plus gravity feedforward |

The tilt ratio is much higher than the 150:1 of the two-axis plant because the example's panel is far heavier and more top-heavy than the 12 kg panel assumed there: up to 56 N·m of gravity torque instead of 5.9 N·m.

![Multibody model, top level](docs/images/model_closed_loop.png)

<details>
<summary><b>Inside Tracker 1: controller, drive, motor and mechanics</b></summary>

![Tracker 1 drive chain](docs/images/model_tracker_drive.png)

</details>

### 2. Motor and control plant

Both axes, each with an explicit DC motor, gear and full PID loop.

<details>
<summary><b>Show the model</b></summary>

![Two-axis Simscape plant](docs/images/model_plant.png)

</details>

### 3. 24-hour tracking model

A lightweight Simulink model with simplified axis dynamics, fast enough for a full day.

### 4. Fault and protection model

A copy of the motor plant with fault injection, a detector and a safe state. It is built by `models/build_fault_model.m`.

<details>
<summary><b>Show the model</b></summary>

![Plant with fault injection and protection](docs/images/model_faults.png)

</details>

---

## 🚀 Getting Started

### Prerequisites

| Product | Needed for |
|---|---|
| MATLAB and Simulink **R2026b** | everything (the models are saved in R2026b) |
| Simscape, Simscape Electrical | motor and plant models |
| Simscape Multibody | the multibody stage (skipped if missing) |

No external data, Python packages or third-party libraries are needed. See [Environment Setup](docs/SETUP.md).

### Run it

```bash
git clone https://github.com/JhonsJSSimatupang/Solar-Tracker-Control-Simulation.git
```

Open the folder in MATLAB, then:

```matlab
run_project
```

That is all: no workspace preparation and no code edits.

```mermaid
flowchart TD
    R(["run_project"]) --> S1["Check environment<br/>and load parameters"]
    S1 --> S2["Compute solar trajectory"]
    S2 --> S3["24-hour tracking simulation"]
    S3 --> S4["Motor checks<br/>and plant validation"]
    S4 --> S5["Multibody step test<br/>and sun tracking"]
    S5 --> S6["Daily and annual energy"]
    S6 --> S7["Weather scenarios<br/>clear, cloudy, rainy"]
    S7 --> S8["Fault scenarios<br/>motor and sensor"]
    S8 --> S9["64 unit tests"]
    S9 --> OK(["PASS / FAIL table"])
```

A successful full run reports **14 stages passed** and takes several minutes.

| Option | Effect |
|---|---|
| `'Profile', 'quick'` | Skips energy studies, weather and fault scenarios, and unit tests |
| `'IncludePlant', false` | Skips the Simscape, multibody and fault stages; weather scenarios run without the plant |
| `'ShowPlots', false` | No figure windows |
| `'WriteFiles', false` | Writes nothing to disk |
| `'StopTime', 3600` | One-hour run of the 24-hour model |
| `'RebuildModels', true` | ⚠️ Rebuilds models from scripts and **overwrites saved diagram layouts** |

### Watch the 3D animation

```matlab
open_system('models/solar_tracker_closed_loop')
```

Press **Run**. Mechanics Explorer opens; the default run is a 30° azimuth step with the tilt held at 60°. The animation above shows a full day, with the computed sun position as the target of both axes. `run_multibody_tracking` repeats that day and reports the pointing error and figure, without opening the animation.

### Other commands

| Command | Purpose |
|---|---|
| `run_multibody_tracking` | Multibody checks only (add `src` to the path first) |
| `run_weather_scenarios` | Weather scenarios only (add `src` to the path first) |
| `run_fault_scenarios` | Fault scenarios only (add `src` to the path first) |
| `run_unit_tests` | 64 unit tests (in `tests/`) |
| `run_all_tests` | Full gate with a summary table (in `tests/`) |
| `run_steps.m`, `run_everything` | ⚠️ Developer utilities that **rebuild the models** |

---

## 📊 Simulation Results

All numbers are produced by scripts in this repository.

### Multibody dual-axis loop

| Check | Azimuth | Tilt | Target |
|---|---:|---:|---:|
| 30° step overshoot | 7.1 % | 7.4 % | ≤ 10 % |
| Settling time (2 %) | 2.50 s | 4.86 s | ≤ 15 s |
| Final error | 0.013° | 0.004° | ≤ 0.2° |
| Sun tracking error, RMS | 0.016° | 0.11° | ≤ 0.5° |
| Peak motor current | 5.99 A | 5.31 A | ≤ 6.12 A |

The angle between the panel normal and the sun is **0.11° RMS** (0.24° maximum, target ≤ 1° RMS). A tilt step back down, with gravity helping, overshoots 8.4 %.

![Multibody step and tracking response](results/figures/multibody_tracking.png)

Targets are this project's own, not MathWorks rules.

### Two-axis motor and control plant

| Scenario | Azimuth | Elevation | Target |
|---|---:|---:|---:|
| Step overshoot | 8.05 % | 5.93 % | ≤ 10 % |
| Step settling time (2 %) | 9.23 s | 8.57 s | ≤ 15 s |
| Steady-state error | 0.001° | 0.003° | ≤ 0.2° |
| 2-hour tracking RMSE | 0.0079° | 0.0066° | ≤ 0.5° |
| Peak current | 6.00 A | 6.00 A | ≤ 6.1 A |

![Plant validation](results/figures/plant_validation.png)

### Energy

Daily, 21 March 2026, clear sky, 1.6 m² panel, 18 % efficiency:

| Configuration | PV (kWh) | Actuator (kWh) | Net (kWh) | Net gain |
|---|---:|---:|---:|---:|
| Fixed, tilt 8° | 1.836 | 0 | 1.836 | — |
| Single-axis azimuth | 2.299 | 0.006 | 2.292 | +24.9 % |
| **Dual-axis** | **2.449** | **0.025** | **2.424** | **+32.0 %** |

![Daily energy comparison](results/figures/daily_energy_comparison.png)

Annual direct-beam estimate (no diffuse light, no actuator energy):

| Configuration | kWh/m²/year | Gain |
|---|---:|---:|
| Fixed, tilt 8° | 2276.6 | — |
| Single-axis azimuth, tilt 43° | 3062.2 | +34.5 % |
| Horizontal north–south single-axis | 3115.4 | +36.8 % |
| Dual-axis (ideal) | 3264.5 | +43.4 % |

![Annual energy comparison](results/figures/axis_comparison.png)

These are clear-sky **upper bounds**.

### Weather scenarios

Three synthetic days on 21 March: **clear**, **partly cloudy** (five passing clouds) and **rainy** (overcast all day). The mode logic decides what the tracker does: at 70 % cloud cover or more it holds position.

![Commands on clear, partly cloudy and rainy days, plant response during a cloud, and energy](results/figures/weather_scenarios.png)

| Scenario | What was checked | Result |
|---|---|---|
| Clear | Pointing error at sunrise, noon and sunset (RMS) | 0.29° or less |
| Partly cloudy | Holds under every cloud, then catches up | 5 of 5 clouds |
| Rainy | No tracking movement | under 0.5° of panel motion |
| Sunrise / sunset | Speed, tilt limit, motor current | at most 1.54°/s, 84.4°, 2.31 A |
| Night | Panel at stow, motors not commanded | pass |

| Net energy (kWh/day) | Clear | Partly cloudy | Rainy |
|---|---:|---:|---:|
| Fixed, tilt 8° | 1.836 | 1.607 | 0.453 |
| Tracker, ignoring cloud | 2.423 | 2.017 | 0.393 |
| Tracker, holding in cloud | 2.423 | 2.018 | 0.424 |

Holding in cloud barely matters on a partly cloudy day and helps on a rainy one. On the rainy day the tracker still loses to the fixed panel, because this model assumes the worm gear is not self-locking and counts motor current to hold the panel. Cloud effects use the Kasten and Czeplak (1980) relations; they are not measured weather.

The mode logic runs over the full 24 hours. The Simscape plant follows it in five windows (sunrise, noon, sunset, a passing cloud, a rainy sunrise), not the whole day.

### Fault scenarios

One fault at a time is injected while both axes are moving. The first fault detected is latched: both motors are disconnected and both holding brakes engage.

| Fault | Detected as | Detection time |
|---|---|---:|
| Azimuth sensor stuck | sensor mismatch | 1.00 s |
| Tilt sensor stuck | sensor mismatch | 0.79 s |
| Azimuth sensor lost | sensor invalid | 0.01 s |
| Tilt sensor offset 10° | sensor invalid | 0.01 s |
| Azimuth motor open | motor open | 0.29 s |
| Tilt motor open | motor open | 0.55 s |
| Azimuth axis jammed | motor stall | 1.96 s |

In the safe state motor current is zero and the panel drifts less than 0.06°. No false alarm occurred on a ramp, a sunrise or the end of a passing cloud.

![Sensor stuck, motor open, and the effect of the holding brake](results/figures/fault_scenarios.png)

- **A holding brake is required.** Without it the panel moves 5° within 0.1 to 0.4 s of the safe state, because this model does not assume a self-locking worm gear.
- **A stuck sensor costs about 5° of overshoot** before it is found.
- **A tilt motor that opens lets the panel fall about 17°** before it is detected, because the drive can be back-driven.
- The detector uses angle, voltage and current only. It was tuned without sensor noise and relies on the armature resistance value.

<details>
<summary><b>24-hour tracking model</b></summary>

| Metric | Azimuth | Tilt |
|---|---:|---:|
| RMS error | 0.187° | 0.078° |
| Maximum error | 3.94° | 1.32° |

The largest errors occur at sunrise and sunset, when the target jumps between stow and daytime positions.

![24-hour tracking response](results/figures/tracking_response.png)

</details>

<details>
<summary><b>Actuator sizing and motor model checks</b></summary>

| Quantity | Azimuth (100:1) | Elevation (150:1) |
|---|---:|---:|
| Required output torque | 11.40 N·m | 17.06 N·m |
| Motor current | 5.39 A | 5.38 A |
| Current limit | 6 A | 6 A |
| Torque margin | 1.11 | 1.12 |

Motor: **maxon RE 40, part 148867** (24 V, 150 W; 0.299 Ω, 30.2 mN·m/A, 6 A nominal), from the [manufacturer data](https://www.maxongroup.com/maxon/view/product/148867). The torque margin is small: at the worst-case design load the motor runs at 90 % of its nominal current.

The motor model is compared with closed-form results:

| Check | Reference | Simulated |
|---|---:|---:|
| No-load speed at 24 V | 796.708 rad/s | 792.163 rad/s |
| Current ceiling | 6 A | 6.000 A |
| Speed rise time | 0.268 s | 0.267 s |
| Bus voltage ceiling | 24 V | 24.000 V |

Details: [G2 Design Calculations](docs/design/G2_DESIGN_CALCULATIONS.md). This sizing uses the gear ratios and panel of the two-axis plant, not those of the multibody example.

</details>

---

## 📂 Repository Structure

```text
Solar-Tracker-Control-Simulation/
├── run_project.m        ← start here
├── models/              Simulink, Simscape and Multibody models
│   └── support/         library and data from the MathWorks example
├── src/
│   ├── sun_position/    where the sun is, and the target angles
│   ├── multibody/       tests for the multibody model
│   ├── controllers/     operating mode logic and fault detector
│   ├── energy/          irradiance, energy, actuator consumption
│   ├── scenarios/       weather days and fault injection
│   ├── analysis/        axis comparison and motor sizing
│   └── initialization/  all project parameters
├── tests/               automated tests
├── results/             generated figures and CSV metrics
├── docs/                reports, design and records
└── v2/                  separate experimental variant (not the submission entry point)
```

| Key file | What it does |
|---|---|
| `run_project.m` | Runs every stage and prints PASS/FAIL |
| `src/initialization/project_config.m` | Site, date, panel, motor and controller values |
| `src/sun_position/solar_position.m` | Solar azimuth and elevation (NOAA/Meeus) |
| `src/sun_position/target_angles.m` | Panel angles from sun position, limits, night stow |
| `src/multibody/run_multibody_tracking.m` | Step and sun-tracking test of the multibody model |
| `models/verify_axis_plant.m` | Motor model vs closed-form results |
| `models/apply_motor_data.m` | Writes the motor values into the saved plant without rebuilding it |
| `models/validate_tracker_plant.m` | Closed-loop checks on the two-axis plant |
| `src/energy/compare_daily_energy.m` | Daily energy, fixed vs tracking |
| `src/scenarios/run_weather_scenarios.m` | Clear, cloudy, rainy, sunrise, sunset, night |
| `src/controllers/detect_axis_fault.m` | Motor and sensor fault detection |
| `src/scenarios/run_fault_scenarios.m` | Fault detection and safe state |
| `src/analysis/compare_tracker_axes.m` | Annual comparison of axis options |

---

## ⚠️ Limitations

- **Simulation only.** No hardware has been built or measured.
- **Two different mechanisms:** the multibody model uses the example's panel with a 50:1 azimuth worm and a 500:1 tilt gearbox; the plant and sizing assume a 12 kg panel with 100:1 and 150:1. They are not the same hardware.
- **Multibody tilt gearbox** is ideal: no efficiency loss, no backlash, not self-locking. The joint angle carries a ripple of a few tenths of a degree.
- **North** is defined inside the model (world X east, Y north) and checked in simulation. A built tracker still needs calibration on site.
- **Compressed time:** the multibody sun-tracking day lasts 60 simulated seconds.
- **Motor:** electrical data are from the maxon web datasheet, and maxon marks this part *not recommended for new designs*. Gear efficiency, friction and panel inertia are still estimates. The averaged drive ignores PWM switching.
- **Weather is synthetic:** the main energy figures are clear-sky upper bounds. Cloudy and rainy days use fixed, made-up cloud profiles; soiling, shading and rain itself are not modelled.
- **One site:** tuned and evaluated for Malang only.
- **Faults:** one fault at a time, without sensor noise. The brake is an ideal viscous brake, and reset after repair is covered only by the mode-logic unit tests.

---

## 📚 Documentation

| Document | Content |
|---|---|
| [Requirements Checklist](docs/REQUIREMENTS_CHECKLIST.md) | Official requirements and evidence |
| [System Design](docs/SYSTEM_DESIGN.md) | Architecture and design decisions |
| [Multibody Design Notes](docs/design/MULTIBODY_ADAPTATION_DESIGN.md) | How the MathWorks example was adapted |
| [Test Plan](docs/TEST_PLAN.md) | Test cases and pass criteria |
| [Capstone Report](docs/CAPSTONE_REPORT.md) | Report draft |
| [Verification Report](docs/VERIFICATION_REPORT.md) | Earlier run record (13 November 2026) |
| [Environment Setup](docs/SETUP.md) | Toolboxes and setup |
| [References](docs/REFERENCES.md) | Sources |
| [AI Usage Log](docs/AI_USAGE_LOG.md) | Record of generative AI use |

Key methods: NREL/NOAA solar position equations; J. Meeus, *Astronomical Algorithms* (1998); Meinel & Meinel, *Applied Solar Energy* (1976) clear-sky model; Duffie & Beckman, *Solar Engineering of Thermal Processes* (2013) isotropic sky model.

---

## 🤖 Generative AI Usage

Generative AI was used as a development assistant: **OpenCode (DeepSeek)** and **Claude Code**, for code drafting, debugging, model changes, documentation and test suggestions. Every session is recorded in the [AI Usage Log](docs/AI_USAGE_LOG.md). Results and figures come from running the scripts and models in this repository.

The author is responsible for reviewing, testing and being able to explain the submitted work. Author review of the Claude Code sessions (AI-021 onward) is still pending.

---

## 🙏 Third-party material

`models/support/worm_and_gear/`, `models/solar_tracker_multibody.slx` and the mechanical part of `models/solar_tracker_closed_loop.slx` come from the MathWorks example *Using the Worm and Gear Constraint Block - Solar Tracker* and remain copyright The MathWorks, Inc. The BSD 2-Clause license of this repository does not apply to them.

---

## 👤 Author

**Jhons Janner Samuel S.** — Capstone Project, MathWorks Excellence in Innovation, Project 249.

## 📄 License

[BSD 2-Clause](LICENSE)
