"""
KobraHub Server – läuft auf dem Claude-PC (Windows) und verbindet
die KobraHub-iPhone-App mit dem Anycubic Kobra 4.

Aufgaben:
  * Drucker: Status, Pause/Weiter/Abbrechen, Kamera  (über eine Moonraker-Brücke
    wie Kobralink/FarolPrint, die per LAN-Modus mit dem Kobra 4 spricht)
  * Bibliothek: Modelle suchen (Printables, Thingiverse) und herunterladen
  * Slicer: STL/3MF mit dem Slicer (Anycubic Slicer Next oder OrcaSlicer) per
    Kommandozeile in G-Code umwandeln
  * Drucken: G-Code an den Drucker schicken und starten

Start:  python kobrahub_server.py      (Einstellungen in config.json)
"""
from __future__ import annotations

import glob
import json
import os
import re
import shutil
import subprocess
import threading
import time
import uuid
from pathlib import Path
from typing import Any

import sys

try:
    import numpy as np  # noqa: F401
    import trimesh
except ImportError:  # beim ersten Start nach einem Update fehlende Pakete nachinstallieren
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "trimesh", "numpy", "lxml", "networkx"], check=False)
    import numpy as np  # noqa: F401
    import trimesh

import requests
from fastapi import Body, Depends, FastAPI, File, Form, Header, HTTPException, UploadFile
from fastapi.responses import FileResponse, JSONResponse, Response, StreamingResponse

BASE = Path(__file__).resolve().parent
CFG_PATH = BASE / "config.json"
DATA = BASE / "data"
MODELS = DATA / "models"
JOBS = DATA / "jobs"
PROFILES = DATA / "profiles"
MESHES = DATA / "meshes"
MY_MODELS = BASE / "meine_modelle"
for d in (MODELS, JOBS, PROFILES, MESHES, MY_MODELS):
    d.mkdir(parents=True, exist_ok=True)

DEFAULT_CFG: dict[str, Any] = {
    "port": 8939,
    "api_key": "",                       # wird beim ersten Start erzeugt
    "moonraker_url": "http://127.0.0.1:7125",
    "moonraker_api_key": "",
    "slicer_exe": "",                    # leer = automatisch suchen
    "profile_dirs": [],                  # leer = automatisch (AppData des Slicers)
    "printer_profile": "Anycubic Kobra 4 0.4 nozzle",
    "filament_profile": "Anycubic PLA",
    "process_profiles": {
        "fein": "0.12mm High Quality @AC K4 0.4 nozzle",
        "standard": "0.20mm Standard @AC K4 0.4 nozzle",
        "schnell": "0.28mm Draft @AC K4 0.4 nozzle",
    },
    "thingiverse_token": "",
    "bed_size_mm": [260, 260, 260],
    "farol_url": "http://127.0.0.1:7100",
    "farol_cookies": {},
    "my_model_dirs": [],                 # leer = Downloads + C:\\KobraHub\\meine_modelle
}


def load_cfg() -> dict[str, Any]:
    cfg = dict(DEFAULT_CFG)
    if CFG_PATH.exists():
        cfg.update(json.loads(CFG_PATH.read_text(encoding="utf-8-sig")))
    if not cfg.get("api_key"):
        cfg["api_key"] = uuid.uuid4().hex[:24]
        CFG_PATH.write_text(json.dumps(cfg, indent=2, ensure_ascii=False), encoding="utf-8")
    return cfg


CFG = load_cfg()
app = FastAPI(title="KobraHub Server", version="1.2")
HTTP = requests.Session()
HTTP.headers["User-Agent"] = "KobraHub/1.0 (+personal 3D printing app)"


def auth(x_key: str | None = Header(default=None), key: str | None = None) -> None:
    if (x_key or key) != CFG["api_key"]:
        raise HTTPException(401, "Falscher oder fehlender API-Schlüssel")


# --------------------------------------------------------------------------
# Drucker (Moonraker-Brücke)
# --------------------------------------------------------------------------
def mr(path: str, method: str = "GET", **kw) -> Any:
    headers = kw.pop("headers", {})
    if CFG.get("moonraker_api_key"):
        headers["X-Api-Key"] = CFG["moonraker_api_key"]
    try:
        r = HTTP.request(method, CFG["moonraker_url"].rstrip("/") + path, headers=headers,
                         timeout=kw.pop("timeout", 8), **kw)
    except requests.RequestException as e:
        raise HTTPException(502, f"Drucker-Brücke nicht erreichbar: {e}")
    if r.status_code >= 400:
        raise HTTPException(r.status_code, f"Brücke meldet Fehler: {r.text[:300]}")
    try:
        return r.json()
    except ValueError:
        return {"raw": r.text}


@app.get("/api/ping")
def ping():
    return {"ok": True, "name": "KobraHub", "version": app.version}


@app.get("/api/status", dependencies=[Depends(auth)])
def status():
    q = "print_stats&extruder&heater_bed&display_status&virtual_sdcard&webhooks&fan&toolhead&gcode_move"
    res = mr(f"/printer/objects/query?{q}").get("result", {}).get("status", {})
    ps = res.get("print_stats", {})
    ds = res.get("display_status", {})
    vs = res.get("virtual_sdcard", {})
    info = ps.get("info") or {}
    progress = ds.get("progress") or vs.get("progress") or 0.0
    printed = ps.get("print_duration") or 0.0
    left = ps.get("remain_time") or None
    if not left and progress and progress > 0.01:
        left = max(0.0, printed / progress - printed)
    return {
        "state": ps.get("state", res.get("webhooks", {}).get("state", "unbekannt")),
        "message": ps.get("message") or res.get("webhooks", {}).get("state_message", ""),
        "filename": ps.get("filename", ""),
        "progress": round(float(progress), 4),
        "printed_s": printed,
        "left_s": left,
        "nozzle": res.get("extruder", {}).get("temperature"),
        "nozzle_target": res.get("extruder", {}).get("target"),
        "bed": res.get("heater_bed", {}).get("temperature"),
        "bed_target": res.get("heater_bed", {}).get("target"),
        "filament_mm": ps.get("filament_used"),
        "layer": info.get("current_layer"),
        "total_layers": info.get("total_layer"),
        "fan": round((res.get("fan", {}).get("speed") or 0) * (100 if (res.get("fan", {}).get("speed") or 0) <= 1 else 1)),
        "speed_factor": res.get("gcode_move", {}).get("speed_factor"),
        "position": (res.get("toolhead", {}).get("position") or [None] * 3)[:3],
        "control": bool(CFG.get("farol_cookies")),
    }


