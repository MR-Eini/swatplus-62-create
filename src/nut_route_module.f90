      module nut_route_module

!!    ~ ~ ~ PURPOSE ~ ~ ~
!!    CREATE: mass check for the nutrients routed into receiving hrus (rls_routenut).
!!    Sums, over the whole simulation, the nutrient mass that arrives in
!!    ob%hin_sur + ob%hin_lat + ob%hin_til of every receiving hru and where it goes.
!!    nut_route_output writes the table to diagnostics.out at the end of the run.
!!
!!    component index: 1 orgn, 2 sedp (organic + mineral P on sediment),
!!                     3 no3 + no2, 4 solp, 5 nh3
!!
!!    arrived     = to_soil + to_soil_aqu + to_wetland + not_routed
!!    not_routed  is what is still lost; it should be 0 for hrus that are not wetlands

      implicit none

      integer, parameter :: nrt_ncomp = 5
      character(len=8), dimension(nrt_ncomp), parameter :: nrt_name =                     &
                         (/"orgn    ", "sedp    ", "no3+no2 ", "solp    ", "nh3     "/)

      real(8), dimension(nrt_ncomp) :: nrt_in = 0.d0     !kg   |arrived in hin_sur + hin_lat + hin_til
      real(8), dimension(nrt_ncomp) :: nrt_soil = 0.d0   !kg   |added to soil pools by rls_routenut
      real(8), dimension(nrt_ncomp) :: nrt_aqu = 0.d0    !kg   |tile no3 put in the bottom layer by rls_routeaqu
      real(8), dimension(nrt_ncomp) :: nrt_wet = 0.d0    !kg   |passed to a wetland/paddy with ht1 in hru_control

      contains

      subroutine nut_route_output
        integer :: k = 0
        real(8) :: lost = 0.d0

        write (9001,'(a)') "CREATE nutrient routing mass check (rls_routenut), kg summed over all"  &
                           // " receiving hrus and the whole simulation"
        write (9001,'(a10,5a16)') "component", "arrived", "to_soil", "to_soil_aqu", "to_wetland",    &
                                  "not_routed"
        do k = 1, nrt_ncomp
          lost = nrt_in(k) - nrt_soil(k) - nrt_aqu(k) - nrt_wet(k)
          write (9001,'(a10,5es16.6)') nrt_name(k), nrt_in(k), nrt_soil(k), nrt_aqu(k),            &
                                       nrt_wet(k), lost
        end do

        !! reset for the next simulation (soft calibration runs time_control again)
        nrt_in = 0.d0
        nrt_soil = 0.d0
        nrt_aqu = 0.d0
        nrt_wet = 0.d0

        return
      end subroutine nut_route_output

      end module nut_route_module
