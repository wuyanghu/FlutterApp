#!/usr/bin/env python3
"""Sentry issue -> Claude Code fix -> GitHub PR -> Feishu notification.

Only uses the Python standard library.

Examples:
  ./run.sh --issue 7848902339 --dry-run       # fetch + local fix, no push/PR/notify
  ./run.sh --issue 7848902339                 # full run for one issue
  ./run.sh --limit 2                          # poll and process up to 2 new issues
  ./run.sh --no-agent --issue 7848902339      # only print issue + stack
"""

from __future__ import annotations

import argparse
import base64
import hashlib
import hmac
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HOME = Path.home()
DEFAULT_STATE = HOME / ".sentry_autofix" / "state.json"
DEFAULT_WORKTREES = HOME / ".sentry_autofix" / "worktrees"

# Sentry.io direct works in this environment; the system proxy may not.
DIRECT = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def env(name: str, default: str | None = None, required: bool = False) -> str:
    value = os.environ.get(name, default)
    if required and not value:
        sys.exit(f"[sentry-autofix] missing env: {name}")
    return value or ""


def log(message: str) -> None:
    ts = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    print(f"[{ts}] {message}", flush=True)


@dataclass
class Config:
    sentry_token: str = field(default_factory=lambda: env("SENTRY_AUTH_TOKEN", required=True))
    sentry_api: str = field(default_factory=lambda: env("SENTRY_API", "https://us.sentry.io/api/0"))
    sentry_org: str = field(default_factory=lambda: env("SENTRY_ORG", "comcompanywupeng"))
    sentry_project: str = field(default_factory=lambda: env("SENTRY_PROJECT", "flutter-0w"))
    feishu_webhook: str = field(default_factory=lambda: env("FEISHU_WEBHOOK"))
    feishu_secret: str = field(default_factory=lambda: env("FEISHU_SECRET"))
    github_token: str = field(default_factory=lambda: env("GITHUB_TOKEN"))
    github_repo: str = field(default_factory=lambda: env("GITHUB_REPO", "wuyanghu/FlutterApp"))
    repo_dir: Path = field(default_factory=lambda: Path(env("REPO_DIR", str(ROOT))))
    base_branch: str = field(default_factory=lambda: env("BASE_BRANCH", "main"))
    state_file: Path = field(default_factory=lambda: Path(env("STATE_FILE", str(DEFAULT_STATE))))
    worktree_dir: Path = field(default_factory=lambda: Path(env("WORKTREE_DIR", str(DEFAULT_WORKTREES))))
    max_budget_usd: str = field(default_factory=lambda: env("MAX_BUDGET_USD", "1.50"))
    agent_timeout: int = field(default_factory=lambda: int(env("AGENT_TIMEOUT", "900")))
    allow_native: bool = field(default_factory=lambda: env("ALLOW_NATIVE", "0") == "1")


# ---------------------------------------------------------------- Sentry API


def sentry_get(cfg: Config, path: str, params: dict | None = None):
    url = cfg.sentry_api.rstrip("/") + path
    if params:
        url += "?" + urllib.parse.urlencode(params)
    req = urllib.request.Request(
        url,
        headers={
            "Authorization": f"Bearer {cfg.sentry_token}",
            "Accept": "application/json",
        },
    )
    try:
        with DIRECT.open(req, timeout=30) as resp:
            return json.load(resp)
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", "replace")[:800]
        raise RuntimeError(f"Sentry API {exc.code} {url}: {body}") from exc


def list_issues(cfg: Config, limit: int) -> list[dict]:
    return sentry_get(
        cfg,
        f"/projects/{cfg.sentry_org}/{cfg.sentry_project}/issues/",
        {
            "query": "is:unresolved",
            "statsPeriod": "14d",
            "sort": "date",
            "limit": str(limit),
        },
    )


def latest_event(cfg: Config, issue_id: str) -> dict:
    return sentry_get(cfg, f"/issues/{issue_id}/events/latest/")


def extract_exception(event: dict) -> dict:
    for entry in event.get("entries", []):
        if entry.get("type") != "exception":
            continue
        for value in entry.get("data", {}).get("values", []):
            stack = (value.get("stacktrace") or {}).get("frames", [])
            frames = []
            for frame in stack:
                frames.append(
                    {
                        "in_app": bool(frame.get("inApp")),
                        "filename": frame.get("filename"),
                        "function": frame.get("function"),
                        "line": frame.get("lineno"),
                    }
                )
            return {
                "type": value.get("type"),
                "value": value.get("value"),
                "frames": frames,
            }
    return {"type": None, "value": None, "frames": []}


