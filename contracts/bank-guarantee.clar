;; BankSafe - Decentralized Bank Guarantee System
;; A collateral-backed assurance system on Stacks blockchain
;; Allows creation, management, and claiming of guarantees

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_GUARANTEE_NOT_FOUND (err u101))
(define-constant ERR_INSUFFICIENT_COLLATERAL (err u102))
(define-constant ERR_GUARANTEE_EXPIRED (err u103))
(define-constant ERR_GUARANTEE_ALREADY_CLAIMED (err u104))
(define-constant ERR_INVALID_BENEFICIARY (err u105))
(define-constant ERR_GUARANTEE_ACTIVE (err u106))
(define-constant ERR_INVALID_AMOUNT (err u107))
(define-constant ERR_INVALID_DURATION (err u108))
(define-constant ERR_CONTRACT_PAUSED (err u109))
(define-constant ERR_INSUFFICIENT_BALANCE (err u110))

;; System Configuration
(define-constant COLLATERAL_RATIO u150) ;; 150% collateralization
(define-constant PLATFORM_FEE_BPS u100) ;; 1% platform fee (100 basis points)
(define-constant MAX_GUARANTEE_DURATION u1008) ;; ~1 week in blocks
(define-constant MIN_GUARANTEE_AMOUNT u1000000) ;; 1 STX minimum
(define-constant GRACE_PERIOD u144) ;; ~24 hours for dispute resolution

;; Data Variables
(define-data-var next-guarantee-id uint u1)
(define-data-var contract-paused bool false)
(define-data-var total-guarantees uint u0)
(define-data-var total-collateral-locked uint u0)
(define-data-var platform-fees-collected uint u0)

;; Data Maps
(define-map guarantees
  { guarantee-id: uint }
  {
    guarantor: principal,
    beneficiary: principal,
    amount: uint,
    collateral-amount: uint,
    created-at: uint,
    expires-at: uint,
    claimed: bool,
    extended-count: uint
  }
)

(define-map user-guarantee-count
  { user: principal }
  { count: uint }
)

(define-map user-collateral-locked
  { user: principal }
  { amount: uint }
)

;; Private Functions

(define-private (calculate-collateral-required (guarantee-amount uint))
  (/ (* guarantee-amount COLLATERAL_RATIO) u100)
)

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount PLATFORM_FEE_BPS) u10000)
)

(define-private (update-user-guarantee-count (user principal) (increment bool))
  (let ((current-count (default-to u0 (get count (map-get? user-guarantee-count { user: user })))))
    (map-set user-guarantee-count
      { user: user }
      { count: (if increment (+ current-count u1) (- current-count u1)) }
    )
  )
)

(define-private (update-user-collateral (user principal) (amount uint) (add bool))
  (let ((current-amount (default-to u0 (get amount (map-get? user-collateral-locked { user: user })))))
    (map-set user-collateral-locked
      { user: user }
      { amount: (if add (+ current-amount amount) (- current-amount amount)) }
    )
  )
)

(define-private (transfer-stx-safe (amount uint) (sender principal) (recipient principal))
  (begin
    (unwrap-panic (as-contract (stx-transfer? amount sender recipient)))
    true
  )
)

;; Public Functions

