-- NOTE (public copy): all lab demo passwords replaced with CHANGE_ME_demo_password.
-- Set your own passwords before running; never reuse these placeholders anywhere real.

-- ============================================================================
-- CSCY 3200: Database Systems — Week 6 Master Idempotent Build Script
-- Project : University Course Registration System
-- Team    : Pedro Fernandes | Guilherme Alves | Sabrina Shehreen
-- Topic   : Final Project Integration, Database Build Automation & System Testing
-- Target  : MySQL 8.0.18+ (InnoDB) / MySQL Workbench  (EXPLAIN ANALYZE needs 8.0.18+)
--
-- HOW TO RUN: open this single file in MySQL Workbench as an ADMIN account (root)
--             and click "Execute script" (lightning bolt), or from a terminal:
--                 mysql -u root -p < master_build.sql
--             It drops and rebuilds the whole environment from scratch, so it can be
--             re-run any number of times. LAB / DISPOSABLE SERVER ONLY: it drops the
--             database 'university_registration' and re-creates five demo accounts and
--             five roles (demo passwords below).
--
-- CONTENTS (integrates Milestones 1-5):
--   Section 1  System initialization & idempotent cleanup
--   Section 2  3NF relational schema DDL (Week 1 design / Week 2 DDL + Week 4 audit table)
--   Section 3  Mock data seeding (Week 2 seed: 254 rows in 8 tables)
--   Section 4  Views & privacy masking (Week 3 catalog + reports, Week 5 masked/row-filtered views)
--   Section 5  Stored procedures & ACID transactions (Week 4 + Week 5 self-service wrappers)
--   Section 6  Automated audit & validation triggers (Week 4)
--   Section 7  DBA security, RBAC & roles (Week 5)
--   Section 8  Secondary indexes & performance tuning (Week 5)
--   Section 9  Integration verification & system demonstration (self-checking tests)
-- ============================================================================

-- ----------------------------------------------------------------------------
-- SECTION 1: SYSTEM INITIALIZATION & IDEMPOTENT CLEANUP
-- ----------------------------------------------------------------------------
SET FOREIGN_KEY_CHECKS = 0;
SET SQL_MODE = 'STRICT_TRANS_TABLES,NO_ENGINE_SUBSTITUTION';

DROP DATABASE IF EXISTS university_registration;
CREATE DATABASE university_registration
    DEFAULT CHARACTER SET utf8mb4
    DEFAULT COLLATE utf8mb4_unicode_ci;

USE university_registration;

-- ----------------------------------------------------------------------------
-- SECTION 2: 3NF RELATIONAL SCHEMA DDL
-- ----------------------------------------------------------------------------
-- Create Parent Tables (Departments, Students, Professors, Courses, Classrooms),
-- then Child Tables & Junction Tables (Sections, Enrollments, Prerequisites),
-- then the technical audit table. Tables are created parents-first.

CREATE TABLE Departments (
  department_id   INT          NOT NULL AUTO_INCREMENT,
  department_code VARCHAR(12)  NOT NULL,
  department_name VARCHAR(100) NOT NULL,
  CONSTRAINT pk_departments PRIMARY KEY (department_id),
  CONSTRAINT uq_departments_code UNIQUE (department_code),
  CONSTRAINT uq_departments_name UNIQUE (department_name)
) ENGINE = InnoDB;

