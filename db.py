"""Connection layer between Flask (backend) and MySQL (database).

Every function opens a connection with mysql-connector-python, runs one
SQL statement with %s placeholders (so user input is never pasted into
the SQL text - this prevents SQL injection) and closes the connection.
"""
import mysql.connector
from config import DB_CONFIG

Error = mysql.connector.Error


def get_connection():
    """Open a new connection to the attendance_db database."""
    return mysql.connector.connect(**DB_CONFIG)


def query(sql, params=(), one=False):
    """Run a SELECT and return the rows as a list of dictionaries.
    With one=True only the first row (or None) is returned."""
    conn = get_connection()
    try:
        cur = conn.cursor(dictionary=True)
        cur.execute(sql, params)
        rows = cur.fetchall()
        if one:
            return rows[0] if rows else None
        return rows
    finally:
        conn.close()


def execute(sql, params=()):
    """Run an INSERT / UPDATE / DELETE, save it with COMMIT
    and return the id of the new row (for INSERT)."""
    conn = get_connection()
    try:
        cur = conn.cursor()
        cur.execute(sql, params)
        conn.commit()
        return cur.lastrowid
    except Error:
        conn.rollback()
        raise
    finally:
        conn.close()


def call_procedure(name, args):
    """Call a stored procedure. Returns the arguments with OUT values filled in."""
    conn = get_connection()
    try:
        cur = conn.cursor()
        return cur.callproc(name, args)
    finally:
        conn.close()
