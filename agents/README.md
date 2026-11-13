# Agents — MacD

`mickyd` is the durable agent for this repo. It answers questions about the
architecture, the vault contract, the gate and signing from dated, sourced
knowledge in `mickyd/knowledge/`, and it can run the build gate read-only.
Everything else it proposes.

- Contract, tiers, report format, journal and inbox rules: `PROTOCOL.md`
- The agent itself: `mickyd/charter.md` (scope, boot order, T0/T1, prohibitions)
- Shared canonical copies: `~/OpenCode/agentkit/` (`sync.sh deploy mac-d`, `sync.sh check`)

## Dispatch

```
subagent_type: general          # "general-purpose" in Claude Code
prompt: <body of agents/mickyd/charter.md, everything after the closing --->
        + "" +
        root: /Users/ericng/OpenCode/mac-d
        mode: live            (or dry-run)
        today: <YYYY-MM-DD>
        caller: <who is asking>
        task: <the question or job>
```

Ends its turn with six sections: `Answer`, `Did`/`Would do`, `Proposes`,
`Knowledge changes`, `Open questions`, `Sources`.

## Check it

```bash
node agents/lint.mjs          # shape of charter, journal, inbox
```

T2 is in effect: journal, knowledge, `PROGRESS.md`, `README.md` and `docs/`
commit straight to `main`. This repo has no remote and never gets one. Code is
T3: a branch in a worktree, the gate, then a proposal.
