-- =====================================================================
-- EngRank Bishkek - 06_users_permissions.sql
-- Roles, users and permissions (principle of least privilege).
-- Run after 01-05 as the postgres superuser. Safe to run again.
--
--   Role             Who                  Can do
--   ---------------  -------------------  -------------------------------------
--   engrank_admin    database admin       everything
--   center_manager   center receptionist  manage students, groups, enrollments,
--                                         payments; read everything else
--   teacher_role     teacher              read groups & enrollments,
--                                         enter / fix exam results
--   analyst_role     data analyst         read-only, NO student phone/email
-- =====================================================================


-- ---------------------------------------------------------------------
-- PART 0. Clean up (so the file can be run again)
-- Roles belong to the whole server. If another database (e.g. engrank_restore
-- after a backup test) still uses a role, we keep the role and just reset it.
-- ---------------------------------------------------------------------
DO $$
DECLARE r TEXT;
BEGIN
    FOREACH r IN ARRAY ARRAY['admin_azamat','manager_aigerim','teacher_nurlan','analyst_asel',
                             'engrank_admin','center_manager','teacher_role','analyst_role']
    LOOP
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            EXECUTE format('DROP OWNED BY %I', r);          -- removes its rights in THIS database
            BEGIN
                EXECUTE format('DROP ROLE %I', r);
            EXCEPTION WHEN dependent_objects_still_exist THEN
                RAISE NOTICE 'Role % is still used in another database - kept and reset', r;
            END;
        END IF;
    END LOOP;
END $$;


-- ---------------------------------------------------------------------
-- PART 1. Group roles (no login, they only hold permissions)
-- ---------------------------------------------------------------------
DO $$
DECLARE r TEXT;
BEGIN
    FOREACH r IN ARRAY ARRAY['engrank_admin','center_manager','teacher_role','analyst_role'] LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r) THEN
            EXECUTE format('CREATE ROLE %I NOLOGIN', r);
        END IF;
    END LOOP;
END $$;

-- nobody gets anything by default
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO engrank_admin, center_manager, teacher_role, analyst_role;


-- ---------------------------------------------------------------------
-- PART 2. Permissions for each role
-- ---------------------------------------------------------------------

-- 2.1 Admin: full access
GRANT ALL PRIVILEGES ON ALL TABLES    IN SCHEMA public TO engrank_admin;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO engrank_admin;
GRANT EXECUTE ON PROCEDURE enroll_student(INT, INT, NUMERIC, VARCHAR) TO engrank_admin;

-- 2.2 Center manager: daily work at the reception desk
GRANT SELECT ON ALL TABLES IN SCHEMA public TO center_manager;
GRANT INSERT, UPDATE ON students, class_groups, enrollments, payments TO center_manager;
GRANT USAGE ON SEQUENCE students_student_id_seq, class_groups_group_id_seq,
                        enrollments_enrollment_id_seq, payments_payment_id_seq TO center_manager;
GRANT EXECUTE ON PROCEDURE enroll_student(INT, INT, NUMERIC, VARCHAR) TO center_manager;
-- (no DELETE: money and enrollment history must not disappear)

-- 2.3 Teacher: sees their groups and enters exam results
GRANT SELECT ON class_groups, courses, levels, enrollments, exam_results TO teacher_role;
GRANT SELECT (student_id, full_name) ON students TO teacher_role;   -- only name, no contacts
GRANT INSERT, UPDATE ON exam_results TO teacher_role;
GRANT USAGE ON SEQUENCE exam_results_result_id_seq TO teacher_role;

-- 2.4 Analyst: read-only for reports and rankings, personal data hidden
GRANT SELECT ON districts, centers, levels, courses, teachers, class_groups,
                enrollments, payments, exam_results, reviews, center_quality TO analyst_role;
GRANT SELECT (student_id, gender, birth_date, district_id, registered_at)
      ON students TO analyst_role;                                 -- no name, phone, email