@app.get("/api/temps", dependencies=[Depends(auth)])
def temps(points: int = 120):
    """Temperaturverlauf der letzten Minuten (1 Wert pro Sekunde vom Drucker)."""
    r = mr("/server/temperature_store").get("result", {})
    out = {}
    for key, name in (("extruder", "nozzle"), ("heater_bed", "bed")):
        t = (r.get(key) or {}).get("temperatures") or []
        out[name] = [round(v, 1) for v in t[-points:]]
    return out


@app.get("/api/history", dependencies=[Depends(auth)])
def history(limit: int = 15):
    try:
        r = mr(f"/server/history/list?limit={limit}&order=desc").get("result", {})
    except HTTPException:
        return {"items": []}
    items = [{"filename": j.get("filename"), "status": j.get("status"), "start": j.get("start_time"),
              "duration": j.get("print_duration") or j.get("total_duration"),
              "filament_mm": j.get("filament_used")} for j in r.get("jobs", [])]
    return {"items": items}


# --------------------------------------------------------------------------
# Steuerung über die FarolPrint-API (braucht einen FarolPrint-API-Schlüssel)
# --------------------------------------------------------------------------
_FAROL_PRINTER: dict[str, str] = {}


def farol(path: str, method: str = "GET", body: dict | None = None) -> Any:
    cookies = CFG.get("farol_cookies") or {}
    if not cookies:
        raise HTTPException(409, "Steuerung noch nicht freigeschaltet: in der App unter Einstellungen mit deinem FarolPrint-Konto anmelden.")
    try:
        r = HTTP.request(method, CFG["farol_url"].rstrip("/") + path, json=body, cookies=cookies,
                         headers={"Origin": "http://localhost:7100"}, timeout=10)
    except requests.RequestException as e:
        raise HTTPException(502, f"FarolPrint nicht erreichbar: {e}")
    if r.status_code == 401:
        raise HTTPException(409, "FarolPrint-Anmeldung abgelaufen – in der App unter Einstellungen neu anmelden.")
    if r.status_code >= 400:
        raise HTTPException(502 if r.status_code >= 500 else 409, f"FarolPrint: {r.text[:200]}")
    return r.json() if r.content else {}


def farol_printer_id() -> str:
    if "id" not in _FAROL_PRINTER:
        lst = farol("/api/v1/printers")
        items = lst if isinstance(lst, list) else (lst.get("items") or lst.get("printers") or [])
        if not items:
            raise HTTPException(404, "In FarolPrint ist kein Drucker eingetragen.")
        _FAROL_PRINTER["id"] = str(items[0]["id"])
    return _FAROL_PRINTER["id"]


@app.post("/api/control", dependencies=[Depends(auth)])
def control(cmd: dict = Body(...)):
    pid = farol_printer_id()
    a = cmd.get("action")
    if a == "temperature":
        body = {k: float(cmd[k]) for k in ("nozzle", "bed") if cmd.get(k) is not None}
        farol(f"/api/v1/printers/{pid}/temperature", "POST", body)
    elif a == "fan":
        farol(f"/api/v1/printers/{pid}/fan", "POST", {"speed": int(cmd.get("speed", 0))})
    elif a == "light":
        farol(f"/api/v1/printers/{pid}/light", "POST", {"on": bool(cmd.get("on"))})
    elif a == "speed":
        farol(f"/api/v1/printers/{pid}/speed", "POST", {"mode": int(cmd.get("mode", 2))})
    else:
        raise HTTPException(400, "Unbekannte Aktion")
    return {"ok": True}


def save_cfg_key(key: str, value: Any) -> None:
    CFG[key] = value
    saved = json.loads(CFG_PATH.read_text(encoding="utf-8-sig")) if CFG_PATH.exists() else {}
    saved[key] = value
    CFG_PATH.write_text(json.dumps(saved, indent=2, ensure_ascii=False), encoding="utf-8")


@app.post("/api/config/farol-login", dependencies=[Depends(auth)])
def farol_login(body: dict = Body(...)):
    """Einmal bei FarolPrint anmelden. Gespeichert wird nur das Sitzungs-Cookie, nie das Passwort."""
    email, password = (body.get("email") or "").strip(), body.get("password") or ""
    if not email or not password:
        raise HTTPException(400, "E-Mail und Passwort eingeben")
    s = requests.Session()
    try:
        r = s.post(CFG["farol_url"].rstrip("/") + "/api/auth/sign-in/email",
                   json={"email": email, "password": password, "rememberMe": True},
                   headers={"Origin": "http://localhost:7100"}, timeout=10)
    except requests.RequestException as e:
        raise HTTPException(502, f"FarolPrint nicht erreichbar: {e}")
    if r.status_code == 401:
        raise HTTPException(409, "FarolPrint: E-Mail oder Passwort falsch")
    if r.status_code >= 400:
        raise HTTPException(409, f"FarolPrint-Anmeldung fehlgeschlagen: {r.text[:200]}")
    cookies = s.cookies.get_dict()
    if not cookies:
        raise HTTPException(502, "FarolPrint hat keine Sitzung zurückgegeben")
    save_cfg_key("farol_cookies", cookies)
    _FAROL_PRINTER.clear()
    farol_printer_id()
    return {"ok": True, "control": True}


