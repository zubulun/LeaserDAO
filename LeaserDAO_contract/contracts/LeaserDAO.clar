;; title: LeaserDAO
;; version: 1.0.0
;; summary: Landlord-tenant coordination protocol with multi-sig dispute resolution
;;          and on-chain building policy governance.
;; description:
;;   LeaserDAO enables on-chain lease agreements between landlords and tenants.
;;   It supports:
;;     - Lease creation, activation, and termination
;;     - Rent payment tracking
;;     - Multi-sig dispute filing and resolution (requires quorum of arbiters)
;;     - On-chain building policy proposals and voting by stakeholders

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED         (err u100))
(define-constant ERR-LEASE-NOT-FOUND        (err u101))
(define-constant ERR-LEASE-ALREADY-EXISTS   (err u102))
(define-constant ERR-LEASE-NOT-ACTIVE       (err u103))
(define-constant ERR-LEASE-ALREADY-ACTIVE   (err u104))
(define-constant ERR-INVALID-AMOUNT         (err u105))
(define-constant ERR-DISPUTE-NOT-FOUND      (err u106))
(define-constant ERR-DISPUTE-ALREADY-EXISTS (err u107))
(define-constant ERR-DISPUTE-CLOSED         (err u108))
(define-constant ERR-ALREADY-SIGNED         (err u109))
(define-constant ERR-NOT-ARBITER            (err u110))
(define-constant ERR-POLICY-NOT-FOUND       (err u111))
(define-constant ERR-POLICY-CLOSED          (err u112))
(define-constant ERR-ALREADY-VOTED          (err u113))
(define-constant ERR-NOT-STAKEHOLDER        (err u114))
(define-constant ERR-INVALID-PARAMS         (err u115))
(define-constant ERR-QUORUM-NOT-MET         (err u116))

;; Lease status values
(define-constant LEASE-STATUS-PENDING    u0)
(define-constant LEASE-STATUS-ACTIVE     u1)
(define-constant LEASE-STATUS-TERMINATED u2)
(define-constant LEASE-STATUS-DISPUTED   u3)

;; Dispute status values
(define-constant DISPUTE-STATUS-OPEN     u0)
(define-constant DISPUTE-STATUS-RESOLVED u1)
(define-constant DISPUTE-STATUS-REJECTED u2)

;; Policy status values
(define-constant POLICY-STATUS-ACTIVE   u0)
(define-constant POLICY-STATUS-PASSED   u1)
(define-constant POLICY-STATUS-FAILED   u2)

;; Multi-sig quorum: number of arbiter signatures required to resolve a dispute
(define-constant DISPUTE-QUORUM u2)

;; Policy quorum: minimum yes-votes to pass a policy
(define-constant POLICY-QUORUM u2)

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var lease-nonce    uint u0)
(define-data-var dispute-nonce  uint u0)
(define-data-var policy-nonce   uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Lease records
(define-map leases
  { lease-id: uint }
  {
    landlord:        principal,
    tenant:          principal,
    monthly-rent:    uint,        ;; in micro-STX
    deposit:         uint,        ;; in micro-STX
    start-block:     uint,
    end-block:       uint,
    status:          uint,
    total-paid:      uint,
    last-payment:    uint         ;; block height of last payment
  }
)

;; Track which leases a principal participates in (landlord or tenant)
(define-map principal-leases
  { principal: principal, lease-id: uint }
  { role: (string-ascii 8) }   ;; "landlord" or "tenant"
)

;; Dispute records
(define-map disputes
  { dispute-id: uint }
  {
    lease-id:      uint,
    filed-by:      principal,
    reason:        (string-ascii 256),
    status:        uint,
    sign-count:    uint,
    resolution:    (string-ascii 256),
    filed-block:   uint
  }
)

;; Tracks which arbiters have signed a dispute resolution
(define-map dispute-signatures
  { dispute-id: uint, arbiter: principal }
  { signed: bool }
)

;; Registered arbiters approved by the contract owner
(define-map arbiters
  { arbiter: principal }
  { active: bool }
)

;; Building policy proposals
(define-map policies
  { policy-id: uint }
  {
    proposed-by:   principal,
    title:         (string-ascii 64),
    description:   (string-ascii 512),
    yes-votes:     uint,
    no-votes:      uint,
    status:        uint,
    created-block: uint
  }
)

;; Track votes on policies
(define-map policy-votes
  { policy-id: uint, voter: principal }
  { vote: bool }   ;; true = yes, false = no
)

;; Registered stakeholders (landlords + tenants with active leases)
(define-map stakeholders
  { principal: principal }
  { active: bool }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-arbiter (who principal))
  (default-to false (get active (map-get? arbiters { arbiter: who })))
)

