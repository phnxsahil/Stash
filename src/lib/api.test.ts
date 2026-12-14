import { describe, it, expect, vi, beforeEach, afterEach } from 'vitest';
import { api } from '@/lib/api';
import { supabase } from '@/lib/supabase';

// Mock Supabase
vi.mock('@/lib/supabase', () => ({
    supabase: {
        auth: {
            getUser: vi.fn().mockResolvedValue({ data: { user: { id: 'test-user' } } }),
            getSession: vi.fn().mockResolvedValue({ data: { session: null }, error: null }),
            signInWithOAuth: vi.fn(),
            signOut: vi.fn(),
        },
        from: vi.fn(() => ({
            insert: vi.fn().mockReturnThis(),
            select: vi.fn().mockReturnThis(),
            eq: vi.fn().mockReturnThis(),
            order: vi.fn().mockResolvedValue({ data: [], error: null }),
            single: vi.fn().mockResolvedValue({ data: { id: '123' }, error: null }),
        })),
    }
}));

const SPOTIFY_TOKEN_KEY = 'stash.spotify.token.v1';

// Minimal stand-in for a fetch Response: only the fields the client reads.
const backendResponse = (status: number, body: unknown) => ({
    ok: status >= 200 && status < 300,
    status,
    statusText: '',
    url: 'https://stash-jxhc.onrender.com/recognize',
    headers: { get: () => 'application/json' },
    json: async () => body,
}) as unknown as Response;

describe('API Library', () => {
    beforeEach(() => {
        vi.clearAllMocks();
        window.localStorage.clear();
    });

    it('generates vibe analysis correctly from empty history', async () => {
        const result = await api.getVibeAnalysis([]);
        expect(result).toBe("No music yet! Start stashing.");
    });

    it('returns an empty history only when there is no signed-in user', async () => {
        vi.mocked(supabase.auth.getUser).mockResolvedValueOnce({ data: { user: null }, error: null } as any);
        await expect(api.getUserHistory()).resolves.toEqual([]);
    });

    it('propagates history fetch failures so the app can offer retry', async () => {
        const failure = new Error('history request failed');
        vi.mocked(supabase.from).mockReturnValueOnce({
            select: vi.fn().mockReturnThis(),
            eq: vi.fn().mockReturnThis(),
            order: vi.fn().mockResolvedValue({ data: null, error: failure }),
        } as any);

        await expect(api.getUserHistory()).rejects.toBe(failure);
    });
});

describe('Backend error messages reach the user', () => {
    const fetchMock = vi.fn();

    beforeEach(() => {
        vi.clearAllMocks();
        vi.stubGlobal('fetch', fetchMock);
    });

    afterEach(() => {
        vi.unstubAllGlobals();
    });

    it('shows the backend 422 detail instead of the generic Instagram message', async () => {
        const detail = 'That Instagram link has no video - it is a photo or carousel post.';
        fetchMock.mockResolvedValue(backendResponse(422, { detail }));

        await expect(api.stashUrl('https://www.instagram.com/p/DgLJ1NWgrlN')).rejects.toThrow(detail);
    });

    it('keeps the generic 422 text only when the backend sends no detail', async () => {
        fetchMock.mockResolvedValue(backendResponse(422, {}));

        await expect(api.stashUrl('https://www.instagram.com/reel/abc')).rejects.toThrow(/Instagram likely blocked this download/);
    });

    it('shows the backend 429 detail instead of a bare status code', async () => {
        const detail = 'Daily limit reached (10 reels/day). Upgrade to Pro for unlimited access!';
        fetchMock.mockResolvedValue(backendResponse(429, { detail }));

        await expect(api.stashUrl('https://www.instagram.com/reel/abc')).rejects.toThrow(detail);
    });

    it('shows the backend 5xx detail instead of "Backend Error: 503"', async () => {
        const detail = 'Backend Error: Spotify API credentials are not configured on the server. Please check environment variables.';
        fetchMock.mockResolvedValue(backendResponse(503, { detail }));

        await expect(api.stashUrl('https://www.instagram.com/reel/abc')).rejects.toThrow(detail);
    });

    it('keeps the waking-up text when a 502 arrives with no backend detail', async () => {
        fetchMock.mockResolvedValue(backendResponse(502, {}));

        await expect(api.stashUrl('https://www.instagram.com/reel/abc')).rejects.toThrow(/waking up/);
    });
});

describe('Spotify writes', () => {
    const fetchMock = vi.fn();

    beforeEach(() => {
        vi.clearAllMocks();
        vi.stubGlobal('fetch', fetchMock);
        // A cached, unexpired access token keeps getSpotifyToken off the network.
        window.localStorage.setItem(SPOTIFY_TOKEN_KEY, JSON.stringify({
            access_token: 'test-token',
            expires_at: Date.now() + 3_600_000,
        }));
    });

    afterEach(() => {
        vi.unstubAllGlobals();
        window.localStorage.clear();
    });

    it('fails the removal when Spotify did not delete the song', async () => {
        const detail = 'Spotify did not remove this song from Liked Songs. It is still in your library, so it was left in Stash too.';
        fetchMock.mockResolvedValue(backendResponse(502, { detail }));

        await expect(api.removeFromSpotify('4uLU6hMCjMI75M1A2tKUQC', '1')).rejects.toThrow(detail);
    });

    it('sends the playlist the user picked as the save destination', async () => {
        fetchMock.mockResolvedValue(backendResponse(200, {
            success: true,
            playlist_id: '37i9dQZF1DXcBWIGoYBM5M',
            playlist_name: 'Focus Flow',
            genre: 'Pop',
        }));

        const result = await api.addTrack(
            {
                id: '4uLU6hMCjMI75M1A2tKUQC',
                song: 'Never Gonna Give You Up',
                artist: 'Rick Astley',
                album_art_url: '',
                spotify_url: 'https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC',
            } as any,
            'Instagram',
            '37i9dQZF1DXcBWIGoYBM5M',
        );

        expect(result.playlistName).toBe('Focus Flow');
        const [, init] = fetchMock.mock.calls[0];
        expect(JSON.parse(init.body).playlist_id).toBe('37i9dQZF1DXcBWIGoYBM5M');
    });

    it('records the playlist the backend actually saved into', async () => {
        const insertSpy = vi.fn().mockReturnThis();
        vi.mocked(supabase.from).mockReturnValueOnce({
            insert: insertSpy,
            select: vi.fn().mockReturnThis(),
            single: vi.fn().mockResolvedValue({
                data: { id: 'row-1', playlist_id: 'stash-pop-playlist' },
                error: null,
            }),
        } as any);

        // Smart sort resolves the real destination on the backend, so the row
        // has to carry the id the backend reports, not the "smart_sort" token.
        fetchMock.mockResolvedValue(backendResponse(200, {
            success: true,
            playlist_id: 'stash-pop-playlist',
            playlist_name: 'Stash: Pop',
            genre: 'Pop',
        }));

        const result = await api.addTrack(
            {
                id: '4uLU6hMCjMI75M1A2tKUQC',
                song: 'Never Gonna Give You Up',
                artist: 'Rick Astley',
                album_art_url: '',
                spotify_url: 'https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC',
            } as any,
            'Instagram',
            'smart_sort',
        );

        expect(insertSpy).toHaveBeenCalledTimes(1);
        expect(insertSpy.mock.calls[0][0].playlist_id).toBe('stash-pop-playlist');
        expect(result.song.playlist_id).toBe('stash-pop-playlist');
    });
});
