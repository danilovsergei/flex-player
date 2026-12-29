import copy
import json
import os
import queue
import time
from urllib.parse import parse_qs, urlparse

import mock_server_state as state

FILTER_TYPES = [
    "/genre", "/year", "/decade", "/contentRating", "/collection", "/director",
    "/actor", "/writer", "/producer", "/country", "/studio", "/resolution",
    "/videoCodec", "/audioCodec", "/subtitleCodec", "/audioLayout",
    "/audioLanguage", "/subtitleLanguage", "/editionTitle", "/label",
]


def handle_sse_stream(handler, early_query):
    header_tok = handler.headers.get("X-Plex-Token", "") if getattr(handler, "headers", None) else ""
    query_tok = early_query.get("X-Plex-Token", [""])[0]
    if not (header_tok or query_tok):
        state.send_json(handler, 401, {"error": "Missing X-Plex-Token"})
        return

    client_q = queue.Queue(maxsize=64)
    with state.SSE_LOCK:
        state.SSE_CLIENTS.append(client_q)
    try:
        handler.send_response(200)
        handler.send_header("Content-type", "text/event-stream")
        handler.send_header("Cache-Control", "no-cache")
        handler.send_header("Access-Control-Allow-Origin", "*")
        handler.send_header("Connection", "keep-alive")
        handler.end_headers()
        handler.wfile.write(b": connected\n\n")
        handler.wfile.flush()
        while True:
            try:
                frame = client_q.get(timeout=0.5)
            except queue.Empty:
                continue
            if frame is None:
                break
            handler.wfile.write(frame)
            handler.wfile.flush()
    except (BrokenPipeError, ConnectionResetError, OSError):
        pass
    finally:
        handler.close_connection = True
        with state.SSE_LOCK:
            if client_q in state.SSE_CLIENTS:
                state.SSE_CLIENTS.remove(client_q)


def handle_early_test_get(handler, early_path):
    if early_path == "/tests/sse_status":
        with state.SSE_LOCK:
            count = len(state.SSE_CLIENTS)
        state.send_json(handler, 200, {"connectedClients": count})
        return True

    if early_path == "/tests/ondeck_state":
        ondeck_snapshot = state.ONDECK_OVERRIDE
        state.send_json(handler, 200, {
            "hasOverride": ondeck_snapshot is not None,
            "overrideCount": len(ondeck_snapshot) if ondeck_snapshot is not None else -1,
        })
        return True

    if handler.path.startswith("/tests/set_refresh_mode"):
        state.REFRESH_MODE_ENABLED = "enabled=1" in handler.path
        state.send_json(handler, 200, b"{}")
        return True

    if early_path == "/tests/identity_probe_status":
        parsed_probe = urlparse(handler.path)
        probe_query = parse_qs(parsed_probe.query)
        payload = {
            "probeCount": state.IDENTITY_PROBE_COUNT,
            "sawTokenHeader": state.LAST_IDENTITY_TOKEN_HEADER or "",
        }
        if probe_query.get("reset", ["0"])[0] == "1":
            state.IDENTITY_PROBE_COUNT = 0
            state.LAST_IDENTITY_TOKEN_HEADER = None
        state.send_json(handler, 200, payload)
        return True

    if early_path == "/tests/set_identity_delay":
        parsed_delay = urlparse(handler.path)
        delay_query = parse_qs(parsed_delay.query)
        try:
            ms_val = int(delay_query.get("ms", ["0"])[0])
        except ValueError:
            ms_val = 0
        state.IDENTITY_DELAY_MS = max(0, min(2000, ms_val))
        state.send_json(handler, 200, {"delayMs": state.IDENTITY_DELAY_MS})
        return True

    if early_path == "/tests/http_500":
        state.send_json(handler, 500, {"error": "Simulated mock server error"})
        return True

    if early_path == "/tests/slow_json":
        time.sleep(0.35)
        state.send_json(handler, 200, {"ok": True})
        return True

    if early_path == "/tests/redirect_302":
        body = json.dumps({"MediaContainer": {"Metadata": []}}).encode("utf-8")
        handler.send_response(302)
        handler.send_header("Location", "https://evil.example/steal")
        handler.send_header("Content-type", "application/json")
        handler.send_header("Content-Length", str(len(body)))
        handler.end_headers()
        handler.wfile.write(body)
        return True

    if early_path == "/tests/invalid_utf8_json":
        body = (
            b'{"MediaContainer":{"Metadata":[{"ratingKey":"901","type":"movie",'
            b'"title":"Caf\xe9 Movie","Media":[{"Part":[{"file":"/media/bad_\xff_name.mkv",'
            b'"key":"/library/parts/901/file.mkv"}]}]}]}}'
        )
        handler.send_response(200)
        handler.send_header("Content-type", "application/json")
        handler.send_header("Content-Length", str(len(body)))
        handler.end_headers()
        handler.wfile.write(body)
        return True

    if early_path == "/tests/invalid_utf8_corrupt_json":
        body = b'{"MediaContainer":{"Metadata":[{"title":"Caf\xe9'
        handler.send_response(200)
        handler.send_header("Content-type", "application/json")
        handler.send_header("Content-Length", str(len(body)))
        handler.end_headers()
        handler.wfile.write(body)
        return True

    return False


