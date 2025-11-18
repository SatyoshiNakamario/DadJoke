// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract DadJokeNFT is ERC721URIStorage, Ownable {
    uint256 private _nextTokenId = 1;
    mapping(address => bool) public minters;
    mapping(uint256 => string) public punchlines;

    string public popsicleBaseURI;
    string[] public popsiclePalette;

    event MinterUpdated(address indexed minter, bool allowed);
    event PunchlineSet(uint256 indexed tokenId, string punchline);
    event PopsicleMelted(uint256 indexed tokenId, string colorway, string metadataURI);

    modifier onlyMinter() {
        require(minters[msg.sender], "Not authorized");
        _;
    }

    constructor(string memory baseURI_) ERC721("DadJoke Stage", "PUNCHLINE") {
        popsicleBaseURI = baseURI_;
        // First collection hues to match dadjoke.io's melting popsicle hero
        popsiclePalette.push("MangoSunset");
        popsiclePalette.push("MintCondition");
        popsiclePalette.push("BlueberryBlast");
        popsiclePalette.push("GrapeGiggle");
    }

    function setMinter(address minter, bool allowed) external onlyOwner {
        minters[minter] = allowed;
        emit MinterUpdated(minter, allowed);
    }

    function setPopsicleBaseURI(string memory newBase) external onlyOwner {
        popsicleBaseURI = newBase;
    }

    function paletteLength() external view returns (uint256) {
        return popsiclePalette.length;
    }

    function addPaletteColor(string calldata colorway) external onlyOwner {
        popsiclePalette.push(colorway);
    }

    function mintCustomJoke(address to, string memory metadataURI, string memory punchlineText) public onlyMinter returns (uint256) {
        return _mintJoke(to, metadataURI, punchlineText);
    }

    function mintPopsicleReveal(address to, uint256 paletteIndex, string memory punchlineText) public onlyMinter returns (uint256) {
        require(paletteIndex < popsiclePalette.length, "Palette OOB");
        string memory tokenURIValue = string(abi.encodePacked(popsicleBaseURI, popsiclePalette[paletteIndex]));
        uint256 tokenId = _mintJoke(to, tokenURIValue, punchlineText);
        emit PopsicleMelted(tokenId, popsiclePalette[paletteIndex], tokenURIValue);
        return tokenId;
    }

    function updatePunchline(uint256 tokenId, string calldata punchlineText) external {
        require(_isApprovedOrOwner(msg.sender, tokenId) || minters[msg.sender], "Not allowed");
        punchlines[tokenId] = punchlineText;
        emit PunchlineSet(tokenId, punchlineText);
    }

    function _mintJoke(address to, string memory metadataURI, string memory punchlineText) internal returns (uint256) {
        uint256 newTokenId = _nextTokenId++;
        _safeMint(to, newTokenId);
        _setTokenURI(newTokenId, metadataURI);
        punchlines[newTokenId] = punchlineText;
        emit PunchlineSet(newTokenId, punchlineText);
        return newTokenId;
    }
}
