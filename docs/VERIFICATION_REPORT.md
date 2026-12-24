# ✅ Verification Report

> **Historical record.** The numbers below were measured before the datasheet motor and the dual-axis multibody drive of 2026-12-24. Current results are in the [README](../README.md#-simulation-results).

## Solar Tracker Control Simulation

This report records what was actually executed, on which machine, and what it
returned. It exists because the repository's results were previously supported
only by committed CSV files: nothing showed that a fresh copy of the tree runs
end to end.

- **Date:** 2026-11-13
- **MATLAB:** R2026b Update 1 (26.2.0.3433840), PCWIN64, Windows 11
- **Products installed:** MATLAB, Simulink, Simscape, Simscape Electrical,
  Control System Toolbox, Simscape Battery
- **Not installed:** Simscape Multibody, Simulink Control Design, Stateflow,
  Simulink Test, Simulink Coverage, Optimization Toolbox, Report Generator
- **Entry point:** `run_project.m` at the repository root

---

## 1. What was run

| # | Run | Where | Command | Wall time | Stages |
|---|---|---|---:|---|
| 1 | Development tree | the repository working folder | `run_project('ShowPlots', false)` | 244.2 s | 11/11 PASS |
| 2 | Fresh copy of the tracked tree | an empty folder outside the repo | `run_project('ShowPlots', false)` | 231.9 s | 11/11 PASS |
| 3 | Quick profile | Development tree | `run_project('Profile', 'quick', ...)` | 90.1 s | 7/7 PASS, 4 SKIP |
| 4 | Every executable file | Development tree | `addpath(genpath('tests')); run_everything` | 16 steps | 16/16 pass, exit 0 |

Run 2 is the reproducibility check. The folder was created with
`tar -cf - -T <(git ls-files)`, so it contains exactly the 60 tracked files and
no `.git`, no `slprj/`, no `*.slxc`, no `results/test-reports/`, and no local
workspace variables. Each run started a new MATLAB process (`-batch`), so no
path or workspace carried over.

---

## 2. Stage table (run 2, fresh copy)

```
[ 1] environment          PASS 2026b all required products found
[ 2] configuration        PASS Malang, 12 parameter groups
[ 3] solar reference      PASS 49 samples, 21-Mar-2026
[ 4] models               PASS committed .slx used unchanged
[ 5] baseline simulation  PASS 24.0 h, azimuth RMSE 0.1866 deg, tilt RMSE 0.0778 deg
[ 6] results              PASS tracking_metrics.csv and tracking_response.png
[ 7] plant verification   PASS 4 of 4 closed-form motor checks
[ 8] plant validation     PASS 14 of 14 checks
[ 9] daily energy         PASS dual-axis net 2.413 kWh, +31.4 % vs fixed
[10] annual energy        PASS dual-axis 3265 kWh/m^2/year
[11] unit suite           PASS 50 of 50 tests
```

Run 1 produced the same eleven rows with the same numbers, at 244.2 s.

Run 4 exercises the internal callers as well: the seven-stage test runner, the
plant validation (14/14), the unit suite (50/50), and the two `run_project`
calls inside them, all of which now pass `'Profile', 'quick'`.

---

## 3. Model files are not modified by a run

`RebuildModels` defaults to `false`, so the tracked models are used as
committed. Checked with `md5sum` before and after both runs:

```
models/solar_tracker.slx: OK
models/solar_tracker_plant.slx: OK
```

The builder scripts (`models/build_*.m`) only run when `'RebuildModels', true`
is passed.

---

## 4. Quick versus full

| Profile | Stages run | Wall time |
|---|---|---:|
| `full` | 11 | 244.2 s |
| `quick` | 7 (daily energy, annual energy, unit suite, results skipped; plant kept) | 90.1 s |

Both profiles run the two plant stages. The difference is the annual sweep and
the unit suite, which together account for roughly 150 s. The quick profile
exists so that a reviewer who only wants the baseline and the plant does not
have to wait for them.

---

## 5. Baseline numbers reproduced

| Metric | Committed CSV | This run |
|---|---:|---:|
| Azimuth RMSE | 0.18664° | 0.1866° |
| Tilt RMSE | 0.077784° | 0.0778° |
| Azimuth max \|error\| | 3.9422° | 3.9422° |
| Tilt max \|error\| | 1.3231° | 1.3231° |
| Dual-axis net energy | 2.4126 kWh | 2.413 kWh |
| Dual-axis annual proxy | 3264.5 kWh/m²/year | 3265 kWh/m²/year |

The daily and annual figures are clear-sky upper bounds, not measured yield.

### 5.1 Re-check after the parameter cleanup

`cfg.controller.*.Kd` and `.filterCoefficient` were deleted from
`project_config.m` on 2026-11-13 because the reduced-order baseline is a PI and
nothing read them; the plant builder takes its derivative terms from
`controller.plantKd` and `controller.plantFilterCoefficient`
(`build_tracker_plant_model.m` lines 179-180). The removal was re-checked the
same day:

| Command | Result |
|---|---|
| `run_project('Profile','quick','IncludePlant',false,'WriteFiles',false)` | 5 stages PASS, 6 skipped; azimuth RMSE 0.1866°, tilt RMSE 0.0778° — unchanged |
| `run_unit_tests` | 50/50 pass |

---

## 6. What this does not prove

- **One release only.** R2026a is not installed on this machine any more, so the
  cross-version comparison in [Test Plan §2.1](TEST_PLAN.md) cannot be repeated
  today. The R2026b column is reproducible; the R2026a column is historical.
- **One machine.** No second Windows installation was used.
- **No hardware.** Every number comes from a model, not from a panel.
- **Snapshot timing.** The fresh copy was taken before a comment-only edit in
  `models/verify_axis_plant.m` (an error message that mentions
  `IncludePlant`). No executable line differs.
- **Not a git clone.** The copy reproduces the tracked file set, not the commit
  history or the `.gitignore` behaviour. A true `git clone` of the pushed
  repository is still the final check, and it needs the commits to be pushed.

---

## 7. Verdict

**REPRODUCIBLE** for the tracked file set on MATLAB R2026b Update 1: a fresh
folder runs the documented command without manual setup, produces every
committed result, reports all stages, and leaves the models untouched.

_Last updated: 2026-11-13_
