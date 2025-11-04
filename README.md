# Procrastination-as-Code

Declaratively delays everything with reproducible flakiness.

## Overview

Procrastination-as-Code is a blockchain-based smart contract system that gamifies and systematizes procrastination patterns. By leveraging Clarity smart contracts on the Stacks blockchain, this project transforms task avoidance into a reproducible, verifiable process.

## Description

This project implements a declarative approach to delaying tasks with predictable unpredictability. It consists of three interconnected smart contracts that work together to manage intentions, deadlines, and motivation in a distributed system.

## Architecture

The system consists of three core smart contracts:

### 1. Intent-to-Action Transpiler
Compiles goals into TODOs with merge conflicts. This contract takes high-level intentions and breaks them down into actionable items, introducing controlled complexity to simulate real-world task management challenges.

**Key Features:**
- Intent registration and tracking
- Automated TODO generation
- Conflict simulation and resolution
- Priority management

### 2. Deadline Migrator
Rolls due dates forward on successful CI. This contract manages deadline extensions based on completion criteria, creating a flexible timeline system that adapts to progress.

**Key Features:**
- Dynamic deadline management
- CI-triggered extensions
- Historical tracking
- Automatic rollover logic

### 3. Motivation Feature Flag
Gates momentum behind a 1% rollout. This contract implements a probabilistic motivation system that randomly enables or disables productivity features.

**Key Features:**
- Feature flag management
- Random motivation activation
- User-based rollout control
- Momentum tracking

## Smart Contract Details

All contracts are written in Clarity, the smart contract language for the Stacks blockchain. The implementation focuses on:
- Simple, clean code structure
- No cross-contract calls
- No trait usage
- Pure Clarity data types and functions
- Comprehensive error handling

## Technology Stack

- **Language:** Clarity
- **Framework:** Clarinet
- **Blockchain:** Stacks
- **Testing:** Vitest

## Getting Started

### Prerequisites

- Clarinet installed
- Node.js and npm
- Git

### Installation

```bash
git clone <repository-url>
cd Procrastination-as-Code
npm install
```

### Development

Check contract syntax:
```bash
clarinet check
```

Run tests:
```bash
npm test
```

### Contract Deployment

Contracts can be deployed to devnet, testnet, or mainnet using Clarinet:

```bash
clarinet integrate
```

## Project Structure

```
Procrastination-as-Code/
├── contracts/
│   ├── intent-to-action-transpiler.clar
│   ├── deadline-migrator.clar
│   └── motivation-feature-flag.clar
├── tests/
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
├── package.json
└── README.md
```

## Use Cases

- **Task Management:** Convert vague intentions into structured task lists
- **Deadline Flexibility:** Automatically extend deadlines based on progress
- **Motivation Gamification:** Randomly enable productivity boosts
- **Procrastination Tracking:** Monitor and analyze avoidance patterns

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## License

MIT License

## Contact

For questions and support, please open an issue in the repository.

---

*"Why do today what you can algorithmically defer until tomorrow?"*
