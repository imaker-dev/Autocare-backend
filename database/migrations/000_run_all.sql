-- ============================================================================
-- AutoCare India - Car Wash Application
-- Master Migration Script - Runs all migrations in order
-- Version: 1.0.0
-- ============================================================================

\echo '=================================================='
\echo 'AutoCare India - Database Setup'
\echo '=================================================='

\echo ''
\echo '[1/11] Creating extensions and enum types...'
\i 001_extensions_and_enums.sql

\echo ''
\echo '[2/11] Creating core tables (users, partners, customers)...'
\i 002_core_tables.sql

\echo ''
\echo '[3/11] Creating packages and pricing tables...'
\i 003_packages_and_pricing.sql

\echo ''
\echo '[4/11] Creating orders and wash instances...'
\i 004_orders.sql

\echo ''
\echo '[5/11] Creating wallet and earnings tables...'
\i 005_wallet_and_earnings.sql

\echo ''
\echo '[6/11] Creating auth and session tables...'
\i 006_auth_and_sessions.sql

\echo ''
\echo '[7/11] Creating agreements and notifications...'
\i 007_agreements_and_notifications.sql

\echo ''
\echo '[8/11] Creating audit and log tables...'
\i 008_audit_and_logs.sql

\echo ''
\echo '[9/11] Creating functions and triggers...'
\i 009_functions_and_triggers.sql

\echo ''
\echo '=================================================='
\echo 'Database setup complete!'
\echo '=================================================='
\echo ''
\echo 'Tables created:'
SELECT COUNT(*) AS table_count FROM information_schema.tables 
WHERE table_schema = 'public' AND table_type = 'BASE TABLE';

\echo ''
\echo 'Functions created:'
SELECT COUNT(*) AS function_count FROM information_schema.routines 
WHERE routine_schema = 'public';

