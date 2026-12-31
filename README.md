# Dex Smart Contracts

Smart contracts for an experimental decentralized exchange built with Solidity and Foundry. The project includes an ERC-20 liquidity pool, EIP-712 signed swap requests, a configurable fee manager, role-based access control, and an ETH multisig vault.

> **Status:** Educational project. The contracts have not been independently audited and should not be used to custody production funds without further review and hardening.

## Features

- Two-token ERC-20 liquidity pool with deposits, withdrawals, and swaps.
- EIP-712 swap requests with per-sender nonces and deadlines.
- Configurable swap fees denominated in basis points.
- UUPS-upgradeable fee manager.
- Role-based administration using OpenZeppelin `AccessControl`.
- Multisig approvals for ETH transfers and arbitrary contract calls.
- Foundry tests for the main contracts and workflows.

## Repository layout

| Path | Description |
| --- | --- |
| `src/LiquidityPool.sol` | Token reserves, liquidity management, swap execution, and pool access control |
| `src/EIP712Swap.sol` | EIP-712 signature verification, nonce and deadline checks, and pool calls |
| `src/ILiquidityPool.sol` | Pool interface used by `EIP712Swap` |
| `src/FeeManager.sol` | Fee storage and calculation, deployed behind a UUPS proxy |
| `src/AccessManager.sol` | Project roles used by the multisig and other integrations |
| `src/Roles.sol` | Role identifiers |
| `src/ISwap.sol` | Swap parameter and signed request structs |
| `src/VaultMultisig.sol` | Quorum-based ETH transfers and contract operations |
| `test/` | Foundry tests and a mock ERC-20 token |

## Architecture

```mermaid
flowchart LR
    User[User] -->|Signs EIP-712 request| EIP[EIP712Swap]
    EIP -->|Validates signature, nonce, deadline| EIP
    EIP -->|Calls swap| Pool[LiquidityPool]
    Pool -->|Calculates fee| Fee[FeeManager via UUPS proxy]
    Pool -->|Transfers tokens| Tokens[ERC-20 tokens]
    Admin[Pool admin] -->|Manages liquidity| Pool
    Signers[Multisig signers] -->|Approve operations| Vault[VaultMultisig]
    Vault -->|Checks multisig admin role| Access[AccessManager]
```

## Swap flow

1. The user creates and signs a `SwapRequest` using EIP-712.
2. The user approves the pool to spend the input token.
3. A caller submits the request and signature to `EIP712Swap.executeSwap`.
4. `EIP712Swap` verifies the signature, deadline, and sender nonce.
5. `EIP712Swap` calls `LiquidityPool.swap`.
6. The pool checks authorization, token pair, allowance, liquidity, and `minAmountOut`, then transfers the tokens.

The signed request has this structure:

```solidity
SwapRequest(
    address pool,
    address sender,
    address tokenIn,
    address tokenOut,
    uint256 amountIn,
    uint256 minAmountOut,
    uint256 nonce,
    uint256 deadline
)
```

The EIP-712 domain is configured with `name = "EIP712Swap"` and `version = "1"`. The domain also includes the current chain ID and the `EIP712Swap` contract address. `deadline` is a Unix timestamp in seconds. Each sender's nonce starts at zero and increments after a successful swap.

Example typed data for ethers v6:

```javascript
const domain = {
  name: "EIP712Swap",
  version: "1",
  chainId,
  verifyingContract: eip712SwapAddress,
};

const types = {
  SwapRequest: [
    { name: "pool", type: "address" },
    { name: "sender", type: "address" },
    { name: "tokenIn", type: "address" },
    { name: "tokenOut", type: "address" },
    { name: "amountIn", type: "uint256" },
    { name: "minAmountOut", type: "uint256" },
    { name: "nonce", type: "uint256" },
    { name: "deadline", type: "uint256" },
  ],
};

const signature = await signer.signTypedData(domain, types, request);
```

## Access control

### AccessManager

The deployer receives `DEFAULT_ADMIN_ROLE` and can grant or revoke the project roles.

| Role | Purpose |
| --- | --- |
| `ADMIN_ROLE` | Project administrator role |
| `MULTISIG_ADMIN_ROLE` | Permission to change `VaultMultisig` signers and quorum |
| `ALLOWED_EIP712_SWAP_ROLE` | Swapper role stored in `AccessManager` |

