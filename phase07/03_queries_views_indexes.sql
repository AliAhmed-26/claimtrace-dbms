-- =====================================================================
-- ClaimTrace Phase 7: Queries, Views and Indexes   Target: PostgreSQL 14+
-- Run order: 01_schema.sql -> 02_sample_data.sql -> 03_queries_views_indexes.sql
-- =====================================================================

-- PART 1: VIEWS
-- View 1 (security): the login table without password hashes
CREATE OR REPLACE VIEW v_user_safe AS
SELECT account_id, username, role
FROM user_account;

-- View 2 (reporting): one row per claim with everything a manager reads
CREATE OR REPLACE VIEW v_claim_report AS
SELECT cl.claim_id, cl.claim_date, cl.status, cl.claim_amount,
       cu.name AS customer, v.registration_number AS plate, ic.company_name,
       d.decision_status, d.approved_amount,
       COALESCE(p.total_paid, 0) AS total_paid
FROM claim cl
JOIN insurance_policy pol ON pol.policy_id = cl.policy_id
JOIN vehicle v ON v.vehicle_id = pol.vehicle_id
JOIN customer cu ON cu.customer_id = v.customer_id
JOIN insurance_company ic ON ic.company_id = pol.company_id
LEFT JOIN claim_decision d ON d.claim_id = cl.claim_id
LEFT JOIN (SELECT claim_id, SUM(payment_amount) AS total_paid
           FROM payment GROUP BY claim_id) p ON p.claim_id = cl.claim_id;

-- View 3 (restriction): investigators see only open investigations, without money fields
CREATE OR REPLACE VIEW v_open_investigations AS
SELECT inv.investigation_id, inv.claim_id, i.name AS investigator,
       inv.investigation_date, inv.status, cl.accident_location
FROM investigation inv
JOIN investigator i ON i.investigator_id = inv.investigator_id
JOIN claim cl ON cl.claim_id = inv.claim_id
WHERE inv.status <> 'Completed';

-- Access control: report_user may read the views but not the base tables
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'report_user') THEN
        CREATE ROLE report_user NOLOGIN;
    END IF;
END $$;
GRANT SELECT ON v_user_safe, v_claim_report, v_open_investigations TO report_user;

-- PART 2: QUERIES

-- Q1. [JOIN] Which claims were filed, by which customer, on which vehicle and with which insurance company?
SELECT cl.claim_id, cu.name AS customer, v.registration_number AS plate, ic.company_name, cl.claim_amount, cl.status
FROM claim cl
JOIN insurance_policy pol ON pol.policy_id = cl.policy_id
JOIN vehicle v ON v.vehicle_id = pol.vehicle_id
JOIN customer cu ON cu.customer_id = v.customer_id
JOIN insurance_company ic ON ic.company_id = pol.company_id
ORDER BY cl.claim_id
LIMIT 5;

-- Q2. [JOIN (outer)] Which policies have never had a claim?
SELECT pol.policy_number, pol.policy_type, pol.status
FROM insurance_policy pol
LEFT JOIN claim cl ON cl.policy_id = pol.policy_id
WHERE cl.claim_id IS NULL
ORDER BY pol.policy_number
LIMIT 5;

-- Q3. [JOIN] Which admin decided each claim, and what was the outcome?
SELECT d.claim_id, a.name AS decided_by, d.decision_date, d.decision_status, d.approved_amount
FROM claim_decision d
JOIN admin a ON a.admin_id = d.decided_by
ORDER BY d.claim_id
LIMIT 5;

-- Q4. [JOIN] Which investigator is working on which claim, and what is the claim status?
SELECT i.name AS investigator, inv.claim_id, inv.status AS investigation_status, cl.status AS claim_status
FROM investigation inv
JOIN investigator i ON i.investigator_id = inv.investigator_id
JOIN claim cl ON cl.claim_id = inv.claim_id
ORDER BY inv.investigation_id
LIMIT 5;

