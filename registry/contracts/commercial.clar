;; Commercial Registry Smart Contract
;; A decentralized platform for registering and managing commercial enterprises

;; Constants
(define-constant admin tx-sender)
(define-constant err-admin-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-score (err u104))
(define-constant err-entity-inactive (err u105))
(define-constant err-invalid-input (err u106))
(define-constant err-invalid-fee (err u107))

;; Data Variables
(define-data-var entity-counter uint u0)
(define-data-var feedback-counter uint u0)
(define-data-var registration-fee uint u1000000) ;; 1 STX in microSTX
(define-data-var max-registration-fee uint u100000000) ;; 100 STX max

;; Data Maps
(define-map commercial-entities
  uint
  {
    proprietor: principal,
    title: (string-ascii 100),
    details: (string-ascii 500),
    sector: (string-ascii 50),
    address: (string-ascii 200),
    phone: (string-ascii 100),
    url: (string-ascii 200),
    operational: bool,
    score-total: uint,
    score-count: uint,
    registered-at: uint
  }
)

(define-map proprietor-registry
  principal
  (list 50 uint)
)

(define-map sector-registry
  (string-ascii 50)
  (list 100 uint)
)

(define-map feedbacks
  uint
  {
    entity-id: uint,
    author: principal,
    score: uint,
    message: (string-ascii 500),
    posted-at: uint
  }
)

(define-map customer-feedbacks
  {customer: principal, entity-id: uint}
  uint
)

(define-map certified-entities
  uint
  bool
)

;; Private Functions
(define-private (append-to-proprietor-registry (proprietor principal) (entity-id uint))
  (let ((existing-list (default-to (list) (map-get? proprietor-registry proprietor))))
    (map-set proprietor-registry proprietor (unwrap-panic (as-max-len? (append existing-list entity-id) u50)))
  )
)

(define-private (append-to-sector-registry (sector (string-ascii 50)) (entity-id uint))
  (let ((existing-list (default-to (list) (map-get? sector-registry sector))))
    (map-set sector-registry sector (unwrap-panic (as-max-len? (append existing-list entity-id) u100)))
  )
)

(define-private (validate-string (input (string-ascii 500)))
  (> (len input) u0)
)

(define-private (validate-short-string (input (string-ascii 100)))
  (and (> (len input) u0) (<= (len input) u100))
)

(define-private (validate-sector (input (string-ascii 50)))
  (and (> (len input) u0) (<= (len input) u50))
)

;; Read-only Functions
(define-read-only (fetch-entity (entity-id uint))
  (ok (map-get? commercial-entities entity-id))
)

(define-read-only (fetch-feedback (feedback-id uint))
  (ok (map-get? feedbacks feedback-id))
)

(define-read-only (fetch-entity-score (entity-id uint))
  (match (map-get? commercial-entities entity-id)
    entity (if (> (get score-count entity) u0)
               (ok (/ (get score-total entity) (get score-count entity)))
               (ok u0))
    (err err-not-found)
  )
)

(define-read-only (fetch-entities-by-proprietor (proprietor principal))
  (ok (default-to (list) (map-get? proprietor-registry proprietor)))
)

(define-read-only (fetch-entities-by-sector (sector (string-ascii 50)))
  (ok (default-to (list) (map-get? sector-registry sector)))
)

(define-read-only (check-certification (entity-id uint))
  (ok (default-to false (map-get? certified-entities entity-id)))
)

(define-read-only (fetch-registration-fee)
  (ok (var-get registration-fee))
)

(define-read-only (fetch-entity-counter)
  (ok (var-get entity-counter))
)

(define-read-only (check-customer-feedback (customer principal) (entity-id uint))
  (ok (is-some (map-get? customer-feedbacks {customer: customer, entity-id: entity-id})))
)

;; Public Functions
(define-public (enroll-entity 
  (title (string-ascii 100))
  (details (string-ascii 500))
  (sector (string-ascii 50))
  (address (string-ascii 200))
  (phone (string-ascii 100))
  (url (string-ascii 200))
)
  (let
    (
      (entity-id (+ (var-get entity-counter) u1))
      (payment (var-get registration-fee))
      (checked-title title)
      (checked-details details)
      (checked-sector sector)
      (checked-address address)
      (checked-phone phone)
      (checked-url url)
    )
    ;; Validate inputs
    (asserts! (validate-short-string checked-title) err-invalid-input)
    (asserts! (validate-string checked-details) err-invalid-input)
    (asserts! (validate-sector checked-sector) err-invalid-input)
    (asserts! (> (len checked-address) u0) err-invalid-input)
    (asserts! (> (len checked-phone) u0) err-invalid-input)
    
    ;; Pay registration fee
    (try! (stx-transfer? payment tx-sender admin))
    
    ;; Register entity
    (map-set commercial-entities entity-id
      {
        proprietor: tx-sender,
        title: checked-title,
        details: checked-details,
        sector: checked-sector,
        address: checked-address,
        phone: checked-phone,
        url: checked-url,
        operational: true,
        score-total: u0,
        score-count: u0,
        registered-at: block-height
      }
    )
    
    ;; Update indexes
    (append-to-proprietor-registry tx-sender entity-id)
    (append-to-sector-registry checked-sector entity-id)
    
    ;; Increment counter
    (var-set entity-counter entity-id)
    (ok entity-id)
  )
)

