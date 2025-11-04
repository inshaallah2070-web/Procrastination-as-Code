;; Motivation Feature Flag Contract
;; Gates momentum behind a 1% rollout

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-found (err u301))
(define-constant err-already-exists (err u302))
(define-constant err-invalid-percentage (err u303))
(define-constant err-unauthorized (err u304))
(define-constant err-feature-disabled (err u305))

;; Data Variables
(define-data-var feature-counter uint u0)
(define-data-var global-rollout-percentage uint u1) ;; 1% default rollout
(define-data-var momentum-multiplier uint u100) ;; 1.0x in basis points
(define-data-var total-activations uint u0)

;; Data Maps
(define-map features
  uint
  {
    name: (string-ascii 100),
    description: (string-ascii 500),
    created-by: principal,
    created-at: uint,
    enabled: bool,
    rollout-percentage: uint,
    activation-count: uint
  }
)

(define-map user-feature-access
  {user: principal, feature-id: uint}
  {
    has-access: bool,
    activated-at: (optional uint),
    last-checked: uint,
    momentum-score: uint
  }
)

(define-map user-momentum
  principal
  {
    score: uint,
    streak: uint,
    last-activity: uint,
    total-features-unlocked: uint
  }
)

(define-map feature-users
  uint
  (list 200 principal)
)

(define-map user-features
  principal
  (list 50 uint)
)

;; Read-only functions
(define-read-only (get-feature (feature-id uint))
  (ok (map-get? features feature-id))
)

(define-read-only (get-user-feature-access (user principal) (feature-id uint))
  (ok (map-get? user-feature-access {user: user, feature-id: feature-id}))
)

(define-read-only (get-user-momentum (user principal))
  (ok (map-get? user-momentum user))
)

(define-read-only (get-feature-users (feature-id uint))
  (ok (default-to (list) (map-get? feature-users feature-id)))
)

(define-read-only (get-user-features (user principal))
  (ok (default-to (list) (map-get? user-features user)))
)

(define-read-only (get-global-rollout-percentage)
  (ok (var-get global-rollout-percentage))
)

(define-read-only (get-feature-counter)
  (ok (var-get feature-counter))
)

(define-read-only (get-total-activations)
  (ok (var-get total-activations))
)

(define-read-only (get-momentum-multiplier)
  (ok (var-get momentum-multiplier))
)

;; Private functions
(define-private (generate-random-percentage (user principal) (feature-id uint))
  (let
    (
      (user-buff (unwrap-panic (to-consensus-buff? user)))
      (combined-seed (+ feature-id burn-block-height))
    )
    (mod combined-seed u100)
  )
)

(define-private (check-rollout-eligibility (user principal) (feature-id uint) (rollout-percentage uint))
  (let
    (
      (random-value (generate-random-percentage user feature-id))
      (momentum-data (default-to {score: u0, streak: u0, last-activity: u0, total-features-unlocked: u0} (map-get? user-momentum user)))
      (momentum-boost (/ (get score momentum-data) u10))
      (effective-percentage (+ rollout-percentage momentum-boost))
    )
    (< random-value effective-percentage)
  )
)

(define-private (add-user-to-feature (feature-id uint) (user principal))
  (let
    (
      (current-users (default-to (list) (map-get? feature-users feature-id)))
    )
    (map-set feature-users feature-id (unwrap-panic (as-max-len? (append current-users user) u200)))
  )
)

(define-private (add-feature-to-user (user principal) (feature-id uint))
  (let
    (
      (current-features (default-to (list) (map-get? user-features user)))
    )
    (map-set user-features user (unwrap-panic (as-max-len? (append current-features feature-id) u50)))
  )
)

