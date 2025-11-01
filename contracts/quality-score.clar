;; title: quality-score
;; version: 1.0.0
;; summary: Oracle-fed quality metrics (moisture, aflatoxin, temperature)
;; description: Quality assessment system for agricultural batches with oracle integration

;; traits
;;

;; token definitions
;;

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-authorized-oracle (err u201))
(define-constant err-batch-not-found (err u202))
(define-constant err-invalid-metric-value (err u203))
(define-constant err-threshold-exceeded (err u204))
(define-constant err-oracle-exists (err u205))
(define-constant err-oracle-not-found (err u206))

;; Quality thresholds
(define-constant max-moisture-level u15)  ;; 15%
(define-constant max-aflatoxin-level u20)  ;; 20 ppb
(define-constant min-temperature u2)  ;; 2C
(define-constant max-temperature u8)  ;; 8C
(define-constant min-passing-score u70)  ;; 70 out of 100

;; data vars
(define-data-var total-quality-checks uint u0)
(define-data-var total-failed-batches uint u0)
(define-data-var total-oracle-submissions uint u0)

;; data maps
(define-map authorized-oracles principal bool)

(define-map quality-metrics
  { batch-id: uint, measurement-id: uint }
  {
    moisture-content: uint,
    aflatoxin-level: uint,
    temperature: uint,
    measured-at: uint,
    oracle: principal,
    notes: (string-ascii 300)
  }
)

(define-map batch-measurement-count uint uint)

(define-map quality-scores
  uint
  {
    overall-score: uint,
    moisture-score: uint,
    aflatoxin-score: uint,
    temperature-score: uint,
    status: (string-ascii 20),
    last-updated: uint
  }
)

(define-map quality-alerts
  { batch-id: uint, alert-id: uint }
  {
    alert-type: (string-ascii 50),
    severity: (string-ascii 20),
    metric-value: uint,
    threshold: uint,
    created-at: uint,
    resolved: bool
  }
)

(define-map batch-alert-count uint uint)

(define-map batch-compliance-status
  uint
  {
    is-compliant: bool,
    last-check: uint,
    failure-reason: (optional (string-ascii 200))
  }
)

;; private functions
(define-private (calculate-moisture-score (moisture uint))
  (if (<= moisture max-moisture-level)
    u100
    (if (<= moisture (* max-moisture-level u2))
      u50
      u0
    )
  )
)

(define-private (calculate-aflatoxin-score (aflatoxin uint))
  (if (<= aflatoxin max-aflatoxin-level)
    u100
    (if (<= aflatoxin (* max-aflatoxin-level u2))
      u50
      u0
    )
  )
)

(define-private (calculate-temperature-score (temp uint))
  (if (and (>= temp min-temperature) (<= temp max-temperature))
    u100
    (if (and (>= temp (- min-temperature u2)) (<= temp (+ max-temperature u2)))
      u60
      u0
    )
  )
)

(define-private (calculate-overall-score (moisture-score uint) (aflatoxin-score uint) (temp-score uint))
  (/ (+ moisture-score aflatoxin-score temp-score) u3)
)

(define-private (determine-status (overall-score uint))
  (if (>= overall-score min-passing-score)
    "pass"
    (if (>= overall-score u40)
      "warning"
      "fail"
    )
  )
)

(define-private (create-alert-if-needed
  (batch-id uint)
  (metric-type (string-ascii 50))
  (metric-value uint)
  (threshold uint)
  (exceeds bool)
)
  (if exceeds
    (let (
      (current-count (default-to u0 (map-get? batch-alert-count batch-id)))
      (next-count (+ current-count u1))
    )
      (map-set batch-alert-count batch-id next-count)
      (map-set quality-alerts
        { batch-id: batch-id, alert-id: next-count }
        {
          alert-type: metric-type,
          severity: "high",
          metric-value: metric-value,
          threshold: threshold,
          created-at: stacks-block-height,
          resolved: false
        }
      )
      true
    )
    false
  )
)

;; public functions
(define-public (add-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? authorized-oracles oracle)) err-oracle-exists)
    (map-set authorized-oracles oracle true)
    (ok true)
  )
)

(define-public (remove-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? authorized-oracles oracle)) err-oracle-not-found)
    (map-delete authorized-oracles oracle)
    (ok true)
  )
)

