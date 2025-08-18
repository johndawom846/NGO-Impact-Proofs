(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-not-found (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-milestone-not-ready (err u106))
(define-constant err-already-verified (err u107))

(define-data-var next-campaign-id uint u1)
(define-data-var contract-balance uint u0)

(define-map campaigns 
  uint 
  {
    ngo: principal,
    title: (string-ascii 100),
    total-funding: uint,
    released-funding: uint,
    current-milestone: uint,
    total-milestones: uint,
    active: bool,
    created-at: uint
  })

(define-map milestones
  {campaign-id: uint, milestone-id: uint}
  {
    description: (string-ascii 200),
    funding-amount: uint,
    verified: bool,
    verified-by: (optional principal),
    verified-at: (optional uint)
  })

(define-map oracles principal bool)
(define-map ngo-reputation principal uint)

(define-read-only (get-campaign (campaign-id uint))
  (map-get? campaigns campaign-id))

(define-read-only (get-milestone (campaign-id uint) (milestone-id uint))
  (map-get? milestones {campaign-id: campaign-id, milestone-id: milestone-id}))

(define-read-only (is-oracle (user principal))
  (default-to false (map-get? oracles user)))

(define-read-only (get-ngo-reputation (ngo principal))
  (default-to u0 (map-get? ngo-reputation ngo)))

(define-read-only (get-contract-balance)
  (var-get contract-balance))

(define-public (add-oracle (oracle-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set oracles oracle-address true))))

(define-public (remove-oracle (oracle-address principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete oracles oracle-address))))

(define-public (create-campaign 
  (title (string-ascii 100))
  (total-funding uint)
  (milestone-descriptions (list 10 (string-ascii 200)))
  (milestone-amounts (list 10 uint)))
  (let 
    ((campaign-id (var-get next-campaign-id))
     (total-milestones (len milestone-descriptions)))
    (begin
      (asserts! (> total-funding u0) err-invalid-amount)
      (asserts! (is-eq (len milestone-descriptions) (len milestone-amounts)) err-invalid-amount)
      (asserts! (> total-milestones u0) err-invalid-amount)
      (asserts! (<= total-milestones u10) err-invalid-amount)
      (map-set campaigns campaign-id {
        ngo: tx-sender,
        title: title,
        total-funding: total-funding,
        released-funding: u0,
        current-milestone: u1,
        total-milestones: total-milestones,
        active: true,
        created-at: stacks-block-height
      })
      (try! (create-milestones campaign-id milestone-descriptions milestone-amounts u1))
      (var-set next-campaign-id (+ campaign-id u1))
      (ok campaign-id))))

(define-private (create-milestones 
  (campaign-id uint)
  (descriptions (list 10 (string-ascii 200)))
  (amounts (list 10 uint))
  (milestone-id uint))
  (let ((result (fold create-milestone-from-lists 
                    descriptions
                    {
                      campaign-id: campaign-id, 
                      milestone-id: milestone-id, 
                      amounts: amounts,
                      amounts-index: u0,
                      success: true
                    })))
    (if (get success result)
      (ok true)
      err-invalid-amount)))

(define-private (create-milestone-from-lists
  (description (string-ascii 200))
  (acc {campaign-id: uint, milestone-id: uint, amounts: (list 10 uint), amounts-index: uint, success: bool}))
  (if (get success acc)
    (match (element-at (get amounts acc) (get amounts-index acc))
      amount
      (begin
        (map-set milestones 
          {campaign-id: (get campaign-id acc), milestone-id: (get milestone-id acc)}
          {
            description: description,
            funding-amount: amount,
            verified: false,
            verified-by: none,
            verified-at: none
          })
        {
          campaign-id: (get campaign-id acc),
          milestone-id: (+ (get milestone-id acc) u1),
          amounts: (get amounts acc),
          amounts-index: (+ (get amounts-index acc) u1),
          success: true
        })
      (merge acc {success: false}))
    acc))

(define-public (fund-campaign (campaign-id uint) (amount uint))
  (let ((campaign-info (unwrap! (map-get? campaigns campaign-id) err-not-found)))
    (begin
      (asserts! (> amount u0) err-invalid-amount)
      (asserts! (get active campaign-info) err-not-found)
      (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
      (var-set contract-balance (+ (var-get contract-balance) amount))
      (ok true))))

(define-public (verify-milestone (campaign-id uint) (milestone-id uint))
  (let 
    ((campaign-info (unwrap! (map-get? campaigns campaign-id) err-not-found))
     (milestone-info (unwrap! (map-get? milestones 
       {campaign-id: campaign-id, milestone-id: milestone-id}) err-not-found)))
    (begin
      (asserts! (is-oracle tx-sender) err-unauthorized)
      (asserts! (get active campaign-info) err-not-found)
      (asserts! (is-eq milestone-id (get current-milestone campaign-info)) err-milestone-not-ready)
      (asserts! (not (get verified milestone-info)) err-already-verified)
      (map-set milestones 
        {campaign-id: campaign-id, milestone-id: milestone-id}
        (merge milestone-info {
          verified: true,
          verified-by: (some tx-sender),
          verified-at: (some stacks-block-height)
        }))
      (try! (release-milestone-funding campaign-id milestone-id))
      (ok true))))

(define-private (release-milestone-funding (campaign-id uint) (milestone-id uint))
  (let 
    ((campaign-info (unwrap! (map-get? campaigns campaign-id) err-not-found))
     (milestone-info (unwrap! (map-get? milestones 
       {campaign-id: campaign-id, milestone-id: milestone-id}) err-not-found))
     (funding-amount (get funding-amount milestone-info))
     (ngo-address (get ngo campaign-info)))
    (begin
      (asserts! (>= (var-get contract-balance) funding-amount) err-insufficient-funds)
      (try! (as-contract (stx-transfer? funding-amount tx-sender ngo-address)))
      (var-set contract-balance (- (var-get contract-balance) funding-amount))
      (map-set campaigns campaign-id 
        (merge campaign-info {
          released-funding: (+ (get released-funding campaign-info) funding-amount),
          current-milestone: (+ milestone-id u1)
        }))
      (map-set ngo-reputation ngo-address 
        (+ (get-ngo-reputation ngo-address) u1))
      (if (is-eq milestone-id (get total-milestones campaign-info))
        (map-set campaigns campaign-id (merge campaign-info {active: false}))
        true)
      (ok true))))

(define-public (emergency-pause (campaign-id uint))
  (let ((campaign-info (unwrap! (map-get? campaigns campaign-id) err-not-found)))
    (begin
      (asserts! (is-eq tx-sender contract-owner) err-owner-only)
      (ok (map-set campaigns campaign-id (merge campaign-info {active: false}))))))

(define-public (withdraw-excess-funds (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (>= (var-get contract-balance) amount) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    (var-set contract-balance (- (var-get contract-balance) amount))
    (ok true)))
