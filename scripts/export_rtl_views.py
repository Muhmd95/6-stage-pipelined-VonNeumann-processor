"""Batch-export isolated Quartus RTL Viewer PDFs on an unlocked Windows desktop.

Uses the already elaborated projects in %LOCALAPPDATA%/Temp/opencode/
quartus_schema_static. Never edits the repository's Quartus project/QSF.
Run: python scripts/export_rtl_views.py [part ...]
"""
from __future__ import annotations

import ctypes
import io
import os
import subprocess
import sys
import time
from ctypes import wintypes
from pathlib import Path

from pypdf import PdfReader, PdfWriter
from reportlab.pdfgen import canvas

REPO = Path(__file__).resolve().parent.parent
BUILD = Path(os.environ["LOCALAPPDATA"]) / "Temp" / "opencode" / "quartus_schema_static"
OUT = REPO / "Schema" / "rtl_viewer"
GUI = Path(r"C:\intelFPGA_lite\20.1\quartus\bin64\quartus.exe")
SHELL = GUI.with_name("quartus_sh.exe")
PARTS = [
    "de1soc_top", "processor_top", "alu", "hazard_detection_unit",
    "control_unit", "forwarding_unit", "register_file", "ccr",
    "branch_unit", "target_adder", "stack_pointer", "memory_stage",
    "m10k_wrapper", "writeback_mux", "pc_reg", "pc_mux", "if_id_reg",
    "id_ex1_reg", "ex1_ex2_reg", "ex2_mem_reg", "mem_wb_reg",
    "dynamic_predictor", "dynamic_predictor_enabled",
]

user32 = ctypes.WinDLL("user32", use_last_error=True)
ENUMPROC = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
user32.EnumWindows.argtypes = [ENUMPROC, wintypes.LPARAM]
user32.GetWindowTextLengthW.argtypes = [wintypes.HWND]
user32.GetWindowTextW.argtypes = [wintypes.HWND, wintypes.LPWSTR, ctypes.c_int]
user32.GetWindowThreadProcessId.argtypes = [
    wintypes.HWND, ctypes.POINTER(wintypes.DWORD)
]
user32.SendInput.argtypes = [wintypes.UINT, ctypes.c_void_p, ctypes.c_int]
user32.SendInput.restype = wintypes.UINT
user32.SetForegroundWindow.argtypes = [wintypes.HWND]
user32.SetForegroundWindow.restype = wintypes.BOOL

ALT, CONTROL, ESC = 0x12, 0x11, 0x1B
HOME, DOWN, RIGHT, ENTER = 0x24, 0x28, 0x27, 0x0D
F, T, N, A, R, V = 0x46, 0x54, 0x4E, 0x41, 0x52, 0x56
KEYUP, UNICODE = 2, 4


class KeyInput(ctypes.Structure):
    _fields_ = [
        ("vk", wintypes.WORD), ("scan", wintypes.WORD),
        ("flags", wintypes.DWORD), ("time", wintypes.DWORD),
        ("extra", ctypes.c_size_t),
    ]


class InputUnion(ctypes.Union):
    # INPUT is 40 bytes on 64-bit Windows; its union also holds MOUSEINPUT.
    _fields_ = [("key", KeyInput), ("mouse_padding", ctypes.c_byte * 32)]


class Input(ctypes.Structure):
    _fields_ = [("type", wintypes.DWORD), ("data", InputUnion)]


def windows(pid: int) -> list[tuple[int, str]]:
    result = []

    @ENUMPROC
    def visit(hwnd, _):
        owner = wintypes.DWORD()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(owner))
        if owner.value == pid and user32.IsWindowVisible(hwnd):
            n = user32.GetWindowTextLengthW(hwnd)
            if n:
                buffer = ctypes.create_unicode_buffer(n + 1)
                user32.GetWindowTextW(hwnd, buffer, n + 1)
                result.append((hwnd, buffer.value))
        return True

    user32.EnumWindows(visit, 0)
    return result


