"""What on this machine could use tidying, and the tidying itself, in the
background. The Coolant card lists what `scan` finds; a click starts `start`,
which hands the work to its own systemd scope, at the lowest priority, so
nothing the user has open feels it. Every job is written to jobs.json in the
runtime directory, which the card and the sessions inbox (Super + U) read.

  optimize.py scan                 every check: { items: [...], jobs: [...] }
  optimize.py start <id> [wait]    starts a check's fix in the background;
                                   with wait, only once what it touches has
                                   stopped working
  optimize.py start all [wait]     every item that wants it, in one job (the
                                   password asked for once); without wait,
                                   the ones in use are left out
  optimize.py clear                forgets the jobs that have finished
  optimize.py run <id> <wait>      the job itself (what start runs)

No fix stops, restarts or signals a program that is running: what one would
touch while in use is reported busy, and is only ever done once it is not.
"""

import fcntl
import glob
import json
import os
import shutil
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
RUNTIME = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or "/tmp", "coolant")
JOBS = os.path.join(RUNTIME, "jobs.json")
SELF = os.path.realpath(__file__)
PLUGINS = os.path.join(HOME, ".config/omarchy/plugins")
ACTIVE = ("queued", "waiting", "running")

GB = 1024 ** 3
MB = 1024 ** 2
DAY = 86400


# ---- what is on the machine -------------------------------------------------

def size_of(path, limit=None):
    """Bytes under path; stops counting past limit, which is enough to know."""
    total = 0
    try:
        if os.path.isfile(path):
            return os.path.getsize(path)
        for root, dirs, files in os.walk(path, onerror=lambda e: None):
            for name in files:
                try:
                    total += os.lstat(os.path.join(root, name)).st_size
                except OSError:
                    pass
            if limit and total > limit:
                return total
    except OSError:
        pass
    return total


def human(n):
    if n >= GB:
        return "%.1f GB" % (n / GB)
    return "%d MB" % max(1, round(n / MB))


def processes():
    """pid -> (ppid, comm, argv) for every process this user can see."""
    out = {}
    for entry in os.listdir("/proc"):
        if not entry.isdigit():
            continue
        try:
            with open("/proc/%s/stat" % entry) as f:
                stat = f.read()
            with open("/proc/%s/cmdline" % entry, "rb") as f:
                argv = [a.decode("utf-8", "replace") for a in f.read().split(b"\0") if a]
            comm = stat[stat.index("(") + 1:stat.rindex(")")]
            ppid = int(stat[stat.rindex(")") + 2:].split()[1])
            out[int(entry)] = (ppid, comm, argv)
        except (OSError, ValueError, IndexError):
            pass
    return out


def running(procs, names):
    """The first of names (process names) that is running, or ""."""
    for ppid, comm, argv in procs.values():
        base = os.path.basename(argv[0]) if argv else comm
        if comm in names or base in names:
            return comm if comm in names else base
    return ""


def rss_mb(pid):
    try:
        with open("/proc/%d/status" % pid) as f:
            for line in f:
                if line.startswith("VmRSS:"):
                    return int(line.split()[1]) // 1024
    except (OSError, ValueError):
        pass
    return 0


def command_ok(argv, timeout=10):
    try:
        return subprocess.run(argv, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.SubprocessError):
        return None


# ---- the checks ----------------------------------------------------------------
# Each returns None when it does not apply to this machine, or an item:
#   id, group ("system" | "plugin"), label, need, detail, fix (what a click
#   does), busy ("" or what is at work), root (asks for the password).

def old_files(path, days):
    """Files under path not touched for days."""
    cutoff = time.time() - days * DAY
    for root, dirs, files in os.walk(path, onerror=lambda e: None):
        for name in files:
            p = os.path.join(root, name)
            try:
                if os.lstat(p).st_mtime < cutoff:
                    yield p
            except OSError:
                pass