(define-private (is-stakeholder (who principal))
  (default-to false (get active (map-get? stakeholders { principal: who })))
)

(define-private (register-stakeholder (who principal))
  (map-set stakeholders { principal: who } { active: true })
)

(define-private (get-lease-or-err (lease-id uint))
  (match (map-get? leases { lease-id: lease-id })
    lease (ok lease)
    ERR-LEASE-NOT-FOUND
  )
)

(define-private (get-dispute-or-err (dispute-id uint))
  (match (map-get? disputes { dispute-id: dispute-id })
    dispute (ok dispute)
    ERR-DISPUTE-NOT-FOUND
  )
)

(define-private (get-policy-or-err (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy (ok policy)
    ERR-POLICY-NOT-FOUND
  )
)

;; ============================================================
;; ARBITER MANAGEMENT (owner only)
;; ============================================================

(define-public (register-arbiter (arbiter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set arbiters { arbiter: arbiter } { active: true })
    (ok true)
  )
)

(define-public (deactivate-arbiter (arbiter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set arbiters { arbiter: arbiter } { active: false })
    (ok true)
  )
)

;; ============================================================
;; LEASE FUNCTIONS
;; ============================================================

;; Create a new lease (called by landlord)
;; tenant       - the tenant's principal address
;; monthly-rent - monthly rent in micro-STX
;; deposit      - security deposit in micro-STX
;; start-block  - block at which lease becomes effective
;; end-block    - block at which lease expires
(define-public (create-lease
    (tenant        principal)
    (monthly-rent  uint)
    (deposit       uint)
    (start-block   uint)
    (end-block     uint))
  (let (
    (lease-id (+ (var-get lease-nonce) u1))
  )
    (asserts! (> monthly-rent u0)               ERR-INVALID-AMOUNT)
    (asserts! (> end-block start-block)         ERR-INVALID-PARAMS)
    (asserts! (not (is-eq tx-sender tenant))    ERR-INVALID-PARAMS)
    (var-set lease-nonce lease-id)
    (map-set leases
      { lease-id: lease-id }
      {
        landlord:     tx-sender,
        tenant:       tenant,
        monthly-rent: monthly-rent,
        deposit:      deposit,
        start-block:  start-block,
        end-block:    end-block,
        status:       LEASE-STATUS-PENDING,
        total-paid:   u0,
        last-payment: u0
      }
    )
    (map-set principal-leases { principal: tx-sender, lease-id: lease-id } { role: "landlord" })
    (map-set principal-leases { principal: tenant,    lease-id: lease-id } { role: "tenant"   })
    (register-stakeholder tx-sender)
    (register-stakeholder tenant)
    (ok lease-id)
  )
)

;; Tenant activates the lease by paying the security deposit
(define-public (activate-lease (lease-id uint))
  (let (
    (lease (try! (get-lease-or-err lease-id)))
  )
    (asserts! (is-eq tx-sender (get tenant lease)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status lease) LEASE-STATUS-PENDING) ERR-LEASE-ALREADY-ACTIVE)
    ;; Transfer deposit from tenant to contract (held in escrow via STX transfer to contract)
    (try! (stx-transfer? (get deposit lease) tx-sender (as-contract tx-sender)))
    (map-set leases { lease-id: lease-id }
      (merge lease { status: LEASE-STATUS-ACTIVE })
    )
    (ok true)
  )
)

