#!/usr/bin/env python3
"""Watches the CPU's temperature and what is using it, and says when something
wants dealing with: one JSON line on stdout each time that or the temperature changes, and the
same in $XDG_RUNTIME_DIR/coolant/alert.json for coolant.sh to act on. It only
ever reports; nothing is stopped from here."""
import glob
import json
import os
import sys
import time

CONFIG = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")), "omarchy", "coolant.json")
RUNTIME = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "coolant")
DEFAULTS = {"tempLimit": 80, "tempSeconds": 60, "hogCpu": 85, "hogSeconds": 120, "interval": 15, "snoozeMinutes": 15}
TICKS = os.sysconf("SC_CLK_TCK")
# Programs that are the desktop itself or the user's work in progress: never
# offered up to be stopped, however busy.
KEEP = {"claude", "Hyprland", "quickshell", "fcitx5", "foot", "systemd", "pipewire", "wireplumber",
        "pipewire-pulse", "Xwayland", "dbus-broker", "tmux: server", "tmux", "showmethekey-cl", "python3", "bash", "sh"}


def settings():
    merged = dict(DEFAULTS)
    try:
        with open(CONFIG, encoding="utf-8") as handle:
            found = json.load(handle)
        merged.update({key: found[key] for key in DEFAULTS if isinstance(found.get(key), (int, float)) and found[key] > 0})
    except (OSError, ValueError):
        pass
    return merged


def temperature():
    best = None
    for zone in glob.glob("/sys/class/thermal/thermal_zone*"):
        try:
            with open(zone + "/temp") as handle:
                degrees = int(handle.read().strip()) / 1000
            with open(zone + "/type") as handle:
                kind = handle.read().strip()
        except (OSError, ValueError):
            continue
        if kind == "x86_pkg_temp":
            return degrees
        best = degrees if best is None else max(best, degrees)
    return best


def cpu_times():
    """Ticks each process has used so far, with its name."""
    times = {}
    for path in glob.glob("/proc/[0-9]*/stat"):
        try:
            with open(path) as handle:
                text = handle.read()
        except OSError:
            continue
        name = text[text.find("(") + 1:text.rfind(")")]
        fields = text[text.rfind(")") + 2:].split()
        times[int(path.split("/")[2])] = (int(fields[11]) + int(fields[12]), name)
    return times


def command_line(pid):
    try:
        with open("/proc/%d/cmdline" % pid, "rb") as handle:
            return handle.read().replace(b"\0", b" ").decode("utf-8", "replace").strip()
    except OSError:
        return ""


def snoozed(key):
    try:
        with open(os.path.join(RUNTIME, "snooze.json"), encoding="utf-8") as handle:
            return float(json.load(handle).get(key, 0)) > time.time()
    except (OSError, ValueError, AttributeError):
        return False


def remedy(pid, name, hot):
    """What to offer for the busiest program: how, and in what words."""
    line = command_line(pid)
    if "--type=renderer" in line:
        return "kill", "停掉這個 Chrome 分頁（分頁會顯示當掉，重新整理就回來）"
    if name in KEEP or os.getuid() != owner(pid):
        return ("powersave", "切到省電模式，壓低 CPU 速度") if hot else ("none", "這是系統或你正在用的程式，只提醒不處理")
    return "kill", "結束這個程式"


def owner(pid):
    try:
        return os.stat("/proc/%d" % pid).st_uid
    except OSError:
        return -1


def note_peak(degrees, alerting):
    """Keeps today's highest temperature and how many times the light went
    red, for the page coolant.sh shows."""
    path = os.path.join(RUNTIME, "today.json")
    today = time.strftime("%Y-%m-%d")
    try:
        with open(path, encoding="utf-8") as handle:
            kept = json.load(handle)
    except (OSError, ValueError):
        kept = {}
    if kept.get("date") != today:
        kept = {"date": today, "max": None, "maxAt": "", "alerts": 0}
    changed = False
    if degrees is not None and (kept["max"] is None or degrees > kept["max"]):
        kept["max"], kept["maxAt"], changed = round(degrees), time.strftime("%H:%M"), True
    if alerting:
        kept["alerts"], changed = kept.get("alerts", 0) + 1, True
    if changed:
        os.makedirs(RUNTIME, exist_ok=True)
        with open(path + ".tmp.%d" % os.getpid(), "w", encoding="utf-8") as handle:
            json.dump(kept, handle)
        os.replace(path + ".tmp.%d" % os.getpid(), path)


