-- =====================================================================
-- EngRank Bishkek - 08_student_features.sql
-- What students can DO on the website:
--   1. Take a level test (12 questions)        -> get a CEFR level
--   2. Save study preferences                  -> time, online/offline,
--                                                 native/local teacher,
--                                                 district, budget, goal
--   3. Get recommended course options          -> recommend_courses()
--   4. Submit a review  -> admin approves      -> changes the ranking
--   5. Report wrong information                -> admin resolves
--   6. Ask a question about a center           -> admin answers
--   7. See their level progress over time
-- Run after 07_web_app.sql. Safe to run again (if you re-run 07, re-run 08 too).
-- =====================================================================


-- ---------------------------------------------------------------------
-- PART 0. Clean up (so the file can be run again)
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS test_answers, test_attempts, test_questions, student_preferences,
                     site_reviews, info_reports, center_questions CASCADE;


-- ---------------------------------------------------------------------
-- PART 1. New details needed for recommendations
-- ---------------------------------------------------------------------

-- 1.1 Teachers: native English speaker or local teacher
ALTER TABLE teachers ADD COLUMN IF NOT EXISTS is_native BOOLEAN NOT NULL DEFAULT FALSE;

-- every 5th teacher is a native speaker (fictional names, emails updated to match)
UPDATE teachers t
SET is_native = TRUE,
    full_name = n.name,
    email     = LOWER(REPLACE(n.name, ' ', '.')) || '@' || SPLIT_PART(t.email, '@', 2)
FROM (SELECT * FROM (VALUES (5,'James Carter'), (10,'Emily Watson'), (15,'Michael Brown'),
                            (20,'Sarah Mitchell'), (25,'David Clarke'), (30,'Laura Bennett'),
                            (35,'Daniel Hughes'), (40,'Olivia Turner')) v(teacher_id, name)) n
WHERE t.teacher_id = n.teacher_id AND t.is_native = FALSE;

-- 1.2 Groups: online or offline, and a time slot
ALTER TABLE class_groups ADD COLUMN IF NOT EXISTS format    VARCHAR(7) NOT NULL DEFAULT 'offline';
ALTER TABLE class_groups ADD COLUMN IF NOT EXISTS time_slot VARCHAR(9);
ALTER TABLE class_groups DROP CONSTRAINT IF EXISTS chk_group_format;
ALTER TABLE class_groups ADD  CONSTRAINT chk_group_format CHECK (format IN ('offline','online'));

-- time slot is worked out from the schedule text, e.g. 'Mon/Wed/Fri 18:30' -> evening
CREATE OR REPLACE FUNCTION schedule_time_slot(p_schedule TEXT)
RETURNS VARCHAR
LANGUAGE sql IMMUTABLE
AS $$
    SELECT CASE
        WHEN p_schedule LIKE 'Sat/Sun%' THEN 'weekend'
        WHEN SUBSTRING(p_schedule FROM '(\d{1,2}):')::INT < 12 THEN 'morning'
        WHEN SUBSTRING(p_schedule FROM '(\d{1,2}):')::INT < 17 THEN 'afternoon'
        ELSE 'evening'
    END;
$$;

-- trigger: time_slot is always filled in automatically, the admin never types it
CREATE OR REPLACE FUNCTION set_time_slot()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    NEW.time_slot := schedule_time_slot(NEW.schedule);
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_group_time_slot ON class_groups;
CREATE TRIGGER trg_group_time_slot
BEFORE INSERT OR UPDATE OF schedule ON class_groups
FOR EACH ROW EXECUTE FUNCTION set_time_slot();

UPDATE class_groups SET schedule = schedule WHERE time_slot IS NULL;   -- fills existing rows
UPDATE class_groups SET format = 'online' WHERE group_id % 4 = 0 AND format = 'offline'
                                            AND group_code NOT LIKE 'UP-%';
ALTER TABLE class_groups ALTER COLUMN time_slot SET NOT NULL;
ALTER TABLE class_groups DROP CONSTRAINT IF EXISTS chk_group_time_slot;
ALTER TABLE class_groups ADD  CONSTRAINT chk_group_time_slot
      CHECK (time_slot IN ('morning','afternoon','evening','weekend'));

