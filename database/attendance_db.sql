-- =====================================================================
-- Student Attendance Management System - Database Script
-- Run it in the MySQL 8.4 Command Line Client:
--     SOURCE C:/attendance_system/database/attendance_db.sql;
-- or open it in MySQL Workbench and click the lightning icon.
-- It creates the database `attendance_db`, the 8 tables, a view, a trigger,
-- a stored procedure, sample data and the user the Flask app logs in with.
-- =====================================================================

DROP DATABASE IF EXISTS attendance_db;
CREATE DATABASE attendance_db;
USE attendance_db;

-- ---------------------------------------------------------------------
-- 1. Department
-- ---------------------------------------------------------------------
CREATE TABLE Department (
    dept_id    INT AUTO_INCREMENT PRIMARY KEY,
    dept_name  VARCHAR(100) NOT NULL UNIQUE,
    location   VARCHAR(100) NOT NULL
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 2. Course  (Department 1 : N Course)
-- ---------------------------------------------------------------------
CREATE TABLE Course (
    course_id    INT AUTO_INCREMENT PRIMARY KEY,
    course_name  VARCHAR(100) NOT NULL UNIQUE,
    credits      TINYINT NOT NULL CHECK (credits BETWEEN 1 AND 6),
    dept_id      INT NOT NULL,
    FOREIGN KEY (dept_id) REFERENCES Department(dept_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 3. Student  (Department 1 : N Student)
-- ---------------------------------------------------------------------
CREATE TABLE Student (
    student_id  INT AUTO_INCREMENT PRIMARY KEY,
    name        VARCHAR(100) NOT NULL,
    email       VARCHAR(100) NOT NULL UNIQUE,
    phone       VARCHAR(15)  NOT NULL,
    dob         DATE NOT NULL,
    gender      ENUM('Male','Female','Other') NOT NULL,
    dept_id     INT NOT NULL,
    FOREIGN KEY (dept_id) REFERENCES Department(dept_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB AUTO_INCREMENT=1001;

-- ---------------------------------------------------------------------
-- 4. Enrollment  (resolves Student M : N Course)
-- ---------------------------------------------------------------------
CREATE TABLE Enrollment (
    enrollment_id  INT AUTO_INCREMENT PRIMARY KEY,
    student_id     INT NOT NULL,
    course_id      INT NOT NULL,
    enroll_date    DATE NOT NULL,
    status         ENUM('Active','Completed','Dropped') NOT NULL DEFAULT 'Active',
    UNIQUE KEY uq_enroll (student_id, course_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    FOREIGN KEY (course_id) REFERENCES Course(course_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 5. Faculty
-- ---------------------------------------------------------------------
CREATE TABLE Faculty (
    faculty_id   INT AUTO_INCREMENT PRIMARY KEY,
    name         VARCHAR(100) NOT NULL,
    email        VARCHAR(100) NOT NULL UNIQUE,
    designation  VARCHAR(60)  NOT NULL
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 6. Class  (Faculty 1 : N Class - "Conducts")
-- ---------------------------------------------------------------------
CREATE TABLE Class (
    class_id    INT AUTO_INCREMENT PRIMARY KEY,
    room_no     VARCHAR(20) NOT NULL,
    time_slot   VARCHAR(40) NOT NULL,
    faculty_id  INT NOT NULL,
    UNIQUE KEY uq_room_slot (room_no, time_slot),
    FOREIGN KEY (faculty_id) REFERENCES Faculty(faculty_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 7. Attendance  (Student 1 : N Attendance)
-- One record per student per day (daily attendance register).
-- ---------------------------------------------------------------------
CREATE TABLE Attendance (
    attendance_id  INT AUTO_INCREMENT PRIMARY KEY,
    student_id     INT NOT NULL,
    date           DATE NOT NULL,
    status         ENUM('Present','Absent') NOT NULL,
    remarks        VARCHAR(255) DEFAULT NULL,
    UNIQUE KEY uq_att (student_id, date),
    FOREIGN KEY (student_id) REFERENCES Student(student_id)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

-- ---------------------------------------------------------------------
-- 8. Marks  (Student 1 : N Marks, Class 1 : N Marks)
-- ---------------------------------------------------------------------
CREATE TABLE Marks (
    marks_id    INT AUTO_INCREMENT PRIMARY KEY,
    student_id  INT NOT NULL,
    class_id    INT NOT NULL,
    marks       DECIMAL(5,2) NOT NULL CHECK (marks BETWEEN 0 AND 100),
    grade       VARCHAR(2) NOT NULL DEFAULT 'F',   -- filled in by trigger trg_marks_grade
    UNIQUE KEY uq_marks (student_id, class_id),
    FOREIGN KEY (student_id) REFERENCES Student(student_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    FOREIGN KEY (class_id) REFERENCES Class(class_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- =====================================================================
-- VIEW: attendance percentage of every student
-- Attendance % = (Present days / Total attendance records) x 100
-- =====================================================================
CREATE VIEW vw_attendance_summary AS
SELECT s.student_id,
       s.name,
       d.dept_name,
       COUNT(a.attendance_id)                    AS total_days,
       COALESCE(SUM(a.status = 'Present'), 0)    AS present_days,
       ROUND(COALESCE(SUM(a.status = 'Present'), 0) * 100
             / NULLIF(COUNT(a.attendance_id), 0), 1) AS percentage
FROM Student s
JOIN Department d      ON s.dept_id = d.dept_id
LEFT JOIN Attendance a ON s.student_id = a.student_id
GROUP BY s.student_id, s.name, d.dept_name;

DELIMITER //

-- =====================================================================
-- TRIGGERS: work out the grade automatically from the marks
-- O >= 90, A+ >= 80, A >= 70, B+ >= 60, B >= 55, C >= 50, P >= 40, F < 40
-- =====================================================================
CREATE TRIGGER trg_marks_grade_insert
BEFORE INSERT ON Marks
FOR EACH ROW
BEGIN
    SET NEW.grade = CASE
        WHEN NEW.marks >= 90 THEN 'O'
        WHEN NEW.marks >= 80 THEN 'A+'
        WHEN NEW.marks >= 70 THEN 'A'
        WHEN NEW.marks >= 60 THEN 'B+'
        WHEN NEW.marks >= 55 THEN 'B'
        WHEN NEW.marks >= 50 THEN 'C'
        WHEN NEW.marks >= 40 THEN 'P'
        ELSE 'F'
    END;
END//

CREATE TRIGGER trg_marks_grade_update
BEFORE UPDATE ON Marks
FOR EACH ROW
BEGIN
    SET NEW.grade = CASE
        WHEN NEW.marks >= 90 THEN 'O'
        WHEN NEW.marks >= 80 THEN 'A+'
        WHEN NEW.marks >= 70 THEN 'A'
        WHEN NEW.marks >= 60 THEN 'B+'
        WHEN NEW.marks >= 55 THEN 'B'
        WHEN NEW.marks >= 50 THEN 'C'
        WHEN NEW.marks >= 40 THEN 'P'
        ELSE 'F'
    END;
END//

-- =====================================================================
-- STORED PROCEDURE: attendance percentage of one student
--   CALL get_attendance_percentage(1001, @pct);  SELECT @pct;
-- =====================================================================
CREATE PROCEDURE get_attendance_percentage(IN p_student_id INT, OUT p_percentage DECIMAL(5,1))
BEGIN
    SELECT ROUND(COALESCE(SUM(status = 'Present'), 0) * 100
                 / NULLIF(COUNT(*), 0), 1)
      INTO p_percentage
      FROM Attendance
     WHERE student_id = p_student_id;
END//

DELIMITER ;

-- =====================================================================
-- SAMPLE DATA
-- =====================================================================

INSERT INTO Department (dept_id, dept_name, location) VALUES
    (1, 'Computer Science and Engineering', 'Block A, 2nd Floor'),
    (2, 'Information Science and Engineering', 'Block A, 3rd Floor'),
    (3, 'Electronics and Communication', 'Block B, 1st Floor'),
    (4, 'Mechanical Engineering', 'Block C, Ground Floor'),
    (5, 'Civil Engineering', 'Block D, 1st Floor');

INSERT INTO Course (course_id, course_name, credits, dept_id) VALUES
    (1, 'Database Management Systems', 4, 1),
    (2, 'Computer Networks', 4, 1),
    (3, 'Operating Systems', 3, 1),
    (4, 'Web Technologies', 3, 2),
    (5, 'Software Engineering', 3, 2),
    (6, 'Digital Signal Processing', 4, 3),
    (7, 'Thermodynamics', 4, 4),
    (8, 'Structural Analysis', 4, 5);

INSERT INTO Student (student_id, name, email, phone, dob, gender, dept_id) VALUES
    (1001, 'Aarav Sharma', 'aarav.sharma@college.edu', '9786579303', '2004-04-24', 'Male', 1),
    (1002, 'Ananya Rao', 'ananya.rao@college.edu', '9126855092', '2006-01-29', 'Female', 1),
    (1003, 'Rohan Kumar', 'rohan.kumar@college.edu', '9395310485', '2004-09-07', 'Male', 1),
    (1004, 'Sneha Reddy', 'sneha.reddy@college.edu', '9339670711', '2004-05-22', 'Female', 1),
    (1005, 'Karthik Nair', 'karthik.nair@college.edu', '9890779946', '2004-04-14', 'Male', 1),
    (1006, 'Priya Menon', 'priya.menon@college.edu', '9826600539', '2006-01-28', 'Female', 1),
    (1007, 'Vikram Singh', 'vikram.singh@college.edu', '9685582861', '2004-03-30', 'Male', 2),
    (1008, 'Divya Hegde', 'divya.hegde@college.edu', '9734036506', '2005-03-08', 'Female', 2),
    (1009, 'Arjun Patil', 'arjun.patil@college.edu', '9134126396', '2004-01-31', 'Male', 2),
    (1010, 'Meera Iyer', 'meera.iyer@college.edu', '9200604502', '2004-08-11', 'Female', 2),
    (1011, 'Rahul Verma', 'rahul.verma@college.edu', '9349817734', '2005-06-01', 'Male', 3),
    (1012, 'Kavya Shetty', 'kavya.shetty@college.edu', '9746412689', '2004-01-28', 'Female', 3),
    (1013, 'Nikhil Joshi', 'nikhil.joshi@college.edu', '9702632297', '2004-07-22', 'Male', 3),
    (1014, 'Pooja Gowda', 'pooja.gowda@college.edu', '9868820204', '2005-10-27', 'Female', 4),
    (1015, 'Siddharth Das', 'siddharth.das@college.edu', '9853041955', '2005-07-12', 'Male', 4),
    (1016, 'Lakshmi Prasad', 'lakshmi.prasad@college.edu', '9550455977', '2004-08-13', 'Female', 4),
    (1017, 'Aditya Kulkarni', 'aditya.kulkarni@college.edu', '9582334538', '2005-08-26', 'Male', 5),
    (1018, 'Riya Bhat', 'riya.bhat@college.edu', '9398704996', '2006-04-08', 'Female', 5),
    (1019, 'Manoj Naik', 'manoj.naik@college.edu', '9106977991', '2006-02-16', 'Male', 1),
    (1020, 'Shreya Pillai', 'shreya.pillai@college.edu', '9965241839', '2004-06-12', 'Female', 2);

INSERT INTO Enrollment (enrollment_id, student_id, course_id, enroll_date, status) VALUES
    (1, 1001, 3, '2026-08-09', 'Active'),
    (2, 1001, 2, '2026-08-07', 'Active'),
    (3, 1002, 2, '2026-08-13', 'Active'),
    (4, 1002, 1, '2026-08-12', 'Active'),
    (5, 1003, 2, '2026-08-15', 'Active'),
    (6, 1003, 3, '2026-08-04', 'Completed'),
    (7, 1004, 2, '2026-08-10', 'Completed'),
    (8, 1004, 1, '2026-08-12', 'Dropped'),
    (9, 1005, 3, '2026-08-02', 'Active'),
    (10, 1005, 1, '2026-08-10', 'Active'),
    (11, 1006, 1, '2026-08-13', 'Active'),
    (12, 1006, 3, '2026-08-15', 'Active'),
    (13, 1007, 1, '2026-08-12', 'Active'),
    (14, 1007, 5, '2026-08-07', 'Active'),
    (15, 1008, 1, '2026-08-20', 'Active'),
    (16, 1008, 5, '2026-08-18', 'Active'),
    (17, 1009, 1, '2026-08-15', 'Active'),
    (18, 1009, 4, '2026-08-09', 'Active'),
    (19, 1010, 1, '2026-08-02', 'Active'),
    (20, 1010, 4, '2026-08-02', 'Active'),
    (21, 1011, 2, '2026-08-03', 'Active'),
    (22, 1011, 6, '2026-08-19', 'Active'),
    (23, 1012, 2, '2026-08-13', 'Active'),
    (24, 1012, 6, '2026-08-05', 'Active'),
    (25, 1013, 2, '2026-08-18', 'Active'),
    (26, 1013, 6, '2026-08-09', 'Completed'),
    (27, 1014, 5, '2026-08-08', 'Active'),
    (28, 1014, 7, '2026-08-17', 'Active'),
    (29, 1015, 5, '2026-08-04', 'Active'),
    (30, 1015, 7, '2026-08-06', 'Active'),
    (31, 1016, 5, '2026-08-13', 'Active'),
    (32, 1016, 7, '2026-08-15', 'Dropped'),
    (33, 1017, 5, '2026-08-18', 'Active'),
    (34, 1017, 8, '2026-08-11', 'Active'),
    (35, 1018, 8, '2026-08-06', 'Active'),
    (36, 1018, 5, '2026-08-01', 'Active'),
    (37, 1019, 3, '2026-08-06', 'Completed'),
    (38, 1019, 2, '2026-08-04', 'Completed'),
    (39, 1020, 1, '2026-08-20', 'Completed'),
    (40, 1020, 5, '2026-08-05', 'Active');

INSERT INTO Faculty (faculty_id, name, email, designation) VALUES
    (1, 'Dr. Ramesh Babu', 'ramesh.babu@college.edu', 'Professor'),
    (2, 'Dr. Sunita Krishnan', 'sunita.k@college.edu', 'Associate Professor'),
    (3, 'Prof. Anil Deshpande', 'anil.d@college.edu', 'Assistant Professor'),
    (4, 'Prof. Neha Kapoor', 'neha.kapoor@college.edu', 'Assistant Professor'),
    (5, 'Dr. Mohan Raj', 'mohan.raj@college.edu', 'Professor'),
    (6, 'Prof. Asha Kamath', 'asha.kamath@college.edu', 'Assistant Professor');

INSERT INTO Class (class_id, room_no, time_slot, faculty_id) VALUES
    (1, 'A-201', 'Mon 09:00 - 10:00', 1),
    (2, 'A-202', 'Mon 10:00 - 11:00', 2),
    (3, 'A-301', 'Tue 09:00 - 10:00', 3),
    (4, 'B-105', 'Wed 11:15 - 12:15', 4),
    (5, 'C-001', 'Thu 14:00 - 15:00', 5),
    (6, 'D-110', 'Fri 10:00 - 11:00', 6);

INSERT INTO Attendance (attendance_id, student_id, date, status, remarks) VALUES
    (1, 1001, '2026-11-02', 'Absent', 'Class #1 - Informed absence'),
    (2, 1002, '2026-11-02', 'Absent', 'Class #1'),
    (3, 1003, '2026-11-02', 'Present', 'Class #1'),
    (4, 1004, '2026-11-02', 'Present', 'Class #1'),
    (5, 1005, '2026-11-02', 'Absent', 'Class #1'),
    (6, 1006, '2026-11-02', 'Present', 'Class #1'),
    (7, 1007, '2026-11-02', 'Present', 'Class #3'),
    (8, 1008, '2026-11-02', 'Present', 'Class #3'),
    (9, 1009, '2026-11-02', 'Absent', 'Class #3'),
    (10, 1010, '2026-11-02', 'Present', 'Class #3'),
    (11, 1011, '2026-11-02', 'Present', 'Class #4'),
    (12, 1012, '2026-11-02', 'Present', 'Class #4'),
    (13, 1013, '2026-11-02', 'Present', 'Class #4'),
    (14, 1014, '2026-11-02', 'Absent', 'Class #5'),
    (15, 1015, '2026-11-02', 'Absent', 'Class #5'),
    (16, 1016, '2026-11-02', 'Present', 'Class #5'),
    (17, 1017, '2026-11-02', 'Present', 'Class #6'),
    (18, 1018, '2026-11-02', 'Present', 'Class #6'),
    (19, 1019, '2026-11-02', 'Present', 'Class #1'),
    (20, 1020, '2026-11-02', 'Present', 'Class #3'),
    (21, 1001, '2026-11-03', 'Present', 'Class #1'),
    (22, 1002, '2026-11-03', 'Absent', 'Class #1 - Medical leave'),
    (23, 1003, '2026-11-03', 'Absent', 'Class #1'),
    (24, 1004, '2026-11-03', 'Present', 'Class #1'),
    (25, 1005, '2026-11-03', 'Present', 'Class #1'),
    (26, 1006, '2026-11-03', 'Present', 'Class #1'),
    (27, 1007, '2026-11-03', 'Present', 'Class #3'),
    (28, 1008, '2026-11-03', 'Present', 'Class #3'),
    (29, 1009, '2026-11-03', 'Absent', 'Class #3'),
    (30, 1010, '2026-11-03', 'Present', 'Class #3'),
    (31, 1011, '2026-11-03', 'Present', 'Class #4'),
    (32, 1012, '2026-11-03', 'Present', 'Class #4'),
    (33, 1013, '2026-11-03', 'Present', 'Class #4'),
    (34, 1014, '2026-11-03', 'Present', 'Class #5'),
    (35, 1015, '2026-11-03', 'Present', 'Class #5'),
    (36, 1016, '2026-11-03', 'Present', 'Class #5'),
    (37, 1017, '2026-11-03', 'Present', 'Class #6'),
    (38, 1018, '2026-11-03', 'Present', 'Class #6'),
    (39, 1019, '2026-11-03', 'Present', 'Class #1'),
    (40, 1020, '2026-11-03', 'Absent', 'Class #3 - Informed absence'),
    (41, 1001, '2026-11-04', 'Present', 'Class #1'),
    (42, 1002, '2026-11-04', 'Absent', 'Class #1 - Medical leave'),
    (43, 1003, '2026-11-04', 'Present', 'Class #1'),
    (44, 1004, '2026-11-04', 'Present', 'Class #1'),
    (45, 1005, '2026-11-04', 'Present', 'Class #1'),
    (46, 1006, '2026-11-04', 'Present', 'Class #1'),
    (47, 1007, '2026-11-04', 'Present', 'Class #3'),
    (48, 1008, '2026-11-04', 'Absent', 'Class #3'),
    (49, 1009, '2026-11-04', 'Absent', 'Class #3'),
    (50, 1010, '2026-11-04', 'Present', 'Class #3'),
    (51, 1011, '2026-11-04', 'Absent', 'Class #4'),
    (52, 1012, '2026-11-04', 'Absent', 'Class #4'),
    (53, 1013, '2026-11-04', 'Present', 'Class #4'),
    (54, 1014, '2026-11-04', 'Present', 'Class #5'),
    (55, 1015, '2026-11-04', 'Present', 'Class #5'),
    (56, 1016, '2026-11-04', 'Present', 'Class #5'),
    (57, 1017, '2026-11-04', 'Present', 'Class #6'),
    (58, 1018, '2026-11-04', 'Present', 'Class #6'),
    (59, 1019, '2026-11-04', 'Present', 'Class #1'),
    (60, 1020, '2026-11-04', 'Absent', 'Class #3 - Informed absence'),
    (61, 1001, '2026-11-05', 'Present', 'Class #1'),
    (62, 1002, '2026-11-05', 'Absent', 'Class #1'),
    (63, 1003, '2026-11-05', 'Present', 'Class #1'),
    (64, 1004, '2026-11-05', 'Present', 'Class #1'),
    (65, 1005, '2026-11-05', 'Present', 'Class #1'),
    (66, 1006, '2026-11-05', 'Present', 'Class #1'),
    (67, 1007, '2026-11-05', 'Present', 'Class #3'),
    (68, 1008, '2026-11-05', 'Present', 'Class #3'),
    (69, 1009, '2026-11-05', 'Present', 'Class #3'),
    (70, 1010, '2026-11-05', 'Present', 'Class #3'),
    (71, 1011, '2026-11-05', 'Present', 'Class #4'),
    (72, 1012, '2026-11-05', 'Present', 'Class #4'),
    (73, 1013, '2026-11-05', 'Present', 'Class #4'),
    (74, 1014, '2026-11-05', 'Absent', 'Class #5'),
    (75, 1015, '2026-11-05', 'Present', 'Class #5'),
    (76, 1016, '2026-11-05', 'Present', 'Class #5'),
    (77, 1017, '2026-11-05', 'Present', 'Class #6'),
    (78, 1018, '2026-11-05', 'Present', 'Class #6'),
    (79, 1019, '2026-11-05', 'Present', 'Class #1'),
    (80, 1020, '2026-11-05', 'Present', 'Class #3'),
    (81, 1001, '2026-11-06', 'Present', 'Class #1'),
    (82, 1002, '2026-11-06', 'Absent', 'Class #1'),
    (83, 1003, '2026-11-06', 'Present', 'Class #1'),
    (84, 1004, '2026-11-06', 'Present', 'Class #1'),
    (85, 1005, '2026-11-06', 'Present', 'Class #1'),
    (86, 1006, '2026-11-06', 'Present', 'Class #1'),
    (87, 1007, '2026-11-06', 'Present', 'Class #3'),
    (88, 1008, '2026-11-06', 'Present', 'Class #3'),
    (89, 1009, '2026-11-06', 'Present', 'Class #3'),
    (90, 1010, '2026-11-06', 'Present', 'Class #3'),
    (91, 1011, '2026-11-06', 'Present', 'Class #4'),
    (92, 1012, '2026-11-06', 'Present', 'Class #4'),
    (93, 1013, '2026-11-06', 'Present', 'Class #4'),
    (94, 1014, '2026-11-06', 'Absent', 'Class #5'),
    (95, 1015, '2026-11-06', 'Absent', 'Class #5'),
    (96, 1016, '2026-11-06', 'Present', 'Class #5'),
    (97, 1017, '2026-11-06', 'Present', 'Class #6'),
    (98, 1018, '2026-11-06', 'Present', 'Class #6'),
    (99, 1019, '2026-11-06', 'Present', 'Class #1'),
    (100, 1020, '2026-11-06', 'Present', 'Class #3'),
    (101, 1001, '2026-11-09', 'Present', 'Class #1'),
    (102, 1002, '2026-11-09', 'Present', 'Class #1'),
    (103, 1003, '2026-11-09', 'Present', 'Class #1'),
    (104, 1004, '2026-11-09', 'Present', 'Class #1'),
    (105, 1005, '2026-11-09', 'Present', 'Class #1'),
    (106, 1006, '2026-11-09', 'Present', 'Class #1'),
    (107, 1007, '2026-11-09', 'Present', 'Class #3'),
    (108, 1008, '2026-11-09', 'Present', 'Class #3'),
    (109, 1009, '2026-11-09', 'Present', 'Class #3'),
    (110, 1010, '2026-11-09', 'Absent', 'Class #3'),
    (111, 1011, '2026-11-09', 'Present', 'Class #4'),
    (112, 1012, '2026-11-09', 'Present', 'Class #4'),
    (113, 1013, '2026-11-09', 'Present', 'Class #4'),
    (114, 1014, '2026-11-09', 'Absent', 'Class #5 - Medical leave'),
    (115, 1015, '2026-11-09', 'Present', 'Class #5'),
    (116, 1016, '2026-11-09', 'Absent', 'Class #5'),
    (117, 1017, '2026-11-09', 'Present', 'Class #6'),
    (118, 1018, '2026-11-09', 'Present', 'Class #6'),
    (119, 1019, '2026-11-09', 'Present', 'Class #1'),
    (120, 1020, '2026-11-09', 'Present', 'Class #3'),
    (121, 1001, '2026-11-10', 'Present', 'Class #1'),
    (122, 1002, '2026-11-10', 'Absent', 'Class #1'),
    (123, 1003, '2026-11-10', 'Present', 'Class #1'),
    (124, 1004, '2026-11-10', 'Absent', 'Class #1 - Not informed'),
    (125, 1005, '2026-11-10', 'Present', 'Class #1'),
    (126, 1006, '2026-11-10', 'Present', 'Class #1'),
    (127, 1007, '2026-11-10', 'Present', 'Class #3'),
    (128, 1008, '2026-11-10', 'Present', 'Class #3'),
    (129, 1009, '2026-11-10', 'Present', 'Class #3'),
    (130, 1010, '2026-11-10', 'Present', 'Class #3'),
    (131, 1011, '2026-11-10', 'Present', 'Class #4'),
    (132, 1012, '2026-11-10', 'Present', 'Class #4'),
    (133, 1013, '2026-11-10', 'Present', 'Class #4'),
    (134, 1014, '2026-11-10', 'Present', 'Class #5'),
    (135, 1015, '2026-11-10', 'Present', 'Class #5'),
    (136, 1016, '2026-11-10', 'Absent', 'Class #5'),
    (137, 1017, '2026-11-10', 'Present', 'Class #6'),
    (138, 1018, '2026-11-10', 'Present', 'Class #6'),
    (139, 1019, '2026-11-10', 'Present', 'Class #1'),
    (140, 1020, '2026-11-10', 'Present', 'Class #3'),
    (141, 1001, '2026-11-11', 'Present', 'Class #1'),
    (142, 1002, '2026-11-11', 'Present', 'Class #1'),
    (143, 1003, '2026-11-11', 'Present', 'Class #1'),
    (144, 1004, '2026-11-11', 'Present', 'Class #1'),
    (145, 1005, '2026-11-11', 'Absent', 'Class #1'),
    (146, 1006, '2026-11-11', 'Present', 'Class #1'),
    (147, 1007, '2026-11-11', 'Present', 'Class #3'),
    (148, 1008, '2026-11-11', 'Present', 'Class #3'),
    (149, 1009, '2026-11-11', 'Present', 'Class #3'),
    (150, 1010, '2026-11-11', 'Absent', 'Class #3'),
    (151, 1011, '2026-11-11', 'Present', 'Class #4'),
    (152, 1012, '2026-11-11', 'Present', 'Class #4'),
    (153, 1013, '2026-11-11', 'Absent', 'Class #4'),
    (154, 1014, '2026-11-11', 'Absent', 'Class #5'),
    (155, 1015, '2026-11-11', 'Absent', 'Class #5 - Not informed'),
    (156, 1016, '2026-11-11', 'Absent', 'Class #5'),
    (157, 1017, '2026-11-11', 'Present', 'Class #6'),
    (158, 1018, '2026-11-11', 'Present', 'Class #6'),
    (159, 1019, '2026-11-11', 'Present', 'Class #1'),
    (160, 1020, '2026-11-11', 'Present', 'Class #3'),
    (161, 1001, '2026-11-12', 'Present', 'Class #1'),
    (162, 1002, '2026-11-12', 'Absent', 'Class #1'),
    (163, 1003, '2026-11-12', 'Present', 'Class #1'),
    (164, 1004, '2026-11-12', 'Present', 'Class #1'),
    (165, 1005, '2026-11-12', 'Present', 'Class #1'),
    (166, 1006, '2026-11-12', 'Absent', 'Class #1'),
    (167, 1007, '2026-11-12', 'Present', 'Class #3'),
    (168, 1008, '2026-11-12', 'Present', 'Class #3'),
    (169, 1009, '2026-11-12', 'Present', 'Class #3'),
    (170, 1010, '2026-11-12', 'Present', 'Class #3'),
    (171, 1011, '2026-11-12', 'Present', 'Class #4'),
    (172, 1012, '2026-11-12', 'Present', 'Class #4'),
    (173, 1013, '2026-11-12', 'Present', 'Class #4'),
    (174, 1014, '2026-11-12', 'Absent', 'Class #5'),
    (175, 1015, '2026-11-12', 'Present', 'Class #5'),
    (176, 1016, '2026-11-12', 'Present', 'Class #5'),
    (177, 1017, '2026-11-12', 'Present', 'Class #6'),
    (178, 1018, '2026-11-12', 'Present', 'Class #6'),
    (179, 1019, '2026-11-12', 'Present', 'Class #1'),
    (180, 1020, '2026-11-12', 'Present', 'Class #3'),
    (181, 1001, '2026-11-13', 'Present', 'Class #1'),
    (182, 1002, '2026-11-13', 'Absent', 'Class #1'),
    (183, 1003, '2026-11-13', 'Present', 'Class #1'),
    (184, 1004, '2026-11-13', 'Present', 'Class #1'),
    (185, 1005, '2026-11-13', 'Present', 'Class #1'),
    (186, 1006, '2026-11-13', 'Present', 'Class #1'),
    (187, 1007, '2026-11-13', 'Present', 'Class #3'),
    (188, 1008, '2026-11-13', 'Absent', 'Class #3 - Not informed'),
    (189, 1009, '2026-11-13', 'Present', 'Class #3'),
    (190, 1010, '2026-11-13', 'Present', 'Class #3'),
    (191, 1011, '2026-11-13', 'Present', 'Class #4'),
    (192, 1012, '2026-11-13', 'Present', 'Class #4'),
    (193, 1013, '2026-11-13', 'Present', 'Class #4'),
    (194, 1014, '2026-11-13', 'Absent', 'Class #5'),
    (195, 1015, '2026-11-13', 'Absent', 'Class #5 - Informed absence'),
    (196, 1016, '2026-11-13', 'Present', 'Class #5'),
    (197, 1017, '2026-11-13', 'Present', 'Class #6'),
    (198, 1018, '2026-11-13', 'Present', 'Class #6'),
    (199, 1019, '2026-11-13', 'Present', 'Class #1'),
    (200, 1020, '2026-11-13', 'Present', 'Class #3'),
    (201, 1001, '2026-11-16', 'Present', 'Class #1'),
    (202, 1002, '2026-11-16', 'Present', 'Class #1'),
    (203, 1003, '2026-11-16', 'Present', 'Class #1'),
    (204, 1004, '2026-11-16', 'Present', 'Class #1'),
    (205, 1005, '2026-11-16', 'Present', 'Class #1'),
    (206, 1006, '2026-11-16', 'Present', 'Class #1'),
    (207, 1007, '2026-11-16', 'Present', 'Class #3'),
    (208, 1008, '2026-11-16', 'Present', 'Class #3'),
    (209, 1009, '2026-11-16', 'Absent', 'Class #3'),
    (210, 1010, '2026-11-16', 'Absent', 'Class #3'),
    (211, 1011, '2026-11-16', 'Present', 'Class #4'),
    (212, 1012, '2026-11-16', 'Present', 'Class #4'),
    (213, 1013, '2026-11-16', 'Present', 'Class #4'),
    (214, 1014, '2026-11-16', 'Present', 'Class #5'),
    (215, 1015, '2026-11-16', 'Present', 'Class #5'),
    (216, 1016, '2026-11-16', 'Present', 'Class #5'),
    (217, 1017, '2026-11-16', 'Present', 'Class #6'),
    (218, 1018, '2026-11-16', 'Present', 'Class #6'),
    (219, 1019, '2026-11-16', 'Present', 'Class #1'),
    (220, 1020, '2026-11-16', 'Present', 'Class #3'),
    (221, 1001, '2026-11-17', 'Present', 'Class #1'),
    (222, 1002, '2026-11-17', 'Absent', 'Class #1'),
    (223, 1003, '2026-11-17', 'Present', 'Class #1'),
    (224, 1004, '2026-11-17', 'Present', 'Class #1'),
    (225, 1005, '2026-11-17', 'Present', 'Class #1'),
    (226, 1006, '2026-11-17', 'Present', 'Class #1'),
    (227, 1007, '2026-11-17', 'Present', 'Class #3'),
    (228, 1008, '2026-11-17', 'Present', 'Class #3'),
    (229, 1009, '2026-11-17', 'Present', 'Class #3'),
    (230, 1010, '2026-11-17', 'Present', 'Class #3'),
    (231, 1011, '2026-11-17', 'Present', 'Class #4'),
    (232, 1012, '2026-11-17', 'Present', 'Class #4'),
    (233, 1013, '2026-11-17', 'Present', 'Class #4'),
    (234, 1014, '2026-11-17', 'Present', 'Class #5'),
    (235, 1015, '2026-11-17', 'Present', 'Class #5'),
    (236, 1016, '2026-11-17', 'Present', 'Class #5'),
    (237, 1017, '2026-11-17', 'Present', 'Class #6'),
    (238, 1018, '2026-11-17', 'Present', 'Class #6'),
    (239, 1019, '2026-11-17', 'Present', 'Class #1'),
    (240, 1020, '2026-11-17', 'Present', 'Class #3');

INSERT INTO Marks (marks_id, student_id, class_id, marks, grade) VALUES
    (1, 1001, 6, 95, 'O'),
    (2, 1001, 4, 83, 'A+'),
    (3, 1002, 2, 32, 'F'),
    (4, 1002, 6, 45, 'P'),
    (5, 1003, 4, 54, 'C'),
    (6, 1003, 2, 98, 'O'),
    (7, 1004, 4, 63, 'B+'),
    (8, 1004, 1, 47, 'P'),
    (9, 1005, 4, 91, 'O'),
    (10, 1005, 2, 72, 'A'),
    (11, 1006, 4, 96, 'O'),
    (12, 1006, 5, 86, 'A+'),
    (13, 1007, 5, 52, 'C'),
    (14, 1007, 4, 92, 'O'),
    (15, 1008, 4, 63, 'B+'),
    (16, 1008, 3, 67, 'B+'),
    (17, 1009, 5, 62, 'B+'),
    (18, 1009, 4, 67, 'B+'),
    (19, 1010, 4, 68, 'B+'),
    (20, 1010, 1, 62, 'B+'),
    (21, 1011, 3, 72, 'A'),
    (22, 1011, 6, 42, 'P'),
    (23, 1012, 2, 61, 'B+'),
    (24, 1012, 6, 81, 'A+'),
    (25, 1013, 6, 59, 'B'),
    (26, 1013, 2, 40, 'P'),
    (27, 1014, 4, 74, 'A'),
    (28, 1014, 6, 91, 'O'),
    (29, 1015, 4, 58, 'B'),
    (30, 1015, 1, 85, 'A+'),
    (31, 1016, 4, 34, 'F'),
    (32, 1016, 5, 80, 'A+'),
    (33, 1017, 4, 77, 'A'),
    (34, 1017, 1, 70, 'A'),
    (35, 1018, 4, 60, 'B+'),
    (36, 1018, 6, 94, 'O'),
    (37, 1019, 2, 87, 'A+'),
    (38, 1019, 3, 94, 'O'),
    (39, 1020, 1, 75, 'A'),
    (40, 1020, 4, 83, 'A+');


-- =====================================================================
-- APPLICATION USER (the Flask app logs in with this user, not root)
-- =====================================================================
CREATE USER IF NOT EXISTS 'attendance_app'@'localhost' IDENTIFIED BY 'Attend@123';
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON attendance_db.* TO 'attendance_app'@'localhost';
FLUSH PRIVILEGES;
