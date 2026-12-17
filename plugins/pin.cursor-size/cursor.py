from hashlib import sha256
import os
from pathlib import Path
from struct import pack, unpack_from
import subprocess
import sys
from tempfile import NamedTemporaryFile, TemporaryDirectory
import fcntl
import re

from resize_cursors import ensure_size

BASE = "Breeze-Snow-HD"
CONFIG = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config") / "hypr"
ICONS = Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share") / "icons"
STATE = CONFIG / "breeze-cursor-size"
IMAGE_TYPES = ("image/png", "image/webp", "image/jpeg", "image/bmp")
IMAGE_LIMIT = 24 * 1024 * 1024
THEME_PATTERN = re.compile(r"Breeze-Snow-HD|Pasted-Cursor-[0-9a-f]{16}")


def state():
    fields = STATE.read_text().split()
    size = int(fields[0])
    theme = fields[1] if len(fields) == 2 else BASE
    if not 32 <= size <= 300 or size % 4 or not THEME_PATTERN.fullmatch(theme):
        raise ValueError("Invalid cursor settings")
    return size, theme


def command(*args, **kwargs):
    return subprocess.run(args, check=True, capture_output=True, timeout=15, **kwargs).stdout


def run_magick(*args):
    return command("magick", "-limit", "width", "8192", "-limit", "height", "8192",
                   "-limit", "area", "64MP", "-limit", "memory", "192MiB",
                   "-limit", "map", "256MiB", "-limit", "disk", "256MiB", *args)


def clipboard_image():
    types = command("wl-paste", "--list-types").decode().splitlines()
    for mime in IMAGE_TYPES:
        if mime in types:
            break
    else:
        raise ValueError("No supported image on the clipboard")
    # Read at most one byte above the limit, even if the clipboard offer is huge.
    with TemporaryDirectory(prefix="cursor-clipboard-") as tmp:
        path = Path(tmp) / "clip"
        subprocess.run(["timeout", "10", "bash", "-o", "pipefail", "-c",
                        'wl-paste --no-newline --type "$1" | head -c "$2" > "$3"',
                        "clipboard-image", mime, str(IMAGE_LIMIT + 1), str(path)],
                       check=False, stderr=subprocess.DEVNULL)
        return checked_image(path.read_bytes())


def checked_image(image):
    if not image or len(image) > IMAGE_LIMIT:
        raise ValueError("Unsupported clipboard image size")
    return image


def prepare_image(image, remove_background):
    with TemporaryDirectory(prefix="cursor-image-") as tmp:
        source = Path(tmp) / "source"
        source.write_bytes(checked_image(image))
        if image.startswith(b"\x89PNG\r\n\x1a\n"):
            decoder = "PNG"
        elif image.startswith(b"\xff\xd8\xff"):
            decoder = "JPEG"
        elif image.startswith(b"RIFF") and image[8:12] == b"WEBP":
            decoder = "WEBP"
        elif image.startswith(b"BM"):
            decoder = "BMP"
        else:
            raise ValueError("Unsupported image format")
        effects = []
        if remove_background:
            # A connected edge fill keeps matching colors inside the subject.
            effects = ["-fuzz", "12%", "-fill", "none", "-draw", "alpha 0,0 floodfill", "-trim", "+repage"]
        return run_magick(f"{decoder}:{source}[0]", "-auto-orient", "-colorspace", "sRGB",
                          "-resize", "1024x1024>", "-alpha", "set", *effects,
                          "-strip", "PNG32:-")


def atomic_write(path, content):
    with NamedTemporaryFile(dir=path.parent, delete=False) as staged:
        try:
            staged.write(content)
            staged.close()
            os.replace(staged.name, path)
        finally:
            Path(staged.name).unlink(missing_ok=True)


def create_pointer(theme, size):
    folder = ICONS / theme
    pointer = folder / "cursors" / "left_ptr"
    png = folder / "source.png"
    rgba = run_magick(str(png), "-resize", f"{size}x{size}", "-background", "none",
                      "-gravity", "NorthWest", "-extent", f"{size}x{size}",
                      "-depth", "8", "RGBA:-")
    if len(rgba) != size * size * 4 or not any(rgba[3::4]):
        raise ValueError("Image has no visible cursor")
    pixels = bytearray()
    for r, g, b, a in zip(rgba[0::4], rgba[1::4], rgba[2::4], rgba[3::4]):
        pixels.extend(((b * a + 127) // 255, (g * a + 127) // 255, (r * a + 127) // 255, a))
    kind = 0xfffd0002
    frames = {}
    if pointer.exists():
        previous = pointer.read_bytes()
        count, = unpack_from("<I", previous, 12)
        for i in range(count):
            _, nominal, offset = unpack_from("<3I", previous, 16 + 12 * i)
            frames[nominal] = previous[offset:offset + 36 + nominal * nominal * 4]
    frames[size] = pack("<9I", 36, kind, size, 1, size, size, 0, 0, 0) + pixels
    offset = 16 + len(frames) * 12
    indexes = []
    chunks = []
    for nominal, frame in sorted(frames.items()):
        indexes.append(pack("<3I", kind, nominal, offset))
        chunks.append(frame)
        offset += len(frame)
    atomic_write(pointer, b"Xcur" + pack("<3I", 16, 0x10000, len(frames)) + b"".join(indexes + chunks))
    for alias in ("default", "arrow", "top_left_arrow"):
        link = pointer.with_name(alias)
        if not link.is_symlink():
            link.symlink_to(pointer.name)


def save_image(image, remove_background):
    png = prepare_image(image, remove_background)
    theme = "Pasted-Cursor-" + sha256(png).hexdigest()[:16]
    folder = ICONS / theme
    (folder / "cursors").mkdir(parents=True, exist_ok=True)
    atomic_write(folder / "source.png", png)
    atomic_write(folder / "index.theme", f"[Icon Theme]\nName=Pasted Cursor\nInherits={BASE}\n".encode())
    return theme


def apply(size, theme):
    if command("hyprctl", "setcursor", theme, str(size)).strip() != b"ok":
        raise RuntimeError("Hyprland did not apply the cursor")
    command("gsettings", "set", "org.gnome.desktop.interface", "cursor-theme", theme)
    command("gsettings", "set", "org.gnome.desktop.interface", "cursor-size", str(size))


def main(args):
    action = args[0]
    if action == "get":
        print(*state())
        return
    with STATE.with_suffix(".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        previous = state()
        size, theme = previous
        if action == "size":
            size = int(args[1])
            if not 32 <= size <= 300 or size % 4:
                raise ValueError("Invalid cursor size")
        elif action == "paste":
            theme = save_image(clipboard_image(), args[1] == "remove")
        elif action == "restore":
            theme = BASE
        else:
            raise ValueError("Invalid action")

        ensure_size(ICONS / BASE / "cursors", size)
        if theme != BASE:
            create_pointer(theme, size)
        try:
            apply(size, theme)
            atomic_write(STATE, f"{size} {theme}\n".encode())
        except (OSError, RuntimeError, subprocess.SubprocessError):
            apply(*previous)
            raise
        print(size, theme)


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        print(str(error), file=sys.stderr)
        sys.exit(1)
