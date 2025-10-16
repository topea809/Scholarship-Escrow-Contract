(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u500))
(define-constant ERR_DISPUTE_NOT_FOUND (err u501))
(define-constant ERR_DISPUTE_EXISTS (err u502))
(define-constant ERR_ALREADY_VOTED (err u503))
(define-constant ERR_DISPUTE_RESOLVED (err u504))
(define-constant ERR_VOTING_PERIOD_ACTIVE (err u505))
(define-constant ERR_INVALID_RULING (err u506))

(define-constant VOTING_PERIOD_BLOCKS u1440)

(define-map disputes
  { dispute-id: uint }
  {
    plaintiff: principal,
    defendant: principal,
    dispute-type: (string-ascii 50),
    evidence-hash: (string-ascii 64),
    creation-block: uint,
    votes-for-plaintiff: uint,
    votes-for-defendant: uint,
    resolved: bool,
    ruling: (optional bool),
    executed: bool
  }
)

(define-map arbitrator-votes
  { dispute-id: uint, arbitrator: principal }
  { vote: bool, vote-block: uint }
)

(define-map authorized-arbitrators principal bool)
(define-data-var dispute-counter uint u0)

(define-public (file-dispute
  (defendant principal)
  (dispute-type (string-ascii 50))
  (evidence-hash (string-ascii 64)))
  (let (
    (new-dispute-id (+ (var-get dispute-counter) u1))
  )
    (map-set disputes
      { dispute-id: new-dispute-id }
      {
        plaintiff: tx-sender,
        defendant: defendant,
        dispute-type: dispute-type,
        evidence-hash: evidence-hash,
        creation-block: stacks-block-height,
        votes-for-plaintiff: u0,
        votes-for-defendant: u0,
        resolved: false,
        ruling: none,
        executed: false
      }
    )
    (var-set dispute-counter new-dispute-id)
    (ok new-dispute-id)
  )
)

(define-public (cast-vote (dispute-id uint) (vote-for-plaintiff bool))
  (let (
    (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR_DISPUTE_NOT_FOUND))
  )
    (asserts! (default-to false (map-get? authorized-arbitrators tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (not (get resolved dispute)) ERR_DISPUTE_RESOLVED)
    (asserts! (is-none (map-get? arbitrator-votes { dispute-id: dispute-id, arbitrator: tx-sender })) ERR_ALREADY_VOTED)
    
    (map-set arbitrator-votes
      { dispute-id: dispute-id, arbitrator: tx-sender }
      { vote: vote-for-plaintiff, vote-block: stacks-block-height }
    )
    
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        votes-for-plaintiff: (if vote-for-plaintiff (+ (get votes-for-plaintiff dispute) u1) (get votes-for-plaintiff dispute)),
        votes-for-defendant: (if vote-for-plaintiff (get votes-for-defendant dispute) (+ (get votes-for-defendant dispute) u1))
      })
    )
    (ok true)
  )
)

(define-public (finalize-dispute (dispute-id uint))
  (let (
    (dispute (unwrap! (map-get? disputes { dispute-id: dispute-id }) ERR_DISPUTE_NOT_FOUND))
    (voting-ended (> (- stacks-block-height (get creation-block dispute)) VOTING_PERIOD_BLOCKS))
    (plaintiff-wins (> (get votes-for-plaintiff dispute) (get votes-for-defendant dispute)))
  )
    (asserts! voting-ended ERR_VOTING_PERIOD_ACTIVE)
    (asserts! (not (get resolved dispute)) ERR_DISPUTE_RESOLVED)
    
    (map-set disputes
      { dispute-id: dispute-id }
      (merge dispute {
        resolved: true,
        ruling: (some plaintiff-wins)
      })
    )
    (ok plaintiff-wins)
  )
)

(define-public (add-arbitrator (arbitrator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-arbitrators arbitrator true)
    (ok true)
  )
)

(define-read-only (get-dispute (dispute-id uint))
  (map-get? disputes { dispute-id: dispute-id })
)

(define-read-only (get-vote (dispute-id uint) (arbitrator principal))
  (map-get? arbitrator-votes { dispute-id: dispute-id, arbitrator: arbitrator })
)

(define-read-only (is-arbitrator (user principal))
  (default-to false (map-get? authorized-arbitrators user))
)
