;; title: badge-auction
;; version: 1.0.0
;; summary: Auction engine handling bids and settlements for badge
;; description: This contract provides an auction system for health badge issuance rights,
;;              enabling healthcare providers and organizations to fairly distribute badge
;;              credentials through transparent auctions with automated settlement.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-auction-not-found (err u102))
(define-constant err-auction-ended (err u103))
(define-constant err-auction-not-ended (err u104))
(define-constant err-auction-settled (err u105))
(define-constant err-bid-too-low (err u106))
(define-constant err-invalid-params (err u107))
(define-constant err-provider-not-found (err u108))
(define-constant err-provider-exists (err u109))
(define-constant err-invalid-badge-category (err u110))

;; Minimum auction duration (in blocks)
(define-constant min-auction-duration u100)

;; Data Variables
(define-data-var auction-id-nonce uint u0)
(define-data-var bid-id-nonce uint u0)
(define-data-var platform-fee uint u200) ;; 2% in basis points
(define-data-var platform-paused bool false)
(define-data-var total-fees-collected uint u0)

;; Data Maps

;; Healthcare provider registry
(define-map healthcare-providers
  principal
  {
    name: (string-ascii 64),
    category: (string-ascii 32),
    registered-at: uint,
    active: bool,
    total-auctions-created: uint,
    verification-status: bool
  }
)

;; Badge auction records
(define-map badge-auctions
  uint
  {
    creator: principal,
    badge-category: (string-ascii 32),
    badge-tier: (string-ascii 16),
    min-bid: uint,
    start-block: uint,
    end-block: uint,
    status: (string-ascii 16),
    metadata-hash: (buff 32),
    winner: (optional principal),
    winning-bid-amount: (optional uint),
    total-bids: uint
  }
)

;; Bid records
(define-map auction-bids
  uint
  {
    auction-id: uint,
    bidder: principal,
    amount: uint,
    bid-time: uint,
    withdrawn: bool
  }
)

;; Track current highest bid per auction
(define-map highest-bids
  uint
  { bid-id: uint, bidder: principal, amount: uint }
)

;; Track all bids for an auction
(define-map auction-bid-list
  uint
  (list 150 uint)
)

;; Track bids by bidder
(define-map bidder-bid-list
  principal
  (list 75 uint)
)

;; Administrators
(define-map administrators
  principal
  bool
)

;; Badge issuance rights tracking
(define-map badge-rights
  { winner: principal, category: (string-ascii 32) }
  { auction-id: uint, expires-at: uint, active: bool }
)

;; Private Functions

(define-private (is-contract-owner (caller principal))
  (is-eq caller contract-owner)
)

(define-private (is-administrator (caller principal))
  (default-to false (map-get? administrators caller))
)

(define-private (is-verified-provider (provider principal))
  (match (map-get? healthcare-providers provider)
    provider-data (and (get active provider-data) (get verification-status provider-data))
    false
  )
)

(define-private (increment-auction-id)
  (let ((current-id (var-get auction-id-nonce)))
    (var-set auction-id-nonce (+ current-id u1))
    current-id
  )
)

(define-private (increment-bid-id)
  (let ((current-id (var-get bid-id-nonce)))
    (var-set bid-id-nonce (+ current-id u1))
    current-id
  )
)

(define-private (calculate-fee (amount uint))
  (/ (* amount (var-get platform-fee)) u10000)
)

(define-private (is-auction-active (auction-id uint))
  (match (map-get? badge-auctions auction-id)
    auction
      (and
        (is-eq (get status auction) "active")
        (>= stacks-block-height (get start-block auction))
        (< stacks-block-height (get end-block auction))
      )
    false
  )
)

(define-private (is-auction-ended (auction-id uint))
  (match (map-get? badge-auctions auction-id)
    auction (>= stacks-block-height (get end-block auction))
    false
  )
)

;; Public Functions

;; Initialize owner as admin
(map-set administrators contract-owner true)

