-- ============================================================================
-- AutoCare India - Car Wash Application
-- Database Schema: Wallets, Transactions, and Partner Earnings
-- Version: 1.0.0
-- ============================================================================

-- ============================================================================
-- WALLETS - wallet for both customers and partners
-- ============================================================================
CREATE TABLE wallets (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Owner (user)
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    
    -- Balance in paise
    balance_paise BIGINT NOT NULL DEFAULT 0,
    
    -- Minimum balance required (in paise) - for customers
    minimum_balance_paise INTEGER NOT NULL DEFAULT 10000,  -- ₹100
    
    -- Locked/hold amount (pending transactions)
    hold_amount_paise BIGINT NOT NULL DEFAULT 0,
    
    -- Available balance = balance - hold_amount
    
    -- Lifetime stats
    total_credited_paise BIGINT NOT NULL DEFAULT 0,
    total_debited_paise BIGINT NOT NULL DEFAULT 0,
    
    -- Status
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    
    -- Last transaction timestamp
    last_transaction_at TIMESTAMPTZ,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_wallets_user UNIQUE (user_id),
    CONSTRAINT chk_wallets_balance CHECK (balance_paise >= 0),
    CONSTRAINT chk_wallets_hold CHECK (hold_amount_paise >= 0)
);

CREATE INDEX idx_wallets_user ON wallets(user_id);
CREATE INDEX idx_wallets_balance ON wallets(balance_paise);

COMMENT ON TABLE wallets IS 'Unified wallet for customers and partners. Balance stored in paise. Customers need min ₹100 balance for orders.';

-- ============================================================================
-- WALLET TRANSACTIONS - All wallet movements
-- ============================================================================
CREATE TABLE wallet_transactions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Transaction reference number
    txn_reference VARCHAR(50) NOT NULL,
    
    -- Wallet
    wallet_id UUID NOT NULL REFERENCES wallets(id),
    
    -- Transaction type
    txn_type wallet_txn_type NOT NULL,
    
    -- Amount in paise (always positive, direction determined by type)
    amount_paise BIGINT NOT NULL,
    
    -- Balance after transaction
    balance_after_paise BIGINT NOT NULL,
    
    -- Status
    status wallet_txn_status NOT NULL DEFAULT 'pending',
    
    -- Description
    description TEXT,
    
    -- Related entities
    order_id UUID REFERENCES orders(id),
    wash_instance_id UUID REFERENCES wash_instances(id),
    
    -- For recharges - payment gateway details
    payment_gateway VARCHAR(50),      -- razorpay, paytm, etc.
    payment_gateway_txn_id VARCHAR(100),
    payment_gateway_order_id VARCHAR(100),
    payment_method VARCHAR(50),       -- upi, card, netbanking
    
    -- For refunds - original transaction
    original_txn_id UUID REFERENCES wallet_transactions(id),
    
    -- Metadata
    metadata JSONB DEFAULT '{}',
    
    -- IP and device info for audit
    ip_address INET,
    user_agent TEXT,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMPTZ,
    
    CONSTRAINT uq_wallet_txn_reference UNIQUE (txn_reference),
    CONSTRAINT chk_wallet_txn_amount CHECK (amount_paise > 0)
);

CREATE INDEX idx_wallet_txn_wallet ON wallet_transactions(wallet_id);
CREATE INDEX idx_wallet_txn_type ON wallet_transactions(txn_type);
CREATE INDEX idx_wallet_txn_status ON wallet_transactions(status);
CREATE INDEX idx_wallet_txn_created ON wallet_transactions(created_at);
CREATE INDEX idx_wallet_txn_order ON wallet_transactions(order_id) WHERE order_id IS NOT NULL;
CREATE INDEX idx_wallet_txn_wash ON wallet_transactions(wash_instance_id) WHERE wash_instance_id IS NOT NULL;
CREATE INDEX idx_wallet_txn_reference ON wallet_transactions(txn_reference);
CREATE INDEX idx_wallet_txn_pg_order ON wallet_transactions(payment_gateway_order_id) WHERE payment_gateway_order_id IS NOT NULL;

COMMENT ON TABLE wallet_transactions IS 'Complete transaction history for all wallets. Tracks recharges, order payments, earnings, withdrawals.';

-- ============================================================================
-- PARTNER EARNINGS - Tracks partner earnings with cooling period
-- ============================================================================
CREATE TABLE partner_earnings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Partner
    partner_id UUID NOT NULL REFERENCES partner_profiles(id),
    
    -- Related wash
    wash_instance_id UUID NOT NULL REFERENCES wash_instances(id),
    
    -- Earning amount in paise
    amount_paise INTEGER NOT NULL,
    
    -- Platform commission in paise
    commission_paise INTEGER NOT NULL,
    
    -- Net earning (amount - commission)
    net_amount_paise INTEGER NOT NULL,
    
    -- Status with cooling period
    status earning_status NOT NULL DEFAULT 'pending',
    
    -- Cooling period tracking
    -- Amount becomes available 12 hours after wash completion
    wash_completed_at TIMESTAMPTZ NOT NULL,
    available_at TIMESTAMPTZ NOT NULL,  -- wash_completed_at + 12 hours
    
    -- When actually credited to wallet
    credited_at TIMESTAMPTZ,
    wallet_txn_id UUID REFERENCES wallet_transactions(id),
    
    -- If withdrawn
    withdrawal_id UUID,  -- Set when included in a withdrawal
    withdrawn_at TIMESTAMPTZ,
    
    -- Hold reason if any
    hold_reason TEXT,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_partner_earnings_wash UNIQUE (wash_instance_id),
    CONSTRAINT chk_earnings_amount CHECK (net_amount_paise > 0)
);

