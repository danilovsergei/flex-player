import copy
import json
import os
import queue
import threading

LOG_PATH = os.environ.get(
    "MOCK_SERVER_LOG_PATH",
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "mock_server_requests.log"),
)

_INITIAL_COLLECTIONS = {
    "300": {"title": "Mock Collection", "items": ["102"], "smart": False, "content": ""},
    "301": {
        "title": "Smart Mock Collection",
        "items": [],
        "smart": True,
        "content": "server://1234/com.plexapp.plugins.library/library/sections/1/all?genre=action&year=2024&or=1",
    },
    "400": {"title": "Refresh Test Collection", "items": ["999"], "smart": False, "content": ""},
}

REFRESH_MODE_ENABLED = False
COLLECTIONS = copy.deepcopy(_INITIAL_COLLECTIONS)
NEXT_COLLECTION_ID = 401
UNMATCHED_ITEMS = set()
UNMATCHED_POLL_COUNTS = {}
MATCHED_OVERRIDES = {}
MATCH_POLL_COUNTS = {}
WATCHED_OVERRIDES = {}
ONDECK_OVERRIDE = None
COLLECTION_FETCH_COUNT = 0
GLOBAL_FETCH_COUNT = 0
IDENTITY_PROBE_COUNT = 0
IDENTITY_DELAY_MS = 0
LAST_IDENTITY_TOKEN_HEADER = None
DELETED_PLAYLISTS = []
CREATED_PLAYLISTS = []
NEXT_PLAYLIST_ID = 500

SSE_LOCK = threading.Lock()
SSE_CLIENTS = []

EXTERNAL_ONDECK_MOVIE = {
    "type": "movie",
    "title": "External Player Movie",
    "ratingKey": "777",
    "duration": 7200000,
    "viewOffset": 3600000,
    "Media": [{"Part": [{"key": "/library/parts/777/file.mkv", "file": "/app/tests/dummy1.mkv"}]}],
}

_INITIAL_PLAYLIST_ITEMS = {
    "p1": [
        {
            "ratingKey": "t1",
            "title": "Playlist Track 1",
            "parentTitle": "Album 1",
            "grandparentTitle": "Artist 1",
            "type": "track",
            "duration": 150000,
            "Media": [{"Part": [{"file": "/media/pt1.mp3"}]}],
        },
        {
            "ratingKey": "t2",
            "title": "Playlist Track 2",
            "parentTitle": "Album 2",
            "grandparentTitle": "Artist 2",
            "type": "track",
            "duration": 180000,
            "Media": [{"Part": [{"file": "/media/pt2.mp3"}]}],
        },
    ],
    "p5": [
        {
            "ratingKey": "pt1",
            "title": "Party Track 1",
            "parentTitle": "Album P",
            "grandparentTitle": "Artist P",
            "type": "track",
            "duration": 120000,
            "Media": [{"Part": [{"file": "/media/p1.mp3"}]}],
        }
    ],
    "p_untagged": [
        {
            "ratingKey": "ut1",
            "title": "",
            "type": "track",
            "duration": 3600000,
            "Media": [{"Part": [{"key": "/library/parts/ut1/file.mp3", "file": "/media/Music/Electro/TranceNova mixes/TranceNova Mix 01.mp3"}]}],
        },
        {
            "ratingKey": "ut2",
            "title": "   ",
            "type": "track",
            "duration": 2400000,
            "Media": [{"Part": [{"key": "/library/parts/ut2/file.flac", "file": "/media/Music/Electro/TranceNova mixes/TranceNova.Vol.2.flac"}]}],
        },
        {
            "ratingKey": "ut3",
            "title": "Tagged Playlist Track",
            "parentTitle": "Tagged Album",
            "grandparentTitle": "Tagged Artist",
            "type": "track",
            "duration": 180000,
            "Media": [{"Part": [{"key": "/library/parts/ut3/file.mp3", "file": "/media/Music/Electro/TranceNova mixes/03 - ignored.mp3"}]}],
        },
    ],
}

PLAYLIST_ITEMS = copy.deepcopy(_INITIAL_PLAYLIST_ITEMS)


def reset_state():
    global REFRESH_MODE_ENABLED, COLLECTIONS, NEXT_COLLECTION_ID
    global UNMATCHED_ITEMS, UNMATCHED_POLL_COUNTS, MATCHED_OVERRIDES, MATCH_POLL_COUNTS
    global WATCHED_OVERRIDES, ONDECK_OVERRIDE, COLLECTION_FETCH_COUNT, GLOBAL_FETCH_COUNT
    global IDENTITY_PROBE_COUNT, IDENTITY_DELAY_MS, LAST_IDENTITY_TOKEN_HEADER
    global DELETED_PLAYLISTS, CREATED_PLAYLISTS, NEXT_PLAYLIST_ID, PLAYLIST_ITEMS

    REFRESH_MODE_ENABLED = False
    COLLECTIONS = copy.deepcopy(_INITIAL_COLLECTIONS)
    NEXT_COLLECTION_ID = 401
    UNMATCHED_ITEMS = set()
    UNMATCHED_POLL_COUNTS = {}
    MATCHED_OVERRIDES = {}
    MATCH_POLL_COUNTS = {}
    WATCHED_OVERRIDES = {}
    ONDECK_OVERRIDE = None
    COLLECTION_FETCH_COUNT = 0
    GLOBAL_FETCH_COUNT = 0
    IDENTITY_PROBE_COUNT = 0
    IDENTITY_DELAY_MS = 0
    LAST_IDENTITY_TOKEN_HEADER = None
    DELETED_PLAYLISTS = []
    CREATED_PLAYLISTS = []
    NEXT_PLAYLIST_ID = 500
    PLAYLIST_ITEMS = copy.deepcopy(_INITIAL_PLAYLIST_ITEMS)
    with SSE_LOCK:
        SSE_CLIENTS.clear()


def log_request(line):
    with open(LOG_PATH, "a") as logf:
        logf.write(line + "\n")


def send_json(handler, status, data):
    if isinstance(data, bytes):
        body = data
    else:
        body = json.dumps(data).encode("utf-8")
    handler.send_response(status)
    handler.send_header("Content-type", "application/json")
    handler.send_header("Access-Control-Allow-Origin", "*")
    handler.send_header("Connection", "close")
    handler.send_header("Content-Length", str(len(body)))
    handler.end_headers()
    handler.wfile.write(body)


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


def apply_unmatch_match_overrides(response_data, path):
    mc_unmatch = response_data.get("MediaContainer", {})
    if "Metadata" not in mc_unmatch or not isinstance(mc_unmatch["Metadata"], list):
        return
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


def apply_refresh_vstr(response_data):
    if not REFRESH_MODE_ENABLED:
        return
    fetch_count = GLOBAL_FETCH_COUNT

    def append_vstr(obj):
        if isinstance(obj, dict):
            if "title" in obj and isinstance(obj["title"], str) and "(v" not in obj["title"]:
                obj["title"] += f" (v{fetch_count})"
            for _, v in obj.items():
                append_vstr(v)
        elif isinstance(obj, list):
            for entry in obj:
                append_vstr(entry)

    append_vstr(response_data)
