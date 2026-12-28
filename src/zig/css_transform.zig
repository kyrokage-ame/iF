const abi = @import("abi.zig");
const c = abi.c;
extern fn if_css_parse_color(s: ?[*:0]const u8, out_rgba: ?*u32) bool;
extern fn if_css_lerp_color_space(a: u32, b: u32, t: f32, space: c_int, hue_method: c_int) u32;
fn clampF(v: f64, lo: f64, hi: f64) f64 {
    if (!(v > lo)) return lo;
    if (v > hi) return hi;
    return v;
}
fn pctToCode(pct_in: f64) i64 {
    const pct = clampF(pct_in, -2.0, 3.0);
    if (pct < -1.0) return @max(0, @min(24, @as(i64, @intFromFloat(@round((pct + 2.0) / 0.04)))));
    if (pct < 0) return 25 + @max(0, @min(199, @as(i64, @intFromFloat(@round((pct + 1.0) / 0.005)))));
    if (pct <= 1.0) return 225 + @max(0, @min(1600, @as(i64, @intFromFloat(@round(pct / 0.000625)))));
    if (pct <= 2.0) return 1825 + @max(1, @min(150, @as(i64, @intFromFloat(@round((pct - 1.0) * 150.0)))));
    return 1975 + @max(1, @min(25, @as(i64, @intFromFloat(@round((pct - 2.0) / 0.04)))));
}
fn codeToPct(code: i64) f64 {
    if (code < 25) return -2.0 + @as(f64, @floatFromInt(code)) * 0.04;
    if (code < 225) return -1.0 + @as(f64, @floatFromInt(code - 25)) * 0.005;
    if (code <= 1825) return @as(f64, @floatFromInt(code - 225)) * 0.000625;
    if (code <= 1975) return 1.0 + @as(f64, @floatFromInt(code - 1825)) / 150.0;
    return 2.0 + @as(f64, @floatFromInt(code - 1975)) * 0.04;
}
fn pxToCode(px_in: f64) i64 {
    const px = clampF(px_in, -4000.0, 4000.0);
    if (px < -1300.0) return @max(0, @min(1799, @as(i64, @intFromFloat(@round((px + 4000.0) / 1.5)))));
    if (px < -300.0) return 1800 + @max(0, @min(999, @as(i64, @intFromFloat(@round(px + 1300.0)))));
    if (px <= 300.0) return 2800 + @max(0, @min(2400, @as(i64, @intFromFloat(@round((px + 300.0) / 0.25)))));
    if (px <= 1300.0) return 5200 + @max(1, @min(1000, @as(i64, @intFromFloat(@round(px - 300.0)))));
    return 6200 + @max(1, @min(1800, @as(i64, @intFromFloat(@round((px - 1300.0) / 1.5)))));
}
fn codeToPx(code: i64) f64 {
    if (code < 1800) return -4000.0 + @as(f64, @floatFromInt(code)) * 1.5;
    if (code < 2800) return -1300.0 + @as(f64, @floatFromInt(code - 1800));
    if (code <= 5200) return -300.0 + @as(f64, @floatFromInt(code - 2800)) * 0.25;
    if (code <= 6200) return 300.0 + @as(f64, @floatFromInt(code - 5200));
    return 1300.0 + @as(f64, @floatFromInt(code - 6200)) * 1.5;
}
fn packMixedPos(pct: f64, px: f64) f32 {
    return @floatFromInt(20000 + pctToCode(pct) * 8001 + pxToCode(px));
}
fn mixedParts(code: f64, pct: *f64, px: *f64) void {
    const c0: i64 = @intFromFloat(@round(clampF(code, 20000.0, 20000.0 + 2000.0 * 8001.0 + 8000.0) - 20000.0));
    const pct_q = @divFloor(c0, 8001);
    const px_q = c0 - pct_q * 8001;
    pct.* = codeToPct(pct_q);
    px.* = codeToPx(px_q);
}
fn unpackMixedPos(code: f64, size: f64) f64 {
    var pct: f64 = 0;
    var px: f64 = 0;
    mixedParts(code, &pct, &px);
    return pct * size + px;
}
export fn if_gradient_pack_mixed(pct: f32, px: f32) callconv(.c) f32 {
    return packMixedPos(pct, px);
}
export fn if_gradient_mixed_parts(code: f32, out_pct: ?*f32, out_px: ?*f32) callconv(.c) bool {
    if (!(code >= 20000 and code < 17020000)) return false;
    var pct: f64 = 0;
    var px: f64 = 0;
    mixedParts(code, &pct, &px);
    if (out_pct) |o| o.* = @floatCast(pct);
    if (out_px) |o| o.* = @floatCast(px);
    return true;
}
fn evalLinearMixed(tok: []const u8, font: f64, pct: *f64, px: *f64) bool {
    var v0: f64 = 0;
    var v100: f64 = 0;
    if (!evalCalcSlice(tok, font, 0, &v0)) return false;
    if (!evalCalcSlice(tok, font, 100, &v100)) return false;
    const p = (v100 - v0) / 100.0;
    for ([_]f64{ 10, 400, 800, 2000 }) |basis| {
        var v: f64 = 0;
        if (!evalCalcSlice(tok, font, basis, &v)) return false;
        if (@abs(v - (v0 + p * basis)) > 0.01 + @abs(v) * 0.0001) return false;
    }
    px.* = v0;
    pct.* = p;
    return true;
}
fn evalMixedCalc(tok: []const u8, font: f64, pct: *f64, px: *f64) bool {
    if (evalLinearMixed(tok, font, pct, px)) return true;
    const bases = [_]f64{ 0, 10, 25, 50, 75, 100, 150, 200, 300, 400, 600, 800, 1000, 1200, 1600, 2000 };
    var vals: [bases.len]f64 = undefined;
    for (bases, 0..) |basis, i| {
        if (!evalCalcSlice(tok, font, basis, &vals[i])) return false;
    }
    fitLinearToValues(&bases, &vals, pct, px);
    return true;
}
fn splitBranchCommas(inner: []const u8, out: *[8][]const u8) usize {
    var n: usize = 0;
    var depth: i32 = 0;
    var start: usize = 0;
    for (inner, 0..) |ch, i| {
        if (ch == '(') depth += 1 else if (ch == ')') depth -= 1 else if (ch == ',' and depth == 0) {
            if (n >= 8) return 0;
            out[n] = trimSlice(inner[start..i]);
            n += 1;
            start = i + 1;
        }
    }
    if (n >= 8) return 0;
    out[n] = trimSlice(inner[start..]);
    return n + 1;
}
fn fnInner(tok: []const u8, name: []const u8) ?[]const u8 {
    const t = trimSlice(tok);
    if (t.len <= name.len + 1) return null;
    if (!eqCiSlice(t[0..name.len], name)) return null;
    if (t[name.len] != '(' or t[t.len - 1] != ')') return null;
    var depth: i32 = 0;
    for (t[name.len..], 0..) |ch, i| {
        if (ch == '(') depth += 1 else if (ch == ')') {
            depth -= 1;
            if (depth == 0 and name.len + i != t.len - 1) return null;
        }
    }
    if (depth != 0) return null;
    return t[name.len + 1 .. t.len - 1];
}
fn boundCode1(v: f64) i64 {
    return @as(i64, @intFromFloat(@round(clampF(v, -1000.0, 3000.0)))) + 1000;
}
const BR_MIN2: i64 = 300001;
const BR_MAX2: i64 = 16400001;
const BR_CLAMP_PCT: i64 = 32500001;
const BR_CLAMP_LO_PCT: i64 = 36600001;
const BR_CLAMP_HI_PCT: i64 = 37900001;
const BR_CLAMP_MIXED: i64 = 39000001;
const BR_MIN3: i64 = 106430001;
const BR_MAX3: i64 = 109670001;
const BR3_LINE_CODES: i64 = 1800;
const BR_MIN4: i64 = 112910001;
const BR_MAX4: i64 = 322494585;
const BR4_LINE_CODES: i64 = 594;
fn coarse3PctDecode(q: i64) f64 {
    return -0.2 + @as(f64, @floatFromInt(q)) * (1.4 / 119.0);
}
fn coarse3PxFineDecode(q: i64) f64 {
    const vals = [_]f64{ -260, -180, -120, -80, -50, -30, -15, 0, 15, 30, 50, 80, 120, 180, 260 };
    return vals[@intCast(@max(0, @min(14, q)))];
}
fn coarse3PxDecode(q: i64) f64 {
    const vals = [_]f64{ -260, -140, -70, -30, -10, 0, 10, 30, 70, 140, 260 };
    return vals[@intCast(@max(0, @min(10, q)))];
}
fn coarse3LineCode(pct: f64, px: f64) i64 {
    const pq: i64 = @intFromFloat(@round((clampF(pct, -0.2, 1.2) + 0.2) / (1.4 / 119.0)));
    var best_q: i64 = 0;
    var best_d: f64 = 1e30;
    for (0..15) |i| {
        const d = @abs(coarse3PxFineDecode(@intCast(i)) - px);
        if (d < best_d) {
            best_d = d;
            best_q = @intCast(i);
        }
    }
    return pq * 15 + best_q;
}
fn coarse3LineDecode(code: i64, pct: *f64, px: *f64) void {
    pct.* = coarse3PctDecode(@divFloor(code, 15));
    px.* = coarse3PxFineDecode(code - @divFloor(code, 15) * 15);
}
fn coarse3Branch(is_min: bool, p2: f64, x2: f64, p3: f64, x3: f64) i64 {
    return (if (is_min) BR_MIN3 else BR_MAX3) + coarse3LineCode(p2, x2) * BR3_LINE_CODES + coarse3LineCode(p3, x3);
}
fn coarse3Decode(branch: i64, is_max: *bool, p2: *f64, x2: *f64, p3: *f64, x3: *f64) void {
    is_max.* = branch >= BR_MAX3;
    const code = branch - (if (is_max.*) BR_MAX3 else BR_MIN3);
    coarse3LineDecode(@divFloor(code, BR3_LINE_CODES), p2, x2);
    coarse3LineDecode(code - @divFloor(code, BR3_LINE_CODES) * BR3_LINE_CODES, p3, x3);
}
fn coarse4LineCode(pct: f64, px: f64) i64 {
    const pq: i64 = @intFromFloat(@round((clampF(pct, -0.2, 1.2) + 0.2) / (1.4 / 53.0)));
    var best_q: i64 = 0;
    var best_d: f64 = 1e30;
    for (0..11) |i| {
        const d = @abs(coarse3PxDecode(@intCast(i)) - px);
        if (d < best_d) {
            best_d = d;
            best_q = @intCast(i);
        }
    }
    return pq * 11 + best_q;
}
fn coarse4LineDecode(code: i64, pct: *f64, px: *f64) void {
    pct.* = -0.2 + @as(f64, @floatFromInt(@divFloor(code, 11))) * (1.4 / 53.0);
    px.* = coarse3PxDecode(code - @divFloor(code, 11) * 11);
}
fn coarse4Branch(is_min: bool, codes: [3]i64) i64 {
    return (if (is_min) BR_MIN4 else BR_MAX4) + (codes[0] * BR4_LINE_CODES + codes[1]) * BR4_LINE_CODES + codes[2];
}
fn coarse4Decode(branch: i64, is_max: *bool, pcts: *[3]f64, pxs: *[3]f64) void {
    is_max.* = branch >= BR_MAX4;
    var code = branch - (if (is_max.*) BR_MAX4 else BR_MIN4);
    coarse4LineDecode(@rem(code, BR4_LINE_CODES), &pcts[2], &pxs[2]);
    code = @divFloor(code, BR4_LINE_CODES);
    coarse4LineDecode(@rem(code, BR4_LINE_CODES), &pcts[1], &pxs[1]);
    coarse4LineDecode(@divFloor(code, BR4_LINE_CODES), &pcts[0], &pxs[0]);
}
fn coarse4Err(is_min: bool, main_pct: f64, main_px: f64, codes: [3]i64, bases: []const f64, exact: []const f64) f64 {
    var qp: [3]f64 = undefined;
    var qx: [3]f64 = undefined;
    for (0..3) |k| coarse4LineDecode(codes[k], &qp[k], &qx[k]);
    var err: f64 = 0;
    for (bases, 0..) |basis, bi| {
        var v = main_pct * basis + main_px;
        for (0..3) |k| {
            const cand = qp[k] * basis + qx[k];
            v = if (is_min) @min(v, cand) else @max(v, cand);
        }
        err = @max(err, @abs(v - exact[bi]));
    }
    return err;
}
fn coarse3Err(is_min: bool, main_pct: f64, main_px: f64, codes: [2]i64, bases: []const f64, exact: []const f64) f64 {
    var qp: [2]f64 = undefined;
    var qx: [2]f64 = undefined;
    for (0..2) |k| coarse3LineDecode(codes[k], &qp[k], &qx[k]);
    var err: f64 = 0;
    for (bases, 0..) |basis, bi| {
        var v = main_pct * basis + main_px;
        for (0..2) |k| {
            const cand = qp[k] * basis + qx[k];
            v = if (is_min) @min(v, cand) else @max(v, cand);
        }
        err = @max(err, @abs(v - exact[bi]));
    }
    return err;
}
fn coarse3Optimize(is_min: bool, main_pct: f64, main_px: f64, codes: *[2]i64, bases: []const f64, exact: []const f64) f64 {
    var best_err = coarse3Err(is_min, main_pct, main_px, codes.*, bases, exact);
    for (0..3) |_| {
        var improved = false;
        for (0..4) |dim| {
            const k = dim / 2;
            const is_pct = dim % 2 == 0;
            const limit: i64 = if (is_pct) 119 else 14;
            var q: i64 = 0;
            while (q <= limit) : (q += 1) {
                var trial = codes.*;
                const pq = if (is_pct) q else @divFloor(trial[k], 15);
                const xq = if (is_pct) trial[k] - @divFloor(trial[k], 15) * 15 else q;
                trial[k] = pq * 15 + xq;
                const err = coarse3Err(is_min, main_pct, main_px, trial, bases, exact);
                if (err < best_err - 1e-9) {
                    best_err = err;
                    codes.* = trial;
                    improved = true;
                }
            }
        }
        if (!improved) break;
    }
    return best_err;
}
fn coarse4Optimize(is_min: bool, main_pct: f64, main_px: f64, codes: *[3]i64, bases: []const f64, exact: []const f64) f64 {
    var best_err = coarse4Err(is_min, main_pct, main_px, codes.*, bases, exact);
    for (0..3) |_| {
        var improved = false;
        for (0..6) |dim| {
            const k = dim / 2;
            const is_pct = dim % 2 == 0;
            const limit: i64 = if (is_pct) 53 else 10;
            var q: i64 = 0;
            while (q <= limit) : (q += 1) {
                var trial = codes.*;
                const pq = if (is_pct) q else @divFloor(trial[k], 11);
                const xq = if (is_pct) trial[k] - @divFloor(trial[k], 11) * 11 else q;
                trial[k] = pq * 11 + xq;
                const err = coarse4Err(is_min, main_pct, main_px, trial, bases, exact);
                if (err < best_err - 1e-9) {
                    best_err = err;
                    codes.* = trial;
                    improved = true;
                }
            }
        }
        if (!improved) break;
    }
    return best_err;
}
fn coarsePctCode(pct: f64) ?i64 {
    if (pct != pct or pct < -1.04 or pct > 2.04) return null;
    if (pct < -0.2) return @max(0, @min(10, @as(i64, @intFromFloat(@round((pct + 1.0) / 0.08)))));
    if (pct <= 1.2) return 10 + @max(0, @min(140, @as(i64, @intFromFloat(@round((pct + 0.2) / 0.01)))));
    return 150 + @max(0, @min(10, @as(i64, @intFromFloat(@round((pct - 1.2) / 0.08)))));
}
fn coarsePctDecode(q: i64) f64 {
    if (q <= 10) return -1.0 + @as(f64, @floatFromInt(q)) * 0.08;
    if (q <= 150) return -0.2 + @as(f64, @floatFromInt(q - 10)) * 0.01;
    return 1.2 + @as(f64, @floatFromInt(q - 150)) * 0.08;
}
fn coarsePxCode(px: f64) ?i64 {
    if (px != px or px < -318 or px > 318) return null;
    const a = @abs(px);
    const ad: i64 = if (a <= 60) @intFromFloat(@round(a / 4.0)) else if (a <= 120) 15 + @as(i64, @intFromFloat(@round((a - 60.0) / 12.0))) else 20 + @as(i64, @intFromFloat(@round((a - 120.0) / 36.0)));
    return 25 + (if (px < 0) -ad else ad);
}
fn coarsePxDecode(q: i64) f64 {
    const d = q - 25;
    const ad = if (d < 0) -d else d;
    const mag: f64 = if (ad <= 15) @as(f64, @floatFromInt(ad)) * 4.0 else if (ad <= 20) 60.0 + @as(f64, @floatFromInt(ad - 15)) * 12.0 else 120.0 + @as(f64, @floatFromInt(ad - 20)) * 36.0;
    return if (d < 0) -mag else mag;
}
fn coarseBoundCode(pct: f64, px: f64) ?i64 {
    const pct_q = coarsePctCode(pct) orelse return null;
    const px_q = coarsePxCode(px) orelse return null;
    return pct_q * 51 + px_q;
}
fn coarseBoundDecode(code: i64, pct: *f64, px: *f64) void {
    const pct_q = @divFloor(code, 51);
    pct.* = coarsePctDecode(pct_q);
    px.* = coarsePxDecode(code - pct_q * 51);
}
fn clampMixedBranch(lo_pct: f64, lo_px: f64, hi_pct: f64, hi_px: f64) ?i64 {
    const lo = coarseBoundCode(lo_pct, lo_px) orelse return null;
    const hi = coarseBoundCode(hi_pct, hi_px) orelse return null;
    return BR_CLAMP_MIXED + lo * 8211 + hi;
}
fn coarseBoundCodeClamped(pct: f64, px: f64) i64 {
    return coarseBoundCode(clampF(pct, -1.0, 2.0), clampF(px, -300.0, 300.0)).?;
}
fn addKinkPoint(points: []f64, npoints: *usize, p1: f64, x1: f64, p2: f64, x2: f64) void {
    if (p1 == p2) return;
    const cross = (x2 - x1) / (p1 - p2);
    if (cross > 0 and cross < 2000 and npoints.* < points.len) {
        for (points[0..npoints.*]) |existing| {
            if (@abs(existing - cross) < 0.001) return;
        }
        points[npoints.*] = cross;
        npoints.* += 1;
    }
}
fn coarseBoundErr(code: i64, pct: f64, px: f64, main_pct: f64, main_px: f64, is_max: bool) f64 {
    var qp: f64 = 0;
    var qx: f64 = 0;
    coarseBoundDecode(code, &qp, &qx);
    var points: [12]f64 = .{ 0, 25, 50, 100, 200, 400, 800, 1200, 2000, 0, 0, 0 };
    var npoints: usize = 9;
    addKinkPoint(&points, &npoints, main_pct, main_px, pct, px);
    addKinkPoint(&points, &npoints, main_pct, main_px, qp, qx);
    addKinkPoint(&points, &npoints, pct, px, qp, qx);
    var err: f64 = 0;
    for (points[0..npoints]) |basis| {
        const main = main_pct * basis + main_px;
        const exact = if (is_max) @max(main, pct * basis + px) else @min(main, pct * basis + px);
        const cand = if (is_max) @max(main, qp * basis + qx) else @min(main, qp * basis + qx);
        err = @max(err, @abs(exact - cand));
    }
    return err;
}
fn coarseBoundCodeBest(pct: f64, px: f64, main_pct: f64, main_px: f64, is_max: bool) i64 {
    var best = coarseBoundCodeClamped(pct, px);
    var best_err = coarseBoundErr(best, pct, px, main_pct, main_px, is_max);
    for (0..2) |_| {
        var improved = false;
        var pq: i64 = 0;
        while (pq <= 160) : (pq += 1) {
            const code = pq * 51 + (best - @divFloor(best, 51) * 51);
            const err = coarseBoundErr(code, pct, px, main_pct, main_px, is_max);
            if (err < best_err - 1e-9) {
                best_err = err;
                best = code;
                improved = true;
            }
        }
        var xq: i64 = 0;
        while (xq <= 50) : (xq += 1) {
            const code = @divFloor(best, 51) * 51 + xq;
            const err = coarseBoundErr(code, pct, px, main_pct, main_px, is_max);
            if (err < best_err - 1e-9) {
                best_err = err;
                best = code;
                improved = true;
            }
        }
        if (!improved) break;
    }
    return best;
}
fn clampMixedErr(lo: i64, hi: i64, lo_pct: f64, lo_px: f64, hi_pct: f64, hi_px: f64, main_pct: f64, main_px: f64) f64 {
    var qlo_pct: f64 = 0;
    var qlo_px: f64 = 0;
    var qhi_pct: f64 = 0;
    var qhi_px: f64 = 0;
    coarseBoundDecode(lo, &qlo_pct, &qlo_px);
    coarseBoundDecode(hi, &qhi_pct, &qhi_px);
    var points: [20]f64 = .{ 0, 25, 50, 100, 200, 400, 800, 1200, 2000, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
    var npoints: usize = 9;
    addKinkPoint(&points, &npoints, main_pct, main_px, lo_pct, lo_px);
    addKinkPoint(&points, &npoints, main_pct, main_px, hi_pct, hi_px);
    addKinkPoint(&points, &npoints, lo_pct, lo_px, hi_pct, hi_px);
    addKinkPoint(&points, &npoints, main_pct, main_px, qlo_pct, qlo_px);
    addKinkPoint(&points, &npoints, main_pct, main_px, qhi_pct, qhi_px);
    addKinkPoint(&points, &npoints, qlo_pct, qlo_px, qhi_pct, qhi_px);
    addKinkPoint(&points, &npoints, lo_pct, lo_px, qlo_pct, qlo_px);
    addKinkPoint(&points, &npoints, hi_pct, hi_px, qhi_pct, qhi_px);
    var err: f64 = 0;
    for (points[0..npoints]) |basis| {
        const exact = @max(lo_pct * basis + lo_px, @min(main_pct * basis + main_px, hi_pct * basis + hi_px));
        const cand = @max(qlo_pct * basis + qlo_px, @min(main_pct * basis + main_px, qhi_pct * basis + qhi_px));
        err = @max(err, @abs(exact - cand));
    }
    return err;
}
fn clampMixedBranchBest(lo_pct: f64, lo_px: f64, hi_pct: f64, hi_px: f64, main_pct: f64, main_px: f64) ?i64 {
    var lo = coarseBoundCodeClamped(lo_pct, lo_px);
    var hi = coarseBoundCodeClamped(hi_pct, hi_px);
    var best_err = clampMixedErr(lo, hi, lo_pct, lo_px, hi_pct, hi_px, main_pct, main_px);
    for (0..3) |_| {
        var improved = false;
        for (0..4) |dim| {
            const limit: i64 = if (dim % 2 == 0) 160 else 50;
            var q: i64 = 0;
            while (q <= limit) : (q += 1) {
                var trial_lo = lo;
                var trial_hi = hi;
                if (dim == 0) trial_lo = q * 51 + (lo - @divFloor(lo, 51) * 51);
                if (dim == 1) trial_lo = @divFloor(lo, 51) * 51 + q;
                if (dim == 2) trial_hi = q * 51 + (hi - @divFloor(hi, 51) * 51);
                if (dim == 3) trial_hi = @divFloor(hi, 51) * 51 + q;
                const err = clampMixedErr(trial_lo, trial_hi, lo_pct, lo_px, hi_pct, hi_px, main_pct, main_px);
                if (err < best_err - 1e-9) {
                    best_err = err;
                    lo = trial_lo;
                    hi = trial_hi;
                    improved = true;
                }
            }
        }
        if (!improved) break;
    }
    return BR_CLAMP_MIXED + lo * 8211 + hi;
}
const BR_LINEAR_MAX: i64 = 16010000;
fn linearCode(pct: f64, px: f64) i64 {
    return pctToCode(pct) * 8001 + pxToCode(px);
}
fn codeLinear(code: i64, pct: *f64, px: *f64) void {
    const pct_q = @divFloor(code, 8001);
    pct.* = codeToPct(pct_q);
    px.* = codeToPx(code - pct_q * 8001);
}
fn clampLoCode(v: f64) i64 {
    return @intFromFloat(@round((clampF(v, -200.0, 600.0) + 200.0) / 2.0));
}
fn clampHiCode(v: f64) i64 {
    return @intFromFloat(@round((clampF(v, -200.0, 2800.0) + 200.0) / 5.0));
}
fn evalBranchCore(tok: []const u8, font: f64, pct: *f64, px: *f64, branch: *i64) bool {
    branch.* = 0;
    if (fnInner(tok, "abs")) |inner| {
        var parts: [8][]const u8 = undefined;
        if (splitBranchCommas(inner, &parts) != 1) return false;
        var ap: f64 = 0;
        var ax: f64 = 0;
        if (!evalLinearMixed(parts[0], font, &ap, &ax)) return false;
        if (ap == 0) {
            pct.* = 0;
            px.* = @abs(ax);
            return true;
        }
        if (ax == 0) {
            pct.* = @abs(ap);
            px.* = 0;
            return true;
        }
        pct.* = ap;
        px.* = ax;
        branch.* = BR_MAX2 + linearCode(-ap, -ax);
        return true;
    }
    const is_min = fnInner(tok, "min") != null;
    const is_max = fnInner(tok, "max") != null;
    const is_clamp = fnInner(tok, "clamp") != null;
    if (!is_min and !is_max and !is_clamp) return false;
    const inner = fnInner(tok, if (is_min) "min" else if (is_max) "max" else "clamp") orelse return false;
    var raw_parts: [8][]const u8 = undefined;
    const raw_n = splitBranchCommas(inner, &raw_parts);
    if (raw_n == 0) return false;
    var parts: [8][]const u8 = undefined;
    var n: usize = 0;
    for (raw_parts[0..raw_n]) |part| {
        var sub = trimSlice(part);
        if (fnInner(sub, "calc")) |ci| {
            var cp: [8][]const u8 = undefined;
            if (splitBranchCommas(ci, &cp) == 1) sub = cp[0];
        }
        const same = (is_min and fnInner(sub, "min") != null) or (is_max and fnInner(sub, "max") != null);
        if (same) {
            const si = fnInner(sub, if (is_min) "min" else "max").?;
            var sp: [8][]const u8 = undefined;
            const sn = splitBranchCommas(si, &sp);
            if (sn == 0 or n + sn > 8) return false;
            for (sp[0..sn]) |x| {
                parts[n] = x;
                n += 1;
            }
        } else {
            if (n >= 8) return false;
            parts[n] = part;
            n += 1;
        }
    }
    if (is_clamp) {
        if (n != 3) return false;
        var lo_pct: f64 = 0;
        var lo_px: f64 = 0;
        var hi_pct: f64 = 0;
        var hi_px: f64 = 0;
        if (!evalLinearMixed(parts[0], font, &lo_pct, &lo_px)) return false;
        if (!evalLinearMixed(parts[2], font, &hi_pct, &hi_px)) return false;
        if (!evalLinearMixed(parts[1], font, pct, px)) return false;
        if (lo_pct >= hi_pct and lo_px >= hi_px and (lo_pct > hi_pct or lo_px > hi_px)) {
            pct.* = lo_pct;
            px.* = lo_px;
            return true;
        }
        if (lo_pct <= pct.* and lo_px <= px.* and pct.* <= hi_pct and px.* <= hi_px) return true;
        if (lo_pct == pct.* and hi_pct == pct.*) {
            px.* = @max(lo_px, @min(px.*, hi_px));
            return true;
        }
        if (lo_px == px.* and hi_px == px.*) {
            pct.* = @max(lo_pct, @min(pct.*, hi_pct));
            return true;
        }
        if (lo_pct == 0 and hi_pct == 0) {
            branch.* = 10001 + clampLoCode(lo_px) * 601 + clampHiCode(hi_px);
            return true;
        }
        if (lo_px == 0 and hi_px == 0) {
            branch.* = BR_CLAMP_PCT + pctToCode(lo_pct) * 2001 + pctToCode(hi_pct);
            return true;
        }
        if (lo_px == 0 and hi_pct == 0) {
            branch.* = BR_CLAMP_LO_PCT + pctToCode(lo_pct) * 601 + clampHiCode(hi_px);
            return true;
        }
        if (lo_pct == 0 and hi_px == 0) {
            branch.* = BR_CLAMP_HI_PCT + clampLoCode(lo_px) * 2001 + pctToCode(hi_pct);
            return true;
        }
        if (hi_pct <= pct.* and hi_px <= px.*) {
            pct.* = lo_pct;
            px.* = lo_px;
            branch.* = BR_MAX2 + linearCode(hi_pct, hi_px);
            return true;
        }
        if (pct.* <= lo_pct and px.* <= lo_px) {
            pct.* = lo_pct;
            px.* = lo_px;
            branch.* = BR_MIN2 + linearCode(hi_pct, hi_px);
            return true;
        }
        if (lo_pct <= pct.* and lo_px <= px.*) {
            if (hi_pct == 0) {
                branch.* = 1 + boundCode1(hi_px);
            } else {
                branch.* = BR_MIN2 + linearCode(hi_pct, hi_px);
            }
            return true;
        }
        if (pct.* <= hi_pct and px.* <= hi_px) {
            if (lo_pct == 0) {
                branch.* = 5001 + boundCode1(lo_px);
            } else {
                branch.* = BR_MAX2 + linearCode(lo_pct, lo_px);
            }
            return true;
        }
        if (clampMixedBranchBest(lo_pct, lo_px, hi_pct, hi_px, pct.*, px.*)) |mixed| {
            var qlo_pct: f64 = 0;
            var qlo_px: f64 = 0;
            var qhi_pct: f64 = 0;
            var qhi_px: f64 = 0;
            coarseBoundDecode(@divFloor(mixed - BR_CLAMP_MIXED, 8211), &qlo_pct, &qlo_px);
            coarseBoundDecode(mixed - BR_CLAMP_MIXED - @divFloor(mixed - BR_CLAMP_MIXED, 8211) * 8211, &qhi_pct, &qhi_px);
            var base_points: [12]f64 = .{ 0, 100, 200, 400, 800, 1200, 2000, 0, 0, 0, 0, 0 };
            var nbases: usize = 7;
            addKinkPoint(&base_points, &nbases, pct.*, px.*, lo_pct, lo_px);
            addKinkPoint(&base_points, &nbases, pct.*, px.*, hi_pct, hi_px);
            addKinkPoint(&base_points, &nbases, lo_pct, lo_px, hi_pct, hi_px);
            const bases = base_points[0..nbases];
            var vals: [12]f64 = undefined;
            for (bases, 0..) |basis, bi| {
                vals[bi] = @max(lo_pct * basis + lo_px, @min(pct.* * basis + px.*, hi_pct * basis + hi_px));
            }
            var best_err: f64 = 1e30;
            for (0..bases.len) |bi| {
                for (bi + 1..bases.len) |bj| {
                    const cand_pct = (vals[bj] - vals[bi]) / (bases[bj] - bases[bi]);
                    var cand_px = vals[bi] - cand_pct * bases[bi];
                    var elo: f64 = 1e30;
                    var ehi: f64 = -1e30;
                    for (bases, 0..) |basis, bk| {
                        const err = cand_px + cand_pct * basis - vals[bk];
                        if (err < elo) elo = err;
                        if (err > ehi) ehi = err;
                    }
                    cand_px -= (ehi + elo) / 2.0;
                    var max_err: f64 = 0;
                    for (bases, 0..) |basis, bk| {
                        const err = @abs(cand_px + cand_pct * basis - vals[bk]);
                        if (err > max_err) max_err = err;
                    }
                    if (max_err < best_err) best_err = max_err;
                }
            }
            var mixed_points: [20]f64 = .{ 0, 50, 100, 200, 400, 800, 1200, 2000, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 };
            var nmixed: usize = 8;
            addKinkPoint(&mixed_points, &nmixed, pct.*, px.*, lo_pct, lo_px);
            addKinkPoint(&mixed_points, &nmixed, pct.*, px.*, hi_pct, hi_px);
            addKinkPoint(&mixed_points, &nmixed, lo_pct, lo_px, hi_pct, hi_px);
            addKinkPoint(&mixed_points, &nmixed, pct.*, px.*, qlo_pct, qlo_px);
            addKinkPoint(&mixed_points, &nmixed, pct.*, px.*, qhi_pct, qhi_px);
            addKinkPoint(&mixed_points, &nmixed, qlo_pct, qlo_px, qhi_pct, qhi_px);
            addKinkPoint(&mixed_points, &nmixed, lo_pct, lo_px, qlo_pct, qlo_px);
            addKinkPoint(&mixed_points, &nmixed, hi_pct, hi_px, qhi_pct, qhi_px);
            var mixed_err: f64 = 0;
            for (mixed_points[0..nmixed]) |basis| {
                const exact = @max(lo_pct * basis + lo_px, @min(pct.* * basis + px.*, hi_pct * basis + hi_px));
                const coarse = @max(qlo_pct * basis + qlo_px, @min(pct.* * basis + px.*, qhi_pct * basis + qhi_px));
                if (@abs(exact - coarse) > mixed_err) mixed_err = @abs(exact - coarse);
            }
            if (mixed_err <= best_err + 0.001) {
                branch.* = mixed;
                return true;
            }
        }
        return false;
    }
    if (n < 2) return false;
    var ap: [8]f64 = undefined;
    var ax: [8]f64 = undefined;
    for (0..n) |i| {
        if (!evalLinearMixed(parts[i], font, &ap[i], &ax[i])) return false;
    }
    var keep: [8]bool = @splat(true);
    var kept: usize = n;
    for (0..n) |j| {
        for (0..n) |i| {
            if (i == j) continue;
            const dominates = if (is_min) (ap[i] <= ap[j] and ax[i] <= ax[j]) else (ap[i] >= ap[j] and ax[i] >= ax[j]);
            const strict = ap[i] != ap[j] or ax[i] != ax[j];
            if (dominates and (strict or i < j)) {
                if (keep[j]) {
                    keep[j] = false;
                    kept -= 1;
                }
                break;
            }
        }
    }
    var idx: [8]usize = undefined;
    var m: usize = 0;
    for (0..n) |i| {
        if (keep[i]) {
            idx[m] = i;
            m += 1;
        }
    }
    while (m > 2) {
        var progress = false;
        var w: usize = 0;
        for (0..m) |j| {
            var low: f64 = 0;
            var high: f64 = 8192;
            var possible = true;
            for (0..m) |k| {
                if (k == j) continue;
                const coeff = ap[idx[j]] - ap[idx[k]];
                const rhs = ax[idx[k]] - ax[idx[j]];
                if (is_min) {
                    if (coeff > 0) {
                        high = @min(high, rhs / coeff);
                    } else if (coeff < 0) {
                        low = @max(low, rhs / coeff);
                    } else if (rhs <= 0) possible = false;
                } else {
                    if (coeff > 0) {
                        low = @max(low, rhs / coeff);
                    } else if (coeff < 0) {
                        high = @min(high, rhs / coeff);
                    } else if (rhs > 0) possible = false;
                }
            }
            if (possible and low < high - 1e-9) {
                idx[w] = idx[j];
                w += 1;
            } else {
                progress = true;
            }
        }
        m = w;
        if (m <= 2) break;
        var merged = false;
        outer: for (0..m) |j| {
            for (j + 1..m) |k| {
                if (ap[idx[j]] == ap[idx[k]] or ax[idx[j]] == ax[idx[k]]) {
                    if (ap[idx[j]] == ap[idx[k]]) {
                        ax[idx[j]] = if (is_min) @min(ax[idx[j]], ax[idx[k]]) else @max(ax[idx[j]], ax[idx[k]]);
                    } else {
                        ap[idx[j]] = if (is_min) @min(ap[idx[j]], ap[idx[k]]) else @max(ap[idx[j]], ap[idx[k]]);
                    }
                    for (k..m - 1) |t| idx[t] = idx[t + 1];
                    m -= 1;
                    merged = true;
                    break :outer;
                }
            }
        }
        if (!progress and !merged) break;
    }
    if (m == 1) {
        pct.* = ap[idx[0]];
        px.* = ax[idx[0]];
        return true;
    }
    if (m == 0) return false;
    if (m > 2) {
        var all_px0 = true;
        var all_pct_same = true;
        var all_px_same = true;
        for (0..m) |k| {
            if (ax[idx[k]] != 0) all_px0 = false;
            if (ap[idx[k]] != ap[idx[0]]) all_pct_same = false;
            if (ax[idx[k]] != ax[idx[0]]) all_px_same = false;
        }
        if (all_px0 or all_pct_same or all_px_same) {
            var bp = ap[idx[0]];
            var bx = ax[idx[0]];
            for (1..m) |k| {
                if (is_min) {
                    bp = @min(bp, ap[idx[k]]);
                    bx = @min(bx, ax[idx[k]]);
                } else {
                    bp = @max(bp, ap[idx[k]]);
                    bx = @max(bx, ax[idx[k]]);
                }
            }
            pct.* = bp;
            px.* = bx;
            return true;
        }
        var points: [56]f64 = undefined;
        var npoints: usize = 0;
        for ([_]f64{ 0, 25, 50, 75, 100, 150, 200, 300, 400, 600, 800, 1000, 1200, 1600, 2000 }) |basis| {
            points[npoints] = basis;
            npoints += 1;
        }
        for (0..m) |j| {
            for (j + 1..m) |k| {
                addKinkPoint(&points, &npoints, ap[idx[j]], ax[idx[j]], ap[idx[k]], ax[idx[k]]);
            }
        }
        const bases = points[0..npoints];
        var exact: [56]f64 = undefined;
        for (bases, 0..) |basis, bi| {
            var v = ap[idx[0]] * basis + ax[idx[0]];
            for (1..m) |k| {
                const cand = ap[idx[k]] * basis + ax[idx[k]];
                v = if (is_min) @min(v, cand) else @max(v, cand);
            }
            exact[bi] = v;
        }
        var linear_err: f64 = 1e30;
        for (0..bases.len) |bi| {
            for (bi + 1..bases.len) |bj| {
                if (@abs(bases[bj] - bases[bi]) < 1.0) continue;
                const cand_pct = (exact[bj] - exact[bi]) / (bases[bj] - bases[bi]);
                var cand_px = exact[bi] - cand_pct * bases[bi];
                var elo: f64 = 1e30;
                var ehi: f64 = -1e30;
                for (bases, 0..) |basis, bk| {
                    const err = cand_px + cand_pct * basis - exact[bk];
                    elo = @min(elo, err);
                    ehi = @max(ehi, err);
                }
                cand_px -= (ehi + elo) / 2.0;
                var max_err: f64 = 0;
                for (bases, 0..) |basis, bk| {
                    max_err = @max(max_err, @abs(cand_px + cand_pct * basis - exact[bk]));
                }
                linear_err = @min(linear_err, max_err);
            }
        }
        var coarse3_err: f64 = 1e30;
        var coarse3_branch: i64 = 0;
        var coarse3_main: usize = 0;
        if (m == 3) {
            for (0..3) |main_j| {
                const others = [_]usize{ (main_j + 1) % 3, (main_j + 2) % 3 };
                var codes = [_]i64{ coarse3LineCode(ap[idx[others[0]]], ax[idx[others[0]]]), coarse3LineCode(ap[idx[others[1]]], ax[idx[others[1]]]) };
                const err = coarse3Optimize(is_min, ap[idx[main_j]], ax[idx[main_j]], &codes, bases, exact[0..bases.len]);
                if (err < coarse3_err) {
                    coarse3_err = err;
                    coarse3_main = main_j;
                    coarse3_branch = (if (is_min) BR_MIN3 else BR_MAX3) + codes[0] * BR3_LINE_CODES + codes[1];
                }
            }
        }
        var coarse4_err: f64 = 1e30;
        var coarse4_branch: i64 = 0;
        var coarse4_main: usize = 0;
        if (m == 4) {
            for (0..4) |main_j| {
                var others: [3]usize = undefined;
                var oi: usize = 0;
                for (0..4) |j| {
                    if (j == main_j) continue;
                    others[oi] = j;
                    oi += 1;
                }
                var codes: [3]i64 = undefined;
                for (0..3) |k| codes[k] = coarse4LineCode(ap[idx[others[k]]], ax[idx[others[k]]]);
                const best_err = coarse4Optimize(is_min, ap[idx[main_j]], ax[idx[main_j]], &codes, bases, exact[0..bases.len]);
                if (best_err < coarse4_err) {
                    coarse4_err = best_err;
                    coarse4_main = main_j;
                    coarse4_branch = coarse4Branch(is_min, codes);
                }
            }
        }
        if (m > 4) {
            var sub: [8]usize = undefined;
            for (0..m) |j| sub[j] = j;
            var sub_len: usize = m;
            while (sub_len > 4) {
                var best_drop: usize = 0;
                var best_drop_err: f64 = 1e30;
                for (0..sub_len) |drop_j| {
                    var err: f64 = 0;
                    for (bases, 0..) |basis, bi| {
                        var v: f64 = if (is_min) 1e30 else -1e30;
                        for (0..sub_len) |k| {
                            if (k == drop_j) continue;
                            const cand = ap[idx[sub[k]]] * basis + ax[idx[sub[k]]];
                            v = if (is_min) @min(v, cand) else @max(v, cand);
                        }
                        err = @max(err, @abs(v - exact[bi]));
                    }
                    if (err < best_drop_err) {
                        best_drop_err = err;
                        best_drop = drop_j;
                    }
                }
                for (best_drop..sub_len - 1) |t| sub[t] = sub[t + 1];
                sub_len -= 1;
            }
            for (0..4) |main_j| {
                var others: [3]usize = undefined;
                var oi: usize = 0;
                for (0..4) |j| {
                    if (j == main_j) continue;
                    others[oi] = sub[j];
                    oi += 1;
                }
                var codes: [3]i64 = undefined;
                for (0..3) |k| codes[k] = coarse4LineCode(ap[idx[others[k]]], ax[idx[others[k]]]);
                const best_err = coarse4Optimize(is_min, ap[idx[sub[main_j]]], ax[idx[sub[main_j]]], &codes, bases, exact[0..bases.len]);
                if (best_err < coarse4_err) {
                    coarse4_err = best_err;
                    coarse4_main = sub[main_j];
                    coarse4_branch = coarse4Branch(is_min, codes);
                }
            }
        }
        const saved_idx: [8]usize = idx;
        var drop_err: f64 = 0;
        while (m > 2) {
            var best_j: usize = 0;
            var best_err: f64 = 1e30;
            for (0..m) |j| {
                var err: f64 = 0;
                for (bases, 0..) |basis, bi| {
                    var v: f64 = if (is_min) 1e30 else -1e30;
                    for (0..m) |k| {
                        if (k == j) continue;
                        const cand = ap[idx[k]] * basis + ax[idx[k]];
                        v = if (is_min) @min(v, cand) else @max(v, cand);
                    }
                    err = @max(err, @abs(v - exact[bi]));
                }
                if (err < best_err) {
                    best_err = err;
                    best_j = j;
                }
            }
            drop_err = best_err;
            for (best_j..m - 1) |t| idx[t] = idx[t + 1];
            m -= 1;
        }
        if (coarse4_branch != 0 and coarse4_err <= drop_err + 0.001 and coarse4_err <= linear_err + 0.001) {
            pct.* = ap[saved_idx[coarse4_main]];
            px.* = ax[saved_idx[coarse4_main]];
            branch.* = coarse4_branch;
            return true;
        }
        if (coarse3_branch != 0 and coarse3_err <= drop_err + 0.001 and coarse3_err <= linear_err + 0.001) {
            pct.* = ap[saved_idx[coarse3_main]];
            px.* = ax[saved_idx[coarse3_main]];
            branch.* = coarse3_branch;
            return true;
        }
        if (drop_err > linear_err + 0.001) return false;
    }
    const a_pct = ap[idx[0]];
    const a_px = ax[idx[0]];
    const b_pct = ap[idx[1]];
    const b_px = ax[idx[1]];
    if (a_pct == b_pct) {
        pct.* = a_pct;
        px.* = if (is_min) @min(a_px, b_px) else @max(a_px, b_px);
        return true;
    }
    if (a_px == b_px) {
        pct.* = if (is_min) @min(a_pct, b_pct) else @max(a_pct, b_pct);
        px.* = a_px;
        return true;
    }
    if (a_pct == 0 or b_pct == 0) {
        var bound: f64 = 0;
        if (a_pct == 0) {
            bound = a_px;
            pct.* = b_pct;
            px.* = b_px;
        } else {
            bound = b_px;
            pct.* = a_pct;
            px.* = a_px;
        }
        branch.* = (if (is_min) @as(i64, 1) else @as(i64, 5001)) + boundCode1(bound);
        return true;
    }
    pct.* = a_pct;
    px.* = a_px;
    branch.* = (if (is_min) BR_MIN2 else BR_MAX2) + linearCode(b_pct, b_px);
    return true;
}
fn branchAdjustOffset(branch: i64, off_pct: f64, off_px: f64) ?i64 {
    if (branch <= 0) return branch;
    if (branch <= 9001) {
        const is_min = branch <= 4001;
        const bound = @as(f64, @floatFromInt(if (is_min) branch - 1 - 1000 else branch - 5001 - 1000));
        if (off_pct == 0) {
            return (if (is_min) @as(i64, 1) else @as(i64, 5001)) + boundCode1(bound + off_px);
        }
        return (if (is_min) BR_MIN2 else BR_MAX2) + linearCode(off_pct, bound + off_px);
    }
    if (branch <= 251001) {
        if (off_pct != 0) {
            const code0 = branch - 10001;
            const lo0 = @as(f64, @floatFromInt(@divFloor(code0, 601))) * 2.0 - 200.0;
            const hi0 = @as(f64, @floatFromInt(code0 - @divFloor(code0, 601) * 601)) * 5.0 - 200.0;
            return clampMixedBranch(off_pct, lo0 + off_px, off_pct, hi0 + off_px);
        }
        const code = branch - 10001;
        const lo = @as(f64, @floatFromInt(@divFloor(code, 601))) * 2.0 - 200.0;
        const hi = @as(f64, @floatFromInt(code - @divFloor(code, 601) * 601)) * 5.0 - 200.0;
        return 10001 + clampLoCode(lo + off_px) * 601 + clampHiCode(hi + off_px);
    }
    if (branch >= BR_MIN2 and branch < BR_MAX2) {
        var p2: f64 = 0;
        var x2: f64 = 0;
        codeLinear(branch - BR_MIN2, &p2, &x2);
        return BR_MIN2 + linearCode(p2 + off_pct, x2 + off_px);
    }
    if (branch >= BR_MAX2 and branch < BR_CLAMP_PCT) {
        var p2: f64 = 0;
        var x2: f64 = 0;
        codeLinear(branch - BR_MAX2, &p2, &x2);
        return BR_MAX2 + linearCode(p2 + off_pct, x2 + off_px);
    }
    if (branch >= BR_CLAMP_PCT and branch < BR_CLAMP_LO_PCT) {
        if (off_px != 0) {
            const code0 = branch - BR_CLAMP_PCT;
            return clampMixedBranch(codeToPct(@divFloor(code0, 2001)) + off_pct, off_px, codeToPct(code0 - @divFloor(code0, 2001) * 2001) + off_pct, off_px);
        }
        const code = branch - BR_CLAMP_PCT;
        const lo = codeToPct(@divFloor(code, 2001));
        const hi = codeToPct(code - @divFloor(code, 2001) * 2001);
        return BR_CLAMP_PCT + pctToCode(lo + off_pct) * 2001 + pctToCode(hi + off_pct);
    }
    if (branch >= BR_CLAMP_LO_PCT and branch < BR_CLAMP_HI_PCT) {
        const code = branch - BR_CLAMP_LO_PCT;
        const lo = codeToPct(@divFloor(code, 601));
        const hi = @as(f64, @floatFromInt(code - @divFloor(code, 601) * 601)) * 5.0 - 200.0;
        if (off_px == 0) return BR_CLAMP_LO_PCT + pctToCode(lo + off_pct) * 601 + clampHiCode(hi);
        if (off_pct == 0 and lo == 0) return 10001 + clampLoCode(off_px) * 601 + clampHiCode(hi + off_px);
        return clampMixedBranch(lo + off_pct, off_px, off_pct, hi + off_px);
    }
    if (branch >= BR_MIN4) {
        var is_max = false;
        var qp: [3]f64 = undefined;
        var qx: [3]f64 = undefined;
        coarse4Decode(branch, &is_max, &qp, &qx);
        var codes: [3]i64 = undefined;
        for (0..3) |k| codes[k] = coarse4LineCode(qp[k] + off_pct, qx[k] + off_px);
        return coarse4Branch(!is_max, codes);
    }
    if (branch >= BR_MIN3) {
        var is_max = false;
        var p2: f64 = 0;
        var x2: f64 = 0;
        var p3: f64 = 0;
        var x3: f64 = 0;
        coarse3Decode(branch, &is_max, &p2, &x2, &p3, &x3);
        return coarse3Branch(!is_max, p2 + off_pct, x2 + off_px, p3 + off_pct, x3 + off_px);
    }
    if (branch >= BR_CLAMP_MIXED) {
        const code = branch - BR_CLAMP_MIXED;
        var lo_pct: f64 = 0;
        var lo_px: f64 = 0;
        var hi_pct: f64 = 0;
        var hi_px: f64 = 0;
        coarseBoundDecode(@divFloor(code, 8211), &lo_pct, &lo_px);
        coarseBoundDecode(code - @divFloor(code, 8211) * 8211, &hi_pct, &hi_px);
        return clampMixedBranch(lo_pct + off_pct, lo_px + off_px, hi_pct + off_pct, hi_px + off_px);
    }
    if (branch >= BR_CLAMP_HI_PCT) {
        const code = branch - BR_CLAMP_HI_PCT;
        const lo = @as(f64, @floatFromInt(@divFloor(code, 2001))) * 2.0 - 200.0;
        const hi = codeToPct(code - @divFloor(code, 2001) * 2001);
        if (off_px == 0) return BR_CLAMP_HI_PCT + clampLoCode(lo) * 2001 + pctToCode(hi + off_pct);
        if (off_pct == 0 and hi == 0) return 10001 + clampLoCode(lo + off_px) * 601 + clampHiCode(off_px);
        return clampMixedBranch(off_pct, lo + off_px, hi + off_pct, off_px);
    }
    return null;
}
fn branchScale(branch: i64, factor: f64) ?i64 {
    if (branch <= 0) return branch;
    if (factor == 0) return 0;
    const neg = factor < 0;
    if (branch <= 4001) {
        const bound = @as(f64, @floatFromInt(branch - 1 - 1000)) * factor;
        return (if (neg) @as(i64, 5001) else @as(i64, 1)) + boundCode1(bound);
    }
    if (branch <= 9001) {
        const bound = @as(f64, @floatFromInt(branch - 5001 - 1000)) * factor;
        return (if (neg) @as(i64, 1) else @as(i64, 5001)) + boundCode1(bound);
    }
    if (branch <= 251001) {
        const code = branch - 10001;
        var lo = (@as(f64, @floatFromInt(@divFloor(code, 601))) * 2.0 - 200.0) * factor;
        var hi = (@as(f64, @floatFromInt(code - @divFloor(code, 601) * 601)) * 5.0 - 200.0) * factor;
        if (neg) {
            const tmp = lo;
            lo = hi;
            hi = tmp;
        }
        if (lo >= -200 and lo <= 600 and hi >= -200 and hi <= 2800) return 10001 + clampLoCode(lo) * 601 + clampHiCode(hi);
        return clampMixedBranch(0, lo, 0, hi);
    }
    if (branch >= BR_MIN2 and branch < BR_MAX2) {
        var p2: f64 = 0;
        var x2: f64 = 0;
        codeLinear(branch - BR_MIN2, &p2, &x2);
        p2 *= factor;
        x2 *= factor;
        if (p2 < -2 or p2 > 3 or x2 < -4000 or x2 > 4000) return null;
        return (if (neg) BR_MAX2 else BR_MIN2) + linearCode(p2, x2);
    }
    if (branch >= BR_MAX2 and branch < BR_CLAMP_PCT) {
        var p2: f64 = 0;
        var x2: f64 = 0;
        codeLinear(branch - BR_MAX2, &p2, &x2);
        p2 *= factor;
        x2 *= factor;
        if (p2 < -2 or p2 > 3 or x2 < -4000 or x2 > 4000) return null;
        return (if (neg) BR_MIN2 else BR_MAX2) + linearCode(p2, x2);
    }
    if (branch >= BR_MIN4) {
        var is_max = false;
        var qp: [3]f64 = undefined;
        var qx: [3]f64 = undefined;
        coarse4Decode(branch, &is_max, &qp, &qx);
        var codes: [3]i64 = undefined;
        for (0..3) |k| codes[k] = coarse4LineCode(qp[k] * factor, qx[k] * factor);
        return coarse4Branch(is_max == neg, codes);
    }
    if (branch >= BR_MIN3) {
        var is_max = false;
        var p2: f64 = 0;
        var x2: f64 = 0;
        var p3: f64 = 0;
        var x3: f64 = 0;
        coarse3Decode(branch, &is_max, &p2, &x2, &p3, &x3);
        return coarse3Branch(is_max == neg, p2 * factor, x2 * factor, p3 * factor, x3 * factor);
    }
    if (branch >= BR_CLAMP_MIXED) {
        const code = branch - BR_CLAMP_MIXED;
        var lo_pct: f64 = 0;
        var lo_px: f64 = 0;
        var hi_pct: f64 = 0;
        var hi_px: f64 = 0;
        coarseBoundDecode(@divFloor(code, 8211), &lo_pct, &lo_px);
        coarseBoundDecode(code - @divFloor(code, 8211) * 8211, &hi_pct, &hi_px);
        if (neg) return clampMixedBranch(hi_pct * factor, hi_px * factor, lo_pct * factor, lo_px * factor);
        return clampMixedBranch(lo_pct * factor, lo_px * factor, hi_pct * factor, hi_px * factor);
    }
    if (branch >= BR_CLAMP_PCT and branch < BR_CLAMP_LO_PCT) {
        const code = branch - BR_CLAMP_PCT;
        var lo = codeToPct(@divFloor(code, 2001)) * factor;
        var hi = codeToPct(code - @divFloor(code, 2001) * 2001) * factor;
        if (neg) {
            const tmp = lo;
            lo = hi;
            hi = tmp;
        }
        if (lo >= -2 and hi <= 3) return BR_CLAMP_PCT + pctToCode(lo) * 2001 + pctToCode(hi);
        return clampMixedBranch(lo, 0, hi, 0);
    }
    if (branch >= BR_CLAMP_LO_PCT and branch < BR_CLAMP_HI_PCT) {
        const code = branch - BR_CLAMP_LO_PCT;
        const lo_pct = codeToPct(@divFloor(code, 601)) * factor;
        const hi_px = (@as(f64, @floatFromInt(code - @divFloor(code, 601) * 601)) * 5.0 - 200.0) * factor;
        if (!neg) {
            if (lo_pct >= -2 and lo_pct <= 3 and hi_px >= -200 and hi_px <= 2800) return BR_CLAMP_LO_PCT + pctToCode(lo_pct) * 601 + clampHiCode(hi_px);
            return clampMixedBranch(lo_pct, 0, 0, hi_px);
        }
        if (hi_px >= -200 and hi_px <= 600 and lo_pct >= -2 and lo_pct <= 3) return BR_CLAMP_HI_PCT + clampLoCode(hi_px) * 2001 + pctToCode(lo_pct);
        return clampMixedBranch(0, hi_px, lo_pct, 0);
    }
    if (branch >= BR_CLAMP_HI_PCT) {
        const code = branch - BR_CLAMP_HI_PCT;
        const lo_px = (@as(f64, @floatFromInt(@divFloor(code, 2001))) * 2.0 - 200.0) * factor;
        const hi_pct = codeToPct(code - @divFloor(code, 2001) * 2001) * factor;
        if (!neg) {
            if (lo_px >= -200 and lo_px <= 600 and hi_pct >= -2 and hi_pct <= 3) return BR_CLAMP_HI_PCT + clampLoCode(lo_px) * 2001 + pctToCode(hi_pct);
            return clampMixedBranch(0, lo_px, hi_pct, 0);
        }
        if (hi_pct >= -2 and hi_pct <= 3 and lo_px >= -200 and lo_px <= 2800) return BR_CLAMP_LO_PCT + pctToCode(hi_pct) * 601 + clampHiCode(lo_px);
        return clampMixedBranch(hi_pct, 0, 0, lo_px);
    }
    return null;
}
fn evalConstFactor(tok: []const u8, font: f64, out: *f64) bool {
    const units = [_][]const u8{ "%", "px", "em", "rem", "vw", "vh", "vmin", "vmax", "pt", "pc", "cm", "mm", "in", "ch", "ex", "cq" };
    for (units) |unit| {
        if (tok.len >= unit.len) {
            var i: usize = 0;
            while (i + unit.len <= tok.len) : (i += 1) {
                if (eqCiSlice(tok[i .. i + unit.len], unit)) return false;
            }
        }
    }
    var v0: f64 = 0;
    var v100: f64 = 0;
    if (!evalCalcSlice(tok, font, 0, &v0)) return false;
    if (!evalCalcSlice(tok, font, 100, &v100)) return false;
    if (@abs(v0 - v100) > 0.000001) return false;
    out.* = v0;
    return true;
}
fn evalBranchCalc(tok_in: []const u8, font: f64, pct: *f64, px: *f64, branch: *i64) bool {
    if (tok_in.len > 4096) {
        branch.* = 0;
        return false;
    }
    var budget: usize = 4096;
    return evalBranchCalcDepth(tok_in, font, pct, px, branch, 0, &budget);
}
fn branchFnPresent(tok: []const u8) bool {
    const names = [_][]const u8{ "min", "max", "clamp", "abs" };
    var i: usize = 0;
    while (i < tok.len) : (i += 1) {
        if (i > 0 and ((tok[i - 1] >= 'a' and tok[i - 1] <= 'z') or (tok[i - 1] >= 'A' and tok[i - 1] <= 'Z') or (tok[i - 1] >= '0' and tok[i - 1] <= '9') or tok[i - 1] == '-' or tok[i - 1] == '_')) continue;
        for (names) |name| {
            if (i + name.len < tok.len and eqCiSlice(tok[i .. i + name.len], name) and tok[i + name.len] == '(') return true;
        }
    }
    return false;
}
fn evalBranchAdditive(tok: []const u8, font: f64, pct: *f64, px: *f64, branch: *i64, rec_depth: usize, budget: *usize) bool {
    var terms: [64][]const u8 = undefined;
    var signs: [64]f64 = undefined;
    var nterms: usize = 0;
    var depth: i32 = 0;
    var start: usize = 0;
    var sign: f64 = 1;
    var i: usize = 0;
    while (i < tok.len) : (i += 1) {
        const ch = tok[i];
        if (ch == '(') depth += 1 else if (ch == ')') depth -= 1 else if (depth == 0 and (ch == '+' or ch == '-') and i > start) {
            const prev = tok[i - 1];
            if (prev == 'e' or prev == 'E' or prev == '+' or prev == '-' or prev == '*' or prev == '/' or prev == '(' or prev == ',') continue;
            if (nterms >= terms.len) return false;
            terms[nterms] = trimSlice(tok[start..i]);
            signs[nterms] = sign;
            nterms += 1;
            sign = if (ch == '+') 1 else -1;
            start = i + 1;
        }
    }
    if (nterms == 0) return false;
    if (nterms >= terms.len) return false;
    terms[nterms] = trimSlice(tok[start..]);
    signs[nterms] = sign;
    nterms += 1;
    var lin_pct: f64 = 0;
    var lin_px: f64 = 0;
    var br: i64 = 0;
    var br_pct: f64 = 0;
    var br_px: f64 = 0;
    var br_sign: f64 = 1;
    var nbr: usize = 0;
    for (0..nterms) |ti| {
        const term = terms[ti];
        if (term.len == 0) return false;
        if (branchFnPresent(term)) {
            var tp: f64 = 0;
            var tx: f64 = 0;
            var tb: i64 = 0;
            if (!evalBranchCalcDepth(term, font, &tp, &tx, &tb, rec_depth + 1, budget) or tb == 0) return false;
            nbr += 1;
            if (nbr > 1) return false;
            br = tb;
            br_pct = tp;
            br_px = tx;
            br_sign = signs[ti];
        } else {
            var tp: f64 = 0;
            var tx: f64 = 0;
            if (!evalLinearMixed(term, font, &tp, &tx)) return false;
            lin_pct += signs[ti] * tp;
            lin_px += signs[ti] * tx;
        }
    }
    if (nbr != 1) return false;
    if (br_sign > 0) {
        const nb = branchAdjustOffset(br, lin_pct, lin_px) orelse return false;
        pct.* = br_pct + lin_pct;
        px.* = br_px + lin_px;
        branch.* = nb;
        return true;
    }
    const adjusted = branchAdjustOffset(br, -lin_pct, -lin_px) orelse return false;
    const nb = branchScale(adjusted, -1) orelse return false;
    pct.* = lin_pct - br_pct;
    px.* = lin_px - br_px;
    branch.* = nb;
    return true;
}
fn evalBranchMultiplicative(tok: []const u8, font: f64, pct: *f64, px: *f64, branch: *i64, rec_depth: usize, budget: *usize) bool {
    var factors: [64][]const u8 = undefined;
    var divides: [64]bool = undefined;
    var nfactors: usize = 0;
    var depth: i32 = 0;
    var start: usize = 0;
    var divide = false;
    var i: usize = 0;
    while (i < tok.len) : (i += 1) {
        const ch = tok[i];
        if (ch == '(') depth += 1 else if (ch == ')') depth -= 1 else if (depth == 0 and (ch == '*' or ch == '/') and i > start) {
            if (nfactors >= factors.len) return false;
            factors[nfactors] = trimSlice(tok[start..i]);
            divides[nfactors] = divide;
            nfactors += 1;
            divide = ch == '/';
            start = i + 1;
        }
    }
    if (nfactors == 0) return false;
    if (nfactors >= factors.len) return false;
    factors[nfactors] = trimSlice(tok[start..]);
    divides[nfactors] = divide;
    nfactors += 1;
    var scale: f64 = 1;
    var br: i64 = 0;
    var br_pct: f64 = 0;
    var br_px: f64 = 0;
    var nbr: usize = 0;
    for (0..nfactors) |fi| {
        const factor = factors[fi];
        if (factor.len == 0) return false;
        if (branchFnPresent(factor)) {
            if (divides[fi]) return false;
            var tp: f64 = 0;
            var tx: f64 = 0;
            var tb: i64 = 0;
            if (!evalBranchCalcDepth(factor, font, &tp, &tx, &tb, rec_depth + 1, budget) or tb == 0) return false;
            nbr += 1;
            if (nbr > 1) return false;
            br = tb;
            br_pct = tp;
            br_px = tx;
        } else {
            var v: f64 = 0;
            if (!evalConstFactor(factor, font, &v)) return false;
            if (divides[fi]) {
                if (v == 0) return false;
                scale /= v;
            } else scale *= v;
            if (scale != scale or scale > 1e15 or scale < -1e15) return false;
        }
    }
    if (nbr != 1) return false;
    if (scale == 0) {
        pct.* = 0;
        px.* = 0;
        branch.* = 0;
        return true;
    }
    const nb = branchScale(br, scale) orelse return false;
    pct.* = br_pct * scale;
    px.* = br_px * scale;
    branch.* = nb;
    return true;
}
fn evalBranchCalcDepth(tok_in: []const u8, font: f64, pct: *f64, px: *f64, branch: *i64, rec_depth: usize, budget: *usize) bool {
    branch.* = 0;
    if (rec_depth > 32 or budget.* == 0) return false;
    budget.* -= 1;
    var tok = trimSlice(tok_in);
    if (fnInner(tok, "calc")) |inner| {
        var parts: [8][]const u8 = undefined;
        if (splitBranchCommas(inner, &parts) == 1) tok = trimSlice(parts[0]);
    }
    while (tok.len > 2 and tok[0] == '(' and tok[tok.len - 1] == ')') {
        var depth: i32 = 0;
        var wraps = true;
        for (tok, 0..) |ch, ci| {
            if (ch == '(') depth += 1 else if (ch == ')') {
                depth -= 1;
                if (depth == 0 and ci != tok.len - 1) wraps = false;
            }
        }
        if (!wraps or depth != 0) break;
        tok = trimSlice(tok[1 .. tok.len - 1]);
        if (fnInner(tok, "calc")) |inner| {
            var parts: [8][]const u8 = undefined;
            if (splitBranchCommas(inner, &parts) == 1) tok = trimSlice(parts[0]);
        }
    }
    if (evalBranchCore(tok, font, pct, px, branch)) return true;
    if (tok.len > 1 and tok[0] == '-') {
        var bp: f64 = 0;
        var bx: f64 = 0;
        var br: i64 = 0;
        if (evalBranchCalcDepth(trimSlice(tok[1..]), font, &bp, &bx, &br, rec_depth + 1, budget) and br != 0) {
            if (branchScale(br, -1)) |nb| {
                pct.* = -bp;
                px.* = -bx;
                branch.* = nb;
                return true;
            }
        }
    }
    if (evalBranchAdditive(tok, font, pct, px, branch, rec_depth, budget)) return true;
    if (evalBranchMultiplicative(tok, font, pct, px, branch, rec_depth, budget)) return true;
    branch.* = 0;
    var depth: i32 = 0;
    var i: usize = 0;
    while (i < tok.len) : (i += 1) {
        const ch = tok[i];
        if (ch == '(') depth += 1 else if (ch == ')') depth -= 1 else if (depth == 0 and (ch == '+' or ch == '-') and i > 0) {
            const prev = tok[i - 1];
            if (prev == 'e' or prev == 'E') continue;
            const left = trimSlice(tok[0..i]);
            const right = trimSlice(tok[i + 1 ..]);
            if (left.len == 0 or right.len == 0) continue;
            const sign: f64 = if (ch == '+') 1 else -1;
            var bp: f64 = 0;
            var bx: f64 = 0;
            var br: i64 = 0;
            var op: f64 = 0;
            var ox: f64 = 0;
            if (evalBranchCalcDepth(left, font, &bp, &bx, &br, rec_depth + 1, budget) and br != 0 and evalLinearMixed(right, font, &op, &ox)) {
                if (branchAdjustOffset(br, sign * op, sign * ox)) |nb| {
                    pct.* = bp + sign * op;
                    px.* = bx + sign * ox;
                    branch.* = nb;
                    return true;
                }
            }
            if (ch == '+' and evalBranchCalcDepth(right, font, &bp, &bx, &br, rec_depth + 1, budget) and br != 0 and evalLinearMixed(left, font, &op, &ox)) {
                if (branchAdjustOffset(br, op, ox)) |nb| {
                    pct.* = bp + op;
                    px.* = bx + ox;
                    branch.* = nb;
                    return true;
                }
            }
            if (ch == '-' and evalBranchCalcDepth(right, font, &bp, &bx, &br, rec_depth + 1, budget) and br != 0 and evalLinearMixed(left, font, &op, &ox)) {
                if (branchAdjustOffset(br, -op, -ox)) |adjusted| {
                    if (branchScale(adjusted, -1)) |nb| {
                        pct.* = op - bp;
                        px.* = ox - bx;
                        branch.* = nb;
                        return true;
                    }
                }
            }
        }
    }
    {
        var mdepth: i32 = 0;
        var mi: usize = 0;
        while (mi < tok.len) : (mi += 1) {
            const ch = tok[mi];
            if (ch == '(') mdepth += 1 else if (ch == ')') mdepth -= 1 else if (mdepth == 0 and (ch == '*' or ch == '/') and mi > 0) {
                const left = trimSlice(tok[0..mi]);
                const right = trimSlice(tok[mi + 1 ..]);
                if (left.len == 0 or right.len == 0) continue;
                var bp: f64 = 0;
                var bx: f64 = 0;
                var br: i64 = 0;
                var factor: f64 = 0;
                if (evalBranchCalcDepth(left, font, &bp, &bx, &br, rec_depth + 1, budget) and br != 0 and evalConstFactor(right, font, &factor)) {
                    const scale = if (ch == '*') factor else if (factor != 0) 1.0 / factor else continue;
                    if (scale == 0) {
                        pct.* = 0;
                        px.* = 0;
                        branch.* = 0;
                        return true;
                    }
                    if (branchScale(br, scale)) |nb| {
                        pct.* = bp * scale;
                        px.* = bx * scale;
                        branch.* = nb;
                        return true;
                    }
                }
                if (ch == '*' and evalBranchCalcDepth(right, font, &bp, &bx, &br, rec_depth + 1, budget) and br != 0 and evalConstFactor(left, font, &factor)) {
                    if (factor == 0) {
                        pct.* = 0;
                        px.* = 0;
                        branch.* = 0;
                        return true;
                    }
                    if (branchScale(br, factor)) |nb| {
                        pct.* = bp * factor;
                        px.* = bx * factor;
                        branch.* = nb;
                        return true;
                    }
                }
            }
        }
    }
    branch.* = 0;
    return evalMixedCalc(tok_in, font, pct, px);
}
fn branchApply(branch: i64, value: f64, line_len: f64) f64 {
    if (branch <= 0) return value;
    if (branch <= 4001) {
        const bound = @as(f64, @floatFromInt(branch - 1 - 1000));
        return @min(value, bound);
    }
    if (branch <= 9001) {
        const bound = @as(f64, @floatFromInt(branch - 5001 - 1000));
        return @max(value, bound);
    }
    if (branch <= 251001) {
        const code = branch - 10001;
        const lo = @as(f64, @floatFromInt(@divFloor(code, 601))) * 2.0 - 200.0;
        const hi = @as(f64, @floatFromInt(code - @divFloor(code, 601) * 601)) * 5.0 - 200.0;
        return @max(lo, @min(value, hi));
    }
    if (branch >= BR_MIN2 and branch < BR_MAX2) {
        var p2: f64 = 0;
        var x2: f64 = 0;
        codeLinear(branch - BR_MIN2, &p2, &x2);
        return @min(value, p2 * line_len + x2);
    }
    if (branch >= BR_MAX2 and branch < BR_CLAMP_PCT) {
        var p2: f64 = 0;
        var x2: f64 = 0;
        codeLinear(branch - BR_MAX2, &p2, &x2);
        return @max(value, p2 * line_len + x2);
    }
    if (branch >= BR_CLAMP_PCT and branch < BR_CLAMP_LO_PCT) {
        const code = branch - BR_CLAMP_PCT;
        const lo = codeToPct(@divFloor(code, 2001)) * line_len;
        const hi = codeToPct(code - @divFloor(code, 2001) * 2001) * line_len;
        return @max(lo, @min(value, hi));
    }
    if (branch >= BR_CLAMP_LO_PCT and branch < BR_CLAMP_HI_PCT) {
        const code = branch - BR_CLAMP_LO_PCT;
        const lo = codeToPct(@divFloor(code, 601)) * line_len;
        const hi = @as(f64, @floatFromInt(code - @divFloor(code, 601) * 601)) * 5.0 - 200.0;
        return @max(lo, @min(value, hi));
    }
    if (branch >= BR_MIN4) {
        var is_max = false;
        var qp: [3]f64 = undefined;
        var qx: [3]f64 = undefined;
        coarse4Decode(branch, &is_max, &qp, &qx);
        var v = value;
        for (0..3) |k| {
            const cand = qp[k] * line_len + qx[k];
            v = if (is_max) @max(v, cand) else @min(v, cand);
        }
        return v;
    }
    if (branch >= BR_MIN3) {
        var is_max = false;
        var p2: f64 = 0;
        var x2: f64 = 0;
        var p3: f64 = 0;
        var x3: f64 = 0;
        coarse3Decode(branch, &is_max, &p2, &x2, &p3, &x3);
        const v2 = p2 * line_len + x2;
        const v3 = p3 * line_len + x3;
        return if (is_max) @max(value, @max(v2, v3)) else @min(value, @min(v2, v3));
    }
    if (branch >= BR_CLAMP_MIXED) {
        const code = branch - BR_CLAMP_MIXED;
        var lo_pct: f64 = 0;
        var lo_px: f64 = 0;
        var hi_pct: f64 = 0;
        var hi_px: f64 = 0;
        coarseBoundDecode(@divFloor(code, 8211), &lo_pct, &lo_px);
        coarseBoundDecode(code - @divFloor(code, 8211) * 8211, &hi_pct, &hi_px);
        return @max(lo_pct * line_len + lo_px, @min(value, hi_pct * line_len + hi_px));
    }
    if (branch >= BR_CLAMP_HI_PCT) {
        const code = branch - BR_CLAMP_HI_PCT;
        const lo = @as(f64, @floatFromInt(@divFloor(code, 2001))) * 2.0 - 200.0;
        const hi = codeToPct(code - @divFloor(code, 2001) * 2001) * line_len;
        return @max(lo, @min(value, hi));
    }
    return value;
}
fn fitLinearErrForSlope(points: []const f64, vals: []const f64, slope: f64, out_px: *f64) f64 {
    var elo: f64 = 1e30;
    var ehi: f64 = -1e30;
    for (points, 0..) |basis, k| {
        const err = slope * basis - vals[k];
        elo = @min(elo, err);
        ehi = @max(ehi, err);
    }
    out_px.* = -(ehi + elo) / 2.0;
    return (ehi - elo) / 2.0;
}
fn fitLinearToValues(points: []const f64, vals: []const f64, out_pct: *f64, out_px: *f64) void {
    var best_err: f64 = 1e30;
    var best_pct: f64 = 0;
    var best_px: f64 = vals[0];
    var slope_lo: f64 = 1e30;
    var slope_hi: f64 = -1e30;
    for (0..points.len) |i| {
        for (i + 1..points.len) |j| {
            if (points[j] == points[i]) continue;
            const cand_pct = (vals[j] - vals[i]) / (points[j] - points[i]);
            slope_lo = @min(slope_lo, cand_pct);
            slope_hi = @max(slope_hi, cand_pct);
            var cand_px: f64 = 0;
            const max_err = fitLinearErrForSlope(points, vals, cand_pct, &cand_px);
            if (max_err < best_err) {
                best_err = max_err;
                best_pct = cand_pct;
                best_px = cand_px;
            }
        }
    }
    if (slope_lo <= slope_hi and slope_hi > slope_lo) {
        var lo = slope_lo;
        var hi = slope_hi;
        for (0..80) |_| {
            const m1 = lo + (hi - lo) / 3.0;
            const m2 = hi - (hi - lo) / 3.0;
            var px1: f64 = 0;
            var px2: f64 = 0;
            const e1 = fitLinearErrForSlope(points, vals, m1, &px1);
            const e2 = fitLinearErrForSlope(points, vals, m2, &px2);
            if (e1 < best_err) {
                best_err = e1;
                best_pct = m1;
                best_px = px1;
            }
            if (e2 < best_err) {
                best_err = e2;
                best_pct = m2;
                best_px = px2;
            }
            if (e1 <= e2) hi = m2 else lo = m1;
        }
    }
    out_pct.* = best_pct;
    out_px.* = best_px;
}
fn branchBoundLines(branch: i64, pcts: *[3]f64, pxs: *[3]f64) usize {
    if (branch <= 0) return 0;
    if (branch <= 4001) {
        pcts[0] = 0;
        pxs[0] = @as(f64, @floatFromInt(branch - 1 - 1000));
        return 1;
    }
    if (branch <= 9001) {
        pcts[0] = 0;
        pxs[0] = @as(f64, @floatFromInt(branch - 5001 - 1000));
        return 1;
    }
    if (branch <= 251001) {
        const code = branch - 10001;
        pcts[0] = 0;
        pxs[0] = @as(f64, @floatFromInt(@divFloor(code, 601))) * 2.0 - 200.0;
        pcts[1] = 0;
        pxs[1] = @as(f64, @floatFromInt(code - @divFloor(code, 601) * 601)) * 5.0 - 200.0;
        return 2;
    }
    if (branch >= BR_MIN2 and branch < BR_CLAMP_PCT) {
        const base = if (branch < BR_MAX2) BR_MIN2 else BR_MAX2;
        codeLinear(branch - base, &pcts[0], &pxs[0]);
        return 1;
    }
    if (branch >= BR_MIN4) {
        var is_max = false;
        var qp: [3]f64 = undefined;
        var qx: [3]f64 = undefined;
        coarse4Decode(branch, &is_max, &qp, &qx);
        for (0..3) |k| {
            pcts[k] = qp[k];
            pxs[k] = qx[k];
        }
        return 3;
    }
    if (branch >= BR_MIN3) {
        var is_max = false;
        coarse3Decode(branch, &is_max, &pcts[0], &pxs[0], &pcts[1], &pxs[1]);
        return 2;
    }
    if (branch >= BR_CLAMP_MIXED) {
        const code = branch - BR_CLAMP_MIXED;
        coarseBoundDecode(@divFloor(code, 8211), &pcts[0], &pxs[0]);
        coarseBoundDecode(code - @divFloor(code, 8211) * 8211, &pcts[1], &pxs[1]);
        return 2;
    }
    if (branch >= BR_CLAMP_PCT and branch < BR_CLAMP_LO_PCT) {
        const code = branch - BR_CLAMP_PCT;
        pcts[0] = codeToPct(@divFloor(code, 2001));
        pxs[0] = 0;
        pcts[1] = codeToPct(code - @divFloor(code, 2001) * 2001);
        pxs[1] = 0;
        return 2;
    }
    if (branch >= BR_CLAMP_LO_PCT and branch < BR_CLAMP_HI_PCT) {
        const code = branch - BR_CLAMP_LO_PCT;
        pcts[0] = codeToPct(@divFloor(code, 601));
        pxs[0] = 0;
        pcts[1] = 0;
        pxs[1] = @as(f64, @floatFromInt(code - @divFloor(code, 601) * 601)) * 5.0 - 200.0;
        return 2;
    }
    if (branch >= BR_CLAMP_HI_PCT) {
        const code = branch - BR_CLAMP_HI_PCT;
        pcts[0] = 0;
        pxs[0] = @as(f64, @floatFromInt(@divFloor(code, 2001))) * 2.0 - 200.0;
        pcts[1] = codeToPct(code - @divFloor(code, 2001) * 2001);
        pxs[1] = 0;
        return 2;
    }
    return 0;
}
fn branchApproxLinear(branch: i64, main_pct: f64, main_px: f64, out_pct: *f64, out_px: *f64) void {
    var points: [24]f64 = .{ 0, 10, 25, 50, 75, 100, 150, 200, 300, 400, 600, 800, 1000, 1200, 1600, 2000, 0, 0, 0, 0, 0, 0, 0, 0 };
    var npoints: usize = 16;
    var bpcts: [3]f64 = undefined;
    var bpxs: [3]f64 = undefined;
    const nb = branchBoundLines(branch, &bpcts, &bpxs);
    for (0..nb) |i| addKinkPoint(&points, &npoints, main_pct, main_px, bpcts[i], bpxs[i]);
    for (0..nb) |i| {
        for (i + 1..nb) |j| addKinkPoint(&points, &npoints, bpcts[i], bpxs[i], bpcts[j], bpxs[j]);
    }
    var vals: [24]f64 = undefined;
    for (points[0..npoints], 0..) |basis, i| vals[i] = branchApply(branch, main_pct * basis + main_px, basis);
    fitLinearToValues(points[0..npoints], vals[0..npoints], out_pct, out_px);
}
fn coarseApproxLinear(code: i64, is_max: bool, main_pct: f64, main_px: f64, out_pct: *f64, out_px: *f64) void {
    var p2: f64 = 0;
    var x2: f64 = 0;
    coarseBoundDecode(code, &p2, &x2);
    var points: [18]f64 = .{ 0, 10, 25, 50, 75, 100, 150, 200, 300, 400, 600, 800, 1000, 1200, 1600, 2000, 0, 0 };
    var npoints: usize = 16;
    addKinkPoint(&points, &npoints, main_pct, main_px, p2, x2);
    var vals: [18]f64 = undefined;
    for (points[0..npoints], 0..) |basis, i| {
        const main = main_pct * basis + main_px;
        const other = p2 * basis + x2;
        vals[i] = if (is_max) @max(main, other) else @min(main, other);
    }
    fitLinearToValues(points[0..npoints], vals[0..npoints], out_pct, out_px);
}
fn branchApproxErr(branch: i64, main_pct: f64, main_px: f64) f64 {
    var apct: f64 = 0;
    var apx: f64 = 0;
    branchApproxLinear(branch, main_pct, main_px, &apct, &apx);
    var points: [24]f64 = .{ 0, 10, 25, 50, 75, 100, 150, 200, 300, 400, 600, 800, 1000, 1200, 1600, 2000, 0, 0, 0, 0, 0, 0, 0, 0 };
    var npoints: usize = 16;
    var bpcts: [3]f64 = undefined;
    var bpxs: [3]f64 = undefined;
    const nb = branchBoundLines(branch, &bpcts, &bpxs);
    for (0..nb) |i| addKinkPoint(&points, &npoints, main_pct, main_px, bpcts[i], bpxs[i]);
    for (0..nb) |i| {
        for (i + 1..nb) |j| addKinkPoint(&points, &npoints, bpcts[i], bpxs[i], bpcts[j], bpxs[j]);
    }
    var err: f64 = 0;
    for (points[0..npoints]) |basis| {
        const exact = branchApply(branch, main_pct * basis + main_px, basis);
        err = @max(err, @abs(apct * basis + apx - exact));
    }
    return err;
}
fn coarseApproxErr(code: i64, is_max: bool, main_pct: f64, main_px: f64) f64 {
    var apct: f64 = 0;
    var apx: f64 = 0;
    coarseApproxLinear(code, is_max, main_pct, main_px, &apct, &apx);
    var p2: f64 = 0;
    var x2: f64 = 0;
    coarseBoundDecode(code, &p2, &x2);
    var points: [18]f64 = .{ 0, 10, 25, 50, 75, 100, 150, 200, 300, 400, 600, 800, 1000, 1200, 1600, 2000, 0, 0 };
    var npoints: usize = 16;
    addKinkPoint(&points, &npoints, main_pct, main_px, p2, x2);
    var err: f64 = 0;
    for (points[0..npoints]) |basis| {
        const main = main_pct * basis + main_px;
        const other = p2 * basis + x2;
        const exact = if (is_max) @max(main, other) else @min(main, other);
        err = @max(err, @abs(apct * basis + apx - exact));
    }
    return err;
}
fn centerBranchApproxErr(branch: i64, flags: i64, packed_v: f64) f64 {
    var main_pct: f64 = 0;
    var main_px: f64 = 0;
    mixedParts(packed_v, &main_pct, &main_px);
    if (((flags >> 1) & 1) != 0) {
        const is_max = branch >= 131072;
        return coarseApproxErr(if (is_max) branch - 131072 else branch, is_max, main_pct, main_px);
    }
    return branchApproxErr(branch, main_pct, main_px);
}
fn encodeApproxCenter(apct_in: f64, apx_in: f64, from_end: bool) f64 {
    var apct = apct_in;
    var apx = apx_in;
    if (from_end) {
        apct = 1.0 - apct;
        apx = -apx;
    }
    if (apx == 0) return apct;
    if (apct == 0) return -(apx + 1);
    return packMixedPos(apct, apx);
}
fn approxCenterValue(branch: i64, flags: i64, packed_v: f64) f64 {
    var main_pct: f64 = 0;
    var main_px: f64 = 0;
    mixedParts(packed_v, &main_pct, &main_px);
    var apct: f64 = 0;
    var apx: f64 = 0;
    if (((flags >> 1) & 1) != 0) {
        const is_max = branch >= 131072;
        coarseApproxLinear(if (is_max) branch - 131072 else branch, is_max, main_pct, main_px, &apct, &apx);
    } else {
        branchApproxLinear(branch, main_pct, main_px, &apct, &apx);
    }
    return encodeApproxCenter(apct, apx, (flags & 1) != 0);
}
fn stopKindIsHint(pos_kind: c_int) bool {
    if (pos_kind >= 10) return true;
    if (pos_kind < 0) return @mod(-@as(i64, pos_kind), 4) >= 2;
    return false;
}
export fn if_gradient_stop_is_hint(pos_kind: c_int) callconv(.c) bool {
    return stopKindIsHint(pos_kind);
}
export fn if_gradient_scale_stop_pos(pos: f32, pos_kind: c_int, scale: f32, out_pos: ?*f32, out_kind: ?*c_int) callconv(.c) bool {
    const op = out_pos orelse return false;
    const ok = out_kind orelse return false;
    op.* = pos;
    ok.* = pos_kind;
    if (scale == 1) return true;
    if (pos_kind >= 0) {
        const base = if (pos_kind >= 10) pos_kind - 10 else pos_kind;
        if (base == 1) {
            op.* = pos * scale;
        } else if (base == 2) {
            var pct: f64 = 0;
            var px: f64 = 0;
            mixedParts(pos, &pct, &px);
            op.* = packMixedPos(pct, px * scale);
        }
        return true;
    }
    const a: i64 = -@as(i64, pos_kind);
    const base: i64 = @mod(a, 4);
    if (base == 1 or base == 3) return true;
    const branch: i64 = @divFloor(a - base, 4);
    var pct: f64 = 0;
    var px: f64 = 0;
    mixedParts(pos, &pct, &px);
    op.* = packMixedPos(pct, px * scale);
    const new_branch = branchScalePx(branch, scale) orelse branch;
    ok.* = @intCast(-(base + 4 * new_branch));
    return true;
}
fn branchScalePx(branch: i64, scale: f64) ?i64 {
    if (branch <= 0) return branch;
    if (scale < 0) return null;
    if (branch <= 4001) return 1 + boundCode1(@as(f64, @floatFromInt(branch - 1 - 1000)) * scale);
    if (branch <= 9001) return 5001 + boundCode1(@as(f64, @floatFromInt(branch - 5001 - 1000)) * scale);
    if (branch <= 251001) {
        const code = branch - 10001;
        const lo = (@as(f64, @floatFromInt(@divFloor(code, 601))) * 2.0 - 200.0) * scale;
        const hi = (@as(f64, @floatFromInt(code - @divFloor(code, 601) * 601)) * 5.0 - 200.0) * scale;
        return 10001 + clampLoCode(lo) * 601 + clampHiCode(hi);
    }
    if (branch >= BR_MIN2 and branch < BR_MAX2) {
        var p2: f64 = 0;
        var x2: f64 = 0;
        codeLinear(branch - BR_MIN2, &p2, &x2);
        return BR_MIN2 + linearCode(p2, x2 * scale);
    }
    if (branch >= BR_MAX2 and branch < BR_CLAMP_PCT) {
        var p2: f64 = 0;
        var x2: f64 = 0;
        codeLinear(branch - BR_MAX2, &p2, &x2);
        return BR_MAX2 + linearCode(p2, x2 * scale);
    }
    if (branch >= BR_MIN4) {
        var is_max = false;
        var qp: [3]f64 = undefined;
        var qx: [3]f64 = undefined;
        coarse4Decode(branch, &is_max, &qp, &qx);
        var codes: [3]i64 = undefined;
        for (0..3) |k| codes[k] = coarse4LineCode(qp[k], qx[k] * scale);
        return coarse4Branch(!is_max, codes);
    }
    if (branch >= BR_MIN3) {
        var is_max = false;
        var p2: f64 = 0;
        var x2: f64 = 0;
        var p3: f64 = 0;
        var x3: f64 = 0;
        coarse3Decode(branch, &is_max, &p2, &x2, &p3, &x3);
        return coarse3Branch(!is_max, p2, x2 * scale, p3, x3 * scale);
    }
    if (branch >= BR_CLAMP_MIXED) {
        const code = branch - BR_CLAMP_MIXED;
        var lo_pct: f64 = 0;
        var lo_px: f64 = 0;
        var hi_pct: f64 = 0;
        var hi_px: f64 = 0;
        coarseBoundDecode(@divFloor(code, 8211), &lo_pct, &lo_px);
        coarseBoundDecode(code - @divFloor(code, 8211) * 8211, &hi_pct, &hi_px);
        return clampMixedBranch(lo_pct, lo_px * scale, hi_pct, hi_px * scale);
    }
    if (branch >= BR_CLAMP_PCT and branch < BR_CLAMP_LO_PCT) return branch;
    if (branch >= BR_CLAMP_LO_PCT and branch < BR_CLAMP_HI_PCT) {
        const code = branch - BR_CLAMP_LO_PCT;
        const hi = (@as(f64, @floatFromInt(code - @divFloor(code, 601) * 601)) * 5.0 - 200.0) * scale;
        return BR_CLAMP_LO_PCT + @divFloor(code, 601) * 601 + clampHiCode(hi);
    }
    if (branch >= BR_CLAMP_HI_PCT) {
        const code = branch - BR_CLAMP_HI_PCT;
        const lo = (@as(f64, @floatFromInt(@divFloor(code, 2001))) * 2.0 - 200.0) * scale;
        return BR_CLAMP_HI_PCT + clampLoCode(lo) * 2001 + (code - @divFloor(code, 2001) * 2001);
    }
    return null;
}
export fn if_gradient_scale_branch(branch: c_int, scale: f32) callconv(.c) c_int {
    if (branch <= 0) return branch;
    const scaled = branchScalePx(branch, scale) orelse return -1;
    if (scaled > 2147483647) return -1;
    return @intCast(scaled);
}
export fn if_gradient_scale_size_branch(stored: f32, scale: f32) callconv(.c) f32 {
    const branch: i64 = @as(i32, @bitCast(stored));
    if (branch <= 0) return stored;
    const scaled = branchScalePx(branch, scale) orelse return stored;
    if (scaled > 2147483647) return stored;
    return @bitCast(@as(i32, @intCast(scaled)));
}
export fn if_gradient_center2_in_rx(kind: c_int) callconv(.c) bool {
    return (kind & 15) == 2;
}
export fn if_gradient_scale_shape_size_branch(shape: c_int, scale: f32) callconv(.c) c_int {
    if (shape < 0) return shape;
    const code: i64 = (shape >> 10) & 0x3FFFF;
    if (code == 0) return shape;
    const scaled = if_gradient_scale_branch(@intCast(code), scale);
    if (scaled < 0 or scaled > 0x3FFFF) return shape;
    const kept: i64 = @as(i64, shape) & ~@as(i64, 0x3FFFF << 10);
    return @intCast(kept + (@as(i64, scaled) << 10));
}
export fn if_gradient_center2_stored(shape: c_int, angle_deg: f32) callconv(.c) bool {
    if (shape >= 0) return false;
    const stored: i32 = @bitCast(angle_deg);
    return (stored & (1 << 20)) != 0;
}
export fn if_gradient_scale_center2(angle_deg: f32, scale: f32) callconv(.c) f32 {
    const stored: i64 = @as(i32, @bitCast(angle_deg));
    if ((stored & (1 << 20)) == 0) return angle_deg;
    const code: c_int = @intCast(stored & 0x3FFFF);
    const coarse = (stored & (1 << 18)) != 0;
    const scaled = if_gradient_scale_center_code(code, coarse, scale);
    if (scaled < 0) return angle_deg;
    const next: i32 = @intCast(@as(i64, scaled) + (stored & ((1 << 18) + (1 << 19) + (1 << 20))));
    return @bitCast(next);
}
export fn if_gradient_scale_center_code(code: c_int, coarse: bool, scale: f32) callconv(.c) c_int {
    if (!coarse) return if_gradient_scale_branch(code, scale);
    if (scale < 0) return -1;
    const is_max = code >= 131072;
    const coarse_code: i64 = if (is_max) code - 131072 else code;
    var pct: f64 = 0;
    var px: f64 = 0;
    coarseBoundDecode(coarse_code, &pct, &px);
    const next = coarseBoundCode(pct, px * scale) orelse return -1;
    return @intCast((if (is_max) @as(i64, 131072) else 0) + next);
}
extern "c" fn sin(x: f64) f64;
extern "c" fn cos(x: f64) f64;
extern "c" fn tan(x: f64) f64;
extern "c" fn sqrt(x: f64) f64;
extern "c" fn atan2(y: f64, x: f64) f64;
extern "c" fn floor(x: f64) f64;
extern "c" fn fabs(x: f64) f64;
extern "c" fn exp(x: f64) f64;
extern "c" fn pow(x: f64, y: f64) f64;
extern "c" fn cbrt(x: f64) f64;

const Matrix = extern struct { m: [16]f32 };
const TransformFn = extern struct { kind: c_int, v: [6]f32 };
const Filter = extern struct { kind: c_int, amount: f32, dx: f32, dy: f32, blur: f32, color: u32 };
const BorderRadius = extern struct { tl_x: f32, tl_y: f32, tr_x: f32, tr_y: f32, br_x: f32, br_y: f32, bl_x: f32, bl_y: f32 };
const BoxShadow = extern struct { dx: f32, dy: f32, blur: f32, spread: f32, color: u32, inset: bool };
const ColorStop = extern struct { color: u32, pos: f32, pos_kind: c_int, has_pos: bool };
const Gradient = extern struct { kind: c_int, repeating: bool, angle_deg: f32, cx: f32, cy: f32, rx: f32, ry: f32, shape: c_int, size_kind: c_int, stop_count: c_int, stops: [16]ColorStop };

const PI: f64 = 3.141592653589793;
fn isSpace(ch: u8) bool { return ch == ' ' or ch == '\t' or ch == '\n' or ch == '\r' or ch == 11 or ch == 12; }
fn isAlpha(ch: u8) bool { return (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z'); }
fn isDigit(ch: u8) bool { return ch >= '0' and ch <= '9'; }
fn isIdent(ch: u8) bool { return isAlpha(ch) or isDigit(ch) or ch == '-' or ch == '_' or ch >= 128; }
fn lowerCh(ch: u8) u8 { return if (ch >= 'A' and ch <= 'Z') ch + 32 else ch; }
fn skipWs(p: *[*]const u8) void { while (isSpace(p.*[0])) p.* += 1; }
fn eqCiSlice(s: []const u8, word: []const u8) bool {
    if (s.len != word.len) return false;
    for (s, word) |a, b| if (lowerCh(a) != b) return false;
    return true;
}
fn trimSlice(s: []const u8) []const u8 {
    var a: usize = 0;
    var b: usize = s.len;
    while (a < b and isSpace(s[a])) a += 1;
    while (b > a and isSpace(s[b - 1])) b -= 1;
    return s[a..b];
}
fn sliceZ(s: [*]const u8) []const u8 {
    var n: usize = 0;
    while (s[n] != 0) n += 1;
    return s[0..n];
}
fn parseNumber(p: *[*]const u8, out: *f64) bool {
    skipWs(p);
    const s = p.*;
    var i: usize = 0;
    if (s[i] == '+' or s[i] == '-') i += 1;
    var digits = false;
    while (isDigit(s[i])) { i += 1; digits = true; }
    if (s[i] == '.') { i += 1; while (isDigit(s[i])) { i += 1; digits = true; } }
    if (!digits) return false;
    if ((s[i] == 'e' or s[i] == 'E') and (isDigit(s[i + 1]) or ((s[i + 1] == '+' or s[i + 1] == '-') and isDigit(s[i + 2])))) {
        i += 1;
        if (s[i] == '+' or s[i] == '-') i += 1;
        while (isDigit(s[i])) i += 1;
    }
    var end: [*]u8 = @constCast(s);
    const v = c.strtod(@ptrCast(s), &end);
    if (v != v or v > 1e15 or v < -1e15) return false;
    p.* = s + i;
    out.* = v;
    return true;
}
fn unitLen(rest: []const u8) usize {
    var i: usize = 0;
    while (i < rest.len and (isAlpha(rest[i]) or rest[i] == '%')) i += 1;
    return i;
}
fn parseLength(p: *[*]const u8, font: f64, basis: f64, out: *f64) bool {
    var num: f64 = 0;
    if (!parseNumber(p, &num)) return false;
    const rest = sliceZ(p.*);
    const i = unitLen(rest);
    const unit = rest[0..i];
    if (unit.len == 0 or eqCiSlice(unit, "px")) { out.* = num; }
    else if (eqCiSlice(unit, "%")) { out.* = num * basis / 100.0; }
    else if (eqCiSlice(unit, "em") or eqCiSlice(unit, "rem")) { out.* = num * font; }
    else if (eqCiSlice(unit, "vw") or eqCiSlice(unit, "svw") or eqCiSlice(unit, "dvw") or eqCiSlice(unit, "lvw")) { out.* = num * (if (g_transform_viewport_w > 0) g_transform_viewport_w else basis) / 100.0; }
    else if (eqCiSlice(unit, "vh") or eqCiSlice(unit, "svh") or eqCiSlice(unit, "dvh") or eqCiSlice(unit, "lvh")) { out.* = num * (if (g_transform_viewport_h > 0) g_transform_viewport_h else basis) / 100.0; }
    else if (eqCiSlice(unit, "vmin") or eqCiSlice(unit, "svmin") or eqCiSlice(unit, "dvmin") or eqCiSlice(unit, "lvmin")) { out.* = num * (if (g_transform_viewport_w > 0 and g_transform_viewport_h > 0) @min(g_transform_viewport_w, g_transform_viewport_h) else basis) / 100.0; }
    else if (eqCiSlice(unit, "vmax") or eqCiSlice(unit, "svmax") or eqCiSlice(unit, "dvmax") or eqCiSlice(unit, "lvmax")) { out.* = num * (if (g_transform_viewport_w > 0 and g_transform_viewport_h > 0) @max(g_transform_viewport_w, g_transform_viewport_h) else basis) / 100.0; }
    else if (eqCiSlice(unit, "ex") or eqCiSlice(unit, "ch")) { out.* = num * font * 0.5; }
    else if (eqCiSlice(unit, "in")) { out.* = num * 96.0; }
    else if (eqCiSlice(unit, "cm")) { out.* = num * 96.0 / 2.54; }
    else if (eqCiSlice(unit, "mm")) { out.* = num * 96.0 / 25.4; }
    else if (eqCiSlice(unit, "q")) { out.* = num * 96.0 / 101.6; }
    else if (eqCiSlice(unit, "pt")) { out.* = num * 96.0 / 72.0; }
    else if (eqCiSlice(unit, "pc")) { out.* = num * 16.0; }
    else return false;
    if (out.* != out.* or out.* > 1.0e15 or out.* < -1.0e15) return false;
    p.* += i;
    return true;
}
fn parseAngle(p: *[*]const u8, out_deg: *f64) bool {
    var num: f64 = 0;
    if (!parseNumber(p, &num)) return false;
    const rest = sliceZ(p.*);
    const i = unitLen(rest);
    const unit = rest[0..i];
    if (unit.len == 0 or eqCiSlice(unit, "deg")) { out_deg.* = num; }
    else if (eqCiSlice(unit, "rad")) { out_deg.* = num * 180.0 / PI; }
    else if (eqCiSlice(unit, "grad")) { out_deg.* = num * 0.9; }
    else if (eqCiSlice(unit, "turn")) { out_deg.* = num * 360.0; }
    else return false;
    if (out_deg.* != out_deg.* or out_deg.* > 1.0e15 or out_deg.* < -1.0e15) return false;
    p.* += i;
    return true;
}
fn splitArgs(s: []const u8, args: *[16][]const u8) usize {
    var n: usize = 0;
    var depth: i32 = 0;
    var start: usize = 0;
    var i: usize = 0;
    while (i <= s.len) : (i += 1) {
        if (i == s.len or ((s[i] == ',' or isSpace(s[i])) and depth == 0)) {
            const part = trimSlice(s[start..i]);
            if (part.len > 0) {
                if (n >= 16) return 17;
                args[n] = part;
                n += 1;
            }
            start = i + 1;
            continue;
        }
        if (s[i] == '(') depth += 1;
        if (s[i] == ')') depth -= 1;
    }
    return n;
}
const CalcEval = struct {
    p: [*]const u8,
    font: f64,
    basis: f64,
    ok: bool = true,
    depth: usize = 0,
    fn skip(self: *CalcEval) void {
        while (isSpace(self.p[0])) self.p += 1;
    }
    fn expr(self: *CalcEval) f64 {
        var left = self.term();
        while (true) {
            self.skip();
            if (self.p[0] == '+' or self.p[0] == '-') {
                const op = self.p[0];
                self.p += 1;
                const right = self.term();
                left = if (op == '+') left + right else left - right;
            } else break;
        }
        return left;
    }
    fn term(self: *CalcEval) f64 {
        var left = self.factor();
        while (true) {
            self.skip();
            if (self.p[0] == '*' or self.p[0] == '/') {
                const op = self.p[0];
                self.p += 1;
                const right = self.factor();
                if (op == '*') left *= right else if (right != 0) left /= right else self.ok = false;
            } else break;
        }
        return left;
    }
    fn factor(self: *CalcEval) f64 {
        if (self.depth >= 128) {
            self.ok = false;
            return 0;
        }
        self.depth += 1;
        defer self.depth -= 1;
        self.skip();
        if (self.p[0] == '-') {
            self.p += 1;
            return -self.factor();
        }
        if (self.p[0] == '+') {
            self.p += 1;
            return self.factor();
        }
        if (self.p[0] == '(') {
            self.p += 1;
            const v = self.expr();
            self.skip();
            if (self.p[0] == ')') self.p += 1 else self.ok = false;
            return v;
        }
        if (isAlpha(self.p[0])) {
            const start = self.p;
            while (isIdent(self.p[0])) self.p += 1;
            const name = start[0 .. @intFromPtr(self.p) - @intFromPtr(start)];
            if (eqCiSlice(name, "pi")) return PI;
            if (eqCiSlice(name, "e")) return 2.718281828459045;
            self.skip();
            if (self.p[0] != '(') {
                self.ok = false;
                return 0;
            }
            self.p += 1;
            if (eqCiSlice(name, "calc")) {
                const v = self.expr();
                self.skip();
                if (self.p[0] == ')') self.p += 1 else self.ok = false;
                return v;
            }
            var args: [4]f64 = .{ 0, 0, 0, 0 };
            var nargs: usize = 0;
            if (eqCiSlice(name, "round")) {
                self.skip();
                if (isAlpha(self.p[0])) {
                    const kw_start = self.p;
                    while (isIdent(self.p[0])) self.p += 1;
                    _ = kw_start;
                    self.skip();
                    if (self.p[0] == ',') self.p += 1;
                }
            }
            while (nargs < 4) {
                args[nargs] = self.expr();
                nargs += 1;
                self.skip();
                if (self.p[0] == ',') {
                    self.p += 1;
                    continue;
                }
                break;
            }
            self.skip();
            if (self.p[0] == ')') self.p += 1 else self.ok = false;
            if (eqCiSlice(name, "min")) {
                var best = args[0];
                for (1..nargs) |i| best = @min(best, args[i]);
                return best;
            }
            if (eqCiSlice(name, "max")) {
                var best = args[0];
                for (1..nargs) |i| best = @max(best, args[i]);
                return best;
            }
            if (eqCiSlice(name, "clamp")) {
                if (nargs < 3) self.ok = false;
                return @max(args[0], @min(args[1], args[2]));
            }
            if (eqCiSlice(name, "abs")) return fabs(args[0]);
            if (eqCiSlice(name, "sign")) return if (args[0] > 0) 1 else if (args[0] < 0) -1 else 0;
            if (eqCiSlice(name, "round")) {
                const step = if (nargs >= 2) args[1] else 1;
                if (step == 0) self.ok = false;
                return floor(args[0] / step + 0.5) * step;
            }
            if (eqCiSlice(name, "mod") or eqCiSlice(name, "rem")) {
                if (nargs < 2 or args[1] == 0) self.ok = false;
                var r = args[0] - @trunc(args[0] / args[1]) * args[1];
                if (eqCiSlice(name, "mod") and r != 0 and ((r < 0) != (args[1] < 0))) r += args[1];
                return r;
            }
            if (eqCiSlice(name, "pow")) return pow(args[0], args[1]);
            if (eqCiSlice(name, "sqrt")) return sqrt(@max(args[0], 0));
            if (eqCiSlice(name, "hypot")) {
                var sum: f64 = 0;
                for (0..nargs) |i| sum += args[i] * args[i];
                return sqrt(sum);
            }
            if (eqCiSlice(name, "sin")) return sin(args[0]);
            if (eqCiSlice(name, "cos")) return cos(args[0]);
            if (eqCiSlice(name, "tan")) return tan(args[0]);
            self.ok = false;
            return 0;
        }
        var num: f64 = 0;
        if (!parseNumber(&self.p, &num)) {
            self.ok = false;
            return 0;
        }
        const rest = sliceZ(self.p);
        const ulen = unitLen(rest);
        const unit = rest[0..ulen];
        self.p += ulen;
        if (unit.len == 0 or eqCiSlice(unit, "px")) return num;
        if (eqCiSlice(unit, "%")) return num * self.basis / 100.0;
        if (eqCiSlice(unit, "em") or eqCiSlice(unit, "rem")) return num * self.font;
        if (eqCiSlice(unit, "ex") or eqCiSlice(unit, "ch") or eqCiSlice(unit, "ic")) return num * self.font * 0.5;
        if (eqCiSlice(unit, "cap")) return num * self.font * 0.7;
        if (eqCiSlice(unit, "lh") or eqCiSlice(unit, "rlh")) return num * self.font * 1.2;
        if (eqCiSlice(unit, "in")) return num * 96.0;
        if (eqCiSlice(unit, "cm")) return num * 96.0 / 2.54;
        if (eqCiSlice(unit, "mm")) return num * 96.0 / 25.4;
        if (eqCiSlice(unit, "q")) return num * 96.0 / 101.6;
        if (eqCiSlice(unit, "pt")) return num * 96.0 / 72.0;
        if (eqCiSlice(unit, "pc")) return num * 16.0;
        if (eqCiSlice(unit, "deg")) return num;
        if (eqCiSlice(unit, "rad")) return num * 180.0 / PI;
        if (eqCiSlice(unit, "grad")) return num * 0.9;
        if (eqCiSlice(unit, "turn")) return num * 360.0;
        if (eqCiSlice(unit, "vw") or eqCiSlice(unit, "svw") or eqCiSlice(unit, "dvw") or eqCiSlice(unit, "lvw")) return num * (if (g_transform_viewport_w > 0) g_transform_viewport_w else self.basis) / 100.0;
        if (eqCiSlice(unit, "vh") or eqCiSlice(unit, "svh") or eqCiSlice(unit, "dvh") or eqCiSlice(unit, "lvh")) return num * (if (g_transform_viewport_h > 0) g_transform_viewport_h else self.basis) / 100.0;
        if (eqCiSlice(unit, "vmin") or eqCiSlice(unit, "svmin") or eqCiSlice(unit, "dvmin") or eqCiSlice(unit, "lvmin")) return num * (if (g_transform_viewport_w > 0 and g_transform_viewport_h > 0) @min(g_transform_viewport_w, g_transform_viewport_h) else self.basis) / 100.0;
        if (eqCiSlice(unit, "vmax") or eqCiSlice(unit, "svmax") or eqCiSlice(unit, "dvmax") or eqCiSlice(unit, "lvmax")) return num * (if (g_transform_viewport_w > 0 and g_transform_viewport_h > 0) @max(g_transform_viewport_w, g_transform_viewport_h) else self.basis) / 100.0;
        self.ok = false;
        return 0;
    }
};
fn evalCalcSlice(s: []const u8, font: f64, basis: f64, out: *f64) bool {
    var buf: [512]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var ev = CalcEval{ .p = &buf, .font = font, .basis = basis };
    const v = ev.expr();
    ev.skip();
    if (!ev.ok or ev.p[0] != 0) return false;
    if (v != v or v > 1.0e15 or v < -1.0e15) return false;
    out.* = v;
    return true;
}
fn startsMathFn(s: []const u8) bool {
    const t = trimSlice(s);
    const names = [_][]const u8{ "calc(", "min(", "max(", "clamp(", "round(", "mod(", "rem(", "abs(", "sign(", "hypot(" };
    for (names) |name| {
        if (t.len >= name.len and eqCiSlice(t[0..name.len], name)) return true;
    }
    return false;
}
fn argNumber(s: []const u8, out: *f64) bool {
    if (startsMathFn(s)) return evalCalcSlice(trimSlice(s), 16, 100, out);
    var buf: [96]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    if (!parseNumber(&p, out)) return false;
    if (p[0] == '%') { p += 1; out.* /= 100.0; }
    skipWs(&p);
    return p[0] == 0;
}
fn argLength(s: []const u8, font: f64, basis: f64, out: *f64) bool {
    if (startsMathFn(s)) return evalCalcSlice(trimSlice(s), font, basis, out);
    var buf: [96]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    if (!parseLength(&p, font, basis, out)) return false;
    skipWs(&p);
    return p[0] == 0;
}
fn argAngle(s: []const u8, out: *f64) bool {
    if (startsMathFn(s)) return evalCalcSlice(trimSlice(s), 16, 0, out);
    var buf: [96]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    if (!parseAngle(&p, out)) return false;
    skipWs(&p);
    return p[0] == 0;
}
fn clamp255(v: f64) u32 {
    if (!(v > 0)) return 0;
    if (v > 255) return 255;
    return @intFromFloat(v + 0.5);
}
fn clamp01(v: f64) f64 { return if (!(v > 0)) 0 else if (v > 1) 1 else v; }
fn srgbToLinear(v: f64) f64 {
    const x = v / 255.0;
    return if (x <= 0.04045) x / 12.92 else pow((x + 0.055) / 1.055, 2.4);
}
fn linearToSrgb255(v: f64) u32 {
    const x = if (v <= 0.0031308) 12.92 * v else 1.055 * pow(@max(v, 0), 1.0 / 2.4) - 0.055;
    return clamp255(x * 255.0);
}
fn colorToOklab(color: u32, out: *[3]f64) void {
    const r = srgbToLinear(@floatFromInt((color >> 24) & 0xFF));
    const g = srgbToLinear(@floatFromInt((color >> 16) & 0xFF));
    const b = srgbToLinear(@floatFromInt((color >> 8) & 0xFF));
    const l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
    const m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
    const ss = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
    out[0] = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * ss;
    out[1] = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * ss;
    out[2] = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * ss;
}
fn oklabToColor(lab: [3]f64, alpha: f64) u32 {
    const l_ = lab[0] + 0.3963377774 * lab[1] + 0.2158037573 * lab[2];
    const m_ = lab[0] - 0.1055613458 * lab[1] - 0.0638541728 * lab[2];
    const s_ = lab[0] - 0.0894841775 * lab[1] - 1.2914855480 * lab[2];
    const l = l_ * l_ * l_;
    const m = m_ * m_ * m_;
    const ss = s_ * s_ * s_;
    const r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * ss;
    const g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * ss;
    const b = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * ss;
    return (linearToSrgb255(r) << 24) | (linearToSrgb255(g) << 16) | (linearToSrgb255(b) << 8) | clamp255(alpha);
}
fn lerpColor(a: u32, b: u32, t_in: f64) u32 {
    const t = clamp01(t_in);
    if (t <= 0) return a;
    if (t >= 1) return b;
    const aa: f64 = @floatFromInt(a & 0xFF);
    const ba: f64 = @floatFromInt(b & 0xFF);
    const out_a = aa + (ba - aa) * t;
    if (out_a <= 0.001) return 0;
    var lab_a: [3]f64 = undefined;
    var lab_b: [3]f64 = undefined;
    colorToOklab(a, &lab_a);
    colorToOklab(b, &lab_b);
    var lab: [3]f64 = undefined;
    for (0..3) |i| {
        const premul = lab_a[i] * aa / 255.0 + (lab_b[i] * ba / 255.0 - lab_a[i] * aa / 255.0) * t;
        lab[i] = premul * 255.0 / out_a;
    }
    return oklabToColor(lab, out_a);
}
export fn if_color_to_oklab(color: u32, out: ?[*]f32) callconv(.c) bool {
    const o = out orelse return false;
    var lab: [3]f64 = undefined;
    colorToOklab(color, &lab);
    for (0..3) |i| o[i] = @floatCast(lab[i]);
    return true;
}
export fn if_color_from_oklab(l: f32, a: f32, b: f32, alpha: f32) callconv(.c) u32 {
    return oklabToColor(.{ l, a, b }, alpha);
}
export fn if_css2_lerp_color(a: u32, b: u32, t: f32) callconv(.c) u32 {
    return lerpColor(a, b, t);
}
const NamedColor = struct { name: []const u8, rgb: u32 };
const named_colors = [_]NamedColor{
    .{ .name = "black", .rgb = 0x000000 }, .{ .name = "silver", .rgb = 0xC0C0C0 }, .{ .name = "gray", .rgb = 0x808080 },
    .{ .name = "grey", .rgb = 0x808080 }, .{ .name = "white", .rgb = 0xFFFFFF }, .{ .name = "maroon", .rgb = 0x800000 },
    .{ .name = "red", .rgb = 0xFF0000 }, .{ .name = "purple", .rgb = 0x800080 }, .{ .name = "fuchsia", .rgb = 0xFF00FF },
    .{ .name = "green", .rgb = 0x008000 }, .{ .name = "lime", .rgb = 0x00FF00 }, .{ .name = "olive", .rgb = 0x808000 },
    .{ .name = "yellow", .rgb = 0xFFFF00 }, .{ .name = "navy", .rgb = 0x000080 }, .{ .name = "blue", .rgb = 0x0000FF },
    .{ .name = "teal", .rgb = 0x008080 }, .{ .name = "aqua", .rgb = 0x00FFFF }, .{ .name = "cyan", .rgb = 0x00FFFF },
    .{ .name = "magenta", .rgb = 0xFF00FF }, .{ .name = "orange", .rgb = 0xFFA500 }, .{ .name = "pink", .rgb = 0xFFC0CB },
    .{ .name = "brown", .rgb = 0xA52A2A }, .{ .name = "gold", .rgb = 0xFFD700 }, .{ .name = "beige", .rgb = 0xF5F5DC },
    .{ .name = "ivory", .rgb = 0xFFFFF0 }, .{ .name = "coral", .rgb = 0xFF7F50 }, .{ .name = "salmon", .rgb = 0xFA8072 },
    .{ .name = "khaki", .rgb = 0xF0E68C }, .{ .name = "lavender", .rgb = 0xE6E6FA }, .{ .name = "violet", .rgb = 0xEE82EE },
    .{ .name = "indigo", .rgb = 0x4B0082 }, .{ .name = "turquoise", .rgb = 0x40E0D0 }, .{ .name = "tan", .rgb = 0xD2B48C },
    .{ .name = "skyblue", .rgb = 0x87CEEB }, .{ .name = "steelblue", .rgb = 0x4682B4 }, .{ .name = "seagreen", .rgb = 0x2E8B57 },
    .{ .name = "darkgray", .rgb = 0xA9A9A9 }, .{ .name = "darkgrey", .rgb = 0xA9A9A9 }, .{ .name = "lightgray", .rgb = 0xD3D3D3 },
    .{ .name = "lightgrey", .rgb = 0xD3D3D3 }, .{ .name = "darkblue", .rgb = 0x00008B }, .{ .name = "darkgreen", .rgb = 0x006400 },
    .{ .name = "darkred", .rgb = 0x8B0000 }, .{ .name = "lightblue", .rgb = 0xADD8E6 }, .{ .name = "lightgreen", .rgb = 0x90EE90 },
    .{ .name = "hotpink", .rgb = 0xFF69B4 }, .{ .name = "deeppink", .rgb = 0xFF1493 }, .{ .name = "crimson", .rgb = 0xDC143C },
    .{ .name = "tomato", .rgb = 0xFF6347 }, .{ .name = "orangered", .rgb = 0xFF4500 }, .{ .name = "royalblue", .rgb = 0x4169E1 },
    .{ .name = "midnightblue", .rgb = 0x191970 }, .{ .name = "forestgreen", .rgb = 0x228B22 }, .{ .name = "whitesmoke", .rgb = 0xF5F5F5 },
    .{ .name = "gainsboro", .rgb = 0xDCDCDC }, .{ .name = "snow", .rgb = 0xFFFAFA }, .{ .name = "azure", .rgb = 0xF0FFFF },
    .{ .name = "rebeccapurple", .rgb = 0x663399 },
};
fn hexVal(ch: u8) i32 {
    if (ch >= '0' and ch <= '9') return ch - '0';
    if (ch >= 'a' and ch <= 'f') return ch - 'a' + 10;
    if (ch >= 'A' and ch <= 'F') return ch - 'A' + 10;
    return -1;
}
fn hslToRgb(h_in: f64, s_in: f64, l_in: f64, a: f64) u32 {
    var h: f64 = if (h_in != h_in or h_in > 1.0e15 or h_in < -1.0e15) 0 else h_in - floor(h_in / 360.0) * 360.0;
    if (h < 0) h += 360;
    const s = clamp01(s_in);
    const l = clamp01(l_in);
    const cc = (1 - fabs(2 * l - 1)) * s;
    const x = cc * (1 - fabs((h / 60.0) - floor(h / 120.0) * 2 - 1));
    const m = l - cc / 2;
    var r: f64 = 0;
    var g: f64 = 0;
    var b: f64 = 0;
    if (h < 60) { r = cc; g = x; } else if (h < 120) { r = x; g = cc; } else if (h < 180) { g = cc; b = x; } else if (h < 240) { g = x; b = cc; } else if (h < 300) { r = x; b = cc; } else { r = cc; b = x; }
    return (clamp255((r + m) * 255) << 24) | (clamp255((g + m) * 255) << 16) | (clamp255((b + m) * 255) << 8) | clamp255(a);
}
fn parseColorSlice(s_in: []const u8, out: *u32) bool {
    const s = trimSlice(s_in);
    if (s.len > 0 and s.len < 512) {
        var zbuf: [512]u8 = undefined;
        @memcpy(zbuf[0..s.len], s);
        zbuf[s.len] = 0;
        if (if_css_parse_color(@ptrCast(&zbuf), out)) return true;
    }
    if (eqCiSlice(s, "transparent")) { out.* = 0; return true; }
    for (named_colors) |nc| if (eqCiSlice(s, nc.name)) { out.* = (nc.rgb << 8) | 0xFF; return true; };
    if (s.len > 1 and s[0] == '#') {
        const h = s[1..];
        if (h.len != 3 and h.len != 4 and h.len != 6 and h.len != 8) return false;
        var vals: [8]u32 = undefined;
        for (h, 0..) |ch, i| {
            const v = hexVal(ch);
            if (v < 0) return false;
            vals[i] = @intCast(v);
        }
        if (h.len == 3) { out.* = ((vals[0] * 17) << 24) | ((vals[1] * 17) << 16) | ((vals[2] * 17) << 8) | 0xFF; return true; }
        if (h.len == 4) { out.* = ((vals[0] * 17) << 24) | ((vals[1] * 17) << 16) | ((vals[2] * 17) << 8) | (vals[3] * 17); return true; }
        const a = if (h.len == 8) vals[6] * 16 + vals[7] else 0xFF;
        out.* = ((vals[0] * 16 + vals[1]) << 24) | ((vals[2] * 16 + vals[3]) << 16) | ((vals[4] * 16 + vals[5]) << 8) | a;
        return true;
    }
    var buf: [256]u8 = undefined;
    if (s.len >= buf.len) return false;
    @memcpy(buf[0..s.len], s);
    buf[s.len] = 0;
    var p: [*]const u8 = &buf;
    var name_buf: [16]u8 = undefined;
    var nn: usize = 0;
    while (isAlpha(p[0])) {
        if (nn + 1 < name_buf.len) { name_buf[nn] = lowerCh(p[0]); nn += 1; }
        p += 1;
    }
    name_buf[nn] = 0;
    const fname = name_buf[0..nn];
    skipWs(&p);
    if (p[0] != '(') return false;
    p += 1;
    const is_rgb = eqCiSlice(fname, "rgb") or eqCiSlice(fname, "rgba");
    const is_hsl = eqCiSlice(fname, "hsl") or eqCiSlice(fname, "hsla");
    if (!is_rgb and !is_hsl) return false;
    var comps: [4]f64 = .{ 0, 0, 0, 255 };
    var idx: usize = 0;
    while (idx < 4) : (idx += 1) {
        skipWs(&p);
        if (p[0] == ',' or p[0] == '/') { p += 1; skipWs(&p); }
        if (p[0] == ')') break;
        var v: f64 = 0;
        if (is_hsl and idx == 0) {
            if (!parseAngle(&p, &v)) return false;
            comps[idx] = v;
        } else {
            if (!parseNumber(&p, &v)) return false;
            if (p[0] == '%') {
                p += 1;
                if (is_hsl and (idx == 1 or idx == 2)) v /= 100.0 else v = v * 255.0 / 100.0;
            } else if (idx == 3) {
                v *= 255.0;
            }
            comps[idx] = v;
        }
        skipWs(&p);
        if (p[0] == ',' or p[0] == '/') p += 1;
    }
    skipWs(&p);
    if (p[0] != ')') return false;
    if (is_hsl) {
        out.* = hslToRgb(comps[0], comps[1], comps[2], comps[3]);
    } else {
        out.* = (clamp255(comps[0]) << 24) | (clamp255(comps[1]) << 16) | (clamp255(comps[2]) << 8) | clamp255(comps[3]);
    }
    return true;
}
export fn if_css2_parse_color(s: ?[*:0]const u8, out_rgba: ?*u32) callconv(.c) bool {
    const text = s orelse return false;
    const out = out_rgba orelse return false;
    return parseColorSlice(text[0..c.strlen(text)], out);
}
fn identity() Matrix {
    return .{ .m = .{ 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1 } };
}
export fn if_matrix_identity(out: ?*Matrix) callconv(.c) void {
    const o = out orelse return;
    o.* = identity();
}
fn multiply(a: *const Matrix, b: *const Matrix) Matrix {
    var r = identity();
    for (0..4) |row| {
        for (0..4) |col| {
            var sum: f64 = 0;
            for (0..4) |k| sum += @as(f64, a.m[row * 4 + k]) * b.m[k * 4 + col];
            r.m[row * 4 + col] = @floatCast(sum);
        }
    }
    return r;
}
export fn if_matrix_multiply(a: ?*const Matrix, b: ?*const Matrix, out: ?*Matrix) callconv(.c) void {
    const av = a orelse return;
    const bv = b orelse return;
    const o = out orelse return;
    o.* = multiply(av, bv);
}
fn satComp(v: f32) f32 {
    if (v != v) return 0;
    if (v > 1.0e15) return 1.0e15;
    if (v < -1.0e15) return -1.0e15;
    return v;
}
export fn if_matrix_translate(x: f32, y: f32, z: f32, out: ?*Matrix) callconv(.c) void {
    const o = out orelse return;
    o.* = identity();
    o.m[3] = satComp(x);
    o.m[7] = satComp(y);
    o.m[11] = satComp(z);
}
export fn if_matrix_scale(x: f32, y: f32, z: f32, out: ?*Matrix) callconv(.c) void {
    const o = out orelse return;
    o.* = identity();
    o.m[0] = satComp(x);
    o.m[5] = satComp(y);
    o.m[10] = satComp(z);
}
export fn if_matrix_rotate_z(deg: f32, out: ?*Matrix) callconv(.c) void {
    const o = out orelse return;
    if (deg != deg or deg > 1.0e15 or deg < -1.0e15) {
        o.* = identity();
        return;
    }
    const r = @as(f64, deg) * PI / 180.0;
    const cs: f32 = @floatCast(cos(r));
    const sn: f32 = @floatCast(sin(r));
    o.* = identity();
    o.m[0] = cs;
    o.m[1] = -sn;
    o.m[4] = sn;
    o.m[5] = cs;
}
export fn if_matrix_rotate_x(deg: f32, out: ?*Matrix) callconv(.c) void {
    const o = out orelse return;
    if (deg != deg or deg > 1.0e15 or deg < -1.0e15) {
        o.* = identity();
        return;
    }
    const r = @as(f64, deg) * PI / 180.0;
    const cs: f32 = @floatCast(cos(r));
    const sn: f32 = @floatCast(sin(r));
    o.* = identity();
    o.m[5] = cs;
    o.m[6] = -sn;
    o.m[9] = sn;
    o.m[10] = cs;
}
export fn if_matrix_rotate_y(deg: f32, out: ?*Matrix) callconv(.c) void {
    const o = out orelse return;
    if (deg != deg or deg > 1.0e15 or deg < -1.0e15) {
        o.* = identity();
        return;
    }
    const r = @as(f64, deg) * PI / 180.0;
    const cs: f32 = @floatCast(cos(r));
    const sn: f32 = @floatCast(sin(r));
    o.* = identity();
    o.m[0] = cs;
    o.m[2] = sn;
    o.m[8] = -sn;
    o.m[10] = cs;
}
export fn if_matrix_skew(x_deg: f32, y_deg: f32, out: ?*Matrix) callconv(.c) void {
    const o = out orelse return;
    o.* = identity();
    const tx = if (x_deg > -1.0e15 and x_deg < 1.0e15) tan(@as(f64, x_deg) * PI / 180.0) else 0;
    const ty = if (y_deg > -1.0e15 and y_deg < 1.0e15) tan(@as(f64, y_deg) * PI / 180.0) else 0;
    o.m[1] = @floatCast(if (tx > 1.0e7) 1.0e7 else if (tx < -1.0e7) -1.0e7 else tx);
    o.m[4] = @floatCast(if (ty > 1.0e7) 1.0e7 else if (ty < -1.0e7) -1.0e7 else ty);
}
export fn if_matrix_perspective(distance: f32, out: ?*Matrix) callconv(.c) void {
    const o = out orelse return;
    o.* = identity();
    if (distance > 0) {
        const p = -1.0 / @as(f64, distance);
        o.m[14] = @floatCast(if (p < -1.0e7) -1.0e7 else p);
    }
}
export fn if_matrix_from_css2d(a: f32, b: f32, cc: f32, d: f32, e: f32, f: f32, out: ?*Matrix) callconv(.c) void {
    const o = out orelse return;
    o.* = identity();
    o.m[0] = satComp(a);
    o.m[1] = satComp(cc);
    o.m[3] = satComp(e);
    o.m[4] = satComp(b);
    o.m[5] = satComp(d);
    o.m[7] = satComp(f);
}
fn det3(m: [9]f64) f64 {
    return m[0] * (m[4] * m[8] - m[5] * m[7]) - m[1] * (m[3] * m[8] - m[5] * m[6]) + m[2] * (m[3] * m[7] - m[4] * m[6]);
}
fn cofactor(in: *const Matrix, row: usize, col: usize) f64 {
    var sub: [9]f64 = undefined;
    var idx: usize = 0;
    for (0..4) |r| {
        if (r == row) continue;
        for (0..4) |cc| {
            if (cc == col) continue;
            sub[idx] = in.m[r * 4 + cc];
            idx += 1;
        }
    }
    const sign: f64 = if ((row + col) % 2 == 0) 1 else -1;
    return sign * det3(sub);
}
export fn if_matrix_determinant(in: ?*const Matrix) callconv(.c) f32 {
    const m = in orelse return 0;
    var det: f64 = 0;
    for (0..4) |col| det += @as(f64, m.m[col]) * cofactor(m, 0, col);
    if (det != det) return 0;
    if (det > 3.0e38) return 3.0e38;
    if (det < -3.0e38) return -3.0e38;
    return @floatCast(det);
}
export fn if_matrix_inverse(in: ?*const Matrix, out: ?*Matrix) callconv(.c) c_int {
    const m = in orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    var det: f64 = 0;
    for (0..4) |col| det += @as(f64, m.m[col]) * cofactor(m, 0, col);
    if (!(fabs(det) >= 1e-12) or det > 1.0e300 or det < -1.0e300) return abi.ERR_INVALID;
    var r = identity();
    for (0..4) |row| {
        for (0..4) |col| {
            const v = cofactor(m, col, row) / det;
            if (v != v or v > 3.0e38 or v < -3.0e38) return abi.ERR_INVALID;
            r.m[row * 4 + col] = @floatCast(v);
        }
    }
    o.* = r;
    return abi.OK;
}
export fn if_matrix_apply(m: ?*const Matrix, x: f32, y: f32, z: f32, out_x: ?*f32, out_y: ?*f32, out_z: ?*f32) callconv(.c) void {
    const mat = m orelse return;
    const ox = out_x orelse return;
    const oy = out_y orelse return;
    const oz = out_z orelse return;
    const vx: f64 = x;
    const vy: f64 = y;
    const vz: f64 = z;
    var rx = mat.m[0] * vx + mat.m[1] * vy + mat.m[2] * vz + mat.m[3];
    var ry = mat.m[4] * vx + mat.m[5] * vy + mat.m[6] * vz + mat.m[7];
    var rz = mat.m[8] * vx + mat.m[9] * vy + mat.m[10] * vz + mat.m[11];
    const w = mat.m[12] * vx + mat.m[13] * vy + mat.m[14] * vz + mat.m[15];
    if (w != 0 and w != 1 and w == w and w < 1.0e15 and w > -1.0e15) {
        rx /= w;
        ry /= w;
        rz /= w;
    }
    ox.* = satComp(@floatCast(rx));
    oy.* = satComp(@floatCast(ry));
    oz.* = satComp(@floatCast(rz));
}
fn fnMatrix(fnv: *const TransformFn) Matrix {
    var m = identity();
    switch (fnv.kind) {
        0 => if_matrix_translate(fnv.v[0], fnv.v[1], fnv.v[2], &m),
        1 => if_matrix_rotate_z(fnv.v[0], &m),
        2 => if_matrix_scale(fnv.v[0], fnv.v[1], fnv.v[2], &m),
        3 => if_matrix_skew(fnv.v[0], fnv.v[1], &m),
        4 => if_matrix_rotate_x(fnv.v[0], &m),
        5 => if_matrix_rotate_y(fnv.v[0], &m),
        6 => if_matrix_perspective(fnv.v[0], &m),
        7 => if_matrix_from_css2d(fnv.v[0], fnv.v[1], fnv.v[2], fnv.v[3], fnv.v[4], fnv.v[5], &m),
        8 => {
            var x: f64 = fnv.v[0];
            var y: f64 = fnv.v[1];
            var z: f64 = fnv.v[2];
            const alen = sqrt(x * x + y * y + z * z);
            if (alen > 1e-12 and alen < 1.0e15 and fnv.v[3] > -1.0e15 and fnv.v[3] < 1.0e15) {
                x /= alen;
                y /= alen;
                z /= alen;
                const rad = fnv.v[3] * PI / 180.0;
                const cs = cos(rad);
                const sn = sin(rad);
                const t = 1.0 - cs;
                m.m[0] = @floatCast(t * x * x + cs);
                m.m[1] = @floatCast(t * x * y - sn * z);
                m.m[2] = @floatCast(t * x * z + sn * y);
                m.m[4] = @floatCast(t * x * y + sn * z);
                m.m[5] = @floatCast(t * y * y + cs);
                m.m[6] = @floatCast(t * y * z - sn * x);
                m.m[8] = @floatCast(t * x * z - sn * y);
                m.m[9] = @floatCast(t * y * z + sn * x);
                m.m[10] = @floatCast(t * z * z + cs);
            }
        },
        else => {},
    }
    return m;
}
export fn if_transform_list_matrix(list: ?[*]const TransformFn, len: usize, out: ?*Matrix) callconv(.c) c_int {
    const o = out orelse return abi.ERR_INVALID;
    if (len > 1024) return abi.ERR_INVALID;
    if (len > 0 and list == null) return abi.ERR_INVALID;
    for (0..len) |i| {
        for (list.?[i].v) |comp| {
            if (comp != comp or comp > 1.0e15 or comp < -1.0e15) return abi.ERR_INVALID;
        }
    }
    var result = identity();
    var i: usize = 0;
    while (i < len) {
        if (list.?[i].kind == 9 and i + 2 < len) {
            var fm = identity();
            for (0..6) |k| fm.m[k] = list.?[i].v[k];
            for (0..6) |k| fm.m[6 + k] = list.?[i + 1].v[k];
            for (0..4) |k| fm.m[12 + k] = list.?[i + 2].v[k];
            result = multiply(&result, &fm);
            i += 3;
            continue;
        }
        const fm = fnMatrix(&list.?[i]);
        result = multiply(&result, &fm);
        i += 1;
    }
    for (result.m) |comp| {
        if (comp != comp or comp > 1.0e15 or comp < -1.0e15) return abi.ERR_INVALID;
    }
    o.* = result;
    return abi.OK;
}
var g_transform_viewport_w: f64 = 0;
var g_transform_viewport_h: f64 = 0;
export fn if_transform_set_viewport(w: f32, h: f32) callconv(.c) void {
    g_transform_viewport_w = if (w >= 0 and w < 1.0e9) w else 0;
    g_transform_viewport_h = if (h >= 0 and h < 1.0e9) h else 0;
}
const TransformCacheEntry = struct { text: ?[*:0]u8 = null, font: f32 = 0, basis_x: f32 = 0, basis_y: f32 = 0, vw: f64 = 0, vh: f64 = 0, matrix: Matrix = undefined, list: [32]TransformFn = undefined, count: usize = 0, valid: bool = false };
var transform_cache: [256]TransformCacheEntry = @splat(.{});
var transform_cache_hits: u64 = 0;
fn transformCacheSlot(text: [*:0]const u8, font_in: f32, basis_x: f32, basis_y: f32) ?*TransformCacheEntry {
    const font: f32 = if (font_in > 0) font_in else 16;
    const n = c.strlen(text);
    if (n > 1024 or font != font or basis_x != basis_x or basis_y != basis_y) return null;
    var hash: u64 = 1469598103934665603;
    for (0..n) |i| { hash ^= text[i]; hash *%= 1099511628211; }
    hash ^= @as(u64, @bitCast(@as(f64, font))) *% 1099511628211;
    hash ^= @as(u64, @bitCast(@as(f64, basis_x))) *% 1099511628211;
    hash ^= @as(u64, @bitCast(@as(f64, basis_y))) *% 1099511628211;
    hash ^= @as(u64, @bitCast(g_transform_viewport_w)) *% 1099511628211;
    hash ^= @as(u64, @bitCast(g_transform_viewport_h)) *% 1099511628211;
    var first_free: ?*TransformCacheEntry = null;
    for (0..4) |probe| {
        const cand = &transform_cache[@intCast((hash + probe) % transform_cache.len)];
        if (cand.valid and cand.font == font and cand.basis_x == basis_x and cand.basis_y == basis_y and cand.vw == g_transform_viewport_w and cand.vh == g_transform_viewport_h and cand.text != null and c.strcmp(cand.text.?, text) == 0) return cand;
        if (!cand.valid and first_free == null) first_free = cand;
    }
    if (first_free) |free_slot| return free_slot;
    return &transform_cache[@intCast(hash % transform_cache.len)];
}
export fn if_transform_parse(s: ?[*:0]const u8, font_size: f32, basis_x: f32, basis_y: f32, out_matrix: ?*Matrix, out_list: ?[*]TransformFn, list_cap: usize, out_list_len: ?*usize) callconv(.c) c_int {
    if (s) |text0| {
        if (transformCacheSlot(text0, font_size, basis_x, basis_y)) |slot| {
            if (slot.valid and slot.font == (if (font_size > 0) font_size else @as(f32, 16)) and slot.basis_x == basis_x and slot.basis_y == basis_y and slot.vw == g_transform_viewport_w and slot.vh == g_transform_viewport_h and slot.text != null and c.strcmp(slot.text.?, text0) == 0) {
                if (out_matrix) |om| om.* = slot.matrix;
                if (out_list != null and slot.count > list_cap) return abi.ERR_INVALID;
                if (out_list) |ol| { for (0..slot.count) |ci| ol[ci] = slot.list[ci]; }
                if (out_list_len) |oll| oll.* = slot.count;
                transform_cache_hits += 1;
                return abi.OK;
            }
        }
    }
    const text = s orelse return abi.ERR_INVALID;
    if (basis_x != basis_x or basis_y != basis_y or basis_x > 1.0e12 or basis_x < -1.0e12 or basis_y > 1.0e12 or basis_y < -1.0e12) return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    const whole = trimSlice(text[0..c.strlen(text)]);
    var list: [32]TransformFn = undefined;
    var count: usize = 0;
    var result = identity();
    if (!eqCiSlice(whole, "none") and whole.len > 0) {
        var i: usize = 0;
        while (i < whole.len) {
            while (i < whole.len and isSpace(whole[i])) i += 1;
            if (i >= whole.len) break;
            const name_start = i;
            while (i < whole.len and isIdent(whole[i])) i += 1;
            if (i == name_start) return abi.ERR_PARSE;
            const fname = whole[name_start..i];
            while (i < whole.len and isSpace(whole[i])) i += 1;
            if (i >= whole.len or whole[i] != '(') return abi.ERR_PARSE;
            const arg_start = i + 1;
            var depth: i32 = 1;
            i += 1;
            while (i < whole.len and depth > 0) : (i += 1) {
                if (whole[i] == '(') depth += 1;
                if (whole[i] == ')') depth -= 1;
            }
            if (depth != 0) return abi.ERR_PARSE;
            const arg_str = whole[arg_start .. i - 1];
            var args: [16][]const u8 = undefined;
            const na = splitArgs(arg_str, &args);
            if (na > 16) return abi.ERR_PARSE;
            if (count >= 32) return abi.ERR_INVALID;
            var fnv = TransformFn{ .kind = 0, .v = .{ 0, 0, 0, 0, 0, 0 } };
            var a: f64 = 0;
            var b: f64 = 0;
            var cc: f64 = 0;
            if (eqCiSlice(fname, "translate")) {
                if (na < 1 or na > 2) return abi.ERR_PARSE;
                if (!argLength(args[0], font, basis_x, &a)) return abi.ERR_PARSE;
                if (na == 2 and !argLength(args[1], font, basis_y, &b)) return abi.ERR_PARSE;
                fnv.kind = 0; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b);
            } else if (eqCiSlice(fname, "translatex")) {
                if (na != 1 or !argLength(args[0], font, basis_x, &a)) return abi.ERR_PARSE;
                fnv.kind = 0; fnv.v[0] = @floatCast(a);
            } else if (eqCiSlice(fname, "translatey")) {
                if (na != 1 or !argLength(args[0], font, basis_y, &a)) return abi.ERR_PARSE;
                fnv.kind = 0; fnv.v[1] = @floatCast(a);
            } else if (eqCiSlice(fname, "translatez")) {
                if (na != 1 or !argLength(args[0], font, 0, &a)) return abi.ERR_PARSE;
                fnv.kind = 0; fnv.v[2] = @floatCast(a);
            } else if (eqCiSlice(fname, "translate3d")) {
                if (na != 3) return abi.ERR_PARSE;
                if (!argLength(args[0], font, basis_x, &a) or !argLength(args[1], font, basis_y, &b) or !argLength(args[2], font, 0, &cc)) return abi.ERR_PARSE;
                fnv.kind = 0; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b); fnv.v[2] = @floatCast(cc);
            } else if (eqCiSlice(fname, "rotate") or eqCiSlice(fname, "rotatez")) {
                if (na != 1 or !argAngle(args[0], &a)) return abi.ERR_PARSE;
                fnv.kind = 1; fnv.v[0] = @floatCast(a);
            } else if (eqCiSlice(fname, "rotatex")) {
                if (na != 1 or !argAngle(args[0], &a)) return abi.ERR_PARSE;
                fnv.kind = 4; fnv.v[0] = @floatCast(a);
            } else if (eqCiSlice(fname, "rotatey")) {
                if (na != 1 or !argAngle(args[0], &a)) return abi.ERR_PARSE;
                fnv.kind = 5; fnv.v[0] = @floatCast(a);
            } else if (eqCiSlice(fname, "scale")) {
                if (na < 1 or na > 2) return abi.ERR_PARSE;
                if (!argNumber(args[0], &a)) return abi.ERR_PARSE;
                b = a;
                if (na == 2 and !argNumber(args[1], &b)) return abi.ERR_PARSE;
                fnv.kind = 2; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b); fnv.v[2] = 1;
            } else if (eqCiSlice(fname, "scalex")) {
                if (na != 1 or !argNumber(args[0], &a)) return abi.ERR_PARSE;
                fnv.kind = 2; fnv.v[0] = @floatCast(a); fnv.v[1] = 1; fnv.v[2] = 1;
            } else if (eqCiSlice(fname, "scaley")) {
                if (na != 1 or !argNumber(args[0], &a)) return abi.ERR_PARSE;
                fnv.kind = 2; fnv.v[0] = 1; fnv.v[1] = @floatCast(a); fnv.v[2] = 1;
            } else if (eqCiSlice(fname, "scalez")) {
                if (na != 1 or !argNumber(args[0], &a)) return abi.ERR_PARSE;
                fnv.kind = 2; fnv.v[0] = 1; fnv.v[1] = 1; fnv.v[2] = @floatCast(a);
            } else if (eqCiSlice(fname, "scale3d")) {
                if (na != 3) return abi.ERR_PARSE;
                if (!argNumber(args[0], &a) or !argNumber(args[1], &b) or !argNumber(args[2], &cc)) return abi.ERR_PARSE;
                fnv.kind = 2; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b); fnv.v[2] = @floatCast(cc);
            } else if (eqCiSlice(fname, "skew")) {
                if (na < 1 or na > 2) return abi.ERR_PARSE;
                if (!argAngle(args[0], &a)) return abi.ERR_PARSE;
                if (na == 2 and !argAngle(args[1], &b)) return abi.ERR_PARSE;
                fnv.kind = 3; fnv.v[0] = @floatCast(a); fnv.v[1] = @floatCast(b);
            } else if (eqCiSlice(fname, "skewx")) {
                if (na != 1 or !argAngle(args[0], &a)) return abi.ERR_PARSE;
                fnv.kind = 3; fnv.v[0] = @floatCast(a);
            } else if (eqCiSlice(fname, "skewy")) {
                if (na != 1 or !argAngle(args[0], &a)) return abi.ERR_PARSE;
                fnv.kind = 3; fnv.v[1] = @floatCast(a);
            } else if (eqCiSlice(fname, "perspective")) {
                if (na != 1 or !argLength(args[0], font, 0, &a)) return abi.ERR_PARSE;
                fnv.kind = 6; fnv.v[0] = @floatCast(a);
            } else if (eqCiSlice(fname, "matrix")) {
                if (na != 6) return abi.ERR_PARSE;
                fnv.kind = 7;
                for (0..6) |k| {
                    var v: f64 = 0;
                    if (!argNumber(args[k], &v)) return abi.ERR_PARSE;
                    fnv.v[k] = @floatCast(v);
                }
            } else if (eqCiSlice(fname, "rotate3d")) {
                if (na != 4) return abi.ERR_PARSE;
                var axis: [3]f64 = undefined;
                for (0..3) |k| if (!argNumber(args[k], &axis[k])) return abi.ERR_PARSE;
                var deg: f64 = 0;
                if (!argAngle(args[3], &deg)) return abi.ERR_PARSE;
                const alen = sqrt(axis[0] * axis[0] + axis[1] * axis[1] + axis[2] * axis[2]);
                var direct = identity();
                if (alen > 1e-12 and alen < 1.0e15) {
                    const x = axis[0] / alen;
                    const y = axis[1] / alen;
                    const z = axis[2] / alen;
                    const rad = deg * PI / 180.0;
                    const cs = cos(rad);
                    const sn = sin(rad);
                    const t = 1.0 - cs;
                    direct.m[0] = @floatCast(t * x * x + cs);
                    direct.m[1] = @floatCast(t * x * y - sn * z);
                    direct.m[2] = @floatCast(t * x * z + sn * y);
                    direct.m[4] = @floatCast(t * x * y + sn * z);
                    direct.m[5] = @floatCast(t * y * y + cs);
                    direct.m[6] = @floatCast(t * y * z - sn * x);
                    direct.m[8] = @floatCast(t * x * z - sn * y);
                    direct.m[9] = @floatCast(t * y * z + sn * x);
                    direct.m[10] = @floatCast(t * z * z + cs);
                }
                result = multiply(&result, &direct);
                fnv.kind = 8;
                fnv.v[0] = @floatCast(axis[0]);
                fnv.v[1] = @floatCast(axis[1]);
                fnv.v[2] = @floatCast(axis[2]);
                fnv.v[3] = @floatCast(deg);
                list[count] = fnv;
                count += 1;
                continue;
            } else if (eqCiSlice(fname, "matrix3d")) {
                if (na != 16) return abi.ERR_PARSE;
                var vals: [16]f64 = undefined;
                for (0..16) |k| if (!argNumber(args[k], &vals[k])) return abi.ERR_PARSE;
                var direct = identity();
                for (0..16) |k| {
                    const row = k % 4;
                    const col = k / 4;
                    direct.m[row * 4 + col] = @floatCast(vals[k]);
                }
                result = multiply(&result, &direct);
                if (count + 3 > 32) return abi.ERR_INVALID;
                list[count] = .{ .kind = 9, .v = .{ direct.m[0], direct.m[1], direct.m[2], direct.m[3], direct.m[4], direct.m[5] } };
                list[count + 1] = .{ .kind = 10, .v = .{ direct.m[6], direct.m[7], direct.m[8], direct.m[9], direct.m[10], direct.m[11] } };
                list[count + 2] = .{ .kind = 11, .v = .{ direct.m[12], direct.m[13], direct.m[14], direct.m[15], 0, 0 } };
                count += 3;
                continue;
            } else {
                return abi.ERR_PARSE;
            }
            list[count] = fnv;
            count += 1;
            const fm = fnMatrix(&fnv);
            result = multiply(&result, &fm);
        }
    }
    for (0..count) |ci| {
        for (0..6) |k| {
            const v = list[ci].v[k];
            if (v != v or v > 1.0e15 or v < -1.0e15) return abi.ERR_INVALID;
        }
    }
    for (0..16) |mi| {
        const v = result.m[mi];
        if (v != v or v > 1.0e15 or v < -1.0e15) return abi.ERR_INVALID;
    }
    if (transformCacheSlot(text, font_size, basis_x, basis_y)) |slot| {
        const n = c.strlen(text);
        const raw = c.malloc(n + 1);
        if (raw) |r| {
            const dup: [*:0]u8 = @ptrCast(r);
            _ = c.memcpy(dup, text, n + 1);
            if (slot.text) |old| c.free(@ptrCast(old));
            slot.* = .{ .text = dup, .font = if (font_size > 0) font_size else @as(f32, 16), .basis_x = basis_x, .basis_y = basis_y, .vw = g_transform_viewport_w, .vh = g_transform_viewport_h, .matrix = result, .count = count, .valid = true };
            for (0..count) |ci| slot.list[ci] = list[ci];
        }
    }
    if (out_matrix) |om| om.* = result;
    if (out_list) |ol| {
        if (count > list_cap) return abi.ERR_INVALID;
        for (0..count) |ci| ol[ci] = list[ci];
    }
    if (out_list_len) |oll| oll.* = count;
    return abi.OK;
}
export fn if_transform_parse_origin(s: ?[*:0]const u8, width: f32, height: f32, out_x: ?*f32, out_y: ?*f32, out_z: ?*f32) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const ox = out_x orelse return abi.ERR_INVALID;
    const oy = out_y orelse return abi.ERR_INVALID;
    const oz = out_z orelse return abi.ERR_INVALID;
    if (width != width or height != height or width > 1.0e12 or width < -1.0e12 or height > 1.0e12 or height < -1.0e12) return abi.ERR_INVALID;
    const whole = trimSlice(text[0..c.strlen(text)]);
    var args: [16][]const u8 = undefined;
    const na = splitArgs(whole, &args);
    if (na == 0 or na > 5) return abi.ERR_PARSE;
    var x: ?f64 = null;
    var y: ?f64 = null;
    var z: f64 = 0;
    var idx: usize = 0;
    while (idx < na) {
        const tok = args[idx];
        const is_x_kw = eqCiSlice(tok, "left") or eqCiSlice(tok, "right");
        const is_y_kw = eqCiSlice(tok, "top") or eqCiSlice(tok, "bottom");
        if (is_x_kw or is_y_kw) {
            var offset: f64 = 0;
            var consumed: usize = 1;
            if (idx + 1 < na) {
                var v: f64 = 0;
                const basis: f64 = if (is_x_kw) width else height;
                if (argLength(args[idx + 1], 16, basis, &v)) {
                    offset = v;
                    consumed = 2;
                }
            }
            if (eqCiSlice(tok, "left")) x = offset else if (eqCiSlice(tok, "right")) x = @as(f64, width) - offset else if (eqCiSlice(tok, "top")) y = offset else y = @as(f64, height) - offset;
            idx += consumed;
            continue;
        }
        if (eqCiSlice(tok, "center")) {
            if (x == null) x = width / 2.0 else if (y == null) y = height / 2.0 else return abi.ERR_PARSE;
            idx += 1;
            continue;
        }
        var v: f64 = 0;
        if (x != null and y != null) {
            if (!argLength(tok, 16, 0, &v)) return abi.ERR_PARSE;
            z = v;
        } else if (x == null) {
            if (!argLength(tok, 16, width, &v)) return abi.ERR_PARSE;
            x = v;
        } else {
            if (!argLength(tok, 16, height, &v)) return abi.ERR_PARSE;
            y = v;
        }
        idx += 1;
    }
    const fx = x orelse width / 2.0;
    const fy = y orelse height / 2.0;
    if (fx != fx or fy != fy or z != z or fx > 1.0e15 or fx < -1.0e15 or fy > 1.0e15 or fy < -1.0e15 or z > 1.0e15 or z < -1.0e15) return abi.ERR_INVALID;
    ox.* = @floatCast(fx);
    oy.* = @floatCast(fy);
    oz.* = @floatCast(z);
    return abi.OK;
}
export fn if_transform_with_origin(m: ?*const Matrix, origin_x: f32, origin_y: f32, origin_z: f32, out: ?*Matrix) callconv(.c) void {
    const mat = m orelse return;
    const o = out orelse return;
    var t1 = identity();
    var t2 = identity();
    if_matrix_translate(origin_x, origin_y, origin_z, &t1);
    if_matrix_translate(-origin_x, -origin_y, -origin_z, &t2);
    const tmp = multiply(&t1, mat);
    o.* = multiply(&tmp, &t2);
}
export fn if_transform_rect_bounds(m: ?*const Matrix, x: f32, y: f32, w: f32, h: f32, out_x: ?*f32, out_y: ?*f32, out_w: ?*f32, out_h: ?*f32) callconv(.c) void {
    const mat = m orelse return;
    const corners = [4][2]f32{ .{ x, y }, .{ x + w, y }, .{ x, y + h }, .{ x + w, y + h } };
    var min_x: f64 = 1e30;
    var min_y: f64 = 1e30;
    var max_x: f64 = -1e30;
    var max_y: f64 = -1e30;
    var have = false;
    for (corners) |cn| {
        if (cn[0] != cn[0] or cn[1] != cn[1] or cn[0] > 1.0e12 or cn[0] < -1.0e12 or cn[1] > 1.0e12 or cn[1] < -1.0e12) continue;
        var px: f32 = 0;
        var py: f32 = 0;
        var pz: f32 = 0;
        if_matrix_apply(mat, cn[0], cn[1], 0, &px, &py, &pz);
        if (px != px or py != py or px > 1.0e15 or px < -1.0e15 or py > 1.0e15 or py < -1.0e15) continue;
        have = true;
        if (px < min_x) min_x = px;
        if (py < min_y) min_y = py;
        if (px > max_x) max_x = px;
        if (py > max_y) max_y = py;
    }
    if (!have) {
        if (out_x) |o| o.* = 0;
        if (out_y) |o| o.* = 0;
        if (out_w) |o| o.* = 0;
        if (out_h) |o| o.* = 0;
        return;
    }
    if (out_x) |o| o.* = satComp(@floatCast(min_x));
    if (out_y) |o| o.* = satComp(@floatCast(min_y));
    if (out_w) |o| o.* = satComp(@floatCast(@max(0, max_x - min_x)));
    if (out_h) |o| o.* = satComp(@floatCast(@max(0, max_y - min_y)));
}
fn tokenizeParen(s: []const u8, tokens: *[16][]const u8) usize {
    var n: usize = 0;
    var i: usize = 0;
    while (i < s.len) {
        while (i < s.len and isSpace(s[i])) i += 1;
        if (i >= s.len) break;
        const start = i;
        var depth: i32 = 0;
        while (i < s.len and (depth > 0 or !isSpace(s[i]))) : (i += 1) {
            if (s[i] == '(') depth += 1;
            if (s[i] == ')') depth -= 1;
        }
        if (n >= 16) return 17;
        tokens[n] = s[start..i];
        n += 1;
    }
    return n;
}
fn splitTopCommas(s: []const u8, parts: *[16][]const u8) usize {
    return splitTopCommasCap(s, parts, 16);
}
fn splitTopCommasCap(s: []const u8, parts: [*][]const u8, cap: usize) usize {
    var n: usize = 0;
    var depth: i32 = 0;
    var start: usize = 0;
    var i: usize = 0;
    while (i <= s.len) : (i += 1) {
        if (i < s.len and s[i] == '(') depth += 1;
        if (i < s.len and s[i] == ')') depth -= 1;
        if (i == s.len or (s[i] == ',' and depth == 0)) {
            const part = trimSlice(s[start..i]);
            start = i + 1;
            if (part.len == 0) continue;
            if (n >= cap) return cap + 1;
            parts[n] = part;
            n += 1;
        }
    }
    return n;
}
export fn if_filter_parse(s: ?[*:0]const u8, font_size: f32, out: ?[*]Filter, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    const whole = trimSlice(text[0..c.strlen(text)]);
    len_ptr.* = 0;
    if (whole.len == 0 or eqCiSlice(whole, "none")) return abi.OK;
    var count: usize = 0;
    var i: usize = 0;
    while (i < whole.len) {
        while (i < whole.len and isSpace(whole[i])) i += 1;
        if (i >= whole.len) break;
        const name_start = i;
        while (i < whole.len and isIdent(whole[i])) i += 1;
        if (i == name_start) return abi.ERR_PARSE;
        const fname = whole[name_start..i];
        while (i < whole.len and isSpace(whole[i])) i += 1;
        if (i >= whole.len or whole[i] != '(') return abi.ERR_PARSE;
        const arg_start = i + 1;
        var depth: i32 = 1;
        i += 1;
        while (i < whole.len and depth > 0) : (i += 1) {
            if (whole[i] == '(') depth += 1;
            if (whole[i] == ')') depth -= 1;
        }
        if (depth != 0) return abi.ERR_PARSE;
        const arg_str = trimSlice(whole[arg_start .. i - 1]);
        var f = Filter{ .kind = 0, .amount = 0, .dx = 0, .dy = 0, .blur = 0, .color = 0x000000FF };
        const kinds = [_]struct { name: []const u8, kind: c_int, def: f64 }{
            .{ .name = "brightness", .kind = 1, .def = 1 }, .{ .name = "contrast", .kind = 2, .def = 1 },
            .{ .name = "grayscale", .kind = 3, .def = 1 }, .{ .name = "sepia", .kind = 4, .def = 1 },
            .{ .name = "invert", .kind = 6, .def = 1 }, .{ .name = "opacity", .kind = 7, .def = 1 },
            .{ .name = "saturate", .kind = 8, .def = 1 },
        };
        var handled = false;
        for (kinds) |e| {
            if (eqCiSlice(fname, e.name)) {
                var v: f64 = e.def;
                if (arg_str.len > 0 and !argNumber(arg_str, &v)) return abi.ERR_PARSE;
                if (v < 0) return abi.ERR_PARSE;
                f.kind = e.kind;
                f.amount = @floatCast(v);
                handled = true;
            }
        }
        if (!handled and eqCiSlice(fname, "blur")) {
            var v: f64 = 0;
            if (arg_str.len > 0 and !argLength(arg_str, font, 0, &v)) return abi.ERR_PARSE;
            if (v < 0) return abi.ERR_PARSE;
            f.kind = 0;
            f.amount = @floatCast(v);
            handled = true;
        }
        if (!handled and eqCiSlice(fname, "hue-rotate")) {
            var v: f64 = 0;
            if (arg_str.len > 0 and !argAngle(arg_str, &v)) return abi.ERR_PARSE;
            f.kind = 5;
            f.amount = @floatCast(v);
            handled = true;
        }
        if (!handled and eqCiSlice(fname, "drop-shadow")) {
            var tokens: [16][]const u8 = undefined;
            const nt = tokenizeParen(arg_str, &tokens);
            if (nt > 16) return abi.ERR_PARSE;
            var lengths: [3]f64 = .{ 0, 0, 0 };
            var nl: usize = 0;
            for (tokens[0..nt]) |tok| {
                var col: u32 = 0;
                if (parseColorSlice(tok, &col)) {
                    f.color = col;
                    continue;
                }
                var v: f64 = 0;
                if (!argLength(tok, font, 0, &v)) return abi.ERR_PARSE;
                if (nl >= 3) return abi.ERR_PARSE;
                lengths[nl] = v;
                nl += 1;
            }
            if (nl < 2) return abi.ERR_PARSE;
            f.kind = 9;
            f.dx = @floatCast(lengths[0]);
            f.dy = @floatCast(lengths[1]);
            f.blur = @floatCast(if (nl > 2) @max(0, lengths[2]) else 0);
            handled = true;
        }
        if (!handled) return abi.ERR_PARSE;
        if (out) |arr| {
            if (count >= cap) return abi.ERR_INVALID;
            arr[count] = f;
        }
        count += 1;
    }
    len_ptr.* = count;
    return abi.OK;
}
fn applyMatrixPixel(r: *f64, g: *f64, b: *f64, m: [9]f64, amt: f64) void {
    const nr = r.* + ((m[0] * r.* + m[1] * g.* + m[2] * b.*) - r.*) * amt;
    const ng = g.* + ((m[3] * r.* + m[4] * g.* + m[5] * b.*) - g.*) * amt;
    const nb = b.* + ((m[6] * r.* + m[7] * g.* + m[8] * b.*) - b.*) * amt;
    r.* = nr;
    g.* = ng;
    b.* = nb;
}
fn filterPixel(f: *const Filter, rgba: u32) u32 {
    var r: f64 = @floatFromInt((rgba >> 24) & 0xFF);
    var g: f64 = @floatFromInt((rgba >> 16) & 0xFF);
    var b: f64 = @floatFromInt((rgba >> 8) & 0xFF);
    var a: f64 = @floatFromInt(rgba & 0xFF);
    const amt: f64 = if (f.amount != f.amount) 0 else if (f.amount > 1.0e6) 1.0e6 else if (f.amount < -1.0e6) -1.0e6 else f.amount;
    switch (f.kind) {
        1 => { r *= amt; g *= amt; b *= amt; },
        2 => {
            r = (r - 127.5) * amt + 127.5;
            g = (g - 127.5) * amt + 127.5;
            b = (b - 127.5) * amt + 127.5;
        },
        3 => applyMatrixPixel(&r, &g, &b, .{ 0.2126, 0.7152, 0.0722, 0.2126, 0.7152, 0.0722, 0.2126, 0.7152, 0.0722 }, clamp01(amt)),
        4 => applyMatrixPixel(&r, &g, &b, .{ 0.393, 0.769, 0.189, 0.349, 0.686, 0.168, 0.272, 0.534, 0.131 }, clamp01(amt)),
        5 => {
            const rad = amt * PI / 180.0;
            const cs = cos(rad);
            const sn = sin(rad);
            const m = [9]f64{
                0.213 + cs * 0.787 - sn * 0.213, 0.715 - cs * 0.715 - sn * 0.715, 0.072 - cs * 0.072 + sn * 0.928,
                0.213 - cs * 0.213 + sn * 0.143, 0.715 + cs * 0.285 + sn * 0.140, 0.072 - cs * 0.072 - sn * 0.283,
                0.213 - cs * 0.213 - sn * 0.787, 0.715 - cs * 0.715 + sn * 0.715, 0.072 + cs * 0.928 + sn * 0.072,
            };
            const nr = m[0] * r + m[1] * g + m[2] * b;
            const ng = m[3] * r + m[4] * g + m[5] * b;
            const nb = m[6] * r + m[7] * g + m[8] * b;
            r = nr; g = ng; b = nb;
        },
        6 => {
            const k = clamp01(amt);
            r += (255 - 2 * r) * k;
            g += (255 - 2 * g) * k;
            b += (255 - 2 * b) * k;
        },
        7 => { a *= clamp01(amt); },
        8 => {
            const m = [9]f64{
                0.213 + 0.787 * amt, 0.715 - 0.715 * amt, 0.072 - 0.072 * amt,
                0.213 - 0.213 * amt, 0.715 + 0.285 * amt, 0.072 - 0.072 * amt,
                0.213 - 0.213 * amt, 0.715 - 0.715 * amt, 0.072 + 0.928 * amt,
            };
            const nr = m[0] * r + m[1] * g + m[2] * b;
            const ng = m[3] * r + m[4] * g + m[5] * b;
            const nb = m[6] * r + m[7] * g + m[8] * b;
            r = nr; g = ng; b = nb;
        },
        else => {},
    }
    return (clamp255(r) << 24) | (clamp255(g) << 16) | (clamp255(b) << 8) | clamp255(a);
}
export fn if_filter_apply_pixel(filters: ?[*]const Filter, len: usize, rgba: u32) callconv(.c) u32 {
    const arr = filters orelse return rgba;
    var result = rgba;
    for (0..len) |i| {
        if (arr[i].kind == 0 or arr[i].kind == 9) continue;
        result = filterPixel(&arr[i], result);
    }
    return result;
}
fn allocF32(n: usize) ?[*]f32 {
    const raw = c.calloc(if (n == 0) 1 else n, @sizeOf(f32)) orelse return null;
    return @ptrCast(@alignCast(raw));
}
fn blurAlpha(src: [*]const f32, w: usize, h: usize, sigma: f64, dst: [*]f32) bool {
    return blurAlphaRegion(src, w, h, sigma, dst, 0, 0, w, h);
}
fn blurAlphaRegion(src: [*]const f32, w: usize, h: usize, sigma: f64, dst: [*]f32, rx0_in: usize, ry0_in: usize, rx1_in: usize, ry1_in: usize) bool {
    const rx0 = @min(rx0_in, w);
    const ry0 = @min(ry0_in, h);
    const rx1 = @min(@max(rx1_in, rx0), w);
    const ry1 = @min(@max(ry1_in, ry0), h);
    if (rx0 >= rx1 or ry0 >= ry1) return true;
    if (!(sigma > 0.01)) {
        for (ry0..ry1) |y| _ = c.memcpy(dst + y * w + rx0, src + y * w + rx0, (rx1 - rx0) * @sizeOf(f32));
        return true;
    }
    var radius_f = floor(3 * sigma + 0.5);
    if (radius_f < 1) radius_f = 1;
    if (radius_f > 256) radius_f = 256;
    const radius: usize = @intFromFloat(radius_f);
    const tmp_w = rx1 - rx0;
    const hy0 = if (ry0 > radius) ry0 - radius else 0;
    const hy1 = @min(h, ry1 + radius);
    const tmp = allocF32(tmp_w * (hy1 - hy0)) orelse return false;
    defer c.free(tmp);
    const step: usize = if (radius > 32) (radius + 31) / 32 else 1;
    var offsets: [80]i64 = undefined;
    var weights: [80]f64 = undefined;
    var ntap: usize = 0;
    var ksum: f64 = 0;
    var off: i64 = -@as(i64, @intCast(radius));
    while (true) {
        const d: f64 = @floatFromInt(off);
        const kv = exp(-(d * d) / (2 * sigma * sigma));
        offsets[ntap] = off;
        weights[ntap] = kv;
        ntap += 1;
        ksum += kv;
        if (off >= @as(i64, @intCast(radius))) break;
        off += @intCast(step);
        if (off > @as(i64, @intCast(radius))) off = @intCast(radius);
    }
    for (0..ntap) |i| weights[i] /= ksum;
    for (hy0..hy1) |y| {
        for (rx0..rx1) |x| {
            var sum: f64 = 0;
            for (0..ntap) |ki| {
                const sx: i64 = @as(i64, @intCast(x)) + offsets[ki];
                if (sx >= 0 and sx < @as(i64, @intCast(w))) sum += weights[ki] * src[y * w + @as(usize, @intCast(sx))];
            }
            tmp[(y - hy0) * tmp_w + (x - rx0)] = @floatCast(sum);
        }
    }
    for (ry0..ry1) |y| {
        for (rx0..rx1) |x| {
            var sum: f64 = 0;
            for (0..ntap) |ki| {
                const sy: i64 = @as(i64, @intCast(y)) + offsets[ki];
                if (sy >= 0 and sy < @as(i64, @intCast(h))) sum += weights[ki] * tmp[(@as(usize, @intCast(sy)) - hy0) * tmp_w + (x - rx0)];
            }
            dst[y * w + x] = @floatCast(sum);
        }
    }
    return true;
}
fn blendOver(dst: u32, sr: f64, sg: f64, sb: f64, sa: f64) u32 {
    const da: f64 = @floatFromInt(dst & 0xFF);
    const s_alpha = clamp01(sa / 255.0);
    const d_alpha = da / 255.0;
    const out_a = s_alpha + d_alpha * (1 - s_alpha);
    if (out_a <= 0.0001) return 0;
    var ch: [3]u32 = undefined;
    const src = [3]f64{ sr, sg, sb };
    for (0..3) |i| {
        const shift: u5 = @intCast(24 - 8 * i);
        const dv: f64 = @floatFromInt((dst >> shift) & 0xFF);
        const v = (src[i] * s_alpha + dv * d_alpha * (1 - s_alpha)) / out_a;
        ch[i] = clamp255(v);
    }
    return (ch[0] << 24) | (ch[1] << 16) | (ch[2] << 8) | clamp255(out_a * 255);
}
fn blurRadius(sigma: f64) usize {
    if (!(sigma > 0.01)) return 0;
    var radius_f = floor(3 * sigma + 0.5);
    if (radius_f < 1) radius_f = 1;
    if (radius_f > 256) radius_f = 256;
    return @intFromFloat(radius_f);
}
fn alphaBBox(pixels: [*]const u32, w: usize, h: usize, out: *[4]usize) bool {
    var x0: usize = w;
    var y0: usize = h;
    var x1: usize = 0;
    var y1: usize = 0;
    for (0..h) |y| {
        for (0..w) |x| {
            if ((pixels[y * w + x] & 0xFF) == 0) continue;
            if (x < x0) x0 = x;
            if (y < y0) y0 = y;
            if (x + 1 > x1) x1 = x + 1;
            if (y + 1 > y1) y1 = y + 1;
        }
    }
    if (x1 == 0) return false;
    out.* = .{ x0, y0, x1, y1 };
    return true;
}
fn blurImage(pixels: [*]u32, w: usize, h: usize, sigma: f64) bool {
    if (!(sigma > 0.01)) return true;
    var bbox: [4]usize = undefined;
    if (!alphaBBox(pixels, w, h, &bbox)) {
        for (0..w * h) |i| pixels[i] = 0;
        return true;
    }
    const radius = blurRadius(sigma);
    const rx0 = if (bbox[0] > radius) bbox[0] - radius else 0;
    const ry0 = if (bbox[1] > radius) bbox[1] - radius else 0;
    const rx1 = @min(w, bbox[2] + radius);
    const ry1 = @min(h, bbox[3] + radius);
    const rw = rx1 - rx0;
    const rh = ry1 - ry0;
    const channels = allocF32(rw * rh * 4) orelse return false;
    defer c.free(channels);
    const blurred = allocF32(rw * rh) orelse return false;
    defer c.free(blurred);
    const plane = allocF32(rw * rh) orelse return false;
    defer c.free(plane);
    for (ry0..ry1) |y| {
        for (rx0..rx1) |x| {
            const li = (y - ry0) * rw + (x - rx0);
            const px = pixels[y * w + x];
            const a: f64 = @floatFromInt(px & 0xFF);
            channels[li * 4 + 0] = @floatCast(@as(f64, @floatFromInt((px >> 24) & 0xFF)) * a / 255.0);
            channels[li * 4 + 1] = @floatCast(@as(f64, @floatFromInt((px >> 16) & 0xFF)) * a / 255.0);
            channels[li * 4 + 2] = @floatCast(@as(f64, @floatFromInt((px >> 8) & 0xFF)) * a / 255.0);
            channels[li * 4 + 3] = @floatCast(a);
        }
    }
    for (0..4) |ch| {
        for (0..rw * rh) |li| plane[li] = channels[li * 4 + ch];
        if (!blurAlphaRegion(plane, rw, rh, sigma, blurred, 0, 0, rw, rh)) return false;
        for (0..rw * rh) |li| channels[li * 4 + ch] = blurred[li];
    }
    for (0..h) |y| {
        for (0..w) |x| {
            const i = y * w + x;
            if (x < rx0 or x >= rx1 or y < ry0 or y >= ry1) {
                pixels[i] = 0;
                continue;
            }
            const li = (y - ry0) * rw + (x - rx0);
            const a: f64 = channels[li * 4 + 3];
            if (a <= 0.01) {
                pixels[i] = 0;
            } else {
                const r = @as(f64, channels[li * 4 + 0]) * 255.0 / a;
                const g = @as(f64, channels[li * 4 + 1]) * 255.0 / a;
                const b = @as(f64, channels[li * 4 + 2]) * 255.0 / a;
                pixels[i] = (clamp255(r) << 24) | (clamp255(g) << 16) | (clamp255(b) << 8) | clamp255(a);
            }
        }
    }
    return true;
}
export fn if_filter_apply_image(filters: ?[*]const Filter, len: usize, pixels: ?[*]u32, width: c_int, height: c_int) callconv(.c) c_int {
    const arr = filters orelse return abi.ERR_INVALID;
    const px = pixels orelse return abi.ERR_INVALID;
    if (width <= 0 or height <= 0) return abi.ERR_INVALID;
    const w: usize = @intCast(width);
    const h: usize = @intCast(height);
    if (w > 67108864 / h) return abi.ERR_INVALID;
    for (0..len) |i| {
        const f = &arr[i];
        if (f.kind == 0) {
            if (!blurImage(px, w, h, f.amount)) return abi.ERR_OOM;
        } else if (f.kind == 9) {
            var bbox: [4]usize = .{ 0, 0, w, h };
            const has_alpha = alphaBBox(px, w, h, &bbox);
            const ds_radius = blurRadius(@as(f64, f.blur) / 2.0);
            const dx_i: i64 = if (f.dx != f.dx) 0 else if (f.dx > 100000) 100000 else if (f.dx < -100000) -100000 else @intFromFloat(floor(@as(f64, f.dx)));
            const dy_i: i64 = if (f.dy != f.dy) 0 else if (f.dy > 100000) 100000 else if (f.dy < -100000) -100000 else @intFromFloat(floor(@as(f64, f.dy)));
            const sh_x0: usize = if (!has_alpha) w else @intCast(@max(0, @min(@as(i64, @intCast(w)), @as(i64, @intCast(bbox[0])) + dx_i - 1 - @as(i64, @intCast(ds_radius)))));
            const sh_y0: usize = if (!has_alpha) h else @intCast(@max(0, @min(@as(i64, @intCast(h)), @as(i64, @intCast(bbox[1])) + dy_i - 1 - @as(i64, @intCast(ds_radius)))));
            const sh_x1: usize = if (!has_alpha) w else @intCast(@max(0, @min(@as(i64, @intCast(w)), @as(i64, @intCast(bbox[2])) + dx_i + 2 + @as(i64, @intCast(ds_radius)))));
            const sh_y1: usize = if (!has_alpha) h else @intCast(@max(0, @min(@as(i64, @intCast(h)), @as(i64, @intCast(bbox[3])) + dy_i + 2 + @as(i64, @intCast(ds_radius)))));
            const un_x0 = @min(bbox[0], sh_x0);
            const un_y0 = @min(bbox[1], sh_y0);
            const un_x1 = @max(bbox[2], sh_x1);
            const un_y1 = @max(bbox[3], sh_y1);
            const sh_w = if (sh_x1 > sh_x0) sh_x1 - sh_x0 else 1;
            const sh_h = if (sh_y1 > sh_y0) sh_y1 - sh_y0 else 1;
            const shifted = allocF32(sh_w * sh_h) orelse return abi.ERR_OOM;
            defer c.free(shifted);
            const blurred = allocF32(sh_w * sh_h) orelse return abi.ERR_OOM;
            defer c.free(blurred);
            for (sh_y0..sh_y1) |y| {
                for (sh_x0..sh_x1) |x| {
                    const sx = clampF(@as(f64, @floatFromInt(x)) - f.dx, -2.0, @floatFromInt(w));
                    const sy = clampF(@as(f64, @floatFromInt(y)) - f.dy, -2.0, @floatFromInt(h));
                    const x0: i64 = @intFromFloat(floor(sx));
                    const y0: i64 = @intFromFloat(floor(sy));
                    const tx = sx - @as(f64, @floatFromInt(x0));
                    const ty = sy - @as(f64, @floatFromInt(y0));
                    var acc: f64 = 0;
                    for (0..2) |oy| {
                        for (0..2) |ox| {
                            const gx = x0 + @as(i64, @intCast(ox));
                            const gy = y0 + @as(i64, @intCast(oy));
                            if (gx < 0 or gy < 0 or gx >= @as(i64, @intCast(w)) or gy >= @as(i64, @intCast(h))) continue;
                            const weight = (if (ox == 0) 1 - tx else tx) * (if (oy == 0) 1 - ty else ty);
                            acc += weight * @as(f64, @floatFromInt(px[@as(usize, @intCast(gy)) * w + @as(usize, @intCast(gx))] & 0xFF));
                        }
                    }
                    shifted[(y - sh_y0) * sh_w + (x - sh_x0)] = @floatCast(acc);
                }
            }
            if (sh_x1 > sh_x0 and sh_y1 > sh_y0 and !blurAlphaRegion(shifted, sh_w, sh_h, @as(f64, f.blur) / 2.0, blurred, 0, 0, sh_w, sh_h)) return abi.ERR_OOM;
            const sr: f64 = @floatFromInt((f.color >> 24) & 0xFF);
            const sg: f64 = @floatFromInt((f.color >> 16) & 0xFF);
            const sb: f64 = @floatFromInt((f.color >> 8) & 0xFF);
            const sa: f64 = @floatFromInt(f.color & 0xFF);
            for (0..h) |y| {
                for (0..w) |x| {
                    const k = y * w + x;
                    if (!has_alpha or x < un_x0 or x >= un_x1 or y < un_y0 or y >= un_y1) {
                        px[k] = 0;
                        continue;
                    }
                    const shadow_a = (if (x >= sh_x0 and x < sh_x1 and y >= sh_y0 and y < sh_y1) @as(f64, blurred[(y - sh_y0) * sh_w + (x - sh_x0)]) else 0) * sa / 255.0;
                    const shadow_px = (clamp255(sr) << 24) | (clamp255(sg) << 16) | (clamp255(sb) << 8) | clamp255(shadow_a);
                    const orig = px[k];
                    const oa: f64 = @floatFromInt(orig & 0xFF);
                    px[k] = blendOver(shadow_px, @floatFromInt((orig >> 24) & 0xFF), @floatFromInt((orig >> 16) & 0xFF), @floatFromInt((orig >> 8) & 0xFF), oa);
                }
            }
        } else {
            for (0..w * h) |k| px[k] = filterPixel(f, px[k]);
        }
    }
    return abi.OK;
}
fn expand4(vals: [4]f64, n: usize, out: *[4]f64) void {
    if (n == 1) {
        out.* = .{ vals[0], vals[0], vals[0], vals[0] };
    } else if (n == 2) {
        out.* = .{ vals[0], vals[1], vals[0], vals[1] };
    } else if (n == 3) {
        out.* = .{ vals[0], vals[1], vals[2], vals[1] };
    } else {
        out.* = vals;
    }
}
export fn if_border_radius_parse(s: ?[*:0]const u8, font_size: f32, width: f32, height: f32, out: ?*BorderRadius) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    const whole = trimSlice(text[0..c.strlen(text)]);
    var horiz = whole;
    var vert: ?[]const u8 = null;
    for (whole, 0..) |ch, i| {
        if (ch == '/') {
            horiz = trimSlice(whole[0..i]);
            vert = trimSlice(whole[i + 1 ..]);
            break;
        }
    }
    var h_tokens: [16][]const u8 = undefined;
    const nh = tokenizeParen(horiz, &h_tokens);
    if (nh == 0 or nh > 4) return abi.ERR_PARSE;
    var h_vals: [4]f64 = .{ 0, 0, 0, 0 };
    for (0..nh) |i| {
        if (!argLength(h_tokens[i], font, width, &h_vals[i])) return abi.ERR_PARSE;
        if (h_vals[i] < 0) return abi.ERR_PARSE;
    }
    var hx: [4]f64 = undefined;
    expand4(h_vals, nh, &hx);
    var vy: [4]f64 = undefined;
    if (vert) |vs| {
        var v_tokens: [16][]const u8 = undefined;
        const nv = tokenizeParen(vs, &v_tokens);
        if (nv == 0 or nv > 4) return abi.ERR_PARSE;
        var v_vals: [4]f64 = .{ 0, 0, 0, 0 };
        for (0..nv) |i| {
            if (!argLength(v_tokens[i], font, height, &v_vals[i])) return abi.ERR_PARSE;
            if (v_vals[i] < 0) return abi.ERR_PARSE;
        }
        expand4(v_vals, nv, &vy);
    } else {
        for (0..4) |i| {
            var v: f64 = 0;
            if (!argLength(h_tokens[if (nh == 1) 0 else if (nh == 2) i % 2 else if (nh == 3) (if (i == 3) 1 else i) else i], font, height, &v)) return abi.ERR_PARSE;
            vy[i] = v;
        }
    }
    var scale: f64 = 1;
    if (width > 0) {
        if (hx[0] + hx[1] > width) scale = @min(scale, width / (hx[0] + hx[1]));
        if (hx[3] + hx[2] > width) scale = @min(scale, width / (hx[3] + hx[2]));
    }
    if (height > 0) {
        if (vy[0] + vy[3] > height) scale = @min(scale, height / (vy[0] + vy[3]));
        if (vy[1] + vy[2] > height) scale = @min(scale, height / (vy[1] + vy[2]));
    }
    o.tl_x = @floatCast(hx[0] * scale);
    o.tl_y = @floatCast(vy[0] * scale);
    o.tr_x = @floatCast(hx[1] * scale);
    o.tr_y = @floatCast(vy[1] * scale);
    o.br_x = @floatCast(hx[2] * scale);
    o.br_y = @floatCast(vy[2] * scale);
    o.bl_x = @floatCast(hx[3] * scale);
    o.bl_y = @floatCast(vy[3] * scale);
    return abi.OK;
}
fn radiusContains(r: *const BorderRadius, w: f64, h: f64, x: f64, y: f64) bool {
    if (x < 0 or y < 0 or x > w or y > h) return false;
    if (x < r.tl_x and y < r.tl_y) {
        if (r.tl_x <= 0 or r.tl_y <= 0) return true;
        const dx = (x - r.tl_x) / r.tl_x;
        const dy = (y - r.tl_y) / r.tl_y;
        return dx * dx + dy * dy <= 1;
    }
    if (x > w - r.tr_x and y < r.tr_y) {
        if (r.tr_x <= 0 or r.tr_y <= 0) return true;
        const dx = (x - (w - r.tr_x)) / r.tr_x;
        const dy = (y - r.tr_y) / r.tr_y;
        return dx * dx + dy * dy <= 1;
    }
    if (x > w - r.br_x and y > h - r.br_y) {
        if (r.br_x <= 0 or r.br_y <= 0) return true;
        const dx = (x - (w - r.br_x)) / r.br_x;
        const dy = (y - (h - r.br_y)) / r.br_y;
        return dx * dx + dy * dy <= 1;
    }
    if (x < r.bl_x and y > h - r.bl_y) {
        if (r.bl_x <= 0 or r.bl_y <= 0) return true;
        const dx = (x - r.bl_x) / r.bl_x;
        const dy = (y - (h - r.bl_y)) / r.bl_y;
        return dx * dx + dy * dy <= 1;
    }
    return true;
}
export fn if_border_radius_contains(radius: ?*const BorderRadius, width: f32, height: f32, x: f32, y: f32) callconv(.c) bool {
    const r = radius orelse return false;
    return radiusContains(r, width, height, x, y);
}
export fn if_border_radius_coverage(radius: ?*const BorderRadius, width: f32, height: f32, x: f32, y: f32) callconv(.c) f32 {
    const r = radius orelse return 0;
    var inside: usize = 0;
    for (0..4) |j| {
        for (0..4) |i| {
            const px = @as(f64, x) + (@as(f64, @floatFromInt(i)) + 0.5) / 4.0;
            const py = @as(f64, y) + (@as(f64, @floatFromInt(j)) + 0.5) / 4.0;
            if (radiusContains(r, width, height, px, py)) inside += 1;
        }
    }
    return @floatCast(@as(f64, @floatFromInt(inside)) / 16.0);
}
fn clipLo(v: f64, limit: i64) i64 {
    if (!(v > 0)) return 0;
    if (v >= @as(f64, @floatFromInt(limit))) return limit;
    return @intFromFloat(floor(v));
}
fn clipHi(v: f64, limit: i64) i64 {
    if (!(v >= 0)) return -1;
    if (v >= @as(f64, @floatFromInt(limit))) return limit - 1;
    return @intFromFloat(floor(v));
}
export fn if_paint_rounded_rect(pixels: ?[*]u32, fb_width: c_int, fb_height: c_int, x: f32, y: f32, w: f32, h: f32, radius: ?*const BorderRadius, color: u32) callconv(.c) c_int {
    const px = pixels orelse return abi.ERR_INVALID;
    const r = radius orelse return abi.ERR_INVALID;
    if (fb_width <= 0 or fb_height <= 0 or !(w > 0) or !(h > 0) or x != x or y != y) return abi.ERR_INVALID;
    const sr: f64 = @floatFromInt((color >> 24) & 0xFF);
    const sg: f64 = @floatFromInt((color >> 16) & 0xFF);
    const sb: f64 = @floatFromInt((color >> 8) & 0xFF);
    const sa: f64 = @floatFromInt(color & 0xFF);
    var py: i64 = clipLo(y, fb_height);
    const y_end: i64 = clipHi(@as(f64, y) + h, fb_height);
    const x_start: i64 = clipLo(x, fb_width);
    const x_end: i64 = clipHi(@as(f64, x) + w, fb_width);
    while (py <= y_end) : (py += 1) {
        var pxx: i64 = x_start;
        while (pxx <= x_end) : (pxx += 1) {
            const cov = if_border_radius_coverage(r, w, h, @floatCast(@as(f64, @floatFromInt(pxx)) - x), @floatCast(@as(f64, @floatFromInt(py)) - y));
            if (cov <= 0) continue;
            const idx: usize = @intCast(py * fb_width + pxx);
            px[idx] = blendOver(px[idx], sr, sg, sb, sa * cov);
        }
    }
    return abi.OK;
}
export fn if_box_shadow_parse(s: ?[*:0]const u8, font_size: f32, out: ?[*]BoxShadow, cap: usize, out_len: ?*usize) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const len_ptr = out_len orelse return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    const whole = trimSlice(text[0..c.strlen(text)]);
    len_ptr.* = 0;
    if (whole.len == 0 or eqCiSlice(whole, "none")) return abi.OK;
    var parts: [16][]const u8 = undefined;
    const np = splitTopCommas(whole, &parts);
    if (np > 16) return abi.ERR_INVALID;
    for (0..np) |pi| {
        var shadow = BoxShadow{ .dx = 0, .dy = 0, .blur = 0, .spread = 0, .color = 0x000000FF, .inset = false };
        var tokens: [16][]const u8 = undefined;
        const nt = tokenizeParen(parts[pi], &tokens);
        if (nt > 16) return abi.ERR_PARSE;
        var lengths: [4]f64 = .{ 0, 0, 0, 0 };
        var nl: usize = 0;
        for (tokens[0..nt]) |tok| {
            if (eqCiSlice(tok, "inset")) {
                shadow.inset = true;
                continue;
            }
            var col: u32 = 0;
            if (parseColorSlice(tok, &col)) {
                shadow.color = col;
                continue;
            }
            var v: f64 = 0;
            if (!argLength(tok, font, 0, &v)) return abi.ERR_PARSE;
            if (nl >= 4) return abi.ERR_PARSE;
            lengths[nl] = v;
            nl += 1;
        }
        if (nl < 2) return abi.ERR_PARSE;
        if (nl > 2 and lengths[2] < 0) return abi.ERR_PARSE;
        shadow.dx = @floatCast(lengths[0]);
        shadow.dy = @floatCast(lengths[1]);
        shadow.blur = @floatCast(if (nl > 2) lengths[2] else 0);
        shadow.spread = @floatCast(if (nl > 3) lengths[3] else 0);
        if (out) |arr| {
            if (pi >= cap) return abi.ERR_INVALID;
            arr[pi] = shadow;
        }
    }
    len_ptr.* = np;
    return abi.OK;
}
export fn if_paint_box_shadow(pixels: ?[*]u32, fb_width: c_int, fb_height: c_int, x: f32, y: f32, w: f32, h: f32, radius: ?*const BorderRadius, shadow: ?*const BoxShadow) callconv(.c) c_int {
    const px = pixels orelse return abi.ERR_INVALID;
    const r = radius orelse return abi.ERR_INVALID;
    const sh = shadow orelse return abi.ERR_INVALID;
    if (fb_width <= 0 or fb_height <= 0 or !(w > 0) or !(h > 0) or x != x or y != y or sh.dx != sh.dx or sh.dy != sh.dy or sh.blur != sh.blur or sh.spread != sh.spread) return abi.ERR_INVALID;
    const fw: usize = @intCast(fb_width);
    const fh: usize = @intCast(fb_height);
    if (fw > 67108864 / fh) return abi.ERR_INVALID;
    const mask = allocF32(fw * fh) orelse return abi.ERR_OOM;
    defer c.free(mask);
    const blurred = allocF32(fw * fh) orelse return abi.ERR_OOM;
    defer c.free(blurred);
    if (!sh.inset) {
        const sx = @as(f64, x) + sh.dx - sh.spread;
        const sy = @as(f64, y) + sh.dy - sh.spread;
        const sw = @as(f64, w) + 2 * @as(f64, sh.spread);
        const shh = @as(f64, h) + 2 * @as(f64, sh.spread);
        if (sw <= 0 or shh <= 0) return abi.OK;
        var sr = r.*;
        sr.tl_x = @floatCast(@max(0, @as(f64, r.tl_x) + sh.spread));
        sr.tl_y = @floatCast(@max(0, @as(f64, r.tl_y) + sh.spread));
        sr.tr_x = @floatCast(@max(0, @as(f64, r.tr_x) + sh.spread));
        sr.tr_y = @floatCast(@max(0, @as(f64, r.tr_y) + sh.spread));
        sr.br_x = @floatCast(@max(0, @as(f64, r.br_x) + sh.spread));
        sr.br_y = @floatCast(@max(0, @as(f64, r.br_y) + sh.spread));
        sr.bl_x = @floatCast(@max(0, @as(f64, r.bl_x) + sh.spread));
        sr.bl_y = @floatCast(@max(0, @as(f64, r.bl_y) + sh.spread));
        const my0: usize = @intCast(clipLo(sy, fb_height));
        const my1: i64 = clipHi(sy + shh, fb_height);
        const mx0: usize = @intCast(clipLo(sx, fb_width));
        const mx1: i64 = clipHi(sx + sw, fb_width);
        var pyi: i64 = @intCast(my0);
        while (pyi <= my1) : (pyi += 1) {
            const py: usize = @intCast(pyi);
            var pxxi: i64 = @intCast(mx0);
            while (pxxi <= mx1) : (pxxi += 1) {
                const pxx: usize = @intCast(pxxi);
                var cov: f32 = 0;
                for (0..2) |sy2| {
                    for (0..2) |sx2| {
                        const cx = @as(f64, @floatFromInt(pxx)) + 0.25 + @as(f64, @floatFromInt(sx2)) * 0.5;
                        const cy = @as(f64, @floatFromInt(py)) + 0.25 + @as(f64, @floatFromInt(sy2)) * 0.5;
                        if (radiusContains(&sr, sw, shh, cx - sx, cy - sy)) cov += 0.25;
                    }
                }
                mask[py * fw + pxx] = cov;
            }
        }
    } else {
        const ix = @as(f64, x) + sh.dx + sh.spread;
        const iy = @as(f64, y) + sh.dy + sh.spread;
        const iw = @as(f64, w) - 2 * @as(f64, sh.spread);
        const ih = @as(f64, h) - 2 * @as(f64, sh.spread);
        var ir = r.*;
        ir.tl_x = @floatCast(@max(0, @as(f64, r.tl_x) - sh.spread));
        ir.tl_y = @floatCast(@max(0, @as(f64, r.tl_y) - sh.spread));
        ir.tr_x = @floatCast(@max(0, @as(f64, r.tr_x) - sh.spread));
        ir.tr_y = @floatCast(@max(0, @as(f64, r.tr_y) - sh.spread));
        ir.br_x = @floatCast(@max(0, @as(f64, r.br_x) - sh.spread));
        ir.br_y = @floatCast(@max(0, @as(f64, r.br_y) - sh.spread));
        ir.bl_x = @floatCast(@max(0, @as(f64, r.bl_x) - sh.spread));
        ir.bl_y = @floatCast(@max(0, @as(f64, r.bl_y) - sh.spread));
        const my0: usize = @intCast(clipLo(y, fb_height));
        const my1: i64 = clipHi(@as(f64, y) + h, fb_height);
        const mx0: usize = @intCast(clipLo(x, fb_width));
        const mx1: i64 = clipHi(@as(f64, x) + w, fb_width);
        var pyi: i64 = @intCast(my0);
        while (pyi <= my1) : (pyi += 1) {
            const py: usize = @intCast(pyi);
            var pxxi: i64 = @intCast(mx0);
            while (pxxi <= mx1) : (pxxi += 1) {
                const pxx: usize = @intCast(pxxi);
                var cov: f32 = 0;
                for (0..2) |sy2| {
                    for (0..2) |sx2| {
                        const cx = @as(f64, @floatFromInt(pxx)) + 0.25 + @as(f64, @floatFromInt(sx2)) * 0.5;
                        const cy = @as(f64, @floatFromInt(py)) + 0.25 + @as(f64, @floatFromInt(sy2)) * 0.5;
                        if (!radiusContains(r, w, h, cx - x, cy - y)) continue;
                        const inside_inner = iw > 0 and ih > 0 and radiusContains(&ir, iw, ih, cx - ix, cy - iy);
                        if (!inside_inner) cov += 0.25;
                    }
                }
                mask[py * fw + pxx] = cov;
            }
        }
    }
    const sr: f64 = @floatFromInt((sh.color >> 24) & 0xFF);
    const sg: f64 = @floatFromInt((sh.color >> 16) & 0xFF);
    const sb: f64 = @floatFromInt((sh.color >> 8) & 0xFF);
    const sa: f64 = @floatFromInt(sh.color & 0xFF);
    const blur_rad: f64 = if (sh.blur > 0.02) @min(256.0, floor(3.0 * (@as(f64, sh.blur) / 2.0) + 0.5)) + 1.0 else 0;
    const comp_x0: f64 = if (sh.inset) x else @as(f64, x) + sh.dx - sh.spread - blur_rad;
    const comp_y0: f64 = if (sh.inset) y else @as(f64, y) + sh.dy - sh.spread - blur_rad;
    const comp_x1: f64 = if (sh.inset) @as(f64, x) + w else @as(f64, x) + sh.dx + w + sh.spread + blur_rad;
    const comp_y1: f64 = if (sh.inset) @as(f64, y) + h else @as(f64, y) + sh.dy + h + sh.spread + blur_rad;
    const blur_rx0: usize = @intCast(clipLo(comp_x0, fb_width));
    const blur_ry0: usize = @intCast(clipLo(comp_y0, fb_height));
    const blur_rx1: usize = @intCast(clipHi(comp_x1, fb_width) + 1);
    const blur_ry1: usize = @intCast(clipHi(comp_y1, fb_height) + 1);
    if (!blurAlphaRegion(mask, fw, fh, @as(f64, sh.blur) / 2.0, blurred, blur_rx0, blur_ry0, blur_rx1, blur_ry1)) return abi.ERR_OOM;
    var comp_pyi: i64 = clipLo(comp_y0, fb_height);
    const comp_y_end: i64 = clipHi(comp_y1, fb_height);
    const comp_x_start: i64 = clipLo(comp_x0, fb_width);
    const comp_x_end: i64 = clipHi(comp_x1, fb_width);
    while (comp_pyi <= comp_y_end) : (comp_pyi += 1) {
        const py: usize = @intCast(comp_pyi);
        var comp_pxxi: i64 = comp_x_start;
        while (comp_pxxi <= comp_x_end) : (comp_pxxi += 1) {
            const pxx: usize = @intCast(comp_pxxi);
            const cx = @as(f64, @floatFromInt(pxx)) + 0.5;
            const cy = @as(f64, @floatFromInt(py)) + 0.5;
            var box_cov: f64 = 0;
            for (0..2) |sy2| {
                for (0..2) |sx2| {
                    const scx = @as(f64, @floatFromInt(pxx)) + 0.25 + @as(f64, @floatFromInt(sx2)) * 0.5;
                    const scy = @as(f64, @floatFromInt(py)) + 0.25 + @as(f64, @floatFromInt(sy2)) * 0.5;
                    if (radiusContains(r, w, h, scx - x, scy - y)) box_cov += 0.25;
                }
            }
            _ = cx;
            _ = cy;
            const visible_cov = if (sh.inset) box_cov else 1 - box_cov;
            if (visible_cov <= 0) continue;
            const a = @as(f64, blurred[py * fw + pxx]) * sa * visible_cov;
            if (a <= 0.01) continue;
            px[py * fw + pxx] = blendOver(px[py * fw + pxx], sr, sg, sb, a);
        }
    }
    return abi.OK;
}
fn positionValue(tok: []const u8, font: f64, from_end: bool, out: *f64, branch_out: ?*i64, flags_out: ?*i64) bool {
    if (startsMathFn(tok)) {
        var pct: f64 = 0;
        var px: f64 = 0;
        if (branch_out != null) {
            var branch: i64 = 0;
            if (!evalBranchCalc(tok, font, &pct, &px, &branch)) return false;
            if (branch > 0 and branch <= 251001) {
                branch_out.?.* = branch;
                if (flags_out) |f| f.* = if (from_end) 1 else 0;
                out.* = packMixedPos(pct, px);
                return true;
            }
            if ((branch >= BR_MIN2 and branch < BR_MAX2) or (branch >= BR_MAX2 and branch < BR_CLAMP_PCT)) {
                const is_max = branch >= BR_MAX2;
                var p2: f64 = 0;
                var x2: f64 = 0;
                codeLinear(branch - (if (is_max) BR_MAX2 else BR_MIN2), &p2, &x2);
                {
                    const coarse = coarseBoundCodeBest(p2, x2, pct, px, is_max);
                    var qp2: f64 = 0;
                    var qx2: f64 = 0;
                    coarseBoundDecode(coarse, &qp2, &qx2);
                    var apct: f64 = 0;
                    var apx: f64 = 0;
                    var adopt = true;
                    if (evalMixedCalc(tok, font, &apct, &apx)) {
                        var coarse_err: f64 = 0;
                        var approx_err: f64 = 0;
                        var points: [20]f64 = .{ 0, 10, 25, 50, 75, 100, 150, 200, 300, 400, 600, 800, 1000, 1200, 1600, 2000, 0, 0, 0, 0 };
                        var npoints: usize = 16;
                        addKinkPoint(&points, &npoints, pct, px, p2, x2);
                        addKinkPoint(&points, &npoints, pct, px, qp2, qx2);
                        addKinkPoint(&points, &npoints, p2, x2, qp2, qx2);
                        for (points[0..npoints]) |basis| {
                            const main = pct * basis + px;
                            const exact = if (is_max) @max(main, p2 * basis + x2) else @min(main, p2 * basis + x2);
                            const coarse_v = if (is_max) @max(main, qp2 * basis + qx2) else @min(main, qp2 * basis + qx2);
                            coarse_err = @max(coarse_err, @abs(exact - coarse_v));
                            approx_err = @max(approx_err, @abs(exact - (apct * basis + apx)));
                        }
                        adopt = coarse_err <= approx_err + 0.001;
                    }
                    if (adopt) {
                    branch_out.?.* = (if (is_max) @as(i64, 131072) else 0) + coarse;
                    if (flags_out) |f| f.* = 2 + (if (from_end) @as(i64, 1) else 0);
                    out.* = packMixedPos(pct, px);
                    return true;
                    }
                }
            }
            if (branch != 0 and !evalMixedCalc(tok, font, &pct, &px)) return false;
        } else if (!evalMixedCalc(tok, font, &pct, &px)) return false;
        if (from_end) {
            pct = 1.0 - pct;
            px = -px;
        }
        if (px == 0) {
            out.* = pct;
        } else if (pct == 0) {
            out.* = -(px + 1);
        } else {
            out.* = packMixedPos(pct, px);
        }
        return true;
    }
    if (tok.len > 0 and tok[tok.len - 1] == '%') {
        var v: f64 = 0;
        if (!argNumber(tok, &v)) return false;
        out.* = if (from_end) 1.0 - v else v;
        return true;
    }
    var v: f64 = 0;
    if (!argLength(tok, font, 0, &v)) return false;
    if (from_end) {
        out.* = packMixedPos(1.0, -v);
    } else {
        out.* = -(v + 1);
    }
    return true;
}
fn parsePositionTokens(tokens: []const []const u8, font: f64, cx: *f64, cy: *f64, center_branch: *i64, center_axis: *i64, center_flags: *i64, center2_branch: *i64, center2_axis: *i64, center2_flags: *i64, center2_tok: *[]const u8) bool {
    var x_set = false;
    var y_set = false;
    var ti: usize = 0;
    while (ti < tokens.len) : (ti += 1) {
        const tok = tokens[ti];
        const is_left = eqCiSlice(tok, "left");
        const is_right = eqCiSlice(tok, "right");
        const is_top = eqCiSlice(tok, "top");
        const is_bottom = eqCiSlice(tok, "bottom");
        if (is_left or is_right or is_top or is_bottom) {
            const horizontal = is_left or is_right;
            var value: f64 = if (is_left or is_top) 0 else 1;
            if (ti + 1 < tokens.len) {
                const next = tokens[ti + 1];
                const next_kw = eqCiSlice(next, "left") or eqCiSlice(next, "right") or eqCiSlice(next, "top") or eqCiSlice(next, "bottom") or eqCiSlice(next, "center");
                if (!next_kw) {
                    var tok_branch: i64 = 0;
                    var tok_flags: i64 = 0;
                    const axis_v: i64 = if (horizontal) 0 else 1;
                    const free_slot = (center_branch.* == 0 and center_flags.* == 0) or (center2_branch.* == 0 and center2_flags.* == 0 and center_axis.* != axis_v);
                    if (!positionValue(next, font, is_right or is_bottom, &value, if (free_slot) &tok_branch else null, if (free_slot) &tok_flags else null)) return false;
                    if (tok_branch != 0 or tok_flags != 0) {
                        if (center_branch.* == 0 and center_flags.* == 0) {
                            center_branch.* = tok_branch;
                            center_flags.* = tok_flags;
                            center_axis.* = axis_v;
                        } else {
                            center2_branch.* = tok_branch;
                            center2_flags.* = tok_flags;
                            center2_axis.* = axis_v;
                            center2_tok.* = next;
                        }
                    }
                    ti += 1;
                }
            }
            if (horizontal) {
                cx.* = value;
                x_set = true;
            } else {
                cy.* = value;
                y_set = true;
            }
            continue;
        }
        if (eqCiSlice(tok, "center")) {
            if (!x_set) {
                cx.* = 0.5;
                x_set = true;
            } else if (!y_set) {
                cy.* = 0.5;
                y_set = true;
            }
            continue;
        }
        var value: f64 = 0;
        var tok_branch: i64 = 0;
        var tok_flags: i64 = 0;
        const axis_v: i64 = if (!x_set) 0 else 1;
        const free_slot = (center_branch.* == 0 and center_flags.* == 0) or (center2_branch.* == 0 and center2_flags.* == 0 and center_axis.* != axis_v);
        if (!positionValue(tok, font, false, &value, if (free_slot) &tok_branch else null, if (free_slot) &tok_flags else null)) return false;
        if (!x_set) {
            cx.* = value;
            x_set = true;
        } else if (!y_set) {
            cy.* = value;
            y_set = true;
        } else return false;
        if (tok_branch != 0 or tok_flags != 0) {
            if (center_branch.* == 0 and center_flags.* == 0) {
                center_branch.* = tok_branch;
                center_flags.* = tok_flags;
                center_axis.* = axis_v;
            } else {
                center2_branch.* = tok_branch;
                center2_flags.* = tok_flags;
                center2_axis.* = axis_v;
                center2_tok.* = tok;
            }
        }
    }
    return true;
}
fn parseStop(part: []const u8, kind: c_int, stops: *[16]ColorStop, count: *usize, font: f64) bool {
    var tokens: [16][]const u8 = undefined;
    const nt = tokenizeParen(part, &tokens);
    if (nt == 0 or nt > 3) return false;
    var color: u32 = 0;
    if (!parseColorSlice(tokens[0], &color)) {
        if (nt == 1) {
            const tok = tokens[0];
            var pos: f64 = 0;
            var pos_kind: c_int = 0;
            var is_hint = true;
            if (startsMathFn(tok)) {
                var pct: f64 = 0;
                var px: f64 = 0;
                var branch: i64 = 0;
                if (!evalBranchCalc(tok, font, &pct, &px, &branch)) {
                    is_hint = false;
                } else if (branch != 0) {
                    pos = packMixedPos(pct, px);
                    pos_kind = @intCast(-((if (kind == 2) @as(i64, 3) else @as(i64, 2)) + 4 * branch));
                } else if (kind == 2) {
                    pos = pct + px / 360.0;
                    pos_kind = 0;
                } else if (pct != 0 and px != 0) {
                    pos = packMixedPos(pct, px);
                    pos_kind = 2;
                } else if (pct != 0) {
                    pos = pct;
                    pos_kind = 0;
                } else {
                    pos = px;
                    pos_kind = 1;
                }
            } else if (tok.len > 0 and tok[tok.len - 1] == '%') {
                if (!argNumber(tok, &pos)) is_hint = false;
                pos_kind = 0;
            } else if (kind == 2) {
                var ang: f64 = 0;
                if (!argAngle(tok, &ang)) {
                    is_hint = false;
                } else {
                    pos = ang / 360.0;
                    pos_kind = 0;
                }
            } else {
                if (!argLength(tok, font, 0, &pos)) is_hint = false;
                pos_kind = 1;
            }
            if (is_hint) {
                if (count.* >= 16) return false;
                stops[count.*] = .{ .color = 0, .pos = @floatCast(pos), .pos_kind = if (pos_kind < 0) pos_kind else pos_kind + 10, .has_pos = true };
                count.* += 1;
                return true;
            }
        }
        return false;
    }
    if (nt == 1) {
        if (count.* >= 16) return false;
        stops[count.*] = .{ .color = color, .pos = 0, .pos_kind = 0, .has_pos = false };
        count.* += 1;
        return true;
    }
    var ti: usize = 1;
    while (ti < nt) : (ti += 1) {
        const tok = tokens[ti];
        var pos: f64 = 0;
        var pos_kind: c_int = 0;
        if (startsMathFn(tok)) {
            var pct: f64 = 0;
            var px: f64 = 0;
            var branch: i64 = 0;
            if (!evalBranchCalc(tok, font, &pct, &px, &branch)) return false;
            if (branch != 0) {
                pos = packMixedPos(pct, px);
                pos_kind = @intCast(-((if (kind == 2) @as(i64, 1) else @as(i64, 0)) + 4 * branch));
            } else if (kind == 2) {
                pos = pct + px / 360.0;
                pos_kind = 0;
            } else if (pct != 0 and px != 0) {
                pos = packMixedPos(pct, px);
                pos_kind = 2;
            } else if (pct != 0) {
                pos = pct;
                pos_kind = 0;
            } else {
                pos = px;
                pos_kind = 1;
            }
        } else if (tok.len > 0 and tok[tok.len - 1] == '%') {
            if (!argNumber(tok, &pos)) return false;
            pos_kind = 0;
        } else if (kind == 2) {
            var ang: f64 = 0;
            if (!argAngle(tok, &ang)) return false;
            pos = ang / 360.0;
            pos_kind = 0;
        } else {
            if (!argLength(tok, font, 0, &pos)) return false;
            pos_kind = 1;
        }
        if (count.* >= 16) return false;
        stops[count.*] = .{ .color = color, .pos = @floatCast(pos), .pos_kind = pos_kind, .has_pos = true };
        count.* += 1;
    }
    return true;
}
fn fixupStops(g: *Gradient) void {
    if (g.stop_count < 0) g.stop_count = 0;
    if (g.stop_count > 16) g.stop_count = 16;
    const n: usize = @intCast(g.stop_count);
    if (n == 0) return;
    if (!g.stops[0].has_pos) {
        g.stops[0].pos = 0;
        g.stops[0].pos_kind = 0;
        g.stops[0].has_pos = true;
    }
    if (!g.stops[n - 1].has_pos) {
        g.stops[n - 1].pos = 1;
        g.stops[n - 1].pos_kind = 0;
        g.stops[n - 1].has_pos = true;
    }
    var i: usize = 0;
    while (i < n) {
        if (g.stops[i].has_pos) { i += 1; continue; }
        var j = i;
        while (j < n and !g.stops[j].has_pos) j += 1;
        const start_pos: f64 = g.stops[i - 1].pos;
        const end_pos: f64 = g.stops[j].pos;
        const start_kind = g.stops[i - 1].pos_kind;
        const span_count = j - i + 1;
        for (i..j) |k| {
            const frac = @as(f64, @floatFromInt(k - i + 1)) / @as(f64, @floatFromInt(span_count));
            g.stops[k].pos = @floatCast(start_pos + (end_pos - start_pos) * frac);
            g.stops[k].pos_kind = start_kind;
            g.stops[k].has_pos = true;
        }
        i = j;
    }
    for (1..n) |k| {
        if (g.stops[k].pos_kind == g.stops[k - 1].pos_kind and g.stops[k].pos < g.stops[k - 1].pos) {
            g.stops[k].pos = g.stops[k - 1].pos;
        }
    }
}
export fn if_gradient_parse(s: ?[*:0]const u8, font_size: f32, out: ?*Gradient) callconv(.c) c_int {
    const text = s orelse return abi.ERR_INVALID;
    const o = out orelse return abi.ERR_INVALID;
    const font: f64 = if (font_size > 0 and font_size < 100000) font_size else 16;
    _ = c.memset(o, 0, @sizeOf(Gradient));
    o.angle_deg = 180;
    o.cx = 0.5;
    o.cy = 0.5;
    o.rx = -1;
    o.ry = -1;
    o.shape = 0;
    o.size_kind = 3;
    const whole = trimSlice(text[0..c.strlen(text)]);
    var rest = whole;
    if (rest.len > 10 and eqCiSlice(rest[0..10], "repeating-")) {
        o.repeating = true;
        rest = rest[10..];
    }
    var kind: c_int = -1;
    var fname_len: usize = 0;
    if (rest.len > 15 and eqCiSlice(rest[0..15], "linear-gradient")) { kind = 0; fname_len = 15; }
    if (rest.len > 15 and eqCiSlice(rest[0..15], "radial-gradient")) { kind = 1; fname_len = 15; }
    if (rest.len > 14 and eqCiSlice(rest[0..14], "conic-gradient")) { kind = 2; fname_len = 14; }
    if (kind < 0) return abi.ERR_PARSE;
    o.kind = kind;
    rest = trimSlice(rest[fname_len..]);
    if (rest.len < 2 or rest[0] != '(' or rest[rest.len - 1] != ')') return abi.ERR_PARSE;
    const inner = rest[1 .. rest.len - 1];
    var parts: [64][]const u8 = undefined;
    const np = splitTopCommasCap(inner, &parts, 64);
    if (np == 0 or np > 64) return abi.ERR_PARSE;
    var first_stop: usize = 0;
    var cx: f64 = 0.5;
    var cy: f64 = 0.5;
    var center_branch: i64 = 0;
    var center_axis: i64 = 0;
    var center_flags: i64 = 0;
    var center2_branch: i64 = 0;
    var center2_axis: i64 = 0;
    var center2_flags: i64 = 0;
    var center2_tok: []const u8 = "";
    var pending_size2_branch: i64 = 0;
    var pending_size2_tok: []const u8 = "";
    var size_branch_swapped: i64 = 0;
    var interp_space: c_int = 1;
    var hue_method: c_int = 0;
    {
        var pre_tokens: [16][]const u8 = undefined;
        const pnt = tokenizeParen(parts[0], &pre_tokens);
        var ti: usize = 0;
        while (ti < pnt) : (ti += 1) {
            if (!eqCiSlice(pre_tokens[ti], "in")) continue;
            if (ti + 1 >= pnt) return abi.ERR_PARSE;
            const sp = pre_tokens[ti + 1];
            if (eqCiSlice(sp, "srgb")) interp_space = 0 else if (eqCiSlice(sp, "oklab")) interp_space = 1 else if (eqCiSlice(sp, "oklch")) interp_space = 2 else if (eqCiSlice(sp, "lab")) interp_space = 3 else if (eqCiSlice(sp, "lch")) interp_space = 4 else if (eqCiSlice(sp, "hsl")) interp_space = 5 else if (eqCiSlice(sp, "srgb-linear")) interp_space = 6 else if (eqCiSlice(sp, "xyz") or eqCiSlice(sp, "xyz-d65")) interp_space = 7 else if (eqCiSlice(sp, "display-p3")) interp_space = 8 else return abi.ERR_PARSE;
            var hj = ti + 2;
            while (hj < pnt) : (hj += 1) {
                if (eqCiSlice(pre_tokens[hj], "shorter")) hue_method = 0 else if (eqCiSlice(pre_tokens[hj], "longer")) hue_method = 1 else if (eqCiSlice(pre_tokens[hj], "increasing")) hue_method = 2 else if (eqCiSlice(pre_tokens[hj], "decreasing")) hue_method = 3;
            }
            break;
        }
    }
    if (kind == 0) {
        const p0 = parts[0];
        {
            var pre_tokens: [16][]const u8 = undefined;
            const pnt = tokenizeParen(p0, &pre_tokens);
            if (pnt > 0 and eqCiSlice(pre_tokens[0], "in")) first_stop = 1;
        }
        var tokens: [16][]const u8 = undefined;
        const nt = tokenizeParen(p0, &tokens);
        if (nt > 0 and eqCiSlice(tokens[0], "to")) {
            first_stop = 1;
            var horiz: i32 = 0;
            var vert: i32 = 0;
            var ti2: usize = 1;
            while (ti2 < nt) : (ti2 += 1) {
                const tok = tokens[ti2];
                if (eqCiSlice(tok, "in")) break;
                if (eqCiSlice(tok, "left")) horiz = -1 else if (eqCiSlice(tok, "right")) horiz = 1 else if (eqCiSlice(tok, "top")) vert = -1 else if (eqCiSlice(tok, "bottom")) vert = 1 else return abi.ERR_PARSE;
            }
            if (horiz == 0 and vert == -1) o.angle_deg = 0;
            if (horiz == 1 and vert == 0) o.angle_deg = 90;
            if (horiz == 0 and vert == 1) o.angle_deg = 180;
            if (horiz == -1 and vert == 0) o.angle_deg = 270;
            if (horiz == 1 and vert == -1) o.angle_deg = -1001;
            if (horiz == 1 and vert == 1) o.angle_deg = -1002;
            if (horiz == -1 and vert == 1) o.angle_deg = -1003;
            if (horiz == -1 and vert == -1) o.angle_deg = -1004;
            if (horiz == 0 and vert == 0) return abi.ERR_PARSE;
        } else if (nt == 1 or (nt >= 2 and eqCiSlice(tokens[1], "in"))) {
            var ang: f64 = 0;
            var buf: [96]u8 = undefined;
            const angle_part = tokens[0];
            if (angle_part.len < buf.len) {
                @memcpy(buf[0..angle_part.len], angle_part);
                buf[angle_part.len] = 0;
                var pp: [*]const u8 = &buf;
                if (parseAngle(&pp, &ang) and trimSlice(sliceZ(pp)).len == 0) {
                    const has_unit = blk: {
                        var q: usize = 0;
                        while (q < angle_part.len and !isAlpha(angle_part[q])) q += 1;
                        break :blk q < angle_part.len;
                    };
                    if (has_unit) {
                        o.angle_deg = @floatCast(ang);
                        first_stop = 1;
                    }
                }
            }
        }
    } else if (kind == 1) {
        const p0 = parts[0];
        var tokens: [16][]const u8 = undefined;
        const nt = tokenizeParen(p0, &tokens);
        var is_prelude = false;
        for (tokens[0..nt]) |tok| {
            if (eqCiSlice(tok, "in") or eqCiSlice(tok, "circle") or eqCiSlice(tok, "ellipse") or eqCiSlice(tok, "closest-side") or eqCiSlice(tok, "farthest-side") or eqCiSlice(tok, "closest-corner") or eqCiSlice(tok, "farthest-corner") or eqCiSlice(tok, "at")) is_prelude = true;
        }
        if (!is_prelude and nt > 0) {
            var v: f64 = 0;
            if (argLength(tokens[0], font, 0, &v) or (tokens[0].len > 0 and tokens[0][tokens[0].len - 1] == '%') or startsMathFn(tokens[0])) is_prelude = true;
        }
        if (is_prelude) {
            first_stop = 1;
            var sizes: [2]f64 = .{ -1, -1 };
            var size_is_pct: [2]bool = .{ false, false };
            var size_mixed: [2]bool = .{ false, false };
            var size_branches: [2]i64 = .{ 0, 0 };
            var size_branch_toks: [2][]const u8 = .{ "", "" };
            var n_sizes: usize = 0;
            var ti: usize = 0;
            while (ti < nt) : (ti += 1) {
                const tok = tokens[ti];
                if (eqCiSlice(tok, "in") or eqCiSlice(tok, "oklch") or eqCiSlice(tok, "oklab") or eqCiSlice(tok, "srgb") or eqCiSlice(tok, "srgb-linear") or eqCiSlice(tok, "hsl") or eqCiSlice(tok, "lab") or eqCiSlice(tok, "lch") or eqCiSlice(tok, "shorter") or eqCiSlice(tok, "longer") or eqCiSlice(tok, "increasing") or eqCiSlice(tok, "decreasing") or eqCiSlice(tok, "hue")) continue;
                if (eqCiSlice(tok, "circle")) { o.shape = 1; continue; }
                if (eqCiSlice(tok, "ellipse")) { o.shape = 0; continue; }
                if (eqCiSlice(tok, "closest-side")) { o.size_kind = 0; continue; }
                if (eqCiSlice(tok, "farthest-side")) { o.size_kind = 1; continue; }
                if (eqCiSlice(tok, "closest-corner")) { o.size_kind = 2; continue; }
                if (eqCiSlice(tok, "farthest-corner")) { o.size_kind = 3; continue; }
                if (eqCiSlice(tok, "at")) {
                    var end_ti = nt;
                    var scan = ti + 1;
                    while (scan < nt) : (scan += 1) {
                        if (eqCiSlice(tokens[scan], "in")) { end_ti = scan; break; }
                    }
                    if (!parsePositionTokens(tokens[ti + 1 .. end_ti], font, &cx, &cy, &center_branch, &center_axis, &center_flags, &center2_branch, &center2_axis, &center2_flags, &center2_tok)) return abi.ERR_PARSE;
                    break;
                }
                if (n_sizes >= 2) return abi.ERR_PARSE;
                if (startsMathFn(tok)) {
                    var pct: f64 = 0;
                    var px: f64 = 0;
                    var branch: i64 = 0;
                    if (!evalBranchCalc(tok, font, &pct, &px, &branch)) return abi.ERR_PARSE;
                    if (branch != 0) {
                        size_branches[n_sizes] = branch;
                        size_branch_toks[n_sizes] = tok;
                        sizes[n_sizes] = packMixedPos(pct, px);
                        size_is_pct[n_sizes] = true;
                        size_mixed[n_sizes] = true;
                        n_sizes += 1;
                        continue;
                    }
                    if (pct != 0 and px != 0) {
                        sizes[n_sizes] = packMixedPos(pct, px);
                        size_is_pct[n_sizes] = true;
                        size_mixed[n_sizes] = true;
                    } else if (pct != 0) {
                        sizes[n_sizes] = pct;
                        size_is_pct[n_sizes] = true;
                    } else {
                        sizes[n_sizes] = px;
                    }
                } else if (tok.len > 0 and tok[tok.len - 1] == '%') {
                    var v: f64 = 0;
                    if (!argNumber(tok, &v)) return abi.ERR_PARSE;
                    sizes[n_sizes] = v;
                    size_is_pct[n_sizes] = true;
                } else {
                    var v: f64 = 0;
                    if (!argLength(tok, font, 0, &v)) return abi.ERR_PARSE;
                    sizes[n_sizes] = v;
                }
                n_sizes += 1;
            }
            if (n_sizes == 1) {
                o.shape = 1;
                if (size_branches[0] != 0) {
                    o.size_kind = 7;
                    o.rx = @floatCast(sizes[0]);
                    o.ry = @bitCast(@as(i32, @intCast(size_branches[0])));
                } else if (size_mixed[0]) {
                    o.size_kind = 6;
                    o.rx = @floatCast(sizes[0]);
                    o.ry = @floatCast(sizes[0]);
                } else if (size_is_pct[0]) {
                    o.size_kind = 5;
                    o.rx = @floatCast(sizes[0]);
                    o.ry = @floatCast(sizes[0]);
                } else {
                    o.size_kind = 4;
                    o.rx = @floatCast(sizes[0]);
                    o.ry = @floatCast(sizes[0]);
                }
            } else if (n_sizes == 2) {
                o.shape = 0;
                if (size_branches[0] != 0 and size_branches[1] != 0) {
                    o.size_kind = 10;
                    o.rx = @floatCast(sizes[0]);
                    o.ry = @floatCast(sizes[1]);
                    o.angle_deg = @bitCast(@as(i32, @intCast(size_branches[0])));
                    pending_size2_branch = size_branches[1];
                    pending_size2_tok = size_branch_toks[1];
                } else if (size_branches[0] != 0 or size_branches[1] != 0) {
                    o.size_kind = if (size_branches[0] != 0) 8 else 9;
                    o.rx = @floatCast(if (size_mixed[0]) sizes[0] else if (size_is_pct[0]) packMixedPos(sizes[0], 0) else packMixedPos(0, sizes[0]));
                    o.ry = @floatCast(if (size_mixed[1]) sizes[1] else if (size_is_pct[1]) packMixedPos(sizes[1], 0) else packMixedPos(0, sizes[1]));
                    o.angle_deg = @bitCast(@as(i32, @intCast(if (size_branches[0] != 0) size_branches[0] else size_branches[1])));
                } else if (size_mixed[0] or size_mixed[1]) {
                    o.size_kind = 6;
                    o.rx = @floatCast(if (size_mixed[0]) sizes[0] else if (size_is_pct[0]) packMixedPos(sizes[0], 0) else packMixedPos(0, sizes[0]));
                    o.ry = @floatCast(if (size_mixed[1]) sizes[1] else if (size_is_pct[1]) packMixedPos(sizes[1], 0) else packMixedPos(0, sizes[1]));
                } else if (size_is_pct[0] and size_is_pct[1]) {
                    o.size_kind = 5;
                    o.rx = @floatCast(sizes[0]);
                    o.ry = @floatCast(sizes[1]);
                } else if (!size_is_pct[0] and !size_is_pct[1]) {
                    o.size_kind = 4;
                    o.rx = @floatCast(sizes[0]);
                    o.ry = @floatCast(sizes[1]);
                } else {
                    return abi.ERR_PARSE;
                }
            }
            o.cx = @floatCast(cx);
            o.cy = @floatCast(cy);
        }
    } else {
        const p0 = parts[0];
        var tokens: [16][]const u8 = undefined;
        const nt = tokenizeParen(p0, &tokens);
        var is_prelude = false;
        for (tokens[0..nt]) |tok| {
            if (eqCiSlice(tok, "from") or eqCiSlice(tok, "at") or eqCiSlice(tok, "in")) is_prelude = true;
        }
        if (is_prelude) {
            first_stop = 1;
            o.angle_deg = 0;
            var ti: usize = 0;
            while (ti < nt) : (ti += 1) {
                const tok = tokens[ti];
                if (eqCiSlice(tok, "from")) {
                    if (ti + 1 >= nt) return abi.ERR_PARSE;
                    var ang: f64 = 0;
                    if (!argAngle(tokens[ti + 1], &ang)) return abi.ERR_PARSE;
                    o.angle_deg = @floatCast(ang);
                    ti += 1;
                    continue;
                }
                if (eqCiSlice(tok, "at")) {
                    var pos_tokens: [16][]const u8 = undefined;
                    var npos: usize = 0;
                    for (tokens[ti + 1 .. nt]) |pt| {
                        if (eqCiSlice(pt, "in")) break;
                        pos_tokens[npos] = pt;
                        npos += 1;
                    }
                    if (!parsePositionTokens(pos_tokens[0..npos], font, &cx, &cy, &center_branch, &center_axis, &center_flags, &center2_branch, &center2_axis, &center2_flags, &center2_tok)) return abi.ERR_PARSE;
                    break;
                }
                if (eqCiSlice(tok, "in")) break;
                return abi.ERR_PARSE;
            }
            o.cx = @floatCast(cx);
            o.cy = @floatCast(cy);
        } else {
            o.angle_deg = 0;
        }
    }
    var count: usize = 0;
    const total_parts = np - first_stop;
    if (total_parts <= 16) {
        for (parts[first_stop..np]) |part| {
            if (!parseStop(part, kind, &o.stops, &count, font)) return abi.ERR_PARSE;
        }
    } else {
        for (0..16) |k| {
            const idx = first_stop + (k * (total_parts - 1)) / 15;
            if (!parseStop(parts[idx], kind, &o.stops, &count, font)) return abi.ERR_PARSE;
            if (count > 16) count = 16;
        }
    }
    if (count == 0) return abi.ERR_PARSE;
    o.kind = kind;
    if (o.size_kind == 10 and pending_size2_branch > 251001 and center_branch == 0 and center_flags == 0 and center2_branch == 0 and center2_flags == 0) {
        const branch_x: i64 = @as(i32, @bitCast(o.angle_deg));
        if (branch_x > 0 and branch_x <= 251001) {
            o.angle_deg = @bitCast(@as(i32, @intCast(pending_size2_branch)));
            pending_size2_branch = branch_x;
            size_branch_swapped = 1;
        }
    }
    if (kind == 1 and (center2_branch != 0 or center2_flags != 0) and (o.size_kind == 8 or o.size_kind == 9 or o.size_kind == 10)) {
        const center2_err = centerBranchApproxErr(center2_branch, center2_flags, if (center2_axis == 0) o.cx else o.cy);
        var size_err: f64 = 0;
        var rx_pct: f64 = 0;
        var rx_px: f64 = 0;
        var ry_pct: f64 = 0;
        var ry_px: f64 = 0;
        mixedParts(o.rx, &rx_pct, &rx_px);
        mixedParts(o.ry, &ry_pct, &ry_px);
        const angle_branch: i64 = @as(i32, @bitCast(o.angle_deg));
        if (o.size_kind == 8) {
            size_err = branchApproxErr(angle_branch, rx_pct, rx_px);
        } else if (o.size_kind == 9) {
            size_err = branchApproxErr(angle_branch, ry_pct, ry_px);
        } else {
            const err_x = branchApproxErr(angle_branch, rx_pct, rx_px);
            const err_y = branchApproxErr(pending_size2_branch, ry_pct, ry_px);
            size_err = sqrt(err_x * err_x + err_y * err_y);
        }
        if (size_err < center2_err) {
            if (o.size_kind == 8 or o.size_kind == 10) {
                var apct: f64 = 0;
                var apx: f64 = 0;
                branchApproxLinear(angle_branch, rx_pct, rx_px, &apct, &apx);
                o.rx = packMixedPos(apct, apx);
            }
            if (o.size_kind == 9) {
                var apct: f64 = 0;
                var apx: f64 = 0;
                branchApproxLinear(angle_branch, ry_pct, ry_px, &apct, &apx);
                o.ry = packMixedPos(apct, apx);
            }
            if (o.size_kind == 10) {
                var apct: f64 = 0;
                var apx: f64 = 0;
                branchApproxLinear(pending_size2_branch, ry_pct, ry_px, &apct, &apx);
                o.ry = packMixedPos(apct, apx);
                pending_size2_branch = 0;
                size_branch_swapped = 0;
            }
            o.size_kind = 6;
        }
    }
    if (o.size_kind == 10 and (pending_size2_branch > 251001 or center_branch != 0 or center_flags != 0 or center2_branch != 0 or center2_flags != 0)) {
        var degrade_size = true;
        if (pending_size2_branch <= 251001 and (center_branch != 0 or center_flags != 0) and center2_branch == 0 and center2_flags == 0) {
            var ry_pct: f64 = 0;
            var ry_px: f64 = 0;
            mixedParts(o.ry, &ry_pct, &ry_px);
            const size_err = branchApproxErr(pending_size2_branch, ry_pct, ry_px);
            const center_err = centerBranchApproxErr(center_branch, center_flags, if (center_axis == 0) o.cx else o.cy);
            if (center_err < size_err) {
                const approx = approxCenterValue(center_branch, center_flags, if (center_axis == 0) o.cx else o.cy);
                if (center_axis == 0) o.cx = @floatCast(approx) else o.cy = @floatCast(approx);
                center_branch = 0;
                center_flags = 0;
                degrade_size = false;
            }
        }
        if (degrade_size) {
            var rx_pct: f64 = 0;
            var rx_px: f64 = 0;
            var ry_pct: f64 = 0;
            var ry_px: f64 = 0;
            mixedParts(o.rx, &rx_pct, &rx_px);
            mixedParts(o.ry, &ry_pct, &ry_px);
            const angle_branch: i64 = @as(i32, @bitCast(o.angle_deg));
            const err_x = branchApproxErr(angle_branch, rx_pct, rx_px);
            const err_y = branchApproxErr(pending_size2_branch, ry_pct, ry_px);
            var apct: f64 = 0;
            var apx: f64 = 0;
            if (err_x < err_y) {
                branchApproxLinear(angle_branch, rx_pct, rx_px, &apct, &apx);
                o.rx = packMixedPos(apct, apx);
                o.angle_deg = @bitCast(@as(i32, @intCast(pending_size2_branch)));
                o.size_kind = 9;
            } else {
                branchApproxLinear(pending_size2_branch, ry_pct, ry_px, &apct, &apx);
                o.ry = packMixedPos(apct, apx);
                o.size_kind = 8;
            }
            pending_size2_branch = 0;
            size_branch_swapped = 0;
        }
    }
    const shape_branch: i64 = if (o.size_kind == 10) pending_size2_branch else center_branch;
    o.shape = (o.shape & 15) + ((interp_space + 1) << 4) + (hue_method << 8) + @as(c_int, @intCast(shape_branch << 10)) + @as(c_int, @intCast((if (o.size_kind == 10) size_branch_swapped else center_axis) << 28)) + @as(c_int, @intCast((center_flags & 1) << 29)) + @as(c_int, @intCast(((center_flags >> 1) & 1) << 30));
    if (center2_branch != 0 or center2_flags != 0) {
        if (kind == 2) {
            const stored: i32 = @intCast(center2_branch + (((center2_flags >> 1) & 1) << 18) + ((center2_flags & 1) << 19) + (1 << 20));
            o.rx = @bitCast(stored);
            o.shape += @as(c_int, -2147483648);
        } else if (kind == 1 and o.size_kind != 8 and o.size_kind != 9 and o.size_kind != 10) {
            const stored: i32 = @intCast(center2_branch + (((center2_flags >> 1) & 1) << 18) + ((center2_flags & 1) << 19) + (1 << 20));
            o.angle_deg = @bitCast(stored);
            o.shape += @as(c_int, -2147483648);
        } else if (center2_tok.len != 0) {
            var apct: f64 = 0;
            var apx: f64 = 0;
            var main_pct: f64 = 0;
            var main_px: f64 = 0;
            mixedParts(if (center2_axis == 0) o.cx else o.cy, &main_pct, &main_px);
            if (((center2_flags >> 1) & 1) != 0) {
                const is_max2 = center2_branch >= 131072;
                coarseApproxLinear(if (is_max2) center2_branch - 131072 else center2_branch, is_max2, main_pct, main_px, &apct, &apx);
            } else {
                branchApproxLinear(center2_branch, main_pct, main_px, &apct, &apx);
            }
            if ((center2_flags & 1) != 0) {
                apct = 1.0 - apct;
                apx = -apx;
            }
            const approx: f64 = if (apx == 0) apct else if (apct == 0) -(apx + 1) else packMixedPos(apct, apx);
            if (center2_axis == 0) o.cx = @floatCast(approx) else o.cy = @floatCast(approx);
        }
    }
    o.stop_count = @intCast(count);
    fixupStops(o);
    return abi.OK;
}
fn resolveCenter(v: f64, size: f64) f64 {
    if (v >= 20000 and v < 17020000) return unpackMixedPos(v, size);
    if (v < 0) return -v - 1;
    return v * size;
}
fn resolveCenterAxis(g: *const Gradient, v: f64, size: f64, axis: i64) f64 {
    if (g.size_kind == 10) return resolveCenter(v, size);
    const shape: i64 = g.shape;
    if (((shape >> 28) & 1) != axis) {
        if (g.shape < 0) {
            const stored: i64 = @as(i32, @bitCast(if ((g.kind & 15) == 2) g.rx else g.angle_deg));
            if ((stored & (1 << 20)) != 0) {
                const code2: i64 = stored & 0x3FFFF;
                const coarse2 = (stored & (1 << 18)) != 0;
                var value2: f64 = undefined;
                if (coarse2) {
                    const is_max2 = code2 >= 131072;
                    var p2: f64 = 0;
                    var x2: f64 = 0;
                    coarseBoundDecode(if (is_max2) code2 - 131072 else code2, &p2, &x2);
                    const main2 = unpackMixedPos(v, size);
                    const other2 = p2 * size + x2;
                    value2 = if (is_max2) @max(main2, other2) else @min(main2, other2);
                } else {
                    value2 = branchApply(code2, unpackMixedPos(v, size), size);
                }
                if ((stored & (1 << 19)) != 0) return size - value2;
                return value2;
            }
        }
        return resolveCenter(v, size);
    }
    const code: i64 = (shape >> 10) & 0x3FFFF;
    const coarse = ((shape >> 30) & 1) != 0;
    if (code == 0 and !coarse) return resolveCenter(v, size);
    var value: f64 = undefined;
    if (coarse) {
        const is_max = code >= 131072;
        var p2: f64 = 0;
        var x2: f64 = 0;
        coarseBoundDecode(if (is_max) code - 131072 else code, &p2, &x2);
        const main = unpackMixedPos(v, size);
        const other = p2 * size + x2;
        value = if (is_max) @max(main, other) else @min(main, other);
    } else {
        value = branchApply(code, unpackMixedPos(v, size), size);
    }
    if (((shape >> 29) & 1) != 0) return size - value;
    return value;
}
fn stopPosFraction(stop: *const ColorStop, line_len: f64) f64 {
    if (stop.pos != stop.pos or stop.pos > 1.0e15 or stop.pos < -1.0e15) return 0;
    if (!(line_len > 0) or line_len > 1.0e15) {
        const pk0 = if (stop.pos_kind >= 10) stop.pos_kind - 10 else stop.pos_kind;
        if (stop.pos_kind >= 0 and pk0 != 1 and pk0 != 2) {
            if (stop.pos > 1.0e6) return 1.0e6;
            if (stop.pos < -1.0e6) return -1.0e6;
            return stop.pos;
        }
        return 0;
    }
    const frac = stopPosFractionInner(stop, line_len);
    if (frac != frac) return 0;
    if (frac > 1.0e6) return 1.0e6;
    if (frac < -1.0e6) return -1.0e6;
    return frac;
}
fn stopPosFractionInner(stop: *const ColorStop, line_len: f64) f64 {
    if (stop.pos_kind < 0) {
        if (line_len <= 0) return 0;
        const a: i64 = -@as(i64, stop.pos_kind);
        const branch: i64 = @divFloor(a - @mod(a, 4), 4);
        return branchApply(branch, unpackMixedPos(stop.pos, line_len), line_len) / line_len;
    }
    const pk = if (stop.pos_kind >= 10) stop.pos_kind - 10 else stop.pos_kind;
    if (pk == 1) {
        if (line_len <= 0) return 0;
        return stop.pos / line_len;
    }
    if (pk == 2) {
        if (line_len <= 0) return 0;
        return unpackMixedPos(stop.pos, line_len) / line_len;
    }
    return stop.pos;
}
export fn if_gradient_stop_pos_fraction(pos: f32, pos_kind: c_int, line_len: f32) callconv(.c) f32 {
    const stop = ColorStop{ .color = 0, .pos = pos, .pos_kind = pos_kind, .has_pos = true };
    return @floatCast(stopPosFraction(&stop, line_len));
}
const GradGeom = struct {
    base_kind: c_int,
    dx: f64 = 0,
    dy: f64 = 0,
    line_len: f64 = 1,
    cx: f64 = 0,
    cy: f64 = 0,
    rx: f64 = 1,
    ry: f64 = 1,
    angle: f64 = 0,
};
fn gradientGeom(g: *const Gradient, w: f64, h: f64) GradGeom {
    var geom = GradGeom{ .base_kind = g.kind & 15 };
    if (geom.base_kind == 0) {
        var angle: f64 = g.angle_deg;
        if (angle <= -1000) {
            const base = atan2(w, h) * 180.0 / PI;
            if (angle == -1001) angle = base;
            if (angle == -1002) angle = 180 - base;
            if (angle == -1003) angle = 180 + base;
            if (angle == -1004) angle = 360 - base;
        }
        if (angle != angle or angle > 1.0e15 or angle < -1.0e15) angle = 0;
        const rad = angle * PI / 180.0;
        geom.dx = sin(rad);
        geom.dy = -cos(rad);
        geom.line_len = fabs(w * sin(rad)) + fabs(h * cos(rad));
        if (!(geom.line_len > 0) or geom.line_len > 1.0e12) geom.line_len = 1;
    } else if (geom.base_kind == 1) {
        const cx = resolveCenterAxis(g, g.cx, w, 0);
        const cy = resolveCenterAxis(g, g.cy, h, 1);
        geom.cx = cx;
        geom.cy = cy;
        var rx: f64 = 0;
        var ry: f64 = 0;
        if (g.size_kind == 7) {
            const size_branch: i64 = @as(i32, @bitCast(g.ry));
            rx = branchApply(size_branch, unpackMixedPos(g.rx, w), w);
            ry = branchApply(size_branch, unpackMixedPos(g.rx, h), h);
        } else if (g.size_kind == 10) {
            const swapped = ((g.shape >> 28) & 1) != 0;
            const branch_x: i64 = if (swapped) (g.shape >> 10) & 0x3FFFF else @as(i32, @bitCast(g.angle_deg));
            const branch_y: i64 = if (swapped) @as(i32, @bitCast(g.angle_deg)) else (g.shape >> 10) & 0x3FFFF;
            rx = branchApply(branch_x, unpackMixedPos(g.rx, w), w);
            ry = branchApply(branch_y, unpackMixedPos(g.ry, h), h);
        } else if (g.size_kind == 8 or g.size_kind == 9) {
            const size_branch: i64 = @as(i32, @bitCast(g.angle_deg));
            rx = unpackMixedPos(g.rx, w);
            ry = unpackMixedPos(g.ry, h);
            if (g.size_kind == 8) rx = branchApply(size_branch, rx, w) else ry = branchApply(size_branch, ry, h);
        } else if (g.size_kind == 6) {
            rx = unpackMixedPos(g.rx, w);
            ry = unpackMixedPos(g.ry, h);
        } else if (g.size_kind == 4) {
            rx = g.rx;
            ry = g.ry;
        } else if (g.size_kind == 5) {
            rx = g.rx * w;
            ry = g.ry * h;
        } else if ((g.shape & 15) == 1) {
            var r: f64 = 0;
            if (g.size_kind == 0) {
                r = @min(@min(cx, w - cx), @min(cy, h - cy));
            } else if (g.size_kind == 1) {
                r = @max(@max(cx, w - cx), @max(cy, h - cy));
            } else {
                const dx = if (g.size_kind == 2) @min(cx, w - cx) else @max(cx, w - cx);
                const dy = if (g.size_kind == 2) @min(cy, h - cy) else @max(cy, h - cy);
                r = sqrt(dx * dx + dy * dy);
            }
            rx = r;
            ry = r;
        } else {
            if (g.size_kind == 0 or g.size_kind == 2) {
                rx = @min(cx, w - cx);
                ry = @min(cy, h - cy);
            } else {
                rx = @max(cx, w - cx);
                ry = @max(cy, h - cy);
            }
            if (g.size_kind == 2 or g.size_kind == 3) {
                if (rx > 0 and ry > 0) {
                    const dx = if (g.size_kind == 2) @min(cx, w - cx) else @max(cx, w - cx);
                    const dy = if (g.size_kind == 2) @min(cy, h - cy) else @max(cy, h - cy);
                    const factor = sqrt((dx * dx) / (rx * rx) + (dy * dy) / (ry * ry));
                    rx *= factor;
                    ry *= factor;
                }
            }
        }
        if (!(rx > 0) or rx > 1.0e12) rx = 1;
        if (!(ry > 0) or ry > 1.0e12) ry = 1;
        geom.cx = if (geom.cx > -1.0e12 and geom.cx < 1.0e12) geom.cx else 0;
        geom.cy = if (geom.cy > -1.0e12 and geom.cy < 1.0e12) geom.cy else 0;
        geom.rx = rx;
        geom.ry = ry;
        geom.line_len = rx;
    } else {
        geom.cx = resolveCenterAxis(g, g.cx, w, 0);
        geom.cy = resolveCenterAxis(g, g.cy, h, 1);
        if (!(geom.cx > -1.0e12 and geom.cx < 1.0e12)) geom.cx = 0;
        if (!(geom.cy > -1.0e12 and geom.cy < 1.0e12)) geom.cy = 0;
        geom.angle = if (g.angle_deg > -1.0e15 and g.angle_deg < 1.0e15) g.angle_deg else 0;
        geom.line_len = 360;
    }
    return geom;
}
fn gradientT(geom: *const GradGeom, x: f64, y: f64, w: f64, h: f64) f64 {
    if (geom.base_kind == 0) {
        return 0.5 + ((x - w / 2) * geom.dx + (y - h / 2) * geom.dy) / geom.line_len;
    } else if (geom.base_kind == 1) {
        const nx = (x - geom.cx) / geom.rx;
        const ny = (y - geom.cy) / geom.ry;
        return @sqrt(nx * nx + ny * ny);
    } else {
        var ang = atan2(x - geom.cx, -(y - geom.cy)) * 180.0 / PI;
        ang -= geom.angle;
        ang = ang - @floor(ang / 360.0) * 360.0;
        return ang / 360.0;
    }
}
fn gradientSampleAtT(g: *const Gradient, t_in: f64, fracs: *const [16]f64) u32 {
    const n: usize = @intCast(if (g.stop_count < 0) 0 else @min(g.stop_count, 16));
    if (n == 0) return 0;
    if (t_in != t_in) return 0;
    const interp_space: c_int = ((g.shape >> 4) & 15) - 1;
    const hue_method: c_int = (g.shape >> 8) & 3;
    var t = t_in;
    var first_idx: usize = 0;
    while (first_idx < n and stopKindIsHint(g.stops[first_idx].pos_kind)) first_idx += 1;
    if (first_idx >= n) return 0;
    var last_idx: usize = n - 1;
    while (last_idx > first_idx and stopKindIsHint(g.stops[last_idx].pos_kind)) last_idx -= 1;
    const first_pos = fracs[first_idx];
    const last_pos = fracs[last_idx];
    if (g.repeating and last_pos > first_pos) {
        const period = last_pos - first_pos;
        t = first_pos + (t - first_pos) - @floor((t - first_pos) / period) * period;
    }
    if (t <= first_pos) return g.stops[first_idx].color;
    if (t >= last_pos) return g.stops[last_idx].color;
    var i: usize = first_idx;
    while (i < last_idx) {
        var j = i + 1;
        var hint_pos: ?f64 = null;
        while (j <= last_idx and stopKindIsHint(g.stops[j].pos_kind)) {
            hint_pos = fracs[j];
            j += 1;
        }
        if (j > last_idx) break;
        const p0 = fracs[i];
        const p1 = fracs[j];
        if (t >= p0 and t <= p1) {
            if (p1 <= p0) return g.stops[j].color;
            var local = (t - p0) / (p1 - p0);
            if (hint_pos) |hp| {
                const hl = (hp - p0) / (p1 - p0);
                if (hl > 0.001 and hl < 0.999 and local > 0 and local < 1) {
                    local = pow(local, @log(0.5) / @log(hl));
                }
            }
            if (interp_space < 0) return lerpColor(g.stops[i].color, g.stops[j].color, local);
            return if_css_lerp_color_space(g.stops[i].color, g.stops[j].color, @floatCast(local), interp_space, hue_method);
        }
        i = j;
    }
    return g.stops[last_idx].color;
}
fn gradientFracs(g: *const Gradient, line_len: f64, fracs: *[16]f64) void {
    const n: usize = @intCast(if (g.stop_count < 0) 0 else @min(g.stop_count, 16));
    for (0..16) |i| fracs[i] = if (i < n) stopPosFraction(&g.stops[i], line_len) else 0;
}
export fn if_gradient_sample(gradient: ?*const Gradient, x: f32, y: f32, width: f32, height: f32) callconv(.c) u32 {
    const g = gradient orelse return 0;
    if (g.stop_count <= 0 or width <= 0 or height <= 0 or x != x or y != y or width != width or height != height) return 0;
    if (x < -1.0e9 or x > 1.0e9 or y < -1.0e9 or y > 1.0e9 or width > 1.0e9 or height > 1.0e9) return 0;
    const geom = gradientGeom(g, width, height);
    var fracs: [16]f64 = undefined;
    gradientFracs(g, geom.line_len, &fracs);
    return gradientSampleAtT(g, gradientT(&geom, x, y, width, height), &fracs);
}
fn lutInterpColor(a: u32, b: u32, f: f64) u32 {
    if (a == b or !(f > 0)) return a;
    if (f >= 1) return b;
    const fi: i32 = @intFromFloat(f * 256.0);
    var out: u32 = 0;
    inline for (.{ 24, 16, 8, 0 }) |shift| {
        const av: i32 = @intCast((a >> shift) & 0xFF);
        const bv: i32 = @intCast((b >> shift) & 0xFF);
        const v: u32 = @intCast(av + @divFloor((bv - av) * fi + 128, 256));
        out |= v << shift;
    }
    return out;
}
fn atanLutApprox(lut: [*]const f32, r: f64) f64 {
    const pos = clampF(r * 1024.0, 0.0, 1024.0);
    const idx: usize = @min(1023, @as(usize, @intFromFloat(pos)));
    const f = pos - @as(f64, @floatFromInt(idx));
    const a: f64 = lut[idx];
    const b: f64 = lut[idx + 1];
    return a + (b - a) * f;
}
fn conicFastT(geom: *const GradGeom, dx: f64, dy: f64, lut: [*]const f32) f64 {
    const a = dx;
    const b = -dy;
    if (a == 0 and b == 0) {
        const turns0 = -geom.angle / 360.0;
        return turns0 - @floor(turns0);
    }
    const ax = fabs(a);
    const bx = fabs(b);
    var theta: f64 = undefined;
    if (bx >= ax) {
        const phi = atanLutApprox(lut, ax / bx);
        theta = if (b >= 0) (if (a >= 0) phi else -phi) else (if (a >= 0) PI - phi else phi - PI);
    } else {
        const phi = atanLutApprox(lut, bx / ax);
        theta = if (a >= 0) (if (b >= 0) PI / 2.0 - phi else PI / 2.0 + phi) else (if (b >= 0) phi - PI / 2.0 else -PI / 2.0 - phi);
    }
    const turns = theta / (2.0 * PI) - geom.angle / 360.0;
    return turns - @floor(turns);
}
export fn if_paint_gradient(pixels: ?[*]u32, fb_width: c_int, fb_height: c_int, x: f32, y: f32, w: f32, h: f32, gradient: ?*const Gradient) callconv(.c) c_int {
    const px = pixels orelse return abi.ERR_INVALID;
    const g = gradient orelse return abi.ERR_INVALID;
    if (fb_width <= 0 or fb_height <= 0 or w <= 0 or h <= 0 or x != x or y != y or w != w or h != h or x < -1.0e9 or x > 1.0e9 or y < -1.0e9 or y > 1.0e9 or w > 1.0e9 or h > 1.0e9) return abi.ERR_INVALID;
    const geom = gradientGeom(g, w, h);
    var fracs: [16]f64 = undefined;
    gradientFracs(g, geom.line_len, &fracs);
    const n: usize = @intCast(if (g.stop_count < 0) 0 else @min(g.stop_count, 16));
    var first_idx: usize = 0;
    while (first_idx < n and stopKindIsHint(g.stops[first_idx].pos_kind)) first_idx += 1;
    var last_idx: usize = if (n == 0) 0 else n - 1;
    while (last_idx > first_idx and stopKindIsHint(g.stops[last_idx].pos_kind)) last_idx -= 1;
    const first_pos = if (n == 0) 0 else fracs[first_idx];
    const last_pos = if (n == 0) 0 else fracs[last_idx];
    const gx_start: i64 = clipLo(x, fb_width);
    const gx_end: i64 = clipHi(@as(f64, x) + w - 0.001, fb_width);
    const gy_start: i64 = clipLo(y, fb_height);
    const gy_end: i64 = clipHi(@as(f64, y) + h - 0.001, fb_height);
    if (gx_end < gx_start or gy_end < gy_start) return abi.OK;
    const visible_area = @as(f64, @floatFromInt(gx_end - gx_start + 1)) * @as(f64, @floatFromInt(gy_end - gy_start + 1));
    var use_lut = n >= 2 and first_idx < n and last_pos > first_pos and visible_area > 16384;
    if (use_lut) {
        const range = last_pos - first_pos;
        var i: usize = first_idx;
        while (i < last_idx) {
            var j = i + 1;
            while (j <= last_idx and stopKindIsHint(g.stops[j].pos_kind)) j += 1;
            if (j > last_idx) break;
            if (fracs[j] - fracs[i] < range / 1024.0) use_lut = false;
            i = j;
        }
    }
    const lut_scale: f64 = if (last_pos > first_pos) 4096.0 / (last_pos - first_pos) else 0;
    const lut_raw = if (use_lut) c.malloc(4097 * @sizeOf(u32)) else null;
    if (use_lut and lut_raw == null) use_lut = false;
    defer c.free(lut_raw);
    const lut: [*]u32 = if (lut_raw) |raw| @ptrCast(@alignCast(raw)) else undefined;
    if (use_lut) {
        for (0..4097) |i| {
            const t = first_pos + (last_pos - first_pos) * @as(f64, @floatFromInt(i)) / 4096.0;
            lut[i] = gradientSampleAtT(g, t, &fracs);
        }
        lut[0] = g.stops[first_idx].color;
        lut[4096] = g.stops[last_idx].color;
    }
    const atan_raw = if (use_lut and geom.base_kind == 2) c.malloc(1025 * @sizeOf(f32)) else null;
    defer c.free(atan_raw);
    const atan_lut: [*]f32 = if (atan_raw) |raw| @ptrCast(@alignCast(raw)) else undefined;
    const use_fast_conic = use_lut and geom.base_kind == 2 and atan_raw != null;
    if (use_fast_conic) {
        for (0..1025) |i| atan_lut[i] = @floatCast(atan2(@as(f64, @floatFromInt(i)) / 1024.0, 1.0));
    }
    var py: i64 = gy_start;
    const y_end: i64 = gy_end;
    while (py <= y_end) : (py += 1) {
        var pxx: i64 = gx_start;
        const x_end: i64 = gx_end;
        const ly: f64 = @as(f64, @floatFromInt(py)) + 0.5 - y;
        var lin_t: f64 = 0;
        var lin_step: f64 = 0;
        var rad_nx: f64 = 0;
        var rad_q: f64 = 0;
        var rad_step: f64 = 0;
        var rad_ny: f64 = 0;
        var conic_dx: f64 = 0;
        var since_reset: usize = 0;
        if (geom.base_kind == 0) {
            const lx0: f64 = @as(f64, @floatFromInt(pxx)) + 0.5 - x;
            lin_t = 0.5 + ((lx0 - w / 2) * geom.dx + (ly - h / 2) * geom.dy) / geom.line_len;
            lin_step = geom.dx / geom.line_len;
        } else if (geom.base_kind == 1) {
            const lx0: f64 = @as(f64, @floatFromInt(pxx)) + 0.5 - x;
            rad_nx = (lx0 - geom.cx) / geom.rx;
            rad_ny = (ly - geom.cy) / geom.ry;
            rad_q = rad_nx * rad_nx + rad_ny * rad_ny;
            rad_step = 1.0 / geom.rx;
        } else if (use_fast_conic) {
            conic_dx = @as(f64, @floatFromInt(pxx)) + 0.5 - x - geom.cx;
        }
        while (pxx <= x_end) : (pxx += 1) {
            var t: f64 = undefined;
            if (geom.base_kind == 0) {
                t = lin_t;
                lin_t += lin_step;
            } else if (geom.base_kind == 1) {
                if (since_reset >= 1024) {
                    const lx: f64 = @as(f64, @floatFromInt(pxx)) + 0.5 - x;
                    rad_nx = (lx - geom.cx) / geom.rx;
                    rad_q = rad_nx * rad_nx + rad_ny * rad_ny;
                    since_reset = 0;
                }
                t = @sqrt(@max(0.0, rad_q));
                rad_q += 2.0 * rad_nx * rad_step + rad_step * rad_step;
                rad_nx += rad_step;
                since_reset += 1;
            } else if (use_fast_conic) {
                t = conicFastT(&geom, conic_dx, ly - geom.cy, atan_lut);
                conic_dx += 1.0;
            } else {
                t = gradientT(&geom, @as(f64, @floatFromInt(pxx)) + 0.5 - x, ly, w, h);
            }
            var col: u32 = undefined;
            if (use_lut) {
                var tt = t;
                if (g.repeating) {
                    const period = last_pos - first_pos;
                    tt = first_pos + (tt - first_pos) - @floor((tt - first_pos) / period) * period;
                }
                if (!(tt > first_pos)) {
                    col = g.stops[first_idx].color;
                } else if (tt >= last_pos) {
                    col = g.stops[last_idx].color;
                } else {
                    const pos = (tt - first_pos) * lut_scale;
                    const pos_floor = @floor(pos);
                    const idx: usize = if (!(pos > 0)) 0 else if (pos >= 4095) 4095 else @intFromFloat(pos_floor);
                    col = lutInterpColor(lut[idx], lut[idx + 1], pos - pos_floor);
                }
            } else {
                col = gradientSampleAtT(g, t, &fracs);
            }
            const alpha = col & 0xFF;
            const idx: usize = @intCast(py * fb_width + pxx);
            if (alpha == 0) {
                if ((px[idx] & 0xFF) == 0) px[idx] = 0;
                continue;
            }
            if (alpha == 0xFF) {
                px[idx] = col;
            } else {
                px[idx] = blendOver(px[idx], @floatFromInt((col >> 24) & 0xFF), @floatFromInt((col >> 16) & 0xFF), @floatFromInt((col >> 8) & 0xFF), @floatFromInt(alpha));
            }
        }
    }
    return abi.OK;
}
