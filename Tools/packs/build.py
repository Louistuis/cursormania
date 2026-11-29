#!/usr/bin/env python3
"""Build CursorMania's cursor-pack library from open-source cursor themes.

Reads Tools/packs/sources.json, downloads every upstream archive (pinned by
tag/commit and sha256) into a cache directory, converts each variant into a
Mousecape v2 .cape (binary plist), and writes previews, licences, SOURCES.md
and index.json to site/public/packs/.

    python3 Tools/packs/build.py --cache /path/to/cache            # everything
    python3 Tools/packs/build.py --cache ... --only bibata,phinger # some families
    python3 Tools/packs/build.py --cache ... --verify               # re-check output

Needs Pillow and, for themes shipped as SVG, `rsvg-convert` (brew install librsvg).
Never touches the system cursor.
"""
import argparse
import datetime
import hashlib
import io
import json
import math
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tarfile
import urllib.request
import zipfile
from concurrent.futures import ProcessPoolExecutor

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import xcursor  # noqa: E402

REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
ROLES_SWIFT = os.path.join(REPO, "Sources", "CursorMania", "CursorRoles.swift")
OUT = os.path.join(REPO, "site", "public", "packs")

# Solid (alpha > 128) height of the arrow, in points. The stock macOS 26 arrow
# measures 17.5 pt solid (21.5 pt counting its soft shadow); most X11 arrows
# have no white rim, so aim a touch above the stock solid height.
TARGET_ARROW_H = 18.5
SNAP_BOTH = 1.10   # accept a native 1x+2x size pair within +-10 % of the target
SNAP_ONE = 1.08    # accept a native 1x size (2x resampled) within +-8 %
MAX_FRAMES = 24
SCALES = (1, 2, 5)
UA = "cursormania-pack-builder"

# ---------------------------------------------------------------------------
# Roles (parsed from the app so the two never drift apart)
# ---------------------------------------------------------------------------


def load_roles():
    src = open(ROLES_SWIFT, encoding="utf-8").read()
    roles = []
    for m in re.finditer(r'\.init\(id: "([^"]+)", title: "([^"]+)".*?names: \[([^\]]*)\]\)', src):
        rid, title, names_src = m.group(1), m.group(2), m.group(3)
        names = []
        for n in re.finditer(r'(cg|c)\(("([^"]+)"|(\d+))\)', names_src):
            if n.group(1) == "cg":
                names.append("com.apple.coregraphics." + n.group(3))
            else:
                names.append("com.apple.cursor." + n.group(4))
        roles.append({"id": rid, "title": title, "names": names})
    if len(roles) < 30:
        raise SystemExit("could not parse CursorRoles.swift")
    return roles


# X11 / CSS names that carry each role's own art, best first.
ROLE_X11 = {
    "arrow": ["default", "left_ptr", "arrow", "top_left_arrow"],
    "context": ["context-menu"],
    "help": ["help", "question_arrow", "whats_this", "left_ptr_help",
             "5c6cd98b3f3ebcb1f9c7f1c204630408", "d9ce0ab605698f320427677b458ad60b"],
    "busy": ["progress", "left_ptr_watch", "half-busy", "3ecb610c1bf2410f44200f48c40d3599",
             "00000000000000020006000e7e9ffc3f", "08e8e1c95fe2fc01f976f1e063a24ccd"],
    "wait": ["wait", "watch", "0426c94ea35c87780ff01dc239897213"],
    "ibeam": ["text", "xterm", "ibeam"],
    "ibeamH": ["vertical-text", "048008013003cff3c00c801001200000"],
    "pointing": ["pointer", "hand2", "pointing_hand", "hand1", "hand",
                 "e29285e634086352946a0e7090d73106", "9d800788f1b08800ae810202380a0822"],
    "open": ["grab", "openhand", "5aca4d189052212118709018842178c0", "9141b49c8149039304290b508d208c40"],
    "closed": ["grabbing", "closedhand", "fcf21c00b30f7e3f83fe0dfd12e71cff", "208530c400c041818281048008011002"],
    "countUp": [], "countDown": [], "countUpDown": [],
    "copy": ["copy", "dnd-copy", "1081e37283d90000800003c07f3ef6bf",
             "6407b0e94181790501fd1e167b474872", "b66166c04f8c3109214a4fbd64a50fc8"],
    "alias": ["alias", "link", "dnd-link", "3085a0e285430894940527032f8b26df",
              "640fb0e74195791501fd1ed57b41487f", "a2a266d0498c3104214a47bd64ab0fc8"],
    "move": ["move", "fleur", "size_all"],
    "forbidden": ["not-allowed", "crossed_circle", "forbidden", "circle", "no-drop",
                  "03b6e0fcb3499374a867c041f52298f0"],
    "poof": [],
    "cross": ["crosshair", "cross", "tcross", "cross_reverse", "diamond_cross"],
    "cross2": ["tcross", "cross"],
    "cell": ["cell", "plus"],
    "camera": [], "camera2": [],
    "zoomIn": ["zoom-in", "zoom_in", "f41c0e382c94c0958e07017e42b00462"],
    "zoomOut": ["zoom-out", "zoom_out", "f41c0e382c94c0958e07017e42b00463"],
    "rEW": ["ew-resize", "sb_h_double_arrow", "h_double_arrow", "size_hor", "col-resize", "split_h",
            "14fef782d02440884392942c11205230", "028006030e0e7ebffc7f7070c0600140"],
    "rNS": ["ns-resize", "sb_v_double_arrow", "v_double_arrow", "size_ver", "row-resize", "split_v",
            "2870a09082c103050810ffdffffe0204", "00008160000006810000408080010102"],
    "rNESW": ["nesw-resize", "size_bdiag", "fd_double_arrow"],
    "rNWSE": ["nwse-resize", "size_fdiag", "bd_double_arrow", "c7088f0f3e6c8088236ef8e1e3e70000"],
    "rW": ["w-resize", "left_side"],
    "rE": ["e-resize", "right_side"],
    "rN": ["n-resize", "top_side"],
    "rS": ["s-resize", "bottom_side"],
    "rNE": ["ne-resize", "top_right_corner"],
    "rNW": ["nw-resize", "top_left_corner"],
    "rSE": ["se-resize", "bottom_right_corner"],
    "rSW": ["sw-resize", "bottom_left_corner"],
    "rSquare": ["all-resize", "size_all", "fleur", "move", "all-scroll"],
}

