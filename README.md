# NGO Impact Proofs 🌍✨

A transparent funding system where oracles verify NGO progress before releasing the next funding tranche.

## 🎯 Overview

This smart contract enables accountable NGO funding through milestone-based verification. Donors can fund campaigns with confidence, knowing that funds are only released when independent oracles verify completed milestones.

## 🚀 Features

- **🏛️ Campaign Creation**: NGOs create funding campaigns with multiple milestones
- **👁️ Oracle Verification**: Trusted oracles verify milestone completion
- **💰 Tranche-based Funding**: Funds released only after verification
- **📊 Reputation System**: Track NGO performance over time
- **⚡ Emergency Controls**: Contract owner can pause campaigns if needed

## 📋 Contract Functions

### For NGOs
- `create-campaign`: Set up a new funding campaign with milestones
- `get-campaign`: View campaign details
- `get-ngo-reputation`: Check reputation score

### For Donors
- `fund-campaign`: Contribute STX to a campaign
- `get-contract-balance`: View total contract balance

### For Oracles
- `verify-milestone`: Verify completed milestones to trigger funding release
- `get-milestone`: View milestone details

### For Contract Owner
- `add-oracle`: Add trusted verification oracles
- `remove-oracle`: Remove oracle access
- `emergency-pause`: Pause a campaign in emergency situations
- `withdraw-excess-funds`: Withdraw excess contract funds

## 🛠️ Usage Instructions

### 1. Deploy the Contract
```bash
clarinet deploy
```

### 2. Add Oracles (Contract Owner)
```clarity
(contract-call? .ngo-impact-proofs add-oracle 'SP1234567890ABCDEF)
```

### 3. Create Campaign (NGO)
```clarity
(contract-call? .ngo-impact-proofs create-campaign 
  "Clean Water Project" 
  u1000000 
  (list "Community Assessment" "Well Drilling" "Water Testing") 
  (list u300000 u500000 u200000))
```

### 4. Fund Campaign (Donors)
```clarity
(contract-call? .ngo-impact-proofs fund-campaign u1 u500000)
```

### 5. Verify Milestones (Oracles)
```clarity
(contract-call? .ngo-impact-proofs verify-milestone u1 u1)
```

## 🔍 Reading Contract State

- **Campaign Info**: `(contract-call? .ngo-impact-proofs get-campaign u1)`
- **Milestone Info**: `(contract-call? .ngo-impact-proofs get-milestone u1 u1)`
- **Oracle Status**: `(contract-call? .ngo-impact-proofs is-oracle 'SP123...)`
- **NGO Reputation**: `(contract-call? .ngo-impact-proofs get-ngo-reputation 'SP123...)`

## 📈 How It Works

1. **🆕 Campaign Creation**: NGOs define their project with milestones and funding amounts
2. **💸 Funding**: Donors contribute STX to campaigns they support  
3. **🔍 Progress Verification**: Independent oracles verify milestone completion
4. **💰 Fund Release**: Upon verification, the corresponding funding tranche is automatically released to the NGO
5. **⭐ Reputation Building**: Successful milestone completions increase NGO reputation scores

## 🛡️ Security Features

- Oracle-based verification system prevents fund misuse
- Emergency pause functionality for critical situations  
- Owner controls for oracle management
- Reputation tracking for accountability
- Automatic fund release only after verification

## 🧪 Testing

```bash
clarinet test
```

## 📄 License

This project is open source and available under the MIT License.

---

**Building trust in charitable giving through blockchain transparency** 🤝💙
