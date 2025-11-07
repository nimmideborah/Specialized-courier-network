;; Specialized Courier Network - Medical Logistics Platform
;; A comprehensive smart contract for coordinating urgent delivery of organs, blood products,
;; and time-sensitive medical specimens with real-time tracking and chain of custody

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-already-assigned (err u104))
(define-constant err-not-assigned (err u105))
(define-constant err-invalid-priority (err u106))
(define-constant err-delivery-complete (err u107))
(define-constant err-temperature-violation (err u108))

;; Priority Levels
(define-constant priority-routine u1)
(define-constant priority-urgent u2)
(define-constant priority-emergency u3)
(define-constant priority-critical u4)
(define-constant priority-life-threatening u5)

;; Delivery Status
(define-constant status-created u1)
(define-constant status-assigned u2)
(define-constant status-in-transit u3)
(define-constant status-delivered u4)
(define-constant status-cancelled u5)

;; Data Variables
(define-data-var delivery-id-nonce uint u0)
(define-data-var checkpoint-id-nonce uint u0)
(define-data-var route-id-nonce uint u0)
(define-data-var total-deliveries uint u0)
(define-data-var total-couriers uint u0)
(define-data-var completed-deliveries uint u0)

;; Data Maps

;; Delivery Records
(define-map deliveries
  { delivery-id: uint }
  {
    cargo-type: (string-ascii 100),
    origin: (string-ascii 150),
    destination: (string-ascii 150),
    priority-level: uint,
    temperature-requirement: (string-ascii 50),
    deadline: uint,
    status: uint,
    created-by: principal,
    created-at: uint,
    assigned-courier: (optional principal),
    completed-at: (optional uint),
    is-active: bool
  }
)

;; Courier Information
(define-map couriers
  { courier: principal }
  {
    name: (string-ascii 100),
    certification: (string-ascii 100),
    is-certified: bool,
    current-location: (string-ascii 100),
    is-available: bool,
    total-deliveries: uint,
    successful-deliveries: uint,
    registered-at: uint,
    registered-by: principal
  }
)

;; Tracking Checkpoints
(define-map tracking-checkpoints
  { delivery-id: uint, checkpoint-id: uint }
  {
    location: (string-ascii 100),
    temperature: (string-ascii 20),
    timestamp: uint,
    recorded-by: principal,
    notes: (string-ascii 200),
    custody-transferred: bool,
    transfer-to: (optional principal)
  }
)

;; Route Information
(define-map routes
  { route-id: uint }
  {
    delivery-id: uint,
    origin: (string-ascii 150),
    destination: (string-ascii 150),
    waypoints: (string-ascii 300),
    estimated-time: uint,
    actual-time: (optional uint),
    distance: uint,
    optimized: bool
  }
)

;; Temperature Logs
(define-map temperature-logs
  { delivery-id: uint, log-id: uint }
  {
    temperature: (string-ascii 20),
    timestamp: uint,
    location: (string-ascii 100),
    within-range: bool,
    alert-triggered: bool,
    recorded-by: principal
  }
)

;; Delivery Assignments
(define-map delivery-assignments
  { delivery-id: uint }
  {
    courier: principal,
    assigned-at: uint,
    assigned-by: principal,
    accepted-at: (optional uint),
    pickup-time: (optional uint),
    estimated-arrival: uint
  }
)

;; Chain of Custody Records
(define-map custody-chain
  { delivery-id: uint, transfer-id: uint }
  {
    from-party: principal,
    to-party: principal,
    transfer-time: uint,
    location: (string-ascii 100),
    verification-signature: (string-ascii 100),
    witnesses: (string-ascii 200)
  }
)

;; Checkpoint Counter per Delivery
(define-map checkpoint-counter
  { delivery-id: uint }
  { count: uint }
)

;; Temperature Log Counter per Delivery
(define-map temp-log-counter
  { delivery-id: uint }
  { count: uint }
)

