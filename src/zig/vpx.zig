const abi = @import("abi.zig");
const c = abi.c;

pub const BoolDec = struct {
    data: [*]const u8,
    len: usize,
    pos: usize = 0,
    value: u32 = 0,
    range: u32 = 255,
    bit_count: i32 = -8,
    ok: bool = true,
    pub fn init(data: [*]const u8, len: usize) BoolDec {
        var self = BoolDec{ .data = data, .len = len };
        self.value = (self.nextByte() << 8) | self.nextByte();
        return self;
    }
    fn nextByte(self: *BoolDec) u32 {
        if (self.pos >= self.len) {
            return 0;
        }
        const b = self.data[self.pos];
        self.pos += 1;
        return b;
    }
    pub fn read(self: *BoolDec, probability: u32) u32 {
        const split: u32 = 1 + (((self.range - 1) * probability) >> 8);
        var bit: u32 = 0;
        if (self.value >= (split << 8)) {
            bit = 1;
            self.range -= split;
            self.value -= split << 8;
        } else {
            self.range = split;
        }
        while (self.range < 128) {
            self.value <<= 1;
            self.range <<= 1;
            self.bit_count += 1;
            if (self.bit_count == 0) {
                self.bit_count = -8;
                self.value |= self.nextByte();
            }
        }
        return bit;
    }
    pub fn literal(self: *BoolDec, bits: u32) u32 {
        var v: u32 = 0;
        var i: u32 = 0;
        while (i < bits) : (i += 1) v = (v << 1) | self.read(128);
        return v;
    }
    pub fn signedLiteral(self: *BoolDec, bits: u32) i32 {
        const v: i32 = @intCast(self.literal(bits));
        return if (self.read(128) == 1) -v else v;
    }
    pub fn tree(self: *BoolDec, nodes: []const i32, probs: []const u8, start: usize) u32 {
        var i: usize = start;
        while (true) {
            const bit = self.read(probs[i >> 1]);
            const v = nodes[i + bit];
            if (v <= 0) return @intCast(-v);
            i = @intCast(v);
        }
    }
};

const dc_qlookup = [128]i32{ 4, 5, 6, 7, 8, 9, 10, 10, 11, 12, 13, 14, 15, 16, 17, 17, 18, 19, 20, 20, 21, 21, 22, 22, 23, 23, 24, 25, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 76, 77, 78, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 93, 95, 96, 98, 100, 101, 102, 104, 106, 108, 110, 112, 114, 116, 118, 122, 124, 126, 128, 130, 132, 134, 136, 138, 140, 143, 145, 148, 151, 154, 157 };
const ac_qlookup = [128]i32{ 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 60, 62, 64, 66, 68, 70, 72, 74, 76, 78, 80, 82, 84, 86, 88, 90, 92, 94, 96, 98, 100, 102, 104, 106, 108, 110, 112, 114, 116, 119, 122, 125, 128, 131, 134, 137, 140, 143, 146, 149, 152, 155, 158, 161, 164, 167, 170, 173, 177, 181, 185, 189, 193, 197, 201, 205, 209, 213, 217, 221, 225, 229, 234, 239, 245, 249, 254, 259, 264, 269, 274, 279, 284 };
const coef_bands = [16]usize{ 0, 1, 2, 3, 6, 4, 5, 6, 6, 6, 6, 6, 6, 6, 6, 7 };
const zigzag = [16]usize{ 0, 1, 4, 8, 5, 2, 3, 6, 9, 12, 13, 10, 7, 11, 14, 15 };
const coeff_tree = [22]i32{ -11, 2, 0, 4, -1, 6, 8, 12, -2, 10, -3, -4, 14, 16, -5, -6, 18, 20, -7, -8, -9, -10 };
const cat_base = [6]i32{ 5, 7, 11, 19, 35, 67 };
const cat_probs = [6][]const u8{ &.{159}, &.{ 165, 145 }, &.{ 173, 148, 140 }, &.{ 176, 155, 140, 135 }, &.{ 180, 157, 141, 134, 130 }, &.{ 254, 254, 243, 230, 196, 177, 153, 140, 133, 130, 129 } };
const kf_ymode_tree = [8]i32{ -4, 2, 4, 6, 0, -1, -2, -3 };
const kf_ymode_prob = [4]u8{ 145, 156, 163, 128 };
const ymode_tree = [8]i32{ 0, 2, 4, 6, -1, -2, -3, -4 };
const uv_mode_tree = [6]i32{ 0, 2, -1, 4, -2, -3 };
const kf_uv_mode_prob = [3]u8{ 142, 114, 183 };
const bmode_tree = [18]i32{ 0, 2, -1, 4, -2, 6, 8, 12, -3, 10, -5, -6, -4, 14, -7, 16, -8, -9 };
const segment_tree = [6]i32{ 2, 4, 0, -1, -2, -3 };

const default_coef_probs = [1056]u8{
    128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
    253, 136, 254, 255, 228, 219, 128, 128, 128, 128, 128, 189, 129, 242, 255, 227, 213, 255, 219, 128, 128, 128, 106, 126, 227, 252, 214, 209, 255, 255, 128, 128, 128,
    1,   98,  248, 255, 236, 226, 255, 255, 128, 128, 128, 181, 133, 238, 254, 221, 234, 255, 154, 128, 128, 128, 78,  134, 202, 247, 198, 180, 255, 219, 128, 128, 128,
    1,   185, 249, 255, 243, 255, 128, 128, 128, 128, 128, 184, 150, 247, 255, 236, 224, 128, 128, 128, 128, 128, 77,  110, 216, 255, 236, 230, 128, 128, 128, 128, 128,
    1,   101, 251, 255, 241, 255, 128, 128, 128, 128, 128, 170, 139, 241, 252, 236, 209, 255, 255, 128, 128, 128, 37,  116, 196, 243, 228, 255, 255, 255, 128, 128, 128,
    1,   204, 254, 255, 245, 255, 128, 128, 128, 128, 128, 207, 160, 250, 255, 238, 128, 128, 128, 128, 128, 128, 102, 103, 231, 255, 211, 171, 128, 128, 128, 128, 128,
    1,   152, 252, 255, 240, 255, 128, 128, 128, 128, 128, 177, 135, 243, 255, 234, 225, 128, 128, 128, 128, 128, 80,  129, 211, 255, 194, 224, 128, 128, 128, 128, 128,
    1,   1,   255, 128, 128, 128, 128, 128, 128, 128, 128, 246, 1,   255, 128, 128, 128, 128, 128, 128, 128, 128, 255, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
    198, 35,  237, 223, 193, 187, 162, 160, 145, 155, 62,  131, 45,  198, 221, 172, 176, 220, 157, 252, 221, 1,   68,  47,  146, 208, 149, 167, 221, 162, 255, 223, 128,
    1,   149, 241, 255, 221, 224, 255, 255, 128, 128, 128, 184, 141, 234, 253, 222, 220, 255, 199, 128, 128, 128, 81,  99,  181, 242, 176, 190, 249, 202, 255, 255, 128,
    1,   129, 232, 253, 214, 197, 242, 196, 255, 255, 128, 99,  121, 210, 250, 201, 198, 255, 202, 128, 128, 128, 23,  91,  163, 242, 170, 187, 247, 210, 255, 255, 128,
    1,   200, 246, 255, 234, 255, 128, 128, 128, 128, 128, 109, 178, 241, 255, 231, 245, 255, 255, 128, 128, 128, 44,  130, 201, 253, 205, 192, 255, 255, 128, 128, 128,
    1,   132, 239, 251, 219, 209, 255, 165, 128, 128, 128, 94,  136, 225, 251, 218, 190, 255, 255, 128, 128, 128, 22,  100, 174, 245, 186, 161, 255, 199, 128, 128, 128,
    1,   182, 249, 255, 232, 235, 128, 128, 128, 128, 128, 124, 143, 241, 255, 227, 234, 128, 128, 128, 128, 128, 35,  77,  181, 251, 193, 211, 255, 205, 128, 128, 128,
    1,   157, 247, 255, 236, 231, 255, 255, 128, 128, 128, 121, 141, 235, 255, 225, 227, 255, 255, 128, 128, 128, 45,  99,  188, 251, 195, 217, 255, 224, 128, 128, 128,
    1,   1,   251, 255, 213, 255, 128, 128, 128, 128, 128, 203, 1,   248, 255, 255, 128, 128, 128, 128, 128, 128, 137, 1,   177, 255, 224, 255, 128, 128, 128, 128, 128,
    253, 9,   248, 251, 207, 208, 255, 192, 128, 128, 128, 175, 13,  224, 243, 193, 185, 249, 198, 255, 255, 128, 73,  17,  171, 221, 161, 179, 236, 167, 255, 234, 128,
    1,   95,  247, 253, 212, 183, 255, 255, 128, 128, 128, 239, 90,  244, 250, 211, 209, 255, 255, 128, 128, 128, 155, 77,  195, 248, 188, 195, 255, 255, 128, 128, 128,
    1,   24,  239, 251, 218, 219, 255, 205, 128, 128, 128, 201, 51,  219, 255, 196, 186, 128, 128, 128, 128, 128, 69,  46,  190, 239, 201, 218, 255, 228, 128, 128, 128,
    1,   191, 251, 255, 255, 128, 128, 128, 128, 128, 128, 223, 165, 249, 255, 213, 255, 128, 128, 128, 128, 128, 141, 124, 248, 255, 255, 128, 128, 128, 128, 128, 128,
    1,   16,  248, 255, 255, 128, 128, 128, 128, 128, 128, 190, 36,  230, 255, 236, 255, 128, 128, 128, 128, 128, 149, 1,   255, 128, 128, 128, 128, 128, 128, 128, 128,
    1,   226, 255, 128, 128, 128, 128, 128, 128, 128, 128, 247, 192, 255, 128, 128, 128, 128, 128, 128, 128, 128, 240, 128, 255, 128, 128, 128, 128, 128, 128, 128, 128,
    1,   134, 252, 255, 255, 128, 128, 128, 128, 128, 128, 213, 62,  250, 255, 255, 128, 128, 128, 128, 128, 128, 55,  93,  255, 128, 128, 128, 128, 128, 128, 128, 128,
    128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128, 128,
    202, 24,  213, 235, 186, 191, 220, 160, 240, 175, 255, 126, 38,  182, 232, 169, 184, 228, 174, 255, 187, 128, 61,  46,  138, 219, 151, 178, 240, 170, 255, 216, 128,
    1,   112, 230, 250, 199, 191, 247, 159, 255, 255, 128, 166, 109, 228, 252, 211, 215, 255, 174, 128, 128, 128, 39,  77,  162, 232, 172, 180, 245, 178, 255, 255, 128,
    1,   52,  220, 246, 198, 199, 249, 220, 255, 255, 128, 124, 74,  191, 243, 183, 193, 250, 221, 255, 255, 128, 24,  71,  130, 219, 154, 170, 243, 182, 255, 255, 128,
    1,   182, 225, 249, 219, 240, 255, 224, 128, 128, 128, 149, 150, 226, 252, 216, 205, 255, 171, 128, 128, 128, 28,  108, 170, 242, 183, 194, 254, 223, 255, 255, 128,
    1,   81,  230, 252, 204, 203, 255, 192, 128, 128, 128, 123, 102, 209, 247, 188, 196, 255, 233, 128, 128, 128, 20,  95,  153, 243, 164, 173, 255, 203, 128, 128, 128,
    1,   222, 248, 255, 216, 213, 128, 128, 128, 128, 128, 168, 175, 246, 252, 235, 205, 255, 255, 128, 128, 128, 47,  116, 215, 255, 211, 212, 255, 255, 128, 128, 128,
    1,   121, 236, 253, 212, 214, 255, 255, 128, 128, 128, 141, 84,  213, 252, 201, 202, 255, 219, 128, 128, 128, 42,  80,  160, 240, 162, 185, 255, 205, 128, 128, 128,
    1,   1,   255, 128, 128, 128, 128, 128, 128, 128, 128, 244, 1,   255, 128, 128, 128, 128, 128, 128, 128, 128, 238, 1,   255, 128, 128, 128, 128, 128, 128, 128, 128,
};
const coef_update_probs = [1056]u8{
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    176, 246, 255, 255, 255, 255, 255, 255, 255, 255, 255, 223, 241, 252, 255, 255, 255, 255, 255, 255, 255, 255, 249, 253, 253, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 244, 252, 255, 255, 255, 255, 255, 255, 255, 255, 234, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 253, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 246, 254, 255, 255, 255, 255, 255, 255, 255, 255, 239, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 248, 254, 255, 255, 255, 255, 255, 255, 255, 255, 251, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 251, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 254, 253, 255, 254, 255, 255, 255, 255, 255, 255, 250, 255, 254, 255, 254, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    217, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 225, 252, 241, 253, 255, 255, 254, 255, 255, 255, 255, 234, 250, 241, 250, 253, 255, 253, 254, 255, 255, 255,
    255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 223, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 238, 253, 254, 254, 255, 255, 255, 255, 255, 255, 255,
    255, 248, 254, 255, 255, 255, 255, 255, 255, 255, 255, 249, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 253, 255, 255, 255, 255, 255, 255, 255, 255, 255, 247, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 252, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 253, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 254, 253, 255, 255, 255, 255, 255, 255, 255, 255, 250, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    186, 251, 250, 255, 255, 255, 255, 255, 255, 255, 255, 234, 251, 244, 254, 255, 255, 255, 255, 255, 255, 255, 251, 251, 243, 253, 254, 255, 254, 255, 255, 255, 255,
    255, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 236, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 251, 253, 253, 254, 254, 255, 255, 255, 255, 255, 255,
    255, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 254, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    248, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 250, 254, 252, 254, 255, 255, 255, 255, 255, 255, 255, 248, 254, 249, 253, 255, 255, 255, 255, 255, 255, 255,
    255, 253, 253, 255, 255, 255, 255, 255, 255, 255, 255, 246, 253, 253, 255, 255, 255, 255, 255, 255, 255, 255, 252, 254, 251, 254, 254, 255, 255, 255, 255, 255, 255,
    255, 254, 252, 255, 255, 255, 255, 255, 255, 255, 255, 248, 254, 253, 255, 255, 255, 255, 255, 255, 255, 255, 253, 255, 254, 254, 255, 255, 255, 255, 255, 255, 255,
    255, 251, 254, 255, 255, 255, 255, 255, 255, 255, 255, 245, 251, 254, 255, 255, 255, 255, 255, 255, 255, 255, 253, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 251, 253, 255, 255, 255, 255, 255, 255, 255, 255, 252, 253, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 252, 255, 255, 255, 255, 255, 255, 255, 255, 255, 249, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 253, 255, 255, 255, 255, 255, 255, 255, 255, 250, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
    255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 254, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255, 255,
};
const kf_bmode_prob = [900]u8{
    231, 120, 48,  89,  115, 113, 120, 152, 112, 152, 179, 64,  126, 170, 118, 46,  70,  95,  175, 69,  143, 80,  85,  82,  72,  155, 103, 56, 58, 10, 171, 218, 189, 17, 13, 152, 144, 71, 10, 38, 171, 213, 144, 34,  26, 114, 26, 17, 163, 44,  195, 21, 10,  173, 121, 24, 80,  195, 26, 62,  44, 64,  85,  170, 46, 55,  19,  136, 160, 33,  206, 71,  63, 20, 8,  114, 114, 208, 12, 9,   226, 81,  40, 11, 96,  182, 84,  29, 16,  36,
    134, 183, 89,  137, 98,  101, 106, 165, 148, 72,  187, 100, 130, 157, 111, 32,  75,  80,  66,  102, 167, 99,  74,  62,  40,  234, 128, 41, 53, 9,  178, 241, 141, 26, 8,  107, 104, 79, 12, 27, 217, 255, 87,  17,  7,  74,  43, 26, 146, 73,  166, 49, 23,  157, 65,  38, 105, 160, 51, 52,  31, 115, 128, 87,  68, 71,  44,  114, 51,  15,  186, 23,  47, 41, 14, 110, 182, 183, 21, 17,  194, 66,  45, 25, 102, 197, 189, 23, 18,  22,
    88,  88,  147, 150, 42,  46,  45,  196, 205, 43,  97,  183, 117, 85,  38,  35,  179, 61,  39,  53,  200, 87,  26,  21,  43,  232, 171, 56, 34, 51, 104, 114, 102, 29, 93, 77,  107, 54, 32, 26, 51,  1,   81,  43,  31, 39,  28, 85, 171, 58,  165, 90, 98,  64,  34,  22, 116, 206, 23, 34,  43, 166, 73,  68,  25, 106, 22,  64,  171, 36,  225, 114, 34, 19, 21, 102, 132, 188, 16, 76,  124, 62,  18, 78, 95,  85,  57,  50, 48,  51,
    193, 101, 35,  159, 215, 111, 89,  46,  111, 60,  148, 31,  172, 219, 228, 21,  18,  111, 112, 113, 77,  85,  179, 255, 38,  120, 114, 40, 42, 1,  196, 245, 209, 10, 25, 109, 100, 80, 8,  43, 154, 1,   51,  26,  71, 88,  43, 29, 140, 166, 213, 37, 43,  154, 61,  63, 30,  155, 67, 45,  68, 1,   209, 142, 78, 78,  16,  255, 128, 34,  197, 171, 41, 40, 5,  102, 211, 183, 4,  1,   221, 51,  50, 17, 168, 209, 192, 23, 25,  82,
    125, 98,  42,  88,  104, 85,  117, 175, 82,  95,  84,  53,  89,  128, 100, 113, 101, 45,  75,  79,  123, 47,  51,  128, 81,  171, 1,   57, 17, 5,  71,  102, 57,  53, 41, 49,  115, 21, 2,  10, 102, 255, 166, 23,  6,  38,  33, 13, 121, 57,  73,  26, 1,   85,  41,  10, 67,  138, 77, 110, 90, 47,  114, 101, 29, 16,  10,  85,  128, 101, 196, 26,  57, 18, 10, 102, 102, 213, 34, 20,  43,  117, 20, 15, 36,  163, 128, 68, 1,   26,
    138, 31,  36,  171, 27,  166, 38,  44,  229, 67,  87,  58,  169, 82,  115, 26,  59,  179, 63,  59,  90,  180, 59,  166, 93,  73,  154, 40, 40, 21, 116, 143, 209, 34, 39, 175, 57,  46, 22, 24, 128, 1,   54,  17,  37, 47,  15, 16, 183, 34,  223, 49, 45,  183, 46,  17, 33,  183, 6,  98,  15, 32,  183, 65,  32, 73,  115, 28,  128, 23,  128, 205, 40, 3,  9,  115, 51,  192, 18, 6,   223, 87,  37, 9,  115, 59,  77,  64, 21,  47,
    104, 55,  44,  218, 9,   54,  53,  130, 226, 64,  90,  70,  205, 40,  41,  23,  26,  57,  54,  57,  112, 184, 5,   41,  38,  166, 213, 30, 34, 26, 133, 152, 116, 10, 32, 134, 75,  32, 12, 51, 192, 255, 160, 43,  51, 39,  19, 53, 221, 26,  114, 32, 73,  255, 31,  9,  65,  234, 2,  15,  1,  118, 73,  88,  31, 35,  67,  102, 85,  55,  186, 85,  56, 21, 23, 111, 59,  205, 45, 37,  192, 55,  38, 70, 124, 73,  102, 1,  34,  98,
    102, 61,  71,  37,  34,  53,  31,  243, 192, 69,  60,  71,  38,  73,  119, 28,  222, 37,  68,  45,  128, 34,  1,   47,  11,  245, 171, 62, 17, 19, 70,  146, 85,  55, 62, 70,  75,  15, 9,  9,  64,  255, 184, 119, 16, 37,  43, 37, 154, 100, 163, 85, 160, 1,   63,  9,  92,  136, 28, 64,  32, 201, 85,  86,  6,  28,  5,   64,  255, 25,  248, 1,   56, 8,  17, 132, 137, 255, 55, 116, 128, 58,  15, 20, 82,  135, 57,  26, 121, 40,
    164, 50,  31,  137, 154, 133, 25,  35,  218, 51,  103, 44,  131, 131, 123, 31,  6,   158, 86,  40,  64,  135, 148, 224, 45,  183, 128, 22, 26, 17, 131, 240, 154, 14, 1,  209, 83,  12, 13, 54, 192, 255, 68,  47,  28, 45,  16, 21, 91,  64,  222, 7,  1,   197, 56,  21, 39,  155, 60, 138, 23, 102, 213, 85,  26, 85,  85,  128, 128, 32,  146, 171, 18, 11, 7,  63,  144, 171, 4,  4,   246, 35,  27, 10, 146, 174, 171, 12, 26,  128,
    190, 80,  35,  99,  180, 80,  126, 54,  45,  85,  126, 47,  87,  176, 51,  41,  20,  32,  101, 75,  128, 139, 118, 146, 116, 128, 85,  56, 41, 15, 176, 236, 85,  37, 9,  62,  146, 36, 19, 30, 171, 255, 97,  27,  20, 71,  30, 17, 119, 118, 255, 17, 18,  138, 101, 38, 60,  138, 55, 70,  43, 26,  142, 138, 45, 61,  62,  219, 1,   81,  188, 64,  32, 41, 20, 117, 151, 142, 20, 21,  163, 112, 19, 12, 61,  195, 128, 48, 4,   24,
};

fn clampI(v: i32, lo: i32, hi: i32) i32 {
    return if (v < lo) lo else if (v > hi) hi else v;
}
fn clamp255(v: i32) u8 {
    return @intCast(clampI(v, 0, 255));
}
fn allocBytes(n: usize) ?[*]u8 {
    if (n > 134217728) return null;
    const p = c.malloc(if (n == 0) 1 else n) orelse return null;
    return @ptrCast(p);
}
var vpx_transient_bytes: usize = 0;
const vpx_transient_ceiling: usize = 805306368;
fn vpxCounterLoad(counter: *usize) usize {
    return @atomicLoad(usize, counter, .acquire);
}
fn vpxCounterAdd(counter: *usize, delta: usize) void {
    _ = @atomicRmw(usize, counter, .Add, delta, .acq_rel);
}
fn vpxCounterSubSat(counter: *usize, delta: usize) void {
    var cur = @atomicLoad(usize, counter, .acquire);
    while (true) {
        const next = cur - @min(cur, delta);
        if (@cmpxchgWeak(usize, counter, cur, next, .acq_rel, .acquire)) |actual| {
            cur = actual;
        } else return;
    }
}
fn vpxCounterTryInc(counter: *usize, limit: usize) bool {
    var cur = @atomicLoad(usize, counter, .acquire);
    while (true) {
        if (cur >= limit) return false;
        if (@cmpxchgWeak(usize, counter, cur, cur + 1, .acq_rel, .acquire)) |actual| {
            cur = actual;
        } else return true;
    }
}
fn vpxRetainedBytes() usize {
    const a = vpxCounterLoad(&vp8_global_ref_bytes);
    const b = vpxCounterLoad(&vp9_global_ref_bytes);
    return a +| b;
}
fn vpxTransientReserve(need: usize) bool {
    if (need > vpx_transient_ceiling) return false;
    while (true) {
        const retained = vpxRetainedBytes();
        if (retained > vpx_transient_ceiling - need) return false;
        const cur = @atomicLoad(usize, &vpx_transient_bytes, .acquire);
        if (cur > vpx_transient_ceiling - need - retained) return false;
        if (@cmpxchgWeak(usize, &vpx_transient_bytes, cur, cur + need, .acq_rel, .acquire) == null) {
            const retained2 = vpxRetainedBytes();
            const cur2 = @atomicLoad(usize, &vpx_transient_bytes, .acquire);
            if (retained2 <= vpx_transient_ceiling and cur2 <= vpx_transient_ceiling - retained2) return true;
            vpxCounterSubSat(&vpx_transient_bytes, need);
            return false;
        }
    }
}
fn vpxTransientRelease(need: usize) void {
    vpxCounterSubSat(&vpx_transient_bytes, need);
}
fn allocI32(n: usize) ?[*]i32 {
    if (n > 33554432) return null;
    const p = c.malloc((if (n == 0) 1 else n) * 4) orelse return null;
    return @ptrCast(@alignCast(p));
}

pub const Vp8Frame = struct {
    width: usize = 0,
    height: usize = 0,
    y: ?[*]u8 = null,
    u: ?[*]u8 = null,
    v: ?[*]u8 = null,
    y_stride: usize = 0,
    uv_stride: usize = 0,
    keyframe: bool = false,
    show_frame: bool = false,
    pub fn deinit(self: *Vp8Frame) void {
        if (self.y) |p| c.free(p);
        if (self.u) |p| c.free(p);
        if (self.v) |p| c.free(p);
        self.* = .{};
    }
};

pub fn vpxFramePlaneBytes(frame: *const Vp8Frame) usize {
    if (frame.width == 0 or frame.height == 0) return 0;
    const rows_y = ((frame.height + 63) / 64) * 64;
    const rows_uv = ((frame.height + 63) / 64) * 32;
    var total: usize = 0;
    if (frame.y != null) total += frame.y_stride * rows_y;
    if (frame.u != null) total += frame.uv_stride * rows_uv;
    if (frame.v != null) total += frame.uv_stride * rows_uv;
    return total;
}
pub fn vpxFrameReserve(frame: *const Vp8Frame) usize {
    const need = vpxFramePlaneBytes(frame);
    if (need == 0) return 0;
    if (!vpxTransientReserve(need)) return 0;
    return need;
}
pub fn vpxFrameRelease(need: usize) void {
    if (need > 0) vpxTransientRelease(need);
}
const MbInfo = struct {
    segment: u8 = 0,
    skip: bool = false,
    y_mode: u8 = 0,
    uv_mode: u8 = 0,
    b_modes: [16]u8 = @splat(0),
    ref_frame: u8 = 0,
    lf_level: i32 = 0,
    inner_filter: bool = true,
    is_inter: bool = false,
    inter_mode: u8 = 0,
    mv: [2]i32 = .{ 0, 0 },
    split_mvs: [16][2]i32 = @splat(.{ 0, 0 }),
    partition: u8 = 0,
};

var vpx_destroy_quarantine: [256]?*anyopaque = @splat(null);
var vpx_destroy_quarantine_next: usize = 0;
var vpx_quarantine_lock: u32 = 0;
fn vpxQuarantineFree(p: *anyopaque) void {
    while (@atomicRmw(u32, &vpx_quarantine_lock, .Xchg, 1, .acquire) != 0) {}
    const old = vpx_destroy_quarantine[vpx_destroy_quarantine_next];
    vpx_destroy_quarantine[vpx_destroy_quarantine_next] = p;
    vpx_destroy_quarantine_next = (vpx_destroy_quarantine_next + 1) % vpx_destroy_quarantine.len;
    @atomicStore(u32, &vpx_quarantine_lock, 0, .release);
    if (old) |o| c.free(o);
}
const vp8_decoder_magic: u32 = 0x56503844;
const vp9_decoder_magic: u32 = 0x56503944;
pub const Vp8Decoder = struct {
    magic: u32 = 0,
    accounted_bytes: usize = 0,
    coef_probs: [1056]u8 = default_coef_probs,
    y_mode_probs: [4]u8 = .{ 112, 86, 140, 37 },
    uv_mode_probs: [3]u8 = .{ 162, 101, 204 },
    seg_feature_mode: u8 = 0,
    seg_quant: [4]i32 = @splat(0),
    seg_lf: [4]i32 = @splat(0),
    seg_probs: [3]u8 = @splat(255),
    lf_ref_deltas: [4]i32 = @splat(0),
    lf_mode_deltas: [4]i32 = @splat(0),
    width: usize = 0,
    height: usize = 0,
    mb_w: usize = 0,
    mb_h: usize = 0,
    refs: [3]?[*]u8 = @splat(null),
    ref_alloc_bytes: [3]usize = @splat(0),
    ref_y_stride: usize = 0,
    ref_uv_stride: usize = 0,
    seg_map: ?[*]u8 = null,
    seg_map_len: usize = 0,
    have_keyframe: bool = false,
    saved_coef_probs: [1056]u8 = default_coef_probs,
    have_saved_probs: bool = false,
    mv_probs: [2][19]u8 = default_mv_probs,
    saved_mv_probs: [2][19]u8 = default_mv_probs,
    tokens_decoded: u64 = 0,
    pub fn deinit(self: *Vp8Decoder) void {
        for (&self.refs, 0..) |*r, i| {
            if (r.*) |p| c.free(p);
            r.* = null;
            self.ref_alloc_bytes[i] = 0;
        }
        if (self.seg_map) |p| c.free(p);
        self.seg_map = null;
        self.seg_map_len = 0;
    }
};

const Header = struct {
    keyframe: bool,
    version: u32,
    show_frame: bool,
    first_part_size: usize,
    width: usize = 0,
    height: usize = 0,
    segmentation_enabled: bool = false,
    update_seg_map: bool = false,
    filter_type: u32 = 0,
    filter_level: i32 = 0,
    sharpness: i32 = 0,
    lf_delta_enabled: bool = false,
    log2_partitions: u32 = 0,
    quant_index: i32 = 0,
    y_dc_delta: i32 = 0,
    y2_dc_delta: i32 = 0,
    y2_ac_delta: i32 = 0,
    uv_dc_delta: i32 = 0,
    uv_ac_delta: i32 = 0,
    refresh_entropy_probs: bool = false,
    refresh_golden: bool = false,
    refresh_altref: bool = false,
    copy_golden: u32 = 0,
    copy_altref: u32 = 0,
    sign_bias_golden: bool = false,
    sign_bias_altref: bool = false,
    refresh_last: bool = false,
    mb_no_skip: bool = false,
    prob_skip_false: u8 = 0,
    prob_intra: u8 = 0,
    prob_last: u8 = 0,
    prob_gf: u8 = 0,
};

fn readDelta(bd: *BoolDec) i32 {
    return if (bd.read(128) == 1) bd.signedLiteral(4) else 0;
}

fn parseHeader(dec: *Vp8Decoder, data: [*]const u8, len: usize, hdr: *Header, bd_out: *BoolDec) c_int {
    if (len < 3) return abi.ERR_PARSE;
    const tag = @as(u32, data[0]) | (@as(u32, data[1]) << 8) | (@as(u32, data[2]) << 16);
    hdr.* = .{
        .keyframe = (tag & 1) == 0,
        .version = (tag >> 1) & 7,
        .show_frame = ((tag >> 4) & 1) == 1,
        .first_part_size = (tag >> 5) & 0x7ffff,
    };
    if (3 + hdr.first_part_size > len) return abi.ERR_PARSE;
    var offset: usize = 3;
    if (hdr.keyframe) {
        if (len < 10) return abi.ERR_PARSE;
        if (data[3] != 0x9d or data[4] != 0x01 or data[5] != 0x2a) return abi.ERR_PARSE;
        hdr.width = (@as(usize, data[6]) | (@as(usize, data[7]) << 8)) & 0x3fff;
        hdr.height = (@as(usize, data[8]) | (@as(usize, data[9]) << 8)) & 0x3fff;
        if (hdr.width == 0 or hdr.height == 0) return abi.ERR_PARSE;
        offset = 10;
        dec.coef_probs = default_coef_probs;
        dec.y_mode_probs = .{ 112, 86, 140, 37 };
        dec.uv_mode_probs = .{ 162, 101, 204 };
        dec.seg_probs = @splat(255);
        dec.lf_ref_deltas = @splat(0);
        dec.lf_mode_deltas = @splat(0);
        dec.mv_probs = default_mv_probs;
    } else {
        hdr.width = dec.width;
        hdr.height = dec.height;
        if (!dec.have_keyframe or hdr.width == 0) return abi.ERR_PARSE;
    }
    if (offset + hdr.first_part_size > len) return abi.ERR_PARSE;
    var bd = BoolDec.init(data + offset, hdr.first_part_size);
    if (hdr.keyframe) {
        _ = bd.read(128);
        _ = bd.read(128);
    }
    hdr.segmentation_enabled = bd.read(128) == 1;
    if (hdr.segmentation_enabled) {
        hdr.update_seg_map = bd.read(128) == 1;
        const update_feature = bd.read(128) == 1;
        if (update_feature) {
            dec.seg_feature_mode = @intCast(bd.read(128));
            for (0..4) |i| {
                dec.seg_quant[i] = if (bd.read(128) == 1) bd.signedLiteral(7) else 0;
            }
            for (0..4) |i| {
                dec.seg_lf[i] = if (bd.read(128) == 1) bd.signedLiteral(6) else 0;
            }
        }
        if (hdr.update_seg_map) {
            for (0..3) |i| {
                dec.seg_probs[i] = if (bd.read(128) == 1) @intCast(bd.literal(8)) else 255;
            }
        }
    }
    hdr.filter_type = bd.read(128);
    hdr.filter_level = @intCast(bd.literal(6));
    hdr.sharpness = @intCast(bd.literal(3));
    hdr.lf_delta_enabled = bd.read(128) == 1;
    if (hdr.lf_delta_enabled) {
        if (bd.read(128) == 1) {
            for (0..4) |i| {
                if (bd.read(128) == 1) dec.lf_ref_deltas[i] = bd.signedLiteral(6);
            }
            for (0..4) |i| {
                if (bd.read(128) == 1) dec.lf_mode_deltas[i] = bd.signedLiteral(6);
            }
        }
    }
    hdr.log2_partitions = bd.literal(2);
    hdr.quant_index = @intCast(bd.literal(7));
    hdr.y_dc_delta = readDelta(&bd);
    hdr.y2_dc_delta = readDelta(&bd);
    hdr.y2_ac_delta = readDelta(&bd);
    hdr.uv_dc_delta = readDelta(&bd);
    hdr.uv_ac_delta = readDelta(&bd);
    if (hdr.keyframe) {
        hdr.refresh_entropy_probs = bd.read(128) == 1;
        hdr.refresh_last = true;
        hdr.refresh_golden = true;
        hdr.refresh_altref = true;
    } else {
        hdr.refresh_golden = bd.read(128) == 1;
        hdr.refresh_altref = bd.read(128) == 1;
        if (!hdr.refresh_golden) hdr.copy_golden = bd.literal(2);
        if (!hdr.refresh_altref) hdr.copy_altref = bd.literal(2);
        hdr.sign_bias_golden = bd.read(128) == 1;
        hdr.sign_bias_altref = bd.read(128) == 1;
        hdr.refresh_entropy_probs = bd.read(128) == 1;
        hdr.refresh_last = bd.read(128) == 1;
    }
    const saved_probs = dec.coef_probs;
    for (0..1056) |i| {
        if (bd.read(coef_update_probs[i]) == 1) {
            dec.coef_probs[i] = @intCast(bd.literal(8));
        }
    }
    if (!hdr.refresh_entropy_probs) {
        dec.saved_coef_probs = saved_probs;
        dec.have_saved_probs = true;
    }
    hdr.mb_no_skip = bd.read(128) == 1;
    if (hdr.mb_no_skip) hdr.prob_skip_false = @intCast(bd.literal(8));
    if (!hdr.keyframe) {
        hdr.prob_intra = @intCast(bd.literal(8));
        hdr.prob_last = @intCast(bd.literal(8));
        hdr.prob_gf = @intCast(bd.literal(8));
        if (bd.read(128) == 1) {
            for (0..4) |i| dec.y_mode_probs[i] = @intCast(bd.literal(8));
        }
        if (bd.read(128) == 1) {
            for (0..3) |i| dec.uv_mode_probs[i] = @intCast(bd.literal(8));
        }
        parseMvProbUpdates(dec, &bd);
    }
    if (!bd.ok) return abi.ERR_PARSE;
    bd_out.* = bd;
    return abi.OK;
}

fn dequantFactors(hdr: *const Header, dec: *const Vp8Decoder, segment: u8, out: *[6]i32) void {
    var qi = hdr.quant_index;
    var ydc = qi + hdr.y_dc_delta;
    var y2dc = qi + hdr.y2_dc_delta;
    var y2ac = qi + hdr.y2_ac_delta;
    var uvdc = qi + hdr.uv_dc_delta;
    var uvac = qi + hdr.uv_ac_delta;
    if (hdr.segmentation_enabled) {
        if (dec.seg_feature_mode == 1) {
            qi = dec.seg_quant[segment];
        } else {
            qi = qi + dec.seg_quant[segment];
        }
        qi = clampI(qi, 0, 127);
        ydc = qi;
        y2dc = qi;
        y2ac = qi;
        uvdc = qi;
        uvac = qi;
    }
    out[0] = dc_qlookup[@intCast(clampI(ydc, 0, 127))];
    out[1] = ac_qlookup[@intCast(clampI(qi, 0, 127))];
    out[2] = dc_qlookup[@intCast(clampI(y2dc, 0, 127))] * 2;
    out[3] = @divTrunc(ac_qlookup[@intCast(clampI(y2ac, 0, 127))] * 155, 100);
    if (out[3] < 8) out[3] = 8;
    out[4] = dc_qlookup[@intCast(clampI(uvdc, 0, 127))];
    if (out[4] > 132) out[4] = 132;
    out[5] = ac_qlookup[@intCast(clampI(uvac, 0, 127))];
}

fn decodeBlock(bd: *BoolDec, probs: *const [1056]u8, block_type: usize, ctx_init: usize, first_coeff: usize, out: *[16]i32, tokens: *u64) bool {
    for (0..16) |i| out[i] = 0;
    var ctx = ctx_init;
    var prev_zero = false;
    var has_nz = false;
    var i = first_coeff;
    while (i < 16) : (i += 1) {
        const base = ((block_type * 8 + coef_bands[i]) * 3 + ctx) * 11;
        const token = bd.tree(&coeff_tree, probs[base .. base + 11], if (prev_zero) 2 else 0);
        tokens.* += 1;
        if (token == 11) break;
        var abs_val: i32 = 0;
        if (token != 0) {
            if (token <= 4) {
                abs_val = @intCast(token);
            } else {
                var extra: i32 = 0;
                for (cat_probs[token - 5]) |p| {
                    extra = extra * 2 + @as(i32, @intCast(bd.read(p)));
                }
                abs_val = cat_base[token - 5] + extra;
            }
            const sign = bd.read(128);
            out[zigzag[i]] = if (sign == 1) -abs_val else abs_val;
            has_nz = true;
        }
        ctx = if (abs_val == 0) 0 else if (abs_val == 1) 1 else 2;
        prev_zero = abs_val == 0;
    }
    return has_nz;
}

fn idct4x4(input: *const [16]i32, out: *[16]i32) void {
    var tmp: [16]i32 = undefined;
    for (0..4) |col| {
        const a1 = input[col] + input[8 + col];
        const b1 = input[col] - input[8 + col];
        var t1 = (input[4 + col] * 35468) >> 16;
        var t2 = input[12 + col] + ((input[12 + col] * 20091) >> 16);
        const c1 = t1 - t2;
        t1 = input[4 + col] + ((input[4 + col] * 20091) >> 16);
        t2 = (input[12 + col] * 35468) >> 16;
        const d1 = t1 + t2;
        tmp[col] = a1 + d1;
        tmp[12 + col] = a1 - d1;
        tmp[4 + col] = b1 + c1;
        tmp[8 + col] = b1 - c1;
    }
    for (0..4) |row| {
        const r = row * 4;
        const a1 = tmp[r] + tmp[r + 2];
        const b1 = tmp[r] - tmp[r + 2];
        var t1 = (tmp[r + 1] * 35468) >> 16;
        var t2 = tmp[r + 3] + ((tmp[r + 3] * 20091) >> 16);
        const c1 = t1 - t2;
        t1 = tmp[r + 1] + ((tmp[r + 1] * 20091) >> 16);
        t2 = (tmp[r + 3] * 35468) >> 16;
        const d1 = t1 + t2;
        out[r] = (a1 + d1 + 4) >> 3;
        out[r + 3] = (a1 - d1 + 4) >> 3;
        out[r + 1] = (b1 + c1 + 4) >> 3;
        out[r + 2] = (b1 - c1 + 4) >> 3;
    }
}

fn iwht4x4(input: *const [16]i32, out: *[16]i32) void {
    var tmp: [16]i32 = undefined;
    for (0..4) |col| {
        const a1 = input[col] + input[12 + col];
        const b1 = input[4 + col] + input[8 + col];
        const c1 = input[4 + col] - input[8 + col];
        const d1 = input[col] - input[12 + col];
        tmp[col] = a1 + b1;
        tmp[4 + col] = c1 + d1;
        tmp[8 + col] = a1 - b1;
        tmp[12 + col] = d1 - c1;
    }
    for (0..4) |row| {
        const r = row * 4;
        const a1 = tmp[r] + tmp[r + 3];
        const b1 = tmp[r + 1] + tmp[r + 2];
        const c1 = tmp[r + 1] - tmp[r + 2];
        const d1 = tmp[r] - tmp[r + 3];
        out[r] = ((a1 + b1) + 3) >> 3;
        out[r + 1] = ((c1 + d1) + 3) >> 3;
        out[r + 2] = ((a1 - b1) + 3) >> 3;
        out[r + 3] = ((d1 - c1) + 3) >> 3;
    }
}

fn avg3(x: i32, y: i32, z: i32) i32 {
    return (x + y + y + z + 2) >> 2;
}
fn avg2(x: i32, y: i32) i32 {
    return (x + y + 1) >> 1;
}

fn predictBlock(plane: [*]u8, stride: usize, x: usize, y: usize, size: usize, mode: u8) void {
    var above: [16]i32 = @splat(127);
    var left: [16]i32 = @splat(129);
    var p: i32 = 127;
    if (y > 0) {
        for (0..size) |i| above[i] = plane[(y - 1) * stride + x + i];
        p = if (x > 0) plane[(y - 1) * stride + x - 1] else 129;
    }
    if (x > 0) {
        for (0..size) |i| left[i] = plane[(y + i) * stride + x - 1];
    }
    if (mode == 0) {
        var v: i32 = 128;
        if (x > 0 and y > 0) {
            var sum: i32 = 0;
            for (0..size) |i| sum += above[i] + left[i];
            v = (sum + @as(i32, @intCast(size))) >> @intCast(if (size == 16) @as(u32, 5) else @as(u32, 4));
        } else if (y > 0) {
            var sum: i32 = 0;
            for (0..size) |i| sum += above[i];
            v = (sum + @as(i32, @intCast(size / 2))) >> @intCast(if (size == 16) @as(u32, 4) else @as(u32, 3));
        } else if (x > 0) {
            var sum: i32 = 0;
            for (0..size) |i| sum += left[i];
            v = (sum + @as(i32, @intCast(size / 2))) >> @intCast(if (size == 16) @as(u32, 4) else @as(u32, 3));
        }
        for (0..size) |r| {
            for (0..size) |col| plane[(y + r) * stride + x + col] = @intCast(v);
        }
    } else if (mode == 1) {
        for (0..size) |r| {
            for (0..size) |col| plane[(y + r) * stride + x + col] = @intCast(above[col]);
        }
    } else if (mode == 2) {
        for (0..size) |r| {
            for (0..size) |col| plane[(y + r) * stride + x + col] = @intCast(left[r]);
        }
    } else {
        for (0..size) |r| {
            for (0..size) |col| plane[(y + r) * stride + x + col] = clamp255(left[r] + above[col] - p);
        }
    }
}

fn predict4(plane: [*]u8, stride: usize, x: usize, y: usize, mb_x: usize, mb_w: usize, sub_col: usize, sub_row: usize, mode: u8, out: *[16]u8) void {
    var aa: [9]i32 = @splat(127);
    var ll: [4]i32 = @splat(129);
    if (y > 0) {
        aa[0] = if (x > 0) plane[(y - 1) * stride + x - 1] else 129;
        for (0..8) |i| {
            const xx = x + i;
            if (sub_col == 3 and sub_row > 0 and i >= 4) {
                const mb_top_y = y - sub_row * 4;
                if (mb_top_y == 0) {
                    aa[1 + i] = 127;
                } else if (mb_x + 1 >= mb_w) {
                    aa[1 + i] = plane[(mb_top_y - 1) * stride + mb_x * 16 + 15];
                } else {
                    aa[1 + i] = plane[(mb_top_y - 1) * stride + mb_x * 16 + 16 + (i - 4)];
                }
            } else if (xx < stride) {
                aa[1 + i] = plane[(y - 1) * stride + xx];
            } else {
                aa[1 + i] = plane[(y - 1) * stride + stride - 1];
            }
        }
    }
    if (x > 0) {
        for (0..4) |i| ll[i] = plane[(y + i) * stride + x - 1];
    }
    const A = aa[1..9];
    const P = aa[0];
    var E: [9]i32 = undefined;
    E[0] = ll[3];
    E[1] = ll[2];
    E[2] = ll[1];
    E[3] = ll[0];
    E[4] = P;
    E[5] = A[0];
    E[6] = A[1];
    E[7] = A[2];
    E[8] = A[3];
    var b: [16]i32 = @splat(128);
    const idx = struct {
        fn f(r: usize, col: usize) usize {
            return r * 4 + col;
        }
    }.f;
    switch (mode) {
        0 => {
            var v: i32 = 4;
            for (0..4) |i| v += A[i] + ll[i];
            v >>= 3;
            for (0..16) |i| b[i] = v;
        },
        1 => {
            for (0..4) |r| {
                for (0..4) |col| b[idx(r, col)] = clampI(ll[r] + A[col] - P, 0, 255);
            }
        },
        2 => {
            for (0..4) |col| {
                const v = avg3(if (col == 0) P else A[col - 1], A[col], A[col + 1]);
                for (0..4) |r| b[idx(r, col)] = v;
            }
        },
        3 => {
            for (0..4) |r| {
                const v = if (r == 3) avg3(ll[2], ll[3], ll[3]) else avg3(if (r == 0) P else ll[r - 1], ll[r], ll[r + 1]);
                for (0..4) |col| b[idx(r, col)] = v;
            }
        },
        4 => {
            b[idx(0, 0)] = avg3(A[0], A[1], A[2]);
            b[idx(0, 1)] = avg3(A[1], A[2], A[3]);
            b[idx(1, 0)] = b[idx(0, 1)];
            b[idx(0, 2)] = avg3(A[2], A[3], A[4]);
            b[idx(1, 1)] = b[idx(0, 2)];
            b[idx(2, 0)] = b[idx(0, 2)];
            b[idx(0, 3)] = avg3(A[3], A[4], A[5]);
            b[idx(1, 2)] = b[idx(0, 3)];
            b[idx(2, 1)] = b[idx(0, 3)];
            b[idx(3, 0)] = b[idx(0, 3)];
            b[idx(1, 3)] = avg3(A[4], A[5], A[6]);
            b[idx(2, 2)] = b[idx(1, 3)];
            b[idx(3, 1)] = b[idx(1, 3)];
            b[idx(2, 3)] = avg3(A[5], A[6], A[7]);
            b[idx(3, 2)] = b[idx(2, 3)];
            b[idx(3, 3)] = avg3(A[6], A[7], A[7]);
        },
        5 => {
            b[idx(3, 0)] = avg3(E[0], E[1], E[2]);
            b[idx(3, 1)] = avg3(E[1], E[2], E[3]);
            b[idx(2, 0)] = b[idx(3, 1)];
            b[idx(3, 2)] = avg3(E[2], E[3], E[4]);
            b[idx(2, 1)] = b[idx(3, 2)];
            b[idx(1, 0)] = b[idx(3, 2)];
            b[idx(3, 3)] = avg3(E[3], E[4], E[5]);
            b[idx(2, 2)] = b[idx(3, 3)];
            b[idx(1, 1)] = b[idx(3, 3)];
            b[idx(0, 0)] = b[idx(3, 3)];
            b[idx(2, 3)] = avg3(E[4], E[5], E[6]);
            b[idx(1, 2)] = b[idx(2, 3)];
            b[idx(0, 1)] = b[idx(2, 3)];
            b[idx(1, 3)] = avg3(E[5], E[6], E[7]);
            b[idx(0, 2)] = b[idx(1, 3)];
            b[idx(0, 3)] = avg3(E[6], E[7], E[8]);
        },
        6 => {
            b[idx(3, 0)] = avg3(E[1], E[2], E[3]);
            b[idx(2, 0)] = avg3(E[2], E[3], E[4]);
            b[idx(3, 1)] = avg3(E[3], E[4], E[5]);
            b[idx(1, 0)] = b[idx(3, 1)];
            b[idx(2, 1)] = avg2(E[4], E[5]);
            b[idx(0, 0)] = b[idx(2, 1)];
            b[idx(3, 2)] = avg3(E[4], E[5], E[6]);
            b[idx(1, 1)] = b[idx(3, 2)];
            b[idx(2, 2)] = avg2(E[5], E[6]);
            b[idx(0, 1)] = b[idx(2, 2)];
            b[idx(3, 3)] = avg3(E[5], E[6], E[7]);
            b[idx(1, 2)] = b[idx(3, 3)];
            b[idx(2, 3)] = avg2(E[6], E[7]);
            b[idx(0, 2)] = b[idx(2, 3)];
            b[idx(1, 3)] = avg3(E[6], E[7], E[8]);
            b[idx(0, 3)] = avg2(E[7], E[8]);
        },
        7 => {
            b[idx(0, 0)] = avg2(A[0], A[1]);
            b[idx(1, 0)] = avg3(A[0], A[1], A[2]);
            b[idx(2, 0)] = avg2(A[1], A[2]);
            b[idx(0, 1)] = b[idx(2, 0)];
            b[idx(1, 1)] = avg3(A[1], A[2], A[3]);
            b[idx(3, 0)] = b[idx(1, 1)];
            b[idx(2, 1)] = avg2(A[2], A[3]);
            b[idx(0, 2)] = b[idx(2, 1)];
            b[idx(3, 1)] = avg3(A[2], A[3], A[4]);
            b[idx(1, 2)] = b[idx(3, 1)];
            b[idx(2, 2)] = avg2(A[3], A[4]);
            b[idx(0, 3)] = b[idx(2, 2)];
            b[idx(3, 2)] = avg3(A[3], A[4], A[5]);
            b[idx(1, 3)] = b[idx(3, 2)];
            b[idx(2, 3)] = avg3(A[4], A[5], A[6]);
            b[idx(3, 3)] = avg3(A[5], A[6], A[7]);
        },
        8 => {
            b[idx(3, 0)] = avg2(E[0], E[1]);
            b[idx(3, 1)] = avg3(E[0], E[1], E[2]);
            b[idx(2, 0)] = avg2(E[1], E[2]);
            b[idx(3, 2)] = b[idx(2, 0)];
            b[idx(2, 1)] = avg3(E[1], E[2], E[3]);
            b[idx(3, 3)] = b[idx(2, 1)];
            b[idx(2, 2)] = avg2(E[2], E[3]);
            b[idx(1, 0)] = b[idx(2, 2)];
            b[idx(2, 3)] = avg3(E[2], E[3], E[4]);
            b[idx(1, 1)] = b[idx(2, 3)];
            b[idx(1, 2)] = avg2(E[3], E[4]);
            b[idx(0, 0)] = b[idx(1, 2)];
            b[idx(1, 3)] = avg3(E[3], E[4], E[5]);
            b[idx(0, 1)] = b[idx(1, 3)];
            b[idx(0, 2)] = avg3(E[4], E[5], E[6]);
            b[idx(0, 3)] = avg3(E[5], E[6], E[7]);
        },
        9 => {
            b[idx(0, 0)] = avg2(ll[0], ll[1]);
            b[idx(0, 1)] = avg3(ll[0], ll[1], ll[2]);
            b[idx(0, 2)] = avg2(ll[1], ll[2]);
            b[idx(1, 0)] = b[idx(0, 2)];
            b[idx(0, 3)] = avg3(ll[1], ll[2], ll[3]);
            b[idx(1, 1)] = b[idx(0, 3)];
            b[idx(1, 2)] = avg2(ll[2], ll[3]);
            b[idx(2, 0)] = b[idx(1, 2)];
            b[idx(1, 3)] = avg3(ll[2], ll[3], ll[3]);
            b[idx(2, 1)] = b[idx(1, 3)];
            const v = ll[3];
            b[idx(2, 2)] = v;
            b[idx(2, 3)] = v;
            b[idx(3, 0)] = v;
            b[idx(3, 1)] = v;
            b[idx(3, 2)] = v;
            b[idx(3, 3)] = v;
        },
        else => {},
    }
    for (0..16) |i| out[i] = clamp255(b[i]);
}

fn addResidue(plane: [*]u8, stride: usize, x: usize, y: usize, coeffs: *const [16]i32, dc_factor: i32, ac_factor: i32, dc_override: ?i32) void {
    var dq: [16]i32 = undefined;
    for (0..16) |i| {
        dq[i] = coeffs[i] * (if (i == 0) dc_factor else ac_factor);
    }
    if (dc_override) |v| dq[0] = v;
    var res: [16]i32 = undefined;
    idct4x4(&dq, &res);
    for (0..4) |r| {
        for (0..4) |col| {
            const pos = (y + r) * stride + x + col;
            plane[pos] = clamp255(@as(i32, plane[pos]) + res[r * 4 + col]);
        }
    }
}

const LfParams = struct {
    interior: i32,
    mbedge: i32,
    subbedge: i32,
    hev: i32,
};
fn lfParams(level: i32, sharpness: i32, keyframe: bool) LfParams {
    var interior = level;
    if (sharpness != 0) {
        interior >>= if (sharpness > 4) @as(u5, 2) else @as(u5, 1);
        if (interior > 9 - sharpness) interior = 9 - sharpness;
    }
    if (interior == 0) interior = 1;
    var hev: i32 = 0;
    if (keyframe) {
        if (level >= 40) hev = 2 else if (level >= 15) hev = 1;
    } else {
        if (level >= 40) hev = 3 else if (level >= 20) hev = 2 else if (level >= 15) hev = 1;
    }
    return .{ .interior = interior, .mbedge = (level + 2) * 2 + interior, .subbedge = level * 2 + interior, .hev = hev };
}
fn s8(v: i32) i32 {
    return clampI(v, -128, 127);
}
fn commonAdjust(use_outer: bool, p1: i32, p0: *i32, q0: *i32, q1: i32) i32 {
    var a = s8((if (use_outer) s8(p1 - q1) else 0) + 3 * (q0.* - p0.*));
    const b = s8(a + 3) >> 3;
    a = s8(a + 4) >> 3;
    q0.* = s8(q0.* - a);
    p0.* = s8(p0.* + b);
    return a;
}
fn filterSegment(plane: [*]u8, pos: *const [8]usize, params: LfParams, is_mb_edge: bool, simple: bool) void {
    var v: [8]i32 = undefined;
    for (0..8) |i| v[i] = @as(i32, plane[pos[i]]) - 128;
    const edge_limit = if (is_mb_edge) params.mbedge else params.subbedge;
    if (simple) {
        if (@abs(v[3] - v[4]) * 2 + @divTrunc(@abs(v[2] - v[5]), 2) <= edge_limit) {
            _ = commonAdjust(true, v[2], &v[3], &v[4], v[5]);
            plane[pos[3]] = @intCast(v[3] + 128);
            plane[pos[4]] = @intCast(v[4] + 128);
        }
        return;
    }
    const yes = @abs(v[3] - v[4]) * 2 + @divTrunc(@abs(v[2] - v[5]), 2) <= edge_limit and
        @abs(v[0] - v[1]) <= params.interior and @abs(v[1] - v[2]) <= params.interior and @abs(v[2] - v[3]) <= params.interior and
        @abs(v[7] - v[6]) <= params.interior and @abs(v[6] - v[5]) <= params.interior and @abs(v[5] - v[4]) <= params.interior;
    if (!yes) return;
    const hv = @abs(v[2] - v[3]) > params.hev or @abs(v[5] - v[4]) > params.hev;
    if (is_mb_edge) {
        if (!hv) {
            const w = s8(s8(v[2] - v[5]) + 3 * (v[4] - v[3]));
            var a = s8((27 * w + 63) >> 7);
            v[4] = s8(v[4] - a);
            v[3] = s8(v[3] + a);
            a = s8((18 * w + 63) >> 7);
            v[5] = s8(v[5] - a);
            v[2] = s8(v[2] + a);
            a = s8((9 * w + 63) >> 7);
            v[6] = s8(v[6] - a);
            v[1] = s8(v[1] + a);
            for (1..7) |i| plane[pos[i]] = @intCast(v[i] + 128);
        } else {
            _ = commonAdjust(true, v[2], &v[3], &v[4], v[5]);
            plane[pos[3]] = @intCast(v[3] + 128);
            plane[pos[4]] = @intCast(v[4] + 128);
        }
    } else {
        const a = (commonAdjust(hv, v[2], &v[3], &v[4], v[5]) + 1) >> 1;
        plane[pos[3]] = @intCast(v[3] + 128);
        plane[pos[4]] = @intCast(v[4] + 128);
        if (!hv) {
            v[5] = s8(v[5] - a);
            v[2] = s8(v[2] + a);
            plane[pos[2]] = @intCast(v[2] + 128);
            plane[pos[5]] = @intCast(v[5] + 128);
        }
    }
}
fn filterEdge(plane: [*]u8, stride: usize, x: usize, y: usize, length: usize, vertical: bool, params: LfParams, is_mb_edge: bool, simple: bool) void {
    for (0..length) |i| {
        var pos: [8]usize = undefined;
        for (0..8) |k| {
            const off: i32 = @as(i32, @intCast(k)) - 4;
            if (vertical) {
                pos[k] = (y + i) * stride + @as(usize, @intCast(@as(i32, @intCast(x)) + off));
            } else {
                pos[k] = @as(usize, @intCast(@as(i32, @intCast(y)) + off)) * stride + x + i;
            }
        }
        filterSegment(plane, &pos, params, is_mb_edge, simple);
    }
}
fn loopFilter(dec: *const Vp8Decoder, hdr: *const Header, frame: *Vp8Frame, infos: [*]MbInfo) void {
    if (hdr.filter_level == 0) return;
    const simple = hdr.filter_type == 1;
    for (0..dec.mb_h) |mb_y| {
        for (0..dec.mb_w) |mb_x| {
            const info = &infos[mb_y * dec.mb_w + mb_x];
            if (info.lf_level == 0) continue;
            const params = lfParams(info.lf_level, hdr.sharpness, hdr.keyframe);
            const yx = mb_x * 16;
            const yy = mb_y * 16;
            const cx = mb_x * 8;
            const cy = mb_y * 8;
            if (mb_x > 0) {
                filterEdge(frame.y.?, frame.y_stride, yx, yy, 16, true, params, true, simple);
                if (!simple) {
                    filterEdge(frame.u.?, frame.uv_stride, cx, cy, 8, true, params, true, false);
                    filterEdge(frame.v.?, frame.uv_stride, cx, cy, 8, true, params, true, false);
                }
            }
            if (info.inner_filter) {
                for ([_]usize{ 4, 8, 12 }) |dx| {
                    filterEdge(frame.y.?, frame.y_stride, yx + dx, yy, 16, true, params, false, simple);
                }
                if (!simple) {
                    filterEdge(frame.u.?, frame.uv_stride, cx + 4, cy, 8, true, params, false, false);
                    filterEdge(frame.v.?, frame.uv_stride, cx + 4, cy, 8, true, params, false, false);
                }
            }
            if (mb_y > 0) {
                filterEdge(frame.y.?, frame.y_stride, yx, yy, 16, false, params, true, simple);
                if (!simple) {
                    filterEdge(frame.u.?, frame.uv_stride, cx, cy, 8, false, params, true, false);
                    filterEdge(frame.v.?, frame.uv_stride, cx, cy, 8, false, params, true, false);
                }
            }
            if (info.inner_filter) {
                for ([_]usize{ 4, 8, 12 }) |dy| {
                    filterEdge(frame.y.?, frame.y_stride, yx, yy + dy, 16, false, params, false, simple);
                }
                if (!simple) {
                    filterEdge(frame.u.?, frame.uv_stride, cx, cy + 4, 8, false, params, false, false);
                    filterEdge(frame.v.?, frame.uv_stride, cx, cy + 4, 8, false, params, false, false);
                }
            }
        }
    }
}

pub fn vp8DecodeFrame(dec: *Vp8Decoder, data: [*]const u8, len: usize, frame: *Vp8Frame) c_int {
    var hdr: Header = undefined;
    var bd: BoolDec = undefined;
    const saved_coef = dec.coef_probs;
    const saved_mv = dec.mv_probs;
    const saved_y_mode = dec.y_mode_probs;
    const saved_uv_mode = dec.uv_mode_probs;
    const saved_seg_probs = dec.seg_probs;
    const saved_seg_quant = dec.seg_quant;
    const saved_seg_lf = dec.seg_lf;
    const saved_seg_feature = dec.seg_feature_mode;
    const saved_lf_ref = dec.lf_ref_deltas;
    const saved_lf_mode = dec.lf_mode_deltas;
    const saved_saved_coef = dec.saved_coef_probs;
    const saved_saved_mv = dec.saved_mv_probs;
    const saved_have_saved = dec.have_saved_probs;
    var decode_ok = false;
    defer if (!decode_ok) {
        dec.coef_probs = saved_coef;
        dec.mv_probs = saved_mv;
        dec.y_mode_probs = saved_y_mode;
        dec.uv_mode_probs = saved_uv_mode;
        dec.seg_probs = saved_seg_probs;
        dec.seg_quant = saved_seg_quant;
        dec.seg_lf = saved_seg_lf;
        dec.seg_feature_mode = saved_seg_feature;
        dec.lf_ref_deltas = saved_lf_ref;
        dec.lf_mode_deltas = saved_lf_mode;
        dec.saved_coef_probs = saved_saved_coef;
        dec.saved_mv_probs = saved_saved_mv;
        dec.have_saved_probs = saved_have_saved;
    };
    const rc = parseHeader(dec, data, len, &hdr, &bd);
    if (rc != abi.OK) return rc;
    if (hdr.width > 16384 or hdr.height > 16384 or hdr.width * hdr.height > 33554432) return abi.ERR_INVALID;
    const vp8_mb_w = (hdr.width + 15) / 16;
    const vp8_mb_h = (hdr.height + 15) / 16;
    const vp8_planes = vp8_mb_w * 16 * vp8_mb_h * 16 + 2 * (vp8_mb_w * 8 * vp8_mb_h * 8);
    const vp8_seg_new: usize = if (hdr.keyframe and (dec.seg_map == null or dec.seg_map_len != vp8_mb_w * vp8_mb_h)) vp8_mb_w * vp8_mb_h else 0;
    const vp8_transient_need = vp8_planes * 2 + vp8_mb_w * vp8_mb_h * @sizeOf(MbInfo) + vp8_mb_w * 13 + vp8_seg_new;
    if (!vpxTransientReserve(vp8_transient_need)) return abi.ERR_OOM;
    defer vpxTransientRelease(vp8_transient_need);
    if (hdr.keyframe) {
        const new_mb_w = (hdr.width + 15) / 16;
        const new_mb_h = (hdr.height + 15) / 16;
        if (dec.have_keyframe and (new_mb_w != dec.mb_w or new_mb_h != dec.mb_h)) {
            for (&dec.refs, 0..) |*r, i| {
                if (r.*) |ptr| c.free(ptr);
                r.* = null;
                dec.ref_alloc_bytes[i] = 0;
            }
            dec.ref_y_stride = 0;
            dec.ref_uv_stride = 0;
        }
        dec.width = hdr.width;
        dec.height = hdr.height;
        dec.mb_w = new_mb_w;
        dec.mb_h = new_mb_h;
        dec.have_keyframe = true;
        const seg_need = dec.mb_w * dec.mb_h;
        if (dec.seg_map == null or dec.seg_map_len != seg_need) {
            const next_seg = allocBytes(seg_need) orelse {
                if (dec.seg_map) |old_seg| c.free(old_seg);
                dec.seg_map = null;
                dec.seg_map_len = 0;
                vp8SyncAccounted(dec);
                return abi.ERR_OOM;
            };
            if (dec.seg_map) |old_seg| c.free(old_seg);
            dec.seg_map = next_seg;
            dec.seg_map_len = seg_need;
        }
        if (dec.seg_map) |p| _ = c.memset(p, 0, seg_need);
        vp8SyncAccounted(dec);
    }
    frame.deinit();
    frame.width = hdr.width;
    frame.height = hdr.height;
    frame.keyframe = hdr.keyframe;
    frame.show_frame = hdr.show_frame;
    frame.y_stride = dec.mb_w * 16;
    frame.uv_stride = dec.mb_w * 8;
    frame.y = allocBytes(frame.y_stride * dec.mb_h * 16);
    frame.u = allocBytes(frame.uv_stride * dec.mb_h * 8);
    frame.v = allocBytes(frame.uv_stride * dec.mb_h * 8);
    if (frame.y == null or frame.u == null or frame.v == null) return abi.ERR_OOM;
    const num_partitions: usize = @as(usize, 1) << @intCast(hdr.log2_partitions);
    var part_data: [8][*]const u8 = undefined;
    var part_len: [8]usize = @splat(0);
    const token_start = (if (hdr.keyframe) @as(usize, 10) else @as(usize, 3)) + hdr.first_part_size;
    if (token_start > len) return abi.ERR_PARSE;
    var cursor = token_start;
    if (num_partitions > 1) {
        const sizes_bytes = 3 * (num_partitions - 1);
        if (cursor + sizes_bytes > len) return abi.ERR_PARSE;
        var sizes: [7]usize = @splat(0);
        for (0..num_partitions - 1) |i| {
            sizes[i] = @as(usize, data[cursor + i * 3]) | (@as(usize, data[cursor + i * 3 + 1]) << 8) | (@as(usize, data[cursor + i * 3 + 2]) << 16);
        }
        cursor += sizes_bytes;
        for (0..num_partitions) |i| {
            part_data[i] = data + cursor;
            if (i + 1 < num_partitions) {
                part_len[i] = sizes[i];
                cursor += sizes[i];
                if (cursor > len) return abi.ERR_PARSE;
            } else {
                part_len[i] = len - cursor;
            }
        }
    } else {
        part_data[0] = data + cursor;
        part_len[0] = len - cursor;
    }
    var token_bds: [8]BoolDec = undefined;
    for (0..num_partitions) |i| token_bds[i] = BoolDec.init(part_data[i], part_len[i]);
    const infos_raw = allocBytes(dec.mb_w * dec.mb_h * @sizeOf(MbInfo)) orelse return abi.ERR_OOM;
    defer c.free(infos_raw);
    const infos: [*]MbInfo = @ptrCast(@alignCast(infos_raw));
    for (0..dec.mb_w * dec.mb_h) |i| infos[i] = .{};
    const above_nz_raw = allocBytes(dec.mb_w * 9) orelse return abi.ERR_OOM;
    defer c.free(above_nz_raw);
    _ = c.memset(above_nz_raw, 0, dec.mb_w * 9);
    const above_bmode_raw = allocBytes(dec.mb_w * 4) orelse return abi.ERR_OOM;
    defer c.free(above_bmode_raw);
    _ = c.memset(above_bmode_raw, 0, dec.mb_w * 4);
    var mv_ctx = MvContext{};
    for (0..dec.mb_h) |mb_y| {
        var left_nz: [9]u8 = @splat(0);
        var left_bmode: [4]u8 = @splat(0);
        for (0..dec.mb_w) |mb_x| {
            const info = &infos[mb_y * dec.mb_w + mb_x];
            if (hdr.segmentation_enabled and hdr.update_seg_map) {
                info.segment = @intCast(bd.tree(&segment_tree, &dec.seg_probs, 0));
            } else if (dec.seg_map) |sm| {
                info.segment = sm[mb_y * dec.mb_w + mb_x];
            }
            if (dec.seg_map) |sm| sm[mb_y * dec.mb_w + mb_x] = info.segment;
            info.skip = if (hdr.mb_no_skip) bd.read(hdr.prob_skip_false) == 1 else false;
            var is_inter = false;
            if (!hdr.keyframe) {
                is_inter = bd.read(hdr.prob_intra) == 1;
            }
            info.is_inter = is_inter;
            if (is_inter) {
                const irc = decodeInterMb(dec, &hdr, &bd, info, mb_x, mb_y, infos, &mv_ctx);
                if (irc != abi.OK) return irc;
            } else {
                info.ref_frame = 0;
                if (hdr.keyframe) {
                    info.y_mode = @intCast(bd.tree(&kf_ymode_tree, &kf_ymode_prob, 0));
                } else {
                    info.y_mode = @intCast(bd.tree(&ymode_tree, &dec.y_mode_probs, 0));
                }
                if (info.y_mode == 4) {
                    for (0..16) |j| {
                        const r = j / 4;
                        const col = j % 4;
                        if (hdr.keyframe) {
                            const a_mode: usize = if (r == 0) above_bmode_raw[mb_x * 4 + col] else info.b_modes[j - 4];
                            const l_mode: usize = if (col == 0) left_bmode[r] else info.b_modes[j - 1];
                            const base = (a_mode * 10 + l_mode) * 9;
                            info.b_modes[j] = @intCast(bd.tree(&bmode_tree, kf_bmode_prob[base .. base + 9], 0));
                        } else {
                            info.b_modes[j] = @intCast(bd.tree(&bmode_tree, &inter_bmode_probs, 0));
                        }
                    }
                } else {
                    const derived: u8 = switch (info.y_mode) {
                        0 => 0,
                        1 => 2,
                        2 => 3,
                        else => 1,
                    };
                    info.b_modes = @splat(derived);
                }
                if (hdr.keyframe) {
                    info.uv_mode = @intCast(bd.tree(&uv_mode_tree, &kf_uv_mode_prob, 0));
                } else {
                    info.uv_mode = @intCast(bd.tree(&uv_mode_tree, &dec.uv_mode_probs, 0));
                }
            }
            var level = hdr.filter_level;
            if (hdr.segmentation_enabled) {
                if (dec.seg_feature_mode == 1) {
                    level = dec.seg_lf[info.segment];
                } else {
                    level += dec.seg_lf[info.segment];
                }
            }
            if (hdr.lf_delta_enabled) {
                level += dec.lf_ref_deltas[info.ref_frame];
                if (!is_inter) {
                    if (info.y_mode == 4) level += dec.lf_mode_deltas[0];
                } else if (info.inter_mode == 2) {
                    level += dec.lf_mode_deltas[1];
                } else if (info.inter_mode == 4) {
                    level += dec.lf_mode_deltas[3];
                } else {
                    level += dec.lf_mode_deltas[2];
                }
            }
            info.lf_level = clampI(level, 0, 63);
            info.inner_filter = !(info.skip and !((!is_inter and info.y_mode == 4) or (is_inter and info.inter_mode == 4)));
            var coeffs: [25][16]i32 = @splat(@splat(0));
            const has_y2 = !((!is_inter and info.y_mode == 4) or (is_inter and info.inter_mode == 4));
            const above_nz = above_nz_raw[mb_x * 9 .. mb_x * 9 + 9];
            if (!info.skip) {
                const tbd = &token_bds[mb_y % num_partitions];
                if (has_y2) {
                    const ctx: usize = above_nz[8] + left_nz[8];
                    const nz = decodeBlock(tbd, &dec.coef_probs, 1, ctx, 0, &coeffs[24], &dec.tokens_decoded);
                    above_nz[8] = if (nz) 1 else 0;
                    left_nz[8] = above_nz[8];
                }
                for (0..16) |j| {
                    const r = j / 4;
                    const col = j % 4;
                    const ctx: usize = above_nz[col] + left_nz[r];
                    const nz = decodeBlock(tbd, &dec.coef_probs, if (has_y2) 0 else 3, ctx, if (has_y2) 1 else 0, &coeffs[j], &dec.tokens_decoded);
                    above_nz[col] = if (nz) 1 else 0;
                    left_nz[r] = above_nz[col];
                }
                for (0..8) |j| {
                    const plane_idx = j / 4;
                    const bj = j % 4;
                    const a_idx = 4 + plane_idx * 2 + (bj % 2);
                    const l_idx = 4 + plane_idx * 2 + (bj / 2);
                    const ctx: usize = above_nz[a_idx] + left_nz[l_idx];
                    const nz = decodeBlock(tbd, &dec.coef_probs, 2, ctx, 0, &coeffs[16 + j], &dec.tokens_decoded);
                    above_nz[a_idx] = if (nz) 1 else 0;
                    left_nz[l_idx] = above_nz[a_idx];
                }
                if (!tbd.ok) return abi.ERR_PARSE;
            } else {
                for (0..8) |i| {
                    above_nz[i] = 0;
                    left_nz[i] = 0;
                }
                if (has_y2) {
                    above_nz[8] = 0;
                    left_nz[8] = 0;
                }
            }
            var factors: [6]i32 = undefined;
            dequantFactors(&hdr, dec, info.segment, &factors);
            const yx = mb_x * 16;
            const yy = mb_y * 16;
            if (is_inter) {
                predictInter(dec, info, frame, mb_x, mb_y, hdr.version);
            } else if (info.y_mode == 4) {
                for (0..16) |j| {
                    const r = j / 4;
                    const col = j % 4;
                    var pred: [16]u8 = undefined;
                    predict4(frame.y.?, frame.y_stride, yx + col * 4, yy + r * 4, mb_x, dec.mb_w, col, r, info.b_modes[j], &pred);
                    for (0..4) |rr| {
                        for (0..4) |cc| frame.y.?[(yy + r * 4 + rr) * frame.y_stride + yx + col * 4 + cc] = pred[rr * 4 + cc];
                    }
                    if (!info.skip) addResidue(frame.y.?, frame.y_stride, yx + col * 4, yy + r * 4, &coeffs[j], factors[0], factors[1], null);
                }
            } else {
                predictBlock(frame.y.?, frame.y_stride, yx, yy, 16, info.y_mode);
                if (!info.skip) {
                    var y2dq: [16]i32 = undefined;
                    for (0..16) |i| y2dq[i] = coeffs[24][i] * (if (i == 0) factors[2] else factors[3]);
                    var y2out: [16]i32 = undefined;
                    iwht4x4(&y2dq, &y2out);
                    for (0..16) |j| {
                        addResidue(frame.y.?, frame.y_stride, yx + (j % 4) * 4, yy + (j / 4) * 4, &coeffs[j], factors[0], factors[1], y2out[j]);
                    }
                }
            }
            if (is_inter and !info.skip) {
                if (has_y2) {
                    var y2dq: [16]i32 = undefined;
                    for (0..16) |i| y2dq[i] = coeffs[24][i] * (if (i == 0) factors[2] else factors[3]);
                    var y2out: [16]i32 = undefined;
                    iwht4x4(&y2dq, &y2out);
                    for (0..16) |j| {
                        addResidue(frame.y.?, frame.y_stride, yx + (j % 4) * 4, yy + (j / 4) * 4, &coeffs[j], factors[0], factors[1], y2out[j]);
                    }
                } else {
                    for (0..16) |j| {
                        addResidue(frame.y.?, frame.y_stride, yx + (j % 4) * 4, yy + (j / 4) * 4, &coeffs[j], factors[0], factors[1], null);
                    }
                }
            }
            const cx = mb_x * 8;
            const cy = mb_y * 8;
            if (!is_inter) {
                predictBlock(frame.u.?, frame.uv_stride, cx, cy, 8, info.uv_mode);
                predictBlock(frame.v.?, frame.uv_stride, cx, cy, 8, info.uv_mode);
            }
            if (!info.skip) {
                for (0..4) |j| {
                    addResidue(frame.u.?, frame.uv_stride, cx + (j % 2) * 4, cy + (j / 2) * 4, &coeffs[16 + j], factors[4], factors[5], null);
                    addResidue(frame.v.?, frame.uv_stride, cx + (j % 2) * 4, cy + (j / 2) * 4, &coeffs[20 + j], factors[4], factors[5], null);
                }
            }
            for (0..4) |i| {
                above_bmode_raw[mb_x * 4 + i] = info.b_modes[12 + i];
                left_bmode[i] = info.b_modes[i * 4 + 3];
            }
            updateMvContext(&mv_ctx, info, mb_x, mb_y, dec.mb_w);
        }
    }
    if (!bd.ok) return abi.ERR_PARSE;
    loopFilter(dec, &hdr, frame, infos);
    if (!updateRefs(dec, &hdr, frame)) return abi.ERR_OOM;
    if (dec.have_saved_probs) {
        dec.coef_probs = dec.saved_coef_probs;
        dec.mv_probs = dec.saved_mv_probs;
        dec.have_saved_probs = false;
    }
    decode_ok = true;
    return abi.OK;
}

fn frameBytes(dec: *const Vp8Decoder) usize {
    return dec.mb_w * 16 * dec.mb_h * 16 + 2 * (dec.mb_w * 8 * dec.mb_h * 8);
}
var vp8_global_ref_bytes: usize = 0;
fn vp8RefsBytes(dec: *const Vp8Decoder) usize {
    var total: usize = 0;
    for (dec.ref_alloc_bytes) |b| total += b;
    if (dec.seg_map != null) total += dec.seg_map_len;
    return total;
}
fn vp8SyncAccounted(dec: *Vp8Decoder) void {
    const now = vp8RefsBytes(dec);
    if (now >= dec.accounted_bytes) {
        vpxCounterAdd(&vp8_global_ref_bytes, now - dec.accounted_bytes);
    } else {
        vpxCounterSubSat(&vp8_global_ref_bytes, dec.accounted_bytes - now);
    }
    dec.accounted_bytes = now;
}
fn vp8RefBudgetAllows(dec: *Vp8Decoder, idx: usize, need: usize) bool {
    const cur = vp8RefsBytes(dec);
    const old = dec.ref_alloc_bytes[idx];
    const projected = (if (cur > old) cur - old else 0) + need;
    if (projected > 268435456) return false;
    const vp8_global = vpxCounterLoad(&vp8_global_ref_bytes);
    const global_base = (if (vp8_global > dec.accounted_bytes) vp8_global - dec.accounted_bytes else 0) + vpxCounterLoad(&vp9_global_ref_bytes);
    return global_base <= 536870912 - projected;
}
fn copyFrameToRef(dec: *Vp8Decoder, frame: *const Vp8Frame, idx: usize) bool {
    if (frame.y == null or frame.u == null or frame.v == null) return false;
    if (frame.y_stride == 0 or frame.uv_stride == 0) return false;
    const ysize = frame.y_stride * dec.mb_h * 16;
    const uvsize = frame.uv_stride * dec.mb_h * 8;
    const need = ysize + uvsize * 2;
    if (dec.refs[idx] == null or dec.ref_alloc_bytes[idx] < need) {
        if (!vp8RefBudgetAllows(dec, idx, need)) return false;
        const next = allocBytes(need) orelse return false;
        if (dec.refs[idx]) |old| c.free(old);
        dec.refs[idx] = next;
        dec.ref_alloc_bytes[idx] = need;
    }
    dec.ref_y_stride = frame.y_stride;
    dec.ref_uv_stride = frame.uv_stride;
    const dst = dec.refs[idx] orelse return false;
    _ = c.memcpy(dst, frame.y.?, ysize);
    _ = c.memcpy(dst + ysize, frame.u.?, uvsize);
    _ = c.memcpy(dst + ysize + uvsize, frame.v.?, uvsize);
    return true;
}
fn copyRefToRef(dec: *Vp8Decoder, dst_idx: usize, src_idx: usize) bool {
    if (dec.refs[src_idx] == null) return false;
    const need = @max(frameBytes(dec), dec.ref_alloc_bytes[src_idx]);
    if (dec.ref_alloc_bytes[src_idx] < need) return false;
    if (dec.refs[dst_idx] == null or dec.ref_alloc_bytes[dst_idx] < need) {
        if (!vp8RefBudgetAllows(dec, dst_idx, need)) return false;
        const next = allocBytes(need) orelse return false;
        if (dec.refs[dst_idx]) |old| c.free(old);
        dec.refs[dst_idx] = next;
        dec.ref_alloc_bytes[dst_idx] = need;
    }
    const dst = dec.refs[dst_idx] orelse return false;
    _ = c.memcpy(dst, dec.refs[src_idx].?, need);
    return true;
}
fn updateRefs(dec: *Vp8Decoder, hdr: *const Header, frame: *const Vp8Frame) bool {
    var ok = true;
    if (!hdr.refresh_golden and hdr.copy_golden != 0) {
        if (!copyRefToRef(dec, 1, if (hdr.copy_golden == 1) 0 else 2)) ok = false;
    }
    if (!hdr.refresh_altref and hdr.copy_altref != 0) {
        if (!copyRefToRef(dec, 2, if (hdr.copy_altref == 1) 0 else 1)) ok = false;
    }
    if (hdr.refresh_golden and !copyFrameToRef(dec, frame, 1)) ok = false;
    if (hdr.refresh_altref and !copyFrameToRef(dec, frame, 2)) ok = false;
    if (hdr.refresh_last and !copyFrameToRef(dec, frame, 0)) ok = false;
    vp8SyncAccounted(dec);
    return ok;
}

const inter_bmode_probs = [9]u8{ 120, 90, 79, 133, 87, 85, 80, 111, 151 };
const default_mv_probs = [2][19]u8{
    .{ 162, 128, 225, 146, 172, 147, 214, 39, 156, 128, 129, 132, 75, 145, 178, 206, 239, 254, 254 },
    .{ 164, 128, 204, 170, 119, 235, 140, 230, 228, 128, 130, 130, 74, 148, 180, 203, 236, 254, 254 },
};
const mv_update_probs = [2][19]u8{
    .{ 237, 246, 253, 253, 254, 254, 254, 254, 254, 254, 254, 254, 254, 254, 250, 250, 252, 254, 254 },
    .{ 231, 243, 245, 253, 254, 254, 254, 254, 254, 254, 254, 254, 254, 254, 251, 251, 254, 254, 254 },
};
const mv_ref_tree = [8]i32{ -2, 2, 0, 4, -1, 6, -3, -4 };
const mode_contexts = [6][4]u8{
    .{ 7, 1, 1, 143 },
    .{ 14, 18, 14, 107 },
    .{ 135, 64, 57, 68 },
    .{ 60, 56, 128, 65 },
    .{ 159, 134, 128, 34 },
    .{ 234, 188, 128, 28 },
};
const mv_partition_tree = [6]i32{ -3, 2, -2, 4, 0, -1 };
const mv_partition_probs = [3]u8{ 110, 111, 150 };
const sub_mv_tree = [6]i32{ 0, 2, -1, 4, -2, -3 };
const sub_mv_probs = [5][3]u8{
    .{ 147, 136, 18 },
    .{ 106, 145, 1 },
    .{ 179, 121, 1 },
    .{ 223, 1, 34 },
    .{ 208, 1, 1 },
};
const small_mv_tree = [14]i32{ 2, 8, 4, 6, 0, -1, -2, -3, 10, 12, -4, -5, -6, -7 };
const sixtap_filters = [8][6]i32{
    .{ 0, 0, 128, 0, 0, 0 },
    .{ 0, -6, 123, 12, -1, 0 },
    .{ 2, -11, 108, 36, -8, 1 },
    .{ 0, -9, 93, 50, -6, 0 },
    .{ 3, -16, 77, 77, -16, 3 },
    .{ 0, -6, 50, 93, -9, 0 },
    .{ 1, -8, 36, 108, -11, 2 },
    .{ 0, -1, 12, 123, -6, 0 },
};
const bilinear_filters = [8][6]i32{
    .{ 0, 0, 128, 0, 0, 0 },
    .{ 0, 0, 112, 16, 0, 0 },
    .{ 0, 0, 96, 32, 0, 0 },
    .{ 0, 0, 80, 48, 0, 0 },
    .{ 0, 0, 64, 64, 0, 0 },
    .{ 0, 0, 48, 80, 0, 0 },
    .{ 0, 0, 32, 96, 0, 0 },
    .{ 0, 0, 16, 112, 0, 0 },
};

const MvContext = struct {
    version: u32 = 0,
};
fn updateMvContext(ctx: *MvContext, info: *const MbInfo, mb_x: usize, mb_y: usize, mb_w: usize) void {
    _ = ctx;
    _ = info;
    _ = mb_x;
    _ = mb_y;
    _ = mb_w;
}
fn parseMvProbUpdates(dec: *Vp8Decoder, bd: *BoolDec) void {
    dec.saved_mv_probs = dec.mv_probs;
    for (0..2) |comp| {
        for (0..19) |i| {
            if (bd.read(mv_update_probs[comp][i]) == 1) {
                const x = bd.literal(7);
                dec.mv_probs[comp][i] = if (x != 0) @intCast(x << 1) else 1;
            }
        }
    }
}
fn readMvComponent(bd: *BoolDec, probs: *const [19]u8) i32 {
    var a: i32 = 0;
    if (bd.read(probs[0]) == 1) {
        for (0..3) |i| {
            a += @as(i32, @intCast(bd.read(probs[9 + i]))) << @intCast(i);
        }
        var i: usize = 9;
        while (i > 3) : (i -= 1) {
            a += @as(i32, @intCast(bd.read(probs[9 + i]))) << @intCast(i);
        }
        if ((a & 0xfff0) == 0 or bd.read(probs[12]) == 1) a += 8;
    } else {
        a = @intCast(bd.tree(&small_mv_tree, probs[2..9], 0));
    }
    if (a != 0 and bd.read(probs[1]) == 1) return -a;
    return a;
}
fn readMv(bd: *BoolDec, dec: *const Vp8Decoder) [2]i32 {
    const row = readMvComponent(bd, &dec.mv_probs[0]);
    const col = readMvComponent(bd, &dec.mv_probs[1]);
    return .{ col * 2, row * 2 };
}
fn clampMv(mv: *[2]i32, dec: *const Vp8Decoder, mb_x: usize, mb_y: usize) void {
    const left: i32 = -@as(i32, @intCast(mb_x * 128)) - 128;
    const right: i32 = @as(i32, @intCast((dec.mb_w - 1 - mb_x) * 128)) + 128;
    const top: i32 = -@as(i32, @intCast(mb_y * 128)) - 128;
    const bottom: i32 = @as(i32, @intCast((dec.mb_h - 1 - mb_y) * 128)) + 128;
    mv[0] = clampI(mv[0], left, right);
    mv[1] = clampI(mv[1], top, bottom);
}
const Neighbor = struct {
    is_inter: bool,
    ref_frame: u8,
    mv: [2]i32,
    is_split: bool,
    info: ?*const MbInfo,
};
fn neighborAt(infos: [*]MbInfo, mb_w: usize, mb_x: i32, mb_y: i32) Neighbor {
    if (mb_x < 0 or mb_y < 0) {
        return .{ .is_inter = false, .ref_frame = 0, .mv = .{ 0, 0 }, .is_split = false, .info = null };
    }
    const info = &infos[@as(usize, @intCast(mb_y)) * mb_w + @as(usize, @intCast(mb_x))];
    return .{
        .is_inter = info.is_inter,
        .ref_frame = info.ref_frame,
        .mv = info.mv,
        .is_split = info.is_inter and info.inter_mode == 4,
        .info = info,
    };
}
fn biasedMv(nb: Neighbor, ref_frame: u8, hdr: *const Header) [2]i32 {
    const bias = [4]bool{ false, false, hdr.sign_bias_golden, hdr.sign_bias_altref };
    if (bias[nb.ref_frame] != bias[ref_frame]) {
        return .{ -nb.mv[0], -nb.mv[1] };
    }
    return nb.mv;
}
fn findNearMvs(dec: *const Vp8Decoder, hdr: *const Header, infos: [*]MbInfo, mb_x: usize, mb_y: usize, ref_frame: u8, nearest: *[2]i32, near: *[2]i32, best: *[2]i32, cnt: *[4]usize) void {
    const above = neighborAt(infos, dec.mb_w, @intCast(mb_x), @as(i32, @intCast(mb_y)) - 1);
    const left = neighborAt(infos, dec.mb_w, @as(i32, @intCast(mb_x)) - 1, @intCast(mb_y));
    const above_left = neighborAt(infos, dec.mb_w, @as(i32, @intCast(mb_x)) - 1, @as(i32, @intCast(mb_y)) - 1);
    var near_mvs: [4][2]i32 = @splat(.{ 0, 0 });
    cnt.* = @splat(0);
    var mv_idx: usize = 0;
    var cnt_idx: usize = 0;
    if (above.is_inter) {
        if (above.mv[0] != 0 or above.mv[1] != 0) {
            mv_idx += 1;
            near_mvs[mv_idx] = biasedMv(above, ref_frame, hdr);
            cnt_idx += 1;
        }
        cnt[cnt_idx] += 2;
    }
    if (left.is_inter) {
        if (left.mv[0] != 0 or left.mv[1] != 0) {
            const this_mv = biasedMv(left, ref_frame, hdr);
            if (this_mv[0] != near_mvs[mv_idx][0] or this_mv[1] != near_mvs[mv_idx][1]) {
                mv_idx += 1;
                near_mvs[mv_idx] = this_mv;
                cnt_idx += 1;
            }
            cnt[cnt_idx] += 2;
        } else {
            cnt[0] += 2;
        }
    }
    if (above_left.is_inter) {
        if (above_left.mv[0] != 0 or above_left.mv[1] != 0) {
            const this_mv = biasedMv(above_left, ref_frame, hdr);
            if (this_mv[0] != near_mvs[mv_idx][0] or this_mv[1] != near_mvs[mv_idx][1]) {
                mv_idx += 1;
                near_mvs[mv_idx] = this_mv;
                cnt_idx += 1;
            }
            cnt[cnt_idx] += 1;
        } else {
            cnt[0] += 1;
        }
    }
    if (cnt[3] != 0) {
        if (near_mvs[mv_idx][0] == near_mvs[1][0] and near_mvs[mv_idx][1] == near_mvs[1][1]) {
            cnt[1] += 1;
        }
    }
    cnt[3] = ((@as(usize, @intFromBool(above.is_split)) + @as(usize, @intFromBool(left.is_split))) * 2) + @as(usize, @intFromBool(above_left.is_split));
    if (cnt[2] > cnt[1]) {
        const tmp_c = cnt[1];
        cnt[1] = cnt[2];
        cnt[2] = tmp_c;
        const tmp_mv = near_mvs[1];
        near_mvs[1] = near_mvs[2];
        near_mvs[2] = tmp_mv;
    }
    if (cnt[1] >= cnt[0]) near_mvs[0] = near_mvs[1];
    best.* = near_mvs[0];
    nearest.* = near_mvs[1];
    near.* = near_mvs[2];
    clampMv(nearest, dec, mb_x, mb_y);
    clampMv(near, dec, mb_x, mb_y);
    clampMv(best, dec, mb_x, mb_y);
}
fn subMvNeighbor(infos: [*]MbInfo, mb_w: usize, mb_x: usize, mb_y: usize, info: *const MbInfo, sub: usize, left_side: bool) [2]i32 {
    const r = sub / 4;
    const col = sub % 4;
    if (left_side) {
        if (col > 0) return info.split_mvs[sub - 1];
        if (mb_x == 0) return .{ 0, 0 };
        const nb = &infos[mb_y * mb_w + mb_x - 1];
        if (!nb.is_inter) return .{ 0, 0 };
        if (nb.inter_mode == 4) return nb.split_mvs[r * 4 + 3];
        return nb.mv;
    } else {
        if (r > 0) return info.split_mvs[sub - 4];
        if (mb_y == 0) return .{ 0, 0 };
        const nb = &infos[(mb_y - 1) * mb_w + mb_x];
        if (!nb.is_inter) return .{ 0, 0 };
        if (nb.inter_mode == 4) return nb.split_mvs[12 + col];
        return nb.mv;
    }
}
fn decodeInterMb(dec: *Vp8Decoder, hdr: *const Header, bd: *BoolDec, info: *MbInfo, mb_x: usize, mb_y: usize, infos: [*]MbInfo, ctx: *MvContext) c_int {
    ctx.version = hdr.version;
    if (bd.read(hdr.prob_last) == 0) {
        info.ref_frame = 1;
    } else if (bd.read(hdr.prob_gf) == 0) {
        info.ref_frame = 2;
    } else {
        info.ref_frame = 3;
    }
    var nearest: [2]i32 = undefined;
    var near: [2]i32 = undefined;
    var best: [2]i32 = undefined;
    var cnt: [4]usize = undefined;
    findNearMvs(dec, hdr, infos, mb_x, mb_y, info.ref_frame, &nearest, &near, &best, &cnt);
    const probs = [4]u8{
        mode_contexts[cnt[0]][0],
        mode_contexts[cnt[1]][1],
        mode_contexts[cnt[2]][2],
        mode_contexts[cnt[3]][3],
    };
    info.inter_mode = @intCast(bd.tree(&mv_ref_tree, &probs, 0));
    switch (info.inter_mode) {
        0 => info.mv = nearest,
        1 => info.mv = near,
        2 => info.mv = .{ 0, 0 },
        3 => {
            const delta = readMv(bd, dec);
            info.mv = .{ best[0] + delta[0], best[1] + delta[1] };
            clampMv(&info.mv, dec, mb_x, mb_y);
        },
        4 => {
            info.partition = @intCast(bd.tree(&mv_partition_tree, &mv_partition_probs, 0));
            const subsets: []const []const usize = switch (info.partition) {
                0 => &.{ &.{ 0, 1, 2, 3, 4, 5, 6, 7 }, &.{ 8, 9, 10, 11, 12, 13, 14, 15 } },
                1 => &.{ &.{ 0, 1, 4, 5, 8, 9, 12, 13 }, &.{ 2, 3, 6, 7, 10, 11, 14, 15 } },
                2 => &.{ &.{ 0, 1, 4, 5 }, &.{ 2, 3, 6, 7 }, &.{ 8, 9, 12, 13 }, &.{ 10, 11, 14, 15 } },
                else => &.{ &.{0}, &.{1}, &.{2}, &.{3}, &.{4}, &.{5}, &.{6}, &.{7}, &.{8}, &.{9}, &.{10}, &.{11}, &.{12}, &.{13}, &.{14}, &.{15} },
            };
            for (subsets) |subset| {
                const first = subset[0];
                const left_mv = subMvNeighbor(infos, dec.mb_w, mb_x, mb_y, info, first, true);
                const above_mv = subMvNeighbor(infos, dec.mb_w, mb_x, mb_y, info, first, false);
                const lez = left_mv[0] == 0 and left_mv[1] == 0;
                const aez = above_mv[0] == 0 and above_mv[1] == 0;
                const lea = left_mv[0] == above_mv[0] and left_mv[1] == above_mv[1];
                const context: usize = if (lea and lez) 4 else if (lea) 3 else if (aez) 2 else if (lez) 1 else 0;
                const sub_mode = bd.tree(&sub_mv_tree, &sub_mv_probs[context], 0);
                const mv: [2]i32 = switch (sub_mode) {
                    0 => left_mv,
                    1 => above_mv,
                    2 => .{ 0, 0 },
                    else => blk: {
                        const delta = readMv(bd, dec);
                        break :blk .{ best[0] + delta[0], best[1] + delta[1] };
                    },
                };
                for (subset) |j| info.split_mvs[j] = mv;
            }
            info.mv = info.split_mvs[15];
        },
        else => return abi.ERR_PARSE,
    }
    if (info.inter_mode != 4) {
        info.split_mvs = @splat(info.mv);
    }
    info.b_modes = @splat(0);
    return abi.OK;
}
fn refPlane(dec: *const Vp8Decoder, ref_frame: u8, plane: usize) ?[*]const u8 {
    const base = dec.refs[ref_frame - 1] orelse return null;
    const ysize = dec.ref_y_stride * dec.mb_h * 16;
    const uvsize = dec.ref_uv_stride * dec.mb_h * 8;
    return switch (plane) {
        0 => base,
        1 => base + ysize,
        else => base + ysize + uvsize,
    };
}
fn sampleRef(plane: [*]const u8, stride: usize, height: usize, x: i32, y: i32) i32 {
    const cx = clampI(x, 0, @as(i32, @intCast(stride)) - 1);
    const cy = clampI(y, 0, @as(i32, @intCast(height)) - 1);
    return plane[@as(usize, @intCast(cy)) * stride + @as(usize, @intCast(cx))];
}
fn predictInterBlock(src: [*]const u8, src_stride: usize, src_height: usize, dst: [*]u8, dst_stride: usize, x: usize, y: usize, mv: [2]i32, version: u32) void {
    var mvx = mv[0];
    var mvy = mv[1];
    if (version == 3) {
        mvx &= ~@as(i32, 7);
        mvy &= ~@as(i32, 7);
    }
    const ix = @as(i32, @intCast(x)) + (mvx >> 3);
    const iy = @as(i32, @intCast(y)) + (mvy >> 3);
    const fx: usize = @intCast(mvx & 7);
    const fy: usize = @intCast(mvy & 7);
    if (fx == 0 and fy == 0) {
        for (0..4) |r| {
            for (0..4) |col| {
                dst[(y + r) * dst_stride + x + col] = @intCast(sampleRef(src, src_stride, src_height, ix + @as(i32, @intCast(col)), iy + @as(i32, @intCast(r))));
            }
        }
        return;
    }
    const filters = if (version == 0) &sixtap_filters else &bilinear_filters;
    var tmp: [9][4]i32 = undefined;
    for (0..9) |r| {
        for (0..4) |col| {
            var acc: i32 = 0;
            for (0..6) |k| {
                acc += sampleRef(src, src_stride, src_height, ix + @as(i32, @intCast(col)) + @as(i32, @intCast(k)) - 2, iy + @as(i32, @intCast(r)) - 2) * filters[fx][k];
            }
            tmp[r][col] = clampI((acc + 64) >> 7, 0, 255);
        }
    }
    for (0..4) |r| {
        for (0..4) |col| {
            var acc: i32 = 0;
            for (0..6) |k| {
                acc += tmp[r + k][col] * filters[fy][k];
            }
            dst[(y + r) * dst_stride + x + col] = clamp255((acc + 64) >> 7);
        }
    }
}
fn avgMvComponent(a: i32, b: i32, cc: i32, d: i32) i32 {
    const s = a + b + cc + d;
    return if (s >= 0) (s + 4) >> 3 else -((-s + 4) >> 3);
}
fn predictInter(dec: *const Vp8Decoder, info: *const MbInfo, frame: *Vp8Frame, mb_x: usize, mb_y: usize, version_in: u32) void {
    const src_y = refPlane(dec, info.ref_frame, 0) orelse return;
    const src_u = refPlane(dec, info.ref_frame, 1) orelse return;
    const src_v = refPlane(dec, info.ref_frame, 2) orelse return;
    const version: u32 = version_in;
    for (0..16) |j| {
        predictInterBlock(src_y, dec.ref_y_stride, dec.mb_h * 16, frame.y.?, frame.y_stride, mb_x * 16 + (j % 4) * 4, mb_y * 16 + (j / 4) * 4, info.split_mvs[j], version);
    }
    const chroma_subs = [4][4]usize{
        .{ 0, 1, 4, 5 },
        .{ 2, 3, 6, 7 },
        .{ 8, 9, 12, 13 },
        .{ 10, 11, 14, 15 },
    };
    for (0..4) |j| {
        const s = chroma_subs[j];
        const mv = [2]i32{
            avgMvComponent(info.split_mvs[s[0]][0], info.split_mvs[s[1]][0], info.split_mvs[s[2]][0], info.split_mvs[s[3]][0]),
            avgMvComponent(info.split_mvs[s[0]][1], info.split_mvs[s[1]][1], info.split_mvs[s[2]][1], info.split_mvs[s[3]][1]),
        };
        predictInterBlock(src_u, dec.ref_uv_stride, dec.mb_h * 8, frame.u.?, frame.uv_stride, mb_x * 8 + (j % 2) * 4, mb_y * 8 + (j / 2) * 4, mv, version);
        predictInterBlock(src_v, dec.ref_uv_stride, dec.mb_h * 8, frame.v.?, frame.uv_stride, mb_x * 8 + (j % 2) * 4, mb_y * 8 + (j / 2) * 4, mv, version);
    }
}

pub const Vp8DecodeInfo = extern struct {
    width: c_int,
    height: c_int,
    y_stride: c_int,
    uv_stride: c_int,
    keyframe: bool,
    show_frame: bool,
};
export fn if_vp8_decode_frame(decoder: ?*Vp8Decoder, data: ?[*]const u8, len: usize, y: ?[*]u8, u: ?[*]u8, v: ?[*]u8, y_stride: usize, uv_stride: usize, info: ?*Vp8DecodeInfo) callconv(.c) c_int {
    const dec = decoder orelse return abi.ERR_INVALID;
    if (dec.magic != vp8_decoder_magic) return abi.ERR_INVALID;
    const d = data orelse return abi.ERR_INVALID;
    if (len > 268435456) return abi.ERR_INVALID;
    if (y != null and (y_stride == 0 or y_stride > 1048576)) return abi.ERR_INVALID;
    if ((u != null or v != null) and (uv_stride == 0 or uv_stride > 1048576)) return abi.ERR_INVALID;
    if (len >= 10 and (d[0] & 1) == 0 and d[3] == 0x9d and d[4] == 0x01 and d[5] == 0x2a) {
        const peek_w = (@as(usize, d[6]) | (@as(usize, d[7]) << 8)) & 0x3fff;
        if (peek_w > 0) {
            if (y != null and y_stride < peek_w) return abi.ERR_INVALID;
            if ((u != null or v != null) and uv_stride < (peek_w + 1) / 2) return abi.ERR_INVALID;
        }
    } else if (dec.have_keyframe and dec.width > 0) {
        if (y != null and y_stride < dec.width) return abi.ERR_INVALID;
        if ((u != null or v != null) and uv_stride < (dec.width + 1) / 2) return abi.ERR_INVALID;
    }
    var frame = Vp8Frame{};
    defer frame.deinit();
    const rc = vp8DecodeFrame(dec, d, len, &frame);
    if (rc != abi.OK) return rc;
    const frame_reserved = vpxFrameReserve(&frame);
    if (frame_reserved == 0 and vpxFramePlaneBytes(&frame) > 0) return abi.ERR_OOM;
    defer vpxFrameRelease(frame_reserved);
    {
        const peek_cw = (frame.width + 1) / 2;
        if (y != null and (frame.y == null or y_stride < frame.width)) return abi.ERR_INVALID;
        if (u != null and (frame.u == null or uv_stride < peek_cw)) return abi.ERR_INVALID;
        if (v != null and (frame.v == null or uv_stride < peek_cw)) return abi.ERR_INVALID;
    }
    if (info) |inf| {
        inf.* = .{
            .width = @intCast(frame.width),
            .height = @intCast(frame.height),
            .y_stride = @intCast(frame.y_stride),
            .uv_stride = @intCast(frame.uv_stride),
            .keyframe = frame.keyframe,
            .show_frame = frame.show_frame,
        };
    }
    if (y) |dst| {
        if (frame.y == null or y_stride < frame.width or y_stride > 1048576) return abi.ERR_INVALID;
        for (0..frame.height) |r| {
            _ = c.memcpy(dst + r * y_stride, frame.y.? + r * frame.y_stride, frame.width);
        }
    }
    const cw = (frame.width + 1) / 2;
    const ch = (frame.height + 1) / 2;
    if (u) |dst| {
        if (frame.u == null or uv_stride < cw or uv_stride > 1048576) return abi.ERR_INVALID;
        for (0..ch) |r| _ = c.memcpy(dst + r * uv_stride, frame.u.? + r * frame.uv_stride, cw);
    }
    if (v) |dst| {
        if (frame.v == null or uv_stride < cw or uv_stride > 1048576) return abi.ERR_INVALID;
        for (0..ch) |r| _ = c.memcpy(dst + r * uv_stride, frame.v.? + r * frame.uv_stride, cw);
    }
    return abi.OK;
}
var vp8_decoder_count: usize = 0;
export fn if_vp8_decoder_create() callconv(.c) ?*Vp8Decoder {
    if (!vpxCounterTryInc(&vp8_decoder_count, 32)) return null;
    const p = c.malloc(@sizeOf(Vp8Decoder)) orelse {
        vpxCounterSubSat(&vp8_decoder_count, 1);
        return null;
    };
    const dec: *Vp8Decoder = @ptrCast(@alignCast(p));
    dec.* = .{};
    dec.magic = vp8_decoder_magic;
    return dec;
}
export fn if_vp8_decoder_destroy(decoder: ?*Vp8Decoder) callconv(.c) void {
    const dec = decoder orelse return;
    if (dec.magic != vp8_decoder_magic) return;
    dec.magic = 0;
    dec.deinit();
    vp8SyncAccounted(dec);
    vpxCounterSubSat(&vp8_global_ref_bytes, dec.accounted_bytes);
    dec.accounted_bytes = 0;
    vpxQuarantineFree(@ptrCast(dec));
    vpxCounterSubSat(&vp8_decoder_count, 1);
}

pub const BitReader = struct {
    data: [*]const u8,
    len: usize,
    bit_pos: usize = 0,
    ok: bool = true,
    pub fn bit(self: *BitReader) u32 {
        if (self.bit_pos / 8 >= self.len) {
            self.ok = false;
            return 0;
        }
        const byte = self.data[self.bit_pos / 8];
        const shift: u3 = @intCast(7 - (self.bit_pos % 8));
        self.bit_pos += 1;
        return (byte >> shift) & 1;
    }
    pub fn bits(self: *BitReader, n: u32) u32 {
        var v: u32 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) v = (v << 1) | self.bit();
        return v;
    }
    pub fn signedBits(self: *BitReader, n: u32) i32 {
        if (n > 30) {
            self.ok = false;
            return 0;
        }
        const v: i32 = @intCast(self.bits(n));
        return if (self.bit() == 1) -v else v;
    }
    pub fn leb128(self: *BitReader) u64 {
        var result: u64 = 0;
        var i: u32 = 0;
        while (i < 8) : (i += 1) {
            const byte = self.bits(8);
            result |= @as(u64, byte & 0x7f) << @intCast(i * 7);
            if ((byte & 0x80) == 0) break;
        }
        return result;
    }
};

pub const Vp9RefFrame = struct {
    width: usize = 0,
    height: usize = 0,
    y: ?[*]u8 = null,
    u: ?[*]u8 = null,
    v: ?[*]u8 = null,
    y_stride: usize = 0,
    uv_stride: usize = 0,
    pub fn deinit(self: *Vp9RefFrame) void {
        if (self.y) |q| c.free(q);
        if (self.u) |q| c.free(q);
        if (self.v) |q| c.free(q);
        self.* = .{};
    }
};
pub const Vp9Header = struct {
    profile: u32 = 0,
    show_existing: bool = false,
    frame_to_show: u32 = 0,
    keyframe: bool = false,
    show_frame: bool = false,
    error_resilient: bool = false,
    intra_only: bool = false,
    reset_frame_context: u32 = 0,
    bit_depth: u32 = 8,
    color_space: u32 = 0,
    color_range: u32 = 0,
    subsampling_x: u32 = 1,
    subsampling_y: u32 = 1,
    width: u32 = 0,
    height: u32 = 0,
    render_width: u32 = 0,
    render_height: u32 = 0,
    refresh_frame_flags: u32 = 0,
    ref_frame_idx: [3]u32 = @splat(0),
    ref_sign_bias: [3]u32 = @splat(0),
    frame_size_ref: i32 = -1,
    allow_high_precision_mv: bool = false,
    interp_filter: u32 = 0,
    refresh_frame_context: bool = false,
    frame_parallel: bool = false,
    frame_context_idx: u32 = 0,
    lf_level: u32 = 0,
    lf_sharpness: u32 = 0,
    lf_delta_enabled: bool = false,
    lf_ref_deltas: [4]i32 = .{ 1, 0, -1, -1 },
    lf_mode_deltas: [2]i32 = @splat(0),
    base_q: u32 = 0,
    y_dc_delta_q: i32 = 0,
    uv_dc_delta_q: i32 = 0,
    uv_ac_delta_q: i32 = 0,
    lossless: bool = false,
    seg_enabled: bool = false,
    seg_update_map: bool = false,
    seg_temporal_update: bool = false,
    seg_probs: [7]u8 = @splat(255),
    seg_pred_probs: [3]u8 = @splat(255),
    seg_abs_or_delta: bool = false,
    seg_feature_enabled: [8][4]bool = @splat(@splat(false)),
    seg_feature_data: [8][4]i32 = @splat(@splat(0)),
    log2_tile_cols: u32 = 0,
    log2_tile_rows: u32 = 0,
    tile_cols: u32 = 1,
    tile_rows: u32 = 1,
    header_size: usize = 0,
    uncompressed_bytes: usize = 0,
    compressed_header_offset: usize = 0,
    tile_data_offset: usize = 0,
    tx_mode: u32 = 0,
};

fn vp9ColorConfig(br: *BitReader, hdr: *Vp9Header) void {
    if (hdr.profile >= 2) {
        hdr.bit_depth = if (br.bit() == 1) 12 else 10;
    }
    hdr.color_space = br.bits(3);
    if (hdr.color_space != 7) {
        hdr.color_range = br.bit();
        if (hdr.profile == 1 or hdr.profile == 3) {
            hdr.subsampling_x = br.bit();
            hdr.subsampling_y = br.bit();
            _ = br.bit();
        } else {
            hdr.subsampling_x = 1;
            hdr.subsampling_y = 1;
        }
    } else {
        hdr.color_range = 1;
        hdr.subsampling_x = 0;
        hdr.subsampling_y = 0;
        if (hdr.profile == 1 or hdr.profile == 3) _ = br.bit();
    }
}
fn vp9FrameSize(br: *BitReader, hdr: *Vp9Header) void {
    hdr.width = br.bits(16) + 1;
    hdr.height = br.bits(16) + 1;
}
fn vp9RenderSize(br: *BitReader, hdr: *Vp9Header) void {
    if (br.bit() == 1) {
        hdr.render_width = br.bits(16) + 1;
        hdr.render_height = br.bits(16) + 1;
    } else {
        hdr.render_width = hdr.width;
        hdr.render_height = hdr.height;
    }
}
pub fn vp9ParseHeader(data: [*]const u8, len: usize, hdr: *Vp9Header) c_int {
    return vp9ParseHeaderRefs(data, len, hdr, null, null);
}
fn vp9ParseHeaderRefs(data: [*]const u8, len: usize, hdr: *Vp9Header, refs: ?*const [8]Vp9RefFrame, dec: ?*Vp9Decoder) c_int {
    hdr.* = .{};
    if (len < 1) return abi.ERR_PARSE;
    var br = BitReader{ .data = data, .len = len };
    if (br.bits(2) != 2) return abi.ERR_PARSE;
    hdr.profile = br.bit() | (br.bit() << 1);
    if (hdr.profile == 3) _ = br.bit();
    if (br.bit() == 1) {
        hdr.show_existing = true;
        hdr.frame_to_show = br.bits(3);
        hdr.show_frame = true;
        hdr.uncompressed_bytes = (br.bit_pos + 7) / 8;
        return abi.OK;
    }
    hdr.keyframe = br.bit() == 0;
    hdr.show_frame = br.bit() == 1;
    hdr.error_resilient = br.bit() == 1;
    if (hdr.keyframe) {
        if (br.bits(8) != 0x49 or br.bits(8) != 0x83 or br.bits(8) != 0x42) return abi.ERR_PARSE;
        vp9ColorConfig(&br, hdr);
        vp9FrameSize(&br, hdr);
        vp9RenderSize(&br, hdr);
        hdr.refresh_frame_flags = 0xff;
    } else {
        hdr.intra_only = if (hdr.show_frame) false else br.bit() == 1;
        hdr.reset_frame_context = if (hdr.error_resilient) 0 else br.bits(2);
        if (hdr.intra_only) {
            if (br.bits(8) != 0x49 or br.bits(8) != 0x83 or br.bits(8) != 0x42) return abi.ERR_PARSE;
            if (hdr.profile > 0) vp9ColorConfig(&br, hdr);
            hdr.refresh_frame_flags = br.bits(8);
            vp9FrameSize(&br, hdr);
            vp9RenderSize(&br, hdr);
        } else {
            hdr.refresh_frame_flags = br.bits(8);
            for (0..3) |i| {
                hdr.ref_frame_idx[i] = br.bits(3);
                hdr.ref_sign_bias[i] = br.bit();
            }
            var found = false;
            for (0..3) |i| {
                if (br.bit() == 1) {
                    found = true;
                    hdr.frame_size_ref = @intCast(i);
                    if (refs) |r| {
                        const rf = &r[hdr.ref_frame_idx[i]];
                        hdr.width = @intCast(rf.width);
                        hdr.height = @intCast(rf.height);
                    }
                    break;
                }
            }
            if (!found) vp9FrameSize(&br, hdr);
            vp9RenderSize(&br, hdr);
            hdr.allow_high_precision_mv = br.bit() == 1;
            if (br.bit() == 1) {
                hdr.interp_filter = 4;
            } else {
                hdr.interp_filter = ([_]u32{ 1, 0, 2, 3 })[br.bits(2)];
            }
        }
    }
    if (!hdr.error_resilient) {
        hdr.refresh_frame_context = br.bit() == 1;
        hdr.frame_parallel = br.bit() == 1;
    } else {
        hdr.refresh_frame_context = false;
        hdr.frame_parallel = true;
    }
    hdr.frame_context_idx = br.bits(2);
    hdr.lf_level = br.bits(6);
    hdr.lf_sharpness = br.bits(3);
    hdr.lf_delta_enabled = br.bit() == 1;
    if (dec) |d| {
        if (hdr.keyframe or hdr.intra_only or hdr.error_resilient) {
            d.lf_ref_deltas = .{ 1, 0, -1, -1 };
            d.lf_mode_deltas = @splat(0);
        }
        hdr.lf_ref_deltas = d.lf_ref_deltas;
        hdr.lf_mode_deltas = d.lf_mode_deltas;
    }
    if (hdr.lf_delta_enabled) {
        if (br.bit() == 1) {
            for (0..4) |i| {
                if (br.bit() == 1) hdr.lf_ref_deltas[i] = br.signedBits(6);
            }
            for (0..2) |i| {
                if (br.bit() == 1) hdr.lf_mode_deltas[i] = br.signedBits(6);
            }
        }
    }
    if (dec) |d| {
        d.lf_ref_deltas = hdr.lf_ref_deltas;
        d.lf_mode_deltas = hdr.lf_mode_deltas;
    }
    hdr.base_q = br.bits(8);
    hdr.y_dc_delta_q = if (br.bit() == 1) br.signedBits(4) else 0;
    hdr.uv_dc_delta_q = if (br.bit() == 1) br.signedBits(4) else 0;
    hdr.uv_ac_delta_q = if (br.bit() == 1) br.signedBits(4) else 0;
    hdr.lossless = hdr.base_q == 0 and hdr.y_dc_delta_q == 0 and hdr.uv_dc_delta_q == 0 and hdr.uv_ac_delta_q == 0;
    if (dec) |d| {
        if (hdr.keyframe or hdr.intra_only or hdr.error_resilient) {
            d.seg_probs = @splat(255);
            d.seg_pred_probs = @splat(255);
            d.seg_abs_or_delta = false;
            d.seg_feature_enabled = @splat(@splat(false));
            d.seg_feature_data = @splat(@splat(0));
        }
        hdr.seg_probs = d.seg_probs;
        hdr.seg_pred_probs = d.seg_pred_probs;
        hdr.seg_abs_or_delta = d.seg_abs_or_delta;
        hdr.seg_feature_enabled = d.seg_feature_enabled;
        hdr.seg_feature_data = d.seg_feature_data;
    }
    hdr.seg_enabled = br.bit() == 1;
    if (hdr.seg_enabled) {
        hdr.seg_update_map = br.bit() == 1;
        if (hdr.seg_update_map) {
            for (0..7) |i| {
                hdr.seg_probs[i] = if (br.bit() == 1) @intCast(br.bits(8)) else 255;
            }
            hdr.seg_temporal_update = br.bit() == 1;
            if (hdr.seg_temporal_update) {
                for (0..3) |i| {
                    hdr.seg_pred_probs[i] = if (br.bit() == 1) @intCast(br.bits(8)) else 255;
                }
            }
        }
        if (br.bit() == 1) {
            hdr.seg_abs_or_delta = br.bit() == 1;
            const feature_bits = [4]u32{ 8, 6, 2, 0 };
            for (0..8) |s| {
                for (0..4) |f| {
                    hdr.seg_feature_enabled[s][f] = br.bit() == 1;
                    if (hdr.seg_feature_enabled[s][f]) {
                        if (feature_bits[f] != 0) {
                            hdr.seg_feature_data[s][f] = @intCast(br.bits(feature_bits[f]));
                            if (f < 2 and br.bit() == 1) hdr.seg_feature_data[s][f] = -hdr.seg_feature_data[s][f];
                        }
                    }
                }
            }
        }
    }
    if (dec) |d| {
        d.seg_probs = hdr.seg_probs;
        d.seg_pred_probs = hdr.seg_pred_probs;
        d.seg_abs_or_delta = hdr.seg_abs_or_delta;
        d.seg_feature_enabled = hdr.seg_feature_enabled;
        d.seg_feature_data = hdr.seg_feature_data;
    }
    const mi_cols = (hdr.width + 7) / 8;
    const sb64_cols = (mi_cols + 7) / 8;
    var min_log2: u32 = 0;
    while ((@as(u32, 64) << @intCast(min_log2)) < sb64_cols) min_log2 += 1;
    var max_log2: u32 = 1;
    while ((sb64_cols >> @intCast(max_log2)) >= 4) max_log2 += 1;
    max_log2 -= 1;
    hdr.log2_tile_cols = min_log2;
    while (hdr.log2_tile_cols < max_log2) {
        if (br.bit() == 1) {
            hdr.log2_tile_cols += 1;
        } else break;
    }
    hdr.log2_tile_rows = br.bit();
    if (hdr.log2_tile_rows == 1) hdr.log2_tile_rows += br.bit();
    hdr.tile_cols = @as(u32, 1) << @intCast(hdr.log2_tile_cols);
    hdr.tile_rows = @as(u32, 1) << @intCast(hdr.log2_tile_rows);
    hdr.header_size = br.bits(16);
    hdr.uncompressed_bytes = (br.bit_pos + 7) / 8;
    hdr.compressed_header_offset = hdr.uncompressed_bytes;
    hdr.tile_data_offset = hdr.uncompressed_bytes + hdr.header_size;
    if (!br.ok or hdr.tile_data_offset > len) return abi.ERR_PARSE;
    if (hdr.header_size > 0) {
        var bd = BoolDec.init(data + hdr.compressed_header_offset, hdr.header_size);
        _ = bd.read(128);
        if (hdr.lossless) {
            hdr.tx_mode = 0;
        } else {
            hdr.tx_mode = bd.literal(2);
            if (hdr.tx_mode == 3) hdr.tx_mode += bd.literal(1);
        }
    }
    return abi.OK;
}
pub fn vp9TileOffsets(data: [*]const u8, len: usize, hdr: *const Vp9Header, offsets: [*]usize, sizes: [*]usize, cap: usize) c_int {
    const total = hdr.tile_cols * hdr.tile_rows;
    if (total > cap) return abi.ERR_INVALID;
    var pos = hdr.tile_data_offset;
    for (0..total) |i| {
        if (pos > len) return abi.ERR_PARSE;
        if (i + 1 < total) {
            if (pos + 4 > len) return abi.ERR_PARSE;
            const size = (@as(usize, data[pos]) << 24) | (@as(usize, data[pos + 1]) << 16) | (@as(usize, data[pos + 2]) << 8) | @as(usize, data[pos + 3]);
            offsets[i] = pos + 4;
            sizes[i] = size;
            pos += 4 + size;
        } else {
            offsets[i] = pos;
            sizes[i] = len - pos;
        }
    }
    return @intCast(total);
}
pub fn vp9DecodeCoef(bd: *BoolDec, probs: *const [3]u8, out: *i32) c_int {
    if (bd.read(probs[0]) == 0) return 0;
    if (bd.read(probs[1]) == 0) {
        out.* = 0;
        return 1;
    }
    if (bd.read(probs[2]) == 0) {
        out.* = if (bd.read(128) == 1) -1 else 1;
        return 1;
    }
    return 2;
}

pub const Av1SeqHeader = struct {
    seq_profile: u32 = 0,
    still_picture: bool = false,
    reduced_still_picture_header: bool = false,
    timing_info_present: bool = false,
    decoder_model_info_present: bool = false,
    initial_display_delay_present: bool = false,
    operating_points_cnt: u32 = 1,
    frame_width_bits: u32 = 0,
    frame_height_bits: u32 = 0,
    max_frame_width: u32 = 0,
    max_frame_height: u32 = 0,
    frame_id_numbers_present: bool = false,
    use_128x128_superblock: bool = false,
    enable_filter_intra: bool = false,
    enable_intra_edge_filter: bool = false,
    enable_interintra_compound: bool = false,
    enable_masked_compound: bool = false,
    enable_warped_motion: bool = false,
    enable_dual_filter: bool = false,
    enable_order_hint: bool = false,
    enable_jnt_comp: bool = false,
    enable_ref_frame_mvs: bool = false,
    seq_choose_screen_content_tools: bool = false,
    seq_force_screen_content_tools: u32 = 2,
    seq_choose_integer_mv: bool = false,
    seq_force_integer_mv: u32 = 2,
    order_hint_bits: u32 = 0,
    enable_superres: bool = false,
    enable_cdef: bool = false,
    enable_restoration: bool = false,
    high_bitdepth: bool = false,
    twelve_bit: bool = false,
    bit_depth: u32 = 8,
    mono_chrome: bool = false,
    color_description_present: bool = false,
    color_primaries: u32 = 2,
    transfer_characteristics: u32 = 2,
    matrix_coefficients: u32 = 2,
    color_range: bool = false,
    subsampling_x: u32 = 1,
    subsampling_y: u32 = 1,
    chroma_sample_position: u32 = 0,
    separate_uv_delta_q: bool = false,
    film_grain_params_present: bool = false,
    buffer_removal_time_length: u32 = 0,
    delta_frame_id_length: u32 = 0,
    additional_frame_id_length: u32 = 0,
};
pub fn av1ParseSequenceHeader(data: [*]const u8, len: usize, seq: *Av1SeqHeader) c_int {
    seq.* = .{};
    var br = BitReader{ .data = data, .len = len };
    seq.seq_profile = br.bits(3);
    seq.still_picture = br.bit() == 1;
    seq.reduced_still_picture_header = br.bit() == 1;
    var buffer_delay_length: u32 = 0;
    if (seq.reduced_still_picture_header) {
        _ = br.bits(5);
    } else {
        seq.timing_info_present = br.bit() == 1;
        if (seq.timing_info_present) {
            _ = br.bits(32);
            _ = br.bits(32);
            if (br.bit() == 1) {
                var leading: u32 = 0;
                while (leading < 32 and br.bit() == 0) leading += 1;
                if (leading > 0) _ = br.bits(leading);
            }
            seq.decoder_model_info_present = br.bit() == 1;
            if (seq.decoder_model_info_present) {
                buffer_delay_length = br.bits(5) + 1;
                _ = br.bits(32);
                seq.buffer_removal_time_length = br.bits(5) + 1;
                _ = br.bits(5);
            }
        }
        seq.initial_display_delay_present = br.bit() == 1;
        seq.operating_points_cnt = br.bits(5) + 1;
        for (0..seq.operating_points_cnt) |_| {
            _ = br.bits(12);
            const level = br.bits(5);
            if (level > 7) _ = br.bit();
            if (seq.decoder_model_info_present) {
                if (br.bit() == 1) {
                    _ = br.bits(buffer_delay_length);
                    _ = br.bits(buffer_delay_length);
                    _ = br.bit();
                }
            }
            if (seq.initial_display_delay_present) {
                if (br.bit() == 1) _ = br.bits(4);
            }
        }
    }
    seq.frame_width_bits = br.bits(4) + 1;
    seq.frame_height_bits = br.bits(4) + 1;
    seq.max_frame_width = br.bits(seq.frame_width_bits) + 1;
    seq.max_frame_height = br.bits(seq.frame_height_bits) + 1;
    if (!seq.reduced_still_picture_header) {
        seq.frame_id_numbers_present = br.bit() == 1;
        if (seq.frame_id_numbers_present) {
            seq.delta_frame_id_length = br.bits(4) + 2;
            seq.additional_frame_id_length = br.bits(3) + 1;
        }
    }
    seq.use_128x128_superblock = br.bit() == 1;
    seq.enable_filter_intra = br.bit() == 1;
    seq.enable_intra_edge_filter = br.bit() == 1;
    if (!seq.reduced_still_picture_header) {
        seq.enable_interintra_compound = br.bit() == 1;
        seq.enable_masked_compound = br.bit() == 1;
        seq.enable_warped_motion = br.bit() == 1;
        seq.enable_dual_filter = br.bit() == 1;
        seq.enable_order_hint = br.bit() == 1;
        if (seq.enable_order_hint) {
            seq.enable_jnt_comp = br.bit() == 1;
            seq.enable_ref_frame_mvs = br.bit() == 1;
        }
        seq.seq_choose_screen_content_tools = br.bit() == 1;
        if (!seq.seq_choose_screen_content_tools) {
            seq.seq_force_screen_content_tools = br.bit();
        }
        if (seq.seq_force_screen_content_tools > 0) {
            seq.seq_choose_integer_mv = br.bit() == 1;
            if (!seq.seq_choose_integer_mv) {
                seq.seq_force_integer_mv = br.bit();
            }
        }
        if (seq.enable_order_hint) {
            seq.order_hint_bits = br.bits(3) + 1;
        }
    }
    seq.enable_superres = br.bit() == 1;
    seq.enable_cdef = br.bit() == 1;
    seq.enable_restoration = br.bit() == 1;
    seq.high_bitdepth = br.bit() == 1;
    if (seq.seq_profile == 2 and seq.high_bitdepth) {
        seq.twelve_bit = br.bit() == 1;
        seq.bit_depth = if (seq.twelve_bit) 12 else 10;
    } else {
        seq.bit_depth = if (seq.high_bitdepth) 10 else 8;
    }
    if (seq.seq_profile == 1) {
        seq.mono_chrome = false;
    } else {
        seq.mono_chrome = br.bit() == 1;
    }
    seq.color_description_present = br.bit() == 1;
    if (seq.color_description_present) {
        seq.color_primaries = br.bits(8);
        seq.transfer_characteristics = br.bits(8);
        seq.matrix_coefficients = br.bits(8);
    }
    if (seq.mono_chrome) {
        seq.color_range = br.bit() == 1;
        seq.subsampling_x = 1;
        seq.subsampling_y = 1;
        seq.chroma_sample_position = 0;
        seq.separate_uv_delta_q = false;
    } else if (seq.color_primaries == 1 and seq.transfer_characteristics == 13 and seq.matrix_coefficients == 0) {
        seq.color_range = true;
        seq.subsampling_x = 0;
        seq.subsampling_y = 0;
    } else {
        seq.color_range = br.bit() == 1;
        if (seq.seq_profile == 0) {
            seq.subsampling_x = 1;
            seq.subsampling_y = 1;
        } else if (seq.seq_profile == 1) {
            seq.subsampling_x = 0;
            seq.subsampling_y = 0;
        } else {
            if (seq.bit_depth == 12) {
                seq.subsampling_x = br.bit();
                if (seq.subsampling_x == 1) seq.subsampling_y = br.bit();
            } else {
                seq.subsampling_x = 1;
                seq.subsampling_y = 0;
            }
        }
        if (seq.subsampling_x == 1 and seq.subsampling_y == 1) {
            seq.chroma_sample_position = br.bits(2);
        }
    }
    if (!seq.mono_chrome) {
        seq.separate_uv_delta_q = br.bit() == 1;
    }
    seq.film_grain_params_present = br.bit() == 1;
    if (!br.ok) return abi.ERR_PARSE;
    return abi.OK;
}
pub const Av1Obu = struct {
    obu_type: u32 = 0,
    extension_flag: bool = false,
    has_size_field: bool = false,
    temporal_id: u32 = 0,
    spatial_id: u32 = 0,
    header_len: usize = 0,
    payload_len: usize = 0,
};
pub fn av1ParseObu(data: [*]const u8, len: usize, obu: *Av1Obu) c_int {
    obu.* = .{};
    if (len < 1) return abi.ERR_PARSE;
    if ((data[0] & 0x80) != 0) return abi.ERR_PARSE;
    obu.obu_type = (data[0] >> 3) & 0x0f;
    obu.extension_flag = ((data[0] >> 2) & 1) == 1;
    obu.has_size_field = ((data[0] >> 1) & 1) == 1;
    var pos: usize = 1;
    if (obu.extension_flag) {
        if (pos >= len) return abi.ERR_PARSE;
        obu.temporal_id = (data[pos] >> 5) & 7;
        obu.spatial_id = (data[pos] >> 3) & 3;
        pos += 1;
    }
    var payload: u64 = len - pos;
    if (obu.has_size_field) {
        var br = BitReader{ .data = data + pos, .len = len - pos };
        payload = br.leb128();
        pos += br.bit_pos / 8;
        if (payload > len - pos) return abi.ERR_PARSE;
    }
    obu.header_len = pos;
    obu.payload_len = @intCast(payload);
    return abi.OK;
}
pub const Av1FrameHeader = struct {
    show_existing_frame: bool = false,
    frame_to_show: u32 = 0,
    frame_type: u32 = 0,
    show_frame: bool = false,
    showable_frame: bool = false,
    error_resilient_mode: bool = false,
    disable_cdf_update: bool = false,
    allow_screen_content_tools: bool = false,
    force_integer_mv: bool = false,
    frame_size_override: bool = false,
    order_hint: u32 = 0,
    primary_ref_frame: u32 = 7,
    refresh_frame_flags: u32 = 0,
    width: u32 = 0,
    height: u32 = 0,
    render_width: u32 = 0,
    render_height: u32 = 0,
    allow_intrabc: bool = false,
    tile_cols: u32 = 1,
    tile_rows: u32 = 1,
    tile_cols_log2: u32 = 0,
    tile_rows_log2: u32 = 0,
    base_q_idx: u32 = 0,
    ref_frame_idx: [7]i32 = @splat(-1),
    allow_high_precision_mv: bool = false,
    interpolation_filter: u32 = 4,
    is_motion_mode_switchable: bool = false,
    use_ref_frame_mvs: bool = false,
    header_bytes: usize = 0,
    parsed_to_tile_info: bool = false,
};
fn av1FrameSize(br: *BitReader, seq: *const Av1SeqHeader, hdr: *Av1FrameHeader) void {
    if (hdr.frame_size_override) {
        hdr.width = br.bits(seq.frame_width_bits) + 1;
        hdr.height = br.bits(seq.frame_height_bits) + 1;
    } else {
        hdr.width = seq.max_frame_width;
        hdr.height = seq.max_frame_height;
    }
    if (seq.enable_superres) {
        const use_superres = br.bit() == 1;
        if (use_superres) _ = br.bits(3);
    }
    if (br.bit() == 1) {
        hdr.render_width = br.bits(16) + 1;
        hdr.render_height = br.bits(16) + 1;
    } else {
        hdr.render_width = hdr.width;
        hdr.render_height = hdr.height;
    }
}
pub fn av1ParseFrameHeader(data: [*]const u8, len: usize, seq: *const Av1SeqHeader, hdr: *Av1FrameHeader) c_int {
    hdr.* = .{};
    var br = BitReader{ .data = data, .len = len };
    if (seq.reduced_still_picture_header) {
        hdr.show_existing_frame = false;
        hdr.frame_type = 0;
        hdr.show_frame = true;
        hdr.showable_frame = false;
        hdr.refresh_frame_flags = 0xff;
        hdr.allow_screen_content_tools = seq.seq_force_screen_content_tools == 1;
        hdr.force_integer_mv = seq.seq_force_integer_mv == 1;
        av1FrameSize(&br, seq, hdr);
        if (hdr.allow_screen_content_tools) hdr.allow_intrabc = br.bit() == 1;
        hdr.header_bytes = (br.bit_pos + 7) / 8;
        if (!br.ok) return abi.ERR_PARSE;
        return abi.OK;
    }
    hdr.show_existing_frame = br.bit() == 1;
    if (hdr.show_existing_frame) {
        hdr.frame_to_show = br.bits(3);
        if (seq.decoder_model_info_present and seq.buffer_removal_time_length > 0) {
            _ = br.bits(seq.buffer_removal_time_length);
        }
        if (seq.frame_id_numbers_present) {
            _ = br.bits(seq.additional_frame_id_length + seq.delta_frame_id_length + 3);
        }
        hdr.header_bytes = (br.bit_pos + 7) / 8;
        if (!br.ok) return abi.ERR_PARSE;
        return abi.OK;
    }
    hdr.frame_type = br.bits(2);
    hdr.show_frame = br.bit() == 1;
    if (hdr.show_frame) {
        hdr.showable_frame = hdr.frame_type != 0;
    } else {
        hdr.showable_frame = br.bit() == 1;
    }
    if (hdr.frame_type == 3 or (hdr.frame_type == 0 and hdr.show_frame)) {
        hdr.error_resilient_mode = true;
    } else {
        hdr.error_resilient_mode = br.bit() == 1;
    }
    hdr.disable_cdf_update = br.bit() == 1;
    if (seq.seq_choose_screen_content_tools) {
        hdr.allow_screen_content_tools = br.bit() == 1;
    } else {
        hdr.allow_screen_content_tools = seq.seq_force_screen_content_tools == 1;
    }
    if (hdr.allow_screen_content_tools) {
        if (seq.seq_choose_integer_mv) {
            hdr.force_integer_mv = br.bit() == 1;
        } else {
            hdr.force_integer_mv = seq.seq_force_integer_mv == 1;
        }
    }
    if (seq.frame_id_numbers_present) {
        _ = br.bits(seq.additional_frame_id_length + seq.delta_frame_id_length + 3);
    }
    if (hdr.frame_type == 3) {
        hdr.frame_size_override = true;
    } else if (seq.reduced_still_picture_header) {
        hdr.frame_size_override = false;
    } else {
        hdr.frame_size_override = br.bit() == 1;
    }
    if (seq.enable_order_hint) {
        hdr.order_hint = br.bits(seq.order_hint_bits);
    }
    if (hdr.error_resilient_mode or hdr.frame_type == 0 or hdr.frame_type == 2) {
        hdr.primary_ref_frame = 7;
    } else {
        hdr.primary_ref_frame = br.bits(3);
    }
    if (seq.decoder_model_info_present and !seq.reduced_still_picture_header) {
        if (br.bit() == 1) {
            if (seq.buffer_removal_time_length == 0) return abi.ERR_PARSE;
            _ = br.bits(seq.buffer_removal_time_length);
        }
    }
    if (hdr.frame_type == 0 and hdr.show_frame) {
        hdr.refresh_frame_flags = 0xff;
    } else {
        hdr.refresh_frame_flags = br.bits(8);
    }
    if (hdr.frame_type == 0 or hdr.frame_type == 2) {
        av1FrameSize(&br, seq, hdr);
        if (hdr.allow_screen_content_tools) hdr.allow_intrabc = br.bit() == 1;
    } else {
        if (hdr.error_resilient_mode and seq.enable_order_hint) {
            for (0..8) |_| _ = br.bits(@max(seq.order_hint_bits, 1));
        }
        var short_signaling = false;
        if (seq.enable_order_hint) short_signaling = br.bit() == 1;
        if (short_signaling) {
            hdr.ref_frame_idx[0] = @intCast(br.bits(3));
            hdr.ref_frame_idx[3] = @intCast(br.bits(3));
        }
        for (0..7) |i| {
            if (!short_signaling) hdr.ref_frame_idx[i] = @intCast(br.bits(3));
            if (seq.frame_id_numbers_present) _ = br.bits(@max(seq.delta_frame_id_length, 1));
        }
        var found_ref = false;
        if (hdr.frame_size_override and !hdr.error_resilient_mode) {
            for (0..7) |_| {
                if (br.bit() == 1) {
                    found_ref = true;
                    break;
                }
            }
        }
        if (found_ref) {
            hdr.width = seq.max_frame_width;
            hdr.height = seq.max_frame_height;
            if (seq.enable_superres) {
                if (br.bit() == 1) _ = br.bits(3);
            }
            hdr.render_width = hdr.width;
            hdr.render_height = hdr.height;
        } else {
            av1FrameSize(&br, seq, hdr);
        }
        if (!hdr.force_integer_mv) hdr.allow_high_precision_mv = br.bit() == 1;
        if (br.bit() == 0) hdr.interpolation_filter = br.bits(2);
        hdr.is_motion_mode_switchable = br.bit() == 1;
        if (!hdr.error_resilient_mode and seq.enable_ref_frame_mvs and seq.enable_order_hint) {
            hdr.use_ref_frame_mvs = br.bit() == 1;
        }
    }
    hdr.header_bytes = (br.bit_pos + 7) / 8;
    if (!br.ok) return abi.ERR_PARSE;
    return abi.OK;
}
pub const Av1TileGroup = struct {
    tile_start_and_end_present: bool = false,
    tg_start: u32 = 0,
    tg_end: u32 = 0,
    header_bytes: usize = 0,
};
pub fn av1ParseTileGroup(data: [*]const u8, len: usize, num_tiles: u32, tg: *Av1TileGroup, tile_sizes: [*]usize, tile_offsets: [*]usize, cap: usize) c_int {
    tg.* = .{};
    var br = BitReader{ .data = data, .len = len };
    if (num_tiles > 1) {
        tg.tile_start_and_end_present = br.bit() == 1;
    }
    if (num_tiles == 1 or !tg.tile_start_and_end_present) {
        tg.tg_start = 0;
        tg.tg_end = num_tiles - 1;
    } else {
        const tile_bits = blk: {
            var v: u32 = 0;
            var n = num_tiles - 1;
            while (n != 0) : (n >>= 1) v += 1;
            break :blk v;
        };
        tg.tg_start = br.bits(tile_bits);
        tg.tg_end = br.bits(tile_bits);
    }
    br.bit_pos = (br.bit_pos + 7) / 8 * 8;
    tg.header_bytes = br.bit_pos / 8;
    var pos = tg.header_bytes;
    const count = tg.tg_end - tg.tg_start + 1;
    if (count > cap) return abi.ERR_INVALID;
    for (0..count) |i| {
        if (tg.tg_start + @as(u32, @intCast(i)) < tg.tg_end) {
            var lbr = BitReader{ .data = data + pos, .len = len - pos };
            const size = lbr.leb128();
            pos += lbr.bit_pos / 8;
            tile_offsets[i] = pos;
            tile_sizes[i] = @intCast(size);
            pos += @intCast(size);
            if (pos > len) return abi.ERR_PARSE;
        } else {
            tile_offsets[i] = pos;
            tile_sizes[i] = len - pos;
        }
    }
    if (!br.ok) return abi.ERR_PARSE;
    return @intCast(count);
}
pub const Av1Entropy = struct {
    data: [*]const u8,
    len: usize,
    pos: usize = 0,
    dif: u32 = 0,
    rng: u32 = 1 << 15,
    cnt: i32 = -15,
    pub fn init(data: [*]const u8, len: usize) Av1Entropy {
        var self = Av1Entropy{ .data = data, .len = len };
        var value: u32 = 0;
        for (0..15) |_| {
            value = (value << 1) | self.readBitRaw();
        }
        self.dif = ((@as(u32, 1) << 15) - 1) ^ value;
        self.cnt = -15;
        return self;
    }
    fn readBitRaw(self: *Av1Entropy) u32 {
        const byte_idx = self.pos / 8;
        const bit_idx: u3 = @intCast(7 - (self.pos % 8));
        self.pos += 1;
        if (byte_idx >= self.len) return 1;
        return (self.data[byte_idx] >> bit_idx) & 1;
    }
    fn normalize(self: *Av1Entropy) void {
        while (self.rng < (@as(u32, 1) << 15)) {
            self.dif = ((self.dif << 1) & 0x7fff) | self.readBitRaw();
            self.rng <<= 1;
            self.cnt += 1;
        }
    }
    pub fn symbol(self: *Av1Entropy, cdf: []const u16) u32 {
        const n = cdf.len;
        var prev: u32 = 0;
        var sym: u32 = @intCast(n - 1);
        var i: usize = 0;
        while (i + 1 < n) : (i += 1) {
            const prob: u32 = cdf[i];
            const v = ((self.rng >> 8) * (prob >> 6)) + 4 * @as(u32, @intCast(n - i - 1));
            if (self.dif < v) {
                sym = @intCast(i);
                self.rng = v - prev;
                break;
            }
            prev = v;
        } else {
            self.rng -= prev;
        }
        self.dif -= prev;
        self.normalize();
        return sym;
    }
    pub fn boolean(self: *Av1Entropy, prob: u32) u32 {
        const cdf = [2]u16{ @intCast(prob << 6), 32768 };
        return self.symbol(&cdf);
    }
    pub fn literal(self: *Av1Entropy, n: u32) u32 {
        var v: u32 = 0;
        var i: u32 = 0;
        while (i < n) : (i += 1) {
            v = (v << 1) | self.boolean(16384 >> 6);
        }
        return v;
    }
};

const vp9_tx_probs = [3][2][3]u8{
    .{ .{ 100, 0, 0 }, .{ 66, 0, 0 } },
    .{ .{ 20, 152, 0 }, .{ 15, 101, 0 } },
    .{ .{ 3, 136, 37 }, .{ 5, 52, 13 } },
};
const vp9_skip_probs = [3]u8{ 192, 128, 64 };
const vp9_y_mode_probs = [4][9]u8{
    .{ 65, 32, 18, 144, 162, 194, 41, 51, 98 },
    .{ 132, 68, 18, 165, 217, 196, 45, 40, 78 },
    .{ 173, 80, 19, 176, 240, 193, 64, 35, 46 },
    .{ 221, 135, 38, 194, 248, 121, 96, 85, 29 },
};
const vp9_uv_mode_probs = [10][9]u8{
    .{ 120, 7, 76, 176, 208, 126, 28, 54, 103 },
    .{ 48, 12, 154, 155, 139, 90, 34, 117, 119 },
    .{ 67, 6, 25, 204, 243, 158, 13, 21, 96 },
    .{ 97, 5, 44, 131, 176, 139, 48, 68, 97 },
    .{ 83, 5, 42, 156, 111, 152, 26, 49, 152 },
    .{ 80, 5, 58, 178, 74, 83, 33, 62, 145 },
    .{ 86, 5, 32, 154, 192, 168, 14, 22, 163 },
    .{ 85, 5, 32, 156, 216, 148, 19, 29, 73 },
    .{ 77, 7, 64, 116, 132, 122, 37, 126, 120 },
    .{ 101, 21, 107, 181, 192, 103, 19, 67, 125 },
};
const vp9_partition_probs = [16][3]u8{
    .{ 199, 122, 141 }, .{ 147, 63, 159 }, .{ 148, 133, 118 }, .{ 121, 104, 114 },
    .{ 174, 73, 87 },   .{ 92, 41, 83 },   .{ 82, 99, 50 },    .{ 53, 39, 39 },
    .{ 177, 58, 59 },   .{ 68, 26, 63 },   .{ 52, 79, 25 },    .{ 17, 14, 12 },
    .{ 222, 34, 30 },   .{ 72, 16, 44 },   .{ 58, 32, 12 },    .{ 10, 7, 6 },
};
const vp9_inter_mode_probs = [7][3]u8{
    .{ 2, 173, 34 }, .{ 7, 145, 85 }, .{ 7, 166, 63 }, .{ 7, 94, 66 },
    .{ 8, 64, 46 },  .{ 17, 81, 31 }, .{ 25, 29, 30 },
};
const vp9_interp_filter_probs = [4][2]u8{ .{ 235, 162 }, .{ 36, 255 }, .{ 34, 3 }, .{ 149, 144 } };
const vp9_is_inter_probs = [4]u8{ 9, 102, 187, 225 };
const vp9_comp_mode_probs = [5]u8{ 239, 183, 119, 96, 41 };
const vp9_single_ref_probs = [5][2]u8{ .{ 33, 16 }, .{ 77, 74 }, .{ 142, 142 }, .{ 172, 170 }, .{ 238, 247 } };
const vp9_comp_ref_probs = [5]u8{ 50, 126, 123, 221, 226 };
const vp9_coef_probs = [1584]u8{
    195, 29, 183, 84, 49, 136, 8, 42, 71,
    31, 107, 169, 35, 99, 159, 17, 82, 140, 8, 66, 114, 2, 44, 76, 1, 19, 32,
    40, 132, 201, 29, 114, 187, 13, 91, 157, 7, 75, 127, 3, 58, 95, 1, 28, 47,
    69, 142, 221, 42, 122, 201, 15, 91, 159, 6, 67, 121, 1, 42, 77, 1, 17, 31,
    102, 148, 228, 67, 117, 204, 17, 82, 154, 6, 59, 114, 2, 39, 75, 1, 15, 29,
    156, 57, 233, 119, 57, 212, 58, 48, 163, 29, 40, 124, 12, 30, 81, 3, 12, 31,
    191, 107, 226, 124, 117, 204, 25, 99, 155,
    29, 148, 210, 37, 126, 194, 8, 93, 157, 2, 68, 118, 1, 39, 69, 1, 17, 33,
    41, 151, 213, 27, 123, 193, 3, 82, 144, 1, 58, 105, 1, 32, 60, 1, 13, 26,
    59, 159, 220, 23, 126, 198, 4, 88, 151, 1, 66, 114, 1, 38, 71, 1, 18, 34,
    114, 136, 232, 51, 114, 207, 11, 83, 155, 3, 56, 105, 1, 33, 65, 1, 17, 34,
    149, 65, 234, 121, 57, 215, 61, 49, 166, 28, 36, 114, 12, 25, 76, 3, 16, 42,
    214, 49, 220, 132, 63, 188, 42, 65, 137,
    85, 137, 221, 104, 131, 216, 49, 111, 192, 21, 87, 155, 2, 49, 87, 1, 16, 28,
    89, 163, 230, 90, 137, 220, 29, 100, 183, 10, 70, 135, 2, 42, 81, 1, 17, 33,
    108, 167, 237, 55, 133, 222, 15, 97, 179, 4, 72, 135, 1, 45, 85, 1, 19, 38,
    124, 146, 240, 66, 124, 224, 17, 88, 175, 4, 58, 122, 1, 36, 75, 1, 18, 37,
    141, 79, 241, 126, 70, 227, 66, 58, 182, 30, 44, 136, 12, 34, 96, 2, 20, 47,
    229, 99, 249, 143, 111, 235, 46, 109, 192,
    82, 158, 236, 94, 146, 224, 25, 117, 191, 9, 87, 149, 3, 56, 99, 1, 33, 57,
    83, 167, 237, 68, 145, 222, 10, 103, 177, 2, 72, 131, 1, 41, 79, 1, 20, 39,
    99, 167, 239, 47, 141, 224, 10, 104, 178, 2, 73, 133, 1, 44, 85, 1, 22, 47,
    127, 145, 243, 71, 129, 228, 17, 93, 177, 3, 61, 124, 1, 41, 84, 1, 21, 52,
    157, 78, 244, 140, 72, 231, 69, 58, 184, 31, 44, 137, 14, 38, 105, 8, 23, 61,
    125, 34, 187, 52, 41, 133, 6, 31, 56,
    37, 109, 153, 51, 102, 147, 23, 87, 128, 8, 67, 101, 1, 41, 63, 1, 19, 29,
    31, 154, 185, 17, 127, 175, 6, 96, 145, 2, 73, 114, 1, 51, 82, 1, 28, 45,
    23, 163, 200, 10, 131, 185, 2, 93, 148, 1, 67, 111, 1, 41, 69, 1, 14, 24,
    29, 176, 217, 12, 145, 201, 3, 101, 156, 1, 69, 111, 1, 39, 63, 1, 14, 23,
    57, 192, 233, 25, 154, 215, 6, 109, 167, 3, 78, 118, 1, 48, 69, 1, 21, 29,
    202, 105, 245, 108, 106, 216, 18, 90, 144,
    33, 172, 219, 64, 149, 206, 14, 117, 177, 5, 90, 141, 2, 61, 95, 1, 37, 57,
    33, 179, 220, 11, 140, 198, 1, 89, 148, 1, 60, 104, 1, 33, 57, 1, 12, 21,
    30, 181, 221, 8, 141, 198, 1, 87, 145, 1, 58, 100, 1, 31, 55, 1, 12, 20,
    32, 186, 224, 7, 142, 198, 1, 86, 143, 1, 58, 100, 1, 31, 55, 1, 12, 22,
    57, 192, 227, 20, 143, 204, 3, 96, 154, 1, 68, 112, 1, 42, 69, 1, 19, 32,
    212, 35, 215, 113, 47, 169, 29, 48, 105,
    74, 129, 203, 106, 120, 203, 49, 107, 178, 19, 84, 144, 4, 50, 84, 1, 15, 25,
    71, 172, 217, 44, 141, 209, 15, 102, 173, 6, 76, 133, 2, 51, 89, 1, 24, 42,
    64, 185, 231, 31, 148, 216, 8, 103, 175, 3, 74, 131, 1, 46, 81, 1, 18, 30,
    65, 196, 235, 25, 157, 221, 5, 105, 174, 1, 67, 120, 1, 38, 69, 1, 15, 30,
    65, 204, 238, 30, 156, 224, 7, 107, 177, 2, 70, 124, 1, 42, 73, 1, 18, 34,
    225, 86, 251, 144, 104, 235, 42, 99, 181,
    85, 175, 239, 112, 165, 229, 29, 136, 200, 12, 103, 162, 6, 77, 123, 2, 53, 84,
    75, 183, 239, 30, 155, 221, 3, 106, 171, 1, 74, 128, 1, 44, 76, 1, 17, 28,
    73, 185, 240, 27, 159, 222, 2, 107, 172, 1, 75, 127, 1, 42, 73, 1, 17, 29,
    62, 190, 238, 21, 159, 222, 2, 107, 172, 1, 72, 122, 1, 40, 71, 1, 18, 32,
    61, 199, 240, 27, 161, 226, 4, 113, 180, 1, 76, 129, 1, 46, 80, 1, 23, 41,
    7, 27, 153, 5, 30, 95, 1, 16, 30,
    50, 75, 127, 57, 75, 124, 27, 67, 108, 10, 54, 86, 1, 33, 52, 1, 12, 18,
    43, 125, 151, 26, 108, 148, 7, 83, 122, 2, 59, 89, 1, 38, 60, 1, 17, 27,
    23, 144, 163, 13, 112, 154, 2, 75, 117, 1, 50, 81, 1, 31, 51, 1, 14, 23,
    18, 162, 185, 6, 123, 171, 1, 78, 125, 1, 51, 86, 1, 31, 54, 1, 14, 23,
    15, 199, 227, 3, 150, 204, 1, 91, 146, 1, 55, 95, 1, 30, 53, 1, 11, 20,
    19, 55, 240, 19, 59, 196, 3, 52, 105,
    41, 166, 207, 104, 153, 199, 31, 123, 181, 14, 101, 152, 5, 72, 106, 1, 36, 52,
    35, 176, 211, 12, 131, 190, 2, 88, 144, 1, 60, 101, 1, 36, 60, 1, 16, 28,
    28, 183, 213, 8, 134, 191, 1, 86, 142, 1, 56, 96, 1, 30, 53, 1, 12, 20,
    20, 190, 215, 4, 135, 192, 1, 84, 139, 1, 53, 91, 1, 28, 49, 1, 11, 20,
    13, 196, 216, 2, 137, 192, 1, 86, 143, 1, 57, 99, 1, 32, 56, 1, 13, 24,
    211, 29, 217, 96, 47, 156, 22, 43, 87,
    78, 120, 193, 111, 116, 186, 46, 102, 164, 15, 80, 128, 2, 49, 76, 1, 18, 28,
    71, 161, 203, 42, 132, 192, 10, 98, 150, 3, 69, 109, 1, 44, 70, 1, 18, 29,
    57, 186, 211, 30, 140, 196, 4, 93, 146, 1, 62, 102, 1, 38, 65, 1, 16, 27,
    47, 199, 217, 14, 145, 196, 1, 88, 142, 1, 57, 98, 1, 36, 62, 1, 15, 26,
    26, 219, 229, 5, 155, 207, 1, 94, 151, 1, 60, 104, 1, 36, 62, 1, 16, 28,
    233, 29, 248, 146, 47, 220, 43, 52, 140,
    100, 163, 232, 179, 161, 222, 63, 142, 204, 37, 113, 174, 26, 89, 137, 18, 68, 97,
    85, 181, 230, 32, 146, 209, 7, 100, 164, 3, 71, 121, 1, 45, 77, 1, 18, 30,
    65, 187, 230, 20, 148, 207, 2, 97, 159, 1, 68, 116, 1, 40, 70, 1, 14, 29,
    40, 194, 227, 8, 147, 204, 1, 94, 155, 1, 65, 112, 1, 39, 66, 1, 14, 26,
    16, 208, 228, 3, 151, 207, 1, 98, 160, 1, 67, 117, 1, 41, 74, 1, 17, 31,
    17, 38, 140, 7, 34, 80, 1, 17, 29,
    37, 75, 128, 41, 76, 128, 26, 66, 116, 12, 52, 94, 2, 32, 55, 1, 10, 16,
    50, 127, 154, 37, 109, 152, 16, 82, 121, 5, 59, 85, 1, 35, 54, 1, 13, 20,
    40, 142, 167, 17, 110, 157, 2, 71, 112, 1, 44, 72, 1, 27, 45, 1, 11, 17,
    30, 175, 188, 9, 124, 169, 1, 74, 116, 1, 48, 78, 1, 30, 49, 1, 11, 18,
    10, 222, 223, 2, 150, 194, 1, 83, 128, 1, 48, 79, 1, 27, 45, 1, 11, 17,
    36, 41, 235, 29, 36, 193, 10, 27, 111,
    85, 165, 222, 177, 162, 215, 110, 135, 195, 57, 113, 168, 23, 83, 120, 10, 49, 61,
    85, 190, 223, 36, 139, 200, 5, 90, 146, 1, 60, 103, 1, 38, 65, 1, 18, 30,
    72, 202, 223, 23, 141, 199, 2, 86, 140, 1, 56, 97, 1, 36, 61, 1, 16, 27,
    55, 218, 225, 13, 145, 200, 1, 86, 141, 1, 57, 99, 1, 35, 61, 1, 13, 22,
    15, 235, 212, 1, 132, 184, 1, 84, 139, 1, 57, 97, 1, 34, 56, 1, 14, 23,
    181, 21, 201, 61, 37, 123, 10, 38, 71,
    47, 106, 172, 95, 104, 173, 42, 93, 159, 18, 77, 131, 4, 50, 81, 1, 17, 23,
    62, 147, 199, 44, 130, 189, 28, 102, 154, 18, 75, 115, 2, 44, 65, 1, 12, 19,
    55, 153, 210, 24, 130, 194, 3, 93, 146, 1, 61, 97, 1, 31, 50, 1, 10, 16,
    49, 186, 223, 17, 148, 204, 1, 96, 142, 1, 53, 83, 1, 26, 44, 1, 11, 17,
    13, 217, 212, 2, 136, 180, 1, 78, 124, 1, 50, 83, 1, 29, 49, 1, 14, 23,
    197, 13, 247, 82, 17, 222, 25, 17, 162,
    126, 186, 247, 234, 191, 243, 176, 177, 234, 104, 158, 220, 66, 128, 186, 55, 90, 137,
    111, 197, 242, 46, 158, 219, 9, 104, 171, 2, 65, 125, 1, 44, 80, 1, 17, 91,
    104, 208, 245, 39, 168, 224, 3, 109, 162, 1, 79, 124, 1, 50, 102, 1, 43, 102,
    84, 220, 246, 31, 177, 231, 2, 115, 180, 1, 79, 134, 1, 55, 77, 1, 60, 79,
    43, 243, 240, 8, 180, 217, 1, 115, 166, 1, 84, 121, 1, 51, 67, 1, 16, 6,
};
const vp9_kf_y_mode_probs = [900]u8{
    137, 30, 42, 148, 151, 207, 70, 52, 91, 92, 45, 102, 136, 116, 180, 74, 90, 100, 73, 32, 19, 187, 222, 215, 46, 34, 100, 91, 30, 32, 116, 121, 186, 93, 86, 94, 72, 35, 36, 149, 68, 206, 68, 63, 105, 73, 31, 28, 138, 57, 124, 55, 122, 151, 67, 23, 21, 140, 126, 197, 40, 37, 171, 86, 27, 28, 128, 154, 212, 45, 43, 53, 74, 32, 27, 107, 86, 160, 63, 134, 102, 59, 67, 44, 140, 161, 202, 78, 67, 119,
    63, 36, 126, 146, 123, 158, 60, 90, 96, 43, 46, 168, 134, 107, 128, 69, 142, 92, 44, 29, 68, 159, 201, 177, 50, 57, 77, 58, 38, 76, 114, 97, 172, 78, 133, 92, 46, 41, 76, 140, 63, 184, 69, 112, 57, 38, 32, 85, 140, 46, 112, 54, 151, 133, 39, 27, 61, 131, 110, 175, 44, 75, 136, 52, 30, 74, 113, 130, 175, 51, 64, 58, 47, 35, 80, 100, 74, 143, 64, 163, 74, 36, 61, 116, 114, 128, 162, 80, 125, 82,
    82, 26, 26, 171, 208, 204, 44, 32, 105, 55, 44, 68, 166, 179, 192, 57, 57, 108, 42, 26, 11, 199, 241, 228, 23, 15, 85, 68, 42, 19, 131, 160, 199, 55, 52, 83, 58, 50, 25, 139, 115, 232, 39, 52, 118, 50, 35, 33, 153, 104, 162, 64, 59, 131, 44, 24, 16, 150, 177, 202, 33, 19, 156, 55, 27, 12, 153, 203, 218, 26, 27, 49, 53, 49, 21, 110, 116, 168, 59, 80, 76, 38, 72, 19, 168, 203, 212, 50, 50, 107,
    103, 26, 36, 129, 132, 201, 83, 80, 93, 59, 38, 83, 112, 103, 162, 98, 136, 90, 62, 30, 23, 158, 200, 207, 59, 57, 50, 67, 30, 29, 84, 86, 191, 102, 91, 59, 60, 32, 33, 112, 71, 220, 64, 89, 104, 53, 26, 34, 130, 56, 149, 84, 120, 103, 53, 21, 23, 133, 109, 210, 56, 77, 172, 77, 19, 29, 112, 142, 228, 55, 66, 36, 61, 29, 29, 93, 97, 165, 83, 175, 162, 47, 47, 43, 114, 137, 181, 100, 99, 95,
    69, 23, 29, 128, 83, 199, 46, 44, 101, 53, 40, 55, 139, 69, 183, 61, 80, 110, 40, 29, 19, 161, 180, 207, 43, 24, 91, 60, 34, 19, 105, 61, 198, 53, 64, 89, 52, 31, 22, 158, 40, 209, 58, 62, 89, 44, 31, 29, 147, 46, 158, 56, 102, 198, 35, 19, 12, 135, 87, 209, 41, 45, 167, 55, 25, 21, 118, 95, 215, 38, 39, 66, 51, 38, 25, 113, 58, 164, 70, 93, 97, 47, 54, 34, 146, 108, 203, 72, 103, 151,
    64, 19, 37, 156, 66, 138, 49, 95, 133, 46, 27, 80, 150, 55, 124, 55, 121, 135, 36, 23, 27, 165, 149, 166, 54, 64, 118, 53, 21, 36, 131, 63, 163, 60, 109, 81, 40, 26, 35, 154, 40, 185, 51, 97, 123, 35, 19, 34, 179, 19, 97, 48, 129, 124, 36, 20, 26, 136, 62, 164, 33, 77, 154, 45, 18, 32, 130, 90, 157, 40, 79, 91, 45, 26, 28, 129, 45, 129, 49, 147, 123, 38, 44, 51, 136, 74, 162, 57, 97, 121,
    75, 17, 22, 136, 138, 185, 32, 34, 166, 56, 39, 58, 133, 117, 173, 48, 53, 187, 35, 21, 12, 161, 212, 207, 20, 23, 145, 56, 29, 19, 117, 109, 181, 55, 68, 112, 47, 29, 17, 153, 64, 220, 59, 51, 114, 46, 16, 24, 136, 76, 147, 41, 64, 172, 34, 17, 11, 108, 152, 187, 13, 15, 209, 51, 24, 14, 115, 133, 209, 32, 26, 104, 55, 30, 18, 122, 79, 179, 44, 88, 116, 37, 49, 25, 129, 168, 164, 41, 54, 148,
    82, 22, 32, 127, 143, 213, 39, 41, 70, 62, 44, 61, 123, 105, 189, 48, 57, 64, 47, 25, 17, 175, 222, 220, 24, 30, 86, 68, 36, 17, 106, 102, 206, 59, 74, 74, 57, 39, 23, 151, 68, 216, 55, 63, 58, 49, 30, 35, 141, 70, 168, 82, 40, 115, 51, 25, 15, 136, 129, 202, 38, 35, 139, 68, 26, 16, 111, 141, 215, 29, 28, 28, 59, 39, 19, 114, 75, 180, 77, 104, 42, 40, 61, 26, 126, 152, 206, 61, 59, 93,
    78, 23, 39, 111, 117, 170, 74, 124, 94, 48, 34, 86, 101, 92, 146, 78, 179, 134, 47, 22, 24, 138, 187, 178, 68, 69, 59, 56, 25, 33, 105, 112, 187, 95, 177, 129, 48, 31, 27, 114, 63, 183, 82, 116, 56, 43, 28, 37, 121, 63, 123, 61, 192, 169, 42, 17, 24, 109, 97, 177, 56, 76, 122, 58, 18, 28, 105, 139, 182, 70, 92, 63, 46, 23, 32, 74, 86, 150, 67, 183, 88, 36, 38, 48, 92, 122, 165, 88, 137, 91,
    65, 70, 60, 155, 159, 199, 61, 60, 81, 44, 78, 115, 132, 119, 173, 71, 112, 93, 39, 38, 21, 184, 227, 206, 42, 32, 64, 58, 47, 36, 124, 137, 193, 80, 82, 78, 49, 50, 35, 144, 95, 205, 63, 78, 59, 41, 53, 52, 148, 71, 142, 65, 128, 51, 40, 36, 28, 143, 143, 202, 40, 55, 137, 52, 34, 29, 129, 183, 227, 42, 35, 43, 42, 44, 44, 104, 105, 164, 64, 130, 80, 43, 81, 53, 140, 169, 204, 68, 84, 72,
};
const vp9_kf_uv_mode_probs = [10][9]u8{
    .{ 144, 11, 54, 157, 195, 130, 46, 58, 108 },
    .{ 118, 15, 123, 148, 131, 101, 44, 93, 131 },
    .{ 113, 12, 23, 188, 226, 142, 26, 32, 125 },
    .{ 120, 11, 50, 123, 163, 135, 64, 77, 103 },
    .{ 113, 9, 36, 155, 111, 157, 32, 44, 161 },
    .{ 116, 9, 55, 176, 76, 96, 37, 61, 149 },
    .{ 115, 9, 28, 141, 161, 167, 21, 25, 193 },
    .{ 120, 12, 32, 145, 195, 142, 32, 38, 86 },
    .{ 116, 12, 64, 120, 140, 125, 49, 115, 121 },
    .{ 102, 19, 66, 162, 182, 122, 35, 59, 128 },
};
const vp9_kf_partition_probs = [16][3]u8{
    .{ 158, 97, 94 }, .{ 93, 24, 99 }, .{ 85, 119, 44 }, .{ 62, 59, 67 },
    .{ 149, 53, 53 }, .{ 94, 20, 48 }, .{ 83, 53, 24 }, .{ 52, 18, 18 },
    .{ 150, 40, 39 }, .{ 78, 12, 26 }, .{ 67, 33, 11 }, .{ 24, 7, 5 },
    .{ 174, 35, 49 }, .{ 68, 11, 27 }, .{ 57, 15, 9 }, .{ 12, 3, 3 },
};
const vp9_dc_qlookup = [256]i32{
    4, 8, 8, 9, 10, 11, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 23, 24, 25, 26, 26, 27, 28, 29, 30, 31, 32, 32, 33, 34, 35, 36, 37, 38, 38, 39, 40,
    41, 42, 43, 43, 44, 45, 46, 47, 48, 48, 49, 50, 51, 52, 53, 53, 54, 55, 56, 57, 57, 58, 59, 60, 61, 62, 62, 63, 64, 65, 66, 66, 67, 68, 69, 70, 70, 71, 72,
    73, 74, 74, 75, 76, 77, 78, 78, 79, 80, 81, 81, 82, 83, 84, 85, 85, 87, 88, 90, 92, 93, 95, 96, 98, 99, 101, 102, 104, 105, 107, 108, 110, 111, 113, 114,
    116, 117, 118, 120, 121, 123, 125, 127, 129, 131, 134, 136, 138, 140, 142, 144, 146, 148, 150, 152, 154, 156, 158, 161, 164, 166, 169, 172, 174, 177, 180,
    182, 185, 187, 190, 192, 195, 199, 202, 205, 208, 211, 214, 217, 220, 223, 226, 230, 233, 237, 240, 243, 247, 250, 253, 257, 261, 265, 269, 272, 276, 280,
    284, 288, 292, 296, 300, 304, 309, 313, 317, 322, 326, 330, 335, 340, 344, 349, 354, 359, 364, 369, 374, 379, 384, 389, 395, 400, 406, 411, 417, 423, 429,
    435, 441, 447, 454, 461, 467, 475, 482, 489, 497, 505, 513, 522, 530, 539, 549, 559, 569, 579, 590, 602, 614, 626, 640, 654, 668, 684, 700, 717, 736, 755,
    775, 796, 819, 843, 869, 896, 925, 955, 988, 1022, 1058, 1098, 1139, 1184, 1232, 1282, 1336,
};
const vp9_ac_qlookup = [256]i32{
    4, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42, 43, 44, 45,
    46, 47, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81, 82, 83, 84,
    85, 86, 87, 88, 89, 90, 91, 92, 93, 94, 95, 96, 97, 98, 99, 100, 101, 102, 104, 106, 108, 110, 112, 114, 116, 118, 120, 122, 124, 126, 128, 130, 132, 134,
    136, 138, 140, 142, 144, 146, 148, 150, 152, 155, 158, 161, 164, 167, 170, 173, 176, 179, 182, 185, 188, 191, 194, 197, 200, 203, 207, 211, 215, 219, 223,
    227, 231, 235, 239, 243, 247, 251, 255, 260, 265, 270, 275, 280, 285, 290, 295, 300, 305, 311, 317, 323, 329, 335, 341, 347, 353, 359, 366, 373, 380, 387,
    394, 401, 408, 416, 424, 432, 440, 448, 456, 465, 474, 483, 492, 501, 510, 520, 530, 540, 550, 560, 571, 582, 593, 604, 615, 627, 639, 651, 663, 676, 689,
    702, 715, 729, 743, 757, 771, 786, 801, 816, 832, 848, 864, 881, 898, 915, 933, 951, 969, 988, 1007, 1026, 1046, 1066, 1087, 1108, 1129, 1151, 1173, 1196,
    1219, 1243, 1267, 1292, 1317, 1343, 1369, 1396, 1423, 1451, 1479, 1508, 1537, 1567, 1597, 1628, 1660, 1692, 1725, 1759, 1793, 1828,
};
const vp9_pareto = [1024]u8{
    3, 86, 128, 6, 86, 23, 88, 29, 9, 86, 129, 17, 88, 61, 94, 76,
    15, 87, 129, 28, 89, 93, 100, 110, 20, 88, 130, 38, 91, 118, 106, 136,
    26, 89, 131, 48, 92, 139, 111, 156, 31, 90, 131, 58, 94, 156, 117, 171,
    37, 90, 132, 66, 95, 171, 122, 184, 42, 91, 132, 75, 97, 183, 127, 194,
    47, 92, 133, 83, 98, 193, 132, 202, 52, 93, 133, 90, 100, 201, 137, 208,
    57, 94, 134, 98, 101, 208, 142, 214, 62, 94, 135, 105, 103, 214, 146, 218,
    66, 95, 135, 111, 104, 219, 151, 222, 71, 96, 136, 117, 106, 224, 155, 225,
    76, 97, 136, 123, 107, 227, 159, 228, 80, 98, 137, 129, 109, 231, 162, 231,
    84, 98, 138, 134, 110, 234, 166, 233, 89, 99, 138, 140, 112, 236, 170, 235,
    93, 100, 139, 145, 113, 238, 173, 236, 97, 101, 140, 149, 115, 240, 176, 238,
    101, 102, 140, 154, 116, 242, 179, 239, 105, 103, 141, 158, 118, 243, 182, 240,
    109, 104, 141, 162, 119, 244, 185, 241, 113, 104, 142, 166, 120, 245, 187, 242,
    116, 105, 143, 170, 122, 246, 190, 243, 120, 106, 143, 173, 123, 247, 192, 244,
    123, 107, 144, 177, 125, 248, 195, 244, 127, 108, 145, 180, 126, 249, 197, 245,
    130, 109, 145, 183, 128, 249, 199, 245, 134, 110, 146, 186, 129, 250, 201, 246,
    137, 111, 147, 189, 131, 251, 203, 246, 140, 112, 147, 192, 132, 251, 205, 247,
    143, 113, 148, 194, 133, 251, 207, 247, 146, 114, 149, 197, 135, 252, 208, 248,
    149, 115, 149, 199, 136, 252, 210, 248, 152, 115, 150, 201, 138, 252, 211, 248,
    155, 116, 151, 204, 139, 253, 213, 249, 158, 117, 151, 206, 140, 253, 214, 249,
    161, 118, 152, 208, 142, 253, 216, 249, 163, 119, 153, 210, 143, 253, 217, 249,
    166, 120, 153, 212, 144, 254, 218, 250, 168, 121, 154, 213, 146, 254, 220, 250,
    171, 122, 155, 215, 147, 254, 221, 250, 173, 123, 155, 217, 148, 254, 222, 250,
    176, 124, 156, 218, 150, 254, 223, 250, 178, 125, 157, 220, 151, 254, 224, 251,
    180, 126, 157, 221, 152, 254, 225, 251, 183, 127, 158, 222, 153, 254, 226, 251,
    185, 128, 159, 224, 155, 255, 227, 251, 187, 129, 160, 225, 156, 255, 228, 251,
    189, 131, 160, 226, 157, 255, 228, 251, 191, 132, 161, 227, 159, 255, 229, 251,
    193, 133, 162, 228, 160, 255, 230, 252, 195, 134, 163, 230, 161, 255, 231, 252,
    197, 135, 163, 231, 162, 255, 231, 252, 199, 136, 164, 232, 163, 255, 232, 252,
    201, 137, 165, 233, 165, 255, 233, 252, 202, 138, 166, 233, 166, 255, 233, 252,
    204, 139, 166, 234, 167, 255, 234, 252, 206, 140, 167, 235, 168, 255, 235, 252,
    207, 141, 168, 236, 169, 255, 235, 252, 209, 142, 169, 237, 171, 255, 236, 252,
    210, 144, 169, 237, 172, 255, 236, 252, 212, 145, 170, 238, 173, 255, 237, 252,
    214, 146, 171, 239, 174, 255, 237, 253, 215, 147, 172, 240, 175, 255, 238, 253,
    216, 148, 173, 240, 176, 255, 238, 253, 218, 149, 173, 241, 177, 255, 239, 253,
    219, 150, 174, 241, 179, 255, 239, 253, 220, 152, 175, 242, 180, 255, 240, 253,
    222, 153, 176, 242, 181, 255, 240, 253, 223, 154, 177, 243, 182, 255, 240, 253,
    224, 155, 178, 244, 183, 255, 241, 253, 225, 156, 178, 244, 184, 255, 241, 253,
    226, 158, 179, 244, 185, 255, 242, 253, 228, 159, 180, 245, 186, 255, 242, 253,
    229, 160, 181, 245, 187, 255, 242, 253, 230, 161, 182, 246, 188, 255, 243, 253,
    231, 163, 183, 246, 189, 255, 243, 253, 232, 164, 184, 247, 190, 255, 243, 253,
    233, 165, 185, 247, 191, 255, 244, 253, 234, 166, 185, 247, 192, 255, 244, 253,
    235, 168, 186, 248, 193, 255, 244, 253, 236, 169, 187, 248, 194, 255, 244, 253,
    236, 170, 188, 248, 195, 255, 245, 253, 237, 171, 189, 249, 196, 255, 245, 254,
    238, 173, 190, 249, 197, 255, 245, 254, 239, 174, 191, 249, 198, 255, 245, 254,
    240, 175, 192, 249, 199, 255, 246, 254, 240, 177, 193, 250, 200, 255, 246, 254,
    241, 178, 194, 250, 201, 255, 246, 254, 242, 179, 195, 250, 202, 255, 246, 254,
    242, 181, 196, 250, 203, 255, 247, 254, 243, 182, 197, 251, 204, 255, 247, 254,
    244, 184, 198, 251, 205, 255, 247, 254, 244, 185, 199, 251, 206, 255, 247, 254,
    245, 186, 200, 251, 207, 255, 247, 254, 246, 188, 201, 252, 207, 255, 248, 254,
    246, 189, 202, 252, 208, 255, 248, 254, 247, 191, 203, 252, 209, 255, 248, 254,
    247, 192, 204, 252, 210, 255, 248, 254, 248, 194, 205, 252, 211, 255, 248, 254,
    248, 195, 206, 252, 212, 255, 249, 254, 249, 197, 207, 253, 213, 255, 249, 254,
    249, 198, 208, 253, 214, 255, 249, 254, 250, 200, 210, 253, 215, 255, 249, 254,
    250, 201, 211, 253, 215, 255, 249, 254, 250, 203, 212, 253, 216, 255, 249, 254,
    251, 204, 213, 253, 217, 255, 250, 254, 251, 206, 214, 254, 218, 255, 250, 254,
    252, 207, 216, 254, 219, 255, 250, 254, 252, 209, 217, 254, 220, 255, 250, 254,
    252, 211, 218, 254, 221, 255, 250, 254, 253, 213, 219, 254, 222, 255, 250, 254,
    253, 214, 221, 254, 223, 255, 250, 254, 253, 216, 222, 254, 224, 255, 251, 254,
    253, 218, 224, 254, 225, 255, 251, 254, 254, 220, 225, 254, 225, 255, 251, 254,
    254, 222, 227, 255, 226, 255, 251, 254, 254, 224, 228, 255, 227, 255, 251, 254,
    254, 226, 230, 255, 228, 255, 251, 254, 255, 228, 231, 255, 230, 255, 251, 254,
    255, 230, 233, 255, 231, 255, 252, 254, 255, 232, 235, 255, 232, 255, 252, 254,
    255, 235, 237, 255, 233, 255, 252, 254, 255, 238, 240, 255, 235, 255, 252, 255,
    255, 241, 243, 255, 236, 255, 252, 254, 255, 246, 247, 255, 239, 255, 253, 255,
};

pub const Vp9Probs = struct {
    coef_probs: [1584]u8 = vp9_coef_probs,
    tx_probs: [3][2][3]u8 = vp9_tx_probs,
    skip_probs: [3]u8 = vp9_skip_probs,
    partition_probs: [16][3]u8 = vp9_partition_probs,
    y_mode_probs: [4][9]u8 = vp9_y_mode_probs,
    uv_mode_probs: [10][9]u8 = vp9_uv_mode_probs,
    inter_mode_probs: [7][3]u8 = vp9_inter_mode_probs,
    interp_filter_probs: [4][2]u8 = vp9_interp_filter_probs,
    is_inter_probs: [4]u8 = vp9_is_inter_probs,
    comp_mode_probs: [5]u8 = vp9_comp_mode_probs,
    single_ref_probs: [5][2]u8 = vp9_single_ref_probs,
    comp_ref_probs: [5]u8 = vp9_comp_ref_probs,
    mv_joint_probs: [3]u8 = .{ 32, 64, 96 },
    mv_sign_probs: [2]u8 = .{ 128, 128 },
    mv_class_probs: [2][10]u8 = .{ .{ 224, 144, 192, 168, 192, 176, 192, 198, 198, 245 }, .{ 216, 128, 176, 160, 176, 176, 192, 198, 198, 208 } },
    mv_class0_bit_probs: [2]u8 = .{ 216, 208 },
    mv_bits_probs: [2][10]u8 = .{ .{ 136, 140, 148, 160, 176, 192, 224, 234, 234, 240 }, .{ 136, 140, 148, 160, 176, 192, 224, 234, 234, 240 } },
    mv_class0_fr_probs: [2][2][3]u8 = .{ .{ .{ 128, 128, 64 }, .{ 96, 112, 64 } }, .{ .{ 128, 128, 64 }, .{ 96, 112, 64 } } },
    mv_fr_probs: [2][3]u8 = .{ .{ 64, 96, 64 }, .{ 64, 96, 64 } },
    mv_class0_hp_probs: [2]u8 = .{ 160, 160 },
    mv_hp_probs: [2]u8 = .{ 128, 128 },
};
pub const Vp9Decoder = struct {
    magic: u32 = 0,
    probs: Vp9Probs = .{},
    contexts: [4]Vp9Probs = @splat(.{}),
    reference_mode: u32 = 0,
    refs: [8]Vp9RefFrame = @splat(.{}),
    prev_seg: ?[*]u8 = null,
    prev_seg_cols: usize = 0,
    prev_seg_rows: usize = 0,
    prev_mi: ?[*]Vp9Mi = null,
    prev_mi_cols: usize = 0,
    prev_mi_rows: usize = 0,
    prev_width: usize = 0,
    prev_height: usize = 0,
    prev_show: bool = false,
    prev_valid: bool = false,
    prev_keyframe: bool = false,
    lf_ref_deltas: [4]i32 = .{ 1, 0, -1, -1 },
    lf_mode_deltas: [2]i32 = @splat(0),
    seg_probs: [7]u8 = @splat(255),
    seg_pred_probs: [3]u8 = @splat(255),
    seg_abs_or_delta: bool = false,
    seg_feature_enabled: [8][4]bool = @splat(@splat(false)),
    seg_feature_data: [8][4]i32 = @splat(@splat(0)),
    accounted_bytes: usize = 0,
    unsupported_stream: bool = false,
    pub fn resetProbs(self: *Vp9Decoder) void {
        self.probs = .{};
    }
};
fn vp9InvMap(v_in: u32) u32 {
    var v = v_in;
    if (v < 20) return 7 + 13 * v;
    v -= 20;
    var out: u32 = 1;
    while (out <= 253) : (out += 1) {
        if (out >= 7 and (out - 7) % 13 == 0) continue;
        if (v == 0) return out;
        v -= 1;
    }
    return 253;
}
fn vp9InvRecenter(v: i32, m: i32) i32 {
    if (v > 2 * m) return v;
    if ((v & 1) != 0) return m - @divTrunc(v + 1, 2);
    return m + @divTrunc(v, 2);
}
fn vp9InvRemapProb(delta: u32, prob: u8) u8 {
    const v: i32 = @intCast(vp9InvMap(delta));
    const m: i32 = @as(i32, prob) - 1;
    if (m * 2 <= 255) return @intCast(1 + vp9InvRecenter(v, m));
    return @intCast(255 - vp9InvRecenter(v, 254 - m));
}
fn vp9DecodeTermSubexp(bd: *BoolDec) u32 {
    if (bd.literal(1) == 0) return bd.literal(4);
    if (bd.literal(1) == 0) return bd.literal(4) + 16;
    if (bd.literal(1) == 0) return bd.literal(5) + 32;
    const v = bd.literal(7);
    if (v < 65) return v + 64;
    return (v << 1) - 1 + bd.literal(1);
}
fn vp9DiffUpdateProb(bd: *BoolDec, prob: *u8) void {
    if (bd.read(252) == 1) {
        prob.* = vp9InvRemapProb(vp9DecodeTermSubexp(bd), prob.*);
    }
}
fn vp9CoefProbIndex(tx: usize, plane: usize, ref: usize, band: usize, ctx: usize, node: usize) usize {
    const band_off = if (band == 0) @as(usize, 0) else 9 + (band - 1) * 18;
    return ((tx * 2 + plane) * 2 + ref) * 99 + band_off + ctx * 3 + node;
}
fn vp9UpdateMvProb(bd: *BoolDec, prob: *u8) void {
    if (bd.read(252) == 1) prob.* = @intCast((bd.literal(7) << 1) | 1);
}
fn vp9CompressedHeader(dec: *Vp9Decoder, hdr: *const Vp9Header, data: [*]const u8, len: usize) u32 {
    var bd = BoolDec.init(data, len);
    _ = bd.read(128);
    var tx_mode: u32 = 0;
    if (!hdr.lossless) {
        tx_mode = bd.literal(2);
        if (tx_mode == 3) tx_mode += bd.literal(1);
    }
    if (tx_mode == 4) {
        for (0..2) |ctx| vp9DiffUpdateProb(&bd, &dec.probs.tx_probs[0][ctx][0]);
        for (0..2) |ctx| for (0..2) |i| vp9DiffUpdateProb(&bd, &dec.probs.tx_probs[1][ctx][i]);
        for (0..2) |ctx| for (0..3) |i| vp9DiffUpdateProb(&bd, &dec.probs.tx_probs[2][ctx][i]);
    }
    const max_tx: usize = ([_]usize{ 0, 1, 2, 3, 3 })[tx_mode];
    for (0..max_tx + 1) |tx| {
        if (bd.literal(1) == 0) continue;
        for (0..2) |plane| {
            for (0..2) |ref| {
                for (0..6) |band| {
                    const max_ctx: usize = if (band == 0) 3 else 6;
                    for (0..max_ctx) |ctx| {
                        for (0..3) |node| {
                            vp9DiffUpdateProb(&bd, &dec.probs.coef_probs[vp9CoefProbIndex(tx, plane, ref, band, ctx, node)]);
                        }
                    }
                }
            }
        }
    }
    for (0..3) |i| vp9DiffUpdateProb(&bd, &dec.probs.skip_probs[i]);
    if (hdr.keyframe or hdr.intra_only) {
        return tx_mode;
    }
    for (0..7) |i| for (0..3) |j| vp9DiffUpdateProb(&bd, &dec.probs.inter_mode_probs[i][j]);
    if (hdr.interp_filter == 4) {
        for (0..4) |i| for (0..2) |j| vp9DiffUpdateProb(&bd, &dec.probs.interp_filter_probs[i][j]);
    }
    for (0..4) |i| vp9DiffUpdateProb(&bd, &dec.probs.is_inter_probs[i]);
    var compound_allowed = false;
    for (1..3) |i| if (hdr.ref_sign_bias[i] != hdr.ref_sign_bias[0]) {
        compound_allowed = true;
    };
    dec.reference_mode = 0;
    if (compound_allowed and bd.literal(1) == 1) {
        dec.reference_mode = if (bd.literal(1) == 1) 2 else 1;
    }
    if (dec.reference_mode == 2) for (0..5) |i| vp9DiffUpdateProb(&bd, &dec.probs.comp_mode_probs[i]);
    if (dec.reference_mode != 1) for (0..5) |i| for (0..2) |j| vp9DiffUpdateProb(&bd, &dec.probs.single_ref_probs[i][j]);
    if (dec.reference_mode != 0) for (0..5) |i| vp9DiffUpdateProb(&bd, &dec.probs.comp_ref_probs[i]);
    for (0..4) |i| for (0..9) |j| vp9DiffUpdateProb(&bd, &dec.probs.y_mode_probs[i][j]);
    for (0..16) |i| for (0..3) |j| vp9DiffUpdateProb(&bd, &dec.probs.partition_probs[i][j]);
    for (0..3) |i| vp9UpdateMvProb(&bd, &dec.probs.mv_joint_probs[i]);
    for (0..2) |i| {
        vp9UpdateMvProb(&bd, &dec.probs.mv_sign_probs[i]);
        for (0..10) |j| vp9UpdateMvProb(&bd, &dec.probs.mv_class_probs[i][j]);
        vp9UpdateMvProb(&bd, &dec.probs.mv_class0_bit_probs[i]);
        for (0..10) |j| vp9UpdateMvProb(&bd, &dec.probs.mv_bits_probs[i][j]);
    }
    for (0..2) |i| {
        for (0..2) |j| for (0..3) |k| vp9UpdateMvProb(&bd, &dec.probs.mv_class0_fr_probs[i][j][k]);
        for (0..3) |j| vp9UpdateMvProb(&bd, &dec.probs.mv_fr_probs[i][j]);
    }
    if (hdr.allow_high_precision_mv) {
        for (0..2) |i| {
            vp9UpdateMvProb(&bd, &dec.probs.mv_class0_hp_probs[i]);
            vp9UpdateMvProb(&bd, &dec.probs.mv_hp_probs[i]);
        }
    }
    return tx_mode;
}

const vp9_intra_tree = [18]i32{ 0, 2, -9, 4, -1, 6, 8, 12, -2, 10, -4, -5, -3, 14, -8, 16, -6, -7 };
const vp9_partition_tree = [6]i32{ 0, 2, -1, 4, -2, -3 };
const vp9_segment_tree = [14]i32{ 2, 4, 6, 8, 10, 12, 0, -1, -2, -3, -4, -5, -6, -7 };
const vp9_scan_4x4 = [3][16]usize{
    .{ 0, 4, 1, 5, 8, 2, 12, 9, 3, 6, 13, 10, 7, 14, 11, 15 },
    .{ 0, 1, 4, 2, 5, 3, 6, 8, 9, 7, 12, 10, 13, 11, 14, 15 },
    .{ 0, 4, 8, 1, 12, 5, 9, 2, 13, 6, 10, 3, 7, 14, 11, 15 },
};
const vp9_coefband_4x4 = [16]usize{ 0, 1, 1, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 5, 5, 5 };
const vp9_scan_8x8 = [3][64]usize{ .{0,8,1,16,9,2,17,24,10,3,18,25,32,11,4,26,33,19,40,12,34,27,5,41,20,48,13,35,42,28,21,6,49,56,36,43,29,7,14,50,57,44,22,37,15,51,58,30,45,23,52,59,38,31,60,53,46,39,61,54,47,62,55,63}, .{0,1,2,8,9,3,16,10,4,17,11,24,5,18,25,12,19,26,32,6,13,20,33,27,7,34,40,21,28,41,14,35,48,42,29,36,49,22,43,15,56,37,50,44,30,57,23,51,58,45,38,52,31,59,53,46,60,39,61,47,54,55,62,63}, .{0,8,16,1,24,9,32,17,2,40,25,10,33,18,48,3,26,41,11,56,19,34,4,49,27,42,12,35,20,57,50,28,5,43,13,36,58,51,21,44,6,29,59,37,14,52,22,7,45,60,30,15,38,53,23,46,31,61,39,54,47,62,55,63} };
const vp9_scan_16x16 = [3][256]usize{ .{0,16,1,32,17,2,48,33,18,3,64,34,49,19,65,80,50,4,35,66,20,81,96,51,5,36,82,97,67,112,21,52,98,37,83,113,6,68,128,53,22,99,114,84,7,129,38,69,100,115,144,130,85,54,23,8,145,39,70,116,101,131,160,146,55,86,24,71,132,117,161,40,9,102,147,176,162,87,56,25,133,118,177,148,72,103,41,163,10,192,178,88,57,134,149,119,26,164,73,104,193,42,179,208,11,135,89,165,120,150,58,194,180,27,74,209,105,151,136,43,90,224,166,195,181,121,210,59,12,152,106,167,196,75,137,225,211,240,182,122,91,28,197,13,226,168,183,153,44,212,138,107,241,60,29,123,198,184,227,169,242,76,213,154,45,92,14,199,139,61,228,214,170,185,243,108,77,155,30,15,200,229,124,215,244,93,46,186,171,201,109,140,230,62,216,245,31,125,78,156,231,47,187,202,217,94,246,141,63,232,172,110,247,157,79,218,203,126,233,188,248,95,173,142,219,111,249,234,158,127,189,204,250,235,143,174,220,205,159,251,190,221,175,236,237,191,206,252,222,253,207,238,223,254,239,255}, .{0,1,2,16,3,17,4,18,32,5,33,19,6,34,48,20,49,7,35,21,50,64,8,36,65,22,51,37,80,9,66,52,23,38,81,67,10,53,24,82,68,96,39,11,54,83,97,69,25,98,84,40,112,55,12,70,99,113,85,26,41,56,114,100,13,71,128,86,27,115,101,129,42,57,72,116,14,87,130,102,144,73,131,117,28,58,15,88,43,145,103,132,146,118,74,160,89,133,104,29,59,147,119,44,161,148,90,105,134,162,120,176,75,135,149,30,60,163,177,45,121,91,106,164,178,150,192,136,165,179,31,151,193,76,122,61,137,194,107,152,180,208,46,166,167,195,92,181,138,209,123,153,224,196,77,168,210,182,240,108,197,62,154,225,183,169,211,47,139,93,184,226,212,241,198,170,124,155,199,78,213,185,109,227,200,63,228,242,140,214,171,186,156,229,243,125,94,201,244,215,216,230,141,187,202,79,172,110,157,245,217,231,95,246,232,126,203,247,233,173,218,142,111,158,188,248,127,234,219,249,189,204,143,174,159,250,235,205,220,175,190,251,221,191,206,236,207,237,252,222,253,223,238,239,254,255}, .{0,16,32,48,1,64,17,80,33,96,49,2,65,112,18,81,34,128,50,97,3,66,144,19,113,35,82,160,98,51,129,4,67,176,20,114,145,83,36,99,130,52,192,5,161,68,115,21,146,84,208,177,37,131,100,53,162,224,69,6,116,193,147,85,22,240,132,38,178,101,163,54,209,117,70,7,148,194,86,179,225,23,133,39,164,8,102,210,241,55,195,118,149,71,180,24,87,226,134,165,211,40,103,56,72,150,196,242,119,9,181,227,88,166,25,135,41,104,212,57,151,197,120,73,243,182,136,167,213,89,10,228,105,152,198,26,42,121,183,244,168,58,137,229,74,214,90,153,199,184,11,106,245,27,122,230,169,43,215,59,200,138,185,246,75,12,91,154,216,231,107,28,44,201,123,170,60,247,232,76,139,13,92,217,186,248,155,108,29,124,45,202,233,171,61,14,77,140,15,249,93,30,187,156,218,46,109,125,62,172,78,203,31,141,234,94,47,188,63,157,110,250,219,79,126,204,173,142,95,189,111,235,158,220,251,127,174,143,205,236,159,190,221,252,175,206,237,191,253,222,238,207,254,223,239,255} };
const vp9_scan_32x32 = [1024]usize{0,32,1,64,33,2,96,65,34,128,3,97,66,160,129,35,98,4,67,130,161,192,36,99,224,5,162,193,68,131,37,100,225,194,256,163,69,132,6,226,257,288,195,101,164,38,258,7,227,289,133,320,70,196,165,290,259,228,39,321,102,352,8,197,71,134,322,291,260,353,384,229,166,103,40,354,323,292,135,385,198,261,72,9,416,167,386,355,230,324,104,293,41,417,199,136,262,387,448,325,356,10,73,418,231,168,449,294,388,105,419,263,42,200,357,450,137,480,74,326,232,11,389,169,295,420,106,451,481,358,264,327,201,43,138,512,482,390,296,233,170,421,75,452,359,12,513,265,483,328,107,202,514,544,422,391,453,139,44,234,484,297,360,171,76,515,545,266,329,454,13,423,203,108,546,485,576,298,235,140,361,330,172,547,45,455,267,577,486,77,204,362,608,14,299,578,109,236,487,609,331,141,579,46,15,173,610,363,78,205,16,110,237,611,142,47,174,79,206,17,111,238,48,143,80,175,112,207,49,18,239,81,113,19,50,82,114,51,83,115,640,516,392,268,144,20,672,641,548,517,424,393,300,269,176,145,52,21,704,673,642,580,549,518,456,425,394,332,301,270,208,177,146,84,53,22,736,705,674,643,612,581,550,519,488,457,426,395,364,333,302,271,240,209,178,147,116,85,54,23,737,706,675,613,582,551,489,458,427,365,334,303,241,210,179,117,86,55,738,707,614,583,490,459,366,335,242,211,118,87,739,615,491,367,243,119,768,644,520,396,272,148,24,800,769,676,645,552,521,428,397,304,273,180,149,56,25,832,801,770,708,677,646,584,553,522,460,429,398,336,305,274,212,181,150,88,57,26,864,833,802,771,740,709,678,647,616,585,554,523,492,461,430,399,368,337,306,275,244,213,182,151,120,89,58,27,865,834,803,741,710,679,617,586,555,493,462,431,369,338,307,245,214,183,121,90,59,866,835,742,711,618,587,494,463,370,339,246,215,122,91,867,743,619,495,371,247,123,896,772,648,524,400,276,152,28,928,897,804,773,680,649,556,525,432,401,308,277,184,153,60,29,960,929,898,836,805,774,712,681,650,588,557,526,464,433,402,340,309,278,216,185,154,92,61,30,992,961,930,899,868,837,806,775,744,713,682,651,620,589,558,527,496,465,434,403,372,341,310,279,248,217,186,155,124,93,62,31,993,962,931,869,838,807,745,714,683,621,590,559,497,466,435,373,342,311,249,218,187,125,94,63,994,963,870,839,746,715,622,591,498,467,374,343,250,219,126,95,995,871,747,623,499,375,251,127,900,776,652,528,404,280,156,932,901,808,777,684,653,560,529,436,405,312,281,188,157,964,933,902,840,809,778,716,685,654,592,561,530,468,437,406,344,313,282,220,189,158,996,965,934,903,872,841,810,779,748,717,686,655,624,593,562,531,500,469,438,407,376,345,314,283,252,221,190,159,997,966,935,873,842,811,749,718,687,625,594,563,501,470,439,377,346,315,253,222,191,998,967,874,843,750,719,626,595,502,471,378,347,254,223,999,875,751,627,503,379,255,904,780,656,532,408,284,936,905,812,781,688,657,564,533,440,409,316,285,968,937,906,844,813,782,720,689,658,596,565,534,472,441,410,348,317,286,1000,969,938,907,876,845,814,783,752,721,690,659,628,597,566,535,504,473,442,411,380,349,318,287,1001,970,939,877,846,815,753,722,691,629,598,567,505,474,443,381,350,319,1002,971,878,847,754,723,630,599,506,475,382,351,1003,879,755,631,507,383,908,784,660,536,412,940,909,816,785,692,661,568,537,444,413,972,941,910,848,817,786,724,693,662,600,569,538,476,445,414,1004,973,942,911,880,849,818,787,756,725,694,663,632,601,570,539,508,477,446,415,1005,974,943,881,850,819,757,726,695,633,602,571,509,478,447,1006,975,882,851,758,727,634,603,510,479,1007,883,759,635,511,912,788,664,540,944,913,820,789,696,665,572,541,976,945,914,852,821,790,728,697,666,604,573,542,1008,977,946,915,884,853,822,791,760,729,698,667,636,605,574,543,1009,978,947,885,854,823,761,730,699,637,606,575,1010,979,886,855,762,731,638,607,1011,887,763,639,916,792,668,948,917,824,793,700,669,980,949,918,856,825,794,732,701,670,1012,981,950,919,888,857,826,795,764,733,702,671,1013,982,951,889,858,827,765,734,703,1014,983,890,859,766,735,1015,891,767,920,796,952,921,828,797,984,953,922,860,829,798,1016,985,954,923,892,861,830,799,1017,986,955,893,862,831,1018,987,894,863,1019,895,924,956,925,988,957,926,1020,989,958,927,1021,990,959,1022,991,1023};
fn vp9Scan(tx: usize, scan_type: usize) []const usize {
    return switch (tx) {
        0 => &vp9_scan_4x4[scan_type],
        1 => &vp9_scan_8x8[scan_type],
        2 => &vp9_scan_16x16[scan_type],
        else => &vp9_scan_32x32,
    };
}
fn vp9CoefBand(tx: usize, ci: usize) usize {
    if (tx == 0) return vp9_coefband_4x4[ci];
    if (ci == 0) return 0;
    if (ci < 3) return 1;
    if (ci < 6) return 2;
    if (ci < 10) return 3;
    if (ci < 21) return 4;
    return 5;
}

fn vp9TxType(mode: u8) usize {
    return switch (mode) {
        1, 5, 8 => 1,
        2, 6, 7 => 2,
        4, 9 => 3,
        else => 0,
    };
}
fn vp9ScanType(mode: u8) usize {
    return switch (vp9TxType(mode)) {
        1 => 1,
        2 => 2,
        else => 0,
    };
}
const Vp9Counts = struct {
    coef_eob: [4][2][2][6][6][2]u32 = @splat(@splat(@splat(@splat(@splat(@splat(0)))))),
    coef: [4][2][2][6][6][3]u32 = @splat(@splat(@splat(@splat(@splat(@splat(0)))))),
    tx: [3][2][3][2]u32 = @splat(@splat(@splat(@splat(0)))),
    skip: [3][2]u32 = @splat(@splat(0)),
    partition: [16][4]u32 = @splat(@splat(0)),
    y_mode: [4][9][2]u32 = @splat(@splat(@splat(0))),
    uv_mode: [10][9][2]u32 = @splat(@splat(@splat(0))),
    inter_mode: [7][3][2]u32 = @splat(@splat(@splat(0))),
    interp: [4][2][2]u32 = @splat(@splat(@splat(0))),
    is_inter: [4][2]u32 = @splat(@splat(0)),
    comp_mode: [5][2]u32 = @splat(@splat(0)),
    single_ref: [5][2][2]u32 = @splat(@splat(@splat(0))),
    comp_ref: [5][2]u32 = @splat(@splat(0)),
    mv_joint: [3][2]u32 = @splat(@splat(0)),
    mv_sign: [2][2]u32 = @splat(@splat(0)),
    mv_class: [2][10][2]u32 = @splat(@splat(@splat(0))),
    mv_class0_bit: [2][2]u32 = @splat(@splat(0)),
    mv_bits: [2][10][2]u32 = @splat(@splat(@splat(0))),
    mv_class0_fr: [2][2][3][2]u32 = @splat(@splat(@splat(@splat(0)))),
    mv_fr: [2][3][2]u32 = @splat(@splat(@splat(0))),
    mv_class0_hp: [2][2]u32 = @splat(@splat(0)),
    mv_hp: [2][2]u32 = @splat(@splat(0)),
};
fn vp9CountRead(bd: *BoolDec, prob: u32, cnt: *[2]u32) u32 {
    const bit = bd.read(prob);
    cnt[bit] += 1;
    return bit;
}
fn vp9CountTree(bd: *BoolDec, nodes: []const i32, probs: []const u8, counts: [][2]u32) u32 {
    var i: usize = 0;
    while (true) {
        const bit = vp9CountRead(bd, probs[i >> 1], &counts[i >> 1]);
        const v = nodes[i + bit];
        if (v <= 0) return @intCast(-v);
        i = @intCast(v);
    }
}
const Vp9Ctx = struct {
    dec: *Vp9Decoder,
    hdr: *const Vp9Header,
    frame: *Vp8Frame,
    tx_mode: u32,
    mi_cols: usize,
    mi_rows: usize,
    mode4: [*]u8,
    w4: usize,
    skip_mi: [*]u8,
    tx_mi: [*]u8,
    bw_mi: [*]u8,
    bh_mi: [*]u8,
    seg_mi: [*]u8,
    above_ec: [3][*]u8,
    left_ec: [3][*]u8,
    above_part: [*]u8,
    left_part: [*]u8,
    tile_mi_row: usize = 0,
    tile_mi_col: usize = 0,
    tile_mi_col_end: usize = 0,
    mi_info: [*]Vp9Mi,
    seg_pred_mi: [*]u8,
    above_seg_pred: [*]u8,
    left_seg_pred: [*]u8,
    use_prev: bool = false,
    err: c_int = 0,
    counts: Vp9Counts = .{},
};
fn vp9ParetoProb(pivot: u8, node: usize) u8 {
    const p: usize = pivot;
    if (p == 0) return 128;
    const l = (p - 1) / 2;
    if (l >= 127) return vp9_pareto[127 * 8 + node];
    if ((p & 1) == 1) return vp9_pareto[l * 8 + node];
    return @intCast((@as(u32, vp9_pareto[l * 8 + node]) + vp9_pareto[(l + 1) * 8 + node]) >> 1);
}
fn vp9ReadCoefBlock(ctx: *Vp9Ctx, bd: *BoolDec, plane: usize, tx: usize, mode: u8, init_ctx: usize, ref_type: usize, dq_dc: i32, dq_ac: i32, out: [*]i32) usize {
    const n: usize = @as(usize, 4) << @intCast(tx);
    const total = n * n;
    for (0..total) |i| out[i] = 0;
    const st = if (plane == 0 and !ctx.hdr.lossless and tx < 3) vp9ScanType(mode) else 0;
    const scan = vp9Scan(tx, st);
    var energy: [1024]u8 = @splat(0);
    var ci: usize = 0;
    var check_eob = true;
    while (ci < total) {
        const band = vp9CoefBand(tx, ci);
        var pt = init_ctx;
        if (ci > 0) {
            const pos = scan[ci];
            const x = pos % n;
            const y = pos / n;
            if (x > 0 and y > 0) {
                if (st == 1) {
                    pt = energy[pos - 1];
                } else if (st == 2) {
                    pt = energy[pos - n];
                } else {
                    pt = (energy[pos - 1] + energy[pos - n] + 1) >> 1;
                }
            } else if (y > 0) {
                pt = energy[pos - n];
            } else {
                pt = energy[pos - 1];
            }
        }
        const plane_type: usize = if (plane == 0) 0 else 1;
        const p0 = ctx.dec.probs.coef_probs[vp9CoefProbIndex(tx, plane_type, ref_type, band, pt, 0)];
        const p1 = ctx.dec.probs.coef_probs[vp9CoefProbIndex(tx, plane_type, ref_type, band, pt, 1)];
        const p2 = ctx.dec.probs.coef_probs[vp9CoefProbIndex(tx, plane_type, ref_type, band, pt, 2)];
        if (check_eob) {
            const eob_bit = bd.read(p0);
            ctx.counts.coef_eob[tx][plane_type][ref_type][band][pt][eob_bit] += 1;
            if (eob_bit == 0) break;
        }
        if (bd.read(p1) == 0) {
            ctx.counts.coef[tx][plane_type][ref_type][band][pt][0] += 1;
            energy[scan[ci]] = 0;
            ci += 1;
            check_eob = false;
            continue;
        }
        var val: i32 = 1;
        var eclass: u8 = 1;
        const p2_bit = bd.read(p2);
        ctx.counts.coef[tx][plane_type][ref_type][band][pt][1 + p2_bit] += 1;
        if (p2_bit == 1) {
            var full: [8]u8 = undefined;
            for (0..8) |i| full[i] = vp9ParetoProb(p2, i);
            if (bd.read(full[0]) == 0) {
                if (bd.read(full[1]) == 0) {
                    val = 2;
                    eclass = 2;
                } else if (bd.read(full[2]) == 0) {
                    val = 3;
                    eclass = 3;
                } else {
                    val = 4;
                    eclass = 3;
                }
            } else if (bd.read(full[3]) == 0) {
                if (bd.read(full[4]) == 0) {
                    val = 5 + @as(i32, @intCast(bd.read(159)));
                    eclass = 4;
                } else {
                    val = 7 + (@as(i32, @intCast(bd.read(165))) << 1) + @as(i32, @intCast(bd.read(145)));
                    eclass = 4;
                }
            } else if (bd.read(full[5]) == 0) {
                if (bd.read(full[6]) == 0) {
                    val = 11 + (@as(i32, @intCast(bd.read(173))) << 2) + (@as(i32, @intCast(bd.read(148))) << 1) + @as(i32, @intCast(bd.read(140)));
                    eclass = 5;
                } else {
                    val = 19 + (@as(i32, @intCast(bd.read(176))) << 3) + (@as(i32, @intCast(bd.read(155))) << 2) + (@as(i32, @intCast(bd.read(140))) << 1) + @as(i32, @intCast(bd.read(135)));
                    eclass = 5;
                }
            } else if (bd.read(full[7]) == 0) {
                val = 35 + (@as(i32, @intCast(bd.read(180))) << 4) + (@as(i32, @intCast(bd.read(157))) << 3) + (@as(i32, @intCast(bd.read(141))) << 2) + (@as(i32, @intCast(bd.read(134))) << 1) + @as(i32, @intCast(bd.read(130)));
                eclass = 5;
            } else {
                const cat6 = [14]u8{ 254, 254, 254, 252, 249, 243, 230, 196, 177, 153, 140, 133, 130, 129 };
                var v: i32 = 0;
                for (cat6) |pr| v = (v << 1) | @as(i32, @intCast(bd.read(pr)));
                val = v + 67;
                eclass = 5;
            }
        }
        if (bd.read(128) == 1) val = -val;
        const pos = scan[ci];
        out[pos] = @divTrunc(val * (if (pos == 0) dq_dc else dq_ac), if (tx == 3) @as(i32, 2) else @as(i32, 1));
        energy[pos] = eclass;
        ci += 1;
        check_eob = true;
    }
    return ci;
}
fn vp9Iwht4x4(coeff: *const [16]i32, out: *[16]i32) void {
    var tmp: [16]i32 = undefined;
    for (0..4) |r| {
        var a1: i32 = coeff[r * 4 + 0] >> 2;
        var c1: i32 = coeff[r * 4 + 1] >> 2;
        var d1: i32 = coeff[r * 4 + 2] >> 2;
        var b1: i32 = coeff[r * 4 + 3] >> 2;
        a1 += c1;
        d1 -= b1;
        const e1: i32 = (a1 - d1) >> 1;
        b1 = e1 - b1;
        c1 = e1 - c1;
        a1 -= b1;
        d1 += c1;
        tmp[r * 4 + 0] = a1;
        tmp[r * 4 + 1] = b1;
        tmp[r * 4 + 2] = c1;
        tmp[r * 4 + 3] = d1;
    }
    for (0..4) |col| {
        var a1: i32 = tmp[0 * 4 + col];
        var c1: i32 = tmp[1 * 4 + col];
        var d1: i32 = tmp[2 * 4 + col];
        var b1: i32 = tmp[3 * 4 + col];
        a1 += c1;
        d1 -= b1;
        const e1: i32 = (a1 - d1) >> 1;
        b1 = e1 - b1;
        c1 = e1 - c1;
        a1 -= b1;
        d1 += c1;
        out[0 * 4 + col] = a1;
        out[1 * 4 + col] = b1;
        out[2 * 4 + col] = c1;
        out[3 * 4 + col] = d1;
    }
}
fn vp9RoundShift(v: i32, n: u5) i32 {
    return (v + (@as(i32, 1) << (n - 1))) >> n;
}
fn vp9RoundShift64(v: i64, n: u6) i32 {
    return @intCast((v + (@as(i64, 1) << (n - 1))) >> n);
}
fn vp9Idct4One(inp: *const [4]i32, out: *[4]i32) void {
    var step: [4]i32 = undefined;
    step[0] = vp9RoundShift64((@as(i64, inp[0]) + inp[2]) * 11585, 14);
    step[1] = vp9RoundShift64((@as(i64, inp[0]) - inp[2]) * 11585, 14);
    step[2] = vp9RoundShift64(@as(i64, inp[1]) * 6270 - @as(i64, inp[3]) * 15137, 14);
    step[3] = vp9RoundShift64(@as(i64, inp[1]) * 15137 + @as(i64, inp[3]) * 6270, 14);
    out[0] = step[0] + step[3];
    out[1] = step[1] + step[2];
    out[2] = step[1] - step[2];
    out[3] = step[0] - step[3];
}
fn vp9Iadst4One(inp: *const [4]i32, out: *[4]i32) void {
    const x0 = inp[0];
    const x1 = inp[1];
    const x2 = inp[2];
    const x3 = inp[3];
    var s0: i64 = 5283 * @as(i64, x0);
    var s1: i64 = 9929 * @as(i64, x0);
    const s2a: i64 = 13377 * @as(i64, x1);
    var s3: i64 = 15212 * @as(i64, x2);
    const s4: i64 = 5283 * @as(i64, x2);
    const s5: i64 = 9929 * @as(i64, x3);
    const s6: i64 = 15212 * @as(i64, x3);
    const s7: i64 = @as(i64, x0) - x2 + x3;
    s0 = s0 + s3 + s5;
    s1 = s1 - s4 - s6;
    s3 = s2a;
    const s2: i64 = 13377 * s7;
    out[0] = vp9RoundShift64(s0 + s3, 14);
    out[1] = vp9RoundShift64(s1 + s3, 14);
    out[2] = vp9RoundShift64(s2, 14);
    out[3] = vp9RoundShift64(s0 + s1 - s3, 14);
}
fn vp9Idct4x4(coeff: *const [16]i32, tx_type: usize, out: *[16]i32) void {
    var tmp: [16]i32 = undefined;
    for (0..4) |r| {
        const inp = [4]i32{ coeff[r * 4], coeff[r * 4 + 1], coeff[r * 4 + 2], coeff[r * 4 + 3] };
        var o: [4]i32 = undefined;
        if (tx_type == 2 or tx_type == 3) vp9Iadst4One(&inp, &o) else vp9Idct4One(&inp, &o);
        for (0..4) |i| tmp[r * 4 + i] = o[i];
    }
    for (0..4) |col| {
        const inp = [4]i32{ tmp[col], tmp[4 + col], tmp[8 + col], tmp[12 + col] };
        var o: [4]i32 = undefined;
        if (tx_type == 1 or tx_type == 3) vp9Iadst4One(&inp, &o) else vp9Idct4One(&inp, &o);
        for (0..4) |i| out[i * 4 + col] = vp9RoundShift(o[i], 4);
    }
}

const vp9_cos64_lookup = [33]i32{ 16384, 16364, 16305, 16207, 16069, 15893, 15679, 15426, 15137, 14811, 14449, 14053, 13623, 13160, 12665, 12140, 11585, 11003, 10394, 9760, 9102, 8423, 7723, 7005, 6270, 5520, 4756, 3981, 3196, 2404, 1606, 804, 0 };
fn vp9Cos64(angle: i32) i32 {
    const a: usize = @intCast(angle & 127);
    if (a <= 32) return vp9_cos64_lookup[a];
    if (a <= 64) return -vp9_cos64_lookup[64 - a];
    if (a <= 96) return -vp9_cos64_lookup[a - 64];
    return vp9_cos64_lookup[128 - a];
}
fn vp9Brev(num_bits: usize, x: usize) usize {
    var t: usize = 0;
    for (0..num_bits) |i| t += ((x >> @intCast(i)) & 1) << @intCast(num_bits - 1 - i);
    return t;
}
fn vp9Round2(v: i64, n: u6) i32 {
    return @intCast((v + (@as(i64, 1) << (n - 1))) >> n);
}
fn vp9Butterfly(t: [*]i32, a: usize, b: usize, angle: i32, flip: bool) void {
    const x: i64 = @as(i64, t[a]) * vp9Cos64(angle) - @as(i64, t[b]) * vp9Cos64(angle - 32);
    const y: i64 = @as(i64, t[a]) * vp9Cos64(angle - 32) + @as(i64, t[b]) * vp9Cos64(angle);
    t[a] = vp9Round2(x, 14);
    t[b] = vp9Round2(y, 14);
    if (flip) { const tmpv = t[a]; t[a] = t[b]; t[b] = tmpv; }
}
fn vp9Hadamard(t: [*]i32, a0: usize, b0: usize, flip: bool) void {
    const a = if (flip) b0 else a0;
    const b = if (flip) a0 else b0;
    const x = t[a];
    const y = t[b];
    t[a] = x + y;
    t[b] = x - y;
}
fn vp9SButterfly(t: [*]i32, sbuf: [*]i64, a: usize, b: usize, angle: i32, flip: bool) void {
    sbuf[a] = @as(i64, t[a]) * vp9Cos64(angle) - @as(i64, t[b]) * vp9Cos64(angle - 32);
    sbuf[b] = @as(i64, t[a]) * vp9Cos64(angle - 32) + @as(i64, t[b]) * vp9Cos64(angle);
    if (flip) { const tmpv = sbuf[a]; sbuf[a] = sbuf[b]; sbuf[b] = tmpv; }
}
fn vp9SHadamard(t: [*]i32, sbuf: [*]i64, a: usize, b: usize) void {
    t[a] = vp9Round2(sbuf[a] + sbuf[b], 14);
    t[b] = vp9Round2(sbuf[a] - sbuf[b], 14);
}
fn vp9IdctRec(t: [*]i32, n: usize) void {
    const n0: usize = @as(usize, 1) << @intCast(n);
    const n1: usize = @as(usize, 1) << @intCast(n - 1);
    const n2: usize = @as(usize, 1) << @intCast(n - 2);
    const n3: usize = if (n >= 3) @as(usize, 1) << @intCast(n - 3) else 0;
    if (n == 2) {
        vp9Butterfly(t, 0, 1, 16, true);
    } else {
        vp9IdctRec(t, n - 1);
    }
    for (0..n2) |i| vp9Butterfly(t, n1 + i, n0 - 1 - i, 32 - @as(i32, @intCast(vp9Brev(5, n1 + i))), false);
    if (n >= 3) {
        for (0..n3) |i| {
            for (0..2) |j| vp9Hadamard(t, n1 + 4 * i + 2 * j, n1 + 1 + 4 * i + 2 * j, j == 1);
        }
    }
    if (n == 5) {
        for (0..2) |i| {
            for (0..2) |j| vp9Butterfly(t, n0 - n + 3 - n2 * j - 4 * i, n1 + n - 4 + n2 * j + 4 * i, @intCast(28 + 56 * j - 16 * i), true);
        }
        for (0..2) |i| {
            for (0..4) |j| vp9Hadamard(t, n1 + n3 * j + i, n1 + n2 - 5 + n3 * j - i, (j & 1) == 1);
        }
    }
    if (n >= 4) {
        const imax: usize = if (n == 5) 2 else 1;
        for (0..imax) |i| {
            for (0..2) |j| vp9Butterfly(t, n0 - n + 2 - i - n2 * j, n1 + n - 3 + i + n2 * j, @intCast(24 + 48 * j), true);
        }
        for (0..2 * n - 6) |i| {
            for (0..2) |j| vp9Hadamard(t, n1 + n2 * j + i, n1 + n2 - 1 + n2 * j - i, (j & 1) == 1);
        }
    }
    if (n >= 3) {
        for (0..n3) |i| vp9Butterfly(t, n0 - n3 - 1 - i, n1 + n3 + i, 16, true);
    }
    for (0..n1) |i| vp9Hadamard(t, i, n0 - 1 - i, false);
}
fn vp9Idct(t: [*]i32, n: usize) void {
    var copy: [32]i32 = undefined;
    const len: usize = @as(usize, 1) << @intCast(n);
    for (0..len) |i| copy[i] = t[i];
    for (0..len) |i| t[i] = copy[vp9Brev(n, i)];
    vp9IdctRec(t, n);
}
fn vp9Iadst(t: [*]i32, n: usize) void {
    const len: usize = @as(usize, 1) << @intCast(n);
    var copy: [32]i32 = undefined;
    for (0..len) |i| copy[i] = t[i];
    for (0..len / 2) |i| {
        t[2 * i] = copy[len - 1 - 2 * i];
        t[2 * i + 1] = copy[2 * i];
    }
    var sbuf: [32]i64 = undefined;
    if (n == 3) {
        for (0..4) |i| vp9SButterfly(t, &sbuf, 2 * i, 1 + 2 * i, @intCast(30 - 8 * i), true);
        for (0..4) |i| vp9SHadamard(t, &sbuf, i, 4 + i);
        for (0..2) |i| vp9SButterfly(t, &sbuf, 4 + 3 * i, 5 + i, @intCast(24 - 16 * i), true);
        for (0..2) |i| vp9SHadamard(t, &sbuf, 4 + i, 6 + i);
        for (0..2) |i| vp9Hadamard(t, i, 2 + i, false);
        for (0..2) |i| vp9Butterfly(t, 2 + 4 * i, 3 + 4 * i, 16, true);
        for (0..8) |i| copy[i] = t[i];
        for (0..2) |a| {
            for (0..2) |b| {
                for (0..2) |cc| t[4 * a + 2 * b + cc] = copy[4 * (cc ^ b) + 2 * (b ^ a) + a];
            }
        }
        for (0..4) |i| t[1 + 2 * i] = -t[1 + 2 * i];
    } else {
        for (0..8) |i| vp9SButterfly(t, &sbuf, 2 * i, 1 + 2 * i, @intCast(31 - 4 * i), true);
        for (0..8) |i| vp9SHadamard(t, &sbuf, i, 8 + i);
        for (0..4) |i| vp9SButterfly(t, &sbuf, 8 + 2 * i, 9 + 2 * i, 28 - 16 * @as(i32, @intCast(i)), true);
        for (0..4) |i| vp9SHadamard(t, &sbuf, 8 + i, 12 + i);
        for (0..4) |i| vp9Hadamard(t, i, 4 + i, false);
        for (0..2) |i| {
            for (0..2) |j| vp9SButterfly(t, &sbuf, 4 + 8 * i + 3 * j, 5 + 8 * i + j, @intCast(24 - 16 * j), true);
        }
        for (0..2) |i| {
            for (0..2) |j| vp9SHadamard(t, &sbuf, 4 + 8 * j + i, 6 + 8 * j + i);
        }
        for (0..2) |i| {
            for (0..2) |j| vp9Hadamard(t, 8 * j + i, 2 + 8 * j + i, false);
        }
        for (0..2) |i| {
            for (0..2) |j| vp9Butterfly(t, 2 + 4 * j + 8 * i, 3 + 4 * j + 8 * i, @intCast(48 + 64 * (i ^ j)), false);
        }
        for (0..16) |i| copy[i] = t[i];
        for (0..2) |a| {
            for (0..2) |b| {
                for (0..2) |cc| {
                    for (0..2) |d| t[8 * a + 4 * b + 2 * cc + d] = copy[8 * (d ^ cc) + 4 * (cc ^ b) + 2 * (b ^ a) + a];
                }
            }
        }
        for (0..2) |i| {
            for (0..2) |j| t[1 + 12 * j + 2 * i] = -t[1 + 12 * j + 2 * i];
        }
    }
}
fn vp9InvTx(coeff: [*]const i32, out: [*]i32, n: usize, tx_type: usize, lossless: bool) void {
    if (n == 4) {
        var c4: [16]i32 = undefined;
        var o4: [16]i32 = undefined;
        for (0..16) |i| c4[i] = coeff[i];
        if (lossless) vp9Iwht4x4(&c4, &o4) else vp9Idct4x4(&c4, tx_type, &o4);
        for (0..16) |i| out[i] = o4[i];
        return;
    }
    const log2n: usize = if (n == 8) 3 else if (n == 16) 4 else 5;
    var tmp: [1024]i32 = undefined;
    var t: [32]i32 = undefined;
    for (0..n) |r| {
        for (0..n) |k| t[k] = coeff[r * n + k];
        if (tx_type == 2 or tx_type == 3) vp9Iadst(&t, log2n) else vp9Idct(&t, log2n);
        for (0..n) |k| tmp[r * n + k] = t[k];
    }
    const shift: u6 = if (n == 8) 5 else 6;
    for (0..n) |col| {
        for (0..n) |k| t[k] = tmp[k * n + col];
        if (tx_type == 1 or tx_type == 3) vp9Iadst(&t, log2n) else vp9Idct(&t, log2n);
        for (0..n) |r| out[r * n + col] = vp9Round2(t[r], shift);
    }
}

fn vp9Predict(plane: [*]u8, stride: usize, fw: usize, fh: usize, x: usize, y: usize, n: usize, mode: u8, up: bool, left_avail: bool, right_avail: bool) void {
    var above: [65]i32 = @splat(127);
    var left: [32]i32 = @splat(129);
    if (left_avail) {
        for (0..n) |i| {
            const ry = @min(y + i, fh - 1);
            left[i] = plane[ry * stride + x - 1];
        }
    }
    if (up) {
        above[0] = if (left_avail) plane[(y - 1) * stride + x - 1] else 129;
        for (0..n) |i| {
            const px = @min(x + i, fw - 1);
            above[1 + i] = plane[(y - 1) * stride + px];
        }
        if (n == 4 and right_avail) {
            for (n..2 * n) |i| {
                const px = @min(x + i, fw - 1);
                above[1 + i] = plane[(y - 1) * stride + px];
            }
        } else {
            for (n..2 * n) |i| above[1 + i] = above[n];
        }
    }
    const tl = above[0];
    var dc: i32 = 128;
    if (up and left_avail) {
        var sum: i32 = 0;
        for (0..n) |i| sum += above[1 + i] + left[i];
        dc = @divTrunc(sum + @as(i32, @intCast(n)), @as(i32, @intCast(2 * n)));
    } else if (up) {
        var sum: i32 = 0;
        for (0..n) |i| sum += above[1 + i];
        dc = @divTrunc(sum + @as(i32, @intCast(n / 2)), @as(i32, @intCast(n)));
    } else if (left_avail) {
        var sum: i32 = 0;
        for (0..n) |i| sum += left[i];
        dc = @divTrunc(sum + @as(i32, @intCast(n / 2)), @as(i32, @intCast(n)));
    }
    var dst: [32 * 32]i32 = undefined;
    for (0..n) |r| {
        for (0..n) |col| {
            const v: i32 = switch (mode) {
                0 => dc,
                1 => above[1 + col],
                2 => left[r],
                3 => if (r + col + 2 < 2 * n) vp9RoundShift(above[1 + r + col] + 2 * above[2 + r + col] + above[3 + r + col], 2) else above[2 * n],
                4 => blk: {
                    if (r == 0 and col == 0) break :blk vp9RoundShift(left[0] + 2 * tl + above[1], 2);
                    if (r == 0) break :blk vp9RoundShift(above[col - 1] + 2 * above[col] + above[col + 1], 2);
                    if (col == 0 and r == 1) break :blk vp9RoundShift(tl + 2 * left[0] + left[1], 2);
                    if (col == 0) break :blk vp9RoundShift(left[r - 2] + 2 * left[r - 1] + left[r], 2);
                    break :blk dst[(r - 1) * 32 + col - 1];
                },
                5 => blk: {
                    if (r == 0) break :blk vp9RoundShift(above[col] + above[col + 1], 1);
                    if (r == 1 and col == 0) break :blk vp9RoundShift(left[0] + 2 * tl + above[1], 2);
                    if (r == 1) break :blk vp9RoundShift(above[col - 1] + 2 * above[col] + above[col + 1], 2);
                    if (col == 0 and r == 2) break :blk vp9RoundShift(tl + 2 * left[0] + left[1], 2);
                    if (col == 0) break :blk vp9RoundShift(left[r - 3] + 2 * left[r - 2] + left[r - 1], 2);
                    break :blk dst[(r - 2) * 32 + col - 1];
                },
                6 => blk: {
                    if (col == 0 and r == 0) break :blk vp9RoundShift(tl + left[0], 1);
                    if (col == 0) break :blk vp9RoundShift(left[r - 1] + left[r], 1);
                    if (col == 1 and r == 0) break :blk vp9RoundShift(left[0] + 2 * tl + above[1], 2);
                    if (col == 1 and r == 1) break :blk vp9RoundShift(tl + 2 * left[0] + left[1], 2);
                    if (col == 1) break :blk vp9RoundShift(left[r - 2] + 2 * left[r - 1] + left[r], 2);
                    if (r == 0) break :blk vp9RoundShift(above[col - 2] + 2 * above[col - 1] + above[col], 2);
                    break :blk dst[(r - 1) * 32 + col - 2];
                },
                7 => blk: {
                    if ((col & 1) == 0) {
                        const ri = r + col / 2;
                        if (ri + 1 >= n) break :blk left[n - 1];
                        break :blk vp9RoundShift(left[ri] + left[ri + 1], 1);
                    } else {
                        const ri = r + (col - 1) / 2;
                        if (ri + 2 >= n) break :blk if (ri + 2 == n) vp9RoundShift(left[n - 2] + 3 * left[n - 1], 2) else left[n - 1];
                        break :blk vp9RoundShift(left[ri] + 2 * left[ri + 1] + left[ri + 2], 2);
                    }
                },
                8 => if ((r & 1) == 1) vp9RoundShift(above[1 + r / 2 + col] + 2 * above[2 + r / 2 + col] + above[3 + r / 2 + col], 2) else vp9RoundShift(above[1 + r / 2 + col] + above[2 + r / 2 + col], 1),
                9 => clampI(left[r] + above[1 + col] - tl, 0, 255),
                else => dc,
            };
            dst[r * 32 + col] = v;
            plane[(y + r) * stride + x + col] = clamp255(v);
        }
    }
}
fn vp9Quant(ctx: *Vp9Ctx, plane: usize, segment: usize) [2]i32 {
    var base: i32 = @intCast(ctx.hdr.base_q);
    if (ctx.hdr.seg_enabled and ctx.hdr.seg_feature_enabled[segment][0]) {
        if (ctx.hdr.seg_abs_or_delta) {
            base = ctx.hdr.seg_feature_data[segment][0];
        } else {
            base += ctx.hdr.seg_feature_data[segment][0];
        }
    }
    const dc_delta: i32 = if (plane == 0) ctx.hdr.y_dc_delta_q else ctx.hdr.uv_dc_delta_q;
    const ac_delta: i32 = if (plane == 0) 0 else ctx.hdr.uv_ac_delta_q;
    const dc_q = clampI(base + dc_delta, 0, 255);
    const ac_q = clampI(base + ac_delta, 0, 255);
    return .{ vp9_dc_qlookup[@intCast(dc_q)], vp9_ac_qlookup[@intCast(ac_q)] };
}
const vp9_inter_tree = [6]i32{ -2, 2, 0, 4, -1, -3 };
const vp9_joint_tree = [6]i32{ 0, 2, -1, 4, -2, -3 };
const vp9_fr_tree = [6]i32{ 0, 2, -1, 4, -2, -3 };
const vp9_interp_tree = [4]i32{ 0, 2, -1, -2 };
const vp9_mv_class_tree = [20]i32{ 0, 2, -1, 4, 6, 8, -2, -3, 10, 12, -4, -5, -6, 14, 16, 18, -7, -8, -9, -10 };
const Vp9Mi = struct {
    is_inter: bool = false,
    mode: u8 = 0,
    ref: [2]u8 = .{ 0, 0 },
    mv: [2][2]i32 = .{ .{ 0, 0 }, .{ 0, 0 } },
    sub_mv: [2][4][2]i32 = @splat(@splat(@splat(0))),
    interp: u8 = 0,
};
fn vp9MiAt(ctx: *Vp9Ctx, row: i32, col: i32) ?*Vp9Mi {
    if (row < 0 or col < 0) return null;
    if (row >= @as(i32, @intCast(ctx.mi_rows)) or col >= @as(i32, @intCast(ctx.mi_cols))) return null;
    if (col < @as(i32, @intCast(ctx.tile_mi_col)) or col >= @as(i32, @intCast(ctx.tile_mi_col_end))) return null;
    return &ctx.mi_info[@as(usize, @intCast(row)) * ctx.mi_cols + @as(usize, @intCast(col))];
}
fn vp9AboveMi(ctx: *Vp9Ctx, mi_row: usize, mi_col: usize) ?*Vp9Mi {
    if (mi_row == 0) return null;
    return vp9MiAt(ctx, @intCast(mi_row - 1), @intCast(mi_col));
}
fn vp9LeftMi(ctx: *Vp9Ctx, mi_row: usize, mi_col: usize) ?*Vp9Mi {
    if (mi_col <= ctx.tile_mi_col) return null;
    return vp9MiAt(ctx, @intCast(mi_row), @intCast(mi_col - 1));
}
const Vp9MvCand = struct {
    list: [2][2]i32 = .{ .{ 0, 0 }, .{ 0, 0 } },
    best: [2]i32 = .{ 0, 0 },
    count: usize = 0,
    mode_context: usize = 0,
};
fn vp9BlockSizeEnum(bw: usize, bh: usize, sub: usize) usize {
    if (sub == 3) return 0;
    if (sub == 2) return 1;
    if (sub == 1) return 2;
    const key = bw * 100 + bh;
    return switch (key) {
        808 => 3,
        816 => 4,
        1608 => 5,
        1616 => 6,
        1632 => 7,
        3216 => 8,
        3232 => 9,
        3264 => 10,
        6432 => 11,
        6464 => 12,
        else => 3,
    };
}
const vp9_mv_ref_blocks = [13][8][2]i32{
    .{ .{ -1, 0 }, .{ 0, -1 }, .{ -1, -1 }, .{ -2, 0 }, .{ 0, -2 }, .{ -2, -1 }, .{ -1, -2 }, .{ -2, -2 } },
    .{ .{ -1, 0 }, .{ 0, -1 }, .{ -1, -1 }, .{ -2, 0 }, .{ 0, -2 }, .{ -2, -1 }, .{ -1, -2 }, .{ -2, -2 } },
    .{ .{ -1, 0 }, .{ 0, -1 }, .{ -1, -1 }, .{ -2, 0 }, .{ 0, -2 }, .{ -2, -1 }, .{ -1, -2 }, .{ -2, -2 } },
    .{ .{ -1, 0 }, .{ 0, -1 }, .{ -1, -1 }, .{ -2, 0 }, .{ 0, -2 }, .{ -2, -1 }, .{ -1, -2 }, .{ -2, -2 } },
    .{ .{ 0, -1 }, .{ -1, 0 }, .{ 1, -1 }, .{ -1, -1 }, .{ 0, -2 }, .{ -2, 0 }, .{ -2, -1 }, .{ -1, -2 } },
    .{ .{ -1, 0 }, .{ 0, -1 }, .{ -1, 1 }, .{ -1, -1 }, .{ -2, 0 }, .{ 0, -2 }, .{ -1, -2 }, .{ -2, -1 } },
    .{ .{ -1, 0 }, .{ 0, -1 }, .{ -1, 1 }, .{ 1, -1 }, .{ -1, -1 }, .{ -3, 0 }, .{ 0, -3 }, .{ -3, -3 } },
    .{ .{ 0, -1 }, .{ -1, 0 }, .{ 2, -1 }, .{ -1, -1 }, .{ -1, 1 }, .{ 0, -3 }, .{ -3, 0 }, .{ -3, -3 } },
    .{ .{ -1, 0 }, .{ 0, -1 }, .{ -1, 2 }, .{ -1, -1 }, .{ 1, -1 }, .{ -3, 0 }, .{ 0, -3 }, .{ -3, -3 } },
    .{ .{ -1, 1 }, .{ 1, -1 }, .{ -1, 2 }, .{ 2, -1 }, .{ -1, -1 }, .{ -3, 0 }, .{ 0, -3 }, .{ -3, -3 } },
    .{ .{ 0, -1 }, .{ -1, 0 }, .{ 4, -1 }, .{ -1, 2 }, .{ -1, -1 }, .{ 0, -3 }, .{ -3, 0 }, .{ 2, -1 } },
    .{ .{ -1, 0 }, .{ 0, -1 }, .{ -1, 4 }, .{ 2, -1 }, .{ -1, -1 }, .{ -3, 0 }, .{ 0, -3 }, .{ -1, 2 } },
    .{ .{ -1, 3 }, .{ 3, -1 }, .{ -1, 4 }, .{ 4, -1 }, .{ -1, -1 }, .{ -1, 0 }, .{ 0, -1 }, .{ -1, 6 } },
};
fn vp9ClampMv(ctx: *Vp9Ctx, mi_row: usize, mi_col: usize, bw: usize, bh: usize, mv: *[2]i32, border: i32) void {
    const bw_mi: i32 = @intCast(@max(bw / 8, 1));
    const bh_mi: i32 = @intCast(@max(bh / 8, 1));
    const top: i32 = -@as(i32, @intCast(mi_row)) * 64 - border;
    const bottom: i32 = (@as(i32, @intCast(ctx.mi_rows)) - bh_mi - @as(i32, @intCast(mi_row))) * 64 + border;
    const left: i32 = -@as(i32, @intCast(mi_col)) * 64 - border;
    const right: i32 = (@as(i32, @intCast(ctx.mi_cols)) - bw_mi - @as(i32, @intCast(mi_col))) * 64 + border;
    mv[0] = clampI(mv[0], top, bottom);
    mv[1] = clampI(mv[1], left, right);
}
fn vp9AddMvCand(cand: *Vp9MvCand, mv_in: [2]i32) void {
    if (cand.count >= 2) return;
    if (cand.count > 0 and cand.list[0][0] == mv_in[0] and cand.list[0][1] == mv_in[1]) return;
    cand.list[cand.count] = mv_in;
    cand.count += 1;
}
fn vp9SameRefAdd(ctx: *Vp9Ctx, cand: *Vp9MvCand, nb: *Vp9Mi, ref_frame: u8) void {
    for (0..2) |j| {
        if (nb.ref[j] == ref_frame) {
            vp9AddMvCand(cand, nb.mv[j]);
            return;
        }
    }
    _ = ctx;
}
fn vp9DiffRefAdd(ctx: *Vp9Ctx, cand: *Vp9MvCand, nb: *Vp9Mi, ref_frame: u8) void {
    const mvs_same = nb.mv[0][0] == nb.mv[1][0] and nb.mv[0][1] == nb.mv[1][1];
    for (0..2) |j| {
        if (nb.ref[j] == 0 or nb.ref[j] == ref_frame) continue;
        if (j == 1 and mvs_same) continue;
        var mv = nb.mv[j];
        if (ctx.hdr.ref_sign_bias[nb.ref[j] - 1] != ctx.hdr.ref_sign_bias[ref_frame - 1]) {
            mv[0] = -mv[0];
            mv[1] = -mv[1];
        }
        vp9AddMvCand(cand, mv);
    }
}
fn vp9FindMvRefs(ctx: *Vp9Ctx, mi_row: usize, mi_col: usize, bw: usize, bh: usize, sub: usize, ref_frame: u8, block: i32, best: bool) Vp9MvCand {
    var cand = Vp9MvCand{};
    const search = vp9_mv_ref_blocks[vp9BlockSizeEnum(bw, bh, sub)];
    const mode_2_counter = [14]usize{ 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 0, 0, 3, 1 };
    const counter_to_context = [19]usize{ 2, 3, 4, 1, 3, 0, 0, 0, 0, 5, 5, 0, 5, 0, 0, 0, 0, 0, 6 };
    const idx_table = [4][2]usize{ .{ 1, 2 }, .{ 1, 3 }, .{ 3, 2 }, .{ 3, 3 } };
    var counter: usize = 0;
    var different_ref_found = false;
    for (0..2) |i| {
        const nb = vp9MiAt(ctx, @as(i32, @intCast(mi_row)) + search[i][0], @as(i32, @intCast(mi_col)) + search[i][1]) orelse continue;
        different_ref_found = true;
        counter += mode_2_counter[@min(@as(usize, nb.mode), 13)];
        for (0..2) |j| {
            if (nb.ref[j] == ref_frame) {
                const idx: usize = if (block >= 0) idx_table[@intCast(block)][@intFromBool(search[i][1] == 0)] else 3;
                vp9AddMvCand(&cand, nb.sub_mv[j][idx]);
                break;
            }
        }
    }
    for (2..8) |i| {
        const nb = vp9MiAt(ctx, @as(i32, @intCast(mi_row)) + search[i][0], @as(i32, @intCast(mi_col)) + search[i][1]) orelse continue;
        different_ref_found = true;
        vp9SameRefAdd(ctx, &cand, nb, ref_frame);
    }
    if (ctx.use_prev and ctx.dec.prev_mi != null) {
        const nb = &ctx.dec.prev_mi.?[mi_row * ctx.mi_cols + mi_col];
        vp9SameRefAdd(ctx, &cand, nb, ref_frame);
    }
    if (different_ref_found) {
        for (0..8) |i| {
            const nb = vp9MiAt(ctx, @as(i32, @intCast(mi_row)) + search[i][0], @as(i32, @intCast(mi_col)) + search[i][1]) orelse continue;
            vp9DiffRefAdd(ctx, &cand, nb, ref_frame);
        }
    }
    if (ctx.use_prev and ctx.dec.prev_mi != null) {
        const nb = &ctx.dec.prev_mi.?[mi_row * ctx.mi_cols + mi_col];
        vp9DiffRefAdd(ctx, &cand, nb, ref_frame);
    }
    cand.mode_context = counter_to_context[@min(counter, 18)];
    for (0..2) |i| vp9ClampMv(ctx, mi_row, mi_col, bw, bh, &cand.list[i], 128);
    cand.best = cand.list[0];
    if (best) {
        const nmod: usize = 2;
        for (0..nmod) |i| {
            var mv = cand.list[i];
            const use_hp = (@abs(mv[0]) >> 3) < 8 and (@abs(mv[1]) >> 3) < 8;
            if (!ctx.hdr.allow_high_precision_mv or !use_hp) {
                if ((mv[0] & 1) != 0) mv[0] += if (mv[0] > 0) -1 else 1;
                if ((mv[1] & 1) != 0) mv[1] += if (mv[1] > 0) -1 else 1;
            }
            vp9ClampMv(ctx, mi_row, mi_col, bw, bh, &mv, 1248);
            cand.list[i] = mv;
            if (i == 0) cand.best = mv;
        }
    }
    return cand;
}
fn vp9AppendSub8x8(ctx: *Vp9Ctx, mi_row: usize, mi_col: usize, bw: usize, bh: usize, sub: usize, ref_frame: u8, block: usize, block_mvs: *const [4][2]i32) [2][2]i32 {
    const cand = vp9FindMvRefs(ctx, mi_row, mi_col, bw, bh, sub, ref_frame, @intCast(block), false);
    var out: [2][2]i32 = .{ .{ 0, 0 }, .{ 0, 0 } };
    var dst: usize = 0;
    if (block == 0) {
        out[0] = cand.list[0];
        out[1] = cand.list[1];
        return out;
    } else if (block <= 2) {
        out[dst] = block_mvs[0];
        dst += 1;
    } else {
        out[dst] = block_mvs[2];
        dst += 1;
        var idx: i32 = 1;
        while (idx >= 0 and dst < 2) : (idx -= 1) {
            const m = block_mvs[@intCast(idx)];
            if (m[0] != out[0][0] or m[1] != out[0][1]) {
                out[dst] = m;
                dst += 1;
            }
        }
    }
    for (0..2) |n| {
        if (dst >= 2) break;
        if (cand.list[n][0] != out[0][0] or cand.list[n][1] != out[0][1]) {
            out[dst] = cand.list[n];
            dst += 1;
        }
    }
    if (dst < 2) out[dst] = .{ 0, 0 };
    return out;
}
fn vp9ReadMvComponent(ctx: *Vp9Ctx, bd: *BoolDec, comp: usize, use_hp: bool) i32 {
    const probs = &ctx.dec.probs;
    const sign = vp9CountRead(bd, probs.mv_sign_probs[comp], &ctx.counts.mv_sign[comp]);
    const mv_class = vp9CountTree(bd, &vp9_mv_class_tree, &probs.mv_class_probs[comp], &ctx.counts.mv_class[comp]);
    var mag: i32 = 0;
    if (mv_class == 0) {
        const class0_bit: i32 = @intCast(vp9CountRead(bd, probs.mv_class0_bit_probs[comp], &ctx.counts.mv_class0_bit[comp]));
        const fr: i32 = @intCast(vp9CountTree(bd, &vp9_fr_tree, &probs.mv_class0_fr_probs[comp][@intCast(class0_bit)], &ctx.counts.mv_class0_fr[comp][@intCast(class0_bit)]));
        const hp: i32 = if (use_hp) @intCast(vp9CountRead(bd, probs.mv_class0_hp_probs[comp], &ctx.counts.mv_class0_hp[comp])) else blk: { ctx.counts.mv_class0_hp[comp][1] += 1; break :blk 1; };
        mag = ((class0_bit << 3) | (fr << 1) | hp) + 1;
    } else {
        var d: i32 = 0;
        for (0..mv_class) |i| {
            d |= @as(i32, @intCast(vp9CountRead(bd, probs.mv_bits_probs[comp][i], &ctx.counts.mv_bits[comp][i]))) << @intCast(i);
        }
        const fr: i32 = @intCast(vp9CountTree(bd, &vp9_fr_tree, &probs.mv_fr_probs[comp], &ctx.counts.mv_fr[comp]));
        const hp: i32 = if (use_hp) @intCast(vp9CountRead(bd, probs.mv_hp_probs[comp], &ctx.counts.mv_hp[comp])) else blk: { ctx.counts.mv_hp[comp][1] += 1; break :blk 1; };
        mag = (@as(i32, 2) << @intCast(mv_class + 2)) + ((d << 3) | (fr << 1) | hp) + 1;
    }
    return if (sign == 1) -mag else mag;
}
fn vp9ReadMvDiff(ctx: *Vp9Ctx, bd: *BoolDec, best_mv: [2]i32) [2]i32 {
    const use_hp = ctx.hdr.allow_high_precision_mv and (@abs(best_mv[0]) >> 3) < 8 and (@abs(best_mv[1]) >> 3) < 8;
    const joint = vp9CountTree(bd, &vp9_joint_tree, &ctx.dec.probs.mv_joint_probs, &ctx.counts.mv_joint);
    var diff = [2]i32{ 0, 0 };
    if (joint == 2 or joint == 3) diff[0] = vp9ReadMvComponent(ctx, bd, 0, use_hp);
    if (joint == 1 or joint == 3) diff[1] = vp9ReadMvComponent(ctx, bd, 1, use_hp);
    return diff;
}
fn vp9CompFixedVar(ctx: *Vp9Ctx, fixed: *u8, vars: *[2]u8) void {
    for (0..3) |i| {
        var differs = true;
        for (0..3) |j| {
            if (i != j and ctx.hdr.ref_sign_bias[i] == ctx.hdr.ref_sign_bias[j]) differs = false;
        }
        if (differs) {
            fixed.* = @intCast(i + 1);
            var vi: usize = 0;
            for (0..3) |j| {
                if (j != i) {
                    vars[vi] = @intCast(j + 1);
                    vi += 1;
                }
            }
            return;
        }
    }
    fixed.* = 1;
    vars.* = .{ 2, 3 };
}
fn vp9ReadRefFrames(ctx: *Vp9Ctx, bd: *BoolDec, mi_row: usize, mi_col: usize, ref: *[2]u8) void {
    const above = vp9AboveMi(ctx, mi_row, mi_col);
    const left = vp9LeftMi(ctx, mi_row, mi_col);
    const avail_u = above != null;
    const avail_l = left != null;
    const a_ref: [2]u8 = if (above) |a| a.ref else .{ 0, 0 };
    const l_ref: [2]u8 = if (left) |a| a.ref else .{ 0, 0 };
    const above_intra = a_ref[0] == 0;
    const left_intra = l_ref[0] == 0;
    const above_single = a_ref[1] == 0;
    const left_single = l_ref[1] == 0;
    var fixed: u8 = 1;
    var vars = [2]u8{ 2, 3 };
    vp9CompFixedVar(ctx, &fixed, &vars);
    var compound = false;
    if (ctx.dec.reference_mode == 1) {
        compound = true;
    } else if (ctx.dec.reference_mode == 2) {
        var cctx: usize = 0;
        if (avail_u and avail_l) {
            if (above_single and left_single) {
                cctx = @intFromBool((a_ref[0] == fixed) != (l_ref[0] == fixed));
            } else if (above_single) {
                cctx = 2 + @as(usize, @intFromBool(a_ref[0] == fixed or above_intra));
            } else if (left_single) {
                cctx = 2 + @as(usize, @intFromBool(l_ref[0] == fixed or left_intra));
            } else cctx = 4;
        } else if (avail_u) {
            cctx = if (above_single) @intFromBool(a_ref[0] == fixed) else 3;
        } else if (avail_l) {
            cctx = if (left_single) @intFromBool(l_ref[0] == fixed) else 3;
        } else cctx = 1;
        compound = vp9CountRead(bd, ctx.dec.probs.comp_mode_probs[cctx], &ctx.counts.comp_mode[cctx]) == 1;
    }
    if (compound) {
        const fix_idx: usize = ctx.hdr.ref_sign_bias[fixed - 1];
        const var_idx: usize = 1 - fix_idx;
        var cctx: usize = 0;
        if (avail_u and avail_l) {
            if (above_intra and left_intra) {
                cctx = 2;
            } else if (left_intra) {
                if (above_single) cctx = 1 + 2 * @as(usize, @intFromBool(a_ref[0] != vars[1])) else cctx = 1 + 2 * @as(usize, @intFromBool(a_ref[var_idx] != vars[1]));
            } else if (above_intra) {
                if (left_single) cctx = 1 + 2 * @as(usize, @intFromBool(l_ref[0] != vars[1])) else cctx = 1 + 2 * @as(usize, @intFromBool(l_ref[var_idx] != vars[1]));
            } else {
                const vrfa: u8 = if (above_single) a_ref[0] else a_ref[var_idx];
                const vrfl: u8 = if (left_single) l_ref[0] else l_ref[var_idx];
                if (vrfa == vrfl and vars[1] == vrfa) {
                    cctx = 0;
                } else if (left_single and above_single) {
                    if ((vrfa == fixed and vrfl == vars[0]) or (vrfl == fixed and vrfa == vars[0])) cctx = 4 else if (vrfa == vrfl) cctx = 3 else cctx = 1;
                } else if (left_single or above_single) {
                    const vrfc: u8 = if (left_single) vrfa else vrfl;
                    const rfs: u8 = if (above_single) vrfa else vrfl;
                    if (vrfc == vars[1] and rfs != vars[1]) cctx = 1 else if (rfs == vars[1] and vrfc != vars[1]) cctx = 2 else cctx = 4;
                } else if (vrfa == vrfl) {
                    cctx = 4;
                } else cctx = 2;
            }
        } else if (avail_u) {
            if (above_intra) cctx = 2 else if (above_single) cctx = 3 * @as(usize, @intFromBool(a_ref[0] != vars[1])) else cctx = 4 * @as(usize, @intFromBool(a_ref[var_idx] != vars[1]));
        } else if (avail_l) {
            if (left_intra) cctx = 2 else if (left_single) cctx = 3 * @as(usize, @intFromBool(l_ref[0] != vars[1])) else cctx = 4 * @as(usize, @intFromBool(l_ref[var_idx] != vars[1]));
        } else cctx = 2;
        const sel = vp9CountRead(bd, ctx.dec.probs.comp_ref_probs[cctx], &ctx.counts.comp_ref[cctx]);
        ref[fix_idx] = fixed;
        ref[var_idx] = vars[sel];
    } else {
        var ctx1: usize = 2;
        if (avail_u and avail_l) {
            if (above_intra and left_intra) {
                ctx1 = 2;
            } else if (left_intra) {
                if (above_single) ctx1 = 4 * @as(usize, @intFromBool(a_ref[0] == 1)) else ctx1 = 1 + @as(usize, @intFromBool(a_ref[0] == 1 or a_ref[1] == 1));
            } else if (above_intra) {
                if (left_single) ctx1 = 4 * @as(usize, @intFromBool(l_ref[0] == 1)) else ctx1 = 1 + @as(usize, @intFromBool(l_ref[0] == 1 or l_ref[1] == 1));
            } else if (above_single and left_single) {
                ctx1 = 2 * @as(usize, @intFromBool(a_ref[0] == 1)) + 2 * @as(usize, @intFromBool(l_ref[0] == 1));
            } else if (!above_single and !left_single) {
                ctx1 = 1 + @as(usize, @intFromBool(a_ref[0] == 1 or a_ref[1] == 1 or l_ref[0] == 1 or l_ref[1] == 1));
            } else {
                const rfs: u8 = if (above_single) a_ref[0] else l_ref[0];
                const crf1: u8 = if (above_single) l_ref[0] else a_ref[0];
                const crf2: u8 = if (above_single) l_ref[1] else a_ref[1];
                if (rfs == 1) ctx1 = 3 + @as(usize, @intFromBool(crf1 == 1 or crf2 == 1)) else ctx1 = @intFromBool(crf1 == 1 or crf2 == 1);
            }
        } else if (avail_u) {
            if (above_intra) ctx1 = 2 else if (above_single) ctx1 = 4 * @as(usize, @intFromBool(a_ref[0] == 1)) else ctx1 = 1 + @as(usize, @intFromBool(a_ref[0] == 1 or a_ref[1] == 1));
        } else if (avail_l) {
            if (left_intra) ctx1 = 2 else if (left_single) ctx1 = 4 * @as(usize, @intFromBool(l_ref[0] == 1)) else ctx1 = 1 + @as(usize, @intFromBool(l_ref[0] == 1 or l_ref[1] == 1));
        } else ctx1 = 2;
        if (vp9CountRead(bd, ctx.dec.probs.single_ref_probs[ctx1][0], &ctx.counts.single_ref[ctx1][0]) == 0) {
            ref[0] = 1;
        } else {
            var ctx2: usize = 2;
            if (avail_u and avail_l) {
                if (above_intra and left_intra) {
                    ctx2 = 2;
                } else if (left_intra) {
                    if (above_single) {
                        ctx2 = if (a_ref[0] == 1) 3 else 4 * @as(usize, @intFromBool(a_ref[0] == 2));
                    } else ctx2 = 1 + 2 * @as(usize, @intFromBool(a_ref[0] == 2 or a_ref[1] == 2));
                } else if (above_intra) {
                    if (left_single) {
                        ctx2 = if (l_ref[0] == 1) 3 else 4 * @as(usize, @intFromBool(l_ref[0] == 2));
                    } else ctx2 = 1 + 2 * @as(usize, @intFromBool(l_ref[0] == 2 or l_ref[1] == 2));
                } else if (above_single and left_single) {
                    if (a_ref[0] == 1 and l_ref[0] == 1) ctx2 = 3 else if (a_ref[0] == 1) ctx2 = 4 * @as(usize, @intFromBool(l_ref[0] == 2)) else if (l_ref[0] == 1) ctx2 = 4 * @as(usize, @intFromBool(a_ref[0] == 2)) else ctx2 = 2 * @as(usize, @intFromBool(a_ref[0] == 2)) + 2 * @as(usize, @intFromBool(l_ref[0] == 2));
                } else if (!above_single and !left_single) {
                    if (a_ref[0] == l_ref[0] and a_ref[1] == l_ref[1]) ctx2 = 3 * @as(usize, @intFromBool(a_ref[0] == 2 or a_ref[1] == 2)) else ctx2 = 2;
                } else {
                    const rfs: u8 = if (above_single) a_ref[0] else l_ref[0];
                    const crf1: u8 = if (above_single) l_ref[0] else a_ref[0];
                    const crf2: u8 = if (above_single) l_ref[1] else a_ref[1];
                    if (rfs == 2) ctx2 = 3 + @as(usize, @intFromBool(crf1 == 2 or crf2 == 2)) else if (rfs == 3) ctx2 = @intFromBool(crf1 == 2 or crf2 == 2) else ctx2 = 1 + 2 * @as(usize, @intFromBool(crf1 == 2 or crf2 == 2));
                }
            } else if (avail_u) {
                if (above_intra or (a_ref[0] == 1 and above_single)) ctx2 = 2 else if (above_single) ctx2 = 4 * @as(usize, @intFromBool(a_ref[0] == 2)) else ctx2 = 3 * @as(usize, @intFromBool(a_ref[0] == 2 or a_ref[1] == 2));
            } else if (avail_l) {
                if (left_intra or (l_ref[0] == 1 and left_single)) ctx2 = 2 else if (left_single) ctx2 = 4 * @as(usize, @intFromBool(l_ref[0] == 2)) else ctx2 = 3 * @as(usize, @intFromBool(l_ref[0] == 2 or l_ref[1] == 2));
            } else ctx2 = 2;
            ref[0] = if (vp9CountRead(bd, ctx.dec.probs.single_ref_probs[ctx2][1], &ctx.counts.single_ref[ctx2][1]) == 1) 3 else 2;
        }
        ref[1] = 0;
    }
}
fn vp9ReadInterpFilter(ctx: *Vp9Ctx, bd: *BoolDec, mi_row: usize, mi_col: usize) u8 {
    if (ctx.hdr.interp_filter != 4) return @intCast(ctx.hdr.interp_filter);
    const above = vp9AboveMi(ctx, mi_row, mi_col);
    const left = vp9LeftMi(ctx, mi_row, mi_col);
    const above_interp: usize = if (above != null and above.?.ref[0] > 0) above.?.interp else 3;
    const left_interp: usize = if (left != null and left.?.ref[0] > 0) left.?.interp else 3;
    var cctx: usize = 3;
    if (left_interp == above_interp) cctx = left_interp else if (left_interp == 3) cctx = above_interp else if (above_interp == 3) cctx = left_interp else cctx = 3;
    const iv: u8 = @intCast(vp9CountTree(bd, &vp9_interp_tree, &ctx.dec.probs.interp_filter_probs[cctx], &ctx.counts.interp[cctx]));
    return iv;
}
const vp9_subpel = [4][16][8]i32{
    .{
        .{ 0, 0, 0, 128, 0, 0, 0, 0 },
        .{ 0, 1, -5, 126, 8, -3, 1, 0 },
        .{ -1, 3, -10, 122, 18, -6, 2, 0 },
        .{ -1, 4, -13, 118, 27, -9, 3, -1 },
        .{ -1, 4, -16, 112, 37, -11, 4, -1 },
        .{ -1, 5, -18, 105, 48, -14, 4, -1 },
        .{ -1, 5, -19, 97, 58, -16, 5, -1 },
        .{ -1, 6, -19, 88, 68, -18, 5, -1 },
        .{ -1, 6, -19, 78, 78, -19, 6, -1 },
        .{ -1, 5, -18, 68, 88, -19, 6, -1 },
        .{ -1, 5, -16, 58, 97, -19, 5, -1 },
        .{ -1, 4, -14, 48, 105, -18, 5, -1 },
        .{ -1, 4, -11, 37, 112, -16, 4, -1 },
        .{ -1, 3, -9, 27, 118, -13, 4, -1 },
        .{ 0, 2, -6, 18, 122, -10, 3, -1 },
        .{ 0, 1, -3, 8, 126, -5, 1, 0 },
    },
    .{
        .{ 0, 0, 0, 128, 0, 0, 0, 0 },
        .{ -3, -1, 32, 64, 38, 1, -3, 0 },
        .{ -2, -2, 29, 63, 41, 2, -3, 0 },
        .{ -2, -2, 26, 63, 43, 4, -4, 0 },
        .{ -2, -3, 24, 62, 46, 5, -4, 0 },
        .{ -2, -3, 21, 60, 49, 7, -4, 0 },
        .{ -1, -4, 18, 59, 51, 9, -4, 0 },
        .{ -1, -4, 16, 57, 53, 12, -4, -1 },
        .{ -1, -4, 14, 55, 55, 14, -4, -1 },
        .{ -1, -4, 12, 53, 57, 16, -4, -1 },
        .{ 0, -4, 9, 51, 59, 18, -4, -1 },
        .{ 0, -4, 7, 49, 60, 21, -3, -2 },
        .{ 0, -4, 5, 46, 62, 24, -3, -2 },
        .{ 0, -4, 4, 43, 63, 26, -2, -2 },
        .{ 0, -3, 2, 41, 63, 29, -2, -2 },
        .{ 0, -3, 1, 38, 64, 32, -1, -3 },
    },
    .{
        .{ 0, 0, 0, 128, 0, 0, 0, 0 },
        .{ -1, 3, -7, 127, 8, -3, 1, 0 },
        .{ -2, 5, -13, 125, 17, -6, 3, -1 },
        .{ -3, 7, -17, 121, 27, -10, 5, -2 },
        .{ -4, 9, -20, 115, 37, -13, 6, -2 },
        .{ -4, 10, -23, 108, 48, -16, 8, -3 },
        .{ -4, 10, -24, 100, 59, -19, 9, -3 },
        .{ -4, 11, -24, 90, 70, -21, 10, -4 },
        .{ -4, 11, -23, 80, 80, -23, 11, -4 },
        .{ -4, 10, -21, 70, 90, -24, 11, -4 },
        .{ -3, 9, -19, 59, 100, -24, 10, -4 },
        .{ -3, 8, -16, 48, 108, -23, 10, -4 },
        .{ -2, 6, -13, 37, 115, -20, 9, -4 },
        .{ -2, 5, -10, 27, 121, -17, 7, -3 },
        .{ -1, 3, -6, 17, 125, -13, 5, -2 },
        .{ 0, 1, -3, 8, 127, -7, 3, -1 },
    },
    .{
        .{ 0, 0, 0, 128, 0, 0, 0, 0 },
        .{ 0, 0, 0, 120, 8, 0, 0, 0 },
        .{ 0, 0, 0, 112, 16, 0, 0, 0 },
        .{ 0, 0, 0, 104, 24, 0, 0, 0 },
        .{ 0, 0, 0, 96, 32, 0, 0, 0 },
        .{ 0, 0, 0, 88, 40, 0, 0, 0 },
        .{ 0, 0, 0, 80, 48, 0, 0, 0 },
        .{ 0, 0, 0, 72, 56, 0, 0, 0 },
        .{ 0, 0, 0, 64, 64, 0, 0, 0 },
        .{ 0, 0, 0, 56, 72, 0, 0, 0 },
        .{ 0, 0, 0, 48, 80, 0, 0, 0 },
        .{ 0, 0, 0, 40, 88, 0, 0, 0 },
        .{ 0, 0, 0, 32, 96, 0, 0, 0 },
        .{ 0, 0, 0, 24, 104, 0, 0, 0 },
        .{ 0, 0, 0, 16, 112, 0, 0, 0 },
        .{ 0, 0, 0, 8, 120, 0, 0, 0 },
    },
};
fn vp9McPlane(dst: [*]u8, dst_stride: usize, dx: usize, dy: usize, ox: usize, oy: usize, w: usize, h: usize, src: [*]const u8, src_stride: usize, src_w: usize, src_h: usize, cur_w: usize, cur_h: usize, mv: [2]i32, filter: u8) void {
    const scale_x: i64 = if (cur_w == src_w) 16384 else @divTrunc(@as(i64, @intCast(src_w)) << 14, @as(i64, @intCast(cur_w)));
    const scale_y: i64 = if (cur_h == src_h) 16384 else @divTrunc(@as(i64, @intCast(src_h)) << 14, @as(i64, @intCast(cur_h)));
    var pos_x: [64]i32 = undefined;
    var pos_y: [64]i32 = undefined;
    for (0..w) |i| {
        const base: i64 = (@as(i64, @intCast(ox + i)) << 4) + @as(i64, mv[1]);
        pos_x[i] = @intCast(@divTrunc(base * scale_x, 16384));
    }
    for (0..h) |j| {
        const base: i64 = (@as(i64, @intCast(oy + j)) << 4) + @as(i64, mv[0]);
        pos_y[j] = @intCast(@divTrunc(base * scale_y, 16384));
    }
    const step_x: i32 = if (w > 1) pos_x[1] - pos_x[0] else 16;
    const step_y: i32 = if (h > 1) pos_y[1] - pos_y[0] else 16;
    const filt: usize = @min(@as(usize, filter), 3);
    var min_iy: i32 = pos_y[0] >> 4;
    var max_iy: i32 = pos_y[h - 1] >> 4;
    if (max_iy < min_iy) { const t = min_iy; min_iy = max_iy; max_iy = t; }
    const rows_needed: usize = @intCast(max_iy - min_iy + 8);
    var inter: [72 * 64]u8 = undefined;
    for (0..rows_needed) |r| {
        const sy: i32 = min_iy - 3 + @as(i32, @intCast(r));
        const csy: usize = @intCast(clampI(sy, 0, @as(i32, @intCast(src_h)) - 1));
        for (0..w) |i| {
            const ix: i32 = pos_x[i] >> 4;
            const phase: usize = @intCast(pos_x[i] & 15);
            if (phase == 0 and step_x == 16) {
                const csx: usize = @intCast(clampI(ix, 0, @as(i32, @intCast(src_w)) - 1));
                inter[r * 64 + i] = src[csy * src_stride + csx];
            } else {
                var sum: i32 = 64;
                for (0..8) |k| {
                    const csx: usize = @intCast(clampI(ix - 3 + @as(i32, @intCast(k)), 0, @as(i32, @intCast(src_w)) - 1));
                    sum += vp9_subpel[filt][phase][k] * @as(i32, src[csy * src_stride + csx]);
                }
                inter[r * 64 + i] = clamp255(sum >> 7);
            }
        }
    }
    for (0..h) |j| {
        const iy: i32 = pos_y[j] >> 4;
        const phase: usize = @intCast(pos_y[j] & 15);
        for (0..w) |i| {
            var v: u8 = 0;
            if (phase == 0 and step_y == 16) {
                v = inter[@as(usize, @intCast(iy - min_iy + 3)) * 64 + i];
            } else {
                var sum: i32 = 64;
                for (0..8) |k| {
                    const r: usize = @intCast(iy - 3 + @as(i32, @intCast(k)) - min_iy + 3);
                    sum += vp9_subpel[filt][phase][k] * @as(i32, inter[r * 64 + i]);
                }
                v = clamp255(sum >> 7);
            }
            dst[(dy + j) * dst_stride + dx + i] = v;
        }
    }
}
fn vp9ClampMv16(ctx: *Vp9Ctx, mi_row: usize, mi_col: usize, bw: usize, bh: usize, plane: usize, mv16: [2]i32) [2]i32 {
    const sx: u5 = if (plane == 0) 0 else 1;
    const sy: u5 = if (plane == 0) 0 else 1;
    const bw_mi: i32 = @intCast(@max(bw / 8, 1));
    const bh_mi: i32 = @intCast(@max(bh / 8, 1));
    const mb_top: i32 = (-@as(i32, @intCast(mi_row)) * 128) >> sy;
    const mb_bottom: i32 = ((@as(i32, @intCast(ctx.mi_rows)) - bh_mi - @as(i32, @intCast(mi_row))) * 128) >> sy;
    const mb_left: i32 = (-@as(i32, @intCast(mi_col)) * 128) >> sx;
    const mb_right: i32 = ((@as(i32, @intCast(ctx.mi_cols)) - bw_mi - @as(i32, @intCast(mi_col))) * 128) >> sx;
    const spel_left: i32 = (4 + ((bw_mi * 8) >> sx)) << 4;
    const spel_top: i32 = (4 + ((bh_mi * 8) >> sy)) << 4;
    return .{
        clampI(mv16[0], mb_top - spel_top, mb_bottom + spel_top - 16),
        clampI(mv16[1], mb_left - spel_left, mb_right + spel_left - 16),
    };
}
fn vp9ReadTxSize(ctx: *Vp9Ctx, bd: *BoolDec, mi_row: usize, mi_col: usize, max_tx: usize) usize {
    if (ctx.tx_mode != 4 or max_tx == 0) return max_tx;
    var above_tx: usize = max_tx;
    var left_tx: usize = max_tx;
    const avail_u = mi_row > 0;
    const avail_l = mi_col > ctx.tile_mi_col;
    if (avail_u and ctx.skip_mi[(mi_row - 1) * ctx.mi_cols + mi_col] == 0) above_tx = ctx.tx_mi[(mi_row - 1) * ctx.mi_cols + mi_col];
    if (avail_l and ctx.skip_mi[mi_row * ctx.mi_cols + mi_col - 1] == 0) left_tx = ctx.tx_mi[mi_row * ctx.mi_cols + mi_col - 1];
    if (!avail_l) left_tx = above_tx;
    if (!avail_u) above_tx = left_tx;
    const tctx: usize = @intFromBool(above_tx + left_tx > max_tx);
    var tx: usize = 0;
    for (0..max_tx) |i| {
        const bit = vp9CountRead(bd, ctx.dec.probs.tx_probs[max_tx - 1][tctx][i], &ctx.counts.tx[max_tx - 1][tctx][i]);
        if (bit == 0) break;
        tx = i + 1;
    }
    return tx;
}
fn vp9Leaf(ctx: *Vp9Ctx, bd: *BoolDec, mi_row: usize, mi_col: usize, bw: usize, bh: usize, sub: usize) void {
    if (ctx.err != 0) return;
    if (mi_row >= ctx.mi_rows or mi_col >= ctx.mi_cols) return;
    const intra_frame = ctx.hdr.keyframe or ctx.hdr.intra_only;
    const bw_mi0 = @max(bw / 8, 1);
    const bh_mi0 = @max(bh / 8, 1);
    var segment: usize = 0;
    var seg_predicted = false;
    if (ctx.hdr.seg_enabled) {
        var predicted: usize = 7;
        if (ctx.dec.prev_seg != null and ctx.dec.prev_seg_cols == ctx.mi_cols and ctx.dec.prev_seg_rows == ctx.mi_rows) {
            const xmis = @min(ctx.mi_cols - mi_col, bw_mi0);
            const ymis = @min(ctx.mi_rows - mi_row, bh_mi0);
            for (0..ymis) |yy| for (0..xmis) |xx| {
                predicted = @min(predicted, ctx.dec.prev_seg.?[(mi_row + yy) * ctx.mi_cols + mi_col + xx]);
            };
        } else predicted = 0;
        if (ctx.hdr.seg_update_map) {
            if (ctx.hdr.seg_temporal_update) {
                const sctx: usize = ctx.left_seg_pred[mi_row] + ctx.above_seg_pred[mi_col];
                seg_predicted = bd.read(ctx.hdr.seg_pred_probs[sctx]) == 1;
                if (seg_predicted) {
                    segment = predicted;
                } else {
                    segment = bd.tree(&vp9_segment_tree, &ctx.hdr.seg_probs, 0);
                }
                for (0..bw_mi0) |i| {
                    if (mi_col + i < ctx.mi_cols) ctx.above_seg_pred[mi_col + i] = @intFromBool(seg_predicted);
                }
                for (0..bh_mi0) |i| {
                    if (mi_row + i < ctx.mi_rows) ctx.left_seg_pred[mi_row + i] = @intFromBool(seg_predicted);
                }
            } else {
                segment = bd.tree(&vp9_segment_tree, &ctx.hdr.seg_probs, 0);
            }
        } else {
            segment = predicted;
        }
    }
    const seg_skip_feature = ctx.hdr.seg_enabled and ctx.hdr.seg_feature_enabled[segment][3];
    const seg_ref_feature = ctx.hdr.seg_enabled and ctx.hdr.seg_feature_enabled[segment][2];
    const above_skip: usize = if (mi_row > 0) ctx.skip_mi[(mi_row - 1) * ctx.mi_cols + mi_col] else 0;
    const left_skip: usize = if (mi_col > ctx.tile_mi_col) ctx.skip_mi[mi_row * ctx.mi_cols + mi_col - 1] else 0;
    var skip = false;
    if (seg_skip_feature) {
        skip = true;
    } else {
        skip = vp9CountRead(bd, ctx.dec.probs.skip_probs[above_skip + left_skip], &ctx.counts.skip[above_skip + left_skip]) == 1;
    }
    const min_dim = @min(bw, bh);
    var max_tx: usize = if (sub != 0) 0 else if (min_dim >= 32) 3 else if (min_dim >= 16) 2 else if (min_dim >= 8) 1 else 0;
    if (ctx.tx_mode < 4 and max_tx > ctx.tx_mode) max_tx = ctx.tx_mode;
    var tx: usize = max_tx;
    const x4 = mi_col * 2;
    const y4 = mi_row * 2;
    var y_mode: u8 = 0;
    var uv_mode: u8 = 0;
    var mi = Vp9Mi{};
    var sub_mv: [4][2][2]i32 = @splat(@splat(@splat(0)));
    var block_mvs: [2][4][2]i32 = @splat(@splat(@splat(0)));
    var sub_mode: [4]u8 = @splat(0);
    const n_sub: usize = if (sub == 0) 1 else if (sub == 3) 4 else 2;
    var is_inter = false;
    if (intra_frame) {
        if (sub == 0 and min_dim >= 8) tx = vp9ReadTxSize(ctx, bd, mi_row, mi_col, max_tx);
    } else {
        if (seg_ref_feature) {
            mi.ref[0] = @intCast(clampI(ctx.hdr.seg_feature_data[segment][2], 0, 3));
            mi.ref[1] = 0;
            is_inter = mi.ref[0] != 0;
        } else {
            const above = vp9AboveMi(ctx, mi_row, mi_col);
            const left = vp9LeftMi(ctx, mi_row, mi_col);
            var ictx: usize = 0;
            if (above != null and left != null) {
                const ai = !above.?.is_inter;
                const li = !left.?.is_inter;
                ictx = if (ai and li) 3 else @intFromBool(ai or li);
            } else if (above != null or left != null) {
                const edge = if (above != null) above.? else left.?;
                ictx = 2 * @as(usize, @intFromBool(!edge.is_inter));
            }
            is_inter = vp9CountRead(bd, ctx.dec.probs.is_inter_probs[ictx], &ctx.counts.is_inter[ictx]) == 1;
        }
        if ((!skip or !is_inter) and sub == 0 and min_dim >= 8) tx = vp9ReadTxSize(ctx, bd, mi_row, mi_col, max_tx);
    }
    mi.is_inter = is_inter;
    if (is_inter) {
        if (!seg_ref_feature) vp9ReadRefFrames(ctx, bd, mi_row, mi_col, &mi.ref);
        const cand0 = vp9FindMvRefs(ctx, mi_row, mi_col, bw, bh, sub, mi.ref[0], -1, true);
        const cand1 = if (mi.ref[1] != 0) vp9FindMvRefs(ctx, mi_row, mi_col, bw, bh, sub, mi.ref[1], -1, true) else Vp9MvCand{};
        const cands = [2]Vp9MvCand{ cand0, cand1 };
        if (sub == 0) {
            var mode: u8 = 12;
            if (!seg_skip_feature) {
                const mode_idx = vp9CountTree(bd, &vp9_inter_tree, &ctx.dec.probs.inter_mode_probs[cand0.mode_context], &ctx.counts.inter_mode[cand0.mode_context]);
                mode = @intCast(10 + mode_idx);
            }
            mi.interp = vp9ReadInterpFilter(ctx, bd, mi_row, mi_col);
            sub_mode[0] = mode;
            for (0..2) |ri| {
                if (ri == 1 and mi.ref[1] == 0) break;
                var mv: [2]i32 = .{ 0, 0 };
                if (mode == 10) {
                    mv = cands[ri].list[0];
                } else if (mode == 11) {
                    mv = cands[ri].list[1];
                } else if (mode == 13) {
                    const diff = vp9ReadMvDiff(ctx, bd, cands[ri].best);
                    mv = .{ cands[ri].best[0] + diff[0], cands[ri].best[1] + diff[1] };
                }
                sub_mv[0][ri] = mv;
                for (0..4) |b| block_mvs[ri][b] = mv;
            }
        } else {
            mi.interp = vp9ReadInterpFilter(ctx, bd, mi_row, mi_col);
            for (0..n_sub) |si| {
                const sub_mctx = cand0.mode_context;
                const mode_idx = vp9CountTree(bd, &vp9_inter_tree, &ctx.dec.probs.inter_mode_probs[sub_mctx], &ctx.counts.inter_mode[sub_mctx]);
                const mode: u8 = @intCast(10 + mode_idx);
                sub_mode[si] = mode;
                const block_param: usize = if (sub == 1) si * 2 else si;
                for (0..2) |ri| {
                    if (ri == 1 and mi.ref[1] == 0) break;
                    var mv: [2]i32 = .{ 0, 0 };
                    if (mode == 10 or mode == 11) {
                        const list = vp9AppendSub8x8(ctx, mi_row, mi_col, bw, bh, sub, mi.ref[ri], block_param, &block_mvs[ri]);
                        mv = list[mode - 10];
                    } else if (mode == 13) {
                        const best_mv = cands[ri].best;
                        const diff = vp9ReadMvDiff(ctx, bd, best_mv);
                        mv = .{ best_mv[0] + diff[0], best_mv[1] + diff[1] };
                    }
                    sub_mv[si][ri] = mv;
                    if (sub == 1) {
                        block_mvs[ri][si * 2] = mv;
                        block_mvs[ri][si * 2 + 1] = mv;
                    } else if (sub == 2) {
                        block_mvs[ri][si] = mv;
                        block_mvs[ri][si + 2] = mv;
                    } else {
                        block_mvs[ri][si] = mv;
                    }
                }
            }
        }
        mi.mode = sub_mode[n_sub - 1];
        mi.mv[0] = sub_mv[n_sub - 1][0];
        mi.mv[1] = sub_mv[n_sub - 1][1];
        mi.sub_mv = block_mvs;
        for (0..bh / 4) |r| for (0..bw / 4) |col| {
            ctx.mode4[(y4 + r) * ctx.w4 + x4 + col] = 0;
        };
    } else {
        if (sub != 0) {
            const positions: []const [2]usize = if (sub == 1) &.{ .{ 0, 0 }, .{ 1, 0 } } else if (sub == 2) &.{ .{ 0, 0 }, .{ 0, 1 } } else &.{ .{ 0, 0 }, .{ 0, 1 }, .{ 1, 0 }, .{ 1, 1 } };
            for (positions) |pos| {
                const r = pos[0];
                const col = pos[1];
                if (intra_frame) {
                    const above_mode: usize = if (y4 + r > 0) ctx.mode4[(y4 + r - 1) * ctx.w4 + x4 + col] else 0;
                    const left_mode: usize = if (col > 0 or mi_col > ctx.tile_mi_col) ctx.mode4[(y4 + r) * ctx.w4 + x4 + col - 1] else 0;
                    const probs = vp9_kf_y_mode_probs[(above_mode * 10 + left_mode) * 9 ..][0..9];
                    y_mode = @intCast(bd.tree(&vp9_intra_tree, probs, 0));
                } else {
                    y_mode = @intCast(vp9CountTree(bd, &vp9_intra_tree, &ctx.dec.probs.y_mode_probs[0], &ctx.counts.y_mode[0]));
                }
                if (sub == 1) {
                    ctx.mode4[(y4 + r) * ctx.w4 + x4] = y_mode;
                    ctx.mode4[(y4 + r) * ctx.w4 + x4 + 1] = y_mode;
                } else if (sub == 2) {
                    ctx.mode4[y4 * ctx.w4 + x4 + col] = y_mode;
                    ctx.mode4[(y4 + 1) * ctx.w4 + x4 + col] = y_mode;
                } else {
                    ctx.mode4[(y4 + r) * ctx.w4 + x4 + col] = y_mode;
                }
            }
        } else {
            if (intra_frame) {
                const above_mode: usize = if (y4 > 0) ctx.mode4[(y4 - 1) * ctx.w4 + x4] else 0;
                const left_mode: usize = if (mi_col > ctx.tile_mi_col) ctx.mode4[y4 * ctx.w4 + x4 - 1] else 0;
                const probs = vp9_kf_y_mode_probs[(above_mode * 10 + left_mode) * 9 ..][0..9];
                y_mode = @intCast(bd.tree(&vp9_intra_tree, probs, 0));
            } else {
                const size_group = [13]usize{ 0, 0, 0, 1, 1, 1, 2, 2, 2, 3, 3, 3, 3 };
                const group: usize = size_group[vp9BlockSizeEnum(bw, bh, sub)];
                y_mode = @intCast(vp9CountTree(bd, &vp9_intra_tree, &ctx.dec.probs.y_mode_probs[group], &ctx.counts.y_mode[group]));
            }
            for (0..bh / 4) |r| for (0..bw / 4) |col| {
                ctx.mode4[(y4 + r) * ctx.w4 + x4 + col] = y_mode;
            };
        }
        if (intra_frame) {
            uv_mode = @intCast(bd.tree(&vp9_intra_tree, &vp9_kf_uv_mode_probs[y_mode], 0));
        } else {
            uv_mode = @intCast(vp9CountTree(bd, &vp9_intra_tree, &ctx.dec.probs.uv_mode_probs[y_mode], &ctx.counts.uv_mode[y_mode]));
        }
        mi.mode = y_mode;
        mi.ref = .{ 0, 0 };
    }
    const bw_mi = @max(bw / 8, 1);
    const bh_mi = @max(bh / 8, 1);
    const real_bw: usize = if (sub == 2 or sub == 3) 4 else bw;
    const real_bh: usize = if (sub == 1 or sub == 3) 4 else bh;
    for (0..bh_mi) |r| {
        for (0..bw_mi) |col| {
            if (mi_row + r < ctx.mi_rows and mi_col + col < ctx.mi_cols) {
                const idx = (mi_row + r) * ctx.mi_cols + mi_col + col;
                ctx.skip_mi[idx] = @intFromBool(skip);
                ctx.tx_mi[idx] = @intCast(tx);
                ctx.bw_mi[idx] = @intCast(real_bw);
                ctx.bh_mi[idx] = @intCast(real_bh);
                ctx.seg_mi[idx] = @intCast(segment);
                ctx.seg_pred_mi[idx] = @intFromBool(seg_predicted);
                ctx.mi_info[idx] = mi;
            }
        }
    }
    var eob_total: usize = 0;
    for (0..3) |plane| {
        const pw: usize = if (plane == 0) ctx.frame.y_stride else ctx.frame.uv_stride;
        const plane_ptr: [*]u8 = if (plane == 0) ctx.frame.y.? else if (plane == 1) ctx.frame.u.? else ctx.frame.v.?;
        const pbw = if (plane == 0) bw else @max(bw / 2, 4);
        const pbh = if (plane == 0) bh else @max(bh / 2, 4);
        const px = if (plane == 0) mi_col * 8 else mi_col * 4;
        const py = if (plane == 0) mi_row * 8 else mi_row * 4;
        const quant = vp9Quant(ctx, plane, segment);
        var ptx: usize = tx;
        if (plane > 0) {
            if (bw < 8 or bh < 8) {
                ptx = 0;
            } else {
                const md = @min(pbw, pbh);
                const cap: usize = if (md >= 32) 3 else if (md >= 16) 2 else if (md >= 8) 1 else 0;
                if (ptx > cap) ptx = cap;
            }
        }
        if (is_inter) {
            const cur_w: usize = if (plane == 0) ctx.hdr.width else (ctx.hdr.width + 1) / 2;
            const cur_h: usize = if (plane == 0) ctx.hdr.height else (ctx.hdr.height + 1) / 2;
            const nref: usize = if (mi.ref[1] != 0) 2 else 1;
            var pred_buf: [2][64 * 64]u8 = undefined;
            for (0..nref) |ri| {
                const slot = ctx.hdr.ref_frame_idx[mi.ref[ri] - 1];
                const rf = &ctx.dec.refs[slot];
                if (rf.y == null or rf.u == null or rf.v == null or rf.width == 0 or rf.height == 0 or rf.y_stride < rf.width or rf.uv_stride < (rf.width + 1) / 2) {
                    ctx.err = abi.ERR_PARSE;
                    return;
                }
                const src_ptr: [*]const u8 = if (plane == 0) rf.y.? else if (plane == 1) rf.u.? else rf.v.?;
                const src_stride: usize = if (plane == 0) rf.y_stride else rf.uv_stride;
                const src_w: usize = if (plane == 0) rf.width else (rf.width + 1) / 2;
                const src_h: usize = if (plane == 0) rf.height else (rf.height + 1) / 2;
                if (plane == 0 and sub != 0) {
                    const rects: []const [4]usize = if (sub == 1) &.{ .{ 0, 0, 8, 4 }, .{ 0, 4, 8, 4 } } else if (sub == 2) &.{ .{ 0, 0, 4, 8 }, .{ 4, 0, 4, 8 } } else &.{ .{ 0, 0, 4, 4 }, .{ 4, 0, 4, 4 }, .{ 0, 4, 4, 4 }, .{ 4, 4, 4, 4 } };
                    for (rects, 0..) |rc, si| {
                        var tmp: [64 * 64]u8 = undefined;
                        vp9McPlane(&tmp, 64, 0, 0, px + rc[0], py + rc[1], rc[2], rc[3], src_ptr, src_stride, src_w, src_h, cur_w, cur_h, vp9ClampMv16(ctx, mi_row, mi_col, bw, bh, plane, .{ sub_mv[si][ri][0] * 2, sub_mv[si][ri][1] * 2 }), mi.interp);
                        for (0..rc[3]) |r| for (0..rc[2]) |col| {
                            pred_buf[ri][(rc[1] + r) * 64 + rc[0] + col] = tmp[r * 64 + col];
                        };
                    }
                } else {
                    var mv16: [2]i32 = undefined;
                    if (plane == 0) {
                        mv16 = .{ mi.mv[ri][0] * 2, mi.mv[ri][1] * 2 };
                    } else if (sub != 0) {
                        var sum = [2]i32{ 0, 0 };
                        for (0..4) |b| {
                            sum[0] += block_mvs[ri][b][0];
                            sum[1] += block_mvs[ri][b][1];
                        }
                        mv16 = .{ @divTrunc(sum[0] + @as(i32, if (sum[0] < 0) -2 else 2), 4), @divTrunc(sum[1] + @as(i32, if (sum[1] < 0) -2 else 2), 4) };
                    } else {
                        mv16 = mi.mv[ri];
                    }
                    vp9McPlane(&pred_buf[ri], 64, 0, 0, px, py, pbw, pbh, src_ptr, src_stride, src_w, src_h, cur_w, cur_h, vp9ClampMv16(ctx, mi_row, mi_col, bw, bh, plane, mv16), mi.interp);
                }
            }
            for (0..pbh) |r| {
                for (0..pbw) |col| {
                    const v: u8 = if (nref == 2) @intCast((@as(u32, pred_buf[0][r * 64 + col]) + @as(u32, pred_buf[1][r * 64 + col]) + 1) >> 1) else pred_buf[0][r * 64 + col];
                    plane_ptr[(py + r) * pw + px + col] = v;
                }
            }
        }
        const tn: usize = @as(usize, 4) << @intCast(ptx);
        var by: usize = 0;
        while (by < pbh) : (by += tn) {
            var bx: usize = 0;
            while (bx < pbw) : (bx += tn) {
                const mode: u8 = if (is_inter) 0 else if (plane == 0) ctx.mode4[(y4 + by / 4) * ctx.w4 + x4 + bx / 4] else uv_mode;
                const fw: usize = if (plane == 0) ctx.mi_cols * 8 else ctx.mi_cols * 4;
                const fh: usize = if (plane == 0) ctx.mi_rows * 8 else ctx.mi_rows * 4;
                const ec_x = (px + bx) / 4;
                const ec_y = (py + by) / 4;
                var eob: usize = 0;
                if (px + bx < fw and py + by < fh) {
                if (!is_inter) vp9Predict(plane_ptr, pw, fw, fh, px + bx, py + by, tn, mode, by > 0 or mi_row > 0, bx > 0 or mi_col > ctx.tile_mi_col, bx + tn < pbw);
                if (!skip) {
                    var above_or: usize = 0;
                    var left_or: usize = 0;
                    for (0..tn / 4) |i| {
                        above_or |= ctx.above_ec[plane][ec_x + i];
                        left_or |= ctx.left_ec[plane][ec_y + i];
                    }
                    var coeff: [1024]i32 = undefined;
                    eob = vp9ReadCoefBlock(ctx, bd, plane, ptx, mode, above_or + left_or, @intFromBool(is_inter), quant[0], quant[1], &coeff);
                    if (eob > 0) eob_total += 1;
                    var residual: [1024]i32 = undefined;
                    vp9InvTx(&coeff, &residual, tn, if (plane == 0 and ptx < 3 and !is_inter) vp9TxType(mode) else 0, ctx.hdr.lossless);
                    for (0..tn) |r| {
                        for (0..tn) |col| {
                            const pos = (py + by + r) * pw + px + bx + col;
                            plane_ptr[pos] = clamp255(@as(i32, plane_ptr[pos]) + residual[r * tn + col]);
                        }
                    }
                }
                }
                for (0..tn / 4) |i| {
                    const ecv: u8 = @intFromBool(eob > 0);
                    ctx.above_ec[plane][ec_x + i] = ecv;
                    ctx.left_ec[plane][ec_y + i] = ecv;
                }
            }
        }
    }
    if (is_inter and sub == 0 and !skip and eob_total == 0) {
        for (0..bh_mi) |r| {
            for (0..bw_mi) |col| {
                if (mi_row + r < ctx.mi_rows and mi_col + col < ctx.mi_cols) {
                    ctx.skip_mi[(mi_row + r) * ctx.mi_cols + mi_col + col] = 1;
                }
            }
        }
    }
}
fn vp9Partition(ctx: *Vp9Ctx, bd: *BoolDec, mi_row: usize, mi_col: usize, size: usize) void {
    if (ctx.err != 0) return;
    if (mi_row >= ctx.mi_rows or mi_col >= ctx.mi_cols) return;
    const half_mi = size / 16;
    const has_rows = mi_row + half_mi < ctx.mi_rows;
    const has_cols = mi_col + half_mi < ctx.mi_cols;
    const bsl: usize = if (size >= 64) 3 else if (size >= 32) 2 else if (size >= 16) 1 else 0;
    var above_ctx: usize = 0;
    var left_ctx: usize = 0;
    for (0..size / 8) |i| {
        above_ctx |= ctx.above_part[mi_col + i];
        left_ctx |= ctx.left_part[mi_row + i];
    }
    const boffset: u3 = @intCast(3 - bsl);
    const above_split: usize = @intFromBool((above_ctx & (@as(usize, 1) << boffset)) != 0);
    const left_split: usize = @intFromBool((left_ctx & (@as(usize, 1) << boffset)) != 0);
    const part_ctx: usize = bsl * 4 + above_split + left_split * 2;
    const probs = if (ctx.hdr.keyframe or ctx.hdr.intra_only) vp9_kf_partition_probs[part_ctx] else ctx.dec.probs.partition_probs[part_ctx];
    var part: usize = 3;
    if (has_rows and has_cols) {
        part = bd.tree(&vp9_partition_tree, &probs, 0);
    } else if (!has_rows and has_cols) {
        const bit = bd.read(probs[1]);
        part = if (bit == 1) 3 else 1;
    } else if (has_rows and !has_cols) {
        const bit = bd.read(probs[2]);
        part = if (bit == 1) 3 else 2;
    }
    ctx.counts.partition[part_ctx][part] += 1;
    if (part == 3 and size > 8) {
        const h = size / 2;
        const hm = size / 16;
        vp9Partition(ctx, bd, mi_row, mi_col, h);
        vp9Partition(ctx, bd, mi_row, mi_col + hm, h);
        vp9Partition(ctx, bd, mi_row + hm, mi_col, h);
        vp9Partition(ctx, bd, mi_row + hm, mi_col + hm, h);
        return;
    }
    switch (part) {
        0 => vp9Leaf(ctx, bd, mi_row, mi_col, size, size, 0),
        1 => {
            if (size == 8) {
                vp9Leaf(ctx, bd, mi_row, mi_col, 8, 8, 1);
            } else {
                vp9Leaf(ctx, bd, mi_row, mi_col, size, size / 2, 0);
                vp9Leaf(ctx, bd, mi_row + size / 16, mi_col, size, size / 2, 0);
            }
        },
        2 => {
            if (size == 8) {
                vp9Leaf(ctx, bd, mi_row, mi_col, 8, 8, 2);
            } else {
                vp9Leaf(ctx, bd, mi_row, mi_col, size / 2, size, 0);
                vp9Leaf(ctx, bd, mi_row, mi_col + size / 16, size / 2, size, 0);
            }
        },
        else => vp9Leaf(ctx, bd, mi_row, mi_col, 8, 8, 3),
    }
    const sub_w: usize = if (part == 2 or part == 3) size / 2 else size;
    const sub_h: usize = if (part == 1 or part == 3) size / 2 else size;
    const bw_log2: u3 = if (sub_w >= 64) 4 else if (sub_w >= 32) 3 else if (sub_w >= 16) 2 else if (sub_w >= 8) 1 else 0;
    const bh_log2: u3 = if (sub_h >= 64) 4 else if (sub_h >= 32) 3 else if (sub_h >= 16) 2 else if (sub_h >= 8) 1 else 0;
    for (0..size / 8) |i| {
        ctx.above_part[mi_col + i] = @intCast(@as(u8, 15) >> bw_log2);
        ctx.left_part[mi_row + i] = @intCast(@as(u8, 15) >> bh_log2);
    }
}


fn vp9LfSample(plane: [*]u8, stride: usize, pw: usize, ph: usize, x: i32, y: i32) i32 {
    const cx: usize = @intCast(clampI(x, 0, @intCast(pw - 1)));
    const cy: usize = @intCast(clampI(y, 0, @intCast(ph - 1)));
    return plane[cy * stride + cx];
}
fn vp9LfSet(plane: [*]u8, stride: usize, pw: usize, ph: usize, x: i32, y: i32, v: i32) void {
    if (x < 0 or y < 0 or x >= @as(i32, @intCast(pw)) or y >= @as(i32, @intCast(ph))) return;
    plane[@as(usize, @intCast(y)) * stride + @as(usize, @intCast(x))] = clamp255(v);
}
fn vp9LfClamp(v: i32) i32 {
    return clampI(v, -128, 127);
}

fn vp9AdaptProb(prob: *u8, ct0: u32, ct1: u32, max_count: u32, update_factor: u32) void {
    const ct = ct0 + ct1;
    if (ct == 0) return;
    const factor: i32 = @intCast(update_factor * @min(ct, max_count) / max_count);
    const p1: i32 = prob.*;
    var p2: i32 = @intCast(((ct0 << 8) + (ct >> 1)) / ct);
    p2 = clampI(p2, 1, 255);
    prob.* = @intCast(clampI((p1 * (256 - factor) + p2 * factor + 128) >> 8, 1, 255));
}
fn vp9AdaptProbs(probs: *Vp9Probs, counts: *const Vp9Counts, intra_frame: bool, prev_keyframe: bool, allow_hp: bool, tx_select: bool, interp_switchable: bool) void {
    const coef_uf: u32 = if (intra_frame or !prev_keyframe) 112 else 128;
    for (0..4) |tx| for (0..2) |plane| for (0..2) |ref| for (0..6) |band| for (0..6) |pt| {
        if (band == 0 and pt >= 3) continue;
        const e = counts.coef_eob[tx][plane][ref][band][pt];
        const cc = counts.coef[tx][plane][ref][band][pt];
        vp9AdaptProb(&probs.coef_probs[vp9CoefProbIndex(tx, plane, ref, band, pt, 0)], e[0], e[1], 24, coef_uf);
        vp9AdaptProb(&probs.coef_probs[vp9CoefProbIndex(tx, plane, ref, band, pt, 1)], cc[0], cc[1] + cc[2], 24, coef_uf);
        vp9AdaptProb(&probs.coef_probs[vp9CoefProbIndex(tx, plane, ref, band, pt, 2)], cc[1], cc[2], 24, coef_uf);
    };
    if (intra_frame) return;
    if (tx_select) for (0..3) |i| for (0..2) |j| for (0..3) |k| vp9AdaptProb(&probs.tx_probs[i][j][k], counts.tx[i][j][k][0], counts.tx[i][j][k][1], 20, 128);
    for (0..3) |i| vp9AdaptProb(&probs.skip_probs[i], counts.skip[i][0], counts.skip[i][1], 20, 128);
    for (0..16) |i| {
        const pc = counts.partition[i];
        vp9AdaptProb(&probs.partition_probs[i][0], pc[0], pc[1] + pc[2] + pc[3], 20, 128);
        vp9AdaptProb(&probs.partition_probs[i][1], pc[1], pc[2] + pc[3], 20, 128);
        vp9AdaptProb(&probs.partition_probs[i][2], pc[2], pc[3], 20, 128);
    }
    for (0..4) |i| for (0..9) |j| vp9AdaptProb(&probs.y_mode_probs[i][j], counts.y_mode[i][j][0], counts.y_mode[i][j][1], 20, 128);
    for (0..10) |i| for (0..9) |j| vp9AdaptProb(&probs.uv_mode_probs[i][j], counts.uv_mode[i][j][0], counts.uv_mode[i][j][1], 20, 128);
    for (0..7) |i| for (0..3) |j| vp9AdaptProb(&probs.inter_mode_probs[i][j], counts.inter_mode[i][j][0], counts.inter_mode[i][j][1], 20, 128);
    if (interp_switchable) for (0..4) |i| for (0..2) |j| vp9AdaptProb(&probs.interp_filter_probs[i][j], counts.interp[i][j][0], counts.interp[i][j][1], 20, 128);
    for (0..4) |i| vp9AdaptProb(&probs.is_inter_probs[i], counts.is_inter[i][0], counts.is_inter[i][1], 20, 128);
    for (0..5) |i| vp9AdaptProb(&probs.comp_mode_probs[i], counts.comp_mode[i][0], counts.comp_mode[i][1], 20, 128);
    for (0..5) |i| for (0..2) |j| vp9AdaptProb(&probs.single_ref_probs[i][j], counts.single_ref[i][j][0], counts.single_ref[i][j][1], 20, 128);
    for (0..5) |i| vp9AdaptProb(&probs.comp_ref_probs[i], counts.comp_ref[i][0], counts.comp_ref[i][1], 20, 128);
    for (0..3) |i| vp9AdaptProb(&probs.mv_joint_probs[i], counts.mv_joint[i][0], counts.mv_joint[i][1], 20, 128);
    for (0..2) |i| {
        vp9AdaptProb(&probs.mv_sign_probs[i], counts.mv_sign[i][0], counts.mv_sign[i][1], 20, 128);
        for (0..10) |j| vp9AdaptProb(&probs.mv_class_probs[i][j], counts.mv_class[i][j][0], counts.mv_class[i][j][1], 20, 128);
        vp9AdaptProb(&probs.mv_class0_bit_probs[i], counts.mv_class0_bit[i][0], counts.mv_class0_bit[i][1], 20, 128);
        for (0..10) |j| vp9AdaptProb(&probs.mv_bits_probs[i][j], counts.mv_bits[i][j][0], counts.mv_bits[i][j][1], 20, 128);
        for (0..2) |j| for (0..3) |k| vp9AdaptProb(&probs.mv_class0_fr_probs[i][j][k], counts.mv_class0_fr[i][j][k][0], counts.mv_class0_fr[i][j][k][1], 20, 128);
        for (0..3) |j| vp9AdaptProb(&probs.mv_fr_probs[i][j], counts.mv_fr[i][j][0], counts.mv_fr[i][j][1], 20, 128);
        if (allow_hp) {
            vp9AdaptProb(&probs.mv_class0_hp_probs[i], counts.mv_class0_hp[i][0], counts.mv_class0_hp[i][1], 20, 128);
            vp9AdaptProb(&probs.mv_hp_probs[i], counts.mv_hp[i][0], counts.mv_hp[i][1], 20, 128);
        }
    }
}
fn vp9LoopFilter(ctx: *Vp9Ctx) void {
    const hdr = ctx.hdr;
    if (hdr.lf_level == 0) return;
    var lvl_lookup: [8]i32 = undefined;
    var any_lvl = false;
    const n_shift: u5 = @intCast(hdr.lf_level >> 5);
    for (0..8) |seg| {
        var lvl_seg: i32 = @intCast(hdr.lf_level);
        if (hdr.seg_enabled and hdr.seg_feature_enabled[seg][1]) {
            if (hdr.seg_abs_or_delta) {
                lvl_seg = hdr.seg_feature_data[seg][1];
            } else {
                lvl_seg += hdr.seg_feature_data[seg][1];
            }
            lvl_seg = clampI(lvl_seg, 0, 63);
        }
        lvl_lookup[seg] = lvl_seg;
        if (lvl_seg > 0 or hdr.lf_delta_enabled) any_lvl = true;
    }
    if (!any_lvl) return;
    const shift: u5 = if (hdr.lf_sharpness > 4) 2 else if (hdr.lf_sharpness > 0) 1 else 0;
    var sb_row: usize = 0;
    while (sb_row < ctx.mi_rows) : (sb_row += 8) {
        var sb_col: usize = 0;
        while (sb_col < ctx.mi_cols) : (sb_col += 8) {
            for (0..3) |plane| {
                const sub_x: usize = if (plane == 0) 0 else 1;
                const sub_y: usize = if (plane == 0) 0 else 1;
                const stride: usize = if (plane == 0) ctx.frame.y_stride else ctx.frame.uv_stride;
                const plane_ptr: [*]u8 = if (plane == 0) ctx.frame.y.? else if (plane == 1) ctx.frame.u.? else ctx.frame.v.?;
                const pw: usize = (ctx.mi_cols * 8) >> @as(u6, @intCast(sub_x));
                const ph: usize = (ctx.mi_rows * 8) >> @as(u6, @intCast(sub_y));
                for (0..2) |pass| {
                    const dx: i32 = if (pass == 0) 1 else 0;
                    const dy: i32 = if (pass == 0) 0 else 1;
                    const sub: usize = if (pass == 0) sub_x else sub_y;
                    const edge_len: usize = if (pass == 0) @as(usize, 64) >> @as(u6, @intCast(sub_y)) else @as(usize, 64) >> @as(u6, @intCast(sub_x));
                    const num_edges: usize = @as(usize, 16) >> @as(u6, @intCast(sub));
                    for (0..num_edges) |edge| {
                        for (0..edge_len) |i| {
                            const x: usize = if (pass == 0) sb_col * 8 + edge * (@as(usize, 4) << @as(u6, @intCast(sub_x))) else sb_col * 8 + (i << @as(u6, @intCast(sub_x)));
                            const y: usize = if (pass == 0) sb_row * 8 + (i << @as(u6, @intCast(sub_y))) else sb_row * 8 + edge * (@as(usize, 4) << @as(u6, @intCast(sub_y)));
                            if (x >= 8 * ctx.mi_cols or y >= 8 * ctx.mi_rows) continue;
                            if (pass == 0 and x == 0) continue;
                            if (pass == 1 and y == 0) continue;
                            const loop_col = ((x >> 3) >> @as(u6, @intCast(sub_x))) << @as(u6, @intCast(sub_x));
                            const loop_row = ((y >> 3) >> @as(u6, @intCast(sub_y))) << @as(u6, @intCast(sub_y));
                            if (loop_row >= ctx.mi_rows or loop_col >= ctx.mi_cols) continue;
                            const idx = loop_row * ctx.mi_cols + loop_col;
                            const bw_px: usize = ctx.bw_mi[idx];
                            const bh_px: usize = ctx.bh_mi[idx];
                            const tx_size: usize = ctx.tx_mi[idx];
                            var tx_sz: usize = tx_size;
                            if (plane > 0) {
                                if (bw_px < 8 or bh_px < 8) {
                                    tx_sz = 0;
                                } else {
                                    const md = @min(bw_px / 2, bh_px / 2);
                                    const cap: usize = if (md >= 32) 3 else if (md >= 16) 2 else if (md >= 8) 1 else 0;
                                    tx_sz = @min(tx_size, cap);
                                }
                            }
                            var sb_w: usize = @max(bw_px / 8, 1);
                            var sb_h: usize = @max(bh_px / 8, 1);
                            if (sub == 1 and bw_px * bh_px < 256 ) {
                                sb_w = @max(sb_w, 2);
                                sb_h = @max(sb_h, 2);
                            }
                            const is_block_edge = if (pass == 0) x % (8 * sb_w) == 0 else y % (8 * sb_h) == 0;
                            var is_tx_edge = edge % (@as(usize, 1) << @intCast(tx_sz)) == 0;
                            if (pass == 1 and sub_x == 1 and ctx.mi_cols % 2 == 1 and edge % 2 == 1 and x + 8 >= ctx.mi_cols * 8) is_tx_edge = false;
                            const skip = ctx.skip_mi[idx] != 0;
                            const apply = is_block_edge or (is_tx_edge and (!ctx.mi_info[idx].is_inter or !skip));
                            if (!apply) continue;
                            const is32 = edge % 8 == 0;
                            var filter_size: usize = if (tx_sz == 0 and is32) 1 else @min(2, tx_sz);
                            if (filter_size == 2 and ((pass == 0 and sub_x == 1 and x >> 3 == ctx.mi_cols - 1) or (pass == 1 and sub_y == 1 and y >> 3 == ctx.mi_rows - 1))) filter_size = 1;
                            var lvl = lvl_lookup[ctx.seg_mi[idx]];
                            if (hdr.lf_delta_enabled) {
                                const mi = &ctx.mi_info[idx];
                                const ref_idx: usize = if (mi.is_inter) mi.ref[0] else 0;
                                lvl = clampI(lvl + (hdr.lf_ref_deltas[ref_idx] << n_shift), 0, 63);
                                if (mi.is_inter) {
                                    lvl = clampI(lvl + (hdr.lf_mode_deltas[if (mi.mode == 12) @as(usize, 0) else @as(usize, 1)] << n_shift), 0, 63);
                                }
                            }
                            if (lvl <= 0) continue;
                            const limit: i32 = if (hdr.lf_sharpness > 0) clampI(lvl >> shift, 1, 9 - @as(i32, @intCast(hdr.lf_sharpness))) else @max(1, lvl >> shift);
                            const blimit: i32 = 2 * (lvl + 2) + limit;
                            const thresh: i32 = lvl >> 4;
                            const px: i32 = @intCast(x >> @as(u6, @intCast(sub_x)));
                            const py: i32 = @intCast(y >> @as(u6, @intCast(sub_y)));
                            var q: [8]i32 = undefined;
                            var pp: [8]i32 = undefined;
                            for (0..8) |k| {
                                q[k] = vp9LfSample(plane_ptr, stride, pw, ph, px + dx * @as(i32, @intCast(k)), py + dy * @as(i32, @intCast(k)));
                                pp[k] = vp9LfSample(plane_ptr, stride, pw, ph, px - dx * (@as(i32, @intCast(k)) + 1), py - dy * (@as(i32, @intCast(k)) + 1));
                            }
                            const hev = @abs(pp[1] - pp[0]) > thresh or @abs(q[1] - q[0]) > thresh;
                            var mask = false;
                            mask = mask or @abs(pp[3] - pp[2]) > limit;
                            mask = mask or @abs(pp[2] - pp[1]) > limit;
                            mask = mask or @abs(pp[1] - pp[0]) > limit;
                            mask = mask or @abs(q[1] - q[0]) > limit;
                            mask = mask or @abs(q[2] - q[1]) > limit;
                            mask = mask or @abs(q[3] - q[2]) > limit;
                            mask = mask or @as(i32, @intCast(@abs(pp[0] - q[0]))) * 2 + @as(i32, @intCast(@abs(pp[1] - q[1]) / 2)) > blimit;
                            if (mask) continue;
                            var flat = false;
                            var flat2 = false;
                            if (filter_size >= 1) {
                                flat = @abs(pp[1] - pp[0]) <= 1 and @abs(q[1] - q[0]) <= 1 and @abs(pp[2] - pp[0]) <= 1 and @abs(q[2] - q[0]) <= 1 and @abs(pp[3] - pp[0]) <= 1 and @abs(q[3] - q[0]) <= 1;
                            }
                            if (filter_size >= 2) {
                                flat2 = @abs(pp[7] - pp[0]) <= 1 and @abs(q[7] - q[0]) <= 1 and @abs(pp[6] - pp[0]) <= 1 and @abs(q[6] - q[0]) <= 1 and @abs(pp[5] - pp[0]) <= 1 and @abs(q[5] - q[0]) <= 1 and @abs(pp[4] - pp[0]) <= 1 and @abs(q[4] - q[0]) <= 1;
                            }
                            if (filter_size == 0 or !flat) {
                                const ps1 = pp[1] - 128;
                                const ps0 = pp[0] - 128;
                                const qs0 = q[0] - 128;
                                const qs1 = q[1] - 128;
                                var filter: i32 = if (hev) vp9LfClamp(ps1 - qs1) else 0;
                                filter = vp9LfClamp(filter + 3 * (qs0 - ps0));
                                const filter1 = vp9LfClamp(filter + 4) >> 3;
                                const filter2 = vp9LfClamp(filter + 3) >> 3;
                                vp9LfSet(plane_ptr, stride, pw, ph, px, py, vp9LfClamp(qs0 - filter1) + 128);
                                vp9LfSet(plane_ptr, stride, pw, ph, px - dx, py - dy, vp9LfClamp(ps0 + filter2) + 128);
                                if (!hev) {
                                    const f = vp9RoundShift(filter1, 1);
                                    vp9LfSet(plane_ptr, stride, pw, ph, px + dx, py + dy, vp9LfClamp(qs1 - f) + 128);
                                    vp9LfSet(plane_ptr, stride, pw, ph, px - 2 * dx, py - 2 * dy, vp9LfClamp(ps1 + f) + 128);
                                }
                            } else {
                                const log2_size: u5 = if (filter_size == 1 or !flat2) 3 else 4;
                                const n: i32 = (@as(i32, 1) << (log2_size - 1)) - 1;
                                var fvals: [14]i32 = undefined;
                                var ii: i32 = -n;
                                while (ii < n) : (ii += 1) {
                                    var t: i32 = vp9LfSample(plane_ptr, stride, pw, ph, px + dx * ii, py + dy * ii);
                                    var j: i32 = -n;
                                    while (j <= n) : (j += 1) {
                                        const ppos = clampI(ii + j, -(n + 1), n);
                                        t += vp9LfSample(plane_ptr, stride, pw, ph, px + dx * ppos, py + dy * ppos);
                                    }
                                    fvals[@intCast(ii + n)] = (t + (@as(i32, 1) << (log2_size - 1))) >> log2_size;
                                }
                                ii = -n;
                                while (ii < n) : (ii += 1) {
                                    vp9LfSet(plane_ptr, stride, pw, ph, px + dx * ii, py + dy * ii, fvals[@intCast(ii + n)]);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
fn vp9RefFrameBytes(rf: *const Vp9RefFrame) usize {
    if (rf.y == null or rf.height == 0) return 0;
    const rows = (rf.height + 63) / 64;
    return rf.y_stride * rows * 64 + rf.uv_stride * rows * 64;
}
fn vp9RefsBytes(dec: *Vp9Decoder) usize {
    var total: usize = 0;
    for (&dec.refs) |*rf| total += vp9RefFrameBytes(rf);
    if (dec.prev_seg) |_| total += dec.prev_seg_cols * dec.prev_seg_rows;
    if (dec.prev_mi) |_| total += dec.prev_mi_cols * dec.prev_mi_rows * @sizeOf(Vp9Mi);
    return total;
}
var vp9_global_ref_bytes: usize = 0;
var vp9_decoder_count: usize = 0;
fn vp9SyncAccounted(dec: *Vp9Decoder) void {
    const now = vp9RefsBytes(dec);
    if (now >= dec.accounted_bytes) {
        vpxCounterAdd(&vp9_global_ref_bytes, now - dec.accounted_bytes);
    } else {
        vpxCounterSubSat(&vp9_global_ref_bytes, dec.accounted_bytes - now);
    }
    dec.accounted_bytes = now;
}
fn vp9StoreRef(dec: *Vp9Decoder, slot: usize, frame: *const Vp8Frame) c_int {
    if (slot >= dec.refs.len or frame.y == null or frame.u == null or frame.v == null) return abi.ERR_INVALID;
    const rf = &dec.refs[slot];
    const ysize = frame.y_stride * ((frame.height + 63) / 64) * 64;
    const uvsize = frame.uv_stride * ((frame.height + 63) / 64) * 32;
    const need = ysize + uvsize * 2;
    const cur = vp9RefsBytes(dec);
    const old = vp9RefFrameBytes(rf);
    if (need > 268435456 or (if (cur > old) cur - old else 0) > 268435456 - need) return abi.ERR_OOM;
    const projected = (if (cur > old) cur - old else 0) + need;
    const vp9_global = vpxCounterLoad(&vp9_global_ref_bytes);
    const global_base = (if (vp9_global > dec.accounted_bytes) vp9_global - dec.accounted_bytes else 0) + vpxCounterLoad(&vp8_global_ref_bytes);
    if (projected > 536870912 or global_base > 536870912 - projected) return abi.ERR_OOM;
    const next_y = allocBytes(ysize) orelse return abi.ERR_OOM;
    const next_u = allocBytes(uvsize) orelse {
        c.free(next_y);
        return abi.ERR_OOM;
    };
    const next_v = allocBytes(uvsize) orelse {
        c.free(next_y);
        c.free(next_u);
        return abi.ERR_OOM;
    };
    _ = c.memcpy(next_y, frame.y.?, ysize);
    _ = c.memcpy(next_u, frame.u.?, uvsize);
    _ = c.memcpy(next_v, frame.v.?, uvsize);
    rf.deinit();
    rf.width = frame.width;
    rf.height = frame.height;
    rf.y_stride = frame.y_stride;
    rf.uv_stride = frame.uv_stride;
    rf.y = next_y;
    rf.u = next_u;
    rf.v = next_v;
    vp9SyncAccounted(dec);
    return abi.OK;
}
fn vp9SuperframeShown(dec: *Vp9Decoder, data: [*]const u8, len: usize, out_w: *usize, out_h: *usize) bool {
    out_w.* = 0;
    out_h.* = 0;
    if (len < 2 or (data[len - 1] & 0xe0) != 0xc0) return false;
    const marker = data[len - 1];
    const frames = @as(usize, marker & 0x07) + 1;
    const bytes_per_size = @as(usize, (marker >> 3) & 0x03) + 1;
    if (frames <= 1) return false;
    const index_bytes = 2 + frames * bytes_per_size;
    if (index_bytes >= len or data[len - index_bytes] != marker) return false;
    const payload = len - index_bytes;
    var sizes: [8]usize = @splat(0);
    var total: usize = 0;
    for (0..frames) |i| {
        var sz: usize = 0;
        for (0..bytes_per_size) |b| {
            sz |= @as(usize, data[payload + 1 + i * bytes_per_size + b]) << @intCast(b * 8);
        }
        if (sz == 0) return false;
        sizes[i] = sz;
        total += sz;
        if (total > payload) return false;
    }
    if (total != payload) return false;
    var slot_w: [8]usize = @splat(0);
    var slot_h: [8]usize = @splat(0);
    for (0..8) |si| {
        slot_w[si] = dec.refs[si].width;
        slot_h[si] = dec.refs[si].height;
    }
    var off: usize = 0;
    var known = false;
    var have_shown = false;
    for (0..frames) |i| {
        var hdr: Vp9Header = .{};
        if (vp9ParseHeaderRefs(data + off, sizes[i], &hdr, &dec.refs, null) != abi.OK) return false;
        var frame_w: usize = 0;
        var frame_h: usize = 0;
        var frame_known = false;
        if (hdr.show_existing) {
            const slot = hdr.frame_to_show;
            if (slot < 8) {
                frame_w = slot_w[slot];
                frame_h = slot_h[slot];
                frame_known = frame_w > 0 and frame_h > 0;
            }
        } else if (hdr.keyframe or hdr.intra_only or hdr.frame_size_ref < 0) {
            frame_w = hdr.width;
            frame_h = hdr.height;
            frame_known = frame_w > 0 and frame_h > 0;
        } else {
            const slot = hdr.ref_frame_idx[@intCast(hdr.frame_size_ref)];
            if (slot < 8) {
                frame_w = slot_w[slot];
                frame_h = slot_h[slot];
                frame_known = frame_w > 0 and frame_h > 0;
            }
        }
        if (hdr.show_frame or (i == frames - 1 and !have_shown)) {
            have_shown = true;
            known = frame_known;
            out_w.* = if (frame_known) frame_w else 0;
            out_h.* = if (frame_known) frame_h else 0;
        }
        if (!hdr.show_existing) {
            for (0..8) |si| {
                if (hdr.refresh_frame_flags & (@as(u32, 1) << @intCast(si)) != 0) {
                    slot_w[si] = if (frame_known) frame_w else 0;
                    slot_h[si] = if (frame_known) frame_h else 0;
                }
            }
        }
        off += sizes[i];
    }
    return known;
}
pub fn vp9DecodeFrame(dec: *Vp9Decoder, data: [*]const u8, len: usize, frame: *Vp8Frame) c_int {
    if (len >= 2 and (data[len - 1] & 0xe0) == 0xc0) {
        const marker = data[len - 1];
        const frames = @as(usize, marker & 0x07) + 1;
        const bytes_per_size = @as(usize, (marker >> 3) & 0x03) + 1;
        if (frames > 1) {
            const index_bytes = 2 + frames * bytes_per_size;
            if (index_bytes < len and data[len - index_bytes] == marker) {
                const payload = len - index_bytes;
                var sizes: [8]usize = @splat(0);
                var total: usize = 0;
                var valid = true;
                for (0..frames) |i| {
                    var sz: usize = 0;
                    for (0..bytes_per_size) |b| {
                        sz |= @as(usize, data[payload + 1 + i * bytes_per_size + b]) << @intCast(b * 8);
                    }
                    sizes[i] = sz;
                    total += sz;
                    if (sz == 0 or total > payload) valid = false;
                }
                if (total != payload) valid = false;
                if (valid) {
                    var check_off: usize = 0;
                    for (0..frames) |i| {
                        if ((data[check_off] >> 6) != 2) valid = false;
                        check_off += sizes[i];
                    }
                }
                if (valid) {
                    var shown_w: usize = 0;
                    var shown_h: usize = 0;
                    var shown_reserved: usize = 0;
                    if (vp9SuperframeShown(dec, data, len, &shown_w, &shown_h)) {
                        if (shown_w > 16384 or shown_h > 16384 or shown_w * shown_h > 33554432) return abi.ERR_INVALID;
                        const pad_w = (shown_w + 15) & ~@as(usize, 15);
                        const pad_h = (shown_h + 15) & ~@as(usize, 15);
                        shown_reserved = pad_w * pad_h + 2 * ((pad_w / 2) * (pad_h / 2));
                        if (!vpxTransientReserve(shown_reserved)) return abi.ERR_OOM;
                    }
                    defer vpxTransientRelease(shown_reserved);
                    var shown: Vp8Frame = .{};
                    var have_shown = false;
                    var off: usize = 0;
                    for (0..frames) |i| {
                        var sub: Vp8Frame = .{};
                        const rc = vp9DecodeSingle(dec, data + off, sizes[i], &sub);
                        off += sizes[i];
                        if (rc != abi.OK) {
                            sub.deinit();
                            shown.deinit();
                            return rc;
                        }
                        if (sub.show_frame or i == frames - 1) {
                            if (!have_shown or sub.show_frame) {
                                shown.deinit();
                                shown = sub;
                                have_shown = true;
                            } else {
                                sub.deinit();
                            }
                        } else {
                            sub.deinit();
                        }
                    }
                    frame.deinit();
                    frame.* = shown;
                    return abi.OK;
                }
            }
        }
    }
    return vp9DecodeSingle(dec, data, len, frame);
}
fn vp9DecodeSingle(dec: *Vp9Decoder, data: [*]const u8, len: usize, frame: *Vp8Frame) c_int {
    var hdr: Vp9Header = .{};
    const rc = vp9ParseHeaderRefs(data, len, &hdr, &dec.refs, dec);
    if (rc != abi.OK) return rc;
    if (hdr.profile != 0) {
        dec.unsupported_stream = true;
        return abi.ERR_UNSUPPORTED;
    }
    if (hdr.keyframe or hdr.intra_only) {
        if (hdr.bit_depth != 8 or hdr.subsampling_x != 1 or hdr.subsampling_y != 1) {
            dec.unsupported_stream = true;
            return abi.ERR_UNSUPPORTED;
        }
        dec.unsupported_stream = false;
    } else if (dec.unsupported_stream) {
        return abi.ERR_UNSUPPORTED;
    }
    if (hdr.show_existing) {
        if (hdr.frame_to_show >= dec.refs.len) return abi.ERR_PARSE;
        const rf = &dec.refs[hdr.frame_to_show];
        if (rf.y == null or rf.u == null or rf.v == null or rf.width == 0 or rf.height == 0 or rf.width > 16384 or rf.height > 16384 or rf.width * rf.height > 33554432) return abi.ERR_PARSE;
        if (rf.y_stride < rf.width or rf.y_stride > 32768 or rf.uv_stride < (rf.width + 1) / 2 or rf.uv_stride > 16384) return abi.ERR_PARSE;
        frame.deinit();
        frame.width = rf.width;
        frame.height = rf.height;
        frame.y_stride = rf.y_stride;
        frame.uv_stride = rf.uv_stride;
        frame.keyframe = false;
        frame.show_frame = true;
        const ysize = rf.y_stride * ((rf.height + 63) / 64) * 64;
        const uvsize = rf.uv_stride * ((rf.height + 63) / 64) * 32;
        if (ysize > 268435456 or uvsize > (268435456 - ysize) / 2) {
            frame.deinit();
            return abi.ERR_OOM;
        }
        if (!vpxTransientReserve(ysize + uvsize * 2)) {
            frame.deinit();
            return abi.ERR_OOM;
        }
        defer vpxTransientRelease(ysize + uvsize * 2);
        frame.y = allocBytes(ysize) orelse {
            frame.deinit();
            return abi.ERR_OOM;
        };
        frame.u = allocBytes(uvsize) orelse {
            frame.deinit();
            return abi.ERR_OOM;
        };
        frame.v = allocBytes(uvsize) orelse {
            frame.deinit();
            return abi.ERR_OOM;
        };
        _ = c.memcpy(frame.y.?, rf.y.?, ysize);
        _ = c.memcpy(frame.u.?, rf.u.?, uvsize);
        _ = c.memcpy(frame.v.?, rf.v.?, uvsize);
        return abi.OK;
    }
    if (hdr.profile != 0 or hdr.bit_depth != 8 or hdr.subsampling_x != 1 or hdr.subsampling_y != 1) return abi.ERR_UNSUPPORTED;
    if (hdr.width == 0 or hdr.height == 0) return abi.ERR_PARSE;
    if (hdr.width > 16384 or hdr.height > 16384 or hdr.width * hdr.height > 33554432) return abi.ERR_INVALID;
    if (hdr.keyframe or hdr.intra_only or hdr.error_resilient) {
        dec.contexts = @splat(.{});
        dec.probs = .{};
        if (dec.prev_seg) |p| c.free(p);
        dec.prev_seg = null;
        dec.prev_seg_cols = 0;
        dec.prev_seg_rows = 0;
        vp9SyncAccounted(dec);
    } else if (hdr.reset_frame_context == 3) {
        dec.contexts = @splat(.{});
        dec.probs = .{};
    } else if (hdr.reset_frame_context == 2) {
        dec.contexts[hdr.frame_context_idx] = .{};
        dec.probs = .{};
    } else {
        dec.probs = dec.contexts[hdr.frame_context_idx];
    }
    const loaded_probs = dec.probs;
    const tx_mode = vp9CompressedHeader(dec, &hdr, data + hdr.compressed_header_offset, hdr.header_size);
    const mi_cols = (hdr.width + 7) / 8;
    const mi_rows = (hdr.height + 7) / 8;
    if (mi_cols > 8192 or mi_rows > 8192 or mi_cols * mi_rows > 2097152) return abi.ERR_INVALID;
    if (vp9RefsBytes(dec) > 402653184) return abi.ERR_OOM;
    const pad_mi_cols = ((mi_cols + 7) / 8) * 8;
    const pad_mi_rows = ((mi_rows + 7) / 8) * 8;
    const vp9_planes = pad_mi_cols * 8 * pad_mi_rows * 8 + pad_mi_cols * 4 * pad_mi_rows * 8;
    const vp9_transient_need = vp9_planes * 2 + mi_cols * mi_rows * (6 + @sizeOf(Vp9Mi) * 2 + 1) + pad_mi_cols * 2 * pad_mi_rows * 2 + (mi_cols + 8) + (mi_rows + 8) + 3 * (pad_mi_cols * 2 + 8 + pad_mi_rows * 2 + 8) + (pad_mi_cols + 8) + (pad_mi_rows + 8);
    if (!vpxTransientReserve(vp9_transient_need)) return abi.ERR_OOM;
    defer vpxTransientRelease(vp9_transient_need);
    frame.deinit();
    frame.width = hdr.width;
    frame.height = hdr.height;
    frame.y_stride = pad_mi_cols * 8;
    frame.uv_stride = pad_mi_cols * 4;
    frame.keyframe = hdr.keyframe;
    frame.show_frame = hdr.show_frame;
    frame.y = allocBytes(frame.y_stride * pad_mi_rows * 8) orelse return abi.ERR_OOM;
    frame.u = allocBytes(frame.uv_stride * pad_mi_rows * 4) orelse {
        frame.deinit();
        return abi.ERR_OOM;
    };
    frame.v = allocBytes(frame.uv_stride * pad_mi_rows * 4) orelse {
        frame.deinit();
        return abi.ERR_OOM;
    };
    _ = c.memset(frame.y.?, 0, frame.y_stride * pad_mi_rows * 8);
    _ = c.memset(frame.u.?, 0, frame.uv_stride * pad_mi_rows * 4);
    _ = c.memset(frame.v.?, 0, frame.uv_stride * pad_mi_rows * 4);
    const w4 = pad_mi_cols * 2;
    const h4 = pad_mi_rows * 2;
    const mode4 = allocBytes(w4 * h4) orelse return abi.ERR_OOM;
    defer c.free(mode4);
    const skip_mi = allocBytes(mi_cols * mi_rows) orelse return abi.ERR_OOM;
    defer c.free(skip_mi);
    const tx_mi = allocBytes(mi_cols * mi_rows) orelse return abi.ERR_OOM;
    defer c.free(tx_mi);
    const bw_mi = allocBytes(mi_cols * mi_rows) orelse return abi.ERR_OOM;
    defer c.free(bw_mi);
    const bh_mi = allocBytes(mi_cols * mi_rows) orelse return abi.ERR_OOM;
    defer c.free(bh_mi);
    const seg_mi = allocBytes(mi_cols * mi_rows) orelse return abi.ERR_OOM;
    defer c.free(seg_mi);
    const seg_pred_mi = allocBytes(mi_cols * mi_rows) orelse return abi.ERR_OOM;
    defer c.free(seg_pred_mi);
    const above_seg_pred = allocBytes(mi_cols + 8) orelse return abi.ERR_OOM;
    defer c.free(above_seg_pred);
    const left_seg_pred = allocBytes(mi_rows + 8) orelse return abi.ERR_OOM;
    defer c.free(left_seg_pred);
    _ = c.memset(above_seg_pred, 0, mi_cols + 8);
    _ = c.memset(left_seg_pred, 0, mi_rows + 8);
    const mi_info_raw = c.malloc(mi_cols * mi_rows * @sizeOf(Vp9Mi)) orelse return abi.ERR_OOM;
    const mi_info: [*]Vp9Mi = @ptrCast(@alignCast(mi_info_raw));
    defer c.free(mi_info_raw);
    for (0..mi_cols * mi_rows) |i| mi_info[i] = .{};
    _ = c.memset(mode4, 0, w4 * h4);
    _ = c.memset(skip_mi, 0, mi_cols * mi_rows);
    _ = c.memset(tx_mi, 0, mi_cols * mi_rows);
    _ = c.memset(bw_mi, 0, mi_cols * mi_rows);
    _ = c.memset(bh_mi, 0, mi_cols * mi_rows);
    _ = c.memset(seg_mi, 0, mi_cols * mi_rows);
    _ = c.memset(seg_pred_mi, 0, mi_cols * mi_rows);
    var above_ec_opt: [3]?[*]u8 = @splat(null);
    var left_ec_opt: [3]?[*]u8 = @splat(null);
    defer for (0..3) |p| {
        c.free(@ptrCast(above_ec_opt[p]));
        c.free(@ptrCast(left_ec_opt[p]));
    };
    for (0..3) |p| {
        above_ec_opt[p] = allocBytes(w4 + 8) orelse return abi.ERR_OOM;
        left_ec_opt[p] = allocBytes(h4 + 8) orelse return abi.ERR_OOM;
        _ = c.memset(above_ec_opt[p].?, 0, w4 + 8);
        _ = c.memset(left_ec_opt[p].?, 0, h4 + 8);
    }
    const above_ec: [3][*]u8 = .{ above_ec_opt[0].?, above_ec_opt[1].?, above_ec_opt[2].? };
    const left_ec: [3][*]u8 = .{ left_ec_opt[0].?, left_ec_opt[1].?, left_ec_opt[2].? };
    const above_part = allocBytes(pad_mi_cols + 8) orelse return abi.ERR_OOM;
    defer c.free(above_part);
    const left_part = allocBytes(pad_mi_rows + 8) orelse return abi.ERR_OOM;
    defer c.free(left_part);
    _ = c.memset(above_part, 0, pad_mi_cols + 8);
    _ = c.memset(left_part, 0, pad_mi_rows + 8);
    var ctx = Vp9Ctx{
        .dec = dec,
        .hdr = &hdr,
        .frame = frame,
        .tx_mode = tx_mode,
        .mi_cols = mi_cols,
        .mi_rows = mi_rows,
        .mode4 = mode4,
        .w4 = w4,
        .skip_mi = skip_mi,
        .tx_mi = tx_mi,
        .bw_mi = bw_mi,
        .bh_mi = bh_mi,
        .seg_mi = seg_mi,
        .above_ec = above_ec,
        .left_ec = left_ec,
        .above_part = above_part,
        .left_part = left_part,
        .mi_info = mi_info,
        .seg_pred_mi = seg_pred_mi,
        .above_seg_pred = above_seg_pred,
        .left_seg_pred = left_seg_pred,
        .use_prev = dec.prev_valid and dec.prev_width == hdr.width and dec.prev_height == hdr.height and dec.prev_show and !hdr.error_resilient and !hdr.keyframe and !hdr.intra_only and dec.prev_mi_cols == mi_cols and dec.prev_mi_rows == mi_rows,
    };
    var tile_offsets: [64]usize = undefined;
    var tile_sizes: [64]usize = undefined;
    const num_tiles = vp9TileOffsets(data, len, &hdr, &tile_offsets, &tile_sizes, 64);
    if (num_tiles < 0) return num_tiles;
    const sb_cols = (mi_cols + 7) / 8;
    const sb_rows = (mi_rows + 7) / 8;
    var tile_idx: usize = 0;
    for (0..hdr.tile_rows) |tile_row| {
        for (0..hdr.tile_cols) |tile_col| {
            if (tile_idx >= @as(usize, @intCast(num_tiles))) break;
            var bd = BoolDec.init(data + tile_offsets[tile_idx], tile_sizes[tile_idx]);
            _ = bd.read(128);
            tile_idx += 1;
            const sb_row_start = tile_row * sb_rows / hdr.tile_rows;
            const sb_row_end = (tile_row + 1) * sb_rows / hdr.tile_rows;
            const sb_col_start = tile_col * sb_cols / hdr.tile_cols;
            const sb_col_end = (tile_col + 1) * sb_cols / hdr.tile_cols;
            ctx.tile_mi_row = sb_row_start * 8;
            ctx.tile_mi_col = sb_col_start * 8;
            ctx.tile_mi_col_end = @min(sb_col_end * 8, mi_cols);
            _ = c.memset(left_seg_pred, 0, mi_rows + 8);
            if (tile_col == 0) _ = c.memset(above_seg_pred, 0, mi_cols + 8);
            for (sb_row_start..sb_row_end) |sb_row| {
                for (0..3) |p| _ = c.memset(left_ec[p], 0, h4 + 8);
                _ = c.memset(left_part, 0, pad_mi_rows + 8);
                for (sb_col_start..sb_col_end) |sb_col| {
                    vp9Partition(&ctx, &bd, sb_row * 8, sb_col * 8, 64);
                    if (ctx.err != 0) return ctx.err;
                }
            }
        }
    }
    vp9LoopFilter(&ctx);
    if (hdr.refresh_frame_context) {
        if (!hdr.frame_parallel and !hdr.error_resilient) {
            var adapted = loaded_probs;
            if (hdr.keyframe or hdr.intra_only) {
                adapted.skip_probs = dec.probs.skip_probs;
                adapted.tx_probs = dec.probs.tx_probs;
            }
            vp9AdaptProbs(&adapted, &ctx.counts, hdr.keyframe or hdr.intra_only, dec.prev_keyframe, hdr.allow_high_precision_mv, tx_mode == 4, hdr.interp_filter == 4);
            dec.contexts[hdr.frame_context_idx] = adapted;
        } else {
            dec.contexts[hdr.frame_context_idx] = dec.probs;
        }
    }
    if (hdr.seg_enabled and hdr.seg_update_map) {
        const seg_need = mi_cols * mi_rows;
        const seg_old = if (dec.prev_seg != null) dec.prev_seg_cols * dec.prev_seg_rows else 0;
        const seg_projected = (if (dec.accounted_bytes > seg_old) dec.accounted_bytes - seg_old else 0) + seg_need;
        const vp9_global = vpxCounterLoad(&vp9_global_ref_bytes);
        const global_base = (if (vp9_global > dec.accounted_bytes) vp9_global - dec.accounted_bytes else 0) + vpxCounterLoad(&vp8_global_ref_bytes);
        if (seg_projected > 402653184 or global_base > 536870912 - @min(seg_projected, 536870912)) return abi.ERR_OOM;
        const next_seg = allocBytes(seg_need) orelse return abi.ERR_OOM;
        _ = c.memcpy(next_seg, seg_mi, seg_need);
        if (dec.prev_seg) |p| c.free(p);
        dec.prev_seg = next_seg;
        dec.prev_seg_cols = mi_cols;
        dec.prev_seg_rows = mi_rows;
        vp9SyncAccounted(dec);
    }
    const prev_mi_need = mi_cols * mi_rows * @sizeOf(Vp9Mi);
    const prev_mi_old = if (dec.prev_mi != null) dec.prev_mi_cols * dec.prev_mi_rows * @sizeOf(Vp9Mi) else 0;
    const prev_projected = (if (dec.accounted_bytes > prev_mi_old) dec.accounted_bytes - prev_mi_old else 0) + prev_mi_need;
    const vp9_global_prev = vpxCounterLoad(&vp9_global_ref_bytes);
    const prev_global_base = (if (vp9_global_prev > dec.accounted_bytes) vp9_global_prev - dec.accounted_bytes else 0) + vpxCounterLoad(&vp8_global_ref_bytes);
    if (prev_projected > 402653184 or prev_global_base > 536870912 - @min(prev_projected, 536870912)) return abi.ERR_OOM;
    const prev_mi_raw = c.malloc(prev_mi_need) orelse return abi.ERR_OOM;
    {
        const raw = prev_mi_raw;
        const pm: [*]Vp9Mi = @ptrCast(@alignCast(raw));
        for (0..mi_cols * mi_rows) |i| pm[i] = mi_info[i];
        if (dec.prev_mi) |old_pm| c.free(old_pm);
        dec.prev_mi = pm;
        dec.prev_mi_cols = mi_cols;
        dec.prev_mi_rows = mi_rows;
    }
    vp9SyncAccounted(dec);
    dec.prev_width = hdr.width;
    dec.prev_height = hdr.height;
    dec.prev_show = hdr.show_frame;
    dec.prev_valid = true;
    dec.prev_keyframe = hdr.keyframe;
    for (0..8) |slot| {
        if (hdr.refresh_frame_flags & (@as(u32, 1) << @intCast(slot)) != 0) {
            const src_rc = vp9StoreRef(dec, slot, frame);
            if (src_rc != abi.OK) return src_rc;
        }
    }
    return abi.OK;
}
export fn if_vp9_decoder_create() callconv(.c) ?*Vp9Decoder {
    if (!vpxCounterTryInc(&vp9_decoder_count, 32)) return null;
    const p = c.malloc(@sizeOf(Vp9Decoder)) orelse {
        vpxCounterSubSat(&vp9_decoder_count, 1);
        return null;
    };
    const dec: *Vp9Decoder = @ptrCast(@alignCast(p));
    dec.* = .{};
    dec.magic = vp9_decoder_magic;
    return dec;
}
export fn if_vp9_decoder_destroy(decoder: ?*Vp9Decoder) callconv(.c) void {
    const dec = decoder orelse return;
    if (dec.magic != vp9_decoder_magic) return;
    dec.magic = 0;
    vp9SyncAccounted(dec);
    vpxCounterSubSat(&vp9_global_ref_bytes, dec.accounted_bytes);
    dec.accounted_bytes = 0;
    for (&dec.refs) |*rf| rf.deinit();
    if (dec.prev_seg) |p| c.free(p);
    dec.prev_seg = null;
    if (dec.prev_mi) |p| c.free(p);
    dec.prev_mi = null;
    vpxQuarantineFree(@ptrCast(dec));
    vpxCounterSubSat(&vp9_decoder_count, 1);
}
export fn if_vp9_decode_frame(decoder: ?*Vp9Decoder, data_in: ?[*]const u8, len: usize, y: ?[*]u8, u: ?[*]u8, v: ?[*]u8, y_stride: usize, uv_stride: usize, info: ?*Vp8DecodeInfo) callconv(.c) c_int {
    const dec = decoder orelse return abi.ERR_INVALID;
    if (dec.magic != vp9_decoder_magic) return abi.ERR_INVALID;
    const data = data_in orelse return abi.ERR_INVALID;
    if (len > 268435456) return abi.ERR_INVALID;
    if (y != null and (y_stride == 0 or y_stride > 1048576)) return abi.ERR_INVALID;
    if ((u != null or v != null) and (uv_stride == 0 or uv_stride > 1048576)) return abi.ERR_INVALID;
    const is_superframe = len >= 2 and (data[len - 1] & 0xe0) == 0xc0 and ((data[len - 1] & 0x07) + 1) > 1;
    if (is_superframe) {
        var shown_w: usize = 0;
        var shown_h: usize = 0;
        if (vp9SuperframeShown(dec, data, len, &shown_w, &shown_h) and shown_w <= 16384) {
            if (y != null and y_stride < shown_w) return abi.ERR_INVALID;
            if ((u != null or v != null) and uv_stride < (shown_w + 1) / 2) return abi.ERR_INVALID;
        }
    }
    if (!is_superframe and len > 0) {
        var peek_hdr: Vp9Header = .{};
        if (vp9ParseHeaderRefs(data, len, &peek_hdr, &dec.refs, null) == abi.OK) {
            var peek_w: usize = peek_hdr.width;
            if (peek_hdr.show_existing and peek_hdr.frame_to_show < dec.refs.len) {
                peek_w = dec.refs[peek_hdr.frame_to_show].width;
            }
            if (peek_w > 0 and peek_w <= 16384) {
                if (y != null and y_stride < peek_w) return abi.ERR_INVALID;
                if ((u != null or v != null) and uv_stride < (peek_w + 1) / 2) return abi.ERR_INVALID;
            }
        }
    }
    var frame: Vp8Frame = .{};
    defer frame.deinit();
    const rc = vp9DecodeFrame(dec, data, len, &frame);
    if (rc != abi.OK) return rc;
    const frame_reserved = vpxFrameReserve(&frame);
    if (frame_reserved == 0 and vpxFramePlaneBytes(&frame) > 0) return abi.ERR_OOM;
    defer vpxFrameRelease(frame_reserved);
    {
        const peek_cw = (frame.width + 1) / 2;
        if (y != null and (frame.y == null or y_stride < frame.width)) return abi.ERR_INVALID;
        if (u != null and (frame.u == null or uv_stride < peek_cw)) return abi.ERR_INVALID;
        if (v != null and (frame.v == null or uv_stride < peek_cw)) return abi.ERR_INVALID;
    }
    if (info) |inf| {
        inf.* = .{
            .width = @intCast(frame.width),
            .height = @intCast(frame.height),
            .y_stride = @intCast(frame.y_stride),
            .uv_stride = @intCast(frame.uv_stride),
            .keyframe = frame.keyframe,
            .show_frame = frame.show_frame,
        };
    }
    if (y) |dst| {
        if (frame.y == null or y_stride < frame.width or y_stride > 1048576) return abi.ERR_INVALID;
        for (0..frame.height) |r| _ = c.memcpy(dst + r * y_stride, frame.y.? + r * frame.y_stride, frame.width);
    }
    const cw = (frame.width + 1) / 2;
    const ch = (frame.height + 1) / 2;
    if (u) |dst| {
        if (frame.u == null or uv_stride < cw or uv_stride > 1048576) return abi.ERR_INVALID;
        for (0..ch) |r| _ = c.memcpy(dst + r * uv_stride, frame.u.? + r * frame.uv_stride, cw);
    }
    if (v) |dst| {
        if (frame.v == null or uv_stride < cw or uv_stride > 1048576) return abi.ERR_INVALID;
        for (0..ch) |r| _ = c.memcpy(dst + r * uv_stride, frame.v.? + r * frame.uv_stride, cw);
    }
    return abi.OK;
}
