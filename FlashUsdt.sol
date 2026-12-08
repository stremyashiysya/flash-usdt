// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * Тестовый TRC-20 токен, который в кошельке выглядит как USDT.
 *
 * Визуальное совпадение даёт только name/symbol/decimals:
 *   name    = "Tether USD"
 *   symbol  = "USDT"
 *   decimals= 6
 * Отличие от настоящего USDT — адрес контракта (он ваш), и отсутствие
 * ликвидности: этот токен никто не покупает, поэтому «≈1 USD» на экране
 * ничего не значит.
 *
 * Важно для Tron: контракт обязан совпадать со стандартным ABI TRC-20, иначе
 * Tron не классифицирует его как токен. Ниже реализованы все обязательные
 * сигнатуры: name, symbol, decimals, totalSupply, balanceOf, transfer,
 * transferFrom, approve, allowance, isPublic.
 *
 * Деплой: Tron IDE / Remix с Tron-провайдером, либо в кошельке
 * «Contract → Create» с compiled bytecode ниже.
 */
contract FlashUsdt {
    string public constant name = "Tether USD";
    string public constant symbol = "USDT";
    uint8 public constant decimals = 6;

    uint256 public totalSupply;
    address public owner;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    // Tron-специфичный флаг: публичный токен кошельки показывают как обычный.
    bool public isPublic = true;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner_, address indexed spender, uint256 value);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    constructor() {
        owner = msg.sender;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    function transfer(address to, uint256 value) public returns (bool) {
        require(to != address(0), "to zero");
        require(balanceOf[msg.sender] >= value, "insufficient balance");
        require(balanceOf[to] <= type(uint256).max - value, "balance overflow");
        unchecked {
            balanceOf[msg.sender] -= value;
            balanceOf[to] += value;
        }
        emit Transfer(msg.sender, to, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) public returns (bool) {
        require(to != address(0), "to zero");
        require(balanceOf[from] >= value, "insufficient balance");
        if (allowance[from][msg.sender] != type(uint256).max) {
            require(allowance[from][msg.sender] >= value, "insufficient allowance");
            unchecked {
                allowance[from][msg.sender] -= value;
            }
        }
        require(balanceOf[to] <= type(uint256).max - value, "balance overflow");
        unchecked {
            balanceOf[from] -= value;
            balanceOf[to] += value;
        }
        emit Transfer(from, to, value);
        return true;
    }

    function approve(address spender, uint256 value) public returns (bool) {
        allowance[msg.sender][spender] = value;
        emit Approval(msg.sender, spender, value);
        return true;
    }

    // Максимум, который ещё можно выдать: до type(uint256).max.
    function maxMintable() public view returns (uint256) {
        return type(uint256).max - totalSupply;
    }

    function mint(uint256 value) public onlyOwner {
        require(value <= type(uint256).max - totalSupply, "supply overflow");
        require(balanceOf[msg.sender] <= type(uint256).max - value, "balance overflow");
        totalSupply += value;
        unchecked {
            balanceOf[msg.sender] += value;
        }
        emit Transfer(address(0), msg.sender, value);
    }

    function burn(uint256 value) public {
        require(balanceOf[msg.sender] >= value, "insufficient balance");
        unchecked {
            balanceOf[msg.sender] -= value;
            totalSupply -= value;
        }
        emit Transfer(msg.sender, address(0), value);
    }

    function setPublic(bool v) public onlyOwner {
        isPublic = v;
    }

    function transferOwnership(address newOwner) public onlyOwner {
        require(newOwner != address(0), "to zero");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }
}
