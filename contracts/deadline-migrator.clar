;; Deadline Migrator Contract
;; Rolls due dates forward on successful CI

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-invalid-date (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-deadline-passed (err u205))

;; Data Variables
(define-data-var deadline-counter uint u0)
(define-data-var extension-days uint u7) ;; Default 7 days extension
(define-data-var ci-status-enabled bool true)
(define-data-var total-extensions uint u0)

;; Data Maps
(define-map deadlines
  uint
  {
    title: (string-ascii 200),
    owner: principal,
    original-deadline: uint,
    current-deadline: uint,
    created-at: uint,
    status: (string-ascii 20),
    ci-passing: bool,
    extension-count: uint,
    last-extended-at: (optional uint)
  }
)

(define-map deadline-history
  uint
  (list 50 {timestamp: uint, old-deadline: uint, new-deadline: uint, reason: (string-ascii 100)})
)

(define-map user-deadlines
  principal
  (list 100 uint)
)

(define-map ci-builds
  uint
  {
    deadline-id: uint,
    build-number: uint,
    status: (string-ascii 20),
    triggered-at: uint,
    completed-at: (optional uint)
  }
)

(define-map deadline-ci-mapping
  uint
  (list 50 uint)
)

;; Read-only functions
(define-read-only (get-deadline (deadline-id uint))
  (ok (map-get? deadlines deadline-id))
)

(define-read-only (get-deadline-history (deadline-id uint))
  (ok (default-to (list) (map-get? deadline-history deadline-id)))
)

(define-read-only (get-user-deadlines (user principal))
  (ok (default-to (list) (map-get? user-deadlines user)))
)

(define-read-only (get-ci-build (build-id uint))
  (ok (map-get? ci-builds build-id))
)

(define-read-only (get-deadline-builds (deadline-id uint))
  (ok (default-to (list) (map-get? deadline-ci-mapping deadline-id)))
)

(define-read-only (get-extension-days)
  (ok (var-get extension-days))
)

(define-read-only (get-deadline-counter)
  (ok (var-get deadline-counter))
)

(define-read-only (get-total-extensions)
  (ok (var-get total-extensions))
)

(define-read-only (is-deadline-expired (deadline-id uint))
  (match (map-get? deadlines deadline-id)
    deadline-data (ok (> burn-block-height (get current-deadline deadline-data)))
    (ok false)
  )
)

;; Private functions
(define-private (add-to-user-deadlines (user principal) (deadline-id uint))
  (let
    (
      (current-deadlines (default-to (list) (map-get? user-deadlines user)))
    )
    (map-set user-deadlines user (unwrap-panic (as-max-len? (append current-deadlines deadline-id) u100)))
  )
)

(define-private (add-to-deadline-history (deadline-id uint) (old-deadline uint) (new-deadline uint) (reason (string-ascii 100)))
  (let
    (
      (current-history (default-to (list) (map-get? deadline-history deadline-id)))
      (new-entry {timestamp: burn-block-height, old-deadline: old-deadline, new-deadline: new-deadline, reason: reason})
    )
    (map-set deadline-history deadline-id (unwrap-panic (as-max-len? (append current-history new-entry) u50)))
  )
)

(define-private (calculate-new-deadline (current-deadline uint))
  (+ current-deadline (* (var-get extension-days) u144)) ;; Assuming ~144 blocks per day
)

(define-private (add-build-to-deadline (deadline-id uint) (build-id uint))
  (let
    (
      (current-builds (default-to (list) (map-get? deadline-ci-mapping deadline-id)))
    )
    (map-set deadline-ci-mapping deadline-id (unwrap-panic (as-max-len? (append current-builds build-id) u50)))
  )
)

;; Public functions
(define-public (create-deadline (title (string-ascii 200)) (deadline-block uint))
  (let
    (
      (deadline-id (+ (var-get deadline-counter) u1))
    )
    (asserts! (> deadline-block burn-block-height) err-invalid-date)
    (map-set deadlines deadline-id {
      title: title,
      owner: tx-sender,
      original-deadline: deadline-block,
      current-deadline: deadline-block,
      created-at: burn-block-height,
      status: "active",
      ci-passing: false,
      extension-count: u0,
      last-extended-at: none
    })
    (add-to-user-deadlines tx-sender deadline-id)
    (var-set deadline-counter deadline-id)
    (ok deadline-id)
  )
)

