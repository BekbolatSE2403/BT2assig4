# DAO Governance Research Document
## Blockchain Technologies 2 — Assignment 4, Part 6

---

### 1. Governance Models: Comparative Analysis

#### 1.1 Token-Weighted Voting

Token-weighted voting is the most common governance model in DeFi. Each token equals one vote. The more tokens you hold, the more influence you have.

**Advantages:**
- Simple to implement and understand
- Economic alignment: those with more stake have more say
- Sybil-resistant: tokens cost money, cannot create fake identities
- Works well with delegation (ERC20Votes)

**Disadvantages:**
- Plutocracy: wealthy token holders dominate
- Low participation: small holders feel their vote doesn't matter
- Vote buying: tokens can be borrowed or bought temporarily

**Used by:** Uniswap, Compound, Aave, ENS

---

#### 1.2 Quadratic Voting

Quadratic voting makes each additional vote more expensive. Instead of 1 token = 1 vote, the cost of N votes is N^2 tokens.

| Votes | Cost (Token-Weighted) | Cost (Quadratic) |
|-------|----------------------|------------------|
| 1 | 1 | 1 |
| 2 | 2 | 4 |
| 5 | 5 | 25 |
| 10 | 10 | 100 |

**Advantages:**
- Reduces whale dominance
- Encourages thoughtful voting (limited votes per issue)
- More egalitarian outcomes

**Disadvantages:**
- Complex to implement and verify
- Sybil attacks possible if identity not verified
- Hard to prevent vote splitting across wallets

**Used by:** Gitcoin Grants, Optimism Citizens' House

---

#### 1.3 Conviction Voting

Conviction voting adds a time dimension. Users stake tokens on a proposal, and their voting power grows over time. Proposals pass when accumulated conviction exceeds a threshold.

**Advantages:**
- Prevents last-minute vote buying
- Rewards long-term commitment
- Allows multiple proposals to compete for attention
- Users can change their vote any time

**Disadvantages:**
- Slow: proposals take days or weeks to pass
- Complex UX: hard for users to understand
- Early proposals have advantage

**Used by:** 1Hive, Gardens, Commons Stack

---

#### 1.4 VeToken (Vote-Escrowed Token) Model

Users lock tokens for a set period to receive veTokens with voting power. Longer lock = more voting power.

**Advantages:**
- Long-term alignment
- Reduced circulating supply
- Can include additional rewards (fee sharing, boosted yields)

**Disadvantages:**
- Illiquidity for locked tokens
- Complex to exit early

**Used by:** Curve (veCRV), Balancer (veBAL)

---

#### 1.5 Comparison Table

| Model | Whale Resistance | Speed | Complexity | Sybil Resistance |
|-------|-----------------|-------|------------|------------------|
| Token-Weighted | Low | Fast | Low | High |
| Quadratic | Medium | Fast | Medium | Low |
| Conviction | High | Slow | High | Medium |
| veToken | Medium | Fast | Medium | High |

---

### 2. Real-World DAO Analysis

#### 2.1 Uniswap Governance

**Token:** UNI (1 billion total supply)

**Governance Parameters:**
- Proposal threshold: 2.5M UNI (0.25%)
- Quorum: 40M UNI (4%)
- Voting period: 7 days
- Timelock: 2 days

**Notable Proposal: Fee Switch (Ongoing since 2020)**
The Uniswap fee switch would enable protocol fees on select pools, directing revenue to UNI token holders. Despite being the most debated governance topic in DeFi, the proposal has never passed due to:
- Regulatory concerns (activating fees may classify UNI as a security)
- Fear of reduced liquidity provider returns
- Whale dominance in voting

**Voter Turnout:** Typically 3-8% of total supply. Quorum is rarely met without large delegate coordination.

**Outcome:** Uniswap governance demonstrates that even well-designed systems can stall on controversial decisions. The fee switch remains unimplemented after 4+ years of debate.

---

#### 2.2 Compound Governance

**Token:** COMP (10 million total supply)

**Governance Parameters:**
- Proposal threshold: 65,000 COMP (0.65%)
- Quorum: 400,000 COMP (4%)
- Voting period: 3 days
- Timelock: 2 days

**Notable Proposal: Compound III (Comet) Launch (2022)**
Compound III was a complete redesign of the lending protocol, moving from a pooled-risk model to a single-borrowable-asset model. The governance process:
- Multiple proposals for each deployment chain
- Extensive forum discussion (weeks before on-chain)
- Strong delegate participation
- All proposals passed with overwhelming support (>95% For)

**Voter Turnout:** 8-12% for major proposals. Compound has strong delegate participation from universities (Stanford, Berkeley, Penn Blockchain).

**Outcome:** Compound governance demonstrates effective major protocol evolution through DAO voting. The delegate system ensures informed voting on technical proposals.

---

### 3. Governance Attack Analysis

#### 3.1 Beanstalk Governance Attack (April 2022)

