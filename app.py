"""Student Attendance Management System - web app (Flask + MySQL).

How the parts connect:
    Browser (HTML/CSS pages)  <-- HTTP -->  Flask (this file)  <-- SQL -->  MySQL (db.py)

Start with:  python app.py   then open http://127.0.0.1:5000
"""
import datetime

from flask import Flask, render_template, request, redirect, url_for, flash

import db
from config import SECRET_KEY

app = Flask(__name__)
app.secret_key = SECRET_KEY


# ------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------
@app.template_filter("date")
def fmt_date(value):
    """Show dates as 02 Nov 2026 in the pages."""
    if not value:
        return "-"
    return value.strftime("%d %b %Y")


def db_error_message(err):
    """Turn a MySQL error number into a short message for the user."""
    if err.errno == 1062:
        return "This record already exists (duplicate entry)."
    if err.errno == 1451:
        return "Cannot delete: other records still use this one. Delete or change them first."
    if err.errno == 1452:
        return "The selected related record does not exist."
    if err.errno in (3819, 4025):
        return "A value is out of the allowed range."
    return err.msg


@app.errorhandler(db.Error)
def database_unavailable(err):
    """Shown when MySQL is not running or the login details are wrong."""
    return render_template("db_error.html", error=err), 500


# ------------------------------------------------------------------
# Dashboard
# ------------------------------------------------------------------
@app.route("/")
def dashboard():
    stats = db.query("""
        SELECT (SELECT COUNT(*) FROM Student)    AS students,
               (SELECT COUNT(*) FROM Faculty)    AS faculty,
               (SELECT COUNT(*) FROM Course)     AS courses,
               (SELECT COUNT(*) FROM Department) AS departments
    """, one=True)

    overall = db.query("""
        SELECT COUNT(*) AS total, COALESCE(SUM(status = 'Present'), 0) AS present
        FROM Attendance
    """, one=True)
    overall_pct = round(overall["present"] * 100 / overall["total"], 1) if overall["total"] else 0

    # Daily attendance % for the last 7 recorded days
    days = db.query("""
        SELECT date, ROUND(SUM(status = 'Present') * 100 / COUNT(*), 1) AS pct
        FROM Attendance
        GROUP BY date
        ORDER BY date DESC
        LIMIT 7
    """)
    days.reverse()

    # Students below 75% (from the view)
    low = db.query("""
        SELECT * FROM vw_attendance_summary
        WHERE percentage < 75
        ORDER BY percentage
    """)
    return render_template("dashboard.html", stats=stats, overall=overall,
                           overall_pct=overall_pct, days=days, low=low, active="dashboard")


# ------------------------------------------------------------------
# Departments
# ------------------------------------------------------------------
@app.route("/departments", methods=["GET", "POST"])
def departments():
    if request.method == "POST":
        f = request.form
        try:
            db.execute("INSERT INTO Department (dept_name, location) VALUES (%s, %s)",
                       (f["dept_name"].strip(), f["location"].strip()))
            flash("Department added.", "success")
        except db.Error as err:
            flash(db_error_message(err), "error")
        return redirect(url_for("departments"))

    rows = db.query("""
        SELECT d.*,
               (SELECT COUNT(*) FROM Course c  WHERE c.dept_id = d.dept_id) AS courses,
               (SELECT COUNT(*) FROM Student s WHERE s.dept_id = d.dept_id) AS students
        FROM Department d
        ORDER BY d.dept_id
    """)
    return render_template("departments.html", departments=rows, active="departments")


@app.route("/departments/<int:dept_id>/edit", methods=["GET", "POST"])
def edit_department(dept_id):
    if request.method == "POST":
        f = request.form
        try:
            db.execute("UPDATE Department SET dept_name = %s, location = %s WHERE dept_id = %s",
                       (f["dept_name"].strip(), f["location"].strip(), dept_id))
            flash("Department updated.", "success")
            return redirect(url_for("departments"))
        except db.Error as err:
            flash(db_error_message(err), "error")
    dept = db.query("SELECT * FROM Department WHERE dept_id = %s", (dept_id,), one=True)
    return render_template("edit_department.html", dept=dept, active="departments")


@app.route("/departments/<int:dept_id>/delete", methods=["POST"])
def delete_department(dept_id):
    try:
        db.execute("DELETE FROM Department WHERE dept_id = %s", (dept_id,))
        flash("Department deleted.", "success")
    except db.Error as err:
        flash(db_error_message(err), "error")
    return redirect(url_for("departments"))


