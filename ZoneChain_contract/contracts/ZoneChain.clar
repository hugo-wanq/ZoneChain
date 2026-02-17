;; title: ZoneChain
;; version: 1.0.0
;; summary: Municipal zoning protocol with public comment periods and transparent land-use voting mechanics
;; description: A decentralized protocol that allows municipalities to propose zoning changes,
;;              accept public comments during an open period, and conduct transparent on-chain votes
;;              for land-use decisions. Any principal may submit a comment; only registered council
;;              members may cast binding votes.

;; ===========================
;; constants
;; ===========================

(define-constant CONTRACT-OWNER tx-sender)

;; error codes
(define-constant ERR-NOT-OWNER              (err u100))
(define-constant ERR-NOT-COUNCIL-MEMBER     (err u101))
(define-constant ERR-PROPOSAL-NOT-FOUND     (err u102))
(define-constant ERR-PROPOSAL-INACTIVE      (err u103))
(define-constant ERR-COMMENT-PERIOD-CLOSED  (err u104))
(define-constant ERR-VOTE-PERIOD-CLOSED     (err u105))
(define-constant ERR-ALREADY-VOTED          (err u106))
(define-constant ERR-ALREADY-MEMBER         (err u107))
(define-constant ERR-MEMBER-NOT-FOUND       (err u108))
(define-constant ERR-COMMENT-NOT-FOUND      (err u109))
(define-constant ERR-INVALID-PERIOD         (err u110))
(define-constant ERR-PROPOSAL-FINALIZED     (err u111))
(define-constant ERR-STILL-IN-PERIOD        (err u112))
(define-constant ERR-EMPTY-STRING           (err u113))

;; proposal status codes
(define-constant STATUS-COMMENT-PERIOD u1)
(define-constant STATUS-VOTING-PERIOD  u2)
(define-constant STATUS-APPROVED       u3)
(define-constant STATUS-REJECTED       u4)
(define-constant STATUS-CANCELLED      u5)

;; ===========================
;; data vars
;; ===========================

(define-data-var proposal-nonce uint u0)
(define-data-var comment-nonce  uint u0)

;; ===========================
;; data maps
;; ===========================

;; council membership registry
(define-map council-members
  principal
  { registered-at: uint, active: bool }
)

;; zoning proposals
(define-map proposals
  uint
  {
    proposer:            principal,
    parcel-id:           (string-ascii 64),
    zone-type:           (string-ascii 32),
    description:         (string-utf8 512),
    comment-start-block: uint,
    comment-end-block:   uint,
    vote-start-block:    uint,
    vote-end-block:      uint,
    status:              uint,
    votes-for:           uint,
    votes-against:       uint,
    finalized:           bool
  }
)

;; public comments on proposals
(define-map comments
  uint
  {
    proposal-id:   uint,
    commenter:     principal,
    content:       (string-utf8 1024),
    submitted-at:  uint
  }
)

;; index: proposal-id -> list of comment ids (up to 200 per proposal)
(define-map proposal-comment-ids
  uint
  (list 200 uint)
)

;; track whether a council member has voted on a proposal
(define-map member-voted
  { proposal-id: uint, member: principal }
  bool
)

;; ===========================
;; private functions
;; ===========================

(define-private (is-council-member (addr principal))
  (match (map-get? council-members addr)
    member (get active member)
    false
  )
)

