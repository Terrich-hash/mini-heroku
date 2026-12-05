import os

from flask import Flask, jsonify, request

app = Flask(__name__)


@app.get("/")
def index():
    message = request.args.get("message", "Hello from Echo!")
    if len(message) > 256:
        return jsonify(error="message must be at most 256 characters"), 400
    return jsonify(service="echo", message=message)


@app.get("/health")
def health():
    return jsonify(status="alive")


@app.get("/ready")
def ready():
    if os.environ.get("DEMO_NOT_READY") == "1":
        return jsonify(status="not ready"), 503
    return jsonify(status="ready")
