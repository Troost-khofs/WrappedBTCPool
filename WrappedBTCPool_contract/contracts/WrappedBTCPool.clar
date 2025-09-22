
;; title: WrappedBTCPool
;; version: 1.0.0
;; summary: Cross-chain AMM liquidity pool for wrapped Bitcoin trading on Stacks
;; description: A decentralized automated market maker (AMM) that enables trading between
;;              wrapped Bitcoin and STX tokens with liquidity provision and fee collection.

;; traits
;; Define SIP-010 trait locally for development
(define-trait ft-trait
  (
    ;; Transfer from the caller to a new principal
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))

    ;; the human readable name of the token
    (get-name () (response (string-ascii 32) uint))

    ;; the ticker symbol, or empty if none
    (get-symbol () (response (string-ascii 32) uint))

    ;; the number of decimals used, e.g. 6 would mean 1_000_000 represents 1 token
    (get-decimals () (response uint uint))

    ;; the balance of the passed principal
    (get-balance (principal) (response uint uint))

    ;; the current total supply (which does not need to be a constant)
    (get-total-supply () (response uint uint))

    ;; an optional URI that represents metadata of this token
    (get-token-uri () (response (optional (string-utf8 256)) uint))
  )
)

;; token definitions
(define-fungible-token pool-token)

;; constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-AMOUNT (err u101))
(define-constant ERR-INSUFFICIENT-LIQUIDITY (err u102))
(define-constant ERR-SLIPPAGE-TOO-HIGH (err u103))
(define-constant ERR-POOL-NOT-INITIALIZED (err u104))
(define-constant ERR-ALREADY-INITIALIZED (err u105))
(define-constant ERR-ZERO-AMOUNT (err u106))
(define-constant ERR-INVALID-TOKEN (err u107))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant FEE-RATE u300) ;; 0.3% fee (300/100000)
(define-constant FEE-DENOMINATOR u100000)
(define-constant MINIMUM-LIQUIDITY u1000)

;; data vars
(define-data-var pool-initialized bool false)
(define-data-var reserve-x uint u0) ;; STX reserves
(define-data-var reserve-y uint u0) ;; Wrapped BTC reserves
(define-data-var total-supply uint u0)
(define-data-var paused bool false)

;; data maps
(define-map user-balances principal uint)
(define-map approved-tokens principal bool)

;; private functions

;; Get minimum of two values
(define-private (min (a uint) (b uint))
  (if (<= a b) a b)
)

;; Calculate square root using iterative Newton's method
(define-private (square-root (n uint))
  (if (<= n u1)
    n
    (let ((x (/ n u2)))
      (let ((x1 (/ (+ x (/ n x)) u2)))
        (let ((x2 (/ (+ x1 (/ n x1)) u2)))
          (let ((x3 (/ (+ x2 (/ n x2)) u2)))
            (let ((x4 (/ (+ x3 (/ n x3)) u2)))
              (let ((x5 (/ (+ x4 (/ n x4)) u2)))
                (let ((x6 (/ (+ x5 (/ n x5)) u2)))
                  x6
                )
              )
            )
          )
        )
      )
    )
  )
)

;; public functions

;; Initialize the pool with initial liquidity
(define-public (initialize-pool (initial-stx uint) (initial-wbtc uint) (wbtc-token <ft-trait>))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (var-get pool-initialized)) ERR-ALREADY-INITIALIZED)
    (asserts! (and (> initial-stx u0) (> initial-wbtc u0)) ERR-ZERO-AMOUNT)

    ;; Approve the wrapped BTC token
    (map-set approved-tokens (contract-of wbtc-token) true)

    ;; Calculate initial LP tokens (geometric mean)
    (let ((initial-liquidity (square-root (* initial-stx initial-wbtc))))
      (try! (stx-transfer? initial-stx tx-sender (as-contract tx-sender)))
      (try! (contract-call? wbtc-token transfer initial-wbtc tx-sender (as-contract tx-sender) none))

      ;; Mint LP tokens to the initializer
      (try! (ft-mint? pool-token initial-liquidity tx-sender))

      ;; Update reserves and state
      (var-set reserve-x initial-stx)
      (var-set reserve-y initial-wbtc)
      (var-set total-supply initial-liquidity)
      (var-set pool-initialized true)

      (ok initial-liquidity)
    )
  )
)

