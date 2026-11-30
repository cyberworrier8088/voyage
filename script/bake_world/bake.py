"""Bake an island spec's ground into a half-resolution height map.

height.png channels: R = ground height, G = ground class index, B = land mask.
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi


def _hex(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.float32)


def map_rect(voyage, spec):
    """Where the region's art sits on the Voyage map, in map units, plus its draw layer."""
    if "mapRect" in spec:
        return spec["mapRect"]
    states = json.loads((Path(voyage) / "app/assets/data/map_states.json").read_text())
    return next(s for s in states if s["id"] == spec["region"])["art"]


class Region:
    """Art and terrain data for one Voyage region, in art pixel coordinates."""

    def __init__(self, voyage, spec):
        self.voyage = Path(voyage)
        self.art = Image.open(self.voyage / spec["art"]).convert("RGBA")
        self.W, self.H = self.art.size
        rect = map_rect(voyage, spec)
        self.scale = self.W / rect["width"]
        self.origin = (rect["x"], rect["y"])
        self.layer = rect["layer"]
        terrain = json.loads((self.voyage / "app/assets/data/map_terrain.json").read_text())
        self.terrain = terrain.get(str(spec.get("region")), {"obstacles": []})

    def to_art(self, p):
        return ((p[0] - self.origin[0]) * self.scale, (p[1] - self.origin[1]) * self.scale)

    def shape_mask(self, shapes):
        img = Image.new("L", (self.W, self.H), 0)
        d = ImageDraw.Draw(img)
        for s in shapes:
            if "ellipse" in s:
                cx, cy, rx, ry = s["ellipse"]
                d.ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=255)
            elif "poly" in s:
                d.polygon([tuple(q) for q in s["poly"]], fill=255)
            elif "rect" in s:
                d.rectangle(s["rect"], fill=255)
            elif "obstacle" in s:
                o = self.terrain["obstacles"][s["obstacle"]]
                sub = Image.new("L", (self.W, self.H), 0)
                ImageDraw.Draw(sub).polygon([self.to_art(q) for q in o["silhouette"]], fill=255)
                cut = int((o["base"] - self.origin[1]) * self.scale - s.get("above", 0))
                arr = np.asarray(sub).copy()
                arr[max(cut, 0):, :] = 0
                img.paste(255, mask=Image.fromarray(arr))
                d = ImageDraw.Draw(img)
            elif "footprint" in s:
                o = self.terrain["obstacles"][s["footprint"]]
                pts = [self.to_art(q) for q in o["footprint"]]
                cx, cy = np.mean([p[0] for p in pts]), np.mean([p[1] for p in pts])
                d.ellipse([cx - s["rx"], cy - s["ry"], cx + s["rx"], cy + s["ry"]], fill=255)
            else:
                raise ValueError(f"unknown shape {s}")
        return np.asarray(img) > 0


def _norm_blur(values, mask, sigma):
    m = mask.astype(np.float32)
    return ndi.gaussian_filter(np.where(mask, values, 0), sigma) / np.maximum(ndi.gaussian_filter(m, sigma), 1e-3)


def ground_arrays(spec, voyage):
    """Full art resolution ground for one region: mask, class index, height, art alpha and RGB."""
    region = Region(voyage, spec)
    W, H = region.W, region.H
    a = np.asarray(region.art).astype(np.float32)
    rgb, alpha = a[..., :3], a[..., 3]
    g = spec["ground"]
    classes = g["classes"]
    names = [c["name"] for c in classes]

    dist = np.stack([
        np.min([np.linalg.norm(rgb - _hex(h), axis=-1) for h in c["colors"]], axis=0) if c.get("colors")
        else np.full(alpha.shape, 1e9, np.float32)
        for c in classes
    ])
    match = np.stack([dist[i] < c.get("tol", 32) for i, c in enumerate(classes)]) & (alpha > 128)

    m = g.get("mask", {})
    if m.get("source", "colors") == "colors":
        ground = match.any(0)
    else:
        ground = alpha > 128
        skirt = m.get("skirt", 0)
        if skirt:
            below = np.zeros_like(ground)
            below[:-skirt] = ground[skirt:]
            ground &= below
    ground &= ~region.shape_mask(m.get("exclude", []))
    if m.get("close", 5):
        ground = ndi.binary_closing(ground, iterations=m.get("close", 5))
    ground = ndi.binary_fill_holes(ground)
    lab, n = ndi.label(ground)
    if n:
        sizes = ndi.sum(ground, lab, range(1, n + 1))
        keep = [i + 1 for i, s in enumerate(sizes) if s >= m.get("minArea", 3000)]
        ground = np.isin(lab, keep)
    includes = m.get("include", [])
    ground |= region.shape_mask(includes)
    if m.get("open", 4):
        ground = ndi.binary_opening(ground, iterations=m.get("open", 4))
    ground = ndi.binary_fill_holes(ground)
    ground &= ~region.shape_mask(m.get("cut", []))

    cls = np.where(match.any(0), np.argmin(np.where(match, dist, 1e9), axis=0), -1)
    cls = np.where(ground, cls, -1)
    if (cls >= 0).any():
        idx = ndi.distance_transform_edt(cls < 0, return_distances=False, return_indices=True)
        cls = cls[idx[0], idx[1]]
    else:
        cls = np.zeros_like(cls)
    for s in includes + g.get("overrides", []):
        if "class" in s:
            cls[region.shape_mask([s])] = names.index(s["class"])

    onehot = np.stack([ndi.gaussian_filter(((cls == i) & ground).astype(np.float32), 2) for i in range(len(classes))])
    cls = np.argmax(onehot, axis=0)

    hcfg = g.get("height", {})
    levels = np.array([c.get("level", 0.0) for c in classes], np.float32)[cls]
    hs = _norm_blur(levels, ground, hcfg.get("blur", 22))
    lo, hi = hcfg.get("lo", 0.2), hcfg.get("hi", 0.8)
    t = np.clip((hs - lo) / max(hi - lo, 1e-3), 0, 1) ** hcfg.get("gamma", 1.2)
    height = hcfg.get("min", 4) + (hcfg.get("max", 50) - hcfg.get("min", 4)) * t
    height = np.where(ground, height, 0)
    return {"region": region, "ground": ground, "cls": cls, "height": height, "alpha": alpha > 128, "rgb": rgb}


