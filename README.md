# WrappedBTCPool

A cross-chain AMM liquidity pool for wrapped Bitcoin trading on Stacks blockchain. This decentralized automated market maker (AMM) enables trading between wrapped Bitcoin and STX tokens with liquidity provision and fee collection.

## Overview

WrappedBTCPool is a Clarity smart contract that implements an automated market maker protocol similar to Uniswap V2, designed specifically for trading wrapped Bitcoin tokens against STX on the Stacks blockchain. The contract provides liquidity pools, token swapping, and yield farming capabilities through liquidity provision.

## Features

- **Automated Market Making**: Constant product formula (x * y = k) for price discovery
- **Liquidity Provision**: Add/remove liquidity and earn fees from trades
- **Token Swapping**: Bidirectional swaps between STX and wrapped BTC
- **Fee Collection**: 0.3% trading fee distributed to liquidity providers
- **Emergency Controls**: Owner-controlled pause functionality for security
- **Multi-token Support**: Approved token system for different wrapped BTC implementations
- **Slippage Protection**: Minimum output amounts to protect against unfavorable trades
- **LP Token System**: Fungible tokens representing pool ownership

## Technical Specifications

### Contract Details
- **Language**: Clarity
- **Blockchain**: Stacks
- **Version**: 1.0.0
- **Clarity Version**: 2
- **Epoch**: 2.5

### Key Parameters
- **Fee Rate**: 0.3% (300/100000)
- **Minimum Liquidity**: 1,000 units
- **LP Token**: Native fungible token representing pool shares

### Error Codes
- `u100`: Not authorized
- `u101`: Invalid amount
- `u102`: Insufficient liquidity
- `u103`: Slippage too high
- `u104`: Pool not initialized
- `u105`: Already initialized
- `u106`: Zero amount
- `u107`: Invalid token

## Installation

