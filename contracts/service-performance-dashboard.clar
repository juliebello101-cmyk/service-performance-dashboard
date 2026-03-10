;; Service Performance Dashboard
;; A transparent smart contract system for tracking government service delivery

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-rating (err u103))
(define-constant err-service-inactive (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-invalid-target (err u106))
(define-constant err-insufficient-balance (err u107))
(define-constant err-invalid-amount (err u108))

;; Data Variables
(define-data-var service-counter uint u0)
(define-data-var total-tokens-minted uint u0)
(define-data-var total-services-active uint u0)

;; Data Maps
(define-map services
  { service-id: uint }
  {
    name: (string-ascii 100),
    description: (string-ascii 500),
    manager: principal,
    is-active: bool,
    created-at: uint,
    target-response-time: uint,
    target-satisfaction: uint,
    department: (string-ascii 100)
  }
)

(define-map service-metrics
  { service-id: uint }
  {
    total-events: uint,
    completed-events: uint,
    total-response-time: uint,
    total-rating-score: uint,
    rating-count: uint,
    tokens-distributed: uint,
    last-updated: uint
  }
)

(define-map citizen-feedback
  { feedback-id: uint }
  {
    service-id: uint,
    submitter: principal,
    rating: uint,
    comment: (string-ascii 500),
    timestamp: uint
  }
)

(define-map service-events
  { event-id: uint }
  {
    service-id: uint,
    response-time: uint,
    completed: bool,
    quality-score: uint,
    recorded-by: principal,
    timestamp: uint
  }
)

(define-map token-balances
  { holder: principal }
  { balance: uint }
)

(define-map service-managers
  { manager: principal }
  { managed-services: (list 20 uint) }
)

(define-data-var feedback-counter uint u0)
(define-data-var event-counter uint u0)

;; Private Functions
(define-private (is-service-manager (service-id uint) (caller principal))
  (match (map-get? services { service-id: service-id })
    service (is-eq (get manager service) caller)
    false
  )
)

(define-private (calculate-performance-score (service-id uint))
  (match (map-get? service-metrics { service-id: service-id })
    metrics
    (let
      (
        (completion-rate (if (> (get total-events metrics) u0)
                           (/ (* (get completed-events metrics) u100) (get total-events metrics))
                           u0))
        (avg-rating (if (> (get rating-count metrics) u0)
                      (/ (get total-rating-score metrics) (get rating-count metrics))
                      u0))
      )
      (/ (+ completion-rate (* avg-rating u20)) u2)
    )
    u0
  )
)

(define-private (update-token-balance (holder principal) (amount uint))
  (match (map-get? token-balances { holder: holder })
    current
    (map-set token-balances
      { holder: holder }
      { balance: (+ (get balance current) amount) }
    )
    (map-set token-balances
      { holder: holder }
      { balance: amount }
    )
  )
)

;; Public Functions

;; Initialize a new service
(define-public (initialize-service
    (service-id uint)
    (name (string-ascii 100))
    (description (string-ascii 500))
    (manager principal)
    (target-response-time uint)
    (target-satisfaction uint)
    (department (string-ascii 100))
  )
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? services { service-id: service-id })) err-already-exists)
    (asserts! (and (> target-satisfaction u0) (<= target-satisfaction u100)) err-invalid-target)
    
    (map-set services
      { service-id: service-id }
      {
        name: name,
        description: description,
        manager: manager,
        is-active: true,
        created-at: stacks-block-height,
        target-response-time: target-response-time,
        target-satisfaction: target-satisfaction,
        department: department
      }
    )
    
    (map-set service-metrics
      { service-id: service-id }
      {
        total-events: u0,
        completed-events: u0,
        total-response-time: u0,
        total-rating-score: u0,
        rating-count: u0,
        tokens-distributed: u0,
        last-updated: stacks-block-height
      }
    )
    
    (var-set service-counter (+ (var-get service-counter) u1))
    (var-set total-services-active (+ (var-get total-services-active) u1))
    (ok true)
  )
)

