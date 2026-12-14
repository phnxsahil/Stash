"""
Centralized configuration management for Stash API.
Validates environment variables and provides type-safe settings.
"""

import logging
import os
from typing import List

from dotenv import load_dotenv

load_dotenv()
load_dotenv(".env.local", override=False)

logger = logging.getLogger(__name__)


def _load_env_str(key: str, default: str = "") -> str:
    return os.getenv(key, default)


def _load_env_int(key: str, default: int = 0) -> int:
    return int(os.getenv(key, str(default)))


def _load_env_bool(key: str, default: bool = False) -> bool:
    return os.getenv(key, str(default)).lower() == "true"


def _load_numbered_cookies(base_name: str, extra_names: List[str] | None = None) -> List[str]:
    """Load cookie values from env vars: BASE_NAME, then BASE_NAME_1, BASE_NAME_2, etc."""
    cookies: List[str] = []
    seen: set[str] = set()

    # Load from extra/legacy names first
    for var_name in extra_names or []:
        val = os.getenv(var_name, "").strip()
        if val and val not in seen:
            cookies.append(val)
            seen.add(val)

    # Load base name
    base_val = os.getenv(base_name, "").strip()
    if base_val and base_val not in seen:
        cookies.append(base_val)
        seen.add(base_val)

    # Load numbered variants: BASE_NAME_1, BASE_NAME_2, ...
    i = 1
    while True:
        val = os.getenv(f"{base_name}_{i}", "").strip()
        if not val:
            break
        if val not in seen:
            cookies.append(val)
            seen.add(val)
        i += 1

    return cookies


def _load_cookie_files(*keys: str) -> List[str]:
    cookies: List[str] = []
    seen: set[str] = set()

    for key in keys:
        path = os.getenv(key, "").strip()
        if not path:
            continue

        try:
            with open(path, "r", encoding="utf-8") as cookie_file:
                content = cookie_file.read().strip()
        except OSError as error:
            logger.warning("Failed to read cookie file from %s: %s", key, error)
            continue

        if content and content not in seen:
            cookies.append(content)
            seen.add(content)

    return cookies


class Settings:
    """Application settings loaded from environment variables."""

    def __init__(self) -> None:
        # CORS Configuration
        self.ALLOWED_ORIGINS: List[str] = [
            origin.strip()
            for origin in _load_env_str(
                "ALLOWED_ORIGINS",
                "http://localhost:3000,http://localhost:5173,http://localhost:4173,http://127.0.0.1:3000,http://127.0.0.1:5173,http://127.0.0.1:4173",
            ).split(",")
            if origin.strip()
        ]

        # Rate Limiting
        self.RATE_LIMIT_PER_DAY: int = _load_env_int("RATE_LIMIT_PER_DAY", 10)

        # API Keys
        self.GEMINI_API_KEY: str = _load_env_str("GEMINI_API_KEY")
        self.SPOTIFY_CLIENT_ID: str = _load_env_str("SPOTIFY_CLIENT_ID")
        self.SPOTIFY_CLIENT_SECRET: str = _load_env_str("SPOTIFY_CLIENT_SECRET")

        # Feature Flags
        self.ENABLE_GENRE_DETECTION: bool = _load_env_bool("ENABLE_GENRE_DETECTION", True)
        self.ENABLE_DEBUG_LOGS: bool = _load_env_bool("ENABLE_DEBUG_LOGS", False)

        # Environment
        self.ENVIRONMENT: str = _load_env_str("ENVIRONMENT", "production")

        # Cookie Rotation — instance-level lists (no shared mutable state)
        self.YTDLP_COOKIES_INSTAGRAM: List[str] = [
            *_load_cookie_files(
                "YTDLP_COOKIES_INSTAGRAM_FILE",
                "YTDLP_COOKIES_FILE",
            ),
            *_load_numbered_cookies(
                "YTDLP_COOKIES_INSTAGRAM",
                extra_names=["YTDLP_COOKIES"],
            ),
        ]
        self.YTDLP_COOKIES_YOUTUBE: List[str] = _load_numbered_cookies(
            "YTDLP_COOKIES_YOUTUBE",
        )

        logger.debug(
            "Loaded %d Instagram cookie account(s), %d YouTube cookie account(s)",
            len(self.YTDLP_COOKIES_INSTAGRAM),
            len(self.YTDLP_COOKIES_YOUTUBE),
        )

        # A cookie file without sessionid is a logged-out browser export: it
        # looks configured but every Instagram request is anonymous, and
        # Instagram gates most posts for anonymous callers. Say so once, at
        # startup, instead of letting it look like a download bug.
        for idx, cookie_text in enumerate(self.YTDLP_COOKIES_INSTAGRAM, 1):
            if 'sessionid' not in cookie_text:
                logger.warning(
                    "Instagram cookie set %d has no sessionid - requests will be "
                    "anonymous and private/gated posts will fail. Re-export cookies "
                    "while logged in.",
                    idx,
                )

    def validate(self) -> bool:
        """Validate that all required environment variables are set."""
        # GEMINI_API_KEY is no longer required: genre detection and the vibe
        # line are computed from Spotify data, and the model it called was
        # retired by Google.
        required_vars = {
            "SPOTIFY_CLIENT_ID": self.SPOTIFY_CLIENT_ID,
            "SPOTIFY_CLIENT_SECRET": self.SPOTIFY_CLIENT_SECRET,
        }

        missing = [key for key, value in required_vars.items() if not value]

        if missing:
            logger.warning("Missing required environment variables: %s", ", ".join(missing))
            logger.warning("Some features (Recognition, Spotify Save) will be disabled.")
            return False

        logger.debug("All required environment variables are set")
        logger.debug("Environment: %s", self.ENVIRONMENT)
        logger.debug("CORS Origins: %s", ", ".join(self.ALLOWED_ORIGINS))
        logger.debug("Rate Limit: %d requests/day", self.RATE_LIMIT_PER_DAY)
        return True


# Global settings instance
settings = Settings()

# Validate on import (Don't crash, just log)
settings.validate()
