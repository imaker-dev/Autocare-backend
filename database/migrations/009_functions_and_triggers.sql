-- ============================================================================
-- AutoCare India - Car Wash Application
-- Database Schema: Functions and Triggers
-- Version: 1.0.0
-- ============================================================================

-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================

-- Function to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Function to generate order number (AC-YYYYMMDD-XXXXX)
CREATE OR REPLACE FUNCTION generate_order_number()
RETURNS VARCHAR(20) AS $$
DECLARE
    prefix VARCHAR(3) := 'AC-';
    date_part VARCHAR(8);
    sequence_num INTEGER;
    result VARCHAR(20);
BEGIN
    date_part := TO_CHAR(NOW(), 'YYYYMMDD');
    
    -- Get next sequence for today
    SELECT COALESCE(MAX(
        CAST(SUBSTRING(order_number FROM 12 FOR 5) AS INTEGER)
    ), 0) + 1
    INTO sequence_num
    FROM orders
    WHERE order_number LIKE prefix || date_part || '%';
    
    result := prefix || date_part || '-' || LPAD(sequence_num::TEXT, 5, '0');
    RETURN result;
END;
$$ LANGUAGE plpgsql;

-- Function to generate wash instance number (WI-ORDERNUM-XX)
CREATE OR REPLACE FUNCTION generate_wash_instance_number(p_order_number VARCHAR)
RETURNS VARCHAR(30) AS $$
DECLARE
    sequence_num INTEGER;
    result VARCHAR(30);
BEGIN
    SELECT COALESCE(COUNT(*), 0) + 1
    INTO sequence_num
    FROM wash_instances wi
    JOIN orders o ON wi.order_id = o.id
    WHERE o.order_number = p_order_number;
    
    result := 'WI-' || p_order_number || '-' || LPAD(sequence_num::TEXT, 2, '0');
    RETURN result;
END;
$$ LANGUAGE plpgsql;

-- Function to generate transaction reference
CREATE OR REPLACE FUNCTION generate_txn_reference(p_type VARCHAR)
RETURNS VARCHAR(50) AS $$
DECLARE
    prefix VARCHAR(5);
    result VARCHAR(50);
BEGIN
    prefix := CASE p_type
        WHEN 'credit_recharge' THEN 'RCH'
        WHEN 'debit_order' THEN 'ORD'
        WHEN 'credit_refund' THEN 'RFD'
        WHEN 'credit_earning' THEN 'ERN'
        WHEN 'debit_withdrawal' THEN 'WDR'
        ELSE 'TXN'
    END;
    
    result := prefix || '-' || TO_CHAR(NOW(), 'YYYYMMDD-HH24MISS') || '-' || 
              LPAD(FLOOR(RANDOM() * 10000)::TEXT, 4, '0');
    RETURN result;
END;
$$ LANGUAGE plpgsql;

-- Function to generate withdrawal reference
CREATE OR REPLACE FUNCTION generate_withdrawal_reference()
RETURNS VARCHAR(50) AS $$
BEGIN
    RETURN 'WDR-' || TO_CHAR(NOW(), 'YYYYMMDD-HH24MISS') || '-' || 
           LPAD(FLOOR(RANDOM() * 10000)::TEXT, 4, '0');
END;
$$ LANGUAGE plpgsql;

-- Function to generate ticket number
CREATE OR REPLACE FUNCTION generate_ticket_number()
RETURNS VARCHAR(20) AS $$
BEGIN
    RETURN 'TKT-' || TO_CHAR(NOW(), 'YYYYMMDD') || '-' || 
           LPAD(FLOOR(RANDOM() * 100000)::TEXT, 5, '0');
END;
$$ LANGUAGE plpgsql;

-- Function to generate dispute reference
CREATE OR REPLACE FUNCTION generate_dispute_reference()
RETURNS VARCHAR(20) AS $$
BEGIN
    RETURN 'DIS-' || TO_CHAR(NOW(), 'YYYYMMDD') || '-' || 
           LPAD(FLOOR(RANDOM() * 10000)::TEXT, 4, '0');
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- BUSINESS LOGIC FUNCTIONS
-- ============================================================================

-- Function to check if withdrawal is allowed (15th or last day of month)
CREATE OR REPLACE FUNCTION is_withdrawal_allowed()
RETURNS BOOLEAN AS $$
DECLARE
    today DATE := CURRENT_DATE;
    day_of_month INTEGER := EXTRACT(DAY FROM today);
    last_day INTEGER := EXTRACT(DAY FROM (DATE_TRUNC('month', today) + INTERVAL '1 month - 1 day'));
