// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

interface ILiquidityPool {
    function swap(address sender, address tokenIn, address tokenOut, uint256 amountIn, uint256 minAmountOut) external;
}
