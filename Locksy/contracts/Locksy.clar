;; Locksy - A Digital Asset Locking Protocol for Stacks Blockchain
;; This contract provides secure asset locking functionality with vault-style security features

;; Define constants
(define-constant VAULT-MASTER tx-sender)
(define-constant ERR-ACCESS-DENIED (err u200))
(define-constant ERR-VAULT-OCCUPIED (err u201))
(define-constant ERR-VAULT-EMPTY (err u202))
(define-constant ERR-INVALID-DEPOSIT (err u203))
(define-constant ERR-FUNDS-INSUFFICIENT (err u204))
(define-constant ERR-VAULT-LOCKED (err u205))
(define-constant ERR-INVALID-DURATION (err u206))
(define-constant ERR-TREASURY-FULL (err u207))
(define-constant ERR-WITHDRAWAL-RESTRICTED (err u208))

;; Minimum and maximum deposit amounts (in microSTX)
(define-constant MIN-DEPOSIT-AMOUNT u2000000) ;; 2 STX
(define-constant MAX-DEPOSIT-AMOUNT u150000000000000) ;; 150M STX
(define-constant MIN-LOCK-PERIODS u1)
(define-constant MAX-LOCK-PERIODS u15)
(define-constant RESTRICTION-DURATION u288) ;; blocks (~48 hours)

;; Data variables
(define-data-var vault-operations-active bool true)
(define-data-var total-locked-assets uint u0)
(define-data-var treasury-limit uint u750000000000000) ;; 750M STX treasury limit
(define-data-var yield-percentage uint u120) ;; 1.20x base yield

;; Data maps
(define-map asset-vaults principal {
    locked-amount: uint,
    lock-periods: uint,
    deposit-block: uint,
    unlock-block: uint,
    yield-harvested: uint,
    last-harvest-block: uint
})

(define-map withdrawal-restrictions principal uint)

(define-map trusted-guardians principal bool)

;; Read-only functions

;; Get user vault information
(define-read-only (get-vault-status (depositor principal))
    (map-get? asset-vaults depositor)
)

;; Get total locked assets in the protocol
(define-read-only (get-total-locked)
    (var-get total-locked-assets)
)

;; Check if vault operations are active
(define-read-only (are-vault-operations-active)
    (var-get vault-operations-active)
)

;; Get remaining treasury space
(define-read-only (get-treasury-space)
    (- (var-get treasury-limit) (var-get total-locked-assets))
)

;; Calculate potential yield for a depositor
(define-read-only (calculate-pending-yield (depositor principal))
    (match (map-get? asset-vaults depositor)
        vault-data 
        (let (
            (locked-amount (get locked-amount vault-data))
            (lock-periods (get lock-periods vault-data))
            (blocks-elapsed (- stacks-block-height (get last-harvest-block vault-data)))
            (yield-rate (/ (* locked-amount (var-get yield-percentage)) u10000))
        )
            (some (* yield-rate blocks-elapsed))
        )
        none
    )
)

;; Check if depositor has withdrawal restrictions
(define-read-only (has-withdrawal-restriction (depositor principal))
    (match (map-get? withdrawal-restrictions depositor)
        restriction-block
        (< stacks-block-height (+ restriction-block RESTRICTION-DURATION))
        false
    )
)

;; Get remaining restriction period
(define-read-only (get-restriction-remaining (depositor principal))
    (match (map-get? withdrawal-restrictions depositor)
        restriction-block
        (let ((remaining (- (+ restriction-block RESTRICTION-DURATION) stacks-block-height)))
            (if (> remaining u0) (some remaining) none)
        )
        none
    )
)

;; Private functions

;; Validate deposit parameters
(define-private (validate-deposit-params (amount uint) (periods uint))
    (and 
        (>= amount MIN-DEPOSIT-AMOUNT)
        (<= amount MAX-DEPOSIT-AMOUNT)
        (>= periods MIN-LOCK-PERIODS)
        (<= periods MAX-LOCK-PERIODS)
    )
)

;; Check if treasury has space
(define-private (has-treasury-space (amount uint))
    (>= (get-treasury-space) amount)
)

;; Public functions

;; Deposit assets into vault
(define-public (secure-deposit (amount uint) (periods uint))
    (let (
        (depositor tx-sender)
        (current-balance (stx-get-balance depositor))
    )
        ;; Validate conditions
        (asserts! (var-get vault-operations-active) ERR-VAULT-LOCKED)
        (asserts! (not (has-withdrawal-restriction depositor)) ERR-WITHDRAWAL-RESTRICTED)
        (asserts! (validate-deposit-params amount periods) ERR-INVALID-DURATION)
        (asserts! (>= current-balance amount) ERR-FUNDS-INSUFFICIENT)
        (asserts! (has-treasury-space amount) ERR-TREASURY-FULL)
        (asserts! (is-none (map-get? asset-vaults depositor)) ERR-VAULT-OCCUPIED)
        
        ;; Transfer tokens to contract
        (try! (stx-transfer? amount depositor (as-contract tx-sender)))
        
        ;; Calculate unlock block
        (let ((unlock-block (+ stacks-block-height (* periods u2016)))) ;; ~2016 blocks per period
            ;; Store vault data
            (map-set asset-vaults depositor {
                locked-amount: amount,
                lock-periods: periods,
                deposit-block: stacks-block-height,
                unlock-block: unlock-block,
                yield-harvested: u0,
                last-harvest-block: stacks-block-height
            })
            
            ;; Update total locked assets
            (var-set total-locked-assets (+ (var-get total-locked-assets) amount))
            
            (ok true)
        )
    )
)

