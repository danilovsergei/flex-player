import copy
import http.server
import json
import os
import ssl
import sys
from urllib.parse import parse_qs, urlparse

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import mock_server_get
import mock_server_state as state


class MockPlexHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, format, *args):
        state.log_request(format % args)

    def do_PUT(self):
        state.log_request("PUT " + self.path)
        parsed_path = urlparse(self.path)
        path = parsed_path.path
        query = parse_qs(parsed_path.query)

        if path == "/:/rate":
            if query.get("key", [""])[0] == "fail_500":
                state.send_json(self, 500, {"error": "Rating failed"})
                return
            state.send_json(self, 200, b"{}")
            return

        if path.startswith("/library/metadata/") and path.endswith("/unmatch"):
            parts = path.split("/")
            rk = parts[3] if len(parts) > 3 else ""
            if rk == "998":
                state.send_json(self, 500, {"error": "Simulated unmatch failure"})
                return
            if rk:
                state.UNMATCHED_ITEMS.add(rk)
                state.UNMATCHED_POLL_COUNTS[rk] = 0
                state.MATCHED_OVERRIDES.pop(rk, None)
                state.MATCH_POLL_COUNTS.pop(rk, None)
            state.send_json(self, 200, b"{}")
            return

        if path.startswith("/library/metadata/") and path.endswith("/match"):
            parts = path.split("/")
            rk = parts[3] if len(parts) > 3 else ""
            guid = query.get("guid", [""])[0]
            name = query.get("name", [""])[0]
            year = query.get("year", [""])[0]
            if rk == "998":
                state.send_json(self, 500, {"error": "Simulated match failure"})
                return
            if rk:
                state.UNMATCHED_ITEMS.discard(rk)
                state.UNMATCHED_POLL_COUNTS.pop(rk, None)
                state.MATCH_POLL_COUNTS[rk] = 0
                resolved_name = name or ("Matched Movie " + rk)
                state.MATCHED_OVERRIDES[rk] = {
                    "guid": guid or ("plex://movie/matched-" + rk),
                    "title": resolved_name,
                    "year": int(year) if (year.isascii() and year.isdigit()) else 2026,
                    "summary": "Matched description for " + resolved_name,
                    "thumb": "/library/metadata/" + rk + "/thumb/matched-poster-1",
                }
            state.send_json(self, 200, b"{}")
            return

        if path.startswith("/playlists/") and path.endswith("/items"):
            pid = path.split("/")[2]
            uri = query.get("uri", [""])[0]
            if uri:
                keys_str = uri.split("/")[-1]
                keys = keys_str.split(",")
                if pid not in state.PLAYLIST_ITEMS:
                    state.PLAYLIST_ITEMS[pid] = []
                for k in keys:
                    state.PLAYLIST_ITEMS[pid].append({
                        "ratingKey": k,
                        "title": "Appended " + k,
                        "parentTitle": "Appended Album",
                        "grandparentTitle": "Appended Artist",
                        "type": "track",
                        "duration": 100000,
                        "Media": [{"Part": [{"file": "/media/appended.mp3"}]}],
                    })
                for pl in state.CREATED_PLAYLISTS:
                    if pl["ratingKey"] == pid:
                        pl["leafCount"] = len(state.PLAYLIST_ITEMS[pid])
                        break
            state.send_json(self, 200, b"{}")
            return

        if path.startswith("/library/collections/"):
            parts = path.split("/")
            if len(parts) == 5 and parts[1] == "library" and parts[2] == "collections" and parts[3] and parts[4] == "items":
                cid = parts[3]
                uri = query.get("uri", [""])[0]
                if cid in state.COLLECTIONS and uri and "/library/metadata/" in uri:
                    ids_str = uri.rsplit("/library/metadata/", 1)[-1]
                    for item_id in ids_str.split(","):
                        if item_id and item_id not in state.COLLECTIONS[cid]["items"]:
                            state.COLLECTIONS[cid]["items"].append(item_id)
                state.send_json(self, 200, b"{}")
                return
            if len(parts) == 4 and parts[1] == "library" and parts[2] == "collections" and parts[3]:
                cid = parts[3]
                uri = query.get("uri", [""])[0]
                if cid in state.COLLECTIONS and uri:
                    state.COLLECTIONS[cid]["content"] = uri
                state.send_json(self, 200, b"{}")
                return

        if path.startswith("/library/sections/") and path.endswith("/all"):
            col_add = query.get("collection", [""])[0]
            col_tag = query.get("collection[0].tag.tag", [""])[0]
            ids_str = query.get("id", [""])[0]
            ids = ids_str.split(",") if ids_str else []

            if col_tag:
                found_id = None
                for cid, c in state.COLLECTIONS.items():
                    if c["title"] == col_tag:
                        found_id = cid
                        break
                if not found_id:
                    found_id = str(state.NEXT_COLLECTION_ID)
                    state.COLLECTIONS[found_id] = {"title": col_tag, "items": []}
                    state.NEXT_COLLECTION_ID += 1
                for item in ids:
                    if item not in state.COLLECTIONS[found_id]["items"]:
                        state.COLLECTIONS[found_id]["items"].append(item)
            elif col_add and col_add in state.COLLECTIONS:
                for item in ids:
                    if item not in state.COLLECTIONS[col_add]["items"]:
                        state.COLLECTIONS[col_add]["items"].append(item)
            state.send_json(self, 200, b"{}")
            return

        state.send_json(self, 404, {"error": f"Unknown PUT endpoint: {path}"})

    def do_POST(self):
        state.log_request("POST " + self.path)
        parsed_path = urlparse(self.path)
        path = parsed_path.path
        query = parse_qs(parsed_path.query)

        if path == "/tests/reset_unmatched":
            state.UNMATCHED_ITEMS.clear()
            state.UNMATCHED_POLL_COUNTS.clear()
            state.MATCHED_OVERRIDES.clear()
            state.MATCH_POLL_COUNTS.clear()
            state.send_json(self, 200, b"{}")
            return

        if path == "/tests/reset_watched":
            state.WATCHED_OVERRIDES.clear()
            state.send_json(self, 200, b"{}")
            return

        if path == "/tests/set_ondeck":
            content_len = int(self.headers.get("Content-Length", "0") or 0) if getattr(self, "headers", None) else 0
            raw_body = self.rfile.read(content_len) if content_len > 0 else b""
            mode = query.get("mode", [""])[0]
            new_override = []
            if raw_body:
                try:
                    parsed_body = json.loads(raw_body.decode("utf-8"))
                    if isinstance(parsed_body, dict) and isinstance(parsed_body.get("items"), list):
                        new_override = parsed_body["items"]
                except Exception:
                    new_override = []
            elif mode == "external_movie":
                new_override = [copy.deepcopy(state.EXTERNAL_ONDECK_MOVIE)]
            state.ONDECK_OVERRIDE = new_override
            state.send_json(self, 200, {"overrideCount": len(new_override)})
            return

        if path == "/tests/reset_ondeck":
            state.ONDECK_OVERRIDE = None
            state.send_json(self, 200, b"{}")
            return

        if path == "/tests/push_sse_event":
            content_len = int(self.headers.get("Content-Length", "0") or 0) if getattr(self, "headers", None) else 0
            raw_body = self.rfile.read(content_len) if content_len > 0 else b""
            event_name = query.get("event", [""])[0]
            payload = None
            if raw_body:
                try:
                    parsed_body = json.loads(raw_body.decode("utf-8"))
                    if isinstance(parsed_body, dict):
                        event_name = parsed_body.get("event", event_name)
                        payload = parsed_body.get("data")
                except Exception:
                    payload = raw_body.decode("utf-8", errors="replace")
            if payload is None:
                if event_name == "playing":
                    payload = {
                        "PlaySessionStateNotification": [{
                            "sessionKey": query.get("sessionKey", ["1"])[0],
                            "state": query.get("state", ["paused"])[0],
                            "ratingKey": query.get("ratingKey", ["777"])[0],
                            "viewOffset": int(query.get("viewOffset", ["3600000"])[0]),
                        }]
                    }
                elif event_name == "timeline":
                    payload = {
                        "TimelineEntry": [{
                            "identifier": "com.plexapp.plugins.library",
                            "sectionID": query.get("sectionID", ["1"])[0],
                            "itemID": query.get("itemID", ["777"])[0],
                            "state": int(query.get("state", ["5"])[0]),
                        }]
                    }
                else:
                    payload = {"message": query.get("message", ["noop"])[0]}
            delivered = state.broadcast_sse(event_name, payload)
            state.send_json(self, 200, {"delivered": delivered})
            return

        if path == "/tests/close_sse_clients":
            closed = state.broadcast_sse_raw(None)
            state.send_json(self, 200, {"closed": closed})
            return

        if path == "/tests/push_sse_scenario":
            scenario = query.get("name", [""])[0]
            delivered = 0
            if scenario == "multiline_container":
                delivered = state.broadcast_sse_raw(
                    b'data: {"NotificationContainer":{"type":"playing",\r\n'
                    b'data: "PlaySessionStateNotification":[{"ratingKey":777,"state":"paused"}]}}\r\n\r\n'
                )
            elif scenario == "playing_tick":
                delivered = state.broadcast_sse("playing", {
                    "PlaySessionStateNotification": [{"ratingKey": "555", "state": "playing"}]
                })
            elif scenario == "timeline_other_id":
                delivered = state.broadcast_sse("timeline", {
                    "TimelineEntry": [{"identifier": "com.plexapp.plugins.other", "state": 5}]
                })
            elif scenario == "timeline_intermediate":
                delivered = state.broadcast_sse("timeline", {
                    "TimelineEntry": [{"identifier": "com.plexapp.plugins.library", "state": 0}]
                })
            elif scenario == "timeline_state9":
                delivered = state.broadcast_sse("timeline", {
                    "TimelineEntry": [{"identifier": "com.plexapp.plugins.library", "state": 9}]
                })
            elif scenario == "timeline_missing_state":
                delivered = state.broadcast_sse("timeline", {
                    "TimelineEntry": [{"identifier": "com.plexapp.plugins.library"}]
                })
            elif scenario == "timeline_then_playing":
                delivered = state.broadcast_sse_raw(
                    b"event: timeline\n"
                    b'data: {"TimelineEntry":[{"identifier":"com.plexapp.plugins.library","state":9}]}\n\n'
                    b"event: playing\n"
                    b'data: {"PlaySessionStateNotification":[{"ratingKey":"888","state":"paused"}]}\n\n'
                )
            elif scenario == "oversized_data_lines":
                chunk = b"data: " + (b"x" * 65536) + b"\n"
                for _ in range(18):
                    delivered = state.broadcast_sse_raw(chunk)
                state.broadcast_sse_raw(b"\n")
            elif scenario == "oversized_event_name":
                delivered = state.broadcast_sse_raw(
                    b"event: " + (b"e" * 1200) + b'\ndata: {"TimelineEntry":[{"identifier":"com.plexapp.plugins.library","state":5}]}\n\n'
                )
            state.send_json(self, 200, {"delivered": delivered, "scenario": scenario})
            return

        if path == "/library/collections":
            col_title = query.get("title", [""])[0]
            is_smart = query.get("smart", ["0"])[0] == "1"
            content_uri = query.get("uri", [""])[0]
            metadata = []
            if col_title:
                found_id = str(state.NEXT_COLLECTION_ID)
                state.COLLECTIONS[found_id] = {
                    "title": col_title,
                    "items": [],
                    "smart": is_smart,
                    "content": content_uri,
                }
                state.NEXT_COLLECTION_ID += 1
                metadata.append({
                    "ratingKey": found_id,
                    "title": col_title,
                    "type": "collection",
                    "smart": is_smart,
                    "content": content_uri,
                })
            state.send_json(self, 200, {"MediaContainer": {"size": len(metadata), "Metadata": metadata}})
            return

        if path == "/playlists":
            pl_title = query.get("title", [""])[0]
            pl_type = query.get("type", ["audio"])[0]
            is_smart = query.get("smart", ["0"])[0] == "1"
            uri = query.get("uri", [""])[0]
            items = []
            if uri:
                keys_str = uri.split("/")[-1]
                for k in keys_str.split(","):
                    if k:
                        items.append({
                            "ratingKey": k,
                            "title": "Track " + k,
                            "parentTitle": "Mock Album",
                            "grandparentTitle": "Mock Artist",
                            "type": "track",
                            "duration": 180000,
                            "Media": [{"Part": [{"file": f"/media/{k}.mp3"}]}],
                        })
            new_id = f"p{state.NEXT_PLAYLIST_ID}"
            state.NEXT_PLAYLIST_ID += 1
            entry = {
                "ratingKey": new_id,
                "title": pl_title or f"Playlist {new_id}",
                "playlistType": pl_type,
                "leafCount": len(items),
                "smart": is_smart,
            }
            state.CREATED_PLAYLISTS.append(entry)
            state.PLAYLIST_ITEMS[new_id] = items
            state.send_json(self, 200, {"MediaContainer": {"size": 1, "Metadata": [entry]}})
            return

        state.send_json(self, 404, {"error": f"Unknown POST endpoint: {path}"})

    def do_DELETE(self):
        state.log_request("DELETE " + self.path)
        parsed_path = urlparse(self.path)
        path = parsed_path.path

        if path.startswith("/library/collections/"):
            parts = path.split("/")
            if len(parts) == 4 and parts[3]:
                col_id = parts[3]
                if col_id in state.COLLECTIONS:
                    del state.COLLECTIONS[col_id]
                state.send_json(self, 200, b"{}")
                return

        if path.startswith("/playlists/"):
            parts = path.split("/")
            if len(parts) == 4 and parts[2] and parts[3] == "items":
                state.PLAYLIST_ITEMS[parts[2]] = []
                state.send_json(self, 200, b"{}")
                return
            if len(parts) == 3 and parts[2]:
                state.DELETED_PLAYLISTS.append(parts[2])
                state.send_json(self, 200, b"{}")
                return

        state.send_json(self, 404, {"error": f"Unknown DELETE endpoint: {path}"})

    def do_GET(self):
        mock_server_get.handle_get(self)


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 32400
    httpd = http.server.ThreadingHTTPServer(("127.0.0.1", port), MockPlexHandler)
    httpd.daemon_threads = True

    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(certfile="/app/tests/mock_cert.pem", keyfile="/app/tests/mock_key.pem")
    httpd.socket = context.wrap_socket(httpd.socket, server_side=True)

    print(f"Starting Mock HTTPS Server on 127.0.0.1:{port}")
    httpd.serve_forever()
