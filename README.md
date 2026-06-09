# Open Source Skill Publisher

一键把本地 skill 发布为开源 Git 仓库。自动完成 skill 目录定位、Git 初始化、质量校验、remote 设置、commit 和 push。

## 安装

```bash
npx skills add alchaincyf/open-source-skill-publisher
```

## 使用

```bash
~/.codex/skills/open-source-skill-publisher/scripts/publish_skill.sh \
  /path/to/skill \
  --remote git@github.com:USER/REPO.git
```

可选参数：

```
--branch main          # 分支名（默认 main）
--message "..."        # commit 信息
--tag v0.1.0           # Git tag
--license mit          # 开源许可证
--readme auto          # README 自动化（默认）
--update-note "..."    # 追加到 README.md 的更新说明
--dry-run              # 只跑不下，预览结果
```

## 触发词

对 Claude Code / Codex 说：发布这个 skill、push 到 GitHub、开源这个 skill、更新远程仓库

## 文件结构

```
open-source-skill-publisher/
├── SKILL.md              # skill 定义
├── README.md             # 本文件
├── agents/openai.yaml    # OpenAI GPT 接口定义（多平台兼容）
└── scripts/
    └── publish_skill.sh  # 发布主脚本
```

## 安全边界

- 不绕过平台认证（SSH key / token）
- 不 force-push 除非你明确要求
- 不做破坏性操作（reset、删除历史）
- 推送前自动校验 `SKILL.md` frontmatter 和 `README.md` 存在
- 更新已有 skill 仓库时，会把本次更新说明写入 `README.md` 的 `Update Notes` 区

## Update Notes

- 2026-06-09 — 完善一键更新流程：更新已有 GitHub skill repo 时，必须在 README.md 项目说明页追加本次更新说明；脚本新增 `--update-note` 参数并默认维护 `Update Notes` 区。