(define-public (modify-entity
  (entity-id uint)
  (title (string-ascii 100))
  (details (string-ascii 500))
  (address (string-ascii 200))
  (phone (string-ascii 100))
  (url (string-ascii 200))
)
  (let 
    (
      (entity (unwrap! (map-get? commercial-entities entity-id) err-not-found))
      (checked-title title)
      (checked-details details)
      (checked-address address)
      (checked-phone phone)
      (checked-url url)
    )
    (asserts! (is-eq (get proprietor entity) tx-sender) err-unauthorized)
    (asserts! (get operational entity) err-entity-inactive)
    (asserts! (validate-short-string checked-title) err-invalid-input)
    (asserts! (validate-string checked-details) err-invalid-input)
    (asserts! (> (len checked-address) u0) err-invalid-input)
    (asserts! (> (len checked-phone) u0) err-invalid-input)
    
    (ok (map-set commercial-entities entity-id (merge entity {
      title: checked-title,
      details: checked-details,
      address: checked-address,
      phone: checked-phone,
      url: checked-url
    })))
  )
)

(define-public (toggle-entity-status (entity-id uint))
  (let ((entity (unwrap! (map-get? commercial-entities entity-id) err-not-found)))
    (asserts! (is-eq (get proprietor entity) tx-sender) err-unauthorized)
    
    (ok (map-set commercial-entities entity-id (merge entity {
      operational: (not (get operational entity))
    })))
  )
)

(define-public (submit-feedback
  (entity-id uint)
  (score uint)
  (message (string-ascii 500))
)
  (let
    (
      (entity (unwrap! (map-get? commercial-entities entity-id) err-not-found))
      (feedback-id (+ (var-get feedback-counter) u1))
      (checked-message message)
      (checked-score score)
    )
    (asserts! (get operational entity) err-entity-inactive)
    (asserts! (and (>= checked-score u1) (<= checked-score u5)) err-invalid-score)
    (asserts! (is-none (map-get? customer-feedbacks {customer: tx-sender, entity-id: entity-id})) err-already-exists)
    (asserts! (> (len checked-message) u0) err-invalid-input)
    
    ;; Create feedback
    (map-set feedbacks feedback-id
      {
        entity-id: entity-id,
        author: tx-sender,
        score: checked-score,
        message: checked-message,
        posted-at: block-height
      }
    )
    
    ;; Track customer feedback
    (map-set customer-feedbacks {customer: tx-sender, entity-id: entity-id} feedback-id)
    
    ;; Update entity score
    (map-set commercial-entities entity-id (merge entity {
      score-total: (+ (get score-total entity) checked-score),
      score-count: (+ (get score-count entity) u1)
    }))
    
    ;; Increment counter
    (var-set feedback-counter feedback-id)
    (ok feedback-id)
  )
)

(define-public (certify-entity (entity-id uint))
  (let ((checked-id entity-id))
    (asserts! (is-eq tx-sender admin) err-admin-only)
    (asserts! (is-some (map-get? commercial-entities checked-id)) err-not-found)
    
    (ok (map-set certified-entities checked-id true))
  )
)

(define-public (revoke-certification (entity-id uint))
  (let ((checked-id entity-id))
    (asserts! (is-eq tx-sender admin) err-admin-only)
    (asserts! (is-some (map-get? commercial-entities checked-id)) err-not-found)
    
    (ok (map-delete certified-entities checked-id))
  )
)

(define-public (adjust-registration-fee (new-fee uint))
  (let ((checked-fee new-fee))
    (asserts! (is-eq tx-sender admin) err-admin-only)
    (asserts! (> checked-fee u0) err-invalid-fee)
    (asserts! (<= checked-fee (var-get max-registration-fee)) err-invalid-fee)
    
    (ok (var-set registration-fee checked-fee))
  )
)

(define-public (reassign-entity-ownership (entity-id uint) (new-proprietor principal))
  (let ((entity (unwrap! (map-get? commercial-entities entity-id) err-not-found)))
    (asserts! (is-eq (get proprietor entity) tx-sender) err-unauthorized)
    (asserts! (not (is-eq new-proprietor tx-sender)) err-invalid-input)
    
    (ok (map-set commercial-entities entity-id (merge entity {
      proprietor: new-proprietor
    })))
  )
)