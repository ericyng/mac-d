# Agents — MacD

`mickyd` is the durable agent for this repo. It answers questions about the
architecture, the vault contract, the gate and signing from dated, sourced
knowledge in `mickyd/knowledge/`, and it can run the build gate read-only.
Everything else it proposes.

- Contract, tiers, report format, journal and inbox rules: `PROTOCOL.md`
- The agent itself: `mickyd/charter.md` (scope, boot order, T0/T1, prohibitions)
- Shared canonical copies: `~/OpenCode/agentkit/` (`sync.sh deploy mac-d`, `sync.sh check`)

## Dispatch

Both harnesses read the same charter. `agentkit/sync.sh deploy mac-d` promotes it
to `.claude/agents/mickyd.md` (a byte-for-byte copy) and
`.opencode/agents/mickyd.md` (same body, read-only frontmatter), so a session
started in this repo resolves `mickyd` with no prompt pasting.

**Interactive, either harness** — full tiers, the agent may do its T2 writes:

```bash
claude --agent mickyd "…"          # Claude Code, from this directory
opencode run --agent mickyd "…"    # OpenCode
```

**Delegated from a parent session** — the same `root:`/`mode:`/`today:`/
`caller:`/`task:` preamble works with `subagent_type: general`
("general-purpose" in Claude Code), or with the `subagent` tool naming `mickyd`.

**Scheduled** — `agentkit/sweep.sh` (LaunchAgent `com.ericng.agent-sweep`,
weekdays 07:30) runs `opencode run --agent mickyd` read-only and writes the
digest into today's daily note. In that pass the OpenCode copy's frontmatter
denies every edit and every shell command except read-only git (`git status`,
`log`, `diff`, `show`, `rev-parse`, `rev-list`, `describe`, `ls-files`,
`branch --show-current`, `remote -v`, and their `-C <path>` / `--no-pager`
forms), so the scheduled pass cannot write even if it is asked to.

Ends its turn with six sections: `Answer`, `Did`/`Would do`, `Proposes`,
`Knowledge changes`, `Open questions`, `Sources`.

## Check it

```bash
node agents/lint.mjs          # shape of charter, journal, inbox
bash ~/OpenCode/agentkit/sync.sh check mac-d   # promoted copies match the charter
```

After a charter edit, redeploy and then restart the OpenCode service — it caches
agent definitions by name, so a changed file is otherwise ignored:

```bash
bash ~/OpenCode/agentkit/sync.sh deploy mac-d && opencode service restart
```

T2 is in effect: journal, knowledge, `PROGRESS.md`, `README.md` and `docs/`
commit straight to `main`. This repo has no remote and never gets one. Code is
T3: a branch in a worktree, the gate, then a proposal.
