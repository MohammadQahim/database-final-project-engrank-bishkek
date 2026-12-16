"""
EngRank Bishkek - fictional data generator.
Produces sql/02_data.sql. All names, centers and numbers are invented.
Run:  python3 scripts/generate_data.py
"""
import random
from datetime import date, timedelta

random.seed(2026)
TODAY = date(2026, 12, 17)
OUT = "sql/02_data.sql"


def q(v):
    """Format a Python value as a SQL literal."""
    if v is None:
        return "NULL"
    if isinstance(v, bool):
        return "TRUE" if v else "FALSE"
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, date):
        return f"'{v.isoformat()}'"
    return "'" + str(v).replace("'", "''") + "'"


def insert(table, cols, rows, chunk=500):
    out = []
    for i in range(0, len(rows), chunk):
        part = rows[i:i + chunk]
        vals = ",\n".join("(" + ", ".join(q(v) for v in r) + ")" for r in part)
        out.append(f"INSERT INTO {table} ({', '.join(cols)}) VALUES\n{vals};\n")
    return "\n".join(out)


def rand_date(a, b):
    return a + timedelta(days=random.randint(0, (b - a).days))


# ---------------------------------------------------------------- districts
districts = ["Leninsky", "Oktyabrsky", "Pervomaisky", "Sverdlovsky"]

# ---------------------------------------------------------------- centers
# (name, district_id, address, hidden quality: exam mean, rating mean, dropout prob)
centers = [
    ("Bishkek English Hub",        2, "Chui Ave 155",          78, 4.5, 0.06),
    ("Ala-Too Language Academy",   1, "Manas Ave 40",          74, 4.2, 0.09),
    ("Silk Road English Center",   3, "Kievskaya St 96",       69, 3.9, 0.12),
    ("Tunduk English School",      4, "Jibek Jolu Ave 405",    63, 3.4, 0.20),
    ("Manas Language Institute",   1, "Toktogul St 125",       76, 4.0, 0.08),
    ("Chui English Studio",        2, "Isanova St 78",         66, 4.3, 0.10),
    ("Sky Bridge English Club",    3, "Moskovskaya St 189",    71, 3.7, 0.14),
    ("Issyk Language Center",      4, "Akhunbaeva St 119",     60, 3.2, 0.24),
    ("Archa English Academy",      1, "Ibraimova St 24",       73, 4.4, 0.07),
    ("Tengri Speaking School",     2, "Frunze St 340",         67, 3.6, 0.16),
]
center_rows = []
for i, (n, d, addr, *_ ) in enumerate(centers, 1):
    center_rows.append((i, d, n, addr, f"+996 312 {random.randint(300,699)} {random.randint(100,999)}",
                        rand_date(date(2008, 1, 1), date(2021, 12, 31))))

# ---------------------------------------------------------------- levels
levels = [
    ("A1", "Beginner",            "Can understand and use very basic everyday expressions."),
    ("A2", "Elementary",          "Can communicate in simple, routine tasks."),
    ("B1", "Intermediate",        "Can deal with most everyday situations and describe experiences."),
    ("B2", "Upper-Intermediate",  "Can interact with fluency and understand complex texts."),
    ("C1", "Advanced",            "Can use language flexibly for social, academic and professional purposes."),
    ("C2", "Proficiency",         "Can understand virtually everything heard or read with ease."),
]
LV = {code: i for i, (code, *_ ) in enumerate(levels, 1)}

# ---------------------------------------------------------------- courses
# (title, type, level, weeks, price KGS)
courses = [
    ("General English A1",   "General English",   "A1", 12, 9000),
    ("General English A2",   "General English",   "A2", 12, 9500),
    ("General English B1",   "General English",   "B1", 14, 11000),
    ("General English B2",   "General English",   "B2", 14, 12000),
    ("General English C1",   "General English",   "C1", 16, 14000),
    ("IELTS Foundation",     "IELTS Preparation", "B1", 10, 15000),
    ("IELTS Intensive",      "IELTS Preparation", "B2", 10, 18000),
    ("IELTS Advanced 7+",    "IELTS Preparation", "C1", 8,  20000),
    ("Kids English Starter", "Kids English",      "A1", 16, 8000),
    ("Kids English Movers",  "Kids English",      "A2", 16, 8500),
    ("Business English",     "Business English",  "B1", 12, 16000),
    ("Business English Pro", "Business English",  "B2", 12, 18000),
    ("Speaking Club A2",     "Speaking Club",     "A2", 6,  4000),
    ("Speaking Club B1",     "Speaking Club",     "B1", 6,  4500),
    ("Speaking Club B2",     "Speaking Club",     "B2", 6,  5000),
    ("TOEFL Preparation",    "TOEFL Preparation", "B2", 10, 19000),
    ("Proficiency Master",   "General English",   "C2", 16, 17000),
]
course_rows = [(i, LV[lv], t, ty, w, p) for i, (t, ty, lv, w, p) in enumerate(courses, 1)]