-- 1.3 Upcoming groups (dates relative to TODAY, so there are always options).
--     4 groups for every course. Added only once.
DO $$
DECLARE v_course RECORD; v_center INT; v_teacher INT; i INT;
BEGIN
    IF EXISTS (SELECT 1 FROM class_groups WHERE group_code LIKE 'UP-%') THEN
        RETURN;
    END IF;
    PERFORM setseed(0.2026);
    FOR v_course IN SELECT course_id, duration_weeks FROM courses ORDER BY course_id LOOP
        FOR i IN 1..4 LOOP
            SELECT center_id INTO v_center FROM centers ORDER BY random() LIMIT 1;
            -- if the center has a native teacher, use them for about half of its new groups
            SELECT teacher_id INTO v_teacher FROM teachers WHERE center_id = v_center
            ORDER BY (is_native AND random() < 0.5) DESC, random() LIMIT 1;
            INSERT INTO class_groups (course_id, center_id, teacher_id, group_code, start_date, end_date,
                                      schedule, max_students, format)
            VALUES (v_course.course_id, v_center, v_teacher,
                    'UP-' || v_course.course_id || '-' || i,
                    CURRENT_DATE + 10 + floor(random() * 60)::INT,
                    CURRENT_DATE + 10 + floor(random() * 60)::INT + v_course.duration_weeks * 7,
                    (ARRAY['Mon/Wed/Fri 09:00','Tue/Thu 10:30','Mon/Wed/Fri 15:00','Tue/Thu/Sat 16:00',
                           'Mon/Wed/Fri 18:30','Tue/Thu 19:00','Sat/Sun 11:00'])[1 + floor(random() * 7)::INT],
                    (ARRAY[8, 10, 12, 15])[1 + floor(random() * 4)::INT],
                    CASE WHEN random() < 0.35 THEN 'online' ELSE 'offline' END);
        END LOOP;
    END LOOP;
    -- fix end dates that were drawn with a different random start
    UPDATE class_groups g SET end_date = g.start_date + c.duration_weeks * 7
    FROM courses c WHERE c.course_id = g.course_id AND g.group_code LIKE 'UP-%';
END $$;


-- ---------------------------------------------------------------------
-- PART 2. Level test
-- ---------------------------------------------------------------------
CREATE TABLE test_questions (
    question_id  SERIAL PRIMARY KEY,
    level_id     INT  NOT NULL REFERENCES levels(level_id),
    question     TEXT NOT NULL,
    option_a     TEXT NOT NULL,
    option_b     TEXT NOT NULL,
    option_c     TEXT NOT NULL,
    option_d     TEXT NOT NULL,
    correct      CHAR(1) NOT NULL CHECK (correct IN ('a','b','c','d'))
);

CREATE TABLE test_attempts (
    attempt_id   SERIAL PRIMARY KEY,
    user_id      INT NOT NULL REFERENCES app_users(user_id) ON DELETE CASCADE,
    taken_at     TIMESTAMP NOT NULL DEFAULT NOW(),
    score        INT NOT NULL CHECK (score BETWEEN 0 AND 12),
    level_id     INT NOT NULL REFERENCES levels(level_id)
);

CREATE TABLE test_answers (
    attempt_id   INT NOT NULL REFERENCES test_attempts(attempt_id) ON DELETE CASCADE,
    question_id  INT NOT NULL REFERENCES test_questions(question_id),
    chosen       CHAR(1) CHECK (chosen IN ('a','b','c','d')),
    is_correct   BOOLEAN NOT NULL,
    PRIMARY KEY (attempt_id, question_id)
);

