#!/usr/bin/env python3
"""确定性打包：产物恰含 module.prop、action.sh、uninstall.sh、framework-res.payload、webroot 三文件。"""
import hashlib
import io
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATE = (2009, 1, 1, 8, 0, 0)


def stored_zip(entries):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w", zipfile.ZIP_STORED) as z:
        for name, data, *mode in entries:
            info = zipfile.ZipInfo(name, DATE)
            info.create_system = 3
            info.create_version = 30
            info.extract_version = 10
            info.external_attr = (mode[0] if mode else 0o100660) << 16
            z.writestr(info, data)
    return buf.getvalue()


def main():
    src = ROOT / "module" / "payload-src"
    xml = (src / "theme_values.xml").read_bytes()
    payload = stored_zip([
        ("theme_values.xml", xml),
        ("nightmode/theme_values.xml", (src / "nightmode" / "theme_values.xml").read_bytes()),
    ])
    print("payload sha256", hashlib.sha256(payload).hexdigest())
    out = ROOT / "lockscreen-boot-gate-fix.zip"
    out.write_bytes(stored_zip([
        ("module.prop", (ROOT / "module" / "module.prop").read_bytes()),
        ("action.sh", (ROOT / "module" / "action.sh").read_bytes(), 0o100770),
        ("uninstall.sh", (ROOT / "module" / "uninstall.sh").read_bytes(), 0o100770),
        ("framework-res.payload", payload),
        ("webroot/index.html", (ROOT / "module" / "webroot" / "index.html").read_bytes()),
        ("webroot/kernelsu.js", (ROOT / "module" / "webroot" / "kernelsu.js").read_bytes()),
        ("webroot/LICENSE-kernelsu.txt", (ROOT / "module" / "webroot" / "LICENSE-kernelsu.txt").read_bytes()),
    ]))
    print(out.name, out.stat().st_size, hashlib.sha256(out.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
