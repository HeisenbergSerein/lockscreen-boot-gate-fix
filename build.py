#!/usr/bin/env python3
"""确定性打包两版：v2.1 RRO 线（module/，八文件）与 v1.3 主题线热修
（variants/theme-1.3/，七文件）。RRO payload 由 payload-src/ 源码构建并以
固定发布密钥自签（v1+v2），私钥不进仓库；build.py 只校验其哈希后打包。
v1.3 versionCode=5、2.1 versionCode=6，递增避免降级混乱。"""
import hashlib
import io
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent
DATE = (2009, 1, 1, 8, 0, 0)
RRO_SHA = "bd578a8468084f26889dc22d9b24033a2d3f1f386c73a298717e1be64ce119ac"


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
    src = ROOT / "module" / "payload-src" / "theme"
    theme_payload = stored_zip([
        ("theme_values.xml", (src / "theme_values.xml").read_bytes()),
        ("nightmode/theme_values.xml", (src / "nightmode" / "theme_values.xml").read_bytes()),
    ])
    print("theme payload sha256", hashlib.sha256(theme_payload).hexdigest())
    rro = (ROOT / "module" / "bootgate-overlay.payload").read_bytes()
    assert hashlib.sha256(rro).hexdigest() == RRO_SHA, "RRO payload 哈希不符，拒绝打包"
    print("rro payload sha256", RRO_SHA)
    web = ROOT / "module" / "webroot"
    outs = [
        ("lockscreen-boot-gate-fix-2.1.zip", [
            ("module.prop", (ROOT / "module" / "module.prop").read_bytes()),
            ("action.sh", (ROOT / "module" / "action.sh").read_bytes(), 0o100770),
            ("uninstall.sh", (ROOT / "module" / "uninstall.sh").read_bytes(), 0o100770),
            ("bootgate-overlay.payload", rro),
            ("framework-res.payload", theme_payload),
            ("webroot/index.html", (web / "index.html").read_bytes()),
            ("webroot/kernelsu.js", (web / "kernelsu.js").read_bytes()),
            ("webroot/LICENSE-kernelsu.txt", (web / "LICENSE-kernelsu.txt").read_bytes()),
        ]),
        ("lockscreen-boot-gate-fix-1.3.zip", [
            ("module.prop", (ROOT / "variants/theme-1.3/module.prop").read_bytes()),
            ("action.sh", (ROOT / "variants/theme-1.3/action.sh").read_bytes(), 0o100770),
            ("uninstall.sh", (ROOT / "variants/theme-1.3/uninstall.sh").read_bytes(), 0o100770),
            ("framework-res.payload", theme_payload),
            ("webroot/index.html", (ROOT / "variants/theme-1.3/webroot/index.html").read_bytes()),
            ("webroot/kernelsu.js", (web / "kernelsu.js").read_bytes()),
            ("webroot/LICENSE-kernelsu.txt", (web / "LICENSE-kernelsu.txt").read_bytes()),
        ]),
    ]
    for name, entries in outs:
        out = ROOT / name
        out.write_bytes(stored_zip(entries))
        print(out.name, out.stat().st_size, hashlib.sha256(out.read_bytes()).hexdigest())


if __name__ == "__main__":
    main()