-- 12 questions, 2 per level (A1 .. C2)
INSERT INTO test_questions (level_id, question, option_a, option_b, option_c, option_d, correct) VALUES
 (1, 'She ___ a student.',                                   'is', 'are', 'am', 'be', 'a'),
 (1, 'I have two ___.',                                      'cat', 'a cats', 'cats', 'cates', 'c'),
 (2, 'Yesterday we ___ to the park.',                        'go', 'goes', 'gone', 'went', 'd'),
 (2, 'There isn''t ___ milk in the fridge.',                 'some', 'any', 'many', 'a', 'b'),
 (3, 'If it rains tomorrow, we ___ at home.',                'will stay', 'stay', 'stayed', 'would stayed', 'a'),
 (3, 'I have lived in Bishkek ___ 2019.',                    'for', 'from', 'since', 'during', 'c'),
 (4, 'By the time we arrived, the film ___.',                'started', 'has started', 'was starting', 'had started', 'd'),
 (4, 'She suggested ___ a taxi.',                            'to take', 'taking', 'take', 'took', 'b'),
 (5, 'Hardly ___ the station when the train left.',          'I had reached', 'I reached', 'had I reached', 'did I reached', 'c'),
 (5, 'The new policy will ___ affect small businesses.',     'adversely', 'adverse', 'adversity', 'adversary', 'a'),
 (6, 'Not until much later ___ how serious it was.',         'we realised', 'realised we', 'we did realise', 'did we realise', 'd'),
 (6, 'Which word is closest in meaning to "ubiquitous"?',    'rare', 'found everywhere', 'very old', 'fragile', 'b');

-- Grade a test inside the database: answers are compared with the correct ones,
-- the attempt and every answer are saved, and the level is returned.
CREATE OR REPLACE FUNCTION submit_level_test(p_user_id INT, p_question_ids INT[], p_answers TEXT[])
RETURNS TABLE (score INT, level_code VARCHAR)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE v_score INT; v_level INT; v_attempt INT;
BEGIN
    SELECT COUNT(*) FILTER (WHERE q.correct = a.chosen) INTO v_score
    FROM UNNEST(p_question_ids, p_answers) AS a(question_id, chosen)
    JOIN test_questions q ON q.question_id = a.question_id;

    v_level := CASE WHEN v_score <= 2 THEN 1 WHEN v_score <= 4 THEN 2 WHEN v_score <= 6 THEN 3
                    WHEN v_score <= 8 THEN 4 WHEN v_score <= 10 THEN 5 ELSE 6 END;

    INSERT INTO test_attempts (user_id, score, level_id)
    VALUES (p_user_id, v_score, v_level)
    RETURNING attempt_id INTO v_attempt;

    INSERT INTO test_answers (attempt_id, question_id, chosen, is_correct)
    SELECT v_attempt, a.question_id, NULLIF(a.chosen, ''), q.correct = a.chosen
    FROM UNNEST(p_question_ids, p_answers) AS a(question_id, chosen)
    JOIN test_questions q ON q.question_id = a.question_id;

    RETURN QUERY SELECT v_score, l.code FROM levels l WHERE l.level_id = v_level;
END;
$$;


-- ---------------------------------------------------------------------
-- PART 3. Study preferences (one row per student, updated with UPSERT)
-- ---------------------------------------------------------------------
CREATE TABLE student_preferences (
    user_id      INT PRIMARY KEY REFERENCES app_users(user_id) ON DELETE CASCADE,
    goal         VARCHAR(30) NOT NULL
                 CHECK (goal IN ('General English','IELTS Preparation','Kids English',
                                 'Business English','Speaking Club','TOEFL Preparation')),
    time_slot    VARCHAR(9)  NOT NULL CHECK (time_slot IN ('morning','afternoon','evening','weekend','any')),
    format       VARCHAR(7)  NOT NULL CHECK (format IN ('offline','online','any')),
    teacher_type VARCHAR(6)  NOT NULL CHECK (teacher_type IN ('native','local','any')),
    district_id  INT REFERENCES districts(district_id),          -- NULL = any district
    max_budget   NUMERIC(10,2) NOT NULL CHECK (max_budget > 0),
    updated_at   TIMESTAMP NOT NULL DEFAULT NOW()
);

CREATE OR REPLACE PROCEDURE save_preferences(p_user_id INT, p_goal TEXT, p_time_slot TEXT, p_format TEXT,
                                             p_teacher_type TEXT, p_district_id INT, p_max_budget NUMERIC)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
    INSERT INTO student_preferences (user_id, goal, time_slot, format, teacher_type, district_id, max_budget)
    VALUES (p_user_id, p_goal, p_time_slot, p_format, p_teacher_type, p_district_id, p_max_budget)
    ON CONFLICT (user_id) DO UPDATE
       SET goal = EXCLUDED.goal, time_slot = EXCLUDED.time_slot, format = EXCLUDED.format,
           teacher_type = EXCLUDED.teacher_type, district_id = EXCLUDED.district_id,
           max_budget = EXCLUDED.max_budget, updated_at = NOW();
