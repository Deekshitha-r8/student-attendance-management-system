-- =====================================================================
-- Student Attendance Management System - SQL queries for the report/viva
-- Run after attendance_db.sql:   SOURCE C:/attendance_system/database/queries.sql;
-- =====================================================================
USE attendance_db;

-- Q1  Students with their department                         (JOIN)
SELECT s.student_id, s.name, d.dept_name, d.location
FROM Student s
JOIN Department d ON s.dept_id = d.dept_id
ORDER BY s.student_id;

-- Q2  Courses offered by each department                      (JOIN)
SELECT d.dept_name, c.course_name, c.credits
FROM Course c
JOIN Department d ON c.dept_id = d.dept_id
ORDER BY d.dept_name;

-- Q3  Classes with the faculty who conducts them              (JOIN)
SELECT c.class_id, c.room_no, c.time_slot, f.name AS faculty, f.designation
FROM Class c
JOIN Faculty f ON c.faculty_id = f.faculty_id;

-- Q4  Students enrolled in each course (M:N via Enrollment)   (3-table JOIN)
SELECT c.course_name, s.name, e.enroll_date, e.status
FROM Enrollment e
JOIN Student s ON e.student_id = s.student_id
JOIN Course  c ON e.course_id  = c.course_id
ORDER BY c.course_name, s.name;

-- Q5  Number of students in each department                   (LEFT JOIN + GROUP BY)
SELECT d.dept_name, COUNT(s.student_id) AS students
FROM Department d
LEFT JOIN Student s ON d.dept_id = s.dept_id
GROUP BY d.dept_id, d.dept_name;

-- Q6  Attendance percentage of every student                  (GROUP BY + aggregate)
SELECT s.student_id, s.name,
       SUM(a.status = 'Present') AS present_days,
       COUNT(*)                  AS total_days,
       ROUND(SUM(a.status = 'Present') * 100 / COUNT(*), 1) AS percentage
FROM Student s
JOIN Attendance a ON s.student_id = a.student_id
GROUP BY s.student_id, s.name;

-- Q7  Students with attendance below 75%                      (GROUP BY + HAVING)
SELECT s.student_id, s.name,
       ROUND(SUM(a.status = 'Present') * 100 / COUNT(*), 1) AS percentage
FROM Student s
JOIN Attendance a ON s.student_id = a.student_id
GROUP BY s.student_id, s.name
HAVING SUM(a.status = 'Present') * 100 / COUNT(*) < 75
ORDER BY percentage;

-- Q8  Students absent on a given day                          (WHERE)
SELECT s.student_id, s.name, a.remarks
FROM Attendance a
JOIN Student s ON a.student_id = s.student_id
WHERE a.date = '2026-11-02' AND a.status = 'Absent';

-- Q9  Students who scored above the class average             (correlated subquery)
SELECT s.name, m.class_id, m.marks
FROM Marks m
JOIN Student s ON m.student_id = s.student_id
WHERE m.marks > (SELECT AVG(m2.marks) FROM Marks m2 WHERE m2.class_id = m.class_id)
ORDER BY m.class_id, m.marks DESC;

-- Q10 Students with no marks entered yet                      (NOT IN subquery)
SELECT student_id, name
FROM Student
WHERE student_id NOT IN (SELECT student_id FROM Marks);

-- Q11 Grade distribution                                      (GROUP BY)
SELECT grade, COUNT(*) AS students
FROM Marks
GROUP BY grade
ORDER BY COUNT(*) DESC;

-- Q12 Age of every student                                    (date function)
SELECT name, dob, TIMESTAMPDIFF(YEAR, dob, CURDATE()) AS age
FROM Student;

-- ---------------------------------------------------------------------
-- View, trigger, procedure, transaction demos
-- ---------------------------------------------------------------------

-- V1  View: attendance summary
SELECT * FROM vw_attendance_summary WHERE percentage < 75;

-- T1  Trigger: grade is filled in automatically
INSERT INTO Marks (student_id, class_id, marks) VALUES (1003, 5, 77);
SELECT * FROM Marks WHERE student_id = 1003 AND class_id = 5;   -- grade = 'A'
DELETE FROM Marks WHERE student_id = 1003 AND class_id = 5;

-- P1  Stored procedure: attendance % of one student
CALL get_attendance_percentage(1002, @pct);
SELECT @pct AS attendance_percentage;

-- X1  Transaction: mark two students for a day together
START TRANSACTION;
INSERT INTO Attendance (student_id, date, status, remarks) VALUES (1001, '2026-11-18', 'Present', 'Class #1');
INSERT INTO Attendance (student_id, date, status, remarks) VALUES (1002, '2026-11-18', 'Absent',  'Class #1');
ROLLBACK;   -- use COMMIT to keep them; ROLLBACK undoes both
SELECT COUNT(*) AS rows_for_18_nov FROM Attendance WHERE date = '2026-11-18';   -- 0
