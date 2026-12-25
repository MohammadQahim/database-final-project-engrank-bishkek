# EngRank Bishkek: Local Demo App

A small Flask website that runs **only on your own computer** (http://127.0.0.1:5000) and works with the local PostgreSQL database `engrank`. Nothing is published online.

## Setup (once)

1. In pgAdmin, run all SQL files `sql/01` … `sql/08` on the `engrank` database (see the main README).
2. Install Python 3 from python.org and tick **"Add Python to PATH"** during installation.
3. Open **Command Prompt** in this `demo-app` folder and run:
   ```
   pip install -r requirements.txt
   ```

## Start

```
python app.py
```
Open **http://127.0.0.1:5000**. Stop with **Ctrl + C**.

If your PostgreSQL uses another port or host, set them before starting, e.g. `set PGPORT=5433`.

## Demo accounts

| Email | Password | Role |
|---|---|---|
| `student@mail.kg` | `student123` | Student (already has 2 level tests and saved preferences) |
| `admin@engrank.kg` | `admin123` | Admin (neutral editor) |

You can also create a new student account on the **Sign up** page.

## What you can do

**Student**
- **Find my course:** take the level test → save preferences (goal, time, online/offline, native/local teacher, district, budget) → get recommended upcoming groups with a match %
- See level progress (A2 → B1 …)
- View the ranking (all time or per 6-month period), the best centers per course type, courses & fees
- On a center page: see teachers, upcoming groups, reviews and Q&A; **write a review**, **report wrong information**, **ask a question**
- **My activity:** see the status of your reviews, reports and questions and the admin's replies

**Admin**
- **Work queue:** approve or reject reviews (approved reviews change the ranking), resolve reports, answer questions
- **Data entry:** survey responses, upcoming groups, course fees (history kept by a trigger), teachers, centers

## How it uses the database

| Feature | Database object |
|---|---|
| Sign up / log in | `register_user()`, `check_login()`: bcrypt hashes via `pgcrypto` |
| Level test | `submit_level_test()`: graded inside the database; the website user cannot read the correct answers |
| Progress | view `level_history` with window function `LAG` |
| Preferences | `save_preferences()`: `INSERT … ON CONFLICT DO UPDATE` |
| Recommendations | `recommend_courses()`: CTEs, scoring, joins with the `center_quality` view |
| Review approval | `approve_review()`: one transaction writes enrollment + exam result + review |
| Survey entry | `add_survey_response()`: 4 inserts in one transaction, all-or-nothing |
| Fee history | trigger `trg_course_price` |
| Time slot of a group | trigger `trg_group_time_slot` |

## Security

- The website connects as **`web_app`** (students and visitors) or **`web_admin`** (when the admin is logged in). Both can use only views and procedures; neither can read password hashes, and `web_admin` can change only the `price_kgs` column of `courses`.
- Every query uses `%s` parameters, so user input is never pasted into SQL (no SQL injection).
  `python injection_demo.py` shows it: the same search written with string concatenation leaks all 17 courses for `x' OR '1'='1`, the parameterized version returns 0 rows, and a `UNION` attack on password hashes is blocked by `web_app`'s permissions.
- Admin pages check the role and return **403 Forbidden** to students.
