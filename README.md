# Student Attendance Management System

DBMS mini project: a **MySQL** database with a web frontend.
The pages are **HTML + CSS** (Jinja templates). The backend is **Python (Flask)**, and it connects to MySQL with **mysql-connector-python**.
No XAMPP is needed: MySQL Community Server runs on its own.

```
Browser (HTML/CSS pages)  <-- HTTP -->  Flask app (app.py)  <-- SQL -->  db.py  <-- TCP 3306 -->  MySQL Server 8.4
   127.0.0.1:5000                        routes + templates          mysql.connector         database attendance_db
```

---

## Folder contents

```
attendance_system/
  app.py                   Flask app: every page (route) and the SQL it runs
  db.py                    Connection to MySQL: query(), execute(), call_procedure()
  config.py                MySQL host, port, user, password, database name
  requirements.txt         Python packages: Flask, mysql-connector-python
  database/
    attendance_db.sql      Creates the database, 8 tables, view, triggers, procedure, sample data, app user
    queries.sql            12 report queries + view / trigger / procedure / transaction demos
  templates/               HTML pages (base.html holds the sidebar; each module has its own page)
  static/style.css         Design (navy + white, responsive)
```

---

## 1. Install MySQL Server (Windows)

1. Download **MySQL Community Server 8.4 LTS** → *Windows (x86, 64-bit), MSI Installer* from https://dev.mysql.com/downloads/mysql/ (click "No thanks, just start my download").
2. Run the MSI and choose **Typical**. Keep **Run MySQL Configurator** ticked at the end.
3. In **MySQL Configurator**:
   - Type and Networking: *Development Computer*, port **3306**.
   - Accounts and Roles: set a **root password** and note it down.
   - Windows Service: keep it as a service (**MySQL84**), started at startup.
   - Click **Execute**, then **Finish**.
4. Optional: install **MySQL Workbench** from https://dev.mysql.com/downloads/workbench/.

Ubuntu instead: `sudo apt install mysql-server`, then log in with `sudo mysql`.

## 2. Create the database

1. Open **MySQL 8.4 Command Line Client** from the Start menu and enter the root password.
2. Run the setup script (use forward slashes):
   ```sql
   SOURCE C:/attendance_system/database/attendance_db.sql;
   ```
3. Check it:
   ```sql
   USE attendance_db;
   SHOW TABLES;                     -- 8 tables + vw_attendance_summary
   SELECT * FROM Student;
   ```
4. Optional: `SOURCE C:/attendance_system/database/queries.sql;` to run all report queries.

The script also creates the user **attendance_app** (password **Attend@123**). It can only SELECT, INSERT, UPDATE, DELETE and EXECUTE on `attendance_db`. The web app logs in with this user, not root.

**MySQL Workbench:** click **+** next to *MySQL Connections* → Hostname `127.0.0.1`, Port `3306`, Username `root` → **Test Connection** → OK. Open the connection, then *File → Open SQL Script* → `attendance_db.sql` → click the lightning icon.

## 3. Run the web app

1. Install **Python 3.10+** from https://www.python.org/downloads/ (tick **Add python.exe to PATH**).
2. Open Command Prompt in the `attendance_system` folder:
   ```
   python -m venv venv
   venv\Scripts\activate            (Linux/Mac: source venv/bin/activate)
   pip install -r requirements.txt
   python app.py
   ```
3. Open **http://127.0.0.1:5000** in the browser.
4. Test the connection: add a student in the browser, then run `SELECT * FROM Student;` in the MySQL client. The new row is there.

Stop the server with **Ctrl + C**.

### Common problems

| Error | Fix |
|-------|-----|
| 2003: Can't connect to MySQL server on '127.0.0.1:3306' | MySQL service is stopped. Open `services.msc` and start **MySQL84**. |
| 1045: Access denied for user | Wrong user/password in `config.py`, or the setup script was not run. |
| 1049: Unknown database 'attendance_db' | Run `attendance_db.sql` first. |
| ModuleNotFoundError: No module named 'flask' | Activate the venv and run `pip install -r requirements.txt`. |

---

## 4. Database design (8 tables, from the ER diagram)

