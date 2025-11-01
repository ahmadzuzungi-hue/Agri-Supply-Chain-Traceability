;; title: recall-logic
;; version: 1.0.0
;; summary: Automated recall and supplier clawbacks upon contamination events
;; description: Recall management system with automated penalties and compensation distribution

;; traits
;;

;; token definitions
;;

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-recall-not-found (err u301))
(define-constant err-recall-already-exists (err u302))
(define-constant err-recall-already-closed (err u303))
(define-constant err-batch-not-found (err u304))
(define-constant err-supplier-not-found (err u305))
(define-constant err-insufficient-funds (err u306))
(define-constant err-unauthorized (err u307))
(define-constant err-invalid-penalty (err u308))

;; Penalty configurations
(define-constant base-penalty-amount u1000000)  ;; 1 STX in microSTX
(define-constant severity-multiplier-low u1)
(define-constant severity-multiplier-medium u3)
(define-constant severity-multiplier-high u5)
(define-constant severity-multiplier-critical u10)

;; data vars
(define-data-var total-recalls uint u0)
(define-data-var active-recalls uint u0)
(define-data-var total-affected-batches uint u0)
(define-data-var total-penalties-collected uint u0)
(define-data-var total-compensations-paid uint u0)

;; data maps
(define-map recalls
  uint
  {
    batch-id: uint,
    reason: (string-ascii 500),
    contamination-type: (string-ascii 100),
    severity: (string-ascii 20),
    initiated-by: principal,
    initiated-at: uint,
    status: (string-ascii 20),
    affected-batch-count: uint
  }
)

(define-map recall-batches
  { recall-id: uint, batch-id: uint }
  {
    added-at: uint,
    supplier: principal,
    quantity-affected: uint
  }
)

(define-map supplier-penalties
  { recall-id: uint, supplier: principal }
  {
    penalty-amount: uint,
    reason: (string-ascii 300),
    assessed-at: uint,
    paid: bool,
    paid-at: (optional uint)
  }
)

(define-map supplier-penalty-history
  principal
  {
    total-penalties: uint,
    total-recalls: uint,
    outstanding-penalties: uint,
    last-penalty-date: (optional uint)
  }
)

(define-map compensation-claims
  { recall-id: uint, claimant: principal }
  {
    claim-amount: uint,
    reason: (string-ascii 300),
    submitted-at: uint,
    approved: bool,
    paid: bool,
    processed-at: (optional uint)
  }
)

(define-map recall-financials
  uint
  {
    total-penalties: uint,
    total-compensations: uint,
    net-amount: int
  }
)

(define-map authorized-inspectors principal bool)

(define-map batch-recall-status
  uint
  {
    is-recalled: bool,
    recall-id: (optional uint),
    recall-date: (optional uint)
  }
)

;; private functions
(define-private (calculate-penalty (severity (string-ascii 20)) (quantity uint))
  (let (
    (multiplier
      (if (is-eq severity "critical")
        severity-multiplier-critical
        (if (is-eq severity "high")
          severity-multiplier-high
          (if (is-eq severity "medium")
            severity-multiplier-medium
            severity-multiplier-low
          )
        )
      )
    )
  )
    (* base-penalty-amount (* multiplier quantity))
  )
)

(define-private (update-supplier-history
  (supplier principal)
  (penalty-amount uint)
)
  (let (
    (current-history (default-to
      { total-penalties: u0, total-recalls: u0, outstanding-penalties: u0, last-penalty-date: none }
      (map-get? supplier-penalty-history supplier)
    ))
  )
    (map-set supplier-penalty-history supplier {
      total-penalties: (+ (get total-penalties current-history) penalty-amount),
      total-recalls: (+ (get total-recalls current-history) u1),
      outstanding-penalties: (+ (get outstanding-penalties current-history) penalty-amount),
      last-penalty-date: (some stacks-block-height)
    })
  )
)