def handle_media_file(handler):
    try:
        file_size = os.path.getsize("/app/tests/dummy1.mkv")
        handler.send_response(200)
        handler.send_header("Content-type", "video/x-matroska")
        handler.send_header("Access-Control-Allow-Origin", "*")
        handler.send_header("Connection", "close")
        handler.send_header("Content-Length", str(file_size))
        handler.end_headers()
        with open("/app/tests/dummy1.mkv", "rb") as f_media:
            handler.wfile.write(f_media.read())
    except Exception as e:
        print("Error serving media:", e)


def handle_special_get(handler, path, query):
    if path == "/library/collections/302/children":
        col_item = {
            "type": "movie",
            "title": "Collection Movie 102",
            "ratingKey": "102",
            "duration": 60000,
            "viewOffset": 0,
            "Media": [{"Part": [{"file": "/app/tests/dummy1.mkv"}]}],
        }
        if "102" in state.UNMATCHED_ITEMS:
            col_item["guid"] = "tv.plex.agents.none://102"
            col_item["title"] = "Unmatched File 102"
            if state.UNMATCHED_POLL_COUNTS.get("102", 0) >= 2:
                col_item["thumb"] = "/library/metadata/102/thumb/1798262632"
        elif "102" in state.MATCHED_OVERRIDES:
            ov = state.MATCHED_OVERRIDES["102"]
            col_item["type"] = "movie"
            col_item["guid"] = ov["guid"]
            col_item["title"] = ov["title"]
            col_item["year"] = ov["year"]
            if state.MATCH_POLL_COUNTS.get("102", 0) >= 2:
                col_item["summary"] = ov["summary"]
                col_item["thumb"] = ov["thumb"]
            else:
                col_item["thumb"] = "/library/metadata/102/thumb/1798265522"
        state.apply_watched_override(col_item, "102")
        state.send_json(handler, 200, {"MediaContainer": {"size": 1, "Metadata": [col_item]}})
        return True

    if path.startswith("/library/metadata/") and path.endswith("/matches"):
        if "/library/metadata/fail_500/" in path:
            state.send_json(handler, 500, {"error": "Match lookup failed"})
            return True
        title_q = query.get("title", [""])[0].strip().lower()
        year_q = query.get("year", [""])[0].strip()
        candidates = [
            {
                "type": "movie",
                "guid": "plex://movie/matched-vengeance",
                "name": "Vengeance",
                "year": 2026,
                "thumb": "/library/metadata/102/thumb/candidate-1",
                "summary": "A military hero seeks vengeance.",
            },
            {
                "type": "movie",
                "guid": "plex://movie/matched-revenge",
                "name": "Revenge",
                "year": 2024,
                "thumb": "/library/metadata/102/thumb/candidate-2",
                "summary": "A thrilling tale of revenge.",
            },
        ]
        filtered = []
        for c in candidates:
            if title_q and title_q not in c["name"].lower():
                continue
            if year_q and str(c["year"]) != year_q:
                continue
            filtered.append(c)
        state.send_json(handler, 200, {"MediaContainer": {"size": len(filtered), "SearchResult": filtered}})
        return True

    if path == "/tests/unmatch_state":
        state.send_json(handler, 200, {
            "unmatchedCount": len(state.UNMATCHED_ITEMS),
            "matchedOverrideCount": len(state.MATCHED_OVERRIDES),
        })
        return True

    if path == "/tests/external_urls":
        state.send_json(handler, 200, {
            "MediaContainer": {
                "size": 2,
                "Metadata": [
                    {
                        "ratingKey": "900",
                        "type": "movie",
                        "title": "Relative URL Movie",
                        "thumb": "/library/metadata/900/thumb",
                        "Media": [{"Part": [{"key": "/library/parts/900/file.mkv"}]}],
                    },
                    {
                        "ratingKey": "901",
                        "type": "movie",
                        "title": "External URL Movie",
                        "thumb": "https://cdn.external.example/poster.jpg",
                        "Media": [{"Part": [{"key": "https://cdn.external.example/video.mkv"}]}],
                    },
                ],
            }
        })
        return True

    if path == "/tests/watched_state":
        state.send_json(handler, 200, {
            "watchedOverrideCount": len(state.WATCHED_OVERRIDES),
            "overrides": state.WATCHED_OVERRIDES,
        })
        return True

    if path == "/api/v2/resources":
        tok = handler.headers.get("X-Plex-Token", "") if getattr(handler, "headers", None) else ""
        if not tok or tok == "expired_test_token":
            state.send_json(handler, 401, {"error": "Unauthorized"})
        else:
            state.send_json(handler, 200, [{
                "name": "Mock Server",
                "product": "Plex Media Server",
                "provides": "server",
                "accessToken": tok,
                "owned": True,
                "sourceTitle": "",
                "connections": [{
                    "address": "127.0.0.1",
                    "port": 32400,
                    "local": True,
                    "protocol": "https",
                    "uri": "https://127.0.0.1:32400",
                }],
            }])
        return True

    if path == "/:/timeline":
        state.send_json(handler, 200, b"{}")
        return True

    if path in ("/:/scrobble", "/:/unscrobble"):
        identifier = query.get("identifier", [""])[0]
        if identifier != "com.plexapp.plugins.library":
            state.send_json(handler, 400, {"error": "Invalid or missing identifier"})
            return True
        rk = query.get("key", [""])[0]
        if rk == "998":
            state.send_json(handler, 500, {"error": "Simulated watched toggle failure"})
            return True
        if rk:
            state.WATCHED_OVERRIDES[rk] = (path == "/:/scrobble")
        state.send_json(handler, 200, b"{}")
        return True

    return False