### LiquidityPool

The pool has its own `AccessControl` state. Its deployer receives `DEFAULT_ADMIN_ROLE` and `ADMIN_ROLE`. The `EIP712Swap` address supplied to the constructor is granted `ALLOWED_EIP712_SWAP_ROLE` by the pool. The pool administrator can grant or revoke that role directly on the pool.

`AccessManager` and `LiquidityPool` currently maintain separate role state. Calling `AccessManager.addEIP712Swapper` does not grant a role in `LiquidityPool`.

### VaultMultisig

The signer set and quorum are provided to the constructor. The signer who initiates a transfer or operation counts as its first approval. A caller needs the `MULTISIG_ADMIN_ROLE` in `AccessManager` to update signers or quorum.

## Fee calculation

Fees are stored in basis points. `10,000` basis points equals 100%, and `250` equals 2.5%. The pool calculates the output and fee as follows:

```text
amountOutBeforeFee = amountIn * reserveOut / (reserveIn + amountIn)
feeAmount          = amountOutBeforeFee * feeBps / 10000
amountOut          = amountOutBeforeFee - feeAmount
```

The swap reverts if `amountOut` is below `minAmountOut`. `FeeManager` is intended to be deployed behind an `ERC1967Proxy` and initialized with `initialize(initialFeeBps)`. The proxy's default admin can update the fee and authorize UUPS upgrades.

## Deployment order

There is no deployment script in the repository yet. The following order reflects the current constructor and initialization requirements:

1. Deploy `AccessManager`. The deployer becomes its default admin.
2. Deploy the `FeeManager` implementation and an `ERC1967Proxy` initialized with `initialize(initialFeeBps)`. Use the proxy address as the fee manager address.
3. Deploy `EIP712Swap`.
4. Deploy or select the two ERC-20 tokens.
5. Deploy `LiquidityPool(token0, token0Decimals, token1, token1Decimals, feeManagerProxy, eip712Swap)`. The pool deployer becomes its administrator.
6. Approve the pool to spend both tokens, then call `addLiquidity` for each token.
7. Optionally deploy `VaultMultisig(signers, quorum, accessManager)` and grant `MULTISIG_ADMIN_ROLE` to the intended multisig administrators through `AccessManager`.

## Requirements

- [Foundry](https://book.getfoundry.sh/getting-started/installation), including `forge`, `cast`, and `anvil`.
- Git with submodule support.
- Solidity `^0.8.30`. The project has been compiled with Solc `0.8.39`.

## Getting started

Clone the repository with its submodules:

```bash
git clone --recurse-submodules https://github.com/dbswim2-oss/dex-smart-contracts.git
cd dex-smart-contracts
```

If the repository was cloned without submodules:

```bash
git submodule update --init --recursive
```

Build the contracts:

```bash
forge build
```

Run the test suite:

```bash
forge test
```

Run tests with verbose traces:

```bash
forge test -vvv
```

Format Solidity files:

```bash
forge fmt
```

## Tests

The test suite covers:

- Role management in `AccessManager` and role constants in `Roles`.
- EIP-712 swap signatures, successful and repeated swaps, and liquidity failures.
- Pool access control, liquidity deposits and withdrawals, swaps, and price queries.
- Fee manager initialization, fee updates, and fee calculations.
- Multisig quorum, approvals, ETH transfers, and contract operations.

## Known limitations

- `token0Decimals` and `token1Decimals` are stored but are not used to normalize amounts. Reserves and price calculations use raw token units, which can produce unexpected economic results for tokens with different decimal counts.
- `AccessManager` and `LiquidityPool` have separate role state. Updating a swapper role in `AccessManager` does not update the pool.
- `FeeManager.setFee` does not cap the fee at `10,000` basis points. If the fee is greater than or equal to the calculated output, the pool can return zero tokens when `minAmountOut` is zero.
- The pool uses standard ERC-20 `transfer` and `transferFrom` calls. It does not use `SafeERC20` or include a reentrancy guard.
- `VaultMultisig` allows approved signers to execute arbitrary calls against a target contract. Carefully review the signer set, quorum, and access manager address before deployment.
- The contracts have not been independently audited.

## License

This project is licensed under the MIT License. See [LICENSE](LICENSE) for details. Third-party dependencies retain their own licenses.