;; Admin management
(define-public (set-administrator (admin principal) (status bool))
  (begin
    (asserts! (is-contract-owner tx-sender) err-owner-only)
    (ok (map-set administrators admin status))
  )
)

;; Platform management
(define-public (set-platform-status (paused bool))
  (begin
    (asserts! (or (is-contract-owner tx-sender) (is-administrator tx-sender)) err-not-authorized)
    (ok (var-set platform-paused paused))
  )
)

(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-contract-owner tx-sender) err-owner-only)
    (asserts! (<= new-fee u500) err-invalid-params) ;; Max 5%
    (ok (var-set platform-fee new-fee))
  )
)

;; Provider registration
(define-public (register-provider
    (name (string-ascii 64))
    (category (string-ascii 32))
  )
  (begin
    (asserts! (not (var-get platform-paused)) err-not-authorized)
    (asserts! (is-none (map-get? healthcare-providers tx-sender)) err-provider-exists)
    (asserts! (> (len name) u0) err-invalid-params)
    (asserts! (> (len category) u0) err-invalid-params)
    (ok (map-set healthcare-providers tx-sender
      {
        name: name,
        category: category,
        registered-at: stacks-block-height,
        active: true,
        total-auctions-created: u0,
        verification-status: false
      }
    ))
  )
)

;; Verify provider (admin only)
(define-public (verify-provider (provider principal) (verified bool))
  (let
    (
      (provider-data (unwrap! (map-get? healthcare-providers provider) err-provider-not-found))
    )
    (asserts! (or (is-contract-owner tx-sender) (is-administrator tx-sender)) err-not-authorized)
    (ok (map-set healthcare-providers provider (merge provider-data { verification-status: verified })))
  )
)

;; Create badge auction
(define-public (create-badge-auction
    (badge-category (string-ascii 32))
    (badge-tier (string-ascii 16))
    (min-bid uint)
    (duration uint)
    (metadata-hash (buff 32))
  )
  (let
    (
      (auction-id (increment-auction-id))
      (provider-data (unwrap! (map-get? healthcare-providers tx-sender) err-provider-not-found))
    )
    (asserts! (not (var-get platform-paused)) err-not-authorized)
    (asserts! (is-verified-provider tx-sender) err-not-authorized)
    (asserts! (>= duration min-auction-duration) err-invalid-params)
    (asserts! (> min-bid u0) err-invalid-params)
    (asserts! (> (len badge-category) u0) err-invalid-badge-category)
    
    (map-set badge-auctions auction-id
      {
        creator: tx-sender,
        badge-category: badge-category,
        badge-tier: badge-tier,
        min-bid: min-bid,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height duration),
        status: "active",
        metadata-hash: metadata-hash,
        winner: none,
        winning-bid-amount: none,
        total-bids: u0
      }
    )
    
    (map-set healthcare-providers tx-sender
      (merge provider-data { total-auctions-created: (+ (get total-auctions-created provider-data) u1) })
    )
    (ok auction-id)
  )
)

;; Submit bid
(define-public (submit-bid (auction-id uint) (amount uint))
  (let
    (
      (auction (unwrap! (map-get? badge-auctions auction-id) err-auction-not-found))
      (bid-id (increment-bid-id))
      (current-highest (map-get? highest-bids auction-id))
      (min-required
        (match current-highest
          highest (+ (get amount highest) u1)
          (get min-bid auction)
        )
      )
      (existing-auction-bids (default-to (list) (map-get? auction-bid-list auction-id)))
      (existing-bidder-bids (default-to (list) (map-get? bidder-bid-list tx-sender)))
    )
    (asserts! (not (var-get platform-paused)) err-not-authorized)
    (asserts! (is-auction-active auction-id) err-auction-ended)
    (asserts! (>= amount min-required) err-bid-too-low)
    
    (map-set auction-bids bid-id
      {
        auction-id: auction-id,
        bidder: tx-sender,
        amount: amount,
        bid-time: stacks-block-height,
        withdrawn: false
      }
    )
    
    (map-set highest-bids auction-id
      { bid-id: bid-id, bidder: tx-sender, amount: amount }
    )
    
    (map-set auction-bid-list auction-id
      (unwrap-panic (as-max-len? (append existing-auction-bids bid-id) u150))
    )
    (map-set bidder-bid-list tx-sender
      (unwrap-panic (as-max-len? (append existing-bidder-bids bid-id) u75))
    )
    
    (map-set badge-auctions auction-id
      (merge auction { total-bids: (+ (get total-bids auction) u1) })
    )
    
    (ok bid-id)
  )
)