;; Update service status
(define-public (update-service-status (service-id uint) (is-active bool))
  (let
    (
      (service (unwrap! (map-get? services { service-id: service-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner)
                  (is-eq tx-sender (get manager service)))
              err-unauthorized)
    
    (map-set services
      { service-id: service-id }
      (merge service { is-active: is-active })
    )
    
    (if is-active
      (var-set total-services-active (+ (var-get total-services-active) u1))
      (var-set total-services-active (- (var-get total-services-active) u1))
    )
    
    (ok true)
  )
)

;; Record a service event
(define-public (record-service-event
    (service-id uint)
    (response-time uint)
    (completed bool)
    (quality-score uint)
  )
  (let
    (
      (service (unwrap! (map-get? services { service-id: service-id }) err-not-found))
      (metrics (unwrap! (map-get? service-metrics { service-id: service-id }) err-not-found))
      (event-id (+ (var-get event-counter) u1))
    )
    (asserts! (get is-active service) err-service-inactive)
    (asserts! (or (is-eq tx-sender contract-owner)
                  (is-service-manager service-id tx-sender))
              err-unauthorized)
    (asserts! (<= quality-score u100) err-invalid-rating)
    
    (map-set service-events
      { event-id: event-id }
      {
        service-id: service-id,
        response-time: response-time,
        completed: completed,
        quality-score: quality-score,
        recorded-by: tx-sender,
        timestamp: stacks-block-height
      }
    )
    
    (map-set service-metrics
      { service-id: service-id }
      {
        total-events: (+ (get total-events metrics) u1),
        completed-events: (if completed
                            (+ (get completed-events metrics) u1)
                            (get completed-events metrics)),
        total-response-time: (+ (get total-response-time metrics) response-time),
        total-rating-score: (get total-rating-score metrics),
        rating-count: (get rating-count metrics),
        tokens-distributed: (get tokens-distributed metrics),
        last-updated: stacks-block-height
      }
    )
    
    (var-set event-counter event-id)
    (ok event-id)
  )
)

;; Submit citizen feedback
(define-public (submit-citizen-feedback
    (service-id uint)
    (rating uint)
    (comment (string-ascii 500))
  )
  (let
    (
      (service (unwrap! (map-get? services { service-id: service-id }) err-not-found))
      (metrics (unwrap! (map-get? service-metrics { service-id: service-id }) err-not-found))
      (feedback-id (+ (var-get feedback-counter) u1))
    )
    (asserts! (get is-active service) err-service-inactive)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    
    (map-set citizen-feedback
      { feedback-id: feedback-id }
      {
        service-id: service-id,
        submitter: tx-sender,
        rating: rating,
        comment: comment,
        timestamp: stacks-block-height
      }
    )
    
    (map-set service-metrics
      { service-id: service-id }
      (merge metrics {
        total-rating-score: (+ (get total-rating-score metrics) rating),
        rating-count: (+ (get rating-count metrics) u1),
        last-updated: stacks-block-height
      })
    )
    
    (var-set feedback-counter feedback-id)
    (ok feedback-id)
  )
)

;; Mint performance tokens based on service quality
(define-public (mint-performance-tokens (service-id uint) (amount uint))
  (let
    (
      (service (unwrap! (map-get? services { service-id: service-id }) err-not-found))
      (metrics (unwrap! (map-get? service-metrics { service-id: service-id }) err-not-found))
      (performance-score (calculate-performance-score service-id))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= performance-score u70) err-unauthorized)
    
    (update-token-balance (get manager service) amount)
    
    (map-set service-metrics
      { service-id: service-id }
      (merge metrics {
        tokens-distributed: (+ (get tokens-distributed metrics) amount),
        last-updated: stacks-block-height
      })
    )
    
    (var-set total-tokens-minted (+ (var-get total-tokens-minted) amount))
    (ok true)
  )
)

;; Distribute incentives to service manager
(define-public (distribute-incentives (service-id uint) (recipient principal) (amount uint))
  (let
    (
      (service (unwrap! (map-get? services { service-id: service-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-amount)
    
    (update-token-balance recipient amount)
    (ok true)
  )
)

;; Update service manager
(define-public (assign-service-manager (service-id uint) (new-manager principal))
  (let
    (
      (service (unwrap! (map-get? services { service-id: service-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set services
      { service-id: service-id }
      (merge service { manager: new-manager })
    )
    
    (ok true)
  )
)

;; Set performance targets
(define-public (set-performance-targets
    (service-id uint)
    (target-response-time uint)
    (target-satisfaction uint)
  )
  (let
    (
      (service (unwrap! (map-get? services { service-id: service-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner)
                  (is-service-manager service-id tx-sender))
              err-unauthorized)
    (asserts! (and (> target-satisfaction u0) (<= target-satisfaction u100)) err-invalid-target)
    
    (map-set services
      { service-id: service-id }
      (merge service {
        target-response-time: target-response-time,
        target-satisfaction: target-satisfaction
      })
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get service details
(define-read-only (get-service-details (service-id uint))
  (ok (map-get? services { service-id: service-id }))
)

;; Get performance summary
(define-read-only (get-performance-summary (service-id uint))
  (ok (map-get? service-metrics { service-id: service-id }))
)

;; Get service rating
(define-read-only (get-service-rating (service-id uint))
  (match (map-get? service-metrics { service-id: service-id })
    metrics
    (ok (if (> (get rating-count metrics) u0)
          (/ (get total-rating-score metrics) (get rating-count metrics))
          u0))
    err-not-found
  )
)

;; Get average response time
(define-read-only (get-average-response-time (service-id uint))
  (match (map-get? service-metrics { service-id: service-id })
    metrics
    (ok (if (> (get total-events metrics) u0)
          (/ (get total-response-time metrics) (get total-events metrics))
          u0))
    err-not-found
  )
)

;; Get completion rate
(define-read-only (get-completion-rate (service-id uint))
  (match (map-get? service-metrics { service-id: service-id })
    metrics
    (ok (if (> (get total-events metrics) u0)
          (/ (* (get completed-events metrics) u100) (get total-events metrics))
          u0))
    err-not-found
  )
)

;; Get token balance
(define-read-only (check-token-balance (holder principal))
  (ok (default-to
    { balance: u0 }
    (map-get? token-balances { holder: holder })
  ))
)

;; Get feedback details
(define-read-only (get-feedback (feedback-id uint))
  (ok (map-get? citizen-feedback { feedback-id: feedback-id }))
)

;; Get event details
(define-read-only (get-event (event-id uint))
  (ok (map-get? service-events { event-id: event-id }))
)

;; Get performance score
(define-read-only (get-performance-score (service-id uint))
  (ok (calculate-performance-score service-id))
)

;; Get total services
(define-read-only (get-total-services)
  (ok (var-get service-counter))
)

;; Get total active services
(define-read-only (get-total-active-services)
  (ok (var-get total-services-active))
)

;; Get total tokens minted
(define-read-only (get-total-tokens-minted)
  (ok (var-get total-tokens-minted))
)

;; Get contract owner
(define-read-only (get-contract-owner)
  (ok contract-owner)
)

;; Check if service is active
(define-read-only (is-service-active (service-id uint))
  (match (map-get? services { service-id: service-id })
    service (ok (get is-active service))
    err-not-found
  )
)

;; Get total feedback count
(define-read-only (get-total-feedback-count)
  (ok (var-get feedback-counter))
)

;; Get total events count
(define-read-only (get-total-events-count)
  (ok (var-get event-counter))
)

;; title: service-performance-dashboard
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

