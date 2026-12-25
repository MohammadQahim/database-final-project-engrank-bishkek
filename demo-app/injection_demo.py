"""
EngRank Bishkek - SQL injection demo (run it yourself: python injection_demo.py)

Shows the same course search written two ways, connected as the website's
limited database user web_app:
  1. VULNERABLE: user input pasted into the SQL text (string concatenation)
  2. SAFE:       user input sent as a parameter (%s), which is what app.py does

Two attacks:
  Attack 1: ' OR '1'='1          -> tries to return ALL rows
  Attack 2: UNION SELECT ...      -> tries to steal emails and password hashes
"""
import os
import psycopg2

DB = dict(host=os.getenv("PGHOST", "localhost"), port=int(os.getenv("PGPORT", "5432")),
          dbname=os.getenv("PGDATABASE", "engrank"), user="web_app", password="WebApp#2026")

ATTACKS = {
    "Normal search": "IELTS Intensive",
    "Attack 1 (OR 1=1)": "x' OR '1'='1",
    "Attack 2 (UNION, steal passwords)": "x' UNION SELECT email, password_hash FROM app_users --",
}


def vulnerable(cur, text):
    sql = "SELECT title, price_kgs::text FROM course_catalog WHERE title = '" + text + "'"
    cur.execute(sql)                       # input becomes part of the SQL command
    return cur.fetchall()


def safe(cur, text):
    cur.execute("SELECT title, price_kgs::text FROM course_catalog WHERE title = %s", (text,))
    return cur.fetchall()                  # input is only ever a value


for name, text in ATTACKS.items():
    print(f"\n=== {name}:  input = {text!r}")
    for label, fn in (("VULNERABLE", vulnerable), ("SAFE      ", safe)):
        conn = psycopg2.connect(**DB)
        try:
            with conn.cursor() as cur:
                rows = fn(cur, text)
            print(f"  {label} -> {len(rows)} rows" + (f"  e.g. {rows[0]}" if rows else ""))
        except psycopg2.Error as e:
            print(f"  {label} -> blocked: {e.diag.message_primary}")
        finally:
            conn.close()
