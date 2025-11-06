;; Ventilation Score Contract
;; Performs ACH calculations from CO2 decay tests and evaluates filter MERV ratings

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-invalid-input (err u201))
(define-constant err-facility-not-found (err u202))
(define-constant err-test-not-found (err u203))
(define-constant err-invalid-merv (err u204))

;; MERV rating thresholds (scaled by 100 for precision)
(define-constant merv-8-efficacy u4500)   ;; 45% for PM2.5
(define-constant merv-11-efficacy u6500)  ;; 65% for PM2.5
(define-constant merv-13-efficacy u8500)  ;; 85% for PM2.5
(define-constant merv-16-efficacy u9500)  ;; 95% for PM2.5

;; ACH rating thresholds
(define-constant poor-ach u300)      ;; 3 ACH
(define-constant adequate-ach u600)  ;; 6 ACH
(define-constant good-ach u900)      ;; 9 ACH
(define-constant excellent-ach u1200) ;; 12 ACH

;; Data Variables
(define-data-var admin principal contract-owner)
(define-data-var facility-count uint u0)
(define-data-var test-count uint u0)

;; Data Maps
;; Facility registry
(define-map facilities
  { facility-id: uint }
  {
    name: (string-ascii 100),
    facility-type: (string-ascii 50),
    volume: uint,  ;; in cubic meters
    registered-at: uint,
    active: bool
  }
)

;; CO2 decay test results
(define-map co2-decay-tests
  { test-id: uint }
  {
    facility-id: uint,
    initial-co2: uint,
    final-co2: uint,
    outdoor-co2: uint,
    duration-minutes: uint,
    timestamp: uint,
    stacks-block-height: uint
  }
)

;; Calculated ACH values (scaled by 100)
(define-map ach-values
  { facility-id: uint }
  {
    ach-rate: uint,
    test-id: uint,
    calculated-at: uint
  }
)

;; Filter MERV ratings
(define-map filter-ratings
  { facility-id: uint }
  {
    merv-rating: uint,
    efficacy: uint,
    installed-at: uint,
    last-changed: uint
  }
)

;; Ventilation scores (composite score 0-10000)
(define-map ventilation-scores
  { facility-id: uint }
  {
    score: uint,
    ach-component: uint,
    filter-component: uint,
    calculated-at: uint
  }
)

;; Read-only functions
(define-read-only (get-facility (facility-id uint))
  (map-get? facilities { facility-id: facility-id })
)

(define-read-only (get-co2-test (test-id uint))
  (map-get? co2-decay-tests { test-id: test-id })
)

(define-read-only (get-ach-value (facility-id uint))
  (map-get? ach-values { facility-id: facility-id })
)

(define-read-only (get-filter-rating (facility-id uint))
  (map-get? filter-ratings { facility-id: facility-id })
)

(define-read-only (get-ventilation-score (facility-id uint))
  (map-get? ventilation-scores { facility-id: facility-id })
)

(define-read-only (get-facility-count)
  (ok (var-get facility-count))
)

(define-read-only (get-test-count)
  (ok (var-get test-count))
)

;; Get MERV efficacy value
(define-read-only (get-merv-efficacy (merv-rating uint))
  (if (<= merv-rating u8)
    (ok merv-8-efficacy)
    (if (<= merv-rating u11)
      (ok merv-11-efficacy)
      (if (<= merv-rating u13)
        (ok merv-13-efficacy)
        (if (<= merv-rating u16)
          (ok merv-16-efficacy)
          (ok merv-16-efficacy)
        )
      )
    )
  )
)

;; Calculate ACH rating score (0-2500)
(define-read-only (calculate-ach-score (ach-rate uint))
  (if (>= ach-rate excellent-ach)
    (ok u2500)
    (if (>= ach-rate good-ach)
      (ok u2000)
      (if (>= ach-rate adequate-ach)
        (ok u1500)
        (if (>= ach-rate poor-ach)
          (ok u1000)
          (ok u500)
        )
      )
    )
  )
)

;; Public functions
;; Register a new facility
(define-public (register-facility (name (string-ascii 100)) (facility-type (string-ascii 50)) (volume uint))
  (let
    (
      (new-id (+ (var-get facility-count) u1))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (> volume u0) err-invalid-input)
    (map-set facilities
      { facility-id: new-id }
      {
        name: name,
        facility-type: facility-type,
        volume: volume,
        registered-at: stacks-block-height,
        active: true
      }
    )
    (var-set facility-count new-id)
    (ok new-id)
  )
)

