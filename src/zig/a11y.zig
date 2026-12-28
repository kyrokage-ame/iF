const abi = @import("abi.zig");
extern fn if_dom_collection_invalidate_all() callconv(.c) void;
extern fn if_dom_shadow_root_internal(host: ?*const abi.Node) callconv(.c) ?*abi.Node;
extern fn if_dom_assigned_nodes(slot: ?*abi.Node, flatten: bool, out: ?*abi.NodeList) callconv(.c) c_int;
extern fn if_dom_control_checked(node: ?*const abi.Node) callconv(.c) bool;
const c = abi.c;

const ROLE_NONE: c_int = 0;
const ROLE_GENERIC: c_int = 1;
const ROLE_DOCUMENT: c_int = 2;
const ROLE_HEADING: c_int = 3;
const ROLE_LINK: c_int = 4;
const ROLE_BUTTON: c_int = 5;
const ROLE_TEXTBOX: c_int = 6;
const ROLE_CHECKBOX: c_int = 7;
const ROLE_RADIO: c_int = 8;
const ROLE_COMBOBOX: c_int = 9;
const ROLE_LISTBOX: c_int = 10;
const ROLE_OPTION: c_int = 11;
const ROLE_LIST: c_int = 12;
const ROLE_LISTITEM: c_int = 13;
const ROLE_TABLE: c_int = 14;
const ROLE_ROW: c_int = 15;
const ROLE_CELL: c_int = 16;
const ROLE_COLUMNHEADER: c_int = 17;
const ROLE_ROWHEADER: c_int = 18;
const ROLE_IMG: c_int = 19;
const ROLE_NAVIGATION: c_int = 20;
const ROLE_MAIN: c_int = 21;
const ROLE_BANNER: c_int = 22;
const ROLE_CONTENTINFO: c_int = 23;
const ROLE_COMPLEMENTARY: c_int = 24;
const ROLE_REGION: c_int = 25;
const ROLE_FORM: c_int = 26;
const ROLE_SEARCH: c_int = 27;
const ROLE_ARTICLE: c_int = 28;
const ROLE_PARAGRAPH: c_int = 29;
const ROLE_SWITCH: c_int = 30;
const ROLE_SLIDER: c_int = 31;
const ROLE_SPINBUTTON: c_int = 32;
const ROLE_PROGRESSBAR: c_int = 33;
const ROLE_TAB: c_int = 34;
const ROLE_TABLIST: c_int = 35;
const ROLE_TABPANEL: c_int = 36;
const ROLE_MENU: c_int = 37;
const ROLE_MENUITEM: c_int = 38;
const ROLE_DIALOG: c_int = 39;
const ROLE_ALERT: c_int = 40;
const ROLE_STATUS: c_int = 41;
const ROLE_TOOLTIP: c_int = 42;
const ROLE_TREE: c_int = 43;
const ROLE_TREEITEM: c_int = 44;
const ROLE_GROUP: c_int = 45;
const ROLE_SEPARATOR: c_int = 46;
const ROLE_FIGURE: c_int = 47;
const ROLE_BLOCKQUOTE: c_int = 48;
const ROLE_CODE: c_int = 49;
const ROLE_EMPHASIS: c_int = 50;
const ROLE_STRONG: c_int = 51;
const ROLE_TIME: c_int = 52;
const ROLE_TEXT: c_int = 53;
const ROLE_METER: c_int = 54;
const ROLE_TERM: c_int = 55;
const ROLE_DEFINITION: c_int = 56;
const ROLE_INSERTION: c_int = 57;
const ROLE_DELETION: c_int = 58;
const ROLE_MARK: c_int = 59;
const ROLE_MATH: c_int = 60;
const ROLE_SEARCHBOX: c_int = 61;
const ROLE_NOTE: c_int = 62;
const ROLE_CAPTION: c_int = 63;
const ROLE_SUBSCRIPT: c_int = 64;
const ROLE_SUPERSCRIPT: c_int = 65;

const role_names = [_][*:0]const u8{
    "none",         "generic",      "document",     "heading",      "link",
    "button",       "textbox",      "checkbox",     "radio",        "combobox",
    "listbox",      "option",       "list",         "listitem",     "table",
    "row",          "cell",         "columnheader", "rowheader",    "img",
    "navigation",   "main",         "banner",       "contentinfo",  "complementary",
    "region",       "form",         "search",       "article",      "paragraph",
    "switch",       "slider",       "spinbutton",   "progressbar",  "tab",
    "tablist",      "tabpanel",     "menu",         "menuitem",     "dialog",
    "alert",        "status",       "tooltip",      "tree",         "treeitem",
    "group",        "separator",    "figure",       "blockquote",   "code",
    "emphasis",     "strong",       "time",         "text",
    "meter",        "term",         "definition",   "insertion",    "deletion",
    "mark",         "math",         "searchbox",    "note",         "caption",
    "subscript",    "superscript",
};

const State = extern struct {
    hidden: bool,
    disabled: bool,
    checked: c_int,
    selected: c_int,
    expanded: c_int,
    pressed: c_int,
    readonly: bool,
    required: bool,
    invalid: bool,
    busy: bool,
    level: c_int,
    pos_in_set: c_int,
    set_size: c_int,
    has_value: bool,
    value_now: f64,
    value_min: f64,
    value_max: f64,
    tabindex: c_int,
    focusable: bool,
};
const Item = extern struct {
    node: ?*abi.Node,
    role: c_int,
    name: ?[*:0]u8,
    description: ?[*:0]u8,
    depth: c_int,
    parent_index: c_int,
    state: State,
};
const TreeImpl = struct {
    items: ?[*]Item,
    len: usize,
    cap: usize,
};
const NodeList = extern struct {
    items: ?[*]?*abi.Node,
    len: usize,
    cap: usize,
};

fn bufAppend(out: *abi.Buf, data: [*]const u8, n: usize) bool {
    if (n == 0) return true;
    if (n > ~@as(usize, 0) - 1 or out.len > ~@as(usize, 0) - 1 - n) return false;
    if (out.len + n + 1 > out.cap) {
        var cap: usize = if (out.cap == 0) 64 else out.cap;
        while (cap < out.len + n + 1) {
            if (cap > ~@as(usize, 0) / 2) {
                cap = out.len + n + 1;
                break;
            }
            cap *= 2;
        }
        const raw = c.realloc(out.data, cap) orelse return false;
        out.data = @ptrCast(raw);
        out.cap = cap;
    }
    const dst = out.data orelse return false;
    _ = c.memcpy(dst + out.len, data, n);
    out.len += n;
    dst[out.len] = 0;
    return true;
}
fn bufByte(out: *abi.Buf, b: u8) bool {
    return bufAppend(out, @ptrCast(&b), 1);
}
fn bufReset(out: *abi.Buf) void {
    out.len = 0;
    if (out.data) |d| d[0] = 0;
}
fn isWs(b: u8) bool {
    return b == ' ' or b == '\t' or b == '\n' or b == '\r' or b == 0x0C;
}
fn appendCollapsed(out: *abi.Buf, s: [*]const u8, len: usize) bool {
    if (out.len >= 1048576) return true;
    var i: usize = 0;
    while (i < len) {
        if (out.len >= 1048576) return true;
        if (isWs(s[i])) {
            if (out.len > 0) {
                const d = out.data orelse return false;
                if (d[out.len - 1] != ' ' and out.len < 1048576) {
                    if (!bufByte(out, ' ')) return false;
                }
            }
            i += 1;
        } else if (s[i] == 0xC2 and i + 1 < len and s[i + 1] == 0xA0) {
            if (out.len > 0) {
                const d = out.data orelse return false;
                if (d[out.len - 1] != ' ' and out.len < 1048576) {
                    if (!bufByte(out, ' ')) return false;
                }
            }
            i += 2;
        } else if (s[i] == 0xE3 and i + 2 < len and s[i + 1] == 0x80 and s[i + 2] == 0x80) {
            if (out.len > 0) {
                const d = out.data orelse return false;
                if (d[out.len - 1] != ' ' and out.len < 1048576) {
                    if (!bufByte(out, ' ')) return false;
                }
            }
            i += 3;
        } else {
            const run_start = i;
            while (i < len and !isWs(s[i])) {
                if (s[i] == 0xC2 and i + 1 < len and s[i + 1] == 0xA0) break;
                if (s[i] == 0xE3 and i + 2 < len and s[i + 1] == 0x80 and s[i + 2] == 0x80) break;
                i += 1;
            }
            const room = 1048576 - @min(out.len, 1048576);
            var take = @min(i - run_start, room);
            if (take < i - run_start) {
                while (take > 0 and (s[run_start + take] & 0xC0) == 0x80) take -= 1;
            }
            if (!bufAppend(out, s + run_start, take)) return false;
            if (out.len >= 1048576) return true;
        }
    }
    return true;
}
fn trimBuf(out: *abi.Buf) void {
    while (out.len > 0) {
        const d = out.data orelse return;
        if (d[out.len - 1] != ' ') break;
        out.len -= 1;
        d[out.len] = 0;
    }
}
fn appendCollapsedZ(out: *abi.Buf, s: ?[*:0]const u8) bool {
    const p = s orelse return true;
    return appendCollapsed(out, p, c.strlen(p));
}
fn tagEq(node: *const abi.Node, tag: [*:0]const u8) bool {
    const t = node.tag orelse return false;
    return c.strcasecmp(t, tag) == 0;
}
fn getAttr(node: *const abi.Node, name: [*:0]const u8) ?[*:0]const u8 {
    const attrs = node.attrs orelse return null;
    var i: usize = 0;
    while (i < node.attr_len) : (i += 1) {
        const an = attrs[i].name orelse continue;
        if (c.strcasecmp(an, name) == 0) {
            const v = attrs[i].value orelse return "";
            return v;
        }
    }
    return null;
}
fn hasAttr(node: *const abi.Node, name: [*:0]const u8) bool {
    return getAttr(node, name) != null;
}
fn attrEqCi(node: *const abi.Node, name: [*:0]const u8, value: [*:0]const u8) bool {
    const v = getAttr(node, name) orelse return false;
    return c.strcasecmp(v, value) == 0;
}
fn attrTrimmedNonEmpty(node: *const abi.Node, name: [*:0]const u8) bool {
    const v = getAttr(node, name) orelse return false;
    var i: usize = 0;
    while (v[i] != 0) : (i += 1) {
        if (!isWs(v[i])) return true;
    }
    return false;
}
fn parseIntAttr(node: *const abi.Node, name: [*:0]const u8, fallback: c_int) c_int {
    const v = getAttr(node, name) orelse return fallback;
    var end: [*]u8 = undefined;
    const r = c.strtol(v, &end, 10);
    if (@intFromPtr(end) == @intFromPtr(v)) return fallback;
    if (r > 2147483647) return 2147483647;
    if (r < -2147483648) return -2147483648;
    return @intCast(r);
}
fn parseDoubleAttr(node: *const abi.Node, name: [*:0]const u8, fallback: f64, found: *bool) f64 {
    const v = getAttr(node, name) orelse {
        found.* = false;
        return fallback;
    };
    var end: [*]u8 = undefined;
    const r = c.strtod(v, &end);
    if (@intFromPtr(end) == @intFromPtr(v)) {
        found.* = false;
        return fallback;
    }
    found.* = true;
    return r;
}
fn rootOf(node: *const abi.Node) *const abi.Node {
    var cur = node;
    while (cur.type != 11) {
        cur = cur.parent orelse break;
    }
    return cur;
}
const ConstNodeStack = struct {
    items: ?[*]*const abi.Node = null,
    len: usize = 0,
    cap: usize = 0,
    fn push(self: *ConstNodeStack, node: *const abi.Node) bool {
        if (self.len == self.cap) {
            if (self.cap > ~@as(usize, 0) / (2 * @sizeOf(*const abi.Node))) return false;
            const ncap: usize = if (self.cap == 0) 64 else self.cap * 2;
            const raw = c.realloc(@ptrCast(self.items), ncap * @sizeOf(*const abi.Node)) orelse return false;
            self.items = @ptrCast(@alignCast(raw));
            self.cap = ncap;
        }
        self.items.?[self.len] = node;
        self.len += 1;
        return true;
    }
    fn pushChildrenReverse(self: *ConstNodeStack, node: *const abi.Node) bool {
        var child = node.last_child;
        while (child) |ch| : (child = ch.prev_sibling) {
            if (!self.push(ch)) return false;
        }
        return true;
    }
    fn deinit(self: *ConstNodeStack) void {
        c.free(@ptrCast(self.items));
        self.items = null;
        self.len = 0;
        self.cap = 0;
    }
};