-- Q5. [JOIN (outer)] For every approved claim, how much has been paid so far (including claims with no payment)?
SELECT d.claim_id, d.approved_amount, COALESCE(SUM(p.payment_amount), 0) AS paid
FROM claim_decision d
LEFT JOIN payment p ON p.claim_id = d.claim_id
WHERE d.decision_status = 'Approved'
GROUP BY d.claim_id, d.approved_amount
ORDER BY d.claim_id
LIMIT 5;

-- Q6. [GROUP BY] How many claims are there in each status and how much money do they total?
SELECT status, COUNT(*) AS claims, SUM(claim_amount) AS total_claimed
FROM claim
GROUP BY status
ORDER BY claims DESC;

-- Q7. [GROUP BY + HAVING] Which vehicle makes have more than 3 vehicles registered?
SELECT make, COUNT(*) AS vehicles
FROM vehicle
GROUP BY make
HAVING COUNT(*) > 3
ORDER BY vehicles DESC;

-- Q8. [GROUP BY + HAVING] Which insurance companies have more than 5 claims, and what is their average claim amount?
SELECT ic.company_name, COUNT(cl.claim_id) AS claims, ROUND(AVG(cl.claim_amount), 2) AS avg_claim
FROM insurance_company ic
JOIN insurance_policy pol ON pol.company_id = ic.company_id
JOIN claim cl ON cl.policy_id = pol.policy_id
GROUP BY ic.company_name
HAVING COUNT(cl.claim_id) > 5
ORDER BY claims DESC;

-- Q9. [SUBQUERY] Which claims are larger than the average claim amount?
SELECT claim_id, claim_amount, status
FROM claim
WHERE claim_amount > (SELECT AVG(claim_amount) FROM claim)
ORDER BY claim_amount DESC
LIMIT 5;

-- Q10. [SUBQUERY] Which customers have at least one rejected claim?
SELECT name, email
FROM customer
WHERE customer_id IN (
    SELECT v.customer_id
    FROM vehicle v
    JOIN insurance_policy pol ON pol.vehicle_id = v.vehicle_id
    JOIN claim cl ON cl.policy_id = pol.policy_id
    WHERE cl.status = 'Rejected')
ORDER BY name;

-- Q11. [SUBQUERY (correlated)] Which claims are above the average claim amount of their own insurance company?
SELECT cl.claim_id, ic.company_name, cl.claim_amount
FROM claim cl
JOIN insurance_policy pol ON pol.policy_id = cl.policy_id
JOIN insurance_company ic ON ic.company_id = pol.company_id
WHERE cl.claim_amount > (
    SELECT AVG(c2.claim_amount)
    FROM claim c2
    JOIN insurance_policy p2 ON p2.policy_id = c2.policy_id
    WHERE p2.company_id = pol.company_id)
ORDER BY cl.claim_id
LIMIT 5;

-- Q12. [WINDOW] How do claims rank by amount inside each insurance company?
SELECT ic.company_name, cl.claim_id, cl.claim_amount,
       RANK() OVER (PARTITION BY ic.company_name ORDER BY cl.claim_amount DESC) AS rank_in_company
FROM claim cl
JOIN insurance_policy pol ON pol.policy_id = cl.policy_id
JOIN insurance_company ic ON ic.company_id = pol.company_id
ORDER BY ic.company_name, rank_in_company
LIMIT 6;

-- Q13. [CTE] Which approved claims still have an unpaid balance?
WITH paid AS (
    SELECT claim_id, SUM(payment_amount) AS total_paid
    FROM payment
    GROUP BY claim_id
)
SELECT d.claim_id, d.approved_amount, COALESCE(p.total_paid, 0) AS total_paid,
       d.approved_amount - COALESCE(p.total_paid, 0) AS balance_due
FROM claim_decision d
LEFT JOIN paid p ON p.claim_id = d.claim_id
WHERE d.decision_status = 'Approved'
  AND d.approved_amount > COALESCE(p.total_paid, 0)
ORDER BY balance_due DESC
LIMIT 5;

