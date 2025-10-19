;; title: fuel-tracker
;; version: 1.0.0
;; summary: Smart contract for tracking fuel consumption and efficiency across fleet operations
;; description: Monitors real-time fuel consumption, tracks efficiency improvements, and manages fuel purchase records

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-data (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-vehicle-not-found (err u204))
(define-constant err-negative-consumption (err u205))
(define-constant err-invalid-vendor (err u206))

;; data vars
(define-data-var next-fuel-record-id uint u1)
(define-data-var next-vendor-id uint u1)
(define-data-var next-analysis-id uint u1)
(define-data-var total-fleet-consumption uint u0)
(define-data-var total-fuel-cost uint u0)

;; data maps
;; Fuel consumption records
(define-map fuel-records
  { record-id: uint }
  {
    vehicle-id: uint,
    route-id: (optional uint),
    fuel-consumed: uint,
    distance-traveled: uint,
    consumption-rate: uint,
    fuel-type: (string-ascii 20),
    cost: uint,
    timestamp: uint,
    recorded-by: principal,
    location: (string-ascii 100),
    odometer-reading: uint
  }
)

;; Vehicle fuel efficiency tracking
(define-map vehicle-fuel-efficiency
  { vehicle-id: uint }
  {
    total-fuel-consumed: uint,
    total-distance: uint,
    average-consumption-rate: uint,
    best-efficiency: uint,
    worst-efficiency: uint,
    last-updated: uint,
    efficiency-trend: (string-ascii 20),
    maintenance-due: bool
  }
)

;; Fuel vendors management
(define-map fuel-vendors
  { vendor-id: uint }
  {
    name: (string-ascii 50),
    location: (string-ascii 100),
    fuel-types: (list 5 (string-ascii 20)),
    price-per-liter: uint,
    rating: uint,
    total-purchases: uint,
    active: bool,
    registered-by: principal
  }
)

;; Fuel purchase transactions
(define-map fuel-purchases
  { purchase-id: uint }
  {
    vehicle-id: uint,
    vendor-id: uint,
    fuel-type: (string-ascii 20),
    quantity: uint,
    price-per-liter: uint,
    total-cost: uint,
    purchase-date: uint,
    driver-id: uint,
    receipt-hash: (optional (buff 32)),
    verified: bool
  }
)

;; Driver fuel efficiency tracking
(define-map driver-fuel-performance
  { driver-id: uint }
  {
    total-fuel-used: uint,
    total-distance-driven: uint,
    average-efficiency: uint,
    efficiency-rating: uint,
    improvement-percentage: uint,
    eco-driving-score: uint,
    last-updated: uint
  }
)

;; Fuel efficiency analysis reports
(define-map efficiency-analysis
  { analysis-id: uint }
  {
    analysis-date: uint,
    period-start: uint,
    period-end: uint,
    vehicle-count: uint,
    total-consumption: uint,
    average-efficiency: uint,
    cost-savings-identified: uint,
    recommendations: (string-ascii 500),
    analyst: principal
  }
)

;; Fleet-wide fuel targets and goals
(define-map fuel-targets
  { target-id: uint }
  {
    target-efficiency: uint,
    target-period: uint,
    current-efficiency: uint,
    progress-percentage: uint,
    target-cost-reduction: uint,
    actual-cost-reduction: uint,
    set-by: principal,
    active: bool
  }
)

;; private functions
(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (calculate-consumption-rate (fuel-consumed uint) (distance uint))
  (if (> distance u0)
    (/ (* fuel-consumed u100) distance)
    u0
  )
)

(define-private (calculate-efficiency-score (consumption-rate uint))
  (if (<= consumption-rate u700)  ;; 7L/100km is excellent
    u100
    (if (<= consumption-rate u900)  ;; 9L/100km is good
      u80
      (if (<= consumption-rate u1200)  ;; 12L/100km is average
        u60
        u40  ;; Above 12L/100km is poor
      )
    )
  )
)

(define-private (update-fleet-totals (fuel-amount uint) (cost uint))
  (begin
    (var-set total-fleet-consumption (+ (var-get total-fleet-consumption) fuel-amount))
    (var-set total-fuel-cost (+ (var-get total-fuel-cost) cost))
    true
  )
)

(define-private (calculate-trend (current-efficiency uint) (previous-efficiency uint))
  (if (> current-efficiency previous-efficiency)
    "improving"
    (if (< current-efficiency previous-efficiency)
      "declining"
      "stable"
    )
  )
)

;; public functions

