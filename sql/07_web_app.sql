-- =====================================================================
-- EngRank Bishkek - 07_web_app.sql
-- Database part of the local demo website (web/app.py).
--
-- How the website works:
--   * ADMIN = neutral editor. Collects data from the centers' websites
--     (centers, teachers, course fees) and from student surveys
--     (exam score + ratings) and enters it. Takes no side.
--   * STUDENTS sign up with their email (student features: 08_student_features.sql).
--   * Rankings are shown per 6-month period (e.g. "2026 H2").
--
-- Run after 01-06. Safe to run again.
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;          -- crypt() + gen_salt() for password hashing


-- ---------------------------------------------------------------------
-- PART 1. Website accounts
-- A student account is linked to a row in "students", so the student
-- can book seats and review courses under their own name.
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS app_users CASCADE;

CREATE TABLE app_users (
    user_id        SERIAL PRIMARY KEY,
    email          VARCHAR(100) NOT NULL UNIQUE,
    full_name      VARCHAR(100) NOT NULL,
    password_hash  TEXT         NOT NULL,                       -- bcrypt hash, never the password
    role           VARCHAR(10)  NOT NULL DEFAULT 'student'
                   CHECK (role IN ('student','admin')),
    student_id     INT UNIQUE REFERENCES students(student_id),
    created_at     TIMESTAMP    NOT NULL DEFAULT NOW(),
    CHECK (email LIKE '%_@_%._%'),
    CHECK ( (role = 'student' AND student_id IS NOT NULL)
         OR (role = 'admin'   AND student_id IS NULL) )
);

INSERT INTO app_users (email, full_name, password_hash, role, student_id) VALUES
    ('admin@engrank.kg', 'EngRank Editor', crypt('admin123', gen_salt('bf')), 'admin', NULL);

-- demo student account: linked to an existing adult student who finished a course
-- and has not reviewed it yet (so the "write a review" feature can be shown)
INSERT INTO app_users (email, full_name, password_hash, role, student_id)
SELECT 'student@mail.kg', s.full_name, crypt('student123', gen_salt('bf')), 'student', s.student_id
FROM students s
WHERE s.student_id = (
    SELECT MIN(e.student_id) FROM enrollments e
    LEFT JOIN reviews r ON r.enrollment_id = e.enrollment_id
    WHERE e.student_id BETWEEN 251 AND 1500 AND e.status = 'completed' AND r.review_id IS NULL);

SELECT email, role, student_id, LEFT(password_hash, 20) || '...' AS stored_hash FROM app_users;


-- 1.1 Sign up: creates the student AND the account in one transaction
DROP FUNCTION IF EXISTS register_user(TEXT, TEXT, TEXT);
CREATE OR REPLACE FUNCTION register_user(
    p_email TEXT, p_full_name TEXT, p_password TEXT,
    p_phone TEXT, p_gender CHAR(1), p_birth_date DATE, p_district_id INT)
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER                                   -- website can sign people up without table rights
SET search_path = public
AS $$
DECLARE v_student INT; v_user INT;
BEGIN
    IF LENGTH(p_password) < 6 THEN
        RAISE EXCEPTION 'Password must be at least 6 characters';
    END IF;
    IF EXISTS (SELECT 1 FROM app_users WHERE email = LOWER(TRIM(p_email))) THEN
        RAISE EXCEPTION 'An account with this email already exists';
    END IF;
    IF EXISTS (SELECT 1 FROM students WHERE phone = TRIM(p_phone)) THEN
        RAISE EXCEPTION 'This phone number is already registered';
    END IF;

    INSERT INTO students (full_name, gender, birth_date, phone, email, district_id, registered_at)
    VALUES (TRIM(p_full_name), p_gender, p_birth_date, TRIM(p_phone), LOWER(TRIM(p_email)), p_district_id, CURRENT_DATE)
    RETURNING student_id INTO v_student;

    INSERT INTO app_users (email, full_name, password_hash, role, student_id)
    VALUES (LOWER(TRIM(p_email)), TRIM(p_full_name), crypt(p_password, gen_salt('bf')), 'student', v_student)
    RETURNING user_id INTO v_user;
    RETURN v_user;
END;
$$;

