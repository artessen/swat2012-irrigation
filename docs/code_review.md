# Code review: revised irrigation process in SWAT2012

Review of the 2015-2017 code (second commit of this repository), carried out in December 2026 with an AI coding assistant (Claude) and checked by the author. Findings come from reading the code; I1 and I3 were also confirmed with model runs (see the README).

## Status in this repository

| Item | Status |
|---|---|
| I1 scheduled reach/reservoir irrigation never applied | fixed, confirmed by test (0 vs 6398 events) |
| I2 auto-irrigation masks scheduled irrigation | fixed |
| I3 aquifer withdrawal mass balance | fixed, confirmed by test (delivered/removed 1.66 before, 1.00 after) |
| I4 pothole double counting and units | fixed |
| I5 sub-daily diversion | fixed |
| I6 reach sediment scaling | fixed; other reach constituents documented |
| I7 efficiency in percent | fixed |
| I8 to I11 | documented, not changed |
| gfortran crash in `std3.f` format (found while testing) | fixed |

## 1. What was reviewed

Files changed relative to stock rev 664: `irrigation.f` (new), `irr_source.f` (new), `irrigate.f` (rewritten), `allocate_parms.f`, `main.f`, `modparm.f`, `readfile.f`, `header.f`, `headout.f`, `route.f`, `routres.f`, `sched_mgt.f`, `subbasin.f`, `rewind_init.f`, `zero0.f`, plus portability fixes for gfortran in `bmp_ri_pond.f`, `bmp_sed_pond.f`, `carbon_zhang2.f90`, `grow.f`, `pminrl2.f`, `readsub.f`, `soil_chem.f`, `tran.f`, `std3.f`, and variable initialisation in `zeroini.f`. The stock routines `autoirr.f`, `irr_rch.f`, `irr_res.f` and `irrsub.f` are still compiled but no longer called.

## 2. Findings

The rewrite merges `autoirr`, `irr_rch`, `irr_res` and `irrsub` into `irrigation.f` (dispatch) and `irr_source.f` (source accounting), and redefines `irrigate.f` so that the withdrawal $V$ is split into $a_{ird} = \eta V$ applied to the soil, $q_{ird} = s V$ to surface runoff, and $l_{ird} = V - a_{ird} - q_{ird}$ to the shallow aquifer. This closes the stock mass-balance gap (stock withdraws $a_{ird}/\eta$ and lets the excess vanish, and never withdraws the runoff share). The concept is correct. The implementation, however, has dispatch regressions that are more serious than the problem it fixes.

**I1. Scheduled irrigation from a reach or reservoir is never applied (critical, regression).** `sched_mgt.f` sets `irr_flag = 1` and calls `irrigation(1, ...)` only when `irr_sc > 2`. For sources 1 and 2 the only calls are in `route.f` and `routres.f`, and both pass type 2 (auto). `irrigation.f` returns when the type does not match, so a scheduled reach or reservoir irrigation is silently dropped, and `irr_flag` stays at 1 for the rest of the run. Stock `irr_rch.f` and `irr_res.f` handled `irr_flag`. Fix: in `route.f` and `routres.f`, call `irrigation(1, src, k)` as well as `irrigation(2, src, k)`.

**I2. Auto-irrigation masks scheduled irrigation (high, regression).** In `irrigation.f`, `flag` is set to 1 for scheduled and then overwritten by 2 when `irra_flag = 1`. Any HRU with an auto-irrigation operation therefore never executes a scheduled event, which then stays pending indefinitely. Fix: test the two flags independently against the requested type rather than deriving a single `flag`.

**I3. Aquifer withdrawal is not mass-conserving (high, regression).** An earlier rev 637 version removed `vmm` (mm over the irrigated HRU) from every HRU in the source subbasin, i.e. the volume removed was multiplied by $A_{sub}/A_j$. The rev 664 code converts to a uniform depth over the subbasin, which is correct only when every HRU has enough storage. When one HRU runs dry, its shortfall is neither redistributed nor deducted from `vmm`, so the field receives water the aquifer never lost. The local `vol` is also reduced inside the loop, so later HRUs are under-charged. Stock code distributes pro rata to storage, which cannot overdraw any HRU because `vmm` is already capped by total storage. Fix: restore the pro-rata rule $\Delta S_k = V \cdot S_k A_k / \sum_i S_i A_i$ and set `vmm` to the volume actually removed divided by the irrigated area.

**I4. Pothole HRUs: double counting and a unit error (medium, regression).** `irr_source.f` adds `aird / (10 * potsa)` to `pot_vol` and also leaves `aird` set, so `percmain.f` adds the same water to the soil. `aird` is in mm over the HRU, while the stock expression divides a volume in m³ by `10 * potsa` to obtain mm over the pothole. Fix: `pot_vol += aird * hru_ha * 10 / (10 * potsa)` and then `aird = 0` for pothole HRUs, as stock `irrsub.f` did.

**I5. Sub-daily routing subtracts the daily diversion from every time step (medium, regression).** For `ievent > 0`, `hrtwtr(ii) = hrtwtr(ii) - xx` is applied to each of the `nstep` steps, so the hydrograph loses `nstep` times the diverted volume (clipped at zero). Stock code used `hrtwtr(ii) - vol * hrtwtr(ii) / rtwtr`. Fix: restore the proportional form using `rtwtr` before diversion.