;; Custody Transfer Counter per Delivery
(define-map custody-counter
  { delivery-id: uint }
  { count: uint }
)

;; Private Functions

(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-courier-registered (courier principal))
  (is-some (map-get? couriers { courier: courier }))
)

(define-private (is-courier-certified (courier principal))
  (match (map-get? couriers { courier: courier })
    courier-info (get is-certified courier-info)
    false
  )
)

(define-private (increment-checkpoint-counter (delivery-id uint))
  (let
    (
      (current-count (default-to { count: u0 } 
        (map-get? checkpoint-counter { delivery-id: delivery-id })))
    )
    (map-set checkpoint-counter
      { delivery-id: delivery-id }
      { count: (+ (get count current-count) u1) }
    )
    (get count current-count)
  )
)

(define-private (increment-temp-log-counter (delivery-id uint))
  (let
    (
      (current-count (default-to { count: u0 } 
        (map-get? temp-log-counter { delivery-id: delivery-id })))
    )
    (map-set temp-log-counter
      { delivery-id: delivery-id }
      { count: (+ (get count current-count) u1) }
    )
    (get count current-count)
  )
)

(define-private (increment-custody-counter (delivery-id uint))
  (let
    (
      (current-count (default-to { count: u0 } 
        (map-get? custody-counter { delivery-id: delivery-id })))
    )
    (map-set custody-counter
      { delivery-id: delivery-id }
      { count: (+ (get count current-count) u1) }
    )
    (get count current-count)
  )
)

;; Public Functions

;; Register a new courier in the system
(define-public (register-courier
  (name (string-ascii 100))
  (certification (string-ascii 100))
  (is-certified bool)
  (current-location (string-ascii 100))
)
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    
    (map-set couriers
      { courier: tx-sender }
      {
        name: name,
        certification: certification,
        is-certified: is-certified,
        current-location: current-location,
        is-available: true,
        total-deliveries: u0,
        successful-deliveries: u0,
        registered-at: block-height,
        registered-by: contract-owner
      }
    )
    
    (var-set total-couriers (+ (var-get total-couriers) u1))
    (ok true)
  )
)

;; Create a new delivery request
(define-public (create-delivery
  (cargo-type (string-ascii 100))
  (origin (string-ascii 150))
  (destination (string-ascii 150))
  (priority-level uint)
  (temperature-requirement (string-ascii 50))
  (deadline uint)
)
  (let
    (
      (new-id (+ (var-get delivery-id-nonce) u1))
    )
    (asserts! (and (>= priority-level priority-routine) 
                   (<= priority-level priority-life-threatening)) 
              err-invalid-priority)
    
    (map-set deliveries
      { delivery-id: new-id }
      {
        cargo-type: cargo-type,
        origin: origin,
        destination: destination,
        priority-level: priority-level,
        temperature-requirement: temperature-requirement,
        deadline: deadline,
        status: status-created,
        created-by: tx-sender,
        created-at: block-height,
        assigned-courier: none,
        completed-at: none,
        is-active: true
      }
    )
    
    (var-set delivery-id-nonce new-id)
    (var-set total-deliveries (+ (var-get total-deliveries) u1))
    (ok new-id)
  )
)

;; Assign a courier to a delivery
(define-public (assign-courier
  (delivery-id uint)
  (courier principal)
)
  (let
    (
      (delivery (unwrap! (map-get? deliveries { delivery-id: delivery-id }) err-not-found))
      (courier-info (unwrap! (map-get? couriers { courier: courier }) err-not-found))
    )
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (is-none (get assigned-courier delivery)) err-already-assigned)
    (asserts! (get is-certified courier-info) err-unauthorized)
    (asserts! (get is-available courier-info) err-unauthorized)
    (asserts! (is-eq (get status delivery) status-created) err-invalid-status)
    
    (map-set deliveries
      { delivery-id: delivery-id }
      (merge delivery {
        assigned-courier: (some courier),
        status: status-assigned
      })
    )
    
    (map-set delivery-assignments
      { delivery-id: delivery-id }
      {
        courier: courier,
        assigned-at: block-height,
        assigned-by: tx-sender,
        accepted-at: none,
        pickup-time: none,
        estimated-arrival: (+ block-height (get deadline delivery))
      }
    )
    
    (map-set couriers
      { courier: courier }
      (merge courier-info {
        is-available: false,
        total-deliveries: (+ (get total-deliveries courier-info) u1)
      })
    )
    
    (ok true)
  )
)

