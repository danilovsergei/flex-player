import io
import json
import os
import py_compile
import sys
import tempfile
import threading
import unittest
from unittest import mock

TESTS_DIR = os.path.dirname(os.path.abspath(__file__))
if TESTS_DIR not in sys.path:
    sys.path.insert(0, TESTS_DIR)

import mock_server
import mock_server_state as state

MOCK_SERVER_PATH = os.path.join(TESTS_DIR, "mock_server.py")


class MockServerUnmatchTest(unittest.TestCase):
    def setUp(self):
        state.reset_state()
        self.handler_cls = mock_server.MockPlexHandler

    def tearDown(self):
        state.reset_state()

    def _call(self, method, path):
        handler = self.handler_cls.__new__(self.handler_cls)
        handler.path = path
        handler.command = method
        handler.headers = {}
        handler.wfile = io.BytesIO()
        handler.status = None
        handler.headers_sent = {}
        handler.send_response = lambda code, message=None: setattr(handler, "status", code)
        handler.send_header = lambda k, v: handler.headers_sent.__setitem__(k, v)
        handler.end_headers = lambda: None
        handler.log_message = lambda fmt, *args: None

        with mock.patch.object(state, "log_request"), mock.patch("builtins.print"):
            getattr(handler, f"do_{method}")()
        body = json.loads(handler.wfile.getvalue().decode("utf-8"))
        return handler.status, body

    def test_mock_server_compiles(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            py_compile.compile(MOCK_SERVER_PATH, cfile=os.path.join(tmpdir, "mock_server.pyc"), doraise=True)

    def test_unknown_routes_return_404(self):
        for method in ("GET", "PUT", "POST", "DELETE"):
            status, body = self._call(method, "/no/such/plex/endpoint")
            self.assertEqual(status, 404, f"{method} unknown route should return 404")
            self.assertIn("error", body)

        for method, path in (
            ("PUT", "/library/collections/300/bogus"),
            ("POST", "/library/collections/extra"),
            ("DELETE", "/library/collections/"),
            ("DELETE", "/library/collections/300/extra"),
            ("DELETE", "/playlists/"),
            ("DELETE", "/playlists/p1/bogus"),
            ("DELETE", "/playlists/p1/items/123"),
        ):
            status, body = self._call(method, path)
            self.assertEqual(status, 404, f"{method} {path} should return 404")
            self.assertIn("error", body)
        self.assertEqual(state.DELETED_PLAYLISTS, [])

    def test_hubs_search_uses_query_param(self):
        status, body = self._call("GET", "/hubs/search?query=Matrix")
        self.assertEqual(status, 200)
        movie_hub = body["MediaContainer"]["Hub"][0]
        self.assertEqual(movie_hub["Metadata"][0]["title"], "Movie: Matrix")

    def test_collection_ids_do_not_collide_with_301(self):
        status, _ = self._call("PUT", "/library/sections/1/all?collection[0].tag.tag=NewCol&id=100")
        self.assertEqual(status, 200)
        status, _ = self._call("POST", "/library/collections?title=AnotherCol")
        self.assertEqual(status, 200)

        self.assertEqual(state.COLLECTIONS["301"]["title"], "Smart Mock Collection")
        self.assertTrue(state.COLLECTIONS["301"]["smart"])
        new_ids = {cid for cid, c in state.COLLECTIONS.items() if c["title"] in ("NewCol", "AnotherCol")}
        self.assertEqual(len(new_ids), 2)
        for cid in new_ids:
            self.assertGreaterEqual(int(cid), 401)

        new_col_id = next(cid for cid, c in state.COLLECTIONS.items() if c["title"] == "NewCol")
        status, col_children = self._call("GET", f"/library/collections/{new_col_id}/children")
        self.assertEqual(status, 200)
        self.assertEqual(col_children["MediaContainer"]["Metadata"][0]["ratingKey"], "100")

        status, col_filter = self._call("GET", "/library/sections/1/collection")
        self.assertEqual(status, 200)
        self.assertEqual(col_filter["MediaContainer"]["Directory"][0]["title"], "Collection 1")

        status, _ = self._call(
            "PUT",
            "/library/collections/300/items?uri=server%3A%2F%2Fmock_machine%2Fcom.plexapp.plugins.library%2Flibrary%2Fmetadata%2F905",
        )
        self.assertEqual(status, 200)
        status, existing_children = self._call("GET", "/library/collections/300/children")
        self.assertEqual(status, 200)
        keys = [item["ratingKey"] for item in existing_children["MediaContainer"]["Metadata"]]
        self.assertIn("102", keys)
        self.assertIn("905", keys)

    def test_rate_timeline_and_playlist_routes(self):
        status, _ = self._call("PUT", "/:/rate?key=100&rating=8")
        self.assertEqual(status, 200)
        status, body = self._call("PUT", "/:/rate?key=fail_500&rating=8")
        self.assertEqual(status, 500)
        self.assertIn("error", body)

        status, _ = self._call("GET", "/:/timeline?ratingKey=100&state=playing")
        self.assertEqual(status, 200)

        status, pl_body = self._call("POST", "/playlists?type=audio&title=Mix&uri=server%3A%2F%2Fmock%2Fcom.plexapp.plugins.library%2Flibrary%2Fmetadata%2F701%2C702")
        self.assertEqual(status, 200)
        created = pl_body["MediaContainer"]["Metadata"][0]
        self.assertEqual(created["title"], "Mix")
        self.assertEqual(created["leafCount"], 2)
        new_pid = created["ratingKey"]

        _, listed = self._call("GET", "/playlists")
        self.assertIn(new_pid, [p["ratingKey"] for p in listed["MediaContainer"]["Metadata"]])
        _, items_body = self._call("GET", f"/playlists/{new_pid}/items")
        self.assertEqual([it["ratingKey"] for it in items_body["MediaContainer"]["Metadata"]], ["701", "702"])

        status, col_body = self._call("POST", "/library/collections?title=SmartMix&smart=1&uri=library%3A%2F%2Fsection%2F1")
        self.assertEqual(status, 200)
        col_meta = col_body["MediaContainer"]["Metadata"][0]
        self.assertTrue(col_meta["smart"])
        self.assertEqual(col_meta["content"], "library://section/1")

        self.assertGreater(len(state.PLAYLIST_ITEMS["p1"]), 0)
        status, _ = self._call("DELETE", "/playlists/p1/items")
        self.assertEqual(status, 200)
        self.assertEqual(state.PLAYLIST_ITEMS["p1"], [])

    def test_api_v2_resources_auth_and_payload(self):
        status, body = self._call("GET", "/api/v2/resources")
        self.assertEqual(status, 401)
        self.assertIn("error", body)

        handler = self.handler_cls.__new__(self.handler_cls)
        handler.path = "/api/v2/resources?includeHttps=1"
        handler.command = "GET"
        handler.headers = {"X-Plex-Token": "expired_test_token"}
        handler.wfile = io.BytesIO()
        handler.status = None
        handler.send_response = lambda code, message=None: setattr(handler, "status", code)
        handler.send_header = lambda k, v: None
        handler.end_headers = lambda: None
        handler.log_message = lambda fmt, *args: None
        with mock.patch.object(state, "log_request"), mock.patch("builtins.print"):
            handler.do_GET()
        self.assertEqual(handler.status, 401)

        handler.headers = {"X-Plex-Token": "valid-tok"}
        handler.wfile = io.BytesIO()
        handler.status = None
        with mock.patch.object(state, "log_request"), mock.patch("builtins.print"):
            handler.do_GET()
        self.assertEqual(handler.status, 200)
        servers = json.loads(handler.wfile.getvalue().decode("utf-8"))
        self.assertEqual(len(servers), 1)
        self.assertEqual(servers[0]["accessToken"], "valid-tok")

    def test_unmatch_returns_500_for_error_key(self):
        status, body = self._call("PUT", "/library/metadata/998/unmatch")
        self.assertEqual(status, 500)
        self.assertIn("error", body)

    def test_unmatch_delayed_thumb_and_reset(self):
        status, _ = self._call("PUT", "/library/metadata/102/unmatch")
        self.assertEqual(status, 200)

        status, body = self._call("GET", "/library/metadata/102")
        self.assertEqual(status, 200)
        meta1 = body["MediaContainer"]["Metadata"][0]
        self.assertEqual(meta1["guid"], "tv.plex.agents.none://102")
        self.assertEqual(meta1["title"], "Unmatched File 102")
        self.assertNotIn("thumb", meta1)

        _, col_before = self._call("GET", "/library/collections/302/children")
        self.assertNotIn("thumb", col_before["MediaContainer"]["Metadata"][0])

        _, body2 = self._call("GET", "/library/metadata/102")
        meta2 = body2["MediaContainer"]["Metadata"][0]
        self.assertEqual(meta2.get("thumb"), "/library/metadata/102/thumb/1798262632")

        _, col_after = self._call("GET", "/library/collections/302/children")
        self.assertEqual(col_after["MediaContainer"]["Metadata"][0].get("thumb"), "/library/metadata/102/thumb/1798262632")

        _, state_before = self._call("GET", "/tests/unmatch_state")
        self.assertEqual(state_before["unmatchedCount"], 1)

        status, _ = self._call("POST", "/tests/reset_unmatched")
        self.assertEqual(status, 200)
        _, state_after = self._call("GET", "/tests/unmatch_state")
        self.assertEqual(state_after["unmatchedCount"], 0)
        self.assertEqual(state_after["matchedOverrideCount"], 0)
        _, restored = self._call("GET", "/library/metadata/102")
        self.assertEqual(restored["MediaContainer"]["Metadata"][0]["guid"], "plex://movie/mock-102")

    def test_match_search_apply_delayed_metadata_and_reset(self):
        status, body = self._call("GET", "/library/metadata/102/matches?manual=1")
        self.assertEqual(status, 200)
        results = body["MediaContainer"]["SearchResult"]
        self.assertEqual(len(results), 2)
        self.assertEqual(results[0]["name"], "Vengeance")

        status, filtered = self._call("GET", "/library/metadata/102/matches?manual=1&title=Revenge")
        self.assertEqual(status, 200)
        f_results = filtered["MediaContainer"]["SearchResult"]
        self.assertEqual(len(f_results), 1)
        self.assertEqual(f_results[0]["name"], "Revenge")
        self.assertEqual(f_results[0]["year"], 2024)

        status, by_year = self._call("GET", "/library/metadata/102/matches?manual=1&year=2024")
        self.assertEqual(status, 200)
        y_results = by_year["MediaContainer"]["SearchResult"]
        self.assertEqual(len(y_results), 1)
        self.assertEqual(y_results[0]["name"], "Revenge")

        status, no_match = self._call("GET", "/library/metadata/102/matches?manual=1&year=1999")
        self.assertEqual(status, 200)
        self.assertEqual(len(no_match["MediaContainer"]["SearchResult"]), 0)

        status, err_body = self._call("PUT", "/library/metadata/998/match?guid=plex://movie/matched-revenge&name=Revenge&year=2024")
        self.assertEqual(status, 500)
        self.assertIn("error", err_body)

        status, _ = self._call("PUT", "/library/metadata/102/unmatch")
        self.assertEqual(status, 200)
        status, _ = self._call("PUT", "/library/metadata/102/match?guid=plex://movie/matched-revenge&name=Revenge&year=2024")
        self.assertEqual(status, 200)

        _, body1 = self._call("GET", "/library/metadata/102")
        meta1 = body1["MediaContainer"]["Metadata"][0]
        self.assertEqual(meta1["guid"], "plex://movie/matched-revenge")
        self.assertEqual(meta1["title"], "Revenge")
        self.assertNotIn("summary", meta1)
        self.assertEqual(meta1.get("thumb"), "/library/metadata/102/thumb/1798265522")
        self.assertNotEqual(meta1.get("thumb"), "/library/metadata/102/thumb/1798262632")

        _, col_before = self._call("GET", "/library/collections/302/children")
        self.assertNotIn("summary", col_before["MediaContainer"]["Metadata"][0])
        self.assertEqual(col_before["MediaContainer"]["Metadata"][0].get("thumb"), "/library/metadata/102/thumb/1798265522")

        _, body2 = self._call("GET", "/library/metadata/102")
        meta2 = body2["MediaContainer"]["Metadata"][0]
        self.assertEqual(meta2.get("summary"), "Matched description for Revenge")
        self.assertEqual(meta2.get("thumb"), "/library/metadata/102/thumb/matched-poster-1")

        _, col_after = self._call("GET", "/library/collections/302/children")
        self.assertEqual(col_after["MediaContainer"]["Metadata"][0].get("summary"), "Matched description for Revenge")
        self.assertEqual(col_after["MediaContainer"]["Metadata"][0].get("thumb"), "/library/metadata/102/thumb/matched-poster-1")

        _, state_before = self._call("GET", "/tests/unmatch_state")
        self.assertEqual(state_before["matchedOverrideCount"], 1)

        status, _ = self._call("POST", "/tests/reset_unmatched")
        self.assertEqual(status, 200)
        _, state_after = self._call("GET", "/tests/unmatch_state")
        self.assertEqual(state_after["unmatchedCount"], 0)
        self.assertEqual(state_after["matchedOverrideCount"], 0)
        _, restored = self._call("GET", "/library/metadata/102")
        self.assertEqual(restored["MediaContainer"]["Metadata"][0]["guid"], "plex://movie/mock-102")

    def test_ondeck_override_and_reset(self):
        status, default_body = self._call("GET", "/library/onDeck")
        self.assertEqual(status, 200)
        self.assertEqual(len(default_body["MediaContainer"]["Metadata"]), 2)

        status, _ = self._call("POST", "/tests/set_ondeck?mode=empty")
        self.assertEqual(status, 200)
        _, empty_body = self._call("GET", "/library/onDeck")
        self.assertEqual(empty_body["MediaContainer"]["size"], 0)
        self.assertEqual(empty_body["MediaContainer"]["Metadata"], [])

        _, state_empty = self._call("GET", "/tests/ondeck_state")
        self.assertTrue(state_empty["hasOverride"])
        self.assertEqual(state_empty["overrideCount"], 0)

        status, _ = self._call("POST", "/tests/set_ondeck?mode=external_movie")
        self.assertEqual(status, 200)
        _, ext_body = self._call("GET", "/library/sections/1/onDeck")
        self.assertEqual(ext_body["MediaContainer"]["size"], 1)
        self.assertEqual(ext_body["MediaContainer"]["Metadata"][0]["title"], "External Player Movie")

        status, _ = self._call("POST", "/tests/reset_ondeck")
        self.assertEqual(status, 200)
        _, state_reset = self._call("GET", "/tests/ondeck_state")
        self.assertFalse(state_reset["hasOverride"])
        _, restored_body = self._call("GET", "/library/onDeck")
        self.assertEqual(len(restored_body["MediaContainer"]["Metadata"]), 2)

    def test_sse_stream_auth_broadcast_and_cleanup(self):
        handler_401 = self.handler_cls.__new__(self.handler_cls)
        handler_401.path = "/:/eventsource/notifications"
        handler_401.command = "GET"
        handler_401.headers = {}
        handler_401.wfile = io.BytesIO()
        handler_401.status = None
        handler_401.send_response = lambda code, message=None: setattr(handler_401, "status", code)
        handler_401.send_header = lambda k, v: None
        handler_401.end_headers = lambda: None
        handler_401.do_GET()
        self.assertEqual(handler_401.status, 401)

        buf = io.BytesIO()
        connected_evt = threading.Event()
        real_write = buf.write

        def notifying_write(data):
            real_write(data)
            if b": connected" in data:
                connected_evt.set()

        buf.write = notifying_write
        buf.flush = lambda: None

        sse_handler = self.handler_cls.__new__(self.handler_cls)
        sse_handler.path = "/:/eventsource/notifications"
        sse_handler.command = "GET"
        sse_handler.headers = {"X-Plex-Token": "mocktoken"}
        sse_handler.wfile = buf
        sse_handler.status = None
        sse_handler.send_response = lambda code, message=None: setattr(sse_handler, "status", code)
        sse_handler.send_header = lambda k, v: None
        sse_handler.end_headers = lambda: None

        thread = threading.Thread(target=sse_handler.do_GET, daemon=True)
        thread.start()
        self.assertTrue(connected_evt.wait(timeout=2.0))

        _, status_before = self._call("GET", "/tests/sse_status")
        self.assertEqual(status_before["connectedClients"], 1)

        status, push_body = self._call("POST", "/tests/push_sse_event?event=playing&state=paused&ratingKey=777&viewOffset=3600000")
        self.assertEqual(status, 200)
        self.assertEqual(push_body["delivered"], 1)

        with state.SSE_LOCK:
            for client_q in list(state.SSE_CLIENTS):
                client_q.put(None)
        thread.join(timeout=2.0)
        self.assertFalse(thread.is_alive())

        _, status_after = self._call("GET", "/tests/sse_status")
        self.assertEqual(status_after["connectedClients"], 0)
        stream_text = buf.getvalue().decode("utf-8")
        self.assertIn(": connected", stream_text)
        self.assertIn("event: playing", stream_text)
        self.assertIn('"ratingKey": "777"', stream_text)


if __name__ == "__main__":
    unittest.main()