(define-private (is-in-comment-period (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
      (and
        (>= stacks-block-height (get comment-start-block proposal))
        (<= stacks-block-height (get comment-end-block proposal))
        (is-eq (get status proposal) STATUS-COMMENT-PERIOD)
      )
    false
  )
)

(define-private (is-in-vote-period (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
      (and
        (>= stacks-block-height (get vote-start-block proposal))
        (<= stacks-block-height (get vote-end-block proposal))
        (is-eq (get status proposal) STATUS-VOTING-PERIOD)
      )
    false
  )
)

(define-private (append-comment-id (proposal-id uint) (comment-id uint))
  (let ((current (default-to (list) (map-get? proposal-comment-ids proposal-id))))
    (map-set proposal-comment-ids proposal-id
      (unwrap-panic (as-max-len? (append current comment-id) u200))
    )
  )
)

;; ===========================
;; public functions
;; ===========================

;; --- Council Management ---

;; Add a principal as an active council member (owner only)
(define-public (add-council-member (member principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (asserts! (not (is-council-member member)) ERR-ALREADY-MEMBER)
    (map-set council-members member
      { registered-at: stacks-block-height, active: true }
    )
    (ok true)
  )
)

;; Deactivate a council member (owner only)
(define-public (remove-council-member (member principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (asserts! (is-council-member member) ERR-MEMBER-NOT-FOUND)
    (map-set council-members member
      (merge (unwrap-panic (map-get? council-members member)) { active: false })
    )
    (ok true)
  )
)

;; --- Proposal Lifecycle ---

;; Submit a new zoning proposal (owner or active council members)
;; comment-duration and vote-duration are measured in Stacks blocks
(define-public (submit-proposal
    (parcel-id        (string-ascii 64))
    (zone-type        (string-ascii 32))
    (description      (string-utf8 512))
    (comment-duration uint)
    (vote-duration    uint)
  )
  (begin
    (asserts!
      (or (is-eq tx-sender CONTRACT-OWNER) (is-council-member tx-sender))
      ERR-NOT-COUNCIL-MEMBER
    )
    (asserts! (> (len parcel-id) u0)   ERR-EMPTY-STRING)
    (asserts! (> (len zone-type) u0)   ERR-EMPTY-STRING)
    (asserts! (> (len description) u0) ERR-EMPTY-STRING)
    (asserts! (> comment-duration u0)  ERR-INVALID-PERIOD)
    (asserts! (> vote-duration u0)     ERR-INVALID-PERIOD)
    (let
      (
        (new-id        (+ (var-get proposal-nonce) u1))
        (c-start       stacks-block-height)
        (c-end         (+ stacks-block-height comment-duration))
        (v-start       (+ stacks-block-height comment-duration u1))
        (v-end         (+ stacks-block-height comment-duration vote-duration u1))
      )
      (var-set proposal-nonce new-id)
      (map-set proposals new-id
        {
          proposer:            tx-sender,
          parcel-id:           parcel-id,
          zone-type:           zone-type,
          description:         description,
          comment-start-block: c-start,
          comment-end-block:   c-end,
          vote-start-block:    v-start,
          vote-end-block:      v-end,
          status:              STATUS-COMMENT-PERIOD,
          votes-for:           u0,
          votes-against:       u0,
          finalized:           false
        }
      )
      (map-set proposal-comment-ids new-id (list))
      (ok new-id)
    )
  )
)

;; Advance a proposal from comment period to voting period (owner only)
;; Can only be called after the comment period has ended
(define-public (open-voting (proposal-id uint))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (asserts! (is-eq (get status proposal) STATUS-COMMENT-PERIOD) ERR-PROPOSAL-INACTIVE)
    (asserts! (not (get finalized proposal)) ERR-PROPOSAL-FINALIZED)
    (asserts! (> stacks-block-height (get comment-end-block proposal)) ERR-STILL-IN-PERIOD)
    (map-set proposals proposal-id
      (merge proposal { status: STATUS-VOTING-PERIOD })
    )
    (ok true)
  )
)

;; Cancel a proposal (owner or original proposer, only while in comment period)
(define-public (cancel-proposal (proposal-id uint))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND)))
    (asserts!
      (or (is-eq tx-sender CONTRACT-OWNER) (is-eq tx-sender (get proposer proposal)))
      ERR-NOT-OWNER
    )
    (asserts! (not (get finalized proposal)) ERR-PROPOSAL-FINALIZED)
    (asserts! (is-eq (get status proposal) STATUS-COMMENT-PERIOD) ERR-PROPOSAL-INACTIVE)
    (map-set proposals proposal-id
      (merge proposal { status: STATUS-CANCELLED, finalized: true })
    )
    (ok true)
  )
)