;; public functions
(define-public (add-inspector (inspector principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-inspectors inspector true)
    (ok true)
  )
)

(define-public (remove-inspector (inspector principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-delete authorized-inspectors inspector)
    (ok true)
  )
)

(define-public (initiate-recall
  (batch-id uint)
  (reason (string-ascii 500))
  (contamination-type (string-ascii 100))
  (severity (string-ascii 20))
)
  (let (
    (recall-id (+ (var-get total-recalls) u1))
    (is-authorized (or (is-eq tx-sender contract-owner) (default-to false (map-get? authorized-inspectors tx-sender))))
  )
    (asserts! is-authorized err-unauthorized)
    
    (map-set recalls recall-id {
      batch-id: batch-id,
      reason: reason,
      contamination-type: contamination-type,
      severity: severity,
      initiated-by: tx-sender,
      initiated-at: stacks-block-height,
      status: "active",
      affected-batch-count: u1
    })
    
    (map-set batch-recall-status batch-id {
      is-recalled: true,
      recall-id: (some recall-id),
      recall-date: (some stacks-block-height)
    })
    
    (map-set recall-financials recall-id {
      total-penalties: u0,
      total-compensations: u0,
      net-amount: 0
    })
    
    (var-set total-recalls recall-id)
    (var-set active-recalls (+ (var-get active-recalls) u1))
    (var-set total-affected-batches (+ (var-get total-affected-batches) u1))
    
    (ok recall-id)
  )
)

(define-public (add-batch-to-recall
  (recall-id uint)
  (batch-id uint)
  (supplier principal)
  (quantity-affected uint)
)
  (let (
    (recall-data (unwrap! (map-get? recalls recall-id) err-recall-not-found))
    (is-authorized (or (is-eq tx-sender contract-owner) (default-to false (map-get? authorized-inspectors tx-sender))))
  )
    (asserts! is-authorized err-unauthorized)
    (asserts! (is-eq (get status recall-data) "active") err-recall-already-closed)
    
    (map-set recall-batches
      { recall-id: recall-id, batch-id: batch-id }
      {
        added-at: stacks-block-height,
        supplier: supplier,
        quantity-affected: quantity-affected
      }
    )
    
    (map-set batch-recall-status batch-id {
      is-recalled: true,
      recall-id: (some recall-id),
      recall-date: (some stacks-block-height)
    })
    
    (map-set recalls recall-id
      (merge recall-data { affected-batch-count: (+ (get affected-batch-count recall-data) u1) })
    )
    
    (var-set total-affected-batches (+ (var-get total-affected-batches) u1))
    
    (ok true)
  )
)

(define-public (assess-penalty
  (recall-id uint)
  (supplier principal)
  (quantity-affected uint)
  (reason (string-ascii 300))
)
  (let (
    (recall-data (unwrap! (map-get? recalls recall-id) err-recall-not-found))
    (penalty-amount (calculate-penalty (get severity recall-data) quantity-affected))
    (current-financials (unwrap! (map-get? recall-financials recall-id) err-recall-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status recall-data) "active") err-recall-already-closed)
    
    (map-set supplier-penalties
      { recall-id: recall-id, supplier: supplier }
      {
        penalty-amount: penalty-amount,
        reason: reason,
        assessed-at: stacks-block-height,
        paid: false,
        paid-at: none
      }
    )
    
    (update-supplier-history supplier penalty-amount)
    
    (let ((new-total-penalties (+ (get total-penalties current-financials) penalty-amount)))
      (map-set recall-financials recall-id
        (merge current-financials {
          total-penalties: new-total-penalties,
          net-amount: (- (to-int new-total-penalties) (to-int (get total-compensations current-financials)))
        })
      )
    )
    
    (var-set total-penalties-collected (+ (var-get total-penalties-collected) penalty-amount))
    
    (ok penalty-amount)
  )
)