# When a role has no art of its own: other X11 names first, then other roles.
FALLBACK_X11 = {
    "poof": ["no-drop", "dnd-no-drop"],
    "move": ["all-scroll", "all-resize"],
}
FALLBACK_ROLES = {
    "context": ["arrow"], "help": ["arrow"], "busy": ["wait", "arrow"], "wait": ["busy", "arrow"],
    "ibeam": ["arrow"], "ibeamH": ["@rotate:ibeam", "ibeam"],
    "pointing": ["arrow"], "open": ["pointing"], "closed": ["open", "pointing"],
    "countUp": ["pointing"], "countDown": ["pointing"], "countUpDown": ["pointing"],
    "copy": ["arrow"], "alias": ["arrow"], "move": ["rSquare", "arrow"], "forbidden": ["arrow"],
    "poof": ["forbidden", "arrow"],
    "cross": ["cell", "arrow"], "cross2": ["cross", "cell", "arrow"], "cell": ["cross", "arrow"],
    "camera": ["cross", "arrow"], "camera2": ["cross", "arrow"],
    "zoomIn": ["arrow"], "zoomOut": ["zoomIn", "arrow"],
    "rEW": ["arrow"], "rNS": ["arrow"], "rNESW": ["arrow"], "rNWSE": ["arrow"],
    "rW": ["rEW"], "rE": ["rEW"], "rN": ["rNS"], "rS": ["rNS"],
    "rNE": ["rNESW"], "rSW": ["rNESW"], "rNW": ["rNWSE"], "rSE": ["rNWSE"],
    "rSquare": ["move", "arrow"],
}

# ---------------------------------------------------------------------------
# Fetching and unpacking
# ---------------------------------------------------------------------------


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def fetch(dl, cache, update_hashes):
    path = os.path.join(cache, "dl", dl["file"])
    if not os.path.exists(path):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        print(f"  fetch {dl['url']}", flush=True)
        req = urllib.request.Request(dl["url"], headers={"User-Agent": UA})
        with urllib.request.urlopen(req, timeout=300) as r, open(path + ".part", "wb") as f:  # noqa
            shutil.copyfileobj(r, f)
        os.replace(path + ".part", path)
    digest = sha256_file(path)
    if dl.get("sha256"):
        if dl["sha256"] != digest:
            raise SystemExit(f"sha256 mismatch for {dl['file']}: {digest}")
    elif update_hashes:
        dl["sha256"] = digest
    return path


def _safe_member(member, dest):
    try:
        return tarfile.data_filter(member, dest)
    except (tarfile.FilterError, OSError):
        return None  # unsafe or looping link: skip it


def unpack(path, cache, only=None):
    """Unpack an archive once into cache/src/<file>/ and return that directory.
    `only` limits a tarball to members under the given path prefixes."""
    dest = os.path.join(cache, "src", os.path.basename(path))
    marker = os.path.join(dest, ".unpacked")
    if os.path.exists(marker):
        return dest
    shutil.rmtree(dest, ignore_errors=True)
    os.makedirs(dest)
    if zipfile.is_zipfile(path):
        with zipfile.ZipFile(path) as z:
            for info in z.infolist():
                target = os.path.realpath(os.path.join(dest, info.filename))
                if not target.startswith(os.path.realpath(dest) + os.sep) and target != os.path.realpath(dest):
                    raise SystemExit(f"unsafe path in {path}: {info.filename}")
            z.extractall(dest)
    elif tarfile.is_tarfile(path):
        with tarfile.open(path, "r:*") as t:
            members = [m for m in t.getmembers()
                       if not only or any(m.name.lstrip("./").startswith(o) for o in only)]
            t.extractall(dest, members=members, filter=_safe_member)
    else:
        shutil.copy(path, os.path.join(dest, os.path.basename(path)))
    open(marker, "w").close()
    return dest


# ---------------------------------------------------------------------------
# Cursor sources
# ---------------------------------------------------------------------------

def premul_resize(im, size):
    if im.size == size:
        return im
    return im.convert("RGBa").resize(size, Image.LANCZOS).convert("RGBA")


def resolve_entry(directory, name, want_dir=False, depth=0):
    """Find `name` in a theme dir, following real symlinks and the text files
    zip archives leave where symlinks were."""
    p = os.path.join(directory, name)
    if not os.path.lexists(p) or depth > 8:
        return None
    real = os.path.realpath(p)
    if not real.startswith(os.path.realpath(directory) + os.sep):
        # symlink leaving the theme dir: only follow by basename
        return resolve_entry(directory, os.path.basename(os.readlink(p)), want_dir, depth + 1)
    if want_dir and os.path.isdir(real):
        return real
    if os.path.isfile(real):
        size = os.path.getsize(real)
        with open(real, "rb") as f:
            head = f.read(64)
        if not want_dir and head[:4] == b"Xcur":
            return real
        if size < 64:
            try:
                target = head.decode("utf-8").strip()
            except UnicodeDecodeError:
                return None
            if target and "\n" not in target and "/" not in target.strip("./"):
                return resolve_entry(directory, os.path.basename(target), want_dir, depth + 1)
    return None


class XcCursor:
    """An Xcursor file. Units are pixels at nominal size 24."""

    def __init__(self, path=None, sizes=None):
        self.path = path
        if sizes is None:
            sizes = xcursor.parse(open(path, "rb").read())
        # drop sizes whose frame count disagrees with the biggest size
        smax = max(sizes)
        n = len(sizes[smax])
        self.sizes = {s: fr for s, fr in sizes.items() if len(fr) == n}
        self.smax = smax
        big = self.sizes[smax][0]
        k = 24.0 / smax
        self.units = (big.image.size[0] * k, big.image.size[1] * k)
        self.hot = (big.xhot * k, big.yhot * k)
        self.nframes = n

    def native_qs(self):
        out = set()
        for s, fr in self.sizes.items():
            w = fr[0].image.size[0]
            if abs(w - self.units[0] * s / 24.0) < 0.01:
                out.add(s / 24.0)
        return out

    def max_q(self):
        return self.smax / 24.0

    def frames(self, q, allow_svg=None):
        for s, fr in self.sizes.items():
            if abs(s / 24.0 - q) < 1e-6 and abs(fr[0].image.size[0] - self.units[0] * q) < 0.01:
                return [(f.image, f.delay) for f in fr], True
        # resample from the smallest size at least as big, else the biggest
        bigger = sorted(s for s in self.sizes if s / 24.0 >= q)
        s = bigger[0] if bigger else self.smax
        fr = self.sizes[s]
        f = q / (s / 24.0)
        out = []
        for fm in fr:
            w, h = fm.image.size
            out.append((premul_resize(fm.image, (max(1, round(w * f)), max(1, round(h * f)))), fm.delay))
        return out, False


