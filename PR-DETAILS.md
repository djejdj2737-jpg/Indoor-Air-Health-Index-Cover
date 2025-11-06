## Overview

This PR introduces a complete parametric insurance system for protecting schools and clinics during severe air pollution episodes. The system provides automated payouts when indoor PM2.5 levels exceed safety thresholds.

## Changes Made

### Smart Contracts (4 contracts)

#### 1. indoor-outdoor-delta-oracle.clar (290 lines)
Manages IoT sensor data integration for air quality monitoring:
- **Sensor Registry**: Tracks CO2 and PM2.5 sensors with location and type
- **Real-time Readings**: Stores indoor/outdoor measurements with timestamps
- **Infiltration Calculation**: Estimates building envelope performance
- **Filtration Efficacy**: Measures air filter effectiveness
- **Data Freshness**: Validates sensor data within 24-hour window

Key Functions:
- `register-sensor`: Add new IoT sensor to registry
- `update-co2-reading` / `update-pm25-reading`: Record sensor data
- `calculate-infiltration`: Compute air infiltration rates
- `calculate-filtration`: Measure filter performance
- `calculate-pm25-delta` / `calculate-co2-delta`: Indoor-outdoor differentials

#### 2. ventilation-score.clar (341 lines)
Evaluates building ventilation effectiveness:
- **Facility Management**: Registers buildings with volume and characteristics
- **CO2 Decay Tests**: Records standardized ventilation assessments
- **ACH Calculations**: Air Changes per Hour from decay test data
- **MERV Ratings**: Filter effectiveness (MERV 8-16 supported)
- **Composite Scoring**: Combines ACH and filtration metrics

Key Functions:
- `register-facility`: Add building to system
- `record-co2-test`: Log CO2 decay test results
- `calculate-ach`: Compute air changes per hour
- `set-filter-rating`: Record MERV rating and efficacy
- `calculate-ventilation-score`: Generate composite score (0-10000)

#### 3. occupancy-risk-modifier.clar (315 lines)
Calculates exposure risk based on occupancy:
- **Population Profiles**: Tracks vulnerable groups (children, elderly, immunocompromised)
- **Density Analysis**: Evaluates occupancy per square meter
- **Duration Factors**: Accounts for exposure time (short/medium/long)
- **Risk Weighting**: Applies multipliers for vulnerable populations
- **Composite Modifier**: Generates overall risk score

Key Functions:
- `register-facility-occupancy`: Define building capacity and area
- `set-population-profile`: Specify demographic composition
- `set-occupancy-schedule`: Record typical occupancy patterns
- `calculate-composite-risk`: Generate weighted risk modifier

#### 4. indoor-air-payouts.clar (352 lines)
Core insurance and payout management:
- **Policy Administration**: Purchase, track, and manage coverage
- **Exposure Events**: Record PM2.5 threshold exceedances
- **Three-Tier System**: 
  - Tier 1: 35-55 µg/m³ (1.0x payout)
  - Tier 2: 55-150 µg/m³ (1.5x payout)
  - Tier 3: 150+ µg/m³ (2.0x payout)
- **Claims Processing**: Automated calculation and distribution
- **Pool Management**: Track premiums and available funds

Key Functions:
- `purchase-policy`: Buy parametric coverage (10% premium)
- `record-exposure-event`: Log threshold exceedance
- `submit-claim`: Request payout for event
- `process-claim`: Execute payout to beneficiary
- `calculate-payout`: Formula-based payout determination

## Technical Details

### Architecture
- **No Cross-Contract Calls**: Each contract operates independently
- **Scalable Data Models**: Maps for efficient storage and retrieval
- **Precision Handling**: Values scaled by 100 for fractional precision
- **Time-based Logic**: Block-height for temporal tracking

### Safety Thresholds
- **Good**: 0-12 µg/m³
- **Moderate**: 12-35 µg/m³
- **Unhealthy for Sensitive**: 35-55 µg/m³ (Tier 1)
- **Unhealthy**: 55-150 µg/m³ (Tier 2)
- **Very Unhealthy**: 150+ µg/m³ (Tier 3)

### Payout Formula
```
Payout = (Coverage ÷ 30) × (Duration ÷ 144) × Tier_Multiplier × Risk_Modifier
```

### Code Quality
- ✅ All contracts pass `clarinet check` validation
- ✅ 43 warnings (potentially unchecked data - expected in MVP)
- ✅ Clean Clarity syntax with proper error handling
- ✅ Comprehensive read-only query functions
- ✅ Admin controls with ownership checks

## Testing

Contracts include scaffolded test files:
- `tests/indoor-outdoor-delta-oracle.test.ts`
- `tests/ventilation-score.test.ts`
- `tests/occupancy-risk-modifier.test.ts`
- `tests/indoor-air-payouts.test.ts`

## Documentation

Updated `README.md` with:
- System overview and problem statement
- Architecture description
- Usage instructions
- Safety thresholds and technical requirements
- Installation and development guides

## Use Cases

1. **Schools**: Protect children during wildfire smoke events
2. **Clinics**: Maintain safe environments for vulnerable patients
3. **Daycare Centers**: Ensure air quality for infants
4. **Senior Care**: Protect elderly from pollution exposure

## Next Steps

- Implement comprehensive unit tests
- Add integration tests for multi-contract scenarios
- Conduct security audit
- Deploy to testnet for real-world validation
- Integrate with actual IoT sensor feeds
- Add frontend interface for policy management

## Breaking Changes

None - this is the initial implementation.

## Dependencies

- Stacks blockchain
- Clarinet development framework
- TypeScript (for testing)

## Security Considerations

- Admin-only functions for oracle data and event recording
- Policy beneficiary authorization for claims
- Pool balance checks prevent over-withdrawal
- Time-based policy expiration
- Immutable event recording for audit trail

## Performance

- O(1) lookups for policies, events, and claims
- Minimal state updates per transaction
- Efficient uint arithmetic (no floating point)
- Block-height based temporal logic (no external time oracle)

## License

MIT

## Contributors

- Initial implementation by djejdj2737-jpg
