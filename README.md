# EngRank Bishkek: English Course Rating and Recommendation Database

**Database Final Project | American University of Central Asia (AUCA)**

A PostgreSQL database that compares English language centers in Bishkek by real student results and reviews, and recommends the best course for each student. A neutral admin collects data from the centers' websites and from student surveys. Students sign up, take a level test, say how they want to study (time, online/offline, native/local teacher, district, budget) and get ranked course suggestions. They can also review centers, report wrong information and ask questions.

| | |
|---|---|
| **Author** | Mohammad Qahim Sadiqi (sm12253@auca.kg) |
| **Course** | Databases, COM-424.1, Fall 2026 |
| **Instructor** | Gulzada Esenalieva |
| **Database** | PostgreSQL 18 |
| **Tools** | pgAdmin 4, psql, Git, GitHub, Python (data generation and Flask demo app), Mermaid (ER diagram) |

![ER Diagram](docs/er-diagram.png)

> **All data is fictional and randomly generated.** Center names, people, scores and reviews are invented and do not describe real English centers in Bishkek.

## At a glance

| What | Result |
|---|---|
| Tables | 20, in Third Normal Form ([normalization](docs/normalization.md), [data dictionary](docs/data-dictionary.md)) |
| Rules enforced by the database | 37 CHECK constraints, 27 foreign keys, UNIQUE keys and 2 triggers |
| Logic inside the database | 15 views, 7 functions and 11 procedures |
| Validation tests | 18 integrity tests and 3 data checks, all passing ([validation.sql](tests/validation.sql)) |
| SQL reports | 8 basic, 12 advanced and 4 ranking queries |
| Transactions | Enrollment, survey entry and review approval run all-or-nothing; ROLLBACK and SAVEPOINT demos |
| Index test | ~15 ms → ~0.05 ms on 300,000 students ([indexing](docs/indexing.md)) |
| Backup and restore | `pg_dump` → `pg_restore` into a separate database, verified identical ([backup](docs/backup-recovery.md)) |
| Security | 6 database roles + 2 limited website users, bcrypt passwords, parameterized queries |
| Demo | Local Flask app: level test, recommendations, reviews with admin approval ([demo-app](demo-app/README.md)) |

## Contents

