# DEX — 去中心化交易所智能合约

> 基于自动做市商（AMM / Constant Product Formula）的去中心化交易所，使用 Solidity ^0.8.20 编写。

---

## 合约架构

```
contracts/
└── DEX.sol
    ├── LPToken   — 流动性提供者份额凭证（ERC-20）
    └── DEX       — 核心 AMM 交易所逻辑
```

---

## 核心功能

| 功能 | 函数 | 说明 |
|------|------|------|
| 添加流动性 | `addLiquidity` | 按比例提供 TokenA + TokenB，获得 LP Token |
| 移除流动性 | `removeLiquidity` | 销毁 LP Token，按比例取回两种代币 |
| 精确输入交换 | `swapAForB` / `swapBForA` | 指定输入量，获得尽可能多的输出 |
| 精确输出交换 | `swapAForExactB` / `swapBForExactA` | 指定输出量，支付最少的输入 |
| 查询报价 | `getAmountOut` / `getAmountIn` | 不含状态变更的价格计算 |
| 储备查询 | `getReserves` | 获取当前池子储备量 |

---

## AMM 定价公式

使用 **Uniswap V2** 风格的恒定乘积公式：

```
x * y = k
```

含 **0.3% 手续费** 的输出计算：

```
amountOut = (amountIn * 997 * reserveOut) / (reserveIn * 1000 + amountIn * 997)
```

---

## 安全特性

- ✅ **重入攻击防护** — 继承 OpenZeppelin `ReentrancyGuard`
- ✅ **滑点保护** — 所有交换和流动性操作均支持最小值参数
- ✅ **首次流动性攻击防护** — 锁定 `MINIMUM_LIQUIDITY = 1000` 至零地址
- ✅ **权限管理** — 关键管理功能通过 `Ownable` 限制
- ✅ **整数溢出保护** — Solidity 0.8.x 原生检查

---

## 依赖

```
@openzeppelin/contracts ^5.x
  ├── token/ERC20/IERC20.sol
  ├── token/ERC20/ERC20.sol
  ├── utils/ReentrancyGuard.sol
  └── access/Ownable.sol
```

---

## 快速部署示例（Hardhat）

```javascript
const DEX = await ethers.getContractFactory("DEX");
const dex = await DEX.deploy(tokenA.address, tokenB.address);
await dex.waitForDeployment();

// 添加流动性前需先 approve
await tokenA.approve(dex.target, ethers.parseEther("100"));
await tokenB.approve(dex.target, ethers.parseEther("100"));

await dex.addLiquidity(
  ethers.parseEther("100"),  // amountADesired
  ethers.parseEther("100"),  // amountBDesired
  0,                          // amountAMin
  0,                          // amountBMin
  owner.address               // to
);
```

---

## 事件

| 事件 | 触发时机 |
|------|----------|
| `LiquidityAdded` | 成功添加流动性 |
| `LiquidityRemoved` | 成功移除流动性 |
| `Swap` | 任意方向代币交换完成 |
| `ReservesUpdated` | 储备量发生变化 |

---

## License

MIT