def check_pacman(procs):
    if not shutil.which("paccache"):
        return None
    size = size_of("/var/cache/pacman/pkg")
    busy = running(procs, {"pacman", "yay", "paru", "makepkg"})
    if not busy and os.path.exists("/var/lib/pacman/db.lck"):
        busy = "pacman"
    return {
        "id": "pacman-cache", "group": "system", "label": "套件快取",
        "need": size > 1 * GB, "detail": human(size),
        "fix": "每個套件只留最近兩版，移除的套件不留", "busy": busy, "root": True,
    }


# What the fixes that need root run, as one line of sh each: "all" runs the
# ones it has under a single pkexec, so the password is asked for once.
ROOT_CMDS = {
    "pacman-cache": "paccache -rk2 && paccache -ruk0",
    "journal": "journalctl --vacuum-size=500M",
    "trim": "systemctl enable --now fstrim.timer && fstrim -av",
}


def fix_pacman():
    return run(["pkexec", "sh", "-c", ROOT_CMDS["pacman-cache"]])


def check_journal(procs):
    r = command_ok(["journalctl", "--disk-usage"])
    if not r or r.returncode != 0:
        return None
    size = 0
    for word in r.stdout.split():
        unit = word[-1:]
        try:
            value = float(word[:-1])
        except ValueError:
            continue
        size = value * {"K": 1024, "M": MB, "G": GB, "T": GB * 1024}.get(unit, 0)
    return {
        "id": "journal", "group": "system", "label": "系統日誌",
        "need": size > 1 * GB, "detail": human(size),
        "fix": "只留最近 500 MB", "busy": "", "root": True,
    }


def fix_journal():
    return run(["pkexec", "sh", "-c", ROOT_CMDS["journal"]])


def check_trim(procs):
    r = command_ok(["systemctl", "is-enabled", "fstrim.timer"])
    if not r:
        return None
    on = r.stdout.strip() == "enabled"
    return {
        "id": "trim", "group": "system", "label": "SSD 定期整理",
        "need": not on, "detail": "每週自動" if on else "沒開",
        "fix": "整理一次，並開啟每週自動整理", "busy": "", "root": True,
    }


def fix_trim():
    return run(["pkexec", "sh", "-c", ROOT_CMDS["trim"]])


def cache_check(id_, label, path, limit, fix, busy_names, procs):
    if not os.path.isdir(path):
        return None
    size = size_of(path)
    return {
        "id": id_, "group": "system", "label": label,
        "need": size > limit, "detail": human(size),
        "fix": fix, "busy": running(procs, busy_names), "root": False,
    }


def remove_old(path, days):
    count = 0
    for p in list(old_files(path, days)):
        try:
            os.remove(p)
            count += 1
        except OSError:
            pass
    return "刪了 %d 個舊檔" % count


def check_yay(procs):
    return cache_check("yay-cache", "AUR 編譯快取", os.path.join(HOME, ".cache/yay"), 1 * GB,
                       "刪掉兩週沒用的編譯檔", {"yay", "paru", "makepkg"}, procs)


def fix_yay():
    path = os.path.join(HOME, ".cache/yay")
    cutoff = time.time() - 14 * DAY
    count = 0
    for d in glob.glob(os.path.join(path, "*")):
        try:
            if os.path.isdir(d) and not os.path.islink(d) and os.stat(d).st_mtime < cutoff:
                shutil.rmtree(d, ignore_errors=True)
                count += 1
        except OSError:
            pass
    return "清掉 %d 個舊的編譯目錄" % count


def check_uv(procs):
    if not shutil.which("uv"):
        return None
    return cache_check("uv-cache", "uv 快取", os.path.join(HOME, ".cache/uv"), 2 * GB,
                       "uv cache prune（只清沒在用的）", {"uv"}, procs)


def fix_uv():
    return run(["uv", "cache", "prune"])


def check_pip(procs):
    return cache_check("pip-cache", "pip 快取", os.path.join(HOME, ".cache/pip"), 1 * GB,
                       "清空 pip 下載快取", {"pip", "pip3"}, procs)