1. [Project Overview](#1-project-overview)
2. [Quick Start](#2-quick-start)
3. [Database Architecture](#3-database-architecture)
4. [Business Rules](#4-business-rules)
5. [Where Each Course Topic Is Used](#5-where-each-course-topic-is-used)
6. [Repository Structure](#6-repository-structure)
7. [SQL Reporting and the Quality Score](#7-sql-reporting-and-the-quality-score)
8. [Transactions and ACID](#8-transactions-and-acid)
9. [Indexing and Performance](#9-indexing-and-performance)
10. [Users and Permissions](#10-users-and-permissions)
11. [Data Validation](#11-data-validation)
12. [Backup and Recovery](#12-backup-and-recovery)
13. [Local Demo Application](#13-local-demo-application)
14. [Current Limitations](#14-current-limitations)
15. [Future Improvements](#15-future-improvements)
16. [Academic Context](#16-academic-context)

Design documents: [requirements](docs/requirements.md) · [data dictionary](docs/data-dictionary.md) · [normalization](docs/normalization.md) · [indexing](docs/indexing.md) · [backup and recovery](docs/backup-recovery.md)

## 1. Project Overview

Bishkek has many English centers offering General English, IELTS, Kids, Business English and other courses, but there is no neutral way to compare them. Centers advertise themselves; nobody collects real results.

**EngRank Bishkek** solves this with a relational database:

- An **admin** (neutral editor) enters centers, teachers, course fees and upcoming groups from the centers' websites, and survey answers from students.
- The database calculates a **quality score** for every center from exam scores, pass rate, dropout rate and student ratings, overall and for every **6-month period**.
- A **student** creates an account, takes a **level test**, saves **study preferences**, and gets **recommended upcoming groups** that fit their level, schedule, format, teacher type, district and budget.
- Students take part: they **review** centers (the admin approves reviews before they count), **report** wrong information and **ask questions**.

### Objectives

- Design a relational database normalized to 3NF, with keys and constraints that keep the data correct.
- Rank centers with SQL views that combine results and opinions.
- Recommend courses with a stored function that scores how well each group matches a student.
- Demonstrate transactions and ACID, indexing with `EXPLAIN ANALYZE`, roles and permissions, triggers, and backup/restore.
- Present the database through a small local demo application.

## 2. Quick Start

Requirements: PostgreSQL 18 and pgAdmin 4.

1. In pgAdmin, create a database:
   ```sql
   CREATE DATABASE engrank;
   ```
2. Open the **Query Tool** on `engrank` and run the files **in this order** (open file → F5):

   | File | What it does |
   |---|---|
   | `sql/01_schema.sql` | Creates the 11 core tables |
   | `sql/02_data.sql` | Inserts the generated data |
   | `sql/03_queries.sql` | Reports and the `center_quality` view |
   | `sql/04_transactions.sql` | Transaction demo (run once) |
   | `sql/05_indexes.sql` | Adds 300k test students and indexes (run once) |
   | `sql/06_users_permissions.sql` | Database roles and users |
   | `sql/07_web_app.sql` | Website accounts, fee history trigger, ranking views |
   | `sql/08_student_features.sql` | Level test, preferences, recommendations, reviews, reports, questions |

3. Run `tests/validation.sql`. The **Messages** tab should show `TEST 1 PASSED` … `TEST 18 PASSED` and `CHECK 1–3 PASSED` ([screenshot](evidence/01-validation-tests-passed.png)).
4. See the ranking:
   ```sql
   SELECT * FROM center_quality ORDER BY quality_score DESC;
   ```
5. Optional: start the demo website, see [demo-app/README.md](demo-app/README.md).

**Important:** `04` and `05` should be run only once (to start over, run everything again from `01`). If you re-run `07`, re-run `08` after it.

### Sample data

Generated by [`scripts/generate_data.py`](scripts/generate_data.py): 4 districts, 10 centers, 6 levels, 17 courses, 40 teachers (8 native speakers), 265 groups (75 of them upcoming), 1,500 students, about 1,770 enrollments, 2,340 payments, 1,380 exam results and 1,260 reviews. The script keeps the data logical: groups never exceed their capacity, exams exist only for completed courses, students register before they enroll, and some centers are clearly better than others.

## 3. Database Architecture

### Core tables (`01_schema.sql`)

| Table | Stores |
|---|---|
| `districts` | Bishkek's 4 districts |
| `centers` | English centers |
| `levels` | CEFR levels A1–C2 |
| `courses` | Course types, length and fee |
| `teachers` | Teachers, qualification, native or local |
| `class_groups` | One run of a course: center, teacher, dates, schedule, online/offline, time slot |
| `students` | Students |
| `enrollments` | Student ↔ group (resolves many-to-many) |
| `payments` | Payments for an enrollment |
| `exam_results` | Final exam, max one per enrollment |
| `reviews` | Ratings (teaching, materials, value), max one per enrollment |

### Platform tables (`07`, `08`)

| Table | Stores |
|---|---|
| `app_users` | Website accounts (bcrypt hashes); student accounts link to `students` |
| `course_price_history` | Every fee change, filled by a trigger |
| `test_questions`, `test_attempts`, `test_answers` | Level test questions, attempts and every answer |
| `student_preferences` | How a student wants to study |
| `site_reviews` | Reviews waiting for / after admin approval |
| `info_reports` | Reports of wrong information |
| `center_questions` | Questions and answers |

Full column list: [data dictionary](docs/data-dictionary.md).

## 4. Business Rules

| Rule | Enforced by |
|---|---|
| A student can be in a group only once | `UNIQUE (student_id, group_id)` |
| A group has 4–20 seats and cannot be overfilled | `CHECK`, and a locked capacity check in `enroll_student()` |
| A group ends after it starts | `CHECK (end_date > start_date)` |
| Ratings are 1–5, exam scores 0–100, payments > 0 | `CHECK` |
| One exam result and one review per enrollment | `UNIQUE (enrollment_id)` |
| A review from the website counts only after admin approval | `site_reviews.status` + `approve_review()` |
| Only finished courses can be reviewed, once per person | `submit_site_review()`, `UNIQUE (user_id, group_id)` |
| A student account must be linked to a student, an admin account must not | `CHECK` on `app_users` |
| A group's teacher must work at that center | `add_group()` |
| Every fee change is recorded | trigger `trg_course_price` |
| A group's time slot always matches its schedule | trigger `trg_group_time_slot` |
| A center with teachers or groups cannot be deleted | foreign keys (default `RESTRICT`) |

## 5. Where Each Course Topic Is Used

| Week / topic | In this project |
|---|---|
| 6. Tables, data types, constraints | All tables; 37 CHECK constraints, NOT NULL, DEFAULT |
| 7. Primary keys | Every table; composite key in `test_answers` |
| 8. Foreign keys and relationships | 27 FKs; 1:N, M:N (`enrollments`), 1:1 (`exam_results`, `reviews`, `student_preferences`) |
| 9. Database design | ER diagram, 3NF ([normalization](docs/normalization.md)) |
| 10. Viewing structure | `information_schema` used to build the data dictionary; `pg_indexes` list in `05` |
| 11. INSERT, UPDATE, DELETE | Data entry, fee changes, review approval, UPSERT in `save_preferences()` |
| 12. SELECT, filtering, sorting | `03_queries.sql` part A |
| 13. Aggregate functions | Averages, pass rates, dropout rates, `COUNT … FILTER` |
| 14. Joins | Every ranking view and report |
| 15. Subqueries / advanced | CTEs, window functions (`RANK`, `ROW_NUMBER`, `LAG`, running totals), `recommend_courses()` |
| 16. Transactions and ACID | `04_transactions.sql`, `add_survey_response()`, `approve_review()` |
| 17. Import/export and backup | `pg_dump`/`pg_restore`, CSV export ([backup](docs/backup-recovery.md)) |

## 6. Repository Structure

```
├── README.md
├── docs/
│   ├── requirements.md          what the system must do
│   ├── data-dictionary.md       every table and column
│   ├── normalization.md         1NF → 3NF
│   ├── indexing.md              indexes and measurements
│   ├── backup-recovery.md       backup strategy and restore steps
│   ├── er-diagram.png / .mmd    ER diagram (image and Mermaid source)
│   └── screenshots/             demo app pages
├── sql/
│   ├── 01_schema.sql            core tables
│   ├── 02_data.sql              generated data
│   ├── 03_queries.sql           basic, advanced and ranking queries
│   ├── 04_transactions.sql      COMMIT, ROLLBACK, SAVEPOINT
│   ├── 05_indexes.sql           indexes + EXPLAIN ANALYZE
│   ├── 06_users_permissions.sql roles and users
│   ├── 07_web_app.sql           accounts, fee trigger, ranking views, website users
│   └── 08_student_features.sql  level test, preferences, recommendations, reviews, reports, Q&A
├── tests/
│   └── validation.sql           18 integrity tests + 3 data checks
├── evidence/                    screenshots from my own PostgreSQL / pgAdmin
├── backup/
│   ├── backup_engrank.bat       automatic daily backup (Windows)
│   └── verify_restore.sql       compares original and restored database
├── scripts/
│   └── generate_data.py         generates the fictional data
└── demo-app/                    local Flask website
    ├── app.py
    ├── templates/
    ├── requirements.txt
    └── README.md
```

## 7. SQL Reporting and the Quality Score

`sql/03_queries.sql`: 8 basic queries (filters, sorting, simple joins and aggregates), 12 advanced queries (CTEs, window functions, subqueries, `HAVING`, `FILTER`) and 4 ranking queries.

**Quality score (0–100)** for a center, calculated by the `center_quality` view:

| Part | Weight |
|---|---|
| Average final exam score | 40% |
| Average student rating (teaching, materials, value) | 30% |
| Pass rate (score ≥ 60) | 20% |
| Retention (students who did not drop out) | 10% |

The same formula is used per 6-month period (`center_quality_by_period`) and per course type (`course_type_ranking`).

**Result (all time):** 1. Manas Language Institute (87.2), 2. Ala-Too Language Academy (86.6), 3. Bishkek English Hub (85.3). Query C4 shows that students' opinions and real results do not always agree: Chui English Studio is rated highly by students but has weak exam results.

**Recommendations:** `recommend_courses(user_id)` takes the student's latest test level and saved preferences, finds upcoming groups of their goal at their level (or one level around it), gives points for each matching preference (level 20, format 15, time 15, teacher type 10, district 10, budget 10 = 80) and adds half of the center's quality score. It returns the best options with a match % and a list of what does not match.

## 8. Transactions and ACID

| Where | What happens |
|---|---|
| `enroll_student()` (`04`) | Locks the group (`SELECT … FOR UPDATE`), checks free seats, inserts enrollment + payment. If a step fails, nothing is saved. |
| `04_transactions.sql` | Success (COMMIT), group full (ROLLBACK), invalid payment undoes the enrollment too (atomicity), manual ROLLBACK, SAVEPOINT |
| `add_survey_response()` | Student + enrollment + exam result + review: 4 inserts, all or nothing |
| `approve_review()` | Copies an approved review into `enrollments`, `exam_results`, `reviews` and updates its status in one transaction |
| `register_user()` | Creates the student and the account together |

**A**tomicity: all-or-nothing procedures. **C**onsistency: constraints are checked inside every transaction. **I**solation: `FOR UPDATE` stops two sessions from taking the last seat. **D**urability: committed data survives restarts and is backed up.

## 9. Indexing and Performance

| Query (300,000 students) | Before | After |
|---|---|---|
| Student by name | ~15 ms, Seq Scan | ~0.05 ms, Index Scan |
| Registered in one month | ~17 ms | ~0.8 ms |
| Login by `LOWER(email)` | ~41 ms | ~0.05 ms (expression index) |

Plus indexes on all foreign keys used in joins and a partial index on active enrollments. Details: [docs/indexing.md](docs/indexing.md).

## 10. Users and Permissions

**Database roles** (`06_users_permissions.sql`), each with a login user:

| Role | Can do |
|---|---|
| `engrank_admin` | Everything |
| `center_manager` | Register students, groups, enrollments, payments; **no DELETE** |
| `teacher_role` | Read groups, enter exam results; cannot see payments or student contacts |
| `analyst_role` | Read-only reports; no student names, phones or emails (column-level grants) |

**Website users** (`07`, `08`):

| User | Used for | Can do |
|---|---|---|
| `web_app` | Students and visitors | Read views, call student procedures; cannot read password hashes or test answers, cannot change tables directly |
| `web_admin` | Admin | Also approve/reject, resolve, answer, add centers/teachers/groups, change **only** the `price_kgs` column |

## 11. Data Validation

`tests/validation.sql` runs inside one transaction and rolls back at the end, so it never changes data. It checks that the database refuses: duplicate centers, ratings above 5, exam scores above 100, groups ending before they start, oversized groups, duplicate enrollments, missing foreign keys, zero payments, unknown statuses, deleting a center in use, invalid emails, unlinked student accounts, short passwords, invalid preferences, reviews of unfinished courses and enrolling into a full group; and that both triggers work. Three data checks confirm no group is over capacity, exam results exist only for completed courses, and nobody enrolled before registering.

## 12. Backup and Recovery

Daily `pg_dump` in custom format, 7 days kept, a weekly copy off the computer and a monthly restore test. The backup was restored into `engrank_restore`, and `verify_restore.sql` printed identical results in both databases. Full strategy and steps: [docs/backup-recovery.md](docs/backup-recovery.md).

## 13. Local Demo Application

A small Flask website in [`demo-app/`](demo-app/README.md) that runs only on the local computer (`http://127.0.0.1:5000`).

| Student | Admin |
|---|---|
| Sign up with email, log in | Work queue: approve/reject reviews, resolve reports, answer questions |
| Level test → level and progress | Enter survey responses |
| Preferences → recommended groups with match % | Add upcoming groups, teachers, centers |
| Rankings, courses & fees, center pages | Change course fees (history kept) |
| Review, report, ask; see replies in My activity | |

Demo accounts: `student@mail.kg` / `student123`, `admin@engrank.kg` / `admin123`.

| | |
|---|---|
| ![Find my course](docs/screenshots/02-find-my-course.png) | ![Admin panel](docs/screenshots/09-admin-panel.png) |
| Find my course: level, progress, preferences, recommendations | Admin work queue and data entry |

More screenshots in [`docs/screenshots/`](docs/screenshots/).

## 14. Current Limitations

- All data is generated; the scores do not describe real centers.
- The level test has 12 questions, enough for a demo but not an official placement test.
- The quality formula uses fixed weights (40/30/20/10); other weights would give a different ranking.
- The demo app runs locally with one admin account and no email confirmation for sign-up.

## 15. Future Improvements

- Let students choose the weights of the quality score.
- A larger, adaptive level test and listening/speaking parts.
- Email confirmation and password reset.
- Reports for centers about how they compare with others.
- Scheduled automatic backups with checks that alert on failure.

## 16. Academic Context

Final project for **Databases (COM-424.1)** at the American University of Central Asia, Software Engineering department, Fall 2026. It covers the required deliverables: ER diagram and normalized schema, PostgreSQL implementation, basic and advanced SQL queries, transactions and indexing, and a backup and restore strategy. All data is fictional. AI assistance was used while building the project; every script was run and tested in PostgreSQL 18 / pgAdmin 4.