(define-public (submit-compensation-claim
  (recall-id uint)
  (claim-amount uint)
  (reason (string-ascii 300))
)
  (let (
    (recall-data (unwrap! (map-get? recalls recall-id) err-recall-not-found))
  )
    (asserts! (is-eq (get status recall-data) "active") err-recall-already-closed)
    
    (map-set compensation-claims
      { recall-id: recall-id, claimant: tx-sender }
      {
        claim-amount: claim-amount,
        reason: reason,
        submitted-at: stacks-block-height,
        approved: false,
        paid: false,
        processed-at: none
      }
    )
    
    (ok true)
  )
)

(define-public (approve-compensation
  (recall-id uint)
  (claimant principal)
)
  (let (
    (claim (unwrap! (map-get? compensation-claims { recall-id: recall-id, claimant: claimant }) err-batch-not-found))
    (current-financials (unwrap! (map-get? recall-financials recall-id) err-recall-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get approved claim)) err-recall-already-closed)
    
    (map-set compensation-claims
      { recall-id: recall-id, claimant: claimant }
      (merge claim { approved: true, paid: true, processed-at: (some stacks-block-height) })
    )
    
    (let (
      (new-total-comps (+ (get total-compensations current-financials) (get claim-amount claim)))
    )
      (map-set recall-financials recall-id
        (merge current-financials {
          total-compensations: new-total-comps,
          net-amount: (- (to-int (get total-penalties current-financials)) (to-int new-total-comps))
        })
      )
    )
    
    (var-set total-compensations-paid (+ (var-get total-compensations-paid) (get claim-amount claim)))
    
    (ok true)
  )
)

(define-public (close-recall (recall-id uint))
  (let (
    (recall-data (unwrap! (map-get? recalls recall-id) err-recall-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status recall-data) "active") err-recall-already-closed)
    
    (map-set recalls recall-id
      (merge recall-data { status: "closed" })
    )
    
    (var-set active-recalls (- (var-get active-recalls) u1))
    
    (ok true)
  )
)

;; read only functions
(define-read-only (get-recall (recall-id uint))
  (ok (map-get? recalls recall-id))
)

(define-read-only (get-recall-batch (recall-id uint) (batch-id uint))
  (ok (map-get? recall-batches { recall-id: recall-id, batch-id: batch-id }))
)

(define-read-only (get-supplier-penalty (recall-id uint) (supplier principal))
  (ok (map-get? supplier-penalties { recall-id: recall-id, supplier: supplier }))
)

(define-read-only (get-supplier-penalty-history (supplier principal))
  (ok (map-get? supplier-penalty-history supplier))
)

(define-read-only (get-compensation-claim (recall-id uint) (claimant principal))
  (ok (map-get? compensation-claims { recall-id: recall-id, claimant: claimant }))
)

(define-read-only (get-recall-financials (recall-id uint))
  (ok (map-get? recall-financials recall-id))
)

(define-read-only (get-batch-recall-status (batch-id uint))
  (ok (map-get? batch-recall-status batch-id))
)

(define-read-only (is-batch-recalled (batch-id uint))
  (match (map-get? batch-recall-status batch-id)
    status (ok (get is-recalled status))
    (ok false)
  )
)

(define-read-only (is-authorized-inspector (inspector principal))
  (ok (default-to false (map-get? authorized-inspectors inspector)))
)

(define-read-only (get-total-recalls)
  (ok (var-get total-recalls))
)

(define-read-only (get-active-recalls)
  (ok (var-get active-recalls))
)

(define-read-only (get-total-affected-batches)
  (ok (var-get total-affected-batches))
)

(define-read-only (get-total-penalties-collected)
  (ok (var-get total-penalties-collected))
)

(define-read-only (get-total-compensations-paid)
  (ok (var-get total-compensations-paid))
)

(define-read-only (get-penalty-rates)
  (ok {
    base-penalty: base-penalty-amount,
    low: severity-multiplier-low,
    medium: severity-multiplier-medium,
    high: severity-multiplier-high,
    critical: severity-multiplier-critical
  })
)

