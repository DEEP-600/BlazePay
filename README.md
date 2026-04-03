# BlazePay

> Cross-border remittance infrastructure for corridors that the 
> global financial system forgot.

---

## The Problem

4.5 million Uzbek migrant workers across Kazakhstan and South Korea 
send over $1.3 billion home every year. They have exactly one real 
option: Zolotaya Korona — a Russia-linked, cash-only operator that 
controls 83.8% of the market, charges hidden FX spreads of 3-5%, 
and requires a physical agent visit every single time.

Wise doesn't support these corridors. Remitly doesn't either. Banks 
charge more. There is no digital alternative.

Meanwhile Click and Payme — Uzbekistan's two dominant mobile wallets 
with 30 million combined users — have zero international payment 
support. The most accessible financial layer in the country is 
completely disconnected from the rest of the world.

So every month, a worker in Seoul or Almaty overpays $10-15 on a 
$300 transfer. Multiplied across millions of transfers. Every month. 
For years.

That's what BlazePay is fixing.

---

## The Solution

BlazePay is a crypto-powered remittance platform built on a custom 
Avalanche L1, connecting migrant workers directly to their families 
at 1.8% — settling instantly into Click and Payme wallets they 
already use.

Not a wrapper around existing rails. Purpose-built infrastructure 
for these specific corridors, with compliance embedded at the 
protocol level.

---

## Why This Architecture

Every decision here was made for a reason. None of it is default.

**Custom Avalanche Subnet over C-Chain**
A regulated fintech product cannot share blockspace with random 
applications. Proof-of-Authority validators means we control who 
validates transactions — critical for regulatory compliance across 
two jurisdictions. Dedicated blockspace means performance guarantees 
for financial transfers.

**Soulbound KYC Tokens over database checks**
Compliance that lives on the blockchain itself. Non-transferable 
ERC-721 identity records with tiered monthly limits ($200 / $2,000 / 
$10,000), sanctions screening, and corridor permissions enforced at 
the protocol level — not an API call that can fail or be bypassed.

**Chainlink Functions over a backend rate feed**
If BlazePay sets the exchange rate, we own the regulatory risk. 
Chainlink's decentralized oracle nodes fetch rates from multiple 
independent APIs, reach consensus, and write to the contract. Nobody 
controls the rate — not even us. Fully auditable. Manipulation-resistant. 
The difference between a demo and something you can put in front of 
a regulator.

**Avalanche Warp Messaging for corridor expansion**
Adding a new corridor — say Kyrgyzstan or Tajikistan — is deploying 
a new Subnet and connecting it via ICM. Not rebuilding the system.

---

## Contracts
contracts/
├── ComplianceToken.sol     # Soulbound KYC — ERC-721, AccessControl,
│                           # Pausable, ReentrancyGuard, tiered limits
├── PriceFeed.sol           # Chainlink Functions oracle — decentralized
│                           # forex rates, circuit breakers, staleness checks
├── BlazePay.sol            # Core transfer logic — USDC escrow,
│                           # compliance verification, fee handling
└── WarpDemo.sol            # ICM cross-subnet messaging

**Stack:** Solidity · Hardhat · TypeScript · OpenZeppelin v5 · 
Chainlink Functions · Avalanche Subnet-EVM

---

## Corridors

| Corridor | Annual Volume | Current Reality |
|----------|--------------|-----------------|
| Kazakhstan → Uzbekistan | $795M | Zolotaya Korona, 3-5% hidden fees |
| South Korea → Uzbekistan | $534M | Wire transfers, agent networks |

**Settlement:** Directly into Click and Payme wallets — 
30M combined users, zero international support today.

---

## Why Now

Three things aligned in the last 90 days that won't stay aligned forever.

Uzbekistan's Presidential Decree of December 2025 created the legal 
framework for crypto payment infrastructure. The AIFC in Kazakhstan 
provides a clear licensing path. Halyk Bank's acquisition of Click 
means an institutional competitor is coming — but they're 12-18 months 
away from shipping anything.

That's the window.

---

## Market

- **$1.3B** combined annual corridor volume
- **4.5M** Uzbek migrant workers across KZ and SK
- **83.8%** market controlled by a single Russia-linked operator
- **30M** Click and Payme users with no international payment option
- **1.8%** BlazePay fee vs 3-5% hidden FX spread today

---

## Status

- [x] Custom Avalanche Subnet deployed (Chain ID: 20260309)
- [x] ComplianceToken.sol — production grade, fully tested
- [x] Chainlink Functions subscription active (ID: 15786)
- [x] PriceFeed.sol — in progress
- [ ] BlazePay.sol — core transfer logic
- [ ] Next.js frontend
- [ ] Sumsub KYC integration
- [ ] Fuji testnet deployment
- [ ] AIFC license filing

---
https://www.linkedin.com/in/deep-parmar-a182bb303/
