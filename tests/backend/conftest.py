"""Test harness for the Stash backend.

The backend imports yt_dlp and shazamio at module load. Neither is installed
for the test run: the endpoints under test talk to Spotify only, and stubbing
the two download/recognition packages keeps CI fast and ffmpeg-free.
"""

import sys
import types

import pytest


def _stub(name: str, **attrs) -> None:
    if name in sys.modules:
        return
    module = types.ModuleType(name)
    for key, value in attrs.items():
        setattr(module, key, value)
    sys.modules[name] = module


class _StubShazam:  # pragma: no cover - never called by these tests
    async def recognize(self, *_args, **_kwargs):
        raise AssertionError("Shazam must not be called in the backend test suite")


_stub("yt_dlp", YoutubeDL=object)
_stub("shazamio", Shazam=_StubShazam)


@pytest.fixture()
def stash_api():
    """The FastAPI module with an empty quota store and no real Spotify."""
    import api.index as module

    # Every test starts with a clean in-process fallback counter and cache.
    module.request_log.clear()
    module._recognition_cache.clear()
    return module


class FakeSpotify:
    """Stand-in for spotipy.Spotify(auth=...), recording what it was asked to do."""

    def __init__(self, *, dead_token=False, fail_saves=False, fail_deletes=False):
        self.dead_token = dead_token
        self.fail_saves = fail_saves
        self.fail_deletes = fail_deletes
        self.added_to_playlists = []
        self.added_to_library = []
        self.removed_from_library = []
        self.removed_from_playlists = []

    # -- helpers ---------------------------------------------------------
    @staticmethod
    def _dead_token_error():
        return Exception(
            "http status: 401, code: -1 - https://api.spotify.com/v1/me/: "
            "Missing/invalid/expired access token, reason: None"
        )

    def _guard_token(self):
        if self.dead_token:
            raise self._dead_token_error()

    # -- read paths ------------------------------------------------------
    def current_user(self):
        self._guard_token()
        return {"id": "test-user"}

    def track(self, track_id):
        self._guard_token()
        return {
            "name": "Never Gonna Give You Up",
            "artists": [{"name": "Rick Astley", "id": "artist-1"}],
            "album": {"images": [{"url": "https://example.test/art.jpg"}]},
        }

    def playlist(self, playlist_id):
        self._guard_token()
        return {"name": "Focus Flow", "id": playlist_id}

    # -- write paths -----------------------------------------------------
    def playlist_add_items(self, playlist_id, items):
        self._guard_token()
        if self.fail_saves:
            raise Exception("http status: 500, code: -1 - upstream said no")
        self.added_to_playlists.append((playlist_id, list(items)))

    def current_user_saved_tracks_add(self, track_ids):
        self._guard_token()
        if self.fail_saves:
            raise Exception("http status: 500, code: -1 - upstream said no")
        self.added_to_library.extend(track_ids)

    def current_user_saved_tracks_delete(self, track_ids):
        self._guard_token()
        if self.fail_deletes:
            raise Exception("http status: 500, code: -1 - upstream said no")
        self.removed_from_library.extend(track_ids)

    def playlist_remove_all_occurrences_of_items(self, playlist_id, items):
        self._guard_token()
        if self.fail_deletes:
            raise Exception("http status: 500, code: -1 - upstream said no")
        self.removed_from_playlists.append((playlist_id, list(items)))


@pytest.fixture()
def use_spotify(stash_api, monkeypatch):
    """Install a FakeSpotify for the next call and hand it back."""

    def install(**kwargs):
        fake = FakeSpotify(**kwargs)
        monkeypatch.setattr(stash_api.spotipy, "Spotify", lambda *a, **k: fake)
        return fake

    return install