@app.post("/api/config/farol-logout", dependencies=[Depends(auth)])
def farol_logout():
    save_cfg_key("farol_cookies", {})
    _FAROL_PRINTER.clear()
    return {"ok": True}


@app.post("/api/print/{action}", dependencies=[Depends(auth)])
def print_action(action: str):
    if action not in ("pause", "resume", "cancel"):
        raise HTTPException(400, "Aktion muss pause, resume oder cancel sein")
    return mr(f"/printer/print/{action}", method="POST")


@app.get("/api/camera/snapshot")
def camera_snapshot(_: None = Depends(auth)):
    headers = {"X-Api-Key": CFG["moonraker_api_key"]} if CFG.get("moonraker_api_key") else {}
    for path in ("/api/camera/snapshot", "/webcam/?action=snapshot"):
        try:
            r = HTTP.get(CFG["moonraker_url"].rstrip("/") + path, headers=headers, timeout=6)
            if r.ok and r.content:
                return Response(r.content, media_type=r.headers.get("content-type", "image/jpeg"))
        except requests.RequestException:
            pass
    raise HTTPException(404, "Kein Kamerabild – ist die Kamera in der Brücke aktiv?")


@app.get("/api/camera/stream")
def camera_stream(_: None = Depends(auth)):
    headers = {"X-Api-Key": CFG["moonraker_api_key"]} if CFG.get("moonraker_api_key") else {}
    try:
        up = HTTP.get(CFG["moonraker_url"].rstrip("/") + "/api/camera/stream", headers=headers,
                      stream=True, timeout=10)
    except requests.RequestException as e:
        raise HTTPException(502, f"Kamera nicht erreichbar: {e}")
    return StreamingResponse(up.iter_content(16384),
                             media_type=up.headers.get("content-type", "multipart/x-mixed-replace"))


# --------------------------------------------------------------------------
# Bibliothek
# --------------------------------------------------------------------------
PRINTABLES_GQL = "https://api.printables.com/graphql/"


def printables(query: str, variables: dict) -> dict:
    r = None
    for attempt in range(3):
        try:
            # eigene Verbindung pro Anfrage: Printables schließt offen gehaltene Verbindungen nach einer Pause
            r = requests.post(PRINTABLES_GQL, json={"query": query, "variables": variables},
                              headers={"Content-Type": "application/json", "User-Agent": HTTP.headers["User-Agent"]},
                              timeout=20)
            break
        except (requests.ConnectionError, requests.Timeout):
            if attempt == 2:
                raise
            time.sleep(0.6 * (attempt + 1))
    r.raise_for_status()
    data = r.json()
    if data.get("errors"):
        raise HTTPException(502, "Printables: " + "; ".join(e.get("message", "") for e in data["errors"]))
    return data.get("data", {})


def media_url(path: str | None) -> str | None:
    if not path:
        return None
    return path if path.startswith("http") else "https://media.printables.com/" + path.lstrip("/")


# Häufige deutsche Suchwörter → Englisch (Printables/Thingiverse sind fast nur englisch)
DE_EN = {
    "schlüsselanhänger": "keychain", "schlüssel": "key", "anhänger": "pendant", "halter": "holder",
    "halterung": "mount", "wandhalterung": "wall mount", "handy": "phone", "handyhalter": "phone holder",
    "handyhülle": "phone case", "hülle": "case", "kabel": "cable", "kabelhalter": "cable holder",
    "box": "box", "kiste": "box", "dose": "container", "deckel": "lid", "schublade": "drawer",
    "organizer": "organizer", "werkzeug": "tool", "werkzeughalter": "tool holder", "haken": "hook",
    "vase": "vase", "blumentopf": "planter", "topf": "pot", "lampe": "lamp", "licht": "light",
    "uhr": "clock", "spiel": "game", "spielzeug": "toy", "auto": "car", "fahrrad": "bike",
    "ebike": "ebike", "drache": "dragon", "figur": "figure", "katze": "cat", "hund": "dog",
    "vogel": "bird", "fisch": "fish", "tier": "animal", "weihnachten": "christmas", "ostern": "easter",
    "halloween": "halloween", "geschenk": "gift", "küche": "kitchen", "bad": "bathroom", "büro": "office",
    "garten": "garden", "garage": "garage", "ständer": "stand", "kopfhörer": "headphone",
    "controller": "controller", "lüfter": "fan", "filament": "filament", "spule": "spool",
    "spulenhalter": "spool holder", "trockenbox": "dry box", "zahnrad": "gear", "schraube": "screw",
    "mutter": "nut", "clip": "clip", "klammer": "clamp", "becher": "cup", "flasche": "bottle",
    "flaschenöffner": "bottle opener", "öffner": "opener", "untersetzer": "coaster", "stift": "pen",
    "stiftehalter": "pen holder", "brille": "glasses", "maske": "mask", "helm": "helmet", "schwert": "sword",
    "würfel": "dice", "brettspiel": "board game", "puzzle": "puzzle", "rätsel": "puzzle",
    "artikuliert": "articulated", "beweglich": "articulated", "gelenkig": "articulated", "ohne stützen": "no supports",
    "drucken": "print", "magnet": "magnet", "fernbedienung": "remote", "tablet": "tablet", "laptop": "laptop",
    "monitor": "monitor", "tastatur": "keyboard", "maus": "mouse", "regal": "shelf", "tür": "door",
    "fenster": "window", "seife": "soap", "zahnbürste": "toothbrush", "gewürz": "spice", "messer": "knife",
    "rasenmäher": "lawn mower", "akku": "battery", "batterie": "battery", "ladegerät": "charger",
    "ladekabel": "charging cable", "stecker": "plug", "steckdose": "socket", "kamera": "camera",
    "stativ": "tripod", "drohne": "drone", "rc": "rc", "modell": "model", "zubehör": "accessories",
    "ersatzteil": "replacement part", "teil": "part", "abdeckung": "cover", "kappe": "cap",
    "griff": "handle", "knopf": "knob", "rad": "wheel", "gitarre": "guitar", "musik": "music",
    "lautsprecher": "speaker", "aquarium": "aquarium", "futter": "feeder", "napf": "bowl",
}


