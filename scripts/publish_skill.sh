#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage:
  publish_skill.sh /path/to/skill [options]

Options:
  --remote URL       Git remote URL. Required if origin is not already set.
  --branch NAME      Branch to publish. Default: main.
  --message TEXT     Commit message. Default: "Publish <skill-name> skill".
  --tag NAME         Optional tag to create before pushing.
  --license mit      Create an MIT LICENSE if LICENSE is absent.
  --readme MODE      README handling: auto or skip. Default: auto.
  --update-note TEXT  Append this update note to README.md when --readme auto.
  --dry-run          Print actions without changing files or pushing.
  -h, --help         Show this help.
USAGE
}

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

run() {
  if [[ "$DRY_RUN" == "1" ]]; then
    printf '+ %q' "$1"
    shift
    for arg in "$@"; do printf ' %q' "$arg"; done
    printf '\n'
  else
    "$@"
  fi
}

require_command() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

github_https_from_ssh() {
  local remote_url="$1"
  if [[ "$remote_url" =~ ^git@github\.com:([^/]+/[^.]+)(\.git)?$ ]]; then
    printf 'https://github.com/%s.git\n' "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

push_branch_with_recovery() {
  local branch="$1"
  local output
  local status
  local remote_url
  local https_url

  set +e
  output="$(git push -u origin "$branch" 2>&1)"
  status=$?
  set -e
  printf '%s\n' "$output"
  [[ "$status" -eq 0 ]] && return 0

  if grep -qi 'Permission denied (publickey)' <<< "$output"; then
    remote_url="$(git remote get-url origin 2>/dev/null || true)"
    if command -v gh >/dev/null 2>&1 && gh auth status >/dev/null 2>&1 && https_url="$(github_https_from_ssh "$remote_url")"; then
      printf 'SSH push failed, but GitHub CLI HTTPS auth is available. Switching origin to %s\n' "$https_url"
      git remote set-url origin "$https_url"
      git push -u origin "$branch"
      return
    fi
  fi

  if grep -Eqi 'fetch first|non-fast-forward|Updates were rejected|rejected' <<< "$output"; then
    printf 'Remote branch contains work not present locally. Rebasing onto origin/%s before retrying push.\n' "$branch"
    if ! git pull --rebase origin "$branch"; then
      die "Rebase stopped due to conflicts. Resolve conflict markers, run 'git add <files>' and 'GIT_EDITOR=true git rebase --continue', then run this script or 'git push -u origin $branch' again."
    fi
    git push -u origin "$branch"
    return
  fi

  return "$status"
}

absolute_path() {
  local target="$1"
  if [[ -d "$target" ]]; then
    (cd "$target" && pwd -P)
  else
    die "Skill directory does not exist: $target"
  fi
}

extract_frontmatter_value() {
  local key="$1"
  local file="$2"
  awk -v key="$key" '
    BEGIN { in_fm=0 }
    NR == 1 && $0 == "---" { in_fm=1; next }
    in_fm && $0 == "---" { exit }
    in_fm && $0 ~ "^" key ":" {
      sub("^" key ":[[:space:]]*", "", $0)
      gsub(/^"|"$/, "", $0)
      print $0
      exit
    }
  ' "$file"
}

extract_frontmatter_description() {
  local file="$1"
  awk '
    BEGIN { in_fm=0; capture=0; desc="" }
    NR == 1 && $0 == "---" { in_fm=1; next }
    in_fm && $0 == "---" { exit }
    in_fm && capture {
      if ($0 ~ /^[A-Za-z0-9_-]+:/) { exit }
      line=$0
      sub(/^[[:space:]]+/, "", line)
      if (desc == "") desc=line
      else desc=desc " " line
      next
    }
    in_fm && $0 ~ /^description:[[:space:]]*[|>][[:space:]]*$/ {
      capture=1
      next
    }
    in_fm && $0 ~ /^description:/ {
      sub(/^description:[[:space:]]*/, "", $0)
      gsub(/^"|"$/, "", $0)
      print $0
      exit
    }
    END {
      if (capture) {
        gsub(/[[:space:]]+/, " ", desc)
        gsub(/^ | $/, "", desc)
        print desc
      }
    }
  ' "$file"
}

write_mit_license() {
  local file="$1"
  local owner="$2"
  local year
  year="$(date +%Y)"
  cat > "$file" <<EOF
MIT License

Copyright (c) $year $owner

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
EOF
}

write_readme() {
  local file="$1"
  local skill_name="$2"
  local skill_description="$3"
  local remote_url="$4"
  local repo_slug=""
  local clone_url="$remote_url"

  if [[ "$remote_url" =~ github.com[:/]([^/]+/[^/.]+)(\.git)?$ ]]; then
    repo_slug="${BASH_REMATCH[1]}"
    clone_url="https://github.com/$repo_slug.git"
  fi

  cat > "$file" <<EOF
# $skill_name

> $skill_description

[![Agent Skills](https://img.shields.io/badge/Agent%20Skills-Compatible-green)](https://agentskills.io)

---

## What This Skill Does

\`$skill_name\` is a Codex/Agent Skills compatible skill. It packages a reusable workflow, perspective, or tool instruction set into a portable \`SKILL.md\` folder.

Use it when the task matches the trigger description in \`SKILL.md\`.

---

## Installation

### Codex CLI

\`\`\`bash
git clone $clone_url ~/.codex/skills/$skill_name
\`\`\`

### Claude Code

\`\`\`bash
mkdir -p ~/.claude/skills
git clone $clone_url ~/.claude/skills/$skill_name
\`\`\`

### Manual

Clone or download this repository, then place the folder in your agent runtime's skills directory.

---

## Usage

Invoke the skill naturally in chat, for example:

\`\`\`text
Use $skill_name to help with this task.
\`\`\`

Or explicitly mention:

\`\`\`text
\$$skill_name
\`\`\`

---

## Files

\`\`\`text
$skill_name/
├── SKILL.md
├── README.md
├── references/   # optional supporting material
├── scripts/      # optional helper scripts
└── assets/       # optional reusable assets
\`\`\`

---

## Notes

- \`SKILL.md\` is the source of truth for activation rules and workflow.
- Some runtimes may require a restart or skill reload after installation.
- If this skill depends on network access, credentials, or local tools, those boundaries still apply.
EOF
}

append_update_note() {
  local file="$1"
  local message="$2"
  local note="$3"
  local date
  local entry
  local tmp

  [[ -f "$file" ]] || return 0
  [[ -n "$note" ]] || note="$message"
  [[ -n "$note" ]] || return 0

  date="$(date +%Y-%m-%d)"
  entry="- $date — $note"

  if grep -q '^## Update Notes[[:space:]]*$' "$file"; then
    tmp="$(mktemp)"
    awk -v entry="$entry" '
      BEGIN { inserted=0 }
      /^## Update Notes[[:space:]]*$/ && !inserted {
        print
        print ""
        print entry
        inserted=1
        next
      }
      { print }
    ' "$file" > "$tmp"
    mv "$tmp" "$file"
  else
    cat >> "$file" <<EOF

---

## Update Notes

$entry
EOF
  fi
}

SKILL_DIR=""
REMOTE_URL=""
BRANCH="main"
MESSAGE=""
TAG=""
LICENSE_MODE="none"
README_MODE="auto"
UPDATE_NOTE=""
DRY_RUN="0"

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --remote)
      [[ $# -ge 2 ]] || die "--remote requires a URL"
      REMOTE_URL="$2"
      shift 2
      ;;
    --branch)
      [[ $# -ge 2 ]] || die "--branch requires a name"
      BRANCH="$2"
      shift 2
      ;;
    --message)
      [[ $# -ge 2 ]] || die "--message requires text"
      MESSAGE="$2"
      shift 2
      ;;
    --tag)
      [[ $# -ge 2 ]] || die "--tag requires a name"
      TAG="$2"
      shift 2
      ;;
    --license)
      [[ $# -ge 2 ]] || die "--license requires a mode"
      LICENSE_MODE="$2"
      shift 2
      ;;
    --readme)
      [[ $# -ge 2 ]] || die "--readme requires a mode"
      README_MODE="$2"
      shift 2
      ;;
    --update-note)
      [[ $# -ge 2 ]] || die "--update-note requires text"
      UPDATE_NOTE="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN="1"
      shift
      ;;
    --*)
      die "Unknown option: $1"
      ;;
    *)
      if [[ -z "$SKILL_DIR" ]]; then
        SKILL_DIR="$1"
      else
        die "Unexpected argument: $1"
      fi
      shift
      ;;
  esac
done

[[ -n "$SKILL_DIR" ]] || die "Missing skill directory"
require_command git
require_command awk

SKILL_DIR="$(absolute_path "$SKILL_DIR")"
SKILL_MD="$SKILL_DIR/SKILL.md"
[[ -f "$SKILL_MD" ]] || die "Not a valid skill directory; missing SKILL.md: $SKILL_DIR"

SKILL_NAME="$(extract_frontmatter_value name "$SKILL_MD")"
SKILL_DESCRIPTION="$(extract_frontmatter_description "$SKILL_MD")"
[[ -n "$SKILL_NAME" ]] || die "SKILL.md frontmatter is missing name:"
[[ -n "$SKILL_DESCRIPTION" ]] || die "SKILL.md frontmatter is missing description:"

if [[ -z "$MESSAGE" ]]; then
  MESSAGE="Publish $SKILL_NAME skill"
fi

case "$LICENSE_MODE" in
  none|mit) ;;
  *) die "Unsupported license mode: $LICENSE_MODE" ;;
esac

case "$README_MODE" in
  auto|skip) ;;
  *) die "Unsupported README mode: $README_MODE" ;;
esac

cd "$SKILL_DIR"

if [[ "$DRY_RUN" == "1" ]]; then
  if [[ -z "$REMOTE_URL" && -d .git ]] && git remote get-url origin >/dev/null 2>&1; then
    REMOTE_URL="$(git remote get-url origin)"
  fi
  [[ -n "$REMOTE_URL" ]] || die "No remote URL provided and no existing origin remote found"
  cat <<EOF
Dry run publish plan:
  skill:  $SKILL_NAME
  path:   $SKILL_DIR
  remote: $REMOTE_URL
  branch: $BRANCH
  commit: $MESSAGE
EOF
  [[ "$LICENSE_MODE" == "mit" && ! -f LICENSE ]] && printf '  create: MIT LICENSE\n'
  [[ "$README_MODE" == "auto" && ! -f README.md ]] && printf '  create: README.md\n'
  [[ "$README_MODE" == "auto" ]] && printf '  update: README.md Update Notes\n'
  [[ -n "$TAG" ]] && printf '  tag:    %s\n' "$TAG"
  cat <<EOF

Commands:
  git init -b "$BRANCH"              # only if .git is absent
  git checkout "$BRANCH"             # or create it if absent
  git remote add/set-url origin "$REMOTE_URL"
  git add -A                         # includes README.md update note when --readme auto
  git commit -m "$MESSAGE"           # only if staged changes exist
  git push -u origin "$BRANCH"       # retries HTTPS auth/rebase recovery when possible
EOF
  [[ -n "$TAG" ]] && printf '  git tag "%s" && git push origin "%s"\n' "$TAG" "$TAG"
  exit 0
fi

if [[ ! -d .git ]]; then
  if git init -b "$BRANCH" >/dev/null 2>&1; then
    printf 'Initialized git repository on %s\n' "$BRANCH"
  else
    run git init
    run git checkout -B "$BRANCH"
  fi
else
  if git show-ref --verify --quiet "refs/heads/$BRANCH"; then
    run git checkout "$BRANCH"
  else
    run git checkout -b "$BRANCH"
  fi
fi

if [[ ! -f .gitignore ]]; then
  if [[ "$DRY_RUN" == "1" ]]; then
    printf '+ create .gitignore\n'
  else
    cat > .gitignore <<'EOF'
.DS_Store
*.log
.env
.env.*
node_modules/
__pycache__/
.pytest_cache/
EOF
  fi
fi

if [[ "$LICENSE_MODE" == "mit" && ! -f LICENSE ]]; then
  OWNER="$(git config user.name || true)"
  [[ -n "$OWNER" ]] || OWNER="${USER:-Unknown Author}"
  if [[ "$DRY_RUN" == "1" ]]; then
    printf '+ create MIT LICENSE for %s\n' "$OWNER"
  else
    write_mit_license LICENSE "$OWNER"
  fi
fi

if [[ "$README_MODE" == "auto" && ! -f README.md ]]; then
  write_readme README.md "$SKILL_NAME" "$SKILL_DESCRIPTION" "${REMOTE_URL:-$(git remote get-url origin 2>/dev/null || true)}"
fi

if [[ "$README_MODE" == "auto" ]]; then
  append_update_note README.md "$MESSAGE" "$UPDATE_NOTE"
fi

if [[ -n "$REMOTE_URL" ]]; then
  if git remote get-url origin >/dev/null 2>&1; then
    run git remote set-url origin "$REMOTE_URL"
  else
    run git remote add origin "$REMOTE_URL"
  fi
elif ! git remote get-url origin >/dev/null 2>&1; then
  die "No remote URL provided and no existing origin remote found"
fi

run git add -A

if [[ "$DRY_RUN" == "1" ]]; then
  printf '+ git diff --cached --quiet || git commit -m %q\n' "$MESSAGE"
elif git diff --cached --quiet; then
  printf 'No file changes to commit.\n'
else
  git commit -m "$MESSAGE"
fi

if [[ -n "$TAG" ]]; then
  if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
    TAG_COMMIT="$(git rev-list -n 1 "$TAG")"
    HEAD_COMMIT="$(git rev-parse HEAD)"
    [[ "$TAG_COMMIT" == "$HEAD_COMMIT" ]] || die "Tag already exists on a different commit: $TAG"
    printf 'Tag already exists on current commit: %s\n' "$TAG"
  else
    run git tag "$TAG"
  fi
fi

push_branch_with_recovery "$BRANCH"

if [[ -n "$TAG" ]]; then
  run git push origin "$TAG"
fi

COMMIT_HASH="$(git rev-parse --short HEAD)"
REMOTE_FINAL="$(git remote get-url origin)"

cat <<EOF

Published skill:
  name:   $SKILL_NAME
  path:   $SKILL_DIR
  remote: $REMOTE_FINAL
  branch: $BRANCH
  commit: $COMMIT_HASH
EOF

if [[ -n "$TAG" ]]; then
  printf '  tag:    %s\n' "$TAG"
fi
