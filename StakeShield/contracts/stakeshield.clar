;; StakeShield: Validator Delegation Marketplace
;; Permissionless delegation with push-model reward distribution

(define-constant MAX-COMMISSION u5000)   ;; 50% cap in basis points
(define-constant BASIS-POINTS u10000)

(define-constant ERR-ALREADY-REGISTERED (err u200))
(define-constant ERR-NOT-REGISTERED (err u201))
(define-constant ERR-INACTIVE (err u202))
(define-constant ERR-ZERO-AMOUNT (err u203))
(define-constant ERR-NO-POSITION (err u204))
(define-constant ERR-TRANSFER-FAIL (err u205))
(define-constant ERR-NOTHING-TO-CLAIM (err u206))
(define-constant ERR-COMMISSION-TOO-HIGH (err u207))
(define-constant ERR-NOT-VALIDATOR (err u208))
(define-constant ERR-ZERO-STAKE (err u209))

(define-map validators
    principal
    {
        label: (string-ascii 60),
        commission-bps: uint,
        total-staked: uint,
        active: bool
    }
)

(define-map positions
    { delegator: principal, validator: principal }
    { staked: uint, snapshot: uint }
)

(define-map reward-accumulator
    principal
    uint
)

(define-map pending-rewards
    principal
    uint
)

(define-read-only (get-validator (addr principal))
    (map-get? validators addr)
)

(define-read-only (get-position (delegator principal) (validator principal))
    (map-get? positions { delegator: delegator, validator: validator })
)

(define-read-only (pending-for (addr principal))
    (default-to u0 (map-get? pending-rewards addr))
)

(define-read-only (get-accumulator (validator principal))
    (default-to u0 (map-get? reward-accumulator validator))
)

(define-private (compute-earned (staked uint) (current-acc uint) (entry-acc uint))
    (/ (* staked (- current-acc entry-acc)) u100000000)
)

(define-public (register-validator (commission-bps uint) (label (string-ascii 60)))
    (begin
        (asserts! (is-none (map-get? validators tx-sender)) ERR-ALREADY-REGISTERED)
        (asserts! (<= commission-bps MAX-COMMISSION) ERR-COMMISSION-TOO-HIGH)
        (map-set validators tx-sender
            {
                label: label,
                commission-bps: commission-bps,
                total-staked: u0,
                active: true
            }
        )
        (map-set reward-accumulator tx-sender u0)
        (ok true)
    )
)

(define-public (delegate (validator principal) (amount uint))
    (let ((vdata (unwrap! (map-get? validators validator) ERR-NOT-REGISTERED)))
        (asserts! (get active vdata) ERR-INACTIVE)
        (asserts! (> amount u0) ERR-ZERO-AMOUNT)

        ;; settle rewards
        (match (map-get? positions { delegator: tx-sender, validator: validator })
            existing
            (let ((earned (compute-earned
                            (get staked existing)
                            (get-accumulator validator)
                            (get snapshot existing))))
                (if (> earned u0)
                    (map-set pending-rewards tx-sender
                        (+ (pending-for tx-sender) earned))
                    false
                )
            )
            false
        )

        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

        (let ((new-staked
                (+ amount
                   (match (map-get? positions { delegator: tx-sender, validator: validator })
                       p (get staked p)
                       u0))))
            (map-set positions
                { delegator: tx-sender, validator: validator }
                { staked: new-staked, snapshot: (get-accumulator validator) }
            )
            (map-set validators validator
                (merge vdata { total-staked: (+ (get total-staked vdata) amount) })
            )
            (ok true)
        )
    )
)

(define-public (undelegate (validator principal))
    (let (
        (vdata (unwrap! (map-get? validators validator) ERR-NOT-REGISTERED))
        (pos (unwrap! (map-get? positions { delegator: tx-sender, validator: validator })
                ERR-NO-POSITION))
        (stake (get staked pos))
    )
        (asserts! (> stake u0) ERR-ZERO-STAKE)

        ;; settle rewards
        (let ((earned (compute-earned stake (get-accumulator validator) (get snapshot pos))))
            (if (> earned u0)
                (map-set pending-rewards tx-sender
                    (+ (pending-for tx-sender) earned))
                false
            )
        )

        (map-delete positions { delegator: tx-sender, validator: validator })

        (map-set validators validator
            (merge vdata
                { total-staked: (- (get total-staked vdata) stake) }))

        (as-contract (stx-transfer? stake tx-sender tx-sender))
    )
)

(define-public (push-rewards (total-reward uint))
    (let ((vdata (unwrap! (map-get? validators tx-sender) ERR-NOT-VALIDATOR)))
        (asserts! (> total-reward u0) ERR-ZERO-AMOUNT)
        (asserts! (> (get total-staked vdata) u0) ERR-ZERO-STAKE)

        (let (
            (commission (/ (* total-reward (get commission-bps vdata)) BASIS-POINTS))
            (delegator-share (- total-reward commission))
            (delta (/ (* delegator-share u100000000) (get total-staked vdata)))
            (current-acc (get-accumulator tx-sender))
        )
            (try! (stx-transfer? total-reward tx-sender (as-contract tx-sender)))
            (map-set reward-accumulator tx-sender (+ current-acc delta))
            (ok true)
        )
    )
)

(define-public (claim-rewards)
    (let ((owed (pending-for tx-sender)))
        (asserts! (> owed u0) ERR-NOTHING-TO-CLAIM)
        (map-set pending-rewards tx-sender u0)
        (as-contract (stx-transfer? owed tx-sender tx-sender))
    )
)

(define-public (deactivate)
    (let ((vdata (unwrap! (map-get? validators tx-sender) ERR-NOT-VALIDATOR)))
        (map-set validators tx-sender (merge vdata { active: false }))
        (ok true)
    )
)