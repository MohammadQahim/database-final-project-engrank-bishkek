# Indexing and Performance

Script: [`sql/05_indexes.sql`](../sql/05_indexes.sql)

## Setup

With 1,500 students every query is already fast, so an index makes no visible difference. The script first adds **300,000 test students** with `generate_series` (they have no enrollments, so the ranking does not change), then runs `ANALYZE` and measures each query with `EXPLAIN ANALYZE` before and after creating an index.

## Results

| Query | Index | Before | After |
|---|---|---|---|
| Find a student by full name | B-tree `idx_students_full_name` | ~15 ms, **Seq Scan** of 300k rows | ~0.05 ms, **Index Scan** |
| Students registered in one month | B-tree `idx_students_registered_at` | ~17 ms | ~0.8 ms |
| Log in by `LOWER(email)` | Expression index `idx_students_email_lower` | ~41 ms | ~0.05 ms |

Times differ from computer to computer; the plan change from Seq Scan to Index Scan is what matters.

## Why an expression index

A normal index on `email` does not help `WHERE LOWER(email) = ...`, because PostgreSQL would have to compute `LOWER()` for every row. An index on `LOWER(email)` stores the computed value.

## Foreign key indexes

PostgreSQL creates indexes for PRIMARY KEY and UNIQUE automatically, **but not for foreign keys**. The ranking views join on these columns, so they are indexed:

`enrollments(student_id)`, `enrollments(group_id)`, `class_groups(center_id)`, `class_groups(teacher_id)`, `class_groups(course_id)`, `payments(enrollment_id)`, `teachers(center_id)`

## Partial index

`idx_enrollments_active ON enrollments(group_id) WHERE status = 'active'` is a small index that holds only active enrollments, used when counting taken seats in `enroll_student()`.

## Total

45 indexes in the final database (automatic PK/UNIQUE indexes + the ones above). The list is printed at the end of `05_indexes.sql`.
