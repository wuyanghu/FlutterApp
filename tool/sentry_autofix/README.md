# Sentry Autofix

Sentry 新异常 → Claude Code 定位/修复 → GitHub PR → 飞书群通知。

> 完整的设计、准备清单和原理：Obsidian `面试/02-八股知识/AI-Agent/AI工程化落地与行业实践.md` 的「五、实践二」。
> 已验证：`FLUTTER-0W-5Y` → PR <https://github.com/wuyanghu/FlutterApp/pull/1>，飞书返回 `code: 0`。
> 安全：仓库是公开的，`ios/Runner.xcodeproj/project.pbxproj` 里硬编码的旧 Sentry Token 需要立即撤销。

## 流程

1. 轮询 Sentry 项目的未解决 issue
2. 拉取最新 event（异常、堆栈、environment/release）
3. 为每个 issue 创建一个独立 git worktree / 分支
4. 调用 `claude -p`，让 agent 在 worktree 里定位并修改
5. 运行 `fvm flutter analyze`（agent 执行）
6. 本地提交，按置信度决定是否 push + 创建 GitHub PR
7. 飞书群机器人发送卡片：问题 / 根因 / 修复方案 / PR 链接

安全约束：

- 绝不直接推 `main`，绝不自动合并
- 每个 issue 一个分支，PR 必须人工 review
- 低置信度或没有代码改动：只通知分析结果，不建 PR
- agent 不允许 `git push` / `git commit` / `sudo` / `curl` / `ssh`
- 原生崩溃（没有 Dart in-app 帧）默认只通知，不自动修

## 配置

```bash
mkdir -p ~/.sentry_autofix
cp tool/sentry_autofix/config.example.env ~/.sentry_autofix/env
chmod 600 ~/.sentry_autofix/env
# 编辑 ~/.sentry_autofix/env，填入 token / webhook
```

需要：

- `SENTRY_AUTH_TOKEN`：Sentry → Settings → Auth Tokens，scope：`org:read`、`project:read`、`event:read`
- `FEISHU_WEBHOOK`：飞书群 → 设置 → 群机器人 → 自定义机器人
- `GITHUB_TOKEN`：repo 权限，用于创建 PR；不填则只推分支
- `REPO_DIR` / `GITHUB_REPO` / `BASE_BRANCH`

> 注意：仓库的 `ios/Runner.xcodeproj/project.pbxproj` 里曾硬编码过 Sentry Token，请撤销/轮换后再用于任何自动化。

## 使用

```bash
cd tool/sentry_autofix

# 只看某个 issue 和堆栈，不跑 agent
./run.sh --issue 7848902339 --no-agent

# 本地跑一遍修复，不 push / 不建 PR / 不发飞书
./run.sh --issue 7848902339 --dry-run

# 正式处理一个 issue
./run.sh --issue 7848902339

# 轮询新 issue（最多 2 个）
./run.sh --limit 2
```

首次不带 `--issue` 运行时，只会把现有 issue 标记为已见，避免历史问题刷屏。

## 定时任务

```bash
cp tool/sentry_autofix/launchd.plist ~/Library/LaunchAgents/com.user.sentry-autofix.plist
launchctl load ~/Library/LaunchAgents/com.user.sentry-autofix.plist
# 查看日志
tail -f ~/.sentry_autofix/launchd.log
```

`run.sh` 会从 `~/.sentry_autofix/env` 读取密钥；不要把 env 文件提交到仓库。

## 限制

- 目前优先处理 Dart 异常；原生崩溃需要 dSYM 符号，先只通知
- agent 的修复质量需要人工 review；PR 不自动合并
- 每次 agent 有预算上限（默认 `MAX_BUDGET_USD=1.50`）
- 同一 issue 只处理一次（状态记录在 `~/.sentry_autofix/state.json`）

## 自测

```bash
python3 -m py_compile tool/sentry_autofix/sentry_autofix.py
```
