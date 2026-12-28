const abi = @import("abi.zig");
const c = abi.c;
const data = @import("psl_data.zig");
const i18n_extra = @import("i18n_extra.zig");
extern fn if_buf_append(b: *abi.Buf, data_ptr: ?*const anyopaque, n: usize) c_int;
extern fn if_idna_label_to_ascii(utf8: ?[*]const u8, len: usize, out: ?*abi.Buf) callconv(.c) c_int;

fn lineCount(blob: []const u8) usize {
    @setEvalBranchQuota(1000000);
    var n: usize = 0;
    var start: usize = 0;
    for (blob, 0..) |ch, i| {
        if (ch == '\n') {
            if (i > start) n += 1;
            start = i + 1;
        }
    }
    if (blob.len > start) n += 1;
    return n;
}
fn buildIndex(comptime blob: []const u8) [lineCount(blob)]u32 {
    @setEvalBranchQuota(1000000);
    var index: [lineCount(blob)]u32 = undefined;
    var n: usize = 0;
    var start: usize = 0;
    for (blob, 0..) |ch, i| {
        if (ch == '\n') {
            if (i > start and n < index.len) {
                index[n] = @intCast(start);
                n += 1;
            }
            start = i + 1;
        }
    }
    if (blob.len > start and n < index.len) {
        index[n] = @intCast(start);
        n += 1;
    }
    return index;
}
const icann_index = buildIndex(data.icann_rules);
const private_index = buildIndex(data.private_rules);
fn maxRuleStats(comptime blob: []const u8) struct { len: usize, labels: usize } {
    @setEvalBranchQuota(1000000);
    var max_len: usize = 0;
    var max_labels: usize = 0;
    var cur_len: usize = 0;
    var cur_labels: usize = 1;
    for (blob) |ch| {
        if (ch == '\n') {
            if (cur_len > 0) {
                if (cur_len > max_len) max_len = cur_len;
                if (cur_labels > max_labels) max_labels = cur_labels;
            }
            cur_len = 0;
            cur_labels = 1;
        } else {
            cur_len += 1;
            if (ch == '.') cur_labels += 1;
        }
    }
    if (cur_len > 0) {
        if (cur_len > max_len) max_len = cur_len;
        if (cur_labels > max_labels) max_labels = cur_labels;
    }
    return .{ .len = max_len, .labels = max_labels };
}
const icann_max = maxRuleStats(data.icann_rules);
const private_max = maxRuleStats(data.private_rules);

