      subroutine exco_read_om
    
      use hydrograph_module
      use input_file_module
      use organic_mineral_mass_module
      use constituent_mass_module
      use maximum_data_module
      use exco_module

      implicit none
 
      character (len=80) :: titldum = ""
      character (len=80) :: header = ""
      integer :: eof = 0
      integer :: imax = 0
      integer :: ob1 = 0
      integer :: ob2 = 0
      logical :: i_exist              !none       |check to determine if file exists
      integer :: ii = 0
      integer :: iexco = 0
      integer :: iexco_om = 0
      integer :: iob = 0

      eof = 0
      imax = 0
      
      !read all export coefficient data
      inquire (file=in_exco%om, exist=i_exist)
      if (i_exist .or. in_exco%om /= "null") then
        do
          open (107,file=in_exco%om)
          read (107,*,iostat=eof) titldum
          if (eof < 0) exit
          read (107,*,iostat=eof) header
          if (eof < 0) exit
          imax = 0
          do while (eof == 0)
            read (107,*,iostat=eof) titldum
            if (eof < 0) exit
            imax = imax + 1
          end do
          
          db_mx%exco_om = imax
          
          allocate (exco(0:imax))       !! change to exco_om         
          allocate (exco_om_name(0:imax))
          rewind (107)
          read (107,*,iostat=eof) titldum
          if (eof < 0) exit
          read (107,*,iostat=eof) header
          if (eof < 0) exit
      
          !read all export coefficient data
          do ii = 1, db_mx%exco_om
            read (107,*,iostat=eof) titldum
            if (eof < 0) exit
            backspace (107)
            read (107,*,iostat=eof) exco_om_name(ii), exco(ii)   
            if (eof < 0) exit
          end do
          close (107)
          exit
        end do
      end if
      
      ! xwalk with exco file to get sequential number
      ! CREATE: one number per exco.exc row; several rows can use the same exco_om.exc row
      allocate (exco_om_num(0:db_mx%exco), source = 0)
      do iexco = 1, db_mx%exco
        do iexco_om = 1, db_mx%exco_om
          if (exco_db(iexco)%om_file == exco_om_name(iexco_om)) then
            exco_om_num(iexco) = iexco_om
            exit
          end if
        end do
        if (exco_om_num(iexco) == 0) then
          write (9001,*) "exco ", trim(exco_db(iexco)%name), ": ", trim(exco_db(iexco)%om_file), " not found in exco_om"
        end if
      end do
      
      !set exco_om object hydrograph
      ob1 = sp_ob1%exco
      ob2 = sp_ob1%exco + sp_ob%exco - 1
      do iob = ob1, ob2
        iexco = ob(iob)%props
        iexco_om = 0
        if (iexco > 0 .and. iexco <= db_mx%exco) iexco_om = exco_om_num(iexco)
        if (iexco_om > 0) ob(iob)%hd(1) = exco(iexco_om)
      end do
      
      return
      end subroutine exco_read_om