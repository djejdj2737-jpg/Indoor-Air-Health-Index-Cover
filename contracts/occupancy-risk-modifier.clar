;; Occupancy Risk Modifier Contract
;; Applies exposure weighting based on occupancy profiles and vulnerable groups

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-invalid-input (err u301))
(define-constant err-facility-not-found (err u302))
(define-constant err-profile-not-found (err u303))
(define-constant err-invalid-percentage (err u304))

;; Vulnerability multipliers (scaled by 100)
(define-constant child-multiplier u150)        ;; 1.5x risk for children
(define-constant elderly-multiplier u140)      ;; 1.4x risk for elderly
(define-constant immunocompromised-multiplier u180)  ;; 1.8x risk
(define-constant healthy-adult-multiplier u100) ;; 1.0x baseline

;; Occupancy density risk factors (scaled by 100)
(define-constant low-density u80)     ;; <0.1 people/m2
(define-constant medium-density u100) ;; 0.1-0.3 people/m2
(define-constant high-density u130)   ;; >0.3 people/m2

;; Duration risk multipliers (scaled by 100)
(define-constant short-exposure u90)   ;; <2 hours
(define-constant medium-exposure u110) ;; 2-6 hours
(define-constant long-exposure u140)   ;; >6 hours

;; Data Variables
(define-data-var admin principal contract-owner)
(define-data-var facility-count uint u0)
(define-data-var profile-count uint u0)

;; Data Maps
;; Facility occupancy information
(define-map facility-occupancy
  { facility-id: uint }
  {
    facility-name: (string-ascii 100),
    total-capacity: uint,
    area-sqm: uint,
    typical-occupancy: uint,
    registered-at: uint
  }
)

;; Population composition (percentages scaled by 100)
(define-map population-profiles
  { facility-id: uint }
  {
    children-pct: uint,
    elderly-pct: uint,
    immunocompromised-pct: uint,
    healthy-adults-pct: uint,
    last-updated: uint
  }
)

;; Occupancy schedules
(define-map occupancy-schedules
  { facility-id: uint }
  {
    avg-daily-hours: uint,
    peak-occupancy-pct: uint,
    schedule-type: (string-ascii 50),
    last-updated: uint
  }
)

;; Calculated risk modifiers (composite value scaled by 100)
(define-map risk-modifiers
  { facility-id: uint }
  {
    vulnerability-score: uint,
    density-score: uint,
    duration-score: uint,
    composite-modifier: uint,
    calculated-at: uint
  }
)

;; Read-only functions
(define-read-only (get-facility-occupancy (facility-id uint))
  (map-get? facility-occupancy { facility-id: facility-id })
)

(define-read-only (get-population-profile (facility-id uint))
  (map-get? population-profiles { facility-id: facility-id })
)

(define-read-only (get-occupancy-schedule (facility-id uint))
  (map-get? occupancy-schedules { facility-id: facility-id })
)

(define-read-only (get-risk-modifier (facility-id uint))
  (map-get? risk-modifiers { facility-id: facility-id })
)

(define-read-only (get-facility-count)
  (ok (var-get facility-count))
)

;; Calculate occupancy density risk factor
(define-read-only (calculate-density-risk (facility-id uint))
  (let
    (
      (occupancy-data (map-get? facility-occupancy { facility-id: facility-id }))
    )
    (match occupancy-data
      data
        (let
          (
            (people (get typical-occupancy data))
            (area (get area-sqm data))
            (density (if (> area u0) (/ (* people u100) area) u0))
          )
          (if (< density u10)
            (ok low-density)
            (if (<= density u30)
              (ok medium-density)
              (ok high-density)
            )
          )
        )
      (err err-facility-not-found)
    )
  )
)

;; Calculate vulnerability-weighted risk
(define-read-only (calculate-vulnerability-risk (facility-id uint))
  (let
    (
      (profile (map-get? population-profiles { facility-id: facility-id }))
    )
    (match profile
      data
        (let
          (
            (children-risk (/ (* (get children-pct data) child-multiplier) u10000))
            (elderly-risk (/ (* (get elderly-pct data) elderly-multiplier) u10000))
            (immuno-risk (/ (* (get immunocompromised-pct data) immunocompromised-multiplier) u10000))
            (adult-risk (/ (* (get healthy-adults-pct data) healthy-adult-multiplier) u10000))
            (total-risk (+ (+ children-risk elderly-risk) (+ immuno-risk adult-risk)))
          )
          (ok total-risk)
        )
      (err err-profile-not-found)
    )
  )
)

