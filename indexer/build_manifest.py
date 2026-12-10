#!/usr/bin/env python3
"""Build a repo manifest from the files git tracks at a given commit.

Usage: build_manifest.py --repo PATH [--config config.json] [--out manifest.json]

Reads `git ls-files` (so untracked and ignored files never appear), records
per-file metadata, and reuses the previous manifest's entry when a file's
content hash is unchanged. Output is deterministic so diffs stay small.
Standard library only.
"""
import argparse, ast, fnmatch, hashlib, json, os, re, subprocess, sys

EXTRACTOR_VERSION = 1
LANG = {".py": "python", ".java": "java", ".js": "javascript", ".sol": "solidity", ".sh": "shell",
        ".ps1": "powershell", ".cmd": "batch", ".md": "markdown", ".txt": "text", ".json": "json",
        ".yaml": "yaml", ".yml": "yaml", ".xml": "xml", ".gradle": "gradle", ".css": "css",
        ".html": "html", ".toml": "toml", ".service": "systemd"}


def git(repo, *args):
    return subprocess.run(["git", "-C", repo, *args], check=True, capture_output=True).stdout


def first_sentence(text, limit=200):
    text = re.sub(r"\s+", " ", text).strip()
    m = re.match(r"(.{20,}?[.!?])(\s|$)", text)
    s = m.group(1) if m else text
    return s[:limit].rstrip()


def comment_block(lines, prefixes):
    """Leading comment lines (after an optional shebang), joined."""
    out = []
    for ln in lines[:40]:
        s = ln.strip()
        if s.startswith("#!") or "SPDX-License" in s or s.startswith(("pragma ", "// -*-", "# -*-")):
            continue
        hit = next((p for p in prefixes if s.startswith(p)), None)
        if hit:
            out.append(s[len(hit):].strip(" -="))
        elif s == "" and not out:
            continue
        else:
            break
    return " ".join(x for x in out if x)


def extract_python(text):
    try:
        tree = ast.parse(text)
    except SyntaxError:
        return {}, "", []
    sym = [n.name for n in tree.body if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef))]
    imps = []
    for n in ast.walk(tree):
        if isinstance(n, ast.Import):
            imps += [a.name for a in n.names]
        elif isinstance(n, ast.ImportFrom) and n.module:
            imps.append(n.module)
    doc = first_sentence(ast.get_docstring(tree) or "") or first_sentence(comment_block(text.splitlines(), ["#"]))
    return sym, doc, imps


def extract_java(text):
    sym = re.findall(r"\b(?:class|interface|enum)\s+(\w+)", text)
    sym += re.findall(r"\bpublic\s+(?:static\s+)?(?:final\s+)?[\w<>\[\], ?]+\s+(\w+)\s*\(", text)
    imps = re.findall(r"^import\s+(?:static\s+)?([\w.]+);", text, re.M)
    m = re.search(r"/\*\*(.*?)\*/\s*(?:@\w+(?:\([^)]*\))?\s*)*(?:public\s+|final\s+|abstract\s+)*(?:class|interface|enum)", text, re.S)
    doc = ""
    if m:
        doc = first_sentence(re.sub(r"^\s*\*\s?", "", m.group(1), flags=re.M))
    if not doc:
        doc = first_sentence(comment_block(text.splitlines(), ["//", "*", "/*"]))
    return sym, doc, imps


def extract_js(text):
    sym = re.findall(r"\bfunction\s+(\w+)", text)
    sym += re.findall(r"\b(?:const|let)\s+(\w+)\s*=\s*(?:async\s*)?\(", text)
    imps = re.findall(r"require\(['\"]([^'\"]+)['\"]\)", text) + re.findall(r"from\s+['\"]([^'\"]+)['\"]", text)
    m = re.match(r"\s*/\*\*?(.*?)\*/", text, re.S)
    doc = first_sentence(re.sub(r"^\s*\*\s?", "", m.group(1), flags=re.M)) if m else \
        first_sentence(comment_block(text.splitlines(), ["//"]))
    return sym, doc, imps


def extract_solidity(text):
    sym = re.findall(r"\b(?:contract|library|interface)\s+(\w+)", text)
    sym += re.findall(r"\b(?:function|event|modifier)\s+(\w+)", text)
    imps = re.findall(r'import\s+["\']([^"\']+)["\']', text)
    m = re.search(r"/\*\*?(.*?)\*/\s*contract", text, re.S)
    doc = first_sentence(re.sub(r"^\s*\*\s?", "", m.group(1), flags=re.M)) if m else \
        first_sentence(comment_block(text.splitlines(), ["///", "//"]))
    return sym, doc, imps


def extract_shell(text, prefixes):
    lines = text.splitlines()
    sym = re.findall(r"^\s*(?:function\s+)?(\w+)\s*\(\)\s*\{", text, re.M)
    sym += re.findall(r"^\s*function\s+([\w-]+)", text, re.M) if "function" in text else []
    return sym, first_sentence(comment_block(lines, prefixes)), []


def extract_markdown(text):
    heads = [h.strip() for h in re.findall(r"^#{1,3}\s+(.+)$", text, re.M)][:20]
    body = re.sub(r"```.*?```", "", text, flags=re.S)
    para = next((p for p in re.split(r"\n\s*\n", body)
                 if p.strip() and not p.lstrip().startswith(("#", ">", "|", "!", "-", "*", "<"))), "")
    return heads, first_sentence(para), []


