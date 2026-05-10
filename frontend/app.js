// DAO Governance dApp - Frontend Logic

// Contract addresses (Sepolia Testnet)
const TOKEN_ADDRESS = "0x66924d902f914Bf85877018b764409ce91429ae5";
const GOVERNOR_ADDRESS = "0xCA434889Cc774fFEB2cF6620046dEFeA889Cf479";
const BOX_ADDRESS = "0x9402d38e852502534348eFFA71f42b9c9A8e7777";

// ABI snippets
const TOKEN_ABI = [
    "function balanceOf(address) view returns (uint256)",
    "function getVotes(address) view returns (uint256)",
    "function delegates(address) view returns (address)",
    "function delegate(address)",
    "function name() view returns (string)",
    "function symbol() view returns (string)",
    "function decimals() view returns (uint8)"
];

const GOVERNOR_ABI = [
    "function proposalCount() view returns (uint256)",
    "function proposalDeadline(uint256) view returns (uint256)",
    "function proposalSnapshot(uint256) view returns (uint256)",
    "function proposalProposer(uint256) view returns (address)",
    "function state(uint256) view returns (uint8)",
    "function castVote(uint256,uint8) returns (uint256)",
    "function proposalVotes(uint256) view returns (uint256,uint256,uint256)",
    "function votingDelay() view returns (uint256)",
    "function votingPeriod() view returns (uint256)",
    "function quorum(uint256) view returns (uint256)",
    "function name() view returns (string)",
    "function version() view returns (string)",
    "function COUNTING_MODE() view returns (string)",
    "event ProposalCreated(uint256 indexed proposalId, address indexed proposer, address[] targets, uint256[] values, string[] signatures, bytes[] calldatas, uint256 voteStart, uint256 voteEnd, string description)",
    "event VoteCast(address indexed voter, uint256 indexed proposalId, uint8 support, uint256 weight, string reason)",
    "event ProposalExecuted(uint256 indexed proposalId)"
];

let provider;
let signer;
let tokenContract;
let governorContract;
let userAddress;

async function connectWallet() {
    if (!window.ethereum) {
        alert("Please install MetaMask");
        return;
    }

    provider = new ethers.providers.Web3Provider(window.ethereum);
    await provider.send("eth_requestAccounts", []);
    signer = provider.getSigner();
    userAddress = await signer.getAddress();

    const network = await provider.getNetwork();

    tokenContract = new ethers.Contract(TOKEN_ADDRESS, TOKEN_ABI, signer);
    governorContract = new ethers.Contract(GOVERNOR_ADDRESS, GOVERNOR_ABI, signer);

    document.getElementById("walletInfo").style.display = "block";
    document.getElementById("walletAddress").textContent = userAddress;
    document.getElementById("networkName").textContent = network.name + " (Chain ID: " + network.chainId + ")";

    document.getElementById("tokenSection").style.display = "block";
    document.getElementById("proposalsSection").style.display = "block";

    await loadTokenInfo();
    await loadProposals();
}

async function loadTokenInfo() {
    try {
        const balance = await tokenContract.balanceOf(userAddress);
        const decimals = await tokenContract.decimals();
        const votingPower = await tokenContract.getVotes(userAddress);
        const delegate = await tokenContract.delegates(userAddress);

        document.getElementById("tokenBalance").textContent =
            ethers.utils.formatUnits(balance, decimals) + " GOV";
        document.getElementById("votingPower").textContent =
            ethers.utils.formatUnits(votingPower, decimals) + " GOV";
        document.getElementById("currentDelegate").textContent =
            delegate === "0x0000000000000000000000000000000000000000" ? "None" : delegate;
    } catch (err) {
        console.error("loadTokenInfo error:", err);
    }
}

