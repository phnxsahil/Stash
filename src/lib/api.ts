import { supabase } from './supabase';
import { logger } from './logger';
import type { Song, SongMatch, Playlist, UserPreferences } from '../types';

// Re-export types so existing imports from './lib/api' still work
export type { Song, SongMatch, Playlist } from '../types';

const normalizeBaseUrl = (value: string | undefined): string | null => {
  if (!value) return null;
  const trimmed = value.trim();
  if (!trimmed) return null;
  return trimmed.replace(/\/+$/, '');
};

const configuredApiBase = normalizeBaseUrl(import.meta.env.VITE_API_URL);
const sameOriginBase = typeof window !== 'undefined' ? normalizeBaseUrl(window.location.origin) : null;
const isLocalPreviewHost =
  typeof window !== 'undefined' && (window.location.hostname === 'localhost' || window.location.hostname === '127.0.0.1');
const HF_BACKEND_HOST = 'https://shanushrma-stash-backend.hf.space';

// Local preview should aggressively try real backend hosts before same-origin SPA routes.
const localRuntimeCandidates = isLocalPreviewHost
  ? [
    HF_BACKEND_HOST,
    'http://localhost:8000',
    'http://127.0.0.1:8000',
  ]
  : [];

const backendCandidates = Array.from(new Set([
  configuredApiBase,
  import.meta.env.DEV ? 'http://localhost:8000' : null,
  ...localRuntimeCandidates,
  sameOriginBase ? `${sameOriginBase}/api` : null,
  sameOriginBase,
].filter((value): value is string => Boolean(value))));

let resolvedBackendBase: string | null = configuredApiBase;

const isHuggingFaceBackend = (url: string | null | undefined): boolean =>
  Boolean(url && url.includes('hf.space'));

const isWakeUpStatus = (status: number): boolean => [502, 503, 504, 522, 524].includes(status);

const isSpaFallbackResponse = (response: Response): boolean => {
  const contentType = response.headers.get('content-type') || '';
  return response.ok && contentType.includes('text/html');
};

/**
 * Read the backend's own explanation of a failed request.
 *
 * FastAPI puts it in `detail`. The recognizer returns three different 422
 * messages (photo or carousel, not public, no audio) and a real 429 message;
 * replacing them with one generic sentence told the user the wrong thing.
 */
async function readErrorDetail(response: Response): Promise<string | null> {
  try {
    const data = await response.json();
    const detail = data?.detail;
    if (typeof detail === 'string' && detail.trim()) return detail.trim();
    if (Array.isArray(detail) && typeof detail[0]?.msg === 'string') return detail[0].msg.trim();
    if (typeof data?.error === 'string' && data.error.trim()) return data.error.trim();
  } catch {
    // Not JSON, or an empty body: fall through to the caller's fallback text.
  }
  return null;
}

async function fetchBackend(path: string, init?: RequestInit): Promise<Response> {
  const normalizedPath = path.startsWith('/') ? path : `/${path}`;
  const candidates = resolvedBackendBase
    ? [resolvedBackendBase, ...backendCandidates.filter((base) => base !== resolvedBackendBase)]
    : backendCandidates;

  if (candidates.length === 0) {
    throw new Error('No backend API endpoint configured');
  }

  let lastError: Error | null = null;

  for (let index = 0; index < candidates.length; index += 1) {
    const base = candidates[index];
    const url = `${base}${normalizedPath}`;

    try {
      const response = await fetch(url, init);

      if (isSpaFallbackResponse(response)) {
        logger.warn(`Backend candidate returned HTML fallback: ${url}`);
        continue;
      }

      if (response.status === 404 && index < candidates.length - 1) {
        logger.warn(`Backend candidate returned 404, trying next: ${url}`);
        continue;
      }

      resolvedBackendBase = base;
      return response;
    } catch (error: any) {
      logger.warn(`Backend candidate failed: ${url}`, error);
      lastError = error instanceof Error ? error : new Error(String(error));
    }
  }

  throw lastError || new Error('Unable to reach backend API');
}

