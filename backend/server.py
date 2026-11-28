#!/usr/bin/env python3
"""
Kova Mobil v1.1.0 — Geliştirici: ADNAN YILMAZ
Hafif, sıfır harici Python bağımlılıklı, arka planda (CMD penceresiz) çalışan,
uzaktan erişimli (Cloudflare HTTPS Tüneli + Tailscale + PIN korumalı) ve
indirme sonrası geçici dosyaları otomatik silen kişisel medya arka ucu.
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import mimetypes
import os
import platform
import queue
import re
import secrets
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
import uuid
import webbrowser
from dataclasses import asdict, dataclass, field
from http import HTTPStatus
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

APP_VERSION = "2.0.3"
APP_AUTHOR = "ADNAN YILMAZ"
DEFAULT_PORT = int(os.environ.get("PORT") or os.environ.get("KOVA_PORT") or "8765")
BASE_DIR = Path(__file__).resolve().parent
WEB_DIR = BASE_DIR / "web"
DATA_DIR = Path(os.environ.get("KOVA_DATA_DIR", str(BASE_DIR / ".kova-data")))
SETTINGS_PATH = DATA_DIR / "settings.json"
PID_PATH = DATA_DIR / "server.pid"
LOG_PATH = DATA_DIR / "kova.log"
COOKIES_PATH = DATA_DIR / "cookies.txt"
TEMP_ROOT = Path(tempfile.gettempdir()) / "kova-mobil-tmp"

# Windows'ta hiçbir alt işlemde siyah CMD penceresi açılmaması için:
NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0) if sys.platform == "win32" else 0

VALID_KINDS = ("mp3", "m4a", "opus", "flac", "wav", "mp4", "mkv", "webm")
AUDIO_KINDS = ("mp3", "m4a", "opus", "flac", "wav")
COVER_UNSUPPORTED = ("wav", "webm")
VALID_BITRATES = (320, 256, 192, 128)
VALID_RESOLUTIONS = (4320, 2160, 1440, 1080, 720, 480, 360)


def ensure_dirs() -> None:
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    TEMP_ROOT.mkdir(parents=True, exist_ok=True)


def setup_silent_streams(silent: bool) -> None:
    """pythonw.exe ile konsolsuz çalışırken stdout/stderr None hatasını önler."""
    ensure_dirs()
    if silent or sys.stdout is None or sys.stderr is None:
        log_file = open(LOG_PATH, "a", encoding="utf-8", buffering=1)
        if silent or sys.stdout is None:
            sys.stdout = log_file
        if silent or sys.stderr is None:
            sys.stderr = log_file


def get_lan_ip() -> str:
    try:
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as s:
            s.connect(("8.8.8.8", 80))
            return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"


def find_binary(name: str) -> Optional[str]:
    local_bin = BASE_DIR / "bin"
    for c in (local_bin / name, local_bin / f"{name}.exe"):
        if c.is_file():
            return str(c)
    return shutil.which(name)


def get_binary_version(path: Optional[str], args: List[str]) -> Optional[str]:
    if not path:
        return None
    try:
        res = subprocess.run(
            [path, *args],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
            creationflags=NO_WINDOW,
        )
        out = (res.stdout or res.stderr or "").strip().splitlines()
        return out[0][:80] if out else "kurulu"
    except Exception:
        return "kurulu"


def get_tailscale_ip() -> Optional[str]:
    ts = find_binary("tailscale")
    if not ts:
        return None
    try:
        res = subprocess.run(
            [ts, "ip", "-4"],
            capture_output=True,
            text=True,
            timeout=4,
            check=False,
            creationflags=NO_WINDOW,
        )
        ip = (res.stdout or "").strip().splitlines()
        if ip and re.match(r"^\d+\.\d+\.\d+\.\d+$", ip[0]):
            return ip[0]
    except Exception:
        pass
    return None


def detect_engines() -> Dict[str, Any]:
    ytdlp = find_binary("yt-dlp")
    ffmpeg = find_binary("ffmpeg")
    deno = find_binary("deno")
    cloudflared = find_binary("cloudflared")
    return {
        "ytdlp": {"installed": bool(ytdlp), "path": ytdlp, "version": get_binary_version(ytdlp, ["--version"])},
        "ffmpeg": {"installed": bool(ffmpeg), "path": ffmpeg, "version": get_binary_version(ffmpeg, ["-version"])},
        "deno": {"installed": bool(deno), "path": deno, "version": get_binary_version(deno, ["--version"])},
        "cloudflared": {
            "installed": bool(cloudflared),
            "path": cloudflared,
            "version": get_binary_version(cloudflared, ["--version"]),
        },
    }


def generate_default_pin() -> str:
    return "".join(str(secrets.randbelow(10)) for _ in range(6))


def load_settings() -> Dict[str, Any]:
    defaults: Dict[str, Any] = {
        "defaultKind": "mp3",
        "defaultBitrate": 320,
        "defaultRes": 1080,
        "maxConcurrent": 2,
        "squareCover": True,
        "embedCover": True,
        "splitArtistTitle": False,
        "subtitles": [],
        "autoDeleteMinutes": 15,
        "deleteAfterDownload": True,
        "remotePin": "",
        "autoStartTunnel": True,
    }
    if SETTINGS_PATH.is_file():
        try:
            loaded = json.loads(SETTINGS_PATH.read_text(encoding="utf-8"))
            if isinstance(loaded, dict):
                defaults.update(loaded)
        except Exception:
            pass
    norm = normalize_settings(defaults)
    if not SETTINGS_PATH.is_file() or not defaults.get("remotePin"):
        save_settings(norm)
    return norm


def normalize_settings(raw: Dict[str, Any]) -> Dict[str, Any]:
    kind = str(raw.get("defaultKind", "mp3")).lower()
    if kind not in VALID_KINDS:
        kind = "mp3"
    try:
        bitrate = int(raw.get("defaultBitrate", 320))
    except (TypeError, ValueError):
        bitrate = 320
    if bitrate not in VALID_BITRATES:
        bitrate = 320
    try:
        res = int(raw.get("defaultRes", 1080))
    except (TypeError, ValueError):
        res = 1080
    if res not in VALID_RESOLUTIONS:
        res = 1080
    try:
        max_c = max(1, min(3, int(raw.get("maxConcurrent", 2))))
    except (TypeError, ValueError):
        max_c = 2
    try:
        auto_min = max(1, min(120, int(raw.get("autoDeleteMinutes", 15))))
    except (TypeError, ValueError):
        auto_min = 15
    subs = raw.get("subtitles", [])
    if not isinstance(subs, list):
        subs = []
    subs = [s for s in subs if s in ("tr", "en")]
    env_pin = os.environ.get("KOVA_PIN", "").strip()
    pin = re.sub(r"[^A-Za-z0-9]", "", str(env_pin or raw.get("remotePin", "")).strip())[:16]
    if len(pin) < 4:
        pin = generate_default_pin()
    return {
        "defaultKind": kind,
        "defaultBitrate": bitrate,
        "defaultRes": res,
        "maxConcurrent": max_c,
        "squareCover": bool(raw.get("squareCover", True)),
        "embedCover": bool(raw.get("embedCover", True)),
        "splitArtistTitle": bool(raw.get("splitArtistTitle", False)),
        "subtitles": subs,
        "autoDeleteMinutes": auto_min,
        "deleteAfterDownload": bool(raw.get("deleteAfterDownload", True)),
        "remotePin": pin,
        "autoStartTunnel": bool(raw.get("autoStartTunnel", True)),
    }


def save_settings(settings: Dict[str, Any]) -> Dict[str, Any]:
    ensure_dirs()
    norm = normalize_settings(settings)
    tmp = SETTINGS_PATH.with_suffix(".tmp")
    tmp.write_text(json.dumps(norm, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(SETTINGS_PATH)
    return norm



def get_cookies_file() -> Optional[str]:
    """Render Secret File (/etc/secrets/cookies.txt), KOVA_COOKIES_B64 veya KOVA_COOKIES degiskeninden cerez dosyasi hazirlar."""
    secret_file = Path("/etc/secrets/cookies.txt")
    if secret_file.is_file() and secret_file.stat().st_size > 10:
        ensure_dirs()
        shutil.copyfile(secret_file, COOKIES_PATH)
        try:
            os.chmod(COOKIES_PATH, 0o600)
        except Exception:
            pass
        return str(COOKIES_PATH)

    b64_val = os.environ.get("KOVA_COOKIES_B64", "").strip()
    raw_val = os.environ.get("KOVA_COOKIES", "").strip()
    content = ""
    if b64_val:
        try:
            content = base64.b64decode(b64_val).decode("utf-8", errors="replace")
        except Exception:
            content = ""
    elif raw_val:
        content = raw_val.replace("\r\n", "\n").replace("\\n", "\n")

    if content.strip():
        ensure_dirs()
        COOKIES_PATH.write_text(content, encoding="utf-8")
        try:
            os.chmod(COOKIES_PATH, 0o600)
        except Exception:
            pass
        return str(COOKIES_PATH)

    if COOKIES_PATH.is_file() and COOKIES_PATH.stat().st_size > 10:
        return str(COOKIES_PATH)
    return None


def is_valid_url(url: str) -> bool:
    try:
        parsed = urllib.parse.urlparse(url.strip())
        return parsed.scheme in ("http", "https") and bool(parsed.netloc)
    except Exception:
        return False


def build_ytdlp_command(
    ytdlp_bin: str,
    ffmpeg_bin: Optional[str],
    deno_bin: Optional[str],
    url: str,
    out_dir: Path,
    options: Dict[str, Any],
) -> List[str]:
    kind = str(options.get("kind", "mp3")).lower()
    if kind not in VALID_KINDS:
        kind = "mp3"
    bitrate = int(options.get("bitrate", 320))
    if bitrate not in VALID_BITRATES:
        bitrate = 320
    res = int(options.get("res", 1080))
    if res not in VALID_RESOLUTIONS:
        res = 1080
    embed_cover = bool(options.get("embedCover", True)) and (kind not in COVER_UNSUPPORTED)
    square_cover = bool(options.get("squareCover", True))
    split_artist = bool(options.get("splitArtistTitle", False))
    subtitles = [s for s in options.get("subtitles", []) if s in ("tr", "en")]

    cmd = [
        ytdlp_bin,
        "--newline",
        "--no-playlist",
        "--no-warnings",
        "--progress",
        "-o",
        str(out_dir / "%(title).120B.%(ext)s"),
    ]
    if ffmpeg_bin:
        cmd += ["--ffmpeg-location", str(Path(ffmpeg_bin).parent)]
    if deno_bin:
        cmd += ["--js-runtimes", f"deno:{deno_bin}"]
    else:
        node_bin = find_binary("node")
        if node_bin:
            cmd += ["--js-runtimes", f"node:{node_bin}"]
    cookies_file = get_cookies_file()
    if cookies_file:
        cmd += ["--cookies", cookies_file]

    if kind in AUDIO_KINDS:
        cmd += ["-f", "bestaudio/best", "-x", "--audio-format", kind]
        cmd += ["--audio-quality", f"{bitrate}K" if kind == "mp3" else "0"]
        cmd += ["--embed-metadata"]
        if split_artist:
            cmd += ["--parse-metadata", "title:%(artist)s - %(title)s"]
        if embed_cover:
            cmd += ["--embed-thumbnail", "--convert-thumbnails", "jpg"]
            if square_cover:
                cmd += [
                    "--ppa",
                    "ThumbnailsConvertor+ffmpeg_o:-c:v mjpeg -vf \"crop='min(iw,ih)':'min(iw,ih)'\"",
                ]
    else:
        if kind == "mp4":
            fmt = (
                f"bestvideo[height<={res}][vcodec^=avc1]+bestaudio[acodec^=mp4a]/"
                f"bestvideo[height<={res}][ext=mp4]+bestaudio[ext=m4a]/"
                f"bestvideo[height<={res}]+bestaudio/best[height<={res}]/best"
            )
            cmd += ["-f", fmt, "--merge-output-format", "mp4", "--remux-video", "mp4"]
        elif kind == "mkv":
            fmt = f"bestvideo[height<={res}]+bestaudio/best[height<={res}]/best"
            cmd += ["-f", fmt, "--merge-output-format", "mkv"]
        elif kind == "webm":
            fmt = (
                f"bestvideo[height<={res}][ext=webm]+bestaudio[ext=webm]/"
                f"bestvideo[height<={res}]+bestaudio/best[height<={res}]/best"
            )
            cmd += ["-f", fmt, "--merge-output-format", "webm"]

        cmd += ["--embed-metadata"]
        if embed_cover:
            cmd += ["--embed-thumbnail"]
        if subtitles:
            cmd += ["--write-subs", "--write-auto-subs", "--sub-langs", ",".join(subtitles), "--embed-subs"]

    cmd.append(url)
    return cmd


class TunnelManager:
    """Cloudflare Quick Tunnel'ı tamamen arka planda (CMD penceresiz) yönetir."""

    URL_RE = re.compile(r"https://[a-z0-9-]+\.trycloudflare\.com", re.IGNORECASE)

    def __init__(self, port: int) -> None:
        self.port = port
        self.lock = threading.Lock()
        self.proc: Optional[subprocess.Popen[str]] = None
        self.url: str = ""
        self.status: str = "stopped"  # stopped | starting | running | error
        self.error: str = ""

    def info(self) -> Dict[str, Any]:
        with self.lock:
            return {
                "installed": bool(find_binary("cloudflared")),
                "status": self.status,
                "url": self.url,
                "error": self.error,
            }

    def start(self) -> Dict[str, Any]:
        cf = find_binary("cloudflared")
        if not cf:
            with self.lock:
                self.status = "error"
                self.error = "cloudflared kurulu değil. kurulum-windows.bat veya brew ile kurun."
            return self.info()

        with self.lock:
            if self.proc and self.proc.poll() is None and self.status in ("starting", "running"):
                return {
                    "installed": True,
                    "status": self.status,
                    "url": self.url,
                    "error": self.error,
                }
            self.status = "starting"
            self.url = ""
            self.error = ""
            self.proc = subprocess.Popen(
                [cf, "tunnel", "--url", f"http://127.0.0.1:{self.port}", "--no-autoupdate"],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                encoding="utf-8",
                errors="replace",
                creationflags=NO_WINDOW,
            )
            proc = self.proc

        threading.Thread(target=self._watch, args=(proc,), daemon=True).start()
        return self.info()

    def _watch(self, proc: subprocess.Popen[str]) -> None:
        assert proc.stdout is not None
        for line in proc.stdout:
            m = self.URL_RE.search(line)
            if m:
                with self.lock:
                    self.url = m.group(0)
                    self.status = "running"
                    self.error = ""
        code = proc.wait()
        with self.lock:
            if self.proc is proc:
                self.proc = None
                if self.status != "stopped":
                    self.status = "stopped" if code == 0 else "error"
                    if code != 0 and not self.error:
                        self.error = "Uzak tünel kapandı."
                self.url = ""

    def stop(self) -> Dict[str, Any]:
        with self.lock:
            self.status = "stopped"
            self.url = ""
            self.error = ""
            proc = self.proc
            self.proc = None
        if proc and proc.poll() is None:
            try:
                proc.terminate()
                proc.wait(timeout=3)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass
        return self.info()


