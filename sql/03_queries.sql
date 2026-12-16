-- =====================================================================
-- EngRank Bishkek - 03_queries.sql
-- Part A: basic queries   Part B: advanced queries   Part C: final ranking
-- =====================================================================


-- ============================ PART A: BASIC ============================

-- A1. All centers with their district
SELECT c.center_id, c.name, d.name AS district, c.address, c.opened_date
FROM centers c
JOIN districts d ON d.district_id = c.district_id
ORDER BY c.name;

-- A2. All courses with level, sorted by price
SELECT co.title, co.course_type, l.code AS level, co.duration_weeks, co.price_kgs
FROM courses co
JOIN levels l ON l.level_id = co.level_id
ORDER BY co.price_kgs DESC;

-- A3. IELTS courses cheaper than 19 000 KGS
SELECT title, price_kgs
FROM courses
WHERE course_type = 'IELTS Preparation' AND price_kgs < 19000;

-- A4. Number of centers in each district
SELECT d.name AS district, COUNT(c.center_id) AS centers
FROM districts d
LEFT JOIN centers c ON c.district_id = d.district_id
GROUP BY d.name
ORDER BY centers DESC;

-- A5. Number of students by gender
SELECT gender, COUNT(*) AS students
FROM students
GROUP BY gender;

-- A6. Enrollments by status
SELECT status, COUNT(*) AS enrollments
FROM enrollments
GROUP BY status;

-- A7. Teachers with a CELTA or DELTA certificate
SELECT t.full_name, t.qualification, c.name AS center
FROM teachers t
JOIN centers c ON c.center_id = t.center_id
WHERE t.qualification IN ('CELTA', 'DELTA')
ORDER BY c.name, t.full_name;

-- A8. Groups starting in the next 30 days
SELECT g.group_code, co.title, c.name AS center, g.start_date, g.schedule
FROM class_groups g
JOIN courses co ON co.course_id = g.course_id
JOIN centers c  ON c.center_id  = g.center_id
WHERE g.start_date BETWEEN CURRENT_DATE AND CURRENT_DATE + 30
ORDER BY g.start_date;


-- =========================== PART B: ADVANCED ===========================

-- B1. Number of courses, groups and students per center
SELECT c.name AS center,
       COUNT(DISTINCT g.course_id)  AS courses_offered,
       COUNT(DISTINCT g.group_id)   AS groups,
       COUNT(DISTINCT e.student_id) AS students
FROM centers c
LEFT JOIN class_groups g ON g.center_id = c.center_id
LEFT JOIN enrollments  e ON e.group_id  = g.group_id
GROUP BY c.name
ORDER BY students DESC;

-- B2. Most popular course types (by enrollments)
SELECT co.course_type, COUNT(*) AS enrollments
FROM enrollments e
JOIN class_groups g ON g.group_id  = e.group_id
JOIN courses co     ON co.course_id = g.course_id
GROUP BY co.course_type
ORDER BY enrollments DESC;

-- B3. Average exam score and pass rate per course
SELECT co.title,
       COUNT(x.result_id)                                        AS exams,
       ROUND(AVG(x.score), 1)                                    AS avg_score,
       ROUND(100.0 * AVG(CASE WHEN x.passed THEN 1 ELSE 0 END), 1) AS pass_rate_pct
FROM exam_results x
JOIN enrollments e  ON e.enrollment_id = x.enrollment_id
JOIN class_groups g ON g.group_id      = e.group_id
JOIN courses co     ON co.course_id    = g.course_id
GROUP BY co.title
ORDER BY avg_score DESC;

-- B4. Dropout rate per center
SELECT c.name AS center,
       COUNT(*) AS enrollments,
       COUNT(*) FILTER (WHERE e.status = 'dropped') AS dropped,
       ROUND(100.0 * COUNT(*) FILTER (WHERE e.status = 'dropped') / COUNT(*), 1) AS dropout_pct
FROM enrollments e
JOIN class_groups g ON g.group_id = e.group_id
JOIN centers c      ON c.center_id = g.center_id
GROUP BY c.name
ORDER BY dropout_pct;

-- B5. Average student rating per center (3 rating categories)
SELECT c.name AS center,
       COUNT(r.review_id)                 AS reviews,
       ROUND(AVG(r.teaching_rating), 2)   AS teaching,
       ROUND(AVG(r.materials_rating), 2)  AS materials,
       ROUND(AVG(r.value_rating), 2)      AS value_for_money,
       ROUND(AVG((r.teaching_rating + r.materials_rating + r.value_rating) / 3.0), 2) AS overall
