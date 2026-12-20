"""
EngRank Bishkek - local demo website (independent rating of English centers in Bishkek)
Runs on your own computer only: http://127.0.0.1:5000

  * Students sign up with email, take a level test, save study preferences and get the best
    course options; they can review centers, report wrong info and ask questions.
  * The admin (neutral editor) enters data from centers' websites and surveys, approves reviews,
    resolves reports and answers questions.

Start:  python app.py
"""
import os
from contextlib import closing
from functools import wraps

import psycopg2
import psycopg2.extras
from flask import Flask, render_template, request, redirect, url_for, session, flash, abort

# ---------------------------------------------------------------- settings
DB = {
    "host":   os.getenv("PGHOST", "localhost"),
    "port":   int(os.getenv("PGPORT", "5432")),
    "dbname": os.getenv("PGDATABASE", "engrank"),
}
# two database users from 07_web_app.sql (least privilege)
DB_USERS = {
    "student": ("web_app",   "WebApp#2026"),     # read only + sign up + log in
    "admin":   ("web_admin", "WebAdmin#2026"),   # + enter data
}

app = Flask(__name__)
app.secret_key = "engrank-local-demo-key"

COURSE_TYPES = ["General English", "IELTS Preparation", "Kids English",
                "Business English", "Speaking Club", "TOEFL Preparation"]


def connect():
    """Connect as web_admin if the admin is logged in, otherwise as web_app."""
    role = session.get("user", {}).get("role", "student")
    user, password = DB_USERS[role]
    return psycopg2.connect(user=user, password=password, **DB)


def query(sql, params=None, one=False):
    """Run a SELECT; rows come back as dictionaries. %s placeholders prevent SQL injection."""
    with closing(connect()) as conn, conn, conn.cursor(cursor_factory=psycopg2.extras.RealDictCursor) as cur:
        cur.execute(sql, params)
        rows = cur.fetchall()
    return (rows[0] if rows else None) if one else rows


def execute(sql, params=None):
    """Run an INSERT/UPDATE/CALL in one transaction. Returns (ok, message)."""
    try:
        # 'with conn' = COMMIT on success, ROLLBACK on error; closing() closes the connection
        with closing(connect()) as conn, conn, conn.cursor() as cur:
            cur.execute(sql, params)
            result = cur.fetchone() if cur.description else None
        return True, result
    except psycopg2.Error as e:
        return False, (e.diag.message_primary or str(e))


def login_required(view):
    @wraps(view)
    def wrapper(*args, **kwargs):
        if "user" not in session:
            return redirect(url_for("login"))
        return view(*args, **kwargs)
    return wrapper


def admin_required(view):
    @wraps(view)
    def wrapper(*args, **kwargs):
        if session.get("user", {}).get("role") != "admin":
            abort(403)
        return view(*args, **kwargs)
    return login_required(wrapper)


# ---------------------------------------------------------------- accounts
@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        user = query("SELECT * FROM check_login(%s, %s)",
                     (request.form["email"], request.form["password"]), one=True)
        if user:
            session["user"] = dict(user)
            return redirect(url_for("admin") if user["role"] == "admin" else url_for("find"))
        flash("Wrong email or password.", "error")
    return render_template("login.html")


@app.route("/signup", methods=["GET", "POST"])
def signup():
    if request.method == "POST":
        f = request.form
        ok, msg = execute("SELECT register_user(%s, %s, %s, %s, %s, %s, %s)",
                          (f["email"], f["full_name"], f["password"], f["phone"],
                           f["gender"], f["birth_date"], f["district_id"]))
        if ok:
            flash("Account created. You can log in now.", "ok")
            return redirect(url_for("login"))
        flash(msg, "error")
    districts = query("SELECT district_id, name FROM districts ORDER BY name")
    return render_template("signup.html", districts=districts)


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))


