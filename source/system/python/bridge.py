"""Persistent CPython worker for HS-Engine. The game owns all Flixel objects."""
import builtins
import inspect
import json
import math
import sys
import traceback
import types
from contextlib import redirect_stdout, redirect_stderr
from io import StringIO

_scripts = {}
_context = None
_max_commands = 1024
_protocol = sys.stdout.buffer

def _ctx():
    if _context is None:
        raise RuntimeError("HS-Engine API is only available during a game callback")
    return _context

def _command(op, *args):
    commands = _ctx()["commands"]
    if len(commands) >= _max_commands:
        raise RuntimeError("Too many commands in one callback")
    commands.append([op, *args])

def get_property(path, default=None):
    return _ctx()["state"].get(path, default)

def set_property(path, value):
    _command("set", path, value)
    _ctx()["state"][path] = value

def tween_property(path, value, duration=0.5, ease="linear"):
    _command("tween", path, value, duration, ease)

def get_song_position():
    return get_property("songPosition", 0)

def get_beat():
    return get_property("songBeat", 0)

def get_bpm():
    return get_property("bpm", 100)

def get_strum(lane, side="player"):
    prefix = f"{side}Strums.{lane}."
    return {key[len(prefix):]: value for key, value in _ctx()["state"].items()
            if key.startswith(prefix)}

def set_strum(lane, x=None, y=None, angle=None, alpha=None, side="player", *, visible=None):
    for prop, value in (("x", x), ("y", y), ("angle", angle), ("alpha", alpha), ("visible", visible)):
        if value is not None:
            set_property(f"{side}Strums.{lane}.{prop}", value)

def set_strum_offset(lane, x=0, y=0, side="player"):
    _command("offset", side, lane, x, y)
    prefix = f"{side}Strums.{lane}."
    state = _ctx()["state"]
    if prefix + "baseX" in state:
        state[prefix + "x"] = state[prefix + "baseX"] + x
        state[prefix + "y"] = state[prefix + "baseY"] + y

def tween_strum(lane, field, value, duration=0.5, ease="linear", side="player"):
    tween_property(f"{side}Strums.{lane}.{field}", value, duration, ease)

def _lanes(lane=None, side="player"):
    if side not in ("player", "opponent", "both"):
        raise ValueError("side must be player, opponent or both")
    if lane is not None and (type(lane) is not int or not 0 <= lane < 4):
        raise ValueError("lane must be 0..3 or None (all)")
    for group in ("player", "opponent") if side == "both" else (side,):
        for index in range(4) if lane is None else (lane,):
            yield group, index

def _numeric(value, low, high):
    value = float(value)
    if not math.isfinite(value):
        raise ValueError("Expected a finite number")
    return max(low, min(high, value))

def get_step():
    """Fractional step, respecting tempo automation."""
    return get_beat() * 4

def get_crochet():
    return get_property("crochet", 600)

def get_strum_origin(lane, side="player"):
    s = get_strum(lane, side)
    return {key[0].lower() + key[1:]: s["base" + key] for key in ("X", "Y", "Angle", "Alpha", "ScaleX", "ScaleY", "Visible")
            if "base" + key in s}

def get_strums(side="player"):
    return [dict(get_strum(i, group), lane=i, side=group) for group, i in _lanes(None, side)]

def reset_strum(lane, side="player"):
    for group, i in _lanes(lane, side):
        _command("reset", group, i)
        origin = get_strum_origin(i, group)
        for field, key in (("x", "x"), ("y", "y"), ("angle", "angle"), ("alpha", "alpha"),
                           ("scale.x", "scaleX"), ("scale.y", "scaleY"), ("visible", "visible")):
            if key in origin:
                _ctx()["state"][f"{group}Strums.{i}.{field}"] = origin[key]

def reset_strums(side="both"):
    reset_strum(None, side)

def tween_strum_offset(lane, x=0, y=0, duration=0.5, ease="sineInOut", side="player"):
    for group, i in _lanes(lane, side):
        _command("tweenOffset", group, i, x, y, duration, ease)
        if duration <= 0:
            origin = get_strum_origin(i, group)
            if "x" in origin:
                _ctx()["state"].update({f"{group}Strums.{i}.x": origin["x"] + x,
                                          f"{group}Strums.{i}.y": origin["y"] + y})

def tween_strum_scale(lane, x=1, y=None, duration=0.5, ease="sineInOut", side="player"):
    x = _numeric(x, 0.05, 5)
    y = x if y is None else _numeric(y, 0.05, 5)
    for group, i in _lanes(lane, side):
        _command("scale", group, i, x, y, duration, ease)
        if duration <= 0:
            origin = get_strum_origin(i, group)
            if "scaleX" in origin:
                _ctx()["state"].update({f"{group}Strums.{i}.scale.x": origin["scaleX"] * x,
                                          f"{group}Strums.{i}.scale.y": origin["scaleY"] * y})