;; Add liquidity to the pool
(define-public (add-liquidity (stx-amount uint) (wbtc-amount uint) (min-lp-tokens uint) (wbtc-token <ft-trait>))
  (begin
    (asserts! (var-get pool-initialized) ERR-POOL-NOT-INITIALIZED)
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (and (> stx-amount u0) (> wbtc-amount u0)) ERR-ZERO-AMOUNT)
    (asserts! (is-approved-token (contract-of wbtc-token)) ERR-INVALID-TOKEN)

    (let (
      (current-reserve-x (var-get reserve-x))
      (current-reserve-y (var-get reserve-y))
      (current-supply (var-get total-supply))
      (lp-tokens-x (/ (* stx-amount current-supply) current-reserve-x))
      (lp-tokens-y (/ (* wbtc-amount current-supply) current-reserve-y))
      (lp-tokens (min lp-tokens-x lp-tokens-y))
    )
      (asserts! (>= lp-tokens min-lp-tokens) ERR-SLIPPAGE-TOO-HIGH)

      ;; Calculate actual amounts needed
      (let (
        (actual-stx (/ (* lp-tokens current-reserve-x) current-supply))
        (actual-wbtc (/ (* lp-tokens current-reserve-y) current-supply))
      )
        ;; Transfer tokens to the contract
        (try! (stx-transfer? actual-stx tx-sender (as-contract tx-sender)))
        (try! (contract-call? wbtc-token transfer actual-wbtc tx-sender (as-contract tx-sender) none))

        ;; Mint LP tokens
        (try! (ft-mint? pool-token lp-tokens tx-sender))

        ;; Update reserves and supply
        (var-set reserve-x (+ current-reserve-x actual-stx))
        (var-set reserve-y (+ current-reserve-y actual-wbtc))
        (var-set total-supply (+ current-supply lp-tokens))

        (ok lp-tokens)
      )
    )
  )
)

;; Remove liquidity from the pool
(define-public (remove-liquidity (lp-tokens uint) (min-stx uint) (min-wbtc uint) (wbtc-token <ft-trait>))
  (begin
    (asserts! (var-get pool-initialized) ERR-POOL-NOT-INITIALIZED)
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (> lp-tokens u0) ERR-ZERO-AMOUNT)
    (asserts! (is-approved-token (contract-of wbtc-token)) ERR-INVALID-TOKEN)
    (asserts! (>= (ft-get-balance pool-token tx-sender) lp-tokens) ERR-INSUFFICIENT-LIQUIDITY)

    (let (
      (current-reserve-x (var-get reserve-x))
      (current-reserve-y (var-get reserve-y))
      (current-supply (var-get total-supply))
      (stx-out (/ (* lp-tokens current-reserve-x) current-supply))
      (wbtc-out (/ (* lp-tokens current-reserve-y) current-supply))
    )
      (asserts! (and (>= stx-out min-stx) (>= wbtc-out min-wbtc)) ERR-SLIPPAGE-TOO-HIGH)

      ;; Burn LP tokens
      (try! (ft-burn? pool-token lp-tokens tx-sender))

      ;; Transfer tokens back to user
      (try! (as-contract (stx-transfer? stx-out tx-sender tx-sender)))
      (try! (as-contract (contract-call? wbtc-token transfer wbtc-out tx-sender tx-sender none)))

      ;; Update reserves and supply
      (var-set reserve-x (- current-reserve-x stx-out))
      (var-set reserve-y (- current-reserve-y wbtc-out))
      (var-set total-supply (- current-supply lp-tokens))

      (ok {stx-out: stx-out, wbtc-out: wbtc-out})
    )
  )
)

;; Swap STX for wrapped BTC
(define-public (swap-stx-for-wbtc (stx-in uint) (min-wbtc-out uint) (wbtc-token <ft-trait>))
  (begin
    (asserts! (var-get pool-initialized) ERR-POOL-NOT-INITIALIZED)
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (> stx-in u0) ERR-ZERO-AMOUNT)
    (asserts! (is-approved-token (contract-of wbtc-token)) ERR-INVALID-TOKEN)

    (let (
      (current-reserve-x (var-get reserve-x))
      (current-reserve-y (var-get reserve-y))
      (stx-in-with-fee (- stx-in (/ (* stx-in FEE-RATE) FEE-DENOMINATOR)))
      (wbtc-out (/ (* stx-in-with-fee current-reserve-y) (+ current-reserve-x stx-in-with-fee)))
    )
      (asserts! (>= wbtc-out min-wbtc-out) ERR-SLIPPAGE-TOO-HIGH)
      (asserts! (< wbtc-out current-reserve-y) ERR-INSUFFICIENT-LIQUIDITY)

      ;; Transfer STX to contract
      (try! (stx-transfer? stx-in tx-sender (as-contract tx-sender)))

      ;; Transfer wrapped BTC to user
      (try! (as-contract (contract-call? wbtc-token transfer wbtc-out tx-sender tx-sender none)))

      ;; Update reserves
      (var-set reserve-x (+ current-reserve-x stx-in))
      (var-set reserve-y (- current-reserve-y wbtc-out))

      (ok wbtc-out)
    )
  )
)