def extract_tags(event: dict) -> dict:
    keys = {"environment", "release", "url", "transaction", "device", "os", "level", "user", "runtime"}
    out = {}
    for tag in event.get("tags", []):
        if tag.get("key") in keys:
            out[tag["key"]] = tag.get("value")
    return out


def has_dart_frames(exception: dict) -> bool:
    for frame in exception["frames"]:
        filename = frame.get("filename") or ""
        if frame.get("in_app") and (
            filename.endswith(".dart") or filename.startswith("package:flutter_app/")
        ):
            return True
    return False


def format_frames(exception: dict) -> str:
    lines = []
    for frame in exception["frames"][-25:]:
        lines.append(
            f"- {frame.get('filename')}:{frame.get('line')} "
            f"{frame.get('function')} (in_app={frame.get('in_app')})"
        )
    return "\n".join(lines) or "(no frames)"


# ------------------------------------------------------------------- Feishu


def feishu_send(cfg: Config, title: str, lines: list[str], color: str = "blue") -> None:
    if not cfg.feishu_webhook:
        log("FEISHU_WEBHOOK not set; message preview:")
        log(title)
        for line in lines:
            log(f"  {line}")
        return

    elements = [{"tag": "div", "text": {"tag": "lark_md", "content": "\n".join(lines)}}]
    payload = {
        "msg_type": "interactive",
        "card": {
            "config": {"wide_screen_mode": True},
            "header": {
                "template": color,
                "title": {"tag": "plain_text", "content": title},
            },
            "elements": elements,
        },
    }
    if cfg.feishu_secret:
        timestamp = str(int(time.time()))
        string_to_sign = f"{timestamp}\n{cfg.feishu_secret}"
        sign = base64.b64encode(
            hmac.new(
                string_to_sign.encode("utf-8"), digestmod=hashlib.sha256
            ).digest()
        ).decode("utf-8")
        payload["timestamp"] = timestamp
        payload["sign"] = sign

    req = urllib.request.Request(
        cfg.feishu_webhook,
        data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    try:
        with DIRECT.open(req, timeout=20) as resp:
            body = resp.read().decode("utf-8", "replace")[:300]
            log(f"Feishu response: {body}")
    except Exception as exc:  # noqa: BLE001
        log(f"Feishu notify failed: {exc}")


# -------------------------------------------------------------------- agent


PROMPT_TEMPLATE = """\
你是 Flutter 项目的自动修复 agent。请修复下面这个 Sentry 线上异常。

## 异常
- 标题: {title}
- Sentry: {permalink}
- 环境: {environment} / 版本: {release}
- 位置: {culprit}
- 异常: {exception_type}: {exception_value}

## 堆栈（从旧到新）
{frames}

## 工作方式
1. 在仓库里找到根因（优先看堆栈里 in_app=true 的 .dart 文件）。
2. 做**最小修复**，不要改依赖、CI、密钥、无关文件，不要大规模重构。
3. 运行 `fvm flutter analyze`；如果有针对性测试，也运行。
4. 不要执行 git commit / push，不要改 `.git`。
5. 如果无法确定安全修复，不要改代码，直接说明原因。
6. 最后在仓库根目录写 `.sentry_autofix_report.json`，内容必须是合法 JSON：
{{
  "root_cause": "中文，根因",
  "fix_summary": "中文，改了什么",
  "confidence": "high|medium|low",
  "pr_title": "英文，适合做提交/PR 标题",
  "pr_body": "中文，PR 描述（含根因、修复、验证）",
  "test_result": "运行了哪些检查，结果如何"
}}
写完报告后停止。
"""


def run_agent(cfg: Config, worktree: Path, prompt: str) -> subprocess.CompletedProcess:
    allowed = ",".join(
        [
            "Read",
            "Grep",
            "Glob",
            "Edit",
            "Write",
            "Bash(git *)",
            "Bash(ls *)",
            "Bash(find *)",
            "Bash(fvm flutter *)",
            "Bash(flutter *)",
            "Bash(dart *)",
        ]
    )
    disallowed = ",".join(
        [
            "Bash(git push *)",
            "Bash(git commit *)",
            "Bash(sudo *)",
            "Bash(rm -rf *)",
            "Bash(curl *)",
            "Bash(ssh *)",
        ]
    )
    child_env = os.environ.copy()
    for key in ("SENTRY_AUTH_TOKEN", "FEISHU_WEBHOOK", "FEISHU_SECRET", "GITHUB_TOKEN"):
        child_env.pop(key, None)

    cmd = [
        "claude",
        "-p",
        prompt,
        "--permission-mode",
        "acceptEdits",
        "--allowedTools",
        allowed,
        "--disallowedTools",
        disallowed,
        "--max-budget-usd",
        cfg.max_budget_usd,
        "--output-format",
        "json",
    ]
    log(f"Claude agent start in {worktree}")
    return subprocess.run(
        cmd,
        cwd=str(worktree),
        env=child_env,
        capture_output=True,
        text=True,
        timeout=cfg.agent_timeout,
    )


def parse_report(worktree: Path, stdout: str) -> dict:
    report_file = worktree / ".sentry_autofix_report.json"
    if report_file.exists():
        try:
            report = json.loads(report_file.read_text(encoding="utf-8"))
            report_file.unlink()
            return report
        except Exception as exc:  # noqa: BLE001
            log(f"cannot parse report file: {exc}")
            report_file.unlink(missing_ok=True)

    # Fallback: find a JSON object in the agent's final output.
    try:
        data = json.loads(stdout)
        text = data.get("result") or ""
    except Exception:  # noqa: BLE001
        text = stdout
    match = re.search(r"\{[\s\S]*\}", text)
    if match:
        try:
            return json.loads(match.group(0))
        except Exception:  # noqa: BLE001
            pass
    return {
        "root_cause": "（agent 未输出结构化报告）",
        "fix_summary": text[-1500:] if text else "（无输出）",
        "confidence": "low",
        "pr_title": "fix(sentry): automated fix",
        "pr_body": "Automated fix attempt. Please review the diff.",
        "test_result": "",
    }


# --------------------------------------------------------------------- git


def git(cfg: Config, *args: str, cwd: Path | None = None, check: bool = True) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["git", "-C", str(cwd or cfg.repo_dir), *args],
        capture_output=True,
        text=True,
        check=check,
    )


