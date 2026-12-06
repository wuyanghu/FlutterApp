# AI CR 预审（FlutterApp）

PR 触发 → 取 diff + 分层规则 → 调 OpenAI 兼容模型 → 结构化结果回贴行级评论。
**只给建议，不卡门禁**；确定性规则（lint / 测试）才阻塞合并。

## 目录

```
.ai-review/
├── review.py              # 主脚本，Python 标准库，无第三方依赖
├── prompt.md              # 评审 prompt（系统提示词）
├── schema.json            # 模型输出 JSON Schema
└── rules/
    ├── global/            # 全局规则，所有变更都加载
    ├── project/           # 项目规则，所有变更都加载
    └── module/<目录>/     # 模块规则，按 lib/<目录>/ 自动加载
.github/workflows/ai-cr.yml
```

## 一次性配置

在仓库 `Settings → Secrets and variables → Actions` 添加：

| Secret | 示例 | 说明 |
| --- | --- | --- |
| `MODEL_BASE_URL` | `https://api.deepseek.com/v1` | OpenAI 兼容地址，不带 `/chat/completions` 也行 |
| `MODEL_API_KEY` | `sk-...` | 模型网关密钥 |
| `MODEL_NAME` | `deepseek-chat` | 模型名 |

`GITHUB_TOKEN` 由 Actions 自动注入，权限已在 workflow 里声明（`pull-requests: write`）。

## 本地自测（不调模型、不回贴）

```bash
# 1. 生成一份 diff
git diff origin/main...HEAD > /tmp/pr.diff

# 2. 跑解析 + 过滤链路
MODEL_MOCK=1 python .ai-review/review.py --diff-file /tmp/pr.diff --dry-run

# 3. 有 key 时接真模型（仍然不回贴）
MODEL_BASE_URL=... MODEL_API_KEY=... MODEL_NAME=... \
  python .ai-review/review.py --diff-file /tmp/pr.diff --dry-run
```

`--strict` 会在出错时返回非 0，适合手动排查；CI 里不要加，保持非阻塞。

## 常用环境变量

| 变量 | 默认 | 作用 |
| --- | --- | --- |
| `MIN_CONFIDENCE` | `0.7` | 低于该置信度的建议丢弃 |
| `MAX_DIFF_LINES` | `800` | 单次送审的 diff 行数上限 |
| `MAX_FILE_DIFF_LINES` | `160` | 单文件渲染上限 |
| `MAX_FINDINGS` | `8` | 单次最多回贴条数 |
| `MODEL_JSON_MODE` | `1` | 为 `0` 时不发 `response_format`（部分网关不支持） |
| `MODEL_MOCK` | `0` | 为 `1` 时用占位结果跑通链路 |
| `POST_WHEN_CLEAN` | `0` | 为 `1` 时没发现问题也发一条汇总 |
| `REVIEW_PREFIXES` | `lib/,test/,integration_test/,tool/` | 只审这些目录 |
| `REVIEW_SUFFIXES` | `.dart` | 只审这些后缀 |
| `REVIEW_FILES` | `pubspec.yaml,analysis_options.yaml` | 额外评审的根文件 |

## 规则怎么写

规则是普通 Markdown，进 git 跟代码一起 review。每条建议尽量写成：

- **触发场景**：什么代码形态要报警
- **必须 / 禁止**：明确可判定
- **正例 / 反例**：给模型对照

分层：

- `rules/global/`：跨项目通用（空安全、资源释放、安全）
- `rules/project/`：本工程架构、异步生命周期、文案资源
- `rules/module/<目录>/`：只对 `lib/<目录>/` 的变更加载，例如 `rules/module/weather_app/`

误报高时优先改规则或调高 `MIN_CONFIDENCE`，不要直接换更大的模型。

## 设计约束

- **只审 diff**：不扫全仓；行号只认 diff 标注，评论必然落在变更行。
- **非阻塞**：workflow 设了 `continue-on-error: true`，模型 / 网关挂了最多少一条建议。
- **先过滤再回贴**：置信度、行号、去重、条数四道过滤，宁少而准。
- **成本**：单次只送变更文件，超预算截断；按 PR 并发取消旧任务。
- **隐私**：代码会发到 `MODEL_BASE_URL` 指定的网关，公司代码请用内网网关或私有化部署。

## 已知限制

- 每次 push 会产生一条新的 review；需要「更新旧评论」时可后续加标记匹配。
- 只评 `lib/`、`test/`、`integration_test/`、`tool/` 与根目录 `pubspec.yaml`。
- 生成代码（`.g.dart` / `.freezed.dart` / `generated/`）和依赖目录默认跳过。
