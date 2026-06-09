---
name: open-source-skill-publisher
description: One-click workflow for publishing a local Codex skill as an open-source Git repository. Use when the user wants to release, open-source, push, publish, or update a skill folder to git/GitHub with minimal back-and-forth, including git init, metadata checks, commit, remote setup, and push.
metadata:
  short-description: Publish local Codex skills to git
---

# Open Source Skill Publisher

Use this skill when the user wants to publish a local skill folder to git with as little manual confirmation as possible.

## Operating mode

- 路径和 remote 已知 → 直接跑脚本，不逐步确认。
- routine 步骤（validation / git init / add / commit / remote / push）不打断。
- 只在缺失必要信息时**问一次**：skill 目录路径、remote URL。
- 平台认证/网络权限/sandbox 批准不可绕过，遇到时告知用户这是外部安全边界。
- 默认值：branch `main`、commit message `Publish <skill-name> skill`、不自动打 tag、不自动创建 LICENSE。
- 推送前确保 `README.md` 存在。
- 更新已有 GitHub skill repo 时，必须把本次更新说明写入 GitHub 项目页 README（默认 `README.md` 的 `Update Notes` / 更新说明区），不能只 commit 代码。

## Quick workflow

### 速查表

| Step | 做什么 | 🔴 停？ | 失败时 |
|------|--------|---------|--------|
| 1 | 定位 skill 目录 | 否 | 列搜过路径，不猜测 |
| 2 | 确认 remote | **是** | 问一次，无答案→停 |
| 3 | 跑 publish_skill.sh | 否 | 输出错误+退出码，停在原地 |
| 4 | 汇总结果 | 否 | 标注降级路径 |

### 详细步骤

1. Identify the local skill directory.
   - If the user says "this skill" or gives a name, search common roots:
     - `$CODEX_HOME/skills`
     - `~/.codex/skills`
     - `~/.agents/skills`
     - current workspace
   - A valid skill directory must contain `SKILL.md`.
   - 如果找不到 → 告知用户，列出搜过的路径，**不猜测**
   - 如果目录存在但缺 `SKILL.md` → 告知用户这不是有效的 skill 目录
2. 🔴 **STOP — Identify the remote.**
   - Use an existing `origin` remote if present.
   - Otherwise use the remote URL from the user.
   - If no remote can be found, ask for it once.
   - **必须停下来让用户确认 remote URL 再继续推送**
   - 如果用户给的 URL 不是 git 格式 → 提示正确格式，重试一次
3. Run `scripts/publish_skill.sh`.
   - 如果脚本报错 → **不静默**，输出完整错误信息 + 退出码给用户
   - 如果脚本返回非零 → 停在原地，别继续后续步骤
4. Summarize the repository state, commit hash, branch, and push result.

## Updating an existing GitHub skill repo

Use this path when the user says a skill has already changed locally and wants the GitHub page/repository updated.

### 速查表

| Step | 做什么 | 🔴 停？ | 失败时 |
|------|--------|---------|--------|
| 1 | 定位已安装的 skill | 否 | 告知找不到 |
| 2 | 定位/准备 Git 仓库 | 否 | 新建 workspace 复制文件 |
| 3 | 写 README 更新说明 | 否 | README 缺失则先创建 |
| 4 | 提交前校验 | 否 | 标出失败项，不阻止提交 |
| 5 | Commit + push | **force-push** | SSH→HTTPS / rebase / 不 force-push |

### 详细步骤

1. Locate the updated installed skill directory, usually under `~/.codex/skills/<skill-name>` or `~/.agents/skills/<skill-name>`.
2. Locate or prepare the Git repository for that skill.
   - If the current workspace is an empty git repo, copy the updated skill files into it.
   - If the remote repo already has files, prefer preserving GitHub-facing files such as `README.md`, `LICENSE`, `.gitignore`, and examples unless the local update intentionally replaces them.
3. Add explicit GitHub-facing update notes before committing.
   - `README.md` 是 GitHub 项目页面的主要说明文档；每次更新 skill repo 都必须更新它。
   - If `README.md` is missing, create it first, then add an update note.
   - Add or update an `Update Notes` / `更新说明` section near the top or after the intro.
   - Append one concise entry with date, update purpose, and user-visible behavior changes, for example: `- 2026-06-09 — Improved publish workflow: every update now records release notes in README.md.`
   - If the update has a known version, also add or update `VERSION` and/or `CHANGELOG.md`, but these do **not** replace the README update note.
   - If useful, add `metadata.version` and `metadata.updated` in `SKILL.md`.
