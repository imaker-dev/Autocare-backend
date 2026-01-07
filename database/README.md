# AutoCare India - Database Schema

Production-ready PostgreSQL database schema for the AutoCare India car wash application.

## Overview

This schema supports a two-sided marketplace:
- **User App**: Customers book car wash services
- **Partner App**: Local washers accept and complete wash orders

## Tech Stack

- **Database**: PostgreSQL 14+
- **Extensions**: PostGIS (geo-fencing), uuid-ossp, pg_trgm
- **Backend**: NodeJS
- **API Security**: gRPC + JWT

## Schema Structure

```
database/
├── migrations/
│   ├── 001_extensions_and_enums.sql    # Extensions and ENUM types
│   ├── 002_core_tables.sql             # Users, Partners, Customers, Cars
│   ├── 003_packages_and_pricing.sql    # Wash packages and pricing
│   ├── 004_orders.sql                  # Orders and wash instances
│   ├── 005_wallet_and_earnings.sql     # Wallets, transactions, earnings
│   ├── 006_auth_and_sessions.sql       # Authentication and sessions
│   ├── 007_agreements_and_notifications.sql  # Terms, notifications
│   ├── 008_audit_and_logs.sql          # Audit trails and logs
│   └── 009_functions_and_triggers.sql  # Database functions
└── README.md
```

## Entity Relationship Diagram

### Core Entities

```
┌─────────────────┐       ┌─────────────────┐
│     users       │       │  service_areas  │
│  (all roles)    │       │   (pincodes)    │
└────────┬────────┘       └─────────────────┘
         │
    ┌────┴────┐
    │         │
    ▼         ▼
┌────────┐  ┌──────────────┐
│customer│  │partner_profile│
│_profile│  │    + KYC      │
└───┬────┘  └──────┬───────┘
    │              │
    ▼              ▼
┌────────────┐  ┌─────────────────┐
│customer_   │  │partner_geo_fences│
│cars        │  │   (PostGIS)      │
└────────────┘  └─────────────────┘
```

### Order Flow

```
┌──────────────┐     ┌───────────────┐     ┌────────────────┐
│    orders    │────▶│ wash_instances│────▶│  wash_photos   │
│ (recurring)  │     │  (individual) │     │ (before/after) │
└──────────────┘     └───────────────┘     └────────────────┘
                            │
                            ▼
                     ┌─────────────────┐
                     │ partner_earnings│
                     │ (12hr cooling)  │
                     └─────────────────┘
```

### Wallet System

```
┌──────────┐     ┌────────────────────┐
│ wallets  │────▶│wallet_transactions │
│(customer │     │ (all movements)    │
│& partner)│     └────────────────────┘
└──────────┘
     │
     ▼ (partner only)
┌─────────────────────┐     ┌────────────────────┐
│  partner_earnings   │────▶│partner_withdrawals │
│ (cooling period)    │     │ (15th/last day)    │
└─────────────────────┘     └────────────────────┘
```

## Key Tables

### Partner App (Priority)

| Table | Description |
|-------|-------------|
| `users` | Unified user table (role: partner) |
| `partner_profiles` | Partner details, KYC, bank info |
| `partner_geo_fences` | PostGIS polygons for work areas |
| `partner_locations` | Real-time location tracking |
| `wash_instances` | Individual wash jobs |
| `wash_photos` | Before/after photos with geo-tags |
| `partner_earnings` | Earnings with 12hr cooling period |
| `partner_withdrawals` | Withdrawal requests (15th/last day) |
| `wallets` | Partner wallet balance |

### User App

| Table | Description |
|-------|-------------|
| `users` | Unified user table (role: customer) |
| `customer_profiles` | Customer details |
| `customer_cars` | Registered vehicles |
| `customer_addresses` | Saved locations with geo-coords |
| `orders` | Wash subscriptions (single/recurring) |
| `wash_packages` | Available packages |
| `package_pricing` | Prices by car type |
| `time_slots` | Booking slots |
| `wallets` | Customer wallet (min ₹100) |

## Business Rules Implemented

### 1. Wallet System
- Customers require minimum ₹100 balance
- Orders auto-stop when wallet depletes
- All amounts stored in **paise** (₹1 = 100 paise)

### 2. Partner Earnings
- 12-hour cooling period after wash completion
- Earnings become `available` after cooling
- Withdrawals only on **15th** or **last day of month**

### 3. Order Lifecycle
```
pending → open → assigned → partner_reached → in_progress → completed
                    │
                    └─→ cancelled / skipped
```

### 4. Geo-Fencing
- Partners define work areas using PostGIS polygons
- Orders matched to partners within fence
- Location verified at photo upload

### 5. Photo Verification
- Before photo required at wash start
- After photo required at wash completion
- GPS coordinates captured with each photo

## ENUM Types

```sql
-- User roles
user_role: 'customer', 'partner', 'admin'

-- Partner KYC
kyc_status: 'pending', 'submitted', 'under_review', 'verified', 'rejected'

-- Car types
car_type: 'hatchback', 'sedan', 'suv'

-- Package categories
package_category: 'basic', 'premium'

-- Schedule types
schedule_type: 'single', 'date_range', 'alternate_days', 'once_weekly', 'twice_weekly'

-- Wash instance status
wash_instance_status: 'scheduled', 'open', 'assigned', 'partner_reached', 
                      'in_progress', 'completed', 'skipped', 'cancelled'

-- Earning status
earning_status: 'pending', 'available', 'withdrawn', 'held'
```

## Key Functions

| Function | Description |
|----------|-------------|
| `generate_order_number()` | Creates order number: AC-YYYYMMDD-XXXXX |
| `is_withdrawal_allowed()` | Checks if today is 15th or last day |
| `calculate_earning_available_at()` | Adds 12 hours to completion time |
| `has_sufficient_balance()` | Checks wallet balance |
| `find_available_partners()` | Finds partners within geo-fence |
| `calculate_wash_price()` | Returns price with GST breakdown |


## Installation

```bash
# Create database
createdb autocare_india

# Enable extensions
psql -d autocare_india -c "CREATE EXTENSION IF NOT EXISTS postgis;"

# Run migrations in order
psql -d autocare_india -f database/migrations/001_extensions_and_enums.sql
psql -d autocare_india -f database/migrations/002_core_tables.sql
psql -d autocare_india -f database/migrations/003_packages_and_pricing.sql
psql -d autocare_india -f database/migrations/004_orders.sql
psql -d autocare_india -f database/migrations/005_wallet_and_earnings.sql
psql -d autocare_india -f database/migrations/006_auth_and_sessions.sql
psql -d autocare_india -f database/migrations/007_agreements_and_notifications.sql
psql -d autocare_india -f database/migrations/008_audit_and_logs.sql
psql -d autocare_india -f database/migrations/009_functions_and_triggers.sql

```


## Security Considerations

1. **Sensitive Data Encryption**: Aadhar numbers, bank details should be encrypted at application layer
2. **Password/Token Hashing**: OTP codes and tokens stored as hashes
3. **Audit Logging**: All critical operations logged with IP, timestamp, user
4. **Row-Level Security**: Implement RLS policies for multi-tenant queries

## Performance Indexes

- PostGIS GIST indexes on all geometry columns
- Composite indexes on frequently filtered columns
- Partial indexes for active/open status queries
- GIN indexes for array columns (pincodes)

## Notes

- All timestamps are `TIMESTAMPTZ` (timezone-aware)
- All monetary values in **paise** (INTEGER) for precision
- Soft delete pattern used where applicable (`is_active`)
- `updated_at` auto-updated via triggers

---

**Version**: 1.0.0  