fn lowerByte(ch: u8) u8 {
    return if (ch >= 'A' and ch <= 'Z') ch + 32 else ch;
}
fn compareRule(blob: []const u8, start: usize, rule: []const u8) i32 {
    var i: usize = 0;
    while (true) {
        const blob_ch: u8 = if (start + i < blob.len) blob[start + i] else '\n';
        if (i >= rule.len) {
            if (blob_ch == '\n') return 0;
            return -1;
        }
        if (blob_ch == '\n') return 1;
        const a = rule[i];
        const b = blob_ch;
        if (a != b) return if (a < b) -1 else 1;
        i += 1;
    }
}
fn containsRule(blob: []const u8, index: []const u32, rule: []const u8) bool {
    var lo: usize = 0;
    var hi: usize = index.len;
    while (lo < hi) {
        const mid = (lo + hi) / 2;
        const cmp = compareRule(blob, index[mid], rule);
        if (cmp == 0) return true;
        if (cmp < 0) hi = mid else lo = mid + 1;
    }
    return false;
}
fn ruleExists(rule: []const u8, include_private: bool) bool {
    if (containsRule(data.icann_rules, &icann_index, rule)) return true;
    if (include_private and containsRule(data.private_rules, &private_index, rule)) return true;
    return false;
}
fn sepLen(host: []const u8, i: usize) usize {
    if (host[i] == '.') return 1;
    if (i + 2 < host.len and host[i] == 0xE3 and host[i + 1] == 0x80 and host[i + 2] == 0x82) return 3;
    if (i + 2 < host.len and host[i] == 0xEF and host[i + 1] == 0xBC and host[i + 2] == 0x8E) return 3;
    if (i + 2 < host.len and host[i] == 0xEF and host[i + 1] == 0xBD and host[i + 2] == 0xA1) return 3;
    return 0;
}
fn normalizeHost(host_in: []const u8) ?[]const u8 {
    var host = host_in;
    if (host.len > 0 and host[host.len - 1] == '.') {
        host = host[0 .. host.len - 1];
    } else if (host.len >= 3) {
        const trail = sepLen(host, host.len - 3);
        if (trail == 3) host = host[0 .. host.len - 3];
    }
    if (host.len == 0 or host.len > 16384) return null;
    var label_len: usize = 0;
    var label_count: usize = 1;
    var label_ascii = true;
    var host_ascii = true;
    var i: usize = 0;
    while (i < host.len) {
        const ch = host[i];
        if (ch <= ' ' or ch == 0x7F or ch == '/' or ch == '\\' or ch == '?' or ch == '#' or ch == '@' or ch == ':' or ch == '[' or ch == ']' or ch == '*' or ch == '!' or ch == '<' or ch == '>' or ch == '^' or ch == '|' or ch == '"' or ch == '`' or ch == '{' or ch == '}') return null;
        const sep = sepLen(host, i);
        if (sep > 0) {
            if (label_len == 0) return null;
            if (label_ascii and label_len > 63) return null;
            label_count += 1;
            if (label_count > 256) return null;
            label_len = 0;
            label_ascii = true;
            i += sep;
        } else {
            if (ch >= 0x80) {
                label_ascii = false;
                host_ascii = false;
            }
            label_len += 1;
            if (label_len > 1024) return null;
            i += 1;
        }
    }
    if (label_len == 0) return null;
    if (label_ascii and label_len > 63) return null;
    if (host_ascii and host.len > 253) return null;
    return host;
}
fn normalizeCookieDomain(domain_in: []const u8) ?[]const u8 {
    var domain = domain_in;
    if (domain.len > 0 and domain[0] == '.') domain = domain[1..];
    return normalizeHost(domain);
}
const Canon = struct {
    buf: [2048]u8 = undefined,
    len: usize = 0,
    starts: [256]usize = undefined,
    orig_starts: [256]usize = undefined,
    label_count: usize = 0,
    fn slice(self: *const Canon) []const u8 {
        return self.buf[0..self.len];
    }
};
fn canonAppend(canon: *Canon, bytes: []const u8) bool {
    if (canon.len + bytes.len > canon.buf.len) return false;
    @memcpy(canon.buf[canon.len .. canon.len + bytes.len], bytes);
    canon.len += bytes.len;
    return true;
}
fn validateNonAsciiLabels(host: []const u8) bool {
    if (host.len > 16384) return false;
    var label_start: usize = 0;
    var label_count: usize = 0;
    var i: usize = 0;
    while (i <= host.len) {
        const sep = if (i < host.len) sepLen(host, i) else 0;
        if (i < host.len and sep == 0) {
            i += 1;
            continue;
        }
        const label = host[label_start..i];
        label_count += 1;
        if (label_count > 256) return false;
        var all_ascii = true;
        for (label) |ch| {
            if (ch >= 0x80) all_ascii = false;
        }
        if (!all_ascii) {
            if (label.len > 1024) return false;
            var out = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(out.data);
            if (if_idna_label_to_ascii(label.ptr, label.len, &out) != abi.OK or out.len == 0 or out.len > 63) return false;
        }
        if (i >= host.len) break;
        i += sep;
        label_start = i;
    }
    return true;
}
fn maxRuleLabels(include_private: bool) usize {
    return if (include_private) @max(icann_max.labels, private_max.labels) else icann_max.labels;
}
fn canonicalizeTail(host: []const u8, canon: *Canon, keep_in: usize, base_out: *usize) bool {
    const keep = @min(keep_in, canon.starts.len);
    var starts_ring: [256]usize = undefined;
    var total_labels: usize = 1;
    starts_ring[0] = 0;
    var scan: usize = 0;
    while (scan < host.len) {
        const sep = sepLen(host, scan);
        if (sep > 0) {
            starts_ring[total_labels % starts_ring.len] = scan + sep;
            total_labels += 1;
            scan += sep;
        } else {
            scan += 1;
        }
    }
    var base: usize = 0;
    if (total_labels > keep) {
        base = starts_ring[(total_labels - keep) % starts_ring.len];
    }
    base_out.* = base;
    return canonicalize(host[base..], canon);
}
fn canonicalize(host: []const u8, canon: *Canon) bool {
    canon.len = 0;
    canon.label_count = 0;
    var label_start: usize = 0;
    var i: usize = 0;
    while (i <= host.len) {
        const sep = if (i < host.len) sepLen(host, i) else 0;
        if (i < host.len and sep == 0) {
            i += 1;
            continue;
        }
        if (canon.label_count >= canon.starts.len) return false;
        const label = host[label_start..i];
        if (canon.label_count > 0 and !canonAppend(canon, ".")) return false;
        canon.starts[canon.label_count] = canon.len;
        canon.orig_starts[canon.label_count] = label_start;
        canon.label_count += 1;
        var all_ascii = true;
        for (label) |ch| {
            if (ch >= 0x80) all_ascii = false;
        }
        if (all_ascii) {
            if (canon.len + label.len > canon.buf.len) return false;
            for (label) |ch| {
                canon.buf[canon.len] = lowerByte(ch);
                canon.len += 1;
            }
        } else {
            if (label.len > 1024) return false;
            var out = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(out.data);
            const rc = if_idna_label_to_ascii(label.ptr, label.len, &out);
            if (rc == abi.OK and out.len > 0 and out.len <= 63) {
                const converted: [*]const u8 = out.data orelse return false;
                if (!canonAppend(canon, converted[0..out.len])) return false;
            } else {
                return false;
            }
        }
        if (i >= host.len) break;
        i += sep;
        label_start = i;
    }
    return canon.label_count > 0;
}
fn suffixLabelIndex(canon: *const Canon, include_private: bool) usize {
    const host = canon.slice();
    var best: ?usize = null;
    var best_labels: usize = 0;
    var exception: ?usize = null;
    var exception_labels: usize = 0;
    var buf: [@max(icann_max.len, private_max.len) + 2]u8 = undefined;
    const max_rule_len = if (include_private) @max(icann_max.len, private_max.len) else icann_max.len;
    const max_rule_labels = if (include_private) @max(icann_max.labels, private_max.labels) else icann_max.labels;
    var li: usize = 0;
    while (li < canon.label_count) : (li += 1) {
        const candidate = host[canon.starts[li]..];
        const labels = canon.label_count - li;
        if (labels > max_rule_labels) continue;
        if (candidate.len + 1 <= max_rule_len) {
            buf[0] = '!';
            @memcpy(buf[1 .. 1 + candidate.len], candidate);
            if (ruleExists(buf[0 .. 1 + candidate.len], include_private) and labels > exception_labels) {
                exception_labels = labels;
                exception = li + 1;
            }
        }
        if (candidate.len <= max_rule_len and ruleExists(candidate, include_private) and labels > best_labels) {
            best_labels = labels;
            best = li;
        }
        if (li + 1 < canon.label_count) {
            const rest = host[canon.starts[li + 1]..];
            if (rest.len + 2 <= max_rule_len) {
                buf[0] = '*';
                buf[1] = '.';
                @memcpy(buf[2 .. 2 + rest.len], rest);
                if (ruleExists(buf[0 .. 2 + rest.len], include_private) and labels > best_labels) {
                    best_labels = labels;
                    best = li;
                }
            }
        }
    }
    if (exception) |idx| return idx;
    if (best) |idx| return idx;
    return canon.label_count - 1;
}
pub fn publicSuffixStart(host_in: []const u8, include_private: bool) usize {
    if (isIpHost(host_in)) return 0;
    const host = normalizeHost(host_in) orelse return 0;
    if (isCanonicalIpv4Host(host)) return 0;
    const offset = @intFromPtr(host.ptr) - @intFromPtr(host_in.ptr);
    var canon = Canon{};
    var base: usize = 0;
    if (!canonicalizeTail(host, &canon, maxRuleLabels(include_private) + 2, &base)) {
        return if (validateNonAsciiLabels(host)) offset + host.len else host_in.len;
    }
    if (base > 0 and !validateNonAsciiLabels(host[0..base])) return host_in.len;
    const idx = suffixLabelIndex(&canon, include_private);
    if (idx >= canon.label_count) return offset + host.len;
    return offset + base + canon.orig_starts[idx];
}
pub fn isPublicSuffix(host_in: []const u8, include_private: bool) bool {
    if (isIpHost(host_in)) return false;
    const host = normalizeHost(host_in) orelse return false;
    if (isIpHost(host) or isCanonicalIpv4Host(host)) return false;
    var canon = Canon{};
    var base: usize = 0;
    if (!canonicalizeTail(host, &canon, maxRuleLabels(include_private) + 1, &base)) return false;
    if (base > 0) return false;
    return suffixLabelIndex(&canon, include_private) == 0;
}
fn ipv4PartValue(text: []const u8) ?u64 {
    if (text.len == 0) return null;
    var radix: u64 = 10;
    var digits = text;
    if (text.len >= 2 and text[0] == '0' and (text[1] == 'x' or text[1] == 'X')) {
        radix = 16;
        digits = text[2..];
        if (digits.len == 0) return 0;
    } else if (text.len >= 2 and text[0] == '0') {
        radix = 8;
        digits = text[1..];
        if (digits.len == 0) return 0;
    }
    var v: u64 = 0;
    for (digits) |ch| {
        const d: u64 = if (ch >= '0' and ch <= '9') ch - '0' else if (ch >= 'a' and ch <= 'f') ch - 'a' + 10 else if (ch >= 'A' and ch <= 'F') ch - 'A' + 10 else return null;
        if (d >= radix) return null;
        v = v * radix + d;
        if (v > 0xffffffff) return null;
    }
    return v;
}
fn ipv4Value(host: []const u8) ?u32 {
    var vals: [4]u64 = .{ 0, 0, 0, 0 };
    var n: usize = 0;
    var i: usize = 0;
    while (true) {
        var j = i;
        while (j < host.len and host[j] != '.') j += 1;
        const part = host[i..j];
        if (part.len == 0) {
            if (j != host.len) return null;
            if (n == 0) return null;
        } else {
            if (n >= 4) return null;
            vals[n] = ipv4PartValue(part) orelse return null;
            n += 1;
        }
        if (j >= host.len) break;
        i = j + 1;
        if (i > host.len) break;
    }
    if (n == 0) return null;
    return ipv4FromParts(vals, n);
}
fn ipv4FromParts(vals: [4]u64, n: usize) ?u32 {
    if (n == 0 or n > 4) return null;
    for (0..n - 1) |k| {
        if (vals[k] > 255) return null;
    }
    const last_max: u64 = @as(u64, 1) << @intCast(8 * (5 - n));
    if (vals[n - 1] >= last_max) return null;
    var addr: u32 = @intCast(vals[n - 1]);
    for (0..n - 1) |k| {
        addr += @as(u32, @intCast(vals[k])) << @intCast(24 - 8 * k);
    }
    return addr;
}
fn canonicalIpv4Value(host: []const u8) ?u32 {
    if (host.len > 8192) return null;
    var labels: usize = 1;
    var scan: usize = 0;
    while (scan < host.len) {
        const sep = sepLen(host, scan);
        if (sep > 0) {
            labels += 1;
            if (labels > 4) return null;
            scan += sep;
        } else {
            scan += 1;
        }
    }
    var vals: [4]u64 = .{ 0, 0, 0, 0 };
    var n: usize = 0;
    var label_start: usize = 0;
    var i: usize = 0;
    while (i <= host.len) {
        const sep = if (i < host.len) sepLen(host, i) else 0;
        if (i < host.len and sep == 0) {
            i += 1;
            continue;
        }
        const label = host[label_start..i];
        if (label.len == 0 or n >= 4) return null;
        var all_ascii = true;
        for (label) |ch| {
            if (ch >= 0x80) all_ascii = false;
        }
        if (all_ascii) {
            vals[n] = ipv4PartValue(label) orelse return null;
        } else {
            if (label.len > 1024) return null;
            var out = abi.Buf{ .data = null, .len = 0, .cap = 0 };
            defer c.free(out.data);
            if (if_idna_label_to_ascii(label.ptr, label.len, &out) != abi.OK or out.len == 0 or out.len > 63) return null;
            const converted: [*]const u8 = out.data orelse return null;
            vals[n] = ipv4PartValue(converted[0..out.len]) orelse return null;
        }
        n += 1;
        if (i >= host.len) break;
        i += sep;
        label_start = i;
    }
    return ipv4FromParts(vals, n);
}
fn isCanonicalIpv4Host(host: []const u8) bool {
    return canonicalIpv4Value(host) != null;
}
fn isIpv4Host(host: []const u8) bool {
    if (host.len > 1024) return false;
    return ipv4Value(host) != null;
}
fn isIpv4Tail(host: []const u8) bool {
    var parts: usize = 0;
    var value: u32 = 0;
    var digits: usize = 0;
    for (host) |ch| {
        if (ch == '.') {
            if (digits == 0 or digits > 3 or value > 255) return false;
            parts += 1;
            value = 0;
            digits = 0;
        } else if (ch >= '0' and ch <= '9') {
            digits += 1;
            if (digits > 3) return false;
            value = value * 10 + (ch - '0');
        } else {
            return false;
        }
    }
    if (digits == 0 or value > 255) return false;
    return parts == 3;
}
fn isHexDigit(ch: u8) bool {
    return (ch >= '0' and ch <= '9') or (ch >= 'a' and ch <= 'f') or (ch >= 'A' and ch <= 'F');
}
fn hexVal(ch: u8) u8 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    return ch - 'A' + 10;
}
fn zoneOk(zone_in: []const u8) bool {
    var zone = zone_in;
    if (zone.len == 2 and zone[0] == '2' and zone[1] == '5') return false;
    if (zone.len > 2 and zone[0] == '2' and zone[1] == '5') zone = zone[2..];
    if (zone.len == 0 or zone.len > 255) return false;
    var i: usize = 0;
    while (i < zone.len) {
        const ch = zone[i];
        if (ch == '%') {
            if (i + 2 >= zone.len or !isHexDigit(zone[i + 1]) or !isHexDigit(zone[i + 2])) return false;
            const decoded = (hexVal(zone[i + 1]) << 4) | hexVal(zone[i + 2]);
            if (decoded < 0x21 or decoded == 0x7F) return false;
            if (decoded == '/' or decoded == '\\' or decoded == '[' or decoded == ']' or decoded == ':' or decoded == '@' or decoded == '?' or decoded == '#' or decoded == '%') return false;
            i += 3;
            continue;
        }
        const ok = (ch >= '0' and ch <= '9') or (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or ch == '.' or ch == '_' or ch == '~' or ch == '-';
        if (!ok) return false;
        i += 1;
    }
    return true;
}
fn isIpv6Host(host_in: []const u8) bool {
    if (host_in.len > 1024) return false;
    var host = host_in;
    if (host.len >= 2 and host[0] == '[' and host[host.len - 1] == ']') host = host[1 .. host.len - 1];
    if (host.len == 0) return false;
    for (host, 0..) |ch, zi| {
        if (ch == '%') {
            if (!zoneOk(host[zi + 1 ..])) return false;
            host = host[0..zi];
            break;
        }
    }
    if (host.len == 0) return false;
    var groups: usize = 0;
    var double_colon = false;
    var i: usize = 0;
    if (host[0] == ':') {
        if (host.len < 2 or host[1] != ':') return false;
        double_colon = true;
        i = 2;
        if (i == host.len) return true;
    }
    while (i < host.len) {
        const start = i;
        var digits: usize = 0;
        var ipv4_tail = false;
        while (i < host.len and host[i] != ':') : (i += 1) {
            const ch = host[i];
            if (ch == '.') {
                if (!isIpv4Tail(host[start..])) return false;
                groups += 2;
                ipv4_tail = true;
                i = host.len;
                break;
            }
            const digit: u32 = if (ch >= '0' and ch <= '9')
                ch - '0'
            else if (ch >= 'a' and ch <= 'f')
                ch - 'a' + 10
            else if (ch >= 'A' and ch <= 'F')
                ch - 'A' + 10
            else
                return false;
            digits += 1;
            if (digits > 4) return false;
            _ = digit;
        }
        if (ipv4_tail) break;
        if (digits == 0) return false;
        groups += 1;
        if (groups > 8) return false;
        if (i >= host.len) break;
        if (i + 1 < host.len and host[i + 1] == ':') {
            if (double_colon) return false;
            double_colon = true;
            i += 2;
            if (i == host.len) break;
            continue;
        }
        i += 1;
        if (i >= host.len) return false;
    }
    if (double_colon) return groups < 8;
    return groups == 8;
}
fn isIpHost(host: []const u8) bool {
    return isIpv4Host(host) or isIpv6Host(host);
}
fn ciEqSlice(a: []const u8, b: []const u8) bool {
    if (a.len != b.len) return false;
    for (0..a.len) |i| {
        if (lowerByte(a[i]) != lowerByte(b[i])) return false;
    }
    return true;
}
fn ipSlice(host_in: []const u8) []const u8 {
    var host = host_in;
    if (host.len >= 2 and host[0] == '[' and host[host.len - 1] == ']') host = host[1 .. host.len - 1];
    return host;
}
fn ipv6Groups(host_in: []const u8, out: *[8]u16, zone_out: *[]const u8) bool {
    var host = ipSlice(host_in);
    zone_out.* = "";
    for (host, 0..) |ch, zi| {
        if (ch == '%') {
            if (!zoneOk(host[zi + 1 ..])) return false;
            zone_out.* = host[zi + 1 ..];
            host = host[0..zi];
            break;
        }
    }
    if (!isIpv6Host(host)) return false;
    out.* = @splat(0);
    var head: [8]u16 = @splat(0);
    var head_len: usize = 0;
    var tail: [8]u16 = @splat(0);
    var tail_len: usize = 0;
    var in_tail = false;
    var i: usize = 0;
    if (host.len >= 2 and host[0] == ':' and host[1] == ':') {
        in_tail = true;
        i = 2;
    }
    while (i < host.len) {
        const start = i;
        while (i < host.len and host[i] != ':') i += 1;
        const part = host[start..i];
        if (part.len == 0) return false;
        var has_dot = false;
        for (part) |ch| if (ch == '.') {
            has_dot = true;
        };
        if (has_dot) {
            var vals: [4]u16 = @splat(0);
            var vi: usize = 0;
            var cur: u16 = 0;
            for (part) |ch| {
                if (ch == '.') {
                    if (vi >= 4) return false;
                    vals[vi] = cur;
                    vi += 1;
                    cur = 0;
                } else {
                    cur = cur * 10 + (ch - '0');
                }
            }
            if (vi != 3) return false;
            vals[3] = cur;
            const g1: u16 = (vals[0] << 8) | vals[1];
            const g2: u16 = (vals[2] << 8) | vals[3];
            if (in_tail) {
                tail[tail_len] = g1;
                tail[tail_len + 1] = g2;
                tail_len += 2;
            } else {
                head[head_len] = g1;
                head[head_len + 1] = g2;
                head_len += 2;
            }
        } else {
            var v: u16 = 0;
            for (part) |ch| {
                const d: u16 = if (ch >= '0' and ch <= '9') ch - '0' else if (ch >= 'a' and ch <= 'f') ch - 'a' + 10 else ch - 'A' + 10;
                v = (v << 4) | d;
            }
            if (in_tail) {
                tail[tail_len] = v;
                tail_len += 1;
            } else {
                head[head_len] = v;
                head_len += 1;
            }
        }
        if (i >= host.len) break;
        if (i + 1 < host.len and host[i + 1] == ':') {
            in_tail = true;
            i += 2;
            if (i >= host.len) break;
        } else {
            i += 1;
        }
    }
    if (head_len + tail_len > 8) return false;
    for (0..head_len) |gi| out[gi] = head[gi];
    for (0..tail_len) |gi| out[8 - tail_len + gi] = tail[gi];
    return true;
}
fn zoneByteAt(zone: []const u8, pos: *usize) ?u8 {
    if (pos.* >= zone.len) return null;
    if (zone[pos.*] == '%' and pos.* + 2 < zone.len and isHexDigit(zone[pos.* + 1]) and isHexDigit(zone[pos.* + 2])) {
        const decoded = (hexVal(zone[pos.* + 1]) << 4) | hexVal(zone[pos.* + 2]);
        pos.* += 3;
        return decoded;
    }
    const ch = zone[pos.*];
    pos.* += 1;
    return ch;
}
fn zoneEq(a: []const u8, b: []const u8) bool {
    var pa: usize = 0;
    var pb: usize = 0;
    while (true) {
        const ca = zoneByteAt(a, &pa);
        const cb = zoneByteAt(b, &pb);
        if (ca == null or cb == null) return ca == null and cb == null;
        if (lowerByte(ca.?) != lowerByte(cb.?)) return false;
    }
}
fn ipEqHost(host_in: []const u8) []const u8 {
    var host = ipSlice(host_in);
    if (host.len > 0 and host[0] == '.') host = host[1..];
    if (host.len > 0 and host[host.len - 1] == '.') {
        host = host[0 .. host.len - 1];
    } else if (host.len >= 3 and sepLen(host, host.len - 3) == 3) {
        host = host[0 .. host.len - 3];
    }
    return host;
}
fn ipEq(a: []const u8, b: []const u8) bool {
    var ga: [8]u16 = undefined;
    var gb: [8]u16 = undefined;
    var za: []const u8 = "";
    var zb: []const u8 = "";
    const a6 = ipv6Groups(a, &ga, &za);
    const b6 = ipv6Groups(b, &gb, &zb);
    if (a6 or b6) {
        if (!a6 or !b6) return false;
        for (0..8) |gi| if (ga[gi] != gb[gi]) return false;
        const zsa = if (za.len > 2 and za[0] == '2' and za[1] == '5') za[2..] else za;
        const zsb = if (zb.len > 2 and zb[0] == '2' and zb[1] == '5') zb[2..] else zb;
        return zoneEq(zsa, zsb);
    }
    const va = canonicalIpv4Value(ipEqHost(a));
    const vb = canonicalIpv4Value(ipEqHost(b));
    if (va != null or vb != null) return va != null and vb != null and va.? == vb.?;
    return ciEqSlice(ipSlice(a), ipSlice(b));
}
fn canonicalLabel(label: []const u8, buf: *[64]u8) ?[]const u8 {
    var all_ascii = true;
    for (label) |ch| if (ch >= 0x80) {
        all_ascii = false;
    };
    if (all_ascii) {
        if (label.len == 0 or label.len > 63) return null;
        for (label, 0..) |ch, i| buf[i] = lowerByte(ch);
        return buf[0..label.len];
    }
    if (label.len > 1024) return null;
    var out = abi.Buf{ .data = null, .len = 0, .cap = 0 };
    defer c.free(out.data);
    if (if_idna_label_to_ascii(label.ptr, label.len, &out) != abi.OK or out.len == 0 or out.len > 63) return null;
    const converted: [*]const u8 = out.data orelse return null;
    @memcpy(buf[0..out.len], converted[0..out.len]);
    return buf[0..out.len];
}
const LabelBefore = struct { start: usize, prev_end: ?usize };
fn labelBefore(host: []const u8, end: usize) LabelBefore {
    var i = end;
    while (i > 0) {
        if (host[i - 1] == '.') return .{ .start = i, .prev_end = i - 1 };
        if (i >= 3 and sepLen(host, i - 3) == 3) return .{ .start = i, .prev_end = i - 3 };
        i -= 1;
    }
    return .{ .start = 0, .prev_end = null };
}
fn hostEndsWithDomain(host: []const u8, domain: []const u8, allow_equal: bool) bool {
    var h_end: ?usize = host.len;
    var d_end: ?usize = domain.len;
    while (d_end) |de| {
        const he = h_end orelse return false;
        const dl = labelBefore(domain, de);
        const hl = labelBefore(host, he);
        var dbuf: [64]u8 = undefined;
        var hbuf: [64]u8 = undefined;
        const dc = canonicalLabel(domain[dl.start..de], &dbuf) orelse return false;
        const hc = canonicalLabel(host[hl.start..he], &hbuf) orelse return false;
        if (!ciEqSlice(hc, dc)) return false;
        h_end = hl.prev_end;
        d_end = dl.prev_end;
    }
    if (h_end) |he| return validateNonAsciiLabels(host[0..he]);
    return allow_equal;
}
fn registrableSlice(host_in: []const u8, include_private: bool) ?[]const u8 {
    if (isIpHost(host_in)) return ipSlice(host_in);
    const host = normalizeHost(host_in) orelse return null;
    if (isIpHost(host) or isCanonicalIpv4Host(host)) return host;
    var canon = Canon{};
    var base: usize = 0;
    if (!canonicalizeTail(host, &canon, maxRuleLabels(include_private) + 2, &base)) return null;
    if (base > 0 and !validateNonAsciiLabels(host[0..base])) return null;
    const idx = suffixLabelIndex(&canon, include_private);
    if (idx == 0 or idx >= canon.label_count) return null;
    return host[base + canon.orig_starts[idx - 1]..];
}
fn appendBuf(out: *abi.Buf, s: []const u8) bool {
    if (s.len == 0) return true;
    return if_buf_append(out, s.ptr, s.len) == abi.OK;
}
export fn if_public_suffix(host_in: ?[*:0]const u8, include_private: bool, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const host_ptr = host_in orelse return abi.ERR_INVALID;
    const raw = abi.sliceZ(host_ptr);
    if (isIpHost(raw)) {
        if (!appendBuf(o, ipSlice(raw))) return abi.ERR_OOM;
        return abi.OK;
    }
    const host = normalizeHost(raw) orelse return abi.ERR_INVALID;
    if (isIpHost(host) or isCanonicalIpv4Host(host)) {
        if (!appendBuf(o, host)) return abi.ERR_OOM;
        return abi.OK;
    }
    var canon = Canon{};
    var base: usize = 0;
    if (!canonicalizeTail(host, &canon, maxRuleLabels(include_private) + 2, &base)) {
        return if (validateNonAsciiLabels(host)) abi.ERR_NOT_FOUND else abi.ERR_INVALID;
    }
    if (base > 0 and !validateNonAsciiLabels(host[0..base])) return abi.ERR_INVALID;
    const idx = suffixLabelIndex(&canon, include_private);
    if (idx >= canon.label_count) return abi.ERR_NOT_FOUND;
    const start = base + canon.orig_starts[idx];
    if (start >= host.len) return abi.ERR_NOT_FOUND;
    if (!appendBuf(o, host[start..])) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_is_public_suffix(host_in: ?[*:0]const u8, include_private: bool) callconv(.c) bool {
    const host_ptr = host_in orelse return false;
    return isPublicSuffix(abi.sliceZ(host_ptr), include_private);
}
export fn if_registrable_domain_ex(host_in: ?[*:0]const u8, include_private: bool, out: ?*abi.Buf) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    const host_ptr = host_in orelse return abi.ERR_INVALID;
    const raw = abi.sliceZ(host_ptr);
    if (!isIpHost(raw) and normalizeHost(raw) == null) return abi.ERR_INVALID;
    const domain = registrableSlice(raw, include_private) orelse return abi.ERR_NOT_FOUND;
    if (!appendBuf(o, domain)) return abi.ERR_OOM;
    return abi.OK;
}
export fn if_psl_rule_count(include_private: bool) callconv(.c) usize {
    return icann_index.len + if (include_private) private_index.len else 0;
}

export fn if_psl_is_ip_host(host_in: ?[*:0]const u8) callconv(.c) bool {
    const host_ptr = host_in orelse return false;
    const host = abi.sliceZ(host_ptr);
    var trimmed = host;
    if (trimmed.len > 0 and trimmed[trimmed.len - 1] == '.') {
        trimmed = trimmed[0 .. trimmed.len - 1];
    } else if (trimmed.len >= 3 and sepLen(trimmed, trimmed.len - 3) == 3) {
        trimmed = trimmed[0 .. trimmed.len - 3];
    }
    return isCanonicalIpv4Host(trimmed) or isIpv6Host(host);
}
export fn if_psl_public_suffix_label_count(host_in: ?[*:0]const u8, include_private: bool) callconv(.c) usize {
    const host_ptr = host_in orelse return 0;
    const host = normalizeHost(abi.sliceZ(host_ptr)) orelse return 0;
    if (isIpHost(host) or isCanonicalIpv4Host(host)) return 0;
    var canon = Canon{};
    var base: usize = 0;
    if (!canonicalizeTail(host, &canon, maxRuleLabels(include_private) + 2, &base)) return 0;
    if (base > 0 and !validateNonAsciiLabels(host[0..base])) return 0;
    const idx = suffixLabelIndex(&canon, include_private);
    if (idx >= canon.label_count) return 0;
    return canon.label_count - idx;
}
fn isSubdomainSlice(host_in: []const u8, domain_in: []const u8) bool {
    if (isIpHost(host_in) or isIpHost(domain_in)) return false;
    const host = normalizeHost(host_in) orelse return false;
    const domain = normalizeHost(domain_in) orelse return false;
    if (isCanonicalIpv4Host(host) or isCanonicalIpv4Host(domain)) return false;
    return hostEndsWithDomain(host, domain, false);
}
export fn if_psl_is_subdomain(host_in: ?[*:0]const u8, domain_in: ?[*:0]const u8) callconv(.c) bool {
    const host_ptr = host_in orelse return false;
    const domain_ptr = domain_in orelse return false;
    return isSubdomainSlice(abi.sliceZ(host_ptr), abi.sliceZ(domain_ptr));
}
export fn if_psl_cookie_domain_allowed(host_in: ?[*:0]const u8, domain_in: ?[*:0]const u8, include_private: bool) callconv(.c) bool {
    const host_ptr = host_in orelse return false;
    const domain_ptr = domain_in orelse return false;
    const host_raw = abi.sliceZ(host_ptr);
    const domain_raw = abi.sliceZ(domain_ptr);
    const host_norm = normalizeHost(host_raw);
    const domain_norm = normalizeCookieDomain(domain_raw);
    const host_is_ip = isIpHost(host_raw) or (host_norm != null and isCanonicalIpv4Host(host_norm.?));
    const domain_is_ip = isIpHost(domain_raw) or (domain_norm != null and isCanonicalIpv4Host(domain_norm.?));
    if (host_is_ip or domain_is_ip) {
        var h = host_raw;
        var d = domain_raw;
        if (h.len >= 2 and h[0] == '[' and h[h.len - 1] == ']') h = h[1 .. h.len - 1];
        if (d.len >= 2 and d[0] == '[' and d[d.len - 1] == ']') d = d[1 .. d.len - 1];
        if (d.len > 0 and d[0] == '.') d = d[1..];
        return host_is_ip and domain_is_ip and ipEq(h, d);
    }
    const host = normalizeHost(host_raw) orelse return false;
    const domain = normalizeCookieDomain(domain_raw) orelse return false;
    var domain_canon = Canon{};
    var domain_base: usize = 0;
    if (!canonicalizeTail(domain, &domain_canon, maxRuleLabels(include_private) + 2, &domain_base)) return false;
    if (domain_base > 0 and !validateNonAsciiLabels(domain[0..domain_base])) return false;
    if (domain_base == 0 and suffixLabelIndex(&domain_canon, include_private) == 0) return false;
    return hostEndsWithDomain(host, domain, true);
}
fn registrableCanon(host_in: []const u8, include_private: bool, canon: *Canon) ?[]const u8 {
    if (isIpHost(host_in)) return ipSlice(host_in);
    const host = normalizeHost(host_in) orelse return null;
    if (isIpHost(host) or isCanonicalIpv4Host(host)) return host;
    var base: usize = 0;
    if (!canonicalizeTail(host, canon, maxRuleLabels(include_private) + 2, &base)) return null;
    if (base > 0 and !validateNonAsciiLabels(host[0..base])) return null;
    const idx = suffixLabelIndex(canon, include_private);
    if (idx == 0 or idx >= canon.label_count) return null;
    return canon.slice()[canon.starts[idx - 1]..];
}
export fn if_psl_same_registrable_domain(a_in: ?[*:0]const u8, b_in: ?[*:0]const u8, include_private: bool) callconv(.c) bool {
    const a_ptr = a_in orelse return false;
    const b_ptr = b_in orelse return false;
    const a_raw = abi.sliceZ(a_ptr);
    const b_raw = abi.sliceZ(b_ptr);
    const a_norm = normalizeHost(a_raw);
    const b_norm = normalizeHost(b_raw);
    const a_ip = isIpHost(a_raw) or (a_norm != null and isCanonicalIpv4Host(a_norm.?));
    const b_ip = isIpHost(b_raw) or (b_norm != null and isCanonicalIpv4Host(b_norm.?));
    if (a_ip or b_ip) return a_ip and b_ip and ipEq(a_raw, b_raw);
    var ca = Canon{};
    var cb = Canon{};
    const a = registrableCanon(a_raw, include_private, &ca) orelse return false;
    const b = registrableCanon(b_raw, include_private, &cb) orelse return false;
    return ciEqSlice(a, b);
}
comptime {
    _ = c;
    _ = i18n_extra;
}
