      subroutine rls_routenut (iob, ires, tile_fr_surf)

!!    ~ ~ ~ PURPOSE ~ ~ ~
!!    CREATE fix: add the nutrients routed into a receiving hru to its soil pools.
!!    command.f90 sums the hydrographs of the sending objects into ob(iob)%hin_sur,
!!    %hin_lat and %hin_til and converts them to kg/ha, but rls_routesurf and
!!    rls_routesoil only use flo and sed, so without this routine the routed
!!    nutrients are lost in the receiving hru.
!!
!!    surface runon (hin_sur), into soil layer 1:
!!      no3 + no2 -> mn(1)%no3, nh3 -> mn(1)%nh4, solp -> mp(1)%lab
!!      orgn -> humus n of layer 1 (hact/hsta, or hs/hp with cswat = 2),
!!              split in proportion to the current pools
!!      sedp (organic + mineral P on sediment) -> hsta(1)%p + man(1)%p, mp(1)%act,
!!              mp(1)%sta, split in proportion to the current pools
!!      The particulate N and P then leave the hru by the standard nut_orgn /
!!      nut_psed calculation: routed sediment (ht2%sed) is already in sedyld.
!!    lateral flow (hin_lat), dissolved no3 + no2, nh3, solp:
!!      all layers, weighted by layer thickness like the water in rls_routesoil
!!    tile flow (hin_til), dissolved no3 + no2, nh3, solp:
!!      fraction tile_fr_surf to layer 1 (like the tile water that rls_routesurf
!!      adds to ls_overq), the rest to the drain layer
!!
!!    Wetland/paddy hrus (ires > 0): hru_control passes hin_sur + tile_fr_surf * hin_til
!!    to the wetland when hin_sur%flo or hin_til%flo > 1.e-6, so here only the lateral flow is added
!!    to the soil (its water goes to the soil in rls_routesoil).
!!    If hin_aqu%flo > 0, rls_routeaqu has already put hin_til%no3 in the bottom
!!    layer, so the tile no3 is not added a second time.
!!
!!    All amounts are kg/ha of the receiving hru; the soil pools are kg/ha too.
!!    Mass check: nut_route_module (written to diagnostics.out at the end of the run).

      use hru_module, only : hru, ihru
      use soil_module, only : soil
      use organic_mineral_mass_module, only : soil1
      use hydrograph_module, only : ob, hyd_output, ht2
      use basin_module, only : bsn_cc
      use nut_route_module, only : nrt_in, nrt_soil, nrt_aqu, nrt_wet, nrt_pass, nrt_pass_sed,      &
                                   nrt_pass_orgn, nrt_pass_orgp, nrt_pass_minpa, nrt_pass_minps

      implicit none

      integer, intent (in) :: iob             !          |object number of the receiving hru
      integer, intent (in) :: ires            !          |wetland number of the hru (0 = no wetland)
      real, intent (in) :: tile_fr_surf       !none      |fraction of tile inflow routed over the surface
      integer :: j = 0                        !          |hru number
      integer :: lyr = 0                      !          |soil layer
      integer :: ldr = 0                      !          |soil layer of the drain
      real :: area = 0.                       !ha        |hru area
      real :: wt = 0.                         !none      |layer weight for lateral flow
      real :: fr = 0.                         !none      |fraction of a pool
      real :: pool = 0.                       !kg/ha     |sum of pools
      real :: no3_1 = 0.                      !kg N/ha   |no3 + no2 into layer 1
      real :: nh3_1 = 0.                      !kg N/ha   |nh3 into layer 1
      real :: solp_1 = 0.                     !kg P/ha   |soluble P into layer 1
      real :: no3_l = 0.                      !kg N/ha   |no3 + no2 in lateral flow
      real :: nh3_l = 0.                      !kg N/ha   |nh3 in lateral flow
      real :: solp_l = 0.                     !kg P/ha   |soluble P in lateral flow
      real :: no3_d = 0.                      !kg N/ha   |tile no3 + no2 into the drain layer
      real :: nh3_d = 0.                      !kg N/ha   |tile nh3 into the drain layer
      real :: solp_d = 0.                     !kg P/ha   |tile soluble P into the drain layer
      real :: orgn = 0.                       !kg N/ha   |organic N on routed sediment
      real :: sedp = 0.                       !kg P/ha   |P on routed sediment
      real :: p_hum = 0.                      !kg P/ha   |receiver pools used to split sedp
      real :: p_man = 0.                      !kg P/ha   |
      real :: p_act = 0.                      !kg P/ha   |
      real :: p_sta = 0.                      !kg P/ha   |
      real :: p_tot = 0.                      !kg P/ha   |
      real :: f_pass = 0.                     !none      |share of routed sediment passing the hru
      real :: sedp_pass = 0.                  !kg P/ha   |P on the passing sediment
      type (hyd_output) :: hsur               !          |surface runon, kg/ha
      type (hyd_output) :: hlat               !          |lateral inflow, kg/ha
      type (hyd_output) :: htil               !          |tile inflow, kg/ha

      j = ihru
      area = hru(j)%area_ha
      hsur = ob(iob)%hin_sur
      hlat = ob(iob)%hin_lat
      htil = ob(iob)%hin_til

      !! mass check: everything that arrived (kg)
      nrt_in(1) = nrt_in(1) + dble((hsur%orgn + hlat%orgn + htil%orgn) * area)
      nrt_in(2) = nrt_in(2) + dble((hsur%sedp + hlat%sedp + htil%sedp) * area)
      nrt_in(3) = nrt_in(3) + dble((hsur%no3 + hsur%no2 + hlat%no3 + hlat%no2 +              &
                                     htil%no3 + htil%no2) * area)
      nrt_in(4) = nrt_in(4) + dble((hsur%solp + hlat%solp + htil%solp) * area)
      nrt_in(5) = nrt_in(5) + dble((hsur%nh3 + hlat%nh3 + htil%nh3) * area)

      !! lateral flow: dissolved nutrients to all layers, weighted by layer thickness
      !! (same weights as the water in rls_routesoil)
      no3_l = Max(0., hlat%no3 + hlat%no2)
      nh3_l = Max(0., hlat%nh3)
      solp_l = Max(0., hlat%solp)
      if (no3_l + nh3_l + solp_l > 0.) then
        do lyr = 1, soil(j)%nly
          wt = soil(j)%phys(lyr)%thick / soil(j)%phys(soil(j)%nly)%d
          soil1(j)%mn(lyr)%no3 = soil1(j)%mn(lyr)%no3 + wt * no3_l
          soil1(j)%mn(lyr)%nh4 = soil1(j)%mn(lyr)%nh4 + wt * nh3_l
          soil1(j)%mp(lyr)%lab = soil1(j)%mp(lyr)%lab + wt * solp_l
        end do
        nrt_soil(3) = nrt_soil(3) + dble(no3_l * area)
        nrt_soil(5) = nrt_soil(5) + dble(nh3_l * area)
        nrt_soil(4) = nrt_soil(4) + dble(solp_l * area)
      end if

      !! wetland/paddy: surface runon and tile flow go to the wetland in hru_control
      if (ires > 0) then
        if (hsur%flo > 1.e-6 .or. htil%flo > 1.e-6) then
          nrt_wet(1) = nrt_wet(1) + dble((hsur%orgn + tile_fr_surf * htil%orgn) * area)
          nrt_wet(2) = nrt_wet(2) + dble((hsur%sedp + tile_fr_surf * htil%sedp) * area)
          nrt_wet(3) = nrt_wet(3) + dble((hsur%no3 + hsur%no2 +                              &
                                           tile_fr_surf * (htil%no3 + htil%no2)) * area)
          nrt_wet(4) = nrt_wet(4) + dble((hsur%solp + tile_fr_surf * htil%solp) * area)
          nrt_wet(5) = nrt_wet(5) + dble((hsur%nh3 + tile_fr_surf * htil%nh3) * area)
        end if
        return
      end if

      !! rls_routeaqu adds hin_til%no3 to the bottom layer whenever hin_aqu%flo > 0
      if (ob(iob)%hin_aqu%flo > 0.) then
        nrt_aqu(3) = nrt_aqu(3) + dble(htil%no3 * area)
        htil%no3 = 0.
      end if

      !! dissolved nutrients from surface runon and the surface part of tile flow -> layer 1
      !! (before infiltration: the runon water enters precip_eff in the same time step)
      no3_1 = Max(0., hsur%no3 + hsur%no2) + tile_fr_surf * Max(0., htil%no3 + htil%no2)
      nh3_1 = Max(0., hsur%nh3) + tile_fr_surf * Max(0., htil%nh3)
      solp_1 = Max(0., hsur%solp) + tile_fr_surf * Max(0., htil%solp)
      soil1(j)%mn(1)%no3 = soil1(j)%mn(1)%no3 + no3_1
      soil1(j)%mn(1)%nh4 = soil1(j)%mn(1)%nh4 + nh3_1
      soil1(j)%mp(1)%lab = soil1(j)%mp(1)%lab + solp_1

      !! rest of the tile flow -> drain layer (layer 1 if the hru has no drain layer)
      no3_d = (1. - tile_fr_surf) * Max(0., htil%no3 + htil%no2)
      nh3_d = (1. - tile_fr_surf) * Max(0., htil%nh3)
      solp_d = (1. - tile_fr_surf) * Max(0., htil%solp)
      if (no3_d + nh3_d + solp_d > 0.) then
        ldr = hru(j)%lumv%ldrain
        if (ldr < 1 .or. ldr > soil(j)%nly) ldr = 1
        soil1(j)%mn(ldr)%no3 = soil1(j)%mn(ldr)%no3 + no3_d
        soil1(j)%mn(ldr)%nh4 = soil1(j)%mn(ldr)%nh4 + nh3_d
        soil1(j)%mp(ldr)%lab = soil1(j)%mp(ldr)%lab + solp_d
      end if

      nrt_soil(3) = nrt_soil(3) + dble((no3_1 + no3_d) * area)
      nrt_soil(5) = nrt_soil(5) + dble((nh3_1 + nh3_d) * area)
      nrt_soil(4) = nrt_soil(4) + dble((solp_1 + solp_d) * area)

      !! CREATE fix 15: routed sediment that passes the hru (ht2%sed from rls_routesurf, t)
      !! keeps its organic N and P; hru_control adds them to sedorgn, sedorgp, sedminpa and
      !! sedminps. Only the part on deposited sediment goes into layer 1.
      f_pass = 0.
      if (hsur%sed > 1.e-9 .and. area > 1.e-9) then
        f_pass = Max(0., Min(1., ht2%sed / (hsur%sed * area)))
      end if
      nrt_pass_sed = f_pass * hsur%sed * area

      !! organic N on routed sediment -> humus N of layer 1, split by the current pools
      orgn = Max(0., hsur%orgn)
      nrt_pass_orgn = f_pass * orgn
      nrt_pass(1) = nrt_pass(1) + dble(nrt_pass_orgn * area)
      !! CREATE option 30: organic N in tile inflow is retained in layer 1
      orgn = orgn - nrt_pass_orgn + Max(0., htil%orgn)
      if (orgn > 0.) then
        if (bsn_cc%cswat == 2) then
          pool = soil1(j)%hs(1)%n + soil1(j)%hp(1)%n
          if (pool > 1.e-6) then
            fr = soil1(j)%hs(1)%n / pool
          else
            fr = 1.
          end if
          soil1(j)%hs(1)%n = soil1(j)%hs(1)%n + fr * orgn
          soil1(j)%hp(1)%n = soil1(j)%hp(1)%n + (1. - fr) * orgn
        else
          pool = soil1(j)%hact(1)%n + soil1(j)%hsta(1)%n
          if (pool > 1.e-6) then
            fr = soil1(j)%hact(1)%n / pool
          else
            fr = 0.
          end if
          soil1(j)%hact(1)%n = soil1(j)%hact(1)%n + fr * orgn
          soil1(j)%hsta(1)%n = soil1(j)%hsta(1)%n + (1. - fr) * orgn
        end if
        nrt_soil(1) = nrt_soil(1) + dble(orgn * area)
      end if

      !! P on routed sediment (organic + active and stable mineral, see hru_hyds) -> layer 1,
      !! split by the receiver's pools that nut_psed takes sediment P from
      sedp = Max(0., hsur%sedp)
      if (sedp + htil%sedp > 0.) then
        p_hum = soil1(j)%hsta(1)%p
        p_man = soil1(j)%man(1)%p
        p_act = soil1(j)%mp(1)%act
        p_sta = soil1(j)%mp(1)%sta
        p_tot = p_hum + p_man + p_act + p_sta
        !! fix 15: P on the passing sediment, split like the receiver's pools
        sedp_pass = f_pass * sedp
        if (p_tot > 1.e-9) then
          nrt_pass_orgp = sedp_pass * (p_hum + p_man) / p_tot
          nrt_pass_minpa = sedp_pass * p_act / p_tot
          nrt_pass_minps = sedp_pass * p_sta / p_tot
        else
          nrt_pass_orgp = sedp_pass
        end if
        nrt_pass(2) = nrt_pass(2) + dble(sedp_pass * area)
        sedp = sedp - sedp_pass
      end if
      !! CREATE option 30: organic P in tile inflow is retained in layer 1
      sedp = sedp + Max(0., htil%sedp)
      if (sedp > 0.) then
        if (p_tot > 1.e-9) then
          soil1(j)%hsta(1)%p = soil1(j)%hsta(1)%p + sedp * p_hum / p_tot
          soil1(j)%man(1)%p = soil1(j)%man(1)%p + sedp * p_man / p_tot
          soil1(j)%mp(1)%act = soil1(j)%mp(1)%act + sedp * p_act / p_tot
          soil1(j)%mp(1)%sta = soil1(j)%mp(1)%sta + sedp * p_sta / p_tot
        else
          soil1(j)%hsta(1)%p = soil1(j)%hsta(1)%p + sedp
        end if
        nrt_soil(2) = nrt_soil(2) + dble(sedp * area)
      end if

      return
      end subroutine rls_routenut