def set_strum_scale(lane, x=1, y=None, side="player"):
    """Multiply the current noteskin's original receptor scale (1 = normal)."""
    tween_strum_scale(lane, x, y, 0, "linear", side)

def set_strums_alpha(alpha, side="both", duration=0, ease="linear"):
    alpha = _numeric(alpha, 0, 1)
    for group, i in _lanes(None, side):
        if duration > 0:
            tween_strum(i, "alpha", alpha, duration, ease, group)
        else:
            set_strum(i, alpha=alpha, side=group)

def layout_strums(x=0, y=0, spread=1, rotation=0, duration=0, ease="sineInOut", side="player"):
    """Transform each side around its original center; does not remap controls."""
    spread = _numeric(spread, -4, 4)
    angle = math.radians(_numeric(rotation, -36000, 36000))
    for group in ("player", "opponent") if side == "both" else (side,):
        origins = [get_strum_origin(i, group) for _, i in _lanes(None, group)]
        if not all("x" in o and "y" in o for o in origins):
            continue
        cx = sum(o["x"] for o in origins) / 4
        cy = sum(o["y"] for o in origins) / 4
        for i, o in enumerate(origins):
            dx, dy = (o["x"] - cx) * spread, (o["y"] - cy) * spread
            tx = cx + x + dx * math.cos(angle) - dy * math.sin(angle)
            ty = cy + y + dx * math.sin(angle) + dy * math.cos(angle)
            tween_strum_offset(i, tx-o["x"], ty-o["y"], duration, ease, group)

def spread_strums(spread=1, duration=0.5, ease="sineInOut", side="player"):
    layout_strums(spread=spread, duration=duration, ease=ease, side=side)

def rotate_strums(rotation=0, duration=0.5, ease="sineInOut", side="player"):
    layout_strums(rotation=rotation, duration=duration, ease=ease, side=side)

def swap_strums(first, second, duration=0.5, ease="sineInOut", side="player"):
    """Exchange two lane positions without changing which keys hit each lane."""
    for group, i in _lanes(first, side):
        if first is None or second is None:
            raise ValueError("swap_strums requires two lanes")
        list(_lanes(second, group))
        a, b = get_strum_origin(i, group), get_strum_origin(second, group)
        if "x" not in a or "x" not in b:
            continue
        dx, dy = b["x"]-a["x"], b["y"]-a["y"]
        tween_strum_offset(i, dx, dy, duration, ease, group)
        tween_strum_offset(second, -dx, -dy, duration, ease, group)

def set_note_wave(lane, amplitude=40, wavelength_ms=450, phase=0, side="player"):
    """Bend the incoming note path horizontally; zero displacement at the receptor."""
    for group, i in _lanes(lane, side):
        _command("wave", group, i, amplitude, wavelength_ms, phase)

def clear_note_wave(lane, side="player"):
    set_note_wave(lane, 0, 450, 0, side)

def set_note_curve(lane=None, x=100, approach_ms=700, side="player"):
    """Quadratic horizontal approach. Hold segments share their head's offset."""
    for group, i in _lanes(lane, side):
        _command("curve", group, i, _numeric(x, -1000, 1000), _numeric(approach_ms, 20, 10000))

def set_note_spin(lane=None, turns=1, approach_ms=700, side="player"):
    """Rotate tap/head art while approaching; sustain bodies remain unrotated."""
    for group, i in _lanes(lane, side):
        _command("spin", group, i, _numeric(turns, -10, 10), _numeric(approach_ms, 20, 10000))

def set_note_fade(lane=None, mode="hidden", start_ms=600, end_ms=150, side="player"):
    """Hidden: fade out toward hit. Sudden: fade in. Off: restore normal opacity."""
    if mode not in ("hidden", "sudden", "off"):
        raise ValueError("mode must be hidden, sudden or off")
    start_ms = _numeric(start_ms, 1, 10000)
    end_ms = _numeric(end_ms, 0, start_ms)
    if start_ms <= end_ms and mode != "off":
        raise ValueError("start_ms must be greater than end_ms")
    for group, i in _lanes(lane, side):
        _command("fade", group, i, mode, start_ms, end_ms)

def set_note_follow_angle(lane=None, enabled=True, side="player"):
    for group, i in _lanes(lane, side):
        _command("followAngle", group, i, bool(enabled))

def clear_note_modifiers(lane=None, side="both"):
    for group, i in _lanes(lane, side):
        _command("clearModifiers", group, i)

