"""Windows recovery suite. Run python debug/verify.py --godot PATH [--windowed]."""
import argparse
import concurrent.futures
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--godot", type=Path, default=ROOT / "Godot_v4.7.2-stable_win64_console.exe")
parser.add_argument("--resolution", choices=["1280x720", "1920x1080"], default="1280x720")
parser.add_argument("--windowed", action="store_true")
parser.add_argument("--jobs", type=int, default=1)
parser.add_argument("checks", nargs="*")
args = parser.parse_args()
godot = args.godot.resolve()
if args.jobs < 1:
    parser.error("jobs must be positive")
version = subprocess.check_output([godot, "--version"], text=True).strip()
if not version.startswith("4.7.2."):
    raise SystemExit(version)
out = Path(tempfile.mkdtemp(prefix="T3D-check-"))
print(version, out, flush=True)
base = out / "project"
shutil.copytree(ROOT, base, ignore=shutil.ignore_patterns(
    ".git", ".godot", "build", "*.exe", ".captures", ".tmpview", "override.cfg"))
env = dict(os.environ, T3D_TRACE="1")


def isolate(folder, name):
    # Keep the legacy migration sibling outside the normal app_userdata tree.
    (folder / "override.cfg").write_text(
        '[application]\nconfig/use_custom_user_dir=true\n'
        f'config/custom_user_dir_name="T3DChecks/{out.name}/{name}/game"\n',
        encoding="ascii")


def run(folder, name, options):
    log = out / (name + ".log")
    start = time.monotonic()
    with log.open("wb") as stream:
        proc = subprocess.Popen([godot, "--path", folder, *options], env=env,
                                stdout=stream, stderr=subprocess.STDOUT)
        try:
            code = proc.wait(timeout=180)
        except subprocess.TimeoutExpired:
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], check=False)
            proc.wait()
            code = "timeout"
    data = log.read_text(encoding="utf-8", errors="replace")
    status = "PASS" if code == 0 else "FAIL"
    # Preserve the expected v1 rejection in the raw log.
    if name == "gameplay_integration_check" and "GAMEPLAY PASS: v1 saves are rejected outright" in data:
        data = re.sub(r"^ERROR: LOAD: World format changed .*found save v1\.0, this build writes v4\)$", "", data, flags=re.M)
    if code in ("timeout", 4294967295, -1):
        status = "INCONCLUSIVE"
    elif "SCRIPT ERROR:" in data or "Parse Error:" in data:
        status = "FAIL"
    elif code == 0 and re.search(r"^ERROR:|instances were leaked", data, re.M):
        status = "INCONCLUSIVE"
    row = f"{name} {status} {code} {time.monotonic()-start:.2f}"
    print(row, flush=True)
    return row


isolate(base, "import")
rows = [run(base, "import", ["--headless", "--import"])]
if " PASS " not in rows[0]:
    raise SystemExit(1)
checks = args.checks or sorted(p.stem for p in (base / "debug").glob("*.gd")
                               if p.stem.endswith(("_check", "_test")))
if any(not re.fullmatch(r"\w+", n) or not (base / "debug" / (n+".gd")).is_file() for n in checks):
    raise SystemExit("Unknown check")
mode = ["--windowed", "--resolution", args.resolution] if args.windowed else ["--headless"]


def batch(index):
    folder = base if args.jobs == 1 else out / str(index)
    if folder != base:
        shutil.copytree(base, folder)
    results = []
    for n in checks[index::args.jobs]:
        isolate(folder, n)
        for phase in (["save", "load"] if n in ("m1_roundtrip_test", "save_restart_test") else [""]):
            options = [*mode, "--script", f"res://debug/{n}.gd"]
            if phase:
                options.extend(["--", phase])
            results.append(run(folder, n + ("_" + phase if phase else ""), options))
    return results


with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
    for batch_rows in pool.map(batch, range(args.jobs)):
        rows.extend(batch_rows)
(out / "results.txt").write_text("check status exit seconds\n" + "\n".join(sorted(rows)) + "\n")
raise SystemExit(int(any(" PASS " not in row for row in rows)))