4. Validate before commit.
   - Check frontmatter includes `name:` and `description:`.
   - Run lightweight script checks, for example `python3 -m py_compile scripts/*.py` with a writable `PYTHONPYCACHEPREFIX` if macOS cache permissions fail.
   - Run a small smoke test for helper scripts when practical.
5. Commit and push.
   - If SSH push fails with `Permission denied (publickey)` and `gh auth status` shows HTTPS auth, switch GitHub remotes from `git@github.com:USER/REPO.git` to `https://github.com/USER/REPO.git`.
   - If push is rejected with `fetch first` or non-fast-forward, run `git pull --rebase origin <branch>`, resolve conflicts by preserving remote GitHub docs plus local skill updates, then push again.
   - 🔴 **STOP — Never force-push unless the user explicitly asks.** 如果用户要求 force-push，先确认一次再执行。

When a rebase conflict happens, keep the user moving: inspect conflict markers, choose the local updated `SKILL.md` when it is the source of truth, merge `README.md` so remote install/license/example sections survive, then continue with `GIT_EDITOR=true git rebase --continue`.

## Bundled script

Use the script instead of manually retyping the git sequence:

```bash
~/.codex/skills/open-source-skill-publisher/scripts/publish_skill.sh \
  /path/to/skill \
  --remote git@github.com:USER/REPO.git
```

Useful options:

```bash
--branch main
--message "Publish my skill"
--tag v0.1.0
--license mit
--readme auto
--dry-run
```

## Pre-publish checks

Before pushing, the script validates:

- `SKILL.md` exists.
- Frontmatter includes `name:` and `description:`.
- `README.md` exists; if missing, the script creates a practical open-source README from `SKILL.md`.
- The folder is either a git repo or can be initialized as one.
- A remote URL exists via `--remote` or existing `origin`.

## README behavior

- Default: `--readme auto`.
- If `README.md` is missing, generate one with project title, summary, installation commands, usage prompts, file structure, and boundary notes.
- When updating an existing skill repo, do **not** leave an existing `README.md` untouched: preserve its content, then append a concise entry to `## Update Notes`.
- Use `--update-note "..."` when the user gives a specific update summary; otherwise derive the note from the commit message and actual changed behavior.
- Use `--readme skip` only when the user explicitly does not want a GitHub-facing explanation.

## License behavior

- Default: do not create a license automatically.
- If the user explicitly asks for an open-source license but gives no preference, use MIT.
- If adding MIT, pass `--license mit`; the script creates `LICENSE` only when one does not already exist.

## Quick example

用户说："把这个 skill 发布到 GitHub 上"

正确执行路径：

1. 当前目录含 `SKILL.md` → 定位成功
2. 🔴 "检测到现有 remote `origin → git@github.com:user/my-skill.git`。用这个还是换一个？" → 用户确认
3. 跑 `scripts/publish_skill.sh /path/to/skill --remote git@github.com:user/my-skill.git`
4. 交付：`commit abc1234 on main, pushed to git@github.com:user/my-skill.git`

## 红灯 — 绝不做的事

- 不 force-push（除非用户明确说并经过 🔴 确认）
- 不覆盖已有 remote 的 `origin`（用现有 remote 或另起名字）
- 不推送无 `README.md` 的仓库（`--readme auto` 保障）
- 不提交包含 secrets / tokens / API keys 的文件
- 不删除 Git 历史（reset --hard / rebase -i / squash 未经确认）
- 不绕过平台认证（SSH key / token / 网络权限）
- 不静默吞掉 publish_skill.sh 的错误
- 不在用户未确认 remote URL 时推送
- 不对空目录或非 skill 目录执行 git init

## Safety boundaries（补充说明）

- Git hosting may still require login, SSH key setup, token auth, or repository creation.
- Codex may still ask for network or sandbox approval for `git push`.
- `agents/openai.yaml` 是 OpenAI GPT 接口定义，多平台发布兼容文件，不应删除。
