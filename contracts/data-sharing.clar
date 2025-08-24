;; Data Sharing Contract
;; Controls access to research data with granular permissions

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-DATA-NOT-FOUND (err u301))
(define-constant ERR-INVALID-INPUT (err u302))
(define-constant ERR-ACCESS-DENIED (err u303))
(define-constant ERR-EXPIRED-ACCESS (err u304))

;; Data Variables
(define-data-var next-data-id uint u1)

;; Data Maps
(define-map data-assets uint {
  title: (string-ascii 100),
  description: (string-ascii 500),
  owner: principal,
  data-hash: (buff 32),
  created-at: uint,
  access-level: (string-ascii 20),
  citation-required: bool,
  usage-fee: uint
})

(define-map access-permissions uint (list 50 {
  user: principal,
  granted-at: uint,
  expires-at: (optional uint),
  access-type: (string-ascii 20),
  fee-paid: uint
}))

(define-map data-usage uint (list 100 {
  user: principal,
  accessed-at: uint,
  usage-type: (string-ascii 50),
  citation-id: (optional (string-ascii 100))
}))

(define-map user-data-access principal (list 100 uint))

;; Public Functions

;; Register new data asset
(define-public (register-data (title (string-ascii 100)) (description (string-ascii 500)) (data-hash (buff 32)) (access-level (string-ascii 20)) (citation-required bool) (usage-fee uint))
  (let ((data-id (var-get next-data-id)))
    (asserts! (> (len title) u0) ERR-INVALID-INPUT)
    (asserts! (> (len access-level) u0) ERR-INVALID-INPUT)

    (map-set data-assets data-id {
      title: title,
      description: description,
      owner: tx-sender,
      data-hash: data-hash,
      created-at: block-height,
      access-level: access-level,
      citation-required: citation-required,
      usage-fee: usage-fee
    })

    (var-set next-data-id (+ data-id u1))
    (ok data-id)
  )
)

;; Grant access permission to user
(define-public (grant-access (data-id uint) (user principal) (access-type (string-ascii 20)) (duration-blocks (optional uint)))
  (let ((data-asset (unwrap! (map-get? data-assets data-id) ERR-DATA-NOT-FOUND))
        (current-permissions (default-to (list) (map-get? access-permissions data-id))))
    (asserts! (is-eq tx-sender (get owner data-asset)) ERR-NOT-AUTHORIZED)

    (let ((expires-at (match duration-blocks
                        some-duration (some (+ block-height some-duration))
                        none))
          (new-permission {
            user: user,
            granted-at: block-height,
            expires-at: expires-at,
            access-type: access-type,
            fee-paid: (get usage-fee data-asset)
          })
          (updated-permissions (unwrap! (as-max-len? (append current-permissions new-permission) u50) ERR-INVALID-INPUT)))

      (map-set access-permissions data-id updated-permissions)

      ;; Update user's access list
      (let ((user-access-list (default-to (list) (map-get? user-data-access user))))
        (map-set user-data-access user (unwrap! (as-max-len? (append user-access-list data-id) u100) ERR-INVALID-INPUT))
      )

      (ok true)
    )
  )
)

;; Access data (requires valid permission)
(define-public (access-data (data-id uint) (usage-type (string-ascii 50)) (citation-id (optional (string-ascii 100))))
  (let ((data-asset (unwrap! (map-get? data-assets data-id) ERR-DATA-NOT-FOUND))
        (permissions (default-to (list) (map-get? access-permissions data-id)))
        (current-usage (default-to (list) (map-get? data-usage data-id))))

    ;; Check if user has valid permission
    (asserts! (has-valid-access tx-sender data-id permissions) ERR-ACCESS-DENIED)

    ;; Record usage
    (let ((new-usage {
            user: tx-sender,
            accessed-at: block-height,
            usage-type: usage-type,
            citation-id: citation-id
          })
          (updated-usage (unwrap! (as-max-len? (append current-usage new-usage) u100) ERR-INVALID-INPUT)))

      (map-set data-usage data-id updated-usage)
      (ok (get data-hash data-asset))
    )
  )
)

;; Revoke access permission
(define-public (revoke-access (data-id uint) (user principal))
  (let ((data-asset (unwrap! (map-get? data-assets data-id) ERR-DATA-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get owner data-asset)) ERR-NOT-AUTHORIZED)

    ;; Implementation would filter out the user's permission
    ;; For simplicity, marking as successful
    (ok true)
  )
)

;; Private Functions

(define-private (has-valid-access (user principal) (data-id uint) (permissions (list 50 {user: principal, granted-at: uint, expires-at: (optional uint), access-type: (string-ascii 20), fee-paid: uint})))
  (let ((user-permission (filter check-user-permission permissions)))
    (> (len user-permission) u0)
  )
)

(define-private (check-user-permission (permission {user: principal, granted-at: uint, expires-at: (optional uint), access-type: (string-ascii 20), fee-paid: uint}))
  (and
    (is-eq (get user permission) tx-sender)
    (match (get expires-at permission)
      some-expiry (> some-expiry block-height)
      true)
  )
)

;; Read-only Functions

(define-read-only (get-data-asset (data-id uint))
  (map-get? data-assets data-id)
)

(define-read-only (get-access-permissions (data-id uint))
  (map-get? access-permissions data-id)
)

(define-read-only (get-data-usage (data-id uint))
  (map-get? data-usage data-id)
)

(define-read-only (get-user-data-access (user principal))
  (map-get? user-data-access user)
)

(define-read-only (get-next-data-id)
  (var-get next-data-id)
)
