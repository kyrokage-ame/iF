import io
import os
import struct

from fontTools import subset
from fontTools.ttLib import TTFont

HERE = os.path.dirname(os.path.abspath(__file__))


def subset_font(src, text, flavor=None, font_number=0):
    font = TTFont(src, fontNumber=font_number)
    opts = subset.Options(
        flavor=flavor,
        layout_features="*",
        name_IDs=[1, 2, 4, 6],
        name_languages=[0x409],
        notdef_outline=True,
        desubroutinize=True,
    )
    worker = subset.Subsetter(opts)
    worker.populate(text=text)
    worker.subset(font)
    if flavor:
        font.flavor = flavor
    buf = io.BytesIO()
    font.save(buf)
    return buf.getvalue(), font.getGlyphOrder()


def u8(v):
    return struct.pack(">B", v)


def u16(v):
    return struct.pack(">H", v & 0xFFFF)


def i16(v):
    return struct.pack(">h", v)


def u24(v):
    return struct.pack(">I", v)[1:]


def u32(v):
    return struct.pack(">I", v & 0xFFFFFFFF)


def f2dot14(v):
    return i16(round(v * 16384))


def color_line(stops):
    out = u8(0) + u16(len(stops))
    for offset, palette_index, alpha in stops:
        out += f2dot14(offset) + u16(palette_index) + f2dot14(alpha)
    return out


class PaintBuilder:
    def __init__(self):
        self.blobs = []
        self.labels = {}

    def add(self, label, data):
        self.labels[label] = len(self.blobs)
        self.blobs.append(bytearray(data))
        return label

    def patch24(self, label, at, target):
        self.blobs[self.labels[label]][at:at + 3] = b"\x00\x00\x00"
        self.blobs[self.labels[label]][at:at + 3] = u24(0)
        self.patches.append((label, at, target, 3))

    def build(self, order):
        self.patches = getattr(self, "patches", [])
        offsets = {}
        pos = 0
        for label in order:
            offsets[label] = pos
            pos += len(self.blobs[self.labels[label]])
        out = bytearray(pos)
        for label in order:
            blob = self.blobs[self.labels[label]]
            out[offsets[label]:offsets[label] + len(blob)] = blob
        for label, at, target, size in self.patches:
            rel = offsets[target] - offsets[label]
            if size == 3:
                out[offsets[label] + at:offsets[label] + at + 3] = u24(rel)
            else:
                out[offsets[label] + at:offsets[label] + at + 4] = u32(rel)
        return bytes(out), offsets