**What happened:**
The attacker used a flash loan to borrow $1 billion worth of Beanstalk governance tokens (BEAN), passed a malicious proposal that drained $182 million from the protocol treasury, and repaid the flash loan — all in a single Ethereum transaction.

**Root cause:** Beanstalk had NO timelock between proposal approval and execution. The entire governance process (propose + vote + execute) completed instantly.

**How to prevent:**
1. Always use a timelock (24-48 hours minimum)
2. Snapshot voting power at proposal creation (ERC20Votes does this)
3. High proposal threshold to prevent spam
4. Multi-signature guardian with cancellation rights

**Our implementation:** Our DAO uses a 2-day timelock and ERC20Votes snapshots, making this attack impossible.

---

#### 3.2 Build Finance DAO Hostile Takeover (February 2022)

**What happened:**
An attacker accumulated enough governance tokens to pass a proposal that gave them full control of the protocol's treasury. Unlike Beanstalk, this was not a flash loan — the attacker bought tokens over time. The proposal passed and was executed through the normal timelock process.

**Root cause:**
- Low voter turnout: community was not actively monitoring governance
- Centralized token distribution: attacker could accumulate majority
- No guardian with veto power

**How to prevent:**
1. Active community monitoring of all proposals
2. Guardian multisig with cancellation rights during timelock
3. Quorum requirements that require broad participation
4. Token distribution that prevents single-entity majority

**Our implementation:** Our DAO has a 4% quorum requirement and 2-day timelock. A guardian multisig can be added for additional security.

---

### 4. Legal Considerations

#### 4.1 Wyoming DAO LLC (USA)

Wyoming became the first U.S. state to legally recognize DAOs as limited liability companies (LLCs) in July 2021. Key features:
- DAOs can register as legal entities
- Limited liability for token holders
- Smart contracts can govern the organization
- Requires registered agent in Wyoming

**Limitations:** Only available in Wyoming. Federal recognition remains unclear.

---

#### 4.2 EU MiCA Framework

The Markets in Crypto-Assets (MiCA) regulation, effective 2024-2025, provides a comprehensive regulatory framework for crypto assets in the European Union:
- Defines crypto-asset service providers
- Requires authorization for significant stablecoins
- Does NOT directly regulate DAOs but affects token issuance
- DAO tokens may be classified as utility tokens or financial instruments

**Implications for DAOs:**
- Token airdrops may require prospectus compliance
- DAO treasuries holding stablecoins may face additional scrutiny
- Cross-border governance presents jurisdictional challenges

---

#### 4.3 Other Jurisdictions

| Jurisdiction | Approach |
|-------------|----------|
| Switzerland | Zug "Crypto Valley" — DAOs can register as associations |
| Marshall Islands | DAO-specific legislation (2022) |
| Singapore | Case-by-case; tokens may be securities under SFA |
| United Kingdom | Law Commission recommended DAO legal recognition (2024) |

---

### 5. Future of Governance

#### 5.1 Optimistic Governance

Instead of voting on every proposal, optimistic governance assumes proposals are valid unless challenged. Proposals auto-execute after a time window if no one objects.

**Benefits:**
- Faster decision-making
- Less voter fatigue
- Works well for routine operations

**Risks:**
- Requires active monitoring
- Malicious proposals may slip through if no one watches

**Examples:** Optimism's Token House

---

#### 5.2 Time-Weighted Voting

Voting power increases with how long tokens have been held. This rewards long-term holders and reduces short-term speculation voting.

**Implementation:** Can be added via custom checkpoint logic in ERC20Votes.

---

#### 5.3 Liquid Democracy

Hybrid of direct democracy and delegation. Users can vote directly on issues they care about, and delegate to experts for everything else. Delegation can be topic-specific.

**Benefits:**
- Best of both worlds
- Expert voting on complex issues
- Participation on personally relevant topics

**Challenges:**
- Complex UX
- Requires delegate discovery infrastructure

---

#### 5.4 Zero-Knowledge Voting

Uses ZK-proofs to enable private voting while maintaining on-chain verifiability. Voters prove they voted correctly without revealing their choice.

**Benefits:**
- Privacy-preserving
- Prevents vote buying (can't prove how you voted)
- Reduces social pressure

**Status:** Experimental. Few production implementations exist.

---

### 6. Conclusion

DAOs represent a fundamental shift in organizational governance — from hierarchical management to collective decision-making enforced by code. Our implementation demonstrates the current state-of-the-art: token-weighted voting with delegation, snapshot mechanism, timelock delay, and quorum requirements.

The key lessons from real-world DAOs:
1. **Timelock is non-negotiable** — Beanstalk proved this at the cost of $182M
2. **Quorum prevents capture** — Without it, low turnout enables hostile takeovers
3. **Delegation enables participation** — Not everyone can vote on everything
4. **Progressive decentralization works** — Start centralized, move toward full DAO governance

The future of governance will likely combine multiple models — quadratic voting for community decisions, conviction voting for funding, and optimistic governance for operations — all enforced by smart contracts.