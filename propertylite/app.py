import csv, os, time
import pymysql
from flask import Flask, jsonify, request

app = Flask(__name__)
CSV_PATH = os.environ.get("PROPERTY_DATA_PATH", "rets_property_sample.csv")
COLUMNS = ["L_ListingID", "L_City", "L_Keyword2", "LM_Dec_3", "LM_Int2_3", "L_SystemPrice", "L_Status"]


def get_connection():
    # DB_PASSWORD is injected by ECS from Secrets Manager at task start
    return pymysql.connect(
        host=os.environ["DB_HOST"],
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASSWORD"],
        database=os.environ["DB_NAME"],
        cursorclass=pymysql.cursors.DictCursor,
        connect_timeout=5,
    )


def init_db():
    """Create the properties table and load the sample listings the first time."""
    for _ in range(12):
        try:
            conn = get_connection()
            break
        except pymysql.err.OperationalError:
            time.sleep(5)
    else:
        raise RuntimeError("could not connect to the database")

    with conn:
        with conn.cursor() as cur:
            cur.execute(
                "CREATE TABLE IF NOT EXISTS properties ("
                "L_ListingID VARCHAR(32) PRIMARY KEY, L_City VARCHAR(100), L_Keyword2 VARCHAR(16), "
                "LM_Dec_3 VARCHAR(16), LM_Int2_3 VARCHAR(16), L_SystemPrice VARCHAR(32), L_Status VARCHAR(32))"
            )
            with open(CSV_PATH, newline="") as f:
                rows = [tuple(r[c] for c in COLUMNS) for r in csv.DictReader(f)]
            cur.executemany(
                f"INSERT IGNORE INTO properties ({', '.join(COLUMNS)}) VALUES ({', '.join(['%s'] * len(COLUMNS))})",
                rows,
            )
        conn.commit()


def load_properties():
    with get_connection() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT * FROM properties")
            return cur.fetchall()


@app.route("/health")
def health():
    return jsonify(status="ok", version="2.1")


@app.route("/properties")
def list_properties():
    city = request.args.get("city")
    rows = load_properties()
    if city:
        rows = [r for r in rows if r.get("L_City", "").lower() == city.lower()]
    return jsonify(rows[:50])


@app.route("/properties/<listing_id>")
def get_property(listing_id):
    rows = load_properties()
    match = next((r for r in rows if r.get("L_ListingID") == listing_id), None)
    if not match:
        return jsonify(error="not found"), 404
    return jsonify(match)


if __name__ == "__main__":
    init_db()
    app.run(host="0.0.0.0", port=8080)
