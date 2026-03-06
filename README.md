BankSafe is a decentralized bank guarantee system built on the Stacks blockchain using Clarity smart contracts. It provides collateral-backed assurance mechanisms that allow parties to create, manage, and claim guarantees in a trustless environment.

## System Architecture

The BankSafe system operates as a decentralized alternative to traditional bank guarantees, where:

- **Guarantors** lock collateral to back guarantees for beneficiaries
- **Beneficiaries** can claim guarantees when conditions are met
- **Collateral** is automatically managed through smart contract logic
- **Guarantees** have expiration dates and can be extended or claimed

## Core Features

### 1. Guarantee Creation
- Create guarantees with specified amounts and expiration dates
- Lock STX tokens as collateral (over-collateralized for security)
- Set beneficiary who can claim the guarantee

### 2. Collateral Management
- Automatic collateral locking and release
- Over-collateralization ratio (150% minimum)
- Collateral value monitoring and liquidation protection

### 3. Guarantee Claims
- Beneficiaries can claim guarantees before expiration
- Automatic collateral transfer upon valid claims
- Grace period for dispute resolution

### 4. Guarantee Extensions
- Guarantors can extend guarantee periods
- Additional collateral requirements for extensions
- Beneficiary notification system

### 5. Emergency Controls
- Contract pause functionality for security
- Admin controls for system maintenance
- Fee collection and management

## Smart Contract Functions

### Public Functions
- `create-guarantee`: Create a new guarantee with collateral
- `claim-guarantee`: Claim a guarantee (beneficiary only)
- `extend-guarantee`: Extend guarantee period (guarantor only)
- `withdraw-expired-collateral`: Withdraw collateral after expiration
- `cancel-guarantee`: Cancel guarantee before acceptance

### Read-Only Functions
- `get-guarantee`: Retrieve guarantee details
- `get-collateral-ratio`: Check collateralization ratio
- `is-guarantee-active`: Check if guarantee is active
- `get-contract-stats`: Get system statistics

## Usage Examples

### Creating a Guarantee
```clarity
(contract-call? .bank-guarantee create-guarantee
  'SP1HTBVD3JG9C05J7HBJTHGR0GGW7KXW28M5JS8QE  ;; beneficiary
  u100000000                                      ;; amount (1000 STX)
  u144                                           ;; duration in blocks
)
```

### Claiming a Guarantee
```clarity
(contract-call? .bank-guarantee claim-guarantee u1) ;; guarantee-id
```

## Security Features

- **Over-collateralization**: Guarantees require 150% collateral minimum
- **Time-based controls**: Guarantees have clear expiration dates
- **Access controls**: Only authorized parties can perform specific actions
- **Emergency pause**: Contract can be paused for security maintenance

## Technical Specifications

- **Blockchain**: Stacks
- **Language**: Clarity
- **Minimum Collateral Ratio**: 150%
- **Maximum Guarantee Duration**: 1008 blocks (~1 week)
- **Platform Fee**: 1% of guarantee amount

## Testing

Run contract tests using:
```bash
clarinet test
```

Check contract syntax:
```bash
clarinet check
```

## Deployment

Deploy to Stacks testnet:
```bash
clarinet integrate
```

## Contributing

1. Fork the repository
2. Create feature branches
3. Write comprehensive tests
4. Submit pull requests

## License

MIT License - see LICENSE file for details

## Disclaimer

This smart contract system is experimental software. Use at your own risk. Always test thoroughly on testnet before mainnet deployment.