$$;


-- ---------------------------------------------------------------------
-- PART 4. Recommendations
-- Upcoming groups of the student's goal, at their level (or one level
-- below/above), scored by how well they match the preferences
-- (max 80 points) + half of the center's quality score.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION recommend_courses(p_user_id INT, p_limit INT DEFAULT 6)
RETURNS TABLE (group_id INT, center_id INT, center VARCHAR, district VARCHAR, course VARCHAR,
               level VARCHAR, teacher VARCHAR, is_native BOOLEAN, format VARCHAR, time_slot VARCHAR,
               schedule VARCHAR, start_date DATE, price_kgs NUMERIC, quality_score NUMERIC,
               match_pct INT, total_score NUMERIC, not_matched TEXT)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
#variable_conflict use_column
DECLARE v_level INT; p student_preferences%ROWTYPE;
BEGIN
    SELECT a.level_id INTO v_level FROM test_attempts a
    WHERE a.user_id = p_user_id ORDER BY a.taken_at DESC, a.attempt_id DESC LIMIT 1;
    IF v_level IS NULL THEN
        RAISE EXCEPTION 'Take the level test first';
    END IF;
    SELECT * INTO p FROM student_preferences sp WHERE sp.user_id = p_user_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Save your study preferences first';
    END IF;

    RETURN QUERY
    WITH cand AS (
        SELECT g.group_id, c.center_id, c.name AS center, d.name AS district, co.title AS course,
               l.code AS level, t.full_name AS teacher, t.is_native, g.format, g.time_slot, g.schedule,
               g.start_date, co.price_kgs, COALESCE(q.quality_score, 50) AS quality_score,
               co.level_id - v_level AS level_diff,
               (p.format = 'any' OR g.format = p.format)                                AS ok_format,
               (p.time_slot = 'any' OR g.time_slot = p.time_slot)                       AS ok_time,
               (p.teacher_type = 'any' OR (p.teacher_type = 'native') = t.is_native)    AS ok_teacher,
               (p.district_id IS NULL OR g.format = 'online' OR c.district_id = p.district_id) AS ok_district,
               (co.price_kgs <= p.max_budget)                                           AS ok_budget
        FROM class_groups g
        JOIN courses co  ON co.course_id  = g.course_id
        JOIN levels l    ON l.level_id    = co.level_id
        JOIN centers c   ON c.center_id   = g.center_id
        JOIN districts d ON d.district_id = c.district_id
        JOIN teachers t  ON t.teacher_id  = g.teacher_id
        LEFT JOIN center_quality q ON q.center_id = c.center_id
        WHERE g.start_date > CURRENT_DATE
          AND co.course_type = p.goal
          AND co.level_id BETWEEN v_level - 1 AND v_level + 1
    ), scored AS (
        SELECT cand.*,
               CASE level_diff WHEN 0 THEN 20 WHEN 1 THEN 15 ELSE 5 END
             + CASE WHEN ok_format   THEN 15 ELSE 0 END
             + CASE WHEN ok_time     THEN 15 ELSE 0 END
             + CASE WHEN ok_teacher  THEN 10 ELSE 0 END
             + CASE WHEN ok_district THEN 10 ELSE 0 END
             + CASE WHEN ok_budget   THEN 10 ELSE 0 END AS points
        FROM cand
    )
    SELECT s.group_id, s.center_id, s.center, s.district, s.course, s.level, s.teacher, s.is_native,
           s.format, s.time_slot, s.schedule, s.start_date, s.price_kgs, s.quality_score,
           ROUND(100.0 * s.points / 80)::INT,
           ROUND(s.points + 0.5 * s.quality_score, 1),
           NULLIF(CONCAT_WS(', ',
               CASE WHEN s.level_diff = 1  THEN 'one level above yours' END,
               CASE WHEN s.level_diff = -1 THEN 'one level below yours' END,
               CASE WHEN NOT s.ok_format   THEN s.format END,
               CASE WHEN NOT s.ok_time     THEN s.time_slot END,
               CASE WHEN NOT s.ok_teacher  THEN CASE WHEN s.is_native THEN 'native teacher' ELSE 'local teacher' END END,
               CASE WHEN NOT s.ok_district THEN 'in ' || s.district END,
               CASE WHEN NOT s.ok_budget   THEN 'over budget by ' || TO_CHAR(s.price_kgs - p.max_budget, 'FM999G999') || ' KGS' END
           ), '')
    FROM scored s
    ORDER BY 16 DESC, s.start_date
    LIMIT p_limit;