async function delegateVotes() {
    const delegateAddress = document.getElementById("delegateAddress").value;
    if (!ethers.utils.isAddress(delegateAddress)) {
        document.getElementById("delegateResult").textContent = "Invalid address";
        document.getElementById("delegateResult").style.color = "red";
        return;
    }

    try {
        const tx = await tokenContract.delegate(delegateAddress);
        document.getElementById("delegateResult").textContent = "Transaction sent: " + tx.hash;
        document.getElementById("delegateResult").style.color = "blue";
        await tx.wait();
        document.getElementById("delegateResult").textContent = "Delegation successful!";
        document.getElementById("delegateResult").style.color = "green";
        await loadTokenInfo();
    } catch (error) {
        document.getElementById("delegateResult").textContent = "Error: " + error.message;
        document.getElementById("delegateResult").style.color = "red";
    }
}
async function loadProposals() {
    const proposalsList = document.getElementById("proposalsList");
    try {
        const stateNames = ["Pending", "Active", "Canceled", "Defeated", "Succeeded", "Queued", "Expired", "Executed"];
        
        // Known proposal ID from your deployment
        const knownProposalId = "38975931462650109130532317767121444220333787016065445817063617683255641970301";
        
        let html = "";
        let foundAny = false;

        // Try the known proposal ID
        try {
            const state = await governorContract.state(knownProposalId);
            foundAny = true;
            const proposer = await governorContract.proposalProposer(knownProposalId);
            const snapshot = await governorContract.proposalSnapshot(knownProposalId);
            const deadline = await governorContract.proposalDeadline(knownProposalId);

            let votesHtml = "";
            if (Number(state) >= 1) {
                try {
                    const result = await governorContract.proposalVotes(knownProposalId);
                    votesHtml = `
                        <div class="info-row"><span class="label">For:</span><span class="value">${ethers.utils.formatEther(result[1])} GOV</span></div>
                        <div class="info-row"><span class="label">Against:</span><span class="value">${ethers.utils.formatEther(result[0])} GOV</span></div>
                        <div class="info-row"><span class="label">Abstain:</span><span class="value">${ethers.utils.formatEther(result[2])} GOV</span></div>
                    `;
                } catch (e) {}
            }

            let voteButtons = "";
            if (Number(state) === 1) {
                voteButtons = `
                    <button class="vote-btn-for" onclick="castVote('${knownProposalId}', 1)">Vote For</button>
                    <button class="vote-btn-against" onclick="castVote('${knownProposalId}', 0)">Vote Against</button>
                    <button class="vote-btn-abstain" onclick="castVote('${knownProposalId}', 2)">Abstain</button>
                `;
            }

            html += `
                <div class="proposal-card">
                    <h3>Proposal: Set Box value to 42 <span class="state state-${state}">${stateNames[Number(state)]}</span></h3>
                    <div class="info-row"><span class="label">Proposer:</span><span class="value">${proposer}</span></div>
                    <div class="info-row"><span class="label">Snapshot:</span><span class="value">Block ${snapshot.toString()}</span></div>
                    <div class="info-row"><span class="label">Deadline:</span><span class="value">Block ${deadline.toString()}</span></div>
                    ${votesHtml}
                    ${voteButtons}
                    <div id="voteResult${knownProposalId}" style="margin-top:5px;"></div>
                </div>
            `;
        } catch (e) {
            console.log("Known proposal not ready yet:", e.message);
        }

        if (!foundAny) {
            html = "<p>No proposals found. Create one to get started.</p>";
        }
        proposalsList.innerHTML = html;
    } catch (err) {
        console.error("loadProposals error:", err);
        proposalsList.innerHTML = "<p>Error: " + err.message + "</p>";
    }
}


async function castVote(proposalId, support) {
    const supportNames = ["Against", "For", "Abstain"];
    try {
        const tx = await governorContract.castVote(proposalId, support);
        document.getElementById("voteResult" + proposalId).textContent =
            "Voting " + supportNames[support] + "... Tx: " + tx.hash;
        document.getElementById("voteResult" + proposalId).style.color = "blue";
        await tx.wait();
        document.getElementById("voteResult" + proposalId).textContent =
            "Successfully voted " + supportNames[support] + "!";
        document.getElementById("voteResult" + proposalId).style.color = "green";
        await loadProposals();
    } catch (error) {
        document.getElementById("voteResult" + proposalId).textContent = "Error: " + error.message;
        document.getElementById("voteResult" + proposalId).style.color = "red";
    }
}