# ---------------------------------------------------------------- student pages (view only)
@app.route("/")
@login_required
def ranking():
    periods = [r["period"] for r in query(
        "SELECT DISTINCT period FROM center_quality_by_period ORDER BY period DESC")]
    period = request.args.get("period", periods[0] if periods else "all")
    if period == "all" or period not in periods:
        period = "all"
        centers = query("""SELECT RANK() OVER (ORDER BY quality_score DESC) AS rank, *
                           FROM center_quality ORDER BY rank""")
    else:
        centers = query("""SELECT RANK() OVER (ORDER BY quality_score DESC) AS rank, *
                           FROM center_quality_by_period WHERE period = %s ORDER BY rank""", (period,))
    return render_template("ranking.html", centers=centers, periods=periods, period=period)


@app.route("/by-type")
@login_required
def by_type():
    course_type = request.args.get("type", "IELTS Preparation")
    if course_type not in COURSE_TYPES:
        course_type = "IELTS Preparation"
    rows = query("""SELECT RANK() OVER (ORDER BY quality_score DESC) AS rank, *
                    FROM course_type_ranking WHERE course_type = %s ORDER BY rank""", (course_type,))
    return render_template("by_type.html", rows=rows, course_type=course_type, types=COURSE_TYPES)


@app.route("/courses")
@login_required
def courses():
    rows = query("SELECT * FROM course_catalog ORDER BY course_type, level, price_kgs")
    return render_template("courses.html", rows=rows)


@app.route("/center/<int:center_id>")
@login_required
def center(center_id):
    c = query("""SELECT q.*, c.address, c.phone, c.opened_date
                 FROM center_quality q JOIN centers c ON c.center_id = q.center_id
                 WHERE q.center_id = %s""", (center_id,), one=True)
    if not c:                                    # a new center with no survey data yet
        c = query("""SELECT c.center_id, c.name AS center, d.name AS district, c.address, c.phone,
                            c.opened_date, NULL AS quality_score
                     FROM centers c JOIN districts d ON d.district_id = c.district_id
                     WHERE c.center_id = %s""", (center_id,), one=True)
    if not c:
        abort(404)
    history = query("""SELECT period, quality_score FROM center_quality_by_period
                       WHERE center_id = %s ORDER BY period""", (center_id,))
    offered = query("SELECT * FROM center_courses WHERE center_id = %s ORDER BY price_kgs", (center_id,))
    teachers = query("""SELECT * FROM center_teachers WHERE center_id = %s
                        ORDER BY avg_exam_score DESC NULLS LAST""", (center_id,))
    reviews = query("""SELECT * FROM center_reviews WHERE center_id = %s AND comment IS NOT NULL
                       ORDER BY review_date DESC LIMIT 6""", (center_id,))
    upcoming = query("SELECT * FROM center_upcoming WHERE center_id = %s ORDER BY start_date", (center_id,))
    qa = query("SELECT * FROM center_qa WHERE center_id = %s ORDER BY answered_at DESC LIMIT 5", (center_id,))
    reviewable = query("""SELECT * FROM reviewable_groups WHERE center_id = %s
                          ORDER BY end_date DESC""", (center_id,))
    return render_template("center.html", c=c, history=history, offered=offered, teachers=teachers,
                           reviews=reviews, upcoming=upcoming, qa=qa, reviewable=reviewable)


# ---------------------------------------------------------------- student actions
def student_required(view):
    @wraps(view)
    def wrapper(*args, **kwargs):
        if session.get("user", {}).get("role") != "student":
            abort(403)
        return view(*args, **kwargs)
    return login_required(wrapper)


def uid():
    return session["user"]["user_id"]


def back(ok, msg, success_text, endpoint, **kw):
    flash(success_text if ok else msg, "ok" if ok else "error")
    return redirect(url_for(endpoint, **kw))


@app.route("/find")
@student_required
def find():
    history = query("SELECT * FROM level_history WHERE user_id = %s ORDER BY taken_at DESC", (uid(),))
    prefs = query("SELECT * FROM student_preferences WHERE user_id = %s", (uid(),), one=True)
    districts = query("SELECT district_id, name FROM districts ORDER BY name")
    recs, rec_error = [], None
    if history and prefs:
        try:
            recs = query("SELECT * FROM recommend_courses(%s)", (uid(),))
        except psycopg2.Error as e:
            rec_error = e.diag.message_primary
    return render_template("find.html", history=history, prefs=prefs, districts=districts,
                           recs=recs, rec_error=rec_error, types=COURSE_TYPES)


