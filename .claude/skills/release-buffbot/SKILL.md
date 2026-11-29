---
name: release-buffbot
description: Release a new BuffBot version end to end - checks, in-game test checklist, release branch, changelog, TOC bump, fast-forward main, v* tag, push, watch the release workflow, clean up branches, then branch off for the next thing. Use when the user says "release", "cut a release", "ship it", or "/release-buffbot".
---

# Release BuffBot

Walk the release in order. Stop and ask at every **Ask** step; never push,
tag-push or delete branches without the user saying so in this run.

Background:
- `main` is the Forever port. Releases come from a `v*` tag: `.github/workflows/release.yml`
  runs the tests, then the BigWigs packager builds `BuffBot-vX.Y.Z-forever.zip`
  and uploads it to CurseForge and a GitHub release.
- The packager uses `CHANGELOG.md` as the release notes (`.pkgmeta` `manual-changelog`),
  so the top section is what players see.
- History is linear: main is fast-forwarded, tags are lightweight (like `v2.6.10`).
- Commits use Conventional Commits and end with the attribution line from the
  session's system reminder.

## 1. Check the work

```sh
export PATH="$HOME/.luarocks/bin:$PATH"
luacheck . -q
busted
```

Both must be clean. Show `git status --short` and `git log --oneline main..HEAD`
so the user sees what goes out. If there's nothing new since the last tag
(`git describe --tags --abbrev=0`), say so and stop.

## 2. In-game test

Run `./deploy.sh` (copies to `BuffBot_Dev`; `/reload`, or restart the client for new files or TOC changes).

From `git diff <last tag>` build a short checklist of what the tests can't prove,
specific to this release: new UI and icons, saved settings surviving `/reload`,
Settings window Defaults, migrations of old saved values, buffing with an
untouched profile, combat taint (open any new settings pages, then fight and
use the button). Say plainly which logic changed and how confident the tests
make you.

**Ask** which items they tested. Note what's left for after release
(e.g. a class they don't have); don't block on it if they accept that.

## 3. Version

The release branch's name sets the version; don't pick one from the commits.

```sh
git branch --show-current
git describe --tags --abbrev=0
```

- On `release/X.Y.Z`: the version is X.Y.Z.
- On any other branch: **Ask** for the version. Don't suggest one from the
  commit types.

Check that X.Y.Z is newer than the last tag and that `vX.Y.Z` doesn't exist
yet (`git tag -l vX.Y.Z`). If either fails, stop and ask.

## 4. Release branch and commit

If you're not on `release/X.Y.Z` yet, create it from the current branch:

```sh
git switch -c release/X.Y.Z
```

Commit any uncommitted work there, split into sensible Conventional Commits.

## 5. Changelog

The top of `CHANGELOG.md` should be `## X.Y.Z` (rename `## Unreleased`).
Check the bullets against what shipped; point out anything stale (renamed
pages, behaviour that changed during the work). The user often rewrites
the section themselves: **Ask** whether to edit it or wait for their edit,
and commit their text as written.

## 6. Bump and commit

The version is in two places in the TOC: `## Version` (what the game and
the load message read) and the colored number in `## Title` (what the
AddOns list shows). Bump both together; the title's number is replaced
whatever it was, since it has been left behind before (2.7.0 shipped
titled 2.6.10).

```sh
sed -i 's/^## Version: .*/## Version: X.Y.Z/' BuffBot.toc
sed -i -E 's/^(## Title: BuffBot \|cff00ccff)[0-9.]+(\|r)/\1X.Y.Z\2/' BuffBot.toc
grep -E '^## (Version|Title)' BuffBot.toc
```

Both lines must show X.Y.Z; if either doesn't (the title's format
changed), fix it by hand before committing. Versions in code comments
("Before 2.7.0, ...") are history: leave them.

```sh
git add BuffBot.toc CHANGELOG.md
git commit -m "chore: release X.Y.Z" -m "<attribution>"
```

## 7. Merge and tag

```sh
git switch main
git merge --ff-only release/X.Y.Z
git tag vX.Y.Z
```

If the fast-forward fails, stop and ask; don't make a merge commit or rebase on your own.

## 8. Push

**Ask** before pushing: the tag publishes to CurseForge. Then:

```sh
git push origin main vX.Y.Z
```

## 9. Watch the release

```sh
gh run list --limit 3
gh run watch <release run id> --exit-status
gh release view vX.Y.Z
```

Report: the release run's result, the tests run on main, and the GitHub
release with its `BuffBot-vX.Y.Z-forever.zip` asset. On failure, show the
log (`gh run view <id> --log-failed`). CurseForge may lag a few minutes.

## 10. Clean up

**Ask**, then delete the merged local branches (`release/X.Y.Z`, and any
other branch merged into it) with `git branch -d`, never `-D`. They are usually local only;
check `git branch -a` before touching remotes.

## 11. Start the next thing

The next branch is named for the release it will become, which then sets
that release's version (step 3). **Ask** for the next version; don't suggest
one from rules. Then branch off the released main and check it out:

```sh
git switch main
git switch -c release/<next X.Y.Z>
git status -sb
```

Confirm the branch is on the release commit (`git log --oneline -1` shows `vX.Y.Z`).
