# ZoneChain

A decentralized municipal zoning protocol built on the Stacks blockchain. ZoneChain enables local governments and planning councils to propose land-use changes, facilitate structured public comment periods, and conduct fully transparent on-chain votes, producing tamper-proof records of every civic decision.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Project Structure](#project-structure)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
  - [Council Management](#council-management)
  - [Proposal Lifecycle](#proposal-lifecycle)
  - [Public Comments](#public-comments)
  - [Council Voting](#council-voting)
  - [Read-Only Functions](#read-only-functions)
- [Error Codes](#error-codes)
- [Proposal Status Reference](#proposal-status-reference)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

- **On-chain zoning proposals** -- Council members and the contract owner may submit proposals that include a parcel identifier, zone type classification, and a detailed description. Each proposal is assigned a unique auto-incremented ID and stored permanently on-chain.

- **Structured public comment periods** -- Every proposal opens with a configurable comment period measured in Stacks blocks. Any principal (wallet or contract) can submit a comment of up to 1,024 UTF-8 characters during this window. Comments are immutably recorded and retrievable by comment ID or via the proposal's comment index.

- **Sequential phase enforcement** -- The contract enforces a strict two-phase lifecycle: comment period followed by voting period. Advancing a proposal from one phase to the next requires explicit owner action and can only occur after the current phase's block window has elapsed.

- **Transparent council voting** -- Only registered, active council members may cast binding votes. Each council member is limited to a single vote per proposal. Vote tallies (for and against) are stored directly on the proposal record and are publicly readable at any time.

- **Automatic finalization** -- When the voting period ends, the owner finalizes the proposal. The contract compares the for and against tallies and marks the proposal as either approved or rejected, producing a permanent on-chain outcome.

- **Proposal cancellation** -- The contract owner or the original proposer may cancel a proposal while it is still in the comment period. Cancelled proposals are marked finalized to prevent further modification.

- **Council membership management** -- The contract owner manages a registry of council members. Members can be added or deactivated at any time. Deactivation does not erase historical vote records.

- **Up to 200 comments per proposal** -- A per-proposal comment index tracks up to 200 comment IDs, providing a compact on-chain reference list without requiring off-chain indexers for basic retrieval.

---

## Technical Specifications

| Property              | Value                                      |
|-----------------------|--------------------------------------------|
| Blockchain            | Stacks                                     |
| Smart Contract Language | Clarity 3                                |
| Epoch                 | Latest                                     |
| Contract Name         | ZoneChain                                  |
| Contract File         | `ZoneChain_contract/contracts/ZoneChain.clar` |
| Testing Framework     | Vitest with Clarinet SDK                   |
| Clarinet SDK Version  | ^3.6.0                                     |
| Stacks Transactions   | ^7.2.0                                     |
| Check Checker         | Enabled (non-strict)                       |

**Block-based timing:** All time windows (comment periods and voting periods) are denominated in Stacks blocks rather than wall-clock time. At current Stacks block rates, one block is approximately 10 minutes. Plan durations accordingly when submitting proposals.

**Data limits:**
- Parcel ID: up to 64 ASCII characters
- Zone type: up to 32 ASCII characters
- Description: up to 512 UTF-8 characters
- Comment content: up to 1,024 UTF-8 characters
- Comments per proposal: maximum 200

---

## Project Structure

```
ZoneChain/
├── README.md
├── .gitignore
└── ZoneChain_contract/
    ├── Clarinet.toml              # Clarinet project configuration
    ├── package.json               # Node.js test dependencies
    ├── tsconfig.json              # TypeScript configuration
    ├── vitest.config.js           # Vitest test runner configuration
    ├── contracts/
    │   └── ZoneChain.clar         # Main smart contract
    ├── settings/
    │   ├── Devnet.toml            # Local development network configuration
    │   ├── Testnet.toml           # Stacks testnet configuration
    │   └── Mainnet.toml           # Stacks mainnet configuration
    └── tests/
        └── ZoneChain.test.ts      # Test suite (Vitest + Clarinet SDK)
```

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or later
- [Clarinet](https://github.com/hirosystems/clarinet) v2 or later
- [Git](https://git-scm.com/)

### Install Clarinet

```bash
# macOS (Homebrew)
brew install clarinet

# Or via npm
npm install -g @hirosystems/clarinet-sdk
```

### Clone and Set Up the Project

```bash
git clone <repository-url>
cd ZoneChain/ZoneChain_contract
npm install
```

### Verify the Contract

```bash
clarinet check
```

This command runs syntax checking and the check-checker analysis pass against the contract.

### Run Tests

```bash
# Run tests once
npm test

# Run tests with coverage and cost reporting
npm run test:report

# Watch mode (re-runs on file changes)
npm run test:watch
```

---

## Usage Examples

The following examples use the Clarinet console. Launch it with:

```bash
clarinet console
```

### Adding a Council Member

Only the contract deployer (contract owner) can add members.

```clarity
(contract-call? .ZoneChain add-council-member 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
```

### Submitting a Zoning Proposal

The caller must be the contract owner or an active council member. The `comment-duration` and `vote-duration` parameters are specified in Stacks blocks.

```clarity
;; Propose rezoning parcel APN-2024-0042 from Residential-1 to Mixed-Use-2
;; Comment period: 1440 blocks (~10 days), Voting period: 720 blocks (~5 days)
(contract-call? .ZoneChain submit-proposal
  "APN-2024-0042"
  "Mixed-Use-2"
  u"Rezone the vacant lot at 400 Main Street from single-family residential to mixed-use to allow ground-floor retail with residential units above."
  u1440
  u720
)
```

Returns `(ok <proposal-id>)` on success.

### Submitting a Public Comment

Any principal may comment during the active comment period.

```clarity
(contract-call? .ZoneChain submit-comment
  u1
  u"I support this rezoning. The added retail will improve walkability for our neighborhood and reduce car trips to the shopping district on the west side."
)
```

Returns `(ok <comment-id>)` on success.

### Advancing to the Voting Period

After the comment period ends, the contract owner calls `open-voting` to advance the proposal.

```clarity
(contract-call? .ZoneChain open-voting u1)
```

### Casting a Vote

Active council members vote during the open voting period. Pass `true` to vote in favor, `false` to vote against.

```clarity
;; Vote in favor of proposal 1
(contract-call? .ZoneChain cast-vote u1 true)

;; Vote against proposal 1
(contract-call? .ZoneChain cast-vote u1 false)
```

### Finalizing a Proposal

After the voting period ends, the contract owner finalizes the outcome.

```clarity
(contract-call? .ZoneChain finalize-proposal u1)
```

Returns `(ok u3)` if approved, `(ok u4)` if rejected.

### Reading Proposal Details

```clarity
;; Get full proposal record
(contract-call? .ZoneChain get-proposal u1)

;; Get current vote tally
(contract-call? .ZoneChain get-vote-tally u1)

;; Check if comment period is active
(contract-call? .ZoneChain is-comment-period-active u1)

;; Get all comment IDs for a proposal
(contract-call? .ZoneChain get-proposal-comment-ids u1)

;; Read a specific comment
(contract-call? .ZoneChain get-comment u1)

;; Check if a council member has voted
(contract-call? .ZoneChain has-voted u1 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
```

---

## Contract Functions Documentation

### Council Management

#### `add-council-member`

```clarity
(define-public (add-council-member (member principal)) (response bool uint))
```

Registers a principal as an active council member. Records the current Stacks block height as the registration timestamp.

**Access:** Contract owner only
**Errors:** `ERR-NOT-OWNER` (u100), `ERR-ALREADY-MEMBER` (u107)

---

#### `remove-council-member`

```clarity
(define-public (remove-council-member (member principal)) (response bool uint))
```

Deactivates a council member. The member record is preserved with `active: false`; historical votes are unaffected.

**Access:** Contract owner only
**Errors:** `ERR-NOT-OWNER` (u100), `ERR-MEMBER-NOT-FOUND` (u108)

---

### Proposal Lifecycle

#### `submit-proposal`

```clarity
(define-public (submit-proposal
    (parcel-id        (string-ascii 64))
    (zone-type        (string-ascii 32))
    (description      (string-utf8 512))
    (comment-duration uint)
    (vote-duration    uint)
  ) (response uint uint))
```

Creates a new zoning proposal. The comment period begins at the current block height. The voting period begins immediately after the comment period ends (comment-end-block + 1).

**Timing:**
- Comment start: `stacks-block-height`
- Comment end: `stacks-block-height + comment-duration`
- Vote start: `stacks-block-height + comment-duration + 1`
- Vote end: `stacks-block-height + comment-duration + vote-duration + 1`

**Returns:** `(ok <new-proposal-id>)`

**Access:** Contract owner or active council members
**Errors:** `ERR-NOT-COUNCIL-MEMBER` (u101), `ERR-EMPTY-STRING` (u113), `ERR-INVALID-PERIOD` (u110)

---

#### `open-voting`

```clarity
(define-public (open-voting (proposal-id uint)) (response bool uint))
```

Advances a proposal from the comment period to the voting period. Requires that the comment period block window has fully elapsed.

**Access:** Contract owner only
**Errors:** `ERR-NOT-OWNER` (u100), `ERR-PROPOSAL-NOT-FOUND` (u102), `ERR-PROPOSAL-INACTIVE` (u103), `ERR-PROPOSAL-FINALIZED` (u111), `ERR-STILL-IN-PERIOD` (u112)

---

#### `cancel-proposal`

```clarity
(define-public (cancel-proposal (proposal-id uint)) (response bool uint))
```

Cancels a proposal and marks it as finalized. Can only be called while the proposal is in the comment period.

**Access:** Contract owner or the original proposer
**Errors:** `ERR-NOT-OWNER` (u100), `ERR-PROPOSAL-NOT-FOUND` (u102), `ERR-PROPOSAL-FINALIZED` (u111), `ERR-PROPOSAL-INACTIVE` (u103)

---

#### `finalize-proposal`

```clarity
(define-public (finalize-proposal (proposal-id uint)) (response uint uint))
```

Tallies the votes after the voting period has ended and sets the proposal status to approved (u3) or rejected (u4) based on a simple majority (votes-for strictly greater than votes-against). Ties result in rejection.

**Returns:** `(ok u3)` for approved, `(ok u4)` for rejected

**Access:** Contract owner only
**Errors:** `ERR-NOT-OWNER` (u100), `ERR-PROPOSAL-NOT-FOUND` (u102), `ERR-PROPOSAL-INACTIVE` (u103), `ERR-PROPOSAL-FINALIZED` (u111), `ERR-STILL-IN-PERIOD` (u112)

---

### Public Comments

#### `submit-comment`

```clarity
(define-public (submit-comment
    (proposal-id uint)
    (content     (string-utf8 1024))
  ) (response uint uint))
```

Records a public comment against a proposal. The caller may be any principal. The comment is stored with the caller's principal, content, and the current block height as a timestamp.

**Returns:** `(ok <new-comment-id>)`

**Access:** Any principal (permissionless)
**Errors:** `ERR-PROPOSAL-NOT-FOUND` (u102), `ERR-EMPTY-STRING` (u113), `ERR-COMMENT-PERIOD-CLOSED` (u104)

**Note:** Appending the comment ID to the proposal's index will panic if the 200-comment limit has been reached for that proposal.

---

### Council Voting

#### `cast-vote`

```clarity
(define-public (cast-vote (proposal-id uint) (vote-for bool)) (response bool uint))
```

Casts a binding vote on a proposal. Pass `true` to vote in favor or `false` to vote against. Each council member may vote at most once per proposal.

**Access:** Active council members only, during the active voting period
**Errors:** `ERR-PROPOSAL-NOT-FOUND` (u102), `ERR-NOT-COUNCIL-MEMBER` (u101), `ERR-VOTE-PERIOD-CLOSED` (u105), `ERR-ALREADY-VOTED` (u106)

---

### Read-Only Functions

All read-only functions are free to call and do not require a transaction.

| Function | Parameters | Returns | Description |
|---|---|---|---|
| `get-proposal` | `proposal-id uint` | `(optional proposal)` | Full proposal record including status, vote counts, block windows, and finalization flag |
| `get-comment` | `comment-id uint` | `(optional comment)` | Comment record with content, commenter principal, and block timestamp |
| `get-proposal-comment-ids` | `proposal-id uint` | `(list 200 uint)` | Ordered list of comment IDs associated with a proposal |
| `get-proposal-count` | none | `uint` | Total number of proposals ever submitted |
| `get-comment-count` | none | `uint` | Total number of comments ever submitted |
| `get-council-member` | `addr principal` | `(optional member)` | Council member record with registration block and active status |
| `has-voted` | `proposal-id uint, member principal` | `bool` | Whether the given council member has voted on the given proposal |
| `is-comment-period-active` | `proposal-id uint` | `bool` | Whether the comment period is currently open |
| `is-vote-period-active` | `proposal-id uint` | `bool` | Whether the voting period is currently open |
| `get-vote-tally` | `proposal-id uint` | `(optional tally)` | Current `votes-for` and `votes-against` counts |

---

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | `ERR-NOT-OWNER` | Caller is not the contract owner |
| u101 | `ERR-NOT-COUNCIL-MEMBER` | Caller is not an active council member |
| u102 | `ERR-PROPOSAL-NOT-FOUND` | No proposal exists with the given ID |
| u103 | `ERR-PROPOSAL-INACTIVE` | Proposal is not in the expected status for the requested operation |
| u104 | `ERR-COMMENT-PERIOD-CLOSED` | Comment period has ended or has not begun |
| u105 | `ERR-VOTE-PERIOD-CLOSED` | Voting period has ended or has not begun |
| u106 | `ERR-ALREADY-VOTED` | This council member has already cast a vote on this proposal |
| u107 | `ERR-ALREADY-MEMBER` | The principal is already a registered council member |
| u108 | `ERR-MEMBER-NOT-FOUND` | No active council member found at the given principal |
| u109 | `ERR-COMMENT-NOT-FOUND` | Reserved for future use |
| u110 | `ERR-INVALID-PERIOD` | A duration parameter of zero was provided |
| u111 | `ERR-PROPOSAL-FINALIZED` | Proposal has already been finalized (approved, rejected, or cancelled) |
| u112 | `ERR-STILL-IN-PERIOD` | The current phase block window has not yet elapsed |
| u113 | `ERR-EMPTY-STRING` | A required string parameter was empty |

---

## Proposal Status Reference

| Status Code | Constant | Meaning |
|-------------|----------|---------|
| u1 | `STATUS-COMMENT-PERIOD` | Proposal is open for public comment |
| u2 | `STATUS-VOTING-PERIOD` | Proposal is open for council voting |
| u3 | `STATUS-APPROVED` | Proposal passed with a majority of votes in favor |
| u4 | `STATUS-REJECTED` | Proposal failed (more against votes, or a tie) |
| u5 | `STATUS-CANCELLED` | Proposal was cancelled before voting began |

**Lifecycle flow:**

```
submit-proposal
      |
      v
[STATUS-COMMENT-PERIOD]  <-- public comments accepted here
      |
      | cancel-proposal (owner or proposer) --> [STATUS-CANCELLED]
      |
      | open-voting (owner, after comment period ends)
      v
[STATUS-VOTING-PERIOD]   <-- council votes accepted here
      |
      | finalize-proposal (owner, after voting period ends)
      v
[STATUS-APPROVED] or [STATUS-REJECTED]
```

---

## Deployment Guide

### Local Development (Devnet)

1. Start a local Clarinet devnet:

   ```bash
   cd ZoneChain_contract
   clarinet devnet start
   ```

   This launches local Bitcoin and Stacks nodes, a Stacks API, and the Stacks Explorer in Docker.

2. Deploy and interact via the Clarinet console:

   ```bash
   clarinet console
   ```

   The deployer account is pre-funded with STX for testing. See `settings/Devnet.toml` for account mnemonics and addresses.

### Testnet Deployment

1. Ensure your deployer wallet is funded with testnet STX. Obtain test STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

2. Deploy using the Clarinet CLI:

   ```bash
   clarinet deployments apply --testnet
   ```

   Or use the Hiro Platform or the `@stacks/transactions` library for programmatic deployment.

3. Verify the deployed contract on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet Deployment

1. Fund your deployer wallet with sufficient STX to cover the contract deployment fee.

2. Review all constants, especially `CONTRACT-OWNER`, which is bound at deployment time to the `tx-sender` of the deployment transaction. There is no mechanism to change the owner after deployment.

3. Deploy:

   ```bash
   clarinet deployments apply --mainnet
   ```

4. Verify the deployed contract on the [Stacks Mainnet Explorer](https://explorer.hiro.so/).

5. After deployment, add initial council members using `add-council-member` before submitting any proposals.

---

## Security Notes

### Owner Concentration

The `CONTRACT-OWNER` constant is set to `tx-sender` at contract initialization time and is immutable. The owner account holds exclusive control over council membership, proposal phase advancement, and finalization. Compromise of the owner private key gives full administrative control over the protocol. Protect this key with appropriate multi-sig or hardware security measures.

### No On-Chain Weight or Quorum Requirements

The voting mechanism is a simple count: proposals pass if `votes-for > votes-against`. There is no minimum quorum requirement and no vote weighting. A proposal with a single favorable vote and zero opposing votes will be approved. Governance rules requiring minimum participation must be enforced off-chain or via a future contract upgrade.

### Comment Index Overflow

The `append-comment-id` function calls `unwrap-panic` on the `as-max-len?` result. If a proposal accumulates exactly 200 comments, any further `submit-comment` call on that proposal will cause a runtime panic and the transaction will abort. This is a hard cap; monitor comment counts on active proposals.

### Clarinet Check-Checker

The project is configured with check-checker in non-strict mode (`strict = false`). The `trusted_sender`, `trusted_caller`, and `callee_filter` options are all disabled. Review the check-checker output (`clarinet check`) before mainnet deployment and consider enabling stricter settings.

### No STX or Token Transfers

ZoneChain does not handle any STX or fungible token transfers. All contract interactions are administrative (data writes and reads only), which eliminates reentrancy and asset-draining attack surfaces.

### Immutable History

Clarity does not allow deletion of map entries with a simple delete; all proposal, comment, and vote records written to the chain are permanent and publicly readable. Do not include sensitive personal information in descriptions or comments.

### Block-Height Timing

Phase windows are determined by Stacks block height comparisons. Block times on Stacks mainnet average approximately 10 minutes but can vary. For time-sensitive governance decisions, set generous block durations to avoid race conditions around period boundaries.
