(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-not-found (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-milestone-not-ready (err u106))
(define-constant err-already-verified (err u107))

(define-constant err-already-voted (err u108))
(define-constant err-voting-closed (err u109))
(define-constant err-insufficient-votes (err u110))
(define-constant voting-threshold-percent u60)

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


(define-map donor-contributions
  {campaign-id: uint, donor: principal}
  {total-amount: uint, milestones-funded: (list 10 uint)})

(define-map milestone-votes
  {campaign-id: uint, milestone-id: uint}
  {yes-votes: uint, no-votes: uint, total-weight: uint, voting-active: bool})

(define-map donor-votes
  {campaign-id: uint, milestone-id: uint, donor: principal}
  {vote: bool, weight: uint, voted-at: uint})

(define-read-only (get-donor-contribution (campaign-id uint) (donor principal))
  (map-get? donor-contributions {campaign-id: campaign-id, donor: donor}))

(define-read-only (get-milestone-votes (campaign-id uint) (milestone-id uint))
  (map-get? milestone-votes {campaign-id: campaign-id, milestone-id: milestone-id}))

(define-read-only (get-donor-vote (campaign-id uint) (milestone-id uint) (donor principal))
  (map-get? donor-votes {campaign-id: campaign-id, milestone-id: milestone-id, donor: donor}))

(define-read-only (calculate-vote-result (campaign-id uint) (milestone-id uint))
  (let ((vote-info (unwrap! (get-milestone-votes campaign-id milestone-id) (err u404))))
    (if (> (get total-weight vote-info) u0)
      (ok (>= (* (get yes-votes vote-info) u100) 
              (* (get total-weight vote-info) voting-threshold-percent)))
      (ok false))))

(define-private (update-donor-contribution (campaign-id uint) (donor principal) (amount uint))
  (let ((existing (default-to {total-amount: u0, milestones-funded: (list)} 
                              (get-donor-contribution campaign-id donor))))
    (map-set donor-contributions {campaign-id: campaign-id, donor: donor}
      {total-amount: (+ (get total-amount existing) amount),
       milestones-funded: (get milestones-funded existing)})))

(define-public (vote-on-milestone (campaign-id uint) (milestone-id uint) (approve bool))
  (let ((campaign-info (unwrap! (get-campaign campaign-id) err-not-found))
        (donor-contribution (unwrap! (get-donor-contribution campaign-id tx-sender) err-unauthorized))
        (current-votes (default-to {yes-votes: u0, no-votes: u0, total-weight: u0, voting-active: true}
                                   (get-milestone-votes campaign-id milestone-id)))
        (vote-weight (get total-amount donor-contribution)))
    (begin
      (asserts! (get active campaign-info) err-not-found)
      (asserts! (is-eq milestone-id (get current-milestone campaign-info)) err-milestone-not-ready)
      (asserts! (> vote-weight u0) err-unauthorized)
      (asserts! (get voting-active current-votes) err-voting-closed)
      (asserts! (is-none (get-donor-vote campaign-id milestone-id tx-sender)) err-already-voted)
      (map-set donor-votes {campaign-id: campaign-id, milestone-id: milestone-id, donor: tx-sender}
        {vote: approve, weight: vote-weight, voted-at: stacks-block-height})
      (map-set milestone-votes {campaign-id: campaign-id, milestone-id: milestone-id}
        {yes-votes: (+ (get yes-votes current-votes) (if approve vote-weight u0)),
         no-votes: (+ (get no-votes current-votes) (if approve u0 vote-weight)),
         total-weight: (+ (get total-weight current-votes) vote-weight),
         voting-active: true})
      (ok true))))

(define-public (finalize-milestone-vote (campaign-id uint) (milestone-id uint))
  (let ((vote-result (unwrap! (calculate-vote-result campaign-id milestone-id) err-not-found)))
    (begin
      (map-set milestone-votes {campaign-id: campaign-id, milestone-id: milestone-id}
        (merge (unwrap! (get-milestone-votes campaign-id milestone-id) err-not-found)
               {voting-active: false}))
      (if vote-result
        (verify-milestone campaign-id milestone-id)
        (ok false)))))

(define-map impact-reports
  {campaign-id: uint, milestone-id: uint}
  {
    beneficiaries-served: uint,
    resources-deployed: uint,
    impact-description: (string-ascii 300),
    submitted-by: principal,
    submitted-at: uint
  })

(define-read-only (get-impact-report (campaign-id uint) (milestone-id uint))
  (map-get? impact-reports {campaign-id: campaign-id, milestone-id: milestone-id}))

(define-public (submit-impact-report 
  (campaign-id uint) 
  (milestone-id uint)
  (beneficiaries-served uint)
  (resources-deployed uint)
  (impact-description (string-ascii 300)))
  (let 
    ((campaign-info (unwrap! (map-get? campaigns campaign-id) err-not-found))
     (milestone-info (unwrap! (map-get? milestones 
       {campaign-id: campaign-id, milestone-id: milestone-id}) err-not-found))
     (existing-report (map-get? impact-reports {campaign-id: campaign-id, milestone-id: milestone-id})))
    (begin
      (asserts! (is-eq tx-sender (get ngo campaign-info)) err-unauthorized)
      (asserts! (get verified milestone-info) err-milestone-not-ready)
      (asserts! (is-none existing-report) err-already-exists)
      (ok (map-set impact-reports 
        {campaign-id: campaign-id, milestone-id: milestone-id}
        {
          beneficiaries-served: beneficiaries-served,
          resources-deployed: resources-deployed,
          impact-description: impact-description,
          submitted-by: tx-sender,
          submitted-at: stacks-block-height
        })))))