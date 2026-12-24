# 🤖 AI Usage Log

## Solar Tracker Control Simulation

> This log records every non-trivial use of generative AI in the project. It exists to satisfy the MathWorks Generative AI Guidelines and to protect the team's academic integrity.

---

## 1. Rules

### Allowed

- Explaining concepts and MATLAB/Simulink syntax.
- Drafting boilerplate, comments, and documentation.
- Debugging error messages.
- Suggesting test cases.
- Reviewing code for style or possible issues.

### Not allowed

- Submitting code that the team cannot explain.
- Generating simulation results or data.
- Copying AI output without testing.
- Using AI to write the core engineering justification without team verification.
- Hiding AI contributions.

### Try-first rule

- Write the problem statement and attempt a manual solution before asking AI.
- Use AI to compare approaches or unblock you, not to replace the attempt.
- Core design decisions must be made and documented by the team first.

### Required

- Log every non-trivial AI interaction.
- Review and test all AI-assisted output.
- Add a code comment for non-trivial AI-assisted changes.
- Be ready to explain or modify the work during evaluation.

---

## 2. Human Verification Protocol

For every non-trivial AI-assisted change:

1. Read the output line by line.
2. Explain it to a teammate without the AI chat open.
3. Run it on at least two test cases.
4. Change one parameter and predict the effect before running.
5. Record the verification in this log.
6. Commit only after the verification passes.

### Code comment format

```matlab
% AI-assisted: <what the AI helped with>.
% Reviewed and tested by <name> on <YYYY-MM-DD>.
```

---

## 3. Log

