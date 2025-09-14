(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_INVALID_AMOUNT (err u101))
(define-constant ERR_SCHOLARSHIP_NOT_FOUND (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_NOT_ENROLLED (err u104))
(define-constant ERR_FUNDS_NOT_AVAILABLE (err u105))
(define-constant ERR_INVALID_DURATION (err u106))
(define-constant ERR_SCHOLARSHIP_EXPIRED (err u107))

(define-constant ERR_MILESTONE_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_COMPLETED (err u202))
(define-constant ERR_INSUFFICIENT_FUNDS (err u203))
(define-constant ERR_INVALID_MILESTONE (err u204))

(define-map scholarships
  { student: principal }
  {
    sponsor: principal,
    total-amount: uint,
    released-amount: uint,
    start-block: uint,
    duration-blocks: uint,
    enrollment-verified: bool,
    last-verification-block: uint,
    verification-interval: uint,
    active: bool
  }
)

(define-map authorized-verifiers principal bool)

(define-data-var contract-balance uint u0)

(define-public (create-scholarship 
  (student principal) 
  (duration-blocks uint) 
  (verification-interval uint))
  (let (
    (amount (stx-get-balance tx-sender))
    (current-block stacks-block-height)
  )
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> duration-blocks u0) ERR_INVALID_DURATION)
    (asserts! (is-none (map-get? scholarships { student: student })) ERR_ALREADY_EXISTS)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set scholarships
      { student: student }
      {
        sponsor: tx-sender,
        total-amount: amount,
        released-amount: u0,
        start-block: current-block,
        duration-blocks: duration-blocks,
        enrollment-verified: false,
        last-verification-block: current-block,
        verification-interval: verification-interval,
        active: true
      }
    )
    
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok true)
  )
)

(define-public (verify-enrollment (student principal))
  (let (
    (scholarship (unwrap! (map-get? scholarships { student: student }) ERR_SCHOLARSHIP_NOT_FOUND))
    (current-block stacks-block-height)
  )
    (asserts! (or 
      (is-eq tx-sender CONTRACT_OWNER)
      (default-to false (map-get? authorized-verifiers tx-sender))
      (is-eq tx-sender (get sponsor scholarship))
    ) ERR_UNAUTHORIZED)
    
    (asserts! (get active scholarship) ERR_SCHOLARSHIP_EXPIRED)
    
    (map-set scholarships
      { student: student }
      (merge scholarship {
        enrollment-verified: true,
        last-verification-block: current-block
      })
    )
    (ok true)
  )
)

(define-public (release-funds (student principal))
  (let (
    (scholarship (unwrap! (map-get? scholarships { student: student }) ERR_SCHOLARSHIP_NOT_FOUND))
    (current-block stacks-block-height)
    (blocks-elapsed (- current-block (get start-block scholarship)))
    (total-releasable (/ (* (get total-amount scholarship) blocks-elapsed) (get duration-blocks scholarship)))
    (amount-to-release (- total-releasable (get released-amount scholarship)))
  )
    (asserts! (get active scholarship) ERR_SCHOLARSHIP_EXPIRED)
    (asserts! (get enrollment-verified scholarship) ERR_NOT_ENROLLED)
    (asserts! (> amount-to-release u0) ERR_FUNDS_NOT_AVAILABLE)
    (asserts! 
      (< (- current-block (get last-verification-block scholarship)) 
         (* (get verification-interval scholarship) u2))
      ERR_NOT_ENROLLED
    )
    
    (try! (as-contract (stx-transfer? amount-to-release tx-sender student)))
    
    (let (
      (new-released-amount (+ (get released-amount scholarship) amount-to-release))
      (scholarship-complete (>= new-released-amount (get total-amount scholarship)))
    )
      (map-set scholarships
        { student: student }
        (merge scholarship {
          released-amount: new-released-amount,
          active: (not scholarship-complete)
        })
      )
      
      (var-set contract-balance (- (var-get contract-balance) amount-to-release))
      (ok amount-to-release)
    )
  )
)

