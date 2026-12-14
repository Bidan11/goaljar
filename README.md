# GoalJar — on-chain savings jars on Gno.land

**GoalJar** lets anyone create a savings jar with a GNOT goal and a
deadline, chip in toward it, and then settle it trustlessly:

- **Goal reached** → the jar's creator releases the whole pot.
- **Deadline missed** → every contributor refunds *exactly* their own
  deposits. Nobody can touch anyone else's money, ever.

It is a small, complete, fully tested Gno.land app: a pure package
holding the jar state machine, and a thin realm handling storage,
caller authentication and the gnoweb pages.

Built for the **Gnome Tavern Hackathon** (DoraHacks / Gno.land).

## How it works

```
create jar (name, GNOT target, deadline block)
        │
        ▼
   ┌─────────┐   chip in (send ugnot with the call)   ┌──────────┐
   │  open   │ ─────────────────────────────────────▶ │  funded  │
   └─────────┘                                        └──────────┘
        │                                                   │ creator
        │ deadline passes, goal missed                      │ releases
        ▼                                                   ▼
   ┌──────────┐                                       pot paid to
   │ expired  │ ── each contributor refunds ──▶       the creator
   └──────────┘    exactly their own total
```

Rules enforced by the state machine (and covered by tests):

- A jar needs a name, a positive target and a future deadline.
- Chip-ins are open only while the jar is open and before the
  deadline. Overshooting the target is allowed; the full pot is
  released.
- Only the creator can release, and only once the goal is reached
  (releasing stays possible after the deadline if the jar funded).
- Refunds open only after the deadline when the goal was missed.
  Each contributor can refund exactly their own total, once.
- Only direct user calls are accepted for money-moving functions —
  no contract middlemen.

## Layout

| Path | What |
|---|---|
| `p/jar/` | Pure package `gno.land/p/demo/goaljar` — the jar state machine (`jar.gno`) + unit tests for every state transition |
| `r/goaljar/` | Realm `gno.land/r/demo/goaljar` — storage, caller auth, coin handling, `Render()` pages with progress bars |
| `r/goaljar/filetests/` | End-to-end filetest: two jars driven through release and refund with real balance checks |

> The `/demo/` paths are for local development. At deployment the
> packages move under the deployer address
> (`gno.land/r/<address>/goaljar`), and the realm's `gnomod.toml`
> drops its local `[[replace]]` (the chain rejects replace
> directives) — see `BUILD-LOG.md`.

## Run the tests

Requires the Gno toolchain built from source (see `BUILD-LOG.md`
for the exact steps that worked):

```sh
export PATH=$HOME/workspace/bin:$HOME/workspace/tools/go1.25.14/bin:$PATH
export GOPATH=$HOME/workspace/gopath GOCACHE=$HOME/workspace/gocache

cd goaljar
gno test ./...   # pure-package unit tests + realm tests + filetest
gno lint ./...
```

## Try it on a local devnet

```sh
# from the goaljar/ directory
gnodev local ./p/jar ./r/goaljar
# then open http://localhost:8888/r/demo/goaljar
```

## Status — live on the Onyx testnet ✅

GoalJar is deployed and live on the Gno.land Onyx testnet:

- **Live app:** https://onyx.testnets.gno.land/r/g123a7md9ktmj0946s3c3kmkzlvlfrslfdlxet5v/goaljar
- **Realm:** `gno.land/r/g123a7md9ktmj0946s3c3kmkzlvlfrslfdlxet5v/goaljar`
- **Pure package:** `gno.land/p/g123a7md9ktmj0946s3c3kmkzlvlfrslfdlxet5v/goaljar`

Three demo jars are seeded on-chain: *Rainy day fund* (5 / 10 GNOT,
open), *Community laptop for the tavern* (5 / 5 GNOT, funded) and
*Hackathon snacks* (0.5 / 2 GNOT, open). The state machine, realm,
render pages, unit tests and an end-to-end filetest all pass
(`gno test ./...`, `gno lint ./...`). Deployment heights, the GPAS
approval wait and the seeding transactions are recorded in
`BUILD-LOG.md`.