fn composedChildren(node: *const abi.Node, out: *abi.NodeList) bool {
    out.items = null;
    out.len = 0;
    out.cap = 0;
    return composedChildrenReuse(node, out);
}
fn composedChildrenReuse(node: *const abi.Node, out: *abi.NodeList) bool {
    out.len = 0;
    if (node.type == 1 and tagEq(node, "slot")) {
        var assigned: abi.NodeList = .{ .items = null, .len = 0, .cap = 0 };
        const rc = if_dom_assigned_nodes(@constCast(node), false, &assigned);
        if (rc != abi.OK) {
            c.free(@ptrCast(assigned.items));
            return false;
        }
        if (assigned.len > 0) {
            if (assigned.len > out.cap) {
                c.free(@ptrCast(out.items));
                out.* = assigned;
            } else {
                if (assigned.items) |items| {
                    const dst = out.items orelse {
                        c.free(@ptrCast(assigned.items));
                        return false;
                    };
                    @memcpy(dst[0..assigned.len], items[0..assigned.len]);
                    out.len = assigned.len;
                }
                c.free(@ptrCast(assigned.items));
            }
            return true;
        }
        c.free(@ptrCast(assigned.items));
    } else if (node.type == 1) {
        if (if_dom_shadow_root_internal(node)) |shadow| {
            var child = shadow.first_child;
            while (child) |ch| : (child = ch.next_sibling) {
                if (!nodeListPushA11y(out, ch)) return false;
            }
            return true;
        }
    }
    var child = node.first_child;
    while (child) |ch| : (child = ch.next_sibling) {
        if (!nodeListPushA11y(out, ch)) return false;
    }
    return true;
}
fn nodeListPushA11y(out: *abi.NodeList, node: *abi.Node) bool {
    if (out.len == out.cap) {
        if (out.cap > ~@as(usize, 0) / (2 * @sizeOf(*abi.Node))) return false;
        const ncap: usize = if (out.cap == 0) 16 else out.cap * 2;
        const raw = c.realloc(@ptrCast(out.items), ncap * @sizeOf(*abi.Node)) orelse return false;
        out.items = @ptrCast(@alignCast(raw));
        out.cap = ncap;
    }
    const items = out.items orelse return false;
    items[out.len] = node;
    out.len += 1;
    return true;
}
const IndexEntry = struct { key: ?[*:0]const u8 = null, node: ?*const abi.Node = null };
const SiblingEntry = struct { node: ?*const abi.Node = null, pos: c_int = 0, size: c_int = 0 };
const TextEntry = struct { node: ?*const abi.Node = null, flags: u8 = 0, text: ?[*]u8 = null, len: usize = 0, hot: bool = false };
const A11yIndex = struct {
    root: *const abi.Node,
    prev: ?*A11yIndex = null,
    ids: ?[*]IndexEntry = null,
    id_cap: usize = 0,
    id_len: usize = 0,
    labels: ?[*]IndexEntry = null,
    label_cap: usize = 0,
    label_len: usize = 0,
    sibs: ?[*]SiblingEntry = null,
    sib_cap: usize = 0,
    sib_len: usize = 0,
    texts: ?[*]TextEntry = null,
    text_cap: usize = 0,
    text_len: usize = 0,
    text_bytes: usize = 0,
    tree_next: ?*A11yIndex = null,
    tree_count: usize = 0,
};
var active_index: ?*A11yIndex = null;
fn indexHashBytes(ptr: [*]const u8, len: usize) usize {
    var h: usize = 1469598103934665603;
    for (0..len) |i| {
        h ^= ptr[i];
        h *%= 1099511628211;
    }
    return h;
}
fn indexTableGrow(entries: *?[*]IndexEntry, cap: *usize, len: usize) bool {
    if (cap.* > 0 and (len + 1) * 10 < cap.* * 7) return true;
    if (cap.* > ~@as(usize, 0) / (2 * @sizeOf(IndexEntry))) return false;
    const ncap: usize = if (cap.* == 0) 64 else cap.* * 2;
    const raw = c.calloc(ncap, @sizeOf(IndexEntry)) orelse return false;
    const fresh: [*]IndexEntry = @ptrCast(@alignCast(raw));
    if (entries.*) |old| {
        for (0..cap.*) |i| {
            const e = old[i];
            const key = e.key orelse continue;
            var slot = indexHashBytes(key, c.strlen(key)) & (ncap - 1);
            while (fresh[slot].key != null) slot = (slot + 1) & (ncap - 1);
            fresh[slot] = e;
        }
        c.free(@ptrCast(old));
    }
    entries.* = fresh;
    cap.* = ncap;
    return true;
}
fn indexTableInsert(entries: *?[*]IndexEntry, cap: *usize, len: *usize, key: [*:0]const u8, node: *const abi.Node) bool {
    if (!indexTableGrow(entries, cap, len.*)) return false;
    const table = entries.* orelse return false;
    const klen = c.strlen(key);
    var slot = indexHashBytes(key, klen) & (cap.* - 1);
    while (table[slot].key) |existing| {
        if (c.strcmp(existing, key) == 0) return true;
        slot = (slot + 1) & (cap.* - 1);
    }
    table[slot] = .{ .key = key, .node = node };
    len.* += 1;
    return true;
}
fn indexTableLookup(entries: ?[*]IndexEntry, cap: usize, key: [*]const u8, klen: usize) ?*const abi.Node {
    const table = entries orelse return null;
    if (cap == 0) return null;
    var slot = indexHashBytes(key, klen) & (cap - 1);
    while (table[slot].key) |existing| {
        if (c.strlen(existing) == klen and c.strncmp(existing, @ptrCast(key), klen) == 0) return table[slot].node;
        slot = (slot + 1) & (cap - 1);
    }
    return null;
}
fn siblingHash(node: *const abi.Node) usize {
    var h: usize = @intFromPtr(node) >> 4;
    h ^= h >> 29;
    h *%= 0xBF58476D1CE4E5B9;
    h ^= h >> 32;
    return h;
}
fn siblingLookup(idx: *A11yIndex, node: *const abi.Node, pos: *c_int, size: *c_int) bool {
    const table = idx.sibs orelse return false;
    if (idx.sib_cap == 0) return false;
    var slot = siblingHash(node) & (idx.sib_cap - 1);
    while (table[slot].node) |existing| {
        if (existing == node) {
            pos.* = table[slot].pos;
            size.* = table[slot].size;
            return true;
        }
        slot = (slot + 1) & (idx.sib_cap - 1);
    }
    return false;
}
fn siblingInsert(idx: *A11yIndex, node: *const abi.Node, pos: c_int, size: c_int) void {
    if (idx.sib_len >= 262144) return;
    if (idx.sib_cap == 0 or (idx.sib_len + 1) * 10 >= idx.sib_cap * 7) {
        if (idx.sib_cap > ~@as(usize, 0) / (2 * @sizeOf(SiblingEntry))) return;
        const ncap: usize = if (idx.sib_cap == 0) 64 else idx.sib_cap * 2;
        const raw = c.calloc(ncap, @sizeOf(SiblingEntry)) orelse return;
        const fresh: [*]SiblingEntry = @ptrCast(@alignCast(raw));
        if (idx.sibs) |old| {
            for (0..idx.sib_cap) |i| {
                const e = old[i];
                const en = e.node orelse continue;
                var slot = siblingHash(en) & (ncap - 1);
                while (fresh[slot].node != null) slot = (slot + 1) & (ncap - 1);
                fresh[slot] = e;
            }
            c.free(@ptrCast(old));
        }
        idx.sibs = fresh;
        idx.sib_cap = ncap;
    }
    const table = idx.sibs orelse return;
    var slot = siblingHash(node) & (idx.sib_cap - 1);
    while (table[slot].node) |existing| {
        if (existing == node) return;
        slot = (slot + 1) & (idx.sib_cap - 1);
    }
    table[slot] = .{ .node = node, .pos = pos, .size = size };
    idx.sib_len += 1;
}
fn indexFree(idx: *A11yIndex) void {
    var tree = idx.tree_next;
    while (tree) |t| {
        const next = t.tree_next;
        t.tree_next = null;
        indexFree(t);
        tree = next;
    }
    c.free(@ptrCast(idx.ids));
    c.free(@ptrCast(idx.labels));
    c.free(@ptrCast(idx.sibs));
    if (idx.texts) |texts| {
        for (0..idx.text_cap) |i| c.free(@ptrCast(texts[i].text));
        c.free(@ptrCast(texts));
    }
    c.free(idx);
}
fn textCacheSlot(idx: *A11yIndex, node: *const abi.Node, flags: u8) ?*TextEntry {
    const table = idx.texts orelse return null;
    if (idx.text_cap == 0) return null;
    var h: usize = (@intFromPtr(node) >> 4) ^ (@as(usize, flags) *% 0x9E3779B97F4A7C15);
    h ^= h >> 29;
    h *%= 0xBF58476D1CE4E5B9;
    h ^= h >> 32;
    var slot = h & (idx.text_cap - 1);
    while (table[slot].node) |existing| {
        if (existing == node and table[slot].flags == flags) return &table[slot];
        slot = (slot + 1) & (idx.text_cap - 1);
    }
    return &table[slot];
}
fn textCacheGet(idx: *A11yIndex, node: *const abi.Node, flags: u8) ?[]const u8 {
    const entry = textCacheSlot(idx, node, flags) orelse return null;
    if (entry.node != node) return null;
    entry.hot = true;
    const text = entry.text orelse return "";
    return text[0..entry.len];
}
fn textCacheCompact(idx: *A11yIndex) void {
    const old = idx.texts orelse return;
    if (idx.text_cap == 0) return;
    var hot_count: usize = 0;
    var hot_bytes: usize = 0;
    for (0..idx.text_cap) |i| {
        if (old[i].node != null and old[i].hot) {
            hot_count += 1;
            hot_bytes += old[i].len;
        }
    }
    const raw = c.calloc(idx.text_cap, @sizeOf(TextEntry)) orelse return;
    const fresh: [*]TextEntry = @ptrCast(@alignCast(raw));
    const keep_hot = hot_count > 0 and hot_count <= 32768 and hot_bytes <= 2097152;
    var kept: usize = 0;
    var kept_bytes: usize = 0;
    for (0..idx.text_cap) |i| {
        var e = old[i];
        if (e.node == null) continue;
        const keep = if (keep_hot) e.hot else (kept < 32768 and kept_bytes + e.len <= 2097152 and ((@intFromPtr(e.node) >> 4) & 1) == 0);
        if (!keep) {
            c.free(@ptrCast(e.text));
            old[i] = .{};
            continue;
        }
        e.hot = false;
        old[i] = e;
        kept += 1;
        kept_bytes += e.len;
    }
    if (kept == idx.text_len) {
        for (0..idx.text_cap) |i| {
            if (old[i].node != null and (kept > 32768 or kept_bytes > 2097152)) {
                kept -= 1;
                kept_bytes -= old[i].len;
                c.free(@ptrCast(old[i].text));
                old[i] = .{};
            }
        }
    }
    const old_cap = idx.text_cap;
    idx.texts = fresh;
    for (0..old_cap) |i| {
        const e = old[i];
        const en = e.node orelse continue;
        const slot = textCacheSlot(idx, en, e.flags) orelse continue;
        slot.* = e;
    }
    c.free(@ptrCast(old));
    idx.text_len = kept;
    idx.text_bytes = kept_bytes;
}
fn textCachePut(idx: *A11yIndex, node: *const abi.Node, flags: u8, text: []const u8) void {
    if (text.len > 4194304) return;
    if (idx.text_len >= 65536 or idx.text_bytes + text.len > 4194304) textCacheCompact(idx);
    if (idx.text_len >= 65536 or idx.text_bytes + text.len > 4194304) return;
    if (idx.text_cap == 0 or (idx.text_len + 1) * 10 >= idx.text_cap * 7) {
        if (idx.text_cap > ~@as(usize, 0) / (2 * @sizeOf(TextEntry))) return;
        const ncap: usize = if (idx.text_cap == 0) 64 else idx.text_cap * 2;
        const raw = c.calloc(ncap, @sizeOf(TextEntry)) orelse return;
        const fresh: [*]TextEntry = @ptrCast(@alignCast(raw));
        const old_cap = idx.text_cap;
        const old = idx.texts;
        idx.texts = fresh;
        idx.text_cap = ncap;
        if (old) |old_table| {
            for (0..old_cap) |i| {
                const e = old_table[i];
                const en = e.node orelse continue;
                const slot = textCacheSlot(idx, en, e.flags) orelse continue;
                slot.* = e;
            }
            c.free(@ptrCast(old_table));
        }
    }
    const entry = textCacheSlot(idx, node, flags) orelse return;
    if (entry.node == node) return;
    var copy: ?[*]u8 = null;
    if (text.len > 0) {
        const raw = c.malloc(text.len) orelse return;
        copy = @ptrCast(raw);
        _ = c.memcpy(copy.?, text.ptr, text.len);
    }
    entry.* = .{ .node = node, .flags = flags, .text = copy, .len = text.len, .hot = true };
    idx.text_len += 1;
    idx.text_bytes += text.len;
}
fn indexBuild(root: *const abi.Node) ?*A11yIndex {
    const raw = c.calloc(1, @sizeOf(A11yIndex)) orelse return null;
    const idx: *A11yIndex = @ptrCast(@alignCast(raw));
    idx.root = root;
    var stack = ConstNodeStack{};
    defer stack.deinit();
    if (!stack.push(root)) {
        indexFree(idx);
        return null;
    }
    while (stack.len > 0) {
        stack.len -= 1;
        const cur = stack.items.?[stack.len];
        if (cur.type == 1) {
            if (getAttr(cur, "id")) |id| {
                if (!indexTableInsert(&idx.ids, &idx.id_cap, &idx.id_len, id, cur)) {
                    indexFree(idx);
                    return null;
                }
            }
            if (tagEq(cur, "label")) {
                if (getAttr(cur, "for")) |f| {
                    if (!indexTableInsert(&idx.labels, &idx.label_cap, &idx.label_len, f, cur)) {
                        indexFree(idx);
                        return null;
                    }
                }
            }
        }
        if ((cur.type != 11 or cur == idx.root) and !stack.pushChildrenReverse(cur)) {
            indexFree(idx);
            return null;
        }
    }
    return idx;
}
fn indexPush(root: *const abi.Node) ?*A11yIndex {
    const idx = indexBuild(rootOf(root)) orelse return null;
    idx.prev = active_index;
    active_index = idx;
    return idx;
}
fn indexPop(idx: ?*A11yIndex) void {
    const i = idx orelse return;
    active_index = i.prev;
    indexFree(i);
}
fn indexForRoot(root: *const abi.Node) ?*A11yIndex {
    var cur = active_index;
    while (cur) |idx| : (cur = idx.prev) {
        if (idx.root == root) return idx;
        var tree = idx.tree_next;
        while (tree) |t| : (tree = t.tree_next) {
            if (t.root == root) return t;
        }
    }
    const owner = active_index orelse return null;
    if (owner.tree_count >= 1024) {
        var prev_tree: ?*A11yIndex = null;
        var tail_tree = owner.tree_next;
        while (tail_tree) |t| {
            if (t.tree_next == null) break;
            prev_tree = t;
            tail_tree = t.tree_next;
        }
        if (tail_tree) |victim| {
            if (prev_tree) |pr| pr.tree_next = null else owner.tree_next = null;
            victim.tree_next = null;
            indexFree(victim);
            owner.tree_count -= 1;
        }
    }
    const built = indexBuild(root) orelse return null;
    built.tree_next = owner.tree_next;
    owner.tree_next = built;
    owner.tree_count += 1;
    return built;
}
fn findById(node: *const abi.Node, id: [*]const u8, id_len: usize) ?*const abi.Node {
    if (active_index != null) {
        if (indexForRoot(node)) |idx| return indexTableLookup(idx.ids, idx.id_cap, id, id_len);
    }
    var stack = ConstNodeStack{};
    defer stack.deinit();
    if (!stack.push(node)) return null;
    while (stack.len > 0) {
        stack.len -= 1;
        const cur = stack.items.?[stack.len];
        if (cur.type == 1) {
            if (getAttr(cur, "id")) |v| {
                if (c.strlen(v) == id_len and c.strncmp(v, @ptrCast(id), id_len) == 0) return cur;
            }
        }
        if ((cur.type != 11 or cur == node) and !stack.pushChildrenReverse(cur)) return null;
    }
    return null;
}
fn isNonRenderedTag(node: *const abi.Node) bool {
    return tagEq(node, "head") or tagEq(node, "script") or tagEq(node, "style") or tagEq(node, "meta") or tagEq(node, "link") or tagEq(node, "title") or tagEq(node, "noscript") or tagEq(node, "template") or tagEq(node, "base");
}
fn selfHidden(node: *const abi.Node) bool {
    if (node.type != 1) return false;
    if (hasAttr(node, "hidden")) return true;
    if (attrEqCi(node, "aria-hidden", "true")) return true;
    if (tagEq(node, "input") and attrEqCi(node, "type", "hidden")) return true;
    if (node.computed) |comp| {
        const style: *const abi.ComputedStyle = @ptrCast(@alignCast(comp));
        if (style.display == 4) return true;
        if (style.visibility_hidden) return true;
    }
    return false;
}
export fn if_a11y_is_hidden(node: ?*const abi.Node) callconv(.c) bool {
    var cur = node orelse return true;
    while (true) {
        if (selfHidden(cur)) return true;
        if (isNonRenderedTag(cur)) return true;
        cur = cur.parent orelse break;
    }
    return false;
}
fn hasAccessibleNameAttr(node: *const abi.Node) bool {
    return attrTrimmedNonEmpty(node, "aria-label") or attrTrimmedNonEmpty(node, "aria-labelledby") or attrTrimmedNonEmpty(node, "title");
}
fn isSectioningTag(node: *const abi.Node) bool {
    return tagEq(node, "article") or tagEq(node, "section") or tagEq(node, "main") or tagEq(node, "aside") or tagEq(node, "nav");
}
fn sectioningAncestor(node: *const abi.Node) bool {
    var par = node.parent;
    while (par) |a| : (par = a.parent) {
        if (isSectioningTag(a)) return true;
    }
    return false;
}
fn implicitRole(node: *const abi.Node) c_int {
    return implicitRoleCtx(node, null);
}
fn implicitRoleCtx(node: *const abi.Node, in_sectioning: ?bool) c_int {
    if (node.type == 0) return ROLE_DOCUMENT;
    if (node.type == 2) return ROLE_TEXT;
    if (node.type != 1) return ROLE_NONE;
    if (isNonRenderedTag(node)) return ROLE_NONE;
    if (tagEq(node, "a") or tagEq(node, "area")) {
        if (hasAttr(node, "href")) return ROLE_LINK;
        return ROLE_GENERIC;
    }
    if (tagEq(node, "button")) return ROLE_BUTTON;
    if (tagEq(node, "input")) {
        const t = getAttr(node, "type") orelse return ROLE_TEXTBOX;
        if (c.strcasecmp(t, "hidden") == 0) return ROLE_NONE;
        if (c.strcasecmp(t, "checkbox") == 0) return ROLE_CHECKBOX;
        if (c.strcasecmp(t, "radio") == 0) return ROLE_RADIO;
        if (c.strcasecmp(t, "range") == 0) return ROLE_SLIDER;
        if (c.strcasecmp(t, "number") == 0) return ROLE_SPINBUTTON;
        if (c.strcasecmp(t, "submit") == 0 or c.strcasecmp(t, "reset") == 0 or c.strcasecmp(t, "button") == 0 or c.strcasecmp(t, "image") == 0) return ROLE_BUTTON;
        if (c.strcasecmp(t, "search") == 0) return ROLE_SEARCHBOX;
        return ROLE_TEXTBOX;
    }
    if (tagEq(node, "select")) {
        if (hasAttr(node, "multiple")) return ROLE_LISTBOX;
        const size = parseIntAttr(node, "size", 1);
        if (size > 1) return ROLE_LISTBOX;
        return ROLE_COMBOBOX;
    }
    if (tagEq(node, "option")) return ROLE_OPTION;
    if (tagEq(node, "textarea")) return ROLE_TEXTBOX;
    if (tagEq(node, "img")) {
        if (getAttr(node, "alt")) |alt| {
            if (alt[0] == 0 and !hasAccessibleNameAttr(node)) return ROLE_NONE;
        }
        return ROLE_IMG;
    }
    if (tagEq(node, "h1") or tagEq(node, "h2") or tagEq(node, "h3") or tagEq(node, "h4") or tagEq(node, "h5") or tagEq(node, "h6")) return ROLE_HEADING;
    if (tagEq(node, "nav")) return ROLE_NAVIGATION;
    if (tagEq(node, "main")) return ROLE_MAIN;
    if (tagEq(node, "header")) {
        if (in_sectioning orelse sectioningAncestor(node)) return ROLE_GENERIC;
        return ROLE_BANNER;
    }
    if (tagEq(node, "footer")) {
        if (in_sectioning orelse sectioningAncestor(node)) return ROLE_GENERIC;
        return ROLE_CONTENTINFO;
    }
    if (tagEq(node, "aside")) {
        if (hasAccessibleNameAttr(node)) return ROLE_COMPLEMENTARY;
        if (in_sectioning orelse sectioningAncestor(node)) return ROLE_GENERIC;
        return ROLE_COMPLEMENTARY;
    }
    if (tagEq(node, "section")) {
        if (hasAccessibleNameAttr(node)) return ROLE_REGION;
        return ROLE_GENERIC;
    }
    if (tagEq(node, "form")) {
        if (hasAccessibleNameAttr(node)) return ROLE_FORM;
        return ROLE_GENERIC;
    }
    if (tagEq(node, "search")) return ROLE_SEARCH;
    if (tagEq(node, "article")) return ROLE_ARTICLE;
    if (tagEq(node, "p")) return ROLE_PARAGRAPH;
    if (tagEq(node, "ul") or tagEq(node, "ol") or tagEq(node, "menu")) return ROLE_LIST;
    if (tagEq(node, "li")) return ROLE_LISTITEM;
    if (tagEq(node, "table")) return ROLE_TABLE;
    if (tagEq(node, "tr")) return ROLE_ROW;
    if (tagEq(node, "td")) return ROLE_CELL;
    if (tagEq(node, "th")) {
        if (attrEqCi(node, "scope", "row")) return ROLE_ROWHEADER;
        return ROLE_COLUMNHEADER;
    }
    if (tagEq(node, "progress")) return ROLE_PROGRESSBAR;
    if (tagEq(node, "meter")) return ROLE_METER;
    if (tagEq(node, "dfn") or tagEq(node, "dt")) return ROLE_TERM;
    if (tagEq(node, "dd")) return ROLE_DEFINITION;
    if (tagEq(node, "ins")) return ROLE_INSERTION;
    if (tagEq(node, "del")) return ROLE_DELETION;
    if (tagEq(node, "mark")) return ROLE_MARK;
    if (tagEq(node, "math")) return ROLE_MATH;
    if (tagEq(node, "output")) return ROLE_STATUS;
    if (tagEq(node, "optgroup")) return ROLE_GROUP;
    if (tagEq(node, "address")) return ROLE_GROUP;
    if (tagEq(node, "hgroup")) return ROLE_GROUP;
    if (tagEq(node, "caption") or tagEq(node, "figcaption") or tagEq(node, "legend")) return ROLE_CAPTION;
    if (tagEq(node, "sub")) return ROLE_SUBSCRIPT;
    if (tagEq(node, "sup")) return ROLE_SUPERSCRIPT;
    if (tagEq(node, "dialog")) return ROLE_DIALOG;
    if (tagEq(node, "figure")) return ROLE_FIGURE;
    if (tagEq(node, "blockquote")) return ROLE_BLOCKQUOTE;
    if (tagEq(node, "code")) return ROLE_CODE;
    if (tagEq(node, "em") or tagEq(node, "i")) return ROLE_EMPHASIS;
    if (tagEq(node, "strong") or tagEq(node, "b")) return ROLE_STRONG;
    if (tagEq(node, "time")) return ROLE_TIME;
    if (tagEq(node, "hr")) return ROLE_SEPARATOR;
    if (tagEq(node, "summary")) return ROLE_BUTTON;
    if (tagEq(node, "fieldset") or tagEq(node, "details")) return ROLE_GROUP;
    if (tagEq(node, "html") or tagEq(node, "body")) return ROLE_DOCUMENT;
    return ROLE_GENERIC;
}
export fn if_a11y_role_from_name(name: ?[*:0]const u8, out: ?*c_int) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const p = name orelse return abi.ERR_INVALID;
    var i: usize = 0;
    while (i < role_names.len) : (i += 1) {
        if (c.strcasecmp(p, role_names[i]) == 0) {
            o.* = @intCast(i);
            return abi.OK;
        }
    }
    if (c.strcasecmp(p, "presentation") == 0) {
        o.* = ROLE_NONE;
        return abi.OK;
    }
    if (c.strcasecmp(p, "image") == 0) {
        o.* = ROLE_IMG;
        return abi.OK;
    }
    if (c.strcasecmp(p, "menuitemcheckbox") == 0 or c.strcasecmp(p, "menuitemradio") == 0) {
        o.* = ROLE_MENUITEM;
        return abi.OK;
    }
    if (c.strcasecmp(p, "gridcell") == 0) {
        o.* = ROLE_CELL;
        return abi.OK;
    }
    o.* = ROLE_GENERIC;
    return abi.ERR_NOT_FOUND;
}
fn roleCtx(node: ?*const abi.Node, in_sectioning: ?bool) c_int {
    const n = node orelse return ROLE_NONE;
    if (n.type == 1) {
        if (getAttr(n, "role")) |role_attr| {
            var pos: usize = 0;
            while (role_attr[pos] != 0) {
                while (role_attr[pos] != 0 and isWs(role_attr[pos])) pos += 1;
                const start = pos;
                while (role_attr[pos] != 0 and !isWs(role_attr[pos])) pos += 1;
                if (pos == start) break;
                if (pos - start > 63) continue;
                var tmp: [64]u8 = undefined;
                const len = pos - start;
                _ = c.memcpy(&tmp, role_attr + start, len);
                tmp[len] = 0;
                var role: c_int = ROLE_GENERIC;
                if (if_a11y_role_from_name(@ptrCast(&tmp), &role) == abi.OK) return role;
            }
        }
    }
    return implicitRoleCtx(n, in_sectioning);
}
export fn if_a11y_role(node: ?*const abi.Node) callconv(.c) c_int {
    return roleCtx(node, null);
}
export fn if_a11y_role_name(role: c_int) callconv(.c) [*:0]const u8 {
    if (role < 0 or role >= @as(c_int, @intCast(role_names.len))) return "generic";
    return role_names[@intCast(role)];
}
fn collectText(node: *const abi.Node, out: *abi.Buf, include_hidden: bool, skip_controls: bool) bool {
    var stack = ConstNodeStack{};
    defer stack.deinit();
    var kids_buf: abi.NodeList = .{ .items = null, .len = 0, .cap = 0 };
    defer c.free(@ptrCast(kids_buf.items));
    if (!stack.push(node)) return false;
    while (stack.len > 0) {
        if (out.len >= 1048576) break;
        stack.len -= 1;
        const cur = stack.items.?[stack.len];
        if (cur.type == 2) {
            if (cur.text) |txt| {
                if (!appendCollapsedZ(out, txt)) return false;
            }
            continue;
        }
        if (cur.type != 1 and cur.type != 0) continue;
        if (!include_hidden and selfHidden(cur)) continue;
        if (isNonRenderedTag(cur)) continue;
        if (tagEq(cur, "br")) {
            if (out.len > 0) {
                const d = out.data orelse return false;
                if (d[out.len - 1] != ' ' and out.len < 1048576) {
                    if (!bufByte(out, ' ')) return false;
                }
            }
            continue;
        }
        if (tagEq(cur, "img")) {
            if (getAttr(cur, "alt")) |alt| {
                if (!appendCollapsed(out, " ", 1)) return false;
                if (!appendCollapsedZ(out, alt)) return false;
                if (!appendCollapsed(out, " ", 1)) return false;
            }
            continue;
        }
        if (skip_controls and (tagEq(cur, "input") or tagEq(cur, "select") or tagEq(cur, "textarea") or tagEq(cur, "button"))) continue;
        if (getAttr(cur, "aria-label")) |label| {
            const cur_role = if_a11y_role(cur);
            const naming_prohibited = getAttr(cur, "role") == null and (cur_role == ROLE_GENERIC or cur_role == ROLE_NONE or cur_role == ROLE_PARAGRAPH);
            if (cur.type == 1 and !naming_prohibited and attrTrimmedNonEmpty(cur, "aria-label")) {
                if (!appendCollapsed(out, " ", 1)) return false;
                if (!appendCollapsedZ(out, label)) return false;
                if (!appendCollapsed(out, " ", 1)) return false;
                continue;
            }
        }
        if (cur.text) |txt| {
            if (!appendCollapsedZ(out, txt)) return false;
        }
        const composed = cur.type == 1 and (tagEq(cur, "slot") or if_dom_shadow_root_internal(cur) != null);
        if (!composed) {
            if (!stack.pushChildrenReverse(cur)) return false;
            continue;
        }
        if (!composedChildrenReuse(cur, &kids_buf)) return false;
        const kids = kids_buf;
        if (kids.items) |items| {
            var ki = kids.len;
            while (ki > 0) {
                ki -= 1;
                if (!stack.push(items[ki])) {
                    return false;
                }
            }
        }
    }
    return true;
}
fn collectTextCached(node: *const abi.Node, out: *abi.Buf, include_hidden: bool, skip_controls: bool) bool {
    const idx = active_index orelse return collectText(node, out, include_hidden, skip_controls);
    if (out.len != 0) return collectText(node, out, include_hidden, skip_controls);
    const flags: u8 = (if (include_hidden) @as(u8, 1) else 0) | (if (skip_controls) @as(u8, 2) else 0);
    if (textCacheGet(idx, node, flags)) |cached| {
        return bufAppend(out, cached.ptr, cached.len);
    }
    if (!collectText(node, out, include_hidden, skip_controls)) return false;
    textCachePut(idx, node, flags, if (out.data) |data| data[0..out.len] else "");
    return true;
}
fn referencedText(node: *const abi.Node, ids: [*:0]const u8, out: *abi.Buf) bool {
    const root = rootOf(node);
    var local_refs: [128]?*const abi.Node = @splat(null);
    var local_texts: [128]?[*]u8 = @splat(null);
    var local_lens: [128]usize = @splat(0);
    var local_len: usize = 0;
    var local_bytes: usize = 0;
    defer for (0..local_len) |li| c.free(@ptrCast(local_texts[li]));
    var i: usize = 0;
    while (ids[i] != 0) {
        if (out.len >= 1048576) break;
        while (ids[i] != 0 and isWs(ids[i])) i += 1;
        if (ids[i] == 0) break;
        const start = i;
        while (ids[i] != 0 and !isWs(ids[i])) i += 1;
        if (findById(root, ids + start, i - start)) |ref| {
            if (attrTrimmedNonEmpty(ref, "aria-label")) {
                if (!appendCollapsed(out, " ", 1)) return false;
                if (!appendCollapsedZ(out, getAttr(ref, "aria-label"))) return false;
            } else if (active_index) |idx| {
                if (textCacheGet(idx, ref, 1)) |cached| {
                    if (!appendCollapsed(out, " ", 1)) return false;
                    if (!appendCollapsed(out, cached.ptr, cached.len)) return false;
                } else {
                    var scratch = abi.Buf{ .data = null, .len = 0, .cap = 0 };
                    defer c.free(scratch.data);
                    if (!collectText(ref, &scratch, true, false)) return false;
                    textCachePut(idx, ref, 1, if (scratch.data) |data| data[0..scratch.len] else "");
                    if (!appendCollapsed(out, " ", 1)) return false;
                    if (scratch.len > 0) {
                        const data = scratch.data orelse return false;
                        if (!appendCollapsed(out, data, scratch.len)) return false;
                    }
                }
            } else {
                var hit: ?usize = null;
                for (0..local_len) |li| {
                    if (local_refs[li] == ref) {
                        hit = li;
                        break;
                    }
                }
                if (hit) |li| {
                    if (!appendCollapsed(out, " ", 1)) return false;
                    if (local_lens[li] > 0) {
                        const data = local_texts[li] orelse return false;
                        if (!appendCollapsed(out, data, local_lens[li])) return false;
                    }
                } else {
                    var scratch = abi.Buf{ .data = null, .len = 0, .cap = 0 };
                    if (!collectText(ref, &scratch, true, false)) {
                        c.free(scratch.data);
                        return false;
                    }
                    if (local_len < local_refs.len and local_bytes + scratch.len <= 4194304) {
                        local_refs[local_len] = ref;
                        local_texts[local_len] = scratch.data;
                        local_lens[local_len] = scratch.len;
                        local_len += 1;
                        local_bytes += scratch.len;
                    } else {
                        defer c.free(scratch.data);
                    }
                    if (!appendCollapsed(out, " ", 1)) return false;
                    if (scratch.len > 0) {
                        const data = scratch.data orelse return false;
                        if (!appendCollapsed(out, data, scratch.len)) return false;
                    }
                }
            }
        }
    }
    trimBuf(out);
    return true;
}
fn firstChildTag(node: *const abi.Node, tag: [*:0]const u8) ?*const abi.Node {
    var child = node.first_child;
    while (child) |ch| {
        if (ch.type == 1 and tagEq(ch, tag)) return ch;
        child = ch.next_sibling;
    }
    return null;
}
fn findLabelFor(node: *const abi.Node, id: [*:0]const u8) ?*const abi.Node {
    if (active_index != null) {
        if (indexForRoot(node)) |idx| return indexTableLookup(idx.labels, idx.label_cap, id, c.strlen(id));
    }
    var stack = ConstNodeStack{};
    defer stack.deinit();
    if (!stack.push(node)) return null;
    while (stack.len > 0) {
        stack.len -= 1;
        const cur = stack.items.?[stack.len];
        if (cur.type == 1 and tagEq(cur, "label")) {
            if (getAttr(cur, "for")) |f| {
                if (c.strcmp(f, id) == 0) return cur;
            }
        }
        if ((cur.type != 11 or cur == node) and !stack.pushChildrenReverse(cur)) return null;
    }
    return null;
}
fn nameFromContentRole(role: c_int) bool {
    return role == ROLE_BUTTON or role == ROLE_LINK or role == ROLE_HEADING or role == ROLE_OPTION or role == ROLE_TAB or role == ROLE_MENUITEM or role == ROLE_CELL or role == ROLE_COLUMNHEADER or role == ROLE_ROWHEADER or role == ROLE_CHECKBOX or role == ROLE_RADIO or role == ROLE_SWITCH or role == ROLE_TREEITEM;
}
export fn if_a11y_compute_name(node: ?*const abi.Node, out: ?*abi.Buf) callconv(.c) c_int {
    const n0 = node orelse return abi.ERR_INVALID;
    if (active_index == null and n0.type == 1 and (attrTrimmedNonEmpty(n0, "aria-labelledby") or ((tagEq(n0, "input") or tagEq(n0, "select") or tagEq(n0, "textarea")) and getAttr(n0, "id") != null))) {
        const idx = indexPush(n0);
        defer indexPop(idx);
        return computeNameInner(node, out);
    }
    return computeNameInner(node, out);
}
fn computeNameInner(node: ?*const abi.Node, out: ?*abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const n = node orelse return abi.ERR_INVALID;
    bufReset(o);
    if (n.type == 2) {
        if (!appendCollapsedZ(o, n.text)) return abi.ERR_OOM;
        trimBuf(o);
        return abi.OK;
    }
    if (attrTrimmedNonEmpty(n, "aria-labelledby")) {
        if (!referencedText(n, getAttr(n, "aria-labelledby") orelse "", o)) return abi.ERR_OOM;
        if (o.len > 0) return abi.OK;
        bufReset(o);
    }
    if (attrTrimmedNonEmpty(n, "aria-label")) {
        if (!appendCollapsedZ(o, getAttr(n, "aria-label"))) return abi.ERR_OOM;
        trimBuf(o);
        return abi.OK;
    }
    if (tagEq(n, "img")) {
        if (getAttr(n, "alt")) |alt| {
            if (!appendCollapsedZ(o, alt)) return abi.ERR_OOM;
            trimBuf(o);
            return abi.OK;
        }
    }
    if (tagEq(n, "input")) {
        const t = getAttr(n, "type") orelse "text";
        if (c.strcasecmp(t, "submit") == 0 or c.strcasecmp(t, "reset") == 0 or c.strcasecmp(t, "button") == 0) {
            if (attrTrimmedNonEmpty(n, "value")) {
                if (!appendCollapsedZ(o, getAttr(n, "value"))) return abi.ERR_OOM;
            } else if (c.strcasecmp(t, "submit") == 0) {
                if (!appendCollapsed(o, "Submit", 6)) return abi.ERR_OOM;
            } else if (c.strcasecmp(t, "reset") == 0) {
                if (!appendCollapsed(o, "Reset", 5)) return abi.ERR_OOM;
            }
            trimBuf(o);
            if (o.len > 0) return abi.OK;
        }
        if (c.strcasecmp(t, "image") == 0) {
            if (getAttr(n, "alt")) |alt| {
                if (!appendCollapsedZ(o, alt)) return abi.ERR_OOM;
                trimBuf(o);
                if (o.len > 0) return abi.OK;
            }
            if (attrTrimmedNonEmpty(n, "value")) {
                if (!appendCollapsedZ(o, getAttr(n, "value"))) return abi.ERR_OOM;
                trimBuf(o);
                if (o.len > 0) return abi.OK;
            }
        }
    }
    if (tagEq(n, "fieldset")) {
        if (firstChildTag(n, "legend")) |legend| {
            if (!collectTextCached(legend, o, false, false)) return abi.ERR_OOM;
            trimBuf(o);
            if (o.len > 0) return abi.OK;
        }
    }
    if (tagEq(n, "table")) {
        if (firstChildTag(n, "caption")) |caption| {
            if (!collectTextCached(caption, o, false, false)) return abi.ERR_OOM;
            trimBuf(o);
            if (o.len > 0) return abi.OK;
        }
    }
    if (tagEq(n, "figure")) {
        if (firstChildTag(n, "figcaption")) |cap| {
            if (!collectTextCached(cap, o, false, false)) return abi.ERR_OOM;
            trimBuf(o);
            if (o.len > 0) return abi.OK;
        }
    }
    if (tagEq(n, "input") or tagEq(n, "select") or tagEq(n, "textarea")) {
        if (getAttr(n, "id")) |id| {
            if (id[0] != 0) {
                if (findLabelFor(rootOf(n), id)) |label| {
                    if (!collectTextCached(label, o, false, true)) return abi.ERR_OOM;
                    trimBuf(o);
                    if (o.len > 0) return abi.OK;
                    bufReset(o);
                }
            }
        }
        var p = n.parent;
        while (p) |par| {
            if (tagEq(par, "label")) {
                if (!collectTextCached(par, o, false, true)) return abi.ERR_OOM;
                trimBuf(o);
                if (o.len > 0) return abi.OK;
                bufReset(o);
                break;
            }
            p = par.parent;
        }
    }
    const role = if_a11y_role(n);
    if (nameFromContentRole(role) or tagEq(n, "summary")) {
        if (!collectTextCached(n, o, false, false)) return abi.ERR_OOM;
        trimBuf(o);
        if (o.len > 0) return abi.OK;
        bufReset(o);
    }
    if ((tagEq(n, "input") or tagEq(n, "textarea")) and attrTrimmedNonEmpty(n, "placeholder")) {
        if (!appendCollapsedZ(o, getAttr(n, "placeholder"))) return abi.ERR_OOM;
        trimBuf(o);
        return abi.OK;
    }
    if (attrTrimmedNonEmpty(n, "title")) {
        if (!appendCollapsedZ(o, getAttr(n, "title"))) return abi.ERR_OOM;
        trimBuf(o);
        return abi.OK;
    }
    return abi.OK;
}
export fn if_a11y_compute_description(node: ?*const abi.Node, out: ?*abi.Buf) callconv(.c) c_int {
    const n0 = node orelse return abi.ERR_INVALID;
    if (active_index == null and n0.type == 1 and attrTrimmedNonEmpty(n0, "aria-describedby")) {
        const idx = indexPush(n0);
        defer indexPop(idx);
        return computeDescriptionInner(node, out);
    }
    return computeDescriptionInner(node, out);
}
fn computeDescriptionInner(node: ?*const abi.Node, out: ?*abi.Buf) c_int {
    return computeDescriptionWithName(node, out, null);
}
fn computeDescriptionWithName(node: ?*const abi.Node, out: ?*abi.Buf, precomputed_name: ?*const abi.Buf) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const n = node orelse return abi.ERR_INVALID;
    bufReset(o);
    if (attrTrimmedNonEmpty(n, "aria-describedby")) {
        if (!referencedText(n, getAttr(n, "aria-describedby") orelse "", o)) return abi.ERR_OOM;
        if (o.len > 0) return abi.OK;
        bufReset(o);
    }
    if (attrTrimmedNonEmpty(n, "aria-description")) {
        if (!appendCollapsedZ(o, getAttr(n, "aria-description"))) return abi.ERR_OOM;
        trimBuf(o);
        return abi.OK;
    }
    if (attrTrimmedNonEmpty(n, "title")) {
        var name_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer {
            c.free(name_buf.data);
        }
        if (precomputed_name) |pn| {
            if (pn.len > 0 and !bufAppend(&name_buf, pn.data orelse @ptrCast(""), pn.len)) return abi.ERR_OOM;
        } else {
            if (if_a11y_compute_name(n, &name_buf) != abi.OK) return abi.ERR_OOM;
        }
        var title_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
        defer {
            c.free(title_buf.data);
        }
        if (!appendCollapsedZ(&title_buf, getAttr(n, "title"))) return abi.ERR_OOM;
        trimBuf(&title_buf);
        const same = name_buf.len == title_buf.len and (name_buf.len == 0 or c.memcmp(name_buf.data, title_buf.data, name_buf.len) == 0);
        if (!same and title_buf.len > 0) {
            if (!bufAppend(o, title_buf.data orelse @ptrCast(""), title_buf.len)) return abi.ERR_OOM;
        }
    }
    return abi.OK;
}
fn triStateAttr(node: *const abi.Node, name: [*:0]const u8) c_int {
    const v = getAttr(node, name) orelse return -1;
    if (c.strcasecmp(v, "true") == 0) return 1;
    if (c.strcasecmp(v, "false") == 0) return 0;
    if (c.strcasecmp(v, "mixed") == 0) return 2;
    return -1;
}
fn firstLegendChild(node: *const abi.Node) ?*const abi.Node {
    var child = node.first_child;
    while (child) |ch| : (child = ch.next_sibling) {
        if (ch.type == 1 and tagEq(ch, "legend")) return ch;
    }
    return null;
}
fn isFirstLegendChild(child: *const abi.Node) bool {
    if (!tagEq(child, "legend")) return false;
    var sib = child.prev_sibling;
    while (sib) |s| : (sib = s.prev_sibling) {
        if (s.type == 1 and tagEq(s, "legend")) return false;
    }
    return true;
}
fn fieldsetDisabledAncestor(node: *const abi.Node) bool {
    var child: *const abi.Node = node;
    var p = node.parent;
    while (p) |par| {
        if (tagEq(par, "fieldset") and hasAttr(par, "disabled")) {
            if (!isFirstLegendChild(child)) return true;
        }
        child = par;
        p = par.parent;
    }
    return false;
}
fn isDisableable(node: *const abi.Node) bool {
    if (node.type != 1) return false;
    if (tagEq(node, "button") or tagEq(node, "input") or tagEq(node, "select") or tagEq(node, "textarea") or tagEq(node, "optgroup") or tagEq(node, "option") or tagEq(node, "fieldset")) return true;
    const tag = node.tag orelse return false;
    var i: usize = 0;
    while (tag[i] != 0) : (i += 1) if (tag[i] == '-') return true;
    return false;
}
fn ariaDisabledValue(v: [*:0]const u8) bool {
    var i: usize = 0;
    while (v[i] != 0 and isWs(v[i])) i += 1;
    const start = i;
    while (v[i] != 0 and !isWs(v[i])) i += 1;
    const word = v[start..i];
    while (v[i] != 0 and isWs(v[i])) i += 1;
    if (v[i] != 0) return false;
    return word.len == 4 and c.strncasecmp(@ptrCast(word.ptr), "true", 4) == 0;
}
fn ariaDisabledAttr(node: *const abi.Node) bool {
    const v = getAttr(node, "aria-disabled") orelse return false;
    return ariaDisabledValue(v);
}
fn ownDisabled(node: *const abi.Node) bool {
    if (ariaDisabledAttr(node)) return true;
    if (isDisableable(node) and hasAttr(node, "disabled")) return true;
    if (tagEq(node, "option")) {
        if (node.parent) |par| {
            if (tagEq(par, "optgroup") and (hasAttr(par, "disabled") or ariaDisabledAttr(par))) return true;
        }
    }
    return false;
}
fn selectDisabledAncestor(node: *const abi.Node) bool {
    if (!tagEq(node, "option") and !tagEq(node, "optgroup")) return false;
    var p = node.parent;
    while (p) |par| : (p = par.parent) {
        if (tagEq(par, "select")) return hasAttr(par, "disabled") or ariaDisabledAttr(par);
        if (!tagEq(par, "optgroup")) return false;
    }
    return false;
}
fn childSelectDisabled(parent: *const abi.Node, inherited: bool) bool {
    if (tagEq(parent, "select")) return hasAttr(parent, "disabled") or ariaDisabledAttr(parent);
    if (tagEq(parent, "optgroup")) return inherited;
    return false;
}
fn ariaDisabledEffective(node: *const abi.Node) bool {
    var cur: ?*const abi.Node = node;
    while (cur) |n| : (cur = n.parent) {
        if (getAttr(n, "aria-disabled")) |v| return ariaDisabledValue(v);
    }
    return false;
}
fn childAriaDisabled(parent: *const abi.Node, inherited: bool) bool {
    if (getAttr(parent, "aria-disabled")) |v| return ariaDisabledValue(v);
    return inherited;
}
fn ariaDisabledInherited(node: *const abi.Node) bool {
    if (getAttr(node, "aria-disabled") != null) return false;
    const parent = node.parent orelse return false;
    return ariaDisabledEffective(parent);
}
fn isDisabled(node: *const abi.Node) bool {
    if (ownDisabled(node)) return true;
    if (ariaDisabledInherited(node)) return true;
    if (selectDisabledAncestor(node)) return true;
    return isDisableable(node) and fieldsetDisabledAncestor(node);
}
fn selectNativeDisabledAncestor(node: *const abi.Node) bool {
    if (!tagEq(node, "option") and !tagEq(node, "optgroup")) return false;
    var p = node.parent;
    while (p) |par| : (p = par.parent) {
        if (tagEq(par, "optgroup") and hasAttr(par, "disabled")) return true;
        if (tagEq(par, "select")) return hasAttr(par, "disabled");
        if (!tagEq(par, "optgroup")) return false;
    }
    return false;
}
fn childSelectNativeDisabled(parent: *const abi.Node, inherited: bool) bool {
    if (tagEq(parent, "select")) return hasAttr(parent, "disabled");
    if (tagEq(parent, "optgroup")) return inherited or hasAttr(parent, "disabled");
    return false;
}
fn nativeDisabled(node: *const abi.Node) bool {
    if (isDisableable(node) and hasAttr(node, "disabled")) return true;
    if (tagEq(node, "option") or tagEq(node, "optgroup")) {
        var p = node.parent;
        while (p) |par| : (p = par.parent) {
            if (tagEq(par, "optgroup") and hasAttr(par, "disabled")) return true;
            if (tagEq(par, "select")) {
                if (hasAttr(par, "disabled")) return true;
                break;
            }
            if (!tagEq(par, "optgroup")) break;
        }
    }
    return isDisableable(node) and fieldsetDisabledAncestor(node);
}
fn childFieldsetDisabled(parent: *const abi.Node, child: *const abi.Node, inherited: bool) bool {
    if (inherited) return true;
    if (tagEq(parent, "fieldset") and hasAttr(parent, "disabled")) {
        return !isFirstLegendChild(child);
    }
    return false;
}
fn parseTabindexValue(node: *const abi.Node, out: *c_int) bool {
    const v = getAttr(node, "tabindex") orelse return false;
    var i: usize = 0;
    while (v[i] != 0 and isWs(v[i])) i += 1;
    const start = i;
    if (v[i] == '+' or v[i] == '-') i += 1;
    const digits_start = i;
    while (v[i] >= '0' and v[i] <= '9') i += 1;
    if (i == digits_start) return false;
    while (v[i] != 0 and isWs(v[i])) i += 1;
    if (v[i] != 0) return false;
    _ = start;
    out.* = parseIntAttr(node, "tabindex", 0);
    return true;
}
fn naturallyFocusable(node: *const abi.Node) bool {
    if (node.type != 1) return false;
    if ((tagEq(node, "a") or tagEq(node, "area")) and hasAttr(node, "href")) return true;
    if (tagEq(node, "button") or tagEq(node, "select") or tagEq(node, "textarea") or tagEq(node, "iframe")) return true;
    if (tagEq(node, "summary")) {
        if (node.parent) |parent| {
            if (tagEq(parent, "details")) {
                var child = parent.first_child;
                while (child) |ch| : (child = ch.next_sibling) {
                    if (tagEq(ch, "summary")) return ch == node;
                }
            }
        }
        return false;
    }
    if (tagEq(node, "details")) return true;
    if (tagEq(node, "input")) return !attrEqCi(node, "type", "hidden");
    if ((tagEq(node, "audio") or tagEq(node, "video")) and hasAttr(node, "controls")) return true;
    if (getAttr(node, "contenteditable")) |v| {
        if (c.strcasecmp(v, "false") != 0) return true;
    }
    return false;
}
fn selfRenderedHidden(node: *const abi.Node) bool {
    if (node.type != 1) return false;
    if (hasAttr(node, "hidden")) return true;
    if (isNonRenderedTag(node)) return true;
    if (tagEq(node, "input") and attrEqCi(node, "type", "hidden")) return true;
    if (node.computed) |comp| {
        const style: *const abi.ComputedStyle = @ptrCast(@alignCast(comp));
        if (style.display == 4 or style.visibility_hidden) return true;
    }
    return false;
}
fn renderedHiddenForFocus(node: *const abi.Node) bool {
    var cur: ?*const abi.Node = node;
    while (cur) |n| {
        if (selfRenderedHidden(n)) return true;
        cur = n.parent;
    }
    return false;
}
fn hiddenAncestor(node: *const abi.Node) bool {
    var cur = node.parent;
    while (cur) |n| {
        if (selfHidden(n) or isNonRenderedTag(n)) return true;
        cur = n.parent;
    }
    return false;
}
fn renderedHiddenAncestor(node: *const abi.Node) bool {
    var cur = node.parent;
    while (cur) |n| {
        if (selfRenderedHidden(n)) return true;
        cur = n.parent;
    }
    return false;
}
export fn if_a11y_is_focusable(node: ?*const abi.Node) callconv(.c) bool {
    const n = node orelse return false;
    if (n.type != 1) return false;
    if (nativeDisabled(n)) return false;
    if (renderedHiddenForFocus(n)) return false;
    var tabindex: c_int = 0;
    if (parseTabindexValue(n, &tabindex)) return true;
    return naturallyFocusable(n);
}
fn siblingSetInfo(node: *const abi.Node, pos: *c_int, size: *c_int) void {
    pos.* = parseIntAttr(node, "aria-posinset", 0);
    size.* = parseIntAttr(node, "aria-setsize", 0);
    if (pos.* != 0 and size.* != 0) return;
    const parent = node.parent orelse return;
    const my_role = if_a11y_role(node);
    if (my_role != ROLE_LISTITEM and my_role != ROLE_OPTION and my_role != ROLE_TAB and my_role != ROLE_RADIO and my_role != ROLE_TREEITEM) return;
    if (active_index) |idx| {
        var cached_pos: c_int = 0;
        var cached_size: c_int = 0;
        if (siblingLookup(idx, node, &cached_pos, &cached_size)) {
            if (pos.* == 0) pos.* = cached_pos;
            if (size.* == 0) size.* = cached_size;
            return;
        }
    }
    var count: c_int = 0;
    var my_pos: c_int = 0;
    var matches = ConstNodeStack{};
    defer matches.deinit();
    var matches_complete = true;
    var child = parent.first_child;
    while (child) |ch| {
        if (ch.type == 1 and if_a11y_role(ch) == my_role) {
            if (count < 2147483647) count += 1;
            if (ch == node) my_pos = count;
            if (active_index) |idx| {
                if (idx.sib_len + matches.len < 262144) {
                    if (!matches.push(ch)) matches_complete = false;
                } else {
                    matches_complete = false;
                }
            }
        }
        child = ch.next_sibling;
    }
    if (matches_complete) {
        if (active_index) |idx| {
            if (matches.items) |items| {
                for (0..matches.len) |i| {
                    siblingInsert(idx, items[i], @intCast(i + 1), count);
                }
            }
        }
    }
    if (pos.* == 0) pos.* = my_pos;
    if (size.* == 0) size.* = count;
}
export fn if_a11y_compute_state(node: ?*const abi.Node, out: ?*State) callconv(.c) void {
    if (active_index == null) {
        if (node) |n| {
            const role = if_a11y_role(n);
            if (role == ROLE_LISTITEM or role == ROLE_OPTION or role == ROLE_TAB or role == ROLE_RADIO or role == ROLE_TREEITEM) {
                const idx = indexPush(n);
                defer indexPop(idx);
                computeStateInner(node, out, null, null, null, null, null, null);
                return;
            }
        }
    }
    computeStateInner(node, out, null, null, null, null, null, null);
}
fn computeStateInner(node: ?*const abi.Node, out: ?*State, anc_hidden: ?bool, anc_rendered: ?bool, fieldset_disabled: ?bool, select_disabled: ?bool, aria_disabled: ?bool, native_disabled: ?bool) void {
    const o = out orelse return;
    o.* = State{
        .hidden = true,
        .disabled = false,
        .checked = -1,
        .selected = -1,
        .expanded = -1,
        .pressed = -1,
        .readonly = false,
        .required = false,
        .invalid = false,
        .busy = false,
        .level = 0,
        .pos_in_set = 0,
        .set_size = 0,
        .has_value = false,
        .value_now = 0,
        .value_min = 0,
        .value_max = 0,
        .tabindex = -1,
        .focusable = false,
    };
    const n = node orelse return;
    o.hidden = if (anc_hidden) |h| h or selfHidden(n) or isNonRenderedTag(n) else if_a11y_is_hidden(n);
    o.disabled = ownDisabled(n) or (if (getAttr(n, "aria-disabled")) |v| ariaDisabledValue(v) else (aria_disabled orelse ariaDisabledInherited(n))) or ((tagEq(n, "option") or tagEq(n, "optgroup")) and (select_disabled orelse selectDisabledAncestor(n))) or (isDisableable(n) and (fieldset_disabled orelse fieldsetDisabledAncestor(n)));
    o.checked = triStateAttr(n, "aria-checked");
    if (o.checked == -1 and tagEq(n, "input") and (attrEqCi(n, "type", "checkbox") or attrEqCi(n, "type", "radio"))) {
        o.checked = if (if_dom_control_checked(n)) 1 else 0;
    }
    o.selected = triStateAttr(n, "aria-selected");
    if (o.selected == -1 and tagEq(n, "option")) {
        o.selected = if (hasAttr(n, "selected")) 1 else 0;
    }
    o.expanded = triStateAttr(n, "aria-expanded");
    if (o.expanded == 2) o.expanded = -1;
    o.pressed = triStateAttr(n, "aria-pressed");
    o.readonly = hasAttr(n, "readonly") or attrEqCi(n, "aria-readonly", "true");
    o.required = hasAttr(n, "required") or attrEqCi(n, "aria-required", "true");
    o.invalid = attrEqCi(n, "aria-invalid", "true") or attrEqCi(n, "aria-invalid", "grammar") or attrEqCi(n, "aria-invalid", "spelling");
    o.busy = attrEqCi(n, "aria-busy", "true");
    o.level = parseIntAttr(n, "aria-level", 0);
    if (o.level == 0 and n.tag != null) {
        const t = n.tag orelse "";
        if ((t[0] == 'h' or t[0] == 'H') and t[1] >= '1' and t[1] <= '6' and t[2] == 0) o.level = t[1] - '0';
    }
    siblingSetInfo(n, &o.pos_in_set, &o.set_size);
    var found_now = false;
    var found_min = false;
    var found_max = false;
    o.value_now = parseDoubleAttr(n, "aria-valuenow", 0, &found_now);
    o.value_min = parseDoubleAttr(n, "aria-valuemin", 0, &found_min);
    o.value_max = parseDoubleAttr(n, "aria-valuemax", 100, &found_max);
    if (!found_now and (tagEq(n, "progress") or tagEq(n, "meter") or (tagEq(n, "input") and (attrEqCi(n, "type", "range") or attrEqCi(n, "type", "number"))))) {
        o.value_now = parseDoubleAttr(n, "value", 0, &found_now);
        if (!found_min) o.value_min = parseDoubleAttr(n, "min", 0, &found_min);
        if (!found_max) o.value_max = parseDoubleAttr(n, "max", if (tagEq(n, "progress")) 1 else 100, &found_max);
    }
    o.has_value = found_now;
    var parsed_tabindex: c_int = 0;
    if (parseTabindexValue(n, &parsed_tabindex)) {
        o.tabindex = parsed_tabindex;
    } else if (naturallyFocusable(n)) {
        o.tabindex = 0;
    } else {
        o.tabindex = -1;
    }
    if (anc_rendered) |r| {
        var ti: c_int = 0;
        o.focusable = n.type == 1 and !(native_disabled orelse nativeDisabled(n)) and !r and !selfRenderedHidden(n) and (parseTabindexValue(n, &ti) or naturallyFocusable(n));
    } else {
        o.focusable = if_a11y_is_focusable(n);
    }
}
export fn if_a11y_node_new(tag: ?[*:0]const u8, text: ?[*:0]const u8) callconv(.c) ?*abi.Node {
    const raw = c.calloc(1, @sizeOf(abi.Node)) orelse return null;
    const node: *abi.Node = @ptrCast(@alignCast(raw));
    if (tag) |t| {
        node.type = 1;
        node.tag = abi.dupeZ(t);
        if (node.tag == null) {
            c.free(raw);
            return null;
        }
    } else {
        node.type = 2;
    }
    if (text) |t| {
        node.text = abi.dupeZ(t);
        if (node.text == null) {
            c.free(node.tag);
            c.free(raw);
            return null;
        }
    }
    return node;
}
export fn if_a11y_node_set_attr(node: ?*abi.Node, name: ?[*:0]const u8, value: ?[*:0]const u8) callconv(.c) c_int {
    const n = node orelse return abi.ERR_INVALID;
    const nm = name orelse return abi.ERR_INVALID;
    const v = value orelse "";
    if (n.attrs) |attrs| {
        var i: usize = 0;
        while (i < n.attr_len) : (i += 1) {
            const an = attrs[i].name orelse continue;
            if (c.strcasecmp(an, nm) == 0) {
                const dup = abi.dupeZ(v) orelse return abi.ERR_OOM;
                c.free(attrs[i].value);
                attrs[i].value = dup;
                if_dom_collection_invalidate_all();
                return abi.OK;
            }
        }
    }
    if (n.attr_len + 1 > n.attr_cap) {
        if (n.attr_cap > ~@as(usize, 0) / (2 * @sizeOf(abi.Attr))) return abi.ERR_OOM;
        const cap: usize = if (n.attr_cap == 0) 4 else n.attr_cap * 2;
        const raw = c.realloc(n.attrs, cap * @sizeOf(abi.Attr)) orelse return abi.ERR_OOM;
        n.attrs = @ptrCast(@alignCast(raw));
        n.attr_cap = cap;
    }
    const attrs = n.attrs orelse return abi.ERR_OOM;
    const name_dup = abi.dupeZ(nm) orelse return abi.ERR_OOM;
    const value_dup = abi.dupeZ(v) orelse {
        c.free(name_dup);
        return abi.ERR_OOM;
    };
    attrs[n.attr_len] = abi.Attr{ .name = name_dup, .value = value_dup };
    n.attr_len += 1;
    if_dom_collection_invalidate_all();
    return abi.OK;
}
export fn if_a11y_node_append(parent: ?*abi.Node, child: ?*abi.Node) callconv(.c) void {
    const p = parent orelse return;
    const ch = child orelse return;
    if (ch.parent != null) return;
    var anc: ?*abi.Node = p;
    while (anc) |a| : (anc = a.parent) {
        if (a == ch) return;
    }
    ch.parent = p;
    ch.next_sibling = null;
    ch.prev_sibling = p.last_child;
    if (p.last_child) |last| {
        last.next_sibling = ch;
    } else {
        p.first_child = ch;
    }
    p.last_child = ch;
    if_dom_collection_invalidate_all();
}
export fn if_a11y_node_free_recursive(node: ?*abi.Node) callconv(.c) void {
    const root = node orelse return;
    var stack = ConstNodeStack{};
    defer stack.deinit();
    if (!stack.push(root)) return;
    while (stack.len > 0) {
        stack.len -= 1;
        const cur_const = stack.items.?[stack.len];
        const n: *abi.Node = @constCast(cur_const);
        var child = n.last_child;
        while (child) |ch| : (child = ch.prev_sibling) {
            if (!stack.push(ch)) break;
        }
        if (n.attrs) |attrs| {
            var i: usize = 0;
            while (i < n.attr_len) : (i += 1) {
                c.free(attrs[i].name);
                c.free(attrs[i].value);
            }
            c.free(attrs);
        }
        c.free(n.tag);
        c.free(n.text);
        c.free(n);
    }
}
const FocusEntry = struct {
    node: *abi.Node,
    tabindex: c_int,
    order: usize,
    radio_name: ?[*:0]const u8 = null,
    radio_owner: ?*const abi.Node = null,
    radio_root: ?*const abi.Node = null,
};
const FocusFrame = struct { node: *abi.Node, anc_rendered: bool, fieldset_disabled: bool, select_native_disabled: bool, inert: bool };
const RadioCandidate = struct { node: *abi.Node, name: [*:0]const u8, owner: ?*const abi.Node, root: *const abi.Node, checked: bool, tabbable: bool };
fn formOwnerA11y(node: *const abi.Node) ?*const abi.Node {
    if (getAttr(node, "form")) |form_id| {
        const found = findById(rootOf(node), form_id, c.strlen(form_id)) orelse return null;
        if (tagEq(found, "form")) return found;
        return null;
    }
    var anc = node.parent;
    while (anc) |a| : (anc = a.parent) {
        if (a.type == 11) break;
        if (tagEq(a, "form")) return a;
    }
    return null;
}
fn collectFocusable(root: *abi.Node, entries: *?[*]FocusEntry, len: *usize, cap: *usize, order: *usize, radios: *?[*]RadioCandidate, radios_len: *usize, radios_cap: *usize) bool {
    var owner_cache_id: ?[*:0]const u8 = null;
    var owner_cache_root: ?*const abi.Node = null;
    var owner_cache_owner: ?*const abi.Node = null;
    var owner_cache_parent: ?*const abi.Node = null;
    var owner_cache_parent_owner: ?*const abi.Node = null;
    var owner_cache_parent_valid = false;
    var frames: ?[*]FocusFrame = null;
    var flen: usize = 0;
    var fcap: usize = 0;
    defer c.free(@ptrCast(frames));
    var kids_buf: abi.NodeList = .{ .items = null, .len = 0, .cap = 0 };
    defer c.free(@ptrCast(kids_buf.items));
    const pushFrame = struct {
        fn f(frames_ptr: *?[*]FocusFrame, len_ptr: *usize, cap_ptr: *usize, frame: FocusFrame) bool {
            if (len_ptr.* == cap_ptr.*) {
                if (cap_ptr.* > ~@as(usize, 0) / (2 * @sizeOf(FocusFrame))) return false;
                const ncap: usize = if (cap_ptr.* == 0) 64 else cap_ptr.* * 2;
                const raw = c.realloc(@ptrCast(frames_ptr.*), ncap * @sizeOf(FocusFrame)) orelse return false;
                frames_ptr.* = @ptrCast(@alignCast(raw));
                cap_ptr.* = ncap;
            }
            frames_ptr.*.?[len_ptr.*] = frame;
            len_ptr.* += 1;
            return true;
        }
    }.f;
    var root_inert = false;
    {
        var anc: ?*const abi.Node = root.parent;
        while (anc) |a| : (anc = a.parent) {
            if (a.type == 1 and hasAttr(a, "inert")) root_inert = true;
        }
    }
    if (!pushFrame(&frames, &flen, &fcap, .{ .node = root, .anc_rendered = renderedHiddenAncestor(root), .fieldset_disabled = fieldsetDisabledAncestor(root), .select_native_disabled = selectNativeDisabledAncestor(root), .inert = root_inert })) return false;
    while (flen > 0) {
        flen -= 1;
        const frame = frames.?[flen];
        const node = frame.node;
        const node_inert = frame.inert or (node.type == 1 and hasAttr(node, "inert"));
        if (node.type == 1 and !node_inert and !(isDisableable(node) and hasAttr(node, "disabled")) and !((tagEq(node, "option") or tagEq(node, "optgroup")) and frame.select_native_disabled) and !(isDisableable(node) and frame.fieldset_disabled) and !frame.anc_rendered and !selfRenderedHidden(node)) {
            var ti: c_int = 0;
            const has_ti = parseTabindexValue(node, &ti);
            if ((has_ti or naturallyFocusable(node)) and tagEq(node, "input") and attrEqCi(node, "type", "radio")) {
                if (getAttr(node, "name")) |rname| {
                    if (rname[0] != 0) {
                        if (radios_len.* >= 1048576) return false;
                        if (radios_len.* + 1 > radios_cap.*) {
                            if (radios_cap.* > ~@as(usize, 0) / (2 * @sizeOf(RadioCandidate))) return false;
                            const new_cap: usize = if (radios_cap.* == 0) 16 else radios_cap.* * 2;
                            const raw = c.realloc(radios.*, new_cap * @sizeOf(RadioCandidate)) orelse return false;
                            radios.* = @ptrCast(@alignCast(raw));
                            radios_cap.* = new_cap;
                        }
                        const rarr = radios.* orelse return false;
                        var rowner: ?*const abi.Node = null;
                        if (getAttr(node, "form")) |fid| {
                            const groot = rootOf(node);
                            if (owner_cache_id != null and owner_cache_root == groot and c.strcmp(owner_cache_id.?, fid) == 0) {
                                rowner = owner_cache_owner;
                            } else {
                                rowner = formOwnerA11y(node);
                                owner_cache_id = fid;
                                owner_cache_root = groot;
                                owner_cache_owner = rowner;
                            }
                        } else if (owner_cache_parent_valid and owner_cache_parent == node.parent) {
                            rowner = owner_cache_parent_owner;
                        } else {
                            rowner = formOwnerA11y(node);
                            owner_cache_parent = node.parent;
                            owner_cache_parent_owner = rowner;
                            owner_cache_parent_valid = true;
                        }
                        rarr[radios_len.*] = .{ .node = node, .name = rname, .owner = rowner, .root = rootOf(node), .checked = if_dom_control_checked(node), .tabbable = !has_ti or ti >= 0 };
                        radios_len.* += 1;
                    }
                }
            }
            if (has_ti or naturallyFocusable(node)) {
                if (!has_ti or ti >= 0) {
                    if (len.* >= 1048576) return false;
                    if (len.* + 1 > cap.*) {
                        if (cap.* > ~@as(usize, 0) / (2 * @sizeOf(FocusEntry))) return false;
                        const new_cap: usize = if (cap.* == 0) 16 else cap.* * 2;
                        const raw = c.realloc(entries.*, new_cap * @sizeOf(FocusEntry)) orelse return false;
                        entries.* = @ptrCast(@alignCast(raw));
                        cap.* = new_cap;
                    }
                    const arr = entries.* orelse return false;
                    arr[len.*] = FocusEntry{ .node = node, .tabindex = if (has_ti) ti else 0, .order = order.* };
                    if (tagEq(node, "input") and attrEqCi(node, "type", "radio")) {
                        if (getAttr(node, "name")) |rname| {
                            if (rname[0] != 0 and radios_len.* > 0 and radios.*.?[radios_len.* - 1].node == node) {
                                arr[len.*].radio_name = rname;
                                arr[len.*].radio_owner = radios.*.?[radios_len.* - 1].owner;
                                arr[len.*].radio_root = radios.*.?[radios_len.* - 1].root;
                            }
                        }
                    }
                    len.* += 1;
                }
            }
        }
        order.* += 1;
        if (node.type == 11 and node != root) continue;
        const child_rendered = frame.anc_rendered or selfRenderedHidden(node);
        if (!composedChildrenReuse(node, &kids_buf)) return false;
        const kids = kids_buf;
        if (kids.items) |items| {
            var ki = kids.len;
            while (ki > 0) {
                ki -= 1;
                const ch = items[ki];
                if (!pushFrame(&frames, &flen, &fcap, .{ .node = ch, .anc_rendered = child_rendered, .fieldset_disabled = childFieldsetDisabled(node, ch, frame.fieldset_disabled), .select_native_disabled = childSelectNativeDisabled(node, frame.select_native_disabled), .inert = node_inert })) {
                    return false;
                }
            }
        }
    }
    return true;
}
export fn if_a11y_focus_order(root: ?*abi.Node, out: ?*NodeList) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const r = root orelse return abi.ERR_INVALID;
    o.items = null;
    o.len = 0;
    o.cap = 0;
    var entries: ?[*]FocusEntry = null;
    var len: usize = 0;
    var cap: usize = 0;
    var order: usize = 0;
    var radios: ?[*]RadioCandidate = null;
    var radios_len: usize = 0;
    var radios_cap: usize = 0;
    defer {
        c.free(entries);
        c.free(@ptrCast(radios));
    }
    if (!collectFocusable(r, &entries, &len, &cap, &order, &radios, &radios_len, &radios_cap)) return abi.ERR_OOM;
    if (radios_len > 0 and len > 0) {
        const GroupEntry = struct { name: [*:0]const u8, owner: ?*const abi.Node, root: *const abi.Node, first: ?*abi.Node = null, checked: ?*abi.Node = null, occupied: bool = false };
        var gcap: usize = 64;
        while (gcap < radios_len * 2) {
            if (gcap > ~@as(usize, 0) / (2 * @sizeOf(GroupEntry))) return abi.ERR_OOM;
            gcap *= 2;
        }
        const graw = c.calloc(gcap, @sizeOf(GroupEntry)) orelse return abi.ERR_OOM;
        {
            defer c.free(graw);
            const groups: [*]GroupEntry = @ptrCast(@alignCast(graw));
            const hashGroup = struct {
                fn f(name: [*:0]const u8, owner: ?*const abi.Node, groot: *const abi.Node) usize {
                    var h: usize = 1469598103934665603;
                    var i: usize = 0;
                    while (name[i] != 0) : (i += 1) {
                        h ^= name[i];
                        h *%= 1099511628211;
                    }
                    h ^= (@intFromPtr(owner) >> 4) *% 0x9E3779B97F4A7C15;
                    h ^= (@intFromPtr(groot) >> 4) *% 0xBF58476D1CE4E5B9;
                    h ^= h >> 29;
                    return h;
                }
            }.f;
            if (radios) |rarr| for (0..radios_len) |ri| {
                const cand = rarr[ri];
                var slot = hashGroup(cand.name, cand.owner, cand.root) & (gcap - 1);
                while (groups[slot].occupied) {
                    const e = &groups[slot];
                    if (e.owner == cand.owner and e.root == cand.root and c.strcmp(e.name, cand.name) == 0) break;
                    slot = (slot + 1) & (gcap - 1);
                }
                const e = &groups[slot];
                if (!e.occupied) e.* = .{ .name = cand.name, .owner = cand.owner, .root = cand.root, .occupied = true };
                if (cand.tabbable) {
                    if (e.first == null) e.first = cand.node;
                    if (cand.checked) e.checked = cand.node;
                }
            };
            if (entries) |arr| {
                var write: usize = 0;
                for (0..len) |ei| {
                    const entry = arr[ei];
                    var keep = true;
                    if (entry.radio_name) |rname| {
                        {
                            {
                                const owner = entry.radio_owner;
                                const groot = entry.radio_root.?;
                                var slot = hashGroup(rname, owner, groot) & (gcap - 1);
                                while (groups[slot].occupied) {
                                    const e = &groups[slot];
                                    if (e.owner == owner and e.root == groot and c.strcmp(e.name, rname) == 0) {
                                        const chosen = e.checked orelse e.first;
                                        if (chosen != null and chosen.? != entry.node) keep = false;
                                        break;
                                    }
                                    slot = (slot + 1) & (gcap - 1);
                                }
                            }
                        }
                    }
                    if (keep) {
                        arr[write] = entry;
                        write += 1;
                    }
                }
                len = write;
            }
        }
    }
    const arr = entries orelse return abi.OK;
    if (len > 1) {
        const raw_tmp = c.malloc(len * @sizeOf(FocusEntry)) orelse return abi.ERR_OOM;
        defer c.free(raw_tmp);
        const tmp: [*]FocusEntry = @ptrCast(@alignCast(raw_tmp));
        var width: usize = 1;
        while (width < len) : (width *= 2) {
            var base: usize = 0;
            while (base < len) : (base += width * 2) {
                const mid = @min(base + width, len);
                const hi = @min(base + width * 2, len);
                var a = base;
                var b = mid;
                var k = base;
                while (a < mid and b < hi) {
                    const left = arr[a];
                    const right = arr[b];
                    const left_group: c_int = if (left.tabindex > 0) 0 else 1;
                    const right_group: c_int = if (right.tabindex > 0) 0 else 1;
                    var left_first = false;
                    if (left_group < right_group) {
                        left_first = true;
                    } else if (left_group == right_group) {
                        if (left_group == 0 and left.tabindex != right.tabindex) {
                            left_first = left.tabindex < right.tabindex;
                        } else {
                            left_first = left.order < right.order;
                        }
                    }
                    if (left_first) {
                        tmp[k] = left;
                        a += 1;
                    } else {
                        tmp[k] = right;
                        b += 1;
                    }
                    k += 1;
                }
                while (a < mid) : (a += 1) {
                    tmp[k] = arr[a];
                    k += 1;
                }
                while (b < hi) : (b += 1) {
                    tmp[k] = arr[b];
                    k += 1;
                }
                var m = base;
                while (m < hi) : (m += 1) arr[m] = tmp[m];
            }
            if (width > len / 2) break;
        }
    }
    var i: usize = 0;
    if (len > 0) {
        const raw = c.malloc(len * @sizeOf(?*abi.Node)) orelse return abi.ERR_OOM;
        o.items = @ptrCast(@alignCast(raw));
        o.cap = len;
        const items = o.items orelse return abi.ERR_OOM;
        i = 0;
        while (i < len) : (i += 1) items[i] = arr[i].node;
        o.len = len;
    }
    return abi.OK;
}
export fn if_a11y_node_list_free(list: ?*NodeList) callconv(.c) void {
    const l = list orelse return;
    c.free(@ptrCast(l.items));
    l.items = null;
    l.len = 0;
    l.cap = 0;
}
fn treeAppend(tree: *TreeImpl, item: Item) bool {
    if (tree.len >= 1048576) return false;
    if (tree.len + 1 > tree.cap) {
        if (tree.cap > ~@as(usize, 0) / (2 * @sizeOf(Item))) return false;
        const cap: usize = if (tree.cap == 0) 32 else tree.cap * 2;
        const raw = c.realloc(tree.items, cap * @sizeOf(Item)) orelse return false;
        tree.items = @ptrCast(@alignCast(raw));
        tree.cap = cap;
    }
    const arr = tree.items orelse return false;
    arr[tree.len] = item;
    tree.len += 1;
    return true;
}
fn dupeBuf(buf: *abi.Buf) ?[*:0]u8 {
    if (buf.len == 0) return abi.dupeZ("");
    const d = buf.data orelse return abi.dupeZ("");
    return abi.dupeZN(d, buf.len);
}
const BuildFrame = struct { node: *abi.Node, depth: c_int, parent_index: c_int, anc_hidden: bool, anc_rendered: bool, fieldset_disabled: bool, select_disabled: bool, select_native_disabled: bool, aria_disabled: bool, in_sectioning: bool };
fn buildWalk(tree: *TreeImpl, root: *abi.Node, root_depth: c_int, root_parent: c_int, include_generic: bool) bool {
    const idx = indexPush(root);
    defer indexPop(idx);
    return buildWalkInner(tree, root, root_depth, root_parent, include_generic);
}
fn buildWalkInner(tree: *TreeImpl, root: *abi.Node, root_depth: c_int, root_parent: c_int, include_generic: bool) bool {
    var frames: ?[*]BuildFrame = null;
    var flen: usize = 0;
    var fcap: usize = 0;
    defer c.free(@ptrCast(frames));
    var kids_buf: abi.NodeList = .{ .items = null, .len = 0, .cap = 0 };
    defer c.free(@ptrCast(kids_buf.items));
    const pushFrame = struct {
        fn f(frames_ptr: *?[*]BuildFrame, len_ptr: *usize, cap_ptr: *usize, frame: BuildFrame) bool {
            if (len_ptr.* == cap_ptr.*) {
                if (cap_ptr.* > ~@as(usize, 0) / (2 * @sizeOf(BuildFrame))) return false;
                const ncap: usize = if (cap_ptr.* == 0) 64 else cap_ptr.* * 2;
                const raw = c.realloc(@ptrCast(frames_ptr.*), ncap * @sizeOf(BuildFrame)) orelse return false;
                frames_ptr.* = @ptrCast(@alignCast(raw));
                cap_ptr.* = ncap;
            }
            frames_ptr.*.?[len_ptr.*] = frame;
            len_ptr.* += 1;
            return true;
        }
    }.f;
    if (!pushFrame(&frames, &flen, &fcap, .{ .node = root, .depth = root_depth, .parent_index = root_parent, .anc_hidden = hiddenAncestor(root), .anc_rendered = renderedHiddenAncestor(root), .fieldset_disabled = fieldsetDisabledAncestor(root), .select_disabled = selectDisabledAncestor(root), .select_native_disabled = selectNativeDisabledAncestor(root), .aria_disabled = if (root.parent) |par| ariaDisabledEffective(par) else false, .in_sectioning = sectioningAncestor(root) })) return false;
    while (flen > 0) {
        flen -= 1;
        const frame = frames.?[flen];
        const node = frame.node;
        const depth = frame.depth;
        const parent_index = frame.parent_index;
        if (node.type == 3) continue;
        if (node.type == 2) {
            var buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(buf.data);
            if (!appendCollapsedZ(&buf, node.text)) return false;
            trimBuf(&buf);
            if (buf.len == 0) continue;
            const name = dupeBuf(&buf) orelse return false;
            const desc = abi.dupeZ("") orelse {
                c.free(name);
                return false;
            };
            var state: State = undefined;
            computeStateInner(node, &state, frame.anc_hidden, frame.anc_rendered, frame.fieldset_disabled, frame.select_disabled, frame.aria_disabled, (isDisableable(node) and hasAttr(node, "disabled")) or ((tagEq(node, "option") or tagEq(node, "optgroup")) and frame.select_native_disabled) or (isDisableable(node) and frame.fieldset_disabled));
            state.hidden = false;
            if (!treeAppend(tree, Item{ .node = node, .role = ROLE_TEXT, .name = name, .description = desc, .depth = depth, .parent_index = parent_index, .state = state })) {
                c.free(name);
                c.free(desc);
                return false;
            }
            continue;
        }
        if (node.type == 1) {
            if (isNonRenderedTag(node)) continue;
            if (selfHidden(node)) continue;
        }
        const role = roleCtx(node, frame.in_sectioning);
        var my_index = parent_index;
        var child_depth = depth;
        const named_generic = role == ROLE_GENERIC and hasAccessibleNameAttr(node);
        const include_self = role != ROLE_NONE and (include_generic or role != ROLE_GENERIC or named_generic);
        if (include_self) {
            var name_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(name_buf.data);
            var desc_buf = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(desc_buf.data);
            if (if_a11y_compute_name(node, &name_buf) != abi.OK) return false;
            if (computeDescriptionWithName(node, &desc_buf, &name_buf) != abi.OK) return false;
            const name = dupeBuf(&name_buf) orelse return false;
            const desc = dupeBuf(&desc_buf) orelse {
                c.free(name);
                return false;
            };
            var state: State = undefined;
            computeStateInner(node, &state, frame.anc_hidden, frame.anc_rendered, frame.fieldset_disabled, frame.select_disabled, frame.aria_disabled, (isDisableable(node) and hasAttr(node, "disabled")) or ((tagEq(node, "option") or tagEq(node, "optgroup")) and frame.select_native_disabled) or (isDisableable(node) and frame.fieldset_disabled));
            my_index = @intCast(tree.len);
            if (!treeAppend(tree, Item{ .node = node, .role = role, .name = name, .description = desc, .depth = depth, .parent_index = parent_index, .state = state })) {
                c.free(name);
                c.free(desc);
                return false;
            }
            child_depth = depth + 1;
        }
        const child_hidden = frame.anc_hidden or selfHidden(node) or isNonRenderedTag(node);
        const child_rendered = frame.anc_rendered or selfRenderedHidden(node);
        if (!composedChildrenReuse(node, &kids_buf)) return false;
        const kids = kids_buf;
        if (kids.items) |items| {
            var ki = kids.len;
            while (ki > 0) {
                ki -= 1;
                const ch = items[ki];
                if (ch.type == 11) continue;
                if (!pushFrame(&frames, &flen, &fcap, .{ .node = ch, .depth = child_depth, .parent_index = my_index, .anc_hidden = child_hidden, .anc_rendered = child_rendered, .fieldset_disabled = childFieldsetDisabled(node, ch, frame.fieldset_disabled), .select_disabled = childSelectDisabled(node, frame.select_disabled), .select_native_disabled = childSelectNativeDisabled(node, frame.select_native_disabled), .aria_disabled = childAriaDisabled(node, frame.aria_disabled), .in_sectioning = frame.in_sectioning or isSectioningTag(node) })) {
                    return false;
                }
            }
        }
    }
    return true;
}
export fn if_a11y_build_tree(root: ?*abi.Node, include_generic: bool, out: ?*?*TreeImpl) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const r = root orelse return abi.ERR_INVALID;
    const raw = c.calloc(1, @sizeOf(TreeImpl)) orelse return abi.ERR_OOM;
    const tree: *TreeImpl = @ptrCast(@alignCast(raw));
    if (!buildWalk(tree, r, 0, -1, include_generic)) {
        if_a11y_tree_free(tree);
        return abi.ERR_OOM;
    }
    o.* = tree;
    return abi.OK;
}
export fn if_a11y_tree_count(tree: ?*const TreeImpl) callconv(.c) usize {
    const t = tree orelse return 0;
    return t.len;
}
export fn if_a11y_tree_item(tree: ?*const TreeImpl, index: usize) callconv(.c) ?*const Item {
    const t = tree orelse return null;
    if (index >= t.len) return null;
    const arr = t.items orelse return null;
    return &arr[index];
}
export fn if_a11y_tree_free(tree: ?*TreeImpl) callconv(.c) void {
    const t = tree orelse return;
    if (t.items) |arr| {
        var i: usize = 0;
        while (i < t.len) : (i += 1) {
            c.free(arr[i].name);
            c.free(arr[i].description);
        }
        c.free(arr);
    }
    c.free(t);
}