def analyze(lang, text):
    if lang == "python": return extract_python(text)
    if lang == "java": return extract_java(text)
    if lang == "javascript": return extract_js(text)
    if lang == "solidity": return extract_solidity(text)
    if lang == "shell": return extract_shell(text, ["#"])
    if lang == "powershell": return extract_shell(text, ["#"])
    if lang == "batch": return extract_shell(text, ["REM ", "rem ", "::"])
    if lang == "markdown": return extract_markdown(text)
    if lang in ("text",):
        return [], first_sentence(comment_block(text.splitlines(), ["#"]) or text[:400]), []
    return [], "", []


def dedupe(seq, cap=60):
    seen, out = set(), []
    for x in seq:
        if x not in seen:
            seen.add(x); out.append(x)
    return out[:cap]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", required=True)
    ap.add_argument("--config", default=os.path.join(os.path.dirname(os.path.abspath(__file__)), "config.json"))
    ap.add_argument("--out", default="manifest.json")
    a = ap.parse_args()
    cfg = json.load(open(a.config))
    repo = os.path.abspath(a.repo)

    # Record the latest commit that touches anything outside the index's own folder, so the
    # manifest's own commits don't change the recorded SHA (and trigger another commit).
    sha = git(repo, "rev-parse", "HEAD").decode().strip()
    idx = cfg.get("index_paths", [])
    if idx:
        code = git(repo, "log", "-1", "--format=%H", "--", ".", *[f":(exclude){x}" for x in idx]).decode().strip()
        sha = code or sha
    repo_url = cfg.get("repo_url")
    if not repo_url:
        try:
            u = git(repo, "remote", "get-url", "origin").decode().strip()
            repo_url = re.sub(r"\.git$", "", re.sub(r"^git@github\.com:", "https://github.com/", u))
        except subprocess.CalledProcessError:
            repo_url = None

    prev, same_version = {}, False
    if os.path.exists(a.out):
        try:
            old = json.load(open(a.out))
            same_version = old.get("extractor_version") == EXTRACTOR_VERSION
            prev = {f["path"]: f for f in old.get("files", [])}
        except (ValueError, OSError):
            pass

    by_hash = {}                              # paid-for summaries, so a moved/renamed file keeps its summary
    for f in prev.values():
        if f.get("summary_source") == "llm":
            by_hash.setdefault(f.get("sha256"), f)

    def component_of(p):
        hit = next((c for pre, c in cfg["components"] if p.startswith(pre)), None)
        if hit:
            return hit
        return p.split("/", 1)[0] if "/" in p else "root"   # unmapped folders tag themselves

    paths = [p for p in git(repo, "ls-files", "-z").decode("utf-8", "replace").split("\0") if p]
    files, skipped = [], {"excluded": 0, "binary": 0, "too_large": 0}
    reused = 0
    for p in sorted(paths):
        if any(fnmatch.fnmatch(p, pat) or fnmatch.fnmatch(os.path.basename(p), pat) for pat in cfg["exclude"]):
            skipped["excluded"] += 1; continue
        full = os.path.join(repo, p)
        if not os.path.isfile(full):          # symlinks to dirs, submodules
            continue
        size = os.path.getsize(full)
        if size > cfg.get("max_file_bytes", 400000):
            skipped["too_large"] += 1; continue
        raw = open(full, "rb").read()
        if b"\0" in raw[:8000]:
            skipped["binary"] += 1; continue
        h = hashlib.sha256(raw).hexdigest()
        carry = None
        comp = component_of(p)
        if p in prev and prev[p].get("sha256") == h:
            if same_version:
                files.append(dict(prev[p], component=comp)); reused += 1; continue   # re-tag in case config changed
            if prev[p].get("summary_source") == "llm":
                carry = prev[p]          # keep paid-for summary when only the extractor changed
        elif p not in prev and h in by_hash:
            carry = by_hash[h]           # same content at a new path: a rename or move
        text = raw.decode("utf-8", "replace")
        lang = LANG.get(os.path.splitext(p)[1].lower(), "other")
        sym, summ, imps = analyze(lang, text)
        entry = {"path": p, "language": lang, "component": comp, "bytes": size,
                 "lines": text.count("\n") + 1, "sha256": h,
                 "summary": summ, "summary_source": "heuristic" if summ else "none",
                 "symbols": dedupe(sym), "imports": dedupe(imps)}
        if carry:
            entry.update(summary=carry["summary"], summary_source="llm",
                         summary_model=carry.get("summary_model"))
        files.append(entry)

    manifest = {"extractor_version": EXTRACTOR_VERSION, "commit": sha, "repo_url": repo_url,
                "file_count": len(files), "files": files}
    with open(a.out, "w") as f:
        json.dump(manifest, f, indent=1, sort_keys=True); f.write("\n")

    old_paths, new_paths = set(prev), {f["path"] for f in files}
    print(f"commit {sha[:10]}: {len(files)} files indexed "
          f"(reused {reused}, new/changed {len(files) - reused - 0}); "
          f"added {len(new_paths - old_paths)}, removed {len(old_paths - new_paths)}; skipped {skipped}")


if __name__ == "__main__":
    main()