| ID | Date | Team member | Tool / model | Purpose | Prompt summary | Output used | Verification performed | Files affected |
|---|---|---|---|---|---|---|---|---|
| AI-001 | 2026-11-09 | Jhons | OpenCode / DeepSeek | Repository structure review | Asked for a recommended repository structure | Directory layout and README outline | Reviewed against MathWorks repository guidelines; `run_project` tested in MATLAB | `README.md`, `run_project.m`, `.gitignore`, `docs/` |
| AI-002 | 2026-11-09 | Jhons | OpenCode / DeepSeek | Solar position implementation and unit tests | Asked for a NOAA/Meeus implementation, NREL SPA validation, and unit tests | `solar_position.m`, `solar_vector.m`, `panel_normal.m`, `angle_of_incidence.m`, `test_solar_position.m` | NREL SPA golden case reproduced; 10/10 tests pass; equations reviewed line by line; parameter variation checked | `src/sun_position/`, `tests/unit/test_solar_position.m` |
| AI-003 | 2026-11-09 | Jhons | OpenCode / DeepSeek | Target angles and axis energy comparison | Asked for the panel-tilt conversion and an annual comparison of fixed, single-axis, and dual-axis trackers | `target_angles.m`, `compare_tracker_axes.m`, `test_target_angles.m`, `test_axis_comparison.m` | 19/19 tests pass; annual values reproduced in MATLAB; CSV and PNG inspected; tilt sweep checked | `src/sun_position/target_angles.m`, `src/analysis/compare_tracker_axes.m`, `tests/unit/`, `results/` |
| AI-004 | 2026-11-09 | Jhons | OpenCode / DeepSeek | Dual-axis design documentation update | Asked to update the design, test plan, and parameters after the team selected dual-axis | `SYSTEM_DESIGN.md`, `TEST_PLAN.md`, `setup_project.m`, `README.md` | Cross-checked against the official project brief; tests rerun after the changes; team decision recorded in the development log | `docs/`, `src/initialization/setup_project.m`, `README.md` |
| AI-005 | 2026-11-09 | Jhons | OpenCode / DeepSeek | Gate G2 actuator sizing | Asked for a static torque, current, voltage, and speed sizing for both axes and a reproducible design note | `design_sizing.m`, `test_design_sizing.m`, `G2_DESIGN_CALCULATIONS.md`, `project_config.m` | Torque balance, gravity term, and current calculation checked by hand; 24/24 tests pass; Code Analyzer clean; results compared with the motor nameplate values | `src/analysis/design_sizing.m`, `tests/unit/test_design_sizing.m`, `docs/design/G2_DESIGN_CALCULATIONS.md`, `docs/SYSTEM_DESIGN.md` |
| AI-006 | 2026-11-09 | Jhons | OpenCode / DeepSeek | Clear-sky irradiance and daily energy model | Asked for a Meinel/isotropic clear-sky model, POA irradiance, energy integration, and daily comparison | `clear_sky_irradiance.m`, `plane_of_array_irradiance.m`, `energy_metrics.m`, `daily_energy_simulation.m`, `compare_daily_energy.m`, `test_energy_model.m` | Hand-checked zenith DNI, air-mass DNI, horizontal-panel POA = GHI, and 2 h integration; 34/34 tests pass; daily CSV and PNG inspected; Code Analyzer clean | `src/energy/`, `tests/unit/test_energy_model.m`, `results/metrics/daily_energy_comparison.csv`, `results/figures/daily_energy_comparison.png` |
| AI-007 | 2026-11-09 | Jhons | OpenCode / DeepSeek | Supervisory mode, deadband, and fault-safe logic | Asked for a pure-function supervisor with day, deadband, night, cloud, and fault modes plus tests | `tracker_mode_logic.m`, `test_mode_logic.m` | Mode priority, azimuth wrap, hysteresis, and limit clamping reviewed line by line; 15/15 mode tests pass; full suite 49/49; Code Analyzer clean | `src/controllers/tracker_mode_logic.m`, `tests/unit/test_mode_logic.m` |
| AI-008 | 2026-11-09 | Jhons | OpenCode / DeepSeek | Baseline model, one-click run, and repository cleanup | Asked to merge the demo workflow into `run_project`, fix the duration and extrapolation bugs, and remove duplicate files | `run_project.m`, `build_solar_tracker_model.m`, `solar_tracker.slx`, `.gitignore`, `LICENSE` | 49/49 tests pass; model simulates end-to-end; `run_project` regenerates the metrics and figure; removed files verified as duplicates or generated artifacts | `run_project.m`, `models/`, `.gitignore`, `LICENSE`, `docs/` |
| AI-009 | 2026-11-10 | Jhons | OpenCode / DeepSeek | Explicit Simscape DC-motor axis plant | Asked for a plant built from Simscape primitives with the electrical, mechanical, and gear equations visible, plus a verification against closed-form results | `build_axis_plant.m`, `verify_axis_plant.m`, `SYSTEM_DESIGN.md` §7.4–7.5 | Port roles determined experimentally, not assumed; three checks pass (steady state 0.01%, current ceiling exact, rise time 0.2%); the first current-limit design created an algebraic loop and was replaced by a voltage-window formulation derived by hand | `models/build_axis_plant.m`, `models/verify_axis_plant.m`, `docs/SYSTEM_DESIGN.md`, `docs/TEST_PLAN.md` |
| AI-010 | 2026-11-10 | Jhons | OpenCode / DeepSeek | Independent review of the plant and baseline model | Asked for a read-through of `build_axis_plant.m` and `build_solar_tracker_model.m` to find anything the passing tests would not catch | `docs/TEST_PLAN.md` §14, `docs/DEVELOPMENT_LOG.md`, `docs/REQUIREMENTS_CHECKLIST.md` | Three defects found by inspection, not by test: unused `Vbus` (DEF-005), four unused configuration parameters (DEF-006), and an actual control rate of 1 Hz against a documented 100 Hz (DEF-007). None was fixed immediately; each was logged with a concrete resolution so the tests that pass are not mistaken for full coverage | `docs/TEST_PLAN.md` §14, `docs/REQUIREMENTS_CHECKLIST.md` FR-07 and NFR-03 |
| AI-011 | 2026-11-10 | Jhons | OpenCode / DeepSeek | R2026b compatibility check and environment-check fix | Asked to verify that the project runs on MATLAB R2026b as well as R2026a | `tests/check_environment.m`, `models/verify_axis_plant.m`, `docs/TEST_PLAN.md` §2.1 | Ran both entry points on R2026b rather than assuming compatibility; the unit suite and `run_project` give bit-identical results across releases, and the axis plant passes 3/3 on both. Removed two products from the required list that the project does not use, and replaced a Simulink-internal error with an explicit product message. The first `ver()` reading in the session was wrong; the product list was re-read after the MCP restart and the test plan corrected | `tests/check_environment.m`, `models/verify_axis_plant.m`, `docs/TEST_PLAN.md` |
| AI-012 | 2026-11-11 | Jhons | OpenCode / DeepSeek | Single-command test runner | Asked for one entry point that runs every test level and reports pass, fail, or skip without hiding partial installations | `tests/run_all_tests.m`, `run_project.m` (DEF-010), `docs/TEST_PLAN.md` §2, `docs/DEVELOPMENT_LOG.md`, `README.md` | Six stages exercised one by one in MATLAB; the runner exposed a real defect (a second `run_project` call in the same session failed on the dirty-model guard) which was fixed and re-tested; the missing JUnit plugin on the trimmed R2026b installation is treated as a note, not a failure; Code Analyzer clean | `tests/run_all_tests.m`, `run_project.m`, `docs/`, `README.md` |
| AI-013 | 2026-11-11 | Jhons | OpenCode / DeepSeek | Closed-loop tracker model on the Simscape axis plant | Asked to wrap two full PID loops around the explicit axis plants, add the tilt gravity and wind disturbances, and produce a step and tracking validation | `models/build_tracker_plant_model.m`, `models/validate_tracker_plant.m`, `models/solar_tracker_plant.slx`, `project_config.m` (plant gains, `windMeanTorque`), `build_axis_plant.m` (`wDelay`, `VbusLim`), `verify_axis_plant.m` (T4) | Every algebraic-loop and sign error was found by running the model, not by reading it: the cross-network back-EMF path needed a Unit Delay, the tilt gravity path needed to tap the measured angle, and the filtered derivative initially used the wrong numerator (`Kd` instead of `Kd*wf`), which hid a factor-of-20 gain error until the step response overshot by 74 %. Gains were then tuned by sweep, not guessed. 14/14 validation checks and 4/4 plant checks pass; Code Analyzer clean | `models/`, `src/initialization/project_config.m`, `tests/run_all_tests.m`, `docs/`, `README.md` |
| AI-014 | 2026-11-12 | Jhons | OpenCode / DeepSeek | Diagnosing a test failure caused by the host disk, not the model | Asked why the plant validation failed with `MATLAB:badsubscript` on a machine with almost no free disk space | `src/initialization/configure_sdi_preferences.m`, `setup_project.m`, `tests/run_all_tests.m`, `README.md` | The error was traced to the Simulation Data Inspector disabling logging when free disk space runs out, which leaves dataset elements missing. Two separate mistakes were caught by running the code rather than reading it: the first guard used `exist` on a package method, which returns 0 even when the call is valid, so the preferences were silently never applied. Verified with `getAutoArchiveMode`/`getArchiveRunLimit` returning 0/0, then ran the full suite (6/6 stages, 50/50 unit tests) with no low-disk warning. A forced model rebuild afterwards exposed a second, unrelated nuisance: both builders left the saved model open and dirty, so a later close raised `Unable to close the model 'solar_tracker' because it has been changed`. Both builders now close the model after saving; a rebuild plus the axis and plant checks still give 4/4 and 14/14 | `src/initialization/configure_sdi_preferences.m`, `src/initialization/setup_project.m`, `models/build_solar_tracker_model.m`, `models/build_tracker_plant_model.m`, `tests/run_all_tests.m`, `README.md`, `docs/` |
| AI-015 | 2026-11-12 | Jhons | OpenCode / DeepSeek | One command that runs every executable file | Asked for a way to run the whole project, without skipping any file, from a single command | `tests/run_everything.m`, `README.md`, `docs/TEST_PLAN.md` §2, `docs/DEVELOPMENT_LOG.md` | Every call in the driver was exercised in MATLAB before being documented. Two smoke assumptions were wrong and were corrected after running, not by reading: `plane_of_array_irradiance` needs the irradiance struct as a fifth input, and a sun-facing panel does not see the global horizontal irradiance. The finished driver passes 16/16 steps, including the seven-stage suite | `tests/run_everything.m`, `README.md`, `docs/` |
| AI-016 | 2026-11-12 | Jhons | OpenCode / DeepSeek | Shadowing warning from the temporary plant model | Reported a Simulink warning during a manual run: the model name `axis_plant_test` was shadowing another name in the workspace or path | `models/verify_axis_plant.m` (unique model name), `docs/TEST_PLAN.md` (DEF-013) | Reproduced the warning condition deliberately by creating a variable with that exact name, then confirmed the fix by calling the function twice in the same session: no warning, 4/4 checks both times | `models/verify_axis_plant.m`, `docs/` |
| AI-017 | 2026-11-12 | Jhons | OpenCode / DeepSeek | Notebook-style runner | Asked for a way to run the project section by section, like Colab, instead of copying commands into the Command Window | `run_steps.m`, `README.md` | Chose a plain `.m` file with `%%` sections over `.mlx` and `.ipynb`: it stays text, diffs cleanly in git, and needs no extra tooling. Every section was run in MATLAB before being documented; sections 1-10 were executed in one batch session and checked line by line | `run_steps.m`, `README.md` |
| AI-018 | 2026-11-12 | Jhons | OpenCode / DeepSeek | Response to an external static review | Shared a third-party audit of the repository and asked for the findings to be fixed | `run_project.m`, `models/validate_tracker_plant.m`, `src/initialization/project_config.m`, 4 function headers, README, `docs/REQUIREMENTS_CHECKLIST.md`, `docs/TEST_PLAN.md`, `docs/RUN_PROJECT.docx` | Each documentation claim was checked against the code before editing: the settling criterion was tightened to the requirement's 15 s and the plant re-run (14/14 at 7.43 s and 7.18 s); the unused `cfg.paths.data` was confirmed unread before removal; the four missing AI headers were added only to files recorded in this log. Claims that could not be checked (video, clean clone) were left marked pending instead of being declared done | `run_project.m`, `docs/` |
| AI-019 | 2026-11-12 | Jhons | OpenCode / DeepSeek | Restructure the entry point as an orchestrator | Asked to make `run_project` run every stage instead of only the baseline model, as the second review's P1 item | `run_project.m`, `tests/run_all_tests.m`, `tests/run_everything.m`, `run_steps.m`, `README.md` | The stage list, the PASS/FAIL/SKIP table, and the `Profile` and `RebuildModels` options were drafted by the AI. The AI's first version used a `deadband` option that `target_angles` does not accept and a datetime time vector that `timeseries` rejects; both were caught by running the code stage by stage and fixed. The plant, energy, and unit stages reuse existing functions without moving their logic. Verified by a full `run_project` run and a fresh-folder run, both recorded in the development log | `run_project.m`, `docs/DEVELOPMENT_LOG.md` |