END;
$$;


-- ---------------------------------------------------------------------
-- PART 5. Reviews from website users (admin approves first)
-- ---------------------------------------------------------------------
CREATE TABLE site_reviews (
    review_id    SERIAL PRIMARY KEY,
    user_id      INT NOT NULL REFERENCES app_users(user_id) ON DELETE CASCADE,
    group_id     INT NOT NULL REFERENCES class_groups(group_id),
    teaching     SMALLINT NOT NULL CHECK (teaching  BETWEEN 1 AND 5),
    materials    SMALLINT NOT NULL CHECK (materials BETWEEN 1 AND 5),
    value        SMALLINT NOT NULL CHECK (value     BETWEEN 1 AND 5),
    exam_score   INT CHECK (exam_score BETWEEN 0 AND 100),
    comment      TEXT,
    status       VARCHAR(8) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
    admin_note   TEXT,
    created_at   TIMESTAMP NOT NULL DEFAULT NOW(),
    decided_at   TIMESTAMP,
    UNIQUE (user_id, group_id)                    -- one review per course per person
);

CREATE OR REPLACE PROCEDURE submit_site_review(p_user_id INT, p_group_id INT, p_teaching INT, p_materials INT,
                                               p_value INT, p_exam_score INT, p_comment TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM class_groups WHERE group_id = p_group_id AND end_date <= CURRENT_DATE) THEN
        RAISE EXCEPTION 'You can only review a course that has already ended';
    END IF;
    INSERT INTO site_reviews (user_id, group_id, teaching, materials, value, exam_score, comment)
    VALUES (p_user_id, p_group_id, p_teaching, p_materials, p_value, p_exam_score, NULLIF(TRIM(p_comment), ''));
EXCEPTION WHEN unique_violation THEN
    RAISE EXCEPTION 'You have already reviewed this course';
END;
$$;

