#!/usr/bin/env python3
"""Embed one "file card" per manifest file with OpenAI and keep a Chroma collection in sync.

A file card is the path, component, language, summary, defined symbols and imports.
Only cards that are new or changed (by hash) are embedded; cards for files that no
longer exist are deleted, so the collection always matches the manifest.

Environment: OPENAI_API_KEY, CHROMA_API_KEY, CHROMA_TENANT, CHROMA_DATABASE
(or --local-path DIR to use a local Chroma folder while developing).
Missing keys print a warning and exit 0, so forks without secrets do not fail.

  embed_sync.py --manifest chatbot/data/manifest.json     # sync
  embed_sync.py --dry-run                                 # show what would change
  embed_sync.py --query "where is a record fingerprinted" # try the search
"""
import argparse, hashlib, json, os, sys, time, urllib.error, urllib.request

RETRY_CODES = {429, 500, 502, 503, 504}
FATAL_CODES = {"organization_spend_limit_exceeded", "project_spend_limit_exceeded",
               "credit_balance_exhausted", "insufficient_quota", "invalid_api_key", "model_not_found"}
WRITE_BATCH = 64            # records per Chroma write; well under Chroma's per-request limits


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
    """Chroma metadata values must be str/int/float/bool: no lists, no None."""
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


# ---------- Chroma --------------------------------------------------------------

class ChromaStore:
    def __init__(self, collection):
        self.c = collection

    def existing(self):
        """{path: card_hash} for every record in the collection."""
        out, offset = {}, 0
        while True:
            r = self.c.get(limit=100, offset=offset, include=["metadatas"])
            if not r["ids"]:
                return out
            for i, m in zip(r["ids"], r["metadatas"]):
                out[i] = (m or {}).get("card_hash")
            offset += len(r["ids"])

    def upsert(self, ids, embeddings, documents, metadatas):
        self.c.upsert(ids=ids, embeddings=embeddings, documents=documents, metadatas=metadatas)

    def delete(self, ids):
        for i in range(0, len(ids), 100):
            self.c.delete(ids=ids[i:i + 100])

    def query(self, vec, k):
        r = self.c.query(query_embeddings=[vec], n_results=k, include=["metadatas", "distances"])
        return list(zip(r["ids"][0], r["distances"][0], r["metadatas"][0]))


def open_store(name, model, dims, local_path=None):
    import chromadb
    if local_path:
        client = chromadb.PersistentClient(path=local_path)
    else:
        client = chromadb.CloudClient(tenant=os.environ["CHROMA_TENANT"], database=os.environ["CHROMA_DATABASE"],
                                      api_key=os.environ["CHROMA_API_KEY"])
    meta = {"embedding_model": model, "dimensions": dims or 0, "schema": 1}

    def get():
        try:                                        # current Chroma: cosine distance via configuration
            return client.get_or_create_collection(name=name, configuration={"hnsw": {"space": "cosine"}},
                                                   metadata=meta, embedding_function=None)
        except TypeError:                           # older Chroma: cosine distance via metadata
            return client.get_or_create_collection(name=name, metadata={**meta, "hnsw:space": "cosine"},
                                                   embedding_function=None)
    col = get()
    cm = col.metadata or {}
    if cm.get("embedding_model") not in (None, model) or cm.get("dimensions") not in (None, dims or 0):
        print(f"Collection '{name}' was built with a different embedding model or size; recreating it.")
        client.delete_collection(name)
        col = get()
    return ChromaStore(col)


# ---------- main ----------------------------------------------------------------

def main():
    here = os.path.dirname(os.path.abspath(__file__))
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", default="chatbot/data/manifest.json")
    ap.add_argument("--config", default=os.path.join(here, "config.json"))
    ap.add_argument("--local-path", default=None, help="use a local Chroma folder instead of Chroma Cloud")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--query", default=None)
    ap.add_argument("--top", type=int, default=5)
    ap.add_argument("--batch-size", type=int, default=WRITE_BATCH)
    ap.add_argument("--retries", type=int, default=3)
    ap.add_argument("--retry-delay", type=float, default=2.0)
    a = ap.parse_args()

    cfg = json.load(open(a.config)) if os.path.exists(a.config) else {}
    model = cfg.get("embedding_model", "text-embedding-3-large")
    dims = cfg.get("embedding_dimensions", 1024)
    name = cfg.get("chroma_collection", "file_cards")
    key = os.environ.get("OPENAI_API_KEY")
    base = os.environ.get("OPENAI_BASE_URL", "https://api.openai.com")

    missing = [v for v in (["OPENAI_API_KEY"] + ([] if a.local_path else ["CHROMA_API_KEY", "CHROMA_TENANT", "CHROMA_DATABASE"]))
               if not os.environ.get(v)]
    if missing:
        print(f"::warning::Embedding step skipped: {', '.join(missing)} not set.")
        return 0
    store = open_store(name, model, dims, a.local_path)

    if a.query:
        vec = embed_texts(base, key, model, dims, [a.query], a.retries, a.retry_delay)[0]
        for path, dist, meta in store.query(vec, a.top):
            print(f"{dist:.3f}  {path}\n         {meta.get('summary', '')}")
        return 0

    files = json.load(open(a.manifest))["files"]
    cards = {}
    for f in files:
        card = file_card(f)
        cards[f["path"]] = (card, card_metadata(f, card_hash(card, model, dims)))
    existing = store.existing()
    todo = [p for p in sorted(cards) if existing.get(p) != cards[p][1]["card_hash"]]
    stale = sorted(set(existing) - set(cards))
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
        store.upsert(batch, vecs, [cards[p][0] for p in batch], [cards[p][1] for p in batch])
        done += len(batch)
    deleted = 0
    if not stopped:
        store.delete(stale); deleted = len(stale)
    print(f"File cards ({model}, {dims} dims): {done} embedded, {failed} failed, "
          f"{len(cards) - len(todo)} unchanged, {deleted} deleted, {len(cards)} files in manifest.")
    if stopped or failed:
        msg = f"Embedding stopped early: {stopped}" if stopped else f"{failed} cards failed to embed; they will be retried on the next run"
        print(f"::error::{msg}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
