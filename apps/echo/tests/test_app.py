import unittest
from unittest.mock import patch

from app import app


class EchoTest(unittest.TestCase):
    def setUp(self):
        self.client = app.test_client()

    def test_echo(self):
        response = self.client.get("/?message=hello+labbies")
        self.assertEqual(response.json, {"service": "echo", "message": "hello labbies"})

    def test_long_message_rejected(self):
        self.assertEqual(self.client.get("/", query_string={"message": "x" * 257}).status_code, 400)

    def test_health(self):
        self.assertEqual(self.client.get("/health").status_code, 200)

    def test_readiness(self):
        with patch.dict("os.environ", {"DEMO_NOT_READY": "0"}):
            self.assertEqual(self.client.get("/ready").status_code, 200)
        with patch.dict("os.environ", {"DEMO_NOT_READY": "1"}):
            self.assertEqual(self.client.get("/ready").status_code, 503)