def fix_pip():
    path = os.path.join(HOME, ".cache/pip")
    shutil.rmtree(path, ignore_errors=True)
    return "已清空"


def check_npm(procs):
    if not shutil.which("npm"):
        return None
    return cache_check("npm-cache", "npm 快取", os.path.join(HOME, ".npm/_cacache"), 1 * GB,
                       "npm cache clean", {"npm", "npx"}, procs)


def fix_npm():
    return run(["npm", "cache", "clean", "--force"])


def check_thumbs(procs):
    return cache_check("thumbnails", "縮圖快取", os.path.join(HOME, ".cache/thumbnails"), 500 * MB,
                       "刪掉一個月沒看的縮圖", set(), procs)


def fix_thumbs():
    return remove_old(os.path.join(HOME, ".cache/thumbnails"), 30)


BROWSERS = [
    ("chrome-cache", "Chrome 快取", "google-chrome", {"chrome"}),
    ("chromium-cache", "Chromium 快取", "chromium", {"chromium"}),
    ("brave-cache", "Brave 快取", "BraveSoftware", {"brave"}),
]


def check_browser(index, procs):
    id_, label, folder, names = BROWSERS[index]
    item = cache_check(id_, label, os.path.join(HOME, ".cache", folder), int(1.5 * GB),
                       "清空網頁快取（不動登入、書籤、分頁）", names, procs)
    if item and item["busy"]:
        item["busy"] = label.split()[0]
    return item


def fix_browser(index):
    # ~/.cache/<browser> holds only the disk cache; profiles live in ~/.config.
    path = os.path.join(HOME, ".cache", BROWSERS[index][2])
    shutil.rmtree(path, ignore_errors=True)
    return "已清空"


def check_trash(procs):
    path = os.path.join(HOME, ".local/share/Trash")
    if not os.path.isdir(path):
        return None
    size = size_of(os.path.join(path, "files"))
    return {
        "id": "trash", "group": "system", "label": "垃圾桶",
        "need": size > 2 * GB, "detail": human(size),
        "fix": "永久刪掉丟進去超過 30 天的", "busy": "", "root": False,
    }


def fix_trash():
    path = os.path.join(HOME, ".local/share/Trash")
    cutoff = time.time() - 30 * DAY
    count = 0
    for info in glob.glob(os.path.join(path, "info", "*.trashinfo")):
        try:
            if os.stat(info).st_mtime >= cutoff:
                continue
            name = os.path.basename(info)[:-len(".trashinfo")]
            target = os.path.join(path, "files", name)
            if os.path.isdir(target) and not os.path.islink(target):
                shutil.rmtree(target, ignore_errors=True)
            elif os.path.lexists(target):
                os.remove(target)
            os.remove(info)
            count += 1
        except OSError:
            pass
    return "永久刪掉 %d 個" % count


def check_docker(procs):
    if not shutil.which("docker"):
        return None
    r = command_ok(["docker", "system", "df", "--format", "{{.Type}}\t{{.Reclaimable}}"], timeout=8)
    if not r or r.returncode != 0:
        return None  # no access to the daemon from here
    units = {"B": 1, "kB": 1000, "KB": 1000, "MB": 1000 ** 2, "GB": 1000 ** 3, "TB": 1000 ** 4}
    total = 0
    for line in r.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) != 2 or parts[0] not in ("Images", "Build Cache"):
            continue
        amount = parts[1].split(" ")[0]
        for unit in sorted(units, key=len, reverse=True):
            if amount.endswith(unit):
                try:
                    total += float(amount[:-len(unit)]) * units[unit]
                except ValueError:
                    pass
                break
    busy = ""
    for ppid, comm, argv in procs.values():
        if len(argv) > 1 and os.path.basename(argv[0]) == "docker" and argv[1] in ("build", "buildx", "compose", "pull"):
            busy = "docker " + argv[1]
    return {
        "id": "docker", "group": "system", "label": "Docker 映像與編譯快取",
        "need": total > 2 * GB, "detail": "可回收 " + human(total),
        "fix": "清掉沒標籤的映像與編譯快取（不動容器）", "busy": busy, "root": False,
    }