CREATE INDEX idx_partner_earnings_partner ON partner_earnings(partner_id);
CREATE INDEX idx_partner_earnings_status ON partner_earnings(status);
CREATE INDEX idx_partner_earnings_available ON partner_earnings(available_at);
CREATE INDEX idx_partner_earnings_pending ON partner_earnings(partner_id, status) WHERE status = 'pending';
CREATE INDEX idx_partner_earnings_withdrawal ON partner_earnings(withdrawal_id) WHERE withdrawal_id IS NOT NULL;

COMMENT ON TABLE partner_earnings IS 'Partner earnings with 12-hour cooling period. Amount becomes available after cooling, withdrawable on 15th or last day of month.';

-- ============================================================================
-- PARTNER WITHDRAWALS - Withdrawal requests from partners
-- ============================================================================
CREATE TABLE partner_withdrawals (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Withdrawal reference number
    withdrawal_reference VARCHAR(50) NOT NULL,
    
    -- Partner
    partner_id UUID NOT NULL REFERENCES partner_profiles(id),
    wallet_id UUID NOT NULL REFERENCES wallets(id),
    
    -- Amount
    amount_paise BIGINT NOT NULL,
    
    -- Processing fee if any
    processing_fee_paise INTEGER NOT NULL DEFAULT 0,
    
    -- Net amount to transfer
    net_amount_paise BIGINT NOT NULL,
    
    -- Status
    status withdrawal_status NOT NULL DEFAULT 'pending',
    
    -- Bank/UPI details at time of request (snapshot)
    transfer_mode VARCHAR(20) NOT NULL,  -- 'bank', 'upi'
    bank_account_number VARCHAR(20),
    bank_ifsc_code VARCHAR(11),
    bank_account_holder_name VARCHAR(200),
    upi_id VARCHAR(100),
    
    -- Processing details
    requested_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    processed_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    
    -- Bank transfer reference
    bank_reference_number VARCHAR(100),
    
    -- Failure details
    failure_reason TEXT,
    
    -- Admin who processed
    processed_by UUID REFERENCES users(id),
    
    -- Wallet transaction reference
    wallet_txn_id UUID REFERENCES wallet_transactions(id),
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_withdrawal_reference UNIQUE (withdrawal_reference),
    CONSTRAINT chk_withdrawal_amount CHECK (amount_paise > 0)
);

CREATE INDEX idx_partner_withdrawals_partner ON partner_withdrawals(partner_id);
CREATE INDEX idx_partner_withdrawals_status ON partner_withdrawals(status);
CREATE INDEX idx_partner_withdrawals_requested ON partner_withdrawals(requested_at);

COMMENT ON TABLE partner_withdrawals IS 'Partner withdrawal requests. Only allowed on 15th or last day of month. Tracks bank transfer status.';

-- ============================================================================
-- WITHDRAWAL SCHEDULE - Defines allowed withdrawal dates
-- ============================================================================
CREATE TABLE withdrawal_schedule (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    -- Year and month
    year INTEGER NOT NULL,
    month INTEGER NOT NULL,
    
    -- Allowed dates
    first_date DATE NOT NULL,   -- 15th of month
    second_date DATE NOT NULL,  -- Last day of month
    
    -- Window duration (hours) - how long withdrawals are open
    window_duration_hours INTEGER NOT NULL DEFAULT 24,
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_withdrawal_schedule UNIQUE (year, month),
    CONSTRAINT chk_month CHECK (month >= 1 AND month <= 12)
);

CREATE INDEX idx_withdrawal_schedule_date ON withdrawal_schedule(year, month);

COMMENT ON TABLE withdrawal_schedule IS 'Pre-computed withdrawal dates for each month (15th and last day). Used to validate withdrawal requests.';

-- ============================================================================
-- EARNINGS SUMMARY - Daily/monthly aggregated earnings for dashboard
-- ============================================================================
CREATE TABLE partner_earnings_summary (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    
    partner_id UUID NOT NULL REFERENCES partner_profiles(id),
    
    -- Period
    summary_date DATE NOT NULL,
    summary_month INTEGER NOT NULL,
    summary_year INTEGER NOT NULL,
    
    -- Daily stats
    washes_completed INTEGER NOT NULL DEFAULT 0,
    gross_earnings_paise BIGINT NOT NULL DEFAULT 0,
    commission_paise BIGINT NOT NULL DEFAULT 0,
    net_earnings_paise BIGINT NOT NULL DEFAULT 0,
    
    -- Ratings
    total_ratings INTEGER NOT NULL DEFAULT 0,
    sum_ratings INTEGER NOT NULL DEFAULT 0,
    average_rating DECIMAL(2, 1),
    
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    
    CONSTRAINT uq_earnings_summary UNIQUE (partner_id, summary_date)
);

CREATE INDEX idx_earnings_summary_partner ON partner_earnings_summary(partner_id);
CREATE INDEX idx_earnings_summary_date ON partner_earnings_summary(summary_date);
CREATE INDEX idx_earnings_summary_month ON partner_earnings_summary(summary_year, summary_month);

COMMENT ON TABLE partner_earnings_summary IS 'Aggregated daily earnings for partner dashboard. Updated after each wash completion.';