FROM reviews r
JOIN enrollments e  ON e.enrollment_id = r.enrollment_id
JOIN class_groups g ON g.group_id      = e.group_id
JOIN centers c      ON c.center_id     = g.center_id
GROUP BY c.name
ORDER BY overall DESC;

-- B6. Teacher ranking inside each center (window function RANK)
SELECT center, teacher, avg_score,
       RANK() OVER (PARTITION BY center ORDER BY avg_score DESC) AS rank_in_center
FROM (
    SELECT c.name AS center, t.full_name AS teacher, ROUND(AVG(x.score), 1) AS avg_score
    FROM exam_results x
    JOIN enrollments e  ON e.enrollment_id = x.enrollment_id
    JOIN class_groups g ON g.group_id      = e.group_id
    JOIN teachers t     ON t.teacher_id    = g.teacher_id
    JOIN centers c      ON c.center_id     = g.center_id
    GROUP BY c.name, t.full_name
) s
ORDER BY center, rank_in_center;

-- B7. Top 10 teachers in Bishkek by average exam score (min. 15 exams)
SELECT t.full_name, t.qualification, c.name AS center,
       COUNT(*) AS exams, ROUND(AVG(x.score), 1) AS avg_score
FROM exam_results x
JOIN enrollments e  ON e.enrollment_id = x.enrollment_id
JOIN class_groups g ON g.group_id      = e.group_id
JOIN teachers t     ON t.teacher_id    = g.teacher_id
JOIN centers c      ON c.center_id     = g.center_id
GROUP BY t.full_name, t.qualification, c.name
HAVING COUNT(*) >= 15
ORDER BY avg_score DESC
LIMIT 10;

-- B8. Do CELTA/DELTA teachers get better results? (by qualification)
SELECT t.qualification, COUNT(*) AS exams, ROUND(AVG(x.score), 1) AS avg_score
FROM exam_results x
JOIN enrollments e  ON e.enrollment_id = x.enrollment_id
JOIN class_groups g ON g.group_id      = e.group_id
JOIN teachers t     ON t.teacher_id    = g.teacher_id
GROUP BY t.qualification
ORDER BY avg_score DESC;

-- B9. Monthly enrollments and revenue in 2025 (CTE)
WITH monthly AS (
    SELECT DATE_TRUNC('month', p.paid_at)::date AS month,
           SUM(p.amount_kgs) AS revenue
    FROM payments p
    WHERE p.paid_at >= '2025-01-01' AND p.paid_at < '2026-01-01'
    GROUP BY 1
)
SELECT month, revenue,
       SUM(revenue) OVER (ORDER BY month) AS running_total
FROM monthly
ORDER BY month;

-- B10. Students who moved up a level (took a higher level after a lower one)
SELECT s.full_name,
       l1.code AS from_level, l2.code AS to_level
FROM enrollments e1
JOIN class_groups g1 ON g1.group_id = e1.group_id
JOIN courses c1      ON c1.course_id = g1.course_id
JOIN levels l1       ON l1.level_id = c1.level_id
JOIN enrollments e2  ON e2.student_id = e1.student_id AND e2.enroll_date > e1.enroll_date
JOIN class_groups g2 ON g2.group_id = e2.group_id
JOIN courses c2      ON c2.course_id = g2.course_id
JOIN levels l2       ON l2.level_id = c2.level_id
JOIN students s      ON s.student_id = e1.student_id
WHERE e1.status = 'completed' AND l2.level_id > l1.level_id
ORDER BY s.full_name;

-- B11. Students who live in one district but study in another (subquery)
SELECT d.name AS home_district, COUNT(*) AS study_elsewhere
FROM enrollments e
JOIN students s     ON s.student_id = e.student_id
JOIN class_groups g ON g.group_id   = e.group_id
JOIN districts d    ON d.district_id = s.district_id
WHERE s.district_id <> (SELECT c.district_id FROM centers c WHERE c.center_id = g.center_id)
GROUP BY d.name
ORDER BY study_elsewhere DESC;