def translate_query(q: str) -> str:
    low = q.lower().strip()
    if low in DE_EN:
        return DE_EN[low]
    words = []
    for w in re.split(r"\s+", low):
        words.append(DE_EN.get(w, w))
    return " ".join(words)


@app.get("/api/library/search", dependencies=[Depends(auth)])
def library_search(q: str = "", source: str = "printables", limit: int = 30, offset: int = 0,
                   category: int | None = None, materials: str = "", sort: str = "best_match",
                   proven: bool = False, days: int = 0, free: bool = True):
    q = q.strip()
    query = translate_query(q) if q else ""
    try:
        if source == "thingiverse":
            if not query:
                query = "popular"
            tok = CFG.get("thingiverse_token")
            if not tok:
                raise HTTPException(400, "Für Thingiverse fehlt der Token in config.json")
            page = offset // max(limit, 1) + 1
            r = HTTP.get(f"https://api.thingiverse.com/search/{requests.utils.quote(query)}",
                         params={"type": "things", "per_page": limit, "page": page,
                                 "sort": {"latest": "newest", "popular": "popular", "rating": "popular"}.get(sort, "relevant")},
                         headers={"Authorization": f"Bearer {tok}"}, timeout=15)
            r.raise_for_status()
            hits = r.json().get("hits", r.json() if isinstance(r.json(), list) else [])
            items = [{"source": "thingiverse", "id": str(h["id"]), "name": h.get("name", ""),
                      "author": (h.get("creator") or {}).get("name", ""),
                      "image": h.get("preview_image") or h.get("thumbnail"),
                      "likes": h.get("like_count", 0)} for h in hits]
            return {"items": items, "query": query}
        if sort not in ("best_match", "popular", "latest", "rating", "makes_count"):
            sort = "best_match"
        if not query and sort == "best_match":
            sort = "popular"
        args = ["$q: String!", "$limit: Int", "$offset: Int", "$ordering: SearchChoicesEnum"]
        call = ["query: $q", "limit: $limit", "offset: $offset", "ordering: $ordering"]
        variables: dict[str, Any] = {"q": query, "limit": limit, "offset": offset, "ordering": sort}
        if category:
            call.append(f"categoryId: {int(category)}")
        mats = [m.strip() for m in materials.split(",") if m.strip().isdigit()]
        if mats:
            call.append(f"materialIds: [{', '.join(mats)}]")
        if proven:
            call.append("hasMake: true")
        if days and days > 0:
            call.append(f"publishedDateLimitDays: {int(days)}")
        call.append("paid: free" if free else "paid: all")
        gql = f"""query Search({', '.join(args)}) {{
          result: searchPrints2({', '.join(call)}) {{
            items {{ id name slug likesCount makesCount user {{ publicUsername }} image {{ filePath }} }}
          }}
        }}"""
        d = printables(gql, variables)
        items = [{"source": "printables", "id": str(i["id"]), "name": i.get("name", ""),
                  "author": (i.get("user") or {}).get("publicUsername", ""),
                  "image": media_url((i.get("image") or {}).get("filePath")),
                  "likes": i.get("likesCount", 0), "makes": i.get("makesCount", 0)}
                 for i in d.get("result", {}).get("items", [])]
        return {"items": items, "query": query}
    except requests.RequestException as e:
        raise HTTPException(502, "Printables gerade nicht erreichbar – bitte gleich nochmal versuchen.")


@app.get("/api/library/model/{source}/{mid}", dependencies=[Depends(auth)])
def library_model(source: str, mid: str):
    try:
        if source == "thingiverse":
            tok = CFG.get("thingiverse_token")
            h = {"Authorization": f"Bearer {tok}"}
            t = HTTP.get(f"https://api.thingiverse.com/things/{mid}", headers=h, timeout=15).json()
            fl = HTTP.get(f"https://api.thingiverse.com/things/{mid}/files", headers=h, timeout=15).json()
            files = [{"id": str(f["id"]), "name": f["name"], "size": f.get("size", 0)}
                     for f in fl if f["name"].lower().endswith((".stl", ".3mf", ".obj"))]
            imgs = [i["sizes"][-1]["url"] for i in t.get("images", []) if i.get("sizes")] or [t.get("thumbnail")]
            imgs = [u for u in imgs if u]
            return {"source": source, "id": mid, "name": t.get("name"), "author": (t.get("creator") or {}).get("name"),
                    "description": re.sub("<[^>]+>", "", t.get("description_html") or t.get("description") or "")[:1500],
                    "license": t.get("license"), "images": imgs, "files": files,
                    "url": t.get("public_url")}
        gql = """query Model($id: ID!) {
          print(id: $id) {
            id name slug summary license { name }
            user { publicUsername }
            images { filePath }
            stls { id name fileSize }
          }
        }"""
        p = printables(gql, {"id": mid}).get("print") or {}
        files = [{"id": str(s["id"]), "name": s["name"], "size": s.get("fileSize", 0)} for s in p.get("stls") or []]
        return {"source": source, "id": mid, "name": p.get("name"), "author": (p.get("user") or {}).get("publicUsername"),
                "description": p.get("summary") or "", "license": (p.get("license") or {}).get("name"),
                "images": [u for u in (media_url(i.get("filePath")) for i in p.get("images") or []) if u], "files": files,
                "url": f"https://www.printables.com/model/{mid}-{p.get('slug', '')}"}
    except requests.RequestException as e:
        raise HTTPException(502, f"Modell nicht ladbar: {e}")


