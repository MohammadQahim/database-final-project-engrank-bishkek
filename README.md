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
└── sql/
    ├── 01_schema.sql         creates all tables
    ├── 02_data.sql           inserts the generated data
    └── 03_queries.sql        basic, advanced and ranking queries
```

## How to run

1. Create a database in PostgreSQL / pgAdmin:
   ```sql
   CREATE DATABASE engrank;
   ```
2. Open the Query Tool on `engrank` and run the files in order:
   `01_schema.sql` → `02_data.sql` → `03_queries.sql`
3. See the final ranking:
   ```sql
   SELECT * FROM center_quality ORDER BY quality_score DESC;
   ```

## Progress

- [x] **Step 1:** ER-diagram and normalized schema (11 tables)
- [x] **Step 2:** Random data generated (10 centers, 40 teachers, 197 groups, 1,500 students, ~1,800 enrollments, payments, exam results, ~1,260 reviews)
- [x] **Step 3:** SQL queries: 8 basic, 12 advanced, 4 ranking queries + `center_quality` view
- [x] Tested on my computer in **PostgreSQL 18 / pgAdmin 4**: schema created, data loaded and all queries ran successfully
- [ ] **Step 4:** Transactions
- [ ] **Step 5:** Indexing and performance (`EXPLAIN ANALYZE`)
- [ ] **Step 6:** Users and permissions
- [ ] **Step 7:** Backup and restore strategy

## Tools

PostgreSQL 18 · pgAdmin 4 · Python 3 (data generation) · Mermaid (ER-diagram)