;; Harvest accumulated yield
(define-public (harvest-yield)
    (let (
        (depositor tx-sender)
        (vault-data (unwrap! (map-get? asset-vaults depositor) ERR-VAULT-EMPTY))
        (pending-yield (unwrap! (calculate-pending-yield depositor) ERR-VAULT-EMPTY))
    )
        ;; Ensure there is yield to harvest
        (asserts! (> pending-yield u0) ERR-INVALID-DEPOSIT)
        
        ;; Update vault's last harvest block
        (map-set asset-vaults depositor 
            (merge vault-data {
                last-harvest-block: stacks-block-height,
                yield-harvested: (+ (get yield-harvested vault-data) pending-yield)
            })
        )
        
        ;; Transfer yield
        (as-contract (stx-transfer? pending-yield tx-sender depositor))
    )
)

;; Withdraw assets after lock period ends
(define-public (execute-withdrawal)
    (let (
        (depositor tx-sender)
        (vault-data (unwrap! (map-get? asset-vaults depositor) ERR-VAULT-EMPTY))
        (locked-amount (get locked-amount vault-data))
        (unlock-block (get unlock-block vault-data))
    )
        ;; Ensure lock period has ended
        (asserts! (>= stacks-block-height unlock-block) ERR-INVALID-DEPOSIT)
        
        ;; Harvest any pending yield first
        (try! (harvest-yield))
        
        ;; Remove vault data
        (map-delete asset-vaults depositor)
        
        ;; Set withdrawal restriction
        (map-set withdrawal-restrictions depositor stacks-block-height)
        
        ;; Update total locked assets
        (var-set total-locked-assets (- (var-get total-locked-assets) locked-amount))
        
        ;; Return locked assets
        (as-contract (stx-transfer? locked-amount tx-sender depositor))
    )
)

;; Emergency withdrawal with penalty
(define-public (emergency-withdrawal)
    (let (
        (depositor tx-sender)
        (vault-data (unwrap! (map-get? asset-vaults depositor) ERR-VAULT-EMPTY))
        (locked-amount (get locked-amount vault-data))
        (penalty-fee (/ locked-amount u8)) ;; 12.5% penalty
        (withdrawal-amount (- locked-amount penalty-fee))
    )
        ;; Remove vault data
        (map-delete asset-vaults depositor)
        
        ;; Set extended withdrawal restriction
        (map-set withdrawal-restrictions depositor stacks-block-height)
        
        ;; Update total locked assets
        (var-set total-locked-assets (- (var-get total-locked-assets) locked-amount))
        
        ;; Return assets minus penalty
        (as-contract (stx-transfer? withdrawal-amount tx-sender depositor))
    )
)

;; Admin functions

;; Toggle vault operations (master only)
(define-public (toggle-vault-operations)
    (begin
        (asserts! (is-eq tx-sender VAULT-MASTER) ERR-ACCESS-DENIED)
        (var-set vault-operations-active (not (var-get vault-operations-active)))
        (ok (var-get vault-operations-active))
    )
)

;; Update treasury limit (master only)
(define-public (update-treasury-limit (new-limit uint))
    (begin
        (asserts! (is-eq tx-sender VAULT-MASTER) ERR-ACCESS-DENIED)
        (asserts! (>= new-limit (var-get total-locked-assets)) ERR-INVALID-DEPOSIT)
        (var-set treasury-limit new-limit)
        (ok new-limit)
    )
)

;; Update yield percentage (master only)
(define-public (update-yield-percentage (new-percentage uint))
    (begin
        (asserts! (is-eq tx-sender VAULT-MASTER) ERR-ACCESS-DENIED)
        (asserts! (and (>= new-percentage u75) (<= new-percentage u250)) ERR-INVALID-DEPOSIT)
        (var-set yield-percentage new-percentage)
        (ok new-percentage)
    )
)

;; Add trusted guardian (master only)
(define-public (add-guardian (guardian principal))
    (begin
        (asserts! (is-eq tx-sender VAULT-MASTER) ERR-ACCESS-DENIED)
        (map-set trusted-guardians guardian true)
        (ok true)
    )
)

;; Remove trusted guardian (master only)
(define-public (remove-guardian (guardian principal))
    (begin
        (asserts! (is-eq tx-sender VAULT-MASTER) ERR-ACCESS-DENIED)
        (map-delete trusted-guardians guardian)
        (ok true)
    )
)

;; Contract initialization
(begin
    ;; Set vault master as initial trusted guardian
    (map-set trusted-guardians VAULT-MASTER true)
    ;; Vault operations are active
    (var-set vault-operations-active true)
)