;; Finalize a proposal after voting ends (owner only)
;; Tallies votes and marks the proposal approved or rejected
(define-public (finalize-proposal (proposal-id uint))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-OWNER)
    (asserts! (is-eq (get status proposal) STATUS-VOTING-PERIOD) ERR-PROPOSAL-INACTIVE)
    (asserts! (not (get finalized proposal)) ERR-PROPOSAL-FINALIZED)
    (asserts! (> stacks-block-height (get vote-end-block proposal)) ERR-STILL-IN-PERIOD)
    (let
      (
        (approved   (> (get votes-for proposal) (get votes-against proposal)))
        (new-status (if approved STATUS-APPROVED STATUS-REJECTED))
      )
      (map-set proposals proposal-id
        (merge proposal { status: new-status, finalized: true })
      )
      (ok new-status)
    )
  )
)

;; --- Public Comments ---

;; Submit a public comment on a proposal (any principal, during comment period only)
(define-public (submit-comment (proposal-id uint) (content (string-utf8 1024)))
  (begin
    (asserts! (is-some (map-get? proposals proposal-id)) ERR-PROPOSAL-NOT-FOUND)
    (asserts! (> (len content) u0) ERR-EMPTY-STRING)
    (asserts! (is-in-comment-period proposal-id) ERR-COMMENT-PERIOD-CLOSED)
    (let ((new-comment-id (+ (var-get comment-nonce) u1)))
      (var-set comment-nonce new-comment-id)
      (map-set comments new-comment-id
        {
          proposal-id:  proposal-id,
          commenter:    tx-sender,
          content:      content,
          submitted-at: stacks-block-height
        }
      )
      (append-comment-id proposal-id new-comment-id)
      (ok new-comment-id)
    )
  )
)

;; --- Council Voting ---

;; Cast a vote on a proposal (active council members only, during voting period)
(define-public (cast-vote (proposal-id uint) (vote-for bool))
  (let ((proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND)))
    (asserts! (is-council-member tx-sender) ERR-NOT-COUNCIL-MEMBER)
    (asserts! (is-in-vote-period proposal-id) ERR-VOTE-PERIOD-CLOSED)
    (asserts!
      (is-none (map-get? member-voted { proposal-id: proposal-id, member: tx-sender }))
      ERR-ALREADY-VOTED
    )
    (map-set member-voted { proposal-id: proposal-id, member: tx-sender } true)
    (if vote-for
      (map-set proposals proposal-id
        (merge proposal { votes-for: (+ (get votes-for proposal) u1) })
      )
      (map-set proposals proposal-id
        (merge proposal { votes-against: (+ (get votes-against proposal) u1) })
      )
    )
    (ok true)
  )
)

;; ===========================
;; read only functions
;; ===========================

;; Get full proposal details by id
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Get a specific comment by id
(define-read-only (get-comment (comment-id uint))
  (map-get? comments comment-id)
)

;; Get all comment ids for a proposal
(define-read-only (get-proposal-comment-ids (proposal-id uint))
  (default-to (list) (map-get? proposal-comment-ids proposal-id))
)

;; Get the total number of proposals submitted
(define-read-only (get-proposal-count)
  (var-get proposal-nonce)
)

;; Get the total number of comments submitted
(define-read-only (get-comment-count)
  (var-get comment-nonce)
)

;; Check whether a principal is a registered council member
(define-read-only (get-council-member (addr principal))
  (map-get? council-members addr)
)

;; Check whether a council member has already voted on a given proposal
(define-read-only (has-voted (proposal-id uint) (member principal))
  (default-to false (map-get? member-voted { proposal-id: proposal-id, member: member }))
)

;; Check whether the comment period is currently active for a proposal
(define-read-only (is-comment-period-active (proposal-id uint))
  (is-in-comment-period proposal-id)
)

;; Check whether the voting period is currently active for a proposal
(define-read-only (is-vote-period-active (proposal-id uint))
  (is-in-vote-period proposal-id)
)

;; Get the current vote tally for a proposal
(define-read-only (get-vote-tally (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
      (some { votes-for: (get votes-for proposal), votes-against: (get votes-against proposal) })
    none
  )
)
