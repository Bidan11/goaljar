# GoalJar — Build Log

## Phase 1 — local build (2026-12-03) ✅

### Toolchain (exact steps that worked, for reproducibility)

Prebuilt Gno binaries were avoided on purpose: they ship with a
GNOROOT bug that breaks `gno test` / `gnodev`. Everything below is
built from source under `~/workspace`.

```sh
# 1. Go — gno v1.8.0's go.mod requires go 1.25.9; distro Go was 1.24.
curl -LO https://go.dev/dl/go1.25.14.linux-amd64.tar.gz
mkdir -p ~/workspace/tools && tar -C ~/workspace/tools -xzf go1.25.14.linux-amd64.tar.gz
mv ~/workspace/tools/go ~/workspace/tools/go1.25.14

# 2. Gno v1.8.0 from source.
git clone --depth 1 --branch v1.8.0 https://github.com/gnolang/gno ~/workspace/gno-src
cd ~/workspace/gno-src
export PATH=$HOME/workspace/tools/go1.25.14/bin:$PATH
export GOPATH=$HOME/workspace/gopath GOCACHE=$HOME/workspace/gocache
make install   # ~8-9 min; installs gno, gnokey, gnodev into $GOPATH/bin
cp ~/workspace/gopath/bin/{gno,gnokey,gnodev} ~/workspace/bin/
```

Environment for every `gno` command afterwards:

```sh
export PATH=$HOME/workspace/bin:$HOME/workspace/tools/go1.25.14/bin:$PATH
export GOPATH=$HOME/workspace/gopath GOCACHE=$HOME/workspace/gocache
export no_proxy=localhost,127.0.0.1   # the sandbox proxy breaks localhost RPC
```

Verified: `gno version` → v1.8.0; `gno test` passes on
`examples/gno.land/r/demo/counter`.

### What was built

- `p/jar/` — pure package `gno.land/p/demo/goaljar`: the jar state
  machine. `NewJar` validation, `ChipIn`, `Release` (creator-only,
  goal must be reached), `Refund` (post-deadline + goal missed,
  exact own total, once), status/progress helpers, unicode progress
  bar. Errors are *returned*; the realm decides to panic.
- `r/goaljar/` — realm `gno.land/r/demo/goaljar`: storage
  (`map[int]*jar.Jar`), caller auth via `cur.Previous()` (direct
  user calls only), coin intake via `unsafe.OriginSend()`, payouts
  via `chain/banker`, and `Render()` gnoweb pages (index with
  per-jar progress bars + a detail page per jar).
- Tests: 13 pure-package unit tests (every state transition and
  failure mode), 4 realm unit tests (full release lifecycle, refund
  flow, input validation, render pages), 1 end-to-end filetest
  (two jars — one funded → released, one missed → refunded — with
  real balance assertions). **`gno test ./...` and `gno lint ./...`
  are green.**

### Verified on a local devnet (gnodev)

Deployed both packages to a local `gnodev` chain under the test1
address namespace and drove the live realm with `gnokey`:
`CreateJar("Rainy day fund", 1000000, 100000)` → `ChipIn` with
`-send 1000000ugnot` → render page showed 100% / funded → `Release`
succeeded. Two gotchas found and solved on the way:

1. **`testing.SetRealm` / `SetOriginSend` / `SetHeight` only take
   effect when called directly in the test function's own body** —
   not from helper functions. (Proved by probe tests; the gno
   examples all call them inline.) All tests follow that pattern.
2. **The chain rejects a `gnomod.toml` containing `[[replace]]`**
   (`addpkg` → "invalid package"). The replace is required for
   local workspace resolution, so it stays in the repo; the deploy
   step must stage a copy whose gnomod uses a plain `require`
   instead. Also note the chain requires the package *name* to
   match the last path element (hence the pure package is named
   `goaljar`, imported with the alias `jar`).

## Next phases

- **Phase 2 — keys & funds:** create a `gnokey` key (Joy's own,
  seed phrase stays with Joy), claim testnet GNOT from
  faucet.gno.land. Budget ≈100 GNOT storage deposit + gas.
- **Phase 3 — Onyx deployment (Dec 12, hard deadline Dec 15–16):**
  rewrite module paths `/demo/` → `/<deployer-address>/` in a
  deploy staging copy (imports, `renderPrefix`, gnomod), strip the
  `[[replace]]`, `addpkg` the pure package then the realm to the
  Onyx testnet (chain-id `onyx-1`), then seed 2–3 demo jars.
  GPAS approval can lag — do not leave this to the last days.
- **Phase 4 — demo & submission (Dec 13–14):** narrated demo video
  (screen recording + AI voiceover) walking the gnoweb pages and a
  full jar lifecycle; DoraHacks BUIDL submission with repo link,
  live testnet links and the video. Hackathon deadline:
  **Dec 18, 07:00 Dhaka.**

## Phase 3 — Onyx deployment (2026-12-12, live 2026-12-14) ✅

- Deployer: `g123a7md9ktmj0946s3c3kmkzlvlfrslfdlxet5v` (testnet-only key).
- Pure package `gno.land/p/g123a7md9ktmj0946s3c3kmkzlvlfrslfdlxet5v/goaljar`
  submitted at height 1805081; realm
  `gno.land/r/g123a7md9ktmj0946s3c3kmkzlvlfrslfdlxet5v/goaljar` at
  height 1805085. GPAS approval lagged chain-wide (checker degraded
  Dec 12–13); both packages reported `"status":"live"` via
  `vm/qpkgmeta_json` on 2026-12-14.
- Live page: https://onyx.testnets.gno.land/r/g123a7md9ktmj0946s3c3kmkzlvlfrslfdlxet5v/goaljar
- Demo jars seeded 2026-12-14 (heights 1852232–1852245):
  1. Rainy day fund — 5 / 10 GNOT, open (50%)
  2. Community laptop for the tavern — 5 / 5 GNOT, funded (100%)
  3. Hackathon snacks — 0.5 / 2 GNOT, open (25%)
  Verified on-chain via `vm/qrender` after seeding.
