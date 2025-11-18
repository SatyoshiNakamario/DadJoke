// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";

import "./DadJokeNFT.sol";

contract DadJokeStage is Ownable, ReentrancyGuard, IERC721Receiver {
    using SafeERC20 for IERC20;

    enum StageType { Forum, LiveShow }

    struct StageInfo {
        uint256 id;
        address comedian;
        StageType stageType;
        string name;
        string description;
        bool active;
    }

    struct Auction {
        uint256 stageId;
        uint256 tokenId;
        uint256 endTime;
        uint256 highestBid;
        address highestBidder;
        uint256 minBid;
        bool settled;
        bool punchlineOnly;
        address comedian;
    }

    struct PunchlineSale {
        uint256 price;
        address seller;
        bool active;
    }

    IERC20 public immutable dadsToken;
    DadJokeNFT public immutable jokeNFT;

    uint256 public nextStageId = 1;
    uint96 public platformFeeBps = 250; // 2.5%
    address public treasury;

    mapping(uint256 => StageInfo) public stages;
    mapping(uint256 => uint256[]) public stageDrops;
    mapping(uint256 => uint256) public tokenStage; // tokenId => stageId
    mapping(uint256 => Auction) public auctions; // tokenId => auction data
    mapping(uint256 => PunchlineSale) public punchlineSales; // tokenId => punchline listing
    mapping(uint256 => address) public punchlineCollectors; // tokenId => wallet that owns the punchline rights

    event StageCreated(uint256 indexed stageId, address indexed comedian, StageType stageType, string name);
    event StageUpdated(uint256 indexed stageId, string newName, bool active);
    event StageDropMinted(uint256 indexed stageId, uint256 indexed tokenId, bool popsicleReveal, uint256 paletteIndex);
    event AuctionStarted(uint256 indexed tokenId, uint256 stageId, uint256 minBid, uint256 endTime, bool punchlineOnly);
    event BidPlaced(uint256 indexed tokenId, address indexed bidder, uint256 amount);
    event AuctionSettled(uint256 indexed tokenId, address indexed winner, uint256 winningBid, bool punchlineOnly);
    event PunchlineListed(uint256 indexed tokenId, address indexed seller, uint256 price);
    event PunchlineSaleCanceled(uint256 indexed tokenId);
    event PunchlineSold(uint256 indexed tokenId, address indexed collector, uint256 price);
    event PlatformFeeUpdated(uint96 newFeeBps, address treasury);

    modifier stageExists(uint256 stageId) {
        require(stages[stageId].comedian != address(0), "Unknown stage");
        _;
    }

    modifier onlyStageHost(uint256 stageId) {
        require(stages[stageId].comedian == msg.sender, "Not stage host");
        _;
    }

    modifier stageActive(uint256 stageId) {
        require(stages[stageId].active, "Stage inactive");
        _;
    }

    constructor(IERC20 _dadsToken, DadJokeNFT _jokeNFT, address treasuryWallet) {
        dadsToken = _dadsToken;
        jokeNFT = _jokeNFT;
        treasury = treasuryWallet;
    }

    function createStage(
        string calldata name,
        string calldata description,
        StageType stageType
    ) external returns (uint256 stageId) {
        stageId = nextStageId++;
        stages[stageId] = StageInfo({
            id: stageId,
            comedian: msg.sender,
            stageType: stageType,
            name: name,
            description: description,
            active: true
        });
        emit StageCreated(stageId, msg.sender, stageType, name);
    }

    function updateStageMetadata(
        uint256 stageId,
        string calldata newName,
        string calldata newDescription,
        bool active
    ) external stageExists(stageId) onlyStageHost(stageId) {
        StageInfo storage info = stages[stageId];
        info.name = newName;
        info.description = newDescription;
        info.active = active;
        emit StageUpdated(stageId, newName, active);
    }

    function mintPopsicleShowcase(
        uint256 stageId,
        uint256 paletteIndex,
        string calldata punchlineText
    ) external stageExists(stageId) stageActive(stageId) onlyStageHost(stageId) returns (uint256 tokenId) {
        tokenId = jokeNFT.mintPopsicleReveal(address(this), paletteIndex, punchlineText);
        _afterMint(stageId, tokenId);
        emit StageDropMinted(stageId, tokenId, true, paletteIndex);
    }

    function mintCustomShowcase(
        uint256 stageId,
        string calldata metadataURI,
        string calldata punchlineText
    ) external stageExists(stageId) stageActive(stageId) onlyStageHost(stageId) returns (uint256 tokenId) {
        tokenId = jokeNFT.mintCustomJoke(address(this), metadataURI, punchlineText);
        _afterMint(stageId, tokenId);
        emit StageDropMinted(stageId, tokenId, false, 0);
    }

    function listPunchline(uint256 tokenId, uint256 price) external {
        uint256 stageId = tokenStage[tokenId];
        require(stageId != 0, "Token not staged");
        require(price > 0, "Price required");
        StageInfo memory info = stages[stageId];
        require(info.comedian == msg.sender || punchlineCollectors[tokenId] == msg.sender, "Not permitted");

        punchlineSales[tokenId] = PunchlineSale({
            price: price,
            seller: msg.sender,
            active: true
        });
        emit PunchlineListed(tokenId, msg.sender, price);
    }

    function cancelPunchlineListing(uint256 tokenId) external {
        PunchlineSale storage sale = punchlineSales[tokenId];
        require(sale.active, "No listing");
        require(sale.seller == msg.sender || msg.sender == owner(), "Not seller");
        sale.active = false;
        emit PunchlineSaleCanceled(tokenId);
    }

    function buyPunchline(uint256 tokenId, uint256 maxPrice) external nonReentrant {
        PunchlineSale storage sale = punchlineSales[tokenId];
        require(sale.active, "Listing inactive");
        require(sale.price <= maxPrice, "Max price");
        sale.active = false;

        dadsToken.safeTransferFrom(msg.sender, address(this), sale.price);
        _payout(sale.seller, sale.price);
        punchlineCollectors[tokenId] = msg.sender;

        emit PunchlineSold(tokenId, msg.sender, sale.price);
    }

    function startAuction(
        uint256 stageId,
        uint256 tokenId,
        uint256 minBid,
        uint256 duration,
        bool punchlineOnly
    ) external stageExists(stageId) stageActive(stageId) onlyStageHost(stageId) {
        require(tokenStage[tokenId] == stageId, "Wrong stage");
        require(jokeNFT.ownerOf(tokenId) == address(this), "Stage not custodian");
        require(duration >= 1 hours, "Duration short");
        require(minBid > 0, "Min bid 0");

        Auction storage existing = auctions[tokenId];
        require(existing.endTime == 0 || existing.settled, "Auction active");

        auctions[tokenId] = Auction({
            stageId: stageId,
            tokenId: tokenId,
            endTime: block.timestamp + duration,
            highestBid: 0,
            highestBidder: address(0),
            minBid: minBid,
            settled: false,
            punchlineOnly: punchlineOnly,
            comedian: stages[stageId].comedian
        });

        emit AuctionStarted(tokenId, stageId, minBid, block.timestamp + duration, punchlineOnly);
    }

    function bid(uint256 tokenId, uint256 amount) external nonReentrant {
        Auction storage auction = auctions[tokenId];
        require(auction.endTime != 0 && !auction.settled, "No auction");
        require(block.timestamp < auction.endTime, "Auction ended");
        require(amount >= auction.minBid, "Below reserve");
        require(amount > auction.highestBid, "Bid too low");

        dadsToken.safeTransferFrom(msg.sender, address(this), amount);

        if (auction.highestBidder != address(0)) {
            dadsToken.safeTransfer(auction.highestBidder, auction.highestBid);
        }

        auction.highestBidder = msg.sender;
        auction.highestBid = amount;

        emit BidPlaced(tokenId, msg.sender, amount);
    }

    function settleAuction(uint256 tokenId) public nonReentrant {
        Auction storage auction = auctions[tokenId];
        require(auction.endTime != 0, "No auction");
        require(!auction.settled, "Settled");
        require(block.timestamp >= auction.endTime, "Auction live");

        auction.settled = true;

        if (auction.highestBidder != address(0)) {
            _payout(auction.comedian, auction.highestBid);
            if (auction.punchlineOnly) {
                punchlineCollectors[tokenId] = auction.highestBidder;
            } else {
                jokeNFT.safeTransferFrom(address(this), auction.highestBidder, tokenId);
            }
            emit AuctionSettled(tokenId, auction.highestBidder, auction.highestBid, auction.punchlineOnly);
        } else {
            emit AuctionSettled(tokenId, address(0), 0, auction.punchlineOnly);
        }
    }

    function claimShowAsset(uint256 stageId, uint256 tokenId, address to)
        external
        stageExists(stageId)
        onlyStageHost(stageId)
    {
        require(tokenStage[tokenId] == stageId, "Token mismatch");
        require(jokeNFT.ownerOf(tokenId) == address(this), "Stage not custodian");
        Auction storage auction = auctions[tokenId];
        require(auction.endTime == 0 || auction.settled, "Auction running");
        jokeNFT.safeTransferFrom(address(this), to, tokenId);
    }

    function setPlatformFee(uint96 newFeeBps, address newTreasury) external onlyOwner {
        require(newFeeBps <= 1_000, "Fee too high");
        require(newTreasury != address(0), "Treasury required");
        platformFeeBps = newFeeBps;
        treasury = newTreasury;
        emit PlatformFeeUpdated(newFeeBps, newTreasury);
    }

    function getStageDrops(uint256 stageId) external view returns (uint256[] memory) {
        return stageDrops[stageId];
    }

    function stageSummary(uint256 stageId)
        external
        view
        returns (StageInfo memory info, uint256 dropCount)
    {
        info = stages[stageId];
        dropCount = stageDrops[stageId].length;
    }

    function onERC721Received(
        address,
        address,
        uint256,
        bytes calldata
    ) external pure override returns (bytes4) {
        return IERC721Receiver.onERC721Received.selector;
    }

    function _afterMint(uint256 stageId, uint256 tokenId) internal {
        stageDrops[stageId].push(tokenId);
        tokenStage[tokenId] = stageId;
        punchlineCollectors[tokenId] = stages[stageId].comedian;
    }

    function _payout(address recipient, uint256 amount) internal {
        uint256 fee = (amount * platformFeeBps) / 10_000;
        address treasuryWallet = treasury == address(0) ? owner() : treasury;
        if (fee > 0) {
            dadsToken.safeTransfer(treasuryWallet, fee);
        }
        dadsToken.safeTransfer(recipient, amount - fee);
    }
}