-- ---------------------------------------------------------------------
-- PART 3. Login users (real people) that get a role
-- ---------------------------------------------------------------------
DO $$
DECLARE u RECORD;
BEGIN
    FOR u IN SELECT * FROM (VALUES ('admin_azamat',    'Admin#2026',   'engrank_admin',  -1),
                                   ('manager_aigerim', 'Manager#2026', 'center_manager', -1),
                                   ('teacher_nurlan',  'Teacher#2026', 'teacher_role',   -1),
                                   ('analyst_asel',    'Analyst#2026', 'analyst_role',    2))  -- max 2 sessions
                      v(name, pass, grp, conn_limit)
    LOOP
        IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = u.name) THEN
            EXECUTE format('CREATE USER %I WITH PASSWORD %L', u.name, u.pass);
        END IF;
        EXECUTE format('ALTER USER %I WITH LOGIN PASSWORD %L CONNECTION LIMIT %s', u.name, u.pass, u.conn_limit);
        EXECUTE format('GRANT %I TO %I', u.grp, u.name);
    END LOOP;
END $$;


-- ---------------------------------------------------------------------
-- PART 4. Test the permissions
-- SET ROLE = "act as this user". Forbidden actions are caught and
-- printed in the Messages tab instead of stopping the file.
-- ---------------------------------------------------------------------

-- 4.1 Analyst CAN read the ranking
SET ROLE analyst_asel;
SELECT center, quality_score FROM center_quality ORDER BY quality_score DESC LIMIT 3;
RESET ROLE;

-- 4.2 Analyst CANNOT see phone numbers, and CANNOT change data
DO $$ BEGIN
    SET LOCAL ROLE analyst_asel;
    PERFORM phone FROM students LIMIT 1;
    RAISE NOTICE 'analyst read phones (should NOT happen)';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'OK - analyst blocked from phones: %', SQLERRM;
END $$;

DO $$ BEGIN
    SET LOCAL ROLE analyst_asel;
    UPDATE courses SET price_kgs = 1 WHERE course_id = 1;
    RAISE NOTICE 'analyst changed a price (should NOT happen)';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'OK - analyst blocked from UPDATE: %', SQLERRM;
END $$;

-- 4.3 Teacher CAN fix an exam score, CANNOT touch payments
DO $$ BEGIN
    SET LOCAL ROLE teacher_nurlan;
    UPDATE exam_results SET score = score WHERE result_id = 1;    -- allowed (no real change)
    RAISE NOTICE 'OK - teacher updated an exam result';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'teacher blocked (should NOT happen): %', SQLERRM;
END $$;
RESET ROLE;

DO $$ BEGIN
    SET LOCAL ROLE teacher_nurlan;
    PERFORM amount_kgs FROM payments LIMIT 1;
    RAISE NOTICE 'teacher read payments (should NOT happen)';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'OK - teacher blocked from payments: %', SQLERRM;
END $$;

-- 4.4 Manager CAN register a student, CANNOT delete payments
DO $$ BEGIN
    SET LOCAL ROLE manager_aigerim;
    INSERT INTO students (full_name, gender, birth_date, phone, email, district_id, registered_at)
    VALUES ('Test Permission Student', 'F', '2001-05-05', '+996 999 000 001', NULL, 1, CURRENT_DATE);
    RAISE NOTICE 'OK - manager registered a student';
    RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'undo test insert';
EXCEPTION
    WHEN insufficient_privilege THEN RAISE NOTICE 'manager blocked: %', SQLERRM;
    WHEN raise_exception       THEN NULL;     -- test row is rolled back
END $$;

DO $$ BEGIN
    SET LOCAL ROLE manager_aigerim;
    DELETE FROM payments WHERE payment_id = 1;
    RAISE NOTICE 'manager deleted a payment (should NOT happen)';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'OK - manager blocked from DELETE: %', SQLERRM;
END $$;


-- ---------------------------------------------------------------------
-- PART 5. Overview: which role can do what
-- ---------------------------------------------------------------------
RESET ROLE;   -- back to postgres (pgAdmin runs the whole file as one transaction)
SELECT grantee AS role, table_name,
       STRING_AGG(privilege_type, ', ' ORDER BY privilege_type) AS privileges
FROM information_schema.role_table_grants
WHERE grantee IN ('engrank_admin','center_manager','teacher_role','analyst_role')
GROUP BY grantee, table_name
ORDER BY grantee, table_name;
