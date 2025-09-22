# Decentralized Live Event Ticketing Smart Contract

A comprehensive Clarity smart contract for managing decentralized event ticketing on the Stacks blockchain. This contract enables secure ticket creation, sales, transfers, and verification with tamper-proof NFT properties.

## Overview

This smart contract provides a complete ticketing ecosystem that includes:
- Event creation and management
- Secure ticket purchasing with STX payments
- Ticket transfers between users
- Event entry verification
- Refund functionality
- Revenue management for organizers and platform fees

## Features

### Core Functionality
- **Event Management**: Create and manage events with comprehensive metadata
- **Ticket Sales**: Purchase tickets with automatic payment processing
- **Ownership Tracking**: NFT-based tickets with clear ownership records
- **Transfer System**: Controlled ticket transfers between users
- **Entry Verification**: Secure ticket verification for event access
- **Refund Processing**: Time-limited refund system with automatic fee deduction

### Security Features
- **Tamper-proof Tickets**: Blockchain-based ticket records prevent forgery
- **Access Control**: Role-based permissions for organizers and administrators
- **Payment Validation**: Comprehensive payment verification and processing
- **Usage Tracking**: Prevents ticket reuse and unauthorized access

## Contract Structure

### Data Maps
- `events`: Stores event metadata and configuration
- `tickets`: Contains ticket ownership and usage information
- `organizer-events`: Maps organizers to their events
- `user-tickets`: Tracks user ticket ownership
- `organizer-revenue`: Revenue tracking for event organizers

### Constants
- **Error Codes**: Standardized error handling with descriptive constants
- **Validation Limits**: Configurable limits for prices, capacity, and timing
- **Platform Settings**: Platform fee configuration and administrative controls

## Public Functions

### Event Management

#### `create-event`
Creates a new event with the following parameters:
- `name`: Event name (1-100 characters)
- `venue`: Venue description (up to 200 characters)
- `event-time`: Event timestamp (must be in future)
- `ticket-price`: Price per ticket in microSTX (minimum 1 STX)
- `total-capacity`: Maximum attendees (1-100,000)
- `allow-transfers`: Whether ticket transfers are permitted
- `metadata-uri`: Optional URI for additional event metadata

#### `toggle-event-active`
Allows event organizers to activate or deactivate ticket sales for their events.

### Ticket Operations

#### `buy-ticket`
Purchase tickets for an event:
- `event-id`: Target event identifier
- `quantity`: Number of tickets to purchase (1-20 per transaction)

Features:
- Automatic payment processing with platform fees
- Bulk ticket creation
- Revenue distribution to organizers
- Capacity validation

#### `transfer-ticket`
Transfer ticket ownership to another user:
- `ticket-id`: Ticket to transfer
- `recipient`: New ticket owner

Validation includes:
- Ownership verification
- Transfer permission checking
- Unused ticket requirement
- Event timing constraints

#### `use-ticket`
Mark a ticket as used for event entry:
- `ticket-id`: Ticket to verify and use

#### `refund-ticket`
Request a refund for an unused ticket:
- `ticket-id`: Ticket to refund

Refund conditions:
- Must be requested 24+ hours before event
- Ticket must be unused
- Platform fee is deducted from refund

### Revenue Management

#### `withdraw-revenue`
Allows event organizers to withdraw their accumulated revenue.

#### `withdraw-platform-revenue`
Platform owner function to withdraw accumulated platform fees.

#### `set-platform-fee`
Administrative function to adjust platform fee percentage (max 10%).

## Read-Only Functions

### Data Retrieval
- `get-event`: Retrieve event details by ID
- `get-ticket`: Get ticket information by ID
- `get-user-tickets`: List all tickets owned by a user
- `get-organizer-events`: List events created by an organizer
- `get-organizer-revenue`: Check organizer's available revenue
- `get-platform-revenue`: View total platform revenue

### Verification
- `verify-ticket-ownership`: Confirm ticket ownership
- `get-event-stats`: Get event statistics including availability

## Configuration

### Platform Settings
- **Platform Fee**: Default 2.5% (250 basis points)
- **Minimum Ticket Price**: 1 STX (1,000,000 microSTX)
- **Maximum Event Capacity**: 100,000 attendees
- **Refund Deadline**: 24 hours before event

### Limits and Constraints
- **Event Name**: 1-100 characters
- **Venue Description**: Up to 200 characters
- **User Ticket Limit**: 100 tickets per user
- **Organizer Event Limit**: 50 events per organizer
- **Bulk Purchase Limit**: 20 tickets per transaction

## Error Handling

The contract uses standardized error codes for consistent error handling:

| Error Code | Description |
|------------|-------------|
| u100 | Unauthorized access |
| u101 | Event not found |
| u102 | Ticket not found |
| u103 | Ticket already used |
| u104 | Event ended |
| u105 | Invalid price |
| u106 | Insufficient payment |
| u107 | Event sold out |
| u108 | Transfer not allowed |
| u109 | Invalid timestamp |
| u110 | Event already exists |
| u111 | Invalid capacity |
| u112 | Refund not available |
| u113 | Ticket not owned |

## Usage Examples

### Creating an Event
```clarity
(contract-call? .ticketing-contract create-event
    "Concert 2025"
    "Madison Square Garden, NY"
    u2000000  ;; Future block height
    u5000000  ;; 5 STX per ticket
    u1000     ;; 1000 capacity
    true      ;; Allow transfers
    (some "https://example.com/concert-metadata"))
```

### Purchasing Tickets
```clarity
(contract-call? .ticketing-contract buy-ticket
    u1  ;; Event ID
    u2) ;; Quantity
```

### Transferring a Ticket
```clarity
(contract-call? .ticketing-contract transfer-ticket
    u123  ;; Ticket ID
    'SP1234567890ABCDEF) ;; Recipient address
```

## Security Considerations

1. **Payment Security**: All payments are processed through the Stacks blockchain with automatic validation
2. **Access Control**: Function-level permissions prevent unauthorized operations
3. **Data Integrity**: Blockchain storage ensures tamper-proof ticket records
4. **Timing Attacks**: Block height validation prevents timestamp manipulation
5. **Reentrancy Protection**: Careful state management prevents reentrancy vulnerabilities

## Deployment

1. Deploy the contract to the Stacks blockchain
2. Configure platform fee percentage if different from default
3. Set up event creation permissions
4. Initialize platform revenue tracking