def write_height(out, height, cls, ground):
    Image.fromarray(np.stack([np.clip(np.round(height), 0, 255), cls, ground * 255], -1).astype(np.uint8), "RGB").save(out / "height.png")


def write_preview(out, rgb, cls, ground, height):
    tints = np.array([[220, 70, 70], [70, 200, 90], [70, 120, 230], [230, 200, 60], [200, 90, 220], [60, 210, 210]], np.float32)
    prev = rgb * 0.45 + 255 * 0.55
    over = tints[cls % len(tints)] * (0.5 + 0.5 * (height / max(height.max(), 1)))[..., None]
    prev = np.where(ground[..., None], prev * 0.35 + over * 0.65, prev)
    Image.fromarray(prev.clip(0, 255).astype(np.uint8)).save(out / "preview.png")


def bake(spec, voyage, out_dir):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    g = ground_arrays(spec, voyage)
    ground, cls, height = g["ground"], g["cls"], g["height"]
    H, W = ground.shape
    hw, hh = W // 2, H // 2
    r = np.asarray(Image.fromarray(height.astype(np.float32)).resize((hw, hh), Image.BILINEAR))
    b = np.asarray(Image.fromarray((ground * 255.0).astype(np.float32)).resize((hw, hh), Image.BILINEAR))
    gch = np.asarray(Image.fromarray(cls.astype(np.uint8)).resize((hw, hh), Image.NEAREST))
    write_height(out, r, gch, b / 255)
    write_preview(out, g["rgb"], cls, ground, height)
    return {"ground_px": int(ground.sum()), "max_height": float(height.max()), "size": [W, H]}