def fix_docker():
    first = run(["docker", "image", "prune", "-f"])
    return first + "；" + run(["docker", "builder", "prune", "-f"])


# ---- the plugins -----------------------------------------------------------------

def shell_pids(procs):
    """The running Omarchy shell (quickshell) and everything it started."""
    roots = {pid for pid, (ppid, comm, argv) in procs.items()
             if comm == "quickshell" and any("omarchy/shell" in a for a in argv)}
    children = {}
    for pid, (ppid, comm, argv) in procs.items():
        children.setdefault(ppid, []).append(pid)
    seen, todo = set(), list(roots)
    while todo:
        pid = todo.pop()
        if pid in seen:
            continue
        seen.add(pid)
        todo.extend(children.get(pid, []))
    return roots, seen


def plugin_dirs():
    out = []
    try:
        names = sorted(os.listdir(PLUGINS))
    except OSError:
        return out
    for name in names:
        link = os.path.join(PLUGINS, name)
        if os.path.isdir(link) and os.path.exists(os.path.join(link, "manifest.json")):
            out.append((name, link, os.path.realpath(link)))
    return out


def helpers_of(procs, link, real):
    """Processes running one of the plugin's own scripts."""
    found = []
    for pid, (ppid, comm, argv) in procs.items():
        if pid == os.getpid():
            continue
        if any(a.startswith(link + "/") or a.startswith(real + "/") for a in argv[:4]):
            found.append(pid)
    return found


def check_plugins(procs):
    """A plugin's helper left behind by an earlier shell: the same script the
    running shell runs, run again by nobody. Nothing reads its output, so it
    only takes memory and CPU. A helper the running shell started, or one the
    user started (a terminal, tmux), is never one of these."""
    roots, ours = shell_pids(procs)
    if not roots:
        return []
    items = []
    for name, link, real in plugin_dirs():
        pids = helpers_of(procs, link, real)
        def same(pid):
            argv = procs[pid][2]
            return (os.path.basename(argv[0]),) + tuple(argv[1:]) if argv else ()
        live = {same(p) for p in pids if p in ours}
        stray = [p for p in pids if p not in ours and same(p) in live]
        memory = sum(rss_mb(p) for p in pids)
        try:
            with open(os.path.join(link, "manifest.json")) as f:
                label = str(json.load(f).get("name") or name)[:30]
        except (OSError, ValueError, AttributeError):
            label = name
        items.append({
            "id": "plugin:" + name, "group": "plugin", "label": label,
            "need": bool(stray),
            "detail": ("%d 個留下沒人用的背景程式 · " % len(stray) if stray else "") + ("%d MB" % memory if pids else "沒有背景程式"),
            "fix": "結束上一次殘留、沒有人在讀的背景程式", "busy": "", "root": False,
            "stray": stray,
        })
    return items


def fix_plugin(name):
    procs = processes()
    item = next((i for i in check_plugins(procs) if i["id"] == "plugin:" + name), None)
    if not item or not item["stray"]:
        return "已經沒有殘留"
    done = 0
    for pid in item["stray"]:
        try:
            os.kill(pid, 15)
            done += 1
        except OSError:
            pass
    return "結束 %d 個殘留程式" % done


def check_desktop_cat(procs):
    qml = os.path.join(HOME, ".local/share/desktop-cat/shell.qml")
    if not os.path.exists(qml):
        return None
    pids = [p for p, (pp, comm, argv) in procs.items() if comm == "quickshell" and qml in argv]
    memory = sum(rss_mb(p) for p in pids)
    return {
        "id": "plugin:desktop-cat", "group": "plugin", "label": "桌面貓",
        "need": memory > 400, "detail": ("%d MB" % memory) if pids else "沒開",
        "fix": "收起來再放出來，釋放記憶體", "busy": "", "root": False,
    }