@dataclass
class Job:
    id: str
    url: str
    title: str
    uploader: str
    thumbnail: str
    kind: str
    bitrate: int
    res: int
    embedCover: bool
    squareCover: bool
    splitArtistTitle: bool
    subtitles: List[str]
    status: str = "queued"
    progress: float = 0.0
    speed: str = ""
    eta: str = ""
    error: str = ""
    file_name: str = ""
    file_size: int = 0
    file_path: str = ""
    temp_dir: str = ""
    created_at: float = field(default_factory=time.time)
    ready_at: float = 0.0
    deleted_from_pc: bool = False

    def public_dict(self) -> Dict[str, Any]:
        d = asdict(self)
        d.pop("file_path", None)
        d.pop("temp_dir", None)
        return d


class JobManager:
    def __init__(self, port: int = DEFAULT_PORT) -> None:
        self.port = port
        self.lock = threading.Lock()
        self.jobs: Dict[str, Job] = {}
        self.job_order: List[str] = []
        self.processes: Dict[str, subprocess.Popen[str]] = {}
        self.settings: Dict[str, Any] = load_settings()
        self.session_secret: str = secrets.token_hex(32)
        self.valid_tokens: set[str] = set()
        self.tunnel = TunnelManager(port)
        self._queue: "queue.Queue[str]" = queue.Queue()
        self._stop_event = threading.Event()
        self._active_count = 0
        self._shutdown_cb: Optional[Any] = None
        threading.Thread(target=self._dispatch_loop, daemon=True).start()
        threading.Thread(target=self._sweep_loop, daemon=True).start()

    def verify_pin(self, candidate: str) -> bool:
        with self.lock:
            actual = str(self.settings.get("remotePin", ""))
        return bool(actual) and hmac.compare_digest(actual, str(candidate or "").strip())

    def create_session_token(self) -> str:
        tok = hashlib.sha256(f"{self.session_secret}:{secrets.token_hex(16)}".encode()).hexdigest()
        with self.lock:
            self.valid_tokens.add(tok)
        return tok

    def is_valid_token(self, tok: Optional[str]) -> bool:
        if not tok:
            return False
        with self.lock:
            return tok in self.valid_tokens

    def update_settings(self, patch: Dict[str, Any]) -> Dict[str, Any]:
        with self.lock:
            old_pin = self.settings.get("remotePin")
            merged = {**self.settings, **patch}
            self.settings = save_settings(merged)
            if self.settings.get("remotePin") != old_pin:
                self.valid_tokens.clear()
            return dict(self.settings)

    def public_settings(self, include_pin: bool = False) -> Dict[str, Any]:
        with self.lock:
            s = dict(self.settings)
        if not include_pin:
            s.pop("remotePin", None)
        return s

    def list_jobs(self) -> List[Dict[str, Any]]:
        with self.lock:
            return [self.jobs[jid].public_dict() for jid in reversed(self.job_order) if jid in self.jobs]

    def get_job(self, job_id: str) -> Optional[Job]:
        with self.lock:
            return self.jobs.get(job_id)

    def enqueue(self, payload: Dict[str, Any]) -> Job:
        url = str(payload.get("url", "")).strip()
        if not is_valid_url(url):
            raise ValueError("Geçerli bir http veya https bağlantısı girin.")

        with self.lock:
            s = self.settings
            kind = str(payload.get("kind", s["defaultKind"])).lower()
            if kind not in VALID_KINDS:
                kind = s["defaultKind"]
            bitrate = int(payload.get("bitrate", s["defaultBitrate"]))
            if bitrate not in VALID_BITRATES:
                bitrate = s["defaultBitrate"]
            res = int(payload.get("res", s["defaultRes"]))
            if res not in VALID_RESOLUTIONS:
                res = s["defaultRes"]
            subtitles = payload.get("subtitles", s["subtitles"])
            if not isinstance(subtitles, list):
                subtitles = []
            subtitles = [x for x in subtitles if x in ("tr", "en")]

            job = Job(
                id=uuid.uuid4().hex[:12],
                url=url,
                title=str(payload.get("title") or url)[:140],
                uploader=str(payload.get("uploader") or "")[:80],
                thumbnail=str(payload.get("thumbnail") or ""),
                kind=kind,
                bitrate=bitrate,
                res=res,
                embedCover=bool(payload.get("embedCover", s["embedCover"])),
                squareCover=bool(payload.get("squareCover", s["squareCover"])),
                splitArtistTitle=bool(payload.get("splitArtistTitle", s["splitArtistTitle"])),
                subtitles=subtitles,
            )
            self.jobs[job.id] = job
            self.job_order.append(job.id)
        self._queue.put(job.id)
        return job

    def cancel_job(self, job_id: str) -> bool:
        with self.lock:
            job = self.jobs.get(job_id)
            if not job:
                return False
            proc = self.processes.get(job_id)
            if proc and proc.poll() is None:
                try:
                    proc.terminate()
                except Exception:
                    pass
            job.status = "cancelled"
            job.error = "İptal edildi."
        self.cleanup_job_files(job_id)
        return True

    def delete_job(self, job_id: str) -> bool:
        self.cancel_job(job_id)
        with self.lock:
            if job_id in self.jobs:
                del self.jobs[job_id]
                self.job_order = [j for j in self.job_order if j != job_id]
                return True
        return False

    def cleanup_job_files(self, job_id: str) -> None:
        temp_dir = ""
        with self.lock:
            job = self.jobs.get(job_id)
            if job and job.temp_dir:
                temp_dir = job.temp_dir
                job.file_path = ""
                job.temp_dir = ""
                job.deleted_from_pc = True
        if temp_dir and os.path.isdir(temp_dir):
            shutil.rmtree(temp_dir, ignore_errors=True)

    def _dispatch_loop(self) -> None:
        while not self._stop_event.is_set():
            try:
                job_id = self._queue.get(timeout=0.5)
            except queue.Empty:
                continue
            while not self._stop_event.is_set():
                with self.lock:
                    max_c = self.settings.get("maxConcurrent", 2)
                    if self._active_count < max_c:
                        job = self.jobs.get(job_id)
                        if not job or job.status == "cancelled":
                            break
                        self._active_count += 1
                        threading.Thread(target=self._run_job, args=(job_id,), daemon=True).start()
                        break
                time.sleep(0.25)

    def _run_job(self, job_id: str) -> None:
        try:
            job = self.get_job(job_id)
            if not job or job.status == "cancelled":
                return

            engines = detect_engines()
            ytdlp_bin = engines["ytdlp"]["path"]
            ffmpeg_bin = engines["ffmpeg"]["path"]
            deno_bin = engines["deno"]["path"]

            if not ytdlp_bin:
                with self.lock:
                    job.status = "error"
                    job.error = "Bilgisayarda yt-dlp bulunamadı. kurulum-windows.bat ile kurun."
                return

            temp_dir = TEMP_ROOT / f"job-{job.id}"
            temp_dir.mkdir(parents=True, exist_ok=True)
            with self.lock:
                job.temp_dir = str(temp_dir)
                job.status = "downloading"
                job.progress = 2.0

            cmd = build_ytdlp_command(
                ytdlp_bin=ytdlp_bin,
                ffmpeg_bin=ffmpeg_bin,
                deno_bin=deno_bin,
                url=job.url,
                out_dir=temp_dir,
                options={
                    "kind": job.kind,
                    "bitrate": job.bitrate,
                    "res": job.res,
                    "embedCover": job.embedCover,
                    "squareCover": job.squareCover,
                    "splitArtistTitle": job.splitArtistTitle,
                    "subtitles": job.subtitles,
                },
            )

            proc = subprocess.Popen(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                encoding="utf-8",
                errors="replace",
                creationflags=NO_WINDOW,
            )
            with self.lock:
                self.processes[job_id] = proc

            pct_re = re.compile(r"\[download\]\s+(\d+(?:\.\d+)?)%(?:.*?at\s+(\S+))?(?:.*?ETA\s+(\S+))?")
            last_error_line = ""

            assert proc.stdout is not None
            for line in proc.stdout:
                line = line.strip()
                if not line:
                    continue
                m = pct_re.search(line)
                if m:
                    with self.lock:
                        job.progress = min(96.0, float(m.group(1)))
                        if m.group(2):
                            job.speed = m.group(2)
                        if m.group(3):
                            job.eta = m.group(3)
                elif any(
                    tok in line
                    for tok in ("[ExtractAudio]", "[Merger]", "[ffmpeg]", "[EmbedThumbnail]", "[EmbedSubtitle]")
                ):
                    with self.lock:
                        job.status = "converting"
                        job.progress = max(job.progress, 97.0)
                elif line.startswith("ERROR:"):
                    last_error_line = line.replace("ERROR:", "").strip()

            ret = proc.wait()
            with self.lock:
                self.processes.pop(job_id, None)
                if job.status == "cancelled":
                    self.cleanup_job_files(job_id)
                    return

            if ret != 0:
                with self.lock:
                    job.status = "error"
                    job.error = last_error_line or "İndirme sırasında bir hata oluştu."
                self.cleanup_job_files(job_id)
                return

            files = [
                p
                for p in temp_dir.iterdir()
                if p.is_file() and not p.name.endswith((".part", ".ytdl", ".temp", ".webp", ".jpg", ".png", ".vtt"))
            ]
            if not files:
                files = [p for p in temp_dir.iterdir() if p.is_file()]
            if not files:
                with self.lock:
                    job.status = "error"
                    job.error = "Çıktı dosyası oluşturulamadı."
                self.cleanup_job_files(job_id)
                return

            output_file = max(files, key=lambda p: p.stat().st_size)
            with self.lock:
                job.file_path = str(output_file)
                job.file_name = output_file.name
                job.file_size = output_file.stat().st_size
                job.progress = 100.0
                job.status = "ready"
                job.ready_at = time.time()
        except Exception as exc:
            with self.lock:
                job = self.jobs.get(job_id)
                if job:
                    job.status = "error"
                    job.error = str(exc)
            self.cleanup_job_files(job_id)
        finally:
            with self.lock:
                self._active_count = max(0, self._active_count - 1)

    def _sweep_loop(self) -> None:
        while not self._stop_event.is_set():
            time.sleep(30)
            now = time.time()
            to_clean: List[str] = []
            with self.lock:
                ttl = self.settings.get("autoDeleteMinutes", 15) * 60
                for jid, job in self.jobs.items():
                    if job.status in ("ready", "downloaded") and job.temp_dir and job.ready_at:
                        if now - job.ready_at > ttl:
                            to_clean.append(jid)
            for jid in to_clean:
                self.cleanup_job_files(jid)


