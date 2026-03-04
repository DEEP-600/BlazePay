// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title ComplianceToken
 * @author BlazePay
 * @notice Soulbound (non-transferable) KYC compliance token for the BlazePay
 *         cross-border remittance platform on Avalanche.
 * @dev Each address may hold at most one token. The token stores a full KYC
 *      record including tier, monthly spending limits, sanctions status, and
 *      corridor access. All ERC-721 transfer / approval functions are blocked
 *      to enforce soulbound semantics.
 */
contract ComplianceToken is ERC721, AccessControl, Pausable, ReentrancyGuard {
    // =========================================================================
    //                               ROLES
    // =========================================================================

    /// @notice Role for the backend wallet that mints tokens after Sumsub KYC.
    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");

    /// @notice Role for compliance officers who can deactivate / reactivate tokens.
    bytes32 public constant COMPLIANCE_ROLE = keccak256("COMPLIANCE_ROLE");

    // =========================================================================
    //                          TIER MONTHLY LIMITS
    // =========================================================================

    /// @notice Tier 1 monthly limit in USD cents ($200).
    uint256 public constant TIER_1_LIMIT = 20_000;

    /// @notice Tier 2 monthly limit in USD cents ($2,000).
    uint256 public constant TIER_2_LIMIT = 200_000;

    /// @notice Tier 3 monthly limit in USD cents ($10,000).
    uint256 public constant TIER_3_LIMIT = 1_000_000;

    // =========================================================================
    //                           DATA STRUCTURES
    // =========================================================================

    /// @notice On-chain KYC record bound to a single address / token.
    struct KYCRecord {
        bool exists;
        uint8 tier;
        uint256 monthlyLimit;
        uint256 monthlySpent;
        uint256 lastResetPeriod;
        uint256 verifiedAt;
        bool sanctionsCleared;
        bool active;
        string[] corridorAccess;
    }

    // =========================================================================
    //                             STORAGE
    // =========================================================================

    /// @dev KYC record for each user address.
    mapping(address => KYCRecord) private records;

    /// @dev Maps a user address to its token ID.
    mapping(address => uint256) private addressToTokenId;
    /// @dev Auto-incrementing token ID counter (starts at 1).
    uint256 private tokenIdCounter;

    // =========================================================================
    //                              EVENTS
    // =========================================================================

    /// @notice Emitted when a new compliance token is minted.
    event TokenMinted(
        address indexed user,
        uint8 tier,
        uint256 monthlyLimit,
        uint256 timestamp
    );

    /// @notice Emitted when a user's KYC tier is upgraded.
    event TierUpgraded(
        address indexed user,
        uint8 oldTier,
        uint8 newTier,
        uint256 newLimit
    );

    /// @notice Emitted when a compliance token is deactivated.
    event TokenDeactivated(
        address indexed user,
        string reason,
        uint256 timestamp
    );

    /// @notice Emitted when a compliance token is reactivated.
    event TokenReactivated(address indexed user, uint256 timestamp);

    /// @notice Emitted when a user's monthly spending is updated.
    event SpendingUpdated(
        address indexed user,
        uint256 amount,
        uint256 remaining,
        uint256 timestamp
    );

    /// @notice Emitted when a user's monthly limit counter is automatically reset.
    event MonthlyLimitReset(address indexed user, uint256 timestamp);

    // =========================================================================
    //                            CONSTRUCTOR
    // =========================================================================

    /**
     * @notice Deploys the ComplianceToken contract.
     * @param admin Address granted DEFAULT_ADMIN_ROLE (platform admin).
     * @param minter Address granted MINTER_ROLE (backend KYC wallet).
     * @param compliance Address granted COMPLIANCE_ROLE (compliance officer).
     */
    constructor(
        address admin,
        address minter,
        address compliance
    ) ERC721("BlazePay Compliance", "BZPKYC") {
        require(admin != address(0), "BlazePay: admin is zero address");
        require(minter != address(0), "BlazePay: minter is zero address");
        require(compliance != address(0), "BlazePay: compliance is zero address");

        _grantRole(DEFAULT_ADMIN_ROLE, admin);
        _grantRole(MINTER_ROLE, minter);
        _grantRole(COMPLIANCE_ROLE, compliance);
    }

    // =========================================================================
    //                          MINTING (KYC ISSUANCE)
    // =========================================================================

    /**
     * @notice Mints a soulbound compliance token for a verified user.
     * @dev Only callable by MINTER_ROLE. Each address may only hold one token.
     * @param user         Address of the KYC-verified user.
     * @param tier         KYC tier (1, 2, or 3).
     * @param sanctionsCleared Whether the user passed OFAC/UN/EU sanctions check.
     * @param corridors    Array of corridor strings the user has access to (e.g. "KZ-UZ").
     */
    function mintToken(
        address user,
        uint8 tier,
        bool sanctionsCleared,
        string[] memory corridors
    ) external onlyRole(MINTER_ROLE) whenNotPaused nonReentrant {
        require(user != address(0), "BlazePay: user is zero address");
        require(!records[user].exists, "BlazePay: token already minted for user");
        require(tier >= 1 && tier <= 3, "BlazePay: invalid tier");

        uint256 limit = _limitForTier(tier);

        tokenIdCounter++;
        uint256 newTokenId = tokenIdCounter;

        _safeMint(user, newTokenId);
        addressToTokenId[user] = newTokenId;

        KYCRecord storage r = records[user];
        r.exists = true;
        r.tier = tier;
        r.monthlyLimit = limit;
        r.monthlySpent = 0;
        r.lastResetPeriod = _getCurrentPeriod();
        r.verifiedAt = block.timestamp;
        r.sanctionsCleared = sanctionsCleared;
        r.active = true;

        for (uint256 i = 0; i < corridors.length; i++) {
            r.corridorAccess.push(corridors[i]);
        }

        emit TokenMinted(user, tier, limit, block.timestamp);
    }

    // =========================================================================
    //                          TIER UPGRADES
    // =========================================================================

    /**
     * @notice Upgrades a user's KYC tier (cannot downgrade).
     * @dev Only callable by COMPLIANCE_ROLE.
     * @param user    Address of the user to upgrade.
     * @param newTier The new KYC tier (must be higher than current tier).
     */
    function upgradeToken(
        address user,
        uint8 newTier
    ) external onlyRole(COMPLIANCE_ROLE) nonReentrant {
        require(user != address(0), "BlazePay: user is zero address");
        require(records[user].exists, "BlazePay: token does not exist");
        require(newTier >= 1 && newTier <= 3, "BlazePay: invalid tier");
        require(newTier > records[user].tier, "BlazePay: can only upgrade tier");

        uint8 oldTier = records[user].tier;
        uint256 newLimit = _limitForTier(newTier);

        records[user].tier = newTier;
        records[user].monthlyLimit = newLimit;

        emit TierUpgraded(user, oldTier, newTier, newLimit);
    }

    // =========================================================================
    //                        SPENDING ENFORCEMENT
    // =========================================================================

    /**
     * @notice Checks whether a user can spend the given amount and updates their
     *         monthly counter. Automatically resets the counter when a new period starts.
     * @dev Only callable by MINTER_ROLE (the BlazePay remittance contract).
     * @param user        Address of the spending user.
     * @param amountCents Amount to spend in USD cents.
     * @return success    True if the spending was allowed and recorded.
     */
    function checkAndUpdateSpending(
        address user,
        uint256 amountCents
    ) external onlyRole(MINTER_ROLE) whenNotPaused nonReentrant returns (bool success) {
        require(user != address(0), "BlazePay: user is zero address");
        require(records[user].exists, "BlazePay: token does not exist");
        require(records[user].active, "BlazePay: token is not active");
        require(records[user].sanctionsCleared, "BlazePay: sanctions not cleared");
        require(amountCents > 0, "BlazePay: amount must be greater than zero");

        KYCRecord storage r = records[user];

        // ---- Monthly reset logic ----
        uint256 currentPeriod = _getCurrentPeriod();
        if (currentPeriod > r.lastResetPeriod) {
            r.monthlySpent = 0;
            r.lastResetPeriod = currentPeriod;
            emit MonthlyLimitReset(user, block.timestamp);
        }

        // ---- Limit check ----
        require(
            r.monthlySpent + amountCents <= r.monthlyLimit,
            "BlazePay: spending exceeds monthly limit"
        );

        r.monthlySpent += amountCents;

        uint256 remaining = r.monthlyLimit - r.monthlySpent;
        emit SpendingUpdated(user, amountCents, remaining, block.timestamp);

        return true;
    }

    // =========================================================================
    //                  DEACTIVATION / REACTIVATION
    // =========================================================================

    /**
     * @notice Deactivates a user's compliance token (e.g. for fraud investigation).
     * @dev Only callable by COMPLIANCE_ROLE.
     * @param user   Address of the user whose token should be deactivated.
     * @param reason Human-readable reason for deactivation.
     */
    function deactivateToken(
        address user,
        string memory reason
    ) external onlyRole(COMPLIANCE_ROLE) nonReentrant {
        require(user != address(0), "BlazePay: user is zero address");
        require(records[user].exists, "BlazePay: token does not exist");
        require(records[user].active, "BlazePay: token already deactivated");

        records[user].active = false;

        emit TokenDeactivated(user, reason, block.timestamp);
    }

    /**
     * @notice Reactivates a previously deactivated compliance token.
     * @dev Only callable by COMPLIANCE_ROLE.
     * @param user Address of the user whose token should be reactivated.
     */
    function reactivateToken(
        address user
    ) external onlyRole(COMPLIANCE_ROLE) nonReentrant {
        require(user != address(0), "BlazePay: user is zero address");
        require(records[user].exists, "BlazePay: token does not exist");
        require(!records[user].active, "BlazePay: token already active");

        records[user].active = true;

        emit TokenReactivated(user, block.timestamp);
    }

    // =========================================================================
    //                          READ FUNCTIONS
    // =========================================================================

    /**
     * @notice Returns whether a user has been KYC-verified (token exists and is active).
     * @param user Address to check.
     * @return True if the user has an existing and active compliance token.
     */
    function isVerified(address user) external view returns (bool) {
        return records[user].exists && records[user].active;
    }

    /**
     * @notice Returns the user's KYC tier.
     * @param user Address to query.
     * @return The user's tier (1, 2, or 3). Returns 0 if no record exists.
     */
    function getTier(address user) external view returns (uint8) {
        return records[user].tier;
    }

    /**
     * @notice Returns the user's remaining monthly spending limit in USD cents.
     * @dev Accounts for automatic monthly reset: if a new period has started the
     *      full monthly limit is returned.
     * @param user Address to query.
     * @return The remaining spending limit in USD cents.
     */
    function getRemainingLimit(address user) external view returns (uint256) {
        KYCRecord storage r = records[user];
        if (!r.exists) return 0;

        uint256 currentPeriod = _getCurrentPeriod();
        if (currentPeriod > r.lastResetPeriod) {
            return r.monthlyLimit;
        }
        return r.monthlyLimit - r.monthlySpent;
    }

    /**
     * @notice Returns the user's spending so far in the current period.
     * @param user Address to query.
     * @return The amount spent in USD cents this period.
     */
    function getMonthlySpent(address user) external view returns (uint256) {
        KYCRecord storage r = records[user];
        if (!r.exists) return 0;

        uint256 currentPeriod = _getCurrentPeriod();
        if (currentPeriod > r.lastResetPeriod) {
            return 0;
        }
        return r.monthlySpent;
    }

    /**
     * @notice Returns whether the user has passed sanctions screening.
     * @param user Address to query.
     * @return True if sanctions are cleared.
     */
    function isSanctionsClear(address user) external view returns (bool) {
        return records[user].sanctionsCleared;
    }

    /**
     * @notice Returns whether the user's token is currently active.
     * @param user Address to query.
     * @return True if the token exists and is active.
     */
    function isActive(address user) external view returns (bool) {
        return records[user].exists && records[user].active;
    }

    /**
     * @notice Returns the full KYC record for a user.
     * @param user Address to query.
     * @return The complete KYCRecord struct (memory copy).
     */
    function getFullRecord(address user) external view returns (KYCRecord memory) {
        return records[user];
    }

    /**
     * @notice Checks whether a user has access to a specific remittance corridor.
     * @param user     Address to query.
     * @param corridor Corridor identifier string (e.g. "KZ-UZ").
     * @return True if the user's record includes the given corridor.
     */
    function hasCorridorAccess(
        address user,
        string memory corridor
    ) external view returns (bool) {
        KYCRecord storage r = records[user];
        for (uint256 i = 0; i < r.corridorAccess.length; i++) {
            if (
                keccak256(abi.encodePacked(r.corridorAccess[i])) ==
                keccak256(abi.encodePacked(corridor))
            ) {
                return true;
            }
        }
        return false;
    }

    // =========================================================================
    //                    SOULBOUND — BLOCK ALL TRANSFERS
    // =========================================================================

    /**
     * @notice Internal hook that blocks all token transfers except minting.
     * @dev Overrides ERC721._update to enforce soulbound (non-transferable) semantics.
     *      Minting (from == address(0)) is allowed; all other transfers revert.
     * @param to      Destination address.
     * @param tokenId Token ID being transferred.
     * @param auth    Address authorizing the transfer.
     * @return The previous owner (from ERC721._update on mint).
     */
    function _update(
        address to,
        uint256 tokenId,
        address auth
    ) internal override returns (address) {
        address from = _ownerOf(tokenId);
        if (from != address(0)) {
            revert("BlazePay: compliance tokens are non-transferable");
        }
        return super._update(to, tokenId, auth);
    }

    /**
     * @notice Blocked — compliance tokens are non-transferable.
     */
    function approve(address, uint256) public pure override {
        revert("BlazePay: compliance tokens are non-transferable");
    }

    /**
     * @notice Blocked — compliance tokens are non-transferable.
     */
    function setApprovalForAll(address, bool) public pure override {
        revert("BlazePay: compliance tokens are non-transferable");
    }

    // =========================================================================
    //                         ADMIN — PAUSE / UNPAUSE
    // =========================================================================

    /**
     * @notice Pauses all minting and spending operations (emergency stop).
     * @dev Only callable by DEFAULT_ADMIN_ROLE.
     */
    function pause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }

    /**
     * @notice Unpauses the contract, resuming normal operations.
     * @dev Only callable by DEFAULT_ADMIN_ROLE.
     */
    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    // =========================================================================
    //                       REQUIRED OVERRIDES
    // =========================================================================

    /**
     * @notice Returns whether the contract supports a given interface.
     * @dev Required override because both ERC721 and AccessControl declare supportsInterface.
     * @param interfaceId The interface identifier to check.
     * @return True if the interface is supported.
     */
    function supportsInterface(
        bytes4 interfaceId
    ) public view override(ERC721, AccessControl) returns (bool) {
        return super.supportsInterface(interfaceId);
    }

    // =========================================================================
    //                        INTERNAL HELPERS
    // =========================================================================

    /**
     * @notice Returns the current 30-day period index used for monthly limit resets.
     * @return The period number (block.timestamp / 30 days).
     */
    function _getCurrentPeriod() internal view returns (uint256) {
        return block.timestamp / 30 days;
    }

    /**
     * @notice Returns the monthly spending limit for a given tier.
     * @param tier KYC tier (1, 2, or 3).
     * @return The monthly limit in USD cents.
     */
    function _limitForTier(uint8 tier) internal pure returns (uint256) {
        if (tier == 1) return TIER_1_LIMIT;
        if (tier == 2) return TIER_2_LIMIT;
        if (tier == 3) return TIER_3_LIMIT;
        revert("BlazePay: invalid tier");
    }
}
