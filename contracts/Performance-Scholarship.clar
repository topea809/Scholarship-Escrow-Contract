(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_INVALID_GPA (err u301))
(define-constant ERR_PERFORMANCE_SCHOLARSHIP_EXISTS (err u302))
(define-constant ERR_PERFORMANCE_SCHOLARSHIP_NOT_FOUND (err u303))
(define-constant ERR_INSUFFICIENT_PERFORMANCE_FUNDS (err u304))
(define-constant ERR_NO_GPA_RECORDED (err u305))

(define-map performance-scholarships
  { student: principal }
  {
    sponsor: principal,
    total-amount: uint,
    released-amount: uint,
    min-gpa-threshold: uint,
    current-performance-multiplier: uint,
    last-gpa-update-block: uint,
    active: bool
  }
)

(define-map gpa-records
  { student: principal, semester: uint }
  {
    gpa: uint,
    recorded-by: principal,
    recorded-block: uint,
    verified: bool
  }
)

(define-map performance-verifiers principal bool)
(define-map semester-counters { student: principal } uint)

(define-public (create-performance-scholarship 
  (student principal) 
  (min-gpa-threshold uint))
  (let (
    (amount (stx-get-balance tx-sender))
  )
    (asserts! (> amount u0) ERR_INSUFFICIENT_PERFORMANCE_FUNDS)
    (asserts! (and (>= min-gpa-threshold u200) (<= min-gpa-threshold u400)) ERR_INVALID_GPA)
    (asserts! (is-none (map-get? performance-scholarships { student: student })) ERR_PERFORMANCE_SCHOLARSHIP_EXISTS)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set performance-scholarships
      { student: student }
      {
        sponsor: tx-sender,
        total-amount: amount,
        released-amount: u0,
        min-gpa-threshold: min-gpa-threshold,
        current-performance-multiplier: u100,
        last-gpa-update-block: stacks-block-height,
        active: true
      }
    )
    (map-set semester-counters { student: student } u0)
    (ok true)
  )
)

(define-public (submit-gpa (student principal) (gpa uint))
  (let (
    (scholarship (unwrap! (map-get? performance-scholarships { student: student }) ERR_PERFORMANCE_SCHOLARSHIP_NOT_FOUND))
    (current-semester (+ (default-to u0 (map-get? semester-counters { student: student })) u1))
    (performance-multiplier (calculate-performance-multiplier gpa (get min-gpa-threshold scholarship)))
  )
    (asserts! (or 
      (default-to false (map-get? performance-verifiers tx-sender))
      (is-eq tx-sender (get sponsor scholarship))
    ) ERR_UNAUTHORIZED)
    (asserts! (and (>= gpa u0) (<= gpa u400)) ERR_INVALID_GPA)
    (asserts! (get active scholarship) ERR_PERFORMANCE_SCHOLARSHIP_NOT_FOUND)
    
    (map-set gpa-records
      { student: student, semester: current-semester }
      {
        gpa: gpa,
        recorded-by: tx-sender,
        recorded-block: stacks-block-height,
        verified: true
      }
    )
    
    (map-set performance-scholarships
      { student: student }
      (merge scholarship {
        current-performance-multiplier: performance-multiplier,
        last-gpa-update-block: stacks-block-height
      })
    )
    
    (map-set semester-counters { student: student } current-semester)
    (ok performance-multiplier)
  )
)

(define-private (calculate-performance-multiplier (gpa uint) (min-threshold uint))
  (if (< gpa min-threshold)
    u50
    (if (<= gpa u250)
      u75
      (if (<= gpa u300)
        u100
        (if (<= gpa u350)
          u125
          u150
        )
      )
    )
  )
)

(define-public (claim-performance-funds (student principal))
  (let (
    (scholarship (unwrap! (map-get? performance-scholarships { student: student }) ERR_PERFORMANCE_SCHOLARSHIP_NOT_FOUND))
    (base-release-amount (/ (get total-amount scholarship) u10))
    (adjusted-amount (/ (* base-release-amount (get current-performance-multiplier scholarship)) u100))
    (available-funds (- (get total-amount scholarship) (get released-amount scholarship)))
    (actual-release (if (> adjusted-amount available-funds) available-funds adjusted-amount))
  )
    (asserts! (is-eq tx-sender student) ERR_UNAUTHORIZED)
    (asserts! (get active scholarship) ERR_PERFORMANCE_SCHOLARSHIP_NOT_FOUND)
    (asserts! (> actual-release u0) ERR_INSUFFICIENT_PERFORMANCE_FUNDS)
    (asserts! (< (- stacks-block-height (get last-gpa-update-block scholarship)) u4320) ERR_NO_GPA_RECORDED)
    
    (try! (as-contract (stx-transfer? actual-release tx-sender student)))
    
    (map-set performance-scholarships
      { student: student }
      (merge scholarship {
        released-amount: (+ (get released-amount scholarship) actual-release),
        active: (< (+ (get released-amount scholarship) actual-release) (get total-amount scholarship))
      })
    )
    (ok actual-release)
  )
)

(define-public (add-performance-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set performance-verifiers verifier true)
    (ok true)
  )
)

(define-read-only (get-performance-scholarship (student principal))
  (map-get? performance-scholarships { student: student })
)

(define-read-only (get-student-gpa (student principal) (semester uint))
  (map-get? gpa-records { student: student, semester: semester })
)

(define-read-only (get-current-performance-multiplier (student principal))
  (match (map-get? performance-scholarships { student: student })
    scholarship (some (get current-performance-multiplier scholarship))
    none
  )
)