;; Register a new fuel vendor
(define-public (register-vendor 
    (name (string-ascii 50))
    (location (string-ascii 100))
    (fuel-types (list 5 (string-ascii 20)))
    (price-per-liter uint)
  )
  (let ((vendor-id (var-get next-vendor-id)))
    (map-set fuel-vendors
      { vendor-id: vendor-id }
      {
        name: name,
        location: location,
        fuel-types: fuel-types,
        price-per-liter: price-per-liter,
        rating: u5,
        total-purchases: u0,
        active: true,
        registered-by: tx-sender
      }
    )
    (var-set next-vendor-id (+ vendor-id u1))
    (ok vendor-id)
  )
)

;; Record fuel consumption for a vehicle
(define-public (record-fuel-consumption
    (vehicle-id uint)
    (route-id (optional uint))
    (fuel-consumed uint)
    (distance-traveled uint)
    (fuel-type (string-ascii 20))
    (cost uint)
    (location (string-ascii 100))
    (odometer-reading uint)
  )
  (let (
    (record-id (var-get next-fuel-record-id))
    (consumption-rate (calculate-consumption-rate fuel-consumed distance-traveled))
  )
    (asserts! (> fuel-consumed u0) err-negative-consumption)
    (asserts! (> distance-traveled u0) err-invalid-data)
    
    ;; Create fuel consumption record
    (map-set fuel-records
      { record-id: record-id }
      {
        vehicle-id: vehicle-id,
        route-id: route-id,
        fuel-consumed: fuel-consumed,
        distance-traveled: distance-traveled,
        consumption-rate: consumption-rate,
        fuel-type: fuel-type,
        cost: cost,
        timestamp: block-height,
        recorded-by: tx-sender,
        location: location,
        odometer-reading: odometer-reading
      }
    )
    
    ;; Update vehicle efficiency tracking
    (match (map-get? vehicle-fuel-efficiency { vehicle-id: vehicle-id })
      existing-data
      (let (
        (new-total-fuel (+ (get total-fuel-consumed existing-data) fuel-consumed))
        (new-total-distance (+ (get total-distance existing-data) distance-traveled))
        (new-avg-rate (calculate-consumption-rate new-total-fuel new-total-distance))
        (trend (calculate-trend consumption-rate (get average-consumption-rate existing-data)))
      )
        (map-set vehicle-fuel-efficiency
          { vehicle-id: vehicle-id }
          {
            total-fuel-consumed: new-total-fuel,
            total-distance: new-total-distance,
            average-consumption-rate: new-avg-rate,
            best-efficiency: (if (< consumption-rate (get best-efficiency existing-data))
                              consumption-rate
                              (get best-efficiency existing-data)),
            worst-efficiency: (if (> consumption-rate (get worst-efficiency existing-data))
                               consumption-rate
                               (get worst-efficiency existing-data)),
            last-updated: block-height,
            efficiency-trend: trend,
            maintenance-due: (> consumption-rate u1500)  ;; Flag if consumption > 15L/100km
          }
        )
      )
      ;; First record for this vehicle
      (map-set vehicle-fuel-efficiency
        { vehicle-id: vehicle-id }
        {
          total-fuel-consumed: fuel-consumed,
          total-distance: distance-traveled,
          average-consumption-rate: consumption-rate,
          best-efficiency: consumption-rate,
          worst-efficiency: consumption-rate,
          last-updated: block-height,
          efficiency-trend: "stable",
          maintenance-due: (> consumption-rate u1500)
        }
      )
    )
    
    ;; Update fleet totals
    (update-fleet-totals fuel-consumed cost)
    
    (var-set next-fuel-record-id (+ record-id u1))
    (ok record-id)
  )
)

;; Record fuel purchase transaction
(define-public (record-fuel-purchase
    (vehicle-id uint)
    (vendor-id uint)
    (fuel-type (string-ascii 20))
    (quantity uint)
    (price-per-liter uint)
    (driver-id uint)
    (receipt-hash (optional (buff 32)))
  )
  (let (
    (purchase-id (var-get next-fuel-record-id))
    (total-cost (* quantity price-per-liter))
    (vendor-data (unwrap! (map-get? fuel-vendors { vendor-id: vendor-id }) err-invalid-vendor))
  )
    (asserts! (> quantity u0) err-invalid-data)
    (asserts! (> price-per-liter u0) err-invalid-data)
    
    (map-set fuel-purchases
      { purchase-id: purchase-id }
      {
        vehicle-id: vehicle-id,
        vendor-id: vendor-id,
        fuel-type: fuel-type,
        quantity: quantity,
        price-per-liter: price-per-liter,
        total-cost: total-cost,
        purchase-date: block-height,
        driver-id: driver-id,
        receipt-hash: receipt-hash,
        verified: false
      }
    )
    
    ;; Update vendor statistics
    (map-set fuel-vendors
      { vendor-id: vendor-id }
      (merge vendor-data {
        total-purchases: (+ (get total-purchases vendor-data) u1)
      })
    )
    
    (var-set next-fuel-record-id (+ purchase-id u1))
    (ok purchase-id)
  )
)

