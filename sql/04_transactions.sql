-- =====================================================================
-- EngRank Bishkek - 04_transactions.sql
-- Transactions demo: enrolling a student = 2 inserts that must succeed
-- or fail TOGETHER (enrollment + payment).
-- Run after 01-03. Each part can also be run on its own.
-- =====================================================================


-- ---------------------------------------------------------------------
-- PART 1. A procedure that enrolls a student inside one transaction.
--   1) lock the group row (FOR UPDATE) so two people can't take the
--      last seat at the same time
--   2) check the group is not full
--   3) insert the enrollment
--   4) insert the payment
-- If any step fails, PostgreSQL rolls back EVERYTHING.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE enroll_student(
    p_student_id INT,
    p_group_id   INT,
    p_amount     NUMERIC,
    p_method     VARCHAR
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_capacity  INT;
    v_taken     INT;
    v_enroll_id INT;
BEGIN
    -- 1) lock the group
    SELECT max_students INTO v_capacity
    FROM class_groups
    WHERE group_id = p_group_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Group % does not exist', p_group_id;
    END IF;

    -- 2) check free seats (dropped students free their seat)
    SELECT COUNT(*) INTO v_taken
    FROM enrollments
    WHERE group_id = p_group_id AND status <> 'dropped';

    IF v_taken >= v_capacity THEN
        RAISE EXCEPTION 'Group % is full (% of % seats taken)', p_group_id, v_taken, v_capacity;
    END IF;

    -- 3) enrollment
    INSERT INTO enrollments (student_id, group_id, enroll_date, status)
    VALUES (p_student_id, p_group_id, CURRENT_DATE, 'active')
    RETURNING enrollment_id INTO v_enroll_id;

    -- 4) payment (CHECK amount > 0 will fail if amount is wrong)
    INSERT INTO payments (enrollment_id, amount_kgs, paid_at, method)
    VALUES (v_enroll_id, p_amount, CURRENT_DATE, p_method);

    RAISE NOTICE 'Student % enrolled in group % (enrollment %)', p_student_id, p_group_id, v_enroll_id;
END;
$$;


-- ---------------------------------------------------------------------
-- PART 2. SUCCESS case: enroll student 1500 into an upcoming group
--         that still has free seats  ->  COMMIT
-- ---------------------------------------------------------------------
-- groups that still have free seats:
SELECT g.group_id, g.group_code, g.start_date, g.max_students,
       COUNT(e.enrollment_id) FILTER (WHERE e.status <> 'dropped') AS taken
FROM class_groups g
LEFT JOIN enrollments e ON e.group_id = g.group_id
WHERE g.start_date > CURRENT_DATE
GROUP BY g.group_id
HAVING COUNT(e.enrollment_id) FILTER (WHERE e.status <> 'dropped') < g.max_students
ORDER BY g.start_date
LIMIT 5;

-- group 91 = "General English B1", starts 2027-01-09, 0 of 12 seats taken
-- (run this only once: a 2nd run fails because student 1500 is already in group 91)
BEGIN;
    CALL enroll_student(1500, 91, 11000, 'mbank');
COMMIT;

-- check: the new enrollment AND its payment both exist
SELECT e.enrollment_id, e.student_id, e.group_id, e.status, p.amount_kgs, p.method
FROM enrollments e
JOIN payments p ON p.enrollment_id = e.enrollment_id
WHERE e.student_id = 1500
ORDER BY e.enrollment_id DESC
LIMIT 1;


-- ---------------------------------------------------------------------
-- PART 3. FAILURE case: the group is full  ->  error  ->  ROLLBACK.
--         Nothing is saved: no enrollment and no payment.
--         (wrapped in DO ... EXCEPTION so the file keeps running)
-- ---------------------------------------------------------------------
DO $$
DECLARE
    v_full_group INT;
    v_before     INT;
    v_after      INT;
BEGIN
    -- find a group that is already full
    SELECT g.group_id INTO v_full_group
    FROM class_groups g
    JOIN enrollments e ON e.group_id = g.group_id AND e.status <> 'dropped'
    GROUP BY g.group_id
    HAVING COUNT(*) >= g.max_students
    LIMIT 1;

    SELECT COUNT(*) INTO v_before FROM enrollments;

    BEGIN
        CALL enroll_student(1499, v_full_group, 9000, 'cash');
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'ROLLBACK happened: %', SQLERRM;
    END;

    SELECT COUNT(*) INTO v_after FROM enrollments;
    RAISE NOTICE 'Enrollments before: %, after: %  -> nothing was saved', v_before, v_after;
END $$;


-- ---------------------------------------------------------------------
-- PART 4. FAILURE in the 2nd step: the enrollment insert works, but the
--         payment is invalid (amount = 0 breaks CHECK amount_kgs > 0).
--         The enrollment from step 3 is ALSO undone -> atomicity (the A in ACID).
-- ---------------------------------------------------------------------
DO $$
DECLARE
    v_before INT;
    v_after  INT;
BEGIN
    SELECT COUNT(*) INTO v_before FROM enrollments;
    BEGIN
        -- group 155 = "Business English Pro", has free seats
        CALL enroll_student(1498, 155, 0, 'card');   -- invalid amount = 0
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'ROLLBACK happened: %', SQLERRM;
    END;
    SELECT COUNT(*) INTO v_after FROM enrollments;
    RAISE NOTICE 'Enrollments before: %, after: %  -> enrollment was undone too', v_before, v_after;
END $$;


-- ---------------------------------------------------------------------
-- PART 5. Manual ROLLBACK: a mistake is made, then cancelled.
-- ---------------------------------------------------------------------
BEGIN;
    UPDATE courses SET price_kgs = price_kgs * 10;      -- mistake: all prices x10
    SELECT title, price_kgs FROM courses ORDER BY course_id LIMIT 3;
ROLLBACK;                                               -- undo the mistake

SELECT title, price_kgs FROM courses ORDER BY course_id LIMIT 3;   -- prices are back


-- ---------------------------------------------------------------------
-- PART 6. SAVEPOINT: keep the first change, undo only the second one.
--         A student completes a course and leaves a review,
--         but the review has a mistake -> roll back only the review.
-- ---------------------------------------------------------------------
BEGIN;
    -- change 1: mark an active enrollment as completed (kept)
    UPDATE enrollments SET status = 'completed'
    WHERE enrollment_id = (SELECT MIN(e.enrollment_id) FROM enrollments e
                           JOIN class_groups g ON g.group_id = e.group_id
                           WHERE e.status = 'active' AND g.end_date < CURRENT_DATE + 60);

    SAVEPOINT before_review;

    -- change 2: a review with wrong ratings (all 1s by mistake)
    INSERT INTO reviews (enrollment_id, teaching_rating, materials_rating, value_rating, comment, review_date)
    SELECT MIN(e.enrollment_id), 1, 1, 1, 'Wrong review, entered by mistake', CURRENT_DATE
    FROM enrollments e
    WHERE e.status = 'completed'
      AND NOT EXISTS (SELECT 1 FROM reviews r WHERE r.enrollment_id = e.enrollment_id);

    ROLLBACK TO SAVEPOINT before_review;   -- undo only the review
COMMIT;                                    -- the status change is saved

SELECT COUNT(*) AS wrong_reviews_saved      -- should be 0
FROM reviews WHERE comment = 'Wrong review, entered by mistake';