def build_colr():
    b = PaintBuilder()
    b.patches = []
    b.add("line_rb", color_line([(0.0, 0, 1.0), (1.0, 1, 1.0)]))
    b.add("line_ym", color_line([(0.0, 3, 1.0), (1.0, 4, 1.0)]))
    b.add("line_sweep", color_line([(0.0, 0, 1.0), (0.5, 2, 1.0), (1.0, 1, 1.0)]))
    b.add("linear", u8(4) + u24(0) + i16(0) + i16(0) + i16(1400) + i16(1400) + i16(0) + i16(1400))
    b.patch24("linear", 1, "line_rb")
    b.add("glyph_a_grad", u8(10) + u24(0) + u16(2))
    b.patch24("glyph_a_grad", 1, "linear")
    b.add("solid_green_half", u8(2) + u16(2) + f2dot14(0.5))
    b.add("glyph_a_solid", u8(10) + u24(0) + u16(2))
    b.patch24("glyph_a_solid", 1, "solid_green_half")
    b.add("layers_a", u8(1) + u8(2) + u32(0))
    b.add("solid_cyan", u8(2) + u16(5) + f2dot14(1.0))
    b.add("glyph_e_cyan", u8(10) + u24(0) + u16(3))
    b.patch24("glyph_e_cyan", 1, "solid_cyan")
    b.add("radial", u8(6) + u24(0) + i16(500) + i16(500) + u16(0) + i16(500) + i16(500) + u16(900))
    b.patch24("radial", 1, "line_ym")
    b.add("glyph_e_radial", u8(10) + u24(0) + u16(3))
    b.patch24("glyph_e_radial", 1, "radial")
    b.add("composite_e", u8(32) + u24(0) + u8(23) + u24(0))
    b.patch24("composite_e", 1, "glyph_e_radial")
    b.patch24("composite_e", 5, "glyph_e_cyan")
    b.add("sweep", u8(8) + u24(0) + i16(600) + i16(0) + f2dot14(-1.0) + f2dot14(1.0))
    b.patch24("sweep", 1, "line_sweep")
    b.add("glyph_g_sweep", u8(10) + u24(0) + u16(4))
    b.patch24("glyph_g_sweep", 1, "sweep")
    b.add("solid_magenta", u8(2) + u16(4) + f2dot14(1.0))
    b.add("glyph_omega", u8(10) + u24(0) + u16(7))
    b.patch24("glyph_omega", 1, "solid_magenta")
    b.add("rotate_omega", u8(26) + u24(0) + f2dot14(0.25) + i16(700) + i16(700))
    b.patch24("rotate_omega", 1, "glyph_omega")
    b.add("colr_glyph_a", u8(11) + u16(2))
    b.add("scale_eacute", u8(16) + u24(0) + f2dot14(0.5) + f2dot14(0.5))
    b.patch24("scale_eacute", 1, "colr_glyph_a")
    b.add("var_solid", u8(3) + u16(0) + f2dot14(1.0) + u32(0))
    b.add("glyph_space_var", u8(10) + u24(0) + u16(2))
    b.patch24("glyph_space_var", 1, "var_solid")
    order = [
        "layers_a", "glyph_a_grad", "linear", "line_rb", "glyph_a_solid",
        "solid_green_half", "composite_e", "glyph_e_radial", "radial",
        "line_ym", "glyph_e_cyan", "solid_cyan", "glyph_g_sweep", "sweep",
        "line_sweep", "rotate_omega", "glyph_omega", "solid_magenta",
        "scale_eacute", "colr_glyph_a", "glyph_space_var", "var_solid",
    ]
    paints, offsets = b.build(order)
    layer_list = u32(2) + u32(offsets["glyph_a_grad"]) + u32(offsets["glyph_a_solid"])
    base_records = [
        (1, "glyph_space_var"),
        (2, "layers_a"),
        (3, "composite_e"),
        (4, "glyph_g_sweep"),
        (6, "scale_eacute"),
        (7, "rotate_omega"),
    ]
    header_size = 34
    base_list_off = header_size
    base_list = u32(len(base_records))
    for gid, label in base_records:
        base_list += u16(gid) + u32(0)
    layer_list_off = base_list_off + len(base_list)
    paints_off = layer_list_off + len(layer_list)
    base_list = bytearray(base_list)
    for i, (gid, label) in enumerate(base_records):
        rel = paints_off + offsets[label] - base_list_off
        base_list[4 + i * 6 + 2:4 + i * 6 + 6] = u32(rel)
    layer_list = bytearray(layer_list)
    for i, label in enumerate(["glyph_a_grad", "glyph_a_solid"]):
        rel = paints_off + offsets[label] - layer_list_off
        layer_list[4 + i * 4:4 + i * 4 + 4] = u32(rel)
    clip_off = paints_off + len(paints)
    clip_list = u8(1) + u32(1) + u16(7) + u16(7) + u24(5 + 7)
    clip_list += u8(1) + i16(-200) + i16(-200) + i16(1600) + i16(1600)
    var_map_off = clip_off + len(clip_list)
    var_map = u8(0) + u8(0x13) + u16(1) + u16(0)
    store_off = var_map_off + len(var_map)
    region_list = u16(1) + u16(1) + f2dot14(0.0) + f2dot14(1.0) + f2dot14(1.0)
    item_data = u16(1) + u16(1) + u16(1) + u16(0) + i16(-8192)
    store = u16(1) + u32(8 + 4) + u16(1) + u32(8 + 4 + len(region_list))
    store += region_list + item_data
    header = u16(1) + u16(0) + u32(0) + u32(0) + u16(0)
    header += u32(base_list_off) + u32(layer_list_off) + u32(clip_off)
    header += u32(var_map_off) + u32(store_off)
    assert len(header) == header_size
    return header + bytes(base_list) + bytes(layer_list) + paints + clip_list + var_map + store


