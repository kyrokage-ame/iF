# Full 50-export ABI declarations (ifcore.h).
type IfPartInfo* {.bycopy.} = object
  size*: uint32
  name*: cstring
  version*: uint32
# The mirror layout every binding assumes, checked at compile
# time: a drifted field order fails the build instead of
# reading shifted fields from a by-value return.
static:
  doAssert offsetOf(IfPartInfo, size) == 0
  doAssert offsetOf(IfPartInfo, name) == sizeof(pointer)
  doAssert offsetOf(IfPartInfo, version) ==
    offsetOf(IfPartInfo, name) + sizeof(pointer)
  doAssert sizeof(IfPartInfo) ==
    offsetOf(IfPartInfo, version) + sizeof(pointer)
proc illca_version*(): uint32 {.importc, dynlib: "libifcore.so".}
proc illca_info*(): IfPartInfo {.importc, dynlib: "libifcore.so".}
proc fin_version*(): uint32 {.importc, dynlib: "libifcore.so".}
proc fin_info*(): IfPartInfo {.importc, dynlib: "libifcore.so".}
proc if_version*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_version_string*(): cstring {.importc, dynlib: "libifcore.so".}
proc if_error_string*(a0: cint): cstring {.importc, dynlib: "libifcore.so".}
proc if_init*(): cint {.importc, dynlib: "libifcore.so".}
proc if_deinit*() {.importc, dynlib: "libifcore.so".}
proc if_is_initialized*(): cint {.importc, dynlib: "libifcore.so".}
proc if_part_count*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_part_name*(a0: uint32): cstring {.importc, dynlib: "libifcore.so".}
proc if_select_parts*(a0: uint32): uint32 {.importc, dynlib: "libifcore.so".}
proc if_selected_parts*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_template_register*(a0: cstring): cint {.importc, dynlib: "libifcore.so".}
proc if_registered_part_count*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_cache_record*(a0: cint) {.importc, dynlib: "libifcore.so".}
proc if_cache_hits*(): uint64 {.importc, dynlib: "libifcore.so".}
proc if_cache_misses*(): uint64 {.importc, dynlib: "libifcore.so".}
proc if_set_jit*(a0: cint) {.importc, dynlib: "libifcore.so".}
proc if_get_jit*(): cint {.importc, dynlib: "libifcore.so".}
proc if_set_memory_limit_mb*(a0: uint32) {.importc, dynlib: "libifcore.so".}
proc if_get_memory_limit_mb*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_set_cache_limit_mb*(a0: uint32) {.importc, dynlib: "libifcore.so".}
proc if_get_cache_limit_mb*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_set_tor*(a0: cint) {.importc, dynlib: "libifcore.so".}
proc if_get_tor*(): cint {.importc, dynlib: "libifcore.so".}
proc if_part_info_size*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_template_answer*(): cint {.importc, dynlib: "libifcore.so".}
proc if_template_name*(): cstring {.importc, dynlib: "libifcore.so".}
proc if_template_version*(): cstring {.importc, dynlib: "libifcore.so".}
proc if_template_version_code*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_template_info*(): IfPartInfo {.importc, dynlib: "libifcore.so".}
proc if_template_capabilities*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_template_init*(): cint {.importc, dynlib: "libifcore.so".}
proc if_template_deinit*() {.importc, dynlib: "libifcore.so".}
proc if_template_is_initialized*(): cint {.importc, dynlib: "libifcore.so".}
proc if_template_init_count*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_template_last_error*(): cint {.importc, dynlib: "libifcore.so".}
proc if_template_set_jit*(a0: cint) {.importc, dynlib: "libifcore.so".}
proc if_template_get_jit*(): cint {.importc, dynlib: "libifcore.so".}
proc if_template_set_memory_limit_mb*(a0: uint32) {.importc, dynlib: "libifcore.so".}
proc if_template_get_memory_limit_mb*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_template_set_cache_limit_mb*(a0: uint32) {.importc, dynlib: "libifcore.so".}
proc if_template_get_cache_limit_mb*(): uint32 {.importc, dynlib: "libifcore.so".}
proc if_template_set_tor*(a0: cint) {.importc, dynlib: "libifcore.so".}
proc if_template_get_tor*(): cint {.importc, dynlib: "libifcore.so".}
proc if_template_eval*(a0: cstring): cint {.importc, dynlib: "libifcore.so".}
proc if_template_eval_into*(a0: cstring, a1: ptr uint8, a2: uint): cint {.importc, dynlib: "libifcore.so".}
proc if_template_render*(a0: cstring, a1: uint32, a2: uint32): cint {.importc, dynlib: "libifcore.so".}