_SVG_DIM = re.compile(r'<svg\b[^>]*>', re.S)


def svg_size(path):
    txt = open(path, encoding="utf-8", errors="replace").read(8192)
    m = _SVG_DIM.search(txt)
    tag = m.group(0) if m else ""

    def attr(name):
        mm = re.search(r'\s%s="\s*([\d.]+)\s*(px)?\s*"' % name, tag)
        return float(mm.group(1)) if mm else None
    w, h = attr("width"), attr("height")
    if w is None or h is None:
        vb = re.search(r'viewBox="\s*[-\d.]+[\s,]+[-\d.]+[\s,]+([\d.]+)[\s,]+([\d.]+)', tag)
        if not vb:
            raise ValueError(f"no size in {path}")
        w, h = float(vb.group(1)), float(vb.group(2))
    return w, h


def render_svg(path, w, h, cache, recolor=None):
    """Render an SVG to exactly w x h pixels with rsvg-convert (disk-cached)."""
    data = open(path, "rb").read()
    if recolor:
        txt = data.decode("utf-8")
        for a, b in recolor:
            txt = txt.replace(a, b)
        data = txt.encode("utf-8")
    key = hashlib.sha256(data + f"|{w}x{h}".encode()).hexdigest()
    out = os.path.join(cache, "render", key[:2], key + ".png")
    if not os.path.exists(out):
        os.makedirs(os.path.dirname(out), exist_ok=True)
        r = subprocess.run(["rsvg-convert", "-w", str(w), "-h", str(h), "-f", "png"],
                           input=data, capture_output=True, check=True)
        part = f"{out}.{os.getpid()}.part"
        with open(part, "wb") as f:
            f.write(r.stdout)
        os.replace(part, out)
    im = Image.open(out).convert("RGBA")
    if im.size != (w, h):
        im = premul_resize(im, (w, h))
    return im


class SvgCursor:
    """One or more SVG frames. `frames_spec` = [(svg path, units per svg unit,
    hot_x_units, hot_y_units, delay_ms)], optional per-pixel-size hinted files."""

    def __init__(self, frames_spec, cache, hinted=None, recolor=None):
        self.spec = frames_spec
        self.cache = cache
        self.hinted = hinted or {}  # {px canvas width: [svg paths per frame]}
        self.recolor = recolor
        p0, k0, hx, hy, _ = frames_spec[0]
        sw, sh = svg_size(p0)
        self.units = (sw * k0, sh * k0)
        self.hot = (hx, hy)
        self.nframes = len(frames_spec)
        self.design_q = 1.0 / k0

    def native_qs(self):
        """Scales where the SVG's own pixel grid lands on whole pixels."""
        qs = {self.design_q, 2 * self.design_q}
        for w in self.hinted:
            qs.add(w / self.units[0])
            qs.add(2 * w / self.units[0])
        return qs

    def max_q(self):
        return 99.0

    def frames(self, q, allow_svg=None):
        w = max(1, round(self.units[0] * q))
        h = max(1, round(self.units[1] * q))
        files = self.hinted.get(w) if abs(self.units[0] * q - w) < 1e-6 else None
        out = []
        for i, (p, k, _, _, d) in enumerate(self.spec):
            src = files[i] if files else p
            out.append((render_svg(src, w, h, self.cache, self.recolor), d))
        return out, bool(files)


class Hybrid:
    """Xcursor bitmaps for the native sizes, SVG for everything else."""

    def __init__(self, xc, svg):
        self.xc, self.svg = xc, svg
        self.units, self.hot, self.nframes = xc.units, xc.hot, xc.nframes

    def native_qs(self):
        return self.xc.native_qs()

    def max_q(self):
        return 99.0

    def frames(self, q, allow_svg=None):
        fr, native = self.xc.frames(q)
        if native:
            return fr, True
        out, _ = self.svg.frames(q)
        if len(out) != self.xc.nframes:
            return fr, False
        return out, False


class Rotated:
    """A cursor turned 90 degrees counter-clockwise (vertical text from the I-beam)."""

    def __init__(self, inner):
        self.inner = inner
        w, h = inner.units
        self.units = (h, w)
        self.hot = (inner.hot[1], w - inner.hot[0])
        self.nframes = inner.nframes

    def native_qs(self):
        return self.inner.native_qs()

    def max_q(self):
        return self.inner.max_q()

    def frames(self, q, allow_svg=None):
        fr, native = self.inner.frames(q)
        return [(im.transpose(Image.Transpose.ROTATE_90), d) for im, d in fr], native


class Theme:
    def __init__(self, cache, xc_dir=None, svg_dir=None, table=None):
        self.cache = cache
        self.xc_dir = xc_dir
        self.svg_dir = svg_dir
        self.table = table  # {name: SvgCursor-factory} for script-built themes
        self._memo = {}

    def lookup(self, name):
        if name in self._memo:
            return self._memo[name]
        cur = None
        xc = None
        if self.xc_dir:
            p = resolve_entry(self.xc_dir, name)
            if p:
                xc = XcCursor(p)
                if not any(f.image.getbbox() for f in xc.sizes[xc.smax]):
                    xc = None
        svg = None
        if self.svg_dir:
            d = resolve_entry(self.svg_dir, name, want_dir=True)
            if d and os.path.exists(os.path.join(d, "metadata.json")):
                meta = json.load(open(os.path.join(d, "metadata.json")))
                spec = []
                for m in meta:
                    k = 24.0 / float(m.get("nominal_size", 24))
                    f = os.path.join(d, m["filename"])
                    if not os.path.exists(f):  # elementary 9.0.0 lists progress-01.svg for progress_01.svg
                        alt = os.path.join(d, m["filename"].replace("-", "_"))
                        f = alt if os.path.exists(alt) else f
                    spec.append((f, k, m["hotspot_x"] * k, m["hotspot_y"] * k, int(m.get("delay", 0))))
                svg = SvgCursor(spec, self.cache)
        if self.table is not None and name in self.table:
            svg = self.table[name]()
        if xc and svg and svg.nframes == xc.nframes and abs(svg.units[0] - xc.units[0]) < 0.6:
            cur = Hybrid(xc, svg)
        else:
            cur = xc or svg
        self._memo[name] = cur
        return cur


