# SWAT+ 62.0.0 – CREATE common build

One SWAT+ executable for all CREATE case studies.

- **First commit:** the official SWAT+ rev **62.0.0**, unmodified. It is byte-identical to [swat-model/swatplus](https://github.com/swat-model/swatplus) tag `62.0.0` (commit `de210d6`).
- **Later commits:** the CREATE fixes listed below, one commit per fix.
- **Compiler:** Intel classic `ifort` on Windows, the compiler behind the official `swatplus-…-ifo-win_amd64-Rel.exe` that SWAT+ Editor ships as its default. gfortran is not used.

The exe writes its screen output to the console like the official one, so no `fort.6` file appears and SWATdoctR works without the `fort.6` patch.

To see every change against the official source: `git diff <first commit> HEAD -- src`.

## Versions

| Release | igrow fix: perennial start day | Status |
|---|---|---|
| `v62.0.0-create.4` | same as create.2 | **current release, use this.** create.3 plus fixes 24–27: exco and recall point sources, reservoir area, sediment outflow of reservoirs and wetlands. Results differ from create.3 in models with point sources, reservoirs or wetlands (FIN 1990–1994: outlet flow +1.7%, sediment P −17%), so recheck calibrations. Fix 27 has not been tested on a calibrated model yet. **Check units and coordinates of point sources first:** they had no effect before. |
| `v62.0.0-create.3` | same as create.2 | superseded by create.4. create.2 plus fixes 3–23: nutrient routing between RUs, wetland and routing units, wetland water balance, channel water quality (benthic sources, settling rates), channel aquifer inflow, tillage rock, Manning n floor, tile calibration. Results differ from create.2 (FIN: outlet flow +10%, water balance now closes; Łupawa: dissolved P from channels 90 t/yr lower), so recheck calibrations made with create.2. |
| `v62.0.0-create.2` | 0.15 of the base-0 heat units (same day as annual crops) | superseded by create.3 |
| `v62.0.0-create.1` | end of dormancy (day length) | withdrawn: release and tag deleted on 2026-11-17. If you still have its exe, replace it, and do not calibrate perennials with `days_mat > 0` with it. |

create.1 and create.2 had the same LAI fix, build fix and banner. They differ only in the igrow start day.

**Why create.2.** An A/B test on CREATE_PL (15,136 HRUs, 2000–2005) compared three exes: the original 62.0.0, the end-of-dormancy start and the 0.15 heat-unit start.
- **create.1** removed the HRU-order dependence, but made every `fesc` meadow stunted: PHU at harvest about 10, no regrowth after the first cut, yield −40%.
- **The 0.15 heat-unit start** also removes the order dependence, and gives every meadow the behaviour of the original's normal group: PHU at harvest about 0.5, normal regrowth. The formerly stunted HRUs 3804–5907 now reach 12,000 instead of 1,400 kg/ha max. biomass. `fesc_mgt` keeps its original results.

All CREATE exes print `Revision 62.0.0 - CREATE`. Use `BUILD_INFO.txt` or the release tag to tell them apart.

## Changes to the model source

| # | File | Problem in 62.0.0 | Fix | Upstream |
|---|------|-------------------|-----|----------|
| 1 | `src/pl_dormant.f90` | `rto` is hard-coded to 0 and the `alai_min` floor was removed, so LAI of **every perennial** (evergreens too) drops to exactly 0 at dormancy. | One line after the LAI reduction: `lai = max(lai, min(lai_init, alai_min))`. LAI stays at `lai_min` from `plants.plt`, as in rev 61, and is never raised above its pre-dormancy value. Biomass handling unchanged. (Priya, 2026-11-03.) | [#245](https://github.com/swat-model/swatplus/issues/245) (open) |
| 2 | `src/plant_init.f90` | `igrow` has an initialiser, so it is `SAVE`d between calls. For a `perennial` with `days_mat > 0` it is never set, so `phumat` is summed from the planting day of whatever annual crop was initialised before it. Perennial PHU then depends on HRU order (Łupawa: two meadow groups with ~12× different `phumat`). | Reset `igrow = 0` for every plant, and let `perennial` start heat-unit accumulation on the same day as annual crops: when 0.15 of the year's base-0 heat units are reached. (Problem reported by Mikołaj, 2026-11-16. Start-day rule chosen after an A/B test on CREATE_PL, 2026-11-17; see *Versions*.) | not yet reported |
| 3 | `src/rls_routenut.f90` (new), `src/nut_route_module.f90` (new), `src/hru_control.f90`, `src/time_control.f90` | `command.f90` adds the whole hydrograph of the sending object (orgn, sedp, no3, solp, nh3) to `hin_sur`, `hin_lat`, `hin_til` of the receiving HRU and converts it to kg/ha, but `hru_control` uses only `flo` and `sed`. The nutrients are lost in the receiver (Łupawa: 96% of organic N and sediment-bound P, 76% of dissolved P, 52% of NO3 from RUs go to another RU). | New routine `rls_routenut`, called after the routing calls, before infiltration. Surface runon: NO3+NO2, NH3, dissolved P to layer 1 (`mn%no3`, `mn%nh4`, `mp%lab`); organic N and sediment P to the layer 1 humus/manure/mineral P pools, split in proportion to the receiver's pools, so their export follows `nut_orgn`/`nut_psed`. Lateral flow: dissolved N and P to all layers, weighted by thickness like the water. Tile flow: `tile_fr_surf` to layer 1, the rest to the drain layer. Wetland receivers: lateral flow only (surface and tile already go to the wetland). Temporary mass check table at the end of `diagnostics.out`. In create.3. (Mikołaj and Mamad, 2026-12-11; Priya's diagnosis, 2026-12-01.) | not yet reported |
| 4 | `src/hru_control.f90` | `rls_routesurf` (which adds tile inflow to `ls_overq`) is called only when `hin_sur%flo > 1.e-6`, so tile inflow on a day without surface runon is dropped. | For HRUs that are not wetlands, also call it when only `hin_til%flo > 1.e-6`. Becomes effective with fix 6. In create.3. | not yet reported |
| 5 | `src/hru_control.f90` | For a wetland HRU, run-on `ht1 = hin_sur + tile_fr_surf * hin_til` is added to `wet(j)` in mm, t/ha, kg/ha, but `wet(j)` holds m3, t, kg. The pond gets 1/(10 × area_ha) of its water run-on and 1/area_ha of sediment and nutrients (Łupawa baseline: printed `flo_in` ≈ 0.95 × the expected run-on in mm). | `ht1 = area_ha * ht1`, then `ht1%flo = 10 * ht1%flo`, before adding it to `wet(j)`. `flo_in` etc. in `wetland_*.txt` now show m3 and kg. In create.3. (Mikołaj, 2026-12-11.) | not yet reported |
| 6 | `src/rls_routesurf.f90` | `hin_til%flo` is already mm, but is divided again by `10 * area_ha` before it is added to `ls_overq`, so almost no routed tile water reaches the receiver. | Add `hin_til%flo * tile_fr_surf` to `ls_overq` without the second conversion. In create.3. | not yet reported |
| 7 | `src/rls_routesurf.f90` | `hin_sur%sed` is already t/ha, but is divided again by `area_ha` before the `trancap` check, so routed sediment (passed on into `sedyld` and deposited) is too small by a factor of the receiver's area in ha. | Use `hin_sur%sed` as it is. In create.3. | not yet reported |
| 8 | `src/swr_percmain.f90` | For a wetland HRU, `ht1%flo / (10 × area_ha)` is added to the soil as infiltration, but `ht1` is the run-on that already went into the pond. Small while `ht1` was in mm; with fix 5 the whole run-on also enters the soil and is pushed back into the pond by `swr_satexcess`, doubling the water of every wetland with run-on (FIN test: outlet 654 mm/yr against 268 mm/yr P − ET). | For wetland HRUs the soil gets the pond seepage only (`sepday = inflpcp`). Needed with fix 5. In create.3. | not yet reported |
| 9 | `src/nut_solp.f90` | `ht1%solp` is added to `mp(1)%lab` (HAK/KDW 2022). `ht1` is non-zero only for wetland HRUs, where its P is already in the pond, so it is counted twice; with fix 5 it is in kg, so P grows without limit down chains of wetlands (FIN test: floating overflow in 2016). | Line removed. Routed dissolved P of HRUs without a wetland is added by fix 3. Needed with fix 5. In create.3. | not yet reported |
| 10 | `src/hru_control.f90` | Pond evaporation is already in `es_day` (`et_act` takes it from `esleft`), but is added to `et` and `esoil` again; `water_evap` and `wet_wat_d%evap` are never reset, so old values are reported again. Reporting only, but basin ET is overstated by the wetland evaporation (FIN test: 26 mm/yr). | Report `et = etday`, `esoil = es_day`; reset both at the start of each HRU day. In create.3. | not yet reported |
| 11 | `src/wetland_control.f90` | The pond receives `w%precip`, while the same precipitation also fills the canopy and the snowpack; canopy water then evaporates and the snowmelt of a wetland HRU goes nowhere. Creates water (FIN test: 49 mm/yr on the wetland area, 8.7 mm/yr over the basin; also in create.2). | The pond receives `precip_eff` (rain past the canopy plus snowmelt). In create.3. | not yet reported |
| 12 | `src/sd_channel_control3.f90` | Aquifer flow is added to a channel's time-step inflow with `rto = aqu_inflo / ht1%flo`. A channel without inflow from upstream on that day (headwater channel fed only by its aquifer) divides by zero; the official exe carries on and the channel's flow, storage and loads are NaN for the rest of the run (Łupawa: `cha045` and `cha057` from January 2007, and the basin channel totals). | If `ht1%flo` is 0, spread the aquifer inflow evenly over the time steps. In create.3. | not yet reported |
| 13 | `src/mgt_newtillmix_cswat0.f90`, `src/mgt_newtillmix_cswat1.f90` | Tillage mixing moves soil mass in proportion to layer thickness but weighs rock by fine-earth mass `thick × bd × (1 − rock/100)`, so rock is not conserved; a thin top layer can exceed 100 %, its fine-earth mass turns negative and the value grows with each tillage (Łupawa: HRU 6044 reached −3.8e7 % in January 2017, and `exp(-0.053 × rock)` in `ero_ysed` overflowed). | Mix rock by whole-soil mass, so it stays a weighted average of the mixed layers; limit it to 0–98 % as `soil_phys_init` does. In create.3. | not yet reported |
| 14 | `src/hru_control.f90`, `src/rls_routenut.f90` | The run-on condition was `hin_sur%flo > 1.e-6 .or. (ires == 0 .and. hin_til%flo > 1.e-6)`, so a wetland or paddy HRU dropped tile inflow (water, NO3, dissolved P) on days without surface run-on (Mikołaj, 2026-12-11). | Drop `ires == 0 .and.`; the wetland branch already adds `hin_sur + tile_fr_surf * hin_til`. The mass check counts those days as `to_wetland`. Łupawa: no change, because no wetland there gets tile water without surface run-on (wetland RUs receive only `sur`, `lat` and `tot`; `til` goes to channels only). In create.3. | not yet reported |
| 15 | `src/rls_routenut.f90`, `src/hru_control.f90`, `src/nut_route_module.f90` | `rls_routenut` put all organic N and P of routed sediment into the receiver's top layer, also the part on sediment that `rls_routesurf` lets pass the HRU (`ht2%sed`); `nut_orgn` / `nut_psed` then eroded soil N and P with all of `sedyld`, passing sediment included. | The share on passing sediment is added to `sedorgn`, `sedorgp`, `sedminpa`, `sedminps` and leaves with it; soil N and P are eroded with the HRU's own sediment only. New mass check column `passed_sed`. No effect when `depos` = 0 in `topography.hyd` (FIN and Łupawa setups: all routed sediment settles). Łupawa with `depos` = 1: 86% of routed sediment N and P passes, sediment P on fields 1,400–2,000 mg/kg. In create.3. | not yet reported |
| 16 | `src/ch_watqual4.f90` | The benthic source of dissolved P was added as `yy = rs2 / chd`. `rs2` (`ben_disp` in `nutrients.cha`) is in mg/m²/day, but `solp` is in mg/l, so the term was 1000× too large. Also in create.2 and official 62.0.0. | `yy = rs2 / (1000 · chd)`, as in SWAT2012 `watqual`. Łupawa (2016–2024, Smołdzino `cha084`): channels created 90.5 t/yr of dissolved P, now 0.08 t/yr; outlet dissolved P 110 → 24 t/yr, TP 110 → 24 t/yr (observed TP about 32, PO4-P about 20 t/yr). Flow, sediment and NO3 unchanged. In create.3. | not yet reported |
| 17 | `src/sd_channel_control3.f90` | `ben_area = chw * chl` mixes m and km, so the benthic area was 1000× too small, and with it the benthic NH4 source (`rs3`, `ben_nh3n`) and the sediment oxygen demand (`rk4`, `ben_bod`) in `ch_watqual4`. Also in create.2 and official 62.0.0. | `ben_area = chw * chl * 1000`. Łupawa: see the fixes 17–20 result below. In create.3. | not yet reported |
| 18 | `src/ch_watqual4.f90` | CBOD settling (`rk3`), organic N settling (`rs4`) and organic P settling (`rs5`) are 1/day rates (`channel_data_module`, QUAL2E, SWAT2012 `watqual`), but were divided by flow depth, so settling was 2–10× too fast in channels 0.1–0.5 m deep. | Use the rates as 1/day. Łupawa: see the fixes 17–20 result below. In create.3. | not yet reported |
| 19 | `src/ch_watqual4.f90` | The organic N settling rate `rs4` (1/day) was subtracted from dissolved oxygen as if it were an oxygen demand in mg/l/day. QUAL2E eq. III-28 has no such term; the sediment oxygen demand is already applied through `disoxin`. | Term removed. Łupawa: see the fixes 17–20 result below. In create.3. | not yet reported |
| 20 | `src/sd_hydsed_init.f90` | Every channel Manning n below 0.05 was raised to 0.05 without comment, so lowland channels could not use 0.02–0.05 (Mikołaj). | Floor lowered to 0.02. The sinuosity floor of 1.05 stays, because the bend radius in bank erosion divides by √(sinu − 1). No effect on setups with n ≥ 0.05 (FIN, Łupawa). In create.3. | not yet reported |
| 21 | `src/sd_channel_sediment3.f90` | Bed erosion N and P (`bed_ero%orgn`, `%sedp`, `%solp`) were t × mg/kg without the division by 1000 used for bank erosion, so they were 1000× too large (Mikołaj). They only go to the channel sediment budget output; bed erosion itself is computed but never added to the flow (`ht1 = ht1 + bed_ero` is commented out), so `bed_ero` in the output is not part of the river load. | Divide by 1000. Output only, no effect on results. In create.3. | not yet reported |
| 22 | `src/cal_parm_select.f90` | Calibrating `tile_lag` changed the drain lag but did not recompute the tile flow factor `tile_ttime = 1 − exp(−24 / lag)`, which is set once at start-up (the recompute was only under `tile_dtime`), so `tile_lag` had no effect (Mikołaj). | Recompute `tile_ttime` under `tile_lag`. Only changes runs that calibrate `tile_lag`. In create.3. | not yet reported |
| 23 | `src/cal_parm_select.f90` | Calibrating `tile_latk` wrote the changed lateral conductivity factor into the drain lag (`sdr%lag`), so it overwrote the lag and never changed `sdr%latksat` (used in `swr_drains`). | Write it to `sdr%latksat`. Only changes runs that calibrate `tile_latk`. In create.3. | not yet reported |
| 24 | `src/exco_db_read.f90`, `src/exco_read_om.f90`, `src/exco_module.f90`, `src/main.f90.in` | 62.0.0 changed the layout of `exco.exc` and `exco_om.exc` (id column, second header line) and commented out the assignment of the loads, so exco point sources written by the SWAT+ Editor or SWATprepR were connected but carried zero load (Mikołaj, 2026-12-28). | Upstream fix `cb8d9fb` (2026-10-08) taken over: old layout, loads assigned. Added here: every `exco.exc` row is matched, also when several rows use the same `exco_om.exc` row (upstream leaves the later ones at zero), and unmatched names are listed in `diagnostics.out`. **Files in the 62.0.0 layout have to be converted back.** In create.4. | fixed in main, except the addition |
| 25 | `src/recall_read.f90`, `src/command.f90` | Recall objects: 62.0.0 read only `recall_db.rec`. Without it, e.g. with the usual `recall.rec`, `recall_db` was not allocated and the run stopped on the first day with an access violation (Mikołaj, 2026-12-28). With it, only the first data file was read, `end_yr` was stored for the wrong object, so loads stayed zero, and constant recalls were ignored. | `recall.rec` named in `file.cio` is read again (`rec_typ` 1–4), otherwise `recall_db.rec`. Every data file is read, stored by its year, and years outside the file are zero. Constant recalls take their load from `exco_om.exc`. Missing lists, files or values stop the run with a message. Subdaily recalls, which never worked in 62.0.0, are rejected. In create.4. | partly fixed in main |
| 26 | `src/res_initial.f90` | The exponent of the reservoir area curve used an integer for the difference of the log volumes, which became 0, and the coefficient put the area inside the power. The area at principal volume was `psa^0.9` instead of `psa` (50 ha: 34 ha), which changes evaporation, precipitation and seepage (Mikołaj, 2026-12-23). | Upstream fix `0e9771e` (2026-12-02) taken over. In create.4. | fixed in main |
| 27 | `src/res_sediment.f90` | Sediment outflow of reservoirs and wetlands was computed only when the concentration was above the normal concentration `nsed`. Below it, water left without any sediment (Mikołaj, 2026-12-23). | Outflow sediment is computed at every concentration and limited to the stored sediment. In create.4. | not yet reported |

### Build-only change (no effect on results)

| File | Problem | Fix |
|------|---------|-----|
| `src/actions.f90`, `src/hru_control.f90`, `src/mgt_sched.f90` | Their `external ::` lists name `mgt_newtillmix` and `mgt_newtillmix_cswat3`, routines that no longer exist and are never called. gfortran ignores this; Intel ifort on Windows emits a link reference for each name, so linking fails with `LNK2001: unresolved external symbol MGT_NEWTILLMIX` / `MGT_NEWTILLMIX_CSWAT3`. | Remove the two names from the declaration lists. No executable statement changes. For `hru_control.f90` this is the same change upstream made in 62.0.1. |

### Identification (no effect on results)

| File | Change |
|------|--------|
| `src/main.f90.in` | The start-up banner, on screen and in `simulation.out`, reads `Revision 62.0.0 - CREATE`, so every run shows it was made with the CREATE exe. The reference exe keeps the original banner. |

### Known, not changed

From the `igrow` analysis. Neither is triggered by perennials whose `days_mat` ends before day 365:

1. In the final heat-unit loop of `plant_init`, the northern-hemisphere branch calls `xmon(iday)` without wrapping days above 365. `xmon` then leaves the month unchanged.
2. After the dormancy search loop for `null`/`null1`, `igrow = iday` is used even when the loop ended without finding the end of dormancy.

Found while writing fixes 3–7:

3. **`rls_routeaqu` uses the wrong hydrograph.** It is called when `hin_aqu%flo > 0` but adds `hin_til%flo` and `hin_til%no3` to the bottom layer. `hin_aqu` is never reset or converted to per-area units in `command.f90`, so after the first aquifer inflow it is called every day. Only matters if an aquifer routes to an HRU or RU.
4. **Dissolved P without water into wetlands.** Dissolved P carried in the surface hydrograph on days without surface flow (`tilelabp` is added to the surface P, see `hru_hyds.f90`) is dropped by a wetland receiver, which takes inflow only when water arrives (fix 14). It shows as `not_routed` for `solp` in the mass check (Łupawa: 5,641 kg in 2000–2024, 0.25% of routed dissolved P).
5. **`nut_psed`:** `man(1)%p` is counted twice in the attached P, and the active and stable mineral fractions are swapped.
6. **Sediment P of routed sediment that settles (Łupawa).** With `depos` = 0 in `topography.hyd` (FIN and Łupawa setups), `rls_routesurf` gives a transport capacity of 0, so all routed sediment settles in the receiver. Its N and P go into the 10 mm top layer, but the settled sediment mass is not added to the soil, so in small fields that receive run-on from large areas the top-layer P gets extreme (Łupawa `hru05556` 13,500 mg/kg, `hru12634` 24,000 mg/kg in eroded sediment). Outlet sediment P on Łupawa is 7.5× the baseline with `depos` = 0 and 9× with `depos` = 1 (fix 15 makes field concentrations normal, but sediment into channels is 3.7× higher because fix 7 no longer shrinks passing sediment). create.2 deleted the sediment P of every RU-to-RU transfer (Łupawa: 58 t/yr, about as much as all HRUs deliver in the baseline), so a large increase is expected; whether 7.5–9× is realistic needs observed P loads. Open: the `depos` value for CREATE setups, and whether settled P should be mixed deeper than 10 mm.

7. **Channel inputs from SWATbuildR and the SWAT+ editor (setup, not model code).**
   - `calc_wd` in SWATbuildR `channel_characteristics.R` expects the contributing area in m², but `calculate_contributing_area` returns a number of DEM cells. Channel width and depth, and `area` in `chandeg.con`, are therefore computed for an area `dem_res²` times too small. FIN (10 m DEM): the outlet `cha66` is sized for 43 km² of a 3,672 km² basin (10.1 m wide and 0.67 m deep instead of about 48 m and 1.7 m). Łupawa (5 m DEM): Smołdzino sized for 28 km² instead of 747 km² (Mikołaj). Fixed in the [portable workflow](https://github.com/MR-Eini/SWATplus62-Portable-Workflow) 1.2.0, which accumulates the area along the object connections; older channel inputs have to be rebuilt.
   - `hyd-sed-lte.cha` from editor 2.1.0 and 2.2.0 (also `refdata/Osu_1hru`) keeps the old column names, and rev 62 reads them by position: `erod_fact` → `bank_exp` (not used in rev 62), `cov_fact` → `cov` (bank vegetation, 0–1), `wd_rto` → `sinu`, `eq_slp` → `vcr_coef`, `bed_load` → `bankfull_flo`. The code has no defaults for these (all 0 in `sd_channel_module`). With `vcr_coef` = 0.001 the critical velocity for bank erosion is 1000× lower than with 1, the neutral value (commented line in `sd_channel_sediment3`), so banks erode on every day with flow. `bankfull_flo` multiplies the rating-curve bankfull flow, so 0.5 starts floodplain deposition at half bankfull flow. `sinu` is only used for the bend radius in bank erosion.

8. **`perco` and `cn3_swf` are fixed for tile-drained HRUs.** `topohyd_init` sets `perco` = 0.1 and `cn3_swf` = 0.95 for every HRU with `tiledrain > 0`, whatever `hydrology.hyd` contains, and `cal_parm_select` and soft calibration (`calsoft_hyd*`) skip both parameters for these HRUs. Calibrating `perco` or `cn3_swf` therefore acts only on HRUs without tiles (Mikołaj). Tile-drained share of the area: LTLV 46%, FIN 66%, Łupawa (older setup copy) 14%. For drained HRUs, use the tile parameters, e.g. `tile_dep` and `tile_lag` (fix 22). Not changed, because it is a design choice of the SWAT+ developers.

## Build

[`.github/workflows/build-create-ifort-windows.yml`](.github/workflows/build-create-ifort-windows.yml) runs on every push that changes `src/`, when a release is published, and manually (**Actions → Run workflow**, where you can also pick the ifort version).

**Compiler:** Intel classic ifort **2021.6**, the version the official 62.0.1 `ifo` exe reports in its banner. Release build, static Intel runtime, on the `windows-2022` GitHub runner.

Two exes are built with identical compiler and settings:

| Artifact | Source | Use |
|---|---|---|
| `swatplus-62.0.0-create-ifo-win_amd64` | this repository: 62.0.0 + all CREATE changes | **the common CREATE exe** |
| `swatplus-62.0.0-reference-ifo-win_amd64` | original 62.0.0 + build-only commits (subject starts with `Build fix`) | A/B comparison only |

Each artifact contains:

- the exe
- `BUILD_INFO.txt`: source commit, ifort version, exe SHA-256, list of changes
- `changes-vs-62.0.0.diff`: the full source diff against the official 62.0.0
- `smoke_test_Ames_sub1.log`

**Releases.** Publish a release on GitHub (**Releases → Draft a new release**, tag `v62.0.0-create.N` on `main`). The workflow then builds both variants from that tag and attaches to the release:

- both exes
- one zip per variant with the exe, `BUILD_INFO.txt`, the diff and the smoke log

This gives partners a stable download link without a GitHub login.

A build fails if:

- the compiler is not Intel classic ifort;
- the exe needs Intel runtime DLLs (the official exe is statically linked);
- the exe does not start and write its screen output to the console;
- `fort.6` is written.

**About the smoke test.** The test data shipped with the 62.0.0 source (`refdata/Ames_sub1`, `refdata/Osu_1hru`) does not run to completion with any released 62.0.x exe. The official SWAT+ Editor exes, both `ifo` (Intel) and `gnu`, report `corn not found in plants.plt` and stop with an access violation in `soils_init.f90` line 295 (checked 2026-11-17 with `swatplus-62.0.1-ifo/gnu-win_amd64-Rel.exe`). The CREATE exe stops at the same place, so the smoke test only checks that the exe starts, writes to the console and reads its inputs. The real check is the A/B run below.

The upstream workflows (`build.yml`, `doc.yml`, `test.yml`) were removed in this repository because they build with gfortran. They remain in the first commit.

## Checking the fixes in a real project (A/B run)

Run the `create` and the `reference` exe on copies of the same TxtInOut. Both are built identically, so every difference in output comes from the CREATE model fixes:

- **LAI (1):** in `hru_pw_*` / `basin_pw_*` output, perennial LAI no longer drops to 0.000 in winter; it stays at about `lai_min`.
- **igrow (2):** only matters for perennials with `days_mat > 0`. With `fesc` `days_mat` 100–130, `phuplant` in `mgt_out` is about equal for HRU 3804 and HRU 7539 (Łupawa). With `days_mat = 0` everywhere, fix 2 changes nothing.
- **Nutrient routing (3, 4):** compare with the `v62.0.0-create.2` exe, so only fixes 3 and 4 differ. At the end of `diagnostics.out` the mass check table should show `not_routed` near 0 for every component (only wetland receivers without surface runon can leave a rest). Water and sediment in `basin_wb` and `channel_sd` should be nearly unchanged; N and P loads in channels should rise; no soil pool should become negative. Then re-check crop yields and the N balance.
  First result (FIN_CREATE, 10,397 RUs, 1990–2025, fixes 3–4 only, 2026-12-11): `not_routed` ≈ 0 for orgn, sedp, no3; 1% of solp (Known item 4). Water and sediment unchanged; at the outlet NO3 +3.9%, sediment P +5.2%, organic N +0.4%, dissolved P +0.1%; denitrification +6.9%, yield +0.2%.
- **Point sources and reservoirs (24–27):** results of the ifort build of commit `0ae0f7e` (GitHub run 52842450055) against create.3, 2026-12-30.
  - Point sources, 314-HRU example, 2005–2008. With three exco objects, two of them sharing one load row, the NH3 added to the receiving channels equals the input in every year (e.g. 2,555 kg/yr); create.3 adds 0. Daily, monthly, yearly and constant recalls give the expected loads from `recall.rec` and identical results from `recall_db.rec`, including a file that starts a year late and one that ends a year early; create.3 stops with severe (157) in both cases.
  - FIN_CREATE, 10,397 RUs, 1990–1994: both builds run to the end without NaN. Area of the 433 reservoirs: 9,363 ha with create.3, 15,179 ha now, `psa` 14,583 ha. Reservoirs with outflow but no sediment outflow: 286 → 0; wetlands: 780 → 144. Outlet flow +1.7%, NO3 +0.6%, dissolved P +1.8%, sediment −2%, sediment P −17%, organic N −16%; land phase water balance unchanged. The change includes three exco objects whose loads were zero before.
  - **Check the point source inputs before switching:** wrong units or coordinates had no effect as long as the loads were zero. Exco and recall sediment is in t/day, nutrients in kg/day, flow in m3/day.
- **Unit and wetland fixes (5–11):** change water and sediment. Fixes 8 and 9 must go with fix 5: fix 5 alone doubles wetland water and makes P grow without limit. Check the basin water balance: precip − ET − aquifer deep seepage + reservoir and channel (precip − evap − seep) − change of soil, snow, wetland, aquifer, channel and reservoir storage = outlet flow. With create.2 and builds before fix 10, take `wet_evap` off the basin `et` first (fix 10).
  Result (FIN_CREATE, 1990–2025, fixes 3–11 against create.2, 2026-12-11): runs to the end. Water balance 1992–2025: create.2 loses 26.1 mm/yr (routed water dropped by the unit errors of fixes 5–6, hidden by the 8.7 mm/yr created by fix 11's error and the doubled ET of fix 10); fixes 3–9 create 6.7 mm/yr (fix 11's error alone); fixes 3–11 close to −0.7 mm/yr. Wetland HRUs close to 1 mm/yr on their area (1990–1992). Outlet against create.2: flow +9.8% (295 against 269 mm/yr), NO3 +7.2%, dissolved P +11%, sediment P +19%, organic N +1.8%, sediment −0.5%. Basin: reported ET −26 mm/yr (fix 10; actual ET unchanged), wetland outflow 130 against 74 mm, denitrification +7%, yield +0.1%, N uptake −0.8%. **Models calibrated with create.2 lose about 10% of flow in wetland-rich catchments; recheck the flow calibration.**
  Result (Łupawa, 15,136 RUs, 2000–2024, fixes 3–13 against create.2 + fixes 12–13, 2026-12-11; setup from `SWATplus62-Portable-Workflow_FAST` with `order` in `hyd-sed-lte.cha` set to 1, see below): create.2 alone stops in January 2007 (fix 12) and January 2017 (fix 13). Both builds run to the end without NaN. Water balance 2002–2025 (counting aquifer revap as a loss and the aquifer area of 93,010 ha): baseline loses 6.3 mm/yr, fixes 3–13 lose 3.8 mm/yr (not explained yet, in both builds). Mass check: not routed ≈ 0 for orgn, sedp, no3, 0.25% of solp. Outlet against baseline: flow +0.9%, NO3 +11%, dissolved P +2%, organic N −1%, sediment +0.1%, **sediment P 7.5×** (see Known item 6); denitrification +7%, yield +0.7%, N stress −7%.
  Absolute loads at Smołdzino (`cha084`, above the lake; observed TP about 32, PO4-P about 20, particulate P at most about 12, suspended sediment about 2,500 t/yr, monthly samples), mean 2016–2024 in t/yr: create.2 + fixes 12–13: sediment 15.5, sediment P 0.04, dissolved P 108; fixes 3–15 with `depos` 0: 15.3, 0.10, 110; fixes 3–15 with `depos` 1: 15.5, 0.20, 101; **fixes 3–16 with `depos` 0: 15.3, 0.10, 24.3 (TP 24.4)**. So the sediment P increase of Known item 6 is small in absolute terms; sediment at the outlet is about 160× below the observed load, because the channels deposit almost all of the about 1,700 t/yr the fields deliver.

  Fixes 17–20 together on Łupawa (2000–2024, `depos` 0, against fixes 3–16): the run completes, no NaN, and flow, sediment, NO3 and dissolved P at Smołdzino are unchanged (dissolved P 24.34 → 24.39 t/yr). Organic N leaving all channels rises from 63% to 69% of what enters them and sediment P from 63% to 67% (fix 18); NH3 at Smołdzino 0.003 → 0.005 t/yr (fix 17); dissolved oxygen unchanged. The effects are small here because the channels carry very little organic matter (organic N at Smołdzino 0.03 t/yr), a consequence of the channel sediment problem in Known item 7. Fix 20 has no effect in FIN and Łupawa, where every channel has n = 0.05. Exe: GitHub run 49168343891, commit `df8ad73`, SHA-256 `616fce1e…`.
  The Łupawa `hyd-sed-lte.cha` of that setup has `null` in `order`; rev 62 reads it as an integer, ignores the read error and leaves width, depth and all following channel parameters at 0 (fixed in the newer workflow version). Its RU routing also concentrates large areas onto small fields (`hru06470`, 1.33 ha: about 52,000 mm/yr of run-on and 500–4,000 t/ha/yr of erosion in every build).

## Adding a fix

1. Change the file in `src/` and commit it alone. In the message, describe the problem and the fix, and link the upstream issue if there is one.
   - A change that is only needed to compile and does not change results gets a commit subject starting with **`Build fix`**. The reference exe includes it.
2. Add a row to the tables above.
3. Push. The workflow rebuilds. When the case studies should switch to it, publish a release `v62.0.0-create.N`.
