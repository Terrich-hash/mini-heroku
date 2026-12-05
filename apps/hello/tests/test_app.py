import unittest
from unittest.mock import patch

from app import app


class ServiceTest(unittest.TestCase):
    def setUp(self):
        self.client = app.test_client()

    def test_home(self):
        response = self.client.get("/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json["service"], "hello")

    def test_health(self):
        self.assertEqual(self.client.get("/health").json, {"status": "alive"})

    def test_ready(self):
        with patch.dict("os.environ", {"DEMO_NOT_READY": "0"}):
            self.assertEqual(self.client.get("/ready").status_code, 200)

    def test_bad_rollout_is_alive_but_not_ready(self):
        with patch.dict("os.environ", {"DEMO_NOT_READY": "1"}):
            self.assertEqual(self.client.get("/ready").status_code, 503)
            self.assertEqual(self.client.get("/health").status_code, 200)
