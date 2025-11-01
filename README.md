# Agri-Supply-Chain-Traceability

End-to-end provenance system for agricultural crops with quality scoring and automated recall capabilities on the Stacks blockchain.

## Overview

The Agri-Supply-Chain-Traceability system provides a comprehensive blockchain-based solution for tracking agricultural products from farm to consumer. By leveraging smart contracts on the Stacks blockchain, this system ensures transparency, accountability, and rapid response capabilities in the agricultural supply chain.

## Core Features

### 🌾 Batch NFT Traceability
- **Tokenized Crop Batches**: Each crop batch is represented as a unique NFT with immutable lineage tracking
- **Transformation History**: Complete record of processing, packaging, and distribution stages
- **Ownership Tracking**: Clear chain of custody from producer to distributor to retailer
- **Metadata Storage**: Detailed information about origin, processing dates, and handling conditions

### 📊 Quality Score Management
- **Oracle-Fed Metrics**: Real-time quality data from trusted oracles including:
  - Moisture content levels
  - Aflatoxin contamination detection
  - Temperature monitoring throughout transport
  - Storage condition compliance
- **Automated Quality Assessment**: Smart contract logic automatically evaluates quality scores
- **Threshold Alerts**: Immediate flagging when quality metrics fall below acceptable standards
- **Historical Quality Data**: Complete quality tracking for trend analysis and compliance

### 🚨 Automated Recall Logic
- **Instant Contamination Response**: Automated recall triggering upon detection of contamination events
- **Supplier Accountability**: Built-in clawback mechanisms for non-compliant suppliers
- **Traceability Mapping**: Rapid identification of all affected batches through lineage tracking
- **Financial Settlements**: Automated penalty application and compensation distribution
- **Compliance Reporting**: Audit trail for regulatory requirements

## System Architecture

The system consists of three interconnected smart contracts:

1. **batch-nft.clar** - NFT implementation for crop batch tokenization and lineage management
2. **quality-score.clar** - Oracle integration and quality metric evaluation system
3. **recall-logic.clar** - Automated recall procedures and supplier penalty mechanisms

## Benefits

- **Transparency**: Complete visibility into the journey of agricultural products
- **Food Safety**: Rapid identification and removal of contaminated products
- **Consumer Trust**: Verifiable proof of quality and handling standards
- **Efficiency**: Automated processes reduce manual oversight and response times
- **Accountability**: Clear responsibility tracking for all supply chain participants
- **Compliance**: Built-in audit trails for regulatory requirements

## Use Cases

- Large-scale agricultural cooperatives managing multiple crop varieties
- Food processing companies requiring ingredient traceability
- Retail chains ensuring product quality and safety
- Export operations meeting international food safety standards
- Regulatory bodies monitoring agricultural product compliance

## Technology Stack

- **Blockchain**: Stacks blockchain for smart contract execution
- **Smart Contract Language**: Clarity for secure, decidable contract logic
- **Development Framework**: Clarinet for contract development and testing

## Getting Started

### Prerequisites
- Clarinet installed
- Node.js and npm
- Git

### Installation

```bash
git clone <repository-url>
cd Agri-Supply-Chain-Traceability
npm install
```

### Development

```bash
# Check contract syntax
clarinet check

# Run tests
clarinet test

# Launch console for interactive testing
clarinet console
```

## Contract Interactions

Each contract exposes public functions for:
- Minting and transferring batch NFTs
- Recording quality measurements
- Triggering and managing recalls
- Querying batch history and quality data

## Security Considerations

- All contracts follow Clarity best practices for safety and predictability
- No cross-contract calls to minimize attack surface
- Oracle data validation to prevent manipulation
- Access control for sensitive operations

## License

This project is open source and available under the MIT License.

## Contact

For questions, contributions, or support, please open an issue in the repository.

---

**Built with Clarity on Stacks blockchain - Ensuring agricultural transparency and food safety through blockchain technology.**
