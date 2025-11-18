// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./DadJoke.sol";
import "./ICO_Phases.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract ICO is Ownable, ICO_Phases, ReentrancyGuard {

    DadJoke public dadJokeToken; // Referencing the DadJoke contract
    uint256 public tokenPrice; // Base price used to seed phase configs
    uint256 public totalTokensSold; // Total tokens sold during the ICO
    uint256 public icoStartTime; // When it all starts
    uint256 public icoEndTime; // When it all ends
    bool public icoActive; // If it's still going on or not

    mapping(address => uint256) public contributions; // Token amount acquired per wallet
    mapping(address => bool) public kycApproved; // Manual compliance switch per participant

    event TokensPurchased(address indexed buyer, uint256 amount, uint256 paid, Phase phase);
    event ICOClosed(uint256 timestamp);
    event TokenPriceUpdated(uint256 newPrice);
    event FundsWithdrawn(address indexed recipient, uint256 amount);
    event KYCStatusUpdated(address indexed account, bool approved);

    constructor(DadJoke _dadJokeToken, uint256 duration, uint256 price) {
        dadJokeToken = _dadJokeToken; // Set the DadJoke token
        tokenPrice = price; // Set the base token price
        icoStartTime = block.timestamp; // Set the ICO start time
        icoEndTime = block.timestamp + duration; // Set ICO end time
        icoActive = true; // Set it off!

        // Initialize phase configuration and timers
        _setDefaultPhaseConfigs(price);
        startSeedPhase(); // Start with the Seed Phase
    }

    modifier onlyDuringICO() {
        require(icoActive, "ICO isn't active");
        require(block.timestamp >= icoStartTime && block.timestamp <= icoEndTime, "ICO isn't going on. Don't worry 'bout it.");
        _;
    }

    function buyTokens(uint256 minExpectedTokens) public payable onlyDuringICO nonReentrant {
        require(msg.value > 0, "Send ETH to buy DADS");

        _syncPhaseWithClock();
        Phase livePhase = currentPhase;
        PhaseConfig memory config = _currentPhaseConfig();
        require(config.tokenPrice > 0, "Phase not configured");

        if (config.kycRequired) {
            require(kycApproved[msg.sender], "KYC approval required");
        }

        uint256 decimalsFactor = 10 ** dadJokeToken.decimals();
        uint256 tokensToBuy = (msg.value * decimalsFactor) / config.tokenPrice; // Calculate tokens to buy
        require(tokensToBuy > 0, "Contribution too small");
        if (minExpectedTokens > 0) {
            require(tokensToBuy >= minExpectedTokens, "Slippage exceeds limit");
        }

        if (config.walletLimit > 0) {
            require(contributions[msg.sender] + tokensToBuy <= config.walletLimit, "Wallet allocation reached");
        }
        require(phaseSales[livePhase] + tokensToBuy <= config.tokenAllocation, "Phase allocation met");
        require(tokensToBuy <= dadJokeToken.balanceOf(address(this)), "Not enough DADS in the ICO contract");

        contributions[msg.sender] += tokensToBuy;
        phaseSales[livePhase] += tokensToBuy;
        totalTokensSold += tokensToBuy;

        dadJokeToken.transfer(msg.sender, tokensToBuy);
        emit TokensPurchased(msg.sender, tokensToBuy, msg.value, livePhase);
    }

    function endICO() public onlyOwner {
        require(icoActive, "ICO already closed");
        require(block.timestamp > icoEndTime, "ICO is still going on.");
        icoActive = false; // End it all!
        emit ICOClosed(block.timestamp);
    }

    function setTokenPrice(uint256 newPrice) public onlyOwner {
        tokenPrice = newPrice; // A
        _setDefaultPhaseConfigs(newPrice);
        emit TokenPriceUpdated(newPrice);
    }

    function configurePhase(
        Phase phase,
        uint256 price,
        uint256 allocation,
        uint256 walletLimit,
        bool kycRequired
    ) external onlyOwner {
        _setPhaseConfig(phase, price, allocation, walletLimit, kycRequired);
    }

    function approveKYC(address participant, bool approved) external onlyOwner {
        kycApproved[participant] = approved;
        emit KYCStatusUpdated(participant, approved);
    }

    function withdrawFunds(address payable recipient, uint256 amount) public onlyOwner {
        require(!icoActive, "ICO must be closed");
        require(recipient != address(0), "Zero recipient");
        require(amount <= address(this).balance, "Insufficient ETH");
        recipient.transfer(amount); // Withdraw accumulated funds
        emit FundsWithdrawn(recipient, amount);
    }

    function reclaimUnsoldTokens(address recipient, uint256 amount) external onlyOwner {
        require(!icoActive, "ICO must be closed");
        require(recipient != address(0), "Zero recipient");
        dadJokeToken.transfer(recipient, amount);
    }

    function depositSaleInventory(uint256 amount) external onlyOwner {
        dadJokeToken.transferFrom(msg.sender, address(this), amount);
    }

    function phaseComplianceView(address wallet)
        external
        view
        returns (
            Phase phase,
            PhaseConfig memory config,
            uint256 walletPurchased,
            uint256 soldInPhase
        )
    {
        phase = getCurrentPhase();
        config = phaseConfigs[phase];
        walletPurchased = contributions[wallet];
        soldInPhase = phaseSales[phase];
    }
}