**I6. Reach constituents after diversion (medium, inherited).** Sediment is rescaled by `rtwtr / wtrin` with `wtrin = rtwtr + rchstor` taken before diversion. Because the divisor includes storage, sediment outflow is reduced even when the whole diversion comes from storage and `rtwtr` is unchanged. Nutrients, pesticides and bacteria are not rescaled at all, so their mass stays in a smaller water volume. Fix: scale by outflow after over outflow before, and apply the same scaling (or a consistent removal from storage) to all dissolved and particulate constituents.

**I7. Efficiency input range (medium, inherited, now consequential).** The SWAT 2012 I/O documentation gives `IRR_EFF` as 0 to 100, but `sched_mgt.f` maps any value above 1 to 0 and then to 1. With the new code the efficiency actually controls the water balance, so a user who follows the documentation and enters 75 silently gets 100 %. Fix: divide by 100 when the value exceeds 1 and write a warning.

**I8. Fate of the efficiency loss (design choice to document or extend).** `lird` is added immediately to `shallst` of the irrigated HRU. This bypasses the vadose-zone delay (`gw_delay`) and the recharge partition to the deep aquifer, ignores evaporation and drift losses, and when the source is the shallow aquifer of the same subbasin it returns most of the loss to the source on the same day. Suggested extension: route `lird` through the recharge store (same path as `sepbtm`), and add an optional evaporative fraction that leaves the system as ET.

**I9. Change of meaning of existing outputs (low).** `irramt` and `irr_mx` now cap the gross withdrawal rather than the net application, so a 25 mm scheduled event delivers $25\eta$ mm to the soil. Column IRR in `output.hru` (`hrumono(22)`) now reports gross withdrawal (`tird`), while `output.std` still reports `aird`. Calibrated stock projects will therefore behave differently even at $\eta = 1$ when `irr_asq > 0`. Document this, and consider separate gross, applied, runoff and loss columns in `output.hru`.

**I10. Auto-irrigation ignores the deficit (low, inherited).** The applied amount is capped by `sol_sumfc` and `irr_mx` but not by `sol_sumfc - sol_sw`, so excess water percolates on every trigger. A simple improvement is gross $= \min(\text{irr\_mx}, (\text{sol\_sumfc} - \text{sol\_sw})/\eta)$.

**I11. Housekeeping (low).** `route.f` and `routres.f` loop over all HRUs for every reach or reservoir command (cost grows as HRUs times reaches); a per-source HRU list built once would remove this. `output.irr` (unit 33) is written on every event regardless of a print flag. Dead stock routines remain in the build. `irr_source.f` uses tab characters in fixed-form source, which gfortran tolerates but other compilers may not.

**A note on the original issue notes (2015).** Dividing by efficiency is not wrong in itself, because gross withdrawal = net requirement / efficiency is the standard definition. The stock defects are that the difference disappears from the system, that the runoff share is never withdrawn, and that the efficiency is applied after the amount has been fixed. The thesis framing (mass conservation) is the correct one, and the repository text should use it rather than "should be multiplied".

## 3. Status upstream

**SWAT2012** (latest release rev 695, 2025-02-12, still maintained with bug fixes; source checked at rev 693 on `swat-model/swat2012`, revision notes read for rev 638 to 695). Neither modification is present in the form developed here. The irrigation routines are the stock ones, with the stock mass-balance issues. Rev 685 added a minimum number of days between auto-irrigation events and a later revision fixed an unspecified "auto irrigation problem" in `autoirr.f`; both postdate rev 664 and are therefore absent from the modified code, whose `irrigation.f` replaces `autoirr.f`. An additional stock bug is visible at rev 693: in `autoirr.f` the shallow-aquifer branch divides by `irr_eff(j)` (irrigated HRU) while the deep-aquifer branch divides by `irr_eff(k)` (the source HRU in the loop), so deep-aquifer withdrawals use the wrong efficiency.

**SWAT+** (`swat-model/swatplus`, branch `main`, checked 2026-12-09). Irrigation is a different architecture (`irr.ops` with `eff` and `surq`, decision-table actions, and the water-allocation module), but several of the same concerns persist in a new form: the in-field efficiency loss is not routed anywhere, the runoff share is computed differently by `irrm`, `irrigate` and `irr_demand`, the aquifer withdrawal in `wallo_withdraw.f90` computes the delivered flow from the already reduced storage (delivering $r(1-r)S$ while removing $rS$), and pipe conveyance losses in `wallo_transfer.f90` are removed but never added anywhere. Drafts are in [upstream_issues_swatplus.md](upstream_issues_swatplus.md). They come from reading the source only and should be confirmed with a test case before filing.

## 4. Possible developments

- Time-varying irrigation efficiency read from a file (the adaptive scenario of the thesis currently emulates this through management inputs).
- Route `lird` through the recharge store, with an optional evaporative fraction (I8).
- Deficit-based auto-irrigation amount (I10).
- Separate gross, applied, runoff and loss irrigation columns in `output.hru`, `output.sub` and `output.std` (I9).
- Port the minimum interval between auto-irrigation events added in SWAT2012 rev 685.
- A minimal regression test: a one-HRU project per irrigation source and schedule type, checking that withdrawal equals applied plus runoff plus loss to machine precision.