def prepare_worktree(cfg: Config, issue: dict) -> tuple[Path, str]:
    short_id = issue["shortId"]
    branch = f"sentry-autofix/{short_id.lower()}"
    path = cfg.worktree_dir / short_id
    cfg.worktree_dir.mkdir(parents=True, exist_ok=True)
    git(cfg, "fetch", "origin", "--prune")
    if path.exists():
        git(cfg, "worktree", "remove", "--force", str(path), check=False)
    git(
        cfg,
        "worktree",
        "add",
        "-B",
        branch,
        str(path),
        f"origin/{cfg.base_branch}",
    )
    return path, branch


IGNORED_PREFIXES = (
    ".dart_tool/",
    "build/",
    "ios/Flutter/ephemeral/",
    "ios/Pods/",
    "macos/Flutter/ephemeral/",
    "android/.gradle/",
    "linux/flutter/ephemeral/",
    "windows/flutter/ephemeral/",
)
IGNORED_FILES = {
    ".flutter-plugins",
    ".flutter-plugins-dependencies",
    ".DS_Store",
    "pubspec.lock",
}


def is_generated(path: str) -> bool:
    if path in IGNORED_FILES:
        return True
    return path.startswith(IGNORED_PREFIXES)


def commit_worktree(cfg: Config, worktree: Path, issue: dict, report: dict) -> str:
    """Commit only source changes; drop tool-generated / dependency files."""
    # Flatten any commit the agent might have made, keep worktree changes.
    git(cfg, "reset", "--mixed", f"origin/{cfg.base_branch}", cwd=worktree, check=False)
    changed = git(cfg, "diff", "--name-only", cwd=worktree).stdout.splitlines()
    untracked = git(cfg, "ls-files", "--others", "--exclude-standard", cwd=worktree).stdout.splitlines()
    allowed: list[str] = []
    for path in changed + untracked:
        if not path:
            continue
        if is_generated(path):
            tracked = git(cfg, "ls-files", "--error-unmatch", path, cwd=worktree, check=False)
            if tracked.returncode == 0:
                git(cfg, "checkout", "--", path, cwd=worktree, check=False)
            else:
                candidate = worktree / path
                if candidate.is_file():
                    candidate.unlink(missing_ok=True)
            continue
        if path not in allowed:
            allowed.append(path)

    if not allowed:
        return ""
    git(cfg, "add", "--", *allowed, cwd=worktree)
    stat = git(cfg, "diff", "--cached", "--stat", cwd=worktree).stdout.strip()
    if not stat:
        return ""
    title = report.get("pr_title") or f"fix(sentry): {issue['title'][:60]}"
    body = f"{title}\n\nSentry: {issue['permalink']}"
    git(
        cfg,
        "-c",
        "user.name=Sentry Autofix",
        "-c",
        "user.email=sentry-autofix@users.noreply.github.com",
        "commit",
        "-m",
        body,
        cwd=worktree,
    )
    return stat


