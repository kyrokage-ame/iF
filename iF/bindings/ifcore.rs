// Full 50-export ABI declarations in the extern block below;
// safe wrappers cover a subset. Link against libifcore built by `ifcm bindings` (dist/). The
// generated build.rs adds dist/ to the link search path when this
// directory is the crate root; otherwise pass
// RUSTFLAGS="-L <root>/dist -C link-arg=-Wl,-rpath,<root>/dist".
use std::ffi::{c_char, c_int, CStr};

#[repr(C)]
#[derive(Debug, Clone, Copy)]
pub struct PartInfo {
    pub size: u32,
    pub name: *const c_char,
    pub version: u32,
}

const _: () = assert!(std::mem::offset_of!(PartInfo, size) == 0);
const _: () = assert!(
    std::mem::offset_of!(PartInfo, name)
        == std::mem::size_of::<*const c_char>());
const _: () = assert!(
    std::mem::offset_of!(PartInfo, version)
        == std::mem::offset_of!(PartInfo, name)
            + std::mem::size_of::<*const c_char>());

impl PartInfo {
    pub fn name_str(&self) -> Option<&str> {
        if self.name.is_null() || self.size as usize != std::mem::size_of::<PartInfo>() {
            return None;
        }
        unsafe { CStr::from_ptr(self.name) }.to_str().ok()
    }
}

#[link(name = "ifcore")]
unsafe extern "C" {
    fn illca_version() -> u32;
    fn illca_info() -> PartInfo;
    fn fin_version() -> u32;
    fn fin_info() -> PartInfo;
    fn if_version() -> u32;
    fn if_version_string() -> *const c_char;
    fn if_error_string(a0: c_int) -> *const c_char;
    fn if_init() -> c_int;
    fn if_deinit();
    fn if_is_initialized() -> c_int;
    fn if_part_count() -> u32;
    fn if_part_name(a0: u32) -> *const c_char;
    fn if_select_parts(a0: u32) -> u32;
    fn if_selected_parts() -> u32;
    fn if_template_register(a0: *const c_char) -> c_int;
    fn if_registered_part_count() -> u32;
    fn if_cache_record(a0: c_int);
    fn if_cache_hits() -> u64;
    fn if_cache_misses() -> u64;
    fn if_set_jit(a0: c_int);
    fn if_get_jit() -> c_int;
    fn if_set_memory_limit_mb(a0: u32);
    fn if_get_memory_limit_mb() -> u32;
    fn if_set_cache_limit_mb(a0: u32);
    fn if_get_cache_limit_mb() -> u32;
    fn if_set_tor(a0: c_int);
    fn if_get_tor() -> c_int;
    fn if_part_info_size() -> u32;
    fn if_template_answer() -> c_int;
    fn if_template_name() -> *const c_char;
    fn if_template_version() -> *const c_char;
    fn if_template_version_code() -> u32;
    fn if_template_info() -> PartInfo;
    fn if_template_capabilities() -> u32;
    fn if_template_init() -> c_int;
    fn if_template_deinit();
    fn if_template_is_initialized() -> c_int;
    fn if_template_init_count() -> u32;
    fn if_template_last_error() -> c_int;
    fn if_template_set_jit(a0: c_int);
    fn if_template_get_jit() -> c_int;
    fn if_template_set_memory_limit_mb(a0: u32);
    fn if_template_get_memory_limit_mb() -> u32;
    fn if_template_set_cache_limit_mb(a0: u32);
    fn if_template_get_cache_limit_mb() -> u32;
    fn if_template_set_tor(a0: c_int);
    fn if_template_get_tor() -> c_int;
    fn if_template_eval(a0: *const c_char) -> c_int;
    fn if_template_eval_into(a0: *const c_char, a1: *mut c_char, a2: usize) -> c_int;
    fn if_template_render(a0: *const c_char, a1: u32, a2: u32) -> c_int;
}

pub fn illca_version_rs() -> u32 { unsafe { illca_version() } }
pub fn fin_version_rs() -> u32 { unsafe { fin_version() } }
pub fn if_version_rs() -> u32 { unsafe { if_version() } }
pub fn illca_info_rs() -> PartInfo { unsafe { illca_info() } }
pub fn fin_info_rs() -> PartInfo { unsafe { fin_info() } }
pub fn part_info_size() -> u32 { unsafe { if_part_info_size() } }
pub fn version_string() -> Option<&'static str> {
    let p = unsafe { if_version_string() };
    if p.is_null() { None } else { unsafe { CStr::from_ptr(p) }.to_str().ok() }
}
pub fn template_answer() -> i32 { unsafe { if_template_answer() } }
pub fn init() -> i32 { unsafe { if_init() } }
pub fn deinit() { unsafe { if_deinit() } }
pub fn is_initialized() -> bool { unsafe { if_is_initialized() != 0 } }
