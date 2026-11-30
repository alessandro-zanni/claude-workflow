# AGENTS.md

Claude Code plugin marketplace with a single plugin, `workflow` (`plugins/workflow/`). Public
repo, installed by other people: see README.md for what it ships.

## Rules

- **Everything in English** (skills, hooks, docs, commits). Skills tell Claude to reply in the
  user's language; never hardcode one.
- **Nothing personal in the plugin**: no names, emails, accounts, absolute paths, or tools only
  one person uses. Machine-specific steps go in the user's local extension files
  (`~/.claude/workflow/<skill>.md`), which `brief`, `wrap` and `overview` load.
- Paths that differ per user are env vars with a default (`BRAIN_DIR` → `~/brain`,
  `PROJECTS_DIR` → `~/projects`), documented in README.md.
- Third-party skills are recommended in README.md, never copied in.

## Checks before a release

```
bash plugins/workflow/hooks/verify-ts.test.sh
claude plugin validate .
```

## Releases

No `develop` (an exception to gitflow): there is no staging, and users install from `main`, so
merging into `main` is the release. `feat/`/`fix/` branch off `main`; test them with
`claude --plugin-dir plugins/workflow` before merging. To release: merge the branch (or several
together) into `main` with `--no-ff`, then a commit that sets `version` in
`plugins/workflow/.claude-plugin/plugin.json` (semver from the commits since the last tag), tag
`vX.Y.Z`, push `main` with the tag, delete the merged branches locally and remotely. Every merge
that touches `plugins/` gets a new version, so installed copies pick up the change.

After a release, update the local install:

```
claude plugin marketplace update claude-workflow && claude plugin update workflow@claude-workflow
```