# --- script-built themes ----------------------------------------------------

def capitaine_table(src, variant, cache):
    """capitaine-cursors r4: svg/<variant>/<name>(-NN).svg drawn on a 24 px
    canvas, hotspots in config/{static,animated}/<name>.spec, aliases file."""
    table = {}
    svgdir = os.path.join(src, "svg", variant)
    for kind in ("static", "animated"):
        cdir = os.path.join(src, "config", kind)
        for fn in sorted(os.listdir(cdir)):
            if not fn.endswith(".spec"):
                continue
            name = fn[:-5]
            parts = open(os.path.join(cdir, fn)).read().split()
            hx, hy = float(parts[0]), float(parts[1])
            if kind == "static":
                files = [(os.path.join(svgdir, name + ".svg"), 0)]
            else:
                n, delay = int(parts[2]), int(parts[3])
                files = [(os.path.join(svgdir, f"{name}-{i:02d}.svg"), delay) for i in range(n)]
            if not all(os.path.exists(f) for f, _ in files):
                continue
            k = 24.0 / svg_size(files[0][0])[0]
            spec = [(f, k, hx, hy, d) for f, d in files]
            table[name] = (lambda spec=spec: SvgCursor(spec, cache))
    for line in open(os.path.join(src, "cursor-aliases")):
        bits = line.split()
        if len(bits) == 2 and bits[0] not in table and bits[1] in table:
            table[bits[0]] = table[bits[1]]
    return table


def xcgen_table(cfg_dir, img_dir, aliases, cache, recolor=None, svg_ext=".svg"):
    """xcursorgen configs (`size xhot yhot file [delay]`) whose PNGs are rendered
    from SVGs named after them (varlesh themes: foo_32.png <- foo.svg,
    foo_24_24.png <- foo_24.svg)."""
    table = {}
    for fn in sorted(os.listdir(cfg_dir)):
        if not (fn.endswith(".cursor") or fn.endswith(".in")):
            continue
        name = fn.rsplit(".", 1)[0]
        by_size = {}
        for line in open(os.path.join(cfg_dir, fn)):
            bits = line.split()
            if len(bits) < 4:
                continue
            size, hx, hy, f = int(bits[0]), float(bits[1]), float(bits[2]), bits[3]
            delay = int(bits[4]) if len(bits) > 4 else 0
            base = re.sub(r"_\d+\.png$", "", f)
            svg = os.path.join(img_dir, base + svg_ext)
            if not os.path.exists(svg):
                continue
            by_size.setdefault(size, []).append((svg, hx, hy, delay))
        if not by_size:
            continue
        big = max(by_size)
        k = 24.0 / big
        spec = [(svg, 24.0 / svg_size(svg)[0], hx * k, hy * k, d) for svg, hx, hy, d in by_size[big]]
        hinted = {}
        for size, fr in by_size.items():
            if size != big and len(fr) == len(spec):
                hinted[size] = [svg for svg, _, _, _ in fr]
        table[name] = (lambda spec=spec, hinted=hinted: SvgCursor(spec, cache, hinted, recolor))
    if aliases and os.path.exists(aliases):
        for line in open(aliases):
            bits = line.split()
            if len(bits) == 2 and bits[0] not in table and bits[1] in table:
                table[bits[0]] = table[bits[1]]
    return table


class SheetSource:
    """A whole SVG sheet rendered once per scale (Simp1e-style templates)."""

    def __init__(self, path, cache, recolor):
        self.path, self.cache, self.recolor = path, cache, recolor
        self.size = svg_size(path)
        self._memo = {}

    def render(self, q):
        W, H = max(1, round(self.size[0] * q)), max(1, round(self.size[1] * q))
        if (W, H) not in self._memo:
            self._memo = {(W, H): render_svg(self.path, W, H, self.cache, self.recolor)}
        return self._memo[(W, H)], W / self.size[0], H / self.size[1]


class SheetCursor:
    def __init__(self, sheet, frames, delay):
        self.sheet, self.spec, self.delay = sheet, frames, delay
        x, y, w, h, hx, hy = frames[0]
        self.units, self.hot, self.nframes = (w, h), (hx, hy), len(frames)

    def native_qs(self):
        return {1.0, 2.0}

    def max_q(self):
        return 99.0

    def frames(self, q, allow_svg=None):
        im, zx, zy = self.sheet.render(q)
        out = []
        for x, y, w, h, _, _ in self.spec:
            x0, y0 = round(x * zx), round(y * zy)
            out.append((im.crop((x0, y0, x0 + round(w * q), y0 + round(h * q))), self.delay))
        return out, False