logger.log('API Config:', {
  VITE_API_URL: import.meta.env.VITE_API_URL,
  MODE: import.meta.env.MODE,
  BASE_URL: resolvedBackendBase,
  CANDIDATES: backendCandidates
});

// --- Spotify access token cache -------------------------------------------
// Supabase hands out a Spotify provider_token once, at sign-in, and never
// refreshes it. Spotify access tokens live one hour, so after that every save
// failed while the app still said "saved". We keep the token plus the
// provider_refresh_token locally and trade the refresh token for a new access
// token through our own backend, which holds the Spotify client secret.
const SPOTIFY_TOKEN_KEY = 'stash.spotify.token.v1';
const SPOTIFY_TOKEN_LIFETIME_MS = 3_300_000; // ~55 min, Spotify tokens last an hour

export interface StoredSpotifyToken {
  access_token: string;
  refresh_token?: string;
  expires_at: number;
}

function loadSpotifyToken(): StoredSpotifyToken | null {
  try {
    const raw = window.localStorage.getItem(SPOTIFY_TOKEN_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw) as StoredSpotifyToken;
    return parsed && parsed.access_token ? parsed : null;
  } catch {
    return null;
  }
}

function saveSpotifyToken(token: StoredSpotifyToken): void {
  try {
    window.localStorage.setItem(SPOTIFY_TOKEN_KEY, JSON.stringify(token));
  } catch {
    // Private mode or a full quota: the app still works, it just refreshes more.
  }
}

export function clearSpotifyToken(): void {
  try {
    window.localStorage.removeItem(SPOTIFY_TOKEN_KEY);
  } catch {
    // nothing to clean up
  }
}

async function refreshSpotifyToken(refreshToken: string): Promise<StoredSpotifyToken | null> {
  try {
    const res = await fetchBackend('/refresh_token', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ refresh_token: refreshToken }),
    });
    if (!res.ok) {
      // A rejected refresh token means the user has to sign in again.
      logger.warn(`Spotify token refresh rejected (${res.status})`);
      clearSpotifyToken();
      return null;
    }
    const data = await res.json();
    if (!data?.access_token) {
      clearSpotifyToken();
      return null;
    }
    const next: StoredSpotifyToken = {
      access_token: data.access_token,
      refresh_token: data.refresh_token || refreshToken,
      expires_at: Date.now() + (Number(data.expires_in) || 3600) * 1000,
    };
    saveSpotifyToken(next);
    return next;
  } catch (err) {
    logger.error('Spotify token refresh failed:', err);
    return null;
  }
}