def push_branch(cfg: Config, worktree: Path, branch: str) -> None:
    git(cfg, "push", "-u", "origin", branch, cwd=worktree)


def create_pr(cfg: Config, branch: str, issue: dict, report: dict) -> str | None:
    if not cfg.github_token:
        log("GITHUB_TOKEN not set; skip PR creation")
        return None
    payload = {
        "title": report.get("pr_title") or f"fix(sentry): {issue['shortId']}",
        "head": branch,
        "base": cfg.base_branch,
        "body": (
            f"{report.get('pr_body', '')}\n\n"
            f"---\n"
            f"- Sentry: {issue['permalink']}\n"
            f"- Issue: `{issue['shortId']}`\n"
            f"- Root cause: {report.get('root_cause', '')}\n"
            f"- Test: {report.get('test_result', '')}\n"
            f"\n_Generated by sentry-autofix. Please review before merging._"
        ),
    }
    req = urllib.request.Request(
        f"https://api.github.com/repos/{cfg.github_repo}/pulls",
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "Authorization": f"Bearer {cfg.github_token}",
            "Accept": "application/vnd.github+json",
            "X-GitHub-Api-Version": "2022-11-28",
            "Content-Type": "application/json",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            data = json.load(resp)
            return data.get("html_url")
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", "replace")[:500]
        log(f"GitHub PR failed: {exc.code} {body}")
        return None


# ------------------------------------------------------------------- state


def load_state(cfg: Config) -> dict:
    if cfg.state_file.exists():
        try:
            return json.loads(cfg.state_file.read_text(encoding="utf-8"))
        except Exception:  # noqa: BLE001
            pass
    return {"initialized": False, "issues": {}}


def save_state(cfg: Config, state: dict) -> None:
    cfg.state_file.parent.mkdir(parents=True, exist_ok=True)
    cfg.state_file.write_text(json.dumps(state, ensure_ascii=False, indent=2), encoding="utf-8")


# -------------------------------------------------------------------- flow


def process_issue(cfg: Config, issue: dict, dry_run: bool, no_agent: bool) -> dict:
    issue_id = issue["id"]
    log(f"issue {issue['shortId']}: {issue['title']}")
    event = latest_event(cfg, issue_id)
    exception = extract_exception(event)
    tags = extract_tags(event)
    log(f"  exception={exception['type']}: {exception['value']}")
    log(f"  tags={tags}")

    if no_agent:
        return {"status": "fetched", "exception": exception, "tags": tags}

    dart = has_dart_frames(exception)
    if not dart and not cfg.allow_native:
        log("  no Dart in-app frames; skip auto-fix (notify only)")
        lines = [
            f"**问题**: [{issue['title']}]({issue['permalink']})",
            f"**环境**: {tags.get('environment')} / {tags.get('release')}",
            f"**异常**: {exception['type']}: {exception['value']}",
            "**状态**: 原生崩溃/挂起，暂不自动修复，需人工定位",
        ]
        if not dry_run:
            feishu_send(cfg, f"Sentry {issue['shortId']} · 需人工", lines, "orange")
        return {"status": "manual", "exception": exception, "tags": tags}

    worktree, branch = prepare_worktree(cfg, issue)
    prompt = PROMPT_TEMPLATE.format(
        title=issue["title"],
        permalink=issue["permalink"],
        environment=tags.get("environment", ""),
        release=tags.get("release", ""),
        culprit=issue.get("culprit", ""),
        exception_type=exception["type"],
        exception_value=exception["value"],
        frames=format_frames(exception),
    )
    try:
        proc = run_agent(cfg, worktree, prompt)
    except subprocess.TimeoutExpired:
        log("agent timed out")
        return {"status": "timeout", "exception": exception, "tags": tags, "worktree": str(worktree)}

    report = parse_report(worktree, proc.stdout)
    log("agent report: " + json.dumps(report, ensure_ascii=False))
    log(f"agent confidence={report.get('confidence')} root_cause={report.get('root_cause')}")
    if proc.returncode != 0:
        log(f"agent exit={proc.returncode} stderr={proc.stderr[-800:]}")

    stat = commit_worktree(cfg, worktree, issue, report)
    if not stat:
        log("no code changes produced")
        lines = [
            f"**问题**: [{issue['title']}]({issue['permalink']})",
            f"**环境**: {tags.get('environment')} / {tags.get('release')}",
            f"**根因**: {report.get('root_cause', '')}",
            f"**修复方案**: {report.get('fix_summary', '')}",
            "**状态**: 未生成代码修改，需人工确认",
        ]
        if not dry_run:
            feishu_send(cfg, f"Sentry {issue['shortId']} · 仅分析", lines, "orange")
        return {"status": "analyzed", "report": report, "worktree": str(worktree)}

    log("diff:\n" + stat)
    if dry_run:
        log(f"dry-run: worktree kept at {worktree}")
        return {"status": "dry_run", "report": report, "stat": stat, "worktree": str(worktree)}

    pr_url = None
    if report.get("confidence") == "low":
        log("low confidence; do not push")
    else:
        push_branch(cfg, worktree, branch)
        pr_url = create_pr(cfg, branch, issue, report)

    lines = [
        f"**问题**: [{issue['title']}]({issue['permalink']})",
        f"**环境**: {tags.get('environment')} / {tags.get('release')}",
        f"**根因**: {report.get('root_cause', '')}",
        f"**修复方案**: {report.get('fix_summary', '')}",
        f"**验证**: {report.get('test_result', '')}",
        f"**PR**: {pr_url or '未创建（分支 ' + branch + ' 已推送）'}",
        f"**状态**: {'已提 PR，待审核' if pr_url else '需人工处理'}",
    ]
    feishu_send(cfg, f"Sentry {issue['shortId']} · 自动修复", lines, "green" if pr_url else "orange")
    return {"status": "pr" if pr_url else "pushed", "report": report, "pr": pr_url, "worktree": str(worktree)}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--issue", help="process a specific Sentry issue id")
    parser.add_argument("--limit", type=int, default=1)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--no-agent", action="store_true")
    args = parser.parse_args()

    cfg = Config()
    state = load_state(cfg)

    if args.issue:
        issues = [i for i in list_issues(cfg, 50) if i["id"] == args.issue]
        if not issues:
            # fall back to fetching the issue directly
            issue = sentry_get(cfg, f"/issues/{args.issue}/")
            issues = [issue]
    else:
        fetched = list_issues(cfg, max(args.limit * 5, 20))
        if not state.get("initialized"):
            # First scheduled run: mark existing issues as seen, avoid flooding.
            for issue in fetched:
                state["issues"].setdefault(
                    issue["id"], {"status": "seen", "at": now_iso()}
                )
            state["initialized"] = True
            save_state(cfg, state)
            log(f"initialized state with {len(fetched)} existing issues; nothing processed")
            return
        issues = [i for i in fetched if i["id"] not in state["issues"]][: args.limit]

    if not issues:
        log("no new issues")
        return

    for issue in issues:
        try:
            result = process_issue(cfg, issue, args.dry_run, args.no_agent)
            if not args.dry_run:
                state["issues"][issue["id"]] = {
                    "status": result.get("status"),
                    "pr": result.get("pr"),
                    "at": now_iso(),
                }
                save_state(cfg, state)
        except Exception as exc:  # noqa: BLE001
            log(f"issue {issue.get('shortId')} failed: {exc}")
            if not args.dry_run:
                state["issues"][issue["id"]] = {"status": "error", "error": str(exc), "at": now_iso()}
                save_state(cfg, state)


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


if __name__ == "__main__":
    main()
