-- =====================================================================
-- EngRank Bishkek - verify_restore.sql
-- Run this in BOTH databases (engrank and engrank_restore).
-- If the backup/restore worked, both results are exactly the same.
-- =====================================================================

-- 1. Row count of every table
SELECT 'districts'    AS table_name, COUNT(*) AS rows FROM districts    UNION ALL
SELECT 'centers',                    COUNT(*)         FROM centers      UNION ALL
SELECT 'levels',                     COUNT(*)         FROM levels       UNION ALL
SELECT 'courses',                    COUNT(*)         FROM courses      UNION ALL
SELECT 'teachers',                   COUNT(*)         FROM teachers     UNION ALL
SELECT 'class_groups',               COUNT(*)         FROM class_groups UNION ALL
SELECT 'students',                   COUNT(*)         FROM students     UNION ALL
SELECT 'enrollments',                COUNT(*)         FROM enrollments  UNION ALL
SELECT 'payments',                   COUNT(*)         FROM payments     UNION ALL
SELECT 'exam_results',               COUNT(*)         FROM exam_results UNION ALL
SELECT 'reviews',                    COUNT(*)         FROM reviews
ORDER BY table_name;

-- 2. A "fingerprint" of the important data (must be identical)
SELECT
    (SELECT SUM(amount_kgs) FROM payments)                     AS total_payments_kgs,
    (SELECT ROUND(AVG(score), 4) FROM exam_results)            AS avg_exam_score,
    (SELECT COUNT(*) FROM pg_indexes WHERE schemaname='public') AS indexes,
    (SELECT center FROM center_quality ORDER BY quality_score DESC LIMIT 1) AS best_center;