;; Record CO2 decay test
(define-public (record-co2-test 
  (facility-id uint) 
  (initial-co2 uint) 
  (final-co2 uint) 
  (outdoor-co2 uint) 
  (duration-minutes uint) 
  (timestamp uint))
  (let
    (
      (facility (map-get? facilities { facility-id: facility-id }))
      (new-test-id (+ (var-get test-count) u1))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (is-some facility) err-facility-not-found)
    (asserts! (and (> initial-co2 final-co2) (> duration-minutes u0)) err-invalid-input)
    (map-set co2-decay-tests
      { test-id: new-test-id }
      {
        facility-id: facility-id,
        initial-co2: initial-co2,
        final-co2: final-co2,
        outdoor-co2: outdoor-co2,
        duration-minutes: duration-minutes,
        timestamp: timestamp,
        stacks-block-height: stacks-block-height
      }
    )
    (var-set test-count new-test-id)
    (ok new-test-id)
  )
)

;; Calculate ACH from CO2 decay test
;; ACH = -60 * ln((C_t - C_o) / (C_0 - C_o)) / t
;; Simplified: ACH approx 60 * (C_0 - C_t) / ((C_0 - C_o) * t)
(define-public (calculate-ach (test-id uint))
  (let
    (
      (test (map-get? co2-decay-tests { test-id: test-id }))
    )
    (asserts! (is-some test) err-test-not-found)
    (let
      (
        (test-data (unwrap-panic test))
        (initial (get initial-co2 test-data))
        (final (get final-co2 test-data))
        (outdoor (get outdoor-co2 test-data))
        (duration (get duration-minutes test-data))
        (facility-id (get facility-id test-data))
        (co2-drop (- initial final))
        (initial-delta (- initial outdoor))
        ;; ACH calculation (scaled by 100)
        (ach-rate (if (and (> initial-delta u0) (> duration u0))
          (/ (* (* co2-drop u60) u100) (* initial-delta duration))
          u0
        ))
      )
      (map-set ach-values
        { facility-id: facility-id }
        {
          ach-rate: ach-rate,
          test-id: test-id,
          calculated-at: stacks-block-height
        }
      )
      (ok ach-rate)
    )
  )
)

;; Set filter MERV rating
(define-public (set-filter-rating (facility-id uint) (merv-rating uint))
  (let
    (
      (facility (map-get? facilities { facility-id: facility-id }))
      (efficacy (unwrap! (get-merv-efficacy merv-rating) err-invalid-merv))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (is-some facility) err-facility-not-found)
    (asserts! (and (>= merv-rating u1) (<= merv-rating u16)) err-invalid-merv)
    (map-set filter-ratings
      { facility-id: facility-id }
      {
        merv-rating: merv-rating,
        efficacy: efficacy,
        installed-at: stacks-block-height,
        last-changed: stacks-block-height
      }
    )
    (ok efficacy)
  )
)

;; Update filter change timestamp
(define-public (update-filter-change (facility-id uint))
  (let
    (
      (filter (map-get? filter-ratings { facility-id: facility-id }))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (is-some filter) err-facility-not-found)
    (map-set filter-ratings
      { facility-id: facility-id }
      (merge (unwrap-panic filter) { last-changed: stacks-block-height })
    )
    (ok true)
  )
)

;; Calculate comprehensive ventilation score
;; Score = (ACH score * 0.6) + (Filter efficacy * 0.4)
(define-public (calculate-ventilation-score (facility-id uint))
  (let
    (
      (ach-data (map-get? ach-values { facility-id: facility-id }))
      (filter-data (map-get? filter-ratings { facility-id: facility-id }))
    )
    (asserts! (and (is-some ach-data) (is-some filter-data)) err-facility-not-found)
    (let
      (
        (ach-rate (get ach-rate (unwrap-panic ach-data)))
        (filter-efficacy (get efficacy (unwrap-panic filter-data)))
        (ach-score (unwrap! (calculate-ach-score ach-rate) err-invalid-input))
        (filter-score (/ (* filter-efficacy u40) u100))
        (ach-component (/ (* ach-score u60) u100))
        (total-score (+ ach-component filter-score))
      )
      (map-set ventilation-scores
        { facility-id: facility-id }
        {
          score: total-score,
          ach-component: ach-component,
          filter-component: filter-score,
          calculated-at: stacks-block-height
        }
      )
      (ok total-score)
    )
  )
)

;; Deactivate facility
(define-public (deactivate-facility (facility-id uint))
  (let
    (
      (facility (map-get? facilities { facility-id: facility-id }))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (is-some facility) err-facility-not-found)
    (map-set facilities
      { facility-id: facility-id }
      (merge (unwrap-panic facility) { active: false })
    )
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

;; title: ventilation-score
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