def inspect_url(url: str) -> Dict[str, Any]:
    if not is_valid_url(url):
        raise ValueError("Geçerli bir http veya https bağlantısı girin.")
    engines = detect_engines()
    ytdlp_bin = engines["ytdlp"]["path"]
    if not ytdlp_bin:
        raise RuntimeError("Bilgisayarda yt-dlp bulunamadı. kurulum-windows.bat ile kurun.")

    cmd = [ytdlp_bin, "--dump-single-json", "--flat-playlist", "--no-warnings", "--skip-download", url]
    if engines["deno"]["path"]:
        cmd += ["--js-runtimes", f"deno:{engines['deno']['path']}"]
    cookies_file = get_cookies_file()
    if cookies_file:
        cmd += ["--cookies", cookies_file]

    res = subprocess.run(
        cmd,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=35,
        check=False,
        creationflags=NO_WINDOW,
    )
    if res.returncode != 0 or not res.stdout.strip():
        err = (res.stderr or "Bağlantı okunamadı.").strip().splitlines()[-1]
        raise RuntimeError(err)

    data = json.loads(res.stdout)
    is_playlist = data.get("_type") == "playlist" or bool(data.get("entries"))
    license_text = str(data.get("license") or "")
    is_cc = "creative commons" in license_text.lower()

    if is_playlist:
        entries = []
        for idx, e in enumerate(data.get("entries") or [], start=1):
            if not e:
                continue
            entry_url = e.get("webpage_url") or e.get("url") or ""
            if entry_url and not entry_url.startswith("http"):
                entry_url = f"https://www.youtube.com/watch?v={entry_url}"
            thumbs = e.get("thumbnails") or []
            thumb = e.get("thumbnail") or (thumbs[-1]["url"] if thumbs else "")
            entries.append(
                {
                    "index": idx,
                    "id": str(e.get("id") or idx),
                    "title": e.get("title") or f"Parça {idx}",
                    "uploader": e.get("uploader") or e.get("channel") or "",
                    "duration": e.get("duration") or 0,
                    "url": entry_url,
                    "thumbnail": thumb,
                }
            )
        return {
            "isPlaylist": True,
            "title": data.get("title") or "Oynatma Listesi",
            "uploader": data.get("uploader") or data.get("channel") or "",
            "count": len(entries),
            "entries": entries[:100],
            "license": "Creative Commons" if is_cc else (license_text or "Standart Lisans"),
            "isCreativeCommons": is_cc,
        }

    thumbs = data.get("thumbnails") or []
    thumb = data.get("thumbnail") or (thumbs[-1]["url"] if thumbs else "")
    return {
        "isPlaylist": False,
        "title": data.get("title") or "Medya",
        "uploader": data.get("uploader") or data.get("channel") or "",
        "duration": data.get("duration") or 0,
        "thumbnail": thumb,
        "url": data.get("webpage_url") or url,
        "license": "Creative Commons" if is_cc else (license_text or "Standart Lisans"),
        "isCreativeCommons": is_cc,
    }


class KovaRequestHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    manager: JobManager

    def log_message(self, format: str, *args: Any) -> None:
        if os.environ.get("KOVA_QUIET") != "1":
            super().log_message(format, *args)

    def _is_direct_local(self) -> bool:
        """Tünel/proxy olmadan doğrudan bilgisayarın kendisinden (localhost) mi geliyor?"""
        if self.headers.get("CF-Connecting-IP") or self.headers.get("X-Forwarded-For"):
            return False
        client_ip = self.client_address[0]
        return client_ip in ("127.0.0.1", "::1")

    def _get_session_cookie(self) -> Optional[str]:
        raw = self.headers.get("Cookie", "")
        if not raw:
            return None
        c = SimpleCookie()
        try:
            c.load(raw)
        except Exception:
            return None
        m = c.get("kova_session")
        return m.value if m else None

    def _is_authorized(self) -> bool:
        if self._is_direct_local():
            return True
        header_pin = (self.headers.get("X-Kova-Pin") or "").strip()
        if header_pin and self.manager.verify_pin(header_pin):
            return True
        return self.manager.is_valid_token(self._get_session_cookie())

    def _send_json(self, data: Any, status: int = HTTPStatus.OK, extra_headers: Optional[Dict[str, str]] = None) -> None:
        raw = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "close")
        if extra_headers:
            for k, v in extra_headers.items():
                self.send_header(k, v)
        self.end_headers()
        self.wfile.write(raw)

    def _read_json_body(self) -> Dict[str, Any]:
        length = int(self.headers.get("Content-Length", "0"))
        if length <= 0 or length > 2_000_000:
            return {}
        return json.loads(self.rfile.read(length).decode("utf-8"))

    def do_GET(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path

        if path == "/api/auth/status":
            is_local = self._is_direct_local()
            self._send_json(
                {
                    "authenticated": self._is_authorized(),
                    "isLocal": is_local,
                    "author": APP_AUTHOR,
                    "version": APP_VERSION,
                }
            )
            return

        if path.startswith("/api/"):
            if not self._is_authorized():
                self._send_json({"error": "Erişim PIN'i gerekli.", "authRequired": True}, HTTPStatus.UNAUTHORIZED)
                return

        if path == "/api/health":
            self._send_json(
                {
                    "ok": True,
                    "version": APP_VERSION,
                    "author": APP_AUTHOR,
                    "platform": platform.system(),
                    "lanIp": get_lan_ip(),
                    "port": self.manager.port,
                    "isLocal": self._is_direct_local(),
                    "cookiesConfigured": bool(get_cookies_file()),
                    "engines": detect_engines(),
                }
            )
            return

        if path == "/api/remote":
            is_local = self._is_direct_local()
            lan_ip = get_lan_ip()
            ts_ip = get_tailscale_ip()
            self._send_json(
                {
                    "isLocal": is_local,
                    "lanUrl": f"http://{lan_ip}:{self.manager.port}",
                    "tailscaleUrl": f"http://{ts_ip}:{self.manager.port}" if ts_ip else "",
                    "tunnel": self.manager.tunnel.info(),
                    "remotePin": self.manager.settings.get("remotePin", "") if is_local else "••••••",
                }
            )
            return

        if path == "/api/settings":
            self._send_json(self.manager.public_settings(include_pin=self._is_direct_local()))
            return

        if path == "/api/jobs":
            self._send_json({"jobs": self.manager.list_jobs()})
            return

        if path.startswith("/api/download/"):
            job_id = path.split("/api/download/", 1)[1].strip("/")
            self._serve_job_file(job_id)
            return

        self._serve_static(path)

    def do_POST(self) -> None:
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path

        try:
            body = self._read_json_body()
        except Exception:
            self._send_json({"error": "Geçersiz JSON verisi."}, HTTPStatus.BAD_REQUEST)
            return

        if path == "/api/auth/login":
            pin = str(body.get("pin", "")).strip()
            if not self.manager.verify_pin(pin):
                self._send_json({"error": "PIN hatalı. Bilgisayardaki Kova sayfasından kontrol edin."}, HTTPStatus.UNAUTHORIZED)
                return
            token = self.manager.create_session_token()
            cookie = f"kova_session={token}; Path=/; HttpOnly; SameSite=Lax; Max-Age=2592000"
            self._send_json({"ok": True}, HTTPStatus.OK, extra_headers={"Set-Cookie": cookie})
            return

        if path == "/api/auth/logout":
            tok = self._get_session_cookie()
            if tok:
                with self.manager.lock:
                    self.manager.valid_tokens.discard(tok)
            cookie = "kova_session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0"
            self._send_json({"ok": True}, HTTPStatus.OK, extra_headers={"Set-Cookie": cookie})
            return

        if not self._is_authorized():
            self._send_json({"error": "Erişim PIN'i gerekli.", "authRequired": True}, HTTPStatus.UNAUTHORIZED)
            return

        if path == "/api/tunnel/start":
            self._send_json(self.manager.tunnel.start())
            return

        if path == "/api/tunnel/stop":
            self._send_json(self.manager.tunnel.stop())
            return

        if path == "/api/shutdown":
            if not self._is_direct_local():
                self._send_json({"error": "Sunucu yalnızca bilgisayardan kapatılabilir."}, HTTPStatus.FORBIDDEN)
                return
            self._send_json({"ok": True, "message": "Kova Mobil kapatılıyor..."})
            if self.manager._shutdown_cb:
                threading.Timer(0.3, self.manager._shutdown_cb).start()
            return

        if path == "/api/inspect":
            url = str(body.get("url", "")).strip()
            try:
                self._send_json(inspect_url(url))
            except ValueError as exc:
                self._send_json({"error": str(exc)}, HTTPStatus.BAD_REQUEST)
            except Exception as exc:
                self._send_json({"error": str(exc)}, HTTPStatus.BAD_GATEWAY)
            return

        if path == "/api/jobs":
            items = body.get("items")
            if isinstance(items, list) and items:
                created = []
                for item in items:
                    merged = {**body, **item}
                    merged.pop("items", None)
                    try:
                        created.append(self.manager.enqueue(merged).public_dict())
                    except ValueError as exc:
                        self._send_json({"error": str(exc)}, HTTPStatus.BAD_REQUEST)
                        return
                self._send_json({"jobs": created}, HTTPStatus.CREATED)
                return
            try:
                job = self.manager.enqueue(body)
                self._send_json({"job": job.public_dict()}, HTTPStatus.CREATED)
            except ValueError as exc:
                self._send_json({"error": str(exc)}, HTTPStatus.BAD_REQUEST)
            return

        if path == "/api/settings":
            if "remotePin" in body and not self._is_direct_local():
                body.pop("remotePin", None)
            updated = self.manager.update_settings(body)
            if not self._is_direct_local():
                updated.pop("remotePin", None)
            self._send_json(updated)
            return

        if path.startswith("/api/jobs/") and path.endswith("/cancel"):
            job_id = path[len("/api/jobs/") : -len("/cancel")].strip("/")
            ok = self.manager.cancel_job(job_id)
            self._send_json({"ok": ok}, HTTPStatus.OK if ok else HTTPStatus.NOT_FOUND)
            return

        self._send_json({"error": "Bulunamadı."}, HTTPStatus.NOT_FOUND)

    def do_DELETE(self) -> None:
        if not self._is_authorized():
            self._send_json({"error": "Erişim PIN'i gerekli.", "authRequired": True}, HTTPStatus.UNAUTHORIZED)
            return
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        if path.startswith("/api/jobs/"):
            job_id = path.split("/api/jobs/", 1)[1].strip("/")
            ok = self.manager.delete_job(job_id)
            self._send_json({"ok": ok}, HTTPStatus.OK if ok else HTTPStatus.NOT_FOUND)
            return
        self._send_json({"error": "Bulunamadı."}, HTTPStatus.NOT_FOUND)

    def _serve_job_file(self, job_id: str) -> None:
        job = self.manager.get_job(job_id)
        if not job or not job.file_path or not os.path.isfile(job.file_path):
            self._send_json(
                {"error": "Dosya bulunamadı veya aktarım sonrası otomatik temizlendi."},
                HTTPStatus.NOT_FOUND,
            )
            return

        file_path = Path(job.file_path)
        file_size = file_path.stat().st_size
        mime, _ = mimetypes.guess_type(file_path.name)
        mime = mime or "application/octet-stream"
        ascii_name = re.sub(r"[^\x20-\x7E]", "_", file_path.name)
        utf8_name = urllib.parse.quote(file_path.name)

        self.send_response(HTTPStatus.OK)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(file_size))
        self.send_header(
            "Content-Disposition",
            f"attachment; filename=\"{ascii_name}\"; filename*=UTF-8''{utf8_name}",
        )
        self.send_header("Accept-Ranges", "none")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Connection", "close")
        self.end_headers()

        completed = False
        try:
            with file_path.open("rb") as f:
                while True:
                    chunk = f.read(262144)
                    if not chunk:
                        break
                    self.wfile.write(chunk)
            self.wfile.flush()
            completed = True
        except (BrokenPipeError, ConnectionResetError):
            completed = False

        if completed:
            with self.manager.lock:
                job.status = "downloaded"
                auto_del = self.manager.settings.get("deleteAfterDownload", True)
            if auto_del:
                threading.Timer(20.0, self.manager.cleanup_job_files, args=(job_id,)).start()

    def _serve_static(self, req_path: str) -> None:
        rel = req_path.lstrip("/") or "index.html"
        target = (WEB_DIR / rel).resolve()
        if not str(target).startswith(str(WEB_DIR.resolve())) or not target.is_file():
            target = WEB_DIR / "index.html"
        if not target.is_file():
            self._send_json({"error": "Web arayüzü bulunamadı."}, HTTPStatus.NOT_FOUND)
            return

        mime, _ = mimetypes.guess_type(target.name)
        if target.suffix == ".webmanifest":
            mime = "application/manifest+json"
        mime = mime or "application/octet-stream"
        content = target.read_bytes()
        self.send_response(HTTPStatus.OK)
        self.send_header(
            "Content-Type",
            f"{mime}; charset=utf-8" if mime.startswith("text/") or "json" in mime or "javascript" in mime or "svg" in mime else mime,
        )
        self.send_header("Content-Length", str(len(content)))
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(content)


