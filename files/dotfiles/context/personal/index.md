---
okf_version: '0.2'
---

# Feedback

- [Coding rules](coding-rules.md) - My rules for code written for me: the structure of code comments and keyword-argument
  notation when constructing models and dataclasses by hand.
- [Knowledge base rules](knowledge-base.md) - My rules for where agent knowledge and planning artifacts live: the
  personal, mounted and project OKF bundles, a project's harness-neutral `context/` directory, what is committed, and
  Jira as the lasting record at work.

# Reference

- [Caller-scoped permission gates](caller-scoped-permission-gate.md) - My design for gating a sensitive Claude Code
  action: a `PreToolUse` hook that asks by default, lifted per caller by a launch env var or the calling subagent's
  `agent_type`, with the commit gate as its example.
- [Dotfiles managed by the dot repo](dotfiles-managed-by-dot-repo.md) - The ~/.dot repo and its `dot` CLI: deployment of
  my dotfiles, tools and Claude Code config into $HOME, plus the mounting and loading of my personal, mounted and
  project OKF knowledge bundles.
- [Feature development flow](feature-development-flow.md) - My flow for building software with agents: `/blueprint` for
  a functionality that grows over many features, `/spec`, `/scope` and `/feature` for each feature, and `/implement`
  building each brief on Sonnet, with the artifacts and ids each stage hands down.
- [My tmux setup](tmux-setup.md) - High-level map of my tmux setup in the dot repo: the session and project window
  model, the Claude Code integration through `claude agents --json` and per-session state files, and where to look for
  the details.
- [Open Knowledge Format (OKF) 0.2 specification](references/okf-spec-0-2.md) - Verbatim local copy of the OKF 0.2 spec,
  the authority for writing concepts, indexes and logs in my context bundles.
