## Overview

This PR introduces the badge-auction smart contract, providing a specialized auction system for health badge issuance rights with healthcare provider verification and privacy-preserving design.

## Changes

### New Contract: badge-auction

A healthcare-focused auction platform with comprehensive features:

**Healthcare Provider Management**
- Provider registration with categorization
- Two-step verification process (registration + admin approval)
- Provider category tracking (fitness, medical, wellness, etc.)
- Total auction count per provider
- Active/inactive status control

**Badge Auction System**
- Badge category-based auctions
- Badge tier specification (bronze, silver, gold, etc.)
- Minimum bid requirements
- Configurable auction duration (minimum 100 blocks)
- Metadata hash for off-chain data anchoring
- Privacy-preserving design with minimal PII

**Bidding Engine**
- Permissionless bid submission
- Automatic highest bid tracking
- Minimum bid increment (current highest + 1)
- Real-time validation
- Support for 150 bids per auction
- Track up to 75 bids per bidder

**Settlement & Rights Management**
- Automated auction settlement
- Badge issuance rights allocation
- Time-limited rights (10080 blocks / ~1 week default)
- Platform fee collection (default 2%)
- Winner determination and recording
- Rights expiration tracking

**Auction Lifecycle**
- Active: accepting bids
- Settled: winner determined, rights allocated
- No-bids: ended without bids
- Cancelled: cancelled before any bids

**Privacy Features**
- Off-chain metadata storage
- On-chain hashes only
- HIPAA-friendly architecture
- Minimal patient information exposure
- Healthcare compliance support

**Platform Governance**
- Administrator role management
- Platform pause mechanism
- Configurable platform fee (max 5%)
- Fee collection tracking
- Provider verification system

**Query Interface**
- Retrieve auction details
- Get bid information
- Check provider verification status
- View highest bids
- List all bids per auction
- Query badge issuance rights
- Platform statistics dashboard

**Access Control**
- Only verified providers can create auctions
- Only auction creators can cancel (before bids)
- Administrators manage verifications
- Contract owner has full control

## Technical Details

**Lines of Code:** 439
**Language:** Clarity
**Framework:** Clarinet

**Key Features:**
- No external dependencies
- Clean, maintainable structure
- Comprehensive error handling (11 error codes)
- Healthcare-focused design
- Privacy-preserving architecture
- Automated rights management

**Data Structures:**
- Healthcare providers map with verification status
- Badge auctions map with full lifecycle
- Auction bids map with timestamps
- Highest bid tracking per auction
- Auction bids list (max 150 per auction)
- Bidder bids list (max 75 per bidder)
- Badge rights map with expiration
- Administrator registry

**Constants:**
- Minimum auction duration: 100 blocks
- Default platform fee: 2% (200 basis points)
- Maximum fee rate: 5% (500 basis points)
- Default rights duration: 10080 blocks (~1 week)

## Testing

Contract passes `clarinet check` with standard warnings for unchecked user inputs.

## Security

- Provider verification required before auction creation
- Bids must meet minimum requirements
- Auction parameters immutable once created
- Settlement only after auction ends
- Cancellation only before any bids
- Platform fee capped at 5%
- Rights expiration enforced
- All operations tracked on-chain

## Healthcare Compliance

- Designed with HIPAA considerations
- Minimal PII on-chain
- Off-chain data storage pattern
- Audit trail for compliance
- Verification system for providers