export const api = {
  async connectSpotify(): Promise<void> {
    const redirectUrl = window.location.origin;

    try {
      logger.log('API: Initiating Spotify OAuth manually...');
      const { data, error } = await supabase.auth.signInWithOAuth({
        provider: 'spotify',
        options: {
          scopes: 'user-library-read user-library-modify playlist-read-private playlist-modify-public',
          redirectTo: redirectUrl,
          skipBrowserRedirect: true, // Manual redirect is more reliable in various browsers
        }
      });

      if (error) {
        logger.error('API: Supabase Auth Error:', error);
        throw error;
      }

      if (data?.url) {
        logger.log('API: Redirecting to:', data.url);
        window.location.assign(data.url);
      } else {
        throw new Error('No redirect URL returned from Supabase');
      }

    } catch (err: any) {
      logger.error('API: connectSpotify() error:', err);
      throw err;
    }
  },

  async logoutUser(): Promise<void> {
    logger.log('API: logoutUser()');
    clearSpotifyToken();
    const { error } = await supabase.auth.signOut();
    if (error) throw error;
  },

  async stashUrl(url: string, onStatusUpdate?: (status: string) => void): Promise<SongMatch[]> {
    logger.log('API: stashUrl()', url);
    onStatusUpdate?.('Extracting Audio...');

    try {
      let parsedUrl: URL;
      try {
        parsedUrl = new URL(url.trim());
      } catch {
        throw new Error('Paste a valid Instagram or YouTube link.');
      }
      const host = parsedUrl.hostname.toLowerCase().replace(/\.$/, '');
      const supportedHosts = ['instagram.com', 'youtube.com', 'youtu.be'];
      if (!['http:', 'https:'].includes(parsedUrl.protocol) || !supportedHosts.some((domain) => host === domain || host.endsWith(`.${domain}`))) {
        throw new Error('Stash supports Instagram and YouTube links.');
      }

      const response = await fetchBackend('/recognize', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ url })
      });

      onStatusUpdate?.('Identifying Song...');

      if (!response.ok) {
        if (isWakeUpStatus(response.status) || (isHuggingFaceBackend(response.url) && response.status === 429)) {
          throw new Error('The recognition backend is waking up right now. Give it a few seconds, then try again.');
        }
        const backendDetail = await readErrorDetail(response);
        if (response.status === 422) {
          throw new Error(backendDetail || "Instagram likely blocked this download or the server cookies are expired. Try a public post, refresh cookies, or use a YouTube link.");
        }
        if (response.status === 429) {
          throw new Error(backendDetail || 'Daily limit reached. Try again tomorrow, or upgrade to Pro for unlimited access.');
        }
        throw new Error(`Backend Error: ${response.status} ${response.statusText}`);
      }

      const data = await response.json();
      onStatusUpdate?.('Verifying with Spotify...');

      if (data.success) {
        return [{
          id: data.spotify_uri?.split(':').pop() || Date.now().toString(),
          song: data.track,
          artist: data.artist,
          album_art_url: data.album_art,
          preview_url: data.preview_url,
          spotify_url: data.spotify_url,
          confidence: data.confidence
        }];
      } else {
        throw new Error(data.error || "Failed to recognize song");
      }
    } catch (error) {
      logger.error('API Error:', error);
      if (
        error instanceof Error &&
        (error.message.includes('Failed to fetch') || error.message.includes('Load failed') || error.message.includes('NetworkError')) &&
        (isHuggingFaceBackend(resolvedBackendBase) || backendCandidates.includes(HF_BACKEND_HOST))
      ) {
        throw new Error('The recognition backend may be waking from sleep. Wait a few seconds and try again.');
      }
      throw error;
    }
  },

  async getSpotifyToken(): Promise<string | null> {
    const cached = loadSpotifyToken();
    if (cached && cached.expires_at > Date.now() + 60_000) {
      return cached.access_token;
    }

    const { data: { session }, error } = await supabase.auth.getSession();
    if (error) {
      logger.error('Supabase: Session fetch error:', error);
    }

    // A fresh sign-in carries a brand new provider token. Use it and cache it.
    if (session?.provider_token) {
      const fresh: StoredSpotifyToken = {
        access_token: session.provider_token,
        refresh_token: session.provider_refresh_token || cached?.refresh_token,
        expires_at: Date.now() + SPOTIFY_TOKEN_LIFETIME_MS,
      };
      saveSpotifyToken(fresh);
      return fresh.access_token;
    }

    // Otherwise trade the stored refresh token for a new access token.
    const refreshToken = cached?.refresh_token || session?.provider_refresh_token;
    if (refreshToken) {
      const refreshed = await refreshSpotifyToken(refreshToken);
      if (refreshed) return refreshed.access_token;
    }

    if (cached) {
      logger.warn('Spotify token expired and could not be refreshed. Sign in again.');
    }
    return null;
  },

  async saveToSpotifyLibrary(trackId: string): Promise<boolean> {
    const token = await this.getSpotifyToken();
    if (!token) return false;

    try {
      const response = await fetch(`https://api.spotify.com/v1/me/tracks?ids=${trackId}`, {
        method: 'PUT',
        headers: {
          'Authorization': `Bearer ${token}`,
          'Content-Type': 'application/json',
        }
      });

      if (response.ok) {
        logger.log(`Spotify: Successfully added track ${trackId} to Liked Songs`);
      } else {
        const errData = await response.json().catch(() => ({}));
        logger.error(`Spotify: Failed to add track to Library (${response.status}):`, errData);
      }
      return response.ok;
    } catch (err) {
      logger.error("Spotify API Error (Library):", err);
      return false;
    }
  },

  async addToSpotifyPlaylist(playlistId: string, trackId: string): Promise<boolean> {
    const token = await this.getSpotifyToken();
    if (!token || !playlistId || playlistId === '1') return false;

    try {
      const response = await fetch(`https://api.spotify.com/v1/playlists/${playlistId}/tracks`, {
        method: 'POST',
        headers: {
          'Authorization': `Bearer ${token}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          uris: [`spotify:track:${trackId}`]
        })
      });

      if (response.ok) {
        logger.log(`Spotify: Successfully added track ${trackId} to Playlist ${playlistId}`);
      } else {
        const errData = await response.json().catch(() => ({}));
        logger.error(`Spotify: Failed to add track to Playlist (${response.status}):`, errData);
      }
      return response.ok;
    } catch (err) {
      logger.error("Spotify API Error (Playlist):", err);
      return false;
    }
  },

  async addTrack(song: SongMatch, source: string, playlistId?: string): Promise<{ song: Song; playlistName?: string }> {
    logger.log('API: addTrack()', song);

    let savedPlaylistName = '';
    let genre = 'Unknown'; // Default value

    // Call Backend to Save (Handles Smart Stash & Spotify).
    // A failed Spotify save must surface as an error: recording it as saved is
    // what made "songs add nahi ho rahe" invisible.
    const token = await this.getSpotifyToken();
    if (!token) {
      throw new Error('Spotify session expired. Tap Connect with Spotify and sign in again.');
    }
    if (!song.id || song.id.length < 15 || song.id.includes('.')) {
      throw new Error('No Spotify match for this track, so nothing was saved.');
    }

    const res = await fetchBackend('/save_track', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        token: token,
        track_id: song.id,
        playlist_id: playlistId || '1'
      })
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok || !data.success) {
      logger.error("Backend Save Failed:", res.status, data);
      throw new Error(data.detail || data.error || `Spotify rejected the save (${res.status}).`);
    }
    if (data.playlist_name) {
      savedPlaylistName = data.playlist_name;
    }
    genre = data.genre || 'Unknown'; // Extract genre from backend response
    logger.log("Backend Save Success:", data);

    // Save to Supabase with FULL payload (all columns now exist!)
    let savedSong: Song | null = null;
    try {
      const { data: { user } } = await supabase.auth.getUser();
      if (!user) throw new Error("Authentication required to save history");

      const payload = {
        user_id: user.id,
        song: song.song,
        artist: song.artist,
        source: source || 'Web',
        album_art_url: song.album_art_url,
        preview_url: song.preview_url || null,
        spotify_url: song.spotify_url || `https://open.spotify.com/track/${song.id}`,
        genre: genre,
      };

      logger.log("Supabase: Saving track with full payload...", { song: song.song, user_id: user.id });

      const { data, error } = await supabase
        .from('history')
        .insert(payload)
        .select()
        .single();

      if (error) {
        logger.error("Supabase: Save failed:", error);
        throw new Error(`Database save failed: ${error.message}`);
      }

      logger.log("Supabase: Save successful!");
      savedSong = data as Song;
    } catch (dbError) {
      logger.error("CRITICAL DATABASE ERROR:", dbError);
      throw dbError;
    }

    return { song: savedSong!, playlistName: savedPlaylistName };
  },

  async getUserHistory(): Promise<Song[]> {
    const { data: { user }, error: authError } = await supabase.auth.getUser();
    if (authError) throw authError;
    if (!user) {
      logger.warn("History: No authenticated user found, returning empty history.");
      return [];
    }

    logger.log("Supabase: Fetching user history...", { user_id: user.id });

    const { data, error } = await supabase
      .from('history')
      .select('*')
      .eq('user_id', user.id)
      .order('created_at', { ascending: false });

    if (error) {
      logger.error("Supabase: Scoped history fetch failed:", error);
      throw error;
    }

    logger.log(`Supabase: Loaded ${data?.length || 0} items for user.`);
    return data || [];
  },

  async deleteSong(id: string): Promise<void> {
    const { error } = await supabase
      .from('history')
      .delete()
      .match({ id });

    if (error) throw error;
  },

  // A failed Spotify delete must surface as an error: swallowing it here is what
  // let the app delete the Stash row and toast "removed from Spotify" while the
  // song was still in the user's library.
  async removeFromSpotify(trackId: string, playlistId?: string): Promise<void> {
    const token = await this.getSpotifyToken();
    if (!token) {
      throw new Error('Spotify session expired. Connect Spotify again.');
    }

    const response = await fetchBackend('/remove_track', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        token,
        track_id: trackId,
        playlist_id: playlistId || '1'
      })
    });

    if (!response.ok) {
      const detail = await readErrorDetail(response);
      logger.error(`Spotify removal failed (${response.status}):`, detail);
      throw new Error(detail || `Spotify did not remove this song (${response.status}), so it was left in Stash.`);
    }

    logger.log('Successfully removed from Spotify');
  },

  async updateUserPreferences(prefs: UserPreferences): Promise<void> {
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) return;

    const updates: any = {
      id: user.id,
      updated_at: new Date().toISOString(),
    };

    if (prefs.autoAddTopMatch !== undefined) updates.auto_add_top_match = prefs.autoAddTopMatch;
    if (prefs.defaultPlaylistId !== undefined) updates.default_playlist_id = prefs.defaultPlaylistId;
    if (prefs.theme !== undefined) updates.theme = prefs.theme;
    if (prefs.smartStashEnabled !== undefined) updates.smart_stash_enabled = prefs.smartStashEnabled;

    const { error } = await supabase
      .from('profiles')
      .upsert(updates);

    if (error) throw error;
  },

  async getUserData(): Promise<{ name: string; email: string }> {
    const { data: { user } } = await supabase.auth.getUser();
    if (!user) throw new Error("No user found");

    return {
      name: user.user_metadata?.full_name || user.user_metadata?.name || user.email?.split('@')[0] || 'User',
      email: user.email || ''
    };
  },

  async getUserPlaylists(): Promise<Playlist[]> {
    const token = await this.getSpotifyToken();
    if (!token) return [{ id: '1', name: 'Liked Songs' }];

    try {
      const response = await fetch('https://api.spotify.com/v1/me/playlists?limit=50', {
        headers: { 'Authorization': `Bearer ${token}` }
      });
      if (!response.ok) throw new Error("Spotify API Error");
      const data = await response.json();

      const spotifyPlaylists = data.items.map((p: any) => ({
        id: p.id,
        name: p.name
      }));

      return [{ id: '1', name: 'Liked Songs' }, ...spotifyPlaylists];
    } catch (err) {
      logger.error("Failed to fetch Spotify playlists:", err);
      return [{ id: '1', name: 'Liked Songs' }];
    }
  },

  async getVibeAnalysis(history: any[]): Promise<string> {
    try {
      if (history.length === 0) return "No music yet! Start stashing.";
      const songs = history.slice(0, 15).map(s => `${s.song} by ${s.artist}`);
      const response = await fetchBackend('/analyze_vibe', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ songs })
      });
      const data = await response.json();
      return data.vibe || "Eclectic and mysterious.";
    } catch (err) {
      logger.error("Vibe analysis failed:", err);
      return "Eclectic and mysterious.";
    }
  }
};
