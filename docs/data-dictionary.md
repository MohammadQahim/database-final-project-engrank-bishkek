# Data Dictionary

All tables are in the `public` schema of the `engrank` database. Generated from the database itself (`information_schema`).

Key: **PK** primary key · **FK** foreign key · **UQ** unique · ✔ = NOT NULL


## `districts`

Bishkek's four administrative districts.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `district_id` | serial | ✔ | PK |
| `name` | varchar(50) | ✔ | UQ |

## `centers`

English language centers (fictional names).

| Column | Type | Not null | Keys |
|---|---|---|---|
| `center_id` | serial | ✔ | PK |
| `district_id` | integer | ✔ | FK → districts |
| `name` | varchar(100) | ✔ | UQ |
| `address` | varchar(150) | ✔ |  |
| `phone` | varchar(20) | ✔ |  |
| `opened_date` | date | ✔ |  |

## `levels`

CEFR levels A1–C2.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `level_id` | serial | ✔ | PK |
| `code` | varchar(2) | ✔ | UQ |
| `name` | varchar(50) | ✔ |  |
| `description` | text |  |  |

## `courses`

Course types and their fee.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `course_id` | serial | ✔ | PK |
| `level_id` | integer | ✔ | FK → levels, UQ |
| `title` | varchar(100) | ✔ | UQ |
| `course_type` | varchar(30) | ✔ |  |
| `duration_weeks` | integer | ✔ |  |
| `price_kgs` | numeric | ✔ |  |

**CHECK rules:** `(((course_type)::text = ANY ((ARRAY['General English'::character varying, 'IELTS Preparation'::character varying, 'Kids English'::character varying, 'Business English'::character varying, 'Speaking Club'::character varying, 'TOEFL Preparation'::character varying])::text[])))` · `((duration_weeks > 0))` · `((price_kgs > (0)::numeric))`

## `teachers`

Teachers; each works at one center. `is_native` = native English speaker.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `teacher_id` | serial | ✔ | PK |
| `center_id` | integer | ✔ | FK → centers |
| `full_name` | varchar(100) | ✔ |  |
| `email` | varchar(100) | ✔ | UQ |
| `qualification` | varchar(30) | ✔ |  |
| `hire_date` | date | ✔ |  |
| `is_native` | boolean | ✔ |  |

**CHECK rules:** `(((qualification)::text = ANY ((ARRAY['CELTA'::character varying, 'DELTA'::character varying, 'TESOL'::character varying, 'TEFL'::character varying, 'Bachelor in English'::character varying])::text[])))`

## `class_groups`

One run of a course at a center with a teacher, schedule, format and time slot.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `group_id` | serial | ✔ | PK |
| `course_id` | integer | ✔ | FK → courses |
| `center_id` | integer | ✔ | FK → centers |
| `teacher_id` | integer | ✔ | FK → teachers |
| `group_code` | varchar(20) | ✔ | UQ |
| `start_date` | date | ✔ |  |
| `end_date` | date | ✔ |  |
| `schedule` | varchar(50) | ✔ |  |
| `max_students` | integer | ✔ |  |
| `format` | varchar(7) | ✔ |  |
| `time_slot` | varchar(9) | ✔ |  |

**CHECK rules:** `(((max_students >= 4) AND (max_students <= 20)))` · `((end_date > start_date))` · `(((format)::text = ANY ((ARRAY['offline'::character varying, 'online'::character varying])::text[])))` · `(((time_slot)::text = ANY ((ARRAY['morning'::character varying, 'afternoon'::character varying, 'evening'::character varying, 'weekend'::character varying])::text[])))`

## `students`

Students (survey respondents and website users).

| Column | Type | Not null | Keys |
|---|---|---|---|
| `student_id` | serial | ✔ | PK |
| `full_name` | varchar(100) | ✔ |  |
| `gender` | character(1) | ✔ |  |
| `birth_date` | date | ✔ |  |
| `phone` | varchar(20) | ✔ | UQ |
| `email` | varchar(100) |  | UQ |
| `district_id` | integer | ✔ | FK → districts |
| `registered_at` | date | ✔ |  |

**CHECK rules:** `((gender = ANY (ARRAY['M'::bpchar, 'F'::bpchar])))`

## `enrollments`

Which student was in which group (resolves students ↔ groups M:N).

