# ==================================================
# RSN-Cloud - Aplicacion web Flask
# ==================================================

import json
import os
import time
from urllib.request import Request, urlopen

import boto3
import psycopg2
from botocore.config import Config
from flask import Flask, jsonify, render_template, Response

# --------------------------------------------------
# 1. Configuracion de la aplicacion y servicios AWS
# --------------------------------------------------

app = Flask(__name__, static_folder=None)

region = os.environ["AWS_REGION"]
bucket = os.environ["BUCKET_NAME"]

config = Config(
    connect_timeout=3,
    read_timeout=4,
    retries={"total_max_attempts": 2}
)

s3 = boto3.client(
    "s3",
    region_name=region,
    config=config
)

sm = boto3.client(
    "secretsmanager",
    region_name=region,
    config=config
)

_secret = None
_expires = 0

# --------------------------------------------------
# 2. Obtencion de metadatos EC2 mediante IMDSv2
# --------------------------------------------------

def metadata():
    base = "http://169.254.169.254/latest/"

    req = Request(
        base + "api/token",
        method="PUT",
        headers={
            "X-aws-ec2-metadata-token-ttl-seconds": "60"
        }
    )

    with urlopen(req, timeout=2) as res:
        token = res.read().decode()

    def get(path):
        req = Request(
            base + "meta-data/" + path,
            headers={
                "X-aws-ec2-metadata-token": token
            }
        )

        with urlopen(req, timeout=2) as res:
            return res.read().decode()

    return get("instance-id"), get("placement/availability-zone")

# --------------------------------------------------
# 3. Recuperacion de credenciales PostgreSQL
# --------------------------------------------------

def credentials():
    global _secret, _expires

    if _secret is None or time.monotonic() >= _expires:
        result = sm.get_secret_value(
            SecretId=os.environ["DB_SECRET_ARN"]
        )

        _secret = json.loads(result["SecretString"])
        _expires = time.monotonic() + 60

    return _secret

# --------------------------------------------------
# 4. Comprobacion de Amazon RDS PostgreSQL
# --------------------------------------------------

def db_ok():
    global _expires

    try:
        secret = credentials()

        conn = psycopg2.connect(
            host=os.environ["DB_HOST"],
            port=5432,
            dbname="rsnapp",
            user=secret["username"],
            password=secret["password"],
            connect_timeout=4,
            sslmode="verify-full",
            sslrootcert="/opt/rsn/rds-ca.pem",
            options="-c statement_timeout=3000"
        )

        try:
            with conn.cursor() as cur:
                cur.execute("SELECT 1")
                return cur.fetchone() == (1,)

        finally:
            conn.close()

    except Exception:
        _expires = 0
        app.logger.warning("Database probe failed")
        return False

# --------------------------------------------------
# 5. Recuperacion de objetos Amazon S3
# --------------------------------------------------

def read_object(key):
    obj = s3.get_object(
        Bucket=bucket,
        Key=key
    )

    try:
        return obj["Body"].read()

    finally:
        obj["Body"].close()


def s3_ok():
    try:
        return (
            read_object("static/health.txt").strip()
            == b"RSN-S3-OK"
        )

    except Exception:
        app.logger.warning("Storage probe failed")
        return False

# --------------------------------------------------
# 6. Consolidacion del estado de la infraestructura
# --------------------------------------------------

def status():
    try:
        instance, az = metadata()

    except Exception:
        instance, az = "unknown", "unknown"

    return {
        "instance": instance,
        "az": az,
        "region": region,
        "database": db_ok(),
        "storage": s3_ok()
    }

# --------------------------------------------------
# 7. Endpoint de disponibilidad del servidor
# --------------------------------------------------

@app.get("/health")
def health():
    return "OK", 200

# --------------------------------------------------
# 8. Endpoint de diagnostico en formato JSON
# --------------------------------------------------

@app.get("/api/status")
def api_status():
    result = status()

    response = jsonify(result)
    response.headers["Cache-Control"] = "no-store"

    return (
        response,
        200 if result["database"] and result["storage"] else 503
    )

# --------------------------------------------------
# 9. Dashboard principal
# --------------------------------------------------

@app.get("/")
def home():
    return render_template(
        "index.html",
        result=status()
    )

# --------------------------------------------------
# 10. Hoja de estilos recuperada desde Amazon S3
# --------------------------------------------------

@app.get("/assets/style.css")
def style():
    try:
        return Response(
            read_object("static/style.css"),
            mimetype="text/css"
        )

    except Exception:
        app.logger.warning("Stylesheet retrieval failed")

        return Response(
            "body{font-family:sans-serif}",
            mimetype="text/css"
        )