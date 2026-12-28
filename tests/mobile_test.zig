const std = @import("std");
const mobile = @import("mobile");

export fn if_dom_get_attr(node: ?*const anyopaque, name: ?[*:0]const u8) ?[*:0]const u8 {
    _ = node;
    _ = name;
    return null;
}

fn check(cond: bool, label: []const u8) void {
    if (!cond) {
        std.debug.print("FAIL {s}\n", .{label});
        std.process.exit(1);
    }
    std.debug.print("ok {s}\n", .{label});
}

pub fn main() void {
    var meta: mobile.ViewportMeta = .{};
    _ = mobile.if_mobile_parse_viewport("width=device-width, initial-scale=1", &meta);
    check(meta.present and meta.width_kind == 1 and meta.initial_scale == 1, "parse device-width");
    var layout: mobile.LayoutViewport = .{};
    _ = mobile.if_mobile_compute_viewport(&meta, mobile.MODE_MOBILE, 390, 844, 2, &layout);
    check(layout.layout_width == 390 and layout.scale == 1 and layout.layout_height == 844, "compute 390");
    _ = mobile.if_mobile_parse_viewport("width=800, user-scalable=no, maximum-scale=2", &meta);
    _ = mobile.if_mobile_compute_viewport(&meta, mobile.MODE_MOBILE, 390, 844, 2, &layout);
    check(layout.layout_width == 800 and !layout.user_scalable and layout.minimum_scale == layout.maximum_scale, "compute fixed width no-scale");
    _ = mobile.if_mobile_compute_viewport(null, mobile.MODE_MOBILE, 390, 844, 2, &layout);
    check(layout.layout_width == 980, "compute no meta 980");
    _ = mobile.if_mobile_parse_viewport("initial-scale=0.5", &meta);
    _ = mobile.if_mobile_compute_viewport(&meta, mobile.MODE_MOBILE, 390, 844, 2, &layout);
    check(layout.layout_width == 780 and layout.scale == 0.5, "compute initial-scale");
    _ = mobile.if_mobile_compute_viewport(&meta, mobile.MODE_DESKTOP, 1280, 800, 1, &layout);
    check(layout.layout_width == 1280 and layout.scale == 1, "desktop ignores meta");

    mobile.if_mobile_set_mode(mobile.MODE_MOBILE);
    mobile.if_mobile_set_device(390, 844, 2);
    _ = mobile.if_mobile_parse_viewport("width=device-width, initial-scale=1", &meta);
    mobile.if_mobile_apply_meta(&meta);
    mobile.if_mobile_set_content_size(390, 3000);
    check(std.mem.indexOf(u8, std.mem.span(mobile.if_mobile_user_agent()), "Mobile") != null, "mobile UA");
    mobile.if_mobile_set_mode(mobile.MODE_DESKTOP);
    check(std.mem.indexOf(u8, std.mem.span(mobile.if_mobile_user_agent()), "Mobile") == null, "desktop UA");
    mobile.if_mobile_set_mode(mobile.MODE_MOBILE);
    mobile.if_mobile_apply_meta(&meta);

    var ev: mobile.TouchEvent = .{};
    _ = mobile.if_mobile_touch_feed(mobile.TOUCH_DOWN, 0, 100, 100, 1000, &ev);
    const tapped = mobile.if_mobile_touch_feed(mobile.TOUCH_UP, 0, 101, 102, 1100, &ev);
    check(tapped != 0 and ev.type == mobile.EVENT_TAP and ev.x == 101, "tap");
    _ = mobile.if_mobile_touch_feed(mobile.TOUCH_DOWN, 0, 200, 600, 2000, &ev);
    var scrolled = false;
    var t: i64 = 2016;
    var y: f32 = 600;
    while (t < 2200) : (t += 16) {
        y -= 20;
        if (mobile.if_mobile_touch_feed(mobile.TOUCH_MOVE, 0, 200, y, t, &ev) != 0) {
            if (ev.type == mobile.EVENT_SCROLL) scrolled = true;
        }
    }
    check(scrolled and mobile.if_mobile_scroll_y() > 100, "scroll drag");
    const flung = mobile.if_mobile_touch_feed(mobile.TOUCH_UP, 0, 200, y, t, &ev);
    check(flung != 0 and (ev.type == mobile.EVENT_FLING or ev.type == mobile.EVENT_SCROLL_END), "fling or scroll end");
    var guard: usize = 0;
    var now = t;
    while (guard < 200) : (guard += 1) {
        now += 16;
        if (mobile.if_mobile_touch_poll(now, &ev) == 0) break;
        if (ev.type == mobile.EVENT_SCROLL_END) break;
    }
    check(mobile.if_mobile_scroll_y() <= 3000 - 844, "scroll clamped");

    mobile.if_mobile_set_scroll(0, 0);
    _ = mobile.if_mobile_touch_feed(mobile.TOUCH_DOWN, 0, 150, 400, 5000, &ev);
    _ = mobile.if_mobile_touch_feed(mobile.TOUCH_DOWN, 1, 250, 400, 5010, &ev);
    const pinched = mobile.if_mobile_touch_feed(mobile.TOUCH_MOVE, 1, 350, 400, 5050, &ev);
    check(pinched != 0 and ev.type == mobile.EVENT_PINCH and ev.scale > 1.5, "pinch zoom in");
    _ = mobile.if_mobile_touch_feed(mobile.TOUCH_UP, 1, 350, 400, 5100, &ev);
    _ = mobile.if_mobile_touch_feed(mobile.TOUCH_UP, 0, 150, 400, 5110, &ev);

    _ = mobile.if_mobile_rotate();
    _ = mobile.if_mobile_layout(&layout);
    check(layout.device_width == 844 and layout.device_height == 390 and layout.layout_width == 844, "rotate landscape");
    _ = mobile.if_mobile_rotate();
    _ = mobile.if_mobile_layout(&layout);
    check(layout.layout_width == 390, "rotate back");

    check(mobile.if_mobile_parse_text_size_adjust("html{-webkit-text-size-adjust:none}", 35) == 100, "text-size-adjust none");
    check(mobile.if_mobile_parse_text_size_adjust("p{text-size-adjust:150%}", 25) == 150, "text-size-adjust 150");

    const src = [_]u32{ 0xFF0000FF, 0x00FF00FF, 0x0000FFFF, 0xFFFFFFFF };
    var dst: [16]u32 = undefined;
    check(mobile.if_mobile_resample(&src, 2, 2, &dst, 4, 4) == 0, "resample up");
    var small: [1]u32 = undefined;
    check(mobile.if_mobile_resample(&src, 2, 2, &small, 1, 1) == 0, "resample down");

    var prelude: [4096]u8 = undefined;
    const n = mobile.if_mobile_js_prelude(&prelude, prelude.len);
    check(n > 100 and std.mem.indexOf(u8, prelude[0..n], "devicePixelRatio") != null, "js prelude");
    std.debug.print("ALL PASS\n", .{});
}
