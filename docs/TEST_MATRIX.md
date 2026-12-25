# DEX Test Matrix

> DEX.sol 的测试矩阵草案，按函数与边界条件组织，供 Hardhat / Foundry 测试实现参考。

- [ ] **T001** 构造函数在 tokenA 为零地址时回退并返回 "DEX: zero address"。
- [ ] **T002** 构造函数在 tokenB 为零地址时回退并返回 "DEX: zero address"。
- [ ] **T003** 构造函数在 tokenA == tokenB 时回退并返回 "DEX: identical tokens"。
- [ ] **T004** 成功部署后 tokenA 指向正确地址。
- [ ] **T005** 成功部署后 tokenB 指向正确地址。
- [ ] **T006** 新部署实例的 reserveA 与 reserveB 都为 0。
- [ ] **T007** LP 代币名称为 "DEX LP Token"，符号为 "DEX-LP"。
- [ ] **T008** LPToken.dex 等于新部署的 DEX 地址。
- [ ] **T009** DEX 的 owner 为部署者。
- [ ] **T010** FEE_NUMERATOR 等于 3，FEE_DENOMINATOR 等于 1000。
- [ ] **T011** MINIMUM_LIQUIDITY 等于 1000。
- [ ] **T012** 仅 DEX 可调用 LPToken.mint，其他地址调用会回退。
- [ ] **T013** 仅 DEX 可调用 LPToken.burn，其他地址调用会回退。
- [ ] **T014** 只有 owner 可以调用 emergencyWithdraw。
- [ ] **T015** getAmountOut 拒绝 amountIn = 0。
- [ ] **T016** getAmountOut 拒绝 reserveIn = 0。
- [ ] **T017** getAmountOut 拒绝 reserveOut = 0。
- [ ] **T018** 1:1 储备、amountIn=1 时输出为 0（扣除手续费后向下取整）。
- [ ] **T019** 输入 1000、储备 1e18/1e18 时 getAmountOut 与恒定乘积公式一致。
- [ ] **T020** getAmountOut 对同一池更大的 amountIn 不减少输出。
- [ ] **T021** getAmountOut 的输出恒小于 reserveOut。
- [ ] **T022** getAmountOut 是 pure 函数，不修改状态。
- [ ] **T023** 1:1 储备池、amountIn=1000 时手续费让输出略少于不含费公式。
- [ ] **T024** getAmountOut 在输入极大时也不会回退，只会趋近 reserveOut。
- [ ] **T025** getAmountIn 拒绝 amountOut = 0。
- [ ] **T026** getAmountIn 拒绝 reserveIn = 0。
- [ ] **T027** getAmountIn 拒绝 reserveOut = 0。
- [ ] **T028** getAmountIn 在 amountOut == reserveOut 时回退。
- [ ] **T029** getAmountIn 在 amountOut > reserveOut 时回退。
- [ ] **T030** getAmountIn 的返回值向上取整（含 +1）。
- [ ] **T031** 对同一输出，getAmountIn 给出的输入再 swap 后至少能拿到该输出。
- [ ] **T032** getAmountIn 的返回值随 amountOut 增大而增大。
- [ ] **T033** quoteB 在 amountA = 0 时回退。
- [ ] **T034** quoteA 在 amountB = 0 时回退。
- [ ] **T035** 无流动性时 quoteA 与 quoteB 回退。
- [ ] **T036** quoteB(amountA) 等于 amountA * reserveB / reserveA 向下取整。
