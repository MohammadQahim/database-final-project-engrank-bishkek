-- =====================================================================
-- EngRank Bishkek - tests/validation.sql
-- Checks that the database itself refuses bad data.
-- Every test tries something that must FAIL (or must happen automatically)
-- and prints TEST n PASSED / FAILED in the Messages tab.
-- Everything runs inside one transaction that is ROLLED BACK at the end,
-- so the tests never change your data.
-- Run after 01-08.
-- =====================================================================
BEGIN;

CREATE OR REPLACE FUNCTION pg_temp.expect_error(p_test INT, p_name TEXT, p_sql TEXT)
RETURNS VOID LANGUAGE plpgsql AS $$
BEGIN
    BEGIN
        EXECUTE p_sql;
        RAISE NOTICE 'TEST % FAILED  - % (the database accepted it)', p_test, p_name;
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'TEST % PASSED  - % -> %', p_test, p_name, SQLERRM;
    END;
END $$;

-- ---------------------------------------------------------------- integrity rules
SELECT pg_temp.expect_error(1,  'duplicate center name',
  $q$INSERT INTO centers (district_id, name, address, phone, opened_date)
     VALUES (1, 'Manas Language Institute', 'x', 'x', '2020-01-01')$q$);

SELECT pg_temp.expect_error(2,  'review rating 6 stars',
  $q$UPDATE reviews SET teaching_rating = 6 WHERE review_id = 1$q$);

SELECT pg_temp.expect_error(3,  'exam score 150',
  $q$UPDATE exam_results SET score = 150 WHERE result_id = 1$q$);

SELECT pg_temp.expect_error(4,  'group ends before it starts',
  $q$UPDATE class_groups SET end_date = start_date - 1 WHERE group_id = 1$q$);

SELECT pg_temp.expect_error(5,  'group with 50 seats',
  $q$UPDATE class_groups SET max_students = 50 WHERE group_id = 1$q$);

SELECT pg_temp.expect_error(6,  'same student twice in one group',
  $q$INSERT INTO enrollments (student_id, group_id, enroll_date, status)
     SELECT student_id, group_id, enroll_date, 'active' FROM enrollments WHERE enrollment_id = 1$q$);

SELECT pg_temp.expect_error(7,  'enrollment for a student that does not exist (FK)',
  $q$INSERT INTO enrollments (student_id, group_id, enroll_date, status) VALUES (999999999, 1, CURRENT_DATE, 'active')$q$);

SELECT pg_temp.expect_error(8,  'payment of 0 KGS',
  $q$INSERT INTO payments (enrollment_id, amount_kgs, paid_at, method) VALUES (1, 0, CURRENT_DATE, 'cash')$q$);

SELECT pg_temp.expect_error(9,  'unknown enrollment status',
  $q$UPDATE enrollments SET status = 'paused' WHERE enrollment_id = 1$q$);

SELECT pg_temp.expect_error(10, 'deleting a center that has teachers (FK RESTRICT)',
  $q$DELETE FROM centers WHERE center_id = 1$q$);

SELECT pg_temp.expect_error(11, 'website account with an invalid email',
  $q$INSERT INTO app_users (email, full_name, password_hash, role) VALUES ('not-an-email', 'x', 'x', 'admin')$q$);

SELECT pg_temp.expect_error(12, 'student account not linked to a student',
  $q$INSERT INTO app_users (email, full_name, password_hash, role) VALUES ('a@b.kg', 'x', 'x', 'student')$q$);

SELECT pg_temp.expect_error(13, 'sign-up with a 3-character password',
  $q$SELECT register_user('new@mail.kg', 'New', '123', '+996 000 000 001', 'F', '2000-01-01', 1)$q$);

DO $$
DECLARE v_user INT; v_future INT; v_full INT;
BEGIN
    SELECT user_id INTO v_user FROM app_users WHERE role = 'student' ORDER BY user_id LIMIT 1;
    SELECT group_id INTO v_future FROM class_groups WHERE start_date > CURRENT_DATE LIMIT 1;
    SELECT g.group_id INTO v_full FROM class_groups g
    JOIN enrollments e ON e.group_id = g.group_id AND e.status <> 'dropped'
    GROUP BY g.group_id HAVING COUNT(*) >= g.max_students LIMIT 1;

    PERFORM pg_temp.expect_error(14, 'preferences with an unknown format "hybrid"',
        format($q$CALL save_preferences(%s, 'General English', 'evening', 'hybrid', 'any', NULL, 10000)$q$, v_user));
    PERFORM pg_temp.expect_error(15, 'review of a course that has not ended yet',
        format($q$CALL submit_site_review(%s, %s, 5, 5, 5, NULL, 'x')$q$, v_user, v_future));
    PERFORM pg_temp.expect_error(16, 'enrolling into a full group (transaction rolls back)',
        format($q$CALL enroll_student(1499, %s, 9000, 'cash')$q$, v_full));
END $$;

-- ---------------------------------------------------------------- automatic behaviour (triggers)
DO $$
DECLARE v_before INT; v_after INT;
BEGIN
    SELECT COUNT(*) INTO v_before FROM course_price_history;
    UPDATE courses SET price_kgs = price_kgs + 500 WHERE course_id = 1;
    SELECT COUNT(*) INTO v_after FROM course_price_history;
    IF v_after = v_before + 1 THEN RAISE NOTICE 'TEST 17 PASSED  - fee change saved in history by trigger';
    ELSE RAISE NOTICE 'TEST 17 FAILED  - fee change was not logged'; END IF;
END $$;

DO $$
DECLARE v_slot TEXT;
BEGIN
    UPDATE class_groups SET schedule = 'Tue/Thu 19:00' WHERE group_id = 1 RETURNING time_slot INTO v_slot;
    IF v_slot = 'evening' THEN RAISE NOTICE 'TEST 18 PASSED  - time slot set to "evening" by trigger';
    ELSE RAISE NOTICE 'TEST 18 FAILED  - time slot is %', v_slot; END IF;
END $$;

-- ---------------------------------------------------------------- consistency of the data
DO $$
DECLARE n INT;
BEGIN
    SELECT COUNT(*) INTO n FROM (
        SELECT g.group_id FROM class_groups g JOIN enrollments e ON e.group_id = g.group_id
        WHERE e.status <> 'dropped' GROUP BY g.group_id, g.max_students HAVING COUNT(*) > g.max_students) s;
    RAISE NOTICE 'CHECK 1 %  - groups over capacity: %', CASE WHEN n = 0 THEN 'PASSED' ELSE 'FAILED' END, n;

    SELECT COUNT(*) INTO n FROM exam_results x JOIN enrollments e ON e.enrollment_id = x.enrollment_id
    WHERE e.status <> 'completed';
    RAISE NOTICE 'CHECK 2 %  - exam results for unfinished enrollments: %', CASE WHEN n = 0 THEN 'PASSED' ELSE 'FAILED' END, n;

    SELECT COUNT(*) INTO n FROM students s JOIN enrollments e ON e.student_id = s.student_id
    WHERE s.registered_at > e.enroll_date;
    RAISE NOTICE 'CHECK 3 %  - students enrolled before they registered: %', CASE WHEN n = 0 THEN 'PASSED' ELSE 'FAILED' END, n;
END $$;

ROLLBACK;   -- nothing above is kept