def simp1e_table(root, scheme, cache, fps=60):
    """Simp1e (gitlab.com/cursors/simp1e): one template sheet with a `slices`
    layer (one rect per cursor/frame), a `hotspots` layer (circles labelled
    hotspot.<slice>), colours swapped per scheme exactly like
    cursor-generator/generator.sh does with sed."""
    import xml.etree.ElementTree as ET
    INK = "{http://www.inkscape.org/namespaces/inkscape}"
    SVG = "{http://www.w3.org/2000/svg}"

    def kv(path):
        out = []
        for line in open(path):
            line = line.strip()
            if line and not line.startswith("#") and ":" in line:
                k, v = line.split(":", 1)
                out.append((k.strip(), v.strip().rstrip(":")))  # Rose-Pine schemes have "spinner_bg:191724:"
        return out
    tmpl = kv(os.path.join(root, "template_colors.txt"))
    want = dict(kv(os.path.join(root, "src", "color_schemes", scheme + ".txt")))
    recolor = [(v, want[k].upper()) for k, v in tmpl if k not in ("name", "shadow_opacity") and k in want]
    if want.get("shadow_opacity", "0.35") != dict(tmpl).get("shadow_opacity", "0.35"):
        raise SystemExit(f"{scheme}: custom shadow opacity not supported")
    path = os.path.join(root, "src", "templates", "cursors.svg")
    tree = ET.parse(path)
    slices, hots = {}, {}
    for g in tree.getroot().iter(SVG + "g"):
        if g.get(INK + "groupmode") != "layer":
            continue
        label = g.get(INK + "label")
        m = re.match(r"translate\(\s*([-\d.]+)[ ,]+([-\d.]+)\s*\)", g.get("transform", ""))
        tx, ty = (float(m.group(1)), float(m.group(2))) if m else (0.0, 0.0)
        if label == "slices":
            for r in g.iter(SVG + "rect"):
                name = r.get(INK + "label") or r.get("id")
                slices[name] = (float(r.get("x")) + tx, float(r.get("y")) + ty, float(r.get("width")), float(r.get("height")))
        elif label == "hotspots":
            for c in g.iter(SVG + "circle"):
                name = c.get(INK + "label") or c.get("id")
                if name.startswith("hotspot."):
                    hots[name[8:]] = (float(c.get("cx")) + tx - 0.1, float(c.get("cy")) + ty - 0.1)
    sheet = SheetSource(path, cache, recolor)
    groups = {}
    for name, (x, y, w, h) in slices.items():
        if name not in hots:
            continue
        m = re.match(r"(.*)_(\d{4})$", name)
        base, frame = (m.group(1), int(m.group(2))) if m else (name, 0)
        hx, hy = hots[name]
        groups.setdefault(base, []).append((frame, (x, y, w, h, hx - x, hy - y)))
    table = {}
    delay = round(1000.0 / fps)
    for base, fr in groups.items():
        fr = [f for _, f in sorted(fr)]
        table[base] = (lambda fr=fr: SheetCursor(sheet, fr, delay if len(fr) > 1 else 0))
    for line in open(os.path.join(root, "names.txt")):
        bits = line.split()
        if not bits or bits[0].startswith("#") or bits[0] not in table:
            continue
        for alias in bits[1:]:
            table.setdefault(alias, table[bits[0]])
    return table


def pngs_table(cfg_dir):
    """xcursorgen configs next to ready-made PNGs (Vanilla-DMZ): each name is
    assembled in memory exactly like xcursorgen would."""
    table = {}
    for fn in sorted(os.listdir(cfg_dir)):
        if not fn.endswith(".in"):
            continue
        sizes = {}
        for line in open(os.path.join(cfg_dir, fn)):
            bits = line.split()
            if len(bits) < 4 or bits[0].startswith("#"):
                continue
            png = os.path.join(cfg_dir, bits[3])
            if not os.path.exists(png):
                continue
            im = Image.open(png).convert("RGBA")
            sizes.setdefault(int(bits[0]), []).append(
                xcursor.Frame(int(bits[0]), im, int(bits[1]), int(bits[2]), int(bits[4]) if len(bits) > 4 else 0))
        if sizes:
            table[fn[:-3]] = (lambda sizes=sizes: XcCursor(sizes=sizes))
    return table


# ---------------------------------------------------------------------------
# Building one pack
# ---------------------------------------------------------------------------

def solid_bbox(im, thr=128):
    return im.getchannel("A").point(lambda a: 255 if a > thr else 0).getbbox()


def png_bytes(im):
    buf = io.BytesIO()
    im.save(buf, "PNG", optimize=True)
    return buf.getvalue()


def decimate(frames):
    """<= 24 frames, keeping the total duration: merge every k frames."""
    n = len(frames)
    if n <= MAX_FRAMES:
        return list(range(n)), [d for _, d in frames]
    k = math.ceil(n / MAX_FRAMES)
    idx = list(range(0, n, k))
    delays = [sum(frames[j][1] for j in range(i, min(i + k, n))) for i in idx]
    return idx, delays


def choose_scale(arrow, target=TARGET_ARROW_H):
    """Points per unit. Snap to a native bitmap size when one is close enough."""
    q = min(arrow.max_q(), 4.0)
    fr, _ = arrow.frames(q)
    bb = solid_bbox(fr[0][0])
    h_units = (bb[3] - bb[1]) / q
    ideal = target / h_units
    natives = sorted(arrow.native_qs())
    best = None
    for p in natives:
        if any(abs(2 * p - x) < 1e-6 for x in natives):
            err = abs(math.log(p / ideal))
            if err <= math.log(SNAP_BOTH) and (best is None or err < best[0]):
                best = (err, p, "native 1x+2x")
    if best is None:
        for p in natives:
            err = abs(math.log(p / ideal))
            if err <= math.log(SNAP_ONE) and (best is None or err < best[0]):
                best = (err, p, "native 1x")
    if best is None:
        p = round(ideal * 24) / 24
        best = (abs(math.log(p / ideal)), p, "resampled")
    return best[1], best[2], h_units


