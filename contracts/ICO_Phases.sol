// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract ICO_Phases {
    enum Phase { Seed, Private, Public }
    struct PhaseConfig {
        uint256 tokenPrice;       // price per whole token (before decimals) expressed in wei
        uint256 tokenAllocation;  // how many tokens can be sold during the phase
        uint256 walletLimit;      // per wallet cap for the phase
        bool kycRequired;         // whether addresses must be approved
    }

    Phase public currentPhase;
    uint256 public phaseStartTime;
    uint256 public seedPhaseDuration = 7 days;
    uint256 public privatePhaseDuration = 14 days;
    uint256 public publicPhaseDuration = 21 days;

    mapping(Phase => PhaseConfig) internal phaseConfigs;
    mapping(Phase => uint256) public phaseSales; // Amount of tokens sold in each phase

    event PhaseAdvanced(Phase indexed newPhase);

    function _setDefaultPhaseConfigs(uint256 basePrice) internal {
        // Base price is provided by the ICO and can be adjusted per deployment
        phaseConfigs[Phase.Seed] = PhaseConfig({
            tokenPrice: basePrice,
            tokenAllocation: 10_000_000 * 1e9,
            walletLimit: 500_000 * 1e9,
            kycRequired: true
        });

        phaseConfigs[Phase.Private] = PhaseConfig({
            tokenPrice: basePrice * 2,
            tokenAllocation: 20_000_000 * 1e9,
            walletLimit: 1_000_000 * 1e9,
            kycRequired: true
        });

        phaseConfigs[Phase.Public] = PhaseConfig({
            tokenPrice: basePrice * 3,
            tokenAllocation: 70_000_000 * 1e9,
            walletLimit: 5_000_000 * 1e9,
            kycRequired: false
        });
    }

    function _setPhaseConfig(
        Phase phase,
        uint256 price,
        uint256 allocation,
        uint256 walletLimit,
        bool kycRequired
    ) internal {
        phaseConfigs[phase] = PhaseConfig({
            tokenPrice: price,
            tokenAllocation: allocation,
            walletLimit: walletLimit,
            kycRequired: kycRequired
        });
    }

    function startSeedPhase() internal {
        currentPhase = Phase.Seed;
        phaseStartTime = block.timestamp;
        emit PhaseAdvanced(Phase.Seed);
    }

    function startPrivatePhase() internal {
        currentPhase = Phase.Private;
        phaseStartTime = block.timestamp;
        emit PhaseAdvanced(Phase.Private);
    }

    function startPublicPhase() internal {
        currentPhase = Phase.Public;
        phaseStartTime = block.timestamp;
        emit PhaseAdvanced(Phase.Public);
    }

    function getCurrentPhase() public view returns (Phase) {
        if (currentPhase == Phase.Seed && block.timestamp >= phaseStartTime + seedPhaseDuration) {
            return Phase.Private;
        } else if (currentPhase == Phase.Private && block.timestamp >= phaseStartTime + privatePhaseDuration) {
            return Phase.Public;
        } else {
            return currentPhase;
        }
    }

    function _syncPhaseWithClock() internal returns (Phase) {
        Phase onChainPhase = getCurrentPhase();
        if (onChainPhase != currentPhase) {
            if (onChainPhase == Phase.Private) {
                startPrivatePhase();
            } else if (onChainPhase == Phase.Public) {
                startPublicPhase();
            }
        }
        return currentPhase;
    }

    function _currentPhaseConfig() internal view returns (PhaseConfig memory) {
        return phaseConfigs[currentPhase];
    }
}