# ------------------------------------------------------------------
# Courses
# ------------------------------------------------------------------
@app.route("/courses", methods=["GET", "POST"])
def courses():
    if request.method == "POST":
        f = request.form
        try:
            db.execute("INSERT INTO Course (course_name, credits, dept_id) VALUES (%s, %s, %s)",
                       (f["course_name"].strip(), f["credits"], f["dept_id"]))
            flash("Course added.", "success")
        except db.Error as err:
            flash(db_error_message(err), "error")
        return redirect(url_for("courses"))

    rows = db.query("""
        SELECT c.*, d.dept_name,
               (SELECT COUNT(*) FROM Enrollment e WHERE e.course_id = c.course_id) AS enrolled
        FROM Course c
        JOIN Department d ON c.dept_id = d.dept_id
        ORDER BY c.course_id
    """)
    depts = db.query("SELECT dept_id, dept_name FROM Department ORDER BY dept_name")
    return render_template("courses.html", courses=rows, departments=depts, active="courses")


@app.route("/courses/<int:course_id>/edit", methods=["GET", "POST"])
def edit_course(course_id):
    if request.method == "POST":
        f = request.form
        try:
            db.execute("UPDATE Course SET course_name = %s, credits = %s, dept_id = %s WHERE course_id = %s",
                       (f["course_name"].strip(), f["credits"], f["dept_id"], course_id))
            flash("Course updated.", "success")
            return redirect(url_for("courses"))
        except db.Error as err:
            flash(db_error_message(err), "error")
    course = db.query("SELECT * FROM Course WHERE course_id = %s", (course_id,), one=True)
    depts = db.query("SELECT dept_id, dept_name FROM Department ORDER BY dept_name")
    return render_template("edit_course.html", course=course, departments=depts, active="courses")


@app.route("/courses/<int:course_id>/delete", methods=["POST"])
def delete_course(course_id):
    try:
        db.execute("DELETE FROM Course WHERE course_id = %s", (course_id,))
        flash("Course deleted.", "success")
    except db.Error as err:
        flash(db_error_message(err), "error")
    return redirect(url_for("courses"))


# ------------------------------------------------------------------
# Students
# ------------------------------------------------------------------
def student_form_errors(f):
    """Simple checks before the data goes to MySQL."""
    errors = []
    if not f["phone"].isdigit() or len(f["phone"]) != 10:
        errors.append("Phone number must have exactly 10 digits.")
    if "@" not in f["email"]:
        errors.append("Please enter a valid email address.")
    return errors


@app.route("/students", methods=["GET", "POST"])
def students():
    if request.method == "POST":
        f = request.form
        errors = student_form_errors(f)
        if errors:
            for e in errors:
                flash(e, "error")
        else:
            try:
                new_id = db.execute(
                    "INSERT INTO Student (name, email, phone, dob, gender, dept_id) "
                    "VALUES (%s, %s, %s, %s, %s, %s)",
                    (f["name"].strip(), f["email"].strip().lower(), f["phone"], f["dob"],
                     f["gender"], f["dept_id"]))
                flash(f"Student {f['name']} added with ID {new_id}.", "success")
            except db.Error as err:
                flash(db_error_message(err), "error")
        return redirect(url_for("students"))

    # Search by name or student ID
    search = request.args.get("q", "").strip()
    rows = db.query("""
        SELECT s.*, d.dept_name, d.location
        FROM Student s
        JOIN Department d ON s.dept_id = d.dept_id
        WHERE s.name LIKE %s OR s.student_id = %s
        ORDER BY s.student_id
    """, (f"%{search}%", search))
    depts = db.query("SELECT dept_id, dept_name FROM Department ORDER BY dept_name")
    return render_template("students.html", students=rows, departments=depts,
                           search=search, active="students")


