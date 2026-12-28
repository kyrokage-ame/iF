! Subset binding; full ABI in ifcore.h. Version codes are small
! positive values, so the signed c_int32_t view is exact here; the
! C type is uint32_t.
program ifcore_demo
  use iso_c_binding
  interface
    function illca_version() bind(C, name='illca_version')
      import :: c_int32_t
      integer(c_int32_t) :: illca_version
    end function
    function fin_version() bind(C, name='fin_version')
      import :: c_int32_t
      integer(c_int32_t) :: fin_version
    end function
    function if_template_answer() bind(C, name='if_template_answer')
      import :: c_int
      integer(c_int) :: if_template_answer
    end function
  end interface
  print *, illca_version(), fin_version(), if_template_answer()
end program
