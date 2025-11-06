;; Indoor-Outdoor Delta Oracle Contract
;; Integrates IoT CO2 and PM2.5 sensor data to calculate infiltration and filtration efficacy

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-sensor (err u101))
(define-constant err-invalid-reading (err u102))
(define-constant err-sensor-not-found (err u103))
(define-constant err-stale-data (err u104))

;; Maximum age for sensor data (in blocks, ~24 hours = 144 blocks)
(define-constant max-data-age u144)

;; Data Variables
(define-data-var oracle-admin principal contract-owner)
(define-data-var sensor-count uint u0)

;; Data Maps
;; Sensor registry
(define-map sensors
  { sensor-id: uint }
  {
    location: (string-ascii 100),
    sensor-type: (string-ascii 20),
    active: bool,
    registered-at: uint
  }
)

;; CO2 readings (in ppm)
(define-map co2-readings
  { sensor-id: uint }
  {
    indoor-co2: uint,
    outdoor-co2: uint,
    timestamp: uint,
    stacks-block-height: uint
  }
)

;; PM2.5 readings (in ug/m3)
(define-map pm25-readings
  { sensor-id: uint }
  {
    indoor-pm25: uint,
    outdoor-pm25: uint,
    timestamp: uint,
    stacks-block-height: uint
  }
)

;; Infiltration rates (percentage, scaled by 100)
(define-map infiltration-rates
  { sensor-id: uint }
  {
    rate: uint,
    calculated-at: uint
  }
)

;; Filtration efficacy (percentage, scaled by 100)
(define-map filtration-efficacy
  { sensor-id: uint }
  {
    efficacy: uint,
    calculated-at: uint
  }
)

;; Read-only functions
(define-read-only (get-sensor-info (sensor-id uint))
  (map-get? sensors { sensor-id: sensor-id })
)

(define-read-only (get-co2-reading (sensor-id uint))
  (map-get? co2-readings { sensor-id: sensor-id })
)

(define-read-only (get-pm25-reading (sensor-id uint))
  (map-get? pm25-readings { sensor-id: sensor-id })
)

(define-read-only (get-infiltration-rate (sensor-id uint))
  (map-get? infiltration-rates { sensor-id: sensor-id })
)

(define-read-only (get-filtration-efficacy (sensor-id uint))
  (map-get? filtration-efficacy { sensor-id: sensor-id })
)

(define-read-only (get-sensor-count)
  (ok (var-get sensor-count))
)

(define-read-only (is-data-fresh (sensor-id uint))
  (let
    (
      (reading (map-get? pm25-readings { sensor-id: sensor-id }))
    )
    (match reading
      data-record
        (ok (< (- stacks-block-height (get stacks-block-height data-record)) max-data-age))
      (err err-sensor-not-found)
    )
  )
)

;; Calculate indoor-outdoor delta for PM2.5
(define-read-only (calculate-pm25-delta (sensor-id uint))
  (let
    (
      (reading (map-get? pm25-readings { sensor-id: sensor-id }))
    )
    (match reading
      data-record
        (if (>= (get indoor-pm25 data-record) (get outdoor-pm25 data-record))
          (ok (- (get indoor-pm25 data-record) (get outdoor-pm25 data-record)))
          (ok u0)
        )
      (err err-sensor-not-found)
    )
  )
)

;; Calculate indoor-outdoor delta for CO2
(define-read-only (calculate-co2-delta (sensor-id uint))
  (let
    (
      (reading (map-get? co2-readings { sensor-id: sensor-id }))
    )
    (match reading
      data-record
        (if (>= (get indoor-co2 data-record) (get outdoor-co2 data-record))
          (ok (- (get indoor-co2 data-record) (get outdoor-co2 data-record)))
          (ok u0)
        )
      (err err-sensor-not-found)
    )
  )
)

