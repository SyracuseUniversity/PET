#!/usr/bin/env python3
"""Embed one "file card" per manifest file with OpenAI and keep chatbot/data/cards.jsonl in sync.

A file card is the path, component, language, summary, defined symbols and imports.
Only cards that are new or changed (by hash) are embedded; cards for files that no
longer exist are removed, so the store always matches the manifest.

The store is a plain file in the repo (one line per file, sorted by path), so a change
to a few files changes a few lines. The chatbot loads it into an in-memory Chroma
collection at startup. No vector-database server or account is needed.

Environment: OPENAI_API_KEY (and optional OPENAI_BASE_URL). A missing key prints a
warning and exits 0, so forks without secrets do not fail.

  embed_sync.py                                           # sync
  embed_sync.py --dry-run                                 # show what would change
  embed_sync.py --query "where is a record fingerprinted" # try the search
"""
import argparse, hashlib, json, os, sys, time, urllib.error, urllib.request

RETRY_CODES = {429, 500, 502, 503, 504}
FATAL_CODES = {"organization_spend_limit_exceeded", "project_spend_limit_exceeded",
               "credit_balance_exhausted", "insufficient_quota", "invalid_api_key", "model_not_found"}
BATCH = 64                  # cards per embeddings request


class FatalError(RuntimeError):
    pass


# ---------- cards ---------------------------------------------------------------

def file_card(entry, max_chars=6000):
    lines = [entry["path"], f"Component: {entry.get('component', '')}  Language: {entry.get('language', '')}"]
    if entry.get("summary"):
        lines.append("Summary: " + entry["summary"])
    if entry.get("symbols"):
        lines.append("Defines: " + ", ".join(entry["symbols"][:25]))
    if entry.get("imports"):
        lines.append("Uses: " + ", ".join(entry["imports"][:10]))
    return "\n".join(lines)[:max_chars]


def card_hash(card, model, dims):
    return hashlib.sha256(f"{card}\0{model}\0{dims}".encode()).hexdigest()[:32]


def card_metadata(entry, h):
    """Flat str/int values only, so the app can pass them straight to Chroma as metadata."""
    return {"path": entry["path"], "component": entry.get("component") or "", "language": entry.get("language") or "",
            "summary": (entry.get("summary") or "")[:300], "summary_source": entry.get("summary_source") or "none",
            "file_sha256": entry.get("sha256") or "", "lines": int(entry.get("lines") or 0), "card_hash": h}


# ---------- OpenAI embeddings ---------------------------------------------------

def error_info(e):
    try:
        err = json.load(e).get("error") or {}
        return str(err.get("code") or err.get("type") or ""), str(err.get("message") or "")
    except Exception:
        return "", ""


