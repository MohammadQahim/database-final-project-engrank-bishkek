# EngRank Bishkek: Rating English Courses by Student Results and Reviews

Final project for the **Database** course (PostgreSQL).

## About the project

Bishkek has many English language centers offering General English, IELTS, Kids English, Business English and other courses, but there is no easy way to know which one gives the best quality education.

**EngRank Bishkek** is a relational database that stores data about English centers in Bishkek's four districts: their courses (CEFR levels A1–C2), teachers, class groups, students, enrollments, payments, exam results and student reviews. SQL queries then rank the centers by quality, combining **real results** (exam scores, pass rate, dropout rate) with **student opinions** (1–5 ratings).

> **Note on data:** all data in this project is **fictional and randomly generated** using a Python script (`scripts/generate_data.py`). The center names, people, scores and reviews are invented and do **not** describe real English centers in Bishkek.

## Database structure

11 tables, normalized to 3NF:

| Table | What it stores |
|---|---|
| `districts` | Bishkek's 4 districts (Leninsky, Oktyabrsky, Pervomaisky, Sverdlovsky) |
| `centers` | English language centers |
| `levels` | CEFR levels A1–C2 |
| `courses` | Course types and prices (KGS) |
| `teachers` | Teachers and their qualifications (CELTA, DELTA, TESOL…) |
| `class_groups` | A run of a course at a center, taught by a teacher |
| `students` | Students |
| `enrollments` | Which student joined which group (resolves M:N) |
| `payments` | Course payments |
| `exam_results` | Final exam score per completed enrollment |
| `reviews` | Student ratings: teaching, materials, value for money |

ER-diagram: [`docs/er_diagram.png`](docs/er_diagram.png)

## Quality score

Each center gets a score from 0 to 100:

| Part | Weight |
|---|---|
| Average exam score | 40% |
| Average student rating | 30% |
| Pass rate | 20% |
| Retention (students who did not drop out) | 10% |

## Repository structure

```
├── README.md
├── docs/
│   ├── er_diagram.png        ER-diagram
│   └── er_diagram.mmd        ER-diagram source (Mermaid)
├── scripts/
│   └── generate_data.py      generates the random data
├── sql/
│   ├── 01_schema.sql             creates all tables
│   ├── 02_data.sql               inserts the generated data
│   ├── 03_queries.sql            basic, advanced and ranking queries
│   ├── 04_transactions.sql       enrollment transaction, ROLLBACK, SAVEPOINT
│   ├── 05_indexes.sql            indexes + EXPLAIN ANALYZE before/after
│   └── 06_users_permissions.sql  roles, users and permissions
└── backup/
    ├── BACKUP_RESTORE.md         backup & restore strategy and steps
    ├── verify_restore.sql        checks the restored database
    └── backup_engrank.bat        automatic daily backup (Windows)
```

## How to run

1. Create a database in PostgreSQL / pgAdmin:
   ```sql
   CREATE DATABASE engrank;
   ```
2. Open the Query Tool on `engrank` and run the files in order:
   `01_schema.sql` → `02_data.sql` → `03_queries.sql` → `04_transactions.sql` → `05_indexes.sql` → `06_users_permissions.sql`

   Run `04` and `05` only once (to run them again, start over from `01`).
3. See the final ranking:
   ```sql
   SELECT * FROM center_quality ORDER BY quality_score DESC;
   ```

## Key results

**Quality ranking (top 3):** 1. Manas Language Institute (87.2), 2. Ala-Too Language Academy (86.6), 3. Bishkek English Hub (85.3).
Chui English Studio has high student ratings but weak exam results: students' opinion and real results do not always agree.

**Indexing (300 000 students):**

| Query | Without index | With index |
|---|---|---|
| Search student by name | ~15 ms (Seq Scan) | ~0.05 ms (Index Scan) |
| Students registered in one month | ~17 ms | ~0.8 ms |
| Login by `LOWER(email)` | ~41 ms | ~0.05 ms |

**Roles:** admin (everything), center manager (no DELETE), teacher (exam results only), analyst (read-only, no personal data).

**Backup:** `pg_dump` custom format (4.9 MB), restored into `engrank_restore`, verified identical.

## Progress

- [x] **Step 1:** ER-diagram and normalized schema (11 tables)
- [x] **Step 2:** Random data generated (10 centers, 40 teachers, 197 groups, 1,500 students, ~1,800 enrollments, payments, exam results, ~1,260 reviews)
- [x] **Step 3:** SQL queries: 8 basic, 12 advanced, 4 ranking queries + `center_quality` view
- [x] **Step 4:** Transactions: `enroll_student` procedure, COMMIT, ROLLBACK on errors, SAVEPOINT
- [x] **Step 5:** Indexing and performance with `EXPLAIN ANALYZE`
- [x] **Step 6:** Users, roles and permissions
- [x] **Step 7:** Backup and restore strategy, tested in pgAdmin
- [x] Everything tested on my computer in **PostgreSQL 18 / pgAdmin 4**

## Tools

PostgreSQL 18 · pgAdmin 4 · Python 3 (data generation) · Mermaid (ER-diagram)
