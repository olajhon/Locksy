# Locksy - Digital Asset Locking Protocol

A secure digital asset locking protocol built for the Stacks blockchain, providing vault-style security features for STX tokens with yield generation capabilities.

## 🚀 Overview

Locksy is a smart contract that allows users to lock their STX tokens for predetermined periods while earning yield. The protocol features secure vault mechanisms, emergency withdrawal options, and administrative controls for maintaining protocol health.

## ✨ Features

- **Secure Asset Locking**: Lock STX tokens for 1-15 periods with automatic unlocking
- **Yield Generation**: Earn 1.20x base yield (120 basis points) on locked assets
- **Emergency Withdrawals**: Exit positions early with a 12.5% penalty fee
- **Withdrawal Restrictions**: Built-in cooling period (~48 hours) between operations
- **Treasury Management**: Protocol-level limits to ensure sustainability
- **Admin Controls**: Master key functionality for protocol governance

## 📊 Key Parameters

| Parameter | Value | Description |
|-----------|-------|-------------|
| Minimum Deposit | 2 STX | Smallest allowed deposit amount |
| Maximum Deposit | 150M STX | Largest allowed deposit amount |
| Lock Periods | 1-15 | Number of locking periods (each ~2016 blocks) |
| Base Yield | 1.20% | Yield percentage per period |
| Treasury Limit | 750M STX | Maximum total locked assets |
| Emergency Penalty | 12.5% | Fee for early withdrawal |
| Restriction Period | 288 blocks | Cooling period (~48 hours) |

## 🔧 Core Functions

### User Functions

#### `secure-deposit`
```clarity
(secure-deposit (amount uint) (periods uint))
```
Deposits STX tokens into a vault for a specified number of periods.

**Parameters:**
- `amount`: Amount of STX to deposit (in microSTX)
- `periods`: Number of locking periods (1-15)

**Requirements:**
- Amount must be between 2 STX and 150M STX
- User cannot have an existing vault
- Treasury must have available space
- No active withdrawal restrictions

#### `harvest-yield`
```clarity
(harvest-yield)
```
Claims accumulated yield from the user's vault without affecting the locked principal.

**Requirements:**
- User must have an active vault
- Pending yield must be greater than 0

#### `execute-withdrawal`
```clarity
(execute-withdrawal)
```
Withdraws the full locked amount after the lock period expires.

**Requirements:**
- Lock period must have ended
- Automatically harvests any pending yield
- Applies withdrawal restriction period

#### `emergency-withdrawal`
```clarity
(emergency-withdrawal)
```
Immediately withdraws locked assets with a 12.5% penalty fee.

**Requirements:**
- User must have an active vault
- 12.5% of locked amount is forfeited as penalty
- Extended withdrawal restriction applied

### Read-Only Functions

#### `get-vault-status`
```clarity
(get-vault-status (depositor principal))
```
Returns detailed information about a user's vault including locked amount, periods, and yield data.

#### `calculate-pending-yield`
```clarity
(calculate-pending-yield (depositor principal))
```
Calculates the current pending yield for a depositor based on blocks elapsed since last harvest.

#### `get-total-locked`
```clarity
(get-total-locked)
```
Returns the total amount of STX locked across all vaults in the protocol.

#### `get-treasury-space`
```clarity
(get-treasury-space)
```
Returns the remaining capacity in the treasury for new deposits.

#### `has-withdrawal-restriction`
```clarity
(has-withdrawal-restriction (depositor principal))
```
Checks if a user is currently under withdrawal restrictions.

### Administrative Functions

#### `toggle-vault-operations`
```clarity
(toggle-vault-operations)
```
**Master Only**: Enables or disables vault operations protocol-wide.

#### `update-treasury-limit`
```clarity
(update-treasury-limit (new-limit uint))
```
**Master Only**: Updates the maximum total locked assets limit.

#### `update-yield-percentage`
```clarity
(update-yield-percentage (new-percentage uint))
```
**Master Only**: Updates the yield percentage (must be between 0.75% and 2.50%).

#### `add-guardian` / `remove-guardian`
```clarity
(add-guardian (guardian principal))
(remove-guardian (guardian principal))
```
**Master Only**: Manages trusted guardians for the protocol.

## 🛡️ Security Features

### Access Control
- **Vault Master**: The contract deployer has administrative privileges
- **Trusted Guardians**: Additional security layer for protocol management
- **User Isolation**: Each user can only have one active vault at a time

### Economic Security
- **Withdrawal Restrictions**: Prevents rapid deposit/withdrawal cycles
- **Emergency Penalties**: Discourages frivolous emergency withdrawals
- **Treasury Limits**: Prevents over-leveraging of the protocol
- **Minimum/Maximum Deposits**: Ensures reasonable vault sizes

### Technical Security
- **Input Validation**: All parameters are validated before execution
- **State Consistency**: Proper state updates and cleanup on withdrawals
- **Error Handling**: Comprehensive error codes for debugging

## 💰 Yield Calculation

The yield is calculated using a simple formula:

```
Pending Yield = (Locked Amount × Yield Percentage × Blocks Elapsed) / 10000
```

Where:
- `Locked Amount`: The STX amount locked in the vault
- `Yield Percentage`: Currently set to 120 (1.20%)
- `Blocks Elapsed`: Number of blocks since last harvest
- Division by 10000 converts basis points to percentage

## 🚨 Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u200 | ERR-ACCESS-DENIED | Insufficient permissions |
| u201 | ERR-VAULT-OCCUPIED | User already has an active vault |
| u202 | ERR-VAULT-EMPTY | No vault found for user |
| u203 | ERR-INVALID-DEPOSIT | Invalid deposit parameters |
| u204 | ERR-FUNDS-INSUFFICIENT | Insufficient STX balance |
| u205 | ERR-VAULT-LOCKED | Vault operations are disabled |
| u206 | ERR-INVALID-DURATION | Invalid lock period specified |
| u207 | ERR-TREASURY-FULL | Treasury capacity exceeded |
| u208 | ERR-WITHDRAWAL-RESTRICTED | User has active withdrawal restriction |

## 📋 Usage Examples

### Basic Deposit
```clarity
;; Deposit 10 STX for 5 periods
(contract-call? .cryptovault secure-deposit u10000000 u5)
```

### Check Vault Status
```clarity
;; Check your vault information
(contract-call? .cryptovault get-vault-status tx-sender)
```

### Harvest Yield
```clarity
;; Claim accumulated yield
(contract-call? .cryptovault harvest-yield)
```

### Emergency Exit
```clarity
;; Emergency withdrawal with penalty
(contract-call? .cryptovault emergency-withdrawal)
```

## ⚠️ Important Considerations

1. **Lock Period**: Once deposited, assets are locked for the specified period. Early withdrawal incurs a 12.5% penalty.

2. **Single Vault**: Users can only have one active vault at a time. Complete withdrawal is required before creating a new vault.

3. **Yield Timing**: Yield accumulates continuously but must be manually harvested. Unclaimed yield is automatically harvested during withdrawals.

4. **Withdrawal Restrictions**: After any withdrawal, users must wait ~48 hours before making new deposits.

5. **Protocol Limits**: The protocol has a 750M STX treasury limit. Deposits may be rejected if this limit would be exceeded.

## 🔮 Future Enhancements

- Multi-asset support beyond STX
- Flexible yield rates based on lock duration
- Governance token integration
- Automated yield compounding options
- Cross-chain compatibility