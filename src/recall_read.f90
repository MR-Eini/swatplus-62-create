
  subroutine recalldb_read

      !! CREATE fix 25: read the list of recall (point source) files, then every file in it.
      !! Two list formats are accepted:
      !!   recall.rec     named in file.cio (SWAT+ up to rev 61, SWAT+ Editor, SWATprepR):
      !!                  id, name, rec_typ, file; rec_typ 1 = daily, 2 = monthly, 3 = yearly,
      !!                  4 = constant (file = name of a row in exco_om.exc or exco.exc)
      !!   recall_db.rec  rev 62.0.0: id, name, and name, units, time step of six constituent files
      
      use water_allocation_module
      use maximum_data_module
      use recall_module
      use hydrograph_module
      use input_file_module
      
      implicit none
      
      external :: recall_read
      
      character (len=80) :: titldum = ""
      character (len=80) :: header = ""
      character (len=25) :: recfile = ""   !           |name of the list of recall files
      integer :: eof = 0
      integer :: imax = 0
      integer :: i = 0
      integer :: k = 0
      integer :: ityp = 0                  !           |rec_typ in recall.rec
      logical :: i_exist = .false.         !none       |check to determine if file exists
      logical :: old_format = .false.      !none       |true for recall.rec
      
      recfile = in_rec%recall_rec
      old_format = (recfile /= "null" .and. recfile /= "recall_db.rec")
      if (old_format) then
        inquire (file=recfile, exist=i_exist)
        old_format = i_exist
      end if
      if (.not. old_format) then
        recfile = "recall_db.rec"
        inquire (file=recfile, exist=i_exist)
      end if
      
      db_mx%recalldb_max = 0
      if (i_exist) then
        open (107,file=recfile)
        read (107,*,iostat=eof) titldum
        if (eof == 0) read (107,*,iostat=eof) header
        imax = 0
        do while (eof == 0)
          read (107,*,iostat=eof) i
          if (eof == 0) imax = Max(imax,i)
        end do
        db_mx%recalldb_max = imax
      
        if (imax > 0) then
          allocate (recall_db(0:imax))
          allocate (recall(0:imax))
          allocate (rec_d(imax))
          allocate (rec_m(imax))
          allocate (rec_y(imax))
          allocate (rec_a(imax))
      
          rewind (107)
          read (107,*) titldum
          read (107,*) header
          do
            read (107,*,iostat=eof) i
            if (eof /= 0) exit
            backspace (107)
            if (old_format) then
              read (107,*,iostat=eof) k, recall_db(i)%name, ityp, recall_db(i)%org_min%name
              recall_db(i)%org_min%units = "mass"
              select case (ityp)
                case (1)
                  recall_db(i)%org_min%tstep = "day"
                case (2)
                  recall_db(i)%org_min%tstep = "mo"
                case (3)
                  recall_db(i)%org_min%tstep = "yr"
                case (4)
                  recall_db(i)%org_min%tstep = "aa"
                case default
                  eof = 1
              end select
            else
              read (107,*,iostat=eof) k, recall_db(i)%name, recall_db(i)%org_min,  &
                                         recall_db(i)%pest, recall_db(i)%path,     &
                                         recall_db(i)%hmet, recall_db(i)%salt,     &
                                         recall_db(i)%constit
            end if
            if (eof /= 0) then
              write (*,*) "ERROR: ", trim(recfile), ": row ", i, " is incomplete or has an unknown rec_typ"
              write (9001,*) "ERROR: ", trim(recfile), ": row ", i, " is incomplete or has an unknown rec_typ"
              error stop
            end if
          end do
        end if
        close (107)
      
        !! read all organic mineral files
        do i = 1, imax
          if (recall_db(i)%org_min%name /= "") call recall_read (i)
        end do
      end if
      
      !! recall objects need a row in the list; without it the first day stops with an access violation
      if (sp_ob%recall > db_mx%recalldb_max) then
        write (*,*) "ERROR: ", sp_ob%recall, " recall objects in object.cnt, but ", db_mx%recalldb_max,    &
                    " rows in ", trim(recfile)
        write (9001,*) "ERROR: ", sp_ob%recall, " recall objects in object.cnt, but ", db_mx%recalldb_max, &
                    " rows in ", trim(recfile)
        error stop
      end if
      
      return
    end subroutine recalldb_read
    

    subroutine recall_read (irec)

      !! CREATE fix 25: read the organic-mineral file of recall object irec, and pest.com

      use hydrograph_module
      use input_file_module
      use organic_mineral_mass_module
      use constituent_mass_module
      use maximum_data_module
      use time_module
      use exco_module
      use recall_module
      
      implicit none    
      
      integer, intent(in) :: irec
      character (len=80) :: titldum = ""!           |title of file
      character (len=80) :: header = "" !           |header of file
      character(len=16) :: ob_name = ""
      character(len=8) :: ob_typ = ""
      integer :: imax = 0             !none       |end of loop
      integer :: iyr = 0              !           |
      integer :: jday = 0             !           |
      integer :: mo = 0               !           |
      integer :: day_mo = 0           !           |
      integer :: eof = 0              !           |end of file
      logical :: i_exist              !none       |check to determine if file exists
      integer :: nbyr = 0             !none       !number of years the land use occurred 
      integer :: k = 0                !           |
      integer :: iyrs = 0             !none       |sequential year of simulation
      integer :: iyr_prev = 0         !none       |previous year
      integer :: istep = 0            !none       |row of recall%hd: day, month or 1
      integer :: ipestcom_db = 0      !none       !pointer to pestcom_db - fix*** ?? 
      integer :: ipc = 0              !none       |counter
      integer :: i = 0                !none       |counter
      integer :: ii = 0               !none       |counter
      integer :: iexco_om = 0         !none       |row of exco_om.exc

      recall_db(irec)%iorg_min = irec
      recall(irec)%start_yr = 0
      recall(irec)%end_yr = 0
      eof = 0

      select case (recall_db(irec)%org_min%tstep)
        case ("day")
          allocate (recall(irec)%hd(366,time%nbyr))
        case ("mo")
          allocate (recall(irec)%hd(12,time%nbyr))
        case ("yr")
          allocate (recall(irec)%hd(1,time%nbyr))
          
        case ("aa") !! constant: exco_om row with this name, or the one used by an exco.exc row
          allocate (recall(irec)%hd(1,1))
          iexco_om = 0
          do i = 1, db_mx%exco_om
            if (exco_om_name(i) == recall_db(irec)%org_min%name(1:16)) iexco_om = i
          end do
          if (iexco_om == 0) then
            do i = 1, db_mx%exco
              if (exco_db(i)%name == recall_db(irec)%org_min%name(1:16)) iexco_om = exco_om_num(i)
            end do
          end if
          if (iexco_om == 0) call recall_error ("not found in exco_om.exc or exco.exc")
          recall(irec)%hd(1,1) = exco(iexco_om)
          
        case default !! "sub" was never read correctly in rev 62.0.0
          call recall_error ("time step '" // trim(recall_db(irec)%org_min%tstep) // "' is not supported")
      end select

      if (recall_db(irec)%org_min%tstep /= "aa") then
        inquire (file=recall_db(irec)%org_min%name, exist=i_exist)
        if (.not. i_exist) call recall_error ("file not found")
        open (108,file = recall_db(irec)%org_min%name)
        read (108,*,iostat=eof) titldum
        if (eof == 0) read (108,*,iostat=eof) nbyr
        if (eof == 0) read (108,*,iostat=eof) header
        if (eof /= 0) call recall_error ("title, number of years or header is missing")
        
        do 
          read (108,*,iostat=eof) jday, mo, day_mo, iyr
          if (eof < 0) exit
          if (eof > 0) call recall_error ("a row does not start with jday mo day_mo iyr")
          if (recall(irec)%start_yr == 0) recall(irec)%start_yr = iyr
          recall(irec)%end_yr = iyr
          if (iyr < time%yrc) cycle
          if (iyr > time%yrc_end) exit
          
          !! the column is the year of simulation, also if years are missing in the file
          iyrs = iyr - time%yrc + 1
          select case (recall_db(irec)%org_min%tstep)
            case ("day")
              istep = jday
            case ("mo")
              istep = mo
            case ("yr")
              istep = 1
          end select
          if (istep < 1 .or. istep > size(recall(irec)%hd,1)) call recall_error ("day or month out of range")
          
          backspace (108)
          read (108,*,iostat=eof) jday, mo, day_mo, iyr, ob_typ, ob_name, recall(irec)%hd(istep,iyrs)
          if (eof /= 0) call recall_error ("a row has fewer than the 18 hydrograph values")
        end do
        close (108)
      end if
      
      !read all rec_pest files
      inquire (file="pest.com", exist=i_exist)
      if (i_exist .and. .not. allocated(rec_pest)) then   !once for all recall objects
      do
        open (107,file="pest.com")
        read (107,*,iostat=eof) titldum
        if (eof < 0) exit
        read (107,*,iostat=eof) header
        if (eof < 0) exit
        imax = 0
          do while (eof == 0)
            read (107,*,iostat=eof) i
            if (eof < 0) exit
            imax = Max(imax,i) 
          end do
          
      allocate (rec_pest(0:imax))
      rewind (107)
      read (107,*,iostat=eof) titldum
      if (eof < 0) exit
      read (107,*,iostat=eof) header
      if (eof < 0) exit
      
      do ipc = 1, db_mx%pestcom
        read (107,*,iostat=eof) ipestcom_db   !pointer to pestcom_db - fix***
        if (eof < 0) exit

         do ii = 1, imax
           read (107,*,iostat=eof) i
           if (eof < 0) exit
           backspace (107)
           read (107,*,iostat = eof) k, rec_pest(i)%name, rec_pest(i)%typ, rec_pest(i)%filename
           if (eof < 0) exit
           open (108,file = rec_pest(i)%filename)
           read (108,*,iostat=eof) titldum
           if (eof < 0) exit
           read (108,*,iostat=eof) nbyr
           if (eof < 0) exit
           read (108,*,iostat=eof) header
           if (eof < 0) exit
        
        select case (rec_pest(i)%typ)
           case (1) !! daily
            allocate (rec_pest(i)%hd_pest(366,nbyr))
            
           case (2) !! monthly
            allocate (rec_pest(i)%hd_pest(12,nbyr))
            
           case (3) !! annual
            allocate (rec_pest(i)%hd_pest(1,nbyr))
        end select
           
        ! read and store entire year
       do 
         read (108,*,iostat=eof) iyr, istep
         if (eof < 0) exit
         if (iyr == time%yrc) exit
       end do
       
       backspace (108)
       iyr_prev = iyr
       iyrs = 1
       
       do 
         read (108,*,iostat=eof) iyr, istep, recall(i)%hd(istep,iyrs)
         if (eof < 0) exit
         !call hyd_convert_mass (recall(i)%hd(istep,iyrs))
         if (iyr /= iyr_prev) then
           iyr_prev = iyr
           iyrs = iyrs + 1
         endif
       end do
       close (108)
         end do 
        end do
        close (107)
      end do
      end if     
      
      return
      
      contains
      
      subroutine recall_error (msg)
        character (len=*), intent(in) :: msg
        write (*,*) "ERROR: recall ", trim(recall_db(irec)%name), " (", trim(recall_db(irec)%org_min%name), "): ", msg
        write (9001,*) "ERROR: recall ", trim(recall_db(irec)%name), " (", trim(recall_db(irec)%org_min%name), "): ", msg
        error stop
      end subroutine recall_error
      
      end subroutine recall_read
