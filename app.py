from flask import Flask, jsonify
import socket
import os

app = Flask(__name__)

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
        "version": "1.0.0"
    })

@app.route("/hostname")
def hostname():
    return socket.gethostname()

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)