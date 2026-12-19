"""在独立目录运行 Windows Sub 的整战及三管练习检查。"""
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def main():
    folder = ROOT / "windows/build"
    folder.mkdir(parents=True, exist_ok=True)
    out = Path(tempfile.mkdtemp(prefix="futari15-check-", dir=folder))
    print(out, flush=True)
    prepare = runpy.run_path(str(ROOT / "tools/th3x-tests/native_engine.py"))["prepare"]
    prepare(out)
    shutil.copy2(Path(__file__).with_suffix(".lua"), out / "native_test.lua")
    for bar in ("", "1", "2", "3"):
        label = bar or "all"
        log = out / "futari.log"
        startup = subprocess.STARTUPINFO()
        startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = subprocess.SW_HIDE
        subprocess.run([str(out / "LuaSTGSub.exe")], cwd=out, check=True,
                       env=dict(os.environ, FUTARI_SINGLE=bar), timeout=120,
                       startupinfo=startup)
        boot = (out / "native-boot.log").read_text("utf8")
        if boot:
            raise RuntimeError(boot)
        text = log.read_text("utf8")
        print(text, flush=True)
        if not text.splitlines()[-1].startswith("结束 "):
            raise RuntimeError("未通过 " + label)
        log.rename(out / ("futari-" + label + ".log"))
        folder = out / "snapshot" / label
        folder.mkdir()
        for p in (out / "snapshot").glob("ultra-*.png"):
            p.rename(folder / p.name)
        if not (folder / ("ultra-" + (bar or "1") + "-480.png")).is_file():
            raise RuntimeError("缺少实机截图 " + label)


if __name__ == "__main__":
    main()
