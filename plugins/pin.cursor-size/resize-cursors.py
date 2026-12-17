import os
from pathlib import Path
from struct import pack, unpack_from
from subprocess import run
import sys
from tempfile import NamedTemporaryFile


def add_size(path, target):
    data = path.read_bytes()
    count, = unpack_from("<I", data, 12)
    frames = [unpack_from("<3I", data, 16 + 12 * i) for i in range(count)]
    sizes = {size for _, size, _ in frames}
    if target in sizes:
        return
    source_size = min(sizes.intersection({32, 48, 64, 96, 128}), key=lambda size: (abs(size - target), -size))
    sizes_to_frames = []
    for kind, size, offset in frames:
        header, _, _, version, width, height, x, y, delay = unpack_from("<9I", data, offset)
        pixels = data[offset + header:offset + header + width * height * 4]
        sizes_to_frames.append((kind, size, data[offset:offset + header] + pixels))
        if size != source_size:
            continue
        # Resize premultiplied color and alpha channels as independent data.
        scaled = run(
            ["magick", "-size", f"{width}x{height}", "-depth", "8", "cmyk:-",
             "-filter", "Triangle", "-resize", f"{target}x{target}!", "-depth", "8", "cmyk:-"],
            input=pixels, stdout=-1, check=True,
        ).stdout
        if len(scaled) != target * target * 4:
            raise ValueError(f"Unexpected pixel count for {path.name}")
        hot_x = min(target - 1, round(x * target / width))
        hot_y = min(target - 1, round(y * target / height))
        frame = pack("<9I", 36, kind, target, version, target, target, hot_x, hot_y, delay)
        sizes_to_frames.append((kind, target, frame + scaled))

    sizes_to_frames.sort(key=lambda entry: entry[1])
    offset = 16 + 12 * len(sizes_to_frames)
    table = []
    for kind, size, frame in sizes_to_frames:
        table.append(pack("<3I", kind, size, offset))
        offset += len(frame)
    with NamedTemporaryFile(dir=path.parent, prefix=".", delete=False) as staged:
        try:
            staged.write(data[:12] + pack("<I", len(table)) + b"".join(table))
            for _, _, frame in sizes_to_frames:
                staged.write(frame)
            staged.close()
            os.replace(staged.name, path)
        finally:
            Path(staged.name).unlink(missing_ok=True)


directory = Path(sys.argv[1])
size = int(sys.argv[2])
for cursor in directory.iterdir():
    if cursor.is_file() and not cursor.is_symlink() and not cursor.name.startswith("."):
        add_size(cursor, size)
