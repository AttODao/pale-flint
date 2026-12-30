# Repository Facts

## Verified Facts (Auto-Appended)

- [cue: offload run devenv shell -- check / pale-flint verification gates] [ev: pf_w3_commit_verify strike 1/3 (commit 6af7245)] [kind: invariant] [conf: high] devenv exists only in the ace container (devenv-2.4.0), not on attodesk, so `offload run -- devenv shell -- check` always fails with "Failed to find executable devenv"; verify pale-flint through offload with `nix build --no-link --option max-jobs 1 --option cores 2 .#checks.x86_64-linux.format .#checks.x86_64-linux.qml-lint .#checks.x86_64-linux.qml-tests` instead (offload syncs cwd, so do not prefix an absolute cd to the worktree path).
- [cue: flow ship node git rebase conflict onto main] [ev: a400217] [kind: review_lesson] [conf: high] When a flow ship node rebases a fix commit onto main that already carries a parallel implementation of the same fix, resolve by taking the newer commit's whole-file version (not git's textual auto-merge), because auto-merge silently keeps superseded hunks such as an onEnabledChanged latch reset that regresses manual-mute preservation.
