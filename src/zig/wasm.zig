const abi = @import("abi.zig");
const builtin = @import("builtin");
const c = abi.c;
pub const OK: c_int = 0;
pub const ERR_OOM: c_int = -1;
pub const ERR_INVALID: c_int = -2;
pub const ERR_PARSE: c_int = -3;
pub const ERR_UNSUPPORTED: c_int = -6;
pub const ERR_NOT_FOUND: c_int = -8;
pub const ERR_TRAP: c_int = -20;
pub const ERR_VALIDATION: c_int = -21;
pub const ERR_LINK: c_int = -22;
pub const ERR_EXCEPTION: c_int = -23;
pub const ERR_TAILCALL: c_int = -24;
pub const VT_I32: u8 = 0;
pub const VT_I64: u8 = 1;
pub const VT_F32: u8 = 2;
pub const VT_F64: u8 = 3;
pub const VT_V128: u8 = 4;
pub const VT_FUNCREF: u8 = 5;
pub const VT_EXTERNREF: u8 = 6;
pub const VT_EXNREF: u8 = 7;
pub const VT_ANYREF: u8 = 8;
pub const VT_EQREF: u8 = 9;
pub const VT_STRUCTREF: u8 = 10;
pub const VT_ARRAYREF: u8 = 11;
pub const VT_I31REF: u8 = 12;
pub const VT_NONE: u8 = 13;
pub const VT_NOFUNC: u8 = 14;
pub const VT_NOEXTERN: u8 = 15;
pub const VT_NOEXN: u8 = 16;
pub const VT_UNKNOWN: u8 = 255;
pub const TRAP_NONE: u32 = 0;
pub const TRAP_UNREACHABLE: u32 = 1;
pub const TRAP_DIV_ZERO: u32 = 2;
pub const TRAP_INT_OVERFLOW: u32 = 3;
pub const TRAP_BAD_CONVERSION: u32 = 4;
pub const TRAP_OOB: u32 = 5;
pub const TRAP_NULL_REF: u32 = 6;
pub const TRAP_TYPE_MISMATCH: u32 = 7;
pub const TRAP_STACK_OVERFLOW: u32 = 8;
pub const TRAP_HOST: u32 = 9;
pub const TRAP_FUEL: u32 = 10;
pub const TRAP_EXCEPTION: u32 = 11;
pub const Value = extern struct {
    type: i32 = 0,
    reserved: i32 = 0,
    v: extern union { i32: i32, i64: i64, f32: f32, f64: f64, bits: u64, v128: [2]u64 } = .{ .bits = 0 },
};
pub const HostFn = *const fn (?*anyopaque, ?[*]const Value, usize, ?[*]Value, usize, ?*usize) callconv(.c) c_int;
pub const Import = extern struct {
    module: ?[*:0]const u8 = null,
    name: ?[*:0]const u8 = null,
    kind: i32 = 0,
    fn_ptr: ?HostFn = null,
    userdata: ?*anyopaque = null,
    value: Value = .{},
    size: i64 = 0,
    max_size: i64 = -1,
};
pub const V = struct { lo: u64 = 0, hi: u64 = 0 };
pub const Instr = struct {
    op: u32 = 0,
    a: u64 = 0,
    b: u64 = 0,
    d: u64 = 0,
    e: u64 = 0,
    f: u64 = 0,
    end_idx: u32 = 0,
    else_idx: u32 = 0xffffffff,
};
comptime {
    const instr_size: usize = if (@alignOf(u64) >= 8) 56 else 52;
    if (@sizeOf(Instr) != instr_size) @compileError("Instr layout changed");
}
pub const INSTR_SIZE: usize = @sizeOf(Instr);
pub const INSTR_OFF_OP: usize = @offsetOf(Instr, "op");
pub const INSTR_OFF_A: usize = @offsetOf(Instr, "a");
pub const INSTR_OFF_B: usize = @offsetOf(Instr, "b");
pub const INSTR_OFF_D: usize = @offsetOf(Instr, "d");
pub const INSTR_OFF_E: usize = @offsetOf(Instr, "e");
pub const INSTR_OFF_F: usize = @offsetOf(Instr, "f");
pub const INSTR_OFF_END_IDX: usize = @offsetOf(Instr, "end_idx");
pub const INSTR_OFF_ELSE_IDX: usize = @offsetOf(Instr, "else_idx");
pub fn instrBlockTypeIndex(ins: Instr) ?u32 {
    if (ins.d >> 32 != 1) return null;
    return @truncate(ins.d);
}
pub fn instrD32(ins: Instr) u32 {
    return @truncate(ins.d);
}
pub fn instrE32(ins: Instr) u32 {
    return @truncate(ins.e);
}
pub fn instrF32(ins: Instr) u32 {
    return @truncate(ins.f);
}
pub fn instrEHeap(ins: Instr) i32 {
    return @bitCast(instrE32(ins));
}
pub fn instrSetD32(ins: *Instr, value: u32) void {
    ins.d = (ins.d & 0xffffffff00000000) | value;
}
pub fn instrSetE32(ins: *Instr, value: u32) void {
    ins.e = value;
}
pub fn instrSetEHeap(ins: *Instr, heap: i32) void {
    ins.e = @bitCast(@as(i64, heap));
}
pub fn instrSetF32(ins: *Instr, value: u32) void {
    ins.f = value;
}
pub fn instrSetBlockTypeIndex(ins: *Instr, type_idx: u32) void {
    ins.d = @as(u64, type_idx) | (@as(u64, 1) << 32);
}
pub fn instrClearBlockType(ins: *Instr, value: u32) void {
    ins.d = value;
}
pub const INSTR_SHRINK_TARGET_SIZE: usize = 40;
pub const REF_NULL_BITS: u64 = 0xffffffffffffffff;
pub fn funcRefBits(func_idx: u64) u64 {
    if (func_idx > 0xffffffff) return REF_NULL_BITS;
    return (func_idx << 3) | 2;
}
pub fn i31RefBits(value: u32) u64 {
    return (@as(u64, value & 0x7fffffff) << 2) | 1;
}
pub fn funcRefIndexBits(bits: u64) ?u32 {
    if (bits & 7 != 2) return null;
    const idx = bits >> 3;
    if (idx > 0xffffffff) return null;
    return @intCast(idx);
}
pub fn i31BitsValid(bits: u64) bool {
    return bits & 3 == 1 and bits >> 33 == 0;
}
pub const FuncType = struct { params: ?[*]u8 = null, nparams: u32 = 0, results: ?[*]u8 = null, nresults: u32 = 0, params_heap: ?[*]i32 = null, results_heap: ?[*]i32 = null, params_nullable: ?[*]bool = null, results_nullable: ?[*]bool = null };
pub const FieldType = struct { type: u8 = VT_I32, heap: i32 = -1, mut: bool = false, packed_kind: u8 = 0, nullable: bool = true };
pub const TypeDef = struct {
    kind: u8 = 0,
    fields: ?[*]FieldType = null,
    nfields: u32 = 0,
    super: i32 = -1,
    final: bool = true,
    rec_lo: u32 = 0,
    rec_hi: u32 = 0,
};
pub const GcObj = struct {
    type_idx: u32 = 0,
    kind: u8 = 0,
    len: u32 = 0,
    fields: ?[*]V = null,
    next: ?*GcObj = null,
    marked: bool = false,
    bytes: usize = 0,
    arena: ?*GcArenaBlock = null,
    alloc_total: u32 = 0,
    interned: bool = false,
};
pub const GcArenaBlock = struct {
    next: ?*GcArenaBlock = null,
    base: ?[*]u8 = null,
    cap: usize = 0,
    used: usize = 0,
    live: usize = 0,
    doomed: bool = false,
};
pub const GcRoot = struct {
    v1: ?[*]V = null,
    n1: usize = 0,
    v2: ?[*]V = null,
    sp2: ?*u32 = null,
    sp2_usize: ?*usize = null,
    cap2: usize = 0,
    w1: ?[*]u64 = null,
    nw1: usize = 0,
    frame_ptr_ptr: ?*usize = null,
    frame_local_off: i64 = 0,
    frame_nlocals: usize = 0,
    host: bool = false,
    pin: bool = false,
    owned: bool = false,
    next: ?*GcRoot = null,
    v1_types: ?[*]const u8 = null,
    v1_heaps: ?[*]const i32 = null,
    w1_types: ?[*]const u8 = null,
    w1_heaps: ?[*]const i32 = null,
    frame_types: ?[*]const u8 = null,
    frame_heaps: ?[*]const i32 = null,
    ctrl_arr_ptr: ?*[*]Ctrl = null,
    ctrl_n_ptr: ?*u32 = null,
    v2_types: ?[*]const u8 = null,
    v2_heaps: ?[*]const i32 = null,
    exc_saved: ?[*]u64 = null,
    exc_saved_valid: ?[*]const u64 = null,
    exc_saved_n: usize = 0,
    v2_kinds: ?[*]const u8 = null,
    v2_kind_base: ?[*]const u8 = null,
    v2_kind_offsets: ?[*]const u32 = null,
    v2_pc_ptr: ?*const u32 = null,
    v2_kind_ncode: u32 = 0,
    prev: ?*GcRoot = null,
    in_list: bool = false,
    owner: ?*Instance = null,
    host_slots_registered: usize = 0,
};
pub const GcStats = extern struct {
    live_objects: usize = 0,
    live_bytes: usize = 0,
    threshold: usize = 0,
    hard_cap: usize = 0,
    collections: u64 = 0,
    freed_objects: u64 = 0,
    freed_bytes: u64 = 0,
};
pub const Func = struct {
    type_idx: u32 = 0,
    import_idx: i32 = -1,
    code: ?[*]Instr = null,
    ncode: u32 = 0,
    locals: ?[*]u8 = null,
    locals_heap: ?[*]i32 = null,
    locals_nullable: ?[*]bool = null,
    nlocals: u32 = 0,
    max_stack: u32 = 0,
    pool: ?[*]u32 = null,
    npool: u32 = 0,
    stack_kinds: ?[*]u8 = null,
    stack_kind_offsets: ?[*]u32 = null,
};
pub const Table = struct { elem_type: u8 = VT_FUNCREF, elem_heap: i32 = -1, min: u64 = 0, max: i64 = -1, import_idx: i32 = -1, init: ?[*]Instr = null, ninit: u32 = 0, is64: bool = false, elem_nullable: bool = true };
pub const Mem = struct { min: u64 = 0, max: i64 = -1, import_idx: i32 = -1, memory64: bool = false, shared: bool = false };
pub const Global = struct { type: u8 = VT_I32, heap: i32 = -1, mut: bool = false, import_idx: i32 = -1, init: ?[*]Instr = null, ninit: u32 = 0, nullable: bool = true };
pub const Export = struct { name: ?[*:0]u8 = null, kind: u8 = 0, index: u32 = 0 };
pub const Tag = struct { type_idx: u32 = 0, import_idx: i32 = -1 };
pub const Exc = struct {
    tag_id: u64 = 0,
    tag_idx: u32 = 0,
    nargs: u32 = 0,
    args: ?[*]V = null,
    next: ?*Exc = null,
    marked: bool = false,
    prev: ?*Exc = null,
    slot: u32 = 0xffffffff,
    gen: u32 = 0,
};
pub const ImportDecl = struct { module: ?[*:0]u8 = null, name: ?[*:0]u8 = null, kind: u8 = 0, index: u32 = 0 };
pub const ElemSeg = struct {
    kind: u32 = 0,
    table: u32 = 0,
    elem_type: u8 = VT_FUNCREF,
    elem_heap: i32 = -1,
    elem_nullable: bool = true,
    offset: ?[*]Instr = null,
    noffset: u32 = 0,
    items: ?[*]i64 = null,
    nitems: u32 = 0,
    active: bool = false,
    exprs: ?[*]?[*]Instr = null,
    nexprs: ?[*]u32 = null,
    has_exprs: bool = false,
};
pub const DataSeg = struct {
    mem: u32 = 0,
    offset: ?[*]Instr = null,
    noffset: u32 = 0,
    data: ?[*]u8 = null,
    len: u32 = 0,
    active: bool = false,
};
pub const Module = struct {
    hash: u64 = 0,
    types: ?[*]FuncType = null,
    typedefs: ?[*]TypeDef = null,
    ntypes: u32 = 0,
    funcs: ?[*]Func = null,
    nfuncs: u32 = 0,
    nfunc_imports: u32 = 0,
    tables: ?[*]Table = null,
    ntables: u32 = 0,
    mems: ?[*]Mem = null,
    nmems: u32 = 0,
    globals: ?[*]Global = null,
    nglobals: u32 = 0,
    nglobal_imports: u32 = 0,
    exports: ?[*]Export = null,
    nexports: u32 = 0,
    imports: ?[*]ImportDecl = null,
    nimports: u32 = 0,
    elems: ?[*]ElemSeg = null,
    nelems: u32 = 0,
    datas: ?[*]DataSeg = null,
    ndatas: u32 = 0,
    tags: ?[*]Tag = null,
    ntags: u32 = 0,
    start: i32 = -1,
    has_datacount: bool = false,
    datacount: u32 = 0,
    sub_tin: ?[*]u32 = null,
    sub_tout: ?[*]u32 = null,
    sub_state: u32 = 0,
    types_cap: u32 = 0,
    typedefs_cap: u32 = 0,
    funcs_cap: u32 = 0,
    tables_cap: u32 = 0,
    mems_cap: u32 = 0,
    globals_cap: u32 = 0,
    tags_cap: u32 = 0,
    imports_cap: u32 = 0,
    has_elem_exprs: bool = false,
    total_type_slots: u64 = 0,
    total_locals: u64 = 0,
    total_instrs: u64 = 0,
    total_elem_items: u64 = 0,
    total_pool: u64 = 0,
    total_stack_kinds: u64 = 0,
    func_ref_declared: ?[*]bool = null,
    export_index: ?[*]u32 = null,
    export_index_cap: usize = 0,
    has_js_string_imports: bool = false,
    has_legacy_exceptions: bool = false,
    total_data_bytes: u64 = 0,
    total_name_bytes: u64 = 0,
    total_field_slots: u64 = 0,
    equiv_memo_keys: ?[*]u64 = null,
    equiv_memo_cap: usize = 0,
    equiv_memo_count: usize = 0,
    equiv_memo_lock: u32 = 0,
    equiv_memo_ready: bool = false,
    export_index_seed: u64 = 0,
};
pub const JitEntry = struct { code: ?*anyopaque = null, mem: ?*anyopaque = null, mem_size: usize = 0, kind: c_int = 0 };
pub const JitInvokeFn = *const fn (*Instance, u32, [*]const V, u32, [*]V, u32) c_int;
pub const DEOPT_NONE: u32 = 0;
pub const DEOPT_TYPE_FEEDBACK: u32 = 1;
pub const DEOPT_OSR_UNSUPPORTED: u32 = 2;
pub const DEOPT_ELEM_EXPR: u32 = 3;
pub const DEOPT_HOST_RESULT: u32 = 4;
pub const DEOPT_FUEL: u32 = 5;
pub const JitFeedback = struct {
    calls: u64 = 0,
    jit_calls: u64 = 0,
    interp_calls: u64 = 0,
    host_calls: u64 = 0,
    traps: u64 = 0,
    deopts: u64 = 0,
    osr_entries: u64 = 0,
    osr_rejects: u64 = 0,
    last_trap_code: u32 = 0,
    last_deopt_reason: u32 = 0,
    type_feedback: u64 = 0,
};
pub const Instance = struct {
    module: *Module,
    host_fns: ?[*]?HostFn = null,
    host_ud: ?[*]?*anyopaque = null,
    mem_data: ?[*]?[*]u8 = null,
    mem_shared: ?[*]?*SharedMemory = null,
    mem_len: ?[*]u64 = null,
    mem_max: ?[*]i64 = null,
    table_data: ?[*]?[*]V = null,
    table_sparse: ?[*]?*SparseTable = null,
    table_len: ?[*]u64 = null,
    table_max: ?[*]i64 = null,
    globals: ?[*]V = null,
    elem_dropped: ?[*]bool = null,
    data_dropped: ?[*]bool = null,
    trap_msg: [160]u8 = @splat(0),
    trap_code: u32 = 0,
    depth: u32 = 0,
    fuel: u64 = 4000000000,
    tag_ids: ?[*]u64 = null,
    gc_list: ?*GcObj = null,
    pending_exc: ?*Exc = null,
    exc_list: ?*Exc = null,
    tail_func: i32 = -1,
    tail_args: ?[*]V = null,
    tail_nargs: u32 = 0,
    jit_entries: ?[*]JitEntry = null,
    jit_invoke: ?JitInvokeFn = null,
    jit_compiled: usize = 0,
    jit_call_counts: ?[*]u32 = null,
    jit_rejected: ?[*]bool = null,
    jit_threshold: u32 = 0,
    jit_budget_bytes: usize = 0,
    jit_cache_handle: ?*anyopaque = null,
    jit_tier_compile: ?*const fn (*Instance, u32) bool = null,
    jit_destroy_entry: ?*const fn (*JitEntry) void = null,
    jit_bg: bool = false,
    jit_bg_jobs: ?*anyopaque = null,
    jit_bg_poll: ?*const fn (*Instance) void = null,
    jit_bg_shutdown: ?*const fn (*Instance) void = null,
    jit_osr_invoke: ?*const fn (*Instance, u32, u32, [*]const V, [*]const V, u32, [*]V) c_int = null,
    gc_bytes: usize = 0,
    gc_objects: usize = 0,
    gc_threshold: usize = 1048576,
    gc_hard_cap: usize = 536870912,
    gc_collections: u64 = 0,
    gc_freed_objects: u64 = 0,
    gc_freed_bytes: u64 = 0,
    gc_roots: ?*GcRoot = null,
    gc_collecting: bool = false,
    gc_arena_blocks: ?*GcArenaBlock = null,
    gc_arena_cur: ?*GcArenaBlock = null,
    gc_arena_bytes: usize = 0,
    gc_arena_budget: i64 = -1,
    gc_arena_free: [512]?*GcObj = @splat(null),
    gc_arena_free_bytes: usize = 0,
    gc_mark_table: ?[*]?*GcObj = null,
    gc_mark_cap: usize = 0,
    gc_mark_work: ?[*]*GcObj = null,
    gc_mark_work_cap: usize = 0,
    gc_large_free: ?*GcObj = null,
    call_lock: u32 = 0,
    call_owner: u64 = 0,
    call_lock_depth: u32 = 0,
    gc_compact_policy: u8 = 0,
    tail_cap: u32 = 0,
    mem_any_shared: bool = false,
    mem_capacity: ?[*]u64 = null,
    mem_mapped: ?[*]bool = null,
    gc_index: ?[*]?*GcObj = null,
    gc_index_cap: usize = 0,
    gc_index_valid: bool = true,
    exc_index: ?[*]?*Exc = null,
    exc_index_cap: usize = 0,
    exc_index_valid: bool = true,
    exc_count: usize = 0,
    table_fill: ?[*]V = null,
    exc_sweep_next: usize = 4096,
    elem_values: ?[*]?[*]V = null,
    exc_saved_registered: bool = false,
    exc_sweep_gc_marked_only: bool = false,
    call_frame_bytes: usize = 0,
    jit_feedback: ?[*]JitFeedback = null,
    deopt_reason: u32 = 0,
    deopt_pc: u32 = 0,
    deopt_func: i32 = -1,
    import_ids: ?[*]u64 = null,
    jit_active_depth: u32 = 0,
    exc_saved_root_count: u32 = 0,
    extern_intern_keys: ?[*]u64 = null,
    extern_intern_vals: ?[*]?*GcObj = null,
    extern_intern_cap: usize = 0,
    extern_intern_count: usize = 0,
    host_root_count: u32 = 0,
    host_slot_total: usize = 0,
    call_lock_saturated: bool = false,
    extern_intern_tombs: usize = 0,
    exc_quarantine: ?[*]?*Exc = null,
    exc_quarantine_cap: usize = 0,
    exc_quarantine_head: usize = 0,
    exc_quarantine_count: usize = 0,
    call_lock_gen: u64 = 0,
    table_cap: ?[*]u64 = null,
    exc_slots: ?[*]?*Exc = null,
    exc_slot_gens: ?[*]u32 = null,
    exc_slots_cap: usize = 0,
    exc_slots_len: usize = 0,
    exc_free_slots: ?[*]u32 = null,
    exc_free_len: usize = 0,
    exc_free_cap: usize = 0,
    extern_intern_dead: usize = 0,
    extern_intern_pruned: bool = false,
    gc_coalesce_last_count: usize = 0,
    gc_coalesce_last_bytes: usize = 0,
    global_cells: ?[*]?*SharedGlobalCell = null,
    table_cells: ?[*]?*SharedTableCell = null,
    call_owner_token: u64 = 0,
    call_lock_waiters: u32 = 0,
    destroy_pending: bool = false,
    destroying: bool = false,
    extern_intern_seed: u64 = 0,
    global_cell_first: ?[*]bool = null,
    table_cell_first: ?[*]bool = null,
    life_state: u32 = 1,
    call_lock_extra: u64 = 0,
};
pub const SparseEntry = struct { key: u64 = 0, val: V = .{}, used: bool = false };
pub const SparseTable = struct {
    entries: ?[*]SparseEntry = null,
    cap: usize = 0,
    count: usize = 0,
    fill: V = .{ .lo = 0xffffffffffffffff },
    seed: u64 = 0,
};
pub const SharedGlobalCell = struct {
    refcount: u32 = 1,
    value: V = .{},
};
pub const SharedTableCell = struct {
    refcount: u32 = 1,
    data: ?[*]V = null,
    sparse: ?*SparseTable = null,
    len: u64 = 0,
    cap: u64 = 0,
    max: i64 = -1,
    fill: V = .{ .lo = 0xffffffffffffffff },
};
fn sharedCellRetain(comptime T: type, cell: *T) *T {
    var cur = @atomicLoad(u32, &cell.refcount, .seq_cst);
    while (cur != 0xffffffff) {
        const next: u32 = if (cur == 0) 0xffffffff else cur + 1;
        if (@cmpxchgWeak(u32, &cell.refcount, cur, next, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
            continue;
        }
        break;
    }
    return cell;
}
fn sharedCellRelease(comptime T: type, cell: *T) bool {
    var cur = @atomicLoad(u32, &cell.refcount, .seq_cst);
    while (true) {
        if (cur == 0 or cur == 0xffffffff) return false;
        if (@cmpxchgWeak(u32, &cell.refcount, cur, cur - 1, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
            continue;
        }
        break;
    }
    return cur == 1;
}
pub fn sharedGlobalCellCreate(value: V) ?*SharedGlobalCell {
    const raw = c.calloc(1, @sizeOf(SharedGlobalCell)) orelse return null;
    const cell: *SharedGlobalCell = @ptrCast(@alignCast(raw));
    cell.refcount = 1;
    cell.value = value;
    return cell;
}
pub fn sharedGlobalCellRetain(cell: *SharedGlobalCell) *SharedGlobalCell {
    return sharedCellRetain(SharedGlobalCell, cell);
}
pub fn sharedGlobalCellRelease(cell: *SharedGlobalCell) void {
    if (sharedCellRelease(SharedGlobalCell, cell)) c.free(cell);
}
pub fn sharedTableCellCreate(fill: V) ?*SharedTableCell {
    const raw = c.calloc(1, @sizeOf(SharedTableCell)) orelse return null;
    const cell: *SharedTableCell = @ptrCast(@alignCast(raw));
    cell.refcount = 1;
    cell.fill = fill;
    return cell;
}
pub fn sharedTableCellRetain(cell: *SharedTableCell) *SharedTableCell {
    return sharedCellRetain(SharedTableCell, cell);
}
pub fn sharedTableCellRelease(cell: *SharedTableCell) void {
    if (!sharedCellRelease(SharedTableCell, cell)) return;
    c.free(@ptrCast(cell.data));
    if (cell.sparse) |st| sparseDestroy(st);
    c.free(cell);
}
pub fn instanceGlobalValue(inst: *const Instance, idx: u32) V {
    if (idx >= inst.module.nglobals) return .{ .lo = REF_NULL_BITS };
    if (inst.global_cells) |cells| {
        if (cells[idx]) |cell| return cell.value;
    }
    if (inst.globals) |globals| return globals[idx];
    return .{ .lo = REF_NULL_BITS };
}
pub fn instanceGlobalValueChecked(inst: *const Instance, idx: u32, out: *V) bool {
    if (idx >= inst.module.nglobals) return false;
    if (inst.global_cells) |cells| {
        if (cells[idx]) |cell| {
            out.* = cell.value;
            return true;
        }
    }
    if (inst.globals) |globals| {
        out.* = globals[idx];
        return true;
    }
    return false;
}
pub fn instanceGlobalSetValueChecked(inst: *Instance, idx: u32, value: V) bool {
    if (idx >= inst.module.nglobals) return false;
    const has_cell = if (inst.global_cells) |cells| cells[idx] != null else false;
    if (!has_cell and inst.globals == null) return false;
    instanceGlobalSetValue(inst, idx, value);
    return true;
}
pub fn tableGetChecked(inst: *const Instance, idx: u32, elem: u64, out: *V) bool {
    if (idx >= inst.module.ntables) return false;
    if (elem >= instanceTableLen(inst, idx)) return false;
    if (instanceTableCell(inst, idx)) |cell| {
        if (cell.sparse) |st| {
            if (!sparseStateOk(st) or (st.cap != 0 and st.entries == null)) return false;
        } else if (cell.data != null and elem >= cell.cap) return false;
    } else if (inst.table_sparse != null and inst.table_sparse.?[idx] != null) {
        const st = inst.table_sparse.?[idx].?;
        if (!sparseStateOk(st) or (st.cap != 0 and st.entries == null)) return false;
    } else if (inst.table_data != null and inst.table_data.?[idx] != null and inst.table_cap != null and elem >= inst.table_cap.?[idx]) {
        return false;
    }
    out.* = tableGet(inst, idx, elem);
    return true;
}
pub fn instanceGlobalSetValue(inst: *Instance, idx: u32, value: V) void {
    if (idx >= inst.module.nglobals) return;
    if (inst.global_cells) |cells| {
        if (cells[idx]) |cell| cell.value = value;
    }
    if (inst.globals) |globals| globals[idx] = value;
}
pub fn instanceTableCell(inst: *const Instance, idx: u32) ?*SharedTableCell {
    if (idx >= inst.module.ntables) return null;
    if (inst.table_cells) |cells| return cells[idx];
    return null;
}
pub fn instanceGlobalCellFirst(inst: *const Instance, idx: u32) bool {
    if (idx >= inst.module.nglobals) return true;
    if (inst.global_cell_first) |flags| return flags[idx];
    const cells = inst.global_cells orelse return true;
    const cell = cells[idx] orelse return true;
    for (0..idx) |i| {
        if (cells[i] == cell) return false;
    }
    return true;
}
pub fn instanceTableCellFirst(inst: *const Instance, idx: u32) bool {
    if (idx >= inst.module.ntables) return true;
    if (inst.table_cell_first) |flags| return flags[idx];
    const cells = inst.table_cells orelse return true;
    const cell = cells[idx] orelse return true;
    for (0..idx) |i| {
        if (cells[i] == cell) return false;
    }
    return true;
}
fn cellFirstFlags(comptime T: type, cells: ?[*]?*T, n: u32) ?[*]bool {
    if (n > 16777216) return null;
    const flags = allocArray(bool, if (n == 0) 1 else n) orelse return null;
    for (0..n) |i| flags[i] = true;
    const cs = cells orelse return flags;
    var cap: usize = 64;
    while (cap < @as(usize, n) * 2 + 16) cap *= 2;
    const seen = allocArray(usize, cap) orelse {
        c.free(flags);
        return null;
    };
    defer c.free(@ptrCast(seen));
    for (0..n) |i| {
        const cell = cs[i] orelse continue;
        const key = @intFromPtr(cell);
        var h = ptrIndexHash(key);
        while (seen[h & (cap - 1)] != 0 and seen[h & (cap - 1)] != key) h += 1;
        if (seen[h & (cap - 1)] == key) {
            flags[i] = false;
        } else {
            seen[h & (cap - 1)] = key;
        }
    }
    return flags;
}
fn computeCellFirstFlags(inst: *Instance) void {
    inst.global_cell_first = cellFirstFlags(SharedGlobalCell, inst.global_cells, inst.module.nglobals);
    inst.table_cell_first = cellFirstFlags(SharedTableCell, inst.table_cells, inst.module.ntables);
}
pub fn instanceRefreshCellFirstFlags(inst: *Instance) void {
    c.free(inst.global_cell_first);
    c.free(inst.table_cell_first);
    inst.global_cell_first = null;
    inst.table_cell_first = null;
    computeCellFirstFlags(inst);
}
pub fn instanceAdoptGlobalCell(inst: *Instance, idx: u32, cell: *SharedGlobalCell) bool {
    if (idx >= inst.module.nglobals) return false;
    const cells = inst.global_cells orelse return false;
    if (cells[idx] == cell) {
        if (inst.globals) |globals| globals[idx] = cell.value;
        return true;
    }
    _ = sharedGlobalCellRetain(cell);
    if (cells[idx]) |old| sharedGlobalCellRelease(old);
    cells[idx] = cell;
    if (inst.globals) |globals| globals[idx] = cell.value;
    instanceRefreshCellFirstFlags(inst);
    return true;
}
pub fn instanceAdoptTableCell(inst: *Instance, idx: u32, cell: *SharedTableCell) bool {
    if (idx >= inst.module.ntables) return false;
    const cells = inst.table_cells orelse return false;
    if (cells[idx] == cell) {
        if (inst.table_len) |lens| lens[idx] = cell.len;
        if (inst.table_max) |maxs| maxs[idx] = cell.max;
        if (inst.table_cap) |caps| caps[idx] = cell.cap;
        if (inst.table_fill) |fills| fills[idx] = cell.fill;
        return true;
    }
    _ = sharedTableCellRetain(cell);
    if (cells[idx]) |old| {
        sharedTableCellRelease(old);
    } else {
        if (inst.table_data) |data| {
            c.free(@ptrCast(data[idx]));
            data[idx] = null;
        }
        if (inst.table_sparse) |all| {
            if (all[idx]) |st| sparseDestroy(st);
            all[idx] = null;
        }
    }
    cells[idx] = cell;
    if (inst.table_len) |lens| lens[idx] = cell.len;
    if (inst.table_max) |maxs| maxs[idx] = cell.max;
    if (inst.table_cap) |caps| caps[idx] = cell.cap;
    if (inst.table_fill) |fills| fills[idx] = cell.fill;
    instanceRefreshCellFirstFlags(inst);
    return true;
}
pub fn instanceShareGlobalCell(dst: *Instance, dst_idx: u32, src: *Instance, src_idx: u32) bool {
    if (dst_idx >= dst.module.nglobals or src_idx >= src.module.nglobals) return false;
    if (dst.module.globals == null or src.module.globals == null) return false;
    const dg = dst.module.globals.?[dst_idx];
    const sg = src.module.globals.?[src_idx];
    if (dg.type != sg.type or dg.heap != sg.heap or dg.mut != sg.mut) return false;
    if (dst.global_cells == null or src.global_cells == null) return false;
    if (dst == src and dst_idx == src_idx) return true;
    if (src.global_cells) |cells| {
        if (cells[src_idx]) |cell| return instanceAdoptGlobalCell(dst, dst_idx, cell);
    }
    const cell = sharedGlobalCellCreate(instanceGlobalValue(src, src_idx)) orelse return false;
    if (!instanceAdoptGlobalCell(src, src_idx, cell)) {
        sharedGlobalCellRelease(cell);
        return false;
    }
    const ok = instanceAdoptGlobalCell(dst, dst_idx, cell);
    sharedGlobalCellRelease(cell);
    return ok;
}
pub fn instanceShareTableCell(dst: *Instance, dst_idx: u32, src: *Instance, src_idx: u32) bool {
    if (dst_idx >= dst.module.ntables or src_idx >= src.module.ntables) return false;
    if (dst.module.tables == null or src.module.tables == null) return false;
    const dt = dst.module.tables.?[dst_idx];
    const st = src.module.tables.?[src_idx];
    if (dt.elem_type != st.elem_type or dt.elem_heap != st.elem_heap or dt.is64 != st.is64) return false;
    if (dst.table_cells == null or src.table_cells == null) return false;
    if (dst == src and dst_idx == src_idx) return true;
    {
        const src_len = instanceTableLen(src, src_idx);
        if (src_len < dt.min) return false;
        if (dt.max >= 0 and src_len > @as(u64, @intCast(dt.max))) return false;
        const src_max: i64 = if (instanceTableCell(src, src_idx)) |cell| cell.max else if (src.table_max) |maxs| maxs[src_idx] else st.max;
        if (dt.max >= 0 and (src_max < 0 or src_max > dt.max)) return false;
    }
    if (src.table_cells) |cells| {
        if (cells[src_idx]) |cell| return instanceAdoptTableCell(dst, dst_idx, cell);
    }
    const cell = sharedTableCellCreate(instanceTableFill(src, src_idx)) orelse return false;
    if (src.table_data) |data| {
        cell.data = data[src_idx];
        data[src_idx] = null;
    }
    if (src.table_sparse) |all| {
        cell.sparse = all[src_idx];
        all[src_idx] = null;
    }
    cell.len = instanceTableLen(src, src_idx);
    cell.cap = if (src.table_cap) |caps| caps[src_idx] else cell.len;
    cell.max = if (src.table_max) |maxs| maxs[src_idx] else st.max;
    if (!instanceAdoptTableCell(src, src_idx, cell)) {
        sharedTableCellRelease(cell);
        return false;
    }
    const ok = instanceAdoptTableCell(dst, dst_idx, cell);
    sharedTableCellRelease(cell);
    return ok;
}
pub fn instanceTableSparse(inst: *const Instance, idx: u32) ?*SparseTable {
    if (instanceTableCell(inst, idx)) |cell| return cell.sparse;
    if (idx >= inst.module.ntables) return null;
    if (inst.table_sparse) |all| return all[idx];
    return null;
}
pub fn instanceTableFill(inst: *const Instance, idx: u32) V {
    if (instanceTableCell(inst, idx)) |cell| return cell.fill;
    if (idx < inst.module.ntables) {
        if (inst.table_fill) |tf| return tf[idx];
    }
    return .{ .lo = REF_NULL_BITS };
}
pub fn instanceTableLen(inst: *const Instance, idx: u32) u64 {
    if (instanceTableCell(inst, idx)) |cell| return cell.len;
    if (idx >= inst.module.ntables or inst.table_len == null) return 0;
    return inst.table_len.?[idx];
}
pub fn sharedTableCellGet(cell: *const SharedTableCell, elem: u64) V {
    if (elem >= cell.len) return .{ .lo = REF_NULL_BITS };
    if (cell.sparse) |st| {
        if (st.cap == 0 or (st.cap & (st.cap - 1)) != 0 or st.cap > TABLE_SPARSE_ENTRY_MAX * 2) return st.fill;
        const entries = st.entries orelse return st.fill;
        var h: usize = @intCast(sparseHash(elem, st.seed) & (st.cap - 1));
        var probes: usize = 0;
        while (probes < st.cap and entries[h].used and entries[h].key != elem) : (probes += 1) h = (h + 1) & (st.cap - 1);
        if (probes < st.cap and entries[h].used) return entries[h].val;
        return st.fill;
    }
    if (cell.data) |data| {
        if (elem >= cell.cap) return cell.fill;
        return data[@as(usize, @intCast(elem))];
    }
    return cell.fill;
}
pub fn sharedTableCellSet(cell: *SharedTableCell, elem: u64, val: V) bool {
    if (elem >= cell.len) return false;
    if (cell.sparse) |st| return sparseSet(st, elem, val);
    if (cell.data) |data| {
        if (elem >= cell.cap) return false;
        data[@as(usize, @intCast(elem))] = val;
        return true;
    }
    if (val.lo == cell.fill.lo and val.hi == cell.fill.hi) return true;
    if (!sharedTableCellConvertSparse(cell)) return false;
    return sparseSet(cell.sparse.?, elem, val);
}
pub fn sharedTableCellConvertSparse(cell: *SharedTableCell) bool {
    if (cell.sparse != null) return true;
    const st = sparseCreate(cell.fill) orelse return false;
    if (cell.data) |arr| {
        if (cell.len > cell.cap or cell.len > TABLE_DENSE_MAX) {
            sparseDestroy(st);
            return false;
        }
        var i: u64 = 0;
        while (i < cell.len) : (i += 1) {
            const v = arr[@as(usize, @intCast(i))];
            if (v.lo == cell.fill.lo and v.hi == cell.fill.hi) continue;
            if (!sparseSet(st, i, v)) {
                sparseDestroy(st);
                return false;
            }
        }
        c.free(@ptrCast(arr));
        cell.data = null;
    }
    cell.cap = 0;
    cell.sparse = st;
    return true;
}
pub fn sharedTableCellGrow(cell: *SharedTableCell, delta: u64, init: V, max_len_in: u64) ?u64 {
    const old = cell.len;
    const max_len: u64 = if (cell.max >= 0) @min(max_len_in, @as(u64, @intCast(cell.max))) else max_len_in;
    if (delta > max_len or old > max_len - delta) return null;
    if (delta == 0) return old;
    const new_len = old + delta;
    if (new_len > TABLE_DENSE_MAX and cell.sparse == null) {
        if (!sharedTableCellConvertSparse(cell)) return null;
    }
    if (cell.sparse) |st| {
        if (init.lo != st.fill.lo or init.hi != st.fill.hi) {
            if (delta > TABLE_SPARSE_ENTRY_MAX) return null;
            if (!sparseReserve(st, @intCast(delta))) return null;
            var i: u64 = 0;
            while (i < delta) : (i += 1) {
                if (!sparseSet(st, old + i, init)) {
                    sparseDeleteRange(st, old, old + i);
                    return null;
                }
            }
        }
        cell.len = new_len;
        return old;
    }
    const had_data = cell.data != null;
    if (new_len > cell.cap or !had_data) {
        var ncap: u64 = @max(new_len, @max(@as(u64, 16), cell.cap *| 2));
        if (ncap > TABLE_DENSE_MAX) ncap = TABLE_DENSE_MAX;
        if (ncap > max_len and max_len >= new_len) ncap = @max(new_len, max_len);
        const nd = growArray(V, cell.data, @intCast(ncap)) orelse blk: {
            const exact = growArray(V, cell.data, @intCast(new_len)) orelse return null;
            cell.cap = new_len;
            break :blk exact;
        };
        cell.data = nd;
        if (cell.cap < new_len) cell.cap = ncap;
    }
    const nd = cell.data orelse return null;
    if (!had_data) {
        var j: u64 = 0;
        while (j < old) : (j += 1) nd[@as(usize, @intCast(j))] = cell.fill;
    }
    var i: u64 = old;
    while (i < new_len) : (i += 1) nd[@as(usize, @intCast(i))] = init;
    cell.len = new_len;
    return old;
}
pub const TABLE_DENSE_MAX: u64 = 4194304;
pub const TABLE_SPARSE_MAX: u64 = 1 << 48;
pub const TABLE_SPARSE_ENTRY_MAX: usize = 4194304;

pub const SharedWaiter = struct {
    addr: u64 = 0,
    woken: bool = false,
    cond: [128]u8 align(8) = @splat(0),
    next: ?*SharedWaiter = null,
    bucket: u32 = 0,
};
pub const SharedMemory = struct {
    data: ?[*]u8 = null,
    len: u64 = 0,
    max_pages: i64 = -1,
    capacity: u64 = 0,
    mapped: bool = false,
    refcount: u32 = 1,
    mutex: [128]u8 align(8) = @splat(0),
    waiters: ?*SharedWaiter = null,
    waiter_count: u32 = 0,
    native_waiter_count: u32 = 0,
    native_wait_failed: u32 = 0,
    native_wait_addrs: [64]u64 = @splat(0),
    native_wait_counts: [64]u32 = @splat(0),
    native_wait_used: [64]bool = @splat(false),
    native_wake_credits: [64]u32 = @splat(0),
    waiter_buckets: [64]?*SharedWaiter = @splat(null),
};
const is_windows = builtin.os.tag == .windows;
const futex_nr: c_long = switch (builtin.cpu.arch) {
    .x86_64 => 202,
    .aarch64, .riscv64, .loongarch64 => 98,
    .arm, .x86 => 240,
    else => 0,
};
const use_futex = builtin.os.tag == .linux and futex_nr != 0;
const is_darwin = builtin.os.tag == .macos or builtin.os.tag == .ios or builtin.os.tag == .tvos or builtin.os.tag == .watchos or builtin.os.tag == .visionos;
const use_ulock = is_darwin;
const use_waitaddr = builtin.os.tag == .windows;
extern "c" fn syscall(num: c_long, ...) c_long;
extern "c" fn __errno_location() *c_int;
extern "c" fn pthread_mutex_init(mutex: *anyopaque, attr: ?*anyopaque) c_int;
extern "c" fn pthread_mutex_destroy(mutex: *anyopaque) c_int;
extern "c" fn pthread_mutex_lock(mutex: *anyopaque) c_int;
extern "c" fn pthread_mutex_unlock(mutex: *anyopaque) c_int;
extern "c" fn pthread_cond_init(cond: *anyopaque, attr: ?*anyopaque) c_int;
extern "c" fn pthread_cond_destroy(cond: *anyopaque) c_int;
extern "c" fn pthread_cond_signal(cond: *anyopaque) c_int;
extern "c" fn pthread_cond_wait(cond: *anyopaque, mutex: *anyopaque) c_int;
extern "c" fn pthread_cond_timedwait(cond: *anyopaque, mutex: *anyopaque, abstime: *const abi.c.Timespec) c_int;
extern "c" fn mmap(addr: ?*anyopaque, len: usize, prot: c_int, flags: c_int, fd: c_int, offset: i64) ?*anyopaque;
extern "c" fn munmap(addr: ?*anyopaque, len: usize) c_int;
extern "c" fn mprotect(addr: ?*anyopaque, len: usize, prot: c_int) c_int;
extern "kernel32" fn InitializeSRWLock(lock: *anyopaque) void;
extern "kernel32" fn AcquireSRWLockExclusive(lock: *anyopaque) void;
extern "kernel32" fn ReleaseSRWLockExclusive(lock: *anyopaque) void;
extern "kernel32" fn InitializeConditionVariable(cond: *anyopaque) void;
extern "kernel32" fn WakeConditionVariable(cond: *anyopaque) void;
extern "kernel32" fn SleepConditionVariableSRW(cond: *anyopaque, lock: *anyopaque, ms: u32, flags: u32) c_int;
extern "kernel32" fn GetTickCount64() u64;
extern "c" fn __ulock_wait(operation: u32, addr: *anyopaque, value: u64, timeout_us: u32) c_int;
extern "c" fn __ulock_wake(operation: u32, addr: *anyopaque, wake_value: u64) c_int;
extern "c" fn __error() *c_int;
extern "kernel32" fn WaitOnAddress(address: *anyopaque, compare: *const anyopaque, size: usize, timeout_ms: u32) c_int;
extern "kernel32" fn WakeByAddressSingle(address: *anyopaque) void;
extern "kernel32" fn GetLastError() u32;
extern "kernel32" fn Sleep(ms: u32) void;
extern "c" fn pthread_self() usize;
extern "c" fn pthread_kill(thread: usize, sig: c_int) c_int;
extern "kernel32" fn OpenThread(access: u32, inherit: c_int, thread_id: u32) ?*anyopaque;
extern "kernel32" fn GetExitCodeThread(thread: *anyopaque, code: *u32) c_int;
extern "kernel32" fn CloseHandle(handle: *anyopaque) c_int;
extern "c" fn nanosleep(req: *const abi.c.Timespec, rem: ?*abi.c.Timespec) c_int;
extern "c" fn sched_yield() c_int;
extern "kernel32" fn GetCurrentThreadId() u32;
extern "kernel32" fn VirtualAlloc(addr: ?*anyopaque, size: usize, alloc_type: u32, protect: u32) ?*anyopaque;
extern "kernel32" fn VirtualFree(addr: ?*anyopaque, size: usize, free_type: u32) c_int;
fn reserveMemory(capacity: u64) ?*anyopaque {
    if (capacity == 0 or capacity > 281474976710656 or capacity > @as(u64, @intCast(@as(usize, @bitCast(@as(isize, -1)))))) return null;
    if (comptime is_windows) return VirtualAlloc(null, @intCast(capacity), 0x2000, 0x01);
    const map_flags: c_int = switch (builtin.os.tag) {
        .linux => 0x22,
        .macos, .ios, .tvos, .watchos, .visionos => 0x1002,
        else => return null,
    };
    const ptr = mmap(null, @intCast(capacity), 0, map_flags, -1, 0) orelse return null;
    if (@intFromPtr(ptr) == @as(usize, @bitCast(@as(isize, -1)))) return null;
    return ptr;
}
fn commitMemory(ptr: *anyopaque, len: u64) bool {
    if (len == 0) return true;
    if (len > @as(u64, @intCast(@as(usize, @bitCast(@as(isize, -1)))))) return false;
    if (comptime is_windows) return VirtualAlloc(ptr, @intCast(len), 0x1000, 0x04) != null;
    return mprotect(ptr, @intCast(len), 3) == 0;
}
fn commitMemoryRange(base: [*]u8, offset: u64, len: u64) bool {
    if (len == 0) return true;
    if (offset > @as(u64, @intCast(@as(usize, @bitCast(@as(isize, -1)))))) return false;
    return commitMemory(@ptrCast(base + @as(usize, @intCast(offset))), len);
}
fn releaseMemory(ptr: *anyopaque, capacity: u64) void {
    if (comptime is_windows) {
        _ = VirtualFree(ptr, 0, 0x8000);
    } else {
        const clamped: u64 = @min(capacity, @as(u64, @intCast(@as(usize, @bitCast(@as(isize, -1))))));
        _ = munmap(ptr, @intCast(clamped));
    }
}
fn currentThreadId() u64 {
    const tid: u64 = if (comptime is_windows) GetCurrentThreadId() else @intCast(pthread_self());
    return if (tid == 0) 0xffffffffffffffff else tid;
}
fn callLockPause(yields: u32) void {
    if (yields < 100) {
        if (comptime is_windows) {
            Sleep(0);
        } else {
            _ = sched_yield();
        }
        return;
    }
    if (comptime is_windows) {
        Sleep(1);
    } else {
        const ts = abi.c.Timespec{ .sec = 0, .nsec = 1000000 };
        _ = nanosleep(&ts, null);
    }
}
const native_u64_atomic = @sizeOf(usize) >= 8;
var atomic_u64_lock: u32 = 0;
fn atomicU64Lock() void {
    var yields: u32 = 0;
    while (@atomicRmw(u32, &atomic_u64_lock, .Xchg, 1, .seq_cst) != 0) {
        callLockPause(yields);
        yields +|= 1;
    }
}
fn atomicU64Unlock() void {
    @atomicStore(u32, &atomic_u64_lock, 0, .seq_cst);
}
fn atomicLoadU64(ptr: *const u64) u64 {
    if (comptime native_u64_atomic) return @atomicLoad(u64, @constCast(ptr), .seq_cst);
    atomicU64Lock();
    defer atomicU64Unlock();
    return @as(*align(1) const u64, @ptrCast(ptr)).*;
}
fn atomicStoreU64(ptr: *u64, value: u64) void {
    if (comptime native_u64_atomic) {
        @atomicStore(u64, ptr, value, .seq_cst);
        return;
    }
    atomicU64Lock();
    defer atomicU64Unlock();
    @as(*align(1) u64, @ptrCast(ptr)).* = value;
}
fn atomicCmpxchgU64(ptr: *u64, expected: u64, replacement: u64) ?u64 {
    if (comptime native_u64_atomic) return @cmpxchgStrong(u64, ptr, expected, replacement, .seq_cst, .seq_cst);
    atomicU64Lock();
    defer atomicU64Unlock();
    const cur = @as(*align(1) u64, @ptrCast(ptr)).*;
    if (cur != expected) return cur;
    @as(*align(1) u64, @ptrCast(ptr)).* = replacement;
    return null;
}
fn atomicRmwU64(ptr: *u64, group: u32, operand: u64) u64 {
    if (comptime native_u64_atomic) {
        return switch (group) {
            0 => @atomicRmw(u64, ptr, .Add, operand, .seq_cst),
            1 => @atomicRmw(u64, ptr, .Sub, operand, .seq_cst),
            2 => @atomicRmw(u64, ptr, .And, operand, .seq_cst),
            3 => @atomicRmw(u64, ptr, .Or, operand, .seq_cst),
            4 => @atomicRmw(u64, ptr, .Xor, operand, .seq_cst),
            else => @atomicRmw(u64, ptr, .Xchg, operand, .seq_cst),
        };
    }
    atomicU64Lock();
    defer atomicU64Unlock();
    const cur = @as(*align(1) u64, @ptrCast(ptr)).*;
    @as(*align(1) u64, @ptrCast(ptr)).* = switch (group) {
        0 => cur +% operand,
        1 => cur -% operand,
        2 => cur & operand,
        3 => cur | operand,
        4 => cur ^ operand,
        else => operand,
    };
    return cur;
}
var next_instance_gen: u64 = 0;
var next_thread_token: u64 = 0;
threadlocal var call_lock_thread_token: u64 = 0;
fn callLockThreadToken() u64 {
    if (call_lock_thread_token == 0) {
        var token = atomicRmwU64(&next_thread_token, 0, 1) + 1;
        if (token == 0) token = atomicRmwU64(&next_thread_token, 0, 1) + 1;
        call_lock_thread_token = token;
    }
    return call_lock_thread_token;
}
const CallLockHeld = struct { inst: ?*Instance = null, gen: u64 = 0 };
threadlocal var call_lock_held: [256]CallLockHeld = @splat(.{});
fn callLockHeldFind(inst: *Instance) ?usize {
    for (0..call_lock_held.len) |i| {
        if (call_lock_held[i].inst == inst and call_lock_held[i].gen == inst.call_lock_gen) return i;
    }
    return null;
}
fn callLockHeldAdd(inst: *Instance) void {
    if (callLockHeldFind(inst) != null) return;
    for (0..call_lock_held.len) |i| {
        if (call_lock_held[i].inst == null or call_lock_held[i].inst == inst) {
            call_lock_held[i] = .{ .inst = inst, .gen = inst.call_lock_gen };
            return;
        }
    }
}
fn callLockHeldRemove(inst: *Instance) void {
    for (0..call_lock_held.len) |i| {
        if (call_lock_held[i].inst == inst and call_lock_held[i].gen == inst.call_lock_gen) call_lock_held[i] = .{};
    }
}
fn callLockReentrant(inst: *Instance) bool {
    if (callLockHeldFind(inst) != null) return true;
    const token = atomicLoadU64(&inst.call_owner_token);
    return token != 0 and token == callLockThreadToken();
}
const LIFE_DESTROYING: u32 = 0x80000000;
const LIFE_COUNT_MASK: u32 = 0x7fffffff;
fn instanceLifeRetain(inst: *Instance) void {
    var cur = @atomicLoad(u32, &inst.life_state, .seq_cst);
    while (true) {
        if (cur == LIFE_DESTROYING) return;
        if ((cur & LIFE_COUNT_MASK) == LIFE_COUNT_MASK) return;
        if (@cmpxchgWeak(u32, &inst.life_state, cur, cur + 1, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
            continue;
        }
        return;
    }
}
fn instanceLifeRelease(inst: *Instance) void {
    var cur = @atomicLoad(u32, &inst.life_state, .seq_cst);
    while (true) {
        if ((cur & LIFE_COUNT_MASK) == 0) return;
        const next = cur - 1;
        if (@cmpxchgWeak(u32, &inst.life_state, cur, next, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
            continue;
        }
        if (next == LIFE_DESTROYING) destroyInstanceFinal(inst);
        return;
    }
}
fn callLockOwnerDead(inst: *Instance) bool {
    const owner = atomicLoadU64(&inst.call_owner);
    if (owner == 0) return false;
    if (comptime is_windows) {
        if (owner > 0xffffffff) return false;
        const handle = OpenThread(0x0040, 0, @intCast(owner)) orelse return true;
        defer _ = CloseHandle(handle);
        var code: u32 = 259;
        if (GetExitCodeThread(handle, &code) == 0) return false;
        return code != 259;
    }
    return pthread_kill(@intCast(owner), 0) == 3;
}
fn callLockStealDead(inst: *Instance) bool {
    const token = atomicLoadU64(&inst.call_owner_token);
    if (token == 0 or token == callLockThreadToken()) return false;
    if (!callLockOwnerDead(inst)) return false;
    if (atomicCmpxchgU64(&inst.call_owner_token, token, callLockThreadToken()) != null) return false;
    atomicStoreU64(&inst.call_owner, currentThreadId());
    inst.call_lock_depth = 1;
    inst.call_lock_extra = 0;
    inst.call_lock_saturated = false;
    inst.depth = 0;
    inst.call_frame_bytes = 0;
    inst.gc_collecting = false;
    @atomicStore(u32, &inst.jit_active_depth, 0, .seq_cst);
    var kept: ?*GcRoot = null;
    var kept_tail: ?*GcRoot = null;
    var host_roots: u32 = 0;
    var host_slots: usize = 0;
    var exc_saved_roots: u32 = 0;
    var root = inst.gc_roots;
    var guard: usize = 0;
    while (root) |r| {
        if (guard >= 1048576) break;
        guard += 1;
        const next = r.next;
        if (r.owned) {
            r.prev = kept_tail;
            r.next = null;
            if (kept_tail) |tail| {
                tail.next = r;
            } else {
                kept = r;
            }
            kept_tail = r;
            if (r.host) {
                host_roots += 1;
                host_slots +|= r.host_slots_registered;
            }
            if (r.exc_saved != null and exc_saved_roots != 0xffffffff) exc_saved_roots += 1;
        } else {
            r.next = null;
            r.prev = null;
            r.in_list = false;
            r.owner = null;
            r.host_slots_registered = 0;
        }
        root = next;
    }
    inst.gc_roots = kept;
    inst.host_root_count = host_roots;
    inst.host_slot_total = host_slots;
    inst.exc_saved_root_count = exc_saved_roots;
    var obj = inst.gc_list;
    guard = 0;
    while (obj) |o| {
        if (guard >= 268435456) break;
        guard += 1;
        o.marked = false;
        obj = o.next;
    }
    var exc = inst.exc_list;
    guard = 0;
    while (exc) |e| {
        if (guard >= 8388608) break;
        guard += 1;
        e.marked = false;
        exc = e.next;
    }
    callLockHeldAdd(inst);
    return true;
}
fn callLockAcquireRaw(inst: *Instance) void {
    var yields: u32 = 0;
    while (@atomicRmw(u32, &inst.call_lock, .Xchg, 1, .seq_cst) != 0) {
        callLockPause(yields);
        yields +|= 1;
    }
    atomicStoreU64(&inst.call_owner, currentThreadId());
    atomicStoreU64(&inst.call_owner_token, callLockThreadToken());
    inst.call_lock_depth = 1;
    inst.call_lock_extra = 0;
    inst.call_lock_saturated = false;
    callLockHeldAdd(inst);
}
fn callLockReleaseRaw(inst: *Instance) void {
    callLockHeldRemove(inst);
    inst.call_lock_depth = 0;
    inst.call_lock_extra = 0;
    inst.call_lock_saturated = false;
    atomicStoreU64(&inst.call_owner, 0);
    atomicStoreU64(&inst.call_owner_token, 0);
    @atomicStore(u32, &inst.call_lock, 0, .seq_cst);
}
fn callLockDepthInc(inst: *Instance) void {
    if (inst.call_lock_depth == 0xffffffff) {
        inst.call_lock_extra +|= 1;
        if (inst.call_lock_extra == 0xffffffffffffffff) inst.call_lock_saturated = true;
    } else {
        inst.call_lock_depth += 1;
    }
}
pub fn instanceCallLock(inst: *Instance) void {
    if (callLockReentrant(inst)) {
        callLockDepthInc(inst);
        return;
    }
    instanceLifeRetain(inst);
    var spins: u32 = 0;
    var yields: u32 = 0;
    var counted_waiter = false;
    while (@atomicRmw(u32, &inst.call_lock, .Xchg, 1, .seq_cst) != 0) {
        if (!counted_waiter) counted_waiter = waiterInc(&inst.call_lock_waiters);
        spins += 1;
        if (spins > 1000) {
            callLockPause(yields);
            yields +|= 1;
            spins = 0;
            if (yields % 1024 == 0 and callLockStealDead(inst)) {
                if (counted_waiter) waiterDec(&inst.call_lock_waiters);
                return;
            }
        }
    }
    if (counted_waiter) waiterDec(&inst.call_lock_waiters);
    atomicStoreU64(&inst.call_owner, currentThreadId());
    atomicStoreU64(&inst.call_owner_token, callLockThreadToken());
    inst.call_lock_depth = 1;
    inst.call_lock_extra = 0;
    inst.call_lock_saturated = false;
    callLockHeldAdd(inst);
}
pub fn instanceCallLockTry(inst: *Instance, max_yields: u32) bool {
    if (callLockReentrant(inst)) {
        callLockDepthInc(inst);
        return true;
    }
    instanceLifeRetain(inst);
    var yields: u32 = 0;
    while (true) {
        if (@atomicRmw(u32, &inst.call_lock, .Xchg, 1, .seq_cst) == 0) {
            atomicStoreU64(&inst.call_owner, currentThreadId());
            atomicStoreU64(&inst.call_owner_token, callLockThreadToken());
            inst.call_lock_depth = 1;
            inst.call_lock_extra = 0;
            inst.call_lock_saturated = false;
            callLockHeldAdd(inst);
            return true;
        }
        if (yields >= max_yields) {
            if (callLockStealDead(inst)) return true;
            instanceLifeRelease(inst);
            return false;
        }
        callLockPause(yields);
        yields += 1;
    }
}
pub fn instanceCallUnlock(inst: *Instance) void {
    if (!callLockReentrant(inst)) return;
    if (inst.call_lock_extra > 0) {
        inst.call_lock_extra -= 1;
        if (inst.call_lock_extra == 0) inst.call_lock_saturated = false;
        return;
    }
    if (inst.call_lock_saturated) return;
    if (inst.call_lock_depth == 0) return;
    inst.call_lock_depth -= 1;
    if (inst.call_lock_depth != 0) return;
    const pending = @atomicLoad(bool, &inst.destroy_pending, .seq_cst) and !@atomicLoad(bool, &inst.destroying, .seq_cst);
    callLockHeldRemove(inst);
    atomicStoreU64(&inst.call_owner, 0);
    atomicStoreU64(&inst.call_owner_token, 0);
    @atomicStore(u32, &inst.call_lock, 0, .seq_cst);
    if (pending) destroyInstance(inst);
    instanceLifeRelease(inst);
}
pub fn instanceCallLockWaiters(inst: *const Instance) u32 {
    return @atomicLoad(u32, &@constCast(inst).call_lock_waiters, .seq_cst);
}
pub fn instanceDestroyPending(inst: *const Instance) bool {
    return @atomicLoad(bool, &@constCast(inst).destroy_pending, .seq_cst);
}

fn waiterInc(ptr: *u32) bool {
    var cur = @atomicLoad(u32, ptr, .seq_cst);
    while (cur != 0xffffffff) {
        if (@cmpxchgWeak(u32, ptr, cur, cur + 1, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
            continue;
        }
        return true;
    }
    return false;
}
fn waiterDec(ptr: *u32) void {
    var cur = @atomicLoad(u32, ptr, .seq_cst);
    while (cur != 0) {
        if (@cmpxchgWeak(u32, ptr, cur, cur - 1, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
            continue;
        }
        return;
    }
}
fn smLock(sm: *SharedMemory) void {
    if (comptime is_windows) {
        AcquireSRWLockExclusive(@ptrCast(&sm.mutex));
    } else {
        _ = pthread_mutex_lock(@ptrCast(&sm.mutex));
    }
}
fn smUnlock(sm: *SharedMemory) void {
    if (comptime is_windows) {
        ReleaseSRWLockExclusive(@ptrCast(&sm.mutex));
    } else {
        _ = pthread_mutex_unlock(@ptrCast(&sm.mutex));
    }
}
pub fn sharedRetain(sm: *SharedMemory) *SharedMemory {
    var cur = @atomicLoad(u32, &sm.refcount, .seq_cst);
    while (cur != 0xffffffff) {
        const next: u32 = if (cur == 0) 0xffffffff else cur + 1;
        if (@cmpxchgWeak(u32, &sm.refcount, cur, next, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
        } else break;
    }
    return sm;
}
pub fn sharedRelease(sm: *SharedMemory) void {
    var cur = @atomicLoad(u32, &sm.refcount, .seq_cst);
    while (true) {
        if (cur == 0 or cur == 0xffffffff) return;
        if (@cmpxchgWeak(u32, &sm.refcount, cur, cur - 1, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
            continue;
        }
        break;
    }
    if (cur != 1) return;
    if (comptime !is_windows) _ = pthread_mutex_destroy(@ptrCast(&sm.mutex));
    if (sm.data) |data| {
        if (sm.mapped) {
            releaseMemory(@ptrCast(data), sm.capacity);
        } else {
            c.free(data);
        }
    }
    c.free(sm);
}
pub fn sharedCreate(pages: u64, max_pages: i64) ?*SharedMemory {
    if (max_pages < 0) return null;
    const max_u: u64 = @intCast(max_pages);
    if (pages > max_u) return null;
    var capacity: u64 = @min(max_u, 4194304) * 65536;
    if (capacity < 65536) capacity = 65536;
    if (pages > 4194304) return null;
    if (pages * 65536 > capacity) capacity = pages * 65536;
    const raw = c.calloc(1, @sizeOf(SharedMemory)) orelse return null;
    const sm: *SharedMemory = @ptrCast(@alignCast(raw));
    sm.max_pages = max_pages;
    sm.capacity = capacity;
    sm.refcount = 1;
    if (comptime is_windows) {
        InitializeSRWLock(@ptrCast(&sm.mutex));
    } else {
        if (pthread_mutex_init(@ptrCast(&sm.mutex), null) != 0) {
            c.free(sm);
            return null;
        }
    }
    {
        var reserve: u64 = capacity;
        while (reserve >= pages * 65536 and reserve >= 65536) {
            if (reserveMemory(reserve)) |ptr| {
                if (commitMemory(ptr, pages * 65536)) {
                    sm.data = @ptrCast(ptr);
                    sm.mapped = true;
                    sm.capacity = reserve;
                    break;
                }
                releaseMemory(ptr, reserve);
            }
            if (reserve <= pages * 65536 or reserve <= 65536) break;
            reserve = @max(@max(pages * 65536, 65536), reserve / 2);
        }
    }
    if (sm.data == null) {
        if (pages > 32768) {
            if (comptime !is_windows) _ = pthread_mutex_destroy(@ptrCast(&sm.mutex));
            c.free(sm);
            return null;
        }
        const alloc_cap: u64 = @min(capacity, 2 * 1024 * 1024 * 1024);
        sm.data = allocArray(u8, @intCast(alloc_cap)) orelse {
            if (comptime !is_windows) _ = pthread_mutex_destroy(@ptrCast(&sm.mutex));
            c.free(sm);
            return null;
        };
        sm.capacity = alloc_cap;
        sm.mapped = false;
    }
    atomicStoreU64(&sm.len, pages * 65536);
    return sm;
}
pub fn sharedGrow(sm: *SharedMemory, delta: u64) i64 {
    if (sm.data == null) return -1;
    smLock(sm);
    defer smUnlock(sm);
    const old_len = atomicLoadU64(&sm.len);
    if (old_len % 65536 != 0) return -1;
    const old_pages = old_len / 65536;
    const max_u: u64 = if (sm.max_pages < 0) 0 else @intCast(sm.max_pages);
    if (delta > max_u or old_pages > max_u or delta > max_u - old_pages) return -1;
    if (old_pages + delta > 4194304) return -1;
    const new_len = (old_pages + delta) * 65536;
    if (new_len > sm.capacity) return -1;
    if (delta == 0) return @intCast(old_pages);
    if (sm.mapped) {
        if (!commitMemoryRange(sm.data.?, old_len, new_len - old_len)) return -1;
    } else {
        _ = c.memset(sm.data.? + @as(usize, @intCast(old_len)), 0, @intCast(new_len - old_len));
    }
    atomicStoreU64(&sm.len, new_len);
    return @intCast(old_pages);
}
pub fn syncSharedMemories(inst: *Instance) void {
    const shared = inst.mem_shared orelse return;
    if (inst.mem_data == null or inst.mem_len == null) return;
    if (inst.module.nmems > 16777216) return;
    for (0..inst.module.nmems) |i| {
        if (shared[i]) |sm| {
            inst.mem_data.?[i] = sm.data;
            inst.mem_len.?[i] = atomicLoadU64(&sm.len);
        }
    }
}
fn atomicLoadSize(data: [*]u8, eff: u64, size: u32) u64 {
    const ptr = data + @as(usize, @intCast(eff));
    return switch (size) {
        1 => @atomicLoad(u8, &ptr[0], .seq_cst),
        2 => @atomicLoad(u16, @as(*u16, @ptrCast(@alignCast(ptr))), .seq_cst),
        4 => @atomicLoad(u32, @as(*u32, @ptrCast(@alignCast(ptr))), .seq_cst),
        else => atomicLoadU64(@as(*u64, @ptrCast(@alignCast(ptr)))),
    };
}
fn atomicStoreSize(data: [*]u8, eff: u64, size: u32, value: u64) void {
    const ptr = data + @as(usize, @intCast(eff));
    switch (size) {
        1 => @atomicStore(u8, &ptr[0], @truncate(value), .seq_cst),
        2 => @atomicStore(u16, @as(*u16, @ptrCast(@alignCast(ptr))), @truncate(value), .seq_cst),
        4 => @atomicStore(u32, @as(*u32, @ptrCast(@alignCast(ptr))), @truncate(value), .seq_cst),
        else => atomicStoreU64(@as(*u64, @ptrCast(@alignCast(ptr))), value),
    }
}
fn atomicRmwTyped(comptime T: type, ptr: *T, group: u32, operand: u64) u64 {
    const value: T = @truncate(operand);
    return switch (group) {
        0 => @atomicRmw(T, ptr, .Add, value, .seq_cst),
        1 => @atomicRmw(T, ptr, .Sub, value, .seq_cst),
        2 => @atomicRmw(T, ptr, .And, value, .seq_cst),
        3 => @atomicRmw(T, ptr, .Or, value, .seq_cst),
        4 => @atomicRmw(T, ptr, .Xor, value, .seq_cst),
        else => @atomicRmw(T, ptr, .Xchg, value, .seq_cst),
    };
}
fn atomicRmwSize(data: [*]u8, eff: u64, size: u32, group: u32, operand: u64) u64 {
    const ptr = data + @as(usize, @intCast(eff));
    return switch (size) {
        1 => atomicRmwTyped(u8, &ptr[0], group, operand),
        2 => atomicRmwTyped(u16, @as(*u16, @ptrCast(@alignCast(ptr))), group, operand),
        4 => atomicRmwTyped(u32, @as(*u32, @ptrCast(@alignCast(ptr))), group, operand),
        else => atomicRmwU64(@as(*u64, @ptrCast(@alignCast(ptr))), group, operand),
    };
}
fn atomicCmpxchgSize(data: [*]u8, eff: u64, size: u32, expected: u64, replacement: u64) u64 {
    const ptr = data + @as(usize, @intCast(eff));
    return switch (size) {
        1 => if (@cmpxchgStrong(u8, &ptr[0], @truncate(expected), @truncate(replacement), .seq_cst, .seq_cst)) |old| old else expected & 0xff,
        2 => if (@cmpxchgStrong(u16, @as(*u16, @ptrCast(@alignCast(ptr))), @truncate(expected), @truncate(replacement), .seq_cst, .seq_cst)) |old| old else expected & 0xffff,
        4 => if (@cmpxchgStrong(u32, @as(*u32, @ptrCast(@alignCast(ptr))), @truncate(expected), @truncate(replacement), .seq_cst, .seq_cst)) |old| old else expected & 0xffffffff,
        else => if (atomicCmpxchgU64(@as(*u64, @ptrCast(@alignCast(ptr))), expected, replacement)) |old| old else expected,
    };
}
fn futexWakeWord(sm: *SharedMemory, addr: u64, count: u32) u32 {
    if (comptime !use_futex) return 0;
    const sm_len = atomicLoadU64(&sm.len);
    if (addr % 4 != 0 or addr > sm_len or 4 > sm_len - addr) return 0;
    const ptr: *u32 = @ptrCast(@alignCast(sm.data.? + @as(usize, @intCast(addr))));
    const rc = syscall(futex_nr, @intFromPtr(ptr), @as(c_int, 1), @as(c_int, @intCast(@min(count, 0x7fffffff))), @as(usize, 0), @as(usize, 0), @as(usize, 0));
    if (rc <= 0) return 0;
    return @intCast(rc);
}
fn futexWaitWord(ptr: *u32, expected: u32, timeout_ns: i64) i32 {
    var remain: i64 = timeout_ns;
    while (true) {
        var ts: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
        if (remain > 0) {
            ts.sec = @divTrunc(remain, 1000000000);
            ts.nsec = @mod(remain, 1000000000);
        }
        var start: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
        if (remain > 0) _ = abi.c.clock_gettime(1, &start);
        const rc = syscall(futex_nr, @intFromPtr(ptr), @as(c_int, 0), @as(c_int, @bitCast(expected)), if (timeout_ns < 0) @as(usize, 0) else @intFromPtr(&ts), @as(usize, 0), @as(usize, 0));
        if (rc == 0) return 0;
        const err_no = __errno_location().*;
        if (err_no == 11) return 1;
        if (err_no == 110) return 2;
        if (err_no != 4) return 2;
        if (timeout_ns < 0) continue;
        var now: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
        _ = abi.c.clock_gettime(1, &now);
        const elapsed: i64 = (now.sec - start.sec) * 1000000000 + (now.nsec - start.nsec);
        remain -= elapsed;
        if (remain <= 0) return 2;
    }
}

fn nativeWaitRegister(sm: *SharedMemory, addr: u64) usize {
    smLock(sm);
    defer smUnlock(sm);
    for (0..64) |i| {
        if (sm.native_wait_used[i] and sm.native_wait_addrs[i] == addr) {
            if (sm.native_wait_counts[i] == 0xffffffff) return 64;
            sm.native_wait_counts[i] += 1;
            return i;
        }
    }
    for (0..64) |i| {
        if (!sm.native_wait_used[i]) {
            sm.native_wait_used[i] = true;
            sm.native_wait_addrs[i] = addr;
            sm.native_wait_counts[i] = 1;
            @atomicStore(u32, &sm.native_wake_credits[i], 0, .seq_cst);
            return i;
        }
    }
    return 64;
}
fn nativeWaitUnregister(sm: *SharedMemory, idx: usize) void {
    if (idx >= 64) return;
    smLock(sm);
    defer smUnlock(sm);
    if (sm.native_wait_counts[idx] > 0) sm.native_wait_counts[idx] -= 1;
    if (sm.native_wait_counts[idx] == 0) {
        @atomicStore(u32, &sm.native_wake_credits[idx], 0, .seq_cst);
        sm.native_wait_used[idx] = false;
        sm.native_wait_addrs[idx] = 0;
    }
}
fn nativeWaitClaim(sm: *SharedMemory, idx: usize) bool {
    if (idx >= 64) return false;
    while (true) {
        const credits = @atomicLoad(u32, &sm.native_wake_credits[idx], .seq_cst);
        if (credits == 0) return false;
        if (@cmpxchgWeak(u32, &sm.native_wake_credits[idx], credits, credits - 1, .seq_cst, .seq_cst) == null) return true;
    }
}
fn nativeWakeWord(sm: *SharedMemory, addr: u64, count: u32) u32 {
    if (sm.data == null) return 0;
    if (comptime use_futex) return futexWakeWord(sm, addr, count);
    if (count == 0) return 0;
    const sm_len = atomicLoadU64(&sm.len);
    if (addr % 4 != 0 or addr > sm_len or 4 > sm_len - addr) return 0;
    const ptr: *anyopaque = @ptrCast(sm.data.? + @as(usize, @intCast(addr)));
    if (comptime use_ulock) {
        var woken: u32 = 0;
        while (woken < count) {
            if (__ulock_wake(1, ptr, 0) == 0) {
                woken += 1;
                continue;
            }
            if (8 <= sm_len - addr and __ulock_wake(5, ptr, 0) == 0) {
                woken += 1;
                continue;
            }
            break;
        }
        return woken;
    }
    if (comptime use_waitaddr) {
        const cap = @atomicLoad(u32, &sm.native_waiter_count, .seq_cst);
        const n = @min(count, cap);
        var i: u32 = 0;
        while (i < n) : (i += 1) WakeByAddressSingle(ptr);
        return n;
    }
    return 0;
}
fn nativeWaitOnce(sm: *SharedMemory, addr: u64, size: u32, want: u64, chunk_ns: i64) ?i32 {
    const base = sm.data.? + @as(usize, @intCast(addr));
    if (comptime use_futex) {
        const ptr: *u32 = @ptrCast(@alignCast(base));
        return futexWaitWord(ptr, @truncate(want), chunk_ns);
    }
    if (comptime use_ulock) {
        const op: u32 = if (size == 4) 1 else 5;
        const us = @divTrunc(chunk_ns + 999, 1000);
        const chunk_us: u32 = @intCast(@min(us, 3600000000));
        const rc = __ulock_wait(op, @ptrCast(base), want, chunk_us);
        if (rc >= 0) return 0;
        const err_no = __error().*;
        if (err_no == 11) return 1;
        if (err_no == 60 or err_no == 4) return 2;
        @atomicStore(u32, &sm.native_wait_failed, 1, .seq_cst);
        return null;
    }
    if (comptime use_waitaddr) {
        const ms = @divTrunc(chunk_ns + 999999, 1000000);
        const chunk_ms: u32 = @intCast(@min(ms, 3600000));
        var cmp: u64 = want;
        const rc = WaitOnAddress(@ptrCast(base), @ptrCast(&cmp), size, chunk_ms);
        if (rc != 0) {
            if (atomicLoadSize(sm.data.?, addr, size) != want) return 1;
            return 0;
        }
        const err_no = GetLastError();
        if (err_no == 1460) return 2;
        if (atomicLoadSize(sm.data.?, addr, size) != want) return 1;
        @atomicStore(u32, &sm.native_wait_failed, 1, .seq_cst);
        return null;
    }
    return null;
}
fn nativeWaitWord(sm: *SharedMemory, addr: u64, size: u32, expected: u64, timeout_ns: i64) ?i32 {
    if (sm.data == null) return null;
    if (@atomicLoad(u32, &sm.native_wait_failed, .seq_cst) != 0) return null;
    const counted_waiter = waiterInc(&sm.waiter_count);
    const counted_native = waiterInc(&sm.native_waiter_count);
    const slot = nativeWaitRegister(sm, addr);
    if (slot >= 64) {
        if (counted_native) waiterDec(&sm.native_waiter_count);
        if (counted_waiter) waiterDec(&sm.waiter_count);
        return null;
    }
    defer {
        nativeWaitUnregister(sm, slot);
        if (counted_native) waiterDec(&sm.native_waiter_count);
        if (counted_waiter) waiterDec(&sm.waiter_count);
    }
    const mask: u64 = if (size == 4) 0xffffffff else 0xffffffffffffffff;
    const want = expected & mask;
    if (atomicLoadSize(sm.data.?, addr, size) != want) return 1;
    if (nativeWaitClaim(sm, slot)) return 0;
    if (timeout_ns == 0) return 2;
    if (timeout_ns < 0 or timeout_ns > 2000000) {
        var spins: u32 = 0;
        while (spins < 48 and atomicLoadSize(sm.data.?, addr, size) == want) : (spins += 1) {
            if (nativeWaitClaim(sm, slot)) return 0;
            if (comptime is_windows) {
                Sleep(0);
            } else {
                _ = sched_yield();
            }
        }
        if (atomicLoadSize(sm.data.?, addr, size) != want) return 1;
        if (nativeWaitClaim(sm, slot)) return 0;
    }
    var start: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    if (comptime !is_windows) _ = abi.c.clock_gettime(1, &start);
    const start_ms: u64 = if (comptime is_windows) GetTickCount64() else 0;
    while (true) {
        if (nativeWaitClaim(sm, slot)) return 0;
        if (atomicLoadSize(sm.data.?, addr, size) != want) return 1;
        var remain: i64 = timeout_ns;
        if (timeout_ns > 0) {
            const elapsed_ns: i64 = if (comptime is_windows) @as(i64, @intCast(GetTickCount64() -% start_ms)) * 1000000 else blk: {
                var now: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
                _ = abi.c.clock_gettime(1, &now);
                break :blk (now.sec - start.sec) * 1000000000 + (now.nsec - start.nsec);
            };
            remain = timeout_ns - elapsed_ns;
            if (remain <= 0) {
                if (nativeWaitClaim(sm, slot)) return 0;
                return 2;
            }
        }
        const chunk: i64 = if (remain < 0 or remain > 5000000) 5000000 else remain;
        const rc = nativeWaitOnce(sm, addr, size, want, chunk) orelse return null;
        if (rc == 1) return 1;
        if (rc == 0 and nativeWaitClaim(sm, slot)) return 0;
    }
}
pub fn sharedNotify(sm: *SharedMemory, addr: u64, count: u32) u32 {
    if (count == 0) return 0;
    const sm_len = atomicLoadU64(&sm.len);
    if (addr % 4 != 0 or addr > sm_len or 4 > sm_len - addr) return 0;
    if (@atomicLoad(u32, &sm.waiter_count, .seq_cst) == 0) return 0;
    var woken: u32 = 0;
    var native_woken: u32 = 0;
    var native_credited: u32 = 0;
    {
        smLock(sm);
        defer smUnlock(sm);
        var cur = sm.waiter_buckets[@intCast(mix64(addr) & 63)];
        var scan_guard: usize = 0;
        while (cur) |waiter| : (cur = waiter.next) {
            scan_guard += 1;
            if (scan_guard > 1048576) break;
            if (woken >= count) break;
            if (waiter.addr == addr and !@atomicLoad(bool, &waiter.woken, .seq_cst)) {
                @atomicStore(bool, &waiter.woken, true, .seq_cst);
                if (comptime is_windows) {
                    WakeConditionVariable(@ptrCast(&waiter.cond));
                } else {
                    _ = pthread_cond_signal(@ptrCast(&waiter.cond));
                }
                woken += 1;
            }
        }
        if (woken < count) {
            for (0..64) |i| {
                if (sm.native_wait_used[i] and sm.native_wait_addrs[i] == addr and sm.native_wait_counts[i] > 0) {
                    native_woken = @min(count - woken, sm.native_wait_counts[i]);
                    var credits = @atomicLoad(u32, &sm.native_wake_credits[i], .seq_cst);
                    while (credits < sm.native_wait_counts[i]) {
                        const next_credits = @min(sm.native_wait_counts[i], credits +| native_woken);
                        if (@cmpxchgWeak(u32, &sm.native_wake_credits[i], credits, next_credits, .seq_cst, .seq_cst)) |actual| {
                            credits = actual;
                        } else {
                            native_credited = next_credits - credits;
                            break;
                        }
                    }
                    break;
                }
            }
        }
    }
    if (native_woken > 0) _ = nativeWakeWord(sm, addr, native_woken);
    return woken + native_credited;
}
pub fn sharedWait(sm: *SharedMemory, addr: u64, size: u32, expected_in: u64, timeout_ns: i64) i32 {
    if (size != 4 and size != 8) return -1;
    if (sm.data == null) return -1;
    const expected: u64 = if (size == 4) expected_in & 0xffffffff else expected_in;
    const sm_len = atomicLoadU64(&sm.len);
    if (addr % size != 0 or addr > sm_len or size > sm_len - addr) return -1;
    if (comptime use_futex or use_ulock or use_waitaddr) {
        const native_ok = if (comptime use_futex)
            (size == 4 or (size == 8 and builtin.cpu.arch.endian() == .little))
        else
            (size == 4 or size == 8);
        if (native_ok) {
            if (nativeWaitWord(sm, addr, size, expected, timeout_ns)) |rc| return rc;
        }
    }
    smLock(sm);
    const counted_waiter = waiterInc(&sm.waiter_count);
    const current = atomicLoadSize(sm.data.?, addr, size);
    if (current != expected) {
        if (counted_waiter) waiterDec(&sm.waiter_count);
        smUnlock(sm);
        return 1;
    }
    if (timeout_ns == 0) {
        if (counted_waiter) waiterDec(&sm.waiter_count);
        smUnlock(sm);
        return 2;
    }
    var waiter_obj: SharedWaiter = .{};
    const waiter: *SharedWaiter = &waiter_obj;
    waiter.addr = addr;
    if (comptime is_windows) {
        InitializeConditionVariable(@ptrCast(&waiter.cond));
    } else {
        if (pthread_cond_init(@ptrCast(&waiter.cond), null) != 0) {
            if (counted_waiter) waiterDec(&sm.waiter_count);
            smUnlock(sm);
            return 2;
        }
    }
    waiter.bucket = @intCast(mix64(addr) & 63);
    waiter.next = sm.waiter_buckets[waiter.bucket];
    sm.waiter_buckets[waiter.bucket] = waiter;
    const win_start_ms: u64 = if (comptime is_windows) GetTickCount64() else 0;
    var deadline: abi.c.Timespec = .{ .sec = 0, .nsec = 0 };
    if (timeout_ns > 0 and comptime !is_windows) {
        _ = abi.c.clock_gettime(0, &deadline);
        const add_sec = @divTrunc(timeout_ns, 1000000000);
        const add_nsec = @mod(timeout_ns, 1000000000);
        deadline.sec += add_sec;
        deadline.nsec += add_nsec;
        if (deadline.nsec >= 1000000000) {
            deadline.nsec -= 1000000000;
            deadline.sec += 1;
        }
    }
    if (timeout_ns < 0 or timeout_ns > 2000000) {
        smUnlock(sm);
        var spins: u32 = 0;
        while (spins < 48 and !@atomicLoad(bool, &waiter.woken, .seq_cst)) : (spins += 1) {
            if (comptime is_windows) {
                Sleep(0);
            } else {
                _ = sched_yield();
            }
        }
        smLock(sm);
    }
    while (!@atomicLoad(bool, &waiter.woken, .seq_cst)) {
        if (timeout_ns < 0) {
            if (comptime is_windows) {
                if (SleepConditionVariableSRW(@ptrCast(&waiter.cond), @ptrCast(&sm.mutex), 0xffffffff, 0) == 0 and !@atomicLoad(bool, &waiter.woken, .seq_cst)) break;
            } else {
                if (pthread_cond_wait(@ptrCast(&waiter.cond), @ptrCast(&sm.mutex)) != 0 and !@atomicLoad(bool, &waiter.woken, .seq_cst)) break;
            }
        } else {
            if (comptime is_windows) {
                const elapsed_ms: i64 = @intCast(GetTickCount64() -% win_start_ms);
                var remain_ms: i64 = @divTrunc(timeout_ns, 1000000) - elapsed_ms;
                if (remain_ms <= 0) break;
                if (remain_ms > 0xfffffffe) remain_ms = 0xfffffffe;
                if (SleepConditionVariableSRW(@ptrCast(&waiter.cond), @ptrCast(&sm.mutex), @intCast(remain_ms), 0) == 0 and !@atomicLoad(bool, &waiter.woken, .seq_cst)) {
                    const elapsed2_ms: i64 = @intCast(GetTickCount64() -% win_start_ms);
                    if (@divTrunc(timeout_ns, 1000000) - elapsed2_ms > 1) break;
                }
            } else {
                const rc = pthread_cond_timedwait(@ptrCast(&waiter.cond), @ptrCast(&sm.mutex), &deadline);
                if (rc != 0 and !@atomicLoad(bool, &waiter.woken, .seq_cst)) break;
            }
        }
    }
    const result: i32 = if (@atomicLoad(bool, &waiter.woken, .seq_cst)) 0 else 2;
    var link: *?*SharedWaiter = &sm.waiter_buckets[waiter.bucket];
    var unlink_guard: usize = 0;
    while (link.*) |node| {
        unlink_guard += 1;
        if (unlink_guard > 1048576) break;
        if (node == waiter) {
            link.* = waiter.next;
            break;
        }
        link = &node.next;
    }
    if (counted_waiter) waiterDec(&sm.waiter_count);
    smUnlock(sm);
    if (comptime !is_windows) _ = pthread_cond_destroy(@ptrCast(&waiter.cond));
    return result;
}

fn arrayBytes(comptime T: type, n: usize) ?usize {
    const elem_cap: usize = if (@sizeOf(T) == 1) 2147483648 else 268435456;
    if (n > elem_cap) return null;
    if (n > 2147483648 / @sizeOf(T)) return null;
    return if (n == 0) @sizeOf(T) else n * @sizeOf(T);
}
pub fn allocArray(comptime T: type, n: usize) ?[*]T {
    const bytes = arrayBytes(T, n) orelse return null;
    const p = c.calloc(1, bytes) orelse return null;
    return @ptrCast(@alignCast(p));
}

fn ptrIndexHash(word: u64) usize {
    return @truncate((word >> 4) *% 0x9e3779b97f4a7c15);
}
fn ptrIndexCapOk(cap: usize) bool {
    return cap != 0 and (cap & (cap - 1)) == 0 and cap <= 268435456;
}
fn gcIndexInsertRaw(table: [*]?*GcObj, cap: usize, obj: *GcObj) bool {
    if (!ptrIndexCapOk(cap)) return false;
    var h = ptrIndexHash(@intFromPtr(obj));
    var probes: usize = 0;
    while (probes < cap) : (probes += 1) {
        const slot = &table[h & (cap - 1)];
        if (slot.* == null or slot.* == obj) {
            slot.* = obj;
            return true;
        }
        h += 1;
    }
    return false;
}
fn gcIndexInsert(inst: *Instance, obj: *GcObj) void {
    if (inst.gc_objects > 100000000 or inst.gc_index_cap > 268435456 or (inst.gc_index_cap != 0 and !ptrIndexCapOk(inst.gc_index_cap))) {
        c.free(@ptrCast(inst.gc_index));
        inst.gc_index = null;
        inst.gc_index_cap = 0;
        inst.gc_index_valid = false;
        return;
    }
    if (!inst.gc_index_valid) {
        if (inst.gc_objects >= 1024 and (inst.gc_objects & (inst.gc_objects - 1)) == 0) gcIndexRebuild(inst);
        if (!inst.gc_index_valid) return;
        if (gcIndexLookup(inst, @intFromPtr(obj)) == obj) return;
    }
    if (inst.gc_index_cap == 0 or inst.gc_objects * 10 > inst.gc_index_cap * 7) {
        if (inst.gc_objects > 100000000) {
            c.free(@ptrCast(inst.gc_index));
            inst.gc_index = null;
            inst.gc_index_cap = 0;
            inst.gc_index_valid = false;
            return;
        }
        var ncap: usize = if (inst.gc_index_cap == 0) 64 else inst.gc_index_cap * 2;
        while (inst.gc_objects * 10 > ncap * 7) ncap *= 2;
        const nt = allocArray(?*GcObj, ncap) orelse {
            if (inst.gc_index_cap == 0 or inst.gc_objects + 1 >= inst.gc_index_cap) {
                c.free(@ptrCast(inst.gc_index));
                inst.gc_index = null;
                inst.gc_index_cap = 0;
                inst.gc_index_valid = false;
            }
            if (!inst.gc_index_valid) return;
            if (!gcIndexInsertRaw(inst.gc_index.?, inst.gc_index_cap, obj)) {
                c.free(@ptrCast(inst.gc_index));
                inst.gc_index = null;
                inst.gc_index_cap = 0;
                inst.gc_index_valid = false;
            }
            return;
        };
        if (inst.gc_index) |old| {
            var rehash_ok = true;
            for (0..inst.gc_index_cap) |i| {
                if (old[i]) |o| {
                    if (!gcIndexInsertRaw(nt, ncap, o)) rehash_ok = false;
                }
            }
            c.free(@ptrCast(old));
            if (!rehash_ok) {
                c.free(@ptrCast(nt));
                inst.gc_index = null;
                inst.gc_index_cap = 0;
                inst.gc_index_valid = false;
                return;
            }
        }
        inst.gc_index = nt;
        inst.gc_index_cap = ncap;
    }
    if (!gcIndexInsertRaw(inst.gc_index.?, inst.gc_index_cap, obj)) {
        c.free(@ptrCast(inst.gc_index));
        inst.gc_index = null;
        inst.gc_index_cap = 0;
        inst.gc_index_valid = false;
    }
}
fn gcIndexDelete(inst: *Instance, obj: *GcObj) void {
    if (!inst.gc_index_valid or inst.gc_index_cap == 0) return;
    if (!ptrIndexCapOk(inst.gc_index_cap)) {
        inst.gc_index_valid = false;
        return;
    }
    const table = inst.gc_index orelse return;
    const mask = inst.gc_index_cap - 1;
    var h = ptrIndexHash(@intFromPtr(obj));
    var probes: usize = 0;
    while (probes < inst.gc_index_cap) : (probes += 1) {
        const slot = h & mask;
        const cur = table[slot] orelse return;
        if (cur == obj) {
            var hole = slot;
            var guard: usize = 0;
            while (true) {
                table[hole] = null;
                var i = hole;
                while (true) {
                    guard += 1;
                    if (guard > inst.gc_index_cap * 2) {
                        inst.gc_index_valid = false;
                        return;
                    }
                    i = (i + 1) & mask;
                    const entry = table[i] orelse return;
                    const r = ptrIndexHash(@intFromPtr(entry)) & mask;
                    const movable = if (hole < i) (r <= hole or r > i) else (r <= hole and r > i);
                    if (movable) {
                        table[hole] = entry;
                        hole = i;
                        break;
                    }
                }
            }
        }
        h += 1;
    }
}
fn gcIndexRebuild(inst: *Instance) void {
    c.free(@ptrCast(inst.gc_index));
    inst.gc_index = null;
    inst.gc_index_cap = 0;
    inst.gc_index_valid = true;
    if (inst.gc_objects == 0) return;
    if (inst.gc_objects > 100000000) {
        inst.gc_index_valid = false;
        return;
    }
    var ncap: usize = 64;
    while (inst.gc_objects * 10 > ncap * 7) ncap *= 2;
    const nt = allocArray(?*GcObj, ncap) orelse {
        inst.gc_index_valid = false;
        return;
    };
    var cur = inst.gc_list;
    var seen: usize = 0;
    while (cur) |o| {
        seen += 1;
        if (seen > ncap or !gcIndexInsertRaw(nt, ncap, o)) {
            c.free(@ptrCast(nt));
            inst.gc_index_valid = false;
            return;
        }
        cur = o.next;
    }
    inst.gc_index = nt;
    inst.gc_index_cap = ncap;
}
fn gcIndexLookup(inst: *Instance, word: u64) ?*GcObj {
    const table = inst.gc_index orelse return null;
    if (!ptrIndexCapOk(inst.gc_index_cap)) return null;
    var h = ptrIndexHash(word);
    var probes: usize = 0;
    while (probes < inst.gc_index_cap) : (probes += 1) {
        const o = table[h & (inst.gc_index_cap - 1)] orelse return null;
        if (@intFromPtr(o) == word) return o;
        h += 1;
    }
    return null;
}
fn excIndexInsertRaw(table: [*]?*Exc, cap: usize, e: *Exc) bool {
    if (!ptrIndexCapOk(cap)) return false;
    var h = ptrIndexHash(@intFromPtr(e));
    var probes: usize = 0;
    while (probes < cap) : (probes += 1) {
        const slot = &table[h & (cap - 1)];
        if (slot.* == null or slot.* == e) {
            slot.* = e;
            return true;
        }
        h += 1;
    }
    return false;
}
fn excIndexInsert(inst: *Instance, e: *Exc) void {
    if (inst.exc_count > 100000000 or inst.exc_index_cap > 268435456 or (inst.exc_index_cap != 0 and !ptrIndexCapOk(inst.exc_index_cap))) {
        c.free(@ptrCast(inst.exc_index));
        inst.exc_index = null;
        inst.exc_index_cap = 0;
        inst.exc_index_valid = false;
        return;
    }
    if (!inst.exc_index_valid) {
        if (inst.exc_count >= 1024 and (inst.exc_count & (inst.exc_count - 1)) == 0) excIndexRebuild(inst);
        if (!inst.exc_index_valid) return;
        if (excIndexLookup(inst, @intFromPtr(e)) == e) return;
    }
    if (inst.exc_index_cap == 0 or inst.exc_count * 10 > inst.exc_index_cap * 7) {
        if (inst.exc_count > 100000000) {
            c.free(@ptrCast(inst.exc_index));
            inst.exc_index = null;
            inst.exc_index_cap = 0;
            inst.exc_index_valid = false;
            return;
        }
        var ncap: usize = if (inst.exc_index_cap == 0) 64 else inst.exc_index_cap * 2;
        while (inst.exc_count * 10 > ncap * 7) ncap *= 2;
        const nt = allocArray(?*Exc, ncap) orelse {
            if (inst.exc_index_cap == 0 or inst.exc_count + 1 >= inst.exc_index_cap) {
                c.free(@ptrCast(inst.exc_index));
                inst.exc_index = null;
                inst.exc_index_cap = 0;
                inst.exc_index_valid = false;
            }
            if (!inst.exc_index_valid) return;
            if (!excIndexInsertRaw(inst.exc_index.?, inst.exc_index_cap, e)) {
                c.free(@ptrCast(inst.exc_index));
                inst.exc_index = null;
                inst.exc_index_cap = 0;
                inst.exc_index_valid = false;
            }
            return;
        };
        if (inst.exc_index) |old| {
            var rehash_ok = true;
            for (0..inst.exc_index_cap) |i| {
                if (old[i]) |o| {
                    if (!excIndexInsertRaw(nt, ncap, o)) rehash_ok = false;
                }
            }
            c.free(@ptrCast(old));
            if (!rehash_ok) {
                c.free(@ptrCast(nt));
                inst.exc_index = null;
                inst.exc_index_cap = 0;
                inst.exc_index_valid = false;
                return;
            }
        }
        inst.exc_index = nt;
        inst.exc_index_cap = ncap;
    }
    if (!excIndexInsertRaw(inst.exc_index.?, inst.exc_index_cap, e)) {
        c.free(@ptrCast(inst.exc_index));
        inst.exc_index = null;
        inst.exc_index_cap = 0;
        inst.exc_index_valid = false;
    }
}
fn excIndexRebuild(inst: *Instance) void {
    c.free(@ptrCast(inst.exc_index));
    inst.exc_index = null;
    inst.exc_index_cap = 0;
    inst.exc_index_valid = true;
    if (inst.exc_count == 0) return;
    if (inst.exc_count > 100000000) {
        inst.exc_index_valid = false;
        return;
    }
    var ncap: usize = 64;
    while (inst.exc_count * 10 > ncap * 7) ncap *= 2;
    const nt = allocArray(?*Exc, ncap) orelse {
        inst.exc_index_valid = false;
        return;
    };
    var cur = inst.exc_list;
    var seen: usize = 0;
    while (cur) |e| {
        seen += 1;
        if (seen > ncap or !excIndexInsertRaw(nt, ncap, e)) {
            c.free(@ptrCast(nt));
            inst.exc_index_valid = false;
            return;
        }
        cur = e.next;
    }
    inst.exc_index = nt;
    inst.exc_index_cap = ncap;
}
fn excIndexLookup(inst: *Instance, word: u64) ?*Exc {
    const table = inst.exc_index orelse return null;
    if (!ptrIndexCapOk(inst.exc_index_cap)) return null;
    var h = ptrIndexHash(word);
    var probes: usize = 0;
    while (probes < inst.exc_index_cap) : (probes += 1) {
        const e = table[h & (inst.exc_index_cap - 1)] orelse return null;
        if (@intFromPtr(e) == word) return e;
        h += 1;
    }
    return null;
}
fn excIndexDelete(inst: *Instance, e: *Exc) void {
    if (!inst.exc_index_valid or inst.exc_index_cap == 0) return;
    if (!ptrIndexCapOk(inst.exc_index_cap)) {
        inst.exc_index_valid = false;
        return;
    }
    const table = inst.exc_index orelse return;
    const mask = inst.exc_index_cap - 1;
    var h = ptrIndexHash(@intFromPtr(e));
    var probes: usize = 0;
    while (probes < inst.exc_index_cap) : (probes += 1) {
        const slot = h & mask;
        const cur = table[slot] orelse return;
        if (cur == e) {
            var hole = slot;
            var guard: usize = 0;
            while (true) {
                table[hole] = null;
                var i = hole;
                while (true) {
                    guard += 1;
                    if (guard > inst.exc_index_cap * 2) {
                        inst.exc_index_valid = false;
                        return;
                    }
                    i = (i + 1) & mask;
                    const entry = table[i] orelse return;
                    const r = ptrIndexHash(@intFromPtr(entry)) & mask;
                    const movable = if (hole < i) (r <= hole or r > i) else (r <= hole and r > i);
                    if (movable) {
                        table[hole] = entry;
                        hole = i;
                        break;
                    }
                }
            }
        }
        h += 1;
    }
}
var next_sparse_seed: u64 = 0x243f6a8885a308d3;
fn sparseHash(key: u64, seed: u64) u64 {
    var x = key ^ seed +% 0x9e3779b97f4a7c15;
    x = (x ^ (x >> 30)) *% 0xbf58476d1ce4e5b9;
    x = (x ^ (x >> 27)) *% 0x94d049bb133111eb;
    return x ^ (x >> 31);
}
fn sparseCapOk(cap: usize) bool {
    return cap == 0 or ((cap & (cap - 1)) == 0 and cap <= TABLE_SPARSE_ENTRY_MAX * 2);
}
fn sparseStateOk(st: *const SparseTable) bool {
    return sparseCapOk(st.cap) and st.count <= st.cap and st.count <= TABLE_SPARSE_ENTRY_MAX;
}
fn sparseCreate(fill: V) ?*SparseTable {
    const st = abi.create(SparseTable) orelse return null;
    st.fill = fill;
    st.seed = atomicRmwU64(&next_sparse_seed, 0, 0x9e3779b97f4a7c15) ^ @intFromPtr(st);
    return st;
}
fn sparseDestroy(st: *SparseTable) void {
    c.free(@ptrCast(st.entries));
    c.free(st);
}
fn sparseGrow(st: *SparseTable) bool {
    if (!sparseStateOk(st)) return false;
    const ncap: usize = if (st.cap == 0) 64 else st.cap * 2;
    if (ncap > TABLE_SPARSE_ENTRY_MAX * 2) return false;
    const ne = allocArray(SparseEntry, ncap) orelse return false;
    if (st.entries) |old| {
        for (0..st.cap) |i| {
            if (!old[i].used) continue;
            var h: usize = @intCast(sparseHash(old[i].key, st.seed) & (ncap - 1));
            while (ne[h].used) h = (h + 1) & (ncap - 1);
            ne[h] = old[i];
        }
        c.free(@ptrCast(old));
    }
    st.entries = ne;
    st.cap = ncap;
    return true;
}
fn sparseReserve(st: *SparseTable, additional: usize) bool {
    if (!sparseStateOk(st)) return false;
    if (additional > TABLE_SPARSE_ENTRY_MAX or st.count > TABLE_SPARSE_ENTRY_MAX - additional) return false;
    while (st.cap == 0 or (st.count + additional) * 10 > st.cap * 7) {
        if (!sparseGrow(st)) return false;
    }
    return true;
}
fn sparseHas(st: *const SparseTable, key: u64) bool {
    if (!sparseStateOk(st) or st.cap == 0) return false;
    const entries = st.entries orelse return false;
    var h: usize = @intCast(sparseHash(key, st.seed) & (st.cap - 1));
    var probes: usize = 0;
    while (probes < st.cap) : (probes += 1) {
        if (!entries[h].used) return false;
        if (entries[h].key == key) return true;
        h = (h + 1) & (st.cap - 1);
    }
    return false;
}
fn sparseSet(st: *SparseTable, key: u64, val: V) bool {
    if (!sparseStateOk(st)) return false;
    if (val.lo == st.fill.lo and val.hi == st.fill.hi) {
        sparseDelete(st, key);
        return true;
    }
    if (st.cap > 0 and st.count < st.cap) {
        const entries = st.entries orelse return false;
        var h: usize = @intCast(sparseHash(key, st.seed) & (st.cap - 1));
        var probes: usize = 0;
        while (probes < st.cap and entries[h].used and entries[h].key != key) : (probes += 1) h = (h + 1) & (st.cap - 1);
        if (probes < st.cap and entries[h].used) {
            entries[h].val = val;
            return true;
        }
    }
    if (st.count >= TABLE_SPARSE_ENTRY_MAX) return false;
    if (st.cap == 0 or (st.count + 1) * 10 > st.cap * 7) {
        if (!sparseGrow(st)) return false;
    }
    const entries = st.entries orelse return false;
    var h: usize = @intCast(sparseHash(key, st.seed) & (st.cap - 1));
    var probes: usize = 0;
    while (probes < st.cap and entries[h].used and entries[h].key != key) : (probes += 1) h = (h + 1) & (st.cap - 1);
    if (probes >= st.cap) return false;
    if (!entries[h].used) {
        entries[h].used = true;
        entries[h].key = key;
        st.count += 1;
    }
    entries[h].val = val;
    return true;
}
fn sparseShrink(st: *SparseTable) void {
    if (!sparseStateOk(st)) return;
    if (st.cap < 16384 or st.count * 16 >= st.cap) return;
    var ncap: usize = 64;
    while (st.count * 10 > ncap * 7) ncap *= 2;
    if (ncap >= st.cap) return;
    const ne = allocArray(SparseEntry, ncap) orelse return;
    if (st.entries) |old| {
        for (0..st.cap) |i| {
            if (!old[i].used) continue;
            var h: usize = @intCast(sparseHash(old[i].key, st.seed) & (ncap - 1));
            var probes: usize = 0;
            while (ne[h].used) {
                probes += 1;
                if (probes >= ncap) {
                    c.free(@ptrCast(ne));
                    return;
                }
                h = (h + 1) & (ncap - 1);
            }
            ne[h] = old[i];
        }
        c.free(@ptrCast(old));
    }
    st.entries = ne;
    st.cap = ncap;
}
fn sparseDelete(st: *SparseTable, key: u64) void {
    sparseDeleteInner(st, key);
    sparseShrink(st);
}
fn sparseDeleteInner(st: *SparseTable, key: u64) void {
    if (!sparseStateOk(st) or st.cap == 0) return;
    const entries = st.entries orelse return;
    const mask = st.cap - 1;
    var h: usize = @intCast(sparseHash(key, st.seed) & mask);
    var probes: usize = 0;
    while (probes < st.cap and entries[h].used and entries[h].key != key) : (probes += 1) h = (h + 1) & mask;
    if (probes >= st.cap or !entries[h].used) return;
    if (st.count > 0) st.count -= 1;
    var hole = h;
    var guard: usize = 0;
    while (true) {
        entries[hole].used = false;
        var i = hole;
        while (true) {
            guard += 1;
            if (guard > st.cap * 2) return;
            i = (i + 1) & mask;
            if (!entries[i].used) return;
            const r: usize = @intCast(sparseHash(entries[i].key, st.seed) & mask);
            const movable = if (hole < i) (r <= hole or r > i) else (r <= hole and r > i);
            if (movable) {
                entries[hole] = entries[i];
                hole = i;
                break;
            }
        }
    }
}
fn sparseDeleteRange(st: *SparseTable, lo: u64, hi: u64) void {
    if (!sparseStateOk(st) or st.cap == 0 or lo >= hi) return;
    const old = st.entries orelse return;
    var survivors: usize = 0;
    for (0..st.cap) |ei| {
        if (old[ei].used and !(old[ei].key >= lo and old[ei].key < hi)) survivors += 1;
    }
    if (survivors == st.count) return;
    var ncap: usize = 64;
    while (survivors * 10 > ncap * 7) ncap *= 2;
    if (ncap > st.cap) ncap = st.cap;
    const ne = allocArray(SparseEntry, ncap) orelse {
        var ei: usize = 0;
        while (ei < st.cap) {
            if (old[ei].used and old[ei].key >= lo and old[ei].key < hi) {
                sparseDeleteInner(st, old[ei].key);
            } else {
                ei += 1;
            }
        }
        sparseShrink(st);
        return;
    };
    for (0..st.cap) |ei| {
        if (!old[ei].used or (old[ei].key >= lo and old[ei].key < hi)) continue;
        var h: usize = @intCast(sparseHash(old[ei].key, st.seed) & (ncap - 1));
        while (ne[h].used) h = (h + 1) & (ncap - 1);
        ne[h] = old[ei];
    }
    c.free(@ptrCast(old));
    st.entries = ne;
    st.cap = ncap;
    st.count = survivors;
}
fn sparsePutFast(st: *SparseTable, key: u64, val: V) bool {
    if (!sparseStateOk(st)) return false;
    if (val.lo == st.fill.lo and val.hi == st.fill.hi) {
        sparseDelete(st, key);
        return true;
    }
    if (st.cap == 0) return false;
    const entries = st.entries orelse return false;
    const mask = st.cap - 1;
    var h: usize = @intCast(sparseHash(key, st.seed) & mask);
    var probes: usize = 0;
    while (probes < st.cap and entries[h].used and entries[h].key != key) : (probes += 1) h = (h + 1) & mask;
    if (probes >= st.cap) return false;
    if (entries[h].used) {
        entries[h].val = val;
        return true;
    }
    if (st.count >= TABLE_SPARSE_ENTRY_MAX or (st.count + 1) * 10 > st.cap * 7) return false;
    entries[h].used = true;
    entries[h].key = key;
    entries[h].val = val;
    st.count += 1;
    return true;
}
pub fn tableGet(inst: *const Instance, idx: u32, elem: u64) V {
    if (instanceTableCell(inst, idx)) |cell| return sharedTableCellGet(cell, elem);
    if (idx >= inst.module.ntables or inst.table_len == null or elem >= inst.table_len.?[idx]) return .{ .lo = 0xffffffffffffffff };
    if (inst.table_sparse) |all| {
        if (all[idx]) |st| {
            if (st.cap == 0 or (st.cap & (st.cap - 1)) != 0 or st.cap > TABLE_SPARSE_ENTRY_MAX * 2) return st.fill;
            const entries = st.entries orelse return st.fill;
            var h: usize = @intCast(sparseHash(elem, st.seed) & (st.cap - 1));
            var probes: usize = 0;
            while (probes < st.cap and entries[h].used and entries[h].key != elem) : (probes += 1) h = (h + 1) & (st.cap - 1);
            if (probes < st.cap and entries[h].used) return entries[h].val;
            return st.fill;
        }
    }
    if (inst.table_data) |td| {
        if (td[idx]) |arr| {
            if (inst.table_cap) |tc| {
                if (elem >= tc[idx]) return instanceTableFill(inst, idx);
            }
            return arr[@as(usize, @intCast(elem))];
        }
    }
    return instanceTableFill(inst, idx);
}
pub fn tableSet(inst: *Instance, idx: u32, elem: u64, val: V) bool {
    if (instanceTableCell(inst, idx)) |cell| return sharedTableCellSet(cell, elem, val);
    if (idx >= inst.module.ntables or inst.table_len == null or elem >= inst.table_len.?[idx]) return false;
    if (inst.table_sparse) |all| {
        if (all[idx]) |st| return sparseSet(st, elem, val);
    }
    if (inst.table_data) |td| {
        if (td[idx]) |arr| {
            if (inst.table_cap) |tc| {
                if (elem >= tc[idx]) return false;
            }
            arr[@as(usize, @intCast(elem))] = val;
            return true;
        }
    }
    const fill = instanceTableFill(inst, idx);
    if (val.lo == fill.lo and val.hi == fill.hi) return true;
    if (!tableConvertSparse(inst, idx)) return false;
    return sparseSet(inst.table_sparse.?[idx].?, elem, val);
}
pub fn tableIsSparse(inst: *const Instance, idx: u32) bool {
    if (instanceTableCell(inst, idx)) |cell| return cell.sparse != null;
    if (idx >= inst.module.ntables) return false;
    if (inst.table_sparse) |all| return all[idx] != null;
    return false;
}
fn tableConvertSparse(inst: *Instance, idx: u32) bool {
    if (instanceTableCell(inst, idx)) |cell| return sharedTableCellConvertSparse(cell);
    if (idx >= inst.module.ntables or inst.table_len == null or inst.table_sparse == null) return false;
    if (tableIsSparse(inst, idx)) return true;
    const fill: V = if (inst.table_fill) |tf| tf[idx] else .{ .lo = 0xffffffffffffffff };
    const st = sparseCreate(fill) orelse return false;
    const len = inst.table_len.?[idx];
    if (inst.table_data != null and inst.table_data.?[idx] != null) {
        if (len > TABLE_DENSE_MAX) {
            sparseDestroy(st);
            return false;
        }
        if (inst.table_cap) |tc| {
            if (len > tc[idx]) {
                sparseDestroy(st);
                return false;
            }
        }
        const arr = inst.table_data.?[idx].?;
        var i: u64 = 0;
        while (i < len) : (i += 1) {
            const v = arr[@as(usize, @intCast(i))];
            if (v.lo == fill.lo and v.hi == fill.hi) continue;
            if (!sparseSet(st, i, v)) {
                sparseDestroy(st);
                return false;
            }
        }
        c.free(@ptrCast(arr));
        inst.table_data.?[idx] = null;
    }
    if (inst.table_cap) |tc| tc[idx] = 0;
    inst.table_sparse.?[idx] = st;
    return true;
}
fn tableFillOnly(inst: *const Instance, idx: u32) bool {
    if (instanceTableCell(inst, idx)) |cell| return cell.data == null and cell.sparse == null;
    if (idx >= inst.module.ntables) return false;
    if (tableIsSparse(inst, idx)) return false;
    return inst.table_data == null or inst.table_data.?[idx] == null;
}
fn tableBulkPrepare(inst: *Instance, idx: u32, needed: usize, any_nonfill: bool) bool {
    if (instanceTableSparse(inst, idx)) |st| return sparseReserve(st, needed);
    if (!any_nonfill) return true;
    if (!tableFillOnly(inst, idx)) return true;
    if (!tableConvertSparse(inst, idx)) return false;
    const st = instanceTableSparse(inst, idx) orelse return false;
    return sparseReserve(st, needed);
}
pub fn tableGrow(inst: *Instance, idx: u32, delta: u64, init: V) ?u64 {
    if (idx >= inst.module.ntables or inst.module.tables == null) return null;
    if (delta > 0 and !inst.module.tables.?[idx].elem_nullable and init.lo == REF_NULL_BITS) return null;
    const is64 = inst.module.tables.?[idx].is64;
    const declared_max: i64 = if (inst.table_max) |tm| tm[idx] else inst.module.tables.?[idx].max;
    const max_len: u64 = if (declared_max < 0) (if (is64) TABLE_SPARSE_MAX else 0xffffffff) else @intCast(declared_max);
    if (instanceTableCell(inst, idx)) |cell| {
        const grown = sharedTableCellGrow(cell, delta, init, max_len);
        if (grown != null) {
            if (inst.table_len) |lens| lens[idx] = cell.len;
            if (inst.table_cap) |caps| caps[idx] = cell.cap;
            if (inst.table_max) |maxs| maxs[idx] = cell.max;
        }
        return grown;
    }
    if (inst.table_len == null) return null;
    const old = inst.table_len.?[idx];
    if (delta > max_len or old > max_len - delta) return null;
    if (delta == 0) return old;
    const new_len = old + delta;
    if (new_len > TABLE_DENSE_MAX and !tableIsSparse(inst, idx)) {
        if (!tableConvertSparse(inst, idx)) return null;
    }
    if (tableIsSparse(inst, idx)) {
        const st = inst.table_sparse.?[idx].?;
        if (init.lo != st.fill.lo or init.hi != st.fill.hi) {
            if (delta > TABLE_SPARSE_ENTRY_MAX) return null;
            if (!sparseReserve(st, @intCast(delta))) return null;
            var i: u64 = 0;
            while (i < delta) : (i += 1) {
                if (!sparseSet(st, old + i, init)) {
                    sparseDeleteRange(st, old, old + i);
                    return null;
                }
            }
        }
        inst.table_len.?[idx] = new_len;
        return old;
    }
    const old_cap: u64 = if (inst.table_cap) |tc| tc[idx] else old;
    const had_data = inst.table_data != null and inst.table_data.?[idx] != null;
    if (new_len > old_cap or !had_data) {
        if (inst.table_data == null) return null;
        var ncap: u64 = @max(new_len, @max(@as(u64, 16), old_cap *| 2));
        if (ncap > TABLE_DENSE_MAX) ncap = TABLE_DENSE_MAX;
        if (ncap > max_len and max_len >= new_len) ncap = @max(new_len, max_len);
        const nd = growArray(V, inst.table_data.?[idx], @intCast(ncap)) orelse blk: {
            const exact = growArray(V, inst.table_data.?[idx], @intCast(new_len)) orelse return null;
            if (inst.table_cap) |tc| tc[idx] = new_len;
            break :blk exact;
        };
        inst.table_data.?[idx] = nd;
        if (inst.table_cap) |tc| {
            if (tc[idx] < new_len) tc[idx] = ncap;
        }
    }
    const nd = inst.table_data.?[idx].?;
    if (!had_data) {
        const fill = instanceTableFill(inst, idx);
        var j: u64 = 0;
        while (j < old) : (j += 1) nd[@as(usize, @intCast(j))] = fill;
    }
    var i: u64 = old;
    while (i < new_len) : (i += 1) nd[@as(usize, @intCast(i))] = init;
    inst.table_len.?[idx] = new_len;
    return old;
}
pub fn growArray(comptime T: type, old: ?[*]T, n: usize) ?[*]T {
    const bytes = arrayBytes(T, n) orelse return null;
    const p = c.realloc(@ptrCast(old), bytes) orelse return null;
    return @ptrCast(@alignCast(p));
}
fn ensureCap(comptime T: type, ptr: *?[*]T, cap: *u32, need: u32) bool {
    if (need <= cap.*) return true;
    var ncap: u32 = if (cap.* == 0) 16 else cap.*;
    while (ncap < need) {
        if (ncap > 0x40000000) return false;
        ncap *= 2;
    }
    const np = growArray(T, ptr.*, ncap) orelse return false;
    ptr.* = np;
    cap.* = ncap;
    return true;
}
pub fn hashBytes(bytes: [*]const u8, len: usize) u64 {
    var h: u64 = 1469598103934665603;
    var i: usize = 0;
    while (i < len) : (i += 1) {
        h ^= bytes[i];
        h *%= 1099511628211;
    }
    return h;
}
pub fn setTrap(inst: *Instance, code: u32, msg: [*:0]const u8) c_int {
    inst.trap_code = code;
    _ = c.snprintf(&inst.trap_msg, inst.trap_msg.len, "%s", msg);
    return ERR_TRAP;
}
pub fn trapMsg(code: u32) [*:0]const u8 {
    return switch (code) {
        TRAP_UNREACHABLE => "unreachable executed",
        TRAP_DIV_ZERO => "integer divide by zero",
        TRAP_INT_OVERFLOW => "integer overflow",
        TRAP_BAD_CONVERSION => "invalid conversion to integer",
        TRAP_OOB => "out of bounds memory access",
        TRAP_NULL_REF => "uninitialized element or null reference",
        TRAP_TYPE_MISMATCH => "indirect call type mismatch",
        TRAP_STACK_OVERFLOW => "call stack exhausted",
        TRAP_HOST => "host function trapped",
        TRAP_FUEL => "execution fuel exhausted",
        TRAP_EXCEPTION => "uncaught exception",
        else => "wasm trap",
    };
}
const Reader = struct {
    data: [*]const u8,
    len: usize,
    pos: usize = 0,
    err: c_int = OK,
    fn remaining(self: *const Reader) usize {
        return if (self.pos >= self.len) 0 else self.len - self.pos;
    }
    fn byte(self: *Reader) u8 {
        if (self.pos >= self.len) {
            self.err = ERR_PARSE;
            return 0;
        }
        const b = self.data[self.pos];
        self.pos += 1;
        return b;
    }
    fn bytes(self: *Reader, n: usize) ?[*]const u8 {
        if (n > self.remaining()) {
            self.err = ERR_PARSE;
            return null;
        }
        const p = self.data + self.pos;
        self.pos += n;
        return p;
    }
    fn uleb(self: *Reader, max_bytes: u32) u64 {
        if (max_bytes == 0 or max_bytes > 10) {
            self.err = ERR_PARSE;
            return 0;
        }
        var result: u64 = 0;
        var shift: u32 = 0;
        var i: u32 = 0;
        while (i < max_bytes) : (i += 1) {
            const b = self.byte();
            if (self.err != OK) return 0;
            if (i == max_bytes - 1) {
                const allowed: u8 = if (max_bytes == 5) 0x0f else if (max_bytes == 10) 0x01 else 0x7f;
                if ((b & 0x7f) & ~allowed != 0) {
                    self.err = ERR_PARSE;
                    return 0;
                }
            }
            if (shift < 64) result |= @as(u64, b & 0x7f) << @intCast(shift);
            if (b & 0x80 == 0) return result;
            shift += 7;
        }
        self.err = ERR_PARSE;
        return 0;
    }
    fn u32leb(self: *Reader) u32 {
        return @truncate(self.uleb(5));
    }
    fn sleb(self: *Reader, max_bytes: u32) i64 {
        if (max_bytes == 0 or max_bytes > 10) {
            self.err = ERR_PARSE;
            return 0;
        }
        return self.slebBits(max_bytes, max_bytes * 7 - if (max_bytes == 5) @as(u32, 3) else if (max_bytes == 10) @as(u32, 6) else @as(u32, 0));
    }
    fn slebBits(self: *Reader, max_bytes: u32, bits: u32) i64 {
        if (max_bytes == 0 or max_bytes > 10 or bits == 0 or bits > 64) {
            self.err = ERR_PARSE;
            return 0;
        }
        var result: i64 = 0;
        var shift: u32 = 0;
        var i: u32 = 0;
        var b: u8 = 0;
        while (i < max_bytes) : (i += 1) {
            b = self.byte();
            if (self.err != OK) return 0;
            if (shift < 64) result |= @as(i64, @bitCast(@as(u64, b & 0x7f) << @intCast(shift)));
            shift += 7;
            if (b & 0x80 == 0) {
                if (shift > bits) {
                    const sign_bit: u32 = bits - 1 - (shift - 7);
                    const payload: u8 = b & 0x7f;
                    const sign: u8 = (payload >> @intCast(sign_bit)) & 1;
                    const excess: u8 = payload >> @intCast(sign_bit + 1);
                    const want: u8 = if (sign == 1) @truncate(@as(u16, 0x7f) >> @intCast(sign_bit + 1)) else 0;
                    if (excess != want) {
                        self.err = ERR_PARSE;
                        return 0;
                    }
                }
                if (shift < 64 and (b & 0x40) != 0) result |= @as(i64, -1) << @intCast(shift);
                if (bits < 64) {
                    const sh: u6 = @intCast(64 - bits);
                    result = (result << sh) >> sh;
                }
                return result;
            }
        }
        self.err = ERR_PARSE;
        return 0;
    }
    fn name(self: *Reader) ?[*:0]u8 {
        const n = self.u32leb();
        if (self.err != OK or n > 1048576) {
            self.err = ERR_PARSE;
            return null;
        }
        const p = self.bytes(n) orelse return null;
        if (!validUtf8(p, n)) {
            self.err = ERR_PARSE;
            return null;
        }
        return abi.dupeZN(p, n);
    }
};
fn validUtf8(p: [*]const u8, n: usize) bool {
    var i: usize = 0;
    while (i < n) {
        const b = p[i];
        if (b < 0x80) {
            i += 1;
            continue;
        }
        var need: usize = 0;
        var cp: u32 = 0;
        if (b >= 0xc2 and b <= 0xdf) {
            need = 1;
            cp = b & 0x1f;
        } else if (b >= 0xe0 and b <= 0xef) {
            need = 2;
            cp = b & 0x0f;
        } else if (b >= 0xf0 and b <= 0xf4) {
            need = 3;
            cp = b & 0x07;
        } else return false;
        if (i + need >= n) return false;
        var j: usize = 1;
        while (j <= need) : (j += 1) {
            const cb = p[i + j];
            if (cb & 0xc0 != 0x80) return false;
            cp = (cp << 6) | (cb & 0x3f);
        }
        if (need == 2 and cp < 0x800) return false;
        if (need == 3 and cp < 0x10000) return false;
        if (cp > 0x10ffff or (cp >= 0xd800 and cp <= 0xdfff)) return false;
        i += need + 1;
    }
    return true;
}
fn valTypeOf(b: u8) ?u8 {
    return switch (b) {
        0x7f => VT_I32,
        0x7e => VT_I64,
        0x7d => VT_F32,
        0x7c => VT_F64,
        0x7b => VT_V128,
        0x70 => VT_FUNCREF,
        0x6f => VT_EXTERNREF,
        0x69 => VT_EXNREF,
        0x6e => VT_ANYREF,
        0x6d => VT_EQREF,
        0x6b => VT_STRUCTREF,
        0x6a => VT_ARRAYREF,
        0x6c => VT_I31REF,
        0x71 => VT_NONE,
        0x73 => VT_NOFUNC,
        0x72 => VT_NOEXTERN,
        0x68 => VT_NOEXN,
        else => null,
    };
}
fn heapTypeOf(v: i64) ?u8 {
    return switch (v) {
        -16 => VT_FUNCREF,
        -17 => VT_EXTERNREF,
        -23 => VT_EXNREF,
        -18 => VT_ANYREF,
        -19 => VT_EQREF,
        -21 => VT_STRUCTREF,
        -22 => VT_ARRAYREF,
        -20 => VT_I31REF,
        -15 => VT_NONE,
        -13 => VT_NOFUNC,
        -14 => VT_NOEXTERN,
        -24 => VT_NOEXN,
        else => if (v >= 0) VT_ANYREF else null,
    };
}
fn readValType(r: *Reader) ?u8 {
    const b = r.byte();
    if (r.err != OK) return null;
    if (b == 0x67) {
        r.err = ERR_UNSUPPORTED;
        return null;
    }
    if (b == 0x64 or b == 0x63) {
        const ht = r.slebBits(5, 33);
        if (r.err != OK) return null;
        if (ht == -25) {
            r.err = ERR_UNSUPPORTED;
            return null;
        }
        return heapTypeOf(ht);
    }
    return valTypeOf(b);
}
const ValTypeEx = struct { t: u8, heap: i32 = -1, nullable: bool = true };
fn readValTypeEx(r: *Reader) ?ValTypeEx {
    const b = r.byte();
    if (r.err != OK) return null;
    if (b == 0x67) {
        r.err = ERR_UNSUPPORTED;
        return null;
    }
    if (b == 0x64 or b == 0x63) {
        const ht = r.slebBits(5, 33);
        if (r.err != OK) return null;
        if (ht == -25) {
            r.err = ERR_UNSUPPORTED;
            return null;
        }
        if (ht > 0x7fffffff) {
            r.err = ERR_PARSE;
            return null;
        }
        const t = heapTypeOf(ht) orelse return null;
        return .{ .t = t, .heap = if (ht >= 0) @intCast(ht) else -1, .nullable = b == 0x63 };
    }
    const t = valTypeOf(b) orelse return null;
    return .{ .t = t };
}
fn readHeapType(r: *Reader) ?ValTypeEx {
    const ht = r.slebBits(5, 33);
    if (r.err != OK) return null;
    if (ht == -25) {
        r.err = ERR_UNSUPPORTED;
        return null;
    }
    if (ht > 0x7fffffff) {
        r.err = ERR_PARSE;
        return null;
    }
    const t = heapTypeOf(ht) orelse return null;
    return .{ .t = t, .heap = if (ht >= 0) @intCast(ht) else -1, .nullable = true };
}
fn mix64(x0: u64) u64 {
    var x = x0 +% 0x9e3779b97f4a7c15;
    x = (x ^ (x >> 30)) *% 0xbf58476d1ce4e5b9;
    x = (x ^ (x >> 27)) *% 0x94d049bb133111eb;
    return x ^ (x >> 31);
}
fn isRefType(t: u8) bool {
    return t >= VT_FUNCREF and t <= VT_NOEXN;
}
fn refCompatible(actual: u8, expect: u8) bool {
    if (actual == expect) return true;
    if (!isRefType(actual) or !isRefType(expect)) return false;
    switch (actual) {
        VT_NONE => return expect == VT_ANYREF or expect == VT_EQREF or expect == VT_STRUCTREF or expect == VT_ARRAYREF or expect == VT_I31REF,
        VT_NOFUNC => return expect == VT_FUNCREF,
        VT_NOEXTERN => return expect == VT_EXTERNREF,
        VT_NOEXN => return expect == VT_EXNREF,
        else => {},
    }
    if (expect == VT_ANYREF) return actual == VT_EQREF or actual == VT_STRUCTREF or actual == VT_ARRAYREF or actual == VT_I31REF;
    if (expect == VT_EQREF) return actual == VT_STRUCTREF or actual == VT_ARRAYREF or actual == VT_I31REF;
    return false;
}
fn heapKind(m: *Module, heap: i32) u8 {
    if (heap < 0 or @as(u64, @intCast(heap)) >= m.ntypes or m.typedefs == null) return 255;
    return m.typedefs.?[@intCast(heap)].kind;
}
pub fn valSubtype(m: *Module, actual: u8, actual_heap: i32, expect: u8, expect_heap: i32) bool {
    if (actual == VT_UNKNOWN or expect == VT_UNKNOWN) return true;
    if (expect_heap >= 0) {
        if (actual_heap >= 0) {
            if (heapSubtype(m, actual_heap, expect_heap)) return true;
            return typesEqual(m, @intCast(actual_heap), @intCast(expect_heap));
        }
        const k = heapKind(m, expect_heap);
        if (k == 0) return actual == VT_NOFUNC;
        if (k == 1 or k == 2) return actual == VT_NONE;
        return false;
    }
    if (actual_heap >= 0) {
        const k = heapKind(m, actual_heap);
        return switch (expect) {
            VT_ANYREF, VT_EQREF => k == 1 or k == 2,
            VT_STRUCTREF => k == 1,
            VT_ARRAYREF => k == 2,
            VT_FUNCREF => k == 0,
            else => false,
        };
    }
    return refCompatible(actual, expect);
}
pub fn valSubtypeN(m: *Module, actual: u8, actual_heap: i32, actual_nullable: bool, expect: u8, expect_heap: i32, expect_nullable: bool) bool {
    if (actual == VT_UNKNOWN or expect == VT_UNKNOWN) return true;
    if (isRefType(actual) and isRefType(expect) and actual_nullable and !expect_nullable) return false;
    if (!isRefType(actual) and !isRefType(expect)) return actual == expect;
    return valSubtype(m, actual, actual_heap, expect, expect_heap);
}
fn refHierarchy(m: *Module, t: u8, heap: i32) u8 {
    if (heap >= 0) {
        const k = heapKind(m, heap);
        return if (k == 0) 1 else 0;
    }
    return switch (t) {
        VT_FUNCREF, VT_NOFUNC => 1,
        VT_EXTERNREF, VT_NOEXTERN => 2,
        VT_EXNREF, VT_NOEXN => 3,
        VT_ANYREF, VT_EQREF, VT_STRUCTREF, VT_ARRAYREF, VT_I31REF, VT_NONE => 0,
        else => 255,
    };
}
pub const MODULE_RETAINED_MAX: u64 = 512 * 1024 * 1024;
fn moduleRetainedBytes(m: *const Module) u64 {
    var bytes: u64 = 0;
    bytes +|= m.total_instrs *| (@sizeOf(Instr) + 4);
    bytes +|= m.total_pool *| 4;
    bytes +|= m.total_elem_items *| 20;
    bytes +|= m.total_type_slots *| 6;
    bytes +|= m.total_field_slots *| (@sizeOf(FieldType) - 6);
    bytes +|= m.total_locals *| 8;
    bytes +|= m.total_stack_kinds;
    bytes +|= m.total_data_bytes;
    bytes +|= m.total_name_bytes;
    bytes +|= @as(u64, m.types_cap) *| @sizeOf(FuncType);
    bytes +|= @as(u64, m.typedefs_cap) *| @sizeOf(TypeDef);
    bytes +|= @as(u64, m.funcs_cap) *| @sizeOf(Func);
    bytes +|= @as(u64, m.tables_cap) *| @sizeOf(Table);
    bytes +|= @as(u64, m.mems_cap) *| @sizeOf(Mem);
    bytes +|= @as(u64, m.globals_cap) *| @sizeOf(Global);
    bytes +|= @as(u64, m.tags_cap) *| @sizeOf(Tag);
    bytes +|= @as(u64, m.imports_cap) *| @sizeOf(ImportDecl);
    bytes +|= @as(u64, m.nexports) *| @sizeOf(Export);
    bytes +|= @as(u64, @intCast(m.export_index_cap)) *| 4;
    bytes +|= @as(u64, m.nelems) *| @sizeOf(ElemSeg);
    bytes +|= @as(u64, m.ndatas) *| @sizeOf(DataSeg);
    bytes +|= @as(u64, m.ntypes) *| 32;
    bytes +|= @as(u64, m.nfuncs) *| 16;
    bytes +|= @as(u64, @intCast(m.equiv_memo_cap)) *| 8;
    if (m.sub_tin != null) bytes +|= @as(u64, m.ntypes) *| 8;
    if (m.func_ref_declared != null) bytes +|= m.nfuncs;
    return bytes;
}
fn moduleRetainedOver(m: *const Module) bool {
    return moduleRetainedBytes(m) > MODULE_RETAINED_MAX;
}
fn moduleRetainedOverExtra(m: *const Module, extra_instr_cap: u64, extra_pool_cap: u64) bool {
    return moduleRetainedBytes(m) +| (extra_instr_cap *| (@sizeOf(Instr) + 4)) +| (extra_pool_cap *| 4) > MODULE_RETAINED_MAX;
}
const InstrVec = struct {
    items: ?[*]Instr = null,
    len: u32 = 0,
    cap: u32 = 0,
    pool: ?[*]u32 = null,
    pool_len: u32 = 0,
    pool_cap: u32 = 0,
    fn push(self: *InstrVec, ins: Instr) bool {
        if (self.items == null and self.len != 0) return false;
        if (self.items == null) self.cap = 0;
        if (self.len == self.cap) {
            if (self.cap > 0x7fffffff) return false;
            const ncap = if (self.cap == 0) 64 else self.cap * 2;
            self.items = growArray(Instr, self.items, ncap) orelse return false;
            self.cap = ncap;
        }
        self.items.?[self.len] = ins;
        self.len += 1;
        return true;
    }
    fn shrinkToFit(self: *InstrVec) void {
        if (self.items) |items| {
            if (self.cap > self.len and self.len > 0) {
                if (growArray(Instr, items, self.len)) |np| {
                    self.items = np;
                    self.cap = self.len;
                }
            }
        }
        if (self.pool) |pool| {
            if (self.pool_cap > self.pool_len and self.pool_len > 0) {
                if (growArray(u32, pool, self.pool_len)) |np| {
                    self.pool = np;
                    self.pool_cap = self.pool_len;
                }
            }
        }
    }
    fn pushPool(self: *InstrVec, v: u32) bool {
        if (self.pool == null and self.pool_len != 0) return false;
        if (self.pool == null) self.pool_cap = 0;
        if (self.pool_len == self.pool_cap) {
            if (self.pool_cap > 0x7fffffff) return false;
            const ncap = if (self.pool_cap == 0) 64 else self.pool_cap * 2;
            self.pool = growArray(u32, self.pool, ncap) orelse return false;
            self.pool_cap = ncap;
        }
        self.pool.?[self.pool_len] = v;
        self.pool_len += 1;
        return true;
    }
};
fn blockType(m: *Module, r: *Reader, ins: *Instr) bool {
    const v = r.slebBits(5, 33);
    if (r.err != OK) return false;
    if (v == -64) {
        ins.a = 0;
        ins.b = 0;
        return true;
    }
    if (v < 0) {
        const t: u8 = switch (v) {
            -1 => VT_I32,
            -2 => VT_I64,
            -3 => VT_F32,
            -4 => VT_F64,
            -5 => VT_V128,
            -16 => VT_FUNCREF,
            -17 => VT_EXTERNREF,
            -23 => VT_EXNREF,
            -18 => VT_ANYREF,
            -19 => VT_EQREF,
            -21 => VT_STRUCTREF,
            -22 => VT_ARRAYREF,
            -20 => VT_I31REF,
            -15 => VT_NONE,
            -13 => VT_NOFUNC,
            -14 => VT_NOEXTERN,
            -24 => VT_NOEXN,
            -25 => {
                r.err = ERR_UNSUPPORTED;
                return false;
            },
            else => {
                r.err = ERR_PARSE;
                return false;
            },
        };
        ins.a = 0;
        ins.b = 1;
        instrClearBlockType(ins, t);
        return true;
    }
    const ti: u32 = @intCast(v);
    if (ti >= m.ntypes or m.types == null) {
        r.err = ERR_VALIDATION;
        return false;
    }
    const ft = m.types.?[ti];
    ins.a = ft.nparams;
    ins.b = ft.nresults;
    instrSetBlockTypeIndex(ins, ti);
    return true;
}
fn decodeMemarg(r: *Reader, ins: *Instr) void {
    const raw = r.u32leb();
    if (raw & 0x40 != 0) {
        instrSetE32(ins, r.u32leb());
        ins.a = raw & ~@as(u32, 0x40);
    } else {
        instrSetE32(ins, 0);
        ins.a = raw;
    }
    ins.b = r.uleb(10);
}
fn decodeOne(m: *Module, r: *Reader, vec: *InstrVec) bool {
    const op = r.byte();
    if (r.err != OK) return false;
    var ins = Instr{ .op = op };
    if (op == 0x06 or op == 0x07 or op == 0x09 or op == 0x18 or op == 0x19) m.has_legacy_exceptions = true;
    switch (op) {
        0x00, 0x01, 0x05, 0x0a, 0x0b, 0x0f, 0x19, 0x1a, 0x1b => {},
        0x02, 0x03, 0x04, 0x06 => {
            if (!blockType(m, r, &ins)) return false;
        },
        0x1f => {
            if (!blockType(m, r, &ins)) return false;
            const n = r.u32leb();
            if (r.err != OK or n > 100000) {
                r.err = ERR_PARSE;
                return false;
            }
            m.total_pool += n * 3;
            if (m.total_pool > 16777216 or moduleRetainedOver(m)) {
                r.err = ERR_PARSE;
                return false;
            }
            instrSetE32(&ins, vec.pool_len);
            instrSetF32(&ins, n);
            var i: u32 = 0;
            while (i < n) : (i += 1) {
                const kind = r.byte();
                if (r.err != OK or kind > 3) {
                    r.err = ERR_PARSE;
                    return false;
                }
                const tag_idx: u32 = if (kind <= 1) r.u32leb() else 0;
                const label = r.u32leb();
                if (r.err != OK or !vec.pushPool(kind) or !vec.pushPool(tag_idx) or !vec.pushPool(label)) {
                    if (r.err == OK) r.err = ERR_OOM;
                    return false;
                }
            }
        },
        0x07, 0x08, 0x09, 0x0c, 0x0d, 0x10, 0x12, 0x14, 0x15, 0x18, 0x20, 0x21, 0x22, 0x23, 0x24, 0xd2, 0xd5, 0xd6 => {
            ins.a = r.u32leb();
        },
        0x13 => {
            ins.a = r.u32leb();
            ins.b = r.u32leb();
        },
        0x0e => {
            const n = r.u32leb();
            if (r.err != OK or n > 1000000) {
                r.err = ERR_PARSE;
                return false;
            }
            m.total_pool += n;
            if (m.total_pool > 16777216 or moduleRetainedOver(m)) {
                r.err = ERR_PARSE;
                return false;
            }
            ins.a = vec.pool_len;
            ins.b = n;
            var i: u32 = 0;
            while (i < n) : (i += 1) {
                const t = r.u32leb();
                if (r.err != OK or !vec.pushPool(t)) {
                    if (r.err == OK) r.err = ERR_OOM;
                    return false;
                }
            }
            instrClearBlockType(&ins, r.u32leb());
        },
        0x11 => {
            ins.a = r.u32leb();
            ins.b = r.u32leb();
        },
        0x1c => {
            const n = r.u32leb();
            if (r.err != OK or n != 1) {
                r.err = ERR_PARSE;
                return false;
            }
            const vt = readValTypeEx(r) orelse {
                if (r.err == OK) r.err = ERR_PARSE;
                return false;
            };
            ins.a = vt.t;
            ins.b = @bitCast(@as(i64, vt.heap));
            instrClearBlockType(&ins, if (vt.nullable) 1 else 0);
        },
        0x25, 0x26 => {
            ins.a = r.u32leb();
        },
        0x28...0x3e => {
            decodeMemarg(r, &ins);
        },
        0x3f, 0x40 => {
            ins.a = r.u32leb();
        },
        0x41 => {
            ins.a = @bitCast(@as(i64, @as(i32, @truncate(r.sleb(5)))));
        },
        0x42 => {
            ins.a = @bitCast(r.sleb(10));
        },
        0x43 => {
            const p = r.bytes(4) orelse return false;
            var bits: u32 = 0;
            for (0..4) |i| bits |= @as(u32, p[i]) << @intCast(i * 8);
            ins.a = bits;
        },
        0x44 => {
            const p = r.bytes(8) orelse return false;
            var bits: u64 = 0;
            for (0..8) |i| bits |= @as(u64, p[i]) << @intCast(i * 8);
            ins.a = bits;
        },
        0x45...0xc4 => {},
        0xd0 => {
            const ht = r.slebBits(5, 33);
            if (r.err != OK) return false;
            if (ht == -25) {
                r.err = ERR_UNSUPPORTED;
                return false;
            }
            const t = heapTypeOf(ht) orelse {
                r.err = ERR_PARSE;
                return false;
            };
            ins.a = t;
            ins.b = @bitCast(ht);
        },
        0xd1, 0xd3, 0xd4 => {},
        0xfb => {
            const sub = r.u32leb();
            if (r.err != OK) return false;
            ins.op = 0xfb0000 | sub;
            switch (sub) {
                0, 1, 6, 7, 16 => {
                    ins.a = r.u32leb();
                },
                2, 3, 4, 5, 8, 9, 10, 17, 18, 19 => {
                    ins.a = r.u32leb();
                    ins.b = r.u32leb();
                },
                11, 12, 13, 14 => {
                    ins.a = r.u32leb();
                },
                20, 21, 22, 23 => {
                    const vt = readHeapType(r) orelse {
                        if (r.err == OK) r.err = ERR_PARSE;
                        return false;
                    };
                    ins.a = vt.t;
                    ins.b = @bitCast(@as(i64, vt.heap));
                    instrClearBlockType(&ins, if (sub == 21 or sub == 23) 1 else 0);
                },
                24, 25 => {
                    instrClearBlockType(&ins, r.byte());
                    ins.a = r.u32leb();
                    const vt1 = readHeapType(r) orelse {
                        if (r.err == OK) r.err = ERR_PARSE;
                        return false;
                    };
                    const vt2 = readHeapType(r) orelse {
                        if (r.err == OK) r.err = ERR_PARSE;
                        return false;
                    };
                    ins.b = @bitCast(@as(i64, vt1.heap));
                    instrSetEHeap(&ins, vt2.heap);
                    instrSetF32(&ins, vt2.t);
                    ins.else_idx = vt1.t;
                    if (r.err != OK or instrD32(ins) > 3) {
                        r.err = ERR_PARSE;
                        return false;
                    }
                },
                15, 26, 27, 28, 29, 30 => {},
                else => {
                    r.err = ERR_UNSUPPORTED;
                    return false;
                },
            }
        },
        0xfc => {
            const sub = r.u32leb();
            if (r.err != OK) return false;
            ins.op = 0xfc0000 | sub;
            switch (sub) {
                0...7 => {},
                8 => {
                    ins.a = r.u32leb();
                    ins.b = r.u32leb();
                },
                9 => {
                    ins.a = r.u32leb();
                },
                10 => {
                    ins.a = r.u32leb();
                    ins.b = r.u32leb();
                },
                11 => {
                    ins.a = r.u32leb();
                },
                12 => {
                    ins.a = r.u32leb();
                    ins.b = r.u32leb();
                },
                13 => {
                    ins.a = r.u32leb();
                },
                14 => {
                    ins.a = r.u32leb();
                    ins.b = r.u32leb();
                },
                15, 16, 17 => {
                    ins.a = r.u32leb();
                },
                else => {
                    r.err = ERR_UNSUPPORTED;
                    return false;
                },
            }
        },
        0xfd => {
            const sub = r.u32leb();
            if (r.err != OK) return false;
            ins.op = 0xfd0000 | sub;
            switch (sub) {
                0...11, 92, 93 => {
                    decodeMemarg(r, &ins);
                },
                84...91 => {
                    decodeMemarg(r, &ins);
                    instrClearBlockType(&ins, r.byte());
                },
                12 => {
                    const p = r.bytes(16) orelse return false;
                    var lo: u64 = 0;
                    var hi: u64 = 0;
                    for (0..8) |i| lo |= @as(u64, p[i]) << @intCast(i * 8);
                    for (0..8) |i| hi |= @as(u64, p[8 + i]) << @intCast(i * 8);
                    ins.a = lo;
                    ins.b = hi;
                },
                13 => {
                    const p = r.bytes(16) orelse return false;
                    var lo: u64 = 0;
                    var hi: u64 = 0;
                    for (0..8) |i| lo |= @as(u64, p[i]) << @intCast(i * 8);
                    for (0..8) |i| hi |= @as(u64, p[8 + i]) << @intCast(i * 8);
                    ins.a = lo;
                    ins.b = hi;
                },
                14...83, 94...275 => {
                    if (sub >= 21 and sub <= 34) ins.a = r.byte();
                },
                else => {
                    r.err = ERR_UNSUPPORTED;
                    return false;
                },
            }
        },
        0xfe => {
            const sub = r.u32leb();
            if (r.err != OK) return false;
            ins.op = 0xfe0000 | sub;
            switch (sub) {
                0x00, 0x01, 0x02 => decodeMemarg(r, &ins),
                0x03 => {
                    if (r.byte() != 0) {
                        r.err = ERR_PARSE;
                        return false;
                    }
                },
                0x10...0x4e => decodeMemarg(r, &ins),
                else => {
                    r.err = ERR_UNSUPPORTED;
                    return false;
                },
            }
        },
        else => {
            r.err = ERR_UNSUPPORTED;
            return false;
        },
    }
    if (r.err != OK) return false;
    if (!vec.push(ins)) {
        r.err = ERR_OOM;
        return false;
    }
    return true;
}
fn resolveBlocks(vec: *InstrVec) c_int {
    const items = vec.items orelse return ERR_PARSE;
    var stack_buf: [1024]u32 = undefined;
    var stack: [*]u32 = &stack_buf;
    var stack_cap: usize = stack_buf.len;
    var stack_heap: ?[*]u32 = null;
    defer if (stack_heap) |hp| c.free(@ptrCast(hp));
    var sp: usize = 0;
    var i: u32 = 0;
    while (i < vec.len) : (i += 1) {
        const op = items[i].op;
        if (op == 0x02 or op == 0x03 or op == 0x04 or op == 0x06 or op == 0x1f) {
            if (sp >= stack_cap) {
                if (stack_cap > 1073741824) return ERR_OOM;
                const ncap = stack_cap * 2;
                const np = allocArray(u32, ncap) orelse return ERR_OOM;
                _ = c.memcpy(np, stack, sp * @sizeOf(u32));
                if (stack_heap) |old| c.free(@ptrCast(old));
                stack_heap = np;
                stack = np;
                stack_cap = ncap;
            }
            stack[sp] = i;
            sp += 1;
        } else if (op == 0x05 or op == 0x07 or op == 0x19) {
            if (sp == 0) return ERR_VALIDATION;
            const open = stack[sp - 1];
            if (op == 0x05) {
                if (items[open].op != 0x04 or items[open].else_idx != 0xffffffff) return ERR_VALIDATION;
            } else {
                if (items[open].op != 0x06) return ERR_VALIDATION;
            }
            if (items[open].else_idx == 0xffffffff) items[open].else_idx = i;
            if (op != 0x05) {
                if (instrE32(items[open]) != 0 and instrE32(items[open]) < vec.len) instrSetF32(&items[instrE32(items[open])], i);
                instrSetE32(&items[open], i);
                instrSetF32(&items[i], 0);
            }
            items[i].end_idx = open;
        } else if (op == 0x18) {
            if (sp == 0) return ERR_VALIDATION;
            sp -= 1;
            const open = stack[sp];
            if (items[open].op != 0x06) return ERR_VALIDATION;
            items[open].end_idx = i;
            items[i].end_idx = open;
            if (items[open].else_idx != 0xffffffff and items[open].else_idx < vec.len) items[items[open].else_idx].end_idx = i;
        } else if (op == 0x0b) {
            if (sp == 0) {
                if (i != vec.len - 1) return ERR_VALIDATION;
                items[i].end_idx = i;
            } else {
                sp -= 1;
                const open = stack[sp];
                items[open].end_idx = i;
                items[i].end_idx = open;
                if (items[open].else_idx != 0xffffffff and items[open].else_idx < vec.len) items[items[open].else_idx].end_idx = i;
            }
        }
    }
    if (sp != 0) return ERR_VALIDATION;
    if (vec.len == 0 or items[vec.len - 1].op != 0x0b) return ERR_VALIDATION;
    return OK;
}
fn decodeExpr(m: *Module, r: *Reader, out: *?[*]Instr, nout: *u32) bool {
    var vec = InstrVec{};
    var depth: u32 = 0;
    while (true) {
        const start = r.pos;
        if (start >= r.len) {
            r.err = ERR_PARSE;
            c.free(vec.items);
            c.free(vec.pool);
            return false;
        }
        if (!decodeOne(m, r, &vec)) {
            c.free(vec.items);
            c.free(vec.pool);
            return false;
        }
        const op = vec.items.?[vec.len - 1].op;
        if (op == 0x0e or op == 0x1f) {
            r.err = ERR_PARSE;
            c.free(vec.items);
            c.free(vec.pool);
            return false;
        }
        if (op == 0x02 or op == 0x03 or op == 0x04 or op == 0x06 or op == 0x1f) depth += 1;
        if (op == 0x18) {
            if (depth == 0) break;
            depth -= 1;
        }
        if (op == 0x0b) {
            if (depth == 0) break;
            depth -= 1;
        }
        if (vec.len > 4000000 or ((vec.len & 0xffff) == 0 and moduleRetainedOverExtra(m, vec.cap, vec.pool_cap))) {
            r.err = ERR_PARSE;
            c.free(vec.items);
            c.free(vec.pool);
            return false;
        }
    }
    m.total_instrs += vec.len;
    if (m.total_instrs > 16777216 or moduleRetainedOver(m)) {
        r.err = ERR_PARSE;
        c.free(vec.items);
        c.free(vec.pool);
        return false;
    }
    vec.shrinkToFit();
    out.* = vec.items;
    nout.* = vec.len;
    m.total_pool -= vec.pool_len;
    c.free(vec.pool);
    return true;
}
fn readLimits(r: *Reader, min_out: *u64, max_out: *i64, is64: *bool) bool {
    var shared = false;
    return readLimitsShared(r, min_out, max_out, is64, &shared) and !shared;
}
fn readLimitsShared(r: *Reader, min_out: *u64, max_out: *i64, is64: *bool, shared_out: *bool) bool {
    const flags = r.u32leb();
    if (r.err != OK) return false;
    is64.* = (flags & 0x04) != 0;
    shared_out.* = (flags & 0x02) != 0;
    const has_max = (flags & 0x01) != 0;
    if (shared_out.* and !has_max) {
        r.err = ERR_VALIDATION;
        return false;
    }
    if (flags & ~@as(u32, 0x07) != 0) {
        r.err = ERR_PARSE;
        return false;
    }
    min_out.* = if (is64.*) r.uleb(10) else r.u32leb();
    max_out.* = -1;
    if (has_max) {
        const mx = if (is64.*) r.uleb(10) else r.u32leb();
        if (mx > 0x7fffffffffffffff) {
            r.err = ERR_VALIDATION;
            return false;
        }
        max_out.* = @intCast(mx);
        if (min_out.* > mx) {
            r.err = ERR_VALIDATION;
            return false;
        }
    }
    return r.err == OK;
}
fn appendImport(m: *Module, mod_name: [*:0]u8, name: [*:0]u8, kind: u8, index: u32) bool {
    if (m.nimports == 0xffffffff) return false;
    if (!ensureCap(ImportDecl, &m.imports, &m.imports_cap, m.nimports + 1)) return false;
    m.imports.?[m.nimports] = .{ .module = mod_name, .name = name, .kind = kind, .index = index };
    m.nimports += 1;
    return true;
}
const TOMB_CAP: usize = 4096;
var tomb_lock: u32 = 0;
var tomb_module_ring: [TOMB_CAP]usize = @splat(0);
var tomb_module_head: usize = 0;
var tomb_instance_ring: [TOMB_CAP]usize = @splat(0);
var tomb_instance_head: usize = 0;
fn tombLock() void {
    var yields: u32 = 0;
    while (@atomicRmw(u32, &tomb_lock, .Xchg, 1, .seq_cst) != 0) {
        callLockPause(yields);
        yields +|= 1;
    }
}
fn tombUnlock() void {
    @atomicStore(u32, &tomb_lock, 0, .seq_cst);
}
fn tombContains(ring: *const [TOMB_CAP]usize, addr: usize) bool {
    for (ring) |entry| {
        if (entry == addr) return true;
    }
    return false;
}
fn tombAdd(ring: *[TOMB_CAP]usize, head: *usize, addr: usize) void {
    tombLock();
    defer tombUnlock();
    if (tombContains(ring, addr)) return;
    ring[head.* & (TOMB_CAP - 1)] = addr;
    head.* +|= 1;
}
fn tombRemove(ring: *[TOMB_CAP]usize, addr: usize) void {
    tombLock();
    defer tombUnlock();
    for (ring) |*entry| {
        if (entry.* == addr) entry.* = 0;
    }
}
fn tombCheck(ring: *const [TOMB_CAP]usize, addr: usize) bool {
    tombLock();
    defer tombUnlock();
    return tombContains(ring, addr);
}
pub fn destroyModule(m: *Module) void {
    if (tombCheck(&tomb_module_ring, @intFromPtr(m))) return;
    tombAdd(&tomb_module_ring, &tomb_module_head, @intFromPtr(m));
    if (m.types) |types| {
        for (0..(if (m.types_cap > 0) @min(m.ntypes, m.types_cap) else m.ntypes)) |i| {
            c.free(types[i].params);
            c.free(types[i].results);
            c.free(@ptrCast(types[i].params_heap));
            c.free(@ptrCast(types[i].results_heap));
            c.free(types[i].params_nullable);
            c.free(types[i].results_nullable);
        }
        c.free(types);
    }
    if (m.typedefs) |defs| {
        for (0..(if (m.typedefs_cap > 0) @min(m.ntypes, m.typedefs_cap) else m.ntypes)) |i| c.free(@ptrCast(defs[i].fields));
        c.free(@ptrCast(defs));
    }
    if (m.funcs) |funcs| {
        for (0..(if (m.funcs_cap > 0) @min(m.nfuncs, m.funcs_cap) else m.nfuncs)) |i| {
            c.free(funcs[i].code);
            c.free(funcs[i].locals);
            c.free(@ptrCast(funcs[i].locals_heap));
            c.free(funcs[i].locals_nullable);
            c.free(funcs[i].pool);
            c.free(funcs[i].stack_kinds);
            c.free(@ptrCast(funcs[i].stack_kind_offsets));
        }
        c.free(funcs);
    }
    if (m.tables) |tables| {
        for (0..(if (m.tables_cap > 0) @min(m.ntables, m.tables_cap) else m.ntables)) |i| c.free(tables[i].init);
        c.free(tables);
    }
    c.free(m.func_ref_declared);
    c.free(@ptrCast(m.equiv_memo_keys));
    c.free(@ptrCast(m.export_index));
    c.free(@ptrCast(m.sub_tin));
    c.free(@ptrCast(m.sub_tout));
    c.free(m.mems);
    c.free(@ptrCast(m.tags));
    if (m.globals) |globals| {
        for (0..(if (m.globals_cap > 0) @min(m.nglobals, m.globals_cap) else m.nglobals)) |i| c.free(globals[i].init);
        c.free(globals);
    }
    if (m.exports) |exports| {
        for (0..m.nexports) |i| c.free(exports[i].name);
        c.free(exports);
    }
    if (m.imports) |imports| {
        for (0..(if (m.imports_cap > 0) @min(m.nimports, m.imports_cap) else m.nimports)) |i| {
            c.free(imports[i].module);
            c.free(imports[i].name);
        }
        c.free(imports);
    }
    if (m.elems) |elems| {
        for (0..m.nelems) |i| {
            c.free(elems[i].offset);
            c.free(elems[i].items);
            if (elems[i].exprs) |exprs| {
                for (0..@min(elems[i].nitems, 16777216)) |j| c.free(exprs[j]);
                c.free(@ptrCast(exprs));
            }
            c.free(@ptrCast(elems[i].nexprs));
        }
        c.free(elems);
    }
    if (m.datas) |datas| {
        for (0..m.ndatas) |i| {
            c.free(datas[i].offset);
            c.free(datas[i].data);
        }
        c.free(datas);
    }
    c.free(m);
}
fn sectionRank(id: u8) i32 {
    return switch (id) {
        1 => 10,
        2 => 20,
        3 => 30,
        4 => 40,
        5 => 50,
        13 => 55,
        6 => 60,
        7 => 70,
        8 => 80,
        9 => 90,
        12 => 100,
        10 => 110,
        11 => 120,
        else => -1,
    };
}

fn parseFieldType(r: *Reader) ?FieldType {
    if (r.pos < r.len and (r.data[r.pos] == 0x78 or r.data[r.pos] == 0x77)) {
        const packed_kind: u8 = if (r.byte() == 0x78) 1 else 2;
        const mutb = r.byte();
        if (r.err != OK or mutb > 1) return null;
        return .{ .type = VT_I32, .mut = mutb == 1, .packed_kind = packed_kind };
    }
    const vt = readValTypeEx(r) orelse return null;
    const mutb = r.byte();
    if (r.err != OK or mutb > 1) return null;
    return .{ .type = vt.t, .heap = vt.heap, .mut = mutb == 1, .nullable = vt.nullable };
}
fn parseOneSubtype(m: *Module, r: *Reader) bool {
    var super: i32 = -1;
    var final = true;
    if (r.pos >= r.len) return false;
    const peek = r.data[r.pos];
    if (peek == 0x50 or peek == 0x4f) {
        _ = r.byte();
        final = peek == 0x4f;
        const nsup = r.u32leb();
        if (r.err != OK or nsup > 1) return false;
        if (nsup == 1) {
            const sup_idx = r.u32leb();
            if (r.err != OK or sup_idx > 0x7fffffff) return false;
            super = @intCast(sup_idx);
        }
        if (r.err != OK) return false;
    }
    if (m.ntypes >= 1000000) return false;
    const idx = m.ntypes;
    if (!ensureCap(FuncType, &m.types, &m.types_cap, idx + 1)) return false;
    if (!ensureCap(TypeDef, &m.typedefs, &m.typedefs_cap, idx + 1)) return false;
    m.types.?[idx] = .{};
    m.typedefs.?[idx] = .{ .super = super, .final = final };
    m.ntypes = idx + 1;
    if (moduleRetainedOver(m)) return false;
    const form = r.byte();
    if (r.err != OK) return false;
    switch (form) {
        0x60 => {
            m.typedefs.?[idx].kind = 0;
            const np = r.u32leb();
            if (r.err != OK or np > 10000 or np > r.remaining()) return false;
            m.total_type_slots += np;
            if (m.total_type_slots > 8388608 or moduleRetainedOver(m)) return false;
            m.types.?[idx].params = allocArray(u8, np) orelse return false;
            m.types.?[idx].params_heap = allocArray(i32, np) orelse return false;
            m.types.?[idx].params_nullable = allocArray(bool, np) orelse return false;
            m.types.?[idx].nparams = np;
            for (0..np) |j| {
                const vt = readValTypeEx(r) orelse return false;
                m.types.?[idx].params.?[j] = vt.t;
                m.types.?[idx].params_heap.?[j] = vt.heap;
                m.types.?[idx].params_nullable.?[j] = vt.nullable;
            }
            const nr = r.u32leb();
            if (r.err != OK or nr > 10000 or nr > r.remaining()) return false;
            m.total_type_slots += nr;
            if (m.total_type_slots > 8388608 or moduleRetainedOver(m)) return false;
            m.types.?[idx].results = allocArray(u8, nr) orelse return false;
            m.types.?[idx].results_heap = allocArray(i32, nr) orelse return false;
            m.types.?[idx].results_nullable = allocArray(bool, nr) orelse return false;
            m.types.?[idx].nresults = nr;
            for (0..nr) |j| {
                const vt = readValTypeEx(r) orelse return false;
                m.types.?[idx].results.?[j] = vt.t;
                m.types.?[idx].results_heap.?[j] = vt.heap;
                m.types.?[idx].results_nullable.?[j] = vt.nullable;
            }
            return true;
        },
        0x5f => {
            m.typedefs.?[idx].kind = 1;
            const nf = r.u32leb();
            if (r.err != OK or nf > 10000 or nf > r.remaining()) return false;
            m.total_type_slots += nf;
            m.total_field_slots += nf;
            if (m.total_type_slots > 8388608 or moduleRetainedOver(m)) return false;
            m.typedefs.?[idx].fields = allocArray(FieldType, nf) orelse return false;
            m.typedefs.?[idx].nfields = nf;
            for (0..nf) |j| {
                m.typedefs.?[idx].fields.?[j] = parseFieldType(r) orelse return false;
            }
            return true;
        },
        0x5e => {
            m.typedefs.?[idx].kind = 2;
            m.total_type_slots += 1;
            m.total_field_slots += 1;
            if (m.total_type_slots > 8388608 or moduleRetainedOver(m)) return false;
            m.typedefs.?[idx].fields = allocArray(FieldType, 1) orelse return false;
            m.typedefs.?[idx].nfields = 1;
            m.typedefs.?[idx].fields.?[0] = parseFieldType(r) orelse return false;
            return true;
        },
        else => return false,
    }
}
pub const LEGACY_EXCEPTIONS_ACCEPTED: bool = true;
pub fn moduleLegacyExceptionsAccepted(m: *const Module) bool {
    return LEGACY_EXCEPTIONS_ACCEPTED and m.has_legacy_exceptions;
}
pub const BINARY_INVALID: c_int = 0;
pub const BINARY_CORE: c_int = 1;
pub const BINARY_COMPONENT: c_int = 2;
pub const BINARY_COMPONENT_UNSUPPORTED_VERSION: c_int = 3;
pub const BINARY_CORE_UNSUPPORTED_VERSION: c_int = 4;
pub const BINARY_UNKNOWN_LAYER: c_int = 5;
pub fn classifyBinary(bytes: [*]const u8, len: usize) c_int {
    if (len < 8 or bytes[0] != 0 or bytes[1] != 'a' or bytes[2] != 's' or bytes[3] != 'm') return BINARY_INVALID;
    if (bytes[6] == 1 and bytes[7] == 0) {
        if (bytes[5] == 0 and (bytes[4] == 0x0d or bytes[4] == 1)) return BINARY_COMPONENT;
        return BINARY_COMPONENT_UNSUPPORTED_VERSION;
    }
    if (bytes[6] == 0 and bytes[7] == 0) {
        if (bytes[4] == 1 and bytes[5] == 0) return BINARY_CORE;
        return BINARY_CORE_UNSUPPORTED_VERSION;
    }
    return BINARY_UNKNOWN_LAYER;
}
threadlocal var parse_error_code: c_int = ERR_PARSE;
pub const PARSE_DETAIL_NONE: c_int = 0;
pub const PARSE_DETAIL_COMPONENT: c_int = 1;
pub const PARSE_DETAIL_COMPONENT_VERSION: c_int = 2;
pub const PARSE_DETAIL_UNKNOWN_LAYER: c_int = 3;
pub const PARSE_DETAIL_CORE_VERSION: c_int = 4;
pub const PARSE_DETAIL_STRINGREF: c_int = 5;
pub const PARSE_DETAIL_UNSUPPORTED_INSTRUCTION: c_int = 6;
pub const PARSE_DETAIL_UNSUPPORTED: c_int = 7;
threadlocal var parse_error_detail: c_int = PARSE_DETAIL_NONE;
pub fn parseLastErrorCode() c_int {
    return parse_error_code;
}
pub fn parseLastErrorDetail() c_int {
    return parse_error_detail;
}
fn msgHas(msg: [*:0]const u8, needle: []const u8) bool {
    var len: usize = 0;
    while (msg[len] != 0) : (len += 1) {}
    if (needle.len > len) return false;
    var i: usize = 0;
    while (i + needle.len <= len) : (i += 1) {
        var j: usize = 0;
        while (j < needle.len and msg[i + j] == needle[j]) : (j += 1) {}
        if (j == needle.len) return true;
    }
    return false;
}
fn parseDetailForMsg(msg: [*:0]const u8) c_int {
    if (msgHas(msg, "component model binary with")) return PARSE_DETAIL_COMPONENT_VERSION;
    if (msgHas(msg, "component model")) return PARSE_DETAIL_COMPONENT;
    if (msgHas(msg, "unknown layer")) return PARSE_DETAIL_UNKNOWN_LAYER;
    if (msgHas(msg, "unsupported wasm version")) return PARSE_DETAIL_CORE_VERSION;
    if (msgHas(msg, "stringref")) return PARSE_DETAIL_STRINGREF;
    if (msgHas(msg, "unsupported instruction")) return PARSE_DETAIL_UNSUPPORTED_INSTRUCTION;
    if (msgHas(msg, "unsupported")) return PARSE_DETAIL_UNSUPPORTED;
    return PARSE_DETAIL_NONE;
}
fn msgHasUnsupported(msg: [*:0]const u8) bool {
    return msgHas(msg, "unsupported");
}
pub fn parseModule(bytes: [*]const u8, len: usize, err: ?[*]u8, errcap: usize) ?*Module {
    parse_error_code = ERR_PARSE;
    parse_error_detail = PARSE_DETAIL_NONE;
    const fail = struct {
        fn f(m: ?*Module, e: ?[*]u8, cap: usize, msg: [*:0]const u8) ?*Module {
            if (msgHasUnsupported(msg)) parse_error_code = ERR_UNSUPPORTED;
            parse_error_detail = parseDetailForMsg(msg);
            if (m) |mm| destroyModule(mm);
            abi.setErr(e, cap, msg);
            return null;
        }
    }.f;
    if (len < 8 or bytes[0] != 0 or bytes[1] != 'a' or bytes[2] != 's' or bytes[3] != 'm') {
        return fail(null, err, errcap, "invalid wasm magic");
    }
    if (classifyBinary(bytes, len) == BINARY_COMPONENT) {
        return fail(null, err, errcap, "component model binary unsupported: core module required");
    }
    if (classifyBinary(bytes, len) == BINARY_COMPONENT_UNSUPPORTED_VERSION) {
        return fail(null, err, errcap, "component model binary with unsupported version: core module required");
    }
    if (classifyBinary(bytes, len) == BINARY_UNKNOWN_LAYER) {
        return fail(null, err, errcap, "wasm binary with unknown layer: core module required");
    }
    if (bytes[4] != 1 or bytes[5] != 0 or bytes[6] != 0 or bytes[7] != 0) {
        return fail(null, err, errcap, "unsupported wasm version");
    }
    const m = abi.create(Module) orelse return fail(null, err, errcap, "out of memory");
    tombRemove(&tomb_module_ring, @intFromPtr(m));
    m.start = -1;
    m.hash = hashBytes(bytes, len);
    var r = Reader{ .data = bytes, .len = len, .pos = 8 };
    var last_rank: i32 = 0;
    var declared_funcs: u32 = 0;
    var seen_code = false;
    while (r.pos < r.len) {
        const id = r.byte();
        const size = r.u32leb();
        if (r.err != OK or size > r.remaining()) return fail(m, err, errcap, "truncated section");
        var sr = Reader{ .data = r.data + r.pos, .len = size };
        r.pos += size;
        if (id == 0) {
            const cname = sr.name() orelse return fail(m, err, errcap, "bad custom section name");
            c.free(cname);
            continue;
        }
        const rank = sectionRank(id);
        if (rank < 0) return fail(m, err, errcap, if (id == 14) "stringref section unsupported" else "unknown section");
        if (rank <= last_rank) return fail(m, err, errcap, "section out of order or duplicated");
        last_rank = rank;
        switch (id) {
            1 => {
                const n = sr.u32leb();
                if (sr.err != OK or n > 100000) return fail(m, err, errcap, "bad type section");
                for (0..n) |_| {
                    if (sr.pos < sr.len and sr.data[sr.pos] == 0x4e) {
                        _ = sr.byte();
                        const cnt = sr.u32leb();
                        if (sr.err != OK or cnt == 0 or cnt > 100000 or cnt > sr.remaining()) return fail(m, err, errcap, "bad rec group");
                        const rec_lo = m.ntypes;
                        for (0..cnt) |_| {
                            if (!parseOneSubtype(m, &sr)) return fail(m, err, errcap, if (sr.err == ERR_UNSUPPORTED) "stringref type unsupported" else "bad type definition");
                        }
                        for (rec_lo..m.ntypes) |ri| {
                            m.typedefs.?[ri].rec_lo = rec_lo;
                            m.typedefs.?[ri].rec_hi = m.ntypes;
                        }
                    } else {
                        const rec_lo = m.ntypes;
                        if (!parseOneSubtype(m, &sr)) return fail(m, err, errcap, if (sr.err == ERR_UNSUPPORTED) "stringref type unsupported" else "bad type definition");
                        m.typedefs.?[rec_lo].rec_lo = rec_lo;
                        m.typedefs.?[rec_lo].rec_hi = rec_lo + 1;
                    }
                }
            },
            2 => {
                const n = sr.u32leb();
                if (sr.err != OK or n > 100000) return fail(m, err, errcap, "bad import section");
                for (0..n) |_| {
                    const mod_name = sr.name() orelse return fail(m, err, errcap, "bad import module name");
                    const nm = sr.name() orelse {
                        c.free(mod_name);
                        return fail(m, err, errcap, "bad import name");
                    };
                    m.total_name_bytes += c.strlen(mod_name) + c.strlen(nm) + 2;
                    if (moduleRetainedOver(m)) {
                        c.free(mod_name);
                        c.free(nm);
                        return fail(m, err, errcap, "module too large");
                    }
                    const kind = sr.byte();
                    var index: u32 = 0;
                    var ok = true;
                    switch (kind) {
                        0 => {
                            const ti = sr.u32leb();
                            if (sr.err != OK or ti >= m.ntypes) {
                                ok = false;
                            } else {
                                if (!ensureCap(Func, &m.funcs, &m.funcs_cap, m.nfuncs + 1)) {
                                    ok = false;
                                } else {
                                    m.funcs.?[m.nfuncs] = .{ .type_idx = ti, .import_idx = @intCast(m.nimports) };
                                    index = m.nfuncs;
                                    m.nfuncs += 1;
                                    m.nfunc_imports += 1;
                                }
                            }
                        },
                        1 => {
                            const etx = readValTypeEx(&sr);
                            const et: ?u8 = if (etx) |x| x.t else null;
                            var mn: u64 = 0;
                            var mx: i64 = -1;
                            var is64 = false;
                            if (et == null or !isRefType(et.?) or !readLimits(&sr, &mn, &mx, &is64)) {
                                ok = false;
                            } else {
                                if (!ensureCap(Table, &m.tables, &m.tables_cap, m.ntables + 1)) {
                                    ok = false;
                                } else {
                                    m.tables.?[m.ntables] = .{ .elem_type = et.?, .elem_heap = etx.?.heap, .min = mn, .max = mx, .import_idx = @intCast(m.nimports), .is64 = is64, .elem_nullable = etx.?.nullable };
                                    index = m.ntables;
                                    m.ntables += 1;
                                }
                            }
                        },
                        2 => {
                            var mn: u64 = 0;
                            var mx: i64 = -1;
                            var is64 = false;
                            var shared = false;
                            if (!readLimitsShared(&sr, &mn, &mx, &is64, &shared) or (!is64 and mn > 65536) or (mx > 65536 and !is64)) {
                                ok = false;
                            } else {
                                if (!ensureCap(Mem, &m.mems, &m.mems_cap, m.nmems + 1)) {
                                    ok = false;
                                } else {
                                    m.mems.?[m.nmems] = .{ .min = mn, .max = mx, .import_idx = @intCast(m.nimports), .memory64 = is64, .shared = shared };
                                    index = m.nmems;
                                    m.nmems += 1;
                                }
                            }
                        },
                        3 => {
                            const gtx = readValTypeEx(&sr);
                            const gt: ?u8 = if (gtx) |x| x.t else null;
                            const mutb = sr.byte();
                            if (gt == null or mutb > 1 or sr.err != OK) {
                                ok = false;
                            } else {
                                if (!ensureCap(Global, &m.globals, &m.globals_cap, m.nglobals + 1)) {
                                    ok = false;
                                } else {
                                    m.globals.?[m.nglobals] = .{ .type = gt.?, .heap = gtx.?.heap, .mut = mutb == 1, .import_idx = @intCast(m.nimports), .nullable = gtx.?.nullable };
                                    index = m.nglobals;
                                    m.nglobals += 1;
                                    m.nglobal_imports += 1;
                                }
                            }
                        },
                        4 => {
                            const attr = sr.byte();
                            const ti = sr.u32leb();
                            if (sr.err != OK or attr != 0 or ti >= m.ntypes or m.types.?[ti].nresults != 0) {
                                ok = false;
                            } else {
                                if (!ensureCap(Tag, &m.tags, &m.tags_cap, m.ntags + 1)) {
                                    ok = false;
                                } else {
                                    m.tags.?[m.ntags] = .{ .type_idx = ti, .import_idx = @intCast(m.nimports) };
                                    index = m.ntags;
                                    m.ntags += 1;
                                }
                            }
                        },
                        else => ok = false,
                    }
                    if (!ok or sr.err != OK) {
                        c.free(mod_name);
                        c.free(nm);
                        return fail(m, err, errcap, "bad import entry");
                    }
                    if (c.strcmp(mod_name, "wasm:js-string") == 0) m.has_js_string_imports = true;
                    if (!appendImport(m, mod_name, nm, kind, index)) {
                        c.free(mod_name);
                        c.free(nm);
                        return fail(m, err, errcap, "out of memory");
                    }
                    if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
                }
            },
            3 => {
                const n = sr.u32leb();
                if (sr.err != OK or n > 1000000) return fail(m, err, errcap, "bad function section");
                declared_funcs = n;
                if (!ensureCap(Func, &m.funcs, &m.funcs_cap, m.nfuncs + n)) return fail(m, err, errcap, "out of memory");
                if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
                for (0..n) |i| {
                    const ti = sr.u32leb();
                    if (sr.err != OK or ti >= m.ntypes) return fail(m, err, errcap, "function type index out of range");
                    m.funcs.?[m.nfuncs + i] = .{ .type_idx = ti };
                }
                m.nfuncs += n;
            },
            4 => {
                const n = sr.u32leb();
                if (sr.err != OK or n > 10000) return fail(m, err, errcap, "bad table section");
                for (0..n) |_| {
                    var tab = Table{};
                    const first = sr.byte();
                    if (first == 0x67) return fail(m, err, errcap, "stringref type unsupported");
                    if (first == 0x40) {
                        if (sr.byte() != 0) return fail(m, err, errcap, "bad table initializer form");
                        const etx = readValTypeEx(&sr) orelse return fail(m, err, errcap, if (sr.err == ERR_UNSUPPORTED) "stringref type unsupported" else "bad table element type");
                        tab.elem_type = etx.t;
                        tab.elem_heap = etx.heap;
                        tab.elem_nullable = etx.nullable;
                        var is64 = false;
                        if (!readLimits(&sr, &tab.min, &tab.max, &is64)) return fail(m, err, errcap, "bad table limits");
                        tab.is64 = is64;
                        if (!decodeExpr(m, &sr, &tab.init, &tab.ninit)) return fail(m, err, errcap, "bad table initializer");
                    } else if (first == 0x64 or first == 0x63) {
                        const ht = sr.slebBits(5, 33);
                        if (sr.err != OK or ht > 0x7fffffff) return fail(m, err, errcap, "bad table element type");
                        if (ht == -25) return fail(m, err, errcap, "stringref type unsupported");
                        tab.elem_type = heapTypeOf(ht) orelse return fail(m, err, errcap, "bad table element type");
                        tab.elem_heap = if (ht >= 0) @intCast(ht) else -1;
                        tab.elem_nullable = first == 0x63;
                        var is64 = false;
                        if (!readLimits(&sr, &tab.min, &tab.max, &is64)) return fail(m, err, errcap, "bad table limits");
                        tab.is64 = is64;
                    } else {
                        tab.elem_type = valTypeOf(first) orelse return fail(m, err, errcap, "bad table element type");
                        var is64 = false;
                        if (!readLimits(&sr, &tab.min, &tab.max, &is64)) return fail(m, err, errcap, "bad table limits");
                        tab.is64 = is64;
                    }
                    if (!isRefType(tab.elem_type)) {
                        c.free(tab.init);
                        return fail(m, err, errcap, "bad table element type");
                    }
                    if (!ensureCap(Table, &m.tables, &m.tables_cap, m.ntables + 1)) {
                        c.free(tab.init);
                        return fail(m, err, errcap, "out of memory");
                    }
                    m.tables.?[m.ntables] = tab;
                    m.ntables += 1;
                    if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
                }
            },
            5 => {
                const n = sr.u32leb();
                if (sr.err != OK or n > 10000) return fail(m, err, errcap, "bad memory section");
                for (0..n) |_| {
                    var mem = Mem{};
                    if (!readLimitsShared(&sr, &mem.min, &mem.max, &mem.memory64, &mem.shared)) return fail(m, err, errcap, "bad memory limits");
                    if (!mem.memory64 and (mem.min > 65536 or mem.max > 65536)) return fail(m, err, errcap, "memory size exceeds 4GiB");
                    if (!ensureCap(Mem, &m.mems, &m.mems_cap, m.nmems + 1)) return fail(m, err, errcap, "out of memory");
                    m.mems.?[m.nmems] = mem;
                    m.nmems += 1;
                    if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
                }
            },
            13 => {
                const n = sr.u32leb();
                if (sr.err != OK or n > 100000) return fail(m, err, errcap, "bad tag section");
                for (0..n) |_| {
                    const attr = sr.byte();
                    const ti = sr.u32leb();
                    if (sr.err != OK or attr != 0 or ti >= m.ntypes or m.types.?[ti].nresults != 0) return fail(m, err, errcap, "bad tag entry");
                    if (!ensureCap(Tag, &m.tags, &m.tags_cap, m.ntags + 1)) return fail(m, err, errcap, "out of memory");
                    m.tags.?[m.ntags] = .{ .type_idx = ti };
                    m.ntags += 1;
                    if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
                }
            },
            6 => {
                const n = sr.u32leb();
                if (sr.err != OK or n > 100000) return fail(m, err, errcap, "bad global section");
                for (0..n) |_| {
                    var g = Global{};
                    const gtx = readValTypeEx(&sr) orelse return fail(m, err, errcap, "bad global type");
                    g.type = gtx.t;
                    g.heap = gtx.heap;
                    g.nullable = gtx.nullable;
                    const mutb = sr.byte();
                    if (mutb > 1) return fail(m, err, errcap, "bad global mutability");
                    g.mut = mutb == 1;
                    if (!decodeExpr(m, &sr, &g.init, &g.ninit)) return fail(m, err, errcap, "bad global initializer");
                    if (!ensureCap(Global, &m.globals, &m.globals_cap, m.nglobals + 1)) {
                        c.free(g.init);
                        return fail(m, err, errcap, "out of memory");
                    }
                    m.globals.?[m.nglobals] = g;
                    m.nglobals += 1;
                    if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
                }
            },
            7 => {
                const n = sr.u32leb();
                if (sr.err != OK or n > 100000) return fail(m, err, errcap, "bad export section");
                m.exports = allocArray(Export, n) orelse return fail(m, err, errcap, "out of memory");
                m.nexports = n;
                if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
                var export_hcap: usize = 16;
                while (export_hcap < @as(usize, n) * 2 + 1) export_hcap *= 2;
                const export_hash = allocArray(?[*:0]u8, export_hcap) orelse return fail(m, err, errcap, "out of memory");
                defer c.free(@ptrCast(export_hash));
                const export_seed = atomicRmwU64(&next_sparse_seed, 0, 0x9e3779b97f4a7c15) ^ @intFromPtr(m);
                for (0..n) |i| {
                    const nm = sr.name() orelse return fail(m, err, errcap, "bad export name");
                    m.total_name_bytes += c.strlen(nm) + 1;
                    if (moduleRetainedOver(m)) {
                        c.free(nm);
                        return fail(m, err, errcap, "module too large");
                    }
                    const kind = sr.byte();
                    const idx = sr.u32leb();
                    if (sr.err != OK or kind > 4) {
                        c.free(nm);
                        return fail(m, err, errcap, "bad export entry");
                    }
                    const limit: u32 = switch (kind) {
                        0 => m.nfuncs,
                        1 => m.ntables,
                        2 => m.nmems,
                        3 => m.nglobals,
                        else => m.ntags,
                    };
                    if (idx >= limit) {
                        c.free(nm);
                        return fail(m, err, errcap, "export index out of range");
                    }
                    {
                        var h: usize = @truncate(mix64(hashBytes(nm, c.strlen(nm)) ^ export_seed));
                        while (export_hash[h & (export_hcap - 1)]) |existing| {
                            if (c.strcmp(existing, nm) == 0) {
                                c.free(nm);
                                return fail(m, err, errcap, "duplicate export name");
                            }
                            h += 1;
                        }
                        export_hash[h & (export_hcap - 1)] = nm;
                    }
                    m.exports.?[i] = .{ .name = nm, .kind = kind, .index = idx };
                }
            },
            8 => {
                const idx = sr.u32leb();
                if (sr.err != OK or idx >= m.nfuncs) return fail(m, err, errcap, "start function out of range");
                const ft = m.types.?[m.funcs.?[idx].type_idx];
                if (ft.nparams != 0 or ft.nresults != 0) return fail(m, err, errcap, "start function must have type [] -> []");
                m.start = @intCast(idx);
            },
            9 => {
                const n = sr.u32leb();
                if (sr.err != OK or n > 100000) return fail(m, err, errcap, "bad element section");
                m.elems = allocArray(ElemSeg, n) orelse return fail(m, err, errcap, "out of memory");
                m.nelems = n;
                if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
                for (0..n) |i| {
                    var seg = ElemSeg{};
                    seg.kind = sr.u32leb();
                    if (sr.err != OK or seg.kind > 7) return fail(m, err, errcap, "bad element segment kind");
                    seg.active = seg.kind == 0 or seg.kind == 2 or seg.kind == 4 or seg.kind == 6;
                    const exprs = seg.kind >= 4;
                    if (seg.kind == 0 or seg.kind == 4) {
                        seg.table = 0;
                    } else if (seg.kind == 2 or seg.kind == 6) {
                        seg.table = sr.u32leb();
                    }
                    if (seg.active) {
                        if (!decodeExpr(m, &sr, &seg.offset, &seg.noffset)) return fail(m, err, errcap, "bad element offset");
                    }
                    if (seg.kind == 1 or seg.kind == 2 or seg.kind == 3) {
                        if (sr.byte() != 0) return fail(m, err, errcap, "bad element kind byte");
                        seg.elem_type = VT_FUNCREF;
                    } else if (seg.kind >= 5) {
                        const etx = readValTypeEx(&sr) orelse return fail(m, err, errcap, "bad element type");
                        seg.elem_type = etx.t;
                        seg.elem_heap = etx.heap;
                        seg.elem_nullable = etx.nullable;
                    }
                    const cnt = sr.u32leb();
                    if (sr.err != OK or cnt > 10000000 or cnt > sr.remaining()) return fail(m, err, errcap, "bad element count");
                    m.total_elem_items += cnt;
                    if (m.total_elem_items > 33554432 or moduleRetainedOver(m)) return fail(m, err, errcap, "too many element items");
                    seg.items = allocArray(i64, cnt) orelse return fail(m, err, errcap, "out of memory");
                    seg.nitems = cnt;
                    m.elems.?[i] = seg;
                    for (0..cnt) |j| {
                        if (exprs) {
                            var e: ?[*]Instr = null;
                            var ne: u32 = 0;
                            if (!decodeExpr(m, &sr, &e, &ne)) return fail(m, err, errcap, "bad element expression");
                            if (!validateConstExprN(m, e, ne, seg.elem_type, seg.elem_heap, seg.elem_nullable, true)) {
                                c.free(e);
                                return fail(m, err, errcap, "element expression type mismatch");
                            }
                            var val: i64 = -1;
                            var simple = ne == 2 and e.?[1].op == 0x0b;
                            if (simple and e.?[0].op == 0xd2) {
                                val = @intCast(e.?[0].a);
                            } else if (simple and e.?[0].op == 0xd0) {
                                val = -1;
                            } else if (simple and e.?[0].op == 0x23) {
                                val = @bitCast(@as(u64, 0x8000000000000000) | e.?[0].a);
                            } else {
                                simple = false;
                                m.has_elem_exprs = true;
                            }
                            m.elems.?[i].items.?[j] = val;
                            if (simple) {
                                m.total_instrs -= ne;
                                c.free(e);
                            } else {
                                if (m.elems.?[i].exprs == null) {
                                    m.elems.?[i].exprs = allocArray(?[*]Instr, cnt) orelse {
                                        c.free(e);
                                        return fail(m, err, errcap, "out of memory");
                                    };
                                    m.elems.?[i].nexprs = allocArray(u32, cnt) orelse {
                                        c.free(e);
                                        return fail(m, err, errcap, "out of memory");
                                    };
                                    m.elems.?[i].has_exprs = true;
                                }
                                m.elems.?[i].exprs.?[j] = e;
                                m.elems.?[i].nexprs.?[j] = ne;
                            }
                        } else {
                            const fi = sr.u32leb();
                            if (sr.err != OK or fi >= m.nfuncs) return fail(m, err, errcap, "element function index out of range");
                            m.elems.?[i].items.?[j] = @intCast(fi);
                        }
                    }
                    if (seg.active and seg.table >= m.ntables) return fail(m, err, errcap, "element table index out of range");
                }
            },
            12 => {
                m.datacount = sr.u32leb();
                m.has_datacount = true;
                if (sr.err != OK) return fail(m, err, errcap, "bad data count section");
            },
            10 => {
                seen_code = true;
                const n = sr.u32leb();
                if (sr.err != OK or n != declared_funcs) return fail(m, err, errcap, "code and function section size mismatch");
                for (0..n) |i| {
                    const body_size = sr.u32leb();
                    if (sr.err != OK or body_size > sr.remaining()) return fail(m, err, errcap, "truncated function body");
                    var br = Reader{ .data = sr.data + sr.pos, .len = body_size };
                    sr.pos += body_size;
                    const func = &m.funcs.?[m.nfunc_imports + i];
                    const ft = m.types.?[func.type_idx];
                    const ndecl = br.u32leb();
                    if (br.err != OK or ndecl > 100000) return fail(m, err, errcap, "bad local declarations");
                    var total: u32 = ft.nparams;
                    var locals_cap: u32 = ft.nparams;
                    func.locals = allocArray(u8, if (locals_cap == 0) 1 else locals_cap) orelse return fail(m, err, errcap, "out of memory");
                    func.locals_heap = allocArray(i32, if (locals_cap == 0) 1 else locals_cap) orelse return fail(m, err, errcap, "out of memory");
                    func.locals_nullable = allocArray(bool, if (locals_cap == 0) 1 else locals_cap) orelse return fail(m, err, errcap, "out of memory");
                    for (0..ft.nparams) |j| {
                        func.locals.?[j] = ft.params.?[j];
                        func.locals_heap.?[j] = if (ft.params_heap) |h| h[j] else -1;
                        func.locals_nullable.?[j] = if (ft.params_nullable) |h| h[j] else true;
                    }
                    for (0..ndecl) |_| {
                        const cnt = br.u32leb();
                        const ltx = readValTypeEx(&br) orelse return fail(m, err, errcap, "bad local type");
                        const lt = ltx.t;
                        if (br.err != OK or cnt > 1000000 or total + cnt > 1000000) return fail(m, err, errcap, "too many locals");
                        if (m.total_locals + total + cnt > 8388608) return fail(m, err, errcap, "too many locals");
                        if (total + cnt > locals_cap) {
                            locals_cap = if (locals_cap == 0) 16 else locals_cap;
                            while (locals_cap < total + cnt) locals_cap *= 2;
                            func.locals = growArray(u8, func.locals, locals_cap) orelse return fail(m, err, errcap, "out of memory");
                            func.locals_heap = growArray(i32, func.locals_heap, locals_cap) orelse return fail(m, err, errcap, "out of memory");
                            func.locals_nullable = growArray(bool, func.locals_nullable, locals_cap) orelse return fail(m, err, errcap, "out of memory");
                        }
                        for (0..cnt) |j| {
                            func.locals.?[total + j] = lt;
                            func.locals_heap.?[total + j] = ltx.heap;
                            func.locals_nullable.?[total + j] = ltx.nullable;
                        }
                        total += cnt;
                    }
                    if (locals_cap > total and total > 0) {
                        if (growArray(u8, func.locals, total)) |np| func.locals = np;
                        if (growArray(i32, func.locals_heap, total)) |np| func.locals_heap = np;
                        if (growArray(bool, func.locals_nullable, total)) |np| func.locals_nullable = np;
                    }
                    func.nlocals = total;
                    m.total_locals += total;
                    if (m.total_locals > 8388608 or moduleRetainedOver(m)) return fail(m, err, errcap, "too many locals");
                    var vec = InstrVec{};
                    while (br.pos < br.len) {
                        if (!decodeOne(m, &br, &vec)) {
                            c.free(vec.items);
                            c.free(vec.pool);
                            return fail(m, err, errcap, if (br.err == ERR_UNSUPPORTED) "unsupported instruction" else "bad instruction encoding");
                        }
                        if (vec.len > 4000000 or ((vec.len & 0xffff) == 0 and moduleRetainedOverExtra(m, vec.cap, vec.pool_cap))) {
                            c.free(vec.items);
                            c.free(vec.pool);
                            return fail(m, err, errcap, "function too large");
                        }
                    }
                    if (br.err != OK) {
                        c.free(vec.items);
                        c.free(vec.pool);
                        return fail(m, err, errcap, "bad function body");
                    }
                    m.total_instrs += vec.len;
                    if (m.total_instrs > 16777216 or moduleRetainedOver(m)) {
                        c.free(vec.items);
                        c.free(vec.pool);
                        return fail(m, err, errcap, "module too large");
                    }
                    vec.shrinkToFit();
                    func.code = vec.items;
                    func.ncode = vec.len;
                    func.pool = vec.pool;
                    func.npool = vec.pool_len;
                    if (resolveBlocks(&vec) != OK) return fail(m, err, errcap, "unbalanced blocks in function");
                }
            },
            11 => {
                const n = sr.u32leb();
                if (sr.err != OK or n > 100000) return fail(m, err, errcap, "bad data section");
                if (m.has_datacount and m.datacount != n) return fail(m, err, errcap, "data count mismatch");
                m.datas = allocArray(DataSeg, n) orelse return fail(m, err, errcap, "out of memory");
                m.ndatas = n;
                if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
                for (0..n) |i| {
                    var seg = DataSeg{};
                    const kind = sr.u32leb();
                    if (sr.err != OK or kind > 2) return fail(m, err, errcap, "bad data segment kind");
                    if (kind == 0) {
                        seg.active = true;
                        seg.mem = 0;
                        if (!decodeExpr(m, &sr, &seg.offset, &seg.noffset)) return fail(m, err, errcap, "bad data offset");
                    } else if (kind == 2) {
                        seg.active = true;
                        seg.mem = sr.u32leb();
                        if (!decodeExpr(m, &sr, &seg.offset, &seg.noffset)) return fail(m, err, errcap, "bad data offset");
                    }
                    const dlen = sr.u32leb();
                    if (sr.err != OK or dlen > sr.remaining()) return fail(m, err, errcap, "truncated data segment");
                    m.total_data_bytes += dlen;
                    if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
                    const p = sr.bytes(dlen) orelse return fail(m, err, errcap, "truncated data segment");
                    seg.data = allocArray(u8, dlen) orelse return fail(m, err, errcap, "out of memory");
                    _ = c.memcpy(seg.data, p, dlen);
                    seg.len = dlen;
                    m.datas.?[i] = seg;
                    if (seg.active and seg.mem >= m.nmems) return fail(m, err, errcap, "data memory index out of range");
                }
            },
            else => return fail(m, err, errcap, "unknown section"),
        }
        if (sr.err != OK or sr.pos != sr.len) return fail(m, err, errcap, "section size mismatch");
    }
    if (declared_funcs > 0 and !seen_code) return fail(m, err, errcap, "missing code section");
    if (m.has_datacount and m.datacount != m.ndatas) return fail(m, err, errcap, "data count mismatch");
    if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
    if (m.nexports > 64 and m.export_index == null) {
        var ecap: usize = 128;
        while (ecap < @as(usize, m.nexports) * 2) ecap *= 2;
        if (allocArray(u32, ecap)) |index| {
            m.export_index_seed = atomicRmwU64(&next_sparse_seed, 0, 0x9e3779b97f4a7c15) ^ @intFromPtr(m);
            for (0..ecap) |ei| index[ei] = 0xffffffff;
            for (0..m.nexports) |ei| {
                const e = m.exports.?[ei];
                var h: usize = @truncate(mix64(hashBytes(e.name.?, c.strlen(e.name.?)) ^ m.export_index_seed));
                while (index[h & (ecap - 1)] != 0xffffffff) h += 1;
                index[h & (ecap - 1)] = @intCast(ei);
            }
            m.export_index = index;
            m.export_index_cap = ecap;
        }
    }
    const vrc = validateModule(m, err, errcap);
    if (vrc != OK) {
        parse_error_code = vrc;
        parse_error_detail = if (vrc == ERR_UNSUPPORTED) PARSE_DETAIL_UNSUPPORTED else PARSE_DETAIL_NONE;
        destroyModule(m);
        return null;
    }
    if (moduleRetainedOver(m)) return fail(m, err, errcap, "module too large");
    return m;
}
const CtrlFrame = struct {
    op: u32 = 0,
    params: ?[*]const u8 = null,
    params_heap: ?[*]const i32 = null,
    params_nullable: ?[*]const bool = null,
    nparams: u32 = 0,
    results: ?[*]const u8 = null,
    results_heap: ?[*]const i32 = null,
    results_nullable: ?[*]const bool = null,
    nresults: u32 = 0,
    height: u32 = 0,
    is_unreachable: bool = false,
    has_else: bool = false,
    in_catch: bool = false,
    seen_catch_all: bool = false,
    owned_results: bool = false,
};
fn heapSubtypeChain(m: *Module, sub: i32, sup: i32) bool {
    var cur = sub;
    var guard: u32 = 0;
    while (cur >= 0 and guard < 16384) : (guard += 1) {
        if (cur == sup) return true;
        if (cur >= @as(i32, @intCast(m.ntypes)) or m.typedefs == null) return false;
        cur = m.typedefs.?[@intCast(cur)].super;
    }
    return false;
}
fn buildSubtypeIndex(m: *Module) void {
    const n: usize = m.ntypes;
    if (moduleRetainedBytes(m) + @as(u64, @intCast(n)) * 8 > MODULE_RETAINED_MAX) {
        @atomicStore(u32, &m.sub_state, 3, .seq_cst);
        return;
    }
    const defs = m.typedefs orelse {
        @atomicStore(u32, &m.sub_state, 3, .seq_cst);
        return;
    };
    const tin = allocArray(u32, n) orelse {
        @atomicStore(u32, &m.sub_state, 3, .seq_cst);
        return;
    };
    const tout = allocArray(u32, n) orelse {
        c.free(@ptrCast(tin));
        @atomicStore(u32, &m.sub_state, 3, .seq_cst);
        return;
    };
    const counts = allocArray(u32, n + 1) orelse {
        c.free(@ptrCast(tin));
        c.free(@ptrCast(tout));
        @atomicStore(u32, &m.sub_state, 3, .seq_cst);
        return;
    };
    defer c.free(@ptrCast(counts));
    for (0..n) |i| {
        tin[i] = 0xffffffff;
        tout[i] = 0xffffffff;
        const sup = defs[i].super;
        if (sup >= 0 and sup < @as(i32, @intCast(n)) and sup != @as(i32, @intCast(i))) counts[@intCast(sup)] += 1;
    }
    var total: u32 = 0;
    for (0..n) |i| {
        const cnum = counts[i];
        counts[i] = total;
        total += cnum;
    }
    counts[n] = total;
    const children = allocArray(u32, if (total == 0) 1 else total) orelse {
        c.free(@ptrCast(tin));
        c.free(@ptrCast(tout));
        @atomicStore(u32, &m.sub_state, 3, .seq_cst);
        return;
    };
    defer c.free(@ptrCast(children));
    const fill = allocArray(u32, n) orelse {
        c.free(@ptrCast(tin));
        c.free(@ptrCast(tout));
        @atomicStore(u32, &m.sub_state, 3, .seq_cst);
        return;
    };
    defer c.free(@ptrCast(fill));
    for (0..n) |i| fill[i] = counts[i];
    for (0..n) |i| {
        const sup = defs[i].super;
        if (sup >= 0 and sup < @as(i32, @intCast(n)) and sup != @as(i32, @intCast(i))) {
            children[fill[@intCast(sup)]] = @intCast(i);
            fill[@intCast(sup)] += 1;
        }
    }
    const stack = allocArray(u32, 2 * n + 2) orelse {
        c.free(@ptrCast(tin));
        c.free(@ptrCast(tout));
        @atomicStore(u32, &m.sub_state, 3, .seq_cst);
        return;
    };
    defer c.free(@ptrCast(stack));
    var timer: u32 = 0;
    for (0..n) |root| {
        const sup = defs[root].super;
        if (sup >= 0 and sup < @as(i32, @intCast(n)) and sup != @as(i32, @intCast(root))) continue;
        var sp: usize = 0;
        stack[sp] = @intCast(root);
        stack[sp + 1] = 0;
        sp += 2;
        while (sp > 0) {
            sp -= 2;
            const node = stack[sp];
            const phase = stack[sp + 1];
            if (phase == 1) {
                tout[node] = timer - 1;
                continue;
            }
            if (tin[node] != 0xffffffff) continue;
            tin[node] = timer;
            timer += 1;
            stack[sp] = node;
            stack[sp + 1] = 1;
            sp += 2;
            var ci: u32 = counts[node + 1];
            while (ci > counts[node]) {
                ci -= 1;
                stack[sp] = children[ci];
                stack[sp + 1] = 0;
                sp += 2;
            }
        }
    }
    m.sub_tin = tin;
    m.sub_tout = tout;
    @atomicStore(u32, &m.sub_state, 2, .seq_cst);
}
fn ensureSubtypeIndex(m: *Module) void {
    if (m.ntypes < 64) return;
    if (@atomicLoad(u32, &m.sub_state, .seq_cst) == 0) {
        if (@cmpxchgStrong(u32, &m.sub_state, 0, 1, .seq_cst, .seq_cst) == null) {
            buildSubtypeIndex(m);
        }
    }
}
pub fn heapSubtype(m: *Module, sub: i32, sup: i32) bool {
    if (sub == sup) return sub >= 0;
    if (sub < 0 or sup < 0 or sub >= @as(i32, @intCast(m.ntypes)) or sup >= @as(i32, @intCast(m.ntypes)) or m.typedefs == null) return false;
    if (m.ntypes >= 64) {
        ensureSubtypeIndex(m);
        const state = @atomicLoad(u32, &m.sub_state, .seq_cst);
        if (state == 2) {
            const tin = m.sub_tin.?;
            const tout = m.sub_tout.?;
            const a = tin[@intCast(sub)];
            const b = tin[@intCast(sup)];
            if (a != 0xffffffff and b != 0xffffffff) return b <= a and a <= tout[@intCast(sup)];
        }
    }
    return heapSubtypeChain(m, sub, sup);
}
pub fn subtypeIndexReady(m: *Module, target: i32) bool {
    if (target < 0 or target >= @as(i32, @intCast(m.ntypes)) or m.ntypes < 64) return false;
    ensureSubtypeIndex(m);
    if (@atomicLoad(u32, &m.sub_state, .seq_cst) != 2) return false;
    const tin = m.sub_tin orelse return false;
    const tout = m.sub_tout orelse return false;
    return tin[@intCast(target)] != 0xffffffff and tout[@intCast(target)] != 0xffffffff;
}
const Validator = struct {
    m: *Module,
    func: *Func,
    stack: ?[*]u8 = null,
    heap_stack: ?[*]i32 = null,
    null_stack: ?[*]bool = null,
    sp: u32 = 0,
    cap: u32 = 0,
    ctrls: ?[*]CtrlFrame = null,
    nctrl: u32 = 0,
    ctrl_cap: u32 = 0,
    max_stack: u32 = 0,
    fn push(self: *Validator, t: u8) bool {
        return self.pushT(t, -1);
    }
    fn pushT(self: *Validator, t: u8, heap: i32) bool {
        return self.pushN(t, heap, true);
    }
    fn pushN(self: *Validator, t: u8, heap: i32, nullable: bool) bool {
        if (self.sp == self.cap) {
            if (self.cap > 0x7fffffff) return false;
            const ncap = if (self.cap == 0) 64 else self.cap * 2;
            self.stack = growArray(u8, self.stack, ncap) orelse return false;
            self.heap_stack = growArray(i32, self.heap_stack, ncap) orelse return false;
            self.null_stack = growArray(bool, self.null_stack, ncap) orelse return false;
            self.cap = ncap;
        }
        self.stack.?[self.sp] = t;
        self.heap_stack.?[self.sp] = heap;
        self.null_stack.?[self.sp] = nullable;
        self.sp += 1;
        if (self.sp > self.max_stack) self.max_stack = self.sp;
        return true;
    }
    fn frame(self: *Validator) *CtrlFrame {
        return &self.ctrls.?[self.nctrl - 1];
    }
    fn popExpect(self: *Validator, expect: u8) bool {
        return self.popExpectT(expect, -1);
    }
    fn popExpectT(self: *Validator, expect: u8, expect_heap: i32) bool {
        return self.popExpectN(expect, expect_heap, true);
    }
    fn popExpectN(self: *Validator, expect: u8, expect_heap: i32, expect_nullable: bool) bool {
        const fr = self.frame();
        if (self.sp == fr.height) {
            return fr.is_unreachable;
        }
        if (self.sp < fr.height) return false;
        self.sp -= 1;
        const actual = self.stack.?[self.sp];
        const actual_heap = self.heap_stack.?[self.sp];
        const actual_nullable = self.null_stack.?[self.sp];
        return valSubtypeN(self.m, actual, actual_heap, actual_nullable, expect, expect_heap, expect_nullable);
    }
    fn popAt(self: *Validator, types: ?[*]const u8, heaps: ?[*]const i32, nullables: ?[*]const bool, i: u32) bool {
        const ts = types orelse return false;
        return self.popExpectN(ts[i], if (heaps) |h| h[i] else -1, if (nullables) |h| h[i] else true);
    }
    fn pushAt(self: *Validator, types: ?[*]const u8, heaps: ?[*]const i32, nullables: ?[*]const bool, i: u32) bool {
        const ts = types orelse return false;
        return self.pushN(ts[i], if (heaps) |h| h[i] else -1, if (nullables) |h| h[i] else true);
    }
    fn popAny(self: *Validator) ?u8 {
        var heap: i32 = -1;
        return self.popAnyT(&heap);
    }
    fn popAnyT(self: *Validator, heap_out: *i32) ?u8 {
        var nullable = true;
        return self.popAnyN(heap_out, &nullable);
    }
    fn popAnyN(self: *Validator, heap_out: *i32, null_out: *bool) ?u8 {
        const fr = self.frame();
        heap_out.* = -1;
        null_out.* = true;
        if (self.sp < fr.height) return null;
        if (self.sp == fr.height) {
            if (fr.is_unreachable) return VT_UNKNOWN;
            return null;
        }
        self.sp -= 1;
        heap_out.* = self.heap_stack.?[self.sp];
        null_out.* = self.null_stack.?[self.sp];
        return self.stack.?[self.sp];
    }
    fn pushCtrl(self: *Validator, fr: CtrlFrame) bool {
        if (self.nctrl == self.ctrl_cap) {
            if (self.ctrl_cap > 0x7fffffff) return false;
            const ncap = if (self.ctrl_cap == 0) 32 else self.ctrl_cap * 2;
            self.ctrls = growArray(CtrlFrame, self.ctrls, ncap) orelse return false;
            self.ctrl_cap = ncap;
        }
        self.ctrls.?[self.nctrl] = fr;
        self.nctrl += 1;
        return true;
    }
    fn labelTypes(self: *Validator, depth: u32) ?CtrlFrame {
        if (depth >= self.nctrl) return null;
        return self.ctrls.?[self.nctrl - 1 - depth];
    }
    fn checkLabel(self: *Validator, depth: u32, keep: bool) bool {
        const fr = self.labelTypes(depth) orelse return false;
        const types = if (fr.op == 0x03) fr.params else fr.results;
        const heaps = if (fr.op == 0x03) fr.params_heap else fr.results_heap;
        const nullables = if (fr.op == 0x03) fr.params_nullable else fr.results_nullable;
        const n = if (fr.op == 0x03) fr.nparams else fr.nresults;
        if (!keep) {
            var i: u32 = n;
            while (i > 0) {
                i -= 1;
                if (!self.popAt(types, heaps, nullables, i)) return false;
            }
            return true;
        }
        if (self.sp < self.frame().height) return false;
        const avail = self.sp - self.frame().height;
        if (avail < n and !self.frame().is_unreachable) return false;
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            if (avail >= n) {
                const actual = self.stack.?[self.sp - n + i];
                const actual_heap = self.heap_stack.?[self.sp - n + i];
                const actual_nullable = self.null_stack.?[self.sp - n + i];
                const expect_heap: i32 = if (heaps) |h| h[i] else -1;
                const expect_nullable: bool = if (nullables) |h| h[i] else true;
                if (actual == VT_UNKNOWN) continue;
                const ts = types orelse return false;
                if (!valSubtypeN(self.m, actual, actual_heap, actual_nullable, ts[i], expect_heap, expect_nullable)) return false;
            }
        }
        return true;
    }
    fn setUnreachable(self: *Validator) void {
        const fr = self.frame();
        self.sp = fr.height;
        fr.is_unreachable = true;
    }
};
fn typeList(m: *Module, ins: Instr, params: *?[*]const u8, params_heap: *?[*]const i32, params_nullable: *?[*]const bool, nparams: *u32, results: *?[*]const u8, results_heap: *?[*]const i32, results_nullable: *?[*]const bool, nresults: *u32, single: *[1]u8) void {
    if (instrBlockTypeIndex(ins)) |bti| {
        if (bti >= m.ntypes or m.types == null) {
            params.* = null;
            params_heap.* = null;
            params_nullable.* = null;
            nparams.* = 0;
            results.* = null;
            results_heap.* = null;
            results_nullable.* = null;
            nresults.* = 0;
            return;
        }
        const ft = m.types.?[bti];
        params.* = ft.params;
        params_heap.* = ft.params_heap;
        params_nullable.* = ft.params_nullable;
        nparams.* = ft.nparams;
        results.* = ft.results;
        results_heap.* = ft.results_heap;
        results_nullable.* = ft.results_nullable;
        nresults.* = ft.nresults;
    } else if (ins.b == 1) {
        single[0] = @truncate(instrD32(ins));
        params.* = null;
        params_heap.* = null;
        params_nullable.* = null;
        nparams.* = 0;
        results.* = single;
        results_heap.* = null;
        results_nullable.* = null;
        nresults.* = 1;
    } else {
        params.* = null;
        params_heap.* = null;
        params_nullable.* = null;
        nparams.* = 0;
        results.* = null;
        results_heap.* = null;
        results_nullable.* = null;
        nresults.* = 0;
    }
}
fn memAddrType(m: *Module, idx: u32) ?u8 {
    if (idx >= m.nmems or m.mems == null) return null;
    return if (m.mems.?[idx].memory64) VT_I64 else VT_I32;
}
pub fn tableIdxType(m: *Module, idx: u64) u8 {
    if (idx >= m.ntables or m.tables == null) return VT_I32;
    return if (m.tables.?[@truncate(idx)].is64) VT_I64 else VT_I32;
}
fn loadStoreInfo(op: u32, result: *u8, size: *u32, is_store: *bool) bool {
    is_store.* = op >= 0x36;
    switch (op) {
        0x28, 0x2a, 0x2c, 0x2d, 0x2e, 0x2f => result.* = VT_I32,
        0x29, 0x2b, 0x30, 0x31, 0x32, 0x33, 0x34, 0x35 => result.* = VT_I64,
        0x2a + 0x100 => result.* = VT_F32,
        else => {},
    }
    switch (op) {
        0x28 => {
            result.* = VT_I32;
            size.* = 4;
        },
        0x29 => {
            result.* = VT_I64;
            size.* = 8;
        },
        0x2a => {
            result.* = VT_F32;
            size.* = 4;
        },
        0x2b => {
            result.* = VT_F64;
            size.* = 8;
        },
        0x2c, 0x2d => {
            result.* = VT_I32;
            size.* = 1;
        },
        0x2e, 0x2f => {
            result.* = VT_I32;
            size.* = 2;
        },
        0x30, 0x31 => {
            result.* = VT_I64;
            size.* = 1;
        },
        0x32, 0x33 => {
            result.* = VT_I64;
            size.* = 2;
        },
        0x34, 0x35 => {
            result.* = VT_I64;
            size.* = 4;
        },
        0x36 => {
            result.* = VT_I32;
            size.* = 4;
        },
        0x37 => {
            result.* = VT_I64;
            size.* = 8;
        },
        0x38 => {
            result.* = VT_F32;
            size.* = 4;
        },
        0x39 => {
            result.* = VT_F64;
            size.* = 8;
        },
        0x3a => {
            result.* = VT_I32;
            size.* = 1;
        },
        0x3b => {
            result.* = VT_I32;
            size.* = 2;
        },
        0x3c => {
            result.* = VT_I64;
            size.* = 1;
        },
        0x3d => {
            result.* = VT_I64;
            size.* = 2;
        },
        0x3e => {
            result.* = VT_I64;
            size.* = 4;
        },
        else => return false,
    }
    return true;
}
fn numericSig(op: u32, pops: *[2]u8, npops: *u32, push_t: *u8) bool {
    npops.* = 0;
    push_t.* = VT_UNKNOWN;
    const one = struct {
        fn f(p: *[2]u8, n: *u32, out: *u8, a: u8, r: u8) void {
            p[0] = a;
            n.* = 1;
            out.* = r;
        }
    }.f;
    const two = struct {
        fn f(p: *[2]u8, n: *u32, out: *u8, a: u8, r: u8) void {
            p[0] = a;
            p[1] = a;
            n.* = 2;
            out.* = r;
        }
    }.f;
    switch (op) {
        0x45 => one(pops, npops, push_t, VT_I32, VT_I32),
        0x46...0x4f => two(pops, npops, push_t, VT_I32, VT_I32),
        0x50 => one(pops, npops, push_t, VT_I64, VT_I32),
        0x51...0x5a => two(pops, npops, push_t, VT_I64, VT_I32),
        0x5b...0x60 => two(pops, npops, push_t, VT_F32, VT_I32),
        0x61...0x66 => two(pops, npops, push_t, VT_F64, VT_I32),
        0x67...0x69 => one(pops, npops, push_t, VT_I32, VT_I32),
        0x6a...0x78 => two(pops, npops, push_t, VT_I32, VT_I32),
        0x79...0x7b => one(pops, npops, push_t, VT_I64, VT_I64),
        0x7c...0x8a => two(pops, npops, push_t, VT_I64, VT_I64),
        0x8b...0x91 => one(pops, npops, push_t, VT_F32, VT_F32),
        0x92...0x98 => two(pops, npops, push_t, VT_F32, VT_F32),
        0x99...0x9f => one(pops, npops, push_t, VT_F64, VT_F64),
        0xa0...0xa6 => two(pops, npops, push_t, VT_F64, VT_F64),
        0xa7 => one(pops, npops, push_t, VT_I64, VT_I32),
        0xa8, 0xa9 => one(pops, npops, push_t, VT_F32, VT_I32),
        0xaa, 0xab => one(pops, npops, push_t, VT_F64, VT_I32),
        0xac, 0xad => one(pops, npops, push_t, VT_I32, VT_I64),
        0xae, 0xaf => one(pops, npops, push_t, VT_F32, VT_I64),
        0xb0, 0xb1 => one(pops, npops, push_t, VT_F64, VT_I64),
        0xb2, 0xb3 => one(pops, npops, push_t, VT_I32, VT_F32),
        0xb4, 0xb5 => one(pops, npops, push_t, VT_I64, VT_F32),
        0xb6 => one(pops, npops, push_t, VT_F64, VT_F32),
        0xb7, 0xb8 => one(pops, npops, push_t, VT_I32, VT_F64),
        0xb9, 0xba => one(pops, npops, push_t, VT_I64, VT_F64),
        0xbb => one(pops, npops, push_t, VT_F32, VT_F64),
        0xbc => one(pops, npops, push_t, VT_F32, VT_I32),
        0xbd => one(pops, npops, push_t, VT_F64, VT_I64),
        0xbe => one(pops, npops, push_t, VT_I32, VT_F32),
        0xbf => one(pops, npops, push_t, VT_I64, VT_F64),
        0xc0, 0xc1 => one(pops, npops, push_t, VT_I32, VT_I32),
        0xc2, 0xc3, 0xc4 => one(pops, npops, push_t, VT_I64, VT_I64),
        else => return false,
    }
    return true;
}
fn validateConstExpr(m: *Module, code: ?[*]Instr, n: u32, expect: u8, expect_heap: i32, allow_global: bool) bool {
    return validateConstExprN(m, code, n, expect, expect_heap, true, allow_global);
}
fn validateConstExprN(m: *Module, code: ?[*]Instr, n: u32, expect: u8, expect_heap: i32, expect_nullable: bool, allow_global: bool) bool {
    if (code == null or n == 0) return false;
    var stack_buf: [256]u8 = undefined;
    var hstack_buf: [256]i32 = @splat(-1);
    var nstack_buf: [256]bool = @splat(true);
    var stack_heap: ?[*]u8 = null;
    var hstack_heap: ?[*]i32 = null;
    var nstack_heap: ?[*]bool = null;
    defer {
        c.free(stack_heap);
        c.free(@ptrCast(hstack_heap));
        c.free(nstack_heap);
    }
    const cap: usize = if (n <= 256) 256 else n;
    const stack: [*]u8 = if (n <= 256) &stack_buf else blk: {
        const hp = allocArray(u8, n) orelse return false;
        stack_heap = hp;
        break :blk hp;
    };
    const hstack: [*]i32 = if (n <= 256) &hstack_buf else blk: {
        const hp = allocArray(i32, n) orelse return false;
        hstack_heap = hp;
        break :blk hp;
    };
    const nstack: [*]bool = if (n <= 256) &nstack_buf else blk: {
        const hp = allocArray(bool, n) orelse return false;
        nstack_heap = hp;
        break :blk hp;
    };
    var sp: usize = 0;
    var i: u32 = 0;
    while (i < n) : (i += 1) {
        const ins = code.?[i];
        switch (ins.op) {
            0x0b => {
                if (i != n - 1) return false;
            },
            0x41, 0x42, 0x43, 0x44, 0xfd000c => {
                if (sp >= cap) return false;
                stack[sp] = switch (ins.op) {
                    0x41 => VT_I32,
                    0x42 => VT_I64,
                    0x43 => VT_F32,
                    0x44 => VT_F64,
                    else => VT_V128,
                };
                hstack[sp] = -1;
                nstack[sp] = true;
                sp += 1;
            },
            0x23 => {
                if (!allow_global or ins.a >= m.nglobal_imports or m.globals == null) return false;
                const g = m.globals.?[@truncate(ins.a)];
                if (g.mut) return false;
                if (sp >= cap) return false;
                stack[sp] = g.type;
                hstack[sp] = g.heap;
                nstack[sp] = g.nullable;
                sp += 1;
            },
            0xd0 => {
                if (sp >= cap) return false;
                const ht: i64 = @bitCast(ins.b);
                if (ht >= m.ntypes) return false;
                stack[sp] = @truncate(ins.a);
                hstack[sp] = if (ht >= 0) @intCast(ht) else -1;
                nstack[sp] = true;
                sp += 1;
            },
            0xd2 => {
                if (ins.a >= m.nfuncs or sp >= cap or m.funcs == null or m.funcs.?[@truncate(ins.a)].type_idx > 0x7fffffff) return false;
                if (m.func_ref_declared) |declared| {
                    if (!declared[@truncate(ins.a)]) return false;
                }
                stack[sp] = VT_FUNCREF;
                hstack[sp] = @intCast(m.funcs.?[@truncate(ins.a)].type_idx);
                nstack[sp] = false;
                sp += 1;
            },
            0xfb0000, 0xfb0001 => {
                if (ins.a >= m.ntypes or m.typedefs == null or m.typedefs.?[@truncate(ins.a)].kind != 1) return false;
                if (ins.a > 0x7fffffff) return false;
                if (ins.op == 0xfb0001) {
                    const ddef = m.typedefs.?[@truncate(ins.a)];
                    if (ddef.nfields > 0 and ddef.fields == null) return false;
                    for (0..ddef.nfields) |fi| {
                        const dft = ddef.fields.?[fi];
                        if (isRefType(dft.type) and !dft.nullable) return false;
                    }
                }
                if (ins.op == 0xfb0000) {
                    const nf = m.typedefs.?[@truncate(ins.a)].nfields;
                    if (nf > 0 and m.typedefs.?[@truncate(ins.a)].fields == null) return false;
                    if (sp < nf) return false;
                    var fi: u32 = 0;
                    while (fi < nf) : (fi += 1) {
                        const ft = m.typedefs.?[@truncate(ins.a)].fields.?[fi];
                        const at = stack[sp - nf + fi];
                        const ah = hstack[sp - nf + fi];
                        if (!valSubtypeN(m, at, ah, nstack[sp - nf + fi], ft.type, ft.heap, ft.nullable)) return false;
                    }
                    sp -= nf;
                }
                if (sp >= cap) return false;
                stack[sp] = VT_STRUCTREF;
                hstack[sp] = @intCast(ins.a);
                nstack[sp] = false;
                sp += 1;
            },
            0xfb0006, 0xfb0007 => {
                if (ins.a >= m.ntypes or ins.a > 0x7fffffff or m.typedefs == null or m.typedefs.?[@truncate(ins.a)].kind != 2 or m.typedefs.?[@truncate(ins.a)].nfields < 1 or m.typedefs.?[@truncate(ins.a)].fields == null) return false;
                if (ins.op == 0xfb0007) {
                    const dft = m.typedefs.?[@truncate(ins.a)].fields.?[0];
                    if (isRefType(dft.type) and !dft.nullable) return false;
                }
                if (ins.op == 0xfb0006) {
                    if (sp < 2 or stack[sp - 1] != VT_I32) return false;
                    const ft = m.typedefs.?[@truncate(ins.a)].fields.?[0];
                    if (!valSubtypeN(m, stack[sp - 2], hstack[sp - 2], nstack[sp - 2], ft.type, ft.heap, ft.nullable)) return false;
                    sp -= 1;
                } else {
                    if (sp < 1 or stack[sp - 1] != VT_I32) return false;
                }
                stack[sp - 1] = VT_ARRAYREF;
                hstack[sp - 1] = @intCast(ins.a);
                nstack[sp - 1] = false;
            },
            0xfb0008 => {
                if (ins.a >= m.ntypes or ins.a > 0x7fffffff or m.typedefs == null or m.typedefs.?[@truncate(ins.a)].kind != 2 or m.typedefs.?[@truncate(ins.a)].nfields < 1 or m.typedefs.?[@truncate(ins.a)].fields == null) return false;
                if (sp < ins.b) return false;
                const ft = m.typedefs.?[@truncate(ins.a)].fields.?[0];
                var fi: u64 = 0;
                while (fi < ins.b) : (fi += 1) {
                    const at = stack[sp - @as(usize, @truncate(ins.b)) + @as(usize, @truncate(fi))];
                    const ah = hstack[sp - @as(usize, @truncate(ins.b)) + @as(usize, @truncate(fi))];
                    if (!valSubtypeN(m, at, ah, nstack[sp - @as(usize, @truncate(ins.b)) + @as(usize, @truncate(fi))], ft.type, ft.heap, ft.nullable)) return false;
                }
                sp -= @truncate(ins.b);
                if (sp >= cap) return false;
                stack[sp] = VT_ARRAYREF;
                hstack[sp] = @intCast(ins.a);
                nstack[sp] = false;
                sp += 1;
            },
            0xfb001c => {
                if (sp < 1 or stack[sp - 1] != VT_I32) return false;
                stack[sp - 1] = VT_I31REF;
                hstack[sp - 1] = -1;
                nstack[sp - 1] = false;
            },
            0x6a, 0x6b, 0x6c => {
                if (sp < 2 or stack[sp - 1] != VT_I32 or stack[sp - 2] != VT_I32) return false;
                sp -= 1;
            },
            0x7c, 0x7d, 0x7e => {
                if (sp < 2 or stack[sp - 1] != VT_I64 or stack[sp - 2] != VT_I64) return false;
                sp -= 1;
            },
            else => return false,
        }
    }
    if (sp != 1) return false;
    return valSubtypeN(m, stack[0], hstack[0], nstack[0], expect, expect_heap, expect_nullable);
}

fn simdValidSub(sub: u32) bool {
    return switch (sub) {
        154, 162, 165, 166, 175, 176, 178, 179, 180, 187, 194, 197, 198, 207, 208, 210, 211, 212, 226, 238 => false,
        else => sub <= 275,
    };
}
fn atomicInfo(sub: u32, size: *u32, ty: *u8) bool {
    const sizes = [_]u32{ 4, 8, 1, 2, 1, 2, 4 };
    const types = [_]u8{ VT_I32, VT_I64, VT_I32, VT_I32, VT_I64, VT_I64, VT_I64 };
    if (sub == 0 or sub == 1) {
        size.* = 4;
        ty.* = VT_I32;
        return true;
    }
    if (sub == 2) {
        size.* = 8;
        ty.* = VT_I64;
        return true;
    }
    if (sub >= 0x10 and sub <= 0x4e) {
        const idx = (sub - 0x10) % 7;
        size.* = sizes[idx];
        ty.* = types[idx];
        return true;
    }
    return false;
}
fn validateAtomic(v: *Validator, ins: Instr) c_int {
    const m = v.m;
    const sub: u32 = ins.op & 0xffff;
    if (sub == 3) return OK;
    var size: u32 = 0;
    var ty: u8 = VT_I32;
    if (!atomicInfo(sub, &size, &ty)) return ERR_VALIDATION;
    const mem_idx: u32 = instrE32(ins);
    const at = memAddrType(m, mem_idx) orelse return ERR_VALIDATION;
    if (sub <= 2 and !m.mems.?[mem_idx].shared) return ERR_VALIDATION;
    const natural: u64 = switch (size) {
        1 => 0,
        2 => 1,
        4 => 2,
        else => 3,
    };
    if (ins.a > natural) return ERR_VALIDATION;
    var ok = true;
    if (sub == 0) {
        if (!v.popExpect(VT_I32)) ok = false;
        if (!v.popExpect(at)) ok = false;
        if (!v.push(VT_I32)) return ERR_OOM;
    } else if (sub == 1 or sub == 2) {
        if (!v.popExpect(VT_I64)) ok = false;
        if (!v.popExpect(ty)) ok = false;
        if (!v.popExpect(at)) ok = false;
        if (!v.push(VT_I32)) return ERR_OOM;
    } else if (sub >= 0x10 and sub <= 0x16) {
        if (!v.popExpect(at)) ok = false;
        if (!v.push(ty)) return ERR_OOM;
    } else if (sub >= 0x17 and sub <= 0x1d) {
        if (!v.popExpect(ty)) ok = false;
        if (!v.popExpect(at)) ok = false;
    } else if (sub >= 0x48) {
        if (!v.popExpect(ty)) ok = false;
        if (!v.popExpect(ty)) ok = false;
        if (!v.popExpect(at)) ok = false;
        if (!v.push(ty)) return ERR_OOM;
    } else {
        if (!v.popExpect(ty)) ok = false;
        if (!v.popExpect(at)) ok = false;
        if (!v.push(ty)) return ERR_OOM;
    }
    return if (ok) OK else ERR_VALIDATION;
}
fn validateSimd(v: *Validator, ins: Instr) c_int {
    const m = v.m;
    const sub: u32 = ins.op & 0xffff;
    if (!simdValidSub(sub)) return ERR_VALIDATION;
    var ok = true;
    const at = memAddrType(m, instrE32(ins)) orelse VT_I32;
    const has_mem = instrE32(ins) < m.nmems;
    if (sub <= 11 or sub == 92 or sub == 93 or (sub >= 84 and sub <= 91)) {
        if (!has_mem) return ERR_VALIDATION;
        const natural: u64 = switch (sub) {
            0, 11 => 4,
            1, 2, 3, 4, 5, 6, 10, 93 => 3,
            7, 84, 88 => 0,
            8, 85, 89 => 1,
            else => 2,
        };
        if (ins.a > natural) ok = false;
        if (sub >= 84 and sub <= 91) {
            const lane_max: u64 = switch (sub) {
                84, 88 => 16,
                85, 89 => 8,
                86, 90 => 4,
                else => 2,
            };
            if (instrD32(ins) >= lane_max) ok = false;
        }
        if (sub == 11 or (sub >= 88 and sub <= 91)) {
            if (!v.popExpect(VT_V128)) ok = false;
            if (!v.popExpect(at)) ok = false;
        } else if (sub >= 84 and sub <= 87) {
            if (!v.popExpect(VT_V128)) ok = false;
            if (!v.popExpect(at)) ok = false;
            if (!v.push(VT_V128)) return ERR_OOM;
        } else {
            if (!v.popExpect(at)) ok = false;
            if (!v.push(VT_V128)) return ERR_OOM;
        }
        return if (ok) OK else ERR_VALIDATION;
    }
    if (sub == 12) {
        if (!v.push(VT_V128)) return ERR_OOM;
        return OK;
    }
    if (sub >= 15 and sub <= 34) {
        if (sub <= 20) {
            const t: u8 = switch (sub) {
                15, 16, 17 => VT_I32,
                18 => VT_I64,
                19 => VT_F32,
                else => VT_F64,
            };
            if (!v.popExpect(t)) ok = false;
            if (!v.push(VT_V128)) return ERR_OOM;
            return if (ok) OK else ERR_VALIDATION;
        }
        const lane_max: u64 = switch (sub) {
            21, 22, 23 => 16,
            24, 25, 26 => 8,
            27, 28, 31, 32 => 4,
            else => 2,
        };
        if (ins.a >= lane_max) ok = false;
        const is_replace = sub == 23 or sub == 26 or sub == 28 or sub == 30 or sub == 32 or sub == 34;
        const lane_t: u8 = switch (sub) {
            29, 30 => VT_I64,
            31, 32 => VT_F32,
            33, 34 => VT_F64,
            else => VT_I32,
        };
        if (is_replace) {
            if (!v.popExpect(lane_t)) ok = false;
            if (!v.popExpect(VT_V128)) ok = false;
            if (!v.push(VT_V128)) return ERR_OOM;
        } else {
            if (!v.popExpect(VT_V128)) ok = false;
            if (!v.push(lane_t)) return ERR_OOM;
        }
        return if (ok) OK else ERR_VALIDATION;
    }
    if (sub == 13) {
        for (0..8) |li| {
            if (((ins.a >> @intCast(li * 8)) & 0xff) >= 32) ok = false;
            if (((ins.b >> @intCast(li * 8)) & 0xff) >= 32) ok = false;
        }
    }
    const ternary = sub == 82 or (sub >= 261 and sub <= 268) or sub == 275;
    const shift_op = sub == 107 or sub == 108 or sub == 109 or sub == 139 or sub == 140 or sub == 141 or sub == 171 or sub == 172 or sub == 173 or sub == 203 or sub == 204 or sub == 205;
    const unary = sub == 77 or sub == 83 or sub == 94 or sub == 95 or sub == 96 or sub == 97 or sub == 98 or sub == 99 or sub == 100 or (sub >= 103 and sub <= 106) or sub == 116 or sub == 117 or sub == 122 or (sub >= 124 and sub <= 129) or sub == 131 or sub == 132 or (sub >= 135 and sub <= 138) or sub == 148 or sub == 160 or sub == 161 or sub == 163 or sub == 164 or (sub >= 167 and sub <= 170) or sub == 192 or sub == 193 or sub == 195 or sub == 196 or (sub >= 199 and sub <= 202) or sub == 224 or sub == 225 or sub == 227 or sub == 236 or sub == 237 or sub == 239 or ((sub >= 248 and sub <= 255) or (sub >= 257 and sub <= 260));
    const test_op = sub == 83 or sub == 99 or sub == 100 or sub == 131 or sub == 132 or sub == 163 or sub == 164 or sub == 195 or sub == 196;
    if (ternary) {
        if (!v.popExpect(VT_V128)) ok = false;
        if (!v.popExpect(VT_V128)) ok = false;
        if (!v.popExpect(VT_V128)) ok = false;
    } else if (shift_op) {
        if (!v.popExpect(VT_I32)) ok = false;
        if (!v.popExpect(VT_V128)) ok = false;
    } else if (unary) {
        if (!v.popExpect(VT_V128)) ok = false;
    } else {
        if (!v.popExpect(VT_V128)) ok = false;
        if (!v.popExpect(VT_V128)) ok = false;
    }
    if (!v.push(if (test_op) VT_I32 else VT_V128)) return ERR_OOM;
    return if (ok) OK else ERR_VALIDATION;
}

fn validateGc(v: *Validator, ins: Instr) c_int {
    const m = v.m;
    const sub: u32 = ins.op & 0xffff;
    var ok = true;
    const type_idx: u32 = @truncate(ins.a);
    if (sub <= 19 and ins.a > 0x7fffffff) return ERR_VALIDATION;
    if (sub == 17 and ins.b > 0x7fffffff) return ERR_VALIDATION;
    if ((sub == 8 or sub == 9 or sub == 10 or sub == 18 or sub == 19) and ins.b > 0xffffffff) return ERR_VALIDATION;
    if ((sub == 20 or sub == 21 or sub == 22 or sub == 23) and ins.a > 0xff) return ERR_VALIDATION;
    if ((sub == 24 or sub == 25) and ins.a > 0xffffffff) return ERR_VALIDATION;
    const def_ok = type_idx < m.ntypes and m.typedefs != null;
    switch (sub) {
        0, 1 => {
            if (!def_ok or m.typedefs.?[type_idx].kind != 1) return ERR_VALIDATION;
            const def = m.typedefs.?[type_idx];
            if (def.nfields > 0 and def.fields == null) return ERR_VALIDATION;
            if (sub == 1) {
                for (0..def.nfields) |fi| {
                    const dft = def.fields.?[fi];
                    if (isRefType(dft.type) and !dft.nullable) ok = false;
                }
            }
            if (sub == 0) {
                var i: u32 = def.nfields;
                while (i > 0) {
                    i -= 1;
                    const ft = def.fields.?[i];
                    if (!v.popExpectN(ft.type, ft.heap, ft.nullable)) ok = false;
                }
            }
            if (!v.pushN(VT_STRUCTREF, @intCast(type_idx), false)) return ERR_OOM;
        },
        2, 3, 4 => {
            if (!def_ok or m.typedefs.?[type_idx].kind != 1) return ERR_VALIDATION;
            const def = m.typedefs.?[type_idx];
            if (ins.b >= def.nfields or def.fields == null) return ERR_VALIDATION;
            if (!v.popExpectT(VT_STRUCTREF, @intCast(type_idx))) ok = false;
            const ft = def.fields.?[@truncate(ins.b)];
            if ((sub == 2) != (ft.packed_kind == 0)) ok = false;
            if (!v.pushN(ft.type, ft.heap, ft.nullable)) return ERR_OOM;
        },
        5 => {
            if (!def_ok or m.typedefs.?[type_idx].kind != 1) return ERR_VALIDATION;
            const def = m.typedefs.?[type_idx];
            if (ins.b >= def.nfields or def.fields == null) return ERR_VALIDATION;
            const ft = def.fields.?[@truncate(ins.b)];
            if (!ft.mut) ok = false;
            if (!v.popExpectN(ft.type, ft.heap, ft.nullable)) ok = false;
            if (!v.popExpectT(VT_STRUCTREF, @intCast(type_idx))) ok = false;
        },
        6 => {
            if (!def_ok or m.typedefs.?[type_idx].kind != 2 or m.typedefs.?[type_idx].nfields < 1 or m.typedefs.?[type_idx].fields == null) return ERR_VALIDATION;
            if (!v.popExpect(VT_I32)) ok = false;
            const ft = m.typedefs.?[type_idx].fields.?[0];
            if (!v.popExpectN(ft.type, ft.heap, ft.nullable)) ok = false;
            if (!v.pushN(VT_ARRAYREF, @intCast(type_idx), false)) return ERR_OOM;
        },
        7, 9, 10 => {
            if (!def_ok or m.typedefs.?[type_idx].kind != 2 or m.typedefs.?[type_idx].nfields < 1 or m.typedefs.?[type_idx].fields == null) return ERR_VALIDATION;
            if (sub == 7) {
                const dft = m.typedefs.?[type_idx].fields.?[0];
                if (isRefType(dft.type) and !dft.nullable) ok = false;
            }
            if (sub == 10 and ins.b < m.nelems and m.elems != null) {
                const seg = m.elems.?[@truncate(ins.b)];
                const dft = m.typedefs.?[type_idx].fields.?[0];
                if (!valSubtypeN(m, seg.elem_type, seg.elem_heap, seg.elem_nullable, dft.type, dft.heap, dft.nullable)) ok = false;
            }
            if (sub == 9 and (!m.has_datacount or ins.b >= m.datacount)) ok = false;
            if (sub == 9 and isRefType(m.typedefs.?[type_idx].fields.?[0].type)) ok = false;
            if (sub == 10 and (ins.b >= m.nelems or m.elems == null)) ok = false;
            if (!v.popExpect(VT_I32)) ok = false;
            if (sub != 7 and !v.popExpect(VT_I32)) ok = false;
            if (!v.pushN(VT_ARRAYREF, @intCast(type_idx), false)) return ERR_OOM;
        },
        8 => {
            if (!def_ok or m.typedefs.?[type_idx].kind != 2 or m.typedefs.?[type_idx].nfields < 1 or m.typedefs.?[type_idx].fields == null) return ERR_VALIDATION;
            const ft = m.typedefs.?[type_idx].fields.?[0];
            var i: u32 = @truncate(ins.b);
            while (i > 0) {
                i -= 1;
                if (!v.popExpectN(ft.type, ft.heap, ft.nullable)) ok = false;
            }
            if (!v.pushN(VT_ARRAYREF, @intCast(type_idx), false)) return ERR_OOM;
        },
        11, 12, 13 => {
            if (!def_ok or m.typedefs.?[type_idx].kind != 2 or m.typedefs.?[type_idx].nfields < 1 or m.typedefs.?[type_idx].fields == null) return ERR_VALIDATION;
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.popExpectT(VT_ARRAYREF, @intCast(type_idx))) ok = false;
            const ft = m.typedefs.?[type_idx].fields.?[0];
            if ((sub == 11) != (ft.packed_kind == 0)) ok = false;
            if (!v.pushN(ft.type, ft.heap, ft.nullable)) return ERR_OOM;
        },
        14 => {
            if (!def_ok or m.typedefs.?[type_idx].kind != 2 or m.typedefs.?[type_idx].nfields < 1 or m.typedefs.?[type_idx].fields == null) return ERR_VALIDATION;
            const ft = m.typedefs.?[type_idx].fields.?[0];
            if (!ft.mut) ok = false;
            if (!v.popExpectN(ft.type, ft.heap, ft.nullable)) ok = false;
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.popExpectT(VT_ARRAYREF, @intCast(type_idx))) ok = false;
        },
        15 => {
            var operand_heap: i32 = -1;
            const operand = v.popAnyT(&operand_heap) orelse VT_UNKNOWN;
            if (operand_heap >= 0) {
                if (heapKind(m, operand_heap) != 2) ok = false;
            } else if (operand != VT_ARRAYREF and operand != VT_NONE and operand != VT_UNKNOWN) ok = false;
            if (!v.push(VT_I32)) return ERR_OOM;
        },
        16 => {
            if (!def_ok or m.typedefs.?[type_idx].kind != 2 or m.typedefs.?[type_idx].nfields < 1 or m.typedefs.?[type_idx].fields == null) return ERR_VALIDATION;
            const ft = m.typedefs.?[type_idx].fields.?[0];
            if (!ft.mut) ok = false;
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.popExpectN(ft.type, ft.heap, ft.nullable)) ok = false;
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.popExpectT(VT_ARRAYREF, @intCast(type_idx))) ok = false;
        },
            17 => {
                const src_idx: u32 = @truncate(ins.b);
            if (!def_ok or src_idx >= m.ntypes or m.typedefs.?[type_idx].kind != 2 or m.typedefs.?[src_idx].kind != 2 or m.typedefs.?[type_idx].nfields < 1 or m.typedefs.?[type_idx].fields == null or m.typedefs.?[src_idx].nfields < 1 or m.typedefs.?[src_idx].fields == null) return ERR_VALIDATION;
                if (!m.typedefs.?[type_idx].fields.?[0].mut) ok = false;
            {
                const dft = m.typedefs.?[type_idx].fields.?[0];
                const sft = m.typedefs.?[src_idx].fields.?[0];
                if (!valSubtypeN(m, sft.type, sft.heap, sft.nullable, dft.type, dft.heap, dft.nullable)) ok = false;
            }
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.popExpectT(VT_ARRAYREF, @intCast(src_idx))) ok = false;
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.popExpectT(VT_ARRAYREF, @intCast(type_idx))) ok = false;
        },
            18, 19 => {
                if (!def_ok or m.typedefs.?[type_idx].kind != 2 or m.typedefs.?[type_idx].nfields < 1 or m.typedefs.?[type_idx].fields == null) return ERR_VALIDATION;
                if (!m.typedefs.?[type_idx].fields.?[0].mut) ok = false;
            if (sub == 18 and (!m.has_datacount or ins.b >= m.datacount)) ok = false;
            if (sub == 18 and isRefType(m.typedefs.?[type_idx].fields.?[0].type)) ok = false;
            if (sub == 19 and (ins.b >= m.nelems or m.elems == null)) ok = false;
            if (sub == 19 and ins.b < m.nelems and m.elems != null) {
                const seg = m.elems.?[@truncate(ins.b)];
                const dft = m.typedefs.?[type_idx].fields.?[0];
                if (!valSubtypeN(m, seg.elem_type, seg.elem_heap, seg.elem_nullable, dft.type, dft.heap, dft.nullable)) ok = false;
            }
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.popExpectT(VT_ARRAYREF, @intCast(type_idx))) ok = false;
        },
        20, 21, 22, 23 => {
            var actual_heap: i32 = -1;
            const t = v.popAnyT(&actual_heap) orelse VT_UNKNOWN;
            const target_t: u8 = @truncate(ins.a);
            const target_heap64: i64 = @bitCast(ins.b);
            if (target_heap64 < -2147483648 or target_heap64 > 2147483647) return ERR_VALIDATION;
            const target_heap: i32 = @intCast(target_heap64);
            if (!isRefType(target_t)) ok = false;
            if (target_heap >= m.ntypes) ok = false;
            if (t != VT_UNKNOWN) {
                if (!isRefType(t)) ok = false;
                if (refHierarchy(m, t, actual_heap) != refHierarchy(m, target_t, target_heap)) ok = false;
            }
            if (sub == 20 or sub == 21) {
                if (!v.push(VT_I32)) return ERR_OOM;
            } else {
                if (!v.pushN(target_t, target_heap, instrD32(ins) != 0)) return ERR_OOM;
            }
        },
        24, 25 => {
            const fr = v.labelTypes(@truncate(ins.a)) orelse return ERR_VALIDATION;
            const n = if (fr.op == 0x03) fr.nparams else fr.nresults;
            if (n == 0) ok = false;
            const src_t: u8 = @truncate(ins.else_idx);
            const src_heap64: i64 = @bitCast(ins.b);
            if (src_heap64 < -2147483648 or src_heap64 > 2147483647) return ERR_VALIDATION;
            const src_heap: i32 = @intCast(src_heap64);
            const dst_t: u8 = @truncate(instrF32(ins));
            const dst_heap: i32 = instrEHeap(ins);
            if (!isRefType(src_t) or !isRefType(dst_t)) ok = false;
            if (refHierarchy(m, src_t, src_heap) != refHierarchy(m, dst_t, dst_heap)) ok = false;
            if (src_heap >= m.ntypes or dst_heap >= m.ntypes) ok = false;
            if (!valSubtypeN(m, dst_t, dst_heap, instrD32(ins) & 2 != 0, src_t, src_heap, instrD32(ins) & 1 != 0)) ok = false;
            var actual_heap: i32 = -1;
            var actual_nullable = true;
            const actual = v.popAnyN(&actual_heap, &actual_nullable) orelse VT_UNKNOWN;
            const src_nullable = instrD32(ins) & 1 != 0;
            const dst_nullable = instrD32(ins) & 2 != 0;
            if (actual != VT_UNKNOWN and !valSubtypeN(m, actual, actual_heap, actual_nullable, src_t, src_heap, src_nullable)) ok = false;
            const label_types = if (fr.op == 0x03) fr.params else fr.results;
            const label_heaps = if (fr.op == 0x03) fr.params_heap else fr.results_heap;
            const label_nullables = if (fr.op == 0x03) fr.params_nullable else fr.results_nullable;
            if (n > 0 and label_types != null) {
                const lt = label_types.?[n - 1];
                const lh: i32 = if (label_heaps) |h| h[n - 1] else -1;
                const ln: bool = if (label_nullables) |h| h[n - 1] else true;
                const branch_t = if (sub == 24) dst_t else src_t;
                const branch_heap = if (sub == 24) dst_heap else src_heap;
                const branch_nullable = if (sub == 24) dst_nullable else src_nullable;
                if (!valSubtypeN(m, branch_t, branch_heap, branch_nullable, lt, lh, ln)) ok = false;
                if (n > 1) {
                    var i: u32 = 0;
                    while (i + 1 < n) : (i += 1) {
                        if (v.sp - v.frame().height >= n - 1) {
                            const at = v.stack.?[v.sp - (n - 1) + i];
                            const ah = v.heap_stack.?[v.sp - (n - 1) + i];
                            const an = v.null_stack.?[v.sp - (n - 1) + i];
                            const et = label_types.?[i];
                            const eh: i32 = if (label_heaps) |h| h[i] else -1;
                            const en: bool = if (label_nullables) |h| h[i] else true;
                            if (at != VT_UNKNOWN and !valSubtypeN(m, at, ah, an, et, eh, en)) ok = false;
                        }
                    }
                }
            }
            const fall_t = if (sub == 24) src_t else dst_t;
            const fall_heap = if (sub == 24) src_heap else dst_heap;
            const fall_nullable = if (sub == 24) src_nullable else dst_nullable;
            if (!v.pushN(fall_t, fall_heap, fall_nullable)) return ERR_OOM;
        },
        26 => {
            var t_heap: i32 = -1;
            var t_nullable = true;
            const t = v.popAnyN(&t_heap, &t_nullable) orelse VT_UNKNOWN;
            if (t != VT_UNKNOWN and !valSubtypeN(m, t, t_heap, t_nullable, VT_EXTERNREF, -1, true)) ok = false;
            if (!v.pushN(VT_ANYREF, -1, t_nullable)) return ERR_OOM;
        },
        27 => {
            var t_heap: i32 = -1;
            var t_nullable = true;
            const t = v.popAnyN(&t_heap, &t_nullable) orelse VT_UNKNOWN;
            if (t != VT_UNKNOWN and refHierarchy(m, t, t_heap) != 0) ok = false;
            if (!v.pushN(VT_EXTERNREF, -1, t_nullable)) return ERR_OOM;
        },
        28 => {
            if (!v.popExpect(VT_I32)) ok = false;
            if (!v.pushN(VT_I31REF, -1, false)) return ERR_OOM;
        },
        29, 30 => {
            if (!v.popExpect(VT_I31REF)) ok = false;
            if (!v.push(VT_I32)) return ERR_OOM;
        },
        else => return ERR_VALIDATION,
    }
    return if (ok) OK else ERR_VALIDATION;
}
fn validateFunc(m: *Module, func: *Func) c_int {
    if (m.types == null or func.type_idx >= m.ntypes) return ERR_VALIDATION;
    const ft = m.types.?[func.type_idx];
    if ((ft.nparams > 0 and ft.params == null) or (ft.nresults > 0 and ft.results == null)) return ERR_VALIDATION;
    var v = Validator{ .m = m, .func = func };
    defer {
        var ci: u32 = 0;
        while (v.ctrls != null and ci < v.nctrl) : (ci += 1) {
            if (v.ctrls.?[ci].owned_results and v.ctrls.?[ci].results != null) c.free(@constCast(v.ctrls.?[ci].results.?));
        }
        c.free(v.stack);
        c.free(@ptrCast(v.heap_stack));
        c.free(v.null_stack);
        c.free(v.ctrls);
    }
    if (!v.pushCtrl(.{ .op = 0x02, .params = null, .nparams = 0, .results = ft.results, .results_heap = ft.results_heap, .results_nullable = ft.results_nullable, .nresults = ft.nresults, .height = 0 })) return ERR_OOM;
    const code = func.code orelse return ERR_VALIDATION;
    var kinds_buf: ?[*]u8 = null;
    var kinds_len: usize = 0;
    var kinds_cap: usize = 0;
    var kind_offsets: ?[*]u32 = null;
    var kinds_transferred = false;
    defer if (!kinds_transferred) {
        c.free(kinds_buf);
        c.free(@ptrCast(kind_offsets));
    };
    if (func.stack_kinds == null and func.ncode <= 1000000 and m.total_stack_kinds < 16777216) {
        kind_offsets = allocArray(u32, @as(usize, func.ncode) + 1);
    }
    var pc: u32 = 0;
    while (pc < func.ncode) : (pc += 1) {
        kinds_done: {
        if (kind_offsets) |offsets| {
            offsets[pc] = @intCast(kinds_len);
            if (kinds_len + v.sp > 8388608 or m.total_stack_kinds + kinds_len + v.sp > 16777216) {
                c.free(kinds_buf);
                kinds_buf = null;
                c.free(@ptrCast(kind_offsets));
                kind_offsets = null;
            } else {
                if (kinds_len + v.sp > kinds_cap) {
                    var ncap: usize = if (kinds_cap == 0) 256 else kinds_cap;
                    while (ncap < kinds_len + v.sp) ncap *= 2;
                    kinds_buf = growArray(u8, kinds_buf, ncap) orelse {
                        c.free(@ptrCast(kind_offsets));
                        kind_offsets = null;
                        kinds_cap = 0;
                        break :kinds_done;
                    };
                    kinds_cap = ncap;
                }
                for (0..v.sp) |si| {
                    const t = v.stack.?[si];
                    const h = v.heap_stack.?[si];
                    kinds_buf.?[kinds_len + si] = if (gcRefSlotMark(m, t, h)) 1 else if (t == VT_EXNREF) 2 else if (isRefType(t)) 3 else 0;
                }
                kinds_len += v.sp;
            }
        }
        }
        const ins = code[pc];
        const op = ins.op;
        var ok = true;
        switch (op) {
            0x00 => v.setUnreachable(),
            0x01 => {},
            0x02, 0x03, 0x06, 0x1f => {
                var params: ?[*]const u8 = null;
                var params_heap: ?[*]const i32 = null;
                var params_nullable: ?[*]const bool = null;
                var nparams: u32 = 0;
                var results: ?[*]const u8 = null;
                var results_heap: ?[*]const i32 = null;
                var results_nullable: ?[*]const bool = null;
                var nresults: u32 = 0;
                var single: [1]u8 = .{0};
                typeList(m, ins, &params, &params_heap, &params_nullable, &nparams, &results, &results_heap, &results_nullable, &nresults, &single);
                var stored_params: ?[*]const u8 = params;
                var stored_results: ?[*]const u8 = results;
                var stored_results_heap: ?[*]const i32 = results_heap;
                var stored_results_nullable: ?[*]const bool = results_nullable;
                var owned_results = false;
                var owned_transferred = false;
                defer if (owned_results and !owned_transferred) c.free(@constCast(stored_results.?));
                if (instrBlockTypeIndex(ins) == null and ins.b == 1) {
                    const buf = allocArray(u8, 1) orelse return ERR_OOM;
                    buf[0] = @truncate(instrD32(ins));
                    stored_results = buf;
                    stored_results_heap = null;
                    stored_results_nullable = null;
                    stored_params = null;
                    owned_results = true;
                }
                if (instrBlockTypeIndex(ins) != null and (m.typedefs == null or instrD32(ins) >= m.ntypes or m.typedefs.?[@as(u32, instrD32(ins))].kind != 0)) ok = false;
                var i: u32 = nparams;
                while (i > 0) {
                    i -= 1;
                    if (!v.popAt(params, params_heap, params_nullable, i)) ok = false;
                }
                const height = v.sp;
                i = 0;
                while (i < nparams) : (i += 1) {
                    if (!v.pushAt(params, params_heap, params_nullable, i)) return ERR_OOM;
                }
                owned_transferred = true;
                if (!v.pushCtrl(.{ .op = op, .params = stored_params, .params_heap = params_heap, .params_nullable = if (stored_params == null) null else params_nullable, .nparams = nparams, .results = stored_results, .results_heap = stored_results_heap, .results_nullable = stored_results_nullable, .nresults = nresults, .height = height, .owned_results = owned_results })) { if (owned_results) c.free(@constCast(stored_results.?)); return ERR_OOM; }
                if (op == 0x1f) {
                    var catch_keys1: ?[*]u64 = null;
                    var catch_keys2: ?[*]u64 = null;
                    var catch_state: ?[*]u8 = null;
                    var catch_cap: usize = 0;
                    if (instrF32(ins) > 64) {
                        catch_cap = 128;
                        while (catch_cap < @as(usize, instrF32(ins)) * 2) catch_cap *= 2;
                        catch_keys1 = allocArray(u64, catch_cap);
                        catch_keys2 = allocArray(u64, catch_cap);
                        catch_state = allocArray(u8, catch_cap);
                        if (catch_keys1 == null or catch_keys2 == null or catch_state == null) {
                            c.free(@ptrCast(catch_keys1));
                            c.free(@ptrCast(catch_keys2));
                            c.free(catch_state);
                            catch_keys1 = null;
                            catch_keys2 = null;
                            catch_state = null;
                            catch_cap = 0;
                        }
                    }
                    defer {
                        c.free(@ptrCast(catch_keys1));
                        c.free(@ptrCast(catch_keys2));
                        c.free(catch_state);
                    }
                    var ci: u32 = 0;
                    while (ci < instrF32(ins)) : (ci += 1) {
                        const kind = func.pool.?[instrE32(ins) +% ci *% 3];
                        const tag_idx = func.pool.?[instrE32(ins) +% ci *% 3 +% 1];
                        const label = func.pool.?[instrE32(ins) +% ci *% 3 +% 2];
                        const catch_key1 = (@as(u64, kind) << 32) | tag_idx;
                        const catch_key2: u64 = label;
                        var catch_slot: usize = 0;
                        var catch_cached = false;
                        if (catch_state) |state| {
                            catch_slot = @truncate(mix64(catch_key1 ^ (catch_key2 *% 0x9e3779b97f4a7c15)));
                            while (state[catch_slot & (catch_cap - 1)] != 0) {
                                if (catch_keys1.?[catch_slot & (catch_cap - 1)] == catch_key1 and catch_keys2.?[catch_slot & (catch_cap - 1)] == catch_key2) {
                                    if (state[catch_slot & (catch_cap - 1)] == 2) ok = false;
                                    catch_cached = true;
                                    break;
                                }
                                catch_slot += 1;
                            }
                        }
                        if (catch_cached) continue;
                        const ok_before_catch = ok;
                        var tag_params: ?[*]const u8 = null;
                        var ntag_params: u32 = 0;
                        if (kind <= 1) {
                            if (tag_idx >= m.ntags) {
                                ok = false;
                            } else {
                                const tt = m.types.?[m.tags.?[tag_idx].type_idx];
                                tag_params = tt.params;
                                ntag_params = tt.nparams;
                            }
                        }
                        const with_ref: u32 = if (kind == 1 or kind == 3) 1 else 0;
                        var label_types: ?[*]const u8 = null;
                        var label_heap: ?[*]const i32 = null;
                        var label_nullable: ?[*]const bool = null;
                        var nlabel: u32 = 0;
                        if (label == 0) {
                            label_types = stored_results;
                            label_heap = stored_results_heap;
                            label_nullable = stored_results_nullable;
                            nlabel = nresults;
                        } else if (v.labelTypes(label)) |fr| {
                            label_types = if (fr.op == 0x03) fr.params else fr.results;
                            label_heap = if (fr.op == 0x03) fr.params_heap else fr.results_heap;
                            label_nullable = if (fr.op == 0x03) fr.params_nullable else fr.results_nullable;
                            nlabel = if (fr.op == 0x03) fr.nparams else fr.nresults;
                        } else {
                            ok = false;
                        }
                        if (nlabel != ntag_params + with_ref) ok = false;
                        var ti: u32 = 0;
                        while (ti < ntag_params and ti < nlabel) : (ti += 1) {
                            const th: i32 = if (m.tags != null and tag_idx < m.ntags and m.types.?[m.tags.?[tag_idx].type_idx].params_heap != null) m.types.?[m.tags.?[tag_idx].type_idx].params_heap.?[ti] else -1;
                            const tn: bool = if (m.tags != null and tag_idx < m.ntags and m.types.?[m.tags.?[tag_idx].type_idx].params_nullable != null) m.types.?[m.tags.?[tag_idx].type_idx].params_nullable.?[ti] else true;
                            const lh: i32 = if (label_heap) |h| h[ti] else -1;
                            const ln: bool = if (label_nullable) |h| h[ti] else true;
                            if (!valSubtypeN(m, tag_params.?[ti], th, tn, label_types.?[ti], lh, ln)) ok = false;
                        }
                        if (with_ref == 1 and nlabel == ntag_params + 1) {
                            if (label_types.?[ntag_params] != VT_EXNREF) ok = false;
                            const lh: i32 = if (label_heap) |h| h[ntag_params] else -1;
                            if (lh != -1) ok = false;
                        }
                        if (catch_state) |state| {
                            const slot = catch_slot & (catch_cap - 1);
                            catch_keys1.?[slot] = catch_key1;
                            catch_keys2.?[slot] = catch_key2;
                            state[slot] = if (ok or !ok_before_catch) 1 else 2;
                        }
                    }
                }
            },
            0x04 => {
                if (!v.popExpect(VT_I32)) ok = false;
                var params: ?[*]const u8 = null;
                var params_heap: ?[*]const i32 = null;
                var params_nullable: ?[*]const bool = null;
                var nparams: u32 = 0;
                var results: ?[*]const u8 = null;
                var results_heap: ?[*]const i32 = null;
                var results_nullable: ?[*]const bool = null;
                var nresults: u32 = 0;
                var single: [1]u8 = .{0};
                typeList(m, ins, &params, &params_heap, &params_nullable, &nparams, &results, &results_heap, &results_nullable, &nresults, &single);
                var stored_results: ?[*]const u8 = results;
                var stored_results_heap: ?[*]const i32 = results_heap;
                var stored_results_nullable: ?[*]const bool = results_nullable;
                var owned_results = false;
                var owned_transferred = false;
                defer if (owned_results and !owned_transferred) c.free(@constCast(stored_results.?));
                if (instrBlockTypeIndex(ins) == null and ins.b == 1) {
                    const buf = allocArray(u8, 1) orelse return ERR_OOM;
                    buf[0] = @truncate(instrD32(ins));
                    stored_results = buf;
                    stored_results_heap = null;
                    stored_results_nullable = null;
                    owned_results = true;
                }
                if (instrBlockTypeIndex(ins) != null and (m.typedefs == null or instrD32(ins) >= m.ntypes or m.typedefs.?[@as(u32, instrD32(ins))].kind != 0)) ok = false;
                var i: u32 = nparams;
                while (i > 0) {
                    i -= 1;
                    if (!v.popAt(params, params_heap, params_nullable, i)) ok = false;
                }
                const height = v.sp;
                i = 0;
                while (i < nparams) : (i += 1) {
                    if (!v.pushAt(params, params_heap, params_nullable, i)) return ERR_OOM;
                }
                owned_transferred = true;
                if (!v.pushCtrl(.{ .op = op, .params = params, .params_heap = params_heap, .params_nullable = params_nullable, .nparams = nparams, .results = stored_results, .results_heap = stored_results_heap, .results_nullable = stored_results_nullable, .nresults = nresults, .height = height, .owned_results = owned_results })) { if (owned_results) c.free(@constCast(stored_results.?)); return ERR_OOM; }
            },
            0x05 => {
                if (v.nctrl < 2) {
                    ok = false;
                } else {
                    const fr = v.frame().*;
                    if (fr.op != 0x04 or fr.has_else) ok = false;
                    var i: u32 = fr.nresults;
                    while (i > 0) {
                        i -= 1;
                        if (!v.popAt(fr.results, fr.results_heap, fr.results_nullable, i)) ok = false;
                    }
                    if (v.sp != fr.height and !fr.is_unreachable) ok = false;
                    v.sp = fr.height;
                    i = 0;
                    while (i < fr.nparams) : (i += 1) {
                        if (!v.pushAt(fr.params, fr.params_heap, fr.params_nullable, i)) return ERR_OOM;
                    }
                    v.frame().is_unreachable = false;
                    v.frame().has_else = true;
                }
            },
            0x07, 0x19 => {
                if (v.nctrl < 2) {
                    ok = false;
                } else {
                    const fr = v.frame().*;
                    if (fr.op != 0x06 or fr.seen_catch_all) ok = false;
                    var i: u32 = fr.nresults;
                    while (i > 0) {
                        i -= 1;
                        if (!v.popAt(fr.results, fr.results_heap, fr.results_nullable, i)) ok = false;
                    }
                    if (v.sp != fr.height and !fr.is_unreachable) ok = false;
                    v.sp = fr.height;
                    if (op == 0x07) {
                        if (ins.a >= m.ntags) {
                            ok = false;
                        } else {
                            const tt = m.types.?[m.tags.?[@truncate(ins.a)].type_idx];
                            i = 0;
                            while (i < tt.nparams) : (i += 1) {
                                if (!v.pushAt(tt.params, tt.params_heap, tt.params_nullable, i)) return ERR_OOM;
                            }
                        }
                    } else {
                        v.frame().seen_catch_all = true;
                    }
                    v.frame().is_unreachable = false;
                    v.frame().in_catch = true;
                }
            },
            0x18 => {
                const fr = v.frame().*;
                if (fr.op != 0x06 or fr.in_catch) ok = false;
                if (ins.a + 1 >= v.nctrl) {
                    ok = false;
                } else if (v.ctrls.?[v.nctrl - 2 - @as(u32, @truncate(ins.a))].op != 0x06) {
                    ok = false;
                }
                var i: u32 = fr.nresults;
                while (i > 0) {
                    i -= 1;
                    if (!v.popAt(fr.results, fr.results_heap, fr.results_nullable, i)) ok = false;
                }
                if (v.sp != fr.height and !fr.is_unreachable) ok = false;
                v.sp = fr.height;
                i = 0;
                while (i < fr.nresults) : (i += 1) {
                    if (!v.pushAt(fr.results, fr.results_heap, fr.results_nullable, i)) return ERR_OOM;
                }
                if (fr.owned_results) c.free(@constCast(fr.results.?));
                v.nctrl -= 1;
            },
            0x08 => {
                if (ins.a >= m.ntags) {
                    ok = false;
                } else {
                    const tt = m.types.?[m.tags.?[@truncate(ins.a)].type_idx];
                    var i: u32 = tt.nparams;
                    while (i > 0) {
                        i -= 1;
                        if (!v.popAt(tt.params, tt.params_heap, tt.params_nullable, i)) ok = false;
                    }
                }
                v.setUnreachable();
            },
            0x09 => {
                if (ins.a >= v.nctrl) {
                    ok = false;
                } else {
                    const fr = v.ctrls.?[v.nctrl - 1 - @as(u32, @truncate(ins.a))];
                    if (fr.op != 0x06 or !fr.in_catch) ok = false;
                }
                v.setUnreachable();
            },
            0x0a => {
                if (!v.popExpect(VT_EXNREF)) ok = false;
                v.setUnreachable();
            },
            0x12 => {
                if (ins.a >= m.nfuncs) {
                    ok = false;
                } else {
                    const callee = m.types.?[m.funcs.?[@truncate(ins.a)].type_idx];
                    if (callee.nresults != ft.nresults) ok = false;
                    var i: u32 = 0;
                    while (i < callee.nresults and i < ft.nresults) : (i += 1) {
                        const ch: i32 = if (callee.results_heap) |h| h[i] else -1;
                        const fh: i32 = if (ft.results_heap) |h| h[i] else -1;
                        const cn: bool = if (callee.results_nullable) |h| h[i] else true;
                        const fn_: bool = if (ft.results_nullable) |h| h[i] else true;
                        if (!valSubtypeN(m, callee.results.?[i], ch, cn, ft.results.?[i], fh, fn_)) ok = false;
                    }
                    i = callee.nparams;
                    while (i > 0) {
                        i -= 1;
                        if (!v.popAt(callee.params, callee.params_heap, callee.params_nullable, i)) ok = false;
                    }
                }
                v.setUnreachable();
            },
            0x13 => {
                if (ins.a >= m.ntypes or ins.b >= m.ntables or m.typedefs.?[@truncate(ins.a)].kind != 0) {
                    ok = false;
                } else {
                    {
                        const etab = m.tables.?[@truncate(ins.b)];
                        if (!(etab.elem_type == VT_FUNCREF or (etab.elem_heap >= 0 and heapKind(m, etab.elem_heap) == 0))) ok = false;
                    }
                    if (!v.popExpect(tableIdxType(m, ins.b))) ok = false;
                    const callee = m.types.?[@truncate(ins.a)];
                    if (callee.nresults != ft.nresults) ok = false;
                    var i: u32 = 0;
                    while (i < callee.nresults and i < ft.nresults) : (i += 1) {
                        const ch: i32 = if (callee.results_heap) |h| h[i] else -1;
                        const fh: i32 = if (ft.results_heap) |h| h[i] else -1;
                        const cn: bool = if (callee.results_nullable) |h| h[i] else true;
                        const fn_: bool = if (ft.results_nullable) |h| h[i] else true;
                        if (!valSubtypeN(m, callee.results.?[i], ch, cn, ft.results.?[i], fh, fn_)) ok = false;
                    }
                    i = callee.nparams;
                    while (i > 0) {
                        i -= 1;
                        if (!v.popAt(callee.params, callee.params_heap, callee.params_nullable, i)) ok = false;
                    }
                }
                v.setUnreachable();
            },
            0x0b => {
                const fr = v.frame().*;
                if (fr.op == 0x04 and !fr.has_else) {
                    if (fr.nparams != fr.nresults) ok = false;
                    var i: u32 = 0;
                    while (i < fr.nparams and i < fr.nresults) : (i += 1) {
                        const ph: i32 = if (fr.params_heap) |h| h[i] else -1;
                        const rh: i32 = if (fr.results_heap) |h| h[i] else -1;
                        const pn: bool = if (fr.params_nullable) |h| h[i] else true;
                        const rn: bool = if (fr.results_nullable) |h| h[i] else true;
                        if (!valSubtypeN(m, fr.params.?[i], ph, pn, fr.results.?[i], rh, rn)) ok = false;
                    }
                }
                var i: u32 = fr.nresults;
                while (i > 0) {
                    i -= 1;
                    if (!v.popAt(fr.results, fr.results_heap, fr.results_nullable, i)) ok = false;
                }
                if (v.sp != fr.height and !fr.is_unreachable) ok = false;
                v.sp = fr.height;
                i = 0;
                while (i < fr.nresults) : (i += 1) {
                    if (!v.pushAt(fr.results, fr.results_heap, fr.results_nullable, i)) return ERR_OOM;
                }
                if (fr.owned_results) c.free(@constCast(fr.results.?));
                v.nctrl -= 1;
                if (v.nctrl == 0 and pc != func.ncode - 1) ok = false;
            },
            0x0c => {
                if (!v.checkLabel(@truncate(ins.a), false)) ok = false;
                v.setUnreachable();
            },
            0x0d => {
                if (!v.popExpect(VT_I32)) ok = false;
                if (!v.checkLabel(@truncate(ins.a), true)) ok = false;
            },
            0x0e => {
                if (!v.popExpect(VT_I32)) ok = false;
                const def = v.labelTypes(instrD32(ins)) orelse {
                    ok = false;
                    break;
                };
                const def_n = if (def.op == 0x03) def.nparams else def.nresults;
                var label_cache: ?[*]u8 = null;
                if (ins.b > 16) label_cache = allocArray(u8, v.nctrl);
                defer c.free(label_cache);
                var i: u32 = 0;
                while (i < ins.b) : (i += 1) {
                    const t = func.pool.?[@truncate(ins.a + i)];
                    if (label_cache) |cache| {
                        if (t < v.nctrl and cache[t] != 0) {
                            if (cache[t] == 2) ok = false;
                            continue;
                        }
                    }
                    const fr = v.labelTypes(t) orelse {
                        ok = false;
                        break;
                    };
                    const n = if (fr.op == 0x03) fr.nparams else fr.nresults;
                    var target_ok = n == def_n;
                    if (!v.checkLabel(t, true)) target_ok = false;
                    if (!target_ok) ok = false;
                    if (label_cache) |cache| {
                        if (t < v.nctrl) cache[t] = if (target_ok) 1 else 2;
                    }
                }
                if (ok and !v.checkLabel(instrD32(ins), false)) ok = false;
                v.setUnreachable();
            },
            0x0f => {
                var i: u32 = ft.nresults;
                while (i > 0) {
                    i -= 1;
                    if (!v.popAt(ft.results, ft.results_heap, ft.results_nullable, i)) ok = false;
                }
                v.setUnreachable();
            },
            0x10 => {
                if (ins.a >= m.nfuncs) {
                    ok = false;
                } else {
                    const callee = m.types.?[m.funcs.?[@truncate(ins.a)].type_idx];
                    var i: u32 = callee.nparams;
                    while (i > 0) {
                        i -= 1;
                        if (!v.popAt(callee.params, callee.params_heap, callee.params_nullable, i)) ok = false;
                    }
                    i = 0;
                    while (i < callee.nresults) : (i += 1) {
                        if (!v.pushAt(callee.results, callee.results_heap, callee.results_nullable, i)) return ERR_OOM;
                    }
                }
            },
            0x11 => {
                if (ins.a >= m.ntypes or ins.b >= m.ntables or m.typedefs.?[@truncate(ins.a)].kind != 0) {
                    ok = false;
                } else {
                    {
                        const etab = m.tables.?[@truncate(ins.b)];
                        if (!(etab.elem_type == VT_FUNCREF or (etab.elem_heap >= 0 and heapKind(m, etab.elem_heap) == 0))) ok = false;
                    }
                    if (!v.popExpect(tableIdxType(m, ins.b))) ok = false;
                    const callee = m.types.?[@truncate(ins.a)];
                    var i: u32 = callee.nparams;
                    while (i > 0) {
                        i -= 1;
                        if (!v.popAt(callee.params, callee.params_heap, callee.params_nullable, i)) ok = false;
                    }
                    i = 0;
                    while (i < callee.nresults) : (i += 1) {
                        if (!v.pushAt(callee.results, callee.results_heap, callee.results_nullable, i)) return ERR_OOM;
                    }
                }
            },
            0x14, 0x15 => {
                if (ins.a >= m.ntypes or m.typedefs.?[@truncate(ins.a)].kind != 0) {
                    ok = false;
                } else {
                    if (!v.popExpectN(VT_FUNCREF, @intCast(ins.a), false)) ok = false;
                    const callee = m.types.?[@truncate(ins.a)];
                    if (op == 0x15) {
                        if (callee.nresults != ft.nresults) ok = false;
                        var i: u32 = 0;
                        while (i < callee.nresults and i < ft.nresults) : (i += 1) {
                            const ch: i32 = if (callee.results_heap) |h| h[i] else -1;
                            const fh: i32 = if (ft.results_heap) |h| h[i] else -1;
                            const cn: bool = if (callee.results_nullable) |h| h[i] else true;
                            const fn_: bool = if (ft.results_nullable) |h| h[i] else true;
                            if (!valSubtypeN(m, callee.results.?[i], ch, cn, ft.results.?[i], fh, fn_)) ok = false;
                        }
                    }
                    var i: u32 = callee.nparams;
                    while (i > 0) {
                        i -= 1;
                        if (!v.popAt(callee.params, callee.params_heap, callee.params_nullable, i)) ok = false;
                    }
                    if (op == 0x14) {
                        i = 0;
                        while (i < callee.nresults) : (i += 1) {
                            if (!v.pushAt(callee.results, callee.results_heap, callee.results_nullable, i)) return ERR_OOM;
                        }
                    } else {
                        v.setUnreachable();
                    }
                }
            },
            0x1a => {
                if (v.popAny() == null) ok = false;
            },
            0x1b => {
                if (!v.popExpect(VT_I32)) ok = false;
                const t2 = v.popAny() orelse VT_UNKNOWN;
                const t1 = v.popAny() orelse VT_UNKNOWN;
                if (t1 != VT_UNKNOWN and t2 != VT_UNKNOWN and t1 != t2) ok = false;
                if (isRefType(t1) or isRefType(t2)) ok = false;
                const rt = if (t1 != VT_UNKNOWN) t1 else t2;
                if (!v.push(rt)) return ERR_OOM;
            },
            0x1c => {
                if (@as(i64, @bitCast(ins.b)) >= m.ntypes) ok = false;
                if (!v.popExpect(VT_I32)) ok = false;
                if (!v.popExpectN(@truncate(ins.a), @intCast(@as(i64, @bitCast(ins.b))), instrD32(ins) != 0)) ok = false;
                if (!v.popExpectN(@truncate(ins.a), @intCast(@as(i64, @bitCast(ins.b))), instrD32(ins) != 0)) ok = false;
                if (!v.pushN(@truncate(ins.a), @intCast(@as(i64, @bitCast(ins.b))), instrD32(ins) != 0)) return ERR_OOM;
            },
            0x20 => {
                if (ins.a >= func.nlocals) {
                    ok = false;
                } else if (!v.pushN(func.locals.?[@truncate(ins.a)], if (func.locals_heap) |h| h[@truncate(ins.a)] else -1, if (func.locals_nullable) |h| h[@truncate(ins.a)] else true)) return ERR_OOM;
            },
            0x21 => {
                if (ins.a >= func.nlocals or !v.popExpectN(func.locals.?[@truncate(ins.a)], if (func.locals_heap) |h| h[@truncate(ins.a)] else -1, if (func.locals_nullable) |h| h[@truncate(ins.a)] else true)) ok = false;
            },
            0x22 => {
                if (ins.a >= func.nlocals) {
                    ok = false;
                } else {
                    var t_heap: i32 = -1;
                    var t_nullable = true;
                    const t = v.popAnyN(&t_heap, &t_nullable) orelse VT_UNKNOWN;
                    const lt_heap: i32 = if (func.locals_heap) |h| h[@truncate(ins.a)] else -1;
                    const lt_nullable: bool = if (func.locals_nullable) |h| h[@truncate(ins.a)] else true;
                    if (t != VT_UNKNOWN and !valSubtypeN(m, t, t_heap, t_nullable, func.locals.?[@truncate(ins.a)], lt_heap, lt_nullable)) ok = false;
                    if (!v.pushN(func.locals.?[@truncate(ins.a)], lt_heap, lt_nullable)) return ERR_OOM;
                }
            },
            0x23 => {
                if (ins.a >= m.nglobals) {
                    ok = false;
                } else if (!v.pushN(m.globals.?[@truncate(ins.a)].type, m.globals.?[@truncate(ins.a)].heap, m.globals.?[@truncate(ins.a)].nullable)) return ERR_OOM;
            },
            0x24 => {
                if (ins.a >= m.nglobals or !m.globals.?[@truncate(ins.a)].mut or !v.popExpectN(m.globals.?[@truncate(ins.a)].type, m.globals.?[@truncate(ins.a)].heap, m.globals.?[@truncate(ins.a)].nullable)) ok = false;
            },
            0x25 => {
                if (ins.a >= m.ntables) {
                    ok = false;
                } else {
                    if (!v.popExpect(tableIdxType(m, ins.a))) ok = false;
                    if (!v.pushN(m.tables.?[@truncate(ins.a)].elem_type, m.tables.?[@truncate(ins.a)].elem_heap, m.tables.?[@truncate(ins.a)].elem_nullable)) return ERR_OOM;
                }
            },
            0x26 => {
                if (ins.a >= m.ntables) {
                    ok = false;
                } else {
                    if (!v.popExpectN(m.tables.?[@truncate(ins.a)].elem_type, m.tables.?[@truncate(ins.a)].elem_heap, m.tables.?[@truncate(ins.a)].elem_nullable)) ok = false;
                    if (!v.popExpect(tableIdxType(m, ins.a))) ok = false;
                }
            },
            0x28...0x3e => {
                var rt: u8 = 0;
                var size: u32 = 0;
                var is_store = false;
                _ = loadStoreInfo(op, &rt, &size, &is_store);
                const at = memAddrType(m, instrE32(ins)) orelse {
                    ok = false;
                    break;
                };
                const natural: u64 = switch (size) {
                    1 => 0,
                    2 => 1,
                    4 => 2,
                    else => 3,
                };
                if (ins.a > natural) ok = false;
                if (is_store) {
                    if (!v.popExpect(rt)) ok = false;
                    if (!v.popExpect(at)) ok = false;
                } else {
                    if (!v.popExpect(at)) ok = false;
                    if (!v.push(rt)) return ERR_OOM;
                }
            },
            0x3f => {
                const at = memAddrType(m, @truncate(ins.a)) orelse {
                    ok = false;
                    break;
                };
                if (!v.push(at)) return ERR_OOM;
            },
            0x40 => {
                const at = memAddrType(m, @truncate(ins.a)) orelse {
                    ok = false;
                    break;
                };
                if (!v.popExpect(at)) ok = false;
                if (!v.push(at)) return ERR_OOM;
            },
            0x41 => {
                if (!v.push(VT_I32)) return ERR_OOM;
            },
            0x42 => {
                if (!v.push(VT_I64)) return ERR_OOM;
            },
            0x43 => {
                if (!v.push(VT_F32)) return ERR_OOM;
            },
            0x44 => {
                if (!v.push(VT_F64)) return ERR_OOM;
            },
            0x45...0xc4 => {
                var pops: [2]u8 = .{ 0, 0 };
                var npops: u32 = 0;
                var push_t: u8 = 0;
                if (!numericSig(op, &pops, &npops, &push_t)) {
                    ok = false;
                } else {
                    var i: u32 = npops;
                    while (i > 0) {
                        i -= 1;
                        if (!v.popExpect(pops[i])) ok = false;
                    }
                    if (!v.push(push_t)) return ERR_OOM;
                }
            },
            0xd0 => {
                const ht: i64 = @bitCast(ins.b);
                if (ht >= m.ntypes) ok = false;
                if (!v.pushN(@truncate(ins.a), if (ht >= 0) @intCast(ht) else -1, true)) return ERR_OOM;
            },
            0xd4 => {
                var t_heap: i32 = -1;
                var t_nullable = true;
                const t = v.popAnyN(&t_heap, &t_nullable) orelse VT_UNKNOWN;
                if (t != VT_UNKNOWN and !isRefType(t)) ok = false;
                if (!v.pushN(t, t_heap, false)) return ERR_OOM;
            },
            0xd5, 0xd6 => {
                const fr = v.labelTypes(@truncate(ins.a)) orelse {
                    ok = false;
                    break;
                };
                const n = if (fr.op == 0x03) fr.nparams else fr.nresults;
                var t_heap: i32 = -1;
                var t_nullable = true;
                const t = v.popAnyN(&t_heap, &t_nullable) orelse VT_UNKNOWN;
                if (t != VT_UNKNOWN and !isRefType(t)) ok = false;
                if (op == 0xd6) {
                    if (n == 0) {
                        ok = false;
                    } else {
                        const label_types = (if (fr.op == 0x03) fr.params else fr.results).?;
                        const label_heaps = if (fr.op == 0x03) fr.params_heap else fr.results_heap;
                        const label_nullables = if (fr.op == 0x03) fr.params_nullable else fr.results_nullable;
                        const lh: i32 = if (label_heaps) |h| h[n - 1] else -1;
                        const ln: bool = if (label_nullables) |h| h[n - 1] else true;
                        if (t != VT_UNKNOWN and !valSubtypeN(m, t, t_heap, false, label_types[n - 1], lh, ln)) ok = false;
                        if (n > 1) {
                            if (v.sp - v.frame().height < n - 1 and !v.frame().is_unreachable) ok = false;
                            var i: u32 = 0;
                            while (i + 1 < n) : (i += 1) {
                                if (v.sp - v.frame().height >= n - 1) {
                                    const at = v.stack.?[v.sp - (n - 1) + i];
                                    const ah = v.heap_stack.?[v.sp - (n - 1) + i];
                                    const an = v.null_stack.?[v.sp - (n - 1) + i];
                                    const eh: i32 = if (label_heaps) |h| h[i] else -1;
                                    const en: bool = if (label_nullables) |h| h[i] else true;
                                    if (at != VT_UNKNOWN and !valSubtypeN(m, at, ah, an, label_types[i], eh, en)) ok = false;
                                }
                            }
                        }
                    }
                } else {
                    if (!v.checkLabel(@truncate(ins.a), true)) ok = false;
                    if (!v.pushN(t, t_heap, false)) return ERR_OOM;
                }
            },
            0xd1 => {
                const t = v.popAny() orelse VT_UNKNOWN;
                if (t != VT_UNKNOWN and !isRefType(t)) ok = false;
                if (!v.push(VT_I32)) return ERR_OOM;
            },
            0xd2 => {
                if (ins.a >= m.nfuncs or (m.func_ref_declared != null and !m.func_ref_declared.?[@truncate(ins.a)])) {
                    ok = false;
                } else if (!v.pushN(VT_FUNCREF, @intCast(m.funcs.?[@truncate(ins.a)].type_idx), false)) return ERR_OOM;
            },
            0xd3 => {
                if (!v.popExpect(VT_EQREF)) ok = false;
                if (!v.popExpect(VT_EQREF)) ok = false;
                if (!v.push(VT_I32)) return ERR_OOM;
            },
            0xfc0000...0xfc0007 => {
                const sub = op & 0xffff;
                const src: u8 = if (sub < 4) (if (sub < 2) VT_F32 else VT_F64) else (if (sub < 6) VT_F32 else VT_F64);
                const dst: u8 = if (sub < 4) VT_I32 else VT_I64;
                if (!v.popExpect(src)) ok = false;
                if (!v.push(dst)) return ERR_OOM;
            },
            0xfc0008 => {
                if (!m.has_datacount or ins.a >= m.datacount or ins.b >= m.nmems) ok = false;
                const at = memAddrType(m, @truncate(ins.b)) orelse VT_I32;
                if (!v.popExpect(VT_I32)) ok = false;
                if (!v.popExpect(VT_I32)) ok = false;
                if (!v.popExpect(at)) ok = false;
            },
            0xfc0009 => {
                if (!m.has_datacount or ins.a >= m.datacount) ok = false;
            },
            0xfc000a => {
                if (ins.a >= m.nmems or ins.b >= m.nmems) ok = false;
                const at = memAddrType(m, @truncate(ins.a)) orelse VT_I32;
                const bt = memAddrType(m, @truncate(ins.b)) orelse VT_I32;
                const lt = if (at == VT_I64 or bt == VT_I64) VT_I64 else VT_I32;
                if (!v.popExpect(lt)) ok = false;
                if (!v.popExpect(bt)) ok = false;
                if (!v.popExpect(at)) ok = false;
            },
            0xfc000b => {
                if (ins.a >= m.nmems) ok = false;
                const at = memAddrType(m, @truncate(ins.a)) orelse VT_I32;
                if (!v.popExpect(at)) ok = false;
                if (!v.popExpect(VT_I32)) ok = false;
                if (!v.popExpect(at)) ok = false;
            },
            0xfc000c => {
                if (ins.a >= m.nelems or ins.b >= m.ntables) ok = false;
                if (ins.a < m.nelems and ins.b < m.ntables and !valSubtypeN(m, m.elems.?[@truncate(ins.a)].elem_type, m.elems.?[@truncate(ins.a)].elem_heap, m.elems.?[@truncate(ins.a)].elem_nullable, m.tables.?[@truncate(ins.b)].elem_type, m.tables.?[@truncate(ins.b)].elem_heap, m.tables.?[@truncate(ins.b)].elem_nullable)) ok = false;
                if (!v.popExpect(VT_I32)) ok = false;
                if (!v.popExpect(VT_I32)) ok = false;
                if (!v.popExpect(tableIdxType(m, ins.b))) ok = false;
            },
            0xfc000d => {
                if (ins.a >= m.nelems) ok = false;
            },
            0xfc000e => {
                if (ins.a >= m.ntables or ins.b >= m.ntables) ok = false;
                if (ins.a < m.ntables and ins.b < m.ntables and !valSubtypeN(m, m.tables.?[@truncate(ins.b)].elem_type, m.tables.?[@truncate(ins.b)].elem_heap, m.tables.?[@truncate(ins.b)].elem_nullable, m.tables.?[@truncate(ins.a)].elem_type, m.tables.?[@truncate(ins.a)].elem_heap, m.tables.?[@truncate(ins.a)].elem_nullable)) ok = false;
                const len_t: u8 = if (tableIdxType(m, ins.a) == VT_I64 or tableIdxType(m, ins.b) == VT_I64) VT_I64 else VT_I32;
                if (!v.popExpect(len_t)) ok = false;
                if (!v.popExpect(tableIdxType(m, ins.b))) ok = false;
                if (!v.popExpect(tableIdxType(m, ins.a))) ok = false;
            },
            0xfc000f => {
                if (ins.a >= m.ntables) {
                    ok = false;
                } else {
                    if (!v.popExpect(tableIdxType(m, ins.a))) ok = false;
                    if (!v.popExpectN(m.tables.?[@truncate(ins.a)].elem_type, m.tables.?[@truncate(ins.a)].elem_heap, m.tables.?[@truncate(ins.a)].elem_nullable)) ok = false;
                    if (!v.push(tableIdxType(m, ins.a))) return ERR_OOM;
                }
            },
            0xfc0010 => {
                if (ins.a >= m.ntables) {
                    ok = false;
                } else if (!v.push(tableIdxType(m, ins.a))) return ERR_OOM;
            },
            0xfc0011 => {
                if (ins.a >= m.ntables) {
                    ok = false;
                } else {
                    if (!v.popExpect(tableIdxType(m, ins.a))) ok = false;
                    if (!v.popExpectN(m.tables.?[@truncate(ins.a)].elem_type, m.tables.?[@truncate(ins.a)].elem_heap, m.tables.?[@truncate(ins.a)].elem_nullable)) ok = false;
                    if (!v.popExpect(tableIdxType(m, ins.a))) ok = false;
                }
            },
            else => {
                if (op >= 0xfb0000 and op < 0xfc0000) {
                    const src = validateGc(&v, ins);
                    if (src == ERR_OOM) return ERR_OOM;
                    if (src != OK) ok = false;
                } else if (op >= 0xfe0000) {
                    const src = validateAtomic(&v, ins);
                    if (src == ERR_OOM) return ERR_OOM;
                    if (src != OK) ok = false;
                } else if (op >= 0xfd0000) {
                    const src = validateSimd(&v, ins);
                    if (src == ERR_OOM) return ERR_OOM;
                    if (src != OK) ok = false;
                } else {
                    ok = false;
                }
            },
        }
        if (!ok) return ERR_VALIDATION;
        if (v.nctrl == 0) {
            if (pc != func.ncode - 1) return ERR_VALIDATION;
            break;
        }
    }
    if (v.nctrl != 0) return ERR_VALIDATION;
    func.max_stack = if (v.max_stack == 0) 1 else v.max_stack;
    if (kind_offsets) |offsets| {
        offsets[func.ncode] = @intCast(kinds_len);
        if (kinds_buf == null) kinds_buf = allocArray(u8, 1);
        if (kinds_buf != null and kinds_cap > kinds_len and kinds_len > 0) {
            if (growArray(u8, kinds_buf, kinds_len)) |np| kinds_buf = np;
        }
        if (kinds_buf != null and moduleRetainedBytes(m) + kinds_len <= MODULE_RETAINED_MAX) {
            func.stack_kinds = kinds_buf;
            func.stack_kind_offsets = offsets;
            m.total_stack_kinds += kinds_len;
            kinds_transferred = true;
        }
    }
    return OK;
}
fn fieldSubtype(m: *Module, sub: FieldType, sup: FieldType) bool {
    if (sub.packed_kind != sup.packed_kind) return false;
    if (sub.mut != sup.mut) return false;
    if (sub.mut) {
        if (sub.type != sup.type or sub.nullable != sup.nullable) return false;
        if (sub.heap == sup.heap) return true;
        return sub.heap >= 0 and sup.heap >= 0 and typesEqual(m, @intCast(sub.heap), @intCast(sup.heap));
    }
    return valSubtypeN(m, sub.type, sub.heap, sub.nullable, sup.type, sup.heap, sup.nullable);
}
fn markDeclaredFuncRefs(m: *Module, code: ?[*]Instr, n: u32) void {
    const declared = m.func_ref_declared orelse return;
    const instrs = code orelse return;
    for (0..n) |i| {
        if (instrs[i].op == 0xd2 and instrs[i].a < m.nfuncs) declared[@truncate(instrs[i].a)] = true;
    }
}
fn validateModule(m: *Module, err: ?[*]u8, errcap: usize) c_int {
    if (m.func_ref_declared == null) {
        if (moduleRetainedBytes(m) + m.nfuncs > MODULE_RETAINED_MAX) {
            abi.setErr(err, errcap, "module too large");
            return ERR_VALIDATION;
        }
        m.func_ref_declared = allocArray(bool, m.nfuncs) orelse return ERR_OOM;
        for (0..m.nexports) |i| {
            const e = m.exports.?[i];
            if (e.kind == 0 and e.index < m.nfuncs) m.func_ref_declared.?[e.index] = true;
        }
        if (m.start >= 0 and m.start < @as(i32, @intCast(m.nfuncs))) m.func_ref_declared.?[@intCast(m.start)] = true;
        for (0..m.nelems) |i| {
            const seg = m.elems.?[i];
            for (0..seg.nitems) |j| {
                if (seg.items.?[j] >= 0 and seg.items.?[j] < m.nfuncs) m.func_ref_declared.?[@intCast(seg.items.?[j])] = true;
                if (seg.exprs) |exprs| markDeclaredFuncRefs(m, exprs[j], if (seg.nexprs) |ne| ne[j] else 0);
            }
        }
        for (0..m.nglobals) |i| markDeclaredFuncRefs(m, m.globals.?[i].init, m.globals.?[i].ninit);
        for (0..m.ntables) |i| markDeclaredFuncRefs(m, m.tables.?[i].init, m.tables.?[i].ninit);
    }
    {
        var hi: u32 = 0;
        while (hi < m.ntypes) : (hi += 1) {
            const ft = m.types.?[hi];
            var j: u32 = 0;
            while (j < ft.nparams) : (j += 1) {
                const h: i32 = if (ft.params_heap) |ph| ph[j] else -1;
                if (h >= @as(i32, @intCast(m.ntypes))) {
                    abi.setErr(err, errcap, "heap type index out of range");
                    return ERR_VALIDATION;
                }
            }
            j = 0;
            while (j < ft.nresults) : (j += 1) {
                const h: i32 = if (ft.results_heap) |rh| rh[j] else -1;
                if (h >= @as(i32, @intCast(m.ntypes))) {
                    abi.setErr(err, errcap, "heap type index out of range");
                    return ERR_VALIDATION;
                }
            }
            const def = m.typedefs.?[hi];
            j = 0;
            while (j < def.nfields) : (j += 1) {
                if (def.fields.?[j].heap >= @as(i32, @intCast(m.ntypes))) {
                    abi.setErr(err, errcap, "heap type index out of range");
                    return ERR_VALIDATION;
                }
            }
            {
                const refs = [_]struct { heaps: ?[*]i32, n: u32 }{
                    .{ .heaps = ft.params_heap, .n = ft.nparams },
                    .{ .heaps = ft.results_heap, .n = ft.nresults },
                };
                for (refs) |ref_list| {
                    var ri: u32 = 0;
                    while (ri < ref_list.n) : (ri += 1) {
                        const h: i32 = if (ref_list.heaps) |hh| hh[ri] else -1;
                        if (h > @as(i32, @intCast(hi)) and !(def.rec_lo <= hi and @as(u32, @intCast(h)) < def.rec_hi)) {
                            abi.setErr(err, errcap, "heap type referenced before definition");
                            return ERR_VALIDATION;
                        }
                    }
                }
                j = 0;
                while (j < def.nfields) : (j += 1) {
                    const h = def.fields.?[j].heap;
                    if (h > @as(i32, @intCast(hi)) and !(def.rec_lo <= hi and @as(u32, @intCast(h)) < def.rec_hi)) {
                        abi.setErr(err, errcap, "heap type referenced before definition");
                        return ERR_VALIDATION;
                    }
                }
            }
        }
        hi = 0;
        while (hi < m.nfuncs) : (hi += 1) {
            const f = m.funcs.?[hi];
            if (f.type_idx >= m.ntypes or m.typedefs.?[f.type_idx].kind != 0) {
                abi.setErr(err, errcap, "function type is not a function type");
                return ERR_VALIDATION;
            }
            var j: u32 = 0;
            while (j < f.nlocals) : (j += 1) {
                const h: i32 = if (f.locals_heap) |lh| lh[j] else -1;
                if (h >= @as(i32, @intCast(m.ntypes))) {
                    abi.setErr(err, errcap, "heap type index out of range");
                    return ERR_VALIDATION;
                }
                if (j >= m.types.?[f.type_idx].nparams and f.locals != null and isRefType(f.locals.?[j])) {
                    const ln: bool = if (f.locals_nullable) |lh| lh[j] else true;
                    if (!ln) {
                        abi.setErr(err, errcap, "local type is not defaultable");
                        return ERR_VALIDATION;
                    }
                }
            }
        }
        hi = 0;
        while (hi < m.ntags) : (hi += 1) {
            if (m.tags.?[hi].type_idx >= m.ntypes or m.typedefs.?[m.tags.?[hi].type_idx].kind != 0) {
                abi.setErr(err, errcap, "tag type is not a function type");
                return ERR_VALIDATION;
            }
        }
        hi = 0;
        while (hi < m.nglobals) : (hi += 1) {
            if (m.globals.?[hi].heap >= @as(i32, @intCast(m.ntypes))) {
                abi.setErr(err, errcap, "heap type index out of range");
                return ERR_VALIDATION;
            }
        }
        hi = 0;
        while (hi < m.ntables) : (hi += 1) {
            const t = m.tables.?[hi];
            if (t.elem_heap >= @as(i32, @intCast(m.ntypes)) or !isRefType(t.elem_type)) {
                abi.setErr(err, errcap, "invalid table element type");
                return ERR_VALIDATION;
            }
            if (t.max > @as(i64, @intCast(TABLE_SPARSE_MAX)) or (!t.is64 and t.max > 0xffffffff)) {
                abi.setErr(err, errcap, "table maximum too large");
                return ERR_VALIDATION;
            }
        }
        hi = 0;
        while (hi < m.nmems) : (hi += 1) {
            const mem = m.mems.?[hi];
            if (mem.memory64 and (mem.min > 281474976710656 or mem.max > 281474976710656)) {
                abi.setErr(err, errcap, "memory size exceeds limit");
                return ERR_VALIDATION;
            }
        }
        hi = 0;
        while (hi < m.nelems) : (hi += 1) {
            if (!isRefType(m.elems.?[hi].elem_type) or m.elems.?[hi].elem_heap >= @as(i32, @intCast(m.ntypes))) {
                abi.setErr(err, errcap, "invalid element segment type");
                return ERR_VALIDATION;
            }
        }
    }
    if (m.ntypes > 0) {
        const state = allocArray(u8, m.ntypes) orelse return ERR_OOM;
        defer c.free(state);
        const path = allocArray(u32, m.ntypes) orelse return ERR_OOM;
        defer c.free(@ptrCast(path));
        for (0..m.ntypes) |start| {
            if (state[start] != 0) continue;
            var cur: i32 = @intCast(start);
            var plen: usize = 0;
            while (cur >= 0 and cur < @as(i32, @intCast(m.ntypes)) and state[@intCast(cur)] == 0) {
                state[@intCast(cur)] = 2;
                path[plen] = @intCast(cur);
                plen += 1;
                cur = m.typedefs.?[@intCast(cur)].super;
            }
            if (cur >= 0 and cur < @as(i32, @intCast(m.ntypes)) and state[@intCast(cur)] == 2) {
                abi.setErr(err, errcap, "cyclic supertype chain");
                return ERR_VALIDATION;
            }
            for (0..plen) |pi| state[path[pi]] = 1;
        }
    }
    var ti: u32 = 0;
    while (ti < m.ntypes) : (ti += 1) {
        const def = m.typedefs.?[ti];
        if (def.super >= @as(i32, @intCast(m.ntypes))) {
            abi.setErr(err, errcap, "supertype index out of range");
            return ERR_VALIDATION;
        }
        if (def.super >= 0) {
            if (def.super == @as(i32, @intCast(ti)) or (def.super > @as(i32, @intCast(ti)) and !(def.rec_lo <= ti and @as(u32, @intCast(def.super)) < def.rec_hi))) {
                abi.setErr(err, errcap, "supertype must be defined before subtype");
                return ERR_VALIDATION;
            }
            const sup = m.typedefs.?[@intCast(def.super)];
            if (sup.kind != def.kind or sup.final) {
                abi.setErr(err, errcap, "invalid supertype");
                return ERR_VALIDATION;
            }
            if (def.kind == 1) {
                if (def.nfields < sup.nfields) {
                    abi.setErr(err, errcap, "struct subtype has fewer fields");
                    return ERR_VALIDATION;
                }
                var fi: u32 = 0;
                while (fi < sup.nfields) : (fi += 1) {
                    if (!fieldSubtype(m, def.fields.?[fi], sup.fields.?[fi])) {
                        abi.setErr(err, errcap, "struct field type is not a valid subtype");
                        return ERR_VALIDATION;
                    }
                }
            } else if (def.kind == 2) {
                if (!fieldSubtype(m, def.fields.?[0], sup.fields.?[0])) {
                    abi.setErr(err, errcap, "array element type is not a valid subtype");
                    return ERR_VALIDATION;
                }
            } else if (def.kind == 0) {
                const sub_ft = m.types.?[ti];
                const sup_ft = m.types.?[@intCast(def.super)];
                if (sub_ft.nparams != sup_ft.nparams or sub_ft.nresults != sup_ft.nresults) {
                    abi.setErr(err, errcap, "function subtype arity mismatch");
                    return ERR_VALIDATION;
                }
                var fi: u32 = 0;
                while (fi < sub_ft.nparams) : (fi += 1) {
                    const st = sup_ft.params.?[fi];
                    const sh: i32 = if (sup_ft.params_heap) |h| h[fi] else -1;
                    const sn: bool = if (sup_ft.params_nullable) |h| h[fi] else true;
                    const tt = sub_ft.params.?[fi];
                    const th: i32 = if (sub_ft.params_heap) |h| h[fi] else -1;
                    const tn: bool = if (sub_ft.params_nullable) |h| h[fi] else true;
                    const ok = valSubtypeN(m, st, sh, sn, tt, th, tn);
                    if (!ok) {
                        abi.setErr(err, errcap, "function parameter type is not contravariant");
                        return ERR_VALIDATION;
                    }
                }
                fi = 0;
                while (fi < sub_ft.nresults) : (fi += 1) {
                    const st = sub_ft.results.?[fi];
                    const sh: i32 = if (sub_ft.results_heap) |h| h[fi] else -1;
                    const sn: bool = if (sub_ft.results_nullable) |h| h[fi] else true;
                    const tt = sup_ft.results.?[fi];
                    const th: i32 = if (sup_ft.results_heap) |h| h[fi] else -1;
                    const tn: bool = if (sup_ft.results_nullable) |h| h[fi] else true;
                    const ok = valSubtypeN(m, st, sh, sn, tt, th, tn);
                    if (!ok) {
                        abi.setErr(err, errcap, "function result type is not covariant");
                        return ERR_VALIDATION;
                    }
                }
            }
        }
    }
    var i: u32 = 0;
    while (i < m.nglobals) : (i += 1) {
        const g = m.globals.?[i];
        if (g.import_idx < 0) {
            if (!validateConstExprN(m, g.init, g.ninit, g.type, g.heap, g.nullable, true)) {
                abi.setErr(err, errcap, "invalid global initializer");
                return ERR_VALIDATION;
            }
        }
    }
    i = 0;
    while (i < m.ntables) : (i += 1) {
        const t = m.tables.?[i];
        if (t.import_idx < 0 and t.init == null and !t.elem_nullable) {
            abi.setErr(err, errcap, "table element type is not defaultable");
            return ERR_VALIDATION;
        }
        if (t.init != null and !validateConstExprN(m, t.init, t.ninit, t.elem_type, t.elem_heap, t.elem_nullable, true)) {
            abi.setErr(err, errcap, "invalid table initializer");
            return ERR_VALIDATION;
        }
        if (t.min > TABLE_SPARSE_MAX or (!t.is64 and t.min > 0xffffffff)) {
            abi.setErr(err, errcap, "table too large");
            return ERR_VALIDATION;
        }
    }
    i = 0;
    while (i < m.nelems) : (i += 1) {
        const seg = m.elems.?[i];
        if (seg.exprs) |exprs| {
            for (0..seg.nitems) |j| {
                if (exprs[j]) |e| {
                    if (!validateConstExprN(m, e, seg.nexprs.?[j], seg.elem_type, seg.elem_heap, seg.elem_nullable, true)) {
                        abi.setErr(err, errcap, "invalid element expression");
                        return ERR_VALIDATION;
                    }
                }
            }
        }
        if (seg.active) {
            if (seg.table >= m.ntables or !validateConstExpr(m, seg.offset, seg.noffset, tableIdxType(m, seg.table), -1, true)) {
                abi.setErr(err, errcap, "invalid element segment offset");
                return ERR_VALIDATION;
            }
            if (!valSubtypeN(m, seg.elem_type, seg.elem_heap, seg.elem_nullable, m.tables.?[seg.table].elem_type, m.tables.?[seg.table].elem_heap, m.tables.?[seg.table].elem_nullable)) {
                abi.setErr(err, errcap, "element segment type mismatch");
                return ERR_VALIDATION;
            }
        }
    }
    i = 0;
    while (i < m.ndatas) : (i += 1) {
        const seg = m.datas.?[i];
        if (seg.active) {
            const at = memAddrType(m, seg.mem) orelse {
                abi.setErr(err, errcap, "data segment memory out of range");
                return ERR_VALIDATION;
            };
            if (!validateConstExpr(m, seg.offset, seg.noffset, at, -1, true)) {
                abi.setErr(err, errcap, "invalid data segment offset");
                return ERR_VALIDATION;
            }
        }
    }
    i = 0;
    while (i < m.nfuncs) : (i += 1) {
        if (m.funcs.?[i].import_idx >= 0) continue;
        const rc = validateFunc(m, &m.funcs.?[i]);
        if (rc != OK) {
            abi.setErr(err, errcap, if (rc == ERR_OOM) "out of memory" else "function validation failed");
            return rc;
        }
    }
    m.equiv_memo_ready = true;
    return OK;
}
pub fn evalConstExpr(inst: ?*Instance, m: *Module, code: ?[*]Instr, n: u32) V {
    return evalConstExprChecked(inst, m, code, n) orelse .{ .lo = 0xffffffffffffffff };
}
pub fn evalConstExprChecked(inst: ?*Instance, m: *Module, code: ?[*]Instr, n: u32) ?V {
    const instrs = code orelse return null;
    if (n == 0) return null;
    var stack_buf: [256]V = undefined;
    var stack_heap: ?[*]V = null;
    defer if (stack_heap) |hp| c.free(@ptrCast(hp));
    const stack: [*]V = if (n <= stack_buf.len) &stack_buf else blk: {
        const hp = allocArray(V, n) orelse return null;
        stack_heap = hp;
        break :blk hp;
    };
    const stack_cap: usize = if (n <= stack_buf.len) stack_buf.len else n;
    var sp: usize = 0;
    var kinds_buf: [256]u8 = @splat(0);
    var kinds_heap: ?[*]u8 = null;
    defer if (kinds_heap) |hp| c.free(hp);
    const kinds: [*]u8 = if (n <= kinds_buf.len) &kinds_buf else blk: {
        const hp = allocArray(u8, n) orelse return null;
        kinds_heap = hp;
        break :blk hp;
    };
    var gc_root = GcRoot{ .v2 = stack, .sp2_usize = &sp, .cap2 = stack_cap, .v2_kinds = kinds };
    if (inst) |it| {
        if (!gcPushRootChecked(it, &gc_root)) return null;
    }
    defer if (inst) |it| gcPopRoot(it, &gc_root);
    var i: u32 = 0;
    while (i < n) : (i += 1) {
        const ins = instrs[i];
        switch (ins.op) {
            0x41, 0x43 => {
                if (sp >= stack_cap) return null;
                stack[sp] = .{ .lo = ins.a & 0xffffffff };
                kinds[sp] = 0;
                sp += 1;
            },
            0x42, 0x44 => {
                if (sp >= stack_cap) return null;
                stack[sp] = .{ .lo = ins.a };
                kinds[sp] = 0;
                sp += 1;
            },
            0x23 => {
                const it = inst orelse return null;
                if (ins.a >= m.nglobals or m.globals == null or (it.globals == null and (it.global_cells == null or it.global_cells.?[@truncate(ins.a)] == null))) return null;
                if (sp >= stack_cap) return null;
                stack[sp] = instanceGlobalValue(it, @truncate(ins.a));
                kinds[sp] = if (gcRefSlotMark(m, m.globals.?[@truncate(ins.a)].type, m.globals.?[@truncate(ins.a)].heap)) 1 else if (m.globals.?[@truncate(ins.a)].type == VT_EXNREF) 2 else if (isRefType(m.globals.?[@truncate(ins.a)].type)) 3 else 0;
                sp += 1;
            },
            0xd0 => {
                if (sp >= stack_cap) return null;
                stack[sp] = .{ .lo = 0xffffffffffffffff };
                kinds[sp] = 3;
                sp += 1;
            },
            0xd2 => {
                if (ins.a >= m.nfuncs or sp >= stack_cap) return null;
                stack[sp] = .{ .lo = funcRefBits(ins.a) };
                kinds[sp] = 3;
                sp += 1;
            },
            0xfd000c => {
                if (sp >= stack_cap) return null;
                stack[sp] = .{ .lo = ins.a, .hi = ins.b };
                kinds[sp] = 0;
                sp += 1;
            },
            0x6a, 0x6b, 0x6c => {
                if (sp < 2) return null;
                sp -= 1;
                const a = stack[sp - 1].lo & 0xffffffff;
                const b = stack[sp].lo & 0xffffffff;
                stack[sp - 1] = .{ .lo = (switch (ins.op) {
                    0x6a => a +% b,
                    0x6b => a -% b,
                    else => a *% b,
                }) & 0xffffffff };
            },
            0x7c, 0x7d, 0x7e => {
                if (sp < 2) return null;
                sp -= 1;
                stack[sp - 1] = .{ .lo = switch (ins.op) {
                    0x7c => stack[sp - 1].lo +% stack[sp].lo,
                    0x7d => stack[sp - 1].lo -% stack[sp].lo,
                    else => stack[sp - 1].lo *% stack[sp].lo,
                } };
            },
            0xfb0000 => {
                if (ins.a > 0xffffffff) return null;
                const type_idx: u32 = @truncate(ins.a);
                if (type_idx >= m.ntypes or m.typedefs == null or m.typedefs.?[type_idx].kind != 1) return null;
                const nf = m.typedefs.?[type_idx].nfields;
                if (sp < nf) return null;
                const it = inst orelse return null;
                const obj = newGcObjMode(it, type_idx, 1, nf, true) orelse return null;
                for (0..nf) |j| obj.fields.?[j] = stack[sp - nf + j];
                sp -= nf;
                stack[sp] = .{ .lo = @intFromPtr(obj) };
                kinds[sp] = 1;
                sp += 1;
            },
            0xfb0001 => {
                if (ins.a > 0xffffffff) return null;
                const type_idx: u32 = @truncate(ins.a);
                if (type_idx >= m.ntypes or m.typedefs == null or m.typedefs.?[type_idx].kind != 1) return null;
                if (sp >= stack_cap) return null;
                const it = inst orelse return null;
                const obj = newGcObj(it, type_idx, 1, m.typedefs.?[type_idx].nfields) orelse return null;
                stack[sp] = .{ .lo = @intFromPtr(obj) };
                kinds[sp] = 1;
                sp += 1;
            },
            0xfb0006 => {
                if (ins.a > 0xffffffff) return null;
                const type_idx: u32 = @truncate(ins.a);
                if (type_idx >= m.ntypes or m.typedefs == null or m.typedefs.?[type_idx].kind != 2) return null;
                if (sp < 2) return null;
                const len: u32 = @truncate(stack[sp - 1].lo & 0xffffffff);
                const init = stack[sp - 2];
                const it = inst orelse return null;
                const obj = newGcObjMode(it, type_idx, 2, len, true) orelse return null;
                for (0..len) |j| obj.fields.?[j] = init;
                sp -= 1;
                stack[sp - 1] = .{ .lo = @intFromPtr(obj) };
                kinds[sp - 1] = 1;
            },
            0xfb0007 => {
                if (ins.a > 0xffffffff) return null;
                const type_idx: u32 = @truncate(ins.a);
                if (type_idx >= m.ntypes or m.typedefs == null or m.typedefs.?[type_idx].kind != 2) return null;
                if (sp < 1) return null;
                const len: u32 = @truncate(stack[sp - 1].lo & 0xffffffff);
                const it = inst orelse return null;
                const obj = newGcObj(it, type_idx, 2, len) orelse return null;
                stack[sp - 1] = .{ .lo = @intFromPtr(obj) };
                kinds[sp - 1] = 1;
            },
            0xfb0008 => {
                if (ins.a > 0xffffffff) return null;
                const type_idx: u32 = @truncate(ins.a);
                if (type_idx >= m.ntypes or m.typedefs == null or m.typedefs.?[type_idx].kind != 2) return null;
                if (ins.b > 0xffffffff) return null;
                const count: u32 = @truncate(ins.b);
                if (sp < count) return null;
                const it = inst orelse return null;
                const obj = newGcObjMode(it, type_idx, 2, count, true) orelse return null;
                for (0..count) |j| obj.fields.?[j] = stack[sp - count + j];
                sp -= count;
                stack[sp] = .{ .lo = @intFromPtr(obj) };
                kinds[sp] = 1;
                sp += 1;
            },
            0xfb001c => {
                if (sp < 1) return null;
                const x: u32 = @truncate(stack[sp - 1].lo & 0x7fffffff);
                stack[sp - 1] = .{ .lo = i31RefBits(x) };
                kinds[sp - 1] = 3;
            },
            0x0b => {
                if (i != n - 1) return null;
            },
            else => return null,
        }
    }
    if (sp != 1) return null;
    return stack[0];
}
fn f32Of(v: V) f32 {
    return @bitCast(@as(u32, @truncate(v.lo)));
}
fn f64Of(v: V) f64 {
    return @bitCast(v.lo);
}
fn vF32(x: f32) V {
    return .{ .lo = @as(u32, @bitCast(x)) };
}
fn vF64(x: f64) V {
    return .{ .lo = @bitCast(x) };
}
fn vI32(x: i32) V {
    return .{ .lo = @as(u32, @bitCast(x)) };
}
fn vI64(x: i64) V {
    return .{ .lo = @bitCast(x) };
}
fn i32Of(v: V) i32 {
    return @bitCast(@as(u32, @truncate(v.lo)));
}
fn i64Of(v: V) i64 {
    return @bitCast(v.lo);
}
pub fn floatMin(comptime T: type, a: T, b: T) T {
    if (a != a or b != b) return a + b;
    if (a == b) {
        if (a == 0) {
            const ab: u64 = if (T == f32) @as(u32, @bitCast(a)) else @bitCast(a);
            const bb: u64 = if (T == f32) @as(u32, @bitCast(b)) else @bitCast(b);
            const sign: u64 = if (T == f32) 0x80000000 else 0x8000000000000000;
            if ((ab & sign) != 0 or (bb & sign) != 0) return -@as(T, 0);
            return 0;
        }
        return a;
    }
    return if (a < b) a else b;
}
pub fn floatMax(comptime T: type, a: T, b: T) T {
    if (a != a or b != b) return a + b;
    if (a == b) {
        if (a == 0) {
            const ab: u64 = if (T == f32) @as(u32, @bitCast(a)) else @bitCast(a);
            const bb: u64 = if (T == f32) @as(u32, @bitCast(b)) else @bitCast(b);
            const sign: u64 = if (T == f32) 0x80000000 else 0x8000000000000000;
            if ((ab & sign) == 0 or (bb & sign) == 0) return 0;
            return -@as(T, 0);
        }
        return a;
    }
    return if (a > b) a else b;
}
fn nearestEven(comptime T: type, x: T) T {
    if (x != x or x == 0) return x;
    const inf = @as(T, @bitCast(if (T == f32) @as(u32, 0x7f800000) else @as(u64, 0x7ff0000000000000)));
    if (x == inf or x == -inf) return x;
    const fl = @floor(x);
    const diff = x - fl;
    if (diff < 0.5) return if (fl == 0) x * 0 else fl;
    if (diff > 0.5) return if (fl + 1 == 0) x * 0 else fl + 1;
    const half = fl / 2;
    if (half == @floor(half)) return if (fl == 0) x * 0 else fl;
    return if (fl + 1 == 0) x * 0 else fl + 1;
}
pub fn truncToInt(comptime T: type, x: f64, sat: bool, ok: *bool) T {
    ok.* = true;
    if (x != x) {
        if (sat) return 0;
        ok.* = false;
        return 0;
    }
    const min_f: f64 = @floatFromInt(@as(i128, @bitCast(@as(u128, 1) << (@bitSizeOf(T) - 1))));
    const signed = @typeInfo(T).int.signedness == .signed;
    if (signed) {
        const lo: f64 = -min_f;
        const hi: f64 = min_f;
        if (x >= hi) {
            if (sat) return if (@bitSizeOf(T) == 32) @as(T, 2147483647) else @as(T, 9223372036854775807);
            ok.* = false;
            return 0;
        }
        if (if (@bitSizeOf(T) == 32) x <= lo - 1 else x < lo) {
            if (sat) return if (@bitSizeOf(T) == 32) @as(T, -2147483648) else @as(T, -9223372036854775808);
            ok.* = false;
            return 0;
        }
        const t = @trunc(x);
        if (T == i32) return @intCast(@as(i64, @intFromFloat(t)));
        return @intFromFloat(t);
    } else {
        const hi: f64 = min_f * 2;
        if (x >= hi) {
            if (sat) return if (@bitSizeOf(T) == 32) @as(T, 4294967295) else @as(T, 18446744073709551615);
            ok.* = false;
            return 0;
        }
        if (x <= -1) {
            if (sat) return 0;
            ok.* = false;
            return 0;
        }
        const t = @trunc(x);
        if (t < 0) return 0;
        if (T == u32) return @intCast(@as(u64, @intFromFloat(t)));
        return @intFromFloat(t);
    }
}
fn allocMemory(inst: *Instance, idx: u32, pages: u64, max_pages: i64, memory64: bool) bool {
    if (idx >= inst.module.nmems or inst.mem_max == null or inst.mem_len == null or inst.mem_data == null) return false;
    const limit_pages: u64 = if (max_pages >= 0) @intCast(max_pages) else if (memory64) 4194304 else 65536;
    if (pages > 4194304 or pages > limit_pages or (!memory64 and pages > 65536)) return false;
    inst.mem_max.?[idx] = max_pages;
    inst.mem_len.?[idx] = pages * 65536;
    {
        var reserve_pages: u64 = @max(@min(limit_pages, 4194304), pages);
        if (reserve_pages == 0) reserve_pages = 1;
        while (reserve_pages >= pages and reserve_pages >= 1) {
            const capacity: u64 = reserve_pages * 65536;
            if (reserveMemory(capacity)) |ptr| {
                if (commitMemory(ptr, pages * 65536)) {
                    inst.mem_data.?[idx] = @ptrCast(ptr);
                    if (inst.mem_capacity) |cap| cap[idx] = capacity;
                    if (inst.mem_mapped) |mp| mp[idx] = true;
                    return true;
                }
                releaseMemory(ptr, capacity);
            }
            if (reserve_pages <= pages or reserve_pages <= 1) break;
            reserve_pages = @max(@max(pages, 1), reserve_pages / 2);
        }
    }
    if (pages > 32768) return false;
    inst.mem_data.?[idx] = allocArray(u8, @intCast(@max(pages, 1) * 65536)) orelse return false;
    if (inst.mem_capacity) |cap| cap[idx] = @max(pages, 1) * 65536;
    if (inst.mem_mapped) |mp| mp[idx] = false;
    return true;
}
pub fn growMemory(inst: *Instance, idx: u32, delta: u64) i64 {
    const m = inst.module;
    if (idx >= m.nmems or m.mems == null or inst.mem_len == null or inst.mem_max == null or inst.mem_data == null) return -1;
    if (inst.mem_shared) |shared| {
        if (shared[idx]) |sm| {
            const result = sharedGrow(sm, delta);
            syncSharedMemories(inst);
            return result;
        }
    }
    const old_len = inst.mem_len.?[idx];
    if (old_len % 65536 != 0) return -1;
    const old_pages = old_len / 65536;
    const max_pages: u64 = if (inst.mem_max.?[idx] < 0) (if (m.mems.?[idx].memory64) 281474976710656 else 65536) else @intCast(inst.mem_max.?[idx]);
    if (delta > max_pages or old_pages > max_pages or delta > max_pages - old_pages) return -1;
    if (old_pages + delta > 4194304) return -1;
    const new_len = (old_pages + delta) * 65536;
    if (delta == 0) return @intCast(old_pages);
    if (inst.mem_mapped) |mp| {
        if (mp[idx]) {
            const capacity: u64 = if (inst.mem_capacity) |cap| cap[idx] else 0;
            if (new_len <= capacity) {
                const cur_data = inst.mem_data.?[idx] orelse return -1;
                if (!commitMemoryRange(cur_data, old_len, new_len - old_len)) return -1;
                inst.mem_len.?[idx] = new_len;
                return @intCast(old_pages);
            }
            if (inst.mem_data.?[idx] == null) return -1;
            const new_pages = old_pages + delta;
            var reserve_pages: u64 = @max(@min(max_pages, 4194304), new_pages);
            while (reserve_pages >= new_pages) {
                const reserve_len: u64 = reserve_pages * 65536;
                if (reserveMemory(reserve_len)) |ptr| {
                    if (commitMemory(ptr, new_len)) {
                        const data: [*]u8 = @ptrCast(ptr);
                        if (old_len > 0) _ = c.memcpy(data, inst.mem_data.?[idx].?, @intCast(old_len));
                        releaseMemory(@ptrCast(inst.mem_data.?[idx].?), capacity);
                        inst.mem_data.?[idx] = data;
                        if (inst.mem_capacity) |cap| cap[idx] = reserve_len;
                        inst.mem_len.?[idx] = new_len;
                        return @intCast(old_pages);
                    }
                    releaseMemory(ptr, reserve_len);
                }
                if (reserve_pages <= new_pages) break;
                reserve_pages = @max(new_pages, reserve_pages / 2);
            }
            return -1;
        }
    }
    if (new_len > 2147483648) return -1;
    const old_capacity: u64 = if (inst.mem_capacity) |cap| cap[idx] else old_len;
    if (new_len <= old_capacity and inst.mem_data.?[idx] != null) {
        _ = c.memset(inst.mem_data.?[idx].? + @as(usize, @intCast(old_len)), 0, @intCast(new_len - old_len));
        inst.mem_len.?[idx] = new_len;
        return @intCast(old_pages);
    }
    var ncap: u64 = @max(new_len, @min(@as(u64, 2147483648), @max(@as(u64, 65536), old_capacity *| 2)));
    if (max_pages <= 32768 and ncap > max_pages * 65536) ncap = @max(new_len, max_pages * 65536);
    var np = c.realloc(inst.mem_data.?[idx], @intCast(ncap));
    if (np == null and ncap > new_len) {
        ncap = new_len;
        np = c.realloc(inst.mem_data.?[idx], @intCast(if (new_len == 0) 1 else new_len));
    }
    const data: [*]u8 = @ptrCast(np orelse return -1);
    _ = c.memset(data + @as(usize, @intCast(old_len)), 0, @intCast(new_len - old_len));
    inst.mem_data.?[idx] = data;
    inst.mem_len.?[idx] = new_len;
    if (inst.mem_capacity) |cap| cap[idx] = ncap;
    return @intCast(old_pages);
}
const mem_op_sizes = [_]u8{ 4, 8, 4, 8, 1, 1, 2, 2, 1, 1, 2, 2, 4, 4, 4, 8, 4, 8, 1, 2, 1, 2, 4 };
const Ctrl = struct {
    op: u32 = 0,
    arity: u32 = 0,
    nparams: u32 = 0,
    base: u32 = 0,
    end_pc: u32 = 0,
    else_pc: u32 = 0xffffffff,
    loop_pc: u32 = 0,
    pool_off: u32 = 0,
    ncatch: u32 = 0,
    in_catch: bool = false,
    exc: ?*Exc = null,
};
var next_tag_id: u64 = 0x100000000;
fn allocTagId() u64 {
    while (true) {
        const id = atomicRmwU64(&next_tag_id, 0, 1) + 1;
        if (id != 0) return id;
    }
}
pub fn excRefBits(exc: *const Exc) u64 {
    if (exc.slot >= 0x20000000) return REF_NULL_BITS;
    return (@as(u64, exc.gen) << 32) | (@as(u64, exc.slot) << 3) | 3;
}
fn excSlotAlloc(inst: *Instance, exc: *Exc) bool {
    if (inst.exc_slots_cap > 0x20000000 or inst.exc_free_cap > 0x20000000 or inst.exc_slots_len > inst.exc_slots_cap) return false;
    if (inst.exc_slots_cap > 0 and (inst.exc_slots == null or inst.exc_slot_gens == null)) return false;
    while (inst.exc_free_len > 0) {
        if (inst.exc_free_slots == null or inst.exc_slots == null or inst.exc_slot_gens == null or inst.exc_free_len > inst.exc_free_cap) {
            inst.exc_free_len = 0;
            break;
        }
        inst.exc_free_len -= 1;
        const slot = inst.exc_free_slots.?[inst.exc_free_len];
        if (slot >= inst.exc_slots_len or slot >= inst.exc_slots_cap or inst.exc_slots.?[slot] != null) continue;
        exc.slot = slot;
        exc.gen = inst.exc_slot_gens.?[slot];
        inst.exc_slots.?[slot] = exc;
        return true;
    }
    if (inst.exc_slots_len >= 0x20000000) return false;
    if (inst.exc_slots_len == inst.exc_slots_cap) {
        const ncap: usize = if (inst.exc_slots_cap == 0) 64 else inst.exc_slots_cap * 2;
        const nslots = allocArray(?*Exc, ncap) orelse return false;
        const ngens = allocArray(u32, ncap) orelse {
            c.free(@ptrCast(nslots));
            return false;
        };
        const nfree = allocArray(u32, ncap) orelse {
            c.free(@ptrCast(nslots));
            c.free(@ptrCast(ngens));
            return false;
        };
        if (inst.exc_slots) |old| _ = c.memcpy(@ptrCast(nslots), @ptrCast(old), inst.exc_slots_cap * @sizeOf(?*Exc));
        if (inst.exc_slot_gens) |old| _ = c.memcpy(@ptrCast(ngens), @ptrCast(old), inst.exc_slots_cap * @sizeOf(u32));
        if (inst.exc_free_slots) |old| _ = c.memcpy(@ptrCast(nfree), @ptrCast(old), @min(inst.exc_free_cap, ncap) * @sizeOf(u32));
        c.free(@ptrCast(inst.exc_slots));
        c.free(@ptrCast(inst.exc_slot_gens));
        c.free(@ptrCast(inst.exc_free_slots));
        inst.exc_slots = nslots;
        inst.exc_slot_gens = ngens;
        inst.exc_free_slots = nfree;
        inst.exc_free_cap = ncap;
        inst.exc_slots_cap = ncap;
    }
    const slot: u32 = @intCast(inst.exc_slots_len);
    inst.exc_slots_len += 1;
    exc.slot = slot;
    exc.gen = inst.exc_slot_gens.?[slot];
    inst.exc_slots.?[slot] = exc;
    return true;
}
fn excSlotRelease(inst: *Instance, exc: *Exc) void {
    if (exc.slot == 0xffffffff) return;
    const slot = exc.slot;
    exc.slot = 0xffffffff;
    if (slot >= inst.exc_slots_cap or inst.exc_slots == null or inst.exc_slot_gens == null) return;
    if (inst.exc_slots.?[slot] != exc) return;
    inst.exc_slots.?[slot] = null;
    if (inst.exc_slot_gens.?[slot] == 0xffffffff) return;
    inst.exc_slot_gens.?[slot] += 1;
    if (slot < inst.exc_slots_len and inst.exc_free_len < inst.exc_free_cap and inst.exc_free_slots != null) {
        inst.exc_free_slots.?[inst.exc_free_len] = slot;
        inst.exc_free_len += 1;
    }
}
fn newExc(inst: *Instance, tag_idx: u32, args: [*]const V, nargs: u32) ?*Exc {
    if (tag_idx >= inst.module.ntags or inst.tag_ids == null or inst.tag_ids.?[tag_idx] == 0) return null;
    if (inst.exc_count >= 4194304 or inst.exc_count >= inst.exc_sweep_next) {
        if (excSweepAllowed(inst)) excSweep(inst);
        if (inst.exc_count >= 4194304) return null;
    }
    const raw = c.calloc(1, @sizeOf(Exc)) orelse return null;
    const exc: *Exc = @ptrCast(@alignCast(raw));
    exc.args = allocArray(V, nargs) orelse {
        c.free(exc);
        return null;
    };
    exc.tag_idx = tag_idx;
    exc.tag_id = inst.tag_ids.?[tag_idx];
    exc.nargs = nargs;
    exc.slot = 0xffffffff;
    for (0..exc.nargs) |i| exc.args.?[i] = args[i];
    if (!excSlotAlloc(inst, exc)) {
        c.free(@ptrCast(exc.args));
        c.free(exc);
        return null;
    }
    exc.next = inst.exc_list;
    exc.prev = null;
    if (inst.exc_list) |head| head.prev = exc;
    inst.exc_list = exc;
    inst.exc_count += 1;
    excIndexInsert(inst, exc);
    return exc;
}
fn excChecked(inst: *Instance, ref: u64) ?*Exc {
    if (ref & 7 != 3) return null;
    const slot: usize = @intCast((ref >> 3) & 0x1fffffff);
    if (slot >= inst.exc_slots_len or inst.exc_slots == null) return null;
    const exc = inst.exc_slots.?[slot] orelse return null;
    if (exc.gen != @as(u32, @truncate(ref >> 32))) return null;
    return exc;
}
fn freeExc(e: *Exc) void {
    c.free(@ptrCast(e.args));
    c.free(e);
}
fn quarantineExc(inst: *Instance, e: *Exc) void {
    c.free(@ptrCast(e.args));
    e.args = null;
    e.nargs = 0;
    e.tag_id = 0;
    e.next = null;
    e.prev = null;
    e.marked = false;
    e.slot = 0xffffffff;
    if (inst.exc_quarantine_cap < 8192 and inst.exc_quarantine_count == inst.exc_quarantine_cap) {
        const ncap: usize = if (inst.exc_quarantine_cap == 0) 64 else @min(@as(usize, 8192), inst.exc_quarantine_cap * 2);
        if (allocArray(?*Exc, ncap)) |ring| {
            if (inst.exc_quarantine) |old_ring| {
                for (0..inst.exc_quarantine_count) |qi| {
                    ring[qi] = old_ring[(inst.exc_quarantine_head + qi) % inst.exc_quarantine_cap];
                }
                c.free(@ptrCast(old_ring));
            }
            inst.exc_quarantine = ring;
            inst.exc_quarantine_cap = ncap;
            inst.exc_quarantine_head = 0;
        }
    }
    const ring = inst.exc_quarantine orelse {
        freeExc(e);
        return;
    };
    if (inst.exc_quarantine_cap == 0) {
        freeExc(e);
        return;
    }
    if (inst.exc_quarantine_head >= inst.exc_quarantine_cap) inst.exc_quarantine_head %= inst.exc_quarantine_cap;
    if (inst.exc_quarantine_count > inst.exc_quarantine_cap) inst.exc_quarantine_count = inst.exc_quarantine_cap;
    if (inst.exc_quarantine_count < inst.exc_quarantine_cap) {
        ring[(inst.exc_quarantine_head + inst.exc_quarantine_count) % inst.exc_quarantine_cap] = e;
        inst.exc_quarantine_count += 1;
        return;
    }
    const evicted = ring[inst.exc_quarantine_head];
    ring[inst.exc_quarantine_head] = e;
    inst.exc_quarantine_head = (inst.exc_quarantine_head + 1) % inst.exc_quarantine_cap;
    if (evicted) |ev| freeExc(ev);
}
fn handleThrow(inst: *Instance, func: *Func, ctrls: [*]Ctrl, start_idx: i32, stack: [*]V, sp_out: *u32, pc_out: *u32, nctrl_out: *u32) bool {
    const exc = inst.pending_exc orelse return false;
    if (exc.nargs > 0 and exc.args == null) return false;
    const code = func.code orelse return false;
    var idx: i32 = start_idx;
    while (idx >= 0) {
        const fr = ctrls[@intCast(idx)];
        if (fr.op == 0x1f) {
            if (func.pool == null or @as(u64, fr.pool_off) + @as(u64, fr.ncatch) * 3 > func.npool) return false;
            var ci: u32 = 0;
            while (ci < fr.ncatch) : (ci += 1) {
                const kind = func.pool.?[fr.pool_off + ci * 3];
                const tag_idx = func.pool.?[fr.pool_off + ci * 3 + 1];
                const label = func.pool.?[fr.pool_off + ci * 3 + 2];
                const matches = if (kind <= 1) (exc.tag_id != 0 and tag_idx < inst.module.ntags and inst.tag_ids != null and inst.tag_ids.?[tag_idx] == exc.tag_id) else true;
                if (!matches) continue;
                if (label > 0x7fffffff) return false;
                const target_idx: i32 = idx - @as(i32, @intCast(label));
                if (target_idx < 0) return false;
                const target = ctrls[@intCast(target_idx)];
                const target_arity: u32 = if (target.op == 0x03) target.nparams else target.arity;
                const with_ref: u32 = if (kind == 1 or kind == 3) 1 else 0;
                if (@as(u64, exc.nargs) + with_ref != target_arity) continue;
                if (@as(u64, target.base) + target_arity > 0xffffffff) continue;
                var sp = target.base;
                for (0..exc.nargs) |i| {
                    stack[sp] = exc.args.?[i];
                    sp += 1;
                }
                if (kind == 1 or kind == 3) {
                    stack[sp] = .{ .lo = excRefBits(exc) };
                    sp += 1;
                }
                inst.pending_exc = null;
                sp_out.* = sp;
                if (target.op == 0x03) {
                    if (target.loop_pc == 0xffffffff) return false;
                    nctrl_out.* = @intCast(target_idx + 1);
                    pc_out.* = target.loop_pc + 1;
                } else {
                    if (target.end_pc == 0xffffffff) return false;
                    nctrl_out.* = @intCast(target_idx);
                    pc_out.* = target.end_pc + 1;
                }
                return true;
            }
        } else if (fr.op == 0x06 and !fr.in_catch) {
            if (fr.else_pc != 0xffffffff and fr.else_pc < fr.end_pc and fr.end_pc < func.ncode) {
                var cpc = fr.else_pc;
                var steps: u32 = 0;
                while (cpc < fr.end_pc and steps <= fr.end_pc - fr.else_pc) : (steps += 1) {
                    const cins = code[cpc];
                    const next_cpc: u32 = if (instrF32(cins) == 0) 0xffffffff else instrF32(cins);
                    defer cpc = next_cpc;
                    if (cins.op != 0x07 and cins.op != 0x19) continue;
                    const matches = if (cins.op == 0x19) true else (exc.tag_id != 0 and cins.a < inst.module.ntags and inst.tag_ids != null and inst.tag_ids.?[@truncate(cins.a)] == exc.tag_id);
                    if (!matches) continue;
                    if (cins.op == 0x07) {
                        if (cins.a >= inst.module.ntags or inst.module.tags == null or inst.module.types == null) continue;
                        if (inst.module.tags.?[@truncate(cins.a)].type_idx >= inst.module.ntypes) continue;
                        const catch_tt = inst.module.types.?[inst.module.tags.?[@truncate(cins.a)].type_idx];
                        if (exc.nargs != catch_tt.nparams) continue;
                    }
                    ctrls[@intCast(idx)].in_catch = true;
                    ctrls[@intCast(idx)].exc = exc;
                    var sp = fr.base;
                    if (cins.op == 0x07) {
                        for (0..exc.nargs) |i| {
                            stack[sp] = exc.args.?[i];
                            sp += 1;
                        }
                    }
                    inst.pending_exc = null;
                    sp_out.* = sp;
                    nctrl_out.* = @intCast(idx + 1);
                    pc_out.* = cpc + 1;
                    return true;
                }
            }
            if (fr.end_pc >= func.ncode) return false;
            const end_ins = code[fr.end_pc];
            if (end_ins.op == 0x18) {
                if (end_ins.a > @as(u64, @intCast(idx))) return false;
                idx = idx - 1 - @as(i32, @intCast(end_ins.a));
                continue;
            }
        }
        idx -= 1;
    }
    return false;
}
fn ensureTailArgs(inst: *Instance, n: u32) bool {
    if (n == 0) return true;
    if (inst.tail_args != null and n <= inst.tail_cap) return true;
    if (n > 16777216) return false;
    var ncap: u32 = if (inst.tail_cap == 0 or inst.tail_cap > 16777216) 256 else inst.tail_cap;
    while (ncap < n) {
        if (ncap > 0x80000000) return false;
        ncap *= 2;
    }
    const np = growArray(V, inst.tail_args, ncap) orelse return false;
    inst.tail_args = np;
    inst.tail_cap = ncap;
    return true;
}
pub fn callFunc(inst: *Instance, func_idx: u32, args: [*]const V, nargs: u32, results: [*]V, nresults_cap: u32) c_int {
    var cur_func = func_idx;
    var cur_args = args;
    var cur_nargs = nargs;
    while (true) {
        const rc = callFuncInner(inst, cur_func, cur_args, cur_nargs, results, nresults_cap);
        if (rc != ERR_TAILCALL) {
            if (inst.depth == 0) {
                inst.tail_func = -1;
                inst.tail_nargs = 0;
                if (inst.tail_cap > 4096) {
                    if (growArray(V, inst.tail_args, 256)) |np| {
                        inst.tail_args = np;
                        inst.tail_cap = 256;
                    }
                }
            }
            return rc;
        }
        if (inst.tail_func < 0 or @as(u64, @intCast(inst.tail_func)) >= inst.module.nfuncs or inst.tail_args == null or inst.tail_nargs > inst.tail_cap) {
            return setTrap(inst, TRAP_TYPE_MISMATCH, "tail call target out of range");
        }
        cur_func = @intCast(inst.tail_func);
        cur_args = inst.tail_args.?;
        cur_nargs = inst.tail_nargs;
    }
}
fn callFuncInner(inst: *Instance, func_idx: u32, args: [*]const V, nargs: u32, results: [*]V, nresults_cap: u32) c_int {
    syncSharedMemories(inst);
    const m = inst.module;
    if (func_idx >= m.nfuncs or m.funcs == null or m.types == null) return setTrap(inst, TRAP_TYPE_MISMATCH, "function index out of range");
    const func = &m.funcs.?[func_idx];
    if (func.type_idx >= m.ntypes) return setTrap(inst, TRAP_TYPE_MISMATCH, "function type index out of range");
    const ft = m.types.?[func.type_idx];
    if ((ft.nparams > 0 and ft.params == null) or (ft.nresults > 0 and ft.results == null)) return setTrap(inst, TRAP_TYPE_MISMATCH, "function type is incomplete");
    if (nargs != ft.nparams or nresults_cap < ft.nresults) return setTrap(inst, TRAP_TYPE_MISMATCH, "argument count mismatch");
    if (inst.depth >= 1024) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
    if (jitFeedback(inst, func_idx)) |fb| fb.calls +|= 1;
    if (func.import_idx >= 0) {
        if (jitFeedback(inst, func_idx)) |fb| fb.host_calls +|= 1;
        if (inst.host_fns == null or inst.host_ud == null) return setTrap(inst, TRAP_HOST, "missing host function");
        const host = inst.host_fns.?[func_idx] orelse return setTrap(inst, TRAP_HOST, "missing host function");
        var cargs_buf: [256]Value = undefined;
        var cresults_buf: [256]Value = undefined;
        var cargs_heap: ?[*]Value = null;
        var cresults_heap: ?[*]Value = null;
        defer if (cargs_heap) |hp| c.free(@ptrCast(hp));
        defer if (cresults_heap) |hp| c.free(@ptrCast(hp));
        const cargs: [*]Value = if (ft.nparams <= 256) &cargs_buf else blk: {
            const hp = allocArray(Value, ft.nparams) orelse return setTrap(inst, TRAP_HOST, "out of memory");
            cargs_heap = hp;
            break :blk hp;
        };
        const cresults: [*]Value = if (ft.nresults <= 256) &cresults_buf else blk: {
            const hp = allocArray(Value, ft.nresults) orelse return setTrap(inst, TRAP_HOST, "out of memory");
            cresults_heap = hp;
            break :blk hp;
        };
        for (0..ft.nparams) |i| {
            cargs[i] = valueToC(ft.params.?[i], args[i]);
        }
        for (0..ft.nresults) |i| {
            cresults[i] = .{ .type = ft.results.?[i] };
            results[i] = if (isRefType(ft.results.?[i])) .{ .lo = 0xffffffffffffffff } else .{};
        }
        const words_per_value: usize = @sizeOf(Value) / 8;
        var arg_word_types_buf: [768]u8 = @splat(VT_UNKNOWN);
        var arg_word_heaps_buf: [768]i32 = @splat(-1);
        var res_word_types_buf: [768]u8 = @splat(VT_UNKNOWN);
        var res_word_heaps_buf: [768]i32 = @splat(-1);
        var arg_word_types_heap: ?[*]u8 = null;
        var arg_word_heaps_heap: ?[*]i32 = null;
        var res_word_types_heap: ?[*]u8 = null;
        var res_word_heaps_heap: ?[*]i32 = null;
        defer {
            c.free(arg_word_types_heap);
            c.free(@ptrCast(arg_word_heaps_heap));
            c.free(res_word_types_heap);
            c.free(@ptrCast(res_word_heaps_heap));
        }
        const arg_word_types: [*]u8 = if (ft.nparams * words_per_value <= arg_word_types_buf.len) &arg_word_types_buf else blk: {
            const hp = allocArray(u8, ft.nparams * words_per_value) orelse return setTrap(inst, TRAP_HOST, "out of memory");
            arg_word_types_heap = hp;
            break :blk hp;
        };
        const arg_word_heaps: [*]i32 = if (ft.nparams * words_per_value <= arg_word_heaps_buf.len) &arg_word_heaps_buf else blk: {
            const hp = allocArray(i32, ft.nparams * words_per_value) orelse return setTrap(inst, TRAP_HOST, "out of memory");
            arg_word_heaps_heap = hp;
            break :blk hp;
        };
        const res_word_types: [*]u8 = if (ft.nresults * words_per_value <= res_word_types_buf.len) &res_word_types_buf else blk: {
            const hp = allocArray(u8, ft.nresults * words_per_value) orelse return setTrap(inst, TRAP_HOST, "out of memory");
            res_word_types_heap = hp;
            break :blk hp;
        };
        const res_word_heaps: [*]i32 = if (ft.nresults * words_per_value <= res_word_heaps_buf.len) &res_word_heaps_buf else blk: {
            const hp = allocArray(i32, ft.nresults * words_per_value) orelse return setTrap(inst, TRAP_HOST, "out of memory");
            res_word_heaps_heap = hp;
            break :blk hp;
        };
        for (0..ft.nparams * words_per_value) |wi| {
            arg_word_types[wi] = VT_UNKNOWN;
            arg_word_heaps[wi] = -1;
        }
        for (0..ft.nresults * words_per_value) |wi| {
            res_word_types[wi] = VT_UNKNOWN;
            res_word_heaps[wi] = -1;
        }
        for (0..ft.nparams) |i| {
            arg_word_types[i * words_per_value + 1] = ft.params.?[i];
            arg_word_heaps[i * words_per_value + 1] = if (ft.params_heap) |h| h[i] else -1;
        }
        for (0..ft.nresults) |i| {
            res_word_types[i * words_per_value + 1] = ft.results.?[i];
            res_word_heaps[i * words_per_value + 1] = if (ft.results_heap) |h| h[i] else -1;
        }
        var host_root = GcRoot{ .v2 = results, .cap2 = ft.nresults, .v2_types = ft.results, .v2_heaps = ft.results_heap, .w1 = @ptrCast(cargs), .nw1 = @as(usize, ft.nparams) * words_per_value, .w1_types = arg_word_types, .w1_heaps = arg_word_heaps, .pin = true };
        var host_root2 = GcRoot{ .w1 = @ptrCast(cresults), .nw1 = @as(usize, ft.nresults) * words_per_value, .w1_types = res_word_types, .w1_heaps = res_word_heaps, .pin = true };
        if (!gcPushRootChecked(inst, &host_root)) return setTrap(inst, TRAP_HOST, "out of memory");
        if (!gcPushRootChecked(inst, &host_root2)) {
            gcPopRoot(inst, &host_root);
            return setTrap(inst, TRAP_HOST, "out of memory");
        }
        var nout: usize = @as(usize, @bitCast(@as(isize, -1)));
        inst.depth += 1;
        const rc = host(inst.host_ud.?[func_idx], cargs, ft.nparams, cresults, ft.nresults, &nout);
        inst.depth -= 1;
        gcPopRoot(inst, &host_root2);
        gcPopRoot(inst, &host_root);
        if (rc == ERR_EXCEPTION) return ERR_EXCEPTION;
        if (rc != 0) return setTrap(inst, TRAP_HOST, trapMsg(TRAP_HOST));
        if (nout == @as(usize, @bitCast(@as(isize, -1)))) {
            if (ft.nresults != 0) return setTrap(inst, TRAP_HOST, "host function result count mismatch");
        } else if (nout != 0 and nout != ft.nresults) return setTrap(inst, TRAP_HOST, "host function result count mismatch");
        for (0..ft.nresults) |i| {
            if (cresults[i].type != ft.results.?[i]) return setTrap(inst, TRAP_HOST, "host function result type mismatch");
            results[i] = valueFromC(ft.results.?[i], cresults[i]);
            const rh: i32 = if (ft.results_heap) |h| h[i] else -1;
            const rn: bool = if (ft.results_nullable) |h| h[i] else true;
            if (!validateHostValue(inst, ft.results.?[i], rh, rn, results[i])) {
                jitRecordDeopt(inst, func_idx, 0, DEOPT_HOST_RESULT);
                return setTrap(inst, TRAP_HOST, "host function result type mismatch");
            }
        }
        return OK;
    }
    if (m.has_elem_exprs) {
        inst.deopt_reason = DEOPT_ELEM_EXPR;
        inst.deopt_func = @intCast(func_idx);
        if (jitFeedback(inst, func_idx)) |fb| fb.interp_calls +|= 1;
        return interpret(inst, func_idx, args, results);
    }
    if (inst.jit_bg_poll) |poll| poll(inst);
    if (inst.jit_tier_compile) |tier_compile| {
        if (inst.jit_entries) |entries| {
            if (entries[func_idx].code == null and (inst.jit_rejected == null or !inst.jit_rejected.?[func_idx])) {
                var count: u32 = 1;
                if (inst.jit_call_counts) |counts| {
                    if (counts[func_idx] < 0xffffffff) counts[func_idx] += 1;
                    count = counts[func_idx];
                }
                const threshold: u32 = if (inst.jit_threshold == 0) 1 else inst.jit_threshold;
                if (count >= threshold) _ = tier_compile(inst, func_idx);
            }
        }
    }
    if (inst.jit_entries != null and inst.jit_invoke != null) {
        const entry = &inst.jit_entries.?[func_idx];
        if (entry.code != null) {
            if (jitFeedback(inst, func_idx)) |fb| fb.jit_calls +|= 1;
            inst.depth += 1;
            jitInvokeBegin(inst);
            const rc = inst.jit_invoke.?(inst, func_idx, args, nargs, results, nresults_cap);
            jitInvokeEnd(inst);
            inst.depth -= 1;
            if (rc != OK and rc != ERR_TAILCALL and rc != ERR_EXCEPTION) {
                if (jitFeedback(inst, func_idx)) |fb| {
                    fb.traps +|= 1;
                    fb.last_trap_code = inst.trap_code;
                }
            }
            return rc;
        }
    }
    if (jitFeedback(inst, func_idx)) |fb| fb.interp_calls +|= 1;
    return interpret(inst, func_idx, args, results);
}
fn valueToC(t: u8, v: V) Value {
    var out = Value{ .type = t };
    switch (t) {
        VT_I32 => out.v.i32 = i32Of(v),
        VT_I64 => out.v.i64 = i64Of(v),
        VT_F32 => out.v.f32 = f32Of(v),
        VT_F64 => out.v.f64 = f64Of(v),
        VT_V128 => out.v.v128 = .{ v.lo, v.hi },
        else => out.v.bits = v.lo,
    }
    return out;
}
fn valueFromC(t: u8, v: Value) V {
    return switch (t) {
        VT_I32 => vI32(v.v.i32),
        VT_I64 => vI64(v.v.i64),
        VT_F32 => vF32(v.v.f32),
        VT_F64 => vF64(v.v.f64),
        VT_V128 => .{ .lo = v.v.v128[0], .hi = v.v.v128[1] },
        else => .{ .lo = v.v.bits },
    };
}
pub fn jitFeedback(inst: *Instance, func_idx: u32) ?*JitFeedback {
    if (func_idx >= inst.module.nfuncs) return null;
    if (inst.jit_feedback) |fb| {
        if (@intFromPtr(fb) == 8) return null;
        return &fb[func_idx];
    }
    inst.jit_feedback = allocArray(JitFeedback, inst.module.nfuncs) orelse {
        inst.jit_feedback = @ptrFromInt(8);
        return null;
    };
    return &inst.jit_feedback.?[func_idx];
}
pub fn jitFeedbackRelease(inst: *Instance) bool {
    if (inst.depth != 0 or jitActiveDepth(inst) != 0) return false;
    if (inst.jit_feedback) |fb| {
        if (@intFromPtr(fb) != 8) c.free(@ptrCast(fb));
        inst.jit_feedback = null;
    }
    return true;
}
pub fn jitRecordDeopt(inst: *Instance, func_idx: u32, pc: u32, reason: u32) void {
    inst.deopt_reason = reason;
    inst.deopt_pc = pc;
    inst.deopt_func = if (func_idx < inst.module.nfuncs) @intCast(func_idx) else -1;
    if (jitFeedback(inst, func_idx)) |fb| {
        fb.deopts +|= 1;
        fb.last_deopt_reason = reason;
    }
}
pub fn jitActiveDepth(inst: *const Instance) u32 {
    return @atomicLoad(u32, &@constCast(inst).jit_active_depth, .seq_cst);
}
pub fn jitInvokeBegin(inst: *Instance) void {
    var cur = @atomicLoad(u32, &inst.jit_active_depth, .seq_cst);
    while (cur != 0xffffffff) {
        if (@cmpxchgWeak(u32, &inst.jit_active_depth, cur, cur + 1, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
            continue;
        }
        return;
    }
}
pub fn jitInvokeEnd(inst: *Instance) void {
    var cur = @atomicLoad(u32, &inst.jit_active_depth, .seq_cst);
    while (cur != 0) {
        if (@cmpxchgWeak(u32, &inst.jit_active_depth, cur, cur - 1, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
            continue;
        }
        return;
    }
}
pub fn excSweepBlockedReason(inst: *const Instance) u32 {
    if (excSweepAllowed(inst)) return 0;
    return 1;
}
pub fn excSavedRootsRegistered(inst: *Instance, registered: bool) void {
    inst.exc_saved_registered = registered;
}
pub fn externRefBitsOk(inst: *Instance, bits: u64) bool {
    if (bits == REF_NULL_BITS) return false;
    if (i31BitsValid(bits)) return false;
    if (funcRefIndexBits(bits)) |fi| {
        if (fi < inst.module.nfuncs) return false;
    }
    if (bits & 7 == 3 and excChecked(inst, bits) != null) return false;
    if (gcObjChecked(inst, .{ .lo = bits })) |obj| return obj.kind == GC_KIND_EXTERN_BOX or obj.kind == GC_KIND_EXTERN_WRAP;
    return true;
}
pub fn validateHostValue(inst: *Instance, t: u8, heap: i32, nullable: bool, v: V) bool {
    if (!isRefType(t)) return true;
    if (v.lo == 0xffffffffffffffff) return nullable;
    if (heap >= 0) return gcCastOk(inst, v, t, heap, false);
    return switch (t) {
        VT_FUNCREF => if (funcRefIndexBits(v.lo)) |fi| fi < inst.module.nfuncs else false,
        VT_EXTERNREF => externRefBitsOk(inst, v.lo),
        VT_EXNREF => excChecked(inst, v.lo) != null,
        VT_ANYREF, VT_EQREF, VT_STRUCTREF, VT_ARRAYREF, VT_I31REF => gcCastOk(inst, v, t, -1, false),
        else => false,
    };
}
const TypeEquivCtx = struct {
    m: *Module,
    pairs: [*][2]u32,
    pair_used: [*]bool,
    pair_cap: usize,
    npairs: usize = 0,
    budget: u32 = 16384,
    fn pairSeen(self: *TypeEquivCtx, a: u32, b: u32) bool {
        const lo = @min(a, b);
        const hi = @max(a, b);
        var h: usize = @truncate(mix64(@as(u64, lo) << 32 | hi));
        var probes: usize = 0;
        while (probes < @min(self.pair_cap, 512)) : (probes += 1) {
            const slot = h & (self.pair_cap - 1);
            if (!self.pair_used[slot]) return false;
            if (self.pairs[slot][0] == lo and self.pairs[slot][1] == hi) return true;
            h += 1;
        }
        return false;
    }
    fn pairAdd(self: *TypeEquivCtx, a: u32, b: u32) bool {
        if (self.npairs >= self.pair_cap * 3 / 4) return false;
        const lo = @min(a, b);
        const hi = @max(a, b);
        var h: usize = @truncate(mix64(@as(u64, lo) << 32 | hi));
        var probes: usize = 0;
        while (probes < @min(self.pair_cap, 512)) : (probes += 1) {
            const slot = h & (self.pair_cap - 1);
            if (!self.pair_used[slot]) {
                self.pair_used[slot] = true;
                self.pairs[slot] = .{ lo, hi };
                self.npairs += 1;
                return true;
            }
            if (self.pairs[slot][0] == lo and self.pairs[slot][1] == hi) return true;
            h += 1;
        }
        return false;
    }
};
fn heapEquiv(ctx: *TypeEquivCtx, a: i32, b: i32, depth: u32) bool {
    if (a == b) return true;
    if (a < 0 or b < 0) return false;
    return typeEquiv(ctx, @intCast(a), @intCast(b), depth + 1);
}
fn valEquiv(ctx: *TypeEquivCtx, at: u8, ah: i32, an: bool, bt: u8, bh: i32, bn: bool, depth: u32) bool {
    if (at != bt or an != bn) return false;
    return heapEquiv(ctx, ah, bh, depth);
}
fn fieldEquiv(ctx: *TypeEquivCtx, a: FieldType, b: FieldType, depth: u32) bool {
    if (a.mut != b.mut or a.packed_kind != b.packed_kind) return false;
    return valEquiv(ctx, a.type, a.heap, a.nullable, b.type, b.heap, b.nullable, depth);
}
fn typeEquiv(ctx: *TypeEquivCtx, a: u32, b: u32, depth: u32) bool {
    const m = ctx.m;
    if (a == b) return a < m.ntypes;
    if (a >= m.ntypes or b >= m.ntypes or m.typedefs == null) return false;
    if (ctx.pairSeen(a, b)) return true;
    const da = m.typedefs.?[a];
    const db = m.typedefs.?[b];
    if (da.kind != db.kind or da.final != db.final) return false;
    if (da.rec_lo > a or a >= da.rec_hi or da.rec_hi > m.ntypes) return false;
    if (db.rec_lo > b or b >= db.rec_hi or db.rec_hi > m.ntypes) return false;
    if (da.rec_hi - da.rec_lo != db.rec_hi - db.rec_lo) return false;
    if (a - da.rec_lo != b - db.rec_lo) return false;
    switch (da.kind) {
        0 => {
            if (m.types == null) return false;
            const ta = m.types.?[a];
            const tb = m.types.?[b];
            if (ta.nparams != tb.nparams or ta.nresults != tb.nresults) return false;
        },
        1 => {
            if (da.nfields != db.nfields) return false;
            if (da.nfields > 0 and (da.fields == null or db.fields == null)) return false;
        },
        2 => {
            if (da.nfields != 1 or db.nfields != 1 or da.fields == null or db.fields == null) return false;
        },
        else => return false,
    }
    if (depth > 512 or ctx.budget == 0) return false;
    ctx.budget -= 1;
    if (!ctx.pairAdd(a, b)) return false;
    if (!heapEquiv(ctx, da.super, db.super, depth)) return false;
    switch (da.kind) {
        0 => {
            if (m.types == null) return false;
            const ta = m.types.?[a];
            const tb = m.types.?[b];
            for (0..ta.nparams) |i| {
                const ah: i32 = if (ta.params_heap) |h| h[i] else -1;
                const bh: i32 = if (tb.params_heap) |h| h[i] else -1;
                const an: bool = if (ta.params_nullable) |h| h[i] else true;
                const bn: bool = if (tb.params_nullable) |h| h[i] else true;
                if (!valEquiv(ctx, ta.params.?[i], ah, an, tb.params.?[i], bh, bn, depth)) return false;
            }
            for (0..ta.nresults) |i| {
                const ah: i32 = if (ta.results_heap) |h| h[i] else -1;
                const bh: i32 = if (tb.results_heap) |h| h[i] else -1;
                const an: bool = if (ta.results_nullable) |h| h[i] else true;
                const bn: bool = if (tb.results_nullable) |h| h[i] else true;
                if (!valEquiv(ctx, ta.results.?[i], ah, an, tb.results.?[i], bh, bn, depth)) return false;
            }
            return true;
        },
        1 => {
            for (0..da.nfields) |i| {
                if (!fieldEquiv(ctx, da.fields.?[i], db.fields.?[i], depth)) return false;
            }
            return true;
        },
        2 => {
            return fieldEquiv(ctx, da.fields.?[0], db.fields.?[0], depth);
        },
        else => return false,
    }
}
fn equivMemoLock(m: *Module) bool {
    var yields: u32 = 0;
    while (@atomicRmw(u32, &m.equiv_memo_lock, .Xchg, 1, .seq_cst) != 0) {
        if (yields >= 128) return false;
        callLockPause(yields);
        yields +|= 1;
    }
    return true;
}
fn equivMemoUnlock(m: *Module) void {
    @atomicStore(u32, &m.equiv_memo_lock, 0, .seq_cst);
}
fn equivMemoKey(a: u32, b: u32) u64 {
    return (@as(u64, @min(a, b)) << 32) | @max(a, b);
}
fn equivMemoLookup(m: *Module, a: u32, b: u32) bool {
    if (!equivMemoLock(m)) return false;
    defer equivMemoUnlock(m);
    const keys = m.equiv_memo_keys orelse return false;
    if (m.equiv_memo_cap == 0 or m.equiv_memo_cap > 1048576 or (m.equiv_memo_cap & (m.equiv_memo_cap - 1)) != 0) return false;
    const key = equivMemoKey(a, b);
    var h: usize = @truncate(mix64(key));
    var probes: usize = 0;
    while (probes < @min(m.equiv_memo_cap, 512)) : (probes += 1) {
        const slot = h & (m.equiv_memo_cap - 1);
        if (keys[slot] == 0) return false;
        if (keys[slot] == key) return true;
        h += 1;
    }
    return false;
}
fn equivMemoStore(m: *Module, a: u32, b: u32) void {
    if (!equivMemoLock(m)) return;
    defer equivMemoUnlock(m);
    if (m.equiv_memo_keys == null) {
        if (moduleRetainedBytes(m) + 16384 * 8 > MODULE_RETAINED_MAX) return;
        m.equiv_memo_keys = allocArray(u64, 16384) orelse return;
        m.equiv_memo_cap = 16384;
        m.equiv_memo_count = 0;
    }
    if (m.equiv_memo_count >= 12288) {
        _ = c.memset(@ptrCast(m.equiv_memo_keys.?), 0, m.equiv_memo_cap * @sizeOf(u64));
        m.equiv_memo_count = 0;
    }
    if (m.equiv_memo_cap == 0 or m.equiv_memo_cap > 1048576 or (m.equiv_memo_cap & (m.equiv_memo_cap - 1)) != 0) return;
    const keys = m.equiv_memo_keys.?;
    const key = equivMemoKey(a, b);
    var h: usize = @truncate(mix64(key));
    var probes: usize = 0;
    while (probes < @min(m.equiv_memo_cap, 512)) : (probes += 1) {
        const slot = h & (m.equiv_memo_cap - 1);
        if (keys[slot] == key) return;
        if (keys[slot] == 0) {
            keys[slot] = key;
            m.equiv_memo_count += 1;
            return;
        }
        h += 1;
    }
}
pub fn typesEqual(m: *Module, a: u32, b: u32) bool {
    if (a == b) return a < m.ntypes;
    if (a >= m.ntypes or b >= m.ntypes) return false;
    if (m.equiv_memo_ready and equivMemoLookup(m, a, b)) return true;
    var stack_pairs: [2048][2]u32 = @splat(.{ 0, 0 });
    var stack_used: [2048]bool = @splat(false);
    var heap_pairs: ?[*][2]u32 = null;
    var heap_used: ?[*]bool = null;
    defer {
        c.free(@ptrCast(heap_pairs));
        c.free(heap_used);
    }
    var pair_cap: usize = 2048;
    if (m.ntypes > 1024) {
        const want: usize = if (m.ntypes > 4096) 16384 else 8192;
        if (allocArray([2]u32, want)) |hp| {
            if (allocArray(bool, want)) |hu| {
                heap_pairs = hp;
                heap_used = hu;
                pair_cap = want;
            } else {
                c.free(@ptrCast(hp));
            }
        }
    }
    var ctx = TypeEquivCtx{
        .m = m,
        .pairs = if (heap_pairs) |hp| hp else &stack_pairs,
        .pair_used = if (heap_used) |hu| hu else &stack_used,
        .pair_cap = pair_cap,
        .budget = @intCast(pair_cap * 8),
    };
    const result = typeEquiv(&ctx, a, b, 0);
    if (result and m.equiv_memo_ready) equivMemoStore(m, a, b);
    return result;
}
fn fusedBin32(op: u32, a: u32, b: u32) u32 {
    return switch (op) {
        0x6a => a +% b,
        0x6b => a -% b,
        0x6c => a *% b,
        0x71 => a & b,
        0x72 => a | b,
        0x73 => a ^ b,
        0x74 => a << @intCast(b & 31),
        0x75 => @bitCast(@as(i32, @bitCast(a)) >> @intCast(b & 31)),
        0x77 => std_rotl32(a, b),
        0x78 => std_rotr32(a, b),
        else => a >> @intCast(b & 31),
    };
}
fn fusedBin64(op: u32, a: u64, b: u64) u64 {
    return switch (op) {
        0x7c => a +% b,
        0x7d => a -% b,
        0x7e => a *% b,
        0x83 => a & b,
        0x84 => a | b,
        0x85 => a ^ b,
        0x86 => a << @intCast(b & 63),
        0x87 => @bitCast(@as(i64, @bitCast(a)) >> @intCast(b & 63)),
        0x89 => std_rotl64(a, b),
        0x8a => std_rotr64(a, b),
        else => a >> @intCast(b & 63),
    };
}
fn fusedCmp32(op: u32, a: u32, b: u32) bool {
    const ai: i32 = @bitCast(a);
    const bi: i32 = @bitCast(b);
    return switch (op) {
        0x46 => ai == bi,
        0x47 => ai != bi,
        0x48 => ai < bi,
        0x49 => a < b,
        0x4a => ai > bi,
        0x4b => a > b,
        0x4c => ai <= bi,
        0x4d => a <= b,
        0x4e => ai >= bi,
        else => a >= b,
    };
}
fn fusedCmp64(op: u32, a: u64, b: u64) bool {
    const ai: i64 = @bitCast(a);
    const bi: i64 = @bitCast(b);
    return switch (op) {
        0x51 => ai == bi,
        0x52 => ai != bi,
        0x53 => ai < bi,
        0x54 => a < b,
        0x55 => ai > bi,
        0x56 => a > b,
        0x57 => ai <= bi,
        0x58 => a <= b,
        0x59 => ai >= bi,
        else => a >= b,
    };
}
fn isFusedBin32(op: u32) bool {
    return op == 0x6a or op == 0x6b or op == 0x6c or (op >= 0x71 and op <= 0x78);
}
fn isFusedBin64(op: u32) bool {
    return op == 0x7c or op == 0x7d or op == 0x7e or (op >= 0x83 and op <= 0x8a);
}
fn isFusedDivRem(op: u32) bool {
    return (op >= 0x6d and op <= 0x70) or (op >= 0x7f and op <= 0x82);
}
fn fusedDivRem(op: u32, a: u64, b: u64) ?u64 {
    if (op <= 0x70) {
        const au: u32 = @truncate(a);
        const bu: u32 = @truncate(b);
        if (bu == 0) return null;
        const ai: i32 = @bitCast(au);
        const bi: i32 = @bitCast(bu);
        return switch (op) {
            0x6d => if (ai == -2147483648 and bi == -1) null else @as(u32, @bitCast(@divTrunc(ai, bi))),
            0x6e => au / bu,
            0x6f => @as(u32, @bitCast(if (ai == -2147483648 and bi == -1) @as(i32, 0) else @rem(ai, bi))),
            else => au % bu,
        };
    }
    if (b == 0) return null;
    const ai: i64 = @bitCast(a);
    const bi: i64 = @bitCast(b);
    return switch (op) {
        0x7f => if (ai == -9223372036854775808 and bi == -1) null else @as(u64, @bitCast(@divTrunc(ai, bi))),
        0x80 => a / b,
        0x81 => @as(u64, @bitCast(if (ai == -9223372036854775808 and bi == -1) @as(i64, 0) else @rem(ai, bi))),
        else => a % b,
    };
}
fn fusedDivRemTrap(op: u32, b: u64) u32 {
    const zero = if (op <= 0x70) @as(u32, @truncate(b)) == 0 else b == 0;
    return if (zero) TRAP_DIV_ZERO else TRAP_INT_OVERFLOW;
}
fn fusedF32(op: u32, a: V, b: V) V {
    if (op == 0x98) return .{ .lo = (a.lo & 0x7fffffff) | (b.lo & 0x80000000) };
    const x = f32Of(a);
    const y = f32Of(b);
    return .{ .lo = @as(u32, @bitCast(switch (op) {
        0x92 => x + y,
        0x93 => x - y,
        0x94 => x * y,
        0x95 => x / y,
        0x96 => floatMin(f32, x, y),
        else => floatMax(f32, x, y),
    })) };
}
fn fusedF64(op: u32, a: V, b: V) V {
    if (op == 0xa6) return .{ .lo = (a.lo & 0x7fffffffffffffff) | (b.lo & 0x8000000000000000) };
    const x = f64Of(a);
    const y = f64Of(b);
    return vF64(switch (op) {
        0xa0 => x + y,
        0xa1 => x - y,
        0xa2 => x * y,
        0xa3 => x / y,
        0xa4 => floatMin(f64, x, y),
        else => floatMax(f64, x, y),
    });
}
fn fusedLoad(data: [*]u8, mlen: u64, addr: u64, op: u32, offset: u64) ?u64 {
    const size: u64 = mem_op_sizes[op - 0x28];
    const eff = addr +% offset;
    if (eff < addr or size > mlen or eff > mlen - size) return null;
    const p = data + @as(usize, @intCast(eff));
    var bits: u64 = switch (size) {
        1 => p[0],
        2 => @as(*align(1) const u16, @ptrCast(p)).*,
        4 => @as(*align(1) const u32, @ptrCast(p)).*,
        else => @as(*align(1) const u64, @ptrCast(p)).*,
    };
    if (builtin.cpu.arch.endian() == .big) bits = @byteSwap(bits) >> @intCast(64 - size * 8);
    switch (op) {
        0x2c, 0x30 => bits = @bitCast(@as(i64, @as(i8, @bitCast(@as(u8, @truncate(bits)))))),
        0x2e, 0x32 => bits = @bitCast(@as(i64, @as(i16, @bitCast(@as(u16, @truncate(bits)))))),
        0x34 => bits = @bitCast(@as(i64, @as(i32, @bitCast(@as(u32, @truncate(bits)))))),
        else => {},
    }
    if (op == 0x28 or op == 0x2a or (op >= 0x2c and op <= 0x2f)) bits &= 0xffffffff;
    return bits;
}
fn fusedStore(data: [*]u8, mlen: u64, addr: u64, op: u32, offset: u64, val: u64) bool {
    const size: u64 = mem_op_sizes[op - 0x28];
    const eff = addr +% offset;
    if (eff < addr or size > mlen or eff > mlen - size) return false;
    const p = data + @as(usize, @intCast(eff));
    const sv = if (builtin.cpu.arch.endian() == .big) @byteSwap(val) >> @intCast(64 - size * 8) else val;
    switch (size) {
        1 => p[0] = @truncate(sv),
        2 => @as(*align(1) u16, @ptrCast(p)).* = @truncate(sv),
        4 => @as(*align(1) u32, @ptrCast(p)).* = @truncate(sv),
        else => @as(*align(1) u64, @ptrCast(p)).* = sv,
    }
    return true;
}
fn osrCheck(inst: *Instance, func_idx: u32, ctrls: [*]Ctrl, nctrl: u32, locals: [*]V, stack: [*]V, sp: u32, results: [*]V, counter: *u32, done: *bool, loop_pc: u32) ?c_int {
    if (done.*) return null;
    if (inst.module.has_elem_exprs) {
        done.* = true;
        jitRecordDeopt(inst, func_idx, loop_pc, DEOPT_ELEM_EXPR);
        return null;
    }
    if (inst.jit_tier_compile == null and inst.jit_osr_invoke == null) return null;
    counter.* +|= 1;
    if (counter.* < 10000) return null;
    counter.* = 0;
    var i: u32 = 0;
    while (i < nctrl) : (i += 1) {
        if (ctrls[i].op == 0x06 or ctrls[i].op == 0x1f or ctrls[i].in_catch) return null;
    }
    if (inst.jit_bg_poll) |poll| poll(inst);
    const entries = inst.jit_entries orelse return null;
    if (entries[func_idx].code == null) {
        if (inst.jit_rejected != null and inst.jit_rejected.?[func_idx]) {
            done.* = true;
            return null;
        }
        if (inst.jit_tier_compile) |tier_compile| {
            _ = tier_compile(inst, func_idx);
            if (inst.jit_bg_poll) |poll| poll(inst);
        }
        if (entries[func_idx].code == null) {
            if (inst.jit_rejected != null and inst.jit_rejected.?[func_idx]) done.* = true;
            return null;
        }
    }
    const osr_invoke = inst.jit_osr_invoke orelse {
        done.* = true;
        return null;
    };
    if (jitFeedback(inst, func_idx)) |fb| fb.osr_entries +|= 1;
    jitInvokeBegin(inst);
    const rc = osr_invoke(inst, func_idx, loop_pc, locals, stack, sp, results);
    jitInvokeEnd(inst);
    if (rc == ERR_UNSUPPORTED) {
        done.* = true;
        if (jitFeedback(inst, func_idx)) |fb| fb.osr_rejects +|= 1;
        jitRecordDeopt(inst, func_idx, loop_pc, DEOPT_OSR_UNSUPPORTED);
        return null;
    }
    return rc;
}
fn fusedIdxOk(ins: Instr, nlocals: u32, nglobals: u32) bool {
    return switch (ins.op) {
        0x20, 0x21, 0x22 => ins.a < nlocals,
        0x23, 0x24 => ins.a < nglobals,
        else => true,
    };
}
fn interpMinSp(op: u32) u32 {
    return switch (op) {
        0x04, 0x0a, 0x0d, 0x0e, 0x11, 0x13, 0x14, 0x15, 0x1a, 0x21, 0x22, 0x24, 0x25, 0x28...0x35, 0x40, 0x45, 0x50, 0x67...0x69, 0x79...0x7b, 0x8b...0x91, 0x99...0x9f, 0xa7...0xc4, 0xd1, 0xd4, 0xd5, 0xd6 => 1,
        0x1b, 0x1c => 3,
        0x26, 0x36...0x3e, 0x46...0x4f, 0x51...0x66, 0x6a...0x78, 0x7c...0x8a, 0x92...0x98, 0xa0...0xa6, 0xd3 => 2,
        else => 0,
    };
}
fn interpPushOp(op: u32) bool {
    return op == 0x20 or op == 0x23 or op == 0x3f or (op >= 0x41 and op <= 0x44) or op == 0xd0 or op == 0xd2;
}
fn interpIndexAOp(op: u32) bool {
    return switch (op) {
        0x08, 0x09, 0x0c, 0x0d, 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x20...0x26, 0x3f, 0x40, 0xd2, 0xd5, 0xd6 => true,
        else => false,
    };
}
fn ctrlBranchOk(fr: Ctrl, arity: u32, sp: u32, stack_cap: usize, ncode: u32) bool {
    if (fr.base > sp or arity > sp - fr.base) return false;
    if (@as(u64, fr.base) + arity > stack_cap) return false;
    if (fr.op == 0x03) return fr.loop_pc < ncode;
    return fr.end_pc < ncode;
}
fn interpret(inst: *Instance, func_idx: u32, args: [*]const V, results: [*]V) c_int {
    const m = inst.module;
    if (func_idx >= m.nfuncs or m.funcs == null or m.types == null) return setTrap(inst, TRAP_TYPE_MISMATCH, "function index out of range");
    const func = &m.funcs.?[func_idx];
    if (func.type_idx >= m.ntypes) return setTrap(inst, TRAP_TYPE_MISMATCH, "function type index out of range");
    const ft = m.types.?[func.type_idx];
    if (ft.nparams > func.nlocals) return setTrap(inst, TRAP_TYPE_MISMATCH, "function locals are incomplete");
    if (func.ncode == 0 or func.code == null) return setTrap(inst, TRAP_TYPE_MISMATCH, "function code is missing");
    if ((ft.nparams > 0 and ft.params == null) or (ft.nresults > 0 and ft.results == null)) return setTrap(inst, TRAP_TYPE_MISMATCH, "function type is incomplete");
    if (func.nlocals > ft.nparams and func.locals == null) return setTrap(inst, TRAP_TYPE_MISMATCH, "function locals are incomplete");
    if (m.nmems > 0 and (m.mems == null or inst.mem_data == null or inst.mem_len == null)) return setTrap(inst, TRAP_TYPE_MISMATCH, "instance memories are missing");
    if (inst.depth >= 4096) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
    inst.depth += 1;
    defer inst.depth -= 1;
    const frame_slots: u64 = @as(u64, func.nlocals) + @as(u64, func.max_stack) + 64;
    if (frame_slots > 16777216) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
    const frame_bytes: usize = @intCast(frame_slots * @sizeOf(V));
    if (inst.call_frame_bytes > 268435456 or frame_bytes > 268435456 - inst.call_frame_bytes) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
    inst.call_frame_bytes += frame_bytes;
    defer inst.call_frame_bytes -= frame_bytes;
    var locals_buf: [64]V = undefined;
    var locals_heap: ?[*]V = null;
    const locals: [*]V = if (func.nlocals <= 64) &locals_buf else blk: {
        const p = allocArray(V, func.nlocals) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
        locals_heap = p;
        break :blk p;
    };
    defer if (locals_heap) |p| c.free(p);
    for (0..ft.nparams) |i| locals[i] = args[i];
    {
        var li: u32 = ft.nparams;
        while (li < func.nlocals) : (li += 1) {
            locals[li] = if (func.locals != null and isRefType(func.locals.?[li])) .{ .lo = 0xffffffffffffffff } else .{};
        }
    }
    const stack_cap: usize = @as(usize, func.max_stack) + 64;
    var stack_buf: [256]V = undefined;
    var stack_heap: ?[*]V = null;
    const stack: [*]V = if (stack_cap <= 256) &stack_buf else blk: {
        const p = allocArray(V, stack_cap) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
        stack_heap = p;
        break :blk p;
    };
    defer if (stack_heap) |p| c.free(p);
    var sp: u32 = 0;
    var gc_root = GcRoot{ .v1 = locals, .n1 = func.nlocals, .v2 = stack, .sp2 = &sp, .cap2 = stack_cap, .v1_types = func.locals, .v1_heaps = func.locals_heap };
    if (!gcPushRootChecked(inst, &gc_root)) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
    defer gcPopRoot(inst, &gc_root);
    var ctrls_buf: [64]Ctrl = undefined;
    var ctrls: [*]Ctrl = &ctrls_buf;
    var ctrls_cap: u32 = 64;
    var ctrl_charged: usize = 0;
    defer inst.call_frame_bytes -= ctrl_charged;
    var ctrls_heap: ?[*]Ctrl = null;
    defer if (ctrls_heap) |p| c.free(p);
    var nctrl: u32 = 0;
    gc_root.ctrl_arr_ptr = &ctrls;
    gc_root.ctrl_n_ptr = &nctrl;
    var fuel_left: u64 = 0;
    var fuel_debt: u64 = 0;
    defer {
        if (fuel_debt > 0) {
            if (fuel_left >= fuel_debt) {
                fuel_left -= fuel_debt;
            } else {
                _ = chargeFuel(inst, fuel_debt - fuel_left, 0);
                fuel_left = 0;
            }
            fuel_debt = 0;
        }
        fuelRefund(inst, fuel_left);
    }
    var mem0_data: ?[*]u8 = if (m.nmems > 0) inst.mem_data.?[0] else null;
    var mem0_len: u64 = if (m.nmems > 0) inst.mem_len.?[0] else 0;
    const mem0_shared: ?*SharedMemory = if (m.nmems > 0 and inst.mem_shared != null) inst.mem_shared.?[0] else null;
    const mem0_64: bool = m.nmems > 0 and m.mems.?[0].memory64;
    const code = func.code.?;
    var pc: u32 = 0;
    var root_pc: u32 = 0;
    gc_root.v2_kind_base = func.stack_kinds;
    gc_root.v2_kind_offsets = func.stack_kind_offsets;
    gc_root.v2_pc_ptr = &root_pc;
    gc_root.v2_kind_ncode = func.ncode;
    var osr_counter: u32 = 0;
    var osr_done: bool = false;
    while (pc < func.ncode) {
        if (mem0_shared) |sm| {
            mem0_data = sm.data;
            const shared_len = atomicLoadU64(&sm.len);
            if (shared_len != mem0_len) {
                mem0_len = shared_len;
                inst.mem_len.?[0] = mem0_len;
            }
        }
        {
            const fuel_need: u64 = 1 + fuel_debt;
            if (fuel_left < fuel_need) {
                fuel_left += fuelTake(inst, 8192);
                if (fuel_left < fuel_need) {
                    fuel_left = 0;
                    fuel_debt = 0;
                    return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
                }
            }
            fuel_left -= fuel_need;
            fuel_debt = 0;
        }
        if (@as(u64, sp) > stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
        root_pc = pc;
        const ins = &code[pc];
        if (sp < interpMinSp(ins.op)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        if (interpPushOp(ins.op) and @as(u64, sp) >= stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
        if (interpIndexAOp(ins.op) and ins.a > 0xffffffff) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        if ((ins.op == 0x11 or ins.op == 0x13) and ins.b > 0xffffffff) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        if ((ins.op == 0x02 or ins.op == 0x03 or ins.op == 0x04 or ins.op == 0x06 or ins.op == 0x1f) and (ins.a > 0xffffffff or ins.b > 0xffffffff)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        pc += 1; fuel_debt += 1;
        switch (ins.op) {
            0x00 => return setTrap(inst, TRAP_UNREACHABLE, trapMsg(TRAP_UNREACHABLE)),
            0x01 => {},
            0x02, 0x03, 0x06, 0x1f => {
                if (nctrl == ctrls_cap) {
                    if (ctrls_cap >= 1048576) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                    const ncap = ctrls_cap * 2;
                    const ctrl_charge = @as(usize, ncap - ctrls_cap) * @sizeOf(Ctrl);
                    if (inst.call_frame_bytes + ctrl_charge > 268435456) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                    inst.call_frame_bytes += ctrl_charge;
                    ctrl_charged += ctrl_charge;
                    const np = allocArray(Ctrl, ncap) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                    _ = c.memcpy(np, ctrls, @as(usize, nctrl) * @sizeOf(Ctrl));
                    if (ctrls_heap) |old| c.free(old);
                    ctrls_heap = np;
                    ctrls = np;
                    ctrls_cap = ncap;
                }
                if (sp < @as(u32, @truncate(ins.a))) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                ctrls[nctrl] = .{ .op = ins.op, .arity = @truncate(ins.b), .nparams = @truncate(ins.a), .base = sp - @as(u32, @truncate(ins.a)), .end_pc = ins.end_idx, .else_pc = ins.else_idx, .loop_pc = pc - 1, .pool_off = instrE32(ins.*), .ncatch = instrF32(ins.*) };
                nctrl += 1;
            },
            0x07, 0x19, 0x18 => {
                if (nctrl == 0) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const fr = ctrls[nctrl - 1];
                if (!ctrlBranchOk(fr, fr.arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                var i: u32 = 0;
                while (i < fr.arity) : (i += 1) stack[fr.base + i] = stack[sp - fr.arity + i];
                sp = fr.base + fr.arity;
                nctrl -= 1;
                pc = fr.end_pc + 1;
            },
            0x08 => {
                if (@as(u32, @truncate(ins.a)) >= m.ntags or m.tags == null or m.types == null or m.tags.?[@truncate(ins.a)].type_idx >= m.ntypes) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                const tt = m.types.?[m.tags.?[@truncate(ins.a)].type_idx];
                if (sp < tt.nparams) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const arg_base = sp - tt.nparams;
                const exc = newExc(inst, @truncate(ins.a), stack + arg_base, tt.nparams) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                inst.pending_exc = exc;
                if (handleThrow(inst, func, ctrls, @as(i32, @intCast(nctrl)) - 1, stack, &sp, &pc, &nctrl)) {
                    continue;
                }
                return ERR_EXCEPTION;
            },
            0x09 => {
                const depth: u32 = @truncate(ins.a);
                if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const fr = ctrls[nctrl - 1 - depth];
                const exc = fr.exc orelse return setTrap(inst, TRAP_EXCEPTION, trapMsg(TRAP_EXCEPTION));
                inst.pending_exc = exc;
                const start_idx: i32 = @as(i32, @intCast(nctrl - 1 - depth)) - 1;
                if (handleThrow(inst, func, ctrls, start_idx, stack, &sp, &pc, &nctrl)) {
                    continue;
                }
                return ERR_EXCEPTION;
            },
            0x0a => {
                if (sp == 0) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const ref = stack[sp].lo;
                inst.pending_exc = excChecked(inst, ref) orelse return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                if (handleThrow(inst, func, ctrls, @as(i32, @intCast(nctrl)) - 1, stack, &sp, &pc, &nctrl)) {
                    continue;
                }
                return ERR_EXCEPTION;
            },
            0x12 => {
                const callee_idx: u32 = @truncate(ins.a);
                if (callee_idx >= m.nfuncs or m.funcs.?[callee_idx].type_idx >= m.ntypes) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                const callee = m.types.?[m.funcs.?[callee_idx].type_idx];
                if (sp < callee.nparams) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const arg_base = sp - callee.nparams;
                if (!ensureTailArgs(inst, callee.nparams)) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                if (callee.nparams > 0) _ = c.memcpy(@ptrCast(inst.tail_args.?), @ptrCast(stack + arg_base), @as(usize, callee.nparams) * @sizeOf(V));
                if (callee_idx > 0x7fffffff) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                inst.tail_func = @intCast(callee_idx);
                inst.tail_nargs = callee.nparams;
                return ERR_TAILCALL;
            },
            0x13 => {
                if (sp == 0 or @as(u32, @truncate(ins.b)) >= m.ntables or m.tables == null or @as(u32, @truncate(ins.a)) >= m.ntypes) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const elem_idx = if (m.tables.?[@truncate(ins.b)].is64) stack[sp].lo else stack[sp].lo & 0xffffffff;
                const table_idx: u32 = @truncate(ins.b);
                if (elem_idx >= instanceTableLen(inst, table_idx)) return setTrap(inst, TRAP_OOB, "undefined element: out of bounds table access");
                const ref = tableGet(inst, table_idx, elem_idx);
                if (ref.lo == 0xffffffffffffffff) return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                const callee_idx: u32 = funcRefIndexBits(ref.lo) orelse return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                if (callee_idx >= m.nfuncs) return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                if (ins.a > 0x7fffffff or m.funcs == null or m.types == null or m.funcs.?[callee_idx].type_idx > 0x7fffffff) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                if (!valSubtype(m, VT_FUNCREF, @intCast(m.funcs.?[callee_idx].type_idx), VT_FUNCREF, @intCast(ins.a))) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                const callee = m.types.?[@truncate(ins.a)];
                if (sp < callee.nparams) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const arg_base = sp - callee.nparams;
                if (!ensureTailArgs(inst, callee.nparams)) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                if (callee.nparams > 0) _ = c.memcpy(@ptrCast(inst.tail_args.?), @ptrCast(stack + arg_base), @as(usize, callee.nparams) * @sizeOf(V));
                if (callee_idx > 0x7fffffff) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                inst.tail_func = @intCast(callee_idx);
                inst.tail_nargs = callee.nparams;
                return ERR_TAILCALL;
            },
            0x04 => {
                if (sp == 0) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const cond = stack[sp].lo & 0xffffffff;
                if (cond != 0) {
                    if (nctrl == ctrls_cap) {
                    if (ctrls_cap >= 1048576) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                    const ncap = ctrls_cap * 2;
                    const ctrl_charge = @as(usize, ncap - ctrls_cap) * @sizeOf(Ctrl);
                    if (inst.call_frame_bytes + ctrl_charge > 268435456) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                    inst.call_frame_bytes += ctrl_charge;
                    ctrl_charged += ctrl_charge;
                    const np = allocArray(Ctrl, ncap) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                    _ = c.memcpy(np, ctrls, @as(usize, nctrl) * @sizeOf(Ctrl));
                    if (ctrls_heap) |old| c.free(old);
                    ctrls_heap = np;
                    ctrls = np;
                    ctrls_cap = ncap;
                }
                if (sp < @as(u32, @truncate(ins.a))) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                ctrls[nctrl] = .{ .op = ins.op, .arity = @truncate(ins.b), .nparams = @truncate(ins.a), .base = sp - @as(u32, @truncate(ins.a)), .end_pc = ins.end_idx, .else_pc = ins.else_idx, .loop_pc = pc - 1 };
                    nctrl += 1;
                } else if (ins.else_idx != 0xffffffff and ins.else_idx < func.ncode) {
                    if (nctrl == ctrls_cap) {
                    if (ctrls_cap >= 1048576) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                    const ncap = ctrls_cap * 2;
                    const ctrl_charge = @as(usize, ncap - ctrls_cap) * @sizeOf(Ctrl);
                    if (inst.call_frame_bytes + ctrl_charge > 268435456) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                    inst.call_frame_bytes += ctrl_charge;
                    ctrl_charged += ctrl_charge;
                    const np = allocArray(Ctrl, ncap) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                    _ = c.memcpy(np, ctrls, @as(usize, nctrl) * @sizeOf(Ctrl));
                    if (ctrls_heap) |old| c.free(old);
                    ctrls_heap = np;
                    ctrls = np;
                    ctrls_cap = ncap;
                }
                if (sp < @as(u32, @truncate(ins.a))) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                ctrls[nctrl] = .{ .op = ins.op, .arity = @truncate(ins.b), .nparams = @truncate(ins.a), .base = sp - @as(u32, @truncate(ins.a)), .end_pc = ins.end_idx, .else_pc = ins.else_idx, .loop_pc = pc - 1 };
                    nctrl += 1;
                    pc = ins.else_idx + 1;
                } else {
                    if (ins.end_idx >= func.ncode) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    pc = ins.end_idx + 1;
                }
            },
            0x05 => {
                if (nctrl == 0) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const fr = ctrls[nctrl - 1];
                if (!ctrlBranchOk(fr, fr.arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                var i: u32 = 0;
                while (i < fr.arity) : (i += 1) stack[fr.base + i] = stack[sp - fr.arity + i];
                sp = fr.base + fr.arity;
                nctrl -= 1;
                pc = fr.end_pc + 1;
            },
            0x0b => {
                if (nctrl == 0) {
                    if (sp < ft.nresults) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    var i: u32 = 0;
                    while (i < ft.nresults) : (i += 1) results[i] = stack[sp - ft.nresults + i];
                    return OK;
                }
                const fr = ctrls[nctrl - 1];
                if (fr.base > sp or fr.arity > sp - fr.base or @as(u64, fr.base) + fr.arity > stack_cap) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                var i: u32 = 0;
                while (i < fr.arity) : (i += 1) stack[fr.base + i] = stack[sp - fr.arity + i];
                sp = fr.base + fr.arity;
                nctrl -= 1;
            },
            0xfb0018, 0xfb0019 => {
                if (sp == 0) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const ref = stack[sp - 1];
                const target_t: u8 = @truncate(instrF32(ins.*));
                const target_heap: i32 = instrEHeap(ins.*);
                const cast_ok = gcCastOk(inst, ref, target_t, target_heap, instrD32(ins.*) & 2 != 0);
                const take = if (ins.op == 0xfb0018) cast_ok else !cast_ok;
                if (take) {
                    const depth: u32 = @truncate(ins.a);
                    if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    const fr = ctrls[nctrl - 1 - depth];
                    const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                    if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    var i: u32 = 0;
                    while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                    sp = fr.base + arity;
                    if (fr.op == 0x03) {
                        nctrl = nctrl - depth;
                        pc = fr.loop_pc + 1;
                        if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                    } else {
                        nctrl = nctrl - 1 - depth;
                        pc = fr.end_pc + 1;
                    }
                }
            },
            0xd4 => {
                if (sp == 0) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                if (stack[sp - 1].lo == 0xffffffffffffffff) return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
            },
            0xd5, 0xd6 => {
                if (sp == 0) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const is_null = stack[sp - 1].lo == 0xffffffffffffffff;
                const take = if (ins.op == 0xd5) is_null else !is_null;
                if (ins.op == 0xd5 and !is_null) {} else if (take) {
                    if (ins.op == 0xd5) sp -= 1;
                    const depth: u32 = @truncate(ins.a);
                    if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    const fr = ctrls[nctrl - 1 - depth];
                    const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                    if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    var i: u32 = 0;
                    while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                    sp = fr.base + arity;
                    if (fr.op == 0x03) {
                        nctrl = nctrl - depth;
                        pc = fr.loop_pc + 1;
                        if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                    } else {
                        nctrl = nctrl - 1 - depth;
                        pc = fr.end_pc + 1;
                    }
                } else {
                    sp -= 1;
                }
            },
            0x0c, 0x0d => {
                var take = true;
                if (ins.op == 0x0d) {
                    if (sp == 0) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    sp -= 1;
                    take = (stack[sp].lo & 0xffffffff) != 0;
                }
                if (take) {
                    const depth: u32 = @truncate(ins.a);
                    if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    const fr = ctrls[nctrl - 1 - depth];
                    const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                    if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    var i: u32 = 0;
                    while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                    sp = fr.base + arity;
                    if (fr.op == 0x03) {
                        nctrl = nctrl - depth;
                        pc = fr.loop_pc + 1;
                        if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                    } else {
                        nctrl = nctrl - 1 - depth;
                        pc = fr.end_pc + 1;
                    }
                }
            },
            0x0e => {
                if (sp == 0) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const idx = stack[sp].lo & 0xffffffff;
                var target: u32 = instrD32(ins.*);
                if (idx < ins.b) {
                    if (func.pool == null or ins.a > func.npool or idx >= func.npool - @as(u32, @truncate(ins.a))) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    target = func.pool.?[@as(u32, @truncate(ins.a)) + @as(u32, @truncate(idx))];
                }
                if (target >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const fr = ctrls[nctrl - 1 - target];
                const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                var i: u32 = 0;
                while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                sp = fr.base + arity;
                if (fr.op == 0x03) {
                    nctrl = nctrl - target;
                    pc = fr.loop_pc + 1;
                    if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                } else {
                    nctrl = nctrl - 1 - target;
                    pc = fr.end_pc + 1;
                }
            },
            0x0f => {
                if (sp < ft.nresults) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                var i: u32 = 0;
                while (i < ft.nresults) : (i += 1) results[i] = stack[sp - ft.nresults + i];
                return OK;
            },
            0x10 => {
                const callee_idx: u32 = @truncate(ins.a);
                if (callee_idx >= m.nfuncs or m.funcs.?[callee_idx].type_idx >= m.ntypes) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                const callee = m.types.?[m.funcs.?[callee_idx].type_idx];
                if (sp < callee.nparams) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const arg_base = sp - callee.nparams;
                if (@as(u64, arg_base) + callee.nresults > stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                var tmp_buf: [256]V = undefined;
                var tmp_heap: ?[*]V = null;
                defer if (tmp_heap) |hp| c.free(@ptrCast(hp));
                const tmp_results: [*]V = if (callee.nresults <= 256) &tmp_buf else blk: {
                    const hp = allocArray(V, callee.nresults) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                    tmp_heap = hp;
                    break :blk hp;
                };
                fuelRefund(inst, fuel_left);
                fuel_left = 0;
                const rc = callFunc(inst, callee_idx, stack + arg_base, callee.nparams, tmp_results, callee.nresults);
                if (rc == ERR_EXCEPTION) {
                    if (handleThrow(inst, func, ctrls, @as(i32, @intCast(nctrl)) - 1, stack, &sp, &pc, &nctrl)) continue;
                    return rc;
                }
                if (rc != OK) return rc;
                if (m.nmems > 0) {
                    mem0_data = inst.mem_data.?[0];
                    mem0_len = inst.mem_len.?[0];
                }
                sp = arg_base;
                if (callee.nresults > 0) _ = c.memcpy(@ptrCast(stack + sp), @ptrCast(tmp_results), @as(usize, callee.nresults) * @sizeOf(V));
                sp += callee.nresults;
            },
            0x11 => {
                if (sp == 0 or @as(u32, @truncate(ins.b)) >= m.ntables or m.tables == null or @as(u32, @truncate(ins.a)) >= m.ntypes) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const elem_idx = if (m.tables.?[@truncate(ins.b)].is64) stack[sp].lo else stack[sp].lo & 0xffffffff;
                const table_idx: u32 = @truncate(ins.b);
                if (elem_idx >= instanceTableLen(inst, table_idx)) return setTrap(inst, TRAP_OOB, "undefined element: out of bounds table access");
                const ref = tableGet(inst, table_idx, elem_idx);
                if (ref.lo == 0xffffffffffffffff) return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                const callee_idx: u32 = funcRefIndexBits(ref.lo) orelse return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                if (callee_idx >= m.nfuncs) return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                if (ins.a > 0x7fffffff or m.funcs == null or m.types == null or m.funcs.?[callee_idx].type_idx > 0x7fffffff) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                if (!valSubtype(m, VT_FUNCREF, @intCast(m.funcs.?[callee_idx].type_idx), VT_FUNCREF, @intCast(ins.a))) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                const callee = m.types.?[@truncate(ins.a)];
                if (sp < callee.nparams) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const arg_base = sp - callee.nparams;
                if (@as(u64, arg_base) + callee.nresults > stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                var tmp_buf: [256]V = undefined;
                var tmp_heap: ?[*]V = null;
                defer if (tmp_heap) |hp| c.free(@ptrCast(hp));
                const tmp_results: [*]V = if (callee.nresults <= 256) &tmp_buf else blk: {
                    const hp = allocArray(V, callee.nresults) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                    tmp_heap = hp;
                    break :blk hp;
                };
                fuelRefund(inst, fuel_left);
                fuel_left = 0;
                const rc = callFunc(inst, callee_idx, stack + arg_base, callee.nparams, tmp_results, callee.nresults);
                if (rc == ERR_EXCEPTION) {
                    if (handleThrow(inst, func, ctrls, @as(i32, @intCast(nctrl)) - 1, stack, &sp, &pc, &nctrl)) continue;
                    return rc;
                }
                if (rc != OK) return rc;
                if (m.nmems > 0) {
                    mem0_data = inst.mem_data.?[0];
                    mem0_len = inst.mem_len.?[0];
                }
                sp = arg_base;
                if (callee.nresults > 0) _ = c.memcpy(@ptrCast(stack + sp), @ptrCast(tmp_results), @as(usize, callee.nresults) * @sizeOf(V));
                sp += callee.nresults;
            },
            0x14 => {
                if (sp == 0 or @as(u32, @truncate(ins.a)) >= m.ntypes) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const ref = stack[sp];
                if (ref.lo == 0xffffffffffffffff) return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                const callee_idx: u32 = funcRefIndexBits(ref.lo) orelse return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                if (callee_idx >= m.nfuncs) return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                if (ins.a > 0x7fffffff or m.funcs == null or m.types == null or m.funcs.?[callee_idx].type_idx > 0x7fffffff) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                if (!valSubtype(m, VT_FUNCREF, @intCast(m.funcs.?[callee_idx].type_idx), VT_FUNCREF, @intCast(ins.a))) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                const callee = m.types.?[@truncate(ins.a)];
                if (sp < callee.nparams) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const arg_base = sp - callee.nparams;
                if (@as(u64, arg_base) + callee.nresults > stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                var tmp_buf: [256]V = undefined;
                var tmp_heap: ?[*]V = null;
                defer if (tmp_heap) |hp| c.free(@ptrCast(hp));
                const tmp_results: [*]V = if (callee.nresults <= 256) &tmp_buf else blk: {
                    const hp = allocArray(V, callee.nresults) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                    tmp_heap = hp;
                    break :blk hp;
                };
                fuelRefund(inst, fuel_left);
                fuel_left = 0;
                const rc = callFunc(inst, callee_idx, stack + arg_base, callee.nparams, tmp_results, callee.nresults);
                if (rc == ERR_EXCEPTION) {
                    if (handleThrow(inst, func, ctrls, @as(i32, @intCast(nctrl)) - 1, stack, &sp, &pc, &nctrl)) continue;
                    return rc;
                }
                if (rc != OK) return rc;
                if (m.nmems > 0) {
                    mem0_data = inst.mem_data.?[0];
                    mem0_len = inst.mem_len.?[0];
                }
                sp = arg_base;
                if (callee.nresults > 0) _ = c.memcpy(@ptrCast(stack + sp), @ptrCast(tmp_results), @as(usize, callee.nresults) * @sizeOf(V));
                sp += callee.nresults;
            },
            0x15 => {
                if (sp == 0 or @as(u32, @truncate(ins.a)) >= m.ntypes) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const ref = stack[sp];
                if (ref.lo == 0xffffffffffffffff) return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                const callee_idx: u32 = funcRefIndexBits(ref.lo) orelse return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                if (callee_idx >= m.nfuncs) return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
                if (ins.a > 0x7fffffff or m.funcs == null or m.types == null or m.funcs.?[callee_idx].type_idx > 0x7fffffff) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                if (!valSubtype(m, VT_FUNCREF, @intCast(m.funcs.?[callee_idx].type_idx), VT_FUNCREF, @intCast(ins.a))) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                const callee = m.types.?[@truncate(ins.a)];
                if (sp < callee.nparams) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const arg_base = sp - callee.nparams;
                if (!ensureTailArgs(inst, callee.nparams)) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                if (callee.nparams > 0) _ = c.memcpy(@ptrCast(inst.tail_args.?), @ptrCast(stack + arg_base), @as(usize, callee.nparams) * @sizeOf(V));
                if (callee_idx > 0x7fffffff) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                inst.tail_func = @intCast(callee_idx);
                inst.tail_nargs = callee.nparams;
                return ERR_TAILCALL;
            },
            0x1a => {
                if (sp == 0) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
            },
            0x1b, 0x1c => {
                if (sp < 3) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const cond = stack[sp].lo & 0xffffffff;
                sp -= 1;
                const v2 = stack[sp];
                sp -= 1;
                const v1 = stack[sp];
                stack[sp] = if (cond != 0) v1 else v2;
                sp += 1;
            },
            0x20 => {
                const lx: u32 = @truncate(ins.a);
                if (lx >= func.nlocals) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                if (@as(u64, sp) >= stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                const lv = locals[lx];
                if (pc + 1 < func.ncode) {
                    const n1 = &code[pc];
                    const n2 = &code[pc + 1];
                    if (m.nmems > 0 and !mem0_64 and n1.op == 0x41 and n2.op == 0x6a and pc + 2 < func.ncode and code[pc + 2].op >= 0x28 and code[pc + 2].op <= 0x35 and instrE32(code[pc + 2]) == 0) {
                        const ld = &code[pc + 2];
                        const addr: u64 = @as(u32, @truncate(lv.lo)) +% @as(u32, @truncate(n1.a));
                        const bits = fusedLoad(mem0_data.?, mem0_len, addr, ld.op, ld.b) orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        if ((pc + 3 < func.ncode and (code[pc + 3].op == 0x21 or code[pc + 3].op == 0x22)) and fusedIdxOk(code[pc + 3], func.nlocals, m.nglobals)) {
                            locals[@as(u32, @truncate(code[pc + 3].a))] = .{ .lo = bits };
                            if ((code[pc + 3].op == 0x22) and fusedIdxOk(code[pc + 3], func.nlocals, m.nglobals)) {
                                stack[sp] = .{ .lo = bits };
                                sp += 1;
                            }
                            pc += 4; fuel_debt += 4;
                        } else {
                            stack[sp] = .{ .lo = bits };
                            sp += 1;
                            pc += 3; fuel_debt += 3;
                        }
                        continue;
                    }
                    if (m.nmems > 0 and !mem0_64 and n1.op >= 0x28 and n1.op <= 0x35 and instrE32(n1.*) == 0) {
                        const bits = fusedLoad(mem0_data.?, mem0_len, lv.lo & 0xffffffff, n1.op, n1.b) orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        if ((pc + 2 < func.ncode and ((code[pc + 1].op == 0x41 and isFusedBin32(code[pc + 2].op)) or (code[pc + 1].op == 0x42 and isFusedBin64(code[pc + 2].op)) or (code[pc + 1].op == 0x20 and (isFusedBin32(code[pc + 2].op) or isFusedBin64(code[pc + 2].op))))) and fusedIdxOk(code[pc + 1], func.nlocals, m.nglobals)) {
                            const bop = code[pc + 2].op;
                            const rv: u64 = if (code[pc + 1].op == 0x20) locals[@as(u32, @truncate(code[pc + 1].a))].lo else code[pc + 1].a;
                            const r: u64 = if (isFusedBin32(bop)) fusedBin32(bop, @truncate(bits), @truncate(rv)) else fusedBin64(bop, bits, rv);
                            if ((pc + 3 < func.ncode and (code[pc + 3].op == 0x21 or code[pc + 3].op == 0x22)) and fusedIdxOk(code[pc + 3], func.nlocals, m.nglobals)) {
                                locals[@as(u32, @truncate(code[pc + 3].a))] = .{ .lo = r };
                                if ((code[pc + 3].op == 0x22) and fusedIdxOk(code[pc + 3], func.nlocals, m.nglobals)) {
                                    stack[sp] = .{ .lo = r };
                                    sp += 1;
                                }
                                pc += 4; fuel_debt += 4;
                            } else {
                                stack[sp] = .{ .lo = r };
                                sp += 1;
                                pc += 3; fuel_debt += 3;
                            }
                            continue;
                        }
                        if ((pc + 1 < func.ncode and (code[pc + 1].op == 0x21 or code[pc + 1].op == 0x22)) and fusedIdxOk(code[pc + 1], func.nlocals, m.nglobals)) {
                            locals[@as(u32, @truncate(code[pc + 1].a))] = .{ .lo = bits };
                            if ((code[pc + 1].op == 0x22) and fusedIdxOk(code[pc + 1], func.nlocals, m.nglobals)) {
                                stack[sp] = .{ .lo = bits };
                                sp += 1;
                            }
                            pc += 2; fuel_debt += 2;
                        } else {
                            stack[sp] = .{ .lo = bits };
                            sp += 1;
                            pc += 1; fuel_debt += 1;
                        }
                        continue;
                    }
                    if ((m.nmems > 0 and !mem0_64 and n1.op == 0x20 and n2.op >= 0x36 and n2.op <= 0x3e and instrE32(n2.*) == 0) and fusedIdxOk(n1.*, func.nlocals, m.nglobals)) {
                        const val = locals[@as(u32, @truncate(n1.a))].lo;
                        if (!fusedStore(mem0_data.?, mem0_len, lv.lo & 0xffffffff, n2.op, n2.b, val)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        pc += 2; fuel_debt += 2;
                        continue;
                    }
                    if (m.nmems > 0 and !mem0_64 and (n1.op == 0x41 or n1.op == 0x42 or n1.op == 0x43 or n1.op == 0x44) and n2.op >= 0x36 and n2.op <= 0x3e and instrE32(n2.*) == 0) {
                        const val = if (n1.op == 0x41 or n1.op == 0x43) n1.a & 0xffffffff else n1.a;
                        if (!fusedStore(mem0_data.?, mem0_len, lv.lo & 0xffffffff, n2.op, n2.b, val)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        pc += 2; fuel_debt += 2;
                        continue;
                    }
                    if ((m.nmems > 0 and !mem0_64 and n1.op == 0x20 and (n2.op == 0x6a or n2.op == 0x6b) and pc + 2 < func.ncode and code[pc + 2].op >= 0x28 and code[pc + 2].op <= 0x35 and instrE32(code[pc + 2]) == 0) and fusedIdxOk(n1.*, func.nlocals, m.nglobals)) {
                        const ld = &code[pc + 2];
                        const rv: u32 = @truncate(locals[@as(u32, @truncate(n1.a))].lo);
                        const addr: u64 = if (n2.op == 0x6a) @as(u32, @truncate(lv.lo)) +% rv else @as(u32, @truncate(lv.lo)) -% rv;
                        const bits = fusedLoad(mem0_data.?, mem0_len, addr, ld.op, ld.b) orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        if ((pc + 3 < func.ncode and (code[pc + 3].op == 0x21 or code[pc + 3].op == 0x22)) and fusedIdxOk(code[pc + 3], func.nlocals, m.nglobals)) {
                            locals[@as(u32, @truncate(code[pc + 3].a))] = .{ .lo = bits };
                            if ((code[pc + 3].op == 0x22) and fusedIdxOk(code[pc + 3], func.nlocals, m.nglobals)) {
                                stack[sp] = .{ .lo = bits };
                                sp += 1;
                            }
                            pc += 4; fuel_debt += 4;
                        } else {
                            stack[sp] = .{ .lo = bits };
                            sp += 1;
                            pc += 3; fuel_debt += 3;
                        }
                        continue;
                    }
                    if ((m.nmems > 0 and !mem0_64 and n1.op == 0x20 and n2.op >= 0x36 and n2.op <= 0x3e and instrE32(n2.*) == 0) and fusedIdxOk(n1.*, func.nlocals, m.nglobals)) {
                        const val = locals[@as(u32, @truncate(n1.a))].lo;
                        if (!fusedStore(mem0_data.?, mem0_len, lv.lo & 0xffffffff, n2.op, n2.b, val)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        pc += 2; fuel_debt += 2;
                        continue;
                    }
                    if (n1.op == 0x0d) {
                        pc += 1; fuel_debt += 1;
                        if (lv.lo & 0xffffffff != 0) {
                            if (n1.a > 0xffffffff or @as(u32, @truncate(n1.a)) >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                            const depth: u32 = @truncate(n1.a);
                            const fr = ctrls[nctrl - 1 - depth];
                            if (!ctrlBranchOk(fr, if (fr.op == 0x03) fr.nparams else fr.arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                            const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                            var i: u32 = 0;
                            while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                            sp = fr.base + arity;
                            if (fr.op == 0x03) {
                                nctrl = nctrl - depth;
                                pc = fr.loop_pc + 1;
                                if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                            } else {
                                nctrl = nctrl - 1 - depth;
                                pc = fr.end_pc + 1;
                            }
                        }
                        continue;
                    }
                    if (n1.op == 0x41 and isFusedBin32(n2.op)) {
                        const r = fusedBin32(n2.op, @truncate(lv.lo), @truncate(n1.a));
                        if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), .{ .lo = r });
                            } else if (code[pc + 2].op != 0x1a) {
                                locals[@as(u32, @truncate(code[pc + 2].a))] = .{ .lo = r };
                            }
                            if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                stack[sp] = .{ .lo = r };
                                sp += 1;
                            }
                            pc += 3; fuel_debt += 3;
                        } else {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                        continue;
                    }
                    if (n1.op == 0x42 and isFusedBin64(n2.op)) {
                        const r = fusedBin64(n2.op, lv.lo, n1.a);
                        if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), .{ .lo = r });
                            } else if (code[pc + 2].op != 0x1a) {
                                locals[@as(u32, @truncate(code[pc + 2].a))] = .{ .lo = r };
                            }
                            if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                stack[sp] = .{ .lo = r };
                                sp += 1;
                            }
                            pc += 3; fuel_debt += 3;
                        } else {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                        continue;
                    }
                    if (n1.op == 0x44 and n2.op >= 0xa0 and n2.op <= 0xa6) {
                        const r = fusedF64(n2.op, lv, .{ .lo = n1.a });
                        if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                            } else if (code[pc + 2].op != 0x1a) {
                                locals[@as(u32, @truncate(code[pc + 2].a))] = r;
                            }
                            if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                stack[sp] = r;
                                sp += 1;
                            }
                            pc += 3; fuel_debt += 3;
                        } else {
                            stack[sp] = r;
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                        continue;
                    }

                    if (n1.op == 0x43 and n2.op >= 0x92 and n2.op <= 0x98) {
                        const r = fusedF32(n2.op, lv, .{ .lo = n1.a });
                        if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                            } else if (code[pc + 2].op != 0x1a) {
                                locals[@as(u32, @truncate(code[pc + 2].a))] = r;
                            }
                            if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                stack[sp] = r;
                                sp += 1;
                            }
                            pc += 3; fuel_debt += 3;
                        } else {
                            stack[sp] = r;
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                        continue;
                    }
                    if ((n1.op == 0x41 and n2.op >= 0x6d and n2.op <= 0x70 and @as(u32, @truncate(n1.a)) != 0) or (n1.op == 0x42 and n2.op >= 0x7f and n2.op <= 0x82 and n1.a != 0)) {
                        const r: u64 = if (n1.op == 0x41) blk: {
                            const au: u32 = @truncate(lv.lo);
                            const bu: u32 = @truncate(n1.a);
                            const ai: i32 = @bitCast(au);
                            const bi: i32 = @bitCast(bu);
                            break :blk switch (n2.op) {
                                0x6d => if (ai == -2147483648 and bi == -1) return setTrap(inst, TRAP_INT_OVERFLOW, trapMsg(TRAP_INT_OVERFLOW)) else @as(u32, @bitCast(@divTrunc(ai, bi))),
                                0x6e => au / bu,
                                0x6f => @as(u32, @bitCast(if (ai == -2147483648 and bi == -1) @as(i32, 0) else @rem(ai, bi))),
                                else => au % bu,
                            };
                        } else blk: {
                            const ai: i64 = @bitCast(lv.lo);
                            const bi: i64 = @bitCast(n1.a);
                            break :blk switch (n2.op) {
                                0x7f => if (ai == -9223372036854775808 and bi == -1) return setTrap(inst, TRAP_INT_OVERFLOW, trapMsg(TRAP_INT_OVERFLOW)) else @as(u64, @bitCast(@divTrunc(ai, bi))),
                                0x80 => lv.lo / n1.a,
                                0x81 => @as(u64, @bitCast(if (ai == -9223372036854775808 and bi == -1) @as(i64, 0) else @rem(ai, bi))),
                                else => lv.lo % n1.a,
                            };
                        };
                        if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), .{ .lo = r });
                            } else if (code[pc + 2].op != 0x1a) {
                                locals[@as(u32, @truncate(code[pc + 2].a))] = .{ .lo = r };
                            }
                            if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                stack[sp] = .{ .lo = r };
                                sp += 1;
                            }
                            pc += 3; fuel_debt += 3;
                        } else {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                        continue;
                    }
                    if ((n1.op == 0x23 and (isFusedBin32(n2.op) or isFusedBin64(n2.op) or isFusedDivRem(n2.op) or (n2.op >= 0x92 and n2.op <= 0x98) or (n2.op >= 0xa0 and n2.op <= 0xa6) or (n2.op >= 0x46 and n2.op <= 0x66))) and fusedIdxOk(n1.*, func.nlocals, m.nglobals)) {
                        const rv = instanceGlobalValue(inst, @as(u32, @truncate(n1.a)));
                        if (n2.op >= 0x46 and n2.op <= 0x66) {
                            const take = if (n2.op <= 0x4f) fusedCmp32(n2.op, @truncate(lv.lo), @truncate(rv.lo)) else if (n2.op <= 0x5a) fusedCmp64(n2.op, lv.lo, rv.lo) else if (n2.op <= 0x60) switch (n2.op) {
                                0x5b => f32Of(lv) == f32Of(rv),
                                0x5c => f32Of(lv) != f32Of(rv),
                                0x5d => f32Of(lv) < f32Of(rv),
                                0x5e => f32Of(lv) > f32Of(rv),
                                0x5f => f32Of(lv) <= f32Of(rv),
                                else => f32Of(lv) >= f32Of(rv),
                            } else switch (n2.op) {
                                0x61 => f64Of(lv) == f64Of(rv),
                                0x62 => f64Of(lv) != f64Of(rv),
                                0x63 => f64Of(lv) < f64Of(rv),
                                0x64 => f64Of(lv) > f64Of(rv),
                                0x65 => f64Of(lv) <= f64Of(rv),
                                else => f64Of(lv) >= f64Of(rv),
                            };
                            if (pc + 2 < func.ncode and code[pc + 2].op == 0x0d) {
                                pc += 3; fuel_debt += 3;
                                if (take) {
                                    const depth: u32 = @truncate(code[pc - 1].a);
                                    if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                    const fr = ctrls[nctrl - 1 - depth];
                                    const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                                    if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                    var i: u32 = 0;
                                    while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                                    sp = fr.base + arity;
                                    if (fr.op == 0x03) {
                                        nctrl = nctrl - depth;
                                        pc = fr.loop_pc + 1;
                                        if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                                    } else {
                                        nctrl = nctrl - 1 - depth;
                                        pc = fr.end_pc + 1;
                                    }
                                }
                            } else {
                                stack[sp] = .{ .lo = if (take) 1 else 0 };
                                sp += 1;
                                pc += 2; fuel_debt += 2;
                            }
                            continue;
                        }
                        const r: V = if (isFusedBin32(n2.op))
                            .{ .lo = fusedBin32(n2.op, @truncate(lv.lo), @truncate(rv.lo)) }
                        else if (isFusedBin64(n2.op))
                            .{ .lo = fusedBin64(n2.op, lv.lo, rv.lo) }
                        else if (isFusedDivRem(n2.op))
                            .{ .lo = fusedDivRem(n2.op, lv.lo, rv.lo) orelse return setTrap(inst, fusedDivRemTrap(n2.op, rv.lo), trapMsg(fusedDivRemTrap(n2.op, rv.lo))) }
                        else if (n2.op >= 0x92 and n2.op <= 0x98)
                            fusedF32(n2.op, lv, rv)
                        else
                            fusedF64(n2.op, lv, rv);
                        if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                            } else if (code[pc + 2].op != 0x1a) {
                                locals[@as(u32, @truncate(code[pc + 2].a))] = r;
                            }
                            if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                stack[sp] = r;
                                sp += 1;
                            }
                            pc += 3; fuel_debt += 3;
                        } else if ((pc + 2 < func.ncode and code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                            pc += 3; fuel_debt += 3;
                        } else {
                            stack[sp] = r;
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                        continue;
                    }
                    if ((n1.op == 0x41 and n2.op >= 0x46 and n2.op <= 0x4f) or (n1.op == 0x42 and n2.op >= 0x51 and n2.op <= 0x5a)) {
                        const take = if (n2.op <= 0x4f) fusedCmp32(n2.op, @truncate(lv.lo), @truncate(n1.a)) else fusedCmp64(n2.op, lv.lo, n1.a);
                        if (pc + 2 < func.ncode and code[pc + 2].op == 0x0d) {
                            pc += 3; fuel_debt += 3;
                            if (take) {
                                const depth: u32 = @truncate(code[pc - 1].a);
                                if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                const fr = ctrls[nctrl - 1 - depth];
                                const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                                if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                var i: u32 = 0;
                                while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                                sp = fr.base + arity;
                                if (fr.op == 0x03) {
                                    nctrl = nctrl - depth;
                                    pc = fr.loop_pc + 1;
                                    if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                                } else {
                                    nctrl = nctrl - 1 - depth;
                                    pc = fr.end_pc + 1;
                                }
                            }
                        } else {
                            stack[sp] = .{ .lo = if (take) 1 else 0 };
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                        continue;
                    }
                    if ((n1.op == 0x20 and ((n2.op >= 0x46 and n2.op <= 0x4f) or (n2.op >= 0x51 and n2.op <= 0x5a))) and fusedIdxOk(n1.*, func.nlocals, m.nglobals)) {
                        const rv = locals[@as(u32, @truncate(n1.a))];
                        const take = if (n2.op <= 0x4f) fusedCmp32(n2.op, @truncate(lv.lo), @truncate(rv.lo)) else fusedCmp64(n2.op, lv.lo, rv.lo);
                        if (pc + 2 < func.ncode and code[pc + 2].op == 0x0d) {
                            pc += 3; fuel_debt += 3;
                            if (take) {
                                const depth: u32 = @truncate(code[pc - 1].a);
                                if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                const fr = ctrls[nctrl - 1 - depth];
                                const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                                if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                var i: u32 = 0;
                                while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                                sp = fr.base + arity;
                                if (fr.op == 0x03) {
                                    nctrl = nctrl - depth;
                                    pc = fr.loop_pc + 1;
                                    if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                                } else {
                                    nctrl = nctrl - 1 - depth;
                                    pc = fr.end_pc + 1;
                                }
                            }
                        } else {
                            stack[sp] = .{ .lo = if (take) 1 else 0 };
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                        continue;
                    }
                    if ((n1.op == 0x20 and (isFusedBin32(n2.op) or isFusedBin64(n2.op) or isFusedDivRem(n2.op) or (n2.op >= 0x92 and n2.op <= 0x98) or (n2.op >= 0xa0 and n2.op <= 0xa6))) and fusedIdxOk(n1.*, func.nlocals, m.nglobals)) {
                        const rv = locals[@as(u32, @truncate(n1.a))];
                        const r: V = if (isFusedBin32(n2.op))
                            .{ .lo = fusedBin32(n2.op, @truncate(lv.lo), @truncate(rv.lo)) }
                        else if (isFusedBin64(n2.op))
                            .{ .lo = fusedBin64(n2.op, lv.lo, rv.lo) }
                        else if (isFusedDivRem(n2.op))
                            .{ .lo = fusedDivRem(n2.op, lv.lo, rv.lo) orelse return setTrap(inst, fusedDivRemTrap(n2.op, rv.lo), trapMsg(fusedDivRemTrap(n2.op, rv.lo))) }
                        else if (n2.op >= 0x92 and n2.op <= 0x98)
                            fusedF32(n2.op, lv, rv)
                        else
                            fusedF64(n2.op, lv, rv);
                        if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                            } else if (code[pc + 2].op != 0x1a) {
                                locals[@as(u32, @truncate(code[pc + 2].a))] = r;
                            }
                            if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                stack[sp] = r;
                                sp += 1;
                            }
                            pc += 3; fuel_debt += 3;
                        } else {
                            stack[sp] = r;
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                        continue;
                    }
                    if (((n1.op == 0x20 and n2.op >= 0x5b and n2.op <= 0x66) or (n1.op == 0x43 and n2.op >= 0x5b and n2.op <= 0x60) or (n1.op == 0x44 and n2.op >= 0x61 and n2.op <= 0x66)) and fusedIdxOk(n1.*, func.nlocals, m.nglobals)) {
                        const rv: V = if (n1.op == 0x20) locals[@as(u32, @truncate(n1.a))] else .{ .lo = n1.a };
                        const take = if (n2.op <= 0x60) switch (n2.op) {
                            0x5b => f32Of(lv) == f32Of(rv),
                            0x5c => f32Of(lv) != f32Of(rv),
                            0x5d => f32Of(lv) < f32Of(rv),
                            0x5e => f32Of(lv) > f32Of(rv),
                            0x5f => f32Of(lv) <= f32Of(rv),
                            else => f32Of(lv) >= f32Of(rv),
                        } else switch (n2.op) {
                            0x61 => f64Of(lv) == f64Of(rv),
                            0x62 => f64Of(lv) != f64Of(rv),
                            0x63 => f64Of(lv) < f64Of(rv),
                            0x64 => f64Of(lv) > f64Of(rv),
                            0x65 => f64Of(lv) <= f64Of(rv),
                            else => f64Of(lv) >= f64Of(rv),
                        };
                        if (pc + 2 < func.ncode and code[pc + 2].op == 0x0d) {
                            pc += 3; fuel_debt += 3;
                            if (take) {
                                const depth: u32 = @truncate(code[pc - 1].a);
                                if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                const fr = ctrls[nctrl - 1 - depth];
                                const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                                if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                var i: u32 = 0;
                                while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                                sp = fr.base + arity;
                                if (fr.op == 0x03) {
                                    nctrl = nctrl - depth;
                                    pc = fr.loop_pc + 1;
                                    if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                                } else {
                                    nctrl = nctrl - 1 - depth;
                                    pc = fr.end_pc + 1;
                                }
                            }
                        } else {
                            stack[sp] = .{ .lo = if (take) 1 else 0 };
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                        continue;
                    }
                    if (n1.op == 0xd1) {
                        const take = lv.lo == 0xffffffffffffffff;
                        if (pc + 1 < func.ncode and code[pc + 1].op == 0x0d) {
                            pc += 2; fuel_debt += 2;
                            if (take) {
                                const depth: u32 = @truncate(code[pc - 1].a);
                                if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                const fr = ctrls[nctrl - 1 - depth];
                                const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                                if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                var i: u32 = 0;
                                while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                                sp = fr.base + arity;
                                if (fr.op == 0x03) {
                                    nctrl = nctrl - depth;
                                    pc = fr.loop_pc + 1;
                                    if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                                } else {
                                    nctrl = nctrl - 1 - depth;
                                    pc = fr.end_pc + 1;
                                }
                            }
                        } else {
                            stack[sp] = .{ .lo = if (take) 1 else 0 };
                            sp += 1;
                            pc += 1; fuel_debt += 1;
                        }
                        continue;
                    }
                    if ((n1.op == 0x24) and fusedIdxOk(n1.*, func.nlocals, m.nglobals)) {
                        instanceGlobalSetValue(inst, @as(u32, @truncate(n1.a)), lv);
                        pc += 1; fuel_debt += 1;
                        continue;
                    }
                    if (n1.op == 0xa7 or n1.op == 0xac or n1.op == 0xad or (n1.op >= 0xc0 and n1.op <= 0xc4)) {
                        const r: u64 = switch (n1.op) {
                            0xa7, 0xad => lv.lo & 0xffffffff,
                            0xac, 0xc4 => @bitCast(@as(i64, @as(i32, @bitCast(@as(u32, @truncate(lv.lo)))))),
                            0xc0 => @as(u32, @bitCast(@as(i32, @as(i8, @bitCast(@as(u8, @truncate(lv.lo))))))),
                            0xc1 => @as(u32, @bitCast(@as(i32, @as(i16, @bitCast(@as(u16, @truncate(lv.lo))))))),
                            0xc2 => @bitCast(@as(i64, @as(i8, @bitCast(@as(u8, @truncate(lv.lo)))))),
                            else => @bitCast(@as(i64, @as(i16, @bitCast(@as(u16, @truncate(lv.lo)))))),
                        };
                        if ((n2.op == 0x21 or n2.op == 0x22) and fusedIdxOk(n2.*, func.nlocals, m.nglobals)) {
                            locals[@as(u32, @truncate(n2.a))] = .{ .lo = r };
                            if ((n2.op == 0x22) and fusedIdxOk(n2.*, func.nlocals, m.nglobals)) {
                                stack[sp] = .{ .lo = r };
                                sp += 1;
                            }
                            pc += 2; fuel_debt += 2;
                        } else {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                            pc += 1; fuel_debt += 1;
                        }
                        continue;
                    }
                    if ((n1.op >= 0x67 and n1.op <= 0x69) or (n1.op >= 0x79 and n1.op <= 0x7b) or (n1.op >= 0x8b and n1.op <= 0x91) or (n1.op >= 0x99 and n1.op <= 0x9f)) {
                        const r: u64 = switch (n1.op) {
                            0x67 => @clz(@as(u32, @truncate(lv.lo))),
                            0x68 => @ctz(@as(u32, @truncate(lv.lo))),
                            0x69 => @popCount(@as(u32, @truncate(lv.lo))),
                            0x79 => @clz(lv.lo),
                            0x7a => @ctz(lv.lo),
                            0x7b => @popCount(lv.lo),
                            0x8b => lv.lo & 0x7fffffff,
                            0x8c => (lv.lo ^ 0x80000000) & 0xffffffff,
                            0x8d => @as(u32, @bitCast(@ceil(f32Of(lv)))),
                            0x8e => @as(u32, @bitCast(@floor(f32Of(lv)))),
                            0x8f => @as(u32, @bitCast(@trunc(f32Of(lv)))),
                            0x90 => @as(u32, @bitCast(nearestEven(f32, f32Of(lv)))),
                            0x91 => @as(u32, @bitCast(@sqrt(f32Of(lv)))),
                            0x99 => lv.lo & 0x7fffffffffffffff,
                            0x9a => lv.lo ^ 0x8000000000000000,
                            0x9b => @bitCast(@ceil(f64Of(lv))),
                            0x9c => @bitCast(@floor(f64Of(lv))),
                            0x9d => @bitCast(@trunc(f64Of(lv))),
                            0x9e => @bitCast(nearestEven(f64, f64Of(lv))),
                            else => @bitCast(@sqrt(f64Of(lv))),
                        };
                        if ((n2.op == 0x21 or n2.op == 0x22) and fusedIdxOk(n2.*, func.nlocals, m.nglobals)) {
                            locals[@as(u32, @truncate(n2.a))] = .{ .lo = r };
                            if ((n2.op == 0x22) and fusedIdxOk(n2.*, func.nlocals, m.nglobals)) {
                                stack[sp] = .{ .lo = r };
                                sp += 1;
                            }
                            pc += 2; fuel_debt += 2;
                        } else {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                            pc += 1; fuel_debt += 1;
                        }
                        continue;
                    }
                    if (n1.op == 0x45 or n1.op == 0x50) {
                        const take = if (n1.op == 0x45) lv.lo & 0xffffffff == 0 else lv.lo == 0;
                        if (pc + 1 < func.ncode and code[pc + 1].op == 0x0d) {
                            pc += 2; fuel_debt += 2;
                            if (take) {
                                const depth: u32 = @truncate(code[pc - 1].a);
                                if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                const fr = ctrls[nctrl - 1 - depth];
                                const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                                if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                var i: u32 = 0;
                                while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                                sp = fr.base + arity;
                                if (fr.op == 0x03) {
                                    nctrl = nctrl - depth;
                                    pc = fr.loop_pc + 1;
                                    if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                                } else {
                                    nctrl = nctrl - 1 - depth;
                                    pc = fr.end_pc + 1;
                                }
                            }
                        } else {
                            stack[sp] = .{ .lo = if (take) 1 else 0 };
                            sp += 1;
                            pc += 1; fuel_debt += 1;
                        }
                        continue;
                    }
                    if ((n1.op == 0x21) and fusedIdxOk(n1.*, func.nlocals, m.nglobals)) {
                        locals[@as(u32, @truncate(n1.a))] = lv;
                        pc += 1; fuel_debt += 1;
                        continue;
                    }
                    if (n1.op == 0x1a) {
                        pc += 1; fuel_debt += 1;
                        continue;
                    }
                    if (m.nmems > 0 and !mem0_64 and n1.op == 0x41 and n2.op == 0x74 and pc + 2 < func.ncode and code[pc + 2].op >= 0x28 and code[pc + 2].op <= 0x2b and instrE32(code[pc + 2]) == 0) {
                        const ld = &code[pc + 2];
                        const addr: u64 = @as(u64, @as(u32, @truncate(lv.lo)) << @intCast(@as(u32, @truncate(n1.a)) & 31));
                        const eff = addr +% ld.b;
                        const size: u64 = if (ld.op == 0x29 or ld.op == 0x2b) 8 else 4;
                        if (eff < addr or size > mem0_len or eff > mem0_len - size) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        const p = mem0_data.? + @as(usize, @intCast(eff));
                        var bits: u64 = if (size == 8) @as(*align(1) const u64, @ptrCast(p)).* else @as(*align(1) const u32, @ptrCast(p)).*;
                        if (builtin.cpu.arch.endian() == .big) bits = @byteSwap(bits) >> @intCast(64 - size * 8);
                        if (size == 4) bits &= 0xffffffff;
                        stack[sp] = .{ .lo = bits };
                        sp += 1;
                        pc += 3; fuel_debt += 3;
                        continue;
                    }
                    if (sp >= 1 and (isFusedBin32(n1.op) and (n2.op == 0x21 or n2.op == 0x22)) and fusedIdxOk(n2.*, func.nlocals, m.nglobals)) {
                        const r = fusedBin32(n1.op, @truncate(stack[sp - 1].lo), @truncate(lv.lo));
                        sp -= 1;
                        locals[@as(u32, @truncate(n2.a))] = .{ .lo = r };
                        if ((n2.op == 0x22) and fusedIdxOk(n2.*, func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                        }
                        pc += 2; fuel_debt += 2;
                        continue;
                    }
                    if (sp >= 1 and (isFusedBin64(n1.op) and (n2.op == 0x21 or n2.op == 0x22)) and fusedIdxOk(n2.*, func.nlocals, m.nglobals)) {
                        const r = fusedBin64(n1.op, stack[sp - 1].lo, lv.lo);
                        sp -= 1;
                        locals[@as(u32, @truncate(n2.a))] = .{ .lo = r };
                        if ((n2.op == 0x22) and fusedIdxOk(n2.*, func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                        }
                        pc += 2; fuel_debt += 2;
                        continue;
                    }
                }
                stack[sp] = lv;
                sp += 1;
            },
            0x21 => {
                if (sp == 0 or @as(u32, @truncate(ins.a)) >= func.nlocals) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                locals[@truncate(ins.a)] = stack[sp];
                if ((pc < func.ncode and code[pc].op == 0x20) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    stack[sp] = locals[@as(u32, @truncate(code[pc].a))];
                    sp += 1;
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and code[pc].op == 0x23) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    stack[sp] = instanceGlobalValue(inst, @as(u32, @truncate(code[pc].a)));
                    sp += 1;
                    pc += 1; fuel_debt += 1;
                }
            },
            0x22 => {
                if (sp == 0 or @as(u32, @truncate(ins.a)) >= func.nlocals) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                locals[@truncate(ins.a)] = stack[sp - 1];
                if ((pc < func.ncode and code[pc].op == 0x20) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    stack[sp] = locals[@as(u32, @truncate(code[pc].a))];
                    sp += 1;
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and code[pc].op == 0x23) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    stack[sp] = instanceGlobalValue(inst, @as(u32, @truncate(code[pc].a)));
                    sp += 1;
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x0d) {
                    const take = stack[sp - 1].lo & 0xffffffff != 0;
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                    if (take) {
                        const depth: u32 = @truncate(code[pc - 1].a);
                        if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        const fr = ctrls[nctrl - 1 - depth];
                        const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                        if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        var i: u32 = 0;
                        while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                        sp = fr.base + arity;
                        if (fr.op == 0x03) {
                            nctrl = nctrl - depth;
                            pc = fr.loop_pc + 1;
                            if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                        } else {
                            nctrl = nctrl - 1 - depth;
                            pc = fr.end_pc + 1;
                        }
                    }
                }
            },
            0x23 => {
                if (@as(u32, @truncate(ins.a)) >= m.nglobals) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                if (@as(u64, sp) >= stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
                const gv = instanceGlobalValue(inst, @as(u32, @truncate(ins.a)));
                if (m.nmems > 0 and !mem0_64 and pc + 2 < func.ncode and code[pc].op == 0x41 and code[pc + 1].op == 0x6a and code[pc + 2].op >= 0x28 and code[pc + 2].op <= 0x35 and instrE32(code[pc + 2]) == 0) {
                    const ld = &code[pc + 2];
                    const addr: u64 = @as(u32, @truncate(gv.lo)) +% @as(u32, @truncate(code[pc].a));
                    const bits = fusedLoad(mem0_data.?, mem0_len, addr, ld.op, ld.b) orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    if ((pc + 3 < func.ncode and (code[pc + 3].op == 0x21 or code[pc + 3].op == 0x22)) and fusedIdxOk(code[pc + 3], func.nlocals, m.nglobals)) {
                        locals[@as(u32, @truncate(code[pc + 3].a))] = .{ .lo = bits };
                        if ((code[pc + 3].op == 0x22) and fusedIdxOk(code[pc + 3], func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = bits };
                            sp += 1;
                        }
                        pc += 4; fuel_debt += 4;
                    } else {
                        stack[sp] = .{ .lo = bits };
                        sp += 1;
                        pc += 3; fuel_debt += 3;
                    }
                } else if (m.nmems > 0 and !mem0_64 and pc < func.ncode and code[pc].op >= 0x28 and code[pc].op <= 0x35 and instrE32(code[pc]) == 0) {
                    const bits = fusedLoad(mem0_data.?, mem0_len, gv.lo & 0xffffffff, code[pc].op, code[pc].b) orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    if ((pc + 1 < func.ncode and (code[pc + 1].op == 0x21 or code[pc + 1].op == 0x22)) and fusedIdxOk(code[pc + 1], func.nlocals, m.nglobals)) {
                        locals[@as(u32, @truncate(code[pc + 1].a))] = .{ .lo = bits };
                        if ((code[pc + 1].op == 0x22) and fusedIdxOk(code[pc + 1], func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = bits };
                            sp += 1;
                        }
                        pc += 2; fuel_debt += 2;
                    } else {
                        stack[sp] = .{ .lo = bits };
                        sp += 1;
                        pc += 1; fuel_debt += 1;
                    }
                } else if ((m.nmems > 0 and !mem0_64 and pc + 1 < func.ncode and (code[pc].op == 0x20 or code[pc].op == 0x23 or code[pc].op == 0x41 or code[pc].op == 0x42 or code[pc].op == 0x43 or code[pc].op == 0x44) and code[pc + 1].op >= 0x36 and code[pc + 1].op <= 0x3e and instrE32(code[pc + 1]) == 0) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    const val: u64 = if (code[pc].op == 0x20) locals[@as(u32, @truncate(code[pc].a))].lo else if (code[pc].op == 0x23) instanceGlobalValue(inst, @as(u32, @truncate(code[pc].a))).lo else if (code[pc].op == 0x41 or code[pc].op == 0x43) code[pc].a & 0xffffffff else code[pc].a;
                    if (!fusedStore(mem0_data.?, mem0_len, gv.lo & 0xffffffff, code[pc + 1].op, code[pc + 1].b, val)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                    pc += 2; fuel_debt += 2;
                } else if (pc + 1 < func.ncode and ((code[pc].op == 0x41 and isFusedBin32(code[pc + 1].op)) or (code[pc].op == 0x42 and isFusedBin64(code[pc + 1].op)))) {
                    const r: u64 = if (code[pc].op == 0x41) fusedBin32(code[pc + 1].op, @truncate(gv.lo), @truncate(code[pc].a)) else fusedBin64(code[pc + 1].op, gv.lo, code[pc].a);
                    if ((pc + 2 < func.ncode and code[pc + 2].op == 0x24 and code[pc + 2].a == ins.a) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        instanceGlobalSetValue(inst, @as(u32, @truncate(ins.a)), .{ .lo = r });
                        pc += 3; fuel_debt += 3;
                    } else if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), .{ .lo = r });
                        } else if (code[pc + 2].op != 0x1a) {
                            locals[@as(u32, @truncate(code[pc + 2].a))] = .{ .lo = r };
                        }
                        if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                        }
                        pc += 3; fuel_debt += 3;
                    } else {
                        stack[sp] = .{ .lo = r };
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else if ((pc + 1 < func.ncode and (code[pc].op == 0x20 or code[pc].op == 0x23) and (isFusedBin32(code[pc + 1].op) or isFusedBin64(code[pc + 1].op) or isFusedDivRem(code[pc + 1].op) or (code[pc + 1].op >= 0x92 and code[pc + 1].op <= 0x98) or (code[pc + 1].op >= 0xa0 and code[pc + 1].op <= 0xa6) or (code[pc + 1].op >= 0x46 and code[pc + 1].op <= 0x66))) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    const rv = if (code[pc].op == 0x23) instanceGlobalValue(inst, @as(u32, @truncate(code[pc].a))) else locals[@as(u32, @truncate(code[pc].a))];
                    const bop = code[pc + 1].op;
                    if (bop >= 0x46 and bop <= 0x66) {
                        const take = if (bop <= 0x4f) fusedCmp32(bop, @truncate(gv.lo), @truncate(rv.lo)) else if (bop <= 0x5a) fusedCmp64(bop, gv.lo, rv.lo) else if (bop <= 0x60) switch (bop) {
                            0x5b => f32Of(gv) == f32Of(rv),
                            0x5c => f32Of(gv) != f32Of(rv),
                            0x5d => f32Of(gv) < f32Of(rv),
                            0x5e => f32Of(gv) > f32Of(rv),
                            0x5f => f32Of(gv) <= f32Of(rv),
                            else => f32Of(gv) >= f32Of(rv),
                        } else switch (bop) {
                            0x61 => f64Of(gv) == f64Of(rv),
                            0x62 => f64Of(gv) != f64Of(rv),
                            0x63 => f64Of(gv) < f64Of(rv),
                            0x64 => f64Of(gv) > f64Of(rv),
                            0x65 => f64Of(gv) <= f64Of(rv),
                            else => f64Of(gv) >= f64Of(rv),
                        };
                        if (pc + 2 < func.ncode and code[pc + 2].op == 0x0d) {
                            pc += 3; fuel_debt += 3;
                            if (take) {
                                const depth: u32 = @truncate(code[pc - 1].a);
                                if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                const fr = ctrls[nctrl - 1 - depth];
                                const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                                if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                                var i: u32 = 0;
                                while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                                sp = fr.base + arity;
                                if (fr.op == 0x03) {
                                    nctrl = nctrl - depth;
                                    pc = fr.loop_pc + 1;
                                    if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                                } else {
                                    nctrl = nctrl - 1 - depth;
                                    pc = fr.end_pc + 1;
                                }
                            }
                        } else {
                            stack[sp] = .{ .lo = if (take) 1 else 0 };
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                    } else {
                        const r: V = if (isFusedBin32(bop))
                            .{ .lo = fusedBin32(bop, @truncate(gv.lo), @truncate(rv.lo)) }
                        else if (isFusedBin64(bop))
                            .{ .lo = fusedBin64(bop, gv.lo, rv.lo) }
                        else if (isFusedDivRem(bop))
                            .{ .lo = fusedDivRem(bop, gv.lo, rv.lo) orelse return setTrap(inst, fusedDivRemTrap(bop, rv.lo), trapMsg(fusedDivRemTrap(bop, rv.lo))) }
                        else if (bop >= 0x92 and bop <= 0x98)
                            fusedF32(bop, gv, rv)
                        else
                            fusedF64(bop, gv, rv);
                        if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                            } else if (code[pc + 2].op != 0x1a) {
                                locals[@as(u32, @truncate(code[pc + 2].a))] = r;
                            }
                            if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                                stack[sp] = r;
                                sp += 1;
                            }
                            pc += 3; fuel_debt += 3;
                        } else if ((pc + 2 < func.ncode and code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                            pc += 3; fuel_debt += 3;
                        } else {
                            stack[sp] = r;
                            sp += 1;
                            pc += 2; fuel_debt += 2;
                        }
                    }
                } else if (pc < func.ncode and (code[pc].op == 0x45 or code[pc].op == 0x50 or code[pc].op == 0x0d)) {
                    const take = if (code[pc].op == 0x45) gv.lo & 0xffffffff == 0 else if (code[pc].op == 0x50) gv.lo == 0 else gv.lo & 0xffffffff != 0;
                    if (code[pc].op != 0x0d and !(pc + 1 < func.ncode and code[pc + 1].op == 0x0d)) {
                        stack[sp] = .{ .lo = if (take) 1 else 0 };
                        sp += 1;
                        pc += 1; fuel_debt += 1;
                    } else {
                        { const fused_skip: u32 = if (code[pc].op == 0x0d) 1 else 2; pc += fused_skip; fuel_debt += fused_skip; }
                        if (take) {
                            const depth: u32 = @truncate(code[pc - 1].a);
                            if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                            const fr = ctrls[nctrl - 1 - depth];
                            const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                            if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                            var i: u32 = 0;
                            while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                            sp = fr.base + arity;
                            if (fr.op == 0x03) {
                                nctrl = nctrl - depth;
                                pc = fr.loop_pc + 1;
                                if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                            } else {
                                nctrl = nctrl - 1 - depth;
                                pc = fr.end_pc + 1;
                            }
                        }
                    }
                } else if (pc + 1 < func.ncode and ((code[pc].op == 0x41 and code[pc + 1].op >= 0x46 and code[pc + 1].op <= 0x4f) or (code[pc].op == 0x42 and code[pc + 1].op >= 0x51 and code[pc + 1].op <= 0x5a) or (code[pc].op == 0x43 and code[pc + 1].op >= 0x5b and code[pc + 1].op <= 0x60) or (code[pc].op == 0x44 and code[pc + 1].op >= 0x61 and code[pc + 1].op <= 0x66))) {
                    const bop = code[pc + 1].op;
                    const rv = V{ .lo = code[pc].a };
                    const take = if (bop <= 0x4f) fusedCmp32(bop, @truncate(gv.lo), @truncate(rv.lo)) else if (bop <= 0x5a) fusedCmp64(bop, gv.lo, rv.lo) else if (bop <= 0x60) switch (bop) {
                        0x5b => f32Of(gv) == f32Of(rv),
                        0x5c => f32Of(gv) != f32Of(rv),
                        0x5d => f32Of(gv) < f32Of(rv),
                        0x5e => f32Of(gv) > f32Of(rv),
                        0x5f => f32Of(gv) <= f32Of(rv),
                        else => f32Of(gv) >= f32Of(rv),
                    } else switch (bop) {
                        0x61 => f64Of(gv) == f64Of(rv),
                        0x62 => f64Of(gv) != f64Of(rv),
                        0x63 => f64Of(gv) < f64Of(rv),
                        0x64 => f64Of(gv) > f64Of(rv),
                        0x65 => f64Of(gv) <= f64Of(rv),
                        else => f64Of(gv) >= f64Of(rv),
                    };
                    if (pc + 2 < func.ncode and code[pc + 2].op == 0x0d) {
                        pc += 3; fuel_debt += 3;
                        if (take) {
                            const depth: u32 = @truncate(code[pc - 1].a);
                            if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                            const fr = ctrls[nctrl - 1 - depth];
                            const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                            if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                            var i: u32 = 0;
                            while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                            sp = fr.base + arity;
                            if (fr.op == 0x03) {
                                nctrl = nctrl - depth;
                                pc = fr.loop_pc + 1;
                                if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                            } else {
                                nctrl = nctrl - 1 - depth;
                                pc = fr.end_pc + 1;
                            }
                        }
                    } else {
                        stack[sp] = .{ .lo = if (take) 1 else 0 };
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else if (pc < func.ncode and (code[pc].op == 0xa7 or code[pc].op == 0xac or code[pc].op == 0xad or (code[pc].op >= 0xc0 and code[pc].op <= 0xc4) or (code[pc].op >= 0x67 and code[pc].op <= 0x69) or (code[pc].op >= 0x79 and code[pc].op <= 0x7b) or (code[pc].op >= 0x8b and code[pc].op <= 0x91) or (code[pc].op >= 0x99 and code[pc].op <= 0x9f))) {
                    const uop = code[pc].op;
                    const r: u64 = switch (uop) {
                        0xa7, 0xad => gv.lo & 0xffffffff,
                        0xac, 0xc4 => @bitCast(@as(i64, @as(i32, @bitCast(@as(u32, @truncate(gv.lo)))))),
                        0xc0 => @as(u32, @bitCast(@as(i32, @as(i8, @bitCast(@as(u8, @truncate(gv.lo))))))),
                        0xc1 => @as(u32, @bitCast(@as(i32, @as(i16, @bitCast(@as(u16, @truncate(gv.lo))))))),
                        0xc2 => @bitCast(@as(i64, @as(i8, @bitCast(@as(u8, @truncate(gv.lo)))))),
                        0xc3 => @bitCast(@as(i64, @as(i16, @bitCast(@as(u16, @truncate(gv.lo)))))),
                        0x67 => @clz(@as(u32, @truncate(gv.lo))),
                        0x68 => @ctz(@as(u32, @truncate(gv.lo))),
                        0x69 => @popCount(@as(u32, @truncate(gv.lo))),
                        0x79 => @clz(gv.lo),
                        0x7a => @ctz(gv.lo),
                        0x7b => @popCount(gv.lo),
                        0x8b => gv.lo & 0x7fffffff,
                        0x8c => (gv.lo ^ 0x80000000) & 0xffffffff,
                        0x8d => @as(u32, @bitCast(@ceil(f32Of(gv)))),
                        0x8e => @as(u32, @bitCast(@floor(f32Of(gv)))),
                        0x8f => @as(u32, @bitCast(@trunc(f32Of(gv)))),
                        0x90 => @as(u32, @bitCast(nearestEven(f32, f32Of(gv)))),
                        0x91 => @as(u32, @bitCast(@sqrt(f32Of(gv)))),
                        0x99 => gv.lo & 0x7fffffffffffffff,
                        0x9a => gv.lo ^ 0x8000000000000000,
                        0x9b => @bitCast(@ceil(f64Of(gv))),
                        0x9c => @bitCast(@floor(f64Of(gv))),
                        0x9d => @bitCast(@trunc(f64Of(gv))),
                        0x9e => @bitCast(nearestEven(f64, f64Of(gv))),
                        else => @bitCast(@sqrt(f64Of(gv))),
                    };
                    if ((pc + 1 < func.ncode and (code[pc + 1].op == 0x21 or code[pc + 1].op == 0x22)) and fusedIdxOk(code[pc + 1], func.nlocals, m.nglobals)) {
                        locals[@as(u32, @truncate(code[pc + 1].a))] = .{ .lo = r };
                        if ((code[pc + 1].op == 0x22) and fusedIdxOk(code[pc + 1], func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                        }
                        pc += 2; fuel_debt += 2;
                    } else {
                        stack[sp] = .{ .lo = r };
                        sp += 1;
                        pc += 1; fuel_debt += 1;
                    }
                } else if ((pc < func.ncode and (code[pc].op == 0x21 or code[pc].op == 0x22)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    locals[@as(u32, @truncate(code[pc].a))] = gv;
                    if ((code[pc].op == 0x22) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                        stack[sp] = gv;
                        sp += 1;
                    }
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    pc += 1; fuel_debt += 1;
                } else {
                    stack[sp] = gv;
                    sp += 1;
                }
            },
            0x24 => {
                if (sp == 0 or @as(u32, @truncate(ins.a)) >= m.nglobals) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                instanceGlobalSetValue(inst, @truncate(ins.a), stack[sp]);
                if ((pc < func.ncode and code[pc].op == 0x20) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    stack[sp] = locals[@as(u32, @truncate(code[pc].a))];
                    sp += 1;
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and code[pc].op == 0x23) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    stack[sp] = instanceGlobalValue(inst, @as(u32, @truncate(code[pc].a)));
                    sp += 1;
                    pc += 1; fuel_debt += 1;
                }
            },
            0x25 => {
                if (sp == 0 or @as(u32, @truncate(ins.a)) >= m.ntables or m.tables == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const idx = if (m.tables.?[@truncate(ins.a)].is64) stack[sp].lo else stack[sp].lo & 0xffffffff;
                if (idx >= instanceTableLen(inst, @truncate(ins.a))) return setTrap(inst, TRAP_OOB, "out of bounds table access");
                stack[sp] = tableGet(inst, @truncate(ins.a), idx);
                sp += 1;
            },
            0x26 => {
                if (sp < 2 or @as(u32, @truncate(ins.a)) >= m.ntables or m.tables == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const val = stack[sp];
                sp -= 1;
                const idx = if (m.tables.?[@truncate(ins.a)].is64) stack[sp].lo else stack[sp].lo & 0xffffffff;
                if (idx >= instanceTableLen(inst, @truncate(ins.a))) return setTrap(inst, TRAP_OOB, "out of bounds table access");
                if (!tableSet(inst, @truncate(ins.a), idx, val)) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
            },
            0x28...0x3e => {
                if (instrE32(ins.*) >= m.nmems or m.mems == null or inst.mem_len == null or inst.mem_data == null or inst.mem_data.?[instrE32(ins.*)] == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const size: u64 = mem_op_sizes[ins.op - 0x28];
                const is_store = ins.op >= 0x36;
                var val: u64 = 0;
                if (is_store) {
                    sp -= 1;
                    val = stack[sp].lo;
                }
                sp -= 1;
                const mem_idx: u32 = instrE32(ins.*);
                if (mem_idx > 0 and inst.mem_any_shared) syncSharedMemories(inst);
                const is64 = if (mem_idx == 0) mem0_64 else m.mems.?[mem_idx].memory64;
                const addr = if (is64) stack[sp].lo else stack[sp].lo & 0xffffffff;
                const eff = addr +% ins.b;
                const mlen = if (mem_idx == 0) mem0_len else inst.mem_len.?[mem_idx];
                if (eff < addr or size > mlen or eff > mlen - size) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                const data = (if (mem_idx == 0) mem0_data else inst.mem_data.?[mem_idx]).?;
                const p = data + @as(usize, @intCast(eff));
                if (is_store) {
                    const sv = if (builtin.cpu.arch.endian() == .big) @byteSwap(val) >> @intCast(64 - size * 8) else val;
                    switch (size) {
                        1 => p[0] = @truncate(sv),
                        2 => @as(*align(1) u16, @ptrCast(p)).* = @truncate(sv),
                        4 => @as(*align(1) u32, @ptrCast(p)).* = @truncate(sv),
                        else => @as(*align(1) u64, @ptrCast(p)).* = sv,
                    }
                } else {
                    var bits: u64 = switch (size) {
                        1 => p[0],
                        2 => @as(*align(1) const u16, @ptrCast(p)).*,
                        4 => @as(*align(1) const u32, @ptrCast(p)).*,
                        else => @as(*align(1) const u64, @ptrCast(p)).*,
                    };
                    if (builtin.cpu.arch.endian() == .big) bits = @byteSwap(bits) >> @intCast(64 - size * 8);
                    switch (ins.op) {
                        0x2c, 0x30 => bits = @bitCast(@as(i64, @as(i8, @bitCast(@as(u8, @truncate(bits)))))),
                        0x2e, 0x32 => bits = @bitCast(@as(i64, @as(i16, @bitCast(@as(u16, @truncate(bits)))))),
                        0x34 => bits = @bitCast(@as(i64, @as(i32, @bitCast(@as(u32, @truncate(bits)))))),
                        else => {},
                    }
                    if (ins.op == 0x28 or ins.op == 0x2a or (ins.op >= 0x2c and ins.op <= 0x2f)) bits &= 0xffffffff;
                    stack[sp] = .{ .lo = bits };
                    sp += 1;
                }
            },
            0x3f => {
                if (@as(u32, @truncate(ins.a)) >= m.nmems or m.mems == null or inst.mem_len == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                if (ins.a > 0 and inst.mem_any_shared) syncSharedMemories(inst);
                const pages: u64 = (if (ins.a == 0) mem0_len else inst.mem_len.?[@truncate(ins.a)]) / 65536;
                if ((pc < func.ncode and code[pc].op == 0x24) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc].a)), .{ .lo = pages });
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and (code[pc].op == 0x21 or code[pc].op == 0x22)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    locals[@as(u32, @truncate(code[pc].a))] = .{ .lo = pages };
                    if ((code[pc].op == 0x22) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                        stack[sp] = .{ .lo = pages };
                        sp += 1;
                    }
                    pc += 1; fuel_debt += 1;
                } else if (pc + 1 < func.ncode and code[pc].op == 0x41 and isFusedBin32(code[pc + 1].op)) {
                    const r: u32 = fusedBin32(code[pc + 1].op, @truncate(pages), @truncate(code[pc].a));
                    if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), .{ .lo = r });
                        } else if (code[pc + 2].op != 0x1a) {
                            locals[@as(u32, @truncate(code[pc + 2].a))] = .{ .lo = r };
                        }
                        if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                        }
                        pc += 3; fuel_debt += 3;
                    } else {
                        stack[sp] = .{ .lo = r };
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else {
                    stack[sp] = .{ .lo = pages };
                    sp += 1;
                }
            },
            0x40 => {
                if (@as(u32, @truncate(ins.a)) >= m.nmems or m.mems == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                sp -= 1;
                const delta = if (m.mems.?[@truncate(ins.a)].memory64) stack[sp].lo else stack[sp].lo & 0xffffffff;
                fuelRefund(inst, fuel_left);
                fuel_left = 0;
                if (!chargeFuelPages(inst, delta)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
                const old = growMemory(inst, @truncate(ins.a), delta);
                if (m.nmems > 0) {
                    mem0_data = inst.mem_data.?[0];
                    mem0_len = inst.mem_len.?[0];
                }
                stack[sp] = .{ .lo = @bitCast(old) };
                if (!m.mems.?[@truncate(ins.a)].memory64) stack[sp].lo &= 0xffffffff;
                sp += 1;
            },
            0x41 => {
                if ((pc < func.ncode and code[pc].op == 0x24) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc].a)), .{ .lo = ins.a & 0xffffffff });
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and (code[pc].op == 0x21 or code[pc].op == 0x22)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    locals[@as(u32, @truncate(code[pc].a))] = .{ .lo = ins.a & 0xffffffff };
                    if ((code[pc].op == 0x22) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                        stack[sp] = .{ .lo = ins.a & 0xffffffff };
                        sp += 1;
                    }
                    pc += 1; fuel_debt += 1;
                } else if ((pc + 1 < func.ncode and code[pc].op == 0x23 and isFusedBin32(code[pc + 1].op)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    const r: u32 = fusedBin32(code[pc + 1].op, @truncate(ins.a), @truncate(instanceGlobalValue(inst, @as(u32, @truncate(code[pc].a))).lo));
                    if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), .{ .lo = r });
                        } else if (code[pc + 2].op != 0x1a) {
                            locals[@as(u32, @truncate(code[pc + 2].a))] = .{ .lo = r };
                        }
                        if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                        }
                        pc += 3; fuel_debt += 3;
                    } else {
                        stack[sp] = .{ .lo = r };
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else if ((pc + 1 < func.ncode and code[pc].op == 0x20 and isFusedBin32(code[pc + 1].op)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    const r: u32 = fusedBin32(code[pc + 1].op, @truncate(ins.a), @truncate(locals[@as(u32, @truncate(code[pc].a))].lo));
                    if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), .{ .lo = r });
                        } else if (code[pc + 2].op != 0x1a) {
                            locals[@as(u32, @truncate(code[pc + 2].a))] = .{ .lo = r };
                        }
                        if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                        }
                        pc += 3; fuel_debt += 3;
                    } else {
                        stack[sp] = .{ .lo = r };
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else if (sp >= 1 and pc < func.ncode and isFusedBin32(code[pc].op)) {
                    stack[sp - 1] = .{ .lo = fusedBin32(code[pc].op, @truncate(stack[sp - 1].lo), @truncate(ins.a)) };
                    pc += 1; fuel_debt += 1;
                } else if (sp >= 1 and pc < func.ncode and code[pc].op >= 0x46 and code[pc].op <= 0x4f) {
                    stack[sp - 1] = .{ .lo = if (fusedCmp32(code[pc].op, @truncate(stack[sp - 1].lo), @truncate(ins.a))) 1 else 0 };
                    pc += 1; fuel_debt += 1;
                } else if (sp >= 1 and pc < func.ncode and code[pc].op >= 0x6d and code[pc].op <= 0x70) {
                    const bop = code[pc].op;
                    stack[sp - 1] = .{ .lo = fusedDivRem(bop, stack[sp - 1].lo, ins.a) orelse return setTrap(inst, fusedDivRemTrap(bop, ins.a), trapMsg(fusedDivRemTrap(bop, ins.a))) };
                    pc += 1; fuel_debt += 1;
                } else {
                    stack[sp] = .{ .lo = ins.a & 0xffffffff };
                    sp += 1;
                }
            },
            0x42 => {
                if ((pc < func.ncode and code[pc].op == 0x24) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc].a)), .{ .lo = ins.a });
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and (code[pc].op == 0x21 or code[pc].op == 0x22)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    locals[@as(u32, @truncate(code[pc].a))] = .{ .lo = ins.a };
                    if ((code[pc].op == 0x22) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                        stack[sp] = .{ .lo = ins.a };
                        sp += 1;
                    }
                    pc += 1; fuel_debt += 1;
                } else if ((pc + 1 < func.ncode and code[pc].op == 0x23 and isFusedBin64(code[pc + 1].op)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    const r: u64 = fusedBin64(code[pc + 1].op, ins.a, instanceGlobalValue(inst, @as(u32, @truncate(code[pc].a))).lo);
                    if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), .{ .lo = r });
                        } else if (code[pc + 2].op != 0x1a) {
                            locals[@as(u32, @truncate(code[pc + 2].a))] = .{ .lo = r };
                        }
                        if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                        }
                        pc += 3; fuel_debt += 3;
                    } else {
                        stack[sp] = .{ .lo = r };
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else if ((pc + 1 < func.ncode and code[pc].op == 0x20 and isFusedBin64(code[pc + 1].op)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    const r: u64 = fusedBin64(code[pc + 1].op, ins.a, locals[@as(u32, @truncate(code[pc].a))].lo);
                    if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), .{ .lo = r });
                        } else if (code[pc + 2].op != 0x1a) {
                            locals[@as(u32, @truncate(code[pc + 2].a))] = .{ .lo = r };
                        }
                        if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            stack[sp] = .{ .lo = r };
                            sp += 1;
                        }
                        pc += 3; fuel_debt += 3;
                    } else {
                        stack[sp] = .{ .lo = r };
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else if (sp >= 1 and pc < func.ncode and isFusedBin64(code[pc].op)) {
                    stack[sp - 1] = .{ .lo = fusedBin64(code[pc].op, stack[sp - 1].lo, ins.a) };
                    pc += 1; fuel_debt += 1;
                } else if (sp >= 1 and pc < func.ncode and code[pc].op >= 0x51 and code[pc].op <= 0x5a) {
                    stack[sp - 1] = .{ .lo = if (fusedCmp64(code[pc].op, stack[sp - 1].lo, ins.a)) 1 else 0 };
                    pc += 1; fuel_debt += 1;
                } else if (sp >= 1 and pc < func.ncode and code[pc].op >= 0x7f and code[pc].op <= 0x82) {
                    const bop = code[pc].op;
                    stack[sp - 1] = .{ .lo = fusedDivRem(bop, stack[sp - 1].lo, ins.a) orelse return setTrap(inst, fusedDivRemTrap(bop, ins.a), trapMsg(fusedDivRemTrap(bop, ins.a))) };
                    pc += 1; fuel_debt += 1;
                } else {
                    stack[sp] = .{ .lo = ins.a };
                    sp += 1;
                }
            },
            0x44 => {
                if ((pc < func.ncode and code[pc].op == 0x24) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc].a)), .{ .lo = ins.a });
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and (code[pc].op == 0x21 or code[pc].op == 0x22)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    locals[@as(u32, @truncate(code[pc].a))] = .{ .lo = ins.a };
                    if ((code[pc].op == 0x22) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                        stack[sp] = .{ .lo = ins.a };
                        sp += 1;
                    }
                    pc += 1; fuel_debt += 1;
                } else if ((pc + 1 < func.ncode and code[pc].op == 0x23 and code[pc + 1].op >= 0xa0 and code[pc + 1].op <= 0xa6) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    const r = fusedF64(code[pc + 1].op, .{ .lo = ins.a }, instanceGlobalValue(inst, @as(u32, @truncate(code[pc].a))));
                    if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                        } else if (code[pc + 2].op != 0x1a) {
                            locals[@as(u32, @truncate(code[pc + 2].a))] = r;
                        }
                        if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            stack[sp] = r;
                            sp += 1;
                        }
                        pc += 3; fuel_debt += 3;
                    } else {
                        stack[sp] = r;
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else if ((pc + 1 < func.ncode and code[pc].op == 0x20 and code[pc + 1].op >= 0xa0 and code[pc + 1].op <= 0xa6) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    const r = fusedF64(code[pc + 1].op, .{ .lo = ins.a }, locals[@as(u32, @truncate(code[pc].a))]);
                    if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                        } else if (code[pc + 2].op != 0x1a) {
                            locals[@as(u32, @truncate(code[pc + 2].a))] = r;
                        }
                        if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            stack[sp] = r;
                            sp += 1;
                        }
                        pc += 3; fuel_debt += 3;
                    } else {
                        stack[sp] = r;
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else if (sp >= 1 and pc < func.ncode and code[pc].op >= 0xa0 and code[pc].op <= 0xa6) {
                    stack[sp - 1] = fusedF64(code[pc].op, stack[sp - 1], .{ .lo = ins.a });
                    pc += 1; fuel_debt += 1;
                } else {
                    stack[sp] = .{ .lo = ins.a };
                    sp += 1;
                }
            },
            0x43 => {
                if ((pc < func.ncode and code[pc].op == 0x24) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc].a)), .{ .lo = ins.a & 0xffffffff });
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and (code[pc].op == 0x21 or code[pc].op == 0x22)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    locals[@as(u32, @truncate(code[pc].a))] = .{ .lo = ins.a & 0xffffffff };
                    if ((code[pc].op == 0x22) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                        stack[sp] = .{ .lo = ins.a & 0xffffffff };
                        sp += 1;
                    }
                    pc += 1; fuel_debt += 1;
                } else if ((pc + 1 < func.ncode and code[pc].op == 0x23 and code[pc + 1].op >= 0x92 and code[pc + 1].op <= 0x98) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    const r = fusedF32(code[pc + 1].op, .{ .lo = ins.a }, instanceGlobalValue(inst, @as(u32, @truncate(code[pc].a))));
                    if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                        } else if (code[pc + 2].op != 0x1a) {
                            locals[@as(u32, @truncate(code[pc + 2].a))] = r;
                        }
                        if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            stack[sp] = r;
                            sp += 1;
                        }
                        pc += 3; fuel_debt += 3;
                    } else {
                        stack[sp] = r;
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else if ((pc + 1 < func.ncode and code[pc].op == 0x20 and code[pc + 1].op >= 0x92 and code[pc + 1].op <= 0x98) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    const r = fusedF32(code[pc + 1].op, .{ .lo = ins.a }, locals[@as(u32, @truncate(code[pc].a))]);
                    if ((pc + 2 < func.ncode and (code[pc + 2].op == 0x21 or code[pc + 2].op == 0x22 or code[pc + 2].op == 0x24 or code[pc + 2].op == 0x1a)) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                        if ((code[pc + 2].op == 0x24) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc + 2].a)), r);
                        } else if (code[pc + 2].op != 0x1a) {
                            locals[@as(u32, @truncate(code[pc + 2].a))] = r;
                        }
                        if ((code[pc + 2].op == 0x22) and fusedIdxOk(code[pc + 2], func.nlocals, m.nglobals)) {
                            stack[sp] = r;
                            sp += 1;
                        }
                        pc += 3; fuel_debt += 3;
                    } else {
                        stack[sp] = r;
                        sp += 1;
                        pc += 2; fuel_debt += 2;
                    }
                } else if (sp >= 1 and pc < func.ncode and code[pc].op >= 0x92 and code[pc].op <= 0x98) {
                    stack[sp - 1] = fusedF32(code[pc].op, stack[sp - 1], .{ .lo = ins.a });
                    pc += 1; fuel_debt += 1;
                } else {
                    stack[sp] = .{ .lo = ins.a & 0xffffffff };
                    sp += 1;
                }
            },
            0x45, 0x50 => {
                const r = if (ins.op == 0x45) stack[sp - 1].lo & 0xffffffff == 0 else stack[sp - 1].lo == 0;
                stack[sp - 1] = .{ .lo = if (r) 1 else 0 };
                if (pc < func.ncode and code[pc].op == 0x0d) {
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                    if (r) {
                        const depth: u32 = @truncate(code[pc - 1].a);
                        if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        const fr = ctrls[nctrl - 1 - depth];
                        const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                        if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        var i: u32 = 0;
                        while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                        sp = fr.base + arity;
                        if (fr.op == 0x03) {
                            nctrl = nctrl - depth;
                            pc = fr.loop_pc + 1;
                            if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                        } else {
                            nctrl = nctrl - 1 - depth;
                            pc = fr.end_pc + 1;
                        }
                    }
                }
            },
            0x46...0x4f => {
                sp -= 1;
                const au: u32 = @truncate(stack[sp - 1].lo);
                const bu: u32 = @truncate(stack[sp].lo);
                const ai: i32 = @bitCast(au);
                const bi: i32 = @bitCast(bu);
                const r: bool = switch (ins.op) {
                    0x46 => ai == bi,
                    0x47 => ai != bi,
                    0x48 => ai < bi,
                    0x49 => au < bu,
                    0x4a => ai > bi,
                    0x4b => au > bu,
                    0x4c => ai <= bi,
                    0x4d => au <= bu,
                    0x4e => ai >= bi,
                    else => au >= bu,
                };
                stack[sp - 1] = .{ .lo = if (r) 1 else 0 };
                if (pc < func.ncode and code[pc].op == 0x0d) {
                    const take = r;
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                    if (take) {
                        const depth: u32 = @truncate(code[pc - 1].a);
                        if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        const fr = ctrls[nctrl - 1 - depth];
                        const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                        if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        var i: u32 = 0;
                        while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                        sp = fr.base + arity;
                        if (fr.op == 0x03) {
                            nctrl = nctrl - depth;
                            pc = fr.loop_pc + 1;
                            if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                        } else {
                            nctrl = nctrl - 1 - depth;
                            pc = fr.end_pc + 1;
                        }
                    }
                }
            },
            0x51...0x5a => {
                sp -= 1;
                const au = stack[sp - 1].lo;
                const bu = stack[sp].lo;
                const ai: i64 = @bitCast(au);
                const bi: i64 = @bitCast(bu);
                const r: bool = switch (ins.op) {
                    0x51 => ai == bi,
                    0x52 => ai != bi,
                    0x53 => ai < bi,
                    0x54 => au < bu,
                    0x55 => ai > bi,
                    0x56 => au > bu,
                    0x57 => ai <= bi,
                    0x58 => au <= bu,
                    0x59 => ai >= bi,
                    else => au >= bu,
                };
                stack[sp - 1] = .{ .lo = if (r) 1 else 0 };
                if (pc < func.ncode and code[pc].op == 0x0d) {
                    const take = r;
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                    if (take) {
                        const depth: u32 = @truncate(code[pc - 1].a);
                        if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        const fr = ctrls[nctrl - 1 - depth];
                        const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                        if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        var i: u32 = 0;
                        while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                        sp = fr.base + arity;
                        if (fr.op == 0x03) {
                            nctrl = nctrl - depth;
                            pc = fr.loop_pc + 1;
                            if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                        } else {
                            nctrl = nctrl - 1 - depth;
                            pc = fr.end_pc + 1;
                        }
                    }
                }
            },
            0x5b...0x60 => {
                sp -= 1;
                const a = f32Of(stack[sp - 1]);
                const b = f32Of(stack[sp]);
                const r: bool = switch (ins.op) {
                    0x5b => a == b,
                    0x5c => a != b,
                    0x5d => a < b,
                    0x5e => a > b,
                    0x5f => a <= b,
                    else => a >= b,
                };
                stack[sp - 1] = .{ .lo = if (r) 1 else 0 };
                if (pc < func.ncode and code[pc].op == 0x0d) {
                    const take = r;
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                    if (take) {
                        const depth: u32 = @truncate(code[pc - 1].a);
                        if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        const fr = ctrls[nctrl - 1 - depth];
                        const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                        if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        var i: u32 = 0;
                        while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                        sp = fr.base + arity;
                        if (fr.op == 0x03) {
                            nctrl = nctrl - depth;
                            pc = fr.loop_pc + 1;
                            if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                        } else {
                            nctrl = nctrl - 1 - depth;
                            pc = fr.end_pc + 1;
                        }
                    }
                }
            },
            0x61...0x66 => {
                sp -= 1;
                const a = f64Of(stack[sp - 1]);
                const b = f64Of(stack[sp]);
                const r: bool = switch (ins.op) {
                    0x61 => a == b,
                    0x62 => a != b,
                    0x63 => a < b,
                    0x64 => a > b,
                    0x65 => a <= b,
                    else => a >= b,
                };
                stack[sp - 1] = .{ .lo = if (r) 1 else 0 };
                if (pc < func.ncode and code[pc].op == 0x0d) {
                    const take = r;
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                    if (take) {
                        const depth: u32 = @truncate(code[pc - 1].a);
                        if (depth >= nctrl) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        const fr = ctrls[nctrl - 1 - depth];
                        const arity = if (fr.op == 0x03) fr.nparams else fr.arity;
                        if (!ctrlBranchOk(fr, arity, sp, stack_cap, func.ncode)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                        var i: u32 = 0;
                        while (i < arity) : (i += 1) stack[fr.base + i] = stack[sp - arity + i];
                        sp = fr.base + arity;
                        if (fr.op == 0x03) {
                            nctrl = nctrl - depth;
                            pc = fr.loop_pc + 1;
                            if (osrCheck(inst, func_idx, ctrls, nctrl, locals, stack, sp, results, &osr_counter, &osr_done, fr.loop_pc)) |rc| return rc;
                        } else {
                            nctrl = nctrl - 1 - depth;
                            pc = fr.end_pc + 1;
                        }
                    }
                }
            },
            0x67...0x69 => {
                const au: u32 = @truncate(stack[sp - 1].lo);
                stack[sp - 1] = .{ .lo = switch (ins.op) {
                    0x67 => @clz(au),
                    0x68 => @ctz(au),
                    else => @popCount(au),
                } };
            },
            0x6a...0x78 => {
                sp -= 1;
                const au: u32 = @truncate(stack[sp - 1].lo);
                const bu: u32 = @truncate(stack[sp].lo);
                const ai: i32 = @bitCast(au);
                const bi: i32 = @bitCast(bu);
                var r: u32 = 0;
                switch (ins.op) {
                    0x6a => r = au +% bu,
                    0x6b => r = au -% bu,
                    0x6c => r = au *% bu,
                    0x6d => {
                        if (bi == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
                        if (ai == -2147483648 and bi == -1) return setTrap(inst, TRAP_INT_OVERFLOW, trapMsg(TRAP_INT_OVERFLOW));
                        r = @bitCast(@divTrunc(ai, bi));
                    },
                    0x6e => {
                        if (bu == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
                        r = au / bu;
                    },
                    0x6f => {
                        if (bi == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
                        r = @bitCast(if (ai == -2147483648 and bi == -1) @as(i32, 0) else @rem(ai, bi));
                    },
                    0x70 => {
                        if (bu == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
                        r = au % bu;
                    },
                    0x71 => r = au & bu,
                    0x72 => r = au | bu,
                    0x73 => r = au ^ bu,
                    0x74 => r = au << @intCast(bu & 31),
                    0x75 => r = @bitCast(ai >> @intCast(bu & 31)),
                    0x76 => r = au >> @intCast(bu & 31),
                    0x77 => r = std_rotl32(au, bu),
                    else => r = std_rotr32(au, bu),
                }
                stack[sp - 1] = .{ .lo = r };
                if ((pc < func.ncode and (code[pc].op == 0x21 or code[pc].op == 0x22)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    locals[@as(u32, @truncate(code[pc].a))] = stack[sp - 1];
                    if (code[pc].op == 0x21) sp -= 1;
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and code[pc].op == 0x24) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc].a)), stack[sp - 1]);
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                }
            },
            0x79...0x7b => {
                const au = stack[sp - 1].lo;
                stack[sp - 1] = .{ .lo = switch (ins.op) {
                    0x79 => @clz(au),
                    0x7a => @ctz(au),
                    else => @popCount(au),
                } };
            },
            0x7c...0x8a => {
                sp -= 1;
                const au = stack[sp - 1].lo;
                const bu = stack[sp].lo;
                const ai: i64 = @bitCast(au);
                const bi: i64 = @bitCast(bu);
                var r: u64 = 0;
                switch (ins.op) {
                    0x7c => r = au +% bu,
                    0x7d => r = au -% bu,
                    0x7e => r = au *% bu,
                    0x7f => {
                        if (bi == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
                        if (ai == -9223372036854775808 and bi == -1) return setTrap(inst, TRAP_INT_OVERFLOW, trapMsg(TRAP_INT_OVERFLOW));
                        r = @bitCast(@divTrunc(ai, bi));
                    },
                    0x80 => {
                        if (bu == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
                        r = au / bu;
                    },
                    0x81 => {
                        if (bi == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
                        r = @bitCast(if (ai == -9223372036854775808 and bi == -1) @as(i64, 0) else @rem(ai, bi));
                    },
                    0x82 => {
                        if (bu == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
                        r = au % bu;
                    },
                    0x83 => r = au & bu,
                    0x84 => r = au | bu,
                    0x85 => r = au ^ bu,
                    0x86 => r = au << @intCast(bu & 63),
                    0x87 => r = @bitCast(ai >> @intCast(bu & 63)),
                    0x88 => r = au >> @intCast(bu & 63),
                    0x89 => r = std_rotl64(au, bu),
                    else => r = std_rotr64(au, bu),
                }
                stack[sp - 1] = .{ .lo = r };
                if ((pc < func.ncode and (code[pc].op == 0x21 or code[pc].op == 0x22)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    locals[@as(u32, @truncate(code[pc].a))] = stack[sp - 1];
                    if (code[pc].op == 0x21) sp -= 1;
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and code[pc].op == 0x24) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc].a)), stack[sp - 1]);
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                }
            },
            0x8b => stack[sp - 1] = .{ .lo = stack[sp - 1].lo & 0x7fffffff },
            0x8c => stack[sp - 1] = .{ .lo = (stack[sp - 1].lo ^ 0x80000000) & 0xffffffff },
            0x92...0x95 => {
                sp -= 1;
                const a = f32Of(stack[sp - 1]);
                const b = f32Of(stack[sp]);
                stack[sp - 1] = vF32(switch (ins.op) {
                    0x92 => a + b,
                    0x93 => a - b,
                    0x94 => a * b,
                    else => a / b,
                });
                if ((pc < func.ncode and (code[pc].op == 0x21 or code[pc].op == 0x22)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    locals[@as(u32, @truncate(code[pc].a))] = stack[sp - 1];
                    if (code[pc].op == 0x21) sp -= 1;
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and code[pc].op == 0x24) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc].a)), stack[sp - 1]);
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                }
            },
            0x99 => stack[sp - 1] = .{ .lo = stack[sp - 1].lo & 0x7fffffffffffffff },
            0x9a => stack[sp - 1] = .{ .lo = stack[sp - 1].lo ^ 0x8000000000000000 },
            0xa0...0xa3 => {
                sp -= 1;
                const a = f64Of(stack[sp - 1]);
                const b = f64Of(stack[sp]);
                stack[sp - 1] = vF64(switch (ins.op) {
                    0xa0 => a + b,
                    0xa1 => a - b,
                    0xa2 => a * b,
                    else => a / b,
                });
                if ((pc < func.ncode and (code[pc].op == 0x21 or code[pc].op == 0x22)) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    locals[@as(u32, @truncate(code[pc].a))] = stack[sp - 1];
                    if (code[pc].op == 0x21) sp -= 1;
                    pc += 1; fuel_debt += 1;
                } else if ((pc < func.ncode and code[pc].op == 0x24) and fusedIdxOk(code[pc], func.nlocals, m.nglobals)) {
                    instanceGlobalSetValue(inst, @as(u32, @truncate(code[pc].a)), stack[sp - 1]);
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                } else if (pc < func.ncode and code[pc].op == 0x1a) {
                    sp -= 1;
                    pc += 1; fuel_debt += 1;
                }
            },
            0xa7, 0xbc, 0xbe => stack[sp - 1] = .{ .lo = stack[sp - 1].lo & 0xffffffff },
            0xac => stack[sp - 1] = .{ .lo = @bitCast(@as(i64, @as(i32, @bitCast(@as(u32, @truncate(stack[sp - 1].lo)))))) },
            0xad => stack[sp - 1] = .{ .lo = stack[sp - 1].lo & 0xffffffff },
            0xbd, 0xbf => stack[sp - 1].hi = 0,
            0xc0 => stack[sp - 1] = .{ .lo = @as(u32, @bitCast(@as(i32, @as(i8, @bitCast(@as(u8, @truncate(stack[sp - 1].lo))))))) },
            0xc1 => stack[sp - 1] = .{ .lo = @as(u32, @bitCast(@as(i32, @as(i16, @bitCast(@as(u16, @truncate(stack[sp - 1].lo))))))) },
            0xc2 => stack[sp - 1] = .{ .lo = @bitCast(@as(i64, @as(i8, @bitCast(@as(u8, @truncate(stack[sp - 1].lo)))))) },
            0xc3 => stack[sp - 1] = .{ .lo = @bitCast(@as(i64, @as(i16, @bitCast(@as(u16, @truncate(stack[sp - 1].lo)))))) },
            0xc4 => stack[sp - 1] = .{ .lo = @bitCast(@as(i64, @as(i32, @bitCast(@as(u32, @truncate(stack[sp - 1].lo)))))) },
            0x8d...0x91, 0x96...0x98, 0x9b...0x9f, 0xa4...0xa6, 0xa8...0xab, 0xae...0xbb => {
                const rc = execNumeric(inst, ins.op, stack, &sp);
                if (rc != OK) return rc;
            },
            0xd0 => {
                stack[sp] = .{ .lo = 0xffffffffffffffff };
                sp += 1;
            },
            0xd1 => {
                stack[sp - 1] = vI32(if (stack[sp - 1].lo == 0xffffffffffffffff) 1 else 0);
            },
            0xd2 => {
                if (ins.a >= m.nfuncs) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                stack[sp] = .{ .lo = funcRefBits(ins.a) };
                sp += 1;
            },
            0xd3 => {
                sp -= 1;
                stack[sp - 1] = vI32(if (stack[sp - 1].lo == stack[sp].lo) 1 else 0);
            },
            else => {
                fuelRefund(inst, fuel_left);
                fuel_left = 0;
                const rc = execMiscCap(inst, func, ins.*, stack, &sp, stack_cap);
                if (rc != OK) return rc;
                if (m.nmems > 0) {
                    mem0_data = inst.mem_data.?[0];
                    mem0_len = inst.mem_len.?[0];
                }
            },
        }
    }
    return setTrap(inst, TRAP_UNREACHABLE, "function ended without return");
}
fn execNumeric(inst: *Instance, op: u32, stack: [*]V, sp: *u32) c_int {
    if (op < 0x45 or op > 0xc4) return setTrap(inst, TRAP_UNREACHABLE, "unsupported numeric instruction");
    const unary = (op >= 0x45 and op <= 0x45) or op == 0x50 or (op >= 0x67 and op <= 0x69) or (op >= 0x79 and op <= 0x7b) or (op >= 0x8b and op <= 0x91) or (op >= 0x99 and op <= 0x9f) or op >= 0xa7;
    if (sp.* < @as(u32, if (unary) 1 else 2)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    var a = V{};
    var b = V{};
    if (unary) {
        a = stack[sp.* - 1];
    } else {
        b = stack[sp.* - 1];
        a = stack[sp.* - 2];
        sp.* -= 1;
    }
    var r = V{};
    const ai = i32Of(a);
    const bi = i32Of(b);
    const al = i64Of(a);
    const bl = i64Of(b);
    const au: u32 = @truncate(a.lo);
    const bu: u32 = @truncate(b.lo);
    const aul = a.lo;
    const bul = b.lo;
    const af = f32Of(a);
    const bf = f32Of(b);
    const ad = f64Of(a);
    const bd = f64Of(b);
    switch (op) {
        0x45 => r = vI32(if (ai == 0) 1 else 0),
        0x46 => r = vI32(if (ai == bi) 1 else 0),
        0x47 => r = vI32(if (ai != bi) 1 else 0),
        0x48 => r = vI32(if (ai < bi) 1 else 0),
        0x49 => r = vI32(if (au < bu) 1 else 0),
        0x4a => r = vI32(if (ai > bi) 1 else 0),
        0x4b => r = vI32(if (au > bu) 1 else 0),
        0x4c => r = vI32(if (ai <= bi) 1 else 0),
        0x4d => r = vI32(if (au <= bu) 1 else 0),
        0x4e => r = vI32(if (ai >= bi) 1 else 0),
        0x4f => r = vI32(if (au >= bu) 1 else 0),
        0x50 => r = vI32(if (al == 0) 1 else 0),
        0x51 => r = vI32(if (al == bl) 1 else 0),
        0x52 => r = vI32(if (al != bl) 1 else 0),
        0x53 => r = vI32(if (al < bl) 1 else 0),
        0x54 => r = vI32(if (aul < bul) 1 else 0),
        0x55 => r = vI32(if (al > bl) 1 else 0),
        0x56 => r = vI32(if (aul > bul) 1 else 0),
        0x57 => r = vI32(if (al <= bl) 1 else 0),
        0x58 => r = vI32(if (aul <= bul) 1 else 0),
        0x59 => r = vI32(if (al >= bl) 1 else 0),
        0x5a => r = vI32(if (aul >= bul) 1 else 0),
        0x5b => r = vI32(if (af == bf) 1 else 0),
        0x5c => r = vI32(if (af != bf) 1 else 0),
        0x5d => r = vI32(if (af < bf) 1 else 0),
        0x5e => r = vI32(if (af > bf) 1 else 0),
        0x5f => r = vI32(if (af <= bf) 1 else 0),
        0x60 => r = vI32(if (af >= bf) 1 else 0),
        0x61 => r = vI32(if (ad == bd) 1 else 0),
        0x62 => r = vI32(if (ad != bd) 1 else 0),
        0x63 => r = vI32(if (ad < bd) 1 else 0),
        0x64 => r = vI32(if (ad > bd) 1 else 0),
        0x65 => r = vI32(if (ad <= bd) 1 else 0),
        0x66 => r = vI32(if (ad >= bd) 1 else 0),
        0x67 => r = vI32(@intCast(@clz(au))),
        0x68 => r = vI32(@intCast(@ctz(au))),
        0x69 => r = vI32(@intCast(@popCount(au))),
        0x6a => r = vI32(ai +% bi),
        0x6b => r = vI32(ai -% bi),
        0x6c => r = vI32(ai *% bi),
        0x6d => {
            if (bi == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
            if (ai == -2147483648 and bi == -1) return setTrap(inst, TRAP_INT_OVERFLOW, trapMsg(TRAP_INT_OVERFLOW));
            r = vI32(@divTrunc(ai, bi));
        },
        0x6e => {
            if (bu == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
            r = .{ .lo = au / bu };
        },
        0x6f => {
            if (bi == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
            r = vI32(if (ai == -2147483648 and bi == -1) 0 else @rem(ai, bi));
        },
        0x70 => {
            if (bu == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
            r = .{ .lo = au % bu };
        },
        0x71 => r = vI32(ai & bi),
        0x72 => r = vI32(ai | bi),
        0x73 => r = vI32(ai ^ bi),
        0x74 => r = .{ .lo = (au << @intCast(bu & 31)) },
        0x75 => r = vI32(ai >> @intCast(bu & 31)),
        0x76 => r = .{ .lo = au >> @intCast(bu & 31) },
        0x77 => r = .{ .lo = @as(u32, @bitCast(std_rotl32(au, bu))) },
        0x78 => r = .{ .lo = @as(u32, @bitCast(std_rotr32(au, bu))) },
        0x79 => r = vI64(@intCast(@clz(aul))),
        0x7a => r = vI64(@intCast(@ctz(aul))),
        0x7b => r = vI64(@intCast(@popCount(aul))),
        0x7c => r = vI64(al +% bl),
        0x7d => r = vI64(al -% bl),
        0x7e => r = vI64(al *% bl),
        0x7f => {
            if (bl == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
            if (al == -9223372036854775808 and bl == -1) return setTrap(inst, TRAP_INT_OVERFLOW, trapMsg(TRAP_INT_OVERFLOW));
            r = vI64(@divTrunc(al, bl));
        },
        0x80 => {
            if (bul == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
            r = .{ .lo = aul / bul };
        },
        0x81 => {
            if (bl == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
            r = vI64(if (al == -9223372036854775808 and bl == -1) 0 else @rem(al, bl));
        },
        0x82 => {
            if (bul == 0) return setTrap(inst, TRAP_DIV_ZERO, trapMsg(TRAP_DIV_ZERO));
            r = .{ .lo = aul % bul };
        },
        0x83 => r = vI64(al & bl),
        0x84 => r = vI64(al | bl),
        0x85 => r = vI64(al ^ bl),
        0x86 => r = .{ .lo = aul << @intCast(bul & 63) },
        0x87 => r = vI64(al >> @intCast(bul & 63)),
        0x88 => r = .{ .lo = aul >> @intCast(bul & 63) },
        0x89 => r = .{ .lo = std_rotl64(aul, bul) },
        0x8a => r = .{ .lo = std_rotr64(aul, bul) },
        0x8b => r = .{ .lo = a.lo & 0x7fffffff },
        0x8c => r = .{ .lo = (a.lo ^ 0x80000000) & 0xffffffff },
        0x8d => r = vF32(@ceil(af)),
        0x8e => r = vF32(@floor(af)),
        0x8f => r = vF32(@trunc(af)),
        0x90 => r = vF32(nearestEven(f32, af)),
        0x91 => r = vF32(@sqrt(af)),
        0x92 => r = vF32(af + bf),
        0x93 => r = vF32(af - bf),
        0x94 => r = vF32(af * bf),
        0x95 => r = vF32(af / bf),
        0x96 => r = vF32(floatMin(f32, af, bf)),
        0x97 => r = vF32(floatMax(f32, af, bf)),
        0x98 => r = .{ .lo = (a.lo & 0x7fffffff) | (b.lo & 0x80000000) },
        0x99 => r = .{ .lo = a.lo & 0x7fffffffffffffff },
        0x9a => r = .{ .lo = a.lo ^ 0x8000000000000000 },
        0x9b => r = vF64(@ceil(ad)),
        0x9c => r = vF64(@floor(ad)),
        0x9d => r = vF64(@trunc(ad)),
        0x9e => r = vF64(nearestEven(f64, ad)),
        0x9f => r = vF64(@sqrt(ad)),
        0xa0 => r = vF64(ad + bd),
        0xa1 => r = vF64(ad - bd),
        0xa2 => r = vF64(ad * bd),
        0xa3 => r = vF64(ad / bd),
        0xa4 => r = vF64(floatMin(f64, ad, bd)),
        0xa5 => r = vF64(floatMax(f64, ad, bd)),
        0xa6 => r = .{ .lo = (a.lo & 0x7fffffffffffffff) | (b.lo & 0x8000000000000000) },
        0xa7 => r = .{ .lo = a.lo & 0xffffffff },
        0xa8, 0xa9, 0xaa, 0xab, 0xae, 0xaf, 0xb0, 0xb1 => {
            const x: f64 = if (op == 0xa8 or op == 0xa9 or op == 0xae or op == 0xaf) af else ad;
            var ok = true;
            if (op == 0xa8 or op == 0xaa) {
                r = vI32(truncToInt(i32, x, false, &ok));
            } else if (op == 0xa9 or op == 0xab) {
                r = .{ .lo = truncToInt(u32, x, false, &ok) };
            } else if (op == 0xae or op == 0xb0) {
                r = vI64(truncToInt(i64, x, false, &ok));
            } else {
                r = .{ .lo = truncToInt(u64, x, false, &ok) };
            }
            if (!ok) return setTrap(inst, TRAP_BAD_CONVERSION, trapMsg(TRAP_BAD_CONVERSION));
        },
        0xac => r = vI64(ai),
        0xad => r = .{ .lo = au },
        0xb2 => r = vF32(@floatFromInt(ai)),
        0xb3 => r = vF32(@floatFromInt(au)),
        0xb4 => r = vF32(@floatFromInt(al)),
        0xb5 => r = vF32(@floatFromInt(aul)),
        0xb6 => r = vF32(@floatCast(ad)),
        0xb7 => r = vF64(@floatFromInt(ai)),
        0xb8 => r = vF64(@floatFromInt(au)),
        0xb9 => r = vF64(@floatFromInt(al)),
        0xba => r = vF64(@floatFromInt(aul)),
        0xbb => r = vF64(af),
        0xbc => r = .{ .lo = a.lo & 0xffffffff },
        0xbd => r = .{ .lo = a.lo },
        0xbe => r = .{ .lo = a.lo & 0xffffffff },
        0xbf => r = .{ .lo = a.lo },
        0xc0 => r = vI32(@as(i8, @bitCast(@as(u8, @truncate(au))))),
        0xc1 => r = vI32(@as(i16, @bitCast(@as(u16, @truncate(au))))),
        0xc2 => r = vI64(@as(i8, @bitCast(@as(u8, @truncate(aul))))),
        0xc3 => r = vI64(@as(i16, @bitCast(@as(u16, @truncate(aul))))),
        0xc4 => r = vI64(@as(i32, @bitCast(@as(u32, @truncate(aul))))),
        else => return setTrap(inst, TRAP_UNREACHABLE, "unsupported numeric instruction"),
    }
    stack[sp.* - 1] = r;
    return OK;
}
fn std_rotl32(x: u32, s: u32) u32 {
    const sh: u5 = @intCast(s & 31);
    if (sh == 0) return x;
    return (x << sh) | (x >> @intCast(32 - @as(u32, sh)));
}
fn std_rotr32(x: u32, s: u32) u32 {
    const sh: u5 = @intCast(s & 31);
    if (sh == 0) return x;
    return (x >> sh) | (x << @intCast(32 - @as(u32, sh)));
}
fn std_rotl64(x: u64, s: u64) u64 {
    const sh: u6 = @intCast(s & 63);
    if (sh == 0) return x;
    return (x << sh) | (x >> @intCast(64 - @as(u64, sh)));
}
fn std_rotr64(x: u64, s: u64) u64 {
    const sh: u6 = @intCast(s & 63);
    if (sh == 0) return x;
    return (x >> sh) | (x << @intCast(64 - @as(u64, sh)));
}
fn lane32(v: V, lane: u64) u32 {
    const word = if (lane < 2) v.lo else v.hi;
    return @truncate(word >> @intCast((lane & 1) * 32));
}
fn setLane32(v: *V, lane: u64, x: u32) void {
    const shift: u6 = @intCast((lane & 1) * 32);
    if (lane < 2) {
        v.lo = (v.lo & ~(@as(u64, 0xffffffff) << shift)) | (@as(u64, x) << shift);
    } else {
        v.hi = (v.hi & ~(@as(u64, 0xffffffff) << shift)) | (@as(u64, x) << shift);
    }
}
fn laneGet(v: V, size: u32, idx: u32) u64 {
    const bits = size * 8;
    const word = if (idx * bits < 64) v.lo else v.hi;
    const shift: u6 = @intCast((idx * bits) & 63);
    if (size >= 8) return word;
    const mask: u64 = (@as(u64, 1) << @intCast(bits)) - 1;
    return (word >> shift) & mask;
}
fn laneSet(v: *V, size: u32, idx: u32, x: u64) void {
    const bits = size * 8;
    if (size >= 8) {
        if (idx == 0) {
            v.lo = x;
        } else {
            v.hi = x;
        }
        return;
    }
    const mask: u64 = ((@as(u64, 1) << @intCast(bits)) - 1) << @intCast((idx * bits) & 63);
    const shift: u6 = @intCast((idx * bits) & 63);
    if (idx * bits < 64) {
        v.lo = (v.lo & ~mask) | ((x << shift) & mask);
    } else {
        v.hi = (v.hi & ~mask) | ((x << shift) & mask);
    }
}
fn laneSigned(x: u64, size: u32) i64 {
    if (size >= 8) return @bitCast(x);
    const shift: u6 = @intCast(64 - size * 8);
    return @as(i64, @bitCast(x << shift)) >> shift;
}
fn satSigned(x: i64, size: u32) u64 {
    const bits = size * 8;
    const hi: i64 = (@as(i64, 1) << @intCast(bits - 1)) - 1;
    const lo: i64 = -(@as(i64, 1) << @intCast(bits - 1));
    const clamped = if (x > hi) hi else if (x < lo) lo else x;
    return @as(u64, @bitCast(clamped)) & ((@as(u64, 1) << @intCast(bits)) - 1);
}
fn satUnsignedFromSigned(x: i64, size: u32) u64 {
    const bits = size * 8;
    const hi: i64 = @intCast((@as(u64, 1) << @intCast(bits)) - 1);
    if (x < 0) return 0;
    if (x > hi) return @intCast(hi);
    return @intCast(x);
}
fn simdMemCheck(inst: *Instance, mem_idx: u32, addr: u64, offset: u64, size: u64) ?u64 {
    if (mem_idx >= inst.module.nmems or inst.mem_len == null) return null;
    const eff = addr +% offset;
    if (eff < addr or size > inst.mem_len.?[mem_idx] or eff > inst.mem_len.?[mem_idx] - size) return null;
    return eff;
}
fn execSimd(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32) c_int {
    return execSimdCap(inst, ins, stack, sp, @as(usize, @intCast(sp.*)) + 1);
}
fn execSimdCap(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32, stack_cap: usize) c_int {
    if (@as(u64, sp.*) > stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
    if (inst.mem_any_shared) syncSharedMemories(inst);
    const m = inst.module;
    const sub: u32 = ins.op & 0xffff;
    if ((sub <= 11 or sub == 92 or sub == 93 or (sub >= 84 and sub <= 91)) and ins.e > 0xffffffff) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    const addr64 = instrE32(ins) < m.nmems and m.mems != null and m.mems.?[instrE32(ins)].memory64;
    if (sub <= 11 or sub == 92 or sub == 93 or (sub >= 84 and sub <= 91)) {
        if (instrE32(ins) >= m.nmems or inst.mem_data == null or inst.mem_len == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        const mem_sp_need: u32 = if (sub == 11 or (sub >= 84 and sub <= 91)) 2 else 1;
        if (sp.* < mem_sp_need) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        if ((sub >= 84 and sub <= 91) and instrD32(ins) >= @as(u32, 16) >> @intCast((sub - 84) % 4)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        const data = inst.mem_data.?[instrE32(ins)] orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        if (sub == 11) {
            const val = stack[sp.* - 1];
            const addr = if (addr64) stack[sp.* - 2].lo else stack[sp.* - 2].lo & 0xffffffff;
            sp.* -= 2;
            const eff = simdMemCheck(inst, instrE32(ins), addr, ins.b, 16) orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            for (0..8) |i| data[@as(usize, @intCast(eff + i))] = @truncate(val.lo >> @intCast(i * 8));
            for (0..8) |i| data[@as(usize, @intCast(eff + 8 + i))] = @truncate(val.hi >> @intCast(i * 8));
            return OK;
        }
        if (sub >= 88 and sub <= 91) {
            const size: u64 = @as(u64, 1) << @intCast(sub - 88);
            const val = stack[sp.* - 1];
            const addr = if (addr64) stack[sp.* - 2].lo else stack[sp.* - 2].lo & 0xffffffff;
            sp.* -= 2;
            const eff = simdMemCheck(inst, instrE32(ins), addr, ins.b, size) orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const lane_val = laneGet(val, @intCast(size), instrD32(ins));
            var i: u64 = 0;
            while (i < size) : (i += 1) data[@as(usize, @intCast(eff + i))] = @truncate(lane_val >> @intCast(i * 8));
            return OK;
        }
        if (sub >= 84 and sub <= 87) {
            const size: u64 = @as(u64, 1) << @intCast(sub - 84);
            var vec = stack[sp.* - 1];
            const addr = if (addr64) stack[sp.* - 2].lo else stack[sp.* - 2].lo & 0xffffffff;
            sp.* -= 1;
            const eff = simdMemCheck(inst, instrE32(ins), addr, ins.b, size) orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            var bits: u64 = 0;
            var i: u64 = 0;
            while (i < size) : (i += 1) bits |= @as(u64, data[@as(usize, @intCast(eff + i))]) << @intCast(i * 8);
            laneSet(&vec, @intCast(size), instrD32(ins), bits);
            stack[sp.* - 1] = vec;
            return OK;
        }
        const load_size: u64 = switch (sub) {
            0 => 16,
            1, 2, 3, 4, 5, 6 => 8,
            7 => 1,
            8 => 2,
            9, 92 => 4,
            10, 93 => 8,
            else => 16,
        };
        const addr = if (addr64) stack[sp.* - 1].lo else stack[sp.* - 1].lo & 0xffffffff;
        const eff = simdMemCheck(inst, instrE32(ins), addr, ins.b, load_size) orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        var raw: [16]u8 = @splat(0);
        for (0..@as(usize, @intCast(load_size))) |i| raw[i] = data[@as(usize, @intCast(eff + i))];
        var r = V{};
        switch (sub) {
            0 => {
                for (0..8) |i| r.lo |= @as(u64, raw[i]) << @intCast(i * 8);
                for (0..8) |i| r.hi |= @as(u64, raw[8 + i]) << @intCast(i * 8);
            },
            1, 2 => {
                for (0..8) |i| {
                    const x: u64 = if (sub == 1) @bitCast(@as(i64, @as(i8, @bitCast(raw[i])))) else raw[i];
                    laneSet(&r, 2, @intCast(i), x);
                }
            },
            3, 4 => {
                for (0..4) |i| {
                    const half: u16 = @as(u16, raw[i * 2]) | (@as(u16, raw[i * 2 + 1]) << 8);
                    const x: u64 = if (sub == 3) @bitCast(@as(i64, @as(i16, @bitCast(half)))) else half;
                    laneSet(&r, 4, @intCast(i), x);
                }
            },
            5, 6 => {
                for (0..2) |i| {
                    var w: u32 = 0;
                    for (0..4) |j| w |= @as(u32, raw[i * 4 + j]) << @intCast(j * 8);
                    const x: u64 = if (sub == 5) @bitCast(@as(i64, @as(i32, @bitCast(w)))) else w;
                    laneSet(&r, 8, @intCast(i), x);
                }
            },
            7 => {
                r.lo = @as(u64, raw[0]) * 0x0101010101010101;
                r.hi = r.lo;
            },
            8 => {
                const half: u64 = @as(u64, raw[0]) | (@as(u64, raw[1]) << 8);
                r.lo = half * 0x0001000100010001;
                r.hi = r.lo;
            },
            9 => {
                var w: u64 = 0;
                for (0..4) |j| w |= @as(u64, raw[j]) << @intCast(j * 8);
                r.lo = w | (w << 32);
                r.hi = r.lo;
            },
            10 => {
                for (0..8) |i| r.lo |= @as(u64, raw[i]) << @intCast(i * 8);
                r.hi = r.lo;
            },
            92 => {
                for (0..4) |i| r.lo |= @as(u64, raw[i]) << @intCast(i * 8);
            },
            93 => {
                for (0..8) |i| r.lo |= @as(u64, raw[i]) << @intCast(i * 8);
            },
            else => {},
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub == 12) {
        if (@as(u64, sp.*) >= stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
        stack[sp.*] = .{ .lo = ins.a, .hi = ins.b };
        sp.* += 1;
        return OK;
    }
    const ternary = sub == 82 or (sub >= 261 and sub <= 268) or sub == 275;
    const shift_op = sub == 107 or sub == 108 or sub == 109 or sub == 139 or sub == 140 or sub == 141 or sub == 171 or sub == 172 or sub == 173 or sub == 203 or sub == 204 or sub == 205;
    const unary = sub == 77 or sub == 83 or sub == 94 or sub == 95 or sub == 96 or sub == 97 or sub == 98 or sub == 99 or sub == 100 or (sub >= 103 and sub <= 106) or sub == 116 or sub == 117 or sub == 122 or (sub >= 124 and sub <= 129) or sub == 131 or sub == 132 or (sub >= 135 and sub <= 138) or sub == 148 or sub == 160 or sub == 161 or sub == 163 or sub == 164 or (sub >= 167 and sub <= 170) or sub == 192 or sub == 193 or sub == 195 or sub == 196 or (sub >= 199 and sub <= 202) or sub == 224 or sub == 225 or sub == 227 or sub == 236 or sub == 237 or sub == 239 or ((sub >= 248 and sub <= 255) or (sub >= 257 and sub <= 260));
    const splat = sub >= 15 and sub <= 20;
    const extract = sub == 21 or sub == 22 or sub == 24 or sub == 25 or sub == 27 or sub == 29 or sub == 31 or sub == 33;
    const replace = sub == 23 or sub == 26 or sub == 28 or sub == 30 or sub == 32 or sub == 34;
    const simd_sp_need: u32 = if (ternary) 3 else if (unary or splat or extract) 1 else 2;
    if (sp.* < simd_sp_need) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    var a = V{};
    var b = V{};
    var cv = V{};
    if (ternary) {
        cv = stack[sp.* - 1];
        b = stack[sp.* - 2];
        a = stack[sp.* - 3];
        sp.* -= 2;
    } else if (unary or splat or extract) {
        a = stack[sp.* - 1];
    } else {
        b = stack[sp.* - 1];
        a = stack[sp.* - 2];
        sp.* -= 1;
    }
    var r = V{};
    if (splat) {
        switch (sub) {
            15 => {
                r.lo = (a.lo & 0xff) * 0x0101010101010101;
                r.hi = r.lo;
            },
            16 => {
                r.lo = (a.lo & 0xffff) * 0x0001000100010001;
                r.hi = r.lo;
            },
            17, 19 => {
                const w = a.lo & 0xffffffff;
                r.lo = w | (w << 32);
                r.hi = r.lo;
            },
            else => {
                r.lo = a.lo;
                r.hi = a.lo;
            },
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (extract) {
        const lane_max: u64 = switch (sub) {
            21, 22 => 16,
            24, 25 => 8,
            27, 31 => 4,
            else => 2,
        };
        if (ins.a >= lane_max) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        const size: u32 = switch (sub) {
            21, 22 => 1,
            24, 25 => 2,
            27, 31 => 4,
            else => 8,
        };
        const x = laneGet(a, size, @truncate(ins.a));
        r = switch (sub) {
            21 => vI32(@as(i8, @bitCast(@as(u8, @truncate(x))))),
            24 => vI32(@as(i16, @bitCast(@as(u16, @truncate(x))))),
            22, 25, 27, 31 => .{ .lo = x & 0xffffffff },
            else => .{ .lo = x },
        };
        stack[sp.* - 1] = r;
        return OK;
    }
    if (replace) {
        const lane_max: u64 = switch (sub) {
            23 => 16,
            26 => 8,
            28, 32 => 4,
            else => 2,
        };
        if (ins.a >= lane_max) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        const size: u32 = switch (sub) {
            23 => 1,
            26 => 2,
            28, 32 => 4,
            else => 8,
        };
        r = a;
        laneSet(&r, size, @truncate(ins.a), b.lo);
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub == 13) {
        for (0..16) |i| {
            const lane: u8 = if (i < 8) @truncate(ins.a >> @intCast(i * 8)) else @truncate(ins.b >> @intCast((i - 8) * 8));
            if (lane >= 32) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const byte: u64 = if (lane < 16) laneGet(a, 1, lane) else laneGet(b, 1, lane - 16);
            laneSet(&r, 1, @intCast(i), byte);
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub == 14 or sub == 256) {
        for (0..16) |i| {
            const idx = laneGet(b, 1, @intCast(i));
            const byte: u64 = if (idx < 16) laneGet(a, 1, @intCast(idx)) else 0;
            laneSet(&r, 1, @intCast(i), byte);
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub == 77) {
        stack[sp.* - 1] = .{ .lo = ~a.lo, .hi = ~a.hi };
        return OK;
    }
    if (sub >= 78 and sub <= 81) {
        stack[sp.* - 1] = switch (sub) {
            78 => .{ .lo = a.lo & b.lo, .hi = a.hi & b.hi },
            79 => .{ .lo = a.lo & ~b.lo, .hi = a.hi & ~b.hi },
            80 => .{ .lo = a.lo | b.lo, .hi = a.hi | b.hi },
            else => .{ .lo = a.lo ^ b.lo, .hi = a.hi ^ b.hi },
        };
        return OK;
    }
    if (sub == 82 or (sub >= 265 and sub <= 268)) {
        stack[sp.* - 1] = .{ .lo = (a.lo & cv.lo) | (b.lo & ~cv.lo), .hi = (a.hi & cv.hi) | (b.hi & ~cv.hi) };
        return OK;
    }
    if (sub == 83) {
        stack[sp.* - 1] = vI32(if (a.lo != 0 or a.hi != 0) 1 else 0);
        return OK;
    }
    if (sub == 94) {
        for (0..2) |i| {
            const d: f64 = @bitCast(laneGet(a, 8, @intCast(i)));
            laneSet(&r, 4, @intCast(i), @as(u32, @bitCast(@as(f32, @floatCast(d)))));
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub == 95) {
        for (0..2) |i| {
            const f: f32 = @bitCast(@as(u32, @truncate(laneGet(a, 4, @intCast(i)))));
            laneSet(&r, 8, @intCast(i), @bitCast(@as(f64, f)));
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    const cmp_size: u32 = if (sub >= 35 and sub <= 44) 1 else if (sub >= 45 and sub <= 54) 2 else if (sub >= 55 and sub <= 64) 4 else 0;
    if (cmp_size != 0) {
        const base: u32 = if (cmp_size == 1) 35 else if (cmp_size == 2) 45 else 55;
        const kind = sub - base;
        const n = 16 / cmp_size;
        for (0..n) |i| {
            const av = laneGet(a, cmp_size, @intCast(i));
            const bv = laneGet(b, cmp_size, @intCast(i));
            const as = laneSigned(av, cmp_size);
            const bs = laneSigned(bv, cmp_size);
            const ok = switch (kind) {
                0 => av == bv,
                1 => av != bv,
                2 => as < bs,
                3 => av < bv,
                4 => as > bs,
                5 => av > bv,
                6 => as <= bs,
                7 => av <= bv,
                8 => as >= bs,
                else => av >= bv,
            };
            laneSet(&r, cmp_size, @intCast(i), if (ok) ~@as(u64, 0) else 0);
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub >= 65 and sub <= 76) {
        const is64 = sub >= 71;
        const kind = sub - (if (is64) @as(u32, 71) else @as(u32, 65));
        const n: u32 = if (is64) 2 else 4;
        const size: u32 = if (is64) 8 else 4;
        for (0..n) |i| {
            const av: f64 = if (is64) @bitCast(laneGet(a, 8, @intCast(i))) else @as(f32, @bitCast(@as(u32, @truncate(laneGet(a, 4, @intCast(i))))));
            const bv: f64 = if (is64) @bitCast(laneGet(b, 8, @intCast(i))) else @as(f32, @bitCast(@as(u32, @truncate(laneGet(b, 4, @intCast(i))))));
            const ok = switch (kind) {
                0 => av == bv,
                1 => av != bv,
                2 => av < bv,
                3 => av > bv,
                4 => av <= bv,
                else => av >= bv,
            };
            laneSet(&r, size, @intCast(i), if (ok) ~@as(u64, 0) else 0);
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub >= 214 and sub <= 219) {
        for (0..2) |i| {
            const av: i64 = @bitCast(laneGet(a, 8, @intCast(i)));
            const bv: i64 = @bitCast(laneGet(b, 8, @intCast(i)));
            const ok = switch (sub) {
                214 => av == bv,
                215 => av != bv,
                216 => av < bv,
                217 => av > bv,
                218 => av <= bv,
                else => av >= bv,
            };
            laneSet(&r, 8, @intCast(i), if (ok) ~@as(u64, 0) else 0);
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (shift_op) {
        const size: u32 = if (sub <= 109) 1 else if (sub <= 141) 2 else if (sub <= 173) 4 else 8;
        const base: u32 = if (size == 1) 107 else if (size == 2) 139 else if (size == 4) 171 else 203;
        const kind = sub - base;
        const amount: u32 = @truncate(b.lo & 0xffffffff);
        const bits = size * 8;
        const sh = amount % bits;
        const n = 16 / size;
        for (0..n) |i| {
            const av = laneGet(a, size, @intCast(i));
            const mask: u64 = if (size >= 8) ~@as(u64, 0) else (@as(u64, 1) << @intCast(bits)) - 1;
            const rv: u64 = switch (kind) {
                0 => (av << @intCast(sh)) & mask,
                1 => @bitCast(laneSigned(av, size) >> @intCast(sh)),
                else => av >> @intCast(sh),
            };
            laneSet(&r, size, @intCast(i), rv & mask);
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub == 99 or sub == 100 or sub == 131 or sub == 132 or sub == 163 or sub == 164 or sub == 195 or sub == 196) {
        const size: u32 = if (sub <= 100) 1 else if (sub <= 132) 2 else if (sub <= 164) 4 else 8;
        const n = 16 / size;
        const is_mask = sub == 100 or sub == 132 or sub == 164 or sub == 196;
        var result: u32 = if (is_mask) 0 else 1;
        for (0..n) |i| {
            const av = laneGet(a, size, @intCast(i));
            const sign = (av >> @intCast(size * 8 - 1)) & 1;
            if (is_mask) {
                result |= @as(u32, @truncate(sign)) << @intCast(i);
            } else if (av == 0) {
                result = 0;
            }
        }
        stack[sp.* - 1] = .{ .lo = result };
        return OK;
    }
    if (sub == 101 or sub == 102 or sub == 133 or sub == 134) {
        const src_size: u32 = if (sub <= 102) 2 else 4;
        const dst_size: u32 = src_size / 2;
        const n = 16 / src_size;
        for (0..n) |i| {
            const av = laneSigned(laneGet(a, src_size, @intCast(i)), src_size);
            const bv = laneSigned(laneGet(b, src_size, @intCast(i)), src_size);
            const signed = sub == 101 or sub == 133;
            laneSet(&r, dst_size, @intCast(i), if (signed) satSigned(av, dst_size) else satUnsignedFromSigned(av, dst_size));
            laneSet(&r, dst_size, @intCast(n + i), if (signed) satSigned(bv, dst_size) else satUnsignedFromSigned(bv, dst_size));
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if ((sub >= 135 and sub <= 138) or (sub >= 167 and sub <= 170) or (sub >= 199 and sub <= 202)) {
        const dst_size: u32 = if (sub <= 138) 2 else if (sub <= 170) 4 else 8;
        const src_size = dst_size / 2;
        const rel = sub - (if (dst_size == 2) @as(u32, 135) else if (dst_size == 4) @as(u32, 167) else @as(u32, 199));
        const high = rel == 1 or rel == 3;
        const signed = rel < 2;
        const n = 16 / dst_size;
        for (0..n) |i| {
            const src_idx: u32 = @intCast(if (high) n + i else i);
            const av = laneGet(a, src_size, src_idx);
            const x: u64 = if (signed) @bitCast(laneSigned(av, src_size)) else av;
            laneSet(&r, dst_size, @intCast(i), x);
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub >= 124 and sub <= 127) {
        const dst_size: u32 = if (sub <= 125) 2 else 4;
        const src_size = dst_size / 2;
        const signed = sub == 124 or sub == 126;
        const n = 16 / dst_size;
        for (0..n) |i| {
            const x0 = laneGet(a, src_size, @intCast(i * 2));
            const x1 = laneGet(a, src_size, @intCast(i * 2 + 1));
            const sum: i64 = if (signed) laneSigned(x0, src_size) + laneSigned(x1, src_size) else @intCast(x0 + x1);
            laneSet(&r, dst_size, @intCast(i), @bitCast(sum));
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if ((sub >= 156 and sub <= 159) or (sub >= 188 and sub <= 191) or (sub >= 220 and sub <= 223)) {
        const dst_size: u32 = if (sub <= 159) 2 else if (sub <= 191) 4 else 8;
        const src_size = dst_size / 2;
        const rel = sub - (if (dst_size == 2) @as(u32, 156) else if (dst_size == 4) @as(u32, 188) else @as(u32, 220));
        const high = rel == 1 or rel == 3;
        const signed = rel < 2;
        const n = 16 / dst_size;
        for (0..n) |i| {
            const src_idx: u32 = @intCast(if (high) n + i else i);
            const av = laneGet(a, src_size, src_idx);
            const bv = laneGet(b, src_size, src_idx);
            const prod: i128 = if (signed) @as(i128, laneSigned(av, src_size)) * @as(i128, laneSigned(bv, src_size)) else @as(i128, @intCast(av)) * @as(i128, @intCast(bv));
            laneSet(&r, dst_size, @intCast(i), @truncate(@as(u128, @bitCast(prod))));
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub == 186) {
        for (0..4) |i| {
            var sum: i32 = 0;
            for (0..2) |j| {
                const av = laneSigned(laneGet(a, 2, @intCast(i * 2 + j)), 2);
                const bv = laneSigned(laneGet(b, 2, @intCast(i * 2 + j)), 2);
                sum +%= @intCast(av * bv);
            }
            laneSet(&r, 4, @intCast(i), @as(u32, @bitCast(sum)));
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub == 130 or sub == 273) {
        for (0..8) |i| {
            const av = laneSigned(laneGet(a, 2, @intCast(i)), 2);
            const bv = laneSigned(laneGet(b, 2, @intCast(i)), 2);
            const prod = av * bv;
            const rounded = (prod + (1 << 14)) >> 15;
            laneSet(&r, 2, @intCast(i), satSigned(rounded, 2));
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub == 274 or sub == 275) {
        for (0..8) |i| {
            var sum: i64 = 0;
            for (0..2) |j| {
                const av = laneSigned(laneGet(a, 1, @intCast(i * 2 + j)), 1);
                const bv = laneSigned(laneGet(b, 1, @intCast(i * 2 + j)), 1);
                sum += av * bv;
            }
            if (sub == 274) {
                laneSet(&r, 2, @intCast(i), satSigned(sum, 2));
            }
        }
        if (sub == 275) {
            for (0..4) |i| {
                var sum: i64 = laneSigned(laneGet(cv, 4, @intCast(i)), 4);
                for (0..4) |j| {
                    const av = laneSigned(laneGet(a, 1, @intCast(i * 4 + j)), 1);
                    const bv = laneSigned(laneGet(b, 1, @intCast(i * 4 + j)), 1);
                    sum += av * bv;
                }
                laneSet(&r, 4, @intCast(i), @as(u32, @bitCast(@as(i32, @truncate(sum)))));
            }
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    const int_size: u32 = if (sub >= 96 and sub <= 123) 1 else if (sub >= 128 and sub <= 155) 2 else if (sub >= 160 and sub <= 191) 4 else if (sub >= 192 and sub <= 223) 8 else 0;
    if (int_size != 0 and !(sub >= 103 and sub <= 106) and sub != 116 and sub != 117 and sub != 122 and sub != 148) {
        const base: u32 = if (int_size == 1) 96 else if (int_size == 2) 128 else if (int_size == 4) 160 else 192;
        const rel = sub - base;
        const n = 16 / int_size;
        const mask: u64 = if (int_size >= 8) ~@as(u64, 0) else (@as(u64, 1) << @intCast(int_size * 8)) - 1;
        for (0..n) |i| {
            const av = laneGet(a, int_size, @intCast(i));
            const bv = laneGet(b, int_size, @intCast(i));
            const as = laneSigned(av, int_size);
            const bs = laneSigned(bv, int_size);
            const rv: u64 = switch (rel) {
                0 => if (as < 0) @bitCast(-%as) else av,
                1 => @bitCast(-%as),
                2 => if (int_size == 1) @popCount(@as(u8, @truncate(av))) else av,
                14 => (av +% bv) & mask,
                15 => satSigned(as + bs, int_size),
                16 => satUnsignedFromSigned(@as(i64, @intCast(av)) + @as(i64, @intCast(bv)), int_size),
                17 => (av -% bv) & mask,
                18 => satSigned(as - bs, int_size),
                19 => if (av >= bv) av - bv else 0,
                21 => (av *% bv) & mask,
                22 => @bitCast(if (as < bs) as else bs),
                23 => if (av < bv) av else bv,
                24 => @bitCast(if (as > bs) as else bs),
                25 => if (av > bv) av else bv,
                27 => (av + bv + 1) >> 1,
                else => av,
            };
            laneSet(&r, int_size, @intCast(i), rv & mask);
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if ((sub >= 103 and sub <= 106) or (sub >= 224 and sub <= 235) or (sub >= 248 and sub <= 251) or sub == 257 or sub == 258 or sub == 261 or sub == 262 or sub == 269 or sub == 270) {
        for (0..4) |i| {
            const af: f32 = @bitCast(@as(u32, @truncate(laneGet(a, 4, @intCast(i)))));
            const bf: f32 = @bitCast(@as(u32, @truncate(laneGet(b, 4, @intCast(i)))));
            const cf: f32 = @bitCast(@as(u32, @truncate(laneGet(cv, 4, @intCast(i)))));
            var ok = true;
            const rv: u64 = switch (sub) {
                103 => @as(u32, @bitCast(@ceil(af))),
                104 => @as(u32, @bitCast(@floor(af))),
                105 => @as(u32, @bitCast(@trunc(af))),
                106 => @as(u32, @bitCast(nearestEven(f32, af))),
                224 => laneGet(a, 4, @intCast(i)) & 0x7fffffff,
                225 => laneGet(a, 4, @intCast(i)) ^ 0x80000000,
                227 => @as(u32, @bitCast(@sqrt(af))),
                228 => @as(u32, @bitCast(af + bf)),
                229 => @as(u32, @bitCast(af - bf)),
                230 => @as(u32, @bitCast(af * bf)),
                231 => @as(u32, @bitCast(af / bf)),
                232, 269 => @as(u32, @bitCast(floatMin(f32, af, bf))),
                233, 270 => @as(u32, @bitCast(floatMax(f32, af, bf))),
                234 => @as(u32, @bitCast(if (bf < af) bf else af)),
                235 => @as(u32, @bitCast(if (af < bf) bf else af)),
                248, 257 => @as(u32, @bitCast(truncToInt(i32, af, true, &ok))),
                249, 258 => truncToInt(u32, af, true, &ok),
                250 => @as(u32, @bitCast(@as(f32, @floatFromInt(@as(i32, @bitCast(@as(u32, @truncate(laneGet(a, 4, @intCast(i)))))))))),
                251 => @as(u32, @bitCast(@as(f32, @floatFromInt(@as(u32, @truncate(laneGet(a, 4, @intCast(i)))))))),
                261 => @as(u32, @bitCast(@mulAdd(f32, af, bf, cf))),
                262 => @as(u32, @bitCast(@mulAdd(f32, -af, bf, cf))),
                else => 0,
            };
            laneSet(&r, 4, @intCast(i), rv);
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    if (sub == 116 or sub == 117 or sub == 122 or sub == 148 or (sub >= 236 and sub <= 247) or (sub >= 252 and sub <= 255) or sub == 259 or sub == 260 or sub == 263 or sub == 264 or sub == 271 or sub == 272) {
        for (0..2) |i| {
            const ad: f64 = @bitCast(laneGet(a, 8, @intCast(i)));
            const bd: f64 = @bitCast(laneGet(b, 8, @intCast(i)));
            const cd: f64 = @bitCast(laneGet(cv, 8, @intCast(i)));
            const low32 = laneGet(a, 4, @intCast(i));
            var ok = true;
            const rv: u64 = switch (sub) {
                116 => @bitCast(@ceil(ad)),
                117 => @bitCast(@floor(ad)),
                122 => @bitCast(@trunc(ad)),
                148 => @bitCast(nearestEven(f64, ad)),
                236 => laneGet(a, 8, @intCast(i)) & 0x7fffffffffffffff,
                237 => laneGet(a, 8, @intCast(i)) ^ 0x8000000000000000,
                239 => @bitCast(@sqrt(ad)),
                240 => @bitCast(ad + bd),
                241 => @bitCast(ad - bd),
                242 => @bitCast(ad * bd),
                243 => @bitCast(ad / bd),
                244, 271 => @bitCast(floatMin(f64, ad, bd)),
                245, 272 => @bitCast(floatMax(f64, ad, bd)),
                246 => @bitCast(if (bd < ad) bd else ad),
                247 => @bitCast(if (ad < bd) bd else ad),
                252, 259 => @as(u32, @bitCast(truncToInt(i32, ad, true, &ok))),
                253, 260 => truncToInt(u32, ad, true, &ok),
                254 => @bitCast(@as(f64, @floatFromInt(@as(i32, @bitCast(@as(u32, @truncate(low32))))))),
                255 => @bitCast(@as(f64, @floatFromInt(@as(u32, @truncate(low32))))),
                263 => @bitCast(@mulAdd(f64, ad, bd, cd)),
                264 => @bitCast(@mulAdd(f64, -ad, bd, cd)),
                else => 0,
            };
            if (sub == 252 or sub == 253 or sub == 259 or sub == 260) {
                laneSet(&r, 4, @intCast(i), rv);
            } else {
                laneSet(&r, 8, @intCast(i), rv);
            }
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    return setTrap(inst, TRAP_UNREACHABLE, "unsupported SIMD instruction");
}
fn gcDefault(ft: FieldType) V {
    if (isRefType(ft.type)) return .{ .lo = 0xffffffffffffffff };
    return .{};
}
pub const HOST_ROOT_MAX: u32 = 65536;
pub const HOST_SLOT_MAX: usize = 16777216;
fn gcRootSlotCount(root: *const GcRoot) ?usize {
    var total: usize = 0;
    const parts = [_]usize{ root.n1, root.nw1, root.cap2, root.frame_nlocals, root.exc_saved_n };
    for (parts) |part| {
        if (part > HOST_SLOT_MAX or total > HOST_SLOT_MAX - part) return null;
        total += part;
    }
    return total;
}
fn gcPushRootInternal(inst: *Instance, root: *GcRoot) bool {
    if (root.in_list) return root.owner == inst;
    root.owner = inst;
    if (root.exc_saved != null and inst.exc_saved_root_count != 0xffffffff) inst.exc_saved_root_count += 1;
    root.prev = null;
    root.next = inst.gc_roots;
    if (inst.gc_roots) |head| head.prev = root;
    inst.gc_roots = root;
    root.in_list = true;
    return true;
}
pub fn gcPushRootChecked(inst: *Instance, root: *GcRoot) bool {
    if (root.in_list) return root.owner == inst;
    if (root.owned) return false;
    const slots = gcRootSlotCount(root) orelse return false;
    if (root.host) {
        if (inst.host_root_count >= HOST_ROOT_MAX) return false;
        if (slots > HOST_SLOT_MAX - @min(inst.host_slot_total, HOST_SLOT_MAX)) return false;
    }
    if (!gcPushRootInternal(inst, root)) return false;
    if (root.host) {
        inst.host_root_count += 1;
        inst.host_slot_total += slots;
        root.host_slots_registered = slots;
    }
    return true;
}
pub fn gcPushRoot(inst: *Instance, root: *GcRoot) void {
    _ = gcPushRootChecked(inst, root);
}
const RootKinds = struct { ptr: [*]const u8, len: usize };
fn rootV2Kinds(r: *const GcRoot) ?RootKinds {
    if (r.v2_kinds) |k| return .{ .ptr = k, .len = r.cap2 };
    const base = r.v2_kind_base orelse return null;
    const offsets = r.v2_kind_offsets orelse return null;
    const pc_ptr = r.v2_pc_ptr orelse return null;
    const idx = pc_ptr.*;
    if (r.v2_kind_ncode == 0 or idx >= r.v2_kind_ncode) return null;
    const off = offsets[idx];
    const next_off = offsets[idx + 1];
    if (next_off < off) return null;
    return .{ .ptr = base + off, .len = next_off - off };
}
pub fn gcRootsBlockMove(inst: *const Instance) bool {
    var root = inst.gc_roots;
    var guard: usize = 0;
    while (root) |r| {
        guard += 1;
        if (guard > 1048576) return true;
        if (!r.host or r.pin or r.frame_ptr_ptr != null) return true;
        root = r.next;
    }
    return false;
}
pub fn gcRegisterHostSlots(inst: *Instance, slots: ?[*]u64, n: usize, pin: bool) ?*GcRoot {
    if (inst.gc_collecting or slots == null or n == 0 or n > HOST_SLOT_MAX or inst.host_root_count >= HOST_ROOT_MAX or n > HOST_SLOT_MAX - @min(inst.host_slot_total, HOST_SLOT_MAX)) return null;
    const root = abi.create(GcRoot) orelse return null;
    root.w1 = slots;
    root.nw1 = n;
    root.host = true;
    root.pin = pin;
    root.owned = true;
    root.host_slots_registered = n;
    inst.host_root_count += 1;
    inst.host_slot_total += n;
    _ = gcPushRootInternal(inst, root);
    return root;
}
pub fn gcRegisterHostSlotsTyped(inst: *Instance, slots: ?[*]u64, n: usize, pin: bool, types: ?[*]const u8, heaps: ?[*]const i32) ?*GcRoot {
    if (types == null) return gcRegisterHostSlots(inst, slots, n, pin);
    if (inst.gc_collecting or slots == null or n == 0 or n > HOST_SLOT_MAX or inst.host_root_count >= HOST_ROOT_MAX or n > HOST_SLOT_MAX - @min(inst.host_slot_total, HOST_SLOT_MAX)) return null;
    const root = abi.create(GcRoot) orelse return null;
    const tcopy = allocArray(u8, n) orelse {
        c.free(root);
        return null;
    };
    _ = c.memcpy(tcopy, types.?, n);
    var hcopy: ?[*]i32 = null;
    if (heaps) |hh| {
        hcopy = allocArray(i32, n) orelse {
            c.free(tcopy);
            c.free(root);
            return null;
        };
        _ = c.memcpy(hcopy.?, hh, n * @sizeOf(i32));
    }
    root.w1 = slots;
    root.nw1 = n;
    root.w1_types = tcopy;
    root.w1_heaps = hcopy;
    root.host = true;
    root.pin = pin;
    root.owned = true;
    root.host_slots_registered = n;
    inst.host_root_count += 1;
    inst.host_slot_total += n;
    _ = gcPushRootInternal(inst, root);
    return root;
}
pub fn gcUnregisterHostSlots(inst: *Instance, root: ?*GcRoot) bool {
    const target = root orelse return false;
    if (inst.gc_collecting or !target.owned or !target.in_list or target.owner != inst) return false;
    if (inst.host_root_count > 0) inst.host_root_count -= 1;
    inst.host_slot_total -= @min(inst.host_slot_total, target.host_slots_registered);
    _ = gcPopRootInternal(inst, target);
    c.free(@constCast(target.w1_types));
    c.free(@ptrCast(@constCast(target.w1_heaps)));
    c.free(target);
    return true;
}
fn gcPopRootInternal(inst: *Instance, root: *GcRoot) bool {
    if (!root.in_list or root.owner != inst) return false;
    if (root.prev) |pv| {
        pv.next = root.next;
    } else if (inst.gc_roots == root) {
        inst.gc_roots = root.next;
    }
    if (root.next) |nx| nx.prev = root.prev;
    root.next = null;
    root.prev = null;
    root.in_list = false;
    root.owner = null;
    if (root.exc_saved != null and inst.exc_saved_root_count > 0) inst.exc_saved_root_count -= 1;
    if (root.host and !root.owned and root.host_slots_registered > 0) {
        if (inst.host_root_count > 0) inst.host_root_count -= 1;
        inst.host_slot_total -= @min(inst.host_slot_total, root.host_slots_registered);
        root.host_slots_registered = 0;
    }
    return true;
}
pub fn gcPopRootChecked(inst: *Instance, root: *GcRoot) bool {
    if (root.owned) return false;
    return gcPopRootInternal(inst, root);
}
pub fn gcPopRoot(inst: *Instance, root: *GcRoot) void {
    _ = gcPopRootChecked(inst, root);
}

const ExcMarkCtx = struct {
    inst: *Instance,
    work: [*]*Exc,
    capwork: usize = 0,
    nwork: usize = 0,
    overflow: bool = false,
    fn markWord(self: *ExcMarkCtx, word: u64) void {
        const e = excChecked(self.inst, word) orelse return;
        if (e.marked) return;
        e.marked = true;
        if (self.nwork < self.capwork) {
            self.work[self.nwork] = e;
            self.nwork += 1;
        } else {
            self.overflow = true;
        }
    }
    fn markV(self: *ExcMarkCtx, arr: ?[*]V, n: usize) void {
        const a = arr orelse return;
        for (0..n) |i| self.markWord(a[i].lo);
    }
    fn markVTyped(self: *ExcMarkCtx, arr: ?[*]V, n: usize, types: ?[*]const u8) void {
        const a = arr orelse return;
        const ts = types orelse {
            self.markV(arr, n);
            return;
        };
        for (0..n) |i| {
            if (ts[i] == VT_EXNREF) self.markWord(a[i].lo);
        }
    }
    fn markVKinds(self: *ExcMarkCtx, arr: ?[*]V, n: usize, kinds: RootKinds) void {
        const a = arr orelse return;
        const typed_n = @min(n, kinds.len);
        for (0..typed_n) |i| {
            if (kinds.ptr[i] == 2) self.markWord(a[i].lo);
        }
        if (n > typed_n) self.markV(a + typed_n, n - typed_n);
    }
    fn markWordsTyped(self: *ExcMarkCtx, arr: ?[*]u64, n: usize, types: ?[*]const u8) void {
        const a = arr orelse return;
        const ts = types orelse {
            for (0..n) |i| self.markWord(a[i]);
            return;
        };
        for (0..n) |i| {
            if (ts[i] == VT_EXNREF) self.markWord(a[i]);
        }
    }
};
fn excSweepAllowed(inst: *const Instance) bool {
    if (inst.jit_compiled == 0) return true;
    if (!inst.exc_saved_registered) return false;
    const active = jitActiveDepth(inst);
    return active == 0 or inst.exc_saved_root_count >= active;
}
fn excMarkRoots(inst: *Instance, work: [*]*Exc, capwork: usize, gc_marked_only: bool, overflow_out: *bool) usize {
    var ctx = ExcMarkCtx{ .inst = inst, .work = work, .capwork = capwork };
    const m = inst.module;
    if (inst.pending_exc) |e| ctx.markWord(excRefBits(e));
    if (m.globals != null) for (0..m.nglobals) |i| {
        if (m.globals.?[i].type == VT_EXNREF and instanceGlobalCellFirst(inst, @intCast(i))) ctx.markWord(instanceGlobalValue(inst, @intCast(i)).lo);
    };
    if (m.tables != null) for (0..m.ntables) |i| {
        if (m.tables.?[i].elem_type == VT_EXNREF and instanceTableCellFirst(inst, @intCast(i))) ctx.markWord(instanceTableFill(inst, @intCast(i)).lo);
    };
    if (inst.elem_values != null and m.elems != null) {
        const all = inst.elem_values.?;
        for (0..m.nelems) |i| {
            if (m.elems.?[i].elem_type != VT_EXNREF) continue;
            if (all[i]) |vals| ctx.markV(vals, m.elems.?[i].nitems);
        }
    }
    if (m.tables != null) for (0..m.ntables) |i| {
        if (m.tables.?[i].elem_type != VT_EXNREF or !instanceTableCellFirst(inst, @intCast(i))) continue;
        if (instanceTableCell(inst, @intCast(i))) |cell| {
            if (cell.data) |arr| ctx.markV(arr, @intCast(@min(cell.len, @min(cell.cap, TABLE_DENSE_MAX))));
        } else if (inst.table_data) |td| {
            if (td[i]) |arr| ctx.markV(arr, @intCast(@min(instanceTableLen(inst, @intCast(i)), if (inst.table_cap) |tc| @min(tc[i], TABLE_DENSE_MAX) else TABLE_DENSE_MAX)));
        }
        if (instanceTableSparse(inst, @intCast(i))) |st| {
            if (!sparseStateOk(st)) continue;
            ctx.markWord(st.fill.lo);
            if (st.entries) |entries| {
                for (0..st.cap) |ei| {
                    if (entries[ei].used) ctx.markWord(entries[ei].val.lo);
                }
            }
        }
    };
    if (inst.tail_args) |ta| {
        if (inst.tail_func >= 0 and @as(u64, @intCast(inst.tail_func)) < m.nfuncs and m.types != null and m.funcs != null and m.funcs.?[@intCast(inst.tail_func)].type_idx < m.ntypes) {
            const tft = m.types.?[m.funcs.?[@intCast(inst.tail_func)].type_idx];
            const tn = @min(@min(inst.tail_nargs, inst.tail_cap), tft.nparams);
            ctx.markVTyped(ta, tn, tft.params);
            if (@min(inst.tail_nargs, inst.tail_cap) > tn) ctx.markV(ta + tn, @min(inst.tail_nargs, inst.tail_cap) - tn);
        } else {
            ctx.markV(ta, @min(inst.tail_nargs, inst.tail_cap));
        }
    }
    var root = inst.gc_roots;
    var root_guard: usize = 0;
    while (root) |r| {
        root_guard += 1;
        if (root_guard > 1048576) break;
        ctx.markVTyped(r.v1, r.n1, r.v1_types);
        const n2: usize = if (r.sp2) |sp| sp.* else if (r.sp2_usize) |sp| sp.* else r.cap2;
        if (r.v2_types == null and rootV2Kinds(r) != null) {
            ctx.markVKinds(r.v2, @min(n2, r.cap2), rootV2Kinds(r).?);
        } else {
            ctx.markVTyped(r.v2, @min(n2, r.cap2), r.v2_types);
        }
        ctx.markWordsTyped(r.w1, r.nw1, r.w1_types);
        if (r.frame_ptr_ptr) |fpp| {
            const frame = fpp.*;
            if (frame != 0) {
                for (0..@min(r.frame_nlocals, 16777216)) |i| {
                    if (r.frame_types) |fts| {
                        if (fts[i] != VT_EXNREF) continue;
                    }
                    const addr_wide: i128 = @as(i128, @intCast(frame)) + r.frame_local_off - @as(i128, @intCast(i)) * 8;
                    if (addr_wide < 0 or addr_wide > @as(i128, @intCast(@as(usize, @bitCast(@as(isize, -1)))))) continue;
                    const addr: usize = @intCast(addr_wide);
                    ctx.markWord(@as(*const u64, @ptrFromInt(addr)).*);
                }
            }
        }
        if (r.ctrl_arr_ptr) |cap| {
            if (r.ctrl_n_ptr) |cnp| {
                for (0..@min(cnp.*, 1048576)) |ci| {
                    if (cap.*[ci].exc) |e| ctx.markWord(excRefBits(e));
                }
            }
        }
        if (r.exc_saved) |saved| {
            for (0..@min(r.exc_saved_n, 16777216)) |si| {
                if (r.exc_saved_valid) |valid| {
                    if (valid[si >> 6] & (@as(u64, 1) << @intCast(si & 63)) == 0) continue;
                }
                ctx.markWord(saved[si]);
            }
        }
        root = r.next;
    }
    var obj = inst.gc_list;
    var obj_guard: usize = 0;
    while (obj) |o| {
        obj_guard += 1;
        if (obj_guard > 268435456) break;
        if (gc_marked_only and !o.marked) {
            obj = o.next;
            continue;
        }
        if (m.typedefs != null and o.type_idx < m.ntypes and o.fields != null) {
            const def = m.typedefs.?[o.type_idx];
            if (def.fields != null and o.kind == 2 and def.nfields >= 1) {
                if (def.fields.?[0].type == VT_EXNREF) ctx.markV(o.fields, o.len);
            } else if (def.fields != null and o.kind == 1 and def.nfields == o.len) {
                for (0..o.len) |fi| {
                    if (def.fields.?[fi].type == VT_EXNREF) ctx.markWord(o.fields.?[fi].lo);
                }
            }
        }
        obj = o.next;
    }
    var wi: usize = 0;
    while (wi < ctx.nwork) : (wi += 1) {
        const e = ctx.work[wi];
        if (e.tag_idx < m.ntags and m.tags != null and m.types != null and m.tags.?[e.tag_idx].type_idx < m.ntypes) {
            const tt = m.types.?[m.tags.?[e.tag_idx].type_idx];
            const na = @min(e.nargs, tt.nparams);
            ctx.markVTyped(e.args, na, tt.params);
            if (e.nargs > na and e.args != null) ctx.markV(e.args.? + na, e.nargs - na);
        } else {
            ctx.markV(e.args, e.nargs);
        }
    }
    overflow_out.* = ctx.overflow;
    return ctx.nwork;
}
fn excListCount(inst: *const Instance) ?usize {
    var count: usize = 0;
    var cur = inst.exc_list;
    while (cur) |e| {
        count += 1;
        if (count > 8388608) return null;
        cur = e.next;
    }
    return count;
}
fn excSlotsTrim(inst: *Instance) void {
    if (inst.exc_slots_cap <= 4096 or inst.exc_slots_cap > 0x20000000 or inst.exc_slots == null) return;
    var highest: usize = 0;
    var any = false;
    const scan_len = @min(inst.exc_slots_len, inst.exc_slots_cap);
    for (0..scan_len) |i| {
        if (inst.exc_slots.?[i] != null) {
            highest = i;
            any = true;
        }
    }
    const need: usize = if (any) highest + 1 else 0;
    var want: usize = 64;
    while (want < need) want *= 2;
    if (want * 2 >= inst.exc_slots_cap) return;
    const nslots = allocArray(?*Exc, want) orelse return;
    const ngens = allocArray(u32, want) orelse {
        c.free(@ptrCast(nslots));
        return;
    };
    const nfree = allocArray(u32, want) orelse {
        c.free(@ptrCast(nslots));
        c.free(@ptrCast(ngens));
        return;
    };
    _ = c.memcpy(@ptrCast(nslots), @ptrCast(inst.exc_slots.?), want * @sizeOf(?*Exc));
    if (inst.exc_slot_gens) |old_gens| _ = c.memcpy(@ptrCast(ngens), @ptrCast(old_gens), want * @sizeOf(u32));
    var nfree_len: usize = 0;
    for (0..need) |i| {
        if (nslots[i] == null and ngens[i] != 0xffffffff) {
            nfree[nfree_len] = @intCast(i);
            nfree_len += 1;
        }
    }
    c.free(@ptrCast(inst.exc_slots));
    c.free(@ptrCast(inst.exc_slot_gens));
    c.free(@ptrCast(inst.exc_free_slots));
    inst.exc_slots = nslots;
    inst.exc_slot_gens = ngens;
    inst.exc_free_slots = nfree;
    inst.exc_slots_cap = want;
    inst.exc_slots_len = need;
    inst.exc_free_cap = want;
    inst.exc_free_len = nfree_len;
}
fn excSweepFree(inst: *Instance) void {
    var prev: ?*Exc = null;
    var kept: usize = 0;
    var cur = inst.exc_list;
    var guard: usize = 0;
    while (cur) |e| {
        guard += 1;
        if (guard > 8388608) break;
        const next = e.next;
        if (e.marked) {
            e.marked = false;
            e.prev = prev;
            prev = e;
            kept += 1;
        } else {
            if (prev) |pv| {
                pv.next = next;
            } else {
                inst.exc_list = next;
            }
            if (next) |nx| nx.prev = prev;
            excSlotRelease(inst, e);
            quarantineExc(inst, e);
        }
        cur = next;
    }
    inst.exc_count = kept;
    excSlotsTrim(inst);
    excIndexRebuild(inst);
    inst.exc_sweep_next = @max(@as(usize, 4096), inst.exc_count *| 2);
}
fn excSweep(inst: *Instance) void {
    const actual = excListCount(inst) orelse return;
    inst.exc_count = actual;
    if (actual <= 1024) {
        excSlotsTrim(inst);
        return;
    }
    const work = allocArray(*Exc, actual) orelse return;
    defer c.free(@ptrCast(work));
    var overflow = false;
    _ = excMarkRoots(inst, work, actual, false, &overflow);
    if (overflow) {
        excClearMarks(inst);
        return;
    }
    excSweepFree(inst);
}
fn excClearMarks(inst: *Instance) void {
    var cur = inst.exc_list;
    var guard: usize = 0;
    while (cur) |e| {
        guard += 1;
        if (guard > 8388608) break;
        e.marked = false;
        cur = e.next;
    }
}
const GcMarkCtx = struct {
    table: [*]?*GcObj,
    mask: usize,
    work: [*]*GcObj,
    nwork: usize = 0,
    capwork: usize,
    wi: usize = 0,
    overflow: bool = false,
    fn lookup(self: *GcMarkCtx, word: u64) ?*GcObj {
        if (word == 0 or word == 0xffffffffffffffff or word & 7 != 0) return null;
        var h: usize = ptrIndexHash(word);
        var probes: usize = 0;
        while (probes <= self.mask) : (probes += 1) {
            const obj = self.table[h & self.mask] orelse return null;
            if (@intFromPtr(obj) == word) return obj;
            h += 1;
        }
        return null;
    }
    fn scanWord(self: *GcMarkCtx, word: u64) void {
        const obj = self.lookup(word) orelse return;
        if (obj.marked) return;
        obj.marked = true;
        if (self.nwork < self.capwork) {
            self.work[self.nwork] = obj;
            self.nwork += 1;
        } else {
            self.overflow = true;
        }
    }
    fn scanV(self: *GcMarkCtx, arr: ?[*]V, n: usize) void {
        const a = arr orelse return;
        for (0..n) |i| self.scanWord(a[i].lo);
    }
    fn scanVTyped(self: *GcMarkCtx, m: *Module, arr: ?[*]V, n: usize, types: ?[*]const u8, heaps: ?[*]const i32) void {
        const a = arr orelse return;
        const ts = types orelse {
            self.scanV(arr, n);
            return;
        };
        for (0..n) |i| {
            const h: i32 = if (heaps) |hh| hh[i] else -1;
            if (gcRefSlotMark(m, ts[i], h)) self.scanWord(a[i].lo);
        }
    }
    fn scanVKinds(self: *GcMarkCtx, arr: ?[*]V, n: usize, kinds: RootKinds) void {
        const a = arr orelse return;
        const typed_n = @min(n, kinds.len);
        for (0..typed_n) |i| {
            if (kinds.ptr[i] == 1) self.scanWord(a[i].lo);
        }
        if (n > typed_n) self.scanV(a + typed_n, n - typed_n);
    }
    fn scanWordsTyped(self: *GcMarkCtx, m: *Module, arr: ?[*]u64, n: usize, types: ?[*]const u8, heaps: ?[*]const i32) void {
        const a = arr orelse return;
        const ts = types orelse {
            for (0..n) |i| self.scanWord(a[i]);
            return;
        };
        for (0..n) |i| {
            const h: i32 = if (heaps) |hh| hh[i] else -1;
            if (gcRefSlotMark(m, ts[i], h)) self.scanWord(a[i]);
        }
    }
};
fn gcProcessWork(inst: *Instance, ctx: *GcMarkCtx) void {
    const m = inst.module;
    while (ctx.wi < ctx.nwork) : (ctx.wi += 1) {
        const obj = ctx.work[ctx.wi];
        var scanned = obj.kind == GC_KIND_EXTERN_BOX;
        if (!scanned and m.typedefs != null and obj.type_idx < m.ntypes) {
            const def = m.typedefs.?[obj.type_idx];
            if (def.fields != null and obj.kind == 2 and def.nfields >= 1) {
                if (gcRefSlotMark(m, def.fields.?[0].type, def.fields.?[0].heap)) ctx.scanV(obj.fields, obj.len);
                scanned = true;
            } else if (def.fields != null and obj.kind == 1 and def.nfields == obj.len) {
                for (0..obj.len) |fi| {
                    if (gcRefSlotMark(m, def.fields.?[fi].type, def.fields.?[fi].heap)) ctx.scanWord(obj.fields.?[fi].lo);
                }
                scanned = true;
            }
        }
        if (!scanned) ctx.scanV(obj.fields, obj.len);
    }
}
fn gcScanExcArgs(inst: *Instance, ctx: *GcMarkCtx, only_marked: bool) void {
    const m = inst.module;
    var exc = inst.exc_list;
    var exc_guard: usize = 0;
    while (exc) |e| {
        exc_guard += 1;
        if (exc_guard > 8388608) break;
        if (!only_marked or e.marked) {
            if (e.tag_idx < m.ntags and m.tags != null and m.types != null and m.tags.?[e.tag_idx].type_idx < m.ntypes) {
                const tt = m.types.?[m.tags.?[e.tag_idx].type_idx];
                const na = @min(e.nargs, tt.nparams);
                for (0..na) |ai| {
                    const ah: i32 = if (tt.params_heap) |h| h[ai] else -1;
                    if (e.args != null and tt.params != null and gcRefSlotMark(m, tt.params.?[ai], ah)) ctx.scanWord(e.args.?[ai].lo);
                }
                if (e.nargs > na and e.args != null) ctx.scanV(e.args.? + na, e.nargs - na);
            } else {
                ctx.scanV(e.args, e.nargs);
            }
        }
        exc = e.next;
    }
}
fn externInternTombstone() ?*GcObj {
    return @ptrFromInt(8);
}
fn externInternOk(inst: *const Instance) bool {
    const cap = inst.extern_intern_cap;
    return cap != 0 and (cap & (cap - 1)) == 0 and cap <= 524288 and inst.extern_intern_keys != null and inst.extern_intern_vals != null and inst.extern_intern_count <= cap and inst.extern_intern_tombs <= cap - inst.extern_intern_count;
}
fn externInternRemove(inst: *Instance, bits: u64, box: *GcObj) void {
    if (inst.extern_intern_pruned) return;
    if (!externInternOk(inst)) return;
    var h: usize = @truncate(mix64(bits ^ inst.extern_intern_seed));
    var probes: usize = 0;
    while (probes < inst.extern_intern_cap) : (probes += 1) {
        const slot = h & (inst.extern_intern_cap - 1);
        const val = inst.extern_intern_vals.?[slot] orelse return;
        if (val == box and inst.extern_intern_keys.?[slot] == bits) {
            inst.extern_intern_vals.?[slot] = externInternTombstone();
            if (inst.extern_intern_count > 0) inst.extern_intern_count -= 1;
            inst.extern_intern_tombs += 1;
            return;
        }
        h += 1;
    }
}
fn externInternPrune(inst: *Instance) void {
    inst.extern_intern_pruned = false;
    inst.extern_intern_dead = 0;
    const vals = inst.extern_intern_vals orelse return;
    if (!externInternOk(inst) or (inst.extern_intern_count == 0 and inst.extern_intern_tombs == 0)) return;
    var live: usize = 0;
    for (0..inst.extern_intern_cap) |ei| {
        if (vals[ei]) |box| {
            if (box != externInternTombstone().? and box.marked) live += 1;
        }
    }
    const dead = inst.extern_intern_count - @min(inst.extern_intern_count, live);
    if (dead == 0 and inst.extern_intern_tombs == 0) return;
    const sparse_table = inst.extern_intern_cap <= 64 or inst.extern_intern_count * 10 <= inst.extern_intern_cap * 2 or inst.extern_intern_tombs * 4 >= inst.extern_intern_cap;
    if (!sparse_table and dead * 4 <= inst.extern_intern_count) return;
    inst.extern_intern_pruned = true;
    if (live == 0) {
        c.free(@ptrCast(inst.extern_intern_keys));
        c.free(@ptrCast(inst.extern_intern_vals));
        inst.extern_intern_keys = null;
        inst.extern_intern_vals = null;
        inst.extern_intern_cap = 0;
        inst.extern_intern_count = 0;
        inst.extern_intern_tombs = 0;
        return;
    }
    var ncap: usize = 64;
    while (live * 10 > ncap * 7) ncap *= 2;
    const nkeys = allocArray(u64, ncap);
    const nvals = if (nkeys != null) allocArray(?*GcObj, ncap) else null;
    if (nkeys == null or nvals == null) {
        c.free(@ptrCast(nkeys));
        c.free(@ptrCast(nvals));
        var tombs: usize = 0;
        for (0..inst.extern_intern_cap) |ei| {
            if (vals[ei]) |box| {
                if (box == externInternTombstone().? or !box.marked) {
                    vals[ei] = externInternTombstone();
                    tombs += 1;
                }
            }
        }
        inst.extern_intern_count = live;
        inst.extern_intern_tombs = tombs;
        return;
    }
    for (0..inst.extern_intern_cap) |ei| {
        if (vals[ei]) |box| {
            if (box == externInternTombstone().? or !box.marked) continue;
            var h: usize = @truncate(mix64(inst.extern_intern_keys.?[ei] ^ inst.extern_intern_seed));
            while (nvals.?[h & (ncap - 1)] != null) h += 1;
            nkeys.?[h & (ncap - 1)] = inst.extern_intern_keys.?[ei];
            nvals.?[h & (ncap - 1)] = box;
        }
    }
    c.free(@ptrCast(inst.extern_intern_keys));
    c.free(@ptrCast(inst.extern_intern_vals));
    inst.extern_intern_keys = nkeys;
    inst.extern_intern_vals = nvals;
    inst.extern_intern_cap = ncap;
    inst.extern_intern_count = live;
    inst.extern_intern_tombs = 0;
}
pub fn gcCollect(inst: *Instance) usize {
    if (inst.gc_collecting) return 0;
    if (excListCount(inst) == null) return 0;
    if (inst.gc_list == null) {
        if (inst.exc_count > inst.exc_sweep_next and excSweepAllowed(inst)) excSweep(inst);
        return 0;
    }
    var count: usize = 0;
    var cur = inst.gc_list;
    while (cur) |o| {
        count += 1;
        if (count > 268435456) return 0;
        o.marked = false;
        cur = o.next;
    }
    inst.gc_objects = count;
    var tcap: usize = 64;
    while (tcap < count * 2 + 16) tcap *= 2;
    if (inst.gc_mark_cap < tcap) {
        const grown = allocArray(?*GcObj, tcap) orelse return 0;
        c.free(@ptrCast(inst.gc_mark_table));
        inst.gc_mark_table = grown;
        inst.gc_mark_cap = tcap;
    }
    const table = inst.gc_mark_table.?;
    _ = c.memset(@ptrCast(table), 0, tcap * @sizeOf(?*GcObj));
    if (inst.gc_mark_work_cap < count) {
        const grown = allocArray(*GcObj, count) orelse return 0;
        c.free(@ptrCast(inst.gc_mark_work));
        inst.gc_mark_work = grown;
        inst.gc_mark_work_cap = count;
    }
    const work = inst.gc_mark_work.?;
    inst.gc_collecting = true;
    defer inst.gc_collecting = false;
    cur = inst.gc_list;
    while (cur) |o| {
        var h: usize = ptrIndexHash(@intFromPtr(o));
        while (table[h & (tcap - 1)] != null) h += 1;
        table[h & (tcap - 1)] = o;
        cur = o.next;
    }
    var ctx = GcMarkCtx{ .table = table, .mask = tcap - 1, .work = work, .capwork = count };
    const m = inst.module;
    if (m.globals != null) for (0..m.nglobals) |i| {
        const g = m.globals.?[i];
        if (gcRefSlotMark(m, g.type, g.heap) and instanceGlobalCellFirst(inst, @intCast(i))) ctx.scanWord(instanceGlobalValue(inst, @intCast(i)).lo);
    };
    if (m.tables != null) for (0..m.ntables) |i| {
        const tab = m.tables.?[i];
        if (gcRefSlotMark(m, tab.elem_type, tab.elem_heap) and instanceTableCellFirst(inst, @intCast(i))) ctx.scanWord(instanceTableFill(inst, @intCast(i)).lo);
    };
    if (inst.elem_values != null and m.elems != null) {
        const all = inst.elem_values.?;
        for (0..m.nelems) |i| {
            const seg = m.elems.?[i];
            if (!gcRefSlotMark(m, seg.elem_type, seg.elem_heap)) continue;
            if (all[i]) |vals| ctx.scanV(vals, seg.nitems);
        }
    }
    if (m.tables != null) for (0..m.ntables) |i| {
        const tab = m.tables.?[i];
        if (!gcRefSlotMark(m, tab.elem_type, tab.elem_heap) or !instanceTableCellFirst(inst, @intCast(i))) continue;
        if (instanceTableCell(inst, @intCast(i))) |cell| {
            if (cell.data) |arr| ctx.scanV(arr, @intCast(@min(cell.len, @min(cell.cap, TABLE_DENSE_MAX))));
        } else if (inst.table_data) |td| {
            if (td[i]) |arr| ctx.scanV(arr, @intCast(@min(instanceTableLen(inst, @intCast(i)), if (inst.table_cap) |tc| @min(tc[i], TABLE_DENSE_MAX) else TABLE_DENSE_MAX)));
        }
        if (instanceTableSparse(inst, @intCast(i))) |st| {
            if (!sparseStateOk(st)) continue;
            ctx.scanV(@ptrCast(&st.fill), 1);
            if (st.entries) |entries| {
                for (0..st.cap) |ei| {
                    if (entries[ei].used) ctx.scanV(@ptrCast(&entries[ei].val), 1);
                }
            }
        }
    };
    if (inst.tail_args) |ta| {
        if (inst.tail_func >= 0 and @as(u64, @intCast(inst.tail_func)) < m.nfuncs and m.types != null and m.funcs != null and m.funcs.?[@intCast(inst.tail_func)].type_idx < m.ntypes) {
            const tft = m.types.?[m.funcs.?[@intCast(inst.tail_func)].type_idx];
            const tn = @min(@min(inst.tail_nargs, inst.tail_cap), tft.nparams);
            ctx.scanVTyped(m, ta, tn, tft.params, tft.params_heap);
            if (@min(inst.tail_nargs, inst.tail_cap) > tn) ctx.scanV(ta + tn, @min(inst.tail_nargs, inst.tail_cap) - tn);
        } else {
            ctx.scanV(ta, @min(inst.tail_nargs, inst.tail_cap));
        }
    }
    var root = inst.gc_roots;
    var root_guard: usize = 0;
    while (root) |r| {
        root_guard += 1;
        if (root_guard > 1048576) break;
        ctx.scanVTyped(m, r.v1, r.n1, r.v1_types, r.v1_heaps);
        const n2: usize = if (r.sp2) |sp| sp.* else if (r.sp2_usize) |sp| sp.* else r.cap2;
        if (r.v2_types == null and rootV2Kinds(r) != null) {
            ctx.scanVKinds(r.v2, @min(n2, r.cap2), rootV2Kinds(r).?);
        } else {
            ctx.scanVTyped(m, r.v2, @min(n2, r.cap2), r.v2_types, r.v2_heaps);
        }
        ctx.scanWordsTyped(m, r.w1, r.nw1, r.w1_types, r.w1_heaps);
        if (r.frame_ptr_ptr) |fpp| {
            const frame = fpp.*;
            if (frame != 0) {
                for (0..@min(r.frame_nlocals, 16777216)) |i| {
                    if (r.frame_types) |fts| {
                        const fh: i32 = if (r.frame_heaps) |hh| hh[i] else -1;
                        if (!gcRefSlotMark(m, fts[i], fh)) continue;
                    }
                    const addr_wide: i128 = @as(i128, @intCast(frame)) + r.frame_local_off - @as(i128, @intCast(i)) * 8;
                    if (addr_wide < 0 or addr_wide > @as(i128, @intCast(@as(usize, @bitCast(@as(isize, -1)))))) continue;
                    const addr: usize = @intCast(addr_wide);
                    const word: u64 = @as(*const u64, @ptrFromInt(addr)).*;
                    ctx.scanWord(word);
                }
            }
        }
        root = r.next;
    }
    gcProcessWork(inst, &ctx);
    gcScanExcArgs(inst, &ctx, false);
    gcProcessWork(inst, &ctx);
    const exc_actual_opt = excListCount(inst);
    const exc_actual = exc_actual_opt orelse 0;
    if (exc_actual_opt != null) inst.exc_count = exc_actual;
    if (exc_actual > 1024 and excSweepAllowed(inst)) {
        if (allocArray(*Exc, exc_actual)) |exc_work| {
            defer c.free(@ptrCast(exc_work));
            var rounds: u32 = 0;
            var converged = false;
            var exc_overflow = false;
            while (rounds < 8) : (rounds += 1) {
                const before_gc = ctx.nwork;
                const new_exc = excMarkRoots(inst, exc_work, exc_actual, true, &exc_overflow);
                if (exc_overflow) break;
                gcScanExcArgs(inst, &ctx, true);
                gcProcessWork(inst, &ctx);
                if (new_exc == 0 and ctx.nwork == before_gc) {
                    converged = true;
                    break;
                }
            }
            if (converged and !exc_overflow) {
                excSweepFree(inst);
            } else {
                excClearMarks(inst);
                gcScanExcArgs(inst, &ctx, false);
                gcProcessWork(inst, &ctx);
            }
        } else {
            gcScanExcArgs(inst, &ctx, false);
            gcProcessWork(inst, &ctx);
        }
    } else {
        gcScanExcArgs(inst, &ctx, false);
        gcProcessWork(inst, &ctx);
    }
    if (ctx.overflow) {
        var oc = inst.gc_list;
        while (oc) |o| {
            o.marked = false;
            oc = o.next;
        }
        excClearMarks(inst);
        return 0;
    }
    externInternPrune(inst);
    var freed: usize = 0;
    var freed_bytes: usize = 0;
    var live_bytes: usize = 0;
    var prev: ?*GcObj = null;
    cur = inst.gc_list;
    while (cur) |o| {
        const next = o.next;
        if (o.marked) {
            o.marked = false;
            live_bytes +|= o.bytes;
            prev = o;
        } else {
            if (prev) |pv| {
                pv.next = next;
            } else {
                inst.gc_list = next;
            }
            freed += 1;
            freed_bytes +|= o.bytes;
            if (o.kind == GC_KIND_EXTERN_BOX and o.interned) {
                o.interned = false;
                if (o.fields != null and o.len >= 1) externInternRemove(inst, o.fields.?[0].lo, o);
                inst.extern_intern_dead +|= 1;
            }
            if (@as(u128, freed) * 4 < count) gcIndexDelete(inst, o);
            if (o.arena) |blk| {
                if (blk.live > 0) blk.live -= 1;
                if (o.alloc_total >= 16 and o.alloc_total <= 8192 and o.alloc_total % 16 == 0) {
                    const cls: usize = o.alloc_total / 16 - 1;
                    o.next = inst.gc_arena_free[cls];
                    inst.gc_arena_free[cls] = o;
                    inst.gc_arena_free_bytes +|= o.alloc_total;
                }
            } else if (o.alloc_total >= 8192 and o.alloc_total <= 262144 and gcArenaBudget(inst) >= 65536 and gcLargeCacheRoom(inst, o.alloc_total)) {
                o.fields = null;
                o.next = inst.gc_large_free;
                inst.gc_large_free = o;
            } else {
                c.free(o);
            }
        }
        cur = next;
    }
    inst.gc_objects = count - freed;
    {
        const budget = gcArenaBudget(inst);
        const cache_limit: usize = if (budget < 65536) 0 else @min(@as(usize, 1048576), @max(@as(usize, 65536), budget / 8));
        var cache_total: usize = 0;
        var link: *?*GcObj = &inst.gc_large_free;
        while (link.*) |o| {
            if (cache_total +| o.alloc_total > cache_limit) {
                link.* = o.next;
                c.free(o);
            } else {
                cache_total +|= o.alloc_total;
                link = &o.next;
            }
        }
    }
    if (inst.gc_mark_cap > 4096 and @as(u128, inst.gc_mark_cap) > @as(u128, tcap) * 4) {
        if (allocArray(?*GcObj, tcap)) |smaller| {
            c.free(@ptrCast(inst.gc_mark_table));
            inst.gc_mark_table = smaller;
            inst.gc_mark_cap = tcap;
        }
    }
    if (inst.gc_mark_work_cap > 4096 and @as(u128, inst.gc_mark_work_cap) > @as(u128, count) * 4 + 64) {
        const want_work: usize = if (count == 0) 64 else count;
        if (allocArray(*GcObj, want_work)) |smaller| {
            c.free(@ptrCast(inst.gc_mark_work));
            inst.gc_mark_work = smaller;
            inst.gc_mark_work_cap = want_work;
        }
    }
    gcArenaCoalesce(inst, false);
    gcArenaTrim(inst);
    inst.gc_bytes = live_bytes;
    inst.gc_collections +|= 1;
    inst.gc_freed_objects +|= freed;
    inst.gc_freed_bytes +|= freed_bytes;
    var next_threshold = live_bytes *| 2;
    if (next_threshold < 65536) next_threshold = 65536;
    if (next_threshold > 67108864 and live_bytes <= 67108864) next_threshold = 67108864;
    if (live_bytes > 67108864) next_threshold = live_bytes +| live_bytes / 2;
    inst.gc_threshold = next_threshold;
    if (!inst.gc_index_valid or (@as(u128, freed) * 4 >= count and count > 0)) gcIndexRebuild(inst);
    if (inst.gc_compact_policy != 0 and inst.depth == 0 and !gcRootsBlockMove(inst) and gcCompactFragmented(inst)) {
        inst.gc_collecting = false;
        _ = gcCompactInner(inst);
    }
    return freed;
}

const GcFwd = struct {
    keys: [*]?*GcObj,
    vals: [*]?*GcObj,
    mask: usize,
    fn lookup(self: *const GcFwd, word: u64) ?*GcObj {
        if (word == 0 or word == 0xffffffffffffffff or word & 7 != 0) return null;
        var h: usize = ptrIndexHash(word);
        var probes: usize = 0;
        while (probes <= self.mask) : (probes += 1) {
            const obj = self.keys[h & self.mask] orelse return null;
            if (@intFromPtr(obj) == word) return self.vals[h & self.mask];
            h += 1;
        }
        return null;
    }
    fn rewrite(self: *const GcFwd, arr: ?[*]V, n: usize) void {
        const a = arr orelse return;
        for (0..n) |i| {
            if (self.lookup(a[i].lo)) |moved| a[i].lo = @intFromPtr(moved);
        }
    }
    fn rewriteTyped(self: *const GcFwd, m: *Module, arr: ?[*]V, n: usize, types: ?[*]const u8, heaps: ?[*]const i32) void {
        const a = arr orelse return;
        const ts = types orelse {
            self.rewrite(arr, n);
            return;
        };
        for (0..n) |i| {
            const h: i32 = if (heaps) |hh| hh[i] else -1;
            if (gcRefSlot(m, ts[i], h)) {
                if (self.lookup(a[i].lo)) |moved| a[i].lo = @intFromPtr(moved);
            }
        }
    }
    fn rewriteKinds(self: *const GcFwd, arr: ?[*]V, n: usize, kinds: RootKinds) void {
        const a = arr orelse return;
        const typed_n = @min(n, kinds.len);
        for (0..typed_n) |i| {
            if (kinds.ptr[i] == 1) {
                if (self.lookup(a[i].lo)) |moved| a[i].lo = @intFromPtr(moved);
            }
        }
        if (n > typed_n) self.rewrite(a + typed_n, n - typed_n);
    }
    fn rewriteWordsTyped(self: *const GcFwd, m: *Module, arr: ?[*]u64, n: usize, types: ?[*]const u8, heaps: ?[*]const i32) void {
        const a = arr orelse return;
        const ts = types orelse {
            for (0..n) |i| {
                if (self.lookup(a[i])) |moved| a[i] = @intFromPtr(moved);
            }
            return;
        };
        for (0..n) |i| {
            const h: i32 = if (heaps) |hh| hh[i] else -1;
            if (gcRefSlot(m, ts[i], h)) {
                if (self.lookup(a[i])) |moved| a[i] = @intFromPtr(moved);
            }
        }
    }
};
pub fn gcCompact(inst: *Instance) usize {
    if (inst.gc_collecting or inst.depth != 0 or gcRootsBlockMove(inst)) return 0;
    _ = gcCollect(inst);
    return gcCompactInner(inst);
}
pub fn gcCompactFragmented(inst: *const Instance) bool {
    if (inst.gc_arena_bytes < 131072) return false;
    if (inst.gc_arena_bytes > gcArenaBudget(inst)) return true;
    return inst.gc_arena_free_bytes *| 2 >= inst.gc_arena_bytes;
}
pub fn gcCompactMaybe(inst: *Instance) usize {
    if (inst.gc_collecting or inst.depth != 0 or gcRootsBlockMove(inst)) return 0;
    const arena_before = inst.gc_arena_bytes;
    _ = gcCollect(inst);
    if (gcCompactFragmented(inst)) _ = gcCompactInner(inst);
    return if (arena_before > inst.gc_arena_bytes) arena_before - inst.gc_arena_bytes else 0;
}
fn gcCompactInner(inst: *Instance) usize {
    var old_blocks: usize = 0;
    var blk = inst.gc_arena_blocks;
    while (blk) |b| {
        old_blocks += 1;
        if (old_blocks > 1048576) return 0;
        blk = b.next;
    }
    if (old_blocks < 2) return 0;
    var live: usize = 0;
    var need_blocks: usize = 1;
    var sim_used: usize = 0;
    var total_nodes: usize = 0;
    var cur = inst.gc_list;
    while (cur) |o| {
        total_nodes += 1;
        if (total_nodes > 268435456) return 0;
        if (o.arena != null and o.alloc_total > 0) {
            if (o.alloc_total > 65536) return 0;
            live += 1;
            const sz: usize = (@as(usize, o.alloc_total) + 15) & ~@as(usize, 15);
            if (sz > 65536) return 0;
            if (sim_used + sz > 65536) {
                need_blocks += 1;
                sim_used = 0;
            }
            sim_used += sz;
        }
        cur = o.next;
    }
    if (live == 0 or need_blocks >= old_blocks) return 0;
    var tcap: usize = 64;
    while (tcap < live * 2 + 16) tcap *= 2;
    const keys = allocArray(?*GcObj, tcap) orelse return 0;
    defer c.free(@ptrCast(keys));
    const vals = allocArray(?*GcObj, tcap) orelse return 0;
    defer c.free(@ptrCast(vals));
    _ = c.memset(@ptrCast(keys), 0, tcap * @sizeOf(?*GcObj));
    _ = c.memset(@ptrCast(vals), 0, tcap * @sizeOf(?*GcObj));
    var fwd = GcFwd{ .keys = keys, .vals = vals, .mask = tcap - 1 };
    var new_head: ?*GcArenaBlock = null;
    var new_tail: ?*GcArenaBlock = null;
    var cur_blk: ?*GcArenaBlock = null;
    var failed = false;
    cur = inst.gc_list;
    while (cur) |o| {
        const next = o.next;
        if (o.arena != null and o.alloc_total > 0 and !failed) {
            const sz: usize = (@as(usize, o.alloc_total) + 15) & ~@as(usize, 15);
            if (cur_blk == null or cur_blk.?.used + sz > 65536) {
                const nb = abi.create(GcArenaBlock) orelse {
                    failed = true;
                    break;
                };
                const base = c.malloc(65536) orelse {
                    c.free(nb);
                    failed = true;
                    break;
                };
                nb.base = @ptrCast(base);
                nb.cap = 65536;
                nb.used = 0;
                nb.live = 0;
                nb.next = null;
                if (new_tail) |t| {
                    t.next = nb;
                } else {
                    new_head = nb;
                }
                new_tail = nb;
                cur_blk = nb;
            }
            const b = cur_blk.?;
            const dst: *GcObj = @ptrCast(@alignCast(b.base.? + b.used));
            _ = c.memcpy(@ptrCast(dst), @ptrCast(o), o.alloc_total);
            dst.arena = b;
            dst.marked = false;
            if (o.fields) |f| {
                if (@intFromPtr(f) < @intFromPtr(o) or @intFromPtr(f) - @intFromPtr(o) > o.alloc_total) {
                    failed = true;
                    break;
                }
                const off = @intFromPtr(f) - @intFromPtr(o);
                dst.fields = @ptrCast(@alignCast(@as([*]u8, @ptrCast(dst)) + off));
            }
            b.used += sz;
            b.live += 1;
            var h: usize = ptrIndexHash(@intFromPtr(o));
            while (keys[h & fwd.mask] != null) h += 1;
            keys[h & fwd.mask] = o;
            vals[h & fwd.mask] = dst;
        }
        cur = next;
    }
    if (failed) {
        var nb = new_head;
        while (nb) |b| {
            const next = b.next;
            c.free(@ptrCast(b.base));
            c.free(b);
            nb = next;
        }
        return 0;
    }
    const m = inst.module;
    if (m.globals != null) for (0..m.nglobals) |i| {
        const g = m.globals.?[i];
        if (!gcRefSlot(m, g.type, g.heap) or !instanceGlobalCellFirst(inst, @intCast(i))) continue;
        if (inst.global_cells) |cells| {
            if (cells[i]) |cell| {
                fwd.rewrite(@ptrCast(&cell.value), 1);
                continue;
            }
        }
        if (inst.globals) |globals| fwd.rewrite(@ptrCast(&globals[i]), 1);
    };
    if (m.tables != null) for (0..m.ntables) |i| {
        const tab = m.tables.?[i];
        if (!gcRefSlot(m, tab.elem_type, tab.elem_heap) or !instanceTableCellFirst(inst, @intCast(i))) continue;
        if (instanceTableCell(inst, @intCast(i))) |cell| {
            fwd.rewrite(@ptrCast(&cell.fill), 1);
        } else if (inst.table_fill) |tf| {
            fwd.rewrite(@ptrCast(&tf[i]), 1);
        }
    };
    if (inst.elem_values != null and m.elems != null) {
        const all = inst.elem_values.?;
        for (0..m.nelems) |i| {
            const seg = m.elems.?[i];
            if (!gcRefSlot(m, seg.elem_type, seg.elem_heap)) continue;
            if (all[i]) |evals| fwd.rewrite(evals, seg.nitems);
        }
    }
    if (m.tables != null) for (0..m.ntables) |i| {
        const tab = m.tables.?[i];
        if (!gcRefSlot(m, tab.elem_type, tab.elem_heap) or !instanceTableCellFirst(inst, @intCast(i))) continue;
        if (instanceTableCell(inst, @intCast(i))) |cell| {
            if (cell.data) |arr| fwd.rewrite(arr, @intCast(@min(cell.len, @min(cell.cap, TABLE_DENSE_MAX))));
        } else if (inst.table_data) |td| {
            if (td[i]) |arr| {
                const tlen = instanceTableLen(inst, @intCast(i));
                fwd.rewrite(arr, @intCast(@min(if (inst.table_cap) |tc| @min(tlen, tc[i]) else tlen, TABLE_DENSE_MAX)));
            }
        }
        if (instanceTableSparse(inst, @intCast(i))) |st| {
            if (!sparseStateOk(st)) continue;
            fwd.rewrite(@ptrCast(&st.fill), 1);
            if (st.entries) |entries| {
                for (0..st.cap) |ei| {
                    if (entries[ei].used) fwd.rewrite(@ptrCast(&entries[ei].val), 1);
                }
            }
        }
    };
    if (inst.tail_args) |ta| {
        const tail_n = @min(inst.tail_nargs, inst.tail_cap);
        if (inst.tail_func >= 0 and @as(u64, @intCast(inst.tail_func)) < m.nfuncs and m.types != null and m.funcs != null and m.funcs.?[@intCast(inst.tail_func)].type_idx < m.ntypes) {
            const tft = m.types.?[m.funcs.?[@intCast(inst.tail_func)].type_idx];
            const tn = @min(tail_n, tft.nparams);
            fwd.rewriteTyped(m, ta, tn, tft.params, tft.params_heap);
            if (tail_n > tn) fwd.rewrite(ta + tn, tail_n - tn);
        } else {
            fwd.rewrite(ta, tail_n);
        }
    }
    if (externInternOk(inst)) {
        const ivals = inst.extern_intern_vals.?;
        for (0..inst.extern_intern_cap) |ei| {
            if (ivals[ei]) |box| {
                if (fwd.lookup(@intFromPtr(box))) |moved| ivals[ei] = moved;
            }
        }
    }
    var exc = inst.exc_list;
    var exc_guard: usize = 0;
    while (exc) |e| {
        exc_guard += 1;
        if (exc_guard > 8388608) break;
        if (e.tag_idx < m.ntags and m.tags != null and m.types != null and m.tags.?[e.tag_idx].type_idx < m.ntypes) {
            const tt = m.types.?[m.tags.?[e.tag_idx].type_idx];
            const na = @min(e.nargs, tt.nparams);
            for (0..na) |ai| {
                const ah: i32 = if (tt.params_heap) |h| h[ai] else -1;
                if (e.args != null and tt.params != null and gcRefSlot(m, tt.params.?[ai], ah)) fwd.rewrite(@ptrCast(&e.args.?[ai]), 1);
            }
        } else {
            fwd.rewrite(e.args, e.nargs);
        }
        exc = e.next;
    }
    var hroot = inst.gc_roots;
    var hroot_guard: usize = 0;
    while (hroot) |r| {
        hroot_guard += 1;
        if (hroot_guard > 1048576) break;
        fwd.rewriteTyped(m, r.v1, r.n1, r.v1_types, r.v1_heaps);
        const hn2: usize = if (r.sp2) |sp| sp.* else if (r.sp2_usize) |sp| sp.* else r.cap2;
        if (r.v2_types == null and rootV2Kinds(r) != null) {
            fwd.rewriteKinds(r.v2, @min(hn2, r.cap2), rootV2Kinds(r).?);
        } else {
            fwd.rewriteTyped(m, r.v2, @min(hn2, r.cap2), r.v2_types, r.v2_heaps);
        }
        fwd.rewriteWordsTyped(m, r.w1, r.nw1, r.w1_types, r.w1_heaps);
        hroot = r.next;
    }
    cur = inst.gc_list;
    while (cur) |o| {
        const node = fwd.lookup(@intFromPtr(o)) orelse o;
        var done = node.kind == GC_KIND_EXTERN_BOX;
        if (!done and m.typedefs != null and node.type_idx < m.ntypes and node.fields != null) {
            const def = m.typedefs.?[node.type_idx];
            if (def.fields != null and node.kind == 2 and def.nfields >= 1) {
                if (gcRefSlot(m, def.fields.?[0].type, def.fields.?[0].heap)) fwd.rewrite(node.fields, node.len);
                done = true;
            } else if (def.fields != null and node.kind == 1 and def.nfields == node.len) {
                for (0..node.len) |fi| {
                    if (gcRefSlot(m, def.fields.?[fi].type, def.fields.?[fi].heap)) fwd.rewrite(@ptrCast(&node.fields.?[fi]), 1);
                }
                done = true;
            }
        }
        if (!done) fwd.rewrite(node.fields, node.len);
        cur = o.next;
    }
    var new_list: ?*GcObj = null;
    var list_tail: ?*GcObj = null;
    cur = inst.gc_list;
    while (cur) |o| {
        const next = o.next;
        const node = fwd.lookup(@intFromPtr(o)) orelse o;
        node.next = null;
        if (list_tail) |t| {
            t.next = node;
        } else {
            new_list = node;
        }
        list_tail = node;
        cur = next;
    }
    inst.gc_list = new_list;
    for (0..512) |cls| inst.gc_arena_free[cls] = null;
    inst.gc_arena_free_bytes = 0;
    const old_bytes = inst.gc_arena_bytes;
    blk = inst.gc_arena_blocks;
    while (blk) |b| {
        const next = b.next;
        c.free(@ptrCast(b.base));
        c.free(b);
        blk = next;
    }
    inst.gc_arena_blocks = new_head;
    inst.gc_arena_cur = new_tail;
    inst.gc_arena_bytes = need_blocks *| 65536;
    gcIndexRebuild(inst);
    return if (old_bytes > inst.gc_arena_bytes) old_bytes - inst.gc_arena_bytes else 0;
}
pub fn gcStats(inst: *const Instance, out: *GcStats) void {
    out.* = .{
        .live_objects = inst.gc_objects,
        .live_bytes = inst.gc_bytes,
        .threshold = inst.gc_threshold,
        .hard_cap = inst.gc_hard_cap,
        .collections = inst.gc_collections,
        .freed_objects = inst.gc_freed_objects,
        .freed_bytes = inst.gc_freed_bytes,
    };
}
fn gcLargeCacheRoom(inst: *const Instance, add: usize) bool {
    const budget = gcArenaBudget(inst);
    const cache_limit: usize = if (budget < 65536) 0 else @min(@as(usize, 1048576), @max(@as(usize, 65536), budget / 8));
    var total: usize = add;
    var n: usize = 0;
    var cur = inst.gc_large_free;
    while (cur) |o| : (cur = o.next) {
        total +|= o.alloc_total;
        n += 1;
        if (n >= 4 or total > cache_limit) return false;
    }
    return total <= cache_limit;
}
fn gcArenaBudget(inst: *const Instance) usize {
    if (inst.gc_arena_budget >= 0) return @intCast(inst.gc_arena_budget);
    if (inst.gc_hard_cap == 0) return 8388608;
    if (inst.gc_hard_cap < 262144) return 0;
    return @min(@as(usize, 8388608), @max(@as(usize, 65536), inst.gc_hard_cap / 4));
}
fn gcFreeSort(slots: [*]*GcObj, lo: usize, hi: usize) void {
    if (hi - lo < 2) return;
    var i = lo;
    var j = hi - 1;
    const pivot = @intFromPtr(slots[lo + (hi - lo) / 2]);
    while (i <= j) {
        while (@intFromPtr(slots[i]) < pivot) i += 1;
        while (@intFromPtr(slots[j]) > pivot) j -= 1;
        if (i <= j) {
            const tmp = slots[i];
            slots[i] = slots[j];
            slots[j] = tmp;
            i += 1;
            if (j == 0) break;
            j -= 1;
        }
    }
    if (j > lo) gcFreeSort(slots, lo, j + 1);
    if (i < hi) gcFreeSort(slots, i, hi);
}
fn gcArenaCoalesce(inst: *Instance, force: bool) void {
    const min_free: usize = if (force) 4096 else if (inst.gc_arena_bytes > gcArenaBudget(inst)) 4096 else 16384;
    if (inst.gc_arena_free_bytes < min_free) return;
    var count: usize = 0;
    for (0..512) |cls| {
        var cur = inst.gc_arena_free[cls];
        while (cur) |o| : (cur = o.next) {
            count += 1;
            if (count > 4194304) return;
        }
    }
    if (count < 2) return;
    if (!force and count == inst.gc_coalesce_last_count and inst.gc_arena_free_bytes == inst.gc_coalesce_last_bytes) return;
    const slots = allocArray(*GcObj, count) orelse return;
    defer c.free(@ptrCast(slots));
    var n: usize = 0;
    for (0..512) |cls| {
        var cur = inst.gc_arena_free[cls];
        inst.gc_arena_free[cls] = null;
        while (cur) |o| {
            const next = o.next;
            slots[n] = o;
            n += 1;
            cur = next;
        }
    }
    gcFreeSort(slots, 0, n);
    var result_count: usize = 0;
    var i: usize = 0;
    while (i < n) {
        const first = slots[i];
        var total: usize = first.alloc_total;
        var j = i + 1;
        while (j < n and slots[j].arena == first.arena and total <= @as(usize, @bitCast(@as(isize, -1))) - @intFromPtr(first) and @intFromPtr(slots[j]) == @intFromPtr(first) + total) {
            total +|= slots[j].alloc_total;
            j += 1;
        }
        const run_arena = first.arena;
        var off: usize = 0;
        var remain = total;
        if (remain < 64) inst.gc_arena_free_bytes -= @min(inst.gc_arena_free_bytes, remain);
        while (remain >= 64) {
            const chunk: usize = if (remain > 8256) 8192 else if (remain > 8192) remain - 64 else remain;
            const frag: *GcObj = @ptrCast(@alignCast(@as([*]u8, @ptrCast(first)) + off));
            frag.* = .{};
            frag.arena = run_arena;
            frag.alloc_total = @intCast(chunk);
            const cls: usize = chunk / 16 - 1;
            frag.next = inst.gc_arena_free[cls];
            inst.gc_arena_free[cls] = frag;
            result_count += 1;
            off += chunk;
            remain -= chunk;
        }
        i = j;
    }
    inst.gc_coalesce_last_count = result_count;
    inst.gc_coalesce_last_bytes = inst.gc_arena_free_bytes;
}
fn gcArenaTrim(inst: *Instance) void {
    const budget = gcArenaBudget(inst);
    var kept_empty = false;
    var any_doomed = false;
    var blk = inst.gc_arena_blocks;
    var blk_guard: usize = 0;
    while (blk) |b| : (blk = b.next) {
        blk_guard += 1;
        if (blk_guard > 1048576) return;
        b.doomed = false;
        if (b.live != 0) continue;
        if (!kept_empty and inst.gc_arena_bytes <= budget) {
            kept_empty = true;
            continue;
        }
        b.doomed = true;
        any_doomed = true;
    }
    if (kept_empty or any_doomed) {
        for (0..512) |cls| {
            var link: *?*GcObj = &inst.gc_arena_free[cls];
            while (link.*) |o| {
                if (o.arena != null and o.arena.?.live == 0) {
                    link.* = o.next;
                    inst.gc_arena_free_bytes -= @min(inst.gc_arena_free_bytes, o.alloc_total);
                } else {
                    link = &o.next;
                }
            }
        }
    }
    var link: *?*GcArenaBlock = &inst.gc_arena_blocks;
    while (link.*) |b| {
        const next = b.next;
        if (b.doomed) {
            if (inst.gc_arena_cur == b) inst.gc_arena_cur = null;
            link.* = next;
            inst.gc_arena_bytes -= @min(inst.gc_arena_bytes, b.cap);
            c.free(@ptrCast(b.base));
            c.free(b);
            continue;
        }
        if (b.live == 0 and kept_empty) {
            b.used = 0;
            inst.gc_arena_cur = b;
            kept_empty = false;
        }
        link = &b.next;
    }
}
fn gcArenaAlloc(inst: *Instance, aligned_total: usize) ?struct { raw: [*]u8, blk: *GcArenaBlock } {
    if (aligned_total > 8192) return null;
    if (aligned_total >= 16 and inst.gc_arena_free_bytes >= aligned_total) {
        const want_cls: usize = aligned_total / 16 - 1;
        var cls: usize = want_cls;
        const cls_end: usize = 512;
        while (cls < cls_end) : (cls += 1) {
            if (inst.gc_arena_free[cls]) |o| {
                const slot_total: usize = (cls + 1) * 16;
                const rem: usize = slot_total - aligned_total;
                if (cls != want_cls and rem < 64) continue;
                const blk = o.arena orelse continue;
                inst.gc_arena_free[cls] = o.next;
                inst.gc_arena_free_bytes -= @min(inst.gc_arena_free_bytes, slot_total);
                if (rem >= 64) {
                    const frag: *GcObj = @ptrCast(@alignCast(@as([*]u8, @ptrCast(o)) + aligned_total));
                    frag.* = .{};
                    frag.arena = blk;
                    frag.alloc_total = @intCast(rem);
                    const fcls: usize = rem / 16 - 1;
                    frag.next = inst.gc_arena_free[fcls];
                    inst.gc_arena_free[fcls] = frag;
                    inst.gc_arena_free_bytes +|= rem;
                }
                return .{ .raw = @ptrCast(o), .blk = blk };
            }
        }
    }
    if (inst.gc_arena_cur) |blk| {
        if (blk.base != null and aligned_total <= blk.cap and blk.used <= blk.cap - aligned_total) {
            const raw = blk.base.? + blk.used;
            blk.used += aligned_total;
            return .{ .raw = raw, .blk = blk };
        }
    }
    var scan = inst.gc_arena_blocks;
    var scanned: usize = 0;
    while (scan) |blk| : (scanned += 1) {
        if (scanned >= 128) break;
        if (blk != inst.gc_arena_cur and blk.base != null and aligned_total <= blk.cap and blk.used <= blk.cap - aligned_total) {
            const raw = blk.base.? + blk.used;
            blk.used += aligned_total;
            inst.gc_arena_cur = blk;
            return .{ .raw = raw, .blk = blk };
        }
        scan = blk.next;
    }
    if (aligned_total >= 16 and inst.gc_arena_free_bytes >= aligned_total and inst.gc_arena_free_bytes >= 4096) {
        gcArenaCoalesce(inst, true);
        const want_cls2: usize = aligned_total / 16 - 1;
        var cls2: usize = want_cls2;
        while (cls2 < 512) : (cls2 += 1) {
            if (inst.gc_arena_free[cls2]) |o| {
                const slot_total: usize = (cls2 + 1) * 16;
                const rem: usize = slot_total - aligned_total;
                if (cls2 != want_cls2 and rem < 64) continue;
                const blk = o.arena orelse continue;
                inst.gc_arena_free[cls2] = o.next;
                inst.gc_arena_free_bytes -= @min(inst.gc_arena_free_bytes, slot_total);
                if (rem >= 64) {
                    const frag: *GcObj = @ptrCast(@alignCast(@as([*]u8, @ptrCast(o)) + aligned_total));
                    frag.* = .{};
                    frag.arena = blk;
                    frag.alloc_total = @intCast(rem);
                    const fcls: usize = rem / 16 - 1;
                    frag.next = inst.gc_arena_free[fcls];
                    inst.gc_arena_free[fcls] = frag;
                    inst.gc_arena_free_bytes +|= rem;
                }
                return .{ .raw = @ptrCast(o), .blk = blk };
            }
        }
    }
    const budget = gcArenaBudget(inst);
    if (budget < 65536 or inst.gc_arena_bytes > budget - 65536) return null;
    const blk = abi.create(GcArenaBlock) orelse return null;
    const base = c.malloc(65536) orelse {
        c.free(blk);
        return null;
    };
    blk.base = @ptrCast(base);
    blk.cap = 65536;
    blk.used = aligned_total;
    blk.next = inst.gc_arena_blocks;
    inst.gc_arena_blocks = blk;
    inst.gc_arena_cur = blk;
    inst.gc_arena_bytes +|= 65536;
    return .{ .raw = blk.base.?, .blk = blk };
}
fn newGcObj(inst: *Instance, type_idx: u32, kind: u8, len: u32) ?*GcObj {
    return newGcObjMode(inst, type_idx, kind, len, false);
}
fn newGcObjMode(inst: *Instance, type_idx: u32, kind: u8, len: u32, filled: bool) ?*GcObj {
    return newGcObjModeEx(inst, type_idx, kind, len, filled, false);
}
fn newGcObjModeEx(inst: *Instance, type_idx: u32, kind: u8, len: u32, filled: bool, force_malloc: bool) ?*GcObj {
    if (kind < 1 or kind > 4) return null;
    if ((kind == 3 or kind == 4) and len < 1) return null;
    if (kind == 1 or kind == 2) {
        const typedefs = inst.module.typedefs orelse return null;
        if (type_idx >= inst.module.ntypes) return null;
        const def = typedefs[type_idx];
        if (def.kind != kind or def.fields == null) return null;
        if (kind == 1 and len != def.nfields) return null;
        if (kind == 2 and def.nfields < 1) return null;
    }
    if (len > 100000000) return null;
    const nalloc: usize = if (len == 0) 1 else len;
    if (nalloc > (2147483648 - @sizeOf(GcObj) - 32) / @sizeOf(V)) return null;
    const bytes: usize = @sizeOf(GcObj) + nalloc * @sizeOf(V) + 32;
    if (inst.gc_bytes > 2147483648) return null;
    if (bytes > inst.gc_threshold or inst.gc_bytes > inst.gc_threshold - bytes) {
        _ = gcCollect(inst);
    }
    if (inst.gc_hard_cap != 0 and (bytes > inst.gc_hard_cap or inst.gc_bytes > inst.gc_hard_cap - bytes)) {
        _ = gcCollect(inst);
        if (bytes > inst.gc_hard_cap or inst.gc_bytes > inst.gc_hard_cap - bytes) return null;
    }
    const hdr: usize = (@sizeOf(GcObj) + @alignOf(V) - 1) & ~(@as(usize, @alignOf(V)) - 1);
    const total: usize = hdr + nalloc * @sizeOf(V);
    const aligned_total: usize = (total + 15) & ~@as(usize, 15);
    var arena_block: ?*GcArenaBlock = null;
    var large_cached: ?*GcObj = null;
    if (aligned_total >= 8192) {
        var link: *?*GcObj = &inst.gc_large_free;
        var best_link: ?*?*GcObj = null;
        var large_guard: usize = 0;
        while (link.*) |o| {
            large_guard += 1;
            if (large_guard > 1048576) break;
            if (o.alloc_total >= aligned_total and o.alloc_total < aligned_total *| 2) {
                if (best_link == null or o.alloc_total < best_link.?.*.?.alloc_total) best_link = link;
            }
            link = &o.next;
        }
        if (best_link) |bl| {
            large_cached = bl.*;
            bl.* = large_cached.?.next;
        }
    }
    const arena_res = if (force_malloc or large_cached != null) null else gcArenaAlloc(inst, aligned_total);
    const raw: [*]u8 = if (large_cached) |cached| blk: {
        if (!filled) _ = c.memset(@ptrCast(cached), 0, total);
        break :blk @as([*]u8, @ptrCast(cached));
    } else if (arena_res) |ar| blk: {
        arena_block = ar.blk;
        if (!filled) _ = c.memset(ar.raw, 0, total);
        break :blk ar.raw;
    } else blk: {
        const p = (if (filled) c.malloc(total) else c.calloc(1, total)) orelse inner: {
            _ = gcCollect(inst);
            break :inner (if (filled) c.malloc(total) else c.calloc(1, total)) orelse return null;
        };
        break :blk @ptrCast(p);
    };
    const obj: *GcObj = @ptrCast(@alignCast(raw));
    obj.arena = arena_block;
    obj.marked = false;
    obj.alloc_total = if (aligned_total <= 0xffffffff) @intCast(aligned_total) else 0;
    if (arena_block) |blk| {
        blk.live +|= 1;
    }
    obj.type_idx = type_idx;
    obj.kind = kind;
    obj.len = len;
    obj.bytes = bytes;
    obj.interned = false;
    obj.fields = @ptrCast(@alignCast(raw + hdr));
    if (!filled and (kind == 1 or kind == 2)) {
        const def = inst.module.typedefs.?[type_idx];
        for (0..len) |fi| {
            const ft = if (kind == 1) def.fields.?[fi] else def.fields.?[0];
            if (isRefType(ft.type)) obj.fields.?[fi] = .{ .lo = 0xffffffffffffffff };
        }
    }
    obj.next = inst.gc_list;
    inst.gc_list = obj;
    inst.gc_bytes +|= bytes;
    inst.gc_objects +|= 1;
    gcIndexInsert(inst, obj);
    return obj;
}
fn gcObjTyped(inst: *Instance, v: V, kind: u8, type_idx: i64) ?*GcObj {
    if (type_idx > 0x7fffffff) {
        _ = setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
        return null;
    }
    if (v.lo == 0xffffffffffffffff) {
        _ = setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
        return null;
    }
    const obj = gcObjChecked(inst, v) orelse {
        _ = setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
        return null;
    };
    if (obj.type_idx > 0x7fffffff) {
        _ = setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
        return null;
    }
    if (obj.kind != kind or (type_idx >= 0 and !heapSubtype(inst.module, @intCast(obj.type_idx), @intCast(type_idx)) and !typesEqual(inst.module, obj.type_idx, @intCast(type_idx)))) {
        _ = setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
        return null;
    }
    return obj;
}
fn gcObjChecked(inst: *Instance, v: V) ?*GcObj {
    if (v.lo == 0xffffffffffffffff or v.lo & 7 != 0) return null;
    if (inst.gc_index_valid and ptrIndexCapOk(inst.gc_index_cap)) return gcIndexLookup(inst, v.lo);
    if (inst.gc_index_valid and inst.gc_objects == 0) return null;
    var cur = inst.gc_list;
    var guard: usize = 0;
    while (cur) |o| {
        guard += 1;
        if (guard > 268435456) return null;
        if (@intFromPtr(o) == v.lo) return o;
        cur = o.next;
    }
    return null;
}
fn gcRefSlot(m: *Module, t: u8, heap: i32) bool {
    if (heap >= 0) {
        const k = heapKind(m, heap);
        return k == 1 or k == 2;
    }
    return t == VT_ANYREF or t == VT_EQREF or t == VT_STRUCTREF or t == VT_ARRAYREF;
}
fn gcRefSlotMark(m: *Module, t: u8, heap: i32) bool {
    return gcRefSlot(m, t, heap) or t == VT_EXTERNREF;
}
fn gcCastOk(inst: *Instance, v: V, target_t: u8, target_heap: i32, nullable: bool) bool {
    if (v.lo == 0xffffffffffffffff) return nullable;
    if (target_heap >= 0) {
        const k = heapKind(inst.module, target_heap);
        if (k == 0) {
            const fi = funcRefIndexBits(v.lo) orelse return false;
            if (fi >= inst.module.nfuncs or inst.module.funcs == null) return false;
            const ft_idx = inst.module.funcs.?[fi].type_idx;
            if (ft_idx > 0x7fffffff) return false;
            return heapSubtype(inst.module, @intCast(ft_idx), target_heap) or typesEqual(inst.module, ft_idx, @intCast(target_heap));
        }
        if (v.lo & 3 == 1 or v.lo & 7 == 3 or v.lo & 7 == 2) return false;
        const obj = gcObjChecked(inst, v) orelse return false;
        if (obj.kind != k or obj.type_idx > 0x7fffffff) return false;
        return heapSubtype(inst.module, @intCast(obj.type_idx), target_heap) or typesEqual(inst.module, obj.type_idx, @intCast(target_heap));
    }
    return switch (target_t) {
        VT_ANYREF, VT_EQREF => i31BitsValid(v.lo) or (if (gcObjChecked(inst, v)) |o| o.kind == 1 or o.kind == 2 or o.kind == GC_KIND_EXTERN_BOX else false),
        VT_I31REF => i31BitsValid(v.lo),
        VT_STRUCTREF => if (gcObjChecked(inst, v)) |o| o.kind == 1 else false,
        VT_ARRAYREF => if (gcObjChecked(inst, v)) |o| o.kind == 2 else false,
        VT_FUNCREF => if (funcRefIndexBits(v.lo)) |fi| fi < inst.module.nfuncs else false,
        VT_EXTERNREF => externRefBitsOk(inst, v.lo),
        VT_EXNREF => excChecked(inst, v.lo) != null,
        else => false,
    };
}
pub const GC_KIND_EXTERN_BOX: u8 = 3;
pub const GC_KIND_EXTERN_WRAP: u8 = 4;
fn externInternLookup(inst: *Instance, bits: u64) ?V {
    if (!externInternOk(inst)) return null;
    var h: usize = @truncate(mix64(bits ^ inst.extern_intern_seed));
    var probes: usize = 0;
    while (probes < inst.extern_intern_cap) : (probes += 1) {
        const slot = h & (inst.extern_intern_cap - 1);
        const val = inst.extern_intern_vals.?[slot] orelse return null;
        if (val != externInternTombstone().? and inst.extern_intern_keys.?[slot] == bits) return .{ .lo = @intFromPtr(val) };
        h += 1;
    }
    return null;
}
fn externInternInsert(inst: *Instance, bits: u64, obj: *GcObj) bool {
    if (!externInternOk(inst)) return false;
    var h: usize = @truncate(mix64(bits ^ inst.extern_intern_seed));
    var first_tomb: ?usize = null;
    var probes: usize = 0;
    while (probes < inst.extern_intern_cap) : (probes += 1) {
        const slot = h & (inst.extern_intern_cap - 1);
        const val = inst.extern_intern_vals.?[slot];
        if (val == null) {
            const target = first_tomb orelse slot;
            inst.extern_intern_keys.?[target] = bits;
            inst.extern_intern_vals.?[target] = obj;
            inst.extern_intern_count += 1;
            if (first_tomb != null and inst.extern_intern_tombs > 0) inst.extern_intern_tombs -= 1;
            return true;
        }
        if (val.? == externInternTombstone().?) {
            if (first_tomb == null) first_tomb = slot;
        } else if (inst.extern_intern_keys.?[slot] == bits) {
            return false;
        }
        h += 1;
    }
    if (first_tomb) |target| {
        inst.extern_intern_keys.?[target] = bits;
        inst.extern_intern_vals.?[target] = obj;
        inst.extern_intern_count += 1;
        if (inst.extern_intern_tombs > 0) inst.extern_intern_tombs -= 1;
        return true;
    }
    return false;
}
pub fn externToAny(inst: *Instance, v: V) ?V {
    if (v.lo == 0xffffffffffffffff) return v;
    if (gcObjChecked(inst, v)) |obj| {
        if (obj.kind == GC_KIND_EXTERN_BOX) return v;
        if (obj.kind == GC_KIND_EXTERN_WRAP and obj.len >= 1 and obj.fields != null) return obj.fields.?[0];
        return null;
    }
    if (!externRefBitsOk(inst, v.lo)) return null;
    if (externInternLookup(inst, v.lo)) |hit| return hit;
    if (inst.extern_intern_count >= 262144 and !inst.gc_collecting) {
        _ = gcCollect(inst);
        if (externInternLookup(inst, v.lo)) |hit| return hit;
    }
    const obj = newGcObjMode(inst, 0xffffffff, GC_KIND_EXTERN_BOX, 1, true) orelse return null;
    obj.fields.?[0] = v;
    if (inst.extern_intern_count < 262144 and (inst.extern_intern_cap == 0 or externInternOk(inst))) {
        const occupied = inst.extern_intern_count + inst.extern_intern_tombs;
        if (inst.extern_intern_cap == 0 or (occupied + 1) * 10 > inst.extern_intern_cap * 7) {
            const ncap: usize = if (inst.extern_intern_cap == 0) 64 else if ((inst.extern_intern_count + 1) * 10 > inst.extern_intern_cap * 7) inst.extern_intern_cap * 2 else inst.extern_intern_cap;
            if (ncap <= 524288) {
                if (allocArray(u64, ncap)) |nkeys| {
                    if (allocArray(?*GcObj, ncap)) |nvals| {
                        if (inst.extern_intern_cap > 0) {
                            for (0..inst.extern_intern_cap) |oi| {
                                if (inst.extern_intern_vals.?[oi]) |ov| {
                                    if (ov == externInternTombstone().?) continue;
                                    var h: usize = @truncate(mix64(inst.extern_intern_keys.?[oi] ^ inst.extern_intern_seed));
                                    while (nvals[h & (ncap - 1)] != null) h += 1;
                                    nkeys[h & (ncap - 1)] = inst.extern_intern_keys.?[oi];
                                    nvals[h & (ncap - 1)] = ov;
                                }
                            }
                        }
                        c.free(@ptrCast(inst.extern_intern_keys));
                        c.free(@ptrCast(inst.extern_intern_vals));
                        inst.extern_intern_keys = nkeys;
                        inst.extern_intern_vals = nvals;
                        inst.extern_intern_cap = ncap;
                        inst.extern_intern_tombs = 0;
                    } else {
                        c.free(@ptrCast(nkeys));
                    }
                }
            }
        }
        if (inst.extern_intern_cap > 0 and ((inst.extern_intern_count + 1) * 10 <= inst.extern_intern_cap * 7 + 10 or inst.extern_intern_tombs > 0)) {
            obj.interned = externInternInsert(inst, v.lo, obj);
        }
    }
    return .{ .lo = @intFromPtr(obj) };
}
pub fn anyExternInputValid(inst: *Instance, v: V) bool {
    if (v.lo == REF_NULL_BITS) return true;
    if (gcObjChecked(inst, v)) |obj| {
        if (obj.kind == 1 or obj.kind == 2) return true;
        return (obj.kind == GC_KIND_EXTERN_BOX or obj.kind == GC_KIND_EXTERN_WRAP) and obj.len >= 1 and obj.fields != null;
    }
    return i31BitsValid(v.lo);
}
pub fn anyToExternChecked(inst: *Instance, v: V) ?V {
    if (v.lo == 0xffffffffffffffff) return v;
    if (gcObjChecked(inst, v)) |obj| {
        if (obj.kind == GC_KIND_EXTERN_BOX and obj.len >= 1 and obj.fields != null) return obj.fields.?[0];
        if (obj.kind == GC_KIND_EXTERN_WRAP and obj.len >= 1 and obj.fields != null) return v;
        if (obj.kind != 1 and obj.kind != 2) return null;
    } else if (!i31BitsValid(v.lo)) {
        return null;
    }
    const obj = newGcObjModeEx(inst, 0xffffffff, GC_KIND_EXTERN_WRAP, 1, true, true) orelse return null;
    obj.fields.?[0] = v;
    return .{ .lo = @intFromPtr(obj) };
}
pub fn anyToExternStatus(inst: *Instance, v: V, out: *V) c_int {
    if (!anyExternInputValid(inst, v)) return ERR_INVALID;
    if (anyToExternChecked(inst, v)) |r| {
        out.* = r;
        return OK;
    }
    if (!inst.gc_collecting) {
        _ = gcCollect(inst);
        if (anyToExternChecked(inst, v)) |r| {
            out.* = r;
            return OK;
        }
    }
    return ERR_OOM;
}
pub fn anyToExtern(inst: *Instance, v: V) V {
    var out: V = .{ .lo = REF_NULL_BITS };
    if (anyToExternStatus(inst, v, &out) == OK) return out;
    return .{ .lo = REF_NULL_BITS };
}
pub fn gcElemSize(ft: FieldType) u32 {
    if (ft.packed_kind == 1) return 1;
    if (ft.packed_kind == 2) return 2;
    return switch (ft.type) {
        VT_I32, VT_F32 => 4,
        VT_I64, VT_F64 => 8,
        VT_V128 => 16,
        else => 8,
    };
}
pub fn chargeFuelPages(inst: *Instance, pages: u64) bool {
    if (pages == 0) return true;
    if (pages >= (@as(u64, 1) << 52)) {
        atomicStoreU64(&inst.fuel, 0);
        return false;
    }
    return chargeFuel(inst, pages << 12, 0);
}
pub fn fuelRefund(inst: *Instance, units: u64) void {
    if (units == 0) return;
    var cur = atomicLoadU64(&inst.fuel);
    while (true) {
        const next = cur +| units;
        if (next == cur) return;
        if (atomicCmpxchgU64(&inst.fuel, cur, next)) |actual| {
            cur = actual;
            continue;
        }
        return;
    }
}
pub fn fuelTake(inst: *Instance, max_units: u64) u64 {
    var cur = atomicLoadU64(&inst.fuel);
    while (cur != 0) {
        const take = @min(cur, max_units);
        if (atomicCmpxchgU64(&inst.fuel, cur, cur - take)) |actual| {
            cur = actual;
        } else return take;
    }
    return 0;
}
pub fn chargeFuel(inst: *Instance, n: u64, shift: u6) bool {
    if (n == 0) return true;
    const units: u64 = if (shift == 0) n else (n +| ((@as(u64, 1) << shift) - 1)) >> shift;
    var cur = atomicLoadU64(&inst.fuel);
    while (true) {
        if (cur < units) {
            if (atomicCmpxchgU64(&inst.fuel, cur, 0)) |actual| {
                cur = actual;
                continue;
            }
            return false;
        }
        if (atomicCmpxchgU64(&inst.fuel, cur, cur - units)) |actual| {
            cur = actual;
            continue;
        }
        return true;
    }
}
fn execGc(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32) c_int {
    return execGcCap(inst, ins, stack, sp, @as(usize, @intCast(sp.*)) + 1);
}
fn execGcCap(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32, stack_cap: usize) c_int {
    if (@as(u64, sp.*) > stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
    const m = inst.module;
    const sub: u32 = ins.op & 0xffff;
    if ((sub <= 14 or (sub >= 16 and sub <= 19)) and ins.a >= m.ntypes) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
    if (sub == 17 and ins.b >= m.ntypes) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
    if ((sub == 2 or sub == 3 or sub == 4 or sub == 5 or sub == 8 or sub == 9 or sub == 10 or sub == 18 or sub == 19) and ins.b > 0xffffffff) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    if (sub >= 20 and sub <= 23) {
        const heap64: i64 = @bitCast(ins.b);
        if (ins.a > 0xff or heap64 < -2147483648 or heap64 > 2147483647) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
    }
    if (@as(u64, sp.*) >= stack_cap and (sub == 1 or (sub == 8 and ins.b == 0) or (sub == 0 and (m.typedefs == null or m.typedefs.?[@as(usize, @intCast(ins.a))].nfields == 0)))) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
    const gc_sp_need: u32 = switch (sub) {
        1 => 0,
        2, 3, 4, 7, 15, 20, 21, 22, 23, 26, 27, 28, 29, 30 => 1,
        5, 6, 9, 10, 11, 12, 13 => 2,
        14 => 3,
        16, 18, 19 => 4,
        17 => 5,
        else => 0,
    };
    if (sp.* < gc_sp_need) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    switch (sub) {
        0, 1 => {
            const type_idx: u32 = @truncate(ins.a);
            if (m.typedefs == null or type_idx >= m.ntypes or m.typedefs.?[type_idx].kind != 1) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
            const def = m.typedefs.?[type_idx];
            if (sub == 0 and sp.* < def.nfields) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (!chargeFuel(inst, def.nfields, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const obj = newGcObjMode(inst, type_idx, 1, def.nfields, sub == 0) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
            if (sub == 0) {
                const base = sp.* - def.nfields;
                for (0..def.nfields) |i| obj.fields.?[i] = stack[base + i];
                sp.* = base;
            }
            stack[sp.*] = .{ .lo = @intFromPtr(obj) };
            sp.* += 1;
            return OK;
        },
        2, 3, 4 => {
            const obj = gcObjTyped(inst, stack[sp.* - 1], 1, @intCast(ins.a)) orelse return ERR_TRAP;
            const field_idx: u32 = @truncate(ins.b);
            if (field_idx >= obj.len) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (m.typedefs == null or @as(u32, @truncate(ins.a)) >= m.ntypes) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
            const def = m.typedefs.?[@truncate(ins.a)];
            if (def.fields == null or field_idx >= def.nfields) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            var val = obj.fields.?[field_idx];
            const ft = def.fields.?[field_idx];
            if (ft.packed_kind == 1) {
                val = if (sub == 3) vI32(@as(i8, @bitCast(@as(u8, @truncate(val.lo))))) else .{ .lo = val.lo & 0xff };
            } else if (ft.packed_kind == 2) {
                val = if (sub == 3) vI32(@as(i16, @bitCast(@as(u16, @truncate(val.lo))))) else .{ .lo = val.lo & 0xffff };
            }
            stack[sp.* - 1] = val;
            return OK;
        },
        5 => {
            const val = stack[sp.* - 1];
            const obj = gcObjTyped(inst, stack[sp.* - 2], 1, @intCast(ins.a)) orelse return ERR_TRAP;
            sp.* -= 2;
            const field_idx: u32 = @truncate(ins.b);
            if (field_idx >= obj.len) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (m.typedefs == null or @as(u32, @truncate(ins.a)) >= m.ntypes or m.typedefs.?[@truncate(ins.a)].fields == null or field_idx >= m.typedefs.?[@truncate(ins.a)].nfields) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            obj.fields.?[field_idx] = val;
            return OK;
        },
        6, 7 => {
            const type_idx: u32 = @truncate(ins.a);
            if (m.typedefs == null or type_idx >= m.ntypes or m.typedefs.?[type_idx].kind != 2) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
            const len: u32 = @truncate(stack[sp.* - 1].lo & 0xffffffff);
            if (!chargeFuel(inst, len, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            if (len > 100000000) return setTrap(inst, TRAP_STACK_OVERFLOW, "array too large");
            var init = V{};
            if (sub == 6) {
                init = stack[sp.* - 2];
                sp.* -= 1;
            }
            const obj = newGcObjMode(inst, type_idx, 2, len, sub == 6) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
            if (sub == 6) {
                for (0..len) |i| obj.fields.?[i] = init;
            }
            stack[sp.* - 1] = .{ .lo = @intFromPtr(obj) };
            return OK;
        },
        8 => {
            const type_idx: u32 = @truncate(ins.a);
            if (m.typedefs == null or type_idx >= m.ntypes or m.typedefs.?[type_idx].kind != 2) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
            const count: u32 = @truncate(ins.b);
            if (sp.* < count) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (!chargeFuel(inst, count, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const obj = newGcObjMode(inst, type_idx, 2, count, true) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
            const base = sp.* - count;
            for (0..count) |i| obj.fields.?[i] = stack[base + i];
            sp.* = base;
            stack[sp.*] = .{ .lo = @intFromPtr(obj) };
            sp.* += 1;
            return OK;
        },
        9 => {
            const type_idx: u32 = @truncate(ins.a);
            if (m.typedefs == null or type_idx >= m.ntypes or m.typedefs.?[type_idx].kind != 2 or m.typedefs.?[type_idx].fields == null or m.typedefs.?[type_idx].nfields < 1 or m.datas == null or @as(u32, @truncate(ins.b)) >= m.ndatas or inst.data_dropped == null) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
            const seg = m.datas.?[@truncate(ins.b)];
            const len: u32 = @truncate(stack[sp.* - 1].lo & 0xffffffff);
            if (!chargeFuel(inst, len, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const offset: u32 = @truncate(stack[sp.* - 2].lo & 0xffffffff);
            sp.* -= 1;
            const ft = m.typedefs.?[type_idx].fields.?[0];
            const esize = gcElemSize(ft);
            const seg_len: u64 = if (inst.data_dropped.?[@truncate(ins.b)]) 0 else seg.len;
            if (@as(u64, offset) + @as(u64, len) * esize > seg_len) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (len > 0 and seg.data == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const obj = newGcObjMode(inst, type_idx, 2, len, true) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
            for (0..len) |i| {
                var bits: u64 = 0;
                var hi: u64 = 0;
                for (0..esize) |j| {
                    const byte = seg.data.?[offset + i * esize + j];
                    if (j < 8) {
                        bits |= @as(u64, byte) << @intCast(j * 8);
                    } else {
                        hi |= @as(u64, byte) << @intCast((j - 8) * 8);
                    }
                }
                obj.fields.?[i] = .{ .lo = bits, .hi = hi };
            }
            stack[sp.* - 1] = .{ .lo = @intFromPtr(obj) };
            return OK;
        },
        10 => {
            const type_idx: u32 = @truncate(ins.a);
            if (m.typedefs == null or type_idx >= m.ntypes or m.typedefs.?[type_idx].kind != 2 or m.elems == null or @as(u32, @truncate(ins.b)) >= m.nelems or inst.elem_dropped == null) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
            const seg = m.elems.?[@truncate(ins.b)];
            const len: u32 = @truncate(stack[sp.* - 1].lo & 0xffffffff);
            if (!chargeFuel(inst, len, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const offset: u32 = @truncate(stack[sp.* - 2].lo & 0xffffffff);
            sp.* -= 1;
            const seg_len: u64 = if (inst.elem_dropped.?[@truncate(ins.b)]) 0 else seg.nitems;
            if (@as(u64, offset) + len > seg_len) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const obj = newGcObjMode(inst, type_idx, 2, len, true) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
            for (0..len) |i| obj.fields.?[i] = elemValueAt(inst, @truncate(ins.b), offset + i);
            stack[sp.* - 1] = .{ .lo = @intFromPtr(obj) };
            return OK;
        },
        11, 12, 13 => {
            const idx: u32 = @truncate(stack[sp.* - 1].lo & 0xffffffff);
            const obj = gcObjTyped(inst, stack[sp.* - 2], 2, @intCast(ins.a)) orelse return ERR_TRAP;
            sp.* -= 1;
            if (idx >= obj.len) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (m.typedefs == null or @as(u32, @truncate(ins.a)) >= m.ntypes or m.typedefs.?[@truncate(ins.a)].fields == null or m.typedefs.?[@truncate(ins.a)].nfields < 1) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
            var val = obj.fields.?[idx];
            const ft = m.typedefs.?[@truncate(ins.a)].fields.?[0];
            if (ft.packed_kind == 1) {
                val = if (sub == 12) vI32(@as(i8, @bitCast(@as(u8, @truncate(val.lo))))) else .{ .lo = val.lo & 0xff };
            } else if (ft.packed_kind == 2) {
                val = if (sub == 12) vI32(@as(i16, @bitCast(@as(u16, @truncate(val.lo))))) else .{ .lo = val.lo & 0xffff };
            }
            stack[sp.* - 1] = val;
            return OK;
        },
        14 => {
            const val = stack[sp.* - 1];
            const idx: u32 = @truncate(stack[sp.* - 2].lo & 0xffffffff);
            const obj = gcObjTyped(inst, stack[sp.* - 3], 2, @intCast(ins.a)) orelse return ERR_TRAP;
            sp.* -= 3;
            if (idx >= obj.len) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            obj.fields.?[idx] = val;
            return OK;
        },
        15 => {
            const obj = gcObjTyped(inst, stack[sp.* - 1], 2, -1) orelse return ERR_TRAP;
            stack[sp.* - 1] = .{ .lo = obj.len };
            return OK;
        },
        16 => {
            const len: u32 = @truncate(stack[sp.* - 1].lo & 0xffffffff);
            if (!chargeFuel(inst, len, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const val = stack[sp.* - 2];
            const offset: u32 = @truncate(stack[sp.* - 3].lo & 0xffffffff);
            const obj = gcObjTyped(inst, stack[sp.* - 4], 2, @intCast(ins.a)) orelse return ERR_TRAP;
            sp.* -= 4;
            if (@as(u64, offset) + len > obj.len) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            for (0..len) |i| obj.fields.?[offset + i] = val;
            return OK;
        },
        17 => {
            const len: u32 = @truncate(stack[sp.* - 1].lo & 0xffffffff);
            if (!chargeFuel(inst, len, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const src_off: u32 = @truncate(stack[sp.* - 2].lo & 0xffffffff);
            const src = gcObjTyped(inst, stack[sp.* - 3], 2, @intCast(ins.b)) orelse return ERR_TRAP;
            const dst_off: u32 = @truncate(stack[sp.* - 4].lo & 0xffffffff);
            const dst = gcObjTyped(inst, stack[sp.* - 5], 2, @intCast(ins.a)) orelse return ERR_TRAP;
            sp.* -= 5;
            if (@as(u64, dst_off) + len > dst.len or @as(u64, src_off) + len > src.len) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (len > 0) _ = c.memmove(dst.fields.? + dst_off, src.fields.? + src_off, @as(usize, len) * @sizeOf(V));
            return OK;
        },
        18 => {
            const len: u32 = @truncate(stack[sp.* - 1].lo & 0xffffffff);
            if (!chargeFuel(inst, len, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const seg_off: u32 = @truncate(stack[sp.* - 2].lo & 0xffffffff);
            const dst_off: u32 = @truncate(stack[sp.* - 3].lo & 0xffffffff);
            const obj = gcObjTyped(inst, stack[sp.* - 4], 2, @intCast(ins.a)) orelse return ERR_TRAP;
            sp.* -= 4;
            if (m.typedefs == null or @as(u32, @truncate(ins.a)) >= m.ntypes or m.typedefs.?[@truncate(ins.a)].fields == null or m.typedefs.?[@truncate(ins.a)].nfields < 1 or m.datas == null or @as(u32, @truncate(ins.b)) >= m.ndatas or inst.data_dropped == null) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
            const seg = m.datas.?[@truncate(ins.b)];
            const ft = m.typedefs.?[@truncate(ins.a)].fields.?[0];
            const esize = gcElemSize(ft);
            const seg_len: u64 = if (inst.data_dropped.?[@truncate(ins.b)]) 0 else seg.len;
            if (@as(u64, dst_off) + len > obj.len or @as(u64, seg_off) + @as(u64, len) * esize > seg_len) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (len > 0 and seg.data == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            for (0..len) |i| {
                var bits: u64 = 0;
                var hi: u64 = 0;
                for (0..esize) |j| {
                    const byte = seg.data.?[seg_off + i * esize + j];
                    if (j < 8) {
                        bits |= @as(u64, byte) << @intCast(j * 8);
                    } else {
                        hi |= @as(u64, byte) << @intCast((j - 8) * 8);
                    }
                }
                obj.fields.?[dst_off + i] = .{ .lo = bits, .hi = hi };
            }
            return OK;
        },
        19 => {
            const len: u32 = @truncate(stack[sp.* - 1].lo & 0xffffffff);
            if (!chargeFuel(inst, len, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const seg_off: u32 = @truncate(stack[sp.* - 2].lo & 0xffffffff);
            const dst_off: u32 = @truncate(stack[sp.* - 3].lo & 0xffffffff);
            const obj = gcObjTyped(inst, stack[sp.* - 4], 2, @intCast(ins.a)) orelse return ERR_TRAP;
            sp.* -= 4;
            if (m.elems == null or @as(u32, @truncate(ins.b)) >= m.nelems or inst.elem_dropped == null) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
            const seg = m.elems.?[@truncate(ins.b)];
            const seg_len: u64 = if (inst.elem_dropped.?[@truncate(ins.b)]) 0 else seg.nitems;
            if (@as(u64, dst_off) + len > obj.len or @as(u64, seg_off) + len > seg_len) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            for (0..len) |i| obj.fields.?[dst_off + i] = elemValueAt(inst, @truncate(ins.b), seg_off + i);
            return OK;
        },
        20, 21 => {
            const ok = gcCastOk(inst, stack[sp.* - 1], @truncate(ins.a), @intCast(@as(i64, @bitCast(ins.b))), instrD32(ins) != 0);
            stack[sp.* - 1] = vI32(if (ok) 1 else 0);
            return OK;
        },
        22, 23 => {
            if (!gcCastOk(inst, stack[sp.* - 1], @truncate(ins.a), @intCast(@as(i64, @bitCast(ins.b))), instrD32(ins) != 0)) {
                return setTrap(inst, TRAP_TYPE_MISMATCH, "cast failure");
            }
            return OK;
        },
        26 => {
            stack[sp.* - 1] = externToAny(inst, stack[sp.* - 1]) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
            return OK;
        },
        27 => {
            stack[sp.* - 1] = anyToExternChecked(inst, stack[sp.* - 1]) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
            return OK;
        },
        28 => {
            const x: u32 = @truncate(stack[sp.* - 1].lo & 0x7fffffff);
            stack[sp.* - 1] = .{ .lo = i31RefBits(x) };
            return OK;
        },
        29, 30 => {
            if (!i31BitsValid(stack[sp.* - 1].lo)) return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
            const raw: u32 = @truncate(stack[sp.* - 1].lo >> 2);
            stack[sp.* - 1] = if (sub == 29) vI32(@as(i32, @bitCast(raw << 1)) >> 1) else .{ .lo = raw };
            return OK;
        },
        else => return setTrap(inst, TRAP_UNREACHABLE, "unsupported GC instruction"),
    }
}
var atomic_fence_word: u32 = 0;
fn execAtomic(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32) c_int {
    return execAtomicCap(inst, ins, stack, sp, @as(usize, @intCast(sp.*)) + 1);
}
fn execAtomicCap(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32, stack_cap: usize) c_int {
    if (@as(u64, sp.*) > stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
    const m = inst.module;
    const sub: u32 = ins.op & 0xffff;
    if (sub != 3 and ins.e > 0xffffffff) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    if (sub == 3) {
        _ = @atomicRmw(u32, &atomic_fence_word, .Xchg, 1, .seq_cst);
        return OK;
    }
    var size: u32 = 0;
    var ty: u8 = VT_I32;
    if (!atomicInfo(sub, &size, &ty)) return setTrap(inst, TRAP_UNREACHABLE, "unsupported atomic instruction");
    const mem_idx: u32 = instrE32(ins);
    if (sub == 0 and sp.* >= 2) {
        if (!chargeFuel(inst, stack[sp.* - 1].lo & 0xffffffff, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
    }
    if (mem_idx >= m.nmems or m.mems == null or inst.mem_len == null or inst.mem_data == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    syncSharedMemories(inst);
    const npops: u32 = if (sub == 1 or sub == 2 or sub >= 0x48) 3 else if (sub >= 0x10 and sub <= 0x16) 1 else 2;
    if (sp.* < npops) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    const addr_raw = stack[sp.* - npops].lo;
    const addr = if (m.mems.?[mem_idx].memory64) addr_raw else addr_raw & 0xffffffff;
    const eff = addr +% ins.b;
    if (eff < addr or size > inst.mem_len.?[mem_idx] or eff > inst.mem_len.?[mem_idx] - size) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    if (size > 1 and eff % size != 0) return setTrap(inst, TRAP_OOB, "unaligned atomic access");
    const data = inst.mem_data.?[mem_idx] orelse return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    const mask: u64 = if (size >= 8) 0xffffffffffffffff else (@as(u64, 1) << @intCast(size * 8)) - 1;
    const operand: u64 = if (npops >= 2) stack[sp.* - npops + 1].lo & mask else 0;
    var result: u64 = 0;
    if (sub == 0) {
        const count: u32 = @truncate(operand);
        if (inst.mem_shared) |shared| {
            if (shared[mem_idx]) |sm| result = sharedNotify(sm, eff, count);
        }
    } else if (sub == 1 or sub == 2) {
        const timeout_ns: i64 = @bitCast(stack[sp.* - 1].lo);
        var handled = false;
        if (inst.mem_shared) |shared| {
            if (shared[mem_idx]) |sm| {
                result = @intCast(sharedWait(sm, eff, size, operand, timeout_ns));
                handled = true;
            }
        }
        if (!handled) return setTrap(inst, TRAP_OOB, "wait on non-shared memory");
    } else if (sub >= 0x10 and sub <= 0x16) {
        result = atomicLoadSize(data, eff, size);
    } else if (sub >= 0x17 and sub <= 0x1d) {
        atomicStoreSize(data, eff, size, operand);
    } else if (sub >= 0x48) {
        const replacement = stack[sp.* - 1].lo & mask;
        result = atomicCmpxchgSize(data, eff, size, operand, replacement);
    } else {
        const group = (sub - 0x1e) / 7;
        result = atomicRmwSize(data, eff, size, group, operand);
    }
    sp.* -= npops;
    if (!(sub >= 0x17 and sub <= 0x1d)) {
        if (ty == VT_I32 or sub <= 2) result &= 0xffffffff;
        stack[sp.*] = .{ .lo = result };
        sp.* += 1;
    }
    return OK;
}
fn execMisc(inst: *Instance, func: *Func, ins: Instr, stack: [*]V, sp: *u32) c_int {
    return execMiscCap(inst, func, ins, stack, sp, @as(usize, @intCast(sp.*)) + 1);
}
fn execMiscCap(inst: *Instance, func: *Func, ins: Instr, stack: [*]V, sp: *u32, stack_cap: usize) c_int {
    if (@as(u64, sp.*) > stack_cap) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
    if (ins.op >= 0xfc0008 and ins.op <= 0xfc0011 and ins.a > 0xffffffff) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    if ((ins.op == 0xfc0008 or ins.op == 0xfc000a or ins.op == 0xfc000c or ins.op == 0xfc000e) and ins.b > 0xffffffff) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
    if (@as(u64, sp.*) >= stack_cap and (ins.op == 0xfc0010 or ins.op == 0xfd000c or ins.op == 0xfb0001 or (ins.op == 0xfb0008 and ins.b == 0) or (ins.op == 0xfb0000 and (inst.module.typedefs == null or @as(u32, @truncate(ins.a)) >= inst.module.ntypes or inst.module.typedefs.?[@truncate(ins.a)].nfields == 0)))) return setTrap(inst, TRAP_STACK_OVERFLOW, trapMsg(TRAP_STACK_OVERFLOW));
    if (inst.mem_any_shared) syncSharedMemories(inst);
    _ = func;
    const m = inst.module;
    const op = ins.op;
    if (op >= 0xfb0000 and op < 0xfc0000) return execGcCap(inst, ins, stack, sp, stack_cap);
    if (op >= 0xfc0000 and op <= 0xfc0007) {
        if (sp.* < 1) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
        const sub = op & 0xffff;
        const a = stack[sp.* - 1];
        const x: f64 = if (sub == 0 or sub == 1 or sub == 4 or sub == 5) f32Of(a) else f64Of(a);
        var ok = true;
        var r = V{};
        switch (sub) {
            0, 2 => r = vI32(truncToInt(i32, x, true, &ok)),
            1, 3 => r = .{ .lo = truncToInt(u32, x, true, &ok) },
            4, 6 => r = vI64(truncToInt(i64, x, true, &ok)),
            else => r = .{ .lo = truncToInt(u64, x, true, &ok) },
        }
        stack[sp.* - 1] = r;
        return OK;
    }
    switch (op) {
        0xfc0008 => {
            if (sp.* < 3 or @as(u32, @truncate(ins.a)) >= m.ndatas or @as(u32, @truncate(ins.b)) >= m.nmems or m.datas == null or m.mems == null or inst.data_dropped == null or inst.mem_len == null or inst.mem_data == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const n = stack[sp.* - 1].lo & 0xffffffff;
            const s = stack[sp.* - 2].lo & 0xffffffff;
            const d = if (m.mems.?[@truncate(ins.b)].memory64) stack[sp.* - 3].lo else stack[sp.* - 3].lo & 0xffffffff;
            sp.* -= 3;
            if (!chargeFuel(inst, n, 4)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const seg = m.datas.?[@truncate(ins.a)];
            const seg_len: u64 = if (inst.data_dropped.?[@truncate(ins.a)]) 0 else seg.len;
            if (n > seg_len or s > seg_len - n or n > inst.mem_len.?[@truncate(ins.b)] or d > inst.mem_len.?[@truncate(ins.b)] - n) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (n > 0 and (seg.data == null or inst.mem_data.?[@truncate(ins.b)] == null)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (n > 0) _ = c.memcpy(inst.mem_data.?[@truncate(ins.b)].? + @as(usize, @intCast(d)), seg.data.? + @as(usize, @intCast(s)), @intCast(n));
            return OK;
        },
        0xfc0009 => {
            if (@as(u32, @truncate(ins.a)) >= m.ndatas or inst.data_dropped == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            inst.data_dropped.?[@truncate(ins.a)] = true;
            return OK;
        },
        0xfc000a => {
            if (sp.* < 3 or @as(u32, @truncate(ins.a)) >= m.nmems or @as(u32, @truncate(ins.b)) >= m.nmems or m.mems == null or inst.mem_len == null or inst.mem_data == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const dst64 = m.mems.?[@truncate(ins.a)].memory64;
            const src64 = m.mems.?[@truncate(ins.b)].memory64;
            const n = if (dst64 or src64) stack[sp.* - 1].lo else stack[sp.* - 1].lo & 0xffffffff;
            const s = if (src64) stack[sp.* - 2].lo else stack[sp.* - 2].lo & 0xffffffff;
            const d = if (dst64) stack[sp.* - 3].lo else stack[sp.* - 3].lo & 0xffffffff;
            sp.* -= 3;
            if (!chargeFuel(inst, n, 4)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            if (n > inst.mem_len.?[@truncate(ins.b)] or s > inst.mem_len.?[@truncate(ins.b)] - n or n > inst.mem_len.?[@truncate(ins.a)] or d > inst.mem_len.?[@truncate(ins.a)] - n) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (n > 0 and (inst.mem_data.?[@truncate(ins.a)] == null or inst.mem_data.?[@truncate(ins.b)] == null)) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (n > 0) _ = c.memmove(inst.mem_data.?[@truncate(ins.a)].? + @as(usize, @intCast(d)), inst.mem_data.?[@truncate(ins.b)].? + @as(usize, @intCast(s)), @intCast(n));
            return OK;
        },
        0xfc000b => {
            if (sp.* < 3 or @as(u32, @truncate(ins.a)) >= m.nmems or m.mems == null or inst.mem_len == null or inst.mem_data == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const is64 = m.mems.?[@truncate(ins.a)].memory64;
            const n = if (is64) stack[sp.* - 1].lo else stack[sp.* - 1].lo & 0xffffffff;
            const val: u8 = @truncate(stack[sp.* - 2].lo);
            const d = if (is64) stack[sp.* - 3].lo else stack[sp.* - 3].lo & 0xffffffff;
            sp.* -= 3;
            if (!chargeFuel(inst, n, 4)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            if (n > inst.mem_len.?[@truncate(ins.a)] or d > inst.mem_len.?[@truncate(ins.a)] - n) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (n > 0 and inst.mem_data.?[@truncate(ins.a)] == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            if (n > 0) _ = c.memset(inst.mem_data.?[@truncate(ins.a)].? + @as(usize, @intCast(d)), val, @intCast(n));
            return OK;
        },
        0xfc000c => {
            if (sp.* < 3 or @as(u32, @truncate(ins.a)) >= m.nelems or @as(u32, @truncate(ins.b)) >= m.ntables or m.elems == null or m.tables == null or inst.elem_dropped == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const n = stack[sp.* - 1].lo & 0xffffffff;
            const s = stack[sp.* - 2].lo & 0xffffffff;
            const d = if (m.tables.?[@truncate(ins.b)].is64) stack[sp.* - 3].lo else stack[sp.* - 3].lo & 0xffffffff;
            sp.* -= 3;
            if (!chargeFuel(inst, n, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const seg = m.elems.?[@truncate(ins.a)];
            const seg_len: u64 = if (inst.elem_dropped.?[@truncate(ins.a)]) 0 else seg.nitems;
            if (n > seg_len or s > seg_len - n or n > instanceTableLen(inst, @truncate(ins.b)) or d > instanceTableLen(inst, @truncate(ins.b)) - n) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            {
                const dst_idx: u32 = @truncate(ins.b);
                const fill = instanceTableFill(inst, dst_idx);
                const sparse0 = instanceTableSparse(inst, dst_idx);
                if (sparse0 != null or tableFillOnly(inst, dst_idx)) {
                    var needed: usize = 0;
                    var any_nonfill = false;
                    var pi: u64 = 0;
                    while (pi < n) : (pi += 1) {
                        const v = elemValueAt(inst, @truncate(ins.a), @as(usize, @intCast(s + pi)));
                        if (v.lo == fill.lo and v.hi == fill.hi) continue;
                        any_nonfill = true;
                        if (sparse0 == null or !sparseHas(sparse0.?, d + pi)) {
                            needed += 1;
                            if (needed > TABLE_SPARSE_ENTRY_MAX) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                        }
                    }
                    if (!tableBulkPrepare(inst, dst_idx, needed, any_nonfill)) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                }
            }
            const dst_sparse: ?*SparseTable = instanceTableSparse(inst, @truncate(ins.b));
            var i: u64 = 0;
            while (i < n) : (i += 1) {
                const v = elemValueAt(inst, @truncate(ins.a), @as(usize, @intCast(s + i)));
                const ok = if (dst_sparse) |st| (sparsePutFast(st, d + i, v) or sparseSet(st, d + i, v)) else tableSet(inst, @truncate(ins.b), d + i, v);
                if (!ok) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
            }
            return OK;
        },
        0xfc000d => {
            if (@as(u32, @truncate(ins.a)) >= m.nelems or inst.elem_dropped == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            inst.elem_dropped.?[@truncate(ins.a)] = true;
            if (inst.elem_values) |all| {
                c.free(@ptrCast(all[@truncate(ins.a)]));
                all[@truncate(ins.a)] = null;
            }
            return OK;
        },
        0xfc000e => {
            if (sp.* < 3 or @as(u32, @truncate(ins.a)) >= m.ntables or @as(u32, @truncate(ins.b)) >= m.ntables or m.tables == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const n = if (m.tables.?[@truncate(ins.a)].is64 or m.tables.?[@truncate(ins.b)].is64) stack[sp.* - 1].lo else stack[sp.* - 1].lo & 0xffffffff;
            const s = if (m.tables.?[@truncate(ins.b)].is64) stack[sp.* - 2].lo else stack[sp.* - 2].lo & 0xffffffff;
            const d = if (m.tables.?[@truncate(ins.a)].is64) stack[sp.* - 3].lo else stack[sp.* - 3].lo & 0xffffffff;
            sp.* -= 3;
            if (!chargeFuel(inst, n, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            if (n > instanceTableLen(inst, @truncate(ins.b)) or s > instanceTableLen(inst, @truncate(ins.b)) - n or n > instanceTableLen(inst, @truncate(ins.a)) or d > instanceTableLen(inst, @truncate(ins.a)) - n) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const dense_both = instanceTableCell(inst, @truncate(ins.a)) == null and instanceTableCell(inst, @truncate(ins.b)) == null and !tableIsSparse(inst, @truncate(ins.a)) and !tableIsSparse(inst, @truncate(ins.b)) and inst.table_data != null and inst.table_data.?[@truncate(ins.a)] != null and inst.table_data.?[@truncate(ins.b)] != null and (inst.table_cap == null or (d + n <= inst.table_cap.?[@truncate(ins.a)] and s + n <= inst.table_cap.?[@truncate(ins.b)]));
            if (n > 0 and dense_both) {
                _ = c.memmove(inst.table_data.?[@truncate(ins.a)].? + @as(usize, @intCast(d)), inst.table_data.?[@truncate(ins.b)].? + @as(usize, @intCast(s)), @as(usize, @intCast(n)) * @sizeOf(V));
            } else if (n > 0) {
                const dst_idx: u32 = @truncate(ins.a);
                const fill = instanceTableFill(inst, dst_idx);
                const sparse0 = instanceTableSparse(inst, dst_idx);
                if (sparse0 != null or tableFillOnly(inst, dst_idx)) {
                    var needed: usize = 0;
                    var any_nonfill = false;
                    var pi: u64 = 0;
                    while (pi < n) : (pi += 1) {
                        const v = tableGet(inst, @truncate(ins.b), s + pi);
                        if (v.lo == fill.lo and v.hi == fill.hi) continue;
                        any_nonfill = true;
                        if (sparse0 == null or !sparseHas(sparse0.?, d + pi)) {
                            needed += 1;
                            if (needed > TABLE_SPARSE_ENTRY_MAX) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                        }
                    }
                    if (!tableBulkPrepare(inst, dst_idx, needed, any_nonfill)) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                }
                const dst_sparse: ?*SparseTable = instanceTableSparse(inst, @truncate(ins.a));
                const dst_cell = instanceTableCell(inst, @truncate(ins.a));
                const src_cell = instanceTableCell(inst, @truncate(ins.b));
                const reverse = ((@as(u32, @truncate(ins.a)) == @as(u32, @truncate(ins.b))) or (dst_cell != null and dst_cell == src_cell)) and d > s;
                var i: u64 = 0;
                while (i < n) : (i += 1) {
                    const j = if (reverse) n - 1 - i else i;
                    const v = tableGet(inst, @truncate(ins.b), s + j);
                    const ok = if (dst_sparse) |st| (sparsePutFast(st, d + j, v) or sparseSet(st, d + j, v)) else tableSet(inst, @truncate(ins.a), d + j, v);
                    if (!ok) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                }
            }
            return OK;
        },
        0xfc000f => {
            if (sp.* < 2 or @as(u32, @truncate(ins.a)) >= m.ntables or m.tables == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const delta = if (m.tables.?[@truncate(ins.a)].is64) stack[sp.* - 1].lo else stack[sp.* - 1].lo & 0xffffffff;
            const init = stack[sp.* - 2];
            sp.* -= 2;
            if (!chargeFuel(inst, delta, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            const idx: u32 = @truncate(ins.a);
            const old = tableGrow(inst, idx, delta, init) orelse {
                stack[sp.*] = .{ .lo = 0xffffffffffffffff };
                sp.* += 1;
                return OK;
            };
            stack[sp.*] = .{ .lo = if (m.tables.?[idx].is64) old else old & 0xffffffff };
            sp.* += 1;
            return OK;
        },
        0xfc0010 => {
            if (@as(u32, @truncate(ins.a)) >= m.ntables or m.tables == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            stack[sp.*] = .{ .lo = if (m.tables.?[@truncate(ins.a)].is64) instanceTableLen(inst, @truncate(ins.a)) else instanceTableLen(inst, @truncate(ins.a)) & 0xffffffff };
            sp.* += 1;
            return OK;
        },
        0xfc0011 => {
            if (sp.* < 3 or @as(u32, @truncate(ins.a)) >= m.ntables or m.tables == null) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            const n = if (m.tables.?[@truncate(ins.a)].is64) stack[sp.* - 1].lo else stack[sp.* - 1].lo & 0xffffffff;
            const val = stack[sp.* - 2];
            const d = if (m.tables.?[@truncate(ins.a)].is64) stack[sp.* - 3].lo else stack[sp.* - 3].lo & 0xffffffff;
            sp.* -= 3;
            if (!chargeFuel(inst, n, 0)) return setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
            if (n > instanceTableLen(inst, @truncate(ins.a)) or d > instanceTableLen(inst, @truncate(ins.a)) - n) return setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
            {
                const dst_idx: u32 = @truncate(ins.a);
                const fill = instanceTableFill(inst, dst_idx);
                if (val.lo == fill.lo and val.hi == fill.hi) {
                    if (instanceTableSparse(inst, dst_idx)) |st| sparseDeleteRange(st, d, d + n);
                    if (!tableFillOnly(inst, dst_idx) and !tableIsSparse(inst, dst_idx)) {
                        var fi: u64 = 0;
                        while (fi < n) : (fi += 1) {
                            if (!tableSet(inst, dst_idx, d + fi, val)) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                        }
                    }
                    return OK;
                }
                const sparse0 = instanceTableSparse(inst, dst_idx);
                if (sparse0 != null or tableFillOnly(inst, dst_idx)) {
                    var needed: usize = 0;
                    if (sparse0) |st| {
                        var pi: u64 = 0;
                        while (pi < n) : (pi += 1) {
                            if (!sparseHas(st, d + pi)) {
                                needed += 1;
                                if (needed > TABLE_SPARSE_ENTRY_MAX) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                            }
                        }
                    } else {
                        if (n > TABLE_SPARSE_ENTRY_MAX) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                        needed = @intCast(n);
                    }
                    if (!tableBulkPrepare(inst, dst_idx, needed, true)) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                }
            }
            const dst_sparse: ?*SparseTable = instanceTableSparse(inst, @truncate(ins.a));
            var i: u64 = 0;
            while (i < n) : (i += 1) {
                const ok = if (dst_sparse) |st| (sparsePutFast(st, d + i, val) or sparseSet(st, d + i, val)) else tableSet(inst, @truncate(ins.a), d + i, val);
                if (!ok) return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
            }
            return OK;
        },
        else => {},
    }
    if (op >= 0xfe0000) return execAtomicCap(inst, ins, stack, sp, stack_cap);
    if (op < 0xfd0000) return setTrap(inst, TRAP_UNREACHABLE, "unsupported instruction");
    return execSimdCap(inst, ins, stack, sp, stack_cap);
}
fn elemItemIsGlobal(item: i64) bool {
    const bits: u64 = @bitCast(item);
    return (bits >> 63) != 0 and bits != 0xffffffffffffffff;
}
fn elemValueAt(inst: *Instance, seg_idx: u32, idx: usize) V {
    if (inst.module.elems == null or seg_idx >= inst.module.nelems) return .{ .lo = REF_NULL_BITS };
    const seg = inst.module.elems.?[seg_idx];
    if (idx >= seg.nitems) return .{ .lo = REF_NULL_BITS };
    if (inst.elem_values) |all| {
        if (all[seg_idx]) |vals| return vals[idx];
    }
    const items = seg.items orelse return .{ .lo = REF_NULL_BITS };
    return elemValue(inst, items[idx]);
}
fn elemValue(inst: *Instance, item: i64) V {
    if (item >= 0) return .{ .lo = funcRefBits(@intCast(item)) };
    const bits: u64 = @bitCast(item);
    if ((bits >> 63) != 0 and bits != 0xffffffffffffffff) {
        const gi64: u64 = bits & 0x7fffffffffffffff;
        if (gi64 < inst.module.nglobals) return instanceGlobalValue(inst, @truncate(gi64));
    }
    return .{ .lo = 0xffffffffffffffff };
}
pub fn castOk(inst: *Instance, v: V, target_t: u8, target_heap: i32, nullable: bool) bool {
    return gcCastOk(inst, v, target_t, target_heap, nullable);
}
pub fn gcAllocSplit(inst: *Instance, sub: u32, type_idx: u32, seg_or_count: u32, lo: [*]u64, hi: [*]u64, sp: u32) u64 {
    const m = inst.module;
    if (type_idx >= m.ntypes or m.typedefs == null) {
        _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
        return 0;
    }
    const def = m.typedefs.?[type_idx];
    switch (sub) {
        0, 1 => {
            if (def.kind != 1) {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            }
            if (sub == 0 and sp < def.nfields) {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            }
            const obj = newGcObjMode(inst, type_idx, 1, def.nfields, sub == 0) orelse {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            };
            if (sub == 0) {
                const base = sp - def.nfields;
                for (0..def.nfields) |i| obj.fields.?[i] = .{ .lo = lo[base + i], .hi = hi[base + i] };
            }
            return @intFromPtr(obj);
        },
        6, 7 => {
            if (def.kind != 2) {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            }
            if (sp < 1 or (sub != 7 and sp < 2)) {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            }
            const len: u32 = @truncate(lo[sp - 1] & 0xffffffff);
            if (len > 100000000) {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "array too large");
                return 0;
            }
            const obj = newGcObjMode(inst, type_idx, 2, len, sub == 6) orelse {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            };
            if (sub == 6) {
                const init = V{ .lo = lo[sp - 2], .hi = hi[sp - 2] };
                for (0..len) |i| obj.fields.?[i] = init;
            }
            return @intFromPtr(obj);
        },
        8 => {
            if (def.kind != 2) {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            }
            const count = seg_or_count;
            if (sp < count) {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            }
            const obj = newGcObjMode(inst, type_idx, 2, count, true) orelse {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            };
            const base = sp - count;
            for (0..count) |i| obj.fields.?[i] = .{ .lo = lo[base + i], .hi = hi[base + i] };
            return @intFromPtr(obj);
        },
        9 => {
            if (def.kind != 2 or seg_or_count >= m.ndatas or m.datas == null) {
                _ = setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                return 0;
            }
            const seg = m.datas.?[seg_or_count];
            if (sp < 2) {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            }
            const len: u32 = @truncate(lo[sp - 1] & 0xffffffff);
            if (!chargeFuel(inst, len, 0)) {
                _ = setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
                return 0;
            }
            const offset: u32 = @truncate(lo[sp - 2] & 0xffffffff);
            if (def.nfields < 1 or def.fields == null) {
                _ = setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
                return 0;
            }
            const ft = def.fields.?[0];
            const esize = gcElemSize(ft);
            const dropped = if (inst.data_dropped) |dd| dd[seg_or_count] else false;
            const seg_len: u64 = if (dropped) 0 else seg.len;
            if (len > 0 and seg.data == null) {
                _ = setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                return 0;
            }
            if (@as(u64, offset) + @as(u64, len) * esize > seg_len) {
                _ = setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                return 0;
            }
            const obj = newGcObjMode(inst, type_idx, 2, len, true) orelse {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            };
            for (0..len) |i| {
                var bits: u64 = 0;
                var hbits: u64 = 0;
                for (0..esize) |j| {
                    const byte = seg.data.?[offset + i * esize + j];
                    if (j < 8) {
                        bits |= @as(u64, byte) << @intCast(j * 8);
                    } else {
                        hbits |= @as(u64, byte) << @intCast((j - 8) * 8);
                    }
                }
                obj.fields.?[i] = .{ .lo = bits, .hi = hbits };
            }
            return @intFromPtr(obj);
        },
        10 => {
            if (def.kind != 2 or seg_or_count >= m.nelems or m.elems == null) {
                _ = setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                return 0;
            }
            const seg = m.elems.?[seg_or_count];
            if (sp < 2) {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            }
            const len: u32 = @truncate(lo[sp - 1] & 0xffffffff);
            if (!chargeFuel(inst, len, 0)) {
                _ = setTrap(inst, TRAP_FUEL, trapMsg(TRAP_FUEL));
                return 0;
            }
            const offset: u32 = @truncate(lo[sp - 2] & 0xffffffff);
            const dropped = if (inst.elem_dropped) |dd| dd[seg_or_count] else false;
            const seg_len: u64 = if (dropped) 0 else seg.nitems;
            if (@as(u64, offset) + len > seg_len) {
                _ = setTrap(inst, TRAP_OOB, trapMsg(TRAP_OOB));
                return 0;
            }
            const obj = newGcObjMode(inst, type_idx, 2, len, true) orelse {
                _ = setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
                return 0;
            };
            for (0..len) |i| obj.fields.?[i] = elemValueAt(inst, seg_or_count, offset + i);
            return @intFromPtr(obj);
        },
        else => {
            _ = setTrap(inst, TRAP_UNREACHABLE, "unsupported GC instruction");
            return 0;
        },
    }
}
pub fn execGcInstr(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32) c_int {
    return execGc(inst, ins, stack, sp);
}
pub fn execGcInstrCap(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32, stack_cap: usize) c_int {
    return execGcCap(inst, ins, stack, sp, stack_cap);
}
pub fn execSimdInstr(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32) c_int {
    return execSimd(inst, ins, stack, sp);
}
pub fn execSimdInstrCap(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32, stack_cap: usize) c_int {
    return execSimdCap(inst, ins, stack, sp, stack_cap);
}
pub fn execAtomicInstr(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32) c_int {
    return execAtomic(inst, ins, stack, sp);
}
pub fn execAtomicInstrCap(inst: *Instance, ins: Instr, stack: [*]V, sp: *u32, stack_cap: usize) c_int {
    return execAtomicCap(inst, ins, stack, sp, stack_cap);
}
pub fn execMiscInstr(inst: *Instance, func: *Func, ins: Instr, stack: [*]V, sp: *u32) c_int {
    return execMisc(inst, func, ins, stack, sp);
}
pub fn execMiscInstrCap(inst: *Instance, func: *Func, ins: Instr, stack: [*]V, sp: *u32, stack_cap: usize) c_int {
    return execMiscCap(inst, func, ins, stack, sp, stack_cap);
}
pub fn throwTag(inst: *Instance, tag_idx: u32, args: [*]const V, nargs: u32) c_int {
    if (tag_idx >= inst.module.ntags or inst.module.tags == null or inst.module.types == null) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
    if (inst.module.tags.?[tag_idx].type_idx >= inst.module.ntypes) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
    const tt = inst.module.types.?[inst.module.tags.?[tag_idx].type_idx];
    if (tt.nparams > 0 and tt.params == null) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
    if (nargs != tt.nparams) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
    for (0..nargs) |ai| {
        const ah: i32 = if (tt.params_heap) |h| h[ai] else -1;
        const an: bool = if (tt.params_nullable) |h| h[ai] else true;
        if (!validateHostValue(inst, tt.params.?[ai], ah, an, args[ai])) return setTrap(inst, TRAP_TYPE_MISMATCH, trapMsg(TRAP_TYPE_MISMATCH));
    }
    const exc = newExc(inst, tag_idx, args, nargs) orelse return setTrap(inst, TRAP_STACK_OVERFLOW, "out of memory");
    inst.pending_exc = exc;
    inst.trap_code = TRAP_EXCEPTION;
    return ERR_EXCEPTION;
}
pub fn throwRef(inst: *Instance, v: V) c_int {
    inst.pending_exc = excChecked(inst, v.lo) orelse return setTrap(inst, TRAP_NULL_REF, trapMsg(TRAP_NULL_REF));
    inst.trap_code = TRAP_EXCEPTION;
    return ERR_EXCEPTION;
}
pub fn excTagMatches(inst: *Instance, tag_idx: u32) bool {
    const exc = inst.pending_exc orelse return false;
    return exc.tag_id != 0 and tag_idx < inst.module.ntags and inst.tag_ids != null and inst.tag_ids.?[tag_idx] == exc.tag_id;
}
pub fn excFreeRef(inst: *Instance, bits: u64) bool {
    if (inst.depth != 0 or jitActiveDepth(inst) != 0 or inst.gc_collecting) return false;
    const exc = excChecked(inst, bits) orelse return false;
    if (inst.pending_exc == exc) return false;
    if (exc.prev) |pv| {
        pv.next = exc.next;
    } else if (inst.exc_list == exc) {
        inst.exc_list = exc.next;
    } else {
        return false;
    }
    if (exc.next) |nx| nx.prev = exc.prev;
    if (inst.exc_count > 0) inst.exc_count -= 1;
    excIndexDelete(inst, exc);
    excSlotRelease(inst, exc);
    quarantineExc(inst, exc);
    return true;
}
pub const REF_CLASS_NULL: u32 = 0;
pub const REF_CLASS_I31: u32 = 1;
pub const REF_CLASS_STRUCT: u32 = 2;
pub const REF_CLASS_ARRAY: u32 = 3;
pub const REF_CLASS_EXTERN_BOX: u32 = 4;
pub const REF_CLASS_EXN: u32 = 5;
pub const REF_CLASS_FUNCREF: u32 = 6;
pub const REF_CLASS_UNKNOWN: u32 = 7;
pub fn refClassify(inst: *Instance, bits: u64) u32 {
    if (bits == 0xffffffffffffffff) return REF_CLASS_NULL;
    if (bits & 7 == 3 and excChecked(inst, bits) != null) return REF_CLASS_EXN;
    if (i31BitsValid(bits)) return REF_CLASS_I31;
    if (funcRefIndexBits(bits)) |fi| {
        if (fi < inst.module.nfuncs) return REF_CLASS_FUNCREF;
        return REF_CLASS_UNKNOWN;
    }
    if (gcObjChecked(inst, .{ .lo = bits })) |obj| {
        return switch (obj.kind) {
            1 => REF_CLASS_STRUCT,
            2 => REF_CLASS_ARRAY,
            GC_KIND_EXTERN_BOX, GC_KIND_EXTERN_WRAP => REF_CLASS_EXTERN_BOX,
            else => REF_CLASS_UNKNOWN,
        };
    }
    return REF_CLASS_UNKNOWN;
}
pub fn destroyInstance(inst: *Instance) void {
    if (tombCheck(&tomb_instance_ring, @intFromPtr(inst))) return;
    if (@atomicLoad(bool, &inst.destroying, .seq_cst)) return;
    if (inst.call_lock_depth != 0 and callLockReentrant(inst)) {
        @atomicStore(bool, &inst.destroy_pending, true, .seq_cst);
        return;
    }
    var cur = @atomicLoad(u32, &inst.life_state, .seq_cst);
    while (true) {
        if (cur & LIFE_DESTROYING != 0) return;
        const next = LIFE_DESTROYING | (if ((cur & LIFE_COUNT_MASK) > 0) (cur & LIFE_COUNT_MASK) - 1 else 0);
        if (@cmpxchgWeak(u32, &inst.life_state, cur, next, .seq_cst, .seq_cst)) |actual| {
            cur = actual;
            continue;
        }
        @atomicStore(bool, &inst.destroying, true, .seq_cst);
        @atomicStore(bool, &inst.destroy_pending, true, .seq_cst);
        if (next == LIFE_DESTROYING) destroyInstanceFinal(inst);
        return;
    }
}
fn destroyInstanceFinal(inst: *Instance) void {
    tombAdd(&tomb_instance_ring, &tomb_instance_head, @intFromPtr(inst));
    callLockAcquireRaw(inst);
    @atomicStore(bool, &inst.destroying, true, .seq_cst);
    if (inst.jit_bg_shutdown) |shutdown| {
        callLockReleaseRaw(inst);
        shutdown(inst);
        callLockAcquireRaw(inst);
    }
    @atomicStore(bool, &inst.destroy_pending, false, .seq_cst);
    callLockHeldRemove(inst);
    const m = inst.module;
    if (inst.jit_entries) |entries| {
        for (0..(if (m.funcs_cap > 0) @min(m.nfuncs, m.funcs_cap) else m.nfuncs)) |i| {
            if (inst.jit_destroy_entry) |destroy| destroy(&entries[i]);
        }
        c.free(@ptrCast(entries));
    }
    c.free(@ptrCast(inst.host_fns));
    c.free(@ptrCast(inst.host_ud));
    if (inst.mem_data) |data| {
        for (0..(if (m.mems_cap > 0) @min(m.nmems, m.mems_cap) else m.nmems)) |i| {
            var is_shared = false;
            if (inst.mem_shared) |shared| {
                if (shared[i]) |sm| {
                    sharedRelease(sm);
                    is_shared = true;
                }
            }
            if (!is_shared) {
                if (inst.mem_mapped != null and inst.mem_mapped.?[i] and data[i] != null) {
                    releaseMemory(@ptrCast(data[i].?), if (inst.mem_capacity) |cap| cap[i] else if (inst.mem_len) |ml| ml[i] else 0);
                } else {
                    c.free(data[i]);
                }
            }
        }
        c.free(@ptrCast(data));
    }
    c.free(@ptrCast(inst.mem_capacity));
    c.free(inst.mem_mapped);
    c.free(@ptrCast(inst.mem_shared));
    c.free(@ptrCast(inst.jit_call_counts));
    c.free(@ptrCast(inst.jit_rejected));
    c.free(@ptrCast(inst.mem_len));
    c.free(@ptrCast(inst.mem_max));
    if (inst.table_data) |data| {
        for (0..(if (m.tables_cap > 0) @min(m.ntables, m.tables_cap) else m.ntables)) |i| c.free(data[i]);
        c.free(@ptrCast(data));
    }
    if (inst.table_sparse) |all| {
        for (0..(if (m.tables_cap > 0) @min(m.ntables, m.tables_cap) else m.ntables)) |i| {
            if (all[i]) |st| sparseDestroy(st);
        }
        c.free(@ptrCast(all));
    }
    c.free(@ptrCast(inst.table_len));
    c.free(@ptrCast(inst.table_max));
    c.free(@ptrCast(inst.table_cap));
    c.free(@ptrCast(inst.globals));
    if (inst.global_cells) |cells| {
        for (0..(if (m.globals_cap > 0) @min(m.nglobals, m.globals_cap) else m.nglobals)) |i| {
            if (cells[i]) |cell| sharedGlobalCellRelease(cell);
        }
        c.free(@ptrCast(cells));
    }
    if (inst.table_cells) |cells| {
        for (0..(if (m.tables_cap > 0) @min(m.ntables, m.tables_cap) else m.ntables)) |i| {
            if (cells[i]) |cell| sharedTableCellRelease(cell);
        }
        c.free(@ptrCast(cells));
    }
    c.free(@ptrCast(inst.elem_dropped));
    c.free(@ptrCast(inst.data_dropped));
    c.free(@ptrCast(inst.tag_ids));
    c.free(@ptrCast(inst.tail_args));
    var gcobj = inst.gc_list;
    var gc_guard: usize = 0;
    while (gcobj) |o| {
        gc_guard += 1;
        if (gc_guard > 268435456) break;
        const next = o.next;
        if (o.arena == null) c.free(o);
        gcobj = next;
    }
    c.free(@ptrCast(inst.gc_mark_table));
    c.free(@ptrCast(inst.gc_mark_work));
    c.free(@ptrCast(inst.gc_index));
    c.free(@ptrCast(inst.exc_index));
    c.free(@ptrCast(inst.exc_slots));
    c.free(@ptrCast(inst.exc_slot_gens));
    c.free(@ptrCast(inst.exc_free_slots));
    c.free(@ptrCast(inst.table_fill));
    if (inst.elem_values) |all| {
        for (0..m.nelems) |ei| c.free(all[ei]);
        c.free(@ptrCast(all));
    }
    if (inst.jit_feedback) |fb| {
        if (@intFromPtr(fb) != 8) c.free(@ptrCast(fb));
    }
    c.free(@ptrCast(inst.import_ids));
    c.free(inst.global_cell_first);
    c.free(inst.table_cell_first);
    c.free(@ptrCast(inst.extern_intern_keys));
    c.free(@ptrCast(inst.extern_intern_vals));
    var large_cached = inst.gc_large_free;
    var large_guard: usize = 0;
    while (large_cached) |cached| {
        large_guard += 1;
        if (large_guard > 1048576) break;
        const next_cached = cached.next;
        c.free(cached);
        large_cached = next_cached;
    }
    var arena_blk = inst.gc_arena_blocks;
    var arena_guard: usize = 0;
    while (arena_blk) |blk| {
        arena_guard += 1;
        if (arena_guard > 1048576) break;
        const next = blk.next;
        c.free(@ptrCast(blk.base));
        c.free(blk);
        arena_blk = next;
    }
    var exc = inst.exc_list;
    var exc_guard: usize = 0;
    while (exc) |e| {
        exc_guard += 1;
        if (exc_guard > 8388608) break;
        const next = e.next;
        freeExc(e);
        exc = next;
    }
    if (inst.exc_quarantine) |ring| {
        for (0..@min(inst.exc_quarantine_cap, 1048576)) |qi| {
            if (ring[qi]) |e| freeExc(e);
        }
        c.free(@ptrCast(ring));
    }
    var hroot = inst.gc_roots;
    var hguard: usize = 0;
    while (hroot) |r| {
        if (hguard >= 1048576) break;
        hguard += 1;
        const next = r.next;
        if (r.owned) {
            c.free(@constCast(r.w1_types));
            c.free(@ptrCast(@constCast(r.w1_heaps)));
            c.free(r);
        } else {
            r.next = null;
            r.prev = null;
            r.in_list = false;
            r.owner = null;
            r.host_slots_registered = 0;
        }
        hroot = next;
    }
    inst.gc_roots = null;
    inst.host_root_count = 0;
    inst.host_slot_total = 0;
    c.free(inst);
}
const ImportIndex = struct {
    slots: ?[*]usize = null,
    cap: usize = 0,
    seed: u64 = 0,
    fn hash(self: *const ImportIndex, module: [*:0]const u8, name: [*:0]const u8, kind: i32) usize {
        var h = hashBytes(module, c.strlen(module)) ^ self.seed;
        h ^= hashBytes(name, c.strlen(name)) *% 0x9e3779b97f4a7c15;
        h ^= @as(u64, @bitCast(@as(i64, kind))) *% 0xbf58476d1ce4e5b9;
        return @truncate(mix64(h));
    }
    fn build(self: *ImportIndex, imports: ?[*]const Import, n: usize) void {
        const list = imports orelse return;
        if (n < 32 or n > 4194304) return;
        self.seed = atomicRmwU64(&next_sparse_seed, 0, 0x9e3779b97f4a7c15) ^ @intFromPtr(self);
        var cap: usize = 64;
        while (cap < n * 2 + 1) cap *= 2;
        const slots = allocArray(usize, cap) orelse return;
        for (0..n) |i| {
            const imp = &list[i];
            if (imp.module == null or imp.name == null) continue;
            var h = self.hash(imp.module.?, imp.name.?, imp.kind);
            var probes: usize = 0;
            while (slots[h & (cap - 1)] != 0 and probes < cap) : (probes += 1) {
                const existing = &list[slots[h & (cap - 1)] - 1];
                if (existing.module != null and existing.name != null and existing.kind == imp.kind and c.strcmp(existing.module.?, imp.module.?) == 0 and c.strcmp(existing.name.?, imp.name.?) == 0) break;
                h += 1;
            }
            if (slots[h & (cap - 1)] == 0) slots[h & (cap - 1)] = i + 1;
        }
        self.slots = slots;
        self.cap = cap;
    }
    fn find(self: *const ImportIndex, imports: ?[*]const Import, n: usize, decl: ImportDecl) ?*const Import {
        const list = imports orelse return null;
        if (decl.module == null or decl.name == null) return null;
        if (self.slots) |slots| {
            if (self.cap == 0 or (self.cap & (self.cap - 1)) != 0) {
                for (0..n) |i| {
                    const imp = &list[i];
                    if (imp.kind != decl.kind) continue;
                    if (imp.module == null or imp.name == null) continue;
                    if (c.strcmp(imp.module.?, decl.module.?) == 0 and c.strcmp(imp.name.?, decl.name.?) == 0) return imp;
                }
                return null;
            }
            var h = self.hash(decl.module.?, decl.name.?, decl.kind);
            var probes: usize = 0;
            while (probes < @min(self.cap, 512) and slots[h & (self.cap - 1)] != 0) : (probes += 1) {
                const slot = slots[h & (self.cap - 1)];
                if (slot > n) break;
                const imp = &list[slot - 1];
                if (imp.module == null or imp.name == null) break;
                if (imp.kind == decl.kind and c.strcmp(imp.module.?, decl.module.?) == 0 and c.strcmp(imp.name.?, decl.name.?) == 0) return imp;
                h += 1;
            }
            if (probes < 512 and probes < self.cap and slots[h & (self.cap - 1)] == 0) return null;
        }
        for (0..n) |i| {
            const imp = &list[i];
            if (imp.kind != decl.kind) continue;
            if (imp.module == null or imp.name == null) continue;
            if (c.strcmp(imp.module.?, decl.module.?) == 0 and c.strcmp(imp.name.?, decl.name.?) == 0) return imp;
        }
        return null;
    }
    fn deinit(self: *ImportIndex) void {
        c.free(@ptrCast(self.slots));
        self.slots = null;
        self.cap = 0;
    }
};
pub fn instantiate(m: *Module, imports: ?[*]const Import, nimports: usize, err: ?[*]u8, errcap: usize) ?*Instance {
    return instantiateWithShared(m, imports, nimports, null, 0, err, errcap);
}
fn importRefMatch(m: *Module, imp: *const Import, expect_t: u8, expect_heap: i32, expect_nullable: bool) bool {
    const r: u32 = @bitCast(imp.value.reserved);
    if (r & 1 == 0) return true;
    const provided_t: u8 = if (imp.value.type >= 0 and imp.value.type <= 16) @intCast(imp.value.type) else return false;
    const provided_nullable = r & 4 != 0;
    const heap_code: i32 = @intCast((r >> 8) & 0xffffff);
    const provided_heap: i32 = if (heap_code == 0) -1 else heap_code - 1;
    if (!importProvidedTypeOk(m, provided_t, provided_heap)) return false;
    return valSubtypeN(m, provided_t, provided_heap, provided_nullable, expect_t, expect_heap, expect_nullable);
}
pub const ImportTypeInfo = extern struct {
    params: ?[*]const u8 = null,
    params_heap: ?[*]const i32 = null,
    params_nullable: ?[*]const bool = null,
    nparams: u32 = 0,
    results: ?[*]const u8 = null,
    results_heap: ?[*]const i32 = null,
    results_nullable: ?[*]const bool = null,
    nresults: u32 = 0,
    identity: u64 = 0,
    kind_flags: u32 = 0,
};
fn importProvidedTypeOk(m: *Module, t: u8, heap: i32) bool {
    if (t > VT_NOEXN) return false;
    if (heap < -1 or (heap >= 0 and @as(u64, @intCast(heap)) >= m.ntypes)) return false;
    if (heap >= 0 and t != VT_ANYREF) return false;
    return true;
}
const ImportMatchDir = enum { provided_sub, declared_sub, invariant };
fn importTypeListMatch(m: *Module, types: ?[*]const u8, heaps: ?[*]const i32, nullables: ?[*]const bool, n: u32, expect: ?[*]u8, expect_heap: ?[*]i32, expect_nullable: ?[*]bool, nexpect: u32, dir: ImportMatchDir) bool {
    if (n != nexpect) return false;
    if (n > 0 and (types == null or expect == null)) return false;
    for (0..n) |i| {
        const pt = types.?[i];
        const ph: i32 = if (heaps) |hh| hh[i] else -1;
        const pn: bool = if (nullables) |hh| hh[i] else true;
        const et = expect.?[i];
        const eh: i32 = if (expect_heap) |hh| hh[i] else -1;
        const en: bool = if (expect_nullable) |hh| hh[i] else true;
        if (!importProvidedTypeOk(m, pt, ph)) return false;
        const fwd = valSubtypeN(m, pt, ph, pn, et, eh, en);
        const rev = valSubtypeN(m, et, eh, en, pt, ph, pn);
        const ok = switch (dir) {
            .provided_sub => fwd,
            .declared_sub => rev,
            .invariant => fwd and rev,
        };
        if (!ok) return false;
    }
    return true;
}
fn importSingleMatch(m: *Module, info: ImportTypeInfo, expect_t: u8, expect_heap: i32, expect_nullable: bool, dir: ImportMatchDir) bool {
    if (info.nparams != 1 or info.params == null) return false;
    var et_arr = [_]u8{expect_t};
    var eh_arr = [_]i32{expect_heap};
    var en_arr = [_]bool{expect_nullable};
    return importTypeListMatch(m, info.params, info.params_heap, info.params_nullable, 1, &et_arr, &eh_arr, &en_arr, 1, dir);
}
pub fn instantiateWithShared(m: *Module, imports: ?[*]const Import, nimports: usize, shared_handles: ?[*]const ?*SharedMemory, nshared: usize, err: ?[*]u8, errcap: usize) ?*Instance {
    return instantiateImpl(m, imports, nimports, shared_handles, nshared, null, 0, err, errcap);
}
pub fn instantiateWithImportTypes(m: *Module, imports: ?[*]const Import, nimports: usize, infos: ?[*]const ImportTypeInfo, ninfos: usize, err: ?[*]u8, errcap: usize) ?*Instance {
    return instantiateImpl(m, imports, nimports, null, 0, infos, ninfos, err, errcap);
}
fn instantiateImpl(m: *Module, imports: ?[*]const Import, nimports: usize, shared_handles: ?[*]const ?*SharedMemory, nshared: usize, infos: ?[*]const ImportTypeInfo, ninfos: usize, err: ?[*]u8, errcap: usize) ?*Instance {
    if (nimports > 16777216 or ninfos > 16777216) {
        abi.setErr(err, errcap, "too many imports");
        return null;
    }
    if (m.ntypes > 67108864 or m.nfuncs > 67108864 or m.ntables > 67108864 or m.nmems > 67108864 or m.nglobals > 67108864 or m.nexports > 67108864 or m.nimports > 67108864 or m.nelems > 67108864 or m.ndatas > 67108864 or m.ntags > 67108864) {
        abi.setErr(err, errcap, "module is too large");
        return null;
    }
    if ((m.ntypes > 0 and (m.types == null or m.typedefs == null)) or (m.nfuncs > 0 and m.funcs == null) or (m.ntables > 0 and m.tables == null) or (m.nmems > 0 and m.mems == null) or (m.nglobals > 0 and m.globals == null) or (m.nexports > 0 and m.exports == null) or (m.nimports > 0 and m.imports == null) or (m.nelems > 0 and m.elems == null) or (m.ndatas > 0 and m.datas == null) or (m.ntags > 0 and m.tags == null)) {
        abi.setErr(err, errcap, "module is incomplete");
        return null;
    }
    if ((m.types_cap > 0 and m.ntypes > m.types_cap) or (m.typedefs_cap > 0 and m.ntypes > m.typedefs_cap) or (m.funcs_cap > 0 and m.nfuncs > m.funcs_cap) or (m.tables_cap > 0 and m.ntables > m.tables_cap) or (m.mems_cap > 0 and m.nmems > m.mems_cap) or (m.globals_cap > 0 and m.nglobals > m.globals_cap) or (m.tags_cap > 0 and m.ntags > m.tags_cap) or (m.imports_cap > 0 and m.nimports > m.imports_cap)) {
        abi.setErr(err, errcap, "module is incomplete");
        return null;
    }
    if (m.start < -1 or (m.start >= 0 and @as(u64, @intCast(m.start)) >= m.nfuncs)) {
        abi.setErr(err, errcap, "module start function is out of range");
        return null;
    }
    if (m.funcs) |funcs| {
        for (0..m.nfuncs) |fi| {
            if (funcs[fi].type_idx >= m.ntypes) {
                abi.setErr(err, errcap, "module function type is out of range");
                return null;
            }
        }
    }
    if (m.tags) |tags| {
        for (0..m.ntags) |ti| {
            if (tags[ti].type_idx >= m.ntypes) {
                abi.setErr(err, errcap, "module tag type is out of range");
                return null;
            }
        }
    }
    if (m.imports) |decls| {
        for (0..m.nimports) |di| {
            const decl = decls[di];
            const limit: u32 = switch (decl.kind) {
                0 => m.nfuncs,
                1 => m.ntables,
                2 => m.nmems,
                3 => m.nglobals,
                4 => m.ntags,
                else => 0,
            };
            if (decl.kind > 4 or decl.index >= limit or decl.module == null or decl.name == null) {
                abi.setErr(err, errcap, "module import declaration is out of range");
                return null;
            }
        }
    }
    if (m.elems) |elems| {
        for (0..m.nelems) |ei| {
            const seg = elems[ei];
            if (seg.active and seg.table >= m.ntables) {
                abi.setErr(err, errcap, "element segment table is out of range");
                return null;
            }
            if (seg.nitems > 16777216 or (seg.nitems > 0 and seg.items == null and seg.exprs == null) or (seg.exprs != null and seg.nitems > 0 and seg.nexprs == null)) {
                abi.setErr(err, errcap, "element segment is incomplete");
                return null;
            }
        }
    }
    if (m.datas) |datas| {
        for (0..m.ndatas) |di| {
            const seg = datas[di];
            if (seg.active and (seg.mem >= m.nmems or (seg.len > 0 and seg.data == null))) {
                abi.setErr(err, errcap, "data segment is incomplete");
                return null;
            }
        }
    }
    const inst = abi.create(Instance) orelse {
        abi.setErr(err, errcap, "out of memory");
        return null;
    };
    tombRemove(&tomb_instance_ring, @intFromPtr(inst));
    inst.module = m;
    inst.life_state = 1;
    inst.call_lock_gen = atomicRmwU64(&next_instance_gen, 0, 1) + 1;
    inst.extern_intern_seed = atomicRmwU64(&next_sparse_seed, 0, 0x9e3779b97f4a7c15) ^ inst.call_lock_gen;
    inst.fuel = 4000000000;
    inst.tail_func = -1;
    inst.gc_threshold = 1048576;
    inst.gc_hard_cap = 536870912;
    inst.gc_arena_budget = -1;
    const fail = struct {
        fn f(it: *Instance, e: ?[*]u8, cap: usize, msg: [*:0]const u8) ?*Instance {
            destroyInstance(it);
            abi.setErr(e, cap, msg);
            return null;
        }
    }.f;
    inst.host_fns = allocArray(?HostFn, m.nfuncs) orelse return fail(inst, err, errcap, "out of memory");
    inst.host_ud = allocArray(?*anyopaque, m.nfuncs) orelse return fail(inst, err, errcap, "out of memory");
    inst.mem_data = allocArray(?[*]u8, m.nmems) orelse return fail(inst, err, errcap, "out of memory");
    inst.mem_shared = allocArray(?*SharedMemory, m.nmems) orelse return fail(inst, err, errcap, "out of memory");
    inst.mem_len = allocArray(u64, m.nmems) orelse return fail(inst, err, errcap, "out of memory");
    inst.mem_max = allocArray(i64, m.nmems) orelse return fail(inst, err, errcap, "out of memory");
    inst.mem_capacity = allocArray(u64, m.nmems) orelse return fail(inst, err, errcap, "out of memory");
    inst.mem_mapped = allocArray(bool, m.nmems) orelse return fail(inst, err, errcap, "out of memory");
    inst.table_data = allocArray(?[*]V, m.ntables) orelse return fail(inst, err, errcap, "out of memory");
    inst.table_sparse = allocArray(?*SparseTable, m.ntables) orelse return fail(inst, err, errcap, "out of memory");
    inst.table_len = allocArray(u64, m.ntables) orelse return fail(inst, err, errcap, "out of memory");
    inst.table_max = allocArray(i64, m.ntables) orelse return fail(inst, err, errcap, "out of memory");
    inst.table_cap = allocArray(u64, m.ntables) orelse return fail(inst, err, errcap, "out of memory");
    inst.table_fill = allocArray(V, m.ntables) orelse return fail(inst, err, errcap, "out of memory");
    for (0..m.ntables) |ti| inst.table_fill.?[ti] = .{ .lo = 0xffffffffffffffff };
    inst.globals = allocArray(V, m.nglobals) orelse return fail(inst, err, errcap, "out of memory");
    inst.global_cells = allocArray(?*SharedGlobalCell, m.nglobals) orelse return fail(inst, err, errcap, "out of memory");
    inst.table_cells = allocArray(?*SharedTableCell, m.ntables) orelse return fail(inst, err, errcap, "out of memory");
    inst.tag_ids = allocArray(u64, m.ntags) orelse return fail(inst, err, errcap, "out of memory");
    inst.elem_dropped = allocArray(bool, m.nelems) orelse return fail(inst, err, errcap, "out of memory");
    inst.data_dropped = allocArray(bool, m.ndatas) orelse return fail(inst, err, errcap, "out of memory");
    var import_index = ImportIndex{};
    import_index.build(imports, nimports);
    defer import_index.deinit();
    inst.import_ids = allocArray(u64, m.nimports) orelse return fail(inst, err, errcap, "out of memory");
    var identity_keys: ?[*]u64 = null;
    var identity_vals: ?[*]u32 = null;
    var identity_cap: usize = 0;
    if (m.nimports > 64) {
        identity_cap = 128;
        while (identity_cap < @as(usize, m.nimports) * 2) identity_cap *= 2;
        identity_keys = allocArray(u64, identity_cap);
        identity_vals = allocArray(u32, identity_cap);
        if (identity_keys == null or identity_vals == null) {
            c.free(@ptrCast(identity_keys));
            c.free(@ptrCast(identity_vals));
            return fail(inst, err, errcap, "out of memory");
        } else {
            for (0..identity_cap) |ii| identity_vals.?[ii] = 0xffffffff;
        }
    }
    defer {
        c.free(@ptrCast(identity_keys));
        c.free(@ptrCast(identity_vals));
    }
    const identity_seed = atomicRmwU64(&next_sparse_seed, 0, 0x9e3779b97f4a7c15) ^ inst.call_lock_gen;
    const alias_first = allocArray(u32, m.nimports) orelse return fail(inst, err, errcap, "out of memory");
    defer c.free(@ptrCast(alias_first));
    for (0..m.nimports) |ai| alias_first[ai] = 0xffffffff;
    var i: u32 = 0;
    while (i < m.nimports) : (i += 1) {
        const decl = m.imports.?[i];
        if (infos != null and i < ninfos and infos.?[i].kind_flags & 1 != 0) {
            const info = infos.?[i];
            inst.import_ids.?[i] = info.identity;
            if (info.identity != 0) {
                const identity_key = info.identity ^ (@as(u64, decl.kind) *% 0x9e3779b97f4a7c15);
                var found: ?u32 = null;
                if (identity_vals) |vals| {
                    var h: usize = @truncate(mix64(identity_key ^ identity_seed));
                    while (vals[h & (identity_cap - 1)] != 0xffffffff) {
                        const cand = vals[h & (identity_cap - 1)];
                        if (identity_keys.?[h & (identity_cap - 1)] == identity_key and inst.import_ids.?[cand] == info.identity and m.imports.?[cand].kind == decl.kind) {
                            found = cand;
                            break;
                        }
                        h += 1;
                    }
                    if (found == null) {
                        identity_keys.?[h & (identity_cap - 1)] = identity_key;
                        vals[h & (identity_cap - 1)] = i;
                    }
                } else {
                    for (0..i) |pi| {
                        if (inst.import_ids.?[pi] == info.identity and m.imports.?[pi].kind == decl.kind) {
                            found = @intCast(pi);
                            break;
                        }
                    }
                }
                if (found) |pi| {
                    alias_first[i] = pi;
                    const shared_ok = switch (decl.kind) {
                        0, 1, 3, 4 => true,
                        2 => shared_handles != null and decl.index < nshared and shared_handles.?[decl.index] != null and m.imports.?[pi].index < nshared and shared_handles.?[m.imports.?[pi].index] == shared_handles.?[decl.index],
                        else => false,
                    };
                    if (!shared_ok) return fail(inst, err, errcap, "import identity aliasing requires a shared handle");
                }
            }
            switch (decl.kind) {
                0 => {
                    const ft = m.types.?[m.funcs.?[decl.index].type_idx];
                    if (!importTypeListMatch(m, info.params, info.params_heap, info.params_nullable, info.nparams, ft.params, ft.params_heap, ft.params_nullable, ft.nparams, .declared_sub)) return fail(inst, err, errcap, "imported function type mismatch");
                    if (!importTypeListMatch(m, info.results, info.results_heap, info.results_nullable, info.nresults, ft.results, ft.results_heap, ft.results_nullable, ft.nresults, .provided_sub)) return fail(inst, err, errcap, "imported function type mismatch");
                },
                4 => {
                    const tt = m.types.?[m.tags.?[decl.index].type_idx];
                    if (info.nresults != 0) return fail(inst, err, errcap, "imported tag type mismatch");
                    if (!importTypeListMatch(m, info.params, info.params_heap, info.params_nullable, info.nparams, tt.params, tt.params_heap, tt.params_nullable, tt.nparams, .invariant)) return fail(inst, err, errcap, "imported tag type mismatch");
                },
                3 => {
                    const g = m.globals.?[decl.index];
                    if ((info.kind_flags & 2 != 0) != g.mut) return fail(inst, err, errcap, "imported global mutability mismatch");
                    if (!importSingleMatch(m, info, g.type, g.heap, g.nullable, if (g.mut) .invariant else .provided_sub)) return fail(inst, err, errcap, "imported global type mismatch");
                },
                1 => {
                    const tab = m.tables.?[decl.index];
                    if ((info.kind_flags & 8 != 0) != tab.is64) return fail(inst, err, errcap, "imported table kind mismatch");
                    if (!importSingleMatch(m, info, tab.elem_type, tab.elem_heap, tab.elem_nullable, .invariant)) return fail(inst, err, errcap, "imported table element type mismatch");
                },
                2 => {
                    const mem = m.mems.?[decl.index];
                    if ((info.kind_flags & 8 != 0) != mem.memory64 or (info.kind_flags & 16 != 0) != mem.shared) return fail(inst, err, errcap, "imported memory kind mismatch");
                },
                else => return fail(inst, err, errcap, "bad import kind"),
            }
        }
        const imp = import_index.find(imports, nimports, decl) orelse {
            var buf: [256]u8 = @splat(0);
            _ = c.snprintf(&buf, buf.len, "missing import %s.%s", decl.module.?, decl.name.?);
            return fail(inst, err, errcap, @ptrCast(&buf));
        };
        switch (decl.kind) {
            0 => {
                if (imp.fn_ptr == null) return fail(inst, err, errcap, "imported function has no callback");
                if (imp.value.reserved != 0) {
                    const ft = m.types.?[m.funcs.?[decl.index].type_idx];
                    const r: u32 = @bitCast(imp.value.reserved);
                    if ((r & 0xffff) != ft.nparams + 1 or (r >> 16) != ft.nresults + 1) return fail(inst, err, errcap, "imported function arity mismatch");
                }
                if (alias_first[i] != 0xffffffff) {
                    const first_idx = m.imports.?[alias_first[i]].index;
                    if (inst.host_fns.?[first_idx] != imp.fn_ptr or inst.host_ud.?[first_idx] != imp.userdata) return fail(inst, err, errcap, "import identity aliasing with different callback");
                }
                inst.host_fns.?[decl.index] = imp.fn_ptr;
                inst.host_ud.?[decl.index] = imp.userdata;
            },
            1 => {
                const tab = m.tables.?[decl.index];
                const size: u64 = if (imp.size < 0) tab.min else @intCast(imp.size);
                if (size < tab.min) return fail(inst, err, errcap, "imported table smaller than declared minimum");
                if (tab.max >= 0 and size > @as(u64, @intCast(tab.max))) return fail(inst, err, errcap, "imported table larger than declared maximum");
                if (size > TABLE_SPARSE_MAX) return fail(inst, err, errcap, "imported table too large");
                if (imp.max_size >= 0) {
                    if (@as(u64, @intCast(imp.max_size)) < size) return fail(inst, err, errcap, "imported table maximum smaller than its size");
                    if (tab.max >= 0 and imp.max_size > tab.max) return fail(inst, err, errcap, "imported table maximum exceeds declared maximum");
                }
                if (!tab.is64 and size > 0xffffffff) return fail(inst, err, errcap, "imported table too large for table32");
                if (!importRefMatch(m, imp, tab.elem_type, tab.elem_heap, tab.elem_nullable)) return fail(inst, err, errcap, "imported table element type mismatch");
                {
                    const r: u32 = @bitCast(imp.value.reserved);
                    if (r & 16 != 0 and (r & 8 != 0) != tab.is64) return fail(inst, err, errcap, "imported table kind mismatch");
                }
                const effective_table_max: i64 = if (imp.max_size >= 0 and (tab.max < 0 or imp.max_size < tab.max)) imp.max_size else tab.max;
                var import_fill: V = .{ .lo = REF_NULL_BITS };
                if (!tab.elem_nullable and size > 0) {
                    import_fill = .{ .lo = imp.value.v.bits };
                    if (import_fill.lo == REF_NULL_BITS or !validateHostValue(inst, tab.elem_type, tab.elem_heap, false, import_fill)) return fail(inst, err, errcap, "imported table has no initial value for non-nullable element type");
                }
                if (alias_first[i] != 0xffffffff) {
                    const first_idx = m.imports.?[alias_first[i]].index;
                    if (inst.table_cells.?[first_idx] == null) {
                        const cell = sharedTableCellCreate(instanceTableFill(inst, first_idx)) orelse return fail(inst, err, errcap, "out of memory");
                        cell.data = inst.table_data.?[first_idx];
                        cell.sparse = inst.table_sparse.?[first_idx];
                        cell.len = inst.table_len.?[first_idx];
                        cell.cap = if (inst.table_cap) |tc| tc[first_idx] else cell.len;
                        cell.max = if (inst.table_max) |tm| tm[first_idx] else tab.max;
                        inst.table_data.?[first_idx] = null;
                        inst.table_sparse.?[first_idx] = null;
                        inst.table_cells.?[first_idx] = cell;
                    }
                    const cell = inst.table_cells.?[first_idx].?;
                    if (size != cell.len) return fail(inst, err, errcap, "import identity aliasing with different table size");
                    if (!tab.elem_nullable and size > 0 and cell.fill.lo == REF_NULL_BITS) return fail(inst, err, errcap, "import identity aliasing with null fill for non-nullable element type");
                    if (effective_table_max >= 0 and (cell.max < 0 or effective_table_max < cell.max)) cell.max = effective_table_max;
                    inst.table_cells.?[decl.index] = sharedTableCellRetain(cell);
                    inst.table_len.?[decl.index] = cell.len;
                    inst.table_max.?[decl.index] = cell.max;
                    inst.table_fill.?[decl.index] = cell.fill;
                } else if (size > TABLE_DENSE_MAX) {
                    inst.table_len.?[decl.index] = size;
                    inst.table_max.?[decl.index] = effective_table_max;
                    inst.table_fill.?[decl.index] = import_fill;
                    inst.table_sparse.?[decl.index] = sparseCreate(import_fill) orelse return fail(inst, err, errcap, "out of memory");
                } else {
                    inst.table_len.?[decl.index] = size;
                    inst.table_max.?[decl.index] = effective_table_max;
                    inst.table_cap.?[decl.index] = size;
                    inst.table_fill.?[decl.index] = import_fill;
                    inst.table_data.?[decl.index] = allocArray(V, @intCast(size)) orelse return fail(inst, err, errcap, "out of memory");
                    for (0..@as(usize, @intCast(size))) |j| inst.table_data.?[decl.index].?[j] = import_fill;
                }
            },
            2 => {
                const mem = m.mems.?[decl.index];
                const pages: u64 = if (imp.size < 0) mem.min else @intCast(imp.size);
                if (pages < mem.min) return fail(inst, err, errcap, "imported memory smaller than declared minimum");
                if (mem.max >= 0 and pages > @as(u64, @intCast(mem.max))) return fail(inst, err, errcap, "imported memory larger than declared maximum");
                if (imp.max_size >= 0) {
                    if (@as(u64, @intCast(imp.max_size)) < pages) return fail(inst, err, errcap, "imported memory maximum smaller than its size");
                    if (mem.max >= 0 and imp.max_size > mem.max) return fail(inst, err, errcap, "imported memory maximum exceeds declared maximum");
                }
                if (!mem.memory64 and pages > 65536) return fail(inst, err, errcap, "imported memory too large for memory32");
                if (imp.value.reserved != 0) {
                    const r: u32 = @bitCast(imp.value.reserved);
                    if (r & 1 != 0 and ((r & 2 != 0) != mem.shared or (r & 4 != 0) != mem.memory64)) return fail(inst, err, errcap, "imported memory kind mismatch");
                }
                const effective_max: i64 = if (imp.max_size >= 0 and (mem.max < 0 or imp.max_size < mem.max)) imp.max_size else mem.max;
                const provided: ?*SharedMemory = if (shared_handles != null and decl.index < nshared) shared_handles.?[decl.index] else null;
                if (provided) |sm| {
                    if (!mem.shared) return fail(inst, err, errcap, "shared memory provided for non-shared import");
                    const sm_pages = atomicLoadU64(&sm.len) / 65536;
                    if (sm_pages < mem.min) return fail(inst, err, errcap, "shared memory smaller than declared minimum");
                    if (mem.max >= 0 and (sm.max_pages < 0 or sm.max_pages > mem.max)) return fail(inst, err, errcap, "shared memory maximum exceeds declared maximum");
                    if (imp.max_size >= 0 and (sm.max_pages < 0 or sm.max_pages > imp.max_size)) return fail(inst, err, errcap, "shared memory maximum exceeds imported maximum");
                    inst.mem_shared.?[decl.index] = sharedRetain(sm);
                    inst.mem_any_shared = true;
                    inst.mem_data.?[decl.index] = sm.data;
                    inst.mem_len.?[decl.index] = atomicLoadU64(&sm.len);
                    inst.mem_max.?[decl.index] = sm.max_pages;
                } else if (mem.shared) {
                    const sm = sharedCreate(pages, effective_max) orelse return fail(inst, err, errcap, "shared memory allocation failed");
                    inst.mem_shared.?[decl.index] = sm;
                    inst.mem_any_shared = true;
                    inst.mem_data.?[decl.index] = sm.data;
                    inst.mem_len.?[decl.index] = sm.len;
                    inst.mem_max.?[decl.index] = effective_max;
                } else {
                    if (!allocMemory(inst, decl.index, pages, effective_max, mem.memory64)) return fail(inst, err, errcap, "memory too large to allocate");
                }
            },
            3 => {
                const g = m.globals.?[decl.index];
                if (imp.value.type != g.type and imp.value.type != 0) {
                    return fail(inst, err, errcap, "imported global type mismatch");
                }
                if ((@as(u32, @bitCast(imp.value.reserved)) & 1) != 0 and imp.value.type != g.type) {
                    return fail(inst, err, errcap, "imported global type mismatch");
                }
                if (imp.value.reserved != 0) {
                    const r: u32 = @bitCast(imp.value.reserved);
                    if (r & 1 != 0 and (r & 2 != 0) != g.mut) return fail(inst, err, errcap, "imported global mutability mismatch");
                    if (!importRefMatch(m, imp, g.type, g.heap, g.nullable)) return fail(inst, err, errcap, "imported global type mismatch");
                }
                if (isRefType(g.type) and !g.nullable and imp.value.v.bits == 0xffffffffffffffff) return fail(inst, err, errcap, "imported global is null for non-nullable type");
                if (isRefType(g.type) and !validateHostValue(inst, g.type, g.heap, g.nullable, .{ .lo = imp.value.v.bits })) return fail(inst, err, errcap, "imported global reference type mismatch");
                const provided_global = valueFromC(g.type, imp.value);
                if (alias_first[i] != 0xffffffff) {
                    const first_idx = m.imports.?[alias_first[i]].index;
                    const first_global = instanceGlobalValue(inst, first_idx);
                    if (first_global.lo != provided_global.lo or first_global.hi != provided_global.hi) return fail(inst, err, errcap, "import identity aliasing with different global value");
                    if (inst.global_cells.?[first_idx] == null) {
                        inst.global_cells.?[first_idx] = sharedGlobalCellCreate(first_global) orelse return fail(inst, err, errcap, "out of memory");
                    }
                    inst.global_cells.?[decl.index] = sharedGlobalCellRetain(inst.global_cells.?[first_idx].?);
                }
                inst.globals.?[decl.index] = provided_global;
            },
            4 => {
                if (imp.value.reserved != 0) {
                    const tt = m.types.?[m.tags.?[decl.index].type_idx];
                    if (@as(u32, @bitCast(imp.value.reserved)) != tt.nparams + 1) return fail(inst, err, errcap, "imported tag arity mismatch");
                }
                if (alias_first[i] != 0xffffffff) {
                    const first_id = inst.tag_ids.?[m.imports.?[alias_first[i]].index];
                    if (imp.value.v.bits != 0 and imp.value.v.bits != first_id) return fail(inst, err, errcap, "import identity aliasing with different tag id");
                    inst.tag_ids.?[decl.index] = first_id;
                } else {
                    inst.tag_ids.?[decl.index] = if (imp.value.v.bits != 0) imp.value.v.bits else allocTagId();
                }
            },
            else => return fail(inst, err, errcap, "bad import kind"),
        }
    }
    computeCellFirstFlags(inst);
    {
        var tag_keys: ?[*]u64 = null;
        var tag_cap: usize = 0;
        if (m.ntags > 64) {
            tag_cap = 128;
            while (tag_cap < @as(usize, m.ntags) * 2) tag_cap *= 2;
            tag_keys = allocArray(u64, tag_cap);
            if (tag_keys) |keys| {
                for (0..m.ntags) |ti| {
                    const existing = inst.tag_ids.?[ti];
                    if (existing == 0) continue;
                    var h: usize = @truncate(mix64(existing));
                    while (keys[h & (tag_cap - 1)] != 0 and keys[h & (tag_cap - 1)] != existing) h += 1;
                    keys[h & (tag_cap - 1)] = existing;
                }
            } else {
                return fail(inst, err, errcap, "out of memory");
            }
        }
        defer c.free(@ptrCast(tag_keys));
        i = 0;
        while (i < m.ntags) : (i += 1) {
            if (m.tags.?[i].import_idx < 0) {
                var candidate: u64 = 0;
                while (candidate == 0) {
                    candidate = allocTagId();
                    if (tag_keys) |keys| {
                        var h: usize = @truncate(mix64(candidate));
                        while (keys[h & (tag_cap - 1)] != 0) {
                            if (keys[h & (tag_cap - 1)] == candidate) {
                                candidate = 0;
                                break;
                            }
                            h += 1;
                        }
                        if (candidate != 0) keys[h & (tag_cap - 1)] = candidate;
                    } else {
                        for (0..m.ntags) |ti| {
                            if (inst.tag_ids.?[ti] == candidate) candidate = 0;
                        }
                    }
                }
                inst.tag_ids.?[i] = candidate;
            }
        }
    }
    i = 0;
    while (i < m.ntables) : (i += 1) {
        const tab = m.tables.?[i];
        if (tab.import_idx >= 0) continue;
        if (tab.min > TABLE_SPARSE_MAX) return fail(inst, err, errcap, "table too large");
        inst.table_len.?[i] = tab.min;
        inst.table_max.?[i] = tab.max;
        const init_val: V = if (tab.init != null) (evalConstExprChecked(inst, m, tab.init, tab.ninit) orelse return fail(inst, err, errcap, "table initializer failed")) else .{ .lo = 0xffffffffffffffff };
        if (!tab.elem_nullable and init_val.lo == REF_NULL_BITS) return fail(inst, err, errcap, "table initializer is null for non-nullable element type");
        if (tab.init != null and !validateHostValue(inst, tab.elem_type, tab.elem_heap, tab.elem_nullable, init_val)) return fail(inst, err, errcap, "table initializer type mismatch");
        inst.table_fill.?[i] = init_val;
        if (tab.min > TABLE_DENSE_MAX) {
            inst.table_sparse.?[i] = sparseCreate(init_val) orelse return fail(inst, err, errcap, "out of memory");
        } else {
            inst.table_cap.?[i] = tab.min;
            inst.table_data.?[i] = allocArray(V, @intCast(tab.min)) orelse return fail(inst, err, errcap, "out of memory");
            for (0..@as(usize, @intCast(tab.min))) |j| inst.table_data.?[i].?[j] = init_val;
        }
    }
    i = 0;
    while (i < m.nmems) : (i += 1) {
        const mem = m.mems.?[i];
        if (mem.import_idx >= 0) continue;
        if (shared_handles != null and i < nshared and shared_handles.?[i] != null) return fail(inst, err, errcap, "shared memory handle for defined memory");
        if (mem.shared) {
            const sm = sharedCreate(mem.min, mem.max) orelse return fail(inst, err, errcap, "shared memory allocation failed");
            inst.mem_shared.?[i] = sm;
            inst.mem_any_shared = true;
            inst.mem_data.?[i] = sm.data;
            inst.mem_len.?[i] = sm.len;
            inst.mem_max.?[i] = mem.max;
        } else {
            if (!allocMemory(inst, i, mem.min, mem.max, mem.memory64)) return fail(inst, err, errcap, "memory too large to allocate");
        }
    }
    i = 0;
    while (i < m.nglobals) : (i += 1) {
        const g = m.globals.?[i];
        if (g.import_idx >= 0) continue;
        const gv = evalConstExprChecked(inst, m, g.init, g.ninit) orelse return fail(inst, err, errcap, "global initializer failed");
        if (isRefType(g.type) and !g.nullable and gv.lo == REF_NULL_BITS) return fail(inst, err, errcap, "global initializer is null for non-nullable type");
        if (isRefType(g.type) and !validateHostValue(inst, g.type, g.heap, g.nullable, gv)) return fail(inst, err, errcap, "global initializer type mismatch");
        inst.globals.?[i] = gv;
    }
    {
        const needs = allocArray(bool, m.nelems) orelse return fail(inst, err, errcap, "out of memory");
        defer c.free(needs);
        var snapshot_items: u64 = 0;
        var any_needs = false;
        for (0..m.nelems) |ei| {
            const seg = m.elems.?[ei];
            if (seg.kind != 1 and seg.kind != 5) continue;
            var seg_needs = seg.has_exprs;
            if (!seg_needs) {
                for (0..seg.nitems) |j| {
                    if (elemItemIsGlobal(seg.items.?[j])) {
                        seg_needs = true;
                        break;
                    }
                }
            }
            if (!seg_needs) continue;
            needs[ei] = true;
            any_needs = true;
            snapshot_items += seg.nitems;
            if (snapshot_items > 16777216) return fail(inst, err, errcap, "element snapshot too large");
        }
        if (any_needs) {
            inst.elem_values = allocArray(?[*]V, m.nelems) orelse return fail(inst, err, errcap, "out of memory");
            i = 0;
            while (i < m.nelems) : (i += 1) {
                if (!needs[i]) continue;
                const seg = m.elems.?[i];
                const vals = allocArray(V, seg.nitems) orelse return fail(inst, err, errcap, "out of memory");
                for (0..seg.nitems) |j| vals[j] = .{ .lo = 0xffffffffffffffff };
                inst.elem_values.?[i] = vals;
                for (0..seg.nitems) |j| {
                    if (seg.exprs != null and seg.exprs.?[j] != null) {
                        vals[j] = evalConstExprChecked(inst, m, seg.exprs.?[j], seg.nexprs.?[j]) orelse return fail(inst, err, errcap, "element expression failed");
                    } else {
                        vals[j] = elemValue(inst, seg.items.?[j]);
                    }
                }
            }
        }
    }
    const elem_offsets = allocArray(u64, m.nelems) orelse return fail(inst, err, errcap, "out of memory");
    defer c.free(@ptrCast(elem_offsets));
    const data_offsets = allocArray(u64, m.ndatas) orelse return fail(inst, err, errcap, "out of memory");
    defer c.free(@ptrCast(data_offsets));
    i = 0;
    while (i < m.nelems) : (i += 1) {
        const seg = m.elems.?[i];
        if (!seg.active) continue;
        const raw_offset = (evalConstExprChecked(inst, m, seg.offset, seg.noffset) orelse return fail(inst, err, errcap, "element segment offset failed")).lo;
        const offset = if (m.tables.?[seg.table].is64) raw_offset else raw_offset & 0xffffffff;
        if (offset + seg.nitems < offset or offset + seg.nitems > instanceTableLen(inst, seg.table)) return fail(inst, err, errcap, "element segment out of bounds");
        elem_offsets[i] = offset;
    }
    i = 0;
    while (i < m.ndatas) : (i += 1) {
        const seg = m.datas.?[i];
        if (!seg.active) continue;
        const raw = (evalConstExprChecked(inst, m, seg.offset, seg.noffset) orelse return fail(inst, err, errcap, "data segment offset failed")).lo;
        const offset = if (m.mems.?[seg.mem].memory64) raw else raw & 0xffffffff;
        if (offset > inst.mem_len.?[seg.mem] or seg.len > inst.mem_len.?[seg.mem] - offset) return fail(inst, err, errcap, "data segment out of bounds");
        data_offsets[i] = offset;
    }
    i = 0;
    while (i < m.nelems) : (i += 1) {
        const seg = m.elems.?[i];
        if (!seg.active) continue;
        const offset = elem_offsets[i];
        for (0..seg.nitems) |j| {
            const value = if (seg.exprs != null and seg.exprs.?[j] != null)
                evalConstExprChecked(inst, m, seg.exprs.?[j], seg.nexprs.?[j]) orelse return fail(inst, err, errcap, "element expression failed")
            else
                elemValueAt(inst, i, j);
            if (!tableSet(inst, seg.table, offset + j, value)) return fail(inst, err, errcap, "out of memory");
        }
        inst.elem_dropped.?[i] = true;
        if (inst.elem_values) |all| {
            c.free(@ptrCast(all[i]));
            all[i] = null;
        }
    }
    for (0..m.nelems) |ei| {
        const seg = m.elems.?[ei];
        if (seg.kind == 3 or seg.kind == 7) {
            if (inst.elem_values) |all| {
                c.free(@ptrCast(all[ei]));
                all[ei] = null;
            }
            inst.elem_dropped.?[ei] = true;
        }
    }
    i = 0;
    while (i < m.ndatas) : (i += 1) {
        const seg = m.datas.?[i];
        if (!seg.active) continue;
        const offset = data_offsets[i];
        if (seg.len > 0) _ = c.memcpy(inst.mem_data.?[seg.mem].? + @as(usize, @intCast(offset)), seg.data.?, @intCast(seg.len));
        inst.data_dropped.?[i] = true;
    }
    if (m.start >= 0) {
        var dummy: [1]V = .{.{}};
        const rc = callFunc(inst, @intCast(m.start), &dummy, 0, &dummy, 0);
        if (rc != OK) {
            var buf: [256]u8 = @splat(0);
            _ = c.snprintf(&buf, buf.len, "start function trapped: %s", @as([*:0]const u8, @ptrCast(&inst.trap_msg)));
            return fail(inst, err, errcap, @ptrCast(&buf));
        }
    }
    return inst;
}
export fn if_wasm_i32(x: i32) Value {
    return valueToC(VT_I32, vI32(x));
}
export fn if_wasm_i64(x: i64) Value {
    return valueToC(VT_I64, vI64(x));
}
export fn if_wasm_f32(x: f32) Value {
    return valueToC(VT_F32, vF32(x));
}
export fn if_wasm_f64(x: f64) Value {
    return valueToC(VT_F64, vF64(x));
}
export fn if_wasm_module_parse(bytes: ?[*]const u8, len: usize, out: ?*?*Module, err: ?[*]u8, errcap: usize) c_int {
    const o = out orelse return ERR_INVALID;
    o.* = null;
    const b = bytes orelse {
        abi.setErr(err, errcap, "null module bytes");
        return ERR_INVALID;
    };
    if (len > 268435456) {
        abi.setErr(err, errcap, "module too large");
        return ERR_INVALID;
    }
    switch (classifyBinary(b, len)) {
        BINARY_COMPONENT, BINARY_COMPONENT_UNSUPPORTED_VERSION, BINARY_UNKNOWN_LAYER => {
            abi.setErr(err, errcap, "component model binary unsupported: core module required");
            return ERR_UNSUPPORTED;
        },
        BINARY_CORE_UNSUPPORTED_VERSION => {
            abi.setErr(err, errcap, "unsupported wasm version");
            return ERR_UNSUPPORTED;
        },
        else => {},
    }
    const m = parseModule(b, len, err, errcap) orelse return parseLastErrorCode();
    o.* = m;
    return OK;
}
export fn if_wasm_module_destroy(m: ?*Module) void {
    if (m) |mm| destroyModule(mm);
}
export fn if_wasm_module_hash(m: ?*const Module) u64 {
    const mm = m orelse return 0;
    return mm.hash;
}
export fn if_wasm_module_func_count(m: ?*const Module) usize {
    const mm = m orelse return 0;
    return mm.nfuncs;
}
export fn if_wasm_module_export_count(m: ?*const Module) usize {
    const mm = m orelse return 0;
    return mm.nexports;
}
export fn if_wasm_module_export_name(m: ?*const Module, i: usize) ?[*:0]const u8 {
    const mm = m orelse return null;
    if (i >= mm.nexports or mm.exports == null) return null;
    return mm.exports.?[i].name;
}
export fn if_wasm_module_export_kind(m: ?*const Module, i: usize) c_int {
    const mm = m orelse return -1;
    if (i >= mm.nexports or mm.exports == null) return -1;
    return mm.exports.?[i].kind;
}
export fn if_wasm_module_export_index(m: ?*const Module, i: usize) c_int {
    const mm = m orelse return -1;
    if (i >= mm.nexports or mm.exports == null) return -1;
    if (mm.exports.?[i].index > 0x7fffffff) return -1;
    return @intCast(mm.exports.?[i].index);
}
export fn if_wasm_instantiate(m: ?*Module, imports: ?[*]const Import, nimports: usize, out: ?*?*Instance, err: ?[*]u8, errcap: usize) c_int {
    const o = out orelse return ERR_INVALID;
    o.* = null;
    const mm = m orelse {
        abi.setErr(err, errcap, "null module");
        return ERR_INVALID;
    };
    const inst = instantiate(mm, imports, nimports, err, errcap) orelse return ERR_LINK;
    o.* = inst;
    return OK;
}
export fn if_wasm_instance_destroy(inst: ?*Instance) void {
    if (inst) |it| destroyInstance(it);
}
export fn if_wasm_instance_set_fuel(inst: ?*Instance, fuel: u64) void {
    if (inst) |it| atomicStoreU64(&it.fuel, fuel);
}
fn callCommon(inst: *Instance, func_idx: u32, args: ?[*]const Value, nargs: usize, results: ?[*]Value, nresults_cap: usize, nresults_out: ?*usize, err: ?[*]u8, errcap: usize) c_int {
    instanceCallLock(inst);
    defer instanceCallUnlock(inst);
    const m = inst.module;
    if (func_idx >= m.nfuncs) {
        abi.setErr(err, errcap, "function index out of range");
        return ERR_NOT_FOUND;
    }
    if (m.funcs == null or m.types == null or m.funcs.?[func_idx].type_idx >= m.ntypes) {
        abi.setErr(err, errcap, "function index out of range");
        return ERR_NOT_FOUND;
    }
    const ft = m.types.?[m.funcs.?[func_idx].type_idx];
    if ((ft.nparams > 0 and ft.params == null) or (ft.nresults > 0 and ft.results == null)) {
        abi.setErr(err, errcap, "function type is incomplete");
        return ERR_INVALID;
    }
    if (ft.nresults > 0 and results == null) {
        abi.setErr(err, errcap, "result buffer is null");
        return ERR_INVALID;
    }
    if (nargs != ft.nparams) {
        abi.setErr(err, errcap, "argument count mismatch");
        return ERR_INVALID;
    }
    if (nresults_cap < ft.nresults) {
        abi.setErr(err, errcap, "result buffer too small");
        return ERR_INVALID;
    }
    var vargs_buf: [256]V = undefined;
    var vresults_buf: [256]V = undefined;
    var vargs_heap: ?[*]V = null;
    var vresults_heap: ?[*]V = null;
    defer if (vargs_heap) |hp| c.free(@ptrCast(hp));
    defer if (vresults_heap) |hp| c.free(@ptrCast(hp));
    const vargs: [*]V = if (ft.nparams <= 256) &vargs_buf else blk: {
        const hp = allocArray(V, ft.nparams) orelse return ERR_OOM;
        vargs_heap = hp;
        break :blk hp;
    };
    const vresults: [*]V = if (ft.nresults <= 256) &vresults_buf else blk: {
        const hp = allocArray(V, ft.nresults) orelse return ERR_OOM;
        vresults_heap = hp;
        break :blk hp;
    };
    if (ft.nparams > 0 and args == null) {
        abi.setErr(err, errcap, "argument buffer is null");
        return ERR_INVALID;
    }
    for (0..ft.nparams) |i| {
        const av = args.?[i];
        if (av.type != ft.params.?[i]) {
            abi.setErr(err, errcap, "argument Value.type mismatch");
            return ERR_INVALID;
        }
        vargs[i] = valueFromC(ft.params.?[i], av);
        const ph: i32 = if (ft.params_heap) |h| h[i] else -1;
        const pn: bool = if (ft.params_nullable) |h| h[i] else true;
        if (!validateHostValue(inst, ft.params.?[i], ph, pn, vargs[i])) {
            abi.setErr(err, errcap, "argument type mismatch");
            return ERR_INVALID;
        }
    }
    for (0..ft.nresults) |i| {
        vresults[i] = if (isRefType(ft.results.?[i])) .{ .lo = 0xffffffffffffffff } else .{};
    }
    var call_root = GcRoot{ .v1 = vargs, .n1 = ft.nparams, .v1_types = ft.params, .v1_heaps = ft.params_heap, .v2 = vresults, .cap2 = ft.nresults, .v2_types = ft.results, .v2_heaps = ft.results_heap };
    if (!gcPushRootChecked(inst, &call_root)) {
        abi.setErr(err, errcap, "out of memory");
        return ERR_OOM;
    }
    defer gcPopRoot(inst, &call_root);
    inst.trap_code = TRAP_NONE;
    inst.trap_msg[0] = 0;
    inst.pending_exc = null;
    const rc = callFunc(inst, func_idx, vargs, ft.nparams, vresults, ft.nresults);
    if (rc == ERR_EXCEPTION) {
        if (nresults_out) |o| o.* = 0;
        abi.setErr(err, errcap, "uncaught exception");
        return ERR_EXCEPTION;
    }
    if (nresults_out) |o| o.* = if (rc == OK) ft.nresults else 0;
    if (rc != OK) {
        abi.setErr(err, errcap, @ptrCast(&inst.trap_msg));
        return rc;
    }
    if (results) |r| {
        for (0..ft.nresults) |i| r[i] = valueToC(ft.results.?[i], vresults[i]);
    }
    return OK;
}
export fn if_wasm_call(inst: ?*Instance, func_index: u32, args: ?[*]const Value, nargs: usize, results: ?[*]Value, nresults_cap: usize, nresults_out: ?*usize, err: ?[*]u8, errcap: usize) c_int {
    const it = inst orelse return ERR_INVALID;
    return callCommon(it, func_index, args, nargs, results, nresults_cap, nresults_out, err, errcap);
}
export fn if_wasm_call_export(inst: ?*Instance, name: ?[*:0]const u8, args: ?[*]const Value, nargs: usize, results: ?[*]Value, nresults_cap: usize, nresults_out: ?*usize, err: ?[*]u8, errcap: usize) c_int {
    const it = inst orelse return ERR_INVALID;
    const nm = name orelse return ERR_INVALID;
    const m = it.module;
    if (m.nexports > 0 and m.exports == null) return ERR_NOT_FOUND;
    if (m.export_index != null and m.exports != null and ptrIndexCapOk(m.export_index_cap) and m.export_index_cap <= 1048576) {
        const index = m.export_index.?;
        var h: usize = @truncate(mix64(hashBytes(nm, c.strlen(nm)) ^ m.export_index_seed));
        var probes: usize = 0;
        var found_non_func = false;
        while (probes < @min(m.export_index_cap, 512) and index[h & (m.export_index_cap - 1)] != 0xffffffff) : (probes += 1) {
            if (index[h & (m.export_index_cap - 1)] >= m.nexports or m.exports.?[index[h & (m.export_index_cap - 1)]].name == null) {
                probes = 512;
                break;
            }
            const e = m.exports.?[index[h & (m.export_index_cap - 1)]];
            if (c.strcmp(e.name.?, nm) == 0) {
                if (e.kind == 0) return callCommon(it, e.index, args, nargs, results, nresults_cap, nresults_out, err, errcap);
                found_non_func = true;
                break;
            }
            h += 1;
        }
        if (!found_non_func and probes >= @min(m.export_index_cap, 512) and index[h & (m.export_index_cap - 1)] != 0xffffffff) {
            for (0..m.nexports) |i| {
                const e = m.exports.?[i];
                if (e.kind == 0 and e.name != null and c.strcmp(e.name.?, nm) == 0) {
                    return callCommon(it, e.index, args, nargs, results, nresults_cap, nresults_out, err, errcap);
                }
            }
        }
    } else if (m.exports != null) {
        for (0..m.nexports) |i| {
            const e = m.exports.?[i];
            if (e.kind == 0 and e.name != null and c.strcmp(e.name.?, nm) == 0) {
                return callCommon(it, e.index, args, nargs, results, nresults_cap, nresults_out, err, errcap);
            }
        }
    }
    abi.setErr(err, errcap, "exported function not found");
    return ERR_NOT_FOUND;
}
export fn if_wasm_instance_memory_size(inst: ?*const Instance, mem_index: u32, bytes_out: ?*u64) c_int {
    const it = @constCast(inst orelse return ERR_INVALID);
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    if (mem_index >= it.module.nmems or it.mem_len == null) return ERR_NOT_FOUND;
    syncSharedMemories(it);
    if (bytes_out) |o| o.* = it.mem_len.?[mem_index];
    return OK;
}
export fn if_wasm_instance_memory_data(inst: ?*Instance, mem_index: u32, bytes_out: ?*u64) ?[*]u8 {
    const it = inst orelse return null;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    if (mem_index >= it.module.nmems or it.mem_len == null or it.mem_data == null) return null;
    syncSharedMemories(it);
    if (bytes_out) |o| o.* = it.mem_len.?[mem_index];
    return it.mem_data.?[mem_index];
}
export fn if_wasm_instance_global_get(inst: ?*const Instance, global_index: u32, out: ?*Value) c_int {
    const it = @constCast(inst orelse return ERR_INVALID);
    const o = out orelse return ERR_INVALID;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    if (global_index >= it.module.nglobals or it.module.globals == null) return ERR_NOT_FOUND;
    var gv: V = .{};
    if (!instanceGlobalValueChecked(it, global_index, &gv)) return ERR_INVALID;
    o.* = valueToC(it.module.globals.?[global_index].type, gv);
    return OK;
}
export fn if_wasm_instance_global_set(inst: ?*Instance, global_index: u32, value: Value) c_int {
    const it = inst orelse return ERR_INVALID;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    if (global_index >= it.module.nglobals or it.module.globals == null) return ERR_NOT_FOUND;
    if (!it.module.globals.?[global_index].mut) return ERR_INVALID;
    const g = it.module.globals.?[global_index];
    if (value.type != g.type) return ERR_INVALID;
    const gv = valueFromC(g.type, value);
    if (!validateHostValue(it, g.type, g.heap, g.nullable, gv)) return ERR_INVALID;
    if (!instanceGlobalSetValueChecked(it, global_index, gv)) return ERR_INVALID;
    return OK;
}

export fn if_wasm_module_import_count(m: ?*const Module) usize {
    const mm = m orelse return 0;
    return mm.nimports;
}
export fn if_wasm_module_import_module(m: ?*const Module, i: usize) ?[*:0]const u8 {
    const mm = m orelse return null;
    if (i >= mm.nimports or mm.imports == null) return null;
    return mm.imports.?[i].module;
}
export fn if_wasm_module_import_name(m: ?*const Module, i: usize) ?[*:0]const u8 {
    const mm = m orelse return null;
    if (i >= mm.nimports or mm.imports == null) return null;
    return mm.imports.?[i].name;
}
export fn if_wasm_module_import_kind(m: ?*const Module, i: usize) c_int {
    const mm = m orelse return -1;
    if (i >= mm.nimports or mm.imports == null) return -1;
    return mm.imports.?[i].kind;
}
fn moduleFuncType(mm: *const Module, func_index: u32) ?FuncType {
    if (func_index >= mm.nfuncs or mm.funcs == null or mm.types == null) return null;
    if (mm.funcs.?[func_index].type_idx >= mm.ntypes) return null;
    return mm.types.?[mm.funcs.?[func_index].type_idx];
}
export fn if_wasm_module_func_param_count(m: ?*const Module, func_index: u32) c_int {
    const mm = m orelse return -1;
    const ft = moduleFuncType(mm, func_index) orelse return -1;
    if (ft.nparams > 0x7fffffff) return -1;
    return @intCast(ft.nparams);
}
export fn if_wasm_module_func_param_type(m: ?*const Module, func_index: u32, i: u32) c_int {
    const mm = m orelse return -1;
    const ft = moduleFuncType(mm, func_index) orelse return -1;
    if (i >= ft.nparams or ft.params == null) return -1;
    return ft.params.?[i];
}
export fn if_wasm_module_func_result_count(m: ?*const Module, func_index: u32) c_int {
    const mm = m orelse return -1;
    const ft = moduleFuncType(mm, func_index) orelse return -1;
    if (ft.nresults > 0x7fffffff) return -1;
    return @intCast(ft.nresults);
}
export fn if_wasm_module_func_result_type(m: ?*const Module, func_index: u32, i: u32) c_int {
    const mm = m orelse return -1;
    const ft = moduleFuncType(mm, func_index) orelse return -1;
    if (i >= ft.nresults or ft.results == null) return -1;
    return ft.results.?[i];
}
export fn if_wasm_instance_memory_grow(inst: ?*Instance, mem_index: u32, delta: u64) i64 {
    const it = inst orelse return -1;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    return growMemory(it, mem_index, delta);
}
export fn if_wasm_instance_table_length(inst: ?*const Instance, table_index: u32) i64 {
    const it = @constCast(inst orelse return -1);
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    if (table_index >= it.module.ntables) return -1;
    const tlen = instanceTableLen(it, table_index);
    if (tlen > 0x7fffffffffffffff) return -1;
    return @intCast(tlen);
}
export fn if_wasm_instance_table_grow(inst: ?*Instance, table_index: u32, delta: u64) i64 {
    const it = inst orelse return -1;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    if (table_index >= it.module.ntables or it.module.tables == null) return -1;
    if (delta > 0 and !it.module.tables.?[table_index].elem_nullable) return -1;
    const old_len = tableGrow(it, table_index, delta, .{ .lo = 0xffffffffffffffff }) orelse return -1;
    if (old_len > 0x7fffffffffffffff) return -1;
    return @intCast(old_len);
}
export fn if_wasm_instance_table_get(inst: ?*const Instance, table_index: u32, index: u64, out: ?*u64) c_int {
    const it = @constCast(inst orelse return ERR_INVALID);
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    if (table_index >= it.module.ntables) return ERR_NOT_FOUND;
    if (index >= instanceTableLen(it, table_index)) return ERR_INVALID;
    var tv: V = .{};
    if (!tableGetChecked(it, table_index, index, &tv)) return ERR_INVALID;
    if (out) |o| o.* = tv.lo;
    return OK;
}
export fn if_wasm_instance_table_set(inst: ?*Instance, table_index: u32, index: u64, value: u64) c_int {
    const it = inst orelse return ERR_INVALID;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    if (table_index >= it.module.ntables or it.module.tables == null) return ERR_NOT_FOUND;
    if (index >= instanceTableLen(it, table_index)) return ERR_INVALID;
    const tab = it.module.tables.?[table_index];
    if (!validateHostValue(it, tab.elem_type, tab.elem_heap, tab.elem_nullable, .{ .lo = value })) return ERR_INVALID;
    if (!tableSet(it, table_index, index, .{ .lo = value })) return ERR_OOM;
    return OK;
}

export fn if_wasm_module_tag_count(m: ?*const Module) usize {
    const mm = m orelse return 0;
    return mm.ntags;
}
export fn if_wasm_instance_exception_tag(inst: ?*const Instance) c_int {
    const it = @constCast(inst orelse return -1);
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    const exc = it.pending_exc orelse return -1;
    if (exc.tag_idx > 0x7fffffff) return -1;
    return @intCast(exc.tag_idx);
}
export fn if_wasm_instance_exception_tag_id(inst: ?*const Instance) u64 {
    const it = @constCast(inst orelse return 0);
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    const exc = it.pending_exc orelse return 0;
    return exc.tag_id;
}
export fn if_wasm_instance_exception_arg_count(inst: ?*const Instance) usize {
    const it = @constCast(inst orelse return 0);
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    const exc = it.pending_exc orelse return 0;
    return exc.nargs;
}
export fn if_wasm_instance_exception_arg(inst: ?*const Instance, i: usize, out: ?*Value) c_int {
    const it = @constCast(inst orelse return ERR_INVALID);
    const o = out orelse return ERR_INVALID;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    const exc = it.pending_exc orelse return ERR_NOT_FOUND;
    if (i >= exc.nargs or exc.tag_idx >= it.module.ntags or it.module.tags == null or it.module.types == null or exc.args == null) return ERR_INVALID;
    if (it.module.tags.?[exc.tag_idx].type_idx >= it.module.ntypes) return ERR_INVALID;
    const tt = it.module.types.?[it.module.tags.?[exc.tag_idx].type_idx];
    if (i >= tt.nparams or tt.params == null) return ERR_INVALID;
    o.* = valueToC(tt.params.?[i], exc.args.?[i]);
    return OK;
}
export fn if_wasm_instance_exception_clear(inst: ?*Instance) void {
    const it = inst orelse return;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    it.pending_exc = null;
}
export fn if_wasm_instance_tag_id(inst: ?*const Instance, tag_index: u32) u64 {
    const it = inst orelse return 0;
    if (tag_index >= it.module.ntags or it.tag_ids == null) return 0;
    return it.tag_ids.?[tag_index];
}
export fn if_wasm_instance_gc_collect(inst: ?*Instance) usize {
    const it = inst orelse return 0;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    return gcCollect(it);
}
export fn if_wasm_instance_gc_stats(inst: ?*const Instance, out: ?*GcStats) c_int {
    const it = @constCast(inst orelse return ERR_INVALID);
    const o = out orelse return ERR_INVALID;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    gcStats(it, o);
    return OK;
}
export fn if_wasm_instance_gc_set_limits(inst: ?*Instance, threshold: usize, hard_cap: usize) void {
    const it = inst orelse return;
    instanceCallLock(it);
    defer instanceCallUnlock(it);
    if (threshold != 0) it.gc_threshold = threshold;
    it.gc_hard_cap = hard_cap;
}
fn shareCellLockPair(a: *Instance, b: *Instance) void {
    if (a == b) {
        instanceCallLock(a);
    } else if (@intFromPtr(a) < @intFromPtr(b)) {
        instanceCallLock(a);
        instanceCallLock(b);
    } else {
        instanceCallLock(b);
        instanceCallLock(a);
    }
}
fn shareCellUnlockPair(a: *Instance, b: *Instance) void {
    instanceCallUnlock(a);
    if (a != b) instanceCallUnlock(b);
}
export fn if_wasm_free(p: ?*anyopaque) void {
    c.free(p);
}