;; Update delivery location and temperature
(define-public (update-delivery-location
  (delivery-id uint)
  (location (string-ascii 100))
  (temperature (string-ascii 20))
)
  (let
    (
      (delivery (unwrap! (map-get? deliveries { delivery-id: delivery-id }) err-not-found))
      (checkpoint-id (increment-checkpoint-counter delivery-id))
      (temp-log-id (increment-temp-log-counter delivery-id))
    )
    (asserts! (is-some (get assigned-courier delivery)) err-not-assigned)
    (asserts! (or (is-eq (some tx-sender) (get assigned-courier delivery))
                  (is-contract-owner)) 
              err-unauthorized)
    (asserts! (not (is-eq (get status delivery) status-delivered)) err-delivery-complete)
    
    (map-set tracking-checkpoints
      { delivery-id: delivery-id, checkpoint-id: checkpoint-id }
      {
        location: location,
        temperature: temperature,
        timestamp: block-height,
        recorded-by: tx-sender,
        notes: "",
        custody-transferred: false,
        transfer-to: none
      }
    )
    
    (map-set temperature-logs
      { delivery-id: delivery-id, log-id: temp-log-id }
      {
        temperature: temperature,
        timestamp: block-height,
        location: location,
        within-range: true,
        alert-triggered: false,
        recorded-by: tx-sender
      }
    )
    
    (if (is-eq (get status delivery) status-assigned)
      (map-set deliveries
        { delivery-id: delivery-id }
        (merge delivery { status: status-in-transit })
      )
      true
    )
    
    (ok checkpoint-id)
  )
)

;; Record chain of custody transfer
(define-public (transfer-custody
  (delivery-id uint)
  (to-party principal)
  (location (string-ascii 100))
  (verification-signature (string-ascii 100))
  (witnesses (string-ascii 200))
)
  (let
    (
      (delivery (unwrap! (map-get? deliveries { delivery-id: delivery-id }) err-not-found))
      (transfer-id (increment-custody-counter delivery-id))
    )
    (asserts! (is-some (get assigned-courier delivery)) err-not-assigned)
    (asserts! (not (is-eq (get status delivery) status-delivered)) err-delivery-complete)
    
    (map-set custody-chain
      { delivery-id: delivery-id, transfer-id: transfer-id }
      {
        from-party: tx-sender,
        to-party: to-party,
        transfer-time: block-height,
        location: location,
        verification-signature: verification-signature,
        witnesses: witnesses
      }
    )
    
    (ok transfer-id)
  )
)

