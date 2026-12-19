# Requirements

## Problem

Bishkek has many English language centers, but students have no neutral way to compare them. Centers advertise themselves; real results (exam scores, pass rates, how many students quit) and honest opinions are not collected anywhere.

## Goal

EngRank Bishkek is an **independent rating platform**. A neutral editor (admin) collects data from the centers' websites and from student surveys. Students create an account, find out their level, say how they want to study, and get the best matching course options, ranked by real quality.

## Users

| User | Description |
|---|---|
| **Student** | Signs up with email. Uses the data to choose a course and contributes reviews, reports and questions. |
| **Admin** | Neutral editor. Enters and corrects data, approves reviews, answers questions. Does not represent any center. |
| Database roles (`06`) | Admin, center manager, teacher and analyst roles that show least-privilege access inside PostgreSQL. |

## Functional requirements

### Students
| # | Requirement | Where |
|---|---|---|
| S1 | Sign up with email and password; the password is stored as a bcrypt hash | `register_user()` |
| S2 | Log in | `check_login()` |
| S3 | View the ranking of centers, overall and for each 6-month period | `center_quality`, `center_quality_by_period` |
| S4 | View the best centers for one course type (e.g. IELTS) | `course_type_ranking` |
| S5 | View all courses and fees | `course_catalog` |
| S6 | View a center: scores, courses, teachers (native or local), upcoming groups, reviews, Q&A | center views |
| S7 | Take a 12-question level test and get a CEFR level | `submit_level_test()` |
| S8 | See level progress over time | `level_history` (window function `LAG`) |
| S9 | Save preferences: goal, time slot, online/offline, native/local teacher, district, budget | `save_preferences()` |
| S10 | Get recommended upcoming groups that fit the level and preferences | `recommend_courses()` |
| S11 | Submit a review of a finished course; it counts only after the admin approves it | `submit_site_review()` |
| S12 | Report wrong information about a center | `submit_report()` |
| S13 | Ask a question about a center | `ask_question()` |
| S14 | See the status of their reviews, reports and questions | `my_activity` |

### Admin
| # | Requirement | Where |
|---|---|---|
| A1 | Approve a review: copied into the main tables in one transaction, which updates the ranking | `approve_review()` |
| A2 | Reject a review with a reason | `reject_review()` |
| A3 | Resolve a report, answer a question | `resolve_report()`, `answer_question()` |
| A4 | Enter a survey response: student, enrollment, exam result and review in one transaction | `add_survey_response()` |
| A5 | Add centers, teachers and upcoming groups; change course fees | `INSERT`, `add_group()`, `UPDATE price_kgs` |
| A6 | Every fee change is kept in a history table | trigger `trg_course_price` |

## Non-functional requirements

- **Integrity:** the database itself refuses bad data (CHECK, UNIQUE, FK, NOT NULL), not only the website. See `tests/validation.sql`.
- **Atomicity:** actions that touch several tables run as one transaction.
- **Security:** the website connects as limited users (`web_app`, `web_admin`) that can only use views and procedures; they cannot read password hashes or the test answers. All website queries use parameters (no SQL injection).
- **Performance:** indexes on searched and joined columns, measured with `EXPLAIN ANALYZE`.
- **Recoverability:** backup with `pg_dump`, restore tested and verified.
- **Local only:** the demo runs on the student's own computer (`127.0.0.1`), nothing is published online.

## Data

All data is fictional and randomly generated (`scripts/generate_data.py`). Center names, people, scores and reviews do not describe real centers.
