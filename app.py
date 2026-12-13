from flask import Flask, jsonify
from prometheus_flask_exporter import PrometheusMetrics
import socket
import os

app = Flask(__name__)

# Enable Prometheus metrics
metrics = PrometheusMetrics(app)


@app.route("/")
def home():
    return jsonify({
        "message": "DevOps Project Running",
        "hostname": socket.gethostname(),
        "environment": os.getenv("ENV", "development")
    })


@app.route("/health")
def health():
    return jsonify({
        "status": "UP"
    })


@app.route("/version")
def version():
    return jsonify({
        "version": "2.0.0"
    })


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
