package ifcore

// Full ABI via cgo + ifcore.h (all 50 exports callable as
// C.<name>); wrappers below cover a subset.

/*
#cgo LDFLAGS: -L${SRCDIR}/../../dist -lifcore -Wl,-rpath,${SRCDIR}/../../dist
#include "ifcore.h"
*/
import "C"

func IllcaVersion() uint32 { return uint32(C.illca_version()) }
func FinVersion() uint32   { return uint32(C.fin_version()) }
func Version() uint32      { return uint32(C.if_version()) }

// IllcaInfo returns (size, name, version); size must equal
// PartInfoSize() or the library layout differs from this header.
func checkedInfo(info C.if_part_info) (uint32, string, uint32) {
	// C.GoString(NULL) is "", which would pass as an unnamed
	// part; a size this header does not know means the fields
	// after it cannot be trusted either.
	if info.name == nil || uint32(info.size) != PartInfoSize() {
		panic("ifcore: if_part_info layout mismatch or NULL name")
	}
	return uint32(info.size), C.GoString(info.name), uint32(info.version)
}
func IllcaInfo() (uint32, string, uint32) { return checkedInfo(C.illca_info()) }
func FinInfo() (uint32, string, uint32)   { return checkedInfo(C.fin_info()) }
func PartInfoSize() uint32  { return uint32(C.if_part_info_size()) }
func TemplateAnswer() int32 { return int32(C.if_template_answer()) }
func VersionString() string {
	text := C.if_version_string()
	if text == nil {
		panic("ifcore: if_version_string returned NULL")
	}
	return C.GoString(text)
}
func Init() int32           { return int32(C.if_init()) }
func Deinit()               { C.if_deinit() }
func IsInitialized() bool   { return C.if_is_initialized() != 0 }
