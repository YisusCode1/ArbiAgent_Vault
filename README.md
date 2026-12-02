🌐 **English** | [Español](README.es.md)

# ArbiAgent — AI-Powered DeFi Vaults on Arbitrum

> Three independent ERC-4626 vaults on Arbitrum (Conservative, Moderate,
> Aggressive) combining real DeFi yield (Aave V3) with AI-driven
> rebalancing decisions verified on-chain via cryptographic signatures
> (EIP-712), now integrated with **Vault Stellar Bridge** for native
> cross-chain USDC onboarding from Stellar via **Circle CCTP V2**.

Originally built for the **EthLima Hackathon 2026** (category **AI - Blockchain**) and expanded with a **Stellar Instaward** grant to connect idle LatAm USDC liquidity on Stellar directly into Arbitrum DeFi.

---

## Live Demo

- **Frontend**: https://arbi-agent-vault.vercel.app
- **Backend / API**: https://arbiagent-vault-ziq4.onrender.com
- **Soroban Bridge Repo**: https://github.com/YisusCode1/stellar-yield-bridge

⚠️ The backend runs on a free tier that "sleeps" after a period of
inactivity — the first request after being idle can take up to 50
seconds to respond while the service wakes up.

---

## The Problem

Manually managing DeFi yield means constantly monitoring rates,
moving funds between protocols, and reacting to market changes —
impractical for most users. Additionally, millions of retail and LatAm
users hold idle native USDC on payment networks like Stellar, facing
high friction (multiple wallets, wrapped-token bridge risks, and ETH
gas requirements) to access mature DeFi yield on Arbitrum.

## Target Audience

Users who hold idle stablecoins (on Arbitrum or Stellar) and want them
to generate yield without becoming active DeFi managers checking rates
and protocols every day — they want a "deposit and trust" experience,
with the ability to verify at any time, on-chain, that the system is
acting exactly as it claims to.

## The Solution

A set of non-custodial vaults, one per risk profile, paired with a native
cross-chain onboarding funnel:

1. The user picks a risk mode and deposits native USDC into that mode's
   vault (directly on Arbitrum, or bridged natively 1:1 from Stellar via
   **Circle CCTP V2**) to receive ERC-4626 shares.
2. An **AI agent** analyzes market data and decides how to allocate
   that vault's capital, within the limits of its risk mode.
3. That decision is **cryptographically signed** off-chain (EIP-712) and
   only executed on-chain if the signature is valid — the contract never
   blindly trusts who calls the function, only who signed it.
4. Funds are deployed into **Aave V3** (Arbitrum) to generate real
   yield.
5. The user can withdraw at any time; the vault automatically
   recovers liquidity if funds are currently deployed.

---

## Risk Modes and Vaults

Each risk mode is its own smart contract, with its own pool of funds,
its own shares, its own rebalance cooldown and its own exposure limits.
Funds are **not shared between modes**: depositing in Moderate does not
put any money in Conservative or Aggressive.