# ---------------------------------------------------------------- names
m_first = ["Aibek", "Bakyt", "Nurlan", "Azamat", "Emir", "Daniyar", "Timur", "Ruslan", "Erlan", "Bekzat",
           "Arsen", "Kanat", "Talgat", "Ulan", "Maksat", "Adilet", "Islam", "Nursultan", "Dmitry", "Alexey",
           "Sergey", "Ilya", "Artem", "Kirill", "Bolot", "Almaz", "Chyngyz", "Eldiyar", "Askar", "Marat"]
f_first = ["Aigerim", "Aizada", "Nurzhan", "Begimai", "Asel", "Kanykei", "Aidana", "Meerim", "Zhibek", "Aliya",
           "Cholpon", "Elnura", "Gulnara", "Saltanat", "Aruuke", "Nazira", "Aizhan", "Dinara", "Anastasia",
           "Elena", "Olga", "Maria", "Daria", "Sofia", "Alina", "Kunduz", "Bermet", "Ainura", "Tolgonai", "Altynai"]
last = ["Toktogulov", "Abdyldaev", "Asanov", "Sadykov", "Mamytov", "Bekov", "Usenov", "Jumabaev", "Osmonov",
        "Kadyrov", "Isakov", "Akmatov", "Omurbekov", "Turdubaev", "Sultanov", "Alymkulov", "Imanaliev",
        "Kasymov", "Ismailov", "Nurmatov", "Ivanov", "Petrov", "Smirnov", "Kuznetsov", "Popov", "Sokolov",
        "Kim", "Li", "Tsoi", "Shamshiev", "Baktybekov", "Duishenaliev", "Zhusupov", "Kenzhebaev"]


def fem(surname):
    if surname in ("Kim", "Li", "Tsoi"):
        return surname
    return surname + "a"


def person(gender):
    s = random.choice(last)
    if gender == "M":
        return f"{random.choice(m_first)} {s}"
    return f"{random.choice(f_first)} {fem(s)}"


def slug(name):
    return name.lower().replace(" ", "").replace("-", "")


# ---------------------------------------------------------------- teachers
quals = ["CELTA", "DELTA", "TESOL", "TEFL", "Bachelor in English"]
teacher_rows, teacher_skill, teachers_by_center = [], {}, {}
used_emails = set()
tid = 0
for cid in range(1, len(centers) + 1):
    teachers_by_center[cid] = []
    for _ in range(4):
        tid += 1
        g = random.choice("MF")
        name = person(g)
        first, sur = name.split()
        email = f"{first[0].lower()}.{sur.lower()}@{slug(centers[cid-1][0])}.kg"
        n = 2
        while email in used_emails:
            email = f"{first[0].lower()}.{sur.lower()}{n}@{slug(centers[cid-1][0])}.kg"
            n += 1
        used_emails.add(email)
        qual = random.choices(quals, weights=[3, 1, 3, 2, 3])[0]
        teacher_rows.append((tid, cid, name, email, qual, rand_date(center_rows[cid-1][5], date(2025, 9, 1))))
        # skill offset: DELTA/CELTA teachers a bit stronger
        teacher_skill[tid] = random.gauss(0, 3) + {"DELTA": 4, "CELTA": 2}.get(qual, 0)
        teachers_by_center[cid].append(tid)

# ---------------------------------------------------------------- class groups
schedules = ["Mon/Wed/Fri 09:00", "Mon/Wed/Fri 15:00", "Mon/Wed/Fri 18:30",
             "Tue/Thu/Sat 10:00", "Tue/Thu/Sat 16:00", "Tue/Thu 19:00", "Sat/Sun 11:00"]