;; Public functions
;; Register a new sensor
(define-public (register-sensor (location (string-ascii 100)) (sensor-type (string-ascii 20)))
  (let
    (
      (new-id (+ (var-get sensor-count) u1))
    )
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-owner-only)
    (map-set sensors
      { sensor-id: new-id }
      {
        location: location,
        sensor-type: sensor-type,
        active: true,
        registered-at: stacks-block-height
      }
    )
    (var-set sensor-count new-id)
    (ok new-id)
  )
)

;; Update CO2 readings
(define-public (update-co2-reading (sensor-id uint) (indoor-co2 uint) (outdoor-co2 uint) (timestamp uint))
  (let
    (
      (sensor (map-get? sensors { sensor-id: sensor-id }))
    )
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-owner-only)
    (asserts! (is-some sensor) err-sensor-not-found)
    (asserts! (and (> indoor-co2 u0) (> outdoor-co2 u0)) err-invalid-reading)
    (map-set co2-readings
      { sensor-id: sensor-id }
      {
        indoor-co2: indoor-co2,
        outdoor-co2: outdoor-co2,
        timestamp: timestamp,
        stacks-block-height: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Update PM2.5 readings
(define-public (update-pm25-reading (sensor-id uint) (indoor-pm25 uint) (outdoor-pm25 uint) (timestamp uint))
  (let
    (
      (sensor (map-get? sensors { sensor-id: sensor-id }))
    )
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-owner-only)
    (asserts! (is-some sensor) err-sensor-not-found)
    (map-set pm25-readings
      { sensor-id: sensor-id }
      {
        indoor-pm25: indoor-pm25,
        outdoor-pm25: outdoor-pm25,
        timestamp: timestamp,
        stacks-block-height: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Calculate and store infiltration rate
;; Rate is estimated from PM2.5 differential (scaled by 100 for precision)
(define-public (calculate-infiltration (sensor-id uint))
  (let
    (
      (pm-reading (map-get? pm25-readings { sensor-id: sensor-id }))
    )
    (asserts! (is-some pm-reading) err-sensor-not-found)
    (let
      (
        (indoor (get indoor-pm25 (unwrap-panic pm-reading)))
        (outdoor (get outdoor-pm25 (unwrap-panic pm-reading)))
        (infiltration-rate (if (> outdoor u0)
          (/ (* indoor u10000) outdoor)
          u0
        ))
      )
      (map-set infiltration-rates
        { sensor-id: sensor-id }
        {
          rate: infiltration-rate,
          calculated-at: stacks-block-height
        }
      )
      (ok infiltration-rate)
    )
  )
)

;; Calculate and store filtration efficacy
;; Efficacy = (1 - indoor/outdoor) * 100, scaled by 100
(define-public (calculate-filtration (sensor-id uint))
  (let
    (
      (pm-reading (map-get? pm25-readings { sensor-id: sensor-id }))
    )
    (asserts! (is-some pm-reading) err-sensor-not-found)
    (let
      (
        (indoor (get indoor-pm25 (unwrap-panic pm-reading)))
        (outdoor (get outdoor-pm25 (unwrap-panic pm-reading)))
        (efficacy (if (and (> outdoor u0) (< indoor outdoor))
          (/ (* (- outdoor indoor) u10000) outdoor)
          u0
        ))
      )
      (map-set filtration-efficacy
        { sensor-id: sensor-id }
        {
          efficacy: efficacy,
          calculated-at: stacks-block-height
        }
      )
      (ok efficacy)
    )
  )
)

;; Deactivate a sensor
(define-public (deactivate-sensor (sensor-id uint))
  (let
    (
      (sensor (map-get? sensors { sensor-id: sensor-id }))
    )
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-owner-only)
    (asserts! (is-some sensor) err-sensor-not-found)
    (map-set sensors
      { sensor-id: sensor-id }
      (merge (unwrap-panic sensor) { active: false })
    )
    (ok true)
  )
)

;; Update oracle admin
(define-public (set-oracle-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-admin)) err-owner-only)
    (var-set oracle-admin new-admin)
    (ok true)
  )
)

;; title: indoor-outdoor-delta-oracle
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