(define-public (revoke-scholarship (student principal))
  (let (
    (scholarship (unwrap! (map-get? scholarships { student: student }) ERR_SCHOLARSHIP_NOT_FOUND))
    (remaining-amount (- (get total-amount scholarship) (get released-amount scholarship)))
  )
    (asserts! (is-eq tx-sender (get sponsor scholarship)) ERR_UNAUTHORIZED)
    (asserts! (get active scholarship) ERR_SCHOLARSHIP_EXPIRED)
    
    (if (> remaining-amount u0)
      (try! (as-contract (stx-transfer? remaining-amount tx-sender (get sponsor scholarship))))
      true
    )
    
    (map-set scholarships
      { student: student }
      (merge scholarship { active: false })
    )
    
    (var-set contract-balance (- (var-get contract-balance) remaining-amount))
    (ok remaining-amount)
  )
)

(define-public (add-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-verifiers verifier true)
    (ok true)
  )
)

(define-public (remove-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-delete authorized-verifiers verifier)
    (ok true)
  )
)

(define-public (emergency-withdraw (student principal))
  (let (
    (scholarship (unwrap! (map-get? scholarships { student: student }) ERR_SCHOLARSHIP_NOT_FOUND))
    (current-block stacks-block-height)
    (blocks-since-verification (- current-block (get last-verification-block scholarship)))
    (max-allowed-blocks (* (get verification-interval scholarship) u4))
    (remaining-amount (- (get total-amount scholarship) (get released-amount scholarship)))
  )
    (asserts! (is-eq tx-sender (get sponsor scholarship)) ERR_UNAUTHORIZED)
    (asserts! (get active scholarship) ERR_SCHOLARSHIP_EXPIRED)
    (asserts! (> blocks-since-verification max-allowed-blocks) ERR_UNAUTHORIZED)
    
    (if (> remaining-amount u0)
      (try! (as-contract (stx-transfer? remaining-amount tx-sender (get sponsor scholarship))))
      true
    )
    
    (map-set scholarships
      { student: student }
      (merge scholarship { active: false })
    )
    
    (var-set contract-balance (- (var-get contract-balance) remaining-amount))
    (ok remaining-amount)
  )
)

(define-read-only (get-scholarship (student principal))
  (map-get? scholarships { student: student })
)

(define-read-only (get-releasable-amount (student principal))
  (match (map-get? scholarships { student: student })
    scholarship
    (let (
      (current-block stacks-block-height)
      (blocks-elapsed (- current-block (get start-block scholarship)))
      (total-releasable (/ (* (get total-amount scholarship) blocks-elapsed) (get duration-blocks scholarship)))
      (amount-to-release (- total-releasable (get released-amount scholarship)))
    )
      (if (and 
        (get active scholarship)
        (get enrollment-verified scholarship)
        (< (- current-block (get last-verification-block scholarship)) 
           (* (get verification-interval scholarship) u2))
      )
        (some (if (> amount-to-release u0) amount-to-release u0))
        (some u0)
      )
    )
    none
  )
)

(define-read-only (is-enrollment-verification-needed (student principal))
  (match (map-get? scholarships { student: student })
    scholarship
    (let (
      (current-block stacks-block-height)
      (blocks-since-verification (- current-block (get last-verification-block scholarship)))
    )
      (some (>= blocks-since-verification (get verification-interval scholarship)))
    )
    none
  )
)

(define-read-only (get-scholarship-progress (student principal))
  (match (map-get? scholarships { student: student })
    scholarship
    (let (
      (current-block stacks-block-height)
      (blocks-elapsed (- current-block (get start-block scholarship)))
      (progress-percentage (/ (* blocks-elapsed u100) (get duration-blocks scholarship)))
    )
      (some {
        progress: (if (> progress-percentage u100) u100 progress-percentage),
        blocks-remaining: (if (> (get duration-blocks scholarship) blocks-elapsed)
                           (- (get duration-blocks scholarship) blocks-elapsed)
                           u0),
        amount-released: (get released-amount scholarship),
        amount-remaining: (- (get total-amount scholarship) (get released-amount scholarship))
      })
    )
    none
  )
)

(define-read-only (is-authorized-verifier (verifier principal))
  (default-to false (map-get? authorized-verifiers verifier))
)

(define-read-only (get-contract-balance)
  (var-get contract-balance)
)


(define-map milestone-scholarships
  { student: principal }
  {
    sponsor: principal,
    total-milestone-funds: uint,
    released-milestone-funds: uint,
    active: bool
  }
)

(define-map milestones
  { student: principal, milestone-id: uint }
  {
    description: (string-ascii 100),
    reward-amount: uint,
    completed: bool,
    verified-by: (optional principal),
    completion-block: (optional uint)
  }
)

