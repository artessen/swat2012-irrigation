# Draft issues for SWAT+ (swat-model/swatplus)

Drafts only, not filed. They were written from reading the `main` branch on 2026-12-09 and have not been reproduced with a SWAT+ run. Before filing: confirm each one with a small test case, check the open and closed issues for duplicates, and quote the commit hash you tested.

## 1. Aquifer withdrawal delivers less water than it removes

**File:** `src/wallo_withdraw.f90`, aquifer source (`case ("aqu")`)

```fortran
aqu_d(j)%stor = (1. - rto) * aqu_d(j)%stor
aqu_d(j)%no3_st = (1. - rto) * aqu_d(j)%no3_st
aqu_d(j)%minp = (1. - rto) * aqu_d(j)%minp
outflo_om%flo = rto * aqu_d(j)%stor * 10. * aqu_prm(j)%area_ha
outflo_om%no3 = rto * aqu_d(j)%no3_st * aqu_prm(j)%area_ha
outflo_om%solp = rto * aqu_d(j)%minp * aqu_prm(j)%area_ha
```

Storage is reduced before the outflow is computed from it, so the object receives $r(1-r)S$ while the aquifer loses $rS$. The missing $r^2 S$ (and the matching NO3 and mineral P) leaves the system. The reservoir branch above computes the outflow first and does not have this problem.

**Suggested fix:** compute `outflo_om` before updating `aqu_d(j)%stor`, `no3_st` and `minp`.

## 2. Conveyance losses of pipes leave the system, and a loop bound uses an unset index

**File:** `src/wallo_transfer.f90`

```fortran
do ipod = 1, pou(ipou)%pod(ipod)%num
  ...
  case ("pipe")
    poud_om(ipou)%pod(ipod) = (1. - pipe(iconv)%loss_fr) * poud_om(ipou)%pod(ipod)
    !! add to aquifers
```

The loss fraction is removed but never added anywhere (the comment indicates the intended destination). Separately, the loop upper bound `pou(ipou)%pod(ipod)%num` reads `ipod` before the loop has assigned it.

**Suggested fix:** add the lost volume (and constituents) to the intended aquifer or report it as an explicit loss term, and take the loop bound from the POU object rather than from `pod(ipod)`.

## 3. Inconsistent definition of the irrigation runoff share

**Files:** `src/mgt_sched.f90` (`irrm`), `src/actions.f90` (`irrigate`, `irr_demand`)

| Operation | applied | runoff |
|---|---|---|
| `irrm` (mgt_sched) | `amt * eff * (1 - surq)` | `amt * surq` |
| `irrigate` (actions) | `amt * eff * (1 - surq)` | `amt * surq` |
| `irr_demand`, unlimited source (actions) | `amt * eff * (1 - surq)` | `amt * eff * surq` |

The same `irr.ops` record therefore produces different runoff depending on how irrigation is triggered. In all three cases the remainder `amt - applied - runoff` is not routed anywhere, so the in-field efficiency loss leaves the water balance (it is neither deep percolation nor evaporation in the model).

**Suggested fix:** use one definition everywhere, for example applied $= a\,\eta$, runoff $= a\,s$, loss $= a(1 - \eta - s)$ with the loss routed to percolation or reported as an explicit loss term, and document whether `amt_mm` is the gross or the net amount.