@app.route("/students/<int:student_id>/edit", methods=["GET", "POST"])
def edit_student(student_id):
    if request.method == "POST":
        f = request.form
        errors = student_form_errors(f)
        for e in errors:
            flash(e, "error")
        if not errors:
            try:
                db.execute(
                    "UPDATE Student SET name = %s, email = %s, phone = %s, dob = %s, "
                    "gender = %s, dept_id = %s WHERE student_id = %s",
                    (f["name"].strip(), f["email"].strip().lower(), f["phone"], f["dob"],
                     f["gender"], f["dept_id"], student_id))
                flash("Student details updated.", "success")
                return redirect(url_for("students"))
            except db.Error as err:
                flash(db_error_message(err), "error")
    student = db.query("SELECT * FROM Student WHERE student_id = %s", (student_id,), one=True)
    depts = db.query("SELECT dept_id, dept_name FROM Department ORDER BY dept_name")
    return render_template("edit_student.html", s=student, departments=depts, active="students")


@app.route("/students/<int:student_id>/delete", methods=["POST"])
def delete_student(student_id):
    # ON DELETE CASCADE also removes the student's enrollments, attendance and marks
    try:
        db.execute("DELETE FROM Student WHERE student_id = %s", (student_id,))
        flash("Student and all related records deleted.", "success")
    except db.Error as err:
        flash(db_error_message(err), "error")
    return redirect(url_for("students"))


# ------------------------------------------------------------------
# Enrollments (Student M:N Course)
# ------------------------------------------------------------------
@app.route("/enrollments", methods=["GET", "POST"])
def enrollments():
    if request.method == "POST":
        f = request.form
        try:
            db.execute("INSERT INTO Enrollment (student_id, course_id, enroll_date, status) "
                       "VALUES (%s, %s, %s, %s)",
                       (f["student_id"], f["course_id"], f["enroll_date"], f["status"]))
            flash("Student enrolled.", "success")
        except db.Error as err:
            flash(db_error_message(err), "error")
        return redirect(url_for("enrollments"))

    rows = db.query("""
        SELECT e.*, s.name, c.course_name
        FROM Enrollment e
        JOIN Student s ON e.student_id = s.student_id
        JOIN Course  c ON e.course_id  = c.course_id
        ORDER BY e.enrollment_id DESC
    """)
    student_list = db.query("SELECT student_id, name FROM Student ORDER BY student_id")
    course_list = db.query("SELECT course_id, course_name FROM Course ORDER BY course_name")
    return render_template("enrollments.html", enrollments=rows, students=student_list,
                           courses=course_list, today=datetime.date.today().isoformat(),
                           active="enrollments")


@app.route("/enrollments/<int:enrollment_id>/delete", methods=["POST"])
def delete_enrollment(enrollment_id):
    db.execute("DELETE FROM Enrollment WHERE enrollment_id = %s", (enrollment_id,))
    flash("Enrollment removed.", "success")
    return redirect(url_for("enrollments"))


# ------------------------------------------------------------------
# Faculty
# ------------------------------------------------------------------
@app.route("/faculty", methods=["GET", "POST"])
def faculty():
    if request.method == "POST":
        f = request.form
        try:
            db.execute("INSERT INTO Faculty (name, email, designation) VALUES (%s, %s, %s)",
                       (f["name"].strip(), f["email"].strip().lower(), f["designation"]))
            flash("Faculty member added.", "success")
        except db.Error as err:
            flash(db_error_message(err), "error")
        return redirect(url_for("faculty"))

    rows = db.query("""
        SELECT f.*, COUNT(c.class_id) AS classes
        FROM Faculty f
        LEFT JOIN Class c ON f.faculty_id = c.faculty_id
        GROUP BY f.faculty_id, f.name, f.email, f.designation
        ORDER BY f.faculty_id
    """)
    return render_template("faculty.html", faculty=rows, active="faculty")


@app.route("/faculty/<int:faculty_id>/edit", methods=["GET", "POST"])
def edit_faculty(faculty_id):
    if request.method == "POST":
        f = request.form
        try:
            db.execute("UPDATE Faculty SET name = %s, email = %s, designation = %s WHERE faculty_id = %s",
                       (f["name"].strip(), f["email"].strip().lower(), f["designation"], faculty_id))
            flash("Faculty details updated.", "success")
            return redirect(url_for("faculty"))
        except db.Error as err:
            flash(db_error_message(err), "error")
    fac = db.query("SELECT * FROM Faculty WHERE faculty_id = %s", (faculty_id,), one=True)
    return render_template("edit_faculty.html", fac=fac, active="faculty")


@app.route("/faculty/<int:faculty_id>/delete", methods=["POST"])
def delete_faculty(faculty_id):
    try:
        db.execute("DELETE FROM Faculty WHERE faculty_id = %s", (faculty_id,))
        flash("Faculty member deleted.", "success")
    except db.Error as err:
        flash(db_error_message(err), "error")
    return redirect(url_for("faculty"))