# Native game-side modifier rack. Python only sends value changes, not each note.
_MODIFIER_NAMES = ("drunk", "tipsy", "tornado", "wave", "reverse", "split", "alternate", "cross",
                   "flip", "invert", "boost", "brake", "stealth", "hidden", "sudden", "blink",
                   "mini", "perspective", "bumpy", "beat", "spin", "confusion", "speed", "x", "y",
                   "angle", "alpha", "scale")

def modifier_names():
    return list(_MODIFIER_NAMES)

def _modifier_name(name):
    name = str(name).strip().lower()
    name = {"scrollspeed": "speed", "scroll speed": "speed", "rotation": "angle"}.get(name, name)
    if name not in _MODIFIER_NAMES:
        raise ValueError(f"Unknown modifier: {name}")
    return name

def _modifier_default(name):
    return 1 if name in ("speed", "scale", "alpha") else 0

def _modifier_value(name, value):
    if name == "speed": return _numeric(value, 0.25, 4)
    if name == "scale": return _numeric(value, 0.1, 3)
    if name in ("x", "y"): return _numeric(value, -2000, 2000)
    if name == "angle": return _numeric(value, -3600, 3600)
    if name in ("drunk", "tipsy", "tornado", "wave", "bumpy", "beat", "spin", "confusion"):
        return _numeric(value, -2, 2)
    return _numeric(value, 0, 1)

def _modifier_target(side, lane):
    list(_lanes(lane, side))  # validate all before emitting anything
    return -1 if lane is None else lane

def set_modifier(name, value, side="player", lane=None):
    name = _modifier_name(name)
    value = _modifier_value(name, value)
    _command("nativeModifier", name, value, side, _modifier_target(side, lane))
    for group, i in _lanes(lane, side):
        _ctx()["state"][f"modifier.{group}.{i}.{name}"] = value

def tween_modifier(name, value, duration=0.5, ease="linear", side="player", lane=None):
    """Tween by song time in seconds, not by frame rate or real time."""
    name = _modifier_name(name)
    value = _modifier_value(name, value)
    duration = _numeric(duration, 0, 600)
    if duration == 0:
        set_modifier(name, value, side, lane)
        return
    _command("nativeModifierTween", name, value, side, _modifier_target(side, lane), duration, ease)

def get_modifier(name, side="player", lane=0):
    name = _modifier_name(name)
    if side == "both" or lane is None:
        raise ValueError("get_modifier requires a single side and lane")
    _modifier_target(side, lane)
    return get_property(f"modifier.{side}.{lane}.{name}", _modifier_default(name))

def get_modifiers(side="player", lane=0):
    return {name: get_modifier(name, side, lane) for name in _MODIFIER_NAMES}

def set_modifiers(values, side="player", lane=None):
    for name, value in values.items():
        set_modifier(name, value, side, lane)

def clear_modifiers(side="both", lane=None, name=None):
    name = None if name is None else _modifier_name(name)
    _command("nativeModifierClear", side, _modifier_target(side, lane), name)
    for group, i in _lanes(lane, side):
        for key in _MODIFIER_NAMES if name is None else (name,):
            _ctx()["state"].pop(f"modifier.{group}.{i}.{key}", None)

def reset_modchart(side="both"):
    reset_strums(side)
    clear_note_modifiers(None, side)
    clear_modifiers(side)

def start_countdown():
    _command("countdown")

def start_video(name, library=None):
    _command("video", name, library)

def camera_zoom(game=0.0, hud=0.0):
    _command("zoom", game, hud)

def camera_shake(intensity=0.005, duration=0.15, camera="camGame"):
    _command("shake", camera, intensity, duration)

def make_sprite(tag, image, x=0, y=0, camera="camGame"):
    _command("sprite", tag, image, x, y, camera)
    _ctx()["state"].update({f"{tag}.x":x, f"{tag}.y":y, f"{tag}.alpha":1,
                            f"{tag}.angle":0, f"{tag}.visible":True})

def remove_sprite(tag):
    _command("remove", tag)

def play_animation(character, animation, force=True):
    _command("anim", character, animation, force)

def change_noteskin(name):
    _command("noteskin", name)

def switch_state(name):
    _command("switch", name)

def open_substate(name):
    _command("open_substate", name)

def close_substate():
    _command("close")

def log(*values, level="INFO"):
    _command("log", str(level).upper(), " ".join(map(str, values)))