group_rows = []
gid = 0
for cid in range(1, len(centers) + 1):
    offered = random.sample(range(1, len(courses) + 1), k=random.randint(9, 13))
    for _ in range(random.randint(16, 24)):
        gid += 1
        crs = random.choice(offered)
        start = rand_date(date(2024, 1, 8), date(2027, 1, 20))
        end = start + timedelta(weeks=course_rows[crs-1][4])
        code = f"{''.join(w[0] for w in centers[cid-1][0].split()[:2]).upper()}-{gid:03d}"
        group_rows.append((gid, crs, cid, random.choice(teachers_by_center[cid]), code,
                           start, end, random.choice(schedules), random.choice([8, 10, 12, 12, 14, 15])))

# ---------------------------------------------------------------- students
N_STUDENTS = 1500
student_rows = []
kids_pool, adult_pool = [], []
for sid in range(1, N_STUDENTS + 1):
    g = random.choice("MF")
    kid = sid <= 250
    bd = rand_date(date(2013, 1, 1), date(2018, 12, 31)) if kid else rand_date(date(1980, 1, 1), date(2009, 6, 30))
    (kids_pool if kid else adult_pool).append(sid)
    name = person(g)
    phone = f"+996 {random.choice(['500','550','700','701','705','707','755','770','777','990','995','999'])} {sid:03d} {random.randint(100,999)}"
    email = None if kid else f"{name.split()[0].lower()}.{name.split()[1].lower()}{sid}@mail.kg"
    student_rows.append([sid, name, g, bd, phone, email, random.randint(1, 4), None])

# ---------------------------------------------------------------- enrollments / payments / exams / reviews
comments_good = ["Great teacher, very clear explanations.", "I improved my speaking a lot.",
                 "Interesting lessons and friendly atmosphere.", "Got the score I needed, thank you!",
                 "Well organized course, useful materials.", "Highly recommend this center."]
comments_mid = ["Good course but a bit expensive.", "Lessons were okay, sometimes boring.",
                "Teacher was good, materials could be better.", "Average experience overall."]
comments_bad = ["Too many students in the group.", "Lessons were often cancelled.",
                "Not worth the price.", "I didn't feel any progress."]
methods = ["cash", "card", "mbank", "odengi", "elsom"]

enr_rows, pay_rows, exam_rows, rev_rows = [], [], [], []
first_enroll = {}
eid = pid = rid = vid = 0
for (g_id, crs, cid, t, code, start, end, sched, cap) in group_rows:
    if start > TODAY + timedelta(days=21):
        continue                                   # registration not open yet
    exam_mu, rate_mu, drop_p = centers[cid-1][3], centers[cid-1][4], centers[cid-1][5]
    pool = kids_pool if courses[crs-1][1] == "Kids English" else adult_pool
    n = random.randint(max(4, int(cap * 0.6)), cap)
    price = course_rows[crs-1][5]
    for sid in random.sample(pool, n):
        eid += 1
        ed = start - timedelta(days=random.randint(1, 21))
        if end < TODAY:
            status = "dropped" if random.random() < drop_p else "completed"
        elif start <= TODAY:
            status = "dropped" if random.random() < drop_p / 3 else "active"
        else:
            status = "active"
        enr_rows.append((eid, sid, g_id, ed, status))
        first_enroll[sid] = min(first_enroll.get(sid, ed), ed)

        # payments
        mid = start + (end - start) / 2
        if status == "dropped":
            pid += 1
            pay_rows.append((pid, eid, round(price * 0.5, 2), ed, random.choice(methods)))
        elif random.random() < 0.6:
            pid += 1
            pay_rows.append((pid, eid, price, ed, random.choice(methods)))
        else:                                       # two installments; 2nd only if already due
            pid += 1
            pay_rows.append((pid, eid, round(price * 0.5, 2), ed, random.choice(methods)))
            if mid <= TODAY:
                pid += 1
                pay_rows.append((pid, eid, round(price * 0.5, 2), mid, random.choice(methods)))

        # exam result for completed
        if status == "completed":
            rid += 1
            score = int(max(25, min(100, random.gauss(exam_mu + teacher_skill[t], 10))))
            exam_rows.append((rid, eid, end, score, score >= 60))

        # review: most completed students, some dropped students
        if (status == "completed" and random.random() < 0.85) or (status == "dropped" and random.random() < 0.4):
            vid += 1
            base = rate_mu + teacher_skill[t] / 8 - (1.0 if status == "dropped" else 0)
            r = lambda: int(max(1, min(5, round(random.gauss(base, 0.7)))))
            tr, mr, vr = r(), r(), r()
            avg = (tr + mr + vr) / 3
            pool_c = comments_good if avg >= 4 else comments_mid if avg >= 3 else comments_bad
            cmt = random.choice(pool_c) if random.random() < 0.7 else None
            rd = end + timedelta(days=random.randint(0, 10)) if status == "completed" \
                else rand_date(start, min(end, TODAY))
            vid_row = (vid, eid, tr, mr, vr, cmt, min(rd, TODAY))
            rev_rows.append(vid_row)