def build_cursor_entry(cur, P, sharp5):
    """Render all representations for one cursor; return (cape dict, preview images)."""
    Wp = max(1, math.ceil(cur.units[0] * P - 0.02))
    Hp = max(1, math.ceil(cur.units[1] * P - 0.02))
    scales = [s for s in SCALES if s != 5 or sharp5(cur, P)]
    reps = {}
    for s in scales:
        fr, _native = cur.frames(P * s)
        reps[s] = fr
    counts = {len(v) for v in reps.values()}
    if len(counts) != 1:
        # disagreeing frame counts across sizes: resample everything from the biggest
        n = cur.nframes
        for s in scales:
            fr, _ = cur.frames(P * s)
            if len(fr) != n:
                raise ValueError("inconsistent frame counts")
            reps[s] = fr
    base = reps[scales[-1]] if len(reps[1]) != len(reps[scales[-1]]) else reps[1]
    idx, delays = decimate(base)
    nf = len(idx)
    images = []
    previews = {}
    for s in scales:
        cw, ch = Wp * s, Hp * s
        strip = Image.new("RGBA", (cw, ch * nf), (0, 0, 0, 0))
        for j, i in enumerate(idx):
            im = reps[s][i][0]
            if im.size[0] > cw or im.size[1] > ch:
                im = im.crop((0, 0, min(cw, im.size[0]), min(ch, im.size[1])))
            strip.paste(im, (0, j * ch))
        images.append(png_bytes(strip))
        if s == 2:
            previews = [strip.crop((0, j * ch, cw, (j + 1) * ch)) for j in range(nf)]
    hx = min(max(cur.hot[0] * P, 0.0), Wp - 0.01)
    hy = min(max(cur.hot[1] * P, 0.0), Hp - 0.01)
    total = sum(delays) / 1000.0
    entry = {
        "FrameCount": nf,
        "FrameDuration": (total / nf if total > 0 else 0.05) if nf > 1 else 1.0,
        "HotSpotX": round(hx, 3),
        "HotSpotY": round(hy, 3),
        "PointsWide": float(Wp),
        "PointsHigh": float(Hp),
        "Representations": images,
    }
    return entry, previews


def _sig(cur):
    im = cur.frames(2.0)[0][0][0]
    return hashlib.sha1(im.tobytes()).hexdigest()


# Some themes link fleur/move/size_all to the grabbing hand; for the four-way
# roles skip any candidate that is just one of the hands.
NOT_A_HAND = {"move", "rSquare"}


def pick_cursors(theme, roles):
    """role id -> (cursor, own: bool, how)"""
    chosen = {}
    order = sorted(roles, key=lambda r: r["id"] in NOT_A_HAND)
    for r in order:
        rid = r["id"]
        hands = {_sig(chosen[h][0]) for h in ("open", "closed", "pointing") if h in chosen} if rid in NOT_A_HAND else set()
        for n in ROLE_X11.get(rid, []):
            c = theme.lookup(n)
            if c and (not hands or _sig(c) not in hands):
                chosen[rid] = (c, True, n)
                break
    for rid in [r["id"] for r in roles]:
        if rid in chosen:
            continue
        for n in FALLBACK_X11.get(rid, []):
            c = theme.lookup(n)
            if c:
                chosen[rid] = (c, False, n)
                break
    for _ in range(3):
        for r in roles:
            rid = r["id"]
            if rid in chosen:
                continue
            for fb in FALLBACK_ROLES.get(rid, ["arrow"]):
                if fb.startswith("@rotate:"):
                    src = fb.split(":", 1)[1]
                    if src in chosen and chosen[src][1]:
                        chosen[rid] = (Rotated(chosen[src][0]), False, "rotated " + src)
                        break
                elif fb in chosen:
                    chosen[rid] = (chosen[fb][0], False, fb)
                    break
    return chosen


def classify_tone(images):
    """light / dark / color from the fill of the arrow and hand (interior pixels,
    so outlines and shadows do not count)."""
    from PIL import ImageFilter
    px = []
    for im in images:
        a = im.getchannel("A").point(lambda v: 255 if v > 220 else 0)
        inner = a.filter(ImageFilter.MinFilter(5))
        rgb = im.convert("RGB")
        for (r, g, b), m in zip(rgb.getdata(), inner.getdata()):
            if m:
                px.append((r, g, b))
    if not px:
        return "light"
    lum = sum(0.2126 * r + 0.7152 * g + 0.0722 * b for r, g, b in px) / len(px) / 255
    sat = sum((max(p) - min(p)) / 255 for p in px) / len(px)
    if sat > 0.25:
        return "color"
    return "light" if lum > 0.5 else "dark"