def build_cpal():
    colors = [
        (255, 0, 0, 255),
        (0, 0, 255, 255),
        (0, 192, 0, 255),
        (255, 255, 0, 255),
        (255, 0, 255, 255),
        (0, 255, 255, 255),
        (0, 0, 0, 255),
        (255, 255, 255, 255),
    ]
    out = u16(0) + u16(len(colors)) + u16(1) + u16(len(colors)) + u32(12 + 2)
    out += u16(0)
    for r, g, b, a in colors:
        out += bytes([b, g, r, a])
    return out


def inject_tables(font_bytes, extra):
    num_tables = struct.unpack(">H", font_bytes[4:6])[0]
    tables = {}
    for i in range(num_tables):
        rec = 12 + i * 16
        tag = font_bytes[rec:rec + 4].decode("latin1")
        offset, length = struct.unpack(">II", font_bytes[rec + 8:rec + 16])
        tables[tag] = font_bytes[offset:offset + length]
    tables.update(extra)
    tags = sorted(tables)
    header_size = 12 + len(tags) * 16
    offsets = {}
    pos = header_size
    for tag in tags:
        pos = (pos + 3) & ~3
        offsets[tag] = pos
        pos += len(tables[tag])
    out = bytearray(pos)
    out[0:4] = font_bytes[0:4]
    search_range = 1
    entry_selector = 0
    while search_range * 2 <= len(tags):
        search_range *= 2
        entry_selector += 1
    struct.pack_into(">HHHH", out, 4, len(tags), search_range * 16,
                     entry_selector, len(tags) * 16 - search_range * 16)
    for i, tag in enumerate(tags):
        data = tables[tag]
        rec = 12 + i * 16
        out[rec:rec + 4] = tag.encode("latin1")
        padded = data + b"\x00" * ((4 - len(data) % 4) % 4)
        checksum = 0
        for j in range(0, len(padded), 4):
            checksum = (checksum + struct.unpack(">I", padded[j:j + 4])[0]) & 0xFFFFFFFF
        if tag == "head":
            checksum = (checksum - struct.unpack(">I", data[8:12])[0]) & 0xFFFFFFFF
        struct.pack_into(">III", out, rec + 4, checksum, offsets[tag], len(data))
        out[offsets[tag]:offsets[tag] + len(data)] = data
    if "head" in tables:
        head_off = offsets["head"]
        struct.pack_into(">I", out, head_off + 8, 0)
        padded = bytes(out) + b"\x00" * ((4 - len(out) % 4) % 4)
        total = 0
        for j in range(0, len(padded), 4):
            total = (total + struct.unpack(">I", padded[j:j + 4])[0]) & 0xFFFFFFFF
        struct.pack_into(">I", out, head_off + 8, (0xB1B0AFBA - total) & 0xFFFFFFFF)
    return bytes(out)


def emit_array(name, data):
    lines = [f"static const unsigned char {name}[] = {{"]
    for i in range(0, len(data), 16):
        lines.append("    " + ",".join(str(b) for b in data[i:i + 16]) + ",")
    lines.append("};")
    lines.append(f"static const size_t {name}_len = sizeof({name});")
    return "\n".join(lines)


def main():
    dejavu_woff2, order = subset_font(
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "AeéΩg ", "woff2")
    dejavu_ttf, _ = subset_font(
        "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "AeéΩg ")
    cjk_woff2, _ = subset_font(
        "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc", "Aあ", "woff2")
    colr_ttf = inject_tables(dejavu_ttf, {"COLR": build_colr(), "CPAL": build_cpal()})
    print("glyph order", order)
    print("dejavu woff2", len(dejavu_woff2), "cjk woff2", len(cjk_woff2),
          "colr ttf", len(colr_ttf))
    header = "\n".join([
        emit_array("group_m_dejavu_woff2", dejavu_woff2),
        emit_array("group_m_cjk_woff2", cjk_woff2),
        emit_array("group_m_colr_ttf", colr_ttf),
        "",
    ])
    with open(os.path.join(HERE, "group_m_fixtures.h"), "w") as fh:
        fh.write(header)


if __name__ == "__main__":
    main()
