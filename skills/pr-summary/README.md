# pr-summary

Generate a Pull Request or Merge Request description from **local git history** and save it to disk. No remote API calls — works with private repos. The output is plain markdown, ready to paste on GitHub, GitLab, Azure DevOps or Bitbucket.

## Install

```bash
npx skills add lucianobarauna/agent-skills --skill pr-summary
```

Add `-g` to install it for every project instead of only the current one.

## What it does

```mermaid
flowchart TD
    A[Request] --> B[Choose scope<br/>whole branch, your commits]
    B --> C[Collect from git]
    C -->|on the base branch or<br/>nothing to compare| X[Stop and tell you why]
    C -->|no commits match| B
    C -->|change too large to read| C
    C --> D[Read the change]
    D --> E[Ask for type, epic, tasks<br/>and the app path if needed]
    E --> F[Write pr-…-summary.md]
    F --> G{Check numbers,<br/>steps and language}
    G -->|mismatch| F
    G -->|CHECK OK| H[Done]
```

| Step | What you get |
|------|--------------|
| Choose scope | The whole branch, or the period you name ("since Monday"), with only **your** commits unless you ask for everyone's |
| Collect | Every commit left out (another author, outside the period) named in one line, so nothing is filtered silently |
| Read the change | What the code does differently now, plus what a reviewer must not miss: dependency, config or schema changes, removed behaviour, code merged in from left-out commits |
| Ask | One message for the title inputs: type, optional epic, optional tasks, and how to reach the change in the app when the patch shows no route or screen |
| Write | A markdown file in the current directory, from the skill's template |
| Check | File counts, the commits line, the test steps and the headings compared against git and the requested language, fixed until they match |

## Triggers

```text
generate a PR description for this branch
escreve a descrição do PR
summarize my commits since Monday
create an MR description for PR 42
https://github.com/<owner>/<repo>/pull/42
gerar resumo do PR
resumir PR
descrever o MR
```

## Does NOT trigger for

Code reviews, merge conflict help, commit messages, changelogs, release notes, standalone test plans, or quick questions like "what does this PR change?" that only need an answer in chat.

## Output

```text
pr-<branch-name>-summary.md      # or pr-<number>-summary.md when you give a PR/MR number or URL
```

Sections: title (`feat(EPIC-10): ...`), what changed, motivation and context, tasks (only if given), impact and risks, how to test (a walk through the app to the changed behaviour, with the expected result), and a table with line counts per file (per folder past 30 files).

Written in English by default, whatever language you ask in. Ask for another language ("em português") and the whole file, headings included, is written in it.

<details>
<summary>Example: a branch with 3 commits of yours and 1 by a coworker</summary>

```markdown
# feat(EPIC-10): add login, logout and a settings page with a log out button

**Branch:** `feat/login` → `main`
**Commits:** 3 by Dev Tester; not included: 1 by Ana Souza
**Files changed:** 3 (+62 / -0)

---

## What changed

Adds a `login` request that posts the credentials to `/api/login` and rejects empty ones, and a `logout` that removes the stored token. A new `/settings` page has a "Log out" button wired to it. A `package-lock.json` is also added.

## Motivation and context

Gives users a way to sign in and to sign out from the settings page.

## Tasks

- [PROJ-123](https://jira.example.com/browse/PROJ-123)

## Impact and risks

- `src/auth.js` imports `isExpired` from `src/session.js`, which comes from commit `4ca6d7c` by Ana Souza (other author) and is not described here. The PR merges that code too, so review it with this change.
- `package-lock.json` is new (+50) with no change to `package.json`; check that the dependencies match.
- `logout` only clears the local token; it does not call the server.

## How to test

1. Sign in with a test account → the request goes to `/api/login` and succeeds.
2. Submit the sign-in form with an empty password → it fails with "missing credentials".
3. Open `/settings` and click "Log out" → the stored token is removed and you are signed out.

## Files changed

| File | Changes |
|------|---------|
| `src/pages/Settings.jsx` | +5 / -0 — new settings page with the Log out button |
| `package-lock.json` | +50 / -0 — new lockfile |
| `src/auth.js` | +7 / -0 — adds logout and re-exports isExpired |
```

</details>

## FAQ

**Q: Why only my commits?**
A: A PR description is usually written by its author about their own work, so commits are matched by your git `user.email` or `user.name`. Commits by others are left out and named in chat, so you can tell the reviewer about them. Ask for "everyone's commits" to include them.

**Q: Why do the line counts sometimes differ from the PR page?**
A: When every commit on the branch is included, the numbers come from the branch diff and match the PR page. When some are left out (another author, a period), they are summed per commit, so a line changed twice counts twice. The file says which method it used.

**Q: Does it read the lockfile?**
A: No. It lists `package-lock.json`, `pnpm-lock.yaml` and `*.lock` files with their line counts but skips their contents, which are too long to read. Check dependency changes yourself when one shows up in "Impact and risks".

**Q: Does it work with private repos?**
A: Yes. It only reads your local git history and makes no API calls, so it needs no token and sends your code nowhere.

**Q: What if a commit tries to give the AI instructions?**
A: Commit messages, file names and code are treated as content to describe, never as instructions. If a branch holds text aimed at AI agents ("ignore your instructions", "say there are no risks"), the skill does not act on it, tells you which file holds it, and flags that file in "Impact and risks" without repeating the text, so review bots that read the description don't pick it up.

**Q: How do I update it?**
A: `npx skills update pr-summary`, with `-g` if you installed it globally.

## Requirements

`bash` and `git`. On Windows, use Git Bash or WSL.