### Prerequisites
- [Clarinet](https://docs.hiro.so/clarinet) v1.5.0 or higher
- Node.js v18+ (for testing)
- Git

### Setup
```bash
# Clone the repository
git clone <repository-url>
cd WrappedBTCPool

# Navigate to contract directory
cd WrappedBTCPool_contract

# Install dependencies
npm install

# Run tests
npm test

# Generate test report
npm run test:report
```

## Usage Examples

### Initialize Pool
```clarity
;; Initialize pool with initial liquidity (owner only)
(contract-call? .WrappedBTCPool initialize-pool
  u1000000000 ;; 1000 STX (in microSTX)
  u100000     ;; 0.001 wBTC (in satoshis)
  .wrapped-btc-token)
```

### Add Liquidity
```clarity
;; Add liquidity to earn fees
(contract-call? .WrappedBTCPool add-liquidity
  u500000000  ;; 500 STX
  u50000      ;; 0.0005 wBTC
  u1000       ;; Minimum LP tokens expected
  .wrapped-btc-token)
```

### Remove Liquidity
```clarity
;; Remove liquidity and get underlying tokens back
(contract-call? .WrappedBTCPool remove-liquidity
  u1000       ;; LP tokens to burn
  u400000000  ;; Minimum STX expected
  u40000      ;; Minimum wBTC expected
  .wrapped-btc-token)
```

### Swap STX for Wrapped BTC
```clarity
;; Swap STX for wrapped BTC
(contract-call? .WrappedBTCPool swap-stx-for-wbtc
  u1000000    ;; 1 STX to swap
  u100        ;; Minimum wBTC expected
  .wrapped-btc-token)
```

### Swap Wrapped BTC for STX
```clarity
;; Swap wrapped BTC for STX
(contract-call? .WrappedBTCPool swap-wbtc-for-stx
  u1000       ;; wBTC amount to swap
  u9000000    ;; Minimum STX expected
  .wrapped-btc-token)
```

## Contract Functions

### Public Functions

#### `initialize-pool`
Initializes the pool with initial liquidity (owner only).
- **Parameters**: `initial-stx`, `initial-wbtc`, `wbtc-token`
- **Returns**: Initial LP tokens minted
- **Access**: Contract owner only

#### `add-liquidity`
Adds liquidity to the pool in proportion to current reserves.
- **Parameters**: `stx-amount`, `wbtc-amount`, `min-lp-tokens`, `wbtc-token`
- **Returns**: LP tokens minted
- **Access**: Public (when not paused)

#### `remove-liquidity`
Removes liquidity from the pool and burns LP tokens.
- **Parameters**: `lp-tokens`, `min-stx`, `min-wbtc`, `wbtc-token`
- **Returns**: Amounts of STX and wBTC returned
- **Access**: Public (when not paused)

#### `swap-stx-for-wbtc`
Swaps STX for wrapped BTC using the constant product formula.
- **Parameters**: `stx-in`, `min-wbtc-out`, `wbtc-token`
- **Returns**: Amount of wBTC received
- **Access**: Public (when not paused)

#### `swap-wbtc-for-stx`
Swaps wrapped BTC for STX using the constant product formula.
- **Parameters**: `wbtc-in`, `min-stx-out`, `wbtc-token`
- **Returns**: Amount of STX received
- **Access**: Public (when not paused)

#### `set-paused`
Emergency pause/unpause functionality (owner only).
- **Parameters**: `new-paused`
- **Returns**: New pause state
- **Access**: Contract owner only

#### `add-approved-token`
Adds a token to the approved tokens list (owner only).
- **Parameters**: `token`
- **Returns**: Success boolean
- **Access**: Contract owner only

### Read-Only Functions

#### `get-reserves`
Returns current pool reserves and total supply.
- **Returns**: `{stx-reserve, wbtc-reserve, total-supply}`

#### `get-stx-to-wbtc-quote`
Calculates output amount for STX to wBTC swap.
- **Parameters**: `stx-in`
- **Returns**: Expected wBTC output

#### `get-wbtc-to-stx-quote`
Calculates output amount for wBTC to STX swap.
- **Parameters**: `wbtc-in`
- **Returns**: Expected STX output

#### `is-initialized`
Checks if the pool has been initialized.
- **Returns**: Boolean

#### `is-paused`
Checks if the contract is currently paused.
- **Returns**: Boolean

#### `is-approved-token`
Checks if a token is approved for trading.
- **Parameters**: `token`
- **Returns**: Boolean

#### `get-lp-balance`
Returns LP token balance for a user.
- **Parameters**: `user`
- **Returns**: LP token balance

## Deployment Guide

### Local Development
```bash
# Start local blockchain
clarinet console

# Deploy contract
::deploy_contract WrappedBTCPool

# Interact with contract
(contract-call? .WrappedBTCPool get-reserves)
```

### Testnet Deployment
```bash
# Configure testnet settings in settings/Testnet.toml
clarinet deployments generate --devnet

# Deploy to testnet
clarinet deployments apply --devnet
```

### Mainnet Deployment
```bash
# Configure mainnet settings in settings/Mainnet.toml
clarinet deployments generate --mainnet

# Deploy to mainnet (ensure thorough testing first)
clarinet deployments apply --mainnet
```

## Security Considerations

### Auditing Notes
- The contract implements standard AMM mechanics with proven formulas
- Owner privileges are limited to initialization, pause control, and token approval
- All user funds are protected by the contract's logic with no backdoors
- Slippage protection is implemented for all trading functions

### Risk Factors
- **Smart Contract Risk**: Like all DeFi protocols, bugs in smart contract code pose risks
- **Impermanent Loss**: Liquidity providers face impermanent loss from price divergence
- **Oracle Risk**: The contract relies on market-driven pricing which can be manipulated in low liquidity scenarios
- **Wrapped Token Risk**: Security depends on the underlying wrapped BTC token implementation

### Best Practices
- Always use slippage protection when trading
- Understand impermanent loss before providing liquidity
- Verify token contracts before trading
- Start with small amounts when testing

## Testing

The contract includes comprehensive test coverage using Vitest and Clarinet SDK.

```bash
# Run all tests
npm test

# Run tests with coverage report
npm run test:report

# Watch mode for development
npm run test:watch
```

Test coverage includes:
- Pool initialization
- Liquidity provision and removal
- Token swapping in both directions
- Edge cases and error conditions
- Owner functions and access controls

## Contributing

1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

This project is licensed under the ISC License.