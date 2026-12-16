// index.js
const functions = require('@google-cloud/functions-framework');

// Formats seconds as m:ss (215 -> "3:35")
const toMinutes = (seconds) => {
  const s = Math.round(seconds);
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`;
};

// HTTP function named 'playlistStats' (this is the entry point).
// It receives a playlist in JSON and returns statistics about it.
functions.http('playlistStats', (req, res) => {
  // GET: explain how to use the function
  if (req.method === 'GET') {
    res.status(200).json({
      usage: 'Send a POST with a JSON body: { "playlist": "name", "songs": [ { "title", "artist", "genre", "seconds" } ] }'
    });
    return;
  }

  const { playlist, songs } = req.body || {};

  // Validate the input: a bad request is the caller's fault -> 400
  if (!playlist || !Array.isArray(songs) || songs.length === 0) {
    console.warn('Invalid request body:', JSON.stringify(req.body));
    res.status(400).json({ error: 'The body needs "playlist" and a non-empty "songs" list' });
    return;
  }

  // MAX_SONGS is an environment variable you set in the console (default 50)
  const maxSongs = parseInt(process.env.MAX_SONGS || '50', 10);
  if (songs.length > maxSongs) {
    console.warn(`Playlist "${playlist}" rejected: ${songs.length} songs, limit is ${maxSongs}`);
    res.status(400).json({ error: `Too many songs: the limit is ${maxSongs}` });
    return;
  }

  // Statistics
  const totalSeconds = songs.reduce((sum, s) => sum + (s.seconds || 0), 0);
  const longest = songs.reduce((a, b) => ((b.seconds || 0) > (a.seconds || 0) ? b : a));

  const genres = {};
  const artists = {};
  for (const s of songs) {
    genres[s.genre || 'unknown'] = (genres[s.genre || 'unknown'] || 0) + 1;
    artists[s.artist || 'unknown'] = (artists[s.artist || 'unknown'] || 0) + 1;
  }
  const topArtist = Object.keys(artists).reduce((a, b) => (artists[b] > artists[a] ? b : a));

  // This line appears in the logs of the function
  console.log(`Playlist "${playlist}" analysed: ${songs.length} songs, ${toMinutes(totalSeconds)}`);

  res.status(200).json({
    playlist,
    totalSongs: songs.length,
    totalDuration: toMinutes(totalSeconds),
    averageDuration: toMinutes(totalSeconds / songs.length),
    longestSong: `${longest.title} (${toMinutes(longest.seconds || 0)})`,
    topArtist,
    genres
  });
});
