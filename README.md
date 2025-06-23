# 🎓 Scholarship Escrow Smart Contract

A Clarity smart contract that automatically manages scholarship fund distribution over time, ensuring students remain enrolled to continue receiving payments.

## 📋 Overview

This smart contract creates an escrow system for educational scholarships where:
- 💰 Sponsors deposit funds for students
- ⏰ Funds are released gradually over time
- ✅ Students must maintain enrollment verification
- 🔒 Sponsors can revoke scholarships if enrollment lapses

## 🚀 Features

- **Automated Fund Release**: Funds unlock proportionally over the scholarship duration
- **Enrollment Verification**: Regular checks ensure student remains enrolled
- **Multi-party Verification**: Contract owner and authorized verifiers can confirm enrollment
- **Emergency Controls**: Sponsors can withdraw funds if enrollment verification fails
- **Progress Tracking**: Real-time scholarship progress and fund availability

## 📖 Usage Instructions

### For Sponsors

#### Create a Scholarship
```clarity
(contract-call? .scholarship-escrow create-scholarship 
  'ST1STUDENT123... ;; student principal
  u52560 ;; duration in blocks (~1 year)
  u1440  ;; verification interval (~1 week)
)
```

#### Revoke a Scholarship
```clarity
(contract-call? .scholarship-escrow revoke-scholarship 'ST1STUDENT123...)
```

#### Emergency Withdrawal
```clarity
(contract-call? .scholarship-escrow emergency-withdraw 'ST1STUDENT123...)
```

### For Verifiers

#### Verify Student Enrollment
```clarity
(contract-call? .scholarship-escrow verify-enrollment 'ST1STUDENT123...)
```

### For Students

#### Release Available Funds
```clarity
(contract-call? .scholarship-escrow release-funds 'ST1STUDENT123...)
```

### For Contract Owner

#### Add Authorized Verifier
```clarity
(contract-call? .scholarship-escrow add-verifier 'ST1VERIFIER123...)
```

#### Remove Verifier
```clarity
(contract-call? .scholarship-escrow remove-verifier 'ST1VERIFIER123...)
```

## 🔍 Read-Only Functions

### Check Scholarship Details
```clarity
(contract-call? .scholarship-escrow get-scholarship 'ST1STUDENT123...)
```

### Check Available Funds
```clarity
(contract-call? .scholarship-escrow get-releasable-amount 'ST1STUDENT123...)
```

### Check Verification Status
```clarity
(contract-call? .scholarship-escrow is-enrollment-verification-needed 'ST1STUDENT123...)
```

### Track Progress
```clarity
(contract-call? .scholarship-escrow get-scholarship-progress 'ST1STUDENT123...)
```

## ⚙️ Contract Parameters

- **Duration Blocks**: Total scholarship period in Stacks blocks
- **Verification Interval**: How often enrollment must be verified
- **Grace Period**: 2x verification interval before funds become unavailable
- **Emergency Period**: 4x verification interval before emergency withdrawal allowed

## 🛡️ Security Features

- ✅ Only sponsors can revoke their scholarships
- ✅ Multiple verification sources (owner, authorized verifiers, sponsors)
- ✅ Automatic fund locking if enrollment verification lapses
- ✅ Emergency withdrawal protection with time delays
- ✅ Balance tracking and validation

## 📊 Error Codes

| Code | Description |
|------|-------------|
| u100 | Unauthorized access |
| u101 | Invalid amount |
| u102 | Scholarship not found |
| u103 | Scholarship already exists |
| u104 | Student not enrolled |
| u105 | Funds not available |
| u106 | Invalid duration |
| u107 | Scholarship expired |

## 🚀 Deployment

1. Deploy the contract using Clarinet
2. Set up authorized verifiers (educational institutions)
3. Sponsors can begin creating scholarships
4. Students receive funds automatically as they maintain enrollment

## 💡 Example Workflow

1. 🏫 Sponsor creates scholarship for student with 1-year duration
2. 📝 Educational institution verifies initial enrollment
3. 💰 Student can claim proportional funds based on time elapsed
4. 🔄 Institution re-verifies enrollment weekly
5. 📈 Funds continue releasing automatically
6. ⚠️ If verification lapses, funds freeze until re-verification
7. 🎯 Process continues until scholarship completion or revocation

---

*Built with ❤️ using Clarity and Stacks blockchain*
```

**Git Commit Message:**
```
feat: implement scholarship escrow contract with automated fund release and enrollment verification
```

**GitHub Pull Request Title:**
```
🎓 Add Scholarship Escrow Smart Contract with Automated Fund Distribution
```

**GitHub Pull Request Description:**
```
## 📝 Summary
Added a comprehensive scholarship escrow smart contract that automatically manages educational fund distribution over time with enrollment verification requirements.

## ✨ Features Added
- **Automated Fund Release**: Proportional fund distribution based on elapsed time
- **Enrollment Verification System**: Multi-party verification with authorized verifiers
- **Sponsor Controls**: Ability to create, revoke, and emergency withdraw scholarships
- **Student Interface**: Simple fund claiming mechanism
- **Progress Tracking**: Real-time scholarship status and fund availability
- **Security Measures**: Time-based locks, authorization checks, and emergency controls

## 🔧 Technical Details
- 150+ lines of Clarity code with comprehensive error handling
- 8 public functions for core operations
- 6 read-only functions for status checking
- Complete data structures for scholarship management
- Balance tracking and validation systems

## 📚 Documentation
- Comprehensive README with usage examples
- Clear function documentation and parameter explanations
- Error code reference table
- Example workflow and deployment instructions

## 🧪 Ready for Testing
- All functions implemente
