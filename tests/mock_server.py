REFRESH_MODE_ENABLED = False
import copy
import http.server
import queue
import ssl
import json
import sys
import threading
from urllib.parse import urlparse, parse_qs


COLLECTIONS = {
    "300": {"title": "Mock Collection", "items": ["102"], "smart": False, "content": ""},
    "301": {"title": "Smart Mock Collection", "items": [], "smart": True, "content": "server://1234/com.plexapp.plugins.library/library/sections/1/all?genre=action&year=2024&or=1"},
    "400": {"title": "Refresh Test Collection", "items": ["999"], "smart": False, "content": ""}
}
NEXT_COLLECTION_ID = 301
UNMATCHED_ITEMS = set()
UNMATCHED_POLL_COUNTS = {}
MATCHED_OVERRIDES = {}
MATCH_POLL_COUNTS = {}
WATCHED_OVERRIDES = {}
ONDECK_OVERRIDE = None
SSE_LOCK = threading.Lock()
SSE_CLIENTS = []

EXTERNAL_ONDECK_MOVIE = {
    "type": "movie",
    "title": "External Player Movie",
    "ratingKey": "777",
    "duration": 7200000,
    "viewOffset": 3600000,
    "Media": [{"Part": [{"key": "/library/parts/777/file.mkv", "file": "/app/tests/dummy1.mkv"}]}]
}


def broadcast_sse_raw(raw_bytes):
    delivered = 0
    with SSE_LOCK:
        clients = list(SSE_CLIENTS)
    for client_q in clients:
        try:
            client_q.put_nowait(raw_bytes)
            delivered += 1
        except queue.Full:
            pass
    return delivered


def broadcast_sse(event_name, data_obj):
    data_str = data_obj if isinstance(data_obj, str) else json.dumps(data_obj)
    frame = (
        f"event: {event_name}\ndata: {data_str}\n\n".encode("utf-8")
        if event_name
        else f"data: {data_str}\n\n".encode("utf-8")
    )
    return broadcast_sse_raw(frame)


def apply_watched_override(item, rk):
    if rk not in WATCHED_OVERRIDES:
        return
    if WATCHED_OVERRIDES[rk]:
        item["viewCount"] = 1
        item["viewOffset"] = 0
    else:
        item.pop("viewCount", None)
        item["viewOffset"] = 0

