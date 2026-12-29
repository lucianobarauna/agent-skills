# agent-skills

A personal collection of [Claude Code](https://docs.anthropic.com/en/docs/claude-code) skills for day-to-day development workflows. Skills are shared publicly — feel free to use them in your own projects.

## Installation

Skills are installed via [`npx skills`](https://skills.sh):

```bash
# one skill
npx skills add lucianobarauna/agent-skills --skill <skill-name>

# every skill in this repo
npx skills add lucianobarauna/agent-skills
```

Add `-g` to install globally (every project) instead of only the current one. To update later: `npx skills update <skill-name>` (with `-g` for global installs).

## Structure

Each skill lives in its own folder under `skills/`:

```
skills/
└── <skill-name>/
    ├── SKILL.md    # skill definition loaded by Claude Code
    ├── README.md   # detailed documentation
    ├── scripts/    # optional: scripts the skill runs
    └── assets/     # optional: templates and other files the skill reads
```

Evals (`evals/`) are kept local and are not part of the published skills.

## Standards

- **Language:** all `SKILL.md` files are written in English.
- **Documentation:** every skill has a `README.md` with a detailed explanation of what it does, how it triggers, and what it does not cover.

## Skills

| Skill | Description |
|-------|-------------|
| [pr-summary](./skills/pr-summary) | Generate a structured PR/MR description from your own local git commits — no API needed. Ready to paste on GitHub, GitLab, Azure DevOps or Bitbucket. |

## Quick Start

### Create a PR summary from local commits

```bash
npx skills add lucianobarauna/agent-skills --skill pr-summary
```

Then in Claude Code, ask:
- "Summarize my commits since Monday"
- "Generate a PR description for today's work"
- "Create an MR description from commits since 2026-03-20"
