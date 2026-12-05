import os

from flask import Flask, jsonify

app = Flask(__name__)


@app.get("/")
def index():
    return jsonify(service="hello", message="Hello from Mini Heroku!")


@app.get("/health")
def health():
    return jsonify(status="alive")


@app.get("/ready")
def ready():
    if os.environ.get("DEMO_NOT_READY") == "1":
        return jsonify(status="not ready"), 503
    return jsonify(status="ready")