def window(pid: int, name: str, timeout: int = 60) -> int:
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        for hwnd, title in windows(pid):
            if name in title:
                return hwnd
        time.sleep(0.25)
    raise TimeoutError(f"{name} did not open; visible windows: {windows(pid)}")


def key(vk: int, up: bool = False):
    user32.keybd_event(vk, 0, KEYUP if up else 0, 0)
    time.sleep(0.06)


def tap(vk: int):
    key(vk)
    key(vk, True)


def chord(modifier: int, letter: int):
    key(modifier)
    key(letter)
    key(letter, True)
    key(modifier, True)


def foreground(hwnd: int):
    # Alt release grants permission to foreground a Quartus window.
    key(ALT)
    key(ALT, True)
    user32.ShowWindow(hwnd, 9)
    if not user32.SetForegroundWindow(hwnd):
        raise RuntimeError("Cannot activate Quartus; unlock the Windows desktop")
    time.sleep(0.3)


def type_unicode(text: str):
    for character in text:
        for flags in (UNICODE, UNICODE | KEYUP):
            event = Input(
                type=1, data=InputUnion(key=KeyInput(0, ord(character), flags, 0, 0))
            )
            sent = user32.SendInput(
                1, ctypes.cast(ctypes.byref(event), ctypes.c_void_p),
                ctypes.sizeof(Input),
            )
            if sent != 1:
                raise ctypes.WinError(ctypes.get_last_error())


def add_header(path: Path, heading: str):
    """Stamp a separate top margin: don't cover Quartus's vector schematic."""
    source = PdfReader(str(path))
    dest = PdfWriter()
    for original in source.pages:
        width, height = float(original.mediabox.width), float(original.mediabox.height)
        page = dest.add_blank_page(width=width, height=height + 28)
        page.merge_translated_page(original, 0, 0)
        pdf = io.BytesIO()
        c = canvas.Canvas(pdf, pagesize=(width, height + 28))
        c.setFont("Helvetica", 7)
        c.drawString(10, height + 9, heading[:135])
        c.save()
        pdf.seek(0)
        page.merge_page(PdfReader(pdf).pages[0])
    dest.add_metadata({"/Title": heading, "/Creator": "Quartus RTL Viewer"})
    staged = path.with_suffix(".stamped.pdf")
    with staged.open("wb") as file:
        dest.write(file)
    os.replace(staged, path)


def project(part: str) -> Path:
    directory = BUILD if part == "de1soc_top" else BUILD / part
    qpf = directory / "Schema_RTL.qpf"
    if not qpf.is_file():
        raise FileNotFoundError(qpf)
    return qpf


def existing_pid(qpf: Path) -> int | None:
    # Only reuse a previous Quartus GUI when its window identifies this
    # isolated project. Do not close unrelated Quartus instances.
    import subprocess as sp

    query = sp.run(
        ["powershell", "-NoProfile", "-Command",
         "Get-CimInstance Win32_Process -Filter \"name='quartus.exe'\" | "
         "Select-Object -ExpandProperty ProcessId"],
        capture_output=True, text=True,
    )
    identity = qpf.with_suffix("").as_posix().lower()
    for text in query.stdout.splitlines():
        if text.strip().isdigit():
            pid = int(text.strip())
            if any(identity in title.lower()
                   for _, title in windows(pid)):
                return pid
    return None


