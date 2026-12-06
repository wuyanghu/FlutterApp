#!/usr/bin/env python3
"""AI CR 预审：只给建议，不卡门禁。

流程：git diff → 解析新增 / 上下文行 → 加载分层规则 → 调 OpenAI 兼容接口
→ 校验 + 置信度过滤 → 回贴 PR 行级评论。

依赖：Python 3.9+ 标准库，无第三方包。
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
import traceback
import urllib.error
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent
REPO_ROOT = ROOT.parent
SEVERITY_ORDER = {"P0": 0, "P1": 1, "P2": 2}

SKIP_PATTERNS = [
    re.compile(r"\.g\.dart$"),
    re.compile(r"\.freezed\.dart$"),
    re.compile(r"\.mocks\.dart$"),
    re.compile(r"\.gen\.dart$"),
    re.compile(r"(^|/)generated/"),
    re.compile(r"(^|/)build/"),
    re.compile(r"(^|/)\.dart_tool/"),
    re.compile(r"(^|/)Pods/"),
    re.compile(r"(^|/)ephemeral/"),
    re.compile(r"(^|/)\.idea/"),
]
def _env_tuple(name: str, default: str) -> tuple[str, ...]:
    raw = os.getenv(name, default).strip()
    return tuple(part.strip() for part in raw.split(",") if part.strip())


# 可按仓库改：环境变量优先，默认适配 Flutter 工程
REVIEW_PREFIXES = _env_tuple("REVIEW_PREFIXES", "lib/,test/,integration_test/,tool/")
REVIEW_SUFFIXES = _env_tuple("REVIEW_SUFFIXES", ".dart")
ROOT_FILES = set(_env_tuple("REVIEW_FILES", "pubspec.yaml,analysis_options.yaml"))

HUNK_RE = re.compile(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@")


@dataclass
class DiffLine:
    kind: str  # add | ctx | del | hunk
    new_line: int | None
    text: str


@dataclass
class FileDiff:
    path: str
    lines: list[DiffLine] = field(default_factory=list)


def env(name: str, default: str = "") -> str:
    return os.getenv(name, default).strip()


def env_int(name: str, default: int) -> int:
    try:
        return int(env(name, str(default)))
    except ValueError:
        return default


def env_float(name: str, default: float) -> float:
    try:
        return float(env(name, str(default)))
    except ValueError:
        return default


def log(msg: str) -> None:
    print(f"[ai-cr] {msg}", flush=True)


def should_review(path: str) -> bool:
    if any(p.search(path) for p in SKIP_PATTERNS):
        return False
    if path in ROOT_FILES:
        return True
    if not path.endswith(REVIEW_SUFFIXES):
        return False
    return path.startswith(REVIEW_PREFIXES)


def parse_unified_diff(text: str) -> list[FileDiff]:
    files: list[FileDiff] = []
    current: FileDiff | None = None
    new_no = 0
    in_hunk = False

    for raw in text.splitlines():
        if raw.startswith("diff --git "):
            current = None
            in_hunk = False
            continue
        if raw.startswith("+++ "):
            path = raw[4:].split("\t")[0].strip()
            if path.startswith("b/"):
                path = path[2:]
            if path == "/dev/null":
                current = None
            else:
                current = FileDiff(path=path)
                files.append(current)
            continue
        match = HUNK_RE.match(raw)
        if match:
            new_no = int(match.group(1))
            in_hunk = True
            if current is not None:
                current.lines.append(DiffLine("hunk", None, raw))
            continue
        if not in_hunk or current is None:
            continue
        if raw.startswith("+"):
            current.lines.append(DiffLine("add", new_no, raw[1:]))
            new_no += 1
        elif raw.startswith("-"):
            current.lines.append(DiffLine("del", None, raw[1:]))
        elif raw.startswith(" "):
            current.lines.append(DiffLine("ctx", new_no, raw[1:]))
            new_no += 1
        # "\ No newline at end of file" 等忽略

    return files


def render_files(
    file_diffs: list[FileDiff], max_lines: int, max_file_lines: int
) -> tuple[str, dict[str, set[int]], list[str]]:
    chunks: list[str] = []
    valid: dict[str, set[int]] = {}
    skipped: list[str] = []
    total = 0

    for fd in file_diffs:
        rendered: list[str] = []
        for dl in fd.lines:
            if dl.kind == "hunk":
                rendered.append(dl.text)
            elif dl.kind == "add":
                rendered.append(f"+ L{dl.new_line}| {dl.text}")
            elif dl.kind == "ctx":
                rendered.append(f"  L{dl.new_line}| {dl.text}")
            elif dl.kind == "del":
                rendered.append(f"-      | {dl.text}")

        changed = {dl.new_line for dl in fd.lines if dl.kind in ("add", "ctx") and dl.new_line}
        if not rendered or not changed:
            continue
        if len(rendered) > max_file_lines:
            rendered = rendered[:max_file_lines] + [
                f"...(该文件 diff 超过 {max_file_lines} 行，后续已截断)"
            ]
        remaining = max_lines - total
        if remaining <= len(rendered) and remaining < 20:
            skipped.append(fd.path)
            continue
        if len(rendered) > remaining:
            rendered = rendered[:remaining] + ["...(总 diff 超出预算，后续已截断)"]

        chunks.append(f"### {fd.path}\n" + "\n".join(rendered))
        valid[fd.path] = changed
        total += len(rendered)
        if total >= max_lines:
            break

    return "\n\n".join(chunks), valid, skipped


def load_rules(rules_dir: Path, paths: list[str], max_chars: int) -> str:
    parts: list[str] = []

    def add_dir(directory: Path, label: str) -> None:
        if not directory.is_dir():
            return
        for path in sorted(directory.glob("*.md")):
            try:
                parts.append(f"<!-- {label}/{path.name} -->\n{path.read_text('utf-8')}")
            except OSError as exc:
                log(f"读取规则失败 {path}: {exc}")

    add_dir(rules_dir / "global", "global")
    add_dir(rules_dir / "project", "project")

    areas = set()
    for path in paths:
        segments = path.split("/")
        if len(segments) >= 3 and segments[0] == "lib":
            areas.add(segments[1])
    for area in sorted(areas):
        add_dir(rules_dir / "module" / area, f"module/{area}")

    text = "\n\n".join(parts).strip()
    if len(text) > max_chars:
        text = text[:max_chars] + "\n\n...(规则超长，已截断)"
    return text or "（未配置规则）"


def build_user_prompt(rules: str, diff_text: str, skipped: list[str]) -> str:
    parts = ["## 评审规则\n" + rules, "## 变更 diff\n" + diff_text]
    if skipped:
        parts.append("## 未展示的文件（超出预算，不评审）\n" + "\n".join(f"- {p}" for p in skipped))
    return "\n\n".join(parts)


def normalize_findings(raw: object, valid: dict[str, set[int]], min_confidence: float,
                       max_findings: int) -> list[dict]:
    if not isinstance(raw, dict):
        return []
    items = raw.get("findings", [])
    if not isinstance(items, list):
        return []

    out: list[dict] = []
    seen: set[tuple[str, int, str]] = set()
    for item in items[:50]:
        if not isinstance(item, dict):
            continue
        path = str(item.get("file", "")).strip().lstrip("./")
        if path not in valid:
            continue
        try:
            line = int(item.get("line", 0))
            confidence = float(item.get("confidence", 0))
        except (TypeError, ValueError):
            continue
        if line not in valid[path]:
            continue
        if confidence < min_confidence:
            continue
        severity = str(item.get("severity", "P2")).upper()
        if severity not in SEVERITY_ORDER:
            severity = "P2"
        category = re.sub(r"[^\w\-]", "", str(item.get("category", "general"))) or "general"
        key = (path, line, category)
        if key in seen:
            continue
        seen.add(key)
        out.append({
            "file": path,
            "line": line,
            "severity": severity,
            "category": category[:40],
            "confidence": round(confidence, 2),
            "problem": str(item.get("problem", "")).strip()[:300],
            "evidence": str(item.get("evidence", "")).strip()[:600],
            "suggestion": str(item.get("suggestion", "")).strip()[:900],
        })

    out.sort(key=lambda f: (SEVERITY_ORDER[f["severity"]], -f["confidence"]))
    return out[:max_findings]


def extract_json(content: str) -> object:
    content = content.strip()
    content = re.sub(r"^```(?:json)?\s*", "", content)
    content = re.sub(r"\s*```$", "", content)
    start, end = content.find("{"), content.rfind("}")
    if start == -1 or end == -1 or end <= start:
        raise ValueError(f"模型返回不是 JSON: {content[:200]}")
    return json.loads(content[start : end + 1])


def mock_findings(file_diffs: list[FileDiff]) -> list[dict]:
    for fd in file_diffs:
        for dl in fd.lines:
            if dl.kind == "add" and dl.new_line:
                return [{
                    "file": fd.path,
                    "line": dl.new_line,
                    "severity": "P2",
                    "category": "mock",
                    "confidence": 0.99,
                    "problem": "MOCK 模式：链路自测占位，不会调用模型",
                    "evidence": dl.text.strip()[:200],
                    "suggestion": "确认 dry-run 输出与评论格式后删除 MODEL_MOCK。",
                }]
    return []


def _chat_url() -> str:
    base = env("MODEL_BASE_URL", "https://api.openai.com/v1").rstrip("/")
    return base if base.endswith("/chat/completions") else base + "/chat/completions"


def _http_json(method: str, url: str, token: str, payload: dict | None, timeout: int) -> dict:
    data = json.dumps(payload, ensure_ascii=False).encode("utf-8") if payload is not None else None
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
        "Accept": "application/json",
        "User-Agent": "ai-cr-review/1.0",
    }
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        body = resp.read().decode("utf-8", errors="replace")
    return json.loads(body) if body else {}


def call_model(system_prompt: str, user_prompt: str) -> str:
    model = env("MODEL_NAME")
    api_key = env("MODEL_API_KEY")
    if not model or not api_key:
        raise RuntimeError("缺少 MODEL_NAME 或 MODEL_API_KEY")

    timeout = env_int("MODEL_TIMEOUT", 120)
    json_mode = env("MODEL_JSON_MODE", "1") != "0"
    url = _chat_url()

    payload: dict = {
        "model": model,
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt},
        ],
        "temperature": 0.2,
        "max_tokens": env_int("MODEL_MAX_TOKENS", 2000),
    }
    if json_mode:
        payload["response_format"] = {"type": "json_object"}

    last_error: Exception | None = None
    for attempt in range(3):
        try:
            data = _http_json("POST", url, api_key, payload, timeout)
            return data["choices"][0]["message"]["content"]
        except urllib.error.HTTPError as exc:
            body = exc.read().decode("utf-8", errors="replace")[:500]
            if exc.code == 400 and json_mode:
                log("网关不支持 response_format，去掉重试")
                payload.pop("response_format", None)
                json_mode = False
                continue
            if exc.code in (429, 500, 502, 503, 504) and attempt < 2:
                last_error = exc
                time.sleep(2 ** attempt)
                continue
            raise RuntimeError(f"模型调用失败 HTTP {exc.code}: {body}") from exc
        except (urllib.error.URLError, TimeoutError, OSError) as exc:
            last_error = exc
            if attempt < 2:
                time.sleep(2 ** attempt)
                continue
            raise RuntimeError(f"模型调用失败: {exc}") from exc

    raise RuntimeError(f"模型调用重试后仍失败: {last_error}")


def render_comment(finding: dict) -> str:
    return (
        f"**{finding['severity']} · {finding['category']}**（置信度 {finding['confidence']}）\n\n"
        f"{finding['problem']}\n\n"
        f"**证据**：{finding['evidence']}\n\n"
        f"**建议**：{finding['suggestion']}\n\n"
        f"<sub>AI 预审建议 · 不计入门禁</sub>"
    )


def render_summary(findings: list[dict], head_sha: str) -> str:
    lines = [
        f"## 🤖 AI 预审：{len(findings)} 条建议",
        "",
        "> 仅覆盖本次 diff，已按规则与置信度过滤；**只是建议，不影响合并**。",
        "",
    ]
    for f in findings:
        lines.append(
            f"- **{f['severity']}** `{f['file']}:{f['line']}` [{f['category']}] {f['problem']}"
        )
    lines += ["", f"<!-- ai-cr-review head={head_sha} -->"]
    return "\n".join(lines)


def post_review(findings: list[dict], head_sha: str) -> None:
    token = env("GH_TOKEN") or env("GITHUB_TOKEN")
    repo = env("GITHUB_REPOSITORY")
    pr = env("PR_NUMBER")
    api = env("GITHUB_API_URL", "https://api.github.com").rstrip("/")
    if not token or not repo or not pr:
        log("缺少 GH_TOKEN / GITHUB_REPOSITORY / PR_NUMBER，跳过回贴")
        return

    url = f"{api}/repos/{repo}/pulls/{pr}/reviews"
    comments = [
        {"path": f["file"], "line": f["line"], "side": "RIGHT", "body": render_comment(f)}
        for f in findings
    ]
    payload = {
        "commit_id": head_sha,
        "body": render_summary(findings, head_sha),
        "event": "COMMENT",
        "comments": comments,
    }
    try:
        _http_json("POST", url, token, payload, env_int("GITHUB_TIMEOUT", 30))
        log(f"已回贴 review：{len(comments)} 条行级评论")
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")[:500]
        log(f"行级评论失败 HTTP {exc.code}: {body}，降级为汇总评论")
        fallback = dict(payload)
        fallback.pop("comments", None)
        fallback["body"] = payload["body"] + "\n\n" + "\n".join(
            f"- `{f['file']}:{f['line']}` {f['problem']}" for f in findings
        )
        issue_url = f"{api}/repos/{repo}/issues/{pr}/comments"
        _http_json("POST", issue_url, token, {"body": fallback["body"]}, env_int("GITHUB_TIMEOUT", 30))
        log("已回贴汇总评论")


def load_diff(args: argparse.Namespace) -> str:
    if args.diff_file:
        return Path(args.diff_file).read_text("utf-8", errors="replace")

    base, head = env("BASE_SHA"), env("HEAD_SHA")
    if not base or not head:
        raise RuntimeError("缺少 BASE_SHA / HEAD_SHA（或用 --diff-file）")
    cmd = ["git", "diff", "--no-color", "--unified=5", f"{base}...{head}", "--"]
    proc = subprocess.run(cmd, cwd=REPO_ROOT, capture_output=True, text=True, errors="replace")
    if proc.returncode != 0:
        raise RuntimeError(f"git diff 失败: {proc.stderr.strip()[:500]}")
    return proc.stdout


def run(args: argparse.Namespace) -> int:
    max_diff_lines = env_int("MAX_DIFF_LINES", 800)
    max_file_lines = env_int("MAX_FILE_DIFF_LINES", 160)
    min_confidence = env_float("MIN_CONFIDENCE", 0.7)
    max_findings = env_int("MAX_FINDINGS", 8)

    diff_text = load_diff(args)
    file_diffs = [fd for fd in parse_unified_diff(diff_text) if should_review(fd.path)]
    if not file_diffs:
        log("没有需要评审的代码文件，结束")
        return 0

    rendered, valid, skipped = render_files(file_diffs, max_diff_lines, max_file_lines)
    rules = load_rules(ROOT / "rules", list(valid), env_int("MAX_RULES_CHARS", 24000))
    system_prompt = (ROOT / "prompt.md").read_text("utf-8")

    if env("MODEL_MOCK") == "1":
        log("MODEL_MOCK=1，使用占位结果")
        findings = normalize_findings(
            {"findings": mock_findings(file_diffs)}, valid, 0.0, max_findings
        )
    else:
        log(f"请求模型 {env('MODEL_NAME')}，diff 行数 {sum(len(v) for v in valid.values())}")
        content = call_model(system_prompt, build_user_prompt(rules, rendered, skipped))
        findings = normalize_findings(
            extract_json(content), valid, min_confidence, max_findings
        )

    log(f"过滤后 {len(findings)} 条建议")
    print(json.dumps(findings, ensure_ascii=False, indent=2), flush=True)

    if args.dry_run:
        log("--dry-run：不调用 GitHub API")
        return 0

    if findings:
        post_review(findings, env("HEAD_SHA"))
    elif env("POST_WHEN_CLEAN") == "1":
        post_review([], env("HEAD_SHA"))
    else:
        log("无建议，不刷评论")
    return 0


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="AI CR pre-review")
    parser.add_argument("--dry-run", action="store_true", help="只打印结果，不回贴")
    parser.add_argument("--diff-file", help="读取本地 diff 文件（自测用）")
    parser.add_argument("--strict", action="store_true", help="出错时返回非 0")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    try:
        return run(args)
    except Exception as exc:  # noqa: BLE001 - CI 里永远不阻塞合并
        log(f"执行失败（不阻塞合并）: {exc}")
        if args.strict:
            traceback.print_exc()
            return 1
        return 0


if __name__ == "__main__":
    sys.exit(main())
