-- ============================================================================
-- AutoCare India - Car Wash Application
-- Database Schema: Extensions and ENUM Types
-- Version: 1.0.0
-- ============================================================================

-- Enable required extensions
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";      
CREATE EXTENSION IF NOT EXISTS "postgis";       
CREATE EXTENSION IF NOT EXISTS "pg_trgm";        

-- ============================================================================
-- ENUM TYPES --
-- ============================================================================

-- User role types 
CREATE TYPE user_role AS ENUM ('customer', 'partner', 'admin');

-- Account status
CREATE TYPE account_status AS ENUM ('pending', 'active', 'suspended', 'deactivated');

-- Partner KYC status
CREATE TYPE kyc_status AS ENUM ('pending', 'submitted', 'under_review', 'verified', 'rejected');

-- Partner availability status
CREATE TYPE partner_availability AS ENUM ('available', 'busy', 'offline');

-- Car types supported
CREATE TYPE car_type AS ENUM ('hatchback', 'sedan', 'suv');

-- Car parking location
CREATE TYPE car_location AS ENUM ('ground_floor', 'b1', 'b2', 'other');

-- Package category
CREATE TYPE package_category AS ENUM ('basic', 'premium', 'Interior');

-- Wash type within packages
CREATE TYPE wash_type AS ENUM (
    'exterior',
    'interior', 
    'exterior_interior_polish',
    'premium_full'  -- Exterior + Interior + Polish + Vacuum + Tire Shine
);

-- Time slot types
CREATE TYPE time_slot_type AS ENUM ('early_morning', 'hourly');

-- Order scheduling type
CREATE TYPE schedule_type AS ENUM (
    'single',           -- One-time wash
    'date_range',       -- Continuous date range
    'alternate_days',   -- Every other day
    'once_weekly',      -- Once per week
    'twice_weekly'      -- Twice per week
);

-- Order status (main order lifecycle)
CREATE TYPE order_status AS ENUM (
    'pending',          -- Created, awaiting partner assignment
    'assigned',         -- Partner accepted
    'in_progress',      -- Partner reached & started
    'completed',        -- Wash done, photos uploaded
    'cancelled',        -- Cancelled by user/system
    'disputed'          -- Under review
);

-- Individual wash instance status (for recurring orders)
CREATE TYPE wash_instance_status AS ENUM (
    'scheduled',        -- Upcoming
    'open',             -- Available for partner pickup
    'assigned',         -- Partner accepted
    'partner_reached',  -- Partner at location
    'in_progress',      -- Wash started (before photo taken)
    'completed',        -- Wash done (after photo taken)
    'skipped',          -- Skipped due to insufficient balance
    'cancelled'         -- Cancelled
);

-- Wallet transaction types
CREATE TYPE wallet_txn_type AS ENUM (
    'credit_recharge',      -- User adding money
    'debit_order',          -- Deducted for order
    'credit_refund',        -- Refund to user
    'credit_earning',       -- Partner earning credited
    'debit_withdrawal',     -- Partner withdrawal
    'credit_bonus',         -- Promotional credit
    'debit_penalty'         -- Penalty deduction
);

-- Wallet transaction status
CREATE TYPE wallet_txn_status AS ENUM ('pending', 'completed', 'failed', 'reversed');

-- Earning status for partners
CREATE TYPE earning_status AS ENUM (
    'pending',      -- Within 12-hour cooling period
    'available',    -- Ready for withdrawal
    'withdrawn',    -- Already withdrawn
    'held'          -- Held due to dispute
);

-- Withdrawal request status
CREATE TYPE withdrawal_status AS ENUM ('pending', 'processing', 'completed', 'rejected');

-- Photo types for order documentation
CREATE TYPE photo_type AS ENUM ('before_wash', 'after_wash');

-- Agreement types
CREATE TYPE agreement_type AS ENUM ('user_terms', 'partner_terms', 'privacy_policy');

-- Notification types
CREATE TYPE notification_type AS ENUM (
    'order_created',
    'order_assigned',
    'partner_reached',
    'wash_completed',
    'payment_received',
    'withdrawal_processed',
    'low_balance',
    'system_alert'
);

-- Auth provider types
CREATE TYPE auth_provider AS ENUM ('phone', 'google');

-- Service area status
CREATE TYPE service_area_status AS ENUM ('active', 'inactive', 'coming_soon');