-- 1.2 Log in: one row if email + password are correct, no rows if not
DROP FUNCTION IF EXISTS check_login(TEXT, TEXT);
CREATE FUNCTION check_login(p_email TEXT, p_password TEXT)
RETURNS TABLE (user_id INT, email VARCHAR, full_name VARCHAR, role VARCHAR, student_id INT)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT u.user_id, u.email, u.full_name, u.role, u.student_id
    FROM app_users u
    WHERE u.email = LOWER(TRIM(p_email))
      AND u.password_hash = crypt(p_password, u.password_hash);
$$;

SELECT * FROM check_login('student@mail.kg', 'student123');   -- 1 row  = OK
SELECT * FROM check_login('student@mail.kg', 'wrong');        -- 0 rows = failed


-- ---------------------------------------------------------------------
-- PART 2. Fee history: every fee change is saved automatically (trigger)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS course_price_history CASCADE;

CREATE TABLE course_price_history (
    history_id   SERIAL PRIMARY KEY,
    course_id    INT NOT NULL REFERENCES courses(course_id),
    old_price    NUMERIC(10,2) NOT NULL,
    new_price    NUMERIC(10,2) NOT NULL,
    changed_at   TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE OR REPLACE FUNCTION log_price_change()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO course_price_history (course_id, old_price, new_price)
    VALUES (OLD.course_id, OLD.price_kgs, NEW.price_kgs);
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_course_price ON courses;
CREATE TRIGGER trg_course_price
AFTER UPDATE OF price_kgs ON courses
FOR EACH ROW
WHEN (OLD.price_kgs IS DISTINCT FROM NEW.price_kgs)
EXECUTE FUNCTION log_price_change();


-- ---------------------------------------------------------------------
-- PART 3. Enter one survey response = 4 inserts in ONE transaction
--   student -> enrollment (completed) -> exam result -> review
-- If anything is wrong, nothing is saved.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE add_survey_response(
    p_group_id     INT,
    p_full_name    TEXT,
    p_gender       CHAR(1),
    p_birth_date   DATE,
    p_phone        TEXT,
    p_district_id  INT,
    p_score        INT,          -- NULL if the student did not take the final exam
    p_teaching     INT,
    p_materials    INT,
    p_value        INT,
    p_comment      TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER                 -- admin can add survey data ONLY through this procedure
SET search_path = public
AS $$
DECLARE
    v_end        DATE;
    v_start      DATE;
    v_student    INT;
    v_enrollment INT;
BEGIN
    SELECT start_date, end_date INTO v_start, v_end FROM class_groups WHERE group_id = p_group_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Group % does not exist', p_group_id;
    END IF;
    IF v_end > CURRENT_DATE THEN
        RAISE EXCEPTION 'This course ends on %, surveys are collected only after it ends', v_end;
    END IF;

    INSERT INTO students (full_name, gender, birth_date, phone, email, district_id, registered_at)
    VALUES (p_full_name, p_gender, p_birth_date, p_phone, NULL, p_district_id, v_start - 7)
    RETURNING student_id INTO v_student;

    INSERT INTO enrollments (student_id, group_id, enroll_date, status)
    VALUES (v_student, p_group_id, v_start - 7, 'completed')
    RETURNING enrollment_id INTO v_enrollment;

    IF p_score IS NOT NULL THEN
        INSERT INTO exam_results (enrollment_id, exam_date, score, passed)
        VALUES (v_enrollment, v_end, p_score, p_score >= 60);          -- CHECK 0-100
    END IF;

    INSERT INTO reviews (enrollment_id, teaching_rating, materials_rating, value_rating, comment, review_date)
    VALUES (v_enrollment, p_teaching, p_materials, p_value, NULLIF(TRIM(p_comment), ''), CURRENT_DATE);  -- CHECK 1-5
END;
$$;


-- ---------------------------------------------------------------------
-- PART 4. Views the website reads
-- ---------------------------------------------------------------------

-- 4.1 Ranking per 6-month period (period = when the course ended)
CREATE OR REPLACE VIEW center_quality_by_period AS
WITH base AS (
    SELECT g.center_id,
           EXTRACT(YEAR FROM g.end_date)::INT || ' H' ||
           CASE WHEN EXTRACT(MONTH FROM g.end_date) <= 6 THEN 1 ELSE 2 END AS period,
           e.status, x.score, x.passed,
           (r.teaching_rating + r.materials_rating + r.value_rating) / 3.0 AS rating
    FROM enrollments e
    JOIN class_groups g      ON g.group_id = e.group_id
    LEFT JOIN exam_results x ON x.enrollment_id = e.enrollment_id
    LEFT JOIN reviews r      ON r.enrollment_id = e.enrollment_id
    WHERE g.end_date <= CURRENT_DATE                       -- only finished courses
)
SELECT b.period, c.center_id, c.name AS center, d.name AS district,
       COUNT(b.score)                                        AS exams,
       ROUND(AVG(b.score), 1)                                AS avg_score,
       ROUND(AVG(b.rating), 2)                               AS avg_rating,
       ROUND(100 * AVG(CASE WHEN b.passed THEN 1.0 WHEN NOT b.passed THEN 0 END), 1) AS pass_rate_pct,
       ROUND(100 * AVG(CASE WHEN b.status = 'dropped' THEN 1.0 ELSE 0 END), 1)       AS dropout_pct,
       ROUND( 40 * AVG(b.score) / 100
            + 30 * AVG(b.rating) / 5
            + 20 * AVG(CASE WHEN b.passed THEN 1.0 WHEN NOT b.passed THEN 0 END)
            + 10 * (1 - AVG(CASE WHEN b.status = 'dropped' THEN 1.0 ELSE 0 END)), 1) AS quality_score
FROM base b
JOIN centers c   ON c.center_id   = b.center_id
JOIN districts d ON d.district_id = c.district_id
GROUP BY b.period, c.center_id, c.name, d.name
HAVING COUNT(b.score) >= 3;

-- 4.2 Best centers for each course type (all time)
CREATE OR REPLACE VIEW course_type_ranking AS
WITH e AS (
    SELECT g.center_id, co.course_type, en.enrollment_id, en.status
    FROM enrollments en
    JOIN class_groups g ON g.group_id  = en.group_id
    JOIN courses co     ON co.course_id = g.course_id
)
SELECT c.center_id, c.name AS center, e.course_type,
       COUNT(x.result_id)                                          AS exams,
       ROUND(AVG(x.score), 1)                                      AS avg_score,
       ROUND(AVG((r.teaching_rating + r.materials_rating + r.value_rating) / 3.0), 2) AS avg_rating,
       ROUND(100 * AVG(CASE WHEN x.passed THEN 1.0 WHEN NOT x.passed THEN 0 END), 1) AS pass_rate_pct,
       ROUND( 40 * AVG(x.score) / 100
            + 30 * AVG((r.teaching_rating + r.materials_rating + r.value_rating) / 3.0) / 5
            + 20 * AVG(CASE WHEN x.passed THEN 1.0 WHEN NOT x.passed THEN 0 END)
            + 10 * (1 - AVG(CASE WHEN e.status = 'dropped' THEN 1.0 ELSE 0 END)), 1) AS quality_score
FROM e
JOIN centers c           ON c.center_id = e.center_id
LEFT JOIN exam_results x ON x.enrollment_id = e.enrollment_id
LEFT JOIN reviews r      ON r.enrollment_id = e.enrollment_id
GROUP BY c.center_id, c.name, e.course_type
HAVING COUNT(x.result_id) >= 5;

-- 4.3 All courses with fees and how many centers offer them
CREATE OR REPLACE VIEW course_catalog AS
SELECT co.course_id, co.title, co.course_type, l.code AS level, co.duration_weeks, co.price_kgs,
       COUNT(DISTINCT g.center_id) AS centers_offering,
       (SELECT MAX(h.changed_at) FROM course_price_history h WHERE h.course_id = co.course_id) AS fee_changed_at
FROM courses co
JOIN levels l ON l.level_id = co.level_id
LEFT JOIN class_groups g ON g.course_id = co.course_id
GROUP BY co.course_id, co.title, co.course_type, l.code, co.duration_weeks, co.price_kgs;

-- 4.4 Courses a center offers
CREATE OR REPLACE VIEW center_courses AS
SELECT DISTINCT g.center_id, co.title, co.course_type, l.code AS level,
       co.duration_weeks, co.price_kgs
FROM class_groups g
JOIN courses co ON co.course_id = g.course_id
JOIN levels l   ON l.level_id   = co.level_id;

-- 4.5 Teachers of a center with their results (no emails shown)
DROP VIEW IF EXISTS center_teachers;
CREATE VIEW center_teachers AS
SELECT t.center_id, t.teacher_id, t.full_name, t.qualification,
       EXTRACT(YEAR FROM AGE(CURRENT_DATE, t.hire_date))::INT AS years_at_center,
       COUNT(DISTINCT g.group_id) AS groups_taught,
       ROUND(AVG(x.score), 1)     AS avg_exam_score
FROM teachers t
LEFT JOIN class_groups g ON g.teacher_id = t.teacher_id
LEFT JOIN enrollments e  ON e.group_id   = g.group_id
LEFT JOIN exam_results x ON x.enrollment_id = e.enrollment_id
GROUP BY t.center_id, t.teacher_id, t.full_name, t.qualification, t.hire_date;

-- 4.6 Reviews with course name (no student names - privacy)
CREATE OR REPLACE VIEW center_reviews AS
SELECT g.center_id, co.title AS course, r.teaching_rating, r.materials_rating,
       r.value_rating, r.comment, r.review_date
FROM reviews r
JOIN enrollments e  ON e.enrollment_id = r.enrollment_id
JOIN class_groups g ON g.group_id      = e.group_id
JOIN courses co     ON co.course_id    = g.course_id;

-- remove views from the earlier version of this file, if present
DROP VIEW IF EXISTS student_courses, center_revenue, open_groups, my_enrollments;
DROP PROCEDURE IF EXISTS reserve_seat, cancel_reservation, submit_review;


-- ---------------------------------------------------------------------
-- PART 5. Two database users for the website (least privilege)
--   web_app   : used for visitors and students  -> read + sign up + log in
--   web_admin : used when the admin is logged in -> also enter data
-- ---------------------------------------------------------------------
DO $$
DECLARE r RECORD;
BEGIN
    FOR r IN SELECT * FROM (VALUES ('web_app', 'WebApp#2026'), ('web_admin', 'WebAdmin#2026')) v(name, pass) LOOP
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = r.name) THEN
            EXECUTE format('DROP OWNED BY %I', r.name);      -- remove its old rights in THIS database
        ELSE
            EXECUTE format('CREATE ROLE %I LOGIN', r.name);
        END IF;
        EXECUTE format('ALTER ROLE %I WITH LOGIN PASSWORD %L', r.name, r.pass);
    END LOOP;
END $$;

DO $$ BEGIN
    EXECUTE format('GRANT CONNECT ON DATABASE %I TO web_app, web_admin', current_database());
END $$;
GRANT USAGE ON SCHEMA public TO web_app, web_admin;

-- read access (both)
GRANT SELECT ON center_quality, center_quality_by_period, course_type_ranking, course_catalog,
                center_courses, center_teachers, center_reviews,
                centers, districts, courses, levels, teachers, class_groups
      TO web_app, web_admin;

-- sign up / log in
REVOKE ALL ON FUNCTION register_user(TEXT, TEXT, TEXT, TEXT, CHAR, DATE, INT), check_login(TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION register_user(TEXT, TEXT, TEXT, TEXT, CHAR, DATE, INT), check_login(TEXT, TEXT) TO web_app, web_admin;


-- admin data entry
GRANT INSERT ON centers, teachers TO web_admin;
GRANT USAGE ON SEQUENCE centers_center_id_seq, teachers_teacher_id_seq TO web_admin;
GRANT UPDATE (price_kgs) ON courses TO web_admin;               -- only the fee column
GRANT SELECT ON course_price_history TO web_admin;
GRANT SELECT (user_id, email, full_name, role, created_at) ON app_users TO web_admin;  -- no hashes
REVOKE ALL ON PROCEDURE add_survey_response FROM PUBLIC;
GRANT EXECUTE ON PROCEDURE add_survey_response TO web_admin;


-- ---------------------------------------------------------------------
-- PART 6. Tests
-- ---------------------------------------------------------------------
DO $$ BEGIN
    SET LOCAL ROLE web_app;
    PERFORM password_hash FROM app_users;
    RAISE NOTICE 'web_app read hashes (should NOT happen)';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'OK - web_app cannot read app_users: %', SQLERRM;
END $$;

DO $$ BEGIN
    SET LOCAL ROLE web_app;
    UPDATE courses SET price_kgs = 1 WHERE course_id = 1;
    RAISE NOTICE 'web_app changed a fee (should NOT happen)';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'OK - students cannot change data: %', SQLERRM;
END $$;

DO $$ BEGIN
    SET LOCAL ROLE web_admin;
    UPDATE courses SET title = 'Hacked' WHERE course_id = 1;
    RAISE NOTICE 'web_admin changed a title (should NOT happen)';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'OK - admin can change only the fee column: %', SQLERRM;
END $$;
RESET ROLE;

SELECT period, COUNT(*) AS centers_ranked
FROM center_quality_by_period GROUP BY period ORDER BY period;
