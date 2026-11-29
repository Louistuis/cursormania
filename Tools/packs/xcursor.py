"""Minimal Xcursor reader (the X11 cursor file format), pure Python + Pillow.

File layout: "Xcur", u32 header size, u32 version, u32 ntoc, then ntoc table
entries (u32 type, u32 subtype, u32 position). Image chunks (type 0xfffd0002)
hold: u32 header(36), type, subtype (nominal size), version, width, height,
xhot, yhot, delay (ms), then width*height premultiplied ARGB u32 pixels.
"""
import struct
from PIL import Image

IMAGE_TYPE = 0xFFFD0002


class Frame:
    __slots__ = ("nominal", "image", "xhot", "yhot", "delay")

    def __init__(self, nominal, image, xhot, yhot, delay):
        self.nominal, self.image, self.xhot, self.yhot, self.delay = nominal, image, xhot, yhot, delay


def is_xcursor(data: bytes) -> bool:
    return data[:4] == b"Xcur"


def parse(data: bytes):
    """Return {nominal_size: [Frame, ...]} in file order."""
    if not is_xcursor(data):
        raise ValueError("not an Xcursor file")
    _, hsize, _version, ntoc = struct.unpack_from("<4sIII", data, 0)
    out = {}
    for i in range(ntoc):
        typ, sub, pos = struct.unpack_from("<III", data, hsize + i * 12)
        if typ != IMAGE_TYPE:
            continue
        chsize, ctype, csub, _ver, w, h, xhot, yhot, delay = struct.unpack_from("<IIIIIIIII", data, pos)
        start = pos + chsize
        raw = data[start:start + w * h * 4]
        if len(raw) != w * h * 4:
            raise ValueError("truncated image chunk")
        # little-endian ARGB u32 == bytes B,G,R,A ; premultiplied
        im = Image.frombuffer("RGBa", (w, h), raw, "raw", "BGRa", 0, 1).convert("RGBA")
        out.setdefault(csub, []).append(Frame(csub, im, xhot, yhot, delay))
    return out