| Mode | Rebalance cooldown | Contract (Arbitrum Sepolia) |
|---|---|---|
| Conservative | 24 hours | [`0xc4e031259cA7d2390408F10608fAE03982a47F39`](https://sepolia.arbiscan.io/address/0xc4e031259cA7d2390408F10608fAE03982a47F39) |
| Moderate | 8 hours | [`0x6Ab1F75e863730de07b68fF87B67717d36cA0Df8`](https://sepolia.arbiscan.io/address/0x6Ab1F75e863730de07b68fF87B67717d36cA0Df8) |
| Aggressive | 2 hours | [`0x1D48956912c301C0Da67A10F3bC47BB2c8dEad0d`](https://sepolia.arbiscan.io/address/0x1D48956912c301C0Da67A10F3bC47BB2c8dEad0d) |

Moving a position from one mode to another means withdrawing from one
vault and depositing into the other (two separate transactions, plus
the USDC approval). Nothing blocks the user from holding positions in
several modes at once.

Within a vault, the AI rebalances the **whole vault**, not each user
individually. A rebalance only moves funds between "idle USDC" and
"supplied to Aave" inside the contract: it never touches anyone's
shares, and a withdrawal only burns the shares of the wallet that
requests it.

---

## Cross-Chain Liquidity Onboarding (Vault Stellar Bridge)

To bring new stablecoin liquidity into Arbitrum DeFi without wrapped
tokens or vulnerable liquidity pools, ArbiAgent integrates
[**Vault Stellar Bridge**](https://github.com/YisusCode1/stellar-yield-bridge)
powered by **Circle CCTP V2** (Burn-and-Mint):

1. **Burn on Stellar (Soroban):** The user approves native USDC and
   calls `deposit_for_burn` on our Soroban gateway contract, which
   invokes Circle's `TokenMessengerMinter` on Stellar Testnet.
2. **Attestation (Circle Iris API V2):** The frontend polls Circle's
   Iris V2 API to retrieve the cryptographic burn attestation.
3. **Native Mint on Arbitrum:** `MessageTransmitterV2`
   (`0xE737e5cEBEEBa77EFE34D4aa090756590b1CE275`) mints exact 1:1 native
   USDC on Arbitrum Sepolia (~13 seconds end-to-end settlement).
4. **Vault Deposit:** The freshly minted USDC is deposited into the
   selected ArbiAgent ERC-4626 vault to start accruing Aave V3 yield.

---

## Architecture

```text
┌─────────────────────┐   Circle CCTP V2 (Burn → Iris V2 → Mint ~13s)
│  Stellar Testnet    │ ──────────────────────────────────────────────┐
│  (Soroban Gateway)  │                                               ▼
└─────────────────────┘                                    ┌──────────────────────┐
                                                           │  Vault of the chosen │
┌─────────────┐      EIP-712 signature                     │  mode (ERC-4626)     │
│  AI Agent   │ ──────────────────────────────────────────▶│  (Arbitrum Sepolia)  │
│  (Python)   │      (domain = that vault)                 └──────────┬───────────┘
└─────────────┘                                                       │ supply/withdraw
      ▲                                                               ▼
      │ market data (of that vault)                        ┌──────────────────┐
┌─────────────┐                                            │   Aave V3 Pool   │
│  API/Server │                                            │   (Arbitrum)     │
│  (FastAPI)  │                                            └──────────────────┘
└─────────────┘
      ▲
      │ REST (protected by internal API key)
┌─────────────┐
│  Frontend   │  one global risk mode → one vault (+ MetaMask Stellar Snap)
│  (React)    │
└─────────────┘
```

Detailed diagram (Mermaid, interactive on GitHub): [`docs/ARQUITECTURA.md`](docs/ARQUITECTURA.md)

**Why signatures instead of just a permissioned role:** anyone can
submit the execution transaction, but the contract only processes it
if the signature matches the AI agent's private key — this allows
cryptographic, on-chain verification that the signal truly came from
the AI and was not forged or altered.

**One signature per vault:** the EIP-712 domain includes the address of
the target vault (`verifyingContract`), so a signal signed for one mode
cannot be replayed on another. The same AI agent address is authorized
(`aiAgent`) in all three contracts. The backend decides which vault to
sign for from the requested mode, and rejects any `vault_address` that
does not match that mode.

---

## Repository Structure

```text
ArbiAgent/
├── client/            # Frontend (React + Vite + TypeScript + CCTP V2 & Stellar Snap)
├── contracts/         # Smart contracts (Foundry)
│   ├── src/           # ArbiAgentVault.sol (Moderate),
│   │                  # ArbiAgentConservativeVault.sol,
│   │                  # ArbiAgentAggressiveVault.sol
│   ├── script/        # One deploy script per vault
│   └── test/          # Foundry tests (per vault + mode isolation)
├── server/            # Backend / AI agent (Python)
├── docs/              # Cross-team integration documentation
│   ├── ARQUITECTURA.md
│   ├── INTEGRACION_IA.md
│   ├── INTEGRACION_FRONTEND.md
│   └── SLITHER_REPORT.txt
└── compose.yml        # Docker service orchestration
```

---

## Tech Stack

| Layer | Technology |
|---|---|
| Smart Contracts (EVM) | Solidity ^0.8.20, Foundry, OpenZeppelin (ERC-4626, EIP-712) |
| Cross-Chain Bridge | Circle CCTP V2 (Iris API V2, `MessageTransmitterV2`), Soroban (Stellar) |
| Networks | Arbitrum Sepolia & Stellar Testnet (Pre-mainnet) |
| DeFi Protocol Integrated | Aave V3 |
| Backend / AI Agent | Python, FastAPI, Gemini |
| Frontend | React, TypeScript, Vite |
| Wallets | Wagmi, RainbowKit, MetaMask Stellar Snap |
| Infrastructure | Docker Compose, Vercel (frontend), Render (backend) |

---

## How to Run the Project

### Smart Contracts

```bash
cd contracts
forge install       # installs dependencies (OpenZeppelin, forge-std)
forge build
forge test -vv
```

### Backend / Server

```bash
cd server
pip install -r requirements.txt
uvicorn app.main:app --reload
```

Required variables in `server/.env` (see `server/.env.example`):

| Variable | Purpose |
|---|---|
| `AI_AGENT_ADDRESS` / `AI_AGENT_PRIVATE_KEY` | Agent that signs the signals (must be the `aiAgent` of all three vaults) |
| `VAULT_CONTRACT_ADDRESS` | Moderate vault |
| `VAULT_ADDRESS_CONSERVADOR` | Conservative vault |
| `VAULT_ADDRESS_AGRESIVO` | Aggressive vault |
| `INTERNAL_API_KEY` | Key expected in the `X-API-Key` header of `/api/v1/rebalance` |
| `GEMINI_API_KEYS` | Gemini key pool (comma-separated) |

If the vault of the requested mode is not configured, `/api/v1/rebalance`
answers `503`; if the request carries a `vault_address` that does not
match the mode, it answers `400`. All other endpoints are open
(read-only).

### Frontend

```bash
cd client
npm install
npm run dev
```

### Everything together with Docker

```bash
docker compose up
```

---

## Deployed Contracts

| Component / Mode | Network | Address |
|---|---|---|
| Moderate Vault | Arbitrum Sepolia | [`0x6Ab1F75e863730de07b68fF87B67717d36cA0Df8`](https://sepolia.arbiscan.io/address/0x6Ab1F75e863730de07b68fF87B67717d36cA0Df8) |
| Conservative Vault | Arbitrum Sepolia | [`0xc4e031259cA7d2390408F10608fAE03982a47F39`](https://sepolia.arbiscan.io/address/0xc4e031259cA7d2390408F10608fAE03982a47F39) |
| Aggressive Vault | Arbitrum Sepolia | [`0x1D48956912c301C0Da67A10F3bC47BB2c8dEad0d`](https://sepolia.arbiscan.io/address/0x1D48956912c301C0Da67A10F3bC47BB2c8dEad0d) |
| Circle `MessageTransmitterV2` | Arbitrum Sepolia | [`0xE737e5cEBEEBa77EFE34D4aa090756590b1CE275`](https://sepolia.arbiscan.io/address/0xE737e5cEBEEBa77EFE34D4aa090756590b1CE275) |
| Native USDC | Arbitrum Sepolia | [`0x75faf114eafb1BDbe2F0316DF893fd58CE46AA4d`](https://sepolia.arbiscan.io/token/0x75faf114eafb1BDbe2F0316DF893fd58CE46AA4d) |

Moderate deployment tx: [`0x70fa62c8...df833802`](https://sepolia.arbiscan.io/tx/0x70fa62c8ca687b0c181447f0e807e0aa7e22a66e59e6268323eab5a0df833802)

The Moderate vault is the version deployed for the hackathon submission,
including the on-chain rebalance cooldown and the fixes identified by
static analysis (see [Security & Testing](#security--testing) below).
The Conservative and Aggressive vaults were deployed afterwards with the
same logic and their own cooldown and exposure parameters.

---

## Security & Testing

- **Unit tests with Foundry** (`forge test -vv`) for each of the three
  vaults, covering deposits, AI signal execution, signature validation,
  nonce replay protection, admin access control, performance fee
  collection, just-in-time liquidity recovery on withdrawal, and the
  rebalance cooldown (tested explicitly: blocks immediately after
  execution, still blocks one second before the cooldown ends, and
  succeeds exactly when it elapses). A dedicated suite
  (`ArbiAgentModeIsolation.t.sol`) checks that the vaults are isolated
  from each other.
- **Static analysis with [Slither](https://github.com/crytic/slither)**
  was run against the Moderate contract; findings that applied to our
  own code (unused return values, local variable shadowing, a missing
  event on a setter) were fixed. Remaining findings are either
  informational (timestamp usage in `require` checks, which is the
  expected pattern for deadlines/cooldowns) or belong to OpenZeppelin's
  audited library code. Full report: [`docs/SLITHER_REPORT.txt`](docs/SLITHER_REPORT.txt)
- **Aave V3 integration addresses were verified against the official
  [`aave-address-book`](https://github.com/aave-dao/aave-address-book)**
  registry for Arbitrum Sepolia before deployment (Pool, USDC
  underlying asset, and aToken).
- The `/api/v1/rebalance` backend endpoint requires an internal API
  key (fail-closed: the endpoint is unusable if the key isn't
  configured), to reduce abuse/spam of the AI signing pipeline. This
  is a lightweight protection appropriate for the testnet/hackathon
  scope, not a substitute for a production-grade auth system.
- The backend never signs for an arbitrary contract address: the vault
  is derived from the requested mode on the server side.

---

## On-Chain Evidence (End-to-End Proofs)

### 1. Arbitrum Vault Flow (Deposit → AI Rebalance → JIT Withdrawal)

Executed with real transactions on Arbitrum Sepolia against the Moderate
vault ([`0x6Ab1F75e...A0Df8`](https://sepolia.arbiscan.io/address/0x6Ab1F75e863730de07b68fF87B67717d36cA0Df8)),
triggered from the live frontend:

| Step | What it proves | Transaction |
|---|---|---|
| 1. Deposit (12 USDC) | The user deposits USDC and receives vault shares (ERC-4626) | [`0x7b9edfc1...bef6481`](https://sepolia.arbiscan.io/tx/0x7b9edfc1486833e769da82009b2a589b6ab6a8cea624ac2e90fbe24dfbef6481) |
| 2. AI signal executed | The AI agent's EIP-712 signature is verified on-chain and the vault supplies 4.8 USDC to Aave V3 (`SignalExecuted`: supply 4,800,000, withdraw 0) | [`0x9849ff5f...a962dbb1`](https://sepolia.arbiscan.io/tx/0x9849ff5f2b33ff02926339a4185c0983e12705777393edfd071a07b2a962dbb1) |
| 3. Withdrawal with just-in-time liquidity | 30 USDC withdrawn while only ~27.2 USDC were liquid: the vault recovered the missing ~2.8 USDC from Aave (aToken burned) inside the same transaction | [`0x6de83200...742d9a8`](https://sepolia.arbiscan.io/tx/0x6de832002ebad1376f9274dfcfef2bc297bf293a93303eb394bea22ab742d9a8) |

After step 2 the vault enters its 8-hour rebalance cooldown: a second
signal submitted right away is rejected on-chain with `Cooldown activo`,
which is the intended behavior.

### 2. Cross-Chain Bridge Flow (Stellar Testnet → Arbitrum Sepolia, ~13s)

Executed end-to-end using Circle CCTP V2 (native 1:1 burn-and-mint)
directly from the ArbiAgent frontend:

| Step | What it proves | Transaction |
|---|---|---|
| 1. Native USDC Burn (1.00 USDC) | Soroban gateway contract executes `deposit_for_burn` via Circle `TokenMessengerMinter` on Stellar Testnet (05:49:12 UTC) | [`3425dc8a...45727d`](https://stellar.expert/explorer/testnet/tx/3425dc8afe7651693eca1841221d98cdf7253830a1576ee00aa5ead3d045727d) |
| 2. Native USDC Mint (1.00 USDC) | Circle `MessageTransmitterV2` mints 1.00 native USDC on Arbitrum Sepolia 13 seconds later (05:49:25 UTC), credited into the Moderate Vault | [`0x91d0f33e...c6e36f`](https://sepolia.arbiscan.io/tx/0x91d0f33e372fb3e363d1f467cfd243c212599140f82fe643eab0772378c6e36f) |

---

## Relevant Design Decisions

- **ERC-4626**: industry standard for tokenized vaults, compatible
  with any tooling/library that already knows how to read it.
- **Single protocol (Aave V3)**: a deliberate decision for the initial
  phase — a real, solid integration with one protocol beats a shallow
  simulation of several. The AI agent is designed to evaluate multiple
  yield sources in the future, not coupled to a single protocol.
- **One independent vault per risk mode**: Conservative (24 h
  cooldown), Moderate (8 h) and Aggressive (2 h) are three separate
  contracts, each with its own isolated pool of funds, shares,
  cooldown and exposure limits, rather than a single shared vault with
  a selectable mode.
- **Mode is a choice of vault, not a setting on your money**: choosing
  a mode in the interface changes which vault the Vault, AI Strategy
  and Activity tabs read from and send transactions to. It does not
  reconfigure an existing position.
- **Just-in-time liquidity**: the vault automatically recovers funds
  from Aave at withdrawal time, so the user never sees a transaction
  fail just because capital was "at work."
- **Performance fee**: 10% on generated profits (adjustable by the
  owner, capped at 20%), paid in the vault's own shares to the
  project treasury. `profit_generated` is currently hardcoded to `0` in
  the backend pending a verified on-chain profit calculation, so this
  code path is not active yet in this deployment.
- **EIP-712 verification**: every rebalance signal is signed off-chain
  and verified on-chain, preventing the contract from relying solely
  on `msg.sender`-based access control.
- **On-chain rebalance cooldown**: a fixed cooldown between
  `executeSignal()` calls (24 h / 8 h / 2 h depending on the vault) is
  enforced by the contract itself, shared by the whole vault.
- **Event queries in block ranges**: the public Arbitrum Sepolia RPC
  rejects `eth_getLogs` queries spanning more than 10M blocks, so the
  frontend reads deposit, withdrawal and rebalance events in chunks
  starting from each vault's deployment block.
- **Displayed performance (PnL)**: calculated as current value minus
  net principal (deposits minus withdrawals of the connected wallet in
  that vault).

---

## Roadmap

- [x] **Phase 1 (Completed — EthLima & Stellar Instaward):** Three isolated ERC-4626 vaults on Arbitrum Sepolia, Aave V3 yield integration, EIP-712 AI rebalancing, Slither static analysis, and real Circle CCTP V2 bridge from Stellar Testnet (~13s settlement).
- [ ] **Phase 2 (Gasless UX & Automation):** ZeroDev paymaster integration for sponsored gasless transactions (`approve` + `deposit` batching via Kernel / EIP-7702) and a 24/7 automated CCTP relayer.
- [ ] **Phase 3 (Two-Way Bridge & Mainnet):** Reverse Arbitrum → Stellar withdrawals, full smart contract security audits, and deployment on **Arbitrum One**.

---

## Team and Roles

| Role | Member |
|---|---|
| Smart Contracts / On-Chain Integration | Jesús Alfaro |
| AI Agent / Middleware | Dante Olivas |
| Frontend / UX / Wallets | Geraldin Nuñez / Dante Olivas |
| Product / Backend API | Jesús Alfaro |

---

## Note on Demo Mode

This project currently runs on **testnets (Arbitrum Sepolia & Stellar Testnet)**
with test funds (Mainnet TVL is currently `0`). No real assets are
handled. All operations shown in the interface are verifiable on-chain
via Arbiscan and Stellar Expert, but carry no real monetary value.