(define-map milestone-counters { student: principal } uint)
(define-map authorized-milestone-verifiers principal bool)
(define-data-var contract-owner principal tx-sender)

(define-public (create-milestone-scholarship (student principal) (milestone-funds uint))
  (let ((existing (map-get? milestone-scholarships { student: student })))
    (asserts! (is-none existing) ERR_ALREADY_COMPLETED)
    (asserts! (> milestone-funds u0) ERR_INVALID_MILESTONE)
    
    (try! (stx-transfer? milestone-funds tx-sender (as-contract tx-sender)))
    
    (map-set milestone-scholarships
      { student: student }
      {
        sponsor: tx-sender,
        total-milestone-funds: milestone-funds,
        released-milestone-funds: u0,
        active: true
      }
    )
    (map-set milestone-counters { student: student } u0)
    (ok true)
  )
)

(define-public (add-milestone (student principal) (description (string-ascii 100)) (reward-amount uint))
  (let (
    (scholarship (unwrap! (map-get? milestone-scholarships { student: student }) ERR_MILESTONE_NOT_FOUND))
    (current-count (default-to u0 (map-get? milestone-counters { student: student })))
    (next-id (+ current-count u1))
  )
    (asserts! (is-eq tx-sender (get sponsor scholarship)) ERR_UNAUTHORIZED)
    (asserts! (get active scholarship) ERR_MILESTONE_NOT_FOUND)
    (asserts! (<= (+ (get released-milestone-funds scholarship) reward-amount) 
                  (get total-milestone-funds scholarship)) ERR_INSUFFICIENT_FUNDS)
    
    (map-set milestones
      { student: student, milestone-id: next-id }
      {
        description: description,
        reward-amount: reward-amount,
        completed: false,
        verified-by: none,
        completion-block: none
      }
    )
    (map-set milestone-counters { student: student } next-id)
    (ok next-id)
  )
)

(define-public (complete-milestone (student principal) (milestone-id uint))
  (let (
    (scholarship (unwrap! (map-get? milestone-scholarships { student: student }) ERR_MILESTONE_NOT_FOUND))
    (milestone (unwrap! (map-get? milestones { student: student, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
  )
    (asserts! (or 
      (is-eq tx-sender (var-get contract-owner))
      (default-to false (map-get? authorized-milestone-verifiers tx-sender))
      (is-eq tx-sender (get sponsor scholarship))
    ) ERR_UNAUTHORIZED)
    (asserts! (not (get completed milestone)) ERR_ALREADY_COMPLETED)
    (asserts! (get active scholarship) ERR_MILESTONE_NOT_FOUND)
    
    (map-set milestones
      { student: student, milestone-id: milestone-id }
      (merge milestone {
        completed: true,
        verified-by: (some tx-sender),
        completion-block: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

(define-public (claim-milestone-reward (student principal) (milestone-id uint))
  (let (
    (scholarship (unwrap! (map-get? milestone-scholarships { student: student }) ERR_MILESTONE_NOT_FOUND))
    (milestone (unwrap! (map-get? milestones { student: student, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
    (reward-amount (get reward-amount milestone))
  )
    (asserts! (is-eq tx-sender student) ERR_UNAUTHORIZED)
    (asserts! (get completed milestone) ERR_MILESTONE_NOT_FOUND)
    (asserts! (get active scholarship) ERR_MILESTONE_NOT_FOUND)
    
    (try! (as-contract (stx-transfer? reward-amount tx-sender student)))
    
    (map-set milestone-scholarships
      { student: student }
      (merge scholarship {
        released-milestone-funds: (+ (get released-milestone-funds scholarship) reward-amount)
      })
    )
    (ok reward-amount)
  )
)

(define-public (add-milestone-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) ERR_UNAUTHORIZED)
    (map-set authorized-milestone-verifiers verifier true)
    (ok true)
  )
)

(define-read-only (get-milestone-scholarship (student principal))
  (map-get? milestone-scholarships { student: student })
)

(define-read-only (get-milestone (student principal) (milestone-id uint))
  (map-get? milestones { student: student, milestone-id: milestone-id })
)

(define-read-only (get-milestone-count (student principal))
  (default-to u0 (map-get? milestone-counters { student: student }))
)