;; Complete a delivery
(define-public (complete-delivery
  (delivery-id uint)
  (completion-notes (string-ascii 200))
)
  (let
    (
      (delivery (unwrap! (map-get? deliveries { delivery-id: delivery-id }) err-not-found))
      (courier-principal (unwrap! (get assigned-courier delivery) err-not-assigned))
      (courier-info (unwrap! (map-get? couriers { courier: courier-principal }) err-not-found))
      (checkpoint-id (increment-checkpoint-counter delivery-id))
    )
    (asserts! (or (is-eq tx-sender courier-principal) (is-contract-owner)) err-unauthorized)
    (asserts! (not (is-eq (get status delivery) status-delivered)) err-delivery-complete)
    
    (map-set deliveries
      { delivery-id: delivery-id }
      (merge delivery {
        status: status-delivered,
        completed-at: (some block-height)
      })
    )
    
    (map-set tracking-checkpoints
      { delivery-id: delivery-id, checkpoint-id: checkpoint-id }
      {
        location: "Delivered",
        temperature: "N/A",
        timestamp: block-height,
        recorded-by: tx-sender,
        notes: completion-notes,
        custody-transferred: true,
        transfer-to: none
      }
    )
    
    (map-set couriers
      { courier: courier-principal }
      (merge courier-info {
        is-available: true,
        successful-deliveries: (+ (get successful-deliveries courier-info) u1)
      })
    )
    
    (var-set completed-deliveries (+ (var-get completed-deliveries) u1))
    (ok true)
  )
)

;; Update courier availability
(define-public (update-courier-availability (is-available bool))
  (let
    (
      (courier-info (unwrap! (map-get? couriers { courier: tx-sender }) err-not-found))
    )
    (map-set couriers
      { courier: tx-sender }
      (merge courier-info { is-available: is-available })
    )
    (ok true)
  )
)

;; Create optimized route
(define-public (create-route
  (delivery-id uint)
  (waypoints (string-ascii 300))
  (estimated-time uint)
  (distance uint)
)
  (let
    (
      (delivery (unwrap! (map-get? deliveries { delivery-id: delivery-id }) err-not-found))
      (new-route-id (+ (var-get route-id-nonce) u1))
    )
    (asserts! (is-contract-owner) err-owner-only)
    
    (map-set routes
      { route-id: new-route-id }
      {
        delivery-id: delivery-id,
        origin: (get origin delivery),
        destination: (get destination delivery),
        waypoints: waypoints,
        estimated-time: estimated-time,
        actual-time: none,
        distance: distance,
        optimized: true
      }
    )
    
    (var-set route-id-nonce new-route-id)
    (ok new-route-id)
  )
)

;; Cancel a delivery
(define-public (cancel-delivery (delivery-id uint))
  (let
    (
      (delivery (unwrap! (map-get? deliveries { delivery-id: delivery-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get created-by delivery)) (is-contract-owner)) err-unauthorized)
    (asserts! (not (is-eq (get status delivery) status-delivered)) err-delivery-complete)
    
    (map-set deliveries
      { delivery-id: delivery-id }
      (merge delivery {
        status: status-cancelled,
        is-active: false
      })
    )
    
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-delivery (delivery-id uint))
  (map-get? deliveries { delivery-id: delivery-id })
)

(define-read-only (get-courier-info (courier principal))
  (map-get? couriers { courier: courier })
)

(define-read-only (get-tracking-checkpoint (delivery-id uint) (checkpoint-id uint))
  (map-get? tracking-checkpoints { delivery-id: delivery-id, checkpoint-id: checkpoint-id })
)

(define-read-only (get-route (route-id uint))
  (map-get? routes { route-id: route-id })
)

(define-read-only (get-temperature-log (delivery-id uint) (log-id uint))
  (map-get? temperature-logs { delivery-id: delivery-id, log-id: log-id })
)

(define-read-only (get-delivery-assignment (delivery-id uint))
  (map-get? delivery-assignments { delivery-id: delivery-id })
)

(define-read-only (get-custody-record (delivery-id uint) (transfer-id uint))
  (map-get? custody-chain { delivery-id: delivery-id, transfer-id: transfer-id })
)

(define-read-only (get-total-deliveries)
  (ok (var-get total-deliveries))
)

(define-read-only (get-completed-deliveries)
  (ok (var-get completed-deliveries))
)

(define-read-only (get-total-couriers)
  (ok (var-get total-couriers))
)

(define-read-only (is-delivery-active (delivery-id uint))
  (match (map-get? deliveries { delivery-id: delivery-id })
    delivery (ok (get is-active delivery))
    err-not-found
  )
)