def preview_strip(cells, cell=96):
    out = Image.new("RGBA", (cell * len(cells), cell), (0, 0, 0, 0))
    for i, im in enumerate(cells):
        bb = im.getbbox() or (0, 0, im.size[0], im.size[1])
        im = im.crop(bb)
        if im.size[0] > cell - 8 or im.size[1] > cell - 8:
            f = (cell - 8) / max(im.size)
            im = premul_resize(im, (max(1, round(im.size[0] * f)), max(1, round(im.size[1] * f))))
        out.paste(im, (i * cell + (cell - im.size[0]) // 2, (cell - im.size[1]) // 2), im)
    return out


def preview_grid(cells, cols=8, cell=96):
    rows = math.ceil(len(cells) / cols)
    out = Image.new("RGBA", (cols * cell, rows * cell), (0, 0, 0, 0))
    for i, im in enumerate(cells):
        sub = preview_strip([im], cell)
        out.paste(sub, ((i % cols) * cell, (i // cols) * cell), sub)
    return out


def make_theme(fam, var, cache, src_dirs):
    def path(rel):
        if rel is None:
            return None
        arch, _, inner = rel.partition(":")
        base = src_dirs[arch]
        p = os.path.join(base, inner)
        if not os.path.exists(p):
            raise SystemExit(f"{var['id']}: missing {rel}")
        return p
    kind = var.get("kind", "xcursor")
    if kind == "xcursor":
        return Theme(cache, xc_dir=path(var.get("xcursor")), svg_dir=path(var.get("svg")))
    if kind == "svg":
        return Theme(cache, svg_dir=path(var["svg"]))
    if kind == "capitaine":
        return Theme(cache, table=capitaine_table(path(var["src"]), var["variant"], cache))
    if kind == "pngs":
        return Theme(cache, table=pngs_table(path(var["config"])))
    if kind == "simp1e":
        return Theme(cache, table=simp1e_table(path(var["root"]), var["scheme"], cache))
    if kind == "xcgen":
        recolor = [tuple(x) for x in var.get("recolor", [])] or None
        return Theme(cache, table=xcgen_table(path(var["config"]), path(var["images"]),
                                              path(var.get("aliases")), cache, recolor,
                                              var.get("svg_ext", ".svg")))
    raise SystemExit(f"unknown kind {kind}")


def build_pack(args):
    fam, var, cache, src_dirs, roles = args
    pid = var["id"]
    theme = make_theme(fam, var, cache, src_dirs)
    chosen = pick_cursors(theme, roles)
    missing = [r["id"] for r in roles if r["id"] not in chosen]
    if "arrow" not in chosen or missing:
        return {"id": pid, "error": f"missing roles {missing}"}
    arrow = chosen["arrow"][0]
    P, how, h_units = choose_scale(arrow, var.get("target", TARGET_ARROW_H))

    def sharp5(cur, P):
        return cur.max_q() >= 5 * P * 0.9

    cursors = {}
    previews = {}
    done = {}
    for r in roles:
        cur = chosen[r["id"]][0]
        key = id(cur)
        if key not in done:
            done[key] = build_cursor_entry(cur, P, sharp5)
        entry, pv = done[key]
        previews[r["id"]] = pv
        for n in r["names"]:
            cursors[n] = entry
    title = var.get("title")
    if not title:
        base = fam["title"]
        rest = var["name"][len(base):] if var["name"].startswith(base.lower()) else None
        if rest is None:
            title = " ".join(w[:1].upper() + w[1:] for w in var["name"].split())
        else:
            title = (base + " " + " ".join(w[:1].upper() + w[1:] for w in rest.split())).strip()
    cape = {
        "Author": fam["author"],
        "CapeName": title,
        "CapeVersion": 1.0,
        "Cloud": False,
        "HiDPI": True,
        "Identifier": "com.lou15.cursormania.pack." + pid,
        "MinimumVersion": 2.0,
        "Version": 2.0,
        "Cursors": cursors,
    }
    data = plistlib.dumps(cape, fmt=plistlib.FMT_BINARY, sort_keys=True)
    with open(os.path.join(OUT, pid + ".cape"), "wb") as f:
        f.write(data)

    def first(rid, mid=False):
        pv = previews[rid]
        return pv[len(pv) // 3] if mid and len(pv) > 1 else pv[0]
    strip = preview_strip([first("arrow"), first("pointing"), first("ibeam"), first("wait", True), first("closed")])
    strip.save(os.path.join(OUT, "previews", pid + ".png"), optimize=True)
    grid = preview_grid([first(r["id"], r["id"] in ("wait", "busy")) for r in roles])
    grid.save(os.path.join(OUT, "previews", pid + "-all.png"), optimize=True)

    fallbacks = [r["id"] for r in roles if not chosen[r["id"]][1]]
    fallback_how = {r["id"]: chosen[r["id"]][2] for r in roles if not chosen[r["id"]][1]}
    animated = any(e["FrameCount"] > 1 for e in cursors.values())
    return {
        "id": pid,
        "name": var["name"],
        "family": fam["family"],
        "author": fam["author"],
        "license": fam["license"],
        "source": fam["source"],
        "version": fam["version"],
        "file": f"packs/{pid}.cape",
        "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(),
        "preview": f"packs/previews/{pid}.png",
        "sheet": f"packs/previews/{pid}-all.png",
        # drawn by the app itself: CursorMania --render-pack-cards site/public/packs
        "card": f"packs/previews/{pid}-card.png",
        "animated": animated,
        "tone": var.get("tone") or classify_tone([first("arrow"), first("pointing"), first("closed")]),
        "roles": len(roles) - len(fallbacks),
        "fallbacks": fallbacks,
        "_fallback_how": fallback_how,
        "_scale": {"points_per_unit": P, "snap": how, "arrow_units": round(h_units, 2),
                   "arrow_points": round(h_units * P, 2)},
    }


# ---------------------------------------------------------------------------
# Verification
# ---------------------------------------------------------------------------

def verify_cape(path, roles):
    problems = []
    cape = plistlib.load(open(path, "rb"))
    for k in ("Author", "CapeName", "CapeVersion", "Cloud", "HiDPI", "Identifier", "MinimumVersion", "Version", "Cursors"):
        if k not in cape:
            problems.append(f"missing {k}")
    want = {n for r in roles for n in r["names"]}
    have = set(cape["Cursors"])
    if want != have:
        problems.append(f"names differ: missing {sorted(want - have)} extra {sorted(have - want)}")
    for n, c in cape["Cursors"].items():
        fc = c["FrameCount"]
        if not 1 <= fc <= MAX_FRAMES:
            problems.append(f"{n}: FrameCount {fc}")
        if fc > 1 and not 0 < c["FrameDuration"] < 2:
            problems.append(f"{n}: FrameDuration {c['FrameDuration']}")
        W, H = c["PointsWide"], c["PointsHigh"]
        if not (0 <= c["HotSpotX"] < W and 0 <= c["HotSpotY"] < H):
            problems.append(f"{n}: hotspot outside")
        reps = c["Representations"]
        if len(reps) < 2:
            problems.append(f"{n}: {len(reps)} reps")
        seen_scales = []
        for rep in reps:
            im = Image.open(io.BytesIO(rep))
            im.load()
            s = im.size[0] / W
            seen_scales.append(s)
            if abs(s - round(s)) > 1e-6 or im.size != (round(W * s), round(H * s * fc)):
                problems.append(f"{n}: rep {im.size} for {W}x{H}x{fc}")
            if im.getbbox() is None:
                problems.append(f"{n}: empty rep")
        if seen_scales[:2] != [1.0, 2.0]:
            problems.append(f"{n}: scales {seen_scales}")
    return problems


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def write_docs(sources, packs):
    lic_dir = os.path.join(OUT, "licenses")
    lines = ["# Cursor pack sources", "",
             "Every pack in this folder is converted from an open-source X11/SVG cursor theme by",
             "`Tools/packs/build.py` in the CursorMania repository (github.com/Louistuis/cursormania),",
             "which downloads the exact upstream release or commit listed below, checks its sha256",
             "(pinned in `Tools/packs/sources.json`) and turns it into Mousecape `.cape` files.",
             "The upstream link at that version plus the build script are the corresponding source.",
             "Licence texts are in `licenses/`.", "",
             "| family | packs | version | licence | author | upstream |",
             "| --- | --- | --- | --- | --- | --- |"]
    by_fam = {}
    for p in packs:
        by_fam.setdefault(p["family"], []).append(p)
    for fam in sources["families"]:
        ps = by_fam.get(fam["family"])
        if not ps:
            continue
        lines.append(f"| {fam['title']} | {', '.join(p['name'] for p in ps)} | {fam['version']} | "
                     f"{fam['license']} ([text](licenses/{fam['family']}.txt)) | {fam['author']} | "
                     f"[{fam['source']}]({fam['source_at']}) |")
    lines += ["", "Notes:", ""]
    for fam in sources["families"]:
        if fam.get("notes") and fam["family"] in by_fam:
            lines.append(f"- {fam['title']}: {fam['notes']}")
    lines.append("")
    open(os.path.join(OUT, "SOURCES.md"), "w").write("\n".join(lines))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", default=os.environ.get("CURSORMANIA_PACKS_CACHE",
                                                      os.path.expanduser("~/.cache/cursormania-packs")))
    ap.add_argument("--only", help="comma-separated family ids")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    ap.add_argument("--verify", action="store_true", help="only verify the existing output")
    ap.add_argument("--update-hashes", action="store_true", help="record sha256 of new downloads in sources.json")
    args = ap.parse_args()

    roles = load_roles()
    src_path = os.path.join(HERE, "sources.json")
    sources = json.load(open(src_path))
    os.makedirs(os.path.join(OUT, "previews"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "licenses"), exist_ok=True)

    if args.verify:
        idx = json.load(open(os.path.join(OUT, "index.json")))
        bad = 0
        for p in idx["packs"]:
            path = os.path.join(OUT, p["id"] + ".cape")
            probs = verify_cape(path, roles)
            data = open(path, "rb").read()
            if hashlib.sha256(data).hexdigest() != p["sha256"] or len(data) != p["bytes"]:
                probs.append("sha256/bytes mismatch with index")
            for k in ("preview", "sheet"):
                if not os.path.exists(os.path.join(OUT, "..", p[k])):
                    probs.append(f"missing {k}")
            if probs:
                bad += 1
                print(p["id"], probs[:5])
        print(f"verified {len(idx['packs'])} packs, {bad} with problems")
        sys.exit(1 if bad else 0)

    only = set(args.only.split(",")) if args.only else None
    jobs = []
    for fam in sources["families"]:
        if fam.get("skip") or (only and fam["family"] not in only):
            continue
        print(f"{fam['family']}: {fam['version']}", flush=True)
        src_dirs = {}
        for dl in fam["downloads"]:
            path = fetch(dl, args.cache, args.update_hashes)
            src_dirs[dl["file"]] = unpack(path, args.cache, dl.get("only"))
        # licence text
        texts = []
        for lf in fam["license_files"]:
            arch, _, inner = lf.partition(":")
            p = os.path.join(src_dirs[arch], inner) if inner else os.path.join(src_dirs[arch], os.path.basename(arch))
            texts.append(f"==> {os.path.basename(p)} (from {fam['source']} at {fam['version']}) <==\n\n"
                         + open(p, encoding="utf-8", errors="replace").read().strip() + "\n")
        header = (f"{fam['title']} cursors by {fam['author']}\nLicence: {fam['license']}\n"
                  f"Upstream: {fam['source_at']}\n"
                  "Converted to macOS .cape files by CursorMania's Tools/packs/build.py: the upstream\n"
                  "images are rendered or resized, re-encoded as PNG and assigned to macOS cursor\n"
                  "names; roles a theme has no image for reuse another of its images (rotated, for\n"
                  "vertical text), as listed under \"fallbacks\" in index.json. Nothing is redrawn.\n\n")
        open(os.path.join(OUT, "licenses", fam["family"] + ".txt"), "w").write(header + "\n".join(texts))
        for var in fam["variants"]:
            if var.get("skip"):
                continue
            jobs.append((fam, var, args.cache, src_dirs, roles))
    if args.update_hashes:
        with open(src_path, "w") as f:
            json.dump(sources, f, indent=2, ensure_ascii=False)
            f.write("\n")

    results = []
    with ProcessPoolExecutor(max_workers=args.jobs) as ex:
        for res in ex.map(build_pack, jobs):
            if "error" in res:
                print(f"  FAIL {res['id']}: {res['error']}", flush=True)
                continue
            print(f"  {res['id']}: {res['bytes'] / 1e6:.2f} MB, {res['roles']} roles, scale {res['_scale']}", flush=True)
            results.append(res)

    # merge with packs from families not rebuilt this run
    idx_path = os.path.join(OUT, "index.json")
    keep = []
    if only and os.path.exists(idx_path):
        keep = [p for p in json.load(open(idx_path))["packs"] if p["family"] not in only]
    report_path = os.path.join(args.cache, "build-report.json")
    report = json.load(open(report_path)) if (only and os.path.exists(report_path)) else {}
    for r in results:
        report[r["id"]] = {"fallbacks": r.pop("_fallback_how"), "scale": r.pop("_scale")}
    json.dump(report, open(report_path, "w"), indent=1)

    order = {}
    for fi, fam in enumerate(sources["families"]):
        for vi, var in enumerate(fam["variants"]):
            order[var["id"]] = (fi, vi)
    packs = sorted(keep + results, key=lambda p: order.get(p["id"], (999, 0)))
    packs = [p for p in packs if p["id"] in order]
    index = {"version": 1,
             "generated": datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"),
             "packs": packs}
    with open(idx_path, "w") as f:
        json.dump(index, f, indent=1, ensure_ascii=False)
        f.write("\n")
    write_docs(sources, packs)
    if not only:  # full build: drop outputs of packs/families no longer listed
        keep_files = {p["id"] + ".cape" for p in packs}
        keep_prev = {f"{p['id']}{x}.png" for p in packs for x in ("", "-all")}
        keep_lic = {p["family"] + ".txt" for p in packs}
        for d, keepset, ext in ((OUT, keep_files, ".cape"), (os.path.join(OUT, "previews"), keep_prev, ".png"),
                                (os.path.join(OUT, "licenses"), keep_lic, ".txt")):
            for fn in os.listdir(d):
                if fn.endswith(ext) and fn not in keepset:
                    os.remove(os.path.join(d, fn))
                    print(f"  removed stale {fn}")
    total = sum(p["bytes"] for p in packs)
    print(f"{len(packs)} packs, {total / 1e6:.1f} MB of capes")


if __name__ == "__main__":
    main()