BEGIN
    RETURN day_of_month = 15 OR day_of_month = last_day;
END;
$$ LANGUAGE plpgsql;

-- Function to calculate partner earning available date (12 hours after wash)
CREATE OR REPLACE FUNCTION calculate_earning_available_at(p_wash_completed_at TIMESTAMPTZ)
RETURNS TIMESTAMPTZ AS $$
BEGIN
    RETURN p_wash_completed_at + INTERVAL '12 hours';
END;
$$ LANGUAGE plpgsql;

-- Function to check if user wallet has sufficient balance
CREATE OR REPLACE FUNCTION has_sufficient_balance(
    p_user_id UUID,
    p_required_amount_paise BIGINT
)
RETURNS BOOLEAN AS $$
DECLARE
    available_balance BIGINT;
BEGIN
    SELECT (balance_paise - hold_amount_paise)
    INTO available_balance
    FROM wallets
    WHERE user_id = p_user_id;
    
    RETURN COALESCE(available_balance, 0) >= p_required_amount_paise;
END;
$$ LANGUAGE plpgsql;

-- Function to find available partners within geo-fence for a wash location
CREATE OR REPLACE FUNCTION find_available_partners(
    p_wash_location GEOMETRY,
    p_pincode VARCHAR,
    p_limit INTEGER DEFAULT 10
)
RETURNS TABLE (
    partner_id UUID,
    distance_meters DOUBLE PRECISION,
    rating DECIMAL(2,1)
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        pp.id AS partner_id,
        ST_Distance(pl.location::geography, p_wash_location::geography) AS distance_meters,
        pp.average_rating AS rating
    FROM partner_profiles pp
    JOIN users u ON pp.user_id = u.id
    JOIN partner_geo_fences pgf ON pp.id = pgf.partner_id
    LEFT JOIN partner_locations pl ON pp.id = pl.partner_id
    WHERE u.status = 'active'
      AND pp.kyc_status = 'verified'
      AND pp.availability_status = 'available'
      AND pgf.is_active = TRUE
      AND (
          p_pincode = ANY(pgf.pincodes)
          OR ST_Contains(pgf.fence_boundary, p_wash_location)
      )
    ORDER BY distance_meters ASC, pp.average_rating DESC
    LIMIT p_limit;
END;
$$ LANGUAGE plpgsql;

-- Function to calculate package price with GST
CREATE OR REPLACE FUNCTION calculate_wash_price(
    p_package_id UUID,
    p_car_type car_type
)
RETURNS TABLE (
    base_price_paise INTEGER,
    gst_percent DECIMAL(5,2),
    gst_amount_paise INTEGER,
    total_price_paise INTEGER,
    partner_earning_paise INTEGER
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        pp.base_price_paise,
        pp.gst_percent,
        ROUND(pp.base_price_paise * pp.gst_percent / 100)::INTEGER AS gst_amount_paise,
        (pp.base_price_paise + ROUND(pp.base_price_paise * pp.gst_percent / 100))::INTEGER AS total_price_paise,
        ROUND(pp.base_price_paise * pp.partner_earning_percent / 100)::INTEGER AS partner_earning_paise
    FROM package_pricing pp
    WHERE pp.package_id = p_package_id
      AND pp.car_type = p_car_type
      AND pp.is_active = TRUE
      AND pp.effective_from <= NOW()
      AND (pp.effective_to IS NULL OR pp.effective_to > NOW())
    ORDER BY pp.effective_from DESC
    LIMIT 1;
END;
$$ LANGUAGE plpgsql;

-- ============================================================================
-- UPDATE TRIGGERS - Auto-update updated_at column
-- ============================================================================

CREATE TRIGGER trg_service_areas_updated_at
    BEFORE UPDATE ON service_areas
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_users_updated_at
    BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_partner_profiles_updated_at
    BEFORE UPDATE ON partner_profiles
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_partner_geo_fences_updated_at
    BEFORE UPDATE ON partner_geo_fences
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_customer_profiles_updated_at
    BEFORE UPDATE ON customer_profiles
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_customer_cars_updated_at
    BEFORE UPDATE ON customer_cars
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_customer_addresses_updated_at
    BEFORE UPDATE ON customer_addresses
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_wash_packages_updated_at
    BEFORE UPDATE ON wash_packages
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_package_pricing_updated_at
    BEFORE UPDATE ON package_pricing
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_time_slots_updated_at
    BEFORE UPDATE ON time_slots
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_orders_updated_at
    BEFORE UPDATE ON orders
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_wash_instances_updated_at
    BEFORE UPDATE ON wash_instances
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_wallets_updated_at
    BEFORE UPDATE ON wallets
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_wallet_transactions_updated_at
    BEFORE UPDATE ON wallet_transactions
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_partner_earnings_updated_at
    BEFORE UPDATE ON partner_earnings
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_partner_withdrawals_updated_at
    BEFORE UPDATE ON partner_withdrawals
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_partner_earnings_summary_updated_at
    BEFORE UPDATE ON partner_earnings_summary
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_user_sessions_updated_at
    BEFORE UPDATE ON user_sessions
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_agreements_updated_at
    BEFORE UPDATE ON agreements
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_notification_preferences_updated_at
    BEFORE UPDATE ON notification_preferences
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_system_settings_updated_at
    BEFORE UPDATE ON system_settings
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_promo_codes_updated_at
    BEFORE UPDATE ON promo_codes
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_support_tickets_updated_at
    BEFORE UPDATE ON support_tickets
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER trg_disputes_updated_at
    BEFORE UPDATE ON disputes
    FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- ============================================================================
-- BUSINESS LOGIC TRIGGERS
-- ============================================================================

-- Trigger to create wallet when user is created
CREATE OR REPLACE FUNCTION create_user_wallet()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO wallets (user_id, minimum_balance_paise)
    VALUES (
        NEW.id,
        CASE WHEN NEW.role = 'customer' THEN 10000 ELSE 0 END  -- ₹100 for customers
    );
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_create_wallet_after_user
    AFTER INSERT ON users
    FOR EACH ROW EXECUTE FUNCTION create_user_wallet();

-- Trigger to update partner stats after wash rating
CREATE OR REPLACE FUNCTION update_partner_stats_on_rating()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.customer_rating IS NOT NULL AND 
       (OLD.customer_rating IS NULL OR OLD.customer_rating != NEW.customer_rating) THEN
        
        UPDATE partner_profiles
        SET 
            total_ratings = total_ratings + 1,
            average_rating = (
                SELECT ROUND(AVG(customer_rating)::NUMERIC, 1)
                FROM wash_instances
                WHERE partner_id = NEW.partner_id
                  AND customer_rating IS NOT NULL
            ),
            updated_at = NOW()
        WHERE id = NEW.partner_id;
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_partner_rating
    AFTER UPDATE ON wash_instances
    FOR EACH ROW EXECUTE FUNCTION update_partner_stats_on_rating();

-- Trigger to increment partner wash count on completion
CREATE OR REPLACE FUNCTION update_partner_wash_count()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.status = 'completed' AND OLD.status != 'completed' THEN
        UPDATE partner_profiles
        SET 
            total_washes_completed = total_washes_completed + 1,
            updated_at = NOW()
        WHERE id = NEW.partner_id;
        
        -- Also update order completed count
        UPDATE orders
        SET 
            completed_wash_count = completed_wash_count + 1,
            updated_at = NOW()
        WHERE id = NEW.order_id;
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_update_wash_counts
    AFTER UPDATE ON wash_instances
    FOR EACH ROW EXECUTE FUNCTION update_partner_wash_count();

-- Trigger to log wash timeline events
CREATE OR REPLACE FUNCTION log_wash_status_change()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status IS DISTINCT FROM NEW.status THEN
        INSERT INTO wash_timeline (
            wash_instance_id,
            event_type,
            event_description,
            actor_user_id,
            actor_type,
            latitude,
            longitude,
            metadata
        ) VALUES (
            NEW.id,
            'status_change',
            'Status changed from ' || COALESCE(OLD.status::TEXT, 'NULL') || ' to ' || NEW.status::TEXT,
            CASE 
                WHEN NEW.partner_id IS NOT NULL THEN (SELECT user_id FROM partner_profiles WHERE id = NEW.partner_id)
                ELSE NULL
            END,
            CASE 
                WHEN NEW.status IN ('assigned', 'partner_reached', 'in_progress', 'completed') THEN 'partner'
                WHEN NEW.status IN ('cancelled', 'skipped') THEN 'system'
                ELSE 'customer'
            END,
            NEW.partner_reach_latitude,
            NEW.partner_reach_longitude,
            jsonb_build_object('old_status', OLD.status, 'new_status', NEW.status)
        );
    END IF;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_log_wash_status
    AFTER UPDATE ON wash_instances
    FOR EACH ROW EXECUTE FUNCTION log_wash_status_change();