def fix_desktop_cat():
    script = os.path.join(PLUGINS, "pin.desktop-cat/cat.sh")
    run([script, "hide"])
    return run([script, "show"]) or "已重開"


# ---- the list --------------------------------------------------------------------

def checks(procs):
    out = [check_pacman(procs), check_journal(procs), check_trim(procs), check_yay(procs),
           check_uv(procs), check_pip(procs), check_npm(procs), check_thumbs(procs)]
    out += [check_browser(i, procs) for i in range(len(BROWSERS))]
    out += [check_trash(procs), check_docker(procs), check_desktop_cat(procs)]
    out += check_plugins(procs)
    return [i for i in out if i]


FIXES = {
    "pacman-cache": fix_pacman, "journal": fix_journal, "trim": fix_trim,
    "yay-cache": fix_yay, "uv-cache": fix_uv, "pip-cache": fix_pip, "npm-cache": fix_npm,
    "thumbnails": fix_thumbs, "trash": fix_trash, "docker": fix_docker,
    "plugin:desktop-cat": fix_desktop_cat,
}
for _i, _b in enumerate(BROWSERS):
    FIXES[_b[0]] = (lambda i: lambda: fix_browser(i))(_i)


def fix_for(id_):
    if id_ in FIXES:
        return FIXES[id_]
    if id_.startswith("plugin:"):
        name = id_[len("plugin:"):]
        if any(n == name for n, l, r in plugin_dirs()):
            return lambda: fix_plugin(name)
    return None


def run(argv):
    try:
        r = subprocess.run(argv, capture_output=True, text=True, timeout=1800, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError) as error:
        raise RuntimeError(str(error)[:120])
    if r.returncode != 0:
        # pkexec: 126 is the password dialog dismissed, 127 not allowed.
        if argv[0] == "pkexec" and r.returncode in (126, 127):
            raise RuntimeError("沒有輸入密碼，取消了")
        raise RuntimeError((r.stderr.strip().splitlines() or ["失敗"])[-1][:120])
    lines = [l for l in r.stdout.strip().splitlines() if l.strip()]
    return lines[-1][:120] if lines else "完成"


# ---- the jobs ----------------------------------------------------------------------