(define-public (create-guarantee (beneficiary principal) (amount uint) (duration-blocks uint))
  (let (
    (guarantee-id (var-get next-guarantee-id))
    (collateral-required (calculate-collateral-required amount))
    (platform-fee (calculate-platform-fee amount))
    (total-payment (+ collateral-required platform-fee))
    (expires-at (+ stacks-block-height duration-blocks))
  )
    ;; Validations
    (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
    (asserts! (not (is-eq beneficiary tx-sender)) ERR_INVALID_BENEFICIARY)
    (asserts! (>= amount MIN_GUARANTEE_AMOUNT) ERR_INVALID_AMOUNT)
    (asserts! (<= duration-blocks MAX_GUARANTEE_DURATION) ERR_INVALID_DURATION)
    (asserts! (>= (stx-get-balance tx-sender) total-payment) ERR_INSUFFICIENT_BALANCE)
    
    ;; Transfer collateral and fee to contract
    (try! (stx-transfer? total-payment tx-sender (as-contract tx-sender)))
    
    ;; Store guarantee data
    (map-set guarantees
      { guarantee-id: guarantee-id }
      {
        guarantor: tx-sender,
        beneficiary: beneficiary,
        amount: amount,
        collateral-amount: collateral-required,
        created-at: stacks-block-height,
        expires-at: expires-at,
        claimed: false,
        extended-count: u0
      }
    )
    
    ;; Update state variables
    (var-set next-guarantee-id (+ guarantee-id u1))
    (var-set total-guarantees (+ (var-get total-guarantees) u1))
    (var-set total-collateral-locked (+ (var-get total-collateral-locked) collateral-required))
    (var-set platform-fees-collected (+ (var-get platform-fees-collected) platform-fee))
    
    ;; Update user tracking
    (update-user-guarantee-count tx-sender true)
    (update-user-collateral tx-sender collateral-required true)
    
    (ok guarantee-id)
  )
)

(define-public (claim-guarantee (guarantee-id uint))
  (let (
    (guarantee (unwrap! (map-get? guarantees { guarantee-id: guarantee-id }) ERR_GUARANTEE_NOT_FOUND))
  )
    ;; Validations
    (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq tx-sender (get beneficiary guarantee)) ERR_UNAUTHORIZED)
    (asserts! (not (get claimed guarantee)) ERR_GUARANTEE_ALREADY_CLAIMED)
    (asserts! (<= stacks-block-height (get expires-at guarantee)) ERR_GUARANTEE_EXPIRED)
    
    ;; Update guarantee as claimed
    (map-set guarantees
      { guarantee-id: guarantee-id }
      (merge guarantee { claimed: true })
    )
    
    ;; Transfer collateral to beneficiary
    (try! (as-contract (stx-transfer? (get amount guarantee) tx-sender (get beneficiary guarantee))))
    
    ;; Update state variables
    (var-set total-collateral-locked (- (var-get total-collateral-locked) (get collateral-amount guarantee)))
    
    ;; Update guarantor's collateral tracking
    (update-user-collateral (get guarantor guarantee) (get collateral-amount guarantee) false)
    
    (ok true)
  )
)

(define-public (extend-guarantee (guarantee-id uint) (additional-blocks uint))
  (let (
    (guarantee (unwrap! (map-get? guarantees { guarantee-id: guarantee-id }) ERR_GUARANTEE_NOT_FOUND))
    (additional-fee (calculate-platform-fee (get amount guarantee)))
    (new-expires-at (+ (get expires-at guarantee) additional-blocks))
  )
    ;; Validations
    (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq tx-sender (get guarantor guarantee)) ERR_UNAUTHORIZED)
    (asserts! (not (get claimed guarantee)) ERR_GUARANTEE_ALREADY_CLAIMED)
    (asserts! (> (get expires-at guarantee) stacks-block-height) ERR_GUARANTEE_EXPIRED)
    (asserts! (<= additional-blocks MAX_GUARANTEE_DURATION) ERR_INVALID_DURATION)
    (asserts! (>= (stx-get-balance tx-sender) additional-fee) ERR_INSUFFICIENT_BALANCE)
    
    ;; Transfer extension fee
    (try! (stx-transfer? additional-fee tx-sender (as-contract tx-sender)))
    
    ;; Update guarantee
    (map-set guarantees
      { guarantee-id: guarantee-id }
      (merge guarantee {
        expires-at: new-expires-at,
        extended-count: (+ (get extended-count guarantee) u1)
      })
    )
    
    ;; Update fees collected
    (var-set platform-fees-collected (+ (var-get platform-fees-collected) additional-fee))
    
    (ok new-expires-at)
  )
)

(define-public (withdraw-expired-collateral (guarantee-id uint))
  (let (
    (guarantee (unwrap! (map-get? guarantees { guarantee-id: guarantee-id }) ERR_GUARANTEE_NOT_FOUND))
  )
    ;; Validations
    (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq tx-sender (get guarantor guarantee)) ERR_UNAUTHORIZED)
    (asserts! (not (get claimed guarantee)) ERR_GUARANTEE_ALREADY_CLAIMED)
    (asserts! (> stacks-block-height (+ (get expires-at guarantee) GRACE_PERIOD)) ERR_GUARANTEE_ACTIVE)
    
    ;; Mark as claimed to prevent double withdrawal
    (map-set guarantees
      { guarantee-id: guarantee-id }
      (merge guarantee { claimed: true })
    )
    
    ;; Return collateral to guarantor
    (try! (as-contract (stx-transfer? (get collateral-amount guarantee) tx-sender (get guarantor guarantee))))
    
    ;; Update state variables
    (var-set total-collateral-locked (- (var-get total-collateral-locked) (get collateral-amount guarantee)))
    
    ;; Update guarantor's collateral tracking
    (update-user-collateral (get guarantor guarantee) (get collateral-amount guarantee) false)
    
    (ok true)
  )
)