def bake_world(world, specs, voyage, out_dir):
    """Paste each region's ground onto one half-resolution grid covering the whole map.

    specs are in draw order (back to front); each region's class indices are offset by
    the classes of the regions before it in specs. Returns per-region class offsets.
    """
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    S = world["scale"]
    gw, gh = int(world["size"][0] * S / 2), int(world["size"][1] * S / 2)
    ground = np.zeros((gh, gw), bool)
    opaque = np.zeros((gh, gw), bool)
    height = np.zeros((gh, gw), np.float32)
    cls = np.zeros((gh, gw), np.int32)
    rid = np.full((gh, gw), -1, np.int32)
    rgb = np.full((gh, gw, 3), 40, np.float32)
    offsets, offset = [], 0
    for ri, spec in enumerate(specs):
        g = ground_arrays(spec, voyage)
        reg = g["region"]
        H, W = g["ground"].shape
        x0, y0 = reg.origin
        i0, j0 = max(0, int(x0 * S / 2)), max(0, int(y0 * S / 2))
        i1, j1 = min(gw, int((x0 + W / reg.scale) * S / 2) + 2), min(gh, int((y0 + H / reg.scale) * S / 2) + 2)
        jj, ii = np.mgrid[j0:j1, i0:i1]
        ax = np.floor(((ii * 2 + 1) / S - x0) * reg.scale).astype(int)
        ay = np.floor(((jj * 2 + 1) / S - y0) * reg.scale).astype(int)
        inside = (ax >= 0) & (ay >= 0) & (ax < W) & (ay < H)
        ax, ay = ax.clip(0, W - 1), ay.clip(0, H - 1)
        land = inside & g["ground"][ay, ax]
        art = inside & g["alpha"][ay, ax]
        win = (slice(j0, j1), slice(i0, i1))
        # Ground of earlier regions under this region's art is hidden in the map, so it takes this region's class.
        take = land | (art & ground[win])
        if g["ground"].any():
            ny, nx = ndi.distance_transform_edt(~g["ground"], return_distances=False, return_indices=True)
            sy, sx = ny[ay, ax], nx[ay, ax]
            height[win] = np.where(take, g["height"][sy, sx], height[win])
            cls[win] = np.where(take, g["cls"][sy, sx] + offset, cls[win])
            rid[win] = np.where(take, ri, rid[win])
        opaque[win] |= art
        rgb[win] = np.where(art[..., None], g["rgb"][ay, ax], rgb[win])
        ground[win] |= land
        offsets.append(offset)
        offset += len(spec["ground"]["classes"])

    seams = ndi.binary_closing(ground, iterations=world.get("close", 6)) & ndi.binary_dilation(opaque, iterations=2) & ~ground
    fills = Image.new("L", (gw, gh), 0)
    for s in world.get("fill", []):
        x0, y0, x1, y1 = [c * S / 2 for c in s["rect"]]
        ImageDraw.Draw(fills).rectangle([x0, y0, x1, y1], fill=255)
    seams |= (np.asarray(fills) > 0) & ~ground
    ground |= seams

    bridge_cls = offset
    bmask = Image.new("L", (gw, gh), 0)
    d = ImageDraw.Draw(bmask)
    spans = []
    for b in world.get("bridges", []):
        (ax0, ay0), (ax1, ay1) = b["from"], b["to"]
        d.line([(ax0 * S / 2, ay0 * S / 2), (ax1 * S / 2, ay1 * S / 2)], fill=255, width=int(round(b["width"] * S / 2)))
        ts = np.linspace(0, 1, 200)
        wet = ts[~ground[np.clip(((ay0 + (ay1 - ay0) * ts) * S / 2).astype(int), 0, gh - 1),
                         np.clip(((ax0 + (ax1 - ax0) * ts) * S / 2).astype(int), 0, gw - 1)]]
        spans.append([float(wet.min()), float(wet.max())] if wet.size else [0.0, 1.0])
    bridge = (np.asarray(bmask) > 0) & ~ground

    idx = ndi.distance_transform_edt(~(ground & ~seams), return_distances=False, return_indices=True)
    fill = seams
    cls = np.where(fill, cls[idx[0], idx[1]], cls)
    height = np.where(fill, height[idx[0], idx[1]], height)
    rid = np.where(fill, rid[idx[0], idx[1]], rid)

    ground |= bridge
    cls[bridge] = bridge_cls
    height[bridge] = world.get("bridgeHeight", 8)
    rid[bridge] = len(specs)

    border = np.zeros_like(ground)
    border[:, 1:] |= (rid[:, 1:] != rid[:, :-1]) & ground[:, 1:] & ground[:, :-1]
    border[1:, :] |= (rid[1:, :] != rid[:-1, :]) & ground[1:, :] & ground[:-1, :]
    near = (ndi.distance_transform_edt(~border) < world.get("blend", 10)) & ground
    height = np.where(near, _norm_blur(height, ground, world.get("blend", 10) / 2), height)

    lab, n = ndi.label(ground)
    sizes = sorted((int(s) for s in ndi.sum(ground, lab, range(1, n + 1))), reverse=True)
    write_height(out, height, cls, ground)
    write_preview(out, rgb, cls, ground, height)
    return {"offsets": offsets, "bridge_class": bridge_cls, "bridge_spans": spans, "components": sizes, "size": [gw * 2, gh * 2]}


def bake_sprites(voyage, out_dir):
    """Five facings (south..north) x [still + 4 walk frames], 32x48 each, hard alpha."""
    voyage, out = Path(voyage), Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    fw, fh = 32, 48
    names = ["south", "southwest", "west", "northwest", "north"]
    sheet = Image.new("RGBA", (fw * 5, fh * 5), (0, 0, 0, 0))
    for row, name in enumerate(names):
        frames = [Image.open(voyage / f"app/assets/images/map/nova-{name}.webp").convert("RGBA")]
        walk = Image.open(voyage / f"app/assets/images/map/nova-walk-{name}.webp")
        for i in range(walk.n_frames):
            walk.seek(i)
            frames.append(walk.convert("RGBA"))
        for col, fr in enumerate(frames[:5]):
            px = np.asarray(fr.resize((fw, fh), Image.LANCZOS)).copy()
            px[..., 3] = np.where(px[..., 3] > 110, 255, 0)
            sheet.paste(Image.fromarray(px), (col * fw, row * fh))
    sheet.save(out / "sprites.png")
