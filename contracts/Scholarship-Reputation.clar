(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u400))
(define-constant ERR_ALREADY_REFERRED (err u401))
(define-constant ERR_INSUFFICIENT_REPUTATION (err u402))
(define-constant ERR_INVALID_REFERRAL (err u403))
(define-constant ERR_REWARD_ALREADY_CLAIMED (err u404))

(define-map user-reputation
  { user: principal }
  {
    scholarship-completions: uint,
    total-scholarships: uint,
    gpa-average: uint,
    reputation-score: uint,
    referral-count: uint,
    earned-rewards: uint
  }
)

(define-map referral-records
  { referrer: principal, referred: principal }
  {
    referral-block: uint,
    reward-amount: uint,
    reward-claimed: bool,
    referred-student-active: bool
  }
)

(define-map reputation-multipliers
  { score-range: uint }
  { multiplier: uint }
)

(define-data-var min-referral-reputation uint u50)
(define-data-var base-referral-reward uint u1000000)

(define-private (init-reputation-tiers)
  (begin
    (map-set reputation-multipliers { score-range: u25 } { multiplier: u110 })
    (map-set reputation-multipliers { score-range: u50 } { multiplier: u125 })
    (map-set reputation-multipliers { score-range: u75 } { multiplier: u150 })
    (map-set reputation-multipliers { score-range: u90 } { multiplier: u200 })
    true
  )
)

(define-public (update-student-reputation (student principal) (completed bool) (final-gpa uint))
  (let (
    (current-rep (default-to 
      { scholarship-completions: u0, total-scholarships: u0, gpa-average: u0, reputation-score: u0, referral-count: u0, earned-rewards: u0 }
      (map-get? user-reputation { user: student })
    ))
    (new-total (+ (get total-scholarships current-rep) u1))
    (new-completions (if completed (+ (get scholarship-completions current-rep) u1) (get scholarship-completions current-rep)))
    (completion-rate (/ (* new-completions u100) new-total))
    (weighted-gpa (/ (+ (* (get gpa-average current-rep) (get total-scholarships current-rep)) final-gpa) new-total))
    (reputation-score (/ (+ completion-rate weighted-gpa) u2))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set user-reputation 
      { user: student }
      (merge current-rep {
        total-scholarships: new-total,
        scholarship-completions: new-completions,
        gpa-average: weighted-gpa,
        reputation-score: reputation-score
      })
    )
    (ok reputation-score)
  )
)

(define-public (refer-student (student principal))
  (let (
    (referrer-rep (unwrap! (map-get? user-reputation { user: tx-sender }) ERR_INSUFFICIENT_REPUTATION))
    (reward-amount (var-get base-referral-reward))
  )
    (asserts! (>= (get reputation-score referrer-rep) (var-get min-referral-reputation)) ERR_INSUFFICIENT_REPUTATION)
    (asserts! (is-none (map-get? referral-records { referrer: tx-sender, referred: student })) ERR_ALREADY_REFERRED)
    
    (map-set referral-records
      { referrer: tx-sender, referred: student }
      {
        referral-block: stacks-block-height,
        reward-amount: reward-amount,
        reward-claimed: false,
        referred-student-active: false
      }
    )
    
    (map-set user-reputation
      { user: tx-sender }
      (merge referrer-rep {
        referral-count: (+ (get referral-count referrer-rep) u1)
      })
    )
    (ok reward-amount)
  )
)

(define-public (activate-referral (student principal) (referrer principal))
  (let (
    (referral (unwrap! (map-get? referral-records { referrer: referrer, referred: student }) ERR_INVALID_REFERRAL))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set referral-records
      { referrer: referrer, referred: student }
      (merge referral { referred-student-active: true })
    )
    (ok true)
  )
)

(define-public (claim-referral-reward (student principal))
  (let (
    (referral (unwrap! (map-get? referral-records { referrer: tx-sender, referred: student }) ERR_INVALID_REFERRAL))
    (referrer-rep (unwrap! (map-get? user-reputation { user: tx-sender }) ERR_INSUFFICIENT_REPUTATION))
    (multiplier (get-reputation-multiplier (get reputation-score referrer-rep)))
    (final-reward (/ (* (get reward-amount referral) multiplier) u100))
  )
    (asserts! (get referred-student-active referral) ERR_INVALID_REFERRAL)
    (asserts! (not (get reward-claimed referral)) ERR_REWARD_ALREADY_CLAIMED)
    
    (map-set referral-records
      { referrer: tx-sender, referred: student }
      (merge referral { reward-claimed: true })
    )
    
    (map-set user-reputation
      { user: tx-sender }
      (merge referrer-rep {
        earned-rewards: (+ (get earned-rewards referrer-rep) final-reward)
      })
    )
    (ok final-reward)
  )
)

(define-private (get-reputation-multiplier (score uint))
  (if (>= score u90)
    (get multiplier (unwrap-panic (map-get? reputation-multipliers { score-range: u90 })))
    (if (>= score u75)
      (get multiplier (unwrap-panic (map-get? reputation-multipliers { score-range: u75 })))
      (if (>= score u50)
        (get multiplier (unwrap-panic (map-get? reputation-multipliers { score-range: u50 })))
        (if (>= score u25)
          (get multiplier (unwrap-panic (map-get? reputation-multipliers { score-range: u25 })))
          u100
        )
      )
    )
  )
)

(define-read-only (get-user-reputation (user principal))
  (map-get? user-reputation { user: user })
)

(define-read-only (get-referral-record (referrer principal) (student principal))
  (map-get? referral-records { referrer: referrer, referred: student })
)

(define-read-only (can-refer-student (referrer principal))
  (match (map-get? user-reputation { user: referrer })
    rep (>= (get reputation-score rep) (var-get min-referral-reputation))
    false
  )
)