# registration date = a little before first enrollment; unused students get a recent date
for s in student_rows:
    fe = first_enroll.get(s[0])
    s[7] = fe - timedelta(days=random.randint(0, 30)) if fe else rand_date(date(2025, 1, 1), TODAY)

# ---------------------------------------------------------------- write SQL
with open(OUT, "w") as f:
    f.write("-- =====================================================================\n"
            "-- EngRank Bishkek - 02_data.sql\n"
            "-- FICTIONAL data generated by scripts/generate_data.py (AI-generated).\n"
            "-- Center names, people, scores and reviews are invented.\n"
            "-- Run after 01_schema.sql\n"
            "-- =====================================================================\n\nBEGIN;\n\n")
    f.write(insert("districts", ["district_id", "name"], [(i, d) for i, d in enumerate(districts, 1)]))
    f.write(insert("centers", ["center_id", "district_id", "name", "address", "phone", "opened_date"], center_rows))
    f.write(insert("levels", ["level_id", "code", "name", "description"],
                   [(i, *l) for i, l in enumerate(levels, 1)]))
    f.write(insert("courses", ["course_id", "level_id", "title", "course_type", "duration_weeks", "price_kgs"], course_rows))
    f.write(insert("teachers", ["teacher_id", "center_id", "full_name", "email", "qualification", "hire_date"], teacher_rows))
    f.write(insert("class_groups", ["group_id", "course_id", "center_id", "teacher_id", "group_code",
                                    "start_date", "end_date", "schedule", "max_students"], group_rows))
    f.write(insert("students", ["student_id", "full_name", "gender", "birth_date", "phone", "email",
                                "district_id", "registered_at"], [tuple(s) for s in student_rows]))
    f.write(insert("enrollments", ["enrollment_id", "student_id", "group_id", "enroll_date", "status"], enr_rows))
    f.write(insert("payments", ["payment_id", "enrollment_id", "amount_kgs", "paid_at", "method"], pay_rows))
    f.write(insert("exam_results", ["result_id", "enrollment_id", "exam_date", "score", "passed"], exam_rows))
    f.write(insert("reviews", ["review_id", "enrollment_id", "teaching_rating", "materials_rating",
                               "value_rating", "comment", "review_date"], rev_rows))
    f.write("\n-- move SERIAL counters past the inserted ids\n")
    for t, c in [("districts", "district_id"), ("centers", "center_id"), ("levels", "level_id"),
                 ("courses", "course_id"), ("teachers", "teacher_id"), ("class_groups", "group_id"),
                 ("students", "student_id"), ("enrollments", "enrollment_id"), ("payments", "payment_id"),
                 ("exam_results", "result_id"), ("reviews", "review_id")]:
        f.write(f"SELECT setval(pg_get_serial_sequence('{t}','{c}'), (SELECT MAX({c}) FROM {t}));\n")
    f.write("\nCOMMIT;\n")

print(f"centers={len(center_rows)} teachers={len(teacher_rows)} groups={len(group_rows)} "
      f"students={len(student_rows)} enrollments={len(enr_rows)} payments={len(pay_rows)} "
      f"exams={len(exam_rows)} reviews={len(rev_rows)}")