(define-public (trigger-ci-build (deadline-id uint) (build-number uint))
  (let
    (
      (deadline-data (unwrap! (map-get? deadlines deadline-id) err-not-found))
      (build-id (+ deadline-id (* build-number u1000000)))
    )
    (asserts! (is-eq (get owner deadline-data) tx-sender) err-unauthorized)
    (map-set ci-builds build-id {
      deadline-id: deadline-id,
      build-number: build-number,
      status: "running",
      triggered-at: burn-block-height,
      completed-at: none
    })
    (add-build-to-deadline deadline-id build-id)
    (ok build-id)
  )
)

(define-public (complete-ci-build (build-id uint) (success bool))
  (let
    (
      (build-data (unwrap! (map-get? ci-builds build-id) err-not-found))
      (deadline-id (get deadline-id build-data))
      (deadline-data (unwrap! (map-get? deadlines deadline-id) err-not-found))
    )
    (asserts! (is-eq (get owner deadline-data) tx-sender) err-unauthorized)
    (map-set ci-builds build-id (merge build-data {
      status: (if success "passed" "failed"),
      completed-at: (some burn-block-height)
    }))
    (map-set deadlines deadline-id (merge deadline-data {ci-passing: success}))
    (if (and success (var-get ci-status-enabled))
      (begin
        (try! (extend-deadline deadline-id "CI passed"))
        (ok true)
      )
      (ok true)
    )
  )
)

(define-public (extend-deadline (deadline-id uint) (reason (string-ascii 100)))
  (let
    (
      (deadline-data (unwrap! (map-get? deadlines deadline-id) err-not-found))
      (old-deadline (get current-deadline deadline-data))
      (new-deadline (calculate-new-deadline old-deadline))
    )
    (asserts! (is-eq (get owner deadline-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status deadline-data) "active") (err u206))
    (map-set deadlines deadline-id (merge deadline-data {
      current-deadline: new-deadline,
      extension-count: (+ (get extension-count deadline-data) u1),
      last-extended-at: (some burn-block-height)
    }))
    (add-to-deadline-history deadline-id old-deadline new-deadline reason)
    (var-set total-extensions (+ (var-get total-extensions) u1))
    (ok new-deadline)
  )
)

(define-public (manual-extend-deadline (deadline-id uint) (blocks uint) (reason (string-ascii 100)))
  (let
    (
      (deadline-data (unwrap! (map-get? deadlines deadline-id) err-not-found))
      (old-deadline (get current-deadline deadline-data))
      (new-deadline (+ old-deadline blocks))
    )
    (asserts! (is-eq (get owner deadline-data) tx-sender) err-unauthorized)
    (map-set deadlines deadline-id (merge deadline-data {
      current-deadline: new-deadline,
      extension-count: (+ (get extension-count deadline-data) u1),
      last-extended-at: (some burn-block-height)
    }))
    (add-to-deadline-history deadline-id old-deadline new-deadline reason)
    (ok new-deadline)
  )
)

(define-public (mark-deadline-complete (deadline-id uint))
  (let
    (
      (deadline-data (unwrap! (map-get? deadlines deadline-id) err-not-found))
    )
    (asserts! (is-eq (get owner deadline-data) tx-sender) err-unauthorized)
    (map-set deadlines deadline-id (merge deadline-data {status: "completed"}))
    (ok true)
  )
)

(define-public (mark-deadline-cancelled (deadline-id uint))
  (let
    (
      (deadline-data (unwrap! (map-get? deadlines deadline-id) err-not-found))
    )
    (asserts! (is-eq (get owner deadline-data) tx-sender) err-unauthorized)
    (map-set deadlines deadline-id (merge deadline-data {status: "cancelled"}))
    (ok true)
  )
)

(define-public (set-extension-days (days uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= days u1) (<= days u30)) (err u207))
    (var-set extension-days days)
    (ok true)
  )
)

(define-public (toggle-ci-status-enabled)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set ci-status-enabled (not (var-get ci-status-enabled)))
    (ok (var-get ci-status-enabled))
  )
)

;; title: deadline-migrator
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