# ------------------------------------------------------------------
# Classes (Faculty 1:N Class)
# ------------------------------------------------------------------
@app.route("/classes", methods=["GET", "POST"])
def classes():
    if request.method == "POST":
        f = request.form
        # time slot is stored as one text value, e.g. "Mon 09:00 - 10:00"
        time_slot = f"{f['day']} {f['start']} - {f['end']}"
        if f["start"] >= f["end"]:
            flash("End time must be after start time.", "error")
        else:
            try:
                db.execute("INSERT INTO Class (room_no, time_slot, faculty_id) VALUES (%s, %s, %s)",
                           (f["room_no"].strip().upper(), time_slot, f["faculty_id"]))
                flash("Class created.", "success")
            except db.Error as err:
                flash(db_error_message(err), "error")
        return redirect(url_for("classes"))

    rows = db.query("""
        SELECT c.*, f.name AS faculty_name, f.designation
        FROM Class c
        JOIN Faculty f ON c.faculty_id = f.faculty_id
        ORDER BY c.class_id
    """)
    fac = db.query("SELECT faculty_id, name FROM Faculty ORDER BY name")
    return render_template("classes.html", classes=rows, faculty=fac, active="classes")


@app.route("/classes/<int:class_id>/delete", methods=["POST"])
def delete_class(class_id):
    try:
        db.execute("DELETE FROM Class WHERE class_id = %s", (class_id,))
        flash("Class deleted.", "success")
    except db.Error as err:
        flash(db_error_message(err), "error")
    return redirect(url_for("classes"))


# ------------------------------------------------------------------
# Attendance
# ------------------------------------------------------------------
@app.route("/attendance", methods=["GET", "POST"])
def attendance():
    """Step 1: pick class + date (+ department).  Step 2: mark Present/Absent and save."""
    class_id = request.values.get("class_id", "")
    date = request.values.get("date", datetime.date.today().isoformat())
    dept_id = request.values.get("dept_id", "")

    if request.method == "POST":
        if date > datetime.date.today().isoformat():
            flash("Attendance cannot be marked for a future date.", "error")
            return redirect(url_for("attendance", class_id=class_id, date=date, dept_id=dept_id))

        # One record per student per date. If it already exists, it is updated.
        sql = """
            INSERT INTO Attendance (student_id, date, status, remarks)
            VALUES (%s, %s, %s, %s)
            ON DUPLICATE KEY UPDATE status = VALUES(status), remarks = VALUES(remarks)
        """
        rows = []
        for key, status in request.form.items():
            if key.startswith("status_"):
                student_id = int(key.split("_")[1])
                note = request.form.get(f"note_{student_id}", "").strip()
                remarks = f"Class #{class_id}" + (f" - {note}" if note else "")
                rows.append((student_id, date, status, remarks))

        # TRANSACTION: save the whole class together, or nothing if any row fails
        conn = db.get_connection()
        try:
            cur = conn.cursor()
            cur.executemany(sql, rows)
            conn.commit()
            flash(f"Attendance saved for {len(rows)} students on {date}.", "success")
        except db.Error as err:
            conn.rollback()
            flash(db_error_message(err), "error")
        finally:
            conn.close()
        return redirect(url_for("attendance_records", date=date))

    class_list = db.query("""
        SELECT c.class_id, c.room_no, c.time_slot, f.name AS faculty_name
        FROM Class c JOIN Faculty f ON c.faculty_id = f.faculty_id
        ORDER BY c.class_id
    """)
    depts = db.query("SELECT dept_id, dept_name FROM Department ORDER BY dept_name")

    student_list = []
    if class_id:
        # LEFT JOIN brings in any status already saved for this date
        sql = """
            SELECT s.student_id, s.name, a.status, a.remarks
            FROM Student s
            LEFT JOIN Attendance a ON a.student_id = s.student_id AND a.date = %s
        """
        if dept_id:
            student_list = db.query(sql + " WHERE s.dept_id = %s ORDER BY s.student_id", (date, dept_id))
        else:
            student_list = db.query(sql + " ORDER BY s.student_id", (date,))

    return render_template("attendance.html", classes=class_list, departments=depts,
                           students=student_list, class_id=class_id, date=date,
                           dept_id=dept_id, today=datetime.date.today().isoformat(),
                           active="attendance")