| Table | Primary key | Other columns | Foreign keys |
|-------|-------------|---------------|--------------|
| Department | dept_id | dept_name (UNIQUE), location | – |
| Course | course_id | course_name (UNIQUE), credits (CHECK 1–6) | dept_id → Department |
| Student | student_id (starts at 1001) | name, email (UNIQUE), phone, dob, gender | dept_id → Department |
| Enrollment | enrollment_id | enroll_date, status | student_id → Student, course_id → Course |
| Faculty | faculty_id | name, email (UNIQUE), designation | – |
| Class | class_id | room_no, time_slot (UNIQUE together) | faculty_id → Faculty |
| Attendance | attendance_id | date, status (Present/Absent), remarks | student_id → Student |
| Marks | marks_id | marks (CHECK 0–100), grade | student_id → Student, class_id → Class |

**Relationships**

| Relationship | Type | Implemented by |
|--------------|------|----------------|
| Department offers Course | 1 : N | Course.dept_id |
| Department has Student | 1 : N | Student.dept_id |
| Student enrolls in Course | M : N | Enrollment table |
| Faculty conducts Class | 1 : N | Class.faculty_id |
| Student has Attendance | 1 : N | Attendance.student_id |
| Student has Marks / Class has Marks | 1 : N | Marks.student_id, Marks.class_id |

**Delete rules:** Department, Course, Faculty and Class use `ON DELETE RESTRICT`, so they cannot be deleted while other rows use them. Enrollment, Attendance and Marks use `ON DELETE CASCADE` on student_id, so deleting a student removes their own records.

**Duplicates are blocked by UNIQUE keys:** one enrollment per (student, course), one attendance row per (student, date), one marks row per (student, class).

**Note on Attendance:** as in the given schema, Attendance has no class_id. So it is a daily register (one row per student per day). The class chosen while marking is saved in `remarks` (e.g. `Class #1 - Medical leave`). Marking the same date again updates the rows (`INSERT ... ON DUPLICATE KEY UPDATE`).

### Extra database objects
| Object | Name | What it does | Used in the app |
|--------|------|--------------|-----------------|
| View | `vw_attendance_summary` | Present days, total days and % for every student | Dashboard, Reports |
| Trigger | `trg_marks_grade_insert`, `trg_marks_grade_update` | Sets the grade from the marks (O, A+, A, B+, B, C, P, F) | Marks page |
| Procedure | `get_attendance_percentage(IN id, OUT pct)` | Returns one student's attendance % | Student report |
| Transaction | in `app.py → attendance()` | Saves the whole class's attendance together, or nothing if one row fails | Mark Attendance |

**Attendance % = (Present days ÷ Total attendance records) × 100**

---

## 5. Pages (modules)

| Page | What you can do | SQL / DB objects |
|------|-----------------|------------------|
| Dashboard | Totals, daily attendance bars, overall %, students below 75% | COUNT subqueries, GROUP BY date, view |
| Departments | Add, edit, delete | INSERT / UPDATE / DELETE, FK restrict |
| Courses | Add, edit, delete, assign to a department | JOIN Department |
| Students | Add, edit, delete, search by name or ID; shows department and location | JOIN, LIKE, cascade delete |
| Enrollments | Enroll a student in a course, remove | M:N table, UNIQUE key |
| Faculty | Add, edit, delete | LEFT JOIN Class + COUNT |
| Classes | Create (room, day, time, faculty), delete | UNIQUE (room_no, time_slot) |
| Attendance | Pick class + date (+ department) → mark Present/Absent → save; view records by date | Transaction, ON DUPLICATE KEY UPDATE |
| Marks | Enter or update marks; grade is set by the trigger | Trigger |
| Reports | Attendance % of all students, "Below 75%" filter, individual student report | View, stored procedure |

---

## 6. How the frontend talks to the backend (viva points)

1. The browser shows an HTML form, e.g. *Add student* on `/students`.
2. Pressing **Save** sends a **POST** request to Flask.
3. The function `students()` in `app.py` reads the form values from `request.form`.
4. It calls `db.execute("INSERT INTO Student (...) VALUES (%s, %s, ...)", values)`.
5. `db.py` opens a connection with `mysql.connector.connect(**DB_CONFIG)`, runs the SQL, then **COMMIT**s it.
6. Flask redirects back to `/students`. That page runs a **SELECT** and fills the table through the Jinja template (`{% for s in students %}`).
7. If MySQL rejects the data (duplicate email, foreign key, CHECK), the error number is turned into a message by `db_error_message()` and shown at the top of the page.

`%s` placeholders send the values separately from the SQL text, so user input can never change the query (**prevents SQL injection**).