def build_filter_response(path):
    matched_filter = next((f for f in FILTER_TYPES if path.endswith(f)), None)
    if not matched_filter:
        return None
    ftype = matched_filter.strip("/")
    if ftype == "genre":
        return {"MediaContainer": {"size": 2, "Directory": [{"fastKey": "action", "title": "Action"}, {"fastKey": "comedy", "title": "Comedy"}]}}
    if ftype == "year":
        return {"MediaContainer": {"size": 1, "Directory": [{"fastKey": "2024", "title": "2024"}]}}
    return {"MediaContainer": {"size": 2, "Directory": [{"fastKey": "val1", "title": ftype.capitalize() + " 1"}, {"fastKey": "val2", "title": ftype.capitalize() + " 2"}]}}


def build_recently_added_response(raw_path, query):
    if "type=8" in raw_path:
        return {
            "MediaContainer": {
                "size": 1,
                "Metadata": [{"type": "artist", "title": "Mock Artist", "ratingKey": "ar1", "duration": 50000, "viewOffset": 0}],
            }
        }
    if "type=9" in raw_path:
        return {
            "MediaContainer": {
                "size": 1,
                "Metadata": [{"type": "album", "title": "Mock Album", "ratingKey": "al1", "duration": 50000, "viewOffset": 0, "parentTitle": "Mock Artist"}],
            }
        }
    if any(query.get(f, [""])[0] == "1" for f in ["unwatched", "inProgress", "hdr", "dovi", "atmos", "unmatched", "duplicate"]):
        return {
            "MediaContainer": {
                "size": 1,
                "Metadata": [{"type": "movie", "title": "Mock Boolean Filtered", "ratingKey": "910", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/910/file.mkv"}]}]}],
            }
        }
    if query.get("genre", [""])[0] == "action":
        return {
            "MediaContainer": {
                "size": 1,
                "Metadata": [{"type": "movie", "title": "Mock Movie Action", "ratingKey": "901", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/901/file.mkv"}]}]}],
            }
        }
    if query.get("title", [""])[0] == "Matrix" or query.get("year>>", [""])[0] == "2000":
        return {
            "MediaContainer": {
                "size": 1,
                "Metadata": [{"type": "movie", "title": "Advanced Mock Result", "ratingKey": "905", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/905/file.mkv"}]}]}],
            }
        }
    if query.get("or", [""])[0] == "1":
        return {
            "MediaContainer": {
                "size": 2,
                "Metadata": [
                    {"type": "movie", "title": "OR Match 1", "ratingKey": "908", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/908/file.mkv"}]}]},
                    {"type": "movie", "title": "OR Match 2", "ratingKey": "909", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/909/file.mkv"}]}]},
                ],
            }
        }
    if any(v[0] in ["val1", "val2", "2024", "action"] for _, v in query.items()):
        return {
            "MediaContainer": {
                "size": 1,
                "Metadata": [{"type": "movie", "title": "Mock Movie Dynamic Filtered", "ratingKey": "902", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/902/file.mkv"}]}]}],
            }
        }
    if "/sections/4/" in raw_path:
        return {
            "MediaContainer": {
                "size": 4,
                "Metadata": [
                    {"type": "show", "title": "Mock Show 1", "ratingKey": "200", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 3, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                    {"type": "show", "title": "Mock Show 2", "ratingKey": "201", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 25, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                    {"type": "show", "title": "Mock Show 3", "ratingKey": "202", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 25, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                    {"type": "show", "title": "Mock Show 4", "ratingKey": "203", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 25, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                ],
            }
        }
    return {
        "MediaContainer": {
            "size": 4,
            "Metadata": [
                {"type": "movie", "title": "Mock Movie Unwatched", "ratingKey": "100", "duration": 50000, "viewOffset": 0, "Media": [{"Part": [{"key": "/library/parts/100/file.mkv"}]}]},
                {"type": "show", "title": "Mock Show Partially Watched", "ratingKey": "200", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 3, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                {"type": "show", "title": "Mock Show Watched", "ratingKey": "202", "duration": 60000, "viewOffset": 0, "viewedLeafCount": 25, "leafCount": 25, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                {"type": "movie", "title": "Mock Movie Watched", "ratingKey": "103", "duration": 50000, "viewOffset": 0, "viewCount": 1, "Media": [{"Part": [{"key": "/library/parts/103/file.mkv"}]}]},
            ],
        }
    }


def build_library_response(path, raw_path, query):
    if path == "/library/sections":
        return {
            "MediaContainer": {
                "size": 3,
                "Directory": [
                    {"type": "movie", "title": "Mock Movies", "key": "1", "uuid": "uuid-movies"},
                    {"type": "show", "title": "Mock Shows", "key": "2", "uuid": "uuid-shows"},
                    {"type": "artist", "title": "Mock Music", "key": "3", "uuid": "uuid-music"},
                ],
            }
        }
    if path.startswith("/playlists") and "playlistType=audio" in raw_path and "sort=lastViewedAt:desc" in raw_path:
        return {
            "MediaContainer": {
                "size": 1,
                "Metadata": [{"type": "playlist", "title": "Mock Playlist", "ratingKey": "p1", "leafCount": 15, "duration": 5400000}],
            }
        }
    if (
        path == "/library/recentlyAdded"
        or path.endswith("/recentlyAdded")
        or "sort=addedAt:desc" in raw_path
        or "sort=addedAt%3Adesc" in raw_path
        or "sort=lastViewedAt:desc" in raw_path
        or "sort=lastViewedAt%3Adesc" in raw_path
    ):
        return build_recently_added_response(raw_path, query)
    if "/folder" in path:
        parent = query.get("parent", [None])[0]
        if parent == "500":
            return {
                "MediaContainer": {
                    "size": 2,
                    "Metadata": [
                        {"ratingKey": "501", "title": "Album X", "type": "folder"},
                        {"ratingKey": "601", "title": "Track 2", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/media/track2.mp3"}]}]},
                    ],
                }
            }
        if parent == "501":
            return {
                "MediaContainer": {
                    "size": 2,
                    "Metadata": [
                        {"ratingKey": "602", "title": "Track 3", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/media/track3.mp3"}]}]},
                        {"ratingKey": "603", "title": "Track 4", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/media/Album X/track4.mp3"}]}]},
                    ],
                }
            }
        return {
            "MediaContainer": {
                "size": 2,
                "Metadata": [
                    {"ratingKey": "500", "title": "media", "type": "folder"},
                    {"ratingKey": "600", "title": "Track 1", "parentTitle": "Mock Album", "grandparentTitle": "Mock Artist", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/media/track1.mp3"}]}]},
                    {"ratingKey": "604", "title": "", "type": "track", "duration": 180000, "Media": [{"Part": [{"file": "/media/Music/punk/Fallback Artist/2010 - Fallback Album!/01 - Track Fallback.mp3"}]}]},
                ],
            }
        }
    if path == "/library/onDeck" or path.endswith("/onDeck"):
        ondeck_snapshot = state.ONDECK_OVERRIDE
        if ondeck_snapshot is not None:
            items = [copy.deepcopy(it) for it in ondeck_snapshot]
        else:
            items = [
                {"type": "movie", "title": "Mock Movie Deck", "ratingKey": "101", "duration": 60000, "viewOffset": 30000, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
                {"type": "show", "title": "Mock Show Deck", "ratingKey": "201", "duration": 60000, "viewOffset": 30000, "Media": [{"Part": [{"file": "/app/tests/dummy2.mkv"}]}]},
            ]
        return {"MediaContainer": {"size": len(items), "Metadata": items}}
    if path == "/playlists" or path.startswith("/playlists?"):
        if "sort=updatedAt:desc" in raw_path or "sort=updatedAt%3Adesc" in raw_path:
            return {
                "MediaContainer": {
                    "size": 1,
                    "Metadata": [{"ratingKey": "p1", "title": "Burito", "playlistType": "audio", "leafCount": 15, "smart": False}],
                }
            }
        base_playlists = [
            {"ratingKey": "p1", "title": "Chill Vibes", "playlistType": "audio", "leafCount": 15, "smart": False},
            {"ratingKey": "p2", "title": "Workout Mix", "playlistType": "audio", "leafCount": 42, "smart": True},
            {"ratingKey": "p3", "title": "Video Playlist", "playlistType": "video", "leafCount": 5, "smart": False},
            {"ratingKey": "p4", "title": "Ambient Sounds", "playlistType": "audio", "leafCount": 10, "smart": False},
            {"ratingKey": "p5", "title": "Party Time", "playlistType": "audio", "leafCount": 50, "smart": False},
            {"ratingKey": "p6", "title": "Classical Focus", "playlistType": "audio", "leafCount": 20, "smart": False},
        ]
        base_playlists.extend(state.CREATED_PLAYLISTS)
        base_playlists = [p for p in base_playlists if p["ratingKey"] not in state.DELETED_PLAYLISTS]
        return {"MediaContainer": {"size": len(base_playlists), "Metadata": base_playlists}}
    if path.startswith("/playlists/") and path.endswith("/items"):
        pid = path.split("/")[2]
        items = state.PLAYLIST_ITEMS.get(pid, state.PLAYLIST_ITEMS.get("p1", []))
        state.log_request("Returning items for pid " + pid + ": " + json.dumps(items))
        return {"MediaContainer": {"size": len(items), "Metadata": items}}
    if path.endswith("/collections"):
        return {
            "MediaContainer": {
                "size": len(state.COLLECTIONS),
                "Metadata": [
                    {"ratingKey": k, "title": v["title"], "type": "collection", "smart": v.get("smart", False), "content": v.get("content", "")}
                    for k, v in state.COLLECTIONS.items()
                ],
            }
        }
    if "/library/collections/" in path and path.endswith("/children"):
        state.COLLECTION_FETCH_COUNT += 1
        cid = path.split("/")[3]
        if cid in state.COLLECTIONS:
            items = [
                {
                    "type": "movie",
                    "title": f"Collection Movie {item_id} (v{state.COLLECTION_FETCH_COUNT})",
                    "ratingKey": item_id,
                    "duration": 60000,
                    "viewOffset": 0,
                    "Media": [{"Part": [{"file": "/app/tests/dummy1.mkv"}]}],
                }
                for item_id in state.COLLECTIONS[cid]["items"]
            ]
            return {"MediaContainer": {"size": len(items), "Metadata": items}}
        return {"MediaContainer": {"size": 0, "Metadata": []}}
    if path.startswith("/library/sections/") and path.endswith("/all"):
        return {"MediaContainer": {"size": 0, "Metadata": []}}
    return None


def build_metadata_response(path, query):
    if path.startswith("/library/metadata/") and path.endswith("/tree"):
        rk = path.split("/")[3]
        if rk == "603":
            nodes = [
                {"ratingKey": "500", "title": "Artist A", "type": "folder"},
                {"ratingKey": "501", "title": "Album X", "type": "folder"},
                {"ratingKey": "603", "title": "Track 4", "type": "track"},
            ]
        elif rk == "600":
            nodes = [
                {"ratingKey": "500", "title": "Artist A", "type": "folder"},
                {"ratingKey": "600", "title": "Track 1", "type": "track"},
            ]
        else:
            nodes = [
                {"ratingKey": "500", "title": "Artist A", "type": "folder"},
                {"ratingKey": rk, "title": "Track", "type": "track"},
            ]
        return {"MediaContainer": {"size": len(nodes), "Metadata": nodes}}

    if path == "/library/metadata/al_untagged/children":
        return {
            "MediaContainer": {
                "size": 2,
                "Metadata": [
                    {
                        "ratingKey": "at1",
                        "title": "",
                        "type": "track",
                        "duration": 240000,
                        "Media": [{"Part": [{"key": "/library/parts/at1/file.mp3", "file": "/media/Music/Electro/TranceNova mixes/TranceNova Album Cut.mp3"}]}],
                    },
                    {
                        "ratingKey": "at2",
                        "title": "Named Album Track",
                        "type": "track",
                        "duration": 180000,
                        "Media": [{"Part": [{"key": "/library/parts/at2/file.mp3", "file": "/media/Music/Electro/TranceNova mixes/02 - ignored.mp3"}]}],
                    },
                ],
            }
        }

    if "/library/metadata/" in path:
        rating_key = path.split("/")[-1]
        if rating_key == "603":
            return {
                "MediaContainer": {
                    "Metadata": [{
                        "ratingKey": "603",
                        "title": "Track 4",
                        "duration": 180000,
                        "type": "track",
                        "Media": [{"Part": [{"key": "/library/parts/603/file.mkv", "file": "/media/Album X/track4.mp3"}]}],
                    }]
                }
            }
        if rating_key == "999":
            return {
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
                                    {"id": 10, "streamType": 1, "codec": "h264", "index": 0},
                                    {"id": 11, "streamType": 2, "language": "English", "index": 1},
                                    {"id": 2, "streamType": 2, "language": "Русский", "displayTitle": "Русский (EAC3 5.1)", "extendedDisplayTitle": "Super Long Track Name That Needs Dynamic Resizing To Fit Perfectly (Русский EAC3 5.1)", "title": "Super Long Track Name That Needs Dynamic Resizing To Fit Perfectly", "index": 2},
                                    {"id": 13, "streamType": 3, "language": "English", "index": 3},
                                    {"id": 2, "streamType": 3, "language": "Russian", "index": 4},
                                ],
                            }]
                        }],
                    }]
                }
            }
        if rating_key == "1":
            return {
                "MediaContainer": {
                    "Metadata": [{
                        "ratingKey": "1",
                        "title": "Mock Detail Title",
                        "duration": 5400000,
                        "viewOffset": 600000,
                        "Genre": [{"tag": "Action"}],
                        "Role": [{"tag": "Actor"}],
                        "Media": [{"Part": [{"key": "/library/parts/103/file.mkv", "file": "/app/tests/dummy1.mkv", "Stream": [{"id": 1, "streamType": 1, "codec": "h264"}, {"id": 2, "streamType": 2, "language": "English", "displayTitle": "English (AAC 5.1)"}]}]}],
                    }]
                }
            }
        if rating_key == "ar1":
            return {
                "MediaContainer": {
                    "Metadata": [{
                        "ratingKey": "ar1",
                        "title": "Mock Artist",
                        "summary": "This is a mock artist summary.",
                        "type": "artist",
                        "rating": 8.5,
                        "Country": [{"tag": "Finland"}],
                        "Style": [{"tag": "Symphonic Metal"}, {"tag": "Power Metal"}],
                    }]
                }
            }
        if rating_key == "al1":
            return {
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
                        "Style": [{"tag": "Symphonic Metal"}, {"tag": "Heavy Metal"}],
                    }]
                }
            }
        if rating_key == "al_untagged":
            return {
                "MediaContainer": {
                    "Metadata": [{
                        "ratingKey": "al_untagged",
                        "parentRatingKey": "ar1",
                        "title": "TranceNova Anthology",
                        "parentTitle": "DJ Electro",
                        "type": "album",
                    }]
                }
            }
        rtype = "movie"
        if rating_key in ["200", "201", "202"]:
            rtype = "show"
        elif rating_key == "8888":
            rtype = "artist"
        elif rating_key == "9999":
            rtype = "album"
        elif rating_key.startswith("p"):
            rtype = "playlist"
        meta_item = {
            "ratingKey": rating_key,
            "title": "Mock Title " + rating_key,
            "duration": 3600000,
            "viewOffset": 0,
            "type": rtype,
            "Media": [{"bitrate": 320, "Part": [{"key": "/library/parts/103/file.mkv", "file": "/app/tests/dummy1.mkv", "size": 10485760, "Stream": [{"id": 1, "streamType": 1, "codec": "h264"}, {"id": 2, "streamType": 2, "language": "English", "displayTitle": "English (AAC 5.1)"}]}]}],
        }
        if rating_key == "103":
            meta_item["viewCount"] = 1
        return {"MediaContainer": {"Metadata": [meta_item]}}

    if "/hubs/search" in path:
        q_str = query.get("query", [""])[0]
        return {
            "MediaContainer": {
                "Hub": [
                    {"type": "movie", "title": "Movies", "Metadata": [{"ratingKey": "m1", "type": "movie", "title": "Movie: " + q_str, "thumb": "/thumb/m1", "librarySectionID": 1, "viewCount": 1}]},
                    {"type": "show", "title": "Shows", "Metadata": [{"ratingKey": "s1", "type": "show", "title": "Show: " + q_str, "thumb": "/thumb/s1", "librarySectionID": 1, "leafCount": 10, "viewedLeafCount": 5}]},
                    {"type": "episode", "title": "Episodes", "Metadata": [{"ratingKey": "e1", "type": "episode", "title": "Episode: " + q_str, "thumb": "/thumb/e1", "librarySectionID": 1}]},
                    {"type": "artist", "title": "Artists", "Metadata": [{"ratingKey": "ar1", "type": "artist", "title": "Artist: " + q_str, "thumb": "/thumb/ar1", "librarySectionID": 1}]},
                    {"type": "album", "title": "Albums", "Metadata": [{"ratingKey": "al1", "type": "album", "title": "Album: " + q_str, "thumb": "/thumb/al1", "librarySectionID": 1}]},
                    {"type": "track", "title": "Tracks", "Metadata": [{"ratingKey": "t1", "type": "track", "title": "Track: " + q_str, "thumb": "/thumb/t1", "librarySectionID": 1}]},
                    {"type": "person", "title": "People", "Metadata": [{"ratingKey": "pe1", "type": "person", "title": "Person: " + q_str, "thumb": "/thumb/pe1", "librarySectionID": 999}]},
                    {"type": "photo", "title": "Photos", "Metadata": [{"ratingKey": "ph1", "type": "photo", "title": "Photo: " + q_str, "thumb": "/thumb/ph1", "librarySectionID": 999}]},
                ]
            }
        }

    if path == "/" or path == "/identity":
        return {"MediaContainer": {"machineIdentifier": "mock_machine"}}

    return None


def handle_get(handler):
    parsed_early = urlparse(handler.path)
    early_path = parsed_early.path
    early_query = parse_qs(parsed_early.query)

    if early_path == "/:/eventsource/notifications":
        handle_sse_stream(handler, early_query)
        return

    if early_path == "/identity":
        state.IDENTITY_PROBE_COUNT += 1
        state.LAST_IDENTITY_TOKEN_HEADER = handler.headers.get("X-Plex-Token", "") if getattr(handler, "headers", None) else ""
        if state.IDENTITY_DELAY_MS > 0:
            time.sleep(state.IDENTITY_DELAY_MS / 1000.0)

    if handle_early_test_get(handler, early_path):
        return

    req_tok = handler.headers.get("X-Plex-Token", "") if getattr(handler, "headers", None) else ""
    if req_tok == "fail_500_token":
        state.send_json(handler, 500, {"error": "Simulated HTTP 500"})
        return

    state.GLOBAL_FETCH_COUNT += 1
    state.log_request("GET " + handler.path)

    parsed_path = urlparse(handler.path)
    path = parsed_path.path

    if path.startswith("/library/parts/") or path.endswith(".mkv") or path.endswith(".mp3"):
        handle_media_file(handler)
        return

    query = parse_qs(parsed_path.query)
    if handle_special_get(handler, path, query):
        return

    response_data = build_filter_response(path)
    if response_data is None:
        response_data = build_library_response(path, handler.path, query)
    if response_data is None:
        response_data = build_metadata_response(path, query)
    if response_data is None:
        state.send_json(handler, 404, {"error": f"Unknown GET endpoint: {path}"})
        return

    state.apply_unmatch_match_overrides(response_data, path)
    state.apply_refresh_vstr(response_data)

    print(f"Mock server returning {response_data.get('MediaContainer', {}).get('size', 0)} items for path {path}")
    state.send_json(handler, 200, response_data)