def download_library_file(source: str, mid: str, fid: str, name: str) -> Path:
    safe = re.sub(r"[^\w.\-]+", "_", name) or f"{fid}.stl"
    dest = MODELS / f"{source}_{mid}_{fid}_{safe}"
    if dest.exists() and dest.stat().st_size > 0:
        return dest
    if source == "thingiverse":
        tok = CFG.get("thingiverse_token")
        r = HTTP.get(f"https://api.thingiverse.com/files/{fid}/download",
                     headers={"Authorization": f"Bearer {tok}"}, timeout=60, allow_redirects=True)
    else:
        gql = """mutation Link($id: ID!, $printId: ID!) {
          getDownloadLink(id: $id, printId: $printId, fileType: stl, source: model_detail) {
            ok output { link }
          }
        }"""
        link = printables(gql, {"id": fid, "printId": mid}).get("getDownloadLink", {}).get("output", {}).get("link")
        if not link:
            raise HTTPException(502, "Printables hat keinen Download-Link geliefert")
        r = HTTP.get(link, timeout=60)
    r.raise_for_status()
    dest.write_bytes(r.content)
    return dest


# --------------------------------------------------------------------------
# Slicer
# --------------------------------------------------------------------------
def find_slicer() -> str:
    if CFG.get("slicer_exe") and Path(CFG["slicer_exe"]).exists():
        return CFG["slicer_exe"]
    cands = [
        r"C:\Program Files\AnycubicSlicerNext\AnycubicSlicerNext.exe",
        r"C:\Program Files\OrcaSlicer\orca-slicer.exe",
        r"C:\Program Files\OrcaSlicer\OrcaSlicer.exe",
        shutil.which("orca-slicer") or "", shutil.which("OrcaSlicer") or "",
    ]
    for c in cands:
        if c and Path(c).exists():
            return c
    raise HTTPException(500, "Kein Slicer gefunden – Pfad in config.json bei slicer_exe eintragen")


def profile_roots() -> list[Path]:
    if CFG.get("profile_dirs"):
        return [Path(p) for p in CFG["profile_dirs"]]
    roots = []
    appdata = os.environ.get("APPDATA", "")
    for app_name in ("AnycubicSlicerNext", "OrcaSlicer"):
        base = Path(appdata) / app_name
        if base.exists():
            roots += [base / "system", base / "user"]
    try:
        roots.append(Path(find_slicer()).parent / "resources" / "profiles")
    except HTTPException:
        pass
    return [r for r in roots if r.exists()]


_PROFILE_INDEX: dict[str, dict[str, dict]] | None = None


def profile_index() -> dict[str, dict[str, dict]]:
    """Alle Slicer-Profile nach Typ und Name einlesen (machine/process/filament)."""
    global _PROFILE_INDEX
    if _PROFILE_INDEX is not None:
        return _PROFILE_INDEX
    idx: dict[str, dict[str, dict]] = {"machine": {}, "process": {}, "filament": {}}
    for root in profile_roots():
        for f in glob.glob(str(root / "**" / "*.json"), recursive=True):
            try:
                j = json.loads(Path(f).read_text(encoding="utf-8"))
            except Exception:
                continue
            if not isinstance(j, dict) or "name" not in j:
                continue
            kind = j.get("type") or next((k for k in idx if f"{os.sep}{k}{os.sep}" in f), None)
            if kind in idx:
                idx[kind].setdefault(j["name"], j)
    _PROFILE_INDEX = idx
    return idx


def resolve_profile(kind: str, name: str, depth: int = 0) -> dict:
    """Profil inkl. aller Eltern ('inherits') zu einem vollständigen Profil zusammenführen."""
    idx = profile_index()[kind]
    if name not in idx:
        raise HTTPException(500, f"Profil '{name}' ({kind}) nicht gefunden")
    p = dict(idx[name])
    parent = p.get("inherits")
    if parent and depth < 12:
        merged = resolve_profile(kind, parent, depth + 1)
        merged.update(p)
        p = merged
    p.pop("inherits", None)
    if depth == 0:
        # Als "system"-Profil ausgeben: dann gilt der Profilname selbst als Systemname und die
        # Kompatibilitaetspruefung des Slicers (compatible_printers) passt wie im Programm.
        p["from"] = "system"
        p["name"] = name
    return p


def write_profile(kind: str, data: dict, tag: str) -> Path:
    out = PROFILES / f"{tag}_{kind}.json"
    out.write_text(json.dumps(data, indent=1, ensure_ascii=False), encoding="utf-8")
    return out


JOB_STATE: dict[str, dict] = {}


def parse_gcode_meta(gcode: Path) -> dict:
    meta: dict[str, Any] = {}
    try:
        with gcode.open("r", encoding="utf-8", errors="ignore") as fh:
            head = fh.read(200_000)
        fh_tail = gcode.read_bytes()[-200_000:].decode("utf-8", "ignore")
        txt = head + "\n" + fh_tail
        m = re.search(r"estimated printing time[^\n]*?[=:]\s*([^\n]+)", txt, re.I)
        if m:
            meta["time_text"] = m.group(1).strip()
            secs = 0
            for val, unit in re.findall(r"(\d+)\s*([dhms])", m.group(1)):
                secs += int(val) * {"d": 86400, "h": 3600, "m": 60, "s": 1}[unit]
            meta["time_s"] = secs
        m = re.search(r"total filament weight[^\n]*?[=:]\s*([\d.]+)", txt, re.I) or \
            re.search(r"filament used \[g\]\s*[=:]\s*([\d.]+)", txt, re.I)
        if m:
            meta["grams"] = float(m.group(1))
        m = re.search(r"filament used \[mm\]\s*=\s*([\d.]+)", txt, re.I)
        if m:
            meta["filament_mm"] = float(m.group(1))
    except OSError:
        pass
    return meta


