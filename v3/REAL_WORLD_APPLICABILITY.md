# Real-World Applicability

One 1.6 m2 panel (18 % efficiency) in Malang, tracker compared with a fixed panel at 8 degrees tilt. Actuator energy is subtracted.

## Energy gain through the year

| Day (clear sky) | Net gain |
|---|---:|
| 21 March | +31.4 % |
| 21 June | +37.9 % |
| 21 December | +44.9 % |

The March figure used in the headline results is the lowest of these three days.

| Full year, every day clear | Value |
|---|---:|
| Extra net energy | about 235 kWh |
| Gain over fixed | about 37 % |
| Value at Rp1,444.70/kWh | about Rp339,000 per year, Rp3.4 million over 10 years |

Reproduce with:

```matlab
addpath(genpath('src'));
estimate_annual_value
```

Tariff: PLN household, 1,300-2,200 VA ([October 2026 list](https://www.metrotvnews.com/read/KYVC0xdL-rincian-lengkap-tarif-listrik-periode-26-31-oktober-2026)). Real weather in Malang includes cloud and rain, so actual values will be lower. Discounting and maintenance are not included.

## How the value could grow

The tracker works technically; the limit is that one small panel produces little extra energy. These options are not yet simulated.

| Option | Estimated yearly value (clear sky) | Condition |
|---|---:|---|
| One drive moves 4 panels | about Rp1.4 million | Structure, wind load, motors and gears must be resized; tracker energy rises |
| 22 % panel instead of 18 % | about Rp400,000 | A fixed panel also benefits from a better module |
| Use where grid power is costly or unavailable | Depends on local energy cost | Needs a site study |
| Self-locking gear or brake to stop night holding | at most about Rp20,000 more | Lower gear efficiency must be checked |

The 4-panel and 22 % rows are simple proportional scaling.

## Conclusion

For a single panel on the household tariff, the economic benefit is modest. The tracker is more promising when one drive serves several panels, space is limited, or energy is expensive. The next steps are to size a multi-panel drive, obtain component prices and use measured irradiance.
