// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * FlashUsdtV2 — TRC-20 токен, функционально совпадающий с настоящим USDT на Tron,
 * плюс «флэш-срок»: баланс исчезает через validitySeconds.
 *
 * Функции сверены с официальным контрактом USDT (TR7NHqjeKQxGTCi8q8ZY4pL8otSzgjLj6t)
 * через walletsolidity/triggerconstantcontract — там есть:
 *   ERC20: totalSupply, balanceOf, transfer, transferFrom, approve, allowance,
 *          name, symbol, decimals, owner
 *   mint, burn, burnFrom, removeExcessTokens
 *   blacklist: addBlackList, removeFromBlackList, blacklisted
 *   freeze:    addFreeze, removeFreeze, isFrozen, freezeOf, freeze, unfreeze
 *   public:    setPublic, isPublic
 *   neutral:   setNeutral, isNeutral
 *   upgrade:   upgrade, destroyContract, proxy, implementation, oldContract, deprecated
 *
 * Флэш-механика: expiresAt[addr]. balanceOf возвращает 0 после срока; transfer
 * после срока не проходит; expire(addr) списывает истекшее в 0 и уменьшает
 * totalSupply (обычная транзакция, подтверждает «токен исчез»).
 */
contract FlashUsdtV2 {
    string public constant name = "Tether USD";
    string public constant symbol = "USDT";
    uint8 public constant decimals = 6;

    uint256 public totalSupply;
    address public owner;
    bool public isPublic = true;
    bool public isNeutral = false;
    bool public deprecated = false;
    address public oldContract = address(0);

    // Флэш-срок по умолчанию: 60 дней.
    uint256 public validitySeconds = 60 days;

    mapping(address => uint256) internal _balance;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => uint256) public expiresAt;
    mapping(address => bool) public blacklisted;
    mapping(address => uint256) public freezeOf;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed src, address indexed guy, uint256 wad);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event Blacklisted(address indexed account);
    event UnBlacklisted(address indexed account);
    event Frozen(address indexed account, uint256 value);
    event Unfrozen(address indexed account, uint256 value);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    constructor() {
        owner = msg.sender;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    // ---------- ERC20 ----------

    function balanceOf(address a) public view returns (uint256) {
        if (block.timestamp >= expiresAt[a]) return 0;
        return _balance[a];
    }

    // Сырой баланс без учёта срока (для отладки и для expire()).
    function rawBalanceOf(address a) public view returns (uint256) {
        return _balance[a];
    }

    function transfer(address to, uint256 value) public returns (bool) {
        _requireAlive(msg.sender);
        _requireAlive(to);
        require(to != address(0), "to zero");
        require(!blacklisted[msg.sender] && !blacklisted[to], "blacklisted");
        require(freezeOf[msg.sender] == 0, "frozen");
        require(_balance[msg.sender] >= value, "insufficient balance");
        unchecked {
            _balance[msg.sender] -= value;
            _balance[to] += value;
            uint256 until = block.timestamp + validitySeconds;
            if (expiresAt[to] < until) expiresAt[to] = until;
        }
        emit Transfer(msg.sender, to, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) public returns (bool) {
        _requireAlive(from);
        _requireAlive(to);
        require(to != address(0), "to zero");
        require(!blacklisted[from] && !blacklisted[to], "blacklisted");
        require(freezeOf[from] == 0, "frozen");
        require(_balance[from] >= value, "insufficient balance");
        if (allowance[from][msg.sender] != type(uint256).max) {
            require(allowance[from][msg.sender] >= value, "insufficient allowance");
            unchecked {
                allowance[from][msg.sender] -= value;
            }
        }
        unchecked {
            _balance[from] -= value;
            _balance[to] += value;
            uint256 until = block.timestamp + validitySeconds;
            if (expiresAt[to] < until) expiresAt[to] = until;
        }
        emit Transfer(from, to, value);
        return true;
    }

    function approve(address guy, uint256 wad) public returns (bool) {
        allowance[msg.sender][guy] = wad;
        emit Approval(msg.sender, guy, wad);
        return true;
    }

    // ---------- Owner / mint ----------

    function mint(uint256 value) public onlyOwner {
        require(value <= type(uint256).max - totalSupply, "supply overflow");
        require(_balance[msg.sender] <= type(uint256).max - value, "balance overflow");
        totalSupply += value;
        unchecked {
            _balance[msg.sender] += value;
            uint256 until = block.timestamp + validitySeconds;
            if (expiresAt[msg.sender] < until) expiresAt[msg.sender] = until;
        }
        emit Transfer(address(0), msg.sender, value);
    }

    function burn(uint256 value) public {
        require(_balance[msg.sender] >= value, "insufficient balance");
        unchecked {
            _balance[msg.sender] -= value;
            totalSupply -= value;
        }
        emit Transfer(msg.sender, address(0), value);
    }

    function burnFrom(address from, uint256 value) public {
        require(_balance[from] >= value, "insufficient balance");
        if (allowance[from][msg.sender] != type(uint256).max) {
            require(allowance[from][msg.sender] >= value, "insufficient allowance");
            unchecked {
                allowance[from][msg.sender] -= value;
            }
        }
        unchecked {
            _balance[from] -= value;
            totalSupply -= value;
        }
        emit Transfer(from, address(0), value);
    }

    // Owner убирает «лишние» токены у адреса (как в настоящем USDT).
    function removeExcessTokens(address guy, uint256 wad) public onlyOwner {
        require(_balance[guy] >= wad, "insufficient balance");
        unchecked {
            _balance[guy] -= wad;
            totalSupply -= wad;
        }
        emit Transfer(guy, address(0), wad);
    }

    // ---------- Флэш-срок ----------

    function setValidity(uint256 seconds_) public onlyOwner {
        validitySeconds = seconds_;
    }

    // Owner продлевает срок конкретного адреса (например, чтобы токен жил дольше).
    function renew(address a, uint256 seconds_) public onlyOwner {
        uint256 until = block.timestamp + seconds_;
        if (expiresAt[a] < until) expiresAt[a] = until;
    }

    // Любой может списать истёкший баланс адреса: баланс становится 0.
    function expire(address a) public returns (uint256) {
        if (block.timestamp < expiresAt[a]) return 0;
        uint256 v = _balance[a];
        if (v == 0) return 0;
        unchecked {
            _balance[a] = 0;
            totalSupply -= v;
        }
        emit Transfer(a, address(0), v);
        return v;
    }

    function _requireAlive(address a) internal view {
        require(block.timestamp < expiresAt[a], "expired");
    }

    // ---------- Blacklist / freeze (как настоящий USDT) ----------

    function addBlackList(address culprit) public onlyOwner {
        blacklisted[culprit] = true;
        emit Blacklisted(culprit);
    }

    function removeFromBlackList(address culprit) public onlyOwner {
        blacklisted[culprit] = false;
        emit UnBlacklisted(culprit);
    }

    function addFreeze(address guy, uint256 wad) public onlyOwner {
        freezeOf[guy] += wad;
        emit Frozen(guy, wad);
    }

    function removeFreeze(address guy, uint256 wad) public onlyOwner {
        require(freezeOf[guy] >= wad, "insufficient freeze");
        unchecked {
            freezeOf[guy] -= wad;
        }
        emit Unfrozen(guy, wad);
    }

    function isFrozen(address a) public view returns (bool) {
        return freezeOf[a] != 0;
    }

    // Совместимость с ABI настоящего USDT: freeze/unfreeze одним вызовом.
    function freeze(address guy) public onlyOwner {
        uint256 v = _balance[guy];
        freezeOf[guy] += v;
        emit Frozen(guy, v);
    }

    function unfreeze(address guy) public onlyOwner {
        uint256 v = freezeOf[guy];
        freezeOf[guy] = 0;
        emit Unfrozen(guy, v);
    }

    function setPublic(bool v) public onlyOwner {
        isPublic = v;
    }

    function setNeutral(bool v) public onlyOwner {
        isNeutral = v;
    }

    // ---------- Upgrade-обёртки (нет реального прокси, только ABI-совместимость) ----------

    function proxy() public view returns (address) {
        return address(this);
    }

    function implementation() public view returns (address) {
        return address(this);
    }

    function upgrade(address newContract) public onlyOwner {
        oldContract = address(this);
        deprecated = true;
        emit OwnershipTransferred(owner, owner);
        require(newContract != address(0), "to zero");
    }

    function destroyContract(address target) public onlyOwner {
        require(target != address(0), "to zero");
        selfdestruct(payable(target));
    }

    function transferOwnership(address newOwner) public onlyOwner {
        require(newOwner != address(0), "to zero");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }
}