| AI-020 | 2026-11-13 | Jhons | OpenCode / DeepSeek | Close the remaining static-review items | Asked to remove the config parameters nothing reads, label the energy results as clear-sky estimates, and record the parameter cleanup in the test documents | `src/initialization/project_config.m`, `src/energy/compare_daily_energy.m`, `src/analysis/compare_tracker_axes.m`, `docs/CAPSTONE_REPORT.md`, `docs/TEST_PLAN.md`, `docs/REQUIREMENTS_CHECKLIST.md`, `docs/VERIFICATION_REPORT.md` | Before deleting `cfg.controller.*.Kd` and `.filterCoefficient` the AI grepped the whole tree: the plant builder reads `controller.plantKd`/`plantFilterCoefficient` into a local struct, and only the baseline, which is a PI, would have used the deleted names. The removal was then proven with a baseline run (pass, RMSE unchanged) and 50/50 unit tests rather than assumed. Figure titles and the report table were labelled clear sky without touching any number. The regenerated figures came from one full `run_project` | Jhons (all stages re-run on R2026b) |
| AI-021 | 2026-12-24 | Jhons | Claude Code | Make the multibody closed loop run cleanly and join the entry point | Asked to make the required repairs in the repository | Replaced the H-bridge chain with an averaged voltage drive, limited it to ±5 V, fed the solar azimuth to the model, added `run_multibody_tracking.m` and a `run_project` stage, updated documents | Simulations run by the assistant on R2026b Update 3; author review pending | `models/solar_tracker_closed_loop.slx`, `src/multibody/run_multibody_tracking.m`, `run_project.m`, `README.md`, `docs/` |
| AI-022 | 2026-12-24 | Jhons | Claude Code | Move the three trackers together in the 3D view | Asked for all three panels to move in the same direction | Tracker2 and Tracker3 follow Tracker1's measured azimuth; step test passes its signal explicitly | Simulation run by the assistant; followers within 1.1 deg of Tracker1; author review pending | `models/solar_tracker_closed_loop.slx`, `src/multibody/run_multibody_tracking.m`, `README.md`, `docs/` |
| AI-023 | 2026-12-24 | Jhons | Claude Code | Remove missing-icon warnings | Asked to save the tidied diagrams and recheck the errors | Removed the mask image commands whose PNG files were not copied from the example (models and library copy); diagram layout tidied by the author | Full `run_project` 12/12 and no warning on opening, run by the assistant; author review pending | `models/solar_tracker_closed_loop.slx`, `models/solar_tracker_multibody.slx`, `models/support/worm_and_gear/WormAndGearConstraintLibrary.slx` |
| AI-024 | 2026-12-24 | Jhons | Claude Code | Rewrite the README and fix a path bug | Asked for a clearer, more attractive README with use case and flow | Rewrote `README.md` with diagrams and model images; recorded the 3D animation; the closed-loop model now adds its support folders in InitFcn | Links and numbers checked by the assistant; author review pending | `README.md`, `docs/images/`, `models/solar_tracker_closed_loop.slx` |
| AI-025 | 2026-12-24 | Jhons | Claude Code | Weather scenarios (FR-11) | Asked to build the cloudy and rainy scenarios | Added the cloud irradiance model, weather days, supervised commands, scenario runner, 6 unit tests and a `run_project` stage; moved the actuator parameters into their own file | `run_project` 13/13, 38/38 scenario checks and 56/56 unit tests, run by the assistant; author review pending | `src/scenarios/`, `src/energy/`, `tests/unit/test_weather_scenarios.m`, `run_project.m` |
| AI-026 | 2026-12-24 | Jhons | Claude Code | Fault simulation (FR-12) | Asked to continue with the motor and sensor fault simulation | Added the fault detector, the fault and protection model and its builder, the scenario runner, 8 unit tests and a `run_project` stage | 38/38 scenario checks and 8/8 new unit tests, run by the assistant; author review pending | `src/controllers/`, `src/scenarios/run_fault_scenarios.m`, `models/build_fault_model.m`, `models/solar_tracker_faults.slx`, `tests/unit/test_fault_detection.m` |
| AI-027 | 2026-12-24 | Jhons | Claude Code | Datasheet motor, multibody tilt control, north reference | Asked to remove three listed limitations: azimuth-only multibody control, uncalibrated north, estimated motor data | Replaced motor values with maxon RE 40 148867 data, lowered plant Ki to 0.2, added PID tilt drive with 500:1 gearbox and gravity feedforward, defined and measured a north reference, updated two tests and the documents | 14/14 run_project stages, 64/64 unit tests, 6/6 run_all_tests and 19/19 multibody checks, run by the assistant; author review pending | `src/initialization/project_config.m`, `models/apply_motor_data.m`, `models/solar_tracker_closed_loop.slx`, `src/multibody/run_multibody_tracking.m` |
| AI-028 | 2026-12-24 | Jhons | Claude Code | Make every model run from the editor before publishing | Asked to push, with the condition that the simulations run from the pushed files | Added an InitFcn to `solar_tracker.slx` and `solar_tracker_faults.slx` (and their builders) so that Run works in a fresh session; restored two tidied diagrams after a model rebuild | Run pressed on all five models in a fresh session, and `run_project` from a clone, run by the assistant; author review pending | `models/`, `docs/AI_USAGE_LOG.md` |
> Add one row per session. Keep prompt summaries short but specific.

---

## 4. Disclosure Statement

Use this statement in the final report and, where relevant, in the README:

> This project used generative AI tools (OpenCode with the DeepSeek model) for code scaffolding, refactoring, debugging, documentation editing, and test suggestions. All AI-assisted output was reviewed, tested, and adapted by the authors, and every session is listed in Section 3 of this log. No simulation result, measurement, or reference in this repository was generated by AI. The authors understand and can reproduce every part of the submitted work.

---

## 5. Review Checklist

Before submission:

- [ ] Every non-trivial AI interaction is logged.
- [ ] Every AI-assisted file has been reviewed by a team member.
- [ ] Every AI-assisted function has a test.
- [ ] The team can explain the complete workflow without the AI chat.
- [ ] The disclosure statement is included in the report.
- [ ] No AI-generated data or results are included.

---

<p align="center">
  <i>Use AI to learn faster, not to skip the learning.</i>
</p>