;; Tenant pays monthly rent
(define-public (pay-rent (lease-id uint))
  (let (
    (lease (try! (get-lease-or-err lease-id)))
  )
    (asserts! (is-eq tx-sender (get tenant lease)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status lease) LEASE-STATUS-ACTIVE) ERR-LEASE-NOT-ACTIVE)
    (try! (stx-transfer? (get monthly-rent lease) tx-sender (get landlord lease)))
    (map-set leases { lease-id: lease-id }
      (merge lease {
        total-paid:   (+ (get total-paid lease) (get monthly-rent lease)),
        last-payment: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Landlord terminates an active lease and releases the deposit back to the tenant
(define-public (terminate-lease (lease-id uint))
  (let (
    (lease (try! (get-lease-or-err lease-id)))
  )
    (asserts! (is-eq tx-sender (get landlord lease)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status lease) LEASE-STATUS-ACTIVE) ERR-LEASE-NOT-ACTIVE)
    ;; Return deposit from contract escrow to tenant
    (try! (as-contract (stx-transfer? (get deposit lease) tx-sender (get tenant lease))))
    (map-set leases { lease-id: lease-id }
      (merge lease { status: LEASE-STATUS-TERMINATED })
    )
    (ok true)
  )
)

;; ============================================================
;; DISPUTE RESOLUTION (multi-sig)
;; ============================================================

;; Landlord or tenant files a dispute on an active lease
(define-public (file-dispute (lease-id uint) (reason (string-ascii 256)))
  (let (
    (lease      (try! (get-lease-or-err lease-id)))
    (dispute-id (+ (var-get dispute-nonce) u1))
  )
    (asserts!
      (or (is-eq tx-sender (get landlord lease))
          (is-eq tx-sender (get tenant   lease)))
      ERR-NOT-AUTHORIZED
    )
    (asserts! (is-eq (get status lease) LEASE-STATUS-ACTIVE) ERR-LEASE-NOT-ACTIVE)
    (var-set dispute-nonce dispute-id)
    (map-set disputes
      { dispute-id: dispute-id }
      {
        lease-id:    lease-id,
        filed-by:    tx-sender,
        reason:      reason,
        status:      DISPUTE-STATUS-OPEN,
        sign-count:  u0,
        resolution:  "",
        filed-block: stacks-block-height
      }
    )
    ;; Mark lease as disputed
    (map-set leases { lease-id: lease-id }
      (merge lease { status: LEASE-STATUS-DISPUTED })
    )
    (ok dispute-id)
  )
)

;; Registered arbiter signs/votes to resolve a dispute
;; in-favor-of-tenant - true means resolution favours tenant (deposit returned)
;;                      false means resolution favours landlord (deposit forfeited)
;; resolution-note    - human-readable resolution summary
(define-public (sign-dispute-resolution
    (dispute-id      uint)
    (in-favor-of-tenant bool)
    (resolution-note (string-ascii 256)))
  (let (
    (dispute (try! (get-dispute-or-err dispute-id)))
    (already-signed (default-to false
                      (get signed (map-get? dispute-signatures
                        { dispute-id: dispute-id, arbiter: tx-sender }))))
  )
    (asserts! (is-arbiter tx-sender)                            ERR-NOT-ARBITER)
    (asserts! (is-eq (get status dispute) DISPUTE-STATUS-OPEN)  ERR-DISPUTE-CLOSED)
    (asserts! (not already-signed)                              ERR-ALREADY-SIGNED)

    ;; Record the arbiter's signature
    (map-set dispute-signatures
      { dispute-id: dispute-id, arbiter: tx-sender }
      { signed: true }
    )

    (let ((new-count (+ (get sign-count dispute) u1)))
      (if (>= new-count DISPUTE-QUORUM)
        ;; Quorum reached - execute resolution
        (let (
          (lease (try! (get-lease-or-err (get lease-id dispute))))
        )
          ;; Update dispute record
          (map-set disputes { dispute-id: dispute-id }
            (merge dispute {
              sign-count: new-count,
              status:     DISPUTE-STATUS-RESOLVED,
              resolution: resolution-note
            })
          )
          ;; Settle deposit based on arbiter decision
          (if in-favor-of-tenant
            ;; Return deposit to tenant
            (try! (as-contract (stx-transfer?
                    (get deposit lease)
                    tx-sender
                    (get tenant lease))))
            ;; Send deposit to landlord
            (try! (as-contract (stx-transfer?
                    (get deposit lease)
                    tx-sender
                    (get landlord lease))))
          )
          ;; Close the lease
          (map-set leases { lease-id: (get lease-id dispute) }
            (merge lease { status: LEASE-STATUS-TERMINATED })
          )
          (ok true)
        )
        ;; Quorum not yet reached - update sign count only
        (begin
          (map-set disputes { dispute-id: dispute-id }
            (merge dispute { sign-count: new-count, resolution: resolution-note })
          )
          (ok true)
        )
      )
    )
  )
)

;; Owner can reject a dispute outright (e.g. frivolous filing)
(define-public (reject-dispute (dispute-id uint))
  (let (
    (dispute (try! (get-dispute-or-err dispute-id)))
    (lease   (try! (get-lease-or-err (get lease-id dispute))))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status dispute) DISPUTE-STATUS-OPEN) ERR-DISPUTE-CLOSED)
    (map-set disputes { dispute-id: dispute-id }
      (merge dispute { status: DISPUTE-STATUS-REJECTED, resolution: "Rejected by admin" })
    )
    ;; Restore lease to active
    (map-set leases { lease-id: (get lease-id dispute) }
      (merge lease { status: LEASE-STATUS-ACTIVE })
    )
    (ok true)
  )
)

;; ============================================================
;; BUILDING POLICY GOVERNANCE
;; ============================================================

;; Any stakeholder can propose a building policy
(define-public (propose-policy
    (title       (string-ascii 64))
    (description (string-ascii 512)))
  (let (
    (policy-id (+ (var-get policy-nonce) u1))
  )
    (asserts! (is-stakeholder tx-sender) ERR-NOT-STAKEHOLDER)
    (var-set policy-nonce policy-id)
    (map-set policies
      { policy-id: policy-id }
      {
        proposed-by:   tx-sender,
        title:         title,
        description:   description,
        yes-votes:     u0,
        no-votes:      u0,
        status:        POLICY-STATUS-ACTIVE,
        created-block: stacks-block-height
      }
    )
    (ok policy-id)
  )
)

;; Stakeholder votes on a policy (true = yes, false = no)
(define-public (vote-on-policy (policy-id uint) (vote bool))
  (let (
    (policy       (try! (get-policy-or-err policy-id)))
    (already-voted (is-some (map-get? policy-votes { policy-id: policy-id, voter: tx-sender })))
  )
    (asserts! (is-stakeholder tx-sender)                         ERR-NOT-STAKEHOLDER)
    (asserts! (is-eq (get status policy) POLICY-STATUS-ACTIVE)   ERR-POLICY-CLOSED)
    (asserts! (not already-voted)                                 ERR-ALREADY-VOTED)

    (map-set policy-votes { policy-id: policy-id, voter: tx-sender } { vote: vote })

    (let (
      (new-yes (if vote (+ (get yes-votes policy) u1) (get yes-votes policy)))
      (new-no  (if vote (get no-votes policy) (+ (get no-votes policy) u1)))
    )
      (map-set policies { policy-id: policy-id }
        (merge policy { yes-votes: new-yes, no-votes: new-no })
      )
      (ok true)
    )
  )
)

;; Finalize a policy vote (owner or any stakeholder can call once quorum is met)
(define-public (finalize-policy (policy-id uint))
  (let (
    (policy (try! (get-policy-or-err policy-id)))
  )
    (asserts! (is-eq (get status policy) POLICY-STATUS-ACTIVE) ERR-POLICY-CLOSED)
    (asserts!
      (or (is-eq tx-sender CONTRACT-OWNER) (is-stakeholder tx-sender))
      ERR-NOT-AUTHORIZED
    )
    (asserts!
      (>= (+ (get yes-votes policy) (get no-votes policy)) POLICY-QUORUM)
      ERR-QUORUM-NOT-MET
    )
    (let (
      (new-status (if (> (get yes-votes policy) (get no-votes policy))
                    POLICY-STATUS-PASSED
                    POLICY-STATUS-FAILED))
    )
      (map-set policies { policy-id: policy-id }
        (merge policy { status: new-status })
      )
      (ok new-status)
    )
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

(define-read-only (get-lease (lease-id uint))
  (map-get? leases { lease-id: lease-id })
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-arbiter-status (arbiter principal))
  (default-to false (get active (map-get? arbiters { arbiter: arbiter })))
)

(define-read-only (get-stakeholder-status (who principal))
  (is-stakeholder who)
)

(define-read-only (has-arbiter-signed (dispute-id uint) (arbiter principal))
  (default-to false (get signed (map-get? dispute-signatures { dispute-id: dispute-id, arbiter: arbiter })))
)

(define-read-only (get-policy-vote (policy-id uint) (voter principal))
  (map-get? policy-votes { policy-id: policy-id, voter: voter })
)

(define-read-only (get-lease-count)
  (var-get lease-nonce)
)

(define-read-only (get-dispute-count)
  (var-get dispute-nonce)
)

(define-read-only (get-policy-count)
  (var-get policy-nonce)
)

(define-read-only (get-principal-lease-role (who principal) (lease-id uint))
  (map-get? principal-leases { principal: who, lease-id: lease-id })
)