fn a11yEqCi(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (a, b) |x, y| {
        var lx = x;
        var ly = y;
        if (lx >= 'A' and lx <= 'Z') lx += 32;
        if (ly >= 'A' and ly <= 'Z') ly += 32;
        if (lx != ly) return false;
    }
    return true;
}
export fn if_a11y_live_politeness(node: ?*const abi.Node) callconv(.c) c_int {
    const n = node orelse return 0;
    if (attrEqCi(n, "aria-live", "assertive")) return 2;
    if (attrEqCi(n, "aria-live", "polite")) return 1;
    if (attrEqCi(n, "aria-live", "off")) return 0;
    const role = if_a11y_role(n);
    if (role == ROLE_ALERT) return 2;
    if (role == ROLE_STATUS) return 1;
    if (getAttr(n, "role")) |r| {
        const text = abi.sliceZ(r);
        if (a11yEqCi(text, "log") or a11yEqCi(text, "marquee") or a11yEqCi(text, "timer")) return 1;
    }
    return 0;
}
export fn if_a11y_is_live_region(node: ?*const abi.Node) callconv(.c) bool {
    return if_a11y_live_politeness(node) != 0;
}
export fn if_a11y_current_state(node: ?*const abi.Node) callconv(.c) c_int {
    const n = node orelse return 0;
    const value = getAttr(n, "aria-current") orelse return 0;
    const text = abi.sliceZ(value);
    if (a11yEqCi(text, "false")) return 0;
    if (a11yEqCi(text, "page")) return 1;
    if (a11yEqCi(text, "step")) return 2;
    if (a11yEqCi(text, "location")) return 3;
    if (a11yEqCi(text, "date")) return 4;
    if (a11yEqCi(text, "time")) return 5;
    return 6;
}
fn a11yJsonEscape(out: *abi.Buf, text: []const u8) bool {
    if (!bufByte(out, '"')) return false;
    var i: usize = 0;
    while (i < text.len) {
        const ch = text[i];
        if (ch == '"' or ch == '\\') {
            if (!bufByte(out, '\\')) return false;
            if (!bufByte(out, ch)) return false;
            i += 1;
        } else if (ch < 0x20) {
            const hex = "0123456789abcdef";
            if (!bufAppend(out, "\\u00", 4)) return false;
            if (!bufByte(out, hex[ch >> 4])) return false;
            if (!bufByte(out, hex[ch & 15])) return false;
            i += 1;
        } else {
            const run_start = i;
            while (i < text.len and text[i] >= 0x20 and text[i] != '"' and text[i] != '\\') i += 1;
            if (!bufAppend(out, text.ptr + run_start, i - run_start)) return false;
        }
    }
    return bufByte(out, '"');
}
fn a11yNameJson(node: *const abi.Node, out: *abi.Buf) bool {
    var name = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(name.data);
    if (if_a11y_compute_name(node, &name) != abi.OK) return false;
    const text: []const u8 = if (name.data) |d| d[0..name.len] else "";
    return a11yJsonEscape(out, text);
}
const HiddenFrame = struct { node: *const abi.Node, hidden: bool, in_sectioning: bool };
fn pushHiddenFrame(frames: *?[*]HiddenFrame, len: *usize, cap: *usize, frame: HiddenFrame) bool {
    if (len.* == cap.*) {
        if (cap.* > ~@as(usize, 0) / (2 * @sizeOf(HiddenFrame))) return false;
        const ncap: usize = if (cap.* == 0) 64 else cap.* * 2;
        const raw = c.realloc(@ptrCast(frames.*), ncap * @sizeOf(HiddenFrame)) orelse return false;
        frames.* = @ptrCast(@alignCast(raw));
        cap.* = ncap;
    }
    frames.*.?[len.*] = frame;
    len.* += 1;
    return true;
}
fn collectLandmarks(root: *const abi.Node, out: *abi.Buf, first: *bool) bool {
    const idx = indexPush(root);
    defer indexPop(idx);
    return collectLandmarksInner(root, out, first);
}
fn collectLandmarksInner(root: *const abi.Node, out: *abi.Buf, first: *bool) bool {
    var frames: ?[*]HiddenFrame = null;
    var flen: usize = 0;
    var fcap: usize = 0;
    defer c.free(@ptrCast(frames));
    var kids_buf: abi.NodeList = .{ .items = null, .len = 0, .cap = 0 };
    defer c.free(@ptrCast(kids_buf.items));
    if (!pushHiddenFrame(&frames, &flen, &fcap, .{ .node = root, .hidden = if_a11y_is_hidden(root), .in_sectioning = sectioningAncestor(root) })) return false;
    while (flen > 0) {
        if (out.len > 67108864) return false;
        flen -= 1;
        const frame = frames.?[flen];
        const node = frame.node;
        if (node.type == 1 and !frame.hidden) {
            const role = roleCtx(node, frame.in_sectioning);
            const is_landmark = role == ROLE_NAVIGATION or role == ROLE_MAIN or role == ROLE_BANNER or role == ROLE_CONTENTINFO or role == ROLE_COMPLEMENTARY or role == ROLE_REGION or role == ROLE_FORM or role == ROLE_SEARCH;
            if (is_landmark) {
                if (!first.* and !bufByte(out, ',')) return false;
                first.* = false;
                if (!bufAppend(out, "{\"role\":", 8)) return false;
                if (!a11yJsonEscape(out, abi.sliceZ(if_a11y_role_name(role)))) return false;
                if (!bufAppend(out, ",\"name\":", 8)) return false;
                if (!a11yNameJson(node, out)) return false;
                if (!bufByte(out, '}')) return false;
            }
        }
        if (!composedChildrenReuse(node, &kids_buf)) return false;
        const kids = kids_buf;
        if (kids.items) |items| {
            var ki = kids.len;
            while (ki > 0) {
                ki -= 1;
                const ch = items[ki];
                if (ch.type == 11) continue;
                const child_hidden = frame.hidden or selfHidden(ch) or isNonRenderedTag(ch);
                if (!pushHiddenFrame(&frames, &flen, &fcap, .{ .node = ch, .hidden = child_hidden, .in_sectioning = frame.in_sectioning or isSectioningTag(node) })) {
                    return false;
                }
            }
        }
    }
    return true;
}
export fn if_a11y_landmarks_json(root: ?*const abi.Node, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const r = root orelse return abi.ERR_INVALID;
    if (!bufByte(o, '[')) return abi.ERR_OOM;
    var first = true;
    if (!collectLandmarks(r, o, &first)) return abi.ERR_OOM;
    if (!bufByte(o, ']')) return abi.ERR_OOM;
    return abi.OK;
}
fn collectHeadings(root: *const abi.Node, out: *abi.Buf, first: *bool) bool {
    const idx = indexPush(root);
    defer indexPop(idx);
    return collectHeadingsInner(root, out, first);
}
fn collectHeadingsInner(root: *const abi.Node, out: *abi.Buf, first: *bool) bool {
    var frames: ?[*]HiddenFrame = null;
    var flen: usize = 0;
    var fcap: usize = 0;
    defer c.free(@ptrCast(frames));
    var kids_buf: abi.NodeList = .{ .items = null, .len = 0, .cap = 0 };
    defer c.free(@ptrCast(kids_buf.items));
    if (!pushHiddenFrame(&frames, &flen, &fcap, .{ .node = root, .hidden = if_a11y_is_hidden(root), .in_sectioning = sectioningAncestor(root) })) return false;
    while (flen > 0) {
        if (out.len > 67108864) return false;
        flen -= 1;
        const frame = frames.?[flen];
        const node = frame.node;
        if (node.type == 1 and !frame.hidden and roleCtx(node, frame.in_sectioning) == ROLE_HEADING) {
            var level = parseIntAttr(node, "aria-level", 0);
            if (level == 0 and node.tag != null) {
                const t = node.tag orelse "";
                if ((t[0] == 'h' or t[0] == 'H') and t[1] >= '1' and t[1] <= '6' and t[2] == 0) level = t[1] - '0';
            }
            if (level < 0) level = 0;
            if (!first.* and !bufByte(out, ',')) return false;
            first.* = false;
            if (!bufAppend(out, "{\"level\":", 9)) return false;
            if (!bufByte(out, @intCast('0' + @min(level, 9)))) return false;
            if (!bufAppend(out, ",\"name\":", 8)) return false;
            if (!a11yNameJson(node, out)) return false;
            if (!bufByte(out, '}')) return false;
        }
        if (!composedChildrenReuse(node, &kids_buf)) return false;
        const kids = kids_buf;
        if (kids.items) |items| {
            var ki = kids.len;
            while (ki > 0) {
                ki -= 1;
                const ch = items[ki];
                if (ch.type == 11) continue;
                const child_hidden = frame.hidden or selfHidden(ch) or isNonRenderedTag(ch);
                if (!pushHiddenFrame(&frames, &flen, &fcap, .{ .node = ch, .hidden = child_hidden, .in_sectioning = frame.in_sectioning or isSectioningTag(node) })) {
                    return false;
                }
            }
        }
    }
    return true;
}
export fn if_a11y_heading_outline_json(root: ?*const abi.Node, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const r = root orelse return abi.ERR_INVALID;
    if (!bufByte(o, '[')) return abi.ERR_OOM;
    var first = true;
    if (!collectHeadings(r, o, &first)) return abi.ERR_OOM;
    if (!bufByte(o, ']')) return abi.ERR_OOM;
    return abi.OK;
}
const DumpFrame = struct { node: *const abi.Node, depth: usize };
fn dumpWalk(root: *const abi.Node, out: *abi.Buf) bool {
    var frames: ?[*]DumpFrame = null;
    var flen: usize = 0;
    var fcap: usize = 0;
    defer c.free(@ptrCast(frames));
    var kids_buf: abi.NodeList = .{ .items = null, .len = 0, .cap = 0 };
    defer c.free(@ptrCast(kids_buf.items));
    const pushFrame = struct {
        fn f(frames_ptr: *?[*]DumpFrame, len_ptr: *usize, cap_ptr: *usize, frame: DumpFrame) bool {
            if (len_ptr.* == cap_ptr.*) {
                if (cap_ptr.* > ~@as(usize, 0) / (2 * @sizeOf(DumpFrame))) return false;
                const ncap: usize = if (cap_ptr.* == 0) 64 else cap_ptr.* * 2;
                const raw = c.realloc(@ptrCast(frames_ptr.*), ncap * @sizeOf(DumpFrame)) orelse return false;
                frames_ptr.* = @ptrCast(@alignCast(raw));
                cap_ptr.* = ncap;
            }
            frames_ptr.*.?[len_ptr.*] = frame;
            len_ptr.* += 1;
            return true;
        }
    }.f;
    if (!pushFrame(&frames, &flen, &fcap, .{ .node = root, .depth = 0 })) return false;
    while (flen > 0) {
        if (out.len > 67108864) return false;
        flen -= 1;
        const frame = frames.?[flen];
        const node = frame.node;
        if (node.type == 1) {
            var i: usize = 0;
            const indent_depth = @min(frame.depth, 256);
            while (i < indent_depth) : (i += 1) {
                if (!bufAppend(out, "  ", 2)) return false;
            }
            const role = if_a11y_role(node);
            const role_name = abi.sliceZ(if_a11y_role_name(role));
            if (!bufAppend(out, role_name.ptr, role_name.len)) return false;
            var name = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(name.data);
            if (if_a11y_compute_name(node, &name) != abi.OK) return false;
            if (name.len > 0) {
                if (!bufAppend(out, " \"", 2)) return false;
                const data = name.data orelse return false;
                if (!bufAppend(out, data, name.len)) return false;
                if (!bufByte(out, '"')) return false;
            }
            var state: State = undefined;
            if_a11y_compute_state(node, &state);
            if (state.disabled and !bufAppend(out, " [disabled]", 11)) return false;
            if (state.checked == 1 and !bufAppend(out, " [checked]", 10)) return false;
            if (state.expanded == 1 and !bufAppend(out, " [expanded]", 11)) return false;
            if (state.expanded == 0 and !bufAppend(out, " [collapsed]", 12)) return false;
            if (!bufByte(out, '\n')) return false;
        }
        if (node.type == 11 and node != root) continue;
        if (!composedChildrenReuse(node, &kids_buf)) return false;
        const kids = kids_buf;
        if (kids.items) |items| {
            var ki = kids.len;
            while (ki > 0) {
                ki -= 1;
                if (items[ki].type == 11) continue;
                if (!pushFrame(&frames, &flen, &fcap, .{ .node = items[ki], .depth = frame.depth + 1 })) {
                    return false;
                }
            }
        }
    }
    return true;
}
export fn if_a11y_dump_tree(root: ?*const abi.Node, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const r = root orelse return abi.ERR_INVALID;
    const idx = indexPush(r);
    defer indexPop(idx);
    if (!dumpWalk(r, o)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_a11y_cell_headers_json(cell: ?*const abi.Node, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const n = cell orelse return abi.ERR_INVALID;
    const a11y_idx = if (getAttr(n, "headers") != null) indexPush(n) else null;
    defer indexPop(a11y_idx);
    if (!bufByte(o, '[')) return abi.ERR_OOM;
    var first = true;
    if (getAttr(n, "headers")) |headers| {
        const root = rootOf(n);
        var pos: usize = 0;
        const text = abi.sliceZ(headers);
        while (pos < text.len) {
            while (pos < text.len and isWs(text[pos])) pos += 1;
            const start = pos;
            while (pos < text.len and !isWs(text[pos])) pos += 1;
            if (pos > start) {
                if (findById(root, text[start..pos].ptr, pos - start)) |header| {
                    if (!first and !bufByte(o, ',')) return abi.ERR_OOM;
                    first = false;
                    if (!a11yNameJson(header, o)) return abi.ERR_OOM;
                }
            }
        }
        if (!bufByte(o, ']')) return abi.ERR_OOM;
        return abi.OK;
    }
    var column: usize = 0;
    var sibling = n.prev_sibling;
    while (sibling) |s| {
        if (s.type == 1) column += 1;
        sibling = s.prev_sibling;
    }
    var ancestor = n.parent;
    var table: ?*const abi.Node = null;
    while (ancestor) |a| {
        if (tagEq(a, "table")) {
            table = a;
            break;
        }
        ancestor = a.parent;
    }
    if (table) |t| {
        var row = t.first_child;
        while (row) |r| {
            if (r.type == 1) {
                var idx: usize = 0;
                var cnode = r.first_child;
                while (cnode) |cn| {
                    if (cn.type == 1) {
                        if (idx == column and tagEq(cn, "th")) {
                            if (!first and !bufByte(o, ',')) return abi.ERR_OOM;
                            first = false;
                            if (!a11yNameJson(cn, o)) return abi.ERR_OOM;
                        }
                        idx += 1;
                    }
                    cnode = cn.next_sibling;
                }
            }
            var inner = r.first_child;
            while (inner) |section_row| {
                if (section_row.type == 1 and tagEq(section_row, "tr")) {
                    var idx: usize = 0;
                    var cnode = section_row.first_child;
                    while (cnode) |cn| {
                        if (cn.type == 1) {
                            if (idx == column and tagEq(cn, "th")) {
                                if (!first and !bufByte(o, ',')) return abi.ERR_OOM;
                                first = false;
                                if (!a11yNameJson(cn, o)) return abi.ERR_OOM;
                            }
                            idx += 1;
                        }
                        cnode = cn.next_sibling;
                    }
                }
                inner = section_row.next_sibling;
            }
            row = r.next_sibling;
        }
    }
    if (n.parent) |row| {
        var cnode = row.first_child;
        while (cnode) |cn| {
            if (cn.type == 1 and tagEq(cn, "th") and cn != n) {
                if (!first and !bufByte(o, ',')) return abi.ERR_OOM;
                first = false;
                if (!a11yNameJson(cn, o)) return abi.ERR_OOM;
            }
            cnode = cn.next_sibling;
        }
    }
    if (!bufByte(o, ']')) return abi.ERR_OOM;
    return abi.OK;
}