(define-private (update-momentum (user principal) (gained bool))
  (let
    (
      (current-momentum (default-to {score: u0, streak: u0, last-activity: u0, total-features-unlocked: u0} (map-get? user-momentum user)))
      (blocks-since-last (- burn-block-height (get last-activity current-momentum)))
      (streak-broken (> blocks-since-last u1000))
      (new-streak (if gained (if streak-broken u1 (+ (get streak current-momentum) u1)) u0))
      (score-change (if gained u10 u0))
      (new-score (+ (get score current-momentum) score-change))
      (new-unlocked (if gained (+ (get total-features-unlocked current-momentum) u1) (get total-features-unlocked current-momentum)))
    )
    (map-set user-momentum user {
      score: new-score,
      streak: new-streak,
      last-activity: burn-block-height,
      total-features-unlocked: new-unlocked
    })
  )
)

;; Public functions
(define-public (create-feature (name (string-ascii 100)) (description (string-ascii 500)) (rollout-percentage uint))
  (let
    (
      (feature-id (+ (var-get feature-counter) u1))
    )
    (asserts! (<= rollout-percentage u100) err-invalid-percentage)
    (map-set features feature-id {
      name: name,
      description: description,
      created-by: tx-sender,
      created-at: burn-block-height,
      enabled: true,
      rollout-percentage: rollout-percentage,
      activation-count: u0
    })
    (var-set feature-counter feature-id)
    (ok feature-id)
  )
)

(define-public (check-feature-access (feature-id uint))
  (let
    (
      (feature-data (unwrap! (map-get? features feature-id) err-not-found))
      (rollout-percentage (get rollout-percentage feature-data))
      (has-access (check-rollout-eligibility tx-sender feature-id rollout-percentage))
    )
    (asserts! (get enabled feature-data) err-feature-disabled)
    (map-set user-feature-access {user: tx-sender, feature-id: feature-id} {
      has-access: has-access,
      activated-at: (if has-access (some burn-block-height) none),
      last-checked: burn-block-height,
      momentum-score: (default-to u0 (get score (map-get? user-momentum tx-sender)))
    })
    (if has-access
      (begin
        (add-user-to-feature feature-id tx-sender)
        (add-feature-to-user tx-sender feature-id)
        (update-momentum tx-sender true)
        (map-set features feature-id (merge feature-data {activation-count: (+ (get activation-count feature-data) u1)}))
        (var-set total-activations (+ (var-get total-activations) u1))
        (ok true)
      )
      (ok false)
    )
  )
)

(define-public (force-enable-feature (user principal) (feature-id uint))
  (let
    (
      (feature-data (unwrap! (map-get? features feature-id) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set user-feature-access {user: user, feature-id: feature-id} {
      has-access: true,
      activated-at: (some burn-block-height),
      last-checked: burn-block-height,
      momentum-score: u0
    })
    (add-user-to-feature feature-id user)
    (add-feature-to-user user feature-id)
    (ok true)
  )
)

(define-public (update-feature-rollout (feature-id uint) (new-percentage uint))
  (let
    (
      (feature-data (unwrap! (map-get? features feature-id) err-not-found))
    )
    (asserts! (is-eq (get created-by feature-data) tx-sender) err-unauthorized)
    (asserts! (<= new-percentage u100) err-invalid-percentage)
    (map-set features feature-id (merge feature-data {rollout-percentage: new-percentage}))
    (ok true)
  )
)

(define-public (toggle-feature (feature-id uint))
  (let
    (
      (feature-data (unwrap! (map-get? features feature-id) err-not-found))
    )
    (asserts! (is-eq (get created-by feature-data) tx-sender) err-unauthorized)
    (map-set features feature-id (merge feature-data {enabled: (not (get enabled feature-data))}))
    (ok (not (get enabled feature-data)))
  )
)

(define-public (boost-user-momentum (user principal) (points uint))
  (let
    (
      (current-momentum (default-to {score: u0, streak: u0, last-activity: u0, total-features-unlocked: u0} (map-get? user-momentum user)))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set user-momentum user (merge current-momentum {score: (+ (get score current-momentum) points)}))
    (ok true)
  )
)

(define-public (set-global-rollout-percentage (percentage uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= percentage u100) err-invalid-percentage)
    (var-set global-rollout-percentage percentage)
    (ok true)
  )
)

(define-public (set-momentum-multiplier (multiplier uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set momentum-multiplier multiplier)
    (ok true)
  )
)

;; title: motivation-feature-flag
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

