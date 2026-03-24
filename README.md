# StakeShield

> Delegate. Earn. Withdraw. On-chain.

StakeShield is a permissionless delegation marketplace on Stacks. Validators
register their service terms; delegators stake STX to them and earn a share
of any rewards the validator chooses to distribute.

## Features

- Validator self-registration with configurable commission rate
- Open delegation — any principal can stake to any validator
- Reward distribution triggered by validator (push model)
- Proportional reward math per delegator
- Clean undelegation with instant stake return
- Validator deactivation (no new delegations accepted)

## Architecture

Three orthogonal maps:

1. `validators` — service metadata and aggregate stake
2. `positions` — individual delegation positions (delegator × validator)
3. `pending-rewards` — unclaimed reward balances per delegator

No inheritance, no proxies. One contract, one responsibility.

## Function Reference

### Public

- `register-validator(commission-bps, label)` — list yourself as a validator
- `delegate(validator, amount)` — stake STX to a validator
- `undelegate(validator)` — retrieve full stake from a validator
- `push-rewards(validator, total-reward)` — validator distributes earnings
- `claim-rewards()` — delegator pulls accumulated rewards
- `deactivate()` — validator marks self as no longer accepting new stakes

### Read-Only

- `get-validator(addr)` — validator record
- `get-position(delegator, validator)` — delegation details
- `pending-for(addr)` — unclaimed reward balance

## Security Considerations

- Commission rate is immutable after registration (no rug via rate change)
- `push-rewards` requires the caller to transfer the full amount up front
- Undelegation immediately returns principal; rewards are separate
- Validators cannot withdraw delegator principal