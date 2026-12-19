# Normalization

The schema is in **Third Normal Form (3NF)**.

## First Normal Form (1NF)

Every column holds one value, and every table has a primary key.

- A course's level is a foreign key `level_id`, not text like "B1/B2".
- A student's test answers are rows in `test_answers` (one row per question), not a list in one column.
- A center's teachers are rows in `teachers`, not "teacher1, teacher2" in `centers`.

## Second Normal Form (2NF)

No column depends on only part of a composite key.

- `test_answers` has the composite key `(attempt_id, question_id)`. Its columns `chosen` and `is_correct` depend on **both** (one answer to one question in one attempt). The question text depends only on `question_id`, so it lives in `test_questions`, not here.
- All other tables use a single-column key, so they are automatically in 2NF.

## Third Normal Form (3NF)

No non-key column depends on another non-key column.

| Fact | Stored once in | Not repeated in |
|---|---|---|
| Course fee | `courses.price_kgs` | `enrollments`, `class_groups` |
| Course length | `courses.duration_weeks` | `class_groups` |
| Center's district | `centers.district_id` | `class_groups`, `teachers` |
| District name | `districts.name` | `centers`, `students` |
| Level name (e.g. "Intermediate") | `levels.name` | `courses`, `test_attempts` |
| Teacher's center | `teachers.center_id` | – |

## Deliberate decisions

| Column | Why it is stored |
|---|---|
| `class_groups.center_id` | Could be read through the teacher, but a group belongs to a center even if the teacher later moves. `add_group()` checks that the teacher works at that center. |
| `class_groups.end_date` | Could be computed from `start_date + duration_weeks`. It is stored so a group keeps its real dates if the course length changes later. |
| `class_groups.time_slot` | Derived from `schedule`. It is stored to make recommendations easy to filter and index; a **trigger** always recalculates it, so it can never disagree with the schedule. |
| `exam_results.passed` | Derived from `score >= 60`. Stored as the official result at the time; the pass mark could change in the future. |
| `course_price_history` | Not duplication: it records past fees, which the current `courses.price_kgs` cannot show. |

Computed values (quality score, ratings, pass rate) are **not stored**: they are calculated by views (`center_quality`, `center_quality_by_period`, `course_type_ranking`), so they are always up to date.
