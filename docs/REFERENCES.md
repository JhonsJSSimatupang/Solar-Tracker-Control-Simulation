# 📚 References

## Solar Tracker Control Simulation

This document collects the references used throughout the project.

---

## Project and Program

- [Milestone 1 — Official Project Research](archive/MILESTONE_1_PROJECT_RESEARCH.md) (local summary of the official brief, requirements, and unknowns)
- [MATLAB and Simulink Challenge Project Hub](https://github.com/mathworks/MATLAB-Simulink-Challenge-Project-Hub)
- [Solar Tracker Control Simulation — Project 249](https://github.com/mathworks/MATLAB-Simulink-Challenge-Project-Hub/tree/main/projects/Solar%20Tracker%20Control%20Simulation)
- [MathWorks Excellence in Innovation](https://www.mathworks.com/academia/student-challenge/mathworks-excellence-in-innovation-signup.html?tfa_1=Solar+Tracker+Control+Simulation&tfa_2=249)

## MATLAB and Simulink Documentation

- [Using the Worm and Gear Constraint Block — Solar Tracker](https://www.mathworks.com/help/sm/ug/using-the-worm-and-gear-constraint-block-solar-tracker.html)
- [Simscape Multibody Documentation](https://www.mathworks.com/help/sm/)
- [Simscape Electrical Documentation](https://www.mathworks.com/help/sps/)
- [Control System Toolbox Documentation](https://www.mathworks.com/help/control/)
- [PV Array Block](https://www.mathworks.com/help/sps/powersys/ref/pvarray.html)

## Solar Position and Irradiance

- National Renewable Energy Laboratory (NREL). *Solar Position Algorithm for Solar Radiation Applications*. [PDF](https://www.nrel.gov/docs/fy08osti/34302.pdf)
- National Renewable Energy Laboratory (NREL). *Rotation Angle for the Optimum Tracking of One-Axis Trackers*. [PDF](https://www.nrel.gov/docs/fy13osti/58891.pdf)
- [NREL Solar Position Algorithm (SPA)](https://midcdmz.nrel.gov/spa/)
- [NOAA Solar Position Calculator](https://gml.noaa.gov/grad/solcalc/azel.html)
- J. Meeus. *Astronomical Algorithms*, 2nd ed., Willmann-Bell, 1998. Basis of the NOAA Solar Calculator equations used in `solar_position.m`.
- A. B. Meinel and M. P. Meinel. *Applied Solar Energy: An Introduction*, Addison-Wesley, 1976. Clear-sky direct-beam transmission used in `clear_sky_irradiance.m`.
- J. A. Duffie and W. A. Beckman. *Solar Engineering of Thermal Processes*, 4th ed., Wiley, 2013. Isotropic sky and ground-reflected terms used in `plane_of_array_irradiance.m`.

## Suggested Reading

- S. K. Jha, S. Roy, V. K. Singh, and D. P. Mishra, "Sun's Position Tracking by Solar Angles Using MATLAB," 2020 International Conference on Renewable Energy Integration into Smart Grids.
- Sharma and Vaidya, "Design of PID controller for sun tracker system using QRAWCP approach."

## Datasets and Tools

- [NASA POWER](https://power.larc.nasa.gov/) — solar irradiance and meteorological data.
- [BMKG](https://www.bmkg.go.id/) — Indonesian meteorological data.
- [PVLIB MATLAB](https://github.com/pvlib/pvlib-matlab) — photovoltaic modeling and solar position utilities.

---

> Add new references in the appropriate section and keep the citation style consistent.

## Motor data

- maxon, *RE 40 Ø40 mm, graphite brushes, 150 Watt*, part number 148867, [product data](https://www.maxongroup.com/maxon/view/product/148867), read 2026-12-24. Marked by maxon as not recommended for new designs. Used in `src/initialization/project_config.m`.

## Cloud model

- F. Kasten and G. Czeplak, "Solar and terrestrial radiation dependent on the amount and type of cloud", *Solar Energy* 24 (1980), 177-189. Used in `src/energy/cloudy_sky_irradiance.m`.
