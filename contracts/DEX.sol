// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title DEX - Decentralized Exchange
 * @author fjh520
 * @notice 基于自动做市商（AMM）的去中心化交易所合约
 * @dev 实现了流动性池、代币交换、流动性提供和移除等核心功能
 */

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

// ==================== LP Token ====================

/**
 * @title LPToken
 * @notice 流动性提供者（LP）份额凭证代币
 */
contract LPToken is ERC20 {
    address public immutable dex;

    modifier onlyDEX() {
        require(msg.sender == dex, "LPToken: caller is not DEX");
        _;
    }

    constructor(
        string memory name,
        string memory symbol,
        address _dex
    ) ERC20(name, symbol) {
        dex = _dex;
    }

    function mint(address to, uint256 amount) external onlyDEX {
        _mint(to, amount);
    }

    function burn(address from, uint256 amount) external onlyDEX {
        _burn(from, amount);
    }
}

// ==================== DEX 主合约 ====================

contract DEX is ReentrancyGuard, Ownable {
    // -------- 状态变量 --------

    IERC20 public immutable tokenA;
    IERC20 public immutable tokenB;
    LPToken public immutable lpToken;

    uint256 public reserveA;   // tokenA 储备量
    uint256 public reserveB;   // tokenB 储备量

    uint256 public constant FEE_NUMERATOR   = 3;    // 手续费 0.3%
    uint256 public constant FEE_DENOMINATOR = 1000;

    uint256 public constant MINIMUM_LIQUIDITY = 1000; // 防止通胀攻击

    // -------- 事件 --------

    event LiquidityAdded(
        address indexed provider,
        uint256 amountA,
        uint256 amountB,
        uint256 liquidity
    );

    event LiquidityRemoved(
        address indexed provider,
        uint256 amountA,
        uint256 amountB,
        uint256 liquidity
    );

    event Swap(
        address indexed trader,
        address indexed tokenIn,
        uint256 amountIn,
        address indexed tokenOut,
        uint256 amountOut
    );

    event ReservesUpdated(uint256 reserveA, uint256 reserveB);

    // -------- 构造函数 --------

    /**
     * @param _tokenA Token A 合约地址
     * @param _tokenB Token B 合约地址
     */
    constructor(
        address _tokenA,
        address _tokenB
    ) Ownable(msg.sender) {
        require(_tokenA != address(0) && _tokenB != address(0), "DEX: zero address");
        require(_tokenA != _tokenB, "DEX: identical tokens");

        tokenA = IERC20(_tokenA);
        tokenB = IERC20(_tokenB);

        lpToken = new LPToken(
            "DEX LP Token",
            "DEX-LP",
            address(this)
        );
    }

    // -------- 只读函数 --------

    /**
     * @notice 获取当前储备量
     */
    function getReserves() external view returns (uint256 _reserveA, uint256 _reserveB) {
        _reserveA = reserveA;
        _reserveB = reserveB;
    }

    /**
     * @notice 根据输入数量计算输出数量（含手续费）
     * @param amountIn   输入代币数量
     * @param reserveIn  输入代币储备量
     * @param reserveOut 输出代币储备量
     */
    function getAmountOut(
        uint256 amountIn,
        uint256 reserveIn,
        uint256 reserveOut
    ) public pure returns (uint256 amountOut) {
        require(amountIn > 0, "DEX: insufficient input amount");
        require(reserveIn > 0 && reserveOut > 0, "DEX: insufficient liquidity");

        uint256 amountInWithFee = amountIn * (FEE_DENOMINATOR - FEE_NUMERATOR);
        uint256 numerator       = amountInWithFee * reserveOut;
        uint256 denominator     = reserveIn * FEE_DENOMINATOR + amountInWithFee;
        amountOut = numerator / denominator;
    }

    /**
     * @notice 根据输出数量反推所需输入数量（含手续费）
     * @param amountOut  期望输出代币数量
     * @param reserveIn  输入代币储备量
     * @param reserveOut 输出代币储备量
     */
    function getAmountIn(
        uint256 amountOut,
        uint256 reserveIn,
        uint256 reserveOut
    ) public pure returns (uint256 amountIn) {
        require(amountOut > 0, "DEX: insufficient output amount");
        require(reserveIn > 0 && reserveOut > 0, "DEX: insufficient liquidity");
        require(amountOut < reserveOut, "DEX: insufficient liquidity");

        uint256 numerator   = reserveIn * amountOut * FEE_DENOMINATOR;
        uint256 denominator = (reserveOut - amountOut) * (FEE_DENOMINATOR - FEE_NUMERATOR);
        amountIn = (numerator / denominator) + 1;
    }

    /**
     * @notice 计算按当前价格应提供的 Token B 数量
     * @param amountA 期望提供的 Token A 数量
     */
    function quoteB(uint256 amountA) public view returns (uint256 amountB) {
        require(amountA > 0, "DEX: zero amount");
        require(reserveA > 0 && reserveB > 0, "DEX: no liquidity");
        amountB = (amountA * reserveB) / reserveA;
    }

    /**
     * @notice 计算按当前价格应提供的 Token A 数量
     * @param amountB 期望提供的 Token B 数量
     */
    function quoteA(uint256 amountB) public view returns (uint256 amountA) {
        require(amountB > 0, "DEX: zero amount");
        require(reserveA > 0 && reserveB > 0, "DEX: no liquidity");
        amountA = (amountB * reserveA) / reserveB;
    }

    // -------- 流动性管理 --------

    /**
     * @notice 添加流动性
     * @param amountADesired 期望添加的 Token A 数量
     * @param amountBDesired 期望添加的 Token B 数量
     * @param amountAMin     Token A 最低接受数量（滑点保护）
     * @param amountBMin     Token B 最低接受数量（滑点保护）
     * @param to             LP Token 接收地址
     * @return amountA       实际添加的 Token A 数量
     * @return amountB       实际添加的 Token B 数量
     * @return liquidity     铸造的 LP Token 数量
     */
    function addLiquidity(
        uint256 amountADesired,
        uint256 amountBDesired,
        uint256 amountAMin,
        uint256 amountBMin,
        address to
    )
        external
        nonReentrant
        returns (uint256 amountA, uint256 amountB, uint256 liquidity)
    {
        require(to != address(0), "DEX: zero address");
        require(amountADesired > 0 && amountBDesired > 0, "DEX: zero amount");

        uint256 totalSupply = lpToken.totalSupply();

        if (totalSupply == 0) {
            // 首次注入流动性
            amountA = amountADesired;
            amountB = amountBDesired;

            // 铸造 LP Token，扣除最小流动性以防止价格操纵
            liquidity = _sqrt(amountA * amountB) - MINIMUM_LIQUIDITY;
            require(liquidity > 0, "DEX: insufficient initial liquidity");

            // 将最小流动性永久锁定到零地址
            lpToken.mint(address(0), MINIMUM_LIQUIDITY);
        } else {
            // 后续注入：按比例计算实际数量
            uint256 amountBOptimal = quoteB(amountADesired);

            if (amountBOptimal <= amountBDesired) {
                require(amountBOptimal >= amountBMin, "DEX: insufficient B amount");
                amountA = amountADesired;
                amountB = amountBOptimal;
            } else {
                uint256 amountAOptimal = quoteA(amountBDesired);
                require(amountAOptimal <= amountADesired, "DEX: excessive A amount");
                require(amountAOptimal >= amountAMin, "DEX: insufficient A amount");
                amountA = amountAOptimal;
                amountB = amountBDesired;
            }

            // 按比例铸造 LP Token
            uint256 liquidityA = (amountA * totalSupply) / reserveA;
            uint256 liquidityB = (amountB * totalSupply) / reserveB;
            liquidity = liquidityA < liquidityB ? liquidityA : liquidityB;
            require(liquidity > 0, "DEX: insufficient liquidity minted");
        }

        // 转入代币
        tokenA.transferFrom(msg.sender, address(this), amountA);
        tokenB.transferFrom(msg.sender, address(this), amountB);

        // 更新储备
        _updateReserves(reserveA + amountA, reserveB + amountB);

        // 铸造 LP Token 给提供者
        lpToken.mint(to, liquidity);

        emit LiquidityAdded(msg.sender, amountA, amountB, liquidity);
    }

    /**
     * @notice 移除流动性
     * @param liquidity  要销毁的 LP Token 数量
     * @param amountAMin Token A 最低接受数量（滑点保护）
     * @param amountBMin Token B 最低接受数量（滑点保护）
     * @param to         代币接收地址
     * @return amountA   返还的 Token A 数量
     * @return amountB   返还的 Token B 数量
     */
    function removeLiquidity(
        uint256 liquidity,
        uint256 amountAMin,
        uint256 amountBMin,
        address to
    )
        external
        nonReentrant
        returns (uint256 amountA, uint256 amountB)
    {
        require(to != address(0), "DEX: zero address");
        require(liquidity > 0, "DEX: zero liquidity");

        uint256 totalSupply = lpToken.totalSupply();

        amountA = (liquidity * reserveA) / totalSupply;
        amountB = (liquidity * reserveB) / totalSupply;

        require(amountA >= amountAMin, "DEX: insufficient A amount");
        require(amountB >= amountBMin, "DEX: insufficient B amount");

        // 销毁 LP Token
        lpToken.burn(msg.sender, liquidity);

        // 更新储备并转出代币
        _updateReserves(reserveA - amountA, reserveB - amountB);

        tokenA.transfer(to, amountA);
        tokenB.transfer(to, amountB);

        emit LiquidityRemoved(msg.sender, amountA, amountB, liquidity);
    }

    // -------- 交换函数 --------

    /**
     * @notice Token A → Token B 精确输入交换
     * @param amountIn    输入的 Token A 数量
     * @param amountOutMin 最低接受的 Token B 数量（滑点保护）
     * @param to          Token B 接收地址
     * @return amountOut  实际收到的 Token B 数量
     */
    function swapAForB(
        uint256 amountIn,
        uint256 amountOutMin,
        address to
    ) external nonReentrant returns (uint256 amountOut) {
        amountOut = _swap(
            address(tokenA),
            address(tokenB),
            amountIn,
            amountOutMin,
            to,
            true
        );
    }

    /**
     * @notice Token B → Token A 精确输入交换
     * @param amountIn    输入的 Token B 数量
     * @param amountOutMin 最低接受的 Token A 数量（滑点保护）
     * @param to          Token A 接收地址
     * @return amountOut  实际收到的 Token A 数量
     */
    function swapBForA(
        uint256 amountIn,
        uint256 amountOutMin,
        address to
    ) external nonReentrant returns (uint256 amountOut) {
        amountOut = _swap(
            address(tokenB),
            address(tokenA),
            amountIn,
            amountOutMin,
            to,
            false
        );
    }

    /**
     * @notice Token A → Token B 精确输出交换
     * @param amountOut    期望收到的 Token B 数量
     * @param amountInMax  最多支付的 Token A 数量（滑点保护）
     * @param to           Token B 接收地址
     * @return amountIn    实际支付的 Token A 数量
     */
    function swapAForExactB(
        uint256 amountOut,
        uint256 amountInMax,
        address to
    ) external nonReentrant returns (uint256 amountIn) {
        amountIn = getAmountIn(amountOut, reserveA, reserveB);
        require(amountIn <= amountInMax, "DEX: excessive input amount");

        tokenA.transferFrom(msg.sender, address(this), amountIn);
        tokenB.transfer(to, amountOut);

        _updateReserves(reserveA + amountIn, reserveB - amountOut);

        emit Swap(msg.sender, address(tokenA), amountIn, address(tokenB), amountOut);
    }

    /**
     * @notice Token B → Token A 精确输出交换
     * @param amountOut    期望收到的 Token A 数量
     * @param amountInMax  最多支付的 Token B 数量（滑点保护）
     * @param to           Token A 接收地址
     * @return amountIn    实际支付的 Token B 数量
     */
    function swapBForExactA(
        uint256 amountOut,
        uint256 amountInMax,
        address to
    ) external nonReentrant returns (uint256 amountIn) {
        amountIn = getAmountIn(amountOut, reserveB, reserveA);
        require(amountIn <= amountInMax, "DEX: excessive input amount");

        tokenB.transferFrom(msg.sender, address(this), amountIn);
        tokenA.transfer(to, amountOut);

        _updateReserves(reserveA - amountOut, reserveB + amountIn);

        emit Swap(msg.sender, address(tokenB), amountIn, address(tokenA), amountOut);
    }

    // -------- 紧急功能 --------

    /**
     * @notice 紧急暂停时提取合约内全部代币（仅 owner）
     */
    function emergencyWithdraw(address token, address to) external onlyOwner {
        uint256 balance = IERC20(token).balanceOf(address(this));
        IERC20(token).transfer(to, balance);
    }

    // -------- 内部函数 --------

    function _swap(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 amountOutMin,
        address to,
        bool aToB
    ) internal returns (uint256 amountOut) {
        require(to != address(0), "DEX: zero address");
        require(amountIn > 0, "DEX: zero input");

        (uint256 resIn, uint256 resOut) = aToB
            ? (reserveA, reserveB)
            : (reserveB, reserveA);

        amountOut = getAmountOut(amountIn, resIn, resOut);
        require(amountOut >= amountOutMin, "DEX: insufficient output amount");

        IERC20(tokenIn).transferFrom(msg.sender, address(this), amountIn);
        IERC20(tokenOut).transfer(to, amountOut);

        if (aToB) {
            _updateReserves(reserveA + amountIn, reserveB - amountOut);
        } else {
            _updateReserves(reserveA - amountOut, reserveB + amountIn);
        }

        emit Swap(msg.sender, tokenIn, amountIn, tokenOut, amountOut);
    }

    function _updateReserves(uint256 _reserveA, uint256 _reserveB) internal {
        reserveA = _reserveA;
        reserveB = _reserveB;
        emit ReservesUpdated(_reserveA, _reserveB);
    }

    /// @dev Babylonian 方法开平方
    function _sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }
}