-- B12. Unpaid balances: enrollments where paid < course price (not dropped)
SELECT s.full_name, co.title, co.price_kgs,
       SUM(p.amount_kgs) AS paid,
       co.price_kgs - SUM(p.amount_kgs) AS balance
FROM enrollments e
JOIN students s     ON s.student_id = e.student_id
JOIN class_groups g ON g.group_id   = e.group_id
JOIN courses co     ON co.course_id = g.course_id
JOIN payments p     ON p.enrollment_id = e.enrollment_id
WHERE e.status <> 'dropped'
GROUP BY s.full_name, co.title, co.price_kgs
HAVING SUM(p.amount_kgs) < co.price_kgs
ORDER BY balance DESC;


-- ======================= PART C: QUALITY RANKING =======================
-- A view that combines results and reviews into one quality score (0-100):
--   40% average exam score   (score / 100)
--   30% student rating       (rating / 5)
--   20% pass rate
--   10% retention            (1 - dropout rate)

CREATE OR REPLACE VIEW center_quality AS
WITH exams AS (
    SELECT g.center_id, AVG(x.score) AS avg_score,
           AVG(CASE WHEN x.passed THEN 1.0 ELSE 0 END) AS pass_rate
    FROM exam_results x
    JOIN enrollments e  ON e.enrollment_id = x.enrollment_id
    JOIN class_groups g ON g.group_id      = e.group_id
    GROUP BY g.center_id
), ratings AS (
    SELECT g.center_id,
           AVG((r.teaching_rating + r.materials_rating + r.value_rating) / 3.0) AS avg_rating
    FROM reviews r
    JOIN enrollments e  ON e.enrollment_id = r.enrollment_id
    JOIN class_groups g ON g.group_id      = e.group_id
    GROUP BY g.center_id
), drops AS (
    SELECT g.center_id,
           AVG(CASE WHEN e.status = 'dropped' THEN 1.0 ELSE 0 END) AS dropout_rate
    FROM enrollments e
    JOIN class_groups g ON g.group_id = e.group_id
    GROUP BY g.center_id
)
SELECT c.center_id, c.name AS center, d.name AS district,
       ROUND(ex.avg_score, 1)              AS avg_score,
       ROUND(ra.avg_rating, 2)             AS avg_rating,
       ROUND(100 * ex.pass_rate, 1)        AS pass_rate_pct,
       ROUND(100 * dr.dropout_rate, 1)     AS dropout_pct,
       ROUND( 40 * ex.avg_score / 100
            + 30 * ra.avg_rating / 5
            + 20 * ex.pass_rate
            + 10 * (1 - dr.dropout_rate), 1) AS quality_score
FROM centers c
JOIN districts d ON d.district_id = c.district_id
JOIN exams ex    ON ex.center_id  = c.center_id
JOIN ratings ra  ON ra.center_id  = c.center_id
JOIN drops dr    ON dr.center_id  = c.center_id;

-- C1. FINAL ANSWER: Best English centers in Bishkek
SELECT RANK() OVER (ORDER BY quality_score DESC) AS rank, *
FROM center_quality
ORDER BY rank;

-- C2. Best center in each district
SELECT district, center, quality_score
FROM (
    SELECT district, center, quality_score,
           ROW_NUMBER() OVER (PARTITION BY district ORDER BY quality_score DESC) AS rn
    FROM center_quality
) s
WHERE rn = 1
ORDER BY quality_score DESC;

-- C3. Best value for money: quality points per 1 000 KGS of average course price
SELECT q.center, q.quality_score,
       ROUND(AVG(co.price_kgs), 0) AS avg_price_kgs,
       ROUND(q.quality_score / (AVG(co.price_kgs) / 1000), 2) AS quality_per_1000_kgs
FROM center_quality q
JOIN class_groups g ON g.center_id = q.center_id
JOIN courses co     ON co.course_id = g.course_id
GROUP BY q.center, q.quality_score
ORDER BY quality_per_1000_kgs DESC;

-- C4. Centers where students' opinion and real results disagree
--     (rating rank vs exam-score rank differ by 3+ places)
SELECT center, avg_rating, avg_score, rating_rank, score_rank
FROM (
    SELECT center, avg_rating, avg_score,
           RANK() OVER (ORDER BY avg_rating DESC) AS rating_rank,
           RANK() OVER (ORDER BY avg_score  DESC) AS score_rank
    FROM center_quality
) s
WHERE ABS(rating_rank - score_rank) >= 3;