COLLECTION_FETCH_COUNT = 0
PLAYLIST_ITEMS = {
    "p1": [
        { "ratingKey": "t1", "title": "Playlist Track 1", "parentTitle": "Album 1", "grandparentTitle": "Artist 1", "type": "track", "duration": 150000, "Media": [{"Part": [{"file": "/media/pt1.mp3"}]}] },
        { "ratingKey": "t2", "title": "Playlist Track 2", "parentTitle": "Album 2", "grandparentTitle": "Artist 2", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/media/pt2.mp3"}]}] }
    ],
    "p5": [
        { "ratingKey": "pt1", "title": "Party Track 1", "parentTitle": "Album P", "grandparentTitle": "Artist P", "type": "track", "duration": 120000, "Media": [{"Part": [{"file": "/media/p1.mp3"}]}] }
    ],
    "p_untagged": [
        {
            "ratingKey": "ut1",
            "title": "",
            "type": "track",
            "duration": 3600000,
            "Media": [{"Part": [{"key": "/library/parts/ut1/file.mp3", "file": "/export/Storage/Music/Electro/TranceNova mixes/TranceNova Mix 01.mp3"}]}]
        },
        {
            "ratingKey": "ut2",
            "title": "   ",
            "type": "track",
            "duration": 2400000,
            "Media": [{"Part": [{"key": "/library/parts/ut2/file.flac", "file": "/export/Storage/Music/Electro/TranceNova mixes/TranceNova.Vol.2.flac"}]}]
        },
        {
            "ratingKey": "ut3",
            "title": "Tagged Playlist Track",
            "parentTitle": "Tagged Album",
            "grandparentTitle": "Tagged Artist",
            "type": "track",
            "duration": 180000,
            "Media": [{"Part": [{"key": "/library/parts/ut3/file.mp3", "file": "/export/Storage/Music/Electro/TranceNova mixes/03 - ignored.mp3"}]}]
        }
    ]
}

GLOBAL_FETCH_COUNT = 0
class MockPlexHandler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, format, *args):
        with open("/app/tests/mock_server_requests.log", "a") as logf:
            logf.write(format % args + "\n")

    def do_PUT(self):
        global NEXT_COLLECTION_ID
        with open("/app/tests/mock_server_requests.log", "a") as logf:
            logf.write("PUT " + self.path + "\n")
            
        parsed_path = urlparse(self.path)
        path = parsed_path.path
        query = parse_qs(parsed_path.query)

        if path.startswith("/library/metadata/") and path.endswith("/unmatch"):
            parts = path.split("/")
            rk = parts[3] if len(parts) > 3 else ""
            if rk == "998":
                error_bytes = json.dumps({"error": "Simulated unmatch failure"}).encode("utf-8")
                self.send_response(500)
                self.send_header('Content-type', 'application/json')
                self.send_header('Access-Control-Allow-Origin', '*')
                self.send_header('Connection', 'close')
                self.send_header('Content-Length', str(len(error_bytes)))
                self.end_headers()
                self.wfile.write(error_bytes)
                return

            if rk:
                UNMATCHED_ITEMS.add(rk)
                UNMATCHED_POLL_COUNTS[rk] = 0
                MATCHED_OVERRIDES.pop(rk, None)
                MATCH_POLL_COUNTS.pop(rk, None)
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            json_bytes = b"{}"
            self.send_header('Content-Length', str(len(json_bytes)))
            self.end_headers()
            self.wfile.write(json_bytes)
            return

        if path.startswith("/library/metadata/") and path.endswith("/match"):
            parts = path.split("/")
            rk = parts[3] if len(parts) > 3 else ""
            guid = query.get("guid", [""])[0]
            name = query.get("name", [""])[0]
            year = query.get("year", [""])[0]
            if rk == "998":
                error_bytes = json.dumps({"error": "Simulated match failure"}).encode("utf-8")
                self.send_response(500)
                self.send_header('Content-type', 'application/json')
                self.send_header('Access-Control-Allow-Origin', '*')
                self.send_header('Connection', 'close')
                self.send_header('Content-Length', str(len(error_bytes)))
                self.end_headers()
                self.wfile.write(error_bytes)
                return

            if rk:
                UNMATCHED_ITEMS.discard(rk)
                UNMATCHED_POLL_COUNTS.pop(rk, None)
                MATCH_POLL_COUNTS[rk] = 0
                resolved_name = name or ("Matched Movie " + rk)
                MATCHED_OVERRIDES[rk] = {
                    "guid": guid or ("plex://movie/matched-" + rk),
                    "title": resolved_name,
                    "year": int(year) if (year.isascii() and year.isdigit()) else 2026,
                    "summary": "Matched description for " + resolved_name,
                    "thumb": "/library/metadata/" + rk + "/thumb/matched-poster-1"
                }
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            json_bytes = b"{}"
            self.send_header('Content-Length', str(len(json_bytes)))
            self.end_headers()
            self.wfile.write(json_bytes)
            return

        if path.startswith("/playlists/") and path.endswith("/items"):
            pid = path.split("/")[2]
            uri = query.get('uri', [''])[0]
            if uri:
                keys_str = uri.split("/")[-1]
                keys = keys_str.split(",")
                if pid not in PLAYLIST_ITEMS:
                    PLAYLIST_ITEMS[pid] = []
                for k in keys:
                    # just append a mock track based on the key
                    PLAYLIST_ITEMS[pid].append({
                        "ratingKey": k, "title": "Appended " + k, "parentTitle": "Appended Album", "grandparentTitle": "Appended Artist", "type": "track", "duration": 100000, "Media": [{"Part": [{"file": "/media/appended.mp3"}]}]
                    })
                    
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            json_bytes = b"{}"
            self.send_header('Content-Length', str(len(json_bytes)))
            self.end_headers()
            self.wfile.write(json_bytes)
            return

        if "/library/collections/" in path and not path.endswith("/children"):
            cid = path.split("/")[-1]
            uri = query.get('uri', [''])[0]
            if cid in COLLECTIONS and uri:
                COLLECTIONS[cid]["content"] = uri
            
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            json_bytes = b"{}"
            self.send_header('Content-Length', str(len(json_bytes)))
            self.end_headers()
            self.wfile.write(json_bytes)
            return
            
        if path.startswith("/library/sections/") and path.endswith("/all"):
            col_add = query.get('collection', [''])[0]
            col_tag = query.get('collection[0].tag.tag', [''])[0]
            ids_str = query.get('id', [''])[0]
            ids = ids_str.split(',') if ids_str else []

            if col_tag:
                found_id = None
                for cid, c in COLLECTIONS.items():
                    if c["title"] == col_tag:
                        found_id = cid
                        break
                if not found_id:
                    found_id = str(NEXT_COLLECTION_ID)
                    COLLECTIONS[found_id] = {"title": col_tag, "items": []}
                    NEXT_COLLECTION_ID += 1
                
                for item in ids:
                    if item not in COLLECTIONS[found_id]["items"]:
                        COLLECTIONS[found_id]["items"].append(item)
            elif col_add:
                found_id = col_add
                if found_id in COLLECTIONS:
                    for item in ids:
                        if item not in COLLECTIONS[found_id]["items"]:
                            COLLECTIONS[found_id]["items"].append(item)

        self.send_response(200)
        self.send_header('Content-type', 'application/json')
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Connection', 'close')
        json_bytes = b"{}"
        self.send_header('Content-Length', str(len(json_bytes)))
        self.end_headers()
        self.wfile.write(json_bytes)

    def do_POST(self):
        global NEXT_COLLECTION_ID, ONDECK_OVERRIDE
        with open("/app/tests/mock_server_requests.log", "a") as logf:
            logf.write("POST " + self.path + "\n")
            
        parsed_path = urlparse(self.path)
        path = parsed_path.path
        query = parse_qs(parsed_path.query)

        if path == "/tests/reset_unmatched":
            UNMATCHED_ITEMS.clear()
            UNMATCHED_POLL_COUNTS.clear()
            MATCHED_OVERRIDES.clear()
            MATCH_POLL_COUNTS.clear()
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            json_bytes = b"{}"
            self.send_header('Content-Length', str(len(json_bytes)))
            self.end_headers()
            self.wfile.write(json_bytes)
            return

        if path == "/tests/reset_watched":
            WATCHED_OVERRIDES.clear()
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            json_bytes = b"{}"
            self.send_header('Content-Length', str(len(json_bytes)))
            self.end_headers()
            self.wfile.write(json_bytes)
            return

        if path == "/tests/set_ondeck":
            content_len = int(self.headers.get('Content-Length', '0') or 0) if getattr(self, 'headers', None) else 0
            raw_body = self.rfile.read(content_len) if content_len > 0 else b""
            mode = query.get("mode", [""])[0]
            new_override = []
            if raw_body:
                try:
                    parsed_body = json.loads(raw_body.decode("utf-8"))
                    if isinstance(parsed_body, dict) and isinstance(parsed_body.get("items"), list):
                        new_override = parsed_body["items"]
                    else:
                        new_override = []
                except Exception:
                    new_override = []
            elif mode == "empty":
                new_override = []
            elif mode == "external_movie":
                new_override = [copy.deepcopy(EXTERNAL_ONDECK_MOVIE)]
            ONDECK_OVERRIDE = new_override
            resp_bytes = json.dumps({"overrideCount": len(new_override)}).encode("utf-8")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            self.send_header('Content-Length', str(len(resp_bytes)))
            self.end_headers()
            self.wfile.write(resp_bytes)
            return

        if path == "/tests/reset_ondeck":
            ONDECK_OVERRIDE = None
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            json_bytes = b"{}"
            self.send_header('Content-Length', str(len(json_bytes)))
            self.end_headers()
            self.wfile.write(json_bytes)
            return

        if path == "/tests/push_sse_event":
            content_len = int(self.headers.get('Content-Length', '0') or 0) if getattr(self, 'headers', None) else 0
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
                            "viewOffset": int(query.get("viewOffset", ["3600000"])[0])
                        }]
                    }
                elif event_name == "timeline":
                    payload = {
                        "TimelineEntry": [{
                            "identifier": "com.plexapp.plugins.library",
                            "sectionID": query.get("sectionID", ["1"])[0],
                            "itemID": query.get("itemID", ["777"])[0],
                            "state": int(query.get("state", ["5"])[0])
                        }]
                    }
                else:
                    payload = {"message": query.get("message", ["noop"])[0]}
            delivered = broadcast_sse(event_name, payload)
            resp_bytes = json.dumps({"delivered": delivered}).encode("utf-8")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            self.send_header('Content-Length', str(len(resp_bytes)))
            self.end_headers()
            self.wfile.write(resp_bytes)
            return

        if path == "/tests/close_sse_clients":
            closed = broadcast_sse_raw(None)
            resp_bytes = json.dumps({"closed": closed}).encode("utf-8")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            self.send_header('Content-Length', str(len(resp_bytes)))
            self.end_headers()
            self.wfile.write(resp_bytes)
            return

        if path == "/tests/push_sse_scenario":
            scenario = query.get("name", [""])[0]
            delivered = 0
            if scenario == "multiline_container":
                delivered = broadcast_sse_raw(
                    b'data: {"NotificationContainer":{"type":"playing",\r\n'
                    b'data: "PlaySessionStateNotification":[{"ratingKey":777,"state":"paused"}]}}\r\n\r\n'
                )
            elif scenario == "playing_tick":
                delivered = broadcast_sse("playing", {
                    "PlaySessionStateNotification": [{"ratingKey": "555", "state": "playing"}]
                })
            elif scenario == "timeline_other_id":
                delivered = broadcast_sse("timeline", {
                    "TimelineEntry": [{"identifier": "com.plexapp.plugins.other", "state": 5}]
                })
            elif scenario == "timeline_intermediate":
                delivered = broadcast_sse("timeline", {
                    "TimelineEntry": [{"identifier": "com.plexapp.plugins.library", "state": 0}]
                })
            elif scenario == "timeline_state9":
                delivered = broadcast_sse("timeline", {
                    "TimelineEntry": [{"identifier": "com.plexapp.plugins.library", "state": 9}]
                })
            elif scenario == "timeline_missing_state":
                delivered = broadcast_sse("timeline", {
                    "TimelineEntry": [{"identifier": "com.plexapp.plugins.library"}]
                })
            elif scenario == "timeline_then_playing":
                delivered = broadcast_sse_raw(
                    b'event: timeline\n'
                    b'data: {"TimelineEntry":[{"identifier":"com.plexapp.plugins.library","state":9}]}\n\n'
                    b'event: playing\n'
                    b'data: {"PlaySessionStateNotification":[{"ratingKey":"888","state":"paused"}]}\n\n'
                )
            elif scenario == "oversized_data_lines":
                # Emit >1 MiB across newline-delimited data: lines without a blank-line terminator
                chunk = b"data: " + (b"x" * 65536) + b"\n"
                for _ in range(18):
                    delivered = broadcast_sse_raw(chunk)
                broadcast_sse_raw(b"\n")
            resp_bytes = json.dumps({"delivered": delivered, "scenario": scenario}).encode("utf-8")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            self.send_header('Content-Length', str(len(resp_bytes)))
            self.end_headers()
            self.wfile.write(resp_bytes)
            return

        if path.startswith("/library/collections"):
            col_title = query.get('title', [''])[0]
            if col_title:
                found_id = str(NEXT_COLLECTION_ID)
                COLLECTIONS[found_id] = {"title": col_title, "items": []}
                NEXT_COLLECTION_ID += 1

        self.send_response(200)
        self.send_header('Content-type', 'application/json')
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Connection', 'close')
        json_bytes = b"{}"
        self.send_header('Content-Length', str(len(json_bytes)))
        self.end_headers()
        self.wfile.write(json_bytes)

    def do_DELETE(self):
        with open("/app/tests/mock_server_requests.log", "a") as logf:
            logf.write("DELETE " + self.path + "\n")
            
        parsed_path = urlparse(self.path)
        path = parsed_path.path

        if path.startswith("/library/collections/"):
            col_id = path.split("/")[3]
            if col_id in COLLECTIONS:
                del COLLECTIONS[col_id]
        elif path.startswith("/playlists/"):
            parts = path.split("/")
            if len(parts) == 3: # /playlists/{id}
                pid = parts[2]
                global DELETED_PLAYLISTS
                if 'DELETED_PLAYLISTS' not in globals():
                    DELETED_PLAYLISTS = []
                DELETED_PLAYLISTS.append(pid)

        self.send_response(200)
        self.send_header('Content-type', 'application/json')
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Connection', 'close')
        json_bytes = b"{}"
        self.send_header('Content-Length', str(len(json_bytes)))
        self.end_headers()
        self.wfile.write(json_bytes)



    def do_GET(self):
        global REFRESH_MODE_ENABLED
        parsed_early = urlparse(self.path)
        early_path = parsed_early.path
        early_query = parse_qs(parsed_early.query)

        if early_path == "/:/eventsource/notifications":
            header_tok = self.headers.get("X-Plex-Token", "") if getattr(self, "headers", None) else ""
            query_tok = early_query.get("X-Plex-Token", [""])[0]
            if not (header_tok or query_tok):
                err_bytes = json.dumps({"error": "Missing X-Plex-Token"}).encode("utf-8")
                self.send_response(401)
                self.send_header('Content-type', 'application/json')
                self.send_header('Connection', 'close')
                self.send_header('Content-Length', str(len(err_bytes)))
                self.end_headers()
                self.wfile.write(err_bytes)
                return

            client_q = queue.Queue(maxsize=64)
            with SSE_LOCK:
                SSE_CLIENTS.append(client_q)
            try:
                self.send_response(200)
                self.send_header('Content-type', 'text/event-stream')
                self.send_header('Cache-Control', 'no-cache')
                self.send_header('Access-Control-Allow-Origin', '*')
                self.send_header('Connection', 'keep-alive')
                self.end_headers()
                self.wfile.write(b": connected\n\n")
                self.wfile.flush()
                while True:
                    try:
                        frame = client_q.get(timeout=0.5)
                    except queue.Empty:
                        continue
                    if frame is None:
                        break
                    self.wfile.write(frame)
                    self.wfile.flush()
            except (BrokenPipeError, ConnectionResetError, OSError):
                pass
            finally:
                self.close_connection = True
                with SSE_LOCK:
                    if client_q in SSE_CLIENTS:
                        SSE_CLIENTS.remove(client_q)
            return

        if early_path == "/tests/sse_status":
            with SSE_LOCK:
                count = len(SSE_CLIENTS)
            state_bytes = json.dumps({"connectedClients": count}).encode("utf-8")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            self.send_header('Content-Length', str(len(state_bytes)))
            self.end_headers()
            self.wfile.write(state_bytes)
            return

        if early_path == "/tests/ondeck_state":
            ondeck_snapshot = ONDECK_OVERRIDE
            state_bytes = json.dumps({
                "hasOverride": ondeck_snapshot is not None,
                "overrideCount": len(ondeck_snapshot) if ondeck_snapshot is not None else -1
            }).encode("utf-8")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            self.send_header('Content-Length', str(len(state_bytes)))
            self.end_headers()
            self.wfile.write(state_bytes)
            return

        if self.path.startswith("/tests/set_refresh_mode"):
            REFRESH_MODE_ENABLED = "enabled=1" in self.path
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.end_headers()
            self.wfile.write(b"{}")
            return

        global GLOBAL_FETCH_COUNT
        GLOBAL_FETCH_COUNT += 1
        vstr = f" (v{GLOBAL_FETCH_COUNT})"
        
        with open("/app/tests/mock_server_requests.log", "a") as logf:
            logf.write("GET " + self.path + "\n")

        parsed_path = urlparse(self.path)
        path = parsed_path.path
        
        if path.startswith("/library/parts/") or path.endswith(".mkv") or path.endswith(".mp3"):
            try:
                import os
                file_size = os.path.getsize('/app/tests/dummy1.mkv')
                self.send_response(200)
                self.send_header('Content-type', 'video/x-matroska')
                self.send_header('Access-Control-Allow-Origin', '*')
                self.send_header('Connection', 'close')
                self.send_header('Content-Length', str(file_size))
                self.end_headers()
                with open('/app/tests/dummy1.mkv', 'rb') as f_media:
                    self.wfile.write(f_media.read())
            except Exception as e:
                print("Error serving media:", e)
            return

        query = parse_qs(parsed_path.query)
        if path == "/library/collections/302/children":
            col_item = {
                "type": "movie",
                "title": "Collection Movie 102",
                "ratingKey": "102",
                "duration": 60000,
                "viewOffset": 0,
                "Media": [{"Part": [{"file": "/app/tests/dummy1.mkv"}]}]
            }
            if "102" in UNMATCHED_ITEMS:
                col_item["guid"] = "tv.plex.agents.none://102"
                col_item["title"] = "Unmatched File 102"
                if UNMATCHED_POLL_COUNTS.get("102", 0) >= 2:
                    col_item["thumb"] = "/library/metadata/102/thumb/1798262632"
            elif "102" in MATCHED_OVERRIDES:
                ov = MATCHED_OVERRIDES["102"]
                col_item["type"] = "movie"
                col_item["guid"] = ov["guid"]
                col_item["title"] = ov["title"]
                col_item["year"] = ov["year"]
                if MATCH_POLL_COUNTS.get("102", 0) >= 2:
                    col_item["summary"] = ov["summary"]
                    col_item["thumb"] = ov["thumb"]
                else:
                    col_item["thumb"] = "/library/metadata/102/thumb/1798265522"
            apply_watched_override(col_item, "102")
            col_bytes = json.dumps({"MediaContainer": {"size": 1, "Metadata": [col_item]}}).encode("utf-8")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            self.send_header('Content-Length', str(len(col_bytes)))
            self.end_headers()
            self.wfile.write(col_bytes)
            return

        if path.startswith("/library/metadata/") and path.endswith("/matches"):
            title_q = query.get("title", [""])[0].strip().lower()
            year_q = query.get("year", [""])[0].strip()
            candidates = [
                {
                    "type": "movie",
                    "guid": "plex://movie/matched-vengeance",
                    "name": "Vengeance",
                    "year": 2026,
                    "thumb": "/library/metadata/102/thumb/candidate-1",
                    "summary": "A military hero seeks vengeance."
                },
                {
                    "type": "movie",
                    "guid": "plex://movie/matched-revenge",
                    "name": "Revenge",
                    "year": 2024,
                    "thumb": "/library/metadata/102/thumb/candidate-2",
                    "summary": "A thrilling tale of revenge."
                }
            ]
            filtered = []
            for c in candidates:
                if title_q and title_q not in c["name"].lower():
                    continue
                if year_q and str(c["year"]) != year_q:
                    continue
                filtered.append(c)
            match_bytes = json.dumps({"MediaContainer": {"size": len(filtered), "SearchResult": filtered}}).encode("utf-8")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            self.send_header('Content-Length', str(len(match_bytes)))
            self.end_headers()
            self.wfile.write(match_bytes)
            return

        if path == "/tests/unmatch_state":
            state_bytes = json.dumps({
                "unmatchedCount": len(UNMATCHED_ITEMS),
                "matchedOverrideCount": len(MATCHED_OVERRIDES)
            }).encode("utf-8")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            self.send_header('Content-Length', str(len(state_bytes)))
            self.end_headers()
            self.wfile.write(state_bytes)
            return

        if path == "/tests/watched_state":
            state_bytes = json.dumps({
                "watchedOverrideCount": len(WATCHED_OVERRIDES),
                "overrides": WATCHED_OVERRIDES
            }).encode("utf-8")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            self.send_header('Content-Length', str(len(state_bytes)))
            self.end_headers()
            self.wfile.write(state_bytes)
            return

        if path in ("/:/scrobble", "/:/unscrobble"):
            identifier = query.get("identifier", [""])[0]
            if identifier != "com.plexapp.plugins.library":
                error_bytes = json.dumps({"error": "Invalid or missing identifier"}).encode("utf-8")
                self.send_response(400)
                self.send_header('Content-type', 'application/json')
                self.send_header('Access-Control-Allow-Origin', '*')
                self.send_header('Connection', 'close')
                self.send_header('Content-Length', str(len(error_bytes)))
                self.end_headers()
                self.wfile.write(error_bytes)
                return
            rk = query.get("key", [""])[0]
            if rk == "998":
                error_bytes = json.dumps({"error": "Simulated watched toggle failure"}).encode("utf-8")
                self.send_response(500)
                self.send_header('Content-type', 'application/json')
                self.send_header('Access-Control-Allow-Origin', '*')
                self.send_header('Connection', 'close')
                self.send_header('Content-Length', str(len(error_bytes)))
                self.end_headers()
                self.wfile.write(error_bytes)
                return
            if rk:
                WATCHED_OVERRIDES[rk] = (path == "/:/scrobble")
            self.send_response(200)
            self.send_header('Content-type', 'application/json')
            self.send_header('Access-Control-Allow-Origin', '*')
            self.send_header('Connection', 'close')
            json_bytes = b"{}"
            self.send_header('Content-Length', str(len(json_bytes)))
            self.end_headers()
            self.wfile.write(json_bytes)
            return

        filter_types = ["/genre", "/year", "/decade", "/contentRating", "/collection", "/director", "/actor", "/writer", "/producer", "/country", "/studio", "/resolution", "/videoCodec", "/audioCodec", "/subtitleCodec", "/audioLayout", "/audioLanguage", "/subtitleLanguage", "/editionTitle", "/label"]
        matched_filter = next((f for f in filter_types if f in path and not path.endswith("/collections")), None)
        
        if matched_filter:
            ftype = matched_filter.strip('/')
            if ftype == "genre":
                response_data = {"MediaContainer": {"size": 2, "Directory": [{"fastKey": "action", "title": "Action"}, {"fastKey": "comedy", "title": "Comedy"}]}}
            elif ftype == "year":
                response_data = {"MediaContainer": {"size": 1, "Directory": [{"fastKey": "2024", "title": "2024"}]}}
            else:
                response_data = {"MediaContainer": {"size": 2, "Directory": [{"fastKey": "val1", "title": ftype.capitalize() + " 1"}, {"fastKey": "val2", "title": ftype.capitalize() + " 2"}]}}
        elif path == "/library/sections":
            response_data = {
                "MediaContainer": {
                    "size": 3,
                    "Directory": [
                        {"type": "movie", "title": "Mock Movies", "key": "1", "uuid": "uuid-movies"},
                        {"type": "show", "title": "Mock Shows", "key": "2", "uuid": "uuid-shows"},
                        {"type": "artist", "title": "Mock Music", "key": "3", "uuid": "uuid-music"}
                    ]
                }
            }
        elif path.startswith("/playlists") and "playlistType=audio" in self.path and "sort=lastViewedAt:desc" in self.path:
            response_data = {
                "MediaContainer": {
                    "size": 1,
                    "Metadata": [
                        {"type": "playlist", "title": "Mock Playlist", "ratingKey": "p1", "leafCount": 15, "duration": 5400000}
                    ]
                }
            }
        elif path == "/library/recentlyAdded" or path.endswith("/recentlyAdded") or "sort=addedAt:desc" in self.path or "sort=addedAt%3Adesc" in self.path or "sort=lastViewedAt:desc" in self.path or "sort=lastViewedAt%3Adesc" in self.path:
            if "type=8" in self.path:
                response_data = {
                    "MediaContainer": {
                        "size": 1,
                        "Metadata": [
                            {"type": "artist", "title": "Mock Artist", "ratingKey": "ar1", "duration": 50000, "viewOffset": 0}
                        ]
                    }
                }
            elif "type=9" in self.path:
                response_data = {
                    "MediaContainer": {
                        "size": 1,
                        "Metadata": [
                            {"type": "album", "title": "Mock Album", "ratingKey": "al1", "duration": 50000, "viewOffset": 0, "parentTitle": "Mock Artist"}
                        ]
                    }
                }
            elif any(query.get(f, [''])[0] == '1' for f in ['unwatched', 'inProgress', 'hdr', 'dovi', 'atmos', 'unmatched', 'duplicate']):
                response_data = {
                    "MediaContainer": {
                        "size": 1,
                        "Metadata": [
                            {"type": "movie", "title": "Mock Boolean Filtered", "ratingKey": "910", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/910/file.mkv"}]}]}
                        ]
                    }
                }
            elif query.get('genre', [''])[0] == 'action':
                response_data = {
                    "MediaContainer": {
                        "size": 1,
                        "Metadata": [
                            {"type": "movie", "title": "Mock Movie Action", "ratingKey": "901", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/901/file.mkv"}]}]}
                        ]
                    }
                }
            elif query.get('title', [''])[0] == 'Matrix' or query.get('year>>', [''])[0] == '2000':
                response_data = {
                    "MediaContainer": {
                        "size": 1,
                        "Metadata": [
                            {"type": "movie", "title": "Advanced Mock Result", "ratingKey": "905", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/905/file.mkv"}]}]}
                        ]
                    }
                }
            elif query.get('or', [''])[0] == '1':
                response_data = {
                    "MediaContainer": {
                        "size": 2,
                        "Metadata": [
                            {"type": "movie", "title": "OR Match 1", "ratingKey": "908", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/908/file.mkv"}]}]},
                            {"type": "movie", "title": "OR Match 2", "ratingKey": "909", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/909/file.mkv"}]}]}
                        ]
                    }
                }
            elif any(v[0] in ['val1', 'val2', '2024', 'action'] for k, v in query.items()):
                response_data = {
                    "MediaContainer": {
                        "size": 1,
                        "Metadata": [
                            {"type": "movie", "title": "Mock Movie Dynamic Filtered", "ratingKey": "902", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/902/file.mkv"}]}]}
                        ]
                    }
                }
            elif "/sections/4/" in self.path:
                response_data = {
                    "MediaContainer": {
                        "size": 4,
                        "Metadata": [
                            {"type": "show", "title": "Mock Show 1", "ratingKey": "200", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 3, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                            {"type": "show", "title": "Mock Show 2", "ratingKey": "201", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 25, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                            {"type": "show", "title": "Mock Show 3", "ratingKey": "202", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 25, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                            {"type": "show", "title": "Mock Show 4", "ratingKey": "203", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 25, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]}
                        ]
                    }
                }
            else:
                response_data = {
                    "MediaContainer": {
                        "size": 4,
                        "Metadata": [
                            {"type": "movie", "title": "Mock Movie Unwatched", "ratingKey": "100", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/100/file.mkv"}]}]},
                            {"type": "show", "title": "Mock Show Partially Watched", "ratingKey": "200", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 3, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                            {"type": "show", "title": "Mock Show Watched", "ratingKey": "202", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 25, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                            {"type": "movie", "title": "Mock Movie Watched", "ratingKey": "103", "duration": 50000, "viewOffset": 0, "viewCount": 1, "Media": [{"Part": [{"key": "/library/parts/103/file.mkv"}]}]}
                        ]
                    }
                }
        elif "/folder" in path:
            # Check for parent query
            import urllib.parse
            qs = urllib.parse.parse_qs(parsed_path.query)
            parent = qs.get("parent", [None])[0]
            
            if parent == "500":
                response_data = {
                    "MediaContainer": {
                        "size": 2,
                        "Metadata": [
                            { "ratingKey": "501", "title": "Album X", "type": "folder" },
                            { "ratingKey": "601", "title": "Track 2", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/media/track2.mp3"}]}] }
                        ]
                    }
                }
            elif parent == "501":
                response_data = {
                    "MediaContainer": {
                        "size": 2,
                        "Metadata": [
                            { "ratingKey": "602", "title": "Track 3", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/media/track3.mp3"}]}] },
                            { "ratingKey": "603", "title": "Track 4", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/media/Album X/track4.mp3"}]}] }
                        ]
                    }
                }
            else:
                response_data = {
                    "MediaContainer": {
                        "size": 2,
                        "Metadata": [
                            { "ratingKey": "500", "title": "media", "type": "folder" },
                            { "ratingKey": "600", "title": "Track 1", "parentTitle": "Mock Album", "grandparentTitle": "Mock Artist", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/media/track1.mp3"}]}] },
                            { "ratingKey": "604", "title": "", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/export/Storage/Music/punk/Fallback Artist/2010 - Fallback Album!/01 - Track Fallback.mp3"}]}] }
                        ]
                    }
                }
        elif path == "/library/onDeck" or path.endswith("/onDeck"):
            ondeck_snapshot = ONDECK_OVERRIDE
            if ondeck_snapshot is not None:
                items = [copy.deepcopy(it) for it in ondeck_snapshot]
            else:
                items = [
                    {"type": "movie", "title": "Mock Movie Deck", "ratingKey": "101", "duration": 60000, "viewOffset": 30000, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                    {"type": "show", "title": "Mock Show Deck", "ratingKey": "201", "duration": 60000, "viewOffset": 30000, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]}
                ]
            response_data = {
                "MediaContainer": {
                    "size": len(items),
                    "Metadata": items
                }
            }
        elif path == "/playlists" or path.startswith("/playlists?"):
            if "sort=updatedAt:desc" in self.path or "sort=updatedAt%3Adesc" in self.path:
                response_data = {
                    "MediaContainer": {
                        "size": 1,
                        "Metadata": [
                            { "ratingKey": "p1", "title": "Burito", "playlistType": "audio", "leafCount": 15, "smart": False }
                        ]
                    }
                }
            elif self.command == "POST":
                # Mock creating a playlist
                response_data = {
                    "MediaContainer": {
                        "size": 1,
                        "Metadata": [
                            { "ratingKey": "p99", "title": "Mock Created Playlist", "playlistType": "audio", "leafCount": 1 }
                        ]
                    }
                }
            else:
                base_playlists = [
                    { "ratingKey": "p1", "title": "Chill Vibes", "playlistType": "audio", "leafCount": 15, "smart": False },
                    { "ratingKey": "p2", "title": "Workout Mix", "playlistType": "audio", "leafCount": 42, "smart": True },
                    { "ratingKey": "p3", "title": "Video Playlist", "playlistType": "video", "leafCount": 5, "smart": False },
                    { "ratingKey": "p4", "title": "Ambient Sounds", "playlistType": "audio", "leafCount": 10, "smart": False },
                    { "ratingKey": "p5", "title": "Party Time", "playlistType": "audio", "leafCount": 50, "smart": False },
                    { "ratingKey": "p6", "title": "Classical Focus", "playlistType": "audio", "leafCount": 20, "smart": False }
                ]
                global DELETED_PLAYLISTS
                if 'DELETED_PLAYLISTS' in globals():
                    base_playlists = [p for p in base_playlists if p["ratingKey"] not in DELETED_PLAYLISTS]
                
                response_data = {
                    "MediaContainer": {
                        "size": len(base_playlists),
                        "Metadata": base_playlists
                    }
                }
        elif path.startswith("/playlists/") and path.endswith("/items") and self.command in ["PUT", "DELETE"]:
            response_data = {"MediaContainer": {"size": 1, "Metadata": [{"ratingKey": "p1"}]}}
        elif path.startswith("/playlists/") and path.endswith("/items"):
            pid = path.split("/")[2]
            items = PLAYLIST_ITEMS.get(pid, PLAYLIST_ITEMS.get("p1", []))
            with open("/app/tests/mock_server_requests.log", "a") as logf:
                logf.write("Returning items for pid " + pid + ": " + json.dumps(items) + "\n")
            response_data = {
                "MediaContainer": {
                    "size": len(items),
                    "Metadata": items
                }
            }
        elif path.endswith("/collections"):
            response_data = {
                "MediaContainer": {
                    "size": len(COLLECTIONS),
                    "Metadata": [{"ratingKey": k, "title": v["title"], "type": "collection", "smart": v.get("smart", False), "content": v.get("content", "")} for k, v in COLLECTIONS.items()]
                }
            }
        elif "/library/collections/" in path and path.endswith("/children"):
            global COLLECTION_FETCH_COUNT
            COLLECTION_FETCH_COUNT += 1
            cid = path.split("/")[3]
            if cid in COLLECTIONS:
                items = []
                for item_id in COLLECTIONS[cid]["items"]:
                    items.append({"type": "movie", "title": "Collection Movie " + item_id + " (v" + str(COLLECTION_FETCH_COUNT) + ")", "ratingKey": item_id, "duration": 60000, "viewOffset": 0, "Media": [{"Part": [{"file": "/app/tests/dummy1.mkv"}]}]})
                response_data = {
                    "MediaContainer": {
                        "size": len(items),
                        "Metadata": items
                    }
                }
            else:
                response_data = {"MediaContainer": {"size": 0, "Metadata": []}}

        elif path.startswith("/library/metadata/") and path.endswith("/tree"):
            rk = path.split("/")[3]
            nodes = []
            if rk == "603":
                nodes = [
                    { "ratingKey": "500", "title": "Artist A", "type": "folder" },
                    { "ratingKey": "501", "title": "Album X", "type": "folder" },
                    { "ratingKey": "603", "title": "Track 4", "type": "track" }
                ]
            elif rk == "600":
                nodes = [
                    { "ratingKey": "500", "title": "Artist A", "type": "folder" },
                    { "ratingKey": "600", "title": "Track 1", "type": "track" }
                ]
            else:
                nodes = [
                    { "ratingKey": "500", "title": "Artist A", "type": "folder" },
                    { "ratingKey": rk, "title": "Track", "type": "track" }
                ]
            
            response_data = {
                "MediaContainer": {
                    "size": len(nodes),
                    "Metadata": nodes
                }
            }
        elif path == "/library/metadata/al_untagged/children":
            response_data = {
                "MediaContainer": {
                    "size": 2,
                    "Metadata": [
                        {
                            "ratingKey": "at1",
                            "title": "",
                            "type": "track",
                            "duration": 240000,
                            "Media": [{"Part": [{"key": "/library/parts/at1/file.mp3", "file": "/export/Storage/Music/Electro/TranceNova mixes/TranceNova Album Cut.mp3"}]}]
                        },
                        {
                            "ratingKey": "at2",
                            "title": "Named Album Track",
                            "type": "track",
                            "duration": 180000,
                            "Media": [{"Part": [{"key": "/library/parts/at2/file.mp3", "file": "/export/Storage/Music/Electro/TranceNova mixes/02 - ignored.mp3"}]}]
                        }
                    ]
                }
            }
        elif "/library/metadata/" in path:
            ratingKey = path.split("/")[-1]
            if ratingKey == "603":
                response_data = {
                    "MediaContainer": {
                        "Metadata": [{
                            "ratingKey": "603",
                            "title": "Track 4",
                            "duration": 180000,
                            "type": "track",
                            "Media": [{"Part": [{"key": "/library/parts/603/file.mkv", "file": "/media/Album X/track4.mp3"}]}]
                        }]
                    }
                }
            elif ratingKey == "999": # test_38_dropdown_dynamic_width
                response_data = {
                    "MediaContainer": {
                        "Metadata": [{
                            "ratingKey": "999",
                            "title": "Stream Test Movie Width",
                            "viewOffset": 15000,
                            "duration": 50000,
                            "Media": [{
                                "Part": [{
                                    "key": "/library/parts/999/1234/file.mkv",
                                    "file": "/app/tests/dummy1.mkv",
                                    "Stream": [
                                        { "id": 10, "streamType": 1, "codec": "h264", "index": 0 },
                                        { "id": 11, "streamType": 2, "language": "English", "index": 1 },
                                        { "id": 2, "streamType": 2, "language": "Русский", "displayTitle": "Русский (EAC3 5.1)", "extendedDisplayTitle": "Super Long Track Name That Needs Dynamic Resizing To Fit Perfectly (Русский EAC3 5.1)", "title": "Super Long Track Name That Needs Dynamic Resizing To Fit Perfectly", "index": 2 },
                                        { "id": 13, "streamType": 3, "language": "English", "index": 3 },
                                        { "id": 2, "streamType": 3, "language": "Russian", "index": 4 }
                                    ]
                                }]
                            }]
                        }]
                    }
                }
            elif ratingKey == "603":
                response_data = {
                    "MediaContainer": {
                        "Metadata": [{
                            "ratingKey": "603",
                            "title": "Track 4",
                            "duration": 180000,
                            "type": "track",
                            "Media": [{"Part": [{"key": "/library/parts/603/file.mkv", "file": "/media/Album X/track4.mp3"}]}]
                        }]
                    }
                }
            elif ratingKey == "1": # Generic detail mock
                response_data = {
                    "MediaContainer": {
                        "Metadata": [{
                            "ratingKey": "1",
                            "title": "Mock Detail Title",
                            "duration": 5400000,
                            "viewOffset": 600000,
                            "Genre": [{"tag": "Action"}],
                            "Role": [{"tag": "Actor"}],
                            "Media": [{"Part": [{"key": "/library/parts/103/file.mkv", "file": "/app/tests/dummy1.mkv", "Stream": [{"id":1, "streamType": 1, "codec": "h264"}, {"id":2, "streamType":2, "language": "English", "displayTitle": "English (AAC 5.1)"}]}]}]
                        }]
                    }
                }
            elif ratingKey == "ar1":
                response_data = {
                    "MediaContainer": {
                        "Metadata": [{
                            "ratingKey": "ar1",
                            "title": "Mock Artist",
                            "summary": "This is a mock artist summary.",
                            "type": "artist",
                            "rating": 8.5,
                            "Country": [{"tag": "Finland"}],
                            "Style": [{"tag": "Symphonic Metal"}, {"tag": "Power Metal"}]
                        }]
                    }
                }
            elif ratingKey == "al1":
                response_data = {
                    "MediaContainer": {
                        "Metadata": [{
                            "ratingKey": "al1",
                            "parentRatingKey": "ar1",
                            "title": "Mock Album Medium",
                            "parentTitle": "Mock Artist",
                            "summary": "This is a mock album summary.",
                            "type": "album",
                            "rating": 9.5,
                            "year": 1998,
                            "studio": "Spinefarm Records",
                            "Style": [{"tag": "Symphonic Metal"}, {"tag": "Heavy Metal"}]
                        }]
                    }
                }
            elif ratingKey == "al_untagged":
                response_data = {
                    "MediaContainer": {
                        "Metadata": [{
                            "ratingKey": "al_untagged",
                            "parentRatingKey": "ar1",
                            "title": "TranceNova Anthology",
                            "parentTitle": "DJ Electro",
                            "type": "album"
                        }]
                    }
                }
            else:
                rtype = "movie"
                if ratingKey in ["200", "201", "202"]:
                    rtype = "show"
                elif ratingKey == "8888":
                    rtype = "artist"
                elif ratingKey == "9999":
                    rtype = "album"
                elif ratingKey.startswith("p"):
                    rtype = "playlist"
                meta_item = {
                    "ratingKey": ratingKey,
                    "title": "Mock Title " + ratingKey,
                    "duration": 3600000,
                    "viewOffset": 0,
                    "type": rtype,
                    "Media": [{"bitrate": 320, "Part": [{"key": "/library/parts/103/file.mkv", "file": "/app/tests/dummy1.mkv", "size": 10485760, "Stream": [{"id":1, "streamType": 1, "codec": "h264"}, {"id":2, "streamType":2, "language": "English", "displayTitle": "English (AAC 5.1)"}]}]}]
                }
                if ratingKey == "103":
                    meta_item["viewCount"] = 1
                response_data = {
                    "MediaContainer": {
                        "Metadata": [meta_item]
                    }
                }
        elif "/hubs/search" in path:
            import urllib.parse
            parsed = urllib.parse.urlparse(path)
            query = urllib.parse.parse_qs(parsed.query).get('query', [''])[0]
            
            response_data = {
                "MediaContainer": {
                    "Hub": [
                        {
                            "type": "movie",
                            "title": "Movies",
                            "Metadata": [{"ratingKey": "m1", "type": "movie", "title": "Movie: " + query, "thumb": "/thumb/m1", "librarySectionID": 1, "viewCount": 1}]
                        },
                        {
                            "type": "show",
                            "title": "Shows",
                            "Metadata": [{"ratingKey": "s1", "type": "show", "title": "Show: " + query, "thumb": "/thumb/s1", "librarySectionID": 1, "leafCount": 10, "viewedLeafCount": 5}]
                        },
                        {
                            "type": "episode",
                            "title": "Episodes",
                            "Metadata": [{"ratingKey": "e1", "type": "episode", "title": "Episode: " + query, "thumb": "/thumb/e1", "librarySectionID": 1}]
                        },
                        {
                            "type": "artist",
                            "title": "Artists",
                            "Metadata": [{"ratingKey": "ar1", "type": "artist", "title": "Artist: " + query, "thumb": "/thumb/ar1", "librarySectionID": 1}]
                        },
                        {
                            "type": "album",
                            "title": "Albums",
                            "Metadata": [{"ratingKey": "al1", "type": "album", "title": "Album: " + query, "thumb": "/thumb/al1", "librarySectionID": 1}]
                        },
                        {
                            "type": "track",
                            "title": "Tracks",
                            "Metadata": [{"ratingKey": "t1", "type": "track", "title": "Track: " + query, "thumb": "/thumb/t1", "librarySectionID": 1}]
                        },
                        {
                            "type": "person",
                            "title": "People",
                            "Metadata": [{"ratingKey": "pe1", "type": "person", "title": "Person: " + query, "thumb": "/thumb/pe1", "librarySectionID": 999}]
                        },
                        {
                            "type": "photo",
                            "title": "Photos",
                            "Metadata": [{"ratingKey": "ph1", "type": "photo", "title": "Photo: " + query, "thumb": "/thumb/ph1", "librarySectionID": 999}]
                        }
                    ]
                }
            }
        elif path == "/" or path == "/identity":
            response_data = {"MediaContainer": {"machineIdentifier": "mock_machine"}}
        else:
            response_data = {"MediaContainer": {"size": 0, "Metadata": []}}
            
        mc_unmatch = response_data.get("MediaContainer", {})
        if "Metadata" in mc_unmatch and isinstance(mc_unmatch["Metadata"], list):
            for item in mc_unmatch["Metadata"]:
                if not isinstance(item, dict):
                    continue
                rk = str(item.get("ratingKey", ""))
                if rk in UNMATCHED_ITEMS:
                    if path.startswith("/library/metadata/") and not path.endswith("/matches"):
                        UNMATCHED_POLL_COUNTS[rk] = UNMATCHED_POLL_COUNTS.get(rk, 0) + 1
                    item["guid"] = "tv.plex.agents.none://" + rk
                    item["title"] = "Unmatched File " + rk
                    item["type"] = "movie"
                    for k_rm in ("summary", "thumb", "Genre", "Role", "rating"):
                        item.pop(k_rm, None)
                    if UNMATCHED_POLL_COUNTS.get(rk, 0) >= 2:
                        item["thumb"] = "/library/metadata/" + rk + "/thumb/1798262632"
                elif rk in MATCHED_OVERRIDES:
                    ov = MATCHED_OVERRIDES[rk]
                    if path.startswith("/library/metadata/") and not path.endswith("/matches"):
                        MATCH_POLL_COUNTS[rk] = MATCH_POLL_COUNTS.get(rk, 0) + 1
                    item["guid"] = ov["guid"]
                    item["title"] = ov["title"]
                    item["year"] = ov["year"]
                    item["type"] = "movie"
                    if MATCH_POLL_COUNTS.get(rk, 0) >= 2:
                        item["summary"] = ov["summary"]
                        item["thumb"] = ov["thumb"]
                    else:
                        item.pop("summary", None)
                        item["thumb"] = "/library/metadata/" + rk + "/thumb/1798265522"
                elif path.startswith("/library/metadata/") and "guid" not in item:
                    itype = item.get("type", "movie")
                    if itype == "movie":
                        item["guid"] = "plex://movie/mock-" + rk
                        item.setdefault("summary", "Mock matched summary for " + rk)
                apply_watched_override(item, rk)

        if 'REFRESH_MODE_ENABLED' in globals() and REFRESH_MODE_ENABLED:
            def append_vstr(obj):
                if isinstance(obj, dict):
                    if 'title' in obj and isinstance(obj['title'], str) and '(v' not in obj['title']:
                        obj['title'] += f" (v{GLOBAL_FETCH_COUNT})"
                    for k, v in obj.items():
                        append_vstr(v)
                elif isinstance(obj, list):
                    for item in obj:
                        append_vstr(item)
            append_vstr(response_data)

        print(f"Mock server returning {response_data.get('MediaContainer', {}).get('size', 0)} items for path {path}")
        json_bytes = json.dumps(response_data).encode('utf-8')
        
        self.send_response(200)
        self.send_header('Content-type', 'application/json')
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Connection', 'close')
        self.send_header('Content-Length', str(len(json_bytes)))
        self.end_headers()
        
        self.wfile.write(json_bytes)

port = 32400
if len(sys.argv) > 1:
    port = int(sys.argv[1])

httpd = http.server.ThreadingHTTPServer(('127.0.0.1', port), MockPlexHandler)
httpd.daemon_threads = True

context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(certfile='/app/tests/mock_cert.pem', keyfile='/app/tests/mock_key.pem')
httpd.socket = context.wrap_socket(httpd.socket, server_side=True)

print(f"Starting Mock HTTPS Server on 127.0.0.1:{port}")
httpd.serve_forever()
