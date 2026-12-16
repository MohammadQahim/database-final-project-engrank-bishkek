-- =====================================================================
-- EngRank Bishkek: Rating English Courses by Student Results and Reviews
-- File: 01_schema.sql  -  creates all tables (PostgreSQL)
-- All data in this project is fictional (AI-generated).
-- =====================================================================

DROP TABLE IF EXISTS reviews, exam_results, payments, enrollments, students,
                     class_groups, teachers, courses, levels, centers,
                     districts CASCADE;

-- 1. Bishkek's 4 administrative districts
CREATE TABLE districts (
    district_id   SERIAL PRIMARY KEY,
    name          VARCHAR(50) NOT NULL UNIQUE
);

-- 2. English language centers in Bishkek
CREATE TABLE centers (
    center_id     SERIAL PRIMARY KEY,
    district_id   INT NOT NULL REFERENCES districts(district_id),
    name          VARCHAR(100) NOT NULL UNIQUE,
    address       VARCHAR(150) NOT NULL,
    phone         VARCHAR(20)  NOT NULL,
    opened_date   DATE NOT NULL
);

-- 3. CEFR levels (A1 .. C2)
CREATE TABLE levels (
    level_id      SERIAL PRIMARY KEY,
    code          VARCHAR(2)  NOT NULL UNIQUE,
    name          VARCHAR(50) NOT NULL,
    description   TEXT
);

-- 4. Courses (a course type at a given level)
CREATE TABLE courses (
    course_id      SERIAL PRIMARY KEY,
    level_id       INT NOT NULL REFERENCES levels(level_id),
    title          VARCHAR(100) NOT NULL,
    course_type    VARCHAR(30)  NOT NULL
                   CHECK (course_type IN ('General English','IELTS Preparation',
                                          'Kids English','Business English',
                                          'Speaking Club','TOEFL Preparation')),
    duration_weeks INT NOT NULL CHECK (duration_weeks > 0),
    price_kgs      NUMERIC(10,2) NOT NULL CHECK (price_kgs > 0),
    UNIQUE (title, level_id)
);

-- 5. Teachers (each works at one center)
CREATE TABLE teachers (
    teacher_id     SERIAL PRIMARY KEY,
    center_id      INT NOT NULL REFERENCES centers(center_id),
    full_name      VARCHAR(100) NOT NULL,
    email          VARCHAR(100) NOT NULL UNIQUE,
    qualification  VARCHAR(30)  NOT NULL
                   CHECK (qualification IN ('CELTA','DELTA','TESOL','TEFL','Bachelor in English')),
    hire_date      DATE NOT NULL
);

-- 6. Class groups: one run of a course at a center, taught by a teacher
CREATE TABLE class_groups (
    group_id       SERIAL PRIMARY KEY,
    course_id      INT NOT NULL REFERENCES courses(course_id),
    center_id      INT NOT NULL REFERENCES centers(center_id),
    teacher_id     INT NOT NULL REFERENCES teachers(teacher_id),
    group_code     VARCHAR(20) NOT NULL UNIQUE,
    start_date     DATE NOT NULL,
    end_date       DATE NOT NULL,
    schedule       VARCHAR(50) NOT NULL,
    max_students   INT NOT NULL CHECK (max_students BETWEEN 4 AND 20),
    CHECK (end_date > start_date)
);

-- 7. Students
CREATE TABLE students (
    student_id     SERIAL PRIMARY KEY,
    full_name      VARCHAR(100) NOT NULL,
    gender         CHAR(1) NOT NULL CHECK (gender IN ('M','F')),
    birth_date     DATE NOT NULL,
    phone          VARCHAR(20) NOT NULL UNIQUE,
    email          VARCHAR(100) UNIQUE,
    district_id    INT NOT NULL REFERENCES districts(district_id), -- where the student lives
    registered_at  DATE NOT NULL
);

-- 8. Enrollments: resolves the M:N between students and class_groups
CREATE TABLE enrollments (
    enrollment_id  SERIAL PRIMARY KEY,
    student_id     INT NOT NULL REFERENCES students(student_id),
    group_id       INT NOT NULL REFERENCES class_groups(group_id),
    enroll_date    DATE NOT NULL,
    status         VARCHAR(10) NOT NULL DEFAULT 'active'
                   CHECK (status IN ('active','completed','dropped')),
    UNIQUE (student_id, group_id)          -- a student can't join the same group twice
);

-- 9. Payments (an enrollment can be paid in one or more parts)
CREATE TABLE payments (
    payment_id     SERIAL PRIMARY KEY,
    enrollment_id  INT NOT NULL REFERENCES enrollments(enrollment_id),
    amount_kgs     NUMERIC(10,2) NOT NULL CHECK (amount_kgs > 0),
    paid_at        DATE NOT NULL,
    method         VARCHAR(10) NOT NULL
                   CHECK (method IN ('cash','card','mbank','odengi','elsom'))
);

-- 10. Final exam result (one per completed enrollment)
CREATE TABLE exam_results (
    result_id      SERIAL PRIMARY KEY,
    enrollment_id  INT NOT NULL UNIQUE REFERENCES enrollments(enrollment_id),
    exam_date      DATE NOT NULL,
    score          INT NOT NULL CHECK (score BETWEEN 0 AND 100),
    passed         BOOLEAN NOT NULL
);

-- 11. Student reviews (one per enrollment, ratings 1-5)
CREATE TABLE reviews (
    review_id         SERIAL PRIMARY KEY,
    enrollment_id     INT NOT NULL UNIQUE REFERENCES enrollments(enrollment_id),
    teaching_rating   SMALLINT NOT NULL CHECK (teaching_rating  BETWEEN 1 AND 5),
    materials_rating  SMALLINT NOT NULL CHECK (materials_rating BETWEEN 1 AND 5),
    value_rating      SMALLINT NOT NULL CHECK (value_rating     BETWEEN 1 AND 5),
    comment           TEXT,
    review_date       DATE NOT NULL
);