;; Settle auction
(define-public (settle-auction (auction-id uint))
  (let
    (
      (auction (unwrap! (map-get? badge-auctions auction-id) err-auction-not-found))
      (highest-bid-data (map-get? highest-bids auction-id))
    )
    (asserts! (is-auction-ended auction-id) err-auction-not-ended)
    (asserts! (is-eq (get status auction) "active") err-auction-settled)
    
    (match highest-bid-data
      winning-bid
        (let
          (
            (fee (calculate-fee (get amount winning-bid)))
            (rights-duration u10080) ;; ~1 week
          )
          (var-set total-fees-collected (+ (var-get total-fees-collected) fee))
          (map-set badge-auctions auction-id
            (merge auction
              {
                status: "settled",
                winner: (some (get bidder winning-bid)),
                winning-bid-amount: (some (get amount winning-bid))
              }
            )
          )
          (map-set badge-rights
            { winner: (get bidder winning-bid), category: (get badge-category auction) }
            {
              auction-id: auction-id,
              expires-at: (+ stacks-block-height rights-duration),
              active: true
            }
          )
          (ok true)
        )
      (begin
        (map-set badge-auctions auction-id (merge auction { status: "no-bids" }))
        (ok false)
      )
    )
  )
)

;; Cancel auction (only before bids)
(define-public (cancel-auction (auction-id uint))
  (let
    (
      (auction (unwrap! (map-get? badge-auctions auction-id) err-auction-not-found))
    )
    (asserts! (is-eq tx-sender (get creator auction)) err-not-authorized)
    (asserts! (is-eq (get total-bids auction) u0) err-invalid-params)
    (asserts! (is-eq (get status auction) "active") err-auction-settled)
    (ok (map-set badge-auctions auction-id (merge auction { status: "cancelled" })))
  )
)

;; Read-only Functions

(define-read-only (get-auction (auction-id uint))
  (map-get? badge-auctions auction-id)
)

(define-read-only (get-bid (bid-id uint))
  (map-get? auction-bids bid-id)
)

(define-read-only (get-provider (provider principal))
  (map-get? healthcare-providers provider)
)

(define-read-only (get-highest-bid (auction-id uint))
  (map-get? highest-bids auction-id)
)

(define-read-only (get-auction-bids (auction-id uint))
  (map-get? auction-bid-list auction-id)
)

(define-read-only (get-bidder-bids (bidder principal))
  (map-get? bidder-bid-list bidder)
)

(define-read-only (get-badge-rights (winner principal) (category (string-ascii 32)))
  (map-get? badge-rights { winner: winner, category: category })
)

(define-read-only (check-auction-active (auction-id uint))
  (ok (is-auction-active auction-id))
)

(define-read-only (check-auction-ended (auction-id uint))
  (ok (is-auction-ended auction-id))
)

(define-read-only (get-platform-stats)
  (ok {
    total-auctions: (var-get auction-id-nonce),
    total-bids: (var-get bid-id-nonce),
    fees-collected: (var-get total-fees-collected),
    platform-fee-rate: (var-get platform-fee),
    paused: (var-get platform-paused)
  })
)

(define-read-only (is-admin (address principal))
  (default-to false (map-get? administrators address))
)

(define-read-only (get-next-auction-id)
  (var-get auction-id-nonce)
)

(define-read-only (get-next-bid-id)
  (var-get bid-id-nonce)
)

(define-read-only (get-contract-owner)
  contract-owner
)

(define-read-only (is-platform-paused)
  (var-get platform-paused)
)

