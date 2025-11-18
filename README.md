# DadJoke Protocol

DadJoke is the blockchain-native extension of [dadjoke.io](https://dadjoke.io), carrying the melting popsicle brand into a compliant ICO, an NFT storytelling layer, and **The Stage** where comedians can host token-gated forums or live shows.

## Contracts

| Contract | Purpose |
| --- | --- |
| `DadJoke.sol` | ERC-20 compatible `$DADS` governance & utility token. |
| `ICO.sol` + `ICO_Phases.sol` | Time-gated ICO with compliance controls per phase. |
| `DadJokeNFT.sol` | ERC-721 collection that mints ice-cream popsicle reveals & custom dad joke collectibles. |
| `DadJokeStage.sol` | Venue manager for "The Stage" that anchors forums/live shows, auctions, and punchline licensing. |

### ICO and compliance

`ICO.sol` now mirrors real-world raise requirements:

* **Phase-specific rules** – Seed, Private, and Public phases each ship with their own price, allocation, wallet limit, and KYC requirement. Builders can override them through `configurePhase` if new jurisdictions demand additional guardrails.
* **KYC gating** – `approveKYC` lets you whitelist addresses for phases that mandate identity checks.
* **Per-wallet accounting** – `contributions` keeps cumulative totals to guarantee per-stage caps are never crossed.
* **Audit-friendly telemetry** – `phaseComplianceView` exposes the live phase, its configuration, and per-user contributions for off-chain dashboards/tests.
* **Inventory controls** – `depositSaleInventory`, `reclaimUnsoldTokens`, and ETH withdrawals are locked until after `endICO`, supporting transparent treasury management.

### DadJoke NFTs – melting popsicle reveal

`DadJokeNFT.sol` issues ERC-721 tokens with curated palettes (`MangoSunset`, `MintCondition`, `BlueberryBlast`, `GrapeGiggle`) so the first series looks like an ice-cream popsicle slowly melting into different colors. Stage operators (or other approved minters) can also call `mintCustomJoke` for bespoke metadata drops, and punchlines can be updated post-mint to reflect new material.

### The Stage – forums, live shows, and punchline sales

`DadJokeStage.sol` orchestrates the community experience:

* **Stage creation** – Any comedian calls `createStage` to spin up a forum/live show profile that mirrors their dadjoke.io space.
* **Drops & live reveals** – Use `mintPopsicleShowcase` for the popsicle reveal series or `mintCustomShowcase` for bespoke sets. Assets are held in escrow by the contract so they can be auctioned or licensed safely.
* **Auctions in `$DADS`** – `startAuction` + `bid` + `settleAuction` let stages auction full NFTs or just the punchline rights (set `punchlineOnly = true`). Fees are configurable via `setPlatformFee` and routed to a treasury wallet.
* **Punchline storefront** – `listPunchline` and `buyPunchline` enable fixed-price licensing of the punchline alone – highlighted as “the best part” on The Stage UI. Ownership updates via `punchlineCollectors[tokenId]`.
* **Ice cream focus** – Popsicle drops mint through `mintPopsicleReveal` ensuring every comedy season begins with a melting treat reveal, ready for auction on The Stage.

To wire things up from a deployment script:

1. Deploy `DadJoke` with the total supply destined for the ICO and community treasury.
2. Deploy `DadJokeNFT` (set the base URI to point to your dadjoke.io CDN path that renders the popsicle animation frames).
3. Deploy `DadJokeStage` with the `$DADS` token address, NFT address, and treasury wallet, then call `setMinter(stageAddress, true)` on the NFT contract so The Stage can mint on behalf of performers.
4. Transfer the sale inventory to `ICO.sol`, configure any regional rules, and start onboarding fans.

## Local development

```bash
npm install
npx hardhat compile
```

> **Note:** The Hardhat compiler download may fail in restricted environments; re-run the compile once network access is available.