;; Swap wrapped BTC for STX
(define-public (swap-wbtc-for-stx (wbtc-in uint) (min-stx-out uint) (wbtc-token <ft-trait>))
  (begin
    (asserts! (var-get pool-initialized) ERR-POOL-NOT-INITIALIZED)
    (asserts! (not (var-get paused)) ERR-NOT-AUTHORIZED)
    (asserts! (> wbtc-in u0) ERR-ZERO-AMOUNT)
    (asserts! (is-approved-token (contract-of wbtc-token)) ERR-INVALID-TOKEN)

    (let (
      (current-reserve-x (var-get reserve-x))
      (current-reserve-y (var-get reserve-y))
      (wbtc-in-with-fee (- wbtc-in (/ (* wbtc-in FEE-RATE) FEE-DENOMINATOR)))
      (stx-out (/ (* wbtc-in-with-fee current-reserve-x) (+ current-reserve-y wbtc-in-with-fee)))
    )
      (asserts! (>= stx-out min-stx-out) ERR-SLIPPAGE-TOO-HIGH)
      (asserts! (< stx-out current-reserve-x) ERR-INSUFFICIENT-LIQUIDITY)

      ;; Transfer wrapped BTC to contract
      (try! (contract-call? wbtc-token transfer wbtc-in tx-sender (as-contract tx-sender) none))

      ;; Transfer STX to user
      (try! (as-contract (stx-transfer? stx-out tx-sender tx-sender)))

      ;; Update reserves
      (var-set reserve-x (- current-reserve-x stx-out))
      (var-set reserve-y (+ current-reserve-y wbtc-in))

      (ok stx-out)
    )
  )
)

;; Emergency pause/unpause (owner only)
(define-public (set-paused (new-paused bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set paused new-paused)
    (ok new-paused)
  )
)

;; Add approved token (owner only)
(define-public (add-approved-token (token principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-set approved-tokens token true)
    (ok true)
  )
)

;; read only functions

;; Get pool reserves
(define-read-only (get-reserves)
  {
    stx-reserve: (var-get reserve-x),
    wbtc-reserve: (var-get reserve-y),
    total-supply: (var-get total-supply)
  }
)

;; Get quote for STX to wrapped BTC swap
(define-read-only (get-stx-to-wbtc-quote (stx-in uint))
  (let (
    (current-reserve-x (var-get reserve-x))
    (current-reserve-y (var-get reserve-y))
    (stx-in-with-fee (- stx-in (/ (* stx-in FEE-RATE) FEE-DENOMINATOR)))
  )
    (if (and (> stx-in u0) (> current-reserve-x u0) (> current-reserve-y u0))
      (ok (/ (* stx-in-with-fee current-reserve-y) (+ current-reserve-x stx-in-with-fee)))
      (err ERR-INVALID-AMOUNT)
    )
  )
)

;; Get quote for wrapped BTC to STX swap
(define-read-only (get-wbtc-to-stx-quote (wbtc-in uint))
  (let (
    (current-reserve-x (var-get reserve-x))
    (current-reserve-y (var-get reserve-y))
    (wbtc-in-with-fee (- wbtc-in (/ (* wbtc-in FEE-RATE) FEE-DENOMINATOR)))
  )
    (if (and (> wbtc-in u0) (> current-reserve-x u0) (> current-reserve-y u0))
      (ok (/ (* wbtc-in-with-fee current-reserve-x) (+ current-reserve-y wbtc-in-with-fee)))
      (err ERR-INVALID-AMOUNT)
    )
  )
)

;; Check if pool is initialized
(define-read-only (is-initialized)
  (var-get pool-initialized)
)

;; Check if contract is paused
(define-read-only (is-paused)
  (var-get paused)
)

;; Check if token is approved
(define-read-only (is-approved-token (token principal))
  (default-to false (map-get? approved-tokens token))
)

;; Get LP token balance
(define-read-only (get-lp-balance (user principal))
  (ft-get-balance pool-token user)
)