| Column | Type | Not null | Keys |
|---|---|---|---|
| `enrollment_id` | serial | ✔ | PK |
| `student_id` | integer | ✔ | FK → students, UQ |
| `group_id` | integer | ✔ | FK → class_groups, UQ |
| `enroll_date` | date | ✔ |  |
| `status` | varchar(10) | ✔ |  |

**CHECK rules:** `(((status)::text = ANY ((ARRAY['active'::character varying, 'completed'::character varying, 'dropped'::character varying])::text[])))`

## `payments`

Payments for an enrollment (can be paid in parts).

| Column | Type | Not null | Keys |
|---|---|---|---|
| `payment_id` | serial | ✔ | PK |
| `enrollment_id` | integer | ✔ | FK → enrollments |
| `amount_kgs` | numeric | ✔ |  |
| `paid_at` | date | ✔ |  |
| `method` | varchar(10) | ✔ |  |

**CHECK rules:** `((amount_kgs > (0)::numeric))` · `(((method)::text = ANY ((ARRAY['cash'::character varying, 'card'::character varying, 'mbank'::character varying, 'odengi'::character varying, 'elsom'::character varying])::text[])))`

## `exam_results`

Final exam result, at most one per enrollment.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `result_id` | serial | ✔ | PK |
| `enrollment_id` | integer | ✔ | FK → enrollments, UQ |
| `exam_date` | date | ✔ |  |
| `score` | integer | ✔ |  |
| `passed` | boolean | ✔ |  |

**CHECK rules:** `(((score >= 0) AND (score <= 100)))`

## `reviews`

Student ratings of a finished course, at most one per enrollment.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `review_id` | serial | ✔ | PK |
| `enrollment_id` | integer | ✔ | FK → enrollments, UQ |
| `teaching_rating` | smallint | ✔ |  |
| `materials_rating` | smallint | ✔ |  |
| `value_rating` | smallint | ✔ |  |
| `comment` | text |  |  |
| `review_date` | date | ✔ |  |

**CHECK rules:** `(((materials_rating >= 1) AND (materials_rating <= 5)))` · `(((teaching_rating >= 1) AND (teaching_rating <= 5)))` · `(((value_rating >= 1) AND (value_rating <= 5)))`

## `course_price_history`

Old and new fee every time a course fee changes (filled by a trigger).

| Column | Type | Not null | Keys |
|---|---|---|---|
| `history_id` | serial | ✔ | PK |
| `course_id` | integer | ✔ | FK → courses |
| `old_price` | numeric | ✔ |  |
| `new_price` | numeric | ✔ |  |
| `changed_at` | timestamp | ✔ |  |

## `app_users`

Website accounts. Passwords stored as bcrypt hashes. Student accounts link to `students`.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `user_id` | serial | ✔ | PK |
| `email` | varchar(100) | ✔ | UQ |
| `full_name` | varchar(100) | ✔ |  |
| `password_hash` | text | ✔ |  |
| `role` | varchar(10) | ✔ |  |
| `student_id` | integer |  | FK → students, UQ |
| `created_at` | timestamp | ✔ |  |

**CHECK rules:** `(((role)::text = ANY ((ARRAY['student'::character varying, 'admin'::character varying])::text[])))` · `(((email)::text ~~ '%_@_%._%'::text))` · `(((((role)::text = 'student'::text) AND (student_id IS NOT NULL)) OR (((role)::text = 'admin'::text) AND (student_id IS NULL))))`

## `test_questions`

Level test question bank (2 questions per level).

| Column | Type | Not null | Keys |
|---|---|---|---|
| `question_id` | serial | ✔ | PK |
| `level_id` | integer | ✔ | FK → levels |
| `question` | text | ✔ |  |
| `option_a` | text | ✔ |  |
| `option_b` | text | ✔ |  |
| `option_c` | text | ✔ |  |
| `option_d` | text | ✔ |  |
| `correct` | character(1) | ✔ |  |

**CHECK rules:** `((correct = ANY (ARRAY['a'::bpchar, 'b'::bpchar, 'c'::bpchar, 'd'::bpchar])))`

## `test_attempts`

Each level test a user took, with score and resulting level.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `attempt_id` | serial | ✔ | PK |
| `user_id` | integer | ✔ | FK → app_users |
| `taken_at` | timestamp | ✔ |  |
| `score` | integer | ✔ |  |
| `level_id` | integer | ✔ | FK → levels |

**CHECK rules:** `(((score >= 0) AND (score <= 12)))`