def with_jobs(change):
    """Reads jobs.json under a lock, lets change edit the list, writes it back."""
    os.makedirs(RUNTIME, exist_ok=True)
    with open(os.path.join(RUNTIME, "jobs.lock"), "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        try:
            with open(JOBS) as f:
                jobs = json.load(f).get("jobs", [])
            if not isinstance(jobs, list):
                jobs = []
        except (OSError, ValueError, AttributeError):
            jobs = []
        result = change(jobs)
        # Finished ones are kept an hour, then let go.
        now = time.time()
        jobs[:] = [j for j in jobs if j.get("state") in ACTIVE or now - j.get("endedAt", now) < 3600][-30:]
        tmp = JOBS + ".tmp"
        with open(tmp, "w") as f:
            json.dump({"jobs": jobs}, f, ensure_ascii=False)
        os.replace(tmp, JOBS)
        return result


def set_job(id_, **fields):
    def change(jobs):
        for job in jobs:
            if job.get("id") == id_ and job.get("state") in ACTIVE:
                job.update(fields)
                return
        # A new run of it takes the place of the last one's result.
        jobs[:] = [j for j in jobs if j.get("id") != id_]
        jobs.append(dict({"id": id_}, **fields))
    with_jobs(change)


def alive(job):
    pid = job.get("pid")
    # Just handed to systemd-run, and not yet said where it is.
    if job.get("state") == "queued" and time.time() - job.get("startedAt", 0) < 60:
        return True
    if not isinstance(pid, int):
        return False
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


def current_jobs():
    def change(jobs):
        # A job whose process is gone without saying so (a reboot of the
        # shell does not stop it; a crash might) is marked as such.
        for job in jobs:
            if job.get("state") in ACTIVE and not alive(job):
                job.update(state="failed", note="中途停掉了", endedAt=time.time())
        return [dict(j) for j in jobs]
    return with_jobs(change)


def start(id_, wait):
    procs = processes()
    item = next((i for i in checks(procs) if i["id"] == id_), None)
    if not item or not fix_for(id_):
        return {"ok": False, "error": "沒有這個項目"}
    if any(j.get("id") == id_ and j.get("state") in ACTIVE for j in current_jobs()):
        return {"ok": True, "already": True}
    if item["busy"] and not wait:
        return {"ok": False, "busy": item["busy"]}
    set_job(id_, label=item["label"], state="queued", startedAt=time.time(), note="")
    launch(["run", id_, "wait" if wait else "now"], id_)
    return {"ok": True}


def start_all(wait):
    """Every item that wants it, in one background job. Without wait, the
    ones in use are left out (and named); with it, they wait their turn."""
    procs = processes()
    active = {j.get("id") for j in current_jobs() if j.get("state") in ACTIVE}
    todo = [i for i in checks(procs) if i["need"] and i["id"] not in active and fix_for(i["id"])]
    busy = [i for i in todo if i["busy"]]
    if not wait:
        todo = [i for i in todo if not i["busy"]]
    if not todo:
        return {"ok": True, "started": [], "busy": [i["label"] for i in busy]}
    for item in todo:
        set_job(item["id"], label=item["label"], state="queued", startedAt=time.time(), note="")
    launch(["run-all", "wait" if wait else "now"] + [i["id"] for i in todo], "all")
    return {"ok": True, "started": [i["label"] for i in todo],
            "skipped": [] if wait else [i["label"] for i in busy]}


def launch(args, name):
    argv = [sys.executable, "-I", SELF] + args
    unit = "coolant-optimize-%s-%d" % ("".join(c if c.isalnum() else "-" for c in name), int(time.time()))
    # Its own scope under the user's manager: outlives a reload of the shell,
    # and gets the CPU and the disk only when nothing else wants them.
    scoped = ["systemd-run", "--user", "--quiet", "--collect", "--no-block", "--unit=" + unit,
              "--nice=19", "-p", "CPUWeight=idle", "-p", "IOWeight=1", "-p", "IOSchedulingClass=idle"] + argv
    started = False
    if shutil.which("systemd-run"):
        r = command_ok(scoped, timeout=10)
        started = bool(r and r.returncode == 0)
    if not started:
        subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True, close_fds=True)


def job(id_, wait):
    fix = fix_for(id_)
    label = id_
    try:
        procs = processes()
        item = next((i for i in checks(procs) if i["id"] == id_), None)
        label = item["label"] if item else id_
        if fix is None or item is None:
            raise RuntimeError("沒有這個項目")
        try:
            os.nice(19)
        except OSError:
            pass
        # Busy: waits, without touching anything, until it is not. Half a day at most.
        deadline = time.time() + 12 * 3600
        while item and item["busy"]:
            if not wait:
                raise RuntimeError(item["busy"] + " 正在執行，沒有動它")
            set_job(id_, label=label, state="waiting", pid=os.getpid(), note="等 %s 停下來" % item["busy"])
            if time.time() > deadline:
                raise RuntimeError("等太久，%s 一直在執行，沒有動它" % item["busy"])
            time.sleep(30)
            item = next((i for i in checks(processes()) if i["id"] == id_), None)
        note = "等你輸入密碼…" if item and item.get("root") else ""
        set_job(id_, label=label, state="running", pid=os.getpid(), note=note, runningAt=time.time())
        result = fix()
        set_job(id_, label=label, state="done", note=str(result)[:120], endedAt=time.time())
    except Exception as error:  # noqa: BLE001 -- whatever happened is the job's note
        set_job(id_, label=label, state="failed", note=str(error)[:120], endedAt=time.time())