def embed_texts(base, key, model, dims, texts, retries=3, delay=2.0):
    payload = {"model": model, "input": texts, "encoding_format": "float"}
    if dims:
        payload["dimensions"] = dims
    last = "unknown error"
    for attempt in range(retries + 1):
        wait = delay * (2 ** attempt)
        try:
            req = urllib.request.Request(base.rstrip("/") + "/v1/embeddings", data=json.dumps(payload).encode(),
                                         method="POST", headers={"Authorization": f"Bearer {key}",
                                                                 "Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=90) as r:
                data = json.load(r)["data"]
            vecs = [d["embedding"] for d in sorted(data, key=lambda d: d["index"])]
            if len(vecs) != len(texts) or (dims and any(len(v) != dims for v in vecs)):
                raise RuntimeError("embedding response has the wrong shape")
            return vecs
        except urllib.error.HTTPError as e:
            code, msg = error_info(e)
            if e.code in (401, 403) or code in FATAL_CODES:
                hint = (" Check embedding_model in config.json." if code == "model_not_found" else "")
                raise FatalError(f"HTTP {e.code} {code or msg[:120]}.{hint}")
            last = f"HTTP {e.code} {code} {msg[:100]}".strip()
            if e.code not in RETRY_CODES:
                break
            ra = e.headers.get("retry-after")
            if ra and ra.isdigit():
                wait = min(int(ra), 30)
        except (urllib.error.URLError, TimeoutError, ValueError, KeyError) as e:
            last = type(e).__name__
        if attempt < retries:
            time.sleep(wait)
    raise RuntimeError(last)


# ---------- store (chatbot/data/cards.jsonl) ------------------------------------

SCHEMA = 1


def load_store(path, model, dims):
    """{path: record}. A store built with another model, size or schema is discarded."""
    recs, header = {}, None
    if os.path.exists(path):
        try:
            with open(path) as f:
                for n, line in enumerate(f):
                    obj = json.loads(line)
                    if n == 0:
                        header = obj.get("_header")
                    else:
                        recs[obj["path"]] = obj
        except (ValueError, KeyError, OSError):
            print(f"Store {path} could not be read; rebuilding it.")
            return {}
    if recs and header != {"embedding_model": model, "dimensions": dims or 0, "schema": SCHEMA}:
        print("Store was built with a different embedding model or size; recreating it.")
        return {}
    return recs


def save_store(path, recs, model, dims):
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        f.write(json.dumps({"_header": {"embedding_model": model, "dimensions": dims or 0, "schema": SCHEMA}},
                           sort_keys=True) + "\n")
        for p in sorted(recs):
            f.write(json.dumps(recs[p], sort_keys=True, separators=(",", ":")) + "\n")
    os.replace(tmp, path)


def make_record(path, card, meta, vec):
    return {"path": path, "card_hash": meta["card_hash"], "card": card, "meta": meta,
            "embedding": [round(x, 6) for x in vec]}


def search(recs, vec, k):
    """Top-k by cosine distance: [(path, distance, meta)]."""
    def norm(v): return sum(x * x for x in v) ** 0.5 or 1.0
    qn, out = norm(vec), []
    for p, r in recs.items():
        e = r["embedding"]
        out.append((1 - sum(a * b for a, b in zip(vec, e)) / (qn * norm(e)), p, r["meta"]))
    return [(p, d, m) for d, p, m in sorted(out)[:k]]


# ---------- main ----------------------------------------------------------------

def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", default="chatbot/data/manifest.json")
    ap.add_argument("--store", default="chatbot/data/cards.jsonl")
    ap.add_argument("--config", default=os.path.join(here, "config.json"))
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--query", default=None)
    ap.add_argument("--top", type=int, default=5)
    ap.add_argument("--batch-size", type=int, default=BATCH)
    ap.add_argument("--retries", type=int, default=3)
    ap.add_argument("--retry-delay", type=float, default=2.0)
    a = ap.parse_args()

    cfg = json.load(open(a.config)) if os.path.exists(a.config) else {}
    model = cfg.get("embedding_model", "text-embedding-3-large")
    dims = cfg.get("embedding_dimensions", 1024)
    key = os.environ.get("OPENAI_API_KEY")
    base = os.environ.get("OPENAI_BASE_URL", "https://api.openai.com")
    if not key:
        print("::warning::Embedding step skipped: OPENAI_API_KEY not set.")
        return 0
    recs = load_store(a.store, model, dims)

    if a.query:
        vec = embed_texts(base, key, model, dims, [a.query], a.retries, a.retry_delay)[0]
        for path, dist, meta in search(recs, vec, a.top):
            print(f"{dist:.3f}  {path}\n         {meta.get('summary', '')}")
        return 0

    files = json.load(open(a.manifest))["files"]
    cards = {}
    for f in files:
        card = file_card(f)
        cards[f["path"]] = (card, card_metadata(f, card_hash(card, model, dims)))
    todo = [p for p in sorted(cards) if (recs.get(p) or {}).get("card_hash") != cards[p][1]["card_hash"]]
    stale = sorted(set(recs) - set(cards))
    if a.dry_run:
        print(f"Dry run: {len(todo)} to embed, {len(stale)} to delete, {len(cards) - len(todo)} unchanged.")
        return 0

    done, failed, stopped = 0, 0, None
    for i in range(0, len(todo), a.batch_size):
        batch = todo[i:i + a.batch_size]
        try:
            vecs = embed_texts(base, key, model, dims, [cards[p][0] for p in batch], a.retries, a.retry_delay)
        except FatalError as e:
            stopped = str(e); break
        except RuntimeError as e:
            print(f"  failed batch starting at {batch[0]}: {e}", file=sys.stderr)
            failed += len(batch); continue
        for p, v in zip(batch, vecs):
            recs[p] = make_record(p, cards[p][0], cards[p][1], v)
        save_store(a.store, recs, model, dims)          # keep progress after every batch
        done += len(batch)
    deleted = 0
    if not stopped and stale:
        for p in stale:
            recs.pop(p)
        deleted = len(stale)
    if done or deleted or not os.path.exists(a.store):
        save_store(a.store, recs, model, dims)
    print(f"File cards ({model}, {dims} dims): {done} embedded, {failed} failed, "
          f"{len(cards) - len(todo)} unchanged, {deleted} deleted, {len(cards)} files in manifest.")
    if stopped or failed:
        msg = f"Embedding stopped early: {stopped}" if stopped else f"{failed} cards failed to embed; they will be retried on the next run"
        print(f"::error::{msg}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