def extract_thumbnail(gcode: Path, dest: Path) -> bool:
    """Das größte im G-Code eingebettete Vorschaubild (PNG) speichern."""
    import base64
    try:
        head = gcode.read_bytes()[:3_000_000].decode("utf-8", "ignore")
    except OSError:
        return False
    best = b""
    for m in re.finditer(r"; *thumbnail\w* begin[^\n]*\n(.*?); *thumbnail\w* end", head, re.S):
        data = "".join(line.lstrip("; ").strip() for line in m.group(1).splitlines())
        try:
            raw = base64.b64decode(data)
        except Exception:
            continue
        if raw[:4] == b"\x89PNG" and len(raw) > len(best):
            best = raw
    if best:
        dest.write_bytes(best)
    return bool(best)


def run_slice(job_id: str, model: Path, opts: dict) -> None:
    js = JOB_STATE[job_id]
    try:
        js["state"] = "slicing"
        exe = find_slicer()
        q = opts.get("quality", "standard")
        proc_name = CFG["process_profiles"].get(q, CFG["process_profiles"]["standard"])
        machine = resolve_profile("machine", CFG["printer_profile"])
        process = resolve_profile("process", proc_name)
        filament = resolve_profile("filament", CFG["filament_profile"])
        process["sparse_infill_density"] = f"{int(opts.get('infill', 15))}%"
        process["enable_support"] = "1" if opts.get("supports") else "0"
        if opts.get("supports"):
            process["support_type"] = "tree(auto)"
        process["brim_type"] = "auto_brim" if opts.get("brim", True) else "no_brim"
        if opts.get("walls"):
            process["wall_loops"] = str(int(opts["walls"]))
        mp = write_profile("machine", machine, job_id)
        pp = write_profile("process", process, job_id)
        fp = write_profile("filament", filament, job_id)
        out = JOBS / job_id
        out.mkdir(exist_ok=True)
        cmd = [exe, "--slice", "0", "--arrange", "1" if opts.get("arrange", True) else "0", "--orient", "1" if opts.get("orient") else "0",
               "--load-settings", f"{mp};{pp}", "--load-filaments", str(fp),
               "--outputdir", str(out)]
        if opts.get("scale") and float(opts["scale"]) != 1.0:
            cmd += ["--scale", str(float(opts["scale"]))]
        cmd.append(str(model))
        js["cmd"] = " ".join(f'"{c}"' if " " in c else c for c in cmd)
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=900,
                           creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        (out / "slicer.log").write_text((p.stdout or "") + "\n" + (p.stderr or ""), encoding="utf-8")
        gcodes = sorted(out.glob("*.gcode"))
        if not gcodes:
            js["state"] = "error"
            js["error"] = "Slicer hat keinen G-Code erzeugt. Log: " + ((p.stderr or p.stdout or "")[-600:])
            return
        g = gcodes[0]
        final = out / (re.sub(r"[^\w\-]+", "_", model.stem)[:60] + ".gcode")
        g.rename(final)
        js.update(state="done", gcode=final.name, **parse_gcode_meta(final))
        js["thumbnail"] = extract_thumbnail(final, out / "thumbnail.png")
    except HTTPException as e:
        js.update(state="error", error=str(e.detail))
    except subprocess.TimeoutExpired:
        js.update(state="error", error="Slicen dauerte länger als 15 Minuten")
    except Exception as e:  # noqa: BLE001
        js.update(state="error", error=f"{type(e).__name__}: {e}")
    finally:
        (JOBS / job_id / "job.json").write_text(json.dumps(js, ensure_ascii=False, indent=1), encoding="utf-8") \
            if (JOBS / job_id).exists() else None


def new_job(model: Path, opts: dict, title: str) -> dict:
    jid = time.strftime("%Y%m%d-%H%M%S-") + uuid.uuid4().hex[:5]
    (JOBS / jid).mkdir(exist_ok=True)
    JOB_STATE[jid] = {"id": jid, "state": "queued", "title": title, "model": model.name,
                      "options": opts, "created": time.time()}
    threading.Thread(target=run_slice, args=(jid, model, opts), daemon=True).start()
    return JOB_STATE[jid]


def read_opts(quality: str, infill: int, supports: bool, brim: bool, scale: float, orient: bool) -> dict:
    return {"quality": quality, "infill": max(0, min(100, infill)), "supports": supports,
            "brim": brim, "scale": scale, "orient": orient}


@app.post("/api/slice/library", dependencies=[Depends(auth)])
def slice_library(source: str = Form(...), model_id: str = Form(...), file_id: str = Form(...),
                  file_name: str = Form(...), title: str = Form(""), quality: str = Form("standard"),
                  infill: int = Form(15), supports: bool = Form(False), brim: bool = Form(True),
                  scale: float = Form(1.0), orient: bool = Form(False)):
    model = download_library_file(source, model_id, file_id, file_name)
    return new_job(model, read_opts(quality, infill, supports, brim, scale, orient), title or file_name)


@app.post("/api/slice/upload", dependencies=[Depends(auth)])
async def slice_upload(file: UploadFile = File(...), quality: str = Form("standard"), infill: int = Form(15),
                       supports: bool = Form(False), brim: bool = Form(True), scale: float = Form(1.0),
                       orient: bool = Form(False)):
    name = re.sub(r"[^\w.\-]+", "_", file.filename or "modell.stl")
    if not name.lower().endswith((".stl", ".3mf", ".obj", ".step", ".stp")):
        raise HTTPException(400, "Nur STL, 3MF, OBJ oder STEP")
    dest = MODELS / f"upload_{int(time.time())}_{name}"
    dest.write_bytes(await file.read())
    return new_job(dest, read_opts(quality, infill, supports, brim, scale, orient), name)


@app.get("/api/jobs", dependencies=[Depends(auth)])
def jobs():
    items = dict(JOB_STATE)
    for jf in JOBS.glob("*/job.json"):
        try:
            j = json.loads(jf.read_text(encoding="utf-8"))
            items.setdefault(j["id"], j)
        except Exception:
            pass
    return {"items": sorted(items.values(), key=lambda j: j.get("created", 0), reverse=True)[:50]}