def run_root(items):
    """The root fixes of items under one pkexec; each item's job told how it went."""
    for item in items:
        set_job(item["id"], label=item["label"], state="running", pid=os.getpid(), note="等你輸入密碼…", runningAt=time.time())
    script = "".join("( %s ) >/dev/null 2>&1; echo \"@@%s $?\"\n" % (ROOT_CMDS[i["id"]], i["id"]) for i in items)
    try:
        r = subprocess.run(["pkexec", "sh", "-c", script], capture_output=True, text=True, timeout=3600, stdin=subprocess.DEVNULL)
        code, out = r.returncode, r.stdout
    except (OSError, subprocess.SubprocessError) as error:
        code, out = -1, ""
    said = {}
    for line in out.splitlines():
        if line.startswith("@@") and " " in line:
            key, _, status = line[2:].partition(" ")
            said[key] = status.strip()
    for item in items:
        status = said.get(item["id"])
        if status == "0":
            set_job(item["id"], label=item["label"], state="done", note="完成", endedAt=time.time())
        elif status is None:
            note = "沒有輸入密碼，取消了" if code in (126, 127) else "沒做成"
            set_job(item["id"], label=item["label"], state="failed", note=note, endedAt=time.time())
        else:
            set_job(item["id"], label=item["label"], state="failed", note="沒做成（%s）" % status, endedAt=time.time())


def job_all(ids, wait):
    """One after another: what nobody is using first, the ones needing the
    password together, and then, with wait, each one in use once it stops."""
    try:
        os.nice(19)
    except OSError:
        pass
    deadline = time.time() + 12 * 3600
    pending = list(ids)
    while pending:
        items = {i["id"]: i for i in checks(processes())}
        ready, root = [], []
        for id_ in list(pending):
            item = items.get(id_)
            if item is None or not fix_for(id_):
                set_job(id_, state="failed", note="沒有這個項目", endedAt=time.time())
                pending.remove(id_)
            elif not item["busy"]:
                (root if id_ in ROOT_CMDS else ready).append(item)
                pending.remove(id_)
            elif not wait:
                set_job(id_, label=item["label"], state="failed", note=item["busy"] + " 正在執行，沒有動它", endedAt=time.time())
                pending.remove(id_)
            else:
                set_job(id_, label=item["label"], state="waiting", pid=os.getpid(), note="等 %s 停下來" % item["busy"])
        for item in ready:
            set_job(item["id"], label=item["label"], state="running", pid=os.getpid(), note="", runningAt=time.time())
            try:
                result = fix_for(item["id"])()
                set_job(item["id"], label=item["label"], state="done", note=str(result)[:120], endedAt=time.time())
            except Exception as error:  # noqa: BLE001
                set_job(item["id"], label=item["label"], state="failed", note=str(error)[:120], endedAt=time.time())
        if root:
            run_root(root)
        if not pending:
            break
        if time.time() > deadline:
            for id_ in pending:
                set_job(id_, state="failed", note="等太久，一直在執行，沒有動它", endedAt=time.time())
            break
        time.sleep(30)


def main(args):
    what = args[0] if args else "scan"
    if what == "scan":
        procs = processes()
        items = checks(procs)
        for i in items:
            i.pop("stray", None)
        print(json.dumps({"items": items, "jobs": current_jobs()}, ensure_ascii=False))
    elif what == "start" and len(args) >= 2 and args[1] == "all":
        print(json.dumps(start_all(len(args) > 2 and args[2] == "wait"), ensure_ascii=False))
    elif what == "run-all" and len(args) >= 3:
        job_all(args[2:], args[1] == "wait")
    elif what == "start" and len(args) >= 2:
        print(json.dumps(start(args[1], len(args) > 2 and args[2] == "wait"), ensure_ascii=False))
    elif what == "run" and len(args) >= 3:
        job(args[1], args[2] == "wait")
    elif what == "clear":
        with_jobs(lambda jobs: jobs.__setitem__(slice(None), [j for j in jobs if j.get("state") in ACTIVE]))
    elif what == "jobs":
        print(json.dumps({"jobs": current_jobs()}, ensure_ascii=False))
    else:
        sys.stderr.write(__doc__)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
