(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))

(define-constant badge-bronze u1)
(define-constant badge-silver u2)
(define-constant badge-gold u3)
(define-constant badge-platinum u4)

(define-constant tier-bronze u100000000)
(define-constant tier-silver u500000000)
(define-constant tier-gold u1000000000)
(define-constant tier-platinum u5000000000)

(define-non-fungible-token donor-badge uint)
(define-data-var last-token-id uint u0)

(define-map donor-total-contributions principal uint)
(define-map donor-badge-level principal uint)
(define-map token-to-owner uint principal)

(define-read-only (get-last-token-id)
  (ok (var-get last-token-id)))

(define-read-only (get-token-uri (token-id uint))
  (ok (some "https://ngo-impact-proofs.xyz/badge-metadata/{id}")))

(define-read-only (get-owner (token-id uint))
  (ok (map-get? token-to-owner token-id)))

(define-read-only (get-donor-contributions (donor principal))
  (default-to u0 (map-get? donor-total-contributions donor)))

(define-read-only (get-donor-badge (donor principal))
  (map-get? donor-badge-level donor))

(define-read-only (calculate-badge-tier (total-contributed uint))
  (if (>= total-contributed tier-platinum)
    badge-platinum
    (if (>= total-contributed tier-gold)
      badge-gold
      (if (>= total-contributed tier-silver)
        badge-silver
        (if (>= total-contributed tier-bronze)
          badge-bronze
          u0)))))

(define-public (transfer (token-id uint) (sender principal) (recipient principal))
  (err err-unauthorized))

(define-private (mint-badge (donor principal) (badge-level uint))
  (let ((new-token-id (+ (var-get last-token-id) u1)))
    (try! (nft-mint? donor-badge new-token-id donor))
    (var-set last-token-id new-token-id)
    (map-set token-to-owner new-token-id donor)
    (map-set donor-badge-level donor badge-level)
    (ok new-token-id)))

(define-public (check-and-mint-badge (donor principal) (amount uint))
  (let ((current-total (get-donor-contributions donor))
        (new-total (+ current-total amount))
        (current-badge (default-to u0 (get-donor-badge donor)))
        (new-tier (calculate-badge-tier new-total)))
    (begin
      (map-set donor-total-contributions donor new-total)
      (if (and (> new-tier u0) (> new-tier current-badge))
        (mint-badge donor new-tier)
        (ok u0)))))
