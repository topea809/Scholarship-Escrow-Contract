(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u600))
(define-constant ERR_POOL_NOT_FOUND (err u601))
(define-constant ERR_POOL_EXISTS (err u602))
(define-constant ERR_ALREADY_MEMBER (err u603))
(define-constant ERR_NOT_MEMBER (err u604))
(define-constant ERR_INSUFFICIENT_POOL_FUNDS (err u605))
(define-constant ERR_ALREADY_VOTED (err u606))
(define-constant ERR_VOTING_ENDED (err u607))
(define-constant ERR_INVALID_AMOUNT (err u608))
(define-constant ERR_POOL_INACTIVE (err u609))

(define-constant VOTING_DURATION_BLOCKS u144)

(define-map scholarship-pools
  { pool-id: uint }
  {
    pool-name: (string-ascii 50),
    total-funds: uint,
    distributed-funds: uint,
    member-count: uint,
    voting-threshold: uint,
    max-pool-size: uint,
    active: bool,
    created-block: uint
  }
)

(define-map pool-members
  { pool-id: uint, member: principal }
  {
    contribution: uint,
    joined-block: uint,
    voting-power: uint,
    active: bool
  }
)

(define-map distribution-proposals
  { pool-id: uint, proposal-id: uint }
  {
    student: principal,
    amount: uint,
    proposer: principal,
    votes-for: uint,
    votes-against: uint,
    voting-deadline: uint,
    executed: bool,
    approved: bool
  }
)

(define-map proposal-votes
  { pool-id: uint, proposal-id: uint, voter: principal }
  bool
)

(define-map proposal-counters { pool-id: uint } uint)
(define-data-var pool-counter uint u0)

(define-public (create-pool (pool-name (string-ascii 50)) (voting-threshold uint) (max-members uint))
  (let (
    (new-pool-id (+ (var-get pool-counter) u1))
    (initial-contribution (stx-get-balance tx-sender))
  )
    (asserts! (> initial-contribution u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? initial-contribution tx-sender (as-contract tx-sender)))
    (map-set scholarship-pools { pool-id: new-pool-id }
      { pool-name: pool-name, total-funds: initial-contribution, distributed-funds: u0,
        member-count: u1, voting-threshold: voting-threshold, max-pool-size: max-members,
        active: true, created-block: stacks-block-height })
    (map-set pool-members { pool-id: new-pool-id, member: tx-sender }
      { contribution: initial-contribution, joined-block: stacks-block-height,
        voting-power: u100, active: true })
    (map-set proposal-counters { pool-id: new-pool-id } u0)
    (var-set pool-counter new-pool-id)
    (ok new-pool-id)
  )
)

(define-public (join-pool (pool-id uint) (contribution-amount uint))
  (let (
    (pool (unwrap! (map-get? scholarship-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
  )
    (asserts! (get active pool) ERR_POOL_INACTIVE)
    (asserts! (< (get member-count pool) (get max-pool-size pool)) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? pool-members { pool-id: pool-id, member: tx-sender })) ERR_ALREADY_MEMBER)
    (asserts! (> contribution-amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? contribution-amount tx-sender (as-contract tx-sender)))
    (map-set pool-members { pool-id: pool-id, member: tx-sender }
      { contribution: contribution-amount, joined-block: stacks-block-height,
        voting-power: u100, active: true })
    (map-set scholarship-pools { pool-id: pool-id }
      (merge pool { total-funds: (+ (get total-funds pool) contribution-amount),
                    member-count: (+ (get member-count pool) u1) }))
    (ok true)
  )
)

(define-public (propose-distribution (pool-id uint) (student principal) (amount uint))
  (let (
    (pool (unwrap! (map-get? scholarship-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    (member (unwrap! (map-get? pool-members { pool-id: pool-id, member: tx-sender }) ERR_NOT_MEMBER))
    (proposal-id (+ (default-to u0 (map-get? proposal-counters { pool-id: pool-id })) u1))
    (available-funds (- (get total-funds pool) (get distributed-funds pool)))
  )
    (asserts! (get active pool) ERR_POOL_INACTIVE)
    (asserts! (get active member) ERR_NOT_MEMBER)
    (asserts! (<= amount available-funds) ERR_INSUFFICIENT_POOL_FUNDS)
    (map-set distribution-proposals { pool-id: pool-id, proposal-id: proposal-id }
      { student: student, amount: amount, proposer: tx-sender, votes-for: u0,
        votes-against: u0, voting-deadline: (+ stacks-block-height VOTING_DURATION_BLOCKS),
        executed: false, approved: false })
    (map-set proposal-counters { pool-id: pool-id } proposal-id)
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (pool-id uint) (proposal-id uint) (vote-for bool))
  (let (
    (proposal (unwrap! (map-get? distribution-proposals { pool-id: pool-id, proposal-id: proposal-id }) ERR_POOL_NOT_FOUND))
    (member (unwrap! (map-get? pool-members { pool-id: pool-id, member: tx-sender }) ERR_NOT_MEMBER))
  )
    (asserts! (get active member) ERR_NOT_MEMBER)
    (asserts! (< stacks-block-height (get voting-deadline proposal)) ERR_VOTING_ENDED)
    (asserts! (is-none (map-get? proposal-votes { pool-id: pool-id, proposal-id: proposal-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    (map-set proposal-votes { pool-id: pool-id, proposal-id: proposal-id, voter: tx-sender } vote-for)
    (map-set distribution-proposals { pool-id: pool-id, proposal-id: proposal-id }
      (merge proposal { votes-for: (if vote-for (+ (get votes-for proposal) (get voting-power member)) (get votes-for proposal)),
                        votes-against: (if vote-for (get votes-against proposal) (+ (get votes-against proposal) (get voting-power member))) }))
    (ok true)
  )
)

(define-public (execute-proposal (pool-id uint) (proposal-id uint))
  (let (
    (pool (unwrap! (map-get? scholarship-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    (proposal (unwrap! (map-get? distribution-proposals { pool-id: pool-id, proposal-id: proposal-id }) ERR_POOL_NOT_FOUND))
    (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
    (approval-rate (if (> total-votes u0) (/ (* (get votes-for proposal) u100) total-votes) u0))
  )
    (asserts! (>= stacks-block-height (get voting-deadline proposal)) ERR_VOTING_ENDED)
    (asserts! (not (get executed proposal)) ERR_ALREADY_VOTED)
    (asserts! (>= approval-rate (get voting-threshold pool)) ERR_UNAUTHORIZED)
    (try! (as-contract (stx-transfer? (get amount proposal) tx-sender (get student proposal))))
    (map-set distribution-proposals { pool-id: pool-id, proposal-id: proposal-id }
      (merge proposal { executed: true, approved: true }))
    (map-set scholarship-pools { pool-id: pool-id }
      (merge pool { distributed-funds: (+ (get distributed-funds pool) (get amount proposal)) }))
    (ok (get amount proposal))
  )
)

(define-read-only (get-pool (pool-id uint))
  (map-get? scholarship-pools { pool-id: pool-id })
)

(define-read-only (get-pool-member (pool-id uint) (member principal))
  (map-get? pool-members { pool-id: pool-id, member: member })
)

(define-read-only (get-proposal (pool-id uint) (proposal-id uint))
  (map-get? distribution-proposals { pool-id: pool-id, proposal-id: proposal-id })
)
