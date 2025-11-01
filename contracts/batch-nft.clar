;; title: batch-nft
;; version: 1.0.0
;; summary: Tokenized crop batches with lineage and transformations
;; description: NFT implementation for agricultural crop batch tracking with complete provenance

;; traits
;;

;; token definitions
(define-non-fungible-token crop-batch uint)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))
(define-constant err-token-exists (err u102))
(define-constant err-token-not-found (err u103))
(define-constant err-invalid-transformation (err u104))
(define-constant err-batch-recalled (err u105))

;; data vars
(define-data-var last-token-id uint u0)
(define-data-var total-batches-minted uint u0)
(define-data-var total-transformations uint u0)

;; data maps
(define-map batch-metadata
  uint
  {
    crop-type: (string-ascii 50),
    origin-farm: (string-ascii 100),
    harvest-date: uint,
    quantity: uint,
    unit: (string-ascii 20),
    certifications: (string-ascii 200),
    is-recalled: bool,
    created-at: uint
  }
)

(define-map batch-lineage
  uint
  {
    parent-batch-id: (optional uint),
    transformation-type: (string-ascii 50),
    transformation-date: uint,
    processor: principal,
    notes: (string-ascii 500)
  }
)

(define-map batch-ownership-history
  { token-id: uint, sequence: uint }
  {
    owner: principal,
    transferred-at: uint,
    transfer-type: (string-ascii 30)
  }
)

(define-map ownership-sequence uint uint)

(define-map batch-location
  uint
  {
    current-location: (string-ascii 100),
    updated-at: uint,
    handler: principal
  }
)

;; private functions
(define-private (increment-token-id)
  (let ((current-id (var-get last-token-id)))
    (var-set last-token-id (+ current-id u1))
    current-id
  )
)

(define-private (record-ownership-change (token-id uint) (new-owner principal) (transfer-type (string-ascii 30)))
  (let (
    (current-sequence (default-to u0 (map-get? ownership-sequence token-id)))
    (next-sequence (+ current-sequence u1))
  )
    (map-set ownership-sequence token-id next-sequence)
    (map-set batch-ownership-history
      { token-id: token-id, sequence: next-sequence }
      {
        owner: new-owner,
        transferred-at: stacks-block-height,
        transfer-type: transfer-type
      }
    )
    true
  )
)

;; public functions
(define-public (mint-batch
  (crop-type (string-ascii 50))
  (origin-farm (string-ascii 100))
  (harvest-date uint)
  (quantity uint)
  (unit (string-ascii 20))
  (certifications (string-ascii 200))
  (recipient principal)
)
  (let ((token-id (increment-token-id)))
    (try! (nft-mint? crop-batch token-id recipient))
    (map-set batch-metadata token-id {
      crop-type: crop-type,
      origin-farm: origin-farm,
      harvest-date: harvest-date,
      quantity: quantity,
      unit: unit,
      certifications: certifications,
      is-recalled: false,
      created-at: stacks-block-height
    })
    (record-ownership-change token-id recipient "mint")
    (var-set total-batches-minted (+ (var-get total-batches-minted) u1))
    (ok token-id)
  )
)

(define-public (transfer-batch (token-id uint) (sender principal) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender sender) err-not-token-owner)
    (let ((batch-data (unwrap! (map-get? batch-metadata token-id) err-token-not-found)))
      (asserts! (not (get is-recalled batch-data)) err-batch-recalled)
      (try! (nft-transfer? crop-batch token-id sender recipient))
      (record-ownership-change token-id recipient "transfer")
      (ok true)
    )
  )
)

(define-public (record-transformation
  (token-id uint)
  (transformation-type (string-ascii 50))
  (notes (string-ascii 500))
)
  (let (
    (batch-data (unwrap! (map-get? batch-metadata token-id) err-token-not-found))
    (token-owner (unwrap! (nft-get-owner? crop-batch token-id) err-token-not-found))
  )
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (asserts! (not (get is-recalled batch-data)) err-batch-recalled)
    (map-set batch-lineage token-id {
      parent-batch-id: none,
      transformation-type: transformation-type,
      transformation-date: stacks-block-height,
      processor: tx-sender,
      notes: notes
    })
    (var-set total-transformations (+ (var-get total-transformations) u1))
    (ok true)
  )
)