@app.route("/test", methods=["GET", "POST"])
@student_required
def level_test():
    questions = query("""SELECT question_id, question, option_a, option_b, option_c, option_d
                         FROM test_questions ORDER BY question_id""")
    if request.method == "POST":
        ids = [q["question_id"] for q in questions]
        answers = [request.form.get(f"q{i}", "") for i in ids]
        result = query("SELECT * FROM submit_level_test(%s, %s, %s)", (uid(), ids, answers), one=True)
        flash(f"Your level is {result['level_code']} ({result['score']} of {len(ids)} correct).", "ok")
        return redirect(url_for("find"))
    return render_template("test.html", questions=questions)


@app.route("/preferences", methods=["POST"])
@student_required
def preferences():
    f = request.form
    ok, msg = execute("CALL save_preferences(%s, %s, %s, %s, %s, %s, %s)",
                      (uid(), f["goal"], f["time_slot"], f["format"], f["teacher_type"],
                       f["district_id"] or None, f["max_budget"]))
    return back(ok, msg, "Preferences saved. Here are your best options.", "find")


@app.route("/center/<int:center_id>/review", methods=["POST"])
@student_required
def submit_review(center_id):
    f = request.form
    ok, msg = execute("CALL submit_site_review(%s, %s, %s, %s, %s, %s, %s)",
                      (uid(), f["group_id"], f["teaching"], f["materials"], f["value"],
                       f["exam_score"] or None, f["comment"]))
    return back(ok, msg, "Thank you! Your review was sent to the admin for approval.", "center", center_id=center_id)


@app.route("/center/<int:center_id>/report", methods=["POST"])
@student_required
def report(center_id):
    ok, msg = execute("CALL submit_report(%s, %s, %s, %s)",
                      (uid(), center_id, request.form["topic"], request.form["message"]))
    return back(ok, msg, "Report sent. The admin will check it.", "center", center_id=center_id)


@app.route("/center/<int:center_id>/ask", methods=["POST"])
@student_required
def ask(center_id):
    ok, msg = execute("CALL ask_question(%s, %s, %s)", (uid(), center_id, request.form["question"]))
    return back(ok, msg, "Question sent. You will see the answer in My activity.", "center", center_id=center_id)


@app.route("/activity")
@student_required
def activity():
    rows = query("SELECT * FROM my_activity WHERE user_id = %s ORDER BY created_at DESC", (uid(),))
    return render_template("activity.html", rows=rows)


# ---------------------------------------------------------------- admin (data entry)
@app.route("/admin")
@admin_required
def admin():
    stats = query("""SELECT (SELECT COUNT(*) FROM centers)  AS centers,
                            (SELECT COUNT(*) FROM teachers) AS teachers,
                            (SELECT COUNT(*) FROM courses)  AS courses,
                            (SELECT COUNT(*) FROM app_users WHERE role = 'student') AS accounts""", one=True)
    centers = query("SELECT center_id, name FROM centers ORDER BY name")
    districts = query("SELECT district_id, name FROM districts ORDER BY name")
    course_list = query("SELECT course_id, title, price_kgs FROM courses ORDER BY title")
    pending = query("SELECT * FROM admin_pending_reviews ORDER BY created_at")
    reports = query("SELECT * FROM admin_open_reports ORDER BY created_at")
    questions = query("SELECT * FROM admin_open_questions ORDER BY asked_at")
    finished = query("""SELECT g.group_id, c.name AS center, co.title, g.end_date
                      FROM class_groups g
                      JOIN centers c  ON c.center_id  = g.center_id
                      JOIN courses co ON co.course_id = g.course_id
                      WHERE g.end_date <= CURRENT_DATE
                      ORDER BY c.name, g.end_date DESC""")
    teachers = query("""SELECT t.teacher_id, t.full_name, c.name AS center
                        FROM teachers t JOIN centers c ON c.center_id = t.center_id
                        ORDER BY c.name, t.full_name""")
    price_log = query("""SELECT h.changed_at, co.title, h.old_price, h.new_price
                         FROM course_price_history h JOIN courses co ON co.course_id = h.course_id
                         ORDER BY h.changed_at DESC LIMIT 5""")
    return render_template("admin.html", stats=stats, centers=centers, districts=districts,
                           courses=course_list, finished=finished, teachers=teachers, price_log=price_log,
                           pending=pending, reports=reports, questions=questions)


