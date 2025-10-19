;; title: route-optimizer
;; version: 1.0.0
;; summary: Smart contract for optimizing delivery routes and managing fleet operations
;; description: Provides route optimization, driver assignments, and performance tracking

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-route (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-route-exists (err u104))
(define-constant err-driver-busy (err u105))
(define-constant err-vehicle-busy (err u106))

;; data vars
(define-data-var next-route-id uint u1)
(define-data-var next-driver-id uint u1)
(define-data-var next-vehicle-id uint u1)

;; data maps
;; Route data structure
(define-map routes
  { route-id: uint }
  {
    origin: (string-ascii 100),
    destination: (string-ascii 100),
    waypoints: (list 10 (string-ascii 100)),
    distance-km: uint,
    estimated-time: uint,
    driver-id: uint,
    vehicle-id: uint,
    status: (string-ascii 20),
    priority: uint,
    created-by: principal,
    created-at: uint,
    completed-at: (optional uint),
    fuel-estimate: uint,
    efficiency-score: uint
  }
)

;; Driver data structure
(define-map drivers
  { driver-id: uint }
  {
    name: (string-ascii 50),
    license: (string-ascii 30),
    phone: (string-ascii 20),
    status: (string-ascii 20),
    current-route: (optional uint),
    total-routes: uint,
    rating: uint,
    created-by: principal,
    active: bool
  }
)

;; Vehicle data structure
(define-map vehicles
  { vehicle-id: uint }
  {
    plate-number: (string-ascii 20),
    model: (string-ascii 50),
    capacity: uint,
    fuel-type: (string-ascii 20),
    status: (string-ascii 20),
    current-route: (optional uint),
    mileage: uint,
    last-maintenance: uint,
    active: bool
  }
)

;; Route assignments for tracking
(define-map route-assignments
  { route-id: uint }
  {
    assigned-at: uint,
    assigned-by: principal,
    notes: (string-ascii 200)
  }
)

;; Performance metrics
(define-map route-performance
  { route-id: uint }
  {
    actual-time: uint,
    actual-distance: uint,
    fuel-consumed: uint,
    delays: uint,
    customer-rating: uint,
    completion-status: (string-ascii 20)
  }
)

;; Driver performance tracking
(define-map driver-metrics
  { driver-id: uint }
  {
    total-distance: uint,
    total-time: uint,
    completed-routes: uint,
    average-rating: uint,
    fuel-efficiency: uint,
    on-time-percentage: uint
  }
)

;; private functions
(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-valid-status (status (string-ascii 20)))
  (or 
    (is-eq status "pending")
    (is-eq status "assigned")
    (is-eq status "in-progress")
    (is-eq status "completed")
    (is-eq status "cancelled")
  )
)

(define-private (calculate-efficiency-score (distance uint) (time uint) (fuel uint))
  (if (> fuel u0)
    (/ (* distance u100) fuel)
    u0
  )
)

(define-private (update-driver-availability (driver-id uint) (route-id (optional uint)))
  (match (map-get? drivers { driver-id: driver-id })
    driver-data
    (map-set drivers
      { driver-id: driver-id }
      (merge driver-data { current-route: route-id })
    )
    false
  )
)

(define-private (update-vehicle-availability (vehicle-id uint) (route-id (optional uint)))
  (match (map-get? vehicles { vehicle-id: vehicle-id })
    vehicle-data
    (map-set vehicles
      { vehicle-id: vehicle-id }
      (merge vehicle-data { current-route: route-id })
    )
    false
  )
)

;; public functions

;; Register a new driver
(define-public (register-driver (name (string-ascii 50)) (license (string-ascii 30)) (phone (string-ascii 20)))
  (let ((driver-id (var-get next-driver-id)))
    (map-set drivers
      { driver-id: driver-id }
      {
        name: name,
        license: license,
        phone: phone,
        status: "available",
        current-route: none,
        total-routes: u0,
        rating: u5,
        created-by: tx-sender,
        active: true
      }
    )
    (var-set next-driver-id (+ driver-id u1))
    (ok driver-id)
  )
)

;; Register a new vehicle
(define-public (register-vehicle (plate (string-ascii 20)) (model (string-ascii 50)) (capacity uint) (fuel-type (string-ascii 20)))
  (let ((vehicle-id (var-get next-vehicle-id)))
    (map-set vehicles
      { vehicle-id: vehicle-id }
      {
        plate-number: plate,
        model: model,
        capacity: capacity,
        fuel-type: fuel-type,
        status: "available",
        current-route: none,
        mileage: u0,
        last-maintenance: block-height,
        active: true
      }
    )
    (var-set next-vehicle-id (+ vehicle-id u1))
    (ok vehicle-id)
  )
)

;; Create a new optimized route
(define-public (create-route 
    (origin (string-ascii 100))
    (destination (string-ascii 100))
    (waypoints (list 10 (string-ascii 100)))
    (distance uint)
    (estimated-time uint)
    (priority uint)
    (fuel-estimate uint)
  )
  (let ((route-id (var-get next-route-id)))
    (map-set routes
      { route-id: route-id }
      {
        origin: origin,
        destination: destination,
        waypoints: waypoints,
        distance-km: distance,
        estimated-time: estimated-time,
        driver-id: u0,
        vehicle-id: u0,
        status: "pending",
        priority: priority,
        created-by: tx-sender,
        created-at: block-height,
        completed-at: none,
        fuel-estimate: fuel-estimate,
        efficiency-score: u0
      }
    )
    (var-set next-route-id (+ route-id u1))
    (ok route-id)
  )
)

