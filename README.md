# Indoor Air Health Index Cover

## Overview

The Indoor Air Health Index Cover is a parametric insurance solution designed to protect schools and clinics during severe outdoor air quality episodes. This system provides financial coverage when indoor air quality deteriorates beyond safe thresholds, helping institutions maintain healthy environments for vulnerable populations.

## Problem Statement

During severe outdoor air pollution episodes (wildfires, industrial emissions, etc.), indoor air quality in schools and clinics can become hazardous. Traditional insurance doesn't cover the costs of:
- Enhanced ventilation systems
- Air filtration equipment
- Temporary facility closures
- Alternative accommodation arrangements
- Health impacts on vulnerable populations (children, elderly, immunocompromised individuals)

## Solution

This smart contract system provides parametric coverage that automatically triggers payouts when indoor PM2.5 (particulate matter) levels exceed safe thresholds for extended periods. The system uses real-time IoT sensor data to monitor indoor air quality and calculate payouts based on exposure duration and severity.

## System Architecture

### Smart Contracts

1. **indoor-outdoor-delta-oracle**
   - Integrates IoT CO2 and PM2.5 sensor data
   - Calculates infiltration rates (outdoor air entering building)
   - Estimates filtration efficacy
   - Provides real-time air quality differentials

2. **ventilation-score**
   - Performs Air Changes per Hour (ACH) calculations from CO2 decay tests
   - Evaluates filter MERV ratings
   - Generates ventilation effectiveness scores
   - Assesses building envelope performance

3. **occupancy-risk-modifier**
   - Applies exposure weighting based on occupancy profiles
   - Identifies vulnerable groups (children, elderly, at-risk populations)
   - Adjusts risk calculations for population density
   - Factors in exposure duration patterns

4. **indoor-air-payouts**
   - Monitors indoor PM2.5 levels against safety thresholds
   - Triggers payouts when thresholds are exceeded
   - Calculates payout amounts based on duration and severity
   - Manages policy terms and beneficiaries

## How It Works

1. **Policy Purchase**: Schools or clinics purchase parametric coverage by staking tokens
2. **Continuous Monitoring**: IoT sensors provide real-time indoor/outdoor air quality data
3. **Risk Assessment**: System evaluates ventilation effectiveness and occupancy risk
4. **Automatic Triggering**: When indoor PM2.5 exceeds safe thresholds (e.g., >35 μg/m³) for specified duration
5. **Payout Calculation**: Amount based on severity × duration × occupancy risk
6. **Automatic Distribution**: Funds released to policy holders without claims process

## Key Features

- **Parametric Coverage**: No claims adjusters or paperwork - payouts trigger automatically
- **IoT Integration**: Real-time sensor data ensures accurate measurements
- **Transparent Logic**: All calculations on-chain and verifiable
- **Rapid Response**: Immediate payouts when conditions are met
- **Risk-Based Pricing**: Fair premiums based on building characteristics and location

## Use Cases

- **Schools**: Protect children during wildfire smoke events
- **Clinics**: Maintain safe environments for immunocompromised patients
- **Daycare Centers**: Ensure air quality for infants and toddlers
- **Senior Care Facilities**: Protect elderly populations from air pollution

## Technical Requirements

- **Blockchain**: Stacks (Clarity smart contracts)
- **IoT Sensors**: CO2 and PM2.5 monitoring devices
- **Data Oracle**: Real-time sensor data feed
- **Minimum Coverage Period**: 24 hours
- **Payout Trigger**: Indoor PM2.5 > 35 μg/m³ for > 4 consecutive hours

## Safety Thresholds

- **Good**: 0-12 μg/m³
- **Moderate**: 12.1-35 μg/m³
- **Unhealthy for Sensitive Groups**: 35.1-55 μg/m³ (Payout Tier 1)
- **Unhealthy**: 55.1-150 μg/m³ (Payout Tier 2)
- **Very Unhealthy**: 150.1+ μg/m³ (Payout Tier 3)

## Installation

```bash
# Clone the repository
git clone https://github.com/djejdj2737-jpg/Indoor-Air-Health-Index-Cover.git

# Navigate to project directory
cd Indoor-Air-Health-Index-Cover

# Install dependencies
npm install

# Run tests
clarinet test

# Check contract syntax
clarinet check
```

## Development

```bash
# Create new contract
clarinet contract new <contract-name>

# Run local devnet
clarinet integrate

# Deploy to testnet
clarinet deploy --testnet
```

## Testing

The project includes comprehensive unit tests for all contracts:

```bash
npm test
```

## Contributing

Contributions are welcome! Please follow these guidelines:
1. Fork the repository
2. Create a feature branch
3. Write tests for new functionality
4. Ensure all tests pass
5. Submit a pull request

## License

MIT License

## Disclaimer

This is experimental software. Use at your own risk. Parametric insurance products should comply with local regulations and undergo proper audits before production deployment.

## Contact

For questions or support, please open an issue on GitHub.

## Acknowledgments

Built on Stacks blockchain using Clarity smart contracts. Special thanks to the Clarinet development team for providing excellent tooling.
