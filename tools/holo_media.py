#!/usr/bin/env python3
"""Nock 3.14.0: convert the holographic HUD asset pack (art/holo/*.png) into
32-bit uncompressed TGA textures in Nock/Media/Holo/ (same format as every
other Nock texture: type 2, bottom-left origin, 8 alpha bits).

    python3 tools/holo_media.py
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "art" / "holo"
OUT = ROOT / "Nock" / "Media" / "Holo"

NAMES = {
    "01_main_hud_frame": "frame_main", "02_small_info_panel": "panel_small", "03_tall_side_panel": "panel_tall",
    "04_panel_corner_top_left": "corner", "05_thin_divider": "divider", "06_threat_radar_disc": "radar_disc",
    "07_radar_sweep_60deg": "radar_sweep", "8a_radar_blip_hostile": "blip_hostile", "8b_radar_blip_neutral": "blip_neutral",
    "8c_radar_blip_pet": "blip_pet", "8d_radar_blip_rare": "blip_rare", "09_target_lock_reticle": "reticle",
    "10_kite_range_ring": "kite_ring", "11_bar_fill_white_recolorable": "bar_fill", "12_bar_background": "bar_bg",
    "13_bar_spark": "bar_spark", "14_swing_timer_marker": "swing_marker", "15_threat_warning_icon": "icon_threat",
    "16_fight_forecast_icon": "icon_forecast", "17_zone_intel_icon": "icon_zone", "18_rare_beast_icon": "icon_rare",
    "19_hostile_player_icon": "icon_hostile", "20_boat_timer_icon": "icon_boat", "21_zeppelin_timer_icon": "icon_zeppelin",
    "22_pet_happiness_icon": "icon_pet", "23_mission_objective_icon": "icon_mission", "24_ready_to_hunt_icon": "icon_ready",
    "25_nock_emblem": "emblem", "26_boot_up_ring_12_segments": "boot_ring", "27_alert_banner": "banner_alert",
    "28_danger_banner": "banner_danger", "29_glow_pulse_radial": "glow", "30_boat_dock_pin": "pin_boat",
    "31_zeppelin_tower_pin": "pin_zeppelin", "32_rare_spawn_pin": "pin_rare", "33_danger_zone_pin": "pin_danger",
}


# Masters kept in art/holo but not shipped until a feature uses them (no dead weight):
# 01 main HUD frame, 04 corner, 10 kite range ring, 22 pet happiness icon.
UNUSED = {"frame_main", "corner", "kite_ring", "icon_pet"}


def pow2(n):
    return n > 0 and (n & (n - 1)) == 0


def write_tga(im, path):
    im = im.convert("RGBA")
    w, h = im.size
    assert pow2(w) and pow2(h), f"{path.name}: {w}x{h} is not a power of two"
    header = bytes([0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, w & 255, w >> 8, h & 255, h >> 8, 32, 8])
    flipped = im.transpose(Image.FLIP_TOP_BOTTOM)
    r, g, b, a = flipped.split()
    data = Image.merge("RGBA", (b, g, r, a)).tobytes()  # TGA stores BGRA
    path.write_bytes(header + data)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    done = 0
    for stem, name in NAMES.items():
        if name in UNUSED:
            (OUT / (name + ".tga")).unlink(missing_ok=True)
            continue
        src = SRC / (stem + ".png")
        im = Image.open(src)
        assert im.mode == "RGBA", f"{src.name} has no alpha channel"
        write_tga(im, OUT / (name + ".tga"))
        done += 1
    # 3.14.0 supplemental pack (art/holo/extra, already named): progress rings for the
    # boat countdown, verdict triangles, the swing coach stopwatch.
    for src in sorted((SRC / "extra").glob("*.png")):
        im = Image.open(src)
        assert im.mode == "RGBA", f"{src.name} has no alpha channel"
        write_tga(im, OUT / (src.stem + ".tga"))
        done += 1
    # Ship gate: every texture in Media/Holo must be marked Approved in art/holo/ASSET_MANIFEST.json.
    import json
    manifest = json.loads((SRC / "ASSET_MANIFEST.json").read_text())
    approved = {Path(a["texture"]).name for a in manifest["assets"] if a["status"] == "Approved" and a.get("texture")}
    shipped = {t.name for t in OUT.glob("*.tga")}
    bad = sorted(shipped - approved)
    assert not bad, "not Approved in ASSET_MANIFEST.json: " + ", ".join(bad)
    print(f"wrote {done} textures to {OUT}; all {len(shipped)} are Approved in the manifest")


if __name__ == "__main__":
    main()