def export(part: str, sha: str, version: str):
    qpf = project(part)
    mode = "dynamic" if part == "dynamic_predictor_enabled" else "static"
    top = "de1soc_top" if part == "de1soc_top" else (
        "dynamic_predictor" if part == "dynamic_predictor_enabled" else part
    )
    outfile = OUT / f"{part}_{mode}_{sha[:8]}_quartus_rtl.pdf"
    if outfile.exists():
        print(f"SKIP (already exists): {outfile.name}", flush=True)
        return

    pid = existing_pid(qpf)
    spawned = None
    if pid is None:
        spawned = subprocess.Popen([str(GUI), str(qpf)], cwd=qpf.parent)
        pid = spawned.pid
    try:
        prior_windows = windows(pid)
        already_viewing = any("RTL Viewer" in title for _, title in prior_windows)
        pending_export = next(
            (hwnd for hwnd, title in prior_windows if "Export as" in title), None
        )
        main = (
            window(pid, "Quartus Prime Lite Edition", timeout=90)
            if not already_viewing else None
        )
        if main is not None:
            time.sleep(2.5)
            for _ in range(3):
                foreground(main)
                tap(ESC)
                tap(ESC)
                time.sleep(0.15)
                chord(ALT, T)
                time.sleep(0.3)
                tap(V)
                time.sleep(0.3)
                tap(ENTER)
                try:
                    viewer = window(pid, "RTL Viewer", timeout=20)
                    break
                except TimeoutError:
                    tap(ESC)
                    tap(ESC)
            else:
                viewer = window(pid, "RTL Viewer", timeout=30)
            time.sleep(4.0)
        elif pending_export is None:
            viewer = window(pid, "RTL Viewer", timeout=90)
            time.sleep(4.0)
        else:
            viewer = next(
                (h for h, t in prior_windows if "RTL Viewer" in t), None
            )

        for attempt in range(5):
            if pending_export is None:
                foreground(viewer)
                key(ESC)
                time.sleep(0.1)
                chord(ALT, F)
                time.sleep(0.15)
                key(DOWN)              # File -> Export...
                key(ENTER)
            save = pending_export or window(pid, "Export as", timeout=30)
            pending_export = None
            foreground(save)
            chord(ALT, N)              # File name field in Windows Save As
            chord(CONTROL, A)
            type_unicode(str(outfile))
            key(ENTER)

            until = time.monotonic() + 90
            retry = False
            while time.monotonic() < until:
                if outfile.is_file() and outfile.stat().st_size > 1000:
                    break
                err = next(
                    (h for h, t in windows(pid) if t == "Quartus Prime"), None
                )
                if err is not None:
                    foreground(err)
                    key(ENTER)
                    time.sleep(4.0)
                    retry = True
                    break
                time.sleep(0.25)
            else:
                raise TimeoutError(f"PDF not written: {outfile}")
            if not retry:
                break
        else:
            raise RuntimeError(f"Export failed after retries: {outfile}")

        time.sleep(0.3)

        add_header(
            outfile,
            f"{top} | {mode} prediction | {version} | "
            f"revision {sha} | RTL Viewer",
        )
        print(f"OK {part}: {outfile.stat().st_size} bytes", flush=True)
    finally:
        # Leave pre-existing GUI windows alone. Close only our own new instance.
        if spawned is not None:
            for hwnd, title in windows(pid):
                if "RTL Viewer" in title or "Quartus Prime Lite Edition" in title:
                    user32.PostMessageW(hwnd, 0x0010, 0, 0)


def main():
    if os.name != "nt":
        raise SystemExit("Windows GUI required")
    requested = sys.argv[1:] or PARTS
    unknown = set(requested) - set(PARTS)
    if unknown:
        raise SystemExit(f"Unknown parts: {sorted(unknown)}")
    if not GUI.is_file():
        raise FileNotFoundError(GUI)
    sha = subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=REPO, text=True
    ).strip()
    version = subprocess.check_output(
        [str(SHELL), "--version"], text=True
    ).splitlines()[1].strip()
    OUT.mkdir(parents=True, exist_ok=True)
    failures = []
    for part in requested:
        try:
            export(part, sha, version)
        except Exception as exc:
            failures.append(part)
            print(f"FAILED {part}: {exc}", flush=True)
    print(f"Exported views: {OUT}")
    if failures:
        raise SystemExit(f"Failed parts: {', '.join(failures)}")


if __name__ == "__main__":
    main()