CREATE TABLE Students (
  student_id      INT          NOT NULL AUTO_INCREMENT,
  first_name      VARCHAR(60)  NOT NULL,
  last_name       VARCHAR(60)  NOT NULL,
  email           VARCHAR(120) NOT NULL,
  student_status  ENUM('Active','Inactive') NOT NULL DEFAULT 'Active',
  mysql_username  VARCHAR(80)  NULL,
  department_id   INT          NOT NULL,
  CONSTRAINT pk_students PRIMARY KEY (student_id),
  CONSTRAINT uq_students_email UNIQUE (email),
  CONSTRAINT uq_students_mysql_username UNIQUE (mysql_username),   -- UNIQUE allows many NULLs
  CONSTRAINT fk_students_department FOREIGN KEY (department_id)
    REFERENCES Departments (department_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE = InnoDB;

CREATE TABLE Professors (
  professor_id    INT          NOT NULL AUTO_INCREMENT,
  first_name      VARCHAR(60)  NOT NULL,
  last_name       VARCHAR(60)  NOT NULL,
  email           VARCHAR(120) NOT NULL,
  mysql_username  VARCHAR(80)  NULL,
  department_id   INT          NOT NULL,
  CONSTRAINT pk_professors PRIMARY KEY (professor_id),
  CONSTRAINT uq_professors_email UNIQUE (email),
  CONSTRAINT uq_professors_mysql_username UNIQUE (mysql_username),
  CONSTRAINT fk_professors_department FOREIGN KEY (department_id)
    REFERENCES Departments (department_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE = InnoDB;

CREATE TABLE Courses (
  course_id       INT          NOT NULL AUTO_INCREMENT,
  department_id   INT          NOT NULL,
  course_code     VARCHAR(16)  NOT NULL,
  course_title    VARCHAR(120) NOT NULL,
  credits         TINYINT      NOT NULL,
  is_active       BOOLEAN      NOT NULL DEFAULT TRUE,
  CONSTRAINT pk_courses PRIMARY KEY (course_id),
  CONSTRAINT uq_courses_code UNIQUE (course_code),
  CONSTRAINT chk_courses_credits CHECK (credits BETWEEN 1 AND 6),
  CONSTRAINT fk_courses_department FOREIGN KEY (department_id)
    REFERENCES Departments (department_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE = InnoDB;

CREATE TABLE Classrooms (
  classroom_id    INT          NOT NULL AUTO_INCREMENT,
  building        VARCHAR(80)  NOT NULL,
  room_number     VARCHAR(20)  NOT NULL,
  room_capacity   SMALLINT     NOT NULL,
  CONSTRAINT pk_classrooms PRIMARY KEY (classroom_id),
  CONSTRAINT uq_classrooms_room UNIQUE (building, room_number),
  CONSTRAINT chk_classrooms_capacity CHECK (room_capacity > 0)
) ENGINE = InnoDB;

CREATE TABLE Sections (
  section_id      INT          NOT NULL AUTO_INCREMENT,
  course_id       INT          NOT NULL,
  professor_id    INT          NOT NULL,
  classroom_id    INT          NOT NULL,
  section_number  VARCHAR(8)   NOT NULL,
  term            VARCHAR(12)  NOT NULL,
  academic_year   SMALLINT     NOT NULL,
  meeting_days    VARCHAR(7)   NOT NULL,
  start_time      TIME         NOT NULL,
  end_time        TIME         NOT NULL,
  capacity        SMALLINT     NOT NULL,
  section_status  ENUM('Open','Closed','Canceled') NOT NULL DEFAULT 'Open',
  CONSTRAINT pk_sections PRIMARY KEY (section_id),
  CONSTRAINT uq_sections_offering UNIQUE (course_id, section_number, term, academic_year),
  CONSTRAINT chk_sections_capacity CHECK (capacity > 0),
  CONSTRAINT chk_sections_times CHECK (start_time < end_time),
  CONSTRAINT chk_sections_term CHECK (term IN ('Spring','Summer','Fall')),
  CONSTRAINT chk_sections_year CHECK (academic_year BETWEEN 2000 AND 2100),
  CONSTRAINT fk_sections_course FOREIGN KEY (course_id)
    REFERENCES Courses (course_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_sections_professor FOREIGN KEY (professor_id)
    REFERENCES Professors (professor_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_sections_classroom FOREIGN KEY (classroom_id)
    REFERENCES Classrooms (classroom_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE = InnoDB;

CREATE TABLE Enrollments (
  enrollment_id   INT          NOT NULL AUTO_INCREMENT,
  student_id      INT          NOT NULL,
  section_id      INT          NOT NULL,
  enrollment_date DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
  status          ENUM('Enrolled','Dropped','Completed') NOT NULL DEFAULT 'Enrolled',
  final_grade     VARCHAR(2)   NULL,
  CONSTRAINT pk_enrollments PRIMARY KEY (enrollment_id),
  CONSTRAINT uq_enrollments_student_section UNIQUE (student_id, section_id),
  CONSTRAINT chk_enrollments_grade_values CHECK (final_grade IS NULL OR final_grade IN
      ('A','A-','B+','B','B-','C+','C','C-','D+','D','D-','F')),
  -- a grade exists exactly when the enrollment is Completed
  CONSTRAINT chk_enrollments_grade_status CHECK
      ((status = 'Completed' AND final_grade IS NOT NULL) OR (status <> 'Completed' AND final_grade IS NULL)),
  CONSTRAINT fk_enrollments_student FOREIGN KEY (student_id)
    REFERENCES Students (student_id)
    ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT fk_enrollments_section FOREIGN KEY (section_id)
    REFERENCES Sections (section_id)
    ON DELETE RESTRICT ON UPDATE CASCADE
) ENGINE = InnoDB;

-- Junction table: self-referencing M:N between Courses.
-- MySQL does not allow CASCADE / SET NULL actions on columns used in a CHECK
-- constraint, so both FKs use RESTRICT (the safer choice for catalog data anyway).
CREATE TABLE Prerequisites (
  course_id              INT NOT NULL,
  prerequisite_course_id INT NOT NULL,
  CONSTRAINT pk_prerequisites PRIMARY KEY (course_id, prerequisite_course_id),
  CONSTRAINT chk_prerequisites_not_self CHECK (course_id <> prerequisite_course_id),
  CONSTRAINT fk_prerequisites_course FOREIGN KEY (course_id)
    REFERENCES Courses (course_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT,
  CONSTRAINT fk_prerequisites_required FOREIGN KEY (prerequisite_course_id)
    REFERENCES Courses (course_id)
    ON DELETE RESTRICT ON UPDATE RESTRICT
) ENGINE = InnoDB;


-- Technical audit table (Week 4). It is deliberately NOT a business entity and has no
-- FK to Enrollments, so the event history can never be blocked by (or cascade from)
-- enrollment changes.
CREATE TABLE EnrollmentAudit (
    audit_id      BIGINT       NOT NULL AUTO_INCREMENT,
    enrollment_id INT          NOT NULL,
    student_id    INT          NOT NULL,
    section_id    INT          NOT NULL,
    event_type    ENUM('REGISTER','REACTIVATE','DROP','COMPLETE','GRADE_CHANGE','STATUS_CHANGE') NOT NULL,
    old_status    VARCHAR(12)  NULL,
    new_status    VARCHAR(12)  NOT NULL,
    old_grade     VARCHAR(2)   NULL,
    new_grade     VARCHAR(2)   NULL,
    changed_by    VARCHAR(255) NOT NULL,
    changed_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT pk_enrollment_audit PRIMARY KEY (audit_id),
    INDEX idx_audit_enrollment_date (enrollment_id, changed_at),
    INDEX idx_audit_section_date (section_id, changed_at)
) ENGINE = InnoDB;

-- Supporting indexes from Week 2 (FK columns are indexed automatically).
CREATE INDEX idx_enrollments_section_status ON Enrollments (section_id, status);
CREATE INDEX idx_sections_term_year        ON Sections (academic_year, term);

SET FOREIGN_KEY_CHECKS = 1;

-- ----------------------------------------------------------------------------
-- SECTION 3: MOCK DATA SEEDING
-- ----------------------------------------------------------------------------
-- Fictional data only. Explicit primary keys; parents are inserted before children.
-- Seeding happens BEFORE the Section 6 triggers exist, so EnrollmentAudit starts empty
-- and records only events that occur after the build.

-- Departments (4)
INSERT INTO Departments (department_id, department_code, department_name) VALUES
  (1, 'CS', 'Computer Science'),
  (2, 'MATH', 'Mathematics'),
  (3, 'BUAD', 'Business Administration'),
  (4, 'ENGL', 'English');

-- Classrooms (9) - capacities from 15 to 45
INSERT INTO Classrooms (classroom_id, building, room_number, room_capacity) VALUES
  (1, 'Science Hall', '101', 40),
  (2, 'Science Hall', '214', 30),
  (3, 'Tech Building', '120', 24),
  (4, 'Tech Building', '130', 20),
  (5, 'Business Hall', '105', 35),
  (6, 'Business Hall', '210', 28),
  (7, 'Humanities', '301', 25),
  (8, 'Humanities', '115', 45),
  (9, 'Library Annex', '12', 15);

-- Professors (10) - two have MySQL account names for identity checks
INSERT INTO Professors (professor_id, first_name, last_name, email, mysql_username, department_id) VALUES
  (1, 'Maria', 'Delgado', 'maria.delgado@example.edu', NULL, 1),
  (2, 'Henry', 'Okafor', 'henry.okafor@example.edu', 'prof_okafor', 1),
  (3, 'Priya', 'Raman', 'priya.raman@example.edu', NULL, 1),
  (4, 'Thomas', 'Whitaker', 'thomas.whitaker@example.edu', NULL, 2),
  (5, 'Linda', 'Zhang', 'linda.zhang@example.edu', 'prof_zhang', 2),
  (6, 'Samuel', 'Barros', 'samuel.barros@example.edu', NULL, 3),
  (7, 'Aisha', 'Karimi', 'aisha.karimi@example.edu', NULL, 3),
  (8, 'Gregory', 'Lindqvist', 'gregory.lindqvist@example.edu', NULL, 3),
  (9, 'Elena', 'Moretti', 'elena.moretti@example.edu', NULL, 4),
  (10, 'Daniel', 'Osei', 'daniel.osei@example.edu', NULL, 4);

-- Students (50) - 47 Active, 3 Inactive; 6 have MySQL account names
INSERT INTO Students (student_id, first_name, last_name, email, student_status, mysql_username, department_id) VALUES
  (1, 'Olivia', 'Hayes', 'olivia.hayes01@students.example.edu', 'Active', 'stu_hayes01', 1),
  (2, 'Liam', 'Ortiz', 'liam.ortiz02@students.example.edu', 'Active', 'stu_ortiz02', 2),
  (3, 'Emma', 'Vargas', 'emma.vargas03@students.example.edu', 'Active', 'stu_vargas03', 3),
  (4, 'Noah', 'Coleman', 'noah.coleman04@students.example.edu', 'Active', 'stu_coleman04', 4),
  (5, 'Ava', 'Jackson', 'ava.jackson05@students.example.edu', 'Active', 'stu_jackson05', 1),
  (6, 'Ethan', 'Ramirez', 'ethan.ramirez06@students.example.edu', 'Active', 'stu_ramirez06', 2),
  (7, 'Sophia', 'Zhou', 'sophia.zhou07@students.example.edu', 'Active', NULL, 3),
  (8, 'Mason', 'Gutierrez', 'mason.gutierrez08@students.example.edu', 'Active', NULL, 4),
  (9, 'Isabella', 'Nakamura', 'isabella.nakamura09@students.example.edu', 'Active', NULL, 1),
  (10, 'Lucas', 'Underwood', 'lucas.underwood10@students.example.edu', 'Active', NULL, 2),
  (11, 'Mia', 'Bennett', 'mia.bennett11@students.example.edu', 'Active', NULL, 3),
  (12, 'Logan', 'Iverson', 'logan.iverson12@students.example.edu', 'Active', NULL, 4),
  (13, 'Amelia', 'Peterson', 'amelia.peterson13@students.example.edu', 'Active', NULL, 1),
  (14, 'Elijah', 'Yamamoto', 'elijah.yamamoto14@students.example.edu', 'Active', NULL, 2),
  (15, 'Harper', 'Foster', 'harper.foster15@students.example.edu', 'Active', NULL, 3),
  (16, 'James', 'Mitchell', 'james.mitchell16@students.example.edu', 'Active', NULL, 4),
  (17, 'Evelyn', 'Turner', 'evelyn.turner17@students.example.edu', 'Active', NULL, 1),
  (18, 'Benjamin', 'Adams', 'benjamin.adams18@students.example.edu', 'Active', NULL, 2),
  (19, 'Abigail', 'Hughes', 'abigail.hughes19@students.example.edu', 'Active', NULL, 3),
  (20, 'Jacob', 'Owens', 'jacob.owens20@students.example.edu', 'Active', NULL, 4),
  (21, 'Emily', 'Wright', 'emily.wright21@students.example.edu', 'Active', NULL, 1),
  (22, 'Michael', 'Ellis', 'michael.ellis22@students.example.edu', 'Active', NULL, 2),
  (23, 'Ella', 'Lopez', 'ella.lopez23@students.example.edu', 'Active', NULL, 3),
  (24, 'Daniel', 'Sullivan', 'daniel.sullivan24@students.example.edu', 'Active', NULL, 4),
  (25, 'Scarlett', 'Zimmerman', 'scarlett.zimmerman25@students.example.edu', 'Active', NULL, 1),
  (26, 'Henry', 'Garcia', 'henry.garcia26@students.example.edu', 'Active', NULL, 2),
  (27, 'Grace', 'Nguyen', 'grace.nguyen27@students.example.edu', 'Active', NULL, 3),
  (28, 'Jackson', 'Vasquez', 'jackson.vasquez28@students.example.edu', 'Active', NULL, 4),
  (29, 'Chloe', 'Dawson', 'chloe.dawson29@students.example.edu', 'Active', NULL, 1),
  (30, 'Sebastian', 'Kim', 'sebastian.kim30@students.example.edu', 'Active', NULL, 2),
  (31, 'Victoria', 'Reyes', 'victoria.reyes31@students.example.edu', 'Active', NULL, 3),
  (32, 'Aiden', 'Young', 'aiden.young32@students.example.edu', 'Active', NULL, 4),
  (33, 'Riley', 'Fischer', 'riley.fischer33@students.example.edu', 'Active', NULL, 1),
  (34, 'Matthew', 'Morales', 'matthew.morales34@students.example.edu', 'Active', NULL, 2),
  (35, 'Aria', 'Usher', 'aria.usher35@students.example.edu', 'Active', NULL, 3),
  (36, 'Samuel', 'Castillo', 'samuel.castillo36@students.example.edu', 'Active', NULL, 4),
  (37, 'Lily', 'Jensen', 'lily.jensen37@students.example.edu', 'Active', NULL, 1),
  (38, 'David', 'Quinn', 'david.quinn38@students.example.edu', 'Active', NULL, 2),
  (39, 'Zoe', 'Xu', 'zoe.xu39@students.example.edu', 'Active', NULL, 3),
  (40, 'Joseph', 'Edwards', 'joseph.edwards40@students.example.edu', 'Active', NULL, 4),
  (41, 'Nora', 'Lawson', 'nora.lawson41@students.example.edu', 'Active', NULL, 1),
  (42, 'Carter', 'Thompson', 'carter.thompson42@students.example.edu', 'Active', NULL, 2),
  (43, 'Hannah', 'Brooks', 'hannah.brooks43@students.example.edu', 'Active', NULL, 3),
  (44, 'Owen', 'Ibrahim', 'owen.ibrahim44@students.example.edu', 'Active', NULL, 4),
  (45, 'Layla', 'Patel', 'layla.patel45@students.example.edu', 'Active', NULL, 1),
  (46, 'Wyatt', 'Walker', 'wyatt.walker46@students.example.edu', 'Active', NULL, 2),
  (47, 'Camila', 'Diaz', 'camila.diaz47@students.example.edu', 'Active', NULL, 3),
  (48, 'John', 'Keller', 'john.keller48@students.example.edu', 'Inactive', NULL, 4),
  (49, 'Penelope', 'Santos', 'penelope.santos49@students.example.edu', 'Inactive', NULL, 1),
  (50, 'Luke', 'Anderson', 'luke.anderson50@students.example.edu', 'Inactive', NULL, 2);

-- Courses (16) - CS2900 is retired (is_active = 0)
INSERT INTO Courses (course_id, department_id, course_code, course_title, credits, is_active) VALUES
  (1, 1, 'CS1010', 'Introduction to Computer Science', 3, 1),
  (2, 1, 'CS1400', 'Programming I', 4, 1),
  (3, 1, 'CS2420', 'Data Structures', 4, 1),
  (4, 1, 'CS3200', 'Database Systems', 3, 1),
  (5, 1, 'CS3500', 'Algorithms', 3, 1),
  (6, 2, 'MATH1010', 'College Algebra', 3, 1),
  (7, 2, 'MATH1210', 'Calculus I', 4, 1),
  (8, 2, 'MATH2020', 'Discrete Mathematics', 3, 1),
  (9, 2, 'MATH2250', 'Linear Algebra', 3, 1),
  (10, 3, 'BUAD1010', 'Introduction to Business', 3, 1),
  (11, 3, 'BUAD2300', 'Financial Accounting', 3, 1),
  (12, 3, 'BUAD3100', 'Marketing Principles', 3, 1),
  (13, 4, 'ENGL1010', 'Introduction to Writing', 3, 1),
  (14, 4, 'ENGL2010', 'Intermediate Writing', 3, 1),
  (15, 4, 'ENGL2200', 'Introduction to Literature', 3, 1),
  (16, 1, 'CS2900', 'Legacy Systems Seminar', 1, 0);

-- Prerequisites (10) - includes a 3-level chain CS1400 > CS2420 > CS3200 and a two-prerequisite course CS3500
INSERT INTO Prerequisites (course_id, prerequisite_course_id) VALUES
  (3, 2),
  (4, 3),
  (5, 3),
  (5, 8),
  (7, 6),
  (8, 7),
  (9, 7),
  (11, 10),
  (12, 10),
  (14, 13);

-- Sections (23) - Fall 2025, Spring 2026 (history), Fall 2026 (current), Spring 2027 (planned)
INSERT INTO Sections (section_id, course_id, professor_id, classroom_id, section_number, term, academic_year, meeting_days, start_time, end_time, capacity, section_status) VALUES
  (1, 2, 1, 3, '001', 'Fall', 2025, 'MWF', '09:00:00', '09:50:00', 24, 'Closed'),
  (2, 6, 4, 2, '001', 'Fall', 2025, 'MWF', '10:00:00', '10:50:00', 28, 'Closed'),
  (3, 10, 6, 6, '001', 'Fall', 2025, 'TR', '09:00:00', '10:15:00', 28, 'Closed'),
  (4, 13, 9, 7, '001', 'Fall', 2025, 'TR', '10:30:00', '11:45:00', 25, 'Closed'),
  (5, 1, 2, 2, '001', 'Fall', 2025, 'MW', '13:00:00', '14:15:00', 25, 'Closed'),
  (6, 15, 10, 7, '001', 'Fall', 2025, 'MWF', '11:00:00', '11:50:00', 25, 'Closed'),
  (7, 3, 2, 4, '001', 'Spring', 2026, 'MWF', '09:00:00', '09:50:00', 20, 'Closed'),
  (8, 7, 5, 1, '001', 'Spring', 2026, 'MTWR', '10:00:00', '10:50:00', 35, 'Closed'),
  (9, 11, 7, 6, '001', 'Spring', 2026, 'TR', '13:00:00', '14:15:00', 25, 'Closed'),
  (10, 14, 9, 7, '001', 'Spring', 2026, 'TR', '09:00:00', '10:15:00', 25, 'Closed'),
  (11, 6, 4, 2, '001', 'Spring', 2026, 'MWF', '08:00:00', '08:50:00', 28, 'Closed'),
  (12, 2, 1, 3, '001', 'Spring', 2026, 'MWF', '11:00:00', '11:50:00', 24, 'Closed'),
  (13, 4, 3, 3, '001', 'Fall', 2026, 'TR', '13:00:00', '14:15:00', 20, 'Open'),
  (14, 3, 2, 4, '001', 'Fall', 2026, 'MWF', '09:00:00', '09:50:00', 20, 'Open'),
  (15, 8, 5, 2, '001', 'Fall', 2026, 'MWF', '10:00:00', '10:50:00', 25, 'Open'),
  (16, 7, 5, 1, '001', 'Fall', 2026, 'MTWR', '10:00:00', '10:50:00', 40, 'Open'),
  (17, 12, 8, 5, '001', 'Fall', 2026, 'TR', '10:30:00', '11:45:00', 30, 'Open'),
  (18, 15, 10, 7, '001', 'Fall', 2026, 'MWF', '11:00:00', '11:50:00', 12, 'Open'),
  (19, 2, 1, 3, '001', 'Fall', 2026, 'MWF', '11:00:00', '11:50:00', 24, 'Closed'),
  (20, 11, 7, 6, '001', 'Fall', 2026, 'TR', '13:00:00', '14:15:00', 28, 'Open'),
  (21, 1, 3, 9, '001', 'Fall', 2026, 'TR', '10:30:00', '11:45:00', 15, 'Open'),
  (22, 5, 3, 3, '001', 'Spring', 2027, 'TR', '13:00:00', '14:15:00', 20, 'Open'),
  (23, 9, 4, 2, '001', 'Spring', 2027, 'MWF', '13:00:00', '13:50:00', 25, 'Canceled');

-- Enrollments (132)
INSERT INTO Enrollments (enrollment_id, student_id, section_id, enrollment_date, status, final_grade) VALUES
  (1, 28, 1, '2025-05-16 18:49:00', 'Completed', 'A'),
  (2, 30, 1, '2025-05-01 17:00:00', 'Completed', 'B+'),
  (3, 8, 1, '2025-06-11 10:00:00', 'Completed', 'B'),
  (4, 18, 1, '2025-06-28 19:07:00', 'Completed', 'A-'),
  (5, 21, 1, '2025-05-30 19:49:00', 'Completed', 'C'),
  (6, 1, 1, '2025-05-12 10:00:00', 'Completed', 'B-'),
  (7, 49, 1, '2025-04-04 08:40:00', 'Completed', 'C+'),
  (8, 41, 1, '2025-05-14 18:14:00', 'Completed', 'B'),
  (9, 26, 1, '2025-04-26 16:58:00', 'Completed', 'A'),
  (10, 11, 1, '2025-07-09 18:07:00', 'Completed', 'C-'),
  (11, 45, 1, '2025-05-29 15:22:00', 'Dropped', NULL),
  (12, 2, 2, '2025-05-06 18:07:00', 'Completed', 'B+'),
  (13, 13, 2, '2025-07-17 18:31:00', 'Completed', 'D'),
  (14, 11, 2, '2025-05-13 12:07:00', 'Completed', 'A-'),
  (15, 30, 2, '2025-04-23 10:40:00', 'Completed', 'F'),
  (16, 43, 2, '2025-07-24 17:07:00', 'Completed', 'B'),
  (17, 22, 2, '2025-07-19 09:22:00', 'Completed', 'C+'),
  (18, 36, 2, '2025-06-18 17:31:00', 'Completed', 'A'),
  (19, 16, 2, '2025-06-17 15:58:00', 'Completed', 'B+'),
  (20, 14, 2, '2025-05-01 10:22:00', 'Completed', 'B'),
  (21, 2, 3, '2025-04-22 20:22:00', 'Completed', 'A-'),
  (22, 44, 3, '2025-06-23 19:40:00', 'Completed', 'C'),
  (23, 42, 3, '2025-06-25 21:22:00', 'Completed', 'B-'),
  (24, 39, 3, '2025-06-09 18:22:00', 'Completed', 'C+'),
  (25, 22, 3, '2025-06-30 15:22:00', 'Completed', 'B'),
  (26, 30, 3, '2025-04-20 15:22:00', 'Completed', 'A'),
  (27, 39, 4, '2025-06-25 19:31:00', 'Completed', 'C-'),
  (28, 33, 4, '2025-05-21 12:07:00', 'Completed', 'B+'),
  (29, 15, 4, '2025-04-06 11:49:00', 'Completed', 'D'),
  (30, 12, 4, '2025-07-10 21:31:00', 'Completed', 'A-'),
  (31, 4, 4, '2025-07-27 21:58:00', 'Completed', 'F'),
  (32, 28, 4, '2025-06-20 14:49:00', 'Completed', 'B'),
  (33, 24, 4, '2025-04-27 09:31:00', 'Dropped', NULL),
  (34, 9, 5, '2025-05-13 14:22:00', 'Completed', 'C+'),
  (35, 37, 5, '2025-05-12 14:40:00', 'Completed', 'A'),
  (36, 21, 5, '2025-04-22 14:40:00', 'Completed', 'B+'),
  (37, 32, 5, '2025-06-21 10:22:00', 'Completed', 'B'),
  (38, 30, 5, '2025-06-01 21:00:00', 'Completed', 'A-'),
  (39, 13, 5, '2025-06-09 19:31:00', 'Completed', 'C'),
  (40, 8, 6, '2025-04-17 19:22:00', 'Completed', 'B-'),
  (41, 4, 6, '2025-04-23 09:40:00', 'Completed', 'C+'),
  (42, 32, 6, '2025-06-27 14:00:00', 'Completed', 'B'),
  (43, 24, 6, '2025-05-14 08:49:00', 'Completed', 'A'),
  (44, 41, 7, '2025-12-02 19:00:00', 'Completed', 'C-'),
  (45, 28, 7, '2025-12-28 19:58:00', 'Completed', 'B+'),
  (46, 18, 7, '2026-03-01 09:14:00', 'Completed', 'D'),
  (47, 21, 7, '2026-01-24 10:58:00', 'Completed', 'A-'),
  (48, 26, 7, '2026-01-20 10:22:00', 'Completed', 'F'),
  (49, 30, 7, '2026-02-17 09:40:00', 'Completed', 'B'),
  (50, 14, 8, '2026-01-25 08:14:00', 'Completed', 'C+'),
  (51, 2, 8, '2026-01-22 11:22:00', 'Completed', 'A'),
  (52, 11, 8, '2026-02-11 16:22:00', 'Completed', 'B+'),
  (53, 43, 8, '2026-01-03 14:49:00', 'Completed', 'B'),
  (54, 16, 8, '2026-02-04 12:14:00', 'Completed', 'A-'),
  (55, 39, 9, '2026-02-09 15:14:00', 'Completed', 'C'),
  (56, 30, 9, '2026-01-27 13:07:00', 'Completed', 'B-'),
  (57, 42, 9, '2026-02-19 08:22:00', 'Completed', 'C+'),
  (58, 44, 9, '2026-01-20 18:00:00', 'Completed', 'B'),
  (59, 28, 10, '2025-11-10 12:07:00', 'Completed', 'A'),
  (60, 12, 10, '2026-01-25 20:58:00', 'Completed', 'C-'),
  (61, 33, 10, '2025-12-28 15:00:00', 'Completed', 'B+'),
  (62, 38, 11, '2025-12-19 16:31:00', 'Completed', 'D'),
  (63, 42, 11, '2025-11-02 11:58:00', 'Completed', 'A-'),
  (64, 35, 11, '2026-02-28 12:22:00', 'Completed', 'F'),
  (65, 6, 11, '2026-01-05 19:00:00', 'Completed', 'B'),
  (66, 21, 11, '2025-11-19 08:07:00', 'Completed', 'C+'),
  (67, 11, 12, '2026-01-29 13:14:00', 'Completed', 'B'),
  (68, 17, 12, '2025-11-05 09:31:00', 'Completed', 'B+'),
  (69, 13, 12, '2026-02-27 11:14:00', 'Completed', 'B'),
  (70, 38, 12, '2026-02-20 11:22:00', 'Completed', 'A-'),
  (71, 12, 12, '2025-12-01 11:07:00', 'Completed', 'C'),
  (72, 43, 12, '2025-11-02 08:14:00', 'Completed', 'B-'),
  (73, 34, 12, '2026-01-05 08:49:00', 'Completed', 'C+'),
  (74, 21, 13, '2026-07-26 08:49:00', 'Enrolled', NULL),
  (75, 28, 13, '2026-05-17 19:49:00', 'Enrolled', NULL),
  (76, 30, 13, '2026-04-29 21:49:00', 'Dropped', NULL),
  (77, 11, 14, '2026-05-07 17:31:00', 'Enrolled', NULL),
  (78, 17, 14, '2026-07-18 14:07:00', 'Enrolled', NULL),
  (79, 12, 14, '2026-07-29 11:00:00', 'Enrolled', NULL),
  (80, 13, 14, '2026-07-20 14:22:00', 'Enrolled', NULL),
  (81, 1, 14, '2026-04-23 09:07:00', 'Enrolled', NULL),
  (82, 2, 15, '2026-05-14 16:58:00', 'Enrolled', NULL),
  (83, 14, 15, '2026-05-18 08:40:00', 'Enrolled', NULL),
  (84, 16, 15, '2026-04-02 08:00:00', 'Enrolled', NULL),
  (85, 11, 15, '2026-06-25 10:49:00', 'Enrolled', NULL),
  (86, 6, 16, '2026-06-09 19:31:00', 'Enrolled', NULL),
  (87, 42, 16, '2026-07-28 20:00:00', 'Enrolled', NULL),
  (88, 22, 16, '2026-04-28 19:31:00', 'Enrolled', NULL),
  (89, 21, 16, '2026-07-13 08:00:00', 'Enrolled', NULL),
  (90, 36, 16, '2026-06-16 15:49:00', 'Dropped', NULL),
  (91, 42, 17, '2026-05-20 16:31:00', 'Enrolled', NULL),
  (92, 44, 17, '2026-04-12 21:00:00', 'Enrolled', NULL),
  (93, 39, 17, '2026-04-20 10:07:00', 'Enrolled', NULL),
  (94, 22, 17, '2026-06-01 14:22:00', 'Enrolled', NULL),
  (95, 2, 17, '2026-05-08 17:40:00', 'Enrolled', NULL),
  (96, 41, 18, '2026-05-20 12:22:00', 'Enrolled', NULL),
  (97, 34, 18, '2026-07-01 09:31:00', 'Enrolled', NULL),
  (98, 28, 18, '2026-07-04 19:49:00', 'Enrolled', NULL),
  (99, 11, 18, '2026-07-27 10:22:00', 'Enrolled', NULL),
  (100, 42, 18, '2026-05-26 17:40:00', 'Enrolled', NULL),
  (101, 45, 18, '2026-04-22 14:14:00', 'Enrolled', NULL),
  (102, 35, 18, '2026-07-28 19:00:00', 'Enrolled', NULL),
  (103, 25, 18, '2026-04-02 08:31:00', 'Enrolled', NULL),
  (104, 40, 18, '2026-05-20 20:14:00', 'Enrolled', NULL),
  (105, 38, 18, '2026-05-07 19:14:00', 'Enrolled', NULL),
  (106, 15, 18, '2026-05-30 11:40:00', 'Enrolled', NULL),
  (107, 37, 18, '2026-05-24 09:58:00', 'Enrolled', NULL),
  (108, 18, 18, '2026-07-08 08:22:00', 'Dropped', NULL),
  (109, 4, 19, '2026-07-24 17:40:00', 'Enrolled', NULL),
  (110, 29, 19, '2026-07-28 12:14:00', 'Enrolled', NULL),
  (111, 22, 19, '2026-05-20 14:31:00', 'Enrolled', NULL),
  (112, 5, 19, '2026-04-25 14:14:00', 'Enrolled', NULL),
  (113, 14, 19, '2026-07-08 18:49:00', 'Enrolled', NULL),
  (114, 6, 19, '2026-05-23 17:22:00', 'Enrolled', NULL),
  (115, 33, 19, '2026-04-28 10:58:00', 'Enrolled', NULL),
  (116, 36, 19, '2026-04-09 13:14:00', 'Enrolled', NULL),
  (117, 43, 21, '2026-04-06 11:31:00', 'Enrolled', NULL),
  (118, 2, 21, '2026-05-07 14:49:00', 'Enrolled', NULL),
  (119, 5, 21, '2026-07-14 14:58:00', 'Enrolled', NULL),
  (120, 29, 21, '2026-07-19 09:31:00', 'Enrolled', NULL),
  (121, 14, 21, '2026-07-04 14:00:00', 'Enrolled', NULL),
  (122, 42, 21, '2026-07-06 09:40:00', 'Enrolled', NULL),
  (123, 33, 21, '2026-06-02 14:14:00', 'Enrolled', NULL),
  (124, 4, 21, '2026-05-29 18:14:00', 'Enrolled', NULL),
  (125, 1, 21, '2026-07-08 16:07:00', 'Enrolled', NULL),
  (126, 45, 21, '2026-06-25 21:00:00', 'Enrolled', NULL),
  (127, 34, 21, '2026-04-01 14:00:00', 'Enrolled', NULL),
  (128, 18, 21, '2026-04-09 12:40:00', 'Enrolled', NULL),
  (129, 41, 21, '2026-04-07 11:40:00', 'Enrolled', NULL),
  (130, 27, 21, '2026-05-06 18:22:00', 'Enrolled', NULL),
  (131, 31, 21, '2026-06-13 08:00:00', 'Dropped', NULL),
  (132, 22, 21, '2026-06-29 15:07:00', 'Dropped', NULL);


-- ----------------------------------------------------------------------------
-- SECTION 4: VIEWS & PRIVACY MASKING
-- ----------------------------------------------------------------------------
-- 4.1 Live course catalog & seat availability (Week 3 Q6, FR-01). Exposes no student
--     data, so it is safe for every role. Only 'Enrolled' rows occupy seats.
CREATE OR REPLACE SQL SECURITY DEFINER VIEW vw_course_catalog_availability AS
SELECT
    sec.section_id,
    CONCAT(sec.term, ' ', sec.academic_year)               AS term,
    sec.academic_year,
    sec.term                                               AS term_name,
    d.department_code,
    c.course_code,
    c.course_title,
    c.credits,
    sec.section_number,
    CONCAT(p.first_name, ' ', p.last_name)                 AS instructor,
    CONCAT(cl.building, ' ', cl.room_number)               AS classroom,
    sec.meeting_days,
    CONCAT(TIME_FORMAT(sec.start_time, '%H:%i'), '-',
           TIME_FORMAT(sec.end_time,   '%H:%i'))           AS meeting_time,
    sec.capacity,
    COUNT(e.enrollment_id)                                 AS enrolled,
    sec.capacity - COUNT(e.enrollment_id)                  AS seats_available,
    sec.section_status,
    CASE
        WHEN sec.section_status = 'Closed'          THEN 'Closed'
        WHEN COUNT(e.enrollment_id) >= sec.capacity THEN 'Full'
        ELSE 'Seats Available'
    END                                                    AS seat_status
FROM Sections sec
INNER JOIN Courses     c  ON sec.course_id    = c.course_id
INNER JOIN Departments d  ON c.department_id  = d.department_id
INNER JOIN Professors  p  ON sec.professor_id = p.professor_id
INNER JOIN Classrooms  cl ON sec.classroom_id = cl.classroom_id
LEFT  JOIN Enrollments e  ON sec.section_id   = e.section_id
                         AND e.status = 'Enrolled'
WHERE sec.section_status <> 'Canceled'
  AND c.is_active = TRUE
GROUP BY sec.section_id, sec.term, sec.academic_year, d.department_code,
         c.course_code, c.course_title, c.credits, sec.section_number,
         p.first_name, p.last_name, cl.building, cl.room_number,
         sec.meeting_days, sec.start_time, sec.end_time, sec.capacity,
         sec.section_status;

-- 4.2 Masked student directory (Week 5). Email and last name are masked and the
--     MySQL account name is omitted entirely.
CREATE OR REPLACE SQL SECURITY DEFINER VIEW vw_masked_student_directory AS
SELECT
    s.student_id,
    s.first_name,
    CONCAT(LEFT(s.last_name, 1), '***')                                  AS masked_last_name,
    CONCAT(LEFT(s.email, 2), '***@', SUBSTRING_INDEX(s.email, '@', -1))  AS masked_email,
    d.department_code,
    s.student_status
FROM Students s
INNER JOIN Departments d ON d.department_id = s.department_id;

-- 4.3 Row-level security through a view (Week 5): a professor sees only the rosters of
--     sections assigned to the MySQL account that is logged in (USER() is the
--     authenticated client account, even inside a definer-rights view).
CREATE OR REPLACE SQL SECURITY DEFINER VIEW vw_professor_roster AS
SELECT
    e.enrollment_id,
    sec.section_id,
    c.course_code,
    CONCAT(sec.term, ' ', sec.academic_year) AS term,
    s.student_id,
    s.first_name,
    s.last_name,
    e.status,
    e.final_grade
FROM Professors p
INNER JOIN Sections    sec ON sec.professor_id = p.professor_id
INNER JOIN Courses     c   ON c.course_id      = sec.course_id
INNER JOIN Enrollments e   ON e.section_id     = sec.section_id
INNER JOIN Students    s   ON s.student_id     = e.student_id
WHERE BINARY p.mysql_username = BINARY SUBSTRING_INDEX(USER(), '@', 1);

-- 4.4 Student self-service (Week 5): only the authenticated student's own schedule/history.
CREATE OR REPLACE SQL SECURITY DEFINER VIEW vw_student_own_enrollments AS
SELECT e.enrollment_id, e.student_id, sec.section_id, c.course_code,
       c.course_title, sec.term, sec.academic_year, e.status, e.final_grade
FROM Students s
INNER JOIN Enrollments e   ON e.student_id = s.student_id
INNER JOIN Sections    sec ON sec.section_id = e.section_id
INNER JOIN Courses     c   ON c.course_id = sec.course_id
WHERE BINARY s.mysql_username = BINARY SUBSTRING_INDEX(USER(), '@', 1);

-- 4.5 Week 3 analytical reports (Q1-Q5) saved as reusable views (administrator/DBA use).
-- Q1: six-table student transcript with COALESCE / CASE NULL handling.
CREATE OR REPLACE VIEW vw_rpt_student_transcript AS
SELECT
    s.student_id,
    CONCAT(s.first_name, ' ', s.last_name)                 AS student_name,
    d.department_code                                      AS major_dept,
    COALESCE(c.course_code, '-- none --')                  AS course_code,
    COALESCE(c.course_title, 'No enrollment history')      AS course_title,
    c.credits,
    CONCAT(sec.term, ' ', sec.academic_year)               AS term,
    CONCAT(p.first_name, ' ', p.last_name)                 AS instructor,
    COALESCE(e.status, 'N/A')                              AS enrollment_status,
    COALESCE(e.final_grade,
             CASE e.status WHEN 'Enrolled' THEN 'In Progress'
                           WHEN 'Dropped'  THEN 'W'
                           ELSE '-' END)                   AS final_grade
FROM Students s
INNER JOIN Departments d   ON s.department_id  = d.department_id
LEFT  JOIN Enrollments e   ON s.student_id     = e.student_id
LEFT  JOIN Sections    sec ON e.section_id     = sec.section_id
LEFT  JOIN Courses     c   ON sec.course_id    = c.course_id
LEFT  JOIN Professors  p   ON sec.professor_id = p.professor_id;

-- Q2: Fall 2026 section utilization with RANK() / DENSE_RANK() per department.
CREATE OR REPLACE VIEW vw_rpt_section_utilization AS
SELECT
    d.department_name,
    c.course_code,
    sec.section_number,
    CONCAT(sec.term, ' ', sec.academic_year)               AS term,
    CONCAT(p.first_name, ' ', p.last_name)                 AS instructor,
    CONCAT(cl.building, ' ', cl.room_number)               AS classroom,
    sec.capacity,
    SUM(CASE WHEN e.status = 'Enrolled' THEN 1 ELSE 0 END) AS enrolled,
    sec.capacity
      - SUM(CASE WHEN e.status = 'Enrolled' THEN 1 ELSE 0 END) AS seats_available,
    ROUND(100 * SUM(CASE WHEN e.status = 'Enrolled' THEN 1 ELSE 0 END)
              / NULLIF(sec.capacity, 0), 1)                AS utilization_pct,
    RANK()       OVER (PARTITION BY d.department_id
                       ORDER BY SUM(CASE WHEN e.status = 'Enrolled' THEN 1 ELSE 0 END) DESC)
                                                           AS dept_rank,
    DENSE_RANK() OVER (PARTITION BY d.department_id
                       ORDER BY SUM(CASE WHEN e.status = 'Enrolled' THEN 1 ELSE 0 END) DESC)
                                                           AS dept_dense_rank
FROM Sections sec
INNER JOIN Courses     c  ON sec.course_id    = c.course_id
INNER JOIN Departments d  ON c.department_id  = d.department_id
INNER JOIN Professors  p  ON sec.professor_id = p.professor_id
INNER JOIN Classrooms  cl ON sec.classroom_id = cl.classroom_id
LEFT  JOIN Enrollments e  ON sec.section_id   = e.section_id
WHERE sec.term = 'Fall' AND sec.academic_year = 2026
GROUP BY d.department_id, d.department_name, c.course_code, sec.section_id,
         sec.section_number, sec.term, sec.academic_year, p.first_name,
         p.last_name, cl.building, cl.room_number, sec.capacity;

-- Q3: running total of earned credits (C or better) per student, by term.
CREATE OR REPLACE VIEW vw_rpt_running_credits AS
SELECT
    s.student_id,
    CONCAT(s.first_name, ' ', s.last_name)                 AS student_name,
    sec.academic_year,
    sec.term,
    COUNT(*)                                               AS courses_completed,
    SUM(CASE WHEN e.final_grade IN ('A','A-','B+','B','B-','C+','C')
             THEN c.credits ELSE 0 END)                    AS credits_earned_term,
    SUM(SUM(CASE WHEN e.final_grade IN ('A','A-','B+','B','B-','C+','C')
                 THEN c.credits ELSE 0 END))
        OVER (PARTITION BY s.student_id
              ORDER BY sec.academic_year, FIELD(sec.term, 'Spring', 'Summer', 'Fall')
              ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                                                           AS cumulative_credits
FROM Students s
INNER JOIN Enrollments e   ON s.student_id  = e.student_id
INNER JOIN Sections    sec ON e.section_id  = sec.section_id
INNER JOIN Courses     c   ON sec.course_id = c.course_id
WHERE e.status = 'Completed'
GROUP BY s.student_id, s.first_name, s.last_name, sec.academic_year, sec.term;

-- Q4: department grade outcomes, pass rate and weekly contact time (TIMESTAMPDIFF).
CREATE OR REPLACE VIEW vw_rpt_department_outcomes AS
SELECT
    d.department_name,
    COUNT(DISTINCT sec.section_id)                         AS sections_offered,
    SUM(CASE WHEN e.status = 'Completed' THEN 1 ELSE 0 END) AS graded_enrollments,
    SUM(CASE WHEN e.final_grade IN ('A','A-','B+','B','B-','C+','C')
             THEN 1 ELSE 0 END)                            AS passed_c_or_better,
    SUM(CASE WHEN e.final_grade IN ('C-','D+','D','D-')
             THEN 1 ELSE 0 END)                            AS below_c,
    SUM(CASE WHEN e.final_grade = 'F' THEN 1 ELSE 0 END)   AS failed,
    SUM(CASE WHEN e.status = 'Dropped' THEN 1 ELSE 0 END)  AS dropped,
    ROUND(100 * SUM(CASE WHEN e.final_grade IN ('A','A-','B+','B','B-','C+','C')
                         THEN 1 ELSE 0 END)
              / NULLIF(SUM(CASE WHEN e.status = 'Completed' THEN 1 ELSE 0 END), 0), 2)
                                                           AS pass_rate_pct,
    ROUND(AVG(TIMESTAMPDIFF(MINUTE, sec.start_time, sec.end_time)
              * CHAR_LENGTH(sec.meeting_days)), 0)         AS avg_weekly_contact_min
FROM Departments d
INNER JOIN Courses     c   ON d.department_id = c.department_id
INNER JOIN Sections    sec ON c.course_id     = sec.course_id
LEFT  JOIN Enrollments e   ON sec.section_id  = e.section_id
GROUP BY d.department_id, d.department_name
HAVING graded_enrollments > 0;

-- Q5: three-stage CTE assigning academic standing from GPA.
CREATE OR REPLACE VIEW vw_rpt_academic_standing AS
WITH StudentGrades AS (
    SELECT
        e.student_id,
        c.credits,
        CASE e.final_grade
            WHEN 'A'  THEN 4.0 WHEN 'A-' THEN 3.7 WHEN 'B+' THEN 3.3
            WHEN 'B'  THEN 3.0 WHEN 'B-' THEN 2.7 WHEN 'C+' THEN 2.3
            WHEN 'C'  THEN 2.0 WHEN 'C-' THEN 1.7 WHEN 'D+' THEN 1.3
            WHEN 'D'  THEN 1.0 WHEN 'D-' THEN 0.7 ELSE 0.0
        END * c.credits                                    AS quality_points
    FROM Enrollments e
    INNER JOIN Sections sec ON e.section_id  = sec.section_id
    INNER JOIN Courses  c   ON sec.course_id = c.course_id
    WHERE e.status = 'Completed'
),
StudentGPA AS (
    SELECT
        s.student_id,
        CONCAT(s.first_name, ' ', s.last_name)             AS student_name,
        s.student_status,
        COALESCE(SUM(g.credits), 0)                        AS credits_attempted,
        ROUND(SUM(g.quality_points) / NULLIF(SUM(g.credits), 0), 2) AS gpa
    FROM Students s
    LEFT JOIN StudentGrades g ON s.student_id = g.student_id
    GROUP BY s.student_id, s.first_name, s.last_name, s.student_status
),
StudentStanding AS (
    SELECT
        student_id,
        student_name,
        credits_attempted,
        gpa,
        CASE
            WHEN gpa IS NULL  THEN 'No Grade History'
            WHEN gpa >= 3.50  THEN 'Dean''s List'
            WHEN gpa >= 2.00  THEN 'Good Standing'
            ELSE                   'Academic Probation'
        END                                                AS academic_standing
    FROM StudentGPA
)
SELECT
    academic_standing,
    COUNT(*)                                               AS total_students,
    ROUND(AVG(gpa), 2)                                     AS avg_gpa,
    ROUND(AVG(credits_attempted), 1)                       AS avg_credits_attempted,
    MIN(gpa)                                               AS min_gpa,
    MAX(gpa)                                               AS max_gpa
FROM StudentStanding
GROUP BY academic_standing;

-- ----------------------------------------------------------------------------
-- SECTION 5: STORED PROCEDURES & ACID TRANSACTIONS
-- ----------------------------------------------------------------------------
-- Locking convention (all three Week 4 procedures): lock the parent Sections row FIRST
-- (SELECT ... FOR UPDATE), then the Enrollments row. READ COMMITTED ensures the seat
-- COUNT taken after waiting on that lock sees the previous transaction's committed work.
DELIMITER //

-- 5.1 Registration. Status: SUCCESS / REACTIVATED / FULL / MISSING_PREREQUISITE /
--     ALREADY_ENROLLED / ALREADY_COMPLETED / INACTIVE_STUDENT / NOT_FOUND / NOT_OPEN /
--     INACTIVE_COURSE / INVALID_INPUT / SQL_ERROR.
CREATE PROCEDURE sp_register_student(
    IN  p_student_id  INT,
    IN  p_section_id  INT,
    OUT p_status_code VARCHAR(30),
    OUT p_message     VARCHAR(255)
)
proc: BEGIN
    DECLARE v_student_status VARCHAR(12) DEFAULT NULL;
    DECLARE v_section_status VARCHAR(12) DEFAULT NULL;
    DECLARE v_course_id      INT         DEFAULT NULL;
    DECLARE v_course_active  TINYINT     DEFAULT NULL;
    DECLARE v_year           SMALLINT    DEFAULT NULL;
    DECLARE v_term           VARCHAR(12) DEFAULT NULL;
    DECLARE v_capacity       INT         DEFAULT NULL;
    DECLARE v_used           INT         DEFAULT 0;
    DECLARE v_missing        INT         DEFAULT 0;
    DECLARE v_existing       VARCHAR(12) DEFAULT NULL;
    DECLARE v_sqlstate       CHAR(5)     DEFAULT '00000';
    DECLARE v_error          TEXT        DEFAULT '';

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET STACKED DIAGNOSTICS CONDITION 1
            v_sqlstate = RETURNED_SQLSTATE, v_error = MESSAGE_TEXT;
        ROLLBACK;
        SET p_status_code = 'SQL_ERROR';
        SET p_message = LEFT(CONCAT('Registration rolled back [', v_sqlstate, ']: ', v_error), 255);
    END;

    SET p_status_code = NULL;
    SET p_message = NULL;

    IF p_student_id IS NULL OR p_section_id IS NULL OR
       p_student_id <= 0 OR p_section_id <= 0 THEN
        SET p_status_code = 'INVALID_INPUT';
        SET p_message = 'Positive student_id and section_id are required';
        LEAVE proc;
    END IF;

    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
    START TRANSACTION;

    -- Primary serialization point; do not move seat checking above this lock.
    SELECT section_status, course_id, academic_year, term, capacity
      INTO v_section_status, v_course_id, v_year, v_term, v_capacity
      FROM Sections WHERE section_id = p_section_id FOR UPDATE;

    IF v_course_id IS NULL THEN
        ROLLBACK;
        SET p_status_code = 'NOT_FOUND';
        SET p_message = 'Section does not exist';
        LEAVE proc;
    END IF;

    IF v_section_status <> 'Open' THEN
        ROLLBACK;
        SET p_status_code = 'NOT_OPEN';
        SET p_message = 'Section is not open for enrollment';
        LEAVE proc;
    END IF;

    SELECT student_status INTO v_student_status
      FROM Students WHERE student_id = p_student_id;

    IF v_student_status IS NULL THEN
        ROLLBACK;
        SET p_status_code = 'NOT_FOUND';
        SET p_message = 'Student does not exist';
        LEAVE proc;
    END IF;

    IF v_student_status <> 'Active' THEN
        ROLLBACK;
        SET p_status_code = 'INACTIVE_STUDENT';
        SET p_message = 'Student is not Active';
        LEAVE proc;
    END IF;

    SELECT is_active INTO v_course_active FROM Courses WHERE course_id = v_course_id;

    IF v_course_active <> 1 THEN
        ROLLBACK;
        SET p_status_code = 'INACTIVE_COURSE';
        SET p_message = 'Course is not active';
        LEAVE proc;
    END IF;

    -- Every required course must have been completed in a strictly earlier term
    -- (Spring < Summer < Fall) with a grade of C or better.
    SELECT COUNT(*) INTO v_missing
      FROM Prerequisites pr
     WHERE pr.course_id = v_course_id
       AND NOT EXISTS (
            SELECT 1
              FROM Enrollments prior
              JOIN Sections older ON older.section_id = prior.section_id
             WHERE prior.student_id = p_student_id
               AND older.course_id  = pr.prerequisite_course_id
               AND prior.status     = 'Completed'
               AND prior.final_grade IN ('A','A-','B+','B','B-','C+','C')
               AND (older.academic_year < v_year OR
                    (older.academic_year = v_year AND
                     FIELD(older.term,'Spring','Summer','Fall') <
                     FIELD(v_term,'Spring','Summer','Fall')))
       );

    IF v_missing > 0 THEN
        ROLLBACK;
        SET p_status_code = 'MISSING_PREREQUISITE';
        SET p_message = CONCAT(v_missing, ' prerequisite(s) not satisfied with C or better');
        LEAVE proc;
    END IF;

    -- Under READ COMMITTED this read sees the prior successful transaction
    -- after waiting for the Section lock.
    SELECT COUNT(*) INTO v_used
      FROM Enrollments WHERE section_id = p_section_id AND status = 'Enrolled';

    SELECT status INTO v_existing
      FROM Enrollments
     WHERE student_id = p_student_id AND section_id = p_section_id
       FOR UPDATE;

    IF v_existing = 'Enrolled' THEN
        ROLLBACK;
        SET p_status_code = 'ALREADY_ENROLLED';
        SET p_message = 'Student already enrolled in this section';
        LEAVE proc;
    ELSEIF v_existing = 'Completed' THEN
        ROLLBACK;
        SET p_status_code = 'ALREADY_COMPLETED';
        SET p_message = 'Completed registration cannot be reactivated';
        LEAVE proc;
    END IF;

    IF v_used >= v_capacity THEN
        ROLLBACK;
        SET p_status_code = 'FULL';
        SET p_message = 'No seats available';
        LEAVE proc;
    END IF;

    IF v_existing = 'Dropped' THEN
        UPDATE Enrollments
           SET status = 'Enrolled', final_grade = NULL, enrollment_date = NOW()
         WHERE student_id = p_student_id AND section_id = p_section_id;
        SET p_status_code = 'REACTIVATED';
        SET p_message = 'Dropped enrollment successfully reactivated';
    ELSE
        INSERT INTO Enrollments (student_id, section_id, enrollment_date, status, final_grade)
        VALUES (p_student_id, p_section_id, NOW(), 'Enrolled', NULL);
        SET p_status_code = 'SUCCESS';
        SET p_message = 'Student registered successfully';
    END IF;

    COMMIT;
END//

-- 5.2 Drop: same lock order as registration (Section, then Enrollment); history is kept.
CREATE PROCEDURE sp_drop_student(
    IN  p_student_id  INT,
    IN  p_section_id  INT,
    OUT p_status_code VARCHAR(30),
    OUT p_message     VARCHAR(255)
)
proc: BEGIN
    DECLARE v_section_id INT         DEFAULT NULL;
    DECLARE v_status     VARCHAR(12) DEFAULT NULL;
    DECLARE v_sqlstate   CHAR(5)     DEFAULT '00000';
    DECLARE v_error      TEXT        DEFAULT '';

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET STACKED DIAGNOSTICS CONDITION 1
            v_sqlstate = RETURNED_SQLSTATE, v_error = MESSAGE_TEXT;
        ROLLBACK;
        SET p_status_code = 'SQL_ERROR';
        SET p_message = LEFT(CONCAT('Drop rolled back [', v_sqlstate, ']: ', v_error), 255);
    END;

    SET p_status_code = NULL;
    SET p_message = NULL;

    IF p_student_id IS NULL OR p_section_id IS NULL OR
       p_student_id <= 0 OR p_section_id <= 0 THEN
        SET p_status_code = 'INVALID_INPUT';
        SET p_message = 'Positive student_id and section_id are required';
        LEAVE proc;
    END IF;

    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
    START TRANSACTION;

    SELECT section_id INTO v_section_id
      FROM Sections WHERE section_id = p_section_id FOR UPDATE;

    IF v_section_id IS NULL THEN
        ROLLBACK;
        SET p_status_code = 'NOT_FOUND';
        SET p_message = 'Section does not exist';
        LEAVE proc;
    END IF;

    SELECT status INTO v_status
      FROM Enrollments
     WHERE student_id = p_student_id AND section_id = p_section_id FOR UPDATE;

    IF v_status IS NULL THEN
        ROLLBACK;
        SET p_status_code = 'NOT_FOUND';
        SET p_message = 'No enrollment found';
        LEAVE proc;
    ELSEIF v_status <> 'Enrolled' THEN
        ROLLBACK;
        SET p_status_code = 'INVALID_STATE';
        SET p_message = 'Only Enrolled registrations can be dropped';
        LEAVE proc;
    END IF;

    UPDATE Enrollments SET status = 'Dropped', final_grade = NULL
     WHERE student_id = p_student_id AND section_id = p_section_id;

    COMMIT;
    SET p_status_code = 'SUCCESS';
    SET p_message = 'Enrollment marked Dropped; historical row preserved';
END//

-- 5.3 Final grade entry: validates that the professor is assigned to the section.
--     The BEFORE UPDATE trigger moves Enrolled -> Completed automatically.
CREATE PROCEDURE sp_record_final_grade(
    IN  p_professor_id INT,
    IN  p_enrollment_id INT,
    IN  p_final_grade   VARCHAR(2),
    OUT p_status_code   VARCHAR(30),
    OUT p_message       VARCHAR(255)
)
proc: BEGIN
    DECLARE v_section_id         INT         DEFAULT NULL;
    DECLARE v_assigned_professor INT         DEFAULT NULL;
    DECLARE v_status             VARCHAR(12) DEFAULT NULL;
    DECLARE v_sqlstate           CHAR(5)     DEFAULT '00000';
    DECLARE v_error              TEXT        DEFAULT '';

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET STACKED DIAGNOSTICS CONDITION 1
            v_sqlstate = RETURNED_SQLSTATE, v_error = MESSAGE_TEXT;
        ROLLBACK;
        SET p_status_code = 'SQL_ERROR';
        SET p_message = LEFT(CONCAT('Grade rolled back [', v_sqlstate, ']: ', v_error), 255);
    END;

    SET p_status_code = NULL;
    SET p_message = NULL;

    IF p_professor_id IS NULL OR p_enrollment_id IS NULL OR
       p_professor_id <= 0 OR p_enrollment_id <= 0 OR
       p_final_grade IS NULL OR
       p_final_grade NOT IN ('A','A-','B+','B','B-','C+','C','C-','D+','D','D-','F') THEN
        SET p_status_code = 'INVALID_INPUT';
        SET p_message = 'Valid professor, enrollment and final letter grade required';
        LEAVE proc;
    END IF;

    SET TRANSACTION ISOLATION LEVEL READ COMMITTED;
    START TRANSACTION;

    SELECT section_id INTO v_section_id
      FROM Enrollments WHERE enrollment_id = p_enrollment_id;

    IF v_section_id IS NULL THEN
        ROLLBACK;
        SET p_status_code = 'NOT_FOUND';
        SET p_message = 'Enrollment does not exist';
        LEAVE proc;
    END IF;

    -- Lock the parent Section before touching Enrollments: consistent order.
    SELECT professor_id INTO v_assigned_professor
      FROM Sections WHERE section_id = v_section_id FOR UPDATE;

    IF v_assigned_professor <> p_professor_id THEN
        ROLLBACK;
        SET p_status_code = 'NOT_ASSIGNED';
        SET p_message = 'Professor is not assigned to this section';
        LEAVE proc;
    END IF;

    SELECT status INTO v_status
      FROM Enrollments WHERE enrollment_id = p_enrollment_id FOR UPDATE;

    IF v_status = 'Dropped' THEN
        ROLLBACK;
        SET p_status_code = 'INVALID_STATE';
        SET p_message = 'Cannot grade a Dropped enrollment';
        LEAVE proc;
    END IF;

    UPDATE Enrollments SET final_grade = p_final_grade
     WHERE enrollment_id = p_enrollment_id;

    COMMIT;
    SET p_status_code = 'SUCCESS';
    SET p_message = 'Final grade saved; enrollment is Completed';
END//

-- 5.4 Authenticated self-service wrappers (Week 5). They derive the caller from the
--     logged-in MySQL account (USER()), so a caller cannot act as someone else.
CREATE PROCEDURE sp_record_final_grade_as_self(
    IN  p_enrollment_id INT,
    IN  p_final_grade   VARCHAR(2),
    OUT p_status_code   VARCHAR(30),
    OUT p_message       VARCHAR(255)
)
SQL SECURITY DEFINER
BEGIN
    DECLARE v_professor_id INT DEFAULT NULL;

    SELECT professor_id INTO v_professor_id
      FROM Professors
     WHERE BINARY mysql_username = BINARY SUBSTRING_INDEX(USER(), '@', 1)
     LIMIT 1;

    IF v_professor_id IS NULL THEN
        SET p_status_code = 'NOT_AUTHORIZED';
        SET p_message = 'Logged-in account is not a registered professor';
    ELSE
        CALL sp_record_final_grade(v_professor_id, p_enrollment_id, p_final_grade,
                                   p_status_code, p_message);
    END IF;
END//

CREATE PROCEDURE sp_register_as_self(
    IN  p_section_id  INT,
    OUT p_status_code VARCHAR(30),
    OUT p_message     VARCHAR(255)
)
SQL SECURITY DEFINER
BEGIN
    DECLARE v_student_id INT DEFAULT NULL;

    SELECT student_id INTO v_student_id FROM Students
     WHERE BINARY mysql_username = BINARY SUBSTRING_INDEX(USER(), '@', 1);

    IF v_student_id IS NULL THEN
        SET p_status_code = 'NOT_AUTHORIZED';
        SET p_message = 'Logged-in account is not a registered student';
    ELSE
        CALL sp_register_student(v_student_id, p_section_id, p_status_code, p_message);
    END IF;
END//

CREATE PROCEDURE sp_drop_as_self(
    IN  p_section_id  INT,
    OUT p_status_code VARCHAR(30),
    OUT p_message     VARCHAR(255)
)
SQL SECURITY DEFINER
BEGIN
    DECLARE v_student_id INT DEFAULT NULL;

    SELECT student_id INTO v_student_id FROM Students
     WHERE BINARY mysql_username = BINARY SUBSTRING_INDEX(USER(), '@', 1);

    IF v_student_id IS NULL THEN
        SET p_status_code = 'NOT_AUTHORIZED';
        SET p_message = 'Logged-in account is not a registered student';
    ELSE
        CALL sp_drop_student(v_student_id, p_section_id, p_status_code, p_message);
    END IF;
END//

DELIMITER ;

-- ----------------------------------------------------------------------------
-- SECTION 6: AUTOMATED AUDIT & VALIDATION TRIGGERS
-- ----------------------------------------------------------------------------
DELIMITER //

-- 6.1 Section INSERT: capacity may not exceed the physical room capacity.
CREATE TRIGGER trg_sections_bi_room_capacity
BEFORE INSERT ON Sections FOR EACH ROW
BEGIN
    DECLARE v_room_capacity SMALLINT DEFAULT NULL;

    SELECT room_capacity INTO v_room_capacity
      FROM Classrooms WHERE classroom_id = NEW.classroom_id;

    IF v_room_capacity IS NOT NULL AND NEW.capacity > v_room_capacity THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Section capacity exceeds classroom capacity';
    END IF;
END//

-- 6.2 Section UPDATE: same room rule, and never below the active enrolled count.
CREATE TRIGGER trg_sections_bu_room_capacity
BEFORE UPDATE ON Sections FOR EACH ROW
BEGIN
    DECLARE v_room_capacity SMALLINT DEFAULT NULL;
    DECLARE v_enrolled INT DEFAULT 0;

    SELECT room_capacity INTO v_room_capacity
      FROM Classrooms WHERE classroom_id = NEW.classroom_id;

    IF v_room_capacity IS NOT NULL AND NEW.capacity > v_room_capacity THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Section capacity exceeds classroom capacity';
    END IF;

    SELECT COUNT(*) INTO v_enrolled
      FROM Enrollments WHERE section_id = OLD.section_id AND status = 'Enrolled';

    IF NEW.capacity < v_enrolled THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cannot reduce capacity below active enrollment';
    END IF;
END//

-- 6.3 Classroom UPDATE: a room may not shrink below an assigned section capacity.
CREATE TRIGGER trg_classrooms_bu_room_capacity
BEFORE UPDATE ON Classrooms FOR EACH ROW
BEGIN
    DECLARE v_max_assigned SMALLINT DEFAULT NULL;

    IF NEW.room_capacity < OLD.room_capacity THEN
        SELECT MAX(capacity) INTO v_max_assigned
          FROM Sections WHERE classroom_id = OLD.classroom_id;

        IF v_max_assigned IS NOT NULL AND NEW.room_capacity < v_max_assigned THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Room capacity is smaller than assigned section';
        END IF;
    END IF;
END//

-- 6.4 Enrollment state machine; recording a grade automatically completes an
--     Enrolled record, satisfying the Week 2 CHECK constraint.
CREATE TRIGGER trg_enrollments_bu_grade_state
BEFORE UPDATE ON Enrollments FOR EACH ROW
BEGIN
    IF NEW.student_id <> OLD.student_id OR NEW.section_id <> OLD.section_id THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Enrollment student/section cannot be reassigned';
    END IF;
    IF OLD.status = 'Completed' AND NEW.status <> 'Completed' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Completed enrollment cannot be reopened or dropped';
    END IF;
    IF OLD.status = 'Dropped' AND NEW.status = 'Completed' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Dropped enrollment must be reactivated first';
    END IF;
    IF NEW.status = 'Enrolled' AND NEW.final_grade IS NOT NULL THEN
        SET NEW.status = 'Completed';
    END IF;
    IF NEW.status = 'Completed' AND NEW.final_grade IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Completed enrollment needs a final grade';
    END IF;
    IF NEW.status <> 'Completed' AND NEW.final_grade IS NOT NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Final grade is only permitted on Completed enrollment';
    END IF;
END//

-- 6.5 Audit trail. Written inside the caller's transaction: if a procedure rolls back,
--     the audit row rolls back too (InnoDB). changed_by = USER() = the real caller.
CREATE TRIGGER trg_enrollments_ai_audit
AFTER INSERT ON Enrollments FOR EACH ROW
BEGIN
    INSERT INTO EnrollmentAudit
        (enrollment_id, student_id, section_id, event_type,
         old_status, new_status, old_grade, new_grade, changed_by)
    VALUES
        (NEW.enrollment_id, NEW.student_id, NEW.section_id,
         CASE WHEN NEW.status = 'Completed' THEN 'COMPLETE'
              WHEN NEW.status = 'Dropped'   THEN 'DROP'
              ELSE 'REGISTER' END,
         NULL, NEW.status, NULL, NEW.final_grade, USER());
END//

CREATE TRIGGER trg_enrollments_au_audit
AFTER UPDATE ON Enrollments FOR EACH ROW
BEGIN
    IF NOT (OLD.status <=> NEW.status)
       OR NOT (OLD.final_grade <=> NEW.final_grade) THEN
        INSERT INTO EnrollmentAudit
            (enrollment_id, student_id, section_id, event_type,
             old_status, new_status, old_grade, new_grade, changed_by)
        VALUES
            (NEW.enrollment_id, NEW.student_id, NEW.section_id,
             CASE WHEN OLD.status = 'Dropped' AND NEW.status = 'Enrolled'
                       THEN 'REACTIVATE'
                  WHEN NEW.status = 'Dropped' THEN 'DROP'
                  WHEN OLD.status = 'Enrolled' AND NEW.status = 'Completed'
                       THEN 'COMPLETE'
                  WHEN OLD.status = 'Completed' AND NEW.status = 'Completed'
                       AND NOT (OLD.final_grade <=> NEW.final_grade)
                       THEN 'GRADE_CHANGE'
                  ELSE 'STATUS_CHANGE' END,
             OLD.status, NEW.status, OLD.final_grade, NEW.final_grade, USER());
    END IF;
END//

-- 6.6 Enrollment/drop history can never be hard-deleted.
CREATE TRIGGER trg_enrollments_bd_preserve_history
BEFORE DELETE ON Enrollments FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Enrollment history cannot be deleted; use sp_drop_student';
END//

DELIMITER ;

-- ----------------------------------------------------------------------------
-- SECTION 7: DBA SECURITY, RBAC & ROLES
-- ----------------------------------------------------------------------------
-- LAB ONLY: named demo accounts/roles are recreated on every run (they live in the
-- mysql system schema, so DROP DATABASE does not remove them). Demo passwords only.
DROP USER IF EXISTS 'admin_user'@'localhost', 'clerk_user'@'localhost',
                    'public_user'@'localhost', 'prof_okafor'@'localhost', 'stu_hayes01'@'localhost';
DROP ROLE IF EXISTS 'db_admin_role', 'staff_clerk_role', 'public_user_role',
                    'professor_role', 'student_role';

CREATE ROLE 'db_admin_role';      -- DBA / system administrator
CREATE ROLE 'staff_clerk_role';   -- registrar's office clerk
CREATE ROLE 'public_user_role';   -- general public browsing the catalog
CREATE ROLE 'professor_role';     -- instructors (authenticated grade entry)
CREATE ROLE 'student_role';       -- authenticated student self-service

-- 7.1 Administrator: full access to the project schema only (least privilege: not *.*).
GRANT ALL PRIVILEGES ON university_registration.* TO 'db_admin_role' WITH GRANT OPTION;

-- 7.2 Staff clerk: reads operational tables; WRITES only through the Week 4 procedures,
--     which take the Section row lock and write the audit trail. No grades, no PII tables.
GRANT SELECT (enrollment_id, student_id, section_id, enrollment_date, status)
    ON university_registration.Enrollments TO 'staff_clerk_role';
GRANT SELECT ON university_registration.Sections      TO 'staff_clerk_role';
GRANT SELECT ON university_registration.Courses       TO 'staff_clerk_role';
GRANT SELECT ON university_registration.Departments   TO 'staff_clerk_role';
GRANT SELECT ON university_registration.Classrooms    TO 'staff_clerk_role';
GRANT SELECT ON university_registration.Prerequisites TO 'staff_clerk_role';
GRANT EXECUTE ON PROCEDURE university_registration.sp_register_student TO 'staff_clerk_role';
GRANT EXECUTE ON PROCEDURE university_registration.sp_drop_student     TO 'staff_clerk_role';
GRANT SELECT ON university_registration.vw_course_catalog_availability TO 'staff_clerk_role';
GRANT SELECT ON university_registration.vw_masked_student_directory    TO 'staff_clerk_role';
-- Deliberately NOT granted to the clerk: Students/Professors tables (PII), EnrollmentAudit,
-- sp_record_final_grade, any INSERT/UPDATE/DELETE on base tables.

-- 7.3 Public user: read-only, through views only (no base-table privileges).
GRANT SELECT ON university_registration.vw_course_catalog_availability TO 'public_user_role';
GRANT SELECT ON university_registration.vw_masked_student_directory    TO 'public_user_role';

-- 7.4 Professor: own roster view + authenticated grade entry only.
GRANT SELECT  ON university_registration.vw_professor_roster            TO 'professor_role';
GRANT SELECT  ON university_registration.vw_course_catalog_availability TO 'professor_role';
GRANT EXECUTE ON PROCEDURE university_registration.sp_record_final_grade_as_self TO 'professor_role';

-- 7.5 Student: own enrollments view + authenticated register/drop only.
GRANT SELECT  ON university_registration.vw_course_catalog_availability TO 'student_role';
GRANT SELECT  ON university_registration.vw_student_own_enrollments     TO 'student_role';
GRANT EXECUTE ON PROCEDURE university_registration.sp_register_as_self   TO 'student_role';
GRANT EXECUTE ON PROCEDURE university_registration.sp_drop_as_self       TO 'student_role';

-- 7.6 Users. prof_okafor / stu_hayes01 match Professors / Students.mysql_username (seed data).
CREATE USER 'admin_user'@'localhost'  IDENTIFIED BY 'CHANGE_ME_demo_password';
CREATE USER 'clerk_user'@'localhost'  IDENTIFIED BY 'CHANGE_ME_demo_password';
CREATE USER 'public_user'@'localhost' IDENTIFIED BY 'CHANGE_ME_demo_password';
CREATE USER 'prof_okafor'@'localhost' IDENTIFIED BY 'CHANGE_ME_demo_password';
CREATE USER 'stu_hayes01'@'localhost' IDENTIFIED BY 'CHANGE_ME_demo_password';

-- Authorization must flow exclusively through roles: clear any direct privileges first.
REVOKE ALL PRIVILEGES, GRANT OPTION FROM 'admin_user'@'localhost',
    'clerk_user'@'localhost', 'public_user'@'localhost',
    'prof_okafor'@'localhost', 'stu_hayes01'@'localhost';

GRANT 'db_admin_role'    TO 'admin_user'@'localhost';
GRANT 'staff_clerk_role' TO 'clerk_user'@'localhost';
GRANT 'public_user_role' TO 'public_user'@'localhost';
GRANT 'professor_role'   TO 'prof_okafor'@'localhost';
GRANT 'student_role'     TO 'stu_hayes01'@'localhost';

SET DEFAULT ROLE ALL TO 'admin_user'@'localhost', 'clerk_user'@'localhost',
                        'public_user'@'localhost', 'prof_okafor'@'localhost',
                        'stu_hayes01'@'localhost';

FLUSH PRIVILEGES;

-- 7.7 Effective privileges per account (administrator view).
SHOW GRANTS FOR 'admin_user'@'localhost'  USING 'db_admin_role';
SHOW GRANTS FOR 'clerk_user'@'localhost'  USING 'staff_clerk_role';
SHOW GRANTS FOR 'public_user'@'localhost' USING 'public_user_role';
SHOW GRANTS FOR 'prof_okafor'@'localhost' USING 'professor_role';
SHOW GRANTS FOR 'stu_hayes01'@'localhost' USING 'student_role';

-- Raw vs masked comparison for one fictional student.
SELECT student_id, first_name, last_name, email FROM Students WHERE student_id = 1;
SELECT student_id, first_name, masked_last_name, masked_email
  FROM vw_masked_student_directory WHERE student_id = 1;

-- ----------------------------------------------------------------------------
-- SECTION 8: SECONDARY INDEXES & PERFORMANCE TUNING
-- ----------------------------------------------------------------------------
-- Indexes that already exist (Section 2): Enrollments (section_id, status) and the
-- UNIQUE (student_id, section_id); Sections (academic_year, term) and the UNIQUE offering key;
-- EnrollmentAudit (enrollment_id, changed_at) and (section_id, changed_at).
-- The three new composite indexes target three high-frequency queries those do not serve.

SET @w6_cutoff = NOW() - INTERVAL 7 DAY;
ANALYZE TABLE Sections, Enrollments, EnrollmentAudit;

-- 8.1 BEFORE: profile the queries without the new indexes.
-- Q-A catalog browse: open sections in the current term
EXPLAIN ANALYZE
SELECT sec.section_id, c.course_code, c.course_title, sec.meeting_days, sec.capacity
FROM Sections sec
INNER JOIN Courses c ON c.course_id = sec.course_id
WHERE sec.academic_year = 2026 AND sec.term = 'Fall' AND sec.section_status = 'Open';

-- Q-B a student's current schedule
EXPLAIN ANALYZE
SELECT e.enrollment_id, c.course_code, c.course_title, sec.term, sec.academic_year, e.status
FROM Enrollments e
INNER JOIN Sections sec ON sec.section_id = e.section_id
INNER JOIN Courses  c   ON c.course_id    = sec.course_id
WHERE e.student_id = 21 AND e.status = 'Enrolled';

-- Q-C security review: what did one account change in the last 7 days?
EXPLAIN ANALYZE
SELECT audit_id, enrollment_id, event_type, old_status, new_status, changed_at
FROM EnrollmentAudit
WHERE changed_by = 'clerk_user@localhost' AND changed_at >= @w6_cutoff;

-- 8.2 Create the composite secondary indexes (equality columns first, range column last).
CREATE INDEX idx_sections_term_status       ON Sections        (academic_year, term, section_status);
CREATE INDEX idx_enrollments_student_status ON Enrollments     (student_id, status, section_id);
CREATE INDEX idx_audit_changed_by_date      ON EnrollmentAudit (changed_by, changed_at);

ANALYZE TABLE Sections, Enrollments, EnrollmentAudit;

-- 8.3 AFTER: identical statements.
EXPLAIN ANALYZE
SELECT sec.section_id, c.course_code, c.course_title, sec.meeting_days, sec.capacity
FROM Sections sec
INNER JOIN Courses c ON c.course_id = sec.course_id
WHERE sec.academic_year = 2026 AND sec.term = 'Fall' AND sec.section_status = 'Open';

EXPLAIN ANALYZE
SELECT e.enrollment_id, c.course_code, c.course_title, sec.term, sec.academic_year, e.status
FROM Enrollments e
INNER JOIN Sections sec ON sec.section_id = e.section_id
INNER JOIN Courses  c   ON c.course_id    = sec.course_id
WHERE e.student_id = 21 AND e.status = 'Enrolled';

EXPLAIN ANALYZE
SELECT audit_id, enrollment_id, event_type, old_status, new_status, changed_at
FROM EnrollmentAudit
WHERE changed_by = 'clerk_user@localhost' AND changed_at >= @w6_cutoff;

-- 8.4 Scale test on a SCRATCH table (business data untouched). The seed data is tiny, so the
--     optimizer may legitimately scan before AND after; 100,000 synthetic audit rows show the
--     real effect of idx_audit_changed_by_date.
DROP TABLE IF EXISTS EnrollmentAudit_Perf;
CREATE TABLE EnrollmentAudit_Perf LIKE EnrollmentAudit;      -- copies all existing indexes
DROP INDEX idx_audit_changed_by_date ON EnrollmentAudit_Perf; -- remove copied index: baseline

SET @w6_saved_cte_depth = @@SESSION.cte_max_recursion_depth;
SET SESSION cte_max_recursion_depth = 200000;
SET @w6_perf_anchor = NOW();
INSERT INTO EnrollmentAudit_Perf
    (enrollment_id, student_id, section_id, event_type, old_status, new_status, changed_by, changed_at)
WITH RECURSIVE seq AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM seq WHERE n < 100000
)
SELECT 1 + MOD(n, 132), 1 + MOD(n, 50), 1 + MOD(n, 23), 'REGISTER', NULL, 'Enrolled',
       CONCAT('acct', LPAD(MOD(n, 1000), 4, '0'), '@localhost'),   -- 1,000 distinct accounts
       @w6_perf_anchor - INTERVAL n MINUTE
FROM seq;

ANALYZE TABLE EnrollmentAudit_Perf;
SELECT COUNT(*) AS perf_rows, COUNT(DISTINCT changed_by) AS distinct_accounts FROM EnrollmentAudit_Perf;

-- 8.4a BEFORE: expect a full table scan (~100,000 rows read) for ~11 matching rows.
EXPLAIN ANALYZE
SELECT audit_id, enrollment_id, event_type, changed_at
FROM EnrollmentAudit_Perf
WHERE changed_by = 'acct0042@localhost' AND changed_at >= @w6_perf_anchor - INTERVAL 7 DAY;

CREATE INDEX idx_audit_changed_by_date ON EnrollmentAudit_Perf (changed_by, changed_at);
ANALYZE TABLE EnrollmentAudit_Perf;

-- 8.4b AFTER: expect an index range scan on idx_audit_changed_by_date.
EXPLAIN ANALYZE
SELECT audit_id, enrollment_id, event_type, changed_at
FROM EnrollmentAudit_Perf
WHERE changed_by = 'acct0042@localhost' AND changed_at >= @w6_perf_anchor - INTERVAL 7 DAY;

-- Cleanup of the scratch table.
DROP TABLE IF EXISTS EnrollmentAudit_Perf;
SET SESSION cte_max_recursion_depth = @w6_saved_cte_depth;

-- ----------------------------------------------------------------------------
-- SECTION 9: INTEGRATION VERIFICATION & SYSTEM DEMONSTRATION
-- ----------------------------------------------------------------------------
-- Self-checking: every test writes one PASS/FAIL row to a session-only temporary table that is
-- displayed at the end. Negative tests (triggers/constraints) run through a helper procedure
-- that CATCHES the expected error, so the script itself finishes with 0 errors.
-- NOTE: the procedures COMMIT, so these tests change the data (and write the audit log);
-- the script leaves Section 21 at 14/15 seats so the live last-seat demo still works.

DROP TEMPORARY TABLE IF EXISTS week6_test_results;
CREATE TEMPORARY TABLE week6_test_results (
    test_no   INT          NOT NULL AUTO_INCREMENT PRIMARY KEY,
    category  VARCHAR(24)  NOT NULL,
    test_case VARCHAR(80)  NOT NULL,
    expected  VARCHAR(100) NOT NULL,
    actual    VARCHAR(255) NULL,
    result    VARCHAR(4)   NOT NULL
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_unicode_ci;

DROP PROCEDURE IF EXISTS sp_week6_log_equals;
DROP PROCEDURE IF EXISTS sp_week6_expect_reject;
DELIMITER //

-- Records PASS when actual = expected.
CREATE PROCEDURE sp_week6_log_equals(IN p_cat VARCHAR(24), IN p_case VARCHAR(80),
                                     IN p_expected VARCHAR(100), IN p_actual VARCHAR(255))
BEGIN
    INSERT INTO week6_test_results (category, test_case, expected, actual, result)
    VALUES (p_cat, p_case, p_expected, p_actual,
            IF(p_actual IS NOT NULL AND p_actual = p_expected, 'PASS', 'FAIL'));
END//

-- Runs a statement that MUST be rejected; PASS when the error text contains p_expected.
CREATE PROCEDURE sp_week6_expect_reject(IN p_case VARCHAR(80), IN p_sql TEXT,
                                        IN p_expected VARCHAR(100))
BEGIN
    DECLARE v_state CHAR(5) DEFAULT NULL;
    DECLARE v_msg   TEXT    DEFAULT NULL;
    DECLARE CONTINUE HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_state = RETURNED_SQLSTATE, v_msg = MESSAGE_TEXT;
    END;

    SET @w6_dyn_sql = p_sql;
    PREPARE w6_dyn_stmt FROM @w6_dyn_sql;
    EXECUTE w6_dyn_stmt;
    DEALLOCATE PREPARE w6_dyn_stmt;

    INSERT INTO week6_test_results (category, test_case, expected, actual, result)
    VALUES ('Trigger/constraint', p_case, CONCAT('Rejected: ', p_expected),
            LEFT(IFNULL(CONCAT('[', v_state, '] ', v_msg), 'NO ERROR RAISED'), 255),
            IF(v_msg IS NOT NULL AND LOCATE(p_expected, v_msg) > 0, 'PASS', 'FAIL'));
END//
DELIMITER ;

-- 9.1 Table row counts verification (exact seed counts; audit is empty before the tests).
SELECT 'Departments'     AS Category, COUNT(*) AS Record_Count FROM Departments
UNION ALL SELECT 'Students',        COUNT(*) FROM Students
UNION ALL SELECT 'Professors',      COUNT(*) FROM Professors
UNION ALL SELECT 'Courses',         COUNT(*) FROM Courses
UNION ALL SELECT 'Classrooms',      COUNT(*) FROM Classrooms
UNION ALL SELECT 'Sections',        COUNT(*) FROM Sections
UNION ALL SELECT 'Enrollments',     COUNT(*) FROM Enrollments
UNION ALL SELECT 'Prerequisites',   COUNT(*) FROM Prerequisites
UNION ALL SELECT 'EnrollmentAudit', COUNT(*) FROM EnrollmentAudit;

CALL sp_week6_log_equals('Row counts', 'Departments = 4',     '4',   (SELECT CAST(COUNT(*) AS CHAR) FROM Departments));
CALL sp_week6_log_equals('Row counts', 'Students = 50',       '50',  (SELECT CAST(COUNT(*) AS CHAR) FROM Students));
CALL sp_week6_log_equals('Row counts', 'Professors = 10',     '10',  (SELECT CAST(COUNT(*) AS CHAR) FROM Professors));
CALL sp_week6_log_equals('Row counts', 'Courses = 16',        '16',  (SELECT CAST(COUNT(*) AS CHAR) FROM Courses));
CALL sp_week6_log_equals('Row counts', 'Classrooms = 9',      '9',   (SELECT CAST(COUNT(*) AS CHAR) FROM Classrooms));
CALL sp_week6_log_equals('Row counts', 'Sections = 23',       '23',  (SELECT CAST(COUNT(*) AS CHAR) FROM Sections));
CALL sp_week6_log_equals('Row counts', 'Enrollments = 132',   '132', (SELECT CAST(COUNT(*) AS CHAR) FROM Enrollments));
CALL sp_week6_log_equals('Row counts', 'Prerequisites = 10',  '10',  (SELECT CAST(COUNT(*) AS CHAR) FROM Prerequisites));
CALL sp_week6_log_equals('Row counts', 'EnrollmentAudit = 0 after seeding', '0',
                         (SELECT CAST(COUNT(*) AS CHAR) FROM EnrollmentAudit));

-- 9.2 Seat baseline: section 18 is full (12/12); section 21 has 14 of 15 seats taken.
SELECT section_id, capacity, enrolled, seats_available, seat_status
  FROM vw_course_catalog_availability WHERE section_id IN (18, 21) ORDER BY section_id;
CALL sp_week6_log_equals('Views', 'Section 21 starts with 1 free seat', '1',
    (SELECT CAST(seats_available AS CHAR) FROM vw_course_catalog_availability WHERE section_id = 21));
CALL sp_week6_log_equals('Views', 'Section 18 starts Full', 'Full',
    (SELECT seat_status FROM vw_course_catalog_availability WHERE section_id = 18));
CALL sp_week6_log_equals('Views', 'Masked directory covers all students', '50',
    (SELECT CAST(COUNT(*) AS CHAR) FROM vw_masked_student_directory));
CALL sp_week6_log_equals('Views', 'Email is masked', 'ol***@students.example.edu',
    (SELECT masked_email FROM vw_masked_student_directory WHERE student_id = 1));
CALL sp_week6_log_equals('Views', 'Last name is masked', 'H***',
    (SELECT masked_last_name FROM vw_masked_student_directory WHERE student_id = 1));
CALL sp_week6_log_equals('Views', 'Row-level view returns nothing for root', '0',
    (SELECT CAST(COUNT(*) AS CHAR) FROM vw_professor_roster));
CALL sp_week6_log_equals('Views', 'Transcript report keeps students w/o history (46)', 'No enrollment history',
    (SELECT course_title FROM vw_rpt_student_transcript WHERE student_id = 46 LIMIT 1));
CALL sp_week6_log_equals('Views', 'Standing report returns 4 tiers', '4',
    (SELECT CAST(COUNT(*) AS CHAR) FROM vw_rpt_academic_standing));

-- 9.3 Stored procedure tests (ACID procedures, status codes, state machine).
CALL sp_register_student(46, 13, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Missing prerequisite (46 -> CS3200 s13)', 'MISSING_PREREQUISITE', @code);
CALL sp_register_student(46, 19, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Closed section (s19)', 'NOT_OPEN', @code);
CALL sp_register_student(46, 23, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Canceled section (s23)', 'NOT_OPEN', @code);
CALL sp_register_student(48, 21, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Inactive student (48)', 'INACTIVE_STUDENT', @code);
CALL sp_register_student(46, 18, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Full section 18 rejects (no overbooking)', 'FULL', @code);
CALL sp_register_student(0, 21, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Invalid input rejected', 'INVALID_INPUT', @code);
CALL sp_register_student(46, 999, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Unknown section', 'NOT_FOUND', @code);
CALL sp_register_student(46, 21, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Last-seat registration (46 -> s21)', 'SUCCESS', @code);
CALL sp_register_student(46, 21, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Duplicate registration blocked', 'ALREADY_ENROLLED', @code);
CALL sp_register_student(47, 21, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'No seat left for student 47', 'FULL', @code);
CALL sp_drop_student(46, 21, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Drop keeps history row', 'SUCCESS', @code);
CALL sp_register_student(46, 21, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Dropped row is reactivated', 'REACTIVATED', @code);
CALL sp_drop_student(46, 21, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Drop again (restores 14/15)', 'SUCCESS', @code);
CALL sp_record_final_grade(5, 77, 'A', @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Wrong professor cannot grade', 'NOT_ASSIGNED', @code);
CALL sp_record_final_grade(2, 77, 'X', @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Invalid grade rejected', 'INVALID_INPUT', @code);
CALL sp_record_final_grade(2, 77, 'B', @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Assigned professor records grade', 'SUCCESS', @code);
CALL sp_week6_log_equals('Trigger', 'Grade entry auto-completes enrollment 77', 'Completed/B',
    (SELECT CONCAT(status, '/', final_grade) FROM Enrollments WHERE enrollment_id = 77));
CALL sp_record_final_grade(2, 77, 'A-', @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Grade correction allowed', 'SUCCESS', @code);
CALL sp_drop_student(11, 14, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Completed enrollment cannot be dropped', 'INVALID_STATE', @code);
CALL sp_register_as_self(21, @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Self-service wrapper rejects non-student (root)', 'NOT_AUTHORIZED', @code);
CALL sp_record_final_grade_as_self(79, 'B', @code, @msg);
CALL sp_week6_log_equals('Procedure', 'Self-service grade wrapper rejects non-professor', 'NOT_AUTHORIZED', @code);

-- 9.4 Trigger / constraint tests (errors are caught by the helper procedure).
CALL sp_week6_expect_reject('N1 section capacity above room (s21 -> 99)',
    'UPDATE Sections SET capacity = 99 WHERE section_id = 21', 'exceeds classroom capacity');
CALL sp_week6_expect_reject('N2 capacity below enrolled count (s21 -> 1)',
    'UPDATE Sections SET capacity = 1 WHERE section_id = 21', 'below active enrollment');
CALL sp_week6_expect_reject('N3 room shrinks below section (room 9 -> 10)',
    'UPDATE Classrooms SET room_capacity = 10 WHERE classroom_id = 9', 'smaller than assigned section');
CALL sp_week6_expect_reject('N4 hard delete of enrollment history',
    'DELETE FROM Enrollments WHERE enrollment_id = 77', 'cannot be deleted');
CALL sp_week6_expect_reject('N5 reassign enrollment to another student',
    'UPDATE Enrollments SET student_id = 46 WHERE enrollment_id = 78', 'cannot be reassigned');
CALL sp_week6_expect_reject('N6 duplicate student/section pair (UNIQUE)',
    'INSERT INTO Enrollments (student_id, section_id) VALUES (21, 13)', 'Duplicate entry');
CALL sp_week6_expect_reject('N7 new oversize section (BEFORE INSERT)',
    'INSERT INTO Sections (course_id, professor_id, classroom_id, section_number, term, academic_year, meeting_days, start_time, end_time, capacity, section_status) VALUES (1, 1, 9, ''099'', ''Fall'', 2026, ''MWF'', ''08:00:00'', ''08:50:00'', 99, ''Open'')',
    'exceeds classroom capacity');
CALL sp_week6_expect_reject('N8 self-prerequisite (CHECK)',
    'INSERT INTO Prerequisites (course_id, prerequisite_course_id) VALUES (1, 1)', 'chk_prerequisites_not_self');

-- 9.5 Audit trail & integrity after the tests.
SELECT audit_id, enrollment_id, student_id, section_id, event_type, old_status, new_status,
       old_grade, new_grade, changed_by
  FROM EnrollmentAudit ORDER BY audit_id;
CALL sp_week6_log_equals('Audit', 'Exactly 6 committed audit events', '6',
    (SELECT CAST(COUNT(*) AS CHAR) FROM EnrollmentAudit));
CALL sp_week6_log_equals('Audit', 'Audit attributed to the real caller', '6',
    (SELECT CAST(COUNT(*) AS CHAR) FROM EnrollmentAudit WHERE changed_by = USER()));
CALL sp_week6_log_equals('Integrity', 'No section is over capacity', '0',
    (SELECT CAST(COUNT(*) AS CHAR) FROM (
         SELECT s.section_id
           FROM Sections s
           LEFT JOIN Enrollments e ON e.section_id = s.section_id AND e.status = 'Enrolled'
          GROUP BY s.section_id, s.capacity
         HAVING COUNT(e.enrollment_id) > s.capacity) over_capacity));
CALL sp_week6_log_equals('Integrity', 'Section 21 left at 14/15 for the live demo', '14',
    (SELECT CAST(enrolled AS CHAR) FROM vw_course_catalog_availability WHERE section_id = 21));

-- 9.6 Object inventory (what the master build created).
CALL sp_week6_log_equals('Inventory', 'Base tables = 9', '9',
    (SELECT CAST(COUNT(*) AS CHAR) FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = 'university_registration' AND TABLE_TYPE = 'BASE TABLE'));
CALL sp_week6_log_equals('Inventory', 'Views = 9', '9',
    (SELECT CAST(COUNT(*) AS CHAR) FROM information_schema.VIEWS
      WHERE TABLE_SCHEMA = 'university_registration'));
CALL sp_week6_log_equals('Inventory', 'Triggers = 7', '7',
    (SELECT CAST(COUNT(*) AS CHAR) FROM information_schema.TRIGGERS
      WHERE TRIGGER_SCHEMA = 'university_registration'));
CALL sp_week6_log_equals('Inventory', 'Stored procedures = 8 (6 + 2 test helpers)', '8',
    (SELECT CAST(COUNT(*) AS CHAR) FROM information_schema.ROUTINES
      WHERE ROUTINE_SCHEMA = 'university_registration' AND ROUTINE_TYPE = 'PROCEDURE'));
CALL sp_week6_log_equals('Inventory', 'Secondary indexes present = 3', '3',
    (SELECT CAST(COUNT(DISTINCT INDEX_NAME) AS CHAR) FROM information_schema.STATISTICS
      WHERE TABLE_SCHEMA = 'university_registration'
        AND INDEX_NAME IN ('idx_sections_term_status', 'idx_enrollments_student_status',
                           'idx_audit_changed_by_date')));
CALL sp_week6_log_equals('Inventory', 'RBAC roles = 5', '5',
    (SELECT CAST(COUNT(*) AS CHAR) FROM mysql.user
      WHERE User IN ('db_admin_role', 'staff_clerk_role', 'public_user_role',
                     'professor_role', 'student_role') AND Host = '%'));
CALL sp_week6_log_equals('Inventory', 'Demo accounts = 5', '5',
    (SELECT CAST(COUNT(*) AS CHAR) FROM mysql.user
      WHERE User IN ('admin_user', 'clerk_user', 'public_user', 'prof_okafor', 'stu_hayes01')
        AND Host = 'localhost'));

-- 9.7 Master verdict.
SELECT test_no, category, test_case, expected, actual, result FROM week6_test_results ORDER BY test_no;
SELECT COUNT(*)                   AS total_checks,
       SUM(result = 'PASS')       AS passed,
       SUM(result = 'FAIL')       AS failed,
       IF(SUM(result = 'FAIL') = 0, 'PASS - MASTER BUILD VERIFIED, 0 FAILED CHECKS',
          'FAILED - REVIEW THE FAIL ROWS ABOVE') AS master_build_verdict
  FROM week6_test_results;

-- 9.8 Execution plan verification (tree format; uses the Section 8 indexes).
EXPLAIN FORMAT=TREE SELECT * FROM Sections WHERE academic_year = 2026 AND term = 'Fall' AND section_status = 'Open';
EXPLAIN FORMAT=TREE SELECT * FROM Enrollments WHERE student_id = 21 AND status = 'Enrolled';

-- Cleanup of test-only objects (business data and audit evidence are kept).
DROP PROCEDURE IF EXISTS sp_week6_log_equals;
DROP PROCEDURE IF EXISTS sp_week6_expect_reject;
DROP TEMPORARY TABLE IF EXISTS week6_test_results;

SELECT 'Week 6 master build finished.' AS build_status,
       (SELECT COUNT(*) FROM information_schema.TABLES
         WHERE TABLE_SCHEMA = 'university_registration' AND TABLE_TYPE = 'BASE TABLE') AS tables_built,
       (SELECT COUNT(*) FROM Enrollments) AS enrollments,
       (SELECT COUNT(*) FROM EnrollmentAudit) AS audit_events;

-- ----------------------------------------------------------------------------
-- MANUAL VIDEO DEMONSTRATION SCRIPTS (run in separate Workbench tabs after the build)
-- ----------------------------------------------------------------------------
/*
A) REAL-TIME CONCURRENCY (two connection tabs; Section 21 has 1 free seat)
   Tab 1 (Session A, admin_user / CHANGE_ME_demo_password):
       START TRANSACTION;
       SELECT * FROM Sections WHERE section_id = 21 FOR UPDATE;      -- A now holds the row lock
   Tab 2 (Session B, clerk_user / CHANGE_ME_demo_password):
       UPDATE Sections SET section_status = 'Closed' WHERE section_id = 21;  -- ERROR 1142 denied (RBAC)
       CALL sp_register_student(46, 21, @s, @m); SELECT @s, @m;      -- WAITS behind Session A
   Tab 1:  COMMIT;                                                    -- B immediately finishes: SUCCESS
   Tab 3 (Session C, root): CALL sp_register_student(47, 21, @s, @m); SELECT @s, @m;  -- FULL (15/15)
   Undo: CALL sp_drop_student(46, 21, @s, @m);                       -- section back to 14/15
   Keep the wait under innodb_lock_wait_timeout (50 s default) or the procedure returns SQL_ERROR (1205).

B) TRIGGER ENFORCEMENT (root): single statements; each ends in ERROR 1644 (SQLSTATE 45000)
       UPDATE Sections SET capacity = 99 WHERE section_id = 21;
       DELETE FROM Enrollments WHERE enrollment_id = 78;
       SELECT audit_id, event_type, old_status, new_status, changed_by FROM EnrollmentAudit ORDER BY audit_id;

C) RBAC ROLE SWITCHING (one Workbench connection per account)
   public_user:  SELECT * FROM vw_masked_student_directory LIMIT 5;   -- works, masked
                 SELECT * FROM Students;                               -- ERROR 1142
                 CALL sp_register_student(46, 21, @s, @m);             -- ERROR 1370
   clerk_user:   SELECT final_grade FROM Enrollments;                  -- ERROR 1143 (column denied)
                 INSERT INTO Enrollments (student_id, section_id) VALUES (40, 21);  -- ERROR 1142
                 SELECT * FROM EnrollmentAudit;                        -- ERROR 1142
   prof_okafor:  SELECT * FROM vw_professor_roster;                    -- only sections 5, 7, 14
                 CALL sp_record_final_grade_as_self(82, 'A', @s, @m);  -- NOT_ASSIGNED (section 15)
   stu_hayes01:  SELECT DISTINCT student_id FROM vw_student_own_enrollments;  -- 1 only
                 SELECT * FROM Enrollments;                            -- ERROR 1142

D) VISUAL EXPLAIN: run the Q-A / Q-B / Q-C statements of Section 8 in Workbench
   (Query > Explain Current Statement) before/after the three CREATE INDEX statements, or
   use the 100,000-row scale test (8.4a vs 8.4b) for the dramatic scan -> index range scan change.

E) DISASTER RECOVERY (terminal)
   Backup : mysqldump -u root -p --single-transaction --routines --triggers --events --databases university_registration > university_registration_backup.sql
   Restore: mysql -u root -p < university_registration_backup.sql          (disposable server only)
   Roles/users are NOT in the dump (mysql schema): after a restore, re-run this master script's
   Section 7 as root. Verify afterwards: row counts, SHOW TRIGGERS, SHOW PROCEDURE STATUS.
*/