(define-public (record-derived-batch
  (parent-batch-id uint)
  (transformation-type (string-ascii 50))
  (notes (string-ascii 500))
  (new-crop-type (string-ascii 50))
  (new-quantity uint)
  (new-unit (string-ascii 20))
)
  (let (
    (parent-data (unwrap! (map-get? batch-metadata parent-batch-id) err-token-not-found))
    (parent-owner (unwrap! (nft-get-owner? crop-batch parent-batch-id) err-token-not-found))
    (new-token-id (increment-token-id))
  )
    (asserts! (is-eq tx-sender parent-owner) err-not-token-owner)
    (asserts! (not (get is-recalled parent-data)) err-batch-recalled)
    (try! (nft-mint? crop-batch new-token-id tx-sender))
    (map-set batch-metadata new-token-id {
      crop-type: new-crop-type,
      origin-farm: (get origin-farm parent-data),
      harvest-date: (get harvest-date parent-data),
      quantity: new-quantity,
      unit: new-unit,
      certifications: (get certifications parent-data),
      is-recalled: false,
      created-at: stacks-block-height
    })
    (map-set batch-lineage new-token-id {
      parent-batch-id: (some parent-batch-id),
      transformation-type: transformation-type,
      transformation-date: stacks-block-height,
      processor: tx-sender,
      notes: notes
    })
    (record-ownership-change new-token-id tx-sender "derived-mint")
    (var-set total-batches-minted (+ (var-get total-batches-minted) u1))
    (var-set total-transformations (+ (var-get total-transformations) u1))
    (ok new-token-id)
  )
)

(define-public (update-location
  (token-id uint)
  (new-location (string-ascii 100))
)
  (let (
    (batch-data (unwrap! (map-get? batch-metadata token-id) err-token-not-found))
    (token-owner (unwrap! (nft-get-owner? crop-batch token-id) err-token-not-found))
  )
    (asserts! (is-eq tx-sender token-owner) err-not-token-owner)
    (asserts! (not (get is-recalled batch-data)) err-batch-recalled)
    (map-set batch-location token-id {
      current-location: new-location,
      updated-at: stacks-block-height,
      handler: tx-sender
    })
    (ok true)
  )
)

(define-public (mark-batch-recalled (token-id uint))
  (let ((batch-data (unwrap! (map-get? batch-metadata token-id) err-token-not-found)))
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set batch-metadata token-id
      (merge batch-data { is-recalled: true })
    )
    (ok true)
  )
)

;; read only functions
(define-read-only (get-batch-metadata (token-id uint))
  (ok (map-get? batch-metadata token-id))
)

(define-read-only (get-batch-lineage (token-id uint))
  (ok (map-get? batch-lineage token-id))
)

(define-read-only (get-batch-location (token-id uint))
  (ok (map-get? batch-location token-id))
)

(define-read-only (get-ownership-history (token-id uint) (sequence uint))
  (ok (map-get? batch-ownership-history { token-id: token-id, sequence: sequence }))
)

(define-read-only (get-current-ownership-sequence (token-id uint))
  (ok (map-get? ownership-sequence token-id))
)

(define-read-only (get-owner (token-id uint))
  (ok (nft-get-owner? crop-batch token-id))
)

(define-read-only (get-last-token-id)
  (ok (var-get last-token-id))
)

(define-read-only (get-total-batches-minted)
  (ok (var-get total-batches-minted))
)

(define-read-only (get-total-transformations)
  (ok (var-get total-transformations))
)

(define-read-only (is-batch-recalled (token-id uint))
  (match (map-get? batch-metadata token-id)
    batch-data (ok (get is-recalled batch-data))
    (ok false)
  )
)

