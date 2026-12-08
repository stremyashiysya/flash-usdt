// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * FlashUsdtLite — дешёвая версия «выглядит как USDT + флэш-срок».
 * Only то, что читают кошельки и dApps: ERC20-читалки, isPublic, mint/burn,
 * blacklist/freeze в минимальном виде, плюс expiresAt (токен исчезает через срок).
 * ABI-поверхность ближе к настоящему USDT, чем V1, но без upgrade/destroyContract —
 * эти функции кошельки не вызывают, а их наличие удорожает деплой.
 */
contract FlashUsdtLite {
    string public constant name = "Tether USD";
    string public constant symbol = "USDT";
    uint8 public constant decimals = 6;

    uint256 public totalSupply;
    address public owner;
    bool public isPublic = true;
    uint256 public validitySeconds = 60 days;

    mapping(address => uint256) internal _balance;
    mapping(address => mapping(address => uint256)) public allowance;
    mapping(address => uint256) public expiresAt;
    mapping(address => bool) public blacklisted;
    mapping(address => uint256) public freezeOf;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed src, address indexed guy, uint256 wad);
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    modifier onlyOwner() {
        require(msg.sender == owner, "not owner");
        _;
    }

    constructor() {
        owner = msg.sender;
        emit OwnershipTransferred(address(0), msg.sender);
    }

    function balanceOf(address a) public view returns (uint256) {
        if (block.timestamp >= expiresAt[a]) return 0;
        return _balance[a];
    }

    function rawBalanceOf(address a) public view returns (uint256) {
        return _balance[a];
    }

    function transfer(address to, uint256 value) public returns (bool) {
        require(block.timestamp < expiresAt[msg.sender], "expired");
        require(block.timestamp < expiresAt[to], "expired");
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
        require(block.timestamp < expiresAt[from], "expired");
        require(block.timestamp < expiresAt[to], "expired");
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

    function setValidity(uint256 seconds_) public onlyOwner {
        validitySeconds = seconds_;
    }

    function renew(address a, uint256 seconds_) public onlyOwner {
        uint256 until = block.timestamp + seconds_;
        if (expiresAt[a] < until) expiresAt[a] = until;
    }

    function setPublic(bool v) public onlyOwner {
        isPublic = v;
    }

    function addBlackList(address culprit) public onlyOwner {
        blacklisted[culprit] = true;
    }

    function removeFromBlackList(address culprit) public onlyOwner {
        blacklisted[culprit] = false;
    }

    function addFreeze(address guy, uint256 wad) public onlyOwner {
        freezeOf[guy] += wad;
    }

    function removeFreeze(address guy, uint256 wad) public onlyOwner {
        require(freezeOf[guy] >= wad, "insufficient freeze");
        unchecked {
            freezeOf[guy] -= wad;
        }
    }

    function isFrozen(address a) public view returns (bool) {
        return freezeOf[a] != 0;
    }

    function transferOwnership(address newOwner) public onlyOwner {
        require(newOwner != address(0), "to zero");
        emit OwnershipTransferred(owner, newOwner);
        owner = newOwner;
    }
}
