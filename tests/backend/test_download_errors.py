"""The message a person sees when a download fails.

Every failure used to end with "Instagram might be blocking the request", even
when the link was a YouTube one. These pin the message to the site that was
actually used, and to something the person can act on.
"""

from api import index


def _fail(url: str, raw: str) -> str:
    index._download_errors[url] = raw
    return index._download_failure_detail(url)


def test_youtube_failure_names_youtube_not_instagram():
    detail = _fail(
        "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
        "ERROR: unable to download video data: HTTP Error 403: Forbidden",
    )
    assert "YouTube" in detail
    assert "Instagram" not in detail


def test_instagram_failure_names_instagram():
    detail = _fail(
        "https://www.instagram.com/reel/Cxyz123/",
        "ERROR: empty media response",
    )
    assert "Instagram" in detail
    assert "YouTube" not in detail


def test_private_video_is_named_as_private():
    detail = _fail(
        "https://youtu.be/dQw4w9WgXcQ",
        "ERROR: Private video. Sign in if you've been granted access to this video",
    )
    assert "private" in detail.lower()


def test_timeout_is_named_as_a_timeout():
    detail = _fail("https://youtu.be/dQw4w9WgXcQ", "Read timed out.")
    assert "timed out" in detail.lower()


def test_unknown_host_still_gets_a_neutral_message():
    detail = _fail("https://example.com/song", "ERROR: unsupported url")
    assert "Instagram" not in detail
    assert "YouTube" not in detail