def done(ok, msg, success_text):
    flash(success_text if ok else "Not saved: " + msg, "ok" if ok else "error")
    return redirect(url_for("admin"))


@app.route("/admin/center", methods=["POST"])
@admin_required
def add_center():
    f = request.form
    ok, msg = execute("""INSERT INTO centers (district_id, name, address, phone, opened_date)
                         VALUES (%s, %s, %s, %s, %s)""",
                      (f["district_id"], f["name"], f["address"], f["phone"], f["opened_date"]))
    return done(ok, msg, f"Center '{f['name']}' added.")


@app.route("/admin/teacher", methods=["POST"])
@admin_required
def add_teacher():
    f = request.form
    ok, msg = execute("""INSERT INTO teachers (center_id, full_name, email, qualification, hire_date, is_native)
                         VALUES (%s, %s, %s, %s, %s, %s)""",
                      (f["center_id"], f["full_name"], f["email"], f["qualification"], f["hire_date"],
                       f.get("is_native") == "yes"))
    return done(ok, msg, f"Teacher '{f['full_name']}' added.")


@app.route("/admin/fee", methods=["POST"])
@admin_required
def change_fee():
    f = request.form
    ok, msg = execute("UPDATE courses SET price_kgs = %s WHERE course_id = %s",
                      (f["price_kgs"], f["course_id"]))
    return done(ok, msg, "Fee updated (old fee saved in the history).")


@app.route("/admin/group", methods=["POST"])
@admin_required
def add_group():
    f = request.form
    teacher_id, center_id = f["teacher"].split(":")
    ok, msg = execute("CALL add_group(%s, %s, %s, %s, %s, %s, %s)",
                      (center_id, f["course_id"], teacher_id, f["start_date"], f["schedule"],
                       f["max_students"], f["format"]))
    return done(ok, msg, "New group added. It can now appear in students' recommendations.")


@app.route("/admin/review/<int:review_id>", methods=["POST"])
@admin_required
def moderate_review(review_id):
    if request.form["action"] == "approve":
        ok, msg = execute("CALL approve_review(%s)", (review_id,))
        return done(ok, msg, "Review approved. It is now part of the ranking.")
    ok, msg = execute("CALL reject_review(%s, %s)", (review_id, request.form.get("note", "")))
    return done(ok, msg, "Review rejected.")


@app.route("/admin/report/<int:report_id>", methods=["POST"])
@admin_required
def resolve_report(report_id):
    ok, msg = execute("CALL resolve_report(%s, %s)", (report_id, request.form.get("note", "")))
    return done(ok, msg, "Report marked as resolved.")


@app.route("/admin/question/<int:question_id>", methods=["POST"])
@admin_required
def answer_question(question_id):
    ok, msg = execute("CALL answer_question(%s, %s)", (question_id, request.form["answer"]))
    return done(ok, msg, "Answer published on the center page.")


@app.route("/admin/survey", methods=["POST"])
@admin_required
def add_survey():
    f = request.form
    score = f["score"] if f["score"].strip() else None
    ok, msg = execute("CALL add_survey_response(%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)",
                      (f["group_id"], f["full_name"], f["gender"], f["birth_date"], f["phone"],
                       f["district_id"], score, f["teaching"], f["materials"], f["value"], f["comment"]))
    return done(ok, msg, "Survey response saved (student, enrollment, exam result and review in one transaction).")


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=5000, debug=False)       # local only