@app.get("/api/jobs/{jid}", dependencies=[Depends(auth)])
def job(jid: str):
    if jid in JOB_STATE:
        return JOB_STATE[jid]
    jf = JOBS / jid / "job.json"
    if jf.exists():
        return json.loads(jf.read_text(encoding="utf-8"))
    raise HTTPException(404, "Auftrag nicht gefunden")


@app.get("/api/jobs/{jid}/log", dependencies=[Depends(auth)])
def job_log(jid: str):
    lf = JOBS / jid / "slicer.log"
    return {"log": lf.read_text(encoding="utf-8")[-8000:] if lf.exists() else ""}


@app.post("/api/jobs/{jid}/print", dependencies=[Depends(auth)])
def job_print(jid: str):
    j = job(jid)
    if j.get("state") != "done":
        raise HTTPException(400, "Auftrag ist noch nicht fertig gesliced")
    g = JOBS / jid / j["gcode"]
    headers = {"X-Api-Key": CFG["moonraker_api_key"]} if CFG.get("moonraker_api_key") else {}
    with g.open("rb") as fh:
        try:
            r = HTTP.post(CFG["moonraker_url"].rstrip("/") + "/server/files/upload", headers=headers,
                          files={"file": (g.name, fh, "application/octet-stream")},
                          data={"print": "true", "root": "gcodes"}, timeout=300)
        except requests.RequestException as e:
            raise HTTPException(502, f"Upload zum Drucker fehlgeschlagen: {e}")
    if r.status_code >= 400:
        raise HTTPException(r.status_code, f"Drucker lehnt Upload ab: {r.text[:300]}")
    j["printed_at"] = time.time()
    if jid in JOB_STATE:
        JOB_STATE[jid]["printed_at"] = j["printed_at"]
    (JOBS / jid / "job.json").write_text(json.dumps(j, ensure_ascii=False, indent=1), encoding="utf-8")
    return {"ok": True, "file": g.name}


@app.get("/api/jobs/{jid}/gcode", dependencies=[Depends(auth)])
def job_gcode(jid: str):
    j = job(jid)
    if j.get("state") != "done":
        raise HTTPException(404, "Kein G-Code")
    return FileResponse(JOBS / jid / j["gcode"], filename=j["gcode"])


@app.get("/api/jobs/{jid}/thumbnail")
def job_thumbnail(jid: str, _: None = Depends(auth)):
    f = JOBS / jid / "thumbnail.png"
    if not f.exists():
        raise HTTPException(404, "Kein Vorschaubild")
    return FileResponse(f, media_type="image/png")


# --------------------------------------------------------------------------
# Meine Dateien + 3D-Platte
# --------------------------------------------------------------------------
MODEL_EXT = (".stl", ".3mf", ".obj")


def my_dirs() -> dict[str, Path]:
    if CFG.get("my_model_dirs"):
        return {f"d{i}": Path(p) for i, p in enumerate(CFG["my_model_dirs"])}
    return {"m": MY_MODELS, "d": Path(os.environ.get("USERPROFILE", str(Path.home()))) / "Downloads"}


def resolve_ref(ref: str) -> Path:
    """ref = 'my:<ordner>/<datei>' (Meine Dateien) oder 'lib:<datei>' (aus der Bibliothek geladen)."""
    if ref.startswith("lib:"):
        p = MODELS / Path(ref[4:]).name
    elif ref.startswith("my:") and "/" in ref:
        folder, name = ref[3:].split("/", 1)
        base = my_dirs().get(folder)
        if base is None:
            raise HTTPException(404, "Ordner unbekannt")
        p = base / Path(name).name
    else:
        raise HTTPException(400, "Ungültige Datei-Referenz")
    if not p.exists():
        raise HTTPException(404, f"Datei nicht gefunden: {p.name}")
    return p


@app.get("/api/myfiles", dependencies=[Depends(auth)])
def myfiles():
    items = []
    for key, d in my_dirs().items():
        if not d.exists():
            continue
        for f in d.iterdir():
            if f.is_file() and f.suffix.lower() in MODEL_EXT:
                st = f.stat()
                items.append({"ref": f"my:{key}/{f.name}", "name": f.name, "size": st.st_size,
                              "modified": st.st_mtime, "folder": "Meine Modelle" if key == "m" else d.name})
    items.sort(key=lambda i: i["modified"], reverse=True)
    return {"items": items}


def _unique(dest: Path) -> Path:
    if not dest.exists():
        return dest
    return dest.with_name(f"{dest.stem}_{time.strftime('%H%M%S')}{dest.suffix}")


@app.post("/api/myfiles/upload", dependencies=[Depends(auth)])
async def myfiles_upload(file: UploadFile = File(...)):
    """Speichert ein Modell in „Meine Modelle“. ZIP-Pakete (z. B. von Printables) werden entpackt."""
    import io
    import zipfile
    name = re.sub(r"[^\w.\- ]+", "_", file.filename or "modell.stl").strip() or "modell.stl"
    data = await file.read()
    saved: list[dict] = []
    if name.lower().endswith(".zip") or data[:2] == b"PK" and not name.lower().endswith(".3mf"):
        try:
            zf = zipfile.ZipFile(io.BytesIO(data))
        except zipfile.BadZipFile:
            raise HTTPException(400, "Das ZIP-Archiv ist beschädigt")
        for info in zf.infolist():
            base = Path(info.filename).name
            if info.is_dir() or not base.lower().endswith(MODEL_EXT) or base.startswith("."):
                continue
            safe = re.sub(r"[^\w.\- ]+", "_", base).strip()
            dest = _unique(MY_MODELS / safe)
            dest.write_bytes(zf.read(info))
            saved.append({"ref": f"my:m/{dest.name}", "name": dest.name})
        if not saved:
            raise HTTPException(400, "Im ZIP ist keine STL-, 3MF- oder OBJ-Datei")
    else:
        if not name.lower().endswith(MODEL_EXT):
            raise HTTPException(400, "Nur STL, 3MF, OBJ oder ZIP")
        dest = _unique(MY_MODELS / name)
        dest.write_bytes(data)
        saved.append({"ref": f"my:m/{dest.name}", "name": dest.name})
    return {"ref": saved[0]["ref"], "name": saved[0]["name"], "all": saved}