;; Assign driver and vehicle to route
(define-public (assign-route (route-id uint) (driver-id uint) (vehicle-id uint) (notes (string-ascii 200)))
  (let (
    (route-data (unwrap! (map-get? routes { route-id: route-id }) err-not-found))
    (driver-data (unwrap! (map-get? drivers { driver-id: driver-id }) err-not-found))
    (vehicle-data (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) err-not-found))
  )
    (asserts! (is-eq (get status route-data) "pending") err-invalid-route)
    (asserts! (is-none (get current-route driver-data)) err-driver-busy)
    (asserts! (is-none (get current-route vehicle-data)) err-vehicle-busy)
    
    ;; Update route with assignments
    (map-set routes
      { route-id: route-id }
      (merge route-data {
        driver-id: driver-id,
        vehicle-id: vehicle-id,
        status: "assigned"
      })
    )
    
    ;; Update driver and vehicle availability
    (update-driver-availability driver-id (some route-id))
    (update-vehicle-availability vehicle-id (some route-id))
    
    ;; Record assignment details
    (map-set route-assignments
      { route-id: route-id }
      {
        assigned-at: block-height,
        assigned-by: tx-sender,
        notes: notes
      }
    )
    
    (ok route-id)
  )
)

;; Start route execution
(define-public (start-route (route-id uint))
  (let ((route-data (unwrap! (map-get? routes { route-id: route-id }) err-not-found)))
    (asserts! (is-eq (get status route-data) "assigned") err-invalid-route)
    (asserts! (is-eq (get created-by route-data) tx-sender) err-unauthorized)
    
    (map-set routes
      { route-id: route-id }
      (merge route-data { status: "in-progress" })
    )
    
    (ok route-id)
  )
)

;; Complete route with performance data
(define-public (complete-route 
    (route-id uint)
    (actual-time uint)
    (actual-distance uint)
    (fuel-consumed uint)
    (delays uint)
    (customer-rating uint)
  )
  (let (
    (route-data (unwrap! (map-get? routes { route-id: route-id }) err-not-found))
    (driver-id (get driver-id route-data))
    (vehicle-id (get vehicle-id route-data))
    (efficiency-score (calculate-efficiency-score actual-distance actual-time fuel-consumed))
  )
    (asserts! (is-eq (get status route-data) "in-progress") err-invalid-route)
    
    ;; Update route completion
    (map-set routes
      { route-id: route-id }
      (merge route-data {
        status: "completed",
        completed-at: (some block-height),
        efficiency-score: efficiency-score
      })
    )
    
    ;; Record performance metrics
    (map-set route-performance
      { route-id: route-id }
      {
        actual-time: actual-time,
        actual-distance: actual-distance,
        fuel-consumed: fuel-consumed,
        delays: delays,
        customer-rating: customer-rating,
        completion-status: "success"
      }
    )
    
    ;; Update driver and vehicle availability
    (update-driver-availability driver-id none)
    (update-vehicle-availability vehicle-id none)
    
    ;; Update driver metrics
    (match (map-get? driver-metrics { driver-id: driver-id })
      existing-metrics
      (map-set driver-metrics
        { driver-id: driver-id }
        {
          total-distance: (+ (get total-distance existing-metrics) actual-distance),
          total-time: (+ (get total-time existing-metrics) actual-time),
          completed-routes: (+ (get completed-routes existing-metrics) u1),
          average-rating: (/ (+ (* (get average-rating existing-metrics) (get completed-routes existing-metrics)) customer-rating) (+ (get completed-routes existing-metrics) u1)),
          fuel-efficiency: efficiency-score,
          on-time-percentage: (if (is-eq delays u0) (+ (get on-time-percentage existing-metrics) u1) (get on-time-percentage existing-metrics))
        }
      )
      (map-set driver-metrics
        { driver-id: driver-id }
        {
          total-distance: actual-distance,
          total-time: actual-time,
          completed-routes: u1,
          average-rating: customer-rating,
          fuel-efficiency: efficiency-score,
          on-time-percentage: (if (is-eq delays u0) u100 u0)
        }
      )
    )
    
    (ok route-id)
  )
)

;; read only functions

;; Get route information
(define-read-only (get-route (route-id uint))
  (map-get? routes { route-id: route-id })
)

;; Get driver information
(define-read-only (get-driver (driver-id uint))
  (map-get? drivers { driver-id: driver-id })
)

;; Get vehicle information
(define-read-only (get-vehicle (vehicle-id uint))
  (map-get? vehicles { vehicle-id: vehicle-id })
)

;; Get route performance data
(define-read-only (get-route-performance (route-id uint))
  (map-get? route-performance { route-id: route-id })
)

;; Get driver metrics
(define-read-only (get-driver-metrics (driver-id uint))
  (map-get? driver-metrics { driver-id: driver-id })
)

;; Get next available IDs
(define-read-only (get-next-route-id)
  (var-get next-route-id)
)

(define-read-only (get-next-driver-id)
  (var-get next-driver-id)
)

(define-read-only (get-next-vehicle-id)
  (var-get next-vehicle-id)
)