(define-public (submit-quality-metrics
  (batch-id uint)
  (moisture-content uint)
  (aflatoxin-level uint)
  (temperature uint)
  (notes (string-ascii 300))
)
  (let (
    (is-authorized (default-to false (map-get? authorized-oracles tx-sender)))
    (current-count (default-to u0 (map-get? batch-measurement-count batch-id)))
    (next-count (+ current-count u1))
  )
    (asserts! is-authorized err-not-authorized-oracle)
    (asserts! (<= moisture-content u100) err-invalid-metric-value)
    (asserts! (<= aflatoxin-level u200) err-invalid-metric-value)
    (asserts! (<= temperature u50) err-invalid-metric-value)
    
    (map-set batch-measurement-count batch-id next-count)
    (map-set quality-metrics
      { batch-id: batch-id, measurement-id: next-count }
      {
        moisture-content: moisture-content,
        aflatoxin-level: aflatoxin-level,
        temperature: temperature,
        measured-at: stacks-block-height,
        oracle: tx-sender,
        notes: notes
      }
    )
    
    ;; Calculate scores
    (let (
      (moisture-score (calculate-moisture-score moisture-content))
      (aflatoxin-score (calculate-aflatoxin-score aflatoxin-level))
      (temp-score (calculate-temperature-score temperature))
      (overall-score (calculate-overall-score moisture-score aflatoxin-score temp-score))
      (status (determine-status overall-score))
    )
      (map-set quality-scores batch-id {
        overall-score: overall-score,
        moisture-score: moisture-score,
        aflatoxin-score: aflatoxin-score,
        temperature-score: temp-score,
        status: status,
        last-updated: stacks-block-height
      })
      
      ;; Create alerts if thresholds exceeded
      (create-alert-if-needed batch-id "moisture-high" moisture-content max-moisture-level (> moisture-content max-moisture-level))
      (create-alert-if-needed batch-id "aflatoxin-high" aflatoxin-level max-aflatoxin-level (> aflatoxin-level max-aflatoxin-level))
      (create-alert-if-needed batch-id "temperature-out-of-range" temperature max-temperature (or (< temperature min-temperature) (> temperature max-temperature)))
      
      ;; Update compliance status
      (map-set batch-compliance-status batch-id {
        is-compliant: (is-eq status "pass"),
        last-check: stacks-block-height,
        failure-reason: (if (is-eq status "pass") none (some "Quality metrics below threshold"))
      })
      
      (var-set total-quality-checks (+ (var-get total-quality-checks) u1))
      (var-set total-oracle-submissions (+ (var-get total-oracle-submissions) u1))
      
      (if (not (is-eq status "pass"))
        (var-set total-failed-batches (+ (var-get total-failed-batches) u1))
        true
      )
      
      (ok overall-score)
    )
  )
)

(define-public (resolve-alert (batch-id uint) (alert-id uint))
  (let (
    (alert (unwrap! (map-get? quality-alerts { batch-id: batch-id, alert-id: alert-id }) err-batch-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set quality-alerts
      { batch-id: batch-id, alert-id: alert-id }
      (merge alert { resolved: true })
    )
    (ok true)
  )
)

(define-public (update-compliance-status (batch-id uint) (is-compliant bool) (reason (optional (string-ascii 200))))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set batch-compliance-status batch-id {
      is-compliant: is-compliant,
      last-check: stacks-block-height,
      failure-reason: reason
    })
    (ok true)
  )
)

;; read only functions
(define-read-only (is-authorized-oracle (oracle principal))
  (ok (default-to false (map-get? authorized-oracles oracle)))
)

(define-read-only (get-quality-metrics (batch-id uint) (measurement-id uint))
  (ok (map-get? quality-metrics { batch-id: batch-id, measurement-id: measurement-id }))
)

(define-read-only (get-batch-measurement-count (batch-id uint))
  (ok (default-to u0 (map-get? batch-measurement-count batch-id)))
)

(define-read-only (get-quality-score (batch-id uint))
  (ok (map-get? quality-scores batch-id))
)

(define-read-only (get-quality-alert (batch-id uint) (alert-id uint))
  (ok (map-get? quality-alerts { batch-id: batch-id, alert-id: alert-id }))
)

(define-read-only (get-batch-alert-count (batch-id uint))
  (ok (default-to u0 (map-get? batch-alert-count batch-id)))
)

(define-read-only (get-compliance-status (batch-id uint))
  (ok (map-get? batch-compliance-status batch-id))
)

(define-read-only (is-batch-compliant (batch-id uint))
  (match (map-get? batch-compliance-status batch-id)
    status (ok (get is-compliant status))
    (ok true)
  )
)

(define-read-only (get-total-quality-checks)
  (ok (var-get total-quality-checks))
)

(define-read-only (get-total-failed-batches)
  (ok (var-get total-failed-batches))
)

(define-read-only (get-total-oracle-submissions)
  (ok (var-get total-oracle-submissions))
)

(define-read-only (get-quality-thresholds)
  (ok {
    max-moisture: max-moisture-level,
    max-aflatoxin: max-aflatoxin-level,
    min-temp: min-temperature,
    max-temp: max-temperature,
    min-passing-score: min-passing-score
  })
)

