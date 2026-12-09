# SWAT2012 with a mass-conserving irrigation process

Modified source code of the Soil and Water Assessment Tool, SWAT2012 revision 664. The stock irrigation routines (`autoirr`, `irr_rch`, `irr_res`, `irrsub`) are replaced by a single dispatch (`irrigation.f`) and source-accounting routine (`irr_source.f`). The volume withdrawn from the source is split into water applied to the soil, irrigation runoff and an efficiency loss that recharges the shallow aquifer, so that what leaves the source equals what reaches the land phase. In stock SWAT2012 the source loses the applied amount divided by the efficiency, the difference disappears from the system, and the runoff share is never withdrawn.

The development was made for the PhD thesis *Climate change and watershed planning: understanding the related impacts and risks* (Hrast Essenfelder, Ca' Foscari University of Venice) and used, together with a time-varying CO2 fertilisation effect ([swat2012-co2](https://github.com/artessen/swat2012-co2)) and an artificial-neural-network coupling not included here, in Essenfelder et al. (2018), *Earth's Future*, [doi:10.1029/2018EF000826](https://doi.org/10.1029/2018EF000826).

This is not an official SWAT release and is not endorsed by the SWAT development team.

## History

| Commit | Content |
|---|---|
| Import stock SWAT2012 rev 664 source | unmodified base |
| Add revised irrigation process (2015-2017) | the code as developed for the thesis |
| Build with current gfortran | `build.sh`, and a format fix in `std3.f` without which gfortran 13 builds crash at the first annual summary |
| Fix irrigation dispatch | scheduled irrigation from a reach or reservoir was never applied, and an active auto-irrigation operation masked scheduled events |
| Fix mass balance of irrigation withdrawals | aquifer withdrawals pro rata to storage, pothole double counting, sub-daily diversion, reach sediment scaling |
| Interpret irrigation efficiency inputs above 1 as percent | `IRR_EFF` is documented as 0-100 but values above 1 were silently set to 100 % |

The code review, including issues that are documented but not changed, is in [docs/code_review.md](docs/code_review.md).

## Irrigation

For each irrigation event the volume withdrawn from the source $V$ (depth `tird` over the HRU) is split as

$$a_{ird} = \eta\,V,\qquad q_{ird} = s\,V,\qquad l_{ird} = V - a_{ird} - q_{ird},$$

where $\eta$ is the irrigation efficiency (`IRR_EFF` for auto-irrigation, `IRR_EFM` for scheduled irrigation) and $s$ the runoff ratio (`IRR_ASQ`, `IRR_SQ`). $a_{ird}$ enters the soil, $q_{ird}$ is added to surface runoff and $l_{ird}$ is added to the shallow aquifer of the irrigated HRU. If $\eta + s > 1$, $l_{ird} = 0$ and the runoff takes the remainder.

Points to note when moving a calibrated stock project to this version:

- `IRR_AMT` and `IRR_MX` now cap the gross withdrawal, so a 25 mm event delivers $25\eta$ mm to the soil. In stock SWAT they capped the net application and the source lost $a_{ird}/\eta$.
- Column `IRR` of `output.hru` reports the gross withdrawal (`tird`). `output.std` reports the applied amount (`aird`).
- Efficiencies may be given as fractions (0-1) or percent (1-100).
- Every event is written to `output.irr` (withdrawn, applied, runoff and loss depths, source, efficiency, runoff ratio and the source storage after withdrawal).

## Build

Requires gfortran (tested with 13.3 on Ubuntu).

```bash
./build.sh            # build/swat_irr
```

```bash
./build.sh debug      # build/swat_irr_debug, with bounds checking and FPE traps
```

## Testing done

All runs used an 11-year, 476-HRU project from the thesis work with auto-irrigation from reaches (input data not included). Each test compares the 2017 code (with only the `std3.f` build fix) against the current code; tests were run on a build that also contained the CO2 modification, and the irrigation-only build was checked to give identical reach output to it when CO2 comes from the `.sub` files.

- Original project: `output.rch` identical between the two versions, so the fixes do not change results for this configuration.
- All auto-irrigation operations converted to scheduled irrigation from the reach: 0 irrigation events in the 2017 code, 6398 in the current code. Withdrawn equals applied plus runoff plus loss to a relative error of 1.8e-6.
- Auto-irrigation from a deep aquifer with an initial storage of 20 mm (forced depletion), with instrumentation outside the repository: the 2017 code delivered 1.66 times the volume it removed from the aquifer, the current code delivers exactly the volume removed.

There is no automated test suite yet.

## Known limitations

These are documented in [docs/code_review.md](docs/code_review.md) and not changed here, because they are design decisions rather than defects:

- The efficiency loss reaches the shallow aquifer on the same day, bypassing the recharge delay, and no part of it is lost to evaporation or drift.
- Auto-irrigation applies the maximum amount regardless of the actual soil-water deficit (stock behaviour).
- Nutrients, pesticides and bacteria in a reach are not reduced with the diverted water (stock behaviour).
- The stock irrigation routines are still compiled but no longer called.

## Relation to current SWAT versions

SWAT2012 is maintained with bug fixes only (latest rev 695, February 2025); its irrigation routines are still the stock ones. Rev 685 and later changed `autoirr.f` (minimum days between auto-irrigation events), which this rev 664 based code does not include. [SWAT+](https://github.com/swat-model/swatplus) uses a different irrigation architecture, but several of the same mass-balance concerns apply to it; draft issue texts are in [docs/upstream_issues_swatplus.md](docs/upstream_issues_swatplus.md).

## Citation

If you use this code, please cite the article and this repository (see [CITATION.cff](CITATION.cff)):

Essenfelder, A. H., Pérez-Blanco, C. D., Mayer, A. S. (2018). Rationalizing systems analysis for the evaluation of adaptation strategies in complex human-water systems. *Earth's Future*, 6(9), 1181-1206. https://doi.org/10.1029/2018EF000826

## Licence

The base code is SWAT2012 revision 664, developed by the USDA Agricultural Research Service and Texas A&M AgriLife Research and distributed with its source code at [swat.tamu.edu](https://swat.tamu.edu/software/swat/). It is published there without an explicit licence, and its terms are those set by its developers. The GNU Lesser General Public License applies only to the modifications. The modifications in this repository are © 2015-2026 Arthur Hrast Essenfelder and are released under the GNU Lesser General Public License, version 2.1 or (at your option) any later version, the licence used by SWAT+. See [LICENSE](LICENSE).