;; Update driver fuel performance
(define-public (update-driver-performance
    (driver-id uint)
    (fuel-used uint)
    (distance-driven uint)
    (eco-score uint)
  )
  (let ((efficiency (calculate-consumption-rate fuel-used distance-driven)))
    (match (map-get? driver-fuel-performance { driver-id: driver-id })
      existing-data
      (let (
        (new-total-fuel (+ (get total-fuel-used existing-data) fuel-used))
        (new-total-distance (+ (get total-distance-driven existing-data) distance-driven))
        (new-avg-efficiency (calculate-consumption-rate new-total-fuel new-total-distance))
        (old-efficiency (get average-efficiency existing-data))
        (improvement (if (< new-avg-efficiency old-efficiency)
                      (/ (* (- old-efficiency new-avg-efficiency) u100) old-efficiency)
                      u0))
      )
        (map-set driver-fuel-performance
          { driver-id: driver-id }
          {
            total-fuel-used: new-total-fuel,
            total-distance-driven: new-total-distance,
            average-efficiency: new-avg-efficiency,
            efficiency-rating: (calculate-efficiency-score new-avg-efficiency),
            improvement-percentage: improvement,
            eco-driving-score: eco-score,
            last-updated: block-height
          }
        )
      )
      ;; First record for this driver
      (map-set driver-fuel-performance
        { driver-id: driver-id }
        {
          total-fuel-used: fuel-used,
          total-distance-driven: distance-driven,
          average-efficiency: efficiency,
          efficiency-rating: (calculate-efficiency-score efficiency),
          improvement-percentage: u0,
          eco-driving-score: eco-score,
          last-updated: block-height
        }
      )
    )
    (ok driver-id)
  )
)

;; Generate efficiency analysis report
(define-public (generate-efficiency-analysis
    (period-start uint)
    (period-end uint)
    (vehicle-count uint)
    (recommendations (string-ascii 500))
  )
  (let (
    (analysis-id (var-get next-analysis-id))
    (fleet-consumption (var-get total-fleet-consumption))
    (average-efficiency (if (> vehicle-count u0)
                         (/ fleet-consumption vehicle-count)
                         u0))
  )
    (asserts! (is-owner) err-owner-only)
    (asserts! (< period-start period-end) err-invalid-data)
    
    (map-set efficiency-analysis
      { analysis-id: analysis-id }
      {
        analysis-date: block-height,
        period-start: period-start,
        period-end: period-end,
        vehicle-count: vehicle-count,
        total-consumption: fleet-consumption,
        average-efficiency: average-efficiency,
        cost-savings-identified: u0,  ;; To be calculated
        recommendations: recommendations,
        analyst: tx-sender
      }
    )
    
    (var-set next-analysis-id (+ analysis-id u1))
    (ok analysis-id)
  )
)

;; read only functions

;; Get fuel record
(define-read-only (get-fuel-record (record-id uint))
  (map-get? fuel-records { record-id: record-id })
)

;; Get vehicle fuel efficiency data
(define-read-only (get-vehicle-efficiency (vehicle-id uint))
  (map-get? vehicle-fuel-efficiency { vehicle-id: vehicle-id })
)

;; Get vendor information
(define-read-only (get-vendor (vendor-id uint))
  (map-get? fuel-vendors { vendor-id: vendor-id })
)

;; Get fuel purchase record
(define-read-only (get-fuel-purchase (purchase-id uint))
  (map-get? fuel-purchases { purchase-id: purchase-id })
)

;; Get driver fuel performance
(define-read-only (get-driver-performance (driver-id uint))
  (map-get? driver-fuel-performance { driver-id: driver-id })
)

;; Get efficiency analysis report
(define-read-only (get-efficiency-analysis (analysis-id uint))
  (map-get? efficiency-analysis { analysis-id: analysis-id })
)

;; Get fleet totals
(define-read-only (get-fleet-consumption-total)
  (var-get total-fleet-consumption)
)

(define-read-only (get-fleet-cost-total)
  (var-get total-fuel-cost)
)

;; Get next available IDs
(define-read-only (get-next-fuel-record-id)
  (var-get next-fuel-record-id)
)

(define-read-only (get-next-vendor-id)
  (var-get next-vendor-id)
)

(define-read-only (get-next-analysis-id)
  (var-get next-analysis-id)
)