def create_server(host: str = "0.0.0.0", port: int = DEFAULT_PORT) -> Tuple[ThreadingHTTPServer, JobManager]:
    ensure_dirs()
    manager = JobManager(port=port)

    class BoundHandler(KovaRequestHandler):
        pass

    BoundHandler.manager = manager
    httpd = ThreadingHTTPServer((host, port), BoundHandler)
    manager.port = httpd.server_address[1]
    manager.tunnel.port = manager.port

    def _shutdown() -> None:
        manager.tunnel.stop()
        httpd.shutdown()

    manager._shutdown_cb = _shutdown
    return httpd, manager


def main() -> None:
    args = sys.argv[1:]
    silent = "--silent" in args
    want_tunnel = "--tunnel" in args
    open_browser = "--open-browser" in args
    port = DEFAULT_PORT
    for a in args:
        if a.isdigit():
            port = int(a)

    setup_silent_streams(silent)

    # Zaten çalışıyorsa ikinci kopya açmak yerine sadece tarayıcıyı aç
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=0.6):
            if open_browser:
                webbrowser.open(f"http://127.0.0.1:{port}/#settings")
            return
    except OSError:
        pass

    httpd, manager = create_server("0.0.0.0", port)
    PID_PATH.write_text(str(os.getpid()), encoding="utf-8")

    if want_tunnel or manager.settings.get("autoStartTunnel", True):
        if find_binary("cloudflared"):
            manager.tunnel.start()

    if open_browser:
        threading.Timer(0.8, lambda: webbrowser.open(f"http://127.0.0.1:{port}/#settings")).start()

    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        manager.tunnel.stop()
        httpd.server_close()
        shutil.rmtree(TEMP_ROOT, ignore_errors=True)
        try:
            PID_PATH.unlink(missing_ok=True)
        except Exception:
            pass


if __name__ == "__main__":
    main()