-- Approve = copy the review into the main tables in ONE transaction:
-- enrollment (completed) -> exam result -> review. The ranking views then include it.
CREATE OR REPLACE PROCEDURE approve_review(p_review_id INT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE r site_reviews%ROWTYPE; v_student INT; v_enrollment INT; v_end DATE; v_start DATE;
BEGIN
    SELECT * INTO r FROM site_reviews WHERE review_id = p_review_id FOR UPDATE;
    IF NOT FOUND OR r.status <> 'pending' THEN
        RAISE EXCEPTION 'Review % is not waiting for approval', p_review_id;
    END IF;
    SELECT student_id INTO v_student FROM app_users WHERE user_id = r.user_id;
    SELECT start_date, end_date INTO v_start, v_end FROM class_groups WHERE group_id = r.group_id;

    SELECT enrollment_id INTO v_enrollment FROM enrollments
    WHERE student_id = v_student AND group_id = r.group_id;
    IF v_enrollment IS NULL THEN
        INSERT INTO enrollments (student_id, group_id, enroll_date, status)
        VALUES (v_student, r.group_id, v_start - 7, 'completed')
        RETURNING enrollment_id INTO v_enrollment;
    ELSIF EXISTS (SELECT 1 FROM reviews WHERE enrollment_id = v_enrollment) THEN
        RAISE EXCEPTION 'This student already has a review for this course';
    END IF;

    IF r.exam_score IS NOT NULL AND NOT EXISTS (SELECT 1 FROM exam_results WHERE enrollment_id = v_enrollment) THEN
        INSERT INTO exam_results (enrollment_id, exam_date, score, passed)
        VALUES (v_enrollment, v_end, r.exam_score, r.exam_score >= 60);
    END IF;

    INSERT INTO reviews (enrollment_id, teaching_rating, materials_rating, value_rating, comment, review_date)
    VALUES (v_enrollment, r.teaching, r.materials, r.value, r.comment, CURRENT_DATE);

    UPDATE site_reviews SET status = 'approved', decided_at = NOW() WHERE review_id = p_review_id;
END;
$$;

CREATE OR REPLACE PROCEDURE reject_review(p_review_id INT, p_note TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    UPDATE site_reviews SET status = 'rejected', admin_note = NULLIF(TRIM(p_note), ''), decided_at = NOW()
    WHERE review_id = p_review_id AND status = 'pending';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review % is not waiting for approval', p_review_id;
    END IF;
END;
$$;


-- ---------------------------------------------------------------------
-- PART 6. Reports of wrong information + questions about centers
-- ---------------------------------------------------------------------
CREATE TABLE info_reports (
    report_id    SERIAL PRIMARY KEY,
    user_id      INT NOT NULL REFERENCES app_users(user_id) ON DELETE CASCADE,
    center_id    INT NOT NULL REFERENCES centers(center_id),
    topic        VARCHAR(10) NOT NULL CHECK (topic IN ('fee','address','phone','teacher','schedule','other')),
    message      TEXT NOT NULL CHECK (LENGTH(TRIM(message)) >= 5),
    status       VARCHAR(8) NOT NULL DEFAULT 'open' CHECK (status IN ('open','resolved')),
    admin_note   TEXT,
    created_at   TIMESTAMP NOT NULL DEFAULT NOW(),
    resolved_at  TIMESTAMP
);

CREATE TABLE center_questions (
    question_id  SERIAL PRIMARY KEY,
    user_id      INT NOT NULL REFERENCES app_users(user_id) ON DELETE CASCADE,
    center_id    INT NOT NULL REFERENCES centers(center_id),
    question     TEXT NOT NULL CHECK (LENGTH(TRIM(question)) >= 5),
    answer       TEXT,
    asked_at     TIMESTAMP NOT NULL DEFAULT NOW(),
    answered_at  TIMESTAMP,
    CHECK ((answer IS NULL) = (answered_at IS NULL))
);

CREATE OR REPLACE PROCEDURE submit_report(p_user_id INT, p_center_id INT, p_topic TEXT, p_message TEXT)
LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
    INSERT INTO info_reports (user_id, center_id, topic, message) VALUES (p_user_id, p_center_id, p_topic, p_message);
$$;

CREATE OR REPLACE PROCEDURE resolve_report(p_report_id INT, p_note TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    UPDATE info_reports SET status = 'resolved', admin_note = NULLIF(TRIM(p_note), ''), resolved_at = NOW()
    WHERE report_id = p_report_id AND status = 'open';
    IF NOT FOUND THEN RAISE EXCEPTION 'Report % is not open', p_report_id; END IF;
END;
$$;

CREATE OR REPLACE PROCEDURE ask_question(p_user_id INT, p_center_id INT, p_question TEXT)
LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
    INSERT INTO center_questions (user_id, center_id, question) VALUES (p_user_id, p_center_id, p_question);
$$;

CREATE OR REPLACE PROCEDURE answer_question(p_question_id INT, p_answer TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
    IF LENGTH(TRIM(COALESCE(p_answer, ''))) = 0 THEN RAISE EXCEPTION 'The answer is empty'; END IF;
    UPDATE center_questions SET answer = TRIM(p_answer), answered_at = NOW()
    WHERE question_id = p_question_id AND answer IS NULL;
    IF NOT FOUND THEN RAISE EXCEPTION 'Question % is already answered', p_question_id; END IF;
END;
$$;

-- Admin: open a new group (copied from the center's website)
DROP PROCEDURE IF EXISTS add_group(INT, INT, INT, DATE, TEXT, INT);
CREATE OR REPLACE PROCEDURE add_group(p_center_id INT, p_course_id INT, p_teacher_id INT,
                                      p_start DATE, p_schedule TEXT, p_max INT, p_format TEXT)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_weeks INT;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM teachers WHERE teacher_id = p_teacher_id AND center_id = p_center_id) THEN
        RAISE EXCEPTION 'This teacher does not work at this center';
    END IF;
    SELECT duration_weeks INTO v_weeks FROM courses WHERE course_id = p_course_id;
    INSERT INTO class_groups (course_id, center_id, teacher_id, group_code, start_date, end_date,
                              schedule, max_students, format)            -- time_slot: set by trigger
    VALUES (p_course_id, p_center_id, p_teacher_id, 'G-' || TO_CHAR(NOW(), 'YYMMDDHH24MISS'),
            p_start, p_start + v_weeks * 7, p_schedule, p_max, p_format);
END;
$$;


-- ---------------------------------------------------------------------
-- PART 7. Views for the website
-- ---------------------------------------------------------------------

-- 7.1 Level progress: each test with the change from the previous one (window function LAG)
CREATE OR REPLACE VIEW level_history AS
SELECT a.user_id, a.attempt_id, a.taken_at, a.score, l.code AS level,
       LAG(l.code) OVER (PARTITION BY a.user_id ORDER BY a.taken_at, a.attempt_id) AS previous_level,
       a.level_id - LAG(a.level_id) OVER (PARTITION BY a.user_id ORDER BY a.taken_at, a.attempt_id) AS change
FROM test_attempts a
JOIN levels l ON l.level_id = a.level_id;

-- 7.2 Upcoming groups of a center (shown on the center page)
CREATE OR REPLACE VIEW center_upcoming AS
SELECT g.center_id, g.group_id, co.title, l.code AS level, t.full_name AS teacher, t.is_native,
       g.format, g.time_slot, g.schedule, g.start_date, co.price_kgs
FROM class_groups g
JOIN courses co ON co.course_id = g.course_id
JOIN levels l   ON l.level_id   = co.level_id
JOIN teachers t ON t.teacher_id = g.teacher_id
WHERE g.start_date > CURRENT_DATE;

-- 7.3 Finished groups a student can review (per center)
CREATE OR REPLACE VIEW reviewable_groups AS
SELECT g.center_id, g.group_id, co.title, t.full_name AS teacher, g.start_date, g.end_date
FROM class_groups g
JOIN courses co ON co.course_id = g.course_id
JOIN teachers t ON t.teacher_id = g.teacher_id
WHERE g.end_date <= CURRENT_DATE AND g.end_date >= CURRENT_DATE - INTERVAL '2 years';

-- 7.4 Answered questions (public, no names)
CREATE OR REPLACE VIEW center_qa AS
SELECT center_id, question, answer, asked_at, answered_at
FROM center_questions WHERE answer IS NOT NULL;

-- 7.5 A user's own activity
CREATE OR REPLACE VIEW my_activity AS
SELECT r.user_id, 'Review' AS kind, c.name AS center, co.title AS about,
       r.status, r.admin_note AS reply, r.created_at
FROM site_reviews r
JOIN class_groups g ON g.group_id = r.group_id
JOIN centers c      ON c.center_id = g.center_id
JOIN courses co     ON co.course_id = g.course_id
UNION ALL
SELECT i.user_id, 'Report', c.name, i.topic || ': ' || i.message, i.status, i.admin_note, i.created_at
FROM info_reports i JOIN centers c ON c.center_id = i.center_id
UNION ALL
SELECT q.user_id, 'Question', c.name, q.question,
       CASE WHEN q.answer IS NULL THEN 'waiting' ELSE 'answered' END, q.answer, q.asked_at
FROM center_questions q JOIN centers c ON c.center_id = q.center_id;

-- 7.6 Admin work queue
CREATE OR REPLACE VIEW admin_pending_reviews AS
SELECT r.review_id, u.full_name AS student, u.email, c.name AS center, co.title AS course, g.end_date,
       r.teaching, r.materials, r.value, r.exam_score, r.comment, r.created_at
FROM site_reviews r
JOIN app_users u    ON u.user_id   = r.user_id
JOIN class_groups g ON g.group_id  = r.group_id
JOIN centers c      ON c.center_id = g.center_id
JOIN courses co     ON co.course_id = g.course_id
WHERE r.status = 'pending';

CREATE OR REPLACE VIEW admin_open_reports AS
SELECT i.report_id, u.full_name AS student, c.name AS center, i.topic, i.message, i.created_at
FROM info_reports i JOIN app_users u ON u.user_id = i.user_id JOIN centers c ON c.center_id = i.center_id
WHERE i.status = 'open';

CREATE OR REPLACE VIEW admin_open_questions AS
SELECT q.question_id, u.full_name AS student, c.name AS center, q.question, q.asked_at
FROM center_questions q JOIN app_users u ON u.user_id = q.user_id JOIN centers c ON c.center_id = q.center_id
WHERE q.answer IS NULL;

-- teachers view now also shows native / local
DROP VIEW IF EXISTS center_teachers;
CREATE VIEW center_teachers AS
SELECT t.center_id, t.teacher_id, t.full_name, t.qualification, t.is_native,
       EXTRACT(YEAR FROM AGE(CURRENT_DATE, t.hire_date))::INT AS years_at_center,
       COUNT(DISTINCT g.group_id) AS groups_taught,
       ROUND(AVG(x.score), 1)     AS avg_exam_score
FROM teachers t
LEFT JOIN class_groups g ON g.teacher_id = t.teacher_id
LEFT JOIN enrollments e  ON e.group_id   = g.group_id
LEFT JOIN exam_results x ON x.enrollment_id = e.enrollment_id
GROUP BY t.center_id, t.teacher_id, t.full_name, t.qualification, t.is_native, t.hire_date;


-- ---------------------------------------------------------------------
-- PART 8. Permissions for the two website users
-- ---------------------------------------------------------------------
GRANT SELECT ON level_history, center_upcoming, reviewable_groups, center_qa, my_activity,
                center_teachers, student_preferences
      TO web_app, web_admin;
GRANT SELECT (question_id, level_id, question, option_a, option_b, option_c, option_d)
      ON test_questions TO web_app, web_admin;                        -- NOT the correct answers

GRANT EXECUTE ON FUNCTION submit_level_test(INT, INT[], TEXT[]), recommend_courses(INT, INT) TO web_app, web_admin;
GRANT EXECUTE ON PROCEDURE save_preferences, submit_site_review, submit_report, ask_question TO web_app;

GRANT SELECT ON admin_pending_reviews, admin_open_reports, admin_open_questions TO web_admin;
GRANT EXECUTE ON PROCEDURE approve_review, reject_review, resolve_report, answer_question, add_group TO web_admin;
GRANT INSERT (center_id, full_name, email, qualification, hire_date, is_native) ON teachers TO web_admin;

REVOKE EXECUTE ON FUNCTION submit_level_test(INT, INT[], TEXT[]), recommend_courses(INT, INT) FROM PUBLIC;
REVOKE EXECUTE ON PROCEDURE save_preferences, submit_site_review, submit_report, ask_question,
                            approve_review, reject_review, resolve_report, answer_question, add_group FROM PUBLIC;


-- ---------------------------------------------------------------------
-- PART 9. Demo: the demo student takes the test twice, saves preferences
--         and gets recommendations
-- ---------------------------------------------------------------------
DO $$
DECLARE v_user INT; v_ids INT[];
BEGIN
    SELECT user_id INTO v_user FROM app_users WHERE email = 'student@mail.kg';
    SELECT ARRAY_AGG(question_id ORDER BY question_id) INTO v_ids FROM test_questions;
    -- 2 months ago: 4 correct -> A2
    PERFORM submit_level_test(v_user, v_ids, ARRAY['a','c','d','b','b','a','a','a','a','b','a','a']);
    UPDATE test_attempts SET taken_at = NOW() - INTERVAL '60 days' WHERE user_id = v_user;
    -- now: 6 correct -> B1
    PERFORM submit_level_test(v_user, v_ids, ARRAY['a','c','d','b','a','c','a','a','a','b','a','a']);
    CALL save_preferences(v_user, 'General English', 'evening', 'any', 'any', 2, 12000);
END $$;

SELECT level, previous_level, change FROM level_history ORDER BY taken_at;

SELECT course, center, level, format, time_slot, price_kgs, match_pct, total_score, not_matched
FROM recommend_courses((SELECT user_id FROM app_users WHERE email = 'student@mail.kg'));

-- the website user cannot read the correct answers
DO $$ BEGIN
    SET LOCAL ROLE web_app;
    PERFORM correct FROM test_questions;
    RAISE NOTICE 'web_app read the answers (should NOT happen)';
EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'OK - students cannot see the correct answers: %', SQLERRM;
END $$;
RESET ROLE;
