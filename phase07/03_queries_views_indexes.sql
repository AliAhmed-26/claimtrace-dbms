-- =====================================================================
-- ClaimTrace / VICMS - 03_queries_views_indexes.sql
-- Database: PostgreSQL 14+
-- Run order: 01_schema.sql -> 02_sample_data.sql -> this file
-- This file uses the existing tables and columns from 01_schema.sql.
-- It does not insert, update, or delete any data.
-- =====================================================================

-- ---------------------------------------------------------------------
-- PART 1: VIEWS
-- ---------------------------------------------------------------------

-- 1. Safe user view: does not expose password_hash.
CREATE OR REPLACE VIEW v_user_safe AS
SELECT
    account_id,
    username,
    role
FROM user_account;

-- 2. Claim report: combines claim, customer, vehicle, policy and insurer.
CREATE OR REPLACE VIEW v_claim_report AS
SELECT
    c.claim_id,
    cu.name AS customer_name,
    v.registration_number,
    ic.company_name,
    ip.policy_number,
    c.claim_date,
    c.accident_date,
    c.claim_amount,
    c.status AS claim_status
FROM claim c
JOIN insurance_policy ip ON ip.policy_id = c.policy_id
JOIN vehicle v ON v.vehicle_id = ip.vehicle_id
JOIN customer cu ON cu.customer_id = v.customer_id
JOIN insurance_company ic ON ic.company_id = ip.company_id;

-- 3. Investigations that are not completed yet.
CREATE OR REPLACE VIEW v_open_investigations AS
SELECT
    i.investigation_id,
    i.claim_id,
    cl.status AS claim_status,
    inv.name AS investigator_name,
    i.investigation_date,
    i.status AS investigation_status,
    i.findings
FROM investigation i
JOIN claim cl ON cl.claim_id = i.claim_id
JOIN investigator inv ON inv.investigator_id = i.investigator_id
WHERE i.status IN ('Assigned', 'In_Progress');

-- ---------------------------------------------------------------------
-- PART 2: QUERIES
-- Run each SELECT separately when you want to see its result.
-- ---------------------------------------------------------------------

-- Query 1: Show all claims with customer and insurance company details.
SELECT *
FROM v_claim_report
ORDER BY claim_date DESC;

-- Query 2: Count claims in each status.
SELECT
    status,
    COUNT(*) AS total_claims
FROM claim
GROUP BY status
ORDER BY total_claims DESC;

-- Query 3: Find the total claim amount for each insurance company.
SELECT
    ic.company_name,
    COUNT(c.claim_id) AS total_claims,
    SUM(c.claim_amount) AS total_claim_amount
FROM insurance_company ic
JOIN insurance_policy ip ON ip.company_id = ic.company_id
JOIN claim c ON c.policy_id = ip.policy_id
GROUP BY ic.company_id, ic.company_name
ORDER BY total_claim_amount DESC;

-- Query 4: Show investigators and the number of investigations assigned to them.
SELECT
    inv.investigator_id,
    inv.name AS investigator_name,
    COUNT(i.investigation_id) AS total_investigations
FROM investigator inv
LEFT JOIN investigation i ON i.investigator_id = inv.investigator_id
GROUP BY inv.investigator_id, inv.name
ORDER BY total_investigations DESC;

-- Query 5: Show approved claims and their approved amounts.
SELECT
    cl.claim_id,
    cl.claim_amount,
    cd.approved_amount,
    cd.decision_date
FROM claim cl
JOIN claim_decision cd ON cd.claim_id = cl.claim_id
WHERE cd.decision_status = 'Approved'
ORDER BY cd.decision_date DESC;

-- Query 6: Show total payments made against each claim.
SELECT
    cl.claim_id,
    cl.status AS claim_status,
    SUM(p.payment_amount) AS total_payment
FROM claim cl
JOIN payment p ON p.claim_id = cl.claim_id
GROUP BY cl.claim_id, cl.status
ORDER BY cl.claim_id;

-- Query 7: Show evidence file counts by evidence type.
SELECT
    evidence_type,
    COUNT(*) AS total_files
FROM evidence
GROUP BY evidence_type
ORDER BY total_files DESC;

-- ---------------------------------------------------------------------
-- PART 3: ADDITIONAL INDEXES
-- The 11 indexes in 01_schema.sql are retained. These three indexes
-- support searches on evidence file name/date and payment date.
-- IF NOT EXISTS makes this section safe to run more than once.
-- ---------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_evidence_file_name
    ON evidence (file_name);

CREATE INDEX IF NOT EXISTS idx_evidence_upload_date
    ON evidence (upload_date);

CREATE INDEX IF NOT EXISTS idx_payment_date
    ON payment (payment_date);

-- End of 03_queries_views_indexes.sql