## `test_answers`

Every answer of every attempt.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `attempt_id` | integer | ✔ | FK → test_attempts, PK |
| `question_id` | integer | ✔ | PK, FK → test_questions |
| `chosen` | character(1) |  |  |
| `is_correct` | boolean | ✔ |  |

**CHECK rules:** `((chosen = ANY (ARRAY['a'::bpchar, 'b'::bpchar, 'c'::bpchar, 'd'::bpchar])))`

## `student_preferences`

How a student wants to study; one row per user (upsert).

| Column | Type | Not null | Keys |
|---|---|---|---|
| `user_id` | integer | ✔ | PK, FK → app_users |
| `goal` | varchar(30) | ✔ |  |
| `time_slot` | varchar(9) | ✔ |  |
| `format` | varchar(7) | ✔ |  |
| `teacher_type` | varchar(6) | ✔ |  |
| `district_id` | integer |  | FK → districts |
| `max_budget` | numeric | ✔ |  |
| `updated_at` | timestamp | ✔ |  |

**CHECK rules:** `(((goal)::text = ANY ((ARRAY['General English'::character varying, 'IELTS Preparation'::character varying, 'Kids English'::character varying, 'Business English'::character varying, 'Speaking Club'::character varying, 'TOEFL Preparation'::character varying])::text[])))` · `(((time_slot)::text = ANY ((ARRAY['morning'::character varying, 'afternoon'::character varying, 'evening'::character varying, 'weekend'::character varying, 'any'::character varying])::text[])))` · `(((format)::text = ANY ((ARRAY['offline'::character varying, 'online'::character varying, 'any'::character varying])::text[])))` · `(((teacher_type)::text = ANY ((ARRAY['native'::character varying, 'local'::character varying, 'any'::character varying])::text[])))` · `((max_budget > (0)::numeric))`

## `site_reviews`

Reviews sent through the website; admin approves or rejects them.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `review_id` | serial | ✔ | PK |
| `user_id` | integer | ✔ | FK → app_users, UQ |
| `group_id` | integer | ✔ | FK → class_groups, UQ |
| `teaching` | smallint | ✔ |  |
| `materials` | smallint | ✔ |  |
| `value` | smallint | ✔ |  |
| `exam_score` | integer |  |  |
| `comment` | text |  |  |
| `status` | varchar(8) | ✔ |  |
| `admin_note` | text |  |  |
| `created_at` | timestamp | ✔ |  |
| `decided_at` | timestamp |  |  |

**CHECK rules:** `(((teaching >= 1) AND (teaching <= 5)))` · `(((materials >= 1) AND (materials <= 5)))` · `(((value >= 1) AND (value <= 5)))` · `(((exam_score >= 0) AND (exam_score <= 100)))` · `(((status)::text = ANY ((ARRAY['pending'::character varying, 'approved'::character varying, 'rejected'::character varying])::text[])))`

## `info_reports`

Reports of wrong information about a center.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `report_id` | serial | ✔ | PK |
| `user_id` | integer | ✔ | FK → app_users |
| `center_id` | integer | ✔ | FK → centers |
| `topic` | varchar(10) | ✔ |  |
| `message` | text | ✔ |  |
| `status` | varchar(8) | ✔ |  |
| `admin_note` | text |  |  |
| `created_at` | timestamp | ✔ |  |
| `resolved_at` | timestamp |  |  |

**CHECK rules:** `((length(TRIM(BOTH FROM message)) >= 5))` · `(((status)::text = ANY ((ARRAY['open'::character varying, 'resolved'::character varying])::text[])))` · `(((topic)::text = ANY ((ARRAY['fee'::character varying, 'address'::character varying, 'phone'::character varying, 'teacher'::character varying, 'schedule'::character varying, 'other'::character varying])::text[])))`

## `center_questions`

Questions about a center and the admin's answers.

| Column | Type | Not null | Keys |
|---|---|---|---|
| `question_id` | serial | ✔ | PK |
| `user_id` | integer | ✔ | FK → app_users |
| `center_id` | integer | ✔ | FK → centers |
| `question` | text | ✔ |  |
| `answer` | text |  |  |
| `asked_at` | timestamp | ✔ |  |
| `answered_at` | timestamp |  |  |

**CHECK rules:** `(((answer IS NULL) = (answered_at IS NULL)))` · `((length(TRIM(BOTH FROM question)) >= 5))`
