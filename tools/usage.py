#!/usr/bin/env python3
"""Skill Mini - count how often each skill was invoked, from local logs.

Reads (read-only):
  ~/.claude/projects/**/*.jsonl          Claude Code transcripts
  ~/.codex/sessions/**/*.jsonl            Codex rollouts
  ~/.codex/archived_sessions/**/*.jsonl

Writes:
  <project>/data/usage.json   skill names, counts and timestamps only.
No conversation text is ever stored. Nothing is sent over the network.

Detection
  Claude: assistant tool_use blocks with name == "Skill" (input.skill), deduped
          by tool_use id; plus user slash commands <command-name>/xxx</command-name>
          where xxx is a known skill (deduped by record uuid), counted as "slash".
          total = Skill tool calls + slash commands.
  Codex:  no Skill tool. A use = the model reading .../<skill>/SKILL.md in a
          shell/exec call, or the user typing $<skill> (known skill names only).
          Calls touching >3 different SKILL.md files (bulk browsing) or patching
          files are ignored. Guardian-review sessions (which embed copies of other
          transcripts) are skipped. Multiple hits for the same skill inside one
          turn count once.
"""
import datetime as dt
import glob
import hashlib
import json
import os
import re
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor
import time

HOME = os.path.expanduser("~")
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "data", "usage.json")
if "--out" in sys.argv:  # Skill Mini 应用里调用时指定输出位置
    OUT = sys.argv[sys.argv.index("--out") + 1]
INVENTORY = os.path.join(ROOT, "data", "inventory.json")
WINDOW_DAYS = 90

NOW = dt.datetime.now(dt.timezone.utc)
CUTOFF = NOW - dt.timedelta(days=WINDOW_DAYS)


def log(*a):
    print(*a, file=sys.stderr, flush=True)


def parse_ts(s):
    if not s or not isinstance(s, str):
        return None
    try:
        return dt.datetime.fromisoformat(s.replace("Z", "+00:00"))
    except ValueError:
        return None


def iso(t):
    return t.astimezone(dt.timezone.utc).isoformat().replace("+00:00", "Z") if t else None


def bare(name):
    return name.rsplit(":", 1)[-1].strip()


# ---------------------------------------------------------------- known skills
def load_known():
    """Return (known bare names, dirname->name alias map)."""
    known, alias = set(), {}
    try:
        inv = json.load(open(INVENTORY, encoding="utf-8"))
    except Exception:
        inv = []
    for s in inv:
        name = s.get("name") or s.get("dirName")
        if not name:
            continue
        name = bare(name)
        known.add(name)
        for p in (s.get("dirName"), s.get("path"), s.get("realPath")):
            if p:
                alias[os.path.basename(p.rstrip("/"))] = name
    # also any skill dirs on disk that the inventory may have missed
    for pat in ("~/.claude/skills/*/SKILL.md", "~/.codex/skills/*/SKILL.md",
                "~/.codex/skills/.system/*/SKILL.md", "~/.agents/skills/*/SKILL.md"):
        for p in glob.glob(os.path.expanduser(pat)):
            d = os.path.basename(os.path.dirname(p))
            known.add(alias.get(d, d))
    return known, alias


KNOWN, ALIAS = load_known()


def norm(name):
    name = bare(name)
    return ALIAS.get(name, name)


# ---------------------------------------------------------------- aggregation
class Agg:
    def __init__(self):
        self.d = {}

    def add(self, tool, skill, ts, kind=None):
        e = self.d.setdefault(skill, {}).setdefault(tool, {"total": 0, "last90": 0, "last": None})
        if tool == "claude":
            e.setdefault("slash", 0)
            e.setdefault("tool", 0)
        e["total"] += 1
        if kind:
            e[kind] += 1
        if ts and ts >= CUTOFF:
            e["last90"] += 1
        if ts and (e["last"] is None or ts > e["last"]):
            e["last"] = ts
        if tool == "claude":
            e.setdefault("_names", set())
        return e