@app.post("/api/library/fetch", dependencies=[Depends(auth)])
def library_fetch(body: dict = Body(...)):
    p = download_library_file(body["source"], str(body["model_id"]), str(body["file_id"]), body["file_name"])
    return {"ref": f"lib:{p.name}", "name": body["file_name"]}


def load_mesh(path: Path) -> "trimesh.Trimesh":
    m = trimesh.load(str(path), force="mesh")
    if not isinstance(m, trimesh.Trimesh) or len(m.faces) == 0:
        raise HTTPException(400, f"{path.name} enthält kein 3D-Modell")
    return m


@app.get("/api/mesh")
def mesh(ref: str, _: None = Depends(auth)):
    """Modell als binäre STL für die 3D-Platte in der App (3MF/OBJ werden umgewandelt)."""
    src = resolve_ref(ref)
    cache = MESHES / (re.sub(r"[^\w.\-]+", "_", ref) + f"_{int(src.stat().st_mtime)}.stl")
    if not cache.exists():
        m = load_mesh(src)
        if len(m.faces) > 400_000:  # sehr feine Modelle für die Vorschau vereinfachen
            try:
                m = m.simplify_quadric_decimation(face_count=400_000)
            except Exception:
                pass
        m.export(str(cache))
    return FileResponse(cache, media_type="model/stl", filename=src.stem + ".stl")


@app.post("/api/slice/plate", dependencies=[Depends(auth)])
def slice_plate(body: dict = Body(...)):
    """Platte aus der App: objects=[{ref,x,y,rot,scale}], options={quality,infill,...,arrange}."""
    objs = body.get("objects") or []
    if not objs:
        raise HTTPException(400, "Die Platte ist leer")
    scene = trimesh.Scene()
    names = []
    for i, o in enumerate(objs):
        m = load_mesh(resolve_ref(o["ref"])).copy()
        c = m.bounds.mean(axis=0)
        m.apply_translation([-c[0], -c[1], -m.bounds[0][2]])
        s_ = float(o.get("scale", 1.0))
        if s_ != 1.0:
            m.apply_scale(s_)
        rot = float(o.get("rot", 0.0))
        if rot:
            m.apply_transform(trimesh.transformations.rotation_matrix(np.radians(rot), [0, 0, 1]))
        m.apply_translation([float(o.get("x", 130)), float(o.get("y", 130)), -m.bounds[0][2]])
        nm = Path(o["ref"].split("/")[-1].split(":")[-1]).stem[:40] or f"Teil{i + 1}"
        names.append(nm)
        scene.add_geometry(m, node_name=f"{i + 1}_{nm}", geom_name=f"{i + 1}_{nm}")
    title = body.get("title") or (names[0] if len(names) == 1 else f"{names[0]} + {len(names) - 1} weitere")
    dest = MODELS / f"platte_{time.strftime('%Y%m%d-%H%M%S')}.3mf"
    scene.export(str(dest))
    o = body.get("options") or {}
    opts = read_opts(o.get("quality", "standard"), int(o.get("infill", 15)), bool(o.get("supports", False)),
                     bool(o.get("brim", True)), 1.0, bool(o.get("orient", False)))
    opts["arrange"] = bool(o.get("arrange", False))
    return new_job(dest, opts, title)


@app.get("/api/slicer/check", dependencies=[Depends(auth)])
def slicer_check():
    """Zeigt, ob Slicer und Profile gefunden werden – hilfreich bei der Einrichtung."""
    info: dict[str, Any] = {}
    try:
        info["slicer"] = find_slicer()
    except HTTPException as e:
        info["slicer_error"] = e.detail
    info["profile_dirs"] = [str(p) for p in profile_roots()] if "slicer" in info else []
    idx = profile_index() if "slicer" in info else {"machine": {}, "process": {}, "filament": {}}
    info["counts"] = {k: len(v) for k, v in idx.items()}
    info["kobra4_printers"] = sorted(n for n in idx["machine"] if "Kobra 4" in n)[:20]
    info["kobra4_processes"] = sorted(n for n in idx["process"] if "K4" in n or "Kobra 4" in n)[:40]
    info["configured"] = {"printer": CFG["printer_profile"], "filament": CFG["filament_profile"],
                          "processes": CFG["process_profiles"]}
    missing = []
    for kind, name in [("machine", CFG["printer_profile"]), ("filament", CFG["filament_profile"])] + \
            [("process", n) for n in CFG["process_profiles"].values()]:
        if name not in idx.get(kind, {}):
            missing.append(f"{kind}: {name}")
    info["missing"] = missing
    return info


@app.post("/api/admin/restart", dependencies=[Depends(auth)])
def admin_restart():
    """Beendet den Server; start_kobrahub.bat startet ihn mit neuer Konfiguration/Code neu."""
    threading.Timer(0.5, lambda: os._exit(0)).start()
    return {"ok": True}


@app.exception_handler(HTTPException)
async def http_err(_, exc: HTTPException):
    return JSONResponse(status_code=exc.status_code, content={"error": exc.detail})


if __name__ == "__main__":
    import uvicorn
    print("=" * 60)
    print(" KobraHub Server läuft")
    print(f" Port:        {CFG['port']}")
    print(f" API-Schlüssel (in der App eintragen): {CFG['api_key']}")
    print(f" Drucker-Brücke: {CFG['moonraker_url']}")
    print("=" * 60)
    uvicorn.run(app, host="0.0.0.0", port=int(CFG["port"]), log_level="info")
