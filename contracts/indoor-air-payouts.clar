;; Indoor Air Payouts Contract
;; Manages parametric insurance payouts when indoor PM2.5 exceeds safe thresholds

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u400))
(define-constant err-invalid-input (err u401))
(define-constant err-policy-not-found (err u402))
(define-constant err-insufficient-funds (err u403))
(define-constant err-policy-expired (err u404))
(define-constant err-policy-inactive (err u405))
(define-constant err-already-claimed (err u406))
(define-constant err-threshold-not-exceeded (err u407))
(define-constant err-unauthorized (err u408))

;; PM2.5 threshold tiers (in ug/m3)
(define-constant tier-1-threshold u35)   ;; Unhealthy for sensitive groups
(define-constant tier-2-threshold u55)   ;; Unhealthy
(define-constant tier-3-threshold u150)  ;; Very unhealthy

;; Payout multipliers (scaled by 100)
(define-constant tier-1-multiplier u100)  ;; 1.0x base payout
(define-constant tier-2-multiplier u150)  ;; 1.5x base payout
(define-constant tier-3-multiplier u200)  ;; 2.0x base payout

;; Minimum threshold duration (in blocks, ~4 hours = 24 blocks)
(define-constant min-threshold-duration u24)

;; Policy duration (in blocks, ~30 days = 4320 blocks)
(define-constant policy-duration u4320)

;; Data Variables
(define-data-var admin principal contract-owner)
(define-data-var policy-count uint u0)
(define-data-var claim-count uint u0)
(define-data-var pool-balance uint u0)

;; Data Maps
;; Insurance policies
(define-map policies
  { policy-id: uint }
  {
    facility-name: (string-ascii 100),
    beneficiary: principal,
    coverage-amount: uint,
    premium-paid: uint,
    start-block: uint,
    end-block: uint,
    active: bool,
    sensor-id: uint
  }
)

;; Exposure events (PM2.5 exceedances)
(define-map exposure-events
  { event-id: uint }
  {
    policy-id: uint,
    pm25-level: uint,
    start-block: uint,
    end-block: uint,
    duration-blocks: uint,
    tier: uint,
    recorded-at: uint
  }
)

;; Claims
(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    event-id: uint,
    claimant: principal,
    payout-amount: uint,
    claimed-at: uint,
    processed: bool
  }
)

;; Policy claims tracking
(define-map policy-claims
  { policy-id: uint }
  { total-claimed: uint, claim-count: uint }
)

;; Read-only functions
(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-exposure-event (event-id uint))
  (map-get? exposure-events { event-id: event-id })
)

(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-policy-claims (policy-id uint))
  (default-to { total-claimed: u0, claim-count: u0 }
    (map-get? policy-claims { policy-id: policy-id }))
)

(define-read-only (get-policy-count)
  (ok (var-get policy-count))
)

(define-read-only (get-pool-balance)
  (ok (var-get pool-balance))
)

;; Check if policy is active
(define-read-only (is-policy-active (policy-id uint))
  (let
    (
      (policy (map-get? policies { policy-id: policy-id }))
    )
    (match policy
      data
        (ok (and 
          (get active data)
          (>= stacks-block-height (get start-block data))
          (<= stacks-block-height (get end-block data))))
      (err err-policy-not-found)
    )
  )
)

;; Determine PM2.5 tier
(define-read-only (get-pm25-tier (pm25-level uint))
  (if (>= pm25-level tier-3-threshold)
    (ok u3)
    (if (>= pm25-level tier-2-threshold)
      (ok u2)
      (if (>= pm25-level tier-1-threshold)
        (ok u1)
        (ok u0)
      )
    )
  )
)

;; Get tier multiplier
(define-read-only (get-tier-multiplier (tier uint))
  (if (is-eq tier u3)
    (ok tier-3-multiplier)
    (if (is-eq tier u2)
      (ok tier-2-multiplier)
      (if (is-eq tier u1)
        (ok tier-1-multiplier)
        (ok u0)
      )
    )
  )
)

;; Calculate payout amount
;; Payout = (base_coverage / 30) * (duration_blocks / 144) * tier_multiplier * risk_modifier
(define-read-only (calculate-payout 
  (coverage-amount uint) 
  (duration-blocks uint) 
  (tier uint)
  (risk-modifier uint))
  (let
    (
      (tier-mult (unwrap! (get-tier-multiplier tier) err-invalid-input))
      (daily-coverage (/ coverage-amount u30))
      (duration-factor (/ (* duration-blocks u100) u144))
      (base-payout (/ (* daily-coverage duration-factor) u100))
      (tier-adjusted (/ (* base-payout tier-mult) u100))
      (final-payout (/ (* tier-adjusted risk-modifier) u100))
    )
    (ok final-payout)
  )
)