# One real importable module; flat functions retain the convenience of HScript.
_api = types.ModuleType("hsengine")
_api_names = (
    "get_property", "set_property", "tween_property", "get_song_position",
    "get_beat", "get_bpm", "get_strum", "set_strum", "set_strum_offset",
    "tween_strum", "reset_strum", "set_note_wave", "clear_note_wave", "start_countdown",
    "get_step", "get_crochet", "get_strum_origin", "get_strums", "reset_strums",
    "tween_strum_offset", "tween_strum_scale", "set_strum_scale", "set_strums_alpha",
    "layout_strums", "spread_strums", "rotate_strums", "swap_strums", "set_note_curve", "set_note_spin", "set_note_fade",
    "set_note_follow_angle", "clear_note_modifiers", "reset_modchart",
    "modifier_names", "set_modifier", "tween_modifier", "get_modifier", "get_modifiers", "set_modifiers", "clear_modifiers",
    "start_video", "camera_zoom", "camera_shake", "make_sprite",
    "remove_sprite", "play_animation", "change_noteskin", "switch_state",
    "open_substate", "close_substate", "log",
)
for _name in _api_names:
    setattr(_api, _name, globals()[_name])
_api.__all__ = list(_api_names)
sys.modules["hsengine"] = _api

class Data(dict):
    """JSON snapshots allow both note.noteData and note['noteData']."""
    def __getattr__(self, key):
        try:
            return self[key]
        except KeyError:
            raise AttributeError(key) from None

def _data(value):
    if isinstance(value, dict):
        return Data({k: _data(v) for k, v in value.items()})
    if isinstance(value, list):
        return [_data(v) for v in value]
    return value

def _call(fn, args):
    # State hooks conventionally include an owner snapshot. Python authors
    # can use the short gameplay signature or accept the extra argument.
    try:
        sig = inspect.signature(fn)
    except (ValueError, TypeError):
        return fn(*args)
    if any(p.kind == p.VAR_POSITIONAL for p in sig.parameters.values()):
        return fn(*args)
    count = sum(p.kind in (p.POSITIONAL_ONLY, p.POSITIONAL_OR_KEYWORD)
                for p in sig.parameters.values())
    return fn(*args[:count])

def dispatch(request):
    global _context
    op = request["op"]
    ident = request.get("id")
    if op == "ping":
        return {"ok": True, "version": sys.version.split()[0]}
    if op == "drop":
        _scripts.pop(ident, None)
        return {"ok": True}
    if op not in ("load", "call"):
        return {"ok": False, "error": "Unknown bridge request"}
    commands = []
    output = StringIO()
    _context = {"state": dict(request.get("state", {})), "commands": commands}
    try:
        with redirect_stdout(output), redirect_stderr(output):
            if op == "load":
                ns = {"__name__": f"hs_script_{ident}", "__file__": request["path"],
                      "__builtins__": builtins.__dict__}
                ns.update({k: getattr(_api, k) for k in _api_names})
            else:
                ns = _scripts[ident]
            ns.update(_data(request.get("variables", {})))
            for key in ("songPosition", "songBeat", "bpm", "crochet", "stepCrochet",
                        "curStep", "curBeat", "curSection", "curSong", "curStage",
                        "isChartSeeking", "chartSeekTarget", "mustHitSection",
                        "timeSignatureNumerator", "timeSignatureDenominator"):
                if key in _context["state"]:
                    ns[key] = _context["state"][key]
            result = None
            if op == "load":
                exec(compile(request["source"].lstrip("\ufeff"), request["path"], "exec"), ns)
                hooks = [k for k, v in ns.items() if inspect.isfunction(v)
                         and v.__globals__ is ns and not k.startswith("_")]
                _scripts[ident] = ns
            else:
                hooks = None
                fn = ns.get(request["hook"])
                if callable(fn):
                    result = _call(fn, _data(request.get("args", [])))
            printed = output.getvalue().strip()
            if printed:
                commands.append(["log", "INFO", printed[:8192]])
            response = {"ok": True, "commands": commands, "result": result}
            if hooks is not None:
                response["hooks"] = hooks
            # Validate before sending; no NaN or arbitrary objects cross the bridge.
            json.dumps(response, allow_nan=False)
            return response
    except BaseException:
        if op == "load":
            _scripts.pop(ident, None)
        return {"ok": False, "error": traceback.format_exc()[-16000:]}
    finally:
        _context = None

def main():
    for line in sys.stdin.buffer:
        try:
            response = dispatch(json.loads(line))
            encoded = json.dumps(response, ensure_ascii=True, allow_nan=False).encode("ascii")
        except BaseException:
            encoded = json.dumps({"ok": False, "error": traceback.format_exc()[-16000:]}).encode("ascii")
        _protocol.write(encoded + b"\n")
        _protocol.flush()

if __name__ == "__main__":
    main()
