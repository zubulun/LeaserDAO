# LeaserDAO

LeaserDAO is a landlord-tenant coordination protocol built on the Stacks blockchain using the Clarity smart contract language. It brings lease agreements, security deposit escrow, multi-signature dispute resolution, and on-chain building policy governance to a trustless, transparent, and immutable on-chain environment.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Project Structure](#project-structure)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
  - [Arbiter Management](#arbiter-management)
  - [Lease Functions](#lease-functions)
  - [Dispute Resolution](#dispute-resolution)
  - [Building Policy Governance](#building-policy-governance)
  - [Read-Only Functions](#read-only-functions)
- [Error Codes Reference](#error-codes-reference)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

**On-Chain Lease Agreements**
Landlords create formal lease records on-chain, specifying the tenant, monthly rent (in micro-STX), security deposit, start block, and end block. Lease records are immutable once written and provide a transparent, tamper-proof audit trail.

**Security Deposit Escrow**
When a tenant activates a lease, the security deposit is transferred to the contract itself, which holds it in escrow. The deposit is released back to the tenant on normal lease termination, or disbursed according to arbiter decisions in a dispute.

**Rent Payment Tracking**
Each rent payment is recorded on-chain, tracking total STX paid and the block height of the last payment, giving both parties a verifiable payment history.

**Multi-Signature Dispute Resolution**
Either party to a lease may file a dispute. Disputes are resolved by a panel of contract-owner-approved arbiters using a multi-signature quorum mechanism. Once a configurable quorum of arbiter signatures is collected, the deposit is automatically settled to the appropriate party and the lease is closed.

**On-Chain Building Policy Governance**
Any registered stakeholder (landlord or tenant with an active or historical lease) can propose building policies. Stakeholders vote yes or no, and once a quorum of votes is cast, any stakeholder or the contract owner can finalize the proposal, recording its passed or failed outcome permanently on-chain.

**Role-Based Access Control**
The contract enforces strict role-based checks: only landlords can create or terminate leases, only tenants can activate leases and pay rent, only registered arbiters can sign dispute resolutions, and only stakeholders can propose and vote on policies.

**Automatic Stakeholder Registration**
Both parties are automatically registered as stakeholders the moment a lease is created, granting them immediate access to the governance system.

---

## Technical Specifications

| Property | Value |
|---|---|
| Blockchain | Stacks |
| Language | Clarity 3 |
| Epoch | Latest |
| Rent / Deposit Unit | micro-STX (1 STX = 1,000,000 micro-STX) |
| Dispute Quorum | 2 arbiter signatures |
| Policy Quorum | 2 total votes (yes + no) |
| Contract Name | `LeaserDAO` |
| Clarinet SDK | `@hirosystems/clarinet-sdk` ^3.6.0 |
| Stacks Transactions | `@stacks/transactions` ^7.2.0 |
| Test Framework | Vitest ^3.2.4 with `vitest-environment-clarinet` |

**State Variables**

| Variable | Type | Description |
|---|---|---|
| `lease-nonce` | `uint` | Auto-incrementing lease ID counter |
| `dispute-nonce` | `uint` | Auto-incrementing dispute ID counter |
| `policy-nonce` | `uint` | Auto-incrementing policy ID counter |

**Lease Status Values**

| Status | Value | Meaning |
|---|---|---|
| `LEASE-STATUS-PENDING` | `u0` | Created but deposit not yet paid |
| `LEASE-STATUS-ACTIVE` | `u1` | Deposit paid, lease in force |
| `LEASE-STATUS-TERMINATED` | `u2` | Lease ended normally or after dispute |
| `LEASE-STATUS-DISPUTED` | `u3` | Dispute filed, awaiting arbiter resolution |

**Dispute Status Values**

| Status | Value | Meaning |
|---|---|---|
| `DISPUTE-STATUS-OPEN` | `u0` | Awaiting arbiter signatures |
| `DISPUTE-STATUS-RESOLVED` | `u1` | Quorum reached, deposit settled |
| `DISPUTE-STATUS-REJECTED` | `u2` | Rejected by contract owner |

**Policy Status Values**

| Status | Value | Meaning |
|---|---|---|
| `POLICY-STATUS-ACTIVE` | `u0` | Voting in progress |
| `POLICY-STATUS-PASSED` | `u1` | More yes votes than no votes at finalization |
| `POLICY-STATUS-FAILED` | `u2` | More no votes than yes votes at finalization |

---

## Project Structure

```
LeaserDAO/
├── README.md
├── .gitignore
└── LeaserDAO_contract/
    ├── Clarinet.toml                 # Clarinet project configuration
    ├── package.json                  # Node.js test dependencies
    ├── vitest.config.js              # Vitest configuration
    ├── tsconfig.json                 # TypeScript configuration
    ├── contracts/
    │   └── LeaserDAO.clar            # Main smart contract
    ├── tests/
    │   └── LeaserDAO.test.ts         # Test suite
    └── settings/
        ├── Devnet.toml               # Local development network settings
        ├── Testnet.toml              # Stacks testnet settings
        └── Mainnet.toml              # Stacks mainnet settings
```

---

## Installation

### Prerequisites

- [Node.js](https://nodejs.org/) v18 or higher
- [Clarinet](https://docs.hiro.so/clarinet/getting-started) v2 or higher
- npm or yarn

### Install Clarinet

```bash
# macOS via Homebrew
brew install clarinet

# Or using the official installer script
curl -L https://github.com/hirosystems/clarinet/releases/latest/download/clarinet-linux-x64.tar.gz | tar xz
```

### Clone the Repository

```bash
git clone <repository-url>
cd LeaserDAO/LeaserDAO_contract
```

### Install Node.js Dependencies

```bash
npm install
```

### Verify the Setup

```bash
clarinet check
```

A clean output with no errors confirms the contract passes static analysis.

---

## Usage Examples

All examples assume you are interacting with the deployed contract using the Stacks.js library or the Clarinet REPL. Amounts are expressed in micro-STX.

### 1. Registering an Arbiter (Contract Owner Only)

Before disputes can be resolved, the contract owner must register at least two arbiters.

```clarity
(contract-call? .LeaserDAO register-arbiter 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)
(contract-call? .LeaserDAO register-arbiter 'ST2JHG361ZXG51QTKY2NQCVBPPRRE2KZB1HR05NNC)
```

### 2. Creating a Lease (Landlord)

The landlord calls `create-lease`, specifying the tenant, rent amount, deposit, and block range.

```clarity
;; 1 STX/month rent, 2 STX deposit, blocks 1000 to 5000
(contract-call? .LeaserDAO create-lease
  'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5  ;; tenant address
  u1000000                                       ;; monthly-rent: 1 STX in micro-STX
  u2000000                                       ;; deposit: 2 STX in micro-STX
  u1000                                          ;; start-block
  u5000                                          ;; end-block
)
;; Returns (ok u1) where u1 is the new lease-id
```

### 3. Activating a Lease (Tenant)

The tenant activates the lease by paying the security deposit into escrow.

```clarity
(contract-call? .LeaserDAO activate-lease u1)
;; Returns (ok true)
;; The deposit (2 STX) is transferred from the tenant to the contract
```

### 4. Paying Rent (Tenant)

```clarity
(contract-call? .LeaserDAO pay-rent u1)
;; Returns (ok true)
;; Transfers 1 STX from tenant directly to landlord
;; Updates total-paid and last-payment block on the lease record
```

### 5. Filing a Dispute

Either the landlord or tenant can file a dispute against an active lease.

```clarity
(contract-call? .LeaserDAO file-dispute
  u1
  "Landlord has not repaired heating system despite repeated requests."
)
;; Returns (ok u1) where u1 is the new dispute-id
;; Lease status changes to LEASE-STATUS-DISPUTED (u3)
```

### 6. Arbiters Signing a Dispute Resolution

Two arbiters must independently call `sign-dispute-resolution`. On the second (quorum-reaching) call, the deposit is automatically disbursed.

```clarity
;; Arbiter 1 signs - in favor of tenant, quorum not yet met
(contract-call? .LeaserDAO sign-dispute-resolution
  u1
  true
  "Evidence reviewed. Landlord breach confirmed. Deposit returned to tenant."
)

;; Arbiter 2 signs - quorum reached, deposit automatically sent to tenant
(contract-call? .LeaserDAO sign-dispute-resolution
  u1
  true
  "Concur with arbiter 1. Heating failure documented."
)
;; Returns (ok true), deposit transferred to tenant, lease terminated
```

### 7. Normal Lease Termination (Landlord)

```clarity
(contract-call? .LeaserDAO terminate-lease u1)
;; Returns (ok true)
;; Deposit returned from escrow to tenant
;; Lease status set to LEASE-STATUS-TERMINATED (u2)
```

### 8. Proposing and Voting on a Building Policy

```clarity
;; Any stakeholder can propose
(contract-call? .LeaserDAO propose-policy
  "Quiet Hours Policy"
  "All residents must observe quiet hours between 22:00 and 08:00 on weekdays."
)
;; Returns (ok u1) where u1 is the new policy-id

;; Stakeholders vote
(contract-call? .LeaserDAO vote-on-policy u1 true)  ;; yes vote
(contract-call? .LeaserDAO vote-on-policy u1 false) ;; no vote

;; Finalize once quorum (2 total votes) is reached
(contract-call? .LeaserDAO finalize-policy u1)
;; Returns (ok u1) for PASSED or (ok u2) for FAILED
```

### 9. Reading State

```clarity
;; Get full lease details
(contract-call? .LeaserDAO get-lease u1)

;; Get dispute details
(contract-call? .LeaserDAO get-dispute u1)

;; Get policy details
(contract-call? .LeaserDAO get-policy u1)

;; Check if a principal is an active arbiter
(contract-call? .LeaserDAO get-arbiter-status 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)

;; Check if an arbiter has already signed a specific dispute
(contract-call? .LeaserDAO has-arbiter-signed u1 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)
```

---

## Contract Functions Documentation

### Arbiter Management

These functions are restricted to the contract deployer (owner).

---

#### `register-arbiter`

Registers a principal as an active arbiter, allowing them to sign dispute resolutions.

```clarity
(define-public (register-arbiter (arbiter principal)) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `arbiter` | `principal` | The Stacks address to register as an arbiter |

**Access:** Contract owner only
**Returns:** `(ok true)` on success, `ERR-NOT-AUTHORIZED` if caller is not the owner

---

#### `deactivate-arbiter`

Deactivates a registered arbiter, preventing them from signing future dispute resolutions. Does not affect signatures already recorded.

```clarity
(define-public (deactivate-arbiter (arbiter principal)) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `arbiter` | `principal` | The Stacks address to deactivate |

**Access:** Contract owner only
**Returns:** `(ok true)` on success, `ERR-NOT-AUTHORIZED` if caller is not the owner

---

### Lease Functions

---

#### `create-lease`

Creates a new pending lease record. The caller becomes the landlord. Both the landlord and tenant are automatically registered as stakeholders, granting them access to the governance system.

```clarity
(define-public (create-lease
    (tenant        principal)
    (monthly-rent  uint)
    (deposit       uint)
    (start-block   uint)
    (end-block     uint)) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `tenant` | `principal` | Stacks address of the tenant |
| `monthly-rent` | `uint` | Monthly rent in micro-STX (must be greater than 0) |
| `deposit` | `uint` | Security deposit in micro-STX |
| `start-block` | `uint` | Block height at which the lease becomes effective |
| `end-block` | `uint` | Block height at which the lease expires (must be after `start-block`) |

**Access:** Any principal (becomes landlord), landlord cannot be the same address as tenant
**Returns:** `(ok lease-id)` where `lease-id` is the new unique lease identifier
**Errors:** `ERR-INVALID-AMOUNT` (rent is zero), `ERR-INVALID-PARAMS` (end before start, or landlord equals tenant)

---

#### `activate-lease`

Called by the tenant to activate a pending lease. Transfers the security deposit from the tenant to the contract escrow. The lease must be in `PENDING` status.

```clarity
(define-public (activate-lease (lease-id uint)) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `lease-id` | `uint` | The ID of the lease to activate |

**Access:** Tenant of the specified lease only
**Returns:** `(ok true)` on success
**Errors:** `ERR-LEASE-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-LEASE-ALREADY-ACTIVE`
**Side Effects:** Transfers `deposit` micro-STX from tenant to contract address

---

#### `pay-rent`

Called by the tenant to pay one month of rent. Transfers the `monthly-rent` amount directly from the tenant's wallet to the landlord's wallet. The lease must be in `ACTIVE` status.

```clarity
(define-public (pay-rent (lease-id uint)) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `lease-id` | `uint` | The ID of the lease for which rent is being paid |

**Access:** Tenant of the specified lease only
**Returns:** `(ok true)` on success
**Errors:** `ERR-LEASE-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-LEASE-NOT-ACTIVE`
**Side Effects:** Transfers `monthly-rent` micro-STX from tenant to landlord; updates `total-paid` and `last-payment` on the lease record

---

#### `terminate-lease`

Called by the landlord to end an active lease under normal circumstances. Releases the security deposit from contract escrow back to the tenant and marks the lease as terminated.

```clarity
(define-public (terminate-lease (lease-id uint)) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `lease-id` | `uint` | The ID of the lease to terminate |

**Access:** Landlord of the specified lease only
**Returns:** `(ok true)` on success
**Errors:** `ERR-LEASE-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-LEASE-NOT-ACTIVE`
**Side Effects:** Transfers `deposit` micro-STX from contract to tenant; sets lease status to `LEASE-STATUS-TERMINATED`

---

### Dispute Resolution

---

#### `file-dispute`

Files a dispute against an active lease, providing a reason string. The lease status changes to `LEASE-STATUS-DISPUTED`. Only one dispute record is created per call; the system does not enforce a limit of one dispute per lease at the contract level, so callers should be aware that multiple disputes can exist referencing the same lease.

```clarity
(define-public (file-dispute (lease-id uint) (reason (string-ascii 256))) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `lease-id` | `uint` | The ID of the lease being disputed |
| `reason` | `(string-ascii 256)` | Human-readable explanation of the dispute (max 256 ASCII characters) |

**Access:** Landlord or tenant of the specified lease
**Returns:** `(ok dispute-id)` where `dispute-id` is the new unique dispute identifier
**Errors:** `ERR-LEASE-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-LEASE-NOT-ACTIVE`
**Side Effects:** Sets lease status to `LEASE-STATUS-DISPUTED`

---

#### `sign-dispute-resolution`

Called by a registered arbiter to cast their signature on a dispute resolution. Each arbiter may sign only once. When the number of signatures reaches the quorum (`DISPUTE-QUORUM = 2`), the resolution is executed automatically: the deposit is disbursed and the lease is terminated. All arbiters in a single dispute must agree on the direction of the resolution (`in-favor-of-tenant`), as the direction stored in the dispute record is updated on each signing call.

```clarity
(define-public (sign-dispute-resolution
    (dispute-id         uint)
    (in-favor-of-tenant bool)
    (resolution-note    (string-ascii 256))) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `dispute-id` | `uint` | The ID of the dispute to sign |
| `in-favor-of-tenant` | `bool` | `true` returns deposit to tenant; `false` sends deposit to landlord |
| `resolution-note` | `(string-ascii 256)` | Human-readable summary of the resolution decision |

**Access:** Registered active arbiters only; each arbiter can sign at most once per dispute
**Returns:** `(ok true)` on success
**Errors:** `ERR-DISPUTE-NOT-FOUND`, `ERR-NOT-ARBITER`, `ERR-DISPUTE-CLOSED`, `ERR-ALREADY-SIGNED`
**Side Effects (at quorum):** Disburses deposit to tenant or landlord; sets dispute status to `DISPUTE-STATUS-RESOLVED`; sets lease status to `LEASE-STATUS-TERMINATED`

---

#### `reject-dispute`

Allows the contract owner to administratively reject a frivolous or invalid dispute. The lease is restored to `ACTIVE` status and the dispute is marked as rejected.

```clarity
(define-public (reject-dispute (dispute-id uint)) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `dispute-id` | `uint` | The ID of the dispute to reject |

**Access:** Contract owner only
**Returns:** `(ok true)` on success
**Errors:** `ERR-DISPUTE-NOT-FOUND`, `ERR-NOT-AUTHORIZED`, `ERR-DISPUTE-CLOSED`
**Side Effects:** Sets dispute status to `DISPUTE-STATUS-REJECTED`; restores lease status to `LEASE-STATUS-ACTIVE`

---

### Building Policy Governance

---

#### `propose-policy`

Creates a new building policy proposal. The caller must be a registered stakeholder. The proposal is immediately open for voting.

```clarity
(define-public (propose-policy
    (title       (string-ascii 64))
    (description (string-ascii 512))) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `title` | `(string-ascii 64)` | Short title for the policy (max 64 ASCII characters) |
| `description` | `(string-ascii 512)` | Full description of the policy (max 512 ASCII characters) |

**Access:** Registered stakeholders only
**Returns:** `(ok policy-id)` where `policy-id` is the new unique policy identifier
**Errors:** `ERR-NOT-STAKEHOLDER`

---

#### `vote-on-policy`

Casts a vote on an active policy proposal. Each stakeholder may vote exactly once per policy.

```clarity
(define-public (vote-on-policy (policy-id uint) (vote bool)) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `policy-id` | `uint` | The ID of the policy to vote on |
| `vote` | `bool` | `true` for yes, `false` for no |

**Access:** Registered stakeholders only; each stakeholder can vote at most once per policy
**Returns:** `(ok true)` on success
**Errors:** `ERR-POLICY-NOT-FOUND`, `ERR-NOT-STAKEHOLDER`, `ERR-POLICY-CLOSED`, `ERR-ALREADY-VOTED`

---

#### `finalize-policy`

Closes a policy vote and records the outcome once the vote quorum (`POLICY-QUORUM = 2` total votes) has been met. The policy passes if yes votes exceed no votes; otherwise it fails. Can be called by the contract owner or any stakeholder.

```clarity
(define-public (finalize-policy (policy-id uint)) ...)
```

| Parameter | Type | Description |
|---|---|---|
| `policy-id` | `uint` | The ID of the policy to finalize |

**Access:** Contract owner or any registered stakeholder
**Returns:** `(ok u1)` if passed (`POLICY-STATUS-PASSED`), `(ok u2)` if failed (`POLICY-STATUS-FAILED`)
**Errors:** `ERR-POLICY-NOT-FOUND`, `ERR-POLICY-CLOSED`, `ERR-NOT-AUTHORIZED`, `ERR-QUORUM-NOT-MET`

---

### Read-Only Functions

These functions do not modify state and can be called without a transaction fee.

---

#### `get-lease`

Returns the full record for a lease, or `none` if it does not exist.

```clarity
(define-read-only (get-lease (lease-id uint)) ...)
```

**Returns:** Optional tuple containing `landlord`, `tenant`, `monthly-rent`, `deposit`, `start-block`, `end-block`, `status`, `total-paid`, `last-payment`

---

#### `get-dispute`

Returns the full record for a dispute, or `none` if it does not exist.

```clarity
(define-read-only (get-dispute (dispute-id uint)) ...)
```

**Returns:** Optional tuple containing `lease-id`, `filed-by`, `reason`, `status`, `sign-count`, `resolution`, `filed-block`

---

#### `get-policy`

Returns the full record for a policy proposal, or `none` if it does not exist.

```clarity
(define-read-only (get-policy (policy-id uint)) ...)
```

**Returns:** Optional tuple containing `proposed-by`, `title`, `description`, `yes-votes`, `no-votes`, `status`, `created-block`

---

#### `get-arbiter-status`

Returns whether a given principal is a registered and active arbiter.

```clarity
(define-read-only (get-arbiter-status (arbiter principal)) ...)
```

**Returns:** `bool` - `true` if active arbiter, `false` otherwise

---

#### `get-stakeholder-status`

Returns whether a given principal is a registered stakeholder.

```clarity
(define-read-only (get-stakeholder-status (who principal)) ...)
```

**Returns:** `bool` - `true` if registered stakeholder, `false` otherwise

---

#### `has-arbiter-signed`

Returns whether a specific arbiter has already signed a specific dispute.

```clarity
(define-read-only (has-arbiter-signed (dispute-id uint) (arbiter principal)) ...)
```

**Returns:** `bool` - `true` if the arbiter has signed, `false` otherwise

---

#### `get-policy-vote`

Returns the vote cast by a specific voter on a specific policy, or `none` if they have not voted.

```clarity
(define-read-only (get-policy-vote (policy-id uint) (voter principal)) ...)
```

**Returns:** Optional tuple `{ vote: bool }` where `true` is yes and `false` is no

---

#### `get-lease-count`

Returns the total number of leases ever created.

```clarity
(define-read-only (get-lease-count) ...)
```

**Returns:** `uint`

---

#### `get-dispute-count`

Returns the total number of disputes ever filed.

```clarity
(define-read-only (get-dispute-count) ...)
```

**Returns:** `uint`

---

#### `get-policy-count`

Returns the total number of policy proposals ever created.

```clarity
(define-read-only (get-policy-count) ...)
```

**Returns:** `uint`

---

#### `get-principal-lease-role`

Returns the role (`"landlord"` or `"tenant"`) of a principal within a specific lease.

```clarity
(define-read-only (get-principal-lease-role (who principal) (lease-id uint)) ...)
```

**Returns:** Optional tuple `{ role: (string-ascii 8) }` or `none` if the principal is not party to the lease

---

## Error Codes Reference

| Error Constant | Code | Trigger Condition |
|---|---|---|
| `ERR-NOT-AUTHORIZED` | `u100` | Caller does not have permission for the action |
| `ERR-LEASE-NOT-FOUND` | `u101` | No lease exists with the given ID |
| `ERR-LEASE-ALREADY-EXISTS` | `u102` | Reserved for future use |
| `ERR-LEASE-NOT-ACTIVE` | `u103` | Lease is not in ACTIVE status |
| `ERR-LEASE-ALREADY-ACTIVE` | `u104` | Attempted to activate an already-active lease |
| `ERR-INVALID-AMOUNT` | `u105` | Rent or amount provided is zero |
| `ERR-DISPUTE-NOT-FOUND` | `u106` | No dispute exists with the given ID |
| `ERR-DISPUTE-ALREADY-EXISTS` | `u107` | Reserved for future use |
| `ERR-DISPUTE-CLOSED` | `u108` | Dispute is already resolved or rejected |
| `ERR-ALREADY-SIGNED` | `u109` | Arbiter has already signed this dispute |
| `ERR-NOT-ARBITER` | `u110` | Caller is not a registered active arbiter |
| `ERR-POLICY-NOT-FOUND` | `u111` | No policy exists with the given ID |
| `ERR-POLICY-CLOSED` | `u112` | Policy voting is already closed |
| `ERR-ALREADY-VOTED` | `u113` | Caller has already voted on this policy |
| `ERR-NOT-STAKEHOLDER` | `u114` | Caller is not a registered stakeholder |
| `ERR-INVALID-PARAMS` | `u115` | Invalid parameter combination (e.g., end-block before start-block) |
| `ERR-QUORUM-NOT-MET` | `u116` | Insufficient votes or signatures to proceed |

---

## Deployment Guide

### Local Development with Clarinet

1. Navigate to the contract directory:

   ```bash
   cd LeaserDAO/LeaserDAO_contract
   ```

2. Run the static analysis checker:

   ```bash
   clarinet check
   ```

3. Start a local Clarinet REPL session:

   ```bash
   clarinet console
   ```

4. Run the test suite:

   ```bash
   npm test
   ```

5. Run tests with coverage and cost analysis:

   ```bash
   npm run test:report
   ```

6. Watch for changes and re-run tests automatically:

   ```bash
   npm run test:watch
   ```

### Deploying to Stacks Testnet

1. Ensure you have a funded Stacks testnet wallet. You can obtain testnet STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

2. Update `settings/Testnet.toml` with your deployer account mnemonic and address.

3. Deploy using Clarinet:

   ```bash
   clarinet deployments apply --testnet
   ```

4. Confirm the deployment on the [Hiro Explorer (Testnet)](https://explorer.hiro.so/?chain=testnet) by searching for your deployer address.

5. After deployment, the `tx-sender` at deploy time becomes the `CONTRACT-OWNER`. Use this address to register initial arbiters before announcing the contract to users.

### Deploying to Stacks Mainnet

1. Update `settings/Mainnet.toml` with your deployer account mnemonic. Handle mainnet credentials with extreme care.

2. Verify the contract one final time:

   ```bash
   clarinet check
   ```

3. Deploy:

   ```bash
   clarinet deployments apply --mainnet
   ```

4. Confirm on the [Hiro Explorer (Mainnet)](https://explorer.hiro.so/).

5. Immediately after deployment, register your arbiters using the owner wallet.

### Post-Deployment Checklist

- [ ] Register a minimum of two arbiters (`register-arbiter`)
- [ ] Verify arbiter status with `get-arbiter-status`
- [ ] Test a full lease lifecycle on testnet before mainnet use
- [ ] Document the contract address for frontend integration
- [ ] Verify that the deployer address is securely controlled (it retains admin rights)

---

## Security Notes

**Contract Owner Privileges**
The `CONTRACT-OWNER` is set to `tx-sender` at deploy time and cannot be changed after deployment. This address has the ability to register and deactivate arbiters, reject disputes, and finalize governance votes. The private key controlling this address must be protected with the highest level of operational security.

**Deposit Escrow**
Security deposits are held by the contract address itself using Clarity's `as-contract` mechanism. The only paths by which the contract releases deposited funds are: normal lease termination by the landlord, quorum-reached dispute resolution, or dispute resolution triggering the landlord-favored outcome. There is no administrative withdrawal function, so funds are not at risk of owner extraction.

**Multi-Sig Quorum**
The dispute quorum is set to `u2`. For production use with significant deposit values, consider whether this quorum is sufficient for your threat model. A higher quorum provides stronger consensus but increases the operational complexity of resolving disputes if arbiters become unavailable.

**Arbiter Collusion Risk**
Because arbiters are registered by a single contract owner, there is an inherent trust assumption in the arbiter selection process. Parties entering leases should verify that the registered arbiters are known, independent, and trustworthy before locking funds. A future version could implement arbiter rotation, staking, or decentralized selection.

**No Upgrade Path**
The contract is immutable once deployed on-chain. There is no proxy pattern or upgrade mechanism. Any bugs discovered after deployment cannot be patched in the deployed instance. Thorough testing prior to mainnet deployment is essential.

**Block Height as Time**
Lease durations are expressed in Stacks block heights, not wall-clock time. Stacks block times can vary. Users should be aware that `start-block` and `end-block` are approximations of real-world dates. The contract does not automatically enforce expiry; lease termination must be called explicitly.

**String Length Limits**
Dispute reasons and resolution notes are capped at 256 ASCII characters. Policy descriptions are capped at 512 ASCII characters. Callers should validate string lengths in any frontend or integration layer before submitting transactions to avoid reverts.

**STX Transfer Atomicity**
All STX transfers within a single public function are atomic. If a transfer fails (e.g., insufficient balance), the entire transaction is reverted and no state changes are committed. This prevents partial state updates.

**Stakeholder Registration is Permanent**
Once a principal is registered as a stakeholder, they remain a stakeholder indefinitely. There is no mechanism to remove a stakeholder. This means former tenants or landlords retain governance voting rights even after their lease has ended.

**check_checker Analysis**
The project is configured with Clarinet's `check_checker` static analysis pass. While `strict`, `trusted_sender`, `trusted_caller`, and `callee_filter` are all set to `false` for development flexibility, consider enabling stricter settings before mainnet deployment to surface any taint-flow warnings.