;; Public functions
;; Purchase policy
(define-public (purchase-policy 
  (facility-name (string-ascii 100))
  (beneficiary principal)
  (coverage-amount uint)
  (sensor-id uint))
  (let
    (
      (new-id (+ (var-get policy-count) u1))
      (premium (/ coverage-amount u10))  ;; 10% premium
    )
    (asserts! (> coverage-amount u0) err-invalid-input)
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    (var-set pool-balance (+ (var-get pool-balance) premium))
    (map-set policies
      { policy-id: new-id }
      {
        facility-name: facility-name,
        beneficiary: beneficiary,
        coverage-amount: coverage-amount,
        premium-paid: premium,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height policy-duration),
        active: true,
        sensor-id: sensor-id
      }
    )
    (var-set policy-count new-id)
    (ok new-id)
  )
)

;; Record exposure event
(define-public (record-exposure-event
  (policy-id uint)
  (pm25-level uint)
  (start-block uint)
  (end-block uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
      (duration (- end-block start-block))
      (tier (unwrap! (get-pm25-tier pm25-level) err-invalid-input))
      (event-id (+ u1 (var-get claim-count)))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (get active policy) err-policy-inactive)
    (asserts! (>= duration min-threshold-duration) err-threshold-not-exceeded)
    (asserts! (> tier u0) err-threshold-not-exceeded)
    (map-set exposure-events
      { event-id: event-id }
      {
        policy-id: policy-id,
        pm25-level: pm25-level,
        start-block: start-block,
        end-block: end-block,
        duration-blocks: duration,
        tier: tier,
        recorded-at: stacks-block-height
      }
    )
    (ok event-id)
  )
)

;; Submit claim
(define-public (submit-claim 
  (policy-id uint)
  (event-id uint)
  (risk-modifier uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
      (event (unwrap! (map-get? exposure-events { event-id: event-id }) err-invalid-input))
      (new-claim-id (+ (var-get claim-count) u1))
    )
    (asserts! (is-eq tx-sender (get beneficiary policy)) err-unauthorized)
    (asserts! (unwrap! (is-policy-active policy-id) err-policy-not-found) err-policy-expired)
    (asserts! (is-eq (get policy-id event) policy-id) err-invalid-input)
    (let
      (
        (payout (unwrap! (calculate-payout
          (get coverage-amount policy)
          (get duration-blocks event)
          (get tier event)
          risk-modifier) err-invalid-input))
      )
      (asserts! (<= payout (var-get pool-balance)) err-insufficient-funds)
      (map-set claims
        { claim-id: new-claim-id }
        {
          policy-id: policy-id,
          event-id: event-id,
          claimant: tx-sender,
          payout-amount: payout,
          claimed-at: stacks-block-height,
          processed: false
        }
      )
      (var-set claim-count new-claim-id)
      (ok new-claim-id)
    )
  )
)

;; Process claim payout
(define-public (process-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-invalid-input))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (not (get processed claim)) err-already-claimed)
    (let
      (
        (payout (get payout-amount claim))
        (claimant (get claimant claim))
        (policy-id (get policy-id claim))
        (policy-claim-data (get-policy-claims policy-id))
      )
      (asserts! (<= payout (var-get pool-balance)) err-insufficient-funds)
      (try! (as-contract (stx-transfer? payout tx-sender claimant)))
      (var-set pool-balance (- (var-get pool-balance) payout))
      (map-set claims
        { claim-id: claim-id }
        (merge claim { processed: true })
      )
      (map-set policy-claims
        { policy-id: policy-id }
        {
          total-claimed: (+ (get total-claimed policy-claim-data) payout),
          claim-count: (+ (get claim-count policy-claim-data) u1)
        }
      )
      (ok payout)
    )
  )
)

;; Deactivate policy
(define-public (deactivate-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
    )
    (asserts! (or 
      (is-eq tx-sender (var-get admin))
      (is-eq tx-sender (get beneficiary policy))) err-unauthorized)
    (map-set policies
      { policy-id: policy-id }
      (merge policy { active: false })
    )
    (ok true)
  )
)

;; Fund insurance pool
(define-public (fund-pool (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set pool-balance (+ (var-get pool-balance) amount))
    (ok true)
  )
)

;; Update admin
(define-public (set-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (var-set admin new-admin)
    (ok true)
  )
)

;; title: indoor-air-payouts
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;


