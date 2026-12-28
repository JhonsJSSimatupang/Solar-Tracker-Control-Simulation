# What This Project Contributes

| Contribution | Evidence |
|---|---|
| Net energy: captured PV energy minus actuator energy | `src/energy/` |
| Motor and gear axis plant built from Simscape primitives, checked against closed-form results | `models/verify_axis_plant.m` |
| Bounded optical (LDR) trim on top of astronomical tracking, with fallback | `src/controllers/hybrid_ldr_trim.m` |
| Wind stow, cloud hold and fault-safe modes | `src/controllers/tracker_mode_logic.m` |
| Seven operating and fault scenarios | `src/analysis/run_operating_scenarios.m` |
| Robustness to +/-10 % plant variation, encoder noise and a wind gust | `models/validate_robustness_and_effort.m` |
| 3D visualisation of the tracker, motors and worm gearboxes | `src/analysis/animate_motor_gearbox_3d.m` |

## Boundaries

- These combine established methods; no new algorithm is claimed.
- This version does not use the Simscape Multibody worm and gear example that the project brief names as its foundation. The main folder of the repository implements that part.
- LDR behaviour and weather are synthetic; no hardware was built.
- The 3D animations are visualisations, not multibody physics simulations.