-- Q14. [SET OPERATION] What is the combined contact list (name and email) of all customers, investigators and admins?
SELECT name, email, 'customer' AS type FROM customer
UNION
SELECT name, email, 'investigator' FROM investigator
UNION
SELECT name, email, 'admin' FROM admin
ORDER BY type, name
LIMIT 6;

-- Q15. [SET OPERATION] Which approved claims have no payment at all?
SELECT claim_id FROM claim_decision WHERE decision_status = 'Approved'
EXCEPT
SELECT claim_id FROM payment
ORDER BY claim_id;

-- Q16. [BASIC] Which claims are still waiting in Submitted status?
SELECT claim_id, claim_date, accident_location, claim_amount
FROM claim
WHERE status = 'Submitted'
ORDER BY claim_date;

-- Q17. [BASIC] How many evidence files of each type are stored?
SELECT evidence_type, COUNT(*) AS files
FROM evidence
GROUP BY evidence_type
ORDER BY files DESC;

-- Q18. [BASIC] What are the 5 biggest claims by amount?
SELECT claim_id, claim_amount, status
FROM claim
ORDER BY claim_amount DESC
LIMIT 5;

-- Q19. [BASIC] How many policies of each type are Active?
SELECT policy_type, COUNT(*) AS active_policies
FROM insurance_policy
WHERE status = 'Active'
GROUP BY policy_type
ORDER BY active_policies DESC;

-- Q20. [BASIC] Which vehicles are Toyota models made in 2018 or later?
SELECT registration_number, make, model, year
FROM vehicle
WHERE make = 'Toyota' AND year >= 2018
ORDER BY year DESC, registration_number
LIMIT 5;

-- Q21. [PROJECT AIM] Which policy (claim) type has the highest rejection rate?
SELECT pol.policy_type,
       COUNT(*) AS decided_claims,
       COUNT(*) FILTER (WHERE d.decision_status = 'Rejected') AS rejected,
       ROUND(100.0 * COUNT(*) FILTER (WHERE d.decision_status = 'Rejected') / COUNT(*), 1) AS rejection_pct
FROM claim_decision d
JOIN claim cl ON cl.claim_id = d.claim_id
JOIN insurance_policy pol ON pol.policy_id = cl.policy_id
GROUP BY pol.policy_type
ORDER BY rejection_pct DESC;

-- Q22. [PROJECT AIM] What is the total amount paid in each month?
SELECT TO_CHAR(payment_date, 'YYYY-MM') AS month, COUNT(*) AS payments, SUM(payment_amount) AS total_paid
FROM payment
GROUP BY TO_CHAR(payment_date, 'YYYY-MM')
ORDER BY month
LIMIT 6;

-- ---------------------------------------------------------------------
-- PART 3: INDEXES with EXPLAIN before and after
-- ---------------------------------------------------------------------
DROP INDEX IF EXISTS idx_evidence_file_name;
DROP INDEX IF EXISTS idx_evidence_upload_date;
ANALYZE evidence;

-- BEFORE (no index)
-- I1. Find one evidence file by its name
EXPLAIN ANALYZE SELECT * FROM evidence WHERE file_name = 'claim0010_photo_3.jpg';
-- I2. List the evidence uploaded in a date range
EXPLAIN ANALYZE SELECT * FROM evidence WHERE upload_date BETWEEN '2026-11-04' AND '2026-11-06';

-- Create the indexes
CREATE INDEX idx_evidence_file_name   ON evidence (file_name);
CREATE INDEX idx_evidence_upload_date ON evidence (upload_date);
ANALYZE evidence;

-- AFTER (same two queries again)
-- I1. Find one evidence file by its name
EXPLAIN ANALYZE SELECT * FROM evidence WHERE file_name = 'claim0010_photo_3.jpg';
-- I2. List the evidence uploaded in a date range
EXPLAIN ANALYZE SELECT * FROM evidence WHERE upload_date BETWEEN '2026-11-04' AND '2026-11-06';