(define-public (cancel-guarantee (guarantee-id uint))
  (let (
    (guarantee (unwrap! (map-get? guarantees { guarantee-id: guarantee-id }) ERR_GUARANTEE_NOT_FOUND))
    (refund-amount (- (get collateral-amount guarantee) (calculate-platform-fee (get amount guarantee))))
  )
    ;; Validations
    (asserts! (not (var-get contract-paused)) ERR_CONTRACT_PAUSED)
    (asserts! (is-eq tx-sender (get guarantor guarantee)) ERR_UNAUTHORIZED)
    (asserts! (not (get claimed guarantee)) ERR_GUARANTEE_ALREADY_CLAIMED)
    (asserts! (is-eq (get created-at guarantee) stacks-block-height) ERR_GUARANTEE_ACTIVE) ;; Can only cancel in same block
    
    ;; Mark as claimed
    (map-set guarantees
      { guarantee-id: guarantee-id }
      (merge guarantee { claimed: true })
    )
    
    ;; Refund collateral minus platform fee
    (try! (as-contract (stx-transfer? refund-amount tx-sender (get guarantor guarantee))))
    
    ;; Update state
    (var-set total-collateral-locked (- (var-get total-collateral-locked) (get collateral-amount guarantee)))
    (update-user-collateral (get guarantor guarantee) (get collateral-amount guarantee) false)
    
    (ok refund-amount)
  )
)

;; Admin Functions

(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set contract-paused true)
    (ok true)
  )
)

(define-public (unpause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set contract-paused false)
    (ok true)
  )
)

(define-public (withdraw-platform-fees (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= amount (var-get platform-fees-collected)) ERR_INSUFFICIENT_BALANCE)
    
    (try! (as-contract (stx-transfer? amount tx-sender CONTRACT_OWNER)))
    (var-set platform-fees-collected (- (var-get platform-fees-collected) amount))
    
    (ok amount)
  )
)

;; Read-Only Functions

(define-read-only (get-guarantee (guarantee-id uint))
  (map-get? guarantees { guarantee-id: guarantee-id })
)

(define-read-only (is-guarantee-active (guarantee-id uint))
  (match (map-get? guarantees { guarantee-id: guarantee-id })
    guarantee (and
      (not (get claimed guarantee))
      (<= stacks-block-height (get expires-at guarantee))
    )
    false
  )
)

(define-read-only (get-collateral-ratio (guarantee-id uint))
  (match (map-get? guarantees { guarantee-id: guarantee-id })
    guarantee (/ (* (get collateral-amount guarantee) u100) (get amount guarantee))
    u0
  )
)

(define-read-only (get-user-guarantee-count (user principal))
  (default-to u0 (get count (map-get? user-guarantee-count { user: user })))
)

(define-read-only (get-user-collateral-locked (user principal))
  (default-to u0 (get amount (map-get? user-collateral-locked { user: user })))
)

(define-read-only (get-contract-stats)
  {
    total-guarantees: (var-get total-guarantees),
    total-collateral-locked: (var-get total-collateral-locked),
    platform-fees-collected: (var-get platform-fees-collected),
    contract-paused: (var-get contract-paused),
    next-guarantee-id: (var-get next-guarantee-id)
  }
)

(define-read-only (get-guarantee-summary (guarantee-id uint))
  (match (map-get? guarantees { guarantee-id: guarantee-id })
    guarantee (some {
      guarantee-id: guarantee-id,
      guarantor: (get guarantor guarantee),
      beneficiary: (get beneficiary guarantee),
      amount: (get amount guarantee),
      collateral-ratio: (get-collateral-ratio guarantee-id),
      is-active: (is-guarantee-active guarantee-id),
      expires-at: (get expires-at guarantee),
      claimed: (get claimed guarantee)
    })
    none
  )
)
