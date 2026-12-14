"""Contract tests for the two Spotify write endpoints.

These cover what tonight's throwaway script proved by hand: a dead Spotify
token is the user's to fix (401 + reconnect message), a genuine server fault
stays a 500, a refused removal is never reported as success, and a save lands
in the playlist the caller asked for.
"""

from fastapi.testclient import TestClient

TRACK_ID = "4uLU6hMCjMI75M1A2tKUQC"
PLAYLIST_ID = "37i9dQZF1DXcBWIGoYBM5M"
SESSION_EXPIRED = "Spotify session expired. Connect Spotify again."


def _client(stash_api):
    return TestClient(stash_api.app)


def test_save_track_with_dead_token_asks_the_user_to_reconnect(stash_api, use_spotify):
    use_spotify(dead_token=True)

    response = _client(stash_api).post(
        "/save_track",
        json={"token": "stale", "track_id": TRACK_ID, "playlist_id": PLAYLIST_ID},
    )

    assert response.status_code == 401
    assert response.json()["detail"] == SESSION_EXPIRED


def test_save_track_keeps_500_for_a_real_server_fault(stash_api, use_spotify):
    use_spotify(fail_saves=True)

    response = _client(stash_api).post(
        "/save_track",
        json={"token": "good", "track_id": TRACK_ID, "playlist_id": PLAYLIST_ID},
    )

    assert response.status_code == 500
    assert response.json()["detail"]


def test_save_track_reports_the_playlist_it_saved_to(stash_api, use_spotify):
    fake = use_spotify()

    response = _client(stash_api).post(
        "/save_track",
        json={"token": "good", "track_id": TRACK_ID, "playlist_id": PLAYLIST_ID},
    )

    assert response.status_code == 200
    body = response.json()
    assert body["success"] is True
    assert body["playlist_id"] == PLAYLIST_ID
    assert body["playlist_name"] == "Focus Flow"
    assert fake.added_to_playlists == [(PLAYLIST_ID, [f"spotify:track:{TRACK_ID}"])]
    assert fake.added_to_library == []


def test_save_track_falls_back_to_liked_songs(stash_api, use_spotify):
    fake = use_spotify()

    response = _client(stash_api).post(
        "/save_track",
        json={"token": "good", "track_id": TRACK_ID, "playlist_id": "1"},
    )

    assert response.status_code == 200
    assert response.json()["playlist_id"] == "1"
    assert response.json()["playlist_name"] == "Liked Songs"
    assert fake.added_to_library == [TRACK_ID]
    assert fake.added_to_playlists == []


def test_remove_track_with_dead_token_asks_the_user_to_reconnect(stash_api, use_spotify):
    use_spotify(dead_token=True)

    response = _client(stash_api).post(
        "/remove_track",
        json={"token": "stale", "track_id": TRACK_ID, "playlist_id": PLAYLIST_ID},
    )

    assert response.status_code == 401
    assert response.json()["detail"] == SESSION_EXPIRED


def test_remove_track_does_not_claim_success_when_spotify_refused(stash_api, use_spotify):
    use_spotify(fail_deletes=True)

    response = _client(stash_api).post(
        "/remove_track",
        json={"token": "good", "track_id": TRACK_ID, "playlist_id": PLAYLIST_ID},
    )

    assert response.status_code == 502
    detail = response.json()["detail"]
    assert "still there" in detail
    assert "success" not in response.json()


def test_remove_track_hits_the_playlist_it_was_saved_to(stash_api, use_spotify):
    fake = use_spotify()

    response = _client(stash_api).post(
        "/remove_track",
        json={"token": "good", "track_id": TRACK_ID, "playlist_id": PLAYLIST_ID},
    )

    assert response.status_code == 200
    assert fake.removed_from_playlists == [(PLAYLIST_ID, [f"spotify:track:{TRACK_ID}"])]