AGG = Agg()
EARLIEST = {"claude": None, "codex": None}
STATS = {"claudeFiles": 0, "codexFiles": 0, "codexGuardianSkipped": 0, "bytes": 0,
         "codexBulkSkipped": 0}


def note_earliest(tool, ts):
    if ts and (EARLIEST[tool] is None or ts < EARLIEST[tool]):
        EARLIEST[tool] = ts


# ---------------------------------------------------------------- Claude Code
CMD_RE = re.compile(r"<command-name>/?([^<\s]+)</command-name>")


def text_of(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return "\n".join(c.get("text", "") for c in content if isinstance(c, dict) and c.get("type") == "text")
    return ""


def scan_claude():
    files = glob.glob(os.path.join(HOME, ".claude/projects/**/*.jsonl"), recursive=True)
    total_bytes = sum(os.path.getsize(f) for f in files)
    log(f"[claude] {len(files)} files, {total_bytes/1e9:.1f} GB")
    seen_tool, seen_slash = set(), set()
    slash_events = []  # filtered after the scan: built-ins like /model are not skills
    done_bytes, t0 = 0, time.time()
    for i, f in enumerate(files):
        STATS["claudeFiles"] += 1
        try:
            size = os.path.getsize(f)
            with open(f, "r", encoding="utf-8", errors="replace") as fh:
                first = True
                for line in fh:
                    if first or EARLIEST["claude"] is None:
                        # earliest: first timestamped line of each file
                        m = re.search(r'"timestamp":"([^"]+)"', line)
                        if m:
                            note_earliest("claude", parse_ts(m.group(1)))
                            first = False
                    if "Skill" not in line and "command-name" not in line:
                        continue
                    try:
                        rec = json.loads(line)
                    except ValueError:
                        continue
                    typ = rec.get("type")
                    msg = rec.get("message")
                    if not isinstance(msg, dict):
                        continue
                    ts = parse_ts(rec.get("timestamp"))
                    if typ == "assistant" and isinstance(msg.get("content"), list):
                        for c in msg["content"]:
                            if isinstance(c, dict) and c.get("type") == "tool_use" and c.get("name") == "Skill":
                                tid = c.get("id") or (rec.get("uuid"), json.dumps(c.get("input"), sort_keys=True))
                                if tid in seen_tool:
                                    continue
                                seen_tool.add(tid)
                                sk = (c.get("input") or {}).get("skill")
                                if not sk or not isinstance(sk, str):
                                    continue
                                e = AGG.add("claude", norm(sk.lstrip("/")), ts, "tool")
                                e["_names"].add(sk.lstrip("/"))
                    elif typ == "user" and "command-name" in line:
                        txt = text_of(msg.get("content"))
                        for m in CMD_RE.finditer(txt):
                            raw = m.group(1)
                            key = rec.get("uuid") or hashlib.sha1((rec.get("timestamp", "") + raw).encode()).hexdigest()
                            if key in seen_slash:
                                continue
                            seen_slash.add(key)
                            slash_events.append((raw, ts))
            done_bytes += size
        except OSError as ex:
            log(f"[claude] skip {f}: {ex}")
        if i % 100 == 0:
            log(f"[claude] {i}/{len(files)} files  {done_bytes/1e9:.1f}/{total_bytes/1e9:.1f} GB  {time.time()-t0:.0f}s")
    skill_names = KNOWN | set(AGG.d)  # known on disk, or seen via the Skill tool
    for raw, ts in slash_events:
        name = norm(raw)
        if name in skill_names:
            e = AGG.add("claude", name, ts, "slash")
            e["_names"].add(raw)
    STATS["bytes"] += total_bytes


# ---------------------------------------------------------------- Codex
SKILLMD_RE = re.compile(r"/([A-Za-z0-9_.{},\-]+)/SKILL\.md")
DOLLAR_RE = re.compile(r"(?<![\w$])\$([a-z0-9][a-z0-9_:\-]*[a-z0-9])")


def skills_in_cmd(s):
    out = set()
    for m in SKILLMD_RE.finditer(s):
        tok = m.group(1)
        if "{" in tok or "}" in tok:
            inner = tok.split("{", 1)[-1].split("}", 1)[0]
            names = inner.split(",")
        else:
            names = [tok]
        for n in names:
            n = n.strip()
            if not n or n in ("skills", ".system", "*") or "*" in n or n.startswith("."):
                continue
            out.add(norm(n))
    return out


def call_text(p):
    t = p.get("type")
    if t == "custom_tool_call":
        v = p.get("input")
    elif t == "function_call":
        v = p.get("arguments")
    else:
        return None
    if isinstance(v, (dict, list)):
        v = json.dumps(v, ensure_ascii=False)
    return v if isinstance(v, str) else None


def open_lines(path):
    """Yield candidate lines of a .jsonl or .jsonl.zst file (zstd + grep prefilter)."""
    if path.endswith(".zst"):
        cmd = ("zstd -dcq -- \"$1\" | LC_ALL=C grep -a -F "
               "-e session_meta -e SKILL.md -e task_started -e '\"role\":\"user\"' || true")
        proc = subprocess.Popen(["/bin/sh", "-c", cmd, "sh", path], stdout=subprocess.PIPE,
                                stderr=subprocess.DEVNULL)
        try:
            for b in proc.stdout:
                yield b.decode("utf-8", "replace")
        finally:
            proc.stdout.close()
            proc.wait()
    else:
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            yield from fh


def codex_file(path):
    """Worker: return (earliest_ts_str, guardian, bulk_skipped, events).
    events = list of (kind, key, ts_str, turn, skill). Only names/ids/timestamps."""
    events, earliest, guardian, bulk = [], None, False, 0
    turn, first = 0, True
    try:
        for line in open_lines(path):
            if first:
                first = False
                if '"session_meta"' in line:
                    try:
                        meta = json.loads(line)
                        earliest = meta.get("timestamp")
                        mp = meta.get("payload") or {}
                        src = json.dumps(mp.get("source"), ensure_ascii=False) if mp.get("source") else ""
                        if "guardian" in src or "guardian" in str(mp.get("thread_source", "")):
                            return earliest, True, 0, []
                    except ValueError:
                        pass
                    continue
            if '"task_started"' in line and len(line) < 4000:
                turn += 1
                continue
            has_md = "SKILL.md" in line
            is_user = '"role":"user"' in line and "$" in line
            if not (has_md or is_user):
                continue
            try:
                rec = json.loads(line)
            except ValueError:
                continue
            if rec.get("type") != "response_item":
                continue
            p = rec.get("payload") or {}
            ts = rec.get("timestamp")
            pt = p.get("type")
            if pt in ("custom_tool_call", "function_call") and has_md:
                s = call_text(p) or ""
                if "*** Begin Patch" in s or "apply_patch" in s:
                    continue
                hits = skills_in_cmd(s)
                if len(hits) > 3:
                    bulk += 1
                    continue
                cid = p.get("call_id") or p.get("id") or (ts, s[:64])
                for sk in hits:
                    events.append(("call", str(cid), ts, turn, sk))
            elif pt == "message" and p.get("role") == "user":
                hits = set()
                for part in p.get("content") or []:
                    if not isinstance(part, dict):
                        continue
                    tx = part.get("text") or ""
                    if not tx or tx.lstrip().startswith(("<", "# AGENTS.md")):
                        continue  # injected context, not typed by the user
                    for m in DOLLAR_RE.finditer(tx):
                        n = norm(m.group(1))
                        if n in KNOWN:
                            hits.add(n)
                if hits:
                    key = p.get("id") or hashlib.sha1((str(ts) + ",".join(sorted(hits))).encode()).hexdigest()
                    for sk in hits:
                        events.append(("user", str(key), ts, turn, sk))
    except OSError:
        pass
    return earliest, guardian, bulk, events


def scan_codex():
    files = glob.glob(os.path.join(HOME, ".codex/sessions/**/*.jsonl"), recursive=True)
    files += glob.glob(os.path.join(HOME, ".codex/sessions/**/*.jsonl.zst"), recursive=True)
    files += glob.glob(os.path.join(HOME, ".codex/archived_sessions/**/*.jsonl"), recursive=True)
    files += glob.glob(os.path.join(HOME, ".codex/archived_sessions/**/*.jsonl.zst"), recursive=True)
    files.sort()
    total_bytes = sum(os.path.getsize(f) for f in files)
    log(f"[codex] {len(files)} files, {total_bytes/1e9:.1f} GB on disk (most are zstd-compressed)")
    seen = set()
    t0 = time.time()
    workers = max(2, min(12, (os.cpu_count() or 4) - 2))
    with ProcessPoolExecutor(max_workers=workers) as ex:
        for i, (f, res) in enumerate(zip(files, ex.map(codex_file, files, chunksize=8))):
            STATS["codexFiles"] += 1
            earliest, guardian, bulk, events = res
            note_earliest("codex", parse_ts(earliest))
            if guardian:
                STATS["codexGuardianSkipped"] += 1
                continue
            STATS["codexBulkSkipped"] += bulk
            counted = set()  # (turn, skill) already counted in this file
            for kind, key, ts, turn, sk in events:
                if (kind, key, sk) in seen:
                    continue  # same call copied into a forked/resumed rollout
                seen.add((kind, key, sk))
                if (turn, sk) in counted:
                    continue
                counted.add((turn, sk))
                AGG.add("codex", sk, parse_ts(ts))
            if i % 250 == 0:
                log(f"[codex] {i}/{len(files)} files  {time.time()-t0:.0f}s")
    STATS["bytes"] += total_bytes


# ---------------------------------------------------------------- main
def main():
    t0 = time.time()
    scan_claude()
    scan_codex()
    skills = {}
    for name in sorted(AGG.d):
        out = {}
        for tool in ("claude", "codex"):
            e = AGG.d[name].get(tool)
            if tool == "claude":
                if e:
                    out["claude"] = {"total": e["total"], "last90": e["last90"], "slash": e["slash"],
                                     "last": iso(e["last"]), "invokedAs": sorted(e.get("_names", []))}
                else:
                    out["claude"] = {"total": 0, "last90": 0, "slash": 0, "last": None}
            else:
                out["codex"] = ({"total": e["total"], "last90": e["last90"], "last": iso(e["last"])}
                                if e else {"total": 0, "last90": 0, "last": None})
        skills[name] = out
    # known-but-never-used skills get explicit zeros so the UI can show them
    for name in sorted(KNOWN - set(skills)):
        skills[name] = {"claude": {"total": 0, "last90": 0, "slash": 0, "last": None},
                        "codex": {"total": 0, "last90": 0, "last": None}}
    data = {
        "generatedAt": iso(NOW),
        "windowDays": WINDOW_DAYS,
        "earliestLog": {k: iso(v) for k, v in EARLIEST.items()},
        "scan": {"claudeFiles": STATS["claudeFiles"], "codexFiles": STATS["codexFiles"],
                 "codexGuardianSkipped": STATS["codexGuardianSkipped"],
                 "codexBulkReadsIgnored": STATS["codexBulkSkipped"],
                 "gigabytes": round(STATS["bytes"] / 1e9, 2), "seconds": round(time.time() - t0, 1)},
        "skills": dict(sorted(skills.items())),
    }
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    tmp = OUT + ".tmp"
    with open(tmp, "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=1)
    os.replace(tmp, OUT)
    log(f"done in {time.time()-t0:.0f}s -> {OUT}")


if __name__ == "__main__":
    main()
