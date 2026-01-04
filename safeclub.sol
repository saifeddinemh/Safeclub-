// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/security/ReentrancyGuard.sol";

contract SafeClub is Ownable, ReentrancyGuard {
    
    struct Proposal {
        uint256 id;
        address payable recipient;
        uint256 amount;
        string description;
        uint256 deadline;
        uint256 yesVotes;
        uint256 noVotes;
        bool executed;
        address creator;
    }
    
    mapping(address => bool) public members;
    address[] public memberList;
    Proposal[] public proposals;
    mapping(uint256 => mapping(address => bool)) public hasVoted;
    uint256 public minVotesRequired = 1;
    
    event MemberAdded(address indexed member);
    event MemberRemoved(address indexed member);
    event ProposalCreated(uint256 indexed proposalId, address indexed creator, address recipient, uint256 amount, string description, uint256 deadline);
    event Voted(uint256 indexed proposalId, address indexed voter, bool vote);
    event ProposalExecuted(uint256 indexed proposalId, address indexed recipient, uint256 amount);
    event FundsDeposited(address indexed from, uint256 amount);
    event MinVotesUpdated(uint256 newMinVotes);
    
    modifier onlyMember() {
        require(members[msg.sender], "Not a member");
        _;
    }
    
    constructor() Ownable(msg.sender) {
        members[msg.sender] = true;
        memberList.push(msg.sender);
        emit MemberAdded(msg.sender);
    }
    
    // Gestion des membres
    function addMember(address _member) external onlyOwner {
        require(_member != address(0), "Invalid address");
        require(!members[_member], "Already a member");
        
        members[_member] = true;
        memberList.push(_member);
        emit MemberAdded(_member);
    }
    
    function removeMember(address _member) external onlyOwner {
        require(_member != address(0), "Invalid address");
        require(members[_member], "Not a member");
        require(_member != owner(), "Cannot remove owner");
        
        members[_member] = false;
        
        for (uint256 i = 0; i < memberList.length; i++) {
            if (memberList[i] == _member) {
                memberList[i] = memberList[memberList.length - 1];
                memberList.pop();
                break;
            }
        }
        
        emit MemberRemoved(_member);
    }
    
    function getAllMembers() external view returns (address[] memory) {
        return memberList;
    }
    
    function getMemberCount() external view returns (uint256) {
        return memberList.length;
    }
    
    // Trésorerie
    receive() external payable {
        emit FundsDeposited(msg.sender, msg.value);
    }
    
    function deposit() external payable {
        require(msg.value > 0, "Deposit amount must be > 0");
        emit FundsDeposited(msg.sender, msg.value);
    }
    
    function getBalance() external view returns (uint256) {
        return address(this).balance;
    }
    
    // Propositions
    function createProposal(
        address payable _recipient,
        uint256 _amount,
        string memory _description,
        uint256 _durationInMinutes
    ) external onlyMember nonReentrant {
        require(_recipient != address(0), "Invalid recipient");
        require(_amount > 0, "Amount must be > 0");
        require(address(this).balance >= _amount, "Insufficient funds");
        require(_durationInMinutes > 0, "Duration must be > 0");
        
        uint256 deadline = block.timestamp + (_durationInMinutes * 1 minutes);
        
        Proposal memory newProposal = Proposal({
            id: proposals.length,
            recipient: _recipient,
            amount: _amount,
            description: _description,
            deadline: deadline,
            yesVotes: 0,
            noVotes: 0,
            executed: false,
            creator: msg.sender
        });
        
        proposals.push(newProposal);
        
        emit ProposalCreated(newProposal.id, msg.sender, _recipient, _amount, _description, deadline);
    }
    
    // Votes
    function vote(uint256 _proposalId, bool _support) external onlyMember nonReentrant {
        require(_proposalId < proposals.length, "Proposal does not exist");
        
        Proposal storage proposal = proposals[_proposalId];
        
        require(block.timestamp <= proposal.deadline, "Voting ended");
        require(!hasVoted[_proposalId][msg.sender], "Already voted");
        require(!proposal.executed, "Proposal already executed");
        
        hasVoted[_proposalId][msg.sender] = true;
        
        if (_support) {
            proposal.yesVotes++;
        } else {
            proposal.noVotes++;
        }
        
        emit Voted(_proposalId, msg.sender, _support);
    }
    
    function hasMemberVoted(uint256 _proposalId, address _member) external view returns (bool) {
        require(_proposalId < proposals.length, "Invalid proposal ID");
        return hasVoted[_proposalId][_member];
    }
    
    // Exécution
    function executeProposal(uint256 _proposalId) external onlyMember nonReentrant {
        require(_proposalId < proposals.length, "Proposal does not exist");
        
        Proposal storage proposal = proposals[_proposalId];
        
        require(block.timestamp > proposal.deadline, "Voting not finished");
        require(!proposal.executed, "Already executed");
        require(proposal.yesVotes >= minVotesRequired, "Not enough votes");
        require(proposal.yesVotes > proposal.noVotes, "Proposal rejected");
        require(address(this).balance >= proposal.amount, "Insufficient balance");
        
        proposal.executed = true;
        
        (bool success, ) = proposal.recipient.call{value: proposal.amount}("");
        require(success, "ETH transfer failed");
        
        emit ProposalExecuted(_proposalId, proposal.recipient, proposal.amount);
    }
    
    // Fonctions de vue
    function getProposalCount() external view returns (uint256) {
        return proposals.length;
    }
    
    function getProposalDetails(uint256 _proposalId) external view returns (
        uint256 id,
        address recipient,
        uint256 amount,
        string memory description,
        uint256 deadline,
        uint256 yesVotes,
        uint256 noVotes,
        bool executed,
        address creator,
        bool votingEnded,
        bool canBeExecuted
    ) {
        require(_proposalId < proposals.length, "Invalid proposal ID");
        Proposal memory p = proposals[_proposalId];
        
        bool votingEndedLocal = block.timestamp > p.deadline;
        bool canBeExecutedLocal = votingEndedLocal && 
                                 !p.executed && 
                                 p.yesVotes >= minVotesRequired && 
                                 p.yesVotes > p.noVotes && 
                                 address(this).balance >= p.amount;
        
        return (
            p.id,
            p.recipient,
            p.amount,
            p.description,
            p.deadline,
            p.yesVotes,
            p.noVotes,
            p.executed,
            p.creator,
            votingEndedLocal,
            canBeExecutedLocal
        );
    }
    
    function getAllProposals() external view returns (Proposal[] memory) {
        return proposals;
    }
    
    function canExecute(uint256 _proposalId) external view returns (bool) {
        if (_proposalId >= proposals.length) return false;
        
        Proposal memory p = proposals[_proposalId];
        
        return (
            block.timestamp > p.deadline &&
            !p.executed &&
            p.yesVotes >= minVotesRequired &&
            p.yesVotes > p.noVotes &&
            address(this).balance >= p.amount
        );
    }
    
    function isVotingActive(uint256 _proposalId) external view returns (bool) {
        if (_proposalId >= proposals.length) return false;
        
        Proposal memory p = proposals[_proposalId];
        return block.timestamp <= p.deadline && !p.executed;
    }
    
    // Administration
    function setMinVotesRequired(uint256 _minVotes) external onlyOwner {
        require(_minVotes > 0, "Minimum votes must be > 0");
        minVotesRequired = _minVotes;
        emit MinVotesUpdated(_minVotes);
    }
    
    // Fonction d'urgence (owner seulement)
    function emergencyWithdraw(uint256 _amount) external onlyOwner nonReentrant {
        require(_amount <= address(this).balance, "Insufficient balance");
        require(_amount > 0, "Amount must be > 0");
        
        (bool success, ) = owner().call{value: _amount}("");
        require(success, "ETH transfer failed");
    }
}