def note_busy(usage):
    """The programs that did real work over the last interval, for usage.py to
    tell a Claude session that is working from one that is waiting."""
    os.makedirs(RUNTIME, exist_ok=True)
    path = os.path.join(RUNTIME, "busy.json")
    with open(path + ".tmp.%d" % os.getpid(), "w", encoding="utf-8") as handle:
        json.dump({str(pid): round(share) for pid, share in usage.items() if share >= 2}, handle)
    os.replace(path + ".tmp.%d" % os.getpid(), path)


def publish(alert):
    os.makedirs(RUNTIME, exist_ok=True)
    target = os.path.join(RUNTIME, "alert.json")
    with open(target + ".tmp.%d" % os.getpid(), "w", encoding="utf-8") as handle:
        json.dump(alert, handle, ensure_ascii=False)
    os.replace(target + ".tmp.%d" % os.getpid(), target)
    print(json.dumps(alert, ensure_ascii=False), flush=True)


def main():
    before, at = cpu_times(), time.monotonic()
    hot_since = None
    hog_since = {}
    last = None
    while True:
        conf = settings()
        time.sleep(conf["interval"])
        now, moment = cpu_times(), time.monotonic()
        span = max(moment - at, 0.001)
        usage = {pid: (ticks - before[pid][0]) / TICKS / span * 100 for pid, (ticks, _) in now.items() if pid in before}
        before, at = now, moment
        note_busy(usage)
        mine = os.getpid()
        busiest = max((pid for pid in usage if pid != mine), key=lambda pid: usage[pid], default=None)
        degrees = temperature()

        hot_since = (hot_since or moment) if degrees is not None and degrees >= conf["tempLimit"] else None
        hogs = {pid for pid, share in usage.items() if share >= conf["hogCpu"] and pid != mine}
        hog_since = {pid: hog_since.get(pid, moment) for pid in hogs}

        hot = hot_since is not None and moment - hot_since >= conf["tempSeconds"] - 1
        hogging = busiest in hog_since and moment - hog_since[busiest] >= conf["hogSeconds"] - 1
        alert = {"level": "ok", "temp": round(degrees) if degrees is not None else None, "limit": conf["tempLimit"]}
        if (hot or hogging) and busiest is not None:
            name, share = now[busiest][1], round(usage[busiest])
            single = share >= 40
            if hot and not single:
                action, label = "powersave", "切到省電模式，壓低 CPU 速度"
                reason = "沒有單一元兇，是很多程式加起來。"
                key = "powersave"
            else:
                action, label = remedy(busiest, name, hot)
                reason = "%s 佔用 %d%% CPU。" % (name, share)
                key = "%s:%d" % (action, busiest)
            if not snoozed(key):
                alert = {"level": "hot" if hot else "hog", "temp": alert["temp"], "limit": conf["tempLimit"], "reason": reason, "pid": busiest,
                         "name": name, "cpu": share, "action": action, "label": label, "key": key,
                         "command": command_line(busiest)[:160], "snoozeMinutes": conf["snoozeMinutes"]}
        # The bar shows the temperature all the time, so a change of a degree
        # is a change worth a line too.
        shown = {key: alert.get(key) for key in ("level", "key", "action", "temp", "limit")}
        began = alert["level"] != "ok" and (last is None or last.get("level") == "ok")
        note_peak(degrees, began)
        if shown != last:
            last = shown
            publish(alert)


if __name__ == "__main__":
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        sys.exit(0)
