"""Достаёт самую крупную иконку из ресурсов Windows-exe (PE) и сохраняет PNG.
Нужен для логотипа «Made in Godot»: берём иконку из установленного Godot, ничего не скачивая.
Запуск: python tools/extract_exe_icon.py <путь.exe> <выход.png>"""
import io
import struct
import sys

from PIL import Image


def sections(data):
    pe = struct.unpack_from("<I", data, 0x3C)[0]
    n = struct.unpack_from("<H", data, pe + 6)[0]
    opt = struct.unpack_from("<H", data, pe + 20)[0]
    off = pe + 24 + opt
    out = []
    for i in range(n):
        name, vsize, va, rsize, raw = struct.unpack_from("<8sIIII", data, off + i * 40)
        out.append((name.rstrip(b"\0"), va, vsize, raw, rsize))
    return out


def rva_to_off(secs, rva):
    for _, va, vs, raw, rs in secs:
        if va <= rva < va + max(vs, rs):
            return raw + rva - va
    raise ValueError("rva")


def read_dir(data, base, off):
    named, ids = struct.unpack_from("<HH", data, off + 12)
    res = []
    for i in range(named + ids):
        name, target = struct.unpack_from("<II", data, off + 16 + i * 8)
        res.append((name, target))
    return res


def main(exe, out):
    data = open(exe, "rb").read()
    secs = sections(data)
    rsrc = next(s for s in secs if s[0] == b".rsrc")
    base = rsrc[3]
    rsrc_va = rsrc[1]
    icons = {}
    for type_id, t in read_dir(data, base, base):
        if type_id not in (3,):          # RT_ICON
            continue
        for name_id, n in read_dir(data, base, base + (t & 0x7FFFFFFF)):
            for _, l in read_dir(data, base, base + (n & 0x7FFFFFFF)):
                entry = base + (l & 0x7FFFFFFF)
                rva, size = struct.unpack_from("<II", data, entry)
                off = base + rva - rsrc_va
                icons[name_id] = data[off:off + size]
    best = None
    for k, blob in icons.items():
        if blob[:8] == b"\x89PNG\r\n\x1a\n":
            im = Image.open(io.BytesIO(blob))
        else:
            # BMP-иконка без заголовка файла: оборачиваем в ICO из одной картинки
            w, h = struct.unpack_from("<ii", blob, 4)
            h //= 2
            ico = struct.pack("<HHH", 0, 1, 1) + struct.pack("<BBBBHHII", w % 256, h % 256, 0, 0, 1, 32, len(blob), 22) + blob
            im = Image.open(io.BytesIO(ico))
        if best is None or im.size[0] > best.size[0]:
            best = im
    best.convert("RGBA").save(out)
    print("иконка", best.size, "->", out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
