-- Record the Spotify playlist each saved song went to.
--
-- The app used to delete against whatever the default playlist is *now*, so a
-- song saved to one playlist was deleted from another (or left behind when the
-- default had changed). The row now carries the playlist the backend actually
-- saved into. Nullable on purpose: rows saved before this column existed stay
-- valid, and they simply cannot name a playlist.

alter table public.history
  add column if not exists playlist_id text;

comment on column public.history.playlist_id is
  'Spotify playlist id this track was saved to. 1 = Liked Songs.';