;; Calculate duration risk factor
(define-read-only (calculate-duration-risk (facility-id uint))
  (let
    (
      (schedule (map-get? occupancy-schedules { facility-id: facility-id }))
    )
    (match schedule
      data
        (let
          (
            (hours (get avg-daily-hours data))
          )
          (if (< hours u2)
            (ok short-exposure)
            (if (<= hours u6)
              (ok medium-exposure)
              (ok long-exposure)
            )
          )
        )
      (err err-facility-not-found)
    )
  )
)

;; Public functions
;; Register facility occupancy information
(define-public (register-facility-occupancy 
  (facility-name (string-ascii 100))
  (total-capacity uint)
  (area-sqm uint)
  (typical-occupancy uint))
  (let
    (
      (new-id (+ (var-get facility-count) u1))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (and (> total-capacity u0) (> area-sqm u0)) err-invalid-input)
    (asserts! (<= typical-occupancy total-capacity) err-invalid-input)
    (map-set facility-occupancy
      { facility-id: new-id }
      {
        facility-name: facility-name,
        total-capacity: total-capacity,
        area-sqm: area-sqm,
        typical-occupancy: typical-occupancy,
        registered-at: stacks-block-height
      }
    )
    (var-set facility-count new-id)
    (ok new-id)
  )
)

;; Set population profile
(define-public (set-population-profile
  (facility-id uint)
  (children-pct uint)
  (elderly-pct uint)
  (immunocompromised-pct uint)
  (healthy-adults-pct uint))
  (let
    (
      (facility (map-get? facility-occupancy { facility-id: facility-id }))
      (total-pct (+ (+ children-pct elderly-pct) (+ immunocompromised-pct healthy-adults-pct)))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (is-some facility) err-facility-not-found)
    (asserts! (is-eq total-pct u10000) err-invalid-percentage)
    (map-set population-profiles
      { facility-id: facility-id }
      {
        children-pct: children-pct,
        elderly-pct: elderly-pct,
        immunocompromised-pct: immunocompromised-pct,
        healthy-adults-pct: healthy-adults-pct,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Set occupancy schedule
(define-public (set-occupancy-schedule
  (facility-id uint)
  (avg-daily-hours uint)
  (peak-occupancy-pct uint)
  (schedule-type (string-ascii 50)))
  (let
    (
      (facility (map-get? facility-occupancy { facility-id: facility-id }))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (is-some facility) err-facility-not-found)
    (asserts! (and (<= avg-daily-hours u24) (<= peak-occupancy-pct u10000)) err-invalid-input)
    (map-set occupancy-schedules
      { facility-id: facility-id }
      {
        avg-daily-hours: avg-daily-hours,
        peak-occupancy-pct: peak-occupancy-pct,
        schedule-type: schedule-type,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Calculate composite risk modifier
;; Composite = vulnerability * density * duration / 10000
(define-public (calculate-composite-risk (facility-id uint))
  (let
    (
      (vulnerability (unwrap! (calculate-vulnerability-risk facility-id) err-profile-not-found))
      (density (unwrap! (calculate-density-risk facility-id) err-facility-not-found))
      (duration (unwrap! (calculate-duration-risk facility-id) err-facility-not-found))
      (composite (/ (* (* vulnerability density) duration) u1000000))
    )
    (map-set risk-modifiers
      { facility-id: facility-id }
      {
        vulnerability-score: vulnerability,
        density-score: density,
        duration-score: duration,
        composite-modifier: composite,
        calculated-at: stacks-block-height
      }
    )
    (ok composite)
  )
)

;; Update typical occupancy
(define-public (update-typical-occupancy (facility-id uint) (new-occupancy uint))
  (let
    (
      (facility (map-get? facility-occupancy { facility-id: facility-id }))
    )
    (asserts! (is-eq tx-sender (var-get admin)) err-owner-only)
    (asserts! (is-some facility) err-facility-not-found)
    (let
      (
        (capacity (get total-capacity (unwrap-panic facility)))
      )
      (asserts! (<= new-occupancy capacity) err-invalid-input)
      (map-set facility-occupancy
        { facility-id: facility-id }
        (merge (unwrap-panic facility) { typical-occupancy: new-occupancy })
      )
      (ok true)
    )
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

;; title: occupancy-risk-modifier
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


