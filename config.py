"""Database connection settings.

The Flask app logs in to MySQL with the user created at the end of
database/attendance_db.sql. Change these values if your setup is different.
"""

DB_CONFIG = {
    "host": "127.0.0.1",          # MySQL Server runs on this computer
    "port": 3306,                 # default MySQL port
    "user": "attendance_app",     # created by attendance_db.sql
    "password": "Attend@123",
    "database": "attendance_db",
}

# Used by Flask to sign the short success / error messages shown on each page
SECRET_KEY = "change-this-secret-key"