@app.route("/attendance/records")
def attendance_records():
    date = request.args.get("date", "")
    if not date:
        latest = db.query("SELECT MAX(date) AS d FROM Attendance", one=True)
        date = latest["d"].isoformat() if latest["d"] else datetime.date.today().isoformat()
    rows = db.query("""
        SELECT a.*, s.name
        FROM Attendance a
        JOIN Student s ON a.student_id = s.student_id
        WHERE a.date = %s
        ORDER BY a.student_id
    """, (date,))
    present = sum(1 for r in rows if r["status"] == "Present")
    return render_template("attendance_records.html", records=rows, date=date,
                           present=present, active="attendance")


# ------------------------------------------------------------------
# Marks
# ------------------------------------------------------------------
@app.route("/marks", methods=["GET", "POST"])
def marks():
    if request.method == "POST":
        f = request.form
        try:
            # The grade is filled in by the trigger in MySQL.
            # If marks already exist for this student and class, they are updated.
            db.execute("""
                INSERT INTO Marks (student_id, class_id, marks) VALUES (%s, %s, %s)
                ON DUPLICATE KEY UPDATE marks = VALUES(marks)
            """, (f["student_id"], f["class_id"], f["marks"]))
            flash("Marks saved. Grade was calculated by the database trigger.", "success")
        except db.Error as err:
            flash(db_error_message(err), "error")
        return redirect(url_for("marks"))

    rows = db.query("""
        SELECT m.*, s.name, c.room_no, c.time_slot
        FROM Marks m
        JOIN Student s ON m.student_id = s.student_id
        JOIN Class   c ON m.class_id   = c.class_id
        ORDER BY m.student_id, m.class_id
    """)
    student_list = db.query("SELECT student_id, name FROM Student ORDER BY student_id")
    class_list = db.query("SELECT class_id, room_no, time_slot FROM Class ORDER BY class_id")
    return render_template("marks.html", marks=rows, students=student_list,
                           classes=class_list, active="marks")


@app.route("/marks/<int:marks_id>/delete", methods=["POST"])
def delete_marks(marks_id):
    db.execute("DELETE FROM Marks WHERE marks_id = %s", (marks_id,))
    flash("Marks entry deleted.", "success")
    return redirect(url_for("marks"))


# ------------------------------------------------------------------
# Reports
# ------------------------------------------------------------------
@app.route("/reports")
def reports():
    show = request.args.get("show", "all")
    if show == "low":
        rows = db.query("SELECT * FROM vw_attendance_summary WHERE percentage < 75 ORDER BY percentage")
    else:
        rows = db.query("SELECT * FROM vw_attendance_summary ORDER BY student_id")
    return render_template("reports.html", rows=rows, show=show, active="reports")


@app.route("/reports/student/<int:student_id>")
def student_report(student_id):
    student = db.query("""
        SELECT s.*, d.dept_name, d.location
        FROM Student s JOIN Department d ON s.dept_id = d.dept_id
        WHERE s.student_id = %s
    """, (student_id,), one=True)
    if not student:
        flash("Student not found.", "error")
        return redirect(url_for("reports"))

    # Stored procedure returns the attendance percentage in its OUT parameter
    result = db.call_procedure("get_attendance_percentage", (student_id, 0))
    percentage = result[1] or 0

    history = db.query("SELECT * FROM Attendance WHERE student_id = %s ORDER BY date DESC",
                       (student_id,))
    student_marks = db.query("""
        SELECT m.marks, m.grade, c.class_id, c.room_no, c.time_slot, f.name AS faculty_name
        FROM Marks m
        JOIN Class c   ON m.class_id = c.class_id
        JOIN Faculty f ON c.faculty_id = f.faculty_id
        WHERE m.student_id = %s
    """, (student_id,))
    courses_taken = db.query("""
        SELECT c.course_name, c.credits, e.enroll_date, e.status
        FROM Enrollment e JOIN Course c ON e.course_id = c.course_id
        WHERE e.student_id = %s
    """, (student_id,))
    present = sum(1 for h in history if h["status"] == "Present")
    return render_template("student_report.html", s=student, percentage=percentage,
                           history=history, present=present, marks=student_marks,
                           courses=courses_taken, active="reports")


if __name__ == "__main__":
    app.run(